#!/bin/bash
# Package an already built, signed beta. This command never pushes or publishes.
set -euo pipefail
cd "$(dirname "$0")/.."
export LC_ALL=C TZ=UTC
bundle=dist/Nimblurt.app
info="$bundle/Contents/Info.plist"
tools=.build/artifacts/sparkle/Sparkle/bin
account=app.nimblurt.mac.updates
repository=https://github.com/evdeepak120202/nimblurt
value() { plutil -extract "$1" raw "$info"; }

codesign --verify --strict --deep "$bundle"
[[ $(value NimblurtRelease) == true ]] || { echo "Build with RELEASE_BUILD=1 first." >&2; exit 1; }
version=$(value CFBundleShortVersionString)
build=$(value CFBundleVersion)
beta=$(value NimblurtBeta)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && $build =~ ^[1-9][0-9]*$ && $beta =~ ^[1-9][0-9]*$ ]] || exit 1
tag="v$version-beta.$beta"
title="Nimblurt $version Beta $beta"
# The first line is plain text. Escape it before embedding it in release-note HTML.
summary=$(head -n 1 "Docs/releases/$tag.md" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')
[[ -n "$summary" ]] || { echo "Missing release summary." >&2; exit 1; }
archive=Nimblurt-macOS.zip
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT

ditto -c -k --keepParent --norsrc "$bundle" "$staging/$archive"
ditto -x -k "$staging/$archive" "$staging/check"
codesign --verify --deep --strict "$staging/check/Nimblurt.app"
cmp "$bundle/Contents/MacOS/Nimblurt" "$staging/check/Nimblurt.app/Contents/MacOS/Nimblurt"

signature=$("$tools/sign_update" --account "$account" -p "$staging/$archive")
length=$(stat -f %z "$staging/$archive")
cat > "$staging/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Nimblurt</title>
    <sparkle:bundleIdentifier>$(value CFBundleIdentifier)</sparkle:bundleIdentifier>
    <item>
      <title>$title</title>
      <link>$repository/releases/tag/$tag</link>
      <description><![CDATA[<p>$summary</p><p>Early beta. Save important transcripts before updating.</p><p><a href="$repository/releases/tag/$tag">Read the release notes on GitHub</a></p>]]></description>
      <pubDate>$(date -u '+%a, %d %b %Y %T +0000')</pubDate>
      <sparkle:channel>beta</sparkle:channel>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version Beta $beta</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(value LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
      <enclosure url="$repository/releases/download/$tag/$archive" length="$length" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
"$tools/sign_update" --account "$account" "$staging/appcast.xml"
swift Scripts/verify-update.swift "$staging/appcast.xml" "$staging/$archive" Resources/Info.plist
(cd "$staging" && shasum -a 256 "$archive" appcast.xml > SHA256SUMS)
mv "$staging/"{Nimblurt-macOS.zip,appcast.xml,SHA256SUMS} dist/
echo "Prepared $tag in dist/"
