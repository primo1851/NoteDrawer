import XCTest

/// E19 (staying organised) and E20 (the companion pad), as far as a simulator can reach
/// without an Apple Pencil: menus, sheets, the pad's buttons and the locked layout.
final class OrganisingTests: WorkspaceTestCase {
    func testPinPageUndoRemovalAndFocusOriginal() {
        launch()
        XCTAssertTrue(openPageMenu())
        tapWhenReady(menuItem("Pin to desk"))
        tapWhenReady(app.buttons["Page options"].firstMatch)
        tapWhenReady(menuItem("Remove reference"))
        tapWhenReady(app.buttons["Desk options"].firstMatch)
        tapWhenReady(menuItem("Undo desk change"))
        tapWhenReady(app.buttons["Focus page"].firstMatch)
        XCTAssertTrue(pages.waitForExistence(timeout: 8))
    }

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
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Sidebar › Work › Now should exist")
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
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Sidebar › Work › Focus timer should exist")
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
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Page menu › View › Companion pad should exist")
        item.tap()
        let shown = app.buttons["Pad Erase"].waitForExistence(timeout: 6)
        capture("2002-pad", hierarchy: true)
        XCTAssertTrue(shown, "Companion pad should appear from More")
        record("- Pad shown from More: \(shown)")
    }
}

/// Sorting pages (Page overview › Select) and the graph's new controls.
final class SortingAndGraphTests: WorkspaceTestCase {
    func test2101_ChoosePagesAndMoveThem() throws {
        record("### Sorting pages")
        launch()
        while pagePosition.total < 3 { addPage.tap(); settle() }
        XCTAssertTrue(openPageMenu(), "Pages menu did not open")
        app.buttons["Page thumbnails"].tap()
        let overviewButton = onScreenButton("Page overview")
        XCTAssertTrue(overviewButton.waitForExistence(timeout: 5), "Pages panel has no Page overview button")
        overviewButton.tap()
        XCTAssertTrue(app.navigationBars["Page overview"].waitForExistence(timeout: 5), "Page overview did not open")
        app.navigationBars["Page overview"].buttons["Select"].tap()
        let choosing = app.navigationBars["Choose pages"].waitForExistence(timeout: 5)
        XCTAssertTrue(choosing, "Select did not start choosing pages")
        XCTAssertTrue(app.staticTexts["Tap pages to choose them"].exists, "The sorting bar is missing")
        let third = button(startingWith: "Page 3,")
        XCTAssertTrue(third.waitForExistence(timeout: 5), "Page tiles are not labelled")
        third.tap()
        settle()
        capture("2101-chosen", hierarchy: true)
        XCTAssertTrue(app.staticTexts["1 page chosen"].exists, "Choosing a page did not count it")
        onScreenButton("To the start").tap()
        settle()
        let moved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "to the start")).count > 0
        XCTAssertTrue(moved, "No message after moving to the start")
        onScreenButton("To a notebook").tap()
        let sheet = app.navigationBars["Move the page to"].waitForExistence(timeout: 5)
        capture("2101-to-notebook", hierarchy: true)
        XCTAssertTrue(sheet, "To a notebook did not ask where")
        if sheet { app.navigationBars["Move the page to"].buttons["Cancel"].tap(); settle() }
        record("- Chose a page, moved it to the start: \(moved); notebook list shown: \(sheet)")
    }

    func test2102_GraphControlsAndFullScreen() throws {
        record("### Graph")
        launch()
        moreItem("Links and backlinks").tap()
        XCTAssertTrue(app.navigationBars["Connections"].waitForExistence(timeout: 5), "Connections did not open")
        app.segmentedControls.buttons["Graph"].tap()
        settle(1.5)
        XCTAssertTrue(onScreenButton("Tags").waitForExistence(timeout: 5), "Graph has no Tags switch")
        XCTAssertTrue(onScreenButton("Pictures").exists, "Graph has no Pictures switch")
        capture("2102-graph", hierarchy: true)
        let expand = onScreenButton("Open the graph full screen")
        XCTAssertTrue(expand.exists, "Graph has no full-screen button")
        expand.tap()
        let full = app.navigationBars["Graph"].waitForExistence(timeout: 5)
        capture("2102-graph-full")
        XCTAssertTrue(full, "The graph did not open full screen")
        if full { app.navigationBars["Graph"].buttons["Done"].tap(); settle() }
        if app.navigationBars["Connections"].exists { app.navigationBars["Connections"].buttons["Done"].tap() }
        record("- Graph full screen: \(full)")
    }
}
