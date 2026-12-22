# AI flight companions implementation plan

**Status:** one to three AI Ugly Stiks can fly airborne circuits at Club field while the player flies. The feature is experimental and off by default. Runway activity, other aircraft, aerobatics, incidents, crashes with aftermath and larger fleets are not in the game. **Steps:** AFC-00…32, registered in the [track registry](../TRACKS.md).

| Need | Home |
| --- | --- |
| Controls, weather and population limits, diagnostic capture | [Companion guide](../AI-FLIGHT-COMPANIONS.md) |
| Source pins, session clearance, tick ownership, controller and entry points | [Companion architecture](../COMPANION-ARCHITECTURE.md) |
| Admission renewals, tests, measurements and failed cases | [Evidence index](../research/ai-companions/README.md) |
| Priority and release gates | [Roadmap](../../ROADMAP.md) |

This plan owns the remaining phases, the contracts they must keep, and acceptance. Numeric targets are gates, not measured performance.

## What is open now

1. **Current journey.** Verify rendered Home → fly → restart on the current source pins, plus restore, audio, long sessions and packages. The renewals so far are bounded headless checks.
2. **Cost.** Every retained three-companion run exceeds the 2 ms p95 fleet-callback budget. On the first target host, one companion passed the frame gate and two and three failed; all passed clock pacing in that single workload. [Measurement](../research/ai-companions/AFC-00-R4/README.md)
3. **Containment and avoidance.** Launch clearance covers only the nominal circuit. The next step is a bounded prediction and tracking envelope. The 3 m allowance is not a valid hard bound: one flight measured 5.047 m of horizontal error at eight seconds. [Measurement](../research/ai-companions/AFC-04-R6/README.md) After that, bind the static path checker to bank selection and keep infeasible-path recovery explicit.
4. **Endurance.** The multi-seed three-companion matrix has not run.

**Runway traffic stays blocked** until moving-encounter avoidance, containment and recovery are qualified. Isolated runway research can continue.

The first qualification host is Windows 11 Pro build 26100, Ryzen 9 5900X, 64 GiB RAM and RTX 3090 with the Compatibility renderer. Linux, macOS and an independent RC pilot review are separate release gates.

## 1. Product outcome and scope

The player optionally shares the field with independently piloted airplanes. Companions fly through the existing flight dynamics and control surfaces. Their variety comes from aircraft, routes, decisions and inputs. A small useful population comes first. The default stays **Off**, and solo flight, radio setup, aircraft choice, weather, camera and logging are unchanged.

Scope is the normal fixed-wing activity at Club field. Green paradise may gain airborne companions after its traffic layout is qualified; its grass runway does not qualify takeoffs or landings. Helicopters, trucks, multirotors, multiplayer, AI flying the player's airplane, combat and campaign economics are outside this plan. Natural Random is a later explicit combination. Workshop trials and technical or golden routes do not admit companions by default.

Reuse bundled airplanes, scenery, audio and effects. No new model, voice pack, behavior-tree addon or paid service is required.

### Player-facing settings

The delivered controls are in the guide. These are the target definitions for the rest:

| Control | Target behavior |
| --- | --- |
| Population | Active AI airplanes, excluding the player, parked scenery and wrecks. Show airborne / active / requested, with waiting and performance-limited counts apart. MVP 1–3; eventual range 1–32 |
| Preset | **Relaxed:** 3, circuits and runway, experienced, incidents Off. **Club afternoon:** 8, mixed activities and pilots, Rare. **Busy skies:** 16, all qualified activities, Occasional. **Airshow:** 24, experienced, aerobatics and passes, Rare. A preset unlocks only after its count and activity gates pass |
| Aircraft | Catalog airplanes with weights 1–10, optional per-model maximum and "same as player". Resolve the roster at launch from the seed. Keep experimental labels; exclude aircraft without a qualified AI profile |
| Activities | Off/Low/Normal/High = weight 0/1/3/6 for takeoff/landing, circuits, aerobatics, low passes, flybys and overtaking. Weights affect opportunity, not concurrency. Circuits, holding, go-around and recovery always remain |
| Pilot skill | Learner, Club, Experienced or Mixed (20/60/20% seeded). Changes reaction, precision and choices; never lift, thrust, servos, mass or collision |
| Incidents | Off, Rare, Occasional, Lively = 0, 1 per 20, 1 per 8, 1 per 3 simulated minutes for the whole fleet, before eligibility and cooldown. **Allow crash-prone mistakes** is separate and Off. These are opportunities, not promised crashes |
| Player interaction | AI always yields to the player. **Aircraft contact** is Off until AFC-23; say so plainly |
| Traffic requests | Request landing, Request takeoff, Clear the runway, Recall, Restart, Remove now. Audit bindings before adding keys |
| Performance | Auto within a qualified ceiling, or a fixed count with its ceiling shown. Say why an aircraft waits: runway, airspace, activity, weather or performance |
| Repeatability | Seed, New seed and Repeat traffic. Repeating a seed after source or data changes is not exact replay |

**Apply rules.** Presentation edits apply at once. Later population decreases retire aircraft after landing or a cleared exit, and increases arrive gradually. An airborne model is never swapped. Activity, skill and incident edits wait for the next safe behavior boundary. Emergency aborts never wait. Home preferences and in-flight overrides stay distinct. Reject an empty aircraft pool; offer circuits only when all weights are zero. A landing aircraft always finishes.

## 2. Reuse and boundaries

| Existing system | Rule for new work |
| --- | --- |
| [FlightSession](../../app/sim/flight_session.gd), [Simulation](../../app/sim/simulation.gd) | One session and one kernel per aircraft. The external-driver seam owns stepping; calling only `sim.step()` skips session behavior |
| [Takeoff pilot](../../app/scenery/takeoff_pilot.gd), [landing pilot](../../app/sim/landing_maneuver.gd), [circuit pilot](../../research/landing/e3c2a/circuit_pilot.gd) | Stik fixtures with estimated gains. Reuse the measurement methods, not the controllers, and keep the fixtures stable |
| [Club field data](../../app/data/fields/default.json) | Derive runway and route geometry from loaded data; never embed coordinates in a controller |
| [Crash director](../../app/render/crash/director.gd) | Takes a typed presentation context. Companions still need global budgets and event isolation |
| [Flight audio](../../app/audio/flight_audio.gd) | One field ambience and listener. Do not duplicate them per companion |
| [Failure system](../../app/failures/), [flight logging](../FLIGHT-LOGGING.md) | Reuse per-session failures and read-only `.orfl` records |
| [Aircraft catalog](../../app/app_state/aircraft_catalog.gd) | "Can fly" is not an AI maneuver qualification |

## 3. Architecture and contracts

- Keep every active flying or taxiing aircraft on the 240 Hz float64 kernel. Slow planning and rendering independently. Rigid bodies, spline transforms or a reduced rate are not the normal flight solver.
- The fleet dies with its flight, so there is no companion Autoload. Share immutable meshes, textures and definitions. Sessions, controllers, RNG, damage and actuators stay independent. Each sortie has a generation ID so a late callback cannot touch a reused slot.
- All participants plan from one accepted snapshot and step once per tick. Fleet-visible contact and world changes are buffered and published after every participant finishes; the new state is visible at tick *k*+1.
- A new sortie joins the global weather and traffic clock with its own local age. Spawning never restarts the gust cycle. Per-aircraft turbulence is not a correlated wake field.
- Pause, focus loss, calibration and failsafe freeze the whole fleet clock. A companion crash stops only that aircraft. A solver fault is logged and quarantined, not shown as a crash.
- Start single-threaded. The disabled path keeps its existing callbacks.

Planning now runs at 60 Hz. Suggested cadences for later work: runway requests 10 Hz, activity selection 2 Hz plus events, UI summaries 5 Hz. Urgent safety and occupancy checks run every tick.

New modules belong under `app/ai/companions/`, `app/render/companions/`, `app/ui/` and `app/data/ai/companions/`. Suggested names: `runway_coordinator.gd`, `activity_scheduler.gd`, `maneuvers.gd`, `incident_scheduler.gd`, `traffic_contacts.gd`, `world_state.gd`. Create only what the current phase needs. Offline tools stay in `research/ai-companions/`.

### Configuration and profiles

`openrc-companions`, `openrc-ai-aircraft`, `openrc-ai-field` and `openrc-fleet-record` are AI-side formats, not extensions of `openrc-aircraft v2`. Reject unknown required versions, nonfinite values, negative weights, duplicate slots and unsupported combinations.

An **aircraft profile** records source hashes, supported starts, a per-activity allowlist, and demonstrated stall, approach, cruise and entry speeds with their airspeed type. It also records bank, rate and load bounds, recovery altitude loss, turn radius, climb, propulsion lag, controller gains with units, wind limits and runway margins. Absence means unavailable. Dimensional values use `{value, unit, kind, source}`.

A **field profile** records runway ends, calm-wind direction, circuit side, exclusion volumes, holding paths, gates, taxi edges, staging, aerobatic boxes, pass corridors, incident areas and exits in NED. Validate route tubes against obstacles and ground with full wingspan and recovery margin. An unqualified field offers no AI operation.

### Control and aircraft selection

Phases are `staged → taxi/line_up → takeoff_roll → climb → join → activity → return → approach → flare → rollout → vacate → parked → retire`, with `hold`, `go_around`, `recover`, `emergency_land`, `crashed` and `faulted` as explicit branches with timeouts.

- Use air-relative velocity for stall and energy, ground velocity for route progress, and actual lowest-point clearance near terrain.
- Never force a climb without energy. Lower the pitch target, widen the turn or abort. Recover from a stall by unloading, not with more elevator.
- Starting margins to qualify: approach ≥1.3 × demonstrated stall speed, normal turns ≤30° bank, recovery height ≥1.5 × measured worst loss plus obstacles.
- Skill delays start at 0.35/0.20/0.10 s for Learner/Club/Experienced. They delay observations, never the protective supervisor. Quirks are smooth, seeded and bounded.

| Aircraft | Qualification order and limits |
| --- | --- |
| Ugly Stik 60 | Calm circuits, then runway, then basic loop and roll. AI must not hide model limits by changing coefficients |
| Turbo Lumber Evolution | Slow circuits and passes after finite-pack tests. No scripted flaps, SAFE/AS3X, hover or 3D |
| Extra 300S | Circuits and runway, then loop, roll and inverted segments within fuel-feed limits |
| P-51D | Faster, wider circuits; gear and flaps only where simulated; no trainer gains |
| Vantage Jet | Later: turbine spool, braking distance and closure speed. Airborne only if the field cannot support it |
| Glow Stiks (61FX, 55AX, FS-64V) | Share visuals, not qualification. Test each powertrain and fuel state |

Newer catalog airplanes need the same individual qualification.

## 4. Shared airspace, runway and avoidance

**Airspace.** Reserve a lane and altitude band before admission. Start with one aerobatic aircraft per box, one pass per corridor and one runway operation. Minimum activity 20 s, repeat cooldown 60 s. A feasible queued activity gets a turn within 120 s in the test fixture, except when the player occupies the runway.

**Runway.** States are `free → reserved → occupied → clearing → free`, plus `blocked`. A grant holds owner, operation, direction, deadline, protected volume and reason.

- Reservations expire; real occupancy never does.
- Choose the into-wind direction above 1 m/s along the runway. Require 10 s of consistent change before a reversal, and lock direction while occupied or committed.
- Priority: occupancy and emergencies, player, committed landing, landings, takeoffs, passes. Age requests to avoid starvation.
- The player is never constrained. Detect player presence and approach without a request.
- Release only when the full swept footprint, including gear and wings, is clear. Touch-and-go and low passes also need a grant.
- Before the roll verify distance, wind, equipment and energy. At the final gate require a clear runway, valid gear and flaps, speed, descent and alignment, or go around early.
- A wreck blocks new movements until an explicit cleanup.

**Taxi** uses a small authored directed graph with hold-short nodes and edge reservations, initially ≤2 m/s. If a model cannot physically turn within an edge, reject that route; never rotate it in place.

**Avoidance** has strategic separation, tactical prediction and an urgent terrain guard.

- Desired center separation starts at `max(15 m, 3 × larger wingspan, closure_speed × combined_reaction_time)`, and at least 30 m plus margin around the player.
- Choose maneuvers inside stall, load, climb, terrain and exclusion limits. Prefer an early lateral offset, then altitude. Never send both aircraft into the same solution.
- Landing traffic has priority, the overtaker yields, equal pairs use stable IDs. Head-on turns go to the agreed right side only when clear.
- With no feasible path, stop new activity and take the safest reachable escape. Never teleport, stop midair or alter the player's controls.
- An overtake needs a speed advantage, a free outside lane, separation through the rejoin and no runway conflict.

`NavigationAgent3D` crowd avoidance does not model aircraft turn, energy or contact limits. Wake interaction between aircraft is deferred, and visual smoke never produces force.

## 5. Maneuvers, mistakes and incidents

| Behavior | Contract |
| --- | --- |
| Normal flight | Continuous route in a reserved volume; vary within the profile; return on fuel or battery reserve |
| Takeoff and landing | Full physical sequence with go-arounds; no teleport between phases |
| Flyby | Outside pilot and pit exclusions, normally ≥15 m AGL |
| Low pass | Qualified profile, reserved corridor, initially ≥5 m AGL plus margins; abort before descending if unstable. A game limit, not flying advice |
| Aerobatics | One roll and one loop first, then linked figures and limited inverted flight. Snap rolls, spins, knife-edge and hover need separate evidence |
| Emergency recovery | Dead-stick planning on low energy or supported power loss; log intended and actual touchdown separately |

Store entry and exit bands, timeouts, progress, control bounds, abort conditions and recovery for each maneuver. The controller flies it; animation only follows.

**Incidents.** Use independent seeded streams for roster, activity, pilot variation and incidents, with exponential waits quantized to ticks. Never scale probability by render rate or aircraft count. Limits: one active, 120 s between fleet incidents, 180 s per pilot, none in the first 60 s or inside the player's protected volume. Crash-prone mode allows at most 25% of eligible opportunities; user testing must confirm that value and the wording. A mistake is a bounded command or decision error. It never sets an impact flag, removes lift or bypasses servos. Hardware failures reuse the per-session system with a separate seed.

**Humor** comes from timing and recognizable pilot behavior. Candidate scenarios:

| Scenario | Idea | Limit |
| --- | --- | --- |
| Endless landing | Floats past the target and goes around | Two attempts, then an alternate recovery |
| Patient jet | Extends downwind for a slow trainer | Real speeds and its own lane |
| Overenthusiastic victory roll | Exits crooked and spends a circuit straightening | High box, recoverable errors |
| Balloon and bounce | A high flare gives a small physical bounce | The contact law creates it |
| Surprise photo visitor | A flyby crosses the player's view | World-space corridor; no chasing the camera |
| Wrong invitation | Two pilots want one box; one extends | The box is never double-booked |
| Ambitious climb | A heavy aircraft levels off early | Commands stay in the profile |
| Grass arrival | Dead-stick landing on cleared rough grass | Empty footprint |
| One roll too many | Late recovery in a remote box | Crash-prone mode only; no guaranteed crash |
| Queue that never leaves | A pilot rejects a setup and vacates | Bounded timeout |

**Crashes and contact.** A companion crash releases future reservations, blocks its space, silences the engine and passes a detached snapshot to presentation. It never overwrites the player's report or `user://last_accident.json`, restarts the player, charges a wallet, takes focus or moves the camera.

Aircraft contact (AFC-23) starts as a **terminal contact model**: swept float64 hull proxies from the aircraft pipeline, one paired event with a consistent time and opposing normals, and both flights ended through session adapters. Order by crossing time, then pair ID; an earlier ground contact wins. Both participants commit or neither does. If that cannot preserve kernel transactions, contact stays Off. No elastic or survivable midair result is claimed.

Starting caps: 2 detailed wreck effects, 8 retained wrecks, 128 fragments and 4 impact voices. Occupancy is never dropped because an effect budget is full. Retire the oldest cleared offscreen wreck after 120 s; respawn is a new sortie after ≥30 s.

Shared scenery damage needs one world authority that merges by obstacle ID after the fleet tick. Until AFC-21 only the player damages scenery. `set_collision_world()` rejects identity changes after ticks begin, so it cannot swap worlds in flight.

## 6. Performance and replay

### Budgets

| Measurement | Gate |
| --- | --- |
| Player physics | Existing 500 µs target, with per-regime p50/p95 |
| Complete fleet tick (physics, AI, traffic, contact) | p95 ≤2.0 ms, p99 ≤3.0 ms on the named target |
| Rendered frame at default Compatibility settings | p95 ≤16.67 ms, p99 ≤25 ms with CPU/GPU attribution. Recorded baselines use 1280×720; new qualification follows the repository [display order](../../AGENTS.md#display-resolution-priorities), 1080p first |
| Simulation progress | Simulation/wall 0.99–1.01 over a 120 s foreground run after warmup |
| Soak | 50 enable/disable cycles and 20 minutes with no growing counts and ≤5% memory drift |
| Off path | No companion sessions, planners or voices; identical player trace bytes for the same tape |

Benchmark 0, 1, 2, 4, 8, 16, 24 and 32 companions, and 48 as overload only. Cover mixed aircraft, jet closure, runway queues, low altitude, stall, finite energy and simultaneous crashes. Admission uses the lower of spatial capacity and qualified cost. Under overload, stop admission, reduce cosmetics, then retire distant sorties normally. Never lower physics rate or skip collision checks silently.

### Optimization order

1. Measure exclusive buckets before changing anything, without double counting.
2. Cache immutable data; no file reads or model construction in tick callbacks.
3. Stagger planning, not physics. Check the broad phase against an exhaustive oracle.
4. Use source-derived LODs. Starting sizes: above 80 px full, 20–80 px reduced, below 20 px simplest, with 20% hysteresis.
5. Reduce shadows, lights and particles with distance; keep physics and contact active offscreen.
6. Probe MultiMesh only for identical distant models in spatial batches, because it [culls the whole batch](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html).
7. Start with at most 8 AI engine voices ranked by audibility; always keep the player's.
8. Probe worker threads for pure planning on immutable snapshots only; follow [thread safety](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html). Reject a candidate that is slower or changes decisions.
9. Native evaluator work follows the [backend policy](../STACK.md#native-backend-policy).

Activate at most one new sortie per 0.5 s after startup.

### Repeatability

The current `openrc-companion-capture v1` links per-aircraft logs and makes no fleet-replay claim. The full fleet record must add time origins, resolved roster, all checkpoints, pilot buffers, reservations, RNG states, shared damage and wrecks, player input, and admission and settings events, with bounded memory and visible write errors. Two modes are required:

- **Accepted-input replay** feeds recorded inputs, contacts and world changes to isolate physics.
- **Decision replay** restores the fleet and reruns planning, comparing commands, grants, transitions and states.

A player-only `.orfl` cannot prove fleet equivalence once another aircraft changes contact or world state. Cross-platform byte identity is not assumed. When tuning, keep open-loop physics and closed-loop pilot evidence, because feedback can hide a changed force model.

## 7. Phased execution

### Step status

| ID | Work | Status and what is open |
| --- | --- | --- |
| **Phase 0** | Feasibility and session seam | |
| AFC-00 | Baseline, audit, cost harness | Partial. Costs at 0–3 are recorded ([R1](../research/ai-companions/AFC-00-R1/README.md), [R2](../research/ai-companions/AFC-00-R2/README.md), [R3](../research/ai-companions/AFC-00-R3/README.md), [R4](../research/ai-companions/AFC-00-R4/README.md), [R5](../research/ai-companions/AFC-00-R5/README.md)). Open: full regimes, repeats, callback budget, current 1080p baseline, separate prediction/control/recording cost |
| AFC-01 | External-driver and controllerless seams | Partial. [R1](../research/ai-companions/AFC-01-R1/README.md) and AFC-01-R2 ([shared report](../research/ai-companions/AFC-03-R2/README.md)). Open: broader nonterminal contacts, failures and start modes |
| AFC-02 | Profiles, field layout, capture | Partial. [Profiles](../research/ai-companions/AFC-02/README.md) and [R6 seeds and status](../research/ai-companions/AFC-02-R6/README.md). Open: trajectory containment, general keepouts, wider qualification, recording latency |
| **Phase 1** | Airborne MVP | |
| AFC-03 | Fleet lifecycle | Partial. [R1](../research/ai-companions/AFC-03-R1/README.md), [R2](../research/ai-companions/AFC-03-R2/README.md). Open: hot admission, generation reuse, weather joins at nonzero time |
| AFC-04 | Guidance, circuit, avoidance | Partial. [R1](../research/ai-companions/AFC-04-R1/README.md), [R2](../research/ai-companions/AFC-04-R2/README.md) and [R3](../research/ai-companions/AFC-04-R3/README.md) keep failed cases; [R4](../research/ai-companions/AFC-04-R4/README.md), [R7](../research/ai-companions/AFC-04-R7/README.md), [R8](../research/ai-companions/AFC-04-R8/README.md) and [R9](../research/ai-companions/AFC-04-R9/README.md) hold the current repairs; [R5](../research/ai-companions/AFC-04-R5/README.md) and [R6](../research/ai-companions/AFC-04-R6/README.md) measure prediction. Open: static constraints, qualified bounds, infeasible recovery, the failing two-threat fixture, endurance and cost |
| AFC-05 | View, sound, labels | Partial. [R1](../research/ai-companions/AFC-05-R1/README.md). Open: full crash presentation, target-renderer performance |
| AFC-06 | Home/Pause controls and command line | Partial. Open: recall, hot flight-setting edits, full settings |
| **Phase 2** | Runway life | |
| AFC-07 | Runway reservation | Isolated coordinator tested in [R1](../research/ai-companions/AFC-07-R1/README.md). Open: real protected volumes, manager integration, player requests |
| AFC-08 | Taxi and staging | Research. [R1](../research/ai-companions/AFC-08-R1/README.md) clears one east-south case with +0.259 m, below the 0.5 m design margin. Open: obstacle-cleared routes, graph, reservations, blocked-edge recovery |
| AFC-09 | Takeoff, landing, abort, go-around | Research. [R1](../research/ai-companions/AFC-09-R1/README.md), [R2](../research/ai-companions/AFC-09-R2/README.md): four of eight sorties pass all gates; west headwind exceeds the speed ceiling by 0.0343 m/s. Open: candidate matrix, abort, go-around, 50-sortie campaign, production states |
| AFC-10 | Energy reserve, turnaround, recall | Pending. Reserve two circuits plus one go-around; deny a sortie that cannot show it |
| **Phase 3** | Mixed aircraft | |
| AFC-11 | Qualify each other aircraft | Pending. Per-model speed, turn, energy and equipment matrices bound to source hashes |
| AFC-12 | Intent-aware avoidance | Partial. Standalone [index](../research/ai-companions/AFC-12-R1/README.md) and [static path checker](../research/ai-companions/AFC-12-R2/README.md). Open: runtime use, motion bounds, cost |
| AFC-13 | Activity scheduler, skill, weights | Partial, isolated ([AFC-07-R1](../research/ai-companions/AFC-07-R1/README.md)). Open: multi-model roster, fairness, pilots, UI |
| AFC-14 | Green paradise and Natural Random | Pending |
| **Phase 4** | Aerobatics and passes | |
| AFC-15 | Loop and roll, then linked figures | Pending |
| AFC-16 | Flyby, low pass, overtake | Pending |
| AFC-17 | Concurrency, humorous scenarios, notices | Pending |
| AFC-18 | Independent RC pilot review | Pending |
| **Phase 5** | Incidents and aftermath | |
| AFC-19 | Incident timing and mistakes | Isolated scheduler tested ([AFC-07-R1](../research/ai-companions/AFC-07-R1/README.md)). Open: physical adapters, journal, controls |
| AFC-20 | Crash presentation context | Partial. [R1](../research/ai-companions/AFC-20-R1/README.md). Open: global budgets, companion attachment, event/camera/report isolation |
| AFC-21 | Shared damage, wrecks, respawn | Pending |
| AFC-22 | Fleet checkpoint and replay modes | Offline proof in [R1](../research/ai-companions/AFC-22-R1/README.md). Open: live restore, journalled incidents, admission and world events |
| AFC-23 | Optional terminal aircraft contact | Pending |
| **Phase 6** | Scaling | |
| AFC-24 | Count, model and regime matrix | Partial: one neutral-trim workload at 0–3. Open: repeats, cold start, all-visible/offscreen, other models, queues, crashes |
| AFC-25 | Allocation, query and LOD work | Partial: two exact controller and observation savings (AFC-00-R3, AFC-00-R5). Open: callback budget, LOD and resource sharing, captures |
| AFC-26 | Voices, effects, cost-aware admission | Pending |
| AFC-27 | Planning workers, counts up to 32 | Pending and conditional on profiling |
| **Phase 7** | Release | |
| AFC-28 | Full settings, Help, focus, translations | Partial for current controls ([AFC-05-R1](../research/ai-companions/AFC-05-R1/README.md)) |
| AFC-29 | Ambience, readability, notice tuning with pilots | Pending |
| AFC-30 | Exports, clean packages, bug report | Partial: source-tree [parser gate](../research/ai-companions/AFC-20-R1/parser-gate-20261021/README.md). Open: packages, missing-profile refusal, platforms, full tests |
| AFC-31 | Compatibility matrix and instructions | Pending |
| AFC-32 | Final regression and owner acceptance | Pending |

### Phase acceptance

- **Phase 0:** one externally driven session matches the original path; two sessions share no control, weather or energy state; at least one companion is feasible without a player regression.
- **Phase 1:** 20 calm seeded runs of 10 simulated minutes with three companions, with no AI-caused terrain contact, exclusion incursion or unexplained saturation. After joining: altitude error p95 ≤3 m, airspeed ≤2 m/s, cross-track ≤8 m. A scripted player crossing causes early avoidance. Off keeps identical player traces. Test 30/60/144 fps and jittered rendering.
- **Phase 2:** 50 complete Stik sorties across directions and qualified weather with no volume overlap. A landing needs wheels inside the runway, ≤0.5 m/s for 2 s while supported, no terminal damage, then vacating. Ten deliberate incursions each cause the right hold, abort or go-around.
- **Phase 3:** qualify 4–8 active aircraft. Ten 20-minute mixed seeds without unintended collision or exclusion entry. Weather outside a profile blocks new sorties and starts the tested escape.
- **Phase 4:** each maneuver has 30 successful seeds and 10 invalid entries refused or aborted. Three activities overlap for ≥30 s in a six-aircraft fixture.
- **Phase 5:** ≥30 injected opportunities per incident family show recovery and, where qualified, physical failure. A scheduler-only check of 100,000 simulated minutes stays in its predeclared 99% Poisson interval. Eight rapid crashes obey effect caps and keep every occupied region. AI crashes never pause the player or touch the player's accident archive. Build the AFC-22 record foundation before connecting AFC-19…21 to runtime.
- **Phase 6:** budgets pass for each advertised hardware, profile and count, using three 120 s foreground runs after 30 s warmup plus a 20-minute soak. The released count is the highest qualified value.
- **Phase 7:** a new user can enable three companions, choose aircraft, change settings, request a landing, remove traffic and return to Off using only the UI. Native packages pass on supported platforms.

## 8. Verification

Use the [checked runner](../tools/shared.md#one-godot-script); the evidence index lists the current focused groups. New tests must cover:

| Area | Cases |
| --- | --- |
| Data | Changed ID or hash, bad units, nonfinite values, unsupported feature, field mismatch, empty pool, excess count, future schema |
| Session and flight | Control mapping applied once; per-session energy, gear and flap independence; no pose edits between lifecycle boundaries |
| Traffic | Head-on, crossing, overtake, incursion, simultaneous requests, stuck taxi edge, wind reversal, no feasible escape |
| Lifecycle | Remove, recall, spawn refusal, late callback, individual crash or fault, every hold, restart, player crash, exit |
| Replay | Restored continuation, both replay modes, mid-flight spawn, mismatched sources, incomplete recordings |
| Presentation and product | Binding, CG, hinges, LOD, no camera or report theft, save/cancel, localization, focus, package resources |

Diagnostics keep these invariants: finite state, bounded inputs, one step per live session per tick, no duplicate IDs, grants or events, bounded queues, and no transition through a hold. A failure names aircraft, generation, tick, activity and source identity.

## 9. Unknowns and defaults

| Unknown | Resolve in | Default until then |
| --- | --- | --- |
| Count the target host supports | AFC-00/24 | Lower qualified count; larger presets unavailable |
| Global weather origin for late spawns | AFC-02/03/22 | Static launch roster |
| Trustworthy envelopes and gains | AFC-02/11/18 | Conservative circuits for qualified models only |
| Taxi, approach and recovery space per field | AFC-07…09/14 | Airborne only |
| Mutable caches and builder startup cost | AFC-00/05/25 | Per-instance state, prebuild at launch, cap count |
| Paired contacts and shared damage | AFC-21…23 | Aircraft contact Off |
| Whether humorous errors stay readable and credible | AFC-18/29 | Disable the scenario |
| Night, strong wind and turbulence | AFC-11/29 | Qualified daylight weather only |
| Platform ceilings | AFC-24…30 | Publish per platform; no extrapolation |
| Fleet recording cost | AFC-22/24 | Opt-in capture. A production journal must move writes off the tick without changing order |

A feature with an open gate stays disabled and documented. A good AI circuit shows a working controller, not a validated airplane.
