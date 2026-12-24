# Scan paper pages into notebooks

Status: approved by the owner, 24 Dec 2026 · First of three deliveries on using paper and iPad
together · Builds on 1.1 and on "One home for each thing" (22 Dec 2026) ·
Build plan: `docs/superpowers/plans/2026-12-24-scan-paper-pages.md`

## Why

The owner writes in A5 paper notebooks and on the iPad, choosing whichever is at hand. They have several
notebooks, one per topic, and are only starting to work out how to organize them. They want to scan
paper pages into the app's notebooks and carry on there, so one notebook can hold both kinds of page.
The scan is also the backup copy of the paper.

Today a paper page can only come in through a workaround. A PDF always becomes a new notebook. A photo
comes in one at a time, as a small clip or as the page's paper, and the app has no camera. No words in
any of them can be found by Search.

The other two deliveries, designed later and one at a time:

- **Practice this page**, with an actual-size view, so the iPad page guides the final handwritten one.
- **Model letters** for calligraphy practice. The [Lightbox](2026-12-24-lightbox-design.md), merged the
  same day by another session, already does this for Textura on paper, at real size. Both later
  deliveries should start from it.

## Goals

- From an open notebook, a paper page becomes a page of that notebook, right after the open one.
- Scan several pages in one go and send each to the notebook of its topic.
- Bring pages photographed or scanned on an iPhone, as photos or a PDF, into a notebook that already exists.
- Write and draw on a scanned page with every tool, without ever harming the scan.
- Find a scanned page by the words written on it, as far as the iPad can read the owner's hand.
- Scans are part of every backup and export.

## Non-goals

- Practice sheets, actual size and model letters (deliveries 2 and 3).
- A list or index of the paper notebooks, and any record of what is or isn't on paper. The owner uses
  the paper notebooks without organizing them.
- Turning scanned handwriting into editable strokes, or a scanned page into reflowed book text.
- Reading the text of PDFs already imported as their own notebooks. The same reading would work for them,
  but that is a separate decision.
- Moving the corners by hand on a photo. The iPad's scanner has this; a photo is either straightened
  automatically or used whole.
- An iPhone app.

## Anti-goals

- A chore: naming, tagging or filing asked for before a page can go in.
- A scan lost because the app closed, a notebook could not be saved, or one command changed every page.
- A pen that lags in a notebook with many scans.
- Search promising to read handwriting it can't.
- Paper pages shown as pending or out of date against the iPad, or the reverse.

## Constraints

- On the device only: no online service, no AI, no new packages.
- Notebooks from before this open unchanged. New stored fields are optional and never renamed later.
- One mutation path (`model.execute` / `model.apply`), and one Undo.
- House rules (KAN-1): accessible names, 44-point targets, Dynamic Type, Reduce Motion, US spelling,
  KAN-128 tokens.
- The camera needs the owner's permission, asked for the first time Camera is tapped. Photos and Files
  need none.
- iPadOS 26 has a [reported fault](https://developer.apple.com/forums/thread/799766) where the system
  scanner's Cancel button is missing on iPad, for apps built with an older SDK or in the compatibility
  look. The release build uses the iOS 26 SDK without that setting, so it should not appear; a build from
  Swift Playgrounds may differ. Check on the iPad, and give the scanner another way out if it does.

## Approaches considered

**How the owner works with paper and iPad** (chosen in conversation)

1. **The notebook itself holds both (chosen).** Paper pages and iPad pages sit side by side in the
   notebook of their topic.
2. A separate plan that points at pages. It has to be kept up to date, which is the chore to avoid.
3. Templates and index pages with what exists today. Nothing to build, but no way to get paper in.

**Where the scan is kept in a page** (my call)

1. **As the page's PDF background, with a small mark saying it is a scan (picked).** This is how imported
   PDF pages are kept. Drawing, thumbnails, exports, replay and backups already handle it, the eraser
   can't reach it, and it is stored once, apart from the ink, so a stroke doesn't rewrite it. An older
   version of Grimoire still shows the scan. PDFs from an iPhone need no conversion. The cost: the few
   places that take "has a PDF background" to mean "from a printed book" must learn to skip scans (see
   Rules that protect the scan).
2. As the page's paper image. Also stored apart from the ink, but unsafe: a new page copies the paper of
   the page before it, and "notebook paper", page templates and manuscript setups replace it. One tap on
   "Remove custom paper from every page" would delete every scan.
3. As a picture layer. The scan could be moved, erased or hidden by accident, and it would be saved
   again with every stroke on the page.

**The camera** (my call): the system document scanner. It finds the page's edges, straightens it, takes
several pages in a row and lets the corners be fixed by hand. A camera screen of our own would be more
work to do the same thing.

## The design

### Getting there

**Scan paper pages** is one row, in ⋯ under *Add*. It is also in the Library beside Import, and in the
command palette (which also finds it by "scan", "camera", "digitize", "photo" and "PDF").

It opens one screen with three ways in, used as often as wanted before anything is added:

- **Camera**: the system scanner, page after page.
- **Photos**: several at once. Each is straightened to the page's edges when they are found, with *Use
  the whole photo* to go back.
- **Files**: a PDF or pictures. Every page of the PDF comes in.

### The review screen

```
 Cancel              Scan paper pages               Add 4 pages
 ──────────────────────────────────────────────────────────────
  [ Camera ]   [ Photos ]   [ Files ]       Paper size:  A5 ▾

  ┌────────┐   ┌────────┐   ┌────────┐   ┌────────┐
  │        │   │        │   │        │   │        │
  │ page 1 │   │ page 2 │   │ page 3 │   │ page 4 │
  │        │   │        │   │        │   │        │
  └────────┘   └────────┘   └────────┘   └────────┘
  Herbs         Herbs        Moon         Moon
  this page     this page    journal      journal

  Select       2 selected:   Send to… ▾   Rotate   Split   Delete
```

- Every page starts with the open notebook as its destination, so scanning for one topic takes no extra
  step: scan, then Add. From the Library there is no open notebook, so one is asked for once: any
  notebook, or a new one with a name.
- **Send to…** changes the destination of the selected pages, to any notebook or a new one.
- Pages can be dragged into order, rotated and deleted. **Split** shows for a page wider than tall: an
  open notebook photographed whole becomes its left page and its right page, cut down the middle.
- **Paper size** starts at A5 and remembers the last choice (A5, A4, US Letter). For a PDF, *As in the
  file* is offered too and is the starting choice. The page's short side takes the paper's short side and
  the long side follows the scan, so letters are never stretched and there are no white bands.
- **Add** puts the pages for the open notebook right after the open page, in its section and in the order
  shown, and opens the first of them. Pages for other notebooks go at their end. A message says where
  they went ("Added 2 pages here and 2 to Moon journal") with **Undo**, which takes them all back.
- If one notebook can't be saved, its pages stay on the review screen with the reason. The others are in.
- **Cancel** asks first when there are pages, and says how many would be discarded.
- Pages waiting on this screen are kept on disk. If the app closes, they are there the next time Scan
  paper pages opens.

### On the page

A scanned page works like any page: every pen, brush and highlighter, sticky notes, links, tags, bookmark,
moving, sending to another notebook, export. The eraser, the scribe's knife and the lasso act on what was
written on the iPad, never on the paper's own ink.

Two limits, as for PDF pages today: it can't be extended or made endless, and at high zoom it is only as
sharp as the scan. The message for the first says "scanned page", not "PDF".

### Rules that protect the scan

- "Notebook paper", removing paper from every page, manuscript setups and template updates leave scanned
  pages as they are. No lines or guides are added to a scan unless the owner turns them on for that page.
- A new page after a scan takes its paper and lines from the nearest page before it that isn't a scan, or
  the notebook's defaults. Without this, a dotted notebook would turn blank after the first scan.
- A scan doesn't make a notebook a "PDF notebook": it does not offer to become a reflowed book, and scans
  are not counted when a page is matched to its place in a book. A scan in a book's notes must not shift
  the page numbers of the book.
- Saving a page as a template leaves its scan behind, as with PDF pages.

### Finding its words

- After pages are added, the iPad reads them in the background, in the language already chosen for
  handwriting, while the pen is not in use. If a PDF page carries its own text, that text is used.
- The scan's words are kept apart from the words of what is written over it. A scan never changes, so it
  is read once; writing on the page never makes the paper's words disappear from Search.
- Search finds the page and opens it at the line, as it does for handwriting today. A #theme written on
  paper counts like one written on the iPad.
- Scans not read yet join the count Search already shows ("3 pages of handwriting haven't been read yet"),
  with the same button to read them.
- *Recognize handwriting* shows both texts, each with its heading, and either can be corrected by hand.
- The words are saved in backups and brought back with them.

**How well it reads is not known.** Apple's recognizer is made for print and clear handwriting; joined-up
handwriting in Portuguese may come out poorly, and calligraphy most likely will. So this is the second
stage of the build, after a trial on the owner's own pages. Help says "may find", never "finds".

### Size and speed

- A scan is kept in color at up to 300 dots per inch on its paper size: about 1 MB for an A5 page
  (estimate; measure on real pages). A hundred pages would be about 100 MB, in the notebook and in each
  backup that includes it.
- The storage warnings used for PDF import apply before adding.
- Up to 100 pages at a time, as with PDF import.
- Pages are prepared one at a time, off the main thread, so a long batch neither freezes nor runs out of
  memory.
- Saving compares each stored PDF page with the file on disk every time. With many scans that adds up on
  every save, so pages whose background has not changed since the last save should skip it. (Measured
  while planning: each stroke has the same cost. The plan fixes both first.)
- Clearing the version history has to free the scans of deleted pages. Today it keeps every PDF image
  for good, which matters more once bad scans are deleted and taken again. (Found while planning.)

## Order

1. The owner finishes the iPad test route for 1.1.
2. "One home for each thing" goes out alone, as approved.
3. **This, stage 1:** scanning, photos and PDFs into notebooks.
4. **This, stage 2:** finding their words, if the trial is good enough for the owner.
5. 1.2 Illumination, or delivery 2 (Practice this page): the owner chooses then.

## Done when

On Linux, in the harness:

- A notebook saved before this opens and saves unchanged, and a scanned page survives save, reload, backup
  and restore with its image, its mark and its words.
- Notebook paper, removing paper everywhere, setups and template updates leave the scan byte for byte.
- A new page after a scan takes the paper of the nearest page that isn't one.
- A notebook with scans and no imported PDF doesn't offer reflow, and scans don't shift book page numbers.
- A stroke on a scanned page writes that page and no image, with 100 scans in the notebook.
- Destinations: order kept, the open notebook's pages after the open page, the others at the end, one
  notebook failing leaves the rest added, and Undo removes them all.
- A scan's words are found by Search, still found after ink is added to the page, and counted as unread
  before they are read.
- Page size from a scan's shape: A5, A4, Letter, portrait and landscape, and split halves.

On the iPad, by the owner:

- Scan three A5 pages into two notebooks in under a minute, without help.
- The scanner opens, can be cancelled and returns pages, in portrait, landscape and Split View.
- With the camera refused, Photos and Files still work, and the screen says how to allow the camera.
- Photos and a PDF sent from the iPhone arrive in an existing notebook.
- Writing on a scan feels the same as on any page, including in a notebook with 100 scans.
- Quit the app on the review screen; the pages are still there.
- The reading trial: five of the owner's own pages. Search for ten words that are on them and count how
  many it finds.

## Left to the builder

- Names of the stored fields, the look of the review screen within KAN-128, and where waiting pages are
  kept on disk.
- How a picture becomes a one-page PDF without losing quality twice, and the exact picture quality.
- How long a page waits before it is read, and in what order.
- The rules (destinations, page size, protected scan, words) belong in `Core/Domain`, where Linux can test
  them. The camera, the pickers and the reading are thin layers over them.

Where the work is: `Core/Domain/DocumentDomain.swift` (the mark), `PageOrganization.swift` and
`NotebookTools.swift` (new pages, paper), `Manuscript.swift`, `PageTemplates.swift`, `ReflowBook.swift`
(`NotebookBook`), `DomainPackage.swift` (saving), `NotebookIndex.swift` and `UnifiedSearch.swift` (words),
the backup in `NotebookTools.swift`, `NavigationMap.swift`; `PDFNotebook.swift`, `IntelligentNotebook.swift`,
`DomainWorkspace+Sorting.swift` (sending pages), `DomainWorkspace+BooksIndex.swift` (reflow),
`DomainWorkspace+Colors.swift` (the palette), `HelpGuide.swift`, `FeatureTour.swift`; the camera purpose
text in `project.yml` and `Package.swift`; `DATA_CONTRACT.md`, `DOCUMENT_FORMAT.md`, `TEST_PLAN.md`,
`Release-Notes.md` and a new ADR (015, after 013 and 014 of 1.1).

## Calls made without the owner (check these)

1. **The app holds the complete version.** Paper has only what the owner wants on it, and the app never
   says that one is missing something from the other.
2. New scans land right after the open page, not at the end of the notebook.
3. Paper size starts at A5.
4. An open notebook photographed whole can be split into two pages. The owner didn't ask for this; it
   comes from using bound notebooks.
5. Scans keep their color. There is no black-and-white mode.
6. Reading the words waits for the trial.
7. It goes after the menu change and before 1.2.
