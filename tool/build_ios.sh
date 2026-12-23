#!/usr/bin/env bash
# Builds an unsigned iOS IPA of Stillwave for sideloading (docs/IOS.md).
#
#   tool/build_ios.sh              # build/installer/Stillwave-X.Y.Z-ios.ipa
#   tool/build_ios.sh --skip-core  # reuse ios/StillwaveIOS/Frameworks as is
#
# The IPA is not signed: AltStore, SideStore, Sideloadly or `xcrun devicectl`
# re-sign it with the installer's own Apple ID. Nothing here needs, reads or
# commits signing material; a local ios/Signing.xcconfig is ignored because
# Flutter builds with --no-codesign.
#
# Needs Xcode, CocoaPods, a JDK (17+) for the Kotlin/Native core, and Apple
# Silicon or an arm64 GitHub macOS runner.
set -euo pipefail

skip_core=false
for arg in "$@"; do
  case "$arg" in
    --skip-core) skip_core=true ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

version=$(sed -nE 's/^version:[[:space:]]*([0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?)(\+[0-9]+)?[[:space:]]*$/\1/p' pubspec.yaml | head -1)
[[ -n "$version" ]] || { echo "Invalid version in pubspec.yaml." >&2; exit 1; }

# 1. The shared Kotlin core as StillwaveCore.xcframework, into the pod.
if [[ "$skip_core" != true ]]; then
  ./android/gradlew -p native/ios installIosCore
fi
test -d ios/StillwaveIOS/Frameworks/StillwaveCore.xcframework/ios-arm64 \
  || { echo "StillwaveCore.xcframework is missing; run without --skip-core." >&2; exit 1; }

# 2. The release app, unsigned.
flutter build ios --release --no-codesign
app=build/ios/iphoneos/Runner.app
test -x "$app/Runner" || { echo "Runner.app was not built." >&2; exit 1; }

# 3. Checks that matter for a sideloaded music player.
plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Info.plist"; }
[[ "$(plist CFBundleShortVersionString)" == "$version" ]] \
  || { echo "Bundle version $(plist CFBundleShortVersionString) != $version" >&2; exit 1; }
plist UIBackgroundModes | grep -qx '[[:space:]]*audio' \
  || { echo "The audio background mode is missing." >&2; exit 1; }
test -d "$app/Frameworks/Mpv.framework" || { echo "libmpv is not embedded." >&2; exit 1; }
[[ "$(lipo -archs "$app/Runner")" == arm64 ]] || { echo "Runner is not arm64-only." >&2; exit 1; }

# 4. Payload/Runner.app, zipped. -y keeps framework symlinks as links.
staging=build/ios/ipa
rm -rf "$staging"
mkdir -p "$staging/Payload" build/installer
cp -R "$app" "$staging/Payload/"
ipa="$root/build/installer/Stillwave-$version-ios.ipa"
rm -f "$ipa"
(cd "$staging" && zip -qry "$ipa" Payload)
rm -rf "$staging"
echo "Built $ipa ($(du -h "$ipa" | cut -f1))"
