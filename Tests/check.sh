#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/reference
swift -module-cache-path build/cache Tests/Localizations.swift
swiftc -O -module-cache-path build/cache -D CHECKS PixelWeather/Engine/*.swift \
  PixelWeather/DebugScene.swift Tests/Checks.swift Tests/LakeChecks.swift Tests/PrototypeChecks.swift -o build/checks
build/checks "$@"
