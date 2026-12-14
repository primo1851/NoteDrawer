# Beta 34 — combined interaction and drawing refinement
Baseline: 33.2. App identity, notebook schema and existing features retained.

## Device checks
- Tap eraser once to activate; tap again on an advanced raster layer to choose its own brush. Choose a brush, tap outside. Use the round reset in vertical controls to return to a round eraser. PencilKit/basic layers retain their previous eraser behavior. New shaped eraser strokes use an optional Codable field; older app versions may replay them as round.
- Tap smudge once to activate, tap again for its brush library. Brush selections are session-only; size/strength settings persist independently. Paint controls should remain intact after switching tools.
- Use two/three finger taps for undo/redo. Check they do not trigger on scrolling or zooming. Toggle in Settings if gestures conflict.
- Drag sidebar grip; try both orientations and small windows. Check that canvas taps remain available. Pencil hover is a nominal round outline, not exact textured tip.
- Choose Colors > Sample page color and tap the page. This uses a 1024-pixel rendered page preview; it is not the on-screen composite or wide gamut sampler. Check orientation and colors. Recent colors use sRGB hex and persist.
- Set Pencil squeeze to Quick actions. Confirm menu opens and dismisses by tapping outside. This is a compact list, not a radial menu.
- Compare textured brush strokes with predictions on/off. Random stream is seeded per stroke and copied/restored for predictions. Position/pressure predictions may still differ from actual touch input.
- Experimental Limit stabilization lag setting caps spatial lag to 2–12 document points depending on diameter. Disabled by default. Compare fast strokes with setting on/off.

## Verification limitations
Linux platform-independent Swift tests and frontend syntax parsing only. UIKit/SwiftUI type checking, Pencil hover/gestures, Metal shader compilation, latency, fidelity and export visual correctness require iPad testing. Existing brush rendering modes remain approximations. No claim of exact Procreate compatibility. No production storage changes. Backup before upgrade.
