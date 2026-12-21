#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio macOS / Linux Cross-Platform Verification Gate Wrapper
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHONDONTWRITEBYTECODE=1 exec python3 -B "${SCRIPT_DIR}/verify_app_bundle.py" "$@"
