# Grimoire Integrated Beta 39.8

In build 72, open **Brush Library → Import** and choose the original `.bundle` file. The Sketch V2 and Sketch V2 with TILT collections each contain 16 presets.

The importer maps bundled graphite patterns and supported pressure and tilt curves to Grimoire's textured brush engine. Eraser and deposit-free smudge presets activate their tools on a textured drawing layer. Color smudge and grain behavior are approximations. GIH tips use the first frame, and some Krita sensors and secondary masks are outside this conversion.

## Verification

- Swift 6.2.4 ran 112 domain regression groups in Swift 5 mode. The full app source parsed for the iOS target and the package manifest parsed.
- The production ZIP reader and PNG metadata parser ran on both original bundles using system zlib for decompression on Linux. Each archive yielded 16 readable presets and all referenced resources. Each contained 14 presets with grain, two erasers, four color-smudge presets and a three-frame GIH tip. The referenced PNG assets also decoded on Linux.
- On iPad, import each bundle through Files and confirm that 16 presets appear in each collection. Try a graphite brush with light and firm pressure, then compare upright and angled strokes with a tilt preset. On the same textured layer, try an eraser and a deposit-free smudger. Reopen the notebook and check the saved strokes. Native compilation, Files handling, Pencil interaction and visual fidelity are pending.
