# Grimoire Daily Beta 22 — complete Swift Playgrounds project

Open Grimoire.swiftpm in Swift Playgrounds on iPad. This is the complete Beta 21 application with the next native brush input engine integrated. No external libraries or Krita source are bundled; the original user-supplied brush archive is not redistributed.

## Changes
- Separate sensor conditioning (`BrushSensors`) from distance-based stamp placement (`BrushSampling`).
- Integrate continuously varying stamp spacing along a segment, retaining fractional phase across input samples. The same sampler is used for generated calibration strokes.
- Independent pressure and velocity smoothing, with defaults of 6 and 18 ms respectively. Position stabilization is unchanged.
- Retain contact pressure when a terminal Pencil event reports zero, and fill substantial terminal spacing gaps on dry paint when the final event moves the stroke.
- Brush Studio: Adaptive stroke engine toggle and independent sensor time constants. Disable the toggle for the previous input path. Save a copy to retain settings and use the brush to apply them to the canvas.
- Existing advanced artwork replays stored dabs and is not resampled. Optional brush fields preserve decoding of previous brush definitions. New strokes default to adaptive input.

## Quick test
1. Back up notebooks, then open/run the project in Playgrounds. If the new project has a new sandbox, import your own brushset once.
2. Select a Rusty Nib brush; draw slowly and quickly with increasing and decreasing pressure on the same page.
3. In Brush Studio compare calibration strokes with adaptive input on/off; test pressure smoothing at 0, 6 and 15 ms. Save a copy and use it to test on a page.
4. Verify page navigation, layer selection, erasing, undo/redo and reopen persistence.

## Verification and limits
19 Foundation regression groups passed under Linux Swift, including segment subdivision invariance and filter time subdivision invariance. All Swift files and Package.swift passed frontend syntax parsing. ZIP integrity checked. UIKit, SwiftUI and Metal are unavailable here, so the native application has not been compiled or executed on iPad. This does not establish Procreate equivalence. The new engine improves sensor handling and adaptive spacing; texture and pigment algorithms are unchanged. Continuous page scrolling, PDF annotation and native Krita imports are not implemented in this release. Existing imported sets are retained only when the app container is preserved.
