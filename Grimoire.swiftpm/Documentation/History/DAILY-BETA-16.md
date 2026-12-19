# Daily Beta 16 — integrated paint-quality update

Install as a Swift Playgrounds app project. Back up notebooks before upgrading. New wet operations are optional in the existing Codable artwork record; older readers may silently render these records incorrectly. Existing dry artwork uses the previous stroke settings but now composites in half-float instead of 8-bit, so small visual changes are possible.

- Advanced paint layers use RGBA16Float for cached artwork, active working surfaces, wet pickup, erasing, and coverage masks. Presentation and proof exports convert to BGRA8; the basic renderer and final UIKit/page composite are not 16-bit.
- Wet pickup, deposit, and smudge strength are configurable in Brush Studio. Wet mode samples premultiplied color from the selected layer; it is a native local transport approximation, not a fluid simulation or exact Procreate wet media. Wet mode uses spacing-compensated deposits instead of whole-stroke masks. Smudge deposits no new pigment. Wet/smudge spacing has a two-point minimum to bound the per-dab render work.
- Select an advanced brush layer and tap the hand icon to smudge. Select a brush to change nib/texture; brush selection returns to paint mode. The eraser and Pencil double tap still switch to erase mode. Wet/smudge replay is integrated into the advanced export path.
- Preview budget accounts for half-float textures, reuses scratch for masks and wet pickup, limits one frame in flight per view, bounds the style texture cache to eight pairs per view, and updates an active wet stroke incrementally. Budget is an estimate, not a device memory guarantee; drawable buffering, image decoding, history and export are extra. Full resolution export is preserved (A4 2480 x 3508 at 300 DPI).
- Rusty Nib audit in Verification/RustyNibWetAudit.csv records wet-related parameters from all 128 original archives. Brush Studio includes an explicit opt-in approximate mapping (mix, load, smudge opacity) and optional reference image beside deterministic calibration strokes. Reimport original brushes to populate the additional diagnostics. No original brush images or full brushset are bundled. Visual equivalence is NOT verified.

## Verification
Linux Swift compiled and executed Verification/main.swift with Sources/Core/Domain/*.swift: all 13 groups passed. Swift parser checks on application sources and Package.swift passed. Native iPadOS type checking, Metal compilation, device rendering, memory usage and export accuracy are unverified.

## Device validation
1. Open an existing backup copy. Confirm dry strokes still appear and old notebooks open.
2. Select an advanced brush, paint red and blue overlapping strokes, tap Smudge, drag across the boundary. Check for no new color, transparent edges, undo/redo and reopen.
3. Brush Studio: set wet color pickup >0 and deposit >0; use the brush, paint over contrasting color. Export PNG and compare with the canvas. Check that PNG is 2480 x 3508 for A4 at 300 DPI.
4. Reimport Rusty Nib, select one brush; use Calibration strokes and Reference image to compare against a saved Procreate sample. Adjust size, grain, opacity mode and wet controls. Exact matching still requires reference samples.
5. Stress-test multiple advanced layers, hide/show layers, switch pages, rotate device. Check responsiveness and memory on iPad.
