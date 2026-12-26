#!/bin/bash
set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
dist="$project_root/dist"
build="$project_root/.build/Release"
mkdir -p "$dist"

arguments=(
  -project Prismos.xcodeproj -scheme Prismos -configuration Release
  -destination 'platform=macOS,arch=arm64' -derivedDataPath "$build"
  ARCHS=arm64 DEBUG_INFORMATION_FORMAT=dwarf
)
if [[ -n "${PRISM_RELEASE_REPOSITORY:-}" ]]; then
  arguments+=("PRISM_RELEASE_REPOSITORY=$PRISM_RELEASE_REPOSITORY")
fi
if [[ -n "${PRISM_SWIFT_FLAGS:-}" ]]; then
  arguments+=("OTHER_SWIFT_FLAGS=$PRISM_SWIFT_FLAGS")
fi
xcodebuild "${arguments[@]}" -quiet build

stage="$(mktemp -d "$dist/.staging.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Prismos.app"
ditto "$build/Build/Products/Release/Prismos.app" "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$stage/Prismos.zip"
unzip -tq "$stage/Prismos.zip"
architecture="$(lipo -archs "$app/Contents/MacOS/Prismos")"
if [[ "$architecture" != arm64 ]]; then
  printf 'Expected an arm64 executable, found %s\n' "$architecture" >&2
  exit 1
fi

if [[ "${PRISM_SKIP_DMG:-0}" != 1 ]]; then
  mkdir "$stage/image"
  ditto "$app" "$stage/image/Prismos.app"
  ln -s /Applications "$stage/image/Applications"
  if ! (hdiutil create -volname Prismos -srcfolder "$stage/image" -format UDZO "$stage/Prismos.dmg" &&
        hdiutil verify "$stage/Prismos.dmg"); then
    rm -f "$stage/Prismos.dmg"
    # DiscRecording creates an HFS+ image without attaching it to the system.
    if ! (hdiutil makehybrid -hfs -hfs-volume-name Prismos \
            -o "$stage/Prismos.dmg" "$stage/image" &&
          python3 Scripts/verify-hfs-image.py "$stage/Prismos.dmg" "$app"); then
      rm -f "$stage/Prismos.dmg"
      printf '%s\n' 'DMG creation or verification was unavailable on this host.' >&2
    fi
  fi
fi

previous="$stage/previous.app"
if [[ -d "$dist/Prismos.app" ]]; then mv "$dist/Prismos.app" "$previous"; fi
mv "$app" "$dist/Prismos.app"
mv "$stage/Prismos.zip" "$dist/"
if [[ -f "$stage/Prismos.dmg" ]]; then mv "$stage/Prismos.dmg" "$dist/"; else rm -f "$dist/Prismos.dmg"; fi
printf 'Release files are in %s\n' "$dist"

(
  cd "$dist"
  files=(Prismos.zip)
  if [[ -f Prismos.dmg ]]; then files+=(Prismos.dmg); fi
  shasum -a 256 "${files[@]}" > SHA256SUMS
  shasum -a 256 -c SHA256SUMS
)
