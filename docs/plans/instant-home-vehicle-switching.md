# Near-instant vehicle switching on Home

**Goal** — From the Flight arrows, Vehicles list or Change skin gallery, put the correct 3D vehicle in its selected paint on screen within **100 ms at p95**, including first visits. When comparing recently viewed models, aim for the next frame. The field stays visible and controls remain usable throughout.

**Implementation status.** Home joins duplicate pending requests, starts selected resource I/O after inputs coalesce, and gives active vehicle or paint browsing priority over speculative flight preparation. Time changes refresh the visible model. The gallery reports preview and save errors separately and can retry each operation. The [M1 measurements and remaining bottlenecks](../research/menu-investigations/2026-12-13-home-switch-m1/README.md) cover these changes. The [next M1 study](../research/menu-investigations/2026-12-13-home-stream-m1/README.md) measures the bounded resource queue, startup previews and stock geometry verification from steps 2, 3 and 5.

Home can now replace compatible stock materials on the displayed model and keep its pose, camera, shadow and lighting. The [parked preview measurements](../research/menu-investigations/2026-12-13-home-parked-m1/README.md) cover this path, texture sharing and cold switches. On a live geometry miss the asynchronous Home path can also [draw static interior shadow casters from imported buffers](../research/menu-investigations/2026-12-13-home-flow-m1/README.md). The 100 ms first-visit goal remains open. The [first desktop measurements and proposed optimization order](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md) (Windows, RTX 3090) attribute the remaining wait to the three-model bound, per-build validation and generation, texture conversion at load and first-use pipeline stalls.

Steps [UI-39-S1 to S9](#7-desktop-follow-up-steps) now verify unchanged presentation inputs once per process, keep more built models where memory allows, measure build costs on the device, build predicted models while Home is idle, load the helicopter session script in the background, keep recent models through a flight, store parked geometry in the player profile, build cached misses one frame sooner and compile predicted models' pipelines before selection. On the RTX 3090 a returning session's arrow lap went from 0 to 20 hits in 30 and its median from 419 to 29 ms ([A/B](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md#first-implemented-steps)). First visits to unpredicted vehicles and the 100 ms p95 remain open.

The [original source audit](../research/menu-investigations/2026-12-13-vehicle-switching.md) and [56 investigations](../research/menu-investigations/2026-12-13-vehicle-switch-studies.md) underpin the work below. The [rendered switch probe](../../research/performance/README.md#home-vehicle-and-paint-switching) runs the [case generator](../../research/performance/home_switch.py) through real Home controls. The [geometry cook and package verifier](../../tools/home_preview/README.md) qualify individual appearances for a specific renderer. Target-native textures remain an opt-in export experiment. Native fit acceleration and complete prepared scenes remain open. [UI](../TRACKS.md) owns selection, AS and vehicle owners own accepted assets, VQ and FW-RGB own display equivalence, NK owns native integration and DT owns exports.

**Why measure misses and skins separately.** With the three-entry model cache, two settled arrow laps through 15 vehicles produce zero model hits in the offline control. Four procedural airplanes have no GLB to preload. A paint can also replace the entire scene or change materials on the same scene. In current Home, first visits can choose a session paint and write history. A favorite pins the startup choice, and a gallery try-on sets the current paint for launch. Use the same selection rules and input sequence on both builds. [Source audit](../research/menu-investigations/2026-12-13-vehicle-switching.md) · [Session paint owner](../../app/app_state/home_paints.gd) · [Try-on and favorites](../../app/app_root.gd#L1466-L1542)

## What counts as instant

Proposed acceptance at 60 Hz or faster. Measure each class independently on each target. A fast Stik repeat cannot offset a slow first jet or truck. At lower caps report both absolute latency and frames, and retain the player's cap.

| From the input event to… | Proposed p95 | Failure condition |
| --- | ---: | --- |
| Correct row, card and action feedback | ≤33 ms | Any feedback over 100 ms, lost focus or rejected input shown as accepted |
| Correct final 3D draw from a fully prepared vehicle or paint | ≤50 ms | Any over 100 ms, unnecessary reconstruction or stale paint |
| Correct final 3D draw on a first stock vehicle or paint visit, eviction or unpredicted jump | ≤100 ms per class | Any over 250 ms or a hidden quality reduction |
| Last request in a burst to its correct final 3D draw | ≤100 ms | An obsolete completion replaces a newer one, even for one frame |

For all classes, target 16.7 ms cadence, p95 frame gap ≤33.4 ms and zero switch-attributable gaps over 50 ms on a stable 60 Hz baseline. Record every outlier. Report paint-card feedback, first try-on and repeat try-on separately from vehicle changes. Distinguish an alternate GLB, a repaint of shared geometry and a user-installed archive. Count the first focusable gallery frame separately from both thumbnail completion and try-on. Use 250 ms p95 for cold stock draws only as an interim engineering milestone. Keep user-installed skins in their own distribution, with the same responsiveness goal and explicit outliers by archive size. Do not advertise instant switching for a route that misses its target.

The finish line is the first frame with the requested **vehicle, paint, pose, camera, enabled shadow and lighting** at the normal Home quality for that device. A label, thumbnail, cached screenshot, coarse proxy, hidden node or `ready` callback cannot pass. If loading persists, keep the previous valid image with a clear pending indication and a separate retryable error on failure. Never let the displayed model decide which vehicle launches.

## Delivery order

| Change | Owner | Start when | Proof before moving on |
| --- | --- | --- | --- |
| 0. Measure the complete switch | UI / PT | First | Reproduce a real slow switch and identify its longest spans |
| 1. Remove avoidable waits | UI / DT | After baseline, with 2.1 before overlap | No duplicate work, no stale commit, lower blocked time |
| 2. Make reuse cheap and bounded | UI / VQ / FW-RGB | After baseline | Identical output and measured peak headroom |
| 3. Prototype prepared stock visuals | AS / vehicle owners / VQ | When construction or derived geometry dominates a measured miss | Cold, evicted and random switches pass on a jet, procedural plane and truck |
| 4. Accelerate remaining CPU work in C++ | NK / owning family | When 0 identifies repeated numeric work | Faster complete route, parity and tested fallback |
| 5. Predict one likely selection | UI / DT | Only for measured residual misses on eligible routes | Real browsing improves without hurting wrong guesses or launch |
| 6. Qualify and roll out | UI / DT | Per passing route | Paired device evidence, packaged parity and rollback |

Start with the switch trace and two regressions. Hold a night fit while selecting a truck, then hold a paint change while changing the hour. Use separate, reversible patches. Stop adding complexity on a route once it passes. The step numbers below belong to this plan. The [earlier UI-VS study](https://github.com/bultodepapas/OpenRCsimulator/blob/add7ddaeaa47c333ca15fa79d5edb25bbb8778e1/docs/plans/vehicle-selection-performance.md) covers the broader catalog and skin roadmap.

## 0. Reproduce the wait before optimizing

### 0.1 Track one selection all the way to the screen

Extend [`loading_probe.gd`](../../research/performance/loading_probe.gd#L22-L112) with a proposed switch mode. Branch before the fixed-wing-only guard and Fly loop. Preserve the old command line and results. Its current default is `off`, whereas [rendered AppRoot](../../app/app_root.gd#L190-L194) defaults to `scene_trim` at 350 ms. Set these explicitly for baseline. The probe mounts AppRoot directly, so run the ordinary packaged startup separately.

Dispatch real UI events to the [arrows and rows](../../app/ui/home.gd#L1131-L1161) and the [gallery cards](../../app/ui/livery_picker.gd). Timestamp the earliest observed engine dispatch before focus, selection, skin discovery or saving. Record physical actuation separately where instrumentation permits. Pair engine dispatch timings with real keyboard, mouse and controller input and a presentation trace. Keep device-to-display and dispatch-to-draw results separate.

Record monotonic microseconds in a bounded buffer, flush outside the sample and repeat with tracing off. Each event carries Home instance, request sequence, generation, canonical ID, effective skin revision and presentation revision. Include cache tier, wait reason, start/end, frame ID and outcome.

| Timestamp or span | Where to observe |
| --- | --- |
| Input, selection accepted, UI return, first feedback frame | [Home refresh](../../app/ui/home.gd#L1895-L1953), [AppRoot selection and save](../../app/app_root.gd#L1402-L1439), livery lookup and settings write individually |
| Gallery open and try-on | Time panel construction, first interactive frame, selected thumbnail and each deferred texture load. On card press record acceptance, favorite/selected marking, history and preference writes, requested preview and first correctly painted draw. Keep focus-only input as a zero-build control. [Gallery](../../app/ui/livery_picker.gd) · [Selection owner](../../app/app_root.gd#L1466-L1542) |
| Request, queue, load, completion | [Resource broker](../../app/ui/home_preview_resources.gd#L48-L140). Separate pause for flight preparation, another path draining, cache hit and actual load |
| Candidate build | [HomeScene](../../app/ui/home_scene.gd#L564-L613). Split validation, file reads, procedural construction or instantiate, family bindings, customization and paint |
| Pose, shadow and light fit | Bounds passes, faces, upload, snapshot bytes, worker wait and compute, light attachment, projector creation, frame waits |
| Commit, draw, presentation and disposal | Live root and key, attached shadow source, final paint token, camera fit, post-draw, matching presented frame, previous root release and next two frames |

Use `frame_post_draw` as an engine boundary. Confirm the same committed generation and viewport at that draw. In a separate validation pass, compare the vehicle region against a settled reference for the same renderer, field, hour, camera and paint. For try-ons match the open panel, dim and animation phase, or compare the 3D viewport before UI composition. Check the actual recorded pixels when mapping presentation timestamps. Disable synchronous image readback during timing. The [retained-frame experiment](../research/menu-investigations/2026-12-12-menu-performance/README.md#rendered-trials) completed a Corsair switch while showing the Stik.

### 0.2 Run the discriminating cases first

1. Start on the Ugly Stik. Select the Vantage Jet directly, then return. Repeat with Extra 300S and Monster Car 2. Separate process-first, first visit in a running process, resource-only hit, ready model hit and post-eviction miss.
2. Compare A ↔ B, a four-item loop, two full arrow laps, reverse direction and seeded random list jumps. Wait for each complete draw in one run. Then press every 50 ms and 100 ms in separate runs. Count superseded requests and wasted work. Time the final choice from the last input.
3. Repeat around the launch-preparation boundary at 0, 300, 350 and 750 ms and after 5 s. Compare `off`, `scene`, `trim` and `scene_trim`. Record whether the gate actually closed. Hold it deterministically in the ownership fixture.
4. At night, start a Corsair layout, then choose the quad, truck, another airplane and a retained reversal in independent trials. Repeat in daylight. Switch from one Corsair livery to another while changing the hour.
5. Compare selected-resource-only preload, complete ready model and clean miss under identical inputs. This bounds how much loading alone can save. Attribute overlapping spans on the critical path without summing concurrent work.

**Exit.** Keep raw events, one timeline of the slowest valid sample per route, observer overhead and exact asset/build identities. Record p50, p95, maximum and gaps above 33/50/100 ms. Report total inputs, refusals, accepted requests, superseded requests, failures and completed draws. Compute draw percentiles on completed, non-superseded requests. Each burst must accept and draw its last intended choice. An unexpected refusal or lost input fails the case even when an earlier choice draws. Count skipped intermediate work separately. A timeout, wrong image or missing final draw fails the run regardless of the percentile.

### 0.3 Give both builds identical inputs

Run these commands from the repository root. They read the stock catalog and print the control cases. They do not start Godot or touch the player's preferences.

```sh
python3 -B research/performance/test_home_switch.py
python3 -B research/performance/home_switch.py
python3 -B research/performance/home_switch.py --suite stock
python3 -B research/performance/home_switch.py --suite paint
python3 -B research/performance/home_switch.py --favorites
```

1. **Implement the consumer.** In [the probe argument parser](../../research/performance/loading_probe.gd#L33-L88), add `--switch-cases=<jsonl>` and `--switch-interval-ms=settled|50|100`. Reject missing or duplicate sequence numbers, unknown actions, invalid IDs and mismatched effective skins. Preserve private settings, output protection, the native-renderer guard and cleanup. Extend [the existing probe test](../../research/performance/test_loading_probe.py) with invalid schedules and unchanged legacy invocation. Preserve the existing flight result schema and semantics.
2. **Isolate both builds.** Create an owned, empty run directory and verify the resolved Godot `user://` points inside it before setup. A private settings filename alone still uses the player's installed skins. Keep settings, transaction files, sky/paint histories and custom skin fixtures inside that directory. A pre-existing backup or history must survive byte-for-byte. Test collisions, interrupted writes and cleanup before creating any settings. For paired natural-selection restarts, give each build its own copy of the same initial profile. [Custom-skin discovery](../../app/aircraft/custom_skin.gd#L140-L169) · [Profile isolation by platform](../../tools/debug/README.md)
3. **Freeze the controlled inputs.** Start each suite in a fresh process with an empty parked shelf. Set `prefs.paint_favorites` from `--favorites`, set `random_sky_on_start = false` and pin field, sky, hour and graphics. Record the resolved values. Compare the entire ordered list of effective vehicle/skin pairs with the live resolvers in a separate process. Keep an unpinned private profile for rotation, missing custom paints and save failures. Compare identical actual paints when attributing a performance change. [Preferences](../../app/app_state/preferences.gd) · [Session paint owner](../../app/app_state/home_paints.gd)
4. **Drive the visible UI.** Wait for the `setup` draw. Open the Vehicles page for `row`, use the Flight arrows for `next` and `previous`, and open Change skin for `paint`. Map the effective factory ID to the first gallery card where appropriate. The gallery stays open across try-ons. Use Done or Escape before returning to vehicle controls. Verify the active screen, focus and requested target. Record navigation, gallery opening and any preparation during those intervals separately from the timed press. In settled mode wait for each correct draw. In 50/100 ms bursts use arrows or consecutive paint cards on an already open picker, record actual dispatch intervals and account for missed inputs.
5. **Run both paint controls.** The `stock` suite covers 68 images with one setup, 14 row selections and 53 paint changes. The `paint` suite tries an alternate, restores factory and repeats the alternate on the Ugly Stik, Corsair and MT8. For the Corsair, compare a first press with thumbnails pending against a press after the queue settles. Record the pending count at dispatch. The Stik and MT8 use text-only cards. Compare the restored factory appearance with a fresh build. In a separate test, repaint one of two instances of the same source and verify the other retains its paint. Run the custom-archive variants only against the private inventory.

**Expected control.** The settled replay predicts 6 hits in 11 switches in `paint`, 3 hits out of 4 in `pair`, none out of 8 in `four`, none out of 30 in `forward` and `reverse`, 2 out of 30 in `turn` and 7 out of 30 in `jump`. If unmodified runtime counts differ, identify the first discrepancy in key, shelf, eviction order or completion. Use recorded behavior as the baseline. A settings reset alone leaves the static shelf alive.

### 0.4 Connect a slow frame to the correct patch

Write one run header with build, case digest, settings, clocks and rendering mode. Add `seq`, `home_epoch`, `generation`, `asset_revision`, `view_revision`, `viewport_id`, `frame_serial`, `thread`, `stage`, `begin_us`, `end_us` and `result` to the event stream. Link each repeated input to the shared job it joins. Track one terminal outcome per input. Check that accepted inputs equal completed plus superseded plus failed plus explicitly canceled. Require an empty pending set at teardown. A lost trace record invalidates the measurement. Use nearest-rank p95, sorted value at one-based index `ceil(0.95 × n)`.

Capture the submitted identity before drawing and retain it through post-draw delivery. For a diagnostic build, place a small encoded sequence marker outside the model crop in the same viewport and capture both together. Compare the crop to a settled reference. A marker with the wrong plane fails. Discard ambiguous frame correlations from timing and report them as unverified. On Windows align the app clock to QPC with paired start and end samples and filter PresentMon by PID and swap chain. On macOS pair Metal System Trace with a frame capture. Log clock residuals, dropped frames and offscreen captures. Credit a timed presentation only with nonblocking evidence from that same run, such as aligned external video or an equivalent renderer trace tying content to presentation. A separate marked run validates the method. It cannot certify an individual unmarked frame. Report unmatched samples as unverified, block qualification until resolved and measure capture overhead separately. Recheck dispatch-to-draw timings without overlays or synchronous readback (G08, T01–T05).

| If the longest exposed wait is… | Run this comparison first | Move on when… |
| --- | --- | --- |
| Input to card | Compare repeated current choice, new choice and changed skin inventory. Split history write, full preference save and layout. | The first feedback frame improves with identical settings recovery and focus. |
| Gate or queue | Hold flight admission, a wrong resource and an old fit independently. Repeat with all three open. | The trace names the specific owner, with no speculative delay to real input. |
| Construction on an already loaded scene | Compare a retained resource, a freshly built root plus descriptor, and a complete parked root. | A stage disappears on the measured route and the correct draw moves earlier. |
| Faces, arrays or lighting snapshot | Compare first extraction, second extraction on the same mesh, prepared arrays and full layout reuse. | A valid prepared hit performs zero targeted extractions, including validation. |
| Ready root to visible frame | Hold assets constant. Compare first texture use against a repeat, check pipeline counters and GPU queue timing. | Attribute the delay to upload, compilation, render load or scheduling before changing formats. |

## 1. Remove avoidable waits without weakening ownership

### 1.1 Give each selection one owner

Keep [AppRoot](../../app/app_root.gd#L1580-L1610) as broker owner and HomeScene as presentation owner. Resolve through [VehicleRoster](../../app/app_state/vehicle_roster.gd) and [the existing family adapters](one-engine.md). Use monotonically increasing request generations, including on A → B → A. Distinguish requested, accepted for launch, pending and currently displayed identities.

- Join an identical healthy pending request **before** incrementing the generation or discarding its candidate. A retry after failure, changed content, re-entry or a new Home gets a fresh generation. A suspended request can still have `preview_pending` set. Invalidate its join handle in `suspend_preview` so that `resume_preview` actually restarts it. An identical fully displayed request skips the model rebind only when the view is still valid and no other request is pending. Repeat presses still honor focus, notices and explicit save retry.
- Preserve immediate ready hits. On misses allow cheap metadata lookup and asynchronous I/O to start once the frame's inputs coalesce. Split submission from callback execution first. The broker can call back inline for cached and empty paths. Never run an expensive builder from that callback before the feedback draw.
- Replace unconditional waits between cheap phases with a deadline. Trial 2 ms of discretionary main-thread work per frame at 60 Hz, reduced to available slack. Yield around expensive operations, recheck ownership after every yield and record indivisible overruns. A timer around a 200 ms builder cannot interrupt it. Move that work to step 3.
- Refresh time and sky using the **shown** root and its exact key. A pending paint on the same ID must stay with its original request. On completion recheck field, light and display revisions. Refit or discard stale presentation work. Keep one active visible model, one shadow owner and one current error channel.

### 1.2 Separate two different queues

[Flight preparation](../../app/ui/home_flight_preparation.gd#L70-L113) pauses broker admissions during the dedicated scene load. Expose an explicit browsing state from both compact and wide Vehicles layouts, paint picker and recent arrow activity. Suppress new speculative flight work while browsing. Compare resuming after 350 and 750 ms of quiet on Flight. Keep polling admitted work, preserve immediate Fly adoption and [the dedicated loader](../../app/ui/flight_scene_load.gd). Never unpause the broker mid-load or synchronously wait on a live worker during browsing. Extend [controlled Quit](../../app/app_root.gd#L5576-L5602) to drain preview work while frames still run. Retain the [final resource drain](../../app/ui/home_preview_resources.gd#L151-L161) and [geometry join](../../app/ui/home_preview_geometry.gd#L146-L155) as teardown safeguards. Hold a preview load and fit across Home Quit and a window close. Verify frames advance during drain and ownership is released once. Exercise [the product Quit route](../../app/tests/test_ui_quit.gd) directly. A debug-bridge quit bypasses it.

[Preview fitting](../../app/ui/home_preview_geometry.gd) owns one numeric worker. Under the memory admission rule in 2.1, move the unconditional `busy()` wait to the point a new fit actually needs that worker. An obsolete fit may drain while an independent daylight or activity candidate proceeds. Keep the original barrier under pressure. No second snapshot queue. Cancel delivery immediately, retain ownership through terminal drain and release each result once.

### 1.3 Keep the button handler small

Measure duplicate calls in [`_refresh_selection`](../../app/ui/home.gd#L1895-L1953) and [`_update_texts`](../../app/ui/home.gd#L2556-L2582). Collapse repeated assignments and layout invalidations only where the final focus, weather, battery, start, eligibility and localized text match. Keep the existing summary and pressed-row fixes.

If skin enumeration dominates, publish validated labels and IDs by inventory revision after installation or refresh. Preserve alias resolution, missing/corrupt file detection and full selected-archive verification. Reuse the parsed stock descriptor for choices and path hints. Keep [immediate persistence and recovery](../../app/app_state/preferences_file.gd#L155-L209) in this patch. Investigate serialized save optimization separately only with a measured stall and the same read-after-selection, failure and retry behavior.

**Exit.** Once 2.1 permits overlap, a held old fit cannot block an admitted unrelated vehicle. A paused scene loader still gates resource callbacks. Repeated pending input starts one build. Time changes produce no second synchronous build. Immediate Fly and Drive use the latest accepted choice exactly once.

### 1.4 Land the request fixes in three reviewable patches

**1.4a · Reproduce the same-aircraft race first.** In [HomeScene](../../app/ui/home_scene.gd#L681-L731), `_commit_presentation` can select `requested_livery` when the currently visible airplane has the same ID as the pending one. [`show_aircraft`](../../app/ui/home_scene.gd#L223-L242) can then enter `_build_model` on a miss. This is a reachable synchronous path. How often it happens is unknown.

- In `test_ui_preview_requests.gd` show Corsair default, hold delivery of `three_tone`, change the hour, then release. Add test counters at `_build_model`, fit submission and final commit. Repeat while evicting an unrelated entry and while canceling to another vehicle.
- Extract a no-build helper from the transform, shadow and lighting portion of `show_aircraft`. Pass `_shown_key` and the exact visible root. Require that model and geometry records still match. Use this pair in `_presentation_needs_layout` and `_apply_pending_presentation` instead of inferring identity from the most recent cache slot. After an await, re-evaluate a changed root. Missing or invalid geometry goes through the normal request path. Never restore a canceled paint or clear a newer pending indicator.
- Require zero builds of the held paint during the hour change, one successful build after release on a true miss, one final visible swap and the latest hour. A canceled generation publishes nothing. Re-run day → night → day, including a worker failure.

**1.4b · Separate admission and delivery.** At [`request_aircraft`](../../app/ui/home_scene.gd#L356-L370), check the effective pending key and valid owner before canceling callbacks. [Two frame waits](../../app/ui/home_scene.gd#L460-L486) currently precede submission. Replace them only after cached and empty-path delivery can enqueue a cheap readiness record. Preserve the first feedback draw before starting a heavy miss. Keep generation checks on the existing Home-owned relay (H01).

| Input at the broker | Ownership transition | Counter or assertion |
| --- | --- | --- |
| Same path and input revision already admitted | Attach the latest valid consumer. Keep one exact engine path. | One engine request and collection. Distinct effective paints sharing that resource retain separate visual identities. An identical pending visual builds once. |
| Different path while blocked | Replace a pending intention, cancel obsolete delivery and keep draining the active handle. | One active handle and at most one queued demand. A blank path remains a valid procedural intent. |
| Admission error or invalid status | Fail the matching consumer exactly once. An invalid status after admission is a diagnostic failure. | No get on rejection or invalid handle. No retry loop. |
| Loaded or failed | Collect once with the stored path. Check the returned type and revision, release or retain, then notify. | Admissions balance terminal collections after normal drain, including canceled loads. |
| Callback starts C while B was waiting | Re-read the current queue and epoch after notification. Discard superseded B. | C still owns delivery. B cannot cancel it through a saved callback. |

The existing [broker](../../app/ui/home_preview_resources.gd#L48-L140) already joins active paths and collects completed failures. Preserve both. Test re-entry before adding another consumer type. Poll once per frame. Reject noncanonical paths at the boundary. Do not let differently spelled paths share an untracked engine load (G01–G05).

**1.4c · Keep selection authoritative.** On [AppRoot selection paths](../../app/app_root.gd#L1400-L1439), capture the chosen effective skin once at acceptance. Use that revision for feedback, preview and launch. Measure `HomePaints.choose`, per-vehicle history I/O and `Preferences.save_to` separately. Preserve explicit retries. A duplicate preview join must still honor changes to launch eligibility or a gallery favorite. Keep [the favorite tests](../../app/tests/test_home_skin_favorites.gd) green. [Natural Random](../../app/app_root.gd#L3451-L3482) can show and launch a briefing aircraft distinct from the Home choice. Track which route owns the request. Reroll with the first request held. Release its stale completion and check the rerolled aircraft and paint while the briefing is visible. Exercise Back during a pending request and check the restored Home model. Separately launch from the briefing and verify its paint in flight.

**Gallery feedback and retry.** The [screen stack](../../app/ui/screen_stack.gd) hides Home controls while the picker is open. Show pending or failed try-ons on the active panel with the last valid 3D model still visible. Route a keyboard- and controller-accessible Retry to the current failed preview, even when its card is already selected. Keep focus, try-on history, favorites and save-error reporting intact. A successful same-card activation or focus move should start zero builds. If opening the gallery dominates, measure its existing one-thumbnail-per-frame loader before changing model construction. [Picker](../../app/ui/livery_picker.gd) · [Home status](../../app/ui/home.gd#L1957-L1965)

## 2. Make repeated visits cheap

### 2.1 Reserve memory before starting work

Keep [three Home models](../../app/ui/home_scene.gd#L47-L62), [two broker scene references](../../app/ui/home_preview_resources.gd#L107-L114), one build candidate, one geometry job and the existing single parked model across Home lifetimes. Count the shelf, the flight scene and queued frees when present. A hidden root still owns resources. Track unique backing assets once and charge private materials, projected surfaces, staging, mip chains, pending uploads, expanded indices and worker scratch separately.

Measure a baseline worst legal transition on each device. Initially admit optional work only within that peak, with explicit CPU and GPU byte limits per tested configuration. On unified memory use a shared physical budget and monitor pressure. When the estimate is unknown, disable speculation and overlap. If the next selection exceeds the optional budget, retire unpinned entries, wait for actual release and run the existing single-demand path. Never evict the displayed model or reject a valid vehicle because a prediction took its space. Track retained and high-water bytes separately.

### 2.2 Reuse derived geometry before paying for it

- **Lighting.** Check for a qualified compact layout after final neutral pose and before [snapshot preparation](../../app/ui/home_scene.gd#L616-L639). Apply the same proof on synchronous, staged, parked and presentation-refresh paths. Include accepted mesh/index identity, ordered eligible surfaces, visibility, local transforms, prop scale and angle, host order, landing-anchor policy and fitter version. The [current key](../../app/ui/home_scene.gd#L334-L351) alone cannot prove different GLBs equivalent. Generate equivalence records for verified Corsair variants. Resolve sockets, crash hosts, lights and grants against the receiving root. A daytime entry missing a required night fit takes the staged path.
- **Shadows.** Measure [projector setup](../../app/render/projected_shadow.gd#L455-L519) on retained hits. Trial a Home-only rebind that disconnects the old source, clears stale mask and pose history, replaces parts and forces a correct redraw. Keep the fallback until parity holds. To skip collection when cues are disabled, add an explicit uncollected state. Passing an empty shape to [`Shadow.bind_model`](../../app/render/shadow.gd#L135-L172) can trigger collection. Test first enable, Off → Vertical → Sun and eviction.
- **Presentation.** Compare one post-camera lighting pass with the current two calls. Preserve any work needed before framing and verify navigation distance, exposure and emissions. Keep visible framing bounds, all-mesh shadow extent and light-mount eligibility as distinct outputs even if a traversal collects all three.

**Exit.** A qualified layout hit starts zero new fits. A changed vertex, prop, caster, paint alpha, anchor or transform invalidates the affected output. Switching away releases grants and old source callbacks. Counts plateau through 20 full laps.

### 2.3 Account for work before the worker starts

1. Instrument [`Snapshot.advance`](../../app/ui/home_preview_geometry.gd#L27-L57) immediately around `surface_get_arrays`. Record renderer, mesh type, surface, vertex and index counts, CPU time, bytes retained, largest indivisible call and worker submission time. Separate the first surface access after upload from a repeat. Avoid making extra array queries for the measurement.
2. The current byte counter runs **after** retrieval. RD and GLES3 can retrieve additional buffers and expand indices (G09–G10). Estimate worst-case staging from offline import metadata per surface. Reserve shared asset deltas, live private bytes, queued frees, candidate, temporary extraction, upload and worker scratch before optional work. Use checked arithmetic. If the metadata is incomplete or the reservation fails, retain serialized demand. Charge the reservation until inputs and pending GPU work are retired. Verify peak against the device trace.
3. Hold an obsolete night job. Under ample measured headroom, request a daylight activity. It must reach a correct draw before the held job completes. Repeat with unknown headroom and with an oversized surface. Expect no overlap in those controls. A second night fit waits for the one worker. During both trials cancel, detach and join on exit. Counters must return to their idle baseline.
4. If the readback dominates, stop tuning the numeric loop. Start with the compact geometry output in 3.4. If a small snapshot feeds a long CPU calculation, proceed to 4.3. For an already fitted model, require zero new mount-surface snapshots.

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

### 3.4 Specify the first artifact and its verifier

**3.4a · Descriptor before a second scene format.** Add a proposed `tools/home_preview/cook.gd` using the accepted family builders and a companion round-trip check. Compare with the existing [caster cook](../../tools/shadows/cook_casters.gd#L16-L70). Generate an index under `res://assets/home_preview/` from approved stock identities. Keep generated files in the normal asset pipeline. The player only consumes approved packaged artifacts. Never accept an arbitrary user path from a descriptor.

| Versioned record | Produce offline | Verify at consumption |
| --- | --- | --- |
| Identity | Canonical vehicle, family, resolved paint, builder and schema versions, engine/import profile, proof and dependency digests | Exact lookup under the shipped index. Invalidate a same-name changed dependency. Exclude mutable content without an equivalent trusted proof. |
| Geometry | Neutral pre-night local pose, alignment, lift, prop or rotor rule, visible bounds, shadow extent, part paths and ordered host IDs | Finite values, valid transforms, distinct bounds roles, exact node types and presence. Reapply only field-dependent placement. |
| Lighting and shadow | Compact layout with host order, anchors, eligible surfaces, filtered caster stream by part and local frame | Verify part mappings and revisions. Recreate runtime lights, grants, direction and strength for current conditions. |
| Payload | Root-relative asset names, lengths, offsets, counts, strides, maximum expanded bytes, digest per payload | Refuse unknown schema, repeated IDs, traversal, out-of-range indices, overflow and unexpected dependencies. Resolve only after admission. |

Keep geometry, material and environment revisions distinct. A pure sky change can reuse valid geometry. A paint changing alpha or mesh visibility must invalidate dependent geometry. Never re-hash the complete source mesh from GPU arrays to prove a hot hit. Bind immutable assets to verified packaged receipts and keep existing validation on paths where the same proof cannot be established.

**3.4b · Use the correct shadow reference.** [Current stock lookup](../../app/render/cooked_shadow_caster.gd#L9-L43) applies to specific stock sessions and hashes already collected vertices. Do not forge flight context for Home. For the first experiment, export the exact accepted carrier-space stream **after** [material filtering](../../app/render/projected_shadow.gd#L124-L146) and part transforms. Preserve `shadow_articulated`, `shadow_excluded`, `shadow_rotor`, `source_bounds`, `light_anchors` and the layout inputs where applicable. Avoid runtime `get_faces` and snapshot calls on eligible descriptor hits.

Hold the reference mesh fixed while comparing byte counts, ordered vertices and winding, caster membership, source bounds, shadow contact and rendered silhouette. Cover indexed and unindexed lists, alternating strip winding, mirrored transforms, transparent canopy, degenerate triangles and coordinates just above and below the `0.0001` snapping midpoint. The engine can build a hierarchy on first extraction and copy even on warm calls. Its strip expansion differs from the assumptions of the mixed-surface filter (G11–G12). Fall back on unsupported streams and isolate any change in what casts a shadow from the speed patch.

**3.4c · Round-trip in three processes.** Build and save, then restart without retained engine resources and instantiate two copies, then start the actual exported player without source assets. Compare node paths, owned parts, approved metadata, materials, texture sizes and mips, group and connection allowlists, exported dependencies and output images. Verify that one copy can be repainted and released while the other remains unchanged. Reject empty embedded texture buffers, missing children, detached owner objects or runtime scripts on the parked scene (G05–G07, G15–G16). A valid candidate runs no full builder on the complete parked-scene route. The descriptor-only route still runs its declared live builder.

### 3.5 Give Monster Car 2 a narrow first patch

In [the model builder](../../app/vehicles/ground/monster_car_2_model.gd#L121-L209), factor common validation and geometry into a single internal entry. Move the headlight and exhaust checks currently below sampler construction into the shared validated path. Preserve error precedence, root cleanup, paint order, rig range and finite validation. Keep `build` for Drive and add a proposed `build_parked` used only by the Monster Car 2 arm of [the Home adapter](../../app/ui/home_vehicle_preview.gd#L35-L47). Skip creation of draw tracks, wheel groups and engine draw arrays only after checking the parked pose matches. Return the same accepted root and paint identity. Leave MT8 and Drive behavior untouched.

Instrument `_compile_track` and compare all three truck finishes with the full build on a fresh root. Expect zero sampler calls for parked builds. Inject malformed headlight positions, invalid exhaust metadata, a truncated rig and non-finite tail separately. Demand equal rejection and no leaked root. Then Drive immediately, steer, spin wheels, cancel, return and reselect. Compare wheel centers, body stance and active animation against the reference. Keep the split only if the complete Home route benefits.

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

### 4.3 Native implementation and rejection tests

- **4.3a · Isolate the kernel.** Start with one attributed cost. For the truck, add a standalone C++ helper and tests beside [the existing kernel](../../research/native-kernel/README.md), with a thin render-only binding. Pass one contiguous buffer plus a batch of validated ranges. Preserve input order, byte order, data representation and first failing offset. Verify nonnegative inputs and checked products for axis counts and 12 floats per sample. For a 4-byte element check `offset <= size` and `count <= (size - offset) / 4` before pointer arithmetic. Decode without unaligned casts. Keep finite checks enabled in release builds.
- **4.3b · Compare exact outcomes.** Run scalar reference and candidate on valid stock inputs, zero-length spans, misalignment, one-byte truncation, overflow-sized counts, signed zero, NaN, both infinities, first and last failures and cancellation between ranges. Preserve the reference policy on every case. Require identical error identity. Use isolated fixtures with updated test digests to reach the finite scan past the earlier SHA-256 check. Separately confirm that unapproved modified bytes still fail the digest check. Test unavailable extension, wrong version, pressure and forced cancellation. Run standalone tests under address and undefined-behavior sanitizers where supported, then on optimized x86-64 and arm64 builds.
- **4.3c · Attribute the result.** Record calls per switch, bytes copied in and out, queue residence, scan, result transfer, peak scratch, fallback count and input-to-draw time. Avoid a dispatch per track. If validation disappears on a proven packaged artifact, prioritize the remaining live paths. Consider SIMD only after the scalar batch wins end to end. Preserve deterministic reduction and tie order for any future parallel hull or fit search.
- **4.3d · Check a texture-bound miss separately.** The inspected jet and Corsair imports specify embedded image mode 2 (G13–G15). Use one diagnostic run with verbose transcoder output, then compare shipped Basis Universal against a target-native variant with logging off. Verify actual format, upload bytes, mips, image parity, package size and cold start. Repeat with a warm driver cache. Keep the existing import when it wins or matching quality is unproven. Consider platform-specific I/O only with a remaining measured storage stall (T10).

## 5. Preload one useful thing at a time

### 5.1 Start with the existing startup overlap

**Current policy.** Start with two neighbours from the live roster. Start only one speculative load at a time under the curtain. While the initial curtain is visible, warm resources during scenery construction. Allow up to 2.5 seconds of additional work, including measured procedural builds in vacant cache slots. A skip stops new optional work. Rapid misses on different vehicles can supersede an early construction callback for up to 140 ms while resource loading continues. In the menu a 120 ms dwell admits two nearby predictions. After 400 ms of stable intent, retry incomplete neighbours once. Then visit one target per turn at least 40 ms apart, stopping at the end of a single sweep. Follow the live roster across vehicle families, reserve later scenes before distant maps, then rotate through stock paint alternatives. The gallery leads with two cards and alternates further cards with roster work. A new selection or direction resets the cursor while reusable resources remain available. Real input takes priority. A stock-only prediction can use a private copy of the session RNG. An uncertain inventory restricts guesses to common resources. `OPENRC_HOME_PREVIEW_STREAM=off` disables lookahead for comparison. [Cook limits](../../tools/home_preview/README.md) · [Measured scope](../research/menu-investigations/2026-12-13-home-stream-m1/README.md)

[Staged Home](../../app/app_root.gd#L815-L886) already requests the selected asset while building the world. Reuse that slot for a qualified prepared scene. Keep a strong reference through consumption, drain each token once even on cancellation, and avoid a second request from the broker. No eager full-fleet construction, forced intro delay or speculative simulation. Measure normal startup and Skip. A [previous pre-Home flight warmup](../research/visual-quality-implementation/VQ-01c/loading/scene-warmup-2026-10-21/README.md) delayed Home and produced exit warnings.

The [resource broker](../../app/ui/home_preview_dependencies.gd) keeps at most 96 optional inputs with up to 32 per request. Near predictions have a 192 MiB allowance. Idle capacity depends on available RAM and estimated graphics headroom, with a ceiling of 4 GiB in admission estimates. The ceiling is not a reservation. Keep a 32 MiB margin on large budgets. Run one scene load at a time or up to three independent map reads, reserving a loader slot for demand. Foreground requests can take matching tokens. Discard obsolete callbacks and release optional references on launch.

Keep working in settings, controls, help, telemetry information and statistics over Home. Suspend and trim when minimized, unfocused or leaving these menus. Keep the three existing model slots. [Initial idle pass](../research/menu-investigations/2026-12-13-home-idle-m1/README.md) · [Broader menu measurements](../research/menu-investigations/2026-12-13-home-wide-m1/README.md)

### 5.2 Add prediction only if misses still matter

- Admit at most one prediction after the first usable Home draw, a stable selected preview and available CPU, memory and broker capacity. Start with a 120 ms dwell experiment. Never debounce a real selection. Use [`VehicleRoster.step`](../../app/app_state/vehicle_roster.gd#L93-L97) in the last arrow direction. In the filtered Hangar use a stable focused or hovered visible row. Use the read-only paint lookup in 5.3. Abstain on ambiguous input, rapid reversal or unavailable metadata.
- Priority is accepted launch or teardown, current selection, then optional work. During active browsing defer new flight speculation as in 1.2. When Flight settles, prioritize its existing preparation. Do not displace a pinned selected asset or `main.tscn`. If both broker slots are required, skip the prediction.
- Use a distinct low-priority admission inside the same broker. Calling today's [`request`](../../app/ui/home_preview_resources.gd#L48-L68) for speculation would clear foreground callbacks. Promote matching work by exact path and revision, attach the current consumer and never publish from a speculative callback. Drop queued guesses immediately. A wrong active engine request has to drain. Reject prediction on any route where that delay hurts the next real selection.
- First test only the prepared resource. If instantiation dominates, compare preparing a disabled root in an unused slot of the existing three, with no projector, active lighting, sound or gameplay. Never steal a useful recent root solely to guess. Suspend admissions on cover, focus loss, minimize, rebuild, pressure, launch and exit. Drain jobs even when the UI is disabled.

**Exit.** Compare prediction off, resource only and ready root on the same forward, reverse and random traces. Record useful completed hits, promoted jobs, wrong guesses, bytes wasted, time blocked by guesses, extra idle CPU/GPU time and hit rate before demand. Reject any loss beyond paired noise in random-jump latency, first Home, immediate Fly, frame gaps or memory. Ship with prediction off if step 3 already meets the goal.

### 5.3 Make a prediction without selecting a paint

In the [session chooser](../../app/app_state/home_paints.gd#L16-L50), `choose` can advance the RNG, populate `_current` and write `.last-paint-…`. Calling `_home_paint_for` for a hovered row can therefore affect what the player sees later. Introduce a read-only lookup over an already validated choices snapshot.

1. Return a **known** choice for a still-valid session selection, otherwise a valid favorite, otherwise the sole legal choice. Represent unknown separately from `""`. The empty string is the factory choice on a truck or airplane. For the paintless FPV quad, a validated empty choices list also resolves to known `""`. Missing inventory data remains unknown. Normalize the first manifest choice before testing membership.
2. If the answer is unknown, abstain or preload only a proven common immutable dependency shared by **every** eligible paint. Do not enumerate custom archives, roll randomness, write history or invoke selection. Never assume the same path across Corsair paints. The unmodified foreground chooser decides the actual paint. Promote a guess only after its resource identity matches, and require full visual-key equality for a ready root.
3. Extend [the favorite fixture](../../app/tests/test_home_skin_favorites.gd#L19-L80) with two identical seeded private profiles. Hover all rows in one run and none in the other. Compare session map, RNG state, history file names and bytes **before** the first selection. Then select the same vehicles, try a second paint, pin or unpin, launch immediately and restart. Require identical sequences and persistence. Include the quad, a deleted custom paint and a truck with `""` pinned.
4. For each real trace report eligible guesses, skips by reason, correct guesses, completed-before-demand hits, promotions, late and wrong guesses. The forward control has 29 direction opportunities after 30 inputs. The unpinned route may have far fewer safe guesses. A useful outcome is a lower correct-draw p95 with no extra foreground wait, even if the policy abstains frequently.

## 6. Verification and release

### 6.1 Extend the tests that cover these boundaries

| Existing fixtures | Required new assertions |
| --- | --- |
| [Requests](../../app/tests/test_ui_preview_requests.gd) · [broker](../../app/tests/test_ui_preview_resources.gd) · [preparation](../../app/tests/test_home_flight_preparation.gd) | Identical pending joins, stale success and failure, A → B → A, prediction promotion, blocked wrong guesses and controlled shutdown. Keep the [held-worker assertion](../../app/tests/test_ui_preview_requests.gd#L137-L153) for the conservative path and add an explicitly admitted overlap case. |
| [Model cache](../../app/tests/test_ui_home_preview_cache.gd) · [geometry](../../app/tests/test_home_preview_geometry.gd) · [shadow](../../app/tests/test_projected_shadow.gd) | All 13 Corsair liveries with fresh versus reused layouts, changed vertex at equal transform, inactive cue, source replacement, stale shelf and worker failure. Require at most one attached projector and release detached replacements after deferred deletion. |
| [Roster](../../app/tests/test_home_vehicle_roster.gd) · [presentation](../../app/tests/test_home_presentation.gd) · [rebuild](../../app/tests/test_ui_home_rebuild.gd) | All 15 IDs and 68 stock appearances. Verify ground contact, camera framing, prop and rotor placement, night lights and shadow. Hold a livery change across a time change, resize and landscape replacement. |
| [Aircraft flow](../../app/tests/test_ui_aircraft.gd) · [Home](../../app/tests/test_ui_home.gd) · [statistics](../../app/tests/test_ui_home_statistics_summary.gd) | EN/ES, large text, gamepad focus, search, repeated presses, remembered aircraft versus activity, settings failure and retry, missing or replaced custom skin. |
| [Gallery](../../app/tests/test_livery_picker.gd) · [Favorites](../../app/tests/test_home_skin_favorites.gd) · [Briefing](../../app/tests/test_ui_aircraft_flow.gd) | Try, restore factory, repeat, pin/unpin, close and reopen. Hold, fail and retry the same paint with the gallery open. Reject stale completions. Verify focus, displayed pixels, immediate launch and restart choice independently. |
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

### 6.3 Review one change at a time

| Review unit | Smallest independently useful output | Keep or revert |
| --- | --- | --- |
| A · 0.1–0.4 | Switch mode, raw trace validator and parent-build captures of a cold jet, a procedural plane, a truck and a same-aircraft gallery try-on | Resolve missing frame identity, observer overhead and live roster drift before changing policy. |
| B · 1.4a, then 1.1 and 1.4b–c | First the paint regression and refresh without building. Then request joining, split delivery and launch tests. | Retain correctness fixes. Revert timing changes independently if card feedback or launch worsens. |
| C · 2.1 and 2.3, then 1.2 | Memory reservations and held-job tests before enabling overlap. Vary flight resume delay separately. | Disable overlap or restore the original gate on any pressure or ownership failure. |
| D · 1.3, 2.2 and 3.5 | Separate UI, layout and parked truck patches, selected by the trace | Check call counts and end-to-end impact for each. Keep the live builder available. |
| E · 3.1–3.4 | Descriptor-only pilot, followed by a self-contained parked pilot if still needed | Qualify each family and backend independently. Disable one failing artifact revision without disabling selection. |
| F · 4.1–4.3 | One native kernel or one import experiment with an independent off switch | Collect a native-on versus native-off comparison. Remove changes that only improve a microbenchmark. |
| G · 5.1–5.3 | Selected startup reuse first. One optional prediction in a separate change. | Default to no guessing if launch, first Home, wrong guesses or paint history regress. |

For every unit retain the exact input sequence, count of inputs by outcome, first verified feedback and final-frame p50/p95/max, worst gap, gate and worker waits, number of builds and extractions, retained and peak bytes, first Home and immediate launch deltas. Include one worst-case timeline and matching image per route. Record the reason for each fallback. Repeat the original baseline against the combined result after individual patches pass.

## 7. Desktop follow-up steps

The [RTX 3090 study](../research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md#optimization-plan) proposed these changes. Its letters are given for reference. Hash-pinned owners (`aircraft/model_registry.gd`, the overlay registries and proofs, `render/aircraft_customization.gd`, `render/presentation_sources.gd` and every builder in a model's dependency closure) stay unchanged: editing them ripples through model manifests and customization companions.

S2–S8 changed `ui/home_scene.gd`, `ui/home_preview_geometry.gd` and `render/projected_shadow.gd`, which are inputs of the [cooked Home catalog](../../tools/home_preview/README.md). Until it is cooked again on the M1, exports skip it and use the live builder, and checkouts ignore it. S6 then stores the same geometry per player.

| Step | Change | Study | Status and proof |
| --- | --- | --- | --- |
| UI-39-S1 | [Presentation input memo](../../app/render/presentation_input_memo.gd): `AirplaneBuilder.build` reuses a successful model, livery, customization and aircraft-data check while every input file keeps its size and modification time, and that time predates the check by two seconds. Exported packs are immutable. `OPENRC_PRESENTATION_MEMO=off` restores per-build checks. | B1, B2 | Implemented. [Focused test](../../app/tests/test_presentation_input_memo.gd) covers reuse, edits, appearing files, failures and build parity. Imported rebuilds 66–286 → 3–26 ms headless; Corsair liveries 2.35 → 1.51 s median on the RTX 3090. |
| UI-39-S2 | [Device capacity](../../app/ui/home_preview_capacity.gd): 3 models by default, 8 or 20 by GPU class, video and system memory; back to 3 under memory pressure and on focus loss under pressure. `OPENRC_HOME_PREVIEW_MODELS=<n>` overrides it. | A1 | Implemented. [Focused test](../../app/tests/test_home_preview_capacity.gd). 20 on the RTX 3090: second arrow lap all hits at 15–38 ms; +0.6 GB video memory. The resource broker keeps its two-scene bound (C3). Unmeasured on smaller GPUs and under pressure. |
| UI-39-S3 | [Measured build costs](../../app/ui/home_preview_build_costs.gd) per appearance in `user://home_preview_costs.cfg`, keyed by build, renderer, adapter and scene detail; startup staging uses them when no cooked cost matches. Headless runs never touch the profile. | A3 | Implemented. [Focused test](../../app/tests/test_home_preview_build_costs.gd). A returning session staged both neighbours (0.9 s covered); their first draws took 65 ms. |
| UI-39-S4 | Idle prediction builds: the stream reports every known completed target; Home builds one per turn from loaded inputs into a free slot after 250 ms of the same intent (measured build ≤ 80 ms) or 1.2 s (slower or unmeasured). | A2 | Implemented. [Focused test](../../app/tests/test_home_idle_preview.gd). Cold builds measured 49 ms–1.06 s, so at a 400 ms cadence only cheap vehicles were built ahead. Night conditions still skip aircraft without a prepared light layout. A non-blocking build (study B6) would allow shorter pauses. |
| UI-39-S5 | Keep recently shown models through a flight: the [shelf](../../app/ui/home_scene.gd) parks the model on show and, on raised tiers, the next most recent ones (`Capacity.park_limit()`: 8 with ≥ 12 GB of graphics memory, otherwise 3, base tier 1). A one-second check on the shelf releases the extras under memory pressure, also during the flight. Builder-level reuse or a baked procedural airframe needs the hash-pinned builders and stays with the aircraft owners (3.1). | B3, A5 | Implemented (shelf). [Focused test](../../app/tests/test_home_preview_lifetime.gd). RTX 3090: six aircraft revisited after a flight drew in 17–25 ms against 66–690 ms. |
| UI-39-S6 | [Profile geometry cache](../../app/ui/home_preview_geometry_cache.gd): without a cooked record, Home stores the parked pose, frame bounds, extent and shadow of a live build in `user://home_preview_geometry/` and reuses it in later sessions. Key: model manifest or vehicle scene stamp, paint, livery identity, the structural `geometry_key` without mesh readback, collector, engine and derivation code (export stamp, or `source_digest.gd` in a checkout). Shadow assembly can keep the CPU triangle arrays it built (`keep_vertices`), so nothing is read back. Plain values only, SHA-256 per record, written on idle turns, at most 32 MB per record, 96 records or 192 MB. `OPENRC_HOME_GEOMETRY_CACHE=off` disables it. | B4 | Implemented. [Focused test](../../app/tests/test_home_preview_geometry_cache.gd) covers five families, corruption, size, foreign identity and the package identity rule. A package uses its cook stamp, else its clean build commit; a dirty or manual export keeps it off. RTX 3090: 14 records reused in a returning session (blimp 260 → 72 ms, P-51 912 → 605 ms). |
| UI-39-S7 | A miss whose inputs are already loaded resumes right after its feedback frame is drawn (`frame_post_draw`) instead of at the next process step, one frame earlier. Windows that draw nothing resume at the next step as before. | B5 | Implemented. [Focused test](../../app/tests/test_home_preview_lifetime.gd). Other frame waits stay; request tests pin the two-frame preamble. |
| UI-39-S8 | Godot 4.8 compiles a 3D object's surface pipelines on its first frame in the scene tree, even when invisible ([docs](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html)). Predicted and staged models join the tree hidden and disabled on an idle turn, before they are selected. A per-driver warm-up of every stock appearance (D2) was not built: it would build all 68 appearances once per driver. | D1 | Implemented for predicted models. [Focused test](../../app/tests/test_home_preview_lifetime.gd). Unpredicted first visits still compile on selection. |
| UI-39-S9 | The first helicopter selection compiled `sim/helicopter_flight_session.gd` to check weather admission (0.4–0.8 s before the card updated). AppRoot loads that script on a loader thread once Home has kept one intent for 400 ms, and drains it at exit. | E4 | Implemented. With the 400 ms threshold the X-Cell card updated in 23–37 ms on the RTX 3090, against 390–831 ms before. |
