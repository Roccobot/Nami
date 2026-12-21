#!/bin/sh
# Nami runs on Apple Silicon only (ARCHS = arm64), but the prebuilt ffmpeg-kit frameworks are
# universal. This keeps only their arm64 slice, in place, in ../ffmpeg-kit-build next to the
# clone, and declares arm64 alone in each xcframework's Info.plist. Run it once after unpacking
# ffmpeg-kit; running it again changes nothing. release.sh refuses an app with Intel code left.
set -eu
cd "$(dirname "$0")/../../ffmpeg-kit-build/bundle-apple-xcframework-macos"
for xc in *.xcframework; do
  name=${xc%.xcframework}
  for bin in "$xc"/macos-*/"$name".framework/Versions/A/"$name"; do
    if lipo -archs "$bin" | grep -q x86_64; then
      lipo -thin arm64 "$bin" -output "$bin.arm64"
      mv "$bin.arm64" "$bin"
    fi
    echo "$(lipo -archs "$bin")  $bin"
  done
  plist=$xc/Info.plist
  i=0
  while /usr/libexec/PlistBuddy -c "Print :AvailableLibraries:$i" "$plist" >/dev/null 2>&1; do
    /usr/libexec/PlistBuddy -c "Delete :AvailableLibraries:$i:SupportedArchitectures" \
      -c "Add :AvailableLibraries:$i:SupportedArchitectures array" \
      -c "Add :AvailableLibraries:$i:SupportedArchitectures:0 string arm64" "$plist"
    i=$((i + 1))
  done
done
