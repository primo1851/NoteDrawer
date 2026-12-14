# Beta 39.23 writing workspace review

## Baseline audit

- `GrimoireApp` starts `DomainWorkspace`. The legacy `NotebookWorkspace` is outside the active flow.
- Write placed the popover on Pen and removed the separate nib picker from the compact toolbar. The narrowest toolbar scrolled horizontally. Add page lived in navigation. The guide toggle already committed through the page edit action and exposed its state to VoiceOver.
- Pinned saved brushes already used `BrushSwatch`. The other preset rows drew a width capsule. The existing editor owns pinning, renaming, ordering, and deletion.
- The page area owns canvas composition. The header is a sibling. The rail is already opt-in and Page only already uses the canvas's two-finger hold callback.
- The Build 88 deterministic harness includes writing preset decoding, writing layer selection, calligraphy ruling, storage, undo, and manuscript workflow cases. The Beta 39.1 result file is historical evidence for its own revision.

## Review scope

The Write toolbar uses a single set of controls in measured groups. Pen resumes the current writing tool and the Nib button opens its picker. Guides visually indicate visibility and retain their existing edit action. Add page uses the existing page creation action. Lasso, redo, Writing Zoom, and Layers remain available through More. Brushes and Colors stay direct. The Write rail yields below 980 pt and retains the stored preference. Page only adds an accessibility escape through the existing focus state.

The picker lists existing pinned presets, built-in pen widths, and a separate management entry. The vector and PencilKit swatches use a fixed sample path with a capped preview diameter. Imported brushes continue through `BrushSwatch`. These swatches show the preset on a sample path and do not measure pressure or tilt fidelity. Debug fixtures cover 1180, 820, 600, and 400 pt and include dark and accessibility text variants. They use sample presets in memory.

## Verification

- The source comparison found six changed files and no deletions. Canvas construction and content selection, Pen activation, preset application, and page creation matched the source archive. The engine, domain, and storage source files matched byte for byte. `git diff --check` and forward and reverse patch applicability checks passed.

- The documented domain command, `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/main.swift -o /tmp/grimoire-verification`, exited 127 because `swiftc` is absent. The harness did not run.
- The manifest syntax check, `swiftc -swift-version 5 -frontend -parse Package.swift`, exited 127 for the same reason. Swift source syntax and type checking remain pending.
- `xcodebuild -list` exited 127. This Linux workspace has no iPadOS SDK or simulator. Native before-and-after screenshots could not be captured.

## Physical iPad acceptance

- W2. On an 11-inch iPad in landscape, portrait, and Split View, resume with Pen, open and dismiss Nib, select a pinned preset, write with Pencil, and toggle Guides both ways. Verify VoiceOver labels and selected state, the management transition, and tap targets at accessibility text sizes. Reflow while zoomed and verify the same page, layer, tool, and reading position.
- W3. Enter Page only and use the stationary two-finger hold to turn pages, add a page, and restore the toolbar. Verify VoiceOver escape, finger double-tap width fit, and Pencil double-tap separately. Confirm a new page inherits the intended setup and survives save and reopen.
- Q1. Compare light and firm Rusty Nib strokes and upright and tilted Sketch V2 strokes with the baseline. Compare fresh, reopened, and exported strokes. Check supported barrel roll, navigation without stray ink, undo and redo, and a 30-second writing session on the same device.
- Build the original and updated packages on Apple hardware and capture the same notebook, page, mode, appearance, and window widths for comparison. Record iPad model, OS, Pencil, revision, and results before advancing.
