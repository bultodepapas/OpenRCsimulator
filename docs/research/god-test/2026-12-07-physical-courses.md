# Physical-course implementation and execution — 7 December 2026

## Outcome and source

Implemented 20 experimental GOD TEST presets for supported runway departures,
drone gate laps/races, and slow/fast car circuits and obstacles. The
[physical-course plan](../../plans/god-test-physical-courses.md) specifies 32
capabilities, phases and subphases. This record reports executed software checks,
including failures; it does not declare the larger plan complete.

Work continues on `codex/godtest-audit-and-plans-2026-12-07`, after audit commit
`32cd6b3fe69a903bc5f466ae9f83d7ca603b4ccc`, with the underlying runtime baseline
`1c7bcdd9189acf895a98c269478e1ab80282eddd`. The
[verification receipt](2026-12-07-physical-evidence/verification.json) retains
source-file hashes, engine identity, focused test outcomes and per-case source
scope. [Session results](2026-12-07-physical-evidence/sessions.json) retain the
20-case roster, raw-stream hashes, independent reductions and observed failures.

All physical executions here are Linux headless GDScript-reference sessions at
240 Hz, through ordinary vehicle input adapters. Drone session checks use the
real field collision inventory. The separate drone activity probes exercise the
actual Ready/course/resume/input/Home-signal lifecycle with world and audio
rendering disabled. Full AppRoot startup/Home reconstruction, rendered operation,
native parity, target-host performance, physical radios and real-world physical
validation remain untested by this record.

## 1. What changed

| Component | Change and purpose |
|---|---|
| [Course catalog](../../../tools/godtest/course_catalog.py) and [main catalog](../../../tools/godtest/catalog.py) | Add a closed optional course contract, 20 discoverable presets and explicit family/start/backend/phase admission. Old default rosters remain unchanged. |
| [Application driver](../../../app/debug/godtest_driver.gd) | Select the actual course pilot, bind an independent observer, retain course identity and seal the evidence through the existing lifecycle. |
| [Drone pilot](../../../research/performance/godtest/drone_course_pilot.gd) | Normal course selection and keyboard/Angle input; real arming/countdown/GO, directed gate progression, one-lap or full-race completion, contact rejection and signal teardown. |
| [Car pilot](../../../research/performance/godtest/car_course_pilot.gd) | Authored-track guidance, ordered gates, slow/fast targets, named-obstacle attribution, continuous unsupported intervals and damage-free supported stop. |
| [Stock fixed-wing pilot](../../../research/performance/godtest/pilot.gd) | Hold idle for a new runway-course request until the measured takeoff phase begins; preserve existing non-course behavior. |
| [Accepted-tick observer](../../../research/performance/godtest/course_observer.gd) | Float64 state, actual race events, wheel/hull support, numeric damage and modeled contact diagnostics with bounded storage. It does not modify the physics state. |
| [Independent reducer](../../../tools/godtest/course_evidence.py) and [report integration](../../../tools/godtest/analysis.py) | Corroborate route/gate/speed/contact claims; reject missing, mismatched, discontinuous or corrupt evidence; expose physical summaries in JSON and HTML. |

The fixed timestep, vehicle dynamics, surface laws, damage thresholds and stock
track geometry were not changed. New steering and throttle guidance use existing
ordinary input paths. The source/test structure keeps guidance, observation and
acceptance independent.

## 2. Twenty executed requests

After the focused fast-circuit stop correction, the retained results comprise
**14 passing physical-session cases and six failed diagnostic cases**. A failed
case remains failed even when the process can produce a complete artifact.

| Preset | Observed result |
|---|---|
| `runway-takeoff-calm` | Pass: 23.810 m supported roll, 690 final clear ticks, 18.064 m climb; no provisional roll rebound. |
| `runway-takeoff-steady` | Pass: 29.988 m roll; one three-tick provisional separation before 689 final clear ticks and 18.055 m climb. |
| `runway-takeoff-crosswind` | Preparation failed: the ordinary runway support-pose solve refused the 5 m/s crosswind start. |
| `runway-takeoff-gusty` | Pass: 30.709 m roll; one- and two-tick provisional separations before 690 final clear ticks and 18.095 m climb. |
| `drone-oval-lap` | Pass: six ordered gates, one valid lap, no impact or unresolved crossing. |
| `drone-oval-race` | Pass: 18 ordered gates, three valid laps and an actual finish event. |
| `drone-tower-lap` | Pass: seven ordered gates through the vertical course, one valid lap. |
| `drone-tower-race` | Pass: 21 ordered gates, three valid laps and an actual finish event. |
| `bisonte-slow-circuit` | Pass: full ordered circuit and 120 supported stopped ticks; zero recorded damage. |
| `bisonte-slow-tabletop` | Pass: named feature entry/exit, demonstrated slow pace and supported stop. No jump required. |
| `bisonte-slow-step_up` | Pass: step-up traversal and supported stop, without crediting an unrelated earlier feature. |
| `bisonte-fast-circuit` | Pass after anticipatory finish braking: full circuit, five unsupported episodes, six gates and a clean supported stop. |
| `bisonte-fast-tabletop` | Failed: suspension damage on touchdown, despite an airborne interval. |
| `bisonte-fast-step_up` | Failed: suspension damage after the target jump. |
| `nitro-slow-circuit` | Pass after correcting normal throttle guidance: complete lap and supported stop. |
| `nitro-slow-tabletop` | Pass: climb/traverse the feature and stop, with zero damage. |
| `nitro-slow-step_up` | Pass: complete the target traversal and supported stop. |
| `nitro-fast-circuit` | Failed: body damage and drive-authority loss on the first tabletop approach. |
| `nitro-fast-tabletop` | Failed: the same first-ramp impact before successful target traversal. |
| `nitro-fast-step_up` | Failed: first-tabletop approach damage prevents reaching the step-up objective. |

The independent reducer accepted every reported passing stream. In the failed
car streams it rejected actual numeric damage. No acceptance threshold or damage
law was relaxed to convert those failures into passes.

### Source scope of the matrix

All 12 car cases were first executed on pilot SHA-256
`5144d5e6a5658f4f4836083c99cc765071502a25d99a0afa2609f992c90f93b1`.
That baseline passed all six slow cases and failed all six fast cases. A narrowly
scoped change to the final approach of a fast circuit produced pilot
`4ada40d30811d36ab444736a41d500b0de1eb5f180c4d940d1ec04943b0bb451`;
the Bisonte fast circuit was then rerun and passed. The changed branch does not
execute in the six slow cases or before the five remaining fast failures. Those
11 receipts are retained at their actual earlier source identity, not described
as source-identical reruns of the final pilot.

The drone session runs used the observer before the later plane-only initial
state addition. Their car/drone callbacks are unchanged. Exact earlier/final
observer hashes and the scoped difference are retained in the verification
receipt. Final-path real drone activity tests additionally pass after the
complete integration. These distinctions preserve the actual evidence scope
without repeating unrelated trajectories merely to change a file hash.

## 3. Findings, fixes and remaining gaps

### F1 — Default recovery guidance could precede measured takeoff

The existing fixed-wing pilot starts in `recover`. The application driver installs
its reader during loading, then awaits a render frame before beginning the
physical phase. A delayed frame could therefore apply guidance before the
takeoff evidence window. New runway-course requests now hold idle until the
explicit phase start. A real-session check delays that start by 480 physical
ticks and verifies zero throttle and no guidance updates. The observer also
records initial accepted position, velocity and attitude; the reducer rejects
a start above 0.05 m/s or a discontinuity into the first sample. This correction
is scoped to the new runway-course contract.

### F2 — Brief wheel separation is not confirmed liftoff

The steady and gusty takeoffs produced very short unsupported intervals during
the transition from roll to flight. Treating the first unsupported tick as
confirmed liftoff created a false failure when support briefly returned.

The contract now records each provisional episode, then confirms liftoff only
after 120 continuously clear accepted ticks. Recontact after confirmation still
fails. The actual three-tick steady episode lasted 12.5 ms; the gusty episodes
lasted approximately 4.17 and 8.33 ms. A wall-time trajectory sampled every 100 ms
could miss all of them. Reported peak body AGL is explicitly body height, not an
empirical tyre rebound-height measurement.

### F3 — Visual damage stage missed early numeric damage

An initial Bisonte fast tabletop landing raised suspension damage to about
0.007005 while the visual stage remained `intact`. Stage-only evidence could
therefore wrongly certify a clean landing. The observer now retains body
damage, suspension damage and drive scale; the independent reducer enforces the
same explicit numerical tolerance as the pilot. The fast obstacle failures are
kept as diagnostic evidence.

### F4 — One throttle profile was insufficient for both cars

The first slow Nitro controller used the electric truck's 0.35 throttle and
rolled back on the tabletop approach. It crossed the start line backward and
failed. The Nitro slow profile now applies its own 0.70 drive demand below the
target speed through ordinary controls. Both slow circuits and all four slow
obstacle cases then completed cleanly. This is controller adaptation, not a
change to the Nitro powertrain.

### F5 — Fast lap completion needed braking before the finish

The car finish line is only 0.775 m before the next tabletop entrance. The
initial fast Bisonte circuit completed all six gates but reached the ramp while
braking, sustaining body damage near tick 4489. The final controller slows only
after the preceding gates, over the last four metres before the finish, then
crosses the unchanged finish and stops normally.

The corrected run completed at tick 4962 with 3362 consecutive in-band pace
ticks, 88.789 m of observed route progress, all six ordered gates, 120 supported
stopped ticks and zero damage. Its actual circuit includes unsupported episodes;
that success does not qualify the separate fast tabletop/step-up profiles,
whose approach, throttle and stopping objectives differ.

### F6 — Crosswind ground-start preparation remains unresolved

The ordinary 5 m/s crosswind runway reset refused with:

```text
runway start: idle support pose unresolved: bounded line search found no feasible descent step
```

The run stops before physical coverage. This is a reproduced admission gap; the
record does not establish whether the cause is solver strategy, model parameters
or a physically infeasible supported pose. Investigate the existing ground-start
owner with this exact weather/model input. No airborne fallback or pose override
was used.

### F7 — Fast obstacle landings still need investigation

Bisonte fast tabletop and step-up show approximately 0.007005 and 0.004693
suspension damage respectively. Nitro's three fast modes show approximately
0.001763 body damage and drive scale 0.998942 near tick 475 at the first ramp.
The evidence demonstrates failed clean-run scenarios; it does not by itself
prove the damage model is wrong. Inspect approach speed, suspension travel,
contact work and landing attitude before choosing a controller or physics repair.

### F8 — Guard and reporting defects caught during implementation

Cross-language admission tests caught whole-Dictionary equality rejecting the
Python JSON runway contract; explicit closed scalar comparison now admits all
20 resolved requests. Additional adversarial checks close a fast-as-slow pace
false pass, independently verify ordered car gates, require both wheel and hull
support semantics, reject stale/corrupt stream identities, and distinguish
incidental car hops from target-jump qualification. These were review findings
in this implementation, not claims that every issue existed in the prior app.

## 4. Verification

The complete portable GOD TEST Python suite passes, including the new catalog
and evidence counterexamples. The retained
[test receipt](2026-12-07-physical-evidence/verification.json) owns the final
count and hashes. Additional pinned-engine checks include 83 real-driver
admission assertions, 71 car pilot fixture checks, 32 drone pilot fixture checks,
the existing pilot regression, the 20-case physical-session roster above and two
actual drone activity lifecycle cases.

Tests use the repository-pinned `4.8.beta2.official.cafc17a19` binary downloaded
through the repository helper and verified against its checksum. The checked
runner rejects engine diagnostics even if a script prints a success marker or
the process exits zero. Early sparse-checkout/font/import failures were retained
as failed setup attempts, followed by clean checks after restoring/importing the
required real resources. They were not counted as successful validation.

Raw streams were independently reduced again after evidence hardening. The
retained JSON contains their SHA-256, size and summary; the larger streams can be
regenerated with the committed harnesses below. Checked reports and engine logs
are retained beside the verification receipt. Headless runs overlapped on the
same host; their wall times are not performance benchmarks.

## 5. Reproduce the focused checks

Use a complete checkout with the pinned engine and imported resources. On an
enrolled host, use its configured test authority and ownership route. The
following local commands apply when no pool is configured; `tools/godot/run_checked.py`
owns diagnostic and timeout verification. Use fresh paths on every attempt.

```sh
python3 -m unittest discover -s tools/godtest -p 'test_*.py'
python3 tools/godtest/godtest.py list --courses --brief
```

For the real drone-session harness, choose `oval-lap`, `oval-race`, `tower-lap`
or `tower-race`. The output directory must **not yet exist**:

```sh
OPENRC_COURSE_TEST_OUT="$PWD/tmp/drone-course-01" \
python3 tools/godot/run_checked.py --out-dir tmp/course-checks \
  --label drone-course --timeout 240 --require-text 'DRONE_SESSION oval-lap PASS' -- \
  .tools/Godot_v4.8-beta2_linux.x86_64 --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/godtest/test_drone_course_session.gd" -- --scenario=oval-lap
```

The car harness expects an **existing empty** output directory; its child cases
must be fresh. Omit selectors to attempt all 12 car cases, allowing a sufficient
outer timeout. Failing diagnostic presets intentionally return a nonzero exit.

```sh
mkdir -p tmp/car-course-01
OPENRC_COURSE_TEST_OUT="$PWD/tmp/car-course-01" \
python3 tools/godot/run_checked.py --out-dir tmp/course-checks \
  --label car-course --timeout 360 --require-text GOD_CAR_SESSION_TESTS -- \
  .tools/Godot_v4.8-beta2_linux.x86_64 --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/godtest/test_car_course_session.gd" -- \
  --vehicle=mt8-bisonte --pace=fast --mode=circuit
```

For the runway harness, resolve an exact manifest with the Python catalog, set
`OPENRC_COURSE_TEST_MANIFEST` to that absolute file path, and set
`OPENRC_COURSE_TEST_OUT` to a new absolute directory. Run
`test_runway_course_session.gd` through the same checked runner with completion
marker `RUNWAY_COURSE_SESSION`. `test_course_driver.gd` accepts an array of all
20 resolved manifests through `OPENRC_COURSE_CATALOG_TEST` and checks the runtime
admission boundary without launching the application. The
[tool guide](../../../tools/godtest/README.md#physical-course-experiments)
owns normal end-to-end GOD TEST commands.

## 6. Next engineering steps

Promote the proven slow routes and drone courses only after the full rendered
Home-to-shutdown path and repeatability are checked on the intended hosts.
Investigate the crosswind support solve and five remaining fast car failures
with the retained inputs. Extend rebound and friction reporting with per-wheel
material identity and force-work/energy metrics before introducing unconstrained
surface or suspension sliders. Integrate the earlier audio, screen and Settings
plans against these repeatable physical workloads, with separate device evidence.
