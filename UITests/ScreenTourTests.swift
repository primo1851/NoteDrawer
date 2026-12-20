import XCTest

/// E17 polish: a tour of every main screen, light and dark, portrait and landscape, kept as
/// screenshots to look over for clipped text, colours that do not suit dark mode, and controls
/// out of place. It checks little itself: each screen is recorded as opened or not.
final class ScreenTourTests: WorkspaceTestCase {
    /// More menu entries that open a screen or panel of their own.
    private let moreScreens = ["Page setup", "Links and backlinks", "Contents", "Moon calendar", "Correspondences",
                               "Actions", "Weekly review", "Tool controls", "Layers", "Command palette",
                               "Search notebooks", "Go to notebook or page"]

    // MARK: Helpers

    /// Closes a sheet, popover or menu: its Done, Close or Cancel button, then Escape, then a
    /// swipe down from the top of the sheet.
    private func closeScreen() {
        for name in ["Done", "Close", "Cancel", "Close colors"] {
            let button = onScreenButton(name)
            if button.exists && button.isHittable { button.tap(); settle(0.8); return }
        }
        dismissTransientUI()
        if isOnScreen("More") { return }
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        settle(1)
    }

    /// The bare page: the toolbar is showing and no floating panel is left open over it.
    private var onBarePage: Bool {
        isOnScreen("More") && isOnScreen("Library") && !isOnScreen("Close colors")
    }

    /// Back on the page with the toolbar, relaunching when a screen would not close.
    /// A Settings category: a row in the sidebar on a wide sheet, else an entry in the
    /// "Settings category" menu at the top (KAN-93: Help moved into Settings).
    private func settingsCategory(_ name: String) -> XCUIElement? {
        let row = onScreenButton(name)
        if row.waitForExistence(timeout: 2) { return row }
        let picker = app.buttons["Settings category"]
        guard picker.waitForExistence(timeout: 2) else { return nil }
        tapCenter(picker)
        settle(0.8)
        let entry = onScreenButton(name)
        return entry.waitForExistence(timeout: 3) ? entry : nil
    }

    private func backToPage(_ arguments: [String], orientation: UIDeviceOrientation) {
        for _ in 0..<3 where !onBarePage { closeScreen() }
        if !onBarePage {
            record("  - a screen would not close; relaunched")
            relaunch(orientation: orientation, arguments: arguments)
        }
    }

    private func tour(_ tag: String, appearance: String, orientation: UIDeviceOrientation, extra: [String] = []) {
        let arguments = ["-grimoire.appearance", appearance] + extra
        launch(orientation: orientation, arguments: arguments)
        var opened: [String] = []
        var missing: [String] = []

        capture("1701-\(tag)-page")

        tapCenter(inkColor)
        settle(1.2)
        capture("1701-\(tag)-colors")
        backToPage(arguments, orientation: orientation)

        if openPageMenu() { settle(0.6); capture("1701-\(tag)-pages"); opened.append("Pages") } else { missing.append("Pages") }
        backToPage(arguments, orientation: orientation)

        openMore()
        capture("1701-\(tag)-more")
        backToPage(arguments, orientation: orientation)

        for name in moreScreens {
            var item = moreItem(name)
            // A screen still closing can swallow the tap on More, so every other item went
            // missing (KAN-93): close what is left, wait, and try once more.
            if !item.exists {
                record("  - \(tag): \(name) not found at first; trying again")
                backToPage(arguments, orientation: orientation)
                settle(1.5)
                item = moreItem(name)
            }
            guard item.exists else {
                record("  - \(tag): \(name) not found in More")
                missing.append(name)
                backToPage(arguments, orientation: orientation)
                continue
            }
            record("  - \(tag): opening \(name)")
            if item.isHittable { item.tap() } else { tapCenter(item) }
            settle(1.5)
            let slug = name.lowercased().replacingOccurrences(of: " ", with: "-")
            capture("1701-\(tag)-\(slug)")
            opened.append(name)
            backToPage(arguments, orientation: orientation)
        }

        library.tap()
        settle(1.5)
        capture("1701-\(tag)-library")
        let settings = onScreenButton("Settings")
        if settings.waitForExistence(timeout: 5) {
            tapCenter(settings)
            settle(1.5)
            capture("1701-\(tag)-settings")
            opened.append("Settings")
            if let help = settingsCategory("Help") {
                tapCenter(help)
                settle(1)
                capture("1701-\(tag)-help")
                opened.append("Help")
            } else {
                missing.append("Help")
            }
            let done = app.navigationBars["Settings"].buttons["Done"]
            if done.exists { done.tap(); settle(1) }
        } else {
            missing.append("Settings")
        }
        let back = onScreenButton("Return to notebook")
        if back.exists { tapCenter(back); settle(1) }

        record("- 1701 tour \(tag): opened \(opened.count) screens" + (missing.isEmpty ? "" : "; could not open \(missing.joined(separator: ", "))"))
    }

    // MARK: Tests

    func test1701_TourLightPortrait() throws {
        tour("light-portrait", appearance: "Light", orientation: .portrait)
    }

    func test1701_TourDarkPortrait() throws {
        tour("dark-portrait", appearance: "Dark", orientation: .portrait)
    }

    func test1701_TourLightLandscape() throws {
        tour("light-landscape", appearance: "Light", orientation: .landscapeLeft)
    }

    /// The tour at Accessibility XL text (KAN-5): the main controls stay reachable and the
    /// screenshots show what grows and what clips.
    func test1702_TourLargeText() throws {
        let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        launch(orientation: .portrait, arguments: ["-grimoire.appearance", "Light"] + largeText)
        XCTAssertTrue(library.waitForExistence(timeout: 10) && library.isHittable, "Library can't be reached at large text")
        XCTAssertTrue(pen.isHittable, "The pen can't be reached at large text")
        XCTAssertTrue(pages.isHittable, "Pages can't be reached at large text")
        tour("large-text", appearance: "Light", orientation: .portrait, extra: largeText)
    }
}
