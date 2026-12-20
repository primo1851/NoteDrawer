# Grimoire · Unified workspace backlog

> **Status, 20 December 2026: historical.** The work listed here is done or was replaced by the epics in [Development-Roadmap.md](Development-Roadmap.md). Open work is tracked on the [KAN board](https://primodevtest.atlassian.net/jira/software/projects/KAN/boards/1). Nothing below is pending unless the board says so.


The [Grimoire 1.0 backlog](Grimoire-1.0-Backlog.md) continues from these interface and standalone-beta milestones through feature completion, optimization, and release.

Baseline is **Beta 39.28, build 93**. The next release target is the standalone iPad beta built from the build 93 Playgrounds sources. The backlog below is proposed work. The existing notebook Kanban continues to track E2 writing, E3 organization, E4 release readiness, and E1 standalone delivery. [Notebook Kanban](Manuscript-Kanban.md) · [Figma screen and menu index](https://www.figma.com/design/klRLLhPCDcwEiR9PmdIe7y?node-id=6-2)

**Release scenario.** Reopen yesterday’s passage, write a heading with a calligraphy nib, sample a color from the page, sketch beside the heading with an imported brush, switch back to the nib, and add a sheet. The page, position, and tool state should stay predictable through the whole sequence.

| Reference | UX decision |
|---|---|
| Goodnotes | Give the page priority. Keep thumbnails, add page, fit, and Page only easy to reach. |
| Procreate | Resume tools immediately. Keep the ink swatch visible, the eyedropper nearby, and Pencil Pro hover responsive to barrel roll. |
| Krita | Put brush dynamics in an inspector with a preview. Keep imported brushes available from the same workspace. |
| Obsidian | Keep links, backlinks, and the graph close to the notebook outline. Make return to the previous passage reliable. |

Use the [technical acceptance criteria](Technical-Acceptance.md) when refining and reviewing these issues.

## Native and imported Parallel behavior · audit, corrections proposed

[Audit of the supplied HH Parallel Pens brushset](Audits/Parallel-Pens.md) records the three imported variants, their real archive properties, conversion results and differences from the native pens. The original archive and images are not bundled.

The audit identifies a mismatch between native pen previews and the pen-specific width calculation, an automatic azimuth-to-barrel-roll compatibility choice, and the 0.5 mm minimum used by Continuous hairlines. Imported grain blending and contrast remain approximations. Proposed corrections are ranked in the report. This audit does not change existing pen behavior.

## Writing control refinement · source complete, device acceptance pending

Pen adjustments now reserves slider travel for handwriting widths and offers fine 0.1 mm Parallel increments or 0.1 pt round-pen increments. The close control stays outside the scrolling content. Selected nib sizes have a checkmark. Samples and vector practice choose contrasting paper for the selected ink without changing its color.

The Linux domain harness passed 226 cases, including the new width scale, fine increments, invalid input handling and preview contrast checks.

The docked passage can collapse to its header. Its text region scales with Dynamic Type and retains Quote actions and Return to passage. Interface checks cover increments, selected size, close visibility after scrolling and recovering canvas height when the passage folds. Native execution and iPad acceptance are pending.

## Settings, session library and panel refinement · source complete, device acceptance pending

Page settings separates This page, New pages and View, with an explicit route to personal preferences. The featured library card resumes the latest pair or opens only its notebook. It displays the selected page from package metadata and decodes chapter information only for the featured source. Missing sources keep the notebook route available. Shared panel styling now covers Page, Companion Pad, timer and command banners.

The domain harness passed 225 cases. The added case checks the selected page across package saves and the chapter display without mutating a saved book position. BookAcceptanceTests includes settings scope and study-versus-notebook routes. Both native UI execution and physical iPad acceptance remain pending. See [the decision](ADR/009.md) and [device cases](Release-Notes.md).

## Pen palette redesign · adjustments in source, device acceptance pending

The floating palette provides a quick width and opacity popover for vector writing pens. Parallel widths show millimetres. The selector has a persistent current-pen sample and practice uses the current color and opacity. The sample uses the stored nib and vector outline renderer. Existing response profiles and saved favorites remain available.

The Linux domain harness passed 224 cases. The new case checks nib preservation, bounded adjustments and undo. FeaturePassTests now includes a portrait and landscape flow through Parallel quick adjustments, dismissal and Pencil response. Native execution, actual practice isolation and Pencil feel remain pending. See [the device cases](Release-Notes.md).

## Study workspace redesign · first phase in source, device acceptance pending

[Product plan and width comparison](Redesign.md) · [Implementation plan](../../../docs/superpowers/plans/2026-12-18-grimoire-workspace.md)

Presets now reflect the available width or height. Study actions float when space permits. The user can dock them or enter Page only from Notes actions. The Linux domain harness passed 223 cases, including the new checks for preset limits and placement around the palette and passage.

The new BookAcceptanceTests cover both edges, expanding from the limited-width chooser, recovering at least 44 pt of canvas height relative to docked controls, palette collapse, and returning from focus with and without a pinned passage. Native execution is pending. Compare unobstructed writing space and verify the return to the passage on iPad before changing pen settings or the library.

## Reading and writing · device acceptance pending

Linked notes and writing space · pending iPad verification. Check both notebook edges, interrupted drags, narrow-window quote navigation, a rejected edit and a quote that creates a page. Verify contrast and transparency settings for the palette and floating passage. See [device cases](Release-Notes.md).

Reading and writing performance work covers live stroke sections, drying outlines, cached annotation ranges and direct page lookup. Domain tests exercise overlapping links and ambiguity. Verify the combined Smoothness check and live ink on iPad using the [release checklist](Release-Notes.md).

Paper grain has four settings for current and future pages. Domain verification checks finish scaling, undo, persistence and the limits of extra ink under pressure. Device acceptance covers export fidelity, dip pen depletion and favorite selection after editing.

The optional favorites palette reuses pinned presets in editor order. Domain checks cover space limits and ordering. Test one-tap switches, layer choice, legibility and Pencil contact on iPad.

Floating passage, reader title shortcuts and optional progress hiding are in source. Panel bounds are covered in the domain harness. Check gesture conflicts, Pencil reach and VoiceOver on iPad.

Natural strokes is available per Pencil profile. The domain checks exercise pressure response, fine turns, lift speed and profile compatibility. Pencil latency, estimated force corrections, small lettering and exported appearance await device review.

Writing position memory now covers page and book changes, including a separate position for standalone use. The domain harness checks isolation, invalid values and history eviction. Page transitions and backgrounding still require iPad acceptance.

Pinned writing zoom now uses the available height and offers an optional overview. Verify the last word and left margin on three successive lines at each zoom in the [device checklist](Release-Notes.md).

[ADR 008](ADR/008.md) covers the five [reading and writing epics](Reading-Writing-Epics.md). Domain checks cover invalid geometry, response settings, paired positions and dark themes. Pending checks include archived links and privacy resources, damaged PDF recovery, 1,024-point layout, Pencil timing, export fidelity, VoiceOver, rotation and return to linked pages.

## Board and working agreement

**Flow** · Backlog → Ready → In progress → Review → Verify on iPad → Done. An issue that does not require hardware can move from Review to Done when its acceptance checks pass. Use a **Blocked** flag with the blocker, owner, and next action. A failed acceptance check returns the issue to In progress with a reproduction and evidence.

- **Ready** means the user outcome, scope, dependencies, acceptance criteria, and validation method are clear. Link the Figma frame for visible changes and name the fixture or sample notebook where it matters.
- **In progress** means one named owner is moving the issue forward. Keep at most **two stories** active for the release. Pull the next ready issue in dependency order.
- **Review** means the change is traceable to a commit or PR, its checks are attached, and impact on existing notebooks, gestures, and accessibility has been reviewed. Keep unrelated changes in separate issues.
- **Verify on iPad** means a build is available with exact version and source revision or archive SHA-256. Record device model, iPadOS, Pencil model, window layout, appearance, result, and evidence. A simulator or source parse can provide supplemental evidence.
- **Done** means all applicable acceptance criteria passed, documentation reflects the shipped behavior, and any follow-up has its own issue. Epics close when their required issues are Done.

**Issue ownership.** The roles below indicate who drives each issue. Assign a named design, engineering, or QA owner when moving it to Ready. The product owner resolves UX tradeoffs and confirms the writing flow. QA records evidence. The release owner tracks the candidate and any blockers.

**Triage.** File bugs with build and device, sample notebook or brush, steps, expected result, actual result, and evidence. Prioritize data loss, crashes, and failures that prevent writing, saving, reopening, or leaving Page only as release blockers. Set a rank for remaining defects and record any accepted deferral in the release issue.

| Delivery order | Epic | Exit |
|---|---|---|
| 1 | **GRI-500 · Standalone iPad beta (E1)** | Build and sign in Xcode, transfer a Playgrounds notebook, and verify an in-place TestFlight update. |
| 2 | **GRI-100 · Unified toolbar and visible color** | One workspace with accessible color at every supported width. |
| 3 | **GRI-200 · Unified inking and brush tools** | Switch between a calligraphy nib and an imported brush on the same page. |
| 4 | **GRI-300 · Page tools and notebook navigation** | Reach common page actions, fullscreen, and connected notes from stable entry points. |
| 5 | **GRI-400 · Interface verification and freeze** | Pass E4 on iPad and freeze the accepted native build. |

**Build cadence.** Complete the standalone beta first and verify an update in place. Then use the same TestFlight app record for interface epic checkpoints and for the E4 candidate. Keep work-in-progress changes in source control and deliver user-facing packages at the epic boundary. Use a replacement build when a fix needs device retesting. Freeze the exact build that passes E4.

P0 issues gate the release. P1 issues cover the remaining interface scope. Any proposal to defer a P1 issue goes in the release record. GRI-502 is in review: CI compiles the shared sources natively with the Apple SDK and passes an iPad simulator launch test ([native build record](../../Verification/Beta39.30-NativeBuild.md)). GRI-501 is in progress: Apple Developer Program enrollment is active, and CI has a TestFlight upload route awaiting the bundle ID and App Store Connect secrets ([setup](TestFlight-Setup.md)). GRI-103 through GRI-105 are implemented locally in build 95 and await native verification. GRI-101 has the reported portrait baseline, the code-based tap comparison, and a device fixture. GRI-102 has the updated clickable Figma variants. GRI-201 has a source implementation for shared brush recents awaiting iPad acceptance.

## GRI-100 · Unified toolbar and visible color

### GRI-101 · Record the build 93 baseline
**Task · P0 · QA · Baseline screenshots available. Native comparison depends on GRI-404.**

The reported Write and Draw screenshots, tap counts, and comparison fixture are recorded. [Toolbar acceptance record](../../Verification/Unified-Toolbar-Acceptance.md) Establish a repeatable comparison using a notebook with both handwriting and sketches.

- Record the build, screen width, appearance, tool, and page. Reproduce the flow in portrait, landscape, and Split View where an iPad is available.
- List the controls and overflow routes in each current layout. Record the taps needed to open color, sample the canvas, and add a page.
- **Accept when** the issue links the screenshots, fixture, steps, and any device checks still pending.

### GRI-102 · Prototype one adaptive toolbar
**Task · P0 · Design · Depends on GRI-101**

The existing Figma file has updated landscape, portrait, compact, and accessibility-text variants in a dedicated prototype page. [Toolbar prototype](https://www.figma.com/design/klRLLhPCDcwEiR9PmdIe7y?node-id=11-49) Use a stable sequence of notebook navigation, mark-making tools, and page actions.

- Specify wide and compact ordering, selected states, focus order, overflow, and a wrapped fallback where required by large text or available width.
- Keep the active tool, eraser, undo, color, pages, and add page reachable at every standard width. Keep 44-point touch targets. Move the title and secondary labels before moving core controls.
- **Accept when** the prototype covers tool resume, picker, color panel, and add page from one workspace. It shows the toolbar in light and dark appearance and maps each moved action to its new entry point.

### GRI-103 · Replace Write and Draw navigation with one workspace
**Story · P0 · Engineering · Depends on GRI-102**

As a writer, I can write and sketch without changing tabs or having the page jump when I choose a tool.

- Reuse the existing canvas and common toolbar actions in a shared container. Route contextual actions through the active tool and layer. Retain internal mode information as a compatibility bridge if existing notebooks rely on it.
- Map legacy Write and Draw preferences to a sensible initial tool without rewriting page content. Move actions formerly reachable only in one toolbar to the picker, Page, Tool controls, or More.
- **Accept when** the same page, zoom, and visible controls persist across tool selection. Existing notebooks open with their layers and prior marks intact. Every retained action has a documented entry point.

### GRI-104 · Keep the ink swatch visible
**Story · P0 · Engineering · Depends on GRI-102 and GRI-103**

As a writer, I can see the active ink and open color in one tap regardless of which tool I use or how narrow the window is.

- Give the swatch a contrasting outline. Expose its purpose and current color to VoiceOver using a readable name or a color value.
- Reuse the current color action and clarify how it updates the last ink color while the eraser is active.
- **Accept when** the swatch is visible with pen, brush, and eraser at all supported standard widths. It remains reachable with large text. Near-black ink is visible against dark chrome and near-white ink against light chrome.

### GRI-105 · Organize the color panel and eyedropper
**Story · P0 · Engineering · Depends on GRI-104**

As a writer, I can reuse a recent color, pick from a palette, or sample the page without interrupting the passage.

- Put recent colors, palettes, and Eyedropper in the first panel view. Show sampling state with a clear cancel action, including an accessible alternative.
- Reuse the current sampling pipeline. Confirm coordinate mapping on a panned, zoomed, and rotated page. While sampling, a tap samples color without laying ink or moving the page.
- **Accept when** tapping the swatch opens color, tapping Eyedropper enters sampling, sampling updates the swatch and next ink stroke, and cancel preserves the prior ink. Test on a page with known color swatches.

### GRI-106 · Give the portrait toolbar room to breathe
**Bug · P1 · Design and engineering · Depends on GRI-103 and GRI-104 · Implemented in build 96, iPad verification pending**

In Beta 39.29, build 95, the portrait toolbar centers a dense row of controls with unused space on both sides. The notebook title truncates early and the pen, picker, and navigation controls read as one tight cluster. [Reported portrait screenshot](../../Verification/Evidence/Beta39.29-PortraitToolbar.jpg)

- **Reproduce** by opening a notebook in the unified workspace on an iPad in portrait at standard text size. Compare the toolbar to the available safe-area width and repeat with a long notebook title.
- **Design and implementation** should distribute notebook navigation, ink tools, and page actions across the usable width with intentional outer insets and space between groups. Give the title room to grow. When space is tight, shorten labels or move secondary page arrows into the page menu before tightening hit targets. Reuse the same toolbar actions and viewport.
- **Accept when** full-width portrait uses one balanced row at standard text size, with no premature title truncation when space is available. Pen or brush, picker, Eraser, Undo, ink color, page counter, Add page, and More retain at least 44-point hit targets. Verify landscape, narrow Split View, and large text reflow, and confirm that resizing preserves the current page, zoom, and active tool. Attach matched portrait screenshots from the reported and corrected builds.

**Simulator evidence.** The CI launch test on an iPad Air 13-inch (M2) simulator shows one toolbar row in portrait and landscape at standard text size, with the full notebook title. Library, Pen, picker, Eraser, Undo, Ink color, page arrows, page counter and More report 44-point frames, and Add page is 109 by 44 points. This supplements and does not replace the iPad check. [Native build record](../../Verification/Beta39.30-NativeBuild.md)

**Implementation.** Build 96 groups navigation, inking, and page controls. The notebook title can grow, and the intermediate width keeps the title while moving the page arrows into the page menu. The canvas retains a manually adjusted center, scale, and rotation across bounds changes. Whole-page fit, width fit, and Writing Zoom retain their own resize behavior.

## GRI-200 · Unified inking and brush tools

### GRI-201 · Consolidate the nib and brush picker
**Story · P0 · Design and engineering · Depends on GRI-103**

As a writer, I can find calligraphy nibs and imported sketch brushes together. The source implementation records up to six successful selections during the session and identifies whether each recent entry was used as a nib or as a painting brush. The iPad check is pending.

- Keep distinct controls for resuming the active tool and opening its picker. Group entries under Pinned and Recent with a direct route to the full Brush Library and Brush Studio.
- Reuse named presets, brush previews, and library selection. Show active state, usable long labels, and a recoverable unavailable-brush state. Source recents from successful mark-making tool selections.
- **Accept when** one tap on the tool resumes it without opening a panel, the chevron opens the picker, and selecting either a pinned nib or an imported brush closes the picker and returns to the same passage.

### GRI-202 · Route tools to compatible editable layers
**Story · P0 · Engineering · Depends on GRI-103**

As a writer, I can put a calligraphy heading and a textured sketch on the same page, then edit them independently.

The current source prefers a compatible selected layer, then another visible editable layer of the appropriate kind. The painting brush excludes textured handwriting layers, hidden layers and linked assets. A blank editable paint layer can be reused. Vector ink selection also excludes hidden layers and linked assets. The existing alpha-lock behavior remains part of the eraser and smudge device checks.

- Document how pen, imported paint brush, eraser, smudge, and selection resolve an active compatible layer. Respect hidden and locked layers, background textures, and the current selection. Reuse the existing document commands and layer history.
- Preserve brush settings and the last compatible inking tool. If activating a tool requires a new layer, reuse an eligible layer when appropriate and apply the change through notebook undo.
- **Accept when** switching tools preserves page ID, viewport, and existing strokes. On a fixture with vector, textured ink, and background layers, write, sketch, erase, undo, redo, reopen, and edit the result. Verify uneditable backgrounds stay protected.

### GRI-203 · Put advanced settings in Tool controls
**Story · P1 · Design and engineering · Depends on GRI-201 and GRI-202**

As a writer, I can change what the active tool needs without showing a permanent second toolbar.

The current source adds a capability-aware Tool controls sheet, a preview and direct Brush Studio entry for an active textured brush, and a handedness choice for the optional painting rail. Writing erasers use their own adjustable size and opacity. The UI exposes size and opacity only where the selected tool applies them. iPad verification is pending.

**Source audit, 14 December 2026.** In Beta 39.30 the rail toggle and its side ("Right-hand sidebar") existed only in Settings, and Tool controls had no brush preview or Brush Studio route. Tool controls now shows a Left or Right choice when the painting controls are on, and for an active textured brush a preview with **Brush Library and Studio**. Covered by `test203_ToolControlsOfferRailSide`.

- Group size, opacity, and applicable actions in Tool controls. Keep pressure, tilt, spacing, and grain in the inspector when supported. Show the existing brush preview where useful.
- Make the floating size and opacity rail optional and respect handedness. Give lasso, smudge, transform, and Layers clear entry points with context-aware availability.
- **Accept when** changing size and opacity affects the intended tool, opening settings preserves the passage and selection, and both handedness options leave notebook navigation usable.

### GRI-204 · Verify Pencil hover and touch behavior
**Task · P0 · QA and engineering · Depends on GRI-201 and GRI-202**

Compare the rotating nib indicator and actual marks using Apple Pencil Pro and representative imported brushes.

- Use a broad calligraphy nib, Rusty Nib, and both Sketch V2 sets where available. Compare hover, barrel roll, light and firm pressure, tilt, and the first mark on the page. Repeat on pale and dark paper at multiple zooms and canvas rotations.
- Check hover-to-contact, Pencil double-tap, and finger double-tap independently. Confirm ordinary writing remains usable on a device without barrel roll.
- **Accept when** the pointer tracks usable direction for supported brushes, writing begins at the indicated position, and navigation and sampling create no stray marks. Attach a device recording and file mismatches with the tool and brush identified.

## GRI-300 · Page tools and notebook navigation

### GRI-301 · Group page actions and pin Guides
**Story · P1 · Design and engineering · Depends on GRI-103**

As a writer, I can find actions that modify the page from a predictable place and keep Guides handy for practice.

The current source adds Pin Guides and Writing Zoom to the page menu. Pinning is an interface preference. Guide visibility still edits the current page through the existing ruling action. iPad verification is pending.

**Source audit, 14 December 2026.** Neither item was in Beta 39.30; Writing Zoom was only in More. The page menu now has **Pin guides to toolbar** / **Unpin guides** (stored as `grimoire.guides.pinned`) and **Writing zoom**. A pinned Guides shortcut sits after the ink swatch in every toolbar layout, reports On or Off to VoiceOver, and uses the existing ruling edit. Covered by `test301_PinGuidesAddsToolbarShortcut`, `test301_PageMenuOpensWritingZoom` and `test301_GuidesToggleAndPersist`.

- Keep Add page next to the page counter. Use the counter to enter thumbnails, outline, and Page setup. Group paper, texture, guides, and Writing Zoom with page controls.
- Add an optional Guides shortcut. Expose its state to VoiceOver and reuse the current ruling edit. Keep custom practice hand proportions and setup inheritance.
- **Accept when** Add page takes one tap, the counter opens page choices, and Guides can be pinned, toggled, and unpinned. Reopen the notebook and verify the setup and guide changes. Check that adding via the toolbar or thumbnail rail goes through the same page action.

### GRI-302 · Refine thumbnails, sections, and linked navigation
**Story · P1 · Design and engineering · Depends on GRI-301**

As a writer, I can find a sheet or linked topic and return to my previous place.

The current source adds numbered, bookmark-aware outline rows, rail controls in the page menu, and direct outline routes to links, backlinks, and the graph. Object backlinks in the graph open the page that refers to the object. Back to previous passage is available from both the page menu and outline after successful navigation. Device acceptance remains open.

**Source audit, 14 December 2026.** Beta 39.30 had bookmark icons in the outline, Page thumbnails in the page menu, and Back to previous passage only in More. Outline rows are now numbered in notebook order with a 44-point row and a "Page N, name" VoiceOver label. The outline toolbar has Back to previous passage after a followed link and a Connections menu that opens Links and backlinks or Graph. The page menu also offers Back to previous passage. Object backlinks opening the referring page are unchanged and not yet re-verified. Covered by `test302_OutlineIsNumberedAndReachesConnections` and `test302_FollowLinkThenReturn`.

- Highlight the current thumbnail, show page numbers and bookmarks, and keep the rail optional. Keep the current page in view when the rail opens.
- Connect the outline to the existing links, backlinks, and graph. Preserve the existing return-to-passage path and make it discoverable after following a link.
- **Accept when** a notebook with several sections can be browsed from the counter, and a cross-notebook link can be followed and reversed. Verify exact position in single-page layout and return to the correct page in scroll or spread layouts. Check the experience when a target was removed.

### GRI-303 · Verify fit and Page only
**Story · P0 · Engineering and QA · Depends on GRI-103 and GRI-301**

As a writer, I can focus on the sheet and reliably get the toolbar back.

The current source exposes Page only from the page menu and provides VoiceOver actions for Page controls and Show toolbar. The stationary hold and viewport pan use separate recognition paths. Device acceptance remains open. [Navigation and Page only checklist](../../Verification/Notebook-Navigation-Acceptance.md)

- Keep finger double-tap to fit from a zoomed page. Test it independently from the Pencil gesture. Preserve the two-finger hold, first-use hint, and VoiceOver escape.
- Use existing page commands for Previous, Next, and Add in Page only. Check first and last page conditions and return from the page control menu.
- **Accept when** Page only hides the toolbar and floating rail, page commands work, and the toolbar can be restored with touch and VoiceOver. Test portrait, landscape, and Split View and confirm gestures produce no stray ink.

### GRI-304 · Visual and accessibility review
**Task · P1 · Design and QA · Depends on GRI-105, GRI-106, GRI-203, GRI-302, and GRI-303**

Use the same notebook in Figma and the app to review toolbar density, the nib and color panels, thumbnails, and notebook selection.

The source review addresses undersized color targets, the selected swatch indicator, access to color without dragging the wheel, and large-text reflow in the nib and page panels. Library filters remain available with the sidebar closed. iPad screenshots, VoiceOver traversal, and timing still need verification. [Review record](../../Verification/Workspace-Accessibility-Review.md)

- Check legibility in light and dark appearances, long names, large text, hit areas, and VoiceOver order and selected states. Confirm reflow keeps core actions reachable.
- Review screenshots and timings from the release scenario. File each discrepancy or accessibility failure as a separate issue.
- **Accept when** the relevant Figma frames and iPad screenshots are linked, the writing workflow is usable across the target layouts, and any residual issues are ranked and assigned.

## GRI-400 · Interface verification and freeze

### GRI-401 · Build and record TestFlight candidate evidence
**Task · P0 · Engineering · Depends on GRI-105, GRI-202, and GRI-303**

Archive a versioned standalone build and run the deterministic checks applicable to it. Intermediate validation builds can be packaged before the full interface pass.

- Record the source revision, build number, archive fingerprint, test commands and results, and changed issue IDs. Verify the uploaded build installs through TestFlight on the target iPad. Label Swift syntax results as syntax checks.
- Check existing coverage for persistence, undo, brush routing, and page navigation. Add focused cases where the changes expose a gap.
- **Accept when** the archive and uploaded build are traceable to the reviewed source, automated results are linked, and the build can be installed or opened on the target for acceptance.

### GRI-402 · Run E4 acceptance on the iPad
**Task · P0 · QA · Depends on GRI-204, GRI-304, and GRI-401**

Run the release scenario and E4 checks against the same build. Link results back to the notebook Kanban instead of opening duplicate E4 issues.

- **Q1** · Capture Pencil and brush fidelity evidence from GRI-204 on the candidate. Compare marks before and after reopen and export.
- **Q2** · Use a disposable copy of an older notebook. Test upgrade, an interrupted save, backup through Files, and restoring a separate copy. Compare pages, links, guides, brush marks, and asset references.
- **Q3** · Use a representative long notebook to write across pages, search handwriting, follow links, and check layout and accessibility. Export Notebook PDF and Page PNG with and without guides and compare on-page content.
- **Accept when** each result includes exact build, device, iPadOS, Pencil, fixture, pass or fail, and evidence. Re-test fixes against a new versioned candidate.

### GRI-403 · Freeze and hand off the tested candidate
**Task · P0 · Release · Depends on GRI-402**

Close E4 Q4 once candidate evidence is complete. Record remaining defects, their severity, and any approved deferrals. Include a concise user changelog with the known device results.

- Verify E2 and E3 acceptance entries affected by the interface work and carry unresolved entries forward with owners. Resolve release blockers before freezing.
- **Accept when** the signed-off source revision and archive fingerprint identify the same candidate, test evidence is linked, and the previous known build is available for rollback using a copy or backup.

## GRI-500 · Standalone iPad beta (E1)

E1 is the first delivery milestone. Start from the archived build 93 source. GRI-403 closes the later interface candidate and does not gate this beta. The deliverable is an independently installed iPad app that can receive updates through TestFlight and open a notebook transferred from Playgrounds. Public App Store submission is a separate release decision.

### GRI-501 · Establish the Apple build and distribution prerequisites
**Task · P0 · Release · No issue dependencies · In progress**

**Status, 14 December 2026.** Apple Developer Program enrollment submitted; approval pending. The available Mac runs macOS 11 Big Sur, which cannot run Xcode 15 or later, so it cannot build this package. Proposed upload route for the first TestFlight builds: Swift Playgrounds on the iPad (*Upload to App Store Connect*). Native compile checks run on GitHub-hosted macOS runners. Still to record: registered bundle ID (`com.grimoire.production` is provisional) and team ID. A drafted app icon replaced the Playgrounds placeholder in build 97.

**Bundle ID, 14 December 2026.** The standalone app uses `com.primo.grimoire` (UI tests `com.primo.grimoire.uitests`) in both `project.yml` and `Package.swift`, replacing the provisional `com.grimoire.production`. The App Store Connect record is **Grimoire: Ink & Calligraphy** ("Grimoire" was taken; the Home Screen name stays Grimoire), SKU `grimoire`.

**First TestFlight build, 14 December 2026.** Grimoire 0.2.0 (97.32.1), `com.primo.grimoire`, uploaded by CI from commit `0c39d9e` with Xcode 26.6 and cloud signing through the App Store Connect API key. App Store Connect rejects builds from SDKs older than iOS 26 (and from April 2027, older than iOS 27), so the device build and upload jobs run on `macos-26`; moving to Xcode 26 needed one fix, a luminance expression the newer compiler could not type-check in time.

**Launch crash, 14 December 2026.** On the owner's iPad Air (M4) running iPadOS 27.3 developer beta, TestFlight build 0.2.0 (97.32.1) closed at launch. The seven device crash reports all show the same cause. It is a main-thread stack overflow (SIGSEGV, KERN_PROTECTION_FAILURE at the stack guard) inside the Swift runtime's type demangler, during SwiftUI's first body update of the workspace. The workspace view's opaque type was nested so deeply, through about 120 chained modifiers and sheets, that resolving it ran past the device's main-thread stack. The simulator's larger stack hid it: the same Release build launches cleanly on a fresh iPadOS 26.5 simulator (`.github/workflows/launch-check.yml`). Fix: `AnyView` erasure at each layer of the `DomainWorkspace` body cascade and inside the page area, canvas, panels and toolbar, which bounds the generic depth. Verified 15 December 2026: TestFlight build 0.2.0 (97.37.1, commit `9189b92`) opens on the same iPad. Keep new screen-level views type-erased or split into their own `View` structs, so the nesting cannot grow back.

**Upload route, 14 December 2026.** CI now uploads to TestFlight instead of Swift Playgrounds: after the domain harness, device build and simulator tests pass on the development branch, `.github/workflows/testflight.yml` archives the app and exports it with automatic signing through an App Store Connect API key (Admin role, Apple-managed distribution certificate), so no certificate or profile is stored. Build numbers are `<package build>.<CI run>.<attempt>`. Builds are internal-only, so they skip Beta App Review; tester route: internal TestFlight group with automatic distribution, and Automatic Updates on the owner's iPad. The app declares no non-exempt encryption and ships a privacy manifest (`AppSupport/PrivacyInfo.xcprivacy`). Owner steps: [TestFlight setup](TestFlight-Setup.md). The first upload is the open verification: cloud signing of an archive built without local signing is unproven for this project.

Identify the Mac or macOS runner and compatible Xcode version, supported iPadOS target, physical test devices, Apple Developer team, App Store Connect role, and initial TestFlight testers.

- Verify whether the current Playgrounds identifier can be registered for distribution. Record the chosen standalone bundle ID before shipping and use it consistently for the app record, signing, and future beta builds.
- Determine whether the tester can use internal TestFlight or needs external testing. Account for Beta App Review where applicable. Document any account or access blocker and who can resolve it.
- **Accept when** the team, application identity, build environment, test devices, tester route, and signing responsibilities are recorded and the release owner can access the required Apple tooling.

### GRI-502 · Create a reproducible Xcode iPad app target
**Task · P0 · Engineering · Review · Device archive depends on GRI-501**

Build and signing verification depend on GRI-501. The project skeleton uses the existing bundle ID provisionally and shares the Playgrounds sources.

**Implementation.** `project.yml` at the repository root generates `Grimoire.xcodeproj` with XcodeGen over `Grimoire.swiftpm/Sources`, so Playgrounds and Xcode build the same files. The target mirrors `Package.swift`: iPad only, iOS 17, all four orientations, generated Info.plist, Swift 5 language mode. CI reads the version and build number from `Package.swift`. A `GrimoireUITests` target outside the Playgrounds package holds the simulator launch test. Build and test commands are in the repository README. [Native build record](../../Verification/Beta39.30-NativeBuild.md)

| Acceptance check | Result |
|---|---|
| Clean checkout builds the native app with the Apple SDK | Pass in CI: Release, `generic/platform=iOS`, unsigned |
| Launches in an iPad simulator | Pass in CI: launch, landscape rotation and relaunch, with screenshots |
| Produces a device archive | Pending GRI-501 signing |
| Playgrounds package still builds from the shared source | Pending a Playgrounds run; the package layout is unchanged |

Create a shared Xcode scheme targeting the Grimoire SwiftUI app entry point. Point the Xcode target and the Playgrounds package at the same app and domain source where practical.

- Configure Debug and Release, deployment target, device family, orientations, build numbering, and app icons. Verify resource loading, including existing artwork, brush assets, and render code. Use a shared asset lookup if bundle differences require it.
- Document the clean build and archive commands, required Xcode version, and signing inputs. Keep signing secrets in the build environment or approved signing tooling.
- **Accept when** a clean checkout builds the native app with the Apple SDK, launches in an iPad simulator, and can produce a device archive. The existing Playgrounds package still builds from the shared source.

### GRI-503 · Validate signing and installation on a physical iPad
**Task · P0 · Engineering and QA · Depends on GRI-501 and GRI-502**

Sign the native build for the chosen team and install it directly for a device smoke test. Confirm configuration on the signed build instead of relying on simulator results.

- Check launch, Library, notebook creation, Apple Pencil writing, imported brush stroke rendering, save and reopen, photo and Files pickers, and PDF and PNG export. Check only the permissions and capabilities used by the app.
- Record Xcode and iPadOS versions, iPad and Pencil models, app build, bundle ID, source revision, and evidence.
- **Accept when** the signed app launches independently and completes the write, save, relaunch, and export flow on the target iPad.

### GRI-504 · Transfer a Playgrounds notebook and verify recovery
**Story · P0 · Engineering and QA · Depends on GRI-503**

As a Playgrounds tester, I can move my notebook into the standalone app and continue writing. Treat the installed app as a separate storage container and use the existing portable backup or notebook export and import path through Files.

- Use a copy of a representative notebook with handwriting, textured strokes, pages and sections, guides, assets, and links. Include linked notebooks and brush assets in the portable backup when the fixture depends on them.
- Verify duplicate-import handling and that a failed import leaves the existing library usable. Check that the original copy remains available in Playgrounds. Edit the imported notebook, relaunch, and export or back it up from the standalone app.
- **Accept when** the transferred library opens with its content and identities intact, edits survive relaunch, and the standalone backup restores as expected. Record the supported transfer steps and any data that requires a separate export.

### GRI-505 · Deliver the first TestFlight build
**Task · P0 · Release · Depends on GRI-504**

Create or configure the App Store Connect app record and tester group for the registered app identity. Archive and upload the validated source with a unique build number, TestFlight notes, and required beta metadata.

- Confirm export compliance answers with the release owner. If using external testers, complete any required Beta App Review before distribution. Track archive and processing status through to tester availability.
- **Accept when** the intended tester can install Grimoire from TestFlight and open the same writing workflow verified in the signed device build. Record the TestFlight build number, source revision, and invitation or tester group used.

### GRI-506 · Prove TestFlight updates Grimoire in place
**Task · P0 · Release and QA · Depends on GRI-505**

Publish a second beta build with the same App Store Connect app identity and a higher build number. Use the same iPad and leave the first TestFlight build installed while updating.

- Before updating, import or create a fixture and add a distinctive mark, bookmark, and guide change. Save and verify a backup. Update through TestFlight and verify the displayed build number changes.
- Reopen the fixture and confirm pages, strokes, links, brush resources, and preferences survived. Add a new edit, relaunch, and verify it persists. Record where the tester sees the update and how to enable automatic updates if desired.
- **Accept when** the tester installs the new build over the existing app without deleting it or reimporting the notebook, and the data and edits remain usable.

### GRI-404 · Close standalone beta acceptance
**Task · P0 · Release · Depends on GRI-506**

Reconcile the E1 acceptance evidence and publish the handoff for the tested standalone beta. Include the first installation and subsequent update paths, supported transfer steps, and any approved deferrals.

- Link the build 93 Playgrounds baseline, standalone source revision, archive, TestFlight build numbers, migration evidence, and update evidence. Resolve open data-loss, launch, signing, or core writing blockers before closing E1.
- **Accept when** the release owner can identify the tested build and the tester can install once, accept updates in place, and continue editing the transferred notebook.

## Evidence record for each candidate

| Field | Record |
|---|---|
| Candidate and source | Version, build, revision, archive SHA-256, linked issues |
| Device | iPad model, iPadOS, Pencil, orientation or window size |
| Test data | Notebook copy, brush names, export format where relevant |
| Result | Expected, observed, pass or fail, evidence link |
| Follow-up | Defect ID, assignee, severity, retest build or documented deferral |

### Writing beside a book

- Implemented on the feature branch per [ADR 005](ADR/005.md). Added BookAcceptanceTests.testExpandNotesAndRestoreReadingSplit for the divider and shared Page settings.
- Pending native CI and iPad acceptance. Check passage and handwriting position after changing width, stacked portrait, narrow windows, toolbar reachability and dark contrast. Pencil response still needs separate on-device evaluation.

### Writing controls and space

- Implemented on the reading branch: collapsible palette, per-pair divider settings, Follow book shortcut, pinned pen menu and shared calligraphy guide editor. See [ADR 005](ADR/005.md).
- Added readingSplitTest and saved-pen assertions to the domain harness. Added testFloatingToolsCollapseAndReturn for future UI runs. Native build monitoring stays with the owner. Verify on iPad that switching from a pinned writing pen to Parallel and back leaves the zoom, passage and divider unchanged.

### Page settings

- Implemented on the reading branch per [ADR 007](ADR/007.md). Current-page paper, size, guides, template actions and future-page defaults share one sheet. Applying a finish to every page requires confirmation.
- Pending owner acceptance on iPad. Check both scopes from the notebook and beside a book. Confirm that changing defaults leaves existing notes untouched, resizing can be undone, and an explicit template retains its own layout.

### Reading, writing and library integration

- Implemented on the reading branch per [ADR 005](ADR/005.md) and [ADR 006](ADR/006.md). Added rotating continuous ink, pair-specific zoom, layout presets, optional automatic tool hiding and Book and notes from Continue.
- The shelf scrolls past Continue and book search results in short windows. Page search excerpts include the matching text. A failed return from Capture can be retried.
- Added testWritingLayoutGivesNotesMoreSpace for future UI runs. On iPad check brief dots, long pauses, rapid strokes, stacked portrait, zoom after reopening, exports and library navigation. Follow the [candidate device checklist](Release-Notes.md) and [writing protocol](Writing-Feel-Plan.md).
- Local Swift 6.0.3 on Linux in Swift 5 mode completed the full domain harness with exit code 0 and 208 PASS lines. Coverage includes independent divider positions and zoom, search excerpts, legacy ink, rotating hulls, prediction isolation, erase, reopen, paper defaults and undo. All changed Swift sources passed frontend parsing. The Apple SDK build, UI tests and physical acceptance remain unverified.
