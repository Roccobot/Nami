#!/bin/sh
# Builds Nami for distribution: signed with the Developer ID of team J6SM3AC6V9, notarized by
# Apple and stapled, then zipped as build/Release/Nami-<version>.zip, the file a GitHub release
# carries. The notary credentials live in the login keychain under the profile named by
# NOTARY_PROFILE (default: difform-notary, the one stored with `xcrun notarytool
# store-credentials`); the script never sees the password.
# Last it writes build/Release/appcast-item.xml, the Sparkle entry for Nami/appcast.xml of the site:
# the zip signed with the update key, which sign_update takes from the Keychain (account nami) or,
# with SPARKLE_KEY="--ed-key-file -", from standard input (the key from the backup zip, piped in).
set -eu
cd "$(dirname "$0")/.."
PROFILE=${NOTARY_PROFILE:-difform-notary}
DD=build/DerivedData
xcodebuild -project FlowVision.xcodeproj -scheme FlowVision -configuration Release \
  -derivedDataPath "$DD" -destination 'generic/platform=macOS' \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM=J6SM3AC6V9 \
  PROVISIONING_PROFILE_SPECIFIER= OTHER_CODE_SIGN_FLAGS=--timestamp \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO clean build -quiet
APP=$DD/Build/Products/Release/Nami.app
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")
# The Quick Look extension inside the app: macOS wants it in a sandbox, and Apple refuses an
# extension whose version is not the app's.
APPEX=$APP/Contents/PlugIns/NamiQuickLook.appex
[ -d "$APPEX" ] || { echo "The Quick Look extension is missing from the app" >&2; exit 1; }
APPEX_VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APPEX/Contents/Info.plist")
APPEX_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APPEX/Contents/Info.plist")
if [ "$APPEX_VERSION ($APPEX_BUILD)" != "$VERSION ($BUILD)" ]; then
  echo "The Quick Look extension is $APPEX_VERSION ($APPEX_BUILD), the app $VERSION ($BUILD): set the same MARKETING_VERSION and CURRENT_PROJECT_VERSION for both targets" >&2
  exit 1
fi
if ! codesign -d --entitlements - "$APPEX" 2>/dev/null | grep -A 2 com.apple.security.app-sandbox | grep -q true; then
  echo "The Quick Look extension is not in a sandbox" >&2; exit 1
fi
# Sparkle ships universal binaries, and Xcode signs only the outside of its framework: keep the
# arm64 part, then sign its nested code inside out with the Developer ID, the Downloader with its
# own entitlements, and seal the app again over the new framework (no --deep, which would sign the
# Downloader without them).
SPARKLE=$APP/Contents/Frameworks/Sparkle.framework/Versions/B
IDENTITY=$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=\(Developer ID Application: .*\)$/\1/p' | head -n 1)
[ -n "$IDENTITY" ] || { echo "The app is not signed with a Developer ID" >&2; exit 1; }
find "$SPARKLE" -type f -perm -u+x | while read -r BIN; do
  if lipo -archs "$BIN" 2>/dev/null | grep -q x86_64; then lipo "$BIN" -thin arm64 -output "$BIN"; fi
done
SIGN="codesign --force --timestamp --options runtime --sign"
$SIGN "$IDENTITY" --preserve-metadata=entitlements "$SPARKLE/XPCServices/Downloader.xpc"
$SIGN "$IDENTITY" "$SPARKLE/XPCServices/Installer.xpc"
$SIGN "$IDENTITY" "$SPARKLE/Autoupdate"
$SIGN "$IDENTITY" "$SPARKLE/Updater.app"
$SIGN "$IDENTITY" "$APP/Contents/Frameworks/Sparkle.framework"
# Xcode has already signed the extension with its own entitlements; the seal of the app covers it.
$SIGN "$IDENTITY" --preserve-metadata=entitlements "$APP"
codesign --verify --deep --strict "$APP"
# Nami ships for Apple Silicon only: no Mach-O file in the bundle may keep an Intel slice.
INTEL=$(find "$APP" -type f -perm -u+x -exec sh -c 'lipo -archs "$1" 2>/dev/null | grep -q x86_64 && echo "$1"' _ {} \;)
if [ -n "$INTEL" ]; then
  echo "Intel code left in the app (run scripts/thin-ffmpeg-kit.sh):" >&2; echo "$INTEL" >&2; exit 1
fi
# Notarization refuses the debugging entitlement that a plain build adds.
for BUNDLE in "$APP" "$APPEX"; do
  if codesign -d --entitlements - "$BUNDLE" 2>/dev/null | grep -q get-task-allow; then
    echo "get-task-allow is still in the signature of $BUNDLE" >&2; exit 1
  fi
done
mkdir -p build/Release
ZIP=build/Release/Nami-$VERSION.zip
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
RESULT=$(xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait --output-format json)
echo "$RESULT"
# notarytool exits with 0 even when Apple rejects the app: read the status.
STATUS=$(printf '%s' "$RESULT" | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["status"])')
if [ "$STATUS" != "Accepted" ]; then
  ID=$(printf '%s' "$RESULT" | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
  xcrun notarytool log "$ID" --keychain-profile "$PROFILE" >&2
  exit 1
fi
xcrun stapler staple "$APP"
# The zip sent to Apple has no ticket inside: zip the stapled app again.
rm "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
spctl --assess --type execute --verbose=2 "$APP"
# The appcast entry: the zip signed with the update key, the signature Sparkle checks before it
# installs an update. Sparkle's tools come with the package Xcode fetched.
SIGN_UPDATE=$DD/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update
# shellcheck disable=SC2086
SIGNATURE=$("$SIGN_UPDATE" ${SPARKLE_KEY:---account nami} "$ZIP")
python3 scripts/appcast_item.py "$VERSION" "$BUILD" "$SIGNATURE" > build/Release/appcast-item.xml
echo "$ZIP"
echo build/Release/appcast-item.xml
