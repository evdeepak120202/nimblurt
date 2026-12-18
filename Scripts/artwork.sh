#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/AppIcon.iconset"
mark="$(grep '<path' Brand/mark.svg)"
cat > "$stage/app.svg" <<EOF_ICON
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs>
    <linearGradient id="meadow" x2="0" y2="1">
      <stop stop-color="#44DCB2" /><stop offset="1" stop-color="#00837A" />
    </linearGradient>
  </defs>
  <rect x="100" y="112" width="824" height="824" rx="188" fill="#10283A" opacity="0.16" />
  <rect x="100" y="100" width="824" height="824" rx="188" fill="url(#meadow)" />
  <g fill="#102C3B" transform="translate(188,184) scale(20)">$mark</g>
</svg>
EOF_ICON
for side in 16 32 128 256 512; do
    for scale in 1 2; do
        suffix=""
        if [[ $scale == 2 ]]; then suffix="@2x"; fi
        rsvg-convert -w "$((side * scale))" "$stage/app.svg" -o "$stage/AppIcon.iconset/icon_${side}x$side$suffix.png"
    done
done
iconutil --convert icns "$stage/AppIcon.iconset" -o Resources/Nimblurt.icns
rsvg-convert -w 128 Brand/mark.svg -o Resources/Mark.png
rsvg-convert -w 2520 Brand/night-run.svg -o Resources/NightRun.png
rsvg-convert -w 3000 Brand/first-light.svg -o Resources/FirstLight.png
cat >Brand/favicon.svg <<EOF_ICON
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
  <style>path {fill:#01705D} @media(prefers-color-scheme:dark){path {fill:#82EFCF}}</style>
$mark
</svg>
EOF_ICON
