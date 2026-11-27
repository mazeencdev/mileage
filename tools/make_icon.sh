#!/bin/zsh
# Regenerates AppIcon.icns and docs/brand.png from Sources/Logo.swift.
set -e
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
cp tools/make_icon.swift "$TMP/main.swift"
xcrun swiftc -swift-version 5 -target arm64-apple-macos14.0 \
  "$TMP/main.swift" Sources/Logo.swift Sources/Theme.swift Sources/Scale.swift Sources/Models.swift -o "$TMP/make_icon"
"$TMP/make_icon" "$TMP"
iconutil -c icns "$TMP/AppIcon.iconset" -o AppIcon.icns
cp "$TMP/brand-preview.png" docs/brand.png
rm -rf "$TMP"
echo "Made AppIcon.icns and docs/brand.png"
