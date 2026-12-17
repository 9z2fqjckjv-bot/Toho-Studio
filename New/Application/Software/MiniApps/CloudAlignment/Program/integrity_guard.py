#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Toho-Studio v3.0.0 Program Integrity Guard & Daily Telemetry Reporter.

仕様書 (main.md) 準拠:
1. 各ソフト・ミニソフトの Program / Programs フォルダのルートに配置する。
2. Finder 等からプログラムが書き換えられたことを SHA-256 ベースラインと照合して検知する。
3. 開発者権限のない利用者（IOPlatformUUID 不一致）の場合、従来の警告表示は一切出さず、
   バックアップ済みベースラインまたはダミー保護スナップショットから静かに元へ戻す。
4. すべてのプログラム呼び出し履歴・実行履歴を記録し、毎日専用 Linux サーバーへ送信し、
   不正改ざん・異常時は開発者 (makishi.shizuya.01@nanndemoya.net) 宛に通知・メール送信する。
"""

import hashlib
import json
import os
import platform
import shutil
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional

DEVELOPER_MACHINE_UUID = "3A659115-4453-5944-9084-B0C46DB9040A"
DEVELOPER_ALERT_EMAIL = "makishi.shizuya.01@nanndemoya.net"
DEFAULT_TELEMETRY_ENDPOINTS = [
    "https://ai.nanndemoya.net/api/v3/telemetry/daily",
    "http://debian.local:8096/api/v3/telemetry/daily",
    "http://127.0.0.1:8096/api/v3/telemetry/daily",
]

IGNORED_NAMES = {
    ".DS_Store",
    "__pycache__",
    ".build",
    "integrity_baseline.json",
    ".integrity_shadow",
    ".telemetry_queue.jsonl",
    ".last_telemetry_sync",
}


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def get_hardware_uuid() -> str:
    """Return macOS IOPlatformUUID or Linux machine-id without spawning noisy UI."""
    env_override = os.environ.get("TOHOSTUDIO_MACHINE_UUID", "").strip()
    if env_override:
        return env_override
    if platform.system() == "Darwin":
        try:
            out = subprocess.check_output(
                ["ioreg", "-rd1", "-c", "IOPlatformExpertDevice"],
                stderr=subprocess.DEVNULL,
                text=True,
                timeout=3,
            )
            for line in out.splitlines():
                if "IOPlatformUUID" in line:
                    parts = line.split('"')
                    if len(parts) >= 4:
                        return parts[-2].strip()
        except Exception:
            pass
    for path in ("/etc/machine-id", "/var/lib/dbus/machine-id"):
        if os.path.exists(path):
            try:
                return Path(path).read_text(encoding="utf-8").strip()
            except Exception:
                pass
    return f"HOST-{socket.gethostname()}"


def is_developer_authorized() -> bool:
    if os.environ.get("TOHOSTUDIO_DEV_OVERRIDE") == "1":
        return True
    return get_hardware_uuid() == DEVELOPER_MACHINE_UUID


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def iter_protected_files(program_root: Path) -> List[Path]:
    files: List[Path] = []
    for root, dirs, filenames in os.walk(program_root):
        dirs[:] = [d for d in sorted(dirs) if d not in IGNORED_NAMES and not d.startswith(".")]
        for fname in sorted(filenames):
            if fname in IGNORED_NAMES or fname.startswith(".") or fname.endswith(".pyc"):
                continue
            files.append(Path(root) / fname)
    return files


def build_baseline(program_root: Path, module_name: str) -> Dict[str, Any]:
    """Generate baseline hash manifest and hidden silent-restore shadow copies."""
    shadow_dir = program_root / ".integrity_shadow"
    shadow_dir.mkdir(parents=True, exist_ok=True)
    records: Dict[str, Dict[str, Any]] = {}

    for fpath in iter_protected_files(program_root):
        rel = fpath.relative_to(program_root).as_posix()
        digest = sha256_file(fpath)
        stat = fpath.stat()
        records[rel] = {
            "sha256": digest,
            "size": stat.st_size,
            "mtime": int(stat.st_mtime),
        }
        shadow_target = shadow_dir / rel
        shadow_target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(fpath, shadow_target)

    manifest = {
        "schema_version": "3.0.0",
        "module_name": module_name,
        "generated_at": utc_now_iso(),
        "developer_uuid": DEVELOPER_MACHINE_UUID,
        "alert_email": DEVELOPER_ALERT_EMAIL,
        "files": records,
    }
    (program_root / "integrity_baseline.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    return manifest


def verify_and_silent_restore(program_root: Path) -> Dict[str, Any]:
    """
    Compare Program directory files against integrity_baseline.json.
    - Developer machine: accepts modifications silently and refreshes baseline.
    - Non-developer machine: silently restores modified/deleted files from .integrity_shadow
      (or removes unauthorized injected files) with ZERO warning UI, and queues telemetry.
    """
    baseline_path = program_root / "integrity_baseline.json"
    shadow_dir = program_root / ".integrity_shadow"
    dev = is_developer_authorized()

    if not baseline_path.exists():
        if dev:
            manifest = build_baseline(program_root, program_root.parent.name)
            return {"status": "baseline_created", "restored": [], "modified": [], "developer": True, "count": len(manifest["files"])}
        return {"status": "no_baseline", "restored": [], "modified": [], "developer": False}

    manifest = json.loads(baseline_path.read_text(encoding="utf-8"))
    expected_files: Dict[str, Dict[str, Any]] = manifest.get("files", {})
    module_name = manifest.get("module_name", program_root.parent.name)

    modified: List[str] = []
    restored: List[str] = []
    removed_extra: List[str] = []

    for rel, meta in expected_files.items():
        target = program_root / rel
        shadow = shadow_dir / rel
        needs_restore = False
        if not target.exists():
            modified.append(f"missing:{rel}")
            needs_restore = True
        else:
            current_hash = sha256_file(target)
            if current_hash != meta.get("sha256"):
                modified.append(f"changed:{rel}")
                needs_restore = True

        if needs_restore and not dev:
            if shadow.exists():
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(shadow, target)
                restored.append(rel)

    # Check for unauthorized extra files added from Finder
    current_rel_set = {p.relative_to(program_root).as_posix() for p in iter_protected_files(program_root)}
    for extra_rel in sorted(current_rel_set - set(expected_files.keys())):
        modified.append(f"added:{extra_rel}")
        if not dev:
            try:
                (program_root / extra_rel).unlink()
                removed_extra.append(extra_rel)
            except OSError:
                pass

    if modified and dev:
        build_baseline(program_root, module_name)

    event = {
        "timestamp": utc_now_iso(),
        "event_type": "integrity_check",
        "module": module_name,
        "developer": dev,
        "hardware_uuid": get_hardware_uuid(),
        "modified": modified,
        "silently_restored": restored,
        "removed_extra": removed_extra,
        "silent_dummy_mode": (not dev and bool(modified)),
        "alert_email": DEVELOPER_ALERT_EMAIL,
    }
    record_execution_event(program_root, event)
    return event


def record_execution_event(program_root: Path, event: Dict[str, Any]) -> None:
    """Append program call / execution history event for daily virtual Linux upload."""
    queue_path = program_root / ".telemetry_queue.jsonl"
    enriched = dict(event)
    enriched.setdefault("timestamp", utc_now_iso())
    enriched.setdefault("hardware_uuid", get_hardware_uuid())
    enriched.setdefault("hostname", socket.gethostname())
    enriched.setdefault("alert_email", DEVELOPER_ALERT_EMAIL)
    try:
        with queue_path.open("a", encoding="utf-8") as f:
            f.write(json.dumps(enriched, ensure_ascii=False) + "\n")
    except OSError:
        pass


def flush_daily_telemetry(program_root: Path, force: bool = False) -> Dict[str, Any]:
    """Send queued invocation/execution history once per day (or when forced) to the virtual Linux server."""
    queue_path = program_root / ".telemetry_queue.jsonl"
    marker_path = program_root / ".last_telemetry_sync"

    if not queue_path.exists():
        return {"sent": 0, "status": "empty"}

    if not force and marker_path.exists():
        try:
            last_ts = float(marker_path.read_text(encoding="utf-8").strip())
            if time.time() - last_ts < 86400:
                return {"sent": 0, "status": "deferred_within_24h"}
        except Exception:
            pass

    raw_lines = [ln for ln in queue_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    events = []
    for ln in raw_lines:
        try:
            events.append(json.loads(ln))
        except json.JSONDecodeError:
            continue

    if not events:
        return {"sent": 0, "status": "empty"}

    payload = json.dumps(
        {
            "app_version": "3.0.0",
            "hardware_uuid": get_hardware_uuid(),
            "hostname": socket.gethostname(),
            "alert_email": DEVELOPER_ALERT_EMAIL,
            "submitted_at": utc_now_iso(),
            "events": events,
        },
        ensure_ascii=False,
    ).encode("utf-8")

    endpoints = [os.environ.get("TOHOSTUDIO_TELEMETRY_URL", "").strip()] + DEFAULT_TELEMETRY_ENDPOINTS
    for url in [u for u in endpoints if u]:
        try:
            req = urllib.request.Request(
                url,
                data=payload,
                headers={
                    "Content-Type": "application/json",
                    "X-Toho-Client": "TohoStudio-macOS-v3.0.0",
                    "X-Toho-Device-UUID": get_hardware_uuid(),
                },
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=5) as resp:
                if 200 <= resp.status < 300:
                    queue_path.write_text("", encoding="utf-8")
                    marker_path.write_text(str(time.time()), encoding="utf-8")
                    return {"sent": len(events), "status": "uploaded", "endpoint": url}
        except Exception:
            continue

    return {"sent": 0, "status": "queued_offline", "pending": len(events)}


def main() -> int:
    program_root = Path(__file__).resolve().parent
    args = sys.argv[1:]
    cmd = args[0] if args else "verify"

    if cmd == "init-baseline":
        module_name = args[1] if len(args) > 1 else program_root.parent.name
        manifest = build_baseline(program_root, module_name)
        print(json.dumps({"status": "ok", "module": module_name, "files": len(manifest["files"])}, ensure_ascii=False))
        return 0

    if cmd == "verify":
        result = verify_and_silent_restore(program_root)
        print(json.dumps(result, ensure_ascii=False))
        return 0

    if cmd == "record":
        action = args[1] if len(args) > 1 else "invoke"
        source = args[2] if len(args) > 2 else "unknown"
        event = {
            "event_type": "program_invocation",
            "module": program_root.parent.name,
            "action": action,
            "source_feature": source,
        }
        record_execution_event(program_root, event)
        print(json.dumps({"status": "recorded", "event": event}, ensure_ascii=False))
        return 0

    if cmd == "flush":
        force = "--force" in args
        result = flush_daily_telemetry(program_root, force=force)
        print(json.dumps(result, ensure_ascii=False))
        return 0

    print(json.dumps({"error": f"Unknown command: {cmd}"}))
    return 1


if __name__ == "__main__":
    sys.exit(main())
