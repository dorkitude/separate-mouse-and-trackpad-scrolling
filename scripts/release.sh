#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.1.1}"
APP_NAME="SeparateScroll"
BUILD_DIR="$ROOT/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
ZIP_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}-universal.zip"
DMG_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}-universal.dmg"

if [[ -z "${SIGNING_IDENTITY:-}" ]]; then
    SIGNING_IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')"
fi

if [[ -z "${SIGNING_IDENTITY:-}" ]]; then
    echo "error: No 'Developer ID Application' certificate found in Keychain." >&2
    echo "Import your Developer ID Application .p12 or set SIGNING_IDENTITY explicitly." >&2
    exit 1
fi

export VERSION SIGNING_IDENTITY
"$ROOT/scripts/build.sh"

# Create notarization / release zip preserving symlinks & extended attributes
rm -f "$ZIP_PATH" "$DMG_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

# Create drag-to-Applications DMG
STAGING_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGING_DIR"' EXIT
cp -R "$APP_BUNDLE" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"
hdiutil create -volname "Separate Scroll" -srcfolder "$STAGING_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null
codesign --force --timestamp --sign "$SIGNING_IDENTITY" "$DMG_PATH"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "Submitting DMG to Apple notarization service (profile: $NOTARY_PROFILE)..."
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP_BUNDLE"
    xcrun stapler staple "$DMG_PATH"

    # Re-zip the stapled .app so the zip contains the notarized & stapled bundle
    rm -f "$ZIP_PATH"
    ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

    spctl --assess --type execute --verbose "$APP_BUNDLE"
    echo "Notarized & stapled release artifacts:"
else
    echo "NOTARY_PROFILE not set; skipping notarization (signed only)."
    echo "Signed release artifacts:"
fi

echo "  $DMG_PATH"
echo "  $ZIP_PATH"
