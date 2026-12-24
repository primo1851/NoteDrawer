# iPad test route

A short route through the checks that matter most: speed, writing, backups, books and exports.
The full list stays in [TEST_PLAN.md](TEST_PLAN.md).

**How to report:** send the numbers with a word each, such as "1–4 ok, 5 only ⌘. works, 12 a jump
when I lift". Paste the copied results for the speed checks. Add a screenshot if something looks wrong.

## Before you start

- Charge the iPad, unplug it and turn Low Power Mode off.
- Pick your fullest handwritten page. Use the same page each time a step says "your full page".
- **Never delete Grimoire to test a backup.** Deleting the app deletes its notebooks.

## Part A · The build you have now

Do this part before you install 1.1. It gives us a copy of everything and speeds to compare with.

| # | Do this | It should |
|---|---|---|
| 1 | Notebook title › Notebook panel › Backup and restore › Export portable backup. Save it to iCloud Drive. Write down how many notebooks the Library has | Save without an error |
| 2 | Settings › About › Performance benchmark › Run benchmark, then Copy results | Finish in a few minutes. Paste the results |
| 3 | Open your full page. Settings › About › Smoothness check: Writing, 30 seconds, Start. Write quickly until the pill says it's done | Keep up with the Pencil. Copy the result |
| 4 | Do the same with Turning pages | Turn without a stutter. Copy the result |
| 5 | With a keyboard: page menu (⋯) › Page only, then press Escape. If nothing happens, press ⌘. and then ⌃⌘F | Bring the toolbar back. Say which key worked (KAN-91) |
| 6 | With a keyboard: open a book and press ⌘F, then ⌘D | ⌘F searches the book and ⌘D adds a bookmark. If ⌘F searches your notebooks or ⌘D does nothing, tell me |
| 7 | Open a book with its notes and tap Expand notes. Turn on VoiceOver and swipe right through the whole screen | Never read out Close book or anything else from the hidden book (KAN-92) |

## Part B · After updating to 1.1

Needs 1.1 merged to `main` and a TestFlight build made from it. Install it over the old build.

| # | Do this | It should |
|---|---|---|
| 8 | Count the notebooks. Open three of them and a book | Show the same count, pages, highlights and reading place. **If anything is missing, stop and tell me before writing** |
| 9 | Look at a page written before the update | Look exactly as it did |
| 10 | Repeat step 2 | Be close to the first results |
| 11 | Repeat step 3 on the same page. Then turn off Settings › Drawing › Living ink and repeat it again. Turn it back on | Give similar results all three times, and feel the same |

### Writing

| # | Do this | It should |
|---|---|---|
| 12 | Write a few words with each pen, some quickly and some slowly | Be lighter where you were quick and darker where you slowed, with no change when the Pencil lifts |
| 13 | Write a few lines in iron gall ink and keep the page open for ten minutes, writing now and then | Go on pale, darken in small steps and stay smooth to write over |
| 14 | Touch and hold the eraser › Use the scribe's knife. Scrape a word, then undo | Leave a faint trace, then bring the word back as it was |
| 15 | Notebook title › Notebook panel › Age the page. Drag the slider from end to end, then tap Done | Move smoothly, and leave the page as it was |
| 16 | Write for a minute, then swipe Grimoire closed from the app switcher. Open it again | Bring back everything you wrote. A message that Grimoire closed unexpectedly may also show |

### Backups

| # | Do this | It should |
|---|---|---|
| 17 | Settings › Storage › Automatic backups: turn it on and choose a folder in iCloud Drive | Make a copy at once, dated today, inside one Grimoire Backup folder |
| 18 | Library › + New › Import… › Portable backup, and choose that copy | Double nothing and replace nothing |
| 19 | Open Grimoire the next day and start writing | Make a new copy within a few minutes, without slowing you down |
| 20 | Only with a second iPad: import the copy there | Bring back every notebook, book, highlight, template, sigil and table |

### Books and exports

| # | Do this | It should |
|---|---|---|
| 21 | Turn the iPad to landscape and read a book. Highlight a passage, send it to your notes, then follow it back | Show two pages when they fit, and land on the right place both ways |
| 22 | Export your full page as a PDF and open it in Files | Match the screen |
| 23 | Settings › Storage › Export everything › Make an archive. Open the ZIP in Files | Hold a PDF of each notebook, your books and your highlights, and open in other apps |

## What the results decide

- **Steps 2–4, 10 and 11** set the speed targets (KAN-23, KAN-24). If 1.1 is clearly slower, fixing that comes
  before any new feature (KAN-25).
- **Steps 1, 8, 16, 18 and 20** are the data safety check (KAN-42). All must pass before 1.1 is called done.
- **Steps 5 and 7** close KAN-91 and KAN-92, or show what is left to fix.
