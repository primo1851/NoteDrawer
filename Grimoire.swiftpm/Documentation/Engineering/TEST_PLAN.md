# Test plan

Short on time? Start with the [iPad test route](iPad-Test-Route.md): 23 of the checks that matter most.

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

### Automatic backups (KAN-59)

Use a library with a book, a template, a sigil and a correspondence table of your own.

| Check | Expected | Build and result |
|---|---|---|
| Settings › Storage › Automatic backups: turn it on, then cancel the folder picker | It stays off | Pending |
| Turn it on and choose a folder in iCloud Drive | A copy starts at once. When it ends, the screen says Last copy made today, with its size. Files shows one Grimoire Backup folder with today's date | Pending |
| Write on a page, then tap Back up now twice. Copies kept is 2 | Two copies are left, the newest ones. Your own files in the folder are untouched | Pending |
| Open Grimoire the next day and write straight away | A new copy appears within a few minutes. Writing stays smooth and no message shows | Pending |
| Press Home while a copy is being made, then come back | The copy finishes, or the screen says the last one didn't finish. No partial copy shows in Files | Pending |
| Choose a folder on a USB drive, unplug it, then tap Back up now | The screen says the folder can't be reached. The older copies are still listed. Plug it in and try again: it works | Pending |
| Rename the chosen folder in Files, then tap Back up now | The copy goes into the renamed folder | Pending |
| Choose the Grimoire folder in On My iPad | It is refused, with the reason | Pending |
| Turn it off, wait a day and open Grimoire | No new copy. The folder and copies are still there when you turn it on again | Pending |
| On a second iPad, or after reinstalling, import a copy from iCloud Drive | If files are still in iCloud, it says so and restores nothing. Once they are downloaded, notebooks, the book and its highlights, the template, sigil and table all come back | Pending |
| Import the same copy again | Nothing is doubled or replaced | Pending |
| Go 14 days without a copy, with automatic backups failing or off | Home shows its backup line again | Pending |

### Export everything (KAN-59)

Use a library with several notebooks, one of them long, a PDF book, an EPUB book with highlights and notes, a saved asset and a correspondence table.

| Check | Expected | Build and result |
|---|---|---|
| Settings › Storage › Export everything, then Make an archive | It says what it is doing and names each notebook as it draws it. Then Files opens to save one ZIP named with today's date | Pending |
| Save it, open it in Files, and look inside | Read me, Manifest, and folders for notebooks, books, highlights, annotations, assets, correspondences and library files. Titles are the file names | Pending |
| Open a few notebook PDFs, one with typed text, photos and a PDF background | Every page is there, the right way up, and looks as it does in Grimoire | Pending |
| Open an EPUB and a PDF from the Books folder in another app | They open. Each is the file you added | Pending |
| Open the Markdown highlights and the correspondences in other apps | The passages and notes read well. The table opens as a spreadsheet | Pending |
| Import a notebook from the archive, and import the annotations into its book | The notebook comes back whole, as a new one. The highlights are found, and none is doubled | Pending |
| Turn off A PDF of each notebook and make another | It is quicker, and has no notebook PDFs | Pending |
| Tap Stop while a long notebook is being drawn. Then start again and leave the screen | It stops within a page or two. Nothing is saved, and Settings › Storage shows no lasting loss of space | Pending |
| Cancel the save window | Nothing is saved, and Make an archive works again | Pending |
| Make one with an EPUB book added before 1.1 | The screen and Read me name the book as without its file, and say how to add it | Pending |
| In that book, choose More › Refresh from the original file, and make another | The EPUB is in the Books folder. The book keeps its highlights and place | Pending |
| Make one from a library of several gigabytes, and time it | It finishes, or says there isn't enough space before it starts. Record the time and the size | Pending |

### Light and dark in a stroke (KAN-147)

Use a fountain pen, a dip pen and a 3.8 mm Parallel pen, with Settings › Drawing › Living ink on.

| Check | Expected | Build and result |
|---|---|---|
| Write a few words with each pen, some quickly and some slowly | Lighter where the pen was quick, darker at turns, slow parts and stops. No visible steps or ticks on the broad nib, zoomed in to the most | Pending |
| Watch one stroke closely as the Pencil lifts, a short one and one across the page | Its shade doesn't change on lift | Pending |
| Write quickly over existing strokes, on light and on dark paper | The crossings look the same before and after the lift | Pending |
| Settings › About › Smoothness check on a page with about 1,000 strokes, with Strong and then with None | The two results are close, and writing feels the same | Pending |
| Set the pen to None and write | One flat color, as before | Pending |
| Open a page written before this build | It looks as it did. Choose Notebook panel › Shade older ink: it shades. Undo: it is flat again | Pending |
| Export the page as PDF, PNG and SVG, and look at its thumbnail in the Library | All match the screen | Pending |
| Turn Living ink off, then on. Do the same with Calm mode and with Increase Contrast | Every stroke is flat and dark while it is off or they are on, and shades again after | Pending |
| Erase part of a shaded stroke, move it with the lasso and turn it | Each part keeps its shade | Pending |

### Iron gall ink that darkens (KAN-148)

Settings › Drawing › Iron gall ink darkens: Over minutes. Pick Iron gall under Ink color › Wheel.

| Check | Expected | Build and result |
|---|---|---|
| Write a few lines and keep the page open for ten minutes | They go on pale brownish gray, darken in small steps and end nearly black. No flash when the Pencil lifts, and wet ink is easy to read | Pending |
| Keep writing while older lines darken, on a full page | Writing stays smooth | Pending |
| Write, close the notebook, and open it after ten minutes | The lines are dark. The Library thumbnail is too | Pending |
| Write with carbon black, sepia and a color of your own | They don't change | Pending |
| Export the page as PDF while the ink is wet, then again when it is dry | Each matches the page at that moment | Pending |
| Choose At once, turn Living ink off, turn on Calm mode, or turn on Increase Contrast | Wet ink shows dark at once. It is pale again when set back, if still wet | Pending |
| Set the iPad's date back a day, write, then set it right | The page opens and keeps every stroke. The ink is dark or still drying | Pending |
| Open a notebook from before 1.0 written in iron gall | It is dark, as before | Pending |

### Age the page (KAN-149)

Use a full page on Laid paper with iron gall, carbon black, red lead, verdigris and orpiment.

| Check | Expected | Build and result |
|---|---|---|
| Notebook title › Age the page: choose 1, 50, 150 and 300 years | The paper warms. Carbon black stays black, iron gall and verdigris turn brown, red lead darkens, orpiment fades | Pending |
| Drag the slider from end to end, quickly and slowly | It is smooth, with no jump at the labeled ages | Pending |
| Tap Done, then look at the page and Undo | The page is exactly as before, and there is nothing new to undo | Pending |
| Stop at about 100 years and export a PDF, then a PNG | Each matches the screen, and the name says the age | Pending |
| Turn on Calm mode or Increase Contrast, or turn Living ink off, and open it again | Only the paper ages, and the note says why | Pending |
| With VoiceOver, move the slider | It says the age in years | Pending |

### Paper changes the ink's edge (KAN-151)

| Check | Expected | Build and result |
|---|---|---|
| Write a line with a fountain pen, a hairline with a dip pen and a letter with a Parallel pen. Change Paper finish between all five | Crisp on Smooth and Parchment. A faint, uneven rim on Laid, Cotton and Kraft, seen best zoomed in. The hairline is clear on every paper | Pending |
| Write on Cotton and watch the line as the Pencil lifts | The rim soaks in over about half a second. The line's own shade doesn't change. With Reduce Motion it is there at once | Pending |
| Export each paper as PDF, PNG and SVG | They match the screen | Pending |
| Put a scanned sheet under the page | The ink is crisp | Pending |
| Smoothness check on about 1,000 strokes, on Kraft and then on Smooth | The two results are close | Pending |

### Writing that shows through (KAN-150)

| Check | Expected | Build and result |
|---|---|---|
| Open a notebook with writing on pages 1 to 4 | Nothing shows through: the setting is off | Pending |
| Page settings › New pages › Writing shows through: turn it on and look at pages 1 to 4 | Page 1 shows page 2 mirrored and faint, page 2 shows page 1, and so on. Your writing is always easier to read | Pending |
| Change Paper finish to Laid, then Kraft | It is stronger on Laid and hardly there on Kraft | Pending |
| Turn pages quickly by finger, with it on and then off | Turning is as quick. The other side fades in shortly after a page settles | Pending |
| Write on a page, then search for a word that is only on its back, and circle the ghost with the lasso | Search finds the other page only, and the lasso selects nothing | Pending |
| Export a PDF with Writing that shows through off, then on | The first has clean pages. The second matches the screen | Pending |
| Turn on Calm mode, then Increase Contrast | Nothing shows through | Pending |
| Add a layer with a blend mode to a page | The back still shows after the page settles | Pending |

### Scribe's knife (KAN-152)

| Check | Expected | Build and result |
|---|---|---|
| Touch and hold the eraser and choose Use the scribe's knife | The tool shows a knife, not an eraser, and a message says what it does | Pending |
| Scrape slowly along a written line, then across another | A faint trace stays, even and without dots or seams | Pending |
| Write over the trace | The new writing lies on top and reads clearly | Pending |
| Lift the Pencil and wait a second | The knife stays. With the eraser, the pen comes back as before | Pending |
| Tap the pen, then the eraser, and erase the trace | It is the eraser again, and the trace goes completely | Pending |
| Undo after scraping | The ink comes back as it was | Pending |
| Scrape off a word that Search finds. Let the page be read again and search for it | Search no longer finds it | Pending |
| VoiceOver on the tool with each of the two chosen | "Eraser" and "Scribe's knife" | Pending |
| Set the double-tap to Scribe's knife and double-tap | The knife is chosen, and a second double-tap brings the pen back | Pending |
| Scrape over a highlight | The highlight stays | Pending |

### Swatch book (KAN-153)

| Check | Expected | Build and result |
|---|---|---|
| Pages › From template › Swatch book | A ruled page titled Swatch book opens, with a line at the top saying to write in an empty row | Pending |
| Write a word in the first row with one pen, then in the third with another ink and pen | Each row gets the ink's name, the pen, its width and today's date on its right as soon as the first stroke ends | Pending |
| Undo once after the first stroke of a row | The stroke and its label go together | Pending |
| Choose any other pen, then tap a swatch with a finger | The ink, pen, width and nib that wrote it are back, and a message names them | Pending |
| Tap a swatch, then turn to another page and write | The next page writes with that pen too | Pending |
| Choose a pen from the list on the banner, with VoiceOver on | Each entry is read as one: ink, pen, width and date | Pending |
| Erase a row, then write in it with a new pen | The old label goes, then the new one appears | Pending |
| Move a swatch to an empty row with the lasso, then write anywhere | Its label moves to the new row | Pending |
| Fill every row | The banner offers a new page | Pending |
| Look at an iron gall swatch the next day, and at 150 years in Age the page | It has darkened, then faded like the same ink elsewhere | Pending |
| Export the page as PDF and print it | The rows, labels and writing are all there | Pending |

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

### Scan paper pages (ADR 015)

Use a paper A5 notebook, two notebooks in Grimoire and an iPhone. Make a portable backup first.

| Check | Expected | Build and result |
|---|---|---|
| Scan three A5 pages into two notebooks: Page menu › Page › Scan paper pages, Camera, Send to…, Add | It takes under a minute without help. The message says where the pages went, and the first one opens | Pending |
| On iPadOS 26, from TestFlight, open Camera and look for Cancel. Do it in portrait, in landscape and in Split View | Cancel is there and closes the camera. Pages come back in every layout. If Cancel is missing, note the iPadOS version | Pending |
| Tap Camera for the first time and refuse it | The screen says how to allow it. Photos and Files still work | Pending |
| Send photos and a PDF from the iPhone, and bring them in with Photos and Files | Photos are straightened to the page's edges. Use the whole photo shows the photo as you took it. Every page of the PDF comes in | Pending |
| Look at a page scanned by camera at normal zoom, and zoomed in | It fills the page, is sharp, the right way up and not stretched | Pending |
| Open a page of an imported PDF notebook, one from before this build too | It fills the page, as in its thumbnail. Ink written before still sits where it did in the thumbnail | Pending |
| Note Settings › Storage, add ten camera pages, then look again | It grew by about 10 MB | Pending |
| Photograph an open A5 notebook whole, tap it and choose Split. Turn the photo first and do it again | The left page comes before the right one. Each is whole, the right way up and the size of A5 | Pending |
| Drag a page to the first place and to the last. Then do it with several selected | They land where you drop them, in the same order | Pending |
| Scan until more than 100 pages wait, then try to add photos | All the camera's pages are there. The screen says 100 is the most and that later photos were left out | Pending |
| Add pages to two notebooks, one of them new, and tap Undo in the message | The pages leave both, the new notebook goes, and all of them wait on the screen again | Pending |
| Write on a scan with a fountain pen and the highlighter, then erase over the paper's own ink | Only your ink is erased. Writing feels as on any page | Pending |
| Put 100 scans in a notebook and write in it, turn pages and open it again | It is as quick as a notebook without scans | Pending |
| In a notebook with scans, change the paper of every page, add a page after a scan, and change page size on a scan | The scans don't change. The new page has the notebook's paper. The size of a scan can't be changed | Pending |
| Quit the app on the review screen, open it again and open Scan paper pages | The pages, their order and their choices are still there | Pending |
| Tap Cancel with pages waiting. Try Keep for later, then Discard | Keep for later leaves them for the next time. Discard removes them | Pending |
| Delete a notebook that waiting pages were going to, then open the screen | Those pages ask for a notebook again | Pending |
| Bring pages in with the iPad's storage almost full | It says there is no room. Pages already in stay, and nothing is lost | Pending |
| Export a notebook with scans as PDF, make a portable backup and import it | The scans and what you wrote over them are in both | Pending |
| Do the first check with VoiceOver, and again at the largest text size | Every page says its number and its notebook. Nothing is cut off | Pending |
| The reading trial, for the next stage: photograph five pages of your own, open each in Photos and try to select the text | Note how much of your handwriting can be selected and copied. The next stage starts only if you say it is good enough | Pending |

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
