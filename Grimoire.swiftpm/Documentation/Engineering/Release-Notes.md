# Grimoire release notes

The section for each build is written to paste into TestFlight's **What to Test** field (4,000 characters at most). Keep facts to what the build does; record known limits instead of omitting them.

## Scan paper pages · What to Test (draft)

For the build that has 1.1 and scanned paper pages. If 1.1 hasn't been tested yet, add its section below.

```text
Before you update, make a portable backup and save it outside the iPad.

SCAN PAPER PAGES
- Open a notebook and choose Page menu › Page › Scan paper pages. It is also in Library › + New.
- Camera scans page after page. Photos takes several at once and straightens each. Files takes a PDF or pictures. Use them as often as you like before adding anything.
- Every page starts with the open notebook. Tap pages and choose Send to… for another notebook or a new one. Can you scan three pages into two notebooks in under a minute?
- Paper size starts at A5. Split cuts a photo of an open notebook into its two pages. Does each come out the right way up and in the right order?
- Add says where the pages went. Undo takes them out of every notebook and puts them back on the screen.
- Write on a scan with any pen. The eraser should never touch the paper's own ink.
- Quit the app before adding and come back. The pages should still wait there.
- Refuse the camera once. Photos and Files should still work.
- On iPadOS 26, does the camera show Cancel? Tell me if it is missing.
- Add ten pages and look at Settings › Storage before and after. I expect about 1 MB for each.

KNOWN LIMITS
- Search doesn't read the words on scans yet, only what you write over them.
- Pages that are still waiting aren't in backups. They join once they are in a notebook.
- A photo's corners can't be moved by hand. The camera can do that, or use the whole photo.

ONE FAVOR
- Photograph five pages of your own handwriting, open them in Photos and try to select the text. How much can you select? That decides whether Search learns to read scans.
```

## 1.1 · What to Test (in progress)

Added to as each part of 1.1 is built.

```text
AUTOMATIC BACKUPS
- Settings › Storage › Automatic backups: turn it on and choose a folder in iCloud Drive. The first copy is made at once. After that, Grimoire makes one each day or week, shortly after you open it.
- Choose how many copies to keep. Older ones are removed when a new one is in place. Check that nothing else in the folder changes.
- Backups now include your page templates, sigils and correspondence tables. Older backups don't have them, so make a new one.
- Copies are made only while Grimoire is open, and each holds the whole library. With a large one, choose Every week.

EXPORT EVERYTHING
- Settings › Storage › Export everything makes one ZIP that other apps can read: notebooks with a PDF of each, books, highlights, assets and tables. Open a few files on a computer and tell me if anything is missing.
- Grimoire now keeps the EPUB file of each book you add. For a book added before, open it and choose More › Refresh from the original file.

LIVING INK
- Ink is lighter where the pen is quick and darker where it slows. Try a fountain pen, a dip pen and a broad Parallel pen. Tap the pen to choose None, Light, Medium or Strong for each.
- The shade should not change when you lift the Pencil. Tell me if writing on a full page feels slower.
- Pages from before stay flat. Notebook title › Notebook panel › Shade older ink shades one page, and Undo puts it back.
- Iron gall ink goes on pale and turns nearly black over hours, from when each stroke was written. Settings › Drawing › Iron gall ink darkens has At once, minutes, hours and days. Is wet ink always easy to read?
- Notebook title › Notebook panel › Age the page shows a page in 1, 50, 150 or 300 years. It is only a view. The share button exports it at that age. Is dragging smooth on a full page?
- Ink is crisp on Smooth and Parchment, and creeps a little into Laid, Cotton and Kraft. Change Page settings › Paper finish to compare.
- Page settings › New pages › Writing shows through shows the other side of each leaf, mirrored and faint. It is off until you turn it on for a notebook. Do pages still turn as quickly?
- Pages › From template › Swatch book makes a page of your inks and pens. Write in an empty row and it is labeled with the ink, pen, width and day. Tap a swatch with a finger to pick up its pen. Is it the same pen you wrote it with?
- Touch and hold the eraser for the scribe's knife. It scrapes ink and leaves a faint trace that you can write over. Search skips the trace, and the eraser removes it. Can you always tell which of the two you hold?
- Settings › Drawing › Living ink turns it all off. Calm mode and Increase Contrast always show plain, dark ink.
```

## 1.0 · What to Test (draft)

For the next build, the first with Sort your notebooks, the backup line on Home, the whole-library calendar, reading handwriting from Search, and the new look on every screen and the widgets. It covers the redesign, the personal notebook work and the main checks from the candidate sections below. Paste the text in the block; it is 3,830 of the 4,000 characters.

```text
Before you update, make a portable backup and save it outside the iPad. Grimoire has no sync, so a backup is the only other copy.

HOME AND SPACES
- Grimoire opens on Home: Continue, Recent, Pinned and today's sky. The sidebar has Desks, Library, Lightbox, Calendar and Search.
- The first time Home opens, Sort your notebooks lists the notebooks without a space. Choose a space for one or two, put the rest in another and tap Save. Check that each shows under its space. Not now changes nothing. Space › Edit spaces opens the list again.
- In Edit spaces, rename a space, change its symbol and add one. With a keyboard, ⇧⌘S goes to the next space.
- Home says when there has been no backup for two weeks. Tap Back up now, save the folder, and the line should go.
- Calendar now shows pages from every notebook. Open one from a notebook that isn't open.
- Start a notebook from a space. Its cover, paper and pen follow the collection until you choose your own.

SEARCH AND THEMES
- Search for words in typed pages, handwriting, books and highlights. Try a missing accent and a small typo. A result should open the right page or passage. Compare one space with All Library.
- Search says how many pages of handwriting it hasn't read. Tap Read them now, stop partway, then start again. Words from those pages should then be found.
- From the Themes card on Home, open the full list. Accept, rename and dismiss a suggestion.

DESKS AND LOOSE SHEETS
- Pin pages from different notebooks with Pages › Pin to desk. Arrange them, try Infinite desk, then reopen the app.
- On a desk, make a loose sheet and write on it. Duplicate it, move it to a notebook, then tap Undo in the message. No writing should be lost.

COVERS AND EXPORT
- In a notebook's menu, open Design cover and change the color, material and binding. Try each Cover size with long titles.
- Export now shows the page, its layers and size, and what the format leaves out. Export a PDF page range, a transparent PNG and Markdown with artwork, and open each in another app.

READING AND WRITING
- In a book held in landscape, open AA and compare Automatic, One page and Two pages. Rotate or change the text size in the middle of a chapter. The same passage should stay on screen.
- Highlight across both pages. Quote a passage into your notes and return to the book.
- Change a pen's width and opacity in Pen adjustments. Marks already on the page must stay the same.
- Settings › Storage › What takes space lists sizes. Grimoire warns when under 200 MB is free.

THE LOOK
- Calendar, Correspondences, Search, Now, Settings and the smaller sheets now have the parchment look. Tell me about any still in the plain iPad lettering.
- The widgets match the app. Add each size, try light, dark and tinted Home Screens, and tap them.

PLEASE REPORT
- With a keyboard, choose Page only and press Escape. Does the toolbar come back? ⌃⌘F should always bring it back.
- With VoiceOver, expand the notes over a book. Can you still reach the hidden book's controls?
- Anything cut off or overlapping with the largest text, in Split View, or in the light or dark look.

KNOWN LIMITS
- iPad only, with no sync.
- An editable notebook export leaves out its cover design, desks, books and version history. A portable backup keeps cover designs, desks and spaces.
- Only an editable notebook keeps layers. Layered PSD export is not included.
- Work, Reading and Grimoire can be renamed but not removed.
- Undo of a sheet move stops if you have written on the page since. The page stays in the notebook.
- Handwriting can be searched only after it is read, in English or Portuguese.
- Two pages appear side by side only when the text size and margins leave room.
- Automatic backups and ink that ages are planned for 1.1. Strokes now save the day they were written, and nothing shows it yet.
```

## Lightbox · device test candidate

Open Lightbox in the sidebar. Tap Check the size, lay a bank card on the outline and move the slider if the edges don't match. Choose Guide lines and tap Use with paper: measure the small letters against a ruler, 7.5 mm for Textura. Hold the top right corner for two seconds to close.

Write a phrase in My words, with accents. Try Dark, Light and Outline under your own paper and say which one shows through best. Turn on Stroke order, and Blank lines to write the next line without the model. Then try One letter, whose first line builds the letter up one stroke at a time.

Lay paper on the screen with a plastic sheet under it and trace with the 1.5 mm Parallel pen. Your strokes should be as wide as the model's. Rest your hand on the paper: nothing should move or close. Try once with Guided Access on. After closing, brightness and auto-lock should be as they were.

Letters are Textura only, drawn for this app rather than copied from a manuscript, so compare them with an exemplar you trust and report any that look wrong. Guide lines are also there for Rotunda, Fraktur, Uncial and Carolingian minuscule. The pen is 1.5 mm for now.

## Low storage warnings · device test candidate

Fill the iPad until less than 200 MB is free. Write a few strokes: a toast says the iPad is almost full, at most every ten minutes. Settings › Storage shows the free space and the same warning. Import a large PDF or EPUB and make a portable backup: each warns first, and stops before writing when there is not enough room. If a save fails because the disk is full, the message says so and the last saved version is kept.

Open Settings › Storage › What takes space. Check the sizes for notebooks, version history, books, Recently Deleted and other files against the total. Clear version history, then open Version history on a notebook: only the current version remains, and every notebook opens unchanged. Empty Recently Deleted and confirm the Library's Recently Deleted is empty. Try both with VoiceOver and the largest text size.

## Fine writing controls and compact reference · device test candidate

Open Pen adjustments with a Parallel pen. Compare 1.5 and 2.4 mm, then use plus and minus for 0.1 mm increments. For round pens the increment is 0.1 pt. Fine widths now occupy more of the slider. The selected Parallel size shows a checkmark. Scroll the controls with large text and confirm Close pen adjustments stays visible.

Choose a very light ink, then a dark ink. Confirm the sample and practice surface choose contrasting paper while preserving the actual ink color and opacity. Compare the next mark on the notebook separately. Previous practice marks may have different contrast after changing the ink.

Dock a selected passage above the notes. Collapse reference should free height while keeping its title, Quote actions and Return to passage available. Expand it again. Use Quote actions to resize the text area or float the passage. Repeat with larger text and both notebook edges.

Device acceptance is pending. Compare the writing line and actual Pencil behavior on the same iPad.

## Page settings and study library · device test candidate

Open Page settings. This page changes the selected page. New pages sets future defaults. View contains zoom and the book–notebook layout. From View, open Interface and tool preferences. Confirm the sheet closes before Settings opens. Change a future paper default, create a page and verify previous sheets remain unchanged. Applying finish to existing sheets still asks for confirmation.

Open the Library. The featured session shows its cover, saved chapter when available and selected notebook page. Tap Resume study to open the saved pair. Return and choose Open notebook only. With the original book absent, confirm the notes remain accessible and recovery guidance is visible. Try a different library space, an empty library, list view, search and favorites.

Repeat with larger text. The shelf uses list presentation at accessibility sizes and older sessions stack vertically. Compare Page, Companion Pad, timer and command panels in dark and light appearance, Increase Contrast and Reduce Transparency. Watch for clipped controls and overlays covering the writing line.

Domain checks passed locally. Native interface, actual Pencil input and perceived performance remain pending on iPad.

## Pen adjustments and practice · device test candidate

Choose a Fountain or Parallel pen. Open Pen adjustments from the floating palette. Change width and opacity, close the panel, change tools and reopen it. For Parallel, compare 1.5, 2.4 and 3.8 mm. Existing marks must keep their shape and opacity. Undo the adjustment and check the next stroke. Reopen the notebook and verify the chosen settings.

Use Nib and Pencil response to open the selector. Compare its current-pen sample with the selected width, nib angle, ink and opacity. Expand Pencil response and try the practice surface. Switch between response profiles and verify their saved values. Practice must leave the notebook and its undo history intact. Repeat in portrait and landscape with larger text.

In a compact or Calm palette, hold the handle for Pen adjustments. The favorites palette reserves one slot for adjustments when six or more slots fit. Brush and PencilKit controls continue through their existing tool editors. Actual Pencil feel and native interface checks are pending.

## Floating study controls · device test candidate

Open notes beside a book and compare the width shown for each preset. Narrow the window until Study and Write show the same space. Expand from Page settings, then restore the split. Try the other edge and the stacked portrait layout.

In Notes actions, compare floating and docked controls. Write three lines at the same zoom in each layout. Check both ends of the line and try Hide tools while writing. Switch apps mid-stroke and confirm the controls return. With a passage floating, try Move tools or dock the passage from Notes actions. Choose Page only and Return to study. Check the same passage, notebook page and zoom. Repeat with larger text and VoiceOver.

## Writing space and linked notes · device test candidate

Open Page settings with a book and notebook. Compare Read, Study and Write, switch sides and pull the tab inward. Interrupt a divider or palette drag by switching apps. Check that neither control stays displaced. Try Increase Contrast and Reduce Transparency with a floating passage over handwriting.

Quote the same passage twice. Check for two notes and one book mark. Fill a page, quote again and undo the new page. Try a read-only notebook and check that a refused quote leaves no new mark. Return to the book from the note editor and the quotes menu in a narrow window. Confirm the passage is visible.

## Reading and writing performance · device test candidate

Choose Reading and writing in Smoothness check. With a book and notebook side by side, write long connected words, hold a line to straighten it, erase and undo. Open a quote with one note and another with several linked pages. Change text size and try again. Repeat in portrait. Compare timing and perceived lag separately on the same iPad. Check that wet ink matches the final outline and late pressure updates leave no gaps at joins.

## Paper and ink · device test candidate

In Page settings, compare Cotton and Laid at Off, 50%, 100% and 150%. Check one page first. Set a different default, add a page and verify the original. On a disposable notebook, apply finish and grain to all pages and undo. Reopen and compare the canvas with a thumbnail and exported PDF.

With Natural strokes enabled, compare fast joins and slow, firm downstrokes using the fountain and dip pens. Turn off ink depletion, write a paragraph, then turn it back on. Compare a saved favorite with a changed ink color, opacity and width.

## Favorite pens · device test candidate

In Write, save three pens of different colors and widths in Manage presets. Pin them, reorder with Edit and enable Favorites palette in Write. Tap each pen after using the eraser and highlighter. Check its width, opacity, color and target layer. Try a narrow split and drag the palette to the left and right. Hold the handle for all favorites. Turn on Hide tools while writing and write to the edge. Check that the page stays still and the palette returns after a pause.

## Reading and floating passages · device test candidate

- Pin a passage, tap the quotation marks and choose Float passage. Drag its title, resize from the lower corner, scroll the excerpt, then fold and dock it. Rotate the iPad and try a narrow window. Verify that writing outside the panel still works and that the last line remains accessible.
- Tap the book title to open an adjacent chapter or a linked note. Check the return path with Back. In the reader typography settings enable Hide progress and ribbon with controls. Test scrolling and page turns with Reduce Motion and VoiceOver.

## Natural strokes · Pencil test candidate

In Pen and brushes, expand Pencil response and choose Calligraphy. Try a dip or fountain pen with Natural strokes off, then on. Use Find my pressure and write “minimum” and “illuminate”. Apply the result, then try a quick sentence. Compare the first touch, thin joins and lift at 1× and 3×. Enable Preserve corners and check small zigzags. Compare with the Parallel pen at 40° and check that the edge remains flat. Switch profiles and back. Reopen the page and compare it with a PDF export.

## Study and handwriting · device test candidate

- Select text and choose Pin passage. Write across the full width, resize the strip and return to the book. Try Notes on the left in Page settings.
- While a passage is pinned, tap the quotation marks and choose Writing zoom. Turn on Automatic writing advance. Write three lines each at 1.5×, 2.5× and 5×. Compare Next line with an automatic return. Open Page overview, tap a line and check the writing area expands again.
- Pan and magnify a single page. Enter Writing zoom, choose a line, then exit. Check that the normal view returns. Reopen Writing zoom and check the line and magnification. Repeat with a second page and with the same notebook beside two different books. Background the app and reopen. Hold Previous line to return to the top.
- Try Annotate to add a quote and write beside it. Link to note connects a text note on the current page. Test two linked pages and Open note.
- Switch between Writing, Calligraphy and Drawing in Pencil response. Compare slow curves and fast joins on the practice pad. Switch back and check your settings.
- Try Graphite and Midnight. Reopen the same notebook with two books and check each writing position. Test a link from an exported highlight with the app closed and open.

## Reading workspace · candidate for device testing

- From Continue, use Book and notes to reopen a reading notebook alongside its book. In Page settings choose Read, Study or Write. Drag the divider, pinch to zoom, then reopen the pair. Check the passage, divider and zoom. Try Expand notes and Restore split.
- Hold the floating toolbar and turn on Hide tools while writing. Write several short words and pause. Tools should return without moving your page.
- Compare This page with Notebook defaults. Add a page and confirm that earlier pages keep their paper and size.
- In the Parallel pen practice area, start at 2.4 mm and 40°. Try Preserve corners and Continuous hairlines. Compare Fixed, Relative and Follow with a Pencil Pro. Write “minimum” and “illuminate” and check open loops, thin joins and sharp turns. Test undo, erasing, reopening and PDF and image export on a disposable page.

**Compatibility** Older builds may be unable to open a whole ink layer containing continuous strokes. Test on a new page. Turning off the option affects future strokes only.

## Next build · Reading hardening (Phase 1)

**New in this build**
- **Highlights hold on:** each highlight remembers the words around it. When a book is read again from its file, highlights are found again by their words, even with small changes; ones that cannot be found are listed under **Unanchored** in Highlights and bookmarks instead of being dropped or attached to other words.
- **Notes on highlights:** Add note on any highlight in Highlights and bookmarks.
- **Export highlights and notes:** Highlights and bookmarks › Export: Markdown, Markdown for Obsidian, JSON (W3C Web Annotation) or CSV. Each passage links back to its place in the book. **Import highlights (JSON)** brings an export back.
- **Five highlight colours** (Orange is new) and a **Black** theme for OLED screens.
- **This book / All books** in Text and font, and a way back to the settings for all books.
- **No duplicate books:** importing the same file again opens the book you already have; a book with nearly the same title and author asks first.
- **Feature walkthrough:** Take the tour, from the welcome card, Settings › Help or the command palette, walks through writing, pages, reading, finding things, the companion pad and backups a step at a time, and picks up where you left it.
- **Settings where you look for them:** Apple Pencil (formerly Pencil quick actions) now opens with Pressure, Find my pressure, Squeeze and Pencil cursor; What's new is in Help; Ribbon bookmark, Page edges and Open the cover are in Notebook › Layout; Haptic feedback is in Appearance › Workspace.
- **Easier to use:** every slider has a name for VoiceOver, the focus timer's digits grow with larger text, Reduce Motion calms the remaining slides, and the interface uses US spelling.

**Known limits:** books imported before this build are not checked for duplicates. Please check exports open well in Files, Obsidian and Numbers.

## 0.2.0 · E19 staying organised and E20 the companion pad

**New in this build**
- **Capture:** the tray on the tool island (also More › Work and a Pencil shortcut) opens a fresh page in an Inbox notebook. Write the thought and tap Done · back to … to return to your page.
- **Now:** More › Work › Now lists today's routines, tasks due today, then Still open and Later. Tick with the Pencil; a task's menu sets a reminder (in an hour, this afternoon, this evening, tomorrow morning, pick a day), moves it to Later, breaks it into steps (only the next step shows) or opens its page.
- **Reminders** arrive as notifications that open the task's page. Grimoire asks for permission the first time.
- **Routines:** Settings › Organising and calm › Routines. Short lists for chosen weekdays and morning, afternoon or evening; ticks reset each day.
- **Focus timer:** drag round the ring or tap 10, 25 or 45, then Start. A quiet notification when it ends.
- **Where did you stop?** Leaving a notebook for the Library asks for one line; it is shown on the notebook's Continue card and when you come back. Skip or Don't ask again.
- **Calm mode** (Settings › Organising and calm): fewer tools on the island and in the bar, a softer purple, no animations, sounds, cover or tips.
- **Lock the layout:** the tool island and the pad stay put; touch and hold a handle to lock or unlock.
- **Companion pad:** six buttons and a dial for your other hand. Hold Erase, Lasso, Pick a color, Highlight, Second ink, Straight lines, Move the page (the Pencil pans and turns pages), Thinner, Thicker or On a new layer and the Pencil does that until you let go; tap buttons undo, redo, swap inks, go back to the last tool, turn pages, Capture, Now, the timer or hide the tools. The dial changes size, opacity, zoom, undo history, pages or the Parallel nib's angle; tap its middle to change what it turns. Writing, drawing and reading keep their own buttons.
- **Capture and Now widget:** the small size opens a blank Inbox page, the medium adds Now.
- **Backups** now carry tasks' reminders, Later and steps, routines and stop notes; restoring adds them without changing what is already here.
- **A more visual graph** (Links and backlinks › Graph): nearby pages are small pictures of the page itself, in a frame of their notebook's colour, with the page you are on glowing in the middle. Links curve and take the colours of the pages they join. **Pictures** turns the page pictures on or off; **Tags** adds a diamond for each tag two or more pages share, linked to those pages. Drag a page to move it; pages glide to their places when the view changes (not in Calm mode or with Reduce Motion). The expand button opens the graph full screen. Labels sit on small pills so they stay readable.
- **Sorting pages later:** in Page overview (Pages panel, grid icon) tap **Select**, choose pages, then **To the start**, **To the end** or **To a notebook** (one of yours or a new one, named there). Dragging one of the chosen pages moves them all. Each page's … menu in the Pages panel also has Move to the start or end and Move to a notebook…. Undo in the message brings pages back.
- Settings › Help has Staying organised and Companion pad pages.

**Known limits**
- Task details (reminders, Later, steps) are kept in the library, not in the page: copying a page to another notebook does not take them along.
- The widget cannot list today's tasks (it cannot see the notebooks); Now opens the list in the app.
- Move the page pans and flicks pages; pinching still needs two fingers.

**Notes beside the book: room for both**
- The book no longer sits under the notes: when the notes slide in, the book is set again in the space left, at the same place, as turning the iPad does. Before, the panel hid the right side of every line (and most of the right page in landscape).
- The notes page keeps the zoom you give it when you turn or add a page, and when you drag the panel's width; a page wider than the panel starts at its left edge. Fit goes back to the whole page.
- Quote to notes puts the quote below everything on the page, handwriting included, or on a new page after it when there is no room. Before, it only looked at typed text and could land on top of your writing.

**Writing: lighter and steadier**
- Lifting the Pencil does far less work: only the new stroke is saved anew, not every stroke on the page, and the workspace no longer redraws twice per stroke to say "Saving…" and "Saved". Busy pages should keep up with quick handwriting.
- A long stroke is drawn in smooth curves as you write, as it will look once lifted, so its shape does not jump when the nib leaves.
- See-through inks (highlighter, a dip pen running dry) no longer show dark spots along a long stroke or at the tip.
- Smoothing follows the hand's speed on the glass, so the small page beside a book is as steady as a full page, and zooming in no longer adds lag.
- Settings › Drawing › Steadiness sets how much slow, careful lines are steadied.
- Settings › About › Smoothness check now also reports pen lifts: how long each lift of the Pencil kept the app busy (median and slowest), and how much of that was saving. Under 8 ms is within one frame.

**Writing feel (E21)**
- **The eraser goes back to the pen:** after erasing in your writing, lift the Pencil for half a second and the pen is back. Erasing in quick strokes keeps the eraser. Touch and hold the eraser for **Keep the eraser on** (it stays until you choose the pen) and **Erase whole strokes**. Both switches are in Settings › Notebook feel. Drawing layers and brush erasers are unchanged, and a pad button that holds the eraser still lets go as before.

**Quotes, the book and the notes**
- The notes bar has a quote button listing the quotes on the page; tap one to turn the book back to its passage.
- In the book, quoted passages keep their soft purple mark. Select one and choose **Open note** (or Open note in Marks) to show the page with the quote.
- **Endless notes page:** + in the notes bar offers Page or Endless page, and Aa has an Endless page switch. Quotes on an endless page make it longer instead of starting a new page.
- **Drag a passage into the notes:** select text in the book and drag it onto the notes page. It becomes a quote where it is dropped, linked to the book, and the passage gets the quote mark. In continuous or spread layouts it goes below what is written.
- **Notes follow the book** (Aa in the notes bar, on by default): when the book reaches a quoted passage, the notes turn to the page with its quote, unless you wrote in them in the last 30 seconds. Undo in the message turns them back.
- **Notes below the book** (Aa in the notes bar): with the iPad upright, the book sits on top at full width and the notes below; drag the top edge for the height. The notes page fits its width, so it stays large enough to write on.

**Notes beside the book**
- The notes panel's bar has Adjust page (Aa): zoom out, fit and zoom in, the paper (Blank, Ruled, Grid, Dotted) and the size of its lines, with − and + or Narrow, Standard and Wide. Calligraphy guides and Page setup open from it too. Pinching zooms the notes page as well.

**Parallel pen and guides**
- Turn the nib with the barrel now works between strokes and in the hover preview: the nib starts at its chosen angle as you hold the Pencil when you pick the pen, and turns as you twist. Before, only a twist during a stroke counted, and the hover never turned.
- The calligraphy guides follow the Parallel pen: picking another size resizes them in nib widths. Guides › Follow the Parallel pen turns this off.

**Writing feel**
- Strokes are kept as smooth curves through the Pencil's samples instead of straight segments between them, so loops and turns stay round at any zoom.
- Pressure settles over about 25 ms and the width can change only as fast as a nib's could, so edges no longer ripple with the Pencil's force jitter.
- The plain pen keeps at least 45% of its width under a light hand, instead of thinning to a quarter.
- New pens in Pen › Real pens: Ballpoint, Sketch pen and Inker (the last two taper in as they land). Parallel pen › Dry, streaky ink.

**New page templates**
- Work › Stand-up: what to say at the daily, with lines for ticket keys (the project key you type carries to the next stand-up), blockers and small details, and To look into as checkboxes so they appear in Now.
- A new Planning collection: Weekly plan, Brain dump, One thing today and Habit tracker.
- Add starter templates now only adds the ones you don't have, so a restyled starter is never replaced.

**Please check on iPad**
- Capture from a notebook, write, tap Done · back to …: you should be on the same page.
- Add "- [ ] something" on a page, open Now, set a reminder in an hour (or pick a time a few minutes away) and tap the notification.
- Hold Erase on the pad and write: it erases; let go: it writes. Try the dial for size.
- Lock the layout and try dragging the island and the pad.
- Hold Straight lines and draw; hold Move the page and drag with the Pencil; turn the dial on Zoom.
- Add the Capture and Now widget and tap it with the app closed.

## 0.2.0 · E16 the book (in progress)

**New in this build**
- Your place is kept between chapters: pulling past the last page opens the next chapter at its start, and pulling back past the first opens the previous chapter at its last page. Before, the page's bounce could land you on the wrong page, which was then saved.
- Your place no longer creeps back when the page changes size: rotating, Split View, notes beside the book, and font or margin changes all return to the exact place you were reading.
- Real pages for the whole book: pages are now the default, and once Grimoire has counted the book's pages for your type and screen (a few seconds, in the background, the first time), the footer reads "page 112 of 384". The numbers stay until you change the type or the page size, and are kept for next time.
- The contents show each chapter's and section's page, and Go to page takes you straight there. While scrubbing, the preview shows the page too.
- The old volume: in Type, **Set like an old book** turns on Old paper (a warm page with a faint grain), Hoefler Text, indented paragraphs and **Old book details**: each chapter opens lower under an ornament with a red first letter, breaks are marked with a leaf, numbers are old-style, and in pages the chapter sits at the head of each page with the page number at the foot, a soft shadow at the spine and the edges of the pages read and still to read. Each part can also be set on its own.
- The book first: opening a book fills the screen, without the notebook's toolbar. A tab at the right edge (tap it or pull it left) asks which notebook to slide in: the book's own notes, the notebook open now, recent ones or another from the Library. The notebook slides over the book with its own small bar (undo, redo, pages, add page, hide); drag its left edge to choose how much it covers, and the width is kept. The book's pages stay as they are underneath. Quotes go to the notebook that is open. Opening a quote in its book keeps the notes open beside it.
- The book's controls fit any width: in a narrow pane, Reflowed and Original and the highlights list move into More, so nothing is cut off.
- Cleaner PDF books (for books imported from now on): a chapter's own running head at the top or foot of its pages is left out, not only the book's title; footnotes are set apart as notes after the paragraph running on their page instead of breaking into it; a decorated first letter rejoins its word; when the book's title is its only largest heading, chapters are found at the next level instead of in 25-page pieces; "Chapter 3" or "Part II" lines open chapters at any size; words split with soft hyphens are mended.
- Pictures and symbols in PDF books (for books imported from now on): the pictures on each page are kept and set where they stand, a small one level with a line is set in the line, and one that falls mid-sentence waits for the paragraph to end; logos repeated at the page edge and page-sized backgrounds under the text are left out. A symbol whose font gives it no Unicode name, or that no iPad font has, is drawn from the page and set in the line in the text's colour. Line art on a see-through background sits on white on a dark page.
- A narrow column is no longer stretched to justify: below about 45 letters a line it is set ragged, and up to about 60 it hyphenates more, so words are not spread apart.
- **Read the PDF again** (More, in a PDF book): the book is made again from the PDF kept with it, with the cleaner reflow, pictures and symbols. Highlights, notes, bookmarks and your place are found again by their words, also where a symbol is now a picture. A copy of the earlier book and marks is kept with it.
- The notebook beside a book sits on the book's paper colour instead of the grey desk.
- Go to page sits at the top of the contents, ready to type into; the keyboard no longer makes the book re-count its pages.
- What's new has pages for the book and the speed checks.
- **Settings › Help:** where everything is and how it works, by topic (the Library, writing and drawing, pages and paper, books, grimoire and work tools, Apple Pencil, keyboard, backups), with a search for the words on screen. Also in the command palette as Help.
- Polish: the same four corner roundings everywhere.
- **A calmer Library:** one light bar (folders, search, view and sort, Settings, + New, ×) instead of the dark tab strip and a second toolbar. The shelf shows its name, a line with the count and today's moon, Continue, then portrait covers with just the name under each. Tap a name, or touch and hold a cover, for its menu; Favorites moved into that menu and a small star marks the cover. + New holds Blank notebook, Daily log, Read a book, Moon journal and Import. The space chips (also in the sidebar) and the storage line are gone; the backup line appears only when a backup is due.
- **A calmer reader:** the top and bottom bars sit on the book's own paper with a fine rule instead of white bars and grey lines, and their icons take the page's second colour instead of purple. Close (×) moved to the top left; the subtitle is just the chapter's name. The footer says two things, the page and the time left in the chapter (the percent and the time left in the book are read out by VoiceOver on the scrubber). Empty Highlights and Search sheets explain themselves in the middle instead of a single grey line. The footer's chapter arrows are full-size touch targets.
- **A calmer page and toolbar:** the top bar is Library, the notebook's name (plain, not purple), undo and redo in the middle, then a Pages pill (2 / 5), +, Search, Export and More. The page arrows and the Page card icon left the bar (swipe or ⌘[ ⌘] to turn; the Page card is in More). The tool island is pen, highlighter, eraser and Lasso, then the current ink (ringed; tap for colours) and two recent inks; the chevron is gone: tap the pen in use for pens, brushes, size and opacity. More is eight rows: Page card, Page ›, Tools ›, Grimoire ›, Work ›, Notebook ›, Command palette and Page only.
- **Writing feels like a pen:** ink keeps up with the nib (the Pencil's next position is drawn ahead and replaced each frame), the start of a stroke is redrawn with the Pencil's corrected pressure (no blob or thin hook), slow lines are steadied and fast ones followed closely, the line ends exactly where the nib lifts, and long strokes stay quick.
- **Real pens and a Parallel pen:** in the pen popover, Fineliner, Fountain pen and Dip pen behave like their namesakes (speed, pressure, pooling, tails), and the Parallel pen draws with a flat nib at a fixed angle in 1.5, 2.4, 3.8 and 6.0 mm for blackletter. With Apple Pencil Pro the nib can turn with the barrel.
- **Pencil, a dip pen that runs dry, and blackletter guides:** the Pencil lays graphite on the paper's grain. The dip pen fades and thins as its ink runs low and is full again after a two-second pause (Settings › Drawing › Dip pen runs dry). Calligraphy guides gain Rotunda and Fraktur beside Textura, nibs up to 20 pt, and Match the pen, which sizes the guides in widths of the Parallel pen in use.
- **Hold to straighten, and pens that sound like themselves:** draw a line and keep the nib still for half a second and it straightens (keep moving to place its end). With writing sounds on, the pencil crackles, a dip nib catches now and then, and fountain and Parallel pens glide. The plain pen's line no longer shifts when you lift.
- **Shading, manuscript inks, a nib ladder and lighter pages:** tilt the Pencil to shade with the side of the lead. The colour wheel has ten manuscript inks (iron gall, vermilion for rubrics, ultramarine, verdigris and more). Calligraphy guides can mark a nib ladder at the start of each line. Finished strokes keep only the points needed to draw them as written (within a tenth of a point), so full pages draw faster and notebooks are smaller.
- **Pressure that fits your hand:** the new pens now follow Settings › Drawing › Pressure, as the plain pen did. Find my pressure (in the same place) has you write a few words as usual and sets the curve so your ordinary pressure sits half way; a dip pen then swells only when you press harder. The pens' look-ahead also follows Predictive preview.
- **Notes beside a book match the main bar:** the notebook's name, undo and redo, the Pages pill, + and Hide notes, at full touch size and in plain colours instead of small purple buttons with page arrows. The page starts at the top of the panel instead of floating in its middle.
- **Fixed: Escape now leaves Page only** on a hardware keyboard, as ⌃⌘F did.
- **Tidier menus and panels:** opening Pages or More closes an open colour, layers or thumbnails panel instead of leaving it underneath. Every item in the Pages menu has an icon. The colour panel's previous-colour half carries a back-arrow instead of the "Tap the left half to go back" line. Page setup's paper previews show their lines, grid and dots clearly (and a margin on Ruled).
- **Large text in the top bar:** at the accessibility text sizes the bar's title and page count stop growing at the largest standard size, so the bar keeps its shape; touch and hold any bar button for a large label.
- **Fixed: Go to notebook or page closed the app.** The notebook you are in heads the list of recent notebooks and is usually in it again; building the list stopped the app on the repeat. Other lists built the same way now keep the first entry instead of stopping.
- **Fixed: moon names between the quarters.** A day is named from the last real phase before it, so the day before first quarter is a waxing crescent, not waxing gibbous (Weekly review, Moon calendar).
- **Sheets behave the same way:** Done is always at the top right, Cancel (where changes can be thrown away) at the top left; Close became Done; titles are small and inline, so Page setup no longer starts with a large title. Settings' notes under each section are one or two short sentences; the details are in Settings › Help.

**Known limits**
- A highlight whose words changed in the new reading (not only a symbol) cannot be found again; how many were left out is shown, and a copy of the earlier marks is kept with the book.
- The notebook's pages keep their own paper; only the space around them takes the book's colour.

**Please check on iPad**
- In page-by-page reading with Slide turns, pull past the end of a chapter and back again a few times.
- Rotate the iPad and change the type size a few times on one page; you should stay on the same passage.
- Open a long PDF book in pages: after a moment the footer should show the page in the whole book. Close and reopen it: the number should appear at once.
- Compare the page number in the contents with the footer after going to that chapter.
- Open a book from its notes: it should fill the screen. Slide in its notes, another notebook and one from the Library; resize the panel; write a quote into each.
- In one of your PDF books, choose More › Read the PDF again and compare: chapters in the contents, running heads, footnotes, pictures and symbols. Your highlights and place should still be there.
- Try Set like an old book in portrait and landscape; hide the controls to see the running head and page number. Check the red first letter and the ornaments on Night.

## 0.2.0 · E15 speed measurements

**New in this build**
- Settings › About › Performance benchmark now also times the book reader on a long test book: setting and laying out three chapters, searching the book, and building its contents and progress.
- Settings › About › Smoothness check: choose what you'll do (writing, drawing, reading, turning pages, scrolling the Library) and for how long. Settings closes, a pill at the top counts down, and Grimoire notes how evenly the screen updates. The pill then shows a verdict; tap it for the full result and Copy.

**Known limits**
- The smoothness check measures when frames arrive, not how long ink takes to appear under the Pencil.
- Leaving the app ends a check early; results are kept until Grimoire quits.

**Please check on iPad**
- Run the Performance benchmark once, plugged out, and copy the results.
- Run a 30-second smoothness check for each of writing, drawing, reading a book and turning pages, then Copy all results.

## 0.2.0 · E14 widgets and Shortcuts

**New in this build**
- Moon widget for the Home Screen (small and medium) and the Lock Screen (round, rectangular and the line above the clock): today's moon, how much of it is lit, the next full or new moon and the next sabbat. Hold the widget › Edit Widget to choose the southern hemisphere. Tapping it opens the moon calendar.
- Continue widget: opens Grimoire at the notebook and page you were on; the medium size also opens the moon calendar.
- Shortcuts and Siri: Today's Moon (answers without opening the app), Continue Writing, Open Notebook, New Page from Template (in a notebook you choose or the open one) and Open Moon Calendar. Say "What's the moon in Grimoire" or "Continue writing in Grimoire".

**Known limits**
- Widgets cannot see your notebooks yet (that needs a shared app group), so the Continue widget does not show the page's name, and the moon widget has its own hemisphere setting.
- New Page from Template fills in the date, weekday and moon; other fields are left to fill on the page.
- Siri learns notebook names when the app opens; a new notebook may need the app opened once.
- The iPad app on a Mac is left for after 1.0.

**Please check on iPad**
- Add both widgets in each size; set the moon widget to southern and compare the sabbat.
- Tap each widget with the app closed, and with another notebook open.
- Run each Shortcut from the Shortcuts app and by Siri, with the app closed and open.
- Make a page from a starter template and from one of your own, in another notebook.

## 0.2.0 · E13 reading experience

**New in this build**
- Full-screen reading: the reader's header and footer float over the text. Tap the middle of the page to hide or show them; with "Hide controls while reading" on, they step aside when you scroll or turn. A thin line then shows progress and the time left.
- Scrolling runs on from one chapter into the next.
- Page by page: slide, curl or instant turns, swipes, wider tap zones (left third back, right third forward), "Tap anywhere to go forward", arrow keys, space and Page Up/Down, and one or two pages side by side.
- The footer shows how far through the whole book you are and the time left in the chapter and the book, learned from your own reading pace. Drag the scrubber to see the chapter at that place. Back returns you after any jump (contents, search, links, notes, scrubber, bookmarks).
- Contents shows sections inside chapters, where you are, and how much of each chapter you have read.
- EPUB lists, tables, small caps, note numbers and links are kept. A note number opens the note over the text; links go to their place; pictures open full screen to pinch or double-tap.
- Bookmarks: the ribbon button in the header (⌘D). They are listed with your highlights.
- "You were here": coming back after a while shows the sentence where you stopped.
- Text and font: indented paragraphs, hyphenation, a line length (margins grow on a wide screen), a large first letter, curly quotes and dashes, Dusk and System colours.
- More › Refresh from the original file… reads an EPUB again with the new reader, keeping marks, bookmarks and your place.
- Library cards show when a book was last read.

**Known limits**
- Books imported before this build gain lists, tables, links and notes only after Refresh from the original file (EPUB) or a new import. PDF books reflow as before.
- After a refresh, marks whose text cannot be found are left out; the earlier marks are kept in the book's folder as state-before-refresh.json. Quotes already in notebooks keep their old places.
- Table cells line up on tab stops; a long cell wraps under its row.
- The volume buttons cannot turn pages: iPadOS does not let apps use them.
- Small capitals need a font that has them; otherwise lowercase letters show as usual.
- Time left starts from a typical pace and settles as you read; skimming and long pauses are left out.

**Please check on iPad**
- Hide and show the controls by tapping, and by scrolling with the setting on and off.
- Scroll from the end of one chapter into the next and back; check the subtitle follows.
- Try each page turn, tap zones with and without "Tap anywhere", keys, and one or two pages.
- Refresh an EPUB with notes and lists; open a note, a link and a picture; check marks survived.
- Drag the scrubber, then use Back; jump from contents and search, then Back.
- Add and remove bookmarks; close the book for ten minutes and reopen it.
- Try each new text setting and Dusk/System in light and dark mode.

## 0.2.0 · E10 to E12: polish, grimoire extras, work and reading

**New in this build**
- Pencil practice (Settings › Apple Pencil): shows what the Pencil just recognised, with a sensitivity for the dial, sweeps, air gestures, loops and shapes. A gesture cheat sheet and this What's new tour are in Settings too.
- Updating pages in every notebook runs in the background with progress, a safety copy and Undo. A template edit left by quitting is offered back. Library spaces travel with backups.
- Mark text on Original PDF pages. Curves keep the stroke's pressure as a width per point. Loop selection works on moved and rotated layers. Choice fields take an Other value. Grids can become the page's paper, and print and export. Library search looks inside books.
- Moon calendar (More menu): each day's moon, the eight sabbats for your hemisphere and the pages made that day. Tap a day to open its pages or start one from a template.
- Correspondences (More menu): herbs, crystals, planets and colours to start, and your own tables with columns. Entries link to pages; share a table as CSV. Index pages can list pages whose field names an entry ("is in table") and show its columns; template choice fields can offer a table's entries.
- Figures… on the Pen and Grid tools: polygons, star polygons, vesica piscis, seed and flower of life, the seven planetary squares with a sigil traced from a word, and a letter wheel. Each is previewed, then added as editable curves.
- Actions (More menu): every checkbox from every notebook, ticked off there or on its page.
- Weekly review (More menu): the week's pages from every notebook, open actions and the moons; add it as a page.
- Reader › Highlights › Export: share highlights, underlines and quotes as Markdown, or add them as notes pages.
- Library and Continue cards show how far through each book you are.

**Known limits**
- Pages remember the day they were made from this build on; older pages do not appear in the calendar or the weekly review. The calendar shows the open notebook's pages.
- Actions reads typed checkboxes ("- [ ]" lines and the square stroke's box), not boxes drawn by hand.
- Figures are placed in the middle of the page; move or resize them with the lasso. Numbers and letters are drawn as outlines.
- Reading progress appears once a book has been opened in this build; the last read date is not shown yet.

**Please check on iPad**
- Tune each gesture in Pencil practice and feel the difference on a page.
- Update a template everywhere, then Undo.
- Open the calendar in both hemispheres; start a page on a past day.
- Add a column from a table to an index page; fill a choice field from a table.
- Add each figure, a Saturn sigil and a wheel sigil; edit one as a curve.
- Tick an action in another notebook, then open its page.
- Export a book's highlights both ways; check the progress on its card.

## 0.2.0 · E9 precision

**New in this build**
- Pen (precision mode › Pen): tap to place points, drag while placing to pull out handles. Drag any point or handle to reshape the curve, or drag the curve itself to add a point there. Tap the first point to close the shape; double-tap a point to switch smooth and corner. Add curve saves it as ink in one undo step.
- Edit a stroke: in the Pen, choose Edit a stroke and tap any ink on the page. Pen curves open with their points; freehand strokes become a few smooth points that follow the line. Save curve puts it back in place, same colour and width.
- Grid (precision mode › Grid): square, triangle or polar grids, spacing in millimetres, rotated with the axis slider and centred on Set origin. Strokes snap to the crossings; on a polar grid, a stroke that bows between two points of one ring follows the ring as an arc. Choose how many spokes it has.
- With Snap on, the Pen shows the grid and places points on it.

**Known limits**
- Curves have one even width; pressure is not kept when a freehand stroke is edited as a curve.
- Strokes on moved, rotated or hidden layers, and in linked components, cannot be edited as curves.
- The grid is a guide only: it is not printed or exported.

**Please check on iPad**
- Draw a shape with the Pen: smooth and corner points, a closed shape, and a point added on the curve.
- Edit a freehand stroke as a curve and save it; undo it.
- Draw on each grid; make a polar arc; snap Pen points to the grid.

## 0.2.0 · E8 books and templates polish

**New in this build**
- Search inside a book (magnifying glass in the reader, or ⌘F): case and accents are ignored, results are grouped by chapter with a line of context, and opening one selects the match so you can mark it at once.
- Highlights and underlines made in the Reflowed view now show on the Original PDF pages. Contents, search and the highlights list work in Original too.
- Page by page: the book button next to Aa lays the text out in pages you swipe or tap at the edges to turn, two side by side in a wide landscape reader. Pull past the last page for the next chapter. The footer shows the page.
- Portable backups now include books (reading place, marks, pictures, original PDF) and imported fonts. Restore adds what is missing and never replaces a book you already have.
- Read reflowed: a notebook imported from PDF can become a reflowed book read beside it (book button in the top bar, or the command palette). Your notebook's pages and writing stay; Open this page in the book jumps to the page in view.
- Template fields can be a line, a long text or a choice from a list, set in Save as template. The Correspondence and Divination starters pick their kind and method from a list; the Page card shows choices as a menu.
- Edit template (touch and hold a template): its page opens in the notebook with placeholders as typed. Restyle, move boxes, draw or add components, then Save template from the banner.
- Template thumbnails show the page as it will look: drawings, components and paper, with fields showing their names.
- After saving or editing a template, update the pages made from it in every notebook, or only this one.

**Known limits**
- Search and highlights on Original pages need text in the PDF: scanned pages without text cannot be reflowed or searched yet.
- A highlight shows on the original only where its text can be found again; tables and columns may be missed.
- Marks are made in the Reflowed view; Original shows them but cannot make them.
- Page by page lays out one chapter at a time; a chapter taller than 2,000 pages is cut short.
- Choices are picked from the list only; a value not listed stays until changed.
- Updating every notebook reads each notebook in the Library and can take a moment.

**Please check on iPad**
- Search a long book; open a result and highlight it.
- Highlight in Reflowed, switch to Original and find the mark.
- Read a chapter page by page in both orientations; turn into the next chapter.
- Make a backup, restore it on a copy and open a book and an imported font.
- Turn a PDF notebook into a book and open a page in it.
- Save a template with a choice field; edit a starter template; update pages in every notebook.

## 0.2.0 · E7 interface and Pencil shortcuts

**New in this build**
- Floating tool island: pen, nib, highlighter, eraser, colours and recent inks float over the page. Drag the handle anywhere (it snaps to the edges); double-tap it to return. Touch and hold for bottom, left, right or back to the top bar (Settings › Workspace › Floating tools).
- Page card (sidebar button in the top bar): page name, its template with Update from template, fields to edit, the date, weekday and moon it was made under, tags, the book, index settings and the pages that link here.
- Library spaces: label a notebook Work, Reading or Grimoire from its ⋯ menu. Chips and a sidebar section filter by space; Continue cards show your latest notebooks; quick starts open a Daily log, a book to read or a Moon journal; today's moon sits by the title. Imported books are labelled Reading.
- Squeeze menus per context: writing, drawing and reading a book each have six actions (Settings › Apple Pencil), including Page from template, Page card, Read the book and Draw a command.
- Squeeze and hold: roll the Pencil like a dial for brush size or undo history, one tick per 15°; sweep sideways above the page to turn it.
- Double-tap can be set separately for writing and drawing.
- Draw a command: a square adds a checkbox, an arrow opens links, a loop selects, a crescent writes today's moon, a line starts a section, a zigzag undoes. Sigils: draw your own symbol two or three times and give it an action (a template page, a page such as an index, or a shortcut).
- Hold the Pencil flat over the page to see the writing guides; the hover cursor sharpens as the tip nears.
- Hover still over a quote for its paragraph in the book, or over an index line for that page's fields.
- Air gestures, held high: a quick sideways sweep turns the page, a small loop opens quick actions.
- Ticks in Apple Pencil Pro: dial steps, ruler and protractor snaps, lasso right angles, gestures.
- Barrel roll now turns imported brushes whose tip follows the Pencil's direction; Brush Studio's roll toggle overrides it.

**Known limits**
- Roll, squeeze-hold sweeps, previews and air gestures need hovering; the dial works only within hover range.
- Recognition, sweep and loop thresholds are tuned in tests, not yet on your hand.
- Lasso by loop ignores a moved or rotated layer's transform. Index previews can be one row off after a wrapped line.
- Spaces are stored on this iPad, not in exported notebooks. Ink does not snap to ruling, so there is no tick for it.

**Please check on iPad**
- Move the tool island around; open the Page card and edit a field and a tag.
- Label notebooks and use the space chips, Continue cards and a quick start.
- Squeeze-hold and roll to resize, and sweep to turn pages; try each squeeze menu.
- Draw each built-in command, record a sigil for Spell or ritual and draw it.
- Hold the Pencil flat; hover over a quote and an index line; try a high sweep and a loop.
- Roll the Pencil with an imported textured brush and watch the hover tip.

## 0.2.0 · E6 books

**New in this build**
- Books in your own font and size: Import > Book to read takes an EPUB or a PDF and turns it into reflowable text, then makes a notes notebook for it that opens on a Book card with the book beside the page. The Read button in the toolbar opens or closes the book.
- PDFs are rebuilt line by line: running headers, footers and page numbers are dropped, headings found by size, paragraphs rejoined across lines and pages, and words split at line ends mended. Original shows the PDF's own pages.
- Text and font (Aa): font (a built-in set, or Add your own font… for .ttf and .otf files), size, line spacing, margins, justify, and paper, white, sepia or night pages. Use for every book sets the default.
- Select text for Highlight (four colours), Underline, Quote to notes or Remove mark. Marks stay on the right words whatever the font or size. Highlights lists them; swipe to delete.
- Quote to notes puts the passage on the current page with the book, chapter and page, and sets the page's Book property. Tapping the quote's text box shows Open in book.
- Index pages: Pages panel > From template > Index page… lists this notebook's pages made from a template or matching their properties (is, contains, is filled in), showing the properties you choose, sorted or grouped. The list is written on the page and refreshes when you open it; the banner opens any listed page or edits the index.
- Pages made from a template keep the date, weekday and moon they were made under as properties.
- Update pages from a template: after saving a page over its template (Replace), Grimoire offers to update this notebook's other pages made from it. Paper, text box placement and style, new parts and linked components follow; your writing stays. Touch and hold a template for the same.

**Known limits**
- Scanned PDFs have no text to reflow; text recognition for them comes later.
- Multi-column pages, tables and footnotes in PDFs may come out jumbled; use Original for those pages.
- The reader scrolls one chapter at a time; there is no search inside a book yet, and highlights are not shown in Original.
- Books and imported fonts are not in portable backups yet. PDF notebooks imported before this build cannot switch to reflowed reading.
- Typed changes to an index list are replaced when it refreshes. An index covers its own notebook.

**Please check on iPad**
- Import an EPUB and a PDF you are reading. Change the font, size and page colour, then highlight and quote a passage; tap the quote and Open in book.
- In the PDF, switch between Reflowed and Original and check the page matches.
- Add one of your own fonts.
- Make a few Spell or ritual pages, then an index page grouped by a property.

## 0.2.0 · E5 templates and components

**New in this build**
- Page templates: in the Pages panel, From template > Page template… (or Add page from template in the command palette) lists templates by collection: Work, Books, Grimoire or your own. A template makes one page, after the one you are on; the notebook's other pages are untouched.
- Save as template…: in a page's menu in the Pages panel (or Save page as template in the command palette). Choose a name and a collection. Build templates from your components: insert components from the asset library (linked copies stay linked, so changing the component changes it everywhere), add text boxes and paper, then save the page.
- Fields: text written as {{Book}}, {{Intent}} or any name becomes a field you fill in when the page is made; the page before offers its values again, so chapter notes keep their book. {{date}}, {{time}}, {{weekday}}, {{moon}} (the moon phase), {{page}} and {{notebook}} fill themselves in.
- Properties: a page's fields are saved on it. Search finds them (search for Dune or Book: Dune), and Properties… in the page's menu shows and edits them, or adds your own.
- Starter templates: Add starter templates in the template list adds Meeting, Daily log, Book card, Chapter notes, Quote, Spell or ritual, Correspondence, Divination and Moon journal. Restyle one, then Save as template with Replace turned on.
- Rename, move to another collection or delete a template by touching and holding it.

**Known limits**
- Saving a page made from a template puts its fields back in the boxes that had them; text typed into those boxes is not kept in the template.
- The moon phase uses the average lunar cycle and can be a day out.
- Index pages that collect pages by property (for example every page for one book) come with E6.

**Please check on iPad**
- Add the starter templates, make a Chapter notes page, then another: the second should offer the same book.
- Make a component, place it on a page with a {{Intent}} text box, save the page as a template in a new collection, and insert it.
- Search for a value you typed into a field.

## 0.2.0 · E4 brushes and painting

**New in this build**
- Truer Procreate brushes: flow now imports (current brushes store it under a new name, so every brush came in at full flow), grain depth imports from current brushes, opacity stays between the brush's minimum and maximum, and shapes stamped several times in one spot keep their strength. Flat nibs with a fixed angle, such as Parallel Clean Tilt, are no longer turned an extra quarter.
- Import report: after importing a Procreate set, the message lists the settings Grimoire does not reproduce yet and how many brushes use each. Brush Studio > Properties > Not carried over explains each one for the open brush.
- Hover shows the brush tip: holding Apple Pencil above the page shows the tip itself, filled with the ink and turned as the nib will be, for brushes with a shaped tip and for flat-nib vector ink.
- Flat-nib vector ink: in Brush Studio > Properties, Rendering method > Solid vector approximation now keeps a flat nib (parallel and broad-edge pens) as sharp outlines that turn with the Pencil, thick across the nib and a hairline along it.
- Vector ink erases as you move instead of when you lift the Pencil.
- Fill on any layer: a layer's menu > Fill… fills the area you tap with the current colour, sampling that layer or all visible layers, with Grow to tuck the fill under line edges, placed above or beneath the layer.
- Colour adjustments for any layer: a layer's menu > Adjust colours… has hue, saturation, brightness, contrast, exposure, curves (shadows, midtones, highlights), a two-colour gradient map with strength, blur and sharpen. Ink and vector layers become an image when applied; Undo restores them.

**Known limits**
- Not reproduced from Procreate yet: brush blend modes, wet mixing (an approximation is in Brush Studio > Wet mixing), grain brightness, contrast and blend mode, intense glaze and blending rendering, touch tapers, and colour dynamics.
- Brushes saved in Grimoire before this build keep their old settings; Brush Studio > Restore original settings reimports them. Brushes used straight from an imported set update by themselves.
- Vector flat nibs have no grain or taper and erase as round ink.

**Please check on iPad**
- Parallel Clean Tilt: write the same word as in Procreate and compare thick and thin strokes; then switch it to Solid vector approximation and compare again.
- Hover over the page with Parallel Clean Tilt and turn the Pencil.
- Erase vector ink and watch it go as you move.
- Fill an enclosed shape on an ink layer sampling all visible layers, then try a gradient map on a drawing layer.

## 0.2.0 · E3 layouts and windows

**New in this build**
- Endless pages: Notebook tools > Endless page (or the command palette). Writing near the foot of an endless page adds about half a page of room below, and Undo takes the room away with the stroke. Add space below (in the page's menu in the Pages panel, Notebook tools or the command palette) gives any page more room. Everything already on the page stays where it is, including moved or scaled layers and images. The page stays at its top on screen as it grows.
- Two notebooks side by side: Open in new window (in a notebook's menu in the Library, or More > Open in new window for this one) opens a second Grimoire window; use Split View or Stage Manager to put them side by side.
- One notebook in two windows: both show it, but one edits at a time. The other follows each change live and shows a banner; tap Edit here to switch which window edits. Each window keeps its own page, so you can read one page while writing on another.
- Drag between windows: drag a page from the Pages panel onto a page in another window to copy it into that notebook after the page shown. Drag a layer from the Layers panel onto a page to copy it there. Photos and text dragged in from other apps land as an image or text layer.

**Known limits**
- A page with an image mask on a layer, or a PDF page, keeps its size. A page stops growing at the largest size its resolution allows (about five A4 pages long at 300 DPI); lower Page settings > Resolution for longer pages.
- A window following another can turn pages but not write; Edit here hands editing over.
- Dropped layers land as a copy above the current layer, not at the drop point.

**Please check on iPad**
- Make a page endless, write down the page until it grows twice, Undo, then export a PDF.
- Open a second notebook in a new window, put the windows side by side, and drag a page and a layer across.
- Open the same notebook in both windows, write in one and watch the other, then tap Edit here.

## 0.2.0 · E2 pages and paper

**New in this build**
- Custom paper: Notebook tools > Paper template > Custom paper for every page… (from Photos) or Custom paper from Files…. A scanned or photographed sheet, such as a paper texture, fills every page, including pages added later, thumbnails and exports. It is saved once however many pages use it. Custom paper for this page only… is still there, and Remove custom paper from every page takes it off.
- Handwriting on sticky notes: open a note and choose Write to write on it with Apple Pencil, with an eraser and Clear. Typed text and handwriting can share a note; the writing scales with the note.
- Text boxes: Insert > Text (or Add text box in the command palette) puts a box on the page and opens it for writing. Buttons for bold, italic, heading, subheading, bulleted and numbered lists and plain text, or type Markdown-style marks (# heading, **bold**, *italic*, - item, 1. item). Choose serif, sans, hand or mono type, size, alignment, width and colour. Move a box with Transform. An older text layer becomes a box when you open it.
- Table of contents: in the Pages panel, a page's menu has In contents > Chapter or Section (also in Notebook tools and the command palette). More > Contents lists them with page numbers; tap one to go there, or Add contents page to put a contents page at the front.

**Known limits**
- Chapter and section titles are page names; rename pages to change them. A contents page is a snapshot; add a new one after changing chapters.
- Text boxes are edited in a sheet, not directly on the page.

**Please check on iPad**
- Choose one of your paper textures for every page, add a page, export a PDF, and check the file size stays sensible.
- Write on a sticky note, resize it, and check the writing in a PNG export.
- Make a text box with a heading, a bulleted list and bold words, in Dark Mode too.
- Mark two chapters and a section, open Contents, and add a contents page.

## 0.2.0 · E1 everyday editing

**New in this build**
- Copy, cut and paste: lasso some writing or drawing (Transform > Lasso) and use Copy, Cut, Duplicate or Delete under the selection, or ⌘C, ⌘X, ⌘D. With nothing lassoed, Copy takes the whole current layer. Paste (⌘V, More > Paste, the Lasso panel or the command palette) puts it on a new layer above the current one, on any page of any notebook; pasting again on the same page steps each copy a little down and right.
- Paste from other apps: a copied photo becomes an image layer (up to 2048 pixels on a side) and copied text becomes a text layer. Copying in Grimoire also puts a picture of the selection on the clipboard for other apps.
- Selection handles: a lassoed selection has a square corner handle to resize it and a round handle above it to rotate it, with Apple Pencil or a finger. Rotation settles on right angles. Apply keeps the change, as before.
- Highlighter erasing: the eraser also lifts highlighter marks from the page while you erase your writing on any layer, and both undo together.

**Known limits**
- Copy and the selection actions work with ordinary lasso selection, not Pixel selection.
- Highlights on a highlighter layer that has been moved or scaled as a whole are erased where they were originally drawn.

**Please check on iPad**
- Copy part of a page, paste it into another notebook, then paste a photo copied from Photos and text copied from Notes.
- Resize and rotate a selection with a finger on the handles, then Apply and Undo.
- Highlight a line, erase the writing beneath it, and check one Undo brings both back.

## 0.2.0 (97) · resolution update

**New in this build**
- 600 DPI: Page settings > Resolution and the PNG export sheet now offer 600 DPI. An A4 page at 600 DPI is 4961 × 7016 pixels and US Letter is 5100 × 6600, for print-quality exports and painting. Pages can be up to 16384 pixels on a side and 36 megapixels in all (an A3 page fits at 300 DPI, which it did not before).
- Sharper canvas: on iPads with 8 GB of memory or more (including iPad Air with M4) the page on screen can use almost three times as many pixels as before, so it stays sharp with many layers and when zoomed in. iPads with 6 GB use twice as many; others are unchanged. What you export is always full resolution.

- Graph (Connections > Graph): pages are dots and links are lines, arranged so linked pages sit together, coloured by notebook, with the current page in the middle. Show this page's links, two steps out, or every linked page in the library. Tap a page to highlight its links and Open it or Center on it; type to highlight matching pages; pinch and drag to move around, and Fit graph to return.
- Faster Library: it reads each notebook's title, page count and tags without decoding its drawings, and does so in the background, so it opens and scrolls without pausing; covers read only the cover or first page.
- Faster panels: page, layer and link thumbnails are remembered while the page is unchanged, so the Pages and Layers panels reopen at once. Recently used notebooks stay in memory, so saving no longer re-reads the whole notebook, and Connections reads other notebooks' links without their artwork.

- Paper finish (Page options > Paper finish): Smooth, Cotton, Laid, Parchment or Kraft, each with its own tint and a faint grain that zooms with the page and appears in thumbnails and exports. Tap a finish for the whole notebook (new pages use it too); touch and hold for this page only.
- Page curl: drag a page's corner or outer edge with a finger and the page lifts and folds back, showing the next page beneath; let go past a third of the way, or flick, to turn it. The first and last pages lift a little and fall back. Flick anywhere on the page to turn quickly. With Reduce Motion the page simply changes.
- Ribbon bookmark: a red ribbon hangs from the top of the page. Tap it to jump to the page it marks; pull it down to mark this page, push it up to take it off; touch and hold for all three. The marked page shows the ribbon in the Pages panel, and the command palette has "Go to the ribbon".
- Rest your hand on the page: Apple Pencil is the only thing that writes. Large touches (a palm), and fingers while the Pencil is writing or has just lifted, no longer undo, open the color loupe or move the page. One finger moves a zoomed-in page. Settings > Drawing > Touch has switches for the palm guard, one-finger page moves and the ribbon.

- Faster dense pages: pen strokes are outlined with round joins only where a stroke bends or ends, instead of at every sample, so pages with lots of writing draw, turn and export much faster (the benchmark's dense page took about 930 ms to draw at 1024 px on iPad Air M4).
- Faster saving in long notebooks: a save now checks the files it wrote instead of re-reading the whole notebook, so saving one page no longer slows down as a notebook grows (it took 104 ms in a 200-page notebook).
- Less memory: notebooks kept in memory are capped at 160 MB together, and the benchmark releases its test notebooks when it finishes (about 240 MB stayed in use before).

- Sticky notes (More > Add sticky note, or the command palette): a square note in five colours lands on the page and opens for writing. Drag it with one finger, tap it to edit, change its colour or size, tilt it, fold it to a single line, or touch and hold to bring it to the front or peel it off. Up to 60 per page; each change can be undone.
- Paper clips (More > Clip a photo…): clip a photo to the page as a small print held by a wire clip. Move, resize, tilt and remove it like a note. Notes and clips show in thumbnails and exports; Apple Pencil keeps writing around them.
- Riffle: slide a finger down the page's outer edge to thumb through the notebook. A card shows the page under your finger and its number, with a tick at each page; let go to open it.
- Page edges: the sheets before and after this page show as thin edges on either side, thicker the more pages there are.
- Opening the cover: a notebook opened from the Library shows its cover for a moment, then the cover swings open on its spine. Tap to skip; Reduce Motion skips it.
- Drying ink: fresh pen strokes look a little darker and fuller, then settle over about a second and a half.
- Writing sounds (off by default): a soft scratch that follows the Pencil's speed and pressure, and a rustle when a page turns. The silent switch mutes it and music keeps playing.
- Procreate palettes: Colour > Palettes > Import Procreate palette… reads a .swatches file and adds its colours as a palette.
- Procreate brushes import more faithfully: Apple Pencil start and end tapers come across (ballpoint and pen brushes thin at the ends as they did), a fixed nib angle turns the tip (parallel and calligraphy pens), and brushes that point at one of Procreate's built-in shapes now load with their reset shape or a round tip instead of failing to open.
- Settings > Drawing > Notebook feel holds the ribbon, page edges, cover, drying ink and sounds switches.

**Please check:** with your hand resting on the page, write a few lines and confirm nothing else happens; turn pages by dragging the corner and by flicking. Set a page to 600 DPI, paint on several layers, zoom in close, and export a PNG. Tell us if anything feels slow, if the app closes, or if strokes look soft.

## 0.2.0 (97) · December 15 update

**New in this build**
- Launch fixed on iPadOS 27: the app no longer closes before anything appears.
- Toolbar: the pen, eraser and colour share one group, Redo sits beside Undo, the page number is larger, and Add page no longer competes with the pen.
- More menu: grouped into Page, Tools, Notebook and Panels, without the items the page menu already has.
- Tool controls: size and opacity show their names and values.
- The page has a soft edge and shadow, so it stands apart from the desk.
- Library: notebooks without a chosen cover get a cloth cover with their title; titles wrap to two lines; counts read "1 notebook" and "1 page".
- Pen picker: Fine, Medium and Broad show their stroke; Brush Library and Manage presets sit at the bottom. Guides stay in the page menu.
- Layers: the active layer is outlined, hidden layers are dimmed, opacity below 100% shows beside the type, the layer menu is grouped, and Layer properties has more room.
- Pages panel: page numbers and bookmarks sit on the thumbnails, the current page is outlined, and each page's ⋯ menu bookmarks, moves, duplicates or opens its settings.
- Settings: Drawing is split into Apple Pencil, Stroke, Touch, Display and Testing, with short explanations.
- Library sidebar: each filter shows how many notebooks it holds, and Folders explains how to start one.
- Library toolbar: one View menu for covers or list and sort order; New notebook is the filled button; Continue writing shows the notebook and its page count; an empty Library explains what to do.
- Brush Library: the sidebar is grouped into Library and Collections with counts, the brush in use is shown above the list, the Vector pen matches the other brushes, and empty collections say how to fill them.
- Colour: a larger colour disc that darkens with brightness, a gradient brightness bar, the previous and current colour side by side (tap the previous one to go back), recent colours along the bottom of every tab, the chosen swatch is ringed, and each palette shows as a card with a + tile to add the current colour.
- Brush editor: a larger drawing pad with Test strokes and Clear above the settings; settings are grouped into Stroke, Taper, Pressure and tilt, Shape and grain, Wet paint and Properties, with names and values above full-width sliders; pressure curves for size and opacity can be dragged, tapped to add a point and double-tapped to remove one; Use brush is the main button and the rest sit in one ⋯ menu.
- Go to notebook or page (⌘O, or More > Go to notebook or page): type a few letters of any notebook or page name and press Return; arrow keys move, Esc closes, and "Search inside notes" carries the words over to search.
- Search: results are grouped by notebook with the current one first, matching words are highlighted, the result count is shown, and recent searches and what search looks in appear before you type.
- Paper: every paper choice shows a page drawn to scale with a short use (Writing and notes, Journals and layouts…), and the chosen one is outlined and ticked. From template opens a New page sheet: Same as this page, the four papers with Narrow, Standard or Wide spacing, and your saved templates with their backgrounds. Page settings and Notebook setup use the same picker.
- Hold to pick a colour: keep one finger still on the page and a loupe shows the colour underneath (top half) beside your current ink (bottom half); lift to use it. Settings > Drawing > Touch can turn it off.
- Highlighter: the new marker beside the pen draws on its own translucent layer below your writing, so highlights never cover ink. Touch and hold it for yellow, green, blue, pink or orange; tap the pen to go back to writing.
- Haptics: a light tap for finger undo and redo and for a new page, a click when the loupe or highlighter starts, and a confirmation when a colour is picked or an export is saved. An "Exported" notice appears at the top. Settings > Drawing > Touch can turn haptics off.
- Command palette (⌘P, or More > Command palette): type part of any action, such as "grid", "export", "lasso" or "today", and press Return. Each command shows its section and keyboard shortcut; the ones you use most recently come first.
- Today's page (⇧⌘T, More > Today's page, or "today" in the command palette): opens today's dated page in your Journal notebook, adding the page, or the ruled Journal notebook itself, the first time.
- Deleting is instant and undoable: deleting a page or a layer, or moving a notebook to Recently Deleted, happens at once and shows a notice with Undo for five seconds, instead of asking first.
- Backups: the Library footer says your notebooks are saved on this iPad, when you last backed up ("Backed up 3 days ago"), and offers Back up now, highlighted after two weeks. A saved backup shows "Backup saved". "Back up all notebooks" is also in the command palette.
- Links and backlinks: linked pages show as cards with a page thumbnail, title and notebook, with counts for Links and Backlinks; swipe or touch and hold a link to remove it. A new Unlinked mentions section lists pages whose typed text or recognized handwriting names this page, with a short quote and a Link button.
- Layers: each row shows small badges for blend mode, clipping, mask, alpha lock, linked asset and isolation; layers inside a group hang from a guide line; thumbnails show transparency as a light checkerboard.
- Reference window (More > Reference window…, or the command palette): choose a photo and it floats beside the page. Drag the title bar to move it, drag the corner to resize, pinch to zoom, and turn on the eyedropper to pick colors from the image. Its size is remembered.
- Welcome card and main buttons are easier to read, including in dark mode.
- Keyboard shortcuts: hold ⌘ to see them (undo, redo, pages, go to, command palette, today's page, search, export, Library, Settings, Page only).
- Exports are named for what they hold, for example "Herbarium – page 3".
- Settings > About: **Performance benchmark** and **Apple Pencil check**. Please run both and send the copied results.

## 0.2.0 (97) · first TestFlight build

**Welcome to the Grimoire beta.** Grimoire is an offline notebook for handwriting, calligraphy and drawing on iPad (iPadOS 17 or later, Apple Pencil recommended). Nothing you make leaves your iPad unless you export or share it.

**Please try**
- Create a notebook, write and draw on a few pages, then close and reopen the app: your notebook, page, zoom, ink colour and tool should come back as you left them.
- Library: rename, duplicate, move to a folder, delete and restore from Recently Deleted.
- Pages: add, duplicate, reorder, bookmark; change paper (ruled, grid, dotted, calligraphy guides) and save it as a template.
- Writing zoom, two-page spread, pinned guides, and **Back to previous passage** after following a link.
- Precision tools (ruler, compass, protractor, perspective, isometric, symmetry, QuickShape) and measured lines and circles in millimetres.
- Layers: groups, masks, clipping, blend modes, merge down, and reusable assets (independent copy or linked).
- Handwriting recognition and search across notebooks (English and Portuguese, on device).
- Import PDFs to annotate, SVG artwork, and brushes: Grimoire brushes, Procreate .brush and .brushset, Krita .kpp presets and bundles.
- Export a notebook PDF, page PNGs (including transparent and 16-bit) and SVGs (vector ink, imported paths, geometry); make a portable backup and restore it.

**Back up before you experiment.** More > Backup and restore > **Export portable backup** writes a folder you can save to Files or iCloud Drive; **Import portable backup** brings it back. Restoring adds notebooks and never overwrites one that already exists.

**Reporting a problem.** Take a screenshot in Grimoire and use TestFlight's feedback, or open TestFlight > Grimoire > Send Beta Feedback. Settings > About > **Copy diagnostic summary** copies the version, iPadOS, device and library size (no notebook names or content) to paste into your report.

**Known limits in this build**
- Copy-protected PDFs cannot be imported; the app explains why.
- Recognition quality varies with handwriting and is offline only.
- Some Procreate brush settings have no Grimoire equivalent and are skipped.
