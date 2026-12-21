# Grimoire design system: the Illuminated manuscript look (KAN-128)

Status: draft for the owner's approval · 21 Dec 2026 · Epic KAN-127, story KAN-128

## Why

The owner's verdict on today's app: things are hard to find, the look is plain or dated, and it
isn't grimoire enough. The redesign (KAN-127) rebuilds the shell before 1.0. This story sets the
look every later story uses: the navigation (KAN-129), the home page (KAN-130) and the restyle of
canvas, pens and reader (KAN-131).

The owner chose direction **A, Illuminated manuscript**, from the three mockups
(canvas "Grimoire redesign: three visual directions", artboards A · Home, Library, Notebook page).
Dark mode is the same design with other colors: no layout, ornament or type changes.

## Goals

- Open the app and see a book of practice: parchment, red rubrics, gilt ornaments, an old-style
  serif face for titles.
- One set of values in code (colors, type, spacing, radii, ornaments, motion) that every screen
  uses, so a later change is made once.
- Calm and readable for long reading and work notes: the grimoire character is strongest on the
  Grimoire home and calendar, quieter in the reader and work notebooks.
- WCAG AA in light and dark, in Calm mode and with Increase Contrast: measured, not eyeballed.

## Non-goals

- New navigation, home page, or restyling of every screen: those are KAN-129, KAN-130, KAN-131.
  This story only changes the shared values and converts one sample screen.
- Ink rendering, pens, paper templates, reader themes (Paper, Sepia, Graphite, Midnight) and the
  page color stored with notebooks: KAN-131 checks those against the new palette.
- Widgets: not in this story. KAN-145 gave them the palette, lettering and drawn moon later, in 1.0.
- Renaming the existing tokens.

## Anti-goals (a failure even if it works)

- A theme-park look: textures, fake leather, distressed edges or illegible blackletter on
  everyday controls.
- Any text or control that fails contrast in a mode the app supports.
- Any change to stored data, storage keys or seeded data.
- Two styling systems living side by side.

## Constraints

House rules from KAN-1: accessible names, Reduce Motion, Dynamic Type, US spelling. No new
packages (font files are assets, not packages). Fonts must be OFL licensed and ship with their
license text. iPad only, iOS 17.

## Approaches considered

1. **Update the existing style file in place (chosen by the owner).** `ReleaseAppearance` keeps
   its names (`accent`, `panel`, `tile`, `border`, ...) with manuscript values, and gains what it
   lacks: type styles, the rubric and gilt colors, ornaments and motion. Every screen that already
   uses it changes at once (accent alone is used in 124 places, the panels in about 130).
   Cost: some old names fit loosely; their meaning is documented instead of renamed.
2. A new theme file with manuscript names, screens moved over one by one. Clearer names, but a
   half-old, half-new app for weeks before a release, and two systems that drift.
3. Colors in the asset catalog, type and spacing in code. Standard and gets Increase Contrast for
   free, but Calm mode is computed in code and the tokens would live in two places.

## The design system

### Color

Each color is one token with light, dark, Calm and Increase Contrast values. Names in
`monospace` are the existing `ReleaseAppearance` names; new tokens are marked *new*.

| Token | Role | Light | Dark |
|---|---|---|---|
| `shelf` | screen background (parchment) | #F1E6CF | #1B1611 |
| `panel` | cards, sheets, popovers (vellum) | #F8F0DE | #251E17 |
| `chrome` | bars and toolbars | #F4EAD4 | #201A14 |
| `tile` | wells, inactive tiles, input backgrounds | #EDE0C4 | #2E261D |
| `sidebar` *new* | the navigation column, page thumbnails | #E6D6B6 | #14100C |
| `desk` | behind the notebook page | #E3D5B8 | #120E0B |
| `ink` *new* | primary text and icons | #2B2118 | #EEE3CC |
| `inkMuted` *new* | secondary text | #5A4836 | #C2B092 |
| `accent` | the rubric red: section labels, links, the selected item, drop capitals | #9A2716 | #EE957A |
| `gilt` *new* | ornaments, symbol glyphs, pins | #72500F | #DDB862 |
| `primaryFill` | filled primary button | #9A2716 | #E07A5F |
| `onPrimary` *new* | text on `primaryFill` | #FFF8EC | #1B1611 |
| `selection` | selected row or tool | #EAD7B0 | #3A2E20 |
| `border` | decorative hairlines, ornament rules, card frames | #A88A5C | #6E5935 |
| `controlBorder` *new* | outlines that show where a control is (fields, outlined buttons) | #8A6C42 | #9A8159 |
| `paper` | unchanged in this story (KAN-131) | — | — |

**Calm mode** (setting `grimoire.calm`, unchanged key): today it halves the accent's saturation at
the same brightness, which drops the red to 3.3:1 on the sidebar. It becomes a fixed set of quieter
values that keep contrast:

| Token | Light Calm | Dark Calm |
|---|---|---|
| `accent`, `primaryFill` | #7A4238 | #E8B9AB / fill #DDB0A3 |
| `gilt` | #665234 | #D8C7A0 |
| `selection` | #E8DFCC | #363029 |

**Increase Contrast** (`accessibilityContrast == .high`):

| Token | Light | Dark |
|---|---|---|
| `ink` | #1A130C | #FFF7E6 |
| `inkMuted` | #3D2F22 | #E6D7BC |
| `accent`, `primaryFill` | #7A1C0E | #F7B29C / fill #F2A088 |
| `gilt` | #5E420A | #F0CF85 |
| `border`, `controlBorder` | #5A4836 | #C2B092 |

**Measured contrast** (worst case over shelf, panel, chrome, tile, sidebar and selection):

| | ink | inkMuted | accent | gilt | text on primaryFill |
|---|---|---|---|---|---|
| Light | 11.0 | 6.1 | 5.5 | 5.1 | 7.4 |
| Light Calm | 11.0 | 6.1 | 5.5 | 5.2 | 7.5 |
| Light Increase Contrast | 12.8 | 9.0 | 7.3 | 6.5 | 9.9 |
| Dark | 10.4 | 6.2 | 5.8 | 7.0 | 6.1 |
| Dark Calm | 9.5 | 5.7 | 7.4 | 7.8 | 9.2 |
| Dark Increase Contrast | 12.4 | 9.3 | 7.4 | 8.8 | 8.7 |

`controlBorder` is at least 3:1 against every surface (3.4 light, 3.6 dark). `border` is
decorative only and never the only thing that marks a control.

**Destructive actions** keep the system red through `role: .destructive` (34 places today) and
always carry a word and a trash or minus symbol, so they never rely on color to differ from the
rubric red. The app-wide tint (the product's accent color, purple today) becomes `accent`.

### Type

Two OFL faces, bundled as font files with their license text:

- **IM Fell English** (Regular, Italic) for display: screen titles, the home date, drop capitals,
  card titles. It has no bold; never fake one.
- **EB Garamond** (variable weight, Regular and Italic) for everything else.

Every style scales with Dynamic Type through `Font.custom(_:size:relativeTo:)`. Garamond has a
small x-height, so its sizes sit about two points above the system defaults.

| Style | Face | Size at default | Scales like | Use |
|---|---|---|---|---|
| `display` | IM Fell English | 44 | largeTitle | home date, top-level screen titles |
| `title` | IM Fell English | 30 | title | sheet and section titles |
| `title2` | IM Fell English | 23 | title2 | card titles, book titles |
| `headline` | EB Garamond semibold | 19 | headline | row titles, emphasized labels |
| `body` | EB Garamond | 19 | body | running text, rows |
| `callout` | EB Garamond | 17 | callout | descriptions |
| `subheadline` | EB Garamond | 16 | subheadline | metadata |
| `footnote` | EB Garamond | 15 | footnote | captions, hints |
| `caption` | EB Garamond | 14 | caption | the smallest text allowed |
| `rubric` | EB Garamond semibold, small caps, +0.06 em | 16 | subheadline | section labels ("Today's sky", "Recent"), in `accent` |
| `dropCap` | IM Fell English | 1.35 × the heading it starts | — | first letter of the home date only, in `accent` |

At accessibility text sizes, `display` and `title` stay IM Fell English; the drop capital is
dropped (the heading is set plain). If a font fails to load, each style falls back to the system
serif at the same size, never to the sans-serif default.

`ReleasePanelTitle` and the 18 places that ask for `.system(..., design: .serif)` move to these
styles as their screens are restyled (KAN-129 to KAN-131); this story converts only the sample
screen.

### Spacing and radii

Spacing keeps 4, 8, 12, 16 (`small`, `control`, `panel`, `inset`) and adds `section` 24 and
`margin` 40 (screen edge on iPad, as in the mockups).

Radii get sharper, like a bound book:

| Token | Today | New |
|---|---|---|
| `Radius.small` (swatches, thumbnails) | 6 | 2 |
| `Radius.control` (buttons, rows, fields) | 10 | 4 |
| `Radius.card` (cards, panels) | 14 | 4 |
| `Radius.sheet` (floating surfaces) | 20 | 12 |

Touch targets stay at least 44 points.

### Ornaments

Reusable views, each hidden from VoiceOver:

- **Double rule**: two hairlines in `border` with a small gilt star (✦) at the center; divides a
  screen's header from its content.
- **Framed card**: a `panel` card with a hairline border and a second hairline inset 5 points,
  as in the mockup. Used for cards on the Grimoire home and calendar; plain cards (one hairline)
  everywhere else, including the reader and work notebooks.
- **Selection mark**: a 3-point rubric bar at the leading edge of the selected navigation row,
  plus `selection` fill and semibold text, so selection never depends on color alone.
- **Drop capital**: see Type.

Never: paper textures, gradients, shadows deeper than today's panel shadow, torn edges.

### Icons

- Interface icons stay SF Symbols at regular weight (lighter than today's medium, to sit with
  Garamond), in `ink`, or `accent` when selected. Size token `iconSize` stays 19.
- Planetary, zodiac and lunar symbols (☉ ☽ ☾ ☿ ♀ ♂ ♃ ♄, ♈–♓) are text glyphs with the text
  presentation selector (U+FE0E) so they never render as emoji, in `gilt`. Each one that carries
  meaning has an accessible name ("Moon in Gemini"), not the glyph.

### Motion

- Durations: `quick` 0.15 s (presses, toggles), `standard` 0.25 s (sheets, panels), `gentle` 0.4 s
  (the home page appearing), all ease-in-out. No springs or bounces.
- Every animation goes through the existing `Animation.calm(_:reduceMotion:)`; with Reduce Motion
  on, changes are instant, or a cross-fade where something would otherwise jump.

## Fonts in the build

The fonts go in `Grimoire.swiftpm/Sources/Fonts/` with `OFL.txt` for each family. The Xcode
project (XcodeGen, `project.yml`) already takes everything under `Sources`; the fonts are listed
under `UIAppFonts` in the app's Info.plist properties. The Swift Playgrounds package
(`Package.swift`) declares the folder as a resource and registers the fonts at launch; if it
cannot, the fallback serif keeps it usable.

## Done when (KAN-128)

- The owner approves this document. (The direction itself is approved.)
- `ReleaseAppearance` holds every value above; the type styles, ornaments and motion values exist.
- A unit test measures every text and background pair in this document in light, dark, Calm and
  Increase Contrast, and fails under 4.5:1 for text or 3:1 for `controlBorder`.
- One sample screen, the **Themes sheet**, uses only tokens: no literal colors, sizes or system
  fonts.
- The full simulator suite passes. Screens look different (that is the point) but no label or
  identifier changes.

## Left to the builder

- Exact Swift shape of the type styles (`Font` extensions or a `ReleaseAppearance.Text` enum).
- How a style falls back when the font is missing.
- Fine-tuning line spacing for Garamond in rows and lists, within the sizes above.

## Calls made without the owner (check these)

1. Primary buttons are filled rubric red, as in the mockup; delete actions stay system red,
   always with a word and a symbol.
2. Calm mode becomes fixed quieter colors instead of computed ones, because the computed ones fail
   contrast today.
3. A new `controlBorder`, because the mockup's hairline is too faint to show where a field is.
4. Sharper corners (4 points on cards and buttons) to read as a book, not an app.
5. Garamond sizes two points above system defaults.
6. The Themes sheet is the sample screen, because it is small and self-contained.
