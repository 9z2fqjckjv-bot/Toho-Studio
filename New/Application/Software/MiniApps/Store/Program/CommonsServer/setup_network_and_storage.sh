#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# TohoStudio Open Commons - Network (NordVPN PBR / Caddy / Tunnel Fallback)
# & 24TB CMR HDD LVM Partitioning + Time Machine 4TB Quota Setup Script
# ============================================================================
# Usage on MacMini (root):
#   sudo bash setup_network_and_storage.sh --setup-wireguard-client /path/to/client_macmini.conf
#   sudo bash setup_network_and_storage.sh --enable-nordvpn-pbr
#   sudo bash setup_network_and_storage.sh --setup-caddy [db.nanndemoya.net] [ai.nanndemoya.net]
#   sudo bash setup_network_and_storage.sh --partition-24tb /dev/sdX
# ============================================================================

PRIMARY_GW="${PRIMARY_GW:-192.168.3.1}"
WAN_IFACE="${WAN_IFACE:-enp3s0f0}"
GCP_WG_ENDPOINT="${GCP_WG_ENDPOINT:-104.197.53.125:51820}"
GCP_WG_PUBKEY="${GCP_WG_PUBKEY:-BkDVPF35z2bS9NVdvDCbWo+0qEfsB+IB2mscy3pQnGY=}"

case "${1:-help}" in
  --setup-wireguard-client)
    CONF_SRC="${2:-}"
    echo "=== Configuring WireGuard Client (10.200.0.2/24 -> GCP VM ${GCP_WG_ENDPOINT}) ==="
    if ! command -v wg >/dev/null 2>&1; then
      sudo apt-get update -qq && sudo apt-get install -y wireguard
    fi
    if [ -n "${CONF_SRC}" ] && [ -f "${CONF_SRC}" ]; then
      sudo install -m 600 "${CONF_SRC}" /etc/wireguard/wg0.conf
    elif [ ! -f /etc/wireguard/wg0.conf ]; then
      umask 077
      PRIV_KEY="$(wg genkey)"
      PUB_KEY="$(echo "${PRIV_KEY}" | wg pubkey)"
      sudo tee /etc/wireguard/wg0.conf >/dev/null <<WGEOF
[Interface]
PrivateKey = ${PRIV_KEY}
Address = 10.200.0.2/24

[Peer]
PublicKey = ${GCP_WG_PUBKEY}
Endpoint = ${GCP_WG_ENDPOINT}
AllowedIPs = 10.200.0.1/32
PersistentKeepalive = 25
WGEOF
      sudo chmod 600 /etc/wireguard/wg0.conf
      echo "Generated new MacMini WireGuard PublicKey: ${PUB_KEY}"
      echo "Register this PublicKey on GCP VM (/etc/wireguard/wg0.conf) if not already registered."
    fi
    sudo systemctl enable wg-quick@wg0
    sudo systemctl restart wg-quick@wg0
    if command -v ufw >/dev/null 2>&1 && sudo ufw status | grep -q "Status: active"; then
      sudo ufw allow in on wg0 to any port 8097 proto tcp || true
      sudo ufw allow in on wg0 to any port 8095 proto tcp || true
    fi
    echo "Done: WireGuard tunnel active. Home router port forwarding is NOT required."
    ;;

  --enable-nordvpn-pbr)
    echo "=== Configuring NordVPN Split Return Routing for Direct TCP 80/443 Inbound ==="
    if command -v nordvpn >/dev/null 2>&1; then
      nordvpn allowlist add port 80 || true
      nordvpn allowlist add port 443 || true
      nordvpn allowlist add port 8097 || true
    fi
    ip route replace default via "${PRIMARY_GW}" dev "${WAN_IFACE}" table 200
    ip rule list | grep -q "fwmark 0x443" || ip rule add fwmark 0x443 table 200 priority 150
    nft add table inet toho_pbr 2>/dev/null || true
    nft flush table inet toho_pbr
    nft -f - <<NFTEOF
table inet toho_pbr {
    chain prerouting {
        type filter hook prerouting priority mangle; policy accept;
        iifname "${WAN_IFACE}" tcp dport { 80, 443, 8097 } ct mark set 0x443
    }
    chain output {
        type route hook output priority mangle; policy accept;
        ct mark 0x443 meta mark set 0x443
    }
}
NFTEOF
    echo "Done: Direct inbound TCP 80/443 packets now return cleanly via ${PRIMARY_GW}."
    ;;

  --setup-caddy)
    DB_DOMAIN="${2:-db.nanndemoya.net}"
    AI_DOMAIN="${3:-ai.nanndemoya.net}"
    echo "=== Writing Caddyfile for ${DB_DOMAIN} -> 127.0.0.1:8097 & ${AI_DOMAIN} -> 127.0.0.1:8095 ==="
    echo "    (Commons Admin 8098 and LLM /v1/admin/* are NOT exposed externally)"
    sudo tee /etc/caddy/Caddyfile >/dev/null <<CADDYEOF
${DB_DOMAIN} {
    request_body {
        max_size 20MB
    }
    reverse_proxy 127.0.0.1:8097
}

${AI_DOMAIN} {
    @admin path /v1/admin/*
    respond @admin 403

    reverse_proxy 127.0.0.1:8095
}
CADDYEOF
    if command -v caddy >/dev/null 2>&1; then
      sudo caddy validate --config /etc/caddy/Caddyfile
    fi
    sudo systemctl enable caddy || true
    sudo systemctl reload caddy || sudo systemctl restart caddy
    ;;

  --partition-24tb)
    TARGET_DISK="${2:?Specify target 24TB block device, e.g. /dev/sdb}"
    echo "=== Partitioning 24TB CMR HDD (${TARGET_DISK}) with LVM Isolation & 4TB TimeMachine Cap ==="
    pvcreate "${TARGET_DISK}"
    vgcreate vg_toho_commons "${TARGET_DISK}"
    lvcreate -L 500G -n lv_quarantine vg_toho_commons
    lvcreate -L 800G -n lv_db_backup vg_toho_commons
    lvcreate -L 4096G -n lv_timemachine vg_toho_commons
    lvcreate -l 100%FREE -n lv_vault vg_toho_commons

    mkfs.ext4 -m 1 /dev/vg_toho_commons/lv_quarantine
    mkfs.ext4 -m 1 /dev/vg_toho_commons/lv_db_backup
    mkfs.ext4 -m 1 /dev/vg_toho_commons/lv_timemachine
    mkfs.ext4 -m 0 /dev/vg_toho_commons/lv_vault

    mkdir -p /srv/commons/quarantine /srv/commons/backups /srv/commons/vault /srv/timemachine
    echo "LVM volumes created. Mount lv_quarantine with noexec,nosuid,nodev,noatime in /etc/fstab."
    ;;

  *)
    echo "Options:"
    echo "  --setup-wireguard-client [client_conf]        Configure WireGuard tunnel to GCP VM (104.197.53.125:51820) without opening home router ports"
    echo "  --enable-nordvpn-pbr                          [Legacy direct-expose] Allow direct router TCP 80/443 inbound while NordVPN is active"
    echo "  --setup-caddy [db_domain] [ai_domain]         [Legacy direct-expose] Configure local Let's Encrypt HTTPS for Commons (8097) & LLM Gateway (8095)"
    echo "  --partition-24tb /dev/sdX                     Create isolated Quarantine / Vault / Backup / 4TB TimeMachine LVM volumes"
    ;;
esac
