#!/usr/bin/env python3
"""
Toho-Studio v3.0.0 — Root Program Silent Auto-Revert Dummy Guard Entrypoint.
Module Scope: MiniApps/Storage&PerformanceSaver/Program

Delegates to `Software/Program/Python/program_integrity_guard.py` to silently verify
and auto-revert unauthorized edits inside this Program(s) directory without showing
blocking popups, while recording daily execution telemetry for developer audit.
"""

from __future__ import annotations

import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def _locate_common_python() -> Path:
    for parent in [HERE, *HERE.parents]:
        cand = parent / "Program" / "Python" / "program_integrity_guard.py"
        if cand.exists():
            return cand.parent
    raise FileNotFoundError("Could not locate Software/Program/Python/program_integrity_guard.py")


def main() -> int:
    common_py = _locate_common_python()
    if str(common_py) not in sys.path:
        sys.path.insert(0, str(common_py))
    import program_integrity_guard as guard_mod

    argv = sys.argv[1:]
    if not argv:
        argv = ["sweep"]
    # Scope execution to this Program(s) folder unless explicitly overridden
    if "--scope" not in argv and argv[0] in ("sweep", "init-baseline"):
        argv = ["--scope", str(HERE), *argv]
    return guard_mod.main(argv)


if __name__ == "__main__":
    raise SystemExit(main())
