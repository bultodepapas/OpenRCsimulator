# Animated skins

Read this for animated airship paint, moving props inside a skin, or their performance.

## Animated stock paint — Lotus Leap

Start with [the motion workflow](../../../../tools/skins/recipes.md#rc-blimp--tidal-bloom-bl-09).
Lotus Leap draws an original 2D frog on both flanks of the existing envelope.
Use its [shader](../../../../app/assets/vehicle-paints/rc-blimp-5m/lotus_leap.gdshader)
as a worked example. Project rest coordinates through `paint_to_model`, draw
layered ellipses and line segments with derivative-softened edges, mirror the
limbs, then aim each pupil separately at the moving firefly. Use overlapping
smoothstep windows for the blink, tongue, gulp and landing. Low drops fine
ripples and stars while retaining the character and action.

Bind a per-instance `spatial_shader` template with `metadata/paint_motion`,
a Workshop `shader_color` tint and a catalog period of 1440 ticks. The C++
driver and portable fallback map the accepted tick to a periodic `motion`
vector. W is eased, so check actual poses at tick 720 (catch) and 1253
(hop). Use the isolated Home preview clock. Never advance from shader TIME.
Compare both flanks, first and last frames, native and fallback channels,
pause/resume and Workshop restoration with the checked airship tests.
Keep displays and moving interior props detached from simulation.

For a moving 3D interior, see [Glasswater Garden](../../../../tools/skins/recipes.md#rc-blimp--glasswater-garden-bl-09).
Use an instance-local prop on the paint driver, batch rigid parts by motion,
and order transparent layers explicitly. Check the simulated surface and
floating prop against the same height field during bank and acceleration.
Review the reverse side and underside for sorting errors. A posed studio
capture cannot establish that accepted flight ticks drive the prop.

## Optimize animated skins

- Count triangles per indexed triangle surface as index count divided by three,
  multiplied by the visible instance count. Include separate halo and blur
  batches. A single draw can still run an expensive vertex shader thousands
  of times. Check transparent overdraw separately.
- In [Prism Flutter](../../../../app/vehicles/airship/prism_flutter.gd), Low reduces
  both swarm size and wing segments. Keep the flex ring and sample the tail
  peak at `u = 0.25` when changing the fan. In [Glasswater Garden](../../../../app/vehicles/airship/glasswater_garden.gd),
  simplify small petals and spots first. Preserve glossy contours and the
  contact between the tongue and fly. Recompute hidden parts from the current
  phase on reappearance so a seek can jump straight to the catch.
- Compute shader derivatives before branching on pixel position. Include the
  outline, glow and widest antialiasing fringe in any bounds. Skip fine work
  once its fade reaches zero. Compare distant and grazing views for clipping.
- Share immutable meshes of matching dimensions. Keep shaft opacity and
  articulation caches per instance. Skip unchanged writes, accounting for
  Workshop replacing a material at the same tick. For [liquid skins](../../../../tools/skins/recipes.md#rc-blimp--critical-mass-bl-09),
  check that settling motion continues after the controls return to neutral.

Compare matched [airship previews](../../../../tools/skins/airship_paint_preview.gd)
with the same renderer, size, view, pose and `--paint-tick` on Low, Medium and High.
Run [presentation checks](../../../../app/tests/test_airship_presentation.gd)
at all three levels and verify a live skin swap with advancing ticks. Report
geometry savings separately from frame times measured on target hardware.
