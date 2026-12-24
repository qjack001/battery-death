#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Battery Death"
DIST_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${APP_BUNDLE:-${DIST_DIR}/${APP_NAME}.app}"

if [[ ! -d "${APP_BUNDLE}" ]]; then
    echo "Error: app bundle not found at ${APP_BUNDLE}" >&2
    echo "Run ./scripts/bundle.sh (or 'make app') first." >&2
    exit 1
fi

if ! command -v hdiutil >/dev/null 2>&1; then
    echo "Error: hdiutil is required to package a .dmg (macOS only)." >&2
    exit 1
fi

VERSION="${VERSION:-}"
if [[ -z "${VERSION}" && -x /usr/libexec/PlistBuddy && -f "${APP_BUNDLE}/Contents/Info.plist" ]]; then
    VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${APP_BUNDLE}/Contents/Info.plist" 2>/dev/null || true)"
fi

ARCH_LABEL="${ARCH:-$(uname -m)}"
if [[ -n "${DMG_PATH:-}" ]]; then
    OUTPUT_DMG="${DMG_PATH}"
elif [[ -n "${VERSION}" ]]; then
    OUTPUT_DMG="${DIST_DIR}/Battery-Death-${VERSION}-${ARCH_LABEL}.dmg"
else
    OUTPUT_DMG="${DIST_DIR}/Battery-Death-${ARCH_LABEL}.dmg"
fi

mkdir -p "$(dirname "${OUTPUT_DMG}")"

STAGING_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "${STAGING_DIR}"
}
trap cleanup EXIT

echo "==> Staging ${APP_NAME}.app and Applications shortcut..."
if command -v ditto >/dev/null 2>&1; then
    ditto "${APP_BUNDLE}" "${STAGING_DIR}/${APP_NAME}.app"
else
    cp -R "${APP_BUNDLE}" "${STAGING_DIR}/${APP_NAME}.app"
fi
ln -s /Applications "${STAGING_DIR}/Applications"

echo "==> Creating DMG at ${OUTPUT_DMG}..."
rm -f "${OUTPUT_DMG}"

MAX_ATTEMPTS=3
for attempt in $(seq 1 "${MAX_ATTEMPTS}"); do
    if hdiutil create \
        -volname "${APP_NAME}" \
        -srcfolder "${STAGING_DIR}" \
        -ov \
        -format UDZO \
        -imagekey zlib-level=9 \
        "${OUTPUT_DMG}"; then
        break
    fi

    if [[ "${attempt}" -eq "${MAX_ATTEMPTS}" ]]; then
        echo "Error: hdiutil create failed after ${MAX_ATTEMPTS} attempts." >&2
        exit 1
    fi

    echo "hdiutil create failed (attempt ${attempt}/${MAX_ATTEMPTS}); retrying in 5s..." >&2
    sleep 5
done

echo "==> Done: ${OUTPUT_DMG}"
