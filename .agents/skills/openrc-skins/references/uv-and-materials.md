# UV, raster and material rules

Read this when drawing an atlas, baking a skin or choosing metal, coating and emission values.

## UV and raster rules

- UVs may repeat outside 0..1: wrap texels as the runtime sampler does.
- Shared/mirrored faces cannot carry independently readable lettering. Use symmetric
  marks there and put text on separately unwrapped faces; a fin is not automatically
  safe. For the Stik, read the [atlas rules](../../../../tools/skins/recipes.md#procedural-stik-atlas)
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
