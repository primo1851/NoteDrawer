import XCTest

/// KAN-132. Confirm each destination before saving its screenshot. A missing destination
/// fails the test and keeps the accessibility tree alongside the screenshot for diagnosis.
final class ScreenTourTests: WorkspaceTestCase {
    private var opened: [String] = []
    private var missing: [String] = []

    @discardableResult
    private func snapshot(_ tag: String, _ name: String, showing marker: XCUIElement) -> Bool {
        let exists = marker.waitForExistence(timeout: 6)
        let slug = name.lowercased().replacingOccurrences(of: " ", with: "-")
        settle(0.5)
        let visible = exists && marker.exists && !marker.frame.isEmpty && marker.frame.intersects(app.frame)
        capture("1701-\(tag)-\(visible ? "" : "missing-")\(slug)", hierarchy: !visible)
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
        let arguments = ["-grimoire.appearance", appearance, "-grimoire.shell.startsAtHome", "YES",
                         "-grimoire.shell.space", ""] + extra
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
