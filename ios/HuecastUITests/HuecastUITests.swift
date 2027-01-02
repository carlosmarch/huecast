import XCTest

/// Drives the app like a finger would. The demo scenes need no network;
/// the live tests open real places. Screenshots go to $SHOTS when it's set
/// (TEST_RUNNER_SHOTS for xcodebuild)
final class HuecastUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
    }

    private func launch(_ query: String, _ extra: [String] = []) {
        app.launchArguments = ["-query", query, "-unit", "C"] + extra
        app.launch()
    }

    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
    }

    private func waitGone(_ e: XCUIElement, _ message: String) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: e)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, message)
    }

    private let storm = "demo&code=95&temp=24&hour=19.5&wind=40&name=Miami, US"
    private let madrid = "lat=40.417&lon=-3.703&name=Madrid, ES"

    // MARK: - The sky

    func testSkies() {
        let skies = [
            ("snow-night", "demo&code=75&temp=-2&hour=1.5&wind=10&name=Helsinki, FI"),
            ("hot-noon", "demo&code=0&temp=34&hour=13&wind=5&name=Seville, ES"),
            ("storm-dusk", storm),
            ("fog-morning", "demo&code=45&temp=9&hour=8.5&wind=5&name=San Francisco, US"),
            ("pale-morning", "demo&code=0&temp=17&hour=9.5&wind=5&name=Lisbon, PT"),
            ("ice-halo", "demo&code=0&temp=-14&hour=23&wind=5&name=Oslo, NO"),
        ]
        for (name, query) in skies {
            launch(query)
            XCTAssertTrue(el("condition").waitForExistence(timeout: 20), name)
            sleep(4)
            shot("sky-\(name)")
        }
    }

    func testCleanAndWallpaperViews() {
        launch(storm)
        XCTAssertTrue(el("menu").waitForExistence(timeout: 20))
        let sky = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        sky.tap()
        waitGone(el("menu"), "a tap hides the buttons")
        XCTAssertTrue(el("timeline").exists)
        sleep(1); shot("clean")
        sky.tap()
        XCTAssertTrue(el("menu").waitForExistence(timeout: 5), "another tap brings them back")
        sky.press(forDuration: 1)
        waitGone(el("timeline"), "a long press leaves only the sky")
        sleep(1); shot("wallpaper")
        sky.tap()
        XCTAssertTrue(el("timeline").waitForExistence(timeout: 5))
    }

    func testUnits() {
        launch(storm)
        XCTAssertTrue(el("temperature").waitForExistence(timeout: 20))
        XCTAssertEqual(el("temperature").label, "24 degrees Celsius")
        el("temperature").tap()
        XCTAssertEqual(el("temperature").label, "75 degrees Fahrenheit")
        el("temperature").tap()
    }

    func testScrub() {
        launch(storm)
        let bar = el("timeline")
        XCTAssertTrue(bar.waitForExistence(timeout: 20))
        XCTAssertTrue((bar.value as? String ?? "").hasPrefix("now"))
        let from = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.6))
        from.press(forDuration: 0.05, thenDragTo: bar.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.6)))
        shot("scrub")
        XCTAssertFalse((bar.value as? String ?? "now").hasPrefix("now"), "dragging moves to another hour")
    }

    // MARK: - Menu, scenes, pictures

    func testMenuSaveAndReopenScene() {
        launch(storm)
        XCTAssertTrue(el("menu").waitForExistence(timeout: 20))
        el("menu").tap()
        XCTAssertTrue(el("menu-scene").waitForExistence(timeout: 5))
        sleep(1); shot("menu")
        XCTAssertFalse(el("menu-days").isEnabled, "a demo has no next days")
        el("menu-scene").tap()
        XCTAssertTrue(el("toast").waitForExistence(timeout: 3))
        shot("scene-saved")

        launch("demo&code=0&temp=20&hour=13&name=Rome, IT")
        XCTAssertTrue(el("search").waitForExistence(timeout: 20))
        el("search").tap()
        XCTAssertTrue(el("place-scene").waitForExistence(timeout: 5))
        sleep(1); shot("search-scenes")
        el("place-scene").tap()
        XCTAssertTrue(app.staticTexts["MIAMI, US"].waitForExistence(timeout: 5))
        sleep(2); shot("scene-reopened")
    }

    func testSavePictureAndShare() {
        launch(storm)
        XCTAssertTrue(el("menu").waitForExistence(timeout: 20))
        el("menu").tap()
        XCTAssertTrue(el("menu-save").waitForExistence(timeout: 5))
        el("menu-save").tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // asked once per install
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 30) { allow.tap() }
        XCTAssertTrue(app.staticTexts["PICTURE SAVED"].waitForExistence(timeout: 30))
        el("menu").tap()
        XCTAssertTrue(el("menu-share").waitForExistence(timeout: 5))
        el("menu-share").tap()
        sleep(4); shot("share")
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10))
    }

    func testHowItWorks() {
        launch(storm)
        XCTAssertTrue(el("menu").waitForExistence(timeout: 20))
        el("menu").tap()
        XCTAssertTrue(el("menu-how").waitForExistence(timeout: 5))
        el("menu-how").tap()
        XCTAssertTrue(el("back").waitForExistence(timeout: 5))
        sleep(2); shot("how-1")
        for i in 2...7 { app.swipeUp(); sleep(1); shot("how-\(i)") }
        let end = app.staticTexts["Privacy"].firstMatch
        for _ in 0..<5 where !end.isHittable { app.swipeUp(); sleep(1) }
        XCTAssertTrue(end.isHittable, "the page scrolls to its end, over the sample timeline too")
        el("back").tap()
        XCTAssertTrue(el("timeline").waitForExistence(timeout: 5))
    }

    func testLandscape() {
        launch(storm)
        XCTAssertTrue(el("timeline").waitForExistence(timeout: 20))
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2); shot("landscape")
        el("menu").tap()
        sleep(1); shot("landscape-menu")
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: - Live weather

    func testLivePlaceAndNextDays() {
        launch(madrid)
        XCTAssertTrue(el("timeline").waitForExistence(timeout: 40))
        XCTAssertTrue(app.staticTexts["MADRID, ES"].exists)
        sleep(2); shot("live")
        el("timeline").press(forDuration: 1)
        XCTAssertTrue(el("day-1").waitForExistence(timeout: 5), "holding the timeline opens the next days")
        XCTAssertTrue((el("timeline").value as? String ?? "now").hasPrefix("now"), "the hold doesn't move the hour")
        sleep(1); shot("days")
        el("day-1").tap()
        sleep(1); shot("day")
        XCTAssertTrue((el("timeline").value as? String ?? "").hasPrefix("12:00"), "a day opens at midday")
    }

    func testSearchExploreAndDice() {
        launch(madrid)
        XCTAssertTrue(el("timeline").waitForExistence(timeout: 40))
        el("search").tap()
        XCTAssertTrue(el("place-explore").waitForExistence(timeout: 60), "live extremes")
        sleep(1); shot("search")
        el("theme-wind").tap()
        sleep(1); shot("search-wind")
        el("search-input").typeText("Reykjav")
        XCTAssertTrue(el("place-search").waitForExistence(timeout: 20))
        sleep(1); shot("search-results")
        el("place-search").tap()
        XCTAssertTrue(app.staticTexts["REYKJAVIK, IS"].waitForExistence(timeout: 30))
        sleep(4)

        // long enough for a slow simulator to tell it from a tap
        el("dice").press(forDuration: 2.5)
        XCTAssertTrue(el("extreme-cold").waitForExistence(timeout: 20), "holding the dice opens the sheet")
        sleep(1); shot("extremes")
        el("extreme-cold").tap()
        XCTAssertTrue(el("toast").waitForExistence(timeout: 30))
        sleep(3); shot("coldest")
        XCTAssertFalse(app.staticTexts["REYKJAVIK, IS"].exists)
    }

    // MARK: - Widget

    /// Opens the app where you are, then adds the widget from the gallery:
    /// it must show the place the app found, which it gets from the app
    func testWidget() {
        app.launchArguments = ["-unit", "C"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 20) { allow.tap() }
        XCTAssertTrue(el("timeline").waitForExistence(timeout: 60))
        let city = el("city").label
        XCTAssertFalse(city.isEmpty)

        XCUIDevice.shared.press(.home)
        sleep(2)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.5)
        sleep(1); shot("widget-0-edit")
        let edit = springboard.buttons["Edit"]
        if edit.waitForExistence(timeout: 5) { edit.tap() }
        let add = springboard.buttons["Add Widget"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let search = springboard.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        search.typeText("Huecast")
        sleep(3); shot("widget-1-search")
        let result = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Huecast' AND elementType != %d", XCUIElement.ElementType.searchField.rawValue))
            .allElementsBoundByIndex.last { $0.isHittable }
        result?.tap()
        sleep(4); shot("widget-2-small")
        springboard.swipeLeft(); sleep(2); shot("widget-3-medium")
        springboard.swipeLeft(); sleep(2); shot("widget-4-large")
        let confirm = springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        // asked once per install, over the new widget
        let allowWidgets = springboard.alerts.buttons["Allow"]
        if allowWidgets.waitForExistence(timeout: 20) { allowWidgets.tap() }
        let done = springboard.buttons["Done"]
        if done.waitForExistence(timeout: 5) { done.tap() }
        sleep(15); shot("widget-5-home")
        if let dir = ProcessInfo.processInfo.environment["SHOTS"] {
            try? springboard.debugDescription.write(toFile: dir + "/springboard.txt", atomically: true, encoding: .utf8)
        }
        let shown = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", city)).firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: 40), "the widget shows \(city)")
        shown.tap()
        XCTAssertTrue(el("timeline").waitForExistence(timeout: 40), "a tap opens the app")
        XCTAssertEqual(el("city").label, city)
        shot("widget-6-opened")
    }
}
