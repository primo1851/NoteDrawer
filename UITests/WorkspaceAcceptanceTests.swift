import XCTest
import UIKit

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
        // Without the floating tools: touching and holding the page picks its color, so the ink there changes.
        let page = pageSnapshot(top: 0.88)
        capture("103-before-finger-input")
        let couldUndo = undo.isEnabled

        pageCoordinate(0.3, 0.3).tap()
        pageCoordinate(0.3, 0.4).press(forDuration: 0.1, thenDragTo: pageCoordinate(0.7, 0.6))
        pageCoordinate(0.5, 0.5).press(forDuration: 0.6)
        settle(1.5)

        let change = pageSnapshot(top: 0.88).changedFraction(from: page)
        record("GRI-103 · Page change after a finger tap, drag and long press: \(String(format: "%.2f", change * 100))%.")
        XCTAssertLessThan(change, 0.01, "Finger input changed the page; it should not lay ink")
        XCTAssertEqual(undo.isEnabled, couldUndo, "Finger input left a change to undo")
        XCTAssertEqual(pagePosition.current, position.current)
        XCTAssertTrue(back.exists, "Finger input hid the toolbar")
        capture("103-after-finger-input")
    }

    // MARK: GRI-104 · Visible ink swatch

    func test104_SwatchVisibleWithEachToolAndOrientation() throws {
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            launch(orientation: orientation)
            for (name, tool) in [("Pen", pen), ("Eraser", eraser), ("Pen", pen)] {
                if name == "Pen" { choosePen() } else { tool.tap(); settle() }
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
                // Menus (the page counter and More) read as not hittable to XCUITest; they are
                // opened by position elsewhere in these tests.
                let menus: Set<String> = ["Pages", "More"]
                for (control, element) in coreControls where !(element.exists && (element.isHittable || menus.contains(control))) {
                    missing.append(control)
                }
                for (control, element) in coreControls {
                    assertTouchTarget("\(control) at \(label) \(name)", element, requireHittable: !menus.contains(control))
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

    /// A swatch of the starter palette, below the colour wheel: the panel scrolls it into view,
    /// since swatches out of view are left out of the accessibility tree.
    private func starterSwatch(_ hex: String) -> XCUIElement {
        let swatch = app.buttons[hex].firstMatch
        let panel = app.scrollViews.containing(NSPredicate(format: "label == 'Color wheel'")).firstMatch
        var tries = 0
        while !(swatch.exists && swatch.isHittable) && tries < 4 {
            guard panel.exists else { break }
            // Along the left edge, beside the wheel and above the brightness slider.
            panel.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.55))
                .press(forDuration: 0.1, thenDragTo: panel.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.02)),
                       withVelocity: .slow, thenHoldForDuration: 0.2)
            settle(0.5)
            tries += 1
        }
        if !swatch.exists { capture("105-swatch-not-found-\(hex.dropFirst())", hierarchy: true) }
        return swatch
    }

    func test105_ColorPanelFirstView() throws {
        launch()
        inkColor.tap()
        XCTAssertTrue(app.buttons["Sample page color"].waitForExistence(timeout: 5), "Eyedropper missing from the first color view")
        XCTAssertTrue(app.staticTexts["Recent"].exists, "Recent colors missing from the first color view")
        XCTAssertTrue(app.buttons["Palettes"].exists || app.segmentedControls.buttons["Palettes"].exists,
                      "Palettes missing from the color panel")
        capture("105-color-panel", hierarchy: true)
        for control in ["Sample page color", "Close colors"] { assertTouchTarget(control, app.buttons[control]) }
    }

    func test105_PickSwatchUpdatesInk() throws {
        launch()
        inkColor.tap()
        let swatch = starterSwatch("#B93D42")
        XCTAssertTrue(swatch.waitForExistence(timeout: 5), "Starter palette swatch #B93D42 not found")
        swatch.tap()
        settle()
        XCTAssertEqual(inkHex, "#B93D42", "Choosing a swatch should update the toolbar swatch")
        dismissTransientUI()
        relaunch()
        record("GRI-105, GRI-601 · Ink after choosing #B93D42 and relaunching: \(inkHex).")
        XCTAssertEqual(inkHex, "#B93D42", "The chosen ink did not survive relaunch")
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
        let black = starterSwatch("#000000")
        XCTAssertTrue(black.waitForExistence(timeout: 5))
        black.tap()
        dismissTransientUI()
        XCTAssertEqual(inkHex, "#000000")
        let position = pagePosition

        inkColor.tap()
        app.buttons["Sample page color"].tap()
        XCTAssertTrue(app.staticTexts["Tap the page to sample a color"].waitForExistence(timeout: 5))
        let page = pageSnapshot(top: 0.85)
        pageCoordinate(0.5, 0.5).tap()
        settle(1.5)

        let sampled = inkHex
        record("GRI-105 · Sampled blank paper at the page center: \(sampled).")
        XCTAssertNotEqual(sampled, "#000000", "Sampling the paper did not change the ink")
        XCTAssertTrue(paperLike(sampled), "Sampled color \(sampled) does not look like warm paper")
        XCTAssertFalse(app.staticTexts["Tap the page to sample a color"].exists, "Sampling did not end after one tap")
        // The floating tools at the foot of the page gain the sampled colour; the page above
        // them must not change.
        XCTAssertLessThan(pageSnapshot(top: 0.85).changedFraction(from: page), 0.01, "Sampling changed the page")
        XCTAssertEqual(pagePosition.current, position.current, "Sampling moved to another page")
        capture("105-after-sampling")
        resetInk()
    }

    // MARK: GRI-601 · Resume tools

    func test601_EraserResumesAfterRelaunch() throws {
        launch()
        if !eraser.isSelected { eraser.tap(); settle() }
        XCTAssertTrue(eraser.isSelected, "Eraser did not become active")
        relaunch()
        XCTAssertTrue(eraser.isSelected, "The eraser was not restored after relaunch")
        XCTAssertFalse(pen.isSelected, "Pen and eraser both report selected")
        capture("601-eraser-restored")
        pen.tap()
        settle()
        XCTAssertFalse(eraser.isSelected)
        relaunch()
        XCTAssertFalse(eraser.isSelected, "Switching back to the pen was not remembered")
        record("GRI-601 · Eraser and pen each survive relaunch.")
    }

    func test601_PassageResumesAfterRelaunch() throws {
        launch()
        let fitted = pageSnapshot()
        pageCoordinate(0.5, 0.3).doubleTap()
        settle(2)
        let zoomed = pageSnapshot()
        let zoomChange = zoomed.changedFraction(from: fitted)
        XCTAssertGreaterThan(zoomChange, 0.02, "Double-tap did not zoom, so resume could not be tested")
        capture("601-before-relaunch")

        relaunch()
        settle(1.5)
        let resumed = pageSnapshot()
        let drift = resumed.changedFraction(from: zoomed)
        capture("601-after-relaunch")
        XCTAssertLessThan(drift, 0.02, "The zoomed passage was not restored after relaunch")

        // Back to whole-page fit; the next launch should open fitted.
        pageCoordinate(0.5, 0.5).doubleTap()
        settle(1)
        if pageSnapshot().changedFraction(from: fitted) > 0.02 { pageCoordinate(0.5, 0.5).doubleTap() }
        settle(2)
        relaunch()
        settle(1.5)
        let reopened = pageSnapshot().changedFraction(from: fitted)
        record("GRI-601 · Passage: zoom changed \(String(format: "%.1f", zoomChange * 100))% of the page; after relaunch it differed by \(String(format: "%.1f", drift * 100))%; after returning to fit and relaunching, \(String(format: "%.1f", reopened * 100))% from fitted.")
        XCTAssertLessThan(reopened, 0.02, "Returning to fit was not remembered")
    }

    /// Exercise a disposable copy, leaving the original notebook and its cover untouched.
    func testLibraryCoverPreviewAndPersistence() throws {
        launch(orientation: .landscapeLeft)
        openLibraryScreen()
        let first = app.buttons.matching(identifier: "Notebook actions").firstMatch
        guard first.waitForExistence(timeout: 5), let name = first.value as? String else {
            return XCTFail("Expected a notebook on the shelf")
        }
        var copy: XCUIElement {
            app.buttons.matching(NSPredicate(format: "label == 'Notebook actions' AND value == %@", name + " copy")).firstMatch
        }
        guard !copy.exists else { throw XCTSkip("A copy with this title already exists") }
        first.tap()
        tapWhenReady(app.buttons["Duplicate"])
        guard copy.waitForExistence(timeout: 6) else { return XCTFail("No duplicate on shelf") }

        func design() {
            copy.tap()
            tapWhenReady(app.buttons["Design cover"])
            XCTAssertTrue(app.navigationBars["Design cover"].waitForExistence(timeout: 5))
        }
        func finish(_ action: String) {
            tapWhenReady(app.navigationBars["Design cover"].buttons[action])
            settle()
        }

        design()
        tapWhenReady(app.buttons["Spiral"])
        XCTAssertTrue(app.buttons["Spiral"].isSelected)
        finish("Cancel")
        design()
        XCTAssertTrue(app.buttons["Sewn"].isSelected, "Cancel changed the stored binding")
        tapWhenReady(app.buttons["Lagoon"])
        tapWhenReady(app.buttons["Kraft"])
        tapWhenReady(app.buttons["Spiral"])
        capture("library-cover-preview")
        finish("Save")
        relaunch(orientation: .portrait)
        openLibraryScreen()
        design()
        for choice in ["Lagoon", "Kraft", "Spiral"] {
            XCTAssertTrue(app.buttons[choice].isSelected, "Lost \(choice) across relaunch")
        }
        finish("Cancel")
        copy.tap()
        tapWhenReady(app.buttons["Move to Recently Deleted"])
        XCTAssertTrue(waitOnScreen("Undo", timeout: 5))
    }

    func test601_LibraryRenamesAndDuplicates() throws {
        launch()
        openLibraryScreen()
        let actions = app.buttons.matching(identifier: "Notebook actions")
        XCTAssertTrue(actions.firstMatch.waitForExistence(timeout: 5), "The Library shows no notebook actions")
        let original = actions.firstMatch.value as? String ?? ""
        XCTAssertFalse(original.isEmpty, "Notebook actions do not name their notebook")
        let renamed = "Rename check \(Int.random(in: 1000...9999))"

        func menu(for title: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label == 'Notebook actions' AND value == %@", title)).firstMatch
        }
        func rename(_ from: String, to name: String) {
            menu(for: from).tap()
            app.buttons["Rename"].tap()
            let field = app.alerts["Rename notebook"].textFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 5), "Rename did not ask for a name")
            // The alert focuses its field with the cursor after the current name.
            if (field.value(forKey: "hasKeyboardFocus") as? Bool) != true {
                field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
            }
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: from.count + 4) + name)
            app.alerts["Rename notebook"].buttons["Rename"].tap()
            settle()
        }

        rename(original, to: renamed)
        XCTAssertTrue(menu(for: renamed).waitForExistence(timeout: 5), "The Library did not show the new name")
        XCTAssertFalse(menu(for: original).exists, "The old name is still listed")
        capture("601-library-renamed")

        menu(for: renamed).tap()
        app.buttons["Duplicate"].tap()
        let copy = menu(for: renamed + " copy")
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "Duplicate did not add an independent copy")
        XCTAssertTrue(menu(for: renamed).exists, "Duplicate replaced the original")
        let count = actions.count
        capture("601-library-duplicated")

        // Survives relaunch, then tidy up: trash the copy and restore the original name.
        relaunch()
        openLibraryScreen()
        XCTAssertTrue(menu(for: renamed + " copy").waitForExistence(timeout: 5), "The copy did not survive relaunch")
        XCTAssertTrue(menu(for: renamed).exists, "The rename did not survive relaunch")
        menu(for: renamed + " copy").tap()
        app.buttons["Move to Recently Deleted"].tap()
        // Trashing happens at once and offers Undo instead of asking first.
        XCTAssertTrue(waitOnScreen("Undo", timeout: 5), "No Undo after moving to Recently Deleted")
        settle()
        XCTAssertFalse(menu(for: renamed + " copy").exists, "The copy was not moved to Recently Deleted")
        XCTAssertEqual(actions.count, count - 1)
        rename(renamed, to: original)
        XCTAssertTrue(menu(for: original).waitForExistence(timeout: 5))
        record("GRI-601 · Library: Rename and Duplicate from Notebook actions; both survive relaunch; the copy moves to Recently Deleted on its own, with Undo.")
    }

    // MARK: GRI-1202 · First run

    func test1202_WelcomeCardOnFirstRun() throws {
        launch(arguments: ["-grimoire.welcome.seen", "NO"])
        let heading = app.staticTexts["Welcome to Grimoire"]
        XCTAssertTrue(heading.waitForExistence(timeout: 5), "No first-run guidance")
        assertTouchTarget("Got it", app.buttons["Got it"])
        XCTAssertTrue(pages.isHittable || app.buttons["Pages"].exists, "The card blocked the toolbar")
        capture("1202-welcome")
        record("GRI-1202 · First run shows a dismissible welcome card over the page corner; the toolbar stays usable.")
    }

    // MARK: GRI-1104 · Accessibility

    func test1104_ButtonsHaveReadableLabels() throws {
        launch()
        var findings = unlabeledButtons("Workspace")
        if openPageMenu() { findings += unlabeledButtons("Page menu"); dismissTransientUI() }
        for section in ["Notebook panel", "View panel", "Knowledge panel"] {
            let item = moreItem(section)
            if item.waitForExistence(timeout: 5) {
                if item.isHittable { item.tap() } else { tapCenter(item) }
                settle()
                findings += unlabeledButtons("More · \(section)")
                if app.buttons["Close actions"].exists { app.buttons["Close actions"].tap() } else { dismissTransientUI() }
                settle()
            }
        }
        inkColor.tap()
        settle()
        findings += unlabeledButtons("Colors")
        dismissTransientUI()
        openLibraryScreen()
        if app.buttons.matching(identifier: "Notebook actions").firstMatch.waitForExistence(timeout: 5) {
            findings += unlabeledButtons("Library")
        }
        capture("1104-library", hierarchy: findings.isEmpty == false)
        record("GRI-1104 · Unlabeled buttons: \(findings.isEmpty ? "none" : findings.joined(separator: "; "))")
        XCTAssertTrue(findings.isEmpty, "Buttons without a readable VoiceOver label: \(findings.joined(separator: "; "))")
    }

    // MARK: KAN-129 · One-level menus

    /// More is one level: its tools show without opening a group, and the Grimoire and Work
    /// places live in the sidebar instead. The notebook title menu holds the notebook's items.
    func testMoreIsOneLevel() throws {
        launch()
        openMore()
        for name in ["Tool controls", "Page setup", "Page only", "Layers"] {
            XCTAssertTrue(onScreenButton(name).waitForExistence(timeout: 4), "More shows \(name) without a submenu")
        }
        for group in ["Grimoire", "Work", "Notebook"] {
            XCTAssertFalse(onScreenButton(group).exists, "More still has a \(group) group")
        }
        capture("129-more-one-level")
        closeMenu(showing: "Tool controls")
        openNotebookMenu()
        for name in ["Notebook outline", "Export notebook", "Replay page"] {
            XCTAssertTrue(menuItem(name).exists, "The notebook title menu has \(name)")
        }
        capture("129-notebook-menu")
        closeMenu(showing: "Notebook outline")
    }

    // MARK: KAN-129 · Key commands (KAN-92)

    /// Shortcuts are real key commands: no zero-size buttons left in the accessibility tree,
    /// ⌘K and ⌘P open the palette, and ⌘V in a text field pastes into the field, not the page.
    func testShortcutsAreRealKeyCommands() throws {
        launch()
        for name in ["Command palette", "Export", "Today's page", "Undo"] {
            let hidden = app.buttons.matching(identifier: name).allElementsBoundByIndex
                .filter { $0.exists && $0.frame.width == 0 && $0.frame.height == 0 }
            XCTAssertTrue(hidden.isEmpty, "A hidden \(name) shortcut button is still in the accessibility tree")
        }
        let field = app.textFields["Type a command"]
        app.typeKey("k", modifierFlags: .command)
        XCTAssertTrue(field.waitForExistence(timeout: 5), "⌘K did not open the command palette")
        UIPasteboard.general.string = "moon"
        field.tap()
        app.typeKey("v", modifierFlags: .command)
        settle()
        XCTAssertEqual(field.value as? String, "moon", "⌘V did not paste into the palette's field")
        let closedBy = pressEscape { !field.exists }
        record("KAN-91 · Command palette closed by: \(closedBy ?? "neither Escape nor ⌘.").")
        XCTAssertNotNil(closedBy, "Neither Escape nor ⌘. closed the palette")
        if field.exists { app.buttons["Close"].firstMatch.tap(); settle() }
        app.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(field.waitForExistence(timeout: 5), "⌘P did not open the command palette")
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        settle()
    }

    // MARK: GRI-603 · Layout

    func test603_LayoutChoiceSurvivesRelaunch() throws {
        launch()
        func openViewActions() {
            moreItem("View panel").tap()
            XCTAssertTrue(app.buttons["Two-page spread"].waitForExistence(timeout: 5), "View actions did not open")
        }
        openViewActions()
        XCTAssertTrue(app.buttons["Single page"].isSelected || app.buttons["Continuous scrolling"].isSelected,
                      "No page layout reports itself as selected")
        app.buttons["Two-page spread"].tap()
        settle(1.5)
        capture("603-spread")

        relaunch()
        settle(1.5)
        openViewActions()
        XCTAssertTrue(app.buttons["Two-page spread"].isSelected, "The spread layout was not restored after relaunch")
        XCTAssertFalse(app.buttons["Single page"].isSelected)
        assertTouchTarget("Close actions", app.buttons["Close actions"])
        app.buttons["Single page"].tap()
        settle()
        relaunch()
        openViewActions()
        XCTAssertTrue(app.buttons["Single page"].isSelected, "Returning to single page was not remembered")
        app.buttons["Close actions"].tap()
        record("GRI-603 · Layout: the chosen page layout is marked as selected and survives relaunch (spread, then single page).")
    }

    // MARK: GRI-203 · Tool controls

    func test203_ToolControlsOfferRailSide() throws {
        launch()
        moreItem("Tool controls").tap()
        XCTAssertTrue(app.navigationBars["Tool controls"].waitForExistence(timeout: 5), "Tool controls did not open")
        let rail = app.switches["Show painting controls on canvas"]
        XCTAssertTrue(rail.exists, "No painting controls toggle")
        let wasOn = (rail.value as? String) == "1"
        if !wasOn { rail.switches.firstMatch.exists ? rail.switches.firstMatch.tap() : rail.tap(); settle() }
        let right = app.segmentedControls.buttons["Right"]
        // The sheet opens at half height, with this row below the fold.
        for _ in 0..<3 where !(right.exists && right.isHittable) {
            let from = rail.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.2))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -220)))
            settle()
        }
        XCTAssertTrue(right.waitForExistence(timeout: 3), "No Left/Right choice for the painting controls")
        XCTAssertTrue(app.segmentedControls.buttons["Left"].exists)
        right.tap()
        settle()
        XCTAssertTrue(right.isSelected, "Right was not selected")
        capture("203-tool-controls", hierarchy: true)
        app.segmentedControls.buttons["Left"].tap()
        if !wasOn { rail.switches.firstMatch.exists ? rail.switches.firstMatch.tap() : rail.tap() }
        app.navigationBars["Tool controls"].buttons["Done"].tap()
        record("GRI-203 · Tool controls offer Left and Right placement for the painting controls.")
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

        XCTAssertTrue(button(startingWith: "Pin guides").exists || app.buttons["Unpin guides"].exists, "No Pin Guides item")
        XCTAssertTrue(app.buttons["Writing zoom"].exists, "No Writing zoom item")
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

    func test301_PinGuidesAddsToolbarShortcut() throws {
        launch()
        XCTAssertTrue(openPageMenu(), "Page menu did not open")
        if app.buttons["Unpin guides"].exists {
            app.buttons["Unpin guides"].tap(); settle()
            XCTAssertTrue(openPageMenu())
        }
        let toolbarGuides = app.buttons["Guides"]
        XCTAssertFalse(toolbarGuides.exists, "Guides shortcut shown before pinning")
        button(startingWith: "Pin guides").tap()
        settle()
        XCTAssertTrue(toolbarGuides.waitForExistence(timeout: 5), "Pinning did not add Guides to the toolbar")
        assertTouchTarget("Pinned Guides", toolbarGuides)
        capture("301-guides-pinned", hierarchy: true)

        let before = toolbarGuides.value as? String
        toolbarGuides.tap()
        settle()
        let after = toolbarGuides.value as? String
        XCTAssertNotEqual(before, after, "The Guides shortcut did not toggle guide visibility")
        XCTAssertTrue(["On", "Off"].contains(after ?? ""), "Guides shortcut should report On or Off, got \(after ?? "nil")")
        toolbarGuides.tap()
        settle()

        relaunch()
        XCTAssertTrue(toolbarGuides.waitForExistence(timeout: 5), "Pinned Guides did not survive relaunch")
        XCTAssertTrue(openPageMenu())
        XCTAssertTrue(app.buttons["Unpin guides"].exists, "Page menu should offer Unpin guides while pinned")
        app.buttons["Unpin guides"].tap()
        settle()
        XCTAssertFalse(toolbarGuides.exists, "Unpinning did not remove the Guides shortcut")
        record("GRI-301 · Guides pinned, toggled \(before ?? "?") → \(after ?? "?"), kept after relaunch, and unpinned.")
    }

    func test301_PageMenuOpensWritingZoom() throws {
        launch()
        XCTAssertTrue(openPageMenu())
        app.buttons["Writing zoom"].tap()
        settle(1.5)
        capture("301-writing-zoom")
        XCTAssertTrue(openPageMenu(), "Page menu did not open in Writing Zoom")
        XCTAssertTrue(app.buttons["Close writing zoom"].exists, "Page menu did not offer Close writing zoom")
        app.buttons["Close writing zoom"].tap()
        settle()
    }

    // MARK: GRI-302 · Outline and linked navigation

    func test302_OutlineIsNumberedAndReachesConnections() throws {
        launch()
        XCTAssertTrue(openPageMenu())
        app.buttons["Notebook outline"].tap()
        XCTAssertTrue(app.navigationBars["Notebook outline"].waitForExistence(timeout: 5), "Outline did not open")
        XCTAssertTrue(button(startingWith: "Page 1,").exists, "Outline rows are not numbered")
        capture("302-outline", hierarchy: true)
        XCTAssertFalse(app.buttons["Back to previous passage"].exists, "Back offered before any link was followed")

        app.buttons["Connections"].tap()
        XCTAssertTrue(app.buttons["Graph"].waitForExistence(timeout: 5), "Outline has no Connections menu")
        app.buttons["Graph"].tap()
        XCTAssertTrue(app.navigationBars["Connections"].waitForExistence(timeout: 5), "Graph did not open from the outline")
        settle()
        capture("302-graph-from-outline")
        let graphTab = app.segmentedControls.buttons["Graph"]
        XCTAssertTrue(graphTab.exists && graphTab.isSelected, "Connections did not open on the Graph tab")
        app.navigationBars["Connections"].buttons["Done"].tap()
    }

    func test302_FollowLinkThenReturn() throws {
        launch()
        if pagePosition.total < 2 { addPage.tap(); settle() }
        let start = pagePosition.current

        moreItem("Links and backlinks").tap()
        XCTAssertTrue(app.navigationBars["Connections"].waitForExistence(timeout: 5), "Connections did not open")
        let candidate = button(startingWith: "Untitled notebook ·")
        XCTAssertTrue(candidate.waitForExistence(timeout: 5), "No other page to link to")
        let target = candidate.label
        candidate.tap()
        settle()
        capture("302-link-added", hierarchy: true)
        // The new outgoing link is listed before the remaining candidates.
        app.buttons.matching(NSPredicate(format: "label == %@", target)).firstMatch.tap()
        settle(1.5)
        if app.navigationBars["Connections"].exists { app.navigationBars["Connections"].buttons["Done"].tap(); settle() }

        let followed = pagePosition.current
        XCTAssertNotEqual(followed, start, "Following \(target) did not change the page")
        XCTAssertTrue(openPageMenu())
        let back = app.buttons["Back to previous passage"]
        XCTAssertTrue(back.exists, "Page menu does not offer Back to previous passage after following a link")
        back.tap()
        settle(1.5)
        record("GRI-302 · Followed \(target) from page \(start) to page \(followed); Back returned to page \(pagePosition.current).")
        XCTAssertEqual(pagePosition.current, start, "Back to previous passage did not return to the starting page")
        XCTAssertTrue(openPageMenu())
        XCTAssertFalse(app.buttons["Back to previous passage"].exists, "Back still offered after returning")
        dismissTransientUI()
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
        XCTAssertTrue(back.exists, "Double-tap hid the toolbar")
    }

    func test303_PageOnlyHidesToolbarAndKeepsPage() throws {
        launch()
        let position = pagePosition
        var pageOnly = moreItem("Page only", startingWith: true)
        // A hidden zero-size keyboard-shortcut button is also labelled Page only: wait for the menu row.
        let shown = Date().addingTimeInterval(5)
        while pageOnly.frame.width == 0 && Date() < shown {
            settle(0.3)
            pageOnly = button(startingWith: "Page only")
        }
        XCTAssertTrue(pageOnly.exists && pageOnly.frame.width > 0, "More has no Page only item")
        capture("303-more-menu", hierarchy: true)
        pageOnly.tap()
        settle()
        if app.alerts.buttons["Continue"].exists {
            capture("303-first-use-hint")
            record("GRI-303 · First-use hint: \(app.alerts.firstMatch.label).")
            app.alerts.buttons["Continue"].tap()
            settle()
        }
        XCTAssertFalse(isOnScreen("Back"), "Page only should hide the toolbar")
        XCTAssertFalse(isOnScreen("Ink color"), "Page only should hide the ink swatch")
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
        XCTAssertFalse(isOnScreen("Back"), "A finger drag left Page only")

        // The two-finger hold and VoiceOver escape cannot be driven from XCUITest; the
        // hardware Escape key, or ⌘. in its place, brings the toolbar back.
        let leftBy = pressEscape { isOnScreen("Back") }
        record("GRI-303 · Toolbar restored by: \(leftBy ?? "neither Escape nor ⌘.").")
        if leftBy == nil {
            // Tells apart "no key reaches the app" from "only Escape is lost": ⌃⌘F is the other way out.
            app.typeKey("f", modifierFlags: [.command, .control])
            settle()
            record("GRI-303 · Toolbar restored by ⌃⌘F after Escape failed: \(isOnScreen("Back") ? "yes" : "no").")
        }
        XCTAssertNotNil(leftBy, "Neither Escape nor ⌘. left Page only")

        relaunch()
        XCTAssertTrue(back.exists, "Relaunch should show the toolbar")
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
