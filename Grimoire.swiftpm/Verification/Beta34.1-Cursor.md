# Beta 34.1 — Pencil tracking hotfix

- Observe actual Pencil contact independently of hover and brush stabilization. The observer stays passive and does not cancel or claim drawing touches. Hover termination cannot hide the active contact cursor; contact termination hides the ring until the next hover event.
- Responsive stroke tracking defaults to enabled under a new preference key. The positional filter is bounded by 1–4 screen points, taking canvas and layer zoom into account; this is a mathematical bound on stabilization, not total input-to-display latency. Disable in Settings to compare the prior unbounded stabilization behavior.
- Only cancellation of the active Pencil touch terminates raster drawing.
- No artwork format, storage, brush import or shader changes.

## Device checks
1. Write continuously with an imported brush, watching the cursor before contact, during contact and after lifting.
2. Repeat at high zoom, in single-page and writing/continuous modes.
3. Check that finger panning and undo/redo do not interrupt active Pencil drawing, and that tap-outside panel dismissal still works.
4. Compare Responsive stroke tracking on/off. Turn off Pencil cursor (hover and contact) if the ring is unwanted.
5. If the actual ink still trails the Pencil, compare dry ink vs wet brushes and report which brush, zoom and canvas mode. GPU latency is not established by the host tests.

Linux verification: 53 PASS lines from platform-independent regression tests; Swift source and manifest syntax parsed. UIKit gesture routing, native SDK compilation and Metal runtime are not verified here.
