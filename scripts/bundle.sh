#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Battery Death"
EXECUTABLE_NAME="BatteryDeath"
DIST_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

cd "${ROOT_DIR}"

BUILD_ARGS=(-c release)
if [[ -n "${ARCH:-}" ]]; then
    BUILD_ARGS+=(--arch "${ARCH}")
fi

echo "==> Building release binary (${EXECUTABLE_NAME}${ARCH:+, arch=${ARCH}})..."
swift build "${BUILD_ARGS[@]}"

BIN_DIR="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)"
BIN_PATH="${BIN_DIR}/${EXECUTABLE_NAME}"

if [[ ! -f "${BIN_PATH}" ]]; then
    echo "Error: built binary not found at ${BIN_PATH}" >&2
    exit 1
fi

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}" "${MACOS_DIR}/${EXECUTABLE_NAME}"
chmod +x "${MACOS_DIR}/${EXECUTABLE_NAME}"
cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"

PLIST_PATH="${CONTENTS_DIR}/Info.plist"
if [[ -n "${VERSION:-}" ]]; then
    echo "==> Setting CFBundleShortVersionString to ${VERSION}..."
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "${PLIST_PATH}"
fi
if [[ -n "${BUILD_NUMBER:-}" ]]; then
    echo "==> Setting CFBundleVersion to ${BUILD_NUMBER}..."
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "${PLIST_PATH}"
fi

ICON_PNG="${ROOT_DIR}/Resources/AppIcon.png"
if [[ -f "${ICON_PNG}" ]] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
    echo "==> Generating AppIcon.icns..."
    ICONSET_TMP="$(mktemp -d)"
    ICONSET_DIR="${ICONSET_TMP}/AppIcon.iconset"
    mkdir -p "${ICONSET_DIR}"
    for size in 16 32 128 256 512; do
        sips -z "${size}" "${size}" "${ICON_PNG}" --out "${ICONSET_DIR}/icon_${size}x${size}.png" >/dev/null
        double_size=$((size * 2))
        sips -z "${double_size}" "${double_size}" "${ICON_PNG}" --out "${ICONSET_DIR}/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "${ICONSET_DIR}" -o "${RESOURCES_DIR}/AppIcon.icns"
    rm -rf "${ICONSET_TMP}"
fi

ICON_COMPOSER_BUNDLE="${ROOT_DIR}/Resources/AppIcon.icon"
if [[ -d "${ICON_COMPOSER_BUNDLE}" ]] && command -v xcrun >/dev/null 2>&1 && xcrun --find actool >/dev/null 2>&1; then
    echo "==> Compiling AppIcon.icon with actool..."
    ACTOOL_OUT="$(mktemp -d)"
    MIN_SYS_VER="$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "${PLIST_PATH}" 2>/dev/null || echo "13.0")"
    # Redirect stdin from /dev/null to avoid Xcode 27 actool/ibtoold "Bad file descriptor" errors.
    if xcrun actool "${ICON_COMPOSER_BUNDLE}" \
        --compile "${ACTOOL_OUT}" \
        --output-format human-readable-text \
        --notices --warnings \
        --app-icon AppIcon \
        --include-all-app-icons \
        --enable-on-demand-resources NO \
        --development-region en \
        --target-device mac \
        --minimum-deployment-target "${MIN_SYS_VER}" \
        --platform macosx \
        --output-partial-info-plist "${ACTOOL_OUT}/assetcatalog_generated_info.plist" \
        < /dev/null; then
        if [[ -f "${ACTOOL_OUT}/Assets.car" ]]; then
            cp "${ACTOOL_OUT}/Assets.car" "${RESOURCES_DIR}/Assets.car"
            /usr/libexec/PlistBuddy -c "Set :CFBundleIconName AppIcon" "${PLIST_PATH}" 2>/dev/null \
                || /usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "${PLIST_PATH}"
            echo "==> Embedded Liquid Glass Assets.car (CFBundleIconName=AppIcon)"
            if [[ ! -f "${RESOURCES_DIR}/AppIcon.icns" && -f "${ACTOOL_OUT}/AppIcon.icns" ]]; then
                cp "${ACTOOL_OUT}/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
            fi
        else
            echo "Warning: actool exited 0 without emitting Assets.car (Xcode 26+ required for .icon bundles); using AppIcon.icns only." >&2
        fi
    else
        echo "Warning: actool failed to compile AppIcon.icon (Xcode 26+ required for .icon bundles); using AppIcon.icns only." >&2
    fi
    rm -rf "${ACTOOL_OUT}"
fi

if command -v codesign >/dev/null 2>&1; then
    echo "==> Ad-hoc code signing ${APP_BUNDLE}..."
    codesign --force --deep --sign - "${APP_BUNDLE}"
fi

echo "==> Done: ${APP_BUNDLE}"
