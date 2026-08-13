#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -f Sources/MacSnapPreview/Filters/dog/ears.png ]]; then
  echo "Generating filter art..."
  swift scripts/generate-preview-filters.swift
fi

echo "Building MacSnapPreview..."
swift build -c release --product MacSnapPreview

BIN=".build/release/MacSnapPreview"
APP=".build/MacSnap Preview.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/MacSnapPreview"
cp Sources/MacSnapPreview/Info.plist "$APP/Contents/Info.plist"

# SPM resource bundle lives next to the binary; the app must keep it there
# so Bundle.module resolves.
BUNDLE=$(find .build/release -maxdepth 1 -name '*MacSnapPreview*.bundle' | head -1 || true)
if [[ -n "${BUNDLE}" ]]; then
  cp -R "$BUNDLE" "$APP/Contents/MacOS/"
fi

# Fallback copy of packs into Resources so FilterCatalog can find them.
cp -R Sources/MacSnapPreview/Filters "$APP/Contents/Resources/Filters"

codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "Opening $APP"
open "$APP"
echo
echo "Keys:  1 Dog   2 Shades   3 Warm   0 Bypass   [ ] intensity   Q quit"
echo "Allow the camera when macOS asks."
