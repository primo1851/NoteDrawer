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

### Reading stats (KAN-55)

The domain harness covers what counts as reading, pauses, pages, days, streaks and the backup.
`BookAcceptanceTests.testReadingStatsShowASitting` turns pages and opens the sheet. These need the iPad:

| Check | Expected | Build and result |
|---|---|---|
| Read for about ten minutes by the clock, paged and then scrolling | Today shows about ten minutes, and the pages match the footer's | Pending |
| Read in Original with a PDF, turning pages | Counted, in the PDF's pages | Pending |
| Expand the notes over the book, or open the Library, for five minutes | That time is not counted | Pending |
| Lock the iPad mid-page, come back after a minute, read on | One sitting, without the minute away | Pending |
| Touch and drag along the chart | The line above names the day, its minutes and pages. Other bars fade | Pending |
| VoiceOver on the chart, the numbers and Days with reading | Each day is read with its minutes. Every number has its name | Pending |
| Largest text, light and dark, Split View | Nothing is cut off. The button moves under the shelf's title when there is no room | Pending |

### Planners, tap areas and template files (KAN-163)

The domain harness covers where links land on a page, what a tap means, ticks in Actions, template
files and how many templates fit. `UITests/TapAreaTests.swift` covers finger taps on an imported link
and checkbox, and drawing a checkbox; the simulator has no Pencil. These need the iPad:

| Check | Expected | Build and result |
|---|---|---|
| Import a planner with tabs, some pages turned sideways. Tap links near each corner | Each opens the right page, at any zoom | Pending |
| Write, highlight and erase across links with Apple Pencil | Only writing. No page changes and no pause at the start of a stroke | Pending |
| Rest your palm on a link while writing | Nothing opens | Pending |
| Hover Apple Pencil over a link, then lower it | A thin outline shows, and goes when the Pencil touches | Pending |
| Choose the Lasso and tap a link with the Pencil | It follows the link. Drawing a loop still selects | Pending |
| Tap a small printed checkbox, then undo | A tick inside the box, then none. Actions agrees both times | Pending |
| Double-tap the page on a link and away from one | Double-tap zoom still works away from links | Pending |
| Draw, move and delete an area in the editor, with touch and with VoiceOver | Areas stay on the page. Every area is read with what it does | Pending |
| Template from PDF with a planner of more than 100 pages | None is chosen at first. Add stops at the room shown | Pending |
| Export a template, then import it on another iPad | Same page, boxes and fields. A second import asks Replace or Keep both | Pending |
| Open a website area | A question with the site's name. Cancel stays on the page | Pending |

### Search, themes and book keys (KAN-168 to KAN-172)

The domain harness covers the rules: an open book keeping themes changed elsewhere, printed text
read once a page, the two page numbers, and one meaning for each key. These need the iPad:

1. With a book open, rename one of its themes from Home. Turn a page, close the book and reopen
   it. The new name, the highlights and the place are all kept.
2. Import a PDF with text, one with only scanned images, and open Search. Close it while it reads
   and open it again: reading goes on from where it stopped. Search for a printed word, then for
   one written by hand on the same page.
3. In an EPUB with a page list, go to a printed page by number and by Roman numeral, paged and
   scrolling. In an EPUB without one, Go to page looks as it did.
4. With a keyboard, press ⌘F and ⌘D with a book open, with notes beside it, with the notes
   expanded, and with no book. Hold ⌘ each time and compare the list.
5. Search for the last entry of a long correspondence table. Repeat with VoiceOver. Delete the
   entry in a second window before tapping the result: the table still opens.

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

### Lightbox (tracing on paper)

| Check | Expected | Build and result |
|---|---|---|
| Lay a bank card on Check the size | The outline fits the card without moving the slider. If it doesn't, note the iPad model and its display zoom | Pending |
| Show Guide lines for Textura and measure with a ruler | Small letters 7.5 mm tall, ascenders and descenders 3 mm more | Pending |
| Repeat the measurement with the display on More Space | The same lengths | Pending |
| Trace a line with the 1.5 mm Parallel pen on 80 to 90 g/m² paper | Your strokes cover the model, no wider and no narrower | Pending |
| Compare Dark, Light and Outline through the paper | All three can be followed. Note the best | Pending |
| Write a full line with your hand resting on the paper | Nothing moves and the sheet stays open | Pending |
| Rest your hand on the bottom edge, with and without Guided Access | Without it, note any iPad gesture that gets through. With it, none does | Pending |
| Hold the top right corner for one second, then for two | It closes only after two | Pending |
| Set a low brightness, open the sheet, then close it. Repeat, leaving to the Home Screen instead | Full brightness while it is open, and the old brightness after | Pending |
| Leave the sheet open for longer than Auto-Lock | The screen stays on. After closing, the iPad locks as usual | Pending |
| Type a text longer than a screen, with an emoji in it | Several sheets, each opens under the paper, and the emoji is named as having no letter | Pending |
| Compare each letter with a Textura exemplar | Shape, stroke order and direction make sense. Note any that don't | Pending |
| Use the setup and close the sheet with VoiceOver, and the setup at the largest text size | Every choice is spoken, Close the sheet works with a double tap, and nothing is cut off | Pending |
