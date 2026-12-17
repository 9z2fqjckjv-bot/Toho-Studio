#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — gcloud Virtual Linux SSH / Auth Node Connector
# ==============================================================================
set -euo pipefail

PROJECT="${TOHOSTUDIO_GCP_PROJECT:-}"
ZONE="${TOHOSTUDIO_GCP_ZONE:-asia-northeast1-a}"
INSTANCE="${TOHOSTUDIO_GCP_INSTANCE:-tohostudio-linux}"
LOCAL_PORT="${TOHOSTUDIO_LINUX_PORT:-8791}"
REMOTE_PORT="8791"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT="$2"; shift 2 ;;
    --zone) ZONE="$2"; shift 2 ;;
    --instance) INSTANCE="$2"; shift 2 ;;
    --local-port) LOCAL_PORT="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "${PROJECT}" ]]; then
  echo "[ERROR] --project または環境変数 TOHOSTUDIO_GCP_PROJECT を指定してください。" >&2
  exit 1
fi

CMD=(
  gcloud compute ssh "${INSTANCE}"
  --project="${PROJECT}"
  --zone="${ZONE}"
  --tunnel-through-iap
  -- -N -L "127.0.0.1:${LOCAL_PORT}:127.0.0.1:${REMOTE_PORT}"
)

echo "[gcloud] Executing: ${CMD[*]}"
if [[ "${DRY_RUN:-0}" == "1" ]]; then
  exit 0
fi
exec "${CMD[@]}"
