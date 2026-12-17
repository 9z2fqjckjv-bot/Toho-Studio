#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — Debug Terminal & System Telemetry Console
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOFTWARE_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
LOG_DIR="${HOME}/.tohostudio_v3/logs"

echo "============================================================"
echo " Toho-Studio v3.0.0 — デバッグコンソール"
echo " Software Root: ${SOFTWARE_DIR}"
echo "============================================================"

echo "--- [1] プログラム構成＆自動復元ダミーガード状態 ---"
python3 "${SOFTWARE_DIR}/Program/Python/program_integrity_guard.py" \
  --software-root "${SOFTWARE_DIR}" status

echo ""
echo "--- [2] ディスク容量 ---"
df -h "${SOFTWARE_DIR}"

echo ""
echo "--- [3] 最新ログ (${LOG_DIR}) ---"
if [[ -d "${LOG_DIR}" ]]; then
  ls -lt "${LOG_DIR}" | head -n 10
else
  echo "(ログはまだ生成されていません)"
fi
