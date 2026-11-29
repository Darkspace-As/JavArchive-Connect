#!/bin/bash
# Build a device binary WITHOUT distribution signing; no secrets or provisioning.
set -euo pipefail
umask 077
if [[ $# != 1 ]]; then
  echo "Usage: bash native/scripts/build-device-ipa.sh NEW_OUTPUT_DIRECTORY" >&2
  exit 2
fi
if [[ "$(uname -s)" != Darwin ]]; then
  echo "A Mac with Xcode and the iOS SDK is required." >&2
  exit 2
fi
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$1"
mkdir "$out"
out="$(cd "$out" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$root"
bash scripts/prepare-assets.sh
xcodegen generate
xcodebuild -project JavConnect.xcodeproj -scheme JavConnect -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$tmp/derived" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
app="$tmp/derived/Build/Products/Release-iphoneos/JavConnect.app"
plist="$app/Info.plist"
test -f "$plist"
test -s "$app/Assets.car"
icon_name="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIcons:CFBundlePrimaryIcon:CFBundleIconName' "$plist")"
[[ "$icon_name" == AppIcon ]]
for name in Icon02 Icon03 Icon04 Icon05 Icon06 Icon07 Icon08 Icon09; do
  /usr/libexec/PlistBuddy -c "Print :CFBundleIcons:CFBundleAlternateIcons:$name" "$plist" >/dev/null
  echo "Verified alternate icon: $name"
done
platform="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleSupportedPlatforms:0' "$plist")"
[[ "$platform" == iPhoneOS ]]
exe="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$plist")"
[[ "$exe" == JavConnect ]]
test -f "$app/$exe"
[[ "$(xcrun lipo -archs "$app/$exe")" == arm64 ]]
xcrun vtool -show-build "$app/$exe" | grep -E '^[[:space:]]*platform[[:space:]]+IOS[[:space:]]*$'
test ! -e "$app/embedded.mobileprovision"
test ! -e "$app/_CodeSignature"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")"
[[ "$build" =~ ^[0-9]+$ ]]
mkdir "$tmp/Payload"
ditto "$app" "$tmp/Payload/JavConnect.app"
ipa="JavConnect-$version-unsigned-arm64.ipa"
ditto -c -k --keepParent "$tmp/Payload" "$tmp/$ipa"
unzip -tq "$tmp/$ipa"
unzip -p "$tmp/$ipa" Payload/JavConnect.app/Info.plist > "$tmp/verified.plist"
cmp "$plist" "$tmp/verified.plist"
mv "$tmp/$ipa" "$out/$ipa"
(
  cd "$out"
  shasum -a 256 "$ipa" > SHA256SUMS.txt
  {
    printf 'version=%s\nbuild=%s\nplatform=iPhoneOS\narch=arm64\nsigning=unsigned\n' "$version" "$build"
    printf 'commit=%s\n' "$(git -C "$root" rev-parse HEAD)"
    xcodebuild -version
  } > BUILD-INFO.txt
)
printf 'Unsigned device package: %s/%s\n' "$out" "$ipa"
