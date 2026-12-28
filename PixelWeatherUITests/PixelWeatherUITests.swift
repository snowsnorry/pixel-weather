import XCTest

final class PixelWeatherUITests: XCTestCase {
  private let english = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

  private func translation(_ key: String, in language: String) throws -> String {
    let fixtures = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "LocalizationFixtures", withExtension: "json"))
    let translations = try JSONDecoder().decode(
      [String: [String: String]].self, from: Data(contentsOf: fixtures))
    return try XCTUnwrap(translations[language]?[key], "Missing \(language) translation for \(key)")
  }

  private func launchWithLocationDenied(offline: Bool = false) throws -> XCUIApplication {
    let app = XCUIApplication()
    continueAfterFailure = false
    app.launchArguments = english + (offline ? ["--test-offline"] : [])
    app.launchEnvironment["UITEST_RESET"] = "1"
    app.resetAuthorizationStatus(for: .location)
    app.launch()
    let spring = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let prompt = spring.alerts.firstMatch
    if prompt.waitForExistence(timeout: 6) {
      let deny = prompt.buttons.matching(
        NSPredicate(
          format: "(label CONTAINS[c] 'Allow' AND label BEGINSWITH 'Don') OR label CONTAINS[c] %@",
          try translation("Don't Allow", in: "ru")
        )
      ).firstMatch
      XCTAssertTrue(deny.exists)
      deny.tap()
    }
    let city = app.buttons["city"]
    let search = app.textFields["citySearch"]
    if !search.waitForExistence(timeout: 4) && city.waitForExistence(timeout: 5) { city.tap() }
    XCTAssertTrue(search.waitForExistence(timeout: 8))
    return app
  }

  func testLakeLife() throws {
    #if targetEnvironment(simulator)
      let app = try launchWithLocationDenied(offline: true)
      let search = app.textFields["citySearch"]
      search.tap()
      search.typeText("Debug")
      let result = app.buttons["result.debug"]
      XCTAssertTrue(result.waitForExistence(timeout: 5))
      result.tap()
      let open = app.buttons["scene.open"]
      XCTAssertTrue(open.waitForExistence(timeout: 5))
      open.tap()
      let presets = app.buttons["scene.presets"]
      XCTAssertTrue(presets.waitForExistence(timeout: 4))
      presets.tap()
      app.buttons["Summer Day"].tap()
      XCTAssertTrue(app.buttons["scene.clear"].isSelected)
      app.buttons["Life"].tap()
      let menu = app.buttons["life.action"]
      let next = app.buttons["life.next"]
      XCTAssertTrue(menu.waitForExistence(timeout: 3))
      for (action, stops) in [("Sparrow & cat", 5), ("Fisher at the door", 3), ("Fish & heron", 4), ("Boat trip", 5)]
      {
        menu.tap()
        app.buttons[action].tap()
        XCTAssertTrue(menu.label.contains(action))
        app.buttons["life.step"].tap()
        app.buttons["life.replay"].tap()
        for _ in 0..<stops { next.tap() }
        XCTAssertTrue(app.buttons["city"].label.contains("Sunny"))
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = action
        image.lifetime = .keepAlways
        add(image)
      }
      menu.tap()
      app.buttons["Seasonal scenes"].tap()
      app.buttons["Ice fishing"].tap()
      XCTAssertTrue(menu.label.contains("Ice fishing"))
      let match = app.buttons["life.match"]
      if !match.isHittable { app.switches["Guides"].swipeUp() }
      match.tap()
      app.buttons["Time & lake"].tap()
      XCTAssertTrue(app.buttons["Ice"].isSelected)
      app.buttons["Life"].tap()
      XCTAssertTrue(menu.label.contains("Ice fishing"))
      for _ in 0..<4 { next.tap() }
      let winter = XCTAttachment(screenshot: app.screenshot())
      winter.name = "Ice fishing"
      winter.lifetime = .keepAlways
      add(winter)
      for (group, action, stops) in [
        ("Cabin and jetty", "Jetty fishing", 14),
        ("Seasonal scenes", "Fill the feeder", 6),
        ("Sky and roof", "After the flash", 4),
        ("Cabin and jetty", "Lantern and moth", 4),
        ("Cabin and jetty", "Chasing fireflies", 5),
        ("Cabin and jetty", "First chores", 4),
        ("Cabin and jetty", "After rain", 5),
        ("Cabin and jetty", "Draw the curtains", 3),
        ("Cabin and jetty", "Tend the hearth", 3),
        ("Rare visitors", "Fox at the bank", 8),
      ] {
        if !menu.isHittable { next.swipeDown() }
        menu.tap()
        app.buttons[group].tap()
        app.buttons[action].tap()
        XCTAssertTrue(menu.label.contains(action))
        if !match.isHittable { app.switches["Guides"].swipeUp() }
        match.tap()
        if !next.isHittable { match.swipeDown() }
        for _ in 0..<stops { next.tap() }
        let snapshot = XCTAttachment(screenshot: app.screenshot())
        snapshot.name = action
        snapshot.lifetime = .keepAlways
        add(snapshot)
      }
      if !menu.isHittable { next.swipeDown() }
      app.buttons["life.visit"].tap()
      app.buttons["scene.reset"].tap()
      XCTAssertTrue(menu.label.contains("Automatic"))
      app.buttons["scene.close"].tap()
      XCTAssertTrue(open.waitForExistence(timeout: 3))
      let scale = app.descendants(matching: .any)["scale"]
      let start = scale.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      let end = scale.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
      let initial = open.label
      start.press(forDuration: 0.15, thenDragTo: end)
      XCTAssertNotEqual(initial, open.label)
      end.press(forDuration: 0.15, thenDragTo: start)
    #endif
  }

  func testDebugScene() throws {
    #if targetEnvironment(simulator)
      let app = try launchWithLocationDenied(offline: true)
      func capture(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
      }
      let result = app.buttons["result.debug"]
      let open = app.buttons["scene.open"]
      let city = app.buttons["city"]
      let search = app.textFields["citySearch"]
      search.tap()
      search.typeText("dEbUg")
      XCTAssertTrue(result.waitForExistence(timeout: 4))
      result.tap()
      XCTAssertTrue(open.waitForExistence(timeout: 5))
      XCTAssertFalse(app.buttons["source"].exists)
      let horizon = app.descendants(matching: .any)["scale"].frame.minY
      capture("Closed scene")
      open.tap()
      let snow = app.buttons["scene.snow"]
      XCTAssertTrue(snow.waitForExistence(timeout: 4))
      XCTAssertEqual(app.buttons["scene.close"].frame.minY, horizon, accuracy: 1)
      app.buttons["scene.presets"].tap()
      app.buttons["Sunbreaks & Gusts"].tap()
      XCTAssertTrue(app.sliders["scene.Cloud cover"].waitForExistence(timeout: 4))
      XCTAssertTrue(city.label.contains("Partly cloudy"))
      capture("Sunbreaks and gusts")
      snow.tap()
      XCTAssertTrue(app.sliders["scene.Intensity"].exists)
      app.sliders["scene.Temperature"].adjust(toNormalizedSliderPosition: 0.25)
      capture("Snow controls")
      app.buttons["Wind"].tap()
      app.sliders["scene.Speed"].adjust(toNormalizedSliderPosition: 0.65)
      app.buttons["Time & lake"].tap()
      app.buttons["Water"].tap()
      app.sliders["scene.Time"].adjust(toNormalizedSliderPosition: 0.75)
      capture("Time controls")
      app.buttons["scene.presets"].tap()
      app.buttons["Snowstorm"].tap()
      app.buttons["scene.close"].tap()
      XCTAssertTrue(open.waitForExistence(timeout: 4))
      XCTAssertTrue(city.label.contains("Heavy snow"))
      let selectedTime = open.label
      city.tap()
      app.buttons["addCity"].tap()
      let field = app.searchFields.firstMatch
      XCTAssertTrue(field.waitForExistence(timeout: 5))
      field.tap()
      field.typeText("debug")
      XCTAssertTrue(result.waitForExistence(timeout: 4))
      result.tap()
      let card = app.buttons["card.debug"]
      XCTAssertTrue(card.waitForExistence(timeout: 5))
      XCTAssertTrue(card.label.contains("Heavy snow"))
      card.tap()
      XCTAssertTrue(open.waitForExistence(timeout: 5))
      app.terminate()
      app.launchEnvironment = [:]
      app.launch()
      XCTAssertTrue(open.waitForExistence(timeout: 5))
      XCTAssertEqual(open.label, selectedTime)
      XCTAssertTrue(city.label.contains("Heavy snow"))
      open.tap()
      XCTAssertTrue(snow.waitForExistence(timeout: 4))
      XCTAssertTrue(snow.isSelected)
      app.buttons["scene.reset"].tap()
      XCTAssertTrue(app.buttons["scene.clear"].isSelected)
      app.buttons["scene.close"].tap()
      XCTAssertTrue(open.waitForExistence(timeout: 4))
      XCTAssertTrue(city.label.contains("Sunny"))
    #else
      throw XCTSkip("Location tests run only in Simulator")
    #endif
  }

  func testCityCards() throws {
    #if targetEnvironment(simulator)
      let app = try launchWithLocationDenied()
      let current = app.buttons["card.current"]
      XCTAssertTrue(current.waitForExistence(timeout: 5))
      XCTAssertTrue(current.label.contains("Enable location access"))
      XCTAssertFalse(app.buttons["Credits and licenses"].exists)
      let city = app.buttons["city"]
      let search = app.textFields["citySearch"]
      let add = app.buttons["addCity"]
      func button(_ prefix: String, _ name: String) -> XCUIElement {
        app.buttons.matching(
          NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", prefix, name)
        ).firstMatch
      }
      func save(_ name: String) {
        add.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        field.tap()
        field.typeText(name)
        let result = button("result.", name)
        XCTAssertTrue(result.waitForExistence(timeout: 16))
        result.tap()
        XCTAssertTrue(button("card.", name).waitForExistence(timeout: 6))
      }
      search.tap()
      search.typeText("Tokyo")
      let tokyo = button("result.", "Tokyo")
      XCTAssertTrue(tokyo.waitForExistence(timeout: 16))
      tokyo.tap()
      XCTAssertTrue(city.waitForExistence(timeout: 20))
      city.tap()
      XCTAssertTrue(current.waitForExistence(timeout: 5))
      XCTAssertFalse(button("card.", "Tokyo").exists)
      save("Lisbon")
      save("London")
      save("Oslo")
      let lisbon = button("card.", "Lisbon")
      let london = button("card.", "London")
      let oslo = button("card.", "Oslo")
      XCTAssertLessThan(current.frame.midY, lisbon.frame.midY)
      XCTAssertTrue(button("card.", "°").waitForExistence(timeout: 12))
      let capture = XCTAttachment(screenshot: app.screenshot())
      capture.name = "Forecast location"
      capture.lifetime = .keepAlways
      self.add(capture)
      // Cross the row midpoint and let the insertion animation settle before dropping.
      let pickup = london.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      let drop = lisbon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
      pickup.press(forDuration: 1.1, thenDragTo: drop, withVelocity: .slow, thenHoldForDuration: 0.6)
      XCTAssertLessThan(london.frame.midY, lisbon.frame.midY)
      XCTAssertLessThan(current.frame.midY, london.frame.midY)
      app.staticTexts["Forecast location"].swipeDown()
      XCTAssertTrue(city.waitForExistence(timeout: 6))
      XCTAssertTrue(city.label.contains("Tokyo"))
      city.tap()
      XCTAssertTrue(london.waitForExistence(timeout: 6))
      london.tap()
      XCTAssertTrue(city.waitForExistence(timeout: 20))
      XCTAssertTrue(city.label.contains("London"))
      city.tap()
      XCTAssertTrue(london.waitForExistence(timeout: 6))
      let start = london.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
      let end = london.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.5))
      start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.2)
      XCTAssertTrue(london.waitForNonExistence(timeout: 4))
      XCTAssertTrue(oslo.exists)
      app.terminate()
      app.launchEnvironment = [:]
      app.launchArguments = english + ["--test-offline"]
      app.launch()
      XCTAssertTrue(city.waitForExistence(timeout: 8))
      XCTAssertTrue(city.label.contains("London"))
      city.tap()
      XCTAssertTrue(lisbon.waitForExistence(timeout: 5))
      XCTAssertTrue(oslo.exists)
      XCTAssertFalse(london.exists)
      XCTAssertLessThan(lisbon.frame.midY, oslo.frame.midY)
      oslo.swipeLeft()
      XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 4))
      app.buttons["Delete"].tap()
      XCTAssertTrue(oslo.waitForNonExistence(timeout: 4))
      XCTAssertTrue(current.exists)
    #else
      throw XCTSkip("Location tests run only in Simulator")
    #endif
  }

  func testForecast() throws {
    #if targetEnvironment(simulator)
      let app = try launchWithLocationDenied()
      let city = app.buttons["city"]
      let search = app.textFields["citySearch"]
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
      let source = app.buttons["source"]
      XCTAssertTrue(source.isHittable)
      XCTAssertLessThan(city.frame.maxY, scale.frame.minY)
      XCTAssertLessThanOrEqual(scale.frame.maxY, source.frame.minY + 1)
      XCTAssertLessThan(source.frame.maxY, play.frame.minY)
      XCTAssertLessThan(app.frame.maxY - play.frame.maxY, 60)
      let origin = scale.coordinate(withNormalizedOffset: CGVector(dx: 0.09, dy: 0.5))
      origin.press(
        forDuration: 0.1,
        thenDragTo: scale.coordinate(withNormalizedOffset: CGVector(dx: 0.66, dy: 0.5)))
      XCTAssertFalse((scale.value as? String ?? "").contains("Now"))
      app.buttons["events"].tap()
      let close = app.buttons["events.close"]
      XCTAssertTrue(close.waitForExistence(timeout: 5))
      XCTAssertTrue(app.buttons["events.sources"].exists)
      close.tap()
      XCTAssertTrue(app.buttons["events"].waitForExistence(timeout: 5))
      app.buttons["events"].tap()
      let sunset = app.buttons.matching(
        NSPredicate(format: "identifier IN %@", ["event.set", "event.rise"])
      ).firstMatch
      XCTAssertTrue(sunset.waitForExistence(timeout: 5))
      let time = try XCTUnwrap(sunset.staticTexts.allElementsBoundByIndex.last?.label)
      sunset.tap()
      XCTAssertTrue(play.waitForExistence(timeout: 5))
      let selectedTime = XCTNSPredicateExpectation(
        predicate: NSPredicate(format: "value BEGINSWITH %@", time), object: scale)
      wait(for: [selectedTime], timeout: 5)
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
      for (language, locale) in [("ar", "ar_EG"), ("ru", "ru_RU")] {
        let title = try translation("Tokyo", in: language)
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        let localized = app.buttons.matching(
          NSPredicate(format: "identifier == 'city' AND label CONTAINS %@", title)
        ).firstMatch
        XCTAssertTrue(localized.waitForExistence(timeout: 22), "Missing city in \(language)")
      }
      XCTAssertEqual(app.buttons["playback"].label, try translation("Play forecast", in: "ru"))
    #else
      throw XCTSkip("Location tests run only in Simulator")
    #endif
  }
}
