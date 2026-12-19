#!/bin/bash
# Builds a native Apple Silicon "Klondike Noir.app" into ./build
set -euo pipefail
cd "$(dirname "$0")"

ARCH="${ARCH:-arm64}"   # set ARCH=x86_64 for an Intel build
swift build -c release --arch "$ARCH"
BIN_DIR="$(swift build -c release --arch "$ARCH" --show-bin-path)"

APP="build/Klondike Noir.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/KlondikeNoir" "$APP/Contents/MacOS/KlondikeNoir"
cp Support/Info.plist "$APP/Contents/Info.plist"
# Optional: VERSION=1.2.3 ./make-app.sh stamps that version into the app (the release workflow does this from the tag).
if [ -n "${VERSION:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER:-1}" "$APP/Contents/Info.plist"
fi
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature: required for arm64 binaries to launch; no developer account needed.
codesign --force --deep --sign - "$APP"

echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/KlondikeNoir"))"
echo "Run it with:  open \"$APP\""
