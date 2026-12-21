# Canvas, pens and reader in the new look (KAN-131)

Status: approved in conversation 21 Dec 2026 (the owner said "Sounds right, follow the book's
theme") · Epic KAN-127 · Builds on the design system (KAN-128).

## Why

The shell and Home (KAN-129, KAN-130) wear the illuminated-manuscript look; the writing screen,
the pen and color controls, the page and layer panels and the book reader still use system
fonts, system grays and hand-set sizes. Before 1.0 the whole app should feel like one grimoire,
without the owner's writing or reading feeling any different.

## Goals

- The chrome of the writing screen, pens, brushes, colors, pages and layers, the page menu and the
  book reader uses KAN-128 tokens only: colors (`ReleaseAppearance.*`), type (`.manuscriptText`),
  spacing, radii and motion.
- The reader's bar, controls and sheets keep following the book's theme for color (owner's choice),
  and take the tokens for type, spacing and radii.
- Each finished screen joins the `tokens` lint, so it cannot slide back.
- Every reader theme is tested for readable contrast.

## Non-goals

- The Library gallery (`ReleaseGallery.swift`), Settings, the organiser screens (Now, Calendar,
  Actions), the companion pad and the workspace's outer layout (`DomainWorkspace+Layout.swift`):
  later work, not this story.
- New icons drawn for the app; SF Symbols stay, with the KAN-128 weight and size.

## Anti-goals (would fail this story even if it builds)

- Any change in how ink looks or feels: stroke rendering, pen behavior, pressure, smoothing,
  gestures, layout logic.
- Any change to the page: paper color (`ReleaseAppearance.paper`), paper patterns and textures,
  page templates, ink and swatch colors, brush previews, layer thumbnails.
- Renaming any storage key, saved value or seeded data (reader theme raw values included).
- A reader control that is unreadable on one of the ten themes.

## Constraints

KAN-1 house rules (VoiceOver names, Reduce Motion and Calm, Dynamic Type, US spelling). No new
packages. Builds and CI are not checked unless the owner asks; native compilation is the owner's.
Accept when (from the story): the pixel-checked stroke tests (KAN-99), the domain harness and the
book acceptance tests pass unchanged, and the owner's writing recording (as in KAN-95) shows no
difference in ink.

## Approaches considered

1. **Shared pieces first, then the screens in four groups, each joining the lint (chosen).** Most
   screens draw through a few shared views (tool label, panel title, buttons); restyling those
   first carries much of the change, and the lint pins each group once done.
2. Convert every file in one pass. One review, but about 500 edits that can only be syntax-checked
   here; a mistake is hard to find in one huge diff.
3. Only the shared pieces, no lint. Cheap, but leaves hundreds of system colors and fonts and no
   guard.

Reader colors: follow the book's theme (chosen by the owner) rather than the app palette, so a
Midnight page does not get a parchment bar.

## The design

### Content colors stay as they are

Colors that show the owner's content are not chrome and keep their values: ink and swatch colors,
paper and its patterns, brush and pen previews, layer thumbnails and their transparency grid, the
color loupe, and the reader page and its theme colors. In linted files such a line carries the
marker comment `// content color`, which the `tokens` lint accepts for the color rule only.

### Shared pieces (DesignSystem)

The restyled shared views move into a new file, `DesignSystem/GrimoireControls.swift`, which joins
the lint; `ReleaseAppearance.swift`, where the tokens themselves are defined, stays outside it.

- Symbols: `Image(systemName:)` sizes go through one helper, `.grimoireSymbol(size:weight:)`,
  defined in `ReleaseAppearance.swift`; each symbol keeps its present size (11, 13, 15 … 19 pt),
  so no frame changes. The lint keeps banning `.system(size:` in linted files.
- Type: `caption2` maps to `caption` (Garamond 14, the smallest size KAN-128 allows, and a tested
  rule); `title3` maps to `title2`. The small labels under tool icons keep their frames,
  `lineLimit` and `minimumScaleFactor`, so they shrink to fit as they do today.
- `ReleaseToolLabel`: label text in `.manuscriptText(.subheadline)`, unselected color
  `ReleaseAppearance.ink` (not `Color.primary`).
- `ReleasePanelTitle`: `.manuscriptText(.title2)`-style heading in ink, symbol in `gilt`.
- A secondary (outlined) button style beside `grimoirePrimaryButton()`: `controlBorder` outline,
  `accent` label, 44 pt minimum.
- A swatch ring used by every color picker: `border` hairline, `accent` ring and a check mark when
  selected (selection never by color alone). The swatch fill is content.
- Panel surfaces and rows: `panel` fill, `border` hairline, `Radius.card`; rows `Spacing.control`
  apart; section headings in `.rubric` / `accent`. New shared controls have 44 pt targets; existing
  rows keep their heights (dense layer, page and preset lists stay as dense as today).

### The four groups

1. **Toolbar and tool island:** `DomainWorkspace+Toolbar`, `+ToolIsland`, `WritingQuickControls`,
   `+Controls`, `+Pencil`, `+HoverPreview`.
2. **Pens, brushes and colors:** `WritingPresetViews`, `+Colors`, `+Writing`, `+Brushes`, `+Curves`,
   `BrushStudio/BrushLibrary`, `BrushStudio/Workspace`, `BrushStudio/StudioControls`,
   `BrushStudio/BrushSwatch`.
3. **Pages, layers and the page menu:** `+PagesLayers`, `+NotesPage`, `+Canvas`, `+Sigils`,
   `+TemplateEditing`, `+Sorting`, `+Support`, `+PageCard`.
4. **Reader:** `Books/BookReader`, `BookReaderMarks`, `BookReaderSheets`, `BookTypographySheet`,
   `BookReaderSearch`, `+Reading`, `+BooksIndex`.

In each file: system text styles become `.manuscriptText`, `.secondary`/`.primary` become `inkMuted`
/ `ink`, literal colors become tokens (or carry the content marker), literal padding and corner
numbers become `Spacing` / `Radius` tokens (nearest value), animations go through `.calm`. Frame
sizes and hit targets are left as they are (layout logic). Then the file joins `token_files`.

### Reader

- The reader's bar, controls and sheets (marks, search, contents, notes, typography) take their
  colors from the book's theme through one small struct of SwiftUI colors (background, text,
  secondary), so the reader files hold no `Color(` calls. Sheets that use system grays or
  materials today switch to the theme's background and text: a visible change the owner chose.
- No new theme colors: a selected reader control shows by a `text`-colored ring or underline and
  semibold weight; unselected ones use `secondary`. Highlight and mark tints are content.
- The theme hex values move unchanged into the domain (`ReaderThemePalette`), so they can be
  tested; `BookLayout` reads them from there.
- Contrast test for every theme: text ≥ 4.5:1 and secondary ≥ 4.5:1 against the background
  (secondary labels are small). Measured today all ten pass (lowest: Vellum secondary 4.50, Sepia
  4.64), so no theme changes color. A theme that ever fails would be nudged toward the KAN-128 ink
  tones and reported.
- Reader type for controls uses the manuscript styles; the book's own text keeps the reader's
  typography settings.

## Done when

- The four groups and the shared pieces are in the `tokens` lint and it passes.
- The reader-theme contrast test passes; theme raw values unchanged.
- Parse check, domain harness and `git diff --check` pass. KAN-99 stroke tests, book acceptance
  tests and the KAN-95-style recording are the owner's runs.

## Calls made without the owner

1. The Library, Settings, organiser screens, companion pad and outer layout stay out of scope.
2. The `// content color` marker is how the lint tells content from chrome.
3. Secondary text on reader themes held to 4.5:1, not 3:1.
4. Frame sizes and row heights stay as they are; only padding and corner numbers move to tokens.
5. Reader selection uses the theme's own text color (ring, underline, weight), so no theme needs
   a new accent color to test.
6. Symbols keep their sizes through a `.grimoireSymbol(size:weight:)` helper.
7. `caption2` becomes `caption` (14 pt is KAN-128's floor); `title3` becomes `title2`.
8. Shared views move to `DesignSystem/GrimoireControls.swift`, which is linted.
