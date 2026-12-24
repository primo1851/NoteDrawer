# Importing Templates and Tap Areas Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Imported PDFs keep working links and checkboxes, PDF pages and template files can be imported as templates, and any page can carry tap areas that go to a page, open a website, or tick.

**Architecture:** A new optional `tapAreas` field on `DomainPage` carries every interactive rectangle. Domain code (Foundation-only, Linux-testable) owns the model, validation, PDF-to-page geometry, link resolution, template rules, template files and Actions integration. The Features layer reads PDFKit annotations into plain values, routes finger taps on the canvas, draws ticks, and adds the editor and import screens.

**Tech Stack:** Swift 5 language mode, SwiftUI/UIKit, PDFKit (Features only), domain harness in `Grimoire.swiftpm/Verification`, XCUITest in `UITests/`.

**Spec:** `docs/superpowers/specs/2026-12-20-template-import-interactive-design.md`

## Global Constraints

- Domain files in `Grimoire.swiftpm/Sources/Core/Domain` import Foundation only; they must compile with `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift` on Linux.
- At most 500 tap areas per page; `label` at most 200 characters; web targets only `http`, `https`, `mailto`, at most 2,000 characters.
- Existing limits unchanged: 100 pages and 100 MB per PDF import, 200 templates (`TemplateLibrary.maxCount`), 40 MB per template (`PageTemplate.maxBytes`).
- At most 100 templates per Template-from-PDF import.
- Template file: `<Name>.template.json`, top-level `{"grimoireTemplate": 1, "template": <PageTemplate>}`.
- Older notebooks without `tapAreas` open unchanged; the field is optional and nil when empty.
- Websites are never opened without the "Open <host> in Safari?" confirmation.
- A Pencil stroke in any writing tool never follows or ticks a tap area.
- No flash animation when Reduce Motion is on.
- Copy follows `Documentation/Engineering/DESIGN_SYSTEM.md`; British spelling as in the existing UI.

## Review Focus

1. A link annotation on a rotated (90/270) or cropped PDF page lands on the wrong spot → the tap area must cover the printed tab. Pinned in Task 2 (`pdfRectConversionTest` covers all four rotations and a crop-box offset).
2. A `.page` target whose page was deleted, or a page moved to another notebook → tap does nothing and the area reads "Linked page is gone", no crash. Pinned in Task 1 (`missingTarget`) and Task 7 (hit result `.missingPage`).
3. A hostile or broken PDF/template file (NaN rectangles, 10,000 annotations, `javascript:` URLs, oversized JSON) → rejected or trimmed before reaching a notebook. Pinned in Task 1 validation, Task 2 (`resolve` caps at 500 and drops bad schemes) and Task 5 (oversized and invalid files rejected).
4. Ticking a checkbox from Actions after the area was deleted or already ticked on the page → no change, no stale overwrite. Pinned in Task 6 (`toggling` returns nil when state differs).
5. Overlapping tap areas → the topmost (last in the array) wins, deterministically. Pinned in Task 7 (`hit` test with overlap).

---

### Task 1: Tap area model and validation

**Files:**
- Create: `Grimoire.swiftpm/Sources/Core/Domain/TapAreas.swift`
- Modify: `Grimoire.swiftpm/Sources/Core/Domain/DocumentDomain.swift` (add `var tapAreas: [PageTapArea]? = nil` to `DomainPage` after `objectLinks`; call validation in `DomainDocument.validate()` per page)
- Test: `Grimoire.swiftpm/Verification/TapAreaTests.swift`, wired in `Verification/main.swift` after `deepLinkTest()`

**Interfaces:**
- Produces:
  - `struct PageTapArea: Codable, Equatable, Identifiable` with `enum Action: Codable, Equatable { case page(UUID), web(String), checkbox(done: Bool) }`, fields `id: UUID`, `x, y, width, height: Double`, `action: Action`, `label: String?`
  - `enum TapAreas` with `static let maxPerPage = 500`, `static let maxLabel = 200`, `static let maxWeb = 2000`, `static let schemes = ["http", "https", "mailto"]`
  - `static func allowedWeb(_ text: String) -> Bool`
  - `static func valid(_ areas: [PageTapArea]?, pageWidth: Double, pageHeight: Double) -> Bool`
  - `extension DomainPage { func missingTarget(_ area: PageTapArea, in document: DomainDocument) -> Bool }` (true only for `.page` whose ID is not in `document.pages`)

- [ ] **Step 1: Write the failing test `tapAreaModelTest()`**

```swift
func tapAreaModelTest() {
    let w = 595.0, h = 842.0
    let ok = PageTapArea(x: 10, y: 10, width: 40, height: 20, action: .web("https://example.com"), label: "Site")
    precondition(TapAreas.valid([ok], pageWidth: w, pageHeight: h))
    precondition(TapAreas.valid(nil, pageWidth: w, pageHeight: h))
    for bad in [PageTapArea(x: .nan, y: 0, width: 1, height: 1, action: .checkbox(done: false)),
                PageTapArea(x: 0, y: 0, width: 0, height: 5, action: .checkbox(done: false)),
                PageTapArea(x: 700, y: 900, width: 5, height: 5, action: .checkbox(done: false)),
                PageTapArea(x: 0, y: 0, width: 5, height: 5, action: .web("javascript:alert(1)")),
                PageTapArea(x: 0, y: 0, width: 5, height: 5, action: .checkbox(done: false), label: String(repeating: "a", count: 201))] {
        precondition(!TapAreas.valid([bad], pageWidth: w, pageHeight: h))
    }
    precondition(TapAreas.valid([PageTapArea(x: -5, y: -5, width: 10, height: 10, action: .checkbox(done: true))], pageWidth: w, pageHeight: h), "partly on the page is fine")
    precondition(!TapAreas.valid(Array(repeating: ok, count: 501), pageWidth: w, pageHeight: h))
    precondition(TapAreas.allowedWeb("mailto:a@b.c") && !TapAreas.allowedWeb("file:///etc") && !TapAreas.allowedWeb("https://" + String(repeating: "x", count: 2000)))
    // In a document: validation, round trip, duplicate, missing target.
    var doc = DomainDocument(); var a = DomainPage(); var b = DomainPage()
    a.tapAreas = [PageTapArea(x: 1, y: 1, width: 9, height: 9, action: .page(b.id))]
    doc.pages = [a, b]; try! doc.validate()
    let decoded = try! JSONDecoder().decode(DomainDocument.self, from: JSONEncoder().encode(doc))
    precondition(decoded == doc)
    precondition(a.duplicated().tapAreas == a.tapAreas, "a copy keeps its areas and targets")
    precondition(!a.missingTarget(a.tapAreas![0], in: doc))
    doc.pages = [a]; precondition(a.missingTarget(a.tapAreas![0], in: doc), "deleted target reads as gone")
    a.tapAreas![0].x = .infinity; doc.pages = [a]
    do { try doc.validate(); preconditionFailure("non-finite area accepted") } catch {}
    print("PASS: tap areas validate, round-trip, duplicate and report missing targets")
}
```

- [ ] **Step 2: Run the harness to verify it fails**

Run (from `Grimoire.swiftpm/`): `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o /tmp/grimoire-verification && /tmp/grimoire-verification`
Expected: compile error "cannot find 'PageTapArea' in scope". If no Swift toolchain is installed locally, push the branch and read the **Domain harness** job in CI instead.

- [ ] **Step 3: Implement `PageTapArea`, `TapAreas` and the `DomainPage` field**

"On the page" means the rectangle intersects `0...pageWidth × 0...pageHeight`. Validation goes in the existing per-page guard in `validate()`.

- [ ] **Step 4: Run the harness to verify it passes**

Expected: `PASS: tap areas validate, round-trip, duplicate and report missing targets` and the harness completes.

- [ ] **Step 5: Commit**

```bash
git add Grimoire.swiftpm/Sources/Core/Domain/TapAreas.swift Grimoire.swiftpm/Sources/Core/Domain/DocumentDomain.swift Grimoire.swiftpm/Verification/TapAreaTests.swift Grimoire.swiftpm/Verification/main.swift
git commit -m "Tap areas on pages: model and validation"
```

---

### Task 2: PDF link geometry and resolution (domain)

**Files:**
- Create: `Grimoire.swiftpm/Sources/Core/Domain/PDFLinks.swift`
- Test: `Grimoire.swiftpm/Verification/PDFLinkTests.swift`, wired after `tapAreaModelTest()`

**Interfaces:**
- Consumes: `PageTapArea`, `TapAreas` (Task 1)
- Produces:
  - `struct PDFRect: Equatable { var x, y, width, height: Double }` (PDF user space, bottom-left origin)
  - `struct PDFFoundLink: Equatable { enum Target: Equatable { case page(Int), url(String), checkbox(on: Bool) }; var rect: PDFRect; var target: Target; var name: String? }` (`page` is a 0-based source page index)
  - `enum PDFLinks`:
    - `static func pageRect(_ r: PDFRect, cropBox: PDFRect, rotation: Int) -> (x: Double, y: Double, width: Double, height: Double)` — page points, top-left origin, after rotation (0/90/180/270; other values normalised mod 360)
    - `static func resolve(_ links: [[PDFFoundLink]], cropBoxes: [PDFRect], rotations: [Int], pageIDs: [UUID?], forTemplate: Bool) -> [[PageTapArea]]` — one array per source page; `pageIDs[i] == nil` means page `i` was skipped; drops links to skipped pages, disallowed URLs, and (when `forTemplate`) every `.page` link; clears checkboxes to not done when `forTemplate`; keeps at most 500 per page; `name` becomes `label` (trimmed to 200)

- [ ] **Step 1: Write the failing test `pdfRectConversionTest()`**

```swift
func pdfRectConversionTest() {
    let crop = PDFRect(x: 0, y: 0, width: 600, height: 800)
    let link = PDFRect(x: 10, y: 700, width: 50, height: 20)   // near the top-left in PDF space
    func eq(_ a: (x: Double, y: Double, width: Double, height: Double), _ b: (Double, Double, Double, Double)) -> Bool {
        abs(a.x - b.0) < 1e-9 && abs(a.y - b.1) < 1e-9 && abs(a.width - b.2) < 1e-9 && abs(a.height - b.3) < 1e-9
    }
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: 0), (10, 80, 50, 20)))
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: 90), (80, 10, 20, 50)))
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: 180), (540, 700, 50, 20)))
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: 270), (700, 540, 20, 50)))
    precondition(eq(PDFLinks.pageRect(link, cropBox: crop, rotation: -270), (80, 10, 20, 50)))
    let offset = PDFRect(x: 100, y: 50, width: 600, height: 800)
    precondition(eq(PDFLinks.pageRect(PDFRect(x: 110, y: 750, width: 50, height: 20), cropBox: offset, rotation: 0), (10, 80, 50, 20)))

    let ids: [UUID?] = [UUID(), nil, UUID()]
    let found: [[PDFFoundLink]] = [[
        PDFFoundLink(rect: link, target: .page(2), name: "March"),
        PDFFoundLink(rect: link, target: .page(1), name: nil),                 // skipped page
        PDFFoundLink(rect: link, target: .url("javascript:x()"), name: nil),
        PDFFoundLink(rect: link, target: .url("https://example.com"), name: nil),
        PDFFoundLink(rect: link, target: .checkbox(on: true), name: "Call Sam"),
    ], [], Array(repeating: PDFFoundLink(rect: link, target: .checkbox(on: false), name: nil), count: 600)]
    let boxes = [crop, crop, crop], rots = [0, 0, 0]
    let notebook = PDFLinks.resolve(found, cropBoxes: boxes, rotations: rots, pageIDs: ids, forTemplate: false)
    precondition(notebook[0].map(\.action) == [.page(ids[2]!), .web("https://example.com"), .checkbox(done: true)])
    precondition(notebook[0][0].label == "March" && notebook[0][2].label == "Call Sam")
    precondition(notebook[2].count == 500, "capped per page")
    let template = PDFLinks.resolve(found, cropBoxes: boxes, rotations: rots, pageIDs: ids, forTemplate: true)
    precondition(template[0].map(\.action) == [.web("https://example.com"), .checkbox(done: false)])
    print("PASS: PDF link rectangles in every rotation, and links resolved for notebooks and templates")
}
```

- [ ] **Step 2: Run the harness to verify it fails** (same command as Task 1; expected: "cannot find 'PDFRect' in scope")

- [ ] **Step 3: Implement `PDFLinks.pageRect` and `PDFLinks.resolve` in `PDFLinks.swift`**

`pageRect`: subtract the crop-box origin, flip y against the crop-box height, then rotate the unrotated page rectangle clockwise by `rotation` into the displayed page (which is `height × width` for 90/270), matching how `PDFNotebook.make` sizes sideways pages.

- [ ] **Step 4: Run the harness to verify it passes** (expected: the PASS line above)

- [ ] **Step 5: Commit**

```bash
git add Grimoire.swiftpm/Sources/Core/Domain/PDFLinks.swift Grimoire.swiftpm/Verification/PDFLinkTests.swift Grimoire.swiftpm/Verification/main.swift
git commit -m "PDF link rectangles and targets for tap areas"
```

---

### Task 3: Read links when a PDF is imported as a notebook

**Files:**
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/PDFNotebook.swift`
- Create: `UITests/Fixtures/linked-two-pages.pdf` (page 1 has a link annotation at PDF rect x 50, y 700, 200 × 60 to page 2, and a checkbox widget named "Call Sam"; page 2 plain). Generate it with a short script kept in `scripts/fixtures/make-linked-pdf.swift` that uses PDFKit on macOS (`PDFAnnotation(bounds:forType:.link)` with a `PDFActionGoTo`, and a `.widget` with `widgetFieldType = .button`, `widgetControlType = .checkBoxControl`).
- Modify: `project.yml` so the fixture is in the UI test bundle's resources.

**Interfaces:**
- Consumes: `PDFFoundLink`, `PDFRect`, `PDFLinks.resolve(...)` (Task 2)
- Produces: `static func links(on page: PDFPage, in document: PDFDocument) -> [PDFFoundLink]` in `PDFNotebook`; `PDFNotebook.make` sets `tapAreas` on every kept page (nil when empty). Task 8 reuses `links(on:in:)`.

- [ ] **Step 1: Implement `links(on:in:)`**

Read `page.annotations`: `.link` subtype with `destination?.page` → `document.index(for:)` → `.page(index)`; with `url` or `action as? PDFActionURL` → `.url(absoluteString)`; widget with `widgetControlType == .checkBoxControl` → `.checkbox(on: buttonWidgetState == .onState)`, `name = fieldName`. Ignore everything else.

- [ ] **Step 2: Resolve after the page loop**

Collect `links`, crop boxes and rotations for every source page; keep `pageIDs` with `nil` for skipped pages; call `PDFLinks.resolve(..., forTemplate: false)` and assign to the kept pages.

- [ ] **Step 3: Verify the build**

Run (macOS): `xcodegen generate && xcodebuild build -project Grimoire.xcodeproj -scheme Grimoire -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO`
Expected: `** BUILD SUCCEEDED **`. Without a Mac, push and read the **iPad app (Xcode, unsigned)** CI job.

- [ ] **Step 4: Commit**

```bash
git add Grimoire.swiftpm/Sources/Features/Notebook/PDFNotebook.swift UITests/Fixtures/linked-two-pages.pdf scripts/fixtures/make-linked-pdf.swift project.yml
git commit -m "Keep PDF links and checkboxes as tap areas on import"
```

(The behaviour is proven end to end by the UI test in Task 10.)

---

### Task 4: Templates carry PDF paper and tap areas

**Files:**
- Modify: `Grimoire.swiftpm/Sources/Core/Domain/PageTemplates.swift`
- Test: `Grimoire.swiftpm/Verification/TemplatePDFTests.swift`, wired after `pdfRectConversionTest()`

**Interfaces:**
- Consumes: `PageTapArea` (Task 1)
- Produces:
  - `PageTemplate.init(from:)` keeps `pdfBackground` and `tapAreas`, drops `.page` areas, clears checkboxes to not done; `tapAreas` nil if none remain.
  - `PageTemplate.valid` no longer requires `page.pdfBackground == nil` (still requires `paperAsset == nil`), and requires `TapAreas.valid(page.tapAreas, ...)`.
  - `static func fromPDFPage(name: String, collection: String, pdfPage: Data, width: Double, height: Double, printDPI: Int?, tapAreas: [PageTapArea]) -> PageTemplate` — page with `pdfBackground = pdfPage`, the size and DPI, one empty layer named "Writing" of the default writing kind (as `PDFNotebook.make` uses for "Annotations"), and the areas passed in.
  - `instantiate(context:values:)` gives each copied area a new `id`.

- [ ] **Step 1: Write the failing test `templatePDFTest()`**

```swift
func templatePDFTest() {
    var source = DomainPage(); source.pdfBackground = Data("%PDF-1.4 fake".utf8)
    let other = UUID()
    source.tapAreas = [PageTapArea(x: 0, y: 0, width: 10, height: 10, action: .page(other)),
                       PageTapArea(x: 20, y: 0, width: 10, height: 10, action: .checkbox(done: true), label: "Water"),
                       PageTapArea(x: 40, y: 0, width: 10, height: 10, action: .web("https://example.com"))]
    let t = PageTemplate(name: "Day", collection: "Planning", from: source)
    precondition(t.valid && t.page.pdfBackground == source.pdfBackground)
    precondition(t.page.tapAreas!.map(\.action) == [.checkbox(done: false), .web("https://example.com")])
    let made = PageTemplate.fromPDFPage(name: "P1", collection: "Planning", pdfPage: Data("%PDF".utf8), width: 595, height: 842, printDPI: 300,
                                        tapAreas: [PageTapArea(x: 1, y: 1, width: 5, height: 5, action: .checkbox(done: false))])
    precondition(made.valid && made.page.layers.count == 1 && made.page.width == 595)
    let ctx = TemplateContext(date: Date(), dateText: "", timeText: "", weekdayText: "", pageNumber: 1, notebook: "N")
    let page = made.instantiate(context: ctx, values: [:])
    precondition(page.pdfBackground == made.page.pdfBackground && page.tapAreas?.count == 1)
    precondition(page.tapAreas![0].id != made.page.tapAreas![0].id, "each page gets its own area ids")
    print("PASS: templates keep PDF paper and tap areas, without page links or ticks")
}
```

- [ ] **Step 2: Run the harness to verify it fails** (expected: "no member 'fromPDFPage'")
- [ ] **Step 3: Implement the changes listed in Interfaces**
- [ ] **Step 4: Run the harness to verify it passes**
- [ ] **Step 5: Commit** — `git commit -m "Templates keep PDF paper and tap areas"` with the three files.

---

### Task 5: Template files

**Files:**
- Create: `Grimoire.swiftpm/Sources/Core/Domain/TemplateFile.swift`
- Test: `Grimoire.swiftpm/Verification/TemplateFileTests.swift`, wired after `templatePDFTest()`

**Interfaces:**
- Consumes: `PageTemplate`, `TemplateLibrary` (existing), `CorrespondenceTable` (existing)
- Produces:
  - `enum TemplateFile`
    - `static func encode(_ t: PageTemplate) throws -> Data` — `{"grimoireTemplate": 1, "template": ...}`
    - `static func decode(_ data: Data, tables: [CorrespondenceTable]) throws -> PageTemplate` — throws `TemplateFile.Failure.notTemplate` when the key is missing, `.tooLarge` above `PageTemplate.maxBytes`, `.invalid` when `!valid`; drops `table` from choice fields whose table ID isn't in `tables` (and drops the field type if that leaves a choice field with no choices)
    - `static func isTemplate(_ data: Data) -> Bool` — cheap check used by the general importer
    - `static func fileName(for t: PageTemplate) -> String` — `"<name>.template.json"` with `/` and `:` replaced by `-`
    - `enum Conflict { case replace, keepBoth }`; `static func adding(_ t: PageTemplate, to existing: [PageTemplate], conflict: Conflict) -> PageTemplate` — no clash: unchanged; `.replace`: unchanged (same ID); `.keepBoth`: new `id`, name + " (imported)"
    - `enum Failure: LocalizedError { case notTemplate, tooLarge, invalid }` with messages "This file isn't a Grimoire template.", "This template is larger than 40 MB.", "This template file is damaged and can't be imported."

- [ ] **Step 1: Write the failing test `templateFileTest()`**

```swift
func templateFileTest() {
    var t = StarterTemplates.all[0]
    t.fieldTypes = ["Herb": TemplateField(kind: .choice, choices: nil, table: UUID())]
    let data = try! TemplateFile.encode(t)
    precondition(TemplateFile.isTemplate(data) && !TemplateFile.isTemplate(Data("{}".utf8)))
    let back = try! TemplateFile.decode(data, tables: [])
    precondition(back.id == t.id && back.page == t.page)
    precondition(back.fieldTypes?["Herb"] == nil, "a choice field whose table is missing and has no choices is dropped")
    do { _ = try TemplateFile.decode(Data("{\"a\":1}".utf8), tables: []); preconditionFailure() } catch TemplateFile.Failure.notTemplate {} catch { preconditionFailure("\(error)") }
    var broken = t; broken.page.width = -1
    let bad = try! JSONEncoder().encode(["grimoireTemplate": AnyEncodable(1), "template": AnyEncodable(broken)])
    do { _ = try TemplateFile.decode(bad, tables: []); preconditionFailure() } catch TemplateFile.Failure.invalid {} catch { preconditionFailure("\(error)") }
    precondition(TemplateFile.adding(t, to: [t], conflict: .replace).id == t.id)
    let both = TemplateFile.adding(t, to: [t], conflict: .keepBoth)
    precondition(both.id != t.id && both.name == t.name + " (imported)")
    precondition(TemplateFile.fileName(for: PageTemplate(name: "A/B: day", collection: "W", from: DomainPage())) == "A-B- day.template.json")
    print("PASS: template files round-trip, reject damage and resolve ID clashes")
}
```

(`AnyEncodable` is a test-local helper wrapping `any Encodable`; define it in the test file. Add a large-file check by passing `Data(count: PageTemplate.maxBytes + 1)` and expecting `.tooLarge`.)

- [ ] **Step 2: Run the harness to verify it fails**
- [ ] **Step 3: Implement `TemplateFile`**
- [ ] **Step 4: Run the harness to verify it passes**
- [ ] **Step 5: Commit** — `git commit -m "Template files: export and import format"`

---

### Task 6: Checkbox areas in Actions

**Files:**
- Modify: `Grimoire.swiftpm/Sources/Core/Domain/WorkAndReading.swift`
- Test: `Grimoire.swiftpm/Verification/TapAreaActionTests.swift`, wired after `templateFileTest()`

**Interfaces:**
- Consumes: `PageTapArea` (Task 1)
- Produces:
  - `ActionItem` gains `var areaID: UUID? = nil`. For area items `layerID = areaID` and `line = -1`; `id` becomes `"<notebook>/<page>/area/<areaID>"` when `areaID != nil`.
  - `ActionItems.items(in:)` appends, per page after its text items, one item per `.checkbox` area; `text` is the label or `"Checkbox on \(page.name)"`.
  - `ActionItems.toggling(_:in:)` handles area items: returns the page with that area flipped, or nil if the area is gone, no longer a checkbox, or its `done` differs from the item's.
  - `extension DomainPage { func togglingArea(_ id: UUID) -> DomainPage? }` — used by the canvas in Task 7.

- [ ] **Step 1: Write the failing test `tapAreaActionTest()`**

```swift
func tapAreaActionTest() {
    var page = DomainPage(); page.name = "Monday"
    let box = PageTapArea(x: 0, y: 0, width: 10, height: 10, action: .checkbox(done: false))
    page.tapAreas = [box, PageTapArea(x: 0, y: 20, width: 10, height: 10, action: .checkbox(done: true), label: "Water plants")]
    var doc = DomainDocument(); doc.pages = [page]
    let items = ActionItems.items(in: doc)
    precondition(items.map(\.text) == ["Checkbox on Monday", "Water plants"] && items.map(\.done) == [false, true])
    precondition(items[0].areaID == box.id && items[0].id.hasSuffix("/area/\(box.id.uuidString)"))
    let ticked = ActionItems.toggling(items[0], in: doc)!
    precondition(ticked.tapAreas![0].action == .checkbox(done: true))
    doc.pages = [ticked]
    precondition(ActionItems.toggling(items[0], in: doc) == nil, "stale item does nothing")
    doc.pages[0].tapAreas!.removeFirst()
    precondition(ActionItems.toggling(items[0], in: doc) == nil, "deleted area does nothing")
    precondition(page.togglingArea(box.id)?.tapAreas![0].action == .checkbox(done: true))
    precondition(page.togglingArea(UUID()) == nil)
    print("PASS: checkbox areas listed and ticked in Actions")
}
```

- [ ] **Step 2: Run the harness to verify it fails**
- [ ] **Step 3: Implement**
- [ ] **Step 4: Run the harness to verify it passes**
- [ ] **Step 5: Commit** — `git commit -m "Checkbox areas in Actions"`

---

### Task 7: Tapping areas on the page

**Files:**
- Modify: `Grimoire.swiftpm/Sources/Core/Domain/TapAreas.swift` (hit test, tick geometry)
- Modify: `Grimoire.swiftpm/Sources/Features/Canvas/DynamicSurface.swift` (finger tap recognizer, Pencil tap in Select, hover outline, flash, tick overlay, accessibility elements)
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/BetaTools.swift` (`ProofExport.draw` draws ticks after attachments)
- Modify: the workspace view that hosts the surface (`DomainWorkspace.swift` or the file holding the `DynamicSurface` callbacks) to handle the result
- Test: `Grimoire.swiftpm/Verification/TapAreaHitTests.swift`, wired after `tapAreaActionTest()`

**Interfaces:**
- Consumes: `PageTapArea`, `DomainPage.missingTarget` (Task 1), `DomainPage.togglingArea` (Task 6)
- Produces:
  - `enum TapAreaHit: Equatable { case goTo(UUID), web(String), toggle(UUID), missingPage }`
  - `static func hit(x: Double, y: Double, on page: DomainPage, in document: DomainDocument) -> TapAreaHit?` — last matching area wins
  - `static func tickPath(for area: PageTapArea) -> [(x: Double, y: Double)]` — three points of a tick centred in the area, 70% of `min(width, height)` tall
  - `DynamicSurface` callback `var onTapArea: ((TapAreaHit) -> Void)?`

- [ ] **Step 1: Write the failing test `tapAreaHitTest()`**

```swift
func tapAreaHitTest() {
    var doc = DomainDocument(); var a = DomainPage(); let b = DomainPage()
    let under = PageTapArea(x: 0, y: 0, width: 100, height: 100, action: .web("https://example.com"))
    let over = PageTapArea(x: 50, y: 50, width: 20, height: 20, action: .checkbox(done: false))
    let gone = PageTapArea(x: 200, y: 200, width: 10, height: 10, action: .page(UUID()))
    a.tapAreas = [under, over, gone, PageTapArea(x: 300, y: 0, width: 10, height: 10, action: .page(b.id))]
    doc.pages = [a, b]
    precondition(TapAreas.hit(x: 10, y: 10, on: a, in: doc) == .web("https://example.com"))
    precondition(TapAreas.hit(x: 60, y: 60, on: a, in: doc) == .toggle(over.id), "topmost wins")
    precondition(TapAreas.hit(x: 205, y: 205, on: a, in: doc) == .missingPage)
    precondition(TapAreas.hit(x: 305, y: 5, on: a, in: doc) == .goTo(b.id))
    precondition(TapAreas.hit(x: 500, y: 500, on: a, in: doc) == nil)
    let tick = TapAreas.tickPath(for: PageTapArea(x: 0, y: 0, width: 20, height: 10, action: .checkbox(done: true)))
    precondition(tick.count == 3 && tick.allSatisfy { (3...17).contains($0.x) && (1.5...8.5).contains($0.y) })
    print("PASS: tap area hits, overlap and missing targets; tick geometry")
}
```

- [ ] **Step 2: Run the harness to verify it fails**
- [ ] **Step 3: Implement `TapAreas.hit` and `TapAreas.tickPath`; run the harness to verify it passes**
- [ ] **Step 4: Wire the canvas**

In `DynamicSurface`: add `areaTap = UITapGestureRecognizer` with `numberOfTouchesRequired = 1`, `allowedTouchTypes = [.direct]`, `require(toFail: pageDoubleTap)`; and a second recognizer with `allowedTouchTypes = [.pencil]` that is enabled only while the Select tool is active (same switch that enables `lassoGesture`). Convert the location to page points, call `TapAreas.hit`, and if non-nil call `onTapArea`. Draw a tick overlay (page ink colour) for every ticked checkbox; on Pencil hover over an area show a 1-pt accent outline at 40% opacity; on a hit flash the area's rectangle for 0.2 s unless `UIAccessibility.isReduceMotionEnabled`. Expose each area as a `UIAccessibilityElement` with trait `.button` and labels "Go to <label or target page name>", "Open <host>", "Checkbox: <label>, done/not done".

In the workspace: `.goTo(id)` → `selectPage(id)`; `.toggle(id)` → `model.execute([.replacePage(page.togglingArea(id)!)])` (guard nil); `.web(url)` → alert "Open \(host) in Safari?" with **Open** (`UIApplication.shared.open`) and **Cancel**; `.missingPage` → toast "Linked page is gone".

In `ProofExport.draw`: after attachments, stroke `TapAreas.tickPath` for each ticked checkbox in the page ink colour.

- [ ] **Step 5: Verify the build** (same command as Task 3; expected `** BUILD SUCCEEDED **`)
- [ ] **Step 6: Commit** — `git commit -m "Follow and tick tap areas with a finger tap"`

---

### Task 8: Tap area editor

**Files:**
- Create: `Grimoire.swiftpm/Sources/Features/Notebook/TapAreaEditor.swift`
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/DomainWorkspace+PagesLayers.swift` (Page card: **Tap areas…** button next to **Properties…**, symbol `hand.tap`)
- Modify: `Grimoire.swiftpm/Sources/Core/Domain/HoverHelp.swift` ("Tap areas…": "Links, website buttons and checkboxes you tap on this page.")

**Interfaces:**
- Consumes: `PageTapArea`, `TapAreas.valid` (Task 1)
- Produces: `struct TapAreaEditor: View` initialised with `page: DomainPage`, `pages: [DomainPage]` (for the page picker) and `onSave: (DomainPage) -> Void`; the workspace saves through `model.execute([.replacePage(...)])`, so undo covers it.

- [ ] **Step 1: Build the editor**

Sheet showing the page preview with every area outlined. A finger drag draws a rectangle (minimum 12 × 12 points); then a form: **Go to page** (picker of `pages` by name and number), **Open website** (text field, saved only if `TapAreas.allowedWeb`; otherwise inline "Use an address starting with https://, http:// or mailto:"), **Checkbox**; optional **Label**. Tapping an existing area opens the same form with **Delete**. **Done** calls `onSave` only if `TapAreas.valid` passes. The editor also opens on a template being edited (it is an ordinary page then).

- [ ] **Step 2: Verify the build**
- [ ] **Step 3: Commit** — `git commit -m "Tap area editor on the Page card"`

---

### Task 9: Import and export screens for templates

**Files:**
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/NotebookExportSheet.swift` (`NotebookImportFormat` gains `.templateFromPDF` "Template from PDF" / "Turn pages of a PDF into templates" / `doc.on.doc`, types `[.pdf]`; and `.templateFile` "Template file" / "A template exported from Grimoire" / `square.and.arrow.down`, types `[.json]`)
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/DomainWorkspace+Layout.swift` (`handleWorkspaceImport`: route the two formats; in the default `.json` branch call `TemplateFile.isTemplate` first)
- Create: `Grimoire.swiftpm/Sources/Features/Notebook/TemplateImportViews.swift` (`TemplateFromPDFSheet`, the Replace/Keep both dialog)
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/PageTemplateViews.swift` (template context menu and editing menu: **Export…** via `fileExporter`, name from `TemplateFile.fileName`)
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/HelpGuide.swift` and `Grimoire.swiftpm/Documentation/Engineering/Release-Notes.md` (one entry each for imported links, tap areas, template from PDF, template files)

**Interfaces:**
- Consumes: `PDFNotebook.links(on:in:)` (Task 3), `PDFLinks.resolve(..., forTemplate: true)` (Task 2), `PageTemplate.fromPDFPage` (Task 4), `TemplateFile` (Task 5), `TemplateLibrary.save` (existing)

- [ ] **Step 1: Template from PDF sheet**

Thumbnails of every page (rendered with `PDFNotebook.preview`), all selected; collection picker (existing collections plus "New collection…"); name pattern field defaulting to "<file name> – page N". The **Add templates** button reads "Add N templates"; it is disabled above `min(100, TemplateLibrary.maxCount - existing count)` with the footnote "Room for M more templates". Each selected page becomes `PageTemplate.fromPDFPage` with its single-page `dataRepresentation` and resolved areas; locked or copy-restricted PDFs give the same errors as `PDFNotebook.ImportError`.

- [ ] **Step 2: Template file import**

Decode with `TemplateFile.decode(data, tables:)`; on an ID clash show a dialog "A template called <name> is already here." with **Replace** and **Keep both**; save with `TemplateLibrary.save`; toast "Template added to <collection>". Failures show the `TemplateFile.Failure` message.

- [ ] **Step 3: Export**

**Export…** writes `TemplateFile.encode(template)` through the existing `fileExporter` path with `ExportFile`.

- [ ] **Step 4: Verify the build**
- [ ] **Step 5: Commit** — `git commit -m "Import templates from PDFs and files, and export templates"`

---

### Task 10: End-to-end UI test

**Files:**
- Create: `UITests/TapAreaTests.swift`

**Interfaces:**
- Consumes: fixture `linked-two-pages.pdf` (Task 3), helpers in `UITests/WorkspaceTestSupport.swift`

- [ ] **Step 1: Write `testFingerTapFollowsLinkAndPencilWrites`**

Import the fixture as a PDF notebook (use the launch-argument import hook the other acceptance tests use; if none exists for PDFs, add `-importPDFFixture <name>` to the existing launch-argument handling). Assert page 1 is shown; tap the link's centre (PDF 150, 730 → page 150, 82 points) with a finger and assert the page indicator reads page 2; go back; draw a simulated Pencil stroke across the link (the helper `PenVerificationTests` uses) and assert page 1 is still shown and the page has one stroke; tap the "Checkbox: Call Sam, not done" element and assert its label becomes "Checkbox: Call Sam, done".

- [ ] **Step 2: Run it**

Run (macOS): `xcodebuild test -project Grimoire.xcodeproj -scheme Grimoire -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M2)' -only-testing:GrimoireUITests/TapAreaTests`
Expected: `** TEST SUCCEEDED **`. Without a Mac: push a commit whose message contains `[simulator]` and read the **iPad simulator tests** job.

- [ ] **Step 3: Commit** — `git commit -m "UI test: links in an imported PDF follow a finger, not the Pencil [simulator]"`
