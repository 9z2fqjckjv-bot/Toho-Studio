#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — One-Click Desktop Launcher
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOFTWARE_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
APP_ROOT="$(cd "${SOFTWARE_DIR}/.." && pwd)"
LOG_DIR="${HOME}/.tohostudio_v3/logs"
mkdir -p "${LOG_DIR}"
RUN_LOG="${LOG_DIR}/launch_$(date +%Y%m%d_%H%M%S).log"

export TOHOSTUDIO_BASE_PATH="${APP_ROOT}"
export TOHOSTUDIO_SOFTWARE_ROOT="${SOFTWARE_DIR}"

echo "[Toho-Studio v3.0.0] Base Path: ${TOHOSTUDIO_BASE_PATH}" | tee -a "${RUN_LOG}"

# 1. Run silent auto-revert program integrity sweep (no blocking popups)
if command -v python3 >/dev/null 2>&1; then
  python3 "${SOFTWARE_DIR}/Program/Python/program_integrity_guard.py" \
    --software-root "${SOFTWARE_DIR}" \
    sweep >> "${RUN_LOG}" 2>&1 || true
fi

# 2. Launch compiled .app bundle if present, else SwiftPM executable
APP_BUNDLE="${APP_ROOT}/Toho-Studio.app"
if [[ -d "${APP_BUNDLE}" && "$(uname -s)" == "Darwin" ]]; then
  echo "[Toho-Studio v3.0.0] Launching ${APP_BUNDLE}" | tee -a "${RUN_LOG}"
  open "${APP_BUNDLE}"
elif command -v swift >/dev/null 2>&1; then
  echo "[Toho-Studio v3.0.0] Launching via SwiftPM..." | tee -a "${RUN_LOG}"
  cd "${SOFTWARE_DIR}"
  exec swift run TohoStudio 2>&1 | tee -a "${RUN_LOG}"
else
  echo "[WARN] Toho-Studio.app または swift ツールチェーンが見つかりません。" | tee -a "${RUN_LOG}"
  echo "       macOS では RepositoryData/install_v3.0.0.command を実行してビルドしてください。" | tee -a "${RUN_LOG}"
  exit 1
fi
