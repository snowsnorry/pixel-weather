#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
node Tests/localizations.mjs
if [ -d design ]; then
  node design/tools/check-scene.mjs
  node design/tools/check-astronomy.mjs
  node Tests/reference.mjs
  set -- --compare-design "$@"
elif [ "${1:-}" = "--icon" ]; then
  echo "Regenerating the icon requires the local design/ directory." >&2
  exit 1
fi
swiftc -O -module-cache-path build/cache -D CHECKS PixelWeather/Engine/*.swift Tests/Checks.swift -o build/checks
build/checks "$@"
