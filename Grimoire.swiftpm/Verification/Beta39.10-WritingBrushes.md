# Grimoire Integrated Beta 39.10

Build 74 adds **Write → Brushes** in the regular editor and in Writing Zoom. Select an imported Procreate or Krita brush to start writing on a **Brush handwriting** layer. The first brush starts at its imported size up to 6 pt, within the preset's supported range. **More → Writing brush settings** adjusts size and opacity. The width is saved with the layer. **Pen → Use pen** returns to a vector ink or PencilKit writing layer.

New pages created while writing with a brush inherit the brush and width. Selecting a different brush keeps the existing strokes and uses the new style for subsequent strokes. Krita eraser and smudger presets act on a textured handwriting layer.

## Verification

- The domain harness verifies layer targeting, preservation of ordinary drawing and vector layers, switching brushes, undo and redo, package reopen, recognition eligibility and pixel-copy metadata. The app Swift sources and package manifest pass syntax checks.
- On iPad, write with a Sketch V2 graphite brush and a Procreate brush, including in Writing Zoom with auto-advance. Compare light and firm strokes and look for the expected grain. Switch brushes, erase, switch back to Pen, add a page, undo and reopen the notebook. Check texture, layer selection, new-page inheritance and PDF or PNG export.
- Apple SDK compilation and native Pencil, Metal, and Writing Zoom behavior still require device validation.
