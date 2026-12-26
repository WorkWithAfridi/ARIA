#!/usr/bin/env bash
# Writes update.json (and update.json.sig when a key is given) next to the
# release packages. The app reads it from
# https://github.com/<repo>/releases/latest/download/update.json
# (docs/UPDATES.md). Run by .github/workflows/release.yml after the packages
# are copied into one folder.
#
# Usage: scripts/update_manifest.sh <assets-dir> <tag> <version> <build> <notes-file>
# Environment:
#   GITHUB_REPOSITORY    owner/name (default WorkWithAfridi/ARIA)
#   UPDATE_SIGNING_KEY   Ed25519 private key in PEM form; without it no .sig is written
#   UPDATE_ROLLOUT       percent of installs offered the release (default 100)
#   UPDATE_MIN_SUPPORTED versions below this get a blocking prompt (default none)
#   UPDATE_PROVIDERS     stream provider kill switch as JSON, e.g.
#                        '{"disabled":["newpipe"],"order":["innertubex","explode"]}'
#                        (docs/PROVIDERS.md; only signed manifests are obeyed)
set -euo pipefail

dir=$1; tag=$2; version=$3; build=$4; notes_file=${5:-}
repo=${GITHUB_REPOSITORY:-WorkWithAfridi/ARIA}
base="https://github.com/$repo/releases/download/$tag"

asset() { # <file> [versionCode]
  local file="$dir/$1"
  [[ -f "$file" ]] || { echo "::error::Missing release asset $1" >&2; exit 1; }
  jq -n --arg url "$base/$1" \
        --arg sha "$(sha256sum "$file" | cut -d' ' -f1)" \
        --argjson size "$(stat -c%s "$file")" \
        --arg code "${2:-}" \
        '{url: $url, sha256: $sha, size: $size} + (if $code == "" then {} else {versionCode: ($code | tonumber)} end)'
}

# The Install section only matters on the release page.
notes=""
if [[ -n "$notes_file" && -f "$notes_file" ]]; then
  notes=$(awk '/^### Install/{exit} {print}' "$notes_file" | head -c 4000)
fi

# Split APKs add 1000 * abi to the version code: armeabi-v7a 1, arm64-v8a 2,
# x86_64 4. The universal APK keeps the build number (see pickAndroidAsset),
# and so does the TV APK, which only ever updates to the tv asset
# (docs/TV.md T6).
jq -n \
  --arg version "$version" --argjson build "$build" --arg tag "$tag" \
  --arg published "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --arg notesUrl "https://github.com/$repo/releases/tag/$tag" \
  --arg notes "$notes" \
  --argjson rollout "${UPDATE_ROLLOUT:-100}" \
  --arg minSupported "${UPDATE_MIN_SUPPORTED:-}" \
  --argjson providers "${UPDATE_PROVIDERS:-null}" \
  --argjson universal "$(asset "aria-$tag-universal.apk" "$build")" \
  --argjson arm64 "$(asset "aria-$tag-arm64-v8a.apk" "$((2000 + build))")" \
  --argjson arm32 "$(asset "aria-$tag-armeabi-v7a.apk" "$((1000 + build))")" \
  --argjson x64 "$(asset "aria-$tag-x86_64.apk" "$((4000 + build))")" \
  --argjson tv "$(if [[ -f "$dir/aria-$tag-tv.apk" ]]; then
      asset "aria-$tag-tv.apk" "$build"; else echo null; fi)" \
  --argjson installer "$(asset "ARIA-$version-windows-x64-setup.exe")" \
  --argjson portable "$(asset "ARIA-$version-windows-x64.zip")" \
  --argjson mac "$(if [[ -f "$dir/ARIA-$version-macos-arm64.dmg" ]]; then
      jq -n --argjson dmg "$(asset "ARIA-$version-macos-arm64.dmg")" \
            --argjson zip "$(asset "ARIA-$version-macos-arm64.zip")" '{dmg: $dmg, zip: $zip}'
    else echo null; fi)" \
  '{
    schema: 1, version: $version, build: $build, tag: $tag, publishedAt: $published,
    notesUrl: $notesUrl, notes: $notes, rollout: $rollout,
    minSupported: (if $minSupported == "" then null else $minSupported end),
    android: {variants: ({universal: $universal, "arm64-v8a": $arm64, "armeabi-v7a": $arm32, "x86_64": $x64}
      + (if $tv == null then {} else {tv: $tv} end))},
    windows: {installer: $installer, portable: $portable}
  } + (if $mac == null then {} else {macos: $mac} end)
    + (if $providers == null then {} else {providers: $providers} end)' > "$dir/update.json"

if [[ -n "${UPDATE_SIGNING_KEY:-}" ]]; then
  key=$(mktemp)
  trap 'rm -f "$key"' EXIT
  printf '%s\n' "$UPDATE_SIGNING_KEY" > "$key"
  # Ed25519 signs the exact bytes of update.json.
  openssl pkeyutl -sign -rawin -inkey "$key" -in "$dir/update.json" | base64 -w0 > "$dir/update.json.sig"
  echo "Signed update.json"
else
  echo "::warning::UPDATE_SIGNING_KEY is not set; update.json is unsigned, so Windows installs fall back to the release page."
fi
