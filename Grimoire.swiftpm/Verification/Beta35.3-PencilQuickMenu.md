# Beta 35.3 — Pencil squeeze quick actions

Baseline: Beta 35.2. Bundle version 51, same app identity and notebook format.
- Default squeeze mode is now Quick actions (new preference key, old direct actions remain available in Settings).
- Six independently configurable ordered slots, including Empty. Slot configuration persists in UserDefaults and is eligible for portable preference backup.
- Use Apple Pencil squeeze hoverPose location first, then current hover or position captured during the same squeeze. Coordinates are converted from the interaction view through its UIWindow to a noninteractive overlay reference view. No per-hover SwiftUI state updates. Center fallback if unavailable. Position clamps to visible workspace.
- Squeeze is ignored during pencil contact or an active transform; existing tap-outside browsing panel overlay retained. No renderer or document schema changes.
- Uses existing menu opacity and Reduce Transparency accessibility preference.

Verification: 61 platform-independent test groups; Swift syntax and archive integrity. iPadOS SDK not available here. On-device checks: squeeze in center and all four corners, zoom/rotate, continuous/spread views, hover outline disabled, squeeze without hover, customize and reopen, select or dismiss with Pencil without leaving a mark, compare fast handwriting against 35.2. Apple Pencil Pro squeeze requires supported hardware and iPadOS 17.5+.
