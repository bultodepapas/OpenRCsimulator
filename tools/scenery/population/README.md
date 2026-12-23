# Population authoring

Originally adopted in **LU-21** on Godot 4.7.2 Compatibility. This is the historical intake engine, not the current project pin. Runtime assets are in `app/assets/scenery/population/`; exact sources/licenses and manifests are in `assets/scenery/population/`. No authoring add-on is loaded by the app.

## Cars

Use **Blender 5.2.2 LTS**, build `d13f752e3b9c`:

```text
blender --background --factory-startup --python tools/scenery/population/preprocess_cars.py -- --source-dir assets/scenery/population/source/cars --output-dir /your/temporary/output --lod close
python tools/scenery/population/package_population.py /your/temporary/output/innerscene-sedan-selective.glb /your/staged/assets/sedan.glb
```

Repeat packaging for hatch and crossover. The conversion checks source/license hashes, exact geometry counts and protected glass before export. The portable close conversion was rerun and matched all three frozen output hashes. Far variants are research outputs only; the shipped close meshes use Godot's generated LODs. Keep `meshes/generate_lods=true`, `meshes/create_shadow_meshes=false` and `animation/import=false`.

## People

Use Blender **5.2.2**, **MPFB 2.0.18**, and the exact CC0 system archive pinned in `HUMAN_SOURCES.json`. Install it into an isolated MPFB data directory. Start Blender with a separate user configuration for asset authoring; do not reuse interactive preferences. The generator redirects MPFB's data preference for the process and does not save Blender preferences.

Eight club members cover 12 poses ([SC-HUM-14](../../../docs/research/scenery-implementation/SC-HUM-14/README.md)). Each is defined by a file in [outfits/](outfits/): MPFB macros, skin and clothes, plus how to dye, drape or trim them and which cap, field hat or sunglasses to model. `Population.OUTFITS` lists who appears in which pose and zone, and every listed person must ship.

```sh
tools/scenery/population/rebuild_people.sh [outfit:pose ...]     # all 12 without arguments
python3 tools/scenery/population/install_people.py .tools/sc-hum-authoring/baked
"$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --import
"$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/tools/scenery/population/low_people.gd" -- "$PWD/.tools/sc-hum-authoring/baked"
python3 tools/scenery/population/install_people.py --refresh-manifest
python3 tools/scenery/population/test_outfits.py
```

| Stage | Does |
| --- | --- |
| `generate_people.py` | Poses and dresses the person at full detail. Poses are `standing`, `seated`, `working` and `pilot`; pilots hold the owner's transmitter with fitted fingers. |
| `pose_people.py` | Used by the generator: stance, arms, hands and the transmitter grip, solved without Blender's IK. |
| `finish_people.py` | Simulates cloth over the complete body, fits untucked hems over the trousers, removes covered skin, lays the neck strap and models headgear and sunglasses around the actual skull. |
| `bake_people.py` | Removes faces nobody can see, bakes colour, shade and normals to one atlas per person, and writes the tiers. |
| `install_people.py` | Packages the meshes, writes texture import settings, removes what `population.gd` no longer names and refreshes the manifests. A partial set is fine. |
| `low_people.gd` | Writes the vertex-coloured Low people into `club_pit_crew.res`. |

The outfit file also sets the pose ([SC-HUM-15](../../../docs/research/scenery-implementation/SC-HUM-15/README.md)). Pilots use `stance` (weight leg, foot placement, hip drop, spine, head) and `hold` (where the transmitter hangs from the shoulders, and its tilt). Everyone else uses `posture`, with an optional `stance` or `seat` and one arm entry per side: `hang`, `hip`, `behind`, `thigh` or `work`. `drape` sets how a garment is pinned and how many triangles it keeps after the simulation. A pose without an entry keeps its CC0 source pose.

Install a new transmitter delivery by rebuilding the three `:pilot` people. Its grip points are `HAND` in `pose_people.py`, measured from the middle of the two sticks. To tune a pose, add `--save-posed <file.blend>` to the generator and open the file through the [Blender MCP](../../blender/README.md). Results repeat closely, but not byte for byte, between machines because the bake uses the GPU when there is one. An `.mhclo` without a `material` line exports untextured. Read each new asset's licence header as well as its catalog entry.

Limits enforced by the tests: 8,000 triangles per person, 11,000 for a Medium pilot and 31,000 for a High pilot, and every person inside its prefab's collision envelope with at most 8 % shrink. `--refresh-manifest` refreshes only existing people hashes; it refuses missing or unexpected files and preserves other entries.

`merge_people_atlas.py` built the earlier shared atlas and is kept to reproduce the SC-HUM-02 and SC-HUM-07 records.

Without `--outfit` the generator reproduces the LU-21 person exactly; with `--outfit`, people keep MPFB's metric height instead of LU-21's 1.75 m normalization. An explicit `--pose-file` overrides the outfit's pose: review its license and record it in the source manifest before distributing its output. On 2026-10-24 the default recipe regenerated the LU-21 poses on Linux within float noise of the frozen meshes; only the primitive-built pilot transmitter, since replaced by the owner's model, changed vertex order between runs ([SC-HUM-00](../../../docs/research/scenery-implementation/SC-HUM-00/README.md), which also gives the Linux setup). Prefer the `files.makehumancommunity.org` mirror; `files2` was about 50× slower.

The packager preserves exact PNG/JPEG bytes and writes shared `textures/<sha256>` files plus a `.source.json` record. It accepts the selected one-buffer Blender glTF/GLB exports, not arbitrary glTF extensions, remote images or data URIs. Preserve those output records in the source manifest; ship only referenced textures and import settings. Check a fresh Godot import, native 5/15/40 m views, fitted bounds, source licensing and scene budgets before replacing a frozen asset.

## Validation

```text
godot --headless --path app --script res://tests/test_landscape_population_assets.gd
godot --path app --script res://tests/test_landscape_population_assets.gd
godot --path app --script res://tests/capture_population_assets.gd -- --out=/your/capture/folder
godot --headless --path app --script res://tests/test_field_people_gaze.gd
godot --headless --path app --script $PWD/tools/scenery/population/camera_census.gd -- --out=/your/census.json
```

`camera_census.gd` drives the production camera rig along a reference sortie and reports, per view and person, the share of the flight each person is in frame and their head size in 1080p pixels (geometry only, no occlusion; [SC-HUM-00](../../../docs/research/scenery-implementation/SC-HUM-00/README.md#camera-census-2026-10-24)).

`test_field_people_gaze.gd` checks the head weight derived from each regenerated pose ([SC-HUM-03](../../../docs/research/scenery-implementation/SC-HUM-03/README.md)). A new person must keep the eyes in shading class 3, or the head rig falls back to an estimate.

The native test is required for real MultiMesh readback; the headless dummy renderer skips that subset explicitly. Captures check 5/15/40/120 m LOD and all three poses' motion/pause/reset/clock wrap. PNG-per-frame runs are visual evidence, not frame-time benchmarks. See [LU-21](../../../docs/research/landscape-upgrade/LU-21/README.md) for actual measurements and limits.
