# Grimoire · Development roadmap (15 December 2026)

Built for three uses: work notes, reading notes on PDF and EPUB books, and a grimoire or book of
shadows. One TestFlight build per finished epic. Epics E1 to E14 are done.

This page is the summary of epics. Stories, bugs and their status are on the [KAN board](https://primodevtest.atlassian.net/jira/software/projects/KAN/boards/1).

1.0 is for the owner's own use through TestFlight, not the App Store: no store listing,
review, support pages or privacy policy. Interface comes before polish, because the code split
it starts with makes every later epic safer, and daily use of the new interface will show which
polish matters.

## Personal notebook direction · 21 December 2026

Epic [KAN-133](https://primodevtest.atlassian.net/browse/KAN-133), in 1.0. The
[implementation plan](../../../docs/superpowers/plans/2026-12-21-personal-notebook.md) has the
sequence and decisions. Built in source, with iPad acceptance pending:

- KAN-134: desks, and loose sheets that can be duplicated or moved to a notebook.
- KAN-135: cover designer, notebook setup and each collection's starting cover, paper and pen
  ([ADR 011](ADR/011.md)).
- KAN-136: export preview and Markdown export.
- KAN-137: two pages side by side in the reader, and the map of a page's connections.
- KAN-122: spaces that can be renamed, added and removed ([ADR 012](ADR/012.md)).

The checks are in [TEST_PLAN.md](TEST_PLAN.md), under Personal notebook acceptance.

## Lightbox · 24 December 2026

The iPad under a sheet of paper, to learn blackletter with a real pen. The
[design](../../../docs/superpowers/specs/2026-12-24-lightbox-design.md) and
[plan](../../../docs/superpowers/plans/2026-12-24-lightbox.md) have the decisions. There is no Jira
ticket yet.

- Built in source, with iPad acceptance pending: guide lines, basic strokes, letters stroke by
  stroke, alphabets and typed words in Textura, for the Pilot Parallel 1.5 mm.
- Next: Fraktur, Rotunda and Bastarda letters, then Uncial, Carolingian and Italic.
- Later: the 2.4, 3.8 and 6.0 mm pens.

## Release plan · owner decision, 21 December 2026

Each release has one theme. Jira labels say which release a ticket is in.

| Release | Theme | What's in it |
|---|---|---|
| 1.0 | Finish what's there | Backup reminder on Home (KAN-141), Calendar across every notebook (KAN-142), search that says which handwriting it can't see (KAN-143), the new look on the remaining screens (KAN-144), matching widgets (KAN-145), the day each stroke was written (KAN-146) |
| 1.1 | Safe and living ink | Automatic backups (KAN-59). Living ink (KAN-138): light and dark within a stroke (KAN-147), iron gall that darkens as it dries (KAN-148), the years slider (KAN-149), writing that shows through (KAN-150), paper that changes the ink (KAN-151), the scribe's knife (KAN-152), a swatch book (KAN-153) |
| After 1.1 | Simpler menus | One home for each thing: 72 menu rows in an open notebook become 41, and Settings shows the main choices first ([design](../../../docs/superpowers/specs/2026-12-22-one-home-for-each-thing-design.md)). Its own TestFlight build, once 1.1 passes the iPad test |
| After 1.1 | Paper and iPad together | Scan paper pages into notebooks with the camera, photos or a PDF, each page to the notebook of its topic ([design](../../../docs/superpowers/specs/2026-12-24-scan-paper-pages-design.md)). Later, one at a time: practice a page at actual size, and model letters |
| 1.2 | Illumination (KAN-139) | Gold ink (KAN-154), decorated first letters (KAN-155), cover emblems (KAN-156), the drawn moon in the Calendar (KAN-157), symbol tools (KAN-108) |
| 1.3 | The practice (KAN-140) | Ask your own library (KAN-158), the complete ritual (KAN-159), moon reminders (KAN-160), sealed pages (KAN-161), page stamps (KAN-109), sky events (KAN-110) |
| 1.4 | Work and reading (KAN-121) | Meeting notes (KAN-123), people and projects (KAN-124), book summaries (KAN-125), handwriting as typed text (KAN-126), close the book with a thought (KAN-162) |
| 1.5 | The bound book (KAN-116) | Choosing pages (KAN-117), cover, contents and index (KAN-118), book preview (KAN-119), print-ready PDF (KAN-120) |

KAN-141 to KAN-146 are built in source, with iPad acceptance pending. An inkwell to dip the Pencil
in was considered and left out.

1.1 progress: automatic backups and the archive of everything (KAN-59) are built in source
([ADR 013](ADR/013.md)), with iPad acceptance pending. Backups also gained page templates, sigils,
correspondence tables and book identities, which they had left out, and the EPUB file of each book.

Living ink ([ADR 014](ADR/014.md)) is built in source too, with iPad acceptance pending: light
and dark within a stroke (KAN-147), iron gall ink that darkens as it dries (KAN-148), the years
slider (KAN-149), paper that changes the ink's edge (KAN-151), writing that shows through
(KAN-150), the scribe's knife (KAN-152), and the swatch book (KAN-153).

Scan paper pages ([ADR 015](ADR/015.md)) is built in source, with iPad acceptance pending. Search
that reads the words on scans is planned as its second stage. It waits for a reading trial with five
of the owner's own pages.

## Phase 1 · Finish 1.0

| # | Epic | What it delivers | Why now |
|---|---|---|---|
| E7 | Interface and Pencil shortcuts | Floating tool island you can place anywhere; Page card on the right (template, fields, moon and date, tags, backlinks); Library with Work, Reading and Grimoire labels, Continue cards, quick-start templates and today's moon; the Apple Pencil as a shortcut tool (see below). First, the notebook screen's 5,000-line file is split so later work stays safe. | Changes how every page feels; decided in the mockups |
| E8 | Books and templates polish | Reader: search inside a book, highlights shown on Original pages, a page-by-page mode; books and fonts in portable backups; turn an existing PDF notebook into a reflowed book. Templates: choice and long-text fields, editing a template directly, thumbnails with drawings and components, updating pages in every notebook. | Rough edges of E5 and E6 found in daily use |
| E9 | Precision | Editable Bézier curves and a grid tool, completing measured drawing (sigils, diagrams, layouts) | Was E7 |
| E10 | Polish | Pencil practice screen: what the Pencil just recognised (squeeze-hold dial, sweeps, air gestures, shortcut strokes and sigils) with a sensitivity slider for each, so they are tuned to your hand. Updating pages in every notebook off the main screen, with progress and a safety copy of each notebook it changes. A template edit left by quitting the app is found and offered back. Library spaces stored in the notebook, so backups and exports keep them. Highlights and underlines made on Original PDF pages. Curves that keep the stroke's pressure as a width per point. Lasso by loop on moved and rotated layers; index previews on the right row after wrapped lines. Choice fields that take an Other value you type. Grids printed, exported or used as a page's paper. Library search that looks inside books. A What's new tour per build and a gesture cheat sheet in Settings. | Owner decision: fixes and gaps found after E7 to E9, first because two of them protect your notebooks |
| E11 | Grimoire extras | A moon and sabbat calendar: months with each day's moon phase and the eight sabbats of the Wheel of the Year (northern or southern hemisphere), the pages made on each day, and a tap to open them or start the day's page from a template. Correspondence tables: herbs, crystals, planets, colours and your own tables as linked data with their columns (element, planet, uses), entries linked to pages, index pages that draw from them, and template choice fields that take their choices from a table. A sacred-geometry set on the Pen and Grid: regular polygons and star polygons, circle constructions (vesica piscis, seed and flower of life), planetary magic squares with a sigil traced from a word, and a letter wheel for sigils. | Owner decision: open ideas join 1.0 |
| E12 | Work and reading extras | Action items: every checkbox on meeting pages gathered into one actions page across notebooks, ticked off there or on the page. A weekly review index: the week's pages, open actions and moon phases. Reading: a book's highlights and quotes exported as one notes page or as Markdown, and reading progress (how far, last read) on the book card and the Continue cards. | Owner decision: open ideas join 1.0 |
| E13 | Reading experience | The reader's controls float over the text and hide with a tap or while reading. Scrolling runs on into the next chapter. EPUB lists, tables, small caps, note numbers, links and pictures, with notes shown over the text and pictures full screen. Progress through the whole book, time left from your own pace, a scrubber with the chapter, and Back after any jump. Contents with sections, where you are and how much of each chapter is read. Bookmarks and "You were here". Indented paragraphs, hyphenation, line length, a large first letter, curly quotes, Dusk and System colours, one or two pages. Slide, curl or instant page turns, wider tap zones and keys. Refresh an EPUB from its file, keeping marks. | Owner decision: reading comes first after E12 |
| E14 | System | Widgets for today's moon and for continuing the last page; Shortcuts actions (today's moon, continue writing, open a notebook, new page from a template, moon calendar). Widgets need an extension target, so they live in the Xcode project, not the Swift Playgrounds package. The iPad app on a Mac moved after 1.0. | Owner decision: open ideas join 1.0 |
| E15 | Speed | Budgets from your benchmark runs; fixes for page turn, opening, memory and dense pages | Needs the benchmark rerun on a current build; after E10 to E14 so it measures the finished feature set |
| E16 | The book | Your place always kept between chapters and after any relayout. Real pages for the whole book with page numbers that stay put. A subtle old-volume look. The book first, with a notebook you choose sliding in over it at a width you drag. Cleaner reflow of PDF books, read mostly in portrait. | Owner decision, 15 December 2026: the reader still did not feel like a book; see Epic-Plan.md, E16 book design |
| E17 | Polish, reliability and accessibility | No new features (owner decision, 16 December 2026: the features wanted for 1.0 are all there). A screen tour of every main screen in light and dark, portrait and landscape, and fixes for what looks or works wrong; low storage, storage clean-up, moving notebooks from Swift Playgrounds; VoiceOver, large text, Split View and portrait across templates, reader, index pages, calendar, tables and widgets | Covers the new epics too |
| E19 | Staying organised, by Pencil | Quick capture to an Inbox; Now (today's tasks and the one next step); reminders on a task; a visual focus timer; routines that reset; steps for a big task, shown one at a time; a "where I stopped" note when leaving a notebook; Calm mode (no motion, sounds or tips, muted colours, fewer buttons); a locked layout; gentle wording. Everything reachable with the Apple Pencil alone. See Epic-Plan.md, E19 design | Owner decision, 16 December 2026: added for 1.0, built after E17 and before the release candidate (E18) |
| E20 | Companion pad | A second floating pad for the other hand, like a hardware controller beside the Pencil: hold a button and the Pencil does something else (erase, lasso, pick a colour, straight line, highlight, move the page); tap buttons (undo, redo, swap tools or colours); a dial turned with a finger for size, opacity, zoom, scrubbing back through undo, or turning pages. Each button is chosen by the owner; sets for writing, drawing and reading. See Epic-Plan.md, E20 design | Owner decision, 16 December 2026: added for 1.0, after E19 and before the release candidate |
| E21 | Writing feel | The eraser hands the pen back after lifting; a broad nib that keeps its angle unless asked to turn, with a hairline that never vanishes; smoothing that keeps blackletter corners sharp and ends where the Pencil lifts; writing across page breaks in continuous scroll with a blank page always waiting; circle and hold to select. See Epic-Plan.md, E21 design | Planned 17 December 2026 from the writing research, before the release candidate |
| E18 | Release candidate | Full acceptance run on one TestFlight build, data safety checks, release notes; onboarding refresh if wanted | No App Store work |

## Phase 2 · After 1.0 (owner decision: out of 1.0)

What comes in 1.1 to 1.5 is in the release plan above. These have no release yet:

- iCloud sync between devices.
- The iPad app on an Apple silicon Mac: a Mac has no Pencil, so writing and drawing there need the pointer to act as a pen (owner decision, 15 December 2026).
- Text recognition for scanned PDFs, so they can be reflowed too.
- Audio recording tied to the page; time-lapse replay and video export; presenting mode.

Better search and the theme graph (KAN-111) were planned for after 1.0 and are now part of it. They are built in source, with device acceptance pending. See [ADR 010](ADR/010.md).

## Ideas to decide on

All open ideas were planned into E11 to E13 on 15 December 2026. Apple Pencil Pro squeeze and
barrel roll for tool switching were already built in E7 (squeeze menus per context, the
squeeze-and-roll dial). New ideas go here until they are planned.

## Pencil as a shortcut tool (E7, built)

Already there: squeeze (Apple Pencil Pro) opens six quick actions you choose; double-tap;
barrel roll turns flat nibs. Candidates:

- Context menus: squeeze shows different actions when writing, drawing or reading a book
  (for example new page from a template, insert a component, quote, highlight).
- Shortcut strokes: hold a finger on the page (or squeeze and draw) and draw a symbol to run a
  command: a box for a checkbox, an arrow to link a page, a circle to select, a moon glyph to
  place the moon component, a line to start a section.
- Double-tap and squeeze mapped per tool, such as back to the last tool, eraser, or the colour
  picker at the tip.
- Barrel roll while hovering to change brush size or step through ink presets.
- Hover to preview a link, a quote's passage or an index row before tapping.
- Haptic confirmation on Apple Pencil Pro.

Less conventional, all within what iPadOS lets apps read from Apple Pencil Pro (hover position
and height up to about 12 mm, tilt, roll, squeeze start and end, double-tap, two haptic patterns):

- Squeeze and hold as a modifier key: while held, roll is a dial (scrub undo history, brush
  size, rotate the page or a ruler) and a flick turns pages, like riffling a notebook.
- Hover height as a third axis: lift the Pencil to grow a magnifier or the eraser, lower it to
  narrow; hold it flat over the page to show guides.
- Air gestures over the page without touching: a sideways flick turns the page, a small circle
  opens the radial menu.
- Sigils as commands for the grimoire: draw a chosen symbol to place a component, start a
  ritual page or open an index, with a haptic when it is recognised.
- Haptics as feel: a tick when ink snaps to ruling, a ruler, a page edge or a guide.

Not available to apps: the Pencil's motion away from the screen (it cannot act as a pointer in
the air), Find My, and custom haptic patterns.

## Decided

1. 1.0 is for the owner's own use through TestFlight.
2. Interface (E7) before polish (E8).
3. Pencil shortcuts join E7; the other ideas wait.
4. Using other hardware as controls (AirPods, Watch, iPhone, voice, controllers, camera) is set
   aside for now.
5. Every open idea joins 1.0 as E11 Grimoire extras, E12 Work and reading extras and E13 System,
   before Speed (E14), Reliability and accessibility (E15) and the release candidate (E16), so the
   last three measure and check the finished feature set (15 December 2026).
6. A polish epic (E10) comes first: Pencil practice and tuning, safer updating across notebooks,
   and the gaps left in E7 to E9. Other suggestions (notebook lock, automatic backups, Calendar
   and Reminders, dictionary, read aloud, flashcards, planetary hours, tarot spreads, herbarium
   photos) are not needed for now (15 December 2026).
7. A reading-experience epic (E13) comes after E12, before System; the later epics move one number
   (15 December 2026).
8. The book (E16) is added after Speed: the owner reads mostly PDF books in portrait, wants a
   subtle old volume with real pages and the book first, with notes sliding in. Reliability and the
   release candidate move to E17 and E18 (15 December 2026).
