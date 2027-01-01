# Lightbox Reference and Paste Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A full-screen reference that builds the chosen letters up stroke by stroke, a Paste button, and the characters pasted text needs most.

**Architecture:** A UIKit-free `LightboxReference` turns letters and a screen size into pages of cells, as `LightboxLayout` does for sheets; SwiftUI draws them with the existing `LetterInk`. Cleaning pasted text is in Core/Domain too. The harness checks everything that can be measured.

**Tech Stack:** Swift 5 mode, SwiftUI, the Verification harness on Linux.

**Spec:** `docs/superpowers/specs/2027-01-01-lightbox-reference-design.md`

## Global Constraints

- iOS 17, no new packages, US English copy, `ReleaseAppearance` tokens; new views go in `polish-lint.sh`'s `token_files`.
- Letters already drawn, the sheets for tracing and the paper mode don't change.
- The reference takes its letters and hand as values and doesn't name Textura.
- Before each commit: harness, syntax check, `polish-lint.sh`, `git diff --check`. After the push: the Build result (grimoire-workflow). The simulator suite is the owner's to start.

## Review Focus

1. Text copied from a PDF with joined letters (ﬁ ﬂ), soft hyphens or zero-width spaces: read as plain letters, nothing odd reported as missing. Task 1.
2. Paste with nothing but spaces or line breaks on the clipboard: the words already there stay. Task 1.
3. A wide capital with four strokes (K) in a narrow window: smaller, never off the screen. Task 3.
4. Words with no drawable letter, or an empty field: the button is off, and a page with nothing doesn't crash. Task 3.
5. Brightness changed in Control Center while the reference is open: kept on closing. Task 4; needs the iPad.

---

### Task 1: Pasted text

**Files:** Modify `Core/Domain/LightboxSheet.swift`; test in `Verification/LightboxTests.swift` (`lightboxPasteTest()`, called from `main.swift`).

**Interfaces — produces:**
- `LightboxSettings.pasteLimit = 4000`
- `static func LightboxSettings.plain(_ text: String) -> String`: drops format and control characters except white space; U+FB00–FB06 become their letters; U+2010, U+2011 and U+2212 become `-`. `LightboxLayout` sets `plain(words)`, so typed text and touch-and-hold paste get it too.
- `static func LightboxSettings.pasted(_ strings: [String]) -> (words: String, cut: Bool)?`: joined with line breaks, plain, trimmed, at most `pasteLimit` characters; nil when nothing is left.

- [x] Test: `"co\u{AD}op\u{200B} \u{FEFF}lua"` lays out as `cooplua` with nothing missing; `"ﬁm ﬂor"` as `fimflor`; `"a\u{2011}b"` as `a-b`; `pasted(["  \n "])` and `pasted([])` are nil; 4,000 characters aren't cut and 4,001 are, to 4,000; line breaks inside are kept.
- [x] Run the harness: fails to compile (`plain` unknown). Implement. Run it: passes. Commit.

### Task 2: New Textura characters

**Files:** Modify `Core/Domain/TexturaLetters.swift`; test in `LightboxTests.swift`.

**Interfaces — produces:** `small` ends with `ſßæœ`; `numerals` ends with `&/«»+=*·•`; `accented` gains `äèëìîïñòöùûÿ` and `ÄÈËÌÎÏÑÒÖÙÛŸ`. No other signature changes.

- [x] Test: add the characters to the list in `lightboxLetterTest()`, so each has strokes, stays inside the ruling and has readable numbers; ß, ſ rise above 6; æ, œ fill the x-height; ï, î and ì have no dot of the i (strokes: 1 plus the accent's); `%` is still nil.
- [x] Run it: fails (`& is not in a set`). Draw them. Run it: passes.
- [x] Render the new characters, alone and in words, and correct the shapes by eye.
- [x] Commit.

### Task 3: Reference pages

**Files:** Create `Core/Domain/LightboxReference.swift`; test in `LightboxTests.swift` (`lightboxReferenceTest()`).

**Interfaces — produces:**

```swift
struct LightboxReference: Equatable {
    struct Cell: Equatable {
        var letter: BroadLetter
        var left, top, width, height: Double        // on the page, in points
        var baseline: Double                        // from here on, inside the cell
        var figures: [LightboxSheet.Placed]         // the finished letter, then one figure a stroke
        var numbers: [LassoPoint]                   // where each step's number goes, in nib widths
        var divider: Double                         // between the finished letter and its steps
    }
    struct Page: Equatable { var nib: Double; var cells: [Cell] }
    static let smallestNib = 18.0, largestNib = 72.0
    init(_ letters: [BroadLetter])                  // measures the letters once
    func pages(width: Double, height: Double, captionHeight: Double = 0) -> [Page]  // at least one
}
extension LightboxSettings { var referenceLetters: [BroadLetter] }
```

Layout: for a pen width, cells stand in equal columns (1 to 4), and a letter wider than a column takes the columns it needs. Take the largest pen width from `largestNib` down to `smallestNib` at which one page holds every letter. Otherwise use `smallestNib`, with the columns that need the fewest pages. In a window too small for that, shrink until the widest cell and one row fit.

- [x] Test `referenceLetters`: words `"gothic hands"` give `gothicands`; `"Aa é e\u{301} “”"` gives `A a é "`; one letter gives itself; an alphabet its set in order; drills all nine; guides, blank words and `"€"` nothing.
- [x] Test pages at 1194 × 700, 834 × 1060, 375 × 600, 1 × 1, 0 × 0 and NaN for `g`, `adeghs`, `K`, `W`, every set and the drills: every letter appears once, in order; cells don't overlap or leave the page; each figure's ink and numbers stay inside its cell; figures don't overlap; `figures` is the whole letter and then steps 1...n. `adeghs` is one page at 1194 × 700. `g` is drawn larger than `adeghs`. Small letters take more than one page, at `smallestNib`.
- [x] Run it: fails to compile. Implement. Run it: passes. Commit.

### Task 4: The view, the buttons and the words about them

**Files:** Create `Features/Shell/LightboxReferenceView.swift`; modify `LightboxView.swift`, `LightboxPaper.swift` (`LightboxLamp`), `LightboxDrawing.swift`, `scripts/ci/polish-lint.sh`, `FeatureTour.swift`, `HelpGuide.swift`, `DomainWorkspace+Colors.swift` (search words), `UITests/OrganisingTests.swift`, `UITests/ScreenTourTests.swift`, `TEST_PLAN.md`, `Release-Notes.md`, `Development-Roadmap.md`.

**Interfaces — produces:**
- `LightboxReferenceView(letters: [BroadLetter], hand: PracticeHand, named: Bool, close: () -> Void)`; `named` shows each cell's name, for the basic strokes.
- `LightboxLamp.turnOn(fullBrightness: Bool = true)`; with false it never reads or sets brightness.
- `LetterInk.draw(..., numberLimit: Double = 17)`, so numbers grow with the letters only in the reference.

Copy: header `Textura · pen at 40° · small letters 5 pen widths tall` (from the hand), `Close`, `Page 1 of 2`, `Previous page`, `Next page`. Button `Use as reference`, secondary, before `Use with paper`; hidden for guide lines, off when there are no letters. After a cut paste: `Only the first 4,000 characters were pasted.` Identifiers: `lightbox.reference`, `lightbox.reference.close`.

Behavior: pages turn with a horizontal drag, the arrows and VoiceOver's scroll; the page number is held to the pages that exist after a rotation. Auto-lock is off while the view is active and goes back when it closes or leaves the screen. Escape closes it.

- [x] UI test `testLightboxReferenceOpensAndCloses()`: open the reference, tap the middle, it stays; Close returns to the setup. Written, not run here.
- [x] Implement. Syntax check, lint, harness. Commit.
- [ ] Push, read the Build result and fix what Xcode finds.
- [ ] Review the whole branch against the spec and this Review Focus.

## Ledger

- Ruling: carried out without a separate sign-off on this plan, in the session itself. The owner approved the design and said "Please build it".
- Ruling: `BroadLetter.clearNumberSpots` added. Drawn pages showed numbers on the ink (the 2 of h), which a reference can't afford. The sheets for tracing keep their numbers where they were.
- Ruling: the UI test doesn't look for the Paste button, which the system draws itself. Paste is in the iPad test plan.
- Skipped: the simulator suite. Only the owner starts it.
