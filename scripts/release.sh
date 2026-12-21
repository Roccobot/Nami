#!/bin/sh
# Builds Nami for distribution: signed with the Developer ID of team J6SM3AC6V9, notarized by
# Apple and stapled, then zipped as build/Release/Nami-<version>.zip, the file a GitHub release
# carries. The notary credentials live in the login keychain under the profile named by
# NOTARY_PROFILE (default: difform-notary, the one stored with `xcrun notarytool
# store-credentials`); the script never sees the password.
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
codesign --verify --deep --strict "$APP"
# Nami ships for Apple Silicon only: no Mach-O file in the bundle may keep an Intel slice.
INTEL=$(find "$APP" -type f -perm -u+x -exec sh -c 'lipo -archs "$1" 2>/dev/null | grep -q x86_64 && echo "$1"' _ {} \;)
if [ -n "$INTEL" ]; then
  echo "Intel code left in the app (run scripts/thin-ffmpeg-kit.sh):" >&2; echo "$INTEL" >&2; exit 1
fi
# Notarization refuses the debugging entitlement that a plain build adds.
if codesign -d --entitlements - "$APP" 2>/dev/null | grep -q get-task-allow; then
  echo "get-task-allow is still in the signature" >&2; exit 1
fi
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
echo "$ZIP"
