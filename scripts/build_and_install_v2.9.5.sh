#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v2.9.5 macOS Build, Package & Unified Resource Installer
# ==============================================================================
# - Default unified placement: /Volumes/Data/TohoStudio
# - Displays a macOS GUI popup to select/confirm the save path when installing
#   or downloading resources (unless --target-root / --no-prompt / CI is set).
# - Supports Intel Mac (x86_64), Apple Silicon (arm64), and Universal Binary
#   (x86_64 + arm64) builds while keeping the Application/ hierarchy intact.
# - Safely consolidates scattered user files into the unified save path.
# ==============================================================================

set -euo pipefail

VERSION="2.9.5"
SHORT_SERIES="2.9"
DEFAULT_VOLUME_NAME="Data"
DEFAULT_TARGET_ROOT="/Volumes/Data/TohoStudio"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

VOLUME_NAME=""
TARGET_ROOT=""
EXPLICIT_TARGET=0
FORCE_PROMPT=0
NO_PROMPT=0
ARCH_MODE="auto"   # auto | x86_64 | arm64 | universal
BUILD_INTEL_APP=0
SKIP_BUILD=0
SKIP_PACKAGES=0
SKIP_INSTALL=0
SYNC_APPLICATIONS=0
DRY_RUN=0

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Build Toho-Studio v${VERSION} on macOS (Intel x86_64 / Apple Silicon arm64 / Universal),
package sanitized DMG/ZIP archives, and install unified v${VERSION} programs & resources
(default: ${DEFAULT_TARGET_ROOT}).

When run interactively on macOS without --target-root / --volume / --no-prompt,
a GUI popup dialog appears so you can choose or confirm the save path.

Options:
  --target-root <PATH>   Explicit install directory path (default: ${DEFAULT_TARGET_ROOT})
  --volume <NAME>        Volume name under /Volumes (sets /Volumes/<NAME>/TohoStudio)
  --prompt-path          Always show the macOS save-path selection popup
  --no-prompt            Disable interactive save-path popup (use default or specified path)
  --arch <MODE>          Target CPU architecture: auto | x86_64 | arm64 | universal (default: auto)
  --build-intel-app      Also build standalone Intel Mac bundle (Application/Toho-Studio-Intel.app
                         and DMG&ZIP/v${VERSION}-intel.{dmg,zip})
  --skip-build           Skip 'swift build -c release' and app bundle binary update
  --skip-packages        Skip DMG/ZIP package generation under DMG&ZIP/
  --skip-install         Build & package in repo only; do not install to target folder
  --sync-applications    Also sync Toho-Studio.app to /Applications/Toho-Studio.app
  --dry-run              Show planned actions without modifying files
  -h, --help             Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --volume)
            VOLUME_NAME="${2:?Missing value for --volume}"
            EXPLICIT_TARGET=1
            shift 2
            ;;
        --target-root)
            TARGET_ROOT="${2:?Missing value for --target-root}"
            EXPLICIT_TARGET=1
            shift 2
            ;;
        --prompt-path)
            FORCE_PROMPT=1
            shift
            ;;
        --no-prompt)
            NO_PROMPT=1
            shift
            ;;
        --arch)
            ARCH_MODE="${2:?Missing value for --arch}"
            shift 2
            ;;
        --build-intel-app)
            BUILD_INTEL_APP=1
            shift
            ;;
        --skip-build)
            SKIP_BUILD=1
            shift
            ;;
        --skip-packages)
            SKIP_PACKAGES=1
            shift
            ;;
        --skip-install)
            SKIP_INSTALL=1
            shift
            ;;
        --sync-applications)
            SYNC_APPLICATIONS=1
            shift
            ;;
        --dry-run)
            DRY_RUN=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "[ERROR] Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

case "${ARCH_MODE}" in
    auto|x86_64|arm64|universal) ;;
    *)
        echo "[ERROR] Invalid --arch value: ${ARCH_MODE} (expected: auto | x86_64 | arm64 | universal)" >&2
        exit 1
        ;;
esac

if [[ -z "${TARGET_ROOT}" ]]; then
    if [[ -n "${VOLUME_NAME}" ]]; then
        TARGET_ROOT="/Volumes/${VOLUME_NAME}/TohoStudio"
    else
        TARGET_ROOT="${DEFAULT_TARGET_ROOT}"
    fi
fi

# Strip trailing slash unless root
while [[ "${#TARGET_ROOT}" -gt 1 && "${TARGET_ROOT}" == */ ]]; do
    TARGET_ROOT="${TARGET_ROOT%/}"
done

# ------------------------------------------------------------------------------
# Interactive macOS Save-Path Selection Popup (for resource download / install)
# ------------------------------------------------------------------------------
prompt_for_target_path() {
    local current_default="$1"
    local chosen_path=""

    if command -v osascript >/dev/null 2>&1; then
        local choice=""
        choice="$(osascript - "${current_default}" <<'APPLESCRIPT' 2>/dev/null || true
on run argv
    set defPath to item 1 of argv
    set dlg to display dialog "Toho-Studio v2.9.5 のプログラムとリソースファイルの保存先を指定してください。" & return & return & "標準の統一保存先:" & return & defPath with title "Toho-Studio リソース保存先の指定" buttons {"キャンセル", "フォルダを選択...", "このパスに保存"} default button "このパスに保存"
    return button returned of dlg
end run
APPLESCRIPT
)"

        if [[ "${choice}" == "このパスに保存" ]]; then
            local edited=""
            edited="$(osascript - "${current_default}" <<'APPLESCRIPT' 2>/dev/null || true
on run argv
    set defPath to item 1 of argv
    set res to display dialog "保存先パスを確認または編集してください（存在しないフォルダは自動作成されます）:" default answer defPath with title "Toho-Studio 保存先パスの確認" buttons {"キャンセル", "決定"} default button "決定"
    return text returned of res
end run
APPLESCRIPT
)"
            if [[ -z "${edited}" ]]; then
                echo "[INFO] ユーザーによりキャンセルされました。"
                exit 0
            fi
            chosen_path="${edited}"
        elif [[ "${choice}" == "フォルダを選択..." ]]; then
            local picked_dir=""
            picked_dir="$(osascript <<'APPLESCRIPT' 2>/dev/null || true
try
    set startLoc to POSIX file "/Volumes"
    try
        set dataAlias to POSIX file "/Volumes/Data" as alias
        set startLoc to dataAlias
    end try
    set chosenFolder to choose folder with prompt "Toho-Studio の保存先フォルダを選択してください（選択したフォルダ配下に配置されます）" default location startLoc
    return POSIX path of chosenFolder
on error
    return ""
end try
APPLESCRIPT
)"
            if [[ -z "${picked_dir}" ]]; then
                echo "[INFO] フォルダ選択がキャンセルされました。"
                exit 0
            fi
            picked_dir="${picked_dir%/}"
            if [[ "$(basename "${picked_dir}")" != "TohoStudio" && "$(basename "${picked_dir}")" != "Toho-Studio" ]]; then
                chosen_path="${picked_dir}/TohoStudio"
            else
                chosen_path="${picked_dir}"
            fi
        elif [[ "${choice}" == "キャンセル" ]]; then
            echo "[INFO] ユーザーによりキャンセルされました。"
            exit 0
        fi
    fi

    # Fallback to CLI prompt if osascript GUI was unavailable (e.g., headless SSH)
    if [[ -z "${chosen_path}" && -t 0 ]]; then
        echo ""
        echo "Toho-Studio プログラム＆リソース保存先パスを入力してください"
        read -r -p "保存先パス [${current_default}]: " cli_input || true
        chosen_path="${cli_input:-${current_default}}"
    fi

    if [[ -n "${chosen_path}" ]]; then
        while [[ "${#chosen_path}" -gt 1 && "${chosen_path}" == */ ]]; do
            chosen_path="${chosen_path%/}"
        done
        TARGET_ROOT="${chosen_path}"
    fi
}

SHOULD_PROMPT=0
if [[ "${SKIP_INSTALL}" -eq 0 && "${DRY_RUN}" -eq 0 && "${NO_PROMPT}" -eq 0 && -z "${CI:-}" && "$(uname -s)" == "Darwin" ]]; then
    if [[ "${FORCE_PROMPT}" -eq 1 || "${EXPLICIT_TARGET}" -eq 0 ]]; then
        SHOULD_PROMPT=1
    fi
fi

if [[ "${SHOULD_PROMPT}" -eq 1 ]]; then
    prompt_for_target_path "${TARGET_ROOT}"
fi

HOST_ARCH="$(uname -m)"
RESOLVED_ARCH="${ARCH_MODE}"
if [[ "${RESOLVED_ARCH}" == "auto" ]]; then
    if [[ "${HOST_ARCH}" == "x86_64" ]]; then
        RESOLVED_ARCH="x86_64"
    elif [[ "${HOST_ARCH}" == "arm64" ]]; then
        RESOLVED_ARCH="universal"
    else
        RESOLVED_ARCH="x86_64"
    fi
fi

APP_BUNDLE="${REPO_ROOT}/Application/Toho-Studio.app"
INTEL_APP_BUNDLE="${REPO_ROOT}/Application/Toho-Studio-Intel.app"
SWIFT_PKG_DIR="${REPO_ROOT}/Application/TohoStudio"
RESOURCE_DIR="${REPO_ROOT}/Application/Resource"
DMG_ZIP_DIR="${REPO_ROOT}/DMG&ZIP"
MANIFEST_SCRIPT="${REPO_ROOT}/scripts/generate_integrity_manifest.py"

log() {
    printf '\n==> %s\n' "$*"
}

warn() {
    printf '[WARN] %s\n' "$*" >&2
}

fail() {
    printf '[ERROR] %s\n' "$*" >&2
    exit 1
}

run_cmd() {
    if [[ "${DRY_RUN}" -eq 1 ]]; then
        printf '[DRY-RUN] %q' "$1"
        shift
        for arg in "$@"; do
            printf ' %q' "${arg}"
        done
        printf '\n'
    else
        "$@"
    fi
}

sync_bundle_resources() {
    local target_bundle="$1"
    local bin_src="$2"

    run_cmd mkdir -p "${target_bundle}/Contents/MacOS" "${target_bundle}/Contents/Resources"

    # Copy base metadata/icon from APP_BUNDLE if assembling Intel bundle
    if [[ "${target_bundle}" != "${APP_BUNDLE}" ]]; then
        run_cmd cp -f "${APP_BUNDLE}/Contents/Info.plist" "${target_bundle}/Contents/Info.plist"
        if [[ -f "${APP_BUNDLE}/Contents/Resources/AppIcon.icns" ]]; then
            run_cmd cp -f "${APP_BUNDLE}/Contents/Resources/AppIcon.icns" "${target_bundle}/Contents/Resources/AppIcon.icns"
        fi
        if [[ -f "${APP_BUNDLE}/Contents/Resources/AppIcon.png" ]]; then
            run_cmd cp -f "${APP_BUNDLE}/Contents/Resources/AppIcon.png" "${target_bundle}/Contents/Resources/AppIcon.png"
        fi
    fi

    # Place main executable and keep Toho-Studio symlink for backward compatibility
    run_cmd cp -f "${bin_src}" "${target_bundle}/Contents/MacOS/TohoStudio"
    run_cmd chmod 755 "${target_bundle}/Contents/MacOS/TohoStudio"
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        strip -x "${target_bundle}/Contents/MacOS/TohoStudio" || true
        rm -f "${target_bundle}/Contents/MacOS/Toho-Studio"
        ln -s "TohoStudio" "${target_bundle}/Contents/MacOS/Toho-Studio"
    else
        echo "[DRY-RUN] strip -x ${target_bundle}/Contents/MacOS/TohoStudio && ln -sf TohoStudio ${target_bundle}/Contents/MacOS/Toho-Studio"
    fi

    # Sync latest scripts & web resources into app bundle
    if [[ -f "${RESOURCE_DIR}/Scripts/keynote_extractor.py" ]]; then
        run_cmd cp -f "${RESOURCE_DIR}/Scripts/keynote_extractor.py" "${target_bundle}/Contents/Resources/keynote_extractor.py"
        run_cmd chmod 755 "${target_bundle}/Contents/Resources/keynote_extractor.py"
        if [[ -d "${RESOURCE_DIR}/Slide&ScenarioMarker/Scripts" ]]; then
            run_cmd cp -f "${RESOURCE_DIR}/Scripts/keynote_extractor.py" "${RESOURCE_DIR}/Slide&ScenarioMarker/Scripts/keynote_extractor.py"
        fi
    fi

    if [[ -d "${SWIFT_PKG_DIR}/Sources/TohoStudio/Resources/web_psd" ]]; then
        run_cmd rsync -a --delete "${SWIFT_PKG_DIR}/Sources/TohoStudio/Resources/web_psd/" "${target_bundle}/Contents/Resources/web_psd/"
    fi

    if [[ -f "${SWIFT_PKG_DIR}/Sources/TohoStudio/Resources/app_logo.png" ]]; then
        run_cmd cp -f "${SWIFT_PKG_DIR}/Sources/TohoStudio/Resources/app_logo.png" "${target_bundle}/Contents/Resources/app_logo.png"
    fi

    if [[ -f "${REPO_ROOT}/Application/Documents/PSDTool.html" ]]; then
        run_cmd mkdir -p "${target_bundle}/Contents/Resources/Documents"
        run_cmd cp -f "${REPO_ROOT}/Application/Documents/PSDTool.html" "${target_bundle}/Contents/Resources/Documents/PSDTool.html"
    fi
    if [[ -d "${REPO_ROOT}/Application/Documents/PSDTool_files" ]]; then
        run_cmd rsync -a --delete "${REPO_ROOT}/Application/Documents/PSDTool_files/" "${target_bundle}/Contents/Resources/Documents/PSDTool_files/"
    fi

    if [[ "${DRY_RUN}" -eq 0 ]]; then
        plutil -replace CFBundleShortVersionString -string "${VERSION}" "${target_bundle}/Contents/Info.plist"
        plutil -lint "${target_bundle}/Contents/Info.plist"
        xattr -cr "${target_bundle}" || true
        codesign --force --deep --sign - "${target_bundle}"
        codesign --verify --deep --strict --verbose=2 "${target_bundle}"
        lipo -info "${target_bundle}/Contents/MacOS/TohoStudio"
    else
        echo "[DRY-RUN] plutil + xattr -cr + codesign + lipo -info on ${target_bundle}"
    fi
}

package_app_bundle() {
    local source_bundle="$1"
    local app_display_name="$2"
    local zip_out="$3"
    local dmg_out="$4"
    local vol_name="$5"

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        echo "[DRY-RUN] Package ${source_bundle} -> ${zip_out} and ${dmg_out} (vol=${vol_name})"
        return 0
    fi

    local staging_dir
    staging_dir="$(mktemp -d "/tmp/toho_studio_pkg.XXXXXX")"
    local dmg_stage="${staging_dir}/dmg_root"
    mkdir -p "${dmg_stage}"
    ditto "${source_bundle}" "${dmg_stage}/${app_display_name}"

    find "${dmg_stage}/${app_display_name}" \
        \( -name "client_secret*.json" -o -name "*.env" -o -name "*.pem" -o -name "*.keychain" -o -name ".tamper_block.lock" -o -name ".DS_Store" \) \
        -delete

    xattr -cr "${dmg_stage}/${app_display_name}" || true
    codesign --force --deep --sign - "${dmg_stage}/${app_display_name}"

    rm -f "${zip_out}"
    ditto -c -k --sequesterRsrc --keepParent "${dmg_stage}/${app_display_name}" "${zip_out}"

    ln -s /Applications "${dmg_stage}/Applications"
    rm -f "${dmg_out}"
    hdiutil create \
        -volname "${vol_name}" \
        -srcfolder "${dmg_stage}" \
        -ov -format UDZO \
        "${dmg_out}"

    rm -rf "${staging_dir}"
    echo "  Created: ${zip_out}"
    echo "  Created: ${dmg_out}"
}

consolidate_scattered_data() {
    local dst_root="$1"
    log "Consolidating scattered user data into unified path: ${dst_root}"

    run_cmd mkdir -p \
        "${dst_root}/Application/Resource/GeneratedAudio" \
        "${dst_root}/Application/Resource/TohoAIStudio/Images" \
        "${dst_root}/Application/Resource/TohoAIStudio/Videos" \
        "${dst_root}/Application/Resource/TohoAIStudio/Audio" \
        "${dst_root}/Application/Resource/MaterialStudio/Image" \
        "${dst_root}/Application/Resource/MaterialStudio/Movie" \
        "${dst_root}/Application/Resource/MaterialStudio/StoreDownloads" \
        "${dst_root}/.cache/keynote_slides" \
        "${dst_root}/.cache/keynote_extracted" \
        "${dst_root}/.cache/keynote_animations" \
        "${dst_root}/.cache/character_parts"

    local pairs=(
        "${HOME}/Library/Application Support/TohoStudio/GeneratedAudio|${dst_root}/Application/Resource/GeneratedAudio"
        "${HOME}/Library/Caches/TohoStudio/keynote_slides|${dst_root}/.cache/keynote_slides"
        "${HOME}/Library/Caches/TohoStudio/keynote_extracted|${dst_root}/.cache/keynote_extracted"
        "${HOME}/Library/Caches/TohoStudio/keynote_animations|${dst_root}/.cache/keynote_animations"
        "${HOME}/Library/Caches/TohoStudio/character_parts|${dst_root}/.cache/character_parts"
        "${HOME}/Documents/Toho-Studio/Resource|${dst_root}/Application/Resource"
        "/tmp/TohoAI_Images|${dst_root}/Application/Resource/TohoAIStudio/Images"
        "/tmp/TohoAI_Videos|${dst_root}/Application/Resource/TohoAIStudio/Videos"
        "/tmp/TohoAI_Audio|${dst_root}/Application/Resource/TohoAIStudio/Audio"
    )

    # Also safely consolidate legacy HD-SHARE installation resources if mounted and distinct
    if [[ -d "/Volumes/HD-SHARE/Toho-Studio/Application/Resource" && "${dst_root}" != "/Volumes/HD-SHARE/Toho-Studio" ]]; then
        pairs+=("/Volumes/HD-SHARE/Toho-Studio/Application/Resource|${dst_root}/Application/Resource")
    fi
    if [[ -d "/Volumes/HD-SHARE/Toho-Studio/.cache" && "${dst_root}" != "/Volumes/HD-SHARE/Toho-Studio" ]]; then
        pairs+=("/Volumes/HD-SHARE/Toho-Studio/.cache|${dst_root}/.cache")
    fi

    for pair in "${pairs[@]}"; do
        local src="${pair%%|*}"
        local dst="${pair#*|}"
        if [[ -d "${src}" && "${src}" != "${dst}" ]]; then
            echo "  Consolidating: ${src} -> ${dst}"
            run_cmd rsync -a --ignore-existing --exclude '.DS_Store' "${src}/" "${dst}/"
        fi
    done
}

echo "=================================================================="
echo "  Toho-Studio v${VERSION} Build & Unified Resource Installer"
echo "=================================================================="
echo "  Repository Root : ${REPO_ROOT}"
echo "  Host Arch       : ${HOST_ARCH}"
echo "  Target Arch     : ${RESOLVED_ARCH} (requested: ${ARCH_MODE})"
echo "  Build Intel App : ${BUILD_INTEL_APP}"
echo "  Unified Target  : ${TARGET_ROOT}"
echo "  Skip Build      : ${SKIP_BUILD}"
echo "  Skip Packages   : ${SKIP_PACKAGES}"
echo "  Skip Install    : ${SKIP_INSTALL}"
echo "  Sync /Apps      : ${SYNC_APPLICATIONS}"
echo "  Dry Run         : ${DRY_RUN}"
echo "=================================================================="

if [[ "$(uname -s)" != "Darwin" && "${DRY_RUN}" -eq 0 ]]; then
    fail "This installer must be executed on macOS (Darwin) to build SwiftUI/AppKit binaries, sign Toho-Studio.app, create .dmg packages, and install to ${TARGET_ROOT}."
fi

[[ -d "${SWIFT_PKG_DIR}" ]] || fail "Swift package directory missing: ${SWIFT_PKG_DIR}"
[[ -d "${APP_BUNDLE}" ]] || fail "App bundle missing: ${APP_BUNDLE}"
[[ -d "${RESOURCE_DIR}" ]] || fail "Resource directory missing: ${RESOURCE_DIR}"

# ------------------------------------------------------------------------------
# Step 1-3: Build macOS release binary (x86_64 / arm64 / universal) & sign
# ------------------------------------------------------------------------------
BUILT_X86_BIN=""
BUILT_ARM_BIN=""
BUILT_MAIN_BIN=""

if [[ "${SKIP_BUILD}" -eq 0 ]]; then
    log "Step 1/6: Building Toho-Studio v${VERSION} (${RESOLVED_ARCH})"
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        command -v swift >/dev/null 2>&1 || fail "'swift' command not found. Install Xcode or Command Line Tools (xcode-select --install)."
    fi

    if [[ "${RESOLVED_ARCH}" == "x86_64" || "${RESOLVED_ARCH}" == "universal" || "${BUILD_INTEL_APP}" -eq 1 ]]; then
        run_cmd swift build --package-path "${SWIFT_PKG_DIR}" --arch x86_64 -c release
        if [[ "${DRY_RUN}" -eq 0 ]]; then
            X86_BIN_DIR="$(swift build --package-path "${SWIFT_PKG_DIR}" --arch x86_64 -c release --show-bin-path)"
            BUILT_X86_BIN="${X86_BIN_DIR}/TohoStudio"
            [[ -f "${BUILT_X86_BIN}" ]] || fail "x86_64 binary not found at: ${BUILT_X86_BIN}"
        else
            BUILT_X86_BIN="${SWIFT_PKG_DIR}/.build/x86_64-apple-macosx/release/TohoStudio"
        fi
    fi

    if [[ "${RESOLVED_ARCH}" == "arm64" || "${RESOLVED_ARCH}" == "universal" ]]; then
        run_cmd swift build --package-path "${SWIFT_PKG_DIR}" --arch arm64 -c release
        if [[ "${DRY_RUN}" -eq 0 ]]; then
            ARM_BIN_DIR="$(swift build --package-path "${SWIFT_PKG_DIR}" --arch arm64 -c release --show-bin-path)"
            BUILT_ARM_BIN="${ARM_BIN_DIR}/TohoStudio"
            [[ -f "${BUILT_ARM_BIN}" ]] || fail "arm64 binary not found at: ${BUILT_ARM_BIN}"
        else
            BUILT_ARM_BIN="${SWIFT_PKG_DIR}/.build/arm64-apple-macosx/release/TohoStudio"
        fi
    fi

    if [[ "${RESOLVED_ARCH}" == "universal" ]]; then
        UNIVERSAL_TMP="$(mktemp -d "/tmp/toho_universal.XXXXXX")"
        BUILT_MAIN_BIN="${UNIVERSAL_TMP}/TohoStudio"
        run_cmd lipo -create "${BUILT_X86_BIN}" "${BUILT_ARM_BIN}" -output "${BUILT_MAIN_BIN}"
    elif [[ "${RESOLVED_ARCH}" == "x86_64" ]]; then
        BUILT_MAIN_BIN="${BUILT_X86_BIN}"
    else
        BUILT_MAIN_BIN="${BUILT_ARM_BIN}"
    fi

    log "Step 2-3/6: Syncing binaries, resources, and Ad-hoc code signature into Application/Toho-Studio.app"
    sync_bundle_resources "${APP_BUNDLE}" "${BUILT_MAIN_BIN}"

    if [[ "${BUILD_INTEL_APP}" -eq 1 ]]; then
        log "Assembling standalone Intel Mac app bundle: Application/Toho-Studio-Intel.app"
        sync_bundle_resources "${INTEL_APP_BUNDLE}" "${BUILT_X86_BIN}"
    fi

    if [[ "${DRY_RUN}" -eq 0 ]]; then
        LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        if [[ -x "${LSREGISTER}" ]]; then
            "${LSREGISTER}" -f "${APP_BUNDLE}" || true
            if [[ "${BUILD_INTEL_APP}" -eq 1 && -d "${INTEL_APP_BUNDLE}" ]]; then
                "${LSREGISTER}" -f "${INTEL_APP_BUNDLE}" || true
            fi
        fi
    fi

    if [[ -n "${UNIVERSAL_TMP:-}" && -d "${UNIVERSAL_TMP}" ]]; then
        rm -rf "${UNIVERSAL_TMP}"
    fi
else
    log "Steps 1-3 skipped (--skip-build)"
    if [[ "${DRY_RUN}" -eq 0 && "${HOST_ARCH}" == "x86_64" ]]; then
        if ! lipo -archs "${APP_BUNDLE}/Contents/MacOS/TohoStudio" | grep -q "x86_64"; then
            fail "Application/Toho-Studio.app does not contain an x86_64 slice for this Intel Mac. Re-run without --skip-build (or with --arch x86_64)."
        fi
    fi
fi

# ------------------------------------------------------------------------------
# Step 4: Refresh repository integrity_manifest.json
# ------------------------------------------------------------------------------
log "Step 4/6: Refreshing Application/Resource integrity_manifest.json"
if [[ -f "${MANIFEST_SCRIPT}" ]] && command -v python3 >/dev/null 2>&1; then
    run_cmd python3 "${MANIFEST_SCRIPT}" --resource-root "${RESOURCE_DIR}"
else
    warn "python3 or ${MANIFEST_SCRIPT} unavailable; skipping manifest refresh."
fi

# ------------------------------------------------------------------------------
# Step 5: Package sanitized DMG/ZIP archives
# ------------------------------------------------------------------------------
if [[ "${SKIP_PACKAGES}" -eq 0 ]]; then
    log "Step 5/6: Creating sanitized release packages (v${VERSION}.zip & v${VERSION}.dmg)"
    run_cmd mkdir -p "${DMG_ZIP_DIR}"

    package_app_bundle \
        "${APP_BUNDLE}" \
        "Toho-Studio.app" \
        "${DMG_ZIP_DIR}/v${VERSION}.zip" \
        "${DMG_ZIP_DIR}/v${VERSION}.dmg" \
        "Toho-Studio v${VERSION}"

    if [[ "${DRY_RUN}" -eq 0 ]]; then
        cp -f "${DMG_ZIP_DIR}/v${VERSION}.zip" "${DMG_ZIP_DIR}/v${SHORT_SERIES}.zip"
        cp -f "${DMG_ZIP_DIR}/v${VERSION}.dmg" "${DMG_ZIP_DIR}/v${SHORT_SERIES}.dmg"
    fi

    if [[ "${BUILD_INTEL_APP}" -eq 1 && ( -d "${INTEL_APP_BUNDLE}" || "${DRY_RUN}" -eq 1 ) ]]; then
        log "Creating Intel Mac release packages (v${VERSION}-intel.zip & v${VERSION}-intel.dmg)"
        package_app_bundle \
            "${INTEL_APP_BUNDLE}" \
            "Toho-Studio-Intel.app" \
            "${DMG_ZIP_DIR}/v${VERSION}-intel.zip" \
            "${DMG_ZIP_DIR}/v${VERSION}-intel.dmg" \
            "Toho-Studio v${VERSION} (Intel)"
    fi
else
    log "Step 5 skipped (--skip-packages)"
fi

# ------------------------------------------------------------------------------
# Step 6: Install unified v2.9.5 programs & resources to TARGET_ROOT
#         (Default: /Volumes/Data/TohoStudio)
# ------------------------------------------------------------------------------
if [[ "${SKIP_INSTALL}" -eq 0 ]]; then
    log "Step 6/6: Installing Toho-Studio v${VERSION} programs & resources to: ${TARGET_ROOT}"

    if [[ "${TARGET_ROOT}" == /Volumes/* ]]; then
        VOL_MOUNT="$(echo "${TARGET_ROOT}" | awk -F'/' '{print "/"$2"/"$3}')"
        if [[ "${DRY_RUN}" -eq 0 && ! -d "${VOL_MOUNT}" ]]; then
            echo ""
            echo "[ERROR] Target volume is not mounted: ${VOL_MOUNT}" >&2
            echo "Available volumes under /Volumes:" >&2
            ls -1 /Volumes >&2 || true
            echo "" >&2
            echo "Connect the volume or re-run with --prompt-path / --target-root <PATH>." >&2
            exit 1
        fi
    fi

    run_cmd mkdir -p "${TARGET_ROOT}/Application" "${TARGET_ROOT}/DMG&ZIP" "${TARGET_ROOT}/Documents" "${TARGET_ROOT}/scripts" "${TARGET_ROOT}/.cache"

    # 1. Clean-sync Toho-Studio.app (and Toho-Studio-Intel.app if present)
    run_cmd rsync -a --delete \
        --exclude '.DS_Store' \
        "${APP_BUNDLE}/" "${TARGET_ROOT}/Application/Toho-Studio.app/"

    if [[ -d "${INTEL_APP_BUNDLE}" ]]; then
        run_cmd rsync -a --delete \
            --exclude '.DS_Store' \
            "${INTEL_APP_BUNDLE}/" "${TARGET_ROOT}/Application/Toho-Studio-Intel.app/"
    fi

    # 2. Sync Swift source code (excluding local build artifacts)
    run_cmd rsync -a \
        --exclude '.build/' \
        --exclude '.swiftpm/' \
        --exclude '.DS_Store' \
        "${SWIFT_PKG_DIR}/" "${TARGET_ROOT}/Application/TohoStudio/"

    # 3. Safe additive sync for Application/Resource (never deletes existing user projects/backups)
    run_cmd rsync -a \
        --exclude '.DS_Store' \
        --exclude '.tamper_block.lock' \
        "${RESOURCE_DIR}/" "${TARGET_ROOT}/Application/Resource/"

    # 4. Sync AquesTalk, TohoAIStudio, Application/Documents, and root Application assets
    if [[ -d "${REPO_ROOT}/Application/AquesTalk" ]]; then
        run_cmd rsync -a --exclude '.DS_Store' "${REPO_ROOT}/Application/AquesTalk/" "${TARGET_ROOT}/Application/AquesTalk/"
    fi
    if [[ -d "${REPO_ROOT}/Application/TohoAIStudio" ]]; then
        run_cmd rsync -a --exclude '__pycache__/' --exclude '.DS_Store' "${REPO_ROOT}/Application/TohoAIStudio/" "${TARGET_ROOT}/Application/TohoAIStudio/"
    fi
    if [[ -d "${REPO_ROOT}/Application/Documents" ]]; then
        run_cmd rsync -a --exclude '.DS_Store' "${REPO_ROOT}/Application/Documents/" "${TARGET_ROOT}/Application/Documents/"
    fi
    for app_file in "機能停止中画面.jpg" "AIPrice.md"; do
        if [[ -f "${REPO_ROOT}/Application/${app_file}" ]]; then
            run_cmd cp -f "${REPO_ROOT}/Application/${app_file}" "${TARGET_ROOT}/Application/${app_file}"
        fi
    done

    # 5. Copy v2.9.5 release packages (if present) and README
    for pkg in "v${VERSION}.dmg" "v${VERSION}.zip" "v${VERSION}-intel.dmg" "v${VERSION}-intel.zip" "v${SHORT_SERIES}.dmg" "v${SHORT_SERIES}.zip"; do
        if [[ -f "${DMG_ZIP_DIR}/${pkg}" ]]; then
            run_cmd cp -f "${DMG_ZIP_DIR}/${pkg}" "${TARGET_ROOT}/DMG&ZIP/${pkg}"
        fi
    done
    if [[ -f "${REPO_ROOT}/Documents/README.md" ]]; then
        run_cmd cp -f "${REPO_ROOT}/Documents/README.md" "${TARGET_ROOT}/Documents/README.md"
    fi
    if [[ -f "${REPO_ROOT}/Documents/v${VERSION}_resource_page.html" ]]; then
        run_cmd cp -f "${REPO_ROOT}/Documents/v${VERSION}_resource_page.html" "${TARGET_ROOT}/Documents/v${VERSION}_resource_page.html"
    fi

    # 6. Sync latest companion suites & CommonsServer (excluding virtualenvs/caches)
    if [[ -d "${REPO_ROOT}/New" ]]; then
        run_cmd rsync -a \
            --exclude '__pycache__/' \
            --exclude '.venv/' \
            --exclude 'storage/' \
            --exclude '.DS_Store' \
            "${REPO_ROOT}/New/" "${TARGET_ROOT}/New/"
    fi
    if [[ -d "${REPO_ROOT}/TouhouRenaiSimulator" ]]; then
        run_cmd rsync -a \
            --exclude '__pycache__/' \
            --exclude '.venv/' \
            --exclude '.DS_Store' \
            "${REPO_ROOT}/TouhouRenaiSimulator/" "${TARGET_ROOT}/TouhouRenaiSimulator/"
    fi

    # 7. Copy installer scripts onto unified target for future maintenance
    run_cmd cp -f "${REPO_ROOT}/scripts/build_and_install_v2.9.5.sh" "${TARGET_ROOT}/scripts/build_and_install_v2.9.5.sh"
    run_cmd cp -f "${REPO_ROOT}/scripts/generate_integrity_manifest.py" "${TARGET_ROOT}/scripts/generate_integrity_manifest.py"
    run_cmd chmod 755 "${TARGET_ROOT}/scripts/build_and_install_v2.9.5.sh" "${TARGET_ROOT}/scripts/generate_integrity_manifest.py"
    if [[ -f "${REPO_ROOT}/install_v2.9.5.command" ]]; then
        run_cmd cp -f "${REPO_ROOT}/install_v2.9.5.command" "${TARGET_ROOT}/install_v2.9.5.command"
        run_cmd chmod 755 "${TARGET_ROOT}/install_v2.9.5.command"
    fi

    # 8. Safely consolidate scattered data from legacy folders into TARGET_ROOT
    consolidate_scattered_data "${TARGET_ROOT}"

    # 9. Re-generate integrity_manifest.json on the installed unified directory
    if [[ -f "${MANIFEST_SCRIPT}" ]] && command -v python3 >/dev/null 2>&1; then
        run_cmd python3 "${MANIFEST_SCRIPT}" --resource-root "${TARGET_ROOT}/Application/Resource"
    fi

    # 10. Persist unified path to UserDefaults, clear quarantine, verify signatures, and create direct launcher
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        defaults write jp.nanndemoya.TohoStudio TohoStudio_CustomBasePath "${TARGET_ROOT}" || true
        defaults write jp.nanndemoya.TohoStudio TohoStudio_HasConfiguredBasePath -bool true || true

        xattr -cr "${TARGET_ROOT}/Application/Toho-Studio.app" || true
        codesign --verify --deep --strict "${TARGET_ROOT}/Application/Toho-Studio.app"
        if [[ -d "${TARGET_ROOT}/Application/Toho-Studio-Intel.app" ]]; then
            xattr -cr "${TARGET_ROOT}/Application/Toho-Studio-Intel.app" || true
            codesign --verify --deep --strict "${TARGET_ROOT}/Application/Toho-Studio-Intel.app"
        fi

        # Create direct launcher with TOHOSTUDIO_BASE_PATH set (bypasses LaunchServices -10657 on external volumes)
        cat <<'LAUNCHER_EOF' > "${TARGET_ROOT}/Toho-Studioを起動.command"
#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
export TOHOSTUDIO_BASE_PATH="${SCRIPT_DIR}"
nohup "${SCRIPT_DIR}/Application/Toho-Studio.app/Contents/MacOS/TohoStudio" >/dev/null 2>&1 &
LAUNCHER_EOF
        chmod 755 "${TARGET_ROOT}/Toho-Studioを起動.command"

        INSTALLED_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${TARGET_ROOT}/Application/Toho-Studio.app/Contents/Info.plist")"
        INSTALLED_ARCHS="$(lipo -archs "${TARGET_ROOT}/Application/Toho-Studio.app/Contents/MacOS/TohoStudio")"
        echo "  Verified installed app version : v${INSTALLED_VER}"
        echo "  Verified installed app archs   : ${INSTALLED_ARCHS}"
        echo "  Unified Target Path            : ${TARGET_ROOT}"
        echo "  Installed app bundle           : ${TARGET_ROOT}/Application/Toho-Studio.app"
        echo "  Direct launcher                : ${TARGET_ROOT}/Toho-Studioを起動.command"
    fi
else
    log "Step 6 skipped (--skip-install)"
fi

# Optional: Sync to /Applications/Toho-Studio.app
if [[ "${SYNC_APPLICATIONS}" -eq 1 ]]; then
    log "Syncing Toho-Studio.app to /Applications/Toho-Studio.app"
    run_cmd rsync -a --delete "${APP_BUNDLE}/" "/Applications/Toho-Studio.app/"
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        xattr -cr "/Applications/Toho-Studio.app" || true
        codesign --verify --deep --strict "/Applications/Toho-Studio.app"
    fi
fi

echo ""
echo "=================================================================="
echo "  Toho-Studio v${VERSION} completed successfully!"
echo "=================================================================="
if [[ "${SKIP_INSTALL}" -eq 0 ]]; then
    echo "  Unified Install Path  : ${TARGET_ROOT}"
    echo "  Direct Launch         : open \"${TARGET_ROOT}/Toho-Studioを起動.command\""
fi
if [[ "${SKIP_PACKAGES}" -eq 0 ]]; then
    echo "  Release Packages      : ${DMG_ZIP_DIR}/v${VERSION}.dmg , v${VERSION}.zip"
    if [[ "${BUILD_INTEL_APP}" -eq 1 ]]; then
        echo "  Intel Mac Packages    : ${DMG_ZIP_DIR}/v${VERSION}-intel.dmg , v${VERSION}-intel.zip"
    fi
fi
echo "=================================================================="
