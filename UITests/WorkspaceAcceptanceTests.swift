import XCTest

/// Simulator checks for the unified workspace stories.
///
/// Test names carry the backlog issue they support. Results are supplemental
/// evidence: Pencil input, Split View and VoiceOver traversal still need an iPad.
/// Assertions are relative to the state at the start of each test because the
/// simulator keeps app data between tests.
final class WorkspaceAcceptanceTests: WorkspaceTestCase {

    // MARK: GRI-101 · Baseline tap counts

    func test101_TapCountsInPortraitAndLandscape() throws {
        record("### GRI-101 · Taps from the writing page")
        record("| Orientation | Open color | Enter sampling | Add page |")
        record("|---|---|---|---|")
        for (name, orientation) in [("Portrait", UIDeviceOrientation.portrait), ("Landscape", .landscapeLeft)] {
            launch(orientation: orientation)
            capture("101-\(name.lowercased())-toolbar", hierarchy: true)

            inkColor.tap()
            let openColor = app.buttons["Sample page color"].waitForExistence(timeout: 5) ? "1" : "not reached"
            var sampling = "not reached"
            if app.buttons["Sample page color"].exists {
                app.buttons["Sample page color"].tap()
                if app.staticTexts["Tap the page to sample a color"].waitForExistence(timeout: 5) { sampling = "2" }
                if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap(); settle() }
            }

            let before = pagePosition.total
            addPage.tap()
            settle()
            let added = pagePosition.total == before + 1 ? "1" : "not reached"
            record("| \(name) | \(openColor) | \(sampling) | \(added) |")

            XCTAssertEqual(openColor, "1", "\(name): color should open in one tap")
            XCTAssertEqual(sampling, "2", "\(name): sampling should start in two taps")
            XCTAssertEqual(added, "1", "\(name): Add page should take one tap")
            app.terminate()
        }
        record("")
    }

    // MARK: GRI-103 · One workspace

    func test103_ToolSwitchingKeepsPageAndToolbar() throws {
        launch()
        let position = pagePosition
        let toolbar = coreControls.map { ($0.0, $0.1.frame) }
        let page = pageSnapshot()

        for tool in [eraser, pen, eraser, pen] {
            tool.tap()
            settle()
        }
        XCTAssertTrue(pen.isSelected, "Pen should be selected after switching back")
        XCTAssertFalse(app.alerts.firstMatch.exists, "Switching tools should not raise an alert")
        XCTAssertEqual(pagePosition.current, position.current, "Switching tools changed the page")
        XCTAssertEqual(pagePosition.total, position.total, "Switching tools changed the page count")
        for (name, frame) in toolbar {
            let now = coreControls.first { $0.0 == name }!.1.frame
            XCTAssertEqual(now.minX, frame.minX, accuracy: 1, "\(name) moved when switching tools")
        }
        let change = pageSnapshot().changedFraction(from: page)
        record("GRI-103 · Page area change after four tool switches: \(String(format: "%.2f", change * 100))% of sampled points.")
        XCTAssertLessThan(change, 0.01, "The page moved or redrew when switching tools")
        capture("103-after-tool-switches")
    }

    func test103_FingerGesturesLeaveNoInk() throws {
        launch()
        let position = pagePosition
        let page = pageSnapshot()

        pageCoordinate(0.3, 0.3).tap()
        pageCoordinate(0.3, 0.4).press(forDuration: 0.1, thenDragTo: pageCoordinate(0.7, 0.6))
        pageCoordinate(0.5, 0.5).press(forDuration: 0.6)
        settle(1.5)

        let change = pageSnapshot().changedFraction(from: page)
        record("GRI-103 · Page change after a finger tap, drag and long press: \(String(format: "%.2f", change * 100))%.")
        XCTAssertLessThan(change, 0.01, "Finger input changed the page; it should not lay ink")
        XCTAssertEqual(pagePosition.current, position.current)
        XCTAssertTrue(library.exists, "Finger input hid the toolbar")
        capture("103-after-finger-input")
    }

    // MARK: GRI-104 · Visible ink swatch

    func test104_SwatchVisibleWithEachToolAndOrientation() throws {
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            launch(orientation: orientation)
            for (name, tool) in [("Pen", pen), ("Eraser", eraser), ("Pen", pen)] {
                tool.tap()
                settle()
                assertTouchTarget("Ink color with \(name)", inkColor)
                XCTAssertTrue(inkHex.hasPrefix("#") && inkHex.count == 7, "Ink color value should be a hex color, got \(inkHex)")
            }
            app.terminate()
        }
    }

    func test104_CoreControlsReachableWithLargeText() throws {
        let sizes = ["UICTContentSizeCategoryAccessibilityM", "UICTContentSizeCategoryAccessibilityXXXL"]
        for size in sizes {
            for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
                launch(orientation: orientation, arguments: ["-UIPreferredContentSizeCategoryName", size])
                let label = size.replacingOccurrences(of: "UICTContentSizeCategory", with: "")
                capture("104-large-text-\(label)-\(name)", hierarchy: true)
                var missing: [String] = []
                for (control, element) in coreControls where !(element.exists && (element.isHittable || control == "Pages")) {
                    missing.append(control)
                }
                for (control, element) in coreControls {
                    assertTouchTarget("\(control) at \(label) \(name)", element, requireHittable: control != "Pages")
                }
                let menuOpens = openPageMenu()
                if !menuOpens { missing.append("Pages menu") }
                XCTAssertTrue(menuOpens, "The page counter did not open its menu at \(label) \(name)")
                record("GRI-104 · \(label), \(name): " + (missing.isEmpty ? "all core controls reachable; page menu opens." : "unreachable: \(missing.joined(separator: ", "))."))
                app.terminate()
            }
        }
    }

    func test104_DarkAppearanceKeepsSwatch() throws {
        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            launch(orientation: orientation, arguments: ["-grimoire.appearance", "Dark"])
            capture("104-dark-\(name)")
            assertTouchTarget("Ink color in dark appearance", inkColor)
            app.terminate()
        }
    }

    // MARK: GRI-105 · Color panel and eyedropper

    func test105_ColorPanelFirstView() throws {
        launch()
        inkColor.tap()
        XCTAssertTrue(app.buttons["Sample page color"].waitForExistence(timeout: 5), "Eyedropper missing from the first color view")
        XCTAssertTrue(app.staticTexts["Recent colors"].exists, "Recent colors missing from the first color view")
        XCTAssertTrue(app.buttons["Palettes"].exists || app.segmentedControls.buttons["Palettes"].exists,
                      "Palettes missing from the color panel")
        capture("105-color-panel", hierarchy: true)
        for control in ["Sample page color", "Close colors"] { assertTouchTarget(control, app.buttons[control]) }
    }

    func test105_PickSwatchUpdatesInk() throws {
        launch()
        inkColor.tap()
        let swatch = app.buttons["#B93D42"].firstMatch
        XCTAssertTrue(swatch.waitForExistence(timeout: 5), "Starter palette swatch #B93D42 not found")
        swatch.tap()
        settle()
        XCTAssertEqual(inkHex, "#B93D42", "Choosing a swatch should update the toolbar swatch")
        dismissTransientUI()
        relaunch()
        record("GRI-105 · Ink after choosing #B93D42 and relaunching: \(inkHex).")
        resetInk()
    }

    func test105_SamplingCancelKeepsInk() throws {
        launch()
        let before = inkHex
        inkColor.tap()
        app.buttons["Sample page color"].tap()
        XCTAssertTrue(app.staticTexts["Tap the page to sample a color"].waitForExistence(timeout: 5), "No sampling prompt")
        capture("105-sampling-prompt")
        assertTouchTarget("Cancel sampling", app.buttons["Cancel"])
        app.buttons["Cancel"].tap()
        settle()
        XCTAssertFalse(app.staticTexts["Tap the page to sample a color"].exists, "Sampling prompt stayed after Cancel")
        XCTAssertEqual(inkHex, before, "Cancel changed the ink color")
    }

    func test105_SamplingThePageUpdatesInkWithoutMarks() throws {
        launch()
        inkColor.tap()
        XCTAssertTrue(app.buttons["#000000"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["#000000"].firstMatch.tap()
        dismissTransientUI()
        XCTAssertEqual(inkHex, "#000000")
        let position = pagePosition

        inkColor.tap()
        app.buttons["Sample page color"].tap()
        XCTAssertTrue(app.staticTexts["Tap the page to sample a color"].waitForExistence(timeout: 5))
        let page = pageSnapshot()
        pageCoordinate(0.5, 0.5).tap()
        settle(1.5)

        let sampled = inkHex
        record("GRI-105 · Sampled blank paper at the page center: \(sampled).")
        XCTAssertNotEqual(sampled, "#000000", "Sampling the paper did not change the ink")
        XCTAssertTrue(paperLike(sampled), "Sampled color \(sampled) does not look like warm paper")
        XCTAssertFalse(app.staticTexts["Tap the page to sample a color"].exists, "Sampling did not end after one tap")
        XCTAssertLessThan(pageSnapshot().changedFraction(from: page), 0.01, "Sampling changed the page")
        XCTAssertEqual(pagePosition.current, position.current, "Sampling moved to another page")
        capture("105-after-sampling")
        resetInk()
    }

    // MARK: GRI-301 · Page actions

    func test301_AddPageIsOneTapAndPersists() throws {
        launch()
        let before = pagePosition.total
        addPage.tap()
        settle()
        XCTAssertEqual(pagePosition.total, before + 1, "Add page did not add one page")
        XCTAssertEqual(pagePosition.current, before + 1, "Add page should open the new last page")
        relaunch()
        record("GRI-301 · Pages before, after Add page, and after relaunch: \(before), \(before + 1), \(pagePosition.total).")
        XCTAssertEqual(pagePosition.total, before + 1, "The added page did not survive relaunch")
    }

    func test301_CounterOpensPageChoices() throws {
        launch()
        let expected = ["Page thumbnails", "Notebook outline", "Page setup", "Edit guides"]
        XCTAssertTrue(openPageMenu(), "Page menu did not open")
        capture("301-page-menu", hierarchy: true)
        for item in expected { XCTAssertTrue(app.buttons[item].exists, "Page menu is missing \(item)") }
        XCTAssertTrue(app.buttons["Show guides"].exists || app.buttons["Hide guides"].exists, "Page menu has no guides toggle")

        XCTExpectFailure("GRI-301: Pin Guides and Writing Zoom are not in the Beta 39.30 page menu") {
            XCTAssertTrue(button(startingWith: "Pin").exists, "No Pin Guides item")
            XCTAssertTrue(app.buttons["Writing zoom"].exists, "No Writing zoom item")
        }
        dismissTransientUI()
    }

    func test301_GuidesToggleAndPersist() throws {
        launch()
        XCTAssertTrue(openPageMenu(), "Page menu did not open")
        let showing = app.buttons["Hide guides"].exists
        app.buttons[showing ? "Hide guides" : "Show guides"].tap()
        settle()
        capture("301-guides-toggled")

        relaunch()
        XCTAssertTrue(openPageMenu(), "Page menu did not open after relaunch")
        let expected = showing ? "Show guides" : "Hide guides"
        XCTAssertTrue(app.buttons[expected].exists, "Guide visibility did not survive relaunch")
        record("GRI-301 · Guides were \(showing ? "shown" : "hidden"); after toggling and relaunch the menu offers \(expected).")
        app.buttons[expected].tap()
        settle()
    }

    // MARK: GRI-303 · Fit and Page only

    func test303_DoubleTapZoomsAndReturnsToFit() throws {
        launch()
        let fitted = pageSnapshot()
        pageCoordinate(0.5, 0.5).doubleTap()
        settle(1.5)
        let zoomed = pageSnapshot().changedFraction(from: fitted)
        capture("303-after-first-double-tap")
        pageCoordinate(0.5, 0.5).doubleTap()
        settle(1.5)
        let restored = pageSnapshot().changedFraction(from: fitted)
        capture("303-after-second-double-tap")
        record("GRI-303 · Page change after one finger double-tap: \(String(format: "%.1f", zoomed * 100))%; after a second: \(String(format: "%.1f", restored * 100))%.")
        XCTAssertGreaterThan(zoomed, 0.02, "Finger double-tap on a fitted page did not change the zoom")
        XCTAssertLessThan(restored, 0.02, "A second finger double-tap did not return the page to fit")
        XCTAssertTrue(library.exists, "Double-tap hid the toolbar")
    }

    func test303_PageOnlyHidesToolbarAndKeepsPage() throws {
        launch()
        let position = pagePosition
        more.tap()
        let pageOnly = button(startingWith: "Page only")
        XCTAssertTrue(pageOnly.waitForExistence(timeout: 5), "More has no Page only item")
        capture("303-more-menu", hierarchy: true)
        pageOnly.tap()
        settle()
        if app.alerts.buttons["Continue"].exists {
            capture("303-first-use-hint")
            record("GRI-303 · First-use hint: \(app.alerts.firstMatch.label).")
            app.alerts.buttons["Continue"].tap()
            settle()
        }
        XCTAssertFalse(library.exists, "Page only should hide the toolbar")
        XCTAssertFalse(inkColor.exists, "Page only should hide the ink swatch")
        capture("303-page-only", hierarchy: true)

        // A finger drag in Page only should neither draw nor leave Page only.
        let before = PixelGrid(screenshot: XCUIScreen.main.screenshot().image,
                               region: app.windows.firstMatch.frame, window: app.windows.firstMatch.frame)
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4))
            .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)))
        settle()
        let after = PixelGrid(screenshot: XCUIScreen.main.screenshot().image,
                              region: app.windows.firstMatch.frame, window: app.windows.firstMatch.frame)
        XCTAssertLessThan(after.changedFraction(from: before), 0.01, "A finger drag changed the page in Page only")
        XCTAssertFalse(library.exists, "A finger drag left Page only")

        // The two-finger hold and VoiceOver escape cannot be driven from XCUITest.
        // A hardware Escape key is tried; restoring the toolbar is otherwise a device check.
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        settle()
        let escaped = library.exists
        record("GRI-303 · Toolbar restored by hardware Escape: \(escaped ? "yes" : "no; two-finger hold and VoiceOver escape remain device checks").")

        relaunch()
        XCTAssertTrue(library.exists, "Relaunch should show the toolbar")
        XCTAssertEqual(pagePosition.current, position.current, "Page only or relaunch changed the page")
    }

    // MARK: Helpers

    private func resetInk() {
        if !inkColor.exists { relaunch() }
        inkColor.tap()
        let swatch = app.buttons["#24202A"].exists ? app.buttons["#24202A"].firstMatch : app.buttons["#000000"].firstMatch
        if swatch.waitForExistence(timeout: 3) { swatch.tap() }
        dismissTransientUI()
    }

    private func paperLike(_ hex: String) -> Bool {
        guard hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return false }
        let r = Int(value >> 16 & 255), g = Int(value >> 8 & 255), b = Int(value & 255)
        return r > 200 && g > 190 && b > 170 && r >= b
    }
}
