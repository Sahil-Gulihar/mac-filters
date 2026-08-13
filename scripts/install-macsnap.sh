#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

echo "Building MacSnap and the virtual camera…"
swift build -c release --product MacSnap --product MacSnapExtension

APP_SRC=".build/release/MacSnap"
EXT_SRC=".build/release/MacSnapExtension"
DEST="/Applications/MacSnap.app"

rm -rf "$DEST"
mkdir -p "$DEST/Contents/MacOS"
mkdir -p "$DEST/Contents/Resources/Filters"
mkdir -p "$DEST/Contents/Library/SystemExtensions/dev.macsnap.app.camera.systemextension/Contents/MacOS"
mkdir -p "$DEST/Contents/Library/SystemExtensions/dev.macsnap.app.camera.systemextension/Contents/Resources/Filters"

cp "$APP_SRC" "$DEST/Contents/MacOS/MacSnap"
cp Sources/MacSnapApp/Info.plist "$DEST/Contents/Info.plist"
cp -R Sources/MacSnapPipeline/Filters/. "$DEST/Contents/Resources/Filters/"

EXT="$DEST/Contents/Library/SystemExtensions/dev.macsnap.app.camera.systemextension"
cp "$EXT_SRC" "$EXT/Contents/MacOS/MacSnapExtension"
cp Sources/MacSnapExtension/Info.plist "$EXT/Contents/Info.plist"
cp -R Sources/MacSnapPipeline/Filters/. "$EXT/Contents/Resources/Filters/"

echo "Signing…"
codesign --force --sign - --identifier dev.macsnap.app.camera \
  --entitlements Sources/MacSnapExtension/MacSnapExtension.entitlements "$EXT"
codesign --force --sign - --identifier dev.macsnap.app \
  --entitlements Sources/MacSnapApp/MacSnap.entitlements "$DEST"

echo "Launching MacSnap (menu bar icon, top-right)…"
open "$DEST"
echo
echo "Next:"
echo "  1. Click the camera-filters icon in the menu bar"
echo "  2. Click Enable for Zoom, Meet, FaceTime"
echo "  3. Allow the extension in System Settings if asked"
echo "  4. In Zoom/Meet: Camera → MacSnap Camera"
