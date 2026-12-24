# Scan Paper Pages Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Paper pages, by camera, photo or PDF, become pages of the notebook of their topic, safe from every tool and command, and later found by their words.

**Architecture:** A scan is a page whose PDF background holds the picture, plus a small mark (`DomainPage.scan`) that sets it apart from a page of an imported book. Pictures wait on disk in a tray while they are reviewed; the rules for size, turning, splitting, filing and words live in `Core/Domain`, tested on Linux. The camera, photo picker, PDF maker and text reader are thin iPad layers over them.

**Tech Stack:** SwiftUI (iOS 17, iPad), Swift 5 language mode; VisionKit, Vision, PhotosUI, PDFKit and Core Image, all part of iPadOS; domain harness with `swiftc` on Linux; XCUITest (syntax-checked only on Linux).

**Spec:** `docs/superpowers/specs/2026-12-24-scan-paper-pages-design.md`

**Start only when** 1.1 has passed the owner's iPad test and is in `main`, and "One home for each thing" is built. Work from a branch of that `main`. The Lightbox is already in `main`; it doesn't overlap with this.

## Global Constraints

- On the device only: no online service, no AI, no new packages.
- Notebooks from before this open unchanged. New stored fields are optional and never renamed later: `DomainPage.scan`, the folders `Scans waiting` and `scan-words-v1`, the backup folder `ScanWords`.
- Every change to a notebook goes through `model.execute` or `model.apply`. A picture leaves the tray only after the notebook that received it is saved.
- Nothing about paper is shown as pending or out of date. Nothing is asked for before a page can go in, except a notebook when none is open.
- The interface says "may find" about handwriting, never "finds".
- KAN-1: accessible names, 44-point targets, Dynamic Type, Reduce Motion, US spelling. KAN-128 tokens only in the new screen, which joins the `tokens` lint list.
- Limits: 100 pages at a time, 100 MB of PDF, 300 dots per inch, JPEG quality 0.8 in the page.
- Builds and CI are not checked (repo skill `grimoire-workflow`). Before each commit: domain harness, `swiftc -frontend -parse` over Sources, Verification and UITests, `scripts/ci/polish-lint.sh`, `git diff --check`.

Harness, from `Grimoire.swiftpm`: `swiftc -swift-version 5 -j4 Sources/Core/Domain/*.swift Verification/*.swift -o /tmp/gv && stdbuf -oL /tmp/gv`

Short names: `Domain/` is `Grimoire.swiftpm/Sources/Core/Domain/`, `Notebook/` is `Grimoire.swiftpm/Sources/Features/Notebook/`, `Docs/` is `Grimoire.swiftpm/Documentation/Engineering/`. All domain tests go in `Grimoire.swiftpm/Verification/ScannedPageTests.swift` and are called at the end of `Verification/main.swift`.

## Review Focus

1. The open notebook is also open in another window, which is the one editing it: `model.apply` returns true there and adds nothing. The pages must stay on the review screen with the reason (Task 5 tests `arrived`; Task 7 uses it).
2. A notebook chosen as a destination is deleted while pages wait: those pages ask for a notebook again instead of failing (Task 5 test, Task 7).
3. The app closes on the review screen, or a picture file is missing: everything else is still there (Task 5 test).
4. A long till receipt or panorama that fits no page: it is refused by name and the other pages go in (Task 4 test, Task 7).
5. A scan with no words on it, or one written over later: it counts as read, and its words stay in Search (Task 9 test).

## Found while planning

- **Scans would slow the pen.** Each stroke, and each save, compares every stored picture byte for byte. Measured on Linux with 100 pictures of 1 MB: a stroke takes 4.4 ms instead of 0.1 ms, and a save 43 ms instead of 5 ms. PDF notebooks have this cost today. Task 1 fixes it for both.
- **Deleted scans would never give their space back.** Clearing the version history removes old pages and covers, but never their PDF or paper images, and Storage counts those as history. Task 2 fixes it.

---

## Stage 1: paper pages in the notebooks

### Task 1: Strokes and saves don't read the pictures

**Files:**
- Create: `Domain/SharedBytes.swift`
- Modify: `Domain/DocumentDomain.swift` (`DomainHistory.execute`), `Domain/DomainPackage.swift` (`save`, `externalize`)
- Test: `Verification/ScannedPageTests.swift`

**Interfaces — Produces:**
- `Data.isSameStorage(as: Data) -> Bool`: same count, above zero, and same base address.
- `DomainPage.matches(_: DomainPage) -> Bool` and `DomainDocument.matches(_:) -> Bool`: the same answer as `==`, but a `pdfBackground` or `paperBackground` that shares storage on both sides is not compared byte by byte.

- [ ] **Step 1: Write the failing test**

```swift
func pageStorageTest() throws {
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root.appendingPathComponent("n.grimoire"))
    let pdfs = root.appendingPathComponent("n.grimoire/pdf-assets")
    var doc = DomainDocument()
    doc.pages = (0..<100).map { i in var p = DomainPage(); p.pdfBackground = Data(repeating: UInt8(i), count: 1_000_000); return p } + [DomainPage()]
    doc.revision = 1
    try package.save(doc)
    // Comparing with the state before a stroke doesn't read the images: same storage is the same image.
    var history = try DomainHistory(document: doc)
    let last = doc.pages[100].id
    func time(_ f: () throws -> Void) rethrows -> UInt64 { let t = DispatchTime.now().uptimeNanoseconds; for _ in 0..<10 { try f() }; return DispatchTime.now().uptimeNanoseconds - t }
    var other = doc; other.pages[100].layers.append(DomainLayer(name: "Ink", kind: .ink))
    let bytes = time { precondition(other != doc) }, strokes = try time { try history.execute([.addLayer(last, DomainLayer(name: "Ink", kind: .ink))]) }
    precondition(strokes * 3 < bytes, "a stroke must not compare every scan")
    var copy = doc.pages[3]; copy.pdfBackground = Data(repeating: 3, count: 1_000_000)
    precondition(copy.matches(doc.pages[3]) && doc.matches(doc) && !other.matches(doc))
    copy.pdfBackground?[999_999] = 0
    precondition(!copy.matches(doc.pages[3]))
    // Saving a stroke touches no other page's image: one that went missing is not written again.
    let untouched = pdfs.appendingPathComponent(doc.pages[3].id.uuidString + ".pdf")
    try FileManager.default.removeItem(at: untouched)
    try package.save(history.document)
    precondition(!FileManager.default.fileExists(atPath: untouched.path))
    print("PASS: a stroke and its save leave the images of other pages alone, with 100 of them in the notebook")
}
```

  with the helper `private func scratch() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("scan-\(UUID().uuidString)", isDirectory: true) }`.
- [ ] **Step 2:** Run the harness. Expected: compile error, `value of type 'DomainPage' has no member 'matches'`.
- [ ] **Step 3: Implement.** `execute` uses `matches` for its "nothing changed" check. `save` works out, before `externalize`, the set of page IDs that match the previous revision and have a page file there; `externalize(_:except:)` skips them and the page loop reuses their references. Only pages written by this save have their picture files checked.
- [ ] **Step 4:** Run the harness. Expected: the new PASS line, and every earlier one, notebook formats and backups included.
- [ ] **Step 5:** Commit: `Strokes and saves no longer compare every page's picture`.

### Task 2: Deleted scans give their space back

**Files:**
- Modify: `Domain/DomainPackage.swift` (`currentFiles`, `removeOldRevisions`)
- Test: `Verification/ScannedPageTests.swift`

**Interfaces — Produces:** `private func assetFiles(_ revision: Int) -> Set<URL>?`: the PDF and paper files that revision's pages name, read from the page files without their artwork; nil if any page file can't be read or the revision is in the older whole-document format.

- [ ] **Step 1: Write the failing test.** `scanned` arrives in Task 4; until then make the page with `var p = DomainPage(); p.pdfBackground = bytes`.

```swift
func deletedScanSpaceTest() throws {
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let package = DomainPackage(root: root)
    var doc = DomainDocument()
    var paper = DomainPage(); paper.paperBackground = Data(repeating: 9, count: 5_000)
    doc.pages = [scanned(Data(repeating: 1, count: 10_000)), scanned(Data(repeating: 2, count: 20_000)), paper]
    doc.revision = 1
    try package.save(doc)
    precondition(package.usage().current > 35_000 && package.usage().history == 0)
    var history = try DomainHistory(document: doc)
    try history.execute([.removePages([doc.pages[1].id])])
    try package.save(history.document)
    precondition(package.usage().history >= 20_000)
    // Version history still opens the deleted scan until the history is cleared.
    precondition(try! package.readRevision(1).pages[1].pdfBackground?.count == 20_000)
    let later = Date().addingTimeInterval(3600)
    precondition(try! package.removeOldRevisions(now: later) >= 20_000)
    precondition(package.usage().history == 0)
    let left = try package.load()
    precondition(left.pages[0].pdfBackground?.count == 10_000 && left.pages[1].paperBackground?.count == 5_000)
    print("PASS: clearing the history frees the scans of deleted pages and keeps every image still in use")
}
```

- [ ] **Step 2:** Run the harness. Expected: it stops at the first `usage()` check, because the images count as history.
- [ ] **Step 3: Implement.** `currentFiles` includes the current revision's asset files. `removeOldRevisions`, after its other removals, gathers `assetFiles` of every remaining revision. If any is nil it removes no picture at all. Otherwise it removes `.pdf` and `.img` files that none of them names, through the same `remove`, so links and files younger than the grace period stay.
- [ ] **Step 4:** Run the harness. Expected: PASS, including the existing storage usage and clear history tests.
- [ ] **Step 5:** Commit: `Clearing the history frees the pictures of deleted pages`.

### Task 3: The scan mark, and the rules that protect a scan

**Files:**
- Create: `Domain/ScannedPage.swift`
- Modify: `Domain/DocumentDomain.swift`, `Domain/NotebookIndex.swift` (`recognitionArtwork` clears `scan`), `Domain/PageOrganization.swift`, `Domain/Manuscript.swift` (`ManuscriptSetup.apply`), `Domain/PageTemplates.swift` (`init(from:)` clears it, `updating` leaves a scan's paper alone), `Domain/ReflowBook.swift` (`NotebookBook`), `Domain/EndlessPage.swift`, `Notebook/DomainWorkspace+BooksIndex.swift` (149, 156), `Notebook/DomainWorkspace+Colors.swift` (64), `Notebook/DomainWorkspace+PagesLayers.swift` (418, 430), `Notebook/DomainWorkspace+Writing.swift` (472)
- Test: `Verification/ScannedPageTests.swift`

**Interfaces — Produces:**
- `struct PageScan: Codable, Equatable { var id = UUID() }`, and `var scan: PageScan? = nil` on `DomainPage`, beside `pdfBackground`. A duplicate keeps the same `id`, since it is the same picture.
- `DomainDocument.paperSource(for page: DomainPage) -> DomainPage?`: the page itself, or for a scan the nearest page before it that isn't one, or nil.
- `EndlessPage.Refusal.scannedPage`: "Scanned pages keep the size of the scan."

- [ ] **Step 1: Write the failing test.** Until Task 4, `scanned(bytes)` is a page with that `pdfBackground`, `scan = PageScan()` and one `.vectorInk()` layer.

```swift
func scanRulesTest() throws {
    let bytes = Data(repeating: 7, count: 3_000)
    var dotted = DomainPage(); dotted.paperStyle = "Dotted"; dotted.paperSpacing = 14
    let scan = scanned(bytes)
    var doc = DomainDocument(); doc.pages = [dotted, scan, scanned(bytes)]; doc.selectedPageID = scan.id
    // Notebook paper, setups and templates pass scans by.
    var history = try DomainHistory(document: doc)
    try history.execute([.setNotebookPaper(Data([1, 2]))])
    precondition(history.document.pages.map { $0.paperBackground?.count } == [2, nil, nil])
    try history.execute([.setNotebookPaper(nil)])
    precondition(history.document.pages[1] == scan)
    var written = scan
    let setup = ManuscriptSetup(name: "Blackletter", page: dotted, pen: nil, color: nil)
    setup.apply(to: &written)
    precondition(written.paperStyle == nil && written.layers.count == 2 && written.pdfBackground == bytes)
    precondition(PageTemplate(name: "T", collection: "Work", from: scan).page.scan == nil)
    // A new page after scans takes the last real paper, or the notebook's defaults.
    precondition(doc.newPage(following: doc.pages[2], layers: []).page.paperStyle == "Dotted")
    precondition(doc.newPage(following: doc.pages[2], layers: []).page.scan == nil)
    var only = DomainDocument(); only.pages = [scan]; only.newPageFormat = NotebookPageFormat(size: .a5)
    let after = only.newPage(following: scan, layers: []).page
    precondition(after.paperStyle == nil && after.pdfBackground == nil && NotebookPageFormat.matching(after)?.size == .a5)
    // Scans among a book's pages don't shift its page numbers.
    var printed = DomainPage(); printed.pdfBackground = Data([1])
    var book = DomainDocument(); book.pages = [scan, printed]
    precondition(NotebookBook.pdfPages(book) == [printed.id] && NotebookBook.sourcePage(of: printed.id, in: book) == 1)
    precondition(NotebookBook.sourcePage(of: scan.id, in: book) == nil && NotebookBook.pdfPages(only).isEmpty)
    // A page saved before scans existed reads and writes the same.
    let old = try JSONEncoder().encode(DomainPage())
    precondition(!String(decoding: old, as: UTF8.self).contains("\"scan\""))
    // Saved, reloaded, backed up and restored.
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let library = root.appendingPathComponent("a"), second = root.appendingPathComponent("b"), backup = root.appendingPathComponent("backup")
    for url in [library, second] { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    doc.revision = 1
    try DomainPackage(root: library.appendingPathComponent(doc.id.uuidString + ".grimoire")).save(doc)
    try PortableBackup.make(at: backup, notebooks: library, archives: root.appendingPathComponent("x"), brushes: root.appendingPathComponent("y"))
    _ = try PortableBackup.restore(from: backup, notebooks: second, archives: root.appendingPathComponent("x"), brushes: root.appendingPathComponent("y"))
    let restored = try DomainPackage(root: second.appendingPathComponent(doc.id.uuidString + ".grimoire")).load()
    precondition(restored.pages[1].scan == scan.scan && restored.pages[1].pdfBackground == bytes)
    print("PASS: scans survive notebook paper, setups, templates, save, backup and restore, and don't count as book pages")
}
```

- [ ] **Step 2:** Run the harness. Expected: compile error, `cannot find 'PageScan' in scope`.
- [ ] **Step 3: Implement the domain rules.** `setNotebookPaper` skips scans. A setup applied to a scan adds only its pen. `newPage(following:)` inherits from `paperSource(for:)`, keeps the source's section, and with no source starts from the notebook's defaults. `NotebookBook.pdfPages` leaves scans out.
- [ ] **Step 4: The call sites.** `canReflowNotebook` is `bookID == nil && !NotebookBook.pdfPages(model.document).isEmpty`, and `reflowNotebook` converts only those pages. "Open this page in the book" needs `NotebookBook.sourcePage(of:in:) != nil`. In Page settings a scan says "Scanned pages keep the size of the scan." in place of the PDF sentence. "Choose paper image" and "Custom paper for this page only…" are disabled on a scan, which would cover them.
- [ ] **Step 5:** Run all four checks. Expected: PASS, and the notebook format fixtures still open and save.
- [ ] **Step 6:** Commit: `Mark scanned pages and keep paper commands off them`.

### Task 4: From a picture to a page: size, turning, splitting

**Files:**
- Modify: `Domain/ScannedPage.swift`, `Domain/PageResolution.swift`, `Notebook/PDFNotebook.swift` (uses `fitPrintDPI`)
- Test: `Verification/ScannedPageTests.swift`

**Interfaces — Produces:**
- `enum ScanPaper: String, Codable, CaseIterable { a5 = "A5", a4 = "A4", letter = "US Letter", file = "As in the file" }`.
- `enum ScanDestination: Codable, Hashable { case notebook(UUID), new(String) }`.
- `struct ScanItem: Codable, Equatable, Identifiable` with `id`, `kind: Kind = .picture` (`picture`, `pdf`), `version: Version` (`file: String, width: Double, height: Double`, upright; pixels for a picture, points for a PDF), `whole: Version? = nil`, `usesWhole = false`, `turns = 0` (clockwise quarters), `crop = Crop()` (`x, y, width, height` as fractions of the picture before turning, y down), `paper = ScanPaper.a5`, `destination: ScanDestination? = nil`.
- On it: `source: Version`, `shown: (width: Double, height: Double)`, `canSplit: Bool`, `mutating turn()`, `mutating useWhole(_: Bool)` (also drops the crop), `split() -> [ScanItem]` (left, then right; the left half keeps the ID), `pageSize: (width: Double, height: Double)` in points, `pixels: (width: Int, height: Int)`.
- `ScanFiling.page(pdf: Data, item: ScanItem) throws -> DomainPage`: size from the item, mark set, one `.vectorInk()` layer; throws `DomainError.invalid` when no resolution fits.
- `DomainPage.fitPrintDPI() -> Bool` (mutating): the first of 300, 150, 72 that has `rasterPixels`.

The page's short side takes the paper's short side and the long side follows the picture. `.file` means the PDF's own size; for a picture it means A5.

- [ ] **Step 1: Write the failing test**, with `private func scanned(_ bytes: Data) -> DomainPage { try! ScanFiling.page(pdf: bytes, item: ScanItem(version: .init(file: "a.jpg", width: 1480, height: 2100))) }` replacing the stand-ins of Tasks 2 and 3.

```swift
func scanItemTest() throws {
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.01 }
    let mm = 72 / 25.4
    var tall = ScanItem(version: .init(file: "a.jpg", width: 3000, height: 4200))
    precondition(near(tall.pageSize.width, 148 * mm) && near(tall.pageSize.height, 207.2 * mm))
    precondition(tall.pixels.width == 1748 && tall.pixels.height == 2447, "300 dots per inch at most")
    precondition(!tall.canSplit && tall.split() == [tall])
    tall.paper = .a4; precondition(near(tall.pageSize.width, 210 * mm))
    tall.paper = .letter; precondition(near(tall.pageSize.width, 612))
    let small = ScanItem(version: .init(file: "a.jpg", width: 740, height: 1050))
    precondition(small.pixels.width == 740 && small.pixels.height == 1050, "never enlarged")
    // A PDF page keeps its own size until a paper is chosen.
    var pdf = ScanItem(kind: .pdf, version: .init(file: "a.pdf", width: 595, height: 842), paper: .file)
    precondition(pdf.pageSize == (595, 842))
    pdf.paper = .a5; precondition(near(pdf.pageSize.width, 148 * mm))
    // An open notebook: left page first, whichever way the photo lies.
    var spread = ScanItem(version: .init(file: "s.jpg", width: 4200, height: 3000))
    precondition(near(spread.pageSize.height, 148 * mm) && spread.canSplit)
    let halves = spread.split()
    precondition(halves.map(\.crop) == [.init(width: 0.5), .init(x: 0.5, width: 0.5)] && Set(halves.map(\.id)).count == 2)
    precondition(halves[0].shown == (2100, 3000) && near(halves[0].pageSize.width, 148 * mm) && !halves[0].canSplit)
    spread.version = .init(file: "s.jpg", width: 3000, height: 4200)
    spread.turn()
    precondition(spread.shown == (4200, 3000) && spread.split()[0].crop == .init(y: 0.5, height: 0.5), "turned clockwise, the foot is on the left")
    spread.turn(); spread.turn()
    precondition(spread.split()[0].crop == .init(height: 0.5))
    var turned = halves[1]; for _ in 0..<4 { turned.turn() }
    precondition(turned == halves[1])
    // The whole photo and back; a split is undone, because it was of the other picture.
    var photo = ScanItem(version: .init(file: "straight.jpg", width: 1000, height: 1400), whole: .init(file: "whole.jpg", width: 4000, height: 3000))
    photo.useWhole(true); precondition(photo.shown == (4000, 3000) && photo.source.file == "whole.jpg")
    photo = photo.split()[1]; photo.useWhole(false)
    precondition(photo.shown == (1000, 1400) && photo.crop == .init())
    // A strip far too long for a page is refused instead of breaking the notebook.
    let strip = ScanItem(version: .init(file: "r.jpg", width: 1, height: 9000))
    precondition((try? ScanFiling.page(pdf: Data([1]), item: strip)) == nil)
    print("PASS: scanned pages: paper size without stretching, 300 dpi at most, turning, splitting and the whole photo")
}
```

- [ ] **Step 2:** Run the harness. Expected: compile error, `cannot find 'ScanItem' in scope`.
- [ ] **Step 3:** Implement. Splitting a turned picture has to pick halves of the unturned one: by turns 0 to 3, the left half is x 0–½, y ½–1, x ½–1, y 0–½.
- [ ] **Step 4:** Run the harness. Expected: PASS.
- [ ] **Step 5:** Commit: `Work out a scan's page: size, turning and splitting`.

### Task 5: Pages that wait, and where they go

**Files:**
- Create: `Domain/ScanTray.swift`
- Modify: `Domain/ScannedPage.swift` (`ScanFiling`)
- Test: `Verification/ScannedPageTests.swift`

**Interfaces — Produces:**
- `struct ScanBatch: Codable, Equatable`: `static let maxPages = 100`, `items: [ScanItem]`, `added: [ScanItem]`, `mutating finish(_ ids: Set<UUID>)` (items to added), `mutating putBack()` (added to the front of items), `mutating releaseMissing(existing: Set<UUID>)` (a destination that is a notebook no longer there becomes nil).
- `struct ScanTray`: `init(notebooks: URL)` (folder `Scans waiting`), `url(_ file: String) -> URL`, `store(_ data: Data, ext: String) throws -> String`, `load() -> ScanBatch` (leaves out items whose picture is missing), `save(_ batch: ScanBatch) throws` (writes the list atomically, then deletes pictures that no item, waiting or added, uses).
- `ScanFiling.Group: Equatable { destination: ScanDestination; items: [UUID] }`; `groups(_ items: [ScanItem]) -> [Group]?` (nil while any page has no destination); `commands(_ pages: [DomainPage], in: DomainDocument, after: UUID?) -> [DomainCommand]` (`after` is the open page, or nil for the end); `arrived(_ pages: [UUID], in: DomainDocument?) -> Bool`; `message(_ counts: [(notebook: String?, pages: Int)]) -> String` (nil is "here").

- [ ] **Step 1: Write the failing test**

```swift
func scanFilingTest() throws {
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let tray = ScanTray(notebooks: root)
    precondition(tray.load() == ScanBatch(), "nothing waiting")
    let here = UUID(), moon = UUID()
    var batch = ScanBatch()
    for i in 0..<4 {
        let file = try tray.store(Data([UInt8(i)]), ext: "jpg")
        batch.items.append(ScanItem(version: .init(file: file, width: 1480, height: 2100), destination: .notebook(i < 2 ? here : moon)))
    }
    try tray.save(batch)
    // The app closed: everything is still there.
    precondition(ScanTray(notebooks: root).load() == batch)
    // A picture that went missing leaves the list; the others stay.
    try FileManager.default.removeItem(at: tray.url(batch.items[3].version.file))
    precondition(tray.load().items == Array(batch.items.prefix(3)))
    batch = tray.load()
    // Deleting a page deletes its picture; the picture of a split page stays while either half does.
    var spread = ScanItem(version: .init(file: try tray.store(Data([9]), ext: "jpg"), width: 2, height: 1), destination: .new("Herbs"))
    let halves = spread.split(); spread = halves[1]
    batch.items += halves; batch.items.remove(at: 3); try tray.save(batch)
    precondition(FileManager.default.fileExists(atPath: tray.url(spread.version.file).path))
    let gone = batch.items.remove(at: 0); try tray.save(batch)
    precondition(!FileManager.default.fileExists(atPath: tray.url(gone.version.file).path))
    // Notebooks in the order they first appear; a page with nowhere to go stops the lot.
    precondition(ScanFiling.groups(batch.items) == [.init(destination: .notebook(here), items: [batch.items[0].id]),
        .init(destination: .notebook(moon), items: [batch.items[1].id]), .init(destination: .new("Herbs"), items: [spread.id])])
    var lost = batch.items; lost[1].destination = nil
    precondition(ScanFiling.groups(lost) == nil)
    // A notebook deleted meanwhile: its pages ask for another, the rest keep theirs.
    var orphaned = batch; orphaned.releaseMissing(existing: [moon])
    precondition(orphaned.items.map { $0.destination == nil } == [true, false, false])
    // Added pages wait until the next scan, so Undo can put them back.
    batch.finish([batch.items[0].id]); try tray.save(batch)
    precondition(batch.items.count == 2 && tray.load() == batch)
    batch.putBack(); precondition(batch.items.count == 3 && batch.added.isEmpty)

    // In the open notebook: after the open page, in order, in its section, as one step.
    let section = NotebookSection(name: "Autumn")
    var doc = DomainDocument(); var first = DomainPage(); first.sectionID = section.id
    doc.sections = [section]; doc.pages = [first, DomainPage()]
    let pages = [scanned(Data([1])), scanned(Data([2]))]
    var history = try DomainHistory(document: doc)
    try history.execute(ScanFiling.commands(pages, in: doc, after: first.id))
    precondition(history.document.pages.map(\.id) == [first.id, pages[0].id, pages[1].id, doc.pages[1].id])
    precondition(history.document.pages[2].sectionID == section.id && history.document.selectedPageID == pages[0].id)
    precondition(ScanFiling.arrived(pages.map(\.id), in: history.document) && !ScanFiling.arrived(pages.map(\.id), in: doc) && !ScanFiling.arrived([pages[0].id], in: nil))
    history.undo(); precondition(history.document.pages == doc.pages)
    // In any other: at the end, without turning its page.
    try history.execute(ScanFiling.commands(pages, in: doc, after: nil))
    precondition(history.document.pages.suffix(2).map(\.id) == pages.map(\.id) && history.document.selectedPageID == doc.selectedPageID)

    precondition(ScanFiling.message([(nil, 1)]) == "Added 1 page here")
    precondition(ScanFiling.message([(nil, 2), ("Moon journal", 2)]) == "Added 2 pages here and 2 to Moon journal")
    precondition(ScanFiling.message([("Moon journal", 3), ("Herbs", 1), (nil, 2)]) == "Added 3 pages to Moon journal, 1 to Herbs and 2 here")
    print("PASS: scans wait on disk, go to the notebook of their topic in order, and can be put back")
}
```

- [ ] **Step 2:** Run the harness. Expected: compile error, `cannot find 'ScanTray' in scope`.
- [ ] **Step 3:** Implement as the interfaces say.
- [ ] **Step 4:** Run the harness. Expected: PASS.
- [ ] **Step 5:** Commit: `Keep scans on disk until they are filed in their notebooks`.

### Task 6: Camera, photos and files

**Files:**
- Create: `Notebook/ScanIntake.swift`, `Notebook/ScanCamera.swift`
- Modify: `project.yml`, `Grimoire.swiftpm/Package.swift`

**Interfaces:**
- Consumes: `ScanItem`, `ScanTray`, `ScanBatch` (Tasks 4 and 5), `PDFNotebook.ImportError`, `UnreadablePages.note`.
- Produces:
  - `struct ScanCamera: UIViewControllerRepresentable`, `init(finish: @escaping (Result<VNDocumentCameraScan?, Error>) -> Void)`, nil for Cancel; `static var available: Bool` is `VNDocumentCameraViewController.isSupported`.
  - `enum ScanIntake`, whose functions store in the tray and return the new items, without a destination:
    `camera(_ scan: VNDocumentCameraScan, tray: ScanTray, progress: (Int, Int) -> Void) async throws -> [ScanItem]`,
    `photo(_ data: Data, tray: ScanTray) async throws -> ScanItem`,
    `pdf(_ data: Data, tray: ScanTray) async throws -> (items: [ScanItem], skipped: [Int])`,
    `background(_ item: ScanItem, tray: ScanTray) async throws -> Data` (the finished one-page PDF),
    `preview(_ item: ScanItem, tray: ScanTray, maxPixels: Int) async -> UIImage?`.

- [ ] **Step 1: Permission.** `INFOPLIST_KEY_NSCameraUsageDescription` in `project.yml`, and `capabilities: [.camera(purposeString: …)]` after `supportedInterfaceOrientations` in `Package.swift`, both: "Scan the pages of your paper notebooks. Pictures stay on this iPad."
- [ ] **Step 2: Intake.** Camera pages and photos are stored upright as JPEG at quality 0.95, 4096 pixels at most on the long side, decoded with `CGImageSourceCreateThumbnailAtIndex` so a large photo is never fully in memory. For a photo, run `VNDetectDocumentSegmentationRequest`; when it finds a page with confidence of at least 0.8 covering at least a quarter of the photo, store the `CIPerspectiveCorrection` result as `version` and the photo as `whole`. Otherwise the photo is `version`. Each PDF page is stored as its own one-page PDF with `kind: .pdf, paper: .file`, under the same limits, locks and unreadable-page rules as `PDFNotebook.make`.
- [ ] **Step 3: The finished page.** A picture is decoded, cropped, turned, reduced to `item.pixels`, and made a PDF page with `PDFPage(image:options:)`, `mediaBox` = `pageSize`, `compressionQuality` 0.8. A PDF page isn't redrawn: turning sets its `rotation` and splitting its crop box.
- [ ] **Step 4:** One picture at a time, off the main thread, in an `autoreleasepool`. `Task.checkCancellation()` between pages.
- [ ] **Step 5:** Run all four checks. Expected: parse and lint report nothing. Say in the commit body that none of this has been compiled or run natively. Commit: `Bring in paper pages from the camera, photos and PDFs`.

### Task 7: The review screen, and adding the pages

**Files:**
- Create: `Notebook/ScanPagesSheet.swift` (added to `token_files` in `scripts/ci/polish-lint.sh`), `Notebook/ScanSession.swift`
- Modify: `Notebook/DomainWorkspace.swift`, `Notebook/DomainWorkspace+Layout.swift`, `Notebook/DomainWorkspace+Colors.swift`, `Notebook/ReleaseGallery.swift`, `Notebook/WorkspaceModel.swift` (`newNotebook(titled:pages:…)`), `Domain/NavigationMap.swift`
- Test: `Verification/NavigationMapTests.swift`, `UITests/FeaturePassTests.swift`, `UITests/WorkspaceTestSupport.swift`

**Interfaces:**
- Consumes: Tasks 4 to 6.
- Produces:
  - `@MainActor final class ScanSession: ObservableObject`, `static let shared`, so two windows never keep two lists: `@Published private(set) var batch: ScanBatch`, `attach(notebooks: URL)`, `change(_ edit: (inout ScanBatch) -> Void)` (saves the tray at once), `func add(to model: WorkspaceModel, after open: PageAddress?) async -> ScanOutcome`, `func undo(_ outcome: ScanOutcome, model: WorkspaceModel)`.
  - `struct ScanOutcome { var added: [(notebook: UUID, title: String, pages: [UUID], created: Bool)]; var problems: [String] }`.
  - `struct ScanRequest: Identifiable { let id = UUID(); let open: PageAddress? }` and `@State var scanning: ScanRequest?` on `DomainWorkspace`.
  - On `WorkspaceModel`: `newNotebook(titled:pages:paperFinish:grainPercent:format: NotebookPageFormat? = nil)`, stored as `newPageFormat`; and `func file(_ commands: [DomainCommand], pages: [UUID], in id: UUID) -> Bool`, which applies them, saves in the window that edits that notebook, and answers with `ScanFiling.arrived(pages, in: try? package(id).load())`.

- [ ] **Step 1: The map test.** `pageMenu` counts become `[5, 7, 3]`; add `precondition(NavigationMap.path("Scan paper pages") == "Page menu › Scan paper pages")` and `!NavigationMap.closesShell("page.scan")`. Run the harness: it fails. Add `("Scan paper pages", "doc.viewfinder", "page.scan")` to `.pageMenu(.add)` after Clip a photo and to `.libraryHeader` after Import. The harness passes.
- [ ] **Step 2: Entry points.** The palette command `page.scan` (keywords scan, camera, digitize, photo, picture, pdf, paper, import), the ⋯ row it draws, and "Scan paper pages…" under Import… in the Library's New menu. From a notebook `open` is its open page; over Home or the Library it is nil. Saved waiting pages show as soon as the screen opens.
- [ ] **Step 3: The screen**, as sketched in the spec. Camera shows only when `ScanCamera.available`. With camera access refused it stays, and explains: "Allow the camera in Settings to scan here. Photos and Files work without it.", with *Open Settings*. New items take the open notebook as destination. With none open, the first pages ask once, "Which notebook are these for?", with every notebook and *New notebook*, and the answer goes to all of them. New pictures take the paper last chosen (`@AppStorage("grimoire.scan.paper")`, A5 at first). Paper size, Send to…, Rotate, Use the whole photo, Split and Delete act on the selected pages; Paper size with nothing selected acts on all. "As in the file" is offered only while one of them is a PDF. A different paper among them reads "Mixed". The hundredth page is the last: "Add these first, then scan more."
- [ ] **Step 4: Names and targets.** Each page is one element: "Page 2 of 4, to Moon journal", a selected trait, and actions Move earlier, Move later, Rotate, Delete. Dragging is never the only way. At accessibility text sizes the grid is one column. Cancel asks "Discard 4 pages?" with *Discard* and *Keep for later*; the second closes and leaves them waiting.
- [ ] **Step 5: Adding.** Add is disabled while `ScanFiling.groups` is nil. Check space with `StorageGuard` (`.importing`, the size of the files in use). Then, per group: make each background and page; a page that can't be made stays, with "Page 3 is too long or narrow for a notebook page. Split it or choose the whole photo."; `model.file(commands, pages:, in:)`, or `newNotebook` with `format` from the first page's paper. Only when the pages are in the saved notebook do its items `finish`. Otherwise they stay with "“Moon journal” couldn't be saved, so its pages are still here." When that notebook is being edited in another window: "“Moon journal” is open in another window. Add these pages there, or close that window." When the screen opens, and again before adding, `releaseMissing(existing: Set(model.books))`.
- [ ] **Step 6: Afterward.** With nothing left waiting the screen closes. From the Library, the first notebook opens at its first new page. The toast says `ScanFiling.message`, with Undo: `removePages` in each notebook, `trashNotebook` for one it created, then `putBack`, so the pictures wait again. `added` is emptied the next time pages are brought in.
- [ ] **Step 7: UI test.** In the simulator only, `-grimoire.uitest.scans YES` puts three drawn A5 pages in the tray (as `seedTestBookIfAsked` does for its book). `testScannedPagesGoToTheirNotebooks`: open ⋯ › Scan paper pages, select the third page, Send to… › New notebook "Moon", Add 3 pages; expect the toast "Added 2 pages here and 1 to Moon" and two more pages here; tap Undo; expect the first count, and three pages waiting when the screen opens again. Add "Scan paper pages" to the ⋯ list `test2205` checks and to the menu names in `WorkspaceTestSupport.swift`.
- [ ] **Step 8:** Run all four checks. Commit: `Review scanned pages and send each to its notebook`.

### Task 8: Help, notes and the first iPad test

**Files:**
- Create: `Docs/ADR/015.md`
- Modify: `Notebook/HelpGuide.swift`, `Domain/FeatureTour.swift`, `Notebook/GestureGuide.swift` (`WhatsNew`), and in `Docs/`: `DATA_CONTRACT.md`, `DOCUMENT_FORMAT.md`, `TEST_PLAN.md`, `Release-Notes.md`, `Development-Roadmap.md`

- [ ] **Step 1: Help and tour.** Help, Pages and paper: "Scan paper pages", place "Page menu › Scan paper pages", how: "Use the camera, photos or a PDF. Each page can go to a different notebook. Write over it with any pen; the eraser never touches the paper's own ink. Search doesn't read scans yet." A tour step and a What's new page with the same facts.
- [ ] **Step 2: ADR 015**: the scan as a PDF background with a mark, the two alternatives and why not, the tray, and the rules of Task 3. Data contract and format: `scan`, `Scans waiting`.
- [ ] **Step 3: `TEST_PLAN.md`**, "Scan paper pages", all Pending: every line of the spec's "On the iPad" list except the reading trial, and also: the scanner's Cancel button on iPadOS 26, from TestFlight; a page scanned by camera looks sharp at normal zoom and takes about 1 MB (Settings › Storage before and after ten pages); an open A5 notebook photographed whole and split; Undo after adding to two notebooks; VoiceOver and the largest text size on the review screen.
- [ ] **Step 4:** Release notes get a What to Test section for this build; the roadmap says it is built in source.
- [ ] **Step 5:** Run all four checks. Commit: `Explain scanning in help, notes and the test plan`. Push.

**Stop here.** Tell the owner what is ready to test and what was not checked. Stage 2 starts only when the owner has tried reading on five of their own pages (photograph a page, open it in Photos, and try to select its text) and says it is good enough.

---

## Stage 2: finding their words

### Task 9: A scan's words, apart from the ink

**Files:**
- Create: `Domain/ScanWords.swift`
- Modify: `Domain/UnifiedSearch.swift` (`build`, `recognition`), `Domain/NotebookIndex.swift` (`SearchCorpus.build`), `Domain/NotebookTools.swift` (backup and restore), `Notebook/DomainWorkspace+Sorting.swift` (`sendPages`), `Notebook/WorkspaceModel.swift` (327, a loose sheet's move; `duplicateNotebook`), `Notebook/DomainWorkspace+PageCard.swift` (`loadHandwrittenThemes`)
- Test: `Verification/ScannedPageTests.swift`

**Interfaces — Produces:**
- `DomainPackage.scanWords: RecognitionStore` in `scan-words-v1`. A record is filed under the scan's `id`, which is also its fingerprint, as `uuidString`.
- `ScanWords.load(_ page: DomainPage, from: RecognitionStore) -> RecognitionRecord?`; `ScanWords.copy(_ pages: [DomainPage], from: RecognitionStore, to: RecognitionStore)`.
- `struct PageReading { ink, scan: RecognitionRecord? }`: `static load(_ page:, package:, fingerprint: (DomainPage) -> String?)`, `isUnread(_ page: DomainPage) -> Bool`, `merged: RecognitionRecord?` (the scan's text, alternatives and lines first, then the ink's).
- `UnifiedCorpus.readings(root:doc:fingerprint:) -> [UUID: PageReading]`; `recognition` returns their `merged`, so Search, themes and the theme graph need no other change.

- [ ] **Step 1: Write the failing test**

```swift
func scanWordsTest() throws {
    let root = scratch(); defer { try? FileManager.default.removeItem(at: root) }
    let library = root.appendingPathComponent("a"), second = root.appendingPathComponent("b"), backup = root.appendingPathComponent("backup")
    for url in [library, second] { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    var page = scanned(Data([1])); page.name = "Scan"
    var doc = DomainDocument(); doc.pages = [page]; doc.revision = 1
    let package = DomainPackage(root: library.appendingPathComponent(doc.id.uuidString + ".grimoire"))
    try package.save(doc)
    func corpus(_ d: DomainDocument, ink: String = "f") -> (items: [SearchItem], unreadable: Int, readers: [UUID: Set<UUID>], unread: [PageAddress]) {
        UnifiedCorpus.build(notebooks: library, current: d, others: []) { _ in ink }
    }
    func finds(_ word: String, _ d: DomainDocument) -> Bool { !SearchIndex(corpus(d).items).search(SearchQuery(word)).isEmpty }
    let here = PageAddress(notebookID: doc.id, pageID: page.id)
    precondition(corpus(doc).unread == [here], "a new scan has not been read")
    let id = page.scan!.id
    // A scan with no words on it was still read, so it is not counted again.
    try package.scanWords.save(RecognitionRecord(fingerprint: id.uuidString, text: "", language: "English"), page: id)
    precondition(corpus(doc).unread.isEmpty)
    let line = RecognizedLine(text: "alecrim #lua", x: 10, y: 20, width: 90, height: 12)
    try package.scanWords.save(RecognitionRecord(fingerprint: id.uuidString, text: "alecrim #lua", language: "Portuguese", lines: [line]), page: id)
    precondition(corpus(doc).unread.isEmpty && finds("alecrim", doc) && finds("#lua", doc))
    // Writing on the scan leaves the paper's words where they were, and only the new ink is unread.
    var layer = DomainLayer(name: "Ink", kind: .ink); layer.payload = Data(repeating: 1, count: 300)
    doc.pages[0].layers.append(layer)
    precondition(finds("alecrim", doc) && corpus(doc).unread == [here])
    try package.recognitionStore.save(RecognitionRecord(fingerprint: "f", text: "sage", language: "English"), page: page.id)
    precondition(finds("alecrim", doc) && finds("sage", doc) && corpus(doc).unread.isEmpty)
    let both = PageReading.load(doc.pages[0], package: package) { _ in "f" }.merged!
    precondition(both.text == "alecrim #lua\nsage" && both.lines == [line])
    precondition(UnifiedCorpus.recognition(root: library, doc: doc) { _ in "changed" }[page.id]?.text == "alecrim #lua")
    precondition(SearchCorpus.build(notebooks: library, current: doc, others: []) { _ in "f" }.entries.contains { $0.content.contains("alecrim") })
    // A duplicate and a page sent elsewhere keep the words.
    precondition(ScanWords.load(doc.pages[0].duplicated(), from: package.scanWords)?.text == "alecrim #lua")
    let sent = DomainPackage(root: root.appendingPathComponent("sent"))
    ScanWords.copy(doc.pages, from: package.scanWords, to: sent.scanWords)
    precondition(ScanWords.load(doc.pages[0], from: sent.scanWords)?.text == "alecrim #lua")
    // Backed up and restored with the notebook.
    try PortableBackup.make(at: backup, notebooks: library, archives: root.appendingPathComponent("x"), brushes: root.appendingPathComponent("y"))
    _ = try PortableBackup.restore(from: backup, notebooks: second, archives: root.appendingPathComponent("x"), brushes: root.appendingPathComponent("y"))
    let restored = DomainPackage(root: second.appendingPathComponent(doc.id.uuidString + ".grimoire"))
    precondition(ScanWords.load(page, from: restored.scanWords)?.lines == [line])
    print("PASS: a scan's words are found, kept apart from the ink over them, counted until read, sent, backed up and restored")
}
```

- [ ] **Step 2:** Run the harness. Expected: compile error, no member `scanWords`.
- [ ] **Step 3:** Implement. Backups keep the records in `ScanWords/<notebook ID>/`; a backup without that folder restores as today. `sendPages`, the loose sheet's move and `duplicateNotebook` call `ScanWords.copy` once the pages have arrived.
- [ ] **Step 4:** Run the harness. Expected: PASS, and "search counts the handwriting it has not read" still passes.
- [ ] **Step 5:** Commit: `Search a scan's words apart from the ink over them`.

### Task 10: Reading the scans

**Files:**
- Modify: `Notebook/IntelligentNotebook.swift`, `Notebook/ScanSession.swift`
- Test: `UITests/FeaturePassTests.swift`

**Interfaces:**
- Consumes: `PageReading`, `ScanWords` (Task 9).
- Produces: `ScanReader.read(_ page: DomainPage, language: String) async throws -> RecognitionRecord`; `@MainActor final class ScanReadingQueue`, `static let shared`, `add(_ pages: [PageAddress], model: WorkspaceModel, language: String)`.

- [ ] **Step 1: Reading.** If the PDF page's own text has at least three letters or digits, use it, with no lines. Otherwise draw the background alone, 3200 pixels at most on the long side, and use `HandwritingVision`. No words is a result too: save an empty record.
- [ ] **Step 2: `HandwritingReader.read`** loads a `PageReading` and reads what is missing: ink only when the page has recognizable artwork, the scan only when it has a mark. "Read them now" in Search then covers scans.
- [ ] **Step 3: The queue.** `ScanSession.add` hands it the pages that arrived. It reads one at a time at utility priority and waits for `PencilPreviewActivity.isIdle` before each. It shows nothing and reports no error: a page it couldn't read stays in Search's count.
- [ ] **Step 4: Recognize handwriting** shows "On the paper" and "Written on the iPad", each only when it applies, each with its own editor and *Save corrected text*. *Recognize this page* and *Index all pages in this notebook* read both. The footer says: "Reading stays on your device. It may miss words, joined-up handwriting most of all. Pages of an imported PDF are not read here."
- [ ] **Step 5: UI test.** With the test scans, whose drawn text includes "rosemary": add them, open Search, read them if asked, search "rosemary", expect one page.
- [ ] **Step 6:** Run all four checks. Commit: `Read scanned pages for search, in the background`.

### Task 11: Say what search can now do

**Files:** `Notebook/HelpGuide.swift`, `Domain/FeatureTour.swift`, `Docs/ADR/015.md`, `Docs/DATA_CONTRACT.md`, `Docs/TEST_PLAN.md`, `Docs/Release-Notes.md`, `Docs/Development-Roadmap.md`

- [ ] **Step 1:** Help's last sentence becomes "Search may find words written on the paper, as far as the iPad can read them."
- [ ] **Step 2:** `TEST_PLAN.md`, all Pending: the spec's reading trial (five pages, ten words, how many found); a #theme written on paper; writing over a scan while it is being read, with no lag; words still found after sending the page to another notebook and after restoring a backup.
- [ ] **Step 3:** ADR 015, the data contract, the release notes and the roadmap cover the words.
- [ ] **Step 4:** Run all four checks. Commit: `Help and test plan for finding words on scanned pages`. Push.

## After the last task

- Read the whole branch against the spec, "Done when" and "Rules that protect the scan" first.
- Tell the owner plainly that the Xcode build, the simulator tests and the iPad were not checked, then offer the pull request to `main`.
