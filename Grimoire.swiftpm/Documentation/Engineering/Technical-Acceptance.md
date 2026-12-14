# Technical acceptance for Grimoire

These criteria apply to the referenced backlog issues. They turn reference workflows into observable tests of Grimoire. Product documentation describes the other apps' user-facing behavior. Design and engineering decisions below are Grimoire's own.

## Reference workflows and what to verify

| Reference pattern | Grimoire acceptance |
|---|---|
| **Goodnotes** documents a sidebar for document navigation, reorderable pages, zoom and scroll gestures, and a separate Writing Zoom window. | A bookmarked page is reachable from thumbnails and outline. Page turns, drag reorder, and exiting Writing Zoom preserve the expected page ID. Verify returning to a marked point on a page and distinguish Grimoire's finger double-tap to fit from its Pencil shortcut. [Goodnotes help](https://support.goodnotes.com/hc/en-us/search?query=page%20thumbnails%20zoom) |
| **Procreate** separates tool activation, brush-set browsing, and Brush Studio. Its Brush Library documentation describes a second tap on Paint, Smudge, or Erase to open the library. | Grimoire uses a dedicated picker chevron. Tap the tool and write without a popup. Open the chevron, select a recent brush, change color or sample the page, then begin the next mark with the intended brush and ink. Check imported brush previews and the live Pencil hover cue. [Procreate Brush Libraries](https://help.procreate.com/procreate/handbook/brushes/brush-library) |
| **Krita** exposes brush tips, sensors, texture, and engine-specific settings in its brush documentation. | Keep inspector parameters separated by responsibility. Use importer fixtures with documented case names, unsupported fields, and known tip or texture assets. Compare actual pressure, tilt, and texture rendering as well as successful import. [Krita brush settings](https://docs.krita.org/en/reference_manual/brushes/brush_settings.html) |
| **Obsidian** documents graph navigation as a way to explore connections. | Use a graph and backlinks as entries into the actual notebook. Open a linked object, use return to recover the original reading position, then repeat after rename, move, and target deletion. [Obsidian Graph view](https://help.obsidian.md/plugins/graph) |
| **TestFlight** delivers uploaded builds to registered tester groups and has additional review requirements for external testing. | Prove installation and a second update using the same application identity. Record the actual tester route and both distribution build numbers. [Apple TestFlight](https://developer.apple.com/testflight/) |

## Issue-level technical contracts and definitions of done

### Adaptive toolbar and color · GRI-102 to GRI-105

- Keep viewport state owned by the workspace and canvas. Toolbar reflow and presentation changes must preserve page ID, active layer, rotation, and zoom. Validate compact width, accessibility text, dark ink on dark chrome, light ink on light chrome, and right- and left-handed use.
- Keep the active swatch reachable in one tap outside Page only. Show the chosen color, provide its accessible value, and reuse the same ink-setting path for palettes, recent colors, and samples.
- Sample through the page's rendering coordinate transform and bind the interaction to the page it started on. On a fixture with known swatches, verify sampling through zoom and rotation. Cancel, page change, or dismissal restores the prior tool and creates no edit.
- **Done when** the Figma and native paths agree on the visible controls, UI checks pass on the iPad in portrait, landscape and Split View, and VoiceOver exposes tool and color state. Attach the fixture and recordings.

### Inking, brush routing, and guides · GRI-201 to GRI-204 and GRI-701 to GRI-704

- Separate the selected mark-making tool, its current brush or preset, and the compatible layer. On input start, resolve exactly one editable target. Existing marks retain their saved brush definition and format when the active tool changes.
- Preserve one completed stroke per undo transaction. Keep predicted input transient. Verify cancellation or interruptions clear the preview and preserve previously committed marks.
- Test imported brush dynamics with controlled strokes over the same path. Record brush ID or sample file, device capability, pressure or tilt cases, and screenshots of live, reopened and exported marks. Verify hit position and a visible roll cue separately from shape fidelity.
- Writing guides use document coordinates and persisted ratios. Test editing, zoom-window changes, page setup inheritance, undo, and guide visibility in export. Check sensor fallbacks on hardware without roll or hover.
- **Done when** a mixed writing and drawing fixture can be edited, undone, reopened, and exported with both mark types intact, and the configured Pencil actions work without losing page position or laying stray ink.

### Library, navigation, and knowledge · GRI-301 to GRI-303, GRI-601 to GRI-603, and GRI-901 to GRI-903

- Save passage state with stable notebook and page IDs and a document-space anchor. Restore it after the destination layout is ready. Use a predictable fallback if a page disappears. Track source and destination separately so following a link does not overwrite the return position.
- Page and section moves must preserve IDs and links. Page order drives turns and exports. Verify separate page ownership of ink when crossing a spread, including undo and reopening after editing either sheet.
- Treat the search index as derived data. Test stale asynchronous results, deletion, revision restore, and rebuilding without network access. Resolve links by stable IDs and expose missing targets and assets with a recoverable state.
- **Done when** a long notebook's active page can be recovered after navigation and relaunch, a link survives rename and reorder, and bookmark, outline, graph and search entry points lead to the correct content. Record the different restoration guarantees for single page, scrolling and spread.

### Interchange, layers, and storage · GRI-801 to GRI-803, GRI-1001 to GRI-1002, and GRI-1103

- Keep fixtures by format and version. Record required and optional import fields, invalid assets, unsupported behavior and any fallback. Guard memory during large imports. Canceling or rejecting an import must leave the existing library usable.
- Maintain editable source layers and compare screen and exported compositing for groups, masks, blend modes and adjustment cases. For SVG, document which objects stay vector and which need a raster representation. Specify units, test dimensions, and visual tolerances with the fixture.
- Inject failures before and after revision publication and verify the last valid persisted state. Repeated restore must preserve stable identities where promised, handle duplicates, and leave independently edited originals available.
- **Done when** the import, edit, reopen, export and backup matrix passes for supported formats on a release build. Attach corresponding artifacts and a compatibility summary.

### Standalone and shipping · GRI-501 to GRI-506, GRI-404 and GRI-1201 to GRI-1203

- Build and archive the same shared source under a recorded Apple SDK and Xcode version. Confirm the source revision, app version, build number, registered bundle ID, signed team and app-record identity before upload. Keep signing materials out of source control.
- For first install, create a notebook, migrate a representative copy via Files, reopen and edit it. For update acceptance, use two increasing TestFlight build numbers with the same registered identity and the first app still installed. Verify original and newly created content after relaunch.
- **Done when** a signed Apple build passes the physical-iPad smoke suite, a tester installs both builds through TestFlight, the second install preserves usable data, and a repeatable install and recovery record is linked to the epic.

### Performance and accessibility · GRI-304 and GRI-1101 to GRI-1105

- Benchmark a Release configuration on physical hardware with the same 10-, 50-, and 200-page fixtures before and after optimization. Separate cold and cached runs. Record frame time distribution, latency, memory, thermal behavior, and fixture byte size. Include dense textured strokes, thumbnail scrolling, and background save or indexing during writing.
- Measure user-visible behavior during long or canceled work. Keep the latest relevant result, bound caches and temporary files, and verify that export correctness and edit persistence survive optimization.
- **Done when** the 1.0 benchmark budgets are agreed and met on the target devices, performance traces are attached, and the core workflow passes VoiceOver, large text, both appearances, and supported window sizes.
