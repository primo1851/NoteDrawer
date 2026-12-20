# Importing templates and making them interactive

Date: 20 December 2026. Status: design approved by the owner in conversation ("Continue" on the
proposal); calls marked *(builder's call, made in the write-up)* were filled in afterwards.

## Why

Templates today can only be made inside Grimoire, from one of your own pages. The planners and
journal pages people actually buy or download come as PDFs, often "hyperlinked" planners whose
tabs, month buttons and printed checkboxes are what make them usable. Grimoire drops all of that:
a PDF comes in only as a new notebook, its links are thrown away, and a printed box is a picture.
There is also no way to give a template to someone else or move it to another iPad on its own.

Success: a downloaded hyperlinked planner imports and its tabs work with a finger tap while the
Pencil keeps writing; a PDF page can become a template; printed boxes can be ticked and show up in
Actions; a template can be shared as one file and imported elsewhere.

## Goals

1. **Links in imported PDFs work.** Importing a PDF as a notebook keeps its link annotations:
   links to another page of the same PDF, and links to websites.
2. **Tap areas on any page.** A page can carry *tap areas*: rectangles that go to a page, open a
   website, or act as a checkbox. Imported links become tap areas; you can also draw your own.
3. **PDF pages as templates.** Import › Template from PDF turns the pages you pick into templates
   in a collection you choose, with the PDF page as the template's paper.
4. **Checkbox areas.** A checkbox area ticks and clears with a tap, draws a tick over the page, and
   is listed in Actions with the other checkboxes.
5. **Template files.** A template can be exported as one file and imported on another iPad.

## Non-goals

- Exported PDFs keeping their links as live links *(builder's call: later; ticks are drawn into
  exports, links are not written as annotations yet)*.
- PDF form fields other than checkboxes (text fields, radio groups, dropdowns): not imported.
- Links to other files, named destinations in other documents, JavaScript or launch actions:
  ignored.
- Importing GoodNotes, Notability or other apps' own template formats.

## Anti-goals (would make this a failure even if it works)

- A Pencil stroke that starts on a link following the link instead of writing. Writing over a
  planner must feel exactly as it does today.
- A tap on a link that loses ink, or an accidental page jump with no way back.
- Opening a website without asking.
- An imported file that can damage the library: everything read from a PDF or template file is
  validated (finite, inside the page, bounded counts) before it touches a notebook.

## How it behaves

### Following and ticking

- **One-finger tap** on a tap area follows it (page or website) or ticks it (checkbox). Drawing is
  already Pencil-only (`drawingPolicy = .pencilOnly`) and a single finger tap on the page is
  unused, so this conflicts with nothing. Two- and three-finger taps (undo, redo) and the finger
  double tap keep their meaning.
- **Pencil** writes over tap areas in every writing tool. With the **Select** tool, a Pencil tap on
  a tap area follows or ticks it.
- Going to a page uses the normal page navigation, so the existing Back control returns.
- A website asks first: "Open example.com in Safari?" with Open and Cancel. Only `http`, `https`
  and `mailto` are offered; anything else is ignored.
- Pencil hover over a tap area shows a faint outline; a tap flashes it briefly (no flash with
  Reduce Motion). VoiceOver exposes each area as a button named by its label ("Go to March",
  "Checkbox: Call Sam, not done").

### Tap areas on a page

New optional field on `DomainPage`:

```swift
struct PageTapArea: Codable, Equatable, Identifiable {
    enum Action: Codable, Equatable {
        case page(UUID)          // a page of the same notebook
        case web(String)         // http, https or mailto
        case checkbox(done: Bool)
    }
    var id = UUID()
    var x, y, width, height: Double   // page points, top-left origin, unrotated page
    var action: Action
    var label: String?                // what Actions and VoiceOver show
}
var tapAreas: [PageTapArea]? = nil
```

Validation (domain, in `DomainDocument.validate`): at most 500 per page; finite values; positive
size; the rectangle at least partly on the page; `label` at most 200 characters; web targets only
the three schemes and at most 2,000 characters. A `.page` target missing from the notebook is kept
but shown as "Linked page is gone" and does nothing *(builder's call)*. Duplicating a page keeps its
areas; a `.page` area pointing at a page in the same notebook keeps pointing there.

Editing: Page card › **Tap areas…** shows the page with every area outlined. Drag to draw a new
one, then choose *Go to page* (page picker), *Open website* or *Checkbox*, and an optional label.
Tap an area to change or delete it. Undo covers every change. This is the same editor whether the
page is in a notebook or is a template being edited.

### Importing a PDF as a notebook (existing path, extended)

`PDFNotebook.make` reads each page's `PDFAnnotation`s of type link before keeping the page:

- a destination in the same document → `.page` with the new page's ID (resolved after all pages
  are made; links to pages left out as unreadable are dropped);
- a URL action with an allowed scheme → `.web`;
- a checkbox widget (button field, checkbox) → `.checkbox`, ticked if its value is on, labelled
  with the field name when it has one;
- anything else is ignored.

The annotation rectangle is converted from PDF space (bottom-left origin, crop box offset, page
rotation 0/90/180/270) to page points. That conversion is a pure domain function so the harness
can test every rotation. The PDF page itself is still kept unchanged as the page's background, so
the printed tab or box stays visible underneath.

### Importing PDF pages as templates

Library › + New › Import… gains **Template from PDF**. After choosing the file:

1. A grid of page thumbnails, all selected; tap to deselect. Above it, the collection (an existing
   one or a new name) and a name pattern, default "<file name> – page N" *(builder's call)*.
2. **Add templates** makes one template per selected page, at most 100 per import and within the
   library's 200-template limit (the sheet says how many will fit).

Each template's page has the PDF page as its paper (`pdfBackground`), its size and DPI, one empty
writing layer, and its tap areas except `.page` links (they pointed into a PDF that won't exist
on the new page) *(builder's call)*. `PageTemplate.valid` is changed to allow `pdfBackground`; its
existing 40 MB limit still applies per template. Making a page from such a template copies the PDF
background, which the package already stores as a PDF asset.

### Saving a template from a page

`PageTemplate.init(from:)` now keeps `pdfBackground` and tap areas (it already drops links,
bookmarks and properties). `.page` areas are dropped, `.checkbox` areas are cleared to not done.
So "Save as template" works on an imported planner page too.

### Checkboxes in Actions

`ActionItems` also gathers `.checkbox` tap areas. An item from an area is identified by notebook,
page and area ID instead of layer and line, and is ticked through the same command that ticks the
area on the page. Its text is the label, or "Checkbox on <page name>" when it has none. A ticked
area draws a tick (in the page's ink colour, about 70% of the area's height) on screen, in
thumbnails, in print and in export.

### Template files

- Template menu (in the template picker and while editing a template) › **Export…** writes
  `<Name>.template.json`: `{"grimoireTemplate": 1, "template": <PageTemplate>}`. A plain JSON file
  avoids declaring a new file type, which the Swift Playgrounds build can't do *(builder's call)*.
- Import… › **Template file** reads it (the general importer also recognises the
  `grimoireTemplate` key in any `.json`). It is decoded, validated, and its size checked (40 MB)
  before anything is saved.
- If a template with the same ID exists: **Replace** (pages made from it can then be updated as
  today) or **Keep both** (the import gets a new ID and " (imported)" on its name). Otherwise it is
  added as is, keeping its ID so a later re-import can replace it.
- Correspondence-table choice fields refer to a table by ID; if that table isn't on this iPad the
  field keeps its typed choices and drops the table *(builder's call)*.

## Approaches considered

1. **Tap areas as page data, PDF links translated on import** *(chosen)*. One model serves
   imported links, hand-made areas, templates and checkboxes; everything is testable in the
   domain harness and survives backups, since it is part of the page.
2. **Use PDFKit's live annotations at runtime** (read links from `pdfBackground` whenever a tap
   lands). Less code, but works only for PDF pages, can't be edited, can't carry checkboxes into
   Actions, and needs PDFKit in the hit-test path.
3. **Rasterise PDF template pages into paper images.** Fits the current template rule against
   `pdfBackground`, but loses crispness at zoom and the 12 MB paper limit is too small at 300 dpi.

## Constraints

- Domain code (`Sources/Core/Domain`) must stay Foundation-only and compile on Linux for the
  harness; PDFKit reading stays in `Sources/Features/Notebook/PDFNotebook.swift`, which hands plain
  values to the domain.
- Existing limits stay: 100 pages and 100 MB per PDF import, 200 templates, 40 MB per template.
- Older notebooks without `tapAreas` open unchanged; the field is optional.

## Tests

Domain harness: rectangle conversion for each rotation and a cropped page; validation rejects
non-finite, oversized, off-page and bad-scheme areas; link resolution drops links to skipped pages;
template from page keeps the PDF and clears checkboxes; template file round trip, replace and
keep-both; Actions lists, ticks and clears area checkboxes; a page with areas survives save,
reopen, duplicate and a backup round trip. UI test: import a two-page linked PDF fixture, tap the
link with a finger and land on page 2; write a Pencil stroke across the link and stay on page 1.

## Left to the builder

File and view layout, exact wording beyond what's above, tick drawing details, the thumbnail grid's
look, and how the tap-area editor's handles feel, following `DESIGN_SYSTEM.md`.
