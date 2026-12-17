# How open-source readers render, paginate and reflow books (KOReader, crengine, k2pdfopt, foliate-js, Readest, Readium Swift), compared with Grimoire

Method: shallow clones in `/tmp/claude-0/s/786964160018/scratchpad/oss` (code was read, never run). Pinned commits used for the links below:
koreader `272019249e` (16 Dec 2026), koreader/crengine `5c7c6e0269`, koreader/koreader-base `0e412aad61`, koreader/libk2pdfopt (master, pinned by koreader-base at `64aa9ccfcd`), johnfactotum/foliate-js `78914aef44`, readest/readest `7493ece12a`, readest/foliate-js (Readest's fork, a submodule) `c97b32045b`, readium/swift-toolkit `56821b0e04`. Grimoire was read at `/home/user/NoteDrawer/Grimoire.swiftpm/Sources`. I did not clone Thorium or Foliate (GTK). Thorium is listed under Gaps.

Short names used in links:
- KO = https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20
- CRE = https://github.com/koreader/crengine/blob/5c7c6e026938a4bc87d0b54bceeee47363e75bbe
- KOB = https://github.com/koreader/koreader-base/blob/0e412aad618af58e258d76b1abd160af6a5b58bf
- K2 = https://github.com/koreader/libk2pdfopt/blob/master
- FJ = https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1
- RFJ = https://github.com/readest/foliate-js/blob/c97b32045b9c7b172c1b123214fda4727a9e4144
- RD = https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src
- RS = https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559

---

## 1. EPUB pagination, stable page numbers, page lists and progress

### Takeaway
The web-based readers (foliate-js/Readest, Readium) paginate with CSS multi-column layout in a WebView. KOReader's crengine is a native layout engine with its own page splitter. Nobody makes screen pages stable across font changes. Instead each reader pairs screen pages with a font-independent number: publisher page-list labels when the EPUB has them, otherwise a synthetic number per N characters or bytes (KOReader 1500 chars, foliate/Readest 1500 bytes, Readium 1024 bytes, which is the Adobe RMSDK convention).

### Cited Findings
**foliate-js (also the engine Readest uses)**
- Each spine section is loaded into an iframe. `columnize()` sets `column-width`, `column-gap`, `column-fill: auto`, a fixed `height`, `overflow: hidden` and `overflow-wrap: break-word` on the `<html>` element with `!important`, and adds `-webkit-line-box-contain: block glyphs replaced` to "fix glyph clipping in WebKit" — [FJ paginator.js L309-339](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L309-L339)
- `expand()` measures the content range's bounding rect, computes `pageCount = ceil(contentSize / pageSize)`, and resizes the iframe to `pageCount × size`, plus one blank page of padding on each side (`expandedSize + size*2`). Paging is then just `scrollLeft = page × size` on the container — [FJ paginator.js L362-410](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L362-L410)
- Images get `max-height: height - 2*margin`, `object-fit: contain` and `break-inside: avoid` so that a figure never splits across columns — [FJ paginator.js setImageSize](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L340-L361)
- Book CSS is rewritten at load. `-epub-` prefixes are dropped, `vw`/`vh` become px, and `page-break-*` becomes `column-break-*` "because page-break is unsupported in columns" — [FJ paginator.js open()](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L645-L665)
- The column count is `min(maxColumnCount, ceil(size / maxInlineSize))`, with `--_max-inline-size: 720px` and up to 2 columns, so line length is capped at 720 CSS px and wide screens get a two-page spread. There is a derivation in the code that makes the outer margin equal the inner gap (`gap = -g/(g-1) × size`) — [FJ paginator.js L686-752](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L686-L752)
- Position is held as a DOM Range anchor, not a page index. After a relayout (resize, font load) `onExpand` calls `#scrollToAnchor(this.#anchor)`, which finds the first non-zero client rect of that range and scrolls to its column. A comment covers the hyphen edge case: "when the start of the range is immediately after a hyphen in the previous column, there is an extra zero width rect" — [FJ paginator.js L918-940](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L918-L940)
- The visible range is found by binary search over text-node offsets (`bisectNode`) against the page's rect — [FJ paginator.js L60-75](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L60-L75)
- Progress: `SectionProgress` weights each linear spine item by its byte `size`. `fraction = (bytesBefore + fractionInSection × sectionSize) / total`. A "location" is 1500 bytes and the time unit is 1600 bytes (`new SectionProgress(book.sections, 1500, 1600)`). It returns `location.current/next/total` and `time.section/total`, the remaining bytes divided by 1600. `getSection(fraction)` is the inverse, used for slider jumps — [FJ progress.js](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/progress.js), [FJ view.js L242](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/view.js#L242)
- Real page lists: `parseNav` reads `<nav epub:type="page-list">`, with an NCX `pageList/pageTarget` fallback. A second `TOCProgress` instance (`#pageProgress`) is built over `book.pageList` and maps the current Range to the nearest preceding page-list target with `range.comparePoint(el, 0)`. Every relocate event carries `pageItem` — [FJ epub.js L332-367](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/epub.js#L332-L367), [FJ view.js L245-334](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/view.js#L245-L334)
- Saved positions are EPUB CFIs (`epubcfi.js`), which are font-independent — [FJ epubcfi.js](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/epubcfi.js)

**Readest (built on its fork of foliate-js)**
- The "Stable Page Numbers" setting defaults to on (`stablePageNumbers: true`). Its page number is foliate's byte-grid `location` (1500 bytes) and "needs no measurements". Only the opt-out "screen-counted readout samples chapters" — [RD FoliateViewer.tsx L408-428](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/app/reader/components/FoliateViewer.tsx#L408-L428), [RD services/constants.ts L571](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/services/constants.ts#L571)
- Go-to-page looks up an exact href when the user's number matches a page-list label (`findReferencePageHref`). Otherwise it uses `fractionForPage = (page − 0.5)/total`, aiming at the middle of the page "even when the paginator's boundaries shift slightly" — [RD footerbar/pageJump.ts](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/app/reader/components/footerbar/pageJump.ts)
- The fork's paginator has grown to 5,962 lines (upstream: 1,130). It adds `section-chunks.js`, which splits one huge spine item into chunk documents. Each chunk keeps hidden placeholders for the other top-level children "so a CFI taken in a chunk is the section's CFI". The reason given: "pre-paint in a multi-column container walks every sibling once per column" (example: a 20 MB, 85k-element concordance) — [RFJ section-chunks.js](https://github.com/readest/foliate-js/blob/c97b32045b9c7b172c1b123214fda4727a9e4144/section-chunks.js)

**KOReader / crengine (native engine)**
- crengine lays out the whole document as one tall flow, then `LVRendPageContext` and `LVRendPageList` cut it into pages. Every line and block carries split flags (`RN_SPLIT_AUTO/AVOID/ALWAYS`, `RN_SPLIT_DISCARD_AT_START`), which encode CSS `break-*` rules, keep-together and widows/orphans. Footnotes are gathered per page (`page_footnotes`) to show at the page's foot — [CRE lvpagesplitter.cpp L180-600](https://github.com/koreader/crengine/blob/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/crengine/src/lvpagesplitter.cpp#L180-L600)
- Synthetic page map: `ldomDocument::buildSyntheticPageMap(chars_per_synthetic_page)` walks every text node "whether visible or not (as visibility can be changed with styles, and we want this to be stable)". It skips `display:none` elements such as `<style>` so a huge stylesheet doesn't produce pages — [CRE lvtinydom.cpp L23157-23200](https://github.com/koreader/crengine/blob/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/crengine/src/lvtinydom.cpp#L23157)
- KOReader's `ReaderPageMap` defaults to `chars_per_synthetic_page_default = 1500` (citing issue #9020). It prefers the publisher's page map (`hasPageMapDocumentProvided`) unless `pagemap_synthetic_overrides` is set. The chars-per-page value is cached per book so that sync between devices stays consistent. It can show labels in the margin and use them in the footer and go-to — [KO readerpagemap.lua L23-120](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/apps/reader/modules/readerpagemap.lua#L23-L120), [KO credocument.lua L1565-1603](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/credocument.lua#L1565-L1603)
- Positions are XPointers (DOM paths), and progress is the y-offset as a percent of the full rendered height. "Partial rerendering" (on by default, `cre_partial_rerendering`) re-lays out only what changed — [KO readerrolling.lua L70, L260, L357](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/apps/reader/modules/readerrolling.lua#L357)

**Readium Swift**
- Reflowable EPUBs use ReadiumCSS: `column-width: var(--RS__colWidth)` and `column-count: var(--RS__colCount)` on `:root`, with `--USER__colCount` overrides — [RS ReadiumCSS-after.css L34-51, L189-198](https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559/Sources/Navigator/EPUB/Assets/Static/readium-css/ReadiumCSS-after.css)
- The positions list is `ReflowableStrategy.recommended = archiveEntryLength(pageLength: 1024)`. Each resource gets `max(1, ceil(entryLength/1024))` positions, using the zip entry length "whether it is compressed or stored". The comment says "This strategy is used by Adobe RMSDK as well" (readium/architecture#123). A fixed-layout resource gets one position — [RS EPUBPositionsService.swift L31-60](https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559/Sources/Streamer/Parser/EPUB/Services/EPUBPositionsService.swift#L31-L60)

**Grimoire (comparison)**
- `BookPageMap` stores the first `BookPosition` of every page. It is keyed by typography plus page size, and the comment says "The numbers hold until the type, the page size or the book's text changes". Every chapter opens on a fresh page and the cap is 200,000 pages — `Grimoire.swiftpm/Sources/Core/Domain/BookPages.swift` L3-35 (local)

### Inferences
- Grimoire's page numbers change when the font size changes. That is the same weakness the others solve by showing a second, stable number. Cheapest fix: add a stable "location/page" = `floor(cumulativeChars / 1500)`, computed once from `BookBlock` text when the book is imported. It costs nothing at layout time and matches KOReader's default, so numbers line up with KOReader users. Keep the screen page as "page x of y in this layout".
- Import the EPUB `page-list` (nav `epub:type="page-list"` and NCX `pageList`) into `BookPosition` anchors. Show the publisher label when one exists (Readest and KOReader both do). This is what makes citations "p. 123" match the print edition.
- Anchor the current position to a `BookPosition`, never to a page index, and re-derive the page after each relayout (foliate's `#anchor` pattern). Grimoire already has `BookPosition`, so check that the reader re-anchors to the first character on screen rather than to the page number when typography changes.
- A paginator that measures the whole book (Grimoire's whole-book page map) can be lazy, like crengine's partial rerender or Readest's chunks. Lay out only the current chapter plus its neighbors, and fill in the total in the background.

### Gaps
- I did not trace crengine's exact widow/orphan defaults or its CSS `orphans`/`widows` support line by line.
- I did not verify how Readest's fork computes the screen-counted pages (`sampleChapterScreens`).

---

## 2. PDF reflow (KOReader + k2pdfopt) and broken PDF geometry

### Takeaway
KOReader's PDF "reflow" does not reflow text. k2pdfopt renders each page to a bitmap, segments it into columns, rows and words by projecting black pixels, and re-packs the word bitmaps into a new, narrower page. It also keeps a rectmap from each output word box back to source coordinates, for selection and highlights. Column detection, gap thresholds, hyphen detection, and margin- and header-cropping are all geometric and pixel-based, so it never sees PDF text geometry and is immune to NaN or huge text-matrix values. Grimoire's text-line approach is fundamentally different and closer to Calibre's.

### Cited Findings
- Pipeline: `k2pdfopt_reflow_bmp(KOPTContext*)` converts the MuPDF pixmap into a WILLUSBITMAP and inits settings from the KOReader context. It then calls `bmpregion_source_page_add` (the analysis and wrap) and `wrapbmp_flush`, applies gamma, and copies the result into `kctx->dst`. One source page goes in and one tall reflowed bitmap comes out. Output height is at least the screen height "to avoid perf issue in scroll mode" — [K2 lib/koptreflow.c L67-140](https://github.com/koreader/libk2pdfopt/blob/master/lib/koptreflow.c)
- Mapping back: for every `masterinfo->rectmaps` entry it builds two Leptonica box arrays, reflowed (`rboxa`) and native (`nboxa`, scaled by `src_dpi/srcdpiw/zoom` plus the bbox offset). It sorts both in 2-D (`boxaSort2d`) and flattens them for word lookup. KOReader uses this for selection and highlights in reflow mode (`getReflowedTextBoxes`, `reflowToNativePosTransform`) — [K2 lib/koptreflow.c L110-140](https://github.com/koreader/libk2pdfopt/blob/master/lib/koptreflow.c), [KO koptinterface.lua L697, L1416-1436](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/koptinterface.lua#L1416)
- Gap thresholds are in inches of the source page. `gtc_in = .005` for column gaps, `gtr_in = .006` for row gaps and `gtw_in = .0015` for word gaps. A gap counts when the pixel count in a strip is below `(length × gt_in × dpi)` — [K2 k2settings.c L48-50](https://github.com/koreader/libk2pdfopt/blob/master/k2pdfoptlib/k2settings.c#L48-L50), [K2 bmpregion.c L1711, L2027](https://github.com/koreader/libk2pdfopt/blob/master/k2pdfoptlib/bmpregion.c#L1711)
- Columns: `pageregions_find_columns` recurses up to `maxlevels`, depending on `max_columns` (1, 2 or more), through `bmpregion_find_multicolumn_divider`. It then sorts regions with "ragged column edge logic" (`column_offset_max`, `column_row_gap_height_in`, `max_column_gap_inches`) and honors `src_left_to_right` for the reading order. `pageregions_sort` (pbox closeness, alignment) orders the boxes — [K2 k2proc.c L93-122, L300-402](https://github.com/koreader/libk2pdfopt/blob/master/k2pdfoptlib/k2proc.c#L300), [K2 pageregions.c L174-370](https://github.com/koreader/libk2pdfopt/blob/master/k2pdfoptlib/pageregions.c#L174)
- KOReader exposes `max_columns`, `text_wrap` (reflow on/off), `justification`, `line_spacing`, `word_spacing`, `font_size` (the zoom of the word bitmaps), `defect_size` (speck filtering), `detect_indent`, `auto_straighten` (deskew), `page_margin`, `trim_page` (auto, semi-auto or manual crop), `writing_direction`, `doc_language`, `forced_ocr` — [KO frontend/ui/data/koptoptions.lua](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/ui/data/koptoptions.lua)
- Headers and footers: there is no semantic running-head removal. They are dropped by cropping. `trim_page` has auto or semi-auto bbox modes (`getAutoBBox`, `getSemiAutoBBox`) or a manual crop that can apply to odd and even pages, and k2pdfopt has `bmpregion_trim_to_crop_margins` — [KO koptinterface.lua L193-300](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/koptinterface.lua#L193), [K2 bmpregion.c L259](https://github.com/koreader/libk2pdfopt/blob/master/k2pdfoptlib/bmpregion.c#L259)
- Hyphen joining is pixel-based. `wrapbmp_add` calls `bmpregion_hyphen_detect` on each incoming word region. It scans the right edge of the last word for a short dark horizontal stroke within the expected x-height band (`textrow->hyphen.ch/c2/r1/r2`). If the line so far ends in a hyphen it sets `colgap = 0` and runs `wrapbmp_hyphen_erase`, which erases the hyphen pixels and butts the next word fragment against the previous one — [K2 wrapbmp.c L125-140](https://github.com/koreader/libk2pdfopt/blob/master/k2pdfoptlib/wrapbmp.c#L125), [K2 bmpregion.c L877-1060](https://github.com/koreader/libk2pdfopt/blob/master/k2pdfoptlib/bmpregion.c#L877)
- Performance: reflow runs in a pthread in the background (`pthread_create(... k2pdfopt_reflow_bmp ...)`) for the *next* page (`hintReflowedPage`). The context is cached in DocCache under a hash of the page plus the settings — [KO koptinterface.lua L301-345, L624-640](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/koptinterface.lua#L301)
- Grimoire uses text lines instead. Its PDF path drops lines and figures with non-finite or huge geometry (`allSatisfy { $0.isFinite && abs($0) < 1e9 }`). It removes running heads and feet by repetition (top 9% or bottom 9% of the page, a digit-stripped key repeated on ≥ `min(3, max(2, pageCount/2))` pages, or a bare page number), joins hyphens (plain, soft and Unicode), and sorts lines within a page by `y` — `Grimoire.swiftpm/Sources/Core/Domain/ReflowBook.swift` L851-1245 (local)

### Inferences
- Grimoire's semantic approach (real text, reflowable at any font size) is better than k2pdfopt for born-digital PDFs. KOReader's bitmap reflow is the fallback for scanned and odd PDFs, where text extraction is useless.
- Concrete gaps in Grimoire compared with k2pdfopt:
  1. **Column detection.** Lines are ordered by `y` per page, so a two-column paper interleaves its columns. Port k2pdfopt's idea to text lines: build an x-histogram of line spans per page, find a vertical whitespace gutter wider than about 0.005 in × dpi (in PDF points, around 1-2% of page width) spanning most of the body height, then order lines column by column. Recurse for 3+ columns, and use the `src_left_to_right` flag for RTL scripts.
  2. **Region ordering for full-width items.** Full-width headings or figures above two columns should break the column sort (k2pdfopt's recursive regions).
  3. **A rectmap-style mapping** from each reflowed run back to the source PDF quad. Grimoire has `sourcePage`, but word-level quads would allow "show in original" highlighting.
- Geometry robustness: k2pdfopt avoids text geometry altogether. For Grimoire the `isFinite && abs < 1e9` filter is the right defense. Also clamp rotated text: skip lines whose text matrix isn't axis-aligned, or route them to figure/caption. KOReader's `auto_straighten` deskews only bitmaps.

### Gaps
- I did not find explicit NaN or rotated-text handling in KOReader's MuPDF wrapper (`koreader-base/ffi/mupdf.lua`, `wrap-mupdf.c`). A grep for `isnan`/`isfinite` found nothing. MuPDF's `fz_try` is wrapped, so malformed pages raise errors that are caught at the Lua level, but I didn't verify how a single bad glyph box is treated.
- I did not trace k2pdfopt's figure detection (`bmpregion_is_figure`) or its exact threshold for treating a region as an image.

---

## 3. Scanned PDFs and OCR

### Takeaway
KOReader bundles Tesseract 5.5.5 and Leptonica, but uses OCR on demand per word or selection. It does not OCR whole pages into a text layer. Reflow of a scanned page works without OCR, because k2pdfopt is image-based. OCR is used when the user long-presses a word (for dictionary lookup or highlight), when no text layer exists, or when "Forced OCR" is on.

### Cited Findings
- koreader-base vendors Tesseract from `tesseract-ocr/tesseract/archive/refs/tags/5.5.5.tar.gz`, with patches `trim_the_fat.patch`, `simd_kill_switch.patch` and `simd_neon_fix.patch` — [KOB thirdparty/tesseract/CMakeLists.txt](https://github.com/koreader/koreader-base/blob/0e412aad618af58e258d76b1abd160af6a5b58bf/thirdparty/tesseract/CMakeLists.txt)
- KoptInterface defaults are `tessocr_data = <datadir>/data/tessdata`, `ocr_lang = "eng"` and `ocr_type = -1` ("assume a single uniform block of text") — [KO koptinterface.lua L29-31](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/koptinterface.lua#L29-L31)
- `getOCRWord(doc, pageno, wbox)` lazily creates an OCREngine (a KOPTContext) in DocCache. It calls `kc:getTOCRWord("dst", x, y, w, h, tessdata, lang, ocr_type, 0, 1)` on the reflowed bitmap or the native page bitmap, under `pcall`, and caches each recognized word by hash (`rfocrword|…|x|y|w|h`) — [KO koptinterface.lua L880-965](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/koptinterface.lua#L880-L965), [KOB ffi/koptcontext.lua L372](https://github.com/koreader/koreader-base/blob/0e412aad618af58e258d76b1abd160af6a5b58bf/ffi/koptcontext.lua#L372)
- Word boxes on scanned pages come from Leptonica page segmentation ("Get text boxes in reflowed page via optical method. Done by OCR pre-processing in Tesseract and Leptonica"): `getReflowedTextBoxesFromScratch` and `getNativeTextBoxesFromScratch` — [KO koptinterface.lua L763-848](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/koptinterface.lua#L763)
- The "Forced OCR" option means: "Force the use of OCR for text selection, even if the document has a text layer". `doc_language` sets the OCR language — [KO koptoptions.lua L629-652](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/ui/data/koptoptions.lua#L629)
- Readium Swift's PDF navigator is built on Apple PDFKit (`Sources/Navigator/PDF`). I found no OCR in it. Readest renders PDF with pdf.js (it configures `pdfjsLib.GlobalWorkerOptions.workerSrc`) — [RD libs/document.ts L280-295](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/libs/document.ts#L280)

### Inferences
- For Grimoire on iPad, Apple Vision (`VNRecognizeTextRequest`, which returns line quads and confidence) is the obvious counterpart to KOReader's Tesseract, with no binary to ship. Recommended flow: if a PDF page has no text (or near-zero glyphs relative to its image area), run Vision OCR once at import. Feed the recognized lines into the same `PDFTextLine` pipeline (with heads and feet, hyphen joins and the new column sort), and keep the confidence so low-confidence pages can stay as image pages (fixed layout).
- Copy KOReader's per-word OCR cache-by-geometry idea for "look up a word on a scanned page" without OCRing the whole book.

### Gaps
- I did not check whether KOReader can write an OCR text layer back into the PDF. I found no code for it in the files read.

---

## 4. Typography: hyphenation, justification, line length, drop caps, curly quotes

### Takeaway
crengine is the most complete native typesetter. It has TeX-pattern hyphenation with 54 bundled languages, soft-hyphen trust, left and right hyphen-min, justification with bounded extra letter spacing, hanging punctuation, CJK rules, and `::first-letter` / `initial-letter` drop caps. Its line breaker is greedy, not Knuth-Plass. The web readers delegate all of this to WebKit or Blink CSS (`hyphens: auto`, `text-align: justify`) and cap line length (foliate: 720px per column). Readest adds text transformers, for example CJK vertical quote forms.

### Cited Findings
- crengine hyphenation methods are `TexHyph` (pattern dictionaries), `AlgoHyph` (an algorithmic fallback, optionally grapheme-based), `SoftHyphensHyph` (uses only `&shy;`) and `NoHyph`. `HyphMan::setLeftHyphenMin/RightHyphenMin` are bounded by `HYPH_MIN/MAX_HYPHEN_MIN`, and soft hyphens can be trusted first ("TrustSoftHyphens") — [CRE hyphman.cpp L66-120, L217-230, L458-490](https://github.com/koreader/crengine/blob/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/crengine/src/hyphman.cpp#L66)
- 54 `.pattern` files ship in `cr3gui/data/hyph/` (Armenian … Portuguese_BR …) — [CRE cr3gui/data/hyph](https://github.com/koreader/crengine/tree/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/cr3gui/data/hyph)
- Justification in `lvtextfm.cpp`: spaces expand, and when `max_added_letter_spacing_percent > 0` and the line is `LTEXT_ALIGN_WIDTH`, letters can also be spaced, up to `word_font_size × pct / 100` per word. The default is 0% (`MAX_ADDED_LETTER_SPACING_PERCENT`). The last word on a justified line is handled specially. There is a `m_hanging_punctuation` flag, and CJK justified lines get dedicated handling (`m_cjk_prev_line_added_space_div`) — [CRE lvtextfm.cpp L184, L442, L2974-3070](https://github.com/koreader/crengine/blob/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/crengine/src/lvtextfm.cpp#L2974)
- Drop caps: crengine implements `::first-letter`, and the CSS `initial-letter`, with a dedicated "rendering layout bundle" and a "carried initial-letter" exclusion that floats into following lines and cannot escape its block — [CRE lvrend.cpp L3657, L4426, L4743, L6903, L7217-7251](https://github.com/koreader/crengine/blob/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/crengine/src/lvrend.cpp#L3657)
- I found no "Knuth", "optimal" or "greedy" in lvtextfm.cpp. The line breaker fills lines one after another, using libunibreak (vendored in koreader-base) for break opportunities — [KOB thirdparty/libunibreak](https://github.com/koreader/koreader-base/tree/0e412aad618af58e258d76b1abd160af6a5b58bf/thirdparty/libunibreak). Calling it "greedy" is my inference from the code layout, not a documented claim.
- foliate-js forces `overflow-wrap: break-word`, leaves hyphenation to the book's or the user's CSS, and limits line length with `--_max-inline-size: 720px` — [FJ paginator.js L316-325, L469](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L469)
- Readest's text transformers (`punctuation`, `nbsp`, `whitespace`, `warichu`, `simplecc`, `proofread`, …) rewrite the DOM before layout. The punctuation transformer maps curly quotes to vertical forms for vertical CJK, and deliberately does not map corner quotes "so selection round-trips" (#8873) — [RD services/transformers/punctuation.ts](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/services/transformers/punctuation.ts)
- Readium uses ReadiumCSS user settings (`--USER__*` variables for columns, font, hyphens, alignment) — [RS ReadiumCSS-after.css](https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559/Sources/Navigator/EPUB/Assets/Static/readium-css/ReadiumCSS-after.css)
- Grimoire (TextKit) uses `NSParagraphStyle.hyphenationFactor`, switched off for some blocks, and has a `curlyQuotes` toggle that applies `BookTypesetting.curled` (quotes and dashes) at layout time — `Features/Books/BookLayout.swift` L305-450, `Core/Domain/BookReading.swift` L352 (local)

### Inferences
- For a TextKit-based engine, the highest-value additions, in order:
  1. A max measure (line length). Cap the text column at about 66-72 em, as foliate does with 720px and 2 columns, and fall into two columns on landscape iPad. Grimoire has `columns` 1-2, so check it is applied automatically by width.
  2. Language-aware hyphenation. `hyphenationFactor` uses the system hyphenator per `NSLocale`, so set the paragraph's language attribute (`.languageIdentifier` / `kCTLanguageAttributeName`) from the EPUB's `xml:lang`, or Apple will hyphenate non-English books with English rules.
  3. Trust soft hyphens (`&shy;`), as crengine's TrustSoftHyphens does. Keep U+00AD in the text instead of stripping it.
  4. Bounded letter-spacing on justified lines is not available in TextKit 2 directly. Consider `NSParagraphStyle.allowsDefaultTighteningForTruncation`, or skip it.
  5. Drop caps: render the first letter of a chapter's first paragraph as an exclusion path (`NSTextContainer.exclusionPaths`) spanning 2-3 lines. This matches crengine's "initial-letter exclusion" design.
  6. Hanging punctuation is cheap with a small negative head indent for an opening quote.

### Gaps
- I did not confirm KOReader's UI defaults for word spacing or expansion percentages (they live in `frontend/apps/reader/modules/readertypography.lua` / `readerfont.lua`, which I didn't read).

---

## 5. Page turns: animation, Reduce Motion, e-ink

### Takeaway
Readium checks `UIAccessibility.isReduceMotionEnabled` before animating page changes. Readest skips its slide and snap animations when the renderer has the `eink` attribute, and checks `prefers-reduced-motion` for pinch-zoom glide. KOReader has no page-turn animation at all. It is built for e-ink and manages refresh waveforms instead, with a full flashing refresh every 6 page turns by default.

### Cited Findings
- Readium: `let shouldAnimate = options.animated && !UIAccessibility.isReduceMotionEnabled` in `PaginationView` — [RS Toolkit/PaginationView.swift L380](https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559/Sources/Navigator/Toolkit/PaginationView.swift#L380)
- Upstream foliate-js animates only when the `animated` attribute is set: `animate(from, to, 300ms, easeOutQuad)` through requestAnimationFrame, and it jumps straight to the end if `document.hidden` — [FJ paginator.js L18-37, L901](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L901)
- Readest's fork has CSS-transform turn animations (`startCssAnimateScroll`, cubic-bezier(0.25,0.46,0.45,0.94)) and a two-phase `slideTurnAnimation` (exit at cubic-bezier(0.55,0,1,0.45), then enter). A fallback timer fires at `duration + 50ms` in case `transitionend` doesn't. Animation and drag-follow happen only if `hasAttribute('animated') && !hasAttribute('eink')` — [RFJ paginator.js L83-260, L3468-3504](https://github.com/readest/foliate-js/blob/c97b32045b9c7b172c1b123214fda4727a9e4144/paginator.js#L3468)
- Readest also checks `window.matchMedia('(prefers-reduced-motion: reduce)')` (and `eink`) before the pinch-zoom glide, and its TTS dims the per-sentence tint on e-ink ("a translucent fill is a gray smear there") — [RD app/reader/hooks/useIframeEvents.ts L106-111](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/app/reader/hooks/useIframeEvents.ts#L106), [RD services/tts/TTSController.ts L216-218](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/services/tts/TTSController.ts#L216)
- KOReader: `DEFAULT_FULL_REFRESH_COUNT = 6`, with separate `full_refresh_count` and `night_full_refresh_count` settings. Refresh types are `full`, `flashpartial`, `flashui`, `partial`, `ui`, `fast` and `a2`, and partial refreshes "can be promoted to flashing after FULL_REFRESH_COUNT refreshes" — [KO ui/uimanager.lua L17-27, L232, L600](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/ui/uimanager.lua#L17)
- Grimoire's `BookPagedView` supports "slide", "curl" and "none". Sliding pages follow the finger, while curl and instant turns come from a swipe or tap. A grep of `Features/Books` found no `isReduceMotionEnabled` / `accessibilityReduceMotion`, although other Grimoire features (Notebook, Canvas) do check it — `Features/Books/BookPagedView.swift` L41, L205-207, L488 (local)

### Inferences
- Grimoire should copy Readium's one-liner. When Reduce Motion is on, treat "curl" and "slide" as a cross-fade or "none" for programmatic turns (taps, TTS auto-advance, go-to). A finger-tracked slide can stay because it is user-driven, but the snap after release should not spring. This maps directly to the pending "Reduce Motion" backlog item.
- Readest's fallback timer for `transitionend` is worth mirroring: always complete the page-turn state change, even if the animation callback never fires (an interrupted `UIPageViewController` curl is a known source of stuck states).

### Gaps
- I did not check whether Readest maps the OS "Reduce Motion" to its own page-turn animation setting (beyond pinch glide). The page-turn path checks only `animated` and `eink`.

---

## 6. Robustness: malformed EPUBs, broken ZIPs and tests

### Takeaway
All mature readers recover instead of failing. crengine and Readest can open ZIPs with a bad local header or a missing central directory. foliate-js re-parses broken XHTML as HTML. crengine falls back to the spine when the TOC is missing. Readest has a large regression suite, with one test file per malformed-EPUB bug.

### Cited Findings
- crengine's ZIP reader looks for the End-of-Central-Directory record. If it is missing it marks the archive `truncated` and walks the local file headers instead ("alternative truncated method") — [CRE lvstream.cpp L2484-2700](https://github.com/koreader/crengine/blob/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/crengine/src/lvstream.cpp#L2484)
- Readest's `isZip()` accepts `PK\x03` without the fourth byte ("some non-conformant EPUB writers emit … PK\x03\x02"). If the first bytes are corrupted (for example "Baidu Netdisk mangles the leading PK\x03\x04"), `hasEOCD()` scans the last 64 KiB + 22 bytes for `PK\x05\x06` — [RD libs/document.ts L399-430](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/libs/document.ts#L399)
- crengine: `EpubGetRootFilePath` reads `META-INF/container.xml` and requires `media-type == application/oebps-package+xml`, otherwise it returns empty and the open fails. If there is no TOC "fallback to using the spine, as Kobo does" — [CRE epubfmt.cpp L473-493, L1822](https://github.com/koreader/crengine/blob/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/crengine/src/epubfmt.cpp#L473)
- foliate-js throws "Failed to load container file", "No package document defined in container" or "Failed to load package document" when the OPF is missing. Nav parsing is wrapped in try/catch with an NCX fallback, and landmarks fall back to the OPF `<guide>` — [FJ epub.js L947-1019](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/epub.js#L947)
- The Readest fork's XHTML loading: `isBrokenXHTML = doc => doc.querySelector('parsererror')`. It tries a repaired string, and if that also fails it re-parses as `text/html`. OPF XML goes through `sanitizeXMLEntities` first — [RFJ epub.js L27-56, L1498](https://github.com/readest/foliate-js/blob/c97b32045b9c7b172c1b123214fda4727a9e4144/epub.js#L27)
- Readest's regression tests include `foliate-epub-malformed-xhtml`, `foliate-opf-entity-sanitize`, `foliate-epub-encoded-href`, `foliate-epub-media-type-case`, `foliate-epub-undeclared-media`, `foliate-cbz-page-order`, `foliate-paginator-column-gap`, `foliate-fonts-ready-webkit` and `document-loader-epub-case` — [RD __tests__](https://github.com/readest/readest/tree/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/__tests__)
- KOReader has 99 busted unit specs, including `document_spec`, `readerpaging_spec`, `readerrolling_spec`, `koptinterface_spec`, `epubcfi_generation_spec` and `pdf_bench.lua` — [KO spec/unit](https://github.com/koreader/koreader/tree/272019249ece5dcf51942a06a0f4ec833bb4ff20/spec/unit). crengine has script-generated test EPUBs (`make_test_epub.py`, `make_fontface_test_epub.py`) — [CRE tests](https://github.com/koreader/crengine/tree/5c7c6e026938a4bc87d0b54bceeee47363e75bbe/tests)

### Inferences
- A Grimoire importer checklist taken from these:
  1. A ZIP open that tolerates a bad local-header magic and falls back to an EOCD scan, plus a local-header walk if the central directory is gone.
  2. If `container.xml` is missing or wrong, scan the archive for the first `*.opf` (none of the three do this, but it is a cheap extra).
  3. Case-insensitive and percent-decoded href resolution.
  4. Parse XHTML leniently. Grimoire's own `HTMLScanner` tokenizer is already tolerant, which is an advantage over XML parsers.
  5. Use the spine as the TOC when nav and NCX are missing.
  6. Sanitize undeclared entities (`&nbsp;` in XHTML).
- Fuzzing: none of the projects had a fuzz harness in the parts I read. For Grimoire, a swift-testing property test that mutates bytes of fixture EPUBs and PDFs (truncate, flip header bytes, inject NaN into the PDF text-line fixtures) would cover the same bug classes Readest pins one by one.

### Gaps
- I didn't find OSS-Fuzz or libFuzzer targets in any of the cloned repos. Mark this as "not found", which is not the same as confirmed absent across all branches.

---

## 7. Performance: pre-rendering, caching, memory limits

### Takeaway
Every reader pre-renders neighbors. Readium preloads 2 positions back and 6 forward. KOReader's paged mode renders the next page in a background thread (`DHINTCOUNT = 1`), and its cache budget is 40% of free RAM, clamped to 16-512 MB. Readest preloads adjacent sections and chunks giant ones. crengine also keeps a persistent on-disk render cache and re-lays out partially.

### Cited Findings
- Readium `EPUBNavigatorViewController.Configuration` has `preloadPreviousPositionCount = 2` and `preloadNextPositionCount = 6`. `PaginationView.scheduleLoadPages` loads spreads up to those position counts in each direction — [RS EPUBNavigatorViewController.swift L74-122](https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559/Sources/Navigator/EPUB/EPUBNavigatorViewController.swift#L74), [RS PaginationView.swift L238-239](https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559/Sources/Navigator/Toolkit/PaginationView.swift#L238)
- KOReader `DocCache`: `calcCacheMemSize = clamp(memfree × DGLOBAL_CACHE_FREE_PROPORTION (0.4), DGLOBAL_CACHE_SIZE_MINIMUM (16 MB), DGLOBAL_CACHE_SIZE_MAXIMUM (512 MB))`, and it gets "the same amount of storage" on disk. `DHINTCOUNT = 1` page is hinted ahead — [KO document/doccache.lua L13-40, L105](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/doccache.lua#L13), [KO defaults.lua L8-21](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/defaults.lua#L8)
- KOReader's ReaderView fires `HintPage` after drawing when `hinting = true`. In reflow mode `hintReflowedPage` starts a k2pdfopt pthread for the next page — [KO readerview.lua L54, L120](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/apps/reader/modules/readerview.lua#L120), [KO koptinterface.lua L624-640](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/document/koptinterface.lua#L624)
- crengine partial rerendering (`enablePartialRerendering`) is turned on at `onReaderReady` via `nextTick` — [KO readerrolling.lua L351-363](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/apps/reader/modules/readerrolling.lua#L351)
- The Readest fork preloads adjacent sections forward and backward (`#adjacentIndex`, `#preloadPrev`), defers style and layout work, and has a `no-preload` attribute. Comments mention that measuring a preloaded section "drops frames mid-swipe" — [RFJ paginator.js L1031-1050, L2415-2500, L2746-2792](https://github.com/readest/foliate-js/blob/c97b32045b9c7b172c1b123214fda4727a9e4144/paginator.js#L2415). Upstream foliate-js unloads the old section on navigation (`this.sections[oldIndex]?.unload?.()`) — [FJ paginator.js L1009](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L1009)
- Grimoire's image cache is `NSCache` with `countLimit = 60`. The page map is capped at 200,000 pages — `Features/Books/BookReaderSheets.swift` L20-27, `Core/Domain/BookPages.swift` L8 (local)

### Inferences
- For Grimoire: pre-render (lay out and rasterize) page ±1 at minimum, as KOReader does, and ideally the next 2-3 for curl, since the curl needs the back of the page. Cancel pending renders on a fast flip. Give the `NSCache` a `totalCostLimit` in bytes (image pixel bytes), not only a count. Sixty full-page scans can be over 1 GB. Use a budget derived from `os_proc_available_memory()`, mirroring KOReader's "40% of free RAM, clamped" rule. Persist the computed `BookPageMap` per typography key, like crengine's cache, so reopening a book does not repaginate. It is already keyed, so check that it is stored on disk.

### Gaps
- I did not measure the actual defaults of Readium's PDF navigator or Readest's chunk size thresholds.

---

## 8. Reading aids: TTS with highlighting, dictionary and translation, statistics, auto-scroll

### Takeaway
Readium and foliate/Readest both do TTS by tokenizing the DOM into sentences (Readium with NaturalLanguage `NLTokenizer`, foliate with `Intl.Segmenter`), inserting marks, and highlighting the current utterance's range. Readest adds word-level highlighting from Edge TTS word-boundary events. KOReader core has no TTS. Its statistics plugin is the reference design for reading-pace tracking: per-page durations with min 5 s and max 120 s clamps, stored in SQLite, with a view that rescales old page counts.

### Cited Findings
**TTS**
- Readium `PublicationSpeechSynthesizer` walks the publication's Content iterator and splits each element into utterances with a tokenizer ("Splits by sentences by default", `makeDefaultTextTokenizer(unit: .sentence, language:)`). Its state is `.playing(Utterance, range: Locator?)`, so the navigator can highlight both the utterance and the word range. The engine is `AVTTSEngine` (AVSpeechSynthesizer) — [RS TTS/PublicationSpeechSynthesizer.swift L102-216](https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559/Sources/Navigator/TTS/PublicationSpeechSynthesizer.swift#L102), [RS Shared/Toolkit/Tokenizer/TextTokenizer.swift L8-60](https://github.com/readium/swift-toolkit/blob/56821b0e0454a9213635c789a1242953633e2559/Sources/Shared/Toolkit/Tokenizer/TextTokenizer.swift#L35)
- foliate-js `tts.js` uses `Intl.Segmenter(lang, {granularity})` over the text nodes in a block. It inserts `<foliate-mark>` elements, converts the fragment to SSML `<mark name>`, and `setMark(mark)` highlights the stored Range for that mark. Language comes from `lang` / `xml:lang` inheritance — [FJ tts.js L20-120, L205-278](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/tts.js#L205)
- Readest's TTSController highlights by sentence by default, and by word when the client reports word boundaries (Edge TTS offsets in 100-ns ticks, matched in order against the sentence text and skipping unmatched words). It tints the sentence under the spoken word, has an A-B sentence repeat and a sentence-by-sentence stop mode, and uses separate overlay keys for the playback highlight and the scrub preview — [RD services/tts/TTSController.ts L159-367](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/services/tts/TTSController.ts#L159), [RD services/tts/wordHighlight.ts](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/services/tts/wordHighlight.ts)
- KOReader: a grep for TTS or text-to-speech across `frontend/` and `plugins/` found nothing in the core repo. Any KOReader TTS would come from third-party plugins (unverified).

**Dictionary and translation**
- KOReader uses `sdcv` (StarDict, vendored in koreader-base thirdparty) with dictionary ordering and disabling passed as `-u` options — [KO readerdictionary.lua L159-224](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/frontend/apps/reader/modules/readerdictionary.lua#L159). Readest has dictionary providers for StarDict, MDict (`js-mdict` package), Wiktionary, web search and a "context" provider, plus a BGL reader — [RD services/dictionaries](https://github.com/readest/readest/tree/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/services/dictionaries)

**Statistics and reading pace**
- KOReader's statistics plugin: `page_stat_data(id_book, page, start_time, duration, total_pages)` with `UNIQUE(id_book, page, start_time)`. A `page_stat` view rescales old rows to the current page count (`first_page = ((page-1)*pages)/total_pages + 1`), so stats survive repagination after a font change (PR #6761). `DEFAULT_MIN_READ_SEC = 5` and `DEFAULT_MAX_READ_SEC = 120`: shorter page visits are ignored and longer ones are capped. `avg_time = book_read_time / book_read_pages`, initialized at 50% of max_sec. The database uses WAL — [KO plugins/statistics.koplugin/main.lua L29-38, L179-183, L406-460](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/plugins/statistics.koplugin/main.lua#L406)
- Readest `readingSpeed.ts` counts a sample only if the pace is between 60 and 1000 words per minute, or 120 and 2500 characters per minute ("Slower, part of the time was spent away; faster, it was skimmed or flipped past"). It also requires a minimum duration and caps the maximum, and a screen counts only once it has fully left the view (`hasLeftScreen`) — [RD services/statistics/readingSpeed.ts](https://github.com/readest/readest/blob/7493ece12a5446e49473e39c5a522d78176a0459/apps/readest-app/src/services/statistics/readingSpeed.ts)
- foliate's time-left is just bytes remaining / 1600 per minute (a fixed pace) — [FJ progress.js](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/progress.js)

**Auto-scroll and auto-turn**
- KOReader's `autoturn.koplugin` sets `autoturn_sec` and `autoturn_distance`, and schedules `GotoViewRel(distance)` at `last_action_time + autoturn_sec`, so any user input resets the timer — [KO plugins/autoturn.koplugin/main.lua L14-40](https://github.com/koreader/koreader/blob/272019249ece5dcf51942a06a0f4ec833bb4ff20/plugins/autoturn.koplugin/main.lua#L14)

### Inferences
- Grimoire already uses the reader's own pace for time left. Adopt Readest's pace gate (discard samples outside 60-1000 wpm) and KOReader's per-page clamp (ignore visits under 5 s, cap at 120 s). Without both, idle pages and fast flipping skew the estimate. Store samples per position range (characters), not per page number, so stats survive typography changes. That is the same problem KOReader's `page_stat` view solves.
- TTS for Grimoire (none found in `Features/Books`): use `AVSpeechSynthesizer` with utterances from `NLTokenizer(unit: .sentence)` over `BookBlock` runs, as Readium does. Highlight the utterance range, and use `speechSynthesizer(_:willSpeakRangeOfSpeechString:utterance:)` for word-level highlighting, the native counterpart of Readest's Edge word boundaries. Auto-advance the page when the highlighted range leaves the page. Copy Readest's "sentence-by-sentence" and A-B repeat as cheap extras.
- Dictionary: on iPad, `UIReferenceLibraryViewController` gives system dictionaries for free. StarDict/MDict import is the power-user path that KOReader and Readest support.
- Auto-turn: KOReader's design is minimal. A timer is reset by any interaction, with page distance set to 1.

### Gaps
- I did not read Readest's auto-scroll implementation (the grep was inconclusive) or KOReader's continuous-scroll speed control in `readerrolling`.
- I did not open Readium's EPUB navigator TTS highlight (`Decorator`) wiring line by line.

---

## Thorium (brief)

### Takeaway
I did not cover Thorium. It wasn't cloned, so nothing about its pipeline is cited here.

### Cited Findings
- (none)

### Inferences
- (none)

### Gaps
- edrlab/thorium-reader was not cloned. Its use of the Readium TypeScript navigator, and any of its pagination specifics, are unverified here.
