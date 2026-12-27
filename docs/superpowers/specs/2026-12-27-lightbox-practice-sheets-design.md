# Lightbox: fuller sheets, and paper that stays put

Status: direction agreed in conversation 27 Dec 2026 ("sounds right") · this document awaits the
owner's review · Size: a small change to the [Lightbox](2026-12-24-lightbox-design.md)

## Why

A sheet should give a full page of practice and carry the owner from tracing to writing alone. Today
the small alphabet fills two of the 11 lines on an upright 11-inch iPad, and a phrase usually fills
one. If the iPad turns, the sheet rearranges itself under the taped paper. A long text can only go to
its next sheet by closing the paper mode.

## Goals

- **Repeat** fills the sheet with the alphabet or the words.
- **Fade** goes from a dark model to bare guide lines on one sheet.
- The next and previous sheets can be reached without leaving the paper mode.
- Turning the iPad doesn't move the sheet, where iPadOS lets an app ask for that.

## Non-goals

Letters that draw themselves (next), the owner's own exemplar (its own design), practice by letter
family, alignment marks for larger paper, other hands and other pens.

## Anti-goals

- A resting hand that turns the sheet.
- A text that disappears because Fade had too few lines to work with.
- A promise that the iPad won't turn when it still can.

## Constraints

Those of the first Lightbox design: offline, no new packages, iOS 17, US English, design tokens.
iPadOS 26 lets an app *ask* for the orientation to be locked; earlier versions have nothing like it.

## Approaches

The owner picked the set as a whole. Within it:

| Part | Chosen | Not chosen |
|---|---|---|
| Repeat and Fade | Two switches beside Blank lines, so they combine with every look | A new "Practice sheet" choice under What to trace: easier to find, but it repeats the choices already there |
| Changing sheets | Controls beside the close corner, held for one second | Swiping, which a hand on the paper would do by accident; changing on a timer, which rushes the writer |
| Rotation | Ask iPadOS 26 for a lock, and advise Rotation Lock on earlier versions | Turning the drawing back against the rotation: works on every version, but the sheet would swing before it settles, and it is more code to get wrong |

## The design

**Repeat** (Alphabet, My words). The whole text is written again below itself, as many times as it
fits. Only whole copies: lines left over at the end stay ruled and empty. A text that needs more than
half the sheet appears once, and a note under the switch says why. It starts on.

**Fade** (Alphabet, My words, One letter). It starts off.

```text
Fade, with a text of one line            With a text of two lines

  Textura quadrata    as chosen            a b c … n     as chosen
  Textura quadrata    lighter              o p q … z     as chosen
  Textura quadrata    lighter still        a b c … n     lighter
  ________________    guide lines only     o p q … z     lighter
                                           ____________  guide lines only
                                           ____________  guide lines only
```

- It fades by copy, not by line, so every letter of a long alphabet is practiced at every step.
- The first copy has the chosen look: Dark, Light or Outline. The ones after it lighten in even steps
  to the faintest gray meant to show through paper. The last is guide lines only.
- In One letter, the line that builds the letter up stays as it is, and the lines below it fade.
- In Alphabet and My words it needs Repeat, and is dimmed while there is only one copy.
- With Stroke order on, the numbers and arrows are on the first copy only. The spacing stays the same
  in all of them.

**Blank lines** works with both: copies go on the written lines, and the lines between stay empty.

**Changing sheets in the paper mode.** Shown only when there is more than one sheet:

```text
              Sheet 2 of 3   (‹)  (›)      Hold here to close  (✕)
```

- Each arrow is held for one second, and its ring fills as the close one does. A tap does nothing.
  Closing still takes two seconds.
- One hold turns one sheet. Lift and hold again for the next.
- At the first and last sheet, the arrow that leads nowhere is dimmed.
- VoiceOver activates them without holding. Closing returns to the setup on the same sheet.

**Rotation.** While the paper mode is open on iPadOS 26 or later, the app asks for the orientation to
be locked, and lets go when it closes. On earlier versions, Before you start gains a line: "Turn on
Rotation Lock in Control Center, so the sheet can't turn under the paper."

**Also updated:** Help, the test plan and the release notes. Settings saved before this change keep
their values and take the starting ones for the two new switches.

## How it will be checked

- Domain harness: whole copies only, nothing lost or off the lines, how each copy fades, a text too
  long to repeat, one-copy sheets, Blank lines with both switches, small windows, older settings.
- On the iPad: which of the fading copies can be seen through 80 to 90 g/m² paper, a hand resting near
  the top right corner, and turning the iPad with the paper mode open.

## Left to the builder

The faintest gray (start near 85% white, adjust after the iPad test), exact copy, and how the
rotation request reaches iPadOS: the paper mode is a SwiftUI cover, and it isn't confirmed that a
request made inside one is honored. If it isn't, present the paper mode from a UIKit controller. If
iPadOS still turns the sheet, show the Rotation Lock line on every version.
