import XCTest

/// Shared helpers for the workspace acceptance tests.
///
/// The simulator cannot produce Apple Pencil touches, and Grimoire draws only
/// with Pencil, so these tests cover toolbar, panel, page and finger-gesture
/// behavior. Each test writes evidence to /tmp/grimoire-ui for CI to collect.
class WorkspaceTestCase: XCTestCase {
    let evidence = URL(fileURLWithPath: "/tmp/grimoire-ui", isDirectory: true)
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: evidence, withIntermediateDirectories: true)
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        // A failed test prints what was on screen, since CI cannot fetch the screenshots.
        // Lines start with "** " so the CI log filter keeps them.
        if (testRun?.failureCount ?? 0) > 0, let app, app.state == .runningForeground {
            let lines = app.debugDescription.split(separator: "\n")
                .filter { $0.contains("label:") || $0.contains("Sheet") || $0.contains("Window") || $0.contains("Alert") }
            for line in lines.prefix(120) { print("** AX \(name): \(line.trimmingCharacters(in: .whitespaces).prefix(220))") }
        }
        app?.terminate()
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    // MARK: Launch

    @discardableResult
    func launch(orientation: UIDeviceOrientation = .portrait, arguments: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.orientation = orientation
        let app = XCUIApplication()
        // The first-run card covers part of the page; tests that need it pass "-grimoire.welcome.seen NO".
        // The where-I-stopped question (E19) would stop every trip to the Library; tests that
        // need it pass "-grimoire.stopnote.ask YES".
        let stopNote = arguments.contains("-grimoire.stopnote.ask") ? [] : ["-grimoire.stopnote.ask", "NO"]
        // Tests end the app with terminate(), which reads as an unclean close (KAN-76); its notice would cover the top bar.
        let session = arguments.contains("-grimoire.session.open") ? [] : ["-grimoire.session.open", "NO"]
        // The app opens on Home (KAN-129); tests start in the notebook unless they ask for Home.
        let atHome = arguments.firstIndex(of: "-grimoire.shell.startsAtHome")
            .map { $0 + 1 < arguments.count && arguments[$0 + 1] == "YES" } ?? false
        let home = arguments.contains("-grimoire.shell.startsAtHome") ? [] : ["-grimoire.shell.startsAtHome", "NO"]
        // Sort your notebooks (KAN-122) appears once over Home; tests that need it pass "-grimoire.gallery.sortOffered NO".
        let sorting = arguments.contains("-grimoire.gallery.sortOffered") ? [] : ["-grimoire.gallery.sortOffered", "YES"]
        app.launchArguments = (arguments.contains("-grimoire.welcome.seen") ? [] : ["-grimoire.welcome.seen", "YES"]) + stopNote + session + sorting + home + arguments
        app.launch()
        self.app = app
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60), "Grimoire did not reach the foreground")
        XCTAssertTrue(waitOnScreen(atHome ? "Search notebooks, books, pages" : "Back", timeout: 30), atHome ? "Home did not appear" : "Workspace toolbar did not appear")
        settle(2)
        // The first launch after install shows What's new over the workspace; skip it as a person would.
        if app.staticTexts["What's new"].exists {
            let skip = app.buttons["Skip"]
            if skip.exists && skip.isHittable { skip.tap(); settle(1) }
        }
        return app
    }

    func relaunch(orientation: UIDeviceOrientation = .portrait, arguments: [String] = []) {
        app.terminate()
        launch(orientation: orientation, arguments: arguments)
    }

    func settle(_ seconds: TimeInterval = 0.8) { Thread.sleep(forTimeInterval: seconds) }

    /// Leaves the notebook for the Library: Back, then the sidebar's Library when Back lands on Home.
    func openLibraryScreen() {
        let row = sidebarItem("Library", space: nil)
        guard row.waitForExistence(timeout: 5) else { return XCTFail("Sidebar has no Library") }
        if !row.isSelected || onScreenButton("Hide sidebar").exists || !app.textFields["Search notebooks"].exists { tapWhenReady(row) }
        XCTAssertTrue(app.textFields["Search notebooks"].waitForExistence(timeout: 5), "Library did not open")
        settle()
    }

    // MARK: Toolbar

    // These find the button on screen, skipping any copy SwiftUI keeps off screen.
    /// The notebook toolbar's way back to Home or the Library (KAN-129).
    var back: XCUIElement { onScreenButton("Back") }
    var pen: XCUIElement { onScreenButton("Pen") }
    var lasso: XCUIElement { onScreenButton("Lasso") }
    var eraser: XCUIElement { onScreenButton("Eraser") }
    var undo: XCUIElement { onScreenButton("Undo") }
    var inkColor: XCUIElement { onScreenButton("Ink color") }
    var pages: XCUIElement { onScreenButton("Pages") }
    var addPage: XCUIElement { onScreenButton("Add page") }
    var more: XCUIElement { onScreenButton("More") }

    /// The first match with a size, or the first match when none is on screen yet.
    func onScreen(_ query: XCUIElementQuery) -> XCUIElement {
        for element in query.allElementsBoundByIndex where element.exists {
            let frame = element.frame
            if frame.width > 0 && frame.height > 0 { return element }
        }
        return query.firstMatch
    }

    func onScreenButton(_ label: String) -> XCUIElement { onScreen(app.buttons.matching(identifier: label)) }

    func isOnScreen(_ label: String) -> Bool {
        app.buttons.matching(identifier: label).allElementsBoundByIndex.contains { $0.exists && $0.frame.width > 0 && $0.frame.height > 0 }
    }

    func waitOnScreen(_ label: String, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if isOnScreen(label) { return true }
            settle(0.5)
        }
        return isOnScreen(label)
    }

    /// Core controls named by GRI-102, GRI-104 and GRI-106.
    var coreControls: [(String, XCUIElement)] {
        [("Back", back), ("Pen", pen), ("Lasso", lasso), ("Eraser", eraser),
         ("Undo", undo), ("Ink color", inkColor), ("Pages", pages), ("Add page", addPage), ("More", more)]
    }

    var inkHex: String { (inkColor.value as? String) ?? "" }

    /// Current and total page numbers from the counter's accessibility value, "Page 2 of 3".
    var pagePosition: (current: Int, total: Int) {
        let words = ((pages.value as? String) ?? "").split(separator: " ")
        guard words.count == 4, let current = Int(words[1]), let total = Int(words[3]) else { return (0, 0) }
        return (current, total)
    }

    func button(startingWith label: String) -> XCUIElement {
        onScreen(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)))
    }

    /// Closes menus and popovers without touching the page.
    func dismissTransientUI() {
        // The shell over the notebook (KAN-129): back into the notebook when no sheet is up.
        let toNotebook = onScreenButton("Return to notebook")
        if app.navigationBars.count == 0, toNotebook.exists, toNotebook.isHittable { toNotebook.tap(); settle(); return }
        let dismiss = app.otherElements["PopoverDismissRegion"]
        if dismiss.exists { dismiss.tap(); settle(); return }
        if app.buttons["Close colors"].exists { app.buttons["Close colors"].tap(); settle(); return }
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        settle()
    }

    /// Closes an open menu that shows `item`. Escape may not reach the app, and the next tap would
    /// then only close this menu, so one still open is closed by a tap beside it.
    func closeMenu(showing item: String) {
        dismissTransientUI()
        guard isOnScreen(item) else { return }
        record("Menu with \(item): Escape left it open, closed with a tap beside it.")
        // On the other side of the screen: at large text a menu reaches past the middle.
        let window = app.windows.firstMatch
        let onLeft = onScreenButton(item).frame.midX < window.frame.midX
        window.coordinate(withNormalizedOffset: CGVector(dx: onLeft ? 0.95 : 0.05, dy: 0.6)).tap()
        settle()
        XCTAssertFalse(isOnScreen(item), "The menu with \(item) did not close")
    }

    /// The element's frame once it is inside the window and has stopped moving.
    func settledFrame(of element: XCUIElement, timeout: TimeInterval = 5) -> CGRect {
        let window = app.windows.firstMatch.frame
        let end = Date().addingTimeInterval(timeout)
        var last = element.frame
        while Date() < end {
            settle(0.4)
            let now = element.frame
            if now == last && window.contains(now) { return now }
            last = now
        }
        return last
    }

    /// Presses Escape until `done`, and says which key did it. XCUITest's own Escape is reported
    /// not to reach an app in the simulator, so a lost press says nothing about the app (KAN-91).
    /// iPadOS is reported to pass ⌘. on as Escape, so that is tried next. Nil when neither worked.
    func pressEscape(until done: () -> Bool) -> String? {
        app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        settle()
        if done() { return "Escape" }
        app.typeKey(".", modifierFlags: .command)
        settle()
        return done() ? "⌘." : nil
    }

    // MARK: Page area

    /// The screen below the toolbar, in points.
    var pageArea: CGRect {
        let window = app.windows.firstMatch.frame
        let top = back.exists ? back.frame.maxY + 4 : window.minY
        return CGRect(x: window.minX, y: top, width: window.width, height: window.maxY - top - 24)
    }

    func pageCoordinate(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        let area = pageArea
        return app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: area.minX + area.width * x, dy: area.minY + area.height * y))
    }

    /// The page area, or its upper part (`top` of its height) to leave out the floating tools.
    func pageSnapshot(top: CGFloat = 1) -> PixelGrid {
        var region = pageArea
        region.size.height *= top
        return PixelGrid(screenshot: XCUIScreen.main.screenshot().image, region: region,
                         window: app.windows.firstMatch.frame)
    }

    // MARK: Evidence

    func capture(_ name: String, hierarchy: Bool = false) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        try? shot.pngRepresentation.write(to: evidence.appendingPathComponent("\(name).png"))
        if hierarchy {
            try? app.debugDescription.write(to: evidence.appendingPathComponent("\(name)-hierarchy.txt"),
                                            atomically: true, encoding: .utf8)
        }
    }

    /// Appends a line to results.md, which CI prints in the job summary.
    func record(_ line: String) {
        let file = evidence.appendingPathComponent("results.md")
        let data = Data((line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile(); handle.write(data); try? handle.close()
        } else {
            try? data.write(to: file)
        }
        let attachment = XCTAttachment(string: line)
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Taps an element's center by screen position.
    ///
    /// XCUITest reports the page counter menu as not hittable although nothing
    /// covers it, so tapping by position opens it the way a finger does.
    func tapCenter(_ element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// Opens the More menu. XCUITest reports SwiftUI menu buttons as unreachable, so this taps
    /// by position like the page counter.
    func openMore() {
        tapCenter(more)
        settle(0.8)
    }

    /// Opens the command palette from More and types into its field. A sheet still closing can
    /// swallow the first tap, so it tries twice and waits for the field before typing.
    @discardableResult func typeInCommandPalette(_ text: String) -> Bool {
        let field = app.textFields["Type a command"]
        for _ in 0..<2 where !field.exists {
            openMore()
            let palette = onScreenButton("Command palette")
            guard palette.waitForExistence(timeout: 4) else { continue }
            tapCenter(palette)
            if field.waitForExistence(timeout: 4) { break }
            settle(1)
        }
        guard field.exists else { return false }
        field.tap()
        field.typeText(text)
        return true
    }

    /// The notebook title menu's items (KAN-129: NavigationMap.notebookMenu).
    static let notebookMenuItems: Set<String> = [
        "Notebook outline", "Contents", "Go to notebook or page", "Today's page", "Search notebooks",
        "Export notebook", "Replay page", "Open in new window", "Notebook panel", "View panel",
        "Knowledge panel", "Back to previous passage",
    ]

    /// Sidebar rows outside the notebook, under All (KAN-129).
    static let sidebarItems: Set<String> = [
        "Desks", "Lightbox", "Calendar", "Search", "Correspondences", "Actions", "Weekly review", "Now",
        "Capture", "Focus timer",
    ]

    /// Opens the notebook title menu (a SwiftUI menu, tapped by position like More).
    func openNotebookMenu() {
        tapCenter(onScreenButton("Notebook menu"))
        settle(0.8)
    }

    /// Reach the sidebar from the notebook or either shell screen. A nil space keeps the
    /// current filter. In a compact window, choosing a row collapses the sidebar again.
    func sidebarItem(_ name: String, space requested: String? = "All") -> XCUIElement {
        let show = onScreenButton("Show sidebar")
        if !show.exists && !onScreenButton("Space").exists {
            tapWhenReady(back)
            settle()
        }
        if show.exists && show.isHittable { show.tap(); settle() }
        let picker = onScreenButton("Space")
        if let requested, picker.waitForExistence(timeout: 3), (picker.value as? String) != requested {
            tapCenter(picker)
            settle(0.6)
            tapWhenReady(onScreenButton(requested), timeout: 3)
            settle()
        }
        let row = onScreenButton(name)
        // The rows scroll independently of the fixed Space picker and Settings footer.
        let list = app.scrollViews.containing(.button, identifier: "Home").firstMatch
        if row.waitForExistence(timeout: 3), list.exists, list.buttons[name].exists {
            // At the largest text the list is short and its rows tall: a row's middle can be under the
            // footer, and a swipe goes past it. So this drags by the distance left, without a fling.
            for _ in 0..<8 {
                let area = list.frame
                let away = row.frame.midY - area.midY
                if row.isHittable && abs(away) < area.height / 2 { break }
                let step = max(-area.height * 0.7, min(area.height * 0.7, away))
                let start = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: area.midX, dy: step > 0 ? area.maxY - 20 : area.minY + 20))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -step)),
                            withVelocity: .default, thenHoldForDuration: 0.2)
                settle(0.4)
            }
        }
        return row
    }

    /// Where an item lives since KAN-129: the sidebar, the notebook title menu, or the page
    /// menu (More), which is one level with Page, Tools and View sections.
    func moreItem(_ label: String, startingWith: Bool = false) -> XCUIElement {
        if Self.sidebarItems.contains(label) { return sidebarItem(label) }
        if Self.notebookMenuItems.contains(label) {
            openNotebookMenu()
            if !onScreenButton("Notebook outline").waitForExistence(timeout: 4) {
                dismissTransientUI()
                openNotebookMenu()
            }
            return menuItem(label, startingWith: startingWith)
        }
        // More is short: wait for it to open rather than scrolling, which can close it.
        openMore()
        if !onScreenButton("Tool controls").waitForExistence(timeout: 4) {
            dismissTransientUI()
            openMore()
            _ = onScreenButton("Tool controls").waitForExistence(timeout: 4)
        }
        return menuItem(label, startingWith: startingWith)
    }

    /// Makes the pen the tool in use without opening its presets (a tap on the pen in use opens them).
    func choosePen() {
        if !pen.isSelected { pen.tap() }
        settle()
        let close = onScreenButton("Close pen and brushes")
        if close.exists { close.tap(); settle(0.5) }
    }

    /// An item in an open menu, scrolled into view: a long menu leaves the items below its
    /// fold out of the accessibility tree until they are scrolled to.
    func menuItem(_ label: String, startingWith: Bool = false) -> XCUIElement {
        // Found again each time: a menu can rebuild its rows while it opens.
        func find() -> XCUIElement {
            if startingWith { return button(startingWith: label) }
            // Search and Export can also be visible behind the notebook menu on wide iPads.
            let matches = app.buttons.matching(identifier: label)
            return matches.allElementsBoundByIndex.first { $0.exists && $0.isHittable } ?? onScreen(matches)
        }
        var item = find()
        // Dragging before the menu has opened closes it, so give it time first.
        let end = Date().addingTimeInterval(2)
        while !(item.exists && item.isHittable) && Date() < end { settle(0.3); item = find() }
        let window = app.windows.firstMatch
        var tries = 0
        while !(item.exists && item.isHittable) && tries < 6 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.62))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.3)))
            settle(0.4)
            tries += 1
            item = find()
        }
        return item
    }

    /// Taps once the element can be reached, after an opening animation or a toast.
    func tapWhenReady(_ element: XCUIElement, timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end && !(element.exists && element.isHittable) { settle(0.3) }
        if element.exists && element.isHittable { element.tap() } else if element.exists { tapCenter(element) } else {
            XCTFail("\(element) never appeared", file: file, line: line)
        }
    }

    func openPageMenu() -> Bool {
        tapCenter(pages)
        return app.buttons["Page thumbnails"].waitForExistence(timeout: 5)
    }

    /// Buttons VoiceOver would read as nothing or as a raw symbol name ("chevron.right").
    func unlabeledButtons(_ screen: String) -> [String] {
        guard let root = try? app.snapshot() else { return ["\(screen): no accessibility snapshot"] }
        var found: [String] = []
        func symbolLike(_ label: String) -> Bool {
            label.range(of: "^[a-z][a-z0-9]*(\\.[a-z0-9]+)*$", options: .regularExpression) != nil
        }
        func visit(_ node: XCUIElementSnapshot, parent: XCUIElementSnapshot? = nil) {
            // A SwiftUI menu is a labelled button holding an unlabelled one of the same frame;
            // VoiceOver reads the labelled one.
            let insideLabelled = parent.map { $0.elementType == .button && !$0.label.isEmpty && $0.frame == node.frame } ?? false
            if node.elementType == .button, node.frame.width > 0, node.frame.height > 0, !insideLabelled {
                let label = node.label.trimmingCharacters(in: .whitespacesAndNewlines)
                if label.isEmpty || symbolLike(label) {
                    let id = node.identifier.isEmpty ? "" : " id=\(node.identifier)"
                    found.append("\(screen): '\(label)'\(id) at \(Int(node.frame.midX)),\(Int(node.frame.midY))")
                }
            }
            for child in node.children { visit(child, parent: node) }
        }
        visit(root)
        return found
    }

    func assertTouchTarget(_ name: String, _ element: XCUIElement, requireHittable: Bool = true,
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.exists, "\(name) is missing", file: file, line: line)
        guard element.exists else { return }
        let frame = element.frame
        let window = app.windows.firstMatch.frame
        if requireHittable { XCTAssertTrue(element.isHittable, "\(name) is not hittable", file: file, line: line) }
        XCTAssertGreaterThanOrEqual(frame.width.rounded(), 44, "\(name) is narrower than 44 points: \(frame)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.height.rounded(), 44, "\(name) is shorter than 44 points: \(frame)", file: file, line: line)
        XCTAssertTrue(window.contains(frame.insetBy(dx: 1, dy: 1)), "\(name) extends past the window: \(frame)", file: file, line: line)
    }
}

/// A downsampled grayscale copy of part of a screenshot, for coarse visual comparisons.
struct PixelGrid {
    let width: Int
    let height: Int
    let values: [UInt8]

    init(screenshot: UIImage, region: CGRect, window: CGRect, width: Int = 160) {
        let scale = screenshot.size.width > 0 ? screenshot.scale * screenshot.size.width / max(window.width, 1) : 1
        let crop = CGRect(x: region.minX * scale, y: region.minY * scale,
                          width: region.width * scale, height: region.height * scale).integral
        let height = max(1, Int(CGFloat(width) * region.height / max(region.width, 1)))
        var values = [UInt8](repeating: 0, count: width * height)
        if let source = screenshot.cgImage?.cropping(to: crop),
           let context = CGContext(data: &values, width: width, height: height, bitsPerComponent: 8,
                                   bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                   bitmapInfo: CGImageAlphaInfo.none.rawValue) {
            context.interpolationQuality = .medium
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        self.width = width
        self.height = height
        self.values = values
    }

    /// Fraction of cells whose gray level differs by more than `threshold`.
    func changedFraction(from other: PixelGrid, threshold: Int = 6) -> Double {
        guard other.values.count == values.count, !values.isEmpty else { return 1 }
        var changed = 0
        for index in values.indices where abs(Int(values[index]) - Int(other.values[index])) > threshold { changed += 1 }
        return Double(changed) / Double(values.count)
    }
}
