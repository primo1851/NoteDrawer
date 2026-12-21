# Grimoire personal notebook implementation plan

## Product direction

Keep books, loose thoughts, work notes and artwork together. A page accepts handwriting,
painting and linked excerpts without a mode conversion. The shell stays quiet. Each
collection can suggest its own defaults and each notebook can override them. Preserve
the existing tools and the ability to open directly in a notebook.

Use the eight concept screens as interaction references. The kingfisher example is
sample content only. For an 11-inch Air, design for 1180 × 820 and 820 × 1180 points,
then check narrow windows, accessibility text and keyboard use. Aim for 44 pt targets,
scalable labels and one optional inspector at a time. Let controls collapse before
shrinking the page. Use real document thumbnails and preserve user artwork.

## Implementation order and acceptance

### 1. Personal Library (first increment)

- [x] Add tested cover preference parsing and a reversible, per-ID update in
  Core/Domain/NotebookAppearance.swift. Keep the gallery's existing JSON dictionary,
  first-page option, legacy styles, custom images and deterministic defaults. Invalid
  stored data must survive an attempted save. No notebook file changes.
- [x] Add a cover preview sheet to ReleaseGallery's Notebook actions. Choose material,
  color and binding independently. Preview locally, Cancel discards, Save changes only
  that notebook. Render the choice in the grid, list, Continue, Home and opening view.
- [x] Offer three shelf densities via View and sort. Use available content width after
  navigation and folders. Keep the list accessible at large text sizes. Reuse the space
  and folder controls. Avoid adding a third navigation strip.
- [x] Add UI coverage for preview, Cancel and reopening a saved design. Verify Swift
  syntax, domain harness, polish lint and whitespace. Leave native verification pending.

### 2. File compatibility and notebook creation

- Inventory the current importers, ProofExport, share flows, package backups and
  third-party formats. Record import, export, editability and known losses separately.
  Start with a fixture containing ink, a raster layer, transparency, text and a linked
  quote. Test native round trips and compare PDF/PNG/SVG outputs in independent readers.
- Prototype a single export preview with layer count, dimensions, warnings and Files
  destinations. Add Markdown with assets and source links. Gate layered PSD on measured
  fidelity in another editor. Keep unsupported options out of the picker. Maintain
  source files unchanged. Include EPUB reading and brush import in the compatibility audit.
- Reuse the cover designer in notebook creation. Preview inside paper, page dimensions,
  orientation, default pen and collection. Decide how to carry appearance with backups
  and duplicates before adding portable metadata. Test old-package restore and update.

### 3. Desks and removable sheets

- Build on the shell and open notebook tabs. Persist named desk arrangements separately
  from content using document IDs, normalized frames, stacking order and focus. Start
  with a reference book, an editable notebook and a loose sheet. Support Focus and
  Side by side, restore passage, zoom and selected tool after rotation and relaunch.
  Compare bounded and pannable prototypes before deciding on an infinite desk.
- Give loose sheets a durable owner and stable page IDs. Test link resolution, collision
  handling, crash recovery and undo across notebooks. Commit destination and verify
  revisions before removing the source. A failed transfer must leave a recoverable copy.
  Distinguish Move, Duplicate and Pin reference. Provide menu alternatives to dragging.

### 4. Drawing and reading on the same page

- Reuse the existing canvas, brush engine and layer model. Prototype a movable palette,
  contextual size control and dismissible Layers panel. Measure unobstructed drawing
  area with panels closed (target 85%). Preserve gestures, hover and Pencil sampling.
- Extend BookReader with an optional landscape spread and a readable single-page fallback.
  Preserve anchors through reflow. Drag or insert a selection with citation and backlink,
  then navigate both ways. Test PDF coordinates separately from EPUB text anchors.

### 5. Collections and connections

- Reconcile KAN-122 and KAN-111 with existing spaces, folders, unified search and themes.
  Separate desk arrangements from collection membership. Test scoped suggestions,
  explicit all-library search and link preservation after moving content.
- Extend ThemeGraphCard and ConnectionsPanel with a local view centered on a page,
  quote or drawing. Show four neighbors initially, all results in a list, and navigation
  to the original passage. Test large graphs, deleted sources and VoiceOver order.

### 6. Acceptance last

Run local checks per increment. Only run simulator tests or monitor CI on explicit request.
Use one TestFlight build for the final iPad checklist in TEST_PLAN.md, including Pencil
feel, portrait and landscape, Split View, accessibility, performance, backups and migration.
Record evidence per build before closing Jira work. Reconcile the backlog with what is
actually in main before scheduling the next increment.

## First increment verification

Local Linux domain harness exited successfully with 263 PASS lines, including all
36 cover combinations, preservation of unrelated cover settings and rejection of
damaged data. Swift parsing, polish lint and whitespace checks passed. The native
iPad build, UI tests, simulator and physical device checks remain pending.

## Feature branch implementation and decisions

- Notebook creation previews the cover and inside paper, with format, orientation,
  pen, collection and folder options. See the [compatibility audit](../../personal-notebook-compatibility.md)
  for transfer limits, fixture evidence and remaining independent reader checks.
- Each desk starts bounded and can switch to infinite. Pinning creates a reference
  to the original page. Removing it leaves the source in place. A new loose sheet
  belongs to a one-page notebook in the Library. Side by side shows previews.
  Focus opens the original for editing. Desk undo covers the last layout change
  in the current session. It never deletes a newly created sheet.
- The palette offers contextual adjustments and Layers. The modeled area check
  covers both Air orientations. Measure the live canvas with Pencil on device.
  Check spread fallback, citation round trips and passage restoration after reflow.
- Collection search and suggestions follow the selected space, and always cover
  the notebook on screen. All Library expands the search. A suggestion dismissed
  in All Library stays dismissed in every space. The local map shows up to four neighbors with a complete
  list below, including available passage and drawing destinations.
- A loose sheet can be duplicated or moved to the end of another notebook. The move saves
  the destination, reads it back, updates links and desks, and only then sends the sheet to
  Recently Deleted. If the links can't all be updated or the sheet changed meanwhile, the
  sheet stays and a message says why. Undo is offered in the message after a move.
- Collections and spaces are the same thing. They can be renamed, added and removed, and each
  suggests a cover, paper and pen for new notebooks ([ADR 012](../../../Grimoire.swiftpm/Documentation/Engineering/ADR/012.md)).
- Jira: epic KAN-133 with KAN-134 to KAN-137, plus KAN-122 for spaces. Symbol tools, page
  stamps, sky events, the compiled Book of Shadows and KAN-123 to KAN-126 come after 1.0; the
  [roadmap](../../../Grimoire.swiftpm/Documentation/Engineering/Development-Roadmap.md) says in which release.
- Still pending Apple SDK compilation, native UI execution, physical iPad checks,
  external PDF and PNG comparison, and device backup and relaunch acceptance.
  Layered PSD follows the first release formats. Keep main unchanged.
