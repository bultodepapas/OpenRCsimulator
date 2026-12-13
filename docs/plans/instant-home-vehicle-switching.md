# Near-instant vehicle switching on Home

**Goal** — From the Flight arrows or the Vehicles list, put the correct 3D vehicle in its remembered paint on screen within **100 ms at p95**, including first visits. When comparing recently viewed models, aim for the next frame. The field stays visible and controls remain usable throughout.

**Status** — Proposed implementation for UI-05 / UI-39. [Source audit, prior timings and reproducible cache replay](../research/menu-investigations/2026-12-13-vehicle-switching.md) at [`7ec675737`](https://github.com/bultodepapas/OpenRCsimulator/commit/7ec67573700f201c971f0b2fedb40b09fc5df201). No runtime change or new hardware timing is claimed. [UI](../TRACKS.md) owns selection. AS and vehicle owners own accepted assets. VQ and FW-RGB own display equivalence, NK owns native integration and DT owns exports. [Roadmap](../../ROADMAP.md) priorities stand.

**Why this needs a dedicated fix.** The existing loader can fetch a scene in the background. A miss still builds, checks, poses, lights and shadows the model before it appears. Cycling through the 15 default vehicles twice gives **0 built-model hits in 30 switches** under the current three-entry policy when each switch finishes. Even perfect file prefetch leaves four procedural airplanes without a GLB to fetch. The highest-value experiment is to **prepare the parked 3D presentation at build time**, then load only the selected result at runtime.

## What counts as instant

Proposed acceptance at 60 Hz or faster. Measure each class independently on each target. A fast Stik repeat cannot offset a slow first jet or truck. At lower caps report both absolute latency and frames, and retain the player's cap.

| From the input event to… | Proposed p95 | Failure condition |
| --- | ---: | --- |
| Correct row, card and action feedback | ≤33 ms | Any feedback over 100 ms, lost focus or rejected input shown as accepted |
| Correct final 3D draw from a fully prepared model | ≤50 ms | Any over 100 ms, unnecessary reconstruction or stale paint |
| Correct final 3D draw on a first stock visit, eviction or unpredicted jump | ≤100 ms per class | Any over 250 ms or a hidden quality reduction |
| Last request in a burst to its correct final 3D draw | ≤100 ms | An obsolete completion replaces a newer one, even for one frame |

For all classes, target 16.7 ms cadence, p95 frame gap ≤33.4 ms and zero switch-attributable gaps over 50 ms on a stable 60 Hz baseline. Record every outlier. Use 250 ms p95 for cold stock draws only as an interim engineering milestone. Keep user-installed skins in their own distribution, with the same responsiveness goal and explicit outliers by archive size. Do not advertise instant switching for a route that misses its target.

The finish line is the first frame with the requested **vehicle, paint, pose, camera, enabled shadow and lighting** at the normal Home quality for that device. A label, thumbnail, cached screenshot, coarse proxy, hidden node or `ready` callback cannot pass. If loading persists, keep the previous valid image with a clear pending indication and a separate retryable error on failure. Never let the displayed model decide which vehicle launches.

## Delivery order

| Change | Owner | Start when | Proof before moving on |
| --- | --- | --- | --- |
| 0. Measure the complete switch | UI / PT | First | Reproduce a real slow switch and identify its longest spans |
| 1. Remove avoidable waits | UI / DT | After baseline, with 2.1 before overlap | No duplicate work, no stale commit, lower blocked time |
| 2. Make reuse cheap and bounded | UI / VQ / FW-RGB | After baseline | Identical output and measured peak headroom |
| 3. Ship prepared stock visuals | AS / vehicle owners / VQ | Prototype alongside 1, integrate after 2 | Cold, evicted and random switches pass on a jet, procedural plane and truck |
| 4. Accelerate remaining CPU work in C++ | NK / owning family | When 0 identifies repeated numeric work | Faster complete route, parity and tested fallback |
| 5. Predict one likely selection | UI / DT | Only after 1–3 if needed | Real browsing improves without hurting wrong guesses or launch |
| 6. Qualify and roll out | UI / DT | Per passing route | Paired device evidence, packaged parity and rollback |

Start with the switch trace and two regressions. Hold a night fit while selecting a truck, then hold a paint change while changing the hour. Use separate, reversible patches. Stop adding complexity on a route once it passes. The step numbers below belong to this plan. The [earlier UI-VS study](https://github.com/bultodepapas/OpenRCsimulator/blob/add7ddaeaa47c333ca15fa79d5edb25bbb8778e1/docs/plans/vehicle-selection-performance.md) covers the broader catalog and skin roadmap.

## 0. Reproduce the wait before optimizing

### 0.1 Track one selection all the way to the screen

Extend [`loading_probe.gd`](../../research/performance/loading_probe.gd#L22-L112) with a proposed switch mode. Branch before the fixed-wing-only guard and Fly loop. Preserve the old command line and results. Its current default is `off`, whereas [rendered AppRoot](../../app/app_root.gd#L190-L194) defaults to `scene_trim` at 350 ms. Set these explicitly for baseline. The probe mounts AppRoot directly, so run the ordinary packaged startup separately.

Use the actual arrow, row and paint handlers in [Home](../../app/ui/home.gd#L1131-L1161). Timestamp the earliest observed engine dispatch before focus, selection, skin discovery or saving. Record physical actuation separately where instrumentation permits. Pair engine dispatch timings with real keyboard, mouse and controller input and a presentation trace. Keep device-to-display and dispatch-to-draw results separate.

Record monotonic microseconds in a bounded buffer, flush outside the sample and repeat with tracing off. Each event carries Home instance, request sequence, generation, canonical ID, effective skin revision and presentation revision. Include cache tier, wait reason, start/end, frame ID and outcome.

| Timestamp or span | Where to observe |
| --- | --- |
| Input, selection accepted, UI return, first feedback frame | [Home refresh](../../app/ui/home.gd#L1895-L1953), [AppRoot selection and save](../../app/app_root.gd#L1402-L1439), livery lookup and settings write individually |
| Request, queue, load, completion | [Resource broker](../../app/ui/home_preview_resources.gd#L48-L140). Separate pause for flight preparation, another path draining, cache hit and actual load |
| Candidate build | [HomeScene](../../app/ui/home_scene.gd#L564-L613). Split validation, file reads, procedural construction or instantiate, family bindings, customization and paint |
| Pose, shadow and light fit | Bounds passes, faces, upload, snapshot bytes, worker wait and compute, light attachment, projector creation, frame waits |
| Commit, draw, presentation and disposal | Live root and key, attached shadow source, final paint token, camera fit, post-draw, matching presented frame, previous root release and next two frames |

Use `frame_post_draw` as an engine boundary. Confirm the same committed generation and viewport at that draw. In a separate validation pass, compare the vehicle region against a settled reference for the same renderer, field, hour, camera and paint. Check the actual recorded pixels when mapping presentation timestamps. Disable synchronous image readback during timing. The [retained-frame experiment](../research/menu-investigations/2026-12-12-menu-performance/README.md#rendered-trials) completed a Corsair switch while showing the Stik.

### 0.2 Run the discriminating cases first

1. Start on the Ugly Stik. Select the Vantage Jet directly, then return. Repeat with Extra 300S and Monster Car 2. Separate process-first, first visit in a running process, resource-only hit, ready model hit and post-eviction miss.
2. Compare A ↔ B, a four-item loop, two full arrow laps, reverse direction and seeded random list jumps. Wait for each complete draw in one run. Then press every 50 ms and 100 ms in separate runs. Count superseded requests and wasted work. Time the final choice from the last input.
3. Repeat around the launch-preparation boundary at 0, 300, 350 and 750 ms and after 5 s. Compare `off`, `scene`, `trim` and `scene_trim`. Record whether the gate actually closed. Hold it deterministically in the ownership fixture.
4. At night, start a Corsair layout, then choose the quad, truck, another airplane and a retained reversal in independent trials. Repeat in daylight. Switch from one Corsair livery to another while changing the hour.
5. Compare selected-resource-only preload, complete ready model and clean miss under identical inputs. This bounds how much loading alone can save. Attribute overlapping spans on the critical path without summing concurrent work.

**Exit.** Keep raw events, one timeline of the slowest valid sample per route, observer overhead and exact asset/build identities. Record p50, p95, maximum and gaps above 33/50/100 ms. Report total inputs, refusals, accepted requests, superseded requests, failures and completed draws. Compute draw percentiles on completed, non-superseded requests. Each burst contributes its final accepted choice. Count skipped intermediate work separately. A timeout, wrong image or missing final draw fails the run regardless of the percentile.

## 1. Remove avoidable waits without weakening ownership

### 1.1 Give each selection one owner

Keep [AppRoot](../../app/app_root.gd#L1574-L1599) as broker owner and HomeScene as presentation owner. Resolve through [VehicleRoster](../../app/app_state/vehicle_roster.gd) and [the existing family adapters](one-engine.md). Use monotonically increasing request generations, including on A → B → A. Distinguish requested, accepted for launch, pending and currently displayed identities.

- Join an identical healthy pending request **before** incrementing the generation or discarding its candidate. A retry after failure, changed content, re-entry or a new Home gets a fresh generation. An identical fully displayed request skips the model rebind only when the view is still valid and no other request is pending. Repeat presses still honor focus, notices and explicit save retry.
- Preserve immediate ready hits. On misses allow cheap metadata lookup and asynchronous I/O to start once the frame's inputs coalesce. Split submission from callback execution first. The broker can call back inline for cached and empty paths. Never run an expensive builder from that callback before the feedback draw.
- Replace unconditional waits between cheap phases with a deadline. Trial 2 ms of discretionary main-thread work per frame at 60 Hz, reduced to available slack. Yield around expensive operations, recheck ownership after every yield and record indivisible overruns. A timer around a 200 ms builder cannot interrupt it. Move that work to step 3.
- Refresh time and sky using the **shown** root and its exact key. A pending paint on the same ID must stay with its original request. On completion recheck field, light and display revisions. Refit or discard stale presentation work. Keep one active visible model, one shadow owner and one current error channel.

### 1.2 Separate two different queues

[Flight preparation](../../app/ui/home_flight_preparation.gd#L70-L113) pauses broker admissions during the dedicated scene load. Expose an explicit browsing state from both compact and wide Vehicles layouts, paint picker and recent arrow activity. Suppress new speculative flight work while browsing. Compare resuming after 350 and 750 ms of quiet on Flight. Keep polling admitted work, preserve immediate Fly adoption and [the dedicated loader](../../app/ui/flight_scene_load.gd). Never unpause the broker mid-load or synchronously wait on a live worker during browsing. Extend [controlled Quit](../../app/app_root.gd#L5581-L5590) to drain preview work while frames still run. Retain the [final resource drain](../../app/ui/home_preview_resources.gd#L151-L161) and [geometry join](../../app/ui/home_preview_geometry.gd#L146-L155) as teardown safeguards. Do not release worker-owned inputs early.

[Preview fitting](../../app/ui/home_preview_geometry.gd) owns one numeric worker. Under the memory admission rule in 2.1, move the unconditional `busy()` wait to the point a new fit actually needs that worker. An obsolete fit may drain while an independent daylight or activity candidate proceeds. Keep the original barrier under pressure. No second snapshot queue. Cancel delivery immediately, retain ownership through terminal drain and release each result once.

### 1.3 Keep the button handler small

Measure duplicate calls in [`_refresh_selection`](../../app/ui/home.gd#L1895-L1953) and [`_update_texts`](../../app/ui/home.gd#L2556-L2582). Collapse repeated assignments and layout invalidations only where the final focus, weather, battery, start, eligibility and localized text match. Keep the existing summary and pressed-row fixes.

If skin enumeration dominates, publish validated labels and IDs by inventory revision after installation or refresh. Preserve alias resolution, missing/corrupt file detection and full selected-archive verification. Reuse the parsed stock descriptor for choices and path hints. Keep [immediate persistence and recovery](../../app/app_state/preferences_file.gd#L155-L209) in this patch. Investigate serialized save optimization separately only with a measured stall and the same read-after-selection, failure and retry behavior.

**Exit.** Once 2.1 permits overlap, a held old fit cannot block an admitted unrelated vehicle. A paused scene loader still gates resource callbacks. Repeated pending input starts one build. Time changes produce no second synchronous build. Immediate Fly and Drive use the latest accepted choice exactly once.

## 2. Make repeated visits cheap

### 2.1 Reserve memory before starting work

Keep [three Home models](../../app/ui/home_scene.gd#L47-L62), [two broker scene references](../../app/ui/home_preview_resources.gd#L107-L114), one build candidate, one geometry job and the existing single parked model across Home lifetimes. Count the shelf, the flight scene and queued frees when present. A hidden root still owns resources. Track unique backing assets once and charge private materials, projected surfaces, staging, mip chains, pending uploads, expanded indices and worker scratch separately.

Measure a baseline worst legal transition on each device. Initially admit optional work only within that peak, with explicit CPU and GPU byte limits per tested configuration. On unified memory use a shared physical budget and monitor pressure. When the estimate is unknown, disable speculation and overlap. If the next selection exceeds the optional budget, retire unpinned entries, wait for actual release and run the existing single-demand path. Never evict the displayed model or reject a valid vehicle because a prediction took its space. Track retained and high-water bytes separately.

### 2.2 Reuse derived geometry before paying for it

- **Lighting.** Check for a qualified compact layout after final neutral pose and before [snapshot preparation](../../app/ui/home_scene.gd#L616-L639). Apply the same proof on synchronous, staged, parked and presentation-refresh paths. Include accepted mesh/index identity, ordered eligible surfaces, visibility, local transforms, prop scale and angle, host order, landing-anchor policy and fitter version. The [current key](../../app/ui/home_scene.gd#L334-L351) alone cannot prove different GLBs equivalent. Generate equivalence records for verified Corsair variants. Resolve sockets, crash hosts, lights and grants against the receiving root. A daytime entry missing a required night fit takes the staged path.
- **Shadows.** Measure [projector setup](../../app/render/projected_shadow.gd#L455-L519) on retained hits. Trial a Home-only rebind that disconnects the old source, clears stale mask and pose history, replaces parts and forces a correct redraw. Keep the fallback until parity holds. To skip collection when cues are disabled, add an explicit uncollected state. Passing an empty shape to [`Shadow.bind_model`](../../app/render/shadow.gd#L135-L172) can trigger collection. Test first enable, Off → Vertical → Sun and eviction.
- **Presentation.** Compare one post-camera lighting pass with the current two calls. Preserve any work needed before framing and verify navigation distance, exposure and emissions. Keep visible framing bounds, all-mesh shadow extent and light-mount eligibility as distinct outputs even if a traversal collects all three.

**Exit.** A qualified layout hit starts zero new fits. A changed vertex, prop, caster, paint alpha, anchor or transform invalidates the affected output. Switching away releases grants and old source callbacks. Counts plateau through 20 full laps.

## 3. Remove construction from the stock switch

### 3.1 Build a small exact 3D presentation offline

Prototype a **Home-only parked model** on three deliberately different routes. Keep the live field, camera, selected hour and world lighting. Use the validated builder as the reference and generate from accepted assets during the existing model/export process. Never generate the fleet on the player's first run.

| Pilot | What to remove from the switch | Comparison that must pass |
| --- | --- | --- |
| Vantage Jet, `sebart-avanti-s-a200-p100rx` | Repeated imported hierarchy resolution, derived geometry and avoidable texture load cost | Compare resource-only warm, prepared geometry and self-contained parked scene. Inspect canopy, decals, gear and shadow at equal pixels. |
| Extra 300S, `gp-extra-300s-60` | Procedural mesh generation during selection | Compare the assembled painted model against a generated mesh scene. Check UVs, finishes, support contacts and prop orientation. Repeat on Ugly Stik. |
| `monster-car-2` | Building driving samplers and wheel/engine animation structures that [Home discards](../../app/ui/home_vehicle_preview.gd#L35-L47) | First split the [builder](../../app/vehicles/ground/monster_car_2_model.gd#L121-L209) after common validation. Keep rig hashes, finite values, node checks, paint and pose. Verify Drive still uses the full rig. |

**Generate in two increments.** First emit a small descriptor with pose, final local bounds, contacts, shadow extent, eligible caster streams or references, and compact day/night fitting data. Keep the live builder as control. If construction still dominates, emit a script-free parked mesh scene with only the required render hierarchy, materials, transforms, light anchors and part paths. Generate a new tree from approved fields. Blindly packing a live root risks missing unowned children or retaining behavior. Deduplicate immutable buffers. Inspect the exported dependency graph for accidental references to the full rig or scene. Measure package growth and clean-import build time.

**Identity and validity.** Key records by schema/generator, engine and import settings, platform variant where relevant, vehicle and visual family, source and dependency digests, accepted data and customization revisions, pose recipe, material map and effective paint. Bind output digests to the shipped proof set. Rebuild when inputs change. Keep descriptors in a dedicated location outside the [closed overlay directory](../../app/aircraft/model_overlay_registry.gd#L10-L27). Never trust path, timestamp or a previous run alone.

### 3.2 Load and publish atomically

1. Look up the requested revision using lightweight metadata. Require the same model-owner admission and evidence as the reference route. Until packaged equivalence is approved, run the prepared candidate in comparison tests only. If content is mutable, unsupported, stale or malformed, discard the derivative and use the validated live builder. A failed source validation remains a failure. A failed derivative triggers at most one fallback per request. Quarantine its failing revision for the session.
2. Route an eligible scene through the existing broker. For an offline descriptor, pass only bounded, owned bytes to native decoding. Validate lengths, indices, finite values and digests before allocation or publication. Keep the candidate invisible. Instantiate, attach materials, bind the right prop or rotor handles, fit to the current field and viewport, and install the enabled lighting and shadow on main.
3. Adapt the presentation contract deliberately. [`show_aircraft`](../../app/ui/home_scene.gd#L223-L288) currently expects live handles. Supply compatible bindings or a validated static-pose branch that skips those writes. Never replay gear or prop transforms twice. Resolve the current runway height, azimuth, small-vehicle framing and night state at commit.
4. Recheck Home instance, generation, asset, paint and presentation. Publish only a complete matching candidate in a single main-thread commit. Keep the previous root intact on error, retire obsolete resources once and verify the actual draw. A preview never becomes a flight model or proof of flight readiness.

### 3.3 Cover the rest of the roster

- Test both Stiks, Extra EP, P-51, Twin Porter, Turbo Lumber, MoonRunner, Corsair and the jet. Preserve Twin Porter's paired props, MoonRunner hull clearance and the helicopter's HX-700 visual, rotor scale, skids and separate night kit.
- Exercise both trucks, the parked FPV quad with solid blades and the blimp with all four skins. Preserve activity-specific transforms and the original visual owner where required.
- Trial material-only changes first on MT8, then one proven aircraft paint. Prepare private overrides from the pristine base, including restoration to default. Require an identical geometry, slot, visibility, detail and caster contract. Alternate GLBs, topology-changing finishes and custom skins stay on their validated path until individually proven. Verify [`historico` and `open_horizon`](../../app/vehicles/airship/airship_catalog.gd#L11-L18) remain distinct even though they use one scene path.

**Exit.** Compare the three pilots against fresh reference builds for first visit, eviction and random jump. Require zero unexpected full builders on valid prepared-scene hits, no lower visual tier, preserved corrupt-input rejection and a gain beyond variation. Expand by family only after its own checks pass.

## 4. Use native C++ for the work still on the critical path

### 4.1 One bulk operation per job

Use the [existing native extension and delivery checks](../../research/native-kernel/README.md) with a render-only interface isolated from physics. The existing [native shadow part walk](../../research/native-kernel/src/nk_shadow_parts.hpp) handles pose updates. Cold construction needs separate measurement. Trial these operations individually, in the order the traces justify.

| Measured cost | C++ candidate | Reference and refusal case |
| --- | --- | --- |
| Repeated source and proof processing | Within one build, take an immutable byte snapshot and reuse identical digest work by source, mode and expected hash. Keep validators, roles and diagnostics separate. | [Registry](../../app/aircraft/model_registry.gd#L289-L400). Test raw versus normalized text, stale dependencies and malformed bindings. |
| Truck finite scan | Validate checked byte ranges in bulk and scan contiguous float values with finite checks enabled. Preserve error ordering. | [Rig validation](../../app/vehicles/ground/monster_car_2_model.gd#L295-L338). Inject overflow, truncation and a final non-finite value. |
| Hull, shadow or light computation | Transform packed arrays once where eligible. Preserve index order, winding and part frames. Compare a native hull and 90-angle search, then host-aware fitting for uncooked content. | [Parking](../../app/ui/home_presentation.gd#L81-L143), [casters](../../app/render/projected_shadow.gd#L163-L207) and [light fit](../../app/render/world/aircraft_lights.gd#L1115-L1152). Test empty, hidden, mirrored, flat, indexed and degenerate surfaces. |

Proposed C++ interface sketch for one job. Keep these types private to the render helper and outside the simulation ABI.

```cpp
struct PreviewJob {
    PreviewKey key;
    uint64_t generation;
    OwnedBuffers inputs;
    size_t scratch_limit_bytes;
};
PreviewResult prepare_home_preview(PreviewJob job, const CancelFlag& cancel);
```

The main thread captures stable values. The worker owns its arrays and returns a status, identity, compact results and byte counters. Check cancellation between batches. Avoid per-vertex Variant calls, scene access, GPU work, shared mutable resources and new thread pools. Charge marshaling, snapshot, queue, compute, adoption and upload together. If a call is unsupported, the validated reference remains available. Record which backend actually ran. Preserve exact structural and layout fixtures, package receipts, native parity and unchanged 240 Hz simulation, launch and replay contracts.

### 4.2 If the first draw dominates

Split texture decode, transcode, upload and pipeline compilation. Inspect actual exported formats. Compare a target-native texture import only with matched color, alpha, normal maps, mip detail and VRAM. On Forward+ and Mobile correlate pipeline monitor deltas with the slow frame. On Compatibility test a representative in-frustum draw only under a covered stage with spare budget. Check total startup and launch time. Keep live Home rendering and the player's graphics settings.

[Godot background loading](https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html), [thread boundaries](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html) and [pipeline compilation](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html) inform these experiments. Qualify behavior on the [project pin](../../app/get-godot.sh), including fallback and each delivered renderer.

## 5. Preload one useful thing at a time

### 5.1 Start with the existing startup overlap

[Staged Home](../../app/app_root.gd#L815-L886) already requests the selected asset while building the world. Reuse that slot for a qualified prepared scene. Keep a strong reference through consumption, drain each token once even on cancellation, and avoid a second request from the broker. No eager full-fleet construction, forced intro delay or speculative simulation. Measure normal startup and Skip. A [previous pre-Home flight warmup](../research/visual-quality-implementation/VQ-01c/loading/scene-warmup-2026-10-21/README.md) delayed Home and produced exit warnings.

### 5.2 Add prediction only if misses still matter

- Admit at most one prediction after the first usable Home draw, a stable selected preview and available CPU, memory and broker capacity. Start with a 120 ms dwell experiment. Never debounce a real selection. Use [`VehicleRoster.step`](../../app/app_state/vehicle_roster.gd#L93-L97) in the last arrow direction. In the filtered Hangar use a stable focused or hovered visible row. Resolve its remembered paint. Abstain on ambiguous input, rapid reversal or unavailable metadata.
- Priority is accepted launch or teardown, current selection, then optional work. During active browsing defer new flight speculation as in 1.2. When Flight settles, prioritize its existing preparation. Do not displace a pinned selected asset or `main.tscn`. If both broker slots are required, skip the prediction.
- Use a distinct low-priority admission inside the same broker. Calling today's [`request`](../../app/ui/home_preview_resources.gd#L48-L68) for speculation would clear foreground callbacks. Promote matching work by exact path and revision, attach the current consumer and never publish from a speculative callback. Drop queued guesses immediately. A wrong active engine request has to drain. Reject prediction on any route where that delay hurts the next real selection.
- First test only the prepared resource. If instantiation dominates, compare preparing a disabled root in an unused slot of the existing three, with no projector, active lighting, sound or gameplay. Never steal a useful recent root solely to guess. Suspend admissions on cover, focus loss, minimize, rebuild, pressure, launch and exit. Drain jobs even when the UI is disabled.

**Exit.** Compare prediction off, resource only and ready root on the same forward, reverse and random traces. Record useful completed hits, promoted jobs, wrong guesses, bytes wasted, time blocked by guesses, extra idle CPU/GPU time and hit rate before demand. Reject any loss beyond paired noise in random-jump latency, first Home, immediate Fly, frame gaps or memory. Ship with prediction off if step 3 already meets the goal.

## 6. Verification and release

### 6.1 Extend the tests that cover these boundaries

| Existing fixtures | Required new assertions |
| --- | --- |
| [Requests](../../app/tests/test_ui_preview_requests.gd) · [broker](../../app/tests/test_ui_preview_resources.gd) · [preparation](../../app/tests/test_home_flight_preparation.gd) | Identical pending joins, stale success and failure, A → B → A, prediction promotion, blocked wrong guesses and controlled shutdown. Keep the [held-worker assertion](../../app/tests/test_ui_preview_requests.gd#L137-L153) for the conservative path and add an explicitly admitted overlap case. |
| [Model cache](../../app/tests/test_ui_home_preview_cache.gd) · [geometry](../../app/tests/test_home_preview_geometry.gd) · [shadow](../../app/tests/test_projected_shadow.gd) | All 13 Corsair liveries with fresh versus reused layouts, changed vertex at equal transform, inactive cue, source replacement, stale shelf and worker failure. Require at most one attached projector and release detached replacements after deferred deletion. |
| [Roster](../../app/tests/test_home_vehicle_roster.gd) · [presentation](../../app/tests/test_home_presentation.gd) · [rebuild](../../app/tests/test_ui_home_rebuild.gd) | All 15 IDs and 68 stock appearances. Verify ground contact, camera framing, prop and rotor placement, night lights and shadow. Hold a livery change across a time change, resize and landscape replacement. |
| [Aircraft flow](../../app/tests/test_ui_aircraft.gd) · [Home](../../app/tests/test_ui_home.gd) · [statistics](../../app/tests/test_ui_home_statistics_summary.gd) | EN/ES, large text, gamepad focus, search, repeated presses, remembered aircraft versus activity, settings failure and retry, missing or replaced custom skin. |
| [Loading](../../app/tests/test_flight_loading.gd) · [cancellation](../../app/tests/test_flight_loading_cancel_wait.gd) | Immediate and double Fly/Drive, cancel during each stage, rejected launch, restored pending preview, activity edit during drain, return, detach/re-enter and Quit. Test corruption with disposable fixtures. |

Example focused behavior check on a configured [test pool](../../tools/testqueue/README.md), selecting the required platform. Use the [checked local route](../tools/shared.md#one-godot-script) where no pool is configured. A headless pass covers state and ownership only.

```sh
python3 tools/testqueue/testctl.py pool run --platform linux --timeout 180 \
  --script res://tests/test_ui_preview_requests.gd --require '0 failed'
```

### 6.2 Decide on the shipped player

1. Start on Windows RTX 3090 at 1920×1080, then Linux discrete and integrated GPUs, native M1 8 GB at the Retina target, and Intel Mac fallback where supported. Check actual Forward+, Mobile/Metal and supported Compatibility paths. Repeat above 1080p, then 720p. Record engine, package, renderer, driver, output/drawable/internal pixels, MSAA, reconstruction, cap, power, storage and cache state. Keep Club and Green, day and night, real audio and reduced motion.
2. Run baseline/candidate then candidate/baseline for at least five fresh-process pairs, five warm repetitions and 20 transitions for screening. Separate fresh process from cold OS, import and shader caches. For release collect at least 100 completed timed switches per reported p95 class per device, with independent fresh launches for process-first data. Show per-vehicle sample counts and maxima. Extend the slowest cases before claiming individual percentiles. Treat unresolved timeouts or incorrect frames as failures.
3. Compare each patch with its parent and the integrated build with the original pinned baseline. Require a gain beyond paired variation and at least 5% on the affected complete workload or removal of a reproducible hitch under the [menu performance rule](menu-performance.md#phase-5--qualification-and-rollback). This admits a patch. The stricter switch targets above decide whether the feature is complete.
4. Protect the [Home and Fly targets](home-to-flight-loading.md#acceptance-and-stop-conditions), immediate and settled launch, first controlled seconds, cancellation, return, audio and cleanup. Check exact backend and replay where shared code changes. Compare resident memory, GPU residency where available, nodes, resources, outstanding jobs and allocations over 20 laps and the existing long soak. Reject growing retention, new exit warnings or first-use hitches displaced to flight.
5. Roll out by family with independent developer switches for scheduling, prepared visuals, native processing and prediction. On any invalidation or unsupported configuration fall back to the last qualified route. Remove rejected experiments. Save a short evidence record with raw sample locations, worst-frame attribution, matching images, memory peaks, remaining failures and the revert commit.
