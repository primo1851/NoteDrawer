# Grimoire design system (Illuminated manuscript) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Put the approved Illuminated manuscript values (color, type, spacing, radii, ornaments, motion) into `ReleaseAppearance`, prove their contrast with a test, and convert the Themes sheet to use only them (KAN-128).

**Architecture:** The values that can be checked without an Apple SDK live as plain data in `Core/Domain` (palette hex values, type sizes, font resolution), so the Linux harness tests them. `DesignSystem/ReleaseAppearance.swift` keeps its token names and reads its colors from that data through dynamic `UIColor` providers, so light, dark, Calm and Increase Contrast switch at draw time as they do today. Type styles, ornaments and motion are SwiftUI helpers in `DesignSystem/`.

**Tech Stack:** Swift 5, SwiftUI, UIKit, iOS 17, XcodeGen, the `Verification` harness (`swiftc` on Linux), XCUITest on the iPad simulator in CI.

**Spec:** `docs/superpowers/specs/2026-12-21-grimoire-design-system-design.md` (approved 21 Dec 2026). Every hex value, size and duration below comes from it; when they disagree, the spec wins.

## Global Constraints

- Keep every existing `ReleaseAppearance` name; add, never rename. The Calm key stays `grimoire.calm`. No storage key, stored value or seeded data changes.
- No new packages. Fonts are OFL files bundled with their license text.
- House rules (KAN-1): accessible names on every control, Reduce Motion respected (`Animation.calm`), Dynamic Type on every text style, US spelling in UI strings (`scripts/ci/polish-lint.sh spelling`).
- Text pairs ≥ 4.5:1, `controlBorder` ≥ 3:1, in light, dark, Calm and Increase Contrast.
- Touch targets ≥ 44 pt. No paper textures, gradients or deeper shadows.
- Out of scope: paper templates, reader themes, `paper` color, ink rendering, widgets, other screens' restyle (KAN-129 to KAN-131). No UI test label or identifier changes.

## Review Focus

1. **Calm and Increase Contrast both on**: Increase Contrast values win (accessibility over mood). Test in Task 1.
2. **A font fails to load** (Swift Playgrounds build, registration error): every style falls back to the system serif at the same size and text style, never sans. Test in Task 3.
3. **Accessibility text sizes**: the drop capital is not drawn; the heading is plain. Test in Task 3.
4. **Calm switched on while a screen is open**: colors change at once, as today, because the providers read the setting each time they draw. Checked by hand in Task 5.
5. **Dark mode on the notebook desk**: `desk` and `paper` keep the page visible (`paper` is unchanged here); checked on the simulator screenshots in Task 5.

## Commands

**D · Domain harness**, from the repository root; expect exit 0 and the new `PASS:` lines.

```sh
( set -e; cd Grimoire.swiftpm; out=$(mktemp -d)
  swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/*.swift -o "$out/verify"; "$out/verify" )
```

**S · Syntax, lint and diff**, from the repository root; expect exit 0.

```sh
find Grimoire.swiftpm/Sources Grimoire.swiftpm/Verification UITests -name '*.swift' -exec swiftc -frontend -parse {} +
scripts/ci/polish-lint.sh
git diff --check
```

**C · CI**: push the branch; the Build workflow's "iPad app (Xcode, unsigned)" job must pass. SwiftUI and UIKit code cannot compile on Linux, so this job is the compile check for Tasks 2 to 5. Task 5 also runs the simulator suite (`workflow_dispatch` with simulator tests on).

## File map

Swift paths are relative to `Grimoire.swiftpm/Sources/`.

| Responsibility | File |
|---|---|
| Palette data and contrast math (no UIKit) | Create `Core/Domain/ManuscriptPalette.swift` |
| Type scale data and font resolution (no SwiftUI) | Create `Core/Domain/ManuscriptType.swift` |
| Harness tests | Create `Verification/ManuscriptPaletteTests.swift`, `Verification/ManuscriptTypeTests.swift`; register in `Verification/main.swift` |
| Color tokens, spacing, radii, motion | Modify `DesignSystem/ReleaseAppearance.swift` |
| Fonts as SwiftUI and their registration | Create `DesignSystem/ManuscriptFonts.swift`; add `Fonts/` (4 `.ttf`, 2 license files) |
| Ornaments | Create `DesignSystem/ManuscriptOrnaments.swift` |
| App tint and font registration at launch | Modify `Application/GrimoireApp.swift` |
| Build | Modify `project.yml` (UIAppFonts), `Grimoire.swiftpm/Package.swift` (resources) |
| Sample screen and its guard | Modify `Features/Notebook/ThemesSheet.swift`, `scripts/ci/polish-lint.sh` |

---

### Task 1: Palette data with measured contrast

**Files:**
- Create: `Core/Domain/ManuscriptPalette.swift`
- Create: `Verification/ManuscriptPaletteTests.swift`
- Modify: `Verification/main.swift` (add `try manuscriptPaletteTest()` after `try themeGraphTest()`)

**Interfaces:**
- Produces:
  - `enum PaletteToken: String, CaseIterable { case shelf, panel, chrome, tile, sidebar, desk, ink, inkMuted, accent, gilt, primaryFill, onPrimary, selection, border, controlBorder }`
  - `enum PaletteAppearance { case light, dark }`
  - `struct PaletteVariant: Equatable { var calm: Bool; var increasedContrast: Bool }`
  - `enum ManuscriptPalette { static func hex(_ token: PaletteToken, _ appearance: PaletteAppearance, _ variant: PaletteVariant) -> UInt32; static func contrast(_ a: UInt32, _ b: UInt32) -> Double; static let textTokens: [PaletteToken]; static let surfaces: [PaletteToken] }`

- [ ] **Step 1: Write the failing test** `func manuscriptPaletteTest() throws` in `ManuscriptPaletteTests.swift`:

```swift
let all = [PaletteVariant(calm: false, increasedContrast: false), PaletteVariant(calm: true, increasedContrast: false),
           PaletteVariant(calm: false, increasedContrast: true), PaletteVariant(calm: true, increasedContrast: true)]
precondition(ManuscriptPalette.textTokens == [.ink, .inkMuted, .accent, .gilt])
precondition(ManuscriptPalette.surfaces == [.shelf, .panel, .chrome, .tile, .sidebar, .selection])
for appearance in [PaletteAppearance.light, .dark] { for v in all {
    func c(_ t: PaletteToken) -> UInt32 { ManuscriptPalette.hex(t, appearance, v) }
    for text in ManuscriptPalette.textTokens { for surface in ManuscriptPalette.surfaces {
        precondition(ManuscriptPalette.contrast(c(text), c(surface)) >= 4.5, "\(text) on \(surface) \(appearance) \(v)")
    } }
    precondition(ManuscriptPalette.contrast(c(.onPrimary), c(.primaryFill)) >= 4.5)
    for surface in ManuscriptPalette.surfaces { precondition(ManuscriptPalette.contrast(c(.controlBorder), c(surface)) >= 3) }
} }
// Spot values from the spec.
let plain = all[0], calm = all[1], strong = all[2], both = all[3]
precondition(ManuscriptPalette.hex(.accent, .light, plain) == 0x9A2716)
precondition(ManuscriptPalette.hex(.accent, .light, calm) == 0x7A4238)
precondition(ManuscriptPalette.hex(.primaryFill, .dark, calm) == 0xDDB0A3)
precondition(ManuscriptPalette.hex(.ink, .dark, strong) == 0xFFF7E6)
precondition(ManuscriptPalette.hex(.controlBorder, .dark, plain) == 0x9A8159)
// Review Focus 1: Increase Contrast wins over Calm.
for t in PaletteToken.allCases { for a in [PaletteAppearance.light, .dark] {
    precondition(ManuscriptPalette.hex(t, a, both) == ManuscriptPalette.hex(t, a, strong))
} }
// Contrast math: black on white is 21, a color on itself is 1.
precondition(abs(ManuscriptPalette.contrast(0x000000, 0xFFFFFF) - 21) < 0.01)
precondition(ManuscriptPalette.contrast(0x9A2716, 0x9A2716) == 1)
print("PASS: manuscript palette meets AA in light, dark, Calm and Increase Contrast")
```

- [ ] **Step 2: Run D.** Expected: compile error, `cannot find 'ManuscriptPalette' in scope`.

- [ ] **Step 3: Implement `ManuscriptPalette`** with the spec's three tables (base light/dark, Calm, Increase Contrast). A Calm or Increase Contrast value replaces the base value only for the tokens its table lists. With Increase Contrast on, Calm is ignored entirely (so `selection` keeps its base value), which is what the test's last loop checks. `contrast` is the WCAG 2 relative-luminance ratio (sRGB linearization with the 0.03928 threshold). No `import` beyond `Foundation`.

- [ ] **Step 4: Run D.** Expected: `PASS: manuscript palette meets AA in light, dark, Calm and Increase Contrast`.

- [ ] **Step 5: Commit** `KAN-128: manuscript palette with measured contrast` (the three files).

### Task 2: Color tokens in `ReleaseAppearance`

**Files:**
- Modify: `DesignSystem/ReleaseAppearance.swift`
- Modify: `Application/GrimoireApp.swift`

**Interfaces:**
- Consumes: `ManuscriptPalette.hex`, `PaletteToken`, `PaletteVariant` (Task 1).
- Produces on `ReleaseAppearance` (all `Color`): existing `accent`, `primaryFill`, `chrome`, `panel`, `shelf`, `tile`, `border`, `selection` with new values; new `sidebar`, `ink`, `inkMuted`, `gilt`, `onPrimary`, `controlBorder`, `deskColor`; existing `desk: UIColor` keeps its type. `paper` unchanged.

- [ ] **Step 1: Replace `color(light:dark:calm:)` and `muted(_:)`** with one `private static func token(_ t: PaletteToken) -> Color` built on `UIColor { traits in ... }`: appearance from `traits.userInterfaceStyle`, `increasedContrast` from `traits.accessibilityContrast == .high`, `calm` from `UserDefaults.standard.bool(forKey: calmKey)` read inside the closure (Review Focus 4). `border` no longer special-cases high contrast itself; the palette does. `muted(_:)` has no other callers; delete it.

- [ ] **Step 2: Point every color token at `token(_:)`**, add the new tokens, and add `grimoirePrimaryButton()`'s label color `onPrimary` (`.foregroundStyle(ReleaseAppearance.onPrimary)`). Document loosely named tokens in one line each (`shelf`: screen background, parchment; `tile`: wells and input backgrounds).

- [ ] **Step 3: In `GrimoireApp`**, add `.tint(ReleaseAppearance.accent)` to the `DomainWorkspace` in the `WindowGroup`.

- [ ] **Step 4: Run S, then C.** Expected: both pass; no new warnings in the summary.

- [ ] **Step 5: Commit** `KAN-128: ReleaseAppearance colors from the manuscript palette`.

### Task 3: Fonts and type styles

**Files:**
- Create: `Fonts/IMFellEnglish-Roman.ttf`, `Fonts/IMFellEnglish-Italic.ttf`, `Fonts/EBGaramond-Variable.ttf`, `Fonts/EBGaramond-Italic-Variable.ttf`, `Fonts/IMFellEnglish-OFL.txt`, `Fonts/EBGaramond-OFL.txt` from `github.com/google/fonts` `ofl/imfellenglish/` (`IMFeENrm28P.ttf`, `IMFeENit28P.ttf`, `OFL.txt`) and `ofl/ebgaramond/` (`EBGaramond[wght].ttf`, `EBGaramond-Italic[wght].ttf`, `OFL.txt`)
- Create: `Core/Domain/ManuscriptType.swift`, `Verification/ManuscriptTypeTests.swift` (register `try manuscriptTypeTest()` in `main.swift`)
- Create: `DesignSystem/ManuscriptFonts.swift`
- Modify: `project.yml` (Grimoire target `info.properties`: `UIAppFonts` listing the four `.ttf` names), `Grimoire.swiftpm/Package.swift` (`resources: [.copy("Fonts")]` on the target), `Application/GrimoireApp.swift` (call `ManuscriptFonts.registerIfNeeded()` in `init()`)

**Interfaces:**
- Produces (domain):
  - `enum ManuscriptTextStyle: CaseIterable { case display, title, title2, headline, body, callout, subheadline, footnote, caption, rubric }`
  - `enum ManuscriptFace: String { case fellRoman = "IM_FELL_English_Roman", fellItalic = "IM_FELL_English_Italic", garamond = "EBGaramond-Regular", garamondItalic = "EBGaramond-Italic" }`
  - `struct ManuscriptTypeSpec: Equatable { let face: ManuscriptFace; let size: Double; let relativeTo: String; let weight: Int; let smallCaps: Bool; let tracking: Double }` (`relativeTo` is the SwiftUI text style name, e.g. `"largeTitle"`; `tracking` in em)
  - `enum ManuscriptType { static func spec(_ s: ManuscriptTextStyle) -> ManuscriptTypeSpec; static func resolve(_ s: ManuscriptTextStyle, available: (String) -> Bool) -> ManuscriptTypeSpec?; static let dropCapScale: Double; static func showsDropCap(accessibilitySize: Bool) -> Bool }` (`resolve` returns nil when the face is missing: the caller then uses the system serif)
- Produces (SwiftUI): `extension Font { static func manuscript(_ s: ManuscriptTextStyle) -> Font }` and `enum ManuscriptFonts { static func registerIfNeeded() }`.

- [ ] **Step 1: Write the failing test** `func manuscriptTypeTest() throws`:

```swift
let table: [(ManuscriptTextStyle, ManuscriptFace, Double, String)] = [
    (.display, .fellRoman, 44, "largeTitle"), (.title, .fellRoman, 30, "title"), (.title2, .fellRoman, 23, "title2"),
    (.headline, .garamond, 19, "headline"), (.body, .garamond, 19, "body"), (.callout, .garamond, 17, "callout"),
    (.subheadline, .garamond, 16, "subheadline"), (.footnote, .garamond, 15, "footnote"), (.caption, .garamond, 14, "caption"),
    (.rubric, .garamond, 16, "subheadline")]
for (style, face, size, relative) in table {
    let s = ManuscriptType.spec(style)
    precondition(s.face == face && s.size == size && s.relativeTo == relative, "\(style)")
}
precondition(ManuscriptType.spec(.headline).weight == 600 && ManuscriptType.spec(.body).weight == 400)
let rubric = ManuscriptType.spec(.rubric)
precondition(rubric.weight == 600 && rubric.smallCaps && rubric.tracking == 0.06)
precondition(ManuscriptTextStyle.allCases.allSatisfy { ManuscriptType.spec($0).size >= 14 })
// IM Fell has no bold: display faces are never asked for one.
precondition([.display, .title, .title2].allSatisfy { ManuscriptType.spec($0).weight == 400 })
precondition(ManuscriptType.dropCapScale == 1.35)
// Review Focus 2: a missing face resolves to nil (system serif), a present one to its spec.
precondition(ManuscriptType.resolve(.body, available: { _ in false }) == nil)
precondition(ManuscriptType.resolve(.body, available: { $0 == "EBGaramond-Regular" }) == ManuscriptType.spec(.body))
// Review Focus 3: no drop capital at accessibility sizes.
precondition(ManuscriptType.showsDropCap(accessibilitySize: false) && !ManuscriptType.showsDropCap(accessibilitySize: true))
print("PASS: manuscript type scale, fallbacks and drop capital")
```

- [ ] **Step 2: Run D.** Expected: compile error, `cannot find 'ManuscriptType' in scope`.

- [ ] **Step 3: Implement `ManuscriptType`** with the spec's type table. Foundation only.

- [ ] **Step 4: Run D.** Expected: `PASS: manuscript type scale, fallbacks and drop capital`.

- [ ] **Step 5: Add the font files and license texts** (renamed as listed), the `UIAppFonts` entry and the package resource. Check the PostScript names with `fc-scan --format "%{postscriptname}\n" Grimoire.swiftpm/Sources/Fonts/*.ttf`; expected among the output: `IM_FELL_English_Roman`, `IM_FELL_English_Italic`, `EBGaramond-Regular`, `EBGaramond-Italic`.

- [ ] **Step 6: Implement `ManuscriptFonts.swift`.** `Font.manuscript(_:)`: `resolve` with `UIFont(name:size:) != nil`; found → `Font.custom(name, size:, relativeTo:)` with `.weight` from the spec, `.smallCaps()` and tracking applied by a `View.manuscriptText(_:)` modifier (tracking needs a view; `Font` alone carries face, size, weight and small caps); missing → `Font.system(textStyle, design: .serif)` at the same text style. `registerIfNeeded()`: for each face whose `UIFont(name:)` is nil, register the matching `.ttf` found in `Bundle.main` (and `Bundle.module` inside `#if SWIFT_PACKAGE`) with `CTFontManagerRegisterFontsForURL(_, .process, nil)`; ignore failures (the fallback covers them).

- [ ] **Step 7: Run S, then C.** Expected: pass; the build log shows the four `.ttf` files copied into the app bundle.

- [ ] **Step 8: Commit** `KAN-128: IM Fell English and EB Garamond with a Dynamic Type scale`.

### Task 4: Spacing, radii, motion, ornaments

**Files:**
- Modify: `DesignSystem/ReleaseAppearance.swift`
- Create: `DesignSystem/ManuscriptOrnaments.swift`

**Interfaces:**
- Consumes: color tokens (Task 2), `Font.manuscript`, `ManuscriptType.dropCapScale`, `showsDropCap` (Task 3).
- Produces:
  - `ReleaseAppearance.Spacing.section = 24`, `.margin = 40` (existing four unchanged); `Radius.small = 2`, `.control = 4`, `.card = 4`, `.sheet = 12`.
  - `enum ReleaseAppearance.Motion { static let quick: Animation /* easeInOut 0.15 */; static let standard: Animation /* 0.25 */; static let gentle: Animation /* 0.4 */ }`, always used through `Animation.calm(_:reduceMotion:)`.
  - `struct ManuscriptDoubleRule: View`; `extension View { func manuscriptCard(framed: Bool = false) -> some View }`; `struct ManuscriptDropCapHeading: View { init(_ text: String) }`; `struct ManuscriptSelectionMark: View` (3 pt `accent` bar).

- [ ] **Step 1: Change spacing, radii and `ReleaseToolLabel`'s icon weight** (`.medium` → `.regular`) and add `Motion`, values from the spec.

- [ ] **Step 2: Implement the ornaments.** Double rule: two `border` hairlines 3 pt apart either side of a `gilt` "✦" in `Font.manuscript(.footnote)`. Card: `panel` fill, 1 pt `border` stroke at `Radius.card`, and with `framed` a second stroke inset 5 pt; padding `Spacing.inset`. Drop cap heading: `Font.manuscript(.display)` text whose first letter is `accent` at `dropCapScale` times the display size, only when `showsDropCap(accessibilitySize: dynamicTypeSize.isAccessibilitySize)`; otherwise plain; `.accessibilityAddTraits(.isHeader)` with the whole text as its label. The double rule, the card frame and the selection mark are `.accessibilityHidden(true)`.

- [ ] **Step 3: Add `#Preview`s** for each ornament in light, dark and at `.accessibility3`, so they can be checked in Xcode.

- [ ] **Step 4: Run S, then C.** Expected: pass.

- [ ] **Step 5: Commit** `KAN-128: manuscript spacing, radii, motion and ornaments`.

### Task 5: The Themes sheet uses only tokens

**Files:**
- Modify: `scripts/ci/polish-lint.sh` (new check `tokens`, on by default)
- Modify: `Features/Notebook/ThemesSheet.swift`

**Interfaces:**
- Consumes: everything above.
- Produces: `polish-lint.sh tokens`, which reads a list `token_files=(Features/Notebook/ThemesSheet.swift)` (later stories append screens) and flags, per `path:line`: `Color.` or `Color(` literals, `.foregroundStyle(.secondary|.primary)`, `.font(.` with a system text style, `.system(size:` or `design: .serif`, `.padding(<number>`, `cornerRadius: <number>`.

- [ ] **Step 1: Add the `tokens` check.** Run `scripts/ci/polish-lint.sh tokens`. Expected: exit 1 with the Themes sheet's current literals (about 10 lines).

- [ ] **Step 2: Convert the Themes sheet**: text styles to `Font.manuscript(...)` (section headers `.rubric` in `accent`, secondary text `.footnote`/`.callout` in `inkMuted`), list background `shelf` with rows on `panel`, numbers from `Spacing` and `Radius`, tint `accent`. Labels, identifiers and behavior unchanged.

- [ ] **Step 3: Run `scripts/ci/polish-lint.sh tokens`, then S.** Expected: exit 0.

- [ ] **Step 4: Run C with the simulator suite** (`workflow_dispatch`, simulator tests on). Expected: domain harness, Xcode build and the full simulator suite pass. Open the Themes sheet screenshots from the simulator evidence in light and dark; check: Garamond and IM Fell render (not the system font), rubric headers in red small caps, nothing clipped at the largest text size. With the sheet open, turn Calm on: colors soften at once (Review Focus 4). On the notebook screenshots, the page stands out from the desk in dark mode (Review Focus 5).

- [ ] **Step 5: Commit** `KAN-128: Themes sheet uses only design tokens`, push, and record the CI run in KAN-128.

---

## Spec coverage

| Spec item | Task |
|---|---|
| Color table, Calm, Increase Contrast, measured contrast, `controlBorder` | 1, 2 |
| Destructive stays system red; app tint becomes `accent` | 2 (no change to `role: .destructive`) |
| Two OFL faces, Dynamic Type scale, rubric, drop capital, serif fallback | 3, 4 |
| Spacing, radii, touch targets, icons at regular weight | 4 |
| Planetary glyphs with U+FE0E in `gilt` | used by KAN-130 screens; no glyph appears on the Themes sheet |
| Ornaments, motion with Reduce Motion | 4 |
| Fonts in the build (`UIAppFonts`, package resources) | 3 |
| Contrast test, sample screen, simulator suite | 1, 5 |
