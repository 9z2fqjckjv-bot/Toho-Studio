#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "${SCRIPT_DIR}"

echo "=================================================================="
echo "  Toho-Studio v2.9.4 -> 外付けHDD (HD-SHARE) 自動ビルド＆インストール"
echo "=================================================================="
echo ""

bash "${SCRIPT_DIR}/scripts/build_and_install_v2.9.4.sh" --volume "HD-SHARE" "$@"

echo ""
read -r -p "完了しました。Enterキーを押してウィンドウを閉じてください..." _
