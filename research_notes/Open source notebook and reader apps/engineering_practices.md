# Engineering practices of open-source notebook, drawing and reader apps (Xournal++, Rnote, Saber, KOReader, Krita, Readest, Joplin)

Method: shallow clones made on 2026-12-17 (Krita: partial clone of the GitHub mirror KDE/krita, because invent.kde.org is blocked by the proxy) under `/tmp/claude-0/s/786964160018/scratchpad/oss/`. Commits: xournalpp 3d18ea0, rnote eef04ca, saber 4f965d6, koreader 2720192, readest 7493ece, joplin e9e0a8c, krita 53c31c6. Code was read, never run. Issues come from the GitHub search API (`gh api search/issues`). The per-repo issue endpoints (`repos/X/issues/N`) returned 403 in this session, so issue bodies were read from search results. All file links point at the default branch, so line numbers may drift.

The comparison target is Grimoire (iPad). It already has: a Linux swiftc domain-test harness, simulator UI tests on macOS CI, an on-device benchmark and smoothness check, and transaction-based saves with revisions. Open backlog items: low-storage warnings, a storage clean-up screen, VoiceOver and large-text coverage, performance budgets, and a feature walkthrough.

## Performance: rendering caches, tiling, background thumbnails, memory limits, benchmarks, pen latency

### Takeaway
All seven apps keep stroke and page rendering off the input path. They use viewport-scoped caches that render a little beyond the visible area and a priority queue that renders the current page before thumbnails. Memory budgets come from available RAM, not fixed numbers. None of them runs a performance benchmark as a CI gate: benchmarks exist but are run by hand, and pen latency is measured only by Krita, and only as an in-app throughput metric. A per-stroke rendering-speed metric and a "current page first" render priority are the two practices most worth copying.

### Cited Findings
- **Rnote viewport-extended render cache.** Each stroke has a render component with states `Complete`, `ForViewport(Aabb)`, `BusyRenderingInTask` and `Dirty`. Images are regenerated for the viewport extended by `VIEWPORT_EXTENTS_MARGIN_FACTOR = 0.4`. The code comment names the trade-off: "a larger value will consume more memory, a smaller value will mean more stuttering on zooms and when moving the view". A rescale is skipped within `RENDER_IMAGE_SCALE_TOLERANCE = 0.01` — [rnote-engine/src/store/render_comp.rs](https://github.com/flxzt/rnote/blob/main/crates/rnote-engine/src/store/render_comp.rs)
- **Xournal++ prioritised render scheduler.** `JobPriority` defines `JOB_PRIORITY_URGENT` ("used for rendering the current page"), `JOB_PRIORITY_HIGH` ("used for rendering thumbnail ranges") and `JOB_PRIORITY_LOW` ("used for rendering of pages not in the current range") — [src/core/control/jobs/Scheduler.h](https://github.com/xournalpp/xournalpp/blob/master/src/core/control/jobs/Scheduler.h)
- **Xournal++ bounded PDF cache.** PDF background renders are held in a `PdfCache` with a `maxSize` that evicts old entries when full — [src/core/control/PdfCache.cpp](https://github.com/xournalpp/xournalpp/blob/master/src/core/control/PdfCache.cpp)
- **KOReader RAM-relative cache budget.** The document and tile cache size is `free memory × DGLOBAL_CACHE_FREE_PROPORTION (0.4)`, clamped between `DGLOBAL_CACHE_SIZE_MINIMUM` (16 MiB) and `DGLOBAL_CACHE_SIZE_MAXIMUM` (512 MiB) — [frontend/document/doccache.lua](https://github.com/koreader/koreader/blob/master/frontend/document/doccache.lua), [defaults.lua](https://github.com/koreader/koreader/blob/master/defaults.lua). The cache can be dumped to disk (`cache_item:dump`) so it survives restarts — same doccache.lua. Rendered pages are stored as `TileCacheItem`s — [frontend/document/koptinterface.lua](https://github.com/koreader/koreader/blob/master/frontend/document/koptinterface.lua)
- **Krita tiled image with a RAM ceiling and swap to disk.** The tile engine (`libs/image/tiles3/`) has a hard memory limit of `memoryHardLimitPercent`, default 50% of `totalRAM()`, split into a tile pool and a soft limit. A swap file is capped by `maxSwapSize`, default 4096 MiB — [libs/image/kis_image_config.cpp](https://github.com/KDE/krita/blob/master/libs/image/kis_image_config.cpp)
- **Krita stroke-speed and FPS monitor (the only latency-style instrumentation found).** `KisStrokeSpeedMonitor::notifyStrokeFinished(cursorSpeed, renderingSpeed, fps, preset)` keeps rolling means. It flags a stroke as "saturated" when cursor speed is more than 30% above rendering speed (`saturationSpeedThreshold = 0.30`), which means the renderer could not keep up with the pen. The result is shown as a status-bar string — [libs/ui/tool/KisStrokeSpeedMonitor.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/KisStrokeSpeedMonitor.cpp)
- **Krita benchmarks are QTest executables, not CI gates.** Examples: `benchmarks/` (e.g. `KisAnimationRenderingBenchmark`, `kis_bcontrast_benchmark`), `libs/ui/tests/FreehandStrokeBenchmark.cpp` and `libs/image/tests/KisMaskGeneratorBenchmark.cpp` — [benchmarks/](https://github.com/KDE/krita/tree/master/benchmarks), [libs/ui/tests/](https://github.com/KDE/krita/tree/master/libs/ui/tests)
- **Xournal++ file-load benchmark, excluded from CI.** `test/benchmarks/fileLoadBenchmarkTest.cpp` times `LoadHandler::loadDocument` over fixed fixtures: handwritten-text.xopp ×25, typed-text.xopp ×5000 and latex.xopp ×50. CMake marks it "not added to CTest or the `test` target" (`EXCLUDE_FROM_ALL`, always `-O2`) — [test/benchmarks/fileLoadBenchmarkTest.cpp](https://github.com/xournalpp/xournalpp/blob/master/test/benchmarks/fileLoadBenchmarkTest.cpp), [test/CMakeLists.txt](https://github.com/xournalpp/xournalpp/blob/master/test/CMakeLists.txt)
- **KOReader `*_bench.lua` specs.** `spec/unit/pdf_bench.lua` renders pages 1–9 of a sample PDF, reflowed and not reflowed, and appends per-page durations to a TSV log. `uimanager_bench.lua` and `taskqueue_bench.lua` also exist. They log numbers but assert no thresholds — [spec/unit/pdf_bench.lua](https://github.com/koreader/koreader/blob/master/spec/unit/pdf_bench.lua)
- **Readest regression tests for render waste.** There are tests named `foliate-pdf-redundant-render.test.ts`, `foliate-pdf-range-concurrency.test.ts` and `foliate-pdf-page-thumbnail.test.ts`, so performance regressions are pinned as behavioural tests rather than timings — [apps/readest-app/src/\_\_tests\_\_/](https://github.com/readest/readest/tree/main/apps/readest-app/src/__tests__)
- **Saber.** It has a `canvas_transform_cache_test.dart` and an `editor_zoom_test.dart`; no benchmark suite was found — [saber/test/](https://github.com/saber-notes/saber/tree/main/test)
- **User reports of latency.**
  - Xournal++ #1902: "the ink you write with trails a little behind the actual point of your cursor". The user asks for a predicted line segment to the cursor, as OneNote does — [xournalpp#1902](https://github.com/xournalpp/xournalpp/issues/1902)
  - Xournal++ #2403 (macOS): "the drawing lags about 400ms behind the pen… especially prominent when using the erasing tool" — [xournalpp#2403](https://github.com/xournalpp/xournalpp/issues/2403)
  - Saber #1545 (iPad mini 7, iPadOS 26): "The line drags along 1cm behind the pencil… On the Apple Notes app the lag is… around 2mm" — [saber#1545](https://github.com/saber-notes/saber/issues/1545)

### Inferences
- Grimoire's on-device benchmark already does more than any of these projects. The easiest step up is to turn it into **budgets with thresholds**, which none of them has, and to log Krita-style per-stroke "render speed vs pen speed" saturation in debug builds.
- Saber #1545 shows that a cross-platform canvas on iPad is judged against Apple Notes. On iPad, PencilKit or Metal with UIKit predicted touches (`predictedTouches`) is the obvious answer to the "predicted line to cursor" request in Xournal++ #1902. This is an inference; no project here implements prediction.
- A RAM-relative cache budget (KOReader 40% of free memory; Krita 50% of RAM) fits iPad better than fixed sizes. A `didReceiveMemoryWarning` purge is the iOS counterpart (inference).

### Gaps
- No project runs benchmarks in CI with pass or fail thresholds, so there is no open-source precedent to copy for CI performance budgets.
- I found no end-to-end pen-to-photon latency measurement in any repo, nor any use of pen prediction in Rnote, Xournal++ or Saber code (searched by name only, not exhaustively).
- Rnote background thumbnailing and Saber preview generation were not traced in detail.

## Reliability: autosave, crash recovery, backups, atomic saves, low storage, format migrations

### Takeaway
The proven pattern has four parts: write to a temporary file in the same directory, fsync, rename over the original, and keep one `~`/`.old` backup. Autosave goes to a separate file next to the document every 30 s to 5 min, postponed while a stroke is in progress. Format versioning uses an explicit version field plus a chain of converters, and readers refuse files that are newer than they understand. Saber writes directly over the file and has open "corrupted note" reports, which is a cautionary example. None of the seven apps has a low-storage warning or a storage clean-up screen.

### Cited Findings
- **Xournal++ autosave.**
  - Defaults are `autosaveTimeout = 3` (minutes) and `autosaveEnabled = true` — [src/core/control/settings/Settings.cpp](https://github.com/xournalpp/xournalpp/blob/master/src/core/control/settings/Settings.cpp)
  - The job writes `.<name>.autosave.xopp` beside the document, or to a config-dir file for unsaved documents. It saves to `…~`, then rotates: the existing autosave is renamed to `.swap`, the temp file is renamed into place, and the swap is deleted — [src/core/control/jobs/AutosaveJob.cpp](https://github.com/xournalpp/xournalpp/blob/master/src/core/control/jobs/AutosaveJob.cpp)
- **Xournal++ save backup.** Before an explicit save, the target is renamed to `target~`, written, and the `~` is deleted only if no error occurred — [src/core/control/jobs/SaveJob.cpp](https://github.com/xournalpp/xournalpp/blob/master/src/core/control/jobs/SaveJob.cpp)
- **Xournal++ crash recovery.** A crash handler calls `emergencySave()` to `emergencysave.xopp` in the config directory. On the next launch the app asks: "Xournal++ crashed last time. Would you like to restore the last edited file?" — [src/core/control/CrashHandler.cpp](https://github.com/xournalpp/xournalpp/blob/master/src/core/control/CrashHandler.cpp), [src/core/control/XournalMain.cpp](https://github.com/xournalpp/xournalpp/blob/master/src/core/control/XournalMain.cpp)
- **Rnote atomic save.** `atomic_save_to_file` creates a `NamedTempFile` in the target's parent directory ("as `.persist()` will not work if the temporary file is in a different filesystem"), then `write_all`, `sync_all`, `persist` (rename), and on Unix fsyncs the parent directory — [crates/rnote-engine/src/utils.rs](https://github.com/flxzt/rnote/blob/main/crates/rnote-engine/src/utils.rs)
- **Rnote autosave.** `AUTOSAVE_INTERVAL_DEFAULT: u32 = 30` (seconds) — [crates/rnote-ui/src/appwindow/mod.rs](https://github.com/flxzt/rnote/blob/main/crates/rnote-ui/src/appwindow/mod.rs). It saves only tabs that have unsaved changes *and* an output file on disk — [appwindow/imp.rs](https://github.com/flxzt/rnote/blob/main/crates/rnote-ui/src/appwindow/imp.rs). As a result, unsaved drafts were lost: "auto save on, battery empty, file not saved, draft gone" (#545). An open request asks to "Persist unsaved/scratch documents" (#945) — [rnote#545](https://github.com/flxzt/rnote/issues/545), [rnote#945](https://github.com/flxzt/rnote/issues/945)
- **Rnote format migration.** The file is a wrapper with `version: semver::Version` that is read *before* deserialising the body. A chain of `VersionReq` matches (`>=0.15.0`, `>=0.13.0`, `>=0.9.0`, `>=0.5.10` …) applies `TryFrom` conversions from older structs (`RnoteFileMaj0Min13`, `RnoteFileMaj0Min9`) to the newest one — [crates/rnote-engine/src/fileformats/rnoteformat/mod.rs](https://github.com/flxzt/rnote/blob/main/crates/rnote-engine/src/fileformats/rnoteformat/mod.rs)
- **Saber versioning.** `sbnVersion = 19`. The `v` field is read from JSON, defaulting to 0, and if `fileVersion > sbnVersion` the app refuses: "File version … is newer than supported" — [lib/data/editor/editor_core_info.dart](https://github.com/saber-notes/saber/blob/main/lib/data/editor/editor_core_info.dart)
- **Saber autosave.**
  - The default `autosaveDelay` is 10000 ms; a negative value disables it — [lib/data/prefs.dart](https://github.com/saber-notes/saber/blob/main/lib/data/prefs.dart)
  - The timer is restarted if `Pen.currentStroke != null` ("don't save yet if the pen is currently drawing") — [lib/pages/editor/editor.dart](https://github.com/saber-notes/saber/blob/main/lib/pages/editor/editor.dart)
  - There is a dedicated `undo_disables_autosave_test.dart` — [saber/test/](https://github.com/saber-notes/saber/tree/main/test)
- **Saber writes non-atomically.** `FileManager.writeFile` calls `file.writeAsBytes(toWrite)` directly on the target, with no temp file or rename — [lib/data/file_manager/file_manager.dart](https://github.com/saber-notes/saber/blob/main/lib/data/file_manager/file_manager.dart). Related open reports:
  - Saving a large PDF note "creates a blank corrupted note" after the app froze on save and exit (#1674, 500-page PDF, Galaxy Tab S9 FE+) — [saber#1674](https://github.com/saber-notes/saber/issues/1674)
  - A save froze the UI for 10–60 s in proportion to PDF size (#1189, closed) — [saber#1189](https://github.com/saber-notes/saber/issues/1189)
  - PDF import stores a full copy for each page (#1645) — [saber#1645](https://github.com/saber-notes/saber/issues/1645)
  - The link between non-atomic writes and the corruption is my inference; the issues do not state a cause.
- **Krita autosave.**
  - `autoSaveDelay = 300` s by default — [libs/ui/KisDocument.cpp](https://github.com/KDE/krita/blob/master/libs/ui/KisDocument.cpp)
  - Autosave runs in the background only if `d->image->isIdle()`; otherwise it reports "Autosaving postponed: document is busy…" and retries on an `emergencyAutoSaveInterval = 10` s timer.
  - After 3 failures it clones the document through a `KisCloneDocumentStroke` and autosaves the clone asynchronously.
  - Explicit saves keep `numberofbackupfiles` (default 1) backups with suffix `~`, in the same directory, home, temp or the autosave location — same file.
- **KOReader settings and sidecar backups.**
  - `util.writeToFile` fsyncs the file and the directory.
  - `LuaSettings:backup` renames the previous file to `.old` only if it was last modified more than 60 s ago ("in the case the fsync calls are not supported… the OS may have itself sync'ed that file content").
  - On load, the app falls back to `.old` and logs "read from backup file" — [frontend/luasettings.lua](https://github.com/koreader/koreader/blob/master/frontend/luasettings.lua), [frontend/util.lua](https://github.com/koreader/koreader/blob/master/frontend/util.lua)
  - Per-book metadata (`.sdr`) is looked up in doc, dir and hash locations, each with an `.old` fallback — [frontend/docsettings.lua](https://github.com/koreader/koreader/blob/master/frontend/docsettings.lua)
  - Historical complaint: "All pdfs eventually crash and highlights get lost… make highlight exportation and document saving 'live'" (#3911, 2018) — [koreader#3911](https://github.com/koreader/koreader/issues/3911)
- **Joplin.**
  - Note history saves revisions of modified notes "every 10 minutes", kept "by default, for 90 days". Because revisions sync, the effective retention is the minimum set on any device — [readme/apps/note_history.md](https://github.com/laurent22/joplin/blob/dev/readme/apps/note_history.md)
  - The Simple Backup plugin (`io.github.jackgruber.backup`) is bundled as a default plugin — [packages/default-plugins/pluginRepositories.json](https://github.com/laurent22/joplin/blob/dev/packages/default-plugins/pluginRepositories.json)
  - It is covered by a desktop UI test, `simpleBackup.spec.ts` — [packages/app-desktop/integration-tests/](https://github.com/laurent22/joplin/tree/dev/packages/app-desktop/integration-tests)
  - Database migrations are numbered files — [packages/lib/migrations/](https://github.com/laurent22/joplin/tree/dev/packages/lib/migrations)
- **Sync data-loss pain points.**
  - Joplin #5779, "Android filesystem sync is broken after 2.6.3 update" (42 reactions). The maintainer's workaround was to downgrade to v2.5 — [joplin#5779](https://github.com/laurent22/joplin/issues/5779)
  - Readest #8429: "a sync that brings in a newer Notebook… updates the stored text but not the editor… and the next keystroke saves that" old text over the synced edit — [readest#8429](https://github.com/readest/readest/issues/8429)
- **Low storage.**
  - Readest surfaces only "uploads failed: insufficient storage quota" for cloud quota — [src/services/transferManager.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/services/transferManager.ts)
  - Readest's data-migration window warns "Make sure the destination has enough free space" — [MigrateDataWindow.tsx](https://github.com/readest/readest/blob/main/apps/readest-app/src/app/library/components/MigrateDataWindow.tsx)
  - Readest tests that a TTS file write rejects with "No space left on device" — [native-narration-player.test.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/__tests__/services/tts/native-narration-player.test.ts)
  - A grep for free-space checks in Saber, KOReader frontend and Joplin mobile found none.

### Inferences
- Grimoire's transaction-and-revision saves already match Rnote and Xournal++. The useful additions are:
  1. a Xournal++-style **"crashed last time — restore?"** prompt that reads the latest uncommitted revision;
  2. Krita's rule of **postponing autosave while a stroke is active**, with a short emergency retry;
  3. a fixture per historical format version, loaded in CI (Rnote, below).
- Rnote #545 shows that autosave must also cover **never-named or untitled documents**.
- Saber #1645 and #1674 show that per-page copies of imported PDFs inflate storage and save time. A storage clean-up screen should list per-document asset size and duplicate PDF backings (inference).
- Low-storage warnings are a gap in every project studied, so there is no open-source design to copy. On iOS, `volumeAvailableCapacityForImportantUsage` before imports and before large saves is the natural hook (inference).

### Gaps
- I did not confirm whether Saber recovers from partial writes in another way, for example sync-side copies.
- KOReader crash-log handling (`crash.log`) and Joplin's sync-target lock and upgrade protocol were not read in detail.

## Testing: stroke geometry, round-trip, fuzzing, golden images, CI

### Takeaway
The strongest transferable practices are:
- Rnote's **CLI file-compatibility test** over a fixture per old file version;
- Saber's **SBN round-trip and golden-image tests** for every example file (light, dark, level-of-detail and PDF-export renders);
- Xournal++ running the **same unit tests under several locales**;
- Readest's **one regression test per malformed-EPUB bug**;
- Joplin's **axe-core WCAG scan in Playwright UI tests**.

Real fuzzing is rare. Joplin's seeded, replayable sync fuzzer is the only one found, and no project fuzzes EPUB or PDF importers.

### Cited Findings
- **Xournal++ CI** builds `test-units` (GoogleTest) and runs it under default, `fr_FR` ("checks for missing imbue() in numerical in/out"), `ja_JP.UTF-8`, `ja_JP.eucjp`, `zh_CN.GB18030` and `G_FILENAME_ENCODING=GB18030`. It then runs GTK integration tests under `xvfb` — [.github/workflows/continuous-integration.yml](https://github.com/xournalpp/xournalpp/blob/master/.github/workflows/continuous-integration.yml)
  - Unit tests include `model/ErasableStrokeTest.cpp`, `StrokeStyleTest.cpp`, `util/MatrixTest.cpp`, `control/LoadHandlerTest.cpp` and `XojPreviewExtractorTest.cpp`.
  - Fixture files include `big-test.xoj`, `cjk/`, `preview-test-invalid.xoj` and `packaged_xopp` — [test/](https://github.com/xournalpp/xournalpp/tree/master/test)
- **Rnote CI** runs `just ci=true` fmt-check, build, test and `test-file-compatibility`; lint failures are warnings only. `test-file-compatibility` runs `rnote-cli test misc/file-tests/*.rnote` over fixtures `v0-5-5`, `v0-5-13`, `v0-6-0`, `v0-9-0`, `v0-14-2` and `v0-15-0` — [.github/workflows/ci.yml](https://github.com/flxzt/rnote/blob/main/.github/workflows/ci.yml), [justfile](https://github.com/flxzt/rnote/blob/main/justfile), [misc/file-tests/](https://github.com/flxzt/rnote/tree/main/misc/file-tests)
- **Saber tests.**
  - `sbn_test.dart` loads every file in `test/sbn_examples/` (named by version, e.g. `v11_image_svg.sbn`, `v17_squiggles.sbn2`, `v18_pencil.sbn2`).
  - Each file is compared with `.light.png`, `.dark.png`, `.lod.png` (level of detail) and `.pdf.png` goldens. PDF export is checked with Ghostscript when available — [test/sbn_test.dart](https://github.com/saber-notes/saber/blob/main/test/sbn_test.dart), [test/sbn_examples/](https://github.com/saber-notes/saber/tree/main/test/sbn_examples)
  - Geometry tests: `stroke_circle_test`, `stroke_rectangle_test`, `stroke_shift_test`, `stroke_svg_test` and `snap_line_test` — [saber/test/](https://github.com/saber-notes/saber/tree/main/test)
- **Saber screenshot goldens.** `golden_screenshot` produces store screenshots and UI goldens. By default the matrix is en × {flathub, iphone, androidPhone}. `ALL_SCREENSHOTS` expands it to all devices and locales, minus CJK locales the font can't render. Themed goldens exist per platform and brightness (`home_theme_iOS_dark.png` …) — [test/screenshot_goldens_test.dart](https://github.com/saber-notes/saber/blob/main/test/screenshot_goldens_test.dart), [test/goldens/](https://github.com/saber-notes/saber/tree/main/test/goldens)
  - CI downloads Apple fonts (`dart run golden_screenshot:download_apple_fonts`), runs `flutter test --coverage`, uploads to Codecov, uploads `test/failures` as an artifact on failure, and enforces `flutter analyze` and `dart format` — [.github/workflows/tests.yml](https://github.com/saber-notes/saber/blob/main/.github/workflows/tests.yml)
- **KOReader** has about 99 busted specs in `spec/unit`, including `luasettings_spec`, `docsettings_spec`, `epubcfi_generation_spec`, `gesturedetector_spec`, `cache_spec` and `readhistory_spec` — [spec/unit/](https://github.com/koreader/koreader/tree/master/spec/unit)
- **Readest.**
  - About 1,935 files under `src/__tests__`. Scripts cover Vitest unit tests, browser tests (Chromium and a separate WebKit config), Tauri tests, Android tests and a WebdriverIO e2e lane (`test:e2e`) — [apps/readest-app/package.json](https://github.com/readest/readest/blob/main/apps/readest-app/package.json)
  - CI has an Android emulator e2e workflow with a cached AVD snapshot — [.github/workflows/android-e2e.yml](https://github.com/readest/readest/blob/main/.github/workflows/android-e2e.yml) — plus CodeQL and OpenSSF Scorecard workflows — [.github/workflows/](https://github.com/readest/readest/tree/main/.github/workflows)
  - Importer robustness comes from **issue-numbered regression tests**, not fuzzing. Examples: `foliate-epub-malformed-xhtml.test.ts` ("Regression test for #5625: a chapter declared `application/xhtml+xml`… not well-formed XML… yields a `parsererror` document with a NULL `document.body`"), `foliate-opf-entity-sanitize`, `foliate-epub-undeclared-media` and `foliate-epub-media-type-case` — [src/\_\_tests\_\_/foliate-epub-malformed-xhtml.test.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/__tests__/foliate-epub-malformed-xhtml.test.ts)
- **Joplin.**
  - `packages/tools/fuzzer` is a sync fuzzer: a model-based `ActionTracker` with seeded RNGs (`SeededRandom`; the full RNG state can be replayed) and `snapshotAfter`/`stopAfter` step configuration — [packages/tools/fuzzer/Fuzzer.ts](https://github.com/laurent22/joplin/blob/dev/packages/tools/fuzzer/Fuzzer.ts). No CI workflow references it (grep of `.github/workflows`).
  - Tests use `big-list-of-naughty-strings.txt` as input data — [packages/app-cli/tests/support/](https://github.com/laurent22/joplin/tree/dev/packages/app-cli/tests/support)
  - The UI-test workflow runs Playwright desktop tests on several OSes and mobile UI tests, and uploads `playwright-report-<os>` — [.github/workflows/ui-tests.yml](https://github.com/laurent22/joplin/blob/dev/.github/workflows/ui-tests.yml)
- **Krita.**
  - GitLab CI includes linux, windows, android and macOS job files and reports coverage — [.gitlab-ci.yml](https://github.com/KDE/krita/blob/master/.gitlab-ci.yml), [build-tools/ci-scripts/](https://github.com/KDE/krita/tree/master/build-tools/ci-scripts)
  - Stroke tests (`freehand_stroke_test`, `filter_stroke_test`) use a `StrokeTester` harness that renders strokes, including at level of detail (`setLodPreferences(KisLodPreferences(1))`), before checking results — [libs/ui/tests/freehand_stroke_test.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tests/freehand_stroke_test.cpp)
  - `KisSafeDocumentLoaderTest` covers loading — [libs/ui/tests/](https://github.com/KDE/krita/tree/master/libs/ui/tests)
- A grep for fuzzing tooling (`libfuzzer`, `cargo-fuzz`, `proptest`, `fast-check`, `quickcheck`) found nothing in Xournal++, Rnote, Saber, KOReader, Readest or Krita. Hits for "fuzz" were fuzzy search or `qFuzzyCompare` (grep of clones).

### Inferences
- In Grimoire's Linux swiftc harness, add a **fixture per historical file or DB version** with a load-and-reserialise assertion, as Rnote's `misc/file-tests` and Saber's `sbn_examples` do. This is cheap, catches migration breakage, and needs no simulator.
- Saber's per-file golden set (light, dark and level-of-detail renders) maps to Grimoire's simulator lane as snapshot tests of a few canonical pages. To keep goldens stable, pin fonts (Saber downloads Apple fonts in CI).
- Xournal++'s multi-locale run is cheap to copy on Linux by running the swiftc test binary under `LANG=fr_FR` or `de_DE`, which catches decimal-comma bugs in serialisation.
- For EPUB and PDF importers, the evidence supports a corpus of real malformed files with a regression test per bug (Readest). A small seeded mutation fuzzer in the Linux harness would go beyond any project here; Joplin's seeded, replayable design is the template (inference).

### Gaps
- I did not confirm whether Krita's stroke tests compare against stored reference PNGs; the harness internals live in `sdk/tests`, which was not checked out.
- I did not read Readest's `pr-gate.mjs` content.

## Accessibility: screen reader, Reduce Motion, large text, high contrast, keyboard shortcuts

### Takeaway
Joplin is the clear model. It has a written accessibility guide targeting WCAG 2.2, with screen-reader testing steps that include the iOS simulator, and an automated axe-core scan in Playwright CI. Readest is second: it uses aria labels widely, respects prefers-reduced-motion in several components, and has a11y regression tests. The ink apps (Xournal++, Rnote, Saber) do little beyond keyboard shortcut sheets. Saber has a handful of `Semantics` widgets and checks `disableAnimations` in one place.

### Cited Findings
- **Joplin's `readme/dev/accessibility.md`.**
  - Requires labels on all focusable controls, buttons of at least 24×24 px, keyboard operability, screen-reader usability and sufficient contrast, linking WCAG 2.2.
  - Includes step-by-step screen-reader setup: NVDA/Narrator, VoiceOver, Orca, TalkBack, and **"iOS simulator: Start the simulator. Enable VoiceOver for MacOS…"** — [readme/dev/accessibility.md](https://github.com/laurent22/joplin/blob/dev/readme/dev/accessibility.md)
  - There is also a user-facing page, `readme/apps/screen_reader_accessibility.md` — [readme/apps/](https://github.com/laurent22/joplin/tree/dev/readme/apps)
- **Joplin's automated WCAG test.** `wcag.spec.ts` uses `AxeBuilder`. It waits for animations to finish before scanning ("Fade-in transitions can cause color contrast issues if still running"), retries with `expect.poll` to avoid flakes, and prints compact rule and selector summaries on failure — [packages/app-desktop/integration-tests/wcag.spec.ts](https://github.com/laurent22/joplin/blob/dev/packages/app-desktop/integration-tests/wcag.spec.ts)
- **Joplin's open issues.** The tracking issue "Accessibility: Comply with WCAG 2.2" — [joplin#10795](https://github.com/laurent22/joplin/issues/10795). The whiteboard text cards "Cannot edit… from a screen reader/keyboard-only interface" — [joplin#16316](https://github.com/laurent22/joplin/issues/16316)
- **Readest.**
  - About 691 `aria-label` occurrences in `.tsx`.
  - About 19 references to `prefers-reduced-motion` or `reduceMotion`, for example in `Dialog.tsx`, `SettingsDialog.tsx`, `ReadingCalendar.tsx` and `BookshelfDragDrop.tsx` (grep of the clone).
  - A11y regression test: in dual-page mode, "visible non-primary views must not be marked `aria-hidden`… otherwise screen readers skip them" (issues #4243, #4259) — [src/\_\_tests\_\_/foliate-paginator-a11y.test.ts](https://github.com/readest/readest/blob/main/apps/readest-app/src/__tests__/foliate-paginator-a11y.test.ts)
- **Saber.** 11 `Semantics(` uses in `lib/`. `MediaQuery.disableAnimationsOf(context)` sets an animation to 0 ms in `preview_card.dart`. No `textScaler` handling found — [lib/components/home/preview_card.dart](https://github.com/saber-notes/saber/blob/main/lib/components/home/preview_card.dart)
  - Saber ships `AtkinsonHyperlegibleNext` among its fonts, with a golden test — [test/goldens/](https://github.com/saber-notes/saber/tree/main/test/goldens)
- **Rnote.** It ships a GTK shortcuts window (`shortcuts.ui`) and pen-button shortcut rows (`penshortcutrow.ui`) — [crates/rnote-ui/data/ui/](https://github.com/flxzt/rnote/tree/main/crates/rnote-ui/data/ui). Users asked to "Make all shortcuts customizable" (#590, 36 reactions) — [rnote#590](https://github.com/flxzt/rnote/issues/590)
- **Xournal++.** It has an `ActionDatabaseTest.cpp` covering its action and shortcut database — [test/unit_tests/control/](https://github.com/xournalpp/xournalpp/tree/master/test/unit_tests/control)

### Inferences
- Joplin's guide is a ready template for Grimoire's VoiceOver backlog item: a per-component checklist (label, 44 pt target on iOS, Dynamic Type, contrast), plus a "how to test with VoiceOver in the simulator" section.
- The XCUITest equivalent of Joplin's axe scan is `XCUIApplication().performAccessibilityAudit()` (Xcode 15+). It could run in the existing simulator lane on key screens at the largest Dynamic Type size. This is an inference; none of these projects is native iOS.
- Joplin's "wait for animations before scanning" maps to launching UI tests with Reduce Motion on, which removes both flakiness and a coverage gap.
- Canvas content such as ink is not screen-reader friendly in any of these apps. Grimoire should at least label pages and documents and expose tool state, rather than aim for ink-level VoiceOver.

### Gaps
- I found no high-contrast theme work in any of the seven, by name search only.
- Rnote and Xournal++ GTK accessible-role usage was not audited.
- KOReader targets e-ink devices with no platform screen reader; its accessibility comes from font and contrast controls, which were not researched further.

## Onboarding and help: first-run tours, sample documents, gesture cheat sheets, what's new

### Takeaway
None of the seven ships a coach-mark tour. The common pattern is **"onboarding as a document"**:
- KOReader generates a localised Quickstart Guide and opens it as the first book, and shows it again after major version bumps.
- Joplin creates localised welcome notebooks on first launch.
- Saber keeps realistic demo notes for screenshots.

"What's new" is shown inside the update dialog (Readest and Saber fetch the changelog). Keyboard and gesture help is a static cheat sheet (Rnote and Xournal++ shortcut windows; KOReader touch-zone diagrams in the quickstart).

### Cited Findings
- **KOReader quickstart.** `ui/quickstart.lua` builds an HTML quickstart in Markdown style, including touch-zone images per device (`resources/quickstart/kindle4.png`) and a warning about format support. `reader.lua` opens it as the start document `if not QuickStart:isShown()`. `quickstart_force_show_version = 2021070000` forces a re-show for users older than that version — [frontend/ui/quickstart.lua](https://github.com/koreader/koreader/blob/master/frontend/ui/quickstart.lua), [reader.lua](https://github.com/koreader/koreader/blob/master/reader.lua)
- **Joplin welcome notes.** `WelcomeUtils.ts` creates welcome folders and notes from `welcomeAssets`, per locale with an `en_GB` fallback, and has a unit test `WelcomeUtils.test.ts` — [packages/lib/WelcomeUtils.ts](https://github.com/laurent22/joplin/blob/dev/packages/lib/WelcomeUtils.ts)
- **Saber.** It keeps `test/demo_notes/` (e.g. "Annotate images and diagrams.sbn2", "Golden ratio.sbn2") used for store screenshots — [test/demo_notes/](https://github.com/saber-notes/saber/tree/main/test/demo_notes). The update dialog shows an English and a translated changelog (`UpdateManager.getChangelog()`) — [lib/components/settings/update_dialog.dart](https://github.com/saber-notes/saber/blob/main/lib/components/settings/update_dialog.dart)
- **Readest.** `UpdaterWindow.tsx` fetches `READEST_CHANGELOG_FILE` and shows all changelog entries since the previous version, falling back to the release body — [src/components/UpdaterWindow.tsx](https://github.com/readest/readest/blob/main/apps/readest-app/src/components/UpdaterWindow.tsx)
- **Rnote.** Shortcuts window `shortcuts.ui` — [crates/rnote-ui/data/ui/shortcuts.ui](https://github.com/flxzt/rnote/blob/main/crates/rnote-ui/data/ui/shortcuts.ui). **Krita** has a welcome page widget — [libs/ui/KisWelcomePageWidget.cpp](https://github.com/KDE/krita/blob/master/libs/ui/KisWelcomePageWidget.cpp)

### Inferences
- For Grimoire's walkthrough, a bundled **sample notebook and book** that teaches gestures on its own pages (KOReader, Joplin), plus a version gate to re-show new pages, needs fewer moving parts than overlay tours. Welcome content can also be unit-tested (Joplin).
- "What's new" works best tied to the version change and listing every change since the last-seen version (Readest), not just the latest.

### Gaps
- None of these projects measures onboarding completion, so there is no evidence on tour effectiveness.

## Known pain points: pen feel, lag, data loss, sync — what to avoid

### Takeaway
The recurring complaints are:
1. visible ink lag behind the pen tip, worst on iPad for the cross-platform Saber;
2. Pencil and finger confusion in gestures;
3. saves that freeze the UI and corrupt notes with large imported PDFs;
4. autosave that skips unsaved or untitled drafts;
5. sync that silently overwrites a newer edit, or breaks after an OS permission change.

### Cited Findings
- **Ink lag.**
  - Saber #1545: 1 cm vs about 2 mm for Apple Notes on iPad mini 7 — [saber#1545](https://github.com/saber-notes/saber/issues/1545)
  - Xournal++ #2403: 400 ms, eraser worst — [xournalpp#2403](https://github.com/xournalpp/xournalpp/issues/2403)
  - Xournal++ #1902: users want prediction — [xournalpp#1902](https://github.com/xournalpp/xournalpp/issues/1902)
  - Xournal++ #1744: "Text input causes severe lag" — [xournalpp#1744](https://github.com/xournalpp/xournalpp/issues/1744)
  - Saber #1538: "Zoom level makes self intersecting lines low poly" — [saber#1538](https://github.com/saber-notes/saber/issues/1538)
- **Pencil and finger confusion on iPad.**
  - Saber #1730: "the Apple Pencil is being read as another finger. Putting just one finger elsewhere on the screen causes the page to be dragged with the Apple Pencil's stroke" — [saber#1730](https://github.com/saber-notes/saber/issues/1730)
  - Saber #643: "Undesired Undo with two fingers" — [saber#643](https://github.com/saber-notes/saber/issues/643)
  - Saber #1235: "Random lines between the side of the hand and the tip of the stylus" — [saber#1235](https://github.com/saber-notes/saber/issues/1235)
- **Large-document saves.** Saber #1189 (10–60 s freeze), #1674 (corrupted blank note after a 500-page PDF), #1645 (PDF duplicated per page) and #1253 "Very Slow Loading Notes" — [saber#1189](https://github.com/saber-notes/saber/issues/1189), [saber#1674](https://github.com/saber-notes/saber/issues/1674), [saber#1645](https://github.com/saber-notes/saber/issues/1645), [saber#1253](https://github.com/saber-notes/saber/issues/1253)
- **Autosave coverage.** Rnote #545 and #945 (drafts lost) — [rnote#545](https://github.com/flxzt/rnote/issues/545). KOReader #3911 (highlights lost on crash) — [koreader#3911](https://github.com/koreader/koreader/issues/3911)
- **Sync.**
  - Joplin #5779 (Android storage permission change broke filesystem sync) — [joplin#5779](https://github.com/laurent22/joplin/issues/5779)
  - Joplin #2518, "Joplin Freezing During Syncing and Decrypting", 308 comments — [joplin#2518](https://github.com/laurent22/joplin/issues/2518)
  - Readest #8429 (open editor overwrote a synced edit) — [readest#8429](https://github.com/readest/readest/issues/8429)
  - Readest #2752 asks for "more immediate UI-feedback / debugging-hints for progress-sync" — [readest#2752](https://github.com/readest/readest/issues/2752)
  - Saber #1320, "Nextcloud Sync broken" (41 comments), and #1223, "Saving files in custom data dir not working" (55 reactions) — [saber#1320](https://github.com/saber-notes/saber/issues/1320), [saber#1223](https://github.com/saber-notes/saber/issues/1223)
- **Platform deprecation risk.** The Onyx pen SDK did not support 16 KB pages required by the Play Store, threatening Saber's low-latency e-ink path (#1565) — [saber#1565](https://github.com/saber-notes/saber/issues/1565)

### Inferences
- What to avoid on iPad:
  1. Use the native Pencil path (`UITouch.type == .pencil`, predicted and coalesced touches) and keep finger gestures separate from Pencil touches (Saber #1730).
  2. Never serialise large imported assets on the main thread or once per page (Saber #1189, #1645).
  3. Write through temp file and rename; Grimoire's transactions already cover this.
  4. Autosave untitled documents.
  5. When a sync or merge updates a document that is open in an editor, reload the editor model or block the write (Readest #8429).
- Visible sync state and errors are a recurring request (Readest #2752), so a sync-status surface is cheap goodwill.

### Gaps
- Search ranking by reactions skews toward old feature requests. Many lag and data-loss bugs have few reactions, so this sample is indicative, not exhaustive.
- Low-storage complaints are almost absent from these trackers (searches for "no space" / "disk full" returned unrelated issues). Either users rarely hit it, or it shows up as "corrupted" reports instead. I could not tell which.
