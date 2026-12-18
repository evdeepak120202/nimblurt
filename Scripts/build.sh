#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${CONFIGURATION:-release}"
options=(-c "$configuration" --force-resolved-versions)
if [[ ${RELEASE_BUILD:-0} == 1 ]]; then
    if [[ "$configuration" != release || "${SIGN_IDENTITY:--}" == - ]]; then
        echo "A release needs a signing identity and the release configuration." >&2
        exit 1
    fi
    options+=(--arch arm64 --arch x86_64)
fi
swift build "${options[@]}"
products="$(swift build "${options[@]}" --show-bin-path)"
app="dist/Nimblurt.app"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
bundle="$stage/Nimblurt.app"
mkdir -p "$bundle/Contents/"{MacOS,Resources} dist
cp "$products/Nimblurt" "$bundle/Contents/MacOS/"
# SwiftPM includes absolute object-file paths in release debug symbols.
# Remove those records from the distributable before signing the bundle.
if [[ "$configuration" == release ]]; then
    codesign --remove-signature "$bundle/Contents/MacOS/Nimblurt"
    xcrun strip -S "$bundle/Contents/MacOS/Nimblurt"
fi
cp Resources/Info.plist "$bundle/Contents/"
sparkle=".build/artifacts/sparkle/Sparkle"
framework="$sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
mkdir -p "$bundle/Contents/Frameworks"
ditto --norsrc "$framework" "$bundle/Contents/Frameworks/Sparkle.framework"
cp "$sparkle/LICENSE" "$bundle/Contents/Resources/Sparkle-LICENSE"
cp LICENSE "$bundle/Contents/Resources/"
if [[ ${RELEASE_BUILD:-0} == 1 ]]; then
    architectures=" $(lipo -archs "$bundle/Contents/MacOS/Nimblurt") "
    for arch in arm64 x86_64; do
        [[ "$architectures" == *" $arch "* ]] || { echo "Missing $arch slice." >&2; exit 1; }
    done
    plutil -insert NimblurtRelease -bool true "$bundle/Contents/Info.plist"
fi
cp Resources/*.{icns,png} "$bundle/Contents/Resources/"
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign "${SIGN_IDENTITY:--}" "$bundle"
codesign --verify --deep --strict "$bundle"
rm -rf "$app"
mv "$bundle" "$app"
printf 'Built %s/%s\n' "$PWD" "$app"
