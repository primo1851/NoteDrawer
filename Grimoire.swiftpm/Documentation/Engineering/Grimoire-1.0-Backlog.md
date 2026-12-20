# Grimoire 1.0 · Feature completion and release backlog

> **Status, 20 December 2026: historical.** The work listed here is done or was replaced by the epics in [Development-Roadmap.md](Development-Roadmap.md). Open work is tracked on the [KAN board](https://primodevtest.atlassian.net/jira/software/projects/KAN/boards/1). Nothing below is pending unless the board says so.


**Goal.** Ship an offline-first iPad notebook that can replace a daily writing notebook, accommodate serious drawing on the same page, organize linked knowledge, and preserve work through crashes, backups, and updates.

**Baseline.** Beta 39.28, build 93, is the latest packaged baseline recorded here. Its 124 automated regression groups, source parsing, and archive integrity passed. Beta 39.30, build 96, compiles with the Apple SDK in CI and passes an iPad simulator launch test; see the [native build record](../../Verification/Beta39.30-NativeBuild.md). Signed builds, behavior on the supported iPads, and performance measurements still require evidence. Earlier prototype results establish feasibility for their own builds. [Product requirements](PRODUCT.md) · [Notebook Kanban](Manuscript-Kanban.md) · [Existing verification targets](VERIFICATION.md)

**Scope.** Cover the approved Grimoire features and the agreed notebook-first interface. Goodnotes informs page navigation and writing flow, Procreate informs immediate tool access and Pencil feedback, Krita informs brush controls and interoperability, and Obsidian informs links and return navigation. Animation, 3D, time-lapse, cloud sync, handwriting reflow, and AI assistance remain deferred. Audio and flashcards remain outside the agreed product scope. Independent brush implementations need format- and feature-level compatibility evidence.

## Delivery and issue workflow

Launch the initial standalone beta through GRI-500 using the packaged build 93 app sources. Then use TestFlight to deliver the interface epics and run E4, keeping all existing ticket IDs. Use later TestFlight builds to finish and verify the approved 1.0 features. EPIC numbers identify work areas. The milestone table determines order. Apply the [technical acceptance criteria and reference workflows](Technical-Acceptance.md) when refining each issue.

| Milestone | Work | Exit evidence |
|---|---|---|
| Standalone beta | GRI-500 and GRI-404 | Xcode build, notebook transfer, first TestFlight install, second build updates in place. |
| Interface checkpoints | GRI-100 to GRI-300 | One workspace, visible color, unified tools, predictable pages. Deliver accepted checkpoints through TestFlight. |
| Interface freeze | GRI-400 | E4 passes on the exact native build and the source revision is recorded. |
| Product completion | GRI-600 to GRI-1000 | Approved capabilities have a proven entry point, saved state where applicable, and iPad workflow evidence. Group fixes into TestFlight checkpoints by milestone. |
| 1.0 hardening and release | GRI-1100 and GRI-1200 | Measured budgets, recovery and upgrade evidence, repeatable release build, and release sign-off. Establish the benchmark baseline as soon as a native build is available. |

Use the same **Backlog → Ready → In progress → Review → Verify on iPad → Done** workflow and limit of two active stories from the interface backlog. Pick by dependency and user impact. Before implementation, the issue records the exact gap, named owner, fixture, acceptance evidence, and target milestone. Reuse existing code and verify it first where the baseline already has an entry point. A defect found during a check gets its own linked issue with build, severity, and reproduction. P0 gates release. P1 is in scope until the product owner explicitly changes the scope. Record candidate IDs, test results, device evidence, and deferred defects with each build. [Unified workspace backlog](Unified-Workspace-Backlog.md)

## Baseline coverage

These are source and release-note observations. Each linked epic owns the functional audit and remaining work.

| Capability | Baseline coverage | Remaining proof or gap | Epic |
|---|---|---|---|
| Library, folders, covers, tabs, sections, and templates | Existing library and page setup UI | Resume the last passage across launch, verify notebook operations and long-library behavior | GRI-600 |
| Single, continuous, spread, and infinite canvas | Existing layout and canvas paths | Audit sparse pages, cross-gutter editing, hit testing, and layout restoration | GRI-600 |
| Guides, nib presets, Writing Zoom, and handwriting recognition | Existing editors and indexing paths | Verify end-to-end correction, search, layout behavior, and saved setup inheritance | GRI-700 |
| Pencil and geometric tools | Gesture, hover, and precision source exists | Validate hardware-specific controls and complete any missing geometry paths | GRI-700 |
| Brush formats and stroke rendering | Procreate and Krita importer paths, native brush definitions, vector and textured rendering | Measure the user’s brushes and surface unsupported properties | GRI-800 |
| Layers, masks, adjustments, and selection | Existing domain and editor paths | Verify edge cases in editable content, grouped rendering, and export | GRI-800 |
| Search, links, graph, palettes, and reusable assets | Index, connections, and asset paths exist | Verify large-library performance, stable references, and copy versus linked instances | GRI-900 |
| References, PDF, SVG, PNG, and stencil | Reference and export paths exist | Verify physical scale, vector/raster boundaries, and viewer interoperability | GRI-1000 |
| Storage, migration, and recovery | Package, backup, history, and automated recovery coverage | Verify interruption and low-storage behavior, Playgrounds transfer, and native upgrades | GRI-1100 |
| Performance, accessibility, and shipping | Existing guidance and diagnostics | Profile the native build, set budgets, prove accessibility, and prepare release operations | GRI-1100 and GRI-1200 |

## GRI-600 · Notebook, library, and canvas

### GRI-601 · Complete Library and resume workflow
**Story · P0 · Depends on GRI-500**

Audit creation, import, duplicate, rename, move, favorites, recents, tabs, folders, covers, trash and recovery. Finish last-passage restoration across app relaunch where the current beta only preserves position in-session. Use stable notebook and page IDs and a safe fallback if a page was removed.

**Accept when** a user can leave a zoomed passage, work in another notebook, relaunch, and continue at that passage. Confirm the moved or deleted states, independent copies, and access in compact layout.

**Source audit, 14 December 2026 (build 97).** Present in Beta 39.30: creation with paper and cover, PDF and backup import, folders, favorites, recents, open-notebook tabs (six maximum), covers, Recently Deleted with restore, recovery of a separate copy, and a compact filter menu below 680 points. Added:

- **Last passage across relaunch.** Zoomed passages are stored per notebook by stable notebook and page IDs (`PassageMemory`, at most 200 notebooks) when the viewport settles, the app leaves the foreground, or another notebook opens; a fitted page clears the entry. At launch the passage is restored only if its page is still the notebook's current page, otherwise the page opens fitted. Ink color and the pen, eraser or smudge tool also resume.
- **Duplicate** and **Rename** in each notebook's actions. A duplicate is an independent copy written to the Library without opening a tab: new identity, internal links remapped to its own pages, fresh revision history, the source's folder, and names that skip existing ones (`Botany copy`, `Botany copy 2`). Rename works for open, cached and closed notebooks and saves a new revision.

Evidence: domain harness `passageMemoryTest`, `toolResumeTest`, `notebookCopyTest`; simulator `test601_PassageResumesAfterRelaunch` (a double-tap zoom changed 19.2% of the page and relaunch reproduced it with 0.0% difference; after returning to fit, relaunch opened fitted), `test601_EraserResumesAfterRelaunch`, `test105_PickSwatchUpdatesInk`, and `test601_LibraryRenamesAndDuplicates` (rename, duplicate, relaunch, then trash only the copy). CI run 49380189571, commit 674228a. Leaving a passage for another notebook and resuming after relaunch on a device, and the compact layout, remain iPad checks.

### GRI-602 · Finish page organization, paper, and presets
**Story · P0 · Depends on GRI-500 · Reuses GRI-301 and GRI-302**

Verify real page creation, sections, outline, thumbnails, reorder, duplicate, bookmarks, paper templates, background textures, and named setups. Preserve notebook page sequence for page turns and export unless the user deliberately reorders it. Keep texture and background controls easy to find.

**Accept when** three pages with different paper and setup choices survive reorder, undo, section moves, save and reopen, and a backup round trip. Cover the inherited setup and an explicitly chosen template.

**Source audit, 14 December 2026 (build 97).** Every Add page entry point (toolbar, page menu, thumbnail rail, Page only, empty-notebook prompt, paper templates) goes through one path. Its paper rules now live in the domain (`DomainDocument.newPage(following:layers:template:image:)`): the previous page's paper and section, then the notebook's default setup and its nib, then an explicit template. Section moves regroup pages without changing the notebook sequence, and removing a section unfiles its pages in place. Gap fixed: **Duplicate page** added the copy at the end of the notebook; it now lands right after the original (`DomainCommand.insertPage`), with new layer and stroke IDs and without a second bookmark. Covered by `pageOrganizationTest` in the domain harness (four pages with inherited, setup and template paper through reorder, undo, redo, section moves, duplicate, save, reopen and a backup round trip). Thumbnails, reorder by drag and texture controls still need iPad checks.

### GRI-603 · Complete layout, canvas, and viewport
**Story · P0 · Depends on GRI-602 · Reuses GRI-303**

Audit fixed and infinite pages, single page, continuous scrolling, spread, pinch and double-tap fit, free pan/zoom/rotation, and Page only. Verify swipe turns, per-page resume, and editable cross-gutter marks. Match hit testing across viewport and page transforms.

**Accept when** a mixed notebook reopens in the chosen layout, a gesture targets the correct page, a cross-gutter mark can be edited and undone, and a large sparse page remains usable within the measured memory budget. Page-only escape works with touch and VoiceOver.

## GRI-700 · Writing, Pencil, and precision

### GRI-701 · Finish medieval calligraphy and Writing Zoom
**Story · P0 · Depends on GRI-602 · Reuses GRI-201 through GRI-204**

Audit Textura, Uncial, and Carolingian guide proportions and their editable dimensions, guide pinning, saved nib and paper setups, and tilted or rotating imported nibs. Verify Writing Zoom, auto-advance, undo, and transitions to regular page view. Keep visibility preferences distinct from guide geometry used in export.

**Accept when** a writer completes two pages with an imported nib and a custom guide, then reopens and exports with guides on and off. Inspect marks and guide alignment at normal and zoomed scales.

**Source audit, 14 December 2026 (build 97).** Textura (5/2/2), Uncial (4/1/1) and Carolingian (4/3/3) start from x-height, ascender and descender in nib widths, with every dimension editable and validated. Guides travel with the page and its saved setups, Pin guides is an interface preference (GRI-301), and Writing Zoom auto-advance and next-line are covered by the harness. Export draws guides from the page geometry whether or not they are shown on screen, only when *Include calligraphy guides* is on. Guide geometry moved from the canvas into the domain (`CalligraphyRuling.segments`) so the canvas and PDF and PNG export share one tested definition; `guideGeometryTest` checks each hand's line count, first baseline, pitch, margins, slant direction, visibility independence and that invalid or too-small pages draw nothing. Imported and rotating nibs, two written pages, and visual guide alignment at zoom need iPad checks.

### GRI-702 · Complete offline handwriting recognition and conversion
**Story · P1 · Depends on GRI-601**

Audit manual and automatic recognition, language settings, search indexing, correction, and editable text insertion. Complete missing actions through the existing recognition and text paths. Preserve the original ink when inserting recognized text. Schedule indexing around writing and provide a useful unsupported-language or no-result state.

**Accept when** handwriting from the test languages can be recognized, corrected, searched, and inserted offline, and rapid page edits cannot publish stale results into a different page.

**Source audit, 14 December 2026 (build 97).** On-device Vision recognition in English, Portuguese or both, per page or for the whole notebook, with cancel; automatic indexing waits until the Pencil is idle and only for the open page. Every result is saved against a fingerprint of the page's handwriting artwork (names, paper, tags and links excluded) and re-checked after recognition, so an edit or page change discards it instead of publishing stale text; search uses a record only while the fingerprint still matches (`searchCorpusTest`). Corrections save to the index; *Add as editable text layer* keeps the original ink. Empty pages, unsupported languages and render failures have their own messages. Gap fixed: opening another notebook during *Index all pages* counted every remaining page as failed; the batch now stops and says why, and a removed page counts as skipped. Recognition quality per language needs device samples.

### GRI-703 · Validate Apple Pencil and touch controls
**Story · P0 · Depends on GRI-603 and GRI-701**

Verify pressure, tilt, stabilization, predictive preview, touch arbitration, palm rejection, double-tap, squeeze, hover footprint, barrel roll, supported haptics, and gesture preferences. Document behavior on hardware without each sensor.

**Accept when** Pencil Pro, an older supported Pencil, and finger navigation each behave as their capability allows. On a supported Pencil, the preview follows the tip and aligns with the first mark against light and dark paper while zoomed and rotated. Gesture actions produce no stray ink.

**Progress, 15 December 2026.** Settings › About › **Apple Pencil check** is a scratch pad that records what this iPad's Pencil reports and lists it as a checklist (`PencilCapabilityReport`). It covers pressure range, tilt range and directions, barrel roll, predicted-ink gap, hover heights, double-tap, squeeze, and finger touches leaving no ink. A missing sensor shows as not applicable with the hardware it needs, rather than as a failure, and the pad switches between light and dark paper. **Copy results** adds the device summary. Covered by `pencilCapabilityTest`. Remaining: runs with Apple Pencil Pro, an older Pencil and fingers; preview alignment while zoomed and rotated, and stabilization, in the notebook itself.

### GRI-704 · Complete precision and measured drawing
**Story · P1 · Depends on GRI-603**

Audit QuickShape, ruler, compass, protractor, editable curves, grids, snapping, perspective, symmetry, isometric guides, and physical units against the approved precision workflows. Implement missing entry points or operations through existing geometry and command paths.

**Accept when** the calibration fixture can be constructed, adjusted, undone, reopened, and exported. Measure a known reference dimension in the exported file using a specified unit and tolerance.

**Source audit, 14 December 2026 (build 97).** Interactive precision mode offers QuickShape (line, rectangle and ellipse recognition), ruler, compass, protractor (5° steps from the guide angle), symmetry, two-point perspective and isometric guides, with a movable anchor and optional snapping to the paper spacing; each guided stroke is one undoable page edit and reports its length and angle in millimetres. Notebook tools insert a measured line or circle by length (mm) and angle as an editable geometry layer, exported at physical size by *Export geometry SVG*. Measured insertion moved into the domain (`DomainLayer.measured`, `setMeasured`, `PhysicalLength`), and the geometry inspector now shows millimetres beside points. `calibrationFixtureTest` builds a 100 mm line at 30° and a 40 mm circle, adjusts them to 50 mm and 25 mm, undoes and redoes, saves and reopens, then reads both dimensions back from the exported SVG in millimetres within 0.01 mm. Not present: editable Bézier curves (geometry is line, rectangle, triangle and ellipse) and grids as a precision tool (grid paper is a paper style). Guide feel under the Pencil needs iPad checks.

## GRI-800 · Brushes, painting, and layers

### GRI-801 · Finish brush imports and compatibility reporting
**Story · P0 · Depends on GRI-500**

Cover Grimoire-native, Procreate brush and brush-set imports, and supported Krita preset and bundle inputs. Verify collection naming, shape and grain assets, pressure/tilt/roll mappings, favorites, recents, and serialized brush definitions. Show an import result for skipped or partially mapped settings and handle malformed, duplicate, incomplete, or large imports.

**Accept when** the supported Rusty Nib and Sketch V2 samples can be imported and used in the same workspace. The app reports unsupported properties, retains available assets after reopen, and keeps working after a failed import.

### GRI-802 · Finish stroke fidelity and Brush Studio
**Story · P0 · Depends on GRI-801 and GRI-703**

Compare live, replayed, reopened, and exported strokes. Audit nib shape, grain attachment, pressure curves, speed and tilt response, taper, spacing, opacity accumulation, wet mixing, smudge, and shaped erasers. Use repeatable input fixtures and device comparisons to prioritize fixes. Verify the inspector preview and persistence of edited or duplicated brushes.

**Accept when** supported brushes behave consistently across writing and drawing and the reference sample differences are recorded. A saved edit to one brush leaves unrelated presets and prior strokes intact.

### GRI-803 · Complete layer and selection editing
**Story · P1 · Depends on GRI-603 and GRI-802**

Verify hybrid raster, vector, ink, image, and text layers. Cover groups, masks, clipping, alpha lock, visibility, opacity, blend modes, layer transforms, lasso, reference fill, adjustment previews, duplication, merge, and explicit flattening. Audit undo and redo around grouped or destructive actions.

**Accept when** a layered fixture can be edited, merged where supported, saved, restored, and exported. Preview and export agree within the fixture tolerance. Failed operations leave the prior revision usable.

**Source audit, 14 December 2026 (build 97).** Layers cover raster, vector ink, native vector, image, text, geometry and nested groups, with visibility, opacity, 17 blend modes, transforms, PNG and vector masks, clipping chains, alpha lock, solo, reorder and moves into and out of groups that keep clipping chains intact. Duplicate gives new layer and stroke IDs and detaches linked assets; merge down joins two neutral layers of the same vector type and keeps stroke IDs and order; flattening is an explicit, separate action. Every edit is one `replacePage` command, so undo and redo restore whole states. Existing harness tests cover each operation alone; `layeredFixtureTest` now chains them: duplicate, merge, a refused merge of a masked layer (page and revision unchanged), group with opacity, undo and redo, save, portable backup and restore, and an identical vector SVG from the restored notebook. The Ungroup refusal now names every condition it checks. Preview against export is a rendering comparison that needs the iPad or simulator.

## GRI-900 · Connected knowledge and reuse

### GRI-901 · Complete offline search and indexing
**Story · P0 · Depends on GRI-601 and GRI-702**

Cover notebook titles, handwriting text, typed content, tags, and relevant metadata across notebooks. Verify index rebuild after restore, revision changes, or corrupted index state. Bound background work and cancel stale queries.

**Accept when** known results appear after edit, rename, delete, and restore. The corpus can rebuild offline and handwriting stays responsive during index work. Opening a result navigates to the correct page.

**Source audit, 14 December 2026 (build 97).** Search notebooks covers notebook titles, page names, tags, object-link titles, typed text layers, layer names and saved handwriting recognition, across all notebooks or the current one, case- and accent-insensitively. The corpus is derived data rebuilt offline on a background task each time search opens, so there is no persistent index to corrupt; handwriting records are used only while the page artwork still matches. The rebuild moved from the view into the domain (`SearchCorpus.build`) and is covered by `searchCorpusTest`: unsaved edits in the open notebook, rename, edited handwriting going stale, trash and restore, and an unreadable notebook reported without hiding the rest. An unused single-notebook search view was removed. Responsiveness during index work and result navigation need iPad checks.

### GRI-902 · Finish links, backlinks, and graph
**Story · P1 · Depends on GRI-601 and GRI-603 · Reuses GRI-302**

Verify notebook, page, and object links, backlinks, graph navigation, and return to a passage. Define behavior for deleted targets, restored revisions, duplicated notebooks, and missing linked assets. Preserve stable IDs and expose actionable missing-target state.

**Accept when** a link survives rename and reordering, backlinks resolve, graph navigation opens its target, and return restores the correct passage. Test removal and restore of a target and copying notebooks with shared links.

**Source audit, 14 December 2026 (build 97).** Links store notebook and page IDs, so rename and reorder cannot break them; following and returning is covered by `test302_FollowLinkThenReturn`. Duplicating a notebook (GRI-601) remaps links between its own pages to the copy and keeps links to other notebooks, and links from other notebooks keep pointing at the original (`notebookCopyTest`). Gap fixed: an unopenable link only read "Unavailable page". Outgoing links now say whether the page was removed, the notebook is in Recently Deleted (with **Restore notebook** in place), or the notebook is not in this library (`LinkTargetState`, covered by `linkTargetStateTest`, including a real trash and restore). Connections also reads other open notebooks' unsaved edits instead of their last saved version. Graph layout and object-link navigation need iPad checks.

### GRI-903 · Complete reusable assets, references, and palettes
**Story · P1 · Depends on GRI-803 and GRI-902**

Audit floating references, tracing overlays, image layers, symbol or asset insertion, independent copies, linked instances, and notebook palettes. Make the copy and linked-instance actions and their update behavior clear. Verify asset identity through package export and restore.

**Accept when** a source asset, editable copy, and linked instance display the intended update behavior. Import or restore them on a separate install and confirm missing assets are recoverable or accurately reported.

**Source audit, 14 December 2026 (build 97).** Reusable assets save a selected layer (not groups) to a library of up to 100; each inserts as an independent copy (new layer and stroke IDs, no link) or a linked instance whose artwork follows the master while keeping its own transform and stable object IDs. *Update master from selected layer* pushes changes to every open instance; *Make independent* breaks the link; linked layers cannot be painted or flattened until made independent. Floating references and tracing overlays are page settings excluded from export; saved paper templates share the asset library. Backups carry the library and restore merges it by asset ID. Gap fixed: a linked layer whose master was deleted, or whose notebook came from another install without it, still read "Linked asset" and silently stopped updating. The layer now reads *Linked asset missing* with an explanation and **Restore asset from this layer**, which rebuilds the master under its original ID so every instance resumes updating without changing its artwork (`missingLinkedAssets`, `ReusableAsset.recovered`). `assetRecoveryTest` covers copy and instance through backup and restore onto a second library, the missing report, the rebuild, and a later master edit reaching only the linked instance. Palettes are covered by GRI-603's saved colours; the asset browser layout needs iPad checks.

## GRI-1000 · Files, annotations, and output

### GRI-1001 · Complete PDF import and annotation
**Story · P0 · Depends on GRI-602 and GRI-803**

Verify multipage PDF import in order, rotation and crop handling, markup, reopening, and export. Define actionable results for encrypted, damaged, or oversized files. Keep the source document available and preserve editable Grimoire annotations.

**Accept when** a rotated multipage fixture imports in order, can be annotated with Pencil, and exports to a PDF that opens in another viewer with the expected orientation and marks.

**Source audit, 14 December 2026 (build 97).** Import keeps each source page as its own single-page PDF beneath an Annotations layer, in document order, using the crop box and swapping width and height for 90° and 270° rotations; drawing applies the page's own rotation. Limits and messages: 100 pages and 100 MB, unreadable, locked, and a page that cannot be copied. Gap fixed: a PDF whose owner forbids copying passed the lock check and then failed on its first page with a generic message; it is now refused up front with how to save an unrestricted copy. PDFKit is unavailable on Linux, so the rotated multipage fixture, Pencil annotation and viewer check stay on the device or simulator.

### GRI-1002 · Verify PDF, PNG, SVG, stencil, and guide output
**Story · P0 · Depends on GRI-704, GRI-803, and GRI-1001**

Audit page and notebook scope, transparency, resolution, P3 or sRGB handling where supported, physical dimensions, and calligraphy guides. Make raster fallback visible for SVG features that cannot be represented as vectors. Verify file naming and cancellation in the Files and Share flows.

**Accept when** reference files open in independent viewers, measured dimensions and page order match, and the output records expected raster or vector behavior. A canceled export leaves the notebook editable and cleans up temporary output.

**Source audit, 15 December 2026.** Export offers a notebook PDF (whole notebook or a page range, with or without guides), page PNG at a chosen DPI, transparent PNG, 16-bit PNG, vector ink, imported-path and geometry SVG, the editable notebook, and stencil PNG from notebook tools. The SVG formats refuse masked or blended layers with a stated reason instead of silently rasterizing them, and geometry SVG keeps physical millimetres (`calibrationFixtureTest`). Exports are written in memory and handed to the system save dialog, so a canceled export leaves no temporary file and the notebook stays editable. Gaps fixed: every export was named after the notebook title alone, so a page PNG, a page range and the whole notebook collided, and a title with `/` or `:` produced an invalid name. Names now say what the file holds ("Herbarium – page 3 16-bit", "Herbarium – pages 2–5") and are cleaned for Files (`ExportNaming`, `exportNamingTest`). A failed save was ignored, and the exported bytes stayed in memory after the dialog closed. A failure now reports its reason, and the bytes are released on save, cancel or failure. Opening the reference files in independent viewers and measuring printed PDF dimensions need the iPad.

## GRI-1100 · Performance, storage, and reliability

### GRI-1101 · Set the physical-device benchmark baseline
**Task · P0 · Depends on GRI-503**

Use Instruments or equivalent native measurements on the oldest supported test iPad and a representative recent model. Record hardware, OS, build, settings, renderer, thermal condition, and fixture sizes. Use consistent fixtures for 10 pages, 50 pages, and a 200-page stress notebook with sparse infinite tiles. Add a dense textured stroke and mixed PDF/brush/asset workload. Measure before fixing.

| Workload | Measure | Initial target or decision |
|---|---|---|
| Typical notebook cold open | Wall time over ten runs | Median under 2 seconds. Record range and worst. |
| Typical cached page turn | Wall time over ten runs | Median under 200 ms. Record worst and visible stalls. |
| Writing and pan/zoom | 30-second frame trace, dropped frames, input-to-visible-ink timing | Target a 60 Hz frame budget of 16.7 ms for typical workloads. Record p95 frames and separately agree on an input latency threshold once measured. |
| Long notebook, dense brush, import/export | Peak and sustained memory, time and cancellation | Set device-tier limits from measured baselines and headroom. No jetsam termination or recoverable-task failure that loses committed work on the release fixtures. |
| Long writing, indexing and save | Duration, repeated stalls, thermal state, battery trend | Agree on budgets after the first controlled run. Record sustained behavior before and after fixes. |

**Accept when** a benchmark report links repeatable fixtures, runs, raw measures, worst cases, and agreed budgets. These values are targets until a release build demonstrates them. [Existing verification benchmarks](VERIFICATION.md)

**Progress, 15 December 2026.** Settings › About › **Performance benchmark** runs on the iPad itself. It builds repeatable notebooks of 10, 50 and 200 pages (`BenchmarkFixture`: seeded strokes; every tenth page dense at 36 strokes × 380 samples, others 12 × 120). It works in a temporary folder, never the library, and times ten runs each of saving a new notebook, saving one changed page (incremental), opening (package read, decode and validation, the data half of a cold open), and drawing a page at 1024 px (alternating typical and dense pages, the render half of a page turn). The report lists the device, iPadOS, build, thermal state at start and end, Low Power Mode, peak physical memory, and the median, p95, best, worst and raw values of each measure, with **Copy results**. Covered by `benchmarkFixtureTest`. Remaining: the first runs on the owner's iPad Air (M4) and on an older iPad; budgets agreed from those runs; frame-time and input-latency traces for writing and pan/zoom, which need Instruments on a Mac.

**Progress, 15 December 2026 (E15).** The benchmark also times the reader on a repeatable long book (`BookBenchmarkFixture`: 30 chapters of 240 blocks, over two million characters, with headings, lists, tables, quotes, note numbers and links): setting three chapters as styled text, laying them out into lines with TextKit 1 as the reader does, searching the whole book, and building contents and progress. Settings › About › **Smoothness check** records frame times with a display link for 30 or 60 seconds while the owner writes, draws, reads, turns pages or scrolls the Library. It reports the median, p95, p99 and worst frame time against the screen's own budget, hitches (frames over one and a half budgets), dropped frames, and milliseconds late a second (under 5 feels smooth, over 10 is noticeable), with thermal state and peak memory. This measures when the main thread delivers frames, not input-to-ink latency, which still needs Instruments. Covered by `speedFixturesTest`. Next: the owner's runs on build 0.2.0, then budgets and fixes for the slowest measures (GRI-1102).

### GRI-1102 · Tune renderer, thumbnails, and long-document workloads
**Task · P0 · Depends on GRI-1101**

Profile the top measured costs in stroke sampling, Metal composition, UIKit/SwiftUI invalidation, image decode, thumbnail generation, and vector or infinite-page rendering. Bound caches and prioritize visible pages. Move or defer work only where measurements show a benefit. Add cancellation or backpressure to expensive indexing, import, and export tasks as needed.

**Accept when** before-and-after traces for each targeted bottleneck show the improvement or justify keeping the prior implementation. The heavy fixture runs without unbounded resource growth. Re-run the same ink and export fidelity fixtures after tuning.

### GRI-1103 · Harden save, recovery, backup, and migration
**Story · P0 · Depends on GRI-504**

Audit the acknowledged save boundary, interruption while staging/replacing data, low free space, missing or damaged assets, overlapping saves, and restore into a library with existing notebooks. Verify migration from supported Playgrounds and previous standalone snapshots using copies. Use the current transaction and revision model.

**Accept when** tested interruptions recover the last valid committed revision, repeated restore attempts do not duplicate transactions or overwrite an unrelated notebook, and older or invalid packages yield a usable recovery result or actionable error. Verify storage growth and cleanup against retained revisions and assets.

**Source audit, 14 December 2026 (build 97).** The domain harness already covers the save boundary and stale or conflicting saves, corrupt and interrupted manifests (`resumeAfterInterruption`), invalid revisions, orphan page-file cleanup that preserves history, legacy snapshot migration, non-overwriting and copy-on-conflict restore, Recently Deleted round trips, and backups of setups, sections, links, covers and assets. Gap fixed: a restore interrupted between staging and moving a notebook into place left a hidden `.restore-…` folder in the library for good. Launch now removes abandoned stages (`PortableBackup.removeAbandonedStages`), covered by `abandonedRestoreTest` together with a repeated restore that skips without duplicating or touching an unrelated notebook. Low free space, Playgrounds-to-standalone migration (GRI-504) and storage growth need device measurements.

### GRI-1104 · Complete accessibility and appearance coverage
**Task · P0 · Depends on GRI-600, GRI-700, and GRI-900**

Audit VoiceOver focus and selected state, large text, contrast, reduced motion, compact windows, handedness, external keyboard shortcuts where exposed, and alternatives for essential gesture actions. Cover the warm-paper visual system, independent light and dark appearance, and the repositionable or optional controls approved in scope.

**Accept when** the primary writing, color, page, search, export, and recovery flows can be completed with VoiceOver and large text. Split View and both orientations keep the page usable. Visual and interaction evidence is attached for each supported configuration tested.

**Source audit, 15 December 2026.** Icon-only buttons all carry a spoken name and hint through `grimoireTip`, which sets the accessibility label and hint as well as the hover tooltip. A scan found no unlabeled icon button. Spread page turns honour Reduce Motion, and there are no other animations. Panels, the Brush Library and the tool sidebar switch to stacked layouts at accessibility text sizes. Gaps fixed: there were no hardware keyboard shortcuts. The workspace now offers undo ⌘Z, redo ⇧⌘Z, previous and next page ⌘[ and ⌘], add page ⇧⌘N, search ⌘F, export ⌘E, Library ⇧⌘L, Settings ⌘, and Page only ⌃⌘F, all listed when ⌘ is held. None uses a single letter, and undo and redo pause while a panel with text fields is open. Showing only one layer was a long press on its eye button with no alternative; it now has a named VoiceOver and Switch Control action. The spread page-turn swipe already has Previous and Next spread buttons. VoiceOver walkthroughs of the primary flows, large-text screenshots, Split View and both orientations need the iPad.

### GRI-1105 · Make regression and release builds repeatable
**Task · P0 · Depends on GRI-502 and GRI-1101 · In progress**

**Progress.** `.github/workflows/build.yml` runs on every push: the domain harness on Linux, an unsigned Release build for iOS devices with a compiler warning summary, and the iPad simulator acceptance suite, which keeps screenshots, the accessibility hierarchy and a per-issue results list in the job log. Since 14 December 2026 the harness step fails on a crash or failed precondition (it previously ran through `tee` without `pipefail`) and prints every PASS line before a failure; when all checks pass on the development branch, `testflight.yml` archives, signs and uploads the build, with build numbers `<package build>.<run>.<attempt>` tracing each upload to its run and commit (inactive until its secrets are set, see [TestFlight setup](TestFlight-Setup.md)). Package and export fixtures beyond the harness, and performance sampling, remain.

**Progress, 15 December 2026.** Every TestFlight upload now records its provenance in the job summary: version and upload build, bundle ID, commit, run link, Xcode and iOS SDK versions and builds, Swift version, runner OS, the SHA-256 of the app executable, and its binary UUIDs, which match a device crash report's *Binary Images*. The provenance and a zip of the archive's dSYMs are kept as a 90-day artifact (`grimoire-<build>-provenance`), so crash reports from that build can be symbolicated; the 14 December launch-crash reports could not be. A failed archive or upload keeps its logs for 30 days, with the team, key and issuer IDs redacted because the repository is public. Native performance sampling: the on-device benchmark (GRI-1101). Representative package and export fixtures: `benchmarkFixtureTest`, `calibrationFixtureTest`, `layeredFixtureTest`, `exportNamingTest`.

Document or automate deterministic domain tests, Apple SDK build and archive, UI smoke tests, representative package and export fixtures, and native performance sampling. Record toolchains, archive hash, source revision, and failure artifacts. Keep test notebooks synthetic or explicitly approved for testing.

**Accept when** a clean checkout reproduces the checks on the intended runners. Test reports distinguish automated evidence, simulator coverage, and physical device results. A failed required check can be traced to the affected issue and build.

## GRI-1200 · 1.0 acceptance and release operations

### GRI-1201 · Close feature coverage and candidate verification
**Task · P0 · Depends on GRI-603, GRI-701 through GRI-704, GRI-801 through GRI-803, GRI-901 through GRI-903, GRI-1001 and GRI-1002, and GRI-1101 through GRI-1105**

Run the coverage matrix and original notebook acceptance flows on one exact TestFlight candidate. Exercise offline launch and writing, unfamiliar user setup, Pencil hardware differences, sustained use, critical accessibility routes, and upgrade from the prior distributed build.

**Accept when** required issues have linked evidence, benchmark budgets pass for the agreed device tiers, and no open P0 release blocker remains. Record any scope change and approved lesser defect with its impact and follow-up.

### GRI-1202 · Prepare the app for distribution and support
**Task · P0 · Depends on GRI-505**

Prepare app identity and artwork, onboarding or first-run guidance, supported devices, import compatibility notes, backup and restore help, feedback route, and release notes. Review permissions, data handling, third-party licenses, Apple-required privacy information, and disclosures based on actual behavior. Prepare store screenshots, listing, accessibility information, and review notes if public App Store distribution is chosen.

**Accept when** the intended release channel has complete, accurate metadata and a tester can independently install, migrate, recover, and report a problem. Any public submission is an explicit release decision.

**Progress, 14 December 2026 (build 97).** Drafted app icon; privacy manifest declaring no tracking and no collected data; no non-exempt encryption; TestFlight upload route and [owner setup](TestFlight-Setup.md). Settings gains **About**: version and build, iPadOS, library size measured off the main thread, a statement that nothing leaves the iPad, the TestFlight feedback route, and **Copy diagnostic summary** (version, iPadOS, iPad model, notebook and Recently Deleted counts, library size; never titles or content), covered by `diagnosticSummaryTest`. First run shows a non-modal welcome card in the page corner (Pencil-only ink, pinch and double-tap to fit, the page counter, the Library, where to report a problem) until **Got it** (`grimoire.welcome.seen`; `test1202_WelcomeCardOnFirstRun`). Release notes, license review and store metadata remain. Release notes for this build, written for TestFlight's *What to Test* field, are in [Release-Notes.md](Release-Notes.md). License review in [Third-Party-Notices.md](Third-Party-Notices.md): no third-party code, Apple frameworks only; the four illustrated covers were not the owner's, so they were replaced with original covers drawn in code under the same names. Bundle ID: `com.primo.grimoire`.

### GRI-1203 · Ship the approved 1.0 build and handle regressions
**Task · P0 · Depends on GRI-1201 and GRI-1202**

Pin the validated source, signed archive, build number, release notes, and test evidence. Release through the agreed channel. Document monitoring, defect intake, and how to halt distribution or issue a fix with a higher build number. Maintain a safe, compatible backup and recovery path for data affected by regressions.

**Accept when** the intended users can install or update to the approved build and complete the notebook flow. The release record identifies who handles a regression, what warrants a hotfix, and how to recover user data safely.

## Definition of complete

A shipped capability has a discoverable entry point, correct edit and undo behavior where applicable, compatibility with existing documents, and recorded iPad acceptance. Technical goals have measured evidence including adverse conditions. The candidate can be reproduced, installed, and updated with user data intact. Record the final distribution decision and any accepted scope changes alongside the exact build.
