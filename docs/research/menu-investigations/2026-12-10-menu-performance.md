# Menu performance and the first controllable flight

10 December 2026 · UI-34c / DT-11a · UI-FS · VQ-07h I2

Audited [OpenRC Simulator at 330d3a6](https://github.com/bultodepapas/OpenRCsimulator/commit/330d3a6816db0d54f6eb77fe35c2cac57c2be7ed). This report covers the production Godot shell, Club field and the ordinary fixed-wing route. Other vehicle routes are regression cases. This initial report covered documentation. The branch now includes diagnostic tools. Follow the [external review](2026-12-10-external-review.md) for corrections and the current order of work.

**Keep the selected aircraft visible and the next launch ready.** The best first changes remove history copies, graphics reports and status polling that produce no new information. For GPU savings, compare a still 3D backdrop with today's continuous presentation. For Fly, time the handoff itself, including the work before the loading bar appears.

| Order | Developer task | Evidence and intended result |
| --- | --- | --- |
| 1 | [Statistics, Hangar and Settings](#work-that-can-wait-for-a-visible-screen) | The reducer can supply the card values without copying records. A hidden tab still triggers configuration reads. |
| 2 | [Home preparation](#keep-useful-preparation-and-stop-repeated-work) and [preview quality](#preserve-the-aircraft-preview) | Keep exact launch reuse. Fix the reproduced loss of the resolution gain check. |
| 3 | [Flight handoff](#where-the-transition-can-block) | Instrument the scenery audio join, native backend setup and collision data before selecting a fix. |
| 4 | [Pause and nested screens](#pause-and-nested-screens) | Suppress hidden presentation work while preserving controller, warning and recording behavior. |
| 5 | [Rendering and memory experiments](#preserve-the-aircraft-preview) | Test one change at a time on integrated graphics and a discrete GPU. Reject changes that transfer stalls to Fly, first use or return. |

**Three results worth reproducing on the pinned engine**

- The two card queries returned the same displayed values for 1,000 synthetic flights with 1,500 fewer copied history rows.
- An interrupted resolution trial settled at 85% instead of the control’s 100%. The same error at the next step left 70% instead of 85%.
- Removing a newly started scenery player took a median 370 ms with a cold worker and 0.021 ms when explicitly drained. Whether the worker is still busy on a real Fly click remains open.

[Isolated checks and reproduction](#isolated-checks-and-reproduction) describe the controls and limits. Code links establish reachable work. No full-game, native backend or target-GPU performance run was made for this revision. [The validation plan](#verification-and-release-decisions) separates CPU, GPU, memory and transition costs.

[Twenty follow-up investigations](2026-12-10-menu-source-studies.md) connect the code to engine sources, community reports and technical guides. They include a Workshop reveal test, a Hangar search comparison and a radio input check.

## What is already stopped

- [Startup](../../../app/ui/startup.gd#L118-L135) draws the brand before starting its dedicated scene loader. [The handoff](../../../app/ui/startup.gd#L350-L379) stages first Home. [AppRoot](../../../app/app_root.gd#L760-L835) overlaps the selected model request with world construction, draws 3D once, then installs the menu. The first interactive frame still depends on both builds.
- [HomeScene](../../../app/ui/home_scene.gd#L139-L212) builds a real field, camera and aircraft with a [fixed clock](../../../app/ui/home_scene.gd#L1-L36). There is no running flight behind ordinary Home. [The Home control](../../../app/ui/home.gd#L1723-L1729) stops processing after layout settles. [The resource broker](../../../app/ui/home_preview_resources.gd#L108-L140) stops polling when idle.
- [The screen stack](../../../app/ui/screen_stack.gd#L48-L98) hides the previous [navigation surface](../../../app/ui/screen.gd#L115-L129) and holds a flight under blocking menus. [FlightSession](../../../app/sim/flight_session.gd#L3243-L3249) returns before integration under a hold and still checks a connected external controller. Keep the [240 Hz simulation setting](../../../app/project.godot#L50-L68), release masking and disconnect handling.
- [End flight](../../../app/app_root.gd#L5169-L5189) detaches the flight from the tree. [Disk-backed resources](../../../app/render/world/world_resource_hold.gd#L1-L52) stay referenced during Home reconstruction, then [the hold clears](../../../app/app_root.gd#L839-L845). Treat this as deliberate reuse when interpreting memory.

## Work that can wait for a visible screen

### 1. Give the two Home cards totals only

[AppRoot injects the service and selects the aircraft](../../../app/app_root.gd#L898-L920) after `Home.new()`. The earlier constructor refresh has no service yet. [Selection](../../../app/ui/home.gd#L1761-L1787) and [translation](../../../app/ui/home.gd#L2207-L2213) can each trigger [two lifetime queries](../../../app/ui/home.gd#L1734-L1753), even when Practice is hidden. This cost occurs on refresh.

[Service.query](../../../app/statistics/service.gd#L643-L682) deep-copies its cached result on every hit. On a miss, [the reducer](../../../app/statistics/reducer.gd#L9-L87) also validates the ledger and duplicates each matching non-gap record. Use the existing `summary(id, "lifetime")` for these labels. Skip unsupported vehicles before asking. Refresh the pilot total when Practice becomes visible or its data changes. Summary misses still validate and scan the ledger.

Two correctness checks belong in the same change. Select a car after an airplane and switch EN → ES. The no-argument refresh defaults to the remembered aircraft, so use `selected_id()` and keep Aircraft statistics disabled. Delete history and go Back. [Back pops the screen](../../../app/app_root.gd#L4372-L4380), while [the service signals changes](../../../app/statistics/service.gd#L731-L769). Mark affected cards dirty and repaint on reveal. Verify both cases with the real shell.

### 2. Make Statistics pagination limit data work

[Opening the screen or refreshing a filter](../../../app/ui/statistics_screen.gd#L364-L418) requests history even when collapsed. [Ordering](../../../app/ui/statistics_screen.gd#L967-L983) copies the entire array and sorts sequenced rows. [Rendering](../../../app/ui/statistics_screen.gd#L549-L595) limits widgets to 50 rows but retains another full deep copy. Split summary metadata from a revision-scoped page query. Materialize detail on expansion, with stable record IDs and a deterministic order. Preserve [empty versus unavailable history](../../../app/ui/statistics_screen.gd#L448-L502), coverage, pending saves, deletions, focus, expanded rows and alias matching. A bare substitution of `summary()` here would lose metadata.

[Persistent initialization](../../../app/app_root.gd#L527-L536) also precedes first Home. Time [store open](../../../app/statistics/store.gd#L47-L81), [copy and recovery](../../../app/statistics/service.gd#L57-L104) separately with empty, large and interrupted profiles. Only stage this work if it delays startup. Allow an explicit loading state, preserve writer exclusivity and deletion fences, finish recovery before recording, and drain on Quit. Keep [pending writes and retries](../../../app/statistics/service.gd#L559-L574) active.

### 3. Stop rebuilding the Hangar list for one selection

An accepted click on a ready Hangar takes three direct passes over the roster. [The request](../../../app/ui/home.gd#L1097-L1122) paints optimistically, [AppRoot](../../../app/app_root.gd#L1292-L1325) applies it, [selection](../../../app/ui/home.gd#L1811-L1842) refreshes and [the general text update](../../../app/ui/home.gd#L2430-L2447) refreshes again. Flight arrows skip the first pass. [Each loop](../../../app/ui/home.gd#L1166-L1177) rewrites names, status and tooltips. Build stable text per roster and locale, update only old/new selection plus detail and launch caption. Check filtering, keyboard focus, rejection and A → B → A.

Time the synchronous preference writes on [aircraft](../../../app/app_root.gd#L1292-L1325), [paint](../../../app/app_root.gd#L1352-L1389) and [successful Fly](../../../app/app_root.gd#L1883-L1899). [Saving](../../../app/app_state/preferences_file.gd#L155-L218) verifies temporary and published data. Skip only a proven unchanged durable payload with no pending retry, recovery or [retained aircraft commit](../../../app/app_state/preferences.gd#L421-L426). Keep the error visible and preserve locking, verified publication and backup recovery.

### 4. Separate graphics diagnostics from the display watchdog

[Settings runs even while paused](../../../app/ui/settings_screen.gd#L191-L233). Every 0.5 s it repaints Reflex options and [builds a graphics report](../../../app/ui/settings_screen.gd#L1235-L1283) even on Sound. [The report](../../../app/render/auto_graphics_report.gd#L36-L99) queries memory, adapter and display, [loads renderer preferences](../../../app/app_state/renderer_preference.gd#L36-L42) and can [read calibration](../../../app/render/auto_calibration.gd#L347-L357). `runtime(false)` omits driver info. The player summary does not consume the saved renderer mode.

Keep the 15 s wall-clock rollback, draw acknowledgement and failure detection active. Update the [visible summary and expanded Details](../../../app/ui/settings_screen.gd#L494-L520) separately. Cache automatic recommendations until monitor, renderer, output, calibration, locale or settings change. Refresh on reveal, share one Reflex observation per update. Require zero periodic graphics-report calls during 30 s on Sound, correct status after returning and unchanged timeout behavior.

### 5. Delay rarely opened UI work

[AppRoot's declarations](../../../app/app_root.gd#L12-L117) contain 101 distinct top-level `.gd` preloads, 38 under `res://ui/`. This counts script dependencies. It says nothing about the number of live screens. Trace exclusive load time before moving a rarely used dialog behind a factory. [Workshop](../../../app/app_root.gd#L3844-L3855) and Statistics already load on demand. Compare cold Home plus first open, and check exported dependencies.

[Controls](../../../app/ui/controller_setup.gd#L1578-L1593) builds [keyboard alternatives](../../../app/ui/controller_setup.gd#L4946-L4971) before selecting Devices. Prototype creating these per section on first use. Preserve [existing visible-only axis previews](../../../app/ui/controller_setup.gd#L2163-L2193), capture, accessibility, audio bindings, hot-plug and focus restoration. [Controller refresh](../../../app/input/controller_service.gd#L50-L86) already skips storage locking in common cases.

## Keep useful preparation and stop repeated work

### 6. Let settled preparation sleep

[Rendered defaults](../../../app/app_root.gd#L185-L193) are `scene_trim` and 350 ms. [Admission](../../../app/app_root.gd#L600-L626) requires Home on top, an eligible airplane, no active flight or activity, and other route guards. [Preparation](../../../app/ui/home_flight_preparation.gd#L38-L116) waits for a Home draw, stable intent and settled preview before starting work. It pauses preview admissions for the common scene. The [temporary session](../../../app/sim/flight_session.gd#L915-L951) constructs a request, then is freed before numeric work starts. [Exact matching](../../../app/sim/launch_trim_cache.gd#L161-L196) allows Fly to take ownership.

| Repetition | Proposed change | Required check |
| --- | --- | --- |
| [The shell tick](../../../app/app_root.gd#L540-L554) still builds a [preparation snapshot](../../../app/ui/home_flight_preparation.gd#L141-L145) and cache stats while the owner exists, including during flight. [The poll wrapper](../../../app/sim/flight_session.gd#L936-L951) builds stats again when trim is owned. | Keep small counters. Materialize the detailed view on request or state change, including the final drain. | Preserve the probe's before/after snapshots and exact starts, hits, discards and adoptions. |
| [A completed private job](../../../app/ui/home_flight_preparation.gd#L157-L182) can stay active until adoption or abandonment. [The cache](../../../app/sim/launch_trim_cache.gd#L240-L285) reports completion separately from ownership. | Stop polling completed, unchanged menu work only after adding a wake path for adoption, invalidation, replacement, cancellation, owner loss and Quit. | One matching solve, no lost wakeups or stuck drains, rapid A → B → A, completed A → B, cancel and retry. |
| [Catalog lookups](../../../app/app_state/aircraft_catalog.gd#L342-L355) recur each eligible frame. Ideal battery mode goes through [a rebuilt ID array](../../../app/app_state/aircraft_catalog.gd#L187-L200). [Keeping the scene recent](../../../app/ui/home_preview_resources.gd#L71-L76) rewrites recency on each hit. | Resolve eligibility and data path on selection, battery, setup and route changes. Refresh scene recency when the broker changes. Suppress new speculation while minimized or unfocused. | Keep two resource slots, last-selection priority, fallback on miss and active worker drainage. Never block an immediate Fly on the debounce. |

[Workshop](../../../app/app_root.gd#L3827-L3846) and [Natural Random](../../../app/app_root.gd#L3175-L3189) can wait for a drain before opening. Acknowledge the action before waiting. Measure blocked preview time, interrupted intent and useful adoptions before changing the debounce. The [historical five-second dwell comparison](../../plans/home-to-flight-loading.md#selected-preparation-while-home-is-visible) is a reason to keep a prefetch control arm.

## Preserve the aircraft preview

### 7. Finish the resolution test before accepting its result

[HomeRenderBudget](../../../app/render/home_render_budget.gd#L71-L144) tests a lower scale after two slow windows and requires at least 5% improvement. Covering Home or losing focus restores the player's scale. [Uncover](../../../app/render/home_render_budget.gd#L154-L169) can reapply an unverified step while clearing `_judging`. This lets a CPU-bound visit settle below its original quality.

The [expanded ownership experiment](2026-12-10-external-review.md#resolution-experiment) also requires rebasing after external writes. In the unchanged-setting branch, move back one step if `_judging` was true before reapplying the kept step. Restart sampling. Preserve a proven step, [other writers and mode exclusions](../../../app/render/home_render_budget.gd#L203-L234). The isolated tests below cover both steps. Also interrupt the test with a same-value policy replacement and a monitor change.

### 8. Separate the cost of building the field from drawing it

- For **construction**, Home uses [the shared staged builder](../../../app/ui/home_scene.gd#L141-L158). Club can construct [trees, cues, scenery and lake](../../../app/render/field.gd#L231-L322), [grass, distant geometry, projected shadows and skyline inputs](../../../app/render/field.gd#L333-L402). Trace these stages individually. Test an explicit Home-only build profile that first omits proven unused observer data and out-of-view decoration. Keep the selected aircraft, ground contact, runway, sky, silhouettes, shadows, reflections and lighting. Validate the actual crop at multiple aspect ratios before omitting geometry. Never pass this reduced profile to flight.
- For **steady drawing**, a still scene with a current camera can still consume GPU time. [Covering Home restores its base scale](../../../app/render/home_render_budget.gd#L78-L95), so a dimmed backdrop may cost more than a downscaled foreground. Count actual 3D submissions underneath Help and Statistics. First try a temporary idle frame cap below the player's ceiling, only on settled Home. Restore the [player's current cap](../../../app/app_root.gd#L2322-L2326), including 0 for unlimited, on input, redraw, Settings, loading or exit. Exclude capped samples from [adaptive decisions](../../../app/render/home_render_budget.gd#L254-L261) and uncapped FPS comparisons. Measure work per second, energy and first-input latency on wake.
- **If GPU-bound**, test a single retained GPU texture of the 3D layer, keeping UI, focus, animation and pointer feedback live at display resolution. Suspend the original 3D pass while presenting it. Avoid CPU readback. Refresh after model, livery, camera, landscape, sky, shadow, streaming, viewport or render-policy changes. Use live presentation for graphics trials. Restore the viewport before flight and on rollback. One 1920×1080 RGBA8 image alone costs about 7.9 MiB, before depth, multisampling and intermediate targets. Reject double rendering, stale frames or pressure on shared memory.

### 9. Account for the model kept through flight

[Home retains three local previews](../../../app/ui/home_scene.gd#L45-L60). [A hidden, disabled shelf](../../../app/ui/home_scene.gd#L364-L428) can keep one shown model through a flight, distinct from [two resource references](../../../app/ui/home_preview_resources.gd#L1-L17). A different key can leave the parked model resident. These limits count entries. Unique bytes depend on sharing. Measure memory before Fly, during candidate overlap, after disposal and on return. Compare parking on/off for a heavy aircraft. Evict under demonstrated pressure only if return latency stays acceptable. Keep the scene required for failed-launch recovery until commit.

### 10. Reuse night lighting measurements earlier

On an uncached livery, [the async preview](../../../app/ui/home_scene.gd#L572-L618) can snapshot geometry and launch layout work before [the presentation path](../../../app/ui/home_scene.gd#L295-L338) finds an equivalent layout. Check the existing manifest, pose and landing-anchor-presence key after final pose and before snapshot. Reuse only nonempty exact measurements, create independent light nodes and reject obsolete generations. Extend [the Corsair test](../../../app/tests/test_ui_home_preview_cache.gd#L80-L146) through `request_aircraft`. Count zero extra jobs on a verified hit and force misses on changed geometry or pose.

### 11. Delay hidden Workshop model construction

[Compact editing hides the aircraft column](../../../app/ui/workshop.gd#L642-L674), but [selection](../../../app/ui/workshop.gd#L1109-L1130) can still [build, measure and configure smoke](../../../app/ui/workshop_preview.gd#L165-L207). Coalesce hidden visual changes and build the latest selection on reveal. [Lighting validation](../../../app/ui/workshop.gd#L2970-L2988) may need the model sooner. Resolve that dependency before allowing Save or Test Fly. Preserve camera and undo state. [The isolated viewport](../../../app/ui/workshop_preview.gd#L133-L160) already requests a single draw and stops hidden playback.

## Where the transition can block

[Windows trials on 28 November](../loading-screen-responsiveness/2026-11-28-windows-loading.md#windows-candidate-comparison) used an RTX 3090, native physics, Compatibility and normal audio. The 1080p candidate reached ready in 4.050 s on first entry and 2.483 / 2.503 s on repeats. The largest callback gap overlapped Checking flight on first entry (977.8 ms) and Preparing contacts on repeats (360.4 / 361.2 ms). These older runs had foreground and teardown limitations. Each interval can include several functions. Current costs need new measurements.

### 12. Measure from input through control

[The Fly handler](../../../app/ui/home.gd#L2603-L2624) checks admission. [AppRoot](../../../app/app_root.gd#L1571-L1699) copies preferences and validates choices before starting `accepted_usec`. [Feedback](../../../app/app_root.gd#L2029-L2052) is timed from that later origin. Add a monotonic input stamp before admission. Report input → accepted → first loading draw → validated candidate → first unobscured draw → first accepted control separately. The [probe already measures button dispatch to feedback](../../../research/performance/loading_probe.gd#L125-L179). Use that as a control for the input path. A post-draw callback alone cannot prove screen presentation. Track denial, cancel and focus loss independently.

The selected asset [is requested before and again after feedback](../../../app/app_root.gd#L1693-L1714). [The second call resets completion flags](../../../app/app_root.gd#L2055-L2066), but [the broker](../../../app/ui/home_preview_resources.gd#L48-L68) can immediately hit or rebind active work. Count actual threaded starts before changing this. If an early failure triggers redundant retry, retain a generation-scoped terminal outcome. Keep explicit retry, latest intent and cancellation semantics.

### 13. Test the scenery sound join at Home removal

[Club scenery audio defaults on](../../../app/scenery/scenery.gd#L65-L81). With applicable scenery, [the builder adds a player](../../../app/scenery/scenery.gd#L924-L926) that synthesizes a [24-second loop](../../../app/scenery/ambience.gd#L9-L19) on a worker and caches one result. [Exit waits for that task](../../../app/scenery/ambience_player.gd#L23-L62). [Detaching Home](../../../app/app_root.gd#L1698-L1705) can therefore wait on the main thread if the worker is still busy. This is a conditional risk. The worker may already be done by the first possible click.

Record task start, pending status, join duration and removal time on immediate Fly and landscape replacement. If the wait recurs, let a longer-lived owner finish one job per seed and honor cancellation by dropping the obsolete consumer. Keep playback local to each scene and join on controlled shutdown. Also count [lake autoplay](../../../app/render/lake/water_effects.gd#L316-L332) before [flight sound takes over](../../../app/main.gd#L1312-L1334). Respect ambience settings. Keep menu feedback audible.

### 14. Split Checking flight into waiting and finalization

[Main already overlaps setup with world construction](../../../app/main.gd#L975-L1044). `finish_setup_usec` includes elapsed waits. Split [conflicting reservation, pending solve and result placement](../../../app/sim/flight_session.gd#L1618-L1662) from final validation, initial reset and backend admission. Compare zero dwell and prepared launches with the same accepted setup. If a worker is pending, investigate reuse and contention. If finalization dominates, time its individual synchronous calls. Preserve exact keys, fuel and weather order, cancellation and validation.

### 15. Find repeated native setup inside Preparing contacts

[The stage](../../../app/main.gd#L1103-L1186) includes field, lake, RC circuit, obstacles, failure setup, trim practice and weather. Two distinct mechanisms deserve separate timers.

1. [Field, lake and track setters](../../../app/sim/flight_session.gd#L2067-L2148) each request a backend refresh. With native requested, a live simulation object and no active reset transaction, [refresh can tear down and prepare the stage again](../../../app/sim/flight_session.gd#L795-L844). Automatic macOS has additional guards. An enabled circuit can refuse native. Count requests, actual prepare/install calls, reasons and time separately. If repeated successful preparation dominates, test batching **only inside detached initial setup**. Prove no intermediate consumer needs the binding. Preserve setter errors, fallback identity, validation, rollback, replay and live reset behavior.
2. [Club builds its inventory](../../../app/scenery/collision_setup.gd#L10-L25) before [checking the collision cache](../../../app/scenery/collision_world.gd#L73-L130). A hit still needs snapshots, key generation and decode. [Main retains a camera view](../../../app/main.gd#L1135-L1149) and [the session deep-copies nonempty worlds](../../../app/sim/flight_session.gd#L2243-L2271). Record cache deltas, key bytes, proxies, decode, copy and freeze times. Consider a smaller read-only camera representation only if copy cost dominates. Preserve independent simulation state, including mutable packed arrays.

### 16. Attribute sound, commit and return separately

[Preparing sound](../../../app/main.gd#L1312-L1350) includes scenery damage and crash setup. Use the [existing opt-in timestamps](../../plans/loading-screen-responsiveness.md#implemented-presentation-and-instrumentation) with timings-off controls. Split warmup from other crash work before deferring anything. Exercise the first crash, smoke, throttle and water contact after loading. Keep [candidate rejection and Home restoration](../../../app/app_root.gd#L1824-L1879), [the held draw and controller handoff](../../../app/app_root.gd#L1902-L1940). On return, time [synchronous resource collection and detachment](../../../app/app_root.gd#L5177-L5188). Trace deferred destruction after `queue_free()` relative to [the first Home loading draw](../../../app/app_root.gd#L738-L753) and the subsequent rebuild.

## Pause and nested screens

Use the explicit menu hold plus visibility and change signals. A generic `sim.paused` test would also affect loading, inspection and recovery.

| Task | Work to avoid | Behavior to retain |
| --- | --- | --- |
| 17. HUD and log | [Main](../../../app/main.gd#L1648-L1653) builds stick data before [the transmitter visibility guard](../../../app/render/overlays/overlay_manager.gd#L584-L586). Check visibility first. Reuse unchanged physics fields from [the roughly 10 Hz snapshot](../../../app/render/overlays/overlay_manager.gd#L599-L647). Skip [hidden log text](../../../app/main.gd#L1541-L1542). | [Aggregates and warning transitions](../../../app/render/overlays/overlay_manager.gd#L429-L443), Pause summary, live alerts, actual recording, immediate refresh on change and reveal. |
| 18. Covered Pause | [Pause updates status every 0.1 s](../../../app/ui/pause_menu.gd#L533-L547) under another screen. Gate only widget updates on `_menu_active()`. | Keep attention timing, reconnection and Continue eligibility. Repaint before restoring focus. |
| 19. World and magnifier | [World and pose work](../../../app/main.gd#L1562-L1608) can repeat on a frozen tick. [An active pilot inset](../../../app/main.gd#L3812-L3819) requests [continuous rendering](../../../app/render/camera/magnifier.gd#L212-L216). Try retaining the last inset frame first, then profile unchanged visual updates. | Invalidate on camera, effect, lighting, settings, model or viewport change. Restore before Continue. Check on, off and auto. |
| 20. Audio | [FlightAudio builds a snapshot](../../../app/audio/flight_audio.gd#L546-L576) before paused contact gating. Reuse stable source data after fade completion. | [Native and reference mixing](../../../app/audio/soundscape.gd#L390-L426), listener changes, settings audition, rewind, bus teardown and pop-free resume. |
| 21. Opt-in telemetry | [Observation](../../../app/telemetry/telemetry_service.gd#L369-L391) constructs [context](../../../app/app_root.gd#L3520-L3585) before rejecting menu-over-flight samples. Cache property availability per concrete owner instead of repeated [property-list scans](../../../app/app_root.gd#L5653-L5657). | [Opt-out disables processing](../../../app/telemetry/telemetry_service.gd#L225-L239). Keep consent, reset and activity boundaries, focused Home sampling, queue expiry and graphics changes. |

## Isolated checks and reproduction

Linux x86-64 (reported Xeon Platinum 8573C), Godot `4.7.2.stable.official.ed1daf0bf`, headless, Dummy audio, minimal project with the referenced scripts copied from the audited commit, [checked runner](../../../tools/godot/run_checked.py). The [project pin](../../../app/get-godot.sh#L4-L12) is 4.8-beta2. Repeat on that engine before adopting changes. The checks establish specific code behavior only.

| Check | Reproduction | Observed |
| --- | --- | --- |
| Card data | Create a [valid ledger](../../../app/statistics/schema.gd#L26-L65) with one closed session, two alternating aircraft, completed takeoffs of 12 s each, one full stop, sequential IDs and no metadata. Call `Reducer.query(data, id, "lifetime", "", include_history)` for one aircraft and all aircraft. Serialize the pair with `var_to_bytes`. | With 0 / 100 / 1,000 flights, history-on pairs used 2,588 / 106,468 / 1,040,668 bytes. History-off pairs used 2,588 / 2,668 / 2,668 bytes. At 1,000 flights the pair contained 1,500 versus zero copied rows. Availability, seconds, completed, crashes, best streak and history count agreed. This measures serialized reducer output, excluding service metadata, heap use and execution time. |
| Trim ownership | Drive [the production preparation node](../../../app/ui/home_flight_preparation.gd#L70-L116) with a fake idle broker, explicit drawn seam, trim-only mode, zero delay and one unchanging intent. Return pending once and report active plus complete each process call. | 600 manual tick/process pairs produced one start, 600 polls and one completion. Reporting inactive then drained it. This isolates scheduling with synthetic callbacks. |
| Interrupted resolution decision | Use [the budget fixture](../../../app/tests/test_home_render_budget.gd#L37-L57), bilinear, base 1.0, target 120 Hz. Call `window(budget, 16.7)`. Cover for one `drive` frame, uncover for one, then run two more identical windows. Repeat with focus loss and a no-interruption control. | The control settled at 1.0. Both interruptions restored 1.0 briefly, reapplied 0.85 with judging off, reached 0.70, then settled at 0.85. In a disposable copy, decrementing `_step` when `_judging` inside the same-setting branch before reapplication restored both final values to 1.0. The existing 36/36 checks passed before and after. |
| Interrupted second step | Drive 20.0 and 15.0 ms windows before interrupting at 0.70. Use the same cover and focus cases, then two 14.9 ms windows. | The control retained the proven 0.85. Both interruptions left the original code at 0.70. The disposable change restored 0.85 in both cases. |
| Scenery worker | In each of five fresh processes add `Ambience.player()` to the tree, then time only `remove_child` with `Time.get_ticks_usec()` immediately. Free and repeat with the same seed. In separate fresh processes repeat after a 100 ms timer, or wait until the player reports `_task < 0` after processing. | Median immediate cold removal **370.0 ms** (308.1–401.9), same-seed repeat **5.2 ms**, 100 ms delay **270.8 ms** (five pending jobs), completed-worker control **0.021 ms**. All measured removals left the task joined. The completed control allowed 350 ms for audio teardown after free. This deliberately exposes a race window and does not estimate normal Fly latency. |

An exploratory fixed 500 ms audio delay was unreliable. One job remained pending and four exits warned of leaked objects. The completed-worker control above waited for completion and teardown instead and passed five runs with warnings treated as errors. No conclusion about full-game leaks follows.

## Verification and release decisions

1. **Reproduce with the right defaults.** [The loading probe](../../../research/performance/loading_probe.gd#L24-L62) defaults to prefetch off, directly [instantiates AppRoot with private preferences](../../../research/performance/loading_probe.gd#L87-L109) and [emits the button signal](../../../research/performance/loading_probe.gd#L115-L173). Use `--prefetch=scene_trim --prefetch-delay-ms=350 --dwell-ms=0 --start=runway --input=keyboard` with a fresh `--output=<path>`, then repeat with 500 and 5,000 ms dwell. Compare `off`, `scene` and `trim` separately. Measure branded startup, actual input, persisted histories and first usable controls in a separate normal rendered launch. Verify actual backend, audio driver, renderer, drawable and internal resolution.
2. **Measure before optimizing.** Start at 1920×1080 on an Intel iGPU and RTX 3090. Include M1 at its native Retina target. Alternate baseline and one candidate for five or more fresh-process pairs and five warm repeats. Record cache conditions and observer-off controls. For 30 s each, sample settled Home, covered Home, Sound, Graphics Details, Pause and Pause → Settings. Log CPU ms/s, GPU time and 3D draws/s, allocations, RSS, VRAM or unified memory, file reads, job counts and input-to-visible-response p50/p95/max. Separate minimized and unfocused runs. Measure a heavy jet, Stik, another propulsion family, Club and Green Paradise, runway where supported and airborne, day and night.
3. **Reject displaced costs.** Follow the [loading gates](../../plans/home-to-flight-loading.md#acceptance-and-stop-conditions). Targets are Home ≤5 s cold / ≤3 s warm, Fly ≤2 s, feedback ≤100 ms, loading frame p95 ≤33 ms and no unexplained main-thread slice above 100 ms. Record dwell plus readiness, blocked preview time, worst frame and counts over 33/50/100 ms. Reject gains within noise, degraded preview detail, late audio, first-use hitches, extra solves or growth over 20 warm transitions. Keep the separate 50-cycle/30-minute soak.
4. **Check failure paths.** Exercise double activation, pending preview, rapid selection, focus loss, controller removal, display rollback, invalid assets, Cancel, Quit, Restart, End flight and return to Workshop. Verify EN/ES, keyboard and radio focus, reduced motion, unmodified simulation checkpoints and replay. Smoke-test helicopter, multirotor, car, airship, Workshop trial and Natural Random independently.

Start regression work with [Home](../../../app/tests/test_ui_home.gd), [Statistics](../../../app/tests/test_ui_statistics.gd), [deletion](../../../app/tests/test_statistics_delete_ui.gd), [Settings](../../../app/tests/test_settings_ui.gd), [preparation](../../../app/tests/test_home_flight_preparation.gd), [loading](../../../app/tests/test_flight_loading.gd), [Pause](../../../app/tests/test_ui_pause.gd), [magnifier](../../../app/tests/test_camera_magnifier.gd) and [telemetry](../../../app/tests/test_telemetry_app.gd). These are suggested coverage for implementation. Only the isolated checks above ran for this report.
