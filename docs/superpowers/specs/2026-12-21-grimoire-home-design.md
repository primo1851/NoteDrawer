# Grimoire Home page (KAN-130)

Status: approved in conversation 21 Dec 2026 (the owner said "sounds right") · Epic KAN-127 ·
Builds on the design system (KAN-128) and the shell (KAN-129), which already shows a plain Home.

## Why

Opening Grimoire should put the owner one tap from what they were doing, with the day's sky at a
glance. KAN-129 made Home the first screen at every launch, so Home must also be instant.

## Goals

- **Today's sky:** the date; the moon's phase, light and next full or new moon; the moon's sign and
  when it changes; the day's ruler; the next sabbat.
- **Continue:** the last book–notebook pair reopened at the same passage and writing line, through
  the existing Resume study (KAN-104). A notebook with no book continues writing.
- **Recent** notebooks and books, and **Pinned** ones.
- A place for the theme graph (KAN-115) and spaces (KAN-122) that needs no further redesign.
- Portrait, landscape, Split View and the largest text size.

## Non-goals

- Spaces beyond what KAN-129 shipped (renaming, adding: KAN-122).
- Restyling the Library beyond the Favorites → Pinned rename (KAN-131 is canvas, pens, reader).
- A sunrise-based first planetary hour (needs location).

## Anti-goals

- Home blocking on disk at launch (a slow first screen every time).
- A sign or ruler that is wrong often enough to mislead someone who uses it for timing work.
- Two names for one thing (Favorites in the Library, Pinned on Home).

## Constraints

KAN-1 house rules (accessible names, Reduce Motion, Dynamic Type, US spelling). Never rename storage
keys or seeded data (`grimoire.gallery.favorites` keeps its key). No new packages. KAN-128 tokens
only on Home (Home stays in the `tokens` lint). Builds are not checked unless the owner asks.

## Approaches considered

1. **Extend the KAN-129 `ShellHomeView`, share the Library's Continue data (chosen).** Home and the
   Library both need the featured notebook's book title, chapter, page and availability; one loader
   feeds both and Resume study stays the single way to reopen a pair.
2. Embed the Library's existing Continue card in Home. Fast, but it carries the old styling and the
   Library's private state.
3. A separate Home with its own resume logic. Duplicates KAN-104 and drifts from it.

## The design (as approved)

Wide (≥ 900 pt content width, not an accessibility text size):

```
Grimoire · Home                                   [ Search notebooks, books, pages ]
Monday, the 21st of December          (drop capital)
──────────────────────────────── double rule ────────────────────────────────
┌ Today's sky ───────────────────────┐ ┌ Continue ─────────────────────────────┐
│ (moon)  Waxing gibbous              │ │ [cover] Culpeper's Complete Herbal    │
│         86% lit · full in 3 days    │ │         Of Mugwort                    │
│         Moon in Gemini              │ │         with Herbal notes, page 34    │
│         enters Cancer tomorrow 4 pm │ │ [ Continue ]                          │
│         Day of the Moon             │ └───────────────────────────────────────┘
│         Yule in 3 days              │
└─────────────────────────────────────┘
Recent                                   See all    ┌ Pinned ─────────────┐
[cover][cover][cover][cover][cover][cover]          │ ☆ Moon journal       │
                                                    │ ☆ Herbal notes       │
                                                    │ (theme graph card)   │
                                                    └──────────────────────┘
```

Narrow, compact width or an accessibility text size: one column in the order sky, Continue,
Recent, Pinned; covers hide at accessibility sizes (as the Library does).

- **Date heading:** "Monday, the 21st of December" in the display face with a drop capital (none at
  accessibility sizes). Fixed `en_US_POSIX` wording with the device calendar's day.
- **Search field:** a button styled as a field ("Search notebooks, books, pages") that opens the
  existing global search.
- **Today's sky** (`SkyToday`, pure domain, tested):
  - phase name, percent lit and the next full or new moon (`MoonToday`);
  - moon sign (tropical zodiac) from the moon's ecliptic longitude, and the next sign with its
    ingress day and time ("enters Cancer tomorrow, 4:12 pm");
  - day ruler by weekday: Sun, Moon, Mars, Mercury, Jupiter, Venus, Saturn ("Day of the Moon");
  - the next sabbat and how far away (`MoonToday`, the hemisphere setting).
  - A moon drawing from the phase (lit fraction and waxing side), hidden from VoiceOver; the card
    reads as one element: "Today's sky: Waxing gibbous, 86 percent lit…".
- **Moon longitude:** Meeus, *Astronomical Algorithms*, ch. 47, with the main periodic terms (the
  largest ~20 in longitude), good to about 0.3°; the sign is right except within roughly 30 minutes
  of an ingress. Ingress found by stepping forward and bisecting to the minute.
- **Continue:** the featured notebook of the chosen space (`ShellHome.recent`). If it reads a book
  whose file is present: the book title, chapter, "with <notebook>, page N" and a **Continue**
  button that runs Resume study. Otherwise "Continue writing <notebook>, page N" opening the
  notebook. Empty space: the existing empty line and New notebook.
- **Recent:** up to six, as KAN-129; each tile says "Notebook" or "Book · 41% read"; **See all**
  opens the Library.
- **Pinned:** the notebooks starred in the Library, newest-opened first, up to eight; empty state
  "Pin a notebook from its menu in the Library." Below it, the existing theme graph card (only when
  the space is All, as in the Library).
- **Rename:** the Library's "Favorites" filter, menu item and help become "Pinned", "Pin" and
  "Unpin", with a pin symbol. The stored list keeps its key.
- **Speed:** sky and lists are computed in memory; titles, Continue details and covers load off the
  main thread after the first frame. A signpost (`OSSignposter`, subsystem the bundle id, name
  "Home") marks the first frame and the loaded state, for Instruments.

## Done when

- Domain tests: moon longitude matches Meeus example 47.a within 0.5°; at computed full moons the
  moon is within 1° of opposite the Sun; signs, ingress search and day rulers are right; the date
  heading's wording.
- Home shows the four parts in both layouts with tokens only; every element has a VoiceOver name.
- Continue reopens the passage and writing line from a cold start (owner check on iPad; existing
  KAN-104 path).
- Home's first frame under 300 ms on the iPad Air (M4) with a full library (owner check with the
  signpost).

## Calls made without the owner

1. Favorites becomes Pinned everywhere; the brush library's own Favorites are untouched.
2. No sunrise hour (no location prompt).
3. Tropical zodiac.
4. The 300 ms check is the owner's, read from the signpost in Instruments.
5. The theme graph shows under Pinned only for All, matching the Library.
