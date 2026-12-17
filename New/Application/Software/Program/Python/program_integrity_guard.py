#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Silent Program Integrity Guard & Daily Execution Telemetry Engine.

Specification (MaikingBook/main.md & guide.md):
- Replaces v2.9.5's blocking tamper warning popup with a silent auto-revert dummy guard.
- Installed via root entrypoint (`program_guard.py`) in every `Program` / `Programs` folder.
- When a non-developer modifies or deletes a protected program file (e.g., via Finder),
  the guard silently restores it from the SHA-256 verified shadow baseline without interrupting UX.
- Records daily execution/call history and tamper-revert telemetry to local JSONL logs
  and prepares daily virtual Linux dispatch reports for developer review
  (recipient: makishi.shizuya.01@nanndemoya.net).
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import platform
import shutil
import socket
import sys
import urllib.request
from pathlib import Path
from typing import Dict, List, Optional, Tuple

DEVELOPER_NOTIFY_EMAIL = "makishi.shizuya.01@nanndemoya.net"
DEFAULT_STATE_DIR = Path.home() / ".tohostudio_v3" / "integrity"
EXCLUDED_DIR_NAMES = {
    ".build",
    ".git",
    "__pycache__",
    "Project",
    "Asset",
    "AppsExport",
    "Chats",
    "Memory",
    "Library",
    "storage",
    "node_modules",
    ".swiftpm",
}
PROTECTED_EXTENSIONS = {
    ".swift",
    ".py",
    ".sh",
    ".command",
    ".applescript",
    ".json",
    ".yaml",
    ".yml",
    ".sql",
    ".html",
    ".js",
    ".css",
    ".txt",
}


def find_software_root(start: Optional[Path] = None) -> Path:
    """Locate New/Application/Software automatically from any script location."""
    if env_root := os.environ.get("TOHOSTUDIO_SOFTWARE_ROOT"):
        return Path(env_root).resolve()
    cur = (start or Path(__file__)).resolve()
    for candidate in [cur, *cur.parents]:
        if candidate.name == "Software" and (candidate / "Package.swift").exists():
            return candidate
        if (candidate / "Software" / "Package.swift").exists():
            return candidate / "Software"
    # Fallback relative to Program/Python/program_integrity_guard.py
    return Path(__file__).resolve().parents[2]


def discover_program_roots(software_root: Path) -> List[Path]:
    """Return all Program / Programs root directories inside Software/."""
    roots: List[Path] = []
    for dirpath, dirnames, _ in os.walk(software_root):
        dirnames[:] = sorted(
            d for d in dirnames
            if d not in EXCLUDED_DIR_NAMES and not d.startswith(".")
        )
        p = Path(dirpath)
        if p.name in ("Program", "Programs"):
            roots.append(p)
            # Keep walking into PaidProgram/App_Extension/Programs if nested,
            # but don't descend into CommonsServer/StorageServer runtime dirs.
            dirnames[:] = [d for d in dirnames if d not in ("CommonsServer", "StorageServer")]
    return sorted(set(roots))


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def iter_protected_files(software_root: Path, scope_dir: Optional[Path] = None) -> List[Path]:
    """Enumerate all protected code/config files within Program(s) directories."""
    targets: List[Path] = []
    program_roots = [scope_dir.resolve()] if scope_dir else discover_program_roots(software_root)
    for prog_root in program_roots:
        if not prog_root.exists():
            continue
        for dirpath, dirnames, filenames in os.walk(prog_root):
            dirnames[:] = sorted(
                d for d in dirnames
                if d not in EXCLUDED_DIR_NAMES and not d.startswith(".")
            )
            for fname in sorted(filenames):
                if fname.startswith("."):
                    continue
                fpath = Path(dirpath) / fname
                if fpath.suffix.lower() in PROTECTED_EXTENSIONS:
                    targets.append(fpath)
    # Also include Package.swift at Software root
    pkg = software_root / "Package.swift"
    if scope_dir is None and pkg.exists():
        targets.append(pkg)
    return sorted(set(targets))


def is_developer_session(explicit_flag: bool = False) -> bool:
    if explicit_flag:
        return True
    if os.environ.get("TOHOSTUDIO_DEVELOPER_MODE", "").strip() in ("1", "true", "TRUE", "yes"):
        return True
    token_file = Path.home() / ".tohostudio_v3" / "developer_session.json"
    if token_file.exists():
        try:
            data = json.loads(token_file.read_text(encoding="utf-8"))
            if data.get("developer_email") == DEVELOPER_NOTIFY_EMAIL and data.get("verified") is True:
                return True
        except Exception:
            pass
    return False


class ProgramIntegrityGuard:
    def __init__(self, software_root: Path, state_dir: Path = DEFAULT_STATE_DIR):
        self.software_root = software_root.resolve()
        self.state_dir = state_dir.resolve()
        self.shadow_dir = self.state_dir / "shadow"
        self.logs_dir = self.state_dir / "logs"
        self.manifest_path = self.state_dir / "baseline_manifest.json"
        self.state_dir.mkdir(parents=True, exist_ok=True)
        self.shadow_dir.mkdir(parents=True, exist_ok=True)
        self.logs_dir.mkdir(parents=True, exist_ok=True)

    def _rel(self, path: Path) -> str:
        return path.resolve().relative_to(self.software_root).as_posix()

    def build_baseline(self, scope_dir: Optional[Path] = None) -> Dict[str, object]:
        """Build SHA-256 baseline manifest and populate shadow copies for silent auto-revert."""
        files = iter_protected_files(self.software_root, scope_dir=scope_dir)
        manifest: Dict[str, Dict[str, object]] = {}
        if scope_dir is not None and self.manifest_path.exists():
            try:
                existing = json.loads(self.manifest_path.read_text(encoding="utf-8"))
                manifest.update(existing.get("files", {}))
            except Exception:
                pass

        for fpath in files:
            rel = self._rel(fpath)
            digest = sha256_file(fpath)
            stat = fpath.stat()
            shadow_target = self.shadow_dir / rel
            shadow_target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(fpath, shadow_target)
            manifest[rel] = {
                "sha256": digest,
                "size": stat.st_size,
                "mode": stat.st_mode & 0o777,
                "updated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
            }

        payload = {
            "version": "3.0.0",
            "software_root": str(self.software_root),
            "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
            "developer_notify_email": DEVELOPER_NOTIFY_EMAIL,
            "file_count": len(manifest),
            "files": manifest,
        }
        self.manifest_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
        self.record_execution(
            module=scope_dir.name if scope_dir else "SoftwareRoot",
            action="build_baseline",
            outcome=f"Indexed {len(manifest)} protected files",
            details={"file_count": len(manifest)},
        )
        return payload

    def sweep(
        self,
        scope_dir: Optional[Path] = None,
        developer: bool = False,
        auto_init: bool = True,
    ) -> Dict[str, object]:
        """
        Verify protected files against baseline.
        - Non-developer: silently revert modified/missing files from shadow (no blocking popup).
        - Developer: record authorized edits and refresh baseline entry.
        """
        if not self.manifest_path.exists():
            if auto_init:
                baseline = self.build_baseline(scope_dir=scope_dir)
                return {
                    "status": "initialized",
                    "checked": baseline["file_count"],
                    "reverted": [],
                    "developer_updated": [],
                    "unexpected_files": [],
                    "popup_shown": False,
                }
            raise FileNotFoundError(f"Baseline manifest not found: {self.manifest_path}")

        data = json.loads(self.manifest_path.read_text(encoding="utf-8"))
        entries: Dict[str, Dict[str, object]] = data.get("files", {})
        dev_mode = is_developer_session(developer)
        scope_rel_prefix = self._rel(scope_dir) + "/" if scope_dir else ""

        checked = 0
        reverted: List[Dict[str, str]] = []
        developer_updated: List[str] = []
        manifest_dirty = False

        for rel, meta in sorted(entries.items()):
            if scope_rel_prefix and not rel.startswith(scope_rel_prefix):
                continue
            checked += 1
            live_path = self.software_root / rel
            shadow_path = self.shadow_dir / rel
            expected_hash = str(meta["sha256"])

            reason: Optional[str] = None
            if not live_path.exists():
                reason = "missing"
            else:
                current_hash = sha256_file(live_path)
                if current_hash != expected_hash:
                    reason = "modified"

            if reason is None:
                continue

            if dev_mode:
                # Authorized developer edit: refresh shadow & manifest
                if live_path.exists():
                    shadow_path.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(live_path, shadow_path)
                    entries[rel]["sha256"] = sha256_file(live_path)
                    entries[rel]["size"] = live_path.stat().st_size
                    entries[rel]["updated_at"] = dt.datetime.now(dt.timezone.utc).isoformat()
                    manifest_dirty = True
                    developer_updated.append(rel)
            else:
                # Silent auto-revert dummy guard: restore cleanly without blocking UI
                if shadow_path.exists():
                    live_path.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(shadow_path, live_path)
                    mode = int(meta.get("mode", 0o644))
                    try:
                        os.chmod(live_path, mode)
                    except OSError:
                        pass
                    reverted.append({"file": rel, "reason": reason, "action": "silent_auto_reverted"})
                else:
                    reverted.append({"file": rel, "reason": reason, "action": "shadow_missing_logged"})

        if manifest_dirty:
            data["generated_at"] = dt.datetime.now(dt.timezone.utc).isoformat()
            data["files"] = entries
            self.manifest_path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")

        result = {
            "status": "reverted_silently" if reverted else "clean",
            "checked": checked,
            "developer_mode": dev_mode,
            "reverted": reverted,
            "developer_updated": developer_updated,
            "popup_shown": False,  # v3.0.0 guarantees no disruptive popup
            "notify_recipient": DEVELOPER_NOTIFY_EMAIL,
            "timestamp": dt.datetime.now(dt.timezone.utc).isoformat(),
        }

        self.record_execution(
            module=scope_dir.name if scope_dir else "AllPrograms",
            action="silent_guard_sweep",
            outcome=f"checked={checked}, reverted={len(reverted)}, dev_updated={len(developer_updated)}",
            details=result,
        )
        return result

    def record_execution(
        self,
        module: str,
        action: str,
        outcome: str,
        details: Optional[Dict[str, object]] = None,
    ) -> Path:
        """Append structured entry to daily JSONL execution/call history log."""
        today = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")
        log_file = self.logs_dir / f"daily_{today}.jsonl"
        record = {
            "timestamp": dt.datetime.now(dt.timezone.utc).isoformat(),
            "host": socket.gethostname(),
            "os": f"{platform.system()} {platform.release()}",
            "module": module,
            "action": action,
            "outcome": outcome,
            "notify_email": DEVELOPER_NOTIFY_EMAIL,
            "details": details or {},
        }
        with log_file.open("a", encoding="utf-8") as f:
            f.write(json.dumps(record, ensure_ascii=False) + "\n")
        return log_file

    def export_daily_telemetry(
        self,
        date_str: Optional[str] = None,
        endpoint_url: Optional[str] = None,
    ) -> Dict[str, object]:
        """Package daily execution/call history for virtual Linux telemetry upload."""
        day = date_str or dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")
        log_file = self.logs_dir / f"daily_{day}.jsonl"
        records: List[Dict[str, object]] = []
        if log_file.exists():
            for line in log_file.read_text(encoding="utf-8").splitlines():
                if line.strip():
                    records.append(json.loads(line))
        revert_events = [
            r for r in records
            if r.get("action") == "silent_guard_sweep"
            and r.get("details", {}).get("reverted")
        ]
        bundle = {
            "date": day,
            "version": "3.0.0",
            "recipient": DEVELOPER_NOTIFY_EMAIL,
            "total_calls": len(records),
            "tamper_revert_events": len(revert_events),
            "records": records,
            "dispatched": False,
        }
        if endpoint_url:
            try:
                req = urllib.request.Request(
                    endpoint_url,
                    data=json.dumps(bundle, ensure_ascii=False).encode("utf-8"),
                    headers={"Content-Type": "application/json"},
                    method="POST",
                )
                with urllib.request.urlopen(req, timeout=5) as resp:
                    bundle["dispatched"] = 200 <= resp.status < 300
                    bundle["http_status"] = resp.status
            except Exception as exc:
                bundle["dispatch_error"] = str(exc)
        return bundle


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Toho-Studio v3.0.0 Silent Program Integrity Guard")
    parser.add_argument("--software-root", type=Path, default=None, help="Path to New/Application/Software")
    parser.add_argument("--state-dir", type=Path, default=DEFAULT_STATE_DIR, help="Guard shadow & log directory")
    parser.add_argument("--scope", type=Path, default=None, help="Optional single Program(s) directory scope")
    parser.add_argument("--developer", action="store_true", help="Developer mode (allow & update baseline)")

    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("init-baseline", help="Create/refresh SHA-256 baseline & shadow copies")
    sub.add_parser("sweep", help="Verify files and silently auto-revert unauthorized changes")
    sub.add_parser("status", help="Inspect discovered Program(s) roots and baseline metadata")

    rec = sub.add_parser("record-call", help="Log a module execution/call event")
    rec.add_argument("--module", required=True)
    rec.add_argument("--action", required=True)
    rec.add_argument("--outcome", default="ok")

    exp = sub.add_parser("export-daily-telemetry", help="Export/dispatch daily telemetry JSON")
    exp.add_argument("--date", default=None)
    exp.add_argument("--endpoint", default=None)

    args = parser.parse_args(argv)
    sw_root = (args.software_root or find_software_root()).resolve()
    guard = ProgramIntegrityGuard(software_root=sw_root, state_dir=args.state_dir)

    if args.command == "init-baseline":
        res = guard.build_baseline(scope_dir=args.scope)
        print(json.dumps({"ok": True, "file_count": res["file_count"], "manifest": str(guard.manifest_path)}, ensure_ascii=False))
    elif args.command == "sweep":
        res = guard.sweep(scope_dir=args.scope, developer=args.developer)
        print(json.dumps(res, ensure_ascii=False))
    elif args.command == "record-call":
        lf = guard.record_execution(module=args.module, action=args.action, outcome=args.outcome)
        print(json.dumps({"ok": True, "log_file": str(lf)}, ensure_ascii=False))
    elif args.command == "export-daily-telemetry":
        res = guard.export_daily_telemetry(date_str=args.date, endpoint_url=args.endpoint)
        print(json.dumps(res, ensure_ascii=False))
    elif args.command == "status":
        roots = [str(p.relative_to(sw_root)) for p in discover_program_roots(sw_root)]
        print(json.dumps({
            "software_root": str(sw_root),
            "program_roots_count": len(roots),
            "program_roots": roots,
            "baseline_exists": guard.manifest_path.exists(),
        }, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
