# Connected Home Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Each part of Home leads to the thing it shows, and every list follows the chosen space.

**Architecture:** What Home shows is decided in `Core/Domain/HomeSummary.swift`, where Linux can test it. `HomeLoader` reads desk page names off the main thread with the rest. `ShellHomeView` and `SkyCard` draw it and call existing workspace actions.

**Tech Stack:** Swift 5 mode, SwiftUI, the Verification harness on Linux.

**Spec:** `docs/superpowers/specs/2026-12-30-connected-home-design.md`

## Global Constraints

- iOS 17, no new packages, US English copy, KAN-128 tokens only (Home and the sky card are in the `tokens` lint), 44-point targets.
- Pins stay in `grimoire.gallery.favorites`, written exactly as the Library writes them: ids sorted, joined by commas.
- Up to 8 pinned notebooks and 6 desk pages.
- The first frame reads nothing from disk.
- The simulator suite is not run (grimoire-workflow); the harness, syntax check, lint and `git diff --check` are, and the compile result of each push is read.

## Review Focus

1. A pinned page whose notebook or page was deleted: left out, and the next page takes its place (Task 1, Task 2).
2. Six notebook tabs already open, then Today's page: Home stays and the alert says why (Task 3, iPad check in Task 4).
3. Pins that exist only in another space: the card says nothing is pinned here, not that nothing is pinned (Task 1).
4. A "Last time" note that is only spaces: no empty line on the card (Task 1).
5. A page never named, at any place in the notebook: "Page 3", not "Page" (Task 2).

---

### Task 1: What Home shows

**Files:** Modify `Core/Domain/HomeSummary.swift`; `Features/Notebook/ReleaseGallery.swift` (`toggleFavorite` uses the shared rule). Test in `Verification/HomeSummaryTests.swift` (`homeSummaryTest`, new `homeDeskTest`, called from `main.swift`).

**Interfaces — produces:**
- `HomeContinue.lastTime(_ note: StopNote?) -> String?`
- `HomePinned.ids(stored:recent:available:spaces:in:limit:)`, with `spaces: [UUID: LibrarySpace] = [:]` and `in space: LibrarySpace? = nil`
- `HomePinned.contains(_ id: UUID, in stored: String) -> Bool`, `HomePinned.toggled(_ id: UUID, in stored: String) -> String`, `HomePinned.emptyText(space: String?) -> String`
- `struct HomeDeskPage: Equatable, Identifiable { let address: PageAddress; let notebook: String; let page: String; var title: String }`, title `"Herbal notes · Page 3"`
- `enum HomeDesk { static let limit = 6; static func addresses(_ desk: PersonalDesk, available: [UUID], spaces: [UUID: LibrarySpace], in: LibrarySpace?) -> [PageAddress]; static func pages(_ addresses: [PageAddress], limit: Int = limit, find: (PageAddress) -> HomeDeskPage?) -> [HomeDeskPage] }`

- [x] Tests: a space keeps only its own pins, All keeps every pin, and the limit counts after the filter; toggling adds, removes, sorts and drops nothing else; the empty text names the space; `lastTime` gives "Last time: dry the mugwort", trims, and is nil for spaces or no note; desk addresses are front first, without deleted notebooks or other spaces' pages; `pages` skips a missing page, fills up to the limit and then stops looking.
- [x] Run, see it fail to compile. Implement. Run, see it pass. Commit.

### Task 2: Names of desk pages

**Files:** Modify `Core/Domain/DomainPackage.swift`, `Core/Domain/MoonCalendar.swift` (one naming rule: `DatedPage.title(_ name: String, number: Int) -> String`), `Features/Shell/HomeLoader.swift`. Test in `HomeSummaryTests.swift`.

**Interfaces — produces:**
- `DomainPackage.deskPage(_ pageID: UUID) throws -> HomeDeskPage?`, nil when the page is gone; reads that page only.
- `struct HomeContents { var notebooks: [UUID: HomeNotebook]; var deskPages: [HomeDeskPage] }`, returned by `HomeLoader.load(model:ids:featured:desk:)`.

- [x] Tests: from a saved notebook read cold and from the cache, a named page gives its name, an unnamed third page gives "Page 3", an unknown page gives nil.
- [x] Run, see it fail. Implement. Run, see it pass. Commit.

### Task 3: Home's screen

**Files:** Modify `Features/Shell/ShellHomeView.swift`, `SkyCard.swift`, `GrimoireShell.swift`, `Features/Notebook/DomainWorkspace+Colors.swift` (`openTodayPage` returns whether the journal opened), `DomainWorkspace+Controls.swift` (`openTodayFromHome`, passed to the shell).

**Interfaces — consumes:** Tasks 1 and 2, `DeskStore.shared`, `Organiser.shared`.

- [x] `openTodayFromHome()`: opens the journal first; on failure shows the status alert and stays on Home; on success remembers Home for Back, closes the shell and any open book.
- [x] Sky card is a button: label "Today's sky", the sky as its value, hint "Opens the moon calendar".
- [x] Today's page button, the "Last time" line, desk pages with Open desk, the pin menu (with a VoiceOver action, as `DomainWorkspace+Writing.swift` does), and Themes in every space.
- [x] Syntax check, lint, harness. Commit.

### Task 4: Help, tour, UI tests and notes

**Files:** `HelpGuide.swift` (Home, Continue, Pinned, Today's page, Moon calendar, Where did you stop?), `FeatureTour.swift` (Pinned), `UITests/LaunchTests.swift` (the sky is a button), `UITests/OrganisingTests.swift` (new `testHomeLeadsToWhatItShows`), `TEST_PLAN.md`, `Release-Notes.md`.

- [x] UI test: pin a page to the desk and return to Home; the page is under Pinned and opens; the sky opens the calendar; Today's page opens the journal and Back returns to Home; pin from Recent or Continue and see it under Pinned.
- [x] Harness, syntax check, lint, `git diff --check`. Commit, push, read the compile result.
