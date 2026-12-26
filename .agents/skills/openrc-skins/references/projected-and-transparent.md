# Projected finishes, transparent film and shadows

Read this for shader-projected paint, imported models with missing UVs, or clear covering.

## Projected finishes on imported aircraft

- Check the GLB primitive attributes and material users, including untextured
  parts. The UV audit skips primitives without `TEXCOORD_0`. On the Big Gasser,
  `Pintura_Roja` covers the cowl, spinner, wheel pants and small fittings.
  Use a material rule for their common finish and narrow node overrides for
  exceptions. Keep the cockpit, glass, lights and propeller blur independent.
- For missing or conflicting UVs, consider the existing
  [spatial paint binding](../../../../app/render/vehicle_paint.gd). Set
  `spatial_shader` to a shader or a `.tres` template carrying the decal atlas.
  The builder supplies each mesh's `paint_to_model` rest transform, integer
  `part` from `shader_part`, and `fine_detail`. Project in rest metres so
  stripes stay on moving surfaces. Keep a unique livery ID and reuse the base
  GLB. Home rebuilds spatial paints instead of using the parked repaint shortcut.
- Resolve the shared family for registry lookup and repaint eligibility. Keep
  the variant ID for geometry. Check markings across deflected hinges and
  compensate for sweep, stagger and span in the neutral pose. Verify the
  original shader and parameters return after Full → Low → Full.
- Mirror the **reading direction** per flank or wing face, and check directional
  emblems separately. A horse facing the nose on both sides and text reading
  left to right need different projections. For a labelled arrow, draw separate
  left and right cells with readable text, as in the [Blackbird stencils](../../../../tools/skins/build_big_gasser_blackbird.py).
  Check small legends inside warning symbols too. Pad atlas cells for mipmaps.
  Check propeller occlusion, underside cutouts, hinges and foreshortening.
- Decide top or underside from height in the rest pose, not from vertex normals: smoothed normals leave a
  saw-tooth edge along the leading edge. Look for modelled inner walls in cowls and wheel pants, which show
  the artwork through every opening. [Worked example](../../../../tools/skins/recipes.md#big-gasser-finishes).
- Write colours as `source_color` uniforms. A plain number is read as sRGB in Compatibility and as light in
  Forward+. Alpha differs too: Forward+ blends light, so dyed film over white wood needs a higher alpha there.
- A model delivered with its own artwork takes its finish from the registry's `liveries`, not from a skin.
- Filter seams with screen derivatives and fade rivets as they become subpixel.
  Keep relief subtle under painted marks. At Low, skip fine work while retaining
  the silhouette of the design, codes and insignia. Compare lit and shaded sides
  for lost lettering or clipped highlights. Label simulated reflections as such.
- Exercise the [production builder and repaint tests](../../../../app/tests/test_vehicle_paint.gd).
  Check the active shader, parts, transforms, imported atlas, Low and return to
  factory. Registry syntax alone misses a binding that matched no mesh. Check
  vehicle-specific livery lists and any consumers that require standard materials.
  Read each script's exact completion marker (`0 failed` and `0 failures` differ).

## Transparent covering and shadows

- A solid patch in a blended shader can look opaque and still cast no shadow.
  Keep solid parts such as wing struts on an opaque surface within their
  crash section. Check [which surfaces cast](../../../../app/render/projected_shadow.gd)
  and inspect the rendered shadow. The classifier does not expand shader includes.
- For opaque finishes, check whether hidden interior meshes still load or draw.
  Test a fresh build, switching to clear film and switching back. Preserve parts
  visible through openings and references used by damage or animation.
- The projected silhouette captures geometry at bind time. If the caster set
  changes, refresh the bound cue and invalidate stale parked geometry. Exercise
  the switch in Home and paused flight, then revisit the cached preview.
  Compare the bound shape with the expected casters even if the material flags
  already pass. See the [Mega Stick regression](../../../../app/tests/test_mega_stick_covering.gd).
