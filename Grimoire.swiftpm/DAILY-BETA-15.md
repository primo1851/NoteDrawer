# Daily Beta 15 — whole-stroke compositing

Based on Daily Beta 14. A4 / 300 DPI defaults retained.

Brush Studio > Ink accumulation now has Uniform stroke (maximum of masked stamp coverage) and Glaze stroke (spacing-compensated source-over coverage, capped at the stroke opacity on final compositing). The mask is RGBA16Float; the final layer and exports still use BGRA8Unorm. Existing per-stamp and spacing-compensated modes remain the defaults for existing brushes and imports. New modes are opt-in, and new dabs record stroke identity, mode and opacity. Existing optional fields decode unchanged in the new build. Older builds may fail to decode brushes saved with a new accumulation mode; back up notebooks and brush libraries before updating.

Preview and Metal export share the same render path. Extra GPU pass and memory overhead for new modes (about 69.6 MB per full A4 intermediate mask, excluding final layer and drawable). No exact Procreate mode mapping, wet mixing, full 16-bit layer compositing, or native-device validation is claimed.

Device smoke test: select an imported brush in Brush Studio, set 25% opacity, select Uniform stroke, use calibration strokes; draw overlapping passes within one Pencil contact, lift and draw a second stroke over it. Repeat with Glaze stroke. Check erase, undo/redo, restart, and PNG export. Verify existing notebook appearance using a backup.

Local verification: Linux Swift parser, compiled domain regression suite (including mathematical coverage/opacity reference equations), archive integrity. Metal shaders and iPadOS APIs require device compilation/runtime verification.
