#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TAG=""
OUTPUT_DIR="${ROOT_DIR}/build/release"
VERIFY_TAG_ONLY=0
SKIP_BUILD=0
INFO_PLIST="${ROOT_DIR}/AppSupport/Info.plist"
APP_BUNDLE="${ROOT_DIR}/build/JustHighlights.app"
STAGING_DIR=""

cleanup() {
    if [[ -n "${STAGING_DIR}" && -d "${STAGING_DIR}" ]]; then
        rm -rf "${STAGING_DIR}"
    fi
}
trap cleanup EXIT

usage() {
    cat <<'EOF'
Usage: scripts/package-release.sh --tag <tag> [options]

Options:
  --tag <tag>          SemVer release tag (e.g. v1.21.1 or v1.21.1-beta.1) [required]
  --output-dir <dir>   Output directory for release artifacts (default: build/release)
  --verify-tag-only    Validate tag syntax and Info.plist version match, then exit 0
  --skip-build         Skip scripts/bundle-app.sh and package --app-bundle directly
  --info-plist <path>  Path to Info.plist (default: AppSupport/Info.plist)
  --app-bundle <path>  Path to signed .app bundle (default: build/JustHighlights.app)
EOF
}

require_arg_value() {
    local flag="$1"
    local remaining="$2"
    local value="${3:-}"
    if [[ "${remaining}" -lt 2 || -z "${value}" ]]; then
        echo "Error: ${flag} requires a non-empty value" >&2
        usage >&2
        exit 1
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --tag)
            require_arg_value "$1" "$#" "${2:-}"
            TAG="$2"
            shift 2
            ;;
        --output-dir)
            require_arg_value "$1" "$#" "${2:-}"
            OUTPUT_DIR="$2"
            shift 2
            ;;
        --info-plist)
            require_arg_value "$1" "$#" "${2:-}"
            INFO_PLIST="$2"
            shift 2
            ;;
        --app-bundle)
            require_arg_value "$1" "$#" "${2:-}"
            APP_BUNDLE="$2"
            shift 2
            ;;
        --verify-tag-only)
            VERIFY_TAG_ONLY=1
            shift
            ;;
        --skip-build)
            SKIP_BUILD=1
            shift
            ;;
        *)
            echo "Error: unknown argument '$1'" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ -z "${TAG}" ]]; then
    echo "Error: --tag is required" >&2
    usage >&2
    exit 1
fi

if [[ "${OUTPUT_DIR}" != "/" ]]; then
    OUTPUT_DIR="${OUTPUT_DIR%/}"
fi
if [[ "${APP_BUNDLE}" != "/" ]]; then
    APP_BUNDLE="${APP_BUNDLE%/}"
fi

TAG_REGEX='^v([0-9]+\.[0-9]+\.[0-9]+)(-[0-9A-Za-z.-]+)?$'
if [[ ! "${TAG}" =~ ${TAG_REGEX} ]]; then
    echo "Error: invalid tag '${TAG}'; expected SemVer tag matching ${TAG_REGEX}" >&2
    exit 1
fi
TAG_BASE_VERSION="${BASH_REMATCH[1]}"

if [[ ! -f "${INFO_PLIST}" ]]; then
    echo "Error: Info.plist not found at ${INFO_PLIST}" >&2
    exit 1
fi

PLIST_VERSION="$(plutil -extract CFBundleShortVersionString raw "${INFO_PLIST}" 2>/dev/null || true)"
if [[ -z "${PLIST_VERSION}" ]]; then
    echo "Error: CFBundleShortVersionString missing or unreadable in ${INFO_PLIST}" >&2
    exit 1
fi

if [[ "${TAG_BASE_VERSION}" != "${PLIST_VERSION}" ]]; then
    echo "Error: tag '${TAG}' (base version ${TAG_BASE_VERSION}) does not match CFBundleShortVersionString '${PLIST_VERSION}' in ${INFO_PLIST}" >&2
    exit 1
fi

if [[ "${VERIFY_TAG_ONLY}" -eq 1 ]]; then
    echo "Verified tag '${TAG}' matches CFBundleShortVersionString '${PLIST_VERSION}' in ${INFO_PLIST}"
    exit 0
fi

if [[ "${SKIP_BUILD}" -eq 0 ]]; then
    echo "==> Building release app bundle via scripts/bundle-app.sh..."
    BUILD_CONFIG=release CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}" "${ROOT_DIR}/scripts/bundle-app.sh"
fi

if [[ ! -d "${APP_BUNDLE}" ]]; then
    echo "Error: app bundle not found at ${APP_BUNDLE}" >&2
    exit 1
fi

echo "==> Verifying code signature for ${APP_BUNDLE}..."
codesign --verify --deep --strict "${APP_BUNDLE}"

EXECUTABLE_PATH="${APP_BUNDLE}/Contents/MacOS/JustHighlightsApp"
if [[ ! -x "${EXECUTABLE_PATH}" ]]; then
    echo "Error: app executable not found or not executable at ${EXECUTABLE_PATH}" >&2
    exit 1
fi

BINARY_ARCHS="$(lipo -archs "${EXECUTABLE_PATH}" 2>/dev/null || true)"
if ! printf '%s\n' "${BINARY_ARCHS}" | grep -qw "arm64"; then
    echo "Error: executable ${EXECUTABLE_PATH} must include arm64 architecture (found: ${BINARY_ARCHS:-<none>})" >&2
    exit 1
fi

DMG_NAME="JustHighlights-${TAG}-macos-arm64.dmg"
ZIP_NAME="JustHighlights-${TAG}-macos-arm64.zip"
CHECKSUM_NAME="SHA256SUMS.txt"

mkdir -p "${OUTPUT_DIR}"
rm -f "${OUTPUT_DIR}/${DMG_NAME}" "${OUTPUT_DIR}/${ZIP_NAME}" "${OUTPUT_DIR}/${CHECKSUM_NAME}"

echo "==> Creating ${ZIP_NAME}..."
ditto -c -k --sequesterRsrc --keepParent "${APP_BUNDLE}" "${OUTPUT_DIR}/${ZIP_NAME}"

echo "==> Creating ${DMG_NAME}..."
STAGING_DIR="$(mktemp -d)"
ditto "${APP_BUNDLE}" "${STAGING_DIR}/JustHighlights.app"
ln -s /Applications "${STAGING_DIR}/Applications"
hdiutil create \
    -volname "JustHighlights ${TAG}" \
    -srcfolder "${STAGING_DIR}" \
    -ov \
    -format UDZO \
    "${OUTPUT_DIR}/${DMG_NAME}" >/dev/null
hdiutil verify "${OUTPUT_DIR}/${DMG_NAME}" >/dev/null

echo "==> Generating and verifying ${CHECKSUM_NAME}..."
(
    cd "${OUTPUT_DIR}"
    shasum -a 256 "${DMG_NAME}" "${ZIP_NAME}" > "${CHECKSUM_NAME}"
    shasum -a 256 -c "${CHECKSUM_NAME}"
)

echo "==> Release artifacts ready in ${OUTPUT_DIR}:"
echo "  - ${OUTPUT_DIR}/${DMG_NAME}"
echo "  - ${OUTPUT_DIR}/${ZIP_NAME}"
echo "  - ${OUTPUT_DIR}/${CHECKSUM_NAME}"
