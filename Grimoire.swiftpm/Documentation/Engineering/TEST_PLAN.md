# Test plan
Proposed targets on 11-inch M4 iPad Air: 60 FPS navigation (16.7 ms frame budget), typical notebook open under 2 s, cached page switch under 200 ms, responsive ordinary undo, nonblocking save. Define representative document sizes and measurement method during M0; targets are not measured results.

Unit: transform/inverse round-trip, centroid invariance, IDs, layer ordering, geometry snapping, serialization, migrations, link integrity. Integration: mixed notebook round-trip, spread export clipping, asset copy/link semantics, search rebuild, interrupted commit and restore. Device: Pencil pressure/tilt/roll/hover/squeeze, finger arbitration, orientation, memory pressure, large tiled canvas, offline use. UI: focus exit, movable toolbar, panel modes, theme contrast, VoiceOver and alternative controls. Export: physical dimensions, raster DPI, SVG vector preservation and explicit raster fallback. Recognition: evaluate languages and handwriting samples with consent; report errors. Brush import: supported-property matrix and visual comparisons, no parity claims. Recovery: inject failures before/during/after commit and verify last valid state. Record device/OS/build, fixtures, measurements, expected/actual and pass/fail.

## Redesign acceptance (KAN-132)

Use one redesigned TestFlight build for the device pass. Record its build number, iPad model,
iPadOS, Pencil model, date and tester on [KAN-15](https://primodevtest.atlassian.net/browse/KAN-15).
Use a test library with a linked notebook, a PDF, an EPUB and a saved reading position. Keep a
copy before testing imports. Attach screenshots or short recordings to each child issue.

### Screen tour

Run the full simulator suite for release acceptance. In ScreenTourTests, inspect the 1701
screenshots in light and dark portrait and landscape, 1702 at Accessibility XL, and 1703
with the collapsed sidebar. Review the screenshots for clipped labels, overlap, illegible
controls, misplaced panels and missing selection cues. A missing destination should fail
the test and include the accessibility hierarchy. Verify the six flows below on hardware
even when the simulator tests pass.

### VoiceOver and Split View (KAN-30)

Turn on VoiceOver. Navigate by swiping between elements and double-tapping to activate.
At each step check the spoken name, role, selected state, focus order and the return of
focus after dismissing a panel. Check that the sheet or sidebar has no unreachable controls
and that focus cannot escape behind it. In compact layouts, use Show sidebar and test
the two-finger scrub as well as choosing a destination.

1. **Create.** From Home choose Library, create a named notebook and open it. Confirm
   Back returns to the shell and Return to notebook restores the same page.
2. **Write.** Choose Pen, change ink color, write a line with Pencil and undo and redo it.
   Use Pages to find the page again. Check the selected tool and page are announced.
3. **Read.** Open an EPUB, select a passage, highlight it and quote it into notes.
   Open Highlights and bookmarks, navigate to the passage and return to the notes.
4. **Search.** Use Home search to find the notebook. Open a result and confirm the page.
   Repeat from the notebook title menu using Search notebooks.
5. **Export.** Use the notebook title menu to export a PDF to Files. Reopen it and
   verify the written page. Check focus after closing the share sheet.
6. **Calendar and Now.** Open Calendar and dismiss Moon calendar. Switch to Work,
   open Now, dismiss it and return to All. Verify the selected space is announced.

Record a pass or a linked bug for each cell. Repeat all six flows with VoiceOver still
enabled at each Split View width in both orientations. A dash means untested.

| Window | Create | Write | Read | Search | Export | Calendar and Now |
|---|---|---|---|---|---|---|
| Full screen | — | — | — | — | — | — |
| Narrow portrait | — | — | — | — | — | — |
| Half portrait | — | — | — | — | — | — |
| Narrow landscape | — | — | — | — | — | — |
| Half landscape | — | — | — | — | — | — |

### KAN-15 impact and evidence

All eleven checks were still To Do at the audit. Run the complete Jira steps where prior
evidence is absent. For mixed checks, repeat the changed interactions below and retain
an unchanged result only if the original build and evidence are recorded. Replace Pending
with the build number and **redone** or **still valid** for each part. Link failures as
bugs under KAN-15 and retest fixes. No row below certifies a device result.

| Check | Repeat on redesigned build | Unchanged evidence eligible for reuse | Build and result |
|---|---|---|---|
| KAN-30 | Six flows and all window sizes above | None | Pending |
| KAN-32 | Home Continue, Book and notes, Read/Study/Write, divider, zoom, hidden tools, page defaults and reopening in narrow and stacked layouts | None | Pending |
| KAN-33 | Refresh, Unanchored, note editor, five highlight colors, Black, scope picker, export and import controls | File interoperability, deep links, duplicate detection and re-anchoring algorithms | Pending |
| KAN-34 | Read PDF and EPUB in portrait, change type and margins, rotate, check page and position, slide notes in and out | None | Pending |
| KAN-35 | W1/W2 setups, pinned pen and guides, O1/O2 sections, outline, linked page moves and thumbnail rail | None | Pending |
| KAN-36 | Brush selection, preview and fresh versus reopened strokes for each imported set | Import reports and PDF/PNG rendering comparisons for identical fixtures | Pending |
| KAN-37 | Settings, Pencil practice, hover, squeeze and roll menus, double-tap, shortcuts, sigils and palm rest | Hardware capability report and input filtering on the same hardware and OS | Pending |
| KAN-38 | All listed toolbar, swatch, eyedropper, picker, layers, controls, guides, Pages and Page only checks in light and dark Split View | None | Pending |
| KAN-39 | Notebook and page export paths, range and format choices, PDF annotation and export | External viewer results, filenames and measured print dimensions for identical files | Pending |
| KAN-40 | Search from Home and notebook, result navigation, writing during indexing, links, graph and asset browser | English, Portuguese and bilingual recognition samples | Pending |
| KAN-41 | Work sidebar, Inbox return, Now, routines, reminders, timer, stop notes, Calm, locked layout and Companion pad with Pencil alone | Reminder delivery timing on the same OS | Pending |
