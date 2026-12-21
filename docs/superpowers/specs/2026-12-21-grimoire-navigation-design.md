# Grimoire navigation: a shell with room for spaces (KAN-129)

Status: approved in conversation 21 Dec 2026 (the owner said "sounds right" to the design below) ·
Epic KAN-127, story KAN-129 · Builds on the design system (KAN-128).

## Why

The owner hunts through More and its submenus to find things. Today the app opens straight into
a notebook; the library is a sheet over the canvas; everything else sits behind More, which holds
five groups and about 30 items (Page, Tools, Grimoire, Work, Notebook), plus a command palette (⌘P)
and 18 hidden zero-size shortcut buttons that stay in the accessibility tree (KAN-92).

## Goals

- Every place outside a notebook is at most two taps from Home; every tool inside a notebook is
  at most two taps from the notebook; every destination is also reachable by name from the
  palette (⌘K) and search.
- No submenus: More and its five groups go away.
- Room for spaces: a space switcher from day one, using the space labels the library already has,
  so KAN-122 adds renaming, new spaces and per-space data without moving anything.
- Keyboard shortcuts as real key commands; no hidden buttons.

## Non-goals

- The real home page (KAN-130): this story ships a plain Home with Continue and Recent, which
  KAN-130 replaces.
- Full spaces (KAN-122): renaming, adding spaces, per-space themes and search scope, the first-
  launch move. Settings placement itself (KAN-9, in review) is reused, not redone.
- Restyling the canvas, pens and reader (KAN-131). Rebuilding the screen tour and redoing iPad
  checks (KAN-132), beyond keeping existing UI tests working.
- Any change to writing, reading, stored notebooks or storage keys.

## Anti-goals

- A tool that existed before and can no longer be found.
- A second way of storing spaces that KAN-122 then has to migrate.
- Navigation that pulls the pen hand away from the page while writing (the notebook keeps its
  toolbar; nothing extra floats over the page).

## Constraints

House rules (KAN-1): accessible names, Reduce Motion, Dynamic Type, US spelling. Never rename
storage keys or seeded data; new keys are allowed. No new packages. Design tokens from KAN-128 only
on new screens. iPad, iOS 17, portrait, landscape and Split View. Deep links (`grimoire://`) and
"Open in new window" keep working.

## Approaches considered (the owner handed the how to Claude)

1. **Shell inside the workspace (chosen).** `DomainWorkspace` already owns the model, the open
   notebook and about 65 sheets, and already shows the library as a full-window layer. The shell
   becomes that layer, generalized: a `shellPlace` state (Home, Library, Calendar, Search, and the
   space places) shows the shell over the workspace; nil shows the notebook. Every existing sheet,
   deep link and window keeps working. Cost: `DomainWorkspace` stays the hub; a later refactor
   could lift the shell out.
2. A new root view (`NavigationSplitView`) with the notebook as its detail. The cleanest
   structure, but the model, sheets and deep-link handling would all have to move out of
   `DomainWorkspace` first: weeks of risk before 1.0.
3. Keep the canvas as the base and only flatten More into top-level toolbar menus. Cheapest, but
   no Home, no place for spaces, and the library stays a sheet: it does not answer "hard to find".

## The design

### The shell (outside a notebook)

A sidebar on the left (as in the approved mockups), content on the right. In compact width
(narrow Split View) the sidebar collapses behind a button.

```
┌──────────────┬──────────────────────────────────────┐
│ Grimoire     │                                      │
│ [☽ Grimoire ▾]  ← space switcher                    │
│ ⌂ Home       │   the chosen place                   │
│ ▥ Library    │                                      │
│ ☾ Calendar   │                                      │
│ ⌕ Search  ⌘K │                                      │
│ ── Grimoire ─│                                      │
│ ▦ Correspondences                                   │
│              │                                      │
│ ⚙ Settings   │                                      │
└──────────────┴──────────────────────────────────────┘
```

- **Places, always shown:** Home, Library, Calendar (the moon calendar), Search. Settings at the
  bottom opens the existing settings sheet (KAN-9 layout, Help inside it).
- **Space switcher** at the top: All, Grimoire, Work, Reading, from `LibrarySpace`. The choice is
  remembered under a new key, `grimoire.shell.space`; the app reopens in it.
- **Space places** under a small heading below the four places:
  - Grimoire: Correspondences.
  - Work: Actions, Weekly review, Now, Capture, Focus timer.
  - Reading: none yet.
  - All: the Grimoire and Work groups together.
- **What the space changes today:** Home's Recent and the Library show only notebooks labeled
  with that space (All shows everything; unlabeled notebooks show under All only). Search and
  themes ignore the space until KAN-122.
- **Home (temporary, replaced by KAN-130):** Continue (the last notebook, and the book it was paired
  with, using the existing `LibrarySpace.continuing`), Recent notebooks and books, New notebook.
- **Library:** the existing library (`ReleaseGallery`) shown in the shell's content area instead
  of as a sheet, with its own Themes button.
- **Launch:** the app opens on Home. A deep link, a widget or "Open in new window" opens straight
  into its notebook or screen as today.

### Inside a notebook

The notebook fills the window. Its toolbar keeps the pens, colors, Pages menu, undo and redo,
and changes only at the edges:

- **Back** (leading): returns to the shell place the notebook was opened from, Home by default.
  It replaces "Switch notebook".
- **The notebook's title is a menu** (one level): Notebook outline, Contents, Go to notebook or page, Today's
  page, Search this notebook, Export, Replay page, Open in new window, the three panels (Notebook,
  View, Knowledge), Back to previous passage when there is one.
- **The page menu (⋯) is one level with sections**, replacing More:
  - *Page:* Page card, Page setup, Calligraphy guides, Add sticky note, Paste, Links and
    backlinks, Reference window.
  - *Tools:* Tool controls, Layers, Transform, Smudge, Recognize handwriting, Writing brush
    settings, Use round eraser.
  - *View:* Page only, Command palette.
- Grimoire and Work items leave the notebook: they live in the shell (and the palette).

### Palette, search and keys

- The command palette opens with ⌘K and, as before, ⌘P. It lists every destination in the map
  below by its visible name, inside or outside a notebook.
- Keyboard shortcuts become real key commands (`.commands` with `CommandMenu`s, fed by a focused
  value from the workspace), shown in the iPad keyboard shortcut overlay and menu bar. The hidden
  shortcut container in `DomainWorkspace+Layout.swift` is removed (fixes KAN-92's shortcut part).
- Existing shortcut keys keep their keys.

### The navigation map (data, tested)

`Core/Domain/NavigationMap.swift` lists every destination once: its name (the visible label),
where it lives (shell place, space place, notebook title menu, page menu section, toolbar), the
taps from its root (Home, or the open notebook), and its palette command id. The harness checks:

- every destination is at most two taps from its root;
- every destination has a palette command id, and ids are unique;
- no destination sits inside a submenu.

A lint check (`polish-lint.sh navigation`) checks that each palette id in the map is defined as a
`PaletteCommand` in the code, so the map cannot drift from the app.

### Inventory (starting list)

Places and their new home. "Contextual" screens open from an object on the page (a text box, an
attachment, a mask, a layer) and keep doing so; they are not navigation destinations.

| Today | New home | Taps |
|---|---|---|
| Library sheet | Shell: Library | 1 |
| Moon calendar (More › Grimoire) | Shell: Calendar | 1 |
| Search notebooks (More › Notebook, toolbar) | Shell: Search; notebook title menu: Search this notebook | 1 |
| Correspondences (More › Grimoire) | Shell, Grimoire space | 1 |
| Actions, Weekly review, Now, Capture, Focus timer (More › Work) | Shell, Work space | 1 |
| Companion pad (More › Work) | Page menu › View | 2 |
| Themes | Library › Themes | 2 |
| Settings (and Help, tour, What's new, Pencil checks inside it) | Shell: Settings | 1–2 |
| New notebook, Import, Backup | Library header | 2 |
| Page card, Page setup, guides, sticky note, Paste, Links, Reference window (More › Page) | Page menu › Page | 2 |
| Tool controls, Layers, Transform, Smudge, Recognize, brush settings, round eraser (More › Tools) | Page menu › Tools | 2 |
| Outline, Contents, Go to, Today's page, Export, Replay, New window, panels (More › Notebook) | Notebook title menu | 2 |
| Page only, Command palette (More) | Page menu › View | 2 |
| Switch notebook (More › Notebook) | Back, then Library | 1–2 |

**Usage frequency:** the ticket asks for the owner's usage of each screen. It does not change the
structure above, only the order inside each menu; the owner marks daily / weekly / rare when
reviewing the inventory, and menus are ordered by it. Until then, order is as listed.

## Done when (KAN-129)

- The navigation map holds every destination, and the harness and the lint check pass.
- More and its submenus are gone; no hidden shortcut buttons remain in the accessibility tree.
- Every existing UI test is updated in the same commit as the change it follows (house rule);
  the support helpers (`moreItem`, launch) learn the new paths.
- The owner finds 10 named features without help, timed, before and after (owner check on iPad).

## Left to the builder

- Exact SwiftUI shape of the shell layer and of the focused-value command plumbing.
- Sidebar widths and the compact-width behavior, within the mockup's look.
- Which existing palette ids are reused and which are added.

## Calls made without the owner (check these)

1. The shell lives inside the workspace as a full-window layer, not as a new root.
2. "Two taps" counts from Home for shell places and from the open notebook for notebook tools;
   the palette covers both.
3. The app opens on Home instead of the last notebook (Continue is one tap).
4. The switcher uses the library's existing three labels now, plus All; unlabeled notebooks
   appear only under All.
5. Calendar is a place in every space, not only Grimoire.
6. Themes moves under Library; Companion pad under the page menu's View section.
7. ⌘P keeps opening the palette beside the new ⌘K.
