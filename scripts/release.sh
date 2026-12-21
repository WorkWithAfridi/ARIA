#!/usr/bin/env bash
# Cut a Stillwave release: bump pubspec, regenerate CHANGELOG.md, commit and tag.
# Usage: scripts/release.sh 1.1.0        (or 1.2.0-beta.1 for a pre-release)
# Use for exact or pre-release versions; normal releases happen automatically on push to main.
# Then push:  git push origin main --follow-tags
set -euo pipefail

version="${1:-}"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]]; then
  echo "usage: scripts/release.sh <major.minor.patch[-pre]>" >&2
  exit 1
fi
tag="v$version"
cd "$(git rev-parse --show-toplevel)"

command -v git-cliff >/dev/null || { echo "git-cliff is required: brew install git-cliff (or pip install git-cliff)" >&2; exit 1; }
[[ "$(git branch --show-current)" == "main" ]] || { echo "Release from main." >&2; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Working tree is not clean." >&2; exit 1; }
git rev-parse -q --verify "refs/tags/$tag" >/dev/null && { echo "Tag $tag already exists." >&2; exit 1; }

# Build number always increases (Play requires it).
current=$(grep -m1 '^version:' pubspec.yaml)
build=$(sed -E 's/.*\+([0-9]+).*/\1/' <<<"$current")
next_build=$((build + 1))
sed -i.bak -E "s/^version: .*/version: $version+$next_build/" pubspec.yaml && rm pubspec.yaml.bak

git-cliff --config cliff.toml --tag "$tag" --output CHANGELOG.md

git add pubspec.yaml CHANGELOG.md
git commit -m "chore(release): $tag"
git tag -a "$tag" -m "Stillwave $tag"

echo
echo "Release $tag ($version+$next_build) is ready."
echo "Review CHANGELOG.md, then push:  git push origin main --follow-tags"
