# Grimoire Home (KAN-130) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the plain KAN-129 Home into the approved Home: today's sky (phase, moon sign and ingress, day ruler, sabbat), Continue through Resume study, Recent and Pinned, fast at launch.

**Architecture:** The sky is pure domain code (`MoonPosition` from Meeus ch. 47, `SkyToday` for sign, ingress, ruler and the date heading), tested in the Linux harness. A `HomeSummary` domain type shapes Continue and Recent text from plain data; a Features loader (`HomeLoader`) fills it off the main thread, sharing the Library's book reads. `ShellHomeView` is rewritten on KAN-128 tokens with a wide two-row layout and a one-column fallback.

**Tech Stack:** SwiftUI (iOS 17, iPad), Swift 5 mode, `OSSignposter`; domain harness via `swiftc` on Linux.

**Spec:** `docs/superpowers/specs/2026-12-21-grimoire-home-design.md`

## Global Constraints

- KAN-1 house rules: every element has a VoiceOver name; Reduce Motion and Calm respected; Dynamic Type; US spelling.
- Never rename storage keys or seeded data: `grimoire.gallery.favorites` keeps its key; hemisphere stays `grimoire.calendar.hemisphere`.
- No new packages. `Features/Shell/*.swift` stay in the `tokens` lint.
- Builds and CI are not checked (repo skill `grimoire-workflow`). Per-task checks: harness, `swiftc -frontend -parse` over Sources, Verification and UITests, `polish-lint.sh`, `git diff --check`.

Harness command (from `Grimoire.swiftpm`, in `swift-py:6.0`): `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o /tmp/gv && stdbuf -oL /tmp/gv`

## Review Focus

1. A time just before or after a sign ingress, or across midnight and month ends: the ingress text says "today"/"tomorrow"/weekday correctly in the device's time zone (Task 1 test with a fixed `TimeZone`).
2. The featured notebook's book was deleted or never downloaded: Continue falls back to "Continue writing", never a Continue that fails (Task 2 test).
3. A library with hundreds of notebooks: nothing on Home's first frame reads from disk (Task 3: only `UserDefaults` and memory before the first frame).
4. Accessibility text sizes and narrow Split View: one column, no clipped sky lines, no covers (Task 3 UI test at AccessibilityXL).
5. Pinned ids for notebooks since deleted: skipped silently (Task 2 test).

---

### Task 1: Moon position and today's sky (domain)

**Files:**
- Create: `Grimoire.swiftpm/Sources/Core/Domain/MoonPosition.swift`, `Grimoire.swiftpm/Sources/Core/Domain/SkyToday.swift`
- Create: `Grimoire.swiftpm/Verification/SkyTodayTests.swift`; register `try skyTodayTest()` after `try navigationMapTest()` in `Verification/main.swift`

**Interfaces — Produces:**
- `enum MoonPosition { static func longitude(at date: Date) -> Double }` — apparent geocentric ecliptic longitude in degrees, 0..<360, Meeus ch. 47: L′, D, M, M′, F with their polynomial terms, E for the M terms, and the 20 largest Σl terms of table 47.A (coefficients 6288774, 1274027, 658314, 213618, −185116, −114332, 58793, 57066, 53322, 45758, −40923, −34720, −30383, 15327, −12528, 10980, 10675, 10034, 8548, −7888) plus A1/A2 corrections (3958 sin A1, 1962 sin(L′−F), 318 sin A2). TD ≈ UT (ignore ΔT; ~70 s).
- `enum SunPosition { static func longitude(at date: Date) -> Double }` — Meeus ch. 25 low-accuracy (L0, M, C), degrees.
- `enum ZodiacSign: Int, CaseIterable { case aries … pisces }` with `name` ("Aries"…) and `symbol` (SF Symbol fallback: "sparkle"; the view draws the Unicode glyph ♈︎…♓︎ via `glyph`), `static func at(longitude: Double) -> ZodiacSign`.
- `enum DayRuler: Int, CaseIterable { case sun, moon, mars, mercury, jupiter, venus, saturn }` with `name` ("Sun"…), `dayTitle` ("Day of the Sun"…), `glyph` (☉ ☽ ♂ ☿ ♃ ♀ ♄), `static func of(_ date: Date, calendar: Calendar) -> DayRuler` (weekday 1 = Sunday → .sun).
- `struct SkyToday: Equatable { let moon: MoonToday; let sign: ZodiacSign; let nextSign: ZodiacSign; let ingress: Date; let ruler: DayRuler; static func make(at: Date, hemisphere: Hemisphere, calendar: Calendar) -> SkyToday; func signLine(calendar:) -> String; func ingressLine(now:calendar:) -> String; func phaseLine(calendar:) -> String; func sabbatLine(calendar:) -> String?; var accessibilityText(...)` and `static func heading(_ date: Date, calendar: Calendar) -> String`.
  - `ingress`: step forward from `at` in 2-hour steps until the sign changes (≤ 3 days), then bisect to under one minute.
  - `ingressLine`: "enters Cancer today, 4:12 pm" / "tomorrow, 4:12 pm" / "on Wednesday, 4:12 pm" (en_US_POSIX formatter, `h:mm a` lowercased, the calendar's time zone).
  - `phaseLine`: "86% lit · full in 3 days" from `MoonToday.litText` and `nextPhaseText` (lowercased lead).
  - `sabbatLine`: "Yule today" / "Yule in 3 days" from `nextSabbat`/`nextSabbatDay`, nil when absent.
  - `heading`: "Monday, the 21st of December" (ordinal suffix st/nd/rd/th, 11–13 → th).

- [ ] **Step 1: Write `skyTodayTest()`** with these assertions (calendar: Gregorian, `TimeZone(identifier: "UTC")`):
  - Meeus 47.a: `MoonPosition.longitude(at: 1992-04-12 00:00 UTC)` within 0.5° of 133.162655, and `ZodiacSign.at(longitude: 133.16) == .leo`.
  - For each `LunarPhase.date(.full, cycle:)` for cycles 0...24: angular distance between moon and sun longitudes within 1.5° of 180; for `.new`, within 1.5° of 0.
  - `ZodiacSign.at(longitude: 0) == .aries`, `29.99 → .aries`, `30 → .taurus`, `359.9 → .pisces`, `-0.1 → .pisces`.
  - `DayRuler.of(2026-12-21, …) == .moon` (a Monday), `2026-12-26 → .saturn`; `.moon.dayTitle == "Day of the Moon"`.
  - `SkyToday.make(at: 2026-12-21 12:00 UTC, hemisphere: .northern, calendar:)`: `ingress > at`, `ingress < at + 3 days`, `ZodiacSign.at(longitude: MoonPosition.longitude(at: ingress + 120)) == nextSign`, `ZodiacSign.at(longitude: MoonPosition.longitude(at: ingress - 120)) == sign`, `nextSign.rawValue == (sign.rawValue + 1) % 12`.
  - `ingressLine` with `now` = the ingress day's 00:01 → starts with "enters \(nextSign.name) today, "; with `now` one day earlier → "tomorrow, ".
  - `SkyToday.heading(2026-12-21) == "Monday, the 21st of December"`; the 2nd → "the 2nd", 3rd → "the 3rd", 11th, 12th, 13th → "th", 22nd, 23rd.
  - Print `PASS: sky today: moon longitude (Meeus 47.a), syzygies, signs, ingress, day rulers and the date heading`.
- [ ] **Step 2: Run the harness** → expected compile failure `cannot find 'MoonPosition' in scope`.
- [ ] **Step 3: Implement both files** (Foundation only; `SkyToday` uses `MoonToday.make`).
- [ ] **Step 4: Run the harness** → all PASS (260), exit 0.
- [ ] **Step 5: Commit** `KAN-130: moon position, sign ingress, day ruler and date heading`

---

### Task 2: Home summaries (domain) and their loader

**Files:**
- Create: `Grimoire.swiftpm/Sources/Core/Domain/HomeSummary.swift`
- Create: `Grimoire.swiftpm/Sources/Features/Shell/HomeLoader.swift`
- Test: `Grimoire.swiftpm/Verification/HomeSummaryTests.swift` (register `try homeSummaryTest()` after `skyTodayTest`)

**Interfaces — Produces:**
- `struct HomeNotebook: Equatable { let id: UUID; var title: String; var pageNumber: Int?; var pageCount: Int; var bookID: UUID?; var bookTitle: String?; var chapter: String?; var bookAvailable: Bool; var progress: Double? }`
- `enum HomeContinue: Equatable { case study(notebook: UUID, title: String, detail: String?, with: String); case write(notebook: UUID, title: String, with: String) ; case none }` and `static func make(_ n: HomeNotebook?) -> HomeContinue`:
  - nil → `.none`.
  - `bookID != nil && bookAvailable` → `.study(title: bookTitle ?? title, detail: chapter, with: "with \(title)" + page suffix)`.
  - otherwise → `.write(title: title, with: page suffix or "")`. Page suffix: ", page N" when `pageNumber` is set.
- `enum HomeTile { static func subtitle(_ n: HomeNotebook) -> String }` — "Book · 41% read" when `bookID != nil` and `progress` set, "Book" with a book and no progress, else "Notebook".
- `enum HomePinned { static func ids(stored: String, recent: [String], available: [UUID], limit: Int = 8) -> [UUID] }` — the comma list `grimoire.gallery.favorites`, only ids in `available`, ordered by `recent` first then the rest by stored order, up to `limit`.
- `@MainActor enum HomeLoader { static func load(model: WorkspaceModel, ids: [UUID], featured: UUID?) async -> [UUID: HomeNotebook] }` — open documents from memory, closed ones via `package.summary()` off the main thread (as `ReleaseGallery.reload()`), and for books: `BookLibrary.state(id)` for progress, and for the featured notebook's book `books.load` + `StudyResumeSummary(book:state:)` for title and chapter (`bookAvailable` = loaded), others `bookAvailable` = `book.json` exists.

- [ ] **Step 1: Write `homeSummaryTest()`**: `.study` with chapter and ", page 34"; deleted book (`bookAvailable == false`) → `.write`; no page → `with == ""`; nil → `.none`; subtitles "Book · 41% read" (progress 0.41), "Book", "Notebook"; `HomePinned.ids` drops unknown ids, orders by recent, caps at 8; empty stored string → `[]`.
- [ ] **Step 2: Run harness** → compile failure on `HomeNotebook`.
- [ ] **Step 3: Implement `HomeSummary.swift`; then `HomeLoader.swift`** (not in the harness; parse-checked).
- [ ] **Step 4: Harness** → 261 PASS, exit 0; parse exit 0.
- [ ] **Step 5: Commit** `KAN-130: Home summaries for Continue, Recent and Pinned`

---

### Task 3: The Home page

**Files:**
- Modify: `Grimoire.swiftpm/Sources/Features/Shell/ShellHomeView.swift` (rewrite), `GrimoireShell.swift` (new callbacks), `Features/Notebook/DomainWorkspace+Controls.swift` (`shell` passes them)
- Create: `Grimoire.swiftpm/Sources/Features/Shell/SkyCard.swift` (sky card and moon drawing)
- Modify: `UITests/LaunchTests.swift` (`testOpensOnHomeWithSpaces` asserts the new parts)

**Interfaces:**
- Consumes: `SkyToday`, `DayRuler`, `ZodiacSign` (Task 1); `HomeNotebook`, `HomeContinue`, `HomeTile`, `HomePinned`, `HomeLoader` (Task 2); `ShellHome.recent` (KAN-129).
- Produces: `ShellHomeView(model:space:onOpen:onStudy:onNew:onSearch:onSeeAll:onTheme:)`; `GrimoireShell` gains `resumeStudy: (UUID) -> Void`, `openSearch: () -> Void`, `onTheme: (String?) -> Void`; the workspace passes `resumeStudy`, `{ runPaletteCommand("notebook.search") }`, and `{ name in themesFocus = name; showingThemes = true }`; See all sets `place = .library`.

- [ ] **Step 1: UI test first.** In `testOpensOnHomeWithSpaces`, after Home appears: `app.otherElements["Today's sky"]` or a static text starting "Today's sky" exists; a button labeled "Search notebooks, books, pages" exists; "See all" (when recent tiles exist) or the empty line exists; a "Pinned" header exists. Add `testHomeAtLargestText`: launch at `UICTContentSizeCategoryAccessibilityXL` with Home on, assert "Today's sky" and "Continue" (or the empty line) are hittable after scrolling and no element named "cover" exists. Parse-check → exit 0.
- [ ] **Step 2: `SkyCard`**: a `ManuscriptCard(framed: true)` with a rubric "Today's sky", a 96 pt moon (`Canvas`: `ReleaseAppearance.tile` disk, lit part in `ReleaseAppearance.gilt` from `illumination` and `waxing`, hidden from VoiceOver), and four lines (glyph in gilt, title in `.manuscriptText(.headline)` ink, detail in `.callout` inkMuted): phase name + `phaseLine`; "Moon in \(sign.name)" + `ingressLine`; `ruler.dayTitle`; `sabbatLine` when present. `.accessibilityElement(children: .combine)` with label "Today's sky" and the lines as value. Recomputed on appear and when the day changes (`.onReceive` of `UIApplication.significantTimeChangeNotification`).
- [ ] **Step 3: Rewrite `ShellHomeView`**: header (rubric "Grimoire · Home" muted, `ManuscriptDropCapHeading(SkyToday.heading(now))`, search button styled as a field), `ManuscriptDoubleRule`, then wide layout (`ViewThatFits` or width ≥ 900 and not accessibility size): `HStack { SkyCard; ContinueCard }`, `HStack { Recent; Pinned column (240 pt) }`; else one `VStack`. Continue card per `HomeContinue` (`.study` → `grimoirePrimaryButton` "Continue" calling `onStudy`, `.write` → "Continue writing" calling `onOpen`, `.none` → empty line + New notebook). Recent: rubric + "See all"; tiles with `ReleaseNotebookCover` (hidden at accessibility sizes) and `HomeTile.subtitle`. Pinned: pin-glyph rows from `HomePinned.ids` (≥ 44 pt), empty line, then `ThemeGraphCard(model:onTheme:)` when `space == nil`. Data: ids from `ShellHome.recent` and `HomePinned.ids` synchronously; `HomeLoader.load` in `.task(id:)`; until it returns, titles show from `model.title(id)` if cheap else "Notebook". Signposts: `OSSignposter(subsystem: Bundle.main.bundleIdentifier ?? "Grimoire", category: "Home")`, interval "Home" begun in `init`/`onAppear`, event "first frame" on appear, end after load.
- [ ] **Step 4: Wire the callbacks** through `GrimoireShell` and `DomainWorkspace+Controls.swift`.
- [ ] **Step 5: Checks** — tokens lint covers the Shell files → exit 0; parse exit 0; harness exit 0; `git diff --check` clean.
- [ ] **Step 6: Commit** `KAN-130: Home with today's sky, Continue, Recent and Pinned`

---

### Task 4: Favorites become Pinned

**Files:**
- Modify: `Features/Notebook/ReleaseGallery.swift` (filter name, sidebar row, filter count, menu item, the star badge → pin), `Features/Notebook/HelpGuide.swift` (Favorites item), `scripts/ci/polish-lint.sh` (navigation check also flags `"Add to Favorites"` and the `"Favorites"` filter in `ReleaseGallery.swift`)
- Modify: UI tests naming notebook Favorites, if any (`grep -rn "Favorites" UITests`; brush-library Favorites stay)

- [ ] **Step 1: Lint first**: extend `check_navigation` to print `<file>:<line>: notebook Favorites is now Pinned` for `"Add to Favorites"`, `"Remove from Favorites"` and `"Favorites"` in `Features/Notebook/ReleaseGallery.swift` and `HelpGuide.swift` only. Run → exit 1 listing them.
- [ ] **Step 2: Rename**: filter "Pinned" (symbol `pin`), menu "Pin" / "Unpin" (`pin` / `pin.slash`), badge `pin.fill`, help item "Pinned" with place "A notebook's menu in the Library › Pin" and "shows on Home under Pinned". Storage untouched.
- [ ] **Step 3: Checks** → lint exit 0, parse exit 0, harness exit 0.
- [ ] **Step 4: Commit** `KAN-130: notebook Favorites are Pinned, as on Home`

## After the last task

Final whole-branch review; then Jira: comment on KAN-130 (what changed; owner checks: Continue from a cold start, the 300 ms signpost on the iPad Air, VoiceOver pass) and move it to In Review. Report that native compilation and the simulator suite were not checked.
