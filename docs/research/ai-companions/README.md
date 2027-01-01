# AI flight companion evidence

Use the [player and developer guide](../../AI-FLIGHT-COMPANIONS.md) for controls and the [AFC implementation plan](../../plans/ai-flight-companions.md) for open work. The [architecture reference](../../COMPANION-ARCHITECTURE.md) describes the runtime contracts used in these measurements. Each report qualifies its own inputs, engine, workload and host. Historical references below to a “current” or “production” controller refer to the recorded snapshot.

## Source admission

The [January 1 baseline and automatic qualification](AFC-02-R6/README.md#2027-01-01-automatic-qualification) cover solver `532531e4…`, Main, AppRoot and the source-binding loader. Future builds can carry their own checked hashes while retaining this baseline.

On December 30 the [source requalification](AFC-02-R5/source-requalification-2026-12-30/README.md) qualified the companions on the vehicle audit repairs at `5d4f95038`, on official Linux Godot 4.8 beta2 with the GDScript reference. Nine new tapes are the rebind baseline and the profile pins Stik data `07e5e219…`. The aerodynamics, aircraft-contract, twin-float and lake-collision speed changes that joined afterwards left all nine tapes byte-identical, so the [re-bind](AFC-02/rebinds/2026-12-30-c3d63ae0-to-2aa956d7.json) pins solver `2aa956d7…`. The Main and AppRoot pins were renewed too ([what changed](AFC-02-R6/README.md#2026-12-30-vehicle-audit-renewal)).

The [21 December keyboard and shell renewal](AFC-02-R6/README.md#2026-12-21-keyboard-and-shell-renewal) covers Main and AppRoot at `6e3dff5e1` with the [existing solver qualification](AFC-02/rebinds/2026-12-21-ed609671-to-a01f740d.json).

On December 19 the H6 math3d routing in `ground_start.gd` (`f72337310`) changed the solver identity again. The [re-bind](AFC-02/rebinds/2026-12-19-9cf835f6-to-eed04c7a.json) found all nine tapes byte-identical, and the profile now pins `eed04c7a…`.

Later on December 18 the runway friction-sharing fallback in `ground_start.gd` (`24d3eb632`) changed the solver identity again. The [re-bind](AFC-02/rebinds/2026-12-18-6dd4cf98-to-4eb1b85a.json) found all nine tapes byte-identical, and the profile now pins `4eb1b85a…`.

The Mega Stick variants' five wheel-profile rows in `wheel_profiles.gd` (`bf36fde8e`) changed it once more. The [re-bind](AFC-02/rebinds/2026-12-18-4eb1b85a-to-9cf835f6.json) found all nine tapes byte-identical, and the profile now pins `9cf835f6…`.

On December 18 the FWU-22/23 hover admission (`310e3cf60`) and the Extra 300S pin (`213bcce55`) changed the solver identity. The [re-bind](AFC-02/rebinds/2026-12-17-e7f7efed-to-6dd4cf98.json) replayed all nine December 17 tapes on Windows against the accepted and current solvers: every 2,881-row CSV matched byte for byte, and the profile now pins `6dd4cf98…`. The Main pin was renewed after `15be00164` with [paired checks](AFC-02-R6/README.md#2026-12-18-candidate-comparison-renewal).

On December 17 the [source requalification](AFC-02-R5/source-requalification-2026-12-17/README.md) qualified the companions on the fixed-wing unification physics and the final Stik data at `450b2a705`, on official Windows Godot 4.8 beta2 with the GDScript reference. The retained tapes changed, so the solver could not be re-bound. All matrix, survey and replay criteria passed, the profile now pins solver `e7f7efed…` and Stik data `6fe43754…`, and nine new tapes are the rebind baseline. The same run renewed the Main and AppRoot behavior pins after the explorer UI work; [paired checks](AFC-02-R6/README.md#2026-12-17-explorer-ui-renewal) found identical results and a byte-identical circuit report.

On December 16 the [solver comparison](AFC-02/rebinds/2026-12-16-a0d78339-to-01ecb2be.json) covered the ground-vehicle changes between `ada2fedad` and `3067cabcc`. All nine candidate replay CSVs matched byte for byte on Ángela (M1, official Godot 4.8 beta2). This establishes parity on those command tapes only. The separate behavior renewal covers the Club shadow binding in `main.gd` and Home presentation changes in `app_root.gd`. Checked headless manifest, profile, shell and restore tests passed on M1. Changes to pinned inputs require renewed checks.

NK-8c at `5f367747b` renewed the behavior manifest's `main.gd` pin and the profile's manifest pin. Main `d57e8b44c` then renewed the solver identity after the same change added methods to `FlightSession` and `NativeStage`. The [November 29 solver receipt](AFC-02/rebinds/2026-11-29-bd5a8878-to-7a45bfc7.json) compares candidate replays of nine retained tapes on the accepted and changed solver trees: 2,881 CSV rows per tape match byte for byte. Its stated limit is those tapes, not exact replay or a new qualification. The [behavior manifest](../../../app/data/ai/companions/behavior-manifest.json) and [aircraft profile](../../../app/data/ai/companions/aircraft/jensen-das-ugly-stik-60.json) retain separate identities. Apply the [loader's](../../../app/ai/companions/profile_loader.gd) separate solver and behavior normalization rules to reproduce current source admission. This documentation comparison does not launch the simulator.

At that revision, the read-only committed-source comparison matches all 205 normalized solver sources to the profile's `7a45bfc7…` identity, all sixteen behavior entries to their sources, and the normalized manifest to the profile's `7552ed34…` pin.

The earlier [November 28 solver renewal](AFC-02/rebinds/2026-11-28-cd34e615-to-bd5a8878.json) and [sound-preparation renewal](AFC-02-R6/README.md#2026-11-28-sound-preparation-renewal) resolved the previous solver and `app_root.gd`/`main.gd` mismatches. Their bounded production evidence remains tied to those inputs:

The [qualification receipt](AFC-02-R6/2026-11-28-audio-behavior-renewal.json) tested `2498d4b85` plus the renewed pins on headless Linux x86_64 under WSL2, with the official 4.8-beta2 GDScript reference. Eight checked suites passed. Three companions completed 28,800 accepted ticks at 240 Hz in calm Club field with seed 1, reproducing the prior production report byte for byte and its 34.57 m minimum ground clearance. This is two simulated minutes of bounded manager/session evidence. It is not a new run of the complete `3ff0f0837` tree, a rendered Home/restart journey, audio, long-session soak or package acceptance.

See the [solver and behavior renewals](AFC-02/rebinds/) for their separate identities. The aircraft profile also declares a macOS arm64 MetalFX runtime identity with the same aircraft restrictions. That metadata declaration does not extend the Linux probe to Mac rendering or bypass aircraft, field and session admission.

## Qualification and integration history

[Verification and measured limits](AFC-00-06/README.md).
Follow-up evidence: [qualified profiles](AFC-02/README.md),
[cost attribution and equivalence](AFC-00-R1/README.md),
[lifecycle checks](AFC-03-R1/README.md),
[accepted-input and restore lifecycle repair](AFC-03-R2/README.md),
[seed, admission and status repair](AFC-02-R6/README.md),
[moving-encounter failures and selection repair](AFC-04-R1/README.md),
[avoidance clearance repair](AFC-04-R2/README.md), and
[sound, labels and accessible controls](AFC-05-R1/README.md).
The [stopped-traffic and maneuver-continuity repair](AFC-04-R7/README.md)
corrects frozen-aircraft forecasts and preserves held avoidance through observation
gaps. Its candidate verification is separate from source-profile admission.
The [terrain/traffic separation repair](AFC-04-R8/README.md)
prevents low terrain clearance from creating or prolonging an avoidance maneuver
when traffic is clear; terrain recovery and candidate-turn ranking remain separate.
The [prediction and selection repair](AFC-04-R9/README.md)
shares nominal guidance with control, corrects turn integration and interval
traffic checks, and prioritizes traffic-feasible turns over steering preferences.
The [fresh Windows checkout receipt](AFC-02/controller-dependency-checkout/verification.json)
records 1,200 successful script parses and all 16 companion regression groups;
its source snapshot and checkout corrections are explicit.
The [later controller promotion](AFC-00-R3/README.md#runtime-promotion-2026-10-21)
skips redundant clear-trajectory scoring and restores source-bound admission after
the separately verified solver merge. It changes no activity or population limit.
The [observation optimization](AFC-00-R5/README.md) preserves
the complete snapshot while sampling wind once and computing only airspeed.
Its actual one/three-companion regression matches all 1,200 observation rows;
observation, manager, recording and profile tests pass 267 checks.

The [Godot 4.8 qualification](../engine-upgrade/GDU-03/companions/README.md)
records 148/148 checks on both 4.7.2 and 4.8-beta1, with byte-identical sampled
trajectories and scenario metrics. The [beta2 follow-up](AFC-02-R5/README.md)
repeats the matrix and exact replay of nine fresh tapes. That receipt covers the exact official 4.8-beta2 build and its qualified sources, within the existing weather, population and activity limits.

The [2026-10-21 Windows working-tree parser gate](AFC-20-R1/parser-gate-20261021/README.md)
passes all 1,207 scripts with zero failures, engine errors or warnings and an
unchanged source manifest. The separate [Main/companions shell regression](AFC-00-R5/checks/main-shell-20261021/verification.json)
passes 49 checks with both the crash-context and observation changes present.
That run covered working-tree integration. It did not qualify full application tests, a fresh checkout or packaged exports.

Additional records cover the [initial pilot qualification](pilot/README.md), [beta1 tape rebind](AFC-02-R4/README.md), [reachable-turn survey](AFC-04-R3/README.md), [traffic scheduler](AFC-07-R1/README.md) and [crash presentation context](AFC-20-R1/README.md).

## Ground and airborne trials

The [initial eight-sortie campaign](AFC-09-R1/README.md) supplies the historical flights for the runway-exit evaluation below.

The separate [sortie research](AFC-09-R2/README.md) physically
flies takeoff, circuit, landing and runway-exit trials through the existing session
seam. Four of eight directional/weather sorties pass the original 22 gates plus
current full-airframe clearance, geometric wheel support, end-corridor compliance
and a continuous 0.25 s clear dwell. Three exit turns cross the end boundary;
west headwind clears the runway but still exceeds the approach speed ceiling.
These results keep runway activities out of the runtime fleet. All eight recordings
replay exactly. Their 245,035 common-prefix CSV rows match the historical flights
across every column; different stopping points remain explicit. The controller and
physics are unchanged, and the 50-sortie campaign and abort/go-around gates remain open.
In a separate [earlier-arrival trial](AFC-08-R1/README.md),
moving only the predicted arrival target 2 m upstream resolves east-south's exit
failure under the existing gates. The measured end margin is +0.259 m, touchdown
moves 2.005 m upstream, and the supported taxi start moves 1.971 m upstream.
All CSV columns match through tick 18028; the first changed command is at 18029,
and the complete candidate recording replays exactly. This one research case
does not change the historical matrix or enable runway activities.

The [production-controller survey](AFC-04-R4/README.md)
passes the 30 m player-separation target in six head-on/crossing cases per weather,
each flown for 60 seconds. The intentionally conflicting two-threat spawn is
reported separately and fails separation. Earlier failed crossing tapes remain
retained. The production migration passes its circuit matrix and six exact crossing
replays on the recorded source snapshot. The local-terrain floor causes documented
trajectory differences from the research controller. Its 3 m prediction uncertainty
is an engineering allowance. The [current-source prediction measurement](AFC-04-R6/README.md)
observes horizontal error up to 5.047 m at eight seconds while the same bank target
remains active, so 3 m is not a valid hard bound even in that fixture. The traced
and ordinary flights match and all four recordings replay exactly; this does not
establish a replacement bound or static containment. The 35 m local-terrain altitude target floor is not a
guaranteed flight-path clearance. Static candidate constraints, general recovery
and multi-seed endurance remain open.

## Cost, lifecycle and equipment

`Manager.last_tick_usec` now sums the matching before-step and after-step callback
durations, excluding the player solver between them. Opt-in detailed timing reports
exclusive prepare, advance, world-publication and residual after-step phases;
presentation is a separate render-callback sample. Preparation includes prediction
and control; advancement includes synchronous companion recorder callbacks.
Player recording and callbacks outside Manager are excluded. Disabled detailed
timing omits unavailable phase fields. These diagnostics do not enter flight
decisions. Separate prediction/control/recording attribution and a fresh complete
1080p hardware baseline remain open.

The measured three-companion CPU workload misses the plan's initial fleet budget.
The [promoted-controller Windows baseline](AFC-00-R4/README.md)
measures p95 frame times of 8.186/17.175/52.017 ms with one/two/three companions.
One passes the frame gate; two and three fail. All three pass the clock-pacing
gate in this single neutral-trim workload, which does not qualify all-visible
traffic or a supported population ceiling. The [earlier baseline](AFC-00-R2/README.md)
uses a different controller/world snapshot and is not a causal speedup comparison.
The isolated [observation microbenchmark](AFC-00-R5/checks/observation-abba-20261021/README.md)
averages 23.74 versus 16.80 microseconds per call in paired blocks on one prepared
state. This supports the observation change, but does not measure total flight or
frame cost and does not raise the experimental population ceiling.
A one-companion, 20-minute
headless flight completed all 288,000 ticks with stable node/object/resource counts
after 50 lifecycle cycles, including 10 visual/audio cycles. The three-companion
multi-seed endurance matrix, rendered soaks, finite-fuel recovery, fleet replay,
full crash presentation, complete feature translations and platform package checks remain open.
The first qualification target is the user's Windows 11 / Ryzen 9 5900X / RTX 3090
machine; native Linux/macOS tests and independent RC pilot review remain external
release gates. The selected machine has not yet qualified a busy-skies count.

The [external-session regression supplement](AFC-01-R1/README.md)
passes 65 equipment/start checks and 24 failure-onset/rollback checks. This verifies
software parity through the companion stepping seam; it does not add models,
runway activities or incidents to the available companion settings.

## Prediction, containment and replay probes

The independent traffic-index contract and continuous closest-approach oracle
are recorded in [AFC-12 R1](AFC-12-R1/README.md). Its bounded
allocation and zero omitted synthetic conflicts do not establish a supported
aircraft count or replace flight qualification.

The [static trajectory checker](AFC-12-R2/README.md) passes 40 geometric checks, including the real field, sparse-index/full-scan agreement and bounded maximum workload. It remains a reusable helper pending controller/context binding; it does not qualify maneuver containment.

The [predictor binding probe](AFC-04-R5/README.md) passes
13 research checks: the same nominal path clears an off-path obstacle but its swept
segment hits a wall between otherwise clear sample endpoints. The current traffic
predictor still scores that route positively. This exposes the missing static
constraint using synthetic inputs; zero path-error allowance establishes no
tracking bound, and runtime commands are unchanged.

The [offline checkpoint and decision-replay proof](AFC-22-R1/README.md)
passes 79 post-migration checks, including exact physical/controller continuation,
nondefault avoidance latch restore, source mismatch and rechecksummed log tampering.
The [promoted-controller rerun](AFC-22-R1/pilot3842-20261021/README.md)
also passes all 79 checks with the current pilot and merged solver profile.
It is a research harness; the live application still has no fleet restore UI or
shared-world incident journal.

## Reproduction

Use the [checked test routes](../../tools/shared.md#one-godot-script) for these focused groups:
`test_companions_config.gd`, `test_companions_session.gd`,
`test_companions_pilot.gd`, `test_companions_manager.gd`,
`test_companions_encounters.gd`, `test_companions_clearance.gd`, `test_companions_traffic_index.gd`, `test_companions_trajectory.gd`,
`test_companions_profiles.gd`, `test_companions_airspace.gd`, `test_companions_lifecycle.gd`,
`test_companions_record.gd`, `test_companions_dialog.gd`, `test_companions_draft_refresh.gd`,
`test_companions_presentation.gd`, `test_companions_layout.gd`,
and `test_companions_shell.gd`.
The long qualification matrix lives outside the regular unit suite in
`research/ai-companions/pilot_probe.gd`. The same directory contains a two-minute
production manager check with full scenery collision, complete callback cost
measurements, native render probes, and `encounter_probe.gd` for bounded moving
traffic and recorded two-threat flights. See the evidence reports for invocations
and the distinction between failed flight gates and successful log replay.
