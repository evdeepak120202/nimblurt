#!/bin/bash
# Advance the update feed only after the matching GitHub release is immutable.
set -euo pipefail
cd "$(dirname "$0")/.."
export TZ=UTC
repo=evdeepak120202/nimblurt
plist=Resources/Info.plist
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
beta=$(plutil -extract NimblurtBeta raw "$plist")
build=$(plutil -extract CFBundleVersion raw "$plist")
tag="v$version-beta.$beta"
[[ $# == 1 && "$1" == "$tag" ]] || { echo "Usage: $0 $tag" >&2; exit 1; }

swift Scripts/verify-update.swift dist/appcast.xml dist/Nimblurt-macOS.zip "$plist"
[[ $(git rev-parse HEAD) == "$(git rev-parse "$tag^{commit}")" ]]
[[ $(gh api "repos/$repo/releases/tags/$tag" --jq '.immutable and .prerelease and (.draft | not)') == true ]]
for file in dist/{Nimblurt-macOS.zip,appcast.xml,SHA256SUMS}; do
    gh release verify-asset "$tag" "$file" --repo "$repo"
done

# Commit only the signed bytes. No working tree, untracked files or secrets.
remote="https://github.com/$repo.git"
set --
ref=refs/heads/updates
if [[ -n $(git ls-remote --heads "$remote" "$ref") ]]; then
    git fetch --no-tags "$remote" "$ref"
    old=$(git rev-parse FETCH_HEAD)
    last=$(git show "$old:appcast.xml" | xmllint --nonet --xpath 'string(//*[local-name()="version"][1])' -)
    [[ $last =~ ^[0-9]+$ && $build -gt $last ]] || { echo "Build must increase." >&2; exit 1; }
    set -- -p "$old"
fi
blob=$(git hash-object -w dist/appcast.xml)
tree=$(printf '100644 blob %s\tappcast.xml\n' "$blob" | git mktree)
commit=$(git commit-tree "$tree" "$@" -m "Offer $tag to beta testers")
git push "$remote" "$commit:$ref"
