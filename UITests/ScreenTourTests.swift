import XCTest

/// KAN-132. Confirm each destination before saving its screenshot. A missing destination
/// fails the test and keeps the accessibility tree alongside the screenshot for diagnosis.
final class ScreenTourTests: WorkspaceTestCase {
    /// The first part of each screenshot's name, by tour.
    private var prefix = "1701"
    private var opened: [String] = []
    private var missing: [String] = []

    @discardableResult
    private func snapshot(_ tag: String, _ name: String, showing marker: XCUIElement) -> Bool {
        let exists = marker.waitForExistence(timeout: 6)
        let slug = name.lowercased().replacingOccurrences(of: " ", with: "-")
        settle(0.5)
        let visible = exists && marker.exists && !marker.frame.isEmpty && marker.frame.intersects(app.frame)
        capture("\(prefix)-\(tag)-\(visible ? "" : "missing-")\(slug)", hierarchy: !visible)
        if visible {
            opened.append(name)
        } else {
            missing.append(name)
            XCTFail("\(tag): missing destination \(name), expected \(marker)")
        }
        return visible
    }

    private func close(_ label: String = "Done") {
        tapWhenReady(onScreenButton(label), timeout: 4)
        settle()
    }

    private func shellTour(_ tag: String) {
        snapshot(tag, "Home", showing: app.buttons["Search notebooks, books, pages"])
        tapWhenReady(sidebarItem("Library"))
        snapshot(tag, "Library", showing: app.textFields["Search notebooks"])
        for (space, row, title) in [
            ("All", "Calendar", "Moon calendar"),
            ("All", "Search", "Search"),
            ("Grimoire", "Correspondences", "Correspondences"),
            ("Work", "Actions", "Actions"),
            ("Work", "Weekly review", "Weekly review"),
            ("Work", "Now", "Now")
        ] {
            let item = sidebarItem(row, space: space)
            XCTAssertEqual(onScreenButton("Space").value as? String, space, "Wrong space for \(row)")
            tapWhenReady(item, timeout: 4)
            if snapshot(tag, row, showing: app.navigationBars[title]) { close() }
            else { dismissTransientUI() }
        }

        // Capture creates a page. Its round trip belongs to OrganisingTests.test1901.
        XCTAssertTrue(sidebarItem("Capture", space: "Work").isHittable)
        tapWhenReady(sidebarItem("Focus timer", space: "Work"))
        if snapshot(tag, "Focus timer", showing: app.buttons["Close the timer"]) {
            close("Close the timer")
        }

        tapWhenReady(sidebarItem("Settings"))
        if snapshot(tag, "Settings", showing: app.navigationBars["Settings"]) {
            let picker = onScreenButton("Settings category")
            if picker.exists { tapCenter(picker); settle() }
            tapWhenReady(onScreenButton("Help"))
            snapshot(tag, "Help", showing: app.textFields["Search help"])
            close()
        }
        tapWhenReady(sidebarItem("Return to notebook"))
        snapshot(tag, "Page", showing: back)
        XCTAssertTrue(back.isHittable, "The shell still covers the notebook")
    }

    private func notebookTour(_ tag: String) {
        tapCenter(inkColor)
        if snapshot(tag, "Colors", showing: app.buttons["Close colors"]) { close("Close colors") }
        tapCenter(pages)
        snapshot(tag, "Pages", showing: app.buttons["Page thumbnails"])
        dismissTransientUI()

        openNotebookMenu()
        // As in moreItem: a menu still closing can swallow the first tap.
        if !onScreenButton("Notebook outline").waitForExistence(timeout: 4) {
            capture("\(prefix)-\(tag)-notebook-menu-first-tap", hierarchy: true)
            dismissTransientUI()
            openNotebookMenu()
        }
        snapshot(tag, "Notebook menu", showing: app.buttons["Notebook outline"])
        dismissTransientUI()
        openMore()
        snapshot(tag, "More", showing: app.buttons["Tool controls"])
        dismissTransientUI()

        // moreItem routes by the same notebook and page menu labels checked by polish-lint.
        for (row, title) in [
            ("Notebook outline", "Notebook outline"), ("Contents", "Contents"),
            ("Search notebooks", "Search"), ("Page setup", "Page settings"),
            ("Links and backlinks", "Connections"), ("Tool controls", "Tool controls")
        ] {
            tapWhenReady(moreItem(row), timeout: 4)
            if snapshot(tag, row, showing: app.navigationBars[title]) { close() }
            else { dismissTransientUI() }
        }
        for (row, field) in [
            ("Go to notebook or page", "Go to notebook or page"),
            ("Command palette", "Type a command")
        ] {
            tapWhenReady(moreItem(row), timeout: 4)
            if snapshot(tag, row, showing: app.textFields[field]) { close("Close") }
            else { dismissTransientUI() }
        }
        tapWhenReady(moreItem("Layers"), timeout: 4)
        if snapshot(tag, "Layers", showing: app.buttons["Close layers"]) { close("Close layers") }
    }

    private func tour(_ tag: String, appearance: String, orientation: UIDeviceOrientation, extra: [String] = []) {
        // No "-grimoire.shell.space" here: as a launch argument it would hold the space at one
        // value whatever the tour picks.
        let arguments = ["-grimoire.appearance", appearance, "-grimoire.shell.startsAtHome", "YES"] + extra
        launch(orientation: orientation, arguments: arguments)
        shellTour(tag)
        if extra.contains("-UIPreferredContentSizeCategoryName") {
            for control in [back, pen, pages] {
                XCTAssertTrue(control.isHittable, "\(control) cannot be reached at large text")
            }
        }
        notebookTour(tag)
        record("- 1701 tour \(tag): verified \(opened.count) screens. Missing: \(missing.isEmpty ? "none" : missing.joined(separator: ", "))")
    }

    // MARK: Newer screens (KAN-29)

    /// Taps a control and photographs what it opens. A control that never appears fails here,
    /// by name, so the rest of the tour still runs.
    @discardableResult
    private func open(_ tag: String, _ name: String, from control: XCUIElement, showing marker: XCUIElement) -> Bool {
        guard control.waitForExistence(timeout: 5) else {
            capture("\(prefix)-\(tag)-unreachable-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))", hierarchy: true)
            missing.append(name)
            XCTFail("\(tag): nothing opens \(name), expected \(control)")
            return false
        }
        tapWhenReady(control, timeout: 4)
        guard snapshot(tag, name, showing: marker) else { dismissTransientUI(); return false }
        if audits { audit(tag, name) }
        return true
    }

    /// Whether this tour also runs Apple's accessibility audit on each screen it opens.
    private var audits = false

    /// Lists clipped text and small targets in results.md. They are findings to fix or file,
    /// so they do not fail the tour.
    private func audit(_ tag: String, _ name: String) {
        var found: [String] = []
        do {
            try app.performAccessibilityAudit(for: [.textClipped, .dynamicType, .hitRegion]) { issue in
                found.append(issue.compactDescription + (issue.element.map { " · " + $0.label } ?? ""))
                return true
            }
        } catch {
            found.append("the audit did not finish: \(error.localizedDescription)")
        }
        for line in Set(found).sorted() { record("  - \(tag) · \(name): \(line)") }
    }

    private func closeSheet(_ title: String, _ label: String) {
        tapWhenReady(app.navigationBars[title].buttons[label], timeout: 4)
        settle()
    }

    /// Reader, templates, index pages, export, desks, calendar, tables, spaces, new notebook and cover.
    /// Only the starter templates are added; every other sheet closes without saving.
    private func newerScreensTour(_ tag: String, appearance: String, orientation: UIDeviceOrientation, largest: Bool) {
        prefix = "1704"
        audits = largest
        let size = largest ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : []
        // The seeded test book gives the reader something to show.
        launch(orientation: orientation, arguments: [
            "-grimoire.uitest.book", "YES", "-grimoire.book.autoHide", "NO", "-grimoire.book.paged", "YES",
            "-grimoire.appearance", appearance, "-grimoire.shell.space", ""
        ] + size)

        let closeBook = app.buttons["Close book"]
        tapWhenReady(onScreenButton("Read"))
        // The first launch can still be showing the notebook's cover when Read is tapped.
        if !closeBook.waitForExistence(timeout: 20) { tapWhenReady(onScreenButton("Read")) }
        if snapshot(tag, "Reader", showing: closeBook) {
            if open(tag, "Text and font", from: app.buttons["Text and font"], showing: app.navigationBars["Text and font"]) {
                closeSheet("Text and font", "Cancel")
            }
            tapWhenReady(closeBook)
            settle(1)
        }

        for (row, title) in [("Page template…", "Page templates"), ("Index page…", "New index page")] {
            guard openPageMenu() else { XCTFail("\(tag): the Pages menu did not open"); break }
            app.buttons["Page thumbnails"].tap()
            settle()
            tapWhenReady(onScreenButton("From template"), timeout: 4)
            settle()
            guard open(tag, title, from: onScreenButton(row), showing: app.navigationBars[title]) else { continue }
            let starters = onScreenButton("Add starter templates")
            if starters.exists && starters.isHittable {
                starters.tap()
                settle(1)
                capture("\(prefix)-\(tag)-page-templates-with-starters")
            }
            closeSheet(title, "Cancel")
        }

        if open(tag, "Export", from: moreItem("Export notebook"), showing: app.navigationBars["Export"]) {
            if open(tag, "Export preview", from: button(startingWith: "Notebook PDF"),
                    showing: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Source page")).firstMatch) {
                tapWhenReady(app.navigationBars.buttons.firstMatch, timeout: 4)
                settle()
            }
            closeSheet("Export", "Cancel")
        }

        if typeInCommandPalette("New notebook"),
           open(tag, "New notebook", from: button(startingWith: "New notebook"), showing: app.navigationBars["New notebook"]) {
            let design = app.buttons["Design cover"]
            for _ in 0..<4 where !(design.exists && design.isHittable) { app.swipeUp(velocity: .slow); settle(0.4) }
            if open(tag, "Design cover", from: design, showing: app.navigationBars["Design cover"]) {
                closeSheet("Design cover", "Cancel")
            }
            closeSheet("New notebook", "Cancel")
        }

        open(tag, "Desks", from: sidebarItem("Desks"), showing: app.buttons["Switch desk"])
        open(tag, "Lightbox", from: sidebarItem("Lightbox"), showing: app.buttons["Use with paper"])
        if open(tag, "Calendar", from: sidebarItem("Calendar"), showing: app.navigationBars["Moon calendar"]) {
            closeSheet("Moon calendar", "Done")
        }
        if open(tag, "Correspondences", from: sidebarItem("Correspondences", space: "Grimoire"),
                showing: app.navigationBars["Correspondences"]) {
            if open(tag, "Table", from: button(startingWith: "Herbs"), showing: app.navigationBars["Herbs"]) {
                tapWhenReady(app.navigationBars["Herbs"].buttons.firstMatch, timeout: 4)
                settle()
            }
            closeSheet("Correspondences", "Done")
        }
        _ = sidebarItem("Library")
        tapCenter(onScreenButton("Space"))
        settle()
        if open(tag, "Spaces", from: onScreenButton("Edit spaces…"), showing: app.navigationBars["Spaces"]) {
            // Listed only while a notebook has no space.
            if app.buttons["Sort notebooks…"].waitForExistence(timeout: 5),
               open(tag, "Sort your notebooks", from: onScreenButton("Sort notebooks…"),
                    showing: app.navigationBars["Sort your notebooks"]) {
                closeSheet("Sort your notebooks", "Not now")
            }
            closeSheet("Spaces", "Done")
        }
        record("- 1704 newer screens \(tag): verified \(opened.count) screens. Missing: \(missing.isEmpty ? "none" : missing.joined(separator: ", "))")
    }

    func test1704_NewerScreensLightPortrait() {
        newerScreensTour("light-portrait", appearance: "Light", orientation: .portrait, largest: false)
    }

    func test1704_NewerScreensDarkPortrait() {
        newerScreensTour("dark-portrait", appearance: "Dark", orientation: .portrait, largest: false)
    }

    func test1704_NewerScreensLightLandscape() {
        newerScreensTour("light-landscape", appearance: "Light", orientation: .landscapeLeft, largest: false)
    }

    func test1704_NewerScreensDarkLandscape() {
        newerScreensTour("dark-landscape", appearance: "Dark", orientation: .landscapeLeft, largest: false)
    }

    func test1704_NewerScreensLightPortraitLargestText() {
        newerScreensTour("light-portrait-largest", appearance: "Light", orientation: .portrait, largest: true)
    }

    func test1704_NewerScreensDarkPortraitLargestText() {
        newerScreensTour("dark-portrait-largest", appearance: "Dark", orientation: .portrait, largest: true)
    }

    func test1704_NewerScreensLightLandscapeLargestText() {
        newerScreensTour("light-landscape-largest", appearance: "Light", orientation: .landscapeLeft, largest: true)
    }

    func test1704_NewerScreensDarkLandscapeLargestText() {
        newerScreensTour("dark-landscape-largest", appearance: "Dark", orientation: .landscapeLeft, largest: true)
    }

    // MARK: Main screens (KAN-132)

    func test1701_TourLightPortrait() {
        tour("light-portrait", appearance: "Light", orientation: .portrait)
    }

    func test1701_TourDarkPortrait() {
        tour("dark-portrait", appearance: "Dark", orientation: .portrait)
    }

    func test1701_TourLightLandscape() {
        tour("light-landscape", appearance: "Light", orientation: .landscapeLeft)
    }

    func test1701_TourDarkLandscape() {
        tour("dark-landscape", appearance: "Dark", orientation: .landscapeLeft)
    }

    func test1702_TourLargeText() {
        tour("large-text", appearance: "Light", orientation: .portrait,
             extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
    }

    func test1703_CompactSidebar() {
        launch(arguments: ["-grimoire.shell.startsAtHome", "YES", "-grimoire.test.compactShell", "YES"])
        snapshot("compact", "Home", showing: app.buttons["Show sidebar"])
        let library = sidebarItem("Library")
        snapshot("compact", "Sidebar", showing: library)
        tapWhenReady(library)
        snapshot("compact", "Library", showing: app.textFields["Search notebooks"])
        XCTAssertFalse(app.buttons["Space"].exists, "Choosing a destination should collapse the sidebar")
        tapWhenReady(sidebarItem("Return to notebook"))
        snapshot("compact", "Page", showing: back)
    }
}
