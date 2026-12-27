# Moving work into and out of Grimoire

For an editable copy of one notebook, choose **Export → Editable notebook**.
For a migration including the books and their reading state, use **Portable backup**.
Keep the original until the restored pages, links and books have been checked.

| Format | Import | Export | What survives and what changes |
| --- | --- | --- | --- |
| Portable backup folder | Restore from Files | Library backup, or a copy made by Automatic backups | Current notebooks, saved recognition, readable books and reading state, page templates, sigils, correspondence tables, fonts, brushes, assets and supported preferences. Backups made before 1.1 have no templates, sigils or tables. Existing preference keys take precedence on restore. Revision history stays on the original device. |
| Editable notebook JSON | Grimoire and supported legacy exports | One notebook | Includes hidden layers, ink and the date each stroke was written, page settings, cover image and source IDs. Linked books and local preferences travel separately. |
| PDF | Read a book or make annotation pages | Full notebook or page range | Existing PDF content is a background when annotating. Export renders pages with paper. Original layers and Grimoire links lose editability. |
| EPUB | Read, reflow, select and cite | None | Passage links refer to the imported book. Reflow can change typography and page boundaries. |
| PNG | Image insertion | Page, transparent artwork or 16-bit output | One image. Transparent output excludes paper, PDF backgrounds and attachments. Higher output depth cannot recover missing detail. |
| SVG | Supported paths | Separate ink outlines, imported paths or geometry | Each choice exports only its named content. Unsupported clipping and blending can prevent export. Brush dynamics do not transfer. |
| Markdown ZIP | None | Current page | Unzip and keep Page.md beside assets/page.png. Eligible text and quotes are editable. Ink and painting appear in the PNG. Text covered by other layers may still appear. Source links need Grimoire and matching IDs. |
| Brush archives | .brush, .brushset, .kpp and .bundle | Originals via portable backup | Imported brush behavior depends on supported brush properties. Compare pressure, texture and grain on the device. |

## Appearance and desks

A duplicate inherits the source notebook's cover preference under its own ID.
Cover styles and desk layouts are library preferences. They restore to a clean
library via portable backup. A restore into a populated library does not merge
individual desk or cover entries inside an existing preference. Spaces are the
exception: a restore adds the ones this iPad doesn't have and leaves its own names
and suggestions as they are. A reference
continues to target its original notebook and page IDs, including after a
conflict is resolved by making a separate copy.

## Evidence and remaining checks

The mixed-media fixture in NotebookExportCompatibilityTests.swift combines
translucent paint, ink, text, a linked quote and a hidden group. It checks JSON
and package equality, dimensions, ink SVG, Markdown escaping and passage links.
An independent librsvg render of the fixture's ink SVG produced a nonempty
450 × 630 image at the reader's default resolution.

On iPad, export the fixture to Files. Open PDF and PNG in separate readers,
check page range and paper, and compare the transparent PNG over dark and light
backgrounds. At 150 DPI the 360 × 504 point fixture should give 750 × 1050 pixels.
Unzip Markdown, open it in another editor and follow the passage link. Restore
a portable backup into a clean library and check the reading position, desk
links and brush appearance. Repeat with existing preferences and verify they
are retained. Layered PSD is deferred until layer structure, masks, opacity
and blending can be checked in an independent editor.
