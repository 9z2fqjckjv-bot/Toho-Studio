#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# TohoStudio Open Commons - Network (NordVPN PBR / Caddy / Tunnel Fallback)
# & 24TB CMR HDD LVM Partitioning + Time Machine 4TB Quota Setup Script
# ============================================================================
# Usage on MacMini (root):
#   sudo bash setup_network_and_storage.sh --enable-nordvpn-pbr
#   sudo bash setup_network_and_storage.sh --setup-caddy [db.nanndemoya.net] [ai.nanndemoya.net]
#   sudo bash setup_network_and_storage.sh --partition-24tb /dev/sdX
# ============================================================================

PRIMARY_GW="${PRIMARY_GW:-192.168.3.1}"
WAN_IFACE="${WAN_IFACE:-enp3s0f0}"

case "${1:-help}" in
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
    echo "  --enable-nordvpn-pbr                          Allow direct router TCP 80/443 inbound while NordVPN is active"
    echo "  --setup-caddy [db_domain] [ai_domain]         Configure automatic Let's Encrypt HTTPS for Commons (8097) & LLM Gateway (8095)"
    echo "  --partition-24tb /dev/sdX                     Create isolated Quarantine / Vault / Backup / 4TB TimeMachine LVM volumes"
    ;;
esac
