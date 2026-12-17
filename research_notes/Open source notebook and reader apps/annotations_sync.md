# Annotation anchoring, storage, export and sync in open-source reader and note apps (code-level)

Method: shallow clones, read only, made 2026-12-17 under /tmp/claude-0/s/786964160018/scratchpad/oss. Heads: hypothesis/client main@1c9d82c, readium/swift-toolkit develop@56821b0, koreader/koreader master@2720192, koreader/koreader-sync-server master@46ef6b8, readest/readest main@7493ece, zotero/zotero main@f765cae, zotero/reader master@0b70029, laurent22/joplin dev@e9e0a8c, logseq/logseq master@3bd1bfd. Line numbers refer to those heads. Joplin `dev` and Logseq `master` are moving branches, so some of what they contain may not be in a released build yet.

Comparison target: Grimoire (iPad). It is offline and file-based. It already ships prefix/exact/suffix anchors with fuzzy re-anchoring and an "Unanchored" list; Markdown, Obsidian, W3C JSON and CSV export; `grimoire://book/<id>?loc=` links; and duplicate detection by content hash and near-title. iCloud sync and backups are still to come.

## Anchoring: how highlights are anchored and survive edits or relayout

### Takeaway
The robust pattern, set by Hypothesis and copied by Readium, stores several selectors. Re-anchoring tries the cheap, exact ones first: a DOM range or XPath, then character offsets checked against the quote. It falls back to a fuzzy quote search, scored by the quote, prefix and suffix similarity plus the distance from the old offset. An annotation that matches nothing is flagged as an orphan, never deleted. KOReader, Zotero EPUB and Readest instead store structural pointers (XPointer or CFI). They have no text fallback, so a book edit can silently lose or misplace highlights.

### Cited Findings
**Hypothesis client**
- Hypothesis no longer uses diff-match-patch. `match-quote.ts` imports `approx-string-match`, a bit-parallel approximate search by Myers. The brief's assumption is out of date. — [match-quote.ts](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/match-quote.ts); [package.json "approx-string-match": "^2.0.0"](https://github.com/hypothesis/client/blob/main/package.json)
- Search procedure: `indexOf` collects every exact match first. Only when there are none does it run `approxSearch(text, quote, maxErrors)` with `maxErrors = Math.min(256, quote.length / 2)`. If nothing falls within half the quote length in edits, the result is `null` and the annotation becomes an orphan. — [match-quote.ts](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/match-quote.ts)
- Scoring weights: quote 50, prefix 20, suffix 20, position 2.
  - `quoteScore = 1 - errors/quote.length`.
  - `prefixScore` and `suffixScore` measure the similarity of the text next to the match to the stored context, using the same approximate search.
  - `posScore = 1 - |start - hint| / text.length`.
  - The score is normalised by the sum of the weights, 92. The best candidate wins. There is no minimum score beyond the `maxErrors` gate.
  - Source: [match-quote.ts](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/match-quote.ts)
- Stored selectors and context: when a highlight is created, `describe()` emits `RangeSelector` (XPath), `TextPositionSelector` (start and end) and `TextQuoteSelector` (exact, prefix, suffix). It also emits `MediaTimeSelector` for video. Prefix and suffix are 32 characters (`contextLen = 32`). — [html.ts describe()](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/html.ts); [types.ts](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/types.ts)
- Re-anchoring order in HTML is a chain of promise `catch` clauses:
  1. `RangeSelector`, accepted only if `range.toString() === quote.exact` (the "quote mismatch" check);
  2. `TextPositionSelector`, with the same quote check;
  3. `TextQuoteSelector`, a fuzzy match that uses `TextPositionSelector.start` as the position `hint`;
  4. `MediaTimeSelector`.
  - Source: [html.ts anchor()](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/html.ts)
- Text normalisation: the quote is matched against "rendered text", with `<br>` replaced by a space, and the offsets are mapped back to raw `textContent`. — [types.ts TextQuoteAnchor.toPositionAnchor](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/types.ts)
- PDF anchoring (`anchorQuote`):
  - It strips all whitespace from the page text and the selectors, because PDF.js text extraction differs between versions.
  - It searches pages ordered by distance from the page that the position hint maps to. Pages before the expected page get the hint "end of page"; pages after it get "start of page".
  - It stops early on an exact quote match plus an exact prefix or suffix match.
  - It caches the result in `quotePositionCache`, keyed by quote and position.
  - When a page is not yet rendered, the highlight goes into a "placeholder" element.
  - Code observation: the early-exit suffix check uses `strippedText.slice(match.end, strippedSuffix.length)`, which looks like it should be `match.end + strippedSuffix.length`. The effect is that the early exit fires less often; it does not cause wrong anchors.
  - Sources: [pdf.ts](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/pdf.ts); [placeholder.ts](https://github.com/hypothesis/client/blob/main/src/annotator/anchoring/placeholder.ts)
- Orphans: `annotation.$orphan = anchors.length > 0 && anchors.every(a => a.target.selector && !a.region)`. The status is sent to the sidebar (`syncAnchoringStatus`), which shows orphans in a separate "Orphans" tab. Page notes, which have no selectors, are never orphans. — [guest.ts ~L1016](https://github.com/hypothesis/client/blob/main/src/annotator/guest.ts); [sidebar/helpers/tabs.ts](https://github.com/hypothesis/client/blob/main/src/sidebar/helpers/tabs.ts)

**Readium swift-toolkit**
- `Locator` structure: `href`, `mediaType` and `title`; `locations` (`fragments[]`, `progression` within the resource, `totalProgression`, `position`, and `otherLocations`, which hold e.g. `cssSelector`, `partialCfi` and `domRange`); and `text` (`before`, `highlight`, `after`). — [Sources/Shared/Publication/Locator.swift](https://github.com/readium/swift-toolkit/blob/develop/Sources/Shared/Publication/Locator.swift)
- The EPUB navigator's JS `rangeFromLocator` builds a Hypothesis `TextQuoteAnchor(root, text.highlight, {prefix: text.before, suffix: text.after})`. `root` is `document.querySelector(locations.cssSelector)` when available, else `document.body`. Readium vendors the Hypothesis anchoring code unchanged: "directly copied from https://github.com/hypothesis/client v1.1763.0". — [Scripts/src/utils.js](https://github.com/readium/swift-toolkit/blob/develop/Sources/Navigator/EPUB/Scripts/src/utils.js); [vendor/hypothesis/README.md](https://github.com/readium/swift-toolkit/blob/develop/Sources/Navigator/EPUB/Scripts/src/vendor/hypothesis/README.md)
- Decoration API:
  - `Decoration(id, locator, style)`, grouped by name (e.g. "highlights", "search", "tts").
  - `navigator.apply(decorations:in:)` declares the full desired state of a group, and the navigator diffs internally.
  - Taps are reported through `observeDecorationInteractions(inGroup:)`, which returns `decoration.id` and a rect.
  - Styles map to `HTMLDecorationTemplate`. Only `EPUBNavigatorViewController` implements `DecorableNavigator`.
  - "Readium is only responsible for *rendering* highlights"; persistence belongs to the app.
  - Sources: [docs/Guides/Navigator/Decorations.md](https://github.com/readium/swift-toolkit/blob/develop/docs/Guides/Navigator/Decorations.md); [Highlights.md](https://github.com/readium/swift-toolkit/blob/develop/docs/Guides/Navigator/Highlights.md)

**KOReader**
- Annotation record fields (from `migrateToAnnotations` in `readerannotation.lua`):
  - `datetime` (creation, "not changeable") and `datetime_updated`;
  - `drawer` (style) and `color`;
  - `text` (the highlighted text, editable) and `text_edited`;
  - `note` and `note_format`;
  - `chapter`, `pageno` and `pageref`;
  - `page`, `pos0` and `pos1`: XPointers for reflowable formats (crengine), or `{page, x, y}` tables for PDF and DjVu (mupdf);
  - an optional `epubcfi`;
  - `pboxes` for PDF.
  - Source: [frontend/apps/reader/modules/readerannotation.lua](https://github.com/koreader/koreader/blob/master/frontend/apps/reader/modules/readerannotation.lua)
- No text-quote fallback: XPointers are validated with `isXPointerInDocument`. Invalid ones are skipped during migration ("Skipping old bookmark, invalid start xpointer"), and they sort to page 1 (`getInvalidXPointersOrder`). — [readerannotation.lua](https://github.com/koreader/koreader/blob/master/frontend/apps/reader/modules/readerannotation.lua)
- Engine updates: when crengine's DOM version changes, `ReaderRolling:checkXPointersAndProposeDOMVersionUpgrade` walks every stored XPointer (last position and annotations). It calls `getNormalizedXPointer` on each and counts found, changed and lost pointers. Lost ones are listed for the user before the upgrade. This handles relayout and engine upgrades, not edits to the book file. — [readerrolling.lua ~L1418-1470](https://github.com/koreader/koreader/blob/master/frontend/apps/reader/modules/readerrolling.lua)

**Zotero 7 reader**
- Each reader view uses its own selector:
  - EPUB annotations use only a W3C-style `FragmentSelector`, with `conformsTo` EPUB3 CFI (`toSelector` in `epub-view.ts`).
  - Snapshot (HTML) annotations use `CssSelector` refined by `TextPositionSelector`; any other refinement throws.
  - PDF annotations use `{pageIndex, rects}` or `paths` for ink.
  - Selector types defined in `selector.ts`: `FragmentSelector`, `CssSelector`, `TextQuoteSelector` and `TextPositionSelector`.
  - The EPUB view and snapshot view do not use a `TextQuoteSelector` with fuzzy fallback when they save annotations.
  - Sources: [zotero/reader src/dom/epub/epub-view.ts](https://github.com/zotero/reader/blob/master/src/dom/epub/epub-view.ts); [src/dom/snapshot/snapshot-view.ts](https://github.com/zotero/reader/blob/master/src/dom/snapshot/snapshot-view.ts); [src/dom/common/lib/selector.ts](https://github.com/zotero/reader/blob/master/src/dom/common/lib/selector.ts)

**Readest**
- `BookNote` fields:
  - `cfi` ("Canonicalized CFI"), `xpointer0` and `xpointer1` (KOReader-compatible), `page`, `text`, `style`, `color` and `note`;
  - `global`, which applies the annotation "to every occurrence of `text` within the same section";
  - ink strokes pinned to `cfi`;
  - `bookHash` and `metaHash`.
  - `useNotesSync` lazily computes the missing xpointers from the CFI (`getXPointerFromCFI`), or the CFI from xpointers, for each note.
  - Sources: [apps/readest-app/src/types/book.ts L210+](https://github.com/readest/readest/blob/main/apps/readest-app/src/types/book.ts); [app/reader/hooks/useNotesSync.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/app/reader/hooks/useNotesSync.ts)

### Inferences
- Grimoire's prefix/exact/suffix plus fuzzy matching already matches the Hypothesis core. What it likely lacks:
  - **Position hint as a tie-breaker.** Store a character offset per chapter (a `TextPositionSelector` equivalent) and pass it as `hint`. Hypothesis uses posWeight 2 out of 92, plus page ordering by distance.
  - **Cheap exact-path first.** Try the stored offset or CFI, and accept it only if the text under it equals `exact`. That skips fuzzy search for almost every highlight on unchanged books.
  - **Bounded error budget.** Use `maxErrors = min(256, len/2)` and the 32-character context length as tested defaults.
  - **Whitespace-insensitive matching for PDFs,** with offsets translated back.
  - **Section scoping.** Readium scopes to a `cssSelector` root; Grimoire can scope the search to the stored chapter `href` first and widen to the whole book only on failure.
  - **Session cache** of resolved anchors per (quote, hint).
- Also record an `anchorStatus` and an `anchoredAt` book hash, so an orphan list can tell "book changed" apart from "match failed". Offer re-attach: select new text and assign it to the orphan. Hypothesis does not offer this; it is an improvement to make.
- Hypothesis has no minimum score. Grimoire could show the fuzzy-match score, which is a confidence signal, and route low-score matches, e.g. below about 0.75, to a "needs review" state instead of silently re-anchoring. This is a design suggestion, not taken from any of these sources.

### Gaps
- I did not read the `approx-string-match` source itself; the algorithm attribution (Myers) comes from Hypothesis's own comments and the library's description in the code.
- I did not inspect Readest's handling of a CFI that fails to resolve after a book update, beyond the xpointer/CFI conversion and the `isMalformedLocationCfi` guard.
- Zotero's PDF re-anchoring when a PDF file is replaced was not examined. Positions are page and rectangle coordinates, so they will not move with changed content.

## Storage: sidecar files versus database, and backward compatibility

### Takeaway
KOReader is the reference sidecar design: one Lua table per book in `book.sdr/metadata.<ext>.lua`, with a `.old` backup and three location modes (next to the book, central dir, or by partial-MD5 hash). Zotero keeps annotations as rows in SQLite (`itemAnnotations`). Readest is moving to field-level CRDT "replica" rows. Logseq has shifted its source of truth from Markdown files to a DB, and Markdown is now a derived mirror.

### Cited Findings
**KOReader**
- Sidecar location: `DocSettings:getSidecarDir` returns `<book>.sdr` next to the document ("doc"), in a central docsettings dir ("dir"), or under a hash dir keyed by `util.partialMD5` ("hash"). Every candidate location and its `.old` backup are checked, and the primary file always wins over its backup. — [frontend/docsettings.lua](https://github.com/koreader/koreader/blob/master/frontend/docsettings.lua)
- Write path: `flush` serialises with `dump()`, then calls `LuaSettings:backup(sidecar_file)`, which writes "*.old", and `purge` removes stale candidates in other locations. — [docsettings.lua ~L330-420](https://github.com/koreader/koreader/blob/master/frontend/docsettings.lua)
- partialMD5: it hashes 1 KiB samples at offsets `1024 << (2*i)` for i = -1..10, i.e. 256 B, 1 KiB, 4 KiB, 16 KiB … 1 GiB. It is fast and stable for identical files, but differs if the bytes change. — [frontend/util.lua util.partialMD5 ~L1094](https://github.com/koreader/koreader/blob/master/frontend/util.lua)
- Backward compatibility:
  - The old `highlight` and `bookmarks` tables are migrated once to a unified `annotations` list (`migrateToAnnotations`).
  - Formats from incompatible engines (crengine stores the page as a string XPointer, mupdf as a number) are parked under `annotations_paging` or `annotations_rolling` and swapped back when the book is opened with the other engine.
  - An `annotations_externally_modified` flag lets the external tool KOHighlights request a re-sort and re-update.
  - Source: [readerannotation.lua onReadSettings L113-158](https://github.com/koreader/koreader/blob/master/frontend/apps/reader/modules/readerannotation.lua)
- Cross-device annotation import: `importAnnotations` reads an exported annotations file. It skips a file from the same `device_id` and rejects an incompatible paging type. It then merges, deduplicating by `(drawer presence, page, pos1)` for reflowable books or by x/y coordinates for PDF. — [readerannotation.lua L280-310](https://github.com/koreader/koreader/blob/master/frontend/apps/reader/modules/readerannotation.lua)

**Zotero**
- Table definition:
  `itemAnnotations(itemID PK, parentItemID → itemAttachments, type INT, authorName, text, textNormalized, comment, commentNormalized, color, pageLabel, sortIndex TEXT NOT NULL, position TEXT NOT NULL, isExternal INT)`
  - `position` is JSON: a selector or rectangles.
  - `isExternal` marks annotations read from the PDF file itself.
  - Source: [resource/schema/userdata.sql L229-246](https://github.com/zotero/zotero/blob/main/resource/schema/userdata.sql)
- The sort key `sortIndex` is computed per view (`_getSortIndex` in epub-view.ts). — [epub-view.ts](https://github.com/zotero/reader/blob/master/src/dom/epub/epub-view.ts)

**Readest**
- Replica model: `ReplicaRow { kind, replica_id, fields_jsonb: Record<field, {v, t: Hlc, s: deviceId}>, manifest_jsonb {files[{filename, byteSize, partialMd5, sha256?}], schemaVersion}, deleted_at_ts, reincarnation, updated_at_ts, schema_version }`. — [src/types/replica.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/types/replica.ts)
- Migration from the legacy sync lives in `services/sync/migrateLegacy.ts`. I saw the file in the directory listing but did not read it. — [services/sync/](https://github.com/readest/readest/tree/main/apps/readest-app/src/services/sync)

**Logseq**
- File graphs used Markdown with a block property `id:: <uuid>` that makes a block referenceable as `((uuid))`.
  - The parser strips the `id::` line from content (`block.cljs`).
  - `fix-block-id-if-duplicated!` gives a new UUID when the same id appears in another page or twice in a file, which happens with copy/paste or sync duplicates.
  - Sources: [deps/graph-parser/src/logseq/graph_parser/block.cljs ~L770-790](https://github.com/logseq/logseq/blob/master/deps/graph-parser/src/logseq/graph_parser/block.cljs); [docs/logseq-markdown-syntax.md](https://github.com/logseq/logseq/blob/master/docs/logseq-markdown-syntax.md)
- PDF highlights: they were kept in `assets/<key>.edn`, with blocks on an `hls__…` page carrying `ls-type:: annotation`, `hl-page`, `hl-color`, `hl-type` (area) and `hl-stamp`. The file-to-DB exporter maps these properties into `:logseq.property.pdf/*`. — [src/main/frontend/extensions/pdf/assets.cljs](https://github.com/logseq/logseq/blob/master/src/main/frontend/extensions/pdf/assets.cljs); [graph_parser/exporter.cljs ~L814-832](https://github.com/logseq/logseq/blob/master/deps/graph-parser/src/logseq/graph_parser/exporter.cljs)
- Current direction: ADR 0016 (2026-05-05). "Logseq DB graphs do not expose one editable Markdown file per page." An Electron-only "Markdown Mirror" writes `mirror/markdown/{journals,pages}/*.md` as derived output. "The DB remains the source of truth", and mirror files are ignored by import and watchers so they never feed back. — [docs/adr/0016-markdown-mirror.md](https://github.com/logseq/logseq/blob/master/docs/adr/0016-markdown-mirror.md)

### Inferences
- For a file-based iPad app, KOReader's pattern fits iCloud Drive well: one small sidecar per book, written atomically with a `.old` backup, with a format version key and named migrations. Two KOReader ideas transfer directly:
  1. Keep the unreadable or legacy payload under a side key instead of dropping it (as with `annotations_paging`).
  2. Key sidecars by content hash as an option, so annotations follow a renamed or moved book.
- Logseq's move from files to a DB shows that Markdown as the source of truth makes sync and block identity hard: duplicate IDs needed explicit repair. Grimoire should keep its own structured JSON sidecar as canonical, and treat Markdown and Obsidian output as an export or mirror that is never read back, as ADR 0016 does.
- Add `schemaVersion` to every sidecar and export, as Readest's `Manifest` and `ReplicaRow` do. Also store the book fingerprint the anchors were computed against.

### Gaps
- KOReader's exact `.sdr` file naming per extension (`metadata.epub.lua`) is inferred from `getSidecarFilename` returning `"metadata." .. suffix .. ".lua"`. I did not test it against real files.
- I did not inspect Zotero's DB schema-upgrade mechanism (`schema.js`).

## Export: formats and deep-link metadata

### Takeaway
Export formats differ by app. KOReader ships the widest set of targets. Hypothesis exports JSON, CSV, HTML and text. Zotero routes annotations into rich notes that carry structured `data-annotation` JSON and citation links, and from there to Markdown. Readest has a configurable Markdown exporter with custom templates and HTTPS or custom-scheme links per annotation. Deep links are consistently scheme://book-or-item-key plus an annotation ID and/or a location (page or CFI).

### Cited Findings
**KOReader exporter.koplugin**
- Targets: html, joplin, json, markdown, my_clippings (Kindle format), nextcloud, readwise, text and xmnote. — [plugins/exporter.koplugin/target/](https://github.com/koreader/koreader/tree/master/plugins/exporter.koplugin/target)
- Markdown layout: `# title`, `##### author`, `## chapter`, then `### Page N @ date` for each highlight. Each highlight style (drawer) can be given a custom Markdown formatter. — [template/md.lua](https://github.com/koreader/koreader/blob/master/plugins/exporter.koplugin/template/md.lua); [target/markdown.lua](https://github.com/koreader/koreader/blob/master/plugins/exporter.koplugin/target/markdown.lua)
- JSON contains `title`, `author`, `entries`, `number_of_pages`, `created_on` and an optional full-file `md5sum` (setting `bookChecksum`). — [target/json.lua](https://github.com/koreader/koreader/blob/master/plugins/exporter.koplugin/target/json.lua)
- The Readwise target posts to `https://readwise.io/api/v2/highlights` with `location = page` and `location_type = "order"`. — [target/readwise.lua](https://github.com/koreader/koreader/blob/master/plugins/exporter.koplugin/target/readwise.lua)

**Hypothesis**
- Exports JSON (`export_date`, `export_userid`, `client_version` and the annotations), plain text ("Quote:", "Page:"), CSV (columns include "Created at", "Page" and "Quote/description") and HTML. — [src/sidebar/services/annotations-exporter.tsx](https://github.com/hypothesis/client/blob/main/src/sidebar/services/annotations-exporter.tsx)

**Zotero**
- Annotation-to-note: each highlight becomes `<span class="highlight" data-annotation="{attachmentURI, annotationKey, color, pageLabel, position}">` plus a citation with item URIs. Images are embedded as `data-attachment-key`. — [chrome/content/zotero/xpcom/editorInstance.js ~L1740-1830](https://github.com/zotero/zotero/blob/main/chrome/content/zotero/xpcom/editorInstance.js)
- Markdown: notes become Markdown through the built-in "Note Markdown" translator (`TRANSLATOR_ID_NOTE_MARKDOWN`, used by Quick Copy). — [utilities_internal.js ~L3607](https://github.com/zotero/zotero/blob/main/chrome/content/zotero/xpcom/utilities_internal.js)
- Deep links:
  - `zotero://open-pdf/library/items/<KEY>?page=N&annotation=<annotationKey>`, or `/groups/<id>/items/<KEY>`.
  - `cfi=` becomes a `FragmentSelector` with `conformsTo: http://www.idpf.org/epub/linking/cfi/epub-cfi.html`, and `sel=` becomes a `CssSelector`.
  - Source: [chrome/content/zotero/ZoteroProtocolHandler.mjs L775-871](https://github.com/zotero/zotero/blob/main/chrome/content/zotero/ZoteroProtocolHandler.mjs)

**Readest**
- `DEFAULT_NOTE_EXPORT_CONFIG` toggles:
  - title, author, date, cover image, chapter titles, quotes, context, notes, page number and timestamp;
  - `linkType` app or web;
  - `useCustomTemplate` / `customTemplate`;
  - `exportFormat: 'markdown'`;
  - `excludedColors` and `excludedStyles`.
  - Source: [services/constants.ts L631](https://github.com/readest/readest/blob/main/apps/readest-app/src/services/constants.ts)
- Deep links take the form `readest://book/{bookHash}/annotation/{noteId}?cfi=…` or `https://web.readest.com/o/book/{hash}/annotation/{id}?cfi=…`. Markdown export uses the HTTPS form, and the legacy flat form `annotation/{hash}/{id}` is still parsed. — [utils/deeplink.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/utils/deeplink.ts)

### Inferences
- Deep links:
  - Grimoire's `grimoire://book/<id>?loc=` should add `&annotation=<uuid>`, as Zotero and Readest do. Opening by annotation ID survives re-anchoring and can fall back to `loc`.
  - Use the content hash, not a local DB id, as `<id>` so links work on other devices once sync exists.
  - Keep a parser for every older link form; Readest still parses its legacy layout.
- Formats worth adding:
  - Kindle "My Clippings" text, an interchange format many tools ingest;
  - a KOReader-compatible JSON, or reading KOReader `.sdr` files, for import;
  - per-colour and per-style filters, and a user template (Readest);
  - `md5sum` or hash in the JSON export (KOReader) for matching on re-import.
- W3C JSON: emit `TextPositionSelector` alongside `TextQuoteSelector`, and a `FragmentSelector` (CFI) with `conformsTo`, so Zotero, Readium and Hypothesis tooling can consume it.

### Gaps
- I did not read the Note Markdown translator source; it lives in the separate zotero/translators repo. Better BibTeX was not examined; it is optional.
- I did not find a W3C Web Annotation JSON-LD export in Hypothesis's client exporter. Its JSON is the internal API shape.

## Sync and conflicts (Joplin, Readest, KOReader kosync, Zotero), including position sync without yanking

### Takeaway
- **Joplin:** per-item last-sync-time comparison. Non-note conflicts take the remote version. Note conflicts copy the local note into a "Conflicts" folder; the current `dev` branch also tries a three-way auto-merge first. Deletions use a `deleted_items` tombstone table.
- **Zotero:** three-way field diff. Non-item objects auto-merge; items with clashing changes go to a conflict-resolution window. Deletions use a `syncDeleteLog`.
- **Readest:** per-field last-writer-wins with hybrid logical clocks, tombstones and reincarnation tokens.
- **kosync:** stores one progress record per document hash, timestamped by the server. The client decides "forward" or "backward" against its own last page turn and applies the user's per-direction policy (silent, prompt or disable), which is the main anti-yank device.

### Cited Findings
**Joplin**
- Conflict detection: `remoteContent.updated_time > local.sync_time` while the local copy has changes. Clock-skew guards flag `local.updated_time` more than a day in the future. — [packages/lib/Synchronizer.ts ~L862-945](https://github.com/laurent22/joplin/blob/dev/packages/lib/Synchronizer.ts)
- `handleConflictAction` decides as follows:
  - `ItemConflict` (folders, tags and the like): the remote version wins, being "the version that was synced first". If the remote was deleted, the local item is deleted with `deleteChildren: false` "to avoid massive data loss".
  - `NoteConflict`: `Note.mustHandleConflict` checks whether title or body differ, or whether the note is encrypted. If not, the remote is taken silently (e.g. `todo_completed` only).
  - If auto-merge is enabled and neither side is encrypted or locked, it runs `autoMergeNote(base, local, remote)`. The base is `Note.syncBaseContent` (stored `base_title` and `base_body`). A full merge is saved with `updated_time = max(now, remote+1)`.
  - Otherwise `Note.createConflictNote` copies the local note into the Conflicts folder (`is_conflict`) and takes the remote.
  - `ResourceConflict` produces a conflict resource note.
  - Source: [services/synchronizer/utils/handleConflictAction.ts](https://github.com/laurent22/joplin/blob/dev/packages/lib/services/synchronizer/utils/handleConflictAction.ts); [models/Note.ts mustHandleConflict ~L1255](https://github.com/laurent22/joplin/blob/dev/packages/lib/models/Note.ts)
- Caveat: auto-merge and note locks are on the `dev` branch as of 2026-12-17 (tests `Synchronizer.autoMerge.test.ts`, `Synchronizer.noteLock.test.ts`). They may not be in a stable release. — [services/synchronizer/](https://github.com/laurent22/joplin/tree/dev/packages/lib/services/synchronizer)
- Tombstones: `BaseItem.delete` inserts `deleted_items(item_type, item_id, deleted_time, sync_target)` for each sync target. `syncDeleteStep` uploads the deletions, in batches if supported. — [models/BaseItem.ts ~L341-370](https://github.com/laurent22/joplin/blob/dev/packages/lib/models/BaseItem.ts); [utils/syncDeleteStep.ts](https://github.com/laurent22/joplin/blob/dev/packages/lib/services/synchronizer/utils/syncDeleteStep.ts)
- E2EE:
  - Each item is wrapped in a header "JED01" ("JLD" for note locks), followed by metadata and encrypted chunks.
  - Legacy methods use SJCL AES with PBKDF2 `iter: 1000`.
  - The new native methods use AES-256-GCM with PBKDF2 at 220,000 iterations ("2024-08 … as suggested by OWASP").
  - Notes are compared for conflicts only after in-memory decryption (`decryptNoteInMemory`).
  - Source: [services/e2ee/EncryptionService.ts L418-548, L846-869](https://github.com/laurent22/joplin/blob/dev/packages/lib/services/e2ee/EncryptionService.ts)

**Zotero**
- `_reconcileChanges(objectType, originalJSON, currentJSON, newJSON)` diffs the cached last-synced JSON against local and against remote (`DataObjectUtilities.diff`). Non-clashing changes on different fields auto-merge. Tag and collection membership changes are merged as set operations. `isAutoMergeType = objectType != 'item'`: items with clashing changes go to `showConflictResolutionWindow`. Conflicts are sorted by `dateDeleted || dateModified`. — [xpcom/sync/syncLocal.js L1944+, L1636-1649, L1780](https://github.com/zotero/zotero/blob/main/chrome/content/zotero/xpcom/sync/syncLocal.js)
- Deletion tombstones live in `syncDeleteLog(libraryID, syncObjectTypeID, key, dateDeleted)`. — [syncLocal.js ~L2246-2285](https://github.com/zotero/zotero/blob/main/chrome/content/zotero/xpcom/sync/syncLocal.js)

**Readest**
- Hybrid logical clocks: `hlcPack` gives `${physicalMs 13-hex}-${counter 8-hex}-${deviceId}`, so string comparison equals temporal order. `HlcGenerator.next()` and `observe(remote)` follow the standard HLC rules. — [src/libs/crdt.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/libs/crdt.ts)
- Merge rules:
  - `mergeFields` is per-field LWW: higher HLC wins, and ties go to the higher `deviceId`.
  - `deleted_at_ts = hlcMax(local, remote)` is the tombstone.
  - `withReincarnation(row, token)` clears the deletion and fields to resurrect an ID. A reincarnation survives only if its HLC is newer than `deleted_at_ts`.
  - Payloads can be `CipherEnvelope {c, i, s, alg, h}` (AES-GCM; `replicaCryptoMiddleware.ts`).
  - Pushes are batched at `MAX_PUSH_BATCH = 100`.
  - Sources: [crdt.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/libs/crdt.ts); [types/replica.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/types/replica.ts); [services/sync/replicaCryptoMiddleware.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/services/sync/replicaCryptoMiddleware.ts)
- Legacy and REST sync: `pullChanges(since)` returns records with `updated_at` and `deleted_at`. Notes sync every `SYNC_NOTES_INTERVAL_SEC = 5`, progress every `SYNC_PROGRESS_INTERVAL_SEC = 3`. A note is pushed when `lastSyncedAtNotes < note.updatedAt || < note.deletedAt`. — [libs/sync.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/libs/sync.ts); [useNotesSync.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/app/reader/hooks/useNotesSync.ts); [services/constants.ts L1089-1090](https://github.com/readest/readest/blob/main/apps/readest-app/src/services/constants.ts)
- Avoiding unwanted jumps in progress sync (`applyRemoteProgress`):
  - A position from a different file with the same metadata (a "sibling" `bookHash`) may contribute only its reading *fraction*, and only forward. Its CFI "can silently mis-resolve to a section start" (#5859).
  - Such a sibling must be newer than both the local and the cloud saves to move the reader (#7092).
  - Malformed CFIs are discarded.
  - The app shows a "Reading Progress Synced" hint and flushes debounced pushes on teardown (#4532).
  - Source: [app/reader/hooks/useProgressSync.ts ~L340-420](https://github.com/readest/readest/blob/main/apps/readest-app/src/app/reader/hooks/useProgressSync.ts)
- Readest also implements kosync, Readwise, Obsidian, Notion, Hardcover and other integrations (`useKOSync.ts`, `KOSyncClient.ts`). — [app/reader/hooks/](https://github.com/readest/readest/tree/main/apps/readest-app/src/app/reader/hooks)

**KOReader kosync**
- API:
  - `PUT /syncs/progress` with `{document, progress, percentage, device, device_id, metadata?}`;
  - `GET /syncs/progress/:document`;
  - `POST /users/create` and `GET /users/auth`.
  - `document` is the partial MD5 of the file, or an MD5 of the filename if `checksum_method = FILENAME`.
  - `progress` is an XPointer, or a page number for paged formats.
  - Source: [plugins/kosync.koplugin/api.json](https://github.com/koreader/koreader/blob/master/plugins/kosync.koplugin/api.json); [main.lua ~L673-705](https://github.com/koreader/koreader/blob/master/plugins/kosync.koplugin/main.lua)
- Server: it stores percentage, progress, device, device_id and `timestamp = os.time()` (server clock) in Redis. It keeps only the last write. — [koreader-sync-server app/controllers/1/syncs_controller.lua L260-287](https://github.com/koreader/koreader-sync-server/blob/master/app/controllers/1/syncs_controller.lua)
- Client decision (`KOSync:getProgress`):
  1. Ignore the record if it came from the same `device_id`, or if the percentage or progress is equal.
  2. An interactive pull always jumps.
  3. Otherwise compute `self_older = body.timestamp > self.last_page_turn_timestamp`, or fall back to comparing percentages on old servers.
  4. Apply `sync_forward` (default PROMPT: "Sync to latest location %1% from device '%2'?") or `sync_backward` (default DISABLE), each settable to SILENT, PROMPT or DISABLE.
  - Pushes and pulls are debounced at 25 s (`API_CALL_DEBOUNCE_DELAY`). Pushes happen every N page turns, on suspend and on close; offline pushes are queued (`KOSyncQueue.lua`).
  - Source: [main.lua L52, L720-960](https://github.com/koreader/koreader/blob/master/plugins/kosync.koplugin/main.lua)
- Annotations are not synced by kosync; it handles progress only. Annotation exchange goes through the export/import file (`importAnnotations`) or external tools. — [readerannotation.lua](https://github.com/koreader/koreader/blob/master/frontend/apps/reader/modules/readerannotation.lua)

**Logseq**
- DB sync with op-driven client rebase (ADR 0010) and optional graph encryption (ADR 0003). — [docs/adr/](https://github.com/logseq/logseq/tree/master/docs/adr)

### Inferences
- For iCloud with per-book sidecar files, Grimoire will face Joplin-style file conflicts, because iCloud produces conflicting file versions (`NSFileVersion`). Recommended design, combining Readest and Joplin:
  - make each annotation a record with a UUID, an HLC `updatedAt` and a `deletedAt` tombstone;
  - merge sidecars per record and per field (LWW by HLC, ties by deviceId) when NSFileVersion conflicts appear;
  - for note text edited on both devices, keep both versions, either as a conflict copy or with a three-way merge against a stored base, as Joplin does, instead of LWW.
  - Never hard-delete: keep tombstones for at least a retention window.
- Position sync: adopt KOReader's model:
  - compare the remote timestamp with the local *last page-turn* time, not the last save time;
  - offer a separate policy for forward and backward (default: prompt forward, ignore backward);
  - never jump in the middle of a reading session; apply on open or resume, and show a non-modal "Jump to 47% (iPhone)?" banner;
  - only trust a remote locator for the exact same content hash, as Readest does; for a different file, use only the fraction and only forward.
- Wall-clock LWW, as in kosync and Joplin, is vulnerable to clock skew. Joplin guards against future timestamps; an HLC avoids the problem.

### Gaps
- I did not read Readest's server-side merge (`replicaSyncServer.ts`) or the legacy `deleted_at` resolution on the server.
- I did not verify which Joplin release first ships auto-merge.
- The details of Zotero's file-attachment sync conflicts (`mtime` and `md5` fields ignored in reconcile) were not explored.

## Backups, "export everything", and duplicate detection

### Takeaway
- **Backups:** Zotero does automatic rolling SQLite backups. KOReader keeps a `.old` copy of every sidecar. Logseq writes a Markdown mirror.
- **Duplicates:** two families. Content fingerprints (KOReader and Readest partialMD5, Readest metaHash) or bibliographic fuzzy matching (Zotero: ISBN, DOI, then normalised title with year and creator checks).

### Cited Findings
- **Zotero backups:** `backUpDatabase` writes `zotero.sqlite.bak` and numbered `.bak` files. Prefs are `backup.numBackups = 2` (capped at 24; 0 disables) and `backup.interval = 1440` minutes. — [xpcom/db.js ~L1273-1300](https://github.com/zotero/zotero/blob/main/chrome/content/zotero/xpcom/db.js); [defaults/preferences/zotero.js L69-70](https://github.com/zotero/zotero/blob/main/defaults/preferences/zotero.js)
- **KOReader backups:** each sidecar write keeps a `.old` backup, and the primary wins when both exist. — [docsettings.lua](https://github.com/koreader/koreader/blob/master/frontend/docsettings.lua)
- **Logseq mirror:** Markdown Mirror serves as a human-readable, always-current export of a DB graph. — [ADR 0016](https://github.com/logseq/logseq/blob/master/docs/adr/0016-markdown-mirror.md)
- **Zotero duplicates** (`duplicates.js`):
  - `normalizeString` removes diacritics, turns punctuation and whitespace into a space, trims and lowercases.
  - Books match by ISBN, cleaned and canonicalised to ISBN-13 so ISBN-10 and ISBN-13 match. Articles match by DOI, case-insensitive.
  - Otherwise titles are normalised and sorted. A pair is rejected if both years exist and differ by more than 1, or if creators mismatch (normalised last name plus first initial).
  - Duplicate sets are kept in a `DisjointSetForest`.
  - Source: [chrome/content/zotero/xpcom/duplicates.js L105-380](https://github.com/zotero/zotero/blob/main/chrome/content/zotero/xpcom/duplicates.js)
- **Readest fingerprints:**
  - Readest reimplements KOReader's partialMD5 exactly (`partialMD5Ranges`), so `bookHash` is compatible with kosync.
  - It also uses a `metaHash` to group re-packaged copies of the same book from OPDS re-downloads ("mint a NEW book_hash for a re-packaged-but-identical file").
  - Manifest files carry `partialMd5` and an optional full `sha256`.
  - Sources: [src/utils/md5.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/utils/md5.ts); [useProgressSync.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/app/reader/hooks/useProgressSync.ts); [types/replica.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/types/replica.ts)

### Inferences
Grimoire improvements:
- **Two-level identity.** Use a byte hash for "same file" and a metadata hash for "same work", as Readest does with `bookHash` and `metaHash`. Use the second to carry annotations across re-downloads, re-anchoring them by quote.
- **kosync compatibility.** Compute KOReader's partialMD5 alongside Grimoire's own hash. That enables kosync and Readest compatibility at no cost.
- **Near-title matching.** Use Zotero's tested rules: ISBN-13 canonicalisation, the normalisation regex, year within ±1, and a check on the first author's last name and first initial.
- **Backups.** Before iCloud ships, add Zotero-style rolling automatic backups: N zipped snapshots of all sidecars at a set interval, written to the app's Documents folder so they appear in the Files app. Add an "Export everything" zip that holds W3C JSON for every book plus a manifest with `schemaVersion`, the hashes and the app version (the Hypothesis JSON header pattern).

### Gaps
- I did not find an "export everything" action in KOReader core beyond exporter.koplugin's "export all books" option. That option likely exists, but I did not verify it in the code.
- No duplicate-book detection by fuzzy title was found in KOReader or Readest; they rely on hashes, which I observed but did not search for exhaustively.
