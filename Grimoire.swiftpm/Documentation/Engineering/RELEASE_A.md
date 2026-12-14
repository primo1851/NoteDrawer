# Release A implementation contract
## Workstreams
A01 domain: stable UUIDs and ordered layer trees; validate references, finite coordinates, no cycles. A02 commands: single serialized mutation path, inverse or before/after delta, one stroke per transaction; undo/redo must not cross notebooks. A03 persistence: immutable revision snapshots, atomic commit pointer, recovery and legacy migration. A04 composition: dynamic raster/ink/vector/image/group layers, opacity, visibility, ordering and transforms; selected layer receives input. A05 viewport: document-space transforms, centroid anchoring, fixed/infinite pages, scroll, fit and spread clipping. A06 design: semantic tokens and adaptive panels. A07 library: folders, covers, templates, tabs and page ordering. A08 workspace: context tools, movable toolbar, dock/floating panels, focus. A09 integrate validated basic Metal and PencilKit; keep advanced brush integration for B. A10 regression and migration.
## Acceptance workflows
1. Create folder, notebook, cover, template and pages; reopen and verify IDs and order.
2. Draw, write, import image, create/reorder layers, undo and redo; reopen and edit each content type.
3. Mix fixed and infinite pages; pan/zoom/rotate, fit, scroll and navigate spreads; verify coordinate accuracy and cross-gutter clipping.
4. Move toolbar, change theme, dock/float panels, focus and exit; restore preferences after restart.
5. Force-close after completed edits; recover journaled transactions; restore checkpoint as new revision.
6. Import P06/M1.1 snapshot; preserve all pages, content, opacity/order and selected page; source remains unchanged.
7. Switch tabs and notebooks in both orientations; verify independent history and responsive input.
## Release gate
All workflows pass on target iPad; deterministic tests pass; no known critical data loss; document export/backup verified. M1.1 regression included. Unsupported tools hidden behind feature flags. No claim of native compilation from Linux syntax checks.
