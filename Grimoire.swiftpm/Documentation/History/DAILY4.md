Daily Beta checkpoint 4
- Live size and opacity sidebar controls for paint and PencilKit; advanced brush opacity is multiplied by the imported brush opacity.
- PencilKit uses the selected color for new handwriting. Existing raster layer color is unchanged.
- Compact panels are constrained to available canvas dimensions.
- Stationary grain coordinates use texture dimensions rather than a fixed 128-point period. This is an experimental calibration, not verified Procreate equivalence; older textured strokes may render differently.
- Existing document schema unchanged. Multi-brush raster layers remain pending.
- Linux Swift syntax and core domain regression tests passed; native iPadOS and Metal compilation not performed.
