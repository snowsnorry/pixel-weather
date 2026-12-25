# Pixel Weather for iOS

Pixel Weather turns the next 24 hours of weather into an animated pixel art landscape. Drag the timeline to see the light change, watch rain move across the lake, or jump straight to moonrise.

The app runs on iOS 17 or later. It uses Swift and SwiftUI, fetches forecasts directly from Open-Meteo, and saves the latest forecast on your iPhone for offline use.

| Midday in Tokyo | Sunset in San Francisco | Offline forecast at midnight |
|---|---|---|
| ![Tokyo's sunny forecast with sunlight reflecting on the lake](Report/compact.png) | ![San Francisco at sunset with the current location selected](Report/large.png) | ![Moonlight on the lake in Tokyo with midnight selected in the saved forecast](Report/offline.png) |

## Run the app

1. Open [PixelWeather.xcodeproj](PixelWeather.xcodeproj) in Xcode. Select the **PixelWeather** scheme and an iPhone simulator or device.
2. For a physical device, select your development team under **Signing & Capabilities** and enable automatic signing. Set a unique bundle identifier if the current one is unavailable.
3. Press **Run**. Allow location access while using the app or search for a city. If you decline access, the app opens city search automatically.

The first forecast requires an internet connection. All graphics and data files needed to build the app are in this repository.

## Explore the forecast

- **Choose a place.** Tap the city name or the update time. Select **My location** to switch back to your current position.
- **Scrub through the day.** Drag across the timeline. The first bar shows current conditions. The next 23 bars represent full hours in the selected city's time zone. Bar height shows relative temperature, and a checkered pattern indicates precipitation.
- **Play the forecast.** Tap the play button to animate the timeline. Tap the wind and daylight summary to jump to a solar or lunar event.
- **Refresh or use the saved forecast.** Tap the circular arrow to refresh. Offline, the app shows the remaining hours of the saved forecast and its timestamp. If the forecast has expired, reconnect and tap **Retry**.

## Language, units, and time

Pixel Weather supports 30 languages. iOS chooses the first supported language in your preferences and falls back to English. You can also set a language specifically for Pixel Weather in Settings.

Temperature, wind speed, and the 12- or 24-hour clock follow your system settings. Forecast times always use the selected city's time zone.

The [interface catalog](PixelWeather/Localizable.xcstrings) contains weather descriptions, controls, errors, and VoiceOver labels. The [InfoPlist catalog](PixelWeather/InfoPlist.xcstrings) explains the location permission request. See the [localization report](Report/Localization.md) for all supported languages and screenshots.

## Data and privacy

The app rounds device coordinates to the nearest 0.001° before requesting a forecast from [Open-Meteo](https://open-meteo.com/). Apple location services supply the name of your current city. City searches go to the [Open-Meteo geocoding service](https://open-meteo.com/en/docs/geocoding-api), which uses GeoNames data.

The app stores the latest forecast, timestamp, and location in a protected file on the device. It saves a manually selected city in user preferences. The app uses location only in the foreground. While open, it refreshes about every 15 minutes, at the start of each hour, and when connectivity returns.

## Project structure

- [Engine](PixelWeather/Engine) contains the forecast model, astronomical calculations, and landscape renderer.
- [WeatherScene.swift](PixelWeather/WeatherScene.swift) draws smoke, stars, fog, lightning, and precipitation. [PixelArt.swift](PixelWeather/PixelArt.swift) defines palettes, symbols, and digits.
- [WeatherStore.swift](PixelWeather/WeatherStore.swift) manages location, network requests, and cached data. [PixelWeatherApp.swift](PixelWeather/PixelWeatherApp.swift) and [Panels.swift](PixelWeather/Panels.swift) handle the interface, gestures, and event selection.
- [Terrain.bin](PixelWeather/Terrain.bin) stores terrain, shoreline, snow, shading, and slope maps. [Artwork.json](PixelWeather/Artwork.json) holds palettes, cloud shapes, the boat, and lookup tables. The app renders each frame in Swift.
- [Credits and license notices](PixelWeather/Notices.txt) ship with the app.

## Tests

On a Mac with Xcode installed, run `Tests/check.sh` from the repository root. The Swift checks run offline and cover localization, time and unit formats, daylight saving transitions, forecast caching, and the landscape renderer.

The [reference data](Tests/Reference) includes 2,500 astronomical events for 2026 and ten frames from the original prototype. The tests compare every pixel, using [updated lake reflections](Tests/Reflections) for the water in four scenes. They write comparison images to `build/reference/` and leave the reference files unchanged.

- Run `Tests/check.sh --icon` to regenerate the app icon and the in-app emblem from the summer scene.
- Run `swift Tests/Localizations.swift path/to/PixelWeather.app` to compare a built app's translations with the source catalogs.

For the UI test, select an iPhone simulator with an English or Russian system interface and press **⌘U** in Xcode. The test resets location permission for Pixel Weather in the simulator, searches for Tokyo, and loads a live forecast. It checks playback, scrubbing, event selection, an offline restart, and switches from English to Arabic and Russian. The simulator-only test flags are excluded from device builds.
