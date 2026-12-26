#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
git archive --format=zip --prefix=PrismOS/ -o dist/Prismos-source.zip HEAD
git archive --format=zip --prefix=PrismOS-Screenshots/ -o dist/PrismOS-Screenshots.zip HEAD:docs/screenshots
git show HEAD:Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-512@2x.png > dist/PrismOS-Icon.png
cd dist
unzip -tq Prismos-source.zip
unzip -tq PrismOS-Screenshots.zip
files=(Prismos.zip Prismos-source.zip PrismOS-Icon.png PrismOS-Screenshots.zip)
if [[ -f Prismos.dmg ]]; then files+=(Prismos.dmg); fi
shasum -a 256 "${files[@]}" > SHA256SUMS
shasum -a 256 -c SHA256SUMS
