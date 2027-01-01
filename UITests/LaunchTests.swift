import XCTest

/// Simulator smoke test for the native app target (GRI-502).
///
/// Launches Grimoire, checks it stays in the foreground through rotation and a
/// relaunch, and attaches screenshots plus the accessibility hierarchy so CI
/// runs leave visual evidence of the first screen in each orientation.
final class LaunchTests: XCTestCase {
    private let settle: TimeInterval = 3
    private let outputDirectory = URL(fileURLWithPath: "/tmp/grimoire-ui", isDirectory: true)

    override func setUpWithError() throws {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    func testLaunchRotateAndRelaunch() throws {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60), "Grimoire did not reach the foreground")
        Thread.sleep(forTimeInterval: settle * 2)

        capture(app, named: "1-portrait")

        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: settle)
        XCTAssertEqual(app.state, .runningForeground, "Grimoire stopped after rotating to landscape")
        capture(app, named: "2-landscape")

        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60), "Grimoire did not relaunch")
        Thread.sleep(forTimeInterval: settle * 2)
        XCTAssertEqual(app.state, .runningForeground, "Grimoire stopped after relaunch")
        capture(app, named: "3-relaunch-portrait")
    }

    /// The app opens on Home (KAN-129): the sidebar's places, a space switcher whose spaces add
    /// their own rows, the way into the notebook and Back out of it, and a narrow window's
    /// collapsed sidebar.
    func testOpensOnHomeWithSpaces() throws {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-grimoire.welcome.seen", "YES", "-grimoire.stopnote.ask", "NO",
                               "-grimoire.session.open", "NO", "-grimoire.shell.startsAtHome", "YES",
                               "-grimoire.gallery.sortOffered", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["Home"].waitForExistence(timeout: 30), "The app did not open on Home")
        // Chosen here: a launch argument would hold the space at All whatever is picked later.
        choose(app, space: "All")
        for name in ["Library", "Calendar", "Search", "Settings", "Return to notebook"] {
            XCTAssertTrue(app.buttons[name].exists, "\(name) is missing from the sidebar")
        }
        // Home itself (KAN-130): today's sky, search, Continue or the empty line, Recent, Pinned.
        XCTAssertTrue(app.buttons["Today's sky"].waitForExistence(timeout: 10), "Home has no Today's sky")
        XCTAssertTrue(app.buttons["Today's page"].exists, "Home has no Today's page")
        XCTAssertTrue(app.buttons["Search notebooks, books, pages"].exists, "Home has no search field")
        XCTAssertTrue(app.buttons["See all"].exists || app.staticTexts["No notebooks yet."].exists,
                      "Home has neither Recent's See all nor the empty line")
        XCTAssertTrue(app.staticTexts["Pinned"].exists, "Home has no Pinned list")
        capture(app, named: "4-home")
        choose(app, space: "Grimoire")
        XCTAssertTrue(app.buttons["Correspondences"].waitForExistence(timeout: 5), "Grimoire adds Correspondences")
        XCTAssertFalse(app.buttons["Actions"].exists, "Work's rows stay out of the Grimoire space")
        choose(app, space: "Work")
        XCTAssertTrue(app.buttons["Now"].waitForExistence(timeout: 5), "Work adds Now")
        XCTAssertFalse(app.buttons["Correspondences"].exists, "Grimoire's rows stay out of the Work space")
        capture(app, named: "4-home-work-space")

        app.buttons["Return to notebook"].tap()
        XCTAssertTrue(app.buttons["Back"].waitForExistence(timeout: 10), "The notebook has no Back button")
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Home"].waitForExistence(timeout: 10), "Back did not return to Home")
        choose(app, space: "All")

        // A narrow window: the sidebar waits behind a button.
        app.terminate()
        app.launchArguments += ["-grimoire.test.compactShell", "YES"]
        app.launch()
        let show = app.buttons["Show sidebar"]
        XCTAssertTrue(show.waitForExistence(timeout: 30), "A narrow window has no Show sidebar button")
        show.tap()
        XCTAssertTrue(app.buttons["Library"].waitForExistence(timeout: 5), "The collapsed sidebar did not open")
        capture(app, named: "5-home-compact")
        // A tap beside the open sidebar closes it without choosing a row.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(app.buttons["Show sidebar"].exists && !app.buttons["Library"].exists,
                      "A tap beside the sidebar did not close it")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Home at the largest text size (KAN-130): one column, and each part reachable by scrolling.
    func testHomeAtLargestText() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-grimoire.welcome.seen", "YES", "-grimoire.stopnote.ask", "NO",
                               "-grimoire.session.open", "NO", "-grimoire.shell.startsAtHome", "YES",
                               "-grimoire.gallery.sortOffered", "YES",
                               "-grimoire.shell.space", "",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        XCTAssertTrue(app.buttons["Home"].waitForExistence(timeout: 30), "The app did not open on Home")
        let today = app.buttons["Today's page"]
        XCTAssertTrue(today.waitForExistence(timeout: 10) && today.isHittable, "Today's page is not on screen first")
        let sky = app.buttons["Today's sky"]
        for _ in 0..<4 where !(sky.exists && sky.isHittable) { app.swipeUp() }
        XCTAssertTrue(sky.exists && sky.isHittable, "Today's sky cannot be reached at the largest text size")
        let next = app.staticTexts["Continue"].exists ? app.staticTexts["Continue"] : app.staticTexts["No notebooks yet."]
        for _ in 0..<6 where !(next.exists && next.isHittable) { app.swipeUp() }
        XCTAssertTrue(next.exists && next.isHittable, "Continue cannot be reached at the largest text size")
        let pinned = app.staticTexts["Pinned"]
        for _ in 0..<10 where !(pinned.exists && pinned.isHittable) { app.swipeUp() }
        XCTAssertTrue(pinned.exists && pinned.isHittable, "Pinned cannot be reached at the largest text size")
        capture(app, named: "4-home-largest-text")
    }

    private func choose(_ app: XCUIApplication, space: String) {
        let picker = app.buttons["Space"]
        guard picker.waitForExistence(timeout: 5) else { return XCTFail("No space switcher") }
        picker.tap()
        let item = app.buttons[space]
        if item.waitForExistence(timeout: 3) { item.tap() } else { XCTFail("No \(space) space") }
        Thread.sleep(forTimeInterval: 1)
    }

    private func capture(_ app: XCUIApplication, named name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let image = XCTAttachment(screenshot: screenshot)
        image.name = name
        image.lifetime = .keepAlways
        add(image)
        try? screenshot.pngRepresentation.write(to: outputDirectory.appendingPathComponent("\(name).png"))

        let tree = app.debugDescription
        let hierarchy = XCTAttachment(string: tree)
        hierarchy.name = "\(name)-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        try? tree.write(to: outputDirectory.appendingPathComponent("\(name)-hierarchy.txt"), atomically: true, encoding: .utf8)
    }
}
