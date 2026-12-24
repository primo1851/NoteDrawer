# Document format (proposed)
Self-contained .grimoire package: manifest.json (schema version, notebook ID), notebook.json (ordered page IDs, sections, settings), pages/<UUID>/{metadata.json,layers.json,strokes.bin,objects.json,raster/}, spreads/, assets/, thumbnails/, history/, recovery/. Exact binary encoding pending M0.

Stable UUIDs for notebook, page, layer, object, asset and link. Fixed pages store physical dimensions and raster resolution; infinite pages use sparse signed tile coordinates and export bounds. Spread owns shared artwork with page clipping on individual export. Layer tree supports raster/vector/ink/image, masks, groups and blend properties. Raster anchors have persistent IDs and geometry. Linked assets resolve by ID/version; copies get independent IDs. Define missing-asset behavior before implementation.

Packages are authoritative; SQLite index rebuildable. Persist relationships in packages. Atomic commits with journal and checksums; recover last valid checkpoint plus committed journal. Autosave background snapshots; version restore creates new checkpoint. Undo is distinct from history; raster undo uses tile deltas. Schema migration, backup, retention and corruption handling require tests. Cloud sync deferred; do not assume conflict resolution exists.

Scanned paper pages (ADR 015): the picture is the page's PDF background, one PDF of one page whose size is the page's own, and the optional page field `scan` marks it. Pages that haven't been added to a notebook wait in `Scans waiting`, outside every package.
