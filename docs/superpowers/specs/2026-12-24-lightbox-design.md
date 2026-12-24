# Lightbox: calligraphy under the paper

Status: approved in conversation 24 Dec 2026 (the owner said "pode seguir com esse desenho") ·
First phase: Textura, Pilot Parallel 1.5 mm.

## Why

The owner is learning calligraphy, mainly blackletter, with a Pilot Parallel pen. They want to lay
paper on the iPad and write over a model, at the pen's real size, instead of measuring and ruling
guide lines by hand.

## Goals

- A place of its own in the sidebar, under Library.
- Letters shown stroke by stroke: order, direction and pen angle.
- Phrases the owner types, set in the same letters, with a choice of how they appear.
- The guide lines alone, already sized for the pen.
- Everything at real size on the screen: 1.5 mm is 1.5 mm.
- A paper mode in which a hand resting on the paper changes nothing.

## Non-goals (this phase)

- Other pen widths. The code takes the width as a value, so they can follow.
- Letters in other hands. Fraktur, Rotunda and Bastarda come next, then Uncial, Carolingian and
  Italic. Their guide lines are already offered where the app has the proportions.
- Printing the sheets, saving a list of phrases, or checking the writing on the paper.

## Anti-goals

- A model whose strokes are not as wide as the pen's: it would teach the wrong thing.
- Brightness or auto-lock left changed after the paper mode closes.
- Silently dropping a character that has no letter.

## Constraints

- Offline, no new packages, iOS 17, Swift 5 mode, US English copy, design-system tokens only.
- iPadOS doesn't let an app turn off its system gestures. Guided Access does, and only the owner
  can start it, so the app explains it.
- The rest of the app counts 72 points to the inch because it measures printed pages. The Lightbox
  measures the screen: 132 points to the inch on most iPads, 163 on the mini, and other values
  when the display is set to More Space.

## Approaches

1. **Letters as pen strokes (chosen).** Each letter is a list of strokes: the path of the nib's
   center in nib widths, and the nib's angle. The app sweeps its own Parallel nib along them. The
   width always matches the pen, and order and direction come for free. Each hand has to be drawn.
2. Blackletter fonts. Many styles at once, but no stroke order, and stems that match no nib.
3. Scanned exemplars. Faithful, but fixed text, fixed size and rights to clear.

## The design

**Sidebar › Lightbox** (also in the command palette). Setup on the left, preview of the sheet on the
right; stacked when narrow or with accessibility text sizes.

- **What to trace:** Guide lines · Basic strokes · One letter · Alphabet · My words.
- **Hand:** Textura. For guide lines alone, any hand the app has proportions for.
- **Pen:** Pilot Parallel 1.5 mm.
- **Letters:** Dark, Light or Outline. **Stroke order** adds numbers and arrows. **Blank lines**
  leaves a ruled line under each written one, to write without the model. My words can be
  aligned left or centered.
- **One letter** also shows a large figure of the letter with its strokes numbered. On the sheet its
  first line builds the letter up one stroke at a time.
- A text longer than the screen continues on more sheets, chosen in the setup.
- Characters with no letter are named under the text field.
- **Use with paper** opens the paper mode.

**Paper mode:** the sheet on plain white, full screen, at real size. Status bar and Home indicator
hidden, full brightness, no auto-lock, touches ignored. Holding the top right corner for two seconds leaves
it. Brightness and auto-lock go back when it closes or the app leaves the screen.

**Real size:** worked out from the iPad's model, then checked once by the owner: an outline of a bank
card (85.6 × 54 mm) is adjusted until it matches a card held to the glass.

**Before you start** explains thin paper (80 to 90 g/m²), a clear sheet between paper and glass
so ink can't reach the screen, and Guided Access.

**Textura letters:** a to z, A to Z, 0 to 9, the marks . , ; : ! ? - ' " ( ), and the accents of
Portuguese (á à â ã ç é ê í ó ô õ ú ü, and capitals). Five nib widths tall, ascenders two more,
descenders two, pen at 40° like the app's own Parallel pen.

## Left to the builder

Letterforms, spacing and exact copy. The forms are drawn from general knowledge of Textura
quadrata, not copied from one manuscript, so the owner should compare them with an exemplar.
