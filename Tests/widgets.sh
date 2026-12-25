#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -module-cache-path build/cache -D CHECKS PixelWeather/Engine/*.swift \
  PixelWeather/PixelArt.swift PixelWeather/WeatherScene.swift PixelWeather/WeatherWidget.swift \
  PixelWeather/WidgetPreviews.swift Tests/WidgetDesigns.swift -o build/widget-designs
build/widget-designs
