# Pixel Weather 1.1 · Languages and regional formats

Pixel Weather supports 30 languages, with English as the base language. Separate versions for Simplified and Traditional Chinese bring the total to 31 localizations.

## How we selected the languages

We sampled the top 50 free apps in the [App Store charts](https://rss.marketingtools.apple.com/) for the United States, Germany, Japan, India, Brazil, France, Saudi Arabia, Indonesia, Mexico, Türkiye, the United Kingdom, and South Korea. We retrieved each app's supported languages through [Apple Lookup](https://developer.apple.com/library/archive/documentation/AudioVideo/Conceptual/iTuneSearchAPI/LookupExamples.html), removed duplicate app IDs, and excluded apps without language data.

The table shows how many of the 358 remaining apps support each language. These counts measure language coverage in the sample. They do not measure how many iPhone owners use each language.

| Language | Apps | Language | Apps | Language | Apps |
|---|---:|---|---:|---|---:|
| English | 308 | Arabic | 106 | Romanian | 72 |
| Spanish | 146 | Indonesian | 103 | Malay | 72 |
| Portuguese | 139 | Thai | 97 | Danish | 71 |
| Japanese | 131 | Russian | 97 | Ukrainian | 70 |
| French | 129 | Polish | 91 | Norwegian Bokmål | 67 |
| German | 124 | Vietnamese | 91 | Hungarian | 66 |
| Korean | 123 | Dutch | 90 | Greek | 64 |
| Turkish | 121 | Hindi | 79 | Finnish | 63 |
| Chinese | 119 | Swedish | 74 | Croatian | 60 |
| Italian | 110 | Czech | 73 | Slovak | 53 |

## One Tokyo forecast in eight locales

| United States | United Kingdom | Russia | Czechia |
|---|---|---|---|
| ![US English](Locales/en_US.png) | ![British English](Locales/en_GB.png) | ![Russian](Locales/ru_RU.png) | ![Czech](Locales/cs_CZ.png) |
| 44 °F, mph, 12-hour | 6 °C, mph, 24-hour | 6 °C, m/s, 24-hour | 6 °C, km/h, 24-hour |

| Arabic | Hindi | Traditional Chinese | Thai |
|---|---|---|---|
| ![Arabic](Locales/ar_EG.png) | ![Hindi](Locales/hi_IN.png) | ![Traditional Chinese](Locales/zh_TW.png) | ![Thai](Locales/th_TH.png) |

The Arabic interface reads right to left. The timeline advances from left to right in every locale. When the sunrise, sunset, and wind labels exceed the available width, wind speed moves to a second line.

## Verification

- `Tests/check.sh` checks Swift localization keys against the catalogs, verifies translation coverage, and tests system formats, daylight saving transitions, and cached forecasts. With the local `design/` directory present, it also compares rendered frames with the prototype.
- `node Tests/localizations.mjs build/Xcode/Build/Products/Release-iphoneos/PixelWeather.app` compares the compiled translations with the source catalogs. All 67 interface strings and the location permission message matched in each of the 31 localizations. We repeated this check after unpacking the IPA.
- Simulator tests covered city search, playback, scrubbing, event selection, offline use, and language changes. City names depend on Apple and [Open-Meteo](https://open-meteo.com/en/docs/geocoding-api). A cached name may remain visible until the localized name loads.
- Third-party license notices remain in English. Native speakers have yet to review all translations.
