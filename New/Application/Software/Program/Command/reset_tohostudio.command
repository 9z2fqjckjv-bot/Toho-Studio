#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — Rreseter CLI Companion (`reset_tohostudio.command`)
# ==============================================================================
set -euo pipefail

MODE="${1:-help}"
STATE_ROOT="${HOME}/.tohostudio_v3"

case "${MODE}" in
  cache)
    echo "[Rreseter] キャッシュ＆一時ログを削除します..."
    rm -rf "${STATE_ROOT}/logs" "${STATE_ROOT}/cache"
    echo "[OK] キャッシュ削除完了"
    ;;
  settings)
    echo "[Rreseter] v3.0.0 設定ファイル（プロジェクト・素材は保持）を初期化します..."
    rm -f "${STATE_ROOT}/ad_video_config.json" "${STATE_ROOT}/proofreading_dictionary.json"
    if [[ "$(uname -s)" == "Darwin" ]]; then
      defaults delete com.nanndemoya.tohostudio 2>/dev/null || true
    fi
    echo "[OK] 設定リセット完了"
    ;;
  full-reset)
    echo "[Rreseter] 完全初期化（確認なし即時実行仕様）を実行します..."
    rm -rf "${STATE_ROOT}"
    if [[ "$(uname -s)" == "Darwin" ]]; then
      defaults delete com.nanndemoya.tohostudio 2>/dev/null || true
    fi
    echo "[OK] 完全初期化完了"
    ;;
  *)
    echo "Usage: $(basename "$0") [cache | settings | full-reset]"
    echo "  cache      : ログ・ブラウザキャッシュ等を削除"
    echo "  settings   : プロジェクトを保持したままアプリ設定を初期化"
    echo "  full-reset : 確認なしでローカル状態ファイルを完全初期化"
    ;;
esac
