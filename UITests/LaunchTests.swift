import XCTest

/// Simulator smoke test for the native app target (GRI-502).
///
/// Launches Grimoire, checks it stays in the foreground through rotation and a
/// relaunch, and attaches screenshots plus the accessibility hierarchy so CI
/// runs leave visual evidence of the first screen in each orientation.
final class LaunchTests: XCTestCase {
    private let settle: TimeInterval = 3
    private let outputDirectory = URL(fileURLWithPath: "/tmp/grimoire-ui", isDirectory: true)

    override func setUpWithError() throws {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    func testLaunchRotateAndRelaunch() throws {
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60), "Grimoire did not reach the foreground")
        Thread.sleep(forTimeInterval: settle * 2)

        capture(app, named: "1-portrait")

        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: settle)
        XCTAssertEqual(app.state, .runningForeground, "Grimoire stopped after rotating to landscape")
        capture(app, named: "2-landscape")

        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60), "Grimoire did not relaunch")
        Thread.sleep(forTimeInterval: settle * 2)
        XCTAssertEqual(app.state, .runningForeground, "Grimoire stopped after relaunch")
        capture(app, named: "3-relaunch-portrait")
    }

    private func capture(_ app: XCUIApplication, named name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let image = XCTAttachment(screenshot: screenshot)
        image.name = name
        image.lifetime = .keepAlways
        add(image)
        try? screenshot.pngRepresentation.write(to: outputDirectory.appendingPathComponent("\(name).png"))

        let tree = app.debugDescription
        let hierarchy = XCTAttachment(string: tree)
        hierarchy.name = "\(name)-hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        try? tree.write(to: outputDirectory.appendingPathComponent("\(name)-hierarchy.txt"), atomically: true, encoding: .utf8)
    }
}
