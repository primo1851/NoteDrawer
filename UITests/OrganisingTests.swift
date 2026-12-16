import XCTest

/// E19 (staying organised) and E20 (the companion pad), as far as a simulator can reach
/// without an Apple Pencil: menus, sheets, the pad's buttons and the locked layout.
final class OrganisingTests: WorkspaceTestCase {
    func test1901_CaptureAndComeBack() throws {
        record("### E19 · Capture and come back")
        launch()
        let before = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Inbox")).count
        let captureTool = onScreenButton("Capture")
        XCTAssertTrue(captureTool.waitForExistence(timeout: 5), "Capture should be on the tool island")
        captureTool.tap()
        let back = app.buttons["Back from capture"]
        let reached = back.waitForExistence(timeout: 10)
        capture("1901-capture", hierarchy: true)
        XCTAssertTrue(reached, "Capture should show the way back")
        if reached {
            back.tap()
            settle(1.5)
            XCTAssertFalse(app.buttons["Back from capture"].exists, "Done should return to the page")
        }
        record("- Capture opened the Inbox (\(before) Inbox labels before) and came back: \(reached)")
        capture("1901-back")
    }

    func test1902_NowOpensAndCloses() throws {
        record("### E19 · Now")
        launch()
        let item = moreItem("Now")
        XCTAssertTrue(item.waitForExistence(timeout: 5), "More › Work › Now should exist")
        item.tap()
        let title = app.navigationBars["Now"]
        let open = title.waitForExistence(timeout: 8)
        capture("1902-now", hierarchy: true)
        XCTAssertTrue(open, "Now should open")
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        settle()
        record("- Now opened: \(open)")
    }

    func test1903_FocusTimerStartsAndStops() throws {
        record("### E19 · Focus timer")
        launch()
        let item = moreItem("Focus timer")
        XCTAssertTrue(item.waitForExistence(timeout: 5), "More › Work › Focus timer should exist")
        item.tap()
        let start = app.buttons["Start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "The timer should offer Start")
        if app.buttons["10"].exists { app.buttons["10"].tap() }
        start.tap()
        let running = app.otherElements["Focus time left"].waitForExistence(timeout: 5)
            || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ":")).count > 0
        capture("1903-timer", hierarchy: true)
        XCTAssertTrue(running, "The timer should be counting")
        if app.buttons["Stop"].exists { app.buttons["Stop"].tap() }
        if app.buttons["Close the timer"].exists { app.buttons["Close the timer"].tap() }
        record("- Timer ran: \(running)")
    }

    func test1904_CalmModeHidesExtraTools() throws {
        record("### E19 · Calm mode")
        launch(arguments: ["-grimoire.calm", "YES"])
        capture("1904-calm", hierarchy: true)
        XCTAssertTrue(onScreenButton("Pen").exists, "Calm keeps the pen")
        XCTAssertFalse(isOnScreen("Lasso"), "Calm hides the lasso from the island")
        record("- Lasso hidden in calm mode: \(!isOnScreen("Lasso"))")
    }

    func test2001_PadHoldsAndReleases() throws {
        record("### E20 · Companion pad")
        launch(arguments: ["-grimoire.pad.shown", "YES"])
        let erase = app.buttons["Pad Erase"]
        let shown = erase.waitForExistence(timeout: 8)
        capture("2001-pad", hierarchy: true)
        XCTAssertTrue(shown, "The pad should show its Erase button")
        XCTAssertTrue(app.otherElements["Pad dial"].exists || app.buttons["Pad dial"].exists || app.descendants(matching: .any)["Pad dial"].exists, "The pad should show its dial")
        if shown {
            erase.press(forDuration: 1.2)
            settle()
            capture("2001-after-hold")
        }
        let undo = app.buttons["Pad Undo"]
        XCTAssertTrue(undo.exists, "The pad should show Undo")
        if undo.exists { undo.tap() }
        record("- Pad shown: \(shown)")
    }

    func test2002_PadFromMoreMenu() throws {
        record("### E20 · Companion pad from More")
        launch()
        XCTAssertFalse(app.buttons["Pad Erase"].exists, "The pad starts hidden")
        let item = moreItem("Companion pad")
        XCTAssertTrue(item.waitForExistence(timeout: 5), "More › Work › Companion pad should exist")
        item.tap()
        let shown = app.buttons["Pad Erase"].waitForExistence(timeout: 6)
        capture("2002-pad", hierarchy: true)
        XCTAssertTrue(shown, "Companion pad should appear from More")
        record("- Pad shown from More: \(shown)")
    }
}
