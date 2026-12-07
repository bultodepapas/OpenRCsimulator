# Low-end performance: source audit and optimization order

**7 December 2026 · VQ-07h-A2-R1 / PT1h-R15 / NK-10**

## Assessment

OpenRC has several distinct performance problems to investigate. The strongest
retained low-end GPU evidence points to pixel cost, anti-aliasing and renderer
choice. The most actionable code candidates are recurring statistics-checkpoint work,
empty accident-ledger observations at the accepted-tick rate, incomplete
aircraft-detail coverage, analytic cloud shading and optional reference-physics
companions. Lowering resolution can help a pixel-bound flight; it cannot remove
a main-thread checkpoint or the required simulation/observer work.

The useful development direction is to make existing low settings effective and
observable, remove redundant presentation/observer work, and add a few targeted
visual controls. Preserve the 240 Hz float64 simulation, accepted contact events,
replay and rollback contracts. A broad engine rewrite or indiscriminate
multithreading is not supported by the evidence in this review.

This branch delivers **analysis and reproducible source evidence**. Runtime
optimizations below are implementation candidates. No current-build FPS gain,
GPU capture, physical-device acceptance or completed gameplay fix is claimed.

### Source and evidence identity

| Item | Identity and scope |
| --- | --- |
| Development baseline | `main` at `1c7bcdd9189acf895a98c269478e1ab80282eddd`, observed on 7 December; committed 4 December |
| Published release | GitHub latest release `v4.0.2`, published 30 November; annotated tag resolves to `d2203ae6201db9bfaed8649d77181bb6d54869f0` |
| Audit branch | `audit/low-end-performance-2026-12-07`, based on the development baseline |
| Engine contract | Official Godot 4.8-beta2, GDScript plus qualified native extensions; see [architecture](../../STACK.md) and [engine fetcher](../../../app/get-godot.sh) |
| New verification | Source tracing, release/main blob comparison, source-string/order witnesses, arithmetic and documentation checks |
| Execution environment | No `/dev/dri`, no configured test-pool file, and only Godot 4.7.2 locally. No engine or target-hardware test was run |
| Historical results | Quoted below with their build, device, workload and virtual/shared-host limits; raw host records were not remeasured |

Release identity comes from the [release](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/v4.0.2)
and its [tag object](https://api.github.com/repos/bultodepapas/OpenRCsimulator/git/tags/103f4e12a811c6ed419cf443ef1744f28bf3e91f).
All source line numbers below refer to the development baseline. The
[source inventory and reproducer](../../../research/performance/low-end-audit-2026-12-07/README.md)
record file identities and release equality. Three read-only specialist reviews
covered rendering, simulation, and runtime observers; the lead checked the
material paths, consolidated findings and retained applicability limits.

**Evidence labels:** a code fact establishes that work occurs under its stated
conditions; a historical measurement establishes only its recorded workload;
an optimization hypothesis needs a matched target-device comparison. Priority
below is the order to investigate, not a measured percentage of total cost.

## Runtime model and why low FPS can affect flight speed

The [project configuration](../../../app/project.godot) at lines 50–59 sets
240 physics ticks per second and at most 12 catch-up ticks per rendered frame.
At real time, 60 FPS requires four ticks per frame, 30 FPS eight, and 20 FPS
twelve. Below a sustained 20 FPS, that configured catch-up capacity cannot
deliver 240 ticks per wall second. This is a derived limit, not a benchmark or a
guarantee that any machine can sustain 20 FPS. Godot documents this relationship
in [Engine.max_physics_steps_per_frame](https://docs.godotengine.org/en/stable/classes/class_engine.html#class-engine-property-max-physics-steps-per-frame).

```mermaid
flowchart TD
    A["240 Hz accepted simulation"] --> B["Session contact publication"]
    A --> C["Rollback state and tick signal"]
    B --> D["Incident ledger and statistics"]
    C --> E["Optional companions and recording"]
    C --> F["Audio and presentation observations"]
    F --> G["Rendered frame and GPU passes"]
    D --> H["Periodic statistics checkpoint"]
```

The diagram groups responsibilities, not exact signal order. Actual boundaries
are [Simulation._commit_step](../../../app/sim/simulation.gd), lines 717–734;
[FlightSession._on_sim_stepped](../../../app/sim/flight_session.gd), 2631–2672;
and [AppRoot](../../../app/app_root.gd), 1904 and 4350–4366. Rendering and GPU work
may overlap CPU execution; component timing values should not simply be added.

## What retained hardware evidence already tells us

The [4 December study](../god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md)
used native physics and 1920×1080 output. UHD 630 source was `45ed897d5` and
RTX 3060 Ti source `ea6a73c02`; both used a virtual Weston/Xwayland output and
shared GPUs. The UHD surveillance workload occupied 19–33% GPU utilization.
These are useful directional results, not today's isolated physical-display
benchmark or a universal low-end prediction.

| Historical UHD 630 comparison | Recorded result | Consequence for this audit |
| --- | --- | --- |
| Two fixed-75% Stik tours | Mean 34.6 / 39.7 FPS; p95 39.2 / 36.6 ms | Run variation is substantial; compare multiple paired runs |
| Raise render scale to 100% | About +7.1 ms mean frame cost | Pixel work deserves first attention on this device |
| Lower scale to 67% | About −2.4 to −3.1 ms | Existing adaptation has a plausible benefit; inspect readability |
| Enable 2× MSAA | About +3.6 ms | Keep AA independent of scene detail |
| Switch to Mobile / Forward+ at 75% | About +5.5 / +17 ms | A newer renderer is not automatically faster on this GPU |
| Ground Full | About zero in that flight; about +8 ms in Home | Measure each view; Home cost cannot be assigned to all flight |
| 30 FPS application cap | p95 remained 37.6–39.3 ms; roughly half frames exceeded 33.3 ms | A cap reduced load but did not fix pacing in that test |

That report also records roughly 31 ms late-process hitches at multiples of
5.04 seconds on the RTX 3060 Ti, across quality and resolution changes. LE-08
below identifies a matching source cadence, while leaving causation open.
The tour's Compatibility route used fixed scale, whereas an actual lightweight
flight could adapt to 67%; those workloads must not be called identical.

## Findings and concrete changes

### LE-01 · The lightweight recommendation is not the same as applied settings

**Code fact; release and main.** [AutoGraphicsPolicy](../../../app/render/auto_graphics_policy.gd),
41–54 and 214–248, already supplies Simple ground/trees, no MSAA, projected
shadows, reduced lighting and disabled lens effects for recognized lightweight
hardware outside the Retina route. [AppRoot](../../../app/app_root.gd), 447–485, applies the whole bundle
on a fresh production profile. Existing lightweight profiles skip the automatic
bundle update; kept Restore offers the recommendation. This preserves player
choices, but an upgrading user can retain costly settings and reasonably expect
Automatic or Low to have solved the problem.

Scene detail is only one axis. Unknown/family-only adapters fall back to Low and
basic settings but do not necessarily receive the identified-lightweight
ground/tree/scale bundle. The [display store](../../../app/app_state/display_preferences.gd),
14–18, 42–106 and 198–228, persists separate keys and limited automatic ownership.

**Action:** expose a reviewable low-end recommendation showing saved request,
effective renderer, ground/tree detail, actual scale and reason. Reuse the
existing Keep/Revert transaction and preserve manual choices. Test fresh,
upgraded, unknown-GPU and same-value-manual profiles. A settings repair is
complete only when the effective consumers reflect the chosen bundle.

### LE-02 · Pixel cost is a demonstrated priority on the recorded UHD workload

**Historical measurement plus code mechanism.** Full ground uses two anti-tiling
texture-gradient samples, macro/dry noise and conditional terrain, parcel and
turf work. Simple returns a single base texture sample before the anti-tiling
and macro work; the main shader also gates relief, parcel and turf detail.
See [grass_surface.gdshaderinc](../../../app/render/grass_surface.gdshaderinc),
31–84, and [ground.gdshader](../../../app/render/ground.gdshader), 264–327.
Simple retains runway/surface logic and visual cues; it is not flat color.

At a fixed output, 75% scale means 56.25% of the nominal pixel area and 67%
means 44.89%, before per-axis rounding and passes that retain another size.
These area ratios are not FPS predictions. Shared-memory GPUs also pay texture,
AA and attachment bandwidth. Godot's [GPU optimization guide](https://docs.godotengine.org/en/stable/tutorials/performance/gpu_optimization.html)
explains the distinction between pixel cost, submission cost and CPU limits.

**Action:** start a controlled UHD comparison at 1080p output, Compatibility,
Simple ground and MSAA Off. Compare fixed 100/75/67% independently, then the
supported adaptive route. Preserve output, camera, physical world and native
physics identity. Rank Home, approach and airborne views separately; retain
aircraft edge and attitude readability at distance.

### LE-03 · Cloud shading retains analytic work without a low visual tier

**Code fact; current impact unmeasured.** [Sky](../../../app/render/sky.gdshader),
199–301, evaluates analytic cloud density across visible sky pixels. The
[shared field](../../../app/render/cloud_field.gdshaderinc), 39–54 and 64–78,
uses five noise octaves; layered appearance supports up to eight active decks,
subject to its visibility/coverage guards. Eligible cloudy pixels can add three
relief samples through [cloud_relief](../../../app/render/cloud_relief.gdshaderinc),
5–15. This is conditional work, not eight layers on every sky pixel.

The [seed-tile cache](../../../app/render/cloud_shadow_map.gd), 1–16, 33–45,
68–70 and 121–125, already accelerates ground shadows and parts of relief.
It does not replace the analytic sky silhouette. A tile may remain needed by
sky relief when ground cloud shadows are off.

**Candidate:** an independent visual cloud tier, first isolating relief, then
testing fewer expensive samples or a lower-resolution visual evaluation with
appropriate reconstruction. Preserve the accepted seed, drift clock, cloud
coverage and physical wind/weather. Compare sky-heavy pilot/FPV views under
clear, single-deck and multilayer weather. Validate aircraft contrast, temporal
stability, horizon seams and transitions, as well as GPU time.

### LE-04 · Meadow Off leaves near grass; batch structure matters

**Code fact; landscape-specific.** [Field](../../../app/render/field.gd), 349–364,
builds NearGrass separately from meadow colonies. In the stock Club/scenery
route, [imported_near_grass](../../../app/scenery/imported_near_grass.gd),
26–31 and 59–125, limits low/balanced/high plant counts to 38/76/150 and applies
a 50,000-source-triangle budget. Meadow Off does not remove this layer.

A separate fallback for custom/non-scenery stock-ground fields can create up
to 6,000 seven-triangle clumps in four MultiMesh quadrants
([near_grass.gd](../../../app/render/near_grass.gd), 10–17 and 229–271).
Its [shader](../../../app/render/near_grass.gdshader), 39–52, collapses distant
geometry beyond 30 m. Shader collapse alone does not remove submission/vertex
processing for a visible batch. This 6,000-clump path is not the normal Club
imported-grass workload. Godot documents MultiMesh's all-or-none spatial
culling and the option of [separate regional batches](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html).

**Candidate:** a separate NearGrass Off/density control that actually avoids
construction, processing and rendering when off. For the fallback, compare
smaller cells with distance culling against the added draw calls. Inspect ground
speed cues and popping on approach. Trees already have sector/card and 256 m
detailed-tree batching; do not replace them based on an assumption of one
world-sized tree mesh. See [tree detail](../../../app/render/field_tree_detail.gd),
9–38, and [treeline](../../../app/render/treeline.gd), 130 onward.

For the same selected field, scenery layout, scenery-enabled state, fixtures and
RC track, Scene Detail preserves the full collision inventory. The active
[collision setup](../../../app/scenery/collision_setup.gd), 10–25, reads the
full layout independently of visual quality. The existing
[cross-tier inventory test](../../../app/tests/test_landscape_collision_setup.gd),
106–162, asserts this contract and visible representation of collidable objects;
it was inspected, not executed. Turning scenery itself off is a different input.

### LE-05 · New aircraft-detail savings are model-dependent; Stik is excluded

**Code-confirmed coverage gap; new main controls are absent from v4.0.2.**
[Airplane.build](../../../app/render/airplane.gd), 232–235, binds Aircraft Detail
only when the manifest kind is `imported_glb`. The
[Stik manifest](../../../app/data/aircraft_models/jensen-das-ugly-stik-60.json)
declares `procedural`. Selecting Aircraft Detail Low therefore does not apply
this new geometry-control path to the stock Stik.

For imported meshes, [AircraftDetail](../../../app/render/aircraft_detail.gd),
30–88, sets LOD multipliers 0.4/1/2. Benefits depend on authored LODs. Extra-only
enclosed-part rules use 4 m/18 m/unbounded visibility; its prepared flight
removes hidden interior shadows. The Extra also has a
[flight-shell batcher](../../../app/render/aircraft_flight_shell.gd), 120–166,
226–243 and 461–488. Its existing test expectations are not measured flight
savings. The Stik's [equipment builder](../../../app/aircraft/ugly_stik_equipment.gd),
80–105, already batches some material groups.

**Candidate:** inventory current Stik mesh/surface counts and material cost,
then adapt rigid-part batching or visual LOD where measured useful. Keep
hinges, propeller, engine mechanisms, customization names, magnifier and crash
parts independent. Verify distant silhouette, close inspection, paint and
broken-airframe behavior. Recommend Low to supported imported airframes as an
A/B option; do not promise the same result for procedural aircraft.

### LE-06 · Native physics does not eliminate session and observer CPU cost

**Code fact and measurement gap.** Normal Linux/Windows fixed-wing production
routes request the qualified native backend; low-level sessions default to
reference. macOS has a screened ARM64 source/development route, while generic
macOS exports retain reference physics. Unsupported, missing or stale native
artifacts can also select reference. Check the actual backend and reason,
not just a requested flag. See [Main](../../../app/main.gd), 630–648;
[FlightSession](../../../app/sim/flight_session.gd), 750–790; and
[native selection](../../../research/native-kernel/README.md#normal-flight-backend-selection).

[Simulation._commit_step](../../../app/sim/simulation.gd), 717–734, records
`step_usec` **before** `_remember_valid_state()` and synchronous `stepped`
publication. The displayed number excludes those snapshots and observers,
and also earlier session input work. It is not total physics/session CPU.
Accepted contact, statistics and audio work remains after native integration.

Three body copies alone account for 312 payload bytes per accepted tick,
before other arrays and allocation metadata (13 doubles each). That small
lower bound does not establish a memory bottleneck. Preserve rollback and
detached publication; optimize storage only if complete-callback measurements
identify material cost. Reuse the [session and observer probes](../../../research/performance/README.md)
and [native cost ledger](../../../research/native-kernel/ledger/README.md).

**Action:** measure whole tick, pre-tick input, native integration, commit,
accepted observers, main presentation and GPU passes separately. Report
simulation/wall-time ratio alongside frame tails so slow simulation cannot
masquerade as good frame pacing.

### LE-07 · The accident ledger processes empty contact batches at 240 Hz

**Code fact; unmeasured cost; ordinary fixed-wing route.**
[Main](../../../app/main.gd), 1373–1391, connects the accident report by default
outside scripted/capture/trace paths. [FlightSession](../../../app/sim/flight_session.gd),
2631–2670, emits `contact_events_changed` after every accepted tick.
Main's consumer at 3129–3141 requests the detached contact receipt
(FlightSession 2805–2808) and passes it into the incident ledger even in clear
flight with an empty event list.

[Incident.observe](../../../app/economy/incident.gd), 548–575 and 723–771,
already batches persistent gear-support samples, but empty batches reach
serialization of `[]`, validation and fresh-container work. At real time this
can happen 240 times per second. The source proves repeated work, not its
percentage of frame time.

**Candidate:** a validated internal empty-observation fast path. It must still
advance the monotonic cursor, release held support, reject stale/malformed
evidence and preserve crash, restore, reload and settlement semantics. Simply
skipping all empty callbacks would be incorrect. Compare ledger/event identity
and exact accepted-tick behavior through airborne flight, ground support,
first impact, repeat/duplicate input, rollback and crash. Measure this slice
with the same accident-report feature enabled in both versions.

### LE-08 · Five-second statistics checkpoints are a testable stutter candidate

**Confirmed schedule; historical hitch attribution remains a hypothesis.**
[Statistics service](../../../app/statistics/service.gd), 229–246, requests a
checkpoint after five **simulated** seconds while an eligible activity is attached.
For a persistent, writable statistics session with no write pending, its
`_process`, 559–592, updates
the active record, captures the detector, shallow-copies the records array,
deep-copies sessions/epochs/context and starts a fresh low-priority thread.
[Writer](../../../app/statistics/writer.gd), 12–23, performs that thread start;
the actual commit/validation/encoding/file work is on the worker, 42–52.
Routine `poll`, 30–33, joins only after the thread is no longer alive.

The active record has bounded metadata/event detail. Copy preparation still
scales with retained record pointers, session history and context. The
[schema](../../../app/statistics/schema.gd), 6–16, permits 100,000 records,
10,000 sessions, 64 KiB per metadata tree and a 256 KiB checkpoint. These are
limits, not observed normal sizes or evidence that this user reached them.

The service is byte-identical between release and main. Additional GitHub
retrieval verified both the service and writer at both historical tour refs
against current source; see
[historical source checks](../../../research/performance/low-end-audit-2026-12-07/historical_statistics.json).
This makes the 5.04-second hitch comparison relevant, but cadence alone cannot
identify the 31 ms owner. Simulated and wall clocks can diverge; other periodic
work, scheduling and worker contention remain possible.

**First experiment:** time `_update_active`, detector snapshot, detached copy,
`Thread.start`, worker phases and later polling, correlated with per-frame
intervals and accepted tick. First confirm the observer is attached, persistence
is active and flushes occur in the reproduced route. Compare normal persistence with a diagnostic
checkpoint suppression that retains identical observation/classification.
A general statistics-off run changes too many things to isolate preparation.

**Candidate if confirmed:** reduce repeated snapshot preparation, use a
bounded persistent writer, or hand off an immutable incremental representation.
Retain durability, ordering, deletion fences, quit/pause flushes, crash recovery
and backpressure. Changing save frequency alone trades away recovery guarantees.

### LE-09 · Companions add full reference simulations

**Code fact; optional, default off.** [Companion config](../../../app/ai/companions/config.gd),
5–9 and 26–37, supports one to three companions. Each
[agent](../../../app/ai/companions/agent.gd), 35–43, creates a FlightSession
without requesting native. Planning already runs every fourth tick, but the
ready companion's simulation still steps each accepted player tick (165–188;
[manager](../../../app/ai/companions/manager.gd), 167–217). Three companions
can therefore add 720 simulation steps per simulated second to the player's
240; this is a work count, not a fourfold FPS claim. Rendering their aircraft
adds a separate cost.

**Existing choice:** fly without companions on constrained hardware unless the
feature is needed. **Candidate:** qualify native companion sessions and share
immutable prepared field data, or reuse an evaluated answer only with proven
identical inputs. Retain actor-specific weather/turbulence seeds and RK-stage
sampling; position and stage time can differ. Preserve each actor's
independent state, command timing, deterministic interactions, collision damage
ordering and replay. macOS companion selection also affects the player's
automatic native eligibility, so confirm every actor's actual backend.

### LE-10 · Muting and hiding do not always stop presentation work

**Confirmed smaller candidates; profile before assigning priority.**

| Path | Actual behavior | Bounded improvement |
| --- | --- | --- |
| Game volume zero | [AppRoot](../../../app/app_root.gd), 2289–2312, mutes Master; [FlightAudio](../../../app/audio/flight_audio.gd), 156–178 and 546–576, still observes and updates audio state | Suspend audio-only work at mute, with defined flush/re-prime and immediate correct unmute; technical `--soundscape=off` already avoids the rig |
| Hidden overlays | [Main](../../../app/main.gd), 1648–1653 and 2577 onward; [OverlayManager](../../../app/render/overlays/overlay_manager.gd), 584–675, still collect some snapshots and construct sticks before visibility checks | Separate required summary/fuel/warning observations from widget enrichment; guard unused stick construction |
| Performance HUD | [HUD](../../../app/render/hud.gd), 34–53, sums and duplicates/sorts a 240-sample window whenever displayed; direct legacy route starts visible, Home Pilot normally hides it | Ring buffer/running mean and slower label/percentile refresh with unchanged quantile convention |
| Opt-in telemetry | [Telemetry service](../../../app/telemetry/telemetry_service.gd), 225–232 and 369–425, calls context every frame; [AppRoot](../../../app/app_root.gd), 3504 onward and 5653–5656, repeats reflective property enumeration | Cache stable activity capabilities and backend identity, while preserving per-frame eligibility and clocks |

Telemetry Off is already properly gated. Hidden overlays retain some intentional
background state; stopping every observer would lose summaries or transitions.
Near-touchdown audio also has conservative clear-of-ground gates and exact
touchdown exceptions. Cache immutable identities or share accepted facts without
dropping brief contact events. These changes target redundant work, not merely
less visible output. Test mute/unmute, hidden/reopened UI, warnings, reset,
focus, activity change and observer parity.

### LE-11 · Recording can add periodic I/O, but is opt-in

[Trace recorder](../../../app/sim/recorder.gd), 19–23 and 109–113, samples only
while recording. [Flight log](../../../app/sim/flight_log.gd), 145–160,
215–259, 284–305 and 350–379, compares boundary arrays, captures accepted data
and serializes/hashes/flushes blocks of 240 rows, normally once per simulated
second. Its cost belongs in a separate recording workload, not the default
flight explanation.

**Existing choice:** record when the trace is needed. **Candidate if a matched
capture attributes hitches here:** immutable bounded block handoff to a writer,
with exact packet bytes, ordering, storage-error reporting, backpressure and
recoverable-prefix semantics. Validate complete exact replay and stop/failure
paths before changing the recorder contract.

### LE-12 · Helicopter and ground-vehicle CPU paths need separate treatment

The [helicopter session](../../../app/sim/helicopter_flight_session.gd),
246–271 and 299–309, uses heading-tracking step policy outside the admitted
whole-tick native integrator. Its [native stage adapter](../../../app/sim/native/helicopter_stage_adapter.gd),
43–46, copies inputs and trim context per tick. Native stage evaluation can
still occur several times per RK4 tick. An immutable bound context is a smaller
candidate than a new whole-tick policy; the latter needs independent heading,
rotor-stop, contact, checkpoint and parity qualification.

The [ground session](../../../app/sim/ground_vehicle/session.gd), 469–525,
creates a validated checkpoint each active tick, then can restore it after
telemetry/damage refusal. [Simulation.checkpoint](../../../app/sim/simulation.gd),
1019–1040, detaches arrays and checks the restore contract. If that cost is
material, use a reusable internal transaction without weakening rejection
rollback. Validate both refusal paths, byte-exact restored state, damage and
signal order. Fixed-wing CPU measurements cannot qualify these vehicle paths.

### LE-13 · Water and extra viewports need explicit visual budgets

[Lake water](../../../app/render/lake/water.gdshader), 169 onward, performs
waves plus screen-color/depth refraction when visible. A proposed Simple-water
material could keep the same lake geometry and physical contact while reducing
visual work. Removing the lake with `OPENRC_LAKE=off` changes physical context
and is unsuitable as an equivalent graphics comparison.

Ordinary [lake reflection](../../../app/render/lake/lake_reflection.gd), 14–41,
uses `UPDATE_ONCE`, refreshed when its lighting signature changes or explicit
sky edits request it. It is not unconditionally `UPDATE_ALWAYS`; actual capture
cadence depends on those updates. [Planar reflection](../../../app/render/lake/lake_planar_reflection.gd),
29–30, 65–97 and 131–147, is an explicit High/Forward+ option with view gates;
an active mirror viewport still adds rendering work. The optional
[magnifier](../../../app/render/camera/magnifier.gd), 17, 56 onward and 212
onward, has its own 2× MSAA viewport and is disabled when hidden.

**Action:** use lake-facing/away, planar off/on and magnifier off/on pairs with
the physical world fixed, reporting all active viewport work. Existing lens
Off avoids lens channels; rain/zoom can add significant conditional particle
counts ([lens settings](../../../app/render/lens/lens_settings.gd), 25 onward;
[lens stack](../../../app/render/lens/lens_stack.gd), 754 onward). Qualify those
settings under actual rain, not only daylight/dry flight.

### LE-14 · Phoenix loading contains a remaining synchronous chunk

The calibrated panorama route yields at one preparation checkpoint, then
[catalog](../../../app/landscapes/catalog.gd), 60–83, and
[PhoenixLibrary](../../../app/landscapes/phoenix_library.gd), 81–99, read,
verify and decode six PNG faces. [Phoenix flight](../../../app/landscapes/phoenix_flight.gd),
8–25, creates the six image textures in the same work chunk. At the maximum
1024-pixel edge, six RGBA images alone total 24 MiB of decoded pixels; this
excludes encoded buffers, decoder temporaries and GPU copies.

**Candidate:** cancellable detached reading/hashing/decoding with immutable
handoff, then bounded main-thread texture creation and scene attachment.
Preserve source identity, verification and cleanup after cancellation/failure.
Measure cold/warm time to usable flight, longest blocked loading frame and
peak memory. This is a transition hypothesis. Club construction already has
staged checkpoints and scenery budgets ([Field](../../../app/render/field.gd),
129–153 and 291–306); it is not evidence that every field loads synchronously.

### LE-15 · Automatic calibration can accept incomplete auxiliary evidence

[AutoCalibration.evaluate](../../../app/render/auto_calibration.gd), 303–328,
requires at least 300 GPU samples, but substitutes zero when CPU or interval
samples number fewer than 300. With `allow_up=true`, low GPU p95 and insufficient
auxiliary samples, the source can return a positive scene offset: unknown CPU
headroom is represented as zero pressure. This is a logical source witness,
not a new reproduced runtime failure. The production collector appends one CPU
observation per valid GPU observation (146–154), so a short CPU array alongside
300 GPU samples is not the ordinary collector path. However, invalid/nonfinite
render CPU measurements become zero (270–273), and interval coverage can differ.
Strong GPU coverage does not prove valid full-frame coverage.
Existing [A5-R2/R3 work](../../plans/automatic-graphics.md)
already owns this gap.

Calibration collects one 20-second measurement window after ten seconds of
eligible active-flight warmup, labels the workload at completion, and reuses
coarsely matching pixel/MSAA evidence. CPU pressure
blocks promotion but does not by itself lower detail. Consequently it cannot
be treated as a general CPU performance governor. The Compatibility scale
controller already tests whether a lower scale improves cadence and parks a
no-gain trial ([controller](../../../app/render/flight_compatibility_resolution.gd),
157–179); preserve that useful behavior.

**Candidate:** require sufficient valid auxiliary observations for promotion,
represent invalid CPU measurements as unknown rather than zero pressure,
capture workload identity before warmup, invalidate changed workloads, and
remeasure any applied tier at a safe boundary with rollback. Keep GPU-supported
defensive reductions available. Test sparse channels, cap/VSync floors,
subviewports, changed aircraft/scene/effects and saved manual intent.

## Practical settings for a first low-end comparison

These are starting settings for a controlled comparison on a weak non-Apple
integrated GPU, not universal recommendations for every machine. The policy,
[display preferences](../../../app/app_state/display_preferences.gd),
[native selection](../../../research/native-kernel/README.md) and finding
sections above establish availability and behavior.

| Control | Starting point | Tradeoff or limitation |
| --- | --- | --- |
| Output | 1920×1080 first | Record drawable/internal pixels separately; 720p is a later fallback |
| Renderer | Standard/Compatibility on the recorded UHD class | Confirm actual adapter/API; compare other hardware independently |
| Scene detail | Low | Separate control from ground, aircraft, AA and effects; verify effective world |
| Ground | Simple | Keeps surface/runway cues while avoiding the expensive Full path |
| Trees | Simple | Keeps obstacle silhouettes; Off can leave invisible collision obstacles |
| 3D MSAA | Off | More edge aliasing; reintroduce only if affordable |
| Reconstruction/scale | Native bilinear, fixed 75% baseline | 67% trial for a demonstrated pixel bottleneck; 50% has a substantial readability cost |
| Adaptive target | Compare supported 30 FPS adaptation after fixed-scale pairs | Target is not an FPS guarantee; confirm controller and applied pixels |
| Shadows | Projected aircraft cue; cloud shadow Off | Retains a landing cue; near/hard controls matter when native shadows are enabled; unused native atlas already parks |
| Runway meadow | Off | Does not disable separate near grass |
| Lens/rain/grime and aircraft VFX | Off for baseline | Lower immersion; compare rain/night separately |
| Birds/flags | Keep current lightweight Few/Automatic initially | Retained UHD ladder did not resolve a useful saving from removing them |
| Aircraft Detail | Low on supported imported models in main | Absent in v4.0.2; new path does not cover procedural Stik |
| Companions | Off for baseline | Removes optional AI traffic and its reference simulations |
| Recording | Off unless needed for the comparison | Capture separately; observer settings must match |
| Magnifier | Off for baseline | It helps distant-aircraft readability, so test the actual player need |
| Frame cap/VSync | Record and compare independently | A cap can lower power without improving frame tails; virtual-output results do not settle physical VSync |
| Audio | Audible or muted, held constant across the pair | Muting alone does not eliminate audio CPU work |

Scene Detail updates viewport LOD live, while scenery and 3D-tree selection are
rebuilt with the world ([AppRoot](../../../app/app_root.gd), 2322–2326).
Tree Simple's card-only selection is also a field-build decision
([Field](../../../app/render/field.gd), 231–251). Re-enter/rebuild the field for
those comparisons and verify installed geometry; a changed preference alone
does not prove existing detailed meshes were replaced.

Apple Silicon Retina follows the [Apple native-pixel target](../../plans/apple-silicon-performance.md),
with actual scaler execution and package/backend identity checked separately.
The UHD renderer/scale recommendation should not be copied to an M1 by analogy.

## Implementation order and acceptance

| Order / owner | Concrete slice | Required evidence |
| --- | --- | --- |
| 1 · PT1h-R15 / NK-10 | Attribute full callback CPU and correlate statistics preparation with the five-second hitch; verify settings/backend | Paired whole-flight intervals, phase spans, accepted tick and actual rendered/physics identity |
| 2 · CR / presentation owners | Optimize validated empty incident observations; gate redundant audio/UI work; cache immutable capability/identity lookups | Unchanged event, ledger, warning and unmute behavior plus complete-workload cost |
| 3 · UI-FS | If correlation confirms LE-08, reduce snapshot preparation or adopt a bounded persistent writer | Durability/recovery/deletion and quit/pause semantics; history-size matrix; hitch disappears in repeated pairs |
| 4 · VQ/L/FW | Cloud-relief tier, actual NearGrass Off, Simple water; test each independently | GPU pass and frame-tail improvement with matched images and unchanged physical field/weather |
| 5 · Aircraft presentation | Stik-specific LOD/batching; broaden only after its measured cost warrants it | Draw/primitive counts and flight/close/magnifier/crash readability; preserved names/paint/moving nodes |
| 6 · VQ-07h | Sufficient calibration evidence and clear applied-settings/upgrade recommendations | Missing-data counterexamples, safe transition/remeasurement, Keep/Revert and manual ownership |
| 7 · NK / AFC / HELI / RCV | Qualified native companions, helicopter context/whole-tick work, ground rollback storage | Per-family native/reference parity, faults, exact replay and sustained target-device cost |

Each slice remains independently reviewable. Existing task plans own durable
acceptance: [Intel](../../plans/low-end-gpu-performance.md),
[Automatic](../../plans/automatic-graphics.md),
[dynamic resolution](../../plans/dynamic-resolution.md),
[native kernel](../../plans/native-kernel-roadmap.md),
[statistics](../../plans/flight-statistics.md), and
[global performance](../../plans/global-performance-visual-quality.md).

### Target experiment protocol

1. Freeze source, exact package/engine/native-library identities, actual backend,
   driver/GPU, power/thermals, output/drawable/internal pixels, cap/VSync,
   settings, landscape, camera, aircraft and observer state. Record competing
   workloads. Use an admitted target-host session.
2. Start with native stock Stik, daylight/calm, Club and Green as separate
   workloads. Include Home, airborne pilot camera, approach/runway and the
   affected sky/water view. Add companions, recording, night/rain and other
   vehicles only for the finding being measured.
3. For each steady comparison use at least three alternating baseline/candidate
   pairs with 10 seconds warmup and 60 seconds sampling. Capture loading/cold
   caches separately. Keep screenshot/readback work outside timed intervals.
   Apply stricter owner-specific protocols where relevant, including at least
   five pairs for the combined grass/tree profile in the
   [tree plan](../../plans/tree-forest-quality.md).
4. Report per-run p50/p95/p99 frame intervals, 1% low definition, repeated >50 ms
   incidents, complete callback phases, GPU/subviewport work, simulation/wall
   ratio, memory and thermals. Preserve time series around the five-second
   cycle. One favorable mean or average GPU utilization cannot close the case.
5. Use an improvement exceeding paired variation and the owning plan's 5%
   complete-workload criterion, or removal of a named repeatable hitch/memory
   defect. Check visual and flight correctness. A repeatable regression fails
   the slice even if the average improves.

The proposed low-end 30 FPS checkpoint in the Intel plan is median ≥30 FPS,
process p95 ≤40 ms, p99 ≤50 ms, simulation/wall 0.99–1.01, with repeated
gameplay stalls handled separately. It still needs its stated owner acceptance;
it is not a new gate imposed by this audit. The existing 60 Hz target is p95
≤18 ms and p99 ≤25 ms. A physical-display and pilot-readability result remains
distinct from a virtual-display or headless measurement.

Use existing [frame/session diagnostics](../../../tools/debug/README.md),
[graphics ladder](../../../research/performance/graphics_ladder/README.md),
[session CPU probes](../../../research/performance/README.md), and the
[performance tour](../../../tools/godtest/PERFORMANCE_TOUR.md). The tour's
Compatibility adaptive-scale limitation means its fixed-scale results need
an explicit workload label. Source-only checks in this branch require no
shared GPU reservation.

## Release versus development: avoid proposing completed work

The source inventory establishes equality for the inspected sky, ground,
near-grass, tree, water/shadow/lens implementations, simulation kernel,
companions, statistics and recorder mechanisms. Some integration files differ;
equal leaf files alone do not establish identical runtime workloads.

Main already adds Aircraft Detail and the Extra flight shell. It also contains
tighter native contact reach proofs, shared pre-tick answers and combined
`set_flight_tick` context submission
([FlightSession](../../../app/sim/flight_session.gd), 3301–3335,
4325–4364 and 6728–6745). v4.0.2 already has earlier conservative reach and
clear-contact fast paths. Main's newer improvements are not evidence that a
v4.0.2 package includes them. Main also restores Few birds/Automatic flags in
the lightweight recommendation after the dated UHD ladder; release used birds
Off/static flags. Neither difference should be guessed from the preset name.

The review rejected several unsupported default-cost explanations: unconditionally continuous
ordinary cubemap capture, permanently allocated disabled native shadows,
always-on telemetry, always-recording flight logs, and full reference physics
for every supported Linux/Windows player flight. Their actual guards and
conditions are documented above. Preserving these existing optimizations keeps
the next work focused on residual costs and specific incomplete coverage.

## Verification record and limits

The retained [inventory](../../../research/performance/low-end-audit-2026-12-07/source_inventory.json)
binds 62 inspected source files to the two commits: 47 are identical, 13 changed,
and two are new in main. All eleven mechanical source witnesses pass. A clean
source check is evidence of those facts, not an engine test.
The audit also compares historical statistics source through GitHub, checks
documentation targets and the final diff, and receives an independent challenge
of the integrated findings. The accompanying [triage CSV](../../../research/performance/low-end-audit-2026-12-07/findings.csv)
identifies conditions, proposals and validation by finding.

Local verification passed: 92 relative documentation targets and one heading
anchor, 15 unique CSV findings, four historical-source equality comparisons,
Python source parsing and `git diff --check`. The source inventory reproduced
identically on a second invocation. Integrated review narrowed the companion
sharing contract, qualified statistics observer eligibility, distinguished the
calibration function from collector reachability, corrected tree/settings
application timing and retained the signature-triggered reflection behavior.

No runtime source was modified. No current-game benchmark, complete app suite,
native parity run, exported-package test or physical-device acceptance was
performed. This review is complete as a source investigation and implementation
plan; the proposed optimizations remain unimplemented and their speedups
unmeasured. Publish any later gains with their exact source and workload,
rather than attaching numbers from the historical studies to this audit branch.
