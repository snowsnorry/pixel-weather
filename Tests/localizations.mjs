import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { join } from "node:path";

const tags = "en es pt ja fr de ko tr zh-Hans zh-Hant it ar id th ru pl vi nl hi sv cs ro ms da uk nb hu el fi hr sk".split(" ").sort();
const app = process.argv[2];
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
      const compiled = JSON.parse(execFileSync("plutil", ["-convert", "json", "-o", "-", path]));
      for (const key of expected) assert.equal(compiled[key], strings[key].localizations[tag].stringUnit.value, path + " " + key);
    }
  }
}
console.log("Verified", count, "strings in", tags.length, "localizations", app ?? "(catalogs)");
