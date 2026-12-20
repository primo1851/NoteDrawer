# Backlog

> **Status, 20 December 2026: historical.** The work listed here is done or was replaced by the epics in [Development-Roadmap.md](Development-Roadmap.md). Open work is tracked on the [KAN board](https://primodevtest.atlassian.net/jira/software/projects/KAN/boards/1). Nothing below is pending unless the board says so.

The stories below were the original milestone plan. They are kept for traceability; the old CSV tracker is in [Archive/BACKLOG.csv](Archive/BACKLOG.csv).

| ID | Story | Acceptance criteria |
|---|---|---|
| P01 | Viewport spike | Simultaneous pan/zoom/rotate; centroid stable; no ink from fingers |
| P02 | Metal spike | Pressure textured stroke, measured frame timing |
| P03 | Pencil spike | Record supported hover/squeeze/roll/double-tap behavior on device |
| P04 | Hybrid spike | Raster/vector/ink composite and independent editing |
| P05 | Brush import spike | Inspect lawful sample, map supported fields, report fidelity gaps |
| P06 | Recovery spike | Interrupt save, reopen last valid state, restore checkpoint |
| M1 | Document core | Mixed pages round-trip; IDs survive reorder; journal recovery |
| M2 | Canvas | Fixed/infinite/spread transforms, fit and scroll without jumps |
| M3 | UI | Library, covers, themes, adaptive movable tools, dock/floating panels, focus and restore workspace |
| M4 | Art | Brush Studio, stabilization, smudge, erasers, masks/groups/blends/alpha lock, selection/transform |
| M5 | Writing | Recognition both modes, conversion, PDF, zoom window, Pencil controls |
| M6 | Geometry | QuickShape, ruler/compass/protractor, symmetry, perspective, isometric, curves, snapping and physical scale |
| M7 | Knowledge | Search, tags/backlinks, object links, graph, copy/linked assets, references and palettes |
| M8 | Export | PDF/SVG/stencil export with explicit raster handling; brush compatibility report |
| M9 | Quality | Performance, accessibility, migration, offline and recovery tests pass |

Expand each story into detailed acceptance cases before coding. Track blockers and evidence in ADRs.

M4 Beta 38.3 adds layer reparenting through the Layers panel. Device acceptance covers moves between nested groups, sibling drag ordering, clipping rejection and undo/redo. Grouped pixel selection and full live effects composition remain open.

Beta 38.4 adds curve-aware lasso, physical SVG import, grouped pixel selection, clipping-chain moves, optional automatic writing advancement and handwriting indexing, and a floating reference. See the build's verification notes for the pending device checks and roadmap work.

Integrated Beta 39 adds interactive precision, editable spreads with page-local cross-gutter fragments, paper and cover reuse, object links and linked instances. Export validation, revision ancestry and a drawing calibration fixture are included. Swift compilation, brush compatibility measurements, native export and recovery acceptance, and 1.0 device gates are pending. See Verification/Beta39-Integrated.md.

Build 65 passes 109 Swift domain regression groups and Swift source parsing on Linux. It adds whole-stroke erase for new cross-gutter ink, compact drawing controls and protection for vector clipping bases. The native release gate remains open. See Verification/Beta39.1-ReleaseCandidate.md.

Build 66 fixes three ambiguous UIKit point conversions identified during iPad testing of build 65. Native build verification is pending.

Build 67 simplifies Metal brush texture loading and removes an unreachable switch case from export rendering. The Playgrounds error list did not show a source line for the parsing errors. Native verification is pending.

Build 69 separates the SwiftUI canvas bridge from the UIKit drawing surface after Playgrounds continued reporting parser errors on valid callback declarations. Native verification remains pending.

Build 70 makes the vector ink handoff atomic at Pencil lift. The device recording from build 69 showed the newest stroke fading for about 0.2 seconds. Device verification of build 70 remains pending.

Build 71 reveals newly imported brush collections and preserves grain strength for legacy Procreate archives with no saved depth. Device validation includes confirming the Files picker opens, import from a filtered library, and matching-size strokes from Rusty Nib Inkers.

Build 72 adds compatibility for both Sketch V2 Krita bundles. The archive checks found all 16 presets and their referenced resources in each bundle. Device acceptance covers the Files picker, graphite rendering, tilt response, shaped erasing, smudging and notebook reopen. See Verification/Beta39.8-KritaBundles.md.

Build 73 adds persistent Write and Draw toolbars, compact notebook navigation and more readable Brushes, Layers and Pages panels. Native layout and Pencil validation remain open. See Verification/Beta39.9-Workspace.md.

Build 74 makes imported brushes available in Write and Writing Zoom. A dedicated brush handwriting layer stores the active brush and width. Device validation covers Pencil input, texture, auto-advance and editor reopen. See Verification/Beta39.10-WritingBrushes.md.

Build 75 addresses the Swift Playgrounds type-checking timeout reported in build 74. Device acceptance starts with compiling and launching the new project, then opening Write, Writing Zoom and the Brush Library. Verify notebook switching, import and export after launching.

Build 77 adds writing presets, bookmark filtering, page creation from templates, and docked Layers. Device checks include editing with a pinned preset in Write and Writing Zoom, restoring a portable backup, and opening Pages and Layers in portrait and Split View.

Build 78 adds rendered pressure swatches for imported and saved textured brushes. Device checks compare Rusty Nib and Sketch V2 swatches with fresh canvas strokes and verify browsing responsiveness.

Build 79 adds the experimental live masks and clipping switch. Validate with a top-level textured brush clipped to a masked group, compare with PNG and PDF, and record responsiveness and peak memory before enabling broader cases.

## Integrated Beta 39.16

The interface pass adds illustrated covers, visual paper selection, adaptive notebook and library navigation, five themed settings categories, a tabbed color panel, and import and export format sheets. Native acceptance remains open for Split View, VoiceOver, Pencil tool selection, and the Files handoffs. PDF page ranges and PNG resolution are configured per export. Recently Deleted and backup conflict options remain design proposals.

Build 81 fixes the illustrated-cover compiler error reported in Swift Playgrounds. Device acceptance should open the project and select a built-in cover from both the new notebook sheet and the existing notebook's cover menu.

Build 82 implements Recently Deleted and notebook conflict choices during backup import. Device acceptance covers library recovery, Files import, Apple Pencil behavior, and rendered output in Swift Playgrounds.

Build 83 brings folder navigation into the notebook shelf, combines tabs and navigation on wide screens, and adds selected brush cards and a trailing page strip. Device acceptance covers narrow Split View, page navigation with Layers docked, and brush selection in both appearance modes.

Build 84 adds connected-region fill with a threshold, adjustable light-touch grain contrast, and exposure, saturation, blur and sharpen controls on independent image layers. Verify region alignment at page DPI, transformed layers, preview versus export, undo and memory on iPad. Validate Rusty Nib and Sketch V2 using fresh strokes before judging brush fidelity.

Build 85 exposes Page only from More. On iPad verify full-window writing, exit with a stationary two-finger hold or VoiceOver escape, and return to the previous layout from single-page, spread, continuous, precision, and writing zoom views.

Build 86 adds editable calligraphy ruling and direct pen activation in Write. Device checks cover the guide preview, strokes in Page only, new-page inheritance, narrow Split View, and export without the writing overlay.

Build 87 adds finger double-tap width fitting in single-page and Page only views. Device acceptance covers rotation, tapping near page edges, Pencil double-tap, finger undo, and the two-finger Page only exit.

Integrated Beta 39.23 (build 88) implements the manuscript writing and organization stories. The story-by-story acceptance queue is in [Manuscript Kanban](Manuscript-Kanban.md). Device acceptance and native signing are pending.

## Beta 39.24

W2 device acceptance now includes Textura, Uncial and Carolingian minuscule practice guides in the writing workspace. See Manuscript-Kanban.md for the current notebook backlog.
