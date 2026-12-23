#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v3.1.0 — macOS Build, Strict Code Signing, DMG/ZIP Packager & Installer
# ==============================================================================
# Operation note (FAT32 / ExFAT / shared drives such as /Volumes/ZSSD_SHERE):
#   Never copy an extracted .app directory directly onto a FAT32/ExFAT volume.
#   Always store/transfer the generated .dmg or UNIX-permission-preserving .zip,
#   and extract/copy to local APFS (e.g. /Applications) before launching.
# ==============================================================================
set -euo pipefail

VERSION="3.1.0"
BUILD_NUMBER="310"
DEFAULT_TARGET_ROOT="/Volumes/Data/TohoStudio"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
V3_APP_ROOT="${REPO_ROOT}/New/Application"
V3_SW_ROOT="${V3_APP_ROOT}/Software"
V3_DOC_ROOT="${V3_APP_ROOT}/Documents"
DMG_OUT_DIR="${REPO_ROOT}/DMG&ZIP"
VERIFY_SCRIPT="${SCRIPT_DIR}/verify_app_bundle.py"

TARGET_ROOT="${DEFAULT_TARGET_ROOT}"
ARCH_MODE="auto"       # auto | x86_64 | arm64 | universal
BUILD_INTEL_APP=0
SKIP_BUILD=0
SKIP_PACKAGES=0
SKIP_INSTALL=0
SKIP_VERIFY=0
NO_PROMPT=0
DRY_RUN=0
DEVELOPER_ID="${DEVELOPER_ID:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Build, strictly sign, verify, package (.dmg/.zip), and install Toho-Studio v${VERSION}.

Options:
  --target-root <PATH>       Install root directory (default: ${DEFAULT_TARGET_ROOT})
  --arch <MODE>              auto | x86_64 | arm64 | universal (default: auto)
  --build-intel-app          Also package standalone Intel x86_64 bundle & DMG/ZIP
  --developer-id <IDENTITY>  Developer ID Application signing identity (or set DEVELOPER_ID env)
  --notary-profile <NAME>    Keychain profile for xcrun notarytool submit & stapler
  --skip-build               Skip SwiftPM compilation
  --skip-packages            Skip DMG/ZIP archive generation
  --skip-install             Build & package only; do not copy to --target-root
  --skip-verify              Skip verify_app_bundle.py verification gate
  --no-prompt                Non-interactive mode (CI / scripting)
  --dry-run                  Print planned actions without executing changes
  -h, --help                 Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target-root) TARGET_ROOT="$2"; shift 2 ;;
    --arch) ARCH_MODE="$2"; shift 2 ;;
    --build-intel-app) BUILD_INTEL_APP=1; shift ;;
    --developer-id) DEVELOPER_ID="$2"; shift 2 ;;
    --notary-profile) NOTARY_PROFILE="$2"; shift 2 ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    --skip-packages) SKIP_PACKAGES=1; shift ;;
    --skip-install) SKIP_INSTALL=1; shift ;;
    --skip-verify) SKIP_VERIFY=1; shift ;;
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
echo " Toho-Studio v${VERSION} macOS Build, Sign & Verify Pipeline"
echo " Source   : ${V3_SW_ROOT}"
echo " Arch     : ${ARCH_MODE} (Intel app: ${BUILD_INTEL_APP})"
echo " Signing  : ${DEVELOPER_ID:-Ad-hoc (-)}"
echo " Target   : ${TARGET_ROOT}"
echo "============================================================"

if [[ "${DRY_RUN}" == "1" ]]; then
  echo "[DRY-RUN] Would build SwiftPM package at ${V3_SW_ROOT}, assemble/sign on APFS staging dir, verify, package .dmg/.zip, and install to ${TARGET_ROOT}."
  exit 0
fi

# Ensure no stale bytecode exists in Swift resources before compiling
find "${V3_SW_ROOT}/Program/Swift/Resources" \
  \( -name "__pycache__" -o -name "*.pyc" -o -name "*.pyo" -o -name ".DS_Store" -o -name "._*" \) \
  -exec rm -rf {} + 2>/dev/null || true

STAGE_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/toho_studio_v${VERSION}_stage.XXXXXX")"
cleanup() {
  rm -rf "${STAGE_ROOT}"
}
trap cleanup EXIT

resolve_bin_dir() {
  local arch="$1"
  local detected=""
  detected="$(swift build -c release --arch "${arch}" --show-bin-path 2>/dev/null || true)"
  if [[ -n "${detected}" && -f "${detected}/TohoStudio" ]]; then
    echo "${detected}"
    return 0
  fi
  local legacy=".build/${arch}-apple-macosx/release"
  if [[ -f "${legacy}/TohoStudio" ]]; then
    echo "${legacy}"
    return 0
  fi
  local swift64=".build/out/Products/Release"
  if [[ -f "${swift64}/TohoStudio" ]]; then
    echo "${swift64}"
    return 0
  fi
  echo "${detected:-${legacy}}"
}

sign_bundle_strict() {
  local app_path="$1"

  # Remove any stale signatures first
  find "${app_path}" -name "_CodeSignature" -type d -exec rm -rf {} + 2>/dev/null || true

  # Strip bytecode, Finder metadata, AppleDouble files, and extended attributes before signing
  find "${app_path}" \
    \( -name "__pycache__" -o -name "*.pyc" -o -name "*.pyo" -o -name ".DS_Store" -o -name "._*" \) \
    -exec rm -rf {} +
  if command -v xattr >/dev/null 2>&1; then
    xattr -cr "${app_path}"
  fi

  if ! command -v codesign >/dev/null 2>&1; then
    echo "[ERROR] codesign tool not found." >&2
    exit 1
  fi

  local sign_args=()
  if [[ -n "${DEVELOPER_ID}" ]]; then
    sign_args=(--force --options runtime --timestamp --sign "${DEVELOPER_ID}")
  else
    sign_args=(--force --sign -)
  fi

  # Sign nested frameworks / dylibs / resource bundles inside-out (never sign the main binary standalone)
  if [[ -d "${app_path}/Contents/Frameworks" ]]; then
    while IFS= read -r -d '' nested; do
      codesign "${sign_args[@]}" "${nested}"
    done < <(find "${app_path}/Contents/Frameworks" -maxdepth 2 \( -name "*.dylib" -o -name "*.framework" \) -print0)
  fi

  if [[ -d "${app_path}/Contents/Resources" ]]; then
    while IFS= read -r -d '' res_bundle; do
      # Only sign nested .bundle if it is a code/CFBundle with Info.plist or executable;
      # pure SwiftPM data resource bundles (e.g. TohoStudio_TohoCore.bundle) are sealed
      # automatically into the outer .app's CodeResources and cannot be standalone-signed.
      if [[ -f "${res_bundle}/Contents/Info.plist" || -d "${res_bundle}/Contents/MacOS" ]]; then
        codesign "${sign_args[@]}" "${res_bundle}"
      fi
    done < <(find "${app_path}/Contents/Resources" -maxdepth 1 -name "*.bundle" -print0)
  fi

  # Sign the outer .app bundle last so Info.plist & CodeResources are sealed together
  if [[ -n "${DEVELOPER_ID}" ]]; then
    codesign --force --options runtime --timestamp --sign "${DEVELOPER_ID}" "${app_path}"
  else
    codesign --force --deep --sign - "${app_path}"
  fi

  # Immediately confirm Info.plist is bound (never "Info.plist=not bound")
  local sign_info
  sign_info="$(codesign -dvvv "${app_path}" 2>&1)"
  if echo "${sign_info}" | grep -q "Info.plist=not bound"; then
    echo "[ERROR] Code signature failed to bind Info.plist for ${app_path}!" >&2
    echo "${sign_info}" >&2
    exit 1
  fi
  if ! echo "${sign_info}" | grep -q "Info.plist entries="; then
    echo "[ERROR] Expected 'Info.plist entries=' in codesign output for ${app_path}!" >&2
    echo "${sign_info}" >&2
    exit 1
  fi

  # Optional notarization when Developer ID + notary profile are configured
  if [[ -n "${DEVELOPER_ID}" && -n "${NOTARY_PROFILE}" ]]; then
    local notary_zip="${STAGE_ROOT}/notarize_$(basename "${app_path}").zip"
    ditto -c -k --sequesterRsrc --keepParent "${app_path}" "${notary_zip}"
    xcrun notarytool submit "${notary_zip}" --keychain-profile "${NOTARY_PROFILE}" --wait
    xcrun stapler staple "${app_path}"
    rm -f "${notary_zip}"
  fi
}

assemble_bundle() {
  local bin_path="$1"
  local final_bundle_path="$2"
  local display_name="$3"
  local expected_arch="$4"

  # Step 1: Clean APFS staging directory (never assemble directly on FAT32/ExFAT)
  local app_basename
  app_basename="$(basename "${final_bundle_path}")"
  local staged_app="${STAGE_ROOT}/build_${expected_arch}/${app_basename}"
  rm -rf "${staged_app}"
  mkdir -p "${staged_app}/Contents/MacOS" "${staged_app}/Contents/Resources"

  # Step 2: Copy binary and explicitly enforce 755 execute permissions
  cp -f "${bin_path}" "${staged_app}/Contents/MacOS/TohoStudio"
  chmod 755 "${staged_app}/Contents/MacOS/TohoStudio"

  # Step 3: Finalize and lint Info.plist BEFORE signing (never mutate after this step)
  cat > "${staged_app}/Contents/Info.plist" <<PLIST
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
  <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
  if command -v plutil >/dev/null 2>&1; then
    plutil -lint "${staged_app}/Contents/Info.plist"
  fi

  # Step 4: Copy unified resources (single source of truth in TohoStudio_TohoCore.bundle;
  #         no duplicate app_logo.png / keynote_extractor.py under Contents/Resources/)
  local bin_dir
  bin_dir="$(dirname "${bin_path}")"
  while IFS= read -r -d '' res_bundle; do
    cp -R "${res_bundle}" "${staged_app}/Contents/Resources/"
  done < <(find "${bin_dir}" -maxdepth 1 -name "*.bundle" -print0)

  # Helper scripts not included in TohoCore Resources
  local keynote_iwa_src="${V3_SW_ROOT}/Program/Python/keynote_iwa_extractor.py"
  if [[ -f "${keynote_iwa_src}" ]]; then
    cp -f "${keynote_iwa_src}" "${staged_app}/Contents/Resources/keynote_iwa_extractor.py"
    chmod 755 "${staged_app}/Contents/Resources/keynote_iwa_extractor.py"
  fi
  local keynote_applescript_src="${V3_SW_ROOT}/Slides&ScenarioMaker/Programs/AppleScript/keynote_gui_export.applescript"
  if [[ -f "${keynote_applescript_src}" ]]; then
    cp -f "${keynote_applescript_src}" "${staged_app}/Contents/Resources/keynote_gui_export.applescript"
  fi
  local psd_studio_server_src="${V3_SW_ROOT}/CharacterMaker/Programs/Python/psd_studio_server.py"
  if [[ -f "${psd_studio_server_src}" ]]; then
    cp -f "${psd_studio_server_src}" "${staged_app}/Contents/Resources/psd_studio_server.py"
    chmod 755 "${staged_app}/Contents/Resources/psd_studio_server.py"
  fi

  # Step 5: Clean junk/xattrs and sign strictly as the final mutation step
  sign_bundle_strict "${staged_app}"

  # Copy finished signed bundle cleanly into repository output location (preserving exact bits)
  rm -rf "${final_bundle_path}"
  mkdir -p "$(dirname "${final_bundle_path}")"
  if command -v ditto >/dev/null 2>&1; then
    ditto "${staged_app}" "${final_bundle_path}"
  else
    cp -a "${staged_app}" "${final_bundle_path}"
  fi

  if [[ "${SKIP_VERIFY}" == "0" && -f "${VERIFY_SCRIPT}" ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 -B "${VERIFY_SCRIPT}" --arch "${expected_arch}" "${final_bundle_path}"
  fi

  echo "[OK] Assembled & verified bundle: ${final_bundle_path}"
}

package_dmg_zip() {
  local bundle_path="$1"
  local stem="$2"
  local expected_arch="$3"
  mkdir -p "${DMG_OUT_DIR}"

  local zip_out="${DMG_OUT_DIR}/${stem}.zip"
  local dmg_out="${DMG_OUT_DIR}/${stem}.dmg"
  rm -f "${zip_out}" "${dmg_out}"

  if [[ "$(uname -s)" == "Darwin" ]]; then
    # UNIX-permission-preserving ZIP via ditto
    ditto -c -k --sequesterRsrc --keepParent "${bundle_path}" "${zip_out}"

    # Read-only UDZO DMG from a clean APFS staging folder
    local dmg_stage="${STAGE_ROOT}/dmg_${stem}"
    rm -rf "${dmg_stage}"
    mkdir -p "${dmg_stage}"
    ditto "${bundle_path}" "${dmg_stage}/$(basename "${bundle_path}")"
    hdiutil create -volname "Toho-Studio ${stem}" -srcfolder "${dmg_stage}" -ov -format UDZO "${dmg_out}"
  else
    # Linux fallback: UNIX permission & symlink preserving zip
    (cd "$(dirname "${bundle_path}")" && zip -ry "${zip_out}" "$(basename "${bundle_path}")")
  fi

  if [[ "${SKIP_VERIFY}" == "0" && -f "${VERIFY_SCRIPT}" ]]; then
    PYTHONDONTWRITEBYTECODE=1 python3 -B "${VERIFY_SCRIPT}" --arch "${expected_arch}" --zip "${zip_out}"
  fi

  echo "[OK] Packaged & verified: ${zip_out} & ${dmg_out}"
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
    ARM_BIN_DIR="$(resolve_bin_dir arm64)"
    ARM_BIN="${ARM_BIN_DIR}/TohoStudio"

    echo "[BUILD] Compiling x86_64 release binary..."
    swift build -c release --arch x86_64
    X64_BIN_DIR="$(resolve_bin_dir x86_64)"
    X64_BIN="${X64_BIN_DIR}/TohoStudio"

    UNI_DIR="${STAGE_ROOT}/universal-bin"
    rm -rf "${UNI_DIR}"
    mkdir -p "${UNI_DIR}"
    lipo -create "${ARM_BIN}" "${X64_BIN}" -output "${UNI_DIR}/TohoStudio"
    chmod 755 "${UNI_DIR}/TohoStudio"
    find "${ARM_BIN_DIR}" -maxdepth 1 -name "*.bundle" -exec cp -R {} "${UNI_DIR}/" \; || true

    assemble_bundle "${UNI_DIR}/TohoStudio" "${MAIN_BUNDLE}" "Toho-Studio" "universal"
    if [[ "${BUILD_INTEL_APP}" == "1" ]]; then
      assemble_bundle "${X64_BIN}" "${INTEL_BUNDLE}" "Toho-Studio (Intel)" "x86_64"
    fi
  else
    echo "[BUILD] Compiling ${ARCH_MODE} release binary..."
    swift build -c release --arch "${ARCH_MODE}"
    BIN_DIR="$(resolve_bin_dir "${ARCH_MODE}")"
    BIN_PATH="${BIN_DIR}/TohoStudio"
    assemble_bundle "${BIN_PATH}" "${MAIN_BUNDLE}" "Toho-Studio" "${ARCH_MODE}"
  fi
  popd >/dev/null
fi

if [[ "${SKIP_PACKAGES}" == "0" && "$(uname -s)" == "Darwin" ]]; then
  if [[ -d "${MAIN_BUNDLE}" ]]; then
    package_dmg_zip "${MAIN_BUNDLE}" "v${VERSION}" "${ARCH_MODE}"
  fi
  if [[ "${BUILD_INTEL_APP}" == "1" && -d "${INTEL_BUNDLE}" ]]; then
    package_dmg_zip "${INTEL_BUNDLE}" "v${VERSION}-intel" "x86_64"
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

  PYTHONDONTWRITEBYTECODE=1 python3 -B "${TARGET_ROOT}/New/Application/Software/Program/Python/program_integrity_guard.py" \
    --software-root "${TARGET_ROOT}/New/Application/Software" \
    init-baseline >/dev/null || true

  echo "[DONE] Toho-Studio v${VERSION} を ${TARGET_ROOT} に配置しました（ユーザーデータ保護済み）。"
fi
