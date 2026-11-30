# NK-3 — native aircraft evaluation

Step NK-3 of the [native-kernel scoping](../../native-kernel-scoping-2026-10-27.md#phases-r-research-i-implementation)
implements continuous aircraft evaluation through one prepared `VehicleModel.stage` boundary. The qualified
Linux x86_64 delivery requests native physics by default for the current aircraft catalog and admitted flight
conditions, preserving the shared kernel and float64 state. Unsupported or unverified configurations retain
reference fallback; explicit reference selection remains available.
Code and commands: [research/native-kernel](../../../../research/native-kernel/README.md).

The original 2026-10-27 milestones and first promotion below cover the legacy prescribed-RPM Ugly Stik only.
The owner subsequently requested every simulatable aircraft and supported condition; the
[current coverage](../../../../research/native-kernel/README.md#qualified-aircraft-coverage-nk-3) and expanded
qualification below supersede that delivery scope. Historical “electric Stik” labels refer to the legacy
prescribed-RPM baseline, not coupled electric or battery support.

## Expanded Linux qualification (2026-10-29)

The expanded delivery is installed as the application default, with native library `d023a875…17fc1` and
receipt `689f0d56…f74e`. An ordinary source-application flight, with no backend override, selected native.
The local qualification output `tmp/openrc-simulator-nk3-default-linux-x86_64.zip` was outside Git. Its recorded hash was `02c5495f…ac91e7`, and its executable hash was `f8cd0408…b29c`. See the [Linux package build and verification procedure](../../../../research/native-kernel/README.md#linux-release-packages). The original rollback ZIP and previous local
installation/cache remain preserved. No remote release has been published.

| Verification | Completed evidence |
| --- | --- |
| Full declared fleet | 11 checked shards; 1,202 completed flights, 28 startup refusals, six runtime refusals and two terminal scenery collisions |
| Native installation | 19 source-bound installer gates; seven installed native scripts, 1,115 checks; ordinary default flight selected C++ |
| Linux package | Five native modes, 18 routes, exact 65-row player replay, 720-tick trim smoke, streamed ZIP CRC/SHA/mode checks and full ELF audit |
| Policy | 650 combined Godot checks and 39 Python tests; strict typed-state, owner, prefix and metadata checks |
| Paired release timing | 60 complete probes / 30 comparable pairs, with matching state fingerprints and actual native execution |

Completed-flight cases ran 600 warmup and 2,400 sample ticks. Refused starts, runtime-domain rejections and
terminal collision prefixes have separate classifications and never receive completed-flight credit.
The existing start contracts and physical event thresholds were preserved.

The full runtime campaign and package bind commit `d94816580`. Its eleven Godot shards passed; the original
Python coordinator rejected their full-precision JSON because its metadata pin came from a reduced-precision
diagnostic. Independent decoding of the unchanged typed bytes established the exact production projection.
Commit `2e2aa3c55` corrects only that Python pin and its tests. The supported report-reuse workflow revalidated
all eleven unchanged reports and checked logs, with the same runtime inputs, manifest, engine, native binary
and cache contents. The corrected aggregate is `5041062f…b6bedc`; the original coordinator failure remains
retained. This correction adds no rounding tolerance. The C++ binary was built at `eef621296` and reused after
exact input verification; its source digest remains `14c124bb…72f03`.

The final package's median paired tick-cost ratios on the Intel Core i5-10500 Linux host were:

| Aircraft / propulsion | Trim | Manoeuvre |
| --- | ---: | ---: |
| Ugly Stik / legacy prescribed RPM | 1.65× | 1.66× |
| Stik 61FX / finite two-stroke glow | 1.72× | 1.86× |
| Turbo Lumber / coupled electric | 1.90× | 2.15× |
| P-51 / finite liquid combustion | 2.76× | 2.75× |
| Avanti P100-RX / turbine | 2.20× | 2.30× |

Each cell is the median of three alternating reference/native mean tick-cost ratios. The median across all
30 pairs is 2.11×. The workload includes production input/simulation and its observer, excluding rendering,
audio, OS input and presentation. All 60 probes completed 3,000 ticks each; the monitor recorded no competing
owned heavy work. These measurements do not establish helicopter performance, whole-application FPS,
1080p qualification, Gate P or physical realism. Three pairs per case are not population confidence bounds.

This delivery is Linux x86_64, tested with Linux 6.8 and glibc 2.39. The native ELF requires GLIBC 2.38 and
the engine GLIBC 2.34; static inspection does not qualify every distribution or driver. Native Windows/macOS,
ground-vehicle qualification and physical validation remain separate. Existing helicopter spatial/OU/column
weather restrictions and hot-high hover-trim refusal remain unchanged.

`expanded_default_linux` in the [canonical evidence record](revalidation-linux-2026-10-28.json) owns the
complete identities, corrected aggregation, timing, installed checks and recovery references. Earlier records
below retain their original scope and results.

### Earlier qualification attempts

The earlier frozen candidate is source `eef621296`, native library `d023a875…17fc1` and release executable
`d0ca3640…a82c1`. Its 19 installer gates, 191 admission and 214 wheel-layout checks, UBSan checks,
five packaged native modes, 18 application routes and exact 65-row player replay passed. The six-file
Linux candidate ZIP passed streamed CRC, SHA-256 and permission checks. At that snapshot, the full 1,238-row fleet campaign
and shared-workspace installation were pending; that candidate was not promoted. Its exact executable
and sidecar contents are retained losslessly; the superseded ZIP container is no longer retained.

The first full campaign stopped on two FS64V runway/gusty cases at attempted tick 806. Independent paired
diagnosis reproduced both failures on the reference, with identical accepted prefixes, midpoint trial/context,
finite reverse-demand cause and rollback. The four-stroke proof now pins that observed boundary; all six
runtime-domain proofs pass the required native test (264 checks), with 25 Python policy tests, 98 real
two/four-stroke diagnostic checks and 40 C++ boundary checks. That declaration had 1,214 flight rows,
18 startup refusals and six runtime refusals. A complete rerun was required at that snapshot; the shortened
diagnostic runs and interrupted shards are not full-fleet evidence. No simulation equation, aircraft data or
native library changed. Fresh installer receipts must bind the updated external test harness.

A subsequent `15ff428` inventory covered all 1,238 row keys: 830 rows from full-length runs and 408 from
two-tick electric startup checks. It found ten additional shared reset failures: Avanti, P-51 and both Turbo
Lumber battery modes on runway/crosswind (eight rows), and ideal-battery X8 at half power in hot-high
conditions (two rows). Both requested backends retained reference ownership at these failures. The owner
chose to preserve the start contracts and record these limitations separately. The runway outcomes are
bounded numerical nonconvergence, not proof of physical infeasibility; X8 has a distinct trim-throttle refusal.
The reviewed exact-case policy expects 1,204 flights, 28 startup refusals and six runtime refusals. Its required
CI run passed 567 checks, including all ten paired startups and six actual runtime-domain proofs; 32 Python
policy tests passed. Independent mutations of mass, auxiliary callbacks, trims and live selections were rejected,
as was a matching but rehashed forged configuration. Neither the short inventory nor pass-status rows in a failed shard qualify
flight. The merged application at `8e32069aa` also changes rendering, launch and export sources; the earlier
executable and its timings remain historical evidence for their original bytes, not qualification of that merge.

The subsequent `4699405` campaign found two further incomplete rows: X8 with pack battery, hand launch and
`spatial-crosswind-v1`, with either soft-hull setting. Independent paired runs matched all 1,641 typed state
boundaries through accepted tick 1,640 and the terminal tree-crown collision. Native ownership remained installed
with 1,640 contexts and 6,560 stage calls; both stopped attempts preserved the terminal state. The measured
normal contact speed was 23.196 m/s, above the existing 22 m/s foliage-crash threshold. This is a committed
terminal scenery event, not an RK rejection or rollback. Zero raw throttle input retains full commanded throttle
because that input is a rate. These results establish shared software behavior, not physical validation.

The original campaign completed with ten passing shards and the failed X8 shard; it remains failed. The separate,
narrowly pinned physical-terminal classification passed 650 combined checks and 36 Python tests. Independent
review rejected 146 forged-proof mutations and four live ownership/callback mutations. It does not turn a partial
trajectory into a completed flight. The revised declaration is 1,202 complete flights, two physical terminals,
28 startup refusals and six runtime refusals; this policy change required the subsequent fresh campaign. No equation, aircraft data, input
tape or start contract changed. The `a742ad11…` Linux executable passed its functional package checks and ELF
audit, but remains unpromoted and has no quiet timing result. Its executable is retained losslessly through verified VCDIFF recovery, with five independent sidecars;
the duplicate executable links and ZIP container were removed after verification. Raw diagnosis and artifact identities are recorded under
`x8_physical_terminal_follow_up` in the revalidation record.

The earlier `d0ca3640…` release performance campaign completed all 60 probes: three alternating reference/native
pairs for each aircraft/case, with 600 warmup and 2,400 sampled ticks. Every pair was comparable, with
matching state fingerprints and actual native execution. Other owned heavy jobs were idle. On the local
Intel Core i5-10500 host (12 logical CPUs, Linux 6.8, glibc 2.39), median paired tick-cost ratios were:

| Aircraft / propulsion | Trim | Manoeuvre |
| --- | ---: | ---: |
| Ugly Stik / legacy prescribed RPM | 1.58× | 1.62× |
| Stik 61FX / finite two-stroke glow | 1.73× | 1.78× |
| Turbo Lumber / coupled electric | 2.08× | 2.20× |
| P-51 / finite liquid combustion | 2.77× | 2.68× |
| Avanti P100-RX / turbine | 2.20× | 2.17× |

Each ratio is reference mean tick cost divided by native mean tick cost, then the median of three pairs.
These measure the detached production tick, including input and simulation, with the observer enabled.
They exclude rendering, audio, OS input and scheduling; they do not qualify 1080p, the 500 µs/Gate P budget,
physical realism or helicopter performance. Three observations per case are not population confidence bounds.
The earlier attempt used an incomplete Avanti catalog ID and failed before its turbine simulations; that
attempt is retained and excluded from qualifying timing evidence.

Exact reports, source identities, the candidate archive and the retained original rollback are indexed under
`coverage_expansion_components_2026_10_28.abi2_integration_in_progress.native_admission_follow_up` in the
[revalidation record](revalidation-linux-2026-10-28.json).

## Normal-flight integration (2026-10-28)

`FlightSession` owns the optional prepared native stage. Reset and restore create a fresh helper and prime its
context before tick-zero load evaluation; refusals retain the previous helper/model and accepted physical state.
Accepted field/lake/contact changes reprepare outside evaluation. Per-tick comparisons reject bypassed changes
before stale coefficients run. Native checkpoints add an outer v14 identity envelope; reference formats and
configuration hashes remain unchanged. Exact replay verifies the actual backend, while explicit reference
candidates report the solver change. Mid-recording backend changes leave an incomplete diagnostic prefix.

The source receipt now includes the adapter and stock aircraft JSON, and runtime selection also requires the exact
verified engine executable. Scope remains stock Ugly Stik, Linux x86_64, calm supported configurations, with
explicit reference fallback. No C++ equation, aircraft data or golden flight was changed in this integration.

Requalification of the unchanged binary passed 128,565 stage comparisons and 155,931 trajectory comparisons
(49,553 matching ticks). The installed native session test passed 118 checks, including 960 exact ticks, resets,
rollback, restore, identity refusal, environment changes and stale-state protection. Native replay passed 44
checks, including a complete 64-tick exact recording/replay. A separate imported app copy without the library
passed 54 fallback checks. The native helper passed 26 checks and trajectory policy passed 105 checks. A normal CLI native trace completed 240 ticks and
identified the native binary in its metadata. Existing checkpoint, reset-transaction and publication tests passed
92, 148 and 180 checks. Operational commands and admission limits live in the
[normal-flight guide](../../../../research/native-kernel/README.md#normal-flight-backend-selection).
Reports, logs and receipt are retained in the `normal_flight_integration` section of the
[revalidation record](revalidation-linux-2026-10-28.json).
The ordinary Main flight route also selected native successfully. The companion source pin was renewed through
the existing rebind tool: all nine retained tapes (2,881 rows each) produced identical candidate CSVs against the
previous accepted solver. [Rebind receipt](../../ai-companions/AFC-02/rebinds/2026-10-28-5ec70a64-to-e73bc476.json).

The broad regression run exposed a reference CSV compatibility issue: adding `stage_backend` to every trace
changed frozen reference metadata. Commit `f608ecb55` now adds it only to native traces; reference ORFL headers
still identify the backend explicitly. Reusing the retained capture tool in disposable diagnostic copies showed
all 16 checkpoint/metadata/CSV/three-tick digests across four aircraft match the pre-integration session
`b16c48de4`, with the same current dependencies. The fixed-brake fixture still reports seven failures with both
session versions; no golden or frozen fixture was regenerated. The revalidation record retains both controls.
The final source was requalified with the same stage/trajectory counts, 118 session checks, 44 replay checks,
26 helper checks and a native CLI trace. All nine companion tapes also remained identical through the
[final source rebind](../../ai-companions/AFC-02/rebinds/2026-10-28-e73bc476-to-1d7e67b8.json).

Across the partition prefixes and checked continuations, all 853 unit scripts ran: 852 passed and the fixed-brake
fixture above remained red. Shared-host 60-second timeouts passed on repeats; remaining continuations used
600-second supervision with the original assertions and existing known-physical-limit flags. An audio queue
assertion also passed on repeat. The metadata fix landed during this broad run, so this is not a clean,
single-snapshot standard-suite pass. Final native and reference-compatibility checks were repeated explicitly.
The integration partition (`OPENRC_TEST_PART=integration app/test.sh`) completed with exit 0, including resource
import, script parsing, generated-data checks, fleet CLI traces, logger failures and 30/60/144 FPS equivalence.
Its final ground-contact checks passed 21/116 (E5a) and 125 (E5b). The same shared-tree qualification limit applies.

The historical speedups below describe the research adapter. This session integration adds a configuration guard;
at this integration checkpoint its end-to-end speedup had not yet been measured. Later sections record
production and release-package measurements. Windows/macOS native execution and 1080p target-hardware
qualification remain open. Software equivalence is not physical validation.

The C++ ownership increment transfers the completed wheel-rate vector into the stage result with `std::move`.
This removes the explicit copy and its separate destination allocation without changing arithmetic. A production
probe now measures the real session's backend selection, configuration guard and tick-context handoff, checking
native coverage and typed state fingerprints at every initial, warmup and sample boundary. Its report and
before/after reducer reject fallback, incomplete work, altered sources and mismatched trajectories.
Shared-host contention prevents attributing a timing gain to this small C++ change. Larger native pre-step or RK
integration should follow isolated target measurements and preserve the shared `VehicleModel` contract.

## Production-path hardening and measurement (2026-10-28)

Library `eb415e50…7db6f` contains the wheel-rate ownership change. Final requalification passed all 128,565
stage and 155,931 trajectory comparisons (49,553 exact ticks), followed by 26 adapter, 118 session and 44 replay
checks with explicit native-success markers. The installer now excludes the extension from automatic discovery
and removes its old cache registration. The loader checks the canonical descriptor, exact local binary, engine
and sources before initialization, rejects preloaded code, and handles corrupt receipt/ABI metadata without
engine errors. Nineteen disposable Godot loader cases, 21 installation/policy tests and 17 probe guard cases pass.

The final production campaign used an isolated source checkout: three alternating reference/native pairs per
case, 600 warmup and 2,400 sampled ticks per process. All 18 processes completed, with 27,000 matching ticks
per backend. Median values across the three pairs on the shared Linux development host:

| Case | Reference mean µs/tick | Native mean µs/tick | Paired speedup | Native p95 µs/tick |
| --- | ---: | ---: | ---: | ---: |
| Trim | 1,024.7 | 520.8 | 1.98× | 818 |
| Manoeuvre | 975.2 | 541.6 | 1.87× | 844 |
| Runway idle | 2,247.7 | 766.2 | 3.01× | 1,153 |

These timings include the production session guard and context handoff, but exclude rendering, audio, OS input
and presentation observers. They do not qualify Gate P, a release template or a display resolution. An earlier
C++ before/after candidate campaign correctly failed because another session changed application files; it also
overlapped a CPU-heavy rendered run. Do not attribute a speedup to `std::move` from these measurements.

The new `native-kernel-linux` CI job builds and qualifies NK-3, requires the native test branches and checks a
short production pair; release publication depends on it. Workflow lint and nine CI partition tests pass locally;
the remote job has not been run. The final companion source rebind preserved all nine 2,881-row tapes and
passed 43 profile checks. Commands remain in the [native guide](../../../../research/native-kernel/README.md)
and [performance guide](../../../../research/performance/README.md); exact identities, results and limitations
are retained under `production_path_hardening` in the [revalidation record](revalidation-linux-2026-10-28.json).

## Promotion to the default backend

The owner requested completion and default promotion on 2026-10-28. This original promotion made NK-3 the
application's default physics request for its supported Linux x86_64 delivery route. Admission then covered
stock legacy prescribed-RPM Ugly Stik, calm weather and the stage's supported capabilities. Other aircraft,
unsupported conditions/platforms and missing or mismatched installations retained reference. `--physics-backend=gdscript_reference` is the explicit
opt-out. The low-level `FlightSession` default stays reference for tools, historical tests and replay.

This original promotion was based on the following completed software and delivery checks:

- Installed binary/source/engine at that promotion: 128,565 exact stage comparisons and 155,931 exact trajectory
  comparisons, covering 49,553 matching ticks; no equation, aircraft-data or golden-flight change.
- Actual Linux release executable: 88 stage, 118 lifecycle and 53 replay checks, each requiring native execution
  and a normal completion marker. Native initialization was absent before verified admission in every process.
- Player workflow: the existing flight-log CLI exactly replays the packaged native recording (65 rows,
  `complete=true`, `solver_changed=false`), exports it, and refuses a recording bound to another executable.
  The [native tape](package-native-linux-2026-10-28.orfl) and
  [reference tape](package-reference-linux-2026-10-28.orfl) retain the final executable identity.
- Twelve default-route cases pass, including ordinary flight, explicit reference, P-51 fallback, missing library,
  changed descriptor, changed binary despite a matching external binary receipt, malformed artifact receipt,
  mismatched executable identity, and invalid/scripted requests. Private fixtures preserve other native sidecars.
- Nineteen disposable editor loader cases, 53 native tool-policy tests, 21 performance-report tests and 31
  flight-log tool tests pass. A sparse fresh checkout passes the nine packaging policy tests. The current
  companion rebind preserves all nine 2,881-row tapes and passes 43 profile checks.

The final exported executable is `df3f0f97…daca0`, with native library `eb415e50…7db6f` and official Linux
release template `93cdaedf…8ddf3`. The embedded manifest pins source and library provenance; the artifact
receipt binds the exact executable including its PCK. Runtime checks use those immutable package bytes,
not loose source files or a mutable sidecar's binary claim. These receipts establish consistency, not signatures.
CI transfers the verified library/oracle evidence into export, then runs these package, player-replay and default
checks before archiving. Workflow lint and partition/export policy checks pass locally; remote CI was not run
in this session. The local package qualifies NK-3; the separate ground-vehicle native release artifacts remain
owned and gated by their existing CI jobs.

The actual release performance campaign used the fixed embedded production probe, an isolated source snapshot,
three alternating pairs per case, 600 warmup and 2,400 sampled ticks per process. All 18 processes completed,
with 27,000 matching ticks per backend and native coverage at every tick. On the shared Linux development VM
reporting an Intel Core i5-10500 and 12 logical CPUs, medians across the three pairs were:

| Case | Reference mean µs/tick | Native mean µs/tick | Paired speedup | Native p95 µs/tick |
| --- | ---: | ---: | ---: | ---: |
| Trim | 852.2 | 438.8 | 1.94× | 644 |
| Manoeuvre | 852.1 | 407.6 | 2.07× | 575 |
| Runway idle | 1,929.2 | 673.1 | 2.87× | 1,076 |

These are detached production-session CPU measurements, including the configuration guard, context handoff,
collision and accepted-step callbacks. They exclude rendering, audio, OS input and scheduling. Fingerprint and
counter checks run outside each tick stopwatch and can perturb later samples. The relative gain supports
this scoped default; it does **not** close the 500 µs/Gate P budget, 1080p rendering qualification, physical
validation, fleet-wide native coverage, or Windows/macOS native delivery. Those remain separate acceptance work.

Exact identities, checked reports, timing summaries/raw-report hashes, replay reports and artifact hashes are retained under
`official_default_linux` in the [revalidation record](revalidation-linux-2026-10-28.json). Operating commands
live in the [native guide](../../../../research/native-kernel/README.md#linux-release-packages) and
[flight logging guide](../../../FLIGHT-LOGGING.md).

## Verification gate repair (2026-10-28)

The old install gate checked requested trajectory length, so two equally truncated runs could approve a binary.
It also accepted a passing stage report without requiring actual random-state coverage. The repaired gate requires
at least 10,000 compared stage states including malformed cases, all five trajectories with at least 960 actual
ticks each, the expected termination for each tape, and native coverage on every accepted tick. Fault injection,
restore and fallback checks now assert their prerequisites and completed work. Per-tick comparisons preserve
integer modes and individual float-array sizes.

The runner now binds results to the descriptor-selected binary, the engine, mirrored sources, harness versions and
a complete checked Godot run without engine errors. The installer checks the pinned Linux editor and current
identities; old reports lacking these fields require a rerun. Reserved options cannot replace the selected
extension or output path. A negative control requires an actual comparison difference, not just a failed run.
These are software-evidence repairs, with no changes to the C++ equations, aircraft data or runtime selection.

The lightweight regressions run in CI: Python through `research/test-tools.sh`, plus the standalone GDScript
trajectory policy check. The operational commands and exact scope are in the
[verification guide](../../../../research/native-kernel/README.md#verification-and-local-installation).

Revalidation: [retained results and receipts](revalidation-linux-2026-10-28.json), official Linux editor
`28485fbd…5e82`, unchanged C++ binary `a25f3c0f…0e11`. The mirrored sources and harness hashes match the runs;
the session source is newer than the 2026-10-27 snapshot. Stage: 128,565/128,565 comparisons over 12,000 contexts
(918 malformed). Trajectories: 49,553 matching ticks, with the same case lengths and fingerprints listed below;
155,931/155,931 comparisons including the new array-size/mode checks, five fault paths, two 1,200-tick restore
passes and the 960-tick P-51 fallback. All five cases have zero uncovered native ticks. Timing was skipped.

Local installation succeeded with the stricter gate. `test_native_stage.gd` then exercised the native branch:
26 checks, zero failures, including 960 exact ticks and uninstall back to reference. Policy regressions: 69
GDScript checks and 10 Python tests pass. Loading the original gate into a disposable Python process produces
16 assertion failures across three rejection tests, confirming detection of the former false positives. The
library is unchanged; revalidation refreshes its receipt without rewriting the mapped binary. An interrupted
intermediate run produced no complete report and was excluded. No full app suite, fresh fleet run, release
benchmark or hardware/display qualification is claimed by this gate-repair increment. At that snapshot,
normal-flight integration was still open.

## Milestone 2: the complete stage through the kernel

### Verdict

- The native joint stage replaces `FlightSession._wheel_evaluate` as `sim.model.stage` on a live session (one
  boundary, SF-08) and reproduces the reference byte for byte through the real kernel tick: 49,553 ticks in five
  cases. Trim, runway idle and manoeuvre run for 14,400 ticks each; the take-off tape and the lake glide each end in
  the same crash on the same tick. State, aux, continuous, inputs, loads and modes match on every tick, and so do
  the [session_probe](../../../../research/performance/session_probe.gd) fingerprints.
- The stage parts and the stage dictionary: 128,565 comparisons on 12,000 random tick contexts and states
  (918 malformed), all identical. Fault paths, a mid-run checkpoint/restore and the D6 fallback (P-51) also match.
- Per tick, at session_probe's boundary (median of three alternating pairs, two full runs): runway idle
  2.1–3.3 → 0.66–1.1 ms, trim 0.94–1.1 → 0.42–0.46 ms, manoeuvre 0.93–1.05 → 0.42–0.43 ms; per-pair speedups
  2.0–3.8×, 2.1–2.6× and 2.2–2.9×. The native stage then costs 24–36 µs per tick; 96–97% of the tick is still
  GDScript (pre-step, collision, input, kernel glue and observers).

### Findings

1. **Exact through the kernel.** With the milestone-1 rules, the propeller, hull, ground evaluation and assembly
   needed no special handling. The native stage was called four times and given its context once per tick in every
   run, and it was never uninstalled.
2. **Dictionary key type.** GDScript's `{loads = ...}` literal has `StringName` keys. A `String`-keyed native result
   is numerically equal and accepted by the kernel, but its bytes differ (all 11,421 stage dictionaries in the first
   stage-oracle run). The port now builds the reference's keys.
3. **The pre-step shields the stage from most overflow.** NaN or overflowing velocity and rates are rejected by
   the kernel's input checks or by the pre-step's downwash-lag update before any stage runs. Only a buried CG
   (1e306 m) reaches the stage, which then returns `{}` in both backends.
4. **Restore semantics (observation, not native).** After `checkpoint_json` → `restore_checkpoint_json` →
   `resume()` the session is paused with "checkpoint restored (recorded inputs)". The restored pass differs from the
   uninterrupted pass in both backends from the first tick (pitch command 0.0584 vs 0.0751). The two backends match
   each other exactly across the restore. The cause was not investigated.
5. **What stays GDScript.** See the attribution table. Once the stage is native, pre-step (anchors, servos,
   downwash lag), post-step collision, session input and the kernel's RK glue with `RigidBody.derivative` and
   observers make up nearly the whole tick. The research context hand-off (wrapped `pre_tick` calling the session's
   `_deflections`) moves the reference stage's first `_deflections` call into the pre-step. Pre-step time stayed
   within noise of the reference.

### Method

- **Adapter** ([stage_adapter.gd](../../../../research/native-kernel/stage_adapter.gd)): `config_for(session)` passes
  the committed model, gear, surface table, lake, prepared hull, layout, density and ground-effect reach, plus 14
  capability flags. `install` swaps `sim.model.stage` for the native method and wraps `pre_tick` to call
  `set_tick_context(aux, inputs, _deflections(aux), sim.time())`. No `app/` file changes.
- **Stage oracle** ([stage_oracle.gd](../../../../research/native-kernel/stage_oracle.gd), seed 20261027): 41% ground
  states as in milestone 1, 25% hull-heavy (any attitude, CG 0.1 m below to 0.6 m above the ground, including the
  lake bank), 34% airborne. Each state gets a random tick context: rpm 0, 0.5 (below `STOPPED_RPM`) or up to 1.1×
  maximum; servos; anchors at the contact points (stuck or sliding); downwash lag; random wind and density for the
  propeller component. 8% are malformed: special values, NaN, ±INF or negative stage times, wrong-sized wheel
  arrays. Each state compares the propeller, hull, `_ground_evaluation`, `_ground_up` and `_wheel_evaluate`
  against the live session. Coverage: hull loads in 3,266 states, 32,608 hull points over the lake's covered
  region, a turning propeller in 10,819, wheel loads in 5,749, and 271 stage results with non-finite loads.
- **Trajectories** ([trajectory.gd](../../../../research/native-kernel/trajectory.gd)): detached sessions built as
  session_probe builds them (Stik, default field, full scenery collision world, `near_runway` lake, soft hull).
  Each tick runs the session's `_physics_process`, then the simulation's.
  - Input tapes: session_probe's trim, runway and manoeuvre tapes, plus two research tapes, not pilot-qualified:
    take-off (throttle ramp over 1 s, rudder blip, pull at 5 s) and a lake glide from (110, 125, −10).
  - Comparison: the reference run, then the native run, in one process, compared tick by tick.
  - Fault paths: one injection at tick 1200 of the runway case, then `Simulation.step` (the kernel transaction).
  - Checkpoint/restore: manoeuvre case, checkpoint at tick 1200, run to 2400, restore, resume, run to 2400 again;
    each pass is compared between backends.
- **Timing:** session_probe's per-tick boundary (session `_physics_process` + simulation `_physics_process`), 600
  warm-up and 4,800 measured ticks per run. Three pairs per case, alternating which backend runs first; the
  medians of the pair medians and of the pair p95s are reported.
- **Attribution:** in both backends alike, GDScript wrappers time `pre_tick`, `stage` and the post-step collision
  callback; three alternating repeats, medians. The native stage's own time comes from the extension's counters.

### Results

Full data: [results-stage-linux-2026-10-27.json](results-stage-linux-2026-10-27.json) (stage oracle, trajectory run
with timing and attribution, an earlier timing repeat, the negative control).

| Stage part (12,000 states) | Compared | Identical |
| --- | ---: | ---: |
| Propeller loads (stage inflow, then `Propulsion.loads`) | 12,000 | 12,000 |
| `HullContact.loads` | 12,000 | 12,000 |
| `_ground_evaluation` ok flag / loads / wheel rates | 12,000 / 11,421 / 11,421 | all |
| `_ground_up` | 12,000 | 12,000 |
| Stage shape; loads, derivative, rotor momentum, dictionary bytes (579 `{}` in both) | 12,000; 11,421 each | all |
| D6 refusals (14 capability flags, tilted and electric propellers, live-mass hull, wash pieces) | 18 | 18 refused |

| Case | Ticks | End (both backends) | Fingerprint (both) |
| --- | ---: | --- | --- |
| Trim | 14,400 | flying | `32f76875fb843374…` |
| Runway idle | 14,400 | rolling | `85637b42b1c0e117…` |
| Manoeuvre | 14,400 | flying | `8676b495cda9ce9a…` |
| Take-off tape | 2,507 | crash, hull point 25 at 37.4 m/s | `d011d6a12f2593b0…` |
| Lake glide | 3,846 | crash, hull contact at 8.4 m/s | `64e0d6d0da8f2404…` |

| Injection at tick 1200 (runway), then `Simulation.step` | Both backends reject with | Bytes after |
| --- | --- | --- |
| NaN body velocity | current state is nonfinite, malformed, or has a degenerate quaternion | equal |
| NaN wheel speed | input or auxiliary state is nonfinite or malformed | equal |
| Velocity 1e180 / rates ±1e200 | pre-step produced nonfinite or malformed auxiliary state | equal |
| CG buried at 1e306 m | joint stage evaluation is nonfinite or malformed (stage returns `{}`) | equal |

Checkpoint/restore: both 1,200-tick passes equal between backends. D6 fallback: the P-51 (`p51d-mustang-120`) is
refused ("unsupported session capability: retractable"), keeps its `evaluate` stage, and its 960-tick
fingerprint equals a session where nothing was attempted. Negative control (`--mutant`: three more reassociated
sums in the hull, propeller and terrain, plus the milestone-1 sites): differing propeller loads 4,465, hull 590,
ground loads 3,063, wheel rates 2,079, ground-effect height 6,014, stage loads 4,943; verdict fail.

| Per-tick µs, session_probe boundary | Reference median | Native median | Reference p95 | Native p95 |
| --- | ---: | ---: | ---: | ---: |
| Runway idle (run A / run B) | 2,141 / 3,251 | 659 / 1,112 | 3,452 / 6,333 | 1,345 / 2,361 |
| Trim | 936 / 1,109 | 422 / 455 | 1,410 / 2,081 | 659 / 938 |
| Manoeuvre | 926 / 1,047 | 422 / 427 | 1,505 / 1,906 | 625 / 693 |

Host load (1/5/15-minute load average): run A (17:55 UTC) 9.99 / 5.91 / 5.44 at start and 5.07 / 7.43 / 6.84 at
the end. Run B (18:08 UTC) 4.81 / 5.93 / 6.36 at start, 3.4–4.4 (1 min) during the cases, 4.48 at the end.
Debug editor binary on 12 shared logical CPUs, with other sessions running Godot. Run B's runway pairs were
slower in both backends.

| Attribution, µs per tick (run B, median of 3 repeats) | Runway reference | Runway native | Trim reference | Trim native |
| --- | ---: | ---: | ---: | ---: |
| Session input (`FlightSession._physics_process`) | 221 | 176 | 167 | 135 |
| Pre-step (`pre_tick`) | 322 | 295 | 189 | 193 |
| Stage, four calls (inside the extension) | 1,782 | 36 (30) | 700 | 24 (18) |
| Post-step collision | 174 | 134 | 141 | 124 |
| Kernel remainder (RK4 glue, `RigidBody.derivative`, validation, observers) | 279 | 192 | 246 | 202 |
| Tick | 2,777 | 832 | 1,443 | 678 |

### Limits

- Linux x86_64, one shared host, debug VM, no release template or target host; Windows is not built (design note in
  the [code README](../../../../research/native-kernel/README.md#windows-build-nk-4)); macOS is
  reference-only.
- The native stage covers only this route: the electric Stik, fixed gear, legacy propeller, soft hull, calm settled
  weather. Every other aircraft or option falls back. The fallback is shown at session level for the P-51 only;
  other cases are shown by flag-level refusals. No fleet fingerprint run.
- Deterministic test tapes, not pilot flights; one oracle seed. The research context hand-off is scaffolding, not
  the integration design.

### Remaining work to app integration

| Item | Work |
| --- | --- |
| Packaging and receipt | Install into an ignored `app/native/kernel/` with descriptor, per-platform receipt (binary, source, lock and mirrored-source hashes) and godot-cpp licence, as the truck does; the loader checks the receipt and binary hash before `GDExtensionManager.load_extension`; ABI and backend version |
| Selection | Session backend setting, reference by default until qualified; `prepare_stage` at every revision boundary (aircraft commit and Workshop edits, `set_field`, `set_lake_context`, `set_collision_world`, hull re-prepare, `setup_weather`, soft-hull toggle, mass change, reset, restore) |
| Tick context | Replace the research `pre_tick` wrapper by a session hook in `_kernel_pre_step`, or port `_deflections` and read aux natively; the stage stays the only native boundary (SF-08) |
| Identity pinning (D4) | Backend identity and binary SHA in the checkpoint configuration hash and `trace_meta`; a checkpoint or `.orfl` from another backend restores only as a candidate |
| Fallback (D6, D8) | Reference installed first; a refusal, load failure, receipt, ABI or law-identity mismatch keeps it and records the reason; optional debug shadow mode comparing both every N ticks |
| Tests and CI | `app/tests` for loader, receipt, refusal and checkpoint identity; a Linux CI job building the library and running the stage oracle and a short trajectory run; a rule that edits to the mirrored GDScript (receipt list) keep the oracles passing |
| Gates still open | Fleet fingerprints (every other aircraft refused, unchanged), p50/p95 with the release template on the target host, the Windows build |

About 1–1.5 weeks for packaging, selection, identity pinning and tests (low confidence); target-host timing and
Windows depend on hardware access.

## Toolchain and identity

| Item | Value |
| --- | --- |
| Host | Ubuntu 24.04, Intel i5-10500 (12 logical CPUs, shared VM), glibc 2.39 |
| Godot | 4.8.beta1.official.4d10419ca editor `28485fbd…5e82` (debug VM; no release template) |
| godot-cpp | 10.0.0-stable `507ed9d840c01a3c5b2a39af8bb4000bfac30bf5`, API 4.7, profile {OS, RefCounted} |
| SCons | 4.10.1 wheel `bd9d1c52…7e126` (shared `research/native-slipstream/build.py`) |
| Compiler | g++ 13.3.0, `template_release` + `-fno-fast-math -ffp-contract=off -fexceptions -std=c++17` |
| Library (milestone 2) | `libopenrc_native_kernel.so` `a9b36f67792e850b069a115ac93d6f4e07e50e1c67115f4ba5abac0fa13300af`; sources `e47eae36…8cf5`, builder `ea96e1ea…8c3b`; mutant `697f9644…9199` |
| Library (milestone 1) | `58bffae91422c8e433a2858b0da4f3d46f23036b0950b4da66e37f08fc8fd50f`; sources `155a4068…6263`; mutant `90823587…ff52` |
| Imports | `atan2`, `cos`, `sin`, `sincos`, `sqrt` @GLIBC_2.2.5, `pow` @GLIBC_2.29; lock `850f6cf3…fa34` |
| Reference | `430c5feb6` plus the live tree: `app/sim/flight_session.gd` `d3cc9169…46b8` carries another session's uncommitted out-of-trim edit; the JSON records every mirrored source's hash |

## Milestone 1: components

### Verdict

- The terrain + lake sampler, GP-02 wheel evaluation and compressions, `Air.compute`, `GroundEffect.factors` and
  `Aero.loads` (with `_global_loads`, `_local_loads`, `local_flow_weight` and the wing wake source) return the
  reference's bytes: 488,259 comparisons, 0 differences, including 2,440 malformed (NaN, ±INF, ±0, subnormal,
  ±DBL_MAX) input sets (1,662 wheel, 778 aero). Every stage output has ≥ 12,000 states on the production Stik context
  (wheel outputs 15,900, aero outputs 18,000 with variants).
- A deliberately mutated build (reassociated sums, one commuted sum) fails the same oracle in every mutated
  component, so the oracle detects one-operation order changes, including NaN-priority-only ones.
- Through the GDExtension binding a component call is 40–67× cheaper than the GDScript call on the debug VM
  (wheels at runway rest 121 → 2.9 µs; aero 105–185 → 1.7–2.9 µs; medians of three runs).

### Findings

1. **Plain C++ doubles are not enough for malformed inputs.** With the GDScript arithmetic copied operation by
   operation, every finite result matched, but 53 of 305,459 comparisons (smoke run, malformed states only)
   differed in the sign of a NaN: aero loads 7, `_global_loads` 22, `_local_loads` 7, wheel loads 16, wake
   source 1. Mechanism: x86 SSE2 returns the first operand's NaN when both are NaN; the pinned engine's GDScript
   evaluator is left-first on every path (typed, Variant, packed, compound; probed), while GCC commutes `+` and
   `*`. Example (oracle input, rim speed +INF on one wheel): the slip force is +INF, the friction-circle scale
   `limit / INF` is 0, so `tire · scale` is the default NaN `0xfff8…` and so are the wheel forces; the rim
   derivative `(−tire − brake/r) / m` keeps the negated `0x7ff8…`, and so does `spin = (I/r) · rate`. In
   `loads[3] += r[1]·fz − r[2]·fy + spin·(…)` the reference keeps the left `0xfff8…`; GCC's `addsd` kept
   `spin`'s. Fix: all port scalars are `nk::R`, whose `+ − × ÷` are single SSE2
   instructions with the left operand first (inline asm). After the fix: 0 differences. Kernel cost rose roughly
   10–30% (loosely measured under load).
2. **Engine C++ helpers have their own operand order.** `lerpf` is engine C++, not the evaluator; its NaN priority
   is `weight · (to − from) + from` (17 math-probe NaN cases until mirrored). Finite results are unaffected.
3. **Engine helper semantics hold:** `absf` keeps a NaN's sign (not `fabs`), `maxf`/`minf`/`clampf` are the
   `a > b ? a : b` forms, `wrapf` matches godot-cpp's copy; 290,206 probe values identical, 32 float literal
   spellings parse to the same bits in GDScript and GCC. GDScript's `-0.0` literal is +0.0 (NK-1); the oracle's
   self-test caught its own use of it.
4. **D6 refusal works at prepare time.** Flaps, tailless elevons, a tabulated wing polar, an empty envelope, an
   unknown `surfaces` key and an unknown contact key are all refused with a reason; key allowlists cover every
   dictionary the ported laws read, so a new optional term added in GDScript disables native instead of being
   silently ignored.
5. **Gain is in the components that dominate the runway tick.** Reference cost per call on this VM: aero
   105–185 µs, wheels 121 µs, terrain 13 µs. A Stik runway stage calls aero, wheels and the ground-effect
   terrain once, four stages per tick: roughly 1.0 ms of reference work against about 0.02 ms native. This is an
   inference from component calls, not a tick measurement.

### Method

- **Reference.** `oracle.gd` runs with `--path app`; it preloads `app/physics/*.gd` and builds a real runway
  session (default field, `near_runway` lake, runway start, soft hull contacts) for the model, gear, surface table,
  lake and rest state. The extension loads at run time (`GDExtensionManager.load_extension`).
- **Comparison.** `var_to_bytes` of each output; a difference is classed as finite ulp, ±0, NaN bits, class or
  shape and recorded with exact bit patterns. A self-test must first flag a one-ulp, a zero-sign and a NaN-sign
  change. Law identities (`Aero.LOADS_LAW`, `Wheels.ROLLING_LAW`) must equal the native's.
- **Wheel states** (seed 20261027): around the rest pose over runway, rotor pad, grass and the lake bank; yaw
  anywhere, ±0.25 rad tilt or any attitude; ground clearance −0.06…+0.09 m about rest; creeping, rolling or wild
  velocities and rates; anchors at the contact points ±2 cm, stuck/sliding/garbage flags; rim speeds within ±3 cm/s
  of the contact speed (stuck path) or ±30 m/s; 10% malformed (special values in state, rims or anchors) and 6%
  wrong-sized anchor/rim arrays. Contexts: Stik (12,000), brake/steer/default-key gear variant, flat table without
  lake, invalid table, invalid lake, no gear.
- **Aero states:** 45% attached cruise (α −0.1…0.13, β ±0.08, 6–35 m/s), the rest any direction, near-zero and
  zero airspeed, rates to ±30 rad/s, wind, density 0.9–1.3, deflections, downwash lag NaN or set, ground height
  from the dry terrain under the CG or NaN; 8% malformed. Model variants: twist + `wing_cm_ac` + body side force,
  no ground effect, uncoupled strips, legacy horizontal tail.
- **Timing.** Alternating reference/native rounds (15 rounds of 1,000–5,000 calls), median µs per call; the
  native kernel alone is a 100,000–200,000-call loop inside the extension. Three full runs; the table gives the
  median and range. Editor (debug VM) binary, `nice 19`, load average 8–13 from other sessions on 12 cores.

### Results

Full data: [results-linux-2026-10-27.json](results-linux-2026-10-27.json) (library `58bffae9…`; first run with build
receipt, two timing repeats, the negative control). All three runs gave identical comparison counts. Re-run with
the milestone-2 library `a9b36f67…` at `430c5feb6`: 488,266 of 488,266 identical (seven more literals).

| Component | Compared | Identical |
| --- | ---: | ---: |
| Wheel loads / rim derivatives / compressions | 15,900 each | 15,900 each |
| Terrain with lake / without lake | 12,000 each | 12,000 each |
| `Aero.loads`, `Air.compute`, `GroundEffect.factors`, `local_flow_weight`, `_global_loads`, `_local_loads`, wake source | 18,000 each | 18,000 each |
| Surface-table validity (edited tables) | 315 | 315 |
| Math-shim probe / float literals / timing inputs | 290,206 / 32 / 6 | all |

Coverage on the Stik context: 7,316 of 12,000 wheel states loaded (17,124 loaded wheels, 3,244 stuck, 4,822 over
the lake's covered region, all four surface rows); the variant gear adds 1,521 braking wheels. Aero: 4,720 states
in the oracle domain (blend 0), 646 blended, 6,578 local strips, 56 NaN blend; ground effect active in 4,368,
downwash lag in 7,917; 536 malformed; 187 states where the reference itself is non-finite.

Negative control (`--mutant`, same seed and counts): differing outputs in aero loads 220 and `_global_loads` 279
(finite ulp), terrain 7,055 / 5,540, wheel loads 6,023 (27 of them NaN-bit only), rim derivatives 4,354,
compressions 9,100; the unmutated components stay identical.

| Component call (Stik) | Reference µs | Native via binding µs | Native kernel µs | Binding speedup |
| --- | ---: | ---: | ---: | ---: |
| Wheels, runway rest (3 wheels, lake context) | 121 (90–148) | 2.85 (1.76–3.00) | 0.63 (0.60–1.18) | 43–51× |
| Aero, runway rest (ground effect, blend 0) | 116 (91–173) | 1.73 (1.50–2.75) | 1.12 (0.93–1.32) | 61–67× |
| Aero, take-off 12 m/s (ground effect) | 185 (109–190) | 2.94 (2.28–3.85) | 1.95 (1.56–2.86) | 48–65× |
| Aero, cruise 15 m/s (blend 0) | 105 (58–111) | 2.59 (1.41–2.70) | 1.33 (0.83–1.53) | 41× |
| Aero, post-stall (local strips) | 107 (71–147) | 2.57 (1.76–3.05) | 1.29 (1.07–1.49) | 40–48× |
| Terrain sample, runway with lake | 13 (7–13) | 0.76 (0.46–0.76) | — | 15–17× |

Reference cost includes `Air.compute` (native computes it inside). Binding cost includes argument marshalling and
the returned packed array or dictionary.

### Limits

- Component calls only (milestone 2 adds the stage and trajectories). Debug-VM timings on a loaded shared VM are
  indicative (ranges above).
- Seeded random states, not exhaustive. Flaps, tailless elevons, the wing polar, slipstream and spatial
  (station-delta) air are refused, not ported.

## Restored OU layout (NK-3-WNEW-02, 2026-11-07)

The fixed-wing restore transaction stages `_turbulence_aux_index` with candidate aux, modes and weather before native backend preparation. A production-adapter probe first reproduced both stale-cache directions. The actual Linux native session then passes 343 checks, including steady-v2↔OU restores at ticks 0 and 37 and eight byte-identical continuation ticks covering the next OU interval/RNG update. Strict backend identity is retained. Reference probes verify cross-width cache rollback; a supported same-width native model validator refuses only after seeing a freshly prepared helper, then verifies the original helper, configuration guard, complete checkpoint and next native tick after rollback.

All 19 documented component/stage/trajectory/mutation gates pass on the refreshed source-bound library before installation. The native helicopter session separately passes 264 checks with `native exercised=true`. [Checked run and source identities](../../menu-investigations/UI-32/audit-20261107-r3-checks.json) retain the initial invalid-provider refusal fixture and its replacement, plus the incomplete first session attempt. The invalid-provider fixture could not establish healthy-owner rollback; the passing fixture preserves the live provider. Windows reference/fallback coverage is recorded separately. These runs establish bounded numerical behavior, not timing, macOS/Metal, new custom-weather domain or physical qualification.

## Reproduce

```bash
python3 research/native-kernel/build.py --jobs 4                           # library, descriptor, receipt
python3 research/native-kernel/run.py                                      # milestone-1 components
python3 research/native-kernel/run.py --script stage_oracle.gd             # stage parts, D6 refusals
python3 research/native-kernel/run.py --script trajectory.gd --timeout 3500 \
  --option ticks=14400 --option pairs=3 --option warmup=600 --option samples=4800 --option repeats=3
python3 research/native-kernel/build.py --jobs 4 --mutant                  # negative control
python3 research/native-kernel/run.py --mutant --script stage_oracle.gd    # expect verdict=fail
```
