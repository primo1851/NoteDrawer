# Grimoire · Personal notebook workflows implementation plan

> For implementation, use the executing-plans skill task by task. Check off work only against recorded evidence.

**Goal** — Open a book, write beside it, carry a detail into a sketch and return to the same working arrangement tomorrow on an 11-inch iPad.

**Architecture** — The document owns editable content. A desk stores references and placement. Reuse the notebook editor, its command history and the book reader. A shared source locator connects regions, scraps, citations and margins. A scene owns input and transient controls.

**Tech stack** — iPadOS 17+, Swift 5 language mode, SwiftUI, UIKit, PencilKit, the existing Metal and vector renderers, PDFKit, Foundation Codable and the repository verification harness.

**Specification** — [Personal notebook plan](2026-12-21-personal-notebook.md) · [Product](../../../Grimoire.swiftpm/Documentation/Engineering/PRODUCT.md) · [Data contract](../../../Grimoire.swiftpm/Documentation/Engineering/DATA_CONTRACT.md) · [Release sequence](../../../Grimoire.swiftpm/Documentation/Engineering/Development-Roadmap.md) · [Acceptance](../../../Grimoire.swiftpm/Documentation/Engineering/TEST_PLAN.md). This proposal covers the 21 requested interaction ideas plus living ink and paper. Milestones are engineering order. Release allocation still follows the owner's 1.0–1.5 roadmap.

## What the finished experience should feel like

**At work.** Open the Work desk. Yesterday's meeting stays beside today's blank ruled page. Touch down with the Pencil and write immediately. Flip the project stack with a finger, mark the decision with a ribbon and drag a diagram into the margin. Undo affects the page where the mark landed.

**While reading.** Open a PDF in landscape. Lift one illustration, put it on a notebook page, and write a thought in the expandable margin. Rotate to portrait. The same paragraph stays visible. Tap the illustration's source and return to the original rectangle. Reopen chapter notes next week and find the thought alongside the highlights.

**While drawing.** Open a sketchbook with its own tools. Place a linked study above the page, trace on fresh paper, then extend a line across a spread. Hide the controls and export the drawing. The reference stays available in the notebook and the finished image contains the intended artwork.

**First demonstration.** Pin two pages A and B from different notebooks. Write a blue line on A and a red line on B without leaving the desk. Undo B, move A, dismiss the app and reopen it. B is clean, A has one line, and both original notebook pages match. This is the first release-blocking demonstration. Run it before adding stacks or visual effects.

## Baseline and scope

| Evidence at planning time | Consequence |
|---|---|
| [personal-library at a07c84f](https://github.com/primo1851/NoteDrawer/tree/a07c84f) includes [main at ceb67fc](https://github.com/primo1851/NoteDrawer/tree/ceb67fc) | Start with recovery, focused sessions, editable split view and format-aware previews. Free placement still uses thumbnail cards. Verify those surfaces before extending them. |
| KAN-133 in progress, KAN-134–137 and KAN-122 in review | Preserve loose-sheet transfer, editable spaces, collection defaults, cover designer, reader spreads and connection maps. Add acceptance evidence to the relevant scope. |
| [Ink branch at b110c04](https://github.com/primo1851/NoteDrawer/tree/b110c04) contains automatic backups, ZIP export and KAN-147–153 | Compare ancestry before integration. KAN-138 is in progress. Its seven child features are in review. Exercise these implementations with the new workflows. |
| KAN-125, KAN-126 and KAN-162 are To Do | Chapter organization here can feed the later 1.4 book summary. Reading status, conversion of handwriting to typed text and closing reflections stay in that release. |
| Native backup, PDF, EPUB reading, PNG, SVG and Markdown have priority | Test each new content type through the existing format choices. Layered PSD follows independent editor fidelity checks. |

## Global constraints

- Preserve bounded or infinite behavior per desk. A pin links to its source. Only the explicit loose-sheet move command may transfer ownership. Keep the existing destination verification, link repair, Recently Deleted and conditional undo.
- Target 1180 × 820 and 820 × 1180 points, plus 744, 507 and 320 pt available widths. Measure the actual safe area after keyboard, system insets and sidebar. Use 44 × 44 pt minimum interactive targets. Provide a list or menu path for every gesture.
- Keep one optional inspector visible. Preserve the current writing, drawing and reading tool sets, Calm mode, layout lock, Reduce Motion, Dynamic Type, keyboard shortcuts and VoiceOver. Support Pencil without squeeze, hover or barrel roll.
- Store personal data locally. Use existing package commits, ownership checks and undo. Cache thumbnails separately, purge them under pressure, and keep source files intact. Never use a screenshot of a page as its editable representation.
- Publish verified commits to personal-library. Keep merging, simulator execution and pipeline monitoring subject to explicit owner direction. Capture one TestFlight build for final physical acceptance.
- Treat numeric defaults below as proposed starting values except the original 85% clear drawing area target and 11-inch design sizes. Validate on device before turning timing values into permanent preferences.

## Review focus

1. A Pencil touches a second sheet during a pending save. The first sample must land once on the intended page or fail visibly. See A1–A2.
2. A shared notebook is open in two windows. A stale edit must leave the newer revision intact. See A2 and H1.
3. A live excerpt changes after a source is cropped, moved, hidden or deleted. Refresh and export must honor its visibility and identity. See B1–B3.
4. An EPUB is replaced or a PDF is rotated. A marginal note must remain recoverable when its target becomes ambiguous. See F1–F3.
5. A second input or accessibility feature interrupts a gesture. The writer must be able to recover the controls and finish the page. See G1–G5.

## Delivery sequence

| Milestone | Depends on | Exit demonstration |
|---|---|---|
| A · Desk | Current branch | Write on two sheets, flip a stack, restore a saved arrangement |
| B · References | A1–A2 | Lift one detail, follow its source, carry it between notebooks |
| C · Pencil case | Existing space defaults | Change notebooks and recover distinct pens, brushes and colors |
| D · Navigation | Existing page identities | Find an exact place with a ribbon or handwritten tab |
| E · Paper | B1 and C1 | Trace, repeat a setup and draw across the gutter |
| F · Reading | B1–B3 | Cite a figure, write in the margin, collect chapter notes |
| G · Controls | Start G5 alongside A1, repeat after every milestone | Write comfortably in either hand, portrait, landscape and Split View |
| H · Integration | Audit ink before A2, integrate after editor contracts settle | Verify ink, backups, compatibility and performance together |

C and D can ship independently. B1 precedes all source-backed interactions. The first hands-on checkpoint is A1–A2 plus G5. Stop expansion if that checkpoint loses a stroke or leaves the user unable to reach a page.

## Shared engineering contracts

**File map.** All paths inside tasks use these exact roots. D = `Grimoire.swiftpm/Sources/Core/Domain/`, N = `Grimoire.swiftpm/Sources/Features/Notebook/`, S = `Grimoire.swiftpm/Sources/Features/Shell/`, C = `Grimoire.swiftpm/Sources/Features/Canvas/`, B = `Grimoire.swiftpm/Sources/Features/Books/`, V = `Grimoire.swiftpm/Verification/`. Names ending in .swift under these roots identify source files. New API names below are proposals. Keep existing callers working with additive overloads.

**Identity and writes.** Use `PageAddress(notebookID:pageID:)` throughout. A stroke holds its address, layer ID, starting revision, tool settings and inverse transform until commit. One page mutation goes through WorkspaceModel and DomainHistory. For two pages in one document, submit one transaction. A link across documents is written on the destination, with reverse lookup derived from the index. Invalidate the index after a successful save. A failed write retains the pending edit and offers retry or save a copy.

**Persistence.** Extend D/DocumentDomain.swift for optional document-owned metadata and D/DomainPackage.swift for package reads and writes. Verify incremental metadata and page references in both full and indexed paths. Keep desk layouts and checkpoints in D/PersonalDesks.swift. Write a new versioned preference key for incompatible changes. Decode the previous key, validate a round trip before switching, retain the previous bytes, and preserve unknown future versions. New optional fields default to absent. Where older writers could strip data, require a compatible writer or open read-only. Include restore and independent-copy ID remapping in the same change as each schema addition.

**Presentation.** On an 11-inch landscape screen with a 56 pt control row, 16 pt outer margins and a 12 pt gutter, two equal panes get 568 pt each before system insets. With a 36% reference pane, the editable pane gets about 727 pt. In portrait start with a reference above the editor occupying 32% of usable height. Collapse it to a reachable strip when the editor would fall below 360 × 320 pt. In narrow windows use one surface with a return button. Do not scale controls down with paper.

**Verification cycle.** Each task below is one reviewable commit. Register each new domain test function in V/main.swift. H3 belongs to the native UI suite. Test expressions describe deterministic fixtures, with the surrounding setup specified in the task. UI cases belong in UITests/OrganisingTests.swift for desks, UITests/BookAcceptanceTests.swift for reading and UITests/WorkspaceAcceptanceTests.swift elsewhere. Keep geometry and state decisions in Foundation so they can be exercised without UIKit.

Run the domain commands from Grimoire.swiftpm with the repository Swift toolchain. The first run should fail on the named missing behavior. A missing toolchain or unrelated build failure is a blocked run. The second run must exit zero with the new assertion reached and all existing checks passing.

```bash
swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o /tmp/grimoire-verification
/tmp/grimoire-verification
```

Then run from the repository root. Review the staged diff, stage only the task files and use the proposed commit message. Record UI cases as pending until run. The previous branch run recorded 280 PASS lines. Use that count as a baseline.

```bash
bash scripts/ci/polish-lint.sh
swiftc -frontend -parse $(find Grimoire.swiftpm/Sources Grimoire.swiftpm/Verification UITests -name '*.swift')
git diff --check
git diff --cached --check
```

### Shared types and boundaries

| Owner | Fields and constraints | Consumer |
|---|---|---|
| A1 DeskHit | Return the full PageAddress. Use the same transform for input and drawing. A nonfinite coefficient or zero-area frame makes the card temporarily ineligible. | A2 owns the contact until cancellation or lift. B1 uses the inverse on lasso points. |
| A2 DeskSample | Document point, monotonic time, normalized force, altitude, azimuth and optional roll. Preserve the renderer's native precision. Use predicted points only for temporary display. | DeskStroke.finish compares address and revision, returns actual samples in sequence and rejects a second finish. |
| A3 DeskStack | UUID, ordered unique members, front address, label and origin. Membership belongs to one desk. | A4 saves stack IDs and original positions. Removing a stack releases its members. |
| B1 RegionAnchor | Source address, optional object ID, capture revision, source bounds, polygon and coordinate convention. RegionResolution cases are visible with bounds, hidden, missingLayer, missingPage and needsReview. | B2 and E1 use visible bounds. B4 previews read-only. F1 uses separate book coordinates. |
| C1 NotebookPencilCase | Stable slot IDs and an explicit value, inherited value or empty value per slot. Preserve missing resource IDs. | C2 renders resolved tools. A2 pins the chosen tool for the stroke. H1 reads the same resolver for swatches. |
| D1 NotebookRibbon | Stable ID, label, palette color, order, PageAddress and StoredPassage. The destination page ID must match the stored passage. | Existing page navigation and Back. D2 resolves a section's first surviving page dynamically. |
| F2 MarginNote | UUID, book ID, annotation or passage, context, optional original PDF rectangle and owning PageAddress. | F3 ChapterChanges returns insertion, update, user-conflict and orphan arrays keyed by annotation UUID. |
| G1–G5 | HandChoice uses system, left or right. PhysicalEdge uses left or right. WorkspaceArrangement uses beside, stacked or single. FocusReturn holds optional panel, dock and reference IDs. | One scene resolves available space, then handedness, then focus and transient visibility. Single mode always has an accessible return command. |

### First implementation checkpoint

1. Run the existing desk recovery tests on the current branch. Preserve an untouched copy of the two fixture notebooks. Record their revision IDs, selected layers and stroke counts.
2. Implement A1 with an overlay showing the resolved page and pencil point in a development build. Check the four corners, edge cases and overlap before allowing the routed contact to write.
3. In A2, take one vertical slice through a blank, fixed vector page. Test the second mark on another notebook, then pressure, interrupted saves and undo. Extend to PencilKit, raster and infinite pages separately. Keep the current Focus path available for each surface pending its own acceptance.
4. Measure G5 with both orientations. Record the worst case, including the tool island and the active card header. Compare cold activation of an unopened package with switching two already-open notebooks.
5. Review the result on the actual device. Advance to A3 when the writer can switch twice without losing a sample, a failed save remains recoverable and the wrong notebook never receives an edit.

## A · Write directly on the desk

### A1 · Route Pencil contact to a sheet

Keep finger movement on the header for arrangement, two fingers for desk navigation and Pencil on paper for ink. Offer explicit Arrange and Write actions for touch users. Lock the hit at touch-down. A drag across another sheet keeps the original owner.

**Modify** — `S/DeskView.swift`, `C/DynamicSurface.swift`, `N/DomainWorkspace+Desk.swift`

**Create** — `D/DeskHit.swift`. **Test** — `V/WorkflowATests.swift`.

**Interface** — `func deskHit(_ point: CGPoint, in size: CGSize, desk: PersonalDesk) -> PageAddress?`

- [ ] Build the A1 fixture. Overlap two pages. Tilt the top one 10°. Touch the visible lower corner and then the overlap.
- [ ] Add `testA1RoutePencilcontacttoasheet()` with this expected result.

```swift
precondition(deskHit(overlap, in: size, desk: desk) == top.id && deskHit(corner, in: size, desk: desk) == lower.id)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Use reverse paint order. Invert the placement rotation about its center, subtract header and letterboxing, and map through the editor transform. Reject singular transforms and blank paper margins outside the rendered sheet. Header buttons win over page contact.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Test all four corners of a rotated sheet at 0.4×, 1× and 2× zoom, an empty desk and overlap after reorder. On hardware, turn the iPad mid-stroke and confirm there is no diagonal jump.
- [ ] Record evidence and commit as `A1 Route Pencil contact to a sheet`.

### A2 · Write in place with one live canvas

Keep the desk visible. Show one compact tool island for the active sheet. Commit on lift and refresh only that thumbnail. Save before switching. For a full tab set, offer a tab picker without evicting unsaved work. A failed save keeps the current writer active.

**Modify** — `S/DeskView.swift`, `N/WorkspaceModel.swift`, `N/DomainWorkspace+Canvas.swift`, `C/DynamicSurface.swift`

**Create** — `N/DeskWritingSurface.swift` and `D/DeskStroke.swift`. **Test** — `V/WorkflowATests.swift`.

**Interface** — `mutating func finish(on address: PageAddress, revision: Int) throws -> [DeskSample]`

- [ ] Build the A2 fixture. Begin on A at revision 7. Queue three real samples and one prediction. Send a second contact on B. Try committing against revision 8.
- [ ] Add `testA2Writeinplacewithonelivecanvas()` with this expected result.

```swift
precondition(committed[A] == realSamples && committed[B] == nil && staleWriteCount == 0)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Mount a single editing surface at the active card's exact paper frame. Keep thumbnails for other cards. Reuse existing brush input and transaction APIs. Buffer real samples in order during activation with pressure, angle, time and coalesced points. Predictions remain transient. On ownership conflict preserve the pending stroke for retry and show the affected title.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Run the first demonstration with vector pen, PencilKit and raster brush. Try a locked layer, an unavailable source, interrupted activation, an edited second window and two quick alternating strokes. Confirm one undo per accepted stroke.
- [ ] Record evidence and commit as `A2 Write in place with one live canvas`.

### A3 · Stack and flip sheets

Provide Select sheets → Stack and an optional hold over another header with a visible drop target. Never group on an ordinary overlap. Show a small page count, next and previous actions, and a list for VoiceOver. Disable flips during a stroke.

**Modify** — `D/PersonalDesks.swift`, `S/DeskView.swift`

**Create** — `D/DeskStack.swift`. **Test** — `V/WorkflowATests.swift`.

**Interface** — `mutating func stack(_ members: [PageAddress], title: String) throws -> UUID`

- [ ] Build the A3 fixture. Pin A, B and C. Stack A and B, turn once, remove B and undo. Try adding A twice.
- [ ] Add `testA3Stackandflipsheets()` with this expected result.

```swift
precondition(stack.members == [a,b] && stack.front == b && desk.items.count == 3)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Store ordered addresses and front address per stack. Each pin belongs to at most one stack per desk. Persist original frames for unstack. Move the group using one translation. Collapse a one-member stack. Update every stack on relocation, including undo.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Flip three times, relaunch, unstack, and check every original position. Remove the source of the front sheet and verify the other members remain reachable. Test Reduce Motion.
- [ ] Record evidence and commit as `A3 Stack and flip sheets`.

### A4 · Save named desk arrangements

Desk options → Save arrangement or Restore arrangement. Preview name, page count and missing source count. Keep a one-step return to the previous layout. Avoid restoring stale page content or changing a notebook's collection.

**Modify** — `D/PersonalDesks.swift`, `S/DeskView.swift`, `N/DomainWorkspace+Desk.swift`

**Create** — `D/DeskBookmark.swift`. **Test** — `V/WorkflowATests.swift`.

**Interface** — `mutating func restore(_ bookmark: DeskBookmark) throws`

- [ ] Build the A4 fixture. Save Research with a book and two pins, edit the ink, create a different arrangement, then restore Research.
- [ ] Add `testA4Savenameddeskarrangements()` with this expected result.

```swift
precondition(restored.items.map(\.id) == saved.items.map(\.id) && source.revision == editedRevision)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Store desk ID, label, placement, stack membership, viewport, focus and per-pin session including reference and book anchor. Keep notebook content external. Scope names per desk, trim whitespace, confirm replacing an existing name. Remap references on a loose-sheet move.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Restore across portrait and landscape, after removing a pin, after moving a sheet and after deleting a source. Verify layout undo preserves new ink. Check independent arrangements in two windows.
- [ ] Record evidence and commit as `A4 Save named desk arrangements`.


## B · Carry details between pages

### B1 · Link a drawing region to a page or passage

Lasso → Link to → Page, Drawing or Passage. Show an optional edge marker in link mode. Follow to the exact region, flash briefly and use the existing back trail. Show incoming links in the local map and complete list.

**Modify** — `D/Connections.swift`, `D/LocalConnections.swift`, `N/ConnectionsPanel.swift`, `C/LassoArtwork.swift`

**Create** — `D/RegionAnchor.swift`. **Test** — `V/WorkflowBTests.swift`.

**Interface** — `func resolve(_ anchor: RegionAnchor, in document: DomainDocument) -> RegionResolution`

- [ ] Build the B1 fixture. Select a rectangle on a rotated layer. Translate it, then delete the layer. Repeat with a link to an EPUB position.
- [ ] Add `testB1Linkadrawingregiontoapageorpassage()` with this expected result.

```swift
precondition(moved.bounds == expectedBounds && deleted == .missingLayer)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Store source address, optional object ID, local polygon, page bounds at capture and source revision. Use normalized points for fixed pages and document points for infinite pages. Set a finite point limit of 512 after simplification. Resolve to visible, hidden, missing or needs-review. Store the destination as page, region or BookLink.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Test mirrored transforms, a moved sheet, hidden parent group, malformed polygon and deleted quote. A missing object offers Locate source. Avoid silently binding to a nearby drawing.
- [ ] Record evidence and commit as `B1 Link a drawing region to a page or passage`.

### B2 · Lift a linked scrap

Offer Lift to desk and Insert linked scrap. A link refreshes on committed revision changes. Make independent copy freezes a visible image with provenance on user request. Drawing on the host adds a separate local layer. Edit original opens the source.

**Modify** — `C/LassoArtwork.swift`, `N/DomainWorkspace+Clipboard.swift`, `S/DeskView.swift`, `D/SheetTransfer.swift`

**Create** — `D/LinkedScrap.swift` and `C/ScrapPreview.swift`. **Test** — `V/WorkflowBTests.swift`.

**Interface** — `func crop(for anchor: RegionAnchor, visibleBounds: CGRect) throws -> CGRect`

- [ ] Build the B2 fixture. Lasso part of a drawing over a hidden text layer. Pin it twice, edit the source, hide it, then undo.
- [ ] Add `testB2Liftalinkedscrap()` with this expected result.

```swift
precondition(crop == selection.intersection(pageBounds) && visibleIDs == [inkID])
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Persist a scrap UUID and B1 anchor. Keep several scraps from one page distinct from the full-page pin. Render only visible intersecting content, respect masks and clip to the polygon. Cache by source, revision, region and pixel scale. Evict stale previews on hide, delete or permission loss.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Exercise a nonrectangular selection, hidden text, blend groups and a self-reference. Break recursion with a visited set and a source badge. Ensure SVG, Markdown and PDF follow the export rules below.
- [ ] Record evidence and commit as `B2 Lift a linked scrap`.

### B3 · Float a reference across notebooks

Pin from any source menu. Drag the header, resize by handle, collapse to a single source button or close. Offer Move to opposite side and Return to source. Opening another reference replaces the visible one and preserves both source pins.

**Modify** — `C/ReferenceWindow.swift`, `N/DomainWorkspace+Reading.swift`, `N/DomainWorkspace+Desk.swift`

**Create** — `D/FloatingReference.swift`. **Test** — `V/WorkflowBTests.swift`.

**Interface** — `func frame(in safeArea: CGRect, avoiding controls: [CGRect]) -> CGRect`

- [ ] Build the B3 fixture. Float a quote in landscape. Switch notebook, show keyboard, rotate, and shrink to 320 pt.
- [ ] Add `testB3Floatareferenceacrossnotebooks()` with this expected result.

```swift
precondition(safeArea.contains(handle) && !handle.intersects(undoButton))
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Use one reference per scene, with a source of page, scrap or book passage. Store its normalized dock position, preferred size and collapse state in the desk session. Restore the source only when valid. Cancel superseded thumbnail requests.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Verify keyboard, sidebar, largest text and a second window. The reference stays visible across ordinary notebook switches. A hidden source clears the preview. Check no reference pixels appear in an export.
- [ ] Record evidence and commit as `B3 Float a reference across notebooks`.

### B4 · Preview a link with the Pencil

Show title, cropped thumbnail and source. A tap opens, leaving dismisses. Provide Preview link in the context menu, a VoiceOver action and a keyboard command in the links list. Hover alone never changes reading state.

**Modify** — `D/PencilHover.swift`, `N/DomainWorkspace+HoverPreview.swift`, `N/ConnectionsPanel.swift`

**Create** — `D/LinkPreviewState.swift`. **Test** — `V/WorkflowBTests.swift`.

**Interface** — `mutating func hover(_ target: UUID?, at milliseconds: Int) -> UUID?`

- [ ] Build the B4 fixture. Hover over A for 249 ms, move to B, then touch down while A's preview is loading.
- [ ] Add `testB4PreviewalinkwiththePencil()` with this expected result.

```swift
precondition(at249 == nil && at250 == b && afterContact == nil)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Propose a 250 ms dwell on a stable hit, one cancellable lookup and one current request ID. Cache by revision. Suppress during inking, lasso, transforms and active tools that already use hover. Prefer the opposite side of the hand and constrain to the safe area.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Test stale results arriving in reverse order, an inaccessible page and hardware without hover. Check that crossing links while drawing cannot swallow a stroke.
- [ ] Record evidence and commit as `B4 Preview a link with the Pencil`.


## C · A pencil case for every notebook

### C1 · Resolve personal tools and inheritance

Initially inherit the collection. Saving a change asks for This notebook or Collection defaults with This notebook selected. Reset a single slot or the full case. A collection update affects inherited slots on the next activation after lift.

**Modify** — `D/WritingPresets.swift`, `D/SpaceList.swift`, `D/NotebookCreation.swift`, `N/DomainWorkspace+Brushes.swift`

**Create** — `D/NotebookPencilCase.swift`. **Test** — `V/WorkflowCTests.swift`.

**Interface** — `func resolvedCase(notebook: NotebookPencilCase?, collection: NotebookPencilCase?, fallback: NotebookPencilCase) -> NotebookPencilCase`

- [ ] Build the C1 fixture. Give Work a blue pen, override only the sketchbook's brush and move it to Reading. Delete the brush archive.
- [ ] Add `testC1Resolvepersonaltoolsandinheritance()` with this expected result.

```swift
precondition(resolved.pen == reading.pen && resolved.brushID == missingID && original == before)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Represent each slot as inherit, explicit favorite or empty. Resolve notebook → collection → app. Keep stable brush IDs, pen profiles, color with color space and recent active slot per mode. A missing brush shows a recoverable placeholder and requires explicit replacement. Keep existing document brush content usable.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Check legacy notebooks, duplicate, rename, collection removal, portable backup and import on a device missing custom brushes. A deleted favorite leaves prior marks untouched.
- [ ] Record evidence and commit as `C1 Resolve personal tools and inheritance`.

### C2 · Put favorites within Pencil reach

Long-press a pen, brush or color → Add to pencil case. Reorder via drag or Move up and down. Open the case from the existing tool island. Preview the nib on the current paper. Show missing brush recovery in the sheet.

**Modify** — `N/WritingPresetViews.swift`, `N/DomainWorkspace+ToolIsland.swift`, `N/DomainWorkspace+Colors.swift`, `N/DomainWorkspace+Desk.swift`

**Create** — `N/PencilCaseSheet.swift` and `D/PencilCaseLayout.swift`. **Test** — `V/WorkflowCTests.swift`.

**Interface** — `func visibleSlots(width: CGFloat, reserved: CGFloat, count: Int) -> Int`

- [ ] Build the C2 fixture. Reserve 132 pt for actions in a 320 pt strip with six favorites. Switch cases between two active desk pages.
- [ ] Add `testC2PutfavoriteswithinPencilreach()` with this expected result.

```swift
precondition(visibleSlots(width: 320, reserved: 132, count: 6) == 3)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Use 44 pt targets with 4 pt gaps, include More in reserved width, cap inline slots at six. Reuse existing brush swatches and preset previews. Restore the selected slot after layer eligibility is known, avoiding implicit layer mutation.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Switch between fine writing, watercolor and a book margin. Verify selection, size and color return, uncommitted edits survive, and large text collapses the strip to a labeled menu.
- [ ] Record evidence and commit as `C2 Put favorites within Pencil reach`.


## D · Find a place in a notebook

### D1 · Named ribbon bookmarks

Hold Bookmark → Add ribbon here. Offer three quick positions and a complete list, rename, move here, remove and jump back. Use the ribbon name and pattern in addition to color. A page turn never moves a ribbon.

**Modify** — `D/PassageMemory.swift`, `N/DomainWorkspace+Navigation.swift`, `N/DomainWorkspace+PagesLayers.swift`

**Create** — `D/NotebookRibbon.swift`. **Test** — `V/WorkflowDTests.swift`.

**Interface** — `func destination(for ribbon: NotebookRibbon, in document: DomainDocument) -> StoredPassage?`

- [ ] Build the D1 fixture. Set two ribbons at different zoom levels on the same page. Reorder pages, then delete the target.
- [ ] Add `testD1Namedribbonbookmarks()` with this expected result.

```swift
precondition(first.pageID == second.pageID && first.scale != second.scale && removed == nil)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Persist independent ribbon IDs, name, color, address, viewport and display order in the notebook. Preserve the existing page bookmark flag. Validate scale, rotation and bounds. If a target disappears, keep a repairable record. Normalize or fit after paper resize.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Check duplicate names, deleted page restored, portrait to landscape, continuous mode, opening a backup and identical page IDs in different notebooks.
- [ ] Record evidence and commit as `D1 Named ribbon bookmarks`.

### D2 · Handwritten section tabs

Pages → Tabs → Add tab. Write on a bounded strip, erase, type a name and choose a color. Place tabs opposite the writing hand. Tuck them away during focus and expose them through Pages at all times.

**Modify** — `D/Manuscript.swift`, `N/DomainWorkspace+Navigation.swift`, `N/DomainWorkspace+PagesLayers.swift`

**Create** — `D/SectionTab.swift` and `N/TabLabelEditor.swift`. **Test** — `V/WorkflowDTests.swift`.

**Interface** — `func visibleTabs(height: CGFloat, count: Int) -> Int`

- [ ] Build the D2 fixture. Make eight tabs for 220 pt of height. Rename a section and reorder its first page.
- [ ] Add `testD2Handwrittensectiontabs()` with this expected result.

```swift
precondition(visibleTabs(height: 220, count: 8) == 4 && target == sectionFirstPage)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Anchor to section ID or explicit page ID. Store a small vector label and required accessible name. Suggest recognized text on device with manual correction. Use 44 pt rows and reserve a row for More when needed. Resolve an empty section to its outline.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Check 0, 1, 5 and 30 tabs, long multilingual names, RTL, missing recognition, VoiceOver order, deletion and undo. Verify tab ink stays out of page art and exports.
- [ ] Record evidence and commit as `D2 Handwritten section tabs`.


## E · Paper, tracing and spreads

### E1 · Trace on a fresh sheet

Pages → Trace on new sheet or choose a pinned scrap. Toggle visibility, adjust opacity, align, replace or remove. Make artwork copies visible pixels into a normal image layer with confirmation and undo. The original guide remains recoverable until removed.

**Modify** — `N/DomainWorkspace+Navigation.swift`, `C/ReferenceWindow.swift`, `N/DomainWorkspace+Canvas.swift`, `N/BetaTools.swift`

**Create** — `D/TraceGuide.swift` and `N/TraceControls.swift`. **Test** — `V/WorkflowETests.swift`.

**Interface** — `func traceTransform(source: CGRect, destination: CGRect, alignment: CGPoint) throws -> CGRect`

- [ ] Build the E1 fixture. Fit a 400 × 200 reference to 300 × 300 centered paper. Add a stroke, hide the guide, export and undo.
- [ ] Add `testE1Traceonafreshsheet()` with this expected result.

```swift
precondition(result == CGRect(x: 0, y: 75, width: 300, height: 150) && source == original)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Create a fresh page with an empty writing layer and a B1 reference below editable ink. Default to 25% opacity with 0–80% range. Lock the guide initially. Permit explicit alignment adjustment. Render guides separately from page content and skip nested guides.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Verify hidden source, removed book, transparent PNG, guide-free PDF, undo after making artwork, and low storage at creation. Check full backup restores the editable guide.
- [ ] Record evidence and commit as `E1 Trace on a fresh sheet`.

### E2 · Next page like this

Pages → Next page like this. A single tap repeats safe setup. Options previews exactly which elements carry over. Insert after the current page, activate the pen and focus the page. Keep automatic blank-page behavior independent.

**Modify** — `D/Manuscript.swift`, `D/PageTemplates.swift`, `N/DomainWorkspace+Navigation.swift`, `N/DomainWorkspace+Toolbar.swift`

**Create** — `D/NextPageSetup.swift`. **Test** — `V/WorkflowETests.swift`.

**Interface** — `func nextPage(from source: DomainPage, including reusable: Set<UUID>) throws -> DomainPage`

- [ ] Build the E2 fixture. Use a landscape dotted sheet with ruling, a private note, a PDF background and one selected template element.
- [ ] Add `testE2Nextpagelikethis()` with this expected result.

```swift
precondition(new.id != old.id && new.width == old.width && new.layers.allSatisfy { $0.id != privateLayerID })
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Whitelist dimensions, orientation, DPI, paper finish, grid, spacing, ruling, section and pen settings. Use ManuscriptSetup to produce a clean nib layer. Opt in individual template elements with fresh IDs. Strip user text, ink payloads, linked quotes, OCR, timestamps, bookmarks and source PDF by default.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Compare all layer payloads against the whitelist. Repeat from a scanned PDF, handwritten form and infinite canvas. One undo removes only the inserted page. Verify section order after relaunch.
- [ ] Record evidence and commit as `E2 Next page like this`.

### E3 · Write across facing pages

Choose Facing pages, then draw continuously across matching fixed pages. Show the seam as an overlay. Single-page mode clips each half at its edge. On incompatible page kinds, show the reason and offer ordinary single-page writing.

**Modify** — `D/PrecisionDrawing.swift`, `N/DomainWorkspace+Writing.swift`, `N/DomainWorkspace+Layout.swift`, `C/DynamicSurface.swift`

**Create** — `D/SpreadStroke.swift`. **Test** — `V/WorkflowETests.swift`.

**Interface** — `func split(_ samples: [CGPoint], across frames: [SpreadPageFrame]) throws -> [[CGPoint]]`

- [ ] Build the E3 fixture. Cross the seam at x = 400 with a stroke from (390,10) to (410,30). Reverse direction, then cross three times.
- [ ] Add `testE3Writeacrossfacingpages()` with this expected result.

```swift
precondition(left.last == CGPoint(x: 400, y: 20) && right.first == CGPoint(x: 0, y: 20))
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Extend existing SpreadPageFrame clipping. Interpolate time, pressure, tilt and radius at every intersection. Keep a shared gesture ID for fragments and commit both pages in one history entry. Reject the entire gesture before commit if either target cannot accept the selected brush. Keep the original spread tool for existing marks.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Test unequal heights, RTL order, odd final page, locked layer, pressure taper, raster texture continuity and rotation. Undo from either side, relaunch, export each page and align the two outputs.
- [ ] Record evidence and commit as `E3 Write across facing pages`.


## F · Books, notes and illustrated citations

### F1 · Lift a cited illustration

Long-press an image or select a PDF rectangle. Drag into notes or use Insert illustration. Preview the caption, book title, chapter or PDF page. Tap the source to reopen and highlight the exact region. Back returns to the same notebook viewport.

**Modify** — `B/BookReader.swift`, `D/OriginalMarks.swift`, `D/ReflowBook.swift`, `N/DomainWorkspace+NotesPage.swift`, `D/NotebookMarkdown.swift`

**Create** — `D/FigureCitation.swift`. **Test** — `V/WorkflowFTests.swift`.

**Interface** — `func canonicalRect(_ selection: CGRect, cropBox: CGRect, rotation: Int) throws -> CGRect`

- [ ] Build the F1 fixture. Select a figure on a 90° rotated PDF with a nonzero crop origin and an EPUB illustration used twice.
- [ ] Add `testF1Liftacitedillustration()` with this expected result.

```swift
precondition(roundTripError <= 0.5 && firstOccurrence != secondOccurrence)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Convert screen selection through the PDF page transform into normalized unrotated crop-box coordinates. Preserve source book ID, edition, page index, crop and caption. For EPUB store chapter, block, resource and occurrence. Derive a local preview and retain the BookLink. Copy selected pixels to an ordinary editable image layer only when explicitly inserting the figure.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Check all four right-angle rotations, cropped pages, Unicode file names, duplicate pictures, replaced files and offline restore. Markdown contains a local asset and source URL. A missing book preserves explicitly inserted artwork.
- [ ] Record evidence and commit as `F1 Lift a cited illustration`.

### F2 · Expand a handwritten book margin

Select passage → Write in margin. Expand beside text in landscape, below it in portrait or as a temporary full page at narrow width. Close to a small marker. List all margins in reading order. Offer Reattach for ambiguity and Undo for an incorrect reattachment.

**Modify** — `B/BookReader.swift`, `B/BookReaderRefresh.swift`, `N/DomainWorkspace+Reading.swift`, `D/BookReading.swift`

**Create** — `D/MarginNote.swift` and `B/BookMargin.swift`. **Test** — `V/WorkflowFTests.swift`.

**Interface** — `func resolveMargin(_ note: MarginNote, in book: ReflowBook) -> BookPosition?`

- [ ] Build the F2 fixture. Write next to a paragraph with emoji and two identical sentences. Enlarge type, rotate and replace the EPUB with an ambiguous edition.
- [ ] Add `testF2Expandahandwrittenbookmargin()` with this expected result.

```swift
precondition(reflowed == expectedPosition && ambiguous == nil && note.page == originalPage)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Use the chosen reading notebook as durable owner. Associate one note page with a stable annotation or passage plus context. Store PDF coordinates independently. Reuse the active canvas and existing reading split. Deduplicate creation by source and draft ID. Persist a destination before showing a saved marker.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Interrupt at first stroke, close the book, remove an annotation, refresh a chapter, then restore from backup. Verify every note remains discoverable through its notebook. Confirm Pencil scrolling arbitration by hand.
- [ ] Record evidence and commit as `F2 Expand a handwritten book margin`.

### F3 · Collect highlights into chapter notes

Highlights → Collect by chapter. Choose notebook and chapters, preview counts and conflicts. Show jumps both ways, with a distinct Unplaced group. Offer Markdown with local images, citations and original links. Preserve the existing one-time highlights export.

**Modify** — `D/BookHighlightsExport.swift`, `B/BookReaderMarks.swift`, `N/DomainWorkspace+BooksIndex.swift`, `D/NotebookMarkdown.swift`

**Create** — `D/ChapterNotes.swift`. **Test** — `V/WorkflowFTests.swift`.

**Interface** — `func chapterChanges(marks: [BookAnnotation], prior: [UUID: UUID]) -> ChapterChanges`

- [ ] Build the F3 fixture. Collect three marks in two chapters, add personal commentary, recollect unchanged, edit one highlight and delete another.
- [ ] Add `testF3Collecthighlightsintochapternotes()` with this expected result.

```swift
precondition(second.insertions.isEmpty && changed.updates.count == 1 && changed.orphans.count == 1)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Use annotation UUID → generated block UUID mapping. Sort by chapter, block and offset with stable ID tie-break. Separate generated quotes from personal ink. Preserve modified blocks as local variants, show source changes and keep orphaned commentary. Apply accepted changes as one notebook transaction.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Retry after an interrupted save, merge duplicate imported marks, exercise chapter reordering and one very long chapter. Check repeated refresh adds zero duplicates and leaves annotations in the book untouched.
- [ ] Record evidence and commit as `F3 Collect highlights into chapter notes`.


## G · Quiet controls on an 11-inch iPad

### G1 · Hide controls while writing

Expose an immediate edge reveal and toolbar command. A held control remains active. Keep Undo reachable. With Reduce Motion, switch instantly. With VoiceOver or Switch Control, retain the controls by default.

**Modify** — `N/DomainWorkspace+ToolIsland.swift`, `N/DomainWorkspace+Layout.swift`, `C/DynamicSurface.swift`

**Create** — `D/WritingChrome.swift`. **Test** — `V/WorkflowGTests.swift`.

**Interface** — `mutating func update(contact: Bool, now: Int, blocked: Bool) -> Bool`

- [ ] Build the G1 fixture. Write, lift for 350 ms, write again and stop. Begin while a menu or VoiceOver is active.
- [ ] Add `testG1Hidecontrolswhilewriting()` with this expected result.

```swift
precondition(hiddenAt350 && !hiddenAt900 && !hiddenWhileBlocked)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Propose an opt-in Auto-hide setting. Fade idle tools on accepted contact and restore after 900 ms idle. Cancel prior timers on renewed contact, panel opening, app background and scene change. Keep the live canvas frame fixed. Respect layout lock and accessibility settings.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Write short words for a minute and inspect for flicker, viewport jumps or input loss. Test interrupted gestures, hover-only movement, erasing and companion pad use.
- [ ] Record evidence and commit as `G1 Hide controls while writing`.

### G2 · Radial tools near the Pencil

Map to configured squeeze or toolbar hold. Show a highlighted choice before lift. Release in the cancel area to dismiss. Keep double-tap, barrel roll, dial and custom shortcuts available. No opening during an active ink stroke.

**Modify** — `D/PencilQuickMenu.swift`, `N/DomainWorkspace+Pencil.swift`, `N/DomainWorkspace+CompanionPad.swift`

**Create** — `D/RadialPlacement.swift`. **Test** — `V/WorkflowGTests.swift`.

**Interface** — `func radialCenter(anchor: CGPoint, bounds: CGRect, radius: CGFloat) -> CGPoint?`

- [ ] Build the G2 fixture. Request the existing six actions near all corners. Give a pane less than 224 pt wide.
- [ ] Add `testG2RadialtoolsnearthePencil()` with this expected result.

```swift
precondition(safe.contains(circleBounds) && narrowCenter == nil)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Use existing context assignments. Propose 104 pt outer radius, 52 pt inner radius, 8 pt edge padding and a 20 pt cancel zone. Keep six reachable sectors. Clamp the center while preserving selection relative to its actual location. Use the existing list if the circle cannot fit.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Check all six sectors at each corner, left and right hands, squeeze unavailable, keyboard and large text. Confirm a cancelled squeeze leaves tool and history untouched.
- [ ] Record evidence and commit as `G2 Radial tools near the Pencil`.

### G3 · Handedness per notebook

Offer a live two-position preview in notebook settings. Restore inherited removes the local override. Changing hands affects control placement and preserves document coordinates and reading order.

**Modify** — `D/SpaceList.swift`, `N/DomainWorkspace+Settings.swift`, `N/DomainWorkspace+Reading.swift`, `N/DomainWorkspace+ToolIsland.swift`

**Create** — `D/HandLayout.swift`. **Test** — `V/WorkflowGTests.swift`.

**Interface** — `func preferredEdge(hand: HandChoice, manual: PhysicalEdge?, locked: Bool) -> PhysicalEdge`

- [ ] Build the G3 fixture. Set a global right hand, a left-hand override and a locked manual dock. Switch interface language to RTL.
- [ ] Add `testG3Handednesspernotebook()` with this expected result.

```swift
precondition(leftWriterEdge == .right && lockedEdge == manualEdge && unchangedPage == page)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Store System, Left or Right per notebook. Resolve explicit manual placement before suggestions. Keep the hand a physical preference independent of text direction. Mirror default tool, tab, hover and margin positions. Clamp unreachable saved docks after size changes.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Swap two notebooks with opposite settings, use Split View and rotate with a locked palette. Check the chosen hand remains consistent and the reading direction follows language.
- [ ] Record evidence and commit as `G3 Handedness per notebook`.

### G4 · One gesture for page-only focus

Offer two-finger double-tap on empty paper only if unassigned. Keep gesture configurable, with a toolbar shortcut and accessible Show controls action. Suppress while a stroke, text composition or modal is active.

**Modify** — `N/DomainWorkspace+Toolbar.swift`, `N/DomainWorkspace+Layout.swift`, `N/DomainWorkspace+Pencil.swift`

**Create** — `D/FocusReturn.swift`. **Test** — `V/WorkflowGTests.swift`.

**Interface** — `func restoredPanels(_ previous: FocusReturn, available: Set<UUID>) -> FocusReturn`

- [ ] Build the G4 fixture. Enter focus with one inspector and a floating reference, delete the reference in another window and exit.
- [ ] Add `testG4Onegestureforpageonlyfocus()` with this expected result.

```swift
precondition(returned.inspector == prior.inspector && returned.reference == nil)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Extend existing focus and Escape paths. Snapshot panel, dock and reference visibility per scene. Preserve tool, viewport and document state. Restore only compatible controls. Focus takes precedence over auto-hide. Cancel pending timers when focus starts.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Test conflicts with undo, fit and zoom shortcuts. Enter from notebook, desk and reader, rotate, then leave by the same action and Escape. Verify no permanent hidden state after relaunch.
- [ ] Record evidence and commit as `G4 One gesture for page-only focus`.

### G5 · Adapt to rotation and window size

Preserve selected sheet, active tool and unsaved writing across rotation. In a narrow window expose Return to reference. Keep the center of the active page visible. Offer scrollable lists for oversized tools.

**Modify** — `D/DrawingPaletteLayout.swift`, `D/ReaderSpread.swift`, `N/DomainWorkspace+Layout.swift`, `N/DomainWorkspace+Desk.swift`

**Create** — `D/WorkspaceFit.swift`. **Test** — `V/WorkflowGTests.swift`.

**Interface** — `func arrangement(for size: CGSize, keyboard: CGRect, largeText: Bool) -> WorkspaceArrangement`

- [ ] Build the G5 fixture. Exercise 1180 × 820, 820 × 1180, 744, 507 and 320 pt widths. Introduce a keyboard while reading beside a page.
- [ ] Add `testG5Adapttorotationandwindowsize()` with this expected result.

```swift
precondition(landscape == .beside && portrait == .stacked && narrow == .single)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Use available geometry and the minimum editor size from the shared contract. Prefer beside at 840 pt and wider in landscape. Use stacked when it fits. Save the center page point, passage and manual dock. Apply one layout transition after contact ends. Prevent feedback loops on fractional sizes.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Measure unobstructed drawing area with optional panels closed. Report union of occluded rectangles clipped to the safe canvas, divided by the safe canvas. Require at least 85% clear in both reference orientations. Record actual touch target sizes and accessibility overflow.
- [ ] Record evidence and commit as `G5 Adapt to rotation and window size`.


## H · Living ink, paper and release

### H1 · Integrate living ink with the active editor

Keep aging and reverse-leaf show-through opt-in. A trace guide suppresses reverse-leaf distraction while tracing. Preserve ordinary erasing. Offer the knife as a distinct deliberate action with a trace preview and undo. Use the pencil case for swatch selection.

**Modify** — `D/VectorInk.swift`, `C/VectorInkView.swift`, `C/LivePageCompositor.swift`, `N/BetaTools.swift`, `N/PageThumbnailCache.swift`

**Create** — `V/InkWorkflowTests.swift`. **Test** — `V/InkWorkflowTests.swift`.

**Interface** — `func inkWorkflowTest() throws`

- [ ] Build the H1 fixture. Load an undated legacy stroke, a dated iron-gall stroke, and a masked textured layer. Render the same document before, during and after drying with a fixed clock.
- [ ] Add `inkWorkflowTest()` with this expected result.

```swift
precondition(before == afterPreview && dryFrame == reopenedFrame && staleCommitRejected)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Compare the reviewed branch with the target using git merge-base and git diff. Bring in the reviewed shading, InkLook, InkEdge, PageAge, ShowThrough, ScribesKnife and SwatchBook changes with their tests. Preserve both desk and backup work when resolving overlaps. Route live canvas, scrap thumbnails and exports through consistent appearance rules. Key caches by resolved look. Schedule redraws only for visible drying ink.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Run the seven ink cases below. Simultaneously edit a source in another window and verify stale commits are rejected. Close and reopen mid-dry. Check 100 strokes and a dense page for idle redraws.
- [ ] Record evidence and commit as `H1 Integrate living ink with the active editor`.

### H2 · Prove export and recovery across workflows

Show an export summary listing references, embedded assets, omitted guides and unresolved source count. Offer retry for failed saves. For sensitive content show the exact visibility rules before writing a file.

**Modify** — `D/DomainPackage.swift`, `D/NotebookTools.swift`, `N/NotebookExportSheet.swift`, `N/ProfessionalExport.swift`, `D/NotebookMarkdown.swift`

**Create** — `V/NotebookWorkflowRestoreTests.swift`. **Test** — `V/NotebookWorkflowRestoreTests.swift`.

**Interface** — `func notebookWorkflowRestoreTest() throws`

- [ ] Build the H2 fixture. Create a small mixed library, interrupt backup, restore to a clean destination, then restore again with conflicting IDs and existing desk preferences.
- [ ] Add `notebookWorkflowRestoreTest()` with this expected result.

```swift
precondition(restored.visibleLinks == expectedLinks && originalBytes == sourceBytes && duplicatePageCount == 0)
```

- [ ] Run the verification cycle above and reproduce the missing behavior against the fixture.
- [ ] Implement the interface. Exercise native editable export, portable backup and the newer ZIP path against each ownership rule. Reconcile the ink branch's archive reader before adding new records. Validate destination IDs and assets before publishing references. Keep unresolved links visible. Check low storage, malformed input and unavailable folder access.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Compare independent PDF, PNG, SVG and Markdown readers. Run clean and populated restores. Force-quit after each persistence boundary, reopen, and verify all previously committed ink remains reachable.
- [ ] Record evidence and commit as `H2 Prove export and recovery across workflows`.

### H3 · Accept the integrated notebook on the actual iPad

Start cold, resume a desk, write, trace, cite, search, switch collections, correct a mistake, export and restore. Repeat with text enlargement and VoiceOver. Allow the owner to assess feel, reach and distraction on the physical device.

**Modify** — `N/DeviceBenchmark.swift`, `V/main.swift`, `UITests/WorkspaceAcceptanceTests.swift`

**Extend** — `Grimoire.swiftpm/Documentation/Engineering/TEST_PLAN.md`. **Test** — `UITests/WorkspaceAcceptanceTests.swift`.

**Interface** — `func testPersonalNotebookDay() throws`

- [ ] Build the H3 fixture. Use one clean fixture and one upgraded library, preserving a copy of both. Execute the three day-in-the-life scenarios and every prior regression on the same candidate.
- [ ] Add `testPersonalNotebookDay()` with this expected result.

```swift
XCTAssertTrue(lostStrokes == 0 && duplicateStrokes == 0 && unexpectedSourceChanges == 0)
```

- [ ] Record the baseline on the candidate once native execution is authorized.
- [ ] Implement the interface. Extend the existing hardware checklist with build, OS, iPad model, Pencil, orientation, window size, expected result, observed result, evidence and issue link. Compare fixed workloads with the same-device baseline. Capture a screen recording for gesture defects and reproducible sample pages for rendering defects.
- [ ] Connect the controls described above and verify the visible result on the normal entry path.
- [ ] Repeat the verification cycle. Review every pending KAN-133 acceptance row alongside the new journeys. Record pass, fail or blocked per build. Keep unresolved regressions visible in Jira. Publish a release recommendation only when the blocking criteria below pass.
- [ ] Record evidence and commit as `H3 Accept the integrated notebook on the actual iPad`.

## Living ink integration matrix

| Jira | Existing source on b110c04 | Integrated acceptance |
|---|---|---|
| KAN-146 and 147 | VectorInk, InkShading | Older strokes without timestamps load. Fast and slow strokes differ with the chosen preset. Shade older ink is one reversible edit. Duplicate and restore retain authored dates. |
| KAN-148 | InkLook | Iron gall darkens according to elapsed time. Reopening or backgrounding does not restart drying. A clock adjustment cannot create negative elapsed time. Check light and dark paper. |
| KAN-149 | PageAge and AgedPageSheet | Compare current, 1, 50 and 300 years. Cancelling leaves the source revision unchanged. Label any deliberately rendered aged copy and preserve the original. |
| KAN-150 | ShowThrough | Verify front and back pairing on odd and even pages, across insertion and in RTL. Keep the effect out of exports, scraps and thumbnails containing hidden source material. |
| KAN-151 | InkEdge | Render identical strokes on parchment and cotton at 100%, 200% and print size. Paper texture changes the edge while stroke geometry and hit testing stay stable. |
| KAN-152 | ScribesKnife | Compare ordinary erasing and scraping. A single undo restores the exact original. Reject locked or linked targets and retain the selected regular eraser on exit. |
| KAN-153 | SwatchBook | Include date, tool and paper in the swatch. Reopening with a removed brush preserves the sample. Selecting a swatch changes the active case only through an explicit action. |

## Ownership and export matrix

| Item | Authoritative location | Native recovery | PDF and PNG | SVG and Markdown |
|---|---|---|---|---|
| Desk, stacks, bookmarks | Library preferences scoped to desk | Full backup. Preview conflicts before importing arrangements into a populated library | Omit interface | Omit interface |
| Ink and local edits | Owning page and layer | Editable document plus full backup | Render visible edits, with paper per format | Eligible vectors only in SVG. PNG companion in Markdown |
| Linked scrap | Destination anchor plus source revision | Restore targets by ID. Missing IDs show repair action | Render resolved visible region only. Explicitly report missing references | Exclude unsupported vectors. Markdown adds source URL and local visible asset |
| Figure explicitly inserted | Image layer plus book citation | Embedded pixels survive missing book | Include visible image and caption | Markdown asset with source URL. SVG omits raster |
| Float, tracing guide and reverse leaf | Scene state or optional guide | Reconnect if permitted | Omit unless explicitly converted to artwork | Omit |
| Ribbon, section tab, case | Notebook metadata | Remap internal IDs for independent copies. Resolve external brushes or flag unavailable | Omit interface | Omit interface |
| Margin and chapter notes | Reading notebook with source links | Preserve personal ink and reattachment information | Export selected visible note pages | Markdown keeps quotes ordered, relative assets and passage links |
| Living ink | Authored stroke plus compatible appearance settings | Retain editable stroke data | Use stable export appearance. Record the render time once for the export | Outline supported ink and disclose unsupported texture effects |

**Visibility contract.** Hidden content stays in native backups and editable exports. A linked crop must never include hidden layers, material outside its mask, OCR from the surrounding page or cached previews of a now-hidden source. The existing text export can include eligible text under another visible layer. Preserve the warning and offer a visual-only path for confidential pages.

**Failure boundaries.** Capture the source revision before asynchronous work. Recheck ownership before publishing results. For an obsolete thumbnail, discard and request the new revision. For a stale edit, retain pending input and present recovery. For a failed cross-notebook insertion, discard uncommitted destination data. For moves, use the existing verified transfer protocol. For a missing book, preserve the note and any explicitly embedded figure. Undo of a move after a later edit must refuse destructive reversal.

## Device lab and evidence

### Repeatable test library

- Work contains a 20-page meeting notebook, an action list, two linked diagrams and a locked private layer. Create a second notebook with an identical page title and a distinct UUID.
- Reading contains a PDF with a crop box and pages rotated through all four right angles, plus an EPUB with repeated paragraphs, emoji, footnotes, images and tables. Prepare a second edition with reordered chapters and a removed figure.
- Sketch contains a 360 × 504 pt mixed page at 150 DPI, expected 750 × 1050 pixels, plus a spread, an infinite sheet and a dense textured painting. Include a mask, clipped group, translucent paint, hidden group and linked quote.
- Keep one legacy library before the new fields. Include a missing brush, missing source, no collection, two windows and one desk with a pin 80 viewport widths away. Back up fixtures before destructive recovery tests.
- Create a stress copy with 50 pins, 10 stacks, 200 region links, 1,000 searchable marks and a 300-page reference book. Record fixture sizes and random seed. Measure initial loading separately from warm cache.

### Measurement procedure

1. Record device model, OS, battery mode, thermal state, free space, Pencil and build. Use identical fixtures and display settings for the baseline and candidate.
2. Run five cold opens and ten warm switches. Record median and worst case. Measure Pencil contact to visible mark, stroke completion to saved revision, thumbnail refresh, chapter reflow and memory before and after closing the desk.
3. Collect at least 100 alternating strokes for latency percentiles. At 60 Hz one frame is 16.7 ms, at 120 Hz it is 8.3 ms. Compare p50 and p95 at the same refresh rate. Propose investigation for a regression of more than one frame at p95. Use KAN-23 and KAN-24 to ratify device budgets.
4. For drawing coverage, collect the safe canvas bounds before overlays. Intersect tools, tabs and fixed chrome with that rectangle. Union overlapping areas once. Clear percentage = 100 × (1 − covered area / safe area). At 1180 × 820 with zero insets the maximum covered area is 145,140 square points. Repeat with real insets and the opposite orientation.
5. Run a 30-minute mixed session with repeated desk swaps, a large PDF, tracing, book reflow and living ink. Record hitches, peak memory, retained canvases and thermal change. Repeat after closing all panels. Check that hiding the desk stops invisible work.
6. Repeat critical actions with VoiceOver, largest Dynamic Type, Reduce Motion, left and right hand, keyboard attached, touch-only interaction, and Pencil lacking hover and squeeze. Rotate while dragging, saving, highlighting and restoring.
7. Compare PDF pagination and bounds in another viewer, transparent PNG on white and charcoal, SVG masks and geometry in an independent vector editor and unzipped Markdown offline. Restore the full library onto a clean destination, then into a populated one. Check every target and report collisions.

### Release decision

| Severity | Examples | Decision |
|---|---|---|
| Blocker | Lost, duplicated or misdirected strokes, corrupt restore, private content leak, unrecoverable page | Stop rollout, preserve fixtures, reproduce and fix before the next build |
| Major | Broken return to passage, unreachable controls, persistent misalignment, regression in existing export or device acceptance | Hold the affected feature until corrected and rerun adjacent workflows |
| Minor | Cosmetic spacing or animation differences with a working accessible route | Record issue and owner decision with screenshot |

Record one row for each device case using the following fields. A source review, a domain pass and a successful iPad build each answer different questions. Mark a device case passed only after observing the expected result.

| Build and commit | Case | Device and window | Expected | Observed | Evidence | Result |
|---|---|---|---|---|---|---|
| Candidate | A2 alternating ink | 11-inch landscape | 100 accepted, zero lost, zero duplicated | Awaiting device run | Attach trace | Pending |

## Product decisions to review

The following defaults keep the first implementation reversible. The owner can change them before the corresponding task begins.

| Decision | Proposed starting behavior | Why it matters |
|---|---|---|
| Writing on the desk | Pencil writes immediately, fingers arrange via headers, one active writer per scene | Keeps the first mark responsive and history attributable |
| Stacks and named arrangements | Desk-local, explicit grouping, snapshots store positions and references | Restoring an old layout preserves newer writing |
| Scraps and citations | Scraps follow the source. Inserted figures keep a cited copy. Freezing a scrap is explicit | A link can change, while an illustration in permanent notes remains available |
| Case inheritance | Per-slot overrides, collection defaults, then application defaults | Moving a notebook preserves personal choices |
| Physical controls | Auto-hide and radial shortcuts opt-in. Respect existing assignments | Protects established Pencil habits |
| Ink and exports | Aging and reverse-leaf effects start as view options. Committed marks export predictably | The user can reproduce a print without changing the original |

## Tracking and handoff

Use the task IDs in review notes and proposed Jira children. Link A to KAN-134, C to KAN-122/135, B and F to KAN-137, H to KAN-136/138 and hardware evidence to KAN-15/23/24/43. D, E and G need scope review before assigning a release. Keep the existing 1.0 candidate checklist, the living-ink integration branch and later book-summary work traceable separately. Estimate implementation dates after measuring the A2 activation prototype and the F2 reflow fixture. The highest uncertainty is the first Pencil stroke on a cold notebook, followed by cross-gutter raster continuity and reanchoring after an edition change.
