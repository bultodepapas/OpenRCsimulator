# GOD TEST physical courses, contact evidence and controllable laps

Date: 2026-12-07. Owner: GOD TEST tooling, coordinated with fixed-wing ground
contact, drone racing and ground-vehicle owners. Prefix: **GOD-PC**.

This specification extends the [owning GOD TEST plan](god-test.md). The initial
implementation adds **20 experimental executable presets**; the catalog below
defines **32 distinct capabilities and investigations**, including work that
remains planned. A preset's existence does not establish that its pilot completes
the route. The [dated implementation record](../research/god-test/2026-12-07-physical-courses.md)
owns actual results, failures and qualification limits. The [operating guide](../../tools/godtest/README.md#physical-course-experiments)
owns commands. Existing [audit remediation](god-test-hardening.md) and
[settings, display, audio and agent workflows](god-test-expansion.md) remain open.

## 1. Intended experience

A developer should be able to choose **vehicle → course → objective → pace**,
inspect a resolved request, and run it with a bounded time and evidence budget.
Useful objectives include taking off from the runway, passing a real sequence
of drone gates, driving a complete car lap, traversing a ramp slowly, and jumping
it quickly with a stable landing. Failure should say which condition was unmet,
at which accepted tick, with the relevant observation attached.

The first version uses named CLI presets and existing campaign commands. It does
not introduce a scenario editor or another remote-control server. A later UI can
expose the same versioned request and result contracts. Simple presets remain
the default; route geometry, acceptance thresholds and evidence settings belong
in the advanced view and resolved manifest.

### What precision means here

The simulation remains fixed at 240 Hz with float64 physical state. The pilot
sends ordinary controls. An independent observer records accepted ticks; a
Python reducer verifies the resulting path and events. It never awards coverage
solely because the pilot reports `done`.

Measured simulation outputs, modeled parameters, software verification,
real-world physical validation and target-device performance are separate claims.
For example, a reported friction coefficient is the coefficient selected by the
model. Establishing whether that value represents real dirt requires independent
measurements and an identified tyre/surface pair.

## 2. First implementation: 20 presets

The executable source of truth is [course_catalog.py](../../tools/godtest/course_catalog.py).
The current parent schema remains `openrc-godtest-scenario-v1`, with an optional
closed, versioned `course` object using `openrc-godtest-course-v1`.

| Presets | Count | Requested experiment |
|---|---:|---|
| `runway-takeoff-calm`, `runway-takeoff-steady`, `runway-takeoff-crosswind`, `runway-takeoff-gusty` | 4 | Stock Stik: supported runway roll, continuous wheel separation and climb to 18 m AGL. A refused ground start is a failed preparation. |
| `drone-oval-lap`, `drone-tower-lap` | 2 | One complete, directed lap through the actual selected course's gates. |
| `drone-oval-race`, `drone-tower-race` | 2 | Three laps with the normal countdown, GO and race-finish event. |
| `{bisonte,nitro}-slow-{circuit,tabletop,step_up}` | 6 | A full car lap or named obstacle traversal at the 2.3 m/s target, followed by a stable stop. |
| `{bisonte,nitro}-fast-{circuit,tabletop,step_up}` | 6 | A full lap at the 4.55 m/s target, or a named jump with an airborne interval and stable landing/stop. |

All use the complete lifecycle: startup, selection, loading, their physical
phase, Home and shutdown. They use continuous Club Field entry. Drone courses
use the existing reference backend and keyboard/Angle input path; a required
native backend is refused. Car starts use the authored `track_start` spawn.
Unsupported combinations and unknown keys are rejected before launch.

These are calibrated workload targets, not vehicle specifications or universal
autopilots. Slow ramps need not become airborne. Fast circuit laps need not jump
every feature. Fast named-obstacle cases require an actual jump at that feature.
The admitted speed window is 90–130% of target for 120 consecutive accepted ticks;
whole-course peak speed is reported separately, including downhill overshoot.

## 3. Physical capability catalog

“Implemented experiment” means code exists and can produce passing or failing
evidence. Consult the dated record before treating one as a reliable regression
gate. “Planned” means it is not an executable capability in this change.

| ID | Capability | Evidence and acceptance intent | State / phase |
|---|---|---|---|
| PC-01 | Runway takeoff from rest | Initial accepted velocity, actual wheel positions and loads; supported roll, sustained separation, positive climb. | Implemented experiment / 1–2 |
| PC-02 | Steady-wind runway takeoff | Same request and observed wind identity; compare roll distance, drift and liftoff speed. | Implemented experiment / 2 |
| PC-03 | Crosswind ground-start admission | Require a valid supported start before motion; preserve solver refusal and its reason. | Implemented experiment / 2 |
| PC-04 | Gusty runway departure | Deterministic weather identity; runway containment through wheel separation and climb. | Implemented experiment / 2 |
| PC-05 | Runway, mown grass and rough-ground friction comparison | Same identified aircraft/tyres and launch demand; per-wheel material, force, slip and travel. Separate starts require new admission. | Planned / 2 |
| PC-06 | Idle hold, breakaway and controlled taxi | Hold at rest, ramp throttle, locate first sustained motion; direction and residual drift. | Planned / 2 |
| PC-07 | Rejected takeoff and braking | Accelerate to a declared speed, abort normally, measure stopping distance and runway margin. | Planned / 2 |
| PC-08 | Touchdown, bounce and settled rollout | Contact episodes, maximum rebound height, sink speed, pitch, gear compression and eventual sustained support. | Planned / 2 |
| PC-09 | One directed oval drone lap | Normal arm/countdown/GO; every actual gate in order, corroborated by accepted position chords and apertures. | Implemented experiment / 3 |
| PC-10 | Full oval drone race | Three laps, consistent lap clocks and an actual finish on the same attempt. | Implemented experiment / 3 |
| PC-11 | Tower-course drone lap | Gate-height changes and ordered ascent/descent through actual openings. | Implemented experiment / 3 |
| PC-12 | Full tower-course race | Three repeated vertical-course laps without impact, reset or missing gate. | Implemented experiment / 3 |
| PC-13 | Wrong-way gate rejection | Deliberate reverse crossing must not count; retain normal direction, aperture and speed evidence. | Reducer control; live scenario planned / 3 |
| PC-14 | Missed gate and recovery | A skipped gate must remain uncredited; a declared legal return path recovers it without resetting. | Planned / 3 |
| PC-15 | Drone speed ladder and battery load | Low/nominal/high route pace with motor saturation, tracking error and energy; independently admit each profile. | Planned / 3 |
| PC-16 | Drone pause, resume and disarm boundaries | Frozen accepted state while paused; fresh input ownership, no stale arm or false lap credit. | Planned / 3, 5 |
| PC-17 | Slow electric-truck full lap | All six directed route gates, lane containment, demonstrated pace and stopped supported finish. | Implemented experiment / 4 |
| PC-18 | Fast electric-truck full lap | Same full route with the faster pace window; report speed peaks and corner error. | Implemented experiment / 4 |
| PC-19 | Slow Nitro full lap | Ordinary throttle must negotiate slopes; no start-line recross or wheelspin-only progress. | Implemented experiment / 4 |
| PC-20 | Fast Nitro full lap | Full route with actual faster travel, measured stopping and explicit damage rejection. | Implemented experiment / 4 |
| PC-21 | Slow tabletop traversal | Cross entry and exit, visit the named feature and stop safely; jumping is not required. | Implemented for both cars / 4 |
| PC-22 | Fast tabletop jump | One continuous wheel-and-hull unsupported interval at the tabletop, then an upright supported landing and stop. | Implemented for both cars / 4 |
| PC-23 | Slow step-up traversal | Attribute progress to step-up, including the earlier tabletop on the approach without confusing their evidence. | Implemented for both cars / 4 |
| PC-24 | Fast step-up jump | Credit the step-up's own airborne episode; an earlier tabletop jump is insufficient. | Implemented for both cars / 4 |
| PC-25 | Rollers and repeated rebounds | Separate every support/airborne episode; measure spacing, compression peaks, rebound height and settling. | Planned / 4 |
| PC-26 | Split grip, off-track and recovery | Per-wheel left/right material identity, yaw and slip; expected off-track classification and a separate recovery policy. | Planned / 4 |
| PC-27 | Braking and reverse manoeuvre | Defined initial speed, brake command, stopped hold, then an explicit reverse interlock and path. | Planned / 4 |
| PC-28 | Landing damage boundary | Controlled low/medium/high-energy landings; report numeric suspension/body damage even when visual stage remains intact. | Damage observation implemented; calibrated sweep planned / 4 |
| PC-29 | Physics invariance across render rates | Identical accepted inputs and clock at 30/60/120/render-stall conditions; compare physical receipts with a stated tolerance. | Planned / 5 |
| PC-30 | Contact audio tied to physical events | Wheel roll, impact, airborne silence and landing cues match accepted events; retain bus/tap/driver evidence. | Planned / 5 |
| PC-31 | Camera and settings during a course | FPV/chase/pilot switches, settings Keep/Revert and pause/resume preserve the active session and route progress. | Planned / 5 |
| PC-32 | Agent regression and failure minimization | Machine-readable failure tick, contract, reproduction manifest and minimal failing interval; deterministic seed and bounded campaign. | Basic receipts implemented; minimization planned / 6 |

## 4. Evidence contracts

### Runway roll, liftoff and friction

Record the accepted initial state and reject a moving start above the declared
0.05 m/s speed bound. Require at least 120 consecutive supported ticks,
at least 0.5 m of positive runway-direction travel, then 120 continuously clear
ticks and a climbing endpoint at or above 18 m AGL. Every loaded wheel footprint
must remain inside the prepared runway rectangle while supported. Short airborne
episodes before 120 clear ticks are recorded as provisional roll rebounds;
their duration and peak body AGL are retained. Liftoff is confirmed only after
the full clear interval. Returning to wheel contact after that confirmation
fails this takeoff contract. Landing-bounce experiments need their own policy.

The observer records the actual wheel load, longitudinal/lateral force, slip,
rolling force, compression and modeled coefficients at the accepted state.
It uses the existing pure contact evaluator, without changing vehicle state.
Force-work integration and empirical friction estimation are later work; a
coefficient range alone is not a validated friction experiment. See the existing
[wheel contact law](../../app/physics/ground_wheels.gd) and
[takeoff integral check](../../app/tests/test_takeoff_roll.gd).

### Drone gates and laps

Freeze the actual prepared gate identity and geometry, not an assumed circular
route. Gate credit requires the correct attempt, order and lap number, a forward
crossing inside the real aperture, and a compatible accepted time. The event
stream must contain the normal countdown and GO. A lap case ends after one lap;
only a three-lap race with a finish event earns race completion. Impact, scrape,
damage, crash, teleport/reset or unresolved crossing invalidates the run.

The route uses [RaceDirector](../../app/sim/race/race_director.gd) through the real
multirotor activity input contract. A controller's desired path does not replace
the race adjudicator or prove the drone actually traversed the gates.

### Car route, jump and landing

Derive route gates and obstacle windows from the actual prepared dirt track.
Independently reconstruct directed progress from accepted body positions. The
car must remain in the declared lane and cross the full ordered route. Pace is
corroborated by position changes so spinning wheels or a fabricated velocity
channel cannot satisfy travel.

A jump requires at least 20 consecutive accepted ticks with **no wheel and no
hull support**, associated with the named takeoff window. Separate short hops
must not be added together. Finish requires 120 consecutive supported ticks
below 0.3 m/s and an upright-body projection of at least 0.90. Any new body or
suspension damage beyond numerical tolerance, reduced drive authority, wall
contact, reset or recovery fails the current clean-run policy. Future expected
damage scenarios must declare different acceptance explicitly.

Per-wheel forces and slips are observed now. The ground-vehicle API does not
currently expose per-wheel material identity; the reported material sample is
explicitly the body centre. It must not be relabeled as four tyre measurements.
See [airfield track data](../../app/data/ground_vehicle/airfield_track.json),
[car session telemetry](../../app/sim/ground_vehicle/session.gd) and
[existing track checks](../../app/tests/test_rcv_airfield_track.gd).

### Integrity, failure and cost

Retain `course-evidence.jsonl` with header, phase begin, accepted samples/events,
phase end and trailer. Bind the stream to actual vehicle, model, field, course,
backend, cycle and phase index. Match the SHA-256 and counts to the runtime
receipt. Missing, malformed, nonfinite, discontinuous, reordered or incomplete
evidence cannot earn coverage. Failed attempts keep diagnostic evidence.

The stream is bounded to 500,000 samples, 20,000 events and 512 MiB. These are
whole-run limits, so high repeat counts can exhaust the budget even when each
individual course is short. Record observer time and report capture mode before
using results for performance comparisons. High-frequency collection can change
host timing; software trajectory success is not a frame-pacing qualification.

## 5. Delivery phases and subphases

| Phase | Subphases and concrete deliverables | Exit evidence |
|---|---|---|
| **0 — Admission and scope** | **0.1** Identify actual vehicle/start/course/backend; **0.2** add closed versioned request fields; **0.3** reject unsupported combinations and expose 20 presets through discovery/dry run. | All 20 resolve; invalid combinations and unknown fields fail; old presets retain their contracts. |
| **1 — Evidence foundation** | **1.1** accepted-tick collector; **1.2** independent path/event reducer; **1.3** hash/count/lifecycle binding, bounds, teardown and failure preservation; **1.4** pre-phase idle and start-state checks. | Positive controls plus moving-start, missing-tick, forged-gate, corrupt-stream, wrong-cycle and late-damage counterexamples. |
| **2 — Runway and rebounds** | **2.1** supported roll/liftoff/climb; **2.2** wind/start admission and per-wheel coefficients; **2.3** taxi/abort/surface matrix; **2.4** contact episodes and bounce/settle metrics. | Real accepted sessions for admitted profiles; independent geometry and loads; physical parameter claims require external measurements. |
| **3 — Drone courses** | **3.1** normal course selection, keyboard input and arming; **3.2** oval lap; **3.3** tower lap and full races; **3.4** missed/reversed gates and pause/disarm recovery. | Actual gate/lap/finish events agree with accepted geometry; repeatable clean laps; no accidental contact credited as success. |
| **4 — Car tracks and jumps** | **4.1** slow full lap for both models; **4.2** faster circuit with explicit pace window; **4.3** slow obstacle traversal; **4.4** named jumps and settled landing; **4.5** rollers, grip/braking and calibrated damage sweeps. | Directed course progress and real speed; separate airborne episodes; numeric damage and settled support, including negative cases. |
| **5 — App, settings and presentation** | **5.1** rendered Home-to-shutdown runs; **5.2** cameras and pause/settings during motion; **5.3** contact audio; **5.4** render-cadence invariance and native/reference comparison on supported domains. | Independent UI, audio and drawable evidence with explicit device/capability scope. Reuse the functional expansion plan's owners. |
| **6 — Developer and agent workflow** | **6.1** curate proven smoke/regression packs; **6.2** machine-readable phase/metric/failure contracts; **6.3** rerun/minimize a failure from its saved request; **6.4** CI budgets, repeatability and host qualification. | Deterministic discovery and bounded campaigns; retained source/engine identities; failed mandatory cases cannot disappear from the roster. |

Phases 0–1 provide the common infrastructure. Phases 2–4 can proceed in parallel
after that contract is stable. Phase 5 depends on reliable physical scenarios;
it should not confuse a pilot accident with a settings or renderer regression.
Phase 6 can expose experimental discovery early, while regression-gate promotion
waits for repeated source-stable results and the appropriate product environment.

## 6. Promotion and maintenance

Keep experimental profiles out of fixed default `all-v1` and quick smoke packs.
Promote one profile at a time after clean real-session execution, independent
reduction, the normal rendered product route and repeatability checks. Preserve
known failures as diagnostic experiments with their observed reason.

Changes to route geometry, controller law, tolerance, accepted input path or
required evidence require a reviewed contract/profile change and new evidence.
Do not tune simulation laws, damage thresholds, support flags or accepted
timesteps merely to make a controller pass. If the physical result is wrong,
reduce it to the owning physics subsystem with the original failing trajectory.

The next extension should add detailed rebound episodes and friction comparison
receipts before adding dozens of arbitrary sliders. That makes subsequent
surface, suspension, speed and weather options useful and inspectable.
