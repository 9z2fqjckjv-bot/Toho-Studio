#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — Multi-Service IAP Tunnel Console (AI / Store / Storage / Auth)
# Ports:
#   8787 -> TohoAIStudio Gateway
#   8788 -> Open Commons Store Server
#   8789 -> CloudAlignment Storage Server
#   8791 -> Local_Security_Linux Auth Daemon
# ==============================================================================
set -euo pipefail

PROJECT="${TOHOSTUDIO_GCP_PROJECT:-}"
ZONE="${TOHOSTUDIO_GCP_ZONE:-asia-northeast1-a}"
INSTANCE="${TOHOSTUDIO_GCP_INSTANCE:-tohostudio-linux}"

if [[ "${1:-}" == "--dry-run" ]]; then
  echo "[DRY-RUN] gcloud compute ssh ${INSTANCE} --project=${PROJECT:-<PROJECT>} --zone=${ZONE} --tunnel-through-iap -- -N -L 8787:127.0.0.1:8787 -L 8788:127.0.0.1:8788 -L 8789:127.0.0.1:8789 -L 8791:127.0.0.1:8791"
  exit 0
fi

if [[ -z "${PROJECT}" ]]; then
  echo "[ERROR] 環境変数 TOHOSTUDIO_GCP_PROJECT を設定してください。" >&2
  exit 1
fi

exec gcloud compute ssh "${INSTANCE}" \
  --project="${PROJECT}" \
  --zone="${ZONE}" \
  --tunnel-through-iap \
  -- -N \
  -L "127.0.0.1:8787:127.0.0.1:8787" \
  -L "127.0.0.1:8788:127.0.0.1:8788" \
  -L "127.0.0.1:8789:127.0.0.1:8789" \
  -L "127.0.0.1:8791:127.0.0.1:8791"
