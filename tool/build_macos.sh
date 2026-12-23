#!/usr/bin/env bash
# Builds a self-contained macOS release of Stillwave (docs/MACOS.md M12-M13),
# the macOS counterpart of tool/build_windows.ps1.
#
#   tool/build_macos.sh                 # release app with the sidecar bundled
#   tool/build_macos.sh --dmg --zip     # also build the DMG and a zip in build/installer
#   tool/build_macos.sh --skip-flutter  # only stage the sidecar into an existing build
#
# Bundle: Stillwave.app/Contents/Resources/core/{runtime,lib}, a jlink JRE and
# the sidecar jars, so users never need Java (locateCoreCommand looks there).
# The runtime is jlinked from the JDK running this script, so the package
# targets that machine's architecture (arm64 on Apple Silicon and on GitHub's
# macos runners); the asset name says which.
#
# Signing and notarization come only from the environment, never committed:
#   MACOS_SIGN_IDENTITY       "Developer ID Application: ..." (keychain);
#                             without it everything is ad-hoc signed ("-")
#   APPLE_ID, APPLE_TEAM_ID, APPLE_APP_PASSWORD
#                             notarytool credentials; without them no notarization
# Nothing here is committed: build products and the runtime stay under build/.
set -euo pipefail

dmg=false zip=false skip_flutter=false
for arg in "$@"; do
  case "$arg" in
    --dmg) dmg=true ;;
    --zip) zip=true ;;
    --skip-flutter) skip_flutter=true ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

version=$(sed -nE 's/^version:[[:space:]]*([0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?)(\+[0-9]+)?[[:space:]]*$/\1/p' pubspec.yaml | head -1)
[[ -n "$version" ]] || { echo "Invalid version in pubspec.yaml." >&2; exit 1; }
arch=$(uname -m)
[[ "$arch" == "x86_64" ]] && arch=x64
identity=${MACOS_SIGN_IDENTITY:--}

jdk_tool() {
  if [[ -n "${JAVA_HOME:-}" && -x "$JAVA_HOME/bin/$1" ]]; then echo "$JAVA_HOME/bin/$1"; return; fi
  command -v "$1" || { echo "$1 not found. Set JAVA_HOME to a JDK 17 or newer." >&2; exit 1; }
}

# 1. The core.
./android/gradlew -p native/desktop installDist --console=plain
install=native/desktop/build/install/stillwave-core

# 2. Stage jars and a trimmed runtime.
stage=build/macos_stage
rm -rf "$stage"
mkdir -p "$stage/core"
cp -R "$install/lib" "$stage/core/lib"
modules=$("$(jdk_tool jdeps)" --ignore-missing-deps --multi-release 17 --print-module-deps "$stage/core/lib/"*.jar 2>/dev/null || true)
modules=${modules:-java.base,java.logging,java.naming,java.net.http,java.xml}
modules="$modules,jdk.httpserver,jdk.crypto.ec,jdk.unsupported,java.sql"
"$(jdk_tool jlink)" --add-modules "$modules" --strip-debug --no-man-pages --no-header-files \
  --compress=zip-9 --output "$stage/core/runtime"

# 3. The app, with the core inside it.
app=build/macos/Build/Products/Release/Stillwave.app
if [[ "$skip_flutter" == false ]]; then
  flutter build macos --release
fi
[[ -d "$app" ]] || { echo "No release app at $app." >&2; exit 1; }
rm -rf "$app/Contents/Resources/core"
cp -R "$stage/core" "$app/Contents/Resources/core"

# 4. Sign inside-out: runtime binaries, frameworks, then the app. Hardened
# runtime and a timestamp only with a real identity; ad-hoc otherwise.
flags=(--force --sign "$identity")
[[ "$identity" != "-" ]] && flags+=(--options runtime --timestamp)
sign() { codesign "${flags[@]}" "$@"; }
sidecar_entitlements=macos/Runner/Sidecar.entitlements
app_entitlements=macos/Runner/Distribution.entitlements

while IFS= read -r -d '' file; do
  if file -b "$file" | grep -q 'Mach-O'; then
    case "$file" in
      */runtime/bin/*) sign --entitlements "$sidecar_entitlements" "$file" ;;
      *) sign "$file" ;;
    esac
  fi
done < <(find "$app/Contents/Resources/core/runtime" -type f -print0)
for framework in "$app"/Contents/Frameworks/*.framework; do
  sign "$framework"
done
sign --entitlements "$app_entitlements" "$app"
codesign --verify --deep --strict --verbose=2 "$app"
echo "Built $app ($(du -sh "$app" | cut -f1); core $(du -sh "$app/Contents/Resources/core" | cut -f1))"
[[ "$identity" == "-" ]] && echo "::warning::macOS build is ad-hoc signed (no MACOS_SIGN_IDENTITY); Gatekeeper needs right-click > Open."

# 5. Packages.
out=build/installer
mkdir -p "$out"
name="Stillwave-$version-macos-$arch"
notarize=false
[[ "$identity" != "-" && -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_PASSWORD:-}" ]] && notarize=true

if [[ "$dmg" == true ]]; then
  layout=$(mktemp -d)
  cp -R "$app" "$layout/"
  ln -s /Applications "$layout/Applications"
  rm -f "$out/$name.dmg"
  hdiutil create -volname "Stillwave" -srcfolder "$layout" -fs HFS+ -format UDZO -ov "$out/$name.dmg"
  rm -rf "$layout"
  [[ "$identity" != "-" ]] && codesign --force --sign "$identity" --timestamp "$out/$name.dmg"
  if [[ "$notarize" == true ]]; then
    # Notarizing the DMG also registers the app inside it, so both staple.
    xcrun notarytool submit "$out/$name.dmg" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
      --password "$APPLE_APP_PASSWORD" --wait
    xcrun stapler staple "$out/$name.dmg"
    xcrun stapler staple "$app"
    xcrun stapler validate "$out/$name.dmg"
  fi
  echo "DMG: $out/$name.dmg"
fi
if [[ "$zip" == true ]]; then
  rm -f "$out/$name.zip"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$out/$name.zip"
  echo "Zip: $out/$name.zip"
fi
if [[ "$notarize" == false && ( "$dmg" == true || "$zip" == true ) ]]; then
  echo "::warning::macOS packages are not notarized (needs MACOS_SIGN_IDENTITY and APPLE_* credentials)."
fi
