# Near-instant vehicle switching on Home

**Goal.** From the Flight arrows, Vehicles list, Variants panel or Change skin gallery, draw the correct 3D vehicle in its selected paint within **100 ms at p95**, including first visits. Revisits aim for the next frame. The field stays visible and controls stay usable throughout.

**Status (UI-05 / UI-39).** Revisits to retained models are fast: second laps drew in 15–42 ms on the [RTX 3090](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md) and 21 ms median on the [RTX 3060 Ti](../research/menu-investigations/2026-12-20-home-uranio/README.md#repeat-visits). First visits to unpredicted vehicles still take from about 0.2 s to several seconds, so the goal is open. The remaining cost is scene loading with texture conversion, one synchronous build and first-use pipelines. Apple M1, integrated GPUs, night and exported players need current measurements.

[UI](../TRACKS.md) owns selection. AS and vehicle owners own accepted assets, VQ and FW-RGB own display equivalence, NK owns native integration and DT owns exports.

## What counts as instant

Proposed acceptance at 60 Hz or faster. Measure each class separately on each target: a fast Stik repeat cannot offset a slow first jet or truck. At lower frame caps report latency and frames, and keep the player's cap.

| From the input event to… | Proposed p95 | Failure condition |
| --- | ---: | --- |
| Correct row, card and action feedback | ≤33 ms | Any feedback over 100 ms, lost focus or rejected input shown as accepted |
| Correct final 3D draw from a fully prepared vehicle or paint | ≤50 ms | Any over 100 ms, unnecessary reconstruction or stale paint |
| Correct final 3D draw on a first stock vehicle or paint visit, eviction or unpredicted jump | ≤100 ms per class | Any over 250 ms or a hidden quality reduction |
| Last request in a burst to its correct final 3D draw | ≤100 ms | An obsolete completion replaces a newer one, even for one frame |

Also target 16.7 ms cadence, p95 frame gap ≤33.4 ms and no switch-attributable gap over 50 ms on a stable 60 Hz baseline. Report paint-card feedback, first try-on and repeat try-on separately from vehicle changes, and separate an alternate GLB from a repaint of shared geometry and a user-installed archive. For cold stock draws, 250 ms p95 is an interim milestone. Do not advertise instant switching for a route that misses its target.

The finish line is the first frame with the requested **vehicle, paint, pose, camera, enabled shadow and lighting** at the device's normal Home quality. A label, thumbnail, cached screenshot, coarse proxy, hidden node or `ready` callback does not count. While loading, keep the last valid model with a clear pending indication. On failure show a separate, retryable error. The displayed model never decides which vehicle launches.

## Current behavior

| Stage | What the code does | Owner |
| --- | --- | --- |
| Request | Identical pending requests join. Each new choice gets a new generation, and stale results are dropped. A retained model shows at once. | [HomeScene](../../app/ui/home_scene.gd) |
| Repaint | A stock finish on the displayed model swaps materials and keeps its pose, camera, shadow and lights. Night-lit models and alternate GLBs rebuild. | [HomeScene](../../app/ui/home_scene.gd), [vehicle paint](../../app/render/vehicle_paint.gd) |
| Load | One threaded scene load at a time, one queued demand and two retained scenes. Rapid misses delay the build, not the I/O, by up to 140 ms. | [Resource broker](../../app/ui/home_preview_resources.gd) |
| Optional inputs | Predicted scenes and paint maps under item and byte limits. Foreground requests can adopt a matching load. | [Dependency set](../../app/ui/home_preview_dependencies.gd) |
| Build | One synchronous main-thread call, then pose, geometry and an optional night light fit on one worker. A new build waits for that worker even when it needs no fit. | [HomeScene](../../app/ui/home_scene.gd), [geometry](../../app/ui/home_preview_geometry.gd) |
| Parked geometry | [Cooked catalog](../../tools/home_preview/README.md) for a matching device, else the [profile cache](../../app/ui/home_preview_geometry_cache.gd), else live. Static interior shadow casters can use imported buffers. | [Descriptor](../../app/ui/home_preview_descriptor.gd) |
| Retention | 3, 8 or up to 20 models by device tier, back to 3 under memory pressure. Several can stay through a flight. | [Capacity](../../app/ui/home_preview_capacity.gd) |
| Prediction | On by default in rendered runs. Two near targets after a dwell, then the rest of the roster and stock paints while Home stays idle. Works behind the menus listed in `_home_stream_visible`. The Variants panel offers only its focused shape. | [Stream](../../app/ui/home_preview_stream.gd), [AppRoot](../../app/app_root.gd) |
| Paint guess | `HomePaints.peek_stock` predicts a stock paint without choosing one, advancing the real random state or writing history. An uncertain inventory restricts guesses to common inputs. | [HomePaints](../../app/app_state/home_paints.gd) |
| Flight preparation | Speculative flight loading yields while the Vehicles page, gallery or Variants panel is open. | [Home flight preparation](../../app/ui/home_flight_preparation.gd) |

The committed cooked catalog was made for an Apple M1 on 13 December. Its derivation inputs have changed since, so checkouts ignore it and exports skip it until it is cooked and qualified again on the M1. Everything else uses the live route and the profile cache.

| Launch switch | Effect |
| --- | --- |
| `OPENRC_HOME_PREVIEW_STREAM=off` | No prediction |
| `OPENRC_HOME_PREVIEW_MODELS=<n>` | Fixed model limit |
| `OPENRC_HOME_GEOMETRY_CACHE=off` | No profile geometry cache |
| `OPENRC_HOME_LIVE_GEOMETRY=1` | Ignore cooked geometry |
| `OPENRC_HOME_MERGED_SHADOW=1` | Full shadow collection |
| `OPENRC_PRESENTATION_MEMO=off` | Repeat the input checks on every build |

## Open work

Order by measured cost and stop on a route once it passes. Land one reversible change at a time with an off switch. Section numbers are kept because the dated studies cite them.

### 0. Measure

The [switch probe](../../research/performance/README.md#home-vehicle-and-paint-switching) and [case generator](../../research/performance/home_switch.py) drive the real arrows, rows, gallery and shape cards in a private profile. They cover settled, 50 ms and 100 ms schedules. The [offline controls](../research/menu-investigations/2026-12-13-vehicle-switch-studies.md#offline-control) predict cache hits for each suite. Still missing:

- Frame identity. The probe ends at an engine draw with the matching root. It does not prove which frame reached the display. Keep unmatched presentation samples as unverified, and keep readback out of timed runs.
- Surface readback cost and bytes in `Snapshot.advance`, separate for the first access and a repeat.
- Queue delay, threaded completion, GPU upload and first-pipeline time as separate spans.
- Presses around the 350 ms flight-preparation boundary (0, 300, 350, 750 ms and 5 s) with each prefetch mode, and a comparison of 350 and 750 ms resume delays after browsing.

### 1. Waits and ownership

- Let an unrelated vehicle or daylight request proceed while an obsolete night fit drains, but only when memory headroom is known. A second fit still waits for the single worker.
- Measure `_refresh_selection`, `_update_texts`, paint history and the full preferences save per press. Collapse duplicates only where focus, launch eligibility, localized text and save recovery stay identical.
- Test a held request across Natural Random rerolls, Back from the briefing, Home Quit and window close. The debug bridge quit bypasses the product Quit route.

Contract: cancelled loads are still drained and collected once. Invalidate callbacks before replacing an intent, recheck the generation after every wait, and never wait synchronously on a live worker while browsing.

### 2. Reuse and memory

- Measure peak memory, external GPU contention, pressure recovery and flight frame gaps before extending the device tiers. Godot's counters exclude other applications.
- Estimate snapshot memory before `surface_get_arrays`; the current limit counts bytes after retrieval.
- Extend shared night layouts only with proof of equal mesh identity, eligible surfaces, transforms, prop pose and landing anchors.
- Try rebinding the shadow projector on retained hits instead of recreating it. Check first enable, Off → Vertical → Sun and eviction.

### 3. Prepared stock visuals

**3.1.** The cook stores pose, bounds, shadow carriers and light layouts. A complete script-free parked scene does not exist. Prototype one only where construction still dominates: the Ugly Stik, Extra 300S and P-51 generate meshes on selection. Generate from the accepted builder and approved fields, never by packing a live root. Fall back to the live builder once per request.

**3.4.** A prepared record needs an exact identity (vehicle, paint, builder, schema, engine and dependency digests), finite and bounded data, and a digest per payload. Never accept a path from a descriptor. Verify in three processes: cook, restart with two instances of which one is repainted, then the exported player without source assets. Compare vertices, winding, caster membership, contact and pixels against a live build.

**3.5.** [Monster Car 2](../../app/vehicles/ground/monster_car_2_model.gd) still compiles its driving samplers for Home, which discards them. Split a parked build after the shared validation. Keep `build` for Drive, the same error precedence, and equal wheel centers and body pose.

**Textures.** Embedded Basis textures are converted at every load. The [native-block export trial](../../tools/home_preview/README.md#pilot-embedded-native-texture-blocks) is opt-in and needs qualification per device. Sharing Corsair textures and geometry between liveries is study item C2.

### 4. Native work

No native preview kernel exists. Consider one only when a trace shows a repeated numeric cost on the critical path, such as the truck finite scan, hull search, caster assembly or light fit.

**4.1.** Use one bulk job over owned arrays, a render-only interface outside the simulation ABI, checked ranges, cancellation between batches and the GDScript route as fallback. Count marshaling, queue, adoption and upload together. Require identical results and identical rejection of truncated, overflowing and non-finite input. A faster math loop does not shorten a resource wait.

### 5. Prediction

Compare prediction off, resources only and built models on the same forward, reverse and random traces. Report useful hits, wrong guesses, blocked time, idle CPU/GPU time and memory. Reduce prediction where it slows a random jump, first Home, immediate Fly or frame gaps.

### 6. Qualification

1. Start at 1920×1080 on the RTX 3090, then Linux discrete and integrated GPUs, an M1 8 GB at its Retina target and Intel Mac where supported. Cover Forward+, Mobile/Metal and Compatibility, Club and Green, day and night, real audio and reduced motion. Record engine, package, renderer, driver, output and internal pixels, cap and cache state.
2. Screen with at least five alternating fresh-process pairs, five warm repetitions and 20 transitions. For release collect at least 100 completed switches per reported p95 class and device. Timeouts, wrong frames and lost inputs are failures.
3. Keep a change that beats paired variation by at least 5% on the affected workload or removes a reproducible hitch, under the [menu performance rule](menu-performance.md#phase-5--qualification-and-rollback).
4. Protect the [Home and Fly targets](home-to-flight-loading.md#acceptance-and-stop-conditions), first controlled seconds, cancellation, return, audio and cleanup. Check memory, nodes and jobs over 20 laps and the long soak. Moving a stall into flight or startup does not count as a fix.

Focused tests: [requests](../../app/tests/test_ui_preview_requests.gd), [broker](../../app/tests/test_ui_preview_resources.gd), [stream](../../app/tests/test_home_preview_stream.gd), [cache](../../app/tests/test_ui_home_preview_cache.gd), [lifetime](../../app/tests/test_home_preview_lifetime.gd), [geometry](../../app/tests/test_home_preview_geometry.gd), [roster](../../app/tests/test_home_vehicle_roster.gd), [repaint](../../app/tests/test_home_parked_paint.gd), [gallery](../../app/tests/test_livery_picker.gd), [favorites](../../app/tests/test_home_skin_favorites.gd) and [shape variants](../../app/tests/test_ui_explore_model.gd). Headless passes cover state and ownership only.

## 7. Desktop follow-up steps

Implemented from the [RTX 3090 study](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md#optimization-plan), with its [S1–S4 and S9](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md#first-implemented-steps) and [S5–S8](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md#steps-s5-to-s8) comparisons.

| Step | Outcome | Limits still open |
| --- | --- | --- |
| UI-39-S1 | [Input memo](../../app/render/presentation_input_memo.gd): unchanged model, livery, customization and aircraft inputs are checked once per process | |
| UI-39-S2 | [Device capacity](../../app/ui/home_preview_capacity.gd) for retained models | Pressure and smaller GPUs unmeasured. The two-scene bound stays (study C3) |
| UI-39-S3 | [Measured build costs](../../app/ui/home_preview_build_costs.gd) per appearance drive startup staging | |
| UI-39-S4 | Predicted models built while Home is idle | After 250 ms, try one prediction per poll with a measured cost of at most 8 ms. Unknown and slower models still get resource prefetch. Night skips aircraft without a prepared light layout. A non-blocking build is study B6 |
| UI-39-S5 | Recent models kept through a flight, released under pressure | |
| UI-39-S6 | [Profile geometry cache](../../app/ui/home_preview_geometry_cache.gd), plain values with a digest per record | A package needs a cook stamp or a clean build commit. No exported build was measured |
| UI-39-S7 | A miss with loaded inputs resumes right after its feedback draw | |
| UI-39-S8 | Predicted models join the tree hidden, so their pipelines compile before selection | Unpredicted first visits still compile on selection. Warming all stock paints per driver was not built |
| UI-39-S9 | The helicopter session script loads in the background | |

Model manifests and customization companions pin some builder and presentation sources by hash. Before editing one, search `app/data/` for its path: a change means regenerating those records. The cooked catalog also depends on the files listed in [`source_digest.gd`](../../app/addons/home_preview_export/source_digest.gd).

## 8. Shape variants and desktop latency

A shape variant is an independent aircraft with its own model, paint and launch data. The family base only supplies roster position, row highlight and arrow order. [Catalog](../../app/app_state/aircraft_catalog.gd) · [Picker](../../app/ui/variant_picker.gd)

| Step | Status | Next |
| --- | --- | --- |
| UI-39-S10 · Selection feedback | Implemented. The panel reports loading and failure, and pressing the failed card retries. [Test](../../app/tests/test_ui_explore_model.gd) | |
| UI-39-S11 · Repeatable route | Implemented: `--suite variants` and `--switch-close-variants` | Repeat with immediate close and rapid input. Report bursts ending on a hit and on a miss separately |
| UI-39-S12 · Repeat misses | Implemented: extra visited models on medium-tier discrete GPUs with at least 8 GiB, from free memory. `OPENRC_HOME_PREVIEW_MODELS=8` restores the old limit | Peaks, contention, pressure recovery and flight frame gaps |
| UI-39-S13 · Loading versus first draw | Partly implemented: focused-shape scene prediction, selected engine loaded during field construction, shared shadow collector for [first Home](../research/menu-investigations/2026-12-20-home-uranio/README.md#first-home) | Separate queue, load, upload and pipeline time. Compare a hidden material warm-up for Silver Ace and the jet's paints under the same driver cache |
| UI-39-S14 · Input stalls | Open. The burst delay is a fixed 140 ms | Compare a deadline based on remaining frame time and arrival intervals. Reject slower single inputs or worse gaps |
| UI-39-S15 · Native work | Open | Split the Ugly Stik and P-51 builds into validation, mesh creation, assembly and upload, then apply section 4 to the largest numeric part |

## Evidence

- Source audit and 56 investigations: [cause analysis](../research/menu-investigations/2026-12-13-vehicle-switching.md) · [studies](../research/menu-investigations/2026-12-13-vehicle-switch-studies.md)
- Apple M1: [scheduling](../research/menu-investigations/2026-12-13-home-switch-m1/README.md) · [prediction](../research/menu-investigations/2026-12-13-home-stream-m1/README.md) · [idle](../research/menu-investigations/2026-12-13-home-idle-m1/README.md) · [behind menus](../research/menu-investigations/2026-12-13-home-wide-m1/README.md) · [parked models and textures](../research/menu-investigations/2026-12-13-home-parked-m1/README.md) · [shared shadow geometry](../research/menu-investigations/2026-12-13-home-flow-m1/README.md)
- Desktop: [RTX 3090](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md) · [RTX 3060 Ti](../research/menu-investigations/2026-12-20-home-uranio/README.md)
- [Earlier UI-VS catalog and skin study](https://github.com/bultodepapas/OpenRCsimulator/blob/add7ddaeaa47c333ca15fa79d5edb25bbb8778e1/docs/plans/vehicle-selection-performance.md)
- Godot: [background loading](https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html) · [thread safety](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html) · [pipeline compilation](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html)
