# Beta 39.30 · Native build and simulator record

First Apple SDK compilation of the integrated Grimoire sources outside Swift Playgrounds. Supports GRI-502 and GRI-1105. This record covers automated and simulator evidence only. It is not iPad acceptance.

| Field | Record |
|---|---|
| Candidate | Beta 39.30, version 0.2.0, build 96 |
| Source revision | `6a0783d` on `claude/vigilant-archimedes-7a83kc` |
| CI run | [GitHub Actions run 49347076231](https://github.com/primo1851/NoteDrawer/actions/runs/49347076231) |
| Toolchains | Xcode 16.4 (16F6), iOS 18.5 SDK; Swift 6.4.3 on Ubuntu 24.04 for the domain harness |
| Simulator | iPad Air 13-inch (M2), iOS 26.2 runtime, light appearance, standard text size |
| Bundle ID | `com.grimoire.production` (provisional, GRI-501) |
| Signing | None. Device build uses `CODE_SIGNING_ALLOWED=NO`; simulator uses ad hoc signing |

## Results

| Check | Result |
|---|---|
| Domain harness, `Verification/main.swift` | Pass, 124 PASS lines. First compiled run. Needed one fix: an array literal of `Data` cases that the compiler could not type-check in time was split up, with the cases under test unchanged. |
| Release build, `generic/platform=iOS` | Pass. 0 Swift compiler warnings. |
| Debug build for simulator | Pass. 103 Swift compile steps, 0 Swift compiler warnings. |
| Launch, landscape rotation, relaunch | Pass. The app stayed in the foreground throughout. No crash report. |

## Observations

- The first screen is the unified workspace on an untitled one-page notebook, with a single toolbar row in both orientations and the full title visible.
- Accessibility frames in portrait (1024 points wide): Library, Pen, picker, Eraser, Undo, Ink color, Previous page, page counter, Next page and More are 44 by 44 points, or wider. Add page is 109 by 44 points. Undo and both page arrows are disabled on a new single-page notebook. The ink swatch reports its value as a hex color. The notebook switcher's decorative chevron is exposed with the label "Go Down"; consider hiding it from VoiceOver under GRI-304.
- **Fixed in `6a0783d`:** the home-indicator inset below the page area was unpainted in both orientations. The workspace now paints the desk color behind its content and extends it past the safe area. Page only already ignored the safe area and is unchanged. [Before](Evidence/Beta39.30-Simulator-Portrait-BeforeInsetFix.jpg) · [After, portrait](Evidence/Beta39.30-Simulator-Portrait.jpg) · [After, landscape](Evidence/Beta39.30-Simulator-Landscape.jpg)

## Not covered

Pencil input, drawing, persistence across a real save, Split View, dark appearance, large text, VoiceOver traversal, performance, signing, archive and TestFlight install. These remain with the device checks in GRI-503 to GRI-506 and the GRI-100 to GRI-300 acceptance criteria.
