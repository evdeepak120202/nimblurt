# Beta releases

The `main` branch is source code. An immutable GitHub prerelease holds the application and its signed feed. The `updates` branch contains only the signed `appcast.xml`. Moving that branch advertises a new beta to installed copies. No GitHub credential ships with the app.

## Verify a download

Use a trusted checkout of the corresponding tag, the GitHub CLI and Xcode command line tools. For example, to check the first beta, start at the root of its source tree.

```sh
tag=v0.3.0-beta.1
repo=evdeepak120202/nimblurt
gh release download "$tag" --repo "$repo" --dir dist
gh release verify "$tag" --repo "$repo"
gh release verify-asset "$tag" dist/Nimblurt-macOS.zip --repo "$repo"
(cd dist && shasum -a 256 -c SHA256SUMS)
swift Scripts/verify-update.swift dist/appcast.xml dist/Nimblurt-macOS.zip Resources/Info.plist
```

The Swift verifier uses the public Ed25519 key in the trusted source tree. It checks the signed bytes before parsing, then checks the bundle identifier, build number, channel, minimum OS, exact download location and archive signature. A checksum on its own only detects accidental changes when its source is trusted.

GitHub attestations, project code signing and update signatures serve different purposes. This early beta lacks Apple Developer ID signing and notarization. If macOS blocks a download, use the [source build](../README.md#get-started). Keep Gatekeeper enabled.

## Prepare a beta

Only maintainers with the project signing keys can do this. Use a clean checkout of the reviewed commit on a Mac. Keep the code signing identity and Sparkle private key in Keychain and outside CI. Keep an encrypted offline backup of the update key. Forks must configure their own bundle ID, repository URLs, Keychain account, signing identity and public key before distributing builds.

1. Increment `CFBundleVersion` on every release, including rebuilds. Set the numeric `CFBundleShortVersionString` and positive integer `NimblurtBeta`. Add the corresponding release notes under `Docs/releases`. The first line is the plain-text summary shown in the app. Confirm the new build is higher than the live feed.
2. Check your Git author and email, including the tagger. Use a GitHub no-reply email. Run CI and the manual checks in [development](development.md) before publishing.
3. Select the same project signing identity as the previous release using `SIGN_IDENTITY`. The Sparkle tools look up their separate key under account `app.nimblurt.mac.updates`.

```sh
make check
RELEASE_BUILD=1 SIGN_IDENTITY="Nimblurt Beta Signing" make build
./Scripts/package-beta.sh
codesign -d -r- dist/Nimblurt.app
```

Compare the designated requirement with the previous release. Changing it can invalidate macOS privacy decisions. Check both architectures, run the extracted bundle on a test Mac and inspect the final assets for private data. The archive and XML must stay byte-identical after signing.

## Publish a reviewed build

Use an immutable prerelease. Set the tag from the reviewed version and verify the remote commit matches the built revision. GitHub locks the tag and assets at publication. Review the draft before publishing it.

```sh
export TZ=UTC
tag=v0.3.0-beta.3
git tag -a "$tag" -m "Nimblurt $tag"
git push origin "refs/tags/$tag"
gh release create "$tag" dist/Nimblurt-macOS.zip dist/appcast.xml dist/SHA256SUMS \
  --draft --verify-tag --prerelease --latest=false --title "Nimblurt $tag" \
  --notes-file "Docs/releases/$tag.md"
gh release edit "$tag" --draft=false --prerelease --latest=false
./Scripts/publish-feed.sh "$tag"
```

The feed script checks GitHub attestations and the local signatures. It rejects a non-increasing build and uses a normal fast-forward push. If GitHub is still preparing the attestation, retry the feed step after it becomes available. Compare the live XML with the release attachment and perform a manual update check in the app. GitHub may cache the previous feed for a few minutes.

The current publisher is for the beta-only period. Before shipping a stable build, preserve a stable item without a channel in the feed alongside any newer beta. Remove `NimblurtBeta` from stable app metadata. Ship fixes with a higher build number. Never overwrite an existing release or downgrade an installation.

## Security boundaries

The signed feed and signature-before-extraction policy require the matching private update key. Keep package installs, JavaScript, system profiling and automatic installation disabled. If a key is lost or exposed, suspend publishing and notify users through a verified channel. Plan a new trusted distribution instead of disabling verification. See [Sparkle’s publishing guide](https://sparkle-project.org/documentation/publishing/) and [Apple’s notarization documentation](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
