# Beta 35.4 — Contextual panel handoff

Baseline: Beta 35.3 archive; bundle version 52. Same application identity, document schema and drawing engine.

- Quick actions retain a workspace-space Pencil hover anchor when opening Brushes, Colors, Layers or Pages. Each panel centers on that anchor, clamped to its own dimensions and the available workspace; a larger panel can shift inward at edges.
- No-hover squeeze keeps the workspace-center fallback through the transition. Direct squeeze modes for Brushes and Colors also use contextual placement.
- Ordinary toolbar panels retain top-right placement. Outside taps, explicit close actions and notebook/page changes clear contextual state. Tool-only shortcuts do not retain the anchor.
- Existing translucency and Reduce Transparency support retained. System sheets (e.g. full Brush Studio, Settings, mask editing) are not floating browsing panels and retain their current presentation.

Verification: 62 platform-independent regression groups passed, Swift source and package syntax parsed. Native SwiftUI layout, Pencil input and Metal execution require iPad testing. Test squeeze at center and corners, open each of the four menus, tap outside, reopen via toolbar, test direct squeeze modes, and compare drawing latency to Beta 35.3.
