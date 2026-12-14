# Beta 35.1 — Pencil responsiveness hotfix

Based on Beta 35. No storage, brush archive, document or export schema changes. The supplied 8.27-second screen recording demonstrates ink appearing in bursts; it cannot establish physical Pencil-to-pixel latency because the physical tip and input timestamps are not recorded.

Changes:
- Screen-aware Metal preview dimensions for standard page composition, rounded upward into stable zoom buckets, bounded by the existing memory budget. Export remains at the document's selected DPI. Preview resolution updates after fit, zoom gestures and writing viewport changes.
- Incremental confirmed-stamp rendering for active dry per-stamp/spacing-compensated strokes and erasing; predicted stamps render into a separate scratch surface, not the confirmed cache. Provisional starting direction and final taper retain replay behavior. Whole-stroke masks and wet strokes retain their existing paths.
- Reuse already loaded matching brush shape and grain textures instead of decoding them again at first style lookup.
- Page thumbnail refresh is cancellable and deferred until the Pencil is idle. Thumbnail rendering remains synchronous once started; this reduces contention but is not a complete asynchronous thumbnail pipeline.
- Requests 120 FPS for the advanced Metal view; on-demand drawing and device refresh limits still apply.

Verification: 58 platform-independent regression groups passed, including new adaptive-preview tests. Swift source and package parse passed. No iPad SDK or Metal shader runtime available in this environment; no measured latency improvement claimed.

Device test: compare the same imported brush in Beta 35 and 35.1 at fit and zoomed writing sizes. Draw a continuous fast zigzag, short repeated letters, and a long curved stroke. Check that ink follows the cursor during contact, final taper remains correct, predictions leave no marks, and full-resolution PNG still exports at the selected DPI. Repeat with uniform/glaze brushes and smudge separately. Report whether the delay occurs during contact or immediately after lifting. Back up notebooks before installing a separate Playgrounds project.
