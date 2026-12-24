import XCTest

/// Links and checkboxes of an imported PDF planner, tapped with a finger (KAN-163). The fixture's
/// first page links to its second and has a checkbox named Call Sam; `scripts/fixtures/make-linked-pdf.py`
/// writes it. The simulator has no Apple Pencil: that the Pencil only writes is checked on an iPad.
final class TapAreaTests: WorkspaceTestCase {
    private func launchPlanner() throws {
        let name = "linked-two-pages"
        let fixture = try XCTUnwrap(Bundle(for: TapAreaTests.self).url(forResource: name, withExtension: "pdf"),
                                    "The fixture is not in the test bundle")
        // The app cannot use the file picker here; its verification mode imports a file left in this folder.
        try Data(contentsOf: fixture).write(to: evidence.appendingPathComponent("\(name).pdf"))
        launch(arguments: ["-GrimoireVerification", "-GrimoireImportPDF", "\(name).pdf"])
        let imported = NSPredicate { _, _ in self.pagePosition.total == 2 }
        expectation(for: imported, evaluatedWith: nil)
        waitForExpectations(timeout: 20)
    }

    func test1630_FingerFollowsLinkAndTicksBox() throws {
        try launchPlanner()
        XCTAssertEqual(pagePosition.current, 1, "The planner does not open on its first page")

        let link = app.buttons["Go to Page 2"]
        XCTAssertTrue(link.waitForExistence(timeout: 10), "The PDF's link is not on the page")
        capture("1630-planner")
        tapCenter(link)
        settle(1.5)
        XCTAssertEqual(pagePosition.current, 2, "A finger tap on the link did not open page 2")

        moreItem("Back to previous passage").tap()
        settle(1.5)
        XCTAssertEqual(pagePosition.current, 1, "Back did not return to the page with the link")

        let empty = app.buttons["Checkbox: Call Sam, not done"], ticked = app.buttons["Checkbox: Call Sam, done"]
        XCTAssertTrue(empty.waitForExistence(timeout: 5), "The PDF's checkbox is not on the page")
        tapCenter(empty)
        XCTAssertTrue(ticked.waitForExistence(timeout: 5), "A finger tap did not tick the box")
        capture("1630-ticked")
        undo.tap()
        XCTAssertTrue(empty.waitForExistence(timeout: 5), "Undo did not clear the tick")
        record("KAN-163 · Link followed, Back returned, box ticked and undone.")
    }

    func test1631_DrawACheckbox() throws {
        try launchPlanner()
        XCTAssertTrue(typeInCommandPalette("Tap areas"), "The command palette did not open")
        tapWhenReady(onScreenButton("Tap areas"))
        XCTAssertTrue(app.navigationBars["Tap areas"].waitForExistence(timeout: 10), "The editor did not open")

        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.6)))
        XCTAssertTrue(app.navigationBars["New area"].waitForExistence(timeout: 5), "Dragging did not start an area")
        app.segmentedControls.buttons["Checkbox"].tap()
        app.textFields["Label"].tap()
        app.textFields["Label"].typeText("Water plants")
        capture("1631-new-area")
        app.navigationBars["New area"].buttons["Save"].tap()
        settle()
        app.navigationBars["Tap areas"].buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Checkbox: Water plants, not done"].waitForExistence(timeout: 5), "The new box is not on the page")
        capture("1631-area-on-page")
    }
}
