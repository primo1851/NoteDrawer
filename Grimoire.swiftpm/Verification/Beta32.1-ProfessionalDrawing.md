# Beta 32.1 — professional drawing follow-up (milestone 30)

Baseline: complete Beta 32. Retains its incremental notebook storage, portable backups, notebook tools, prior brushset library and 300 DPI settings. Package build 41, same app identifier. No Xcode project.

## Changes
- Actions > Export page PNG (16-bit): separate opt-in output. Advanced layers are rendered directly to shared RGBA16Float Metal textures, read without the display quantization, and tagged as encoded sRGB. The page is composited in a half-float linear sRGB or linear Display P3 Core Graphics context; the opaque page is encoded as a 16-bit PNG in the chosen output profile with DPI metadata. Output is rejected if ImageIO silently emits 8-bit PNG. Existing 8-bit export remains available. Linear-light composition may differ from the legacy screen preview. Basic raster, PencilKit and imported image sources retain their original precision; group and vector layers are explicitly unsupported by this new path. Export is synchronous, may require substantial RAM, and can fail on allocation or unsupported bitmap formats. Native wide-gamut brush painting and high-precision live cross-layer display are not implemented.
- Wet strokes record an optional smoothWetSampling flag. New strokes use bilinear pigment pickup; earlier strokes with absent flags use their original nearest-neighbor pickup. Wet paint and smudge now preserve existing alpha when alpha lock is selected. Erasing under alpha lock is intentionally blocked. These are approximate native pigment models, not the Procreate engine.
- Tag the advanced Metal display as sRGB and convert new UIColor picks to the same working color space. Existing stroke RGB numbers are not migrated. Replacing legacy wide-gamut interpretations with an explicit sRGB profile may change displayed color on some devices.
- Compare native brush settings directly instead of repeatedly serializing embedded textures to JSON at Pencil-down and canvas update. No on-device performance claim.

## Verification
Run `swiftc Sources/Core/Domain/*.swift Verification/main.swift -o /tmp/grimoire-verify && /tmp/grimoire-verify` from the package root. 45 PASS lines (some combine several checks). New tests cover transfer curves, 16-bit encoding/header detection, premultiplied wet interpolation and alpha-preservation math. Swift source and manifest parsed. Linux has no iPadOS SDK or Metal compiler: actual export encoding, output orientation, color profile, GPU pipelines, memory, pressure feel and compilation must be tested on device. Exact Procreate equivalence, real wide gamut brush painting, fully high precision live page compositing and advanced wet media remain unresolved.

## Suggested device checks
1. Export an A4 page with a low-opacity gradient and textured brush, check 2480 x 3508 at 300 DPI and 16-bit sample depth. Repeat in Display P3. Compare page orientation and masks against 8-bit export.
2. On an advanced layer draw two differently colored swatches; activate alpha lock and smudge across them and their transparent edge. Verify the edge stays intact, undo/redo, save/reopen.
3. Open existing notebooks and verify legacy wet strokes match their original appearance. Use same brush in Grimoire and Procreate at equivalent size and opacity to compare. Back up before changing application containers.
