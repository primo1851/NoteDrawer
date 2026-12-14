# Grimoire Integrated Beta 39.5

Build 69 separates the SwiftUI notebook canvas bridge from the UIKit drawing surface. The bridge receives every setting and callback from the notebook workspace. It has no default literals. The ZIP contains a distinctly named Swift Playgrounds project for a separate import.

Build 68 showed Playgrounds parser errors next to valid callback declarations. The combination of a missing fallback argument and an unused Boolean is consistent with a malformed expression in generated App Preview code. Native confirmation is pending.

For the device check, open Grimoire Beta 39.5.swiftpm, hide App Preview with the Show Preview button, then tap the triangle Run App button. Test the full-screen app before reopening App Preview. Keep the previous project and its notebook data available.
