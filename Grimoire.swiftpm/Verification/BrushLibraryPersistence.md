# Beta 20 — Imported brush library persistence

Original .brush and .brushset files are copied into Documents/ImportedBrushsets, validated before publication, and reopened on demand using the current importer. Multiple collections can be retained; identical imports reuse the stored file, and different same-name files receive a numbered suffix. The last opened archive name is stored in AppStorage. Existing native StudioBrushes are unaffected. Prior temporary imports cannot be recovered by this version. A different Swift Playgrounds project/app container is not guaranteed to share Documents or AppStorage; keep the original archive as a backup. No changes to brush rendering, notebook format, or canvas DPI.

Foundation storage tests pass on Linux; native iPadOS file provider access, SwiftUI panel and cross-project persistence remain unverified.
