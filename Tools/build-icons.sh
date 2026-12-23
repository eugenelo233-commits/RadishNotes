#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
swift Icon.swift "$scratch/icon.png" "$scratch/menu.png"
mkdir "$scratch/Radish.iconset"
for s in 16 32 128 256 512; do
    sips -z "$s" "$s" "$scratch/icon.png" --out "$scratch/Radish.iconset/icon_${s}x${s}.png" >/dev/null
    sips -z "$((s*2))" "$((s*2))" "$scratch/icon.png" --out "$scratch/Radish.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$scratch/Radish.iconset" -o Radish.icns
sips -z 72 72 "$scratch/menu.png" --out ../Resources/MenuRadish.png >/dev/null
