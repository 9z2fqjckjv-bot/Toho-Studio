#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.0 — GitHub Releases Auto-Updater (Preserves Projects/Assets/Paid)
# Specification: MaikingBook/guide.md (自動アップデート仕様)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOFTWARE_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CURRENT_VERSION="v3.0.0"
REPO_SLUG="9z2fqjckjv-bot/Toho-Studio"
RELEASES_API="https://api.github.com/repos/${REPO_SLUG}/releases/latest"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

echo "============================================================"
echo " Toho-Studio 自動アップデート (${CURRENT_VERSION})"
echo " Repository: https://github.com/${REPO_SLUG}/releases"
echo "============================================================"

if [[ "${1:-}" == "--dry-run" ]]; then
  echo "[DRY-RUN] ユーザーデータ保護対象:"
  echo "  - Software/*/Project/**"
  echo "  - Software/AssetStudio/Asset/**"
  echo "  - Software/AssetStudio/AppsExport/**"
  echo "  - Software/MiniApps/TohoAIStudio/{Chats,Memory,Library}/**"
  echo "  - Software/MiniApps/Store/Asset/**"
  echo "  - ~/.tohostudio_v3/ (課金状態・認証情報・ベースパック設定)"
  exit 0
fi

RELEASE_JSON="${TMP_DIR}/release.json"
if ! curl -fsSL -H "Accept: application/vnd.github+json" "${RELEASES_API}" -o "${RELEASE_JSON}"; then
  echo "[ERROR] GitHub Releases の確認に失敗しました。ネットワーク接続を確認してください。"
  exit 1
fi

LATEST_TAG="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("tag_name",""))' "${RELEASE_JSON}")"
TARBALL_URL="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("tarball_url",""))' "${RELEASE_JSON}")"

echo "[INFO] 現在のバージョン: ${CURRENT_VERSION}"
echo "[INFO] 最新のリリース  : ${LATEST_TAG:-不明}"

if [[ -z "${LATEST_TAG}" || "${LATEST_TAG}" == "${CURRENT_VERSION}" ]]; then
  echo "[OK] すでに最新バージョンです。"
  exit 0
fi

echo "[STEP] ${LATEST_TAG} をダウンロードして選択的アップデートを実行します..."
curl -fsSL "${TARBALL_URL}" -o "${TMP_DIR}/update.tar.gz"
mkdir -p "${TMP_DIR}/extracted"
tar -xzf "${TMP_DIR}/update.tar.gz" -C "${TMP_DIR}/extracted" --strip-components=1

SRC_SOFTWARE="${TMP_DIR}/extracted/New/Application/Software"
if [[ ! -d "${SRC_SOFTWARE}" ]]; then
  echo "[ERROR] リリース内に New/Application/Software が見つかりません。"
  exit 1
fi

rsync -a \
  --exclude='*/Project/' \
  --exclude='AssetStudio/Asset/' \
  --exclude='AssetStudio/AppsExport/' \
  --exclude='MiniApps/TohoAIStudio/Chats/' \
  --exclude='MiniApps/TohoAIStudio/Memory/' \
  --exclude='MiniApps/TohoAIStudio/Library/' \
  --exclude='MiniApps/Store/Asset/' \
  --exclude='.build/' \
  --exclude='__pycache__/' \
  "${SRC_SOFTWARE}/" "${SOFTWARE_DIR}/"

# Refresh silent guard baseline after official update
python3 "${SOFTWARE_DIR}/Program/Python/program_integrity_guard.py" \
  --software-root "${SOFTWARE_DIR}" \
  init-baseline >/dev/null || true

echo "[DONE] ${LATEST_TAG} へのアップデートが完了しました（Project/Asset/課金状態は保護済み）。"
echo "[STEP] アプリを再起動します..."
exec "${SCRIPT_DIR}/launch_tohostudio.command"
