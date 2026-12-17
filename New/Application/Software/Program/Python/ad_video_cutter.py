#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Trial Ad & Optional Ad Video Segment Cutter.

Specification (MaikingBook/guide.md & main.key Slide 112):
- Cuts random segments of exact trial-ad durations (10s, 20s, 30s, 40s, 60s, 90s, ...)
  from configurable Pattern A / Pattern B PR video paths when ad-network video is unavailable.
- Persists editable PR video paths in `~/.tohostudio_v3/ad_video_config.json`.
"""

from __future__ import annotations

import argparse
import json
import random
import shutil
import subprocess
from pathlib import Path
from typing import Any, Dict, List, Optional

CONFIG_PATH = Path.home() / ".tohostudio_v3" / "ad_video_config.json"
DEFAULT_PATTERN_A = "/Volumes/ZSSD/GitHub/repository/TohoStudio/Application/Resource/Materials/PR_A.mp4"
DEFAULT_PATTERN_B = "/Volumes/ZSSD/ピクチャとムービー/(4)ショート_完成版.mp4"


def load_config(config_path: Path = CONFIG_PATH) -> Dict[str, str]:
    if config_path.exists():
        try:
            data = json.loads(config_path.read_text(encoding="utf-8"))
            return {
                "pattern_a": data.get("pattern_a", DEFAULT_PATTERN_A),
                "pattern_b": data.get("pattern_b", DEFAULT_PATTERN_B),
            }
        except Exception:
            pass
    return {"pattern_a": DEFAULT_PATTERN_A, "pattern_b": DEFAULT_PATTERN_B}


def save_config(pattern_a: str, pattern_b: str, config_path: Path = CONFIG_PATH) -> Dict[str, str]:
    config_path.parent.mkdir(parents=True, exist_ok=True)
    cfg = {"pattern_a": pattern_a, "pattern_b": pattern_b}
    config_path.write_text(json.dumps(cfg, ensure_ascii=False, indent=2), encoding="utf-8")
    return cfg


def probe_duration(video_path: Path) -> Optional[float]:
    if not video_path.exists() or not shutil.which("ffprobe"):
        return None
    proc = subprocess.run(
        [
            "ffprobe", "-v", "error",
            "-show_entries", "format=duration",
            "-of", "default=noprint_wrappers=1:nokey=1",
            str(video_path),
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return None
    try:
        return float(proc.stdout.strip())
    except ValueError:
        return None


def plan_or_cut_ad_segment(
    duration_seconds: int,
    output_path: Optional[Path] = None,
    pattern: str = "auto",
    config_path: Path = CONFIG_PATH,
    seed: Optional[int] = None,
) -> Dict[str, Any]:
    cfg = load_config(config_path)
    candidates = (
        [cfg["pattern_a"]] if pattern == "a"
        else [cfg["pattern_b"]] if pattern == "b"
        else [cfg["pattern_a"], cfg["pattern_b"]]
    )
    existing = [Path(p) for p in candidates if Path(p).exists()]
    rng = random.Random(seed)
    chosen = rng.choice(existing) if existing else Path(candidates[0])

    total_sec = probe_duration(chosen) or 0.0
    max_start = max(0.0, total_sec - float(duration_seconds))
    start_offset = round(rng.uniform(0.0, max_start), 2) if max_start > 0 else 0.0

    result: Dict[str, Any] = {
        "source_path": str(chosen),
        "source_exists": chosen.exists(),
        "requested_seconds": duration_seconds,
        "start_offset_seconds": start_offset,
        "output_path": str(output_path) if output_path else None,
        "cut_executed": False,
    }

    if output_path and chosen.exists() and shutil.which("ffmpeg"):
        output_path.parent.mkdir(parents=True, exist_ok=True)
        cmd = [
            "ffmpeg", "-y",
            "-ss", str(start_offset),
            "-i", str(chosen),
            "-t", str(duration_seconds),
            "-c:v", "libx264", "-preset", "veryfast",
            "-c:a", "aac",
            str(output_path),
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        result["cut_executed"] = proc.returncode == 0
        if proc.returncode != 0:
            result["ffmpeg_error"] = proc.stderr[-400:]
    return result


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 Ad Video Segment Cutter")
    parser.add_argument("--config", type=Path, default=CONFIG_PATH)
    sub = parser.add_subparsers(dest="cmd", required=True)

    sc = sub.add_parser("set-paths")
    sc.add_argument("--pattern-a", required=True)
    sc.add_argument("--pattern-b", required=True)

    cut = sub.add_parser("cut")
    cut.add_argument("--seconds", type=int, default=60)
    cut.add_argument("--pattern", choices=["auto", "a", "b"], default="auto")
    cut.add_argument("--out", type=Path, default=None)
    cut.add_argument("--seed", type=int, default=None)

    args = parser.parse_args(argv)
    if args.cmd == "set-paths":
        print(json.dumps(save_config(args.pattern_a, args.pattern_b, args.config), ensure_ascii=False))
    elif args.cmd == "cut":
        print(json.dumps(plan_or_cut_ad_segment(args.seconds, args.out, args.pattern, args.config, args.seed), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
