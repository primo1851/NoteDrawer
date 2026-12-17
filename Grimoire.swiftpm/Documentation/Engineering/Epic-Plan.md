# Grimoire · Epic plan to 1.0

One TestFlight build per finished epic. Pushes during an epic run the domain harness and the
unsigned iPad build (a few minutes, no upload); the epic's last commit carries `[testflight]` in
its message and uploads. A manual run of the Build workflow always uploads.

Ticket IDs refer to [Grimoire-1.0-Backlog.md](Grimoire-1.0-Backlog.md). Each epic ends with
release notes, a "Please check" list for the iPad, and the backlog entries updated with evidence.

## Done (builds up to 97.x, 15 December 2026)

Interface epics (GRI-100 to GRI-300), Library and resume (601), page organization (602), source
audits for 701, 702, 704, 803, 901 to 903, 1001, 1002, 1103 and 1104, 600 DPI and the sharper
canvas, graph view, faster Library and saving, and the notebook feel set: paper finishes, page
curl, ribbon, palm rest, sticky notes and paper clips, riffle, page edges, cover opening, drying
ink, writing sounds, Procreate palettes and better Procreate brush import.

## Order

| # | Epic | What it delivers | Tickets |
|---|---|---|---|
| E1 | Everyday editing | Copy, cut and paste a selection between pages and notebooks; paste images and text from other apps; handles on a selection to resize, rotate, duplicate and delete without switching tools; highlighter erasing on any layer | new, GRI-803 |
| E2 | Pages and paper | Custom paper: one image per notebook used by every page and export (for scanned or photographed paper); handwriting on sticky notes; text boxes with bold, italic, lists and headings; a table of contents from pages marked as headings | GRI-602, new |
| E3 | Layouts and windows | Audit and finish continuous, spread and infinite pages (cross-gutter marks, hit testing, sparse pages, layout restored on reopen, Page only escape); two windows side by side with drag and drop between them | GRI-603, GRI-1104 |
| E4 | Brushes and painting | An import report listing settings that did not carry over; brush fidelity checks against your sets (ballpoint, Perfect Combo, renasketch, parallel pens); fill on ordinary layers; layer colour adjustments (hue, saturation, brightness, curves, gradient map) | GRI-801, GRI-802, GRI-803 |
| E5 | Templates and components | Page templates built from your own pages and components: save a page as a template in a collection (Work, Books, Grimoire or your own), insert it on one page only; placeholders filled on insert ({{date}}, {{moon}}, {{page}}, {{notebook}} and your own fields such as {{Book}} or {{Intent}}); fields stored on the page as properties, carried to the next page and searchable; starter templates for work, reading and a book of shadows | new |
| E6 | Books | EPUB import as annotatable pages, alongside PDF; a book card and book notes that link quotes and chapter notes to the book and page; an index page per property (for example every page for one book) | new |
| E7 | Precision | Editable Bézier curves and a grid tool, completing the measured-drawing set | GRI-704 |
| E8 | Speed | Budgets agreed from your benchmark runs; fixes for whatever the runs show is slowest (page turn, open, memory, dense pages) | GRI-1101, GRI-1102 |
| E9 | Reliability and accessibility | Low storage behaviour, moving notebooks from Swift Playgrounds, storage clean-up; VoiceOver, large text, Split View and both orientations across the new features | GRI-1103, GRI-1104 |
| E10 | Release candidate | Onboarding refresh, store or TestFlight listing, screenshots, privacy review, the full acceptance run on one exact build | GRI-1201 to GRI-1203 |

Status: E1 finished on 15 December 2026 (copy, cut, paste, duplicate and delete; paste from other apps; resize and rotate handles; highlighter erasing).
Status: E2 finished on 15 December 2026 (notebook-wide custom paper stored once; handwriting on sticky notes; formatted text boxes; table of contents from chapter and section pages).
Status: E3 finished on 15 December 2026 (endless pages and Add space below; several windows, one editing each notebook at a time with live following; dragging pages, layers, images and text between windows). Existing layouts audited: layout per notebook restored on reopen, cross-gutter ink editable and undoable, Page only escape by touch hold and the VoiceOver escape gesture.
Status: E4 finished on 15 December 2026 (Procreate flow, grain depth, opacity range and shape count fixed; flat nib angle no longer doubled; import report; hover tip preview; flat-nib vector ink; live vector erasing; fill on any layer; colour adjustments with curves and gradient map).
Status: E5 finished on 15 December 2026 (page templates by collection, Save as template with Replace, fields and built-in placeholders including the moon phase, page properties in search and Properties…, nine starter templates).
Status: E6 finished on 15 December 2026 (EPUB and PDF reflowed into books with your own fonts, highlights and underlines anchored to the text, Quote to notes and Open in book, Original layout for PDFs, index pages by template and property, updating pages from their template).
Status: E7 finished on 15 December 2026, numbered as in Development-Roadmap.md (the notebook screen split into topic files; floating tool island; Page card; Library spaces, Continue cards, quick starts and today's moon; Apple Pencil Pro squeeze menus per context, squeeze-and-roll dial, sweeps, per-mode double-tap, shortcut strokes and sigils, flat-Pencil guides, hover previews, air gestures and snap haptics).

Status: E8 finished on 15 December 2026, numbered as in Development-Roadmap.md (search inside a book; marks shown on Original pages; page-by-page reading; books and fonts in portable backups; PDF notebooks read as reflowed books; choice and long-text template fields; editing a template directly; rendered template thumbnails; updating pages from a template in every notebook).

Status: E9 finished on 15 December 2026, numbered as in Development-Roadmap.md (Pen tool with editable Bézier points and handles, smooth and corner points, closing and splitting; any stroke edited as a curve, freehand simplified to a few points; square, triangle and polar grids with snapping and ring arcs).

Status: E10 finished on 15 December 2026 (Pencil practice with a sensitivity per gesture; gesture cheat sheet and What's new; updating every notebook in the background with safety copies; interrupted template edits recovered; spaces stored in notebooks; marks on Original PDF pages; curves keeping pressure; loop selection on transformed layers; index preview rows after wrapped lines; Other in choice fields; triangle and polar paper, grids in export; search inside books from the Library).

Status: E11 finished on 15 December 2026 (moon and sabbat calendar for either hemisphere, with pages dated when made; correspondence tables with starter herbs, crystals, planets and colours, page links, CSV, table conditions and columns on index pages, choice fields from tables; sacred-geometry figures on the Pen and Grid, including the seven planetary squares, word sigils and a letter wheel).

Status: E12 finished on 15 December 2026 (actions gathered from every notebook and ticked in place; weekly review across notebooks, also as a page; a book's highlights exported as Markdown or notes pages; reading progress on Library and Continue cards). One TestFlight build covers E10 to E12.

Status: E13 Reading experience finished on 15 December 2026 (controls that float over the text and hide; scrolling that runs on into the next chapter; lists, tables, small caps, note numbers, links and pictures from EPUBs, with notes over the text and pictures full screen; whole-book progress, time left from the reader's own pace, a scrubber with chapter preview and Back after jumps; contents with sections, the current place and per-chapter progress; bookmarks; "You were here"; indented paragraphs, hyphenation, line length, a large first letter, curly quotes, Dusk and System colours, one or two pages; slide, curl or instant page turns with wider tap zones and keys; refreshing an EPUB from its file with marks kept; last read dates on cards). Added at the owner's request after E12, so System, Speed, Reliability and the release candidate each move one number later.

## Order from E10 (numbered as in Development-Roadmap.md)

| # | Epic | What it delivers |
|---|---|---|
| E10 | Polish | Pencil practice screen with per-gesture sensitivity; update-everywhere off the main screen with progress and safety copies; interrupted template edits recovered; spaces kept in backups and exports; highlighting on Original pages; curves keeping pressure; lasso on transformed layers; index preview rows; Other in choice fields; grids as paper and in export; search inside books from the Library; What's new tour and gesture cheat sheet |
| E11 | Grimoire extras | Moon and sabbat calendar; correspondence tables as linked data; sacred-geometry set on the Pen and Grid |
| E12 | Work and reading extras | Actions gathered across meeting pages; weekly review index; highlights and quotes exported; reading progress |
| E13 | Reading experience | Full-screen reading, chapters that run on, notes, links and pictures, progress and time left, contents, bookmarks, typesetting, page turns |
| E14 | System | Widgets (today's moon, continue page); Shortcuts actions. The iPad app on a Mac moved after 1.0 (owner decision, 15 December 2026) |
| E15 | Speed | Reader timings and a smoothness check added; budgets from your runs and fixes for what is slowest (GRI-1101, GRI-1102). Waiting for the owner's benchmark and smoothness runs |
| E16 | The book | Your place always kept; real pages for the whole book with fixed page numbers; a subtle old-volume look; the book first with a notebook sliding in over it; cleaner reflow of PDF books. Added at the owner's request, 15 December 2026 (see E16 book design). Built; waiting for the owner's reading on the device |
| E17 | Reliability and accessibility | Low storage, clean-up, moving from Swift Playgrounds; VoiceOver, large text, Split View, portrait (GRI-1103, GRI-1104) |
| E19 | Staying organised, by Pencil | Inbox and quick capture, Now, reminders, focus timer, routines, steps, where-I-stopped notes, Calm mode, locked layout, gentle wording; a Pencil-only pass over the whole app. Built after E17, before E18 (see E19 design) |
| E20 | Companion pad | Floating pad for the other hand: hold-to-change buttons for the Pencil, tap buttons, a dial; sets per context (see E20 design) |
| E21 | Writing feel | The eraser hands the pen back; a steady broad nib; smoothing that keeps corners; writing across page breaks with a blank page always waiting; circle and hold to select. Planned 17 December 2026 from the writing research (see E21 design). Before E18 |
| E18 | Release candidate | Full acceptance run on one build, data safety checks, release notes (GRI-1201 to GRI-1203, without store work) |

The table above under Order keeps its original numbering for the epics already done.

Why this order: E1 is what people reach for every day and is missing today. E2 builds on the
notes and paper work just finished. E3 changes how pages are laid out, so it comes before
performance tuning in E8, which needs the layouts settled and your benchmark numbers. E9 and E10
close out 1.0.

## Out of 1.0 (owner decision, 15 December 2026)

Audio recording tied to the page, time-lapse replay and video export, iCloud sync, and a
presenting mode stay out of 1.0, as the backlog already scoped them.

## Checks only the iPad can do

Each epic's build lists its own checks. Standing items: rerun the performance benchmark on the
current build; Apple Pencil check (Settings › About); try the notebook feel set (curl, riffle,
cover, ribbon, palm rest, notes and clips, sounds); import the Procreate sets and the palette.

## Owner's uses (15 December 2026)

Grimoire serves three uses: work notes, reading notes on PDF and EPUB books, and a grimoire or
book of shadows. Templates must work per page, not per notebook, and be composed from reusable
components the owner designs. E5 and E6 were added before precision and speed for this reason.

### E5 design

- Components are the existing asset library (app-wide, linked or independent copies).
- A template is a saved page: paper, size, layers (including linked components), tags and
  heading, in a named collection. Templates are stored app-wide, one file each.
- Text layers may contain placeholders. Built in: {{date}}, {{time}}, {{weekday}}, {{moon}},
  {{page}}, {{notebook}}. Any other name is a field asked for when the page is inserted,
  prefilled from the page before it, and stored on the new page as a property.
- Page properties are shown and edited in the page's Properties, included in search, and used
  by E6 index pages.
- "Update template from this page" replaces a template with an edited page.

### Interface direction (mockups, 15 December 2026)

Mockups: writing a templated page, Library, Templates and components, reading beside notes, and
an index page. Owner's decisions:

- Work, Reading and Grimoire are labels on notebooks for now, not separate top-level areas.
- The tool island floats freely and can be moved anywhere on the page.
- Books open side by side with their notes for now; margin notes in the book can come later.
- Index pages start read-only and generated; editing a cell to change the source page is
  undecided.
- Pages made from a template can be updated when it changes: paper, text box placement and
  style, parts new to the template and linked components follow; writing, drawing and field
  values stay. A part the person removed from a page is not brought back. Done in E6.

### E6 reading design (15 December 2026)

Books are converted, as Calibre does, into reflowable text so the reader chooses the font,
size, line spacing, margins and page colour. EPUB chapters are read directly; PDFs are rebuilt
from their lines (running heads, footers and page numbers dropped, headings found by size,
paragraphs rejoined, split words mended). Owner's decisions:

- Books from PDF keep the original layout, one switch away (Reflowed / Original).
- Scanned PDFs (no text) wait for text recognition, after E6.
- Marks in the book are highlights and underlines, anchored to the text so they survive any
  change of typography; handwriting goes on the notes page beside the book.
- Fonts: a built-in set plus the owner's own .ttf and .otf files.

Importing a book creates its notes notebook, opening on a book card, with the book beside it.
"Quote to notes" places the passage on the current page with a link back to it.

Index pages (E6): a page lists the notebook's pages made from a template or matching
conditions on their properties (is, contains, is filled in), with chosen columns, sorted or
grouped. The list is written on the page as a generated text box, refreshed when the page is
opened; the rest of the page is free for writing. Pages made from templates now also keep the
date, weekday and moon they were made under as properties. Quotes open their book from the
text box editor ("Open in book").

### E16 book design (15 December 2026)

The owner reads mostly **PDF books, reflowed, in portrait**, without the Pencil, and wants the
reader to feel like **a subtle old volume** with **real pages**, the **book first** and notes
sliding in when wanted. Their screenshot of build 97.93.1 (book beside a reading-log page, in
portrait) and the code showed:

- Changing chapter by pulling past the last or first page lets the bounce decide the page: going
  back lands on the previous chapter's first page instead of its last, and going forward can land
  a page in. That wrong page is then saved as the place.
- Each change of page size (rotation, Split View, notes beside the book, type settings) finds the
  page holding the first word of the old page, then saves that page's start, so the place drifts
  back by up to a page each time.
- Beside notes, two toolbars stack (the notebook's and the book's); the book's is too wide for
  half the screen and is clipped at both ends, and its controls neither float nor hide.
- In a narrow column, fully justified large type leaves wide gaps between words.
- Scrolling is the default; page numbers count only within a chapter.
- The notes page floats small in a dark pane, in a different cream from the book.

Parts, in order:

1. **Your place kept.** Change chapter only once a turn has settled; remember the place actually
   reached and return to it after any relayout, moving it only when a page is turned.
2. **Real pages.** The whole book as one run of pages for the current type and screen, chapters
   opening on a fresh page, "page 112 of 384" at the foot that stays until type or screen change,
   page numbers in the contents, go to page. Pages the default for books.
3. **A subtle old volume.** Warm aged paper with faint grain; edges of the page stack showing
   what is read and left; book title and chapter in small capitals at the head, page numbers at
   the foot; chapter openings set lower with an ornament and a decorated first letter; an ornament
   at section breaks; old-style figures and ligatures; one "Old book" look turns it all on.
   Justified text eases off in a narrow column (less hyphenation, a word-gap limit).
4. **Book first, notes slide in.** The book fills the screen without notebook chrome; its
   controls always float and fit any width. Pulling from the right edge or a button asks which
   notebook to open (the book's own notes first, then recent ones); the notebook slides over the
   book, its edge dragged to choose how much it covers, the width remembered, and the pages
   underneath never reflow. The notebook fills its panel in the book's paper colour. Quotes go to
   the open notebook.
5. **Cleaner PDF reflow.** Running heads, page numbers and footers left out of the text; words
   hyphenated across lines joined; headings and chapters found more reliably.

Status, 16 December 2026: all five parts built and in TestFlight 97.113.1, with pictures and
symbols kept in PDF books, Read the PDF again (marks and place found again by their words), the
notes beside a book on the book's paper colour, and What's new pages for E15 and E16. The iPad
simulator suite checks the book filling the screen, notes sliding in and out, whole-book pages
and Go to page, pulling back to the previous chapter's last page, rotation and relaunch keeping
the page, and the old-book look (34 of 34 passing). Left for the owner: reading their own PDF
books on the device.

### E19 design: staying organised, by Pencil (16 December 2026)

Owner decision: the owner wants Grimoire to help them stay organised, and will use it with the
Apple Pencil only, not a keyboard. Aims, in order: getting a thought out of the head in one
move; seeing only what matters now; the same screen every day; a calm screen; nothing that
scolds. Keyboard shortcuts stay but nothing depends on them.

**Principles for every part**
- **Pencil only.** Every action works with a tap, a Pencil double-tap or squeeze, or handwriting.
  Times and numbers are chosen from large chips or by dragging, never typed. Text fields accept
  handwriting (Scribble). No feature needs a keyboard, a long menu path or two hands.
- **One step to start.** A new feature is reachable from the tool island, the squeeze menu or the
  Library's top line, not only from More.
- **Predictable.** Nothing moves, opens or changes by itself; whatever appears unasked can be
  turned off.
- **Gentle.** No red overdue warnings, streaks, counters of missed days or guilt wording. Missed
  things wait quietly ("Still open" rather than "Overdue").

**Parts**
1. **Quick capture and the Inbox.** A Capture button in the tool island, in the Pencil Pro
   squeeze menu and as a Pencil double-tap choice, and a Capture widget, opens a blank scratch
   card over whatever is on screen. Write, lift and it is saved to the Inbox notebook; tap away
   to go back exactly where you were. The weekly review offers each Inbox page to move to a
   notebook, turn into a task, or leave.
2. **Now.** One page (Library's first card and a widget) showing only today's open tasks, from
   Actions, and the single next step of each. Tick with the Pencil. "Later" moves a task off Now
   without a date.
3. **Reminders.** On any checkbox, a reminder chosen from chips (in an hour, this afternoon, this
   evening, tomorrow morning, pick a day on a calendar), as an iPad notification that opens the
   page. Gentle by default: one notification, no repeats unless asked.
4. **Focus timer.** A ring on the page or the island: drag round it with the Pencil to set the
   minutes; the coloured part shrinks as time passes, so time can be seen, not read. Silent by
   default; a soft sound or haptic at the end is optional. Optionally writes "focused 25 min"
   on the page.
5. **Routines.** A checklist template (morning, study, closing down, or your own) that resets
   each day or chosen weekdays, shown on Now at its time of day.
6. **Steps.** A big task splits into small checkboxes under it. "One step at a time" shows only
   the next unticked step, and the rest fold away.
7. **Where I stopped.** On leaving a notebook (Library, another notebook, closing the app), an
   optional small card asks for one handwritten line: where you stopped and what is next. It is
   shown on the Continue card and when the notebook opens again. Skippable with one tap; can be
   turned off.
8. **Calm mode.** One switch (Settings and the squeeze menu) for no animation, no sounds, no
   hover and first-use tips, muted colours, the tool island with only pen, eraser and colour,
   and the top bar with only Library, title, undo and Pages.
9. **Locked layout.** The tool island, panels and the Page card stay where they are; dragging
   them needs the lock opened first.
10. **Pencil-only pass.** Every existing flow is checked with the Pencil alone: search, Go to
    page, renaming, templates, fields, tags, the command palette and Settings. Anything that
    needs typing gets handwriting, chips or a picker.

**Checks.** Domain tests for the Inbox, Now, routines resetting by day, steps and reminder
dates; simulator tests that capture, Now, the timer, Calm mode and the locked layout work with
taps only; the owner's own use on the iPad for a week.

**Technical design (E19)**

*Data.* New Codable fields are optional, so older notebooks decode unchanged; a saved change
raises the document's revision as usual.
- `ActionItem` (`Core/Domain/WorkAndReading.swift`) stays the source of tasks: checkboxes parsed
  from text boxes by `ActionItems.parse`. Task extras live beside the text, keyed by
  `ActionItem.id` (notebook/page/layer/line): a new `TaskDetails` map on `DomainPage`
  (`taskDetails: [String: TaskDetail]?`) with `remindAt: Date?`, `later: Bool?`,
  `steps: [TaskStep]?` (text, done) and `routineID: UUID?`. A line move re-keys by matching text,
  as index pages already do.
- `Routine` (new, `Core/Domain/Routines.swift`): name, items, `days: Set<Int>` (weekdays),
  `timeOfDay` (morning, afternoon, evening). `Routine.isDue(on:)` and `ticks(for day:)` are pure
  functions; ticks are stored per day so a routine "resets" by date, not by a timer.
- `NowList` (new, pure): builds Now from `ActionItems` across notebooks, routines due today and
  each task's next unticked step; `later` tasks and done tasks are left out. Sorted by page date,
  then position.
- Inbox: an ordinary notebook marked `role: "inbox"` (optional field on the notebook manifest),
  made on first capture. `InboxSort` (pure) moves a page to another notebook through the existing
  `NotebookCopy` path.
- Stopping note: `stopNote: StopNote?` on the notebook manifest (text, optional ink image data,
  date, page ID).

*Interface.*
- Quick capture: a `CaptureCard` overlay at the workspace root (above the page, under sheets)
  holding a small `NotebookCanvas` bound to a new Inbox page; dismiss by tapping outside, which
  saves and restores the previous page, tool and scroll (`readingPosition`). Entry points: a
  Capture button in `toolIsland` (`DomainWorkspace+ToolIsland.swift`), a new
  `PencilShortcut.capture` case (`PencilQuickMenu.swift`) for squeeze and double-tap, a Capture
  widget and `AppRoute.capture` (`grimoire://capture`).
- Now: a `NowView` screen opened from the Library's first card, `AppRoute.now` and a Now widget.
  Ticking writes back through the same command as Actions (one undo step per tick).
- Reminders: `UNUserNotificationCenter` local notifications, one per task, id = `ActionItem.id`;
  permission is asked the first time a reminder is set, not at launch. A `ReminderPicker` of large
  chips (in an hour, this afternoon, this evening, tomorrow morning, a day from a month grid).
  Tapping the notification opens `AppRoute.page(notebook:page:)`. Notifications are rescheduled
  from the stored `remindAt` dates at launch, so a restore or copy keeps them.
- Focus timer: `FocusRing` view driven by a `TimelineView(.periodic)` and a stored end date (so it
  survives backgrounding); set by an angular `DragGesture` snapping to whole minutes. Optional end
  haptic (`UINotificationFeedbackGenerator`) and a local notification if the app is in the
  background.
- Steps: a disclosure under a task in Now and Actions; "One step at a time" shows
  `steps.first { !$0.done }`.
- Calm mode: one `@AppStorage("grimoire.calm")` flag read by `ReleaseAppearance` (muted accent),
  `WritingSound` (silent), `CoverOpeningView` and page curl (skipped), `HoverTooltip` (off) and
  the toolbar and island builders (reduced sets). Also honoured: the system Reduce Motion.
- Locked layout: `@AppStorage("grimoire.layout.locked")`; the island, pad and panel drag gestures
  are disabled while locked, with a lock button on the island's handle.
- Gentle wording: copy reviewed; no badges, counts of missed items or red states.
- Pencil-only pass: every `TextField` checked for Scribble (on by default; nothing may disable
  it); numeric fields get steppers or chips; flows that only exist as keyboard shortcuts get a
  button.

*Widgets.* Now and Capture widgets in `Widgets/`. Now needs data from the app: an App Group
container (`group.<bundle id>`) with a small JSON snapshot the app writes when tasks change. The
App Group must be added to both targets' entitlements and to the provisioning profiles used by
the TestFlight job; if signing cannot add it, the Now widget shows a "Open Now" button only.

*Tests.* Harness (`Verification/main.swift`): `TaskDetails` coding and re-keying, `Routine.isDue`
across weekdays and day boundaries, `NowList` ordering and filtering, reminder dates from chips
across midnight and time zones, Inbox moves. Simulator: capture and return to the same page,
Now ticks reaching the page, timer set by drag, Calm mode and the locked layout, all with taps.

#### As built (16 December 2026)

What shipped differs from the design above in these ways:
- Task details (reminder, Later, steps), routines and their ticks live in one library file, `Organising.json`, keyed by the task's id, not on `DomainPage`. Moved tasks are re-keyed by their text. Portable backups carry the file and restore merges it without overwriting.
- Capture opens a fresh page in the Inbox notebook with a "Done · back to …" pill, not an overlay card.
- The stop note is shown on the Continue card and as a toast when the notebook is opened again.
- Calm mode hides tools, animations, sounds, the cover and tips, and halves the accent's saturation (resolved each draw from `grimoire.calm`).
- A Capture and Now widget opens `grimoire://capture` and `grimoire://now`; with no App Group it does not list tasks.

### E20 design: the companion pad (16 December 2026)

Owner decision: the owner likes how a hardware controller beside the tablet multiplies what the
Pencil does (as people use one with drawing apps), and wants an on-screen version. Behaviour is
borrowed, not any product's look or layout. The Pencil stays in the writing hand; the other hand
rests a finger on the pad.

**The pad**
- A small floating pad, placed anywhere and remembered per orientation, for the left or right
  hand. It folds to a single handle, hides in Page only and Calm mode's reduced set, and stays
  put when the layout is locked (E19).
- Touches on the pad never draw and never count as a palm; the Pencil keeps drawing on the page
  while a finger holds a pad button.

**Hold buttons: the Pencil does something else while held**
- Choices: erase, lasso, pick a colour from the page, straight line (and shapes), highlighter,
  move and zoom the page with the Pencil, the second ink, a thinner or thicker nib, write on a
  fresh layer.
- Release and the Pencil is back as it was. The hover outline and the button show what the
  Pencil does now, with a light haptic on press.
- For anyone who cannot hold: a "latch" setting turns a hold button into tap on, tap off.

**Tap buttons**
- Undo, redo, swap to the last tool, swap the two last inks, next and previous page, Quick
  capture (E19), Now (E19), the focus timer (E19), hide or show the tool island.

**The dial**
- A ring turned with one finger, with a soft detent haptic per step.
- Controls, chosen by tapping its centre: nib size, opacity, zoom, undo history (turn back to
  step through undo, forward to redo), page turn, the Parallel pen's angle.

**Sets**
- Up to six buttons and the dial, each chosen from the lists above. Ready-made sets for writing,
  drawing and reading (highlight colours, next page, quote to notes); the pad changes set with the
  context, as the squeeze menu already does (E7).

**Checks.** Domain tests for the set storage and button actions; simulator tests that a held
button changes the tool and releasing restores it, the latch, the dial steps, and that pad
touches never mark the page; on the iPad, writing with the Pencil while a finger holds a button.

**Technical design (E20)**

*Model.*
- `PadAction` (new, `Core/Domain/CompanionPad.swift`): `hold(PadHold)`, `tap(PadTap)`; `PadHold`
  = erase, lasso, eyedropper, straightLine, highlighter, movePage, secondInk, thinner, thicker,
  newLayer; `PadTap` = undo, redo, lastTool, swapInks, nextPage, previousPage, capture, now,
  timer, toggleIsland. `PadDial` = size, opacity, zoom, undoHistory, pageTurn, parallelAngle.
- `PadSet`: up to six `PadAction`s, one `PadDial`, `latch: Bool`. Stored per context (write, draw,
  read) as JSON in `@AppStorage`, like the squeeze slots (`squeezeSlotsWrite`, `squeezeSlots`,
  `squeezeSlotsRead` in `DomainWorkspace+Pencil.swift`). Ready-made sets as static values.

*Hold to change.*
- The pad is a separate `UIView` (`CompanionPadView`) hosted above the canvas, outside
  `DynamicSurface`'s hit area, with `isMultipleTouchEnabled`. Its touches never reach the canvas,
  so they cannot draw or count as a palm. Pencil touches on the page and finger touches on the pad
  arrive as independent `UITouch`es, which UIKit allows at the same time.
- On touch-down of a hold button the workspace snapshots the current tool state (`toolMode`,
  `eraseInk`, `transforming`/`lassoMode`, `pickingColor`, the active brush and size) into a
  `ToolSnapshot`, applies the held tool, and restores the snapshot on touch-up or cancel. A stroke
  already under way finishes with the tool it started with; the change applies to the next stroke.
- Latch: a tap toggles the same apply/restore.
- Feedback: `UIImpactFeedbackGenerator(.light)` on press; the hover tip (`configureHoverTip` in
  `DynamicSurface`) reflects the held tool; the button shows a pressed state.
- Move page with the Pencil: a flag on `DynamicSurface` routes Pencil touches to the pan and zoom
  path instead of ink while held.

*Dial.*
- A ring with an angular `DragGesture`; each 15° is one step, with
  `UISelectionFeedbackGenerator` per step.
- Size and opacity step the live brush values the island already edits; zoom calls the surface's
  scale; undo history calls `model.undo()` / `model.redo()` per step; page turn calls
  `navigate(±1)`; Parallel angle steps `grimoire.parallel.angle` and `refreshParallelNib()`.

*Placement.* The pad reuses the tool island's floating placement code
(`DomainWorkspace+ToolIsland.swift`): drag by its handle, a position per orientation, fold to a
handle, hidden in Page only, fixed when the layout is locked (E19), reduced in Calm mode.
Settings › Drawing › Companion pad chooses buttons from lists, with a live preview.

*Tests.* Harness: `PadSet` coding and defaults, `ToolSnapshot` apply and restore for every hold.
Simulator: a held button changes the tool and release restores it (press and hold with
`press(forDuration:)` while a second touch draws via `XCUICoordinate`), the latch, dial steps,
and that pad touches leave the page unchanged (pixel comparison). iPad: writing with the Pencil
while a finger holds a button, palm on the pad.


#### E20 as built (16 December 2026)

- The pad is a UIKit control stack, so finger presses on it and Pencil strokes on the page are independent.
- Holds: Erase, Lasso, Pick a color, Highlight, Second ink, Straight lines (`VectorInkView.drawStraight`), Move the page (`VectorInkView.pencilMovesPage` lets the Pencil reach the page pan), Thinner and Thicker (half and double), On a new layer.
- Taps: Undo, Redo, Swap inks, Last tool, Next and Previous page, Capture, Now, Focus timer, Show or hide tools.
- Dial: size, opacity, zoom (a notification to the key window's surface, 10% a step), undo history, pages, Parallel nib angle, 15° a step; tapping its centre changes what it turns.
- Sets are kept per context (write, draw, read) in AppStorage; Lock the layout also locks the pad.

### Technical notes for the open epics (16 December 2026)

**E15 speed.** Settings › About › Performance benchmark (`DeviceBenchmark.swift`,
`BenchmarkFixture`, `BookBenchmarkFixture`) and Smoothness check (`SmoothnessCheck.swift`,
CADisplayLink frame times: median, p95, p99, worst, hitches over 1.5 frame budgets, dropped
frames, milliseconds late per second). Needs the owner's runs on a current build, pasted from
Copy results; budgets and fixes follow (GRI-1101, GRI-1102). Pencil-to-ink latency needs
Instruments on a Mac and is out of scope.

**E17 polish, reliability and accessibility.**
- Review fixes built in f82b919: the test book made without opening it (B1); Escape leaves Page
  only through a hidden `.keyboardShortcut(.escape)` button enabled only in Page only (B2);
  `closeFloatingPanels()` on opening Pages or More, and the screen tour waiting for the colour
  panel to close (B3); the notes bar beside a book rebuilt from `tool()` and
  `workspacePagesMenu`, with the page top-aligned through `DynamicSurface.alignsPageToTop` (L1);
  `.dynamicTypeSize(...xxxLarge)` on the bars with the large content viewer (L2); Pages menu
  icons (L3); the previous-colour back-arrow (L4); stylised paper previews (L5). To verify in the
  next simulator run.
- Low storage: check `URLResourceValues.volumeAvailableCapacityForImportantUsage` before saving,
  importing and backing up; warn below a threshold; a clear message when a save fails for space
  (the transaction model already keeps the last committed revision).
- Storage clean-up: a Settings screen measuring notebooks, retained revisions, assets, books and
  Recently Deleted, with clean-up of old revisions and emptying Recently Deleted.
- Moving from Swift Playgrounds (GRI-504): backup in the Playgrounds build, restore through Files;
  check content and identities, duplicate restores, a failed restore, edits after relaunch. On the
  owner's iPad.
- Accessibility (GRI-1104): the screen tour extended with templates, the reader, index pages, the
  calendar, tables and widgets at the largest text size; VoiceOver order and Split View on the
  iPad from a checklist.

**E18 release candidate.** One TestFlight build: the full simulator suite passing, the owner's
device checklist, a backup and restore round trip, an update from the previous TestFlight build
keeping every notebook, final release notes (GRI-1201 to GRI-1203).

### E21 design: writing feel (planned 17 December 2026)

From the writing research (reference apps, Apple's Pencil guidance). Grimoire's pens are already
ahead of most notebook apps; the gains are a steadier broad nib, sharper corners and fewer tool
changes. Five changes, in build order. Behaviour only: nothing taken from other apps' names,
artwork or layouts. House rule for anything that guesses a gesture: a hold to confirm, a preview,
one-step undo, its own switch, and never active on the broad nib.

**E21.1 The eraser hands the pen back** (small) · built 17 December 2026; highlight-first moved
to later (the ink is erased live, before the highlight pass runs)
- After erasing, lifting the Pencil returns to the last tool actually written with (not the last
  one tapped). Setting: Eraser › Back to the pen after lifting, on by default.
- A whole-stroke mode beside the partial eraser: touching a stroke removes all of it.
- Where highlight and ink overlap, the eraser takes the highlight first.
- Technical: `eraseInk` is a workspace flag; record `toolBeforeErase` when it turns on (toolbar,
  double-tap, palette, pad); `VectorInkView.touchesEnded` on an erase stroke calls back
  `onEraseLift`, which restores the tool unless the eraser was chosen with a long press (pinned).
  Whole-stroke mode hit-tests stroke outlines and removes the stroke ids in one `execute`.
  Highlight-first: run the existing highlighter erase (`onEraseHighlights`) before ink and stop if
  it removed anything.
- Checks: simulator test that eraser → stroke → lift leaves the pen selected; undo restores.

**E21.2 A steady broad nib** (medium)

First increment on the reading branch: opt-in fixed Parallel sweep, 0.5 mm minimum hairline for preset sizes and matching live and saved geometry. See [ADR 006](ADR/006.md) and continuousParallelTest in Verification/main.swift. Second increment adds rotation modes, per-window calibration, prediction isolation and a disposable Parallel practice surface. Physical Pencil acceptance remains open.

See the [implementation and acceptance plan](Writing-Feel-Plan.md) for E21.2 and E21.3. The proposed release uses domain checks, an unsigned device build and physical iPad acceptance.
- The nib keeps its chosen angle (30°, 40°, 45° presets) by default; turning with the barrel
  becomes a choice per pen: Fixed (default), Relative (only roll during the stroke turns it, from
  the angle at pen-down), Follow barrel.
- Edge-on strokes keep a minimum hairline (about the real pen's corner line, 0.5 mm at any size);
  pressure leaves width fixed. Trial solid ink first and defer pressure-based flow.
- Technical: in `PenFeel`, nib angle = preset + (mode == relative ? roll − rollAtDown : mode ==
  follow ? roll : 0); roll lightly filtered (its own one-euro, slow cutoff) and frozen while
  altitude > ~80°. Width = nib × |sin(direction − angle)| clamped to the hairline floor. Late roll
  values are corrected in `touchesEstimatedPropertiesUpdated` the same way force already is. Hover
  preview uses the same angle function so it shows exactly the mark that will land.
- Checks: domain tests for width and continuous coverage (Linux harness), unsigned device build
  and owner check of Textura at 40° with each available mode on iPad.

**E21.3 Smoothing that keeps corners** (medium)

Reading branch trial: Preserve corners is opt-in. The filter responds to pressure on sensitive pens, limits incoming lag during deliberate motion and passes turns over 35° through. Parallel ink keeps the sampled outline. See writingResponseTest for synthetic zoom, jitter and turn checks. Physical loop quality and end-to-end latency remain pending.
- Less smoothing at sharp turns and at light pressure, so blackletter diamonds and hairline
  entries stay crisp; strokes end exactly where the Pencil lifts, with no shift after lifting.
- Steadiness moves both filter terms together, tuned the documented way: remove slow jitter
  first (min cutoff), then fast lag (speed term).
- Technical: `InkStabilizer.filter` gains a turn term: when the raw direction changes by more
  than ~35° over the last few points, raise the cutoff for those samples (pass the corner
  through); scale cutoff up as pressure falls below 0.25. Last point = raw lift point. Steadiness
  maps to (minCutoff, beta) pairs from a small table measured in screen points at the current zoom.
  The committed stroke must match the live one within a sub-pixel (verify in the smoothness check).
- Checks: harness tests on synthetic zigzags (corner error under 0.5 pt) and slow wobble (jitter
  reduced); owner A/B with the old setting on one page.

**E21.4 Writing across page breaks; a blank page always waiting** (medium)
- In continuous scroll a stroke that crosses the gap between pages carries on: it is split at
  the page edge into two strokes, one on each page, so export and erasing stay per page.
- An empty page always waits after the last one in continuous layout; it is not kept, exported
  or counted until something is written on it.
- Technical: the continuous canvas already lays pages in one scroll; route a live stroke to the
  page under its current point and, on crossing, end it on the first page and start a new one
  on the next with the same pen state (pressure and speed carried so the line does not taper).
  The waiting page is a view-only placeholder; the first stroke on it runs
  `newPage(following:)` and the stroke in one `execute` (one undo step).
- Checks: simulator test writing across a break leaves two strokes and no clipped ends; page
  count unchanged until the blank page is used.

**E21.5 Circle and hold to select** (small to medium)
- With the pen, draw a closed loop, lift, then hold the Pencil on it: the loop becomes a lasso
  selection. Lifting without the hold leaves it as ink. Leaving the selection goes back to the pen.
- To avoid selecting a written letter: the loop must be closed, larger than about two line
  heights, and the hold about half a second (the same timing as hold-to-straighten), with the
  loop shown dashed before it turns into a selection.
- Technical: on lift, if the last stroke is closed (ends within ~12 pt) and its bounds exceed the
  size floor, keep its id as a candidate for 1.5 s; a Pencil press inside it held 0.5 s removes
  the stroke (amend into its undo step) and calls the existing lasso with its points. Off for
  the broad nib and in Calm mode if the owner prefers. Setting under Pencil.
- Checks: simulator test with a large loop + hold selects the strokes inside; a small "o" does not.

Planned for later, not in E21: scratch-and-hold to erase (highest misfire risk), drag a line to
make space, the writing window taking its line height from the ruling with manual next line,
richer ink (pooling at corners, two-colour Parallel), pencil grain fixed to the paper, per-pen
pressure curves, squeeze following the iPad's Pencil settings, straightening a selected line.

