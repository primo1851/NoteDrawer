# Grimoire Daily Beta 24 — notebook tabs and continuous editing

Complete Swift Playgrounds application based on Beta 23. Existing brush renderer, library, PDF import, page export and notebook format retained.

## New functionality
- Up to six open notebook tabs; reopen a saved notebook from the library or create a new one with the + tab.
- Tab IDs and last active notebook persist in UserDefaults; each open tab retains its own edit history during the process lifetime. Closing a tab does not delete its notebook. Switching or creating a notebook is blocked if saving the current notebook fails.
- Continuous editing mode from the notebook bar or Actions menu. Scroll with a finger; the page nearest the scroll position becomes active. Tap a preview to select it explicitly; draw with Pencil on the active page. Single-page mode remains available for free pan, zoom and rotation. The continuous view uses one live canvas, inactive pages use rendered previews (up to 1024 pixels) to limit GPU pressure. Not a multi-page live GPU canvas; cross-page strokes are not supported. Zoom/rotation remain available in single-page mode only.
- Page-specific callbacks update the intended page even after page navigation, rather than writing to the selected page. Callbacks from an inactive notebook are discarded. Invisible layers are not interactive.

## Test on iPad
1. Create two notebooks, draw on each, switch tabs, undo on each independently, close and reopen a tab. Relaunch: check tab order and saved artwork. Undo history is session-only.
2. Create a three-page notebook, enable continuous editing, finger-scroll between pages and draw with Pencil. If a page is still showing a preview, tap it to activate before drawing. Check page navigation, PDF backgrounds and undo.
3. Return to single-page view and verify zoom/pan/rotate and existing brush behavior. Test both orientations and large PDF imports.

## Verification
23 platform-independent regression groups executed under Swift 6.2.1 on Linux. All Swift sources and Package.swift parsed. Native iPadOS type checking, Metal runtime, scroll gesture routing, performance and visual quality not verified. No changes to brush rendering or document schema. Saved tabs/brush libraries depend on retaining app storage across Swift Playgrounds project upgrades. Back up notebooks before upgrading.
