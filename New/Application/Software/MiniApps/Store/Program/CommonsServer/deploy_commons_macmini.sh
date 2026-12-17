#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# TohoStudio Open Commons - MacMini (debian.local) Automated Deployment Script
# Deploys:
#   1. tohostudio-commons-server.service  (0.0.0.0:8097 - Public DB/Store API)
#   2. tohostudio-commons-console.service (127.0.0.1:8098 - Private Admin Console)
# ============================================================================

REMOTE_HOST="${1:-macmini}"
REMOTE_DIR="/opt/tohostudio-commons"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "=== [1/4] Preparing ${REMOTE_DIR} on ${REMOTE_HOST} ==="
ssh "${REMOTE_HOST}" "sudo mkdir -p ${REMOTE_DIR}/storage && sudo chown -R \$(whoami):\$(whoami) ${REMOTE_DIR}"

echo "=== [2/4] Transferring Open Commons Server & Admin Console files ==="
scp "${SCRIPT_DIR}/requirements.txt" \
    "${SCRIPT_DIR}/network_guard.py" \
    "${SCRIPT_DIR}/quarantine_pipeline.py" \
    "${SCRIPT_DIR}/commons_db.py" \
    "${SCRIPT_DIR}/commons_server.py" \
    "${SCRIPT_DIR}/console_server.py" \
    "${SCRIPT_DIR}/commons_admin_cli.py" \
    "${SCRIPT_DIR}/schema_pgroonga.sql" \
    "${SCRIPT_DIR}/setup_network_and_storage.sh" \
    "${REMOTE_HOST}:${REMOTE_DIR}/"

echo "=== [3/4] Installing virtualenv & registering systemd services ==="
ssh "${REMOTE_HOST}" "bash -s" <<'EOF'
set -euo pipefail
REMOTE_DIR="/opt/tohostudio-commons"

if [ ! -d "${REMOTE_DIR}/venv" ]; then
    python3 -m venv "${REMOTE_DIR}/venv"
fi
"${REMOTE_DIR}/venv/bin/pip" install --quiet --upgrade pip
"${REMOTE_DIR}/venv/bin/pip" install --quiet -r "${REMOTE_DIR}/requirements.txt"

if [ ! -f "${REMOTE_DIR}/.env" ]; then
    GEN_ADMIN_TOKEN="$(openssl rand -hex 32)"
    GEN_HMAC_SECRET="$(openssl rand -hex 32)"
    GEN_SEED_HEX="$(openssl rand -hex 32)"
    cat << ENVEOF > "${REMOTE_DIR}/.env"
COMMONS_PUBLIC_PORT=8097
COMMONS_CONSOLE_HOST=127.0.0.1
COMMONS_CONSOLE_PORT=8098
COMMONS_PUBLIC_DOMAIN=studio.nanndemoya.net
COMMONS_ADMIN_TOKEN=${GEN_ADMIN_TOKEN}
COMMONS_CLIENT_HMAC_SECRET=${GEN_HMAC_SECRET}
COMMONS_ED25519_SEED_HEX=${GEN_SEED_HEX}
OLLAMA_BASE_URL=http://127.0.0.1:11434
COMMONS_REVIEW_MODEL=qwen2.5:3b
ENVEOF
    chmod 600 "${REMOTE_DIR}/.env"
fi

chmod +x "${REMOTE_DIR}/commons_admin_cli.py" "${REMOTE_DIR}/setup_network_and_storage.sh"
SERVICE_USER="$(whoami)"

sudo tee /etc/systemd/system/tohostudio-commons-server.service >/dev/null << SVCEOF
[Unit]
Description=TohoStudio Open Commons Public API & Quarantine Server
After=network.target

[Service]
Type=simple
User=${SERVICE_USER}
WorkingDirectory=${REMOTE_DIR}
EnvironmentFile=${REMOTE_DIR}/.env
ExecStart=${REMOTE_DIR}/venv/bin/python3 ${REMOTE_DIR}/commons_server.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
SVCEOF

sudo tee /etc/systemd/system/tohostudio-commons-console.service >/dev/null << CONEOF
[Unit]
Description=TohoStudio Open Commons Private Admin Console (127.0.0.1:8098 only)
After=network.target tohostudio-commons-server.service

[Service]
Type=simple
User=${SERVICE_USER}
WorkingDirectory=${REMOTE_DIR}
EnvironmentFile=${REMOTE_DIR}/.env
ExecStart=${REMOTE_DIR}/venv/bin/python3 ${REMOTE_DIR}/console_server.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
CONEOF

sudo systemctl daemon-reload
sudo systemctl enable --now tohostudio-commons-server.service
sudo systemctl enable --now tohostudio-commons-console.service
EOF

echo "=== [4/4] Verifying live health on ${REMOTE_HOST} ==="
ssh "${REMOTE_HOST}" "sleep 2 && curl -fsS http://127.0.0.1:8097/health && echo ''"
echo "Admin Console accessible via SSH tunnel: ssh -L 18098:127.0.0.1:8098 ${REMOTE_HOST} -> http://127.0.0.1:18098"
