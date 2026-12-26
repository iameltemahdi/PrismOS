#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="$PWD/.build/ValidationBuild"
mkdir -p .build
output=$(mktemp -d "/tmp/Prismos-UI.XXXXXX")
output=$(cd "$output" && pwd -P)
xcodebuild -project Prismos.xcodeproj -scheme Prismos -configuration Debug \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath "$build" -quiet build
fixture="$output/Fixture.app/Contents"
mkdir -p "$fixture/MacOS"
xcrun swiftc -module-cache-path .build/Modules Tests/LaunchFixture.swift -o "$fixture/MacOS/Fixture"
cat > "$fixture/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.elmahditebba.Prismos.Fixture</string>
<key>CFBundleName</key><string>Fixture</string>
<key>CFBundleExecutable</key><string>Fixture</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
codesign --force --sign - "$output/Fixture.app"
app="$output/Prismos-Validation.app"
ditto "$build/Build/Products/Debug/Prismos.app" "$app"
plutil -insert PrismValidationDirectory -string "$output" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string com.elmahditebba.Prismos.Validation.$(basename "$output") "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "$app"
if [[ "${1:-}" == "--prepare" ]]; then exit 0; fi
open -n -W "$app"
cat "$output/results.txt"
if grep -q '^FAIL' "$output/results.txt"; then exit 1; fi
