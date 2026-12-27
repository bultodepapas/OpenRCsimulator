# Tree tools

These tools bake the field-tree atlas, place the trees and woodland margins, and capture, compare and measure trees. The [tree plan](../../docs/plans/tree-forest-quality.md) owns what the game draws and the open work. The [vegetation library](../landscape/vegetation/README.md) owns the close downloaded plants, and the [grass guide](../grass/README.md) owns foreground grass.

| Task | Tool |
| --- | --- |
| Rebuild the atlas, material mask and catalog | [`build.py`](#bake-the-tree-atlas) |
| Regenerate or check the tree positions | [`place.py`](#l6bl7-placement-and-rendering) |
| Regenerate or check the woodland margins | [`place_woodland_edges.py`](#decorative-woodland-margins) |
| Regenerate or check the quad's trunk and leaf profiles | `fpv_profiles.py` (`--check` verifies `app/data/fpv_tree_profiles.json`) |
| Check draws, tree identity and repeatability | [`check_review.py`](#l6bl7-placement-and-rendering) |
| Check tree wind | [`check_wind.py`](#tree-wind) |
| Capture the field or a source gallery | [`quality_capture.gd`](#capture-the-field-or-a-gallery) |
| Compare filtering | [Bark](#imported-bark-filtering-l6b-r2) · [maple](#maple-alpha-coverage-filtering-gdu-11a--l6) |
| Compare lighting | [Cards](#tree-card-lighting-l8a-r5) · [downloaded trees](#native-imported-tree-comparisons) |
| Measure cost | [Static view](#native-imported-tree-comparisons) · [real flight](#native-flight-and-forest-review) |
| Check an exported pack | [Library](#check-an-exported-pack) · [fern and shrub](#woodland-fern-card-review-l7-r7) |

## Rules for every run

- Use the pinned Godot 4.8-beta2 (`app/get-godot.sh`), Node 24 and the Python environment from `app/tests/visual-env.sh`. Linux captures use Xvfb; Windows runs Godot natively.
- Give each run a new or empty output directory under the [scratch policy](../../docs/TOOLS.md#scratch-and-caches). The PowerShell examples use `F:` on the owner's Windows workstation. Most tools refuse to overwrite evidence, but `check_review.py` replaces its own files.
- The captures need a real display and the Compatibility renderer unless a section says otherwise. Headless tests skip their pixel checks.
- Run timings alone on the GPU, on a [suitable host](../../docs/tools/test-hosts.md). Images from llvmpipe say nothing about real frame times.
- A "frozen app" is a separate, already imported copy of `app/`. Compare two copies with identical size, scene detail and wind settings.
- Static scenes and offline camera tracks do not measure flight performance, and pixel metrics do not establish what a pilot can read.

## Bake the tree atlas

```sh
npm ci --prefix tools/trees
PYTHONDONTWRITEBYTECODE=1 "$(app/tests/visual-env.sh)" -m unittest discover -s tools/trees -p 'test_*.py'
PYTHONDONTWRITEBYTECODE=1 "$(app/tests/visual-env.sh)" tools/trees/build.py --out /tmp/tree-field-A --recipe field
PYTHONDONTWRITEBYTECODE=1 "$(app/tests/visual-env.sh)" tools/trees/build.py --out /tmp/tree-field-B --recipe field
python3 tools/trees/verify_bakes.py /tmp/tree-field-A /tmp/tree-field-B
```

`verify_bakes.py` requires the same inputs and compares every artifact, including all 15 raw frames.

| `build.py` option | Meaning |
| --- | --- |
| `--recipe field` | The source set the game ships |
| `--recipe legacy` | **The default.** The historical Quaternius cards, kept for comparison |
| `--recipe realistic` | The [previous oak/maple/pine set](../../docs/research/visual-quality-implementation/L6c/vegetation-renewal/README.md). Its maple slot does not match the current beech atlas |
| `--source-recipe FILE` | An explicit pinned glTF/GLB recipe in JSON, instead of `--recipe` |
| `--match-atlas PNG` | For a palette or mask-only change. Sets the mask alpha to an existing atlas in the repository, without changing that atlas |
| `--godot` | Another path to the pinned engine |

The field recipe keeps the catalog slot names stable:

| Slot | Source asset ID | Source |
| --- | --- | --- |
| `CommonTree_1` | `landscapelab:quercus` | LandscapeLab Quercus |
| `CommonTree_3` | `landscapelab:fagus` | LandscapeLab Fagus (beech) |
| `Pine_1` | `landscapelab:pine` | LandscapeLab joined pine |

The tool verifies all source hashes, validates the glTF, scales each tree to 1 m height on a bottom-center pivot, renders source and derived comparisons, builds the atlas, repairs alpha borders and inspects every mip level. It keeps the supplied geometry, UVs, normals, textures, alpha cutoff and material names. Engine errors and timeouts stop it. It never writes to `app/`.

**Acceptance gates.** Each 1024² raw image becomes a 512² tile:

- transparent margin of at least 16 px;
- silhouette IoU of at least 0.995;
- RGB mean error of at most 0.05/255;
- at most 0.1% of common opaque pixels differing by more than two levels.

The adapter accepts vertex colors up to 1.0002 and clamps them to 1. Any other source validation error is refused. The bake is unshaded and has no normals, so close crowns look flatter than the source mesh.

**Material mask.** `foliage_mask.png` shares the atlas UVs. Red separates leaves from bark by the exact glTF material name: `branches`/`leaves` for Quercus and Fagus, `branches.001`/`leaves.001` for Pine. The game reads it as linear data and varies foliage only. Unknown names are refused, and the raw mask alpha must match the albedo exactly. The fourth tile stays transparent.

### Promote a bake

1. Review the source/derived comparisons, mips, repeat bake and collision effect. A source or palette change needs human review.
2. For a mask-only change, bake with `--match-atlas app/assets/landscape/trees/atlas.png`. It rejects a silhouette IoU below 0.995. Never use it to force a different source silhouette onto the atlas.
3. Copy only the atlas, foliage mask, catalog, aggregate license and three slot notices to `app/assets/landscape/trees/`. Do not overwrite imported assets while an editor or test is running.
4. Refresh `assets/landscape/PROVENANCE.json` and the proof reports once the hashes are final. A later bake must reproduce the shipped atlas byte for byte.
5. Run `app/test.sh` and the card fixture below, then `app/export.sh` in a fresh clone. `check_field_pack.gd` loads the catalog, license and atlas from the packs. No GLB, source texture, npm package or generator belongs in the exported tree family.

```sh
mkdir -p /tmp/tree-card-review
LP_NUM_THREADS=1 xvfb-run -a "$(app/get-godot.sh)" --path app \
  --rendering-driver opengl3 --audio-driver Dummy --script "$PWD/tools/trees/inspect_cards.gd" \
  -- --out=/tmp/tree-card-review
```

The fixture shows the runtime cards in four rotations. The transparent card frame extends below zero while the visible trunk stands at zero; the center is `pivot_y_m`, not half the image height. Runtime import is lossless with straight alpha, alpha-border repair and mipmaps, and 3D auto-compression off.

Evidence: [current field recipe, atlas and collision proof](../../docs/research/visual-quality-implementation/L8a-R3/README.md). The [L6b-R2 mask verifier](../../docs/research/visual-quality-implementation/L6b-R2/foliage-mask/fixtures/verify_mask.py) applies only to that report's retained Quaternius atlas.

## L6b/L7 placement and rendering

`place.py` regenerates only `objects` in the default field: 480 near and 1,200 far trees on a 0.25 m grid. Positions are relative to the pilot (NED) and are derived estimates, not surveyed geography.

```sh
python3 tools/trees/place.py --check   # verify the committed field; writes nothing
python3 tools/trees/place.py           # rewrite app/data/fields/default.json
python3 tools/trees/test_place.py
```

| `--recipe` | Layout |
| --- | --- |
| `groves-v2` (default) | The `groves-v1` near trees, with the far sites as single-species woods clear of roads, farms and woodland margins. [Evidence](../../docs/research/visual-quality-implementation/L7-R4/README.md) |
| `groves-v1` | Near trees grouped in woods, hedgerow lines and solitary trees, with frozen trees in the two skyline sectors that hold landmarks. [Evidence](../../docs/research/visual-quality-implementation/L7-R3/README.md) |
| `habitat-v1` | Scattered near trees and twelve irregular far patches |
| `existing` | The oldest layout, with circular far patches |

Seeds, spacing, gaps and keep-out distances are constants at the top of [`place.py`](place.py). Generation takes about 11 s. The script writes CRLF on every OS, matching `.gitattributes`, so hash pins agree.

After a run or an edit:

1. Run `python3 tools/scenery/place.py --check`; landmarks must not move.
2. Regenerate `tools/scenery/bake_countryside.py` and `tools/trees/place_woodland_edges.py`. `woodland_edges.json` pins the text of `place.py`, so any edit to that script needs this step.
3. Update the field pin in the [companions](../companions/README.md).

Generate a historical layout only in a copy of the field, with `--field`. Checking an old recipe against the current field correctly fails.

```powershell
New-Item -ItemType Directory F:/OpenRC/tree-layout-new | Out-Null
Copy-Item app/data/fields/default.json F:/OpenRC/tree-layout-new/historical-field.json
python3 tools/trees/place.py --recipe existing --field F:/OpenRC/tree-layout-new/historical-field.json
python3 tools/trees/place.py --recipe existing --field F:/OpenRC/tree-layout-new/historical-field.json --check
```

`habitat_diagnostics.py --out <new JSON>` audits coverage, spacing and visible gaps of the `existing` and `habitat-v1` recipes on the CPU. `--check` fails if either breaks the placement contracts.

**Rendering contract.** The loader accepts at most 1,680 positions within 1,500 m. Cards share eight sector batches, use six triangles each and cast no shadows. Species, height and yaw come from a position hash that the CPU and the shader must compute identically: it uses offset +2400, or +8192 when a south or west coordinate falls below that range. Near trees come first in each batch, so a capture can show only them through `near_instance_count`. Only far cards get the alpha compensation for averaged mips.

`check_review.py` imports the app, measures draws, checks all 1,680 identities through the GPU, repeats 13 PNGs byte for byte and runs `tests/test_treeline.gd` with a real renderer. It needs `xvfb-run`. `app/capture.sh` runs it too.

```sh
python3 tools/trees/check_review.py --app app --godot "$(app/get-godot.sh)" --out /tmp/l7-forest-review
```

## Tree wind

Trees read the session's shared wind and simulation clock, and stay still in calm weather. Field cards lean rigidly. Close downloaded trees bend and flutter through `app/scenery/imported_tree_wind*`; flutter changes shading only.

A downloaded tree moves only if it has a measured limit in `TREE_WIND_LEAN_LIMITS_M` ([`imported_vegetation.gd`](../../app/scenery/imported_vegetation.gd)): the largest crown sway that keeps every vertex inside its collision proxy. The two Quercus, the pine, the Fagus, the ash and the birch have one; the maples, the blended oak and the Quaternius trees stay static. After changing a tree source, placement height or proxy rule, measure the limit again with [`proxy_slack_probe.gd`](../../docs/research/visual-quality-implementation/L15b-R2/fixtures/proxy_slack_probe.gd). [Evidence](../../docs/research/visual-quality-implementation/L15b-R2/README.md).

```sh
"$(app/tests/visual-env.sh)" tools/trees/check_wind.py \
  --app app --godot "$(app/get-godot.sh)" --out /tmp/l15b-wind \
  --baseline-app /path/to/pre-L15b/app
```

`--baseline-app` is optional and adds a byte-exact calm comparison with the app before tree wind. `--smoke` runs one short capture, and `--timeout` limits each Godot process (default 240 s). The check needs `xvfb-run` and `timeout`, and `app/capture.sh` runs it.

Pixels may change only inside the tree mask, with two recorded exceptions per comparison: at most 16 pixels in the two columns at a frame edge that a calm tree already touches, and one pixel within 13 px of a tree edge. [Card wind evidence, estimates and limits](../../docs/research/visual-quality-implementation/L15b/README.md).

## Capture the field or a gallery

`quality_capture.gd` renders production trees from a frozen app and writes PNGs and `report.json` with hashes, counters and renderer identity. Success prints `TREE QUALITY COMPLETE`. It does not simulate flight. Pass absolute script paths:

```powershell
& $GodotWindows --path F:/OpenRC/captures/tree-candidate/app --audio-driver Dummy --script "$PWD/tools/trees/quality_capture.gd" -- --mode=field --views=oak_close,car_park --width=1920 --height=1080 --out=F:/OpenRC/captures/tree-field-new
```

Options are written `--name=value`, with the underscores and hyphens shown:

| Option | Meaning (default) |
| --- | --- |
| `--out` | New or empty directory |
| `--mode` | `field` (default) or `gallery` |
| `--width`, `--height` | 1280 × 720. Use 1920 × 1080 for primary review |
| `--wind` | `on` or `off`. In `field`, unset means the game's default (on); in `gallery`, off |
| `--cell` | Tree batch cell size: `0`, `64`, `128` or `256` m |
| `--tree_shadows=off`, `--engine_shadows=on\|off` | Disable tree casters only, or set the directional light's shadows. Read the actual setting in the report; the raw shadow counter can be zero with shadows on |
| `--time-of-day=HH:MM --date=YYYY-MM-DD` | Static production SDR lighting, without the flowing sky or the moon. Unset keeps the older fixed lighting |
| `--scene_detail`, `--ground_detail` | The game's detail levels |
| `--mesh_lod_threshold` | 0–16 px (1). `0` disables mesh LOD in the probe only |
| `--field=<JSON>` | Another field file |
| `--views=a,b` | Select views (below) |
| `--motion=<route> --frames=N` | Camera track at 24 samples per second, 24–480 frames (192) |
| `--profile=<s> --warmup=<s> --view=<id>` | Time one view instead of saving images (warmup 10) |
| `--wind_mps` | 0–20 m/s for tracks and profiles (5) |
| `--ids`, `--asset_height_m` | Gallery: catalog IDs and tree height, 0.1–50 m (10) |

| Views | IDs |
| --- | --- |
| Default set | `pilot_north`, `car_park`, `postcard_meadow`, `aerial_overview`, `forest_overview`, `oak_close` (always frames `shade-trees:06`) |
| With `--views` | `farm_maples`, `forest_maple`, `front_woods_zoom`, `west_cards_close` |
| Foreground | `grass_pilot`, `grass_low`, `grass_margin`, `grass_reverse`, `grass_overhead`, `grass_transition` |
| Woodland | `woodland-edge-<pocket>-<view>`: pocket `east-north`, `east-south`, `southwest` or `northwest`; view `eye`, `overview`, `close` or `reverse` |

Tracks: `oak-approach`, `card-orbit`, `forest-pan`, `car-park-wind` (still camera, moving trees), `grass-margin-pan` and `woodland-orbit` (select one woodland view first). A mesh approach is not a mesh-to-card transition.

These options replace a source or material in the capture only, and the report records the hashes. The production files are never edited:

| Option | Replaces |
| --- | --- |
| `--near_grass_source`, `--meadow_source` | The grass or meadow builder script. The [foreground guide](../grass/README.md#maintained-foreground-review-l11a-r4) owns this review |
| `--card_shader_source` | The shader of the field tree cards |
| `--woodland_shader_source`, `--woodland_root_lift=0..1` | The woodland card shader or its [root correction](#woodland-grass-root-review-l7-r5) |
| `--woodland_texture_filter=linear` | Woodland mesh textures without mip filtering |
| `--woodland_meshes`, `--woodland_cards`, `--woodland_shrubs` | The [woodland forms](#woodland-mesh-review-l7-r6) |

## Native imported-tree comparisons

**Wind and source fidelity.** Capture the same trees with wind off and on, then check them:

```powershell
& $GodotWindows --path F:/OpenRC/captures/tree-candidate/app --audio-driver Dummy --script "$PWD/tools/trees/quality_capture.gd" -- --mode=gallery --wind=on --ids=common_tree_1,common_tree_2,common_tree_3,common_tree_4,pine_1,pine_2,pine_3 --out=F:/OpenRC/captures/tree-gallery-wind
python tools/trees/check_quality_capture.py --source F:/OpenRC/captures/tree-gallery-static --wind F:/OpenRC/captures/tree-gallery-wind
```

Produce `tree-gallery-static` with the same command and `--wind=off`. The checker requires identical calm pixels, a static wind-off control, movement, reversal, repeatability and the 1,024-second clock wrap. Only the first ID is animated, so repeat with each moving tree first: `landscapelab_quercus`, `landscapelab_pine`, `landscapelab_fagus`, `landscapelab_quercus2`. Exact calm parity needs a real GPU; [llvmpipe differs by tens of pixels](../../docs/research/visual-quality-implementation/L15b-R2/README.md#native-captures-llvmpipe).

**Static cost.** `profile_compare.py` alternates the order of two frozen apps, runs one process at a time, rejects engine errors or changed identities, and reports paired p95 differences:

```powershell
python tools/trees/profile_compare.py --godot C:/Tools/Godot_v4.8-beta2_win64.exe --baseline F:/OpenRC/captures/tree-baseline/app --candidate F:/OpenRC/captures/tree-candidate/app --out F:/OpenRC/captures/tree-paired --pairs 5 --warmup 10 --seconds 60 --view car_park
```

It also takes `--width`, `--height`, `--candidate-wind on|off` (default on) and `--candidate-cell`. The baseline keeps the game's defaults. The memory counters cover CPU memory only, and OS file caches are not reset.

**Backlight.** `backlight_review.gd -- --out=<new absolute folder>` captures 43 images of the production Fagus: a front/side/rear/ambient light sweep, wind repeat and wrap, and opposite views with the material on and off in four lighting states. Run `res://tests/test_imported_tree_backlight.gd` with a real renderer for the exact pixel comparisons; headless it checks only material scope and guards. Neither is a CI gate. [Results and remaining gates](../../docs/research/visual-quality-implementation/L8a-R4/README.md).

**Inventory.** `inspect_scene.gd` prints the close-tree choices, source triangles and collision identity. A changed population or envelope is a different world, so do not present it as an exact replay of the previous one.

**Source models.** `validate_sources.mjs` runs the Khronos validator on the seven Quaternius trees and the Poly Haven pine, or on the glTF paths you give. It writes hashes and warnings, and exits nonzero on missing resources or errors.

```powershell
npm ci --prefix tools/trees --ignore-scripts
node tools/trees/validate_sources.mjs --out F:/OpenRC/tree-source-validation-new.json
```

`source_gallery.gd` inspects the downloaded Poly Haven Pine Sapling Small at its original scale from an isolated project: `--source=<absolute glTF> --out=<new absolute folder> --capture=on --frame_height_m=1.65`. `--capture=off` (the default) reads metadata only and works headless.

### Check an exported pack

Export the frozen project's Windows preset to a PCK. Run `check_imported_pack.gd` from an otherwise empty project root with `--main-pack <absolute PCK> --script <absolute checker> -- <catalog SHA-256> <license SHA-256> --mip-policy=bark`. Run it on the source project with the same hashes and compare the `TREE_TEXTURE_INVENTORY` lines. A PCK with the oak also needs `--oak-base-image-sha256=<OAK_BASE_IMAGE_SHA256 from the source run>`. `--require-mipmaps` replaces `--mip-policy=bark` when every map must have mips. Full platform checks remain in the export workflow.

## Imported bark filtering (L6b-R2)

The two shared Quaternius bark maps use lossless mip chains, and the normal map renormalizes them. The two leaf maps have no mips, because ordinary leaf mips filled the crown gaps at the 0.2 alpha cutoff. 3D auto-compression is off for all four. [Comparisons and exported-payload proof](../../docs/research/visual-quality-implementation/L6b-R2/README.md).

`mip_compare.py --godot <exe> --baseline <frozen-app> --candidate <frozen-app> --mip-scope bark --out <new-folder>` repeats the comparison over eight assets, three distances, two resolutions and eight subpixel phases. The default `--mip-scope all` reproduces the rejected experiment. `--timeout-s` limits each capture (default 900). Keep filtering changes separate from geometry and placement changes.

## Maple alpha-coverage filtering (GDU-11a / L6)

Coverage-preserving mipmaps apply only to `maple_leaves_basecolor.png`, with import threshold 0.5 and material cutoff 0.5. They do not change the Quaternius policy above or LandscapeLab's coarse-mip clamp. [Evidence and limitations](../../docs/research/engine-upgrade/GDU-11/README.md).

Import three frozen apps with identical source and importer defaults: no mipmaps, ordinary mipmaps, and coverage-preserving mipmaps. Capture them one after another, then compare:

```powershell
& $Godot --path $FrozenApp --rendering-driver opengl3 --audio-driver Dummy `
  --script "$PWD/tools/trees/mip_capture.gd" -- --mip-scope=coverage `
  --ids=maple_tree --sizes=1920x1080,2560x1440 --distances=32,64,128,256 --out=$NewCapture
python tools/trees/mip_compare.py --coverage-baseline $BaselineCapture `
  --coverage-ordinary $OrdinaryCapture --coverage-candidate $CandidateCapture --out $NewComparison
```

The comparison requires 1080p images, all eight subpixel phases and identical sources, materials and adapters. Only the three permitted leaf import settings may differ. The metrics describe silhouette sampling, not FPS. Review the motion as well with `quality_capture.gd --mode=field --motion=oak-approach --frames=192 --width=1920 --height=1080 --wind=off --wind_mps=0`.

## Native flight and forest review

**Flight cost.** `flight_quality.py` flies a recorded input tape through the normal flight scene in two frozen apps, in alternating order. Both apps must share simulation and measurement code. On Windows use the direct Godot executable, because the console wrapper can return before the child ends.

```sh
python3 tools/trees/flight_quality.py --baseline <frozen-app> --candidate <frozen-app> --pairs 5 --warmup 10 --sample 60 --out <new-folder>
```

| Option | Meaning (default) |
| --- | --- |
| `--engine` | Native Godot executable |
| `--width`, `--height`, `--fps` | 1280 × 720, capped at 60 |
| `--baseline-env`, `--candidate-env` | Repeatable `NAME=VALUE`. Only `OPENRC_TREE_WIND`, `OPENRC_TREE_CELL_SIZE_M` and `OPENRC_GRASS_QUALITY` are accepted |
| `--timeout` | Seconds per run (600) |
| `--resume` | Continue an interrupted series: repeat the exact command with the same `--out` |
| `--resume-source-receipt` | Receipt made before the run, for an old series without embedded source identities. One made after a source change proves nothing |

Without environment options the comparison is wind **off** in the baseline and **on** in the candidate. For a vegetation change set both sides equal, for example `--baseline-env OPENRC_TREE_WIND=on --candidate-env OPENRC_TREE_WIND=on`. Losing window focus pauses the simulation and invalidates that run. On resume, source, engine, harness and settings must match; complete pairs are kept whatever their timing, and incomplete ones stay in history and are retried. Memory values are Godot estimates.

`flight_process_census.py --out <new JSONL>` records other busy processes beside a series, and stops after `flight_quality.py` ends.

**Other captures**

| Tool | Use |
| --- | --- |
| `temporal_quality.py --app <frozen-app> --out <new-folder>` | Records five flight and control camera routes at 720p and 1080p as fixed 24 fps video, with camera and aircraft poses per frame. `--resolutions` and `--frames` (24–120) shorten it; it needs FFmpeg |
| `readability_compare.py --godot <native-exe> --app <frozen-app> --out <new-folder>` | Contrast of two aircraft at 20, 50 and 100 m against trees and sky, with normal and auto zoom, in four lights. `--lights` and `--resolutions` select cases; `--reduce <capture folder>` recomputes metrics. It reports invisible targets and background mismatches, and excludes the aircraft night kit |
| `world_replay.gd -- --output=<new-absolute-json> --case=trim --warmup-ticks=240 --sample-ticks=2160` | Records a detached session in the complete collision world beside the JSON as `.orfl`. Cases: `trim`, `maneuver`, `runway`, `lake`. Then require a complete exact replay with `app/tools/flight_log_cli.gd` and an unchanged solver identity. Equal states in two worlds apply only to that input tape |
| `palette_probe.gd -- --out=<new-absolute-json>` | Compares the foliage patch color on the GPU with the CPU reference at all field trees. [Fixture and tolerance](../../docs/research/visual-quality-implementation/L6c/tree-completion/palette/README.md) |

For flight throughput without a comparison use `--frametimes`, and for handling use [flight logging](../../docs/FLIGHT-LOGGING.md). [Completion evidence](../../docs/research/visual-quality-implementation/L6c/tree-completion/README.md).

## Tree-card lighting (L8a-R5)

`card_lighting_review.gd --variants=production --out=<new absolute folder>` captures the production cards beside their source meshes: oak, beech and pine under front, side, rear and ambient light at 1920×1080. Wind, shadows and reflections are off. Run it through the checked runner and require `TREE CARD LIGHTING COMPLETE: 24 images`.

`--variants=all --shader-source=<legacy shader>` captures 48 images with mask-only and neutral-leaf diagnostics. It needs a shader with the original `BACKLIGHT = backlight * ALBEDO;` line, exactly once. `--neutral-backlight` (above 0, up to 1; default 0.1) affects only that diagnostic.

`app/tests/test_treeline_backlight.gd` checks bark isolation, single albedo multiplication and the absence of ambient-only backlight. `-- --out=<new absolute JSON>` keeps its metrics. For the field, use `quality_capture.gd` with `front_woods_zoom` and `west_cards_close`. [Evidence](../../docs/research/visual-quality-implementation/L8a-R5/README.md).

## Woodland grass root review (L7-R5)

Capture the woodland views with `--width=1920 --height=1080 --wind=off --scene_detail=high`. `--woodland_root_lift` varies the correction, and `--woodland_shader_source` compares an older shader on the same field. The report includes the effective root strength and color, atlas hashes and plant counts.

Run `res://tests/test_woodland_root_lighting.gd` through the checked runner on native Compatibility and require `woodland root lighting: passed`; `-- --out=<new absolute JSON>` keeps the metrics. `test_woodland_edge_habitat.gd` covers geometry, quality levels and frame selection. [Evidence](../../docs/research/visual-quality-implementation/L7-R5/README.md).

## Woodland mesh review (L7-R6)

Three independent switches restore earlier woodland plants. Each has a capture option and an environment variable:

| Capture option | Environment variable | Default | Alternative |
| --- | --- | --- | --- |
| `--woodland_meshes=on\|off` | `OPENRC_WOODLAND_MESHES` | Mixed meshes and cards | `off`: cards only |
| `--woodland_cards=source\|legacy` | `OPENRC_WOODLAND_CARDS` | Poly Haven fern cards | `legacy`: Quaternius fern cards |
| `--woodland_shrubs=source\|legacy` | `OPENRC_WOODLAND_SHRUBS` | Shrub 03 forms | `legacy`: flowering cards |

For a calm orbit, select one woodland view and add `--motion=woodland-orbit --frames=72 --wind_mps=0`. Use `--wind_mps=0` with `--profile` for calm timings; they do not qualify flight performance. [Sources, geometry cost and remaining gates](../../docs/research/visual-quality-implementation/L7-R6/README.md).

## Woodland fern-card review (L7-R7)

Compare `--woodland_cards=source` and `legacy` with the 1080p woodland views. Geometry counts, frame selection and the two 3D ferns stay the same. The [bake procedure](../landscape/vegetation/README.md#woodland-fern-cards-l7-r7) lives with the vegetation library.

`check_fern_pack.gd` checks that the fern resources survive export:

1. Run it natively on the source app with `-- --out=<new absolute JSON>`.
2. Run it from an empty project directory with the same engine, `--main-pack <absolute PCK> --script <absolute check_fern_pack.gd> -- --require-packed --expect-image-sha256=<image_sha256 from step 1> --out=<new JSON>`.
3. To include the shrubs, add `--require-shrubs` to both runs, and `--expect-shrub-images=<A decoded SHA-256>,<B decoded SHA-256>` to the packed one.

`--require-packed` refuses a run that can still read the original PNG. This is a resource check, not a release check. [Evidence and limits](../../docs/research/visual-quality-implementation/L7-R7/README.md).

## Woodland herb-card review (L7-R8)

Compare `--woodland_shrubs=source` and `legacy`. Four fixed plants use two source forms; two purple cards and the two 3D shrubs stay. Low quality and custom fields skip the manifests, material and textures.

The card shaders share `woodland_card_surface.gdshaderinc`, and only the source-shrub wrapper compiles the shrub samplers. Reports record both shader hashes, the shrub mode, source IDs and both atlas hashes.

Run `test_woodland_shrub_cards.gd` through the checked runner. A native run adds pixel cases, compiled-shader inspection and GPU placement readback to the headless checks. Also run the habitat and root-lighting tests above. [Sources, evidence and limits](../../docs/research/visual-quality-implementation/L7-R8/README.md).

## Decorative woodland margins

`place_woodland_edges.py` generates `app/data/woodland_edges.json`, four small pockets that exist only in the default field.

```sh
python3 tools/trees/place_woodland_edges.py --check   # omit --check to regenerate
python3 tools/trees/test_place_woodland_edges.py
```

[`woodland_edge_habitat.gd`](../../app/scenery/woodland_edge_habitat.gd) draws them. High uses 220 plants (202 cards and 18 downloaded meshes, 2,656 source triangles in 13 batches), Balanced a stable subset, and Low none. The recipe's `source_triangle_budget` of 472 describes the all-card option, which uses five batches. Mesh replacements must fit inside the certified plant envelopes.

The margins do not enter the field data, scenery data or collision world. A field, scenery groups or lake that differ from the bundled ones skip the recipe. The [scenery source allowances](../../docs/research/landscape-upgrade/LU-34/README.md) in `app/tests/scene_source_budget.gd` and the drawn-cost budget per view limit their cost. After changing the bundled sources or exclusions, run the generator, `test_woodland_edge_habitat.gd` and the complete scenery-budget checks.
