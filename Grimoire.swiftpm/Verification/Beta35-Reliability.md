# Beta 35 — Reliability

Baseline: 34.1, including Pencil cursor contact tracking. No renderer or notebook schema change.

- Serial background writer coalesces not-yet-written revisions, submits immediately after transactions, and updates status only on the workspace actor. Explicit saves and switching notebooks flush through a serial barrier. UI may still block during explicit flush, import, export and cleanup. Termination before a queued write completes may lose the newest edits.
- On opening a valid manifest, recover a newer complete matching revision if its pages and assets validate. Corrupted manifests still use explicit recovery to a separate copy. Atomic file writes are not a power-loss durability guarantee.
- Settings > Storage > Clean unused page files validates all retained revisions first and removes only unreferenced UUID JSON page files. Historical revisions and PDF assets are not pruned.
- Backup v2 adds OCR records for current pages and Grimoire preferences. Existing preferences and notebooks are not overwritten. Historical snapshots, active tabs and session undo history are not included. Backup v1 can still be imported.
- PNG/PDF now report unsupported visible group/vector layers, non-normal blends and detected rendering failures rather than silently delivering a partial file. Reference overlays are deliberately omitted. Native rendering and export fidelity still need device verification.

Device checks: draw rapidly then switch notebook; background and reopen; inspect save status; export a PDF and PNG with multiple supported layers; back up and restore to a fresh Playgrounds project; verify imported brushes and OCR remain present. Test cursor tracking separately, unchanged from 34.1.

Verification: platform-independent tests executed on Linux Swift; source syntax parsed. No iPadOS SDK or Metal compiler available.
