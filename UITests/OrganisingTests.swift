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

    /// A loose sheet copied, moved into a notebook and brought back.
    func testLooseSheetDuplicateMoveAndUndo() {
        launch()
        // The sheet moves into the notebook that is open now.
        let destination = (onScreenButton("Notebook menu").value as? String) ?? ""
        XCTAssertFalse(destination.isEmpty, "The notebook menu does not say which notebook is open")
        tapWhenReady(sidebarItem("Desks"))
        // A desk of its own, so the sheet is the only page on it.
        tapWhenReady(app.buttons["Switch desk"])
        tapWhenReady(menuItem("New desk"))
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5), "New desk did not ask for a name")
        name.tap()
        name.typeText("Loose sheet test")
        tapWhenReady(app.alerts.buttons.matching(NSPredicate(format: "label != %@", "Cancel")).firstMatch)
        tapWhenReady(app.buttons["Switch desk"])
        tapWhenReady(menuItem("New loose sheet"))
        XCTAssertTrue(waitOnScreen("Pages", timeout: 10), "The new sheet did not open")

        let options = app.buttons.matching(identifier: "Page options")
        tapWhenReady(sidebarItem("Desks"))
        XCTAssertTrue(options.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(options.count, 1, "The desk should hold only the new sheet")
        settle(1) // The desk reads the notebook before it knows the page is a loose sheet.
        tapWhenReady(options.firstMatch)
        tapWhenReady(menuItem("Duplicate sheet"))
        settle(1)
        XCTAssertEqual(options.count, 2, "The copy should be pinned beside the sheet")

        tapWhenReady(options.firstMatch)
        tapWhenReady(menuItem("Move to notebook…"))
        XCTAssertTrue(app.navigationBars["Move sheet to"].waitForExistence(timeout: 5))
        capture("loose-sheet-move")
        tapWhenReady(app.buttons[destination].firstMatch)
        // The notebook under the shell has an Undo too; the message's is the one that can be tapped.
        func undoInMessage() -> XCUIElement? {
            app.buttons.matching(identifier: "Undo").allElementsBoundByIndex.first { $0.exists && $0.isHittable }
        }
        let end = Date().addingTimeInterval(10)
        while undoInMessage() == nil && Date() < end { settle(0.3) }
        guard let undo = undoInMessage() else { return XCTFail("The move did not offer Undo") }
        capture("loose-sheet-moved")
        XCTAssertEqual(options.count, 2, "The desk should follow the moved page")
        tapWhenReady(undo)
        settle(2)
        capture("loose-sheet-undone")
        XCTAssertEqual(options.count, 2, "Undo should put the sheet back on the desk")
        XCTAssertEqual(app.alerts.count, 0, "Moving or undoing reported a problem")

        // Leave the other tests the desk they expect.
        tapWhenReady(app.buttons["Switch desk"])
        tapWhenReady(menuItem("Remove desk"))
        tapWhenReady(app.buttons.matching(identifier: "Remove desk").allElementsBoundByIndex.last ?? app.buttons["Remove desk"])
    }

    /// The Lightbox under paper: touches change nothing, and holding the corner closes it.
    func testLightboxPaperStaysUntilTheCornerIsHeld() {
        launch()
        tapWhenReady(sidebarItem("Lightbox"))
        let start = app.buttons["Use with paper"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "Lightbox did not open")
        let words = app.descendants(matching: .any)["lightbox.words"].firstMatch
        tapWhenReady(words)
        words.typeText("€")
        XCTAssertTrue(app.staticTexts["No letter yet for €"].waitForExistence(timeout: 5), "A character without a letter was not named")
        capture("lightbox-setup")

        tapWhenReady(start)
        let corner = app.descendants(matching: .any)["lightbox.close"].firstMatch
        XCTAssertTrue(corner.waitForExistence(timeout: 5), "The sheet did not open")
        capture("lightbox-paper")
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.tap()
        middle.press(forDuration: 2.5)
        corner.tap()
        settle(1)
        XCTAssertTrue(corner.exists, "A hand on the paper closed the sheet")
        corner.press(forDuration: 2.6)
        XCTAssertTrue(corner.waitForNonExistence(timeout: 5), "Holding the corner did not close the sheet")
        XCTAssertTrue(start.waitForExistence(timeout: 5))
    }

    /// Opens the Lightbox with its usual settings, whatever an earlier test left.
    private func openLightbox() {
        launch(arguments: ["-grimoire.lightbox.settings", "none"])
        tapWhenReady(sidebarItem("Lightbox"))
        XCTAssertTrue(app.buttons["Use with paper"].waitForExistence(timeout: 5), "Lightbox did not open")
    }

    /// A switch of the Lightbox setup, scrolled into view.
    private func lightboxSwitch(_ name: String) -> XCUIElement {
        let toggle = app.switches[name].firstMatch
        for _ in 0..<4 where !(toggle.exists && toggle.isHittable) {
            onScreen(app.collectionViews).swipeUp()
            settle(0.4)
        }
        return toggle
    }

    private func flip(_ toggle: XCUIElement) {
        // The row is a switch too, but a tap on its name does nothing.
        let knob = toggle.switches.firstMatch
        if knob.exists { knob.tap() } else { toggle.tap() }
        settle(0.5)
    }

    /// Repeat starts on and gives Fade the copies it needs.
    func testLightboxRepeatAndFade() {
        openLightbox()
        let repeats = lightboxSwitch("Repeat"), fade = lightboxSwitch("Fade")
        XCTAssertEqual(repeats.value as? String, "1", "Repeat starts on")
        XCTAssertEqual(fade.value as? String, "0", "Fade starts off")
        XCTAssertTrue(fade.isEnabled, "A short phrase has copies to fade")
        flip(fade)
        XCTAssertEqual(fade.value as? String, "1")
        capture("lightbox-fade")
        flip(repeats)
        XCTAssertEqual(repeats.value as? String, "0")
        XCTAssertFalse(fade.isEnabled, "One copy can't fade")
    }

    /// A text of three sheets: one hold turns one sheet, and the sheet is still there after leaving
    /// the app and in the setup afterwards.
    func testLightboxTurnsSheetsUnderPaper() {
        openLightbox()
        let words = app.descendants(matching: .any)["lightbox.words"].firstMatch
        tapWhenReady(words)
        words.typeText(String(repeating: "\na", count: 29))
        XCTAssertTrue(app.staticTexts["Sheet 1 of 3"].waitForExistence(timeout: 5), "Thirty lines should take three sheets")

        tapWhenReady(app.buttons["Use with paper"])
        let count = app.staticTexts["lightbox.count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5), "The sheet does not say which one it is")
        let next = app.descendants(matching: .any)["lightbox.next"].firstMatch
        next.tap()
        settle(1)
        XCTAssertEqual(count.label, "Sheet 1 of 3", "A tap turned the sheet")
        next.press(forDuration: 3.5)
        settle(1)
        XCTAssertEqual(count.label, "Sheet 2 of 3", "One hold turns one sheet")
        capture("lightbox-second-sheet")

        XCUIDevice.shared.press(.home)
        settle(1)
        app.activate()
        XCTAssertTrue(count.waitForExistence(timeout: 10), "The sheet did not stay open")
        XCTAssertEqual(count.label, "Sheet 2 of 3")
        app.descendants(matching: .any)["lightbox.close"].firstMatch.press(forDuration: 2.6)
        XCTAssertTrue(app.buttons["Use with paper"].waitForExistence(timeout: 5), "The sheet did not close")
        XCTAssertTrue(app.staticTexts["Sheet 2 of 3"].waitForExistence(timeout: 5), "The setup went back to another sheet")
        tapWhenReady(app.buttons["Use with paper"])
        XCTAssertTrue(count.waitForExistence(timeout: 5), "The sheet did not open a second time")
        XCTAssertEqual(count.label, "Sheet 2 of 3")
    }

    /// The sheet stays under the paper when the iPad turns, and the app turns again after closing.
    func testLightboxSheetDoesNotTurnWithTheIPad() throws {
        #if compiler(>=6.2)
        guard #available(iOS 26.0, *) else { throw XCTSkip("Before iPadOS 26 an app can't ask for this") }
        openLightbox()
        tapWhenReady(app.buttons["Use with paper"])
        let corner = app.descendants(matching: .any)["lightbox.close"].firstMatch
        XCTAssertTrue(corner.waitForExistence(timeout: 5), "The sheet did not open")
        settle(1)
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(2)
        let window = app.windows.firstMatch
        XCTAssertGreaterThan(window.frame.height, window.frame.width, "The sheet turned with the iPad")
        capture("lightbox-turned")
        corner.press(forDuration: 2.6)
        XCTAssertTrue(app.buttons["Use with paper"].waitForExistence(timeout: 5), "The sheet did not close")
        let end = Date().addingTimeInterval(5)
        while Date() < end && window.frame.width < window.frame.height { settle(0.5) }
        XCTAssertGreaterThan(window.frame.width, window.frame.height, "The iPad stayed locked after closing")
        #else
        throw XCTSkip("Only Xcode 26 builds the request into the app")
        #endif
    }

    /// A widget's link takes the sheet away and opens its screen.
    func testLightboxClosesForAWidgetLink() throws {
        openLightbox()
        tapWhenReady(app.buttons["Use with paper"])
        XCTAssertTrue(app.descendants(matching: .any)["lightbox.close"].firstMatch.waitForExistence(timeout: 5), "The sheet did not open")
        app.open(try XCTUnwrap(URL(string: "grimoire://moon")))
        XCTAssertTrue(app.navigationBars["Moon calendar"].waitForExistence(timeout: 10), "The calendar did not open over the Lightbox")
        XCTAssertFalse(app.descendants(matching: .any)["lightbox.close"].firstMatch.exists, "The sheet is still there")
    }

    /// A space added, renamed, chosen and removed again (KAN-122).
    func testAddRenameAndRemoveSpace() {
        launch(arguments: ["-grimoire.shell.startsAtHome", "YES"])
        func openSpaces() {
            tapCenter(onScreenButton("Space"))
            settle()
            tapWhenReady(onScreenButton("Edit spaces…"))
            XCTAssertTrue(app.navigationBars["Spaces"].waitForExistence(timeout: 5), "Edit spaces did not open")
        }
        _ = sidebarItem("Library")
        openSpaces()
        tapWhenReady(app.buttons["New space"])
        let field = app.textFields["Space name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Garden")
        capture("space-new")
        tapWhenReady(app.navigationBars["New space"].buttons["Create"])
        tapWhenReady(app.buttons["Garden"])
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(" notes")
        tapWhenReady(app.navigationBars["Edit space"].buttons["Save"])
        XCTAssertTrue(app.buttons["Garden notes"].waitForExistence(timeout: 5), "The new name is not in the list")
        tapWhenReady(app.navigationBars["Spaces"].buttons["Done"])
        settle()
        _ = sidebarItem("Library", space: "Garden notes")
        XCTAssertEqual(onScreenButton("Space").value as? String, "Garden notes", "The added space cannot be chosen")
        capture("space-chosen")

        openSpaces()
        tapWhenReady(app.buttons["Garden notes"].firstMatch)
        let remove = app.buttons["Remove space"]
        for _ in 0..<4 where !(remove.firstMatch.exists && remove.firstMatch.isHittable) { app.swipeUp(); settle(0.4) }
        tapWhenReady(remove.firstMatch)
        settle()
        tapWhenReady(app.buttons.matching(identifier: "Remove space").allElementsBoundByIndex.last ?? remove)
        XCTAssertFalse(app.buttons["Garden notes"].waitForExistence(timeout: 2), "The space was not removed")
        tapWhenReady(app.navigationBars["Spaces"].buttons["Done"])
        settle()
        XCTAssertEqual(onScreenButton("Space").value as? String, "All", "Removing the chosen space should show All")
    }

    /// Home asks for a backup once there is something to lose, and the calendar lists a page made today.
    func testHomeBackupLineAndCalendarPages() {
        launch(orientation: .landscapeLeft)
        addPage.tap()
        settle()
        tapWhenReady(back)
        settle()
        tapWhenReady(sidebarItem("Home"))
        // No test finishes a backup, so this library has never had one.
        XCTAssertTrue(app.buttons["Back up now"].waitForExistence(timeout: 10), "Home does not offer a backup")
        XCTAssertTrue(app.staticTexts["Not backed up yet"].exists, "Home does not say there is no backup")
        capture("home-backup")

        tapWhenReady(sidebarItem("Calendar"))
        let calendar = app.navigationBars["Moon calendar"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 10), "The calendar did not open")
        // "Page 2, Untitled notebook": the page and the notebook it is in.
        let page = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Page ' AND label CONTAINS ', '")).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10), "Today does not list the page just made")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Goes in the open notebook'")).firstMatch.exists)
        capture("calendar-notebooks")
        tapWhenReady(calendar.buttons["Done"])
    }

    /// Sort your notebooks shows by itself on Home, and Not now leaves every notebook alone (KAN-122).
    func testSortNotebooksOffer() {
        // Starts in the notebook: the sheet would cover what launch() looks for on Home.
        launch(arguments: ["-grimoire.gallery.sortOffered", "NO"])
        tapWhenReady(onScreenButton("Back"))
        let bar = app.navigationBars["Sort your notebooks"]
        XCTAssertTrue(bar.waitForExistence(timeout: 15), "Notebooks without a space were not offered for sorting")
        settle()
        capture("sort-notebooks")
        XCTAssertFalse(bar.buttons["Save"].isEnabled, "There is nothing to save before a choice")
        tapWhenReady(app.buttons["Put the rest in…"])
        tapWhenReady(menuItem("Reading"))
        settle()
        XCTAssertTrue(bar.buttons["Save"].isEnabled, "Put the rest in should fill in every notebook")
        XCTAssertFalse(app.buttons["Put the rest in…"].isEnabled, "No notebook should be left to choose for")
        capture("sort-notebooks-chosen")
        tapWhenReady(bar.buttons["Not now"])
        settle(1)
        XCTAssertFalse(bar.exists, "Not now did not close the sheet")
        // Nothing was saved, so Edit spaces still lists them.
        _ = sidebarItem("Library")
        tapCenter(onScreenButton("Space"))
        settle()
        tapWhenReady(onScreenButton("Edit spaces…"))
        XCTAssertTrue(app.navigationBars["Spaces"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sort notebooks…"].waitForExistence(timeout: 10), "Not now changed the notebooks")
        tapWhenReady(app.navigationBars["Spaces"].buttons["Done"])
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
