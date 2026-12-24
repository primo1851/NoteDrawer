# One Home for Each Thing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give every item in an open notebook one menu row, two taps away, and show the main Drawing and Apple Pencil settings first.

**Architecture:** `NavigationMap` (Core/Domain, tested on Linux) becomes the only list of rows for all three notebook menus, with a section for each heading. A new domain type, `BarTool`, works out which tools the bar isn't showing, and ⋯ lists those. The Notebook, View and Knowledge panels are deleted.

**Tech Stack:** SwiftUI (iOS 17, iPad), Swift 5 language mode; domain harness with `swiftc` on Linux; XCUITest (syntax-checked only on Linux).

**Spec:** `docs/superpowers/specs/2026-12-22-one-home-for-each-thing-design.md`

**Start only when** the owner says 1.1 has passed the iPad test route (`Grimoire.swiftpm/Documentation/Engineering/iPad-Test-Route.md`) and any fixes from it have landed.

## Global Constraints

- Every row in an open notebook is at most two taps away. One level: no submenus and no panels.
- No stored setting, Pencil squeeze choice, Companion pad action, deep link or key command changes its name or meaning.
- KAN-1: accessible names, 44-point targets, Dynamic Type, Reduce Motion, US spelling; KAN-128 tokens and text styles only.
- UI tests change in the same commit as what they test.
- Builds and CI are not checked (repo skill `grimoire-workflow`). Before each commit: domain harness, `swiftc -frontend -parse` over Sources, Verification and UITests, `scripts/ci/polish-lint.sh`, `git diff --check`.
- This change ships alone, in its own TestFlight build.

Harness, from `Grimoire.swiftpm`: `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o /tmp/gv && stdbuf -oL /tmp/gv`

Short names below: `Notebook/` is `Grimoire.swiftpm/Sources/Features/Notebook/`, `Domain/` is `Grimoire.swiftpm/Sources/Core/Domain/`.

## Review Focus

1. Calm mode with the tools in the top bar: size, layers and smudge have no button there, so ⋯ must list them (Task 1 test).
2. Tools hidden from the Companion pad must appear in ⋯ (Task 1 test); tools merely collapsed must not, since one tap brings them back (Task 2 UI test).
3. Notes beside a book: the Pages menu must not offer the three layouts, because choosing one there would change what the notebook remembers for full screen (Task 3 test).
4. Commands run from the palette on Home: Version history acts on the open notebook, so the shell closes first; Settings, Import and Back up must open over Home (Task 3 test).
5. Someone who changed a setting that moves to Advanced must find it as they left it (Task 4 test).

---

### Task 1: Which tools the bar isn't showing (domain)

**Files:**
- Create: `Domain/BarTool.swift`
- Modify: `Domain/DrawingPaletteLayout.swift`
- Test: `Grimoire.swiftpm/Verification/DrawingPaletteLayoutTests.swift`, registered in `Verification/main.swift` after `drawingPaletteLayoutTest()`

**Interfaces — Produces:**
- `enum BarTool: String, CaseIterable`, in this order: `pen = "Pen", highlighter = "Highlighter", eraser = "Eraser", smudge = "Smudge", lasso = "Lasso", size = "Size", guides = "Guides", capture = "Capture", layers = "Layers", ink = "Ink color"`
- `static func missing(shown: Set<BarTool>, drawing: Bool, adjustable: Bool, guidesPinned: Bool) -> [BarTool]`: in case order, everything not in `shown`, leaving out smudge unless `drawing`, size unless `adjustable`, guides unless `guidesPinned`.
- `static func docked(drawing: Bool, adjustable: Bool, guidesPinned: Bool, calm: Bool) -> Set<BarTool>`: what the top bar shows when tools don't float. Always pen, highlighter, eraser, lasso, ink; guides when pinned; layers, size when adjustable and smudge when drawing, except in Calm. Never capture.
- `DrawingPaletteLayout.init(size:preferVertical:adjustable:guidesPinned:calm:drawing:)`, `drawing` defaulting to false; new `let showsSmudge: Bool`, reserved after lasso and before capture as `drawing && !calm`, and counted in `footprint`.
- `DrawingPaletteLayout.shown: Set<BarTool>`, `FavoritePenLayout.shown(adjustable: Bool) -> Set<BarTool>`. Both follow the slot rules in `standardIslandTools` and `favoriteTools` (pen from 2 slots, eraser 3, ink 4; favorites show size from 6 when adjustable).

- [ ] **Step 1: Write the failing test** `barToolTest()`:

```swift
func palette(_ width: CGFloat, calm: Bool = false, drawing: Bool = false) -> DrawingPaletteLayout {
    DrawingPaletteLayout(size: CGSize(width: width, height: 1180), preferVertical: false, adjustable: true,
                         guidesPinned: true, calm: calm, drawing: drawing)
}
func missing(_ shown: Set<BarTool>, drawing: Bool = false) -> [BarTool] {
    BarTool.missing(shown: shown, drawing: drawing, adjustable: true, guidesPinned: true)
}
// Room for everything: nothing is missing, and Smudge takes one recent ink's place.
precondition(missing(palette(1180).shown).isEmpty && palette(1180).recentCount == 2)
precondition(missing(palette(1180, drawing: true).shown, drawing: true).isEmpty)
precondition(palette(1180, drawing: true).recentCount == 1)
// Calm mode, a narrow window, and the Favorites palette.
precondition(missing(palette(820, calm: true).shown) == [.highlighter, .lasso, .size, .guides, .layers])
precondition(missing(palette(320, drawing: true).shown, drawing: true) == [.highlighter, .smudge, .lasso, .guides, .capture])
let favorites = FavoritePenLayout(size: CGSize(width: 820, height: 1180), preferVertical: false)
precondition(missing(favorites.shown(adjustable: true)) == [.highlighter, .lasso, .guides, .capture, .layers])
// Tools in the top bar, and in Calm mode there.
precondition(missing(BarTool.docked(drawing: true, adjustable: true, guidesPinned: true, calm: false), drawing: true) == [.capture])
precondition(missing(BarTool.docked(drawing: false, adjustable: true, guidesPinned: true, calm: true)) == [.size, .capture, .layers])
// Hidden tools are all listed, but never one that doesn't apply now.
precondition(missing([]).count == BarTool.allCases.count - 1)
let none = BarTool.missing(shown: [], drawing: false, adjustable: false, guidesPinned: false)
precondition(!none.contains(.smudge) && !none.contains(.size) && !none.contains(.guides))
print("PASS: every tool is on the bar or listed in the page menu, in Calm mode, narrow windows, Favorites and the top bar")
```

- [ ] **Step 2:** Run the harness. Expected: compile error, `cannot find 'BarTool' in scope`.
- [ ] **Step 3:** Write `BarTool.swift` and the `DrawingPaletteLayout` change. No other caller needs to change yet.
- [ ] **Step 4:** Run the harness. Expected: the new PASS line, and `PASS: compact palette, calm mode…` still there.
- [ ] **Step 5:** Commit: `Work out which tools the bar isn't showing`.

### Task 2: Drawing tools move from ⋯ to the tools

**Files:**
- Modify: `Domain/NavigationMap.swift`, `Notebook/DomainWorkspace+ToolIsland.swift`, `Notebook/DomainWorkspace+Toolbar.swift`, `Notebook/DomainWorkspace+Reading.swift` (`studyMenu`), `Notebook/DomainWorkspace+Colors.swift`, `Notebook/WritingQuickControls.swift` (`DrawingSizeControls`), `Notebook/DomainWorkspace.swift` (state)
- Test: `Verification/NavigationMapTests.swift`, `UITests/WorkspaceTestSupport.swift`, `UITests/WorkspaceAcceptanceTests.swift`, `UITests/ScreenTourTests.swift`, `UITests/FeaturePassTests.swift`

**Interfaces:**
- Consumes: `BarTool`, `showsSmudge`, `shown` (Task 1).
- Produces:
  - `NavigationPlacement.tools` (1 tap) and `.toolOption` (2 taps), both rooted at `.notebook`; `path` prefix "Tools".
  - `PageMenuSection` cases `page = "Page", view = "View"` (`tools` is removed).
  - `var missingTools: [BarTool]` and `@ViewBuilder var missingToolRows: some View` on `DomainWorkspace`.
  - `func useRoundEraser()`; `DrawingSizeControls(…, more: (title: String, open: () -> Void)? = nil)`.
  - UI test helper `func openTool(_ name: String)`: Layers and Smudge by their button on the bar, Transform by Lasso then Layer, and each from ⋯ when it isn't on the bar.

- [ ] **Step 1: Change `navigationMapTest`** so it fails:

```swift
precondition(NavigationMap.path("Layers") == "Tools › Layers")
for (name, taps) in [("Layers", 1), ("Smudge", 1), ("Lasso", 1), ("Transform", 2), ("Tool controls", 2),
                     ("Writing brush settings", 2), ("Use round eraser", 2)] {
    precondition(all.first { $0.name == name }?.placement.taps == taps, name)
}
precondition(PageMenuSection.allCases.map(\.rawValue) == ["Page", "View"])
precondition(NavigationMap.pageMenu(.page).contains { $0.name == "Recognize handwriting" })
```

  Remove the `pageMenu(.tools)` and `"Page menu › Tools › Layers"` lines. Run the harness: it fails to compile (`tools` placement).
- [ ] **Step 2: The map.** `.tools`: Lasso · lasso · tool.lasso, Layers, Smudge. `.toolOption`: Transform, Tool controls, Writing brush settings, Use round eraser. Recognize handwriting joins `.pageMenu(.page)`. Symbols and palette ids stay. Harness passes.
- [ ] **Step 3: The bar.** A Smudge button (`hand.draw`, name "Smudge", action `openSmudge`, selected while `smudgeInk`) after the eraser when `toolMode == .draw`: in `standardIslandTools` when `layout.showsSmudge`; in `barTools` and the narrow `ReleaseToolbarLayout` when not Calm. The narrow layout also gains the pinned guides button it lacks today, so `docked` is true for both. `toolIsland` passes `drawing: toolMode == .draw`.
- [ ] **Step 4: `missingTools`.** `@State var islandSpace = CGSize.zero`, set with `onGeometryChange` from the size `toolIsland(in:)` receives. `missingTools` is empty in precision mode or while `islandSpace` is zero. Otherwise the shown set is: `docked(…)` when tools don't float on the page; empty when `islandHidden`; else the Favorites or standard layout, whether or not the island is collapsed.
- [ ] **Step 5: `missingToolRows`.** A `Section("Tools")`, left out when there is nothing to list, one button for each tool with the action its bar button has. Size is named `quickAdjustmentTitle`; Guides, Highlighter and Lasso show a checkmark when on. It goes last in `moreTools` and in `studyMenu`. Delete from the island handle's touch-and-hold menu: the adjustment row, Show layers, Toggle guides, Highlighter, Lasso and Capture.
- [ ] **Step 6: Second-tap options.** `DrawingSizeControls` shows `more` as a full-width text button under the slider. `quickAdjustmentPopover` passes "Brush settings" (`showWritingBrushSettings`) while writing with a writing brush layer, else "All tool controls" (`showingToolControls`). Close the popover, then open the sheet 0.35 s later, as `quickPenPopover`'s `details` does. The eraser's touch-and-hold menu gains "Use round eraser" when `eraseInk && activeEraserBrush != nil`; the palette command and this row both call `useRoundEraser()`.
- [ ] **Step 7: UI tests.** `moreItem` waits for "Add sticky note" instead of "Tool controls". `testMoreIsOneLevel` expects `["Add sticky note", "Page setup", "Page only"]` and no "Layers". `test203` and the tour open Tool controls through `typeInCommandPalette("tool controls")`. The tour's Layers step and `test2205`'s Layers entry use `openTool("Layers")`; `test2205` drops "Tool controls" from its ⋯ list. Add `testCalmModeListsHiddenToolsInMore`: launch with `-grimoire.calm YES`, open ⋯, expect "Layers" and "Highlighter". Add `testCollapsedToolsAreNotListedInMore`: collapse the tools from their handle, open ⋯, expect no "Layers".
- [ ] **Step 8:** Run all four checks. Expected: harness passes, parse and lint report nothing. Commit: `Keep drawing tools with the tools; list the ones that don't fit in the page menu`.

### Task 3: Three menus from one map; the panels go

**Files:**
- Modify: `Domain/NavigationMap.swift`, `Domain/WorkspaceActions.swift` (delete `WorkspaceActionsSection`), `Domain/HoverHelp.swift`, `Notebook/CommandPaletteView.swift` (`PaletteCommand`), `Notebook/DomainWorkspace+Colors.swift`, `Notebook/DomainWorkspace+Toolbar.swift`, `Notebook/DomainWorkspace+Layout.swift` (909, 938), `Notebook/DomainWorkspace.swift` (`actionsSection`, `backupActionsExpanded`), `Notebook/DomainWorkspace+PagesLayers.swift` (462), `Notebook/DomainWorkspace+Writing.swift` (the sheet's title), `scripts/ci/polish-lint.sh`
- Test: `Verification/NavigationMapTests.swift`, `Verification/main.swift` (1305–1306, 1366), the four UI test files from Task 2 and `UITests/OrganisingTests.swift`

**Interfaces — Produces:**
- All three section types are `CaseIterable`: `enum PagesMenuSection: String { go = "Go", layout = "Layout", paper = "Paper" }`; `PageMenuSection { add = "Add", page = "This page", view = "View" }`; `NotebookMenuSection { open, find, notebook, app }` with `var heading: String?` (nil, "Find", "This notebook", nil).
- `NavigationPlacement.pagesMenu(PagesMenuSection)`, `.notebookMenu(NotebookMenuSection)`, `.pageSettings` (2 taps, path prefix "Page settings"). Menu paths leave the heading out: "Page menu › Page card".
- `static func pagesMenu(_:besideBook: Bool = false)`, `pageMenu(_:)`, `notebookMenu(_:)`, each `-> [NavigationDestination]`; with `besideBook`, `.layout` holds only Writing zoom and Fit page.
- `static let formerNames: [String: [String]]`: palette id to old names.
- `PaletteCommand.selected: Bool?` (nil when it isn't a choice).

The rows, in order (name · symbol · palette id; **new** ids need a `PaletteCommand`):

| Placement | Rows |
|---|---|
| pagesMenu(.go) | Previous page · chevron.left · page.previous; Next page · chevron.right · page.next; Page thumbnails · square.grid.2x2 · panel.pages; Notebook outline · list.bullet.indent · panel.outline; Contents · list.bullet.indent · page.contents; Back to previous passage · arrow.uturn.left · page.back-passage |
| pagesMenu(.layout) | Single page · rectangle.portrait · **page.layout-single**; Two-page spread · book · **page.layout-spread**; Continuous scrolling · rectangle.stack · **page.layout-scrolling**; Writing zoom · magnifyingglass · page.zoom; Fit page · arrow.up.left.and.arrow.down.right · **page.fit** |
| pagesMenu(.paper) | Page settings · doc.badge.gearshape · page.settings; Show guides · eye · **page.guides-show**; Edit guides · ruler · page.guides; Pin guides to toolbar · pin · **page.guides-pin**; Pin to desk · pin · **page.pin-desk** |
| pageMenu(.add) | Add sticky note, Clip a photo, Paste (as today); Reusable assets · square.stack · **notebook.assets** |
| pageMenu(.page) | Page card, Links and backlinks, Reference window, Recognize handwriting (as today); Replay page · play.circle · notebook.replay; Age the page · hourglass · page.age; Shade older ink · drop · page.shade-ink |
| pageMenu(.view) | Companion pad, Page only, Command palette (as today) |
| notebookMenu(.open) | New notebook · plus · notebook.new; Import · square.and.arrow.down · library.import; Close current tab · xmark · **notebook.close-tab** |
| notebookMenu(.find) | Go to notebook or page, Today's page, Search notebooks (as today) |
| notebookMenu(.notebook) | Export notebook (as today); Version history · clock.arrow.circlepath · **notebook.history**; Back up all notebooks · externaldrive.badge.plus · library.backup; Open in new window (as today) |
| notebookMenu(.app) | Settings · gearshape · app.settings |
| pageSettings | Cover, tracing and geometry · ruler · **notebook.tools** |
| settings (added) | Save now · checkmark.circle · **notebook.save**; Page thumbnail rail · sidebar.left · **view.page-rail** |

Palette only, outside the map because it is three taps away: Page overview · square.grid.2x2 · **page.overview**.

- [ ] **Step 1: Change `navigationMapTest`** so it fails:

```swift
let inside = all.filter { $0.placement.root == .notebook }
precondition(Set(inside.map(\.name)).count == inside.count, "one home for each name")
precondition(Set(inside.map(\.paletteID)).count == inside.count, "one home for each command")
precondition(PagesMenuSection.allCases.map { NavigationMap.pagesMenu($0).count } == [6, 5, 5])
precondition(PageMenuSection.allCases.map { NavigationMap.pageMenu($0).count } == [4, 7, 3])
precondition(NotebookMenuSection.allCases.map { NavigationMap.notebookMenu($0).count } == [3, 3, 4, 1])
precondition(NavigationMap.pagesMenu(.layout, besideBook: true).map(\.name) == ["Writing zoom", "Fit page"])
precondition(!all.contains { $0.name.hasSuffix(" panel") })
precondition(NavigationMap.path("Page card") == "Page menu › Page card")
precondition(NavigationMap.path("Page settings") == "Pages › Page settings")
precondition(NavigationMap.path("Age the page") == "Page menu › Age the page")
for id in ["notebook.history", "notebook.assets", "notebook.tools", "page.layout-spread", "page.fit"] {
    precondition(NavigationMap.closesShell(id), id)
}
for id in ["app.settings", "library.import", "library.backup", "notebook.new", "notebook.save"] {
    precondition(!NavigationMap.closesShell(id), id)
}
// An old name still finds the thing in the palette.
for (old, id) in [("page setup", "page.settings"), ("notebook panel", "notebook.history"), ("view panel", "page.layout-single"),
                  ("knowledge panel", "notebook.assets"), ("fit canvas", "page.fit"), ("connections", "panel.links"),
                  ("tags", "panel.links"), ("tracing", "notebook.tools"), ("portable backup", "library.backup")] {
    precondition(NavigationMap.formerNames[id]?.contains(old) == true, old)
}
```

  In `former`, "Page setup" becomes "Page settings", "Calligraphy guides" becomes "Edit guides", and the three panels are removed. Run the harness: it fails to compile.
- [ ] **Step 2: The map, sections and `formerNames`.** Remove `WorkspaceActionsSection`, its two `main.swift` checks and the `HoverHelp` check on 1366, and trim their PASS texts to what is still tested. Harness passes.
- [ ] **Step 3: The palette.** Add the 14 new commands with the actions today's panel rows have. For Version history that includes saving and loading `availableRevisions()` first. Page settings and the three guides commands take their row's name. State shows in the title: "Hide guides", "Unpin guides", "Close writing zoom" (`toggleWritingZoom`), "Hide page thumbnail rail". The layouts set `selected`. "Close current tab" exists only with more than one tab. Remove the three panel commands. `paletteCommands` returns every command with its `formerNames` added to its keywords.
- [ ] **Step 4: The menus.** `mapItems` draws a command with a `selected` value as a `Toggle`, so iPadOS shows its checkmark and VoiceOver reads it as selected; `menuTitle` also accepts titles that start with "Unpin". `workspacePagesMenu`, `moreTools` and `notebookSwitcher` each loop over their sections; Pages passes `besideBook: readingBookID != nil`. The title menu keeps the open notebooks at the top.
- [ ] **Step 5: Delete the panels:** `actionsPanel`, `openActions`, `actionRow`, `layoutRow`, `actionHeading`, `actionsSection`, `backupActionsExpanded` and their branch in `presentedWorkspacePanel`. Page settings' link and its sheet's title both become "Cover, tracing and geometry". Remove `HoverHelp` entries for rows that no longer exist ("Pages and page settings", "Paper, tracing and geometry", "Import portable backup", "Export portable backup", "Connections and tags").
- [ ] **Step 6: Lint.** In `check_navigation`, compare a new `pagesMenuItems` in `WorkspaceTestSupport.swift` with the map, as it does `notebookMenuItems`.
- [ ] **Step 7: UI tests.** `moreItem` gains the Pages menu, waiting for "Page thumbnails"; the title menu waits for "Go to notebook or page". Then:
  - `test603`: open Pages, choose Two-page spread, relaunch, expect it selected; the same for Single page. The "Close actions" checks go.
  - `test1104`: check labels in all three menus instead of the panels.
  - `testMoreIsOneLevel`: ⋯ has Add sticky note, Replay page, Page only; the title has Export notebook, Version history, Settings; no menu has a row ending in " panel".
  - `test301_CounterOpensPageChoices` and `test2204`: "Page settings" instead of "Page setup", plus "Contents" and the three layouts.
  - `test2205`: delete the panel part; its list uses "Page settings" and "Edit guides", and gains "Version history" and "Reusable assets".
  - Screen tour: wait for "Go to notebook or page" and "Add sticky note"; "Page setup" becomes "Page settings".
  - `test2002`: its message says "Page menu › Companion pad".
- [ ] **Step 8:** Run all four checks, then commit: `Give each notebook item one menu row; remove the three panels`.

### Task 4: Main settings first, the rest under Advanced

**Files:**
- Modify: `Notebook/DomainWorkspace+Settings.swift` (`drawingSettings`, `pencilSettings`)
- Test: `UITests/FeaturePassTests.swift`

**Interfaces — Produces:** `advancedDrawingSettings` and `advancedPencilSettings`, each a `Form` reached by a `NavigationLink("Advanced")` in the last section, titled "Advanced drawing" and "Advanced Apple Pencil".

- [ ] **Step 1: UI tests.** In the settings test at 531, look for "Pencil cursor (hover and contact)" after tapping Advanced. Add `testAdvancedSettingsKeepTheirValue`: Settings › Drawing › Advanced, flip "Dip pen runs dry", relaunch, expect the flipped value there, then flip it back.
- [ ] **Step 2: Drawing.** Main, under today's headings: Steadiness · Ignore my palm while writing, Two- and three-finger tap to undo and redo, One finger moves and turns pages · Living ink · Hold to straighten lines, Eraser goes back to the pen, Erase whole strokes. Advanced: the other nine from the spec's table, under the same headings. Iron gall ink darkens stays disabled while Living ink is off.
- [ ] **Step 3: Apple Pencil.** Main: Pressure, Find my pressure, Squeeze, Circle and hold to select · Double-tap (both) · Practice (both). Advanced: everything else. The first footer ends "Choose what each squeeze shortcut does under Advanced."
- [ ] **Step 4: Footers.** Each sentence goes with the control it describes. Bindings and `@AppStorage` keys don't change: `git diff` on this file shows no `AppStorage` line and no changed `$` name.
- [ ] **Step 5:** Run all four checks, then commit: `Show the main Drawing and Pencil settings first`.

### Task 5: Every word points to the new places

**Files:**
- Modify: `scripts/ci/polish-lint.sh`, `Notebook/HelpGuide.swift`, `Domain/FeatureTour.swift` (108, 119), `Notebook/DomainWorkspace+Settings.swift` (footers 331, 357), `Notebook/GestureGuide.swift` (`WhatsNew`), and in `Documentation/Engineering/`: `TEST_PLAN.md`, `Release-Notes.md`, `Development-Roadmap.md`

- [ ] **Step 1: Make the lint fail.** `check_navigation` also reports, in Sources, UITests and `TEST_PLAN.md`:

```python
stale = re.compile(r"\b(Notebook|View|Knowledge) panel\b|three panels|Notebook menu ›|Page setup"
                   r"|Page menu › (Page|Tools|View) ›|notebook tools\b"
                   r"|Notebook title › (Age|Replay|Contents|Notebook outline|Back to|Notebook panel)"
                   r"|Settings › Drawing › (Predictive|Responsive|Touch and hold|Iron gall|Ink settles|Dip pen|Writing sounds|Wide|Live masks)"
                   r"|Settings › Apple Pencil › (Pencil cursor|Squeeze shortcuts|Roll|Sweep|Hold the Pencil|Preview|Air|Shortcut strokes)")
```

  Run `scripts/ci/polish-lint.sh navigation`. Expected: it lists the lines to fix, and exits 1.
- [ ] **Step 2: Fix every line it lists.** The new paths:

| Topic | New path |
|---|---|
| Page card, sticky notes and clips, links, reference window, recognize, companion pad, page only, replay, age the page | Page menu › *name* |
| Contents, outline, Back to previous passage, page layout, guides | Pages › *name* |
| Layers | Tools › Layers |
| Transform and Smudge | Lasso › Layer; Smudge on the tools while drawing |
| Size and opacity | Tools › the size button, then All tool controls |
| Reference and tracing, precision tools | Page settings › Cover, tracing and geometry |
| Back up everything, and the Storage footer | Notebook title › Back up all notebooks |
| Moved settings | Settings › Drawing › Advanced › *name*, or Settings › Apple Pencil › Advanced › *name* |

  Two Help entries the lint can't judge are rewritten by hand. "Notebook menu" lists the title menu's rows. "More" says: "Add to this page or look into it: sticky notes, photos, links, replay, Age the page. Tools that don't fit on the bar are listed at the end."
- [ ] **Step 3: What's new.** `WhatsNew.edition = "one-home"`, and first in `pages`: symbol `signpost.right.and.left`, title "Where things moved", text: "Each thing now has one place. Pages turns pages and sets layout, zoom, paper and guides. The … menu adds to this page and looks into it. The notebook's title has search, export, version history, backup and Settings. Layers, Lasso and Smudge are with the tools. Can't find something? Press ⌘K, or choose Command palette in the … menu, and type its old name."
- [ ] **Step 4: Docs.** `Release-Notes.md` gets a new What to Test section above 1.1. `TEST_PLAN.md` gets rows, all Pending, for: finding the ten things the spec suggests, Calm mode and the narrowest Split View (⋯ › Tools), notes beside a book, tools hidden from the Companion pad, and Advanced settings keeping their values. `Development-Roadmap.md` says the change is built in source.
- [ ] **Step 5:** Run all four checks. Expected: `polish-lint.sh` exits 0. Commit: `Point help, tour and tests to where things are now`.

## After the last task

- Read the whole branch against the spec's item table: every one of the 72 rows is where the table says.
- Push. Tell the owner plainly that the Xcode build, the simulator tests and the iPad were not checked, then offer the pull request to `main`.
