# Lightbox Practice Sheets Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fill a Lightbox sheet with repeated, fading copies, turn sheets without leaving the paper mode, and keep the sheet still when the iPad turns.

**Architecture:** Copies, fading and sheet turning are decided in the UIKit-free `LightboxLayout`, where the harness checks them; SwiftUI only draws them. The paper mode moves from a SwiftUI cover to a `UIHostingController` subclass, which owns what the app asks of iPadOS: orientation, brightness and auto-lock.

**Tech Stack:** Swift 5 mode, SwiftUI, UIKit, the Verification harness on Linux.

**Spec:** `docs/superpowers/specs/2026-12-27-lightbox-practice-sheets-design.md`

## Global Constraints

- iOS 17, offline, no new packages, US English copy, `ReleaseAppearance` tokens; sheet colors carry `// content color`.
- iOS 26 names go inside `#if compiler(>=6.2)` and an availability check: Xcode 16 must still build.
- Follow `.claude/skills/grimoire-workflow`: harness, syntax check, lint and `git diff --check` before a commit; read the compile result after a push, and don't push again before it. Don't start the simulator suite: UI tests here are written and syntax-checked only.
- The simulator keeps settings between UI tests. Those here launch with `["-grimoire.lightbox.settings", "none"]`, which can't be read and so gives the usual settings.
- Paths below are from `Grimoire.swiftpm/` unless they start with `UITests/`, `scripts/` or `docs/`.

## Decisions beyond the spec

- **Straight to the UIKit controller.** Apple documents the lock as a property of the view controller on the screen and says nothing of SwiftUI covers, so the spec's fallback is the first choice here. Developers also report that `scenePhase` doesn't reach presented views reliably, so brightness follows the scene's own notifications.
- **The Rotation Lock line shows until the lock has been seen to work.** iPadOS says whether it holds the orientation. The app reads that as the paper mode closes and hides the line only then. This covers earlier versions, windows smaller than the screen, and a request iPadOS ignores.

- **Changed after the branch review:** `LightboxPaperPresenter` in Task 4 became `LightboxStage`, one per window. Each tap on Use with paper is a request of its own, the sheet closes itself, and a widget link waits until it is gone. Shown from a stored true or false, a refused request left the button dead.

## Review Focus

1. The text is erased with Repeat on: a ruled sheet, and no note about room (Task 1).
2. A text of nothing but characters without letters: each named once, not once per copy (Task 1).
3. A window with one or two lines and Fade on: the text is still there (Task 1).
4. A hand left on an arrow for several seconds: one sheet, not several (Task 3).
5. Leaving to the Home Screen with sheet 2 open and coming back: still sheet 2 (Task 3).

---

### Task 1: Copies and fading in the layout

**Files:**
- Modify: `Sources/Core/Domain/LightboxSheet.swift`
- Test: `Verification/LightboxTests.swift`, `Verification/main.swift` (call `lightboxPracticeTest()` after `lightboxSheetTest()`)

**Interfaces — produces:**
- `LightboxSettings`: `var repeats = true`, `var fades = false`, both read leniently like the others.
- `LightboxSheet.Placed`: `var fade = 0.0`; 0 is the chosen look, 1 the faintest gray.
- `LightboxLayout`: `private(set) var copies = 1`; `private(set) var cannotRepeat = false`; `static func fades(copies: Int) -> [Double?]`, where nil is guide lines alone.
- `enum SheetInk { static let dark = 0.07, light = 0.72, faintest = 0.85; static func white(_ look: LightboxSettings.Look, fade: Double) -> Double }`. Outline starts from `dark`.

- [ ] **Step 1: Write the failing test** in `LightboxTests.swift`

```swift
/// Repeat and Fade: whole copies, lighter one by one down to guide lines alone.
func lightboxPracticeTest() {
    let scale = ScreenScale.pointsPerMillimetre(model: "iPad14,8", nativeScale: 2)
    func layout(_ settings: LightboxSettings, _ width: Double = 820, _ height: Double = 1180) -> LightboxLayout {
        LightboxLayout(settings, width: width, height: height, pointsPerMillimetre: scale)
    }
    /// The letters on each ruled line of the first sheet; 820 × 1180 has 11 lines.
    func lines(_ layout: LightboxLayout) -> [[LightboxSheet.Placed]] {
        let sheet = layout.sheets[0]
        return sheet.ruling.baselines(height: sheet.height).map { y in sheet.letters.filter { $0.baseline == y } }
    }
    func text(_ line: [LightboxSheet.Placed]) -> String { line.map(\.letter.name).joined() }
    func words(_ words: String, fades: Bool = false) -> LightboxSettings {
        var settings = LightboxSettings()
        settings.words = words
        settings.fades = fades
        return settings
    }

    precondition(LightboxLayout.fades(copies: 1) == [0] && LightboxLayout.fades(copies: 2) == [0, nil])
    precondition(LightboxLayout.fades(copies: 3) == [0, 1, nil] && LightboxLayout.fades(copies: 6) == [0, 0.25, 0.5, 0.75, 1, nil])
    for look in LightboxSettings.Look.allCases { precondition(abs(SheetInk.white(look, fade: 1) - 0.85) < 1e-9) }
    precondition(SheetInk.white(.dark, fade: 0) == 0.07 && SheetInk.white(.outline, fade: 0) == 0.07 && SheetInk.white(.light, fade: 0) == 0.72)
    precondition(abs(SheetInk.white(.dark, fade: 0.5) - 0.46) < 1e-9)

    // A line repeats to the end of the sheet, every copy in the same place, also with room for numbers.
    for order in [false, true] {
        var settings = words("lua")
        settings.strokeOrder = order
        let full = layout(settings)
        precondition(full.copies == 11 && !full.cannotRepeat && lines(full).allSatisfy { text($0) == "lua" && $0.map(\.x) == lines(full)[0].map(\.x) })
        precondition(full.sheets.count == 1 && full.sheets[0].letters.allSatisfy { $0.fade == 0 })
    }
    // Only whole copies: two lines go five times into 11, and the last line stays empty.
    var alphabet = LightboxSettings()
    alphabet.content = .alphabet
    let small = layout(alphabet)
    precondition(small.copies == 5 && lines(small).map(text).joined() == String(repeating: TexturaLetters.small, count: 5) && lines(small)[10].isEmpty)
    // Up to half the sheet repeats; more than that appears once, whole, and says so.
    func tall(_ count: Int) -> LightboxLayout { layout(words(Array(repeating: "lua", count: count).joined(separator: "\n"), fades: true)) }
    precondition(tall(5).copies == 2 && !tall(5).cannotRepeat)
    for (count, sheets) in [(6, 1), (11, 1), (12, 2)] {
        let once = tall(count)
        precondition(once.copies == 1 && once.cannotRepeat && once.sheets.count == sheets)
        precondition(once.sheets.flatMap(\.letters).count == 3 * count && once.sheets.flatMap(\.letters).allSatisfy { $0.fade == 0 })
    }
    // Nothing to repeat is not a lack of room, and a missing character is named once.
    precondition(layout(words("  ", fades: true)).sheets[0].letters.isEmpty && !layout(words("  ")).cannotRepeat)
    precondition(layout(words("🌙 🌙")).missing == ["🌙"] && !layout(words("🌙 🌙")).cannotRepeat && layout(words("lua 🌙")).missing == ["🌙"])

    // Fading goes by copy, in even steps, and the last copy is guide lines alone.
    let faded = lines(layout(words("lua", fades: true)))
    for (i, line) in faded.dropLast().enumerated() {
        precondition(text(line) == "lua" && line.allSatisfy { abs($0.fade - Double(i) / 9) < 1e-9 }, "copy \(i)")
    }
    precondition(faded[10].isEmpty)
    alphabet.fades = true
    let steps = lines(layout(alphabet)).map { Set($0.map(\.fade)) }
    precondition(steps[0] == [0] && steps[1] == [0] && steps[2] == steps[3] && steps[6] == [1] && steps[7] == [1])
    precondition(steps[8...].allSatisfy(\.isEmpty) && layout(alphabet).copies == 5)
    // Without Repeat there is one copy, and it doesn't fade.
    alphabet.repeats = false
    precondition(layout(alphabet).copies == 1 && !layout(alphabet).cannotRepeat && layout(alphabet).sheets[0].letters.allSatisfy { $0.fade == 0 })
    // Copies stand on the written lines when every other one is blank.
    var spaced = words("lua", fades: true)
    spaced.blankLines = true
    precondition(layout(spaced).copies == 6 && lines(layout(spaced)).map { text($0) } == ["lua", "", "lua", "", "lua", "", "lua", "", "lua", "", ""])

    // One letter: the line that builds it up stays, and the ones below it fade.
    var one = LightboxSettings()
    one.content = .letter
    one.letter = "g"
    one.fades = true
    let built = lines(layout(one))
    precondition(layout(one).copies == 10 && built[0].map(\.strokes) == [1, 2, 3] && built[0].allSatisfy { $0.isStep && $0.fade == 0 })
    precondition(built[1].allSatisfy { $0.fade == 0 } && built[9].allSatisfy { $0.fade == 1 } && !built[9].isEmpty && built[10].isEmpty)
    // One line, or two with the first building the letter: what was asked for never disappears.
    precondition(lines(layout(one, 820, 240))[1].allSatisfy { $0.fade == 0 } && !lines(layout(one, 820, 240))[1].isEmpty)
    one.letter = "l"
    for settings in [one, words("lua", fades: true)] {
        precondition(layout(settings, 820, 150).copies == 1 && !layout(settings, 820, 150).sheets[0].letters.isEmpty)
    }

    // Basic strokes and guide lines ignore both.
    for content in [LightboxSettings.Content.drills, .guides] {
        var on = words("", fades: true), off = on
        on.content = content
        off.content = content
        off.repeats = false
        off.fades = false
        precondition(layout(on) == layout(off))
    }
    for content in LightboxSettings.Content.allCases {
        var settings = words("minim", fades: true)
        settings.content = content
        for (width, height) in [(0.0, 0.0), (100, 100), (320, 480), (1366, 1024), (.nan, 600)] {
            precondition(layout(settings, width, height).copies >= 1 && layout(settings, width, height).sheets.count >= 1)
        }
    }

    // Settings saved before these switches keep their values.
    let old = LightboxSettings(stored: #"{"words":"Lua","look":"Outline"}"#)
    precondition(old.words == "Lua" && old.look == .outline && old.repeats && !old.fades)
    var changed = old
    changed.repeats = false
    changed.fades = true
    precondition(LightboxSettings(stored: changed.stored) == changed)
    print("PASS: lightbox: whole copies, fading to guide lines, texts too long to repeat, blank lines, small windows and older settings")
}
```

- [ ] **Step 2: Keep the older test about one copy.** In `lightboxSheetTest`, add `settings.repeats = false` after the `settings = LightboxSettings()` that starts the words checks and the one that starts the one-letter checks.
- [ ] **Step 3: Run the harness; expect** compile errors naming `repeats` and `copies`.
- [ ] **Step 4: Implement.** Where rows are turned into sheets, give each row a fade.
  - Alphabet and My words: with `repeats`, `copies = max(1, written.count / rows.count)`; append the rows that many times.
  - One letter: `copies` is the number of filled lines below the build-up line, at least 1.
  - With `fades`, copy `i` takes `fades(copies:)[i]`, and a nil copy adds no letters. The build-up line keeps 0.
  - `cannotRepeat` is true when `repeats` is on for Alphabet or My words, there are letters, and `copies` is 1.
- [ ] **Step 5: Run the harness; expect** the new PASS line and every earlier one.
- [ ] **Step 6: Commit** `Lightbox: repeat a text and fade it copy by copy`.

### Task 2: The two switches, drawn

**Files:**
- Modify: `Sources/Features/Shell/LightboxDrawing.swift`, `Sources/Features/Shell/LightboxView.swift`, `Sources/Features/Notebook/HelpGuide.swift`, `Documentation/Engineering/TEST_PLAN.md`, `Documentation/Engineering/Release-Notes.md`
- Test: `UITests/OrganisingTests.swift`

**Interfaces:**
- Consumes: everything Task 1 produces.
- Produces: `LetterInk.draw(…, look:, strokeOrder:, fade: Double = 0)`.

- [ ] **Step 1: Write the UI test** `testLightboxRepeatAndFade`: open Lightbox (My words, "Textura quadrata").
  - `app.switches["Repeat"]` has value "1"; `app.switches["Fade"]` is enabled with value "0".
  - Turn Fade on; `capture("lightbox-fade")`. Turn Repeat off; Fade is not enabled.
- [ ] **Step 2: Draw the fade.** `SheetColor.ink` and `lightInk` take their values from `SheetInk`. In `draw`, all three looks use `Color(white: SheetInk.white(look, fade: fade))`; for Outline that is the line, and the fill stays `glass`. Numbers and arrows are drawn only when `fade == 0`, or on a build-up step. `LightboxSheetView` passes `item.fade`.
- [ ] **Step 3: Add the switches** under Blank lines:
  - `Toggle("Repeat")` for Alphabet and My words. Hint: "Writes the whole text again until the sheet is full".
  - When `layout.cannotRepeat`, a `.manuscriptNote()` under it: "There isn't room on the sheet to repeat this text."
  - `Toggle("Fade")` for One letter, Alphabet and My words, `.disabled(layout.copies < 2)`. Hint: "Each copy is lighter than the one above, and the last is guide lines alone".
- [ ] **Step 4: Documents.**
  - Help, Lightbox, before "Check the size once": "Repeat fills the sheet with your text, and Fade makes each copy lighter than the one above, until only the guide lines are left."
  - Release notes, Lightbox: "Turn on Fade in My words, One letter and Alphabet. Say which copy is the last you can still see through your paper."
  - Test plan, Lightbox, result Pending: "Trace a sheet with Fade on, 80 to 90 g/m² paper" → "Each copy is lighter than the one above, the last lettered copy can still be seen, and the final one is guide lines alone. Note the last copy you can see".
- [ ] **Step 5: Run** the harness, syntax check, lint and `git diff --check`; all pass. Commit `Lightbox: Repeat and Fade in the setup and on the sheet`. Push and read the compile result.

### Task 3: Turning sheets under the paper

**Files:**
- Modify: `Sources/Core/Domain/LightboxSheet.swift`, `Sources/Features/Shell/LightboxPaper.swift`, `Sources/Features/Shell/LightboxView.swift`, and the documents of Task 2
- Test: `Verification/LightboxTests.swift`, `UITests/OrganisingTests.swift`

**Interfaces — produces:**
- `LightboxLayout.sheet(_ shown: Int, turnedBy step: Int) -> Int?`, nil when there is no sheet that way.
- `LightboxPaper(settings:, sheet: Int, pointsPerMillimetre:, close: @escaping (Int) -> Void)`. It keeps the sheet in `@State` and hands the last one shown to `close`.

- [ ] **Step 1: Write the failing test** at the end of `lightboxPracticeTest`:

```swift
    let three = tall(30)
    precondition(three.sheets.count == 3 && three.sheet(0, turnedBy: 1) == 1 && three.sheet(1, turnedBy: -1) == 0)
    precondition(three.sheet(2, turnedBy: 1) == nil && three.sheet(0, turnedBy: -1) == nil)
    precondition(three.sheet(9, turnedBy: -1) == 1, "a sheet that is gone counts as the last one")
    precondition(tall(1).sheet(0, turnedBy: 1) == nil && tall(1).sheet(0, turnedBy: -1) == nil)
```

- [ ] **Step 2: Run the harness, see it fail, implement `sheet(_:turnedBy:)`, see it pass.** The setup's two arrow buttons use it too.
- [ ] **Step 3: Write the UI test** `testLightboxTurnsSheetsUnderPaper`. In `lightbox.words`, type 29 times "\na" and expect "Sheet 1 of 3". Then, in the paper mode:
  - `lightbox.next`: a tap leaves "Sheet 1 of 3"; `press(forDuration: 3.5)` gives "Sheet 2 of 3", not 3.
  - `XCUIDevice.shared.press(.home)`, then `app.activate()`: still "Sheet 2 of 3".
  - Hold `lightbox.close` for 2.6 seconds: the setup shows "Sheet 2 of 3".
- [ ] **Step 4: Build the controls.** Turn today's corner into `private struct HoldControl: View { var text: String?; let symbol: String; let seconds: Double; let name: String; let hint: String; let identifier: String; var enabled = true; let action: () -> Void }`: the ring, the long press with `maximumDistance: 40`, the VoiceOver action, and dimmed when not enabled. It acts once per hold, and its ring empties afterwards.
  - Close: as today, two seconds.
  - With more than one sheet, to its left: "Sheet 2 of 3" (`lightbox.count`), `chevron.left` "Previous sheet" (`lightbox.previous`) and `chevron.right` "Next sheet" (`lightbox.next`). Both take `turnSeconds = 1.0` and have the hint "Without VoiceOver, hold for one second".
  - `ViewThatFits`: a narrow window drops the words "Hold here to close" and keeps every control. Each control is at least `ReleaseAppearance.touchTarget` square.
- [ ] **Step 5: Documents.**
  - Help, after "ignores your hand;": "with more than one sheet, hold an arrow in the top right corner for one second to turn it; "
  - Test plan, Pending: "With a text of three sheets, hold each arrow for one second, then rest your hand near the corner while writing the first line" → "One sheet turns for each hold, and a resting hand turns none".
- [ ] **Step 6: Run** the checks of Task 2, Step 5. Commit `Lightbox: turn sheets without leaving the paper mode`. Push and read the compile result.

### Task 4: A sheet that stays put

**Files:**
- Create: `Sources/Features/Shell/LightboxPaperController.swift`; add it to `token_files` in `scripts/ci/polish-lint.sh`
- Modify: `Sources/Features/Shell/LightboxPaper.swift` (`LightboxLamp` moves out; `scenePhase` and the lamp leave `LightboxPaper`), `Sources/Features/Shell/LightboxView.swift`, the documents of Task 2, `Documentation/Engineering/Development-Roadmap.md`
- Test: `UITests/OrganisingTests.swift`

**Interfaces:**
- Consumes: `LightboxPaper` from Task 3.
- Produces:
  - `LightboxLamp.turnOn(in scene: UIWindowScene)` and `turnOff()`.
  - `final class LightboxPaperController: UIHostingController<LightboxPaper>` with `var closed: (_ heldStill: Bool) -> Void`.
  - `struct LightboxPaperPresenter: UIViewControllerRepresentable { @Binding var isPresented: Bool; let paper: () -> LightboxPaper; let closed: (Bool) -> Void }`.
  - `LightboxSettings.heldStillKey = "grimoire.lightbox.heldStill"`.

- [ ] **Step 1: Write the UI test** `testLightboxSheetDoesNotTurnWithTheIPad() throws`. Throw `XCTSkip` before iOS 26. Open the paper mode upright, set `XCUIDevice.shared.orientation = .landscapeLeft` and wait two seconds: `app.windows.firstMatch.frame` is still taller than wide. Close: within five seconds it is wider than tall.
- [ ] **Step 2: Write the controller.**

```swift
#if compiler(>=6.2)
@available(iOS 26.0, *)
override var prefersInterfaceOrientationLocked: Bool { true }
#endif

/// iPadOS may refuse, for one when the window doesn't fill the screen.
private var heldStill: Bool {
    #if compiler(>=6.2)
    if #available(iOS 26.0, *) { return view.window?.windowScene?.effectiveGeometry.isInterfaceOrientationLocked ?? false }
    #endif
    return false
}
```

  - `viewDidAppear`: lamp on in the window's own scene. Then follow that scene only: `UIScene.willDeactivateNotification` turns the lamp off, `UIScene.didActivateNotification` turns it on.
  - `viewWillDisappear`: call `closed(heldStill)`, stop following the scene, lamp off.
- [ ] **Step 3: Write the presenter** and use it in place of the paper's `.fullScreenCover`. An empty controller in the setup's background presents `LightboxPaperController` with `.fullScreen` when `isPresented` turns true, and dismisses it when it turns false. The status bar, Home indicator and system gesture modifiers stay on `LightboxPaper`.
- [ ] **Step 4: The advice.** `LightboxView` keeps the last answer in `@AppStorage(LightboxSettings.heldStillKey)`, false at first. While it is false, Before you start has, after the Guided Access line: `Label("Turn on Rotation Lock in Control Center, so the sheet can't turn under the paper.", systemImage: "lock.rotation")`.
- [ ] **Step 5: Documents.**
  - Test plan, Pending: "Open the sheet and turn the iPad, then close it and look at Before you start" → "On iPadOS 26 or later, full screen, the sheet doesn't turn and the Rotation Lock line is gone. Otherwise the line is there". And: "Pull down Control Center with the sheet open, then return" → "The old brightness while it is open, full brightness after, on the same sheet".
  - Release notes, Lightbox: "With the sheet open, turn the iPad: on iPadOS 26 it should stay as it is. If it turns, say which iPad and version."
  - Roadmap, Lightbox: add this design and plan and what they built, iPad acceptance pending. Next, before the other hands: a letter that draws itself.
- [ ] **Step 6: Run** the checks of Task 2, Step 5. Commit `Lightbox: ask iPadOS to keep the sheet still`. Push and read the compile result. If Xcode refuses an iOS 26 name, correct it from the SDK's message; don't drop the request.
