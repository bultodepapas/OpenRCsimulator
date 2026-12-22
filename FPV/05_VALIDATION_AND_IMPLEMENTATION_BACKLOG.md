# FPV test-case ledger and open ideas

**Status:** the first free-flight and racing slice of this backlog is implemented. This file keeps the **case definitions that tests cite by ID**, and the FPV ideas nobody has built. Current work order and release gates: [drone racing plan](../docs/plans/drone-racing.md#open-work). It also absorbs the open parts of files 11 and 14.

**How to read status.** "Tested" means a test under `app/tests/` names the ID. It does not mean that every condition in the row is covered, or that hardware or physics was validated. Unmarked cases are not named by any test.

## Open work

| Subject | What is missing | Cases |
| --- | --- | --- |
| Rates and settings screen | The backend exists in [rates.gd](../app/physics/multirotor/rates.gd); no screen, preview or import action. Design: [08](08_SETTINGS_SCHEMA_IMPORT_AND_TESTS.md) | CFG, IMP, UX-01/04 |
| Real devices | Radio with the transmitter off, ambiguous device IDs, hotplug, focus | INPUT-07…10, UX-02, OSS-UX-01 |
| Performance and endurance | Whole-tick p95, 1080p pacing, latency, ten minutes, 30 cycles | PERF, END |
| Located sub-tick events | Stops, crash and depletion act at the end of the tick | EVENT-01, 03…05 |
| Physical evidence | No measurement of the selected build exists | PHYS, DATA-09 |
| Practice features, authoring, comparison and firmware harnesses | [Optional packages](#optional-packages) | below |

<a id="3-transaction-and-lifecycle-checks"></a>

## 1. Transaction and lifecycle cases

TX-01…10 are tested in [test_sf_framed_sampled.gd](../app/tests/test_sf_framed_sampled.gd).

| ID | Case | Required result |
| --- | --- | --- |
| TX-01 | Sample the same accepted frame twice | Same bytes; one accepted sample per tick |
| TX-02 | Malformed k1, k2 or k4 after a new command | All state restored; sticky fault and pause; no recorder row or event |
| TX-03 | A stage changes sample arrays or registered config, or reenters a callback | Refused, guarded state restored. The guard is finite, not a sandbox |
| TX-04 | Substeps and trial stages | One held command; no extra PID, filter or throttle update |
| TX-05 | Each joint-stage dispatch route | Correct stage family; no silent legacy path |
| TX-06 | Prepare a reset while a flight and recorder run | A refusal changes nothing; an accepted frame publishes together |
| TX-07 | Commit a reset on another owner or changed identity | Refused; prior flight intact |
| TX-08 | Restore an old checkpoint after later commands or a crash | Next tick equals a fresh control from that checkpoint |
| TX-09 | An observer fails after an accepted tick or reset | Committed observer fault, not a rollback |
| TX-10 | An observer takes a checkpoint inside a kernel signal | Input cursor, controller and race belong to the same tick |

<a id="4-data-physics-and-event-checks"></a>

## 2. Data, physics and event cases

| IDs | Cases | Status |
| --- | --- | --- |
| DATA-01…04 | Missing or unknown keys, wrong unit or type, NaN, duplicate motor, bad spin, bad hash or law: reject before the session is replaced | Tested: [test_mr_data.gd](../app/tests/test_mr_data.gd) |
| DATA-05…08 | Independent mass, CG and inertia; positive-definite inertia; prop clearance, 5.0 versus 5.1 in; impossible hover; reproducible generator bytes | Tested, same file |
| DATA-09 | Separate whole flights for fit and validation; documented frames, filters, time alignment and per-regime residuals | Open (DR-40) |
| PHY-01 | Motor and spin signs in FRD; wrench `[4, .08, .04, .008]` maps to `[.5, 1.1, 1.3, 1.1]` N | Tested: [test_mr_allocator.gd](../app/tests/test_mr_allocator.gd) |
| PHY-02 | Free angular-momentum conservation; 100 W motor-work oracle with the kinetic cross term | Tested: [test_mr_controlled_plant.gd](../app/tests/test_mr_controlled_plant.gd) |
| PHY-03 | Hover with unequal hubs, CG and loads, at minimum and full pack | Screen in test_mr_data.gd |
| PHY-04 | Drag passivity in air-relative axes; wind and frame covariance; no double-counted drag. Wind can do work in the world frame | |
| PHY-05 | One shared bus: equal, mixed active/coasting, disabled and unequal motors, zero pack resistance, near-equality of the active set | Tested: [test_mr_electric_bus.gd](../app/tests/test_mr_electric_bus.gd) |
| PHY-06 | Stage power identities; charge, chemical, terminal and loss books | Tested |
| PHY-07 | `Q→0`, stopped rotor, overrun, zero drive, armed idle | Tested |
| PHY-08 | No unsupported reverse current. The one-quadrant bridge must never return current; the shipped damped bridge books signed current | Tested |
| PHY-09 | Manufacturer rows against RPM and voltage, withheld-row residuals, static-domain bounds | Consistency screen only; not validation |
| EVENT-01…03 | One and four simultaneous stops; stop with depletion; root on an interval endpoint; bounded work | EVENT-02 names pack depletion; located stops open |
| EVENT-04, 05 | Crash at mid-tick with drive cut in later subintervals; crash tied with depletion or stop | Open: the cut acts at the tick endpoint |
| EVENT-06…08 | Cut latch through reset and restore; work cap; rejected post-event stage rolls everything back | EVENT-06 tested |
| CONTACT-01…05 | Pad support, friction and tip-over, armed idle, touchdown, swept prop and hull against terrain, posts and edges, stationary-blade hull | 01, 03, 05 tested |

**Tolerances.** Freeze absolute and relative tolerances per quantity before looking at results. The Python oracles use `1e-10` for well-scaled synthetic values; that is not a trajectory, sensor or manufacturer tolerance. For events, compare time, state and work with a refined or analytic solution instead of expecting fourth-order convergence across the event. Agreement between two paths that share a helper is not independent evidence.

<a id="5-controller-and-numerical-qualification"></a>

## 3. Controller and numerical cases

| ID | Case and required evidence | Status |
| --- | --- | --- |
| CTRL-01 | Acro commands on each axis: right direction, zero-stick rate target, no self-leveling | Tested |
| CTRL-02 | Bounded, deterministic allocation; requested, allocated and produced wrench kept apart | Tested |
| CTRL-03 | Low throttle and Airmode; documented collective shift; disarm always wins | Tested |
| CTRL-04 | Sustained saturation and release; correct anti-windup; stable recovery | Tested |
| CTRL-05 | Mode switches and Angle limits; no yaw or derivative kick; inverted entry | Tested |
| CTRL-06 | Low voltage, changing load and unequal motors; no nominal-voltage claim | Range named in the test header |
| CTRL-07…09 | Full signed rate curves and caps with no double expo; multi-profile import; unknown fields reported | Tested: [test_mr_rates.gd](../app/tests/test_mr_rates.gd) |

<a id="num-01--plant-refinement-at-fixed-control-times"></a>

**NUM-01, plant refinement.** Hold controller samples at `k/240` s with the same tape and initial state. Refine only plant steps: `h`, `h/2`, `h/4`, and further if the reference still moves. Cover hover, throttle punch and chop, axis doublets, sustained rotation, descent, contact and stop or depletion. Contact and event cases need their own convergence reading.

<a id="num-02--controller-samplephase-qualification"></a>

**NUM-02, controller sample rate.** Compare 240 Hz with 960 Hz, then 1920 Hz when needed, on a refined plant. Every controller sample needs **fresh** plant feedback; four solver substeps are not four feedback samples. Use a continuously timed pilot tape and explicit sample phase.

- Screen: rise-time error ≤15%, settling-time error ≤20%, overshoot difference ≤5 percentage points. These are development choices, not real-aircraft fidelity.
- Fixture: one axis, 0 to ±200 °/s after 0.2 s at rest, held 1.0 s, then back to zero for 1.0 s. Rise is 10–90%. Settling is first entry into a ±5% band held to the end, with at least 0.1 s dwell.
- No settling, sign reversal or an unresolved reference is a failure or an inconclusive result, never a zero metric.
- Test full-stick, saturation, combined axes and voltage sag separately, with the expected limit written down first.
- If 240 Hz fails, qualify a generic faster sampled-event protocol. Never fix it through render callbacks.

Both run in [test_mr_sample_rate.gd](../app/tests/test_mr_sample_rate.gd).

<a id="6-input-replay-and-route-checks"></a>

## 4. Input, replay and route cases

| IDs | Cases | Status |
| --- | --- | --- |
| INPUT-01…03 | Endpoints, center, inversion, axis signs, absolute and rate throttle, pre-expo output | Tested: [test_mr_input.gd](../app/tests/test_mr_input.gd) |
| INPUT-04…06 | High arm switch at entry, high throttle, OFF then ON, bounce, disarm in Airmode, new source generation | Tested |
| INPUT-07, 08 | Pause, focus loss, unplug; no integration while held; low-throttle recovery; explicit zero-throttle recovery | Software parts tested; devices open |
| INPUT-09 | USB receiver present with the transmitter off; ambiguous IDs. Do not invent failure detection | Open |
| INPUT-10 | Direct launch, Home and airplane-to-drone switch use the same input-buffer policy | Open |
| REPLAY-01, 02 | Complete baseline; recording from mid-flight; full state, events, controller and race match | Tested: [test_mr_flight_log.gd](../app/tests/test_mr_flight_log.gd), [test_race_session_replay.gd](../app/tests/test_race_session_replay.gd) |
| REPLAY-03, 04 | Truncated or corrupt log; data, rates, world or course mismatch. No exact claim | Tested |
| REPLAY-05 | A candidate controller reruns feedback from the same **pilot** tape, never from motor duties | Tested |
| REPLAY-06 | Recorder, I/O and observer faults stay bounded and truthful | Tested |
| ROUTE-01…04 | Home and direct launch, unsupported options refused, no airplane trim, failure or Workshop fallthrough | Headless parts: [test_mr_activity.gd](../app/tests/test_mr_activity.gd) |
| ROUTE-05…07 | Rapid switching, preview cancel, return to Home, fresh export | 05, 06 headless parts; export open |

Exact replay needs a complete log, matching identity and `solver_changed=false`; `exact=true` alone is not enough.

<a id="7-race-acceptance"></a>

## 5. Race cases

RACE-01…15 are named by the `test_race_*.gd` files.

| ID | Case | Expected result |
| --- | --- | --- |
| RACE-01 | Bad axes, sizes, IDs, tilt or field mismatch | Refused before the activity starts |
| RACE-02 | Gate visual, solid frame and aperture | Aligned; frame is solid at speed |
| RACE-03 | Course, world or rule change after a checkpoint | Restore refused |
| RACE-04 | 40 m/s fixture in [04 §3](04_FPV_RACING_INPUT_AND_PRESENTATION.md#3-race-scoring-and-atomic-publication) | Crossing at 1.25 ms; edge excluded |
| RACE-05 | Wrong way, coplanar start, exact endpoint | No false or double score |
| RACE-06 | Near-tangent, high curvature, cross-and-return, uncertainty over an edge | Score only when the whole uncertainty is inside; otherwise unresolved |
| RACE-07 | Two gates in one accepted interval | Ordered; the sequence advances twice |
| RACE-08 | Crash near a crossing | Deterministic. The current policy voids every crossing on a crash tick; the historical rule used a 1 µs tie window |
| RACE-09 | Endpoint corrected after integration | No score from a path that was not accepted |
| RACE-10 | Missing or invalid path evidence | No score; counted as unresolved |
| RACE-11 | GO at tick 720 with throttle high or low, source loss, failed GO tick | No drive before GO; a refusal stays inhibited |
| RACE-12 | Missed gate, then a correct return | Lap continues; order is never skipped |
| RACE-13 | Crash or reset after one or two laps | Whole attempt aborts; finished laps and reason kept |
| RACE-14 | Pause; failed save; full outbox | Clock freezes; records kept; replacement refused when full; retry is idempotent |
| RACE-15 | Restore around a gate and finish | Same laps, events and order |

Still open: the same tape at 30, 60 and 144 frames/s render caps, and crash-durable results.

<a id="8-presentation-endurance-and-native-qualification"></a>

## 6. Presentation, endurance and performance cases

| IDs | Gate | Status |
| --- | --- | --- |
| VIS-01…04 | Camera axes at 0° and 40° tilt, upright, rolled and inverted; FOV conversion at 16:9 and 4:3; bars, resize and clipping | Math tested: [test_mr_camera.gd](../app/tests/test_mr_camera.gd); native view open; no 4:3 mode |
| VIS-05…07 | Rotor visuals from achieved speed; truthful OSD; licensed sound; first frame, pause, crash and teleport history | Headless parts tested |
| VIS-08 | English and Spanish readability; fresh-package assets; 1080p first | Open |
| END-01 | Ten-minute free-flight and race tapes | Open |
| END-02 | Thirty arm, takeoff, land, disarm and reset cycles without stale state, growth or duplicates | Open |
| PERF-01 | Whole-step cost on a named idle host, raw per tick; target p95 ≤500 µs | Measured over budget; see the plan |
| PERF-02 | 60 s warmed 1080p pacing with raw timestamps | Open |
| PERF-03 | Stick to marker, and stick to scene; choose a target only after the boundary is fixed | Open |

Method for all three: [04 §4](04_FPV_RACING_INPUT_AND_PRESENTATION.md#4-performance-pacing-and-latency).

<a id="9-selected-build-physical-campaign--dr-3940"></a>

## 7. Physical campaign (DR-39/40) — nothing measured yet

Use the exact assembly in the product data, guarded test equipment and qualified operators. Keep calibration and uncertainty with the data.

| ID | Measurement | Supports |
| --- | --- | --- |
| PHYS-01 | Component masses, battery position, CG, inertia | Mass inventory and inertia |
| PHYS-02 | Static sweep: synchronized thrust, torque, RPM, bus voltage, pack current | Static maps and electrical losses |
| PHYS-03 | Spin-up, spin-down and throttle steps at several voltages with declared ESC settings | Actuator and braking response |
| PHYS-04 | Pack open-circuit voltage, charge and resistance | One-pack parameters |
| PHYS-05 | Blackbox plus independent motion data for steps, rolls, punch, chop, descent and forward flight | Response inside the measured envelope |
| PHYS-06 | Experienced FPV pilot card, baseline against candidate | Handling evidence, not physical agreement |

Freeze fit and validation maneuvers before tuning. Name the regimes without data: high speed, axial descent and propwash, rotor stop and restart. Do not calibrate every effect on the flight later called validation.

<a id="optional-packages"></a>

## 8. Optional packages

Package IDs P01–P26 belong to this pack; DR IDs own delivery. **P01–P07, P10 and P12–P15** produced the first playable slice, with the limits in the [plan](../docs/plans/drone-racing.md). P08 (powertrain) and P09 (contact) shipped as estimates. The rest:

| Package | Scope | State |
| --- | --- | --- |
| P11 (DR-21/22) | Controller, endurance and whole-step cost on final data | Open |
| P16 (DR-04/38/39/40) | Advanced rotor law, pilot campaign, measurements | Open |
| P17, P18, P21 (DR-10/14/15/17/29) | Settings schema, import, screen, support report | Curves, validation and importer exist; screen and profile storage open |
| P19a / P19b (DR-09a, SF) | Faster sampled-event protocol if NUM-02 fails; later sensor, filter and telemetry harness | Not built |
| P20 | Optional feedforward, TPA, anti-gravity, launch control, dynamic idle, voltage compensation; one at a time | Not built |
| P22 | Practice usability | [UX cases](#practice-and-usability) |
| P23 (DR-27/28/30) | Local ghost, read-only replay inspection, short drills | Not built |
| P24 (DR-23/24/32) | Local course authoring | Not built |
| P25 (DR-04) | [Source-pinned comparison harness](#p25-comparison-harness) | Not built |
| P26 (DR-09a/15/17) | [Firmware bridge study](#p26-firmware-bridge) | Not built |

### Practice and usability

**Direction.** A radio-first practice activity that can grow into credible local racing. Its value is clear aircraft data, repeatable control and inspectable evidence, not content volume. Free flight must never sit behind a career. Replies to "it feels wrong" should be tied to a maneuver (coast after a chop, low-throttle control, roll start, overshoot on reversal, sticky contact), never a universal "realism" slider. Evidence: [10](10_FPV_SIMULATOR_APPROACHES.md) and [12](12_SIMULATOR_EVIDENCE_LEDGER.md).

| ID | Required observation |
| --- | --- |
| UX-01 | Raw and mapped channels, reversal, endpoints, deadband and the effective rate curve explain the live result; no hidden double shaping |
| UX-02 | A missing switch, reconnect or changed device ID leads to a clear diagnosis and recovery; a fresh arm is still needed |
| UX-03 | Reset installs the declared start state and charge; hold and cancel keep the accepted state; race restart keeps the old result |
| UX-04 | A returning launch validates saved content and starts disarmed; settings apply through the held reset |
| UX-05 | Lessons can be repeated and skipped; assistance changes are explicit |
| UX-06 | At 1080p the next gate and direction are clear without color alone. Say "no required crossing registered" or "unresolved"; never invent a reason from the rendered mesh |
| UX-07 | The local core works offline; missing optional content and profile migration keep user data |
| PRACTICE-01 | A ghost from another course, model, class or incomplete run is refused or labeled noncompetitive; a ghost has no physical effect |
| PRACTICE-02 | Complete replay, sampled playback and video export are labeled by what each guarantees |
| PRACTICE-03 | Results show failures and compatible history beside the best time; a committed finish survives a failed save |
| AUTHOR-01 | Spawn, gate and rule data round-trip without a change of meaning |
| AUTHOR-02 | Reversed, overlapping, unsupported or too costly content is refused or flagged; a syntax check does not prove a course is flyable |
| AUTHOR-03 | Visual, solid and scoring geometry use one definition; packages carry sources, licenses and identities |

**Comparing results.** Keep four identities apart: the full run, the competition class, the pilot profile and the presentation. A versioned comparison rule decides which differences are allowed, and always checks course, collision world, rules, start conditions and initial charge. Rates and FOV may vary; mass, thrust, controller, assists and wind may not. Attempt validity, recording completeness, saved state and comparability are four separate facts. Never recompute old times with new physics.

**Proposed studies.** None has run. Freeze hypothesis, candidate, host, task and success rule first.

| ID | Question |
| --- | --- |
| EXP-01 | Can a first-time user map a radio and take off? Include a missing AUX channel and reversed throttle |
| EXP-02 | How long do crash, reset and relaunch take, and is the state right? |
| EXP-03 | What do render presets cost at 1080p on the same accepted tape? Physics must not change |
| EXP-04 | Does one changed setting change one maneuver as intended? A later arm compares with real flight data |
| EXP-05 | Acro first or Angle first: which helps learners? Hold the camera constant |
| EXP-06 | Can pilots read the next gate and approach direction? |
| EXP-07 | Does a ghost with sector review help beyond familiarity? |
| EXP-08 | Can a dimensioned course be rebuilt, saved, reloaded and flown with the same identity? |
| EXP-09 | Is a micro class feasible with its own sourced build? No mesh scaling |
| EXP-10 | Which parameters can Blackbox logs identify, on held-out maneuvers? |
| EXP-11 | How does the simulator's controller differ from a pinned firmware process? |
| EXP-12 | Do profiles, missing content and offline starts survive upgrades? |

A formative group of 12 (four new Acro learners, four active 5-inch pilots, four indoor-micro pilots) can find problems. It cannot prove learning transfer: rest does not erase course knowledge, so learning studies need separate groups or matched new tasks. Ask "what did you expect, what happened, and when?" before showing telemetry. Report failed attempts beside best laps, and never use a pilot preference or a replay hash as physical validation.

**Deferred until these conditions hold:** live multiplayer, after replay and rules are stable and authority, late input and disconnects are designed; micro, cinewhoop and heavier craft, each with its own sourced build and contact; mobile, browser and XR, after native desktop 1080p; large worlds and autonomy, with a distinct user goal and budget; AI opponents, after ghosts.

### External code rules

| ID | Rule and reason |
| --- | --- |
| ADR-OSS-01 | One authoritative plant per session. Never mix another simulator's pose or contacts with OpenRC forces, or award laps from external poses |
| ADR-OSS-02 | Declare rate semantics, controller, plant and sensor/transport separately. Running Betaflight proves nothing about drag, sag or latency. Firmware pins stay separate per project: [09](09_SETTINGS_EVIDENCE_AND_REFERENCE_PROBE.md), [15](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md) |
| ADR-OSS-03 | Simulation time owns the clock. A 240 Hz tick is not a whole number of microseconds; use a rational or common timebase (24,000 ticks/s gives 100, 24 and 3 for 240 Hz, 1 kHz and 8 kHz) |
| ADR-OSS-04 | A firmware process that has advanced cannot be rolled back by rejecting our tick. It stays an offline reference until complete checkpoint/restore, or proved reconstruction from an exact tape, exists. No blocking network call in the sample callback |
| ADR-OSS-05 | License scope follows the copied part: code, firmware, fonts, audio, meshes, scans and weights separately. A process boundary is not a license conclusion, and translating GPL code does not make it MIT |

Reuse by capability: [13](13_OPEN_SOURCE_FPV_AND_DRONE_APPROACHES.md#reuse-by-capability).

### P25 comparison harness

Start with RotorPy and multicopterDynamicsSim (independent, permissive), then Flightmare's motor response. Pin commits, options, precision, integrator, schedule, parameters, tape and disabled effects. An incomplete manifest must be refused.

Convert frames explicitly: FLU to FRD is `diag(1,-1,-1)`; ENU to NED is `(y, x, -z)`; body-to-world attitude is `R_target = C_world R_source C_body⁻¹`. Do not assume that z-up means ENU. `ω = RPM·2π/60`, and coefficients of RPM² change too. Excite each motor alone: a correct hover sum can hide a swapped pair.

Compare in this order: static maps, actuator step, free body mechanics, integration refinement, closed loop, contact. Ground clamps, reset-on-impact and contact solvers are different models and must not be pooled. Keep native and normalized traces; mark missing channels instead of filling them. Agreement between simulators is software evidence only.

| ID | Case |
| --- | --- |
| OSS-REF-01 | Commits, notices, submodules and environment lock reproduce |
| OSS-REF-02 | Known basis and quaternion fixtures give correct gravity, thrust, rates and inertia |
| OSS-REF-03 | Each motor alone and asymmetric pairs: index, spin, signs, units |
| OSS-REF-04 | First-order motor step converges to the analytic response; no extra lag |
| OSS-REF-05 | Held controls with refined plant steps (NUM-01) |
| OSS-REF-06 | Feedback rate and phase changed separately (NUM-02) |
| OSS-REF-07 | Drag with and without wind: correct signs, no duplicate term |
| OSS-REF-08 | Ground clamp, reset-on-impact and real contact labeled as different policies |

### P26 firmware bridge

A separate research process, never the shipped app. It needs a versioned handshake (hashes, frames, motor order and spin, schedules, limits), a run epoch with increasing sequence numbers, exact time per step, and replies that state the time actually advanced. Duplicates must return the cached reply or be refused without a second step. Restore is declared as `none`, `restart_from_initial` or `complete_checkpoint`, and demonstrated.

The accelerometer input is **specific force**: `[0,0,-g]` in FRD at level rest, near zero in free fall, plus tangential and centripetal terms when the sensor is off the CG. Sample it causally from accepted state. Repeating one sensor sample inside a 240 Hz tick is held feedback, not 1 kHz feedback.

**Stop** if the bridge cannot account for hidden firmware state after a rejected tick, tell duplicates from stale replies, bound its waits, report its time advance, or reproduce a reset.

| ID | Case |
| --- | --- |
| OSS-BRIDGE-01 | Wrong handshake, config, frame or schema: refuse before stepping |
| OSS-BRIDGE-02 | Duplicate, late and previous-epoch packets: no second step, no stale arming |
| OSS-BRIDGE-03 | Timeout, NaN, wrong motor count, clock jump: bounded failure, last OpenRC state kept |
| OSS-BRIDGE-04 | Reject a tick after the firmware advanced: full restore, or refuse to join the transaction |
| OSS-BRIDGE-05 | Reset with an old packet in flight: new session, declared state, fresh arm |
| OSS-BRIDGE-06 | Same tape at different pacing: same firmware ticks and result |
| OSS-BRIDGE-07 | Specific force at rest, in free fall, tilted and off the CG; sensor history rolls back |

### Other proposed cases

| ID | Case |
| --- | --- |
| OSS-UX-01 | Half-range or asymmetric throttle, swapped channel, reconnect: visible diagnosis (P22) |
| OSS-UX-02 | Two logs with different noise: shared scale and units keep the comparison honest (P23) |
| OSS-UX-03 | Recorder failure after a valid finish: validity kept, completeness and save state shown apart (P15/P23) |
| OSS-WORLD-01 | Changed scale or collision content is a new identity; no ghost comparison (P24) |
| OSS-WORLD-02 | Thin wall, high speed, rotating clearance: bounded uncertainty (P24) |
| OSS-DATA-01 | Whole-flight held-out evaluation, with a deliberate time-shift control (P16) |

**Scanned worlds** (after racing is stable): keep scan license, metric scale evidence, collision settings and hash together. Never take gate geometry from splat density. **Richer aerodynamics:** add one missing effect at a time, compare baseline, analytic and learned candidates, and reject a model that only hides a motor-sign or timing error. **Autonomy:** scripted pilots may drive tests, but must obey arming, refusal and race rules.

## 9. Evidence rules

Keep source identity, backend, input, course and host with each result, together with raw logs and limits. Keep a failure beside the later success. Proposed thresholds and measurements are separate fields. Historical executed evidence: [06](06_SOURCE_AUDIT_AND_EVIDENCE.md) and [09](09_SETTINGS_EVIDENCE_AND_REFERENCE_PROBE.md).
