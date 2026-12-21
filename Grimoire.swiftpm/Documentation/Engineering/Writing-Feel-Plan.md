# Writing feel · E21.2 and E21.3

Implemented on the reading branch with physical acceptance pending. Code baseline [5660ee1](https://github.com/primo1851/NoteDrawer/commit/5660ee18206f568f580a08133d3338284c16f521). The original sequence below records the design. See [ADR 006](ADR/006.md) for the implemented format and compatibility limits.

## What the writer should be able to do

Write a small line of everyday notes beside a book, switch to a broad pen for a crisp heading, then return to the same pen and writing position. The Pencil supplies every letter, terminal and join. The calligraphy reference informs stroke quality only. Exclude automatic lettering, flourishes, global handwriting correction, new gesture bindings and changes to page breaks.

Start with the existing 2.4 mm Parallel pen, fixed 40° edge, solid ink, optional five-nib Textura guides. Compare 1.5 mm at notebook scale. Keep the current everyday pen and the user's previous settings intact. These are trial settings, subject to iPad feedback.

## Implementation sequence

### 1. Establish the baseline and reproduce gaps

Extend the existing pen section of `Verification/main.swift`. Use synthetic points in page coordinates with known timestamps. Replay a dot, long edge-parallel and perpendicular strokes, a diamond, repeated verticals, an oval, a tight zigzag and a short cursive join. Vary point spacing, speed, pressure and zoom. Run the same paths through current and proposed code. Save baseline measurements before changing defaults.

In `Sources/Core/Domain/VectorBrushProfile.swift`, `VectorNib.polygons` emits a rectangle at each sample but connects only the centers of the two nib edges. Exactly parallel motion makes that connecting polygon zero-area. Reproduce with two samples separated by more than a nib width. Assert coverage at the midpoint and across cross-sections along the full stroke. A width formula alone cannot detect this gap.

### 2. Make the fixed nib continuous first

- In `PenFeel.swift`, construct a new Parallel profile with the existing width and angle presets. Try a 0.5 mm minimum hairline converted using the same page units as the nib width. Encode the resulting thickness ratio. Compare readability at 1.5 mm before fixing the minimum. Keep pressure-independent width and solid opacity for this trial.
- In `VectorBrushProfile.swift`, for fixed orientation, sweep the full rectangular footprint by taking the convex hull of both endpoint rectangles per segment. Preserve positive winding and single-sample marks. Process each streak band separately. Keep it incremental per pair. For rotating nibs, subdivide large changes along the shortest angular path before sweeping. Check tight turns for unintended filled counters.
- Exercise all four widths and 30°, 40°, 45°. Parallel passes must remain continuous at sparse and dense sampling. Perpendicular width must equal the selected width within 1% in page space. Doubling display zoom must leave saved geometry unchanged. Compare live paths, committed ink, reopen, erase, PDF and image export.

### 3. Isolate roll and prediction

`Sources/Features/Canvas/VectorInkView.swift` already processes coalesced touches and predicts a temporary tail. The current `NibRoll.zero` is static. Move calibration into pen/session state and keep relative rotation local to each stroke. Fixed ignores roll. Relative starts at zero on the first real sample of every stroke. Follow barrel uses the grip calibrated on pen selection. Keep these settings per pen. Fall back to fixed when roll is unavailable.

Unwrap radians across ±π, filter separately from position, freeze above 80° altitude and resume without a jump. Predicted samples use copies of all mutable state. Hover uses the same resolver without setting the stroke origin. Correct estimated roll by sample index during the active stroke, rebuilding affected geometry. Discard stale updates after commit or cancellation. Persist resolved roll in existing sample units. Test wraparound, missing values, two windows, cancellation and prediction on/off. Identical real input must produce identical committed samples.

### 4. Preserve corners and everyday writing

Extend `InkStabilizer.filter` in `PenFeel.swift`. Estimate direction using real movement in screen points, skipping stationary noise. Trial a 35° turn threshold and reduce smoothing near deliberate turns. Trial lighter smoothing under 0.25 pressure for pressure-sensitive pens only. Tune minimum cutoff and speed response together using the existing Steadiness control. Keep the raw lift endpoint already supplied by the view. Retain intentional taper on compatible pens. Check whether later curve interpolation rounds corners before changing it.

At 0.5×, 1× and 2× zoom, compare 60 and 120 Hz synthetic traces. Require corner displacement below 0.5 screen point, lower RMS lateral error than raw slow wobble, and less than one display pixel of movement between the final confirmed preview and committed broad-nib outline. Exclude speculative points from that comparison. If everyday loops flatten, retain the previous everyday filter until retuned.

### 5. Integrate without shrinking the page

Use the existing floating pen control in split and expanded views. Tap the selected pen to access width, angle, rotation and Steadiness. Show a small disposable test area using the actual ink pipeline. Keep guides in Page settings with a shortcut from the pen. Do not add a permanent panel. Keep existing presets available. Changing the pen must leave the divider, page, zoom and reading passage alone.

## Release and rollback

Follow [ADR 006](ADR/006.md). Land each step with its tests. Run the Linux domain harness and unsigned Xcode device build on the feature branch. Skip simulator runs. Check compatibility fixtures before a single integrated TestFlight candidate on the configured release branch. Keep the new profile opt-in until physical Pencil acceptance.

On the same iPad and page, compare the installed baseline and candidate using the same zoom, pen width and paper. Write “minimum”, “illuminate” and a fast personal note, then add a diamond and an oval. Repeat beside the book and expanded. Check hairlines, corners, lag, palm contact, undo, eraser return and passage restoration. Use Smoothness check for dropped frames and lift processing over three runs of 30 strokes each. Investigate a repeatable regression before release. Lift processing does not measure Pencil-to-screen latency. Record device model and Pencil capabilities, and mark untested roll behavior pending. Keep writing samples on device.

If the candidate fails, revert new stroke creation to the previous profile and filter. Keep decoding and rendering both versions. Never rewrite stored ink to roll back a preference.

## Built-in pen review (KAN-85, 20 Dec 2026)

Reference: the imported HH Parallel Pens. Their width barely moves with pressure (0–5.5%),
there are no tapers or speed effects, and the nib follows the Pencil's lean (azimuth, −90°).
Values below are from `PenFeel.radius`, `landing` and `taperEnd`; "width" is the share of the
chosen size from the lightest to the firmest touch.

| Pen | Width under pressure | Start | End | Verdict |
|---|---|---|---|---|
| Parallel | 100%, fixed | full | none | Steady, as the reference. Added Tilt (nib follows the lean) and a 1.25 screen-point hairline floor. |
| Fineliner | 88–100% | full | none | Steady. No change. |
| Ballpoint | 78–100% | full | fast flick | Steady enough for notes. No change. |
| Pencil | 60–100%, wider tilted | full | fast flick | Shading is the point. No change. |
| Fountain | 55–100%, +12% slow | soft in Natural | fast flick | Expressive by design. No change. |
| Dip | 6–100% | soft in Natural | fast flick | Hairline to swell by design. No change. |
| Sketch | 25–100% | 3 widths to land | fast flick | Expressive by design. No change. |
| Inker | 70–100% | none | fast flick, light | Made steady to match the HH reference (KAN-97). Saved strokes keep their shapes. |

What changed: the Parallel pen's Tilt mode and visible hairlines (KAN-11). The steady pens
were already within the reference's spirit; flattening the expressive ones would remove what
they are for. Still open for the owner on the iPad: rate each pen against the HH brushes,
decide Tilt vs Fixed as the Parallel default (KAN-19).

## Stroke timing (KAN-79, 20 Dec 2026)

Vector ink already saves each stroke as its timed centerline, not as an outline: every
sample keeps position, width, pressure, altitude, azimuth, roll and the Pencil's own
timestamp, and the outline is rebuilt from the samples whenever it is drawn. On lift the
stroke is thinned (`PenFeel.simplify`), which drops in-between samples but never moves or
re-times the ones it keeps, and the end taper changes widths only. So no format change is
needed for replay (KAN-51) or audio sync (KAN-50), and old notebooks are untouched.

Limits: the Pencil's timestamps count from when the iPad started, so they order strokes within
a session but not across days; replay uses stroke order and each stroke's own duration.
Thinning means old notes cannot be re-smoothed from the full raw input; keeping that would
roughly triple the ink's size, which is not worth it today. `strokeTimingTest` guards all of
this.

### The day each stroke was written (21 Dec 2026)

A stroke also saves `written`, the date and time it was begun, to the second. Living ink (1.1)
needs it: iron gall darkens over the days after it is written, and only a saved date can say how
old a stroke is. It is saved now so that ink written before 1.1 can age too.

- The date is optional and the format's version is unchanged. Ink from before it has none, and
  counts as long dry. An older build opens dated ink normally; if it then saves that layer, the
  dates in the layer are lost and nothing else changes.
- Erasing, moving, copying, splitting at the gutter or the foot of a page, and editing a stroke
  as a curve all keep the original date. New curves, figures and guided lines get their own.
- Nothing shows the date yet. It adds about 20 bytes to a stroke that takes several thousand.
- Pencil (PencilKit) ink has its own date from Apple, and raster paint has none.
`strokeWrittenDateTest` guards all of this.
