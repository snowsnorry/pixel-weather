import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { join } from "node:path";

const tags = "en es pt ja fr de ko tr zh-Hans zh-Hant it ar id th ru pl vi nl hi sv cs ro ms da uk nb hu el fi hr sk".split(" ").sort();
const app = process.argv[2];
const bundleNames = ["CFBundleDisplayName", "CFBundleName"];
function readPlist(path) {
  return JSON.parse(execFileSync("plutil", ["-convert", "json", "-o", "-", path]));
}
const info = app && readPlist(join(app, "Info.plist"));
const keys = new Set();
function collect(path) {
  for (const entry of readdirSync(path, { withFileTypes: true })) {
    const file = join(path, entry.name);
    if (entry.isDirectory()) collect(file);
    else if (file.endsWith(".swift")) {
      const swift = readFileSync(file, "utf8");
      for (const match of swift.matchAll(/String\(\s*localized:\s*"([^"]+)"/g)) keys.add(match[1]);
    }
  }
}
collect("PixelWeather");
let count = 0;
for (const name of ["Localizable", "InfoPlist"]) {
  const { strings, sourceLanguage } = JSON.parse(readFileSync("PixelWeather/" + name + ".xcstrings", "utf8"));
  assert.equal(sourceLanguage, "en");
  // Xcode may extract the product names from build settings. They ship in
  // Info.plist and have one source value shared by all locales.
  if (name === "InfoPlist") {
    for (const key of bundleNames) {
      if (info) assert.ok(info[key]?.trim(), "Info.plist " + key);
      if (!Object.hasOwn(strings, key)) continue;
      const entry = strings[key];
      assert.equal(entry.extractionState, "extracted_with_value", key);
      assert.deepEqual(Object.keys(entry.localizations), [sourceLanguage], key);
      const unit = entry.localizations[sourceLanguage].stringUnit;
      assert.ok(["new", "translated"].includes(unit.state), key);
      assert.ok(unit.value.trim(), key);
      if (info) assert.equal(info[key], unit.value, "Info.plist " + key);
      delete strings[key];
    }
  }
  const expected = name === "Localizable" ? [...keys] : ["NSLocationWhenInUseUsageDescription"];
  assert.deepEqual(Object.keys(strings).sort(), expected.sort(), name);
  count += expected.length;
  for (const [key, entry] of Object.entries(strings)) {
    assert.deepEqual(Object.keys(entry.localizations).sort(), tags, key);
    for (const [tag, { stringUnit }] of Object.entries(entry.localizations)) {
      assert.equal(stringUnit.state, "translated", tag + " " + key);
      assert.ok(stringUnit.value.trim(), tag + " " + key);
      if (tag === "en" && name === "Localizable") assert.equal(stringUnit.value, key);
    }
  }
  if (app) {
    for (const tag of tags) {
      const path = join(app, tag + ".lproj", name + ".strings");
      const compiled = readPlist(path);
      if (name === "InfoPlist") {
        for (const key of bundleNames) {
          if (Object.hasOwn(compiled, key)) assert.equal(compiled[key], info[key], path + " " + key);
        }
      }
      for (const key of expected) assert.equal(compiled[key], strings[key].localizations[tag].stringUnit.value, path + " " + key);
    }
  }
}
console.log("Verified", count, "strings in", tags.length, "localizations", app ?? "(catalogs)");
