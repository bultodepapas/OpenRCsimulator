# Adapting a Mega Stick stock skin

Port **one finish at a time**. Start on the high wing, then try the biplane and extended wing before polishing details. They expose bad assumptions about the fuselage, wing spacing and span. Ship one stable paint ID across all six variants and three skin tiers.

**Fast path** · [Find the source](#find-the-source) → [Choose the material](#choose-the-material) → [Fit the variants](#fit-the-variants) → [Check the result](#check-the-result) · [Troubleshooting](#troubleshooting)

## Find the source

1. Search for **Ultra Stick**, the delivery name. Match the requested number and name in the [59-finish index](../../source-deliveries/ultra-stick-delivery/skins-index.csv) against the [in-game list](README.md#finishes-from-the-blender-delivery) and [paint registry](../../../app/data/vehicle_paints.json). An indexed finish can still need a port. Selector 07 Abisal and 08 Abisal Orgánico are distinct.
2. Look under the ignored `ULTRASTICK/` directory first. On the owner's Drive, search for `Ultra_Stick_Final_V142.blend` or `Colección maestra V142`. Put the ten numbered parts beside their [manifest](../../source-deliveries/ultra-stick-delivery/manifests/Ultra_Stick_Final_V142.blend.manifest.json) and follow the [restore procedure](../../source-deliveries/ultra-stick-delivery/README.md#obtain-and-verify). Trust the manifest for sizes and the joined SHA-256. The script skips an existing joined file, so verify it separately. Keep masters, private storage links and scratch renders out of Git.
3. In a working copy, select **AVION_ULTRA_STICK → Custom Properties → V109_Skin**. Use **Rendered** view. Solid view hides the film behavior. Compare both flanks, top, underside and grazing light. The [delivery notes](../../source-deliveries/ultra-stick-delivery/skins-LEEME.md) identify ventral corrections for selectors 04–20 and 40.
4. For scripted inspection, use Blender with `--factory-startup --disable-autoexec`. Load only needed groups, images and text via `bpy.data.libraries.load`. Trace the active output through switches, ramps and masks. Record packed image names, color spaces, channel meanings, projection axes, opacity and hardware colors. A selector number, node group version and airframe revision can all differ. Abisal uses V70 groups in V142. [Selector 45](README.md#finishes-from-the-blender-delivery) even changes cross color between revisions.

Before coding, write down the revision, selector, intended label and ID, three unmistakable visual cues, which areas reveal wood and which parts must keep their original finish. Check [rights and neutral branding](../../source-deliveries/ultra-stick-delivery/README.md#rights-and-limits). Record intentional departures in the skin recipe.

## Choose the material

Stock paint covers the generated `film_*` meshes through **`MS_film`**. The imported `MS_skin` shell belongs to player kits. The exploration model supplies source pieces. Inspect what the Home builder actually displays before changing UVs or geometry.

| Design | Starting point |
| --- | --- |
| Solid component colors or gloss | Registry material values and exact node overrides |
| Bands, crosses or tinted panels | [Procedural film](../../../app/assets/vehicle-paints/mega-stick/original.gdshaderinc) and its [template](../../../app/assets/vehicle-paints/mega-stick/original.tres) |
| Painted scales, lettering or localized relief and glow | [Abisal recipe](../../../tools/skins/recipes.md#mega-stick-abisal), [generator](../../../tools/skins/build_mega_stick_abisal.py) and [shader](../../../app/assets/vehicle-paints/mega-stick/abisal.gdshader) |

Add one entry to `vehicles["mega-stick"].skins`. Preserve other entries and the empty factory ID. Use `materials.MS_film.spatial_shader` for the template. `shader_part` selects a branch **within that shader**. A new number alone will fall through to existing artwork. In `configure_cut()`, part 6 has special handling for Rojo clásico.

[VehiclePaint](../../../app/render/vehicle_paint.gd) resolves the family for paint and keeps the variant ID for geometry. It duplicates spatial materials per mesh. Share immutable textures and shader code. Keep transforms, cuts and animated values on the copies. Home rebuilds spatial paints when switching finishes. For animated artwork, follow the [render clock rules](../../../app/render/AGENTS.md) so pauses and replays preserve the effect.

### Separate opacity from quality

- **Opaque** — Use [Abisal's template](../../../app/assets/vehicle-paints/mega-stick/abisal.tres) as the example. Omit writes to `ALPHA`, including `ALPHA = 1.0`. Add the ID to the opaque cases in [`_show_frame()`](../../../app/aircraft/mega_stick_covering.gd) so preload and assembly both skip hidden timber. Verify the film casts a shadow.
- **Clear or tinted** — Keep a translucent shader and an opaque Low aircraft-detail shader in `full_shader` and `low_shader` metadata. Preserve the tint, opaque markings and silhouette in the fallback. Check overlapping layers, edge highlights and backlit ribs. The [current film](../../../app/assets/vehicle-paints/mega-stick/original.gdshader) approximates transmission with alpha and rim highlights. Opaque biplane struts cast independently.
- **Aircraft detail** selects the structure. Low skips wood on a fresh build, Balanced limits it to 18 m and Full keeps it visible. A live downgrade hides existing wood. Repainting opaque → clear can load it on demand. Check [projected shadows](../../../app/render/projected_shadow.gd) after each transition.
- **Skin quality** selects maps at build time. Follow scene uses resolved scene quality for maps. Procedural trim follows aircraft detail unless explicitly overridden. Keep these controls independent. See the [tier contract](../../../docs/plans/vehicle-skin-quality.md#player-controls-and-quality-contract).

### Pack textures deliberately

Use separate source images where parts need different resolution or editing. Pack compatible charts together for runtime. Abisal combines five pigment images and five technical images into **three files**, of which a build loads at most two.

| Abisal tier | Pigment | Linear detail | Approximate BPTC payload with mips |
| --- | --- | --- | --- |
| High | 4096 × 3072 | 2048 × 1536 | 20 MiB |
| Medium | 2048 × 1536 | Same detail | 8 MiB |
| Low | Same compact pigment | None | 4 MiB |

These are example budgets. Choose resolution from matched close-ups. Bind required `albedo_texture` and optional `high_albedo_texture` with matching aspect and channels. High falls back to compact. Check `vehicle_paint_fallbacks` so a silent fallback cannot pass a High review. For mapped shaders, `detail_texture` enables `fine_detail` on Medium and High. Keep tier-specific maps out of unconditional template dependencies.

- Sample sRGB pigment with `source_color`. Keep data linear. Abisal packs height, cyan emission, violet emission and roughness in RGBA. Resize each channel independently so roughness cannot premultiply the other signals. Low stores combined glow in pigment alpha and uses mean roughness 0.34. Recompute that mean for new artwork.
- Match [import settings](../../../app/assets/vehicle-paints/mega-stick/abisal_signals.png.import) to the data. Enable GPU compression and mipmaps. Disable alpha border repair and premultiplication for packed signals. Check imported pixels after decompression. Keep the generator, generated assets, import sidecars and shader UIDs together.
- Extrude chart edges before generating mips. Abisal uses 16 px at full size and 8 px at compact size. Match the shader's inner bounds and flip Blender's vertical coordinate once. Check distant views for bleed. Gutters shrink with every mip.
- Let sunlight move across the surface. Use roughness and restrained clearcoat for sheen. Abisal derives relief from height gradients because the projected charts lack matching tangents. Reserve emission for luminous details. Keep a diffuse contribution on chrome so markings remain legible without sky reflections.

## Fit the variants

Set `metadata/mega_stick_cut = true` on the film template. [`configure_cut()`](../../../app/aircraft/mega_stick_covering.gd) supplies `cut` as section, chord origin, sweep slope and span scale. Sections 0–3 are body, wing, horizontal tail and fin. Use the same neutral coordinates on fixed panels and their moving controls.

`paint_to_model` already accounts for the hinge parents and paint origin. Transform the rest vertex once. Model X runs right, Y up and Z aft. The source uses 0.206 m per unit. The existing shaders subtract `abs(rest.x) * cut.z` from wing Z before scaling, then add `cut.y` to the source chord coordinate. Reuse that conversion before applying the new artwork's own UV equations.

| Build ID | What to inspect |
| --- | --- |
| `mega-stick` | Establish the reference at the nose, wing root, tips and tail. |
| `mega-stick-low-wing` | Check both tank covers, firewall, belly and gear against the lower wing. |
| `mega-stick-forward-sweep` | Follow stripes across flaps and ailerons at −5° sweep, both neutral and deflected. |
| `mega-stick-aft-sweep` | Repeat at +7.5°. Inspect the belly with wood hidden and visible. |
| `mega-stick-glider` | Normalize span by `cut.w` (1.53 / 1.03). Keep round emblems round by positioning them separately from stretched bands. |
| `mega-stick-biplane` | Check both planes, upper controls, struts and the 114.7 mm upper-wing stagger. Apply the offset only once. |

Keep signed span for directional text, asymmetric marks and the spine. For a stabilizer loft spanning both sides, **interpolate signed X first, then take its absolute value in the fragment shader**. Folding both endpoints in the vertex shader can collapse the entire chart to one stripe.

### Finish the moving parts

Target `mesh_spinner`, `mesh_gear` and `mesh_tailwheel` individually. They share `MS_metal` with the engine. Use `MS_rubber` for the main wheels and `MS_carbon` for the blades after checking the assembled surfaces. [Pivot-based paint](../../../app/assets/vehicle-paints/mega-stick/abisal_parts.gdshader) uses `metadata/paint_in_pivot`, `paint_to_pivot` and the mesh diameter. Wheel sizes and thrust-line positions vary.

For a simple blade, set `blur_albedo`, `blur_tip_albedo` and `blur_tip_start`. For a gradient, follow the [propeller template](../../../app/assets/vehicle-paints/mega-stick/abisal_prop.tres). Keep the parked blade opaque. Give [PropellerBlur](../../../app/render/propeller_blur.gd) a blending shader through `rotor_fade`. Share the [radial color function](../../../app/assets/vehicle-paints/mega-stick/abisal_prop.gdshaderinc) across pivot YZ for blades and disc XY for the sweep. Preserve disc coverage in `COLOR.a`. Inspect stopped, partial and full blur. On this three-blade propeller, 600 rpm exercises a half fade and 4400 rpm a full sweep.

## Check the result

1. **Rebuild and audit.** Run the generator's `--check` with the [pinned visual environment](../../../app/tests/visual-env.sh), import with the pinned engine and refresh the [stock inventory](../../../tools/skins/README.md#stock-source-inventory). Compare declared dependencies with textures actually bound on each tier. Low must omit unused maps. When adding a map field, update `_resource_paths()`, `_tier_binding()`, material application and the [source audit](../../../tools/skins/audit_stock_paints.py) together.
2. **Exercise the model.** Extend [test_mega_stick_covering.gd](../../../app/tests/test_mega_stick_covering.gd). Update the picker expectation. Use `ORIGINALS` only for finishes sharing `original.tres`. Test fresh builds, repaint, cached returns, shader → factory → shader, control motion, shadows and all nine skin/aircraft-detail combinations. Check that repaint restores hardware and leaves a second model untouched. Use the [checked runner](../../../docs/tools/shared.md#one-godot-script) for affected binding, livery, picker, custom-kit and blur tests.
3. **Render the matrix.** Follow [host admission](../../../docs/tools/test-hosts.md) first. From the repository root on an admitted Bash rendering host, replace `abisal` below with the new ID. The [studio](../../../tools/skins/README.md#inspection-and-previews) renders the Home builder into a 1920 × 1080 viewport. Keep each tier in its own folder to avoid overwrites.

```bash
set -e
skin=abisal
out="$(mktemp -d)"
godot="$(app/get-godot.sh)"
for id in mega-stick mega-stick-low-wing mega-stick-forward-sweep \
          mega-stick-aft-sweep mega-stick-glider mega-stick-biplane
do
  for tier in low medium high
  do
    python3 tools/godot/run_checked.py --timeout 180 --require-text "1 builds, 6 views" -- \
      "$godot" --path app --audio-driver Dummy --windowed --resolution 320x200 \
      --script "$PWD/tools/skins/paint_preview.gd" -- --vehicle="$id" --skin="$skin" \
      --skin-quality="$tier" --aircraft-detail=full --env=sky --size=1920x1080 \
      --views=front34,right,left,top,below,rear34 --out="$out/$tier/$id"
  done
done
printf 'Review 108 PNGs in %s\n' "$out"
```

4. **Inspect in game.** First compare the studio's `--env=flight` (constant ambient, sky reflections off) with `--env=sky`. Check [two sun angles](../../../docs/tools/graphics.md#stock-finish-comparison), Compatibility and Forward+. In an isolated game profile, use **Home → Variants → Change skin** on each aircraft. Start with clear daylight and calm wind so random weather cannot hide the paint. Wait for the preview to be ready. Compare the requested ID with the displayed root's `vehicle_paint` in Home, flight and Home again. A favorite can override the initial choice. [Launch without overrides](../../../.agents/skills/openrc-debug/SKILL.md#check-a-fixed-wing-skin-in-game), pause, advance 48 ticks, verify the tick delta and inspect both sides, underside and a distant view. Record actual backend, viewport, weather, faults and warnings.
5. **Measure before claiming a gain.** Match renderer, resolution, MSAA, lighting, pose and camera. Compare against a similar finish such as Rojo clásico for opaque film. Warm up, alternate order and record GPU clocks, median and p95 viewport time, visible draws and compressed mip bytes. A low frame cap can downclock the GPU. A saved draw call need not improve timing. Keep studio costs separate from flight performance.

## Troubleshooting

| Symptom | First check |
| --- | --- |
| A hole stays in place across paints | Inspect the assembled faces. Low wing and biplane tank panels can be tagged `XPL_plain`. Swept bellies need an outer sheet over the ply. Rudder horn plates must move with the rudder. |
| A flaw appears only at Low | Hide timber on Full to distinguish missing outer faces from a missing texture. Check the shader's opaque fallback and actual bound paths. |
| A marking slides or reverses | Inspect rest transforms, UV orientation and the sign of span. Compare control surfaces at rest and under deflection. |
| A blade tip vanishes only at spin-up | Inspect the private faded material as well as the stationary blade and swept disc. |
| A gear part appears detached | Compare factory and clear finishes at the same angle. Inspect the R168 mechanical mesh before changing paint. |
| Regeneration changes unrelated meshes | Repeat with identical engine and imports. Compare section arrays, normals, tangents, pivots and digests before accepting binary churn. |

For confirmed shared covering defects, repair the [owning generator](../../../research/mega-stick/build_covering.gd), [regenerate and verify](README.md#regenerate), add a targeted coverage test and inspect an opaque and a transparent finish. Preserve the rig, custom kit identity, collision and flight data.

**Finish the handoff** by updating the [finish table](README.md#finishes-from-the-blender-delivery) and [recipe](../../../tools/skins/recipes.md#fixed-wing). Record the source, reproducible command, intended differences and remaining limitations. Keep raw captures outside Git.
