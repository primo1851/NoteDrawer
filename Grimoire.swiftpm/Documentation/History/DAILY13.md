# Daily Beta 13 — Print resolution and texture quality

- New pages are A4 portrait, 210 × 297 mm, with 300 DPI (2480 × 3508 px).
- Page coordinates remain in points at 72 per inch; strokes, transforms, and geometry do not change when DPI changes.
- Pages panel exposes physical dimensions, pixel dimensions, and 72/150/300 DPI choices.
- Existing decoded pages without DPI retain their dimensions and former 72 DPI export scale. Existing explicit legacy migration preserves 768 × 1024 points. Upgrade DPI manually without moving artwork.
- Both basic and advanced Metal surfaces render at the target pixel dimensions for export. PNG uses exact rounded pixel dimensions and requests DPI metadata through ImageIO. PDF preserves physical page bounds and renders raster/ink layers at selected DPI. Vector/group export remains incomplete.
- Live Metal drawables use target resolution for one A4 raster layer; preview resolution is reduced when visible raster layer count exceeds a 12-million-pixel combined target. This is a preview budget, not a total GPU memory guarantee. Full resolution export is independent of preview resolution. Legacy pages without explicit DPI keep automatic drawable scaling.
- Advanced shape and grain textures request mipmaps and linear mip filtering. Fine brush size controls now reach 0.5 pt. Mip filtering may slightly alter existing textured art at some scales. No claim of matching proprietary Procreate rendering modes.
- Export allocation is bounded by 8192 pixels on either dimension and 16 million pixels overall. Existing proof-export error markers and limitations remain; high-resolution rendering may increase memory/latency.

Verification: Linux Swift frontend syntax parse and executable platform-independent domain regression suite, including A4 pixel count, preview budgeting, DPI round-trip and legacy dimensions. Native SwiftUI/UIKit/Metal compilation, PNG metadata output, rendered pixels, and device performance have not been verified. Back up notebooks before upgrading.
