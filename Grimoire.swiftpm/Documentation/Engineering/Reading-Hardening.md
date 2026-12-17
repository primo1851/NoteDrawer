# Reading hardening · Phase 1 of the reading and notebook spec

Source: *Grimoire Feature & Polish Spec: What a Top-Tier Reading + Notebook App Needs* (December 2026). The spec was written without access to this codebase. This page maps it onto Grimoire's own modules and records what Phase 1 shipped.

## Decisions (product owner, 17 December 2026)

| Question | Decision |
|---|---|
| Stack | Keep Grimoire's own EPUB/PDF reflow engine (`ReflowBook`, `BookReader`) and file storage (`books/<id>/book.json`, `state.json`) for Phase 1. No new dependencies. Readium and GRDB are a separate decision for later. Swift Playgrounds is no longer a build constraint. |
| First slice | Phase 1 hardening, below. |
| Scope | Unchanged: iCloud sync and AI stay deferred, flashcards and spaced repetition stay excluded (PRODUCT.md). |
| Exports | Files only (Markdown, JSON, CSV) through the share sheet. No Readwise upload; personal data stays offline. |

## Phase 1 status

| Spec item | Where | Status |
|---|---|---|
| Anchors with surrounding text (W3C TextQuoteSelector prefix/exact/suffix) | `BookAnnotation.prefix`, `.suffix` (ReflowBook.swift); captured at marking in `BookReaderView.mark` and back-filled on open for older marks | Done |
| Re-anchoring: position → exact (context chooses among repeats) → fuzzy between context (≥ 0.85, length ±20%) → words alone (≥ 0.9) → orphan | `BookAnchoring.reanchor` (BookAnchoring.swift); used when an EPUB is refreshed or a PDF read again | Done |
| Orphan UI: never attach to lookalike text, list as Unanchored | `BookState.orphans`; Unanchored section in Highlights and bookmarks (copy text, remove) | Done |
| Notes on highlights | `BookAnnotation.note` (Markdown); Add note / Edit note in Highlights and bookmarks | Done |
| Markdown export with YAML front matter, chapters, notes, deep links; Obsidian variant with `^h-<id>` block IDs; no boilerplate | `BookHighlightsExport.markdown` | Done |
| JSON (W3C Web Annotation) lossless backup, and import | `BookHighlightsExport.json`, `.read`, `.merge`; Export › Import highlights (JSON)… | Done |
| CSV for spreadsheets (formula cells defused) | `BookHighlightsExport.csv` | Done |
| Deep link `grimoire://book/<id>?loc=<base64url>` opens the passage | `AppRoute.book`, `BookLocator`; handled in `DomainWorkspace.handlePendingRoute` | Done |
| ≥ 5 highlight colours, named for VoiceOver | `BookMarkColors` (Yellow, Green, Pink, Blue, Orange; Quote stays lavender) | Done |
| True black theme | `BookTypography.Theme.black` (#000000) | Done |
| This book / All books settings | Apply to picker in Text and font; Use the settings for all books | Done |
| Duplicate books: SHA-256 of the file, near title and author (normalised, ≤ 2 edits, fewer for short titles) | `BookIdentity`, `BookDuplicates`; `identity.json` beside each newly imported book; import asks when a similar book exists | Done for books imported from now on; books imported earlier have no `identity.json` |
| Haptics on highlight creation | `Haptics.tap()` in `mark` | Done |

Font changes do not move marks: positions are character offsets in the reflowed text, not layout positions, so the spec's "re-anchor after font change" acceptance check holds by design.

## Not in Phase 1

Readwise upload (declined), KOReader/OPDS, CKSyncEngine (deferred), FTS5 search, CJK trigram routing, Spotlight and Share extension (Phase 2), FSRS review and AI (out of scope). A per-highlight "attach to selection" action for orphans is a possible follow-up.

## Verification

`Verification/BookAnchoringTests.swift` (run by the domain harness in CI): exact, context-chosen, fuzzy and orphan cases; legacy bullet and PDF-symbol cases; 1,000 marks re-anchored after an edit (0.02 s on Linux, debug build); Markdown, Obsidian, CSV and JSON output; JSON export → import round trip equal to the millisecond; merge into an edited book; deep-link parsing; duplicate detection. Compiled and run on Linux with Swift 6.1.3. The reader and workspace UI changes still need native compilation in CI and checks on an iPad.
