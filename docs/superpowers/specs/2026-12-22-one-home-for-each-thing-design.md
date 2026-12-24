# One home for each thing: simpler menus inside a notebook

Status: approved by the owner, 22 Dec 2026 · To be built after 1.1 passes its iPad test ·
Builds on the navigation redesign (KAN-129) ·
Build plan: `docs/superpowers/plans/2026-12-22-one-home-for-each-thing.md`

## Why

The owner asked how to make the app better, and simpler was one of the answers. Inside an open
notebook there are 72 menu rows in six places: the notebook title, Pages, ⋯, and three panels
(Notebook, View, Knowledge). Three things make them hard to use:

- **16 things are listed more than once.** Export is in two places, guides are in two places under
  two names, and page setup is in two menus and a top bar button.
- **The panels are three taps deep.** Title, panel, row. Backups are four. KAN-129 promised two,
  but counted only the tap that opens the panel.
- **Some things can't be found by name.** Version history, the page layouts, Reusable assets and
  nine others are missing from the command palette.

## Goals

- Each thing has one menu row, in the place its name suggests.
- Two taps from the page to every row.
- Everything in these menus can also be found by name in the command palette.
- Drawing and Apple Pencil settings open with the choices people change most.

## Non-goals

- New features, or removing any feature.
- The sidebar, Home, Library and the reader. The notes bar beside a book changes in two ways only:
  its Pages menu gains Contents and Fit page (not the three layouts, which need a full window), and its
  ⋯ lists tools that aren't showing.
- What is inside each screen: Page settings, Notebook tools, Export and the rest open as they do today.
- Merging Notebook outline and Contents. They overlap, but that is a separate decision.

## Anti-goals

- Something that existed before and can no longer be found.
- Menus that rearrange themselves according to habit.
- A hidden gesture as the only way to reach something that has a visible row today.

## Constraints

- One level: no submenus and no panels standing in for them.
- Keyboard shortcuts, Pencil squeeze choices, deep links and stored settings keep working, and no
  stored setting is renamed.
- Calm mode, narrow windows, the Favorites palette, tools in the top bar and VoiceOver all reach
  everything.
- House rules (KAN-1): accessible names, 44-point targets, Dynamic Type, US spelling, KAN-128 tokens.

## Approaches considered

1. **One home for each thing (the owner's choice).** Fewest rows for good. The cost: some things move.
2. A Simple / Everything switch. Nothing moves, but the repeats stay and hidden features are forgotten.
3. Menus that adapt to use. The shortest menus, but rows keep moving, so the hand never learns them.

## The design

### Where to look

| You want to… | Look in |
|---|---|
| turn pages, or change how pages look and lie | **Pages** |
| add something to this page, or look into it | **⋯** |
| do something with the whole notebook | **the notebook's title** |
| make marks | **the tools** |
| choose something once | **Settings** |

The top bar's buttons stay as they are: Undo, Redo, Page settings, Add page, Search, Export and Read.
They are one-tap copies of a row, for what is used most.

### The three menus

Rows marked * show only when they apply.

```
 2 / 5  Pages (16)            ⋯  This page (14)            Notebook title (11)
 ─────────────────────        ─────────────────────        ─────────────────────
 GO                           ADD                          ✓ Moon journal
 Previous page                Add sticky note                Meeting notes
 Next page                    Clip a photo                 New notebook
 Page thumbnails              Paste                        Import
 Notebook outline             Reusable assets              Close current tab *
 Contents
 Back to previous passage *   THIS PAGE                    FIND
                              Page card                    Go to notebook or page
 LAYOUT                       Links and backlinks          Today's page
 ✓ Single page                Reference window             Search notebooks
 Two-page spread              Recognize handwriting
 Continuous scrolling         Replay page                  THIS NOTEBOOK
 Writing zoom                 Age the page                 Export notebook
 Fit page                     Shade older ink              Version history
                                                           Back up all notebooks
 PAPER                        VIEW                         Open in new window *
 Page settings                Companion pad
 Show guides                  Page only                    Settings
 Edit guides                  Command palette
 Pin guides to toolbar
 Pin to desk                  TOOLS * (see below)
```

That is 41 rows instead of 72. The Pages menu gets longer, from 11 rows to 16, because the layouts
and Contents move in. The Notebook, View and Knowledge panels go away.

### The tools

```
Writing   ⠿  pen  highlighter  eraser  lasso  size  capture  layers  ink  ·  ·
Drawing   ⠿  brush  highlighter  eraser  smudge  lasso  size  capture  layers  ink  ·
```

- **Smudge** joins the tools while drawing. If space is short, a recent ink gives way.
- **Layers** and **Lasso** already sit on the tools, so their menu rows go. Transform is the Lasso
  panel's Layer tab, as today.
- **The size button's popover** gains one row at its foot, when it applies: *Brush settings* for a
  writing brush, *All tool controls* (opacity and the side rail) for anything else but a plain pen,
  whose popover already has both. All tool controls is today's Tool controls sheet.
- **Use round eraser** moves to the eraser's touch-and-hold menu, beside the scribe's knife. It is
  also in the palette.

**When a tool isn't showing**, ⋯ lists it under Tools. That covers Calm mode, a narrow window, the
Favorites palette and tools hidden with the Companion pad. Beside a book, the notes' own ⋯ does the
same. The touch-and-hold menu on the tools' handle stops listing them and keeps only what is about the
bar itself: collapse, move, lock, hide while writing and favorites.

Smudge counts as missing only while drawing. While writing, it is in the palette and on the Pencil's
squeeze menu.

*This differs from what the owner was told.* The short version said layers and transform would show
only while drawing. They stay while writing too, because Layers is also how you reach the pictures and
text boxes on a written page.

### Settings: the main choices first

**Drawing** shows 8 of its 17 controls; *Advanced* opens the other 9 under today's headings.

| Main | Advanced |
|---|---|
| Steadiness | Predictive preview |
| Ignore my palm while writing | Responsive stroke tracking |
| Two- and three-finger tap to undo and redo | Touch and hold to pick a color |
| One finger moves and turns pages | Iron gall ink darkens |
| Living ink | Ink settles as it dries |
| Hold to straighten lines | Dip pen runs dry |
| Eraser goes back to the pen | Writing sounds |
| Erase whole strokes | Wide-gamut high-precision preview |
| | Live masks and clipping |

**Apple Pencil** shows these first: Pressure, Find my pressure, Squeeze, Double-tap (while writing,
while drawing), Circle and hold to select, Pencil practice, Gesture cheat sheet. *Advanced* has the
rest: Pencil cursor, Squeeze shortcuts and their six slots, Roll and Sweep while squeezing, Hold the
Pencil flat, Preview on hover, Air gestures, Shortcut strokes and sigils.

Every setting keeps its value.

### Every item, and where it goes

A tap that opens a menu counts as one, and so does a touch and hold. "Same" means the row does not move.
Page settings is counted from its button in the top bar.

| Today | New home | Taps |
|---|---|---|
| **Notebook title (14)** | | |
| New notebook | Same | 2 → 2 |
| Close current tab | Same | 2 → 2 |
| Notebook outline | Pages | 2 → 2 |
| Contents | Pages | 2 → 2 |
| Go to notebook or page | Same | 2 → 2 |
| Today's page | Same | 2 → 2 |
| Search notebooks | Same | 2 → 2 |
| Export notebook | Same | 2 → 2 |
| Replay page | ⋯ | 2 → 2 |
| Open in new window | Same | 2 → 2 |
| Notebook panel | Gone: its rows are below | |
| View panel | Gone: its rows are below | |
| Knowledge panel | Gone: its rows are below | |
| Back to previous passage | Pages | 2 → 2 |
| **Pages (11)** | | |
| Previous page | Same | 2 → 2 |
| Next page | Same | 2 → 2 |
| Page thumbnails | Same | 2 → 2 |
| Notebook outline | Same | 2 → 2 |
| Pin to desk | Same | 2 → 2 |
| Page setup | Same, named Page settings like the screen it opens | 2 → 2 |
| Show guides / Hide guides | Same | 2 → 2 |
| Pin guides to toolbar | Same | 2 → 2 |
| Edit guides | Same | 2 → 2 |
| Writing zoom | Same | 2 → 2 |
| Back to previous passage | Same | 2 → 2 |
| **⋯ page menu (18)** | | |
| Page card | Same | 2 → 2 |
| Page setup | Pages › Page settings | 2 → 2 |
| Calligraphy guides | Pages › Edit guides | 2 → 2 |
| Add sticky note | Same | 2 → 2 |
| Clip a photo | Same | 2 → 2 |
| Paste | Same | 2 → 2 |
| Links and backlinks | Same | 2 → 2 |
| Reference window | Same | 2 → 2 |
| Tool controls | Tools: size button › All tool controls | 2 → 2 |
| Layers | Tools: Layers | 2 → 1 |
| Transform | Tools: Lasso, then Layer | 2 → 2 |
| Smudge | Tools, while drawing | 2 → 1 |
| Writing brush settings | Tools: size button › Brush settings | 2 → 2 |
| Use round eraser | Tools: touch and hold the eraser | 2 → 2 |
| Recognize handwriting | Same | 2 → 2 |
| Companion pad | Same | 2 → 2 |
| Page only | Same | 2 → 2 |
| Command palette | Same | 2 → 2 |
| **Notebook panel (15)** | | |
| Pages and page settings | Pages › Page thumbnails, which is what it opens | 3 → 2 |
| New notebook | Notebook title | 3 → 2 |
| Import from Files | Notebook title › Import | 3 → 2 |
| Save now | Settings › Storage, where it already is | 3 → 4 |
| Version history | Notebook title | 3 → 2 |
| Paper, tracing and geometry | Page settings › Cover, tracing and geometry | 3 → 2 |
| Export | Notebook title | 3 → 2 |
| Replay page | ⋯ | 3 → 2 |
| Age the page | ⋯ | 3 → 2 |
| Shade older ink | ⋯ | 3 → 2 |
| Export portable backup | Notebook title › Back up all notebooks | 4 → 2 |
| Import portable backup | Notebook title › Import, the same screen | 4 → 2 |
| Automatic backups | Settings › Storage, which is what it opens | 4 → 3 |
| Export everything | Settings › Storage, which is what it opens | 4 → 3 |
| Settings | Notebook title | 3 → 2 |
| **View panel (10)** | | |
| Single page | Pages | 3 → 2 |
| Continuous scrolling | Pages | 3 → 2 |
| Two-page spread | Pages | 3 → 2 |
| Writing zoom | Pages | 3 → 2 |
| Page overview | Page thumbnails, the grid button already there | 3 → 3 |
| Show page thumbnails / Hide page thumbnails | Settings › Notebook › Page thumbnail rail, where it already is | 3 → 4 |
| Fit canvas | Pages › Fit page | 3 → 2 |
| Page only | ⋯ | 3 → 2 |
| Lasso selection | Tools: Lasso | 3 → 1 |
| Settings | Notebook title | 3 → 2 |
| **Knowledge panel (4)** | | |
| Search all notebooks | Notebook title › Search notebooks | 3 → 2 |
| Recognize handwriting | ⋯ | 3 → 2 |
| Connections and tags | ⋯ › Links and backlinks, the same screen | 3 → 2 |
| Reusable assets | ⋯ | 3 → 2 |

**Further away than today: two things.** Save now, because the app saves by itself, and the page
thumbnail rail, because it is chosen once (the rail also has its own hide button). Page overview stays
at three taps. All three can be reached from the palette.

The size button hides when the tool in use has no size to set, such as the plain eraser while writing.
Tool controls is then in the palette only.

### Finding things that moved

- The palette gains the rows it is missing: Single page, Two-page spread, Continuous scrolling, Fit
  page, Page overview, Show guides, Pin guides, Pin to desk, Version history, Reusable assets, Cover,
  tracing and geometry, Close current tab, Page thumbnail rail and Save now. The three panel commands go.
- Old names keep working as search words there: "page setup", "notebook panel", "view panel",
  "knowledge panel", "fit canvas", "connections", "tags", "tracing" and "portable backup".
- What's new gets one page, "Where things moved".
- Help, the tour, the hover tips and the footers in Settings use the new paths in the same change.

## Order

1. The owner finishes the iPad test route for 1.1, and any fixes land.
2. This change goes out alone, in its own TestFlight build, so a problem points to one cause.
3. 1.2 Illumination follows.

## Done when

- The harness checks the map: each thing has one row inside a notebook, every row is at most two taps,
  every row has a palette command, and there are no panels. The Pages menu is drawn from the map like the
  other two; today only two of its rows are in it.
- The harness checks which tools ⋯ lists for Calm mode, narrow windows, the Favorites palette and hidden
  tools, so no tool is ever missing from both.
- Every UI test that uses a moved row is updated in the same commit.
- No help, tour, tip or test text names a panel or an old path; a lint check looks for them.
- On the iPad, the owner finds ten named things without help. Suggested: version history, two-page
  spread, sticky note, back up, age the page, layers in Calm mode, smudge, Settings, saved assets,
  tracing image.

## Left to the builder

- How the map names its new places, and the exact order of rows within a heading.
- Whether Previous page and Next page share one row, if iPadOS draws it well.
- How ⋯ learns which tools are showing. The rule itself belongs in `Core/Domain`, where Linux can test it.

Where the work is: `Core/Domain/NavigationMap.swift`, `Core/Domain/WorkspaceActions.swift` (the panel
sections), `Core/Domain/DrawingPaletteLayout.swift`, `DomainWorkspace+Toolbar.swift`,
`DomainWorkspace+ToolIsland.swift`, `DomainWorkspace+Colors.swift` (the palette),
`DomainWorkspace+Layout.swift` (showing the panels), `DomainWorkspace+Reading.swift` (the notes' ⋯),
`DomainWorkspace+PagesLayers.swift` (the Page settings link), `DomainWorkspace+Settings.swift`,
`WritingQuickControls.swift`, `HelpGuide.swift`, `GestureGuide.swift`, `FeatureTour.swift`,
`HoverHelp.swift`, `Verification/NavigationMapTests.swift`, and the menu helpers in
`UITests/WorkspaceTestSupport.swift`.

## Calls made without the owner (check these)

1. Layers and Lasso stay on the tools while writing (see The tools).
2. Replay page, Age the page and Shade older ink go to ⋯, because they act on one page.
3. The Pages menu grows to 16 rows rather than hiding the layouts one level down.
4. The top bar's buttons stay, although each also has a row.
5. Settings is in the notebook's title menu, so opening it no longer means leaving the notebook.
6. The sheet now called Paper, tracing and geometry, Notebook tools, and Reference, tracing and notebook
   tools gets one name, Cover, tracing and geometry, and lives in Page settings.
7. The tools' touch-and-hold handle menu no longer lists tools that don't fit; ⋯ does.
8. The split between main and Advanced settings.
