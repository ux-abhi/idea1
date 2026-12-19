#!/bin/sh
# © Pexilim
# Builds the Mac download: a Release archive signed with Developer ID (Xcode signs it with the team's certificate),
# notarized by Apple, in a DMG that is notarized too. macOS opens it without any warning.
# Usage: apps/Blink/scripts/release.sh            → apps/Blink/build/release/Blink-<version>.dmg
#        apps/Blink/scripts/release.sh users      → apps/Blink/build/release-users/Blink-for-Users-<version>.dmg
# Needs Config/Local.xcconfig (DEVELOPMENT_TEAM, bundle ID prefix, BLINK_CLOUD_URL) and, once per Mac, the notary login:
#   xcrun notarytool store-credentials blink-notary --apple-id <your Apple ID> --team-id <team ID>
set -eu
cd "$(dirname "$0")/.."
PROFILE=${NOTARY_PROFILE:-blink-notary}
if [ "${1:-}" = users ]; then
  SCHEME="Blink for Users"; NAME=Blink; FILE=Blink-for-Users; OUT=build/release-users
else
  SCHEME=Blink; NAME=Blink; FILE=Blink; OUT=build/release
fi
TEAM=$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' Config/Local.xcconfig | tail -1)
[ -n "$TEAM" ] || { echo "error: no DEVELOPMENT_TEAM in Config/Local.xcconfig"; exit 1; }
rm -rf "$OUT" && mkdir -p "$OUT"

xcodebuild -project Blink.xcodeproj -scheme "$SCHEME" -destination 'generic/platform=macOS' \
  -archivePath "$OUT/Blink.xcarchive" -allowProvisioningUpdates archive -quiet
cat > "$OUT/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>developer-id</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$TEAM</string>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$OUT/Blink.xcarchive" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/export.plist" -allowProvisioningUpdates -quiet

APP="$OUT/export/$NAME.app"
codesign --verify --deep --strict "$APP"
codesign -dv --verbose=2 "$APP" 2>&1 | grep -q "Authority=Developer ID Application" || { echo "error: not signed with Developer ID"; exit 1; }
# The download must be as protected as the Xcode build: sandboxed, with calendar access, and no debugging entitlement.
ENT=$(codesign -d --entitlements - "$APP" 2>/dev/null)
for key in app-sandbox network.client network.server personal-information.calendars; do
  echo "$ENT" | grep -q "com.apple.security.$key" || { echo "error: the build lacks com.apple.security.$key"; exit 1; }
done
if echo "$ENT" | grep -q get-task-allow; then echo "error: debugging entitlement in a release build"; exit 1; fi
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
/usr/libexec/PlistBuddy -c "Print BlinkCloudURL" "$APP/Contents/Info.plist" >/dev/null 2>&1 \
  || { echo "error: no BLINK_CLOUD_URL in Local.xcconfig"; exit 1; }

# Apple checks the app, then its ticket is stapled on, so it opens without a warning even offline.
ditto -c -k --keepParent "$APP" "$OUT/Blink.zip"
xcrun notarytool submit "$OUT/Blink.zip" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
rm "$OUT/Blink.zip"

# The DMG: Blink and a link to Applications to drag it onto.
STAGE="$OUT/dmg"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$NAME.app"
ln -s /Applications "$STAGE/Applications"
DMG="$OUT/$FILE-$VERSION.dmg"
# The disk shows Blink's eyes when mounted: the app's icon as the volume icon (a writable image first, then compressed).
RW="$OUT/rw.dmg"
hdiutil create -volname "$NAME $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" -quiet
MOUNT=$(hdiutil attach "$RW" -nobrowse -noautoopen | awk -F'\t' '/\/Volumes\//{print $NF}')
cp "$APP/Contents/Resources/AppIcon.icns" "$MOUNT/.VolumeIcon.icns"
xcrun SetFile -a C "$MOUNT"
hdiutil detach "$MOUNT" -quiet
hdiutil convert "$RW" -format UDZO -ov -o "$DMG" -quiet
rm -f "$RW"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"
# The DMG itself isn't signed (the Developer ID key stays with Xcode's account); its ticket and the app's signature are what count.
xcrun stapler validate "$DMG"
spctl -a -t exec -vv "$APP"
shasum -a 256 "$DMG" | tee "$DMG.sha256"
# The site links to a fixed name; keep a copy under it.
cp "$DMG" "$OUT/$FILE.dmg"
if [ "$FILE" = Blink-for-Users ]; then
  # Sparkle's feed: the update signed with the key in this Mac's login Keychain (generate_keys --account blink-for-users).
  SIGN=$(find build ~/Library/Developer/Xcode/DerivedData -path '*artifacts/sparkle/Sparkle/bin/sign_update' 2>/dev/null | head -1)
  [ -n "$SIGN" ] || { echo "error: Sparkle's sign_update not found; build the app once in Xcode"; exit 1; }
  # The backup key file (git-ignored keys/) signs without a Keychain prompt; else the login Keychain.
  KEYFILE=../../keys/sparkle-blink-for-users.key
  if [ -f "$KEYFILE" ]; then ATTRS=$("$SIGN" --ed-key-file "$KEYFILE" "$DMG"); else ATTRS=$("$SIGN" --account blink-for-users "$DMG"); fi
  BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP/Contents/Info.plist")
  MIN=$(/usr/libexec/PlistBuddy -c "Print LSMinimumSystemVersion" "$APP/Contents/Info.plist")
  cat > "$OUT/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel>
<title>Blink</title>
<item>
<title>Blink $VERSION</title>
<pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
<sparkle:version>$BUILD</sparkle:version>
<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>$MIN</sparkle:minimumSystemVersion>
<enclosure url="https://downloads.blinkk.app/$FILE-$VERSION.dmg" $ATTRS type="application/octet-stream"/>
</item>
</channel>
</rss>
XML
  echo "Wrote $OUT/appcast.xml: upload $FILE-$VERSION.dmg, $FILE.dmg and appcast.xml (see marketing/site/README.md)"
fi
rm -rf "$OUT/Blink.xcarchive" "$OUT/export" "$OUT/export.plist" "$STAGE"
echo "Built $DMG"
