# Canvas, Pens and Reader Look (KAN-131) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restyle the writing screen's chrome, pens, brushes, colors, pages and layers, and the book reader with KAN-128 tokens, without changing how anything behaves or how the page and ink look.

**Architecture:** First the guard and the shared pieces: the `tokens` lint learns a `// content color` marker and accepts `Color.clear`; shared views move to a linted `DesignSystem/GrimoireControls.swift`; a `Font.grimoireSymbol` helper keeps icon sizes. Then the reader's theme colors move unchanged into the domain and get a contrast test. Then four screen groups, each added to the lint first (RED) and converted until it passes (GREEN).

**Tech Stack:** SwiftUI (iOS 17, iPad), Swift 5 mode; Python lint in `scripts/ci/polish-lint.sh`; domain harness via `swiftc` on Linux.

**Spec:** `docs/superpowers/specs/2026-12-21-grimoire-canvas-reader-look-design.md`

## Global Constraints

- Visual only. No change to ink rendering, pen behavior, gestures, layout logic, frames, row heights, conditions, saved data or storage keys. Reader theme raw values stay `paper, white, sepia, night, dusk, system, vellum, black, graphite, midnight`.
- Content colors keep their values and get `// content color` at the end of the line: ink and swatch fills, paper and patterns, brush and pen previews, layer thumbnails and the transparency grid, the color loupe, the reader page and highlight or mark tints.
- KAN-1 house rules (VoiceOver names, Reduce Motion and Calm, Dynamic Type, US spelling). No new packages.
- Builds and CI are not checked (repo skill `grimoire-workflow`). Per-task checks: `scripts/ci/polish-lint.sh`, the parse check (`swiftc -frontend -parse` over `Grimoire.swiftpm/Sources`, `Grimoire.swiftpm/Verification`, `UITests`), the domain harness, `git diff --check`.
- Harness (from `Grimoire.swiftpm`, in `swift-py:6.0`): `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o /tmp/gv && stdbuf -oL /tmp/gv`

**Conversion table** (every group task applies it to its files):

| Old | New |
|---|---|
| `.font(.largeTitle)` | `.manuscriptText(.display)` |
| `.font(.title)` / `.title2` / `.title3` | `.manuscriptText(.title)` / `.title2` / `.title2` |
| `.font(.headline)` `.body` `.callout` `.subheadline` `.footnote` `.caption` | the manuscript style of the same name |
| `.font(.caption2)` | `.manuscriptText(.caption)` (14 pt floor; keep the line's `lineLimit` and `minimumScaleFactor`) |
| `.font(.X.weight(.w))` | `.manuscriptText(.X).fontWeight(.w)` |
| `.font(.X.monospacedDigit())` | `.manuscriptText(.X).monospacedDigit()` |
| `.font(.system(size: n, weight: w))` on an `Image` | `.font(.grimoireSymbol(size: n, weight: w))` (same n) |
| `.font(.system(size:…))` or `design: .serif` on text | the nearest manuscript style |
| `.foregroundStyle(.primary)` / `.secondary` / `.tertiary` | `ReleaseAppearance.ink` / `inkMuted` / `inkMuted` |
| `Color.primary` / `Color.secondary` | `ReleaseAppearance.ink` / `inkMuted` |
| `Color.accentColor`, `.tint` literals | `ReleaseAppearance.accent` |
| `Color.white` on a filled control | `ReleaseAppearance.onPrimary` |
| `Color.black.opacity(x)` hairlines and outlines | `ReleaseAppearance.border` (outline of a control: `controlBorder`) |
| `Color.black.opacity(x)` shadows and scrims | `ReleaseAppearance.ink.opacity(x)` |
| `Color(.systemBackground)` and system grays as surfaces | `panel` (panels, sheets), `tile` (wells, inputs), `chrome` (bars) |
| `.padding(n)` | nearest `Spacing` (4 small, 8 control, 12 panel, 16 inset, 24 section, 40 margin; ties go down) |
| `cornerRadius: n` | `Radius.small` for n < 3, `Radius.card` (or `.control` on a control) for 3–9, `Radius.sheet` for 10 or more |
| `withAnimation(.easeInOut…)` / `.animation(.spring…)` in a touched file | `.calm(ReleaseAppearance.Motion.*, reduceMotion:)` with the view's `accessibilityReduceMotion` |

## Review Focus

1. Small labels under tool and pen icons in fixed frames (caption2 → caption, Garamond): they shrink to fit and never clip or wrap differently (Task 3 keeps `lineLimit`/`minimumScaleFactor`; the step reads every converted `caption2` line).
2. A content color turned into a token by mistake (an ink swatch, paper or brush preview showing the accent): every `Color(` left from a hex, swatch or preview carries the marker (each group's diff-read step).
3. A behavior edit hiding in a style pass (a frame, condition, gesture or binding changed): each group's diff-read step allows only style lines.
4. Reader sheets on dark themes (Midnight, Black, Graphite): text, toggles and pickers readable because the sheet sets `foregroundStyle` and `tint` from the theme (Task 6 step and the contrast test in Task 2).
5. Selection shown only by color on a converted control: selected states keep a ring, check, underline or weight (Task 1 swatch ring; Task 6 reader selection).

---

### Task 1: Lint marker, symbol helper and shared controls

**Files:**
- Modify: `scripts/ci/polish-lint.sh` (`check_tokens`)
- Modify: `Grimoire.swiftpm/Sources/DesignSystem/ReleaseAppearance.swift` (remove the moved views; add the `Font` helper)
- Create: `Grimoire.swiftpm/Sources/DesignSystem/GrimoireControls.swift`

**Interfaces — Produces:**
- Lint: a line containing `// content color` skips the "literal color" rule only; `Color.clear` is not a literal color.
- `extension Font { static func grimoireSymbol(size: CGFloat, weight: Font.Weight = .regular) -> Font }` in `ReleaseAppearance.swift` (returns `.system(size:weight:)`).
- In `GrimoireControls.swift` (linted): `ReleaseToolLabel` (moved; title `.manuscriptText(.subheadline).fontWeight(.semibold)`, unselected `ReleaseAppearance.ink`, symbol `.grimoireSymbol(size: ReleaseAppearance.iconSize)`), `ReleasePanelTitle` (moved; title `.manuscriptText(.title2)` in ink, symbol in `gilt`, header trait kept), `GrimoireSecondaryButtonStyle` + `View.grimoireSecondaryButton()` (`controlBorder` 1 pt outline, `accent` label, `.manuscriptText(.headline)`, min height `touchTarget`, `Radius.control`, 0.45 opacity disabled), `GrimoireSwatchRing(selected: Bool)` overlay view (`border` hairline circle; when selected an `accent` 2 pt ring and a `checkmark` symbol with `.accessibilityHidden(true)`), and `View.grimoirePanelSurface()` (`panel` fill, `border` hairline, `Radius.card`).

- [ ] **Step 1: Lint first.** Add `DesignSystem/GrimoireControls.swift` to `token_files`, add the marker and `Color.clear` handling, then move `ReleaseToolLabel` and `ReleasePanelTitle` into the new file unchanged. Run `scripts/ci/polish-lint.sh tokens` → expected exit 1 listing the moved views' `Color.primary`, `.system(size:`, `.subheadline` and `design: .serif` lines.
- [ ] **Step 2: Restyle** the moved views and add the three new pieces per the Interfaces block.
- [ ] **Step 3: Checks** → lint exit 0; parse ok; harness exit 0; `git diff --check` clean.
- [ ] **Step 4: Commit** `KAN-131: shared controls in tokens, content-color marker and symbol sizes`

---

### Task 2: Reader theme palette in the domain, with contrast test

**Files:**
- Create: `Grimoire.swiftpm/Sources/Core/Domain/ReaderThemePalette.swift`
- Modify: `Grimoire.swiftpm/Sources/Features/Books/BookLayout.swift` (`BookTheme.colors` reads the palette; add `ReaderChrome`)
- Test: `Grimoire.swiftpm/Verification/ReaderThemeTests.swift`; register `try readerThemeContrastTest()` after `try homeSummaryTest()` in `Verification/main.swift`

**Interfaces — Produces:**
- `enum ReaderThemePalette { static func hex(_ theme: BookTypography.Theme, dark: Bool) -> (background: UInt32, text: UInt32, secondary: UInt32) }` — today's values unchanged from `BookTheme.colors`; `.system` returns `.paper`'s when `dark == false` and `.night`'s when true; every other theme ignores `dark`.
- `struct ReaderChrome { let background: Color; let text: Color; let secondary: Color; init(_ theme: BookTypography.Theme) }` in `BookLayout.swift` (unlinted; `Color(uiColor:)` of `BookTheme.colors`).

- [ ] **Step 1: Write `readerThemeContrastTest()`**: for every `BookTypography.Theme.allCases` × `dark` in `[false, true]`, `ManuscriptPalette.contrast(text, background) >= 4.5` and `contrast(secondary, background) >= 4.5`; `hex(.paper, dark: false) == (0xFAF2E6, 0x2A2228, 0x6B5E68)`, `hex(.midnight, dark: false) == (0x090A0C, 0xC9C5BD, 0xA49F98)`, `hex(.vellum, dark: true).secondary == 0x7A6249`, `hex(.system, dark: true) == hex(.night, dark: false)`; `allCases.map(\.rawValue) == ["paper","white","sepia","night","dusk","system","vellum","black","graphite","midnight"]`. Print `PASS: reader themes keep their names and colors, and every theme's text and secondary text read at 4.5:1 or more`.
- [ ] **Step 2: Run harness** → compile failure `cannot find 'ReaderThemePalette' in scope`.
- [ ] **Step 3: Implement** the palette (values copied from `BookLayout.swift`), make `BookTheme.colors` build its `UIColor`s from it (the `.system` case keeps its light/dark dynamic color), add `ReaderChrome`.
- [ ] **Step 4: Harness** → all PASS (262), exit 0; parse ok.
- [ ] **Step 5: Commit** `KAN-131: reader theme colors in the domain, with a contrast test`

---

### Tasks 3–6: the four screen groups

Each group task has the same steps; only the files differ.

- [ ] **Step 1: Lint first.** Append the group's files to `token_files`. Run `scripts/ci/polish-lint.sh tokens` → expected exit 1 listing lines in exactly those files (record the count in the ledger).
- [ ] **Step 2: Convert** each listed line with the conversion table; mark content colors; use `ReleaseToolLabel`, `ReleasePanelTitle`, `grimoireSecondaryButton()`, `GrimoireSwatchRing` and `grimoirePanelSurface()` where a file draws its own version of one. Touch nothing but style.
- [ ] **Step 3: Read the diff** (`git diff -U0 -- <files>`): every changed line is a style modifier, a marker or a shared-piece swap; any other change is reverted. Every `caption2` conversion kept its `lineLimit`/`minimumScaleFactor`; every remaining `Color(` has the marker.
- [ ] **Step 4: Checks** → lint exit 0; parse ok; harness exit 0; `git diff --check` clean.
- [ ] **Step 5: Commit** `KAN-131: <group> in the new look`

### Task 3: Toolbar and tool island

Files (under `Grimoire.swiftpm/Sources/Features/Notebook/`): `DomainWorkspace+Toolbar.swift`, `DomainWorkspace+ToolIsland.swift`, `WritingQuickControls.swift`, `DomainWorkspace+Controls.swift`, `DomainWorkspace+Pencil.swift`, `DomainWorkspace+HoverPreview.swift`.

### Task 4: Pens, brushes and colors

Files: `Features/Notebook/WritingPresetViews.swift`, `DomainWorkspace+Colors.swift`, `DomainWorkspace+Writing.swift`, `DomainWorkspace+Brushes.swift`, `DomainWorkspace+Curves.swift`; `Features/BrushStudio/BrushLibrary.swift`, `Workspace.swift`, `StudioControls.swift`, `BrushSwatch.swift`. Color pickers use `GrimoireSwatchRing`; swatch fills are content. `swatchColor(hex:)` in `+Colors` is content.

### Task 5: Pages, layers and the page menu

Files (under `Features/Notebook/`): `DomainWorkspace+PagesLayers.swift`, `DomainWorkspace+NotesPage.swift`, `DomainWorkspace+Canvas.swift`, `DomainWorkspace+Sigils.swift`, `DomainWorkspace+TemplateEditing.swift`, `DomainWorkspace+Sorting.swift`, `DomainWorkspace+Support.swift`, `DomainWorkspace+PageCard.swift`. Page and layer thumbnails, paper and the transparency grid are content.

### Task 6: Reader

Files: `Features/Books/BookReader.swift`, `BookReaderMarks.swift`, `BookReaderSheets.swift`, `BookTypographySheet.swift`, `BookReaderSearch.swift`; `Features/Notebook/DomainWorkspace+Reading.swift`, `DomainWorkspace+BooksIndex.swift`.

Extra rules for this group (on top of the table):
- `Color(uiColor: themeColors.x)` becomes `chrome.x` with `private var chrome: ReaderChrome { ReaderChrome(typography.theme) }` (or the theme passed in for sheets).
- Every reader sheet (marks, search, contents, notes, typography) sets `.presentationBackground(chrome.background)`, `.foregroundStyle(chrome.text)`, `.tint(chrome.text)`, and replaces `.ultraThinMaterial`, `.secondary`, `.white`, `Color.primary` with `chrome.background` / `chrome.secondary` / `chrome.text`. A sheet without the theme today gets it passed as a `BookTypography.Theme` parameter from where it is presented.
- Selection in reader controls: `chrome.text` ring or underline plus `.fontWeight(.semibold)`; unselected `chrome.secondary`. No app `accent` or `selection` in reader files.
- Highlight and mark tints (`BookTheme.highlight`, mark colors) are content.
- The book's own text keeps the reader's typography settings.

## After the last task

Final whole-branch review; then Jira: comment on KAN-131 (what changed; owner runs: KAN-99 pixel stroke tests, book acceptance tests, a KAN-95-style writing recording; a look at the reader sheets on Midnight and Sepia) and move it to In Review. Report that native compilation and the simulator suite were not checked.
