# Vehicle skin toolkit

[Player guide](../../docs/AIRCRAFT-SKINS.md) · [Quality contract](../../docs/plans/vehicle-skin-quality.md) · [Kit registry](../../app/assets/skin-kit/models.json) · [Stock recipes](../../app/data/vehicle_paints.json)

For stock artwork, start with [inventory](#stock-source-inventory) and [studio previews](#inspection-and-previews). For player templates, [generate](#generate) the kit, then [export and check](#export-and-check). Keep project files and captures outside the runtime tree.

## Develop a stock skin

The [Soaring Trainer](../../assets/aircraft/glider-trainer/README.md#paint-and-navigation-lights) shows how to replace a factory vertex livery while retaining its canopy and shared finish. Set `vertex_color_use_as_albedo` to `false` on a material that receives complete replacement artwork. Omit it to preserve the imported setting. A binding with `vertex_paint` needs vertex colours enabled and cannot specify this override.

Use the [tier contract](../../docs/plans/vehicle-skin-quality.md#player-controls-and-quality-contract) for every new appearance, including generated and animated finishes. For the Mega Stick family, follow the [adaptation guide](../../assets/aircraft/mega-stick/SKINS.md) alongside this checklist.

1. **Identify the selection.** List the Home build IDs and variants. Keep one stable ID per appearance, including its favorite. Check that picker labels are distinct within each build. Verify the assembled mesh, UVs, moving pivots, light groups and current material users. Keep player archives on their original model and kit identities.
2. **Choose the paint layer.** Share hardware in the family base. Use exact node overrides for exceptions. Use rest-space projection for overlapping UVs and filters for subpixel edges. Split files for independently edited parts or different texel densities. Reuse identical resources and avoid upscaling. Keep sources, licenses, hashes and the reproducible generator together.
3. **Prepare the tiers.** Start with High and check the closest useful view. Confirm the largest approved art, readable markings, relief, specular response and any coating. Compare Medium at the same angle with compact color and retained finish maps. Check Low with optional maps and fine work removed. Keep palette, legibility, opacity, metal boundaries, emission, silhouette and motion. A procedural design can share shader code at all tiers.
4. **Bind once per build.** [SkinQuality](../../app/render/skin_quality.gd) resolves Follow scene and explicit choices. Share immutable resources, duplicate mutable materials and keep the active model intact on a failed install. Test predicted paths, loaded textures, dimensions, shader parameters and `vehicle_paint_fallbacks`. Check the [Home preparation rules](../home_preview/README.md) before shipping changes to its inputs.
5. **Prove the result.** Run the [inventory](#stock-source-inventory), [binding checks](../../app/tests/test_skin_bindings.gd), [paint tests](../../app/tests/test_vehicle_paint.gd) and affected model and [kit checks](#export-and-check). Exercise High → Low → High, luminous → plain → factory, a second untouched instance and Home → activity → Home. Check every variant at all three tiers. Vary structural detail separately.
6. **Inspect matched renders.** Start at 1920×1080 in [both studio environments](#inspection-and-previews). Review flanks, top, underside, distant mips, deflected controls, backlit glass, seams and shadows. Compare tire, hub, gear, spinner, blade tips and blur in motion. Render the partial fade in the scene tree to catch incorrect pivot transforms on copied blades. Measure load, switching, memory and frame time on target hardware before making performance claims.

### Interchangeable ground vehicle bodies

Treat body geometry and paint quality as separate choices. Check the factory mesh and every replacement. Bind a mapped material in the family base only if its named slot exists on all bodies. Keep glass and lamp names stable so damage and lighting can identify them. Leave small marks on independent surfaces when the underlying grain tiles or mirrors. Read the lettering from both sides.

For the [Névé collection](../ground/README.md#rcv-53-interchangeable-bodies), inspect the same front view at High, Medium and Low. Inspect both flanks, the roof, the underside and the rear at the same tier. Leave space for the top of the exhaust stacks and both ends of the tracks.

```sh
python3 tools/skins/audit_stock_paints.py
python3 tools/godot/run_checked.py --timeout 300 --label neve-finishes -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --resolution 1920x1080 \
  --script "$PWD/tools/skins/paint_preview.gd" -- --fleet --vehicle=neve-360 \
  --views=front34,right,left,top,below,rear34 --zoom=0.86 --size=1920x1080 \
  --out="$PWD/tmp/neve-finishes"
```

Use a fresh output directory on a [render host](../../docs/tools/test-hosts.md). Run `test_skin_inventory.gd`, `test_skin_bindings.gd` and `test_vehicle_paint.gd` through the [checked runner](../../docs/tools/shared.md#one-godot-script). Confirm the selector loads the right mesh again after switching bodies, then remove and restore the cab in the garage.

## Stock source inventory

Run [the source audit](audit_stock_paints.py) on its own to check declared resources, including optional High textures, without starting Godot. To include the actual Home providers and their tier choices, use a fresh scratch directory on an admitted host. Run from the repository root.

```sh
work="$(mktemp -d)"
python3 tools/godot/run_checked.py --timeout 120 --require-text "0 failed" -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script res://tests/test_skin_inventory.gd -- --report="$work/home.json"
python3 -B tools/skins/audit_stock_paints.py --inventory "$work/home.json" --out "$work/stock.json"
```

The join checks the registry hash. Regenerate both files after changing any source. `home.appearances` lists the vehicle, visual family, build ID, kit, scene and direct dependencies per tier. `families` records shared bases, optional components and layer references. `rules` keeps the authored material names, node patterns, colors, maps and finish values. `resources` contains source hashes, image headers and import settings. Source bytes count each direct path once per appearance and tier. They exclude indirect inputs, decoded buffers, renderer allocations and optional player archives.

The audit catches duplicate JSON keys, unknown finish fields, broken layer references, missing files, invalid colors and factors, incorrect mip or compression settings, normal import mismatches, incompatible High atlas pairs and missing Low roughness means. It does not merge glob matches, inspect decoded pixels or prove a surface was painted. Run [binding tests](../../app/tests/test_skin_bindings.gd) and the [built appearance probe](../../research/performance/README.md#one-stock-appearance-vq-02-sk0) for those runtime checks.

## Inspection and previews

Helper tools (Python from `.tools/visual-venv`, Godot windowed for renders):

```sh
python tools/skins/glb_inspect.py <model.glb> [--material <name>]   # materials, nodes, bounds, UV traps
python tools/skins/paint_audit.py <model.glb> <mat>[,<mat>] <W>x<H>  # texel density, stretch, conflicts
python tools/skins/normal_mip_audit.py <normal.png> [more-maps...]  # RGB normal variation at 2, 4 and 8 texels
python tools/skins/test_paint_audit.py
```

Inspect unassigned and UV-less primitives before choosing a part atlas.
The shared stock reader expects indexed triangles with float positions, normals
and UVs. Each requested material needs some usable UV area. The audit measures
the ratio between the strongest and weakest sampling directions. Use its
weak-direction letter estimate as a starting point and inspect the intended
island. The 512² grid compares triangle centres and can miss overlaps.

For RGB tangent normals with dimensions divisible by eight, compare the
length loss of block averages before renormalization. Higher loss identifies
maps worth a moving-light review. See the [method and stock comparisons](../../docs/research/vehicle-skin-rendering-2026-12-20.md).

Use an admitted rendering host and a fresh absolute output directory. The [studio](paint_preview.gd) runs the Home builders with stock selections, including nested variants, the quad, trucks and blimp. The fleet pass captures all tiers at 1920×1080 in `low/`, `medium/` and `high/`. Check the build count against three times the inventory size.

```sh
python3 tools/godot/run_checked.py --timeout 1200 --require-text "builds," -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --windowed --resolution 320x200 \
  --script "$PWD/tools/skins/paint_preview.gd" -- --fleet --env=sky --out="$work/fleet"
```

Add `--vehicle=<id>` to limit the fleet pass. For one appearance, replace `--fleet` with `--vehicle=<id> --skin=<build-id> --skin-quality=high --size=1920x1080`. Omit `--skin` for the default. Use `--views=front34,below,rear34`, `--focus=x,y,z` and `--zoom=2` for close inspection. Single builds default to 1600×1000.

The default `--env=sky` reflects the sky as the game does. Compare it with `--env=flight` (constant ambient, reflections off) to see a finish without reflections. Keep `--aircraft-detail=low|balanced|full` fixed. Test Follow scene with `--skin-quality=scene` and `OPENRC_SCENE_DETAIL=low`. For timed poses, use the [blimp preview](airship_paint_preview.gd). For lighting, use [matched sun angles](../../docs/tools/graphics.md#stock-finish-comparison).

## Independent glider review

Use this review loop for the [Soaring Trainer](../../assets/aircraft/glider-trainer/README.md#paint-and-navigation-lights).

1. Give an independent reviewer the reference finishes, a short description of each design and the first renders. Ask for a critical visual audit before explaining your own assessment. A review agent can do this when available. The reviewer should open the images, name the affected skin, angle and part, describe what is distracting or missing, and rank actionable changes.
2. Run the studio command above with `--fleet --vehicle=glider_trainer --views=front34,right,left,top,below,rear34`. Compare the same pose at High, Medium and Low. Repeat with `--env=flight` and a fresh output directory. Include close views of the pod, tail and servo covers, plus a flight capture with the controls off neutral.
3. Ask whether each design is recognizable at a distance, distinguishes top from bottom and rewards a closer look. Check for empty areas, repetitive texture competing with markings, mirrored numbers, distorted spots, metal spilling into paint, and symbols clipped by moving parts. Recheck repeats and fine lines in motion.
4. Fix the source, regenerate and reimport. Give the reviewer the same angles again. Keep before and after captures in task evidence. Record any unresolved findings and distinguish rendered stills from motion checks.
5. Run the [Home roster test](../../app/tests/test_home_vehicle_roster.gd), stock inventory and paint tests. Switch skins in Home, fly and return with the selected paint. Review the generated texture hashes with the [stock audit](#stock-source-inventory).

## Avanti REVOC release check

Run the following command with the pinned visual environment.

~~~sh
"$(app/tests/visual-env.sh)" tools/skins/check_revoc.py
~~~

The checker rebuilds the four RGB atlases from the Avanti mesh and REVOC artwork. It verifies PNG integrity, dimensions, colour mode and every decoded byte. It refuses added metadata, animation and alpha. Lossless compression can change the PNG bytes across platforms. The general generator still supports byte-exact checks in the original encoding environment.

## P-51D finishes

All P-51D finishes share one skin made of two shader includes. A livery is one short shader between them.

| File | Contents |
| --- | --- |
| [p51d_skin.gdshaderinc](../../app/aircraft/p51d_skin.gdshaderinc) | Uniforms, part numbers, insignia, lettering, stripes and paint layers |
| [p51d_skin_surface.gdshaderinc](../../app/aircraft/p51d_skin_surface.gdshaderinc) | Plates, joints, fasteners, rivets, relief and stains |
| [p51d_factory.gdshader](../../app/aircraft/p51d_factory.gdshader) | Stock finish. The paint adapter for player sheets edits two of its lines as text |
| [vehicle-paints/p51d-mustang-120/](../../app/assets/vehicle-paints/p51d-mustang-120/) | One `.gdshader` and one `.tres` for each livery |
| [build_p51_markings.py](build_p51_markings.py) | Atlas of codes, serials and stencils. `--check` compares it with the shipped files |
| [build_p51_radiolink.py](build_p51_radiolink.py) | Radiolink logo atlas, with the same `--check` |

To add a livery, copy the closest shader and rewrite its `scheme(p, n, c)`. Then register it in `vehicle_paints.json` with only a `covering`.

- `p` is the point in the airplane's frame in metres and `n` its direction. `part` tells the kind of part.
- Use `flank()`, `plan()` and `vertical_tail()` to place artwork, so that it crosses joints without breaks.
- Declare each color as `uniform vec3 name : source_color`. The Compatibility renderer shows color constants too dark. Do not give a local variable the name of a color uniform.
- Make the top and the belly different, and check the livery at 40 m and 100 m.
- Set `c.wear` for stains and `c.gloss` for a clear coat.

## Generate

Edit player copy in `tools/skins/locales/*.json`. Run `python tools/skins/build_guide.py` and `--check` first. The guide includes
all nine simulator languages, image and Blender prompts, and community submissions.

For a guide-only update, regenerate the standalone guide, then run
`python tools/skins/build_guide.py --refresh-kits --output-dir <fresh-external-scratch>`.
This copies the registered ZIPs while replacing only `guide.html`, checks every
other entry's digest and attributes, and leaves the source archives untouched.
Review and install those ZIP copies in the checkout, then run
`python tools/skins/test_skin_kits.py`. No Blender rebuild is needed when the
models, paints, metadata, scripts and original rights notices are unchanged.
Use `python -m unittest discover -s tools/skins -p test_guide_refresh.py` for the
documentation-refresh boundary.

For an authorized supplemental-notice update, run
`python tools/skins/build_guide.py --refresh-notices --output-dir <fresh-external-scratch>`.
This replaces only `BETA-DISTRIBUTION.txt` from the registered family's source
notice, or the project's own `ASSET-LICENSE.txt` provenance notice for Twin Porter.
It retains original third-party licences, guides, artwork, models and metadata.
Review and install the resulting ZIP copies, then run the same checks above.

The procedural families and Turbo Lumber need a prepared scene. Run the
checked Godot exporter for each of `jensen-das-ugly-stik-60`, `stik-electric-6s`, `gp-extra-300s-60`,
`p51d-mustang-120`, and `turbo-lumber-evolution`:

```powershell
$GodotWindows = (Resolve-Path '.tools/Godot_v4.8-beta2_win64_console.exe').Path
python tools/godot/run_checked.py --timeout 180 -- $GodotWindows --headless --path app --audio-driver Dummy --script ../tools/skins/export_procedural.gd -- <family> <absolute-output-directory>/<family>.glb
```

Create the output directory first. The exporter validates the stock model before
copying it, applies the same paint mapping as the runtime and reports its identity.
The neutral six-view starters for Extra, P-51 and Timber are not stock-paint bakes;
unchanged packaging yields neutral paint. Projection overlaps and seams are
intentional limitations documented in the guide. Both Ugly Stick families retain the
existing covering atlas; electric 6S has its own model and package identity.
Hidden maintenance/fracture subtrees are omitted from the editable
kit copy where required for glTF import; runtime nodes remain intact.

Then use Blender 5.2.2:

```sh
blender --background --factory-startup --python-exit-code 1   --python tools/skins/build_skin_kits.py -- --prepared-dir <absolute-output-directory>
```

Optional trailing family IDs rebuild only those kits; `--output-dir` builds into
scratch. The generator checks imported GLB hashes or prepared-scene hashes against
the registry, and writes each ZIP atomically. Source deliveries and stock GLBs
are unchanged. `.blend` output need not be byte-identical across rebuilds.

Two optional registry fields cover airplanes whose paint is not all in the GLB:

- `paint_source`, in a paint group, names the image when the game installs it at load time (A-10).
- `solids`, next to `paints`, lists materials that have a plain colour and no UVs (the cowl and fairings of the
  Impulso XL). The Blender exporter writes their Base Color. `pack_image.py` leaves them at the stock colour.
  Images and solids share the limit of nine materials.

A translucent print keeps its opacity in the alpha channel of its PNG.

Then compact the new kits. [`compact_kits.py`](compact_kits.py) recompresses only
`Aircraft.blend` with a long zstd window, checks that the expanded model and every
other member are unchanged, and writes copies to scratch. It needs the `zstd`
command. On 23 December 2026 it took the 18 kits from 199.8 to 148.3 MB, mostly
from repeated packed images in Turbo Lumber.

```sh
python3 tools/skins/compact_kits.py --output-dir <fresh-external-scratch> [family ...]
```

Replace the stock ZIPs with the reviewed copies (move them, because other local
checkouts can share the old files through hard links) and run `test_skin_kits.py`.

Each kit contains `Aircraft.blend`, `Export OpenRC Skin.py`, `pack_image.py`,
`kit.json`, numbered `Paint-NN.png` / `UV-NN.png` pairs, `README.txt` and `guide.html`.
The guide is stamped with its aircraft family. `kit.json` records material groups,
base-color factors, source dimensions, template kind and stock compatibility hash.
The HX boom is proportionally reduced from 8192 × 880 to 4096 × 440.
The Turbo Lumber and MoonRunner kits also include the original asset attribution
and beta-specific distribution notice. Their technical paint-editing workflow
does not itself establish permission to modify or redistribute the asset.

## Stock vehicle paints

See [model recipes](recipes.md) for [helicopter and blimp finishes](recipes.md#helicopter-and-blimp), [fixed-wing markings](recipes.md#fixed-wing), [Avanti UVs](recipes.md#avanti-artwork) and the [Stik atlas](recipes.md#procedural-stik-atlas). Stock liveries use the verified factory asset or an approved alternate model.
`app/data/vehicle_paints.json` lists them per vehicle: an
always-on `base` (the HX-700 carbon fibre, which the Blender export left as a
white unbaked procedural) and named skins chosen in Home's paint gallery.
[VehiclePaint](../../app/render/vehicle_paint.gd) matches material names and mesh
patterns before lighting, rotor blur and damage. It copies standard materials
or installs per-mesh `spatial_shader` instances. See the [agent workflow](../../.agents/skills/openrc-skins/SKILL.md).

### Color and finish maps

- Put markings in sRGB `albedo_texture`. Pair a larger `high_albedo_texture`
  with compact color of matching aspect and channels. High selects one and
  reports a fallback if the optional file fails. Replacing color clears
  inherited High art. Keep mipmaps and extrude atlas gutters.
- For standard materials, keep roughness and metallic data linear and use
  OpenGL +Y normals. Record the mean for each replacement roughness map in
  `detail_map_means`. Low uses that mean times the roughness factor. Preserve
  the metallic mask and use black emission color for map-only glow.
- A mapped spatial shader receives `albedo_texture` and optional linear
  `detail_texture`. Declare the actual samplers, document channels and skip
  optional reads with `fine_detail` or a dedicated Low program. Keep tier-specific textures out of template
  defaults. Additional channels need explicit support in prediction, binding,
  the source audit and tests. See [mapped Mega Stick film](recipes.md#mega-stick-mapped-film) for emissive, satin and partially transparent examples. Check the [structural fallback](../../assets/aircraft/mega-stick/SKINS.md#separate-opacity-from-quality) on mapped wings with windows.
  Compare decoded data against the generated images after import. Check small
  height gradients separately from pigment, especially on near-white finishes.

### Stock glazing and opacity

For a standard material, omit `transparency` to keep the imported mode or declare
one of the following in a material or node binding.

| Mode | Use | Projected shadow |
| --- | --- | --- |
| `opaque` | Solid panels including the MT8's printed smoke windows | Solid |
| `blend` | An alpha-blended surface such as clear film | Excluded |
| `depth_prepass` | Glazing with a depth prepass, including Élan 35 and the HX-700 visor | Solid |

`albedo` accepts an sRGB tint with optional alpha. For either transparent mode,
an optional numeric `opacity` from 0 to 1 replaces that alpha factor. The
texture's own alpha still multiplies the factor. Keep glass and opaque frames
on distinct targets. A change in shadow casting requires a fresh preview build.
The legacy `glazed_albedo: true` flag means `depth_prepass`. Do not combine
it with the new fields or assign them to a custom shader.

Use `"cull": "back"` for a closed glass shell, so its far wall does not show through the near one. Omit it to keep the
imported mode; `"disabled"` draws both faces.

Run the [stock finish comparison](../../docs/tools/graphics.md#stock-finish-comparison)
to inspect direct sunlight and gray-card contrast. Check the assembled model
separately for overlapping glass, cockpit visibility and blade motion.

### Shared finishes and part overrides

Bindings may set albedo/emission colours and maps, metallic, roughness,
clearcoat, and object-space triplanar detail: the shared CC0 twill-carbon,
brushed-metal and rubber maps in `app/assets/vehicle-paints/shared/`
(ambientCG, see its `LICENSES.txt`). With a `roughness_texture`, `roughness`
is its multiplier. Low skin quality skips replacement normal and roughness maps.
Keep albedos out of pure black (charcoal plastic and rubber sit near sRGB
`#19`–`#20`) and keep `Pala_Carbono` dark: the rotor blur samples its colour.

Per-part rules use the same mesh-node globs. `base_nodes` always applies (part
finishes such as TiN shock shafts, powder-coated springs, glass-filled nylon
arms or red urethane bump stops); give it finishes, not colours a skin changes.
`default_nodes` applies with the delivered paint, and a skin's `nodes` with that
skin, for parts that carry a scheme's own colours, for example the MT8's
machined shock bodies and anodised caps. Models delivered with their own artwork
(the Big Gasser's four GLBs) take their finish from `liveries`: one entry per manifest
livery id, written like a skin, the default model first. Player kits ignore it. A skin may map exact mesh-node names
to minimum Godot LOD biases in `node_lod_bias` when simplification distorts a painted
line. REVOC Custom uses this on the Avanti fuselage. Changing skins restores the
original node bias.

Use `same_as` for shared family rules. The procedural Ugly Stik materials are named
`profile:colour` (`aluminum:858d91ff`) and are shared across parts (wheel hubs
and engine case), so the Ugly Stik landing-gear finishes bind by node:
rubber-grain tyres, brushed hubs, the brushed 2024-T3 strap, piano-wire nose leg
and black-oxide collars. `stik-electric-6s` reuses them with `same_as`.

A vehicle may also define `layers`, applied only on request
(`VehiclePaint.apply(root, id, skin, ["inspection"])`). A layer binds by material
name or, under `nodes`, by mesh-node glob with `"*"` for all of a node's
materials. The HX-700 `inspection` layer is the colour key of the advanced
mechanics view (`app/tools/inspect_hx700.gd`). Orange is servo input, red the
fixed swashplate and blue rotating parts. Violet is the swashplate driver, yellow
the pitch links and green tail control. Steel, nylon, screws and carbon keep
their real finish. Painting is authoritative for its own copies, so a layer
switched off returns those surfaces to their base finish. Do not bind the
articulated landing gear's `Plastico_Grafito`. A duplicate of that imported
material on its surface logs a dummy-renderer error when the model is freed. The
mechanics view's fresh technical gear materials do not.

Every registry image imports with mipmaps and high-quality VRAM compression;
normal maps also set `compress/normal_map=1`. Godot only detects 3D use in the
editor, so set these in the `.import` files of new textures, then reimport.

Generated textures (canopy and boom liveries, re-tinted Monster Car 2 livery and
emission maps) come only from assets already in the repository. Canopy designs,
including the mirrored "HX-700" lettering (Noto Sans, SIL OFL), are evaluated in
the canopy's model space and baked through its plan-projected UVs:

```powershell
.tools/visual-venv/Scripts/python.exe tools/skins/build_vehicle_paints.py
.tools/visual-venv/Scripts/python.exe tools/skins/build_vehicle_paints.py --check
```

`--check` is byte-exact with the visual venv's Pillow 12.3.0 and NumPy 2.5.3;
another Pillow/FreeType build may anti-alias the lettering differently.
Import new outputs once with Godot `--headless --path app --import`. A colour-only
skin (all MT8 schemes) needs no texture: edit the JSON only.

### Packed roughness and metal trial (VQ-02-SK4)

Keep the grayscale `roughness_texture` and `metallic_texture` masters. Only
trial `packed_rm_texture` on a standard material when the two masks use the
same dimensions, UVs, filtering and mip chain. Use a linear RGB texture with
red fixed at 255, roughness in green and metallic in blue. Leave occlusion on its
existing binding. Record the standalone roughness mean in `detail_map_means`.

High and Medium select the same texture for both slots. An unavailable pack
falls back to the separate files and records both paths in
`vehicle_paint_fallbacks`. Low uses the standalone metal mask and scalar
roughness. Replacing either source in a layer discards the inherited pack.
Use `"packed_rm_texture": null` to switch back to the originals explicitly.

Run the [comparison](check_packed_masks.gd) with the pinned editor on a
[desktop render host](../../docs/tools/test-hosts.md) with BC1 and BC7 support.

```sh
python3 tools/godot/run_checked.py --timeout 120 --require-text 'Packed mask comparison: complete' -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --windowed --resolution 320x200 \
  --script "$PWD/tools/skins/check_packed_masks.gd"
```

The tool reads the original grayscale PNGs, builds mipmaps, compresses the
candidate in memory and binds it to the HX-700 tail blades and Ugly Stik film
through the production builder. It reports compressed image bytes across all
mips and top-level mean absolute and peak errors against each source in 8-bit
units. The separate baseline uses the installed textures decoded to L8.
Completion verifies the binding. Review the errors and highlights before
adopting a pack. No files are installed or changed. The [packed mask decision](../../docs/decisions/presentation.md#skin-texture-budgets) explains why the shipped masks remain separate.

## Export and check

From an extracted kit, edit the paint images and run standard-library Python 3:

```sh
python pack_image.py --output my-design.orskin --label "My design"
```

A single-image kit also accepts an explicit PNG argument. The legacy X8 packer
calling convention remains supported. For Blender painting, run the embedded
exporter or use:

```sh
blender --background --factory-startup Aircraft.blend --python-exit-code 1   --python "Export OpenRC Skin.py" -- --output my-design.orskin --label "My design"
```

The exporter rejects geometry, UV, material-slot and unsupported-shader changes.
It emits only paint materials and PNGs, deduplicating shared textures. The image
packer checks bounded PNG decoding, dimensions, checksums, aggregate pixels and
atomic failure. The runtime independently validates the archive and exact stock
identity; it applies instance-owned materials to the verified model.

From the repository root:

```sh
python tools/skins/build_guide.py --check
python tools/skins/test_audit_stock_paints.py
python tools/skins/test_pack_image.py
python tools/skins/test_skin_kits.py
```

Use the [checked Godot runner](../godot/README.md) for:

- `res://tests/test_custom_skin.gd`: malformed archives, compatibility, isolation
  tiered uploads and existing X8 imports.
- `res://tests/test_skin_fleet.gd`: every catalog ID, import/selection, texture
  assignment, stock geometry and wrong-family rejection.
- `res://tests/test_procedural_skin.gd`: projected geometry, LODs, preserved shader
  coordinates and material properties. Re-encoding a copied Godot mesh can change
  normals/tangents by less than 0.0002; triangle positions remain unchanged.
- `res://tests/test_skin_tools.gd`, `test_livery_picker.gd`,
  `test_aircraft_liveries.gd` and `test_ui_preview_requests.gd`: dialog, selection
  and preview regressions.

The adapter compatibility hash binds the verified model manifest and adapter
source; Timber additionally binds the visual-detail layer used before mapping.
Exported applications carry those source proofs and the kit JSON. A changed
mapping requires regenerating identities, prepared scenes and kits together.

[CustomSkin](../../app/aircraft/custom_skin.gd) accepts exact reviewed identity pairs only. Verify matching targets, transforms, triangles, UVs and materials before extending compatibility. Keep electric and glow Stik packages distinct. When a repaired GLB keeps its distributed kit, list the pair in `RETAINED_PAINT` and record the new file as `source_sha256` in the registry. See the [Timber LOD proof](../../docs/research/timber-integration/TT-21/lods/README.md) and [prompt findings](../../docs/research/aircraft-skin-prompts-2026-10-28.md).

## Evidence

Keep raw captures outside Git. Existing Windows reference sets under `D:/OpenRCsimulator-evidence/` include `neon-ronin/`, `{silver-ace,blackbird,honeybee}-20261114/` and `release-skins/`. Use them only for their original builds. Record engine, renderer, vehicle, paint, tier, detail, camera and source identity with new comparisons.
