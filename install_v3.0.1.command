#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "${SCRIPT_DIR}"

echo "=================================================================="
echo "  Toho-Studio v3.0.1 ビルド＆統一インストーラー"
echo "  標準配置先: /Volumes/Data/TohoStudio"
echo "=================================================================="
echo ""

EXTRA_ARGS=("--skip-packages")
PASS_ARGS=()
for arg in "$@"; do
  if [[ "${arg}" == "--with-packages" ]]; then
    EXTRA_ARGS=()
  else
    PASS_ARGS+=("${arg}")
  fi
done

bash "${SCRIPT_DIR}/scripts/build_and_install_v3.0.1.sh" "${EXTRA_ARGS[@]}" "${PASS_ARGS[@]}"

echo ""
if [[ -t 0 ]]; then
  read -r -p "完了しました。Enterキーを押してウィンドウを閉じてください..." _
fi
