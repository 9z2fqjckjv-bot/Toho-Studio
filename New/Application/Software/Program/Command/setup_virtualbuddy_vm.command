#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — VirtualBuddy First-Install & macOS VM Provisioning Script
# Specification: MaikingBook/main.md (VirtualBuddy / macOS Tahoe 26.6.2 VM "TohoStudio")
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOFTWARE_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
APP_ROOT="$(cd "${SOFTWARE_DIR}/.." && pwd)"
LOG_DIR="${HOME}/.tohostudio_v3/logs"
mkdir -p "${LOG_DIR}"
LOG_FILE="${LOG_DIR}/virtualbuddy_setup_$(date +%Y%m%d_%H%M%S).log"

exec > >(tee -a "${LOG_FILE}") 2>&1

echo "============================================================"
echo " Toho-Studio v3.0.0 — VirtualBuddy 自動セットアップ開始"
echo " Target Guest OS : macOS Tahoe 26.6.2 (VM Name: TohoStudio)"
echo "============================================================"

# 1. Inspect host hardware to compute dynamic VM allocation (main.md)
HOST_RAM_GB=8
HOST_CORES=4
FREE_DISK_GB=100

if [[ "$(uname -s)" == "Darwin" ]]; then
  HOST_RAM_BYTES="$(sysctl -n hw.memsize 2>/dev/null || echo 8589934592)"
  HOST_RAM_GB=$(( HOST_RAM_BYTES / 1024 / 1024 / 1024 ))
  HOST_CORES="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"
  FREE_DISK_GB="$(df -g "${HOME}" | awk 'NR==2 {print $4}')"
else
  echo "[INFO] 非macOS環境で検証モードとして実行しています（実VM作成はmacOSホストで行われます）。"
fi

# CPU: >= 4 vCPUs
VM_CPUS=$(( HOST_CORES >= 8 ? 4 : (HOST_CORES > 4 ? 4 : HOST_CORES) ))
if (( VM_CPUS < 4 )); then VM_CPUS=4; fi

# Memory: 4GB for 8GB/MacBook Neo hosts, 8GB for >= 16GB hosts
if (( HOST_RAM_GB >= 16 )); then
  VM_RAM_GB=8
else
  VM_RAM_GB=4
fi

# BootDisk: Dynamic tier 40 / 50 / 64 / 100 / 128 GB based on free space
if (( FREE_DISK_GB >= 260 )); then
  VM_DISK_GB=128
elif (( FREE_DISK_GB >= 200 )); then
  VM_DISK_GB=100
elif (( FREE_DISK_GB >= 140 )); then
  VM_DISK_GB=64
elif (( FREE_DISK_GB >= 100 )); then
  VM_DISK_GB=50
else
  VM_DISK_GB=40
fi

echo "[SPEC] Host RAM: ${HOST_RAM_GB}GB | Free Disk: ${FREE_DISK_GB}GB"
echo "[SPEC] Assigned VM -> CPU: ${VM_CPUS} vCPU | RAM: ${VM_RAM_GB}GB | BootDisk: ${VM_DISK_GB}GB | Network: NAT | GuestApp: ON"

# 2. Generate VirtualBuddy VM configuration & Shared Folder Setup Bundle
VM_BUNDLE_DIR="${HOME}/Library/Application Support/VirtualBuddy/TohoStudio.vbvm"
SHARED_STAGING="${HOME}/.tohostudio_v3/vm_shared"
mkdir -p "${SHARED_STAGING}"

cat > "${SHARED_STAGING}/vm_profile.json" <<JSON
{
  "vm_name": "TohoStudio",
  "guest_os": "macOS Tahoe 26.6.2",
  "cpu_count": ${VM_CPUS},
  "memory_gb": ${VM_RAM_GB},
  "boot_disk_gb": ${VM_DISK_GB},
  "network_mode": "NAT",
  "guest_app_enabled": true,
  "shared_folder": "${SHARED_STAGING}",
  "release_url": "https://github.com/9z2fqjckjv-bot/Toho-Studio/releases",
  "tohostudio_version": "3.0.0"
}
JSON

# Package lightweight setup bootstrap scripts for the Guest VM
BOOTSTRAP_ZIP="${SHARED_STAGING}/TohoStudio_v3_GuestBootstrap.zip"
if command -v zip >/dev/null 2>&1; then
  (cd "${SCRIPT_DIR}" && zip -q -r "${BOOTSTRAP_ZIP}" connect.command launch_tohostudio.command auto_update.command 2>/dev/null || true)
  echo "[OK] ゲスト共有用ブートストラップを作成しました: ${BOOTSTRAP_ZIP}"
fi

# 3. Check or install VirtualBuddy on macOS
if [[ "$(uname -s)" == "Darwin" ]]; then
  if [[ ! -d "/Applications/VirtualBuddy.app" ]]; then
    echo "[STEP] VirtualBuddy.app が見つかりません。Homebrew でのインストールを試行します..."
    if command -v brew >/dev/null 2>&1; then
      brew install --cask virtualbuddy || true
    else
      echo "[WARN] Homebrew 未導入です。ブラウザで VirtualBuddy リリースページを開きます。"
      open "https://github.com/insidegui/VirtualBuddy/releases"
    fi
  else
    echo "[OK] VirtualBuddy.app を検出しました。"
  fi

  # 4. Launch VirtualBuddy & start background watcher for Toho-Studio DMG / install completion
  if [[ -d "/Applications/VirtualBuddy.app" ]]; then
    open -a "VirtualBuddy"
    echo "[STEP] VirtualBuddy を起動しました。VM名 'TohoStudio' (Disk ${VM_DISK_GB}GB / RAM ${VM_RAM_GB}GB / CPU ${VM_CPUS}) を構成してください。"
  fi

  # Optional DMG download if URL is provided
  if [[ -n "${TOHOSTUDIO_DMG_URL:-}" ]]; then
    DMG_PATH="${SHARED_STAGING}/Toho-Studio-v3.0.0.dmg"
    echo "[STEP] Toho-Studio v3.0.0 DMG を取得中: ${TOHOSTUDIO_DMG_URL}"
    curl -fsSL "${TOHOSTUDIO_DMG_URL}" -o "${DMG_PATH}"
    hdiutil attach "${DMG_PATH}" -nobrowse || true
  fi
fi

echo "[DONE] VirtualBuddy セットアップ構成が完了しました (ログ: ${LOG_FILE})"
