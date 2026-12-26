#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
xcrun swiftc -O -module-cache-path .build/Modules Scripts/Artwork.swift -o .build/artwork
.build/artwork "$@"
