import XCTest

final class PixelWeatherUITests: XCTestCase {
  func testForecast() throws {
    #if targetEnvironment(simulator)
      let app = XCUIApplication()
      continueAfterFailure = false
      let english = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
      app.launchArguments = english
      app.launchEnvironment["UITEST_RESET"] = "1"
      app.resetAuthorizationStatus(for: .location)
      app.launch()
      let spring = XCUIApplication(bundleIdentifier: "com.apple.springboard")
      let prompt = spring.alerts.firstMatch
      if prompt.waitForExistence(timeout: 6) {
        let deny = prompt.buttons.matching(
          NSPredicate(
            format:
              "label CONTAINS[c] 'Allow' AND (label BEGINSWITH 'Don') OR label CONTAINS[c] 'Не разрешать'"
          )
        ).firstMatch
        XCTAssertTrue(deny.exists)
        deny.tap()
      }
      let city = app.buttons["city"]
      let search = app.searchFields.firstMatch
      if !search.waitForExistence(timeout: 4) && city.waitForExistence(timeout: 5) { city.tap() }
      XCTAssertTrue(search.waitForExistence(timeout: 8))
      search.tap()
      search.typeText("Tokyo")
      let tokyo = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tokyo'")).firstMatch
      XCTAssertTrue(tokyo.waitForExistence(timeout: 16))
      tokyo.tap()
      XCTAssertTrue(city.waitForExistence(timeout: 20))
      let play = app.buttons["Play forecast"]
      XCTAssertTrue(play.waitForExistence(timeout: 6))
      play.tap()
      let pause = app.buttons["Pause"]
      XCTAssertTrue(pause.waitForExistence(timeout: 5))
      pause.tap()
      let scale = app.descendants(matching: .any)["scale"]
      XCTAssertTrue(scale.exists)
      let origin = scale.coordinate(withNormalizedOffset: CGVector(dx: 0.09, dy: 0.5))
      origin.press(
        forDuration: 0.1,
        thenDragTo: scale.coordinate(withNormalizedOffset: CGVector(dx: 0.66, dy: 0.5)))
      XCTAssertFalse((scale.value as? String ?? "").contains("Now"))
      app.buttons["events"].tap()
      let sunset = app.buttons.matching(
        NSPredicate(format: "label CONTAINS 'Sunset' OR label CONTAINS 'Sunrise'")
      ).firstMatch
      XCTAssertTrue(sunset.waitForExistence(timeout: 5))
      sunset.tap()
      XCTAssertTrue(play.waitForExistence(timeout: 5))
      app.terminate()
      app.launchEnvironment = [:]
      app.launchArguments = english + ["--test-offline"]
      app.launch()
      XCTAssertTrue(city.waitForExistence(timeout: 8))
      XCTAssertTrue(city.label.contains("Tokyo"))
      let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Saved'")).firstMatch
      XCTAssertTrue(saved.waitForExistence(timeout: 5))
      XCTAssertTrue(scale.isHittable)
      app.terminate()
      app.launchArguments = english
      app.launch()
      let live = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Updated'")).firstMatch
      XCTAssertTrue(live.waitForExistence(timeout: 18))
      XCTAssertTrue(
        app.buttons["events"].label.contains("AM") || app.buttons["events"].label.contains("PM"))
      for (language, locale, title) in [("ar", "ar_EG", "طوكيو"), ("ru", "ru_RU", "Токио")] {
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        let localized = app.buttons.matching(
          NSPredicate(format: "identifier == 'city' AND label CONTAINS %@", title)
        ).firstMatch
        XCTAssertTrue(localized.waitForExistence(timeout: 22), "Missing city in \(language)")
      }
      XCTAssertTrue(app.buttons["playback"].label.contains("прогноз"))
    #else
      throw XCTSkip("Location tests run only in Simulator")
    #endif
  }
}
