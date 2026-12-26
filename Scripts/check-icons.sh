#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
xcrun swiftc -O -module-cache-path .build/Modules Sources/PrismCore/*.swift Sources/Prismos/AppIcons.swift \
  Tests/IconPipeline.swift -o .build/check-icons
.build/check-icons
