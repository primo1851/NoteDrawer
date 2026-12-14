# Daily Beta 12
- Preserve original nib proportions on newly imported rectangular textures by padding to a square using the detected background polarity. 95/128 Rusty Nib shape files are rectangular.
- Preserve zero spacing from imported brushes; renderer retains a 0.25-point minimum interval. This is an approximation and may increase stamp count.
- Phase-based sampling avoids repeated starting stamps and carries fractional spacing across segments. Calibration uses the same interval calculation and repeatable pseudo-random values.
- Brush Studio shows selected original archive values and stores them with newly saved brushes; older brushes decode without metadata.
- No toolbar or document model redesign. Previously recorded dabs are unchanged. Reimport for new brush settings.
- Linux Swift parsing and executable domain verification passed. Native iPadOS compilation, Metal output and visual comparison with Procreate are not verified.
