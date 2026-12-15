# Grimoire · Development roadmap (15 December 2026)

Built for three uses: work notes, reading notes on PDF and EPUB books, and a grimoire or book of
shadows. One TestFlight build per finished epic. Epics E1 to E6 are done.

1.0 is for the owner's own use through TestFlight, not the App Store: no store listing,
review, support pages or privacy policy. Interface comes before polish, because the code split
it starts with makes every later epic safer, and daily use of the new interface will show which
polish matters.

## Phase 1 · Finish 1.0

| # | Epic | What it delivers | Why now |
|---|---|---|---|
| E7 | Interface and Pencil shortcuts | Floating tool island you can place anywhere; Page card on the right (template, fields, moon and date, tags, backlinks); Library with Work, Reading and Grimoire labels, Continue cards, quick-start templates and today's moon; the Apple Pencil as a shortcut tool (see below). First, the notebook screen's 5,000-line file is split so later work stays safe. | Changes how every page feels; decided in the mockups |
| E8 | Books and templates polish | Reader: search inside a book, highlights shown on Original pages, a page-by-page mode; books and fonts in portable backups; turn an existing PDF notebook into a reflowed book. Templates: choice and long-text fields, editing a template directly, thumbnails with drawings and components, updating pages in every notebook. | Rough edges of E5 and E6 found in daily use |
| E9 | Precision | Editable Bézier curves and a grid tool, completing measured drawing (sigils, diagrams, layouts) | Was E7 |
| E10 | Speed | Budgets from your benchmark runs; fixes for page turn, opening, memory and dense pages | Needs the benchmark rerun on a current build |
| E11 | Reliability and accessibility | Low storage, storage clean-up, moving notebooks from Swift Playgrounds; VoiceOver, large text, Split View and portrait across templates, reader and index pages | Was E9 |
| E12 | Release candidate | Full acceptance run on one TestFlight build, data safety checks, release notes; onboarding refresh if wanted | Was E10; no App Store work |

## Phase 2 · After 1.0 (owner decision: out of 1.0)

- iCloud sync between devices.
- Text recognition for scanned PDFs, so they can be reflowed too.
- Audio recording tied to the page; time-lapse replay and video export; presenting mode.

## Ideas to decide on

- Grimoire extras: a moon and sabbat calendar view that opens the day's pages; correspondence
  tables as linked data (herbs, crystals, planets) that index pages can draw from; a sigil and
  sacred-geometry tool set on top of E9.
- Work extras: action items gathered across meeting pages; a weekly review index.
- Reading extras: export a book's highlights and quotes as one page or Markdown; reading
  progress on the book card.
- System: widgets (today's moon, continue page), Shortcuts actions (new page from template),
  Apple Pencil Pro squeeze and barrel roll for tool switching, running on a Mac.

## Pencil as a shortcut tool (E7, to be chosen)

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

## Other hardware as controls (to be chosen)

Devices the owner may already have, used in ways notebooks apps usually do not:

- AirPods head gestures: nod or shake (AirPods Pro 2, 4) to turn pages or undo while both hands
  are busy; apps can read head motion from supported AirPods.
- Apple Watch: the Digital Crown as a dial (undo history, brush size, page riffle) and the
  double-tap gesture as an action; needs a small Watch app.
- iPhone as a companion: a palette and tool deck in your other hand, the book shown on the
  phone while the iPad holds the notes, or the camera to scan a page straight into a notebook.
- Voice: say a command ("new ritual page", "quote that") or fill a template field by speaking,
  recognised on the device.
- Game controllers and MIDI knobs: a shortcut deck, as many digital painters use.
- Front camera hand gestures: a hand wave turns the page without touching the screen.

## Decided

1. 1.0 is for the owner's own use through TestFlight.
2. Interface (E7) before polish (E8).
3. Pencil shortcuts join E7; the other ideas wait.
