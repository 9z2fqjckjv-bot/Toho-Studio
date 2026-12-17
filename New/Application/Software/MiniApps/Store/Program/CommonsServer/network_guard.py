#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TohoStudio Open Commons - Dual-WAN Failover Watcher & Router Port-Forwarding Diagnostics
- Monitors /run/wan-failover.json (Optical + WEX-1166DHPL Repeater <-> Rakuten Pocket Wi-Fi)
- Enforces dynamic QoS & Failover Safe Mode
- Diagnoses main optical router (192.168.3.1) UPnP, NAT/CGNAT, NordVPN routing, and DNS
"""

import os
import json
import time
import socket
import subprocess
from typing import Dict, Any

WAN_STATUS_JSON = os.environ.get("WAN_FAILOVER_JSON", "/run/wan-failover.json")
PUBLIC_DOMAIN = os.environ.get("COMMONS_PUBLIC_DOMAIN", "studio.nanndemoya.net")
PRIMARY_ROUTER_IP = os.environ.get("PRIMARY_ROUTER_IP", "192.168.3.1")
POCKET_ROUTER_IP = os.environ.get("POCKET_ROUTER_IP", "192.168.0.1")


def get_wan_policy() -> Dict[str, Any]:
    """Reads live dual-WAN state from wan-failover.py and returns active server policy."""
    raw_mode = "PRIMARY"
    wan_detail: Dict[str, Any] = {}

    if os.path.exists(WAN_STATUS_JSON):
        try:
            with open(WAN_STATUS_JSON, "r", encoding="utf-8") as f:
                wan_detail = json.load(f)
                raw_mode = str(wan_detail.get("mode", "PRIMARY")).upper()
        except Exception:
            raw_mode = "PRIMARY"

    is_failover = "POCKET" in raw_mode or "BACKUP" in raw_mode
    if is_failover:
        return {
            "wan_mode": raw_mode,
            "server_mode": "FAILOVER_SAFE",
            "server_mode_label": "予備回線・省帯域保護モード (Rakuten Pocket Wi-Fi)",
            "allow_uploads": False,
            "allow_large_downloads": False,
            "max_large_download_bytes": 2 * 1024 * 1024,  # 2MB以下のみ許可
            "max_dl_mbps_per_conn": 1.5,
            "notice": "現在予備モバイル回線で稼働中のため、検索・認証・軽量同期のみ利用可能です（大容量UL/DLは光回線復帰まで自動保護されます）。",
            "detail": wan_detail,
        }

    return {
        "wan_mode": raw_mode,
        "server_mode": "FULL_ACTIVE",
        "server_mode_label": "通常公開モード (光回線 + Wi-Fi中継機 QoS制御)",
        "allow_uploads": True,
        "allow_large_downloads": True,
        "max_large_download_bytes": 20 * 1024 * 1024 * 1024,  # 20GB
        "max_dl_mbps_per_conn": float(os.environ.get("COMMONS_MAX_DL_MBPS", "16.0")),
        "notice": "",
        "detail": wan_detail,
    }


def _discover_upnp_igd(timeout: float = 2.0) -> Dict[str, Any]:
    """Sends a non-intrusive SSDP M-SEARCH multicast to check if 192.168.3.1 supports UPnP port mapping."""
    msg = (
        "M-SEARCH * HTTP/1.1\r\n"
        "HOST: 239.255.255.250:1900\r\n"
        "MAN: \"ssdp:discover\"\r\n"
        "MX: 1\r\n"
        "ST: urn:schemas-upnp-org:device:InternetGatewayDevice:1\r\n\r\n"
    ).encode("ascii")
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    sock.settimeout(timeout)
    try:
        sock.sendto(msg, ("239.255.255.250", 1900))
        data, addr = sock.recvfrom(4096)
        text = data.decode("utf-8", errors="ignore")
        return {
            "upnp_detected": True,
            "responder_ip": addr[0],
            "summary": f"ルーター ({addr[0]}) から UPnP IGD 応答を検出しました（自動ポート開放が利用できる可能性があります）。",
            "raw_excerpt": text[:240],
        }
    except Exception:
        return {
            "upnp_detected": False,
            "responder_ip": None,
            "summary": "UPnP IGD 応答は検出されませんでした（ルーター管理画面での手動ポート開放、またはトンネルリレー方式が必要です）。",
            "raw_excerpt": "",
        }
    finally:
        sock.close()


def _check_cmd(cmd: list, timeout: int = 4) -> str:
    try:
        out = subprocess.check_output(cmd, stderr=subprocess.STDOUT, timeout=timeout)
        return out.decode("utf-8", errors="ignore").strip()
    except Exception as e:
        return f"ERROR: {e}"


def run_router_diagnostics() -> Dict[str, Any]:
    """Runs comprehensive network & router port-forwarding readiness diagnostics."""
    policy = get_wan_policy()
    routes = _check_cmd(["ip", "route", "show"])
    rules = _check_cmd(["ip", "rule", "show"])
    upnp = _discover_upnp_igd(timeout=1.8)

    nordvpn_active = "nordlynx" in _check_cmd(["ip", "addr", "show"])
    pbr_configured = "0x443" in rules or "lookup 200" in rules

    # Resolve public domain
    resolved_ips = []
    try:
        for res in socket.getaddrinfo(PUBLIC_DOMAIN, 443, socket.AF_INET):
            ip = res[4][0]
            if ip not in resolved_ips:
                resolved_ips.append(ip)
    except Exception:
        pass

    # Detect external IPv4 (bypassing VPN if possible or via default)
    ext_ip = ""
    try:
        out = _check_cmd(["curl", "-4", "-fsS", "--max-time", "3", "https://api.ipify.org"])
        if not out.startswith("ERROR:"):
            ext_ip = out
    except Exception:
        pass

    # Check router HTTP admin reachability on 192.168.3.1:80
    router_web_reachable = False
    try:
        with socket.create_connection((PRIMARY_ROUTER_IP, 80), timeout=1.5):
            router_web_reachable = True
    except Exception:
        router_web_reachable = False

    recommendations = []
    if nordvpn_active and not pbr_configured:
        recommendations.append(
            "NordVPN が有効です。ルーターで443番ポートを開放する場合は、setup_network_and_storage.sh のポリシーベースルーティング（fwmark 0x443 -> table 200）を適用して応答パケット吸い込みを防止してください。"
        )
    if router_web_reachable:
        recommendations.append(
            f"光ルーター管理画面 (http://{PRIMARY_ROUTER_IP}/) へのLAN内到達を確認しました。ブラウザからログインできれば TCP 443/80 のポート転送設定を行えます。"
        )
    else:
        recommendations.append(
            f"現在 {PRIMARY_ROUTER_IP}:80 に応答がありません（予備回線稼働中または管理ポート変更）。ポート開放が操作できない場合は、データを外部保存しない暗号化トンネルモード（setup_network_and_storage.sh --tunnel-fallback）へ1コマンドで切替可能です。"
        )
    if not resolved_ips:
        recommendations.append(
            f"ドメイン {PUBLIC_DOMAIN} のDNS Aレコードが未設定です。自宅のグローバルIP（またはトンネル先）を設定してください。"
        )

    return {
        "checked_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "public_domain": PUBLIC_DOMAIN,
        "dns_resolved_ips": resolved_ips,
        "detected_egress_ip": ext_ip,
        "wan_policy": policy,
        "router_admin_http_reachable": router_web_reachable,
        "upnp": upnp,
        "nordvpn_active": nordvpn_active,
        "nordvpn_pbr_ready": pbr_configured,
        "recommendations": recommendations,
    }
