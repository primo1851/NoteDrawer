# Beta 26 — Krita preset import

Full application based on Beta 25. Native independent Swift implementation, not a port of Krita GPL code.

## Supported initial subset
- `.kpp` PNG text metadata (tEXt, zTXt, iTXt) containing preset XML.
- `.bundle` ZIP collections (up to 512 presets, 96 MB compressed converted mask/preview budget), with bundled PNG and grayscale GBR v2 tips (up to 2048 pixels).
- Pixel (`paintbrush`) engine; procedural circular/elliptical and rectangular default or Gaussian masks, basic dimensions, ratio, static rotation, spacing, opacity and flow. Auto-spacing is approximated. Standalone presets requiring external tips must be imported in a bundle with the tip.
- Simple pressure sensor curves for size, opacity and flow. Wash maps approximately to Grimoire glaze; Build-up maps to per-stamp accumulation. No claim of exact Krita equivalence.
- Original files stored in the existing archive store; converted brush copies may be edited/saved in Brush Studio. Unsupported engines/tips are rejected or reported as skipped, and several partially mapped properties are reported in Studio. Not every unsupported property is detected.
- Existing Procreate brushes retain the previous flow behavior (no pressure-flow curve by default).
- Nominal pixel diameter is converted to logical points at the default 300 DPI; this is a provisional mapping.

## On-device test
1. Open the full app; Brush Library > Import > select `Grimoire-Krita-Sample-Ink.kpp` or `Grimoire-Krita-Sample.bundle` (synthetic examples, not exported from Krita). The bundle has two supported presets and one intentionally unsupported engine.
2. Select Sample Ink, draw with light and heavy pressure; open Brush Studio to view/edit settings. The elliptical tip has a fixed rotation.
3. Select Sample Texture from the bundle and draw on the same advanced layer. Check existing Procreate brushes and reopen the imported collection after app restart.
4. Verify saved notebook, undo/redo, PDF/PNG and archive persistence on device.

## Verification
From project directory on Linux: `swiftc Sources/Core/Domain/*.swift Verification/main.swift -o /tmp/grimverify && /tmp/grimverify`. The tests exercise metadata parsing, XML, pressure flow, mode mapping and masks; compressed PNG payload is decompressed by Python zlib as a reference, not Apple Compression. Full native UI, ImageIO, ZIP conversion, Compression and Metal are unverified. Sample fixtures are synthetic.

## References
- https://docs.krita.org/en/reference_manual/resource_management/paintoppresets.html
- https://docs.krita.org/en/reference_manual/brushes/brush_settings/opacity_and_flow.html
- https://docs.krita.org/en/reference_manual/brushes/brush_settings/brush_tips.html
- https://srcdoc.krita.maou-maou.fr/structKisPaintingModeOptionData.html
- https://docs.krita.org/en/reference_manual/resource_management.html
