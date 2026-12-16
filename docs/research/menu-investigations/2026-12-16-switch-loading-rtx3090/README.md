# Aircraft switch loading on a high-end desktop: measurements, review and optimization plan

2026-12-16 · UI-05 / UI-39 · [Owning plan and acceptance targets](../../../plans/instant-home-vehicle-switching.md) · [Earlier M1 studies](../2026-12-13-home-flow-m1/README.md) · [Switch probe](../../../../research/performance/README.md#home-vehicle-and-paint-switching)

## Summary

The first measurements off Apple hardware show the same picture as the M1, with more headroom wasted. On a Ryzen 9 5900X with an RTX 3090 (Forward+, 1920×1080 window, 60 FPS cap):

| What the player does | Input to correct 3D draw |
| --- | ---: |
| Returns to one of the 3 retained models | **18–28 ms** (7 samples) |
| Arrow to any other vehicle, all files already in memory (3 s pause between presses) | median **266 ms**, p95 727 ms |
| Arrow every 400 ms through the roster, second lap | median 319 ms, p95 2.3 s |
| Jumps in the Vehicles list (23 misses) | median 468 ms, p95 2.7 s, worst 3.1 s |
| Any of the 12 alternate Corsair liveries | 2.2–3.2 s each |
| First time a model or paint is ever drawn on this machine | adds one frozen frame of 0.9–2.4 s |

Two arrow laps through the 15 vehicles produced **0 model-cache hits out of 30**. The 100 ms first-visit target and the 50 ms prepared target in the owning plan are met only by the three retained models.

The time goes to four places, in this order of importance:

1. **Nothing is kept.** Home keeps 3 built models and 2 scenes whatever the machine. This host has 64 GB of RAM and 24 GB of video memory. Keeping all 15 default vehicles alive costs about 0.9 GB of video memory and 0.45 GB of RAM, and then a whole arrow lap takes 0.37 s instead of 4–9 s. Keeping all 68 stock appearances costs about 3.4 GB of video memory and 1.0 GB of RAM.
2. **Prediction stops one stage short.** The idle stream loads files. It never builds a model after startup, and startup staging is disabled outside the M1 because its cost table is keyed to the cook device. A fully predicted switch still spends 100–800 ms building on the main thread.
3. **Each build repeats work that cannot change during a session.** Instantiating a loaded scene takes 0.1–1.6 ms. The build around it takes 57–590 ms: SHA-256 of the model's dependency closure on every call (3–160 ms), procedural airframe generation (160–590 ms per build) and mesh readback for the parked shadow (30–290 ms).
4. **Scene loads are slow and serialized.** Embedded Basis Universal textures are transcoded at load: 1.3–1.6 s for the Corsair, 2.0–2.3 s for Monster Car 2. One scene loads at a time and a load cannot be cancelled.

The [optimization plan](#optimization-plan) orders the work by measured gain per effort. The [first implemented steps](#first-implemented-steps) and [steps S5 to S8](#steps-s5-to-s8) were measured on the same host the same day. Steps A1–A3 and B1–B2 need no asset or engine change and should bring every revisit and every predicted neighbour to the retained-model class on desktop hardware.

## Measurement boundary

- **Host.** DEVIL: Windows, AMD Ryzen 9 5900X (24 threads), 64 GB RAM, NVIDIA RTX 3090 (driver 32.0.16.2140), NVMe storage. The desktop was 3840×2160 at 30 Hz. The window was 1920×1080.
- **Build.** Source `002a6d8eb` in a disposable clone, official Godot 4.8-beta2 (`cafc17a19`) editor binary, Dummy audio. No native kernel was installed in the clone, so speculative flight preparation used the GDScript reference backend.
- **Renderer.** Forward+ selected through `override.cfg`, which activates the High profile. One run used the project default, Compatibility (the Standard profile).
- **Probe.** The existing [Home switch probe](../../../../research/performance/home_switch_probe.gd) through real Flight arrows, Vehicles rows and gallery cards, with staged Home, `scene_trim` and its 350 ms delay. The timer runs from GUI dispatch to the first engine draw with the matching root, paint, camera and shadow owner. It excludes physical input and scanout.
- **Pacing.** The probe disabled VSync and capped the engine at 60 FPS, because the desktop refreshed at 30 Hz. A retained hit therefore takes one to two 16.7 ms frames. The player default is VSync on; see the per-asset note on loader pacing.
- **Admission.** Each run was one exclusive rendered `checked` job on the host's test queue, in a fresh process with a fresh private profile. [Reproduce](#reproduce) describes the adapter.
- **Cache state.** Every process started with an empty Godot user directory, so Godot's own shader cache was cold except in the runs marked *seeded*. The NVIDIA driver cache and the OS file cache persisted between runs. The first Forward+ run is therefore the only "never drawn on this machine" sample for default paints, and the first stock tour is the only one for alternate paints.
- **Samples.** One process per schedule. These are screening numbers for attribution. They are not release percentiles. [Runs](runs.csv) · [All 300+ timed inputs with stage intervals](samples.csv) · [Per-asset costs](assets.csv) · The raw JSON reports named in `runs.csv` are retained locally under `tmp/home-switch-rtx3090-20261216/out/`.

## Results

### Where a switch spends its time

Sums over one 15-step arrow lap, Forward+, milliseconds. "Resource" is the wait for the threaded scene and paint maps. "Build" is the synchronous model builder. "Geometry" is the parked pose, bounds and shadow collection. "First draw" is the interval between the commit and the matching draw.

| Run | Lap | Frame waits | Resource | Build | Geometry | First draw | Lap total |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| First ever (cold driver cache), 400 ms dwell | 1 | 322 | 16,669 | 3,521 | 1,571 | 7,088 | 30.5 s |
| Same process | 2 | 214 | 4,117 | 2,274 | 1,193 | 142 | 8.1 s |
| Lookahead off, 400 ms dwell | 1 | 254 | 6,558 | 2,786 | 1,511 | 153 | 12.1 s |
| Lookahead off | 2 | 192 | 4,775 | 2,152 | 1,211 | 133 | 8.6 s |
| 3 s dwell (idle stream finished) | 1 | 257 | 122 | 3,199 | 1,580 | 167 | 6.2 s |
| 3 s dwell | 2 | 190 | 333 | 2,195 | 1,291 | 139 | 4.3 s |
| Lookahead on, 400 ms dwell, all models kept, seeded shader cache | 1 | 267 | 4,963 | 2,614 | 1,208 | 120 | 10.1 s |
| Same process, all 15 retained | 2 | – | 0 | 0 | 0 | – | **0.37 s** |

Reading the table:

- With a 3 s pause the stream removes the resource wait completely, and the lap still costs 4.3–6.2 s. **Build plus geometry is 3.4–4.8 s per lap, about 230–320 ms per vehicle**, all on the main thread. That is the floor of the current design for any model that is not one of the three retained ones.
- A second visit is a full rebuild. Lap 2 saves only what the resource and driver caches hold.
- The frame waits are small in total, but they are 12–26 ms per switch before any work starts, plus one frame after the build and sometimes one after the pose. A miss cannot finish in fewer than four frames.
- At a 400 ms cadence the stream removes about a quarter of the resource wait (5.0 s against 6.6 s per lap, in two different arms). Loads that take longer than the dwell still arrive late: the Corsair, the jet and Monster Car 2 waited 0.6–2.8 s with lookahead on.

### Per-asset cost

Isolated calls in one process, Forward+, nothing else loading. Load is a threaded `PackedScene` request polled each frame. Reload repeats it after every reference was released, with and without loader sub-threads. Build is `HomeScene._build_model` with the scene already in memory; the first call can include one-time script and resource loads.

| Vehicle | Source GLB (MB) | Load (ms) | Reload, sub-threads / plain (ms) | Instantiate (ms) | Build ×3 (ms) | Manifest check per call (ms) | Vertices | Textures (count / megapixels) |
| --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | --- |
| Ugly Stik 60 | procedural | – | – | – | 1305 · 589 · 585 | 42 | 262,357 | 25 / 24.5 |
| Electric Stik | procedural | – | – | – | 410 · 325 · 320 | 42 | 75,663 | 4 / 6.6 |
| Extra 300S | procedural | – | – | – | 312 · 166 · 159 | 3 | 87,945 | 0 |
| Extra 300 EP | 47.9 | 782 | 768 / 760 | 1.6 | 213 · 247 · 191 | **159** | 750,047 | 20 / 46.0 |
| Twin Porter | 8.9 | 160 | cached | 0.3 | 67 · 57 · 71 | 30 | 135,788 | 3 / 0.8 |
| P-51D | procedural | – | – | – | 494 · 414 · 370 | 4 | 153,819 | 0 |
| F4U Corsair | 20.0 | **1,568** | 1,301 / 1,274 | 0.4 | 210 · 141 · 185 | 87 | 267,368 | 28 / **113.5** |
| Vantage Jet | 9.9 | 611 | 505 / 527 | 0.4 | 157 · 104 · 83 | 56 | 112,046 | 20 / 51.4 |
| Turbo Lumber | 1.3 | 211 | 263 / 264 | 0.3 | 947 · 184 · 186 | 13 | 69,091 | 4 / 4.2 |
| MoonRunner X99 | 11.9 | 382 | 252 / 266 | 0.1 | 130 · 117 · 118 | 46 | 32,559 | 5 / 21.0 |
| X-Cell 60 | 3.1 | 266 | 263 / 251 | 0.2 | 50 · 27 · 24 | – | 71,729 | 13 / 11.7 |
| FPV5 X1 | 2.0 | 252 | 264 / 250 | 0.2 | 3 · 5 · 4 | – | 69,706 | 0 |
| RC blimp | 7.7 | 265 | 251 / 265 | 0.3 | 3 · 3 · 3 | – | 197,157 | 4 / 4.5 |
| Bisonte MT8 | 1.9 | 250 | 263 / 251 | 0.4 | 13 · 11 · 10 | – | 63,847 | 2 / 1.3 |
| Monster Car 2 | 15.2 | **2,340** | 2,025 / 2,071 | 1.6 | 122 · 128 · 124 | – | 415,788 | 10 / 55.8 |

- **Instantiation is free.** The largest scene instantiates in 1.6 ms. Everything else in "build" is validation, generation or binding.
- **The manifest check is re-run on every build.** [`ModelRegistry.describe`](../../../../app/aircraft/model_registry.gd#L15) reads and hashes the model's whole dependency closure each time [`AirplaneBuilder.build`](../../../../app/render/airplane.gd#L80) runs. For the Extra 300 EP that is 159 ms of a 191–247 ms build. The cost follows the size of the source GLB (48 MB there), which the runtime never loads: it loads the imported scene. Three consecutive calls cost the same, so nothing is memoized.
- **Procedural airframes are regenerated on every visit.** The Ugly Stik costs 585 ms, the P-51 370–490 ms, the Electric Stik 320 ms.
- **Loader sub-threads change nothing** (1,301 against 1,274 ms on 24 hardware threads). The embedded images of one scene are converted one after another.
- **Small scenes share a floor of about 250 ms** whatever their size. That run kept the project's VSync on a 30 Hz desktop. With VSync off and no frame cap the same scenes loaded in 20–110 ms (FPV5 252 → 20 ms, MT8 250 → 30 ms, Turbo Lumber 264 → 31 ms, blimp 265 → 100 ms), while the large scenes did not improve. A threaded load therefore needs several main-loop turns to finish, and VSync pacing stretches each one. The switch runs used VSync off at a 60 FPS cap and saw 14–82 ms for these scenes.

### What a paint change costs

One tour of all 68 stock appearances (67 inputs, 200 ms dwell, Forward+).

| Class | N | Median (ms) | p95 (ms) | Sum (s) |
| --- | ---: | ---: | ---: | ---: |
| Vehicle rows | 14 | 501 | 3,117 | 13.4 |
| Paint on the displayed model (material swap) | 22 | 737 | 2,045 | 16.7 |
| – of which without a first-use stall | 10 | 30 | – | – |
| Paint that rebuilds the model | 31 | 1,781 | 3,100 | 53.0 |
| – of which the 12 alternate Corsair liveries | 12 | 2,388 | 3,151 | 30.6 |
| All | 67 | 1,213 | 3,028 | 83.1 |

- The in-place material swap works: **23–100 ms, median 30 ms**, when its pipelines exist. Eleven of the 22 swaps instead froze one frame for 1.0–2.3 s, as did 13 rebuilt paints. Those frames coincide with 2–64 new surface and specialization pipelines and never with draw-time pipelines. Two later tours in fresh processes drew the same paints with no frozen first draw (tour totals 55.3 s and 43.2 s), so the cost belongs to the first use of a material permutation on this machine and driver.
- Each Corsair livery is a separate 20–28 MB GLB that becomes 28 textures (113 megapixels) at runtime. Trying a livery loads a whole scene (1.9–2.8 s) and rebuilds the model (210–260 ms). Nothing is shared with the livery on screen.
- The 43.2 s tour started with Godot's shader cache copied from an earlier run. Material swaps then took a median 60 ms (worst 327 ms) and first Home 5.7 s. The Corsair liveries still took 1.6–2.6 s each: their cost is the scene load, not shaders.

### What keeping everything costs

`PREVIEW_MODEL_LIMIT` raised to 96 in the disposable clone, same probe. Memory values are Godot's static and video counters sampled at each matching draw.

| Retained | Roots | Static memory (MiB) | Video memory (MiB) |
| --- | ---: | ---: | ---: |
| First model only | 1 | 419–426 | 1,365–1,519 |
| All 15 default vehicles | 15 | 861 | 2,388 |
| All 68 stock appearances | 46 | 1,380 | 4,729 |

The 12 alternate Corsair liveries account for about 2.2 GB of the video memory, roughly 180 MiB each. With the 15 default models retained, every step of the second arrow lap was a hit at 15–42 ms (median 23 ms).

### Standard profile (Compatibility)

One arrow schedule on the project default renderer, fresh profile: first Home draw 43.4 s, first lap 25.1 s with 16.8 s in first draws (0.7–4.5 s frozen frames on 10 of 15 vehicles), second lap 5.9 s with a 229 ms median. OpenGL compiles programs on first draw, so the first-use stall is larger than on Forward+. The build and geometry costs match Forward+. This run did not separate the driver cache from Godot's cache.

### Other observations

- **Helicopter selection stalls the card.** Feedback for the X-Cell took 390–831 ms in every run, against a 19–27 ms median for other vehicles. The handler blocks before the first feedback draw.
- **First Home draw** took 19.8 s on the first Forward+ run and 6.6–6.9 s afterwards, with a cold Godot shader cache each time. With Godot's shader cache seeded from an earlier run it took 5.7 s (two runs).
- **Startup staging did nothing.** `ready_models` was 0 in every run. See finding 2.
- **Building the Bisonte MT8 logs an engine error.** Each build reports `Parameter "material" is null` from `material_get_instance_shader_parameters`, on Forward+ and headless. The model still draws. The checked runner counts it as a failure.

## How the current system works

| Layer | Owner | Bound | Notes |
| --- | --- | --- | --- |
| Built models (root + geometry) | [`HomeScene`](../../../../app/ui/home_scene.gd#L51) | 3, least recently shown evicted | One more parked across Home → flight → Home |
| Loaded scenes | [resource broker](../../../../app/ui/home_preview_resources.gd#L14) | 2 | One threaded load at a time, one queued demand, no cancellation |
| Optional inputs (scenes, paint maps) | [dependency set](../../../../app/ui/home_preview_dependencies.gd#L8) | 96 items; 192 MiB near, up to 4 GiB idle by RAM and GPU estimate | Files only, never built models |
| Prediction | [stream](../../../../app/ui/home_preview_stream.gd#L5) | 120 ms dwell → 2 near targets; 400 ms idle → one target per 40 ms | Roster order in the last direction, then stock paints |
| Startup | [`_finish_startup_preview`](../../../../app/app_root.gd#L812) | 2.5 s under the cover | Builds 2 neighbours only when a cooked cost exists for this device |
| Parked geometry descriptors | [descriptor](../../../../app/ui/home_preview_descriptor.gd#L31) | 8 MiB compact catalog | Valid for one OS, renderer, driver and adapter name |

A miss runs: frame wait → threaded scene and paint maps → frame wait → synchronous build → frame wait → pose → shadow and bounds collection → optional night fit on a worker → commit → first draw.

**What already works and should stay.** One owner and one generation per selection, so a stale completion never shows. The previous model stays visible while the next one prepares. Card feedback is immediate (19–27 ms median). Bursts supersede intermediate builds. In-place material swaps avoid a rebuild for 22 appearances. Speculative flight preparation yields to browsing.

## Findings

1. **The retained set ignores the machine.** Three models and two scenes are the right bound for an 8 GB M1 and the wrong one for most desktops. The roster has 15 vehicles, so arrow navigation never returns within three steps and every press is a miss. The offline replay in the plan already predicted zero hits; the measurement confirms it.
2. **Prepared data is device-specific, so other devices get none.** [`platform_key`](../../../../app/ui/home_preview_descriptor.gd#L31) includes the renderer, driver and video adapter name. The checked-in catalog was cooked on the M1. On this host every appearance took the live route, the startup cost table was empty and no neighbour was built under the cover. Parked bounds, poses and caster triangles are properties of the mesh content, not of the adapter.
3. **The idle stream prepares files, not models.** With every file in memory a switch still costs a median 266 ms and up to 793 ms. The stream's `ready` list is consumed only at startup.
4. **Immutable inputs are re-verified on every build.** `res://` content cannot change while the process runs, yet each build re-reads and re-hashes the dependency closure, re-reads and re-validates the aircraft data ([`AircraftData.load_file`](../../../../app/physics/aircraft_data.gd#L62)) and re-resolves the customization bindings. Packaged builds hash proof files through the same path.
5. **Procedural models are generated at selection time.** Four of the first six vehicles in roster order are procedural, including the default Ugly Stik (585 ms per visit).
6. **Mesh readback sits on the switch path.** The parked shadow and bounds read vertex data back through `get_faces` for the meshes that define the frame: 30–290 ms per build, 1.2–1.6 s per lap.
7. **Textures are converted at every load.** 29 imported GLBs embed Basis Universal images (`gltf/embedded_image_handling=2`), which are converted to the GPU format at load. The M1 study logged 28 conversions and 1.7 s for the default Corsair. This host has no per-texture log; its load times track texture area for the Corsair, the jet and the Extra 300 EP (11–17 ms per megapixel), and Monster Car 2 is slower than its textures explain (441 meshes).
8. **Liveries duplicate everything.** The 13 Corsair GLBs have the same 266,598 vertices; positions, normals, indices and UVs exist in only two variants across the 13 files. They embed 85 source images of which 46 are distinct (41 of 82 MB). Each try-on still pays a full load and rebuild, and each retained livery costs about 180 MiB of video memory.
9. **One loader lane, no cancellation.** A wrong or early prediction occupies the lane until it drains. In the gallery the Corsair liveries waited 1.9–2.0 s for a scene that loads in 1.3–1.6 s alone, and Monster Car 2 waited 2.8 s with lookahead against 2.2 s without; single samples, consistent with a speculative load ahead of the demand. Monster Car 2 was reloaded for 2.0–2.2 s on its second visit in three runs because the two-scene bound had evicted it.
10. **First use of a pipeline freezes a frame.** 0.9–2.4 s per new material permutation on Forward+, 0.7–4.5 s on Compatibility, once per machine and driver. Nothing warms them before the model becomes visible.
11. **The miss path is frame-quantized.** Three to five sequential frame waits put a 50–80 ms floor at 60 Hz under a miss even when every stage is cheap. The 100 ms target leaves little room for them.
12. **The evidence was single-platform.** All earlier numbers came from one M1 with warm caches. The probe could not run on the enrolled Windows host without the adapter written for this study, and it inherits the desktop's 30 Hz VSync unless told otherwise.

## Optimization plan

Labels are local to this report. The owning plan assigns step IDs on adoption; its section numbers are given where a step already exists there. Expected results are estimates from the tables above and need the proof named in each row.

### A. Keep and pre-build models (policy only)

| Step | Change | Expected | Proof |
| --- | --- | --- | --- |
| A1 | Replace the fixed 3-model and 2-scene bounds with a byte budget per memory tier (see [tiers](#memory-tiers)). Charge each model its measured static and video delta at build. Evict least recently shown by bytes. Never evict the visible model. | Every revisit moves from a 225–320 ms median to the 18–28 ms class on desktop tiers. | Two arrow laps: lap 2 all hits. Peak memory inside the tier budget. M1 keeps today's behaviour. |
| A2 | Let the stream finish the job: after files are ready, build a detached model for the next target in the last direction, then the one after, then continue through the roster while Home is idle. Admit one build at a time, only after 400 ms without input, cheapest first, and never while a foreground request is pending. | A predicted neighbour becomes a retained hit. After a few idle seconds the whole default roster is. | Arrow lap at 400 ms dwell: hits rise from 0. Input during a speculative build: feedback delay bounded by B-series build times. No regression in immediate Fly. |
| A3 | Measure build cost on the device instead of reading it from the cook. Record milliseconds and byte deltas per appearance in a small user cache keyed by build identity, and use them for startup staging and A2 admission. | Startup staging works on every platform. On this host two neighbours fit in well under the existing 2.5 s cover budget. | `ready_models` = 2 at first Home on Windows, Linux and macOS. First Home not slower beyond paired variation. |
| A4 | Order idle work by likelihood: last direction, focused row or card, favourites, last flown, most flown (the statistics service already has it), then roster order. Persist the last three shown and stage those at startup instead of fixed neighbours when they differ. | More first inputs of a session are hits. | Hit rate on recorded real navigation, before and after. |
| A5 | Keep the retained set across Home → flight → Home when the tier budget allows, instead of one parked model. Release on memory pressure and for ray-traced flight. | Returning Home restores instant browsing. | Home → Fly → Home → arrow: hit. Flight memory and frame time unchanged within noise. |

### B. Make a build cheap

| Step | Change | Expected | Proof |
| --- | --- | --- | --- |
| B1 | Memoize `ModelRegistry.describe` and the livery check per family and livery for the process. In packaged builds, verify once per build identity and keep a receipt, or move the proof to export time. Keep full verification for mutable content (custom skins, imports, Workshop). | Removes 3–159 ms per build; 70% of the Extra 300 EP build, half of the Corsair's. | Call counter: one hash pass per family per process. Tampered-file fixtures still fail on first use. |
| B2 | Cache parsed aircraft data, customization bindings and lighting-skin projections per vehicle. | Tens of milliseconds per build; measure after B1. | Identical model metadata against a fresh build. |
| B3 | Stop regenerating procedural airframes. First keep the generated `ArrayMesh` and material resources per process and attach them to new nodes. Then bake them at export (plan 3.1). | Ugly Stik 585 → under 50 ms on a revisit; P-51 and both Stiks similar. | Vertex and index digests equal to a fresh generation. Flight still builds its own validated model. |
| B4 | Make parked geometry content-keyed. Remove adapter, driver and renderer from the descriptor identity for pose, bounds and caster data; keep them only for anything renderer-dependent. Where no cooked record exists, compute once and store it in a user cache keyed by mesh content and derivation code. | Geometry stage 30–290 ms → a lookup on every platform. | The existing 391-check parked mask comparison on Windows Forward+ and Compatibility. Zero `get_faces` calls on a hit. |
| B5 | Collapse frame waits when the remaining work is under the frame budget: keep the feedback draw first, then run pose, geometry lookup and commit in one frame. | 30–50 ms off every miss at 60 Hz. | Stage trace: a prepared miss completes in two frames. |
| B6 | Trial the builder on a worker thread. Godot allows building a detached node tree off the main thread. Build the candidate there and attach it on main (attach and instantiate are under 2 ms). Start with imported GLB families. | Speculative builds stop blocking input; a real miss no longer freezes Home. | Thread-sanitized soak of 20 laps; identical roots; fallback to main on any refusal. |

Target after A and B: a miss with warm files under 50 ms, and no miss at all for revisits and predicted neighbours.

### C. Make loads fast and shareable

| Step | Change | Expected | Proof |
| --- | --- | --- | --- |
| C1 | Stop transcoding at load. Options, in order of effort: (a) cache the converted scene in the user directory on first load, content-addressed (the M1 pilot measured 858 → 308 ms); (b) ship target-native blocks for the heaviest scenes (the existing native-texture export experiment); (c) import the heavy GLBs with external VRAM-compressed textures. | Corsair 1.3–1.6 s → about 0.3–0.5 s; Monster Car 2 2.0–2.3 s → under 0.5 s. | Per-asset bench before and after; image parity; package size; cold start. |
| C2 | Share textures and geometry between liveries. One Corsair airframe scene plus a small per-livery set of maps, applied as an in-place swap. Deduplicate identical maps by content hash at export. | Livery try-on 2.2–3.2 s → the material-swap class (tens of ms warm, one map load cold). About 2 GB less video memory with all liveries retained. | Pixel comparison of all 13 liveries against today's scenes. |
| C3 | Two lanes. Demand always has a free lane; speculation uses the other and is never queued ahead of demand. Raise the scene bound with A1 so a visited scene is not reloaded. | Demand wait equals the asset's own load time. Monster Car 2's second visit stops reloading. | Held-load fixture; arrow lap resource waits equal the isolated bench. |
| C4 | Convert embedded images in parallel inside one scene load (engine or native helper), after C1 if still needed. | Up to core-count speed-up on first-ever loads. | Bench with 28 textures. |
| C5 | Keep the loader moving while a foreground request is pending. Measure VSync on at 60 and 144 Hz first. If the floor scales with the refresh interval, service the load from more main-loop turns during a pending request, and never apply a Home idle frame cap while loads or builds are pending. | Small and medium scenes 250 ms → 20–110 ms at 30 Hz. The 60 Hz gain is unmeasured. | Per-asset bench with VSync on and off at 30, 60, 144 Hz and uncapped. |

### D. Hide first-use stalls

| Step | Change | Expected | Proof |
| --- | --- | --- | --- |
| D1 | Draw every newly built candidate once before it becomes visible: in a small offscreen viewport with the Home environment, or behind the previous model. Commit after that draw. | The 0.9–2.4 s freeze moves off the visible switch. The previous model and the UI stay live if the compile is asynchronous; measure whether it is. | Frame-gap trace on a cold driver cache: no gap over 50 ms at commit. |
| D2 | Warm the stock set once per build and driver: under the first-run loading cover for the default paints, then in idle for alternate paints (with A2). Keep a receipt keyed by build, driver and adapter. | First-ever visits behave like later ones. | Cold-cache run (cleared driver and Godot caches): no first-draw stall after warm-up. |
| D3 | Reduce material permutations across paints. Elan 35 created 64 pipelines, most swaps 2–10. | Shorter warm-up, fewer stalls. | Pipeline counters per appearance. |

### E. Prediction and perceived speed

| Step | Change |
| --- | --- |
| E1 | Start work on press, not release, and on controller stick deflection before auto-repeat fires. |
| E2 | In the gallery, build the focused card's paint after the dwell and keep the previous two try-ons retained, so comparing paints is a hit. |
| E3 | Cover the residual with motion: a 100–150 ms cross-fade or slide between models, skipped under reduced motion. It hides preparations up to its own length and never delays card feedback. A prepared switch still completes inside it. |
| E4 | Fix the helicopter card stall (390–831 ms before feedback). |
| E5 | Show load progress on the card only after 150 ms, so fast switches never flash an indicator. |

### F. Native work (after A–C, where a cost remains)

| Step | Candidate |
| --- | --- |
| F1 | Bulk SHA-256 and proof checks in the native extension with a hardware-accelerated implementation, if B1 leaves first-use verification on a visible path. |
| F2 | Procedural airframe mesh generation in C++ if baking (B3) is not adopted for editable models. |
| F3 | Parallel texture conversion (C4) and caster-stream assembly (B4 fallback) as single bulk jobs, as sketched in plan 4.1. |

### G. Measurement

| Step | Change |
| --- | --- |
| G1 | Add a queue adapter for the switch probe (`res://tools/…`) so it runs on enrolled hosts with a private profile, a fixed frame cap and an explicit renderer. This study used a disposable wrapper. |
| G2 | Add cold and warm cache arms: cleared driver and Godot shader caches, and a seeded second-session profile. |
| G3 | Gate A1/A2 with a hit-rate check: two arrow laps must reach the tier's expected hits. |
| G4 | Repeat on Linux with the RTX 3060 Ti, on the UHD 630 host for the low tier, and on the M1 after A3 and B4. |

### Memory tiers

Proposed starting budgets for A1, to be replaced by measured values per tier.

| Tier | Detect | Retained models | Idle pre-build |
| --- | --- | --- | --- |
| High | Dedicated GPU with ≥ 8 GB and ≥ 16 GB RAM | All default vehicles plus recent paints, up to about 1.5 GB of video memory | Whole default roster, then favourites and recent paints |
| Medium | Dedicated GPU with 4–8 GB, or ≥ 16 GB unified | 8–10 models by bytes | Neighbours ±2, then favourites |
| Low | 8 GB unified, integrated graphics, or unknown | Today's 3 | Neighbours ±1 (today's behaviour plus A2 for one model) |

Trim to the Low set on memory pressure, focus loss, minimise and before ray-traced or high-memory flight. Report retained and peak bytes separately, as the owning plan requires.

### Suggested order

1. B1, A1 and A3: small and independent. Re-run the arrow laps after each.
2. A2 with B3 (in-process mesh reuse) and B5.
3. B4 and D1/D2.
4. C1 (user cache first), C3, then C2 for the Corsair.
5. B6, E-series and F-series as the traces justify.

Stop on a route once it meets the owning plan's targets.

## First implemented steps

The owning plan tracks these as [UI-39-S1 to S4 and S9](../../../plans/instant-home-vehicle-switching.md#7-desktop-follow-up-steps): verified presentation inputs reused within a process (B1, B2), a device-sized model cache (A1), build costs measured on the device (A3), idle builds of predicted models (A2) and a background load of the helicopter session script (E4).

**Method.** The baseline was `4c02e3438`. The candidate was the same commit with these steps applied ([patch](bench/candidate-s1-s4-s9.patch)). Host, engine, renderer, probe, 60 FPS cap and VSync setting matched the study above. Every run used a fresh process and an empty private profile. A *returning* run started with the measured-cost file that the candidate's first run wrote, as a player's second session would. Runs executed once each in this order: baseline arrows, jumps and stock tour, then candidate arrows, arrows (returning), jumps (returning) and stock tour (returning). [Runs](ab-runs.csv) · [All timed inputs](ab-samples.csv)

| Schedule | Baseline: hits, median, p95, total | Candidate, first session | Candidate, returning |
| --- | --- | --- | --- |
| 30 arrow steps, 400 ms dwell | 0/30 · 419 ms · 2,335 ms · 18.7 s | 16/30 · 36 ms · 1,917 ms · 10.5 s | 20/30 · 29 ms · 973 ms · 8.0 s |
| 30 list jumps, 400 ms dwell | 7/30 · 325 ms · 3,084 ms · 17.7 s | – | 23/30 · 28 ms · 1,193 ms · 6.9 s |
| 67 stock appearances, 200 ms dwell | 0/67 · 224 ms · 3,038 ms · 51.1 s | – | 2/67 · 168 ms · 1,694 ms · 33.6 s |

- **Kept models.** The device limit resolved to 20. Every second-lap arrow step was a hit at 15–38 ms. Peak video memory at a matching draw rose from 1.9 to 2.5 GB on the arrow runs and from 2.2 to 4.0 GB on the stock tour, where twelve 180 MiB Corsair liveries stay resident.
- **Startup.** The returning runs staged both neighbours under the loading cover (`ready_models` 2, 0.9 s of additional covered work). Their first two arrow steps drew in 65 ms. First Home took 7.5–7.9 s against 7.5 s in the baseline arrow run.
- **Idle builds.** The first session measured cold builds of 49 ms to 1.06 s. Only the FPV quad and the MT8 truck fell under the 80 ms threshold, so only they were built during the 400 ms pauses. The other predictions need a 1.2 s pause. A first visit to an unpredicted vehicle still costs what it did.
- **Verification reuse.** The stock tour reused 66 verified checks. The twelve alternate Corsair liveries fell from a 2.35 s to a 1.51 s median. Their remaining wait is the scene load. The arrow runs build each aircraft once and then keep it, so they reused none.
- **Helicopter card.** The X-Cell card still took 447–498 ms. The background load waited for one second of idle time, which these schedules never allowed. The threshold was lowered afterwards to the stream's 400 ms idle step; that change is unmeasured.

**Not covered.** One process per arm and schedule; no repeated pairs. Daytime only: at night, aircraft without a prepared light layout are not built in advance. No memory-pressure run on this 24 GB card; the fallback to three models is covered only by its focused test. No Compatibility, Linux, M1 or smaller-GPU runs. The full stock tour visits each appearance once, so it mainly measures verification reuse, not the cache.

## Steps S5 to S8

[UI-39-S5 to S8](../../../plans/instant-home-vehicle-switching.md#7-desktop-follow-up-steps): recently shown models kept through a flight (S5), parked geometry stored in the player profile (S6), a cached miss resumed right after its feedback draw (S7), and predicted models compiled hidden before selection (S8).

**Method.** As above, on the same host the same afternoon. Baseline `2d76dd4de` already contained S1–S4 and S9. The candidate was that commit plus S5–S8 ([patch](bench/candidate-s5-s8.patch)). Both arms ran a first session and *returning* sessions, which start with the cost file and, for the candidate, the geometry records that arm's first session stored. A new fly schedule visits six aircraft, flies the Ugly Stik, returns to Home and visits the same six again. One run per arm and schedule, baseline and candidate alternating after the two first sessions. [Runs](ab2-runs.csv) · [All timed inputs](ab2-samples.csv)

| Schedule | Baseline: hits, median, p95, total | Candidate |
| --- | --- | --- |
| 30 arrow steps, first session | 16/30 · 36 ms · 1,761 ms · 10.3 s | 16/30 · 35 ms · 951 ms · 9.2 s |
| 30 arrow steps, returning | 20/30 · 38 ms · 912 ms · 7.2 s | 20/30 · 26 ms · 1,719 ms · 8.7 s |
| 30 list jumps, returning | 23/30 · 27 ms · 1,132 ms · 5.9 s | 23/30 · 29 ms · 1,133 ms · 5.7 s |
| Six aircraft after a flight and return | 66–690 ms each · 2.08 s | 17–25 ms each · 0.12 s |

- **Through a flight (S5).** The candidate parked six models besides the one on show; every revisit drew in 17–25 ms. The probe counts them as misses because Home adopts them from the shelf at selection. Returning to Home took 906 ms against 984 ms.
- **Stored geometry (S6).** The first session stored 14 records (43 MB). In the returning arrow run 14 first visits found theirs and spent no time on geometry: the blimp drew in 72 ms against 260 ms, the P-51 in 605 against 912 ms. The Extra 300 EP stored nothing: its 958,866 caster vertices exceeded the 8 MB record limit. The profile cache now allows 32 MB per record; that change is covered by its focused test and unmeasured on this host. A record is written only on an idle turn, so a short session stores less.
- **Returning arrow run.** Every step was equal or faster except three scene loads that the stream started earlier: Corsair 217 → 1,402 ms, MoonRunner 4 → 331 ms and Monster Car 2 1,580 → 2,560 ms. The candidate reached those steps sooner, so less of their background load was hidden. That run's total grew by 1.5 s. Scene load time is the study's C1, untouched by these steps, and single runs cannot separate it from load variance.
- **Helicopter card (S9, now measured).** Both arms updated the X-Cell card in 23–37 ms, against 390–831 ms before S9.
- **Frame waits and warm-up (S7, S8).** Neither has a separate signal in these totals. The first session's p95 fell from 1,761 to 951 ms with the same hit count. Pipeline counters at selection of warmed models were not compared, and the driver cache was warm, so the first-ever stall that S8 targets was not reproduced.

**Not covered.** Repeated pairs, night, memory pressure during a flight, smaller GPUs, Compatibility, Linux and the M1. An export built without a Home cook stamp uses its build commit for S6, and only when clean; no exported build was run.

## Limits

- One host, one process per schedule, no paired baseline/candidate repetition. Use these numbers to rank costs, not as release percentiles.
- Editor binary on a source checkout. The packaged player reads a PCK, verifies proofs instead of sources and selects its renderer through the launcher. Repeat on the export before deciding.
- The native kernel was absent. Home does not use it, but speculative flight preparation ran on the reference backend and may have competed for CPU differently from production.
- Engine draw timing. Physical input latency, compositor and panel are excluded. The desktop ran at 30 Hz behind a 60 FPS engine cap.
- Driver-cache state was controlled only by run order. No run cleared it deliberately.
- VSync was off in the switch runs. The per-asset runs suggest scene loads take longer under VSync; the 60 Hz case was not measured.
- The lookahead comparison uses two arms that also differ in model limit and shader-cache seeding. A matched rerun and a 30 FPS per-asset run were lost when the host's scratch volume filled.
- Memory is Godot's own counters at matching draws. Transient peaks and process resident memory were not sampled.
- No change was made to the application. The `PREVIEW_MODEL_LIMIT` arm existed only in the disposable clone.

## Reproduce

The [bench directory](bench/) holds the disposable adapter used here. Its paths are the ones used on DEVIL; change them at the top of each file.

1. On the Windows host, clone the commit into scratch storage and run `python setup_bench.py <clone> base <output dir>`. It copies the switch probe into `app/tests/` with the queue's private profile accepted, adds one small script per schedule, and turns `PREVIEW_MODEL_LIMIT` into a variable in that clone only.
2. Add `app/override.cfg` with `[rendering]` and `renderer/rendering_method="forward_plus"` for the High profile. Copy [`bench_home_assets.gd`](bench/bench_home_assets.gd) into `app/tests/` for the per-asset table.
3. Snapshot the clone with `testctl.py snapshot` and submit each script as a `checked` job with `"headless": false` and `"workload": "performance"`. [`drive.py`](bench/drive.py) wraps both. Without `--imports` every attempt imports the project first, which took several minutes here. This study copied the first attempt's `.godot` directory into the clone and used `--imports` afterwards.
4. The running authority predated the `.cmd` snapshot fix (`5e9129ae3`), so `tools/godtest/godtest.cmd` was removed from the clone. With no native extension installed, an empty `app/.godot/extension_list.cfg` satisfies the snapshot.
5. [`analyze.py`](bench/analyze.py) prints one report with stage intervals. [`export.py`](bench/export.py) writes the three CSV files from the reports in `out/`.
6. For the [implemented-step comparison](#first-implemented-steps), [`setup_bench_ab.py`](bench/setup_bench_ab.py) adds returning-player variants that seed `user://home_preview_costs.cfg`. [`drive_ab.py`](bench/drive_ab.py) submits each arm with its own tree's client; the queue refuses a snapshot from another tree. [`export_ab.py`](bench/export_ab.py) writes the A/B CSV files.
7. For [steps S5 to S8](#steps-s5-to-s8), [`setup_bench_ab2.py`](bench/setup_bench_ab2.py) adds a `fly` action and the fly schedule and also seeds `user://home_preview_geometry/`; [`drive_ab2.py`](bench/drive_ab2.py) and [`export_ab2.py`](bench/export_ab2.py) as above. Build the candidate with `git apply` of the context patch on a clean checkout of the baseline. A filtered zero-context patch applied with `--unidiff-zero` misplaced an insertion in this study.

Each attempt copies the 4 GB snapshot. A failed attempt keeps that copy: the per-asset bench fails its verdict on the MT8 engine error above even though its report is complete. Two such copies filled the scratch volume during this study. Remove the `source` directory of your own failed attempts when you finish.
