# Stroke geometry and brush engines in open-source drawing software

Scope: perfect-freehand (and how tldraw and Excalidraw use it), Krita (stabilizer, smoothing, sensors, texture, Sketch brush), libmypaint, and Inkscape's calligraphy tool. Everything below comes from reading source code in shallow clones taken on 2026-12-17:

- perfect-freehand at `176e00f2`
- Krita at GitHub mirror `53c31c60`
- libmypaint at `d5a88fbe`
- Inkscape at GitLab `5ee9fcf0`
- tldraw and Excalidraw at their `main` and `master` heads

Links point at the default branches. Line numbers can drift. Formulas are copied from code, not from documentation. Items marked "Inference" are my own reasoning, not something stated in a source.

Grimoire context, from the assignment and a quick look at `Grimoire.swiftpm/Sources/Core/Domain/PenFeel.swift` and `VectorBrushProfile.swift`:

- input stabilization: a one-euro `InkStabilizer`, with a trial "turn term" that lets corners over 35° through
- nib: a broad Parallel nib with Fixed, Relative and Follow-barrel angle modes, and a 0.5 mm minimum hairline
- width: nib × |sin(direction − angle)|
- pressure: a gamma curve, `0.45 + 0.55·p^γ`, with γ clamped to 0.25–4
- storage: a vector outline per stroke
- pencil grain: a texture masked by the stroke

---

## 1. perfect-freehand: how points and pressure become an outline polygon

### Takeaway
perfect-freehand runs a two-pass CPU pipeline:

1. `getStrokePoints` smooths the input with a lerp ("streamline").
2. `getStrokeOutlinePoints` offsets each point left and right by a radius. The radius comes from pressure (`size·easing(0.5 − thinning·(0.5 − p))`) and is multiplied by an eased taper.

Corners sharper than 90° get a round semicircular cap, not a miter. The result is a polygon that crosses itself. It is meant to be filled with the nonzero winding rule or unioned. It does not produce sharp corners or a nib shape.

### Cited findings
- **Streamline** is a fixed-factor lerp toward each new input: `t = 0.15 + (1 − streamline)·0.85` and `p_i = lerp(p_{i−1}, input_i, t)`. With `last: true`, the final raw input point is used as-is, so the stroke ends exactly at the pen-lift point. — [getStrokePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokePoints.ts), [constants.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/constants.ts)
- **Start of the line:** points are dropped until `runningLength ≥ size`, "to avoid noise". The code has an open `TODO: Backfill the missing points so that tapering works correctly.` — [getStrokePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokePoints.ts)
- **Short inputs:**
  - A two-point input is expanded to five lerped points "to help avoid 'dash' lines for strokes with tapered start and ends".
  - A one-point input gets a second point at offset (1, 1).
  - — [getStrokePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokePoints.ts)
- **Default pressures:**
  - The first point defaults to pressure 0.25 (`DEFAULT_FIRST_PRESSURE`), "to prevent fat starts, since drawn lines almost always start slow".
  - Later points default to 0.5.
  - — [constants.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/constants.ts)
- **Radius:** `radius = size · easing(0.5 − thinning·(0.5 − pressure))`.
  - Thinning ranges from −1 to 1. Negative thinning makes the line thicker under lower pressure.
  - With `thinning = 0`, the radius is `size/2`.
  - The minimum radius is 0.01.
  - — [getStrokeRadius.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeRadius.ts), [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- **Simulated pressure** (velocity → pressure):
  - `sp = min(1, distance/size)`
  - `rp = min(1, 1 − sp)`
  - `p = min(1, p_prev + (rp − p_prev)·sp·0.275)`
  - Fast movement means thinner ink. `RATE_OF_PRESSURE_CHANGE = 0.275`. — [simulatePressure.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/simulatePressure.ts)
- **Initial pressure** is a running average over the first 10 points, `acc = (acc + p)/2`, which also prevents fat starts. — [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- **Taper:**
  - `taper: true` means the taper distance is `max(size, totalLength)`. A number gives the taper distance directly.
  - Strength is `min(startEase(L/taperStart), endEase((total − L)/taperEnd))`.
  - The default start easing is `t(2 − t)`. The default end easing is `(t−1)³ + 1`.
  - A tapered end gets no cap: the outline just meets the last point.
  - Points within 3 px of the end are skipped (`END_NOISE_THRESHOLD`).
  - — [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts), [constants.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/constants.ts)
- **Caps:**
  - The round start cap uses 13 segments.
  - The round end cap uses 29 segments and sweeps 1.5 turns (3π) "to handle sharp end turns correctly".
  - Flat caps use offsets of 0.5 and 0.51, or 0.99 and 1.0, to avoid degenerate edges.
  - The code uses `FIXED_PI = π + 0.0001` to work around browser rendering bugs.
  - — [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- **Offset direction** at a regular point is `perp(lerp(nextVector, vector, dot(vector, nextVector)))·radius`. This is a cheap bisector-like normal. — [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- **Point density:** a left or right outline point is added only if it is more than `(size·smoothing)²` (squared distance) from the previous one. Higher smoothing therefore means fewer outline vertices. — [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- **Sharp corners:** if `dot(vector, prevVector) < 0` or `dot(vector, nextVector) < 0` (a turn of more than 90°), the code draws a 13-segment semicircle around the point on both sides and skips normal offsetting. The code comment says: "Considering saving these and drawing them later? So that we can avoid crossing future points." — [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- **Output order:** `left + endCap + reverse(right) + startCap`. The README says: "By default, the polygon's paths include self-crossings." It recommends `polygon-clipping` `union` to flatten them. — [README](https://github.com/steveruizok/perfect-freehand/blob/main/README.md)

### How tldraw uses it
tldraw keeps a forked, allocation-free copy of the algorithm in `packages/tldraw/src/lib/shapes/shared/freehand/` (core.ts, svgInk.ts, getStrokeOutlinePoints.ts). It differs from upstream in the following ways.

- **Presets** — [getPath.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/draw/getPath.ts):

  | Preset | size | thinning | streamline | smoothing | easing |
  |---|---|---|---|---|---|
  | Real pen | `1 + strokeWidth·1.2` | 0.62 | 0.62 | 0.62 | `PEN_EASING(t) = 0.65t + 0.35·sin(πt/2)` |
  | Mouse (simulated pressure) | — | 0.5 | `modulate(strokeWidth, [9,16] → [0.64,0.74])` | 0.62 | easeOutSine |
  | Solid | — | 0 | — | — | — |
  | Highlighter | — | 0 | 0.5 | — | — |

- **Ingest** — [core.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/shared/freehand/core.ts):
  - Raw points within `size/3` of the first point are removed, and their maximum pressure is folded into the first point. This keeps a hesitant pen-down from making a blob while preserving the pressure that came with it.
  - Trailing points within `size/3` of the last point are collapsed into the last point.
  - When a stroke is complete and streamline > 0, the last input is duplicated so the lerp converges onto it.
- **Real-pressure smoothing:** real pressure is low-pass filtered by distance, `p = min(1, p_prev + (z − p_prev)·min(1, d/size)·0.275)`. Pressure therefore changes slowly when the pen moves slowly. Initial pressure is warmed up over the first `5·size` of length. — [core.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/shared/freehand/core.ts) (`computeRadii`)
- **Short strokes:** if the total length is under `size` and pressure is real, every point gets the maximum pressure. If the total length is under 1, the same happens in ingest. This avoids dots that look like they carry no pressure. — [core.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/shared/freehand/core.ts)
- **Corners ("elbows"):** svgInk cuts the stroke into partitions at elbows and renders each partition separately — [svgInk.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/shared/freehand/svgInk.ts) (`partitionAtElbows`):
  - If `dot(prev, next) < −0.8` (a turn of more than about 143°), the point is always an elbow. The elbow vertex uses the raw input point, not the streamlined one, "for swooshiness in fast zaggy lines".
  - If `dot > 0.7` (a turn of less than about 46°), the point is not an elbow.
  - In between, the point is a hard elbow if `(|p_i − p_{i−1}|² + |p_{i+1} − p_i|²) / meanRadius² < 1.5`, that is, if its neighbours are close relative to the stroke radius.
- **Storage:** points are stored per segment, base64-encoded with a z (pressure) component (`b64Vecs.decodePoints`). The outline is regenerated from them. — [getPath.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/draw/getPath.ts)

### How Excalidraw uses it
- Variable-width freedraw calls upstream `getStroke` with these settings: `simulatePressure` from the element, `size = strokeWidth·SIZE_FACTOR`, fixed thinning and smoothing, streamline from the element, easeOutSine easing, and `last: true`. — [packages/element/src/shape.ts](https://github.com/excalidraw/excalidraw/blob/master/packages/element/src/shape.ts)
- The element stores `points`, a parallel `pressures` array and a `simulatePressure` flag. The outline is recomputed when rendering. — [shape.ts](https://github.com/excalidraw/excalidraw/blob/master/packages/element/src/shape.ts)
- Constant-width strokes use the `LaserPointer` geometry instead, with pressure pinned to 1. — [shape.ts](https://github.com/excalidraw/excalidraw/blob/master/packages/element/src/shape.ts)
- The code documents a quirk: under 3 px of length, the start cap is drawn around the first point from an outline point of the last one, so its reach is `sqrt(size² + 3²)`. — [shape.ts](https://github.com/excalidraw/excalidraw/blob/master/packages/element/src/shape.ts)

### Known limitations (from code and README)
- The outline crosses itself, so it needs nonzero fill or a union. — [README](https://github.com/steveruizok/perfect-freehand/blob/main/README.md)
- Corners over 90° are always rounded, so there are no miters and no diamonds. — [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- Detail is lost at both ends:
  - The first `size` of length is dropped, and the taper backfill is still a TODO.
  - The last 3 px are skipped.
  - — [getStrokePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokePoints.ts)
- Streamline is a constant-factor lerp, so lag does not adapt to speed. tldraw had to add raw-point elbows to get zig-zags back. — [svgInk.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/shared/freehand/svgInk.ts)
- The radius is round and isotropic. The library has no nib-angle concept.

### Inferences
- The `(size·smoothing)²` vertex decimation and the "drop until length ≥ size" start rule are tuned for whiteboard sizes. For small handwriting (a 0.5 mm nib, letters 3–5 mm tall), both thresholds would remove real detail. Grimoire should scale these thresholds to the physical nib size, not the stroke size.
- tldraw's elbow test is a ready-made, cheap rule for "is this a real corner or jitter?". The vertex counts as a corner when the turn is large **and** the neighbouring segments are short compared with the pen radius.

### Gaps
- I did not benchmark perfect-freehand or confirm its exact `SIZE_FACTOR` and `THINNING` constants in Excalidraw. I saw the constant names but not their values.

---

## 2. Krita: stabilizer, weighted ("dynamic") smoothing, finish line, pressure curves, tilt and rotation, canvas-fixed texture

### Takeaway
Krita has four smoothing modes, plus pixel-perfect: none, basic, weighted and stabilizer.

- **Weighted** is a Gaussian kernel over the recent path, measured by distance, not time. Its sigma changes with speed between a minimum and maximum distance, and a "tail aggressiveness" term makes the line catch up as pressure drops.
- **Stabilizer** is a fixed-size FIFO of samples, averaged uniformly. It is driven by a timer, has an optional dead-zone ("delay distance"), and has an explicit "finish line" that re-injects the last event until the queue converges on the pen-lift point.
- Pressure goes through one global cubic curve, sampled into a lookup table (LUT).
- Tilt and rotation are additive sensors.
- Texture is sampled at `dabCanvasPos mod patternSize − offset`, so it is anchored to the canvas.

### Cited findings — smoothing and stabilizer
- **Modes:** `NO_SMOOTHING`, `SIMPLE_SMOOTHING`, `WEIGHTED_SMOOTHING`, `STABILIZER`, `PIXEL_PERFECT`. The options include:
  - `smoothnessDistanceWeightedMin` / `Max`
  - `smoothnessDistanceStabilizer`
  - `tailAggressiveness`
  - `smoothPressure`
  - `delayDistance` / `useDelayDistance`
  - `finishStabilizedCurve`
  - `stabilizeSensors`
  - `useScalableDistance`
  - — [kis_smoothing_options.h](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_smoothing_options.h)
- **Speed-adaptive kernel width** (I believe this is the "dynamic" behaviour the brief refers to): `D = (1 − speed)·DistMax + speed·DistMin`, divided by zoom if "scalable distance" is on. Slow strokes are smoothed more and fast strokes less. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp) (`effectiveSmoothnessDistanceWeighted`)
- **Weighted algorithm.** The code comment calls it "a heavily modified version of an algo used in Gimp" and lists the differences: it "uses 'distance' instead of 'velocity', since time measurements are too unstable", the number of samples is automatic, and "'Distance' parameter stands for 3Σ". The algorithm — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp) (`paint`):
  - It needs more than 3 samples in the history.
  - `σ = D/3`.
  - Walking backwards from the newest sample, it accumulates path distance `S`. The weight is `w = (1/(√(2π)σ))·exp(−S²/(2σ²))`.
  - It stops when `w_newest / w > 100`.
  - The output is `x = Σw·x_i / Σw`, with pressure averaged the same way if `smoothPressure` is on.
- **Tail aggressiveness.** For each older sample whose pressure is higher than the next one's (pressure is falling toward pen-up), `grad = (p_i − p_{i+1})·40·tailAggressiveness·(1 − p_i)` and `distance += grad·3σ`. This inflates the apparent distance to older samples, so they lose weight and the smoothed point catches up to the pen as you lift. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp)
- **Segment interpolation** in basic and weighted modes uses cubic Bézier segments with tangents `(p_i − p_{i−2}) / max(1, Δt)`. If a tangent is zero, it falls back to a straight line. A 100 ms stroke-timeout timer flushes the curve. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp)
- **Speed estimate.** Krita "estimate[s] the sample rate of the tablet itself using the filtered mean accumulator", rather than trusting event timestamps. Repeated identical positions are ignored ("On Android, this happens all the time"). Speed is total distance divided by `n·meanΔt`, over at least 3 samples and a minimum tracking distance. — [kis_speed_smoother.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_speed_smoother.cpp)
- **Stabilizer start:** a queue of `N = max(3, round(stabilizerDistance))` copies of the first sample. Despite the name, the "distance" is a sample count; the code says "FIXME: Ugly hack, this is no a 'distance' in any way". A poll timer fires every `stabilizerSampleSize` ms. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp) (`stabilizerStart`)
- **Stabilizer output:** a uniform running average of the queue plus the current sample, `result = mix(k = (i−1)/i, ...)`. It covers position only, or all sensors (pressure, tilt, rotation) if `stabilizeSensors` is on. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp) (`getStabilizedPaintInfo`)
- **Time-based resampling:** the events sampler turns irregular tablet events into `elapsed/sampleTime` evenly spaced samples. Sample k reads `realEvents[floor(α·k)]` with `α = nEvents/elapsed`. When the pen is held still, the last event repeats, so the average keeps converging. — [kis_stabilized_events_sampler.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_stabilized_events_sampler.cpp)
- **Delay distance (dead zone).** If the sample is within `R = delayDistance/zoom` of the last painted point, nothing is painted. If the queue head has drifted, the whole queue is reset to the last painted point, so the line does not creep. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp) (`stabilizerPollAndPaint`)
- **Finish line.** In `stabilizerEnd`, if `finishStabilizedCurve` is on, Krita first flushes pending events. It then calls `addFinishingEvent(queue.size())`, which sets a time override so the next poll emits `queue.size()` copies of the last real event. The averaged line then runs all the way to the pen-lift position. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp), [kis_stabilized_events_sampler.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_stabilized_events_sampler.cpp)
- **Delayed paint helper:** a 20 ms timer that spreads each batch of stabilized points evenly over the time since the last batch, so they appear smoothly rather than in bursts. — [KisStabilizerDelayedPaintHelper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/KisStabilizerDelayedPaintHelper.cpp)
- **End of stroke for other modes:** `endPaint` calls `finishStroke()` for any mode except no smoothing. If nothing was painted yet, it paints a single dab at the last position, so a tap leaves a dot. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp)

### Cited findings — pressure, tilt, rotation, drawing angle, corners
- **Global pressure curve:** `KisCubicCurve(cfg.pressureTabletCurve()).floatTransfer(LEVEL_OF_PRESSURE_RESOLUTION + 1)` builds a LUT. `pressureToCurve(p) = interpolateLinear(p, LUT)`. — [kis_painting_information_builder.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_painting_information_builder.cpp)
- **Per-brush sensors:** each option, such as size, has its own curve per sensor. Sensors combine in one of five modes: multiply, add, max, min or difference (`m_curveMode` 0–4). — [KisCurveOption.cpp](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/KisCurveOption.cpp)
- **"PressureIn" sensor:** returns `info.maxPressure()`, the running maximum pressure in the stroke. This gives a monotone pressure that never drops back. — [KisDynamicSensors.h](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/sensors/KisDynamicSensors.h)
- **Rotation (barrel roll) sensor:** `value = rotation/180`, additive. — [KisDynamicSensors.h](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/sensors/KisDynamicSensors.h)
- **Tilt direction:**
  - `atan2(−xTilt, yTilt)`, plus a user `tiltDirectionOffset`, wrapped to [−π, π] and normalised to [0, 1].
  - A perfectly vertical pen snaps to a neutral 3 o'clock direction.
  - Tilt elevation uses `maxTilt = 60°`.
  - — [kis_paint_information.cc](https://github.com/KDE/krita/blob/master/libs/image/brushengine/kis_paint_information.cc), [kis_painting_information_builder.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_painting_information_builder.cpp)
- **Brush rotation and the canvas:** the rotation option starts from `−canvasRotation/360` and accounts for canvas mirroring, so a fixed angle stays fixed relative to the screen while the canvas rotates. — [KisRotationOption.cpp](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/KisRotationOption.cpp)
- **Drawing-angle sensor:** `0.5 + drawingAngle/(2π) + offset/360`. It has a **lock** mode: after the first dab, `lockCurrentDrawingAngle` freezes the angle for the rest of the stroke. — [KisDynamicSensorDrawingAngle.cpp](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/sensors/KisDynamicSensorDrawingAngle.cpp), [kis_paint_information.h](https://github.com/KDE/krita/blob/master/libs/image/brushengine/kis_paint_information.h)
- **Fan corners:** when rotation follows the drawing angle and "Fan Corners" is on, `paintLine` calls `paintFan` before each dab. It inserts extra dabs between the previous dab and the new one, stepping the drawing angle by `fanCornersStep` degrees, so a sharp turn sweeps the nib through the angle instead of leaving a gap. The UI tooltip calls it "Smoothing Drawing angle when a stroke is making a sharp turn". — [kis_paintop_utils.h](https://github.com/KDE/krita/blob/master/libs/image/brushengine/kis_paintop_utils.h), [KisDynamicSensorFactoryDrawingAngle.cpp](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/KisDynamicSensorFactoryDrawingAngle.cpp)

### Cited findings — canvas-fixed texture and the Sketch brush
- **Texture sampling:** for each dab, the texture patch is taken at `x = dabCanvasOffset.x mod patternWidth − offsetX` (and the same for y). The grain therefore belongs to the canvas, not the stroke. Overlapping dabs and strokes hit the same texels. — [kis_texture_option.cpp](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/kis_texture_option.cpp)
- **Texture options:**
  - A per-stroke random offset: `perStrokeRandomSource()->generate("texture_offset_x", 0, width)`.
  - Modes: multiply, subtract, lightness, gradient, height, linear height, and Photoshop-style height variants.
  - Parameters: scale, brightness, contrast, neutral point, invert.
  - The strength is a curve option, so pressure can drive it.
  - — [kis_texture_option.cpp](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/kis_texture_option.cpp), [KisTextureOptionData.h](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/KisTextureOptionData.h)
- **Sketch brush:** draws connecting lines from the current position to earlier stroke points. It connects when a random draw is at least `1 − density`, optionally scaled by `distance/thresholdDistance`. There are offset and "magnetify" options. This is a hatching effect, not a geometry stabilizer. — [kis_sketch_paintop.cpp](https://github.com/KDE/krita/blob/master/plugins/paintops/sketch/kis_sketch_paintop.cpp)

### Inferences
- A one-euro filter adapts by speed in time. Krita's weighted mode adapts by speed but measures the window in *path distance*, explicitly because timestamps are unreliable. On iPad, Apple Pencil timestamps are good, but coalesced and predicted touches arrive in bursts. A distance-measured window is more robust to that.
- Grimoire can copy Krita's finish line directly: on pen-up, feed the final raw sample to the one-euro filter until the output is within ε of it, or simply append the raw final point, as perfect-freehand's `last: true` does. Without one of these, the one-euro filter's lag leaves the ink short of where the pen lifted.
- Tail aggressiveness is a pressure-aware way to reduce lag only at the end of a stroke. Its analogue for a one-euro filter would be to raise `minCutoff` while dp/dt < 0 near lift.

### Gaps
- I did not find the default `stabilizerSampleSize` (ms), or confirm how `drawingSpeed` is normalised (the builder reads `maxAllowedSpeedValue` = 30). I also did not read Krita's separate Dyna tool (`plugins/tools/tool_dyna`), which may have mass and drag like Inkscape's.
- I did not trace exactly how the "height" texture modes combine pressure with the grain depth.

---

## 3. libmypaint: dab rendering, slow tracking, input filters

### Takeaway
MyPaint renders a stroke as discrete elliptical dabs.

- The number of dabs per event is `dist/actualRadius·dabs_per_actual_radius + dist/baseRadius·dabs_per_basic_radius + dt·dabs_per_second`.
- The pointer is low-pass filtered with exponential decay, either per event in wall-clock time (`slow_tracking`) or per dab (`slow_tracking_per_dab`).
- Speed and direction have their own exponential filters. The direction filter deliberately ignores 180° reversals.

### Cited findings
- **Exponential decay:** `exp_decay(T, t) = exp(−t/T)`, or 0 if `T ≤ 0.001`. Every filter applies `state += (target − state)·(1 − exp_decay(T, t))`. — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Slow tracking** (per event): `fac = 1 − exp(−100·dtime / slow_tracking)`, then `x = X + (x − X)·fac`. The range is 0–10 and the default is 0. The tooltip says "higher values remove more jitter… Useful for drawing smooth, comic-like outlines". — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c), [brushsettings.json](https://github.com/mypaint/libmypaint/blob/master/brushsettings.json)
- **Slow tracking per dab:** `ACTUAL_X += (X − ACTUAL_X)·(1 − exp(−step_ddab / slow_tracking_per_dab))`. This is time-independent, so it behaves the same at any event rate. — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Tracking noise:**
  - Gaussian noise of `σ = baseRadius·tracking_noise` is added to x and y.
  - The engine then skips `0.5·noise` of input length "to make tracking noise independent from input frequency".
  - — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Speed filters:**
  - `speed1_slowness` defaults to 0.04 (range 0–0.2); `speed2_slowness` defaults to 0.8 (0–3); `speed1_gamma` defaults to 4.
  - Speed is normalised by view zoom, and `norm_dist` is measured in brush radii.
  - — [brushsettings.json](https://github.com/mypaint/libmypaint/blob/master/brushsettings.json), [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Direction filter:**
  - It runs in dab-distance time: `T = exp(0.5·direction_filter) − 1`, with a default `direction_filter` of 2.
  - Before filtering the 0–180° `direction` input, the step vector is negated when that is closer to the old direction ("we don't care about 180 degree turns").
  - A separate `direction_angle` input covers 0–360°.
  - — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c), [brushsettings.json](https://github.com/mypaint/libmypaint/blob/master/brushsettings.json)
- **Attack angle:** `smallest_angular_difference(ascension, direction_360 + 90)`, the angle between where the stylus points and the direction of motion. — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c), [brushsettings.json](https://github.com/mypaint/libmypaint/blob/master/brushsettings.json)
- **Stylus inputs:** declination 0–90 and ascension −180–180 for tilt; declination x and y; `barrel_rotation` −180–180. — [brushsettings.json](https://github.com/mypaint/libmypaint/blob/master/brushsettings.json)
- **Elliptical dabs:**
  - `elliptical_dab_ratio` (1–10) and `elliptical_dab_angle` (0–180, default 90).
  - The actual angle subtracts the view rotation.
  - The dab count uses the ellipse metric: `yyr = (dy·cos − dx·sin)·ratio`.
  - — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Interpolation between events:**
  - Each dab step interpolates position, pressure, tilt, view and barrel by the fraction `frac = step_ddab/dabs_todo`. Angles use the smallest angular difference.
  - The fractional dab left over is carried in `PARTIAL_DABS`.
  - — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Late pressure:**
  - If `dtime > 0.1 s`, the new pressure is above 0 and the previous pressure was 0, MyPaint first issues a zero-pressure stroke_to at the new position. The comment reads: "Workaround for tablets that don't report motion events without pressure. This is to avoid linear interpolation of the pressure between two events."
  - `dtime > 5 s` resets the state.
  - — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Stroke threshold:** a stroke starts when `pressure > threshold` and ends at `≤ 0.9·threshold`. This affects only the "stroke" input, and gives hysteresis. — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Pressure gain:** `pressure_gain_log` (−1.8 to 1.8) multiplies tablet pressure by a constant. — [brushsettings.json](https://github.com/mypaint/libmypaint/blob/master/brushsettings.json)
- **Paper texture:** the `gridmap_x` and `gridmap_y` inputs wrap the canvas coordinate on a 256 px grid, scaled by `gridmap_scale`. The tooltip says they "Can be used to add paper texture by modifying opacity". — [brushsettings.json](https://github.com/mypaint/libmypaint/blob/master/brushsettings.json)

### Inferences
- The 180°-symmetric direction filter is exactly the right primitive for a broad nib. A flat nib has 180° symmetry, so Grimoire's `direction − angle` should be filtered on the doubled angle, or with MyPaint's flip trick. Otherwise a hairpin reversal swings the filtered direction through 90°, and the width spikes for a moment.
- Slow tracking per dab is a lag that depends on distance, not time. It suits handwriting because slow, careful letterforms are not over-smoothed just because time passes.

### Gaps
- I did not read `mypaint-mapping.c` in detail. MyPaint maps each input to a setting through per-input curves (piecewise linear in the MyPaint UI), but I have not verified the point limits in code.

---

## 4. Inkscape's calligraphy tool

### Takeaway
Inkscape simulates the pen as a mass on a spring with drag: force = pointer − pen position. The nib is a line segment.

- The nib angle is a blend, weighted by "flatness", of a fixed (or tilt-derived) angle and the direction perpendicular to velocity.
- Width = (pressure − velocity thinning) × width, with tremor added and a floor of 2% of width.
- The outline is the two nib endpoints. Each side is fitted separately with cubic Béziers every 8 samples and joined with caps.

### Cited findings
- **Parameter mapping** — [dynamic-base.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/dynamic-base.cpp):
  - `mass = 0.01·[0..100]`
  - `drag = 1 − 0.01·wiggle` ("drag is inverse to wiggle")
  - `angle` ∈ [−90, 90]
  - `thinning = 0.01·[−100..100]`
  - `tremor = 0.01·[0..100]`
  - `flatness = 0.01·[−100..100]`
  - `cap_rounding`, `usepressure`, `usetilt`, `abs_width`
- **Physics** — [calligraphic-tool.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/calligraphic-tool.cpp) (`apply`):
  - `mass_scaled = lerp(mass, 1, 160)` and `drag_scaled = lerp(drag², 0, 0.5)`.
  - `acc = (pointer − cur)/mass_scaled`, `vel += acc`, `vel *= 1 − drag_scaled`, `cur += vel`.
  - Points are normalised to the visible area's largest extent.
- **Jitter rejection:**
  - A move is discarded if `|force| < 0.5e−6`.
  - At the very start (`vel_max < 1e−5`), a move is discarded if `|force| < 0.5e−2`. This "prevents flips, blobs, and jerks caused by microscopic tremor of the tablet pen, especially bothersome at the start of the stroke".
  - — [calligraphic-tool.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/calligraphic-tool.cpp)
- **Nib angle:**
  - `a1` = the fixed angle, or with `usetilt`, `atan2(−xtilt, ytilt)`. It is negated when flatness < 0 and folded into (−90°, 90°].
  - `a2` = the direction perpendicular to velocity, flipped into the same half-circle as `a1`.
  - `new_ang = a1 + (1 − |flatness|)·(a2 − a1)`. At flatness = 1 the nib is fully fixed; at 0 it is always perpendicular to motion, which behaves like a round pen.
  - — [calligraphic-tool.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/calligraphic-tool.cpp)
- **Flip guard:** a move is discarded if `|newAngVec − angVec| / |vel| > 4000`. The code has a FIXME noting that velocity oscillating around the fixed angle can flip `new_ang` back and forth. — [calligraphic-tool.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/calligraphic-tool.cpp)
- **Width** — [calligraphic-tool.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/calligraphic-tool.cpp) (`brush`):
  - `w = (pressure·traceThick − lerp(thinning, 0, 160)·|vel|)·width`. Negative thinning makes fast strokes thicker.
  - Tremor: the left and right edges are moved independently by `N(0, σ)`, with `σ = tremor·(0.15 + 0.8w)·(0.35 + 14|vel|)`.
  - **Minimum:** `w = max(w, 0.02·width)`.
  - Edges: `p1 = brush + k·(w + tremL)·ang` and `p2 = brush − k·(w + tremR)·ang`, with `k = 50`, divided by zoom unless `abs_width` is on.
- **Fitting:** every `SAMPLING_SIZE = 8` points, or on release, each edge polyline is fitted with `bezier_fit_cubic_r` (at most 8 cubics, tolerance `0.1·w2d`). The tool then builds a closed path: edge 1, cap, reversed edge 2, cap (`add_cap` with `cap_rounding`). — [calligraphic-tool.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/calligraphic-tool.cpp), [dynamic-base.h](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/dynamic-base.h)
- **Built-in presets** — [preferences-skeleton.h](https://gitlab.com/inkscape/inkscape/-/blob/master/src/preferences-skeleton.h):

  | Preset | mass | angle | thinning | flatness | tremor | wiggle | cap rounding | pressure | tilt |
  |---|---|---|---|---|---|---|---|---|---|
  | Dip pen | 2 | 30 | 10 | −90 | 0 | 0 | 0 | yes | yes |
  | Marker | — | 90 | 0 | 0 | — | — | 1.0 | no | — |
  | Brush | — | 45 | −40 | 16 | — | 25 | — | — | — |
  | Wiggly | 0 | 30 | −30 | — | 18 | 50 | — | — | — |

### Inferences
- **The minimum hairline.** Inkscape's 2% floor only limits pressure and velocity thinning. Because the edges are `brush ± w·ang`, a stroke moving *along* the nib still collapses to zero area. Inkscape keeps a visible hairline in two ways:
  - flatness below 1 lets the nib turn toward perpendicular-to-motion (the Dip pen preset uses |flatness| 0.9, so 10% of the turn);
  - Bézier fitting and stroke rendering hide tiny slivers.
- **The same reasoning applied to Grimoire's width formula.** For a nib of length L and thickness t at angle φ to the motion, the swept width is exactly `L·|sin φ| + t·|cos φ|`. Using this formula instead of `max(0.5 mm, L·|sin φ|)` would make the hairline `t`, remove the kink at the clamp, and make the thick-to-thin transition physically plausible. `VectorBrushProfile.swift` already describes the nib as "a thin rectangle", so the geometry matches.
- Mass and drag give a natural overshoot and rounding at corners, which suits a wet brush. They are wrong for blackletter, where the corner should stay sharp.

### Gaps
- I did not read `add_cap` or the hatching code in detail.

---

## 5. Sharp corners (blackletter diamonds) versus jitter smoothing

### Takeaway
No engine here smooths uniformly *and* keeps corners by accident. The ones that keep corners detect them explicitly and switch geometry there:

- **tldraw:** raw-point elbows with a turn threshold plus a neighbour-distance test.
- **Krita:** fan corners for angle-driven nibs.
- **MyPaint:** the 180°-agnostic direction filter.
- **perfect-freehand:** rounds every corner over 90° on purpose.

### Cited findings
- **perfect-freehand:** for a turn of more than 90° (dot < 0), it inserts a round cap at the point instead of offsetting. — [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- **tldraw:**
  - A turn of more than about 143° always counts as an elbow, and the elbow uses the raw, unsmoothed input point.
  - A turn between about 46° and 143° counts as an elbow when `(d_prev² + d_next²)/r̄² < 1.5`.
  - Partitions are outlined separately, so each corner is a true vertex and is not lost to streamlining.
  - — [svgInk.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/shared/freehand/svgInk.ts)
- **Krita:** for rotation driven by the drawing angle, fan corners inserts intermediate dabs every `fanCornersStep` degrees across the turn. — [kis_paintop_utils.h](https://github.com/KDE/krita/blob/master/libs/image/brushengine/kis_paintop_utils.h)
- **Krita weighted smoothing** is isotropic Gaussian averaging with no corner preservation. The comment admits there is no quality parameter; the sample count is automatic. — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp)
- **MyPaint's direction input** ignores 180° turns, so a hairpin does not spin an elliptical dab. — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Inkscape** discards moves where the nib angle jumps too fast relative to velocity, which suppresses flips at reversals. — [calligraphic-tool.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/calligraphic-tool.cpp)

### Inferences — concrete ideas for Grimoire
1. **Replace or augment the turn term with tldraw's two-part test.** The 35° pass-through fires on any jitter vertex that happens to turn 35°. tldraw's rule ("turn > ~46° and neighbours within ~1.2 radii", or "turn > ~143° regardless") is scale-aware and rejects noise.
   - At a detected corner, *cut* the filtered polyline.
   - Use the raw input point as the shared vertex.
   - Restart the one-euro filter state from that point, so its derivative estimate does not carry the old direction into the new segment.
2. **At a corner, sweep the nib.** In Fixed mode, a flat nib's outline at a corner is the convex hull of the two nib segments, which gives the diamond. Build it as the polygon `p − (L/2)·u, p + (L/2)·u` swept from the incoming direction to the outgoing one. That is Krita's fan-corners idea applied to vector outlines.
   - In Relative and Follow-barrel modes, the nib angle changes at the corner. Insert interpolated nib positions every N degrees, as Krita's `fanCornersStep` does, so the outline does not show a notch.
3. **Filter direction on the doubled angle** (θ → 2θ, then halve) or with MyPaint's flip. Then `|sin(direction − angle)|` does not spike through a full-width "fat" frame at hairpin reversals.

### Gaps
- None of the sources implement an explicit "blackletter diamond" generator. The ideas above are inferences built from their primitives.

---

## 6. Late or estimated pressure, tapered starts and ends

### Takeaway
The engines use five techniques:

- **Warm-up:** average or ramp the early pressure (perfect-freehand, tldraw).
- **Absorb pen-down jitter:** fold the maximum pressure of early points into the first point (tldraw).
- **Explicit start and end tapers by length:** perfect-freehand, with tldraw passing them through.
- **Avoid interpolating pressure across gaps:** MyPaint.
- **Make the smoothed line reach the pen-lift point:** Krita's finish line, perfect-freehand's `last`, and tldraw's duplicated final point.

None of the sources deal with iPadOS-style *estimated* properties that are updated later.

### Cited findings
- **perfect-freehand:**
  - The first pressure defaults to 0.25.
  - Initial pressure is averaged over the first 10 points.
  - Taper lengths and easings are configurable per end. The defaults are `t(2 − t)` at the start and `(t−1)³ + 1` at the end.
  - — [constants.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/constants.ts), [getStrokeOutlinePoints.ts](https://github.com/steveruizok/perfect-freehand/blob/main/packages/perfect-freehand/src/getStrokeOutlinePoints.ts)
- **tldraw:**
  - The maximum pressure of points within `size/3` of pen-down goes into the first point.
  - The initial pressure state is warmed up over `5·size` of length.
  - Real pressure is low-pass filtered by `min(1, d/size)·0.275`.
  - Strokes shorter than `size` get uniform maximum pressure.
  - — [core.ts](https://github.com/tldraw/tldraw/blob/main/packages/tldraw/src/lib/shapes/shared/freehand/core.ts)
- **MyPaint:**
  - After more than 100 ms with zero pressure, it inserts a zero-pressure event at the new position, so pressure is not interpolated across the gap.
  - The stroke threshold has 0.9 hysteresis.
  - — [mypaint-brush.c](https://github.com/mypaint/libmypaint/blob/master/mypaint-brush.c)
- **Krita:**
  - The finish-line re-injection, described in section 2.
  - Tail aggressiveness speeds up catch-up while pressure falls.
  - The "PressureIn" sensor uses the running maximum pressure.
  - Optional `smoothPressure` and `stabilizeSensors` let pressure share the position filter's lag, which keeps them in sync.
  - — [kis_tool_freehand_helper.cpp](https://github.com/KDE/krita/blob/master/libs/ui/tool/kis_tool_freehand_helper.cpp), [KisDynamicSensors.h](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/sensors/KisDynamicSensors.h)
- **Inkscape:** a larger force threshold applies at stroke start, until the velocity builds. — [calligraphic-tool.cpp](https://gitlab.com/inkscape/inkscape/-/blob/master/src/ui/tools/calligraphic-tool.cpp)

### Inferences — concrete ideas for Grimoire
1. **Store the centreline, not only the outline.** Keep (x, y, pressure, azimuth, altitude, roll, t) per sample as the source of truth, and regenerate the outline. tldraw (base64 points with z) and Excalidraw (`points` plus `pressures` plus `simulatePressure`) both do this. Benefits:
   - estimated pressure and azimuth that arrive late, through `touchesEstimatedPropertiesUpdated`, can be patched into the samples, and only the affected outline span re-meshed;
   - pen feel can be retuned without destroying old notes.
2. **Shape the start and end deliberately:**
   - Fold the maximum pressure of pen-down jitter into the first sample, as tldraw does.
   - Apply a short length-based taper, about 1–2 nib widths, with an ease-out at the start.
   - At lift, append the raw final sample, or run the filter to convergence as Krita's finish line does.
   - Optionally use Krita-style tail aggressiveness to cut lag when dp/dt < 0.
3. **Pressure curve.** Grimoire's `0.45 + 0.55·p^γ` gives one degree of freedom. Alternatives:
   - Krita's global cubic-curve LUT;
   - tldraw's `0.65t + 0.35·sin(πt/2)` (a gentle ease-out);
   - MyPaint's log-gain multiplier.

   A 3–4-point curve sampled into a 256-entry LUT, with a separate gain, would match what artists expect from Krita and MyPaint.
4. **Distance-weighted pressure low-pass** (tldraw), `p += (z − p)·min(1, d/size)·k`. It removes pressure flicker when moving slowly, the common "beaded" look in slow handwriting, and adds no lag in time.

### Gaps
- None of the examined engines handles platform-estimated properties or predicted touches. Their behaviour there has to be designed from scratch, so the guidance above is inferred.

---

## 7. Texture grain fixed to the canvas (pencil)

### Takeaway
Krita and MyPaint both sample grain by absolute canvas position (modulo the pattern size), optionally with a random offset per stroke. That is why grain does not "swim" with the stroke, and why overlapping strokes reveal the same tooth.

### Cited findings
- **Krita:** the texture patch origin is `dabCanvasPos mod patternSize − offset`, with an optional random offset per stroke. Strength is a sensor-curve option, so it can follow pressure. Modes include multiply, subtract and height. — [kis_texture_option.cpp](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/kis_texture_option.cpp), [KisTextureOptionData.h](https://github.com/KDE/krita/blob/master/plugins/paintops/libpaintop/KisTextureOptionData.h)
- **MyPaint:** the `gridmap_x` and `gridmap_y` inputs wrap the canvas coordinate on a 256 px grid, scaled by `gridmap_scale`, and are intended for paper texture. — [brushsettings.json](https://github.com/mypaint/libmypaint/blob/master/brushsettings.json)

### Inferences — concrete ideas for Grimoire
1. **Sample in page coordinates.** Sample the grain texture in page or document coordinates (`uv = pagePoint / grainPeriod`), never stroke-local or screen UVs. Decide explicitly whether grain scales with zoom:
   - like paper, it scales;
   - Krita's default ties the pattern to canvas pixels.
2. **Modulate grain by pressure.** Light pressure should show more tooth. A simple version is `ink = mask · smoothstep(1 − p·k, 1 − p·k + ε, grain)`. This is a "height"-style threshold; I did not verify Krita's exact height formula.
3. **Give each stroke a random offset** (Krita's `isRandomOffset`) only if you want strokes not to share tooth. For pencil realism, the default should be *no* per-stroke offset, so layered strokes fill the same valleys.

### Gaps
- I have not verified Krita's exact maths for the height and linear-height texture modes.
