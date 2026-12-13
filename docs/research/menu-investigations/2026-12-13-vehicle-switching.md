# Why switching vehicles can still take seconds

UI-05 / UI-39 · 13 December 2026 · [Implementation plan](../../plans/instant-home-vehicle-switching.md)

**Scope.** Source inspection and a deterministic cache replay using source files matching [OpenRC `7ec675737`](https://github.com/bultodepapas/OpenRCsimulator/commit/7ec67573700f201c971f0b2fedb40b09fc5df201). The [engine pin](../../../app/get-godot.sh#L4-L5) is 4.8-beta2. Timings below belong to earlier experiments. This investigation did not run the simulator or measure a new build.

## The pattern a player encounters

The active Home keeps three built models, including the visible one. Each distinct paint consumes another key. A fourth distinct completed selection evicts the oldest. A player stepping forward around the whole roster therefore gets none of the benefit of repeatedly comparing two models.

| Repeating route, starting on A | Switches over two laps | Built-model hits | Misses |
| --- | ---: | ---: | ---: |
| A → B → A | 4 | 3 | 1 |
| A → B → C → A | 6 | 4 | 2 |
| A → B → C → D → A | 8 | 0 | 8 |
| All 15, then wrap | 30 | 0 | 30 |

This models [HomeScene's recency rule](../../../app/ui/home_scene.gd#L223-L251) and [vehicle plus paint key](../../../app/ui/home_scene.gd#L356-L391). One Home, no parked carry-in, one fixed paint per vehicle, no failures, every switch settles. Rapid inputs can coalesce. A model miss can still hit the resource broker, engine or OS cache. **Zero built-model hits does not imply 30 disk reads.** Increasing the limit from three to four would help the four-item loop and still miss every item on the full loop.

### Where time can go

| Stage | Behavior in this revision | Diagnostic that separates causes |
| --- | --- | --- |
| Selection | [Catalog activation and arrows](../../../app/ui/home.gd#L1131-L1161) converge on [AppRoot](../../../app/app_root.gd#L1402-L1439). Home refreshes the selected card and resolves paint. AppRoot requests the model, then saves settings synchronously. Activities remember the previous aircraft separately. | Time from the actual event through the return of the handler. Include [skin inventory](../../../app/aircraft/custom_skin.gd#L141-L154), [archive inspection](../../../app/aircraft/custom_skin.gd#L328-L410) and the [settings transaction](../../../app/app_state/preferences_file.gd#L155-L209). Repeat with zero and many installed skins. |
| Scheduling | [Two frame boundaries](../../../app/ui/home_scene.gd#L460-L486) allow the new card to draw. [Two more](../../../app/ui/home_scene.gd#L562-L613) separate construction, support fitting and final geometry on the normal miss route, even with an immediately satisfied resource hint. | Count actual boundaries and waits separately. Four successive events span three intervals, about 50 ms at 60 Hz from the first event to the fourth, plus input alignment, work and drawing. This is an illustration, not a stopwatch result. |
| Engine load | The [broker](../../../app/ui/home_preview_resources.gd#L48-L140) admits one active path, queues the latest and holds two completed scenes. A superseded active load still drains. [Home flight preparation](../../../app/ui/home_flight_preparation.gd#L70-L103) can pause admissions for `main.tscn`, including procedural and retained-resource callbacks. An already built model bypasses this gate. | Separate paused time, wait behind a different active path, actual load and time to callback. Compare default `scene_trim` with `off` and isolate scene versus trim. The 350 ms threshold is a start condition, never a fixed tax on a click. |
| Worker | [Every staged miss checks `busy()`](../../../app/ui/home_scene.gd#L564-L574) before building. Only fixed-wing aircraft needing a light layout call the later numeric stage. [Cancelling](../../../app/ui/home_preview_geometry.gd#L123-L155) suppresses delivery while work drains. | Hold a night fit, then select an uncached truck. Compare with an otherwise identical idle-worker run. Record the old generation and wait duration. |
| Builder | [AirplaneBuilder](../../../app/render/airplane.gd#L45-L234) performs much more than scene instantiation. On a successful ordinary V2 route, count structural validation at [registry admission](../../../app/aircraft/model_registry.gd#L42-L64), [build_checked and build_scene](../../../app/aircraft/imported_model.gd#L17-L59) and [derived validation](../../../app/aircraft/model_registry.gd#L98-L120). | Count four structural calls separately from dependency hashes, scene instantiation, actual binding checks, aircraft data, customization, material copies and paint. Four calls do not imply four complete file reads. Compare source and exported proof paths. |
| Geometry | [Parking and framing](../../../app/ui/home_presentation.gd#L35-L143) include a hull sort and 90 blade-angle trials on a gearless aircraft. [Shadow collection](../../../app/render/projected_shadow.gd#L72-L79) reads faces and [assembles meshes](../../../app/render/projected_shadow.gd#L295-L373). [Light snapshots](../../../app/ui/home_preview_geometry.gd#L9-L121) read and copy surfaces on main before numeric fitting. | Split snapshot initialization, largest individual surface, upload, fitting and worker queue time. The 3,000 µs budget checks between units of work. The 96 MiB limit counts vertex and index input, excluding expanded triangles and worker scratch. |
| Display | [Showing even a retained root](../../../app/ui/home_scene.gd#L223-L288) rebinds shadows and refreshes lighting. In a live, camera-ready scene, [framing](../../../app/ui/home_scene.gd#L196-L203) updates the world and refreshes lighting again. [Binding](../../../app/render/shadow.gd#L135-L189) removes the former projector and can [create a viewport and materials](../../../app/render/projected_shadow.gd#L455-L519). | Count refresh calls versus actual light fits, binds versus viewport allocations, and draw versus presentation. A second refresh need not be a second fit. Compare active and disabled shadow cues. |

### Two cases that need targeted tests

1. **Same aircraft, two paints.** Hold the broker after requesting a second Corsair livery. Change time of day before releasing it. [`_commit_presentation`](../../../app/ui/home_scene.gd#L710-L731) passes the *requested* paint to synchronous `show_aircraft` when the aircraft ID matches. If that key is absent, `show_aircraft` can call the builder outside the pending path. Count builds, root ownership and final pixels. This is a reachable code path to test, with no measured frequency or demonstrated leak.
2. **Night to day and back.** An uncached night model [waits for a fit](../../../app/ui/home_scene.gd#L593-L613) before the [later layout lookup](../../../app/ui/home_scene.gd#L302-L351). Conversely, a retained daytime root can lack a kit and layout. [World dressing](../../../app/render/world/world.gd#L979-L989) can then reach [synchronous preparation](../../../app/render/world/aircraft_lights.gd#L1156-L1183). Distinguish a retained root from a presentation-ready hit. Prove equivalence across meshes before sharing fits.

## Inventory and reproduction

[VehicleRoster](../../../app/app_state/vehicle_roster.gd#L20-L54) combines 11 [selectable aircraft](../../../app/app_state/aircraft_catalog.gd#L187-L219) with four activities. Three historical Stik configurations stay hidden. Four fixed-wing models are procedural. Five use the V2 GLB builder, while the [Twin Porter](../../../app/aircraft/guaro3d_twin_porter_model.gd#L1-L26) uses a separate V1 imported builder. The helicopter uses [HX-700](../../../app/aircraft/hx700_model.gd#L29-L87). All four activities have [their own imported resource hints](../../../app/ui/home_vehicle_preview.gd#L22-L70). A GLB-only strategy leaves all four procedural airplanes uncovered.

The count is **68 stock vehicle and appearance combinations** before user skins. Count each default once, then add 37 non-blimp paints from [vehicle_paints.json](../../../app/data/vehicle_paints.json), 12 additional [Corsair liveries](../../../app/data/aircraft_models/f4u-corsair-250.json), one additional [MoonRunner livery](../../../app/data/aircraft_model_overlays/moonrunner-x99.json) and three additional [blimp skins](../../../app/vehicles/airship/airship_catalog.gd#L11-L18). The blimp lists `open_horizon` separately but applies paint to the same GLB as `historico`. Scene path alone cannot identify the displayed result.

One concrete example of wasted preparation is [Monster Car 2](../../../app/vehicles/ground/monster_car_2_model.gd#L121-L209). The ordinary builder prepares driving tracks and wheel groups. Home retains the root and discards that control data. The [rig](../../../app/assets/vehicles/monster-car-2/visual_rig.json) declares 209 tracks with 888,276 floats traversed by the [successful validation loop](../../../app/vehicles/ground/monster_car_2_model.gd#L295-L338). Split validation and sampler construction in the trace. Only the latter is an immediate removal candidate.

Run this read-only check with Python 3 from the repository root at the pinned revision. It parses the source layout at this revision and simulates the three-entry policy. It does not exercise the UI, check assets on disk or estimate memory.

```sh
python3 - <<'PY'
from collections import Counter
import json, re
from pathlib import Path

def read(p):
    return Path("app", p).read_text(encoding="utf-8")

def data(p):
    return json.loads(read(p))

blocks = re.findall(r"^\t\{\s*(.*?)^\t\},", read("app_state/aircraft_catalog.gd"), re.M | re.S)
air = [re.findall(r'^\s*(?:id|visual_family)\s*=\s*"([^"]+)"', b, re.M)
       for b in blocks if "player_selectable = false" not in b]
other = re.findall(r'id = "([\w-]+)", family = ', read("app_state/vehicle_roster.gd"))
ids = [i for i, _ in air] + other
assert len(set(ids)) == len(ids) == 15
paints = data("data/vehicle_paints.json")["vehicles"]
routes = Counter()
variants = {}
for vehicle, family in air:
    count = 1 + len(paints.get(family, {}).get("skins", []))
    if family == "hx-700":
        routes["helicopter"] += 1
    else:
        overlay = family in ("stik-electric-6s", "moonrunner-x99")
        folder = "aircraft_model_overlays" if overlay else "aircraft_models"
        m = data(f"data/{folder}/{family}.json")
        routes[m["asset"]["kind"], m["version"]] += 1
        count += max(0, len(m.get("liveries", [])) - 1)
    variants[vehicle] = count
for vehicle in other:
    variants[vehicle] = 1 + len(paints.get(vehicle, {}).get("skins", []))
line = re.search(r"const SKIN_IDS := (\[.*?\])", read("vehicles/airship/airship_catalog.gd"))
variants["rc-blimp-5m"] = len(json.loads(line[1]))
print(routes, len(other), sum(variants.values()))
tracks = data("assets/vehicles/monster-car-2/visual_rig.json")["tracks"]
print(len(tracks), sum(v["float_count"] for v in tracks.values()))

limit = int(re.search(r"PREVIEW_MODEL_LIMIT := (\d+)", read("ui/home_scene.gd"))[1])
for size in (2, 3, 4, len(ids)):
    recent, hits = [ids[0]], 0
    for item in (ids[1:size] + [ids[0]]) * 2:
        if item in recent:
            hits += 1
            recent.remove(item)
        recent = (recent + [item])[-limit:]
    print(size, hits, 2 * size - hits)
PY
```

## Evidence carried forward

| Experiment | What it establishes | Limit |
| --- | --- | --- |
| [UI-05-R2](UI-05-R2/README.md) | Warm selector through post-draw was about 12–13 ms for three repeatedly visited models. | Small retained set. No full-roster result. |
| [UI-05-R3](UI-05-R3/README.md) | First-visit median feedback / requested draw was 8.67 / 427.51 ms for Extra and 6.44 / 1,604.27 ms for the jet. The jet's worst frame gap was 1,173.92 ms. | Five fresh processes per arm, Windows RTX 3090, Compatibility, 720p, Godot 4.7.2. A separate diagnostic measured 716.22 ms loading and 0.55 ms instantiating the jet. Do not add it to the medians. |
| [M1 return to Home](../god-test/2026-11-28-m1-native-tour.md#transition-stalls-attribution-and-the-first-repair) | Reusing the parked Corsair cut the return aircraft step from 581–635 ms to 9.2 ms in three cycles. | Reuse of the same selection on return. First Home still took 937 ms for this step. |
| [12 December integration](2026-12-12-menu-performance/README.md) | Reformatting fell from 1,350 rows to zero across 45 headless selections. A retained-image trial reported Corsair ready while still showing the Stik. | Row counts cannot establish player latency. The failed image test requires pixel verification. |
| [Early scene warmup](../visual-quality-implementation/VQ-01c/loading/scene-warmup-2026-10-21/README.md) | Two old trials delayed Home by about 26% and produced exit warnings. | That particular pre-Home flight-scene trial failed. Measure any other speculation independently. |

The [November selector study](https://github.com/bultodepapas/OpenRCsimulator/blob/add7ddaeaa47c333ca15fa79d5edb25bbb8778e1/docs/research/menu-investigations/vehicle-selection-2026-11-17/deep-code-analysis.md) supplied test ideas. Its three full row passes and duplicate HX-700 stock paint pass are obsolete here. [Home](../../../app/ui/home.gd#L1200-L1224) updates pressed rows, [statistics](../../../app/ui/home.gd#L1822-L1854) use summaries, the [default-paint shortcut](../../../app/render/airplane.gd#L352-L360) exists and HX-700 applies its chosen stock finish once. The [December menu work](../../plans/menu-performance.md) and [launch contract](../../plans/home-to-flight-loading.md) remain the owners of idle rendering and transition behavior. The open question is which measured interval now dominates each switch.
