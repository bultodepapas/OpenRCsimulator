---
name: openrc-skins
description: Author, adapt, optimize or verify stock OpenRC paints, animated skins, liveries, decals and material finishes across vehicle variants. Player .orskin files use a separate pipeline.
---

# Vehicle skins in OpenRC

[tools/skins/README.md](../../../tools/skins/README.md) owns the stock-paint workflow.
Keep skins render-only: preserve generated geometry, UVs, node/hinge names and physics.
Runtime bindings normally copy `StandardMaterial3D` per instance before lights,
blur, damage and custom paint kits. Projected finishes use `ShaderMaterial`.
Home lists fixed-wing registry paints after the delivered liveries.

## Required for every stock finish

Follow the [quality contract](../../../docs/plans/vehicle-skin-quality.md) and
[development checklist](../../../tools/skins/README.md#develop-a-stock-skin).
Treat one selection as one appearance across all variants and tiers. Keep its
ID, favorite, palette, orientation cues, opacity, metal boundaries, lights,
hinges and moving parts intact. Keep player kits and their hashes separate.

1. Resolve [SkinQuality](../../../app/render/skin_quality.gd) when building.
   Follow scene uses the effective scene tier. An explicit choice wins.
   Preserve the installed tier through live structural changes.
2. **High** uses the best approved source, full markings, authored surface
   detail and justified highlights. **Medium** keeps the finish with compact
   art where available. **Low** removes optional maps and fine work. Give
   important masks and emission a cheap fallback. Share identical resources.
   Keep sharp procedural graphics procedural. Verify any resolution increase
   with matched renders.
3. Audit film, glass, frames, tires, hubs, gear, spinner, stopped blades and
   blur as applicable. Match the predicted Home dependencies to the actual
   installed materials. Exercise High → Low → High and return to factory.
   Check a second instance and inspect the full variant × tier matrix at 1080p.
4. For [Mega Stick](../../../assets/aircraft/mega-stick/SKINS.md), inherit
   family hardware, use the variant's model and covering libraries, and test
   all three Aircraft detail levels independently. Explicitly check the opaque
   pass, backlit timber, upper-wing supports and partial propeller blur.

## Authoring workflow

1. **Identify the surface the player sees.** Resolve the catalog ID and
   `VehiclePaint.family_for()`. Check the assembled model for generated stock
   layers, a separate custom UV shell or a different exploration model.
   Check existing schemes and generators for reusable work.
   For original liveries, [inspect the delivery](../openrc-blender/SKILL.md#before-rebuilding-a-delivered-model)
   before designing substitutes. Distinguish indexed finishes from those actually ported.
   Use `tools/skins/glb_inspect.py` for GLBs and
   `paint_audit.py` for UV density, stretch and conflicts. For procedural aircraft,
   inspect a built instance and its UV source. Material names can be shared by
   unrelated parts; use node bindings when a finish belongs only to one part.
2. **Choose the cheapest sufficient layer.** Start with registry colours/finishes,
   node rules and shared CC0 maps. Bake a new atlas when the design needs unique
   panels, lettering or wear. The procedural Ugly Stik can reuse its atlas.
   [Mega Stick](../../../assets/aircraft/mega-stick/README.md#stock-covering-and-structure)
   uses separate stock film. If a gap persists across finishes, inspect the
   underlying faces and seams before repainting. Geometry repairs belong in
   the owning generator when model work is in scope.
3. **Generate reproducibly.** Use the pinned visual venv and the owning generator,
   not hand-edited PNGs. Record sources, licences and hashes. Read-modify-write
   `app/data/vehicle_paints.json` to preserve parallel work. Regenerate the recorded
   roughness mean whenever its map changes; run the actual generator's `--check`.
4. **Review the production builders.** Inspect Home and flight at the [target resolution](../../../AGENTS.md#display-resolution-priorities),
   both flanks, top and underside. Vary the setting that controls each layer.
   Aircraft detail can change geometry independently of paint trim or scene detail.
   Use the [live selection check](../openrc-debug/SKILL.md#check-a-fixed-wing-skin-in-game)
   for picker, variant or preview changes.
   Record the actual viewport dimensions and renderer from the running app.
   Check lettering at its actual screen size, reflections at multiple angles and
   small accents on the visible aircraft. Atlas-area percentages alone cannot
   establish visible coverage when UVs repeat. Independent render review is useful.
5. **Verify new skin bindings and affected behavior.** New registry/material
   bindings merit the targeted paint test even when loader code is unchanged. Run
   the checked
   `app/tests/test_vehicle_paint.gd` and relevant livery, picker, custom-skin and
   vehicle tests. Cover variant registration, repainting and each skin tier.
   Colour-only edits do not justify broad physics suites or new tests that repeat
   the implementation. Read engine errors/warnings and completion markers as well
   as assertion counts. Keep captures in ignored evidence, not tracked image folders.
   Inspect imported masks through `Texture2D.get_image()` and decompress its CPU
   copy if needed; raw `Image.load_from_file(res://...)` emits export warnings.

## Mega Stick selectors

Use the [finish table](../../../assets/aircraft/mega-stick/README.md#finishes-from-the-blender-delivery)
and [adaptation guide](../../../assets/aircraft/mega-stick/SKINS.md). Work one
selector at a time. Verify its Blender revision, active sockets and packed
images. A selector number, material revision and runtime part can differ.

- Check the [procedural selector table](../../../assets/aircraft/mega-stick/README.md#procedural-collection)
  before assigning a new ID. Keep alpha writes in the outer shader so
  projected shadows classify it correctly. Test frame tint restoration,
  hardware swaps and both shell programs on the installed aircraft.
- Compare both sides and the underside against the source. Check the firewall
  mask against the forward normal. Keep the motor and fasteners separate.
  Use face orientation for chart selection at smooth corners. Check round
  seals for stretch on the glider and shear on both swept wings.
- Reuse the [mapped film pipeline](../../../tools/skins/recipes.md#mega-stick-mapped-film)
  only for compatible projections. Declare the alpha meaning for each finish.
  Preserve independent glow masks where needed. For painted gems and metallic
  accents, verify emission in the graph before reserving channels or adding light.
  For V72/V73-style satin, verify empty G and B on all five technical charts,
  register the exact pigment suffix in `SATIN_PIGMENTS` and keep roughness in
  both pigment sizes. Test that Low binds only pigment and stays opaque.
  For [dual emission](../../../tools/skins/recipes.md#ojo-del-tiempo), trace
  actual colors and gains, then verify both hues after compression and mip filtering.
- For [partial windows](../../../assets/aircraft/mega-stick/SKINS.md#separate-opacity-from-quality),
  test skin and structure independently. V74 uses pigment alpha for blue light.
  Derive pane opacity from the wing chart. Pair each skin program with its
  opaque Low aircraft-detail fallback. Check the pane edge,
  backlit ribs, solid controls and supports, the Balanced distance cutoff and
  shadow behavior. A shared chart does not imply shared transparency.
- Share identical hardware through a node layer. For a different palette,
  [map the actual components](../../../assets/aircraft/mega-stick/SKINS.md#finish-the-moving-parts).
  Check variant bounds and pivot axes again after live mesh swaps. Compute
  combined wheel swatches in linear space, including the tail fork.
  Paint the gear strap while preserving factory pins and fittings. Render
  the installed propeller at 0, 600 and 4400 rpm. Check that the private
  blade copy uses the same pivot matrix and stripe radii as the parked blades.
- Extend the assembled regression, including unique picker labels and IDs,
  exact preload paths and tier restoration. Rebuild from the verified
  source, run `--check`, inspect imported
  channels and compare High, Medium and Low at the same pose. For subtle relief,
  compare decoded height gradients and mip sizes before changing compression.
  Compare the nearest existing finish at the same pose. For similar palettes,
  switch between them on one loaded model and check hardware as well as film.
  Update the selector table, recipe and texture provenance together.

## Projected finishes on imported aircraft

- Check the GLB primitive attributes and material users, including untextured
  parts. The UV audit skips primitives without `TEXCOORD_0`. On the Big Gasser,
  `Pintura_Roja` covers the cowl, spinner, wheel pants and small fittings.
  Use a material rule for their common finish and narrow node overrides for
  exceptions. Keep the cockpit, glass, lights and propeller blur independent.
- For missing or conflicting UVs, consider the existing
  [spatial paint binding](../../../app/render/vehicle_paint.gd). Set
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
  left and right cells with readable text, as in the [Blackbird stencils](../../../tools/skins/build_big_gasser_blackbird.py).
  Check small legends inside warning symbols too. Pad atlas cells for mipmaps.
  Check propeller occlusion, underside cutouts, hinges and foreshortening.
- Filter seams with screen derivatives and fade rivets as they become subpixel.
  Keep relief subtle under painted marks. At Low, skip fine work while retaining
  the silhouette of the design, codes and insignia. Compare lit and shaded sides
  for lost lettering or clipped highlights. Label simulated reflections as such.
- Exercise the [production builder and repaint tests](../../../app/tests/test_vehicle_paint.gd).
  Check the active shader, parts, transforms, imported atlas, Low and return to
  factory. Registry syntax alone misses a binding that matched no mesh. Check
  vehicle-specific livery lists and any consumers that require standard materials.
  Read each script's exact completion marker (`0 failed` and `0 failures` differ).

## Transparent covering and shadows

- A solid patch in a blended shader can look opaque and still cast no shadow.
  Keep solid parts such as wing struts on an opaque surface within their
  crash section. Check [which surfaces cast](../../../app/render/projected_shadow.gd)
  and inspect the rendered shadow. The classifier does not expand shader includes.
- For opaque finishes, check whether hidden interior meshes still load or draw.
  Test a fresh build, switching to clear film and switching back. Preserve parts
  visible through openings and references used by damage or animation.
- The projected silhouette captures geometry at bind time. If the caster set
  changes, refresh the bound cue and invalidate stale parked geometry. Exercise
  the switch in Home and paused flight, then revisit the cached preview.
  Compare the bound shape with the expected casters even if the material flags
  already pass. See the [Mega Stick regression](../../../app/tests/test_mega_stick_covering.gd).

## UV and raster rules

- UVs may repeat outside 0..1: wrap texels as the runtime sampler does.
- Shared/mirrored faces cannot carry independently readable lettering. Use symmetric
  marks there and put text on separately unwrapped faces; a fin is not automatically
  safe. For the Stik, read the [atlas rules](../../../tools/skins/recipes.md#procedural-stik-atlas)
  before placing any artwork. Do not change its stock/custom-kit identity to fix a decal.
- In scene-space bakes, apply all node transforms. Let the face best aligned with
  the paint direction own shared edge/cove texels (`skin_axis`); keep bright keylines
  off hidden gaps. Avanti wing doors need their own texture over the reused UVs.
- Keep letters at least 20 actual atlas pixels tall, bilinearly sampled and clear of
  folds, wing roots and hinges. Smooth/interpolate chord-based boundary tables.
- Compensate unequal U/V texel density so logos retain their aspect on the mesh,
  not only in the PNG. Keep complete emblems clear of articulated hinge cuts unless
  a split is intentional, and review them with the control surface deflected.
- Repainting an overlapping atlas region must replace its albedo, roughness,
  metallic mask and height/normal information together. A flat hatch must not keep
  a buried seam from the previous grid. Pillow drawing can include the far edge
  while a crop excludes it; cover the complete stroke to prevent bright mip bleed.

## Material decisions

- Use charcoal rather than pure black for coated surfaces. Black paint is mostly
  dielectric; do not make every black panel metallic. Exposed scuffs may reveal
  metal. Bare aluminium needs alloy-colour, roughness and metal/paint boundaries,
  not a flat silver fill. Treat these as art-directed estimates, not measured BRDFs.
- Compatibility flight and Home disable sky reflections (`render/atmosphere.gd`):
  fully metallic paint keeps only sun highlights and reads near-black. Give bare
  metal a partial metallic share (about 0.45-0.7) and compare `paint_preview.gd`
  `--env=flight` (default) with `--env=sky`; `--focus=x,y,z --zoom=N` frames decals.
- `"albedo_texture": null` / `"emission_texture": null` remove a stock map.
- Baked metal skins can reuse `build_metal_skin` (scene-space bake, height-to-normal, chunked per-texel
  layers). Run one heavy bake at a time: with a full system disk the page file cannot grow and
  a parallel bake or render fails with MemoryError, which is not a byte mismatch.
- `roughness_texture` multiplies `roughness`; Low uses multiplier times the recorded
  map mean. A `metallic_texture` also needs the intended multiplier (usually 1.0)
  and grayscale channel. Its paint/metal boundaries remain at Low.
- Replacement normal maps must not expose the source film normals when Low skips
  detail. Skins that do not replace normals can retain their original finish.
- Emission's additive colour can wash out an otherwise sparse map. Use black
  emission colour when only the map should glow; repainting must remove stale
  emission. Match clearcoat to a coating/resin, not automatically to every metal.
- Repainting starts from the immutable source, stays one copy deep and preserves
  mesh resources. Test neon -> nonemissive -> factory when those finishes interact.
- New textures need `compress/mode=2`, mipmaps and normal-map mode 1 where applicable.
  Import with the pinned engine through admitted tooling; retain only intended
  sidecar changes. Compatibility does not support subsurface scattering and ignores
  the high-quality compression flag. Avoid the HX-700 gear's `Plastico_Grafito`
  binding because its copied surface has a dummy-renderer teardown error.

## Animated stock paint — Lotus Leap

Start with [the motion workflow](../../../tools/skins/recipes.md#rc-blimp--tidal-bloom-bl-09).
Lotus Leap draws an original 2D frog on both flanks of the existing envelope.
Use its [shader](../../../app/assets/vehicle-paints/rc-blimp-5m/lotus_leap.gdshader)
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

For a moving 3D interior, see [Glasswater Garden](../../../tools/skins/recipes.md#rc-blimp--glasswater-garden-bl-09).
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
- In [Prism Flutter](../../../app/vehicles/airship/prism_flutter.gd), Low reduces
  both swarm size and wing segments. Keep the flex ring and sample the tail
  peak at `u = 0.25` when changing the fan. In [Glasswater Garden](../../../app/vehicles/airship/glasswater_garden.gd),
  simplify small petals and spots first. Preserve glossy contours and the
  contact between the tongue and fly. Recompute hidden parts from the current
  phase on reappearance so a seek can jump straight to the catch.
- Compute shader derivatives before branching on pixel position. Include the
  outline, glow and widest antialiasing fringe in any bounds. Skip fine work
  once its fade reaches zero. Compare distant and grazing views for clipping.
- Share immutable meshes of matching dimensions. Keep shaft opacity and
  articulation caches per instance. Skip unchanged writes, accounting for
  Workshop replacing a material at the same tick. For [liquid skins](../../../tools/skins/recipes.md#rc-blimp--critical-mass-bl-09),
  check that settling motion continues after the controls return to neutral.

Compare matched [airship previews](../../../tools/skins/airship_paint_preview.gd)
with the same renderer, size, view, pose and `--paint-tick` on Low, Medium and High.
Run [presentation checks](../../../app/tests/test_airship_presentation.gd)
at all three levels and verify a live skin swap with advancing ticks. Report
geometry savings separately from frame times measured on target hardware.

## Shared-host verification

Follow [host limits and turns](../../../docs/tools/test-hosts.md#parallel-work-and-turns). Budget space and time for snapshots, copies and imports. Reuse only compatible complete caches. Keep the session handle through cleanup. While queued, review references or generators away from the measured host.

Use [checked batches](../../../tools/testqueue/README.md#mcp-checked-batches) for independent scripts and [openrc-debug](../openrc-debug/SKILL.md) for interactive checks. Recover a lost local submission with [the original receipt](../../../tools/testqueue/README.md#jobs-and-session-ownership). Distinguish infrastructure failures from failed paint assertions. Keep logs and restore task-owned storage changes.

## Sources and permissions

When using photos for inspiration, look for an overall view and a close-up of
the finish. Record the reference URLs and which cues were adapted. Distinguish
original lettering and emblems from assets actually copied into a texture.
Reuse suitable ambientCG CC0 maps, bundled OFL fonts and public-domain artwork.
Record exact source URLs, licences, hashes and transformations in the existing
SOURCE/LICENSE files. Keep downloaded originals separate from generated textures.
Preserve checksummed originals with local Git `-text` attributes when line-ending
conversion would alter them; verify their hashes and generator checks from a fresh
Git archive as well as the working tree.
Trademarked sponsor artwork requires the owner's confirmation of permission; keep
its original bytes and provenance. Do not turn a paint task into a geometry,
lighting, simulation or host-configuration change.
