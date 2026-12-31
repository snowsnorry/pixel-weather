# Pixel Weather for iOS

Pixel Weather turns the next 24 hours of weather into an animated pixel art landscape. Drag the timeline to see the light change, watch rain move across the lake, or jump straight to moonrise.

The app runs on iOS 17 or later. It uses Swift and SwiftUI, fetches forecasts directly from Open-Meteo, and saves the latest forecast on your iPhone for offline use.

| Midday in Tokyo | Sunset in San Francisco | Offline forecast at midnight |
|---|---|---|
| ![Tokyo's sunny forecast with sunlight reflecting on the lake](Report/compact.png) | ![San Francisco at sunset with the current location selected](Report/large.png) | ![Moonlight on the lake in Tokyo with midnight selected in the saved forecast](Report/offline.png) |

## Home Screen widgets

![Small widgets in daylight and at night, a medium widget with snow and a four-hour forecast, and a large sunset widget with six hours of weather, sunset, sunrise, and wind](Report/Widgets.png)

Open Pixel Weather once, then touch and hold the Home Screen, open the widget gallery, and search for **Pixel Weather**. Choose a size and tap **Add Widget**. Each new widget starts with **Current location**.

Touch and hold a widget and choose **Edit Widget → Location**. Pick a saved city or search for any city. Searching here leaves your saved list unchanged. Add several widgets, even of the same size, to compare different places. Removing a city from the app’s list won’t stop its widget from updating.

Tap the landscape to open that location in Pixel Weather. The app remembers your choice. Changing the city in the app leaves every widget’s location intact.

The small widget shows current conditions. The medium widget adds the next four hours, with more squares for warmer hours. The large widget shows six hours, upcoming solar events, and wind. The examples above use sample forecasts.

On iPhone with iOS 27 or later, **Extra Large Portrait** fills a Home Screen page with a taller landscape and the app’s large temperature digits. It keeps the same six hourly buttons, sunrise, sunset, and wind as the large widget.

![Extra Large Portrait showing Lisbon at sunset and a preview of rain at 22:00](Report/PortraitWidget.png)

Tap one of the four rows on the medium widget or one of the six hours on either larger widget to preview the landscape, temperature, and conditions without opening the app. Both larger widgets also show the selected time and update the wind. The selected hour is separate for each location and widget size. Tap another hour to compare, or tap the highlighted hour again to return to current conditions. The widget also returns to current conditions when the hour or forecast changes.

Each tap animates the landscape for two seconds. The light shifts toward the selected hour while smoke rises, reflections ripple, and rain or snow falls when forecast. The landscape freezes on the last frame, keeping the smoke, ripples, and precipitation in place. Reduce Motion skips the sequence. The iOS 27 simulator also uses a static update to avoid a SpringBoard animation freeze.

For **Current location**, open Pixel Weather to grant location access and allow iOS to extend it to widgets. The widget can request a location when iOS refreshes it, even with the app closed. If a fix is temporarily unavailable, **Last location** marks a saved forecast while it still covers the current hour. If access is off, enable it or choose a city in **Edit Widget**. A fixed city needs no location permission.

The widget can fetch a new forecast from Open-Meteo without opening the app. It requests a model refresh about every 30 minutes and can request an earlier refresh for a new airport report. It prepares the next six hourly updates in advance. iOS controls the actual refresh times. Offline, the widget uses the remaining hours of the saved forecast.

## Run the app

1. Open [PixelWeather.xcodeproj](PixelWeather.xcodeproj) in Xcode with the iOS 27 SDK or later. Select the **PixelWeather** scheme and an iPhone simulator or device.
2. For a physical device, select the same development team and enable automatic signing for **PixelWeather** and **PixelWeatherWidget**. Keep the same Keychain Sharing group first in [the entitlements](PixelWeather.entitlements) for both targets. If you change the app identifier, keep the extension identifier prefixed with it.
3. Press **Run**. Allow location access while using the app or search for a city. If you decline access, the app opens **Forecast location** automatically.

The first forecast requires an internet connection. All graphics and data files needed to build the app are in this repository.

## Explore the forecast

- **Choose a place.** Tap the city name or the update time. Choose a card or search at the bottom of **Forecast location**. The app remembers this choice. Select **Current location** to follow your position again.
- **Scrub through the day.** Drag across the timeline. The first bar shows current conditions. The next 23 bars represent full hours in the selected city's time zone. Bar height shows relative temperature, and a checkered pattern indicates precipitation.
- **Play the forecast.** Tap the play button to animate the timeline. Tap the wind and daylight summary to jump to a solar or lunar event.
- **Refresh or use the saved forecast.** Tap the circular arrow to request both the model and METAR immediately. Offline, the app shows the remaining hours of the saved forecast and its timestamp. If the forecast has expired, reconnect and tap **Retry**.

### Night sky

The main scene, city cards and widgets show the sky for each place and forecast time. The view faces south in the Northern Hemisphere and north in the Southern Hemisphere. Scrub through a clear night to watch constellations move. Stars range from pale blue to soft gold according to their estimated temperature. Faint stars fade in moonlight and twilight. The Milky Way follows the galactic plane, with a little extra contrast on calm summer nights.

[Stars.bin](PixelWeather/Stars.bin) holds 2,195 stars from the [Bright Star Catalogue](https://heasarc.gsfc.nasa.gov/W3Browse/star-catalog/bsc5p.html) through visual magnitude 5.25. The projection uses J2000 coordinates and local sidereal time. Venus, Mars and Jupiter use [JPL’s approximate orbital elements](https://ssd.jpl.nasa.gov/planets/approx_pos.html) for 1800–2050 and shine steadily. The Moon follows the landscape’s stylized arc, with its illuminated side oriented using the local Sun, Moon and zenith. All calculations run offline.

In the debug scene editor, choose **Milky Way** to preview a moonless night or **Morning Planets** to see Venus, Mars and Jupiter before sunrise.

### Life on the lake

When a new forecast or METAR report arrives, the scene eases into the updated weather over 1.5 seconds. The inhabitants keep moving on their own schedules. If a storm rolls in, the fisher reels in and heads home, adult mallards can take flight, and ducklings follow their parent to the bank.

Watch the left reeds for a grey heron stalking a fish. A family of mallards can drift past and wait for a straggler. Across the lake, a sparrow can draw the cat onto the jetty and the fisher may come out to greet it. Follow the fisher from the door to the jetty and out onto the water. In winter, look for a trail across the ice. The local hour, weather and season determine who can be there. Returning to the same forecast hour gives the inhabitants another chance to surprise you. Widgets and Reduce Motion show resting poses.

To rehearse a scene, search for **Debug**, open **Debug · Scene**, choose **Summer Day** in **Presets**, then open **Life**. Select **Boat trip** or **Sparrow & cat** and tap **Next** to pause at a key pose. Try **Cabin and jetty → Lantern and moth** or **Seasonal scenes → Ice fishing**, then scroll to **Set matching weather and time**. The [rehearsal guide](IMPLEMENTATION.md#reproducing-interactions) lists all twenty encounters and their key moments. **Step** advances one frame. **Replay** restores the same sequence and **New visit** varies the choices. See the [implementation notes](IMPLEMENTATION.md#debug-city) for the other controls.

### Compare cities

Tap **+** in **Forecast location** to search and add a card. You stay in the list and the main forecast stays the same. The search field at the bottom opens a forecast without adding a card. Swipe down to return without changing the selection.

The first card always shows **Current location**. If location access is off, tap it to enable access. Each saved city shows its local time, current weather, and high and low for the local calendar day when available. Visible skies animate unless Reduce Motion is on.

Touch and hold a saved city to reorder it below **Current location**. Swipe left to reveal **Delete**, or swipe all the way to remove it. Removing the active city keeps its forecast on the dashboard and widgets. After upgrading, the list starts with only **Current location** and your existing selection stays active.

Tap the wind and daylight summary to see the Moon phase and upcoming events grouped by local date. Each card shows the forecast landscape at the event time. Tap a card to jump to that moment on the timeline. The sheet also shows the time zone, the forecast update time, and a link to **Sources and licenses**.

## Language, units, and time

Pixel Weather supports 30 languages. iOS chooses the first supported language in your preferences and falls back to English. You can also set a language specifically for Pixel Weather in Settings.

Temperature, wind speed, and the 12- or 24-hour clock follow your system settings. Forecast times always use the selected city's time zone.

The [interface catalog](PixelWeather/Localizable.xcstrings) contains weather descriptions, controls, errors, and VoiceOver labels. The [InfoPlist catalog](PixelWeather/InfoPlist.xcstrings) explains the location permission request. See the [localization report](Report/Localization.md) for all supported languages and screenshots.

## Data and privacy

The app rounds device coordinates to the nearest 0.001° before requesting a forecast from [Open-Meteo](https://open-meteo.com/). Apple location services supply the name of your current city. City searches go to the [Open-Meteo geocoding service](https://open-meteo.com/en/docs/geocoding-api), which uses GeoNames data.

The app, visible city cards and widget request airport observations (METAR) from the [Aviation Weather Center](https://aviationweather.gov/data/api/) on a separate schedule. The request uses a regional bounding box centered on a quarter-degree grid. The device selects reports within 30 km. Only observations less than an hour old affect current conditions. Closer, newer observations carry more weight.

[METARSchedule.swift](PixelWeather/Engine/METARSchedule.swift) infers each station’s usual reporting interval from four hours of routine reports. It adds 30 seconds to the median delivery delay and rounds up to a whole minute. One regional request covers stations due within a minute of each other. A late publication gets one retry after two minutes.

While the app is active, the dashboard and visible city cards also check for special reports (SPECI) every five minutes in all weather. An earlier scheduled release resets the five-minute timer. If a release is expected within a minute after a check would be due, the app waits for that release and makes one request. The same rule applies to overdue checks when returning to the app. Views polling the same region can share a response for up to a minute unless a scheduled release has come due since the request started. SPECI can change current conditions without shifting the learned station schedule.

On launch, on returning to the foreground, and after connectivity returns, the app requests METAR immediately if it has no usable observation. Each request has an eight-second timeout. Empty responses and errors preserve usable cached observations until their original expiry. After an empty regional response or a request failure, the active app makes one extra attempt after five seconds. Continued failures back off to two minutes, then 15 minutes. The system log category `METAR` records request failures, empty results, cache use and whether the observations changed current conditions. These messages omit locations and report contents.

The widget follows the station schedule without the extra foreground checks. Its fallback interval is 15 minutes when the pattern is unclear or one hour when no nearby stations report, subject to the widget’s own forecast refresh. On network errors, it requests a retry after two minutes, then every 15 minutes.

[METAR.swift](PixelWeather/Engine/METAR.swift) adjusts current temperature, wind speed and direction, visibility and cloud cover independently. Missing fields leave the corresponding model values in place. The app considers upper cloud layers when airports report few clouds. Nearby stations must agree before the app switches between rain, snow, fog and dry conditions. Reported precipitation intensity controls the animation. Precipitation totals in millimeters remain model estimates.

The dashboard shows **Open-Meteo + METAR** whenever a usable nearby observation is available for current conditions, even when it agrees with the model. Tap either source to open its website. Future hours and current conditions without a usable observation show **Open-Meteo** alone. Dry skies use continuous cloud cover, with **Mostly cloudy** from 60% to below 98% and **Overcast** from 98%. Conditions can vary across a city.

The app stores the latest forecast, timestamp, and location in a protected file on the device. The app shares a compressed forecast and its ordered city list with the widget through separate device-only keychain items. These are available after the first unlock and do not sync to iCloud. WidgetKit stores the chosen city or the current location mode for each widget. The widget caches forecasts by location and can reuse a matching forecast from the app. The app stores the selected city and the ordered list of saved cities separately in user preferences. Each card has its own protected forecast cache. Opening the list can request the current position even when a saved city is selected. The app requests location in the foreground. Widgets set to **Current location** can also request it during system updates. While open, the app refreshes Open-Meteo about every 15 minutes, at the start of each hour, and when connectivity returns.

## Project structure

- [Engine](PixelWeather/Engine) contains the forecast model, astronomical calculations, and landscape renderer.
- [Alpenglow.swift](PixelWeather/Engine/Alpenglow.swift) uses local sunrise, sunset, and twilight to move warm light down the eastern slope at dawn and up the western slope at dusk. Clouds soften the glow, and the lake reflects it until the water freezes.
- [PixelWeatherWidget.swift](Widget/PixelWeatherWidget.swift) provides the WidgetKit timeline for the four [SwiftUI layouts](PixelWeather/WeatherWidget.swift). Open [WidgetPreviews.swift](PixelWeather/WidgetPreviews.swift) in Xcode to preview them.
- [Lightning.swift](PixelWeather/Engine/Lightning.swift) generates branching bolts, flashes inside clouds, and distant lightning behind the mountain. The landscape renderer lights the terrain before drawing reflections on the lake.
- [WeatherScene.swift](PixelWeather/WeatherScene.swift) draws smoke, stars, fog, and precipitation. [PixelArt.swift](PixelWeather/PixelArt.swift) defines palettes, symbols, and digits.
- [WeatherStore.swift](PixelWeather/WeatherStore.swift) manages location, network requests, and cached data. [PixelWeatherApp.swift](PixelWeather/PixelWeatherApp.swift) and [Panels.swift](PixelWeather/Panels.swift) handle the interface, gestures, and event selection.
- [Terrain.bin](PixelWeather/Terrain.bin) stores terrain, shoreline, snow, shading, and slope maps. [Artwork.json](PixelWeather/Artwork.json) holds palettes, cloud shapes, the boat, and lookup tables. The app renders each frame in Swift.
- [Credits and license notices](PixelWeather/Notices.txt) ship with the app.

## Tests

On a Mac with Xcode installed, run `Tests/check.sh` from the repository root. The Swift checks run offline and cover localization, time and unit formats, daylight saving transitions, forecast caching, widget location isolation and links, and the landscape renderer.

The [reference data](Tests/Reference) includes 2,500 astronomical events for 2026 and ten frames from the original prototype. The tests compare every pixel, using [updated boat and lake reflections](Tests/Reflections) for the seven scenes with open water. They write comparison images to `build/reference/` and leave the reference files unchanged.

- Run `Tests/check.sh --icon` to regenerate the app icon and the in-app emblem from the summer scene.
- Run `Tests/widgets.sh` to regenerate the widget comparison and render compact and wide examples in `build/`.
- Run `swift Tests/Localizations.swift path/to/PixelWeather.app` to compare a built app's translations with the source catalogs.

For the UI tests, select an iPhone simulator with an English or Russian system interface and press **⌘U** in Xcode. The tests reset location permission and the saved list in the simulator and use live city and weather requests. They cover adding, moving and deleting cards, keeping a selected city after deletion, playback, scrubbing, event selection, an offline restart, and switching from English to Arabic and Russian. The simulator-only test flags are excluded from device builds.
