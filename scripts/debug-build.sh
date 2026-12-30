#!/bin/sh
# Builds the Debug app (NamiDbg, bundle identifier com.roccobot.nami.debug) signed with the
# Developer ID of team J6SM3AC6V9 instead of an ad-hoc signature, and prints its path.
# macOS remembers privacy permissions (Desktop, Documents, Downloads, network volumes) per bundle
# identifier and signing certificate. An ad-hoc signature changes with every build, so each build
# would ask again, and a test run left alone stops at the first prompt; with the team's
# certificate the answers given once stay valid for every later build.
# The Debug identifier keeps test builds apart from the installed Nami (com.roccobot.nami): their
# settings, caches and permissions never mix.
# Run it under the build lock of the hub: buildlock.sh scripts/debug-build.sh [BUILD_SETTING=value ...]
# Packages come from public places: without netrc Xcode would ask for the passwords of the keychain,
# and the build would wait for an answer.
# The packages too are built for Apple silicon alone, as the app is: the encoders have no Intel code.
set -eu
cd "$(dirname "$0")/.."
DD=build/DerivedData
xcodebuild -jobs 4 -project FlowVision.xcodeproj -scheme FlowVision -configuration Debug \
  -derivedDataPath "$DD" -destination 'generic/platform=macOS' -packageAuthorizationProvider netrc \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM=J6SM3AC6V9 \
  PROVISIONING_PROFILE_SPECIFIER= ARCHS=arm64 "$@" build -quiet
APP="$DD/Build/Products/Debug/NamiDbg.app"
REQ=$(codesign -d -r- "$APP" 2>&1)
case "$REQ" in
  *'identifier "com.roccobot.nami.debug"'*'certificate leaf[subject.OU] = J6SM3AC6V9'*) ;;
  *) echo "The Debug app is not signed with the team's certificate:" >&2; echo "$REQ" >&2; exit 1 ;;
esac
echo "$APP"
