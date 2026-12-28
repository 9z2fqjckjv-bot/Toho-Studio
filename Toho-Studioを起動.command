#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
export TOHOSTUDIO_BASE_PATH="${SCRIPT_DIR}"
nohup "${SCRIPT_DIR}/Application/Toho-Studio.app/Contents/MacOS/TohoStudio" >/dev/null 2>&1 &
