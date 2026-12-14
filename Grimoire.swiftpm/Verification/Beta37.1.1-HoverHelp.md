# Beta 37.1.1 — Hover descriptions

Baseline: Beta 37.1. No artwork, rendering, brush or notebook format changes.

- Main toolbar, document navigation, drawing sidebar, Actions rows and tabs, squeeze actions, layer controls, brush browser, color swatches, gallery and writing controls now have hover descriptions.
- SwiftUI `onHover` (Apple Pencil/pointer UI hover) starts a cancellable 450 ms dwell. Exiting the control hides the description and cancels pending presentation. No additional tap or drag gestures are installed.
- A root preference overlay displays the label without intercepting touches, using an adaptive light/dark system background and a clamped placement in display points. The settings sheet and knowledge/asset sheets receive separate hosts. Text labels and accessibility hints identify annotated controls.
- Settings > Appearance > Hover descriptions defaults to on; persisted with other Grimoire preferences. The canvas brush hover cursor is independent.
- Standard system menus, dialogs and unannotated text controls retain native behavior. Disabled controls and controls inside UIKit-backed lists/navigation bars may have platform-specific hover limitations.

Verification: Swift source/package parse passed; 72 platform-independent PASS groups including two new hover placement and description coverage checks. Native SwiftUI type checking, Pencil dwell events, visibility inside native containers, dynamic type and actual iPad behavior are not verified in this Linux environment.
