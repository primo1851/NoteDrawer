# Beta 33 — interface release candidate, first pass

Baseline: Beta 32.2. Same application identity, document format, and brush rendering algorithms. The following is a source implementation, not an iPadOS-compiled release.

- Full workspace library overlay: adaptive grid/list, search, favorites, open notebooks, folder navigation and assignment, existing import/recovery actions. Covers show the first-page preview; no separate cover editor yet. Favorites and presentation choices are local preferences, not part of the portable backup.
- Compact notebook tabs and page navigation (combined on wide windows), grouped contextual drawing tools, optional page thumbnail rail, floating size/opacity controls, persistent System/Light/Dark appearance and existing horizontal/handedness preferences.
- Compact layer stack with isolated rendered thumbnails for supported content, explicit visibility, drag/drop reorder, existing reorder buttons, duplicate, mask, alpha lock, and collapsible properties. Thumbnails are small proof renders on paper, not transparent checkerboard masks. Vector and group thumbnails use placeholders.
- Brush collection picker, search, favorites, recent-membership filter, source thumbnails and separate edit actions. An imported Procreate brush can be selected via the existing studio initialization pipeline with automatic Use; failures remain visible in Studio. Recent and favorite filters apply to saved native brushes and the currently loaded archive, not all archives simultaneously. Source thumbnails are not newly rendered stroke previews. No brush rendering changes.
- Settings for themes, drawing controls, prediction, wide gamut, pressure, squeeze, scrolling and save. No Xcode project.

## Device smoke test
1. Open existing notebook, check artwork; switch System/Light/Dark in Actions > Settings.
2. Open Library, toggle list/grid, star a notebook, assign it to a folder, search and reopen. Check tab switching and undo history.
3. Import or open an existing brush collection. Tap an imported brush, draw; reopen and check Recent. Star a brush and check Favorites; tap its slider icon to open Studio. Test failure handling on unsupported brushes.
4. Open Layers: check actual thumbnails, visibility, drag between rows, undo, duplicate, mask and alpha lock. Check unsupported layers show placeholders, not fabricated artwork.
5. Toggle page thumbnails; select, add and navigate pages. Test portrait, landscape, narrow window, focus and both slider layouts.
6. Verify previous notebook and brush data survives when using the same storage container. Use portable backup if Playgrounds installs a new container.

Native SwiftUI type checking, Metal execution, touch interactions, performance and exact visual fidelity to the mockups require testing on iPad. Gallery metadata loads synchronously; thumbnail renders are lazy but may still block briefly. Existing brush fidelity and storage reliability limitations remain; no unsupported clipping, sync, or layer-group features were added simply because they appear in mockups.
