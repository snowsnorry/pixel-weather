import Foundation

enum DisplayPreferences {
  // The chosen app language can differ from the region and measurement system.
  static var appLanguage: String { Bundle.main.preferredLocalizations.first ?? "en" }
  static var cityLanguage: String {
    let code = Locale(identifier: appLanguage).language.languageCode?.identifier ?? "en"
    return code == "nb" ? "no" : code
  }
  static var cityLocale: Locale { Locale(identifier: appLanguage) }

  static func temperature(_ celsius: Double, locale: Locale) -> Measurement<UnitTemperature> {
    let unit = UnitTemperature(forLocale: locale, usage: .weather)
    let converted = Measurement(value: celsius, unit: UnitTemperature.celsius).converted(to: unit)
    return Measurement(value: floor(converted.value + 0.5), unit: unit)
  }
  static func spoken(_ reading: Measurement<UnitTemperature>, locale: Locale) -> String {
    reading.formatted(
      .measurement(
        width: .wide, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))
      ).locale(locale))
  }
}
