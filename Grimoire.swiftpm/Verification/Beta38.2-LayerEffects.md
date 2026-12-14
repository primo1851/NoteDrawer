# Beta 38.2 — Layer effects

Baseline: the complete Beta 38.1 Swift Playgrounds application. Bundle build 61. No existing brush or notebook payload is converted on migration. Optional layer fields are additive. Older versions may ignore the new effects; do not use them to edit notebooks saved with effects.

## Implementation
- Seventeen blend modes in layer properties, using Core Graphics transparency groups for export and settled preview. Nested groups are isolated. Add uses plus-lighter in the Core Graphics path. Color-managed equivalence with the experimental GPU path needs testing.
- Clipping chains use the nearest preceding non-clipped sibling's rendered alpha, including its opacity, transforms and masks. Missing or hidden bases show no clipped content. Grouping requires entire clipping chains; reordering can intentionally change the base.
- Vector masks are normalized editable rectangles/ellipses, applied as paths in Core Graphics and Core Animation. They combine with existing raster masks. Supported SVG exports retain clipPath geometry; arbitrary Bézier masks and SVG reimport of clipPath are not supported yet.
- Explicit flatten to image operates on a single layer or group, renders transparent page-sized local artwork at page DPI, crops to local page bounds, bakes its masks/internal composition, and preserves outer transform, opacity, blend and clipping metadata. It requires confirmation. Undo restores the original. This is not an implicit vector conversion; the flattened layer is an image, not a directly paintable raster layer. Precision and appearance of flattening need native testing.
- Shared Core Graphics renderer used for settled preview and PNG/PDF export; effects preview is bounded to 1024–2048 pixels on its longest side, deferred until Pencil idle. Native views provide immediate input during strokes/transforms; on unsupported stacks the effects temporarily differ while drawing. The fallback rendering is synchronous on the main actor once idle, so it may still stall on complex pages. Existing normal-stack drawing path is unchanged.
- Experimental live linear Display P3 Metal path adds ping-pong blend/clipping shader for eligible flat stacks with a selected advanced raster brush and wide preview enabled. Masks, nonidentity transforms, groups, custom paper, basic raster layers and active vector writing are not eligible. Allocation budget accounts for extra surface. GPU and standard Core Graphics color spaces differ; exact parity is unverified. No full live GPU compositor for arbitrary stacks yet.
- SVG exports reject unsupported alpha clipping, raster masks and blend modes rather than silently flattening. PDF native vector retention needs device verification.

## Native device acceptance (not executed here)
1. Create red base/vector shape, blue upper stroke; compare Normal, Multiply, Screen and other modes with PNG/PDF. Check opacity and nested group effects.
2. Clip two layers to a partially transparent base; move, hide and delete base. Confirm hidden/missing base hides clipped artwork and chains respect group boundaries.
3. Add rectangle/ellipse vector mask, change four dimensions, combine with painted mask. Zoom, transform, export SVG, inspect clipping, reopen notebook.
4. Flatten a group containing vector and raster content; check transparency, position, masks and outer properties. Undo/redo; reopen saved notebook.
5. Draw continuously in ordinary vector and dry textured layers; enable wide preview on an eligible flat stack with effects, check latency and Metal errors. Test fallback on nested groups and active vector layers. Compare high-precision exports and GPU preview. Confirm no accidental vector rasterization.
6. Test portrait, landscape, compact window and full page exports. Review actual render time/memory with large pages.

Linux verification is platform-independent domain code only. Swift parse checks syntax, not Apple SDK type-checking. Metal shader compilation, UIKit rendering and native performance cannot be validated here.
