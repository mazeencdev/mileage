#!/bin/zsh
# Builds "Mileage.app" next to this script.  ./build.sh --install also installs it to /Applications.
set -e
cd "$(dirname "$0")"
APP="Mileage.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
xcrun swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos14.0 \
  Sources/*.swift -o "$APP/Contents/MacOS/Mileage"
cp Info.plist "$APP/Contents/Info.plist"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP"

# ./build.sh --install  → also replaces the copy in /Applications and reopens it
if [ "$1" = "--install" ]; then
  pkill -f "Mileage.app/Contents/MacOS/Mileage" 2>/dev/null || true; sleep 1
  rm -rf "/Applications/$APP"
  ditto "$APP" "/Applications/$APP"
  open "/Applications/$APP"
  echo "Installed to /Applications"
fi
