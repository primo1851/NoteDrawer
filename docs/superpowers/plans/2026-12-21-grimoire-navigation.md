# Grimoire Navigation (KAN-129) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace More and its submenus with a Home/Library shell that has a space switcher, one-level notebook menus, palette access to everything, and real key commands.

**Architecture:** A tested inventory (`NavigationMap`, pure Swift in Core/Domain) lists every destination with its place, tap count, symbol and palette command id. The shell is a full-window layer inside `DomainWorkspace`, replacing the Library overlay: `@State var library: Bool` becomes `shellPlace: ShellPlace?` behind a computed `library` so the ~86 existing uses keep their meaning. Sidebar rows, the page menu and the notebook title menu are drawn from the map and run the matching `PaletteCommand`, so menu, palette and map cannot drift. Key commands move to a scene `Commands` fed by a focused scene value.

**Tech Stack:** SwiftUI (iOS 17, iPad), Swift 5 language mode; domain harness via `swiftc` on Linux; XCUITest (parse-checked only here).

**Spec:** `docs/superpowers/specs/2026-12-21-grimoire-navigation-design.md`

## Global Constraints

- iPad only, iOS 17, portrait, landscape and Split View.
- KAN-1 house rules: every control has an accessible name; Reduce Motion and Calm respected (use `.calm(...)`/`ReleaseAppearance.Motion`); Dynamic Type; US spelling.
- Never rename storage keys or seeded data. New keys allowed: `grimoire.shell.space` (String, "" = All), `grimoire.shell.startsAtHome` (Bool, default true).
- No new packages.
- New shell screens use KAN-128 tokens only (`ReleaseAppearance`, `.manuscriptText`, `Spacing`, `Radius`); they are added to `token_files` in `scripts/ci/polish-lint.sh`.
- Existing UI tests are updated in the same commit as the change they follow.
- Deep links (`grimoire://`), widgets and "Open in new window" keep opening straight into their notebook.
- Builds and CI are not checked (repo skill `grimoire-workflow`). Checks per task: domain harness, `swiftc -frontend -parse` over Sources, Verification and UITests, `polish-lint.sh`, `git diff --check`.

Harness command (from `Grimoire.swiftpm`, in the `swift-py:6.0` container):
`swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o /tmp/gv && stdbuf -oL /tmp/gv`

## Review Focus

1. A deep link, widget or new window launched while the app would open on Home: it must land in its notebook, not Home (Task 3 covers `requestedNotebook`; routes already set `library = false`).
2. ⌘C/⌘X/⌘V/⌘Z while typing in a sheet's text field: the text field must get the edit, not the canvas (Task 5, `EditCommandRouter`).
3. A space with no notebooks labeled (Reading today): Home shows an empty state with New notebook, not a blank pane (Task 3 test via `ShellHome.recent`).
4. Narrow Split View (compact width): the sidebar collapses behind "Show sidebar" and every place is still reachable (Task 3 UI test).
5. Items that only apply sometimes (Writing brush settings, Use round eraser, Open in new window, Back to previous passage) must disappear when they don't apply, not show and do nothing (Task 2: palette omits them; Task 4 menus hide missing commands).

---

### Task 1: The navigation map and key command table (domain)

**Files:**
- Create: `Grimoire.swiftpm/Sources/Core/Domain/NavigationMap.swift`
- Create: `Grimoire.swiftpm/Verification/NavigationMapTests.swift`
- Modify: `Grimoire.swiftpm/Verification/main.swift` (register after `try manuscriptTypeTest()`)

**Interfaces:**
- Produces:
  - `enum ShellPlace: String, CaseIterable { case home = "Home", library = "Library" }` and `static func atLaunch(startsAtHome: Bool) -> ShellPlace?` (`.home` or nil).
  - `enum PageMenuSection: String, CaseIterable { case page = "Page", tools = "Tools", view = "View" }`
  - `enum NavigationPlacement: Equatable { case shellPlace, spacePlace(LibrarySpace), shellFooter, libraryHeader, settings, notebookMenu, pageMenu(PageMenuSection), pagesMenu }` with `var root: NavigationRoot` (`.home` for shell*/library/settings, `.notebook` otherwise) and `var taps: Int` (1 for shellPlace, spacePlace, shellFooter; 2 for the rest).
  - `enum NavigationRoot { case home, notebook }`
  - `struct NavigationDestination: Equatable { let name: String; let symbol: String; let placement: NavigationPlacement; let paletteID: String }`
  - `enum NavigationMap` with `static let destinations: [NavigationDestination]`, `static func sidebar(for space: LibrarySpace?) -> [NavigationDestination]` (shell places, then space places: the chosen space's, or all spaces' in `LibrarySpace.allCases` order for nil), `static var footer: [NavigationDestination]`, `static func pageMenu(_ section: PageMenuSection) -> [NavigationDestination]`, `static var notebookMenu: [NavigationDestination]`, `static func path(_ name: String) -> String?` (e.g. "Page menu › Tools › Layers", "Sidebar › Work › Now", "Notebook title › Export notebook"), `static let paletteExempt: Set<String> = ["app.palette"]`.
  - `enum ShellHome { static func recent(recent: [String], available: [UUID], spaces: [UUID: LibrarySpace], in space: LibrarySpace?) -> (continuing: UUID?, others: [UUID]) }` — `LibrarySpace.continuing(..., limit: 7)`, first is Continue, up to six others.
  - `struct KeyCommand: Equatable { let id: String; let title: String; let key: String; let modifiers: Set<KeyModifier>; let menu: KeyCommandMenu }`, `enum KeyModifier { case command, shift, control, option }`, `enum KeyCommandMenu: String { case edit = "Edit", go = "Go", notebook = "Notebook", view = "View" }`, `enum KeyCommandMap { static let commands: [KeyCommand] }`. `key` is a one-character string or `"escape"`.

The destinations, in order (name · symbol · placement · palette id):

| Placement | Entries |
|---|---|
| shellPlace | Home · house · shell.home; Library · books.vertical · notebook.library; Calendar · moon.stars · notebook.calendar; Search · magnifyingglass · notebook.search |
| spacePlace(.grimoire) | Correspondences · tablecells · notebook.correspondences |
| spacePlace(.work) | Actions · checklist · notebook.actions; Weekly review · calendar.badge.checkmark · notebook.review; Now · checklist.checked · work.now; Capture · square.and.pencil · work.capture; Focus timer · timer · work.focus-timer |
| shellFooter | Return to notebook · book · shell.notebook; Settings · gearshape · app.settings |
| libraryHeader | New notebook · plus · notebook.new; Import · square.and.arrow.down · library.import; Themes · number · library.themes; Back up all notebooks · externaldrive.badge.plus · library.backup |
| settings | Help · questionmark.circle · app.help; Take the tour · signpost.right · help.tour |
| notebookMenu | Notebook outline · list.bullet.indent · panel.outline; Contents · list.bullet.indent · page.contents; Go to notebook or page · arrow.right.circle · notebook.goto; Today's page · calendar · page.today; Search notebooks · magnifyingglass · notebook.search; Export notebook · square.and.arrow.up · notebook.export; Replay page · play.circle · notebook.replay; Open in new window · rectangle.split.2x1 · notebook.new-window; Notebook panel · wrench.adjustable · panel.notebook-actions; View panel · sidebar.left · panel.view; Knowledge panel · (WorkspaceActionsSection.knowledge.symbol) · panel.knowledge; Back to previous passage · arrow.uturn.left · page.back-passage |
| pageMenu(.page) | Page card · sidebar.right · view.page-card; Page setup · doc.badge.gearshape · page.settings; Calligraphy guides · ruler · page.guides; Add sticky note · note.text.badge.plus · note.add; Clip a photo · paperclip · page.clip; Paste · doc.on.clipboard · edit.paste; Links and backlinks · link · panel.links; Reference window · photo.on.rectangle · page.reference |
| pageMenu(.tools) | Tool controls · slider.horizontal.3 · tool.controls; Layers · square.on.square · panel.layers; Transform · arrow.up.left.and.arrow.down.right · tool.transform; Smudge · hand.draw · tool.smudge; Writing brush settings · paintbrush.pointed · tool.writing-brush; Use round eraser · circle · tool.round-eraser; Recognize handwriting · text.viewfinder · notebook.recognize |
| pageMenu(.view) | Companion pad · circle.grid.2x2 · view.companion-pad; Page only · viewfinder · page.only; Command palette · command · app.palette |
| pagesMenu | Page thumbnails · square.grid.2x2 · panel.pages; Writing zoom · magnifyingglass · page.zoom |

Key commands (id · title · key · modifiers · menu) — the existing 18 keys unchanged plus ⌘K:
edit.undo Undo z ⌘ edit; edit.redo Redo z ⇧⌘ edit; edit.copy Copy c ⌘ edit; edit.cut Cut x ⌘ edit; edit.paste Paste v ⌘ edit; edit.duplicate Duplicate selection d ⌘ edit; page.previous Previous page [ ⌘ go; page.next Next page ] ⌘ go; page.add Add page n ⇧⌘ notebook; page.today Today's page t ⇧⌘ go; notebook.goto Go to notebook or page o ⌘ go; notebook.search Search notebooks f ⌘ go; app.palette Command palette p ⌘ view; app.palette-k Command palette k ⌘ view; notebook.export Export notebook e ⌘ notebook; notebook.library Library l ⇧⌘ go; app.settings Settings , ⌘ view; page.only Page only f ⌃⌘ view; page.show-toolbar Show toolbar escape (none) view.

- [ ] **Step 1: Write the failing test** `navigationMapTest()` in `Verification/NavigationMapTests.swift`:

```swift
func navigationMapTest() throws {
    let all = NavigationMap.destinations
    precondition(all.allSatisfy { $0.placement.taps <= 2 }, "two taps")
    precondition(Set(all.map { "\($0.placement)|\($0.name)" }).count == all.count, "unique per place")
    precondition(Set(all.map { "\($0.placement)|\($0.paletteID)" }).count == all.count)
    precondition(all.allSatisfy { !$0.paletteID.isEmpty && !$0.symbol.isEmpty })
    // Every former More item has a home.
    let former = ["Page card", "Page setup", "Calligraphy guides", "Add sticky note", "Clip a photo", "Paste",
                  "Links and backlinks", "Contents", "Reference window", "Tool controls", "Layers", "Transform",
                  "Smudge", "Writing brush settings", "Use round eraser", "Recognize handwriting", "Calendar",
                  "Correspondences", "Actions", "Weekly review", "Now", "Capture", "Focus timer", "Companion pad",
                  "Go to notebook or page", "Today's page", "Search notebooks", "Export notebook", "Replay page",
                  "Open in new window", "Back to previous passage", "Notebook panel", "View panel",
                  "Knowledge panel", "Command palette", "Page only"]
    for name in former { precondition(all.contains { $0.name == name }, name) }
    precondition(NavigationMap.sidebar(for: .grimoire).map(\.name) == ["Home", "Library", "Calendar", "Search", "Correspondences"])
    precondition(NavigationMap.sidebar(for: .reading).map(\.name) == ["Home", "Library", "Calendar", "Search"])
    precondition(NavigationMap.sidebar(for: nil).count == 4 + 1 + 5)
    precondition(NavigationMap.pageMenu(.tools).first?.name == "Tool controls")
    precondition(NavigationMap.path("Layers") == "Page menu › Tools › Layers")
    precondition(NavigationMap.path("Now") == "Sidebar › Work › Now")
    precondition(NavigationMap.path("Export notebook") == "Notebook title › Export notebook")
    precondition(ShellPlace.atLaunch(startsAtHome: true) == .home && ShellPlace.atLaunch(startsAtHome: false) == nil)
    // Home: Continue first, then up to six; an empty space gives nothing.
    let ids = (0..<9).map { _ in UUID() }
    let home = ShellHome.recent(recent: ids.map(\.uuidString), available: ids, spaces: [:], in: nil)
    precondition(home.continuing == ids[0] && home.others == Array(ids[1...6]))
    let empty = ShellHome.recent(recent: ids.map(\.uuidString), available: ids, spaces: [:], in: .reading)
    precondition(empty.continuing == nil && empty.others.isEmpty)
    // Key commands: the 18 existing keys kept, ⌘K added, no combination used twice.
    let keys = KeyCommandMap.commands
    precondition(keys.count == 19)
    precondition(Set(keys.map { "\($0.key)|\($0.modifiers.map { "\($0)" }.sorted())" }).count == keys.count)
    precondition(keys.filter { $0.title == "Command palette" }.map(\.key).sorted() == ["k", "p"])
    print("PASS: navigation map: two taps, every former More item placed, spaces, Home and key commands")
}
```

Register `try navigationMapTest()` after `try manuscriptTypeTest()` in `main.swift`.

- [ ] **Step 2: Run the harness to see it fail**
Run: harness command. Expected: compile error, `cannot find 'NavigationMap' in scope`.

- [ ] **Step 3: Write `NavigationMap.swift`** with the types and tables above (Foundation only; `LibrarySpace` comes from `InterfaceLibrary.swift`). `path` prefixes: shellPlace → "Sidebar › name"; spacePlace(s) → "Sidebar › s.rawValue › name"; shellFooter → "Sidebar › name"; libraryHeader → "Library › name"; settings → "Settings › name"; notebookMenu → "Notebook title › name"; pageMenu(s) → "Page menu › s.rawValue › name"; pagesMenu → "Pages › name". For names that appear in two places (Search notebooks), `path` returns the first.

- [ ] **Step 4: Run the harness**
Expected: every earlier PASS line plus `PASS: navigation map: ...`; exit 0 (259 PASS).

- [ ] **Step 5: Commit**
`git add Grimoire.swiftpm/Sources/Core/Domain/NavigationMap.swift Grimoire.swiftpm/Verification/NavigationMapTests.swift Grimoire.swiftpm/Verification/main.swift && git commit -m "KAN-129: navigation map and key command table"`

---

### Task 2: A palette command for every destination, and the navigation lint

**Files:**
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/DomainWorkspace+Colors.swift` (`paletteCommands`)
- Modify: `Grimoire.swiftpm/Sources/Features/Notebook/DomainWorkspace.swift` (two `@State` flags and two `.photosPicker(isPresented:)` modifiers on `body`)
- Modify: `Grimoire.swiftpm/Sources/Core/Domain/FeatureTour.swift`, `Features/Notebook/HelpGuide.swift`, `Features/Notebook/GestureGuide.swift` (help copy)
- Modify: `scripts/ci/polish-lint.sh` (new `navigation` check, on by default)

**Interfaces:**
- Consumes: `NavigationMap.destinations`, `NavigationMap.paletteExempt`, `NavigationMap.path` (Task 1).
- Produces: palette ids `shell.home`, `shell.notebook`, `work.now`, `work.capture`, `work.focus-timer`, `view.companion-pad`, `page.clip`, `tool.writing-brush`, `tool.round-eraser`, `notebook.new-window`, `panel.notebook-actions`, `panel.view`, `panel.knowledge`, `page.back-passage`, `library.import`; `@State var choosingClipPhoto = false`, `@State var choosingReferencePhoto = false`; `func runPaletteCommand(_ id: String)` (runs `paletteCommands.first { $0.id == id }` if enabled) in `DomainWorkspace+Colors.swift`. `shell.home` and `shell.notebook` call `openShell(.home)` / `closeShell()`, defined in Task 3: until then they set `library = true` / `library = false`.

- [ ] **Step 1: Write the failing lint check.** Add `check_navigation` to `polish-lint.sh` and to the default `checks`. Python: read `Sources/Core/Domain/NavigationMap.swift`, collect palette ids from `paletteID: "…"`; collect `PaletteCommand("…"` ids from every Swift file under `Sources` (also expand `"paper." + …` loosely by ignoring ids that start with `paper.`); print `NavigationMap.swift: palette id '<id>' has no PaletteCommand` for each missing id not in `{"app.palette"}`. Also print `<file>:<line>: old More path` for any Swift line under `Sources` matching `More › (Page|Tools|Grimoire|Work|Notebook)\b` or `"More › Page card"`.

- [ ] **Step 2: Run it to see it fail**
Run: `bash scripts/ci/polish-lint.sh navigation`
Expected: exit 1, listing the 15 new ids above and every old `More ›` help path.

- [ ] **Step 3: Add the palette commands** to `paletteCommands`, each running what its More item ran today (copy the action from `moreTools`/`moreToolItems`/`moreNotebookItems`); `tool.writing-brush`, `tool.round-eraser`, `notebook.new-window` and `page.back-passage` are appended only under the same conditions their More items used. `page.clip` sets `choosingClipPhoto = true`; `page.reference` becomes always enabled: with a reference image it toggles `floatingReference`, without one it sets `choosingReferencePhoto = true`. Bind `.photosPicker(isPresented: $choosingClipPhoto, selection: $clipPhoto, matching: .images)` and the same for `referenceWindowPhoto` on `body`. Add `runPaletteCommand(_:)`.

- [ ] **Step 4: Rewrite the help copy** that names old paths, using `NavigationMap.path` wording: e.g. "More › Tools › Layers" → "Page menu › Tools › Layers", "More › Grimoire › Moon calendar" → "Sidebar › Calendar", "More › Work › Focus timer" → "Sidebar › Work › Focus timer", "More › Correspondences" → "Sidebar › Grimoire › Correspondences", "More › Notebook › Replay page" → "Notebook title › Replay page", "More › Page card" → "Page menu › Page › Page card". Fix the comment at `DomainWorkspace+Toolbar.swift:825` to say "the notebook title menu".

- [ ] **Step 5: Run the checks**
Run: `bash scripts/ci/polish-lint.sh` → exit 0. Harness → exit 0 (FeatureTour is domain code). Parse check → exit 0.

- [ ] **Step 6: Commit** `KAN-129: palette commands for every destination; navigation lint`

---

### Task 3: The shell — Home, Library, sidebar, space switcher, Back

**Files:**
- Create: `Grimoire.swiftpm/Sources/Features/Shell/GrimoireShell.swift` (sidebar + content + compact behavior)
- Create: `Grimoire.swiftpm/Sources/Features/Shell/ShellHomeView.swift`
- Modify: `Features/Notebook/DomainWorkspace.swift` (state, overlay, onAppear)
- Modify: `Features/Notebook/DomainWorkspace+Navigation.swift` (`openLibrary`), `DomainWorkspace+Organiser.swift` (`leaveForLibrary`), `DomainWorkspace+Toolbar.swift` (Back button), `DomainWorkspace+Controls.swift` (`releaseGallery` embedded)
- Modify: `Features/Notebook/ReleaseGallery.swift` (embedded mode)
- Modify: `scripts/ci/polish-lint.sh` (`token_files` += the two shell files)
- Modify: `UITests/WorkspaceTestSupport.swift`, `UITests/LaunchTests.swift`, and every UI test that uses `library` (FeaturePass 436/497/556, ScreenTour 101/148, WorkspaceAcceptance 84/277/316/363/585/648, BookAcceptance 149/156, ScreenTour 123 "Return to notebook")

**Interfaces:**
- Consumes: `ShellPlace`, `ShellHome.recent`, `NavigationMap.sidebar(for:)`, `NavigationMap.footer` (Task 1); `runPaletteCommand(_:)` (Task 2).
- Produces:
  - In `DomainWorkspace`: `@State var shellPlace: ShellPlace? = ShellPlace.atLaunch(startsAtHome: UserDefaults.standard.object(forKey: "grimoire.shell.startsAtHome") as? Bool ?? true)`; `@State var returnPlace: ShellPlace = .home`; `@AppStorage("grimoire.shell.space") var shellSpaceName = ""`; `var library: Bool { get { shellPlace != nil } nonmutating set { shellPlace = newValue ? (shellPlace ?? .library) : nil } }` replacing `@State var library=false`; `func openShell(_ place: ShellPlace)` (what `openLibrary` did, then `shellPlace = place`; `openLibrary()` becomes `openShell(.library)`); `func closeShell()` (`shellPlace = nil`).
  - `struct GrimoireShell: View` with `model: WorkspaceModel`, `place: Binding<ShellPlace?>`, `space: Binding<String>`, `notebookTitle: String`, `run: (String) -> Void`, `library: AnyView` (the embedded gallery); it builds Home itself.
  - `struct ShellHomeView: View` with `model`, `space: LibrarySpace?`, `onOpen: (UUID) -> Void`, `onNew: () -> Void`.
  - `ReleaseGallery`: `var embeddedSpace: LibrarySpace?? = nil` (nil = not embedded; `.some(x)` = embedded in the shell, showing space x or All). When embedded: no Spaces section in its sidebar, no close button, and `filter` follows the shell's space (`"Space: X"` or `"All notebooks"`) on appear and on change.

Rulings already taken in this plan (the spec leaves the SwiftUI shape to the builder):
- Home and Library are drawn in the shell's content area. Calendar, Search and the space places open their existing sheets over the shell (one tap, same screens as today); they are notebook-scoped screens and moving them is not this story.
- The shell footer gets "Return to notebook" above Settings (spec's Home Continue also works). It keeps the test name ScreenTour uses.
- The toolbar's Library button becomes **Back** (accessibility label "Back", value the place name: "Home" or "Library"); it calls `leaveForLibrary()`, which keeps the where-I-stopped question and then opens `returnPlace`. Opening a notebook from Home sets `returnPlace = .home`, from Library `.library`.

- [ ] **Step 1: Update the UI tests first** (they cannot run here; they fail to parse until Step 5 only if names are wrong):
  - `WorkspaceTestSupport.launch`: add `-grimoire.shell.startsAtHome NO` unless the caller passed `-grimoire.shell.startsAtHome`; wait for `"Back"` instead of `"Library"` when starting in the notebook, for `"Home"` otherwise.
  - Replace `var library` with `var back: XCUIElement { onScreenButton("Back") }` and add `func openLibraryScreen()` (tap Back; if the sidebar's `Library` is on screen, tap it; wait for the `Search notebooks` field). Replace `library.tap()` with `openLibraryScreen()` and presence checks (`library.exists`) with `back.exists`; the toolbar list at line 104 uses `("Back", back)`.
  - New `LaunchTests.testOpensOnHomeWithSpaces()`: launch with `-grimoire.shell.startsAtHome YES`; assert `Home`, `Library`, `Calendar`, `Search`, `Settings`, `Return to notebook` buttons are on screen; pick `Grimoire` in the `Space` picker and assert `Correspondences` appears and `Actions` does not; pick `Work` and assert `Now`; tap `Return to notebook` and assert `Back` appears; tap `Back` and assert `Home` appears. In a narrow window (`XCUIDevice` portrait with `-grimoire.test.compactShell YES` forcing compact width) assert `Show sidebar` exists and reveals `Library`.
- [ ] **Step 2: Parse-check the UI tests** — `swiftc -frontend -parse UITests/*.swift` → exit 0.
- [ ] **Step 3: Build the shell.** `GrimoireShell`: `HStack` of a 240pt sidebar (`ReleaseAppearance.sidebar` background) and content. Sidebar top: app name (`.manuscriptText(.title2)`) and a `Picker("Space", selection:)` menu with All + `LibrarySpace.allCases` (symbols from `LibrarySpace.symbol`). Then rows from `NavigationMap.sidebar(for:)`, a rubric heading (`.manuscriptText(.rubric)`) before each space's group, selection shown with `ManuscriptSelectionMark` for the current place; footer rows from `NavigationMap.footer`. A row for Home/Library sets `place`; every other row calls `run(paletteID)`. Content: `ShellHomeView` for `.home`, the embedded `releaseGallery` for `.library`. Width under 680pt (or `-grimoire.test.compactShell YES`): sidebar hidden behind a `Show sidebar` toolbar button that slides it over (`.calm` animation, none with Reduce Motion or Calm). Each row is ≥44pt, has its name as accessibility label, `.isSelected` trait when current.
- [ ] **Step 4: Build Home.** `ShellHomeView` loads summaries the way `ReleaseGallery.reload()` does (open documents first, then `package.summary()` off the main thread), takes `ShellHome.recent(recent: UserDefaults "grimoire.gallery.recentIDs", available: model.books, spaces: LibrarySpace.decode(grimoire.gallery.spaces), in: space)`, and shows a `ManuscriptDropCapHeading("Continue")` card for `continuing`, a "Recent" grid of the others with `ReleaseGallery.coverStyle` covers, and a `grimoirePrimaryButton` "New notebook". Empty space: one line "No notebooks in <space> yet." and the New notebook button.
- [ ] **Step 5: Wire it into the workspace.** Replace `.overlay { if library { releaseGallery } }` with `.overlay { if shellPlace != nil { GrimoireShell(...) } }`, `run: runPaletteCommand`. In `onAppear`, `if requestedNotebook != nil { shellPlace = nil }`. `openNotebookFromGallery` records `returnPlace`. Make the Back button and `leaveForLibrary()` use `openShell(returnPlace)`. Point `shell.home`/`shell.notebook` palette commands at `openShell(.home)`/`closeShell()`. Add the shell files to `token_files`.
- [ ] **Step 6: Run the checks** — lint (tokens + navigation) exit 0, parse exit 0, harness exit 0, `git diff --check` clean.
- [ ] **Step 7: Commit** `KAN-129: Home and Library shell with spaces; Back from the notebook`

---

### Task 4: One-level notebook menus

**Files:**
- Modify: `Features/Notebook/DomainWorkspace+Toolbar.swift` (`moreTools` → page menu; `notebookSwitcher` → notebook title menu; delete `morePageItems`, `moreToolItems`, `moreNotebookItems`)
- Modify: `UITests/WorkspaceTestSupport.swift` (`moreGroups`, `moreItem`), `UITests/OrganisingTests.swift`, `UITests/FeaturePassTests.swift` (lines ~306–335), `UITests/WorkspaceAcceptanceTests.swift` (~350, 377, 406, 542, 591), `UITests/PenVerificationTests.swift` (23), `UITests/ScreenTourTests.swift` (77–84)

**Interfaces:**
- Consumes: `NavigationMap.pageMenu(_:)`, `NavigationMap.notebookMenu`, `PageMenuSection` (Task 1); `paletteCommands`, `runPaletteCommand` (Task 2).
- Produces: `func mapItems(_ items: [NavigationDestination]) -> some View` — for each destination whose palette command exists, a `Button(dest.name, systemImage: dest.symbol)` that runs it, disabled when the command is disabled; `app.palette` opens the palette directly. The page menu keeps its accessibility name **More** (it is the ⋯ button; one name for tests and VoiceOver users who know it). The title menu's accessibility label becomes "Notebook menu" with the title as value.

- [ ] **Step 1: Update the UI test helpers.** `moreGroups` becomes `notebookMenuItems: Set<String>` = the `NavigationMap.notebookMenu` names, and `sidebarItems` = Calendar, Correspondences, Actions, Weekly review, Now, Capture, Focus timer. `moreItem(label)`: a notebook-menu name → open "Notebook menu" by `tapCenter`, then `menuItem(label)`; a sidebar name → `back.tap()`, choose space All, tap the row; anything else → `openMore()` then `menuItem(label)` (no group tap). Add to `WorkspaceAcceptanceTests` a check that `openMore()` shows `Tool controls`, `Page setup` and `Page only` without tapping any group, and that no `Grimoire` or `Work` row is in it. Parse-check `UITests` → exit 0.
- [ ] **Step 2: Rewrite `moreTools`** as one `Menu` with `Section(PageMenuSection.rawValue) { mapItems(NavigationMap.pageMenu(section)) }` for each section, label and tip unchanged ("More").
- [ ] **Step 3: Rewrite `notebookSwitcher`**: open notebook tabs, New notebook and Close current tab as today, then `Divider()` and `mapItems(NavigationMap.notebookMenu)`. Accessibility label "Notebook menu", value the title.
- [ ] **Step 4: Run the checks** — parse exit 0, lint exit 0, harness exit 0. `grep -n "Menu {" Sources/Features/Notebook/DomainWorkspace+Toolbar.swift` shows no `Menu` nested inside `moreTools` or `notebookSwitcher`.
- [ ] **Step 5: Commit** `KAN-129: page menu and notebook title menu, one level, from the map`

---

### Task 5: Real key commands

**Files:**
- Create: `Grimoire.swiftpm/Sources/Features/Notebook/WorkspaceCommands.swift`
- Modify: `Application/GrimoireApp.swift` (`.commands { GrimoireCommands() }`)
- Modify: `Features/Notebook/DomainWorkspace+Layout.swift` (delete `workspaceKeyboardShortcuts` and its `.background`; add `.focusedSceneValue(\.workspaceCommands, ...)`)
- Modify: `UITests/WorkspaceAcceptanceTests.swift` (shortcut test), `UITests/WorkspaceTestSupport.swift` (drop the zero-size-button comments)

**Interfaces:**
- Consumes: `KeyCommandMap.commands`, `KeyCommand`, `KeyCommandMenu` (Task 1).
- Produces:
  - `struct WorkspaceCommandActions { let run: (String) -> Void; let isEnabled: (String) -> Bool }`, `FocusedValues.workspaceCommands`.
  - `struct GrimoireCommands: Commands` — one `CommandMenu` per `KeyCommandMenu` except `.edit`, items from `KeyCommandMap` (title, `KeyEquivalent` from `key` / `.escape`, `EventModifiers` from `modifiers`), disabled when the focused value is nil or `isEnabled(id)` is false. Edit items go in `CommandGroup(replacing: .undoRedo)` and `CommandGroup(replacing: .pasteboard)`.
  - `enum EditCommandRouter { static func perform(_ id: String, workspace: () -> Void) }` — if `UIResponder.current` (found with the `sendAction(_:to: nil, ...)` capture trick) conforms to `UITextInput`, send it the standard action (`copy(_:)`, `cut(_:)`, `paste(_:)`, `undoManager?.undo()`/`redo()`; duplicate does nothing); otherwise call `workspace()`.
  - In `DomainWorkspace`: `func runKeyCommand(_ id: String)` and `func keyCommandEnabled(_ id: String) -> Bool` carrying today's actions and `.disabled` conditions from `workspaceKeyboardShortcuts` verbatim (`app.palette-k` = `app.palette`; `page.show-toolbar` enabled only while `focus`).

- [ ] **Step 1: Write the UI test** `testShortcutsAreRealKeyCommands` in `WorkspaceAcceptanceTests`: no element with label `Command palette`, `Export` or `Today's page` has a zero-size frame; `app.typeKey("k", modifierFlags: .command)` opens the palette (`Type a command` field); Escape closes it; `typeKey("p", .command)` opens it too; with the palette's text field focused, `typeKey("v", .command)` leaves the page's layer count unchanged. Parse-check → exit 0.
- [ ] **Step 2: Write `WorkspaceCommands.swift`, `runKeyCommand`, `keyCommandEnabled`, the focused scene value, and `.commands` in `GrimoireApp`; delete `workspaceKeyboardShortcuts`.**
- [ ] **Step 3: Run the checks** — parse exit 0, lint exit 0, harness exit 0; `grep -rn "workspaceKeyboardShortcuts\|frame(width: 0, height: 0)" Grimoire.swiftpm/Sources` prints nothing for the shortcut container.
- [ ] **Step 4: Commit** `KAN-129: key commands in the menu bar; hidden shortcut buttons removed (KAN-92)`

---

## After the last task

- Jira: comment on KAN-129 with what changed, the inventory (link the spec), and what is unverified (native compile, simulator suite, the owner's timed 10-feature check); move KAN-129 to In Review.
- Report plainly that native compilation and the simulator suite were not checked.
