#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-run}"
build="$PWD/.build/Local"
app="$build/Build/Products/Debug/Prismos.app"
binary="$app/Contents/MacOS/Prismos"

# Stop only the local developer instance. Leave any installed release alone.
if [[ -x "$binary" ]]; then
  while read -r pid command; do
    if [[ "$command" == "$binary" ]]; then kill -TERM "$pid"; fi
  done < <(ps -ax -o pid=,comm=)
fi
xcodebuild -project Prismos.xcodeproj -scheme Prismos -configuration Debug \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath "$build" -quiet build
case "$mode" in
  --debug) exec lldb -- "$binary" ;;
  run|--logs|--telemetry|--verify) open -n "$app" ;;
  *) echo "Usage: $0 [--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
case "$mode" in
  --logs) /usr/bin/log stream --info --predicate 'process == "Prismos"' ;;
  --telemetry) /usr/bin/log stream --info --predicate 'subsystem == "com.elmahditebba.Prismos"' ;;
  --verify) sleep 1; ps -ax -o comm= | grep -Fx "$binary" ;;
esac
