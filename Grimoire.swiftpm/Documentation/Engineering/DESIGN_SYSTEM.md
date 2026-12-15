# Design system
Visual direction provisionally approved: graphite, warm paper, muted lavender preview accents. All customizable; interface theme independent of paper and ink. Canvas-first, minimal chrome, readable icons with accessibility labels, portrait/landscape and left/right handed layouts.

Library: covers, folders, recent/favorites. Editor: overview, writing, drawing, book; infinite canvas is a page type. Restore last workspace. Writing favors pen presets and scroll; drawing favors brush tools; book favors spread navigation. Focus hides chrome with discoverable exit. Toolbar freely draggable, safe-area aware; size/opacity controls configurable. Layers and thumbnails may dock or float, not both by default. Mockups show optional panels, not mandatory simultaneous clutter.

Components: compact top bar, floating toolbar, layer tree, thumbnail rail/grid, brush library/studio, palette picker, squeeze palette, guide controls, reference window, asset browser, graph/search, version history and theme settings. Asset insertion explicitly offers copy or linked instance. Tracing overlays excluded from export by default (proposed). Theme tokens: surfaces, foreground, accent, borders, spacing, typography, icon style, density; test contrast and touch targets.

## Inspirations
Grimoire learns from four apps. Take behaviour and patterns from them, never their artwork, icons, names or exact layouts, and make no parity claims.

| App | What Grimoire takes from it |
| --- | --- |
| Procreate | Interface for drawing: canvas-first, minimal chrome, brush library and brush studio, colour picker (disc, recent colours, palettes), gestures (two-finger undo, quick shape, eyedropper by hold). |
| GoodNotes | Interface and behaviour for notebooks: library of covers and folders, page thumbnails, paper templates, pen picker with a few favourite pens, lasso, page-level search of handwriting. |
| Obsidian | Features for linking and finding: links and backlinks, outline, quick switcher, full search, keyboard-first commands, everything stays as local files. |
| Krita | Features for painting: brush engine depth (presets, pressure curves, blending, smudge), layer groups, masks, blend modes, brush import (.kpp, .bundle). |

When designing a screen, check which of these owns that kind of work and follow its expectations first.
