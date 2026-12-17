# Polish pass and feature walkthrough · Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the accessibility, motion, Dynamic Type and copy gaps found in the 17 December 2026 audit. Add the requested in-app feature walkthrough, and guard the fixes with a lint step in CI.

**Architecture:**
- A shell lint in `Scripts/polish-lint.sh` runs in the Linux domain-harness job and fails on regressions.
- The walkthrough content lives in `Sources/Core/Domain/FeatureTour.swift` as plain data, so the Verification harness can test it. A SwiftUI view in `Features/Notebook` presents it.
- No new dependencies.

**Tech Stack:**
- Swift 5 mode, SwiftUI, iOS 17.
- The Verification harness (`swiftc` on ubuntu-24.04).
- XCUITest, which runs only with `[simulator]`.
- bash and grep for the lint.

**Spec:** the audit below (section *Audit findings*), plus the owner's request "Please add to the app a walkthrough for the features".

## Global Constraints

- **No new packages.** iOS 17 minimum. Swift 5 language mode.
- **UI copy uses US English:** color, organize, recognize, favorite. That matches 85 of 117 colour/color uses and the control names (`Ink color`, `Favorites`).
- **Data stays as it is.** Never rename file names, storage keys or seeded data: `Organising.json`, `grimoire.*` keys, and the `Correspondences.swift` table names. Spelling changes apply to `Sources/Features` and `Sources/DesignSystem` only.
- **Icon-only controls need a name.** Every one has an `accessibilityLabel` or `grimoireTip(_:)`; `grimoireTip` already sets the label and hint, in `HoverTooltip.swift:29-30`.
- **Every `Slider` needs a label.** It must be inside `LabeledContent`, have a `label:` closure, or carry `.accessibilityLabel`.
- **Respect Reduce Motion.** Anything that slides, springs or rotates uses no animation, or a cross-fade, when `accessibilityReduceMotion` is on.
- **Exact matches stay exact.** UI tests match on visible strings. When a label changes, update every test that matches it in the same commit.

## Audit findings (input to this plan)

**Accessibility (WCAG 2.1 AA, source review)**

| # | Finding | Criterion | Severity |
|---|---|---|---|
| A1 | 19 sliders have no accessible name; VoiceOver reads only "adjustable, 40 %". The Lasso Scale and Rotation, Writing, Controls, Layout, Brush Studio `control(_:)`, PixelArtwork, VectorMask and Settings each have one or more. | 4.1.2, 1.3.1 | Major |
| A2 | The notes panel slide, the What's New page change, the Library folder toggle and the toast slide-in all animate whatever the Reduce Motion setting. The cover opening, spread turn, tool island and graph already check it. | 2.3.3 (AAA), Apple HIG | Minor |
| A3 | The focus timer digits (40 pt and 34 pt), the island label (13 pt), the companion pad (13 pt) and the swatch badge (11 pt) use fixed sizes and do not scale with Dynamic Type. | 1.4.4 | Major |
| A4 | Tooltips, icon-only buttons and the 44 pt targets on the reader bar are fine. 148 labels and 54 hidden decorations look deliberate. | — | Pass |

**Copy (UX copy review)**

| # | Finding |
|---|---|
| C1 | Mixed spelling in UI strings: 32 "colour" against 85 "color"; "organised", "Organising", "Recognised" against 21 "recognize". |
| C2 | Vague toasts: "Exported" doesn't say where; "Cannot read asset library. Existing data preserved." reads like a log line. |

**Tech debt (score = (impact + risk) × (6 − effort))**

| # | Item | I | R | E | Score | In this plan |
|---|---|---|---|---|---|---|
| T1 | No automated guard for A1 and C1, so they come back | 3 | 3 | 1 | 30 | Task 1 |
| T2 | The `build.yml` header says uploads happen "on the development branch"; they now happen on main, opt-in | 1 | 2 | 1 | 15 | Task 1 |
| T3 | `BookReader.swift` is 1,896 lines; the marks and typography sheets are separate concerns | 3 | 2 | 2 | 20 | Task 5 |
| T4 | `DomainWorkspace` has 222 `@State` properties and 137 `@AppStorage` keys | 4 | 3 | 5 | 7 | No (needs its own ADR) |
| T5 | 128 source lines are longer than 300 characters, 16 of them in `DynamicSurface.swift` | 2 | 2 | 3 | 12 | No (reformat when a file is next touched) |

## Review Focus

1. **Renamed labels break UI tests.** "Ink colour panel" and "Staying organised" in `FeaturePassTests.swift:189-191, 374, 389` must match the new copy. Task 3 updates them.
2. **Data names must not change.** The spelling pass must leave `Organising.json` and the "Colours" correspondence table alone. Task 3's lint scope excludes `Core/Domain`, and its test checks those literals still exist.
3. **The tour must survive an app update.** Someone halfway through it who updates the app must not land past the end when the chapters change. Task 4's `clamped` test covers this.
4. **The walkthrough sits beside the welcome card.** On a fresh install both appear. "Take the tour" must dismiss the card, or it stays covering the page. Task 4's UI test covers this.
5. **What's New appears once per edition.** After the edition bump it shows once, and does not show again after relaunch. Task 4 tests this through `WhatsNew.storageKey`.

---

### Task 1: Polish lint in CI, labelled sliders, header comment

**Files:**
- Create: `Grimoire.swiftpm/Scripts/polish-lint.sh`
- Modify: `.github/workflows/build.yml` (header comment, lines 3–4; new step after "Build and run the Verification harness")
- Modify, adding slider labels:
  - `Features/Notebook/DomainWorkspace+Controls.swift:22,24,33,41,42,78`
  - `DomainWorkspace+Writing.swift:55,391,414,432,434,441`
  - `DomainWorkspace+Layout.swift:734,743`
  - `DomainWorkspace+Settings.swift:149`
  - `BrushStudio/Workspace.swift:641`
  - `Canvas/VectorMaskControls.swift:20`
  - `Canvas/PixelArtwork.swift:65,66`
- Test: `UITests/FeaturePassTests.swift`, new `test2207_LassoSlidersHaveNames`

**Interfaces:**
- Produces: `Scripts/polish-lint.sh [check…]`. Checks are `sliders` and `spelling`; no arguments runs all of them. It exits 1 and prints `file:line` for each violation. Task 3 adds the `spelling` check to it.

- [ ] **Step 1: Write the lint.** The `sliders` check is the audit's heuristic. For every `Slider(value` in `Sources/`, look at that line and the next 5. Pass if any of them contains `accessibilityLabel`, `label:`, `minimumValueLabel` or `) { Text`. A slider inside `LabeledContent` passes if `LabeledContent` appears in the 3 lines above. Print each failure as `path:line: slider without a label`.
- [ ] **Step 2: Run it and see it fail.** Run `bash Grimoire.swiftpm/Scripts/polish-lint.sh sliders`. Expected: exit 1, with the 19 lines in this task's file list. None from `BookReader.swift`; its five sliders are inside `LabeledContent`.
- [ ] **Step 3: Write the UI test.** `test2207_LassoSlidersHaveNames` launches, taps `lasso`, opens its controls the way `test2203` does, and asserts:
  ```swift
  XCTAssertTrue(app.sliders["Scale"].waitForExistence(timeout: 5))
  XCTAssertTrue(app.sliders["Rotation"].exists)
  ```
- [ ] **Step 4: Label each slider.** Use `.accessibilityLabel(Text(…))` with the words of the `Text` that sits above it, without the value: `"Scale"`, `"Rotation"`. Brush Studio's `control(_ name:…)` uses `name`.
- [ ] **Step 5: Run the lint again.** Run `bash Grimoire.swiftpm/Scripts/polish-lint.sh sliders`. Expected: exit 0, no output.
- [ ] **Step 6: Wire it into CI and fix the header.**
  - In `build.yml` add a step "Polish lint" running `bash Scripts/polish-lint.sh` in the domain job.
  - Replace header lines 3–4 with: `# Compile checks and tests on every push. TestFlight uploads run only on main, when a manual run ticks "Upload to TestFlight" or a pushed commit says [testflight].`
- [ ] **Step 7: Commit.** Message: `Name every slider for VoiceOver and lint for unnamed sliders`. Push. Expected CI result: Domain harness, including Polish lint, succeeds, and the iPad build succeeds.

### Task 2: Reduce Motion and Dynamic Type

**Files:**
- Modify (motion):
  - `Features/Notebook/DomainWorkspace+Reading.swift:34`
  - `GestureGuide.swift:188`
  - `ReleaseGallery.swift:260`
  - `DesignSystem/GrimoireToast.swift:26,30,43`
- Modify (type):
  - `DomainWorkspace+Organiser.swift:196,243,247`
  - `DomainWorkspace+ToolIsland.swift:148`
  - `DomainWorkspace+CompanionPad.swift:85`
  - `DomainWorkspace+Colors.swift:197`
- Test: `UITests/ScreenTourTests.swift`, new `test1702_TourLargeText`

**Interfaces:**
- Produces: `extension Animation { static func calm(_ a: Animation, reduceMotion: Bool) -> Animation? }` in `DesignSystem/ReleaseAppearance.swift`. It returns `nil` when `reduceMotion` is true and `a` otherwise. Every motion site uses it.

- [ ] **Step 1: Write the UI test.** Give the private `tour(_:appearance:orientation:)` helper an `extra: [String] = []` parameter appended to its launch arguments. `test1702_TourLargeText` calls `tour("large-text", appearance: "Light", orientation: .portrait, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])`. It saves screenshots like `test1701`, and asserts that `library`, `pen` and `pages` are hittable.
- [ ] **Step 2: Run it.** Commit with `[simulator]` in the message, or run locally on the iPad simulator. Expected before the fix: it passes or fails depending on the layout; keep the screenshots as the "before" record.
- [ ] **Step 3: Gate each motion site.** Read `@Environment(\.accessibilityReduceMotion)` in each view and wrap its animation with `.calm(_, reduceMotion:)`. The toast keeps its opacity change but loses the slide.
- [ ] **Step 4: Make the fixed sizes scale.**
  - Timer digits: `@ScaledMetric(relativeTo: .largeTitle) var digits = 40` and `34`. Cap with `.dynamicTypeSize(...DynamicTypeSize.accessibility2)` so the ring keeps its shape.
  - The 13 pt and 11 pt labels: `@ScaledMetric(relativeTo: .caption)`.
  - Toolbar icon glyphs (`ReleaseAppearance.iconSize`) stay fixed, as the HIG allows for symbols in fixed-size bars.
- [ ] **Step 5: Run the UI test again.** Expected: PASS. The "after" screenshots show the timer and labels larger, with no clipping.
- [ ] **Step 6: Commit.** Message: `Respect Reduce Motion and scale fixed text sizes [simulator]`. Push; CI runs the simulator suite.

### Task 3: Copy pass (US spelling, clearer messages)

**Files:**
- Modify: `Scripts/polish-lint.sh` (add the `spelling` check).
- Modify: every `Sources/Features/**` and `Sources/DesignSystem/**` file the lint lists, including `HelpGuide.swift`, `GestureGuide.swift`, `PencilPractice.swift:258` and `BookReader.swift` (colour names).
- Modify: `UITests/FeaturePassTests.swift:189-191,374,389`, plus any other test that matches a renamed string.
- Modify: the two messages in C2.

**Interfaces:**
- Consumes: `polish-lint.sh` from Task 1.

- [ ] **Step 1: Add the `spelling` check.**
  - Search string literals under `Sources/Features` and `Sources/DesignSystem` with the case-insensitive pattern `colour|organis|recognis|favourite|centre|grey`.
  - Skip literals that start with `grimoire.` or end in `.json`.
- [ ] **Step 2: Run it and see it fail.** Run `bash Grimoire.swiftpm/Scripts/polish-lint.sh spelling`. Expected: exit 1, with about 40 lines listed.
- [ ] **Step 3: Rewrite the strings in US English.**
  - Section titles become `Organizing and calm` and `Staying organized`.
  - In the same commit, update the UI tests that match them.
  - `Organising.json` and `Correspondences.swift` stay unchanged.
- [ ] **Step 4: Rewrite the two vague messages.**
  - The export toast becomes `Exported to <destination>`, using the destination name the share or export flow already has.
  - The asset message becomes `Couldn't open the asset library. Your files are safe; try again after restarting Grimoire.`
- [ ] **Step 5: Run the lint and the data check.**
  - Run `bash Grimoire.swiftpm/Scripts/polish-lint.sh`. Expected: exit 0.
  - Run `grep -c '"Organising.json"' Grimoire.swiftpm/Sources/Core/Domain/Organising.swift`. Expected: 1.
- [ ] **Step 6: Commit.** Message: `Use US spelling across UI copy and say where exports went [simulator]`. Push.

### Task 4: Feature walkthrough

**Files:**
- Create: `Sources/Core/Domain/FeatureTour.swift`
- Create: `Sources/Features/Notebook/FeatureTourView.swift`
- Modify:
  - `DomainWorkspace+Support.swift`: `WelcomeCard` gains "Take the tour".
  - `DomainWorkspace+Layout.swift:533,555`: the call site and a `.sheet`.
  - `DomainWorkspace+Settings.swift:331`: a "Take the tour" row above "What's new".
  - `DomainWorkspace+Colors.swift`: a palette command.
  - `DomainWorkspace.swift`: `@State var showingTour = false`.
  - `GestureGuide.swift:92`: new edition and pages.
  - `HelpGuide.swift`, Books topic: new items.
- Test: `Verification/FeatureTourTests.swift` and a call in `Verification/main.swift`.
- Test: `UITests/FeaturePassTests.swift`, new `test2208_TourFromWelcomeAndSettings`.

**Interfaces:**
- Produces, in `FeatureTour.swift`:
  ```swift
  enum FeatureTour {
      struct Step: Identifiable, Equatable { let id: String; let symbol: String; let title: String; let text: String; let place: String }
      struct Chapter: Identifiable, Equatable { let id: String; let title: String; let steps: [Step] }
      static let chapters: [Chapter]
      static let progressKey = "grimoire.tour.progress"   // stores "chapterID/stepID"
      struct Position: Equatable { var chapter: Int; var step: Int }
      static func position(from stored: String?) -> Position          // unknown or missing -> (0,0)
      static func stored(_ p: Position) -> String
      static func next(_ p: Position) -> Position?                     // nil after the last step
      static func previous(_ p: Position) -> Position?                 // nil at (0,0)
      static func clamped(_ p: Position) -> Position
  }
  ```
- **Chapters, in order (ids):**
  1. `start`: Library, top bar, Pencil vs finger.
  2. `write`: pens, Parallel pen, color, eraser, lasso.
  3. `pages`: Pages pill, Page settings, templates, endless page.
  4. `read`: importing a book, notes beside the book, highlights with notes, export to Markdown/Obsidian/CSV/JSON, "Text changed since marked".
  5. `organize`: search, palette, favorites, focus timer.
  6. `pad`: companion pad and squeeze.
  7. `safe`: backups and everything staying on the iPad.
- Each step's `place` uses the same "A › B" wording as `HelpGuide.Item.place`.

- [ ] **Step 1: Write the failing domain test.** `featureTourTest()` asserts:
  - Chapter ids are `["start","write","pages","read","organize","pad","safe"]`, every chapter has at least 2 steps, and all step ids are unique.
  - `position(from: stored(Position(chapter: 3, step: 1))) == Position(chapter: 3, step: 1)`.
  - `position(from: "gone/missing") == Position(chapter: 0, step: 0)`, and `position(from: nil)` gives the same.
  - `next` from a chapter's last step goes to `(chapter + 1, 0)`; `next` from the final step is `nil`; `previous((0,0))` is `nil`.
  - `clamped(Position(chapter: 99, step: 99))` is the last step.
  - The `read` chapter's text contains "Markdown", "Obsidian" and "Text changed since marked".
  - Every title in `WhatsNew.pages` is unique.

  `WhatsNew` lives in Features, so the last check goes in the UI test instead.
- [ ] **Step 2: Run it and see it fail.** Run `cd Grimoire.swiftpm && swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o /tmp/gv && /tmp/gv`. Expected: a compile error, "cannot find 'FeatureTour' in scope".
- [ ] **Step 3: Write `FeatureTour.swift`.**
  - Fill in the chapters above, taking facts from `HelpGuide.topics`.
  - Add the five functions; `stored` and `position` match on ids, never on indexes.
- [ ] **Step 4: Run the harness again.** Expected: `PASS: feature tour: chapters, resume, bounds, reading features`.
- [ ] **Step 5: Write `FeatureTourView`.**
  - A sheet with its title in a large navigation bar: chapter title, then a paged step card (symbol, title, text, "Where: place").
  - Back and Next buttons, at least 44 pt.
  - A chapter `Menu` labelled "Chapters" with `accessibilityLabel("Chapters")`.
  - Done. Store progress in `@AppStorage(FeatureTour.progressKey)`; finishing the last step clears it.
  - Respects Reduce Motion via `Animation.calm` from Task 2.
- [ ] **Step 6: Add the entry points.**
  - The `WelcomeCard` init gains `onTour: () -> Void`. The "Take the tour" button calls `dismiss()` and then `onTour()`.
  - Add a Settings › Help row.
  - Add `PaletteCommand("help.tour", "Take the tour", section: "Help", symbol: "signpost.right", keywords: ["walkthrough","guide","tutorial"]) { showingTour = true }`.
  - Bump `WhatsNew.edition` to `"E10-E17"`. Add pages for highlight notes, exports, unanchored highlights, duplicate detection, true black, and This book/All books.
  - Add the new reading features to the HelpGuide Books items, for example "Note on a highlight" and "Export highlights".
- [ ] **Step 7: Write the UI test.** `test2208_TourFromWelcomeAndSettings`:
  - Launch with `["-grimoire.welcome.seen", "NO"]`.
  - Tap "Take the tour" and assert the welcome card's "Got it" is gone.
  - Tap Next 3 times, then Done; relaunch; open Settings › Take the tour.
  - Assert the 4th step's title is on screen (resume).
  - Open the palette, type "tour", and assert the "Take the tour" row exists.
- [ ] **Step 8: Run the tests.** Run the harness command from Step 2; expected: every PASS line, with no failures. Then commit with `[simulator]`; expected: the simulator job is green.
- [ ] **Step 9: Update the docs and commit.**
  - Add a "Feature walkthrough" line to `Release-Notes.md` under *Next build*.
  - Commit message: `Add a feature walkthrough with resume, from welcome, Settings and the palette [simulator]`.

### Task 5: Split the reader file (no behavior change)

**Files:**
- Create: `Sources/Features/Books/BookReaderMarks.swift`, holding the marks sheet: `markRow`, the unanchored section, `exportMenu`, `export()`, `importMarks`, `removeOrphans` and `noteEditor`, as an `extension BookReader`.
- Create: `Sources/Features/Books/BookTypographySheet.swift`, holding `BookTypographySheet` and `BookTypographyScope`.
- Modify: `Sources/Features/Books/BookReader.swift`, removing what moved.

**Interfaces:**
- Consumes and produces the same names. Properties the extension needs lose `private`, becoming internal; nothing else changes.

- [ ] **Step 1: Move the code.** Use cut and paste only, with no edits beyond access level.
- [ ] **Step 2: Check the size.** Run `wc -l Grimoire.swiftpm/Sources/Features/Books/BookReader.swift`. Expected: fewer than 1,300 lines.
- [ ] **Step 3: Commit and run the tests.** Message: `Move the reader's marks and typography sheets into their own files [simulator]`. Expected: the iPad build is green and `BookAcceptanceTests` (11 tests) pass unchanged.

## Not in this plan

- T4 (workspace state) needs an ADR first.
- T5 (long lines) is done opportunistically.
- iPad-only checks stay on the GRI-304 list: VoiceOver order, contrast in light, dark and true black, and Pencil hover.
