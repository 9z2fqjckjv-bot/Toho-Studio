#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.0.3 — macOS Build, App Bundle, DMG/ZIP Packager & Installer
# ==============================================================================
set -euo pipefail

VERSION="3.0.3"
DEFAULT_TARGET_ROOT="/Volumes/Data/TohoStudio"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
V3_APP_ROOT="${REPO_ROOT}/New/Application"
V3_SW_ROOT="${V3_APP_ROOT}/Software"
V3_DOC_ROOT="${V3_APP_ROOT}/Documents"
DMG_OUT_DIR="${REPO_ROOT}/DMG&ZIP"

TARGET_ROOT="${DEFAULT_TARGET_ROOT}"
ARCH_MODE="auto"       # auto | x86_64 | arm64 | universal
BUILD_INTEL_APP=0
SKIP_BUILD=0
SKIP_PACKAGES=0
SKIP_INSTALL=0
NO_PROMPT=0
DRY_RUN=0

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Build and install Toho-Studio v${VERSION} from New/Application/Software.

Options:
  --target-root <PATH>   Install root directory (default: ${DEFAULT_TARGET_ROOT})
  --arch <MODE>          auto | x86_64 | arm64 | universal (default: auto)
  --build-intel-app      Also package standalone Intel x86_64 bundle & DMG/ZIP
  --skip-build           Skip SwiftPM compilation
  --skip-packages        Skip DMG/ZIP archive generation
  --skip-install         Build & package only; do not copy to --target-root
  --no-prompt            Non-interactive mode (CI / scripting)
  --dry-run              Print planned actions without executing changes
  -h, --help             Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target-root) TARGET_ROOT="$2"; shift 2 ;;
    --arch) ARCH_MODE="$2"; shift 2 ;;
    --build-intel-app) BUILD_INTEL_APP=1; shift ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    --skip-packages) SKIP_PACKAGES=1; shift ;;
    --skip-install) SKIP_INSTALL=1; shift ;;
    --no-prompt) NO_PROMPT=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "[ERROR] Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

case "${ARCH_MODE}" in
  auto|x86_64|arm64|universal) ;;
  *) echo "[ERROR] Invalid --arch: ${ARCH_MODE}" >&2; exit 1 ;;
esac

if [[ "${ARCH_MODE}" == "auto" ]]; then
  ARCH_MODE="$(uname -m)"
fi

echo "============================================================"
echo " Toho-Studio v${VERSION} macOS Build & Installer"
echo " Source   : ${V3_SW_ROOT}"
echo " Arch     : ${ARCH_MODE} (Intel app: ${BUILD_INTEL_APP})"
echo " Target   : ${TARGET_ROOT}"
echo "============================================================"

if [[ "${DRY_RUN}" == "1" ]]; then
  echo "[DRY-RUN] Would build SwiftPM package at ${V3_SW_ROOT}, package bundles, and install to ${TARGET_ROOT}."
  exit 0
fi

assemble_bundle() {
  local bin_path="$1"
  local bundle_path="$2"
  local display_name="$3"

  rm -rf "${bundle_path}"
  mkdir -p "${bundle_path}/Contents/MacOS" "${bundle_path}/Contents/Resources"
  cp -f "${bin_path}" "${bundle_path}/Contents/MacOS/TohoStudio"
  chmod +x "${bundle_path}/Contents/MacOS/TohoStudio"

  # Copy SwiftPM resource bundles if produced
  local bin_dir
  bin_dir="$(dirname "${bin_path}")"
  find "${bin_dir}" -maxdepth 1 -name "*.bundle" -exec cp -R {} "${bundle_path}/Contents/Resources/" \; || true

  # Copy official logo if available
  local logo_src="${V3_SW_ROOT}/Program/Swift/Resources/app_logo.png"
  if [[ -f "${logo_src}" ]]; then
    cp -f "${logo_src}" "${bundle_path}/Contents/Resources/app_logo.png"
  fi

  # Copy Keynote slide scanner scripts (objects, telops, characters, backgrounds, animations)
  local keynote_extractor_src="${V3_SW_ROOT}/Slides&ScenarioMaker/Programs/Python/keynote_extractor.py"
  if [[ -f "${keynote_extractor_src}" ]]; then
    cp -f "${keynote_extractor_src}" "${bundle_path}/Contents/Resources/keynote_extractor.py"
    chmod 755 "${bundle_path}/Contents/Resources/keynote_extractor.py"
  fi
  local keynote_iwa_src="${V3_SW_ROOT}/Program/Python/keynote_iwa_extractor.py"
  if [[ -f "${keynote_iwa_src}" ]]; then
    cp -f "${keynote_iwa_src}" "${bundle_path}/Contents/Resources/keynote_iwa_extractor.py"
    chmod 755 "${bundle_path}/Contents/Resources/keynote_iwa_extractor.py"
  fi
  local keynote_applescript_src="${V3_SW_ROOT}/Slides&ScenarioMaker/Programs/AppleScript/keynote_gui_export.applescript"
  if [[ -f "${keynote_applescript_src}" ]]; then
    cp -f "${keynote_applescript_src}" "${bundle_path}/Contents/Resources/keynote_gui_export.applescript"
  fi

  cat > "${bundle_path}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>ja</string>
  <key>CFBundleExecutable</key><string>TohoStudio</string>
  <key>CFBundleIdentifier</key><string>net.nanndemoya.tohostudio.v3</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>${display_name}</string>
  <key>CFBundleDisplayName</key><string>${display_name}</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>303</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

  if command -v codesign >/dev/null 2>&1; then
    codesign --force --deep --sign - "${bundle_path}"
  fi
  echo "[OK] Assembled bundle: ${bundle_path}"
}

package_dmg_zip() {
  local bundle_path="$1"
  local stem="$2"
  mkdir -p "${DMG_OUT_DIR}"

  local zip_out="${DMG_OUT_DIR}/${stem}.zip"
  local dmg_out="${DMG_OUT_DIR}/${stem}.dmg"
  rm -f "${zip_out}" "${dmg_out}"

  ditto -c -k --sequesterRsrc --keepParent "${bundle_path}" "${zip_out}"
  hdiutil create -volname "Toho-Studio ${stem}" -srcfolder "${bundle_path}" -ov -format UDZO "${dmg_out}"
  echo "[OK] Packaged: ${zip_out} & ${dmg_out}"
}

MAIN_BUNDLE="${V3_APP_ROOT}/Toho-Studio.app"
INTEL_BUNDLE="${V3_APP_ROOT}/Toho-Studio-Intel.app"

if [[ "${SKIP_BUILD}" == "0" ]]; then
  if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "[ERROR] Swift macOS app bundle build requires macOS (Darwin)." >&2
    exit 1
  fi
  pushd "${V3_SW_ROOT}" >/dev/null
  if [[ "${ARCH_MODE}" == "universal" ]]; then
    echo "[BUILD] Compiling arm64 release binary..."
    swift build -c release --arch arm64
    echo "[BUILD] Compiling x86_64 release binary..."
    swift build -c release --arch x86_64

    ARM_BIN=".build/arm64-apple-macosx/release/TohoStudio"
    X64_BIN=".build/x86_64-apple-macosx/release/TohoStudio"
    UNI_DIR=".build/universal-release"
    mkdir -p "${UNI_DIR}"
    lipo -create "${ARM_BIN}" "${X64_BIN}" -output "${UNI_DIR}/TohoStudio"
    find ".build/arm64-apple-macosx/release" -maxdepth 1 -name "*.bundle" -exec cp -R {} "${UNI_DIR}/" \; || true

    assemble_bundle "${UNI_DIR}/TohoStudio" "${MAIN_BUNDLE}" "Toho-Studio"
    if [[ "${BUILD_INTEL_APP}" == "1" ]]; then
      assemble_bundle "${X64_BIN}" "${INTEL_BUNDLE}" "Toho-Studio (Intel)"
    fi
  else
    echo "[BUILD] Compiling ${ARCH_MODE} release binary..."
    swift build -c release --arch "${ARCH_MODE}"
    BIN_PATH=".build/${ARCH_MODE}-apple-macosx/release/TohoStudio"
    assemble_bundle "${BIN_PATH}" "${MAIN_BUNDLE}" "Toho-Studio"
  fi
  popd >/dev/null
fi

if [[ "${SKIP_PACKAGES}" == "0" && "$(uname -s)" == "Darwin" ]]; then
  if [[ -d "${MAIN_BUNDLE}" ]]; then
    package_dmg_zip "${MAIN_BUNDLE}" "v${VERSION}"
  fi
  if [[ "${BUILD_INTEL_APP}" == "1" && -d "${INTEL_BUNDLE}" ]]; then
    package_dmg_zip "${INTEL_BUNDLE}" "v${VERSION}-intel"
  fi
fi

if [[ "${SKIP_INSTALL}" == "0" ]]; then
  if [[ "${NO_PROMPT}" == "0" && "$(uname -s)" == "Darwin" && -t 0 ]]; then
    read -r -p "インストール先 [${TARGET_ROOT}]: " custom_target || true
    if [[ -n "${custom_target:-}" ]]; then
      TARGET_ROOT="${custom_target}"
    fi
  fi

  mkdir -p "${TARGET_ROOT}/New/Application/Software" "${TARGET_ROOT}/New/Application/Documents"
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
    "${V3_SW_ROOT}/" "${TARGET_ROOT}/New/Application/Software/"

  rsync -a \
    --exclude='参考資料/' \
    --exclude='MaikingBook/Viewer/' \
    --exclude='.DS_Store' \
    "${V3_DOC_ROOT}/" "${TARGET_ROOT}/New/Application/Documents/"

  if [[ -d "${MAIN_BUNDLE}" ]]; then
    rsync -a --delete "${MAIN_BUNDLE}/" "${TARGET_ROOT}/New/Application/Toho-Studio.app/"
  fi

  python3 "${TARGET_ROOT}/New/Application/Software/Program/Python/program_integrity_guard.py" \
    --software-root "${TARGET_ROOT}/New/Application/Software" \
    init-baseline >/dev/null || true

  echo "[DONE] Toho-Studio v${VERSION} を ${TARGET_ROOT} に配置しました（ユーザーデータ保護済み）。"
fi
