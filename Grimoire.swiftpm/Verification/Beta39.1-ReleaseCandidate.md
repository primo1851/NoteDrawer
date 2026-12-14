# Grimoire Integrated Beta 39.1 release candidate

Build 65 closes the integrated source pass for milestones 37–43. The bundle identifier, iPadOS 17 deployment target and editable document format are retained. Back up notebooks with the previous build before upgrading.

Cross-gutter input now assigns a shared ID to the page-local fragments. With **Cross-gutter ink** enabled, turn on **Erase shared stroke** and tap either visible fragment with Apple Pencil to erase the whole stroke in one undoable edit. This applies to strokes drawn with build 65 or later. Use the page’s existing vector eraser for earlier strokes and masked fragments. Swipe the spread heading or use the previous and next buttons to turn a spread. Precision controls wrap on narrow screens, and guided input cancels an in-progress stroke if the drawing area resizes.

Vector merge rejects a clipping base with dependent layers. Manual and automatic handwriting recognition now use the same structured background task. A cancelled recognition cannot publish its result.

## Verified in this build

- 109 regression groups passed on Linux with Swift 6.2.4 using the package’s Swift 5 language mode. The domain suite compiled and ran to completion. The results file lists each passing case.
- The Swift compiler parsed the app sources and package manifest. AppleProductTypes is unavailable in the Linux toolchain. Native type-checking, compilation and launch require Xcode or Swift Playgrounds.
- The archive was checked for file integrity and compared with the workspace.

## Final iPad acceptance

| Milestone | What to verify |
| --- | --- |
| 37 · Vector-first foundation | Edit and erase curves, save and reopen, and compare SVG dimensions and editable paths. |
| 38 · Professional layers | Reparent clipping chains, transform a grouped pixel selection, and compare canvas, PNG and PDF for nested masks and blend modes. |
| 39 · Writing and precision | Check writing-window advance, recognition cancellation, Pencil guide placement and physical measurements. |
| 40 · Notebook experience | Test editing both pages, shared-stroke erase and undo, heading swipe, custom paper and cover, and rotation and Split View. |
| 41 · Connected knowledge | Follow links across notebooks, delete and restore a target, then verify linked assets and portable backup. |
| 42 · Drawing quality | Use the test notebook on both target iPads. Record Pencil latency, frame times, memory and compositor time. Compare dry, wet and smudge brushes, shaped erasers, tilt and barrel roll. |
| 43 · Export and recovery | Inspect color profiles, transparency, PDF page sizes and retained vectors. Interrupt writes, simulate low storage on a test notebook and restore a portable backup into a clean install. |
| 1.0 · Final validation | Pass the native build, clean install, upgrade, VoiceOver and Dynamic Type checks on the primary iPad and an older supported iPad. |

The test notebook and full walkthrough are in Beta39-Integrated.md. In the Playgrounds package, open Grimoire.swiftpm and run the app on iPad. On a Mac, compile the domain harness from the package root with `swiftc -swift-version 5 Sources/Core/Domain/*.swift Verification/main.swift -o /tmp/grimoire-verification`, then run `/tmp/grimoire-verification`.
