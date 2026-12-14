# Combined Beta 29–30

Full project based on Beta 28. No existing features intentionally removed.

## Connected notebooks
- Actions > Page connections and tags: comma-separated tags, outgoing page links, backlinks, clickable local graph (up to 10 immediate neighbors), candidate search.
- Tags are included in global search. Links use notebook/page UUIDs. Notebook JSON backups retain them; self-notebook links remap when importing a copy. Cross-notebook links need the target notebook to exist under its original ID. Missing targets are displayed, not silently deleted.
- Actions > Reusable assets: save a copy of a selected non-group layer; insert independently editable copies with new layer IDs. Source coordinates retained. Library stored separately (up to 100 entries and 100 MB encoded). No linked instances or portable asset-library backup yet.

## Professional drawing
- Advanced raster layer properties > Alpha lock. New dry strokes record the lock flag and use premultiplied source-atop blending in Metal, including uniform/glaze mask composites. Lock does not retroactively change old strokes; eraser and smudge input is blocked while locked, wet brush deposition becomes dry. Unlock for normal behavior.
- Layer properties > Import grayscale mask: white reveals, black conceals; alpha-aware luminance. Mask is separately stored and removable, stretched across layer bounds, max 2048 px longest edge. Canvas uses a CALayer mask; export and OCR use destination-in compositing. Mask painting and group masks are not implemented.
- Actions > Predictive brush preview: temporary UIKit predicted touch samples for dry advanced brushes only, up to four samples and 35 ms. Prediction is excluded from saved dabs, history, export, and completed-stroke cache. Default on; switch off to compare. Random jitter may differ from actual samples. No measured latency improvement claimed.
- Lasso transform previews actual dry/ink artwork after a drag ends or slider changes, before Apply. Does not yet preview art continuously during drag. Alpha-locked, wet or erased stroke sequences remain restricted to whole-layer transforms.
- Advanced raster readback explicitly tags sRGB. This is not full profile-aware or wide gamut compositing.

## Verification
35 platform-independent regression groups compiled and executed on Linux; see Beta30-results.txt. All Swift source and package syntax parsed. No iPad SDK available here: native type checking, Metal compilation, UIKit/Pencil prediction, mask orientation/export, and UI interactions require device validation. Pixel-level lasso, paintable masks, full page 16-bit color/profile management and exact Procreate fidelity remain unresolved. No major toolbar redesign. Existing notebooks and brushes retain optional backward-compatible fields, but old builds may ignore new data; back up before upgrading. Keep Swift Playgrounds storage-container migration in mind.
