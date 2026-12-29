# Scenery tools

Offline tools of the scenery track ([SCENERY-PLAN](../../docs/SCENERY-PLAN.md)). Layout and legacy JSON generators check committed output bytes with `--check`. The parked-aircraft checker validates resource contents, source identities, textures and ground contact. Placements use integer hashes rather than runtime RNG.

| Tool | What it does | Command |
| --- | --- | --- |
| `place.py` | Lays out the default field's scenery and writes `app/data/scenery/default.json` (`openrc-scenery v1`). Stdlib Python, integer hashes. It rebuilds the L6b treeline's tree heights and skyline so that landmarks go where the pilot can see them (`--report` prints the visibility table) | `python3 tools/scenery/place.py [--check] [--report]` |
| [race_venue/](race_venue/README.md) | DR-42 drone race ground: props in Blender, painted ground, light pools and course map from the course data. | Follow the linked commands. |
| `property/place.py` | SC-26 [club property](../../docs/plans/club-property/README.md): boundary hedges and fences, gates, lane, near fields, trees, and what the club mows. Run after `place.py` and the countryside bake. Checks its clearances; `--plan` draws a map. | `python3 tools/scenery/property/place.py [--write] [--plan FILE]` |
| `property/bake_foliage.py` | SC-26 leaf sprays, hedge face and hedge tops from LandscapeLab photographs, and drawn meadow grass. | See the header of the script. |
| `bake_club_margins.py` | LU-28 ornamental field hedges and understory. Run after the countryside bake. | `python3 tools/scenery/bake_club_margins.py [--check]` |
| `bake_countryside.py` | LU-28 crop parcels, roads and yards; static spatial batches follow the existing visual horizon. Run after `place.py`. Layout is estimated and supplies no physical terrain or tire friction. | `python3 tools/scenery/bake_countryside.py [--check]` |
| `balloon/bake.py` | Bakes both Club balloon models and their six cloth skins. Checks geometry budgets and the detailed envelope dimensions. | `python3 tools/scenery/balloon/bake.py [--check]` |
| `bake_models.gd` | Converts the third-party CC0 models (Quaternius cars, cow, sheep) into `openrc-scenery-model v1` JSON in `app/data/scenery/models/`. Checks each download's SHA-256, poses skinned meshes at their rest, puts the front to −Z, scales to the catalog size, reduces with meshoptimizer, and marks the car paint | `godot --headless --path app --script $PWD/tools/scenery/bake_models.gd -- --src=<downloads> [--check]` |
| [parked/](parked/README.md) | Bake the stock Club exteriors with the offline C++ reducer and package separate Lightweight, Standard and Detailed meshes. | Follow the linked cook recipe. |
| `bake_pit_equipment.py` | Bake the helicopter bench, service wing, folded chair and both loaded trolleys, including local contact boxes. | [Pinned gltfpack and byte check](parked/README.md) |
| `bake_parked_aircraft.gd` | Legacy Club fleet and source meshes: snapshots five current aircraft and the Stik maintenance configuration, preserves authored materials and generates static mesh LODs plus matching collision metadata. Re-run after a source model changes; `--aircraft=<catalog-id>` limits the run to one airplane. Existing collision boxes are kept because replays read them; `--refit-contacts` measures them again. Requires a real renderer to retain texture image data. | `godot --rendering-driver opengl3 --path app --script $PWD/tools/scenery/bake_parked_aircraft.gd [-- --check]` |
| `bake_farm_tractor.gd` | SC-13-R1: verifies the retained CC0 source hash, fits the existing tractor envelope, simplifies physical parts independently, then merges identical materials and saves a self-contained mesh with 1K mipmapped S3TC textures and LODs. Requires a real renderer; `--check` compares source/recipe and saved mesh/material/texture/LOD contents. | `godot --rendering-driver opengl3 --path app --script $PWD/tools/scenery/bake_farm_tractor.gd [-- --check]` |
| `bake_fleet.gd` | Legacy vertex-colour snapshots retained for model-format checks; the Club field uses the material-preserving resources above. | `godot --headless --path app --script $PWD/tools/scenery/bake_fleet.gd` |
| `scenario.sh` + `scenario_report.py` | The runway scenario (`app/scenery/runway_scenario.gd`, pilot in `takeoff_pilot.gd`): airplane at the threshold, scripted takeoff, five cameras × 12 instants, manifest, sync checks, comparison with the previous run (heatmaps, verdict), filmstrips, `report.html`, history timeline. Also run by `app/capture.sh` | `tools/scenery/scenario.sh [root] [-- --aircraft=<id> --scenery=off]` |
| `capture.sh` | Renders every view of `app/scenery/postcards.gd` with scenery off and twice on, then `check_views.py` checks per-view budgets (pilot views: ≤ +40 draws, ≤ +150 k primitives; 0 shadow-pass draws) and byte repeats | `tools/scenery/capture.sh [out-dir]` (needs `xvfb-run`) |
| `check_birds.py` + `capture_birds.gd` | SC-BIRD: renders the bird layer at 1920×1080 with a long lens aimed at the position `bird_tracks.gd` predicts for one bird per flock, with and without birds, twice and in two processes; checks the bird is drawn within 10 px of the prediction at a plausible size and that the images repeat byte for byte ([evidence](../../docs/research/scenery-implementation/SC-BIRD-01-05/README.md)) | `"$(app/tests/visual-env.sh)" tools/scenery/check_birds.py --app app --godot "$(app/get-godot.sh)" --out tmp/<new>` (about 3 min) |
| `bench_birds.gd` | SC-BIRD efficiency bench: the bird layer alone, K copies, mean frame time with and without; `--shader=<file>` and `--deindex` measure an older variant in the same process ([evidence](../../docs/research/scenery-implementation/SC-BIRD-08/README.md#efficiency-round)). llvmpipe compares versions only | `xvfb-run -a -s '-screen 0 1920x1080x24' "$(app/get-godot.sh)" --path app --rendering-driver opengl3 --resolution 1920x1080 --script $PWD/tools/scenery/bench_birds.gd -- --copies=20` |
| `budget.sh` + `attribute_views.gd` + `attribution_report.py` | [LU-34](../../docs/research/landscape-upgrade/LU-34/README.md) world-only postcard attribution and historical 1280×720 scene budget, with subsystem, shadow-caster, full-detail mesh and renderer texture-memory checks. See the measurement identity and compatibility note below. Source-triangle allowances live in `app/tests/scene_source_budget.gd`. | `tools/scenery/budget.sh [out-dir] [--report-only]` (about 40 min on llvmpipe; the historical gate currently refuses before rendering) |
| `landscape_metrics.py` | The landscape-improvement metrics on two capture folders (before, after): grass hue/saturation, far-band spread, pilot box, top-down repetition (three off-runway views), crown seam, front-lit vs backlit crowns ([evidence](../../docs/research/landscape-improvement-2026-10-07/implementation/README.md)) | `.tools/visual-venv/bin/python tools/scenery/landscape_metrics.py <before> <after>` |

**Downloads for `bake_models.gd`.** They are listed with their URLs in [assets/scenery/PROVENANCE.json](../../assets/scenery/PROVENANCE.json), and their SHA-256 values are in `app/scenery/models.gd`. They are never committed: only the baked derivatives are.

**LU-34 identity and report compatibility.** The existing numerical allowances describe the 20 fixed
world-only postcard views at 1280×720, High Scene detail, the listed world and viewport settings,
and Godot 4.7.2 official (`ed1daf0bf`) Compatibility. A matching workload pass is not a complete-flight,
1080p, frame-time or hardware qualification. The repository currently pins 4.8 beta 2, so `budget.sh`
refuses that engine before rendering. A new engine or renderer needs an independently measured
baseline and validated correction before changing the identity or allowances; no adapter name is a
universal acceptance gate. `--report-only` collects the attribution without applying the historical
limits, including for other Scene detail presets; the correction's validity on the new engine is still
unverified. Such a report is evidence for investigation, not a budget pass.

The v2 attribution still records the original engine counters and per-node instanced-LOD samples.
The JSON summary's `primitives` and class/group primitive maxima use the per-instance **estimate**
observed on 4.7.2 Compatibility. The sun-shadow delta is only a raw counter difference: its
`counter_primitives_max` is also available under the old `primitives_max` alias, marked
`primitives_kind: raw_engine_counter`; `corrected_primitives_max` is null. A shadow-only correction
was not measured. Old v1/v2 attributions remain readable, but missing engine hash, scope or settings
cannot satisfy the current budget identity. Missing repeat, geometry or memory evidence and partial
view sets also cannot qualify. The reducer retains field/scenery hashes and renderer identity when present.

**The rest of the scenery is procedural:** buildings, people, trees, hedges, flowers and landmarks are built in `app/scenery/prefabs.gd` and `ground_features.gd`.

**Default:** scenery is on in normal Home and flight launches (SC-02a, owner's request, 2026-10-11). `app/run-landscape.sh` also forces it on if the environment disables it. Opt out with `OPENRC_SCENERY=off` (Home and flight) or `-- --scenery=off` on the direct route. CLI takes precedence over the environment. Evidence: [SC-02a](../../docs/research/scenery-implementation/SC-02a/README.md).

**Options:**
- `--scenery_theme=temperate|summer|autumn`
- `--scenery_quality=low|balanced|high`
- `--scenery_audio=off`
- `--scenery_birds=off` (birds are on by default since UI-06d)

Each option has an `OPENRC_SCENERY_*` environment-variable twin.

LU-28 checks: `python3 tools/scenery/test_countryside.py` verifies tree clearance,
road/driveway connections, farm gates, winding and protected flight-area geometry.
`res://tests/test_countryside.gd` checks the shared field integration and lighting,
validated bake-to-shader style settings, optional gravel loading and mipmaps.
Native views in `capture_landscape_upgrade.gd` include `plain_overview`,
`plain_east`, `plain_farm`, `plain_farm_gate`, `plain_village`, `plain_highway`
and `plain_crop`. [Captures, research and measured cost](../../docs/research/landscape-upgrade/LU-28/README.md).

LU-28-R1 adds `plain_wheat`, `plain_field_entry` and `plain_farm_junction` views.
The offline tests also check both row orientations across cell boundaries,
headland endpoints, buffered field-entry clearance and actual rut-to-road
triangle intersections. Rebuild through `bake_countryside.py`; its `surface_style`
owns headland and harvested-strip dimensions used by the material. Field UV2.y
stores the parent row length. Road and yard UV2.y remains the full corridor width.
The v2 bake also stores the cross-row extent in whole metres in the last vertex
slot. The loader packs it into the colour alpha byte so all four margins stay
continuous across cell boundaries.

The [margin bake](bake_club_margins.py) uses those parcels, the installed Club
tree positions, buffered routes and scenery clearances. Each record contains
north, east, diameter and height in metres, then seed and tint bytes. The plants
use the [existing tree atlas](../../app/assets/landscape/trees/LICENSE.txt).
They add no physical obstacles. Run the countryside tests after regenerating
both files and check the [Ultra views](../../docs/plans/grass-quality.md#ground-detail).

SC-09-R1 parked placements use the existing `fleet` group with optional unit-tagged
`scale` (`1`, 0.25–1.5) and `elevation` (`m`, 0–1.5), plus `configuration`
(`assembled`, or `service` for the Ugly Stik). Heights are receiver tops above field
datum: grass 0, shelter slab 0.10, worktable 0.90, foam supports 1.12 m.
The same normalized placements drive the visible mesh and float64 collision inventory.
The legacy `collides: false` field keeps rendering nodes passive; it does not disable
the simulator contacts built separately by `collision_world.gd`.
Each generated mesh is static, shared between copies, and has no aircraft controller.
The legacy fleet groups copies by aircraft, configuration and shelter in eight MultiMesh batches.
Both fleets use the full factory Mustang with its opaque fittings grouped into one surface.
The offline baker still reads the original separate materials.
Below the `high` tier (Scene detail Medium/Low), `app/scenery/parked_aircraft.gd` merges the Stik's
O.S. 61 engine materials into one vertex-coloured surface at runtime. Budgets: 200 material submissions
at `high`, 180 below ([SC-09-R2](../../docs/research/scenery-implementation/SC-09-R1/README.md#revision-sc-09-r2-parked-engine-detail-follows-scene-detail)).
Embedded textures use S3TC for the existing desktop export targets, with shared identical
image payloads and unchanged texture dimensions. Re-run the native resource checker after baking.
Grass and slab contact shadows follow sun updates; bench shadows are clipped to the worktop.
The generated JSON under `app/assets/scenery/aircraft/` must remain in all export filters.
Capture views `hangar_west`, `hangar_east`, `hangar_micro`, `hangar_bench` and
`hangar_service`, `hangar_ready` and `hangar_east_bench` are available through
`app/scenery/capture_views.gd`.

**Compare the Club woods.** Run [capture_views.gd](../../app/scenery/capture_views.gd) with the [checked runner](../../docs/tools/shared.md#one-godot-script) and a renderer at 1920×1080. Fix `OPENRC_CLUB_PITS_SEED=VQ-RTL` and use a separate output directory per run. The script arguments below follow Godot's `--` separator.

```text
--rc_track=off --ground_detail=full --views=runway_verge,grove_approach --out=<baseline>
--rc_track=off --ground_detail=full --views=runway_verge,grove_approach --grove_study --out=<near>
--rc_track=off --ground_detail=ultra --views=runway_verge,grove_approach --grove_study --out=<ultra>
```

Set `OPENRC_CLUB_UNDERSTORY=1` **only for the second run**. It selects the [near woodland trial](../../docs/plans/tree-forest-quality.md#outstanding-decisions-and-acceptance) when building Club with countryside and Full trees. Use `grove_edge` for a high view across the outermost near shrubs. These are fixed scenery cameras without a player aircraft.

`--grove_study` requires projected shade and a planted canopy. The normal PNG includes every contribution. Compare it with `_floor` to isolate directional shade. Compare `_floor` with `_unshaded` to see ground tint, litter and root darkening. Compare `_unshaded` with `_bare` to see the low plants. All four keep the trees. The tool restores the material settings and plant visibility before moving the camera. Check `club_margin_plants`, `grove_map_pixels` (when allocated) and `grove_study` in `views.json`. Draw counts describe the normal frame.

SC-13-R1 upgrades only the canonical default field's nearest tractor. An explicit
scenery file or altered field/layout keeps its procedural representation. The
existing ornament filter runs first: Low removes this placement without loading
its mesh or textures; Medium and above retain it in the default layout. The mesh
has no controller, engine shadows or distance cutoff. Its original collision
proxy and damage ID remain authoritative. Compare with `--farm_tractor=off`
or `OPENRC_FARM_TRACTOR=off`.

The retained [source package](../../assets/scenery/farm_tractor/PROVENANCE.json)
and generated runtime `tractor.json` own source and recipe identity.
Run `res://tests/test_farm_tractor.gd` through the
[checked runner](../godot/README.md): full integration normally runs headless;
`--low-only` checks lazy loading in a fresh process and `--asset-only` checks an
isolated runtime package. Native renderer runs also work. The capture harness
`res://tests/capture_landscape_upgrade.gd` supplies `tractor_pilot`,
`tractor_zoom`, `tractor_close`, `tractor_rear` and `tractor_aerial`; select
`--width=1920 --height=1080` and the actual `--scene_detail` preset.
[Dated verification and limits](../../docs/research/scenery-implementation/SC-13-R1/README.md).
