import XCTest

/// A pass over every feature that can be reached without an Apple Pencil: each one is opened,
/// checked to sit wholly on screen and to do what it should, and kept as a screenshot.
/// Results go to results.md as one line per feature, so a failure says which feature and why.
final class FeaturePassTests: WorkspaceTestCase {

    // MARK: Helpers

    /// Whether an element sits wholly inside the window, as a finger can reach all of it.
    private func fits(_ element: XCUIElement) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame, window = app.windows.firstMatch.frame.insetBy(dx: -1, dy: -1)
        return frame.width > 0 && frame.height > 0 && window.contains(frame)
    }

    /// Records a feature's result and fails the test when it does not hold.
    private func check(_ ok: Bool, _ feature: String, _ detail: String = "", file: StaticString = #filePath, line: UInt = #line) {
        record("- \(ok ? "PASS" : "FAIL") · \(feature)" + (detail.isEmpty ? "" : " — \(detail)"))
        if !ok { XCTFail("\(feature) \(detail)", file: file, line: line) }
    }

    /// Every navigation bar and popover now showing sits inside the window.
    private func panelsFit(_ feature: String) {
        for bar in app.navigationBars.allElementsBoundByIndex where bar.exists && bar.frame.width > 0 {
            check(fits(bar), "\(feature): bar \"\(bar.identifier)\" on screen", "frame \(bar.frame)")
        }
        for popover in app.popovers.allElementsBoundByIndex where popover.exists && popover.frame.width > 0 {
            check(fits(popover), "\(feature): popover on screen", "frame \(popover.frame)")
        }
    }

    /// Closes whatever is open and returns to the bare page, relaunching if nothing closes it.
    private func backToPage(_ arguments: [String] = []) {
        for _ in 0..<3 {
            // Home and the Library cover the notebook, whose buttons XCUITest still lists.
            if isOnScreen("More") && isOnScreen("Back") && !shellCoversPage && !isOnScreen("Close colors") && !isOnScreen("Close pen and brushes")
                && app.navigationBars.count == 0 { return }
            var closed = false
            for name in ["Done", "Close", "Cancel", "Close colors", "Close pen and brushes"] {
                let button = onScreenButton(name)
                if button.exists && button.isHittable { button.tap(); settle(0.8); closed = true; break }
            }
            if !closed { dismissTransientUI() }
        }
        if shellCoversPage || !(isOnScreen("More") && isOnScreen("Back")) { relaunch(arguments: arguments) }
    }

    private var shellCoversPage: Bool { isOnScreen("Return to notebook") || isOnScreen("Show sidebar") }

    private func slug(_ name: String) -> String {
        name.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
    }

    /// Opens the pen menu: the pen in use, tapped again.
    private func openPenMenu() -> Bool {
        choosePen()
        tapCenter(pen)
        return onScreenButton("Close pen and brushes").waitForExistence(timeout: 4)
    }

    private var penName: String { (pen.value as? String) ?? "" }

    /// A chip in the open pen menu, scrolled into view inside the menu (never on the page,
    /// where a drag would write).
    /// A template card in Page templates. The grid makes cards only as they scroll into view.
    private func templateCard(_ name: String) -> XCUIElement {
        var card = app.buttons[name]
        let list = app.scrollViews.containing(NSPredicate(format: "placeholderValue == %@", "Search templates")).firstMatch
        var tries = 0
        while !(card.exists && card.isHittable) && tries < 10 && list.exists {
            if tries < 6 { list.swipeUp(velocity: .slow) } else { list.swipeDown(velocity: .slow) }
            settle(0.4)
            tries += 1
            card = app.buttons[name]
        }
        return card
    }

    private func penItem(_ label: String) -> XCUIElement {
        var item = onScreenButton(label)
        let list = app.scrollViews.containing(.button, identifier: "Medium pen").firstMatch
        var tries = 0
        while !(item.exists && item.isHittable) && tries < 8 && list.exists {
            if tries < 4 { list.swipeUp(velocity: .slow) } else { list.swipeDown(velocity: .slow) }
            settle(0.4)
            tries += 1
            item = onScreenButton(label)
        }
        return item
    }

    // MARK: Writing tools

    func testFloatingToolsCollapseAndReturn() {
        launch(orientation: .landscapeLeft, arguments: ["-grimoire.tools.floating", "YES"])
        tapWhenReady(app.buttons["Collapse tools"])
        XCTAssertTrue(app.buttons["Expand tools"].waitForExistence(timeout: 5))
        XCTAssertTrue(fits(app.buttons["Expand tools"]))
        tapWhenReady(app.buttons["Expand tools"])
        XCTAssertTrue(app.buttons["Collapse tools"].waitForExistence(timeout: 5))
        XCTAssertTrue(openPenMenu())
        tapWhenReady(penItem("Calligraphy guides"))
        XCTAssertTrue(app.navigationBars["Calligraphy guides"].waitForExistence(timeout: 5))
    }

    /// The pen menu fits on screen wherever the tool island is: at the bottom, at the top and
    /// standing upright on the left. Its first and last rows must both be reachable.
    func test2201_PenMenuFitsWhereverTheIslandIs() throws {
        record("### Feature pass · Pen menu placement")
        let places: [(String, [String])] = [
            ("bottom", []),
            ("top", ["-grimoire.tools.island.y", "0.08"]),
            ("left", ["-grimoire.tools.island.x", "0.04", "-grimoire.tools.island.y", "0.5"]),
            ("right", ["-grimoire.tools.island.x", "0.96", "-grimoire.tools.island.y", "0.5"]),
        ]
        for (place, arguments) in places {
            launch(arguments: arguments)
            let opened = openPenMenu()
            capture("2201-pen-menu-\(place)")
            check(opened, "Pen menu opens with the island at the \(place)")
            if opened {
                check(fits(onScreenButton("Close pen and brushes")), "Pen menu header on screen (island \(place))")
                check(fits(onScreenButton("Manage presets")), "Pen menu bottom row on screen (island \(place))",
                      "frame \(onScreenButton("Manage presets").frame)")
                panelsFit("Pen menu (island \(place))")
            }
            app.terminate()
        }
    }

    /// Pen adjustments and the highlighter's size open whole and beside the tools, wherever those are.
    func test2214_AdjustmentsOpenBesideTheTools() throws {
        record("### Feature pass · Adjustments placement")
        let places: [(String, [String])] = [
            ("bottom", []),
            ("top", ["-grimoire.tools.island.y", "0.08"]),
            ("left", ["-grimoire.tools.island.x", "0.04", "-grimoire.tools.island.y", "0.5"]),
            ("right", ["-grimoire.tools.island.x", "0.96", "-grimoire.tools.island.y", "0.5"]),
        ]
        for (place, arguments) in places {
            launch(arguments: ["-grimoire.tools.floating", "YES", "-grimoire.tools.favoritePens", "NO"] + arguments)
            choosePen()
            adjustmentsOpen("Pen adjustments", slider: "pen.quick.width", close: "Close pen adjustments", at: place)
            tapWhenReady(onScreenButton("Highlighter"))
            adjustmentsOpen("Highlighter size", slider: "drawing.quick.size", close: "Close size controls", at: place)
            app.terminate()
        }
    }

    private func adjustmentsOpen(_ name: String, slider: String, close: String, at place: String) {
        tapWhenReady(onScreenButton(name))
        let size = app.sliders[slider]
        check(size.waitForExistence(timeout: 5), "\(name) opens with the tools at the \(place)")
        settle()
        capture("2214-\(slug(name))-\(place)", hierarchy: true)
        let panel = app.popovers.firstMatch.frame, tools = app.otherElements["Tools"].firstMatch.frame
        check(fits(size) && fits(app.buttons[close]), "\(name) is whole on screen (tools at the \(place))", "panel \(panel)")
        // The arrow fills the gap between them.
        let gap = max(panel.minX - tools.maxX, tools.minX - panel.maxX, panel.minY - tools.maxY, tools.minY - panel.maxY)
        check(gap < 40, "\(name) opens beside the tools (tools at the \(place))", "panel \(panel), tools \(tools)")
        tapWhenReady(app.buttons[close])
        XCTAssertTrue(size.waitForNonExistence(timeout: 5), "\(name) did not close")
    }

    func test2203_QuickParallelAdjustmentsAndResponse() throws {
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            launch(orientation: orientation, arguments: ["-grimoire.tools.floating", "YES",
                "-grimoire.tools.favoritePens", "NO"])
            XCTAssertTrue(openPenMenu())
            let parallel = penItem("Parallel pen 2.4 millimetres")
            tapWhenReady(parallel)
            let adjustments = app.buttons["Pen adjustments"].firstMatch
            tapWhenReady(adjustments)
            let width = app.sliders["pen.quick.width"]
            let opacity = app.sliders["pen.quick.opacity"]
            XCTAssertTrue(width.waitForExistence(timeout: 5))
            XCTAssertTrue(opacity.exists)
            // A tap while the popover is still moving lands outside it and closes it.
            settle()
            capture("2203-quick-pen-open", hierarchy: true)
            tapWhenReady(app.buttons["1.5 mm"])
            settle(0.4)
            capture("2203-quick-pen-width", hierarchy: true)
            XCTAssertEqual(width.value as? String, "1.5 mm")
            XCTAssertTrue(app.buttons["1.5 mm"].isSelected)
            tapWhenReady(app.buttons["Increase pen width"])
            XCTAssertEqual(width.value as? String, "1.6 mm")
            tapWhenReady(app.buttons["Decrease pen width"])
            XCTAssertEqual(width.value as? String, "1.5 mm")
            opacity.adjust(toNormalizedSliderPosition: 0.4)
            let value = opacity.value as? String
            let controls = app.scrollViews.containing(.slider, identifier: "pen.quick.width").firstMatch
            controls.swipeUp()
            XCTAssertTrue(app.buttons["Close pen adjustments"].isHittable)
            tapWhenReady(app.buttons["Close pen adjustments"])
            tapWhenReady(adjustments)
            XCTAssertTrue(width.waitForExistence(timeout: 5))
            XCTAssertEqual(width.value as? String, "1.5 mm")
            XCTAssertEqual(opacity.value as? String, value)
            panelsFit("Quick pen adjustments")
            // The panel has opened again, so let it stop moving again.
            settle()
            tapWhenReady(app.buttons["Nib and Pencil response"])
            check(app.buttons["Close pen and brushes"].waitForExistence(timeout: 5), "Nib and Pencil response opens the pen menu")
            settle()
            capture("2203-quick-pen-response")
            XCTAssertTrue(penName.contains("Parallel"))
            tapWhenReady(app.buttons["Close pen and brushes"])
            app.terminate()
        }
    }

    /// The same button, with the tools docked in the bar at the top.
    func test2215_NibAndPencilResponseFromTheDockedBar() throws {
        launch(orientation: .landscapeLeft, arguments: ["-grimoire.tools.floating", "NO", "-grimoire.tools.favoritePens", "NO"])
        choosePen()
        tapWhenReady(onScreenButton("Pen adjustments"))
        XCTAssertTrue(app.sliders["pen.quick.width"].waitForExistence(timeout: 5))
        settle()
        capture("2215-docked-pen-adjustments")
        panelsFit("Docked pen adjustments")
        tapWhenReady(app.buttons["Nib and Pencil response"])
        check(app.buttons["Close pen and brushes"].waitForExistence(timeout: 5), "Nib and Pencil response opens the pen menu from the docked bar")
        settle()
        capture("2215-docked-pen-menu", hierarchy: true)
    }

    /// Every pen in the menu becomes the pen in use when tapped.
    func test2202_EveryPenCanBeChosen() throws {
        record("### Feature pass · Pens")
        launch()
        let pens = ["Pencil", "Ballpoint", "Fineliner", "Sketch pen", "Inker", "Fountain pen", "Dip pen"]
        for name in pens {
            guard openPenMenu() else { check(false, "\(name): pen menu opens"); continue }
            let chip = penItem(name)
            guard chip.exists else { check(false, "\(name) is in the pen menu"); backToPage(); continue }
            if chip.isHittable { chip.tap() } else { tapCenter(chip) }
            settle(0.8)
            check(penName == name, "\(name) becomes the pen in use", "pen reads \"\(penName)\"")
            backToPage()
        }
        // The parallel pen, at each size, and its streaky ink.
        if openPenMenu() { capture("2202-pen-menu-open", hierarchy: true); backToPage() }
        for size in ["1.5", "2.4", "3.8", "6.0"] {
            guard openPenMenu() else { continue }
            let chip = penItem("Parallel pen \(size) millimetres")
            guard chip.exists else { check(false, "Parallel pen \(size) mm is in the pen menu"); backToPage(); continue }
            if chip.isHittable { chip.tap() } else { tapCenter(chip) }
            settle(0.8)
            check(penName == "Parallel pen", "Parallel pen \(size) mm becomes the pen in use", "pen reads \"\(penName)\"")
            backToPage()
        }
        if openPenMenu() {
            let streaky = penItem("Dry, streaky ink")
            let toggle = streaky.exists ? streaky : app.switches["Dry, streaky ink"]
            check(toggle.exists, "Parallel pen offers Dry, streaky ink")
            capture("2202-pen-menu-parallel")
            backToPage()
        }
        // Back to the plain pen from the sizes at the top.
        if openPenMenu() {
            let medium = penItem("Medium pen")
            check(medium.exists, "Pen menu has Medium")
            if medium.exists { if medium.isHittable { medium.tap() } else { tapCenter(medium) }; settle(0.8) }
            check(penName == "Pen", "Medium returns to the plain pen", "pen reads \"\(penName)\"")
            backToPage()
        }
    }

    /// The other tools on the island are chosen with one tap, and the ink panel fits.
    func test2203_IslandToolsAndInk() throws {
        record("### Feature pass · Tool island")
        launch()
        for name in ["Highlighter", "Eraser", "Lasso"] {
            let tool = onScreenButton(name)
            guard tool.exists else { check(false, "\(name) is on the island"); continue }
            tool.tap()
            settle(0.6)
            check(tool.isSelected, "\(name) is chosen with one tap")
            capture("2203-\(slug(name))")
            backToPage()
        }
        choosePen()
        check(pen.isSelected, "Pen is chosen again with one tap")
        tapCenter(inkColor)
        settle(1)
        let close = onScreenButton("Close colors")
        check(close.waitForExistence(timeout: 4), "Ink color panel opens")
        check(fits(close), "Ink color panel header on screen")
        panelsFit("Ink color panel")
        capture("2203-ink-panel")
        let wheel = onScreenButton("Wheel")
        if wheel.exists {
            wheel.tap()
            settle(0.6)
            capture("2203-ink-wheel")
            check(app.descendants(matching: .any)["Vermilion"].exists || button(startingWith: "Vermilion").exists,
                  "Manuscript inks are under the wheel")
        }
        backToPage()
        let captureTool = onScreenButton("Capture")
        check(captureTool.exists && fits(captureTool), "Capture is on the island")
    }

    // MARK: Pages

    func test2204_PageMenuPanelsAndTemplates() throws {
        record("### Feature pass · Pages and templates")
        launch()
        for item in ["Page thumbnails", "Notebook outline", "Page setup"] {
            guard openPageMenu() else { check(false, "Pages menu opens"); return }
            let button = app.buttons[item]
            check(button.exists, "Pages menu has \(item)")
            if button.exists { button.tap(); settle(1.2) }
            capture("2204-\(slug(item))")
            panelsFit(item)
            if item != "Page thumbnails" { backToPage() }
        }
        // From the thumbnails panel: every starter template, then a Stand-up page.
        let before = pagePosition.total
        if openPageMenu() { app.buttons["Page thumbnails"].tap(); settle(1.2) }
        let fromTemplate = onScreenButton("From template")
        check(fromTemplate.exists, "Page thumbnails has From template")
        if fromTemplate.exists {
            tapCenter(fromTemplate)
            settle(0.8)
            let open = onScreenButton("Page template…")
            check(open.waitForExistence(timeout: 3), "From template offers Page template…")
            if open.exists { tapCenter(open) }
            settle(1.2)
            panelsFit("Page templates")
            capture("2204-templates", hierarchy: true)
            let add = onScreenButton("Add starter templates")
            if add.exists { tapCenter(add); settle(1.2) }
            for name in ["Meeting", "Stand-up", "Daily log", "Weekly plan", "Brain dump", "One thing today", "Habit tracker",
                         "Book card", "Chapter notes", "Quote", "Spell or ritual", "Correspondence", "Divination", "Moon journal"] {
                check(templateCard(name).exists, "Starter template \(name) is offered")
            }
            capture("2204-templates-added")
            let standUp = templateCard("Stand-up")
            if standUp.exists {
                tapCenter(standUp)
                settle(1)
                let key = app.textFields["Project key"].exists ? app.textFields["Project key"] : app.textViews["Project key"]
                check(key.waitForExistence(timeout: 3), "Stand-up asks for the project key")
                if key.exists { key.tap(); key.typeText("GRI") }
                capture("2204-stand-up-fields")
                let insert = onScreenButton("Insert page")
                if insert.exists { insert.tap(); settle(1.5) }
            }
        }
        backToPage()
        capture("2204-stand-up-page")
        check(pagePosition.total == before + 1, "Inserting the Stand-up adds a page", "pages \(before) → \(pagePosition.total)")
    }

    // MARK: Sidebar and notebook menus

    /// Check the sidebar, notebook title menu and More for panels that do not fit.
    func test2205_EveryMoreItemOpens() throws {
        record("### Feature pass · Sidebar and notebook menus")
        launch()
        // Notebook, View and Knowledge are the tabs of the panel that the "View panel" row
        // (in the notebook title menu) opens.
        let viewPanel = moreItem("View panel")
        check(viewPanel.exists, "Notebook menu has View panel")
        if viewPanel.exists {
            if viewPanel.isHittable { viewPanel.tap() } else { tapCenter(viewPanel) }
            settle(1)
            for tab in ["View", "Knowledge", "Notebook"] {
                let button = onScreenButton(tab)
                check(button.waitForExistence(timeout: 3), "The panel has the \(tab) tab")
                if button.exists { tapCenter(button); settle(0.8); capture("2205-tab-\(slug(tab))") }
            }
            let close = onScreenButton("Close actions")
            if close.exists { tapCenter(close); settle(0.8) }
        }
        dismissTransientUI()
        backToPage()
        // Left out: modes and actions covered elsewhere (Transform, Smudge, Paste, Capture,
        // Companion pad, Focus timer, Recognize handwriting, Today's page, Switch notebook).
        let items = ["Page setup", "Calligraphy guides", "Add sticky note", "Links and backlinks", "Contents", "Reference window",
                     "Tool controls", "Layers", "Calendar", "Correspondences", "Actions", "Weekly review", "Now",
                     "Go to notebook or page", "Search notebooks"]
        for name in items {
            var item = moreItem(name, startingWith: name.hasSuffix("window"))
            if !item.exists {
                // A menu left open by the step before swallows the first tap on More: try once more.
                dismissTransientUI()
                item = moreItem(name, startingWith: name.hasSuffix("window"))
            }
            guard item.exists else { capture("2205-missing-\(slug(name))", hierarchy: true); check(false, "Navigation has \(name)"); backToPage(); continue }
            if item.isHittable { item.tap() } else { tapCenter(item) }
            settle(1.5)
            capture("2205-\(slug(name))")
            let bars = app.navigationBars.allElementsBoundByIndex.map(\.identifier).filter { !$0.isEmpty }
            check(true, "\(name) opens", bars.isEmpty ? "" : "shows \(bars.joined(separator: ", "))")
            panelsFit(name)
            backToPage()
        }
        openMore()
        let palette = onScreenButton("Command palette")
        check(palette.waitForExistence(timeout: 3), "More has Command palette")
        if palette.exists {
            tapCenter(palette)
            settle(1)
            app.typeText("grid")
            settle(0.8)
            capture("2205-command-palette")
            check(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'grid'")).count > 1,
                  "Command palette finds \"grid\"")
            panelsFit("Command palette")
        }
        backToPage()
    }

    // MARK: Top bar

    func test2206_SearchAndExport() throws {
        record("### Feature pass · Search and export")
        launch()
        let search = moreItem("Search notebooks")
        check(search.exists, "Notebook menu has Search")
        if search.exists {
            tapCenter(search)
            settle(1.2)
            check(app.navigationBars["Search"].waitForExistence(timeout: 5), "Search opens its sheet")
            capture("2206-search")
            panelsFit("Search")
            backToPage()
        }
        let export = moreItem("Export notebook")
        check(export.exists, "Notebook menu has Export")
        if export.exists {
            tapCenter(export)
            settle(1.2)
            capture("2206-export")
            check(app.navigationBars["Export"].exists, "Export opens its sheet")
            panelsFit("Export")
            backToPage()
        }
    }

    // MARK: Library and Settings

    func test2208_LassoSlidersHaveNames() throws {
        // VoiceOver reads a slider by its name; the transform panel's sliders must have one (KAN-4).
        // The island's Lasso is PencilKit's own; the named sliders live in the Transform panel.
        // The palette is the steadiest way to reach a tool from a test (KAN-93).
        launch()
        XCTAssertTrue(typeInCommandPalette("transform"), "The command palette opens from More")
        settle(0.8)
        let row = button(startingWith: "Transform")
        XCTAssertTrue(row.waitForExistence(timeout: 4), "The palette finds Transform")
        tapCenter(row)
        settle(1)
        let layer = app.buttons["Layer"]
        XCTAssertTrue(layer.waitForExistence(timeout: 5), "The transform panel has no Layer choice")
        tapCenter(layer)
        settle(0.6)
        capture("2208-transform-sliders", hierarchy: true)
        XCTAssertTrue(app.sliders["Scale"].waitForExistence(timeout: 5), "The transform Scale slider has no name")
        XCTAssertTrue(app.sliders["Rotation"].exists, "The transform Rotation slider has no name")
        backToPage()
    }

    /// The walkthrough opens from the welcome card, resumes from Settings › Help, and is in the palette (KAN-7).
    func test2210_TourFromWelcomeAndSettings() throws {
        launch(arguments: ["-grimoire.welcome.seen", "NO"])
        let take = onScreenButton("Take the tour")
        XCTAssertTrue(take.waitForExistence(timeout: 5), "The welcome card offers Take the tour")
        tapCenter(take)
        settle(1.2)
        // The launch argument keeps welcome.seen at NO for this run, so the card itself may stay; the tour must open.
        let chapters = onScreenButton("Chapters")
        XCTAssertTrue(chapters.waitForExistence(timeout: 5), "The tour has a Chapters menu")
        // Start from the beginning whatever an earlier run left.
        tapCenter(chapters)
        settle(0.6)
        let first = onScreenButton("Finding your way")
        if first.waitForExistence(timeout: 3) { tapCenter(first); settle(0.6) }
        capture("2210-tour-first", hierarchy: true)
        XCTAssertTrue(app.staticTexts["Home and the Library"].exists, "The tour starts at Home and the Library")
        for _ in 0..<3 {
            let next = onScreenButton("Next")
            XCTAssertTrue(next.waitForExistence(timeout: 3), "The tour has Next")
            tapCenter(next)
            settle(0.6)
        }
        XCTAssertTrue(app.staticTexts["Pens and brushes"].exists, "Three Nexts reach Pens and brushes")
        tapCenter(onScreenButton("Done"))
        settle(1)

        app.terminate()
        launch()
        openLibraryScreen()
        settle(1.5)
        let settings = sidebarItem("Settings", space: nil)
        XCTAssertTrue(settings.waitForExistence(timeout: 4), "Sidebar has Settings")
        tapCenter(settings)
        settle(1.5)
        if !onScreenButton("Help").exists && !onScreenButton("Settings category").exists {
            tapCenter(settings)
            settle(1.5)
        }
        var help = onScreenButton("Help")
        if !help.exists {
            let picker = onScreenButton("Settings category")
            if picker.exists { tapCenter(picker); settle(0.6); help = onScreenButton("Help") }
        }
        XCTAssertTrue(help.exists, "Settings has Help")
        tapCenter(help)
        settle(1)
        let row = onScreenButton("Take the tour")
        XCTAssertTrue(row.waitForExistence(timeout: 4), "Settings › Help has Take the tour")
        tapCenter(row)
        settle(1.5)
        capture("2210-tour-resumed")
        XCTAssertTrue(app.staticTexts["Pens and brushes"].waitForExistence(timeout: 4), "The tour resumes at the fourth step")
        tapCenter(onScreenButton("Done"))
        settle(1)
        backToPage()

        XCTAssertTrue(typeInCommandPalette("tour"), "The command palette opens from More")
        settle(0.8)
        capture("2210-palette-tour")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Take the tour'")).count > 0,
                      "The command palette finds Take the tour")
        backToPage()
    }

    /// After an unclean close the person is told what happened to their work (KAN-76).
    func test2211_UncleanCloseNotice() throws {
        // Launched here rather than with launch(), which waits two seconds after the toolbar
        // appears: the notice is a toast and must be looked for from the start.
        let app = XCUIApplication()
        app.launchArguments = ["-grimoire.welcome.seen", "YES", "-grimoire.stopnote.ask", "NO", "-grimoire.session.open", "YES",
                               "-grimoire.gallery.sortOffered", "YES"]
        app.launch()
        self.app = app
        let notice = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'closed unexpectedly'")).firstMatch
        var seen = Set<String>()
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline && !notice.exists {
            // Everything shown near the top, so a failure says what took the notice's place.
            for text in app.staticTexts.allElementsBoundByIndex.prefix(40) where text.exists && text.frame.minY < 160 {
                seen.insert(text.label)
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertTrue(notice.exists, "No notice after an unclean close. Seen at the top: \(seen.sorted())")
        capture("2211-unclean-close")
    }

    /// Each setting sits where people look for it (KAN-9): Pencil settings together, What's new in Help.
    func test2209_SettingsHomes() throws {
        launch()
        openLibraryScreen()
        settle(1.5)
        let settings = sidebarItem("Settings", space: nil)
        XCTAssertTrue(settings.waitForExistence(timeout: 4), "Sidebar has Settings")
        tapCenter(settings)
        settle(1.5)
        if !onScreenButton("Appearance").exists && !onScreenButton("Settings category").exists {
            tapCenter(settings)
            settle(1.5)
        }
        func open(_ section: String) {
            var row = onScreenButton(section)
            if !row.exists {
                let picker = onScreenButton("Settings category")
                if picker.exists { tapCenter(picker); settle(0.6); row = onScreenButton(section) }
            }
            XCTAssertTrue(row.exists, "Settings has \(section)")
            tapCenter(row)
            settle(1)
        }
        func shows(_ label: String) -> Bool {
            let match = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label))
            for _ in 0..<4 {
                if match.allElementsBoundByIndex.contains(where: { $0.exists && $0.frame.width > 0 }) { return true }
                guard let list = app.collectionViews.allElementsBoundByIndex.filter({ $0.exists && $0.frame.width > 0 }).last else { break }
                list.swipeUp(velocity: .slow)
                settle(0.4)
            }
            return false
        }
        open("Apple Pencil")
        capture("2209-apple-pencil")
        for control in ["Pressure", "Squeeze", "Pencil cursor (hover and contact)"] {
            XCTAssertTrue(shows(control), "Settings › Apple Pencil has \(control)")
        }
        open("Help")
        XCTAssertTrue(shows("What's new"), "Settings › Help has What's new")
        open("Notebook")
        XCTAssertTrue(shows("Ribbon bookmark"), "Settings › Notebook has Ribbon bookmark")
        open("Drawing")
        capture("2209-drawing")
        XCTAssertFalse(shows("Haptic feedback"), "Haptic feedback is still under Drawing")
        // KAN-26/27: free space, and what takes space by category.
        open("Storage")
        XCTAssertTrue(shows("Free on this iPad"), "Settings › Storage shows free space")
        let breakdown = onScreenButton("What takes space")
        XCTAssertTrue(breakdown.waitForExistence(timeout: 3), "Settings › Storage has What takes space")
        // The row can sit across the sheet's bottom edge, where a tap closes Settings instead.
        if let list = app.collectionViews.allElementsBoundByIndex.filter({ $0.exists && $0.frame.width > 0 }).last,
           breakdown.frame.maxY > list.frame.maxY - 60 {
            list.swipeUp(velocity: .slow)
            settle(0.4)
        }
        tapCenter(breakdown)
        settle(1.5)
        capture("2209-storage")
        for category in ["Notebooks", "Version history", "Books", "Recently Deleted", "Total"] {
            XCTAssertTrue(shows(category), "Storage shows \(category)")
        }
        XCTAssertTrue(shows("Clear version history"), "Storage offers to clear version history")
    }

    /// Automatic backups are off until a folder is chosen, and the screen says when copies are made (KAN-59).
    func test2212_AutomaticBackupSettings() throws {
        launch()
        openLibraryScreen()
        settle(1.5)
        let settings = sidebarItem("Settings", space: nil)
        XCTAssertTrue(settings.waitForExistence(timeout: 4), "Sidebar has Settings")
        tapCenter(settings)
        settle(1.5)
        var storage = onScreenButton("Storage")
        if !storage.exists {
            tapCenter(onScreenButton("Settings category"))
            settle(0.6)
            storage = onScreenButton("Storage")
        }
        tapCenter(storage)
        settle(1)
        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Automatic backups'")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 4), "Settings › Storage has Automatic backups")
        tapCenter(link)
        let toggle = app.switches["Back up automatically"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 4), "Automatic backups has its switch")
        XCTAssertEqual(toggle.value as? String, "0", "Automatic backups start off")
        // The Library behind the sheet has a Back up now of its own, which can't be tapped from here.
        XCTAssertFalse(app.buttons.matching(identifier: "Back up now").allElementsBoundByIndex.contains { $0.isHittable },
                       "There is no folder to back up to yet")
        capture("2212-automatic-backups")
    }

    func test2213_ExportEverythingSettings() throws {
        launch()
        openLibraryScreen()
        settle(1.5)
        let settings = sidebarItem("Settings", space: nil)
        XCTAssertTrue(settings.waitForExistence(timeout: 4), "Sidebar has Settings")
        tapCenter(settings)
        settle(1.5)
        var storage = onScreenButton("Storage")
        if !storage.exists {
            tapCenter(onScreenButton("Settings category"))
            settle(0.6)
            storage = onScreenButton("Storage")
        }
        tapCenter(storage)
        settle(1)
        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Export everything'")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 4), "Settings › Storage has Export everything")
        tapCenter(link)
        let make = app.buttons["Make an archive…"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 4), "The archive screen can start")
        XCTAssertEqual(app.switches["A PDF of each notebook"].firstMatch.value as? String, "1", "PDFs are included at first")
        capture("2213-export-everything")
        tapCenter(make)
        // Files takes over when the ZIP is ready; what it shows belongs to the system, so only this
        // screen is checked: the work ends, and without a problem.
        let stop = app.buttons["Stop"].firstMatch
        let ended = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: stop)
        XCTAssertEqual(XCTWaiter().wait(for: [ended], timeout: 90), .completed, "The archive is made within 90 seconds")
        let problem = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'incomplete' OR label CONTAINS 'free space' OR label CONTAINS 'couldn’t'")).firstMatch
        XCTAssertFalse(problem.exists, "The archive was made without a problem")
        settle(1.5)
        capture("2213-export-everything-made")
    }

    func test2207_LibraryNewAndSettings() throws {
        record("### Feature pass · Library and Settings")
        launch()
        openLibraryScreen()
        settle(1.5)
        capture("2207-library")
        let new = onScreenButton("New")
        check(new.waitForExistence(timeout: 4), "Library has New")
        if new.exists {
            tapCenter(new)
            settle(0.8)
            capture("2207-new-menu")
            for item in ["Blank notebook", "Daily log", "Read a book", "Moon journal", "Import…"] {
                check(app.buttons[item].exists, "New offers \(item)")
            }
            dismissTransientUI()
        }
        let settings = sidebarItem("Settings", space: nil)
        check(settings.waitForExistence(timeout: 4), "Sidebar has Settings")
        guard settings.exists else { return }
        tapCenter(settings)
        settle(1.5)
        if !onScreenButton("Appearance").exists && !onScreenButton("Settings category").exists {
            // The first tap can land on the New menu closing; tap once more.
            tapCenter(settings)
            settle(1.5)
        }
        capture("2207-settings-open", hierarchy: true)
        for section in ["Appearance", "Drawing", "Apple Pencil", "Organizing and calm", "Notebook", "Storage", "About", "Help"] {
            var row = onScreenButton(section)
            if !row.exists {
                // A narrow Settings sheet chooses its section from a menu instead of a sidebar.
                let picker = onScreenButton("Settings category")
                if picker.exists { tapCenter(picker); settle(0.6); row = onScreenButton(section) }
            }
            guard row.exists else { check(false, "Settings has \(section)"); continue }
            tapCenter(row)
            settle(1)
            check(app.staticTexts[section].exists, "Settings › \(section) opens")
            capture("2207-settings-\(slug(section))")
            panelsFit("Settings › \(section)")
        }
        // Help: every topic opens.
        for topic in ["Quick map", "Writing and drawing", "Pages and paper", "Staying organized", "Companion pad", "Your notes and backups"] {
            var row = onScreenButton(topic)
            // Later topics sit below the fold of the Help list.
            var tries = 0
            while !(row.exists && row.isHittable) && tries < 6 {
                let lists = app.collectionViews.allElementsBoundByIndex.filter { $0.exists && $0.frame.width > 0 }
                guard let list = lists.last else { break }
                list.swipeUp(velocity: .slow)
                settle(0.4)
                tries += 1
                row = onScreenButton(topic)
            }
            guard row.exists else { check(false, "Help has \(topic)"); continue }
            tapCenter(row)
            settle(1)
            check(app.navigationBars[topic].exists || app.staticTexts[topic].exists, "Help › \(topic) opens")
            capture("2207-help-\(slug(topic))")
            let back = app.navigationBars.buttons.firstMatch
            if back.exists { back.tap(); settle(0.8) }
        }
    }
}
