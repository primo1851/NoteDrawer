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

The 1704 tests (KAN-29) cover the newer screens: the reader and its text settings, page
templates, the index page editor, export and its preview, New notebook, the cover designer,
Desks, the moon calendar, a correspondence table and Spaces. Each has eight variants: light
and dark, portrait and landscape, at the default text size and at Accessibility XXXL. At the
largest size they also run Apple's accessibility audit and list clipped text and small
targets in `results.md`. Those lines don't fail the test. Fix each one or file it as a bug.
Widgets are not in the tour. Check them by hand, as listed under the new look below.

### The new look on the remaining screens and the widgets (KAN-144, KAN-145)

`scripts/ci/polish-lint.sh` finds literal colors and system fonts in the converted screens. It
cannot see how they look, so check these on an iPad, in light, dark, Increase Contrast and the
largest text size:

1. Calendar and Correspondences, then Search, Now, the Page card, and Links and backlinks.
2. Library details, Actions, Weekly review, templates, index pages, export, Quick switcher,
   the command palette, the feature tour and Pencil practice.
3. Settings and its pages, Help, New notebook, Design cover, Contents, Replay page, Sigils,
   Desks, the text box and sticky note editors, and the image, fill and mask panels.

On each screen:

- All text is in the manuscript faces. Sheet titles and segmented controls are too: UIKit draws
  those, so look at them closely. Measurement reports in Settings stay in a fixed-width face.
- Nothing is cut off or overlaps, and the selected item is marked by more than its color.
- Menus and alerts keep the system's own look.
- Every control does what it did before.

Widgets, each in light, dark and a tinted Home Screen, and once with Increase Contrast:

| Widget | Sizes | Opens |
|---|---|---|
| Moon | small, medium; round, rectangular and inline on the Lock Screen | Moon calendar |
| Continue | small, medium; round | The last page; the medium size also has Moon calendar |
| Capture and Now | small, medium; round, rectangular | A blank Inbox page; the medium size also has Now |

- The drawn moon matches the one on Home: same share lit, same side.
- The lettering is the app's. A plain serif means the font files did not reach the widget.
- On a tinted Home Screen the words on the medium buttons stay readable.
- Tap each one with the app closed and with a notebook open.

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

## Personal notebook acceptance (KAN-133)

Use the same TestFlight build and test library as above. Add a notebook in each of Work,
Reading and Grimoire, one notebook with no space, and a page holding paint, ink, text, a
linked quote and a hidden group. Run each check in portrait and landscape, then once in a
narrow Split View and once at the largest text size. Replace Pending with the build number
and pass, or the linked bug.

### Spaces and collections (KAN-122, KAN-135)

| Check | Expected | Build and result |
|---|---|---|
| Install over a library with notebooks that have no space, then open Home | What's new shows first if it is due. Then Sort your notebooks lists each notebook without a space | Pending |
| Choose Work for one notebook, put the rest in Reading, then Save | Each notebook shows under its space in the Library. Reopening the app doesn't ask again | Pending |
| In Sort your notebooks, choose a few and tap Not now | No notebook changes. Space › Edit spaces › Sort notebooks lists them all again | Pending |
| Space › Edit spaces: rename Reading and change its symbol | The new name and symbol show in the sidebar, Library, search and themes. Every notebook stays in its space | Pending |
| Add a space, move a notebook into it, then remove the space | The notebook stays in the Library without a space. The sidebar shows All | Pending |
| Add a space again under the removed one's name | The notebook is back in it | Pending |
| Press ⇧⌘S several times, then reopen the app | It goes through All and every space in order. The app reopens in the last one | Pending |
| Start a notebook from Work, then change its collection to Grimoire | Cover, paper and pen follow the collection | Pending |
| Choose a paper by hand, then change the collection | The chosen paper stays. The cover and pen still follow | Pending |
| Search in one space for a word used only in another, then choose All Library | Nothing at first, then the result with its space named | Pending |
| Open a Work notebook while Reading is chosen and search for a word on its page | The page is found | Pending |
| Restore a portable backup with an added space into a library with its own | Both spaces are there. Names on this iPad are unchanged | Pending |

### Finding pages and staying safe

| Check | Expected | Build and result |
|---|---|---|
| Open Home in a library backed up more than 14 days ago, or never | A line says so, with Back up now. It is one line in landscape and stacks at the largest text | Pending |
| Tap Back up now on Home and save the folder. Repeat and cancel | After saving, the line is gone from Home and the Library. After canceling, it stays | Pending |
| Open Calendar with pages made today in three notebooks | Today counts all three. The open notebook is listed first, then the others under their titles | Pending |
| Tap a page of a notebook that isn't open | That notebook opens at the page | Pending |
| Open the day a long PDF was imported | Eight pages, then Show all | Pending |
| New page for this day | The page is in the open notebook, as the line under the button says | Pending |
| Search a library with handwriting that was never read | Under Handwriting, the number of unread pages and Read them now. Typed, blank and hidden pages aren't counted | Pending |
| Tap Read them now, then Stop. Tap it again | The count falls by the pages read. The second run does only the rest | Pending |
| Search for a word on a page just read, in a notebook that isn't open | The page is found without reopening Search | Pending |
| Write on a page that was read, then search | The page counts as unread again, until it is read | Pending |
| Turn on Read new handwriting as I write, write a line and wait a few seconds | The page is found by its words. Handwriting recognition shows the same setting on | Pending |
| Read a drawing with no words | It isn't counted again | Pending |
| Start a long read and close Search | Reading stops. Pages already read stay read, and writing is smooth | Pending |

### Desks and loose sheets (KAN-134)

| Check | Expected | Build and result |
|---|---|---|
| Pin pages from three notebooks, arrange them, then close and reopen the app | The same pages, places and sizes | Pending |
| Turn Infinite desk on and off, zoom, pan and tilt a page | Pages stay reachable. Reset view brings them back | Pending |
| Write on a new loose sheet and choose Duplicate sheet | A second sheet with the same ink. Editing one leaves the other alone | Pending |
| Move a sheet that another page links to | It is the last page of that notebook, with its ink. The desk and the link both open it there. The empty sheet is in Recently Deleted | Pending |
| Undo that move from the message | The sheet is back, the page is gone from the notebook, and the link opens the sheet | Pending |
| Write on the moved page in a second window, then tap Undo | The page stays in the notebook with the writing, and a message says why | Pending |
| Move a sheet with almost no free storage | Either the move finishes, or the sheet is still there and a message says why | Pending |
| Force-quit during a move | At least one complete copy of the page after reopening | Pending |
| Do all of the above with VoiceOver | Each action is in Page options and is spoken | Pending |

### Writing on the desk

Contacts are matched to a page by `deskTouch`, and strokes wait for their page in `DeskInkQueue`. Both are checked on Linux in `WorkflowATests`. Everything below needs an iPad and a Pencil. Show contacts, in Desk options of a development build, names the page and draws a ring at the resolved point.

| Check | Expected | Build and result |
|---|---|---|
| Overlap two pages on an infinite desk, tilt the top one, and touch the overlap and then the visible corner of the lower one | The ring sits under the Pencil and names the page seen there | Pending |
| Repeat near all four corners at the smallest, normal and largest zoom | The same. The header and the strip beside the paper name no page | Pending |
| Drag a page by its header, and from its paper, with one finger. Move and zoom an infinite desk with two | The sheet or the desk follows the fingers and stays where it is let go | Pending |
| Choose Write on this page, then rest a hand on the desk and tap other sheets | Nothing moves or opens. Headers still move sheets. Arrange sheets gives the pages back to the fingers | Pending |
| Pin a blank page from each of two notebooks. Draw a blue line on A, then a red one on B. Undo, move A by its header, quit and reopen | B is clean and A has one line. Both notebooks show the same as the desk | Pending |
| Write three quick strokes from A to B to A, starting each before the last page has opened | Every stroke is on its own page, from its first point, with its pressure. Undo takes one stroke at a time | Pending |
| Write on a tilted and enlarged page with a flat nib, then open it | The same line, width and angle as in the notebook | Pending |
| Look at A while the canvas moves to B, and again a few seconds later | No flash, no missing ink, no jump in the line as it goes from the desk to the page | Pending |
| Open B in a second window and edit it there, then write on B on the desk | The ink stays on B with the notebook's name and Edit here. Edit here puts it on the page | Pending |
| Open six notebooks, then write on a page of a seventh | The ink stays, with Close a notebook. Closing one writes it | Pending |
| Write on B with almost no free storage | A keeps the canvas and B's ink stays on screen until Try again works | Pending |
| Draw on a page with a PDF, a PencilKit or paint layer, or no visible pen layer | No ink is drawn. A message says to open the page, and a tap with the Pencil opens it | Pending |
| Turn the iPad in the middle of a stroke | The stroke ends where it was. No line crosses the page | Pending |
| Choose List, Side by side, another desk or Home while writing on a page | The page keeps its ink, and the notebook opens with its own tools and place | Pending |

### Turning the iPad and changing the window

`WorkspaceFit` decides where a reference goes and `WorkspaceFitter` when that changes. Both are checked on Linux in `WorkflowGTests`, at 1180 × 820, 820 × 1180, and widths of 744, 507 and 320. With the panels closed, the control row (56 points allowed) and the longest palette leave 90.2% of the screen clear in landscape and 92.3% in portrait. These are worked out from the layout, not measured on a screen. The desk, the reference and the tool bar have targets of 44 points or more by their code.

| Check | Expected | Build and result |
|---|---|---|
| Set a desk to Side by side, open a page, zoom in on it, and turn the iPad both ways | The reference goes from beside to above and back. The page keeps the point at its center, the tool, the color and the palette's place | Pending |
| Make the window narrow, tap Return to reference, then Return to page. Widen the window | One page at a time, then both. The page being edited is the same, with its ink and place | Pending |
| In portrait, read a book with notes below it and type in a field of the workspace | The notes stay below the book while the keyboard is up, and the book keeps its passage | Pending |
| Turn the iPad in the middle of a stroke on an open page, with a vector pen, a paint brush and a PencilKit layer | The stroke ends where it was, with no line across the page. The page moves once, after the Pencil lifts | Pending |
| Drag the edge of a Stage Manager window slowly past the width where the reference moves | It moves once each way and does not flicker | Pending |
| Repeat the first two with the largest accessibility text size and VoiceOver | Return to reference and Edit this page can be read in full and reached. The desk's tools scroll if they do not fit | Pending |

### Covers and the Library shelf (KAN-135)

| Check | Expected | Build and result |
|---|---|---|
| Change color, material and binding, then Cancel | The old cover stays | Pending |
| Save a cover and reopen the app | It shows in the Library, Home, Continue and the opening animation | Pending |
| Design a cover for a notebook with an image or first-page cover | The preview matches what the Library shows after Save | Pending |
| Switch between the three shelf sizes with and without folders, using long titles | No clipped titles or overlapping covers | Pending |

### Export preview (KAN-136)

| Check | Expected | Build and result |
|---|---|---|
| Open every format offered for the mixed page | Page, layer count, size and warning match the page. Formats that can't work are not listed | Pending |
| Export PDF for all pages and for a range | The right pages, with paper, in a separate reader | Pending |
| Export the transparent PNG | Clean edges on dark and light backgrounds in another app | Pending |
| Export Markdown, unzip it and follow the passage link | Text and picture are present, and the link opens the passage | Pending |
| Export Editable notebook and import it on a clean library | Hidden layers, ink and links are kept | Pending |

### Two-page reading and connections (KAN-137)

| Check | Expected | Build and result |
|---|---|---|
| Read in landscape with Automatic, One page and Two pages | Two pages only when they fit. Tapping and swiping turn the whole spread | Pending |
| Rotate and change text size in the middle of a chapter | The same passage is on screen, and page numbers agree | Pending |
| Highlight across the gap between the two pages | One highlight, in the right place after reopening | Pending |
| Raise the text size to the largest | The reader goes back to one page | Pending |
| Send a quote to a notebook, open it, then return | Both ways land on the passage and the note | Pending |
| Open Links and backlinks on a page with more than four connections | Four on the map and all of them in the list | Pending |
