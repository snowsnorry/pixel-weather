import Foundation

private let tags = Set(
  "en es pt ja fr de ko tr zh-Hans zh-Hant it ar id th ru pl vi nl hi sv cs ro ms da uk nb hu el fi hr sk"
    .components(separatedBy: " "))
private let bundleNames = ["CFBundleDisplayName", "CFBundleName"]

private struct Catalog: Decodable {
  struct Unit: Decodable { let state, value: String }
  struct Translation: Decodable { let stringUnit: Unit }
  struct Entry: Decodable {
    let extractionState: String?
    let localizations: [String: Translation]
  }
  let sourceLanguage: String
  var strings: [String: Entry]
}

private func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data("Localization check failed: \(message)\n".utf8))
  exit(1)
}

private func checkKeys(_ keys: Set<String>, expected: Set<String>, in context: String) {
  guard keys != expected else { return }
  let missing = expected.subtracting(keys).sorted()
  let extra = keys.subtracting(expected).sorted()
  fail("\(context) missing \(missing), unexpected \(extra)")
}

private func sourceKeys() throws -> Set<String> {
  let root = URL(fileURLWithPath: "PixelWeather")
  guard
    let files = FileManager.default.enumerator(
      at: root, includingPropertiesForKeys: nil,
      errorHandler: { _, error in fail(error.localizedDescription) }
    )
  else { fail("Cannot read \(root.path)") }
  var keys = Set<String>()
  for case let file as URL in files where file.pathExtension == "swift" {
    let source = try String(contentsOf: file, encoding: .utf8)
    for match in source.matches(of: #/String\(\s*localized:\s*"([^"]+)"/#) {
      keys.insert(String(match.1))
    }
  }
  return keys
}

private func plist(_ file: URL) throws -> [String: Any] {
  let data = try Data(contentsOf: file)
  guard
    let values = try PropertyListSerialization.propertyList(from: data, format: nil)
      as? [String: Any]
  else { fail("Invalid property list at \(file.path)") }
  return values
}

private func checkLocalizations(app: URL?) throws {
  let info = try app.map { try plist($0.appendingPathComponent("Info.plist")) }
  var count = 0
  for name in ["Localizable", "InfoPlist", "Widget"] {
    let folder = name == "Widget" ? "Widget" : "PixelWeather"
    let file = URL(fileURLWithPath: "\(folder)/\(name).xcstrings")
    var catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file))
    guard catalog.sourceLanguage == "en" else { fail("\(name) source language must be en") }

    // Xcode may extract product names that are shared by all locales.
    if name == "InfoPlist" {
      for key in bundleNames {
        let value = info?[key] as? String
        if info != nil && (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          fail("Missing Info.plist \(key)")
        }
        guard let entry = catalog.strings.removeValue(forKey: key) else { continue }
        guard entry.extractionState == "extracted_with_value", entry.localizations.count == 1,
          let unit = entry.localizations["en"]?.stringUnit,
          ["new", "translated"].contains(unit.state),
          !unit.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          info == nil || value == unit.value
        else { fail("Invalid or mismatched \(name) \(key)") }
      }
    }

    let expected: Set<String>
    switch name {
    case "Localizable": expected = try sourceKeys()
    case "Widget":
      expected = [
        "Weather for your current location or a city you choose.",
        "Or choose a city in Edit Widget", "Last location",
      ]
    default: expected = ["NSLocationWhenInUseUsageDescription"]
    }
    checkKeys(Set(catalog.strings.keys), expected: expected, in: name)
    count += expected.count
    for (key, entry) in catalog.strings {
      checkKeys(Set(entry.localizations.keys), expected: tags, in: key)
      for (tag, translation) in entry.localizations {
        let unit = translation.stringUnit
        guard unit.state == "translated",
          !unit.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { fail("Missing translation for \(tag) \(key)") }
        if name != "InfoPlist" && tag == "en" && unit.value != key {
          fail("English mismatch for \(key)")
        }
      }
    }

    guard let app, let info else { continue }
    let bundle =
      name == "Widget" ? app.appendingPathComponent("PlugIns/PixelWeatherWidget.appex") : app
    for tag in tags {
      let path = "\(tag).lproj/\(name).strings"
      let compiled = try plist(bundle.appendingPathComponent(path))
      if name == "InfoPlist" {
        for key in bundleNames where compiled[key] != nil {
          guard compiled[key] as? String == info[key] as? String else { fail("\(path) \(key)") }
        }
      }
      for (key, entry) in catalog.strings {
        guard compiled[key] as? String == entry.localizations[tag]?.stringUnit.value
        else { fail("\(path) \(key)") }
      }
    }
  }
  print("Verified", count, "strings in", tags.count, "localizations", app?.path ?? "(catalogs)")
}

do {
  guard CommandLine.arguments.count <= 2 else {
    fail("Usage: swift Tests/Localizations.swift [app]")
  }
  try checkLocalizations(
    app: CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) })
} catch {
  fail(String(describing: error))
}
