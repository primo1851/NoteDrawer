import XCTest

/// E16 the book: reading in real pages, notes beside the book, the old-book look.
///
/// The app seeds a four-chapter test book and its notes notebook when launched
/// with "-grimoire.uitest.book YES" in the simulator. Controls stay visible
/// ("-grimoire.book.autoHide NO") so the footer's page line can be read.
final class BookAcceptanceTests: WorkspaceTestCase {
    private let bookArguments = ["-grimoire.uitest.book", "YES", "-grimoire.book.autoHide", "NO",
                                 "-grimoire.book.paged", "YES"]

    // MARK: Helpers

    private func openBook(orientation: UIDeviceOrientation = .portrait, extra: [String] = [],
                          file: StaticString = #filePath, line: UInt = #line) {
        launch(orientation: orientation, arguments: bookArguments + extra)
        let read = app.buttons["Read"]
        XCTAssertTrue(read.waitForExistence(timeout: 10), "The Read button is missing", file: file, line: line)
        // The first launch opens the test book's notebook with its cover animation.
        tapWhenReady(read, file: file, line: line)
        if !app.buttons["Close book"].waitForExistence(timeout: 20) {
            // Only the test's freshly made notebook does this; a book you import opens at once.
            capture("1601-book-did-not-open", hierarchy: true)
            record("- The book did not open from the first tap on Read; tapped again")
            tapWhenReady(app.buttons["Read"], file: file, line: line)
            _ = app.buttons["Close book"].waitForExistence(timeout: 20)
        }
        XCTAssertTrue(app.buttons["Close book"].exists, "The book did not open", file: file, line: line)
        settle(2)
    }

    /// The footer's "page N of M"; nil while pages are still counted chapter by chapter
    /// ("page n of m in chapter"). The footer also says "… left in chapter", so only the
    /// words right after the page count tell the two apart.
    private func wholeBookPage() -> (number: Int, count: Int)? {
        let lines = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'page ' AND label CONTAINS ' of '"))
        let pattern = try? NSRegularExpression(pattern: #"page (\d+) of (\d+)( in chapter)?"#, options: [.caseInsensitive])
        for line in lines.allElementsBoundByIndex {
            let label = line.label as NSString
            guard let match = pattern?.firstMatch(in: label as String, range: NSRange(location: 0, length: label.length)),
                  match.range(at: 3).location == NSNotFound,
                  let number = Int(label.substring(with: match.range(at: 1))),
                  let count = Int(label.substring(with: match.range(at: 2))) else { continue }
            return (number, count)
        }
        return nil
    }

    private func waitForWholeBookPages(timeout: TimeInterval = 45) -> (number: Int, count: Int)? {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if let page = wholeBookPage() { return page }
            settle(1)
        }
        return nil
    }

    private func waitForPage(_ number: Int, timeout: TimeInterval = 20) -> Int? {
        let end = Date().addingTimeInterval(timeout)
        var last: Int?
        while Date() < end {
            last = wholeBookPage()?.number
            if last == number { return last }
            settle(0.5)
        }
        return last
    }

    private func goToPage(_ number: Int, file: StaticString = #filePath, line: UInt = #line) {
        app.buttons["Contents"].tap()
        let field = app.textFields["Page"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "Go to page is missing from Contents", file: file, line: line)
        // Wait for the sheet to finish sliding up: a tap during the animation does not focus the field.
        settle(1.0)
        var focused = false
        for attempt in 0..<4 where !focused {
            if attempt % 2 == 0 { field.tap() } else { tapCenter(field) }
            settle(0.6)
            focused = (field.value(forKey: "hasKeyboardFocus") as? Bool) ?? false
            if !focused { record("- Go to page \(number): tap \(attempt + 1) did not focus the field") }
        }
        guard focused else {
            capture("1602-go-to-page-no-focus-\(number)", hierarchy: true)
            XCTFail("The Go to page field never took the keyboard", file: file, line: line)
            return
        }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "\(number)")
        let typed = (field.value as? String) ?? ""
        if typed != "\(number)" {
            capture("1602-go-to-page-typed-\(number)")
            record("- Go to page \(number): the field reads '\(typed)'")
        }
        app.buttons["Go"].tap()
        settle(1.5)
        if app.navigationBars["Contents"].exists {
            capture("1602-go-to-page-\(number)-stayed", hierarchy: true)
            XCTFail("Contents stayed open after Go to page \(number)", file: file, line: line)
            app.navigationBars["Contents"].buttons["Done"].tap()
        }
    }

    /// The middle of the book page, away from the header, footer and page edges.
    private var pageMiddle: XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }

    // MARK: Tests

    func test1601_BookFillsScreen() throws {
        openBook()
        XCTAssertFalse(isOnScreen("Back"), "The notebook toolbar stays on screen while reading")
        XCTAssertTrue(app.buttons["Open notes"].exists, "The Open notes tab is missing")
        let window = app.windows.firstMatch.frame
        let close = app.buttons["Close book"]
        XCTAssertTrue(window.contains(close.frame), "Close book is cut off: \(close.frame)")
        let contents = app.buttons["Contents"]
        XCTAssertTrue(contents.exists && window.contains(contents.frame), "Contents is cut off or missing")
        capture("1601-book-portrait", hierarchy: true)
        record("- 1601 book fills the screen: Library hidden \(!isOnScreen("Back")), Open notes \(app.buttons["Open notes"].exists)")
    }

    func testPageSettingsSeparatePaperDefaultsAndView() {
        openBook(orientation: .landscapeLeft)
        tapWhenReady(app.buttons["Open notes"])
        tapWhenReady(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch)
        tapWhenReady(app.buttons["Page settings"])
        let scopes = app.segmentedControls["page.settings.scope"]
        XCTAssertTrue(scopes.waitForExistence(timeout: 5))
        XCTAssertTrue(scopes.buttons["This page"].isSelected)
        XCTAssertFalse(app.buttons["reading.layout.Write"].exists)
        tapWhenReady(scopes.buttons["New pages"])
        XCTAssertTrue(scopes.buttons["New pages"].isSelected)
        XCTAssertFalse(app.buttons["reading.layout.Write"].exists)
        tapWhenReady(scopes.buttons["View"])
        let write = app.buttons["reading.layout.Write"]
        if !write.waitForExistence(timeout: 2) || !write.isHittable { app.swipeUp() }
        XCTAssertTrue(write.exists)
        let preferences = app.buttons["Interface and tool preferences"]
        if !preferences.isHittable { app.swipeUp() }
        tapWhenReady(preferences)
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["Done"])
        XCTAssertTrue(app.buttons["Hide notes"].waitForExistence(timeout: 5))
    }

    func testFeaturedSessionResumesStudyOrNotebookOnly() {
        openBook(orientation: .landscapeLeft)
        tapWhenReady(app.buttons["Close book"])
        openLibraryScreen()
        let resume = app.buttons["library.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        tapWhenReady(resume)
        XCTAssertTrue(app.buttons["Close book"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Hide notes"].waitForExistence(timeout: 10))
        tapWhenReady(app.buttons["Close book"])
        openLibraryScreen()
        tapWhenReady(app.buttons["Open notebook only"])
        XCTAssertTrue(app.buttons["Read"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Close book"].exists)
    }

    func testExpandNotesAndRestoreReadingSplit() {
        openBook(orientation: .landscapeLeft, extra: ["-grimoire.reading.notesWidth", "0.55"])
        tapWhenReady(app.buttons["Open notes"])
        tapWhenReady(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch)
        let grip = app.descendants(matching: .any)["Notes width"]
        XCTAssertTrue(grip.waitForExistence(timeout: 10))
        // Read the split once the notes have finished sliding in.
        var original = grip.frame.midX
        var readings = [original]
        for _ in 0..<10 {
            settle(0.4)
            let now = grip.frame.midX
            readings.append(now)
            if abs(now - original) < 0.5 { break }
            original = now
        }
        record("- Notes width grip while opening: " + readings.map { String(format: "%.1f", $0) }.joined(separator: " → "))
        tapWhenReady(app.buttons["Expand notes"])
        XCTAssertTrue(app.buttons["Restore split"].waitForExistence(timeout: 5))
        settle(0.6)
        // Which "Close book" is still in the tree after the notes fill the screen, and where.
        let closes = app.buttons.matching(identifier: "Close book").allElementsBoundByIndex
        record("- Expand notes: \(closes.count) Close book button(s): " +
               closes.map { "\($0.frame) hittable \($0.isHittable)" }.joined(separator: "; "))
        if !closes.isEmpty { capture("expand-notes-close-book", hierarchy: true) }
        // The book stays laid out under the notes, and XCUITest lists views SwiftUI hides from
        // accessibility, so what matters is that no Close book can be reached.
        XCTAssertFalse(closes.contains { $0.isHittable }, "Close book can still be tapped with the notes expanded")
        tapWhenReady(app.buttons["Page settings"])
        let scopes = app.segmentedControls.containing(.button, identifier: "New pages").firstMatch
        XCTAssertTrue(scopes.waitForExistence(timeout: 5))
        XCTAssertTrue(scopes.buttons["This page"].isSelected)
        tapWhenReady(scopes.buttons["New pages"])
        XCTAssertTrue(scopes.buttons["New pages"].isSelected)
        capture("reading-page-settings")
        tapWhenReady(app.buttons["Done"])
        tapWhenReady(app.buttons["Restore split"])
        XCTAssertTrue(app.buttons["Close book"].waitForExistence(timeout: 5))
        XCTAssertTrue(grip.waitForExistence(timeout: 5))
        settle(0.6)
        XCTAssertEqual(grip.frame.midX, original, accuracy: 2)
    }

    func testStudyControlsRecoverWritingHeightAndKeepCanvasStable() {
        openBook(orientation: .landscapeLeft, extra: ["-grimoire.pageOnlyHintSeen", "YES"])
        tapWhenReady(app.buttons["Open notes"])
        tapWhenReady(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch)
        tapWhenReady(app.buttons["Expand notes"])
        let canvas = app.descendants(matching: .any)["study.canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        settle(0.6)
        let original = canvas.frame
        let collapse = app.descendants(matching: .any)["Collapse tools"].firstMatch
        let expand = app.descendants(matching: .any)["Expand tools"].firstMatch
        tapWhenReady(collapse)
        XCTAssertTrue(expand.waitForExistence(timeout: 5))
        XCTAssertEqual(canvas.frame, original)
        tapWhenReady(expand)
        XCTAssertTrue(collapse.waitForExistence(timeout: 5))
        XCTAssertEqual(canvas.frame, original)
        XCTAssertTrue(app.buttons["Restore split"].isHittable)
        XCTAssertTrue(app.buttons["Page settings"].isHittable)
        tapWhenReady(app.buttons["Notes actions"])
        tapWhenReady(app.buttons["Dock study controls"])
        settle(0.6)
        let baselineHeight = canvas.frame.height
        XCTAssertGreaterThanOrEqual(original.height - baselineHeight, 44)
        tapWhenReady(app.buttons["Notes actions"])
        tapWhenReady(app.buttons["Float study controls"])
        settle(0.6)
        XCTAssertEqual(canvas.frame, original)
        tapWhenReady(app.buttons["Notes actions"])
        tapWhenReady(app.buttons["Page only"])
        let exit = app.buttons["Return to study"]
        XCTAssertTrue(exit.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Page settings"].exists)
        tapWhenReady(exit)
        XCTAssertTrue(app.buttons["Restore split"].waitForExistence(timeout: 5))
        settle(0.6)
        XCTAssertEqual(canvas.frame, original)
        tapWhenReady(app.buttons["Restore split"])
        XCTAssertTrue(app.buttons["Close book"].waitForExistence(timeout: 5))
    }

    func testFocusRestoresFloatingPassageAndPaletteAccess() {
        openBook(orientation: .landscapeLeft, extra: ["-grimoire.pageOnlyHintSeen", "YES",
            "-grimoire.uitest.studyPassage", "YES", "-grimoire.layout.locked", "NO"])
        tapWhenReady(app.buttons["Open notes"])
        tapWhenReady(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch)
        let card = app.buttons["Passage actions"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        settle(0.6)
        let previous = card.frame
        tapWhenReady(app.buttons["Notes actions"])
        tapWhenReady(app.buttons["Page only"])
        let exit = app.buttons["Return to study"]
        XCTAssertTrue(exit.waitForExistence(timeout: 5))
        XCTAssertFalse(card.exists)
        tapWhenReady(exit)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        settle(0.6)
        XCTAssertEqual(card.frame, previous)
        tapWhenReady(app.buttons["Notes actions"])
        tapWhenReady(app.buttons["Move tools"])
        tapWhenReady(app.buttons["Move to the bottom"])
        XCTAssertTrue(app.buttons["Restore split"].waitForExistence(timeout: 5))
        tapWhenReady(app.buttons["Notes actions"])
        tapWhenReady(app.buttons["Dock passage above notes"])
        XCTAssertTrue(app.buttons["Return to passage"].waitForExistence(timeout: 5))
        settle(0.6)
        let canvas = app.descendants(matching: .any)["study.canvas"]
        let expandedFrame = canvas.frame
        tapWhenReady(app.buttons["Collapse reference"])
        XCTAssertTrue(app.buttons["Expand reference"].waitForExistence(timeout: 5))
        settle(0.6)
        XCTAssertGreaterThan(canvas.frame.height, expandedFrame.height + 20)
        XCTAssertTrue(app.buttons["Return to passage"].isHittable)
        tapWhenReady(app.buttons["Expand reference"])
        settle(0.6)
        XCTAssertEqual(canvas.frame.height, expandedFrame.height, accuracy: 2)
    }

    func testExpandFromLimitedLayoutKeepsDivider() {
        openBook(orientation: .landscapeLeft, extra: ["-grimoire.uitest.limitedReading", "YES"])
        tapWhenReady(app.buttons["Open notes"])
        tapWhenReady(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch)
        let grip = app.descendants(matching: .any)["Notes width"]
        XCTAssertTrue(grip.waitForExistence(timeout: 10))
        settle(0.6)
        let original = grip.frame.midX
        tapWhenReady(app.buttons["Page settings"])
        tapWhenReady(app.buttons["View"])
        let expand = app.buttons["reading.layout.expand"]
        if !expand.waitForExistence(timeout: 2) || !expand.isHittable { app.swipeUp() }
        tapWhenReady(expand)
        XCTAssertTrue(app.buttons["Restore split"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Close book"].exists)
        tapWhenReady(app.buttons["Restore split"])
        XCTAssertTrue(grip.waitForExistence(timeout: 5))
        settle(0.6)
        XCTAssertEqual(grip.frame.midX, original, accuracy: 2)
    }

    func testWritingLayoutGivesNotesMoreSpace() { checkWritingLayout(leading: false) }
    func testWritingLayoutOnLeft() { checkWritingLayout(leading: true) }

    private func checkWritingLayout(leading: Bool) {
        openBook(orientation: .landscapeLeft, extra: ["-grimoire.reading.notesLeading", leading ? "YES" : "NO"])
        tapWhenReady(app.buttons["Open notes"])
        tapWhenReady(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch)
        let grip = app.descendants(matching: .any)["Notes width"]
        func choose(_ name: String) -> CGFloat {
            tapWhenReady(app.buttons["Page settings"])
            tapWhenReady(app.buttons["View"])
            let choice = app.buttons["reading.layout." + name]
            if !choice.waitForExistence(timeout: 2) || !choice.isHittable { app.swipeUp() }
            tapWhenReady(choice)
            tapWhenReady(app.buttons["Done"])
            XCTAssertTrue(grip.waitForExistence(timeout: 5))
            settle(0.6)
            return leading ? grip.frame.midX - app.frame.minX : app.frame.maxX - grip.frame.midX
        }
        let read = choose("Read")
        let write = choose("Write")
        XCTAssertGreaterThan(write, read)
        tapWhenReady(app.buttons["Hide notes"])
        tapWhenReady(app.buttons["Open notes"])
        tapWhenReady(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch)
        XCTAssertTrue(grip.waitForExistence(timeout: 5))
        settle(0.6)
        let restored = leading ? grip.frame.midX - app.frame.minX : app.frame.maxX - grip.frame.midX
        XCTAssertEqual(restored, write, accuracy: 2)
    }

    func test1601_NotesSlideInAndHide() throws {
        openBook()
        app.buttons["Open notes"].tap()
        let own = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 5), "The notes chooser did not offer the book's notes")
        capture("1601-notes-chooser")
        own.tap()
        XCTAssertTrue(app.buttons["Hide notes"].waitForExistence(timeout: 10), "The notes panel did not slide in")
        XCTAssertTrue(app.descendants(matching: .any)["Notes width"].exists, "The notes width grip is missing")
        XCTAssertTrue(app.buttons["Close book"].exists, "The book closed when the notes opened")
        settle(1)
        capture("1601-notes-beside-book", hierarchy: true)
        app.buttons["Hide notes"].tap()
        XCTAssertTrue(app.buttons["Open notes"].waitForExistence(timeout: 10), "Open notes did not come back after hiding")
        XCTAssertTrue(app.buttons["Close book"].exists, "The book closed with the notes")
        record("- 1601 notes slide in beside the book and hide again")
    }

    func test1602_WholeBookPagesAndGoToPage() throws {
        openBook()
        guard let first = waitForWholeBookPages() else {
            capture("1602-pages-not-counted", hierarchy: true)
            XCTFail("The footer never showed page N of M for the whole book")
            return
        }
        XCTAssertGreaterThan(first.count, 8, "The test book should have more than 8 pages, found \(first.count)")
        goToPage(3)
        let landed = waitForPage(3)
        XCTAssertEqual(landed, 3, "Go to page 3 landed on page \(landed.map(String.init) ?? "none")")
        capture("1602-go-to-page-3")
        record("- 1602 whole book counted: \(first.count) pages; Go to page 3 → \(landed.map(String.init) ?? "none")")
    }

    /// KAN-171: while the book shows, ⌘F searches it and ⌘D bookmarks its page.
    func testKeysBelongToTheBookWhileItShows() throws {
        openBook()
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Search this book"].waitForExistence(timeout: 5), "⌘F did not search the book")
        capture("171-search-in-book")
        app.navigationBars["Search"].buttons["Done"].tap()
        settle(1)
        XCTAssertTrue(app.buttons["Add bookmark"].waitForExistence(timeout: 5), "The page starts without a bookmark")
        app.typeKey("d", modifierFlags: .command)
        XCTAssertTrue(app.buttons["Remove bookmark"].waitForExistence(timeout: 5), "⌘D did not bookmark the page")
        app.typeKey("d", modifierFlags: .command)
        XCTAssertTrue(app.buttons["Add bookmark"].waitForExistence(timeout: 5), "⌘D did not take the bookmark away")
    }

    /// KAN-55: a few turned pages count as reading and show in the Library's Reading stats.
    func testReadingStatsShowASitting() throws {
        openBook()
        let window = app.windows.firstMatch
        for _ in 0..<3 {
            settle(5)
            pageMiddle.press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)))
        }
        settle(2)
        app.buttons["Close book"].tap()
        settle(1)
        tapWhenReady(sidebarItem("Library"))
        tapWhenReady(onScreenButton("Reading stats"))
        XCTAssertTrue(app.navigationBars["Reading stats"].waitForExistence(timeout: 10), "Reading stats did not open")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Current streak'")).firstMatch
            .waitForExistence(timeout: 10), "The sitting was not counted")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'No reading yet'")).firstMatch.exists)
        capture("55-reading-stats")
        app.navigationBars["Reading stats"].buttons["Done"].tap()
    }

    func test1602_PullBackPastChapterStartLandsOnPreviousChapterEnd() throws {
        openBook()
        guard waitForWholeBookPages() != nil else { XCTFail("Pages were never counted"); return }
        app.buttons["Contents"].tap()
        let row = button(startingWith: "Chapter 2")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Chapter 2 is missing from Contents")
        row.tap()
        settle(1.5)
        guard let start = wholeBookPage()?.number else { XCTFail("No page after opening chapter 2"); return }
        pageMiddle.press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        settle(2)
        let back = wholeBookPage()?.number
        capture("1602-pulled-back-from-chapter-2")
        XCTAssertEqual(back, start - 1, "Pulling back from the start of chapter 2 (page \(start)) landed on \(back.map(String.init) ?? "none")")
        XCTAssertEqual(app.staticTexts["Reader chapter"].label, "Chapter 1",
                      "The header does not show chapter 1 after pulling back")
        record("- 1602 pull back from chapter 2 start (page \(start)) → page \(back.map(String.init) ?? "none")")
    }

    func test1602_RotationKeepsPage() throws {
        openBook()
        guard waitForWholeBookPages() != nil else { XCTFail("Pages were never counted"); return }
        goToPage(5)
        XCTAssertEqual(waitForPage(5), 5, "Go to page 5 failed")
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(3)
        capture("1602-landscape")
        let landscape = wholeBookPage()?.number
        XCUIDevice.shared.orientation = .portrait
        settle(3)
        let back = waitForPage(5, timeout: 45)
        capture("1602-back-to-portrait")
        XCTAssertEqual(back, 5, "Rotating to landscape and back moved the reader from page 5 to \(back.map(String.init) ?? "none")")
        record("- 1602 rotation: page 5 → landscape page \(landscape.map(String.init) ?? "counting") → portrait page \(back.map(String.init) ?? "none")")
    }

    func test1602_PlaceKeptAfterRelaunch() throws {
        openBook()
        guard waitForWholeBookPages() != nil else { XCTFail("Pages were never counted"); return }
        goToPage(7)
        XCTAssertEqual(waitForPage(7), 7, "Go to page 7 failed")
        settle(2)
        app.terminate()
        launch(arguments: bookArguments)
        tapWhenReady(app.buttons["Read"])
        XCTAssertTrue(app.buttons["Close book"].waitForExistence(timeout: 20), "The book did not open again")
        let again = waitForPage(7, timeout: 30)
        capture("1602-after-relaunch")
        XCTAssertEqual(again, 7, "After relaunching, the book opened at page \(again.map(String.init) ?? "none") instead of 7")
        record("- 1602 relaunch: page 7 → page \(again.map(String.init) ?? "none")")
    }

    func test1603_OldBookLook() throws {
        openBook()
        app.buttons["Text and font"].tap()
        XCTAssertTrue(app.navigationBars["Text and font"].waitForExistence(timeout: 5), "The type sheet did not open")
        let oldBook = app.buttons["Set like an old book"]
        // Further down the sheet: rows out of view are not in the accessibility tree.
        let window = app.windows.firstMatch
        var tries = 0
        while !(oldBook.exists && oldBook.isHittable) && tries < 6 {
            window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
                .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
            settle(0.5)
            tries += 1
        }
        XCTAssertTrue(oldBook.exists, "Set like an old book is missing")
        oldBook.tap()
        settle(0.5)
        let done = app.navigationBars.buttons["Done"]
        XCTAssertTrue(done.exists, "The type sheet has no Done button")
        done.tap()
        settle(2)
        capture("1603-old-book-controls")
        // Hide the controls to see the running head, folio and page edges.
        pageMiddle.tap()
        settle(1.5)
        capture("1603-old-book-page")
        XCTAssertFalse(isOnScreen("Back"), "Leaving the type sheet closed the book")
        record("- 1603 old-book look applied (see screenshots)")
    }

    // MARK: E17 tour

    /// Closes the reader's sheet or menu by its Done or Cancel button, or a swipe down.
    private func closeReaderSheet() {
        for name in ["Done", "Cancel"] {
            let button = app.navigationBars.buttons[name]
            if button.exists && button.isHittable { button.tap(); settle(0.8); return }
        }
        dismissTransientUI()
    }

    private func readerTour(_ tag: String, appearance: String, orientation: UIDeviceOrientation) {
        openBook(orientation: orientation, extra: ["-grimoire.appearance", appearance])
        capture("1701-reader-\(tag)-page")
        for name in ["Contents", "Text and font", "Highlights and bookmarks", "Search in book"] {
            let button = onScreenButton(name)
            guard button.exists else { record("  - reader \(tag): \(name) is not on screen"); continue }
            tapCenter(button)
            settle(1.5)
            capture("1701-reader-\(tag)-" + name.lowercased().replacingOccurrences(of: " ", with: "-"))
            closeReaderSheet()
        }
        tapCenter(onScreenButton("More"))
        settle(1)
        capture("1701-reader-\(tag)-more")
        dismissTransientUI()
        if isOnScreen("Open notes") {
            // The tab sits half over the edge, so XCUITest cannot scroll it into view; tap it where it is.
            tapCenter(onScreenButton("Open notes"))
            let own = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "this book's notes")).firstMatch
            if own.waitForExistence(timeout: 5) {
                own.tap()
                settle(2)
                capture("1701-reader-\(tag)-notes")
            }
        }
        record("- 1701 reader tour \(tag) captured")
    }

    func test1701_ReaderTourLightPortrait() throws {
        readerTour("light-portrait", appearance: "Light", orientation: .portrait)
    }

    func test1701_ReaderTourDarkLandscape() throws {
        readerTour("dark-landscape", appearance: "Dark", orientation: .landscapeLeft)
    }
}
