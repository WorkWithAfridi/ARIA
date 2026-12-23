#!/usr/bin/env bash
# Builds the unsigned iOS IPA on this Mac and adds it to an existing GitHub
# release (docs/RELEASE.md#ios). The Release workflow publishes Android,
# Windows and macOS; the IPA follows from here.
#
#   tool/release_ios.sh               # the release for pubspec.yaml's version
#   tool/release_ios.sh --skip-core   # reuse ios/StillwaveIOS/Frameworks
#
# Run it on a clean checkout of the release tag (git pull after the
# "chore(release)" commit). Needs gh with write access to the repository.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

version=$(sed -nE 's/^version:[[:space:]]*([0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?)(\+[0-9]+)?[[:space:]]*$/\1/p' pubspec.yaml | head -1)
tag="v$version"
ipa="build/installer/Stillwave-$version-ios.ipa"

git fetch --quiet --tags origin
[[ -z "$(git status --porcelain --untracked-files=no)" ]] \
  || { echo "The working tree has changes; release builds come from the tag." >&2; exit 1; }
[[ "$(git rev-parse HEAD)" == "$(git rev-parse "$tag^{commit}" 2>/dev/null)" ]] \
  || { echo "HEAD is not $tag. Check out the release commit first." >&2; exit 1; }
gh release view "$tag" >/dev/null \
  || { echo "Release $tag does not exist yet; wait for the Release workflow." >&2; exit 1; }

tool/build_ios.sh "$@"

# The IPA, then SHA256SUMS.txt with its line added or replaced.
gh release upload "$tag" "$ipa" --clobber
sums=$(mktemp -d)
trap 'rm -rf "$sums"' EXIT
gh release download "$tag" --pattern SHA256SUMS.txt --dir "$sums"
name=$(basename "$ipa")
grep -v "  $name\$" "$sums/SHA256SUMS.txt" > "$sums/next" || true
(cd "$(dirname "$ipa")" && shasum -a 256 "$name") >> "$sums/next"
mv "$sums/next" "$sums/SHA256SUMS.txt"
gh release upload "$tag" "$sums/SHA256SUMS.txt" --clobber
echo "Added $name to $tag."
