# Third-party notices and license review

Review date: 14 December 2026, build 97 (0.2.0). Repeat before each public release and whenever `Package.swift`, `project.yml` or bundled resources change.

## Code

Grimoire has **no third-party code dependencies**. `Package.swift` declares no package dependencies and `project.yml` links no external frameworks. The app uses only Apple system frameworks: Foundation, SwiftUI, UIKit, PencilKit, PhotosUI, UniformTypeIdentifiers, CryptoKit, Metal and MetalKit, Vision, PDFKit, Core Image, Core Graphics, ImageIO, QuartzCore, Compression, simd and os. These are covered by the Apple Developer Program License Agreement and need no notice in the app.

## Bundled resources

| Resource | Where | Status |
| --- | --- | --- |
| App icon | `Sources/Assets.xcassets/AppIcon.appiconset` | Drafted for this project in this repository. |
| Illustrated covers (Botanical, Alpine, Woodland, Celestial) | `Sources/DesignSystem/IllustratedCover.swift` | Drawn in code for this project (14 December 2026). They replace embedded JPEG covers that were not the owner's and could not be distributed. |
| Fonts | none bundled | System fonts only. |
| Brushes | none bundled | Users import their own; imported files stay on the iPad and are never redistributed by the app. |
| Test fixtures (`Verification/KritaFixtures`, `Verification/VectorFixtures`, `Verification/Evidence`) | repository only | Not part of the app bundle. |

## File-format compatibility

Grimoire reads Procreate (`.brush`, `.brushset`) and Krita (`.kpp`, `.bundle`) brush files that the user supplies, and PDF and SVG documents. It implements these readers itself and ships none of those products' code or assets. Product names are used only to describe compatibility.

## Result

No license notices are required in the app for build 97. All bundled artwork is original to the project.

The replaced cover JPEGs were removed from the repository's history on 14 December 2026: every earlier commit was rewritten to carry the code-drawn covers instead, so commit IDs before that date changed. GitHub can keep serving unreferenced old objects by direct ID until its own clean-up; the owner can ask GitHub Support to purge them.
