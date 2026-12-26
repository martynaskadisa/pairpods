#!/bin/sh
# Builds PairPods.app next to this script.
# ./build.sh --install also puts it in /Applications and starts it from there.
set -e
cd "$(dirname "$0")"

APP=PairPods.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -target arm64-apple-macos26.0 -parse-as-library \
    PairPods.swift ContentView.swift Model.swift Bluetooth.swift SharedOutput.swift \
    -o "$APP/Contents/MacOS/PairPods"

# The app icon is a Liquid Glass icon (edit PairPods.icon in Icon Composer); compiling it needs Xcode.
xcrun actool PairPods.icon --compile "$APP/Contents/Resources" --app-icon PairPods --platform macosx \
    --minimum-deployment-target 26.0 --output-partial-info-plist /dev/null > /dev/null

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.martynaskadisa.pairpods</string>
    <key>CFBundleName</key><string>PairPods</string>
    <key>CFBundleIconFile</key><string>PairPods</string>
    <key>CFBundleIconName</key><string>PairPods</string>
    <key>CFBundleExecutable</key><string>PairPods</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>NSBluetoothAlwaysUsageDescription</key><string>PairPods finds and connects your headphones.</string>
</dict>
</plist>
PLIST

# A real identity keeps the Bluetooth permission across rebuilds;
# without one the app is signed ad hoc and macOS asks again after every build.
IDENTITY=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development[^"]*\)".*/\1/p' | head -1)
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP"

if [ "$1" = "--install" ]; then
    pkill -x PairPods && sleep 1 || true  # give it a moment to go, or open fails
    rm -rf "/Applications/$APP"
    ditto "$APP" "/Applications/$APP"
    open "/Applications/$APP"
    echo "Installed /Applications/$APP"
fi
