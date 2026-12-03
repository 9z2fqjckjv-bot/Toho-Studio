#!/usr/bin/env bash
# ==============================================================================
# Toho-Studio v2.9.4 macOS Build, Package & External HDD (HD-SHARE) Installer
# ==============================================================================
# Keeps the current Application/ hierarchy intact while applying the latest
# Toho-Studio v2.9.4 code, bundle resources, sanitized DMG/ZIP packages, and
# installing the complete v2.9.4 resource tree to the external HDD (HD-SHARE).
# ==============================================================================

set -euo pipefail

VERSION="2.9.4"
SHORT_SERIES="2.9"
DEFAULT_VOLUME_NAME="HD-SHARE"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

VOLUME_NAME="${DEFAULT_VOLUME_NAME}"
TARGET_ROOT=""
SKIP_BUILD=0
SKIP_PACKAGES=0
SKIP_INSTALL=0
SYNC_APPLICATIONS=0
DRY_RUN=0

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Build Toho-Studio v${VERSION} on macOS, package sanitized DMG/ZIP archives,
and install v${VERSION} resources to an external HDD (default: /Volumes/${DEFAULT_VOLUME_NAME}/Toho-Studio).

Options:
  --volume <NAME>        External HDD volume name under /Volumes (default: ${DEFAULT_VOLUME_NAME})
  --target-root <PATH>   Explicit install directory path (overrides --volume)
  --skip-build           Skip 'swift build -c release' and app bundle binary update
  --skip-packages        Skip DMG/ZIP package generation under DMG&ZIP/
  --skip-install         Build & package in repo only; do not copy to external HDD
  --sync-applications    Also sync Toho-Studio.app to /Applications/Toho-Studio.app
  --dry-run              Show planned actions without modifying files
  -h, --help             Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --volume)
            VOLUME_NAME="${2:?Missing value for --volume}"
            shift 2
            ;;
        --target-root)
            TARGET_ROOT="${2:?Missing value for --target-root}"
            shift 2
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

if [[ -z "${TARGET_ROOT}" ]]; then
    TARGET_ROOT="/Volumes/${VOLUME_NAME}/Toho-Studio"
fi

APP_BUNDLE="${REPO_ROOT}/Application/Toho-Studio.app"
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

echo "=================================================================="
echo "  Toho-Studio v${VERSION} Build & External HDD Installer"
echo "=================================================================="
echo "  Repository Root : ${REPO_ROOT}"
echo "  Target HDD Path : ${TARGET_ROOT}"
echo "  Skip Build      : ${SKIP_BUILD}"
echo "  Skip Packages   : ${SKIP_PACKAGES}"
echo "  Skip Install    : ${SKIP_INSTALL}"
echo "  Sync /Apps      : ${SYNC_APPLICATIONS}"
echo "  Dry Run         : ${DRY_RUN}"
echo "=================================================================="

if [[ "$(uname -s)" != "Darwin" && "${DRY_RUN}" -eq 0 ]]; then
    fail "This installer must be executed on macOS (Darwin) to build SwiftUI/AppKit binaries, sign Toho-Studio.app, create .dmg packages, and access /Volumes/${VOLUME_NAME}."
fi

# Verify required directories in repository
[[ -d "${SWIFT_PKG_DIR}" ]] || fail "Swift package directory missing: ${SWIFT_PKG_DIR}"
[[ -d "${APP_BUNDLE}" ]] || fail "App bundle missing: ${APP_BUNDLE}"
[[ -d "${RESOURCE_DIR}" ]] || fail "Resource directory missing: ${RESOURCE_DIR}"

# ------------------------------------------------------------------------------
# Step 1: Build macOS release binary and update Application/Toho-Studio.app
# ------------------------------------------------------------------------------
if [[ "${SKIP_BUILD}" -eq 0 ]]; then
    log "Step 1/6: Building Toho-Studio v${VERSION} (swift build -c release)"
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        command -v swift >/dev/null 2>&1 || fail "'swift' command not found. Install Xcode or Command Line Tools (xcode-select --install)."
    fi

    run_cmd swift build --package-path "${SWIFT_PKG_DIR}" -c release

    if [[ "${DRY_RUN}" -eq 0 ]]; then
        BIN_DIR="$(swift build --package-path "${SWIFT_PKG_DIR}" -c release --show-bin-path)"
        BUILT_BIN="${BIN_DIR}/TohoStudio"
        [[ -f "${BUILT_BIN}" ]] || fail "Compiled binary not found at: ${BUILT_BIN}"
    else
        BUILT_BIN="${SWIFT_PKG_DIR}/.build/release/TohoStudio"
    fi

    log "Step 2/6: Syncing binaries, Info.plist, and bundle resources into Application/Toho-Studio.app"
    run_cmd mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources"

    # Place both TohoStudio (CFBundleExecutable) and Toho-Studio (legacy alias/binary)
    run_cmd cp -f "${BUILT_BIN}" "${APP_BUNDLE}/Contents/MacOS/TohoStudio"
    run_cmd cp -f "${BUILT_BIN}" "${APP_BUNDLE}/Contents/MacOS/Toho-Studio"
    run_cmd chmod 755 "${APP_BUNDLE}/Contents/MacOS/TohoStudio" "${APP_BUNDLE}/Contents/MacOS/Toho-Studio"

    # Sync latest scripts & web resources into app bundle
    if [[ -f "${RESOURCE_DIR}/Scripts/keynote_extractor.py" ]]; then
        run_cmd cp -f "${RESOURCE_DIR}/Scripts/keynote_extractor.py" "${APP_BUNDLE}/Contents/Resources/keynote_extractor.py"
        run_cmd chmod 755 "${APP_BUNDLE}/Contents/Resources/keynote_extractor.py"
        if [[ -d "${RESOURCE_DIR}/Slide&ScenarioMarker/Scripts" ]]; then
            run_cmd cp -f "${RESOURCE_DIR}/Scripts/keynote_extractor.py" "${RESOURCE_DIR}/Slide&ScenarioMarker/Scripts/keynote_extractor.py"
        fi
    fi

    if [[ -d "${SWIFT_PKG_DIR}/Sources/TohoStudio/Resources/web_psd" ]]; then
        run_cmd rsync -a --delete "${SWIFT_PKG_DIR}/Sources/TohoStudio/Resources/web_psd/" "${APP_BUNDLE}/Contents/Resources/web_psd/"
    fi

    if [[ -f "${SWIFT_PKG_DIR}/Sources/TohoStudio/Resources/app_logo.png" ]]; then
        run_cmd cp -f "${SWIFT_PKG_DIR}/Sources/TohoStudio/Resources/app_logo.png" "${APP_BUNDLE}/Contents/Resources/app_logo.png"
    fi

    if [[ -f "${REPO_ROOT}/Application/Documents/PSDTool.html" ]]; then
        run_cmd mkdir -p "${APP_BUNDLE}/Contents/Resources/Documents"
        run_cmd cp -f "${REPO_ROOT}/Application/Documents/PSDTool.html" "${APP_BUNDLE}/Contents/Resources/Documents/PSDTool.html"
    fi
    if [[ -d "${REPO_ROOT}/Application/Documents/PSDTool_files" ]]; then
        run_cmd rsync -a --delete "${REPO_ROOT}/Application/Documents/PSDTool_files/" "${APP_BUNDLE}/Contents/Resources/Documents/PSDTool_files/"
    fi

    # Verify Info.plist version is 2.9.4
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        plutil -replace CFBundleShortVersionString -string "${VERSION}" "${APP_BUNDLE}/Contents/Info.plist"
        plutil -lint "${APP_BUNDLE}/Contents/Info.plist"
    else
        echo "[DRY-RUN] plutil -replace CFBundleShortVersionString -string ${VERSION} ${APP_BUNDLE}/Contents/Info.plist"
    fi

    # Ad-hoc code sign & register with LaunchServices
    log "Step 3/6: Applying Ad-hoc code signature (codesign --force --deep --sign -)"
    run_cmd codesign --force --deep --sign - "${APP_BUNDLE}"
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        codesign --verify --deep --strict --verbose=2 "${APP_BUNDLE}"
        LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        if [[ -x "${LSREGISTER}" ]]; then
            "${LSREGISTER}" -f "${APP_BUNDLE}" || true
        fi
    fi
else
    log "Steps 1-3 skipped (--skip-build)"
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
# Step 5: Package sanitized v2.9.4.zip / v2.9.4.dmg (+ v2.9.zip / v2.9.dmg)
# ------------------------------------------------------------------------------
if [[ "${SKIP_PACKAGES}" -eq 0 ]]; then
    log "Step 5/6: Creating sanitized release packages (v${VERSION}.zip & v${VERSION}.dmg)"
    run_cmd mkdir -p "${DMG_ZIP_DIR}"

    if [[ "${DRY_RUN}" -eq 0 ]]; then
        STAGING_DIR="$(mktemp -d "/tmp/toho_studio_v${VERSION}_stage.XXXXXX")"
        trap 'rm -rf "${STAGING_DIR}"' EXIT

        DMG_STAGE="${STAGING_DIR}/dmg_root"
        mkdir -p "${DMG_STAGE}"
        ditto "${APP_BUNDLE}" "${DMG_STAGE}/Toho-Studio.app"

        # Sanitize any accidental credential / secret / tamper lock files from staged bundle
        find "${DMG_STAGE}/Toho-Studio.app" \
            \( -name "client_secret*.json" -o -name "*.env" -o -name "*.pem" -o -name "*.keychain" -o -name ".tamper_block.lock" -o -name ".DS_Store" \) \
            -delete

        # Re-sign staged app to keep seal clean after sanitization
        codesign --force --deep --sign - "${DMG_STAGE}/Toho-Studio.app"

        # Build ZIP archive (matching v2.9.3.zip structure: Toho-Studio.app at root)
        ZIP_PATH="${DMG_ZIP_DIR}/v${VERSION}.zip"
        rm -f "${ZIP_PATH}"
        ditto -c -k --sequesterRsrc --keepParent "${DMG_STAGE}/Toho-Studio.app" "${ZIP_PATH}"

        # Build DMG image with /Applications drag-install link
        ln -s /Applications "${DMG_STAGE}/Applications"
        DMG_PATH="${DMG_ZIP_DIR}/v${VERSION}.dmg"
        rm -f "${DMG_PATH}"
        hdiutil create \
            -volname "Toho-Studio v${VERSION}" \
            -srcfolder "${DMG_STAGE}" \
            -ov -format UDZO \
            "${DMG_PATH}"

        # Mirror to v2.9.zip / v2.9.dmg rolling series artifacts
        cp -f "${ZIP_PATH}" "${DMG_ZIP_DIR}/v${SHORT_SERIES}.zip"
        cp -f "${DMG_PATH}" "${DMG_ZIP_DIR}/v${SHORT_SERIES}.dmg"

        echo "  Created: ${ZIP_PATH}"
        echo "  Created: ${DMG_PATH}"
    else
        echo "[DRY-RUN] Create sanitized ${DMG_ZIP_DIR}/v${VERSION}.zip and ${DMG_ZIP_DIR}/v${VERSION}.dmg (+ v${SHORT_SERIES}.zip/dmg)"
    fi
else
    log "Step 5 skipped (--skip-packages)"
fi

# ------------------------------------------------------------------------------
# Step 6: Install v2.9.4 resources onto external HDD (/Volumes/HD-SHARE)
# ------------------------------------------------------------------------------
if [[ "${SKIP_INSTALL}" -eq 0 ]]; then
    log "Step 6/6: Installing Toho-Studio v${VERSION} resources to external HDD: ${TARGET_ROOT}"

    # Verify target parent volume is mounted (when under /Volumes/...)
    if [[ "${TARGET_ROOT}" == /Volumes/* ]]; then
        VOL_MOUNT="$(echo "${TARGET_ROOT}" | awk -F'/' '{print "/"$2"/"$3}')"
        if [[ "${DRY_RUN}" -eq 0 && ! -d "${VOL_MOUNT}" ]]; then
            echo ""
            echo "[ERROR] External HDD volume is not mounted: ${VOL_MOUNT}" >&2
            echo "Available volumes under /Volumes:" >&2
            ls -1 /Volumes >&2 || true
            echo "" >&2
            echo "Connect external HDD '${VOLUME_NAME}' and re-run, or pass --target-root <PATH>." >&2
            exit 1
        fi
    fi

    run_cmd mkdir -p "${TARGET_ROOT}/Application" "${TARGET_ROOT}/DMG&ZIP" "${TARGET_ROOT}/Documents" "${TARGET_ROOT}/scripts"

    # 1. Clean-sync Toho-Studio.app bundle so code signatures stay valid
    run_cmd rsync -a --delete \
        --exclude '.DS_Store' \
        "${APP_BUNDLE}/" "${TARGET_ROOT}/Application/Toho-Studio.app/"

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

    # 5. Copy v2.9.4 release packages (if present) and README
    for pkg in "v${VERSION}.dmg" "v${VERSION}.zip" "v${SHORT_SERIES}.dmg" "v${SHORT_SERIES}.zip"; do
        if [[ -f "${DMG_ZIP_DIR}/${pkg}" ]]; then
            run_cmd cp -f "${DMG_ZIP_DIR}/${pkg}" "${TARGET_ROOT}/DMG&ZIP/${pkg}"
        fi
    done
    if [[ -f "${REPO_ROOT}/Documents/README.md" ]]; then
        run_cmd cp -f "${REPO_ROOT}/Documents/README.md" "${TARGET_ROOT}/Documents/README.md"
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

    # 7. Copy installer scripts onto HDD for future maintenance
    run_cmd cp -f "${REPO_ROOT}/scripts/build_and_install_v2.9.4.sh" "${TARGET_ROOT}/scripts/build_and_install_v2.9.4.sh"
    run_cmd cp -f "${REPO_ROOT}/scripts/generate_integrity_manifest.py" "${TARGET_ROOT}/scripts/generate_integrity_manifest.py"
    run_cmd chmod 755 "${TARGET_ROOT}/scripts/build_and_install_v2.9.4.sh" "${TARGET_ROOT}/scripts/generate_integrity_manifest.py"

    # 8. Re-generate integrity_manifest.json on the installed external HDD
    if [[ -f "${MANIFEST_SCRIPT}" ]] && command -v python3 >/dev/null 2>&1; then
        run_cmd python3 "${MANIFEST_SCRIPT}" --resource-root "${TARGET_ROOT}/Application/Resource"
    fi

    # 9. Verify installed app signature on external HDD
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        codesign --verify --deep --strict "${TARGET_ROOT}/Application/Toho-Studio.app"
        INSTALLED_VER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${TARGET_ROOT}/Application/Toho-Studio.app/Contents/Info.plist")"
        echo "  Verified installed app version : v${INSTALLED_VER}"
        echo "  Installed app bundle           : ${TARGET_ROOT}/Application/Toho-Studio.app"
    fi
else
    log "Step 6 skipped (--skip-install)"
fi

# Optional: Sync to /Applications/Toho-Studio.app
if [[ "${SYNC_APPLICATIONS}" -eq 1 ]]; then
    log "Syncing Toho-Studio.app to /Applications/Toho-Studio.app"
    run_cmd rsync -a --delete "${APP_BUNDLE}/" "/Applications/Toho-Studio.app/"
    if [[ "${DRY_RUN}" -eq 0 ]]; then
        codesign --verify --deep --strict "/Applications/Toho-Studio.app"
    fi
fi

echo ""
echo "=================================================================="
echo "  Toho-Studio v${VERSION} completed successfully!"
echo "=================================================================="
if [[ "${SKIP_INSTALL}" -eq 0 ]]; then
    echo "  External HDD Location : ${TARGET_ROOT}"
    echo "  Launch App            : open \"${TARGET_ROOT}/Application/Toho-Studio.app\""
fi
if [[ "${SKIP_PACKAGES}" -eq 0 ]]; then
    echo "  Release Packages      : ${DMG_ZIP_DIR}/v${VERSION}.dmg , v${VERSION}.zip"
fi
echo "=================================================================="
