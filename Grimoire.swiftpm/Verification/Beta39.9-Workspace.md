# Grimoire Integrated Beta 39.9

Build 73 adds the **Write | Draw** switch. A notebook remembers its tool set. On the same page, Write targets handwriting and Draw can return to the previously selected drawing layer. Use the Pen menu for fine, medium and broad widths. Writing Zoom returns to the prior page layout when closed. Previously saved Writing Zoom layouts open in Write.

The page counter opens Pages from either tool set. Narrow windows use a notebook picker and a More menu. Brushes, Layers and Pages use opaque backgrounds. The Brush Library shows the selected brush and collection result counts and uses a picker on narrow windows. Layer row actions include properties, masks, clipping, isolation and group operations.

## Verification

The Swift 5 domain harness covers legacy mode restore, preferred and topmost writing layers, and hiding or excluding linked layers. The iOS-target app sources and package manifest passed syntax checks. Apple SDK type checking and native visual and input acceptance are pending.

1. Open a notebook with both an imported textured drawing layer and vector ink. Draw, switch to Write, add handwriting, choose a pen width and undo. Return to Draw and verify the expected layer and brush. On a page with only paint, confirm Write offers **Add writing layer**, then undo adding it.
2. In Write, open Writing Zoom from single page, scrolling and spread, then close it and verify the original layout. Open two notebooks and set different tool sets. Switch tabs, close and reopen the app, and check the tool sets and pages. Use Pencil squeeze and double-tap in both modes.
3. In portrait, landscape and narrow Split View, reach Library, notebook picker, Pages and More. Check both control handedness settings, larger text, VoiceOver selection announcements, focus mode and Reduce Transparency.
4. Import both Sketch V2 collections, search for an existing brush and for a miss, select a preset, open Studio and return to the browser. Check the selected name and matching counts. In Layers, check visibility, properties, masks, clipping, reorder and group collapse. Verify that a tap outside a browsing panel dismisses it.
