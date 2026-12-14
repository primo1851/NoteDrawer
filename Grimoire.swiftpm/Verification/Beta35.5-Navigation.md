# Beta 35.5 — Navigation and panel placement

Baseline: Beta 35.4. Same bundle identifier, storage paths, document format and rendering sources.

- Replace the oversized system Actions menu with three icon-led, translucent, left-anchored categories: Notebook, View, Knowledge. At widths below 440 points, one Actions icon opens the same panel with all three category tabs. Export and backup options are grouped in expandable sections; drawing preferences remain available in Settings.
- Left toolbar Pages, Transform and Lasso use the left edge. Right painting tools retain the right edge. The page-count button in the right navigation strip retains its right anchor. The persistent thumbnail rail moves to the left. Sidebar insertion opens layer details on the sidebar's configured side.
- Squeeze and subsequent browsing panels retain the existing hover anchor and clamp to the available viewport. No changes to the Pencil or renderer paths.
- Browsing panels consume outside taps; transformation controls still permit canvas input. Full-screen editors and system pickers remain modal.

References: Goodnotes Improved User Interface and Use the Sidebar to navigate your document; Procreate Interface and Actions Interface handbook. Layout is original, using these apps' navigation and action grouping conventions.

Verification: platform-independent Swift regression suite plus source syntax and archive integrity. Native iPadOS type checking, rendering and actual touch behavior are not validated in this environment. Test all categories, compact layouts, page rail plus drawing sidebar, and squeeze-to-panel transitions on device.
