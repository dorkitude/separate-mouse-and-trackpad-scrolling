#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
APP_NAME="SeparateScroll"
BUILD_DIR="$ROOT/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
MACOS_DIR="$APP_BUNDLE/Contents/MacOS"
RESOURCES_DIR="$APP_BUNDLE/Contents/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

SWIFT_SOURCES=(
    "$ROOT/Sources/ScrollInterceptor.swift"
    "$ROOT/Sources/AppDelegate.swift"
)

COMMON_FLAGS=(
    -O
    -parse-as-library
    -framework AppKit
    -framework CoreGraphics
    -framework ApplicationServices
    -framework ServiceManagement
)

echo "Building universal binary (arm64 + x86_64) for $APP_NAME v$VERSION..."
swiftc "${SWIFT_SOURCES[@]}" "${COMMON_FLAGS[@]}" -target arm64-apple-macos13.0 -o "$BUILD_DIR/${APP_NAME}-arm64"
swiftc "${SWIFT_SOURCES[@]}" "${COMMON_FLAGS[@]}" -target x86_64-apple-macos13.0 -o "$BUILD_DIR/${APP_NAME}-x86_64"
lipo -create -output "$MACOS_DIR/$APP_NAME" "$BUILD_DIR/${APP_NAME}-arm64" "$BUILD_DIR/${APP_NAME}-x86_64"
rm -f "$BUILD_DIR/${APP_NAME}-arm64" "$BUILD_DIR/${APP_NAME}-x86_64"

sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD_NUMBER/g" \
    "$ROOT/Resources/Info.plist" > "$APP_BUNDLE/Contents/Info.plist"

if [[ -n "${SIGNING_IDENTITY:-}" ]]; then
    echo "Signing with Developer ID: $SIGNING_IDENTITY"
    codesign --force --deep --options runtime --timestamp \
        --sign "$SIGNING_IDENTITY" \
        "$APP_BUNDLE"
else
    echo "No SIGNING_IDENTITY set; applying ad-hoc signature for local development..."
    codesign --force --deep --sign - "$APP_BUNDLE"
fi

codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
echo "Built: $APP_BUNDLE"
