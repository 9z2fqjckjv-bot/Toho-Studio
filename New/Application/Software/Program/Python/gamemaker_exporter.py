#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — GameMaker (.tsgm) Multi-Engine Project Exporter.

Specification (GameMaker.key):
Exports Toho-Studio GameMaker Blockly + Scene JSON (`.tsgm`) projects into:
- Unity (C# MonoBehaviour + scene JSON + manifest)
- Unreal Engine (`.uproject` + Blueprint JSON + DefaultGame.ini)
- Godot Engine 4 (`project.godot` + `MainScene.tscn` + `main.gd`)
- Web HTML5 (standalone playable `index.html`)
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path
from typing import Any, Dict, List, Optional


def _safe_ident(name: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_]", "_", name)
    if not cleaned or cleaned[0].isdigit():
        cleaned = "TohoGame_" + cleaned
    return cleaned


def export_unity(project: Dict[str, Any], out_dir: Path) -> List[str]:
    out_dir.mkdir(parents=True, exist_ok=True)
    title = project.get("title", "TohoDanmaku")
    cls = _safe_ident(title)
    scripts_dir = out_dir / "Assets" / "Scripts"
    scripts_dir.mkdir(parents=True, exist_ok=True)
    cs_path = scripts_dir / f"{cls}Controller.cs"
    cs_code = f"""using UnityEngine;

namespace TohoStudio.Generated {{
    public class {cls}Controller : MonoBehaviour {{
        public string projectTitle = "{title}";
        public float playerSpeed = {float(project.get("player_speed", 5.0))}f;
        public int targetFPS = {int(project.get("target_fps", 60))};

        void Start() {{
            Application.targetFrameRate = targetFPS;
            Debug.Log("[Toho-Studio v3.0.0] Loaded Unity scene: " + projectTitle);
        }}

        void Update() {{
            float h = Input.GetAxis("Horizontal");
            float v = Input.GetAxis("Vertical");
            transform.Translate(new Vector3(h, v, 0f) * playerSpeed * Time.deltaTime);
        }}
    }}
}}
"""
    cs_path.write_text(cs_code, encoding="utf-8")
    scene_json = out_dir / "Assets" / "TohoGameScene.json"
    scene_json.write_text(json.dumps(project, ensure_ascii=False, indent=2), encoding="utf-8")
    return [str(cs_path), str(scene_json)]


def export_unreal(project: Dict[str, Any], out_dir: Path) -> List[str]:
    out_dir.mkdir(parents=True, exist_ok=True)
    title = project.get("title", "TohoDanmaku")
    ident = _safe_ident(title)
    uproject = out_dir / f"{ident}.uproject"
    uproject.write_text(json.dumps({
        "FileVersion": 3,
        "EngineAssociation": "5.4",
        "Category": "TohoStudioV3",
        "Description": f"Exported from Toho-Studio v3.0.0 GameMaker: {title}",
        "Modules": [{"Name": ident, "Type": "Runtime", "LoadingPhase": "Default"}],
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    bp = out_dir / "Content" / "TohoBlueprints" / f"BP_{ident}.json"
    bp.parent.mkdir(parents=True, exist_ok=True)
    bp.write_text(json.dumps({
        "blueprint_name": f"BP_{ident}",
        "blocks": project.get("blocks", []),
        "scenes": project.get("scenes", []),
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    ini = out_dir / "Config" / "DefaultGame.ini"
    ini.parent.mkdir(parents=True, exist_ok=True)
    ini.write_text(f"[/Script/EngineSettings.GeneralProjectSettings]\nProjectName={title}\n", encoding="utf-8")
    return [str(uproject), str(bp), str(ini)]


def export_godot(project: Dict[str, Any], out_dir: Path) -> List[str]:
    out_dir.mkdir(parents=True, exist_ok=True)
    title = project.get("title", "TohoDanmaku")
    speed = float(project.get("player_speed", 240.0))
    proj_cfg = out_dir / "project.godot"
    proj_cfg.write_text(
        f'config_version=5\n\n[application]\nconfig/name="{title}"\nrun/main_scene="res://MainScene.tscn"\n',
        encoding="utf-8",
    )
    gd_path = out_dir / "main.gd"
    gd_path.write_text(
        f"""extends Node2D

var speed: float = {speed}

func _ready() -> void:
\tprint("Toho-Studio v3.0.0 Godot Export Ready: {title}")

func _process(delta: float) -> void:
\tvar dir := Vector2(
\t\tInput.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
\t\tInput.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
\t)
\tposition += dir.normalized() * speed * delta
""",
        encoding="utf-8",
    )
    tscn = out_dir / "MainScene.tscn"
    tscn.write_text(
        '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://main.gd" id="1"]\n\n[node name="Main" type="Node2D"]\nscript = ExtResource("1")\n',
        encoding="utf-8",
    )
    return [str(proj_cfg), str(gd_path), str(tscn)]


def export_web(project: Dict[str, Any], out_dir: Path) -> List[str]:
    out_dir.mkdir(parents=True, exist_ok=True)
    title = project.get("title", "TohoDanmaku")
    html_path = out_dir / "index.html"
    html_path.write_text(
        f"""<!DOCTYPE html>
<html lang="ja">
<head>
<meta charset="utf-8" />
<title>{title} — Toho-Studio v3.0.0 GameMaker</title>
<style>
  body {{ margin:0; background:#11131d; color:#fff; font-family:system-ui,sans-serif; display:flex; flex-direction:column; align-items:center; justify-content:center; height:100vh; }}
  canvas {{ border:2px solid #7c5cff; background:#181b2c; border-radius:8px; }}
</style>
</head>
<body>
  <h3>{title} (Toho-Studio v3.0.0 Web Export)</h3>
  <canvas id="game" width="640" height="480"></canvas>
  <script>
    const c = document.getElementById('game'), ctx = c.getContext('2d');
    let px = 320, py = 400; const keys = {{}};
    addEventListener('keydown', e => keys[e.key] = true);
    addEventListener('keyup', e => keys[e.key] = false);
    function loop() {{
      if (keys.ArrowLeft) px -= 4; if (keys.ArrowRight) px += 4;
      if (keys.ArrowUp) py -= 4; if (keys.ArrowDown) py += 4;
      ctx.clearRect(0, 0, c.width, c.height);
      ctx.fillStyle = '#ff5a79'; ctx.beginPath(); ctx.arc(px, py, 10, 0, Math.PI*2); ctx.fill();
      requestAnimationFrame(loop);
    }}
    loop();
  </script>
</body>
</html>
""",
        encoding="utf-8",
    )
    return [str(html_path)]


def export_project(tsgm_path: Path, engine: str, out_dir: Path) -> Dict[str, Any]:
    project = json.loads(tsgm_path.read_text(encoding="utf-8"))
    exporters = {
        "unity": export_unity,
        "unreal": export_unreal,
        "godot": export_godot,
        "web": export_web,
    }
    if engine not in exporters:
        raise ValueError(f"Unsupported engine: {engine}")
    files = exporters[engine](project, out_dir)
    return {"ok": True, "engine": engine, "files": files}


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 GameMaker Exporter")
    parser.add_argument("tsgm", type=Path)
    parser.add_argument("--engine", choices=["unity", "unreal", "godot", "web"], required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(argv)
    print(json.dumps(export_project(args.tsgm, args.engine, args.out), ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
