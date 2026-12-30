# Adapting a Mega Stick stock skin

Port **one finish at a time**. Start on the high wing, then try the biplane and extended wing before polishing details. They expose bad assumptions about the fuselage, wing spacing and span. Ship one stable paint ID across all six variants and three skin tiers.

**Fast path** · [Find the source](#find-the-source) → [Choose the material](#choose-the-material) → [Set the tiers](#skin-quality-on-mega-stick) → [Fit the variants](#fit-the-variants) → [Check the result](#check-the-result) · [Troubleshooting](#troubleshooting)

## Find the source

1. Search for **Ultra Stick**, the delivery name. Match the requested number and name in the [59-finish index](../../source-deliveries/ultra-stick-delivery/skins-index.csv) against the [in-game list](README.md#finishes-from-the-blender-delivery) and [paint registry](../../../app/data/vehicle_paints.json). An indexed finish can still need a port. Selector 07 Abisal and 08 Abisal Orgánico are distinct.
2. Look under the ignored `ULTRASTICK/` directory first. On the owner's Drive, search for `Ultra_Stick_Final_V142.blend` or `Colección maestra V142`. Put the ten numbered parts beside their [manifest](../../source-deliveries/ultra-stick-delivery/manifests/Ultra_Stick_Final_V142.blend.manifest.json) and follow the [restore procedure](../../source-deliveries/ultra-stick-delivery/README.md#obtain-and-verify). Trust the manifest for sizes and the joined SHA-256. The script skips an existing joined file, so verify it separately. Keep masters, private storage links and scratch renders out of Git.
3. In a working copy, select **AVION_ULTRA_STICK → Custom Properties → V109_Skin**. Use **Rendered** view. Solid view hides the film behavior. Compare both flanks, top, underside and grazing light. The [delivery notes](../../source-deliveries/ultra-stick-delivery/skins-LEEME.md) identify ventral corrections for selectors 04–20 and 40.
4. For scripted inspection, use Blender with `--factory-startup --disable-autoexec`. Load only needed groups, images and text via `bpy.data.libraries.load`. Trace the active output through switches, ramps and masks. Record packed image names, color spaces, channel meanings, projection axes, opacity and hardware colors. A selector number, node group version and airframe revision can all differ. Abisal uses V70 groups in V142. The verified V249 high wing retains V71 for Abisal Orgánico, V72 for Lazos de Palacio, V73 for Vuelo Rosa, V74 for Armadura Carmesí and V75 for Ojo del Tiempo. [Selector 45](README.md#finishes-from-the-blender-delivery) even changes cross color between revisions.

Before coding, write down the revision, selector, intended label and ID, three unmistakable visual cues, which areas reveal wood and which parts must keep their original finish. Check [rights and neutral branding](../../source-deliveries/ultra-stick-delivery/README.md#rights-and-limits). Record intentional departures in the skin recipe.

## Choose the material

Stock paint covers the generated `film_*` meshes through **`MS_film`**. The imported `MS_skin` shell belongs to player kits. The exploration model supplies source pieces. Inspect what the Home builder actually displays before changing UVs or geometry.

| Design | Starting point |
| --- | --- |
| Solid component colors or gloss | Registry material values and exact node overrides |
| Bands, crosses or tinted panels | [Procedural film](../../../app/assets/vehicle-paints/mega-stick/original.gdshaderinc) and its [template](../../../app/assets/vehicle-paints/mega-stick/original.tres) |
| Painted scales, lettering or localized relief and glow | [Mapped film recipes](../../../tools/skins/recipes.md#mega-stick-mapped-film), [generator](../../../tools/skins/build_mega_stick_film.py) and [shader](../../../app/assets/vehicle-paints/mega-stick/mapped.gdshaderinc) |
| Opaque metal with translucent openings | [Armadura](../../../tools/skins/recipes.md#armadura-carmesí) combines the same charts with a geometric mask on fixed wings. |

Add one entry to `vehicles["mega-stick"].skins`. Preserve other entries and the empty factory ID. Use `materials.MS_film.spatial_shader` for the template. `shader_part` selects a branch **within that shader**. A new number alone will fall through to existing artwork. For analytic film, set `albedo` to the dominant sRGB pigment used by `base_color` and reflection casters. Mapped film uses its color atlas. Select opacity by build ID in `_show_frame()`.

[VehiclePaint](../../../app/render/vehicle_paint.gd) resolves the family for paint and keeps the variant ID for geometry. It duplicates spatial materials per mesh. Share immutable textures and shader code. Keep transforms, cuts and animated values on the copies. Home rebuilds spatial paints when switching finishes. For animated artwork, follow the [render clock rules](../../../app/render/AGENTS.md) so pauses and replays preserve the effect.

## Skin quality on Mega Stick

Resolve the [skin tier](../../../docs/plans/vehicle-skin-quality.md#player-controls-and-quality-contract) once for each build or repaint. Follow scene uses resolved Scene detail, including Automatic. Extreme maps to High. An explicit choice wins. Keep the same ID, signature markings, wheel and spinner colors, blade tips, motion and silhouette at every tier.

| Finish | Low | Medium | High |
| --- | --- | --- | --- |
| Ruby Film (factory) | Ruby tint and base gloss | Same film, detailed running gear | Adds clearcoat to the instance’s standard material |
| Azure Circuit and Solar Racer | Main pattern and asymmetric underside bars | Adds fine pinstripe | Adds polish and a filtered wing seam |
| Prisma | Colored panels and main trim | Adds keel line | Adds polish and a filtered wing seam |
| Transparente, Rojo clásico and both Stik Rubí finishes | Keep clear tint, fields, crosses and chrome where authored | Same design with detailed running gear | Adds polish and a filtered wing seam |
| Abisal and Abisal Orgánico | Compact pigment with glow in alpha | Adds relief, polish and separate glow masks | Full pigment, surface detail and coat |
| Lazos de Palacio | Compact pigment with satin roughness in alpha | Adds raised ink, champagne trim and a firewall border | Full pigment and pearl coat |
| Vuelo Rosa | Compact ribbons, satin roughness and fuchsia bands | Adds raised ink, pink trim and two firewall accents | Full pigment and a lighter pearl coat |
| Armadura Carmesí | Crimson and gold, amber panels, blue signals and gold tips | Adds relief, clearcoat, thin frame lines and hardware trim | Full pigment, stronger lacquer on red than gold and polished hardware |
| Ojo del Tiempo | Opaque seals, brass, dominant glow hue per texel and gold tips | Independent emerald and amber signals, relief, roughness and coat | Full pigment, stronger coat on brass and jade, fine hardware trim |
| Shared hardware | Tire, hub, blade and tip colors | Adds rim and carbon blade pinstripe | Adds axle detail and blade polish |

Use `fine_detail` for optional Medium and High work and `high_detail` for the High finish. For mapped film, the optional detail map controls `fine_detail`. Keep the same uniforms on both passes and the faded blade. Share the [film coordinates](../../../app/assets/vehicle-paints/mega-stick/film.gdshaderinc) and derivative-filtered polish where appropriate. Ruby Film uses a standard material with 0.46 alpha on the translucent carrier. It needs no texture or per-panel shader. Reuse the approved art at its native resolution.

### Procedural collection

Use the [selector table](README.md#procedural-collection) to find the program and hardware layer. Each family implements `decoration()` in normalized [panel coordinates](../../../app/assets/vehicle-paints/mega-stick/layout.gdshaderinc). Keep the film selector separate from the hardware style. Use signed neutral coordinates for asymmetric art. Correct the span aspect for round details and filter narrow lines with screen derivatives.

Keep the `ALPHA` assignment in the **top-level transparent shader**. The [projected shadow classifier](../../../app/render/projected_shadow.gd) ignores includes. The solid wrapper must compile without an alpha write. Check the same aircraft after switching to Low aircraft detail and back. Frame tints belong to the installed instance and must reset when leaving a colored frame.

### Separate opacity from quality

- **Opaque** — Use [the mapped template](../../../app/assets/vehicle-paints/mega-stick/mapped.tres) as the example. Omit writes to `ALPHA`, including `ALPHA = 1.0`. Add the ID to the opaque cases in [`_show_frame()`](../../../app/aircraft/mega_stick_covering.gd) so preload and assembly both skip hidden timber. Verify the film casts a shadow. On an opaque template without `full_shader`, `low_shader` selects a cheaper program for Low **skin** quality.
- **Clear or tinted** — Keep a translucent shader and an opaque Low aircraft-detail shader in `full_shader` and `low_shader` metadata. With both keys present, `low_shader` is the opaque **aircraft** fallback. It must still support High skin detail. Preserve the tint, opaque markings and silhouette. Check overlapping layers, edge highlights and backlit ribs. The [current film](../../../app/assets/vehicle-paints/mega-stick/original.gdshader) approximates transmission with alpha and rim highlights. Opaque biplane struts cast independently.
- **Partial windows** — Use the [Armadura template](../../../app/assets/vehicle-paints/mega-stick/armadura.tres). Bind opaque and windowed shaders for both compact and detailed skins. On fixed wings, `configure_cut()` pairs the already selected opaque shader with the matching window shader. Keep controls opaque even when their coordinates match the wing. Limit visible frame groups and distinguish the assembly in the shadow cache. Check [depth prepass behavior](../../../app/render/projected_shadow.gd) separately from visible opacity.
- **Aircraft detail** selects the structure. Low skips wood on a fresh build, Balanced limits it to 18 m and Full keeps it visible. A live downgrade hides existing wood. Repainting opaque → clear can load it on demand. Check [projected shadows](../../../app/render/projected_shadow.gd) after each transition.
- **Live changes** — Keep the installed maps, trim, hardware colors and coating unchanged when the aircraft moves between detail levels. Test Follow scene with Low aircraft detail and High scene detail, then reverse the settings.

### Pack textures deliberately

Use separate source images where parts need different resolution or editing. Pack compatible charts together for runtime. Each mapped finish combines five pigment images and five technical images into **three files**, of which a build loads at most two.

| Tier | Pigment | Linear detail | BPTC texture data with mips |
| --- | --- | --- | --- |
| High | 4096 × 3072 | 2048 × 1536 | 20 MiB |
| Medium | 2048 × 1536 | Same detail | 8 MiB |
| Low | Same compact pigment | None | 4 MiB |

These are example budgets. Choose resolution from matched close-ups. Bind required `albedo_texture` and optional `high_albedo_texture` with matching aspect and channels. High falls back to compact. Check `vehicle_paint_fallbacks` so a silent fallback cannot pass a High review. For mapped shaders, `detail_texture` enables `fine_detail` on Medium and High. Keep tier-specific maps out of unconditional template dependencies.

- Sample sRGB pigment with `source_color`. Keep data linear. Identify the meaning of alpha before sharing a shader. The [Low shader](../../../app/assets/vehicle-paints/mega-stick/mapped_low.gdshader) compiles out the detail sampler, surface gradient and clearcoat.
- [Lazos de Palacio](../../../tools/skins/recipes.md#lazos-de-palacio) and [Vuelo Rosa](../../../tools/skins/recipes.md#vuelo-rosa) store roughness in pigment alpha on every tier. Keep BPTC for their grayscale height maps on desktop. DXT1 halves the map size but quantizes the small gradients used for raised ink. Check the imported format, mip bytes and decoded values on each target.
- [Armadura Carmesí](../../../tools/skins/recipes.md#armadura-carmesí) uses pigment alpha for a single cool signal. Compute transmission from the pane boundary. Check that the graph actually routes green to emission and leaves blue empty.
- [Ojo del Tiempo](../../../tools/skins/recipes.md#ojo-del-tiempo) reuses the V71 two-hue encoding with V75 gains. Trace each socket to its final color. Test both hues and unlit areas after compression. Neither mask opens a window.
- Abisal packs height, cyan emission, violet emission and roughness in RGBA. Resize each channel independently so roughness cannot premultiply the other signals. Low reads glow from pigment alpha and uses the [mean roughness for that finish](../../../tools/skins/recipes.md#mega-stick-abisal). When hue is independent of the paint, encode it in the mask as in V71. Check both hues after mip filtering. Compute the pixel-weighted mean of the source roughness channels before adding gutters.
- Match [import settings](../../../app/assets/vehicle-paints/mega-stick/abisal_signals.png.import) to the data. Enable GPU compression and mipmaps. Disable alpha border repair and premultiplication for packed signals. Check imported pixels after decompression. Keep the generator, generated assets, import sidecars and shader UIDs together.
- Extrude chart edges before generating mips. Mapped film uses 16 px at full size and 8 px at compact size. Match the shader's inner bounds and flip Blender's vertical coordinate once. Check distant views for bleed. Gutters shrink with every mip.
- Let sunlight move across the surface. Use roughness and restrained clearcoat for sheen. Mapped film derives relief from height gradients because the projected charts lack matching tangents. Reserve emission for luminous details. Keep a diffuse contribution on chrome so markings remain legible without sky reflections.

## Fit the variants

Set `metadata/mega_stick_cut = true` on the film template. [`configure_cut()`](../../../app/aircraft/mega_stick_covering.gd) supplies `cut` as section, chord origin, sweep slope and span scale. Sections 0–3 are body, wing, horizontal tail and fin. Use the same neutral coordinates on fixed panels and their moving controls.

`paint_to_model` already accounts for the hinge parents and paint origin. Transform the rest vertex once. Model X runs right, Y up and Z aft. The source uses 0.206 m per unit. `film_position(VERTEX)` already subtracts `abs(rest.x) * cut.z` from wing Z. Divide by 0.206 before adding `cut.y` for the source chart. For a metric pattern, [Circuit](../../../app/assets/vehicle-paints/mega-stick/circuit.gdshaderinc) instead adds `(cut.y + 1.45) * 0.206` metres. Reuse that conversion before applying the new artwork's own UV equations.

Use the [geometric face orientation](../../../app/assets/vehicle-paints/mega-stick/charts.gdshaderinc) to select the fuselage top or side chart. Smoothed normals pull roof stripes down the aft flanks. Keep those normals for lighting. For circular emblems, [correct span and sweep locally](../../../app/assets/vehicle-paints/mega-stick/ojo.gdshaderinc) before sampling pigment and signals together. Fade back to the shared chart near the edges so seams still meet.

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

Target `mesh_spinner`, `mesh_gear` and `mesh_tailwheel*` individually. The pattern covers the tail wheel, which spins, and `mesh_tailwheel_fork`, its wire and collar, which only steer. They share `MS_metal` with the engine. Use `MS_rubber` for the main wheels and `MS_carbon` for the blades after checking the assembled surfaces. [Pivot-based paint](../../../app/assets/vehicle-paints/mega-stick/parts.gdshader) uses `metadata/paint_in_pivot`, `paint_to_pivot` and the mesh diameter. Wheel sizes and thrust-line positions vary.

Check each variant's [hardware library](README.md#stock-covering-and-structure) before judging a repaint. A cold Low aircraft build uses the GLB. Balanced and Full require `<build-id>-hardware.res` even for opaque paint. Switch Low → Full → Low on one model and verify that the gear and wheel materials survive while their bounds follow the installed mesh.

Inherit family templates and override the dominant sRGB `albedo` alongside `shader_part` for reflection casters. Use a shared `node_layer` only for identical hardware, as in `abisal_hardware`. Use per-skin `nodes` for a distinct palette. Part numbers are local to each shader.

| Finish | Spinner | Main wheel | Tailwheel | Gear | Blade |
| --- | --- | --- | --- | --- | --- |
| Neutral | Standard | 3 | 4 | Standard | 0 |
| Both Abisal finishes | 0 | 2 | 5 | Standard | 1 |
| Lazos de Palacio | 6 | 7 | 8 | 9 | 2 |
| Vuelo Rosa | 10 | 11 | 12 | 13 | 3 |
| Armadura Carmesí | 14 | 15 | 16 | 17 | 4 |
| Ojo del Tiempo | 18 | 19 | 20 | 21 | 5 |

Each wheel is one reflection caster. The satin, armor and Ojo finishes use an area-weighted swatch for the entire mesh. Average in linear space, sampling across triangles where a color boundary crosses a face. Include the fork on the tailwheel: it wears the same material. Convert the mean to sRGB for the registry and keep the visible rubber dark in the shader.

Use the 23.69 mm [tail tire radius](geometry.json) because the fork reaches farther than the tire. For fixed gear, normalize local vertex Y from `mesh_y_min` over the Y extent supplied as `diameter`. High and low wings have different origins and heights. Check the installed blade radius before adapting a source pattern to the 26-inch propeller.

Follow the [propeller template](../../../app/assets/vehicle-paints/mega-stick/prop.tres). Keep the parked blade opaque. Give [PropellerBlur](../../../app/render/propeller_blur.gd) a blending shader through `rotor_fade`. Share the [radial color function](../../../app/assets/vehicle-paints/mega-stick/prop.gdshaderinc) across pivot YZ for blades and disc XY for the sweep. Preserve disc coverage in `COLOR.a`. Inspect stopped, partial and full blur. On this three-blade propeller, 600 rpm exercises a half fade and 4400 rpm a full sweep.

## Check the result

1. **Rebuild and audit.** Run the generator's `--check` with the [pinned visual environment](../../../app/tests/visual-env.sh), import with the pinned engine and refresh the [stock inventory](../../../tools/skins/README.md#stock-source-inventory). Compare declared dependencies with textures actually bound on each tier. Low must omit unused maps. When adding a map field, update `_resource_paths()`, `_tier_binding()`, material application and the [source audit](../../../tools/skins/audit_stock_paints.py) together.
2. **Exercise the model.** Extend [test_mega_stick_covering.gd](../../../app/tests/test_mega_stick_covering.gd). Check unique picker IDs and labels on every build. Use `COLLECTION` for the four procedural families, recording selector, program, frame visibility and hardware style. Use `ORIGINALS` for finishes sharing `original.tres` and `MAPPED` for the five-chart finishes. Both tables map the paint ID to its shader part. Add a dedicated mapped shader stem to `FILM_PROGRAMS` when it differs from `mapped`. For distinct hardware, add the five part IDs, reflection swatches and blade tip color to `HARDWARE`. Test fresh builds, repaint, cached returns, shader → factory → shader, control motion, shadows and all nine skin/aircraft-detail combinations. Check that repaint restores hardware and leaves a second model untouched. Run this test with `OPENRC_SCENE_DETAIL` set to `low`, `medium`, `high` and `extreme` to cover Follow scene. Use the [checked runner](../../../docs/tools/shared.md#one-godot-script) for affected binding, livery, picker, custom-kit and blur tests.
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
| Errors appear only on bridge shutdown | Check whether Home was still [preparing flight](../../../app/ui/home_flight_preparation.gd). Preview readiness alone does not cover this work. Repeat after preparation settles and inspect verbose logs before attributing a leak to paint. |
| A hole stays in place across paints | Inspect the assembled faces. Low wing and biplane tank panels can be tagged `XPL_plain`. Swept bellies need an outer sheet over the ply. Rudder horn plates must move with the rudder. |
| A flaw appears only at Low | Hide timber on Full to distinguish missing outer faces from a missing texture. Check the shader's opaque fallback and actual bound paths. |
| A marking slides or reverses | Inspect rest transforms, UV orientation and the sign of span. Compare control surfaces at rest and under deflection. |
| Blades change color at spin-up | Compare the parked and faded materials in a rendered view at 600 rpm. Pass the original mesh transform as a `Projection` to the `mat4 paint_to_pivot` uniform on both. |
| Gear fasteners inherit the paint | Restrict paint to the detailed mesh's neutral `XPL_plain` swatch. Check the compact mesh separately because it lacks vertex colors. |
| A gear part appears detached | Compare factory and clear finishes at the same angle. Check the R168 plates on Low aircraft detail against Balanced at the same pose. |
| Regeneration changes unrelated meshes | Repeat with identical engine and imports. Compare section arrays, normals, tangents, pivots and digests before accepting binary churn. |

For confirmed shared covering defects, repair the [owning generator](../../../research/mega-stick/build_covering.gd), [regenerate and verify](README.md#regenerate), add a targeted coverage test and inspect an opaque and a transparent finish. Preserve the rig, custom kit identity, collision and flight data.

**Finish the handoff** by updating the [finish table](README.md#finishes-from-the-blender-delivery) and [recipe](../../../tools/skins/recipes.md#fixed-wing). Record the source, reproducible command, intended differences and remaining limitations. Keep raw captures outside Git.
