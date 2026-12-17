#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TohoAIStudio Local Media Generation Worker (MacMini 2018 CPU Optimized)
- 画像 (Image): sd15-lcm (軽量高速) / sdxl-turbo (高精細バランス) / sdxl-base (最高品質)
- BGM (Music): musicgen-small (軽量高速) / musicgen-medium (品質重視)
- 効果音 (SE): audioldm-s (軽量高速) / audioldm2 (品質重視)
- 動画 (Video): keyframe-motion (キーフレーム+FFmpeg演出・高速) / animatediff-lcm (AI動画生成・品質重視)
"""

import os
import gc
import io
import time
import uuid
import base64
import shutil
import subprocess
import tempfile
import threading
from collections import OrderedDict
from typing import Optional, Dict, Any, Tuple

os.environ.setdefault("HF_HOME", "/mnt/hdd-linux/toho-media-models")
os.environ.setdefault("TORCH_NUM_THREADS", "10")

import torch
torch.set_num_threads(int(os.environ.get("TORCH_NUM_THREADS", "10")))

import numpy as np
import scipy.io.wavfile as wavfile
from PIL import Image
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field
import uvicorn

OUTPUT_DIR = os.environ.get("TOHO_MEDIA_OUTPUT_DIR", "/mnt/hdd-linux/toho-media-outputs")
os.makedirs(OUTPUT_DIR, exist_ok=True)

HOST = os.environ.get("TOHO_MEDIA_WORKER_HOST", "127.0.0.1")
PORT = int(os.environ.get("TOHO_MEDIA_WORKER_PORT", "8099"))

# メモリ保護のためのLRUキャッシュ（最大2パイプラインまで保持）
MAX_CACHED_PIPELINES = int(os.environ.get("TOHO_MAX_CACHED_PIPELINES", "2"))
_pipeline_cache: "OrderedDict[str, Any]" = OrderedDict()
_inference_lock = threading.Lock()

MODEL_CATALOG: Dict[str, Dict[str, Any]] = {
    # --- Image ---
    "sd15-lcm": {
        "modality": "image",
        "tier": "light",
        "display_name": "SD 1.5 LCM (軽量・高速生成)",
        "repo_id": "SimianLuo/LCM_Dreamshaper_v7",
        "default_steps": 6,
    },
    "sdxl-turbo": {
        "modality": "image",
        "tier": "quality",
        "display_name": "SDXL Turbo (高精細・バランス品質)",
        "repo_id": "stabilityai/sdxl-turbo",
        "default_steps": 4,
    },
    "sdxl-base": {
        "modality": "image",
        "tier": "ultra",
        "display_name": "SDXL Base 1.0 (最高品質・低速)",
        "repo_id": "stabilityai/stable-diffusion-xl-base-1.0",
        "default_steps": 18,
    },
    # --- BGM ---
    "musicgen-small": {
        "modality": "bgm",
        "tier": "light",
        "display_name": "MusicGen Small (軽量・高速BGM)",
        "repo_id": "facebook/musicgen-small",
    },
    "musicgen-medium": {
        "modality": "bgm",
        "tier": "quality",
        "display_name": "MusicGen Medium (品質重視BGM)",
        "repo_id": "facebook/musicgen-medium",
    },
    # --- SE ---
    "audioldm-s": {
        "modality": "se",
        "tier": "light",
        "display_name": "AudioLDM Small (軽量・高速SE)",
        "repo_id": "cvssp/audioldm-s-full-v2",
        "default_steps": 15,
    },
    "audioldm2": {
        "modality": "se",
        "tier": "quality",
        "display_name": "AudioLDM 2 (品質重視SE)",
        "repo_id": "cvssp/audioldm2",
        "default_steps": 25,
    },
    # --- Video ---
    "keyframe-motion": {
        "modality": "video",
        "tier": "light",
        "display_name": "Keyframe + Motion (軽量・高速MP4動画)",
        "repo_id": "SimianLuo/LCM_Dreamshaper_v7",
        "default_steps": 6,
    },
    "animatediff-lcm": {
        "modality": "video",
        "tier": "quality",
        "display_name": "AnimateDiff LCM (AI動画生成・品質重視)",
        "repo_id": "SimianLuo/LCM_Dreamshaper_v7",
        "adapter_id": "guoyww/animatediff-motion-adapter-v1-5-2",
        "default_steps": 6,
    },
}

app = FastAPI(title="TohoAIStudio Local Media Worker", version="1.0.0")


def _get_cached_pipeline(key: str, loader_fn):
    if key in _pipeline_cache:
        _pipeline_cache.move_to_end(key)
        return _pipeline_cache[key]

    while len(_pipeline_cache) >= MAX_CACHED_PIPELINES:
        old_key, old_val = _pipeline_cache.popitem(last=False)
        del old_val
        gc.collect()

    pipe = loader_fn()
    _pipeline_cache[key] = pipe
    return pipe


def _load_image_pipeline(model_id: str):
    from diffusers import DiffusionPipeline, AutoPipelineForText2Image, LCMScheduler

    cfg = MODEL_CATALOG[model_id]
    repo_id = cfg["repo_id"]

    if model_id == "sd15-lcm":
        pipe = DiffusionPipeline.from_pretrained(
            repo_id,
            torch_dtype=torch.float32,
            safety_checker=None,
        )
        pipe.scheduler = LCMScheduler.from_config(pipe.scheduler.config)
        pipe.to("cpu")
        return pipe
    elif model_id == "sdxl-turbo":
        pipe = AutoPipelineForText2Image.from_pretrained(
            repo_id,
            torch_dtype=torch.float32,
        )
        pipe.to("cpu")
        return pipe
    else:
        pipe = DiffusionPipeline.from_pretrained(
            repo_id,
            torch_dtype=torch.float32,
            use_safetensors=True,
        )
        pipe.to("cpu")
        return pipe


def _load_musicgen_pipeline(model_id: str):
    from transformers import AutoProcessor, MusicgenForConditionalGeneration

    repo_id = MODEL_CATALOG[model_id]["repo_id"]
    processor = AutoProcessor.from_pretrained(repo_id)
    model = MusicgenForConditionalGeneration.from_pretrained(repo_id)
    model.to("cpu")
    model.eval()
    return (processor, model)


def _load_audioldm_pipeline(model_id: str):
    if model_id == "audioldm2":
        from diffusers import AudioLDM2Pipeline
        pipe = AudioLDM2Pipeline.from_pretrained(
            MODEL_CATALOG[model_id]["repo_id"],
            torch_dtype=torch.float32,
        )
    else:
        from diffusers import AudioLDMPipeline
        pipe = AudioLDMPipeline.from_pretrained(
            MODEL_CATALOG[model_id]["repo_id"],
            torch_dtype=torch.float32,
        )
    pipe.to("cpu")
    return pipe


def _load_animatediff_pipeline():
    from diffusers import AnimateDiffPipeline, MotionAdapter, LCMScheduler

    adapter = MotionAdapter.from_pretrained(
        MODEL_CATALOG["animatediff-lcm"]["adapter_id"],
        torch_dtype=torch.float32,
    )
    pipe = AnimateDiffPipeline.from_pretrained(
        MODEL_CATALOG["animatediff-lcm"]["repo_id"],
        motion_adapter=adapter,
        torch_dtype=torch.float32,
        safety_checker=None,
    )
    pipe.scheduler = LCMScheduler.from_config(
        pipe.scheduler.config,
        beta_schedule="linear",
    )
    pipe.to("cpu")
    return pipe


def _normalize_dimensions(width: int, height: int, model_id: str) -> Tuple[int, int]:
    # CPU推論で現実的な解像度に丸める（8の倍数）
    if model_id == "sd15-lcm" or model_id in ("keyframe-motion", "animatediff-lcm"):
        max_side = 512 if model_id != "animatediff-lcm" else 384
    elif model_id == "sdxl-turbo":
        max_side = 768
    else:
        max_side = 1024

    scale = min(1.0, max_side / max(width, height))
    w = max(256, (int(width * scale) // 8) * 8)
    h = max(256, (int(height * scale) // 8) * 8)
    return w, h


class ImageRequest(BaseModel):
    prompt: str = Field(..., min_length=1, max_length=4000)
    negative_prompt: str = "lowres, bad anatomy, blurry, text, watermark"
    model_id: str = "sd15-lcm"
    width: int = 768
    height: int = 512
    seed: int = -1


class AudioRequest(BaseModel):
    prompt: str = Field(..., min_length=1, max_length=2000)
    model_id: str = "musicgen-small"
    duration_seconds: float = 8.0
    seed: int = -1


class VideoRequest(BaseModel):
    prompt: str = Field(..., min_length=1, max_length=2000)
    negative_prompt: str = "lowres, bad anatomy, blurry, text, watermark"
    model_id: str = "keyframe-motion"
    width: int = 512
    height: int = 384
    duration_seconds: float = 4.0
    seed: int = -1


@app.get("/health")
def health():
    return {
        "status": "ok",
        "device": "cpu",
        "threads": torch.get_num_threads(),
        "cached_pipelines": list(_pipeline_cache.keys()),
        "models": list(MODEL_CATALOG.keys()),
    }


@app.get("/v1/models")
def list_models():
    return {"models": MODEL_CATALOG}


@app.post("/v1/generate/image")
def generate_image(req: ImageRequest):
    model_id = req.model_id if req.model_id in MODEL_CATALOG and MODEL_CATALOG[req.model_id]["modality"] == "image" else "sd15-lcm"
    cfg = MODEL_CATALOG[model_id]
    w, h = _normalize_dimensions(req.width, req.height, model_id)
    seed = req.seed if req.seed >= 0 else int(time.time() * 1000) % 2147483647

    start_ts = time.time()
    with _inference_lock:
        pipe = _get_cached_pipeline(f"image:{model_id}", lambda: _load_image_pipeline(model_id))
        generator = torch.Generator("cpu").manual_seed(seed)

        kwargs: Dict[str, Any] = {
            "prompt": req.prompt,
            "width": w,
            "height": h,
            "num_inference_steps": cfg["default_steps"],
            "generator": generator,
        }
        if model_id == "sd15-lcm":
            kwargs["guidance_scale"] = 1.5
        elif model_id == "sdxl-turbo":
            kwargs["guidance_scale"] = 0.0
        else:
            kwargs["guidance_scale"] = 7.0
            kwargs["negative_prompt"] = req.negative_prompt

        result = pipe(**kwargs)
        image: Image.Image = result.images[0]

    buf = io.BytesIO()
    image.save(buf, format="PNG")
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    elapsed = round(time.time() - start_ts, 2)

    return {
        "status": "ok",
        "modality": "image",
        "model_id": model_id,
        "display_name": cfg["display_name"],
        "width": image.width,
        "height": image.height,
        "seed": seed,
        "elapsed_seconds": elapsed,
        "mime_type": "image/png",
        "data_base64": b64,
    }


@app.post("/v1/generate/bgm")
def generate_bgm(req: AudioRequest):
    model_id = req.model_id if req.model_id in MODEL_CATALOG and MODEL_CATALOG[req.model_id]["modality"] == "bgm" else "musicgen-small"
    cfg = MODEL_CATALOG[model_id]
    duration = max(3.0, min(30.0, float(req.duration_seconds)))
    # MusicGen は約50トークン/秒
    max_new_tokens = int(duration * 50)
    seed = req.seed if req.seed >= 0 else int(time.time() * 1000) % 2147483647

    start_ts = time.time()
    with _inference_lock:
        processor, model = _get_cached_pipeline(f"bgm:{model_id}", lambda: _load_musicgen_pipeline(model_id))
        torch.manual_seed(seed)
        inputs = processor(text=[req.prompt], padding=True, return_tensors="pt")
        with torch.no_grad():
            audio_values = model.generate(**inputs, max_new_tokens=max_new_tokens)

        sampling_rate = model.config.audio_encoder.sampling_rate
        audio_np = audio_values[0, 0].cpu().numpy()
        # 正規化して16bit PCM WAVに変換
        peak = float(np.max(np.abs(audio_np))) if audio_np.size > 0 else 1.0
        if peak > 0:
            audio_np = audio_np / max(peak, 1e-6) * 0.92
        pcm16 = (np.clip(audio_np, -1.0, 1.0) * 32767.0).astype(np.int16)

    buf = io.BytesIO()
    wavfile.write(buf, rate=sampling_rate, data=pcm16)
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    elapsed = round(time.time() - start_ts, 2)

    return {
        "status": "ok",
        "modality": "bgm",
        "model_id": model_id,
        "display_name": cfg["display_name"],
        "duration_seconds": round(len(pcm16) / sampling_rate, 2),
        "sample_rate": sampling_rate,
        "elapsed_seconds": elapsed,
        "mime_type": "audio/wav",
        "data_base64": b64,
    }


@app.post("/v1/generate/se")
def generate_se(req: AudioRequest):
    model_id = req.model_id if req.model_id in MODEL_CATALOG and MODEL_CATALOG[req.model_id]["modality"] == "se" else "audioldm-s"
    cfg = MODEL_CATALOG[model_id]
    duration = max(1.0, min(10.0, float(req.duration_seconds)))
    seed = req.seed if req.seed >= 0 else int(time.time() * 1000) % 2147483647

    start_ts = time.time()
    with _inference_lock:
        pipe = _get_cached_pipeline(f"se:{model_id}", lambda: _load_audioldm_pipeline(model_id))
        generator = torch.Generator("cpu").manual_seed(seed)
        audio = pipe(
            req.prompt,
            num_inference_steps=cfg["default_steps"],
            audio_length_in_s=duration,
            generator=generator,
        ).audios[0]

        sampling_rate = 16000
        audio_np = np.asarray(audio, dtype=np.float32)
        peak = float(np.max(np.abs(audio_np))) if audio_np.size > 0 else 1.0
        if peak > 0:
            audio_np = audio_np / max(peak, 1e-6) * 0.92
        pcm16 = (np.clip(audio_np, -1.0, 1.0) * 32767.0).astype(np.int16)

    buf = io.BytesIO()
    wavfile.write(buf, rate=sampling_rate, data=pcm16)
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    elapsed = round(time.time() - start_ts, 2)

    return {
        "status": "ok",
        "modality": "se",
        "model_id": model_id,
        "display_name": cfg["display_name"],
        "duration_seconds": round(len(pcm16) / sampling_rate, 2),
        "sample_rate": sampling_rate,
        "elapsed_seconds": elapsed,
        "mime_type": "audio/wav",
        "data_base64": b64,
    }


@app.post("/v1/generate/video")
def generate_video(req: VideoRequest):
    model_id = req.model_id if req.model_id in MODEL_CATALOG and MODEL_CATALOG[req.model_id]["modality"] == "video" else "keyframe-motion"
    cfg = MODEL_CATALOG[model_id]
    w, h = _normalize_dimensions(req.width, req.height, model_id)
    duration = max(2.0, min(8.0, float(req.duration_seconds)))
    seed = req.seed if req.seed >= 0 else int(time.time() * 1000) % 2147483647

    start_ts = time.time()
    tmp_dir = tempfile.mkdtemp(prefix="toho_vid_")
    try:
        out_mp4 = os.path.join(tmp_dir, "out.mp4")

        if model_id == "animatediff-lcm":
            with _inference_lock:
                pipe = _get_cached_pipeline("video:animatediff-lcm", _load_animatediff_pipeline)
                generator = torch.Generator("cpu").manual_seed(seed)
                output = pipe(
                    prompt=req.prompt,
                    negative_prompt=req.negative_prompt,
                    num_frames=8,
                    guidance_scale=1.5,
                    num_inference_steps=cfg["default_steps"],
                    width=w,
                    height=h,
                    generator=generator,
                )
                frames = output.frames[0]

            for idx, frame in enumerate(frames):
                frame.save(os.path.join(tmp_dir, f"frame_{idx:03d}.png"))

            # 8フレームを滑らか補間しつつMP4へ変換
            cmd = [
                "ffmpeg", "-y",
                "-framerate", "4",
                "-i", os.path.join(tmp_dir, "frame_%03d.png"),
                "-vf", "minterpolate=fps=24:mi_mode=blend,format=yuv420p",
                "-c:v", "libx264", "-preset", "fast", "-crf", "22",
                out_mp4,
            ]
            subprocess.run(cmd, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        else:
            # keyframe-motion: SD1.5-LCMで高精細キーフレームを生成し、FFmpegで滑らかなズーム・パン演出MP4を生成
            with _inference_lock:
                pipe = _get_cached_pipeline("image:sd15-lcm", lambda: _load_image_pipeline("sd15-lcm"))
                generator = torch.Generator("cpu").manual_seed(seed)
                image: Image.Image = pipe(
                    prompt=req.prompt,
                    width=w,
                    height=h,
                    num_inference_steps=cfg["default_steps"],
                    guidance_scale=1.5,
                    generator=generator,
                ).images[0]

            key_png = os.path.join(tmp_dir, "keyframe.png")
            image.save(key_png)

            total_frames = int(duration * 24)
            out_w = (w * 2) if w <= 512 else w
            out_h = (h * 2) if h <= 512 else h
            vf = (
                f"scale={out_w * 2}:{out_h * 2},"
                f"zoompan=z='min(zoom+0.0012,1.15)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d={total_frames}:s={out_w}x{out_h}:fps=24,"
                f"format=yuv420p"
            )
            cmd = [
                "ffmpeg", "-y",
                "-loop", "1", "-i", key_png,
                "-vf", vf,
                "-t", f"{duration:.2f}",
                "-c:v", "libx264", "-preset", "fast", "-crf", "21",
                out_mp4,
            ]
            subprocess.run(cmd, check=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)

        with open(out_mp4, "rb") as f:
            b64 = base64.b64encode(f.read()).decode("ascii")
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)

    elapsed = round(time.time() - start_ts, 2)
    return {
        "status": "ok",
        "modality": "video",
        "model_id": model_id,
        "display_name": cfg["display_name"],
        "duration_seconds": duration,
        "elapsed_seconds": elapsed,
        "mime_type": "video/mp4",
        "data_base64": b64,
    }


if __name__ == "__main__":
    uvicorn.run(app, host=HOST, port=PORT, log_level="info")
