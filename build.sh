#!/bin/bash
# Builds "AK820 Control.app" into ./build (pass --install to copy it to /Applications).
set -euo pipefail
cd "$(dirname "$0")"

# Extra options for swift build (the Homebrew formula passes --disable-sandbox).
FLAGS=${SWIFT_FLAGS:-}

swift build -c release $FLAGS
APP="build/AK820 Control.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release $FLAGS --show-bin-path)/AK820Control" "$APP/Contents/MacOS/AK820Control"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - --entitlements Resources/AK820Control.entitlements "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "/Applications/AK820 Control.app"
    cp -R "$APP" /Applications/
    echo "Installed to /Applications/AK820 Control.app"
fi
