# Beta 28 — Intelligent notebooks

Full Swift Playgrounds project based on Beta 27. App identity, notebook schema, brushes, renderer and default 300 DPI remain unchanged.

## Device test
1. Open a notebook, draw a few words in English or Portuguese using a PencilKit handwriting layer and an imported brush on a drawing layer.
2. Actions (wrench) → Recognize handwriting → Recognize this page. Choose language if needed. Check recognized text, correct it and tap Save corrected text to search index.
3. Copy text or Add as editable text layer. Original ink must remain. Undo should remove only the added text layer.
4. Actions → Search all notebooks; search a distinctive word, including an accent-insensitive query, then open its result. Test a different notebook.
5. Edit a visible ink stroke. The old recognition entry should no longer match; re-recognize the page. Navigation and changing typed text should not invalidate the recognition result.
6. Index all pages in this notebook. Already indexed pages in the selected language are skipped. Check counts and try cancelling between pages. Reopen the app and search again.

## Design and limits
- On-device Vision VNRecognizeTextRequest, accurate mode, runtime supported-language check. Recognition is manually initiated; all-notebook search reads previously recognized text. No automatic stroke-by-stroke OCR.
- Recognition renders visible top-level raster and PencilKit layers at bounded resolution, without PDF backgrounds, images, paper lines or typed layers. Drawings may be misrecognized, especially handwriting in unusual styles; review text. Groups are not yet rendered by this path.
- Original artwork is not replaced. Conversion inserts a standard centered text layer; layout reconstruction is not supported.
- Sidecar recognition-v1 JSON files use atomic writes and SHA-256 fingerprints of the relevant visible artwork. A changed drawing excludes the old text from search until re-indexed. Sidecars are not included in portable JSON backup or undo history.
- Search builds an in-memory metadata index when opened, with disk reads on a worker task. It does not yet use SQLite or automatic background indexing. Six-tab notebook limit still applies to opening results.
- Recognition prepares image data using UIKit/Metal on the main actor; Vision inference is run off the main actor. Cancel stops further pages and discards the current result, not necessarily an in-flight Vision request.
- Swift syntax, domain compilation and regression checks ran on Linux. Apple Vision, Metal, UIKit, native SwiftUI typechecking and device performance remain unverified.
