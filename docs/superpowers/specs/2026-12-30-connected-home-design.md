# Connected Home

Status: approved in conversation 30 Dec 2026 (the owner said "Run with it") · Builds on Home
(KAN-130), spaces (KAN-122) and Desks.

## Why

The owner said a few features on the main page seem disconnected. Home shows things that lead
nowhere (the sky, the date), ignores the chosen space in one list, and leaves out what other
screens know (pages on the desk, the "Last time" note). Each part of Home should lead to the thing
it shows and agree with the rest of the app.

## Goals

- **Today's page:** a button under the date. It opens today's journal page and makes it if needed,
  as Notebook title › Today's page does.
- **Today's sky:** the whole card opens the moon calendar, on today.
- **Continue:** shows the line written on leaving the notebook, "Last time: …", when there is one.
- **Pinned:** notebooks first, then the pages on the current desk under the desk's name. A page
  opens at that page; Open desk goes to Desks.
- **Pin from Home:** touch and hold a notebook in Continue, Recent or Pinned to pin or unpin it.
- **The chosen space** applies to Continue, Recent, Pinned (notebooks and desk pages) and Themes.
  The sky and Today's page are the same in every space.

```
Monday, the 21st of December          [ Search… ]
[ Today's page ]
┌ Today's sky      Calendar › ┐ ┌ Continue ─────────────┐
│ ☾ Waxing gibbous            │ │ Herbal notes, page 34 │
│   Moon in Gemini            │ │ Last time: dry the    │
│                             │ │ mugwort  [Continue]   │
└─────────────────────────────┘ └───────────────────────┘
Recent              See all     ┌ Pinned ───────────────┐
[cover] [cover] [cover]         │ Moon journal          │
                                │ My desk     Open desk │
                                │ Herbal notes · Page 3 │
                                └───────────────────────┘
                                  Themes
```

## Non-goals

- The sidebar (Calendar, Search and the work tools open over Home; Library and Desks replace it)
  and Lightbox. They reach past Home and get their own change.
- Tasks on Home. The Library's own Continue, moon line and Themes card.
- Desks belonging to a space: a desk stays shared, and Home only lists the pages that fit.

## Anti-goals

- Home waiting on disk. The first frame still comes from memory; desk page names load after it.
- Leaving Home for the wrong notebook. If the journal cannot open (six tabs are open), Home stays
  and says why.

## Constraints

KAN-1 house rules: accessible names, 44-point targets, Dynamic Type, US spelling, KAN-128 tokens.
No storage key is renamed; pins stay in `grimoire.gallery.favorites`. iOS 17, no new packages.

## Approaches

1. **Connect the parts Home has (chosen).** Same layout, existing screens and stores.
2. Merge the date, sky and journal into one "Today" card, and pins and desk into a "Shelf". Ties
   things together more, but moves everything the owner has learned.
3. Let the owner choose and order Home's parts. The most flexible, but the parts would still not
   lead anywhere.

## Calls made without the owner (check these)

1. Up to six desk pages show, the front of the desk first. Pages that no longer exist are left out.
2. A page with no name of its own shows its number, as in the calendar.
3. Themes in a space is built each time Home opens. Only All is kept ready, as before.
4. This replaces call 5 of the Home design ("the theme graph shows only for All"); themes have
   followed the space since KAN-115 gained scopes.
