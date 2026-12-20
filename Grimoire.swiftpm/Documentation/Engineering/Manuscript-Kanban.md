# Notebook 1.0 Kanban

> **Status, 20 December 2026: historical.** The work listed here is done or was replaced by the epics in [Development-Roadmap.md](Development-Roadmap.md). Open work is tracked on the [KAN board](https://primodevtest.atlassian.net/jira/software/projects/KAN/boards/1). Nothing below is pending unless the board says so.


Build 89, Beta 39.24. Move a story to Done after its acceptance check passes on the intended platform. Record device model, OS, Pencil, build number, source revision, result, and evidence. A failed check returns the story to In progress. Keep at most two stories in progress.

| Story | State | Implementation and acceptance check |
|---|---|---|
| W1 · Named writing setups | Verify on iPad | In Page setup, save Body hand, set it as the default, customize the title page, and add another page. Compare paper, texture, nib, ink, and ruling after reopen and backup restore. |
| W2 · Pen and guides | Verify on iPad | Resume writing with Pen, use the nib picker for a pinned brush, and hide or show guides. Check the same workflow in Split View. In Edit calligraphy guides, select each practice hand, customize letter height, cancel once, then apply and reopen. Verify nib width, margins and guide visibility. |
| W3 · Fullscreen page turns | Verify on iPad | Enter Page only, hold two fingers, add a page, go back, then restore the toolbar. Check VoiceOver escape and both finger and Pencil double-tap. |
| W4 · Practice-sheet export | Verify on iPad | Export one page as PDF and Page PNG with guides off and on. Compare the guides with on-page ruling at two output resolutions; verify the source stays editable. |
| O1 · Notebook sections | Verify on iPad | Create, rename and reorder two sections, move a bookmarked linked page, undo, reopen, and remove a section. Confirm its pages appear in Unfiled. |
| O2 · Notebook outline | Verify on iPad | Tap the active notebook tab, or use More → Notebook outline. Collapse a section, find a named page, open it, and check the thumbnail rail. |
| O3 · Link and return | Verify on iPad | Zoom and pan in single-page view, follow a cross-notebook link via Links and backlinks, then use Back to previous passage. Repeat across layouts and after the target has moved or been deleted. |
| Q1 · Pen fidelity | Needs device | Compare light pressure and broken edges with Rusty Nib, then upright and tilted strokes with both Sketch V2 sets. Compare fresh, reopened and exported strokes. |
| Q2 · Storage and recovery | Verify on iPad | Portable backup and package tests cover setup and section identity. Verify interrupted saves, Files handoff, restoring a copy and upgrading an existing notebook on device. |
| Q3 · Usability and performance | Needs device | Write multiple pages and revisit a linked passage in a representative long notebook. Check portrait, landscape, Split View, large text, VoiceOver and handwriting search. |
| Q4 · Candidate freeze | Backlog | After device acceptance, record the exact source revision, test evidence and open issues. Freeze only after data loss and core writing blockers are resolved. |
| N1–N3 · Standalone native beta | In progress, first milestone | Build and sign the packaged build 93 baseline in Xcode, transfer a copy of a Playgrounds notebook, then verify an in-place TestFlight update preserves it. Track implementation and acceptance in [GRI-500](Unified-Workspace-Backlog.md#gri-500--standalone-ipad-beta-e1). |

## Technical decisions

Page setup copies the actual nib definition, paper settings, optional image, and ruling. Applying a setup adds an empty writing layer; earlier strokes retain their original representation. A named default applies to new pages. Explicitly choosing a paper template takes precedence for that page. Untouched notebooks inherit from the preceding page as in build 87.

Sections organize existing pages by stable ID. Ordering sections affects the outline; the original notebook page sequence continues to drive page turns and exports. Deleting a section removes membership only. Document changes use notebook undo and revision storage.

The export option applies to Notebook PDF and Page PNG and starts off on each export. The practice sheet uses the saved ruling geometry even when the writer has temporarily hidden the on-screen guides.

## Writing workspace review

W2, W3, and Q1 retain their existing device acceptance status. The visual foundation and writing toolbar changes and their verification limits are recorded in [Writing workspace review](../../Verification/Beta39.23-WritingWorkspaceReview.md). Guides, Page setup, and later design phases remain at the review gate.

## E4 verification

The [build 89 acceptance record](../../Verification/Beta39.24-E4.md) identifies the tested archive, automated results and outstanding iPad checks.
