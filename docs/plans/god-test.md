# GOD TEST plan

Owner: performance tooling, **GOD-01…19**. This plan also holds the former
robustness (GOD-14) and maneuver (GOD-15) plans.

- **Commands and report formats:** [tool guide](../../tools/godtest/README.md) ·
  [three-aircraft tour](../../tools/godtest/PERFORMANCE_TOUR.md) ·
  [agent skill](../../.agents/skills/openrc-godtest/SKILL.md)
- **What it is:** an automated run of the real application: startup, Home, loading,
  physical flight or drive, pause, Home and shutdown, with frame, resource and
  flight evidence.

**Status, 22 December 2026.** The CLI, supervised runs, reports, diagnosis, the V1
three-aircraft tour, short mixed-vehicle campaigns, the close Stik pass, the car
ramp and the blimp turn work. The V2 scenic and crash tour (GOD-12-R2) is **not
implemented**. No target hardware is qualified.

A completed run is not physical validation, pilot acceptance or hardware
qualification.

## Remaining work

Order: finish the close passes (GOD-15a–c), then the V2 gates and qualification.
Other rows are independent.

| ID | Work left | Done when |
| --- | --- | --- |
| GOD-15a | Measure the current pilots with one observer: time to first readable view, maximum and continuous range, closest pass, height, visible seconds per minute, route plot | Old and new traces published with equal observer settings |
| GOD-15b, 15c | Stik pass: pixel-level visibility, swept obstacle margins, repeatability, held-out case, pilot acceptance. See [close passes](#close-passes) | Three complete runs in a row on a frozen profile plus one held-out case; frames reviewed; then recommend it as the default introduction |
| GOD-15d | Drone and helicopter translation, figure eight and landing; broader car and blimp calibration; full-throttle ramp as a stress case. See [activities](#dynamic-activities) | Each activity qualified on its own |
| GOD-15e | Views and player actions per family. See [views](#views-and-player-actions) | Requested, selected and drawn view recorded; uncovered actions listed |
| GOD-15f | Moving shadow evidence. See [shadows](#shadow-evaluation--god-15f) | Equivalent motion and coverage proved before any verdict |
| GOD-15g | Agent options and reports. See [agent workflow](#agent-workflow-and-improvements) | Commands, reports and skill change together |
| GOD-12-R2a–g | [V2 scenic and crash tour](#4a-planned-scenic-and-crash-tour) | Substep proofs and [negative cases](#v2-negative-cases) |
| GOD-05, 12, 12-R1 | Observer-cost controls; startup resource coverage; 20-cycle screen, 50 cycles and 30-minute soak; MacBook, Linux GPU and Windows qualification | Matched evidence on each named host |
| GOD-08, 09 | Broad-loop geometry, held-out conditions, landing calibration, go-around. The isolated landing touched down beyond the runway | Repeatable landing inside the runway |
| GOD-10 | Profiles for the rest of the fleet | Admitted per aircraft, omissions visible |
| GOD-11 | Whole-flight geometric equivalence and repeated A/B statistics | [Comparison rules](#10-comparisons-and-observer-cost) enforced by the reducer |
| GOD-13 | Scheduled real-GPU lane and release-package lane. The bridge is disabled in release templates, so packages need their own observation path | Both lanes run |
| GOD-13-R2 | Minimum deadline for direct presets, bounded preparation and storage, platform adapters, attempt ledger and relocation, resume on enrolled hosts | Refused before launch or recovered with verified evidence |

<a id="open-after-god-14d"></a>
**Open from GOD-14**

- On managed hosts the snapshot cache dies with each attempt. It needs the worker's
  bulk root through `OPENRC_GODTEST_OUTPUT_ROOT`, a [test-queue](test-fleet.md) change.
- macOS still makes a hash-verified launch copy per run.
- When a cached source was pruned, `tour_report` fails. It could report "digests
  recorded, source no longer retained".
- A resumed tour does not stop when the display is lost.
- `test_pilot.gd` hits its 120 s bound in CI without the native library
  ([record](../research/fixed-wing-unification/FWU-60-ci-repair.md)); the choice is a
  longer bound or the native library in that job.
- Physical courses (GOD-PC pilots, observer, 20 presets) stay deferred: no end-to-end
  run and an unmeasured 240 Hz observer cost. If revived, start with a slow car and a
  drone, as experimental.
- [Code audit](../research/god-test/2026-12-07-deep-code-audit.md) findings GDT-21, 22,
  24, 25, 26 and 29 belong to the debug bridge and settings owners and are
  unscheduled. For audit IDs not named in this plan, check the audit; no closing
  record was kept here.

## Current design

- The Python supervisor resolves a manifest, freezes or reuses a verified snapshot,
  owns one process, enforces deadlines and reduces reports. It reuses the
  [debug bridge](../../tools/debug/README.md).
- The [in-app driver](../../app/debug/godtest_driver.gd) records phases across scenes.
  Pilots in `research/performance/godtest/` read accepted float64 state at about 60 Hz
  and send ordinary controls over the 240 Hz simulation. They do not move poses, step
  physics or change aircraft laws.
- Activation must keep the normal startup and Home route. A plain user argument would
  route to a direct flight.
- `sustained_flight.gd` keeps its stricter no-pause, no-contact contract.

Three workloads stay distinct: **adaptive** (feedback pilot), **input tape** (fixed
inputs; the path may diverge with new physics) and **visual path** (renderer only, no
flight claim). Rendered input tapes do not exist; `.orfl` replay is not graphical replay.

`continuous` reaches a phase by flying there. `isolated` prepares a declared start and
does not prove the whole circuit. A condition rebuilt for changed physics is not an old
checkpoint.

### Reference flight: `ugly-standard`

Stock Stik, Club Field, runway start, calm, clear day, fixed seed. Route: startup, Home,
selection, configuration, loading, takeoff, right climb, farmhouse, flag, five-second
pause, right circuit, roll, large loop, approach (one go-around), landing, stop, settings,
weather reload, Home, shutdown. `ugly-club-short` skips the farmhouse and cannot stand in
for it. `all-v1` keeps its frozen roster.

| Landmark | Scenery ID | North / east m, at inspection |
| --- | --- | --- |
| Pavilion | `pavilion` | −22 / 0 |
| Flag | `flagpole` | −16 / 8.5 |
| Main rural house | `farm-farmhouse` | 591.5 / 321 |
| Second rural house | `countryside-farmhouse` | 750 / 625 |

Resolve IDs from scenery at run time and store the real coordinates. Being near an
object does not prove it was visible.

### Pilot profiles

Profiles are separate from aircraft data. Each holds identity and supported starts,
throttle ramp, rotation and climb targets, speed, bank, clearance and command limits,
maneuver entry and recovery, approach and flare, stop threshold and calibration evidence.
Every phase declares prerequisites, success condition, simulation and wall deadlines, and
a bounded recovery. Missing prerequisites become missing coverage.

- Calibrate starts, straight flight, takeoff, navigation, maneuvers, then landing. Keep
  some conditions and seeds out of tuning. Freeze the profile with its failures.
- After a physics change, run the frozen pilot first and keep its failure before retuning.
- Terrain clearance comes from the environment, not from negative NED down.
- The Stik's reference of about 12 m/s is a condition-specific estimate, not a fleet value.
- Landing means an aligned approach, near-level wings and controlled sink. The proposed
  stop is < 0.5 m/s for three simulation seconds. A reset starts a new attempt.

| Family | Needs |
| --- | --- |
| Electric 6S Stik | Energy-aware variant and its own approach proof |
| Extra 300S | Aerobatic profile, admitted landing |
| Vantage Jet | Wider route, deceleration and runway distance |
| P-51D, F4U | Own configuration, approach and contact limits |
| Turbo Lumber | Slow, short-field route |
| MoonRunner X99 | Supported airborne start; no wheel landing |
| Helicopter, FPV drone | Pad departure and hover exist; translation and landing open |

<a id="4a-planned-scenic-and-crash-tour"></a>
## V2 scenic and crash tour — GOD-12-R2

Planned as `performance-tour-v2`, from the owner's direction of 20 November 2026. The
V1 tour starts airborne and earns none of the coverage below. The
[independent audit](../research/god-test/2026-11-20-plan-audit.md) explains why each
gate is strict.

Run **Ugly Stik → Avanti jet → Corsair**. Each starts on the runway and uses normal
controls. Only the Stik can take off and roll today, so the jet and Corsair need
admitted profiles first. An unsupported aircraft stays incomplete, with its reason.

### Sequence

| # | Phase | Required observation |
| --- | --- | --- |
| 1 | Startup and Home browsing | Home readiness; all three previews; declared panels; end on the assigned aircraft |
| 2 | Load and takeoff | Identity, ground start, acceleration, rotation, departure |
| 3 | Low climb and right turn | Inside the low corridor, no high shortcut |
| 4 | Club and house passes | Pavilion **and** tree group, then the separate farmhouse gate |
| 5 | One or two circuits | Clockwise around the runway in one flight, one receipt per lap |
| 6 | Pause browsing and resume | Frozen flight state, responsive panels, healthy resume |
| 7 | Horizontal roll and recovery | One 360° aileron roll, recovered in the corridor |
| 8 | Arm and impact | Only after everything above passes; normal controls into the region |
| 9 | Impact and aftermath | Contact accepted, report ready, wreck and damage inspected |
| 10 | Home and shutdown | Clean return and close with complete evidence |

### Flight gates

- **Height.** Start design at 30–60 m AGL, then calibrate per aircraft. Freeze heights,
  radius, gates and framing before measuring. Do not relax them during a run.
- **Takeoff.** Supported wheels inside the runway, normal acceleration and rotation, then
  a continuous interval without wheel support, with positive climb. Takeoff gear contact
  is allowed; impulses, earlier damage or an airborne start are not.
- **Right turn.** Signed heading and track progress. The same heading reached by turning
  left does not pass.
- **Scenery.** Freeze minimum projected pixels, visible fraction, occlusion rule, dwell
  and camera bounds at the target drawable. A frustum test is only a proxy. Use rendered
  visibility from a matched visual pass and state any route difference. A same-run
  observer first needs a measured cost bound.
- **Laps.** One by default, two as a separate campaign, equal across aircraft and A/B
  runs. Each lap has its own winding, corridor, altitude and minimum duration. Segments
  cannot be reused; ticks increase; gaps and displacement stay within limits.
  `--cycles 2` reloads through Home and is not two laps.
- **Roll.** Ordered quarter, inverted, three-quarter and upright gates with aileron
  commands, bounded altitude, track and cross-axis error, then stable recovery. A gyro
  integral alone is not proof. A failed roll is not the planned crash.
- **Evidence rate.** The roughly 10 Hz trajectory lacks orientation, controls, wheel
  support and contact. V2 needs bounded gate receipts or streams at a declared cadence.

### Browse menus without changing settings

Freeze panel IDs, order and dwell. Visit at least three panels from Home and three from
Pause, with focus, tabs or scrolling. Repeat a panel where repeat timing is claimed.

| Entry | Navigation | Must stay unchanged |
| --- | --- | --- |
| Home aircraft | Preview Stik, jet, Corsair; restore the assigned one | Selected, loaded and model IDs agree |
| Home information | More flight details, Statistics, Help | No flight or practice starts |
| Home settings | Settings tabs and Controls; close or cancel | No value, binding or preset changes |
| Pause settings | Settings tabs, Session options → Controls | Same session, physics paused |
| Pause information and lighting | Statistics, Help, Sky and lighting; cancel | No Apply, Save or Restore; healthy resume |

- Time request, acknowledgement, first drawn state and readiness separately. Missing draw
  evidence is unavailable, not zero.
- Read graphics, display, controls, weather and sky values before, during and after:
  draft, effective and saved. A change that Cancel later reverts still fails. V2 replaces
  V1's lighting **Apply** with open, browse and cancel.
- Selecting a preview is allowed in the isolated profile, because the UI saves it.
- Bind each preview to aircraft, livery and generation, and to a later drawn dwell. Record
  first view, first request and cache hit separately. Do not call every first visit cold.

<a id="intentional-crash-and-aftermath-contract"></a>
### Intentional crash and aftermath

- The aircraft accident is required coverage. An application crash is a failure.
- Arm only after scenery, laps, menus and roll pass. Record the arm time, state, region
  and impact profile, with minimum and maximum arm-to-impact time. Use normal contact: no
  teleport, forced flag or changed damage law.
- Require a **new terminal impact after arming**, bound to this run, session, attempt,
  aircraft and live report. Record tick, trigger, contact point, surface, velocity,
  normal speed, attitude and damage identity. The detector's point is not proof of the
  first physical contact.
- An accident before arming, outside the region, a gear touch or an old report fails.
- Capture at least 5 wall seconds before and 10–15 after impact, plus a report deadline.
  Physics may hold after a crash, so use wall time and drawing progress.
- Inspect through the real UI: report card → **Inspect wreck** → **Show accident report**
  → damage breakdown. Check the state before toggling. Do not open Pause until this ends.
- Automatic restart stays off until the evidence is collected. Then Pause → Exit options
  → Return to Home.
- Report `flight outcome = accident` beside coverage, data, application and performance
  verdicts. Current damage values are [estimates](../CRASH-DAMAGE-PLAN.md).

### Qualification card

Before a V2 qualification launch, every field below has a finite value and unit. Refuse
missing values. Calibration runs say they are calibration.

| Group | Fields |
| --- | --- |
| Workload | Version, roster, lap count, route, profile, seed, calibration and held-out identities |
| Flight | Ground support, rotation, clearance, turn, corridors, lap bounds, roll and recovery |
| Scenery | Resolved IDs and coordinates, camera, FOV, zoom, pixel, visibility and dwell rules |
| Menus | Panel IDs, order, dwell, deadlines, invariants, preview binding |
| Impact | Arm rules, region, surface, speed and attitude bands, report identity, time windows |
| Measurement | Clock alignment and uncertainty, coverage gaps, detector versions, tail support, overhead limit |
| Host and decision | OS, device, driver, backend, display, power, source and engine identity, comparison policy, time and storage budget |

### Substeps

| ID | Work | Proof |
| --- | --- | --- |
| GOD-12-R2a | Ground starts and low scenic profiles, all three aircraft | Takeoff, right turn and view gates; per-aircraft energy and clearance |
| GOD-12-R2b | Same-flight laps and horizontal roll | Lap receipts and calibrated roll; incomplete geometry refused |
| GOD-12-R2c | Settings-preserving menus | Routes, timings, readbacks and pause invariants |
| GOD-12-R2d | Impact and aftermath | Arm gate, accepted collision, report timings, clean exit |
| GOD-12-R2e | Negative checks, then matched campaigns on a MacBook, Linux GPU and Windows | Continuous native-physics rendered runs |
| GOD-12-R2f | Clocks and monitoring. **Partly done:** CPU/GPU owner windows, gaps and lifecycle order. Open: host/engine phase joins, full startup, GPU-to-renderer binding | [Evidence](../research/god-test/2026-11-21-measurement-hardening.md) |
| GOD-12-R2g | Fail-closed reporting. **Partly done:** requested mode, per-phase drawing, local pace. Open: metric sufficiency, full attempt ledger, paired decisions | Same evidence |

### V2 negative cases

Each case must reject its own claim. An unresolved short resource window stays
unavailable without failing independent frame evidence.

| Boundary | Must not pass |
| --- | --- |
| Admission | Missing profile, small deadline or storage, lost owner then duplicate launch |
| Takeoff and turn | Airborne start, no wheel separation, left turn to the same heading |
| Scenery | Proximity only, hidden or subpixel house, no tree group, high transit |
| Laps and roll | Teleport jumps, reused segments, clock gaps, tumbling, rate integral only |
| Menus | Changed then reverted value, stale preview, hidden panel, lost input ownership |
| Impact | Early, unarmed or wrong region; harmless contact; stale report; suspended aftermath |
| Drawing | Rendered request with no draw progress, unknown adapter, wrong drawable |
| Monitoring | Tail gap or unbound GPU passing a mandatory gate; uncertain clock joins |
| Reporting | Corrupt or capped stream, duplicate phase, hidden slowdown, missing failed attempt |
| Comparison | Different host, device, observer or impact envelope; deleted source chain |

## Close passes, activities and shadows — GOD-15

GOD-15 adds short, readable scenarios. The existing tours stay reproducible, and a short
pass earns only the gates it crosses. Runtime owners keep controls, physics, cameras and
renderers.

**Why scenarios looked empty.** Airborne profiles hold the entry heading; circuits grow
with speed; auto-zoom is off. A 1.524 m span at 120 m is about 15 pixels at 1080p with a
50° vertical FOV, and about 44 at 40 m. Both closer flight and framing are needed.

<a id="close-passes"></a>
### Close passes (15b, 15c)

`stik-club` takes off east, turns back from 110 m east of the pavilion, crosses it
westbound at 30–60 m and recovers, within 220 m of the pilot and 60 simulation seconds.

| Leg | Evidence |
| --- | --- |
| Departure | Wheel support, sustained separation, climb, clearance |
| Right turn | Positive unwrapped course change and displacement to the right |
| Club return | Ordered entry, overhead and exit crossings; closest approach to roof, trees and pilot |
| Recovery | Stable flight inside bounds, controls released, Home |

- Runway center and pavilion are 37 m apart, so a direct semicircle would need an 18.5 m
  radius. At 15 m/s and 25° bank a level turn needs about 49 m (`v² / (g tan bank)`).
  Use a wider turn and a shallow correcting leg, never a slow tight circle.
- Advance legs on accepted ticks. Allow one bounded re-intercept and record the first
  miss. On a breach or deadline, end the attempt, release inputs and keep evidence.
- Check the swept airframe against terrain and
  [obstacle proxies](../../app/scenery/collision_world.gd).
- Next: electric Stik; then Avanti and Corsair with their own energy and space checks.

Shots, each with its own window:

1. **Context.** Pavilion and `shade-trees` during the approach.
2. **Direction.** A fixed look facing south; the aircraft crosses from the left third to
   the right third in one continuous view.
3. **Detail.** Clear the look override, then the fly-by view. Start with a silhouette
   ≥ 15 % of drawable height (162 px at 1080p), ≥ 80 % unoccluded, no clipping, for two
   active seconds. Review hinges, gear and livery at output size.
4. **Recovery.** Pilot view with the product zoom; record reacquisition time.

Join each drawn sample to its ticks, pose, projection, drawable and internal pixels.
Pauses, repeated images and cuts add no dwell. Headless runs prove only the trajectory.
Keep captures out of timed runs.

<a id="dynamic-activities"></a>
### Dynamic activities (15d)

| Case | Success needs |
| --- | --- |
| Corner: Bisonte, then Nitro | Entry, apex and exit in order with signed track change; slip, lane error, braking; stop ≤ 0.30 m/s; no spinning in place |
| Jump | All tires and hull clear, air time, pitch, landing, bounces, upright support. Bisonte targets 4.55 m/s; tune Nitro separately |
| Full-throttle ramp | Stress case. Throttle, launch speed, overshoot, damage and missed gates. A crash is never a good corner |
| 5 m blimp | Leg progress, envelope clearance, signed turn, drift, return distance, settled speed. Crosswind after calm calibration |
| ION R5, then X-Cell | From hover: translate, turn, return and hold. Then a figure eight and landing. Arming and governor rules per vehicle |

Use tick events for contacts: the 100 ms trajectory can miss an 80 ms hop. A gap across
liftoff or touchdown voids that claim.

<a id="views-and-player-actions"></a>
### Views and player actions (15e)

Tie views to physical gates and a minimum dwell. Keep a fixed-view override. Record
requested, selected and drawn view, mount, zoom, FOV, first stable draw and the state
after pause. A refused required view fails coverage.

| Family | Current selection | To add or verify |
| --- | --- | --- |
| Plane | Pilot, chase, fly-by, orbit, close-up, FPV | FPV on more eligible models |
| Helicopter | Pilot | [Stock FPV](../../app/tests/test_helicopter_fpv.gd) and other offered views |
| Drone | FPV, pilot | [Chase](../../app/vehicles/multirotor/multirotor_camera.gd), FPV → pilot → FPV |
| Cars | Chase, pilot, orbit | [Track overview and bumper FPV](../../app/vehicles/ground/ground_camera.gd); the menu can show orbit while FPV is selected |
| Airship | Chase, pilot, orbit | [Hull FPV](../../app/vehicles/airship/airship_scene.gd) |

Score FPV on orientation, horizon, near clipping, markers, look limits and recentering.
Also inventory zoom reset, HUD, Continue, controls, settings Keep/Revert, lighting, weather
reload, recording and restart. Each action needs before/after state and input ownership.

<a id="shadow-evaluation--god-15f"></a>
### Shadow evaluation (GOD-15f)

[Shadow pairs](../../tools/godtest/README.md#compare-in-game-shadows) and the offline
native-pair reader exist. The [first moving screen](../research/god-test/2026-12-16-shadowcore.md)
leaves visible coverage and trajectory equivalence open, so moving phases get no verdict.

- Separate exploratory transitions from same-host qualification; test matched, different
  and missing host or boot identities.
- Apply the [ShadowCore evidence rules](shadows.md#compare-the-right-things) and
  [protocol](shadows.md#qualification-protocol). First case: Automatic, Godot Native and
  ShadowCore at low sun on the Stik departure and the Bisonte ramp, with Off and
  Projected as controls.
- Mark wheel contact, separation, bank reversal, closest pass and recontact. For each
  receiver show a crop, reference mask, missing and excess pixels, contact gap and longest
  dropout. A hard/Off difference only locates the effect.
- Keep the [standalone viewer](native-shadows/README.md) separate. It flies one Stik over
  a flat runway. Use its [pair rules](native-shadows/qualification.md#pair-admission) and
  [direct-light isolation](native-shadows/lighting.md#one-direct-light-evaluation).
  Presenter integration is [package 5](native-shadows/work-packages.md#product-integration-measurement-and-rollout).
  Do not infer viewer coverage from a Godot setting or physics backend.

<a id="agent-workflow-and-improvements"></a>
### Agent workflow and improvements (15g)

Proposed options, not implemented: `showcase` (Stik, Bisonte, blimp, drone and helicopter
return, with omissions printed), `--views`, `--evidence` and `--budget-s`. Refuse
conflicting views and small budgets before launch. Evidence levels: counters only for
timing; six summary images and one short sequence per visual gate for review; extra traces
for diagnosis. Report execution, data, maneuver, visual and performance separately. Old
reports show unknown coverage for new gates.

| Priority | Improvement |
| --- | --- |
| First | 1. List installed, selectable, calibrated and verified combinations with the first blocker. 2. Predict turn radius, furthest point, stopping room, time and storage in dry-run. 3. Name the first missed gate with expected and observed values, tick, evidence and rerun command. 4. Measure pilot effort: control limits, reversals, energy loss |
| Next | 5. Contact sheet linked to the route, including the worst visibility. 6. Pair fixed and product zoom to separate distance from framing. 7. Prove views do not change inputs or state. 8. Keep a short window around the first miss, damage or hitch. 9. Recommend the smallest useful rerun |
| Later | 10. Mirrored left/right turns. 11. Bounded speed or wind sweeps to find the failure edge. 12. Compare gate inventories by revision to detect lost coverage |

**Rollout (15h).** Add one activity at a time. Try to fool each check: wrong-way turns,
camera pans over still models, hidden landmarks, stale frames, false airborne flags,
damage before the ramp, duplicate phases, missing pair arms and fallback renderers. Roll
back by selecting the previous profile, without rewriting results.

## Measurement contract

### Clocks and pauses

- `process_launch` is external. Internal markers cover startup, first draw, Home ready and
  drawn, selection, Fly, loading feedback, flight ready, drawn and interactive. Readiness,
  drawing and physical display are different things.
- Join clocks only with bracketed observations, an uncertainty bound and periodic checks.
  Never subtract Godot ticks from Python time directly. A sample that spans two phases is
  marked overlapping. A 1 Hz poll cannot resolve a short impact or menu transition.
- The frame watcher starts after Home and the OS samplers after bridge readiness, so
  earlier startup is unobserved.
- A fresh process is not a cold OS or shader cache. Name the cache state; do not purge it.
- Pause: hold at least five wall seconds from acknowledgement, continue normally, then
  record latency, hold, menu frames, unchanged state, resume to tick and draw, and the
  first one and five seconds. Paused samples stay out of flight statistics.
- Count a boundary-crossing interval once, by its end, and mark it. Never split it.

### Metrics

- Show sample count, coverage, tail count, gaps and eligibility beside each statistic. 100
  or 1,000 frames give a 1 % or 0.1 % low with one tail sample, which is not a confidence
  statement. For short phases report raw intervals and maxima; never pad or pool them.
- Keep fixed-threshold hitches (16.667, 33.333, 50, 100 ms) separate from the watcher's
  relative stutters.
- Report simulation pace locally as well as per phase, because catch-up hides a slow
  stretch. The [tour guide](../../tools/godtest/PERFORMANCE_TOUR.md#metrics-evidence-and-verdicts)
  owns window support.
- Process CPU uses 100 % per logical CPU. Device GPU use includes other processes. Neither
  gives per-frame cost. Unavailable is not zero, and overlapping CPU and GPU times are not
  added.

| Target (owned elsewhere) | Limit |
| --- | --- |
| 60 Hz pacing | Process-loop p95 ≤ 18 ms, p99 ≤ 25 ms |
| Simulation pace | Active ratio 0.99–1.01 |
| Home / Fly | ≤ 5 s cold, ≤ 3 s warm / ≤ 2 s |
| Hitches | Attribute repeatable gameplay intervals > 50 ms |
| Lifecycle | 20-cycle screen; DT-12 needs 50 cycles and a 30-minute soak |

These are goals. Gate P (500 µs per tick) keeps its own regime and statistic.

<a id="10-comparisons-and-observer-cost"></a>
## Comparisons and observer cost

- Change one intended thing. Match source, hardware, driver, power, display, renderer,
  backend, audio and settings. Alternate order. Use at least three pairs for a descriptive
  screen, and compare run or phase pairs, not correlated frames.
- Before seeing results, fix the workload, metrics, change threshold, uncertainty method,
  pair count, exclusions and stopping rule. Claims across many aircraft or phases need a
  multiplicity rule.
- Apply the owning [optimization gate](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c):
  a gain beyond paired variation and at least 5 % of the affected workload, or removal of a
  named reproducible defect, with no harmful repeatable tradeoff.
- Report target compliance and regression separately. Keep failed and excluded runs. A
  changed route, or an impact with different energy, is not comparable.
- The Stik → jet → Corsair order is part of the workload. It does not isolate aircraft
  cost from warm-up.
- Loading needs at least five fresh and five warm observations. Steady pacing keeps its
  10 s warm-up and 60 s sample.
- Levels: standard, diagnostic (counters, profiling), visual (captures). Do not capture
  during timed acceptance. Match `.orfl` recording across roles.
- Qualification needs matched observer controls with a frozen overhead limit. Unknown
  overhead leaves the result inconclusive. Never subtract observer time from frames.
- [Stutter diagnostics](stutter-diagnostics.md) owns incident capture. Attach
  `openrc-debug-frames v1` as is; do not invent missing fields.

## Outcomes, identity and retention

| Outcome | States |
| --- | --- |
| Execution | Completed, timeout, process failure, refused |
| Data | Complete, partial, invalid, unavailable channel |
| Coverage | Complete, partial, skipped, unsupported |
| Performance | Target met or missed, regression, inconclusive, no baseline |
| Flight | Completed, recovered, landing failed, accident |

- These verdicts are independent, together with monitoring and hardware qualification. An
  accident keeps earlier metrics. Exit code and `screen_only` do not mean targets passed.
- **The requested mode is authoritative.** A rendered request without draw proof in every
  required phase fails. It never becomes a headless success.
- Admission covers the whole roster, preparation, cleanup, reduction and a reserve. The CLI
  does this; direct presets need an explicit budget. The execution limit does not bound
  earlier preparation.
- Watchdogs stop only the owned process tree. A partial prefix never proves a soak.
- Identity includes commit and dirty inputs, engine, package, native libraries, aircraft,
  scenery, pilot, route, camera, seeds, hardware, driver, backend, output and internal
  pixels, VSync, cap, audio and observers. Matching hashes show sameness, not an official
  engine pin.
- Every slot keeps all attempts, failures and exclusions. Resume needs the original source,
  host and boot. Moving retained evidence needs verified remapping, which does not exist.
- Budget storage for the whole roster and every Mac copy; APFS clone failure has no silent
  fallback. Outputs stay in ignored `tmp/godtest/` or the configured output root.
- Physical weather and visual sky are independent. Reject unsupported combinations early.

## Verification and acceptance

- Run relevant fixtures and one real headless scenario before integration. Put fault tests
  on disposable copies.
- Rendered acceptance is serial, visible and focused on named hardware: 1920×1080 first,
  then higher; native panel pixels on
  [Apple Silicon Retina](../../AGENTS.md#display-resolution-priorities). Record output,
  drawable and internal pixels separately.
- Intel and Windows AMD GPU utilization lack an admitted sampler; show them as unsupported.
- Intended cadence: focused checks, selected GPU comparisons, nightly `all` and a bounded
  matrix, separate long campaigns, and package checks for releases.

<a id="13-execution-steps-and-evidence-ledger"></a>
## Execution steps and evidence ledger

| ID | Outcome | State and evidence |
| --- | --- | --- |
| GOD-01 | Inventory and contract | Done. [First run](../research/god-test/2026-11-10.md) |
| GOD-02 | CLI, manifests, dry-run | Done; profiles experimental |
| GOD-03 | Owned launch, timeout, partial results | Done |
| GOD-04 | Startup, Home and Fly markers | Done at 1080p; physical presentation unqualified |
| GOD-05 | Frame, resource and event collection | Done; observer cost and startup coverage open |
| GOD-06, 07 | Stik circuit, farmhouse, flag, pause | Done, rendered |
| GOD-08 | Roll, loop, recovery | Stik observed; rest open |
| GOD-09 | Approach, landing, stop | Collected with rollout excursions; calibration and go-around open |
| GOD-10 | Conditions and vehicles | `all-v1` complete; [mixed campaigns](../../tools/godtest/README.md#commands) ran on Windows and Uranio with reference physics; fleet open |
| GOD-11 | Comparison and reports | Done for matched transitions; statistics open |
| GOD-12 | Cycles and soak | Ten cycles done; long runs and overhead open |
| GOD-12-R1 | V1 three-aircraft tour | Done as source tooling. [Verification](../research/god-test/2026-11-20-performance-tour.md); hardware open |
| GOD-12-R2 | V2 scenic and crash tour | Planned; R2f and R2g partly done, see [substeps](#substeps) |
| GOD-12-R3 | Independent audit | Done. [Audit](../research/god-test/2026-11-20-plan-audit.md); fixes tracked in R2 and GOD-13-R2 |
| GOD-13 | CI and scheduled lanes | Offline checks in CI; GPU and package lanes open |
| GOD-13-R1 | Portable tools, macOS profile | Done. [Evidence](../research/god-test/2026-11-20-performance-tour.md) |
| GOD-13-R1a | Complete Automatic workload receipts | Done. [Evidence](../research/god-test/2026-12-02-megatron-automatic-profile-fix.md) |
| GOD-13-R2 | Full-campaign admission and lifecycle | Partly done: roster lease, queue ceiling, input preflight. [Evidence](../research/god-test/2026-11-21-measurement-hardening.md) |
| GOD-14a…g | Outcomes, lifecycle, one-screen brief, snapshot cache, stricter reducers, `diagnose`, docs | Done 11 December; repaired R1–R16, including GDT-01, 02, 03, 09, 10 and 17–20. [Diagnostics](../research/god-test/2026-12-10-developer-diagnostics.md) |
| GOD-14h, 14i | Tour against baseline; display loss and `NOT_QUALIFIED` | Done. [Record](../research/god-test/2026-12-11-head-vs-baseline.md); [open items](#open-after-god-14d) |
| GOD-15a…h | Close passes, maneuvers, shadows | In progress: Stik pass, ramp and bend, blimp turn, offline shadow pairs exist |
| GOD-16 | Callback FPS and stutters | Done. [Ángela check](../research/god-test/2026-12-16-angela-frame-pacing.json); not display timing |
| GOD-17 | Capture work off the draw thread | Done. [Comparison](../research/god-test/2026-12-16-angela-club-captures.json) |
| GOD-18 | Captures optional, off by default | Done. [Switch check](../research/god-test/2026-12-16-angela-capture-switch.json) |
| GOD-19 | [Fixed and adaptive resolution pairs](../../tools/godtest/README.md#compare-fixed-and-adaptive-resolution) | Tool available; short coverage stays ineligible |
| PT1h-R15-S3a | Offline slow-frame shares and runs | Done offline. [Contracts](../research/release-readiness/PT1h-R15/tools-integration-2026-11-19.md) |

Decisions: [debugging and admission](../decisions/debugging-and-admission.md).
