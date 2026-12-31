#!/bin/sh
set -e

case "$*" in
    ""|--install) ;;
    *) echo "usage: $0 [--install]" >&2; exit 2 ;;
esac

cd "$(dirname "$0")"

APP=PairPods.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -target arm64-apple-macos26.0 -parse-as-library \
    *.swift -o "$APP/Contents/MacOS/PairPods"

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
    <key>CFBundleVersion</key><string>0.1.0</string>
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
    pkill -x PairPods || true
    tries=0
    while pgrep -x PairPods > /dev/null; do
        tries=$((tries + 1))
        [ "$tries" -le 50 ] || { echo "PairPods is still running; quit it and try again." >&2; exit 1; }
        sleep 0.1
    done
    rm -rf "/Applications/$APP"
    ditto "$APP" "/Applications/$APP"
    open "/Applications/$APP"
    echo "Installed /Applications/$APP"
fi
