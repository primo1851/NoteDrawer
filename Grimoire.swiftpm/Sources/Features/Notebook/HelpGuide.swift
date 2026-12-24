import SwiftUI

/// Settings › Help (E17): where everything is and how it works, the same guide the owner reads
/// outside the app. Names in `name` are the words on screen, so the guide can be searched for them.
enum HelpGuide {
    struct Item: Identifiable {
        let name: String
        let place: String
        let how: String
        var id: String { name + place }
    }

    struct Topic: Identifiable {
        let title: String
        let symbol: String
        let intro: String
        let items: [Item]
        var id: String { title }
    }

    static let topics: [Topic] = [
        Topic(title: "Quick map", symbol: "map", intro: "The page fills the screen under one top bar, with the tools floating over it.", items: [
            Item(name: "Back", place: "Top bar, far left", how: "Back to Home or the Library, wherever you opened the notebook from. Home has Continue and Recent; the sidebar has the Library, Calendar, Search, your space's places and Settings."),
            Item(name: "Notebook menu", place: "Top bar, the notebook's title", how: "Switch notebook, New notebook, close the current tab; then Notebook outline, Contents, Go to, Today's page, Search, Export, Replay, Open in new window, the three panels and Back to previous passage."),
            Item(name: "Undo and Redo", place: "Top bar, middle", how: "Also a two-finger tap to undo and a three-finger tap to redo."),
            Item(name: "Page card", place: "Page menu › Page › Page card", how: "The page's template and fields, moon and date, tags and backlinks, Update from template and Save as template."),
            Item(name: "Read", place: "Top bar, open-book icon", how: "In a book's notes notebook, opens the book."),
            Item(name: "Pages", place: "Top bar, the 2 / 5 pill", how: "Previous and next page, Page thumbnails, the outline, guides and Writing zoom. Swipe or use ⌘[ and ⌘] to turn pages."),
            Item(name: "Add page", place: "Top bar, + beside the pages", how: "A new page after this one."),
            Item(name: "Search and Export", place: "Top bar, magnifier and share icons", how: "Search every notebook (⌘F); export the notebook (⌘E)."),
            Item(name: "More", place: "Top bar, far right (…)", how: "One level, in three sections: Page (Page card, Page setup, guides, sticky note, clip, Paste, links, reference window), Tools (Tool controls, Layers, Transform, Smudge, Recognize handwriting) and View (Companion pad, Page only, Command palette). Moon calendar, Correspondences and the Work places are in the sidebar."),
            Item(name: "Writing that shows through", place: "Page settings › New pages › Both sides of the paper", how: "Shows the other side of each leaf faintly through the paper, mirrored. It is off until you turn it on for a notebook. It never shows in search, in selections, in Calm mode or with Increase Contrast. PDF and PNG exports have their own switch for it."),
            Item(name: "Paper grain", place: "Page settings › This page › Paper finish", how: "Choose Off to keep only the paper tint, or try 50%, 100% or 150%. New pages affects new pages. Applying the finish to all pages also replaces their grain. A full-page image can cover the texture. Parchment and Smooth hold ink crisp; Laid, Cotton and Kraft let a little creep into the fibers."),
            Item(name: "Favorite pens", place: "Pen and brushes › Manage presets", how: "Save and pin your pens. Use Edit to move your favorites to the top and turn on Favorites palette in Write. Tap a pen to switch. Hold the floating handle for the full list. Hide tools while writing keeps the line clear."),
            Item(name: "Tool island", place: "Floating, bottom of the page", how: "Tap the handle to collapse the tools. Tap the small pen tip to expand them. Drag the handle to move the tools. Pen (tap it again for pens and brushes), highlighter, eraser, Lasso, then the current ink (ringed; tap for colors) and two recent inks."),
            Item(name: "Take the tour", place: "Settings › Help, the welcome card, or the command palette", how: "A step-by-step walk through the main features that picks up where you left it."),
            Item(name: "Low storage", place: "Settings › Storage", how: "Shows the free space on this iPad. Grimoire warns before saving, importing or backing up when less than 200 MB is free, and an import or backup that cannot fit stops before it writes anything. Your last saved version is always kept."),
            Item(name: "What takes space", place: "Settings › Storage › What takes space", how: "Sizes for notebooks, version history, books, Recently Deleted and other files. Clear version history keeps the current version of every notebook; Empty Recently Deleted removes those notebooks for good. Each asks first."),
            Item(name: "Settings", place: "Library, gear icon (⌘,)", how: "Appearance, Drawing, Apple Pencil, Organizing and calm, Notebook, Storage, About and Help."),
        ]),
        Topic(title: "Library", symbol: "books.vertical", intro: "The Library holds every notebook and book. The × at the top right goes back to your notebook.", items: [
            Item(name: "Spaces", place: "Library sidebar", how: "Work, Reading, Grimoire and any you add, plus Pinned, Recent, Open notebooks, Unfiled and Recently Deleted. The sidebar icon at the top left hides or shows it."),
            Item(name: "Edit spaces", place: "Sidebar › Space › Edit spaces", how: "Rename a space, change its symbol or add another. Choose the cover, paper and pen its new notebooks start with. Removing a space you added keeps its notebooks in the Library."),
            Item(name: "Sort notebooks", place: "Sidebar › Space › Edit spaces › Sort notebooks", how: "Lists the notebooks without a space, to choose one for each or put the rest in one space. It also appears once by itself, on Home. Any you skip stay under All."),
            Item(name: "Continue", place: "Library, top", how: "Resume the latest book and notebook together, with the saved chapter and notebook page. Open notebook only returns to writing. Older sessions appear below. If the source book is unavailable, open the notes separately and restore the original book from a backup."),
            Item(name: "Notebook menu in the Library", place: "Tap a notebook's name under its cover, or touch and hold the cover", how: "Open, Open in new window, Pin, Rename, Duplicate, Space, Move to folder, Design cover, Cover, Recover a separate copy, Move to Recently Deleted (with Undo)."),
            Item(name: "Desks", place: "Sidebar › Desks", how: "Tap the desk name to create or switch desks. Desk options switches between a bounded or infinite desk, a list and side-by-side pages. Drag references to arrange them. Pinch to zoom. Use the list to find a page outside the view."),
            Item(name: "Loose sheets", place: "Desks › desk name › New loose sheet", how: "A single page kept in the Library. Its Page options menu can duplicate it or move it into a notebook. Moving takes desks and links along and offers Undo. Remove reference only takes the page off the desk."),
            Item(name: "Pin to desk", place: "Pages › Pin to desk", how: "Keep a reference on the current desk. Tap the page to edit the original, then Back to see your changes. Removing a reference keeps the original page."),
            Item(name: "Lightbox", place: "Sidebar › Lightbox", how: "Lay paper on the iPad and write over calligraphy at the size of a 1.5 mm Parallel pen. Choose guide lines alone, basic strokes, one letter, an alphabet or your own words in Textura, and whether to show the stroke order. Check the size once with a bank card. Use with paper fills the screen and ignores your hand; hold the top right corner for two seconds to close it."),
            Item(name: "Design cover", place: "Notebook actions › Design cover", how: "Preview a color, material and binding, then Save or Cancel. Cover restores a classic style or the first page. Image covers keep their artwork. Portable backups include designs. An exported notebook does not."),
            Item(name: "Pinned", place: "A notebook's menu in the Library › Pin", how: "A small pin marks the cover; Pinned in the Library sidebar lists them, and they show on Home under Pinned."),
            Item(name: "Search", place: "Library, search field", how: "Finds notebooks by name; In books also searches inside every book."),
            Item(name: "View and sort", place: "Library, the arrows icon at the top right", how: "Choose Covers and adjust Cover size, or use List. Sort by recently opened, name or page count. Accessibility text sizes use List."),
            Item(name: "Restore", place: "Library › Recently Deleted", how: "Brings a deleted notebook back."),
            Item(name: "New", place: "Library, the + New button", how: "Blank notebook (in the space you are viewing, with its cover, paper and pen), Daily log, Read a book, Moon journal, or Import."),
            Item(name: "Import", place: "Library › + New › Import…", how: "Editable notebook, Book to read (EPUB or PDF), PDF pages to write on, SVG paths, or a Portable backup."),
            Item(name: "Export notebook", place: "Top bar, share icon (⌘E)", how: "PDF of the notebook or a page range, PNG of the page (also transparent or 16-bit), SVG, Markdown with artwork, or an editable notebook. Each shows the page and what the format leaves out before you export."),
        ]),
        Topic(title: "Writing and drawing", symbol: "pencil.tip", intro: "Writing and drawing are Apple Pencil only; fingers move, zoom and select.", items: [
            Item(name: "Pen or brush", place: "Tool island, tap the pen while it is in use", how: "Tap the pin for saved favorites. The active Parallel pen opens with its settings first. Guides opens the same editor as Page settings. Brush Library and Manage presets are at the bottom."),
            Item(name: "Natural strokes", place: "Pen and brushes › Pencil response", how: "Choose Calligraphy and enable Natural strokes and Preserve corners. Practice small turns and light joins. Try a fountain or dip pen for soft ends. The Parallel pen keeps a flat edge."),
            Item(name: "Find my pressure", place: "Pen and brushes › Pencil response or Settings › Apple Pencil", how: "Write a few words as usual; Grimoire sets the pressure so your ordinary pressure sits half way, and every pen swells only when you press harder."),
            Item(name: "Steadiness", place: "Settings › Drawing › Stroke", how: "How much the shake of slow, careful lines is smoothed away. Toward Steady for calm lettering, toward Light to keep every small movement. It feels the same at any zoom, on the small page beside a book too."),
            Item(name: "Straight lines", place: "Draw a line and keep the nib still", how: "After half a second the line straightens; keep moving to set where it ends, then lift. Lines shorter than about a centimetre stay as written. Settings › Drawing › Hold to straighten lines."),
            Item(name: "Pressure curve for each pen", place: "Pen and brushes › Pencil response", how: "Open Pressure curve under a pen to bend how it answers pressure, on top of Pressure for every pen: drag the points, tap to add one, Reset to linear to undo. Smooth pressure by distance calms pressure jitter while the nib creeps; it is on with Natural strokes unless you turn it off."),
            Item(name: "Real pens", place: "Pen › Real pens", how: "Pencil (graphite on the paper's grain; tilt it to shade with the side of the lead), Fineliner (even), Fountain pen (wider when slow), Dip pen (hairlines, a strong swell, ink pooling where the nib rests; it fades as the ink runs low, and lifting it for two seconds dips it again), Ballpoint (thin and nearly even), Sketch pen (tapered at both ends, very pressure-sensitive) and Inker (a bold, steady line, like a felt-tip inking pen). Quick lifts leave a tail."),
            Item(name: "Light and dark in a stroke", place: "Pen and brushes › Light and dark", how: "Ink is lighter where the pen is quick and darker where it slows, turns or stops. Each pen has its own strength, and None gives flat ink. Pages written before stay flat until you choose Shade older ink in the Notebook panel, which you can undo. Settings › Drawing › Living ink turns the look off everywhere."),
            Item(name: "Age the page", place: "Notebook title › Age the page", how: "Shows the page as it might look in 1, 50, 150 or 300 years: the paper warms, iron gall and verdigris turn brown, red lead darkens, orpiment fades and carbon black stays. Drag the slider or choose an age. It is only a view, and the share button exports a PDF or image at the age shown."),
            Item(name: "Replay a page", place: "Notebook title › Replay page", how: "Plays the page's pen strokes back in the order and at the pace you wrote them, with long pauses shortened. Scrub with the slider, choose 1× to 8×, and Export video saves an MP4 to share. Strokes from imported brushes, images and text appear with the rest of the page."),
            Item(name: "Parallel pen", place: "Pen › Parallel pen", how: "A flat nib in 1.5, 2.4, 3.8 or 6.0 mm for blackletter and italic. Nib angle 30°, 40° or 45°; Fixed keeps that angle. With Apple Pencil Pro, Relative resets at each stroke and Follow keeps the barrel turn between strokes. Tilt, with any Apple Pencil, turns the nib with the way the Pencil leans, as a pen held in the hand does. Preserve corners follows fast turns more closely. Continuous hairlines connects thin marks in Fixed, Relative and Follow. Older builds cannot display a layer containing those strokes. Dry, streaky ink leaves fine gaps along the stroke. The calligraphy guides follow the pen: choosing another size resizes them in nib widths (Guides › Follow the Parallel pen); Textura, Rotunda and Fraktur set the proportions; Nib ladder marks the letter height in nib squares at the start of each line."),
            Item(name: "Manuscript inks", place: "Ink color › Wheel, under the starter palette", how: "Iron gall, carbon black, sepia and oak gall for text; vermilion and red lead for rubrics; ultramarine, verdigris, orpiment and Tyrian purple for capitals. Iron gall goes on pale and darkens from the time it was written; Settings › Drawing › Iron gall ink darkens sets how long that takes."),
            Item(name: "Brush Library", place: "Pen › Brush Library", how: "Your brushes; import brush files from other apps, with a report of what carried over."),
            Item(name: "Size and opacity", place: "Floating palette › Pen adjustments, or Page menu › Tools › Tool controls", how: "Vector pens offer width and opacity with a live sample. Plus and minus change Parallel width by 0.1 mm or round pens by 0.1 pt. The selected nib size has a checkmark. Hold the palette handle for the same action in a compact layout. The sample and practice paper adapt to light ink. The notebook paper stays as selected. The squeeze dial also changes size."),
            Item(name: "Color", place: "Tool island, color dot", how: "Wheel and brightness, palettes, Add current color, Previous color and recent inks."),
            Item(name: "Sample page color", place: "Color panel, or touch and hold the page", how: "Takes the color under your finger."),
            Item(name: "Highlighter", place: "Tool island", how: "Marks under the writing; erasing a highlight leaves the ink."),
            Item(name: "Eraser", place: "Tool island", how: "Erases only what it touches. In your writing, lift the Pencil for half a second after erasing and the pen comes back. Touch and hold the eraser for Keep the eraser on (it stays until you choose the pen) and Erase whole strokes. Both are also in Settings › Drawing › Notebook feel. Page menu › Tools › Use round eraser changes its tip."),
            Item(name: "Swatch book", place: "Pages › From template › Swatch book", how: "A page of your inks and pens. Write in an empty row and the ink, pen, width and day are noted beside it. Tap a swatch with a finger to pick up that ink and pen, also for the next page you open. Erase a row to use it again. The swatches dry and age like any other ink."),
            Item(name: "Scribe's knife", place: "Touch and hold the eraser › Use the scribe's knife", how: "Scrapes ink the way a scribe scraped parchment: a faint trace stays, and you can write over it. Search and handwriting reading skip the trace. The eraser removes it completely. The knife stays until you choose the pen or the eraser. It can also be a double-tap or a squeeze shortcut in Settings › Apple Pencil."),
            Item(name: "Lasso", place: "Tool island, Lasso, or draw a loop as a command", how: "The square corner resizes, the round knob rotates and settles on right angles. Copy, Cut, Paste and Duplicate."),
            Item(name: "Circle and hold to select", place: "With the pen, anywhere on the page", how: "Draw a large closed loop, lift, then hold the Pencil inside it for half a second. The loop turns dashed, leaves the page and becomes a lasso selection. Lift without holding and it stays as ink. Small loops such as an o never select, nor does the broad nib. Settings › Pencil › Circle and hold to select."),
            Item(name: "Transform and Smudge", place: "Page menu › Tools › Transform, Page menu › Tools › Smudge", how: "Move, scale or rotate a layer; blend paint with the Pencil."),
            Item(name: "Layers", place: "Page menu › Tools › Layers", how: "Drawing, vector ink, handwriting, image, text and geometry layers; groups, masks, Merge down, Flatten, Fill and Adjust colors."),
            Item(name: "Precision tools", place: "Page settings › Reference, tracing and notebook tools › Precision geometry", how: "The Pen tool for curves, the Grid tool with Snap, measured lines, and Figures for polygons, stars, circles of life, planetary squares and sigils."),
            Item(name: "Pen tool", place: "Precision tools", how: "Tap for a point, drag while placing for handles, tap the first point to close, double-tap a point for smooth or corner, drag the curve to add a point."),
            Item(name: "Writing zoom", place: "Pages menu or Quote actions on a pinned passage", how: "Select text in a book and choose Pin passage. Tap the quotation marks, then Writing zoom. Use Page overview to choose a starting point. Turn on Automatic writing advance to move across the line when you lift the Pencil. Next line returns to the left margin. Reopening Writing zoom remembers your position for this page and book. Hold Previous line to return to the top."),
            Item(name: "Recognize handwriting", place: "Page menu › Tools › Recognize handwriting", how: "Makes the page searchable. Automatically index handwriting reads each page as you write. Search can read the pages you already have."),
        ]),
        Topic(title: "Pages and paper", symbol: "doc.on.doc", intro: "Most page work starts from the Pages counter in the top bar.", items: [
            Item(name: "Page thumbnails", place: "Pages panel", how: "Tap to go. Each page's … menu: Move earlier or later, Move to the start or the end, Move to a notebook…, Choose several pages…, Duplicate, Delete."),
            Item(name: "Sorting pages", place: "Pages panel › Page overview (the grid icon) › Select", how: "Tap pages to choose them, then To the start, To the end or To a notebook (one of yours or a new one). Drag a page to put it somewhere else; dragging one of the chosen pages takes them all. Undo in the message puts pages back."),
            Item(name: "Scan paper pages", place: "Page menu › Page › Scan paper pages, or Library › + New › Scan paper pages…", how: "Use the camera, photos or a PDF. Every page starts with the open notebook: tap pages and choose Send to… for another one, or for a new one. Choose the Paper size, then Add. Undo in the message takes them all back."),
            Item(name: "Fixing a scanned page", place: "Scan paper pages, tap a page", how: "Rotate and Delete. Split cuts a photo of an open notebook into its left and right pages. Use the whole photo goes back to the photo as you took it. Drag a page to change its place."),
            Item(name: "Writing on a scan", place: "The scanned page", how: "Write over it with any pen. The eraser never touches the paper's own ink, and changing the paper leaves the scan alone. Search doesn't read the words on scans yet, only what you write over them."),
            Item(name: "Pages still waiting", place: "Scan paper pages › Cancel › Keep for later", how: "Pages you haven't added stay on this iPad until you add or discard them, even after the app closes. They join your backups once they are in a notebook."),
            Item(name: "From template", place: "Page settings › New page from template", how: "Choose a template for a new page. Add page uses your notebook defaults."),
            Item(name: "Page layout", place: "Pages panel", how: "Single page, two-page spread or continuous scrolling, kept per notebook. In continuous scrolling, write past the foot of a page and the line carries on to the next page when you lift the Pencil; one undo takes back both parts. A blank page waits after the last one: tap it, or write onto it from the page above, and it becomes a page."),
            Item(name: "Paper", place: "Page settings › This page", how: "Choose the size, orientation, paper style, spacing, paper image and finish for the open page. Smaller sizes may hide writing at the edges. Undo restores the previous size."),
            Item(name: "New pages", place: "Page settings › New pages", how: "Choose a size and finish for new pages. Use the previous page’s paper, choose a custom style, or pick a saved setup with guides and a pen. Apply a finish to every existing page only after confirming."),
            Item(name: "Templates", place: "Pages panel › Page template…; Page card › Save as template…", how: "Fields, choices and components. Touch and hold a template to edit it or update every page made from it, with a safety copy and Undo."),
            Item(name: "Index page", place: "Pages panel › Index page…", how: "A live list of pages by field, tag or template."),
            Item(name: "Guides", place: "Page settings or Pen › Guides", how: "Writing lines over the paper. Pin Guides to keep the button on the tool island."),
            Item(name: "Ribbon bookmark", place: "Pages panel, or pull the ribbon down", how: "Marks the page; push the ribbon up to take it off."),
            Item(name: "Sticky notes and clips", place: "Page menu › Page › Add sticky note, Clip a photo", how: "Sit on the page, apart from the ink."),
            Item(name: "Contents", place: "Notebook title › Contents", how: "Sections and named pages of the notebook."),
            Item(name: "Links and backlinks", place: "Page menu › Page › Links and backlinks, or draw an arrow", how: "Link to any page; the Page card lists pages that link here."),
            Item(name: "Graph", place: "Links and backlinks › Graph", how: "Your pages and their links, with nearby pages shown as small pictures of the page. Tags shows tags shared by pages as diamonds; Pictures switches them off. Drag a page to move it, pinch and drag to look around, tap a page for Center and Open. The expand button opens it full screen."),
            Item(name: "Add space below", place: "Pages panel", how: "Lengthens the page."),
            Item(name: "Back to previous passage", place: "Notebook title › Back to previous passage", how: "Returns to where you were before following a link."),
            Item(name: "Reference and tracing", place: "Page settings › Reference, tracing and notebook tools", how: "An image under the page to trace, left out of exports."),
            Item(name: "Reference window", place: "Page menu › Page › Reference window", how: "Another page or picture in a window you can move."),
        ]),
        Topic(title: "Books", symbol: "book", intro: "A book is an EPUB or PDF set in your own type, read beside a notes notebook of its own.", items: [
            Item(name: "Book to read", place: "Library › + New › Import…", how: "Makes the book and its notes notebook in the Reading space."),
            Item(name: "Read reflowed", place: "Top bar of a PDF notebook (closed-book icon)", how: "Turns a PDF notebook you write on into a book read beside it."),
            Item(name: "Read", place: "Top bar of the book's notes notebook", how: "Opens the book full screen. Tap the middle of the page to show or hide its controls."),
            Item(name: "Search in book", place: "Reader, magnifier", how: "Finds words; tap a result to go there."),
            Item(name: "Contents and Go to page", place: "Reader, list icon", how: "Chapters and sections with their page; type a page at the top and tap Go."),
            Item(name: "Floating passage", place: "Pin passage › Quote actions › Float passage", how: "Drag the title to move the passage or the lower corner to resize it. Fold it to keep the line clear. Tap the rectangle to dock it above the notes."),
            Item(name: "Chapter shortcuts", place: "Reader, book title", how: "Jump to a neighboring chapter or open a linked note. Highlights and bookmarks lists every mark."),
            Item(name: "Quiet reading", place: "Reader typography › Turning pages", how: "Enable Hide progress and ribbon with controls. Tap the center to restore controls, or the top when taps turn pages."),
            Item(name: "Highlights and bookmarks", place: "Reader, highlighter icon", how: "Every mark; export them as notes pages or Markdown."),
            Item(name: "Note on a highlight", place: "Highlights and bookmarks › Add note", how: "Writes a note on a highlight; Edit note changes it. Notes go with the highlight into exports."),
            Item(name: "Export highlights", place: "Highlights and bookmarks › Export", how: "Markdown, Markdown for Obsidian, CSV spreadsheet or JSON (W3C Web Annotation); Import highlights (JSON) brings them back, into this or another copy of the book. Each Open in Grimoire link goes to its highlight, wherever it is now, and still finds the book if you import the same file again."),
            Item(name: "Text changed since marked", place: "Highlights and bookmarks", how: "After a refresh, a highlight whose words moved is found again and says so. One that can't be found is kept under Unanchored, to remove or keep."),
            Item(name: "Unanchored highlights", place: "Highlights and bookmarks › Unanchored", how: "Each says why it was not attached: its words are gone, appear in several places, or only similar words were found. Attach here uses the closest match. Reattach… lets you select the passage, then choose Attach highlight here; its color and note are kept."),
            Item(name: "This book or All books", place: "Reader, AA", how: "Keep text settings for one book, or use them for every book without settings of its own. Color › Black is a fully black page."),
            Item(name: "Text and font", place: "Reader, AA", how: "Font, size, spacing, margins, line length, paper color, one or two pages, and Set like an old book."),
            Item(name: "Turning pages", place: "Reader", how: "Swipe or tap a side. Pull past the last page for the next chapter, past the first for the previous chapter's end. Arrows, space and Page Up and Down on a keyboard."),
            Item(name: "Footer", place: "Reader, bottom", how: "The page of the whole book and the time left in the chapter. Drag the scrubber to move; the arrows go to the previous or next chapter; Back returns after a jump."),
            Item(name: "Close book", place: "Reader, × at the top left", how: "Back to the notes notebook."),
            Item(name: "Marking text", place: "Select text in the book", how: "Highlight, Underline, Quote to notes or Remove mark. On Original PDF pages the same marks are in the bar under the page."),
            Item(name: "Notes beside the book", place: "Reader, the tab at the right edge", how: "Choose the book's notes, the notebook open now, a recent one or another. Floating controls provide undo, Page settings, expansion and Notes actions. Notes actions includes navigation, quotes, page creation, control placement and Page only. The book moves over to make room and is set again in the space left, at the same place. Drag the divider to set the width for this book and notebook. Page settings › View › Reset divider restores the starting proportions. Hide notes slides it away. A quote goes below everything on the page, handwriting included, or onto a new page after it when there is no room; an endless page grows to take it instead."),
            Item(name: "Back to the book from a quote", place: "Notes beside the book, the quote button in its bar", how: "Lists the quotes on this page; tap one to turn the book to its passage. In the book, a quoted passage has a soft purple mark: select it and choose Open note, or tap Open note beside it in Marks, to show the page the quote is on."),
            Item(name: "Compact reference", place: "Expanded notes, docked passage header", how: "Collapse reference leaves the title, Quote actions and Return to passage visible while releasing height for writing. Expand reference shows the text again. Quote actions includes Resize reference and Float passage."),
            Item(name: "Notes below the book", place: "Notes beside the book, Page settings › View › Notes below the book", how: "With the iPad upright, the book sits on top at full width and the notes below it. Drag the panel's top edge for its height. In landscape the notes stay beside the book."),
            Item(name: "Drag a passage into the notes", place: "The book, with notes beside or below it", how: "Select text in the book, then hold the selection with the Pencil and drag it onto the notes page. It becomes a quote where you let go, with the book's title and chapter, and the passage gets the purple quote mark so it leads back to the note. Undo in the message takes it away."),
            Item(name: "Notes follow the book", place: "Notes toolbar when space allows, or Page settings › View › Notes follow the book", how: "When the book reaches a passage you quoted, the notes turn to the page holding that quote. They stay put if you wrote in the notes in the last half minute. Undo in the message turns them back."),
            Item(name: "Endless notes page", place: "Notes beside the book, + › Endless page, or Page settings › Endless page", how: "A page that grows as you write near its foot, so notes on a long chapter stay on one page."),
            Item(name: "Hide tools while writing", place: "Settings › Appearance › Workspace or the floating toolbar menu", how: "Lift the Pencil and pause briefly to bring the tools back. Tap the handle to collapse or expand them manually."),
            Item(name: "Adjust the notes page", place: "Notes beside the book, Page settings in its bar", how: "Read, Study and Write change the divider position. Each book and notebook pair remembers its layout and zoom. Expand notes fills the screen. Restore split brings the book back. Zoom out, Fit and Zoom in (or pinch); Blank, Ruled, Grid, Dotted, Triangle or Polar paper; Line size with − and + in 0.7 mm steps or Narrow, Standard and Wide. Size, guides, templates and notebook defaults are in the same sheet. The zoom you choose is kept when you turn or add a page; Fit goes back to the page's full width."),
            Item(name: "Read the PDF again", place: "Reader › More", how: "Remakes a PDF book with its pictures and symbols, keeping highlights, notes, bookmarks and your place."),
            Item(name: "Original pages", place: "Reader top bar, Original (in More on a narrow screen)", how: "The PDF as printed, with the same highlights."),
            Item(name: "Page numbers that stay put", place: "Reader footer", how: "Beside the screen page, the printed book's page when the EPUB lists them, else a location every 1,500 characters. Neither changes with the type, size or margins. A book imported earlier gets its printed pages from Reader › More › Refresh from the original file."),
        ]),
        Topic(title: "Grimoire tools", symbol: "moon.stars", intro: "The moon, the wheel of the year, correspondences and sigils.", items: [
            Item(name: "Moon calendar", place: "Sidebar › Calendar", how: "Each day's phase, the eight sabbats for your hemisphere and the pages made that day in every notebook. Tap a day to open its pages, or to make one in the open notebook from a template."),
            Item(name: "Today's moon on a page", place: "Draw a crescent as a command", how: "Writes today's phase on the page."),
            Item(name: "Correspondences", place: "Sidebar › Grimoire › Correspondences", how: "Herbs, crystals, planets, colors or your own tables, with columns. Link entries to pages and share as CSV."),
            Item(name: "Figures", place: "Precision tools › Figures…", how: "Polygons and stars, vesica piscis, seed and flower of life, planetary squares with a sigil from a word, and a letter wheel."),
            Item(name: "Sigils", place: "Settings › Apple Pencil › Shortcut strokes and sigils…", how: "Draw a symbol of your own and choose what it does; draw it as a command to run it."),
            Item(name: "Moon widget", place: "Home or Lock Screen", how: "Today's moon, the next full or new moon and the next sabbat. Edit Widget for the southern hemisphere."),
        ]),
        Topic(title: "Work tools", symbol: "checklist", intro: "Actions, reviews and finding things.", items: [
            Item(name: "Actions", place: "Sidebar › Work › Actions", how: "Every checkbox from every notebook; tick it there or on the page. Draw a square to add one."),
            Item(name: "Weekly review", place: "Sidebar › Work › Weekly review", how: "The week's pages, open actions and moons; can become a page."),
            Item(name: "Search notebooks", place: "Top bar, magnifier (⌘F)", how: "Titles, typed text and recognized handwriting. Looks in the space you chose and the open notebook. Choose All Library to search everything. Under Handwriting, Search says how many pages it hasn't read yet. Tap Read them now to include them."),
            Item(name: "Go to notebook or page", place: "Notebook title › Go to notebook or page (⌘O)", how: "Type part of a name to jump there."),
            Item(name: "Command palette", place: "More (⌘P)", how: "Every action by name."),
            Item(name: "Today's page", place: "Notebook title › Today's page (⇧⌘T)", how: "Opens or makes the page for today."),
            Item(name: "Open in new window", place: "Notebook title › Open in new window", how: "A second window in Split View or Slide Over."),
        ]),
        Topic(title: "Staying organized", symbol: "checklist.checked", intro: "Everything here works with the Pencil alone. Settings › Organizing and calm holds the switches.", items: [
            Item(name: "Capture", place: "Tool island, the square-and-pencil icon; Sidebar › Work › Capture; or a Pencil shortcut", how: "Opens a fresh page in your Inbox notebook. Write the thought, then tap Done · back to … at the top to return to the page you were on."),
            Item(name: "Now", place: "Sidebar › Work › Now, or a Pencil shortcut", how: "Today's routines and the tasks due today, then Still open and Later. Tap a task's circle to tick it; its menu sets a reminder, Later, steps, or opens its page."),
            Item(name: "Reminders", place: "Now › a task's menu", how: "In an hour, this afternoon, this evening, tomorrow morning, or Pick a day. The notification opens the task's page."),
            Item(name: "Steps", place: "Now › a task's menu › Steps", how: "Break a task into small steps; Now shows only the next one."),
            Item(name: "Routines", place: "Settings › Organizing and calm › Routines", how: "Short lists for chosen weekdays and a time of day (morning, afternoon, evening). Ticks start fresh each day."),
            Item(name: "Focus timer", place: "Sidebar › Work › Focus timer, or a Pencil shortcut", how: "Drag round the ring or tap 10, 25 or 45 minutes, then Start. The ring empties as time passes; a notification says when it ends."),
            Item(name: "Where did you stop?", place: "Going back to the Library from a notebook", how: "Write a line about where you stopped; it is shown on the notebook's Continue card in the Library and when you open it again. Skip, or Don't ask again, in the same alert."),
            Item(name: "Calm mode", place: "Settings › Organizing and calm", how: "Hides the extra tools on the island and in the top bar, softens the red and gold, and turns off animations, sounds, the cover and tips."),
            Item(name: "Capture and Now widget", place: "Home Screen or Lock Screen, Grimoire › Capture and Now", how: "The small widget opens a blank Inbox page; the medium one adds Now."),
            Item(name: "Lock the layout", place: "Settings › Organizing and calm, or touch and hold the island's or pad's handle", how: "The tool island and companion pad stay where they are; the handle shows a lock."),
        ]),
        Topic(title: "Companion pad", symbol: "square.grid.3x2", intro: "A pad for your other hand: six buttons and a dial that change what the Pencil does.", items: [
            Item(name: "Show the pad", place: "Page menu › View › Companion pad, or Settings › Organizing and calm", how: "Drag its handle to move it; touch and hold the handle to lock it, choose its buttons or hide it."),
            Item(name: "Hold buttons", place: "Companion pad", how: "While you hold Erase, Lasso, Pick a color, Highlight, Second ink, Straight lines, Move the page, Thinner, Thicker or On a new layer, the Pencil does that; let go and it is back as it was (a lasso selection and the new layer's writing stay). Tap hold buttons on and off (in Settings) makes them stay on until tapped again."),
            Item(name: "Tap buttons", place: "Companion pad", how: "Undo, Redo, Swap inks, Last tool, Next and Previous page, Capture, Now, Focus timer, Show or hide tools."),
            Item(name: "Dial", place: "Companion pad, the ring at the bottom", how: "Turn it with a finger for size, opacity, zoom, undo history, pages or the Parallel pen's angle; tap its middle to change what it turns."),
            Item(name: "Choose the buttons", place: "Settings › Organizing and calm › Companion pad", how: "Writing, drawing and reading each keep their own six buttons and dial. Back to the standard buttons resets them."),
        ]),
        Topic(title: "Apple Pencil", symbol: "applepencil", intro: "The full list is in Settings › Apple Pencil › Gesture cheat sheet; Pencil practice tunes each gesture to your hand.", items: [
            Item(name: "Double-tap", place: "Pencil", how: "The action set for writing or drawing in Settings › Apple Pencil."),
            Item(name: "Squeeze", place: "Apple Pencil Pro", how: "The squeeze menu for writing, drawing or reading."),
            Item(name: "Squeeze, hold and roll", place: "Apple Pencil Pro", how: "A dial for brush size, or for stepping through undo."),
            Item(name: "Squeeze, hold and sweep", place: "Apple Pencil Pro", how: "Turns the page."),
            Item(name: "Hold the Pencil flat", place: "Over the page", how: "Shows the writing guides."),
            Item(name: "Hover over a quote or index row", place: "Over the page", how: "Previews the passage, or the page's fields and tags."),
            Item(name: "Draw a command", place: "Hold a finger on the page, or squeeze, and draw", how: "Square: checkbox. Arrow: link. Loop: select. Crescent: today's moon. Line: new section. Zigzag: undo. Your sigils: what you set."),
            Item(name: "Fingers", place: "On the page", how: "Pinch and drag to zoom and move; two-finger tap undoes, three-finger tap redoes; touch and hold to pick a color."),
            Item(name: "Page only", place: "Page menu › View › Page only", how: "Hides everything but the page. Hold two fingers on the page to turn pages, add a page or show the toolbar; with a keyboard, press Escape or ⌃⌘F."),
        ]),
        Topic(title: "Keyboard", symbol: "keyboard", intro: "Hold ⌘ in the app to see these.", items: [
            Item(name: "Undo / Redo", place: "⌘Z / ⇧⌘Z", how: ""),
            Item(name: "Previous / next page", place: "⌘[ / ⌘]", how: ""),
            Item(name: "Add page", place: "⇧⌘N", how: ""),
            Item(name: "Copy, Cut, Paste, Duplicate", place: "⌘C, ⌘X, ⌘V, ⌘D", how: ""),
            Item(name: "Search notebooks", place: "⌘F", how: ""),
            Item(name: "Go to notebook or page", place: "⌘O", how: ""),
            Item(name: "Command palette", place: "⌘P", how: ""),
            Item(name: "Today's page", place: "⇧⌘T", how: ""),
            Item(name: "Export", place: "⌘E", how: ""),
            Item(name: "Library", place: "⇧⌘L", how: ""),
            Item(name: "Next space", place: "⇧⌘S", how: ""),
            Item(name: "Settings", place: "⌘,", how: ""),
            Item(name: "Turn pages in a book", place: "Arrows, space, Page Up and Down", how: ""),
        ]),
        Topic(title: "Your notes and backups", symbol: "externaldrive", intro: "Everything stays on this iPad, saved as you write, with no sync. A backup is the only copy anywhere else.", items: [
            Item(name: "Automatic backups", place: "Settings › Storage › Automatic backups", how: "Choose a folder, such as one in iCloud Drive. Each day or week you open Grimoire, it puts a fresh copy there and removes its oldest one."),
            Item(name: "Back up everything", place: "Notebook menu › Backup and restore", how: "Save the folder to Files or iCloud Drive. After 14 days without one, Back up now appears on Home and at the foot of the Library."),
            Item(name: "Export everything", place: "Settings › Storage › Export everything", how: "Makes one ZIP that other apps can read: notebooks with a PDF of each, your EPUB and PDF files, highlights as Markdown and W3C annotations, saved assets, and correspondences for a spreadsheet. It has no brushes, fonts, desks or settings, so use a backup to move to another iPad."),
            Item(name: "Restore", place: "Library › + New › Import… › Portable backup", how: "Never overwrites a notebook you have; a clash becomes a separate copy."),
            Item(name: "Undo a deletion", place: "Library › Recently Deleted › Restore", how: ""),
            Item(name: "Recover a separate copy", place: "A notebook's card", how: "When a notebook will not open, recovers its last good save as a copy."),
            Item(name: "Before reinstalling", place: "Back up first", how: "Deleting the app deletes its notebooks."),
            Item(name: "A PDF book is missing pictures", place: "Reader › More › Read the PDF again…", how: ""),
            Item(name: "A two-column PDF reads out of order", place: "Reader › More › Read the PDF again…", how: "Books imported before columns were recognized are read again column by column."),
            Item(name: "Report a problem", place: "Settings › About", how: "In TestFlight, take a screenshot and choose Share Beta Feedback. Copy diagnostic summary adds details without titles or content."),
        ]),
    ]

    /// Items whose name, place or description holds every word typed.
    static func matches(_ query: String) -> [(topic: Topic, item: Item)] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var found: [(topic: Topic, item: Item)] = []
        for topic in topics {
            for item in topic.items {
                let text = (item.name + " " + item.place + " " + item.how).lowercased()
                var all = true
                for word in words where !text.contains(word) { all = false }
                if all { found.append((topic, item)) }
            }
        }
        return found
    }
}

/// One help item: the name as on screen, where it is, and how it works.
struct HelpItemRow: View {
    let item: HelpGuide.Item

    var body: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
            Text(item.name).manuscriptText(.headline)
            Label(item.place, systemImage: "location")
                .manuscriptText(.subheadline)
                .foregroundStyle(ReleaseAppearance.accent)
            if !item.how.isEmpty {
                Text(item.how).manuscriptNote(.subheadline)
            }
        }
        .padding(.vertical, ReleaseAppearance.Spacing.small)
        .accessibilityElement(children: .combine)
    }
}

struct HelpTopicView: View {
    let topic: HelpGuide.Topic

    var body: some View {
        List {
            Section {
                ForEach(topic.items) { item in HelpItemRow(item: item) }
            } header: {
                Text(topic.intro).textCase(nil).manuscriptNote(.subheadline)
            }
            .listRowBackground(ReleaseAppearance.panel)
        }
        .manuscriptList()
        .navigationTitle(topic.title)
    }
}
