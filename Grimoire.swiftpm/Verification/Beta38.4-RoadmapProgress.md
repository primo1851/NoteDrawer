# Beta 38.4 roadmap progress

Build 63 continues milestones 37–40 from Beta 38.3.

- Vector lasso tests the rendered ink sweep and SVG path geometry, including filled interiors. Path curves use bounded subdivision. Partial vector erasure continues to give the first surviving fragment the original ID.
- SVG files with compatible physical width and height import at their declared size, centered on the page. Files without both physical dimensions still fit the page. Incompatible physical aspect ratios report an error.
- Group moves carry the clipping chain with the selected layer. Pixel lasso on a drawing, ink or image child uses local layer coordinates and leaves a hidden editable original when converting drawing or PencilKit content.
- Writing zoom offers optional advance after Pencil lift near the right edge. The manual controls remain available. Enable automatic indexing in Handwriting recognition to index a page after a pause in drawing. Existing results for the same artwork are preserved.
- Notebook tools can show the current tracing reference in a floating panel. Drag the panel by its title. The presentation choice is session-only.

## Checks to run

Run `swiftc Sources/Core/Domain/*.swift Verification/main.swift -o /tmp/grimoire-verification` from the package root and execute the resulting binary. Added regression cases cover clipping-chain moves, nested pixel selection, vector intersections, physical SVG scale and writing-window advancement.

On iPad, verify layer effects and PNG/PDF parity, then test auto-advance near the right and bottom edges, recognition cancellation when switching notebooks, retention of corrected text, and drawing around a floating reference in portrait and landscape. Swift compilation, domain execution and iPad checks are pending.

Interactive precision tools, spread editing, object links, linked assets, calibrated brush fidelity, export and recovery acceptance, and 1.0 validation remain open.
