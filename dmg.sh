#!/bin/sh
# Builds PairPods.dmg for a release, with the app signed and notarized by Apple, and writes its version and
# checksum into the Homebrew cask.
#
# Xcode does the signing with the account in its settings, for the paid Apple Developer team in APPLE_TEAM_ID.
# Needs uv, for dmgbuild (brew install uv).
set -e

: "${APPLE_TEAM_ID:?set it to the ID of your Apple Developer team}"

cd "$(dirname "$0")"

DMG=PairPods.dmg
CASK=Casks/pairpods.rb
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

./build.sh

# Xcode only signs archives, so wrap the app in one.
ARCHIVE=$WORK/PairPods.xcarchive
ARCHIVED=$ARCHIVE/Products/Applications/PairPods.app
mkdir -p "$ARCHIVE/Products/Applications"
ditto PairPods.app "$ARCHIVED"
VERSION=$(plutil -extract CFBundleShortVersionString raw "$ARCHIVED/Contents/Info.plist")
# Signing over the development signature would leave the name and email in it readable in the app.
codesign --remove-signature "$ARCHIVED"
codesign --options runtime --sign - "$ARCHIVED"

cat > "$ARCHIVE/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>ArchiveVersion</key><integer>2</integer>
    <key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
    <key>Name</key><string>PairPods</string>
    <key>SchemeName</key><string>PairPods</string>
    <key>ApplicationProperties</key>
    <dict>
        <key>ApplicationPath</key><string>Applications/PairPods.app</string>
        <key>Architectures</key><array><string>arm64</string></array>
        <key>CFBundleIdentifier</key><string>com.martynaskadisa.pairpods</string>
        <key>CFBundleShortVersionString</key><string>$VERSION</string>
        <key>CFBundleVersion</key><string>$VERSION</string>
        <key>Team</key><string>$APPLE_TEAM_ID</string>
    </dict>
</dict>
</plist>
PLIST

cat > "$WORK/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>developer-id</string>
    <key>destination</key><string>upload</string>
    <key>signingStyle</key><string>automatic</string>
    <key>teamID</key><string>$APPLE_TEAM_ID</string>
</dict>
</plist>
PLIST

echo "Signing and sending to Apple for notarization"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$WORK/export.plist" -allowProvisioningUpdates \
    > "$WORK/log" 2>&1 || { cat "$WORK/log" >&2; exit 1; }

tries=0
until xcodebuild -exportNotarizedApp -archivePath "$ARCHIVE" -exportPath "$WORK/notarized" > "$WORK/log" 2>&1; do
    tries=$((tries + 1))
    [ "$tries" -le 60 ] || { cat "$WORK/log" >&2; exit 1; }
    sleep 15
done
APP=$WORK/notarized/PairPods.app
xcrun stapler validate -q "$APP"

rm -f "$DMG"
uvx dmgbuild==2.0.0 -s dmg/settings.py -D app="$APP" PairPods "$DMG" > /dev/null

SHA=$(shasum -a 256 "$DMG" | cut -d ' ' -f 1)
sed -i '' -e "s/^  version .*/  version \"$VERSION\"/" -e "s/^  sha256 .*/  sha256 \"$SHA\"/" "$CASK"

echo "Built $DMG $VERSION and updated $CASK"
