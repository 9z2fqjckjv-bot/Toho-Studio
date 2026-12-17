#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — Daily Execution & Tamper Telemetry Uploader (gcloud)
# Developer Notification Recipient: makishi.shizuya.01@nanndemoya.net
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOFTWARE_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
TODAY="$(date -u +%Y-%m-%d)"
OUT_JSON="${HOME}/.tohostudio_v3/logs/telemetry_bundle_${TODAY}.json"
mkdir -p "$(dirname "${OUT_JSON}")"

python3 "${SOFTWARE_DIR}/Program/Python/program_integrity_guard.py" \
  --software-root "${SOFTWARE_DIR}" \
  export-daily-telemetry --date "${TODAY}" > "${OUT_JSON}"

echo "[OK] Daily telemetry exported: ${OUT_JSON}"

if [[ -n "${TOHOSTUDIO_TELEMETRY_GCS_BUCKET:-}" ]] && command -v gcloud >/dev/null 2>&1; then
  DEST="gs://${TOHOSTUDIO_TELEMETRY_GCS_BUCKET}/tohostudio-v3/telemetry/${TODAY}_$(hostname).json"
  echo "[gcloud] Uploading telemetry -> ${DEST}"
  gcloud storage cp "${OUT_JSON}" "${DEST}"
elif [[ -n "${TOHOSTUDIO_GCP_PROJECT:-}" && -n "${TOHOSTUDIO_GCP_INSTANCE:-}" ]] && command -v gcloud >/dev/null 2>&1; then
  ZONE="${TOHOSTUDIO_GCP_ZONE:-asia-northeast1-a}"
  echo "[gcloud] Copying telemetry to Virtual Linux (${TOHOSTUDIO_GCP_INSTANCE})..."
  gcloud compute scp --tunnel-through-iap \
    --project="${TOHOSTUDIO_GCP_PROJECT}" \
    --zone="${ZONE}" \
    "${OUT_JSON}" \
    "${TOHOSTUDIO_GCP_INSTANCE}:~/tohostudio_telemetry/"
else
  echo "[INFO] クラウド送信先未設定のためローカルアーカイブのみ保持しました。"
fi
