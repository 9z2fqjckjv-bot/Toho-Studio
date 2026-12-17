#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — Virtual Mac <-> Virtual Linux Connector (`connect.command`)
# Specification: MaikingBook/main.md & guide.md (仮想Linux接続)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
GCLOUD_DIR="$(cd "${SCRIPT_DIR}/../Gcloud" && pwd)"
PYTHON_DIR="$(cd "${SCRIPT_DIR}/../Python" && pwd)"
CONFIG_FILE="${HOME}/.tohostudio_v3/virtual_linux_connection.env"
mkdir -p "$(dirname "${CONFIG_FILE}")"

echo "============================================================"
echo " Toho-Studio v3.0.0 — 仮想Linux接続プログラム (connect.command)"
echo "============================================================"

if [[ -f "${CONFIG_FILE}" ]]; then
  # shellcheck disable=SC1090
  source "${CONFIG_FILE}"
fi

LINUX_MODE="${TOHOSTUDIO_LINUX_MODE:-local_daemon}"
LINUX_HOST="${TOHOSTUDIO_LINUX_HOST:-127.0.0.1}"
LINUX_PORT="${TOHOSTUDIO_LINUX_PORT:-8791}"
GCP_PROJECT="${TOHOSTUDIO_GCP_PROJECT:-}"
GCP_ZONE="${TOHOSTUDIO_GCP_ZONE:-asia-northeast1-a}"
GCP_INSTANCE="${TOHOSTUDIO_GCP_INSTANCE:-tohostudio-linux}"

echo "[INFO] 接続モード : ${LINUX_MODE}"
echo "[INFO] 認証ノード : ${LINUX_HOST}:${LINUX_PORT}"

if [[ "${LINUX_MODE}" == "gcloud" && -n "${GCP_PROJECT}" ]]; then
  echo "[STEP] gcloud SSH トンネルを開始します (${GCP_PROJECT}/${GCP_ZONE}/${GCP_INSTANCE})..."
  exec "${GCLOUD_DIR}/gcloud_connect_linux.sh" \
    --project "${GCP_PROJECT}" \
    --zone "${GCP_ZONE}" \
    --instance "${GCP_INSTANCE}" \
    --local-port "${LINUX_PORT}"
elif [[ "${LINUX_MODE}" == "ssh" && -n "${TOHOSTUDIO_SSH_TARGET:-}" ]]; then
  echo "[STEP] SSH ポートフォワーディングを開始します (${TOHOSTUDIO_SSH_TARGET})..."
  exec ssh -N -L "${LINUX_PORT}:127.0.0.1:8791" "${TOHOSTUDIO_SSH_TARGET}"
else
  echo "[STEP] ローカル Local_Security_Linux 認証デーモンを検証/起動します..."
  if [[ "${1:-}" == "--check" ]]; then
    python3 "${PYTHON_DIR}/program_integrity_guard.py" status
    echo "[OK] ローカル検証モード完了"
    exit 0
  fi
  echo "[INFO] 停止するには Ctrl+C を押してください。"
  exec python3 "${PYTHON_DIR}/linux_auth_daemon.py" serve --host "${LINUX_HOST}" --port "${LINUX_PORT}"
fi
