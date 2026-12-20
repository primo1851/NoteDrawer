import XCTest

/// KAN-99: the simulator has no Apple Pencil, so the app's verification mode writes a set script
/// through the ink view's real Pencil path and measures the ink on screen. This test presses
/// "Run pen check", reads the report, then replays the page and exports its video.
final class PenVerificationTests: WorkspaceTestCase {
    func test2201_PenCheck() throws {
        launch(arguments: ["-GrimoireVerification", "-UIReduceMotionPreference", "NO"])
        choosePen()
        let run = app.buttons["verification.run"]
        XCTAssertTrue(run.waitForExistence(timeout: 10), "The pen check button did not appear")
        run.tap()
        let report = app.staticTexts["verification.report"]
        let finished = NSPredicate(format: "label BEGINSWITH 'PASS' OR label BEGINSWITH 'FAIL'")
        expectation(for: finished, evaluatedWith: report)
        waitForExpectations(timeout: 60)
        let text = report.label
        for line in text.split(separator: "\n") { record("pen check: \(line)") }
        capture("2201-pen-check")
        XCTAssertTrue(text.hasPrefix("PASS"), "Pen check failed:\n\(text)")

        // The page now holds timed strokes: replay it and export the video.
        let replay = moreItem("Replay page")
        tapWhenReady(replay)
        let export = app.buttons["Export video"]
        XCTAssertTrue(export.waitForExistence(timeout: 10), "Replay did not open")
        capture("2201-replay")
        export.tap()
        let share = app.buttons["Share video"]
        XCTAssertTrue(share.waitForExistence(timeout: 90), "The replay video did not finish exporting")
        record("replay: video exported")
        capture("2201-replay-exported")
    }
}
