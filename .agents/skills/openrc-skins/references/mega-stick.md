# Mega Stick skins

Read this when adding or changing a Mega Stick finish. The [shared workflow](../SKILL.md) still applies.

## Mega Stick selectors

Use the [finish table](../../../../assets/aircraft/mega-stick/README.md#finishes-from-the-blender-delivery)
and [adaptation guide](../../../../assets/aircraft/mega-stick/SKINS.md). Work one
selector at a time. Verify its Blender revision, active sockets and packed
images. A selector number, material revision and runtime part can differ.

- Check the [procedural selector table](../../../../assets/aircraft/mega-stick/README.md#procedural-collection)
  before assigning a new ID. Keep alpha writes in the outer shader so
  projected shadows classify it correctly. Test frame tint restoration,
  hardware swaps and both shell programs on the installed aircraft.
- Compare both sides and the underside against the source. Check the firewall
  mask against the forward normal. Keep the motor and fasteners separate.
  Use face orientation for chart selection at smooth corners. Check round
  seals for stretch on the glider and shear on both swept wings.
- Reuse the [mapped film pipeline](../../../../tools/skins/recipes.md#mega-stick-mapped-film)
  only for compatible projections. Declare the alpha meaning for each finish.
  Preserve independent glow masks where needed. For painted gems and metallic
  accents, verify emission in the graph before reserving channels or adding light.
  For V72/V73-style satin, verify empty G and B on all five technical charts,
  register the exact pigment suffix in `SATIN_PIGMENTS` and keep roughness in
  both pigment sizes. Test that Low binds only pigment and stays opaque.
  For [dual emission](../../../../tools/skins/recipes.md#ojo-del-tiempo), trace
  actual colors and gains, then verify both hues after compression and mip filtering.
- For [partial windows](../../../../assets/aircraft/mega-stick/SKINS.md#separate-opacity-from-quality),
  test skin and structure independently. V74 uses pigment alpha for blue light.
  Derive pane opacity from the wing chart. Pair each skin program with its
  opaque Low aircraft-detail fallback. Check the pane edge,
  backlit ribs, solid controls and supports, the Balanced distance cutoff and
  shadow behavior. A shared chart does not imply shared transparency.
- Share identical hardware through a node layer. For a different palette,
  [map the actual components](../../../../assets/aircraft/mega-stick/SKINS.md#finish-the-moving-parts).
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
