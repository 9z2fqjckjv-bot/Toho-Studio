#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "${SCRIPT_DIR}"

echo "=================================================================="
echo "  Toho-Studio v2.9.5 リソースダウンロード＆統一インストーラー"
echo "  標準配置先: /Volumes/Data/TohoStudio（ポップアップで変更可能）"
echo "=================================================================="
echo ""

# デフォルトでは同梱済みの Universal / Intel バイナリと最新リソースを高速配置
# ローカル再ビルドを行いたい場合は --build を付けて実行してください
EXTRA_ARGS=("--skip-build" "--skip-packages" "--prompt-path")
PASS_ARGS=()
for arg in "$@"; do
    if [[ "${arg}" == "--build" ]]; then
        EXTRA_ARGS=("--prompt-path")
    else
        PASS_ARGS+=("${arg}")
    fi
done

bash "${SCRIPT_DIR}/scripts/build_and_install_v2.9.5.sh" "${EXTRA_ARGS[@]}" "${PASS_ARGS[@]}"

echo ""
read -r -p "完了しました。Enterキーを押してウィンドウを閉じてください..." _
