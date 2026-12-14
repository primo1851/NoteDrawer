# Beta 38.1 — Professional layers checkpoint
Baseline: Grimoire-DailyBeta-37.3.zip. Bundle ID and document schema unchanged.

- Recursive model and canvas for nested groups; group creation, contiguous sibling selection, child creation, same-parent reordering, recursive edits/deletion, duplication, group opacity/transform and masks. Ungroup only neutral groups to preserve appearance.
- Session-only isolation; original document and exported visibility are not changed.
- Merge down two adjacent compatible vector ink or SVG layers, retaining geometry and IDs. Reject masked, transformed, invisible, translucent, mixed-type or non-normal layers rather than flattening.
- Recursive ProofExport rendering, nested SVG group serialization for existing type-specific SVG exports, group thumbnails, and recognition filtering/rendering.
- Existing advanced raster and vector input paths retained; grouped pages use the UIKit hierarchy rather than the experimental flat Metal compositor.

Verification: 90 platform-independent PASS groups in Beta38.1-results.txt; source/package frontend parse. Native SwiftUI/UIKit/Metal compilation and visual/latency testing unavailable in Linux. Native group opacity, masks, drawing and export parity must be verified on iPad. Cross-parent drag, clipping masks, functional blend modes, full hybrid Metal composition, vector masks and explicit flattening not yet implemented. Grouped pixel lasso intentionally unavailable; vector stroke lasso retained. Grouped content may not be readable/rendered by older releases; back up before updating. Existing separate SVG exports only include the selected representation; masks/non-normal blends are rejected. Do not treat this as a finished release candidate.
