# Lightbox as a reference, and pasted text

Status: approved in conversation 1 Jan 2027 ("Please build it") · Builds on
[Lightbox: calligraphy under the paper](2026-12-24-lightbox-design.md).

Points marked *(my call)* were not discussed with the owner.

## Why

The owner traces with the Lightbox and it works well for them. They also want to keep the iPad beside
the paper and look up how to draw a few letters, without tracing, and to paste text instead of
typing it.

## Goals

- See several chosen letters at once, each built up one stroke at a time, without touching the
  screen while writing.
- Paste text into My words with one tap.
- Pasted text keeps more of its characters.

## Non-goals (this piece)

- New styles. Each is a piece of work of its own, in the order proposed to the owner: Fraktur,
  Textura Prescissa (flat feet), Bastarda. Rotunda, Uncial, Carolingian and Italic letters wait,
  because the owner wants square styles.
- Fonts from files: they have no stroke order, and their strokes don't match the pen.
- Strokes that draw themselves, and whole words with every stroke numbered (B and C below).
- Changes to the paper mode, or to letters already drawn.

## Anti-goals

- A reference that needs a tap, or goes dark, in the middle of a letter.
- Dropping a pasted character without saying so.

## Constraints

As in the first design: offline, no new packages, iOS 17, Swift 5 mode, US English copy,
design-system tokens only.

## Approaches

- **A. Step by step (chosen by the owner).** Each letter finished, then built up stroke by stroke.
  About six letters at once and nothing to touch. It shows the order, not the movement.
- **B. Letter player.** One very large letter that draws itself. It shows the movement, but one
  letter at a time, with a tap for the next.
- **C. Whole words.** The text with every stroke numbered. Good for spacing and copying a phrase,
  but the marks crowd each other.

## The design

**Use as reference** is a second button beside **Use with paper**. It opens a full-screen view:

    Textura · pen at 40° · small letters 5 pen widths tall              Close

    a │ a¹  a²                        d │ d¹  d²
    e │ e¹  e²                        g │ g¹  g²  g³
    h │ h¹  h²                        s │ s¹  s²  s³

                            ‹  Page 1 of 2  ›

- **Each letter:** finished in black, then one figure per stroke. The new stroke is black with its
  number and arrow, and the earlier ones are gray. All stand on a baseline and an x-height line.
- **Which letters** *(my call)*: they follow What to trace.

  | What to trace | The reference shows |
  |---|---|
  | My words | Each different letter once, in the order it first appears |
  | One letter | That letter |
  | Alphabet | The chosen set |
  | Basic strokes | Each stroke with its name |
  | Guide lines | Nothing, so the button is hidden |

- **Size** *(my call)*: as large as lets every letter fit on one screen, down to a smallest size
  that reads at arm's length. Past that, more pages, turned with a swipe or the arrows. About six
  letters fit a page on an 11-inch iPad on its side.
- **The screen** stays on until the view closes, then auto-lock goes back to how it was.
  Brightness doesn't change *(my call)*. Close is an ordinary tap. Turning the iPad lays the page
  out again.
- **Letters, Stroke order and Blank lines** in the setup affect only the sheet for tracing.

**Paste** is a button in My words. It replaces the text there *(my call)*; touch and hold still
inserts at the cursor. Invisible characters that come with copied text are ignored. A paste is cut
at 4,000 characters, about 14 sheets on an upright 11-inch iPad, and a line under the field says so
*(my call)*.

**New Textura characters** *(my call)*: & / « » + = * · •, the letters ß æ œ ſ, and the accented
letters of Spanish, French, Italian and German that are missing, such as ñ è ï ö, with capitals.
Any other character is still named under the field as having no letter.

**VoiceOver** reads each letter with its number of strokes, and turns pages.

## Done when

- Domain checks cover which letters are shown and in what order, pages on narrow and wide screens,
  the paste limit, ignored characters, and that every new character stays inside the ruling.
- Help, the feature tour, release notes, the roadmap and the iPad test plan describe it.
- The Xcode build passes. How it looks and reads beside paper needs the owner's iPad.

## Left to the builder

The smallest size, spacing and exact copy, and the forms of the new characters. The view should take
its letters from the chosen style and not name Textura itself, so each new style appears in it
without more work.
