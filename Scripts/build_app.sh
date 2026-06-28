#!/bin/bash
#
# Builds Vocalis and packages it into a proper macOS .app bundle,
# then ad-hoc code-signs it so microphone/accessibility permissions work.
#
# Usage:
#   ./Scripts/build_app.sh            # release build
#   ./Scripts/build_app.sh debug      # debug build
#
set -euo pipefail

CONFIG="${1:-release}"
APP_NAME="Vocalis"
BUNDLE_ID="com.vocalis.app"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

BUILD_DIR=".build/${CONFIG}"
APP_DIR="${ROOT_DIR}/dist/${APP_NAME}.app"
CONTENTS="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RES_DIR="${CONTENTS}/Resources"

echo "==> Building ($CONFIG)…"
swift build -c "$CONFIG"

BINARY="${BUILD_DIR}/${APP_NAME}"
if [[ ! -f "$BINARY" ]]; then
    echo "error: built binary not found at $BINARY" >&2
    exit 1
fi

echo "==> Assembling app bundle…"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"

cp "$BINARY" "${MACOS_DIR}/${APP_NAME}"
cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS}/Info.plist"

# Copy any SwiftPM resource bundles (e.g. KeyboardShortcuts) next to the app
# resources so Bundle.module can find them at runtime.
shopt -s nullglob
for bundle in "${BUILD_DIR}"/*.bundle; do
    echo "    bundling $(basename "$bundle")"
    cp -R "$bundle" "${RES_DIR}/"
done
shopt -u nullglob

# Marker so LaunchServices treats the directory as an app bundle.
printf 'APPL????' > "${CONTENTS}/PkgInfo"

SIGNING_IDENTITY="-"
if security find-identity -p codesigning -v | grep -q '"Vocalis Development"'; then
    SIGNING_IDENTITY="Vocalis Development"
    echo "==> Code signing with local identity '$SIGNING_IDENTITY' (prevents TCC permission resets)…"
else
    echo "==> Code signing (ad-hoc)…"
    echo "    Tip: Run ./Scripts/create_developer_cert.sh to create a self-signed root cert"
    echo "         and prevent macOS from resetting Microphone/Accessibility/Input Monitoring"
    echo "         permissions on every rebuild."
fi

codesign --force --deep \
    --sign "$SIGNING_IDENTITY" \
    --identifier "$BUNDLE_ID" \
    --entitlements "${ROOT_DIR}/Resources/${APP_NAME}.entitlements" \
    "$APP_DIR"

echo "==> Verifying signature…"
codesign --verify --verbose=2 "$APP_DIR" || true

echo ""
echo "Built: ${APP_DIR}"
echo "Open with:  open \"${APP_DIR}\""
