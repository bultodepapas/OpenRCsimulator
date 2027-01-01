# AFC-02-R6: seeds, behavior identity and flight status

The 2026-12-11 [ray-tracing integration renewal](2026-12-11-ray-tracing-behavior-renewal.json)
updates the Main and AppRoot behavior-source pins; the other fourteen declared
inputs retain their accepted hashes. Ordinary ray tracing remains unavailable
pending VQ-RT-S3. Eight checked companion suites passed in an isolated project,
including normal Home-to-Fly admission. The three-companion, 28,800-tick Club/calm
[production report](2026-12-11-ray-tracing-production.json) is byte-identical to
the accepted 2026-12-10 result. The solver pin is unchanged by this renewal.
This is Linux headless reference-backend software evidence, not rendering,
physical validation or native-package qualification.

The 2026-11-15 Temporal camera-cut [behavior renewal](../AFC-02/rebinds/2026-11-15-temporal-cut-behavior.json)
updates only the Main source pin. All 19 checked runs passed on the official Godot
4.8 beta 2 engine, including stale-source refusal, the behavior mutations and a
strict Home-to-Fly, three-pilot, pause and restart path. The 198-source solver
identity is unchanged. The restore check passed but reported two leaked ObjectDB
instances, as in the earlier official run; those objects remain uncharacterized.
An earlier attempt's editor-import isolation was unqualified, with no confirmed
normal-profile writes; the qualifying run used a separate route and restored its
temporary project settings. This is bounded headless software evidence, not
qualification of the custom MetalFX engine, physical behavior or performance.

The 2026-11-14 controller/session source renewal retains the same narrow scope:
[nine identical replay tapes](../AFC-02/rebinds/2026-11-14-880c90f7-to-a81c2b2d.json)
and [checked behavior/admission evidence](../AFC-02/rebinds/2026-11-14-controller-routing-behavior.json),
including normal Home-to-Fly admission without the solver-test override. These are
headless software checks, not physical or target-hardware performance qualification.

The 2026-11-11 source renewal preserves this narrow profile: the
[nine-tape solver rebind](../AFC-02/rebinds/2026-11-11-e9ea5138-to-5510ec6a.json)
and [bounded behavior/admission checks](../AFC-02/rebinds/2026-11-11-0ab4d1e3-to-60b34346-behavior.json)
record the changed identities and Windows headless evidence. They do not establish
physical validation or target-hardware performance.

The 2026-11-09 reverse-flow solver change and subsequent Main/collision-source
identities were rebound using the [nine-tape solver receipt](../AFC-02/rebinds/2026-11-09-b0a074e4-to-a4ee8de9.json)
and [bounded behavior and admission evidence](../AFC-02/rebinds/2026-11-09-b0a074e4-to-a4ee8de9-behavior.json).
The evidence includes a Home-to-Fly check and a production quick flight with three
companions, both without the test-only solver override. These checks preserve the
existing narrow profile; they do not establish physical validation.

2026-11-09, Windows x86_64, official Godot `4.8.beta2.official.cafc17a19`,
headless GDScript reference. This audit follow-up covers AFC-02 seed/admission,
AFC-05-R2 status and AFC-00-R6 Manager timing. The prior
[controller qualification](../AFC-04-R9/README.md),
[engine/aircraft qualification](../AFC-02-R5/README.md) and
[accepted-input/transition repair](../AFC-03-R2/README.md) retain their own evidence.
No aircraft data, physics law, golden flight, population or activity limit changed.

The allocator hashes a versioned turbulence domain, player/traffic seeds, stable
actor ID and retry nonce to uint32. Each fixed launch reserves the player's seed
and actual engine initial RNG state, then earlier allocations, with at most 64
attempts per actor. Traffic phase/direction still receives the original traffic
seed. Extending the ordered roster preserves earlier allocations, but live roster
changes and fleet restore are not implemented. Capture admission metadata retains
the canonical record and separate weather-active flags; each ORFL retains its
actual weather seed and complete OU checkpoint. RNG-state provenance is hex to
avoid JSON float64 rounding. Integral JSON numbers are validated against the
canonical roster; altered actors, seeds, nonces or keys refuse.

Zero is an ordinary valid engine seed. The allocator checks the actual mapping;
it does not invent a zero-seed alias. V1 calm weather is preserved without adding
turbulence, and a v2 zero-RMS profile reports inactive turbulence. Unique seeds
and initial states prevent identical starting realizations for the admitted
roster, not statistical independence of PCG streams.

Aircraft profile v2 binds `openrc-ai-behavior-manifest v1`, a closed set of sixteen
source paths with UTF-8/LF SHA-256 identities. Strict bounded JSON rejects duplicate
keys. The bytes parsed and hashed are the same buffer. Missing/extra/changed files
refuse before roster replacement. The set includes Main/AppRoot, admission,
manager/agent, configuration, airspace/static prediction, observation, pilot/base,
seed allocator, field/lake loaders, collision helpers and strict parser. Existing
engine, raw pilot/base, normalized solver and aircraft/field-data gates remain.
Manifest normalization does not relax the legacy raw controller gates. A full
listed mixed-purpose file is conservative; unlisted cosmetics and presentation
setting values are outside this manifest. This is a declared set, not complete
semantic closure, in-memory tamper detection or a security boundary. On-disk
sources must remain stable during the running process. Packaged source availability
remains a separate gate.

Main retains a detached accepted launch configuration, including accepted Off.
Status reports requested/admitted/pending counts and configurations separately
from actual active/airborne actors. Count, seed and Off changes wait for restart;
volume and labels apply immediately. Remove keeps preferences. Dirty drafts survive
status refresh, Cancel discards them, and failed saves roll back the setting
transaction. CLI Off/count zero remains zero on presentation-only Apply. Companion
status strings have translations in all eight non-English catalogs.

`last_tick_usec` sums separately measured matching Manager before/after callbacks;
the player solver gap is excluded. Reset, rejection and removal discard pending
samples; accepted postcommit faults retain the accepted timing pair. Successful
replacement/removal clears old-roster diagnostics. Opt-in phases are exclusive
prepare, advance, world publication and residual after-step overhead; render
presentation is separate. Prepare includes prediction/control; advance includes
synchronous AI recorder observers. Player recording and other callbacks outside
Manager are excluded. Detailed-off status omits unavailable phase buckets.
Wall-clock values never feed deterministic decisions. Separate prediction,
control and recorder attribution and a complete fresh 1080p hardware baseline
remain open.

The new seed/timing regression passes 83 checks, including zero/wrap cases,
forced collisions and exhaustion, JSON round trips and fractional refusal,
240 actual OU transitions, v1/zero-RMS preservation, detached persisted metadata,
three-agent byte parity with detailed timing/capture enabled, and a real earlier
postcommit fault observer. The existing Manager and recording suites pass
53 and 157 checks. Exact replay is numerical solver replay, not controller
decision replay or physical validation.

[Verification](verification.json) indexes checked reports, source identities,
mutation controls and retained tapes. [Behavior inventory](behavior-inventory.json)
checks all sixteen normalized pins. Compared with the prior R2 195-path receipt,
only Agent, Manager, FleetRecord, profile loader and Main differ; physics,
simulation, aircraft and field inputs match byte for byte. Main includes concurrent
economy presentation work; this is qualification of the recorded working tree,
not a claim that its inputs all belong to one commit.

| Check | Result |
| --- | --- |
| Seed/timing regression with final v2 admission | 83 checks, zero failures |
| Strict profiles / behavior manifest | 52 / 39 checks, zero failures |
| Final v2 Manager / capture consumers | 53 / 156 checks, zero failures |
| Observation / lifecycle | 21 / 653 checks, zero failures; 50 headless and 10 visual/audio rebuild cycles |
| Nine-locale dialog / strict draft / AppRoot shell | 42 / 60 / 65 checks, zero failures |
| Two-minute 1–3 calm/gentle matrix and two calm repeats | 156 checks, zero failures |
| Sixty-second gentle encounter survey | Six nominal cases pass the 30 m gate; constructed conflict fails |
| Retained baseline and candidate exact replay | Six complete replays, `solver_changed=false` |

The [matrix](matrix/scenario_metrics.csv) retains all six 28,800-tick scenarios,
[one-second samples](matrix/flight_samples_1hz.csv) and
[resolved allocations](matrix/seed_allocations.json). Minimum AGL is 34.321804 m,
maximum radial error 3.904957 m, minimum player separation 122.324777 m and minimum
fleet separation 118.771338 m. Both three-aircraft calm repeats complete with
byte-identical sampled state and commands. Calm behavior is preserved; the new
gentle seeds intentionally change the turbulence realizations and resulting
trajectories. These values are observations, not expanded admission gates.

All six nominal [gentle encounters](encounters/gentle.json) finish 14,400 ticks
without crash, refusal or fault; minimum player separation is 43.384803 m.
The repeat matches exactly. The constructed two-threat initial conflict remains
a failing survey case at 29.0 m player / 8.343604 m peer separation. Consequently
the report's all-cases separation flag is false. It is not an admitted production
spawn. Seed changes do not uniformly improve separation. The compressed
[trajectory CSV](encounters/trajectory.csv.gz) retains the actual sampled paths.

Six compressed [tapes](tapes/) preserve the pre-change calm companion, the new
calm companion, and a new gentle player/three-companion capture. All replay
exactly: the calm logs have 261 rows and each gentle log 241. The
[calm comparison](replays/calm-comparison.json) has no divergent row; its CSVs also
match byte for byte. Replays validate every recorded numeric sample on the same
solver, not just these rounded CSVs. The final 83-check suite adds JSON and
diagnostic assertions to the earlier 74-check run that produced the retained
gentle capture; runtime flight inputs are identical.

[Normal app admission](production-admission.json), without overrides, observes
three airborne companions with traffic seed zero through tick 3,213, profile
identity v2 and the recorded manifest hash. The
[timing sample](production-timing.json) records separate owned callback phases
after another 24 manually stepped ticks. A nonzero-tick capture request correctly
refuses the launch-only capture contract. Remove leaves zero active actors and
the three-aircraft request intact; [shutdown](production-stop.json) is unforced,
with no crash or leaked objects. Launcher exit code is unavailable. These headless
values are not hardware performance qualification.

UI checks assert a 1920×1080 logical viewport in all nine languages; they are
headless layout checks, not rendered hardware evidence. Strict draft admission
uses no solver override. The shell suite retains its existing test-only solver
override, while behavior-manifest enforcement remains active. The broader
[language gate](checks/unrelated-language-failure.json) still fails fourteen
checks for unrelated missing economy translations; none of the four new
companion messages is in that failure list. Required full CI and packaged
qualification are not replaced by these focused checks.

Reproduction uses the [checked runner](../../../../tools/godot/README.md),
`test_companions_seeds_timing.gd`, `test_companions_behavior_manifest.gd`,
`research/ai-companions/pilot_probe.gd` and the gentle encounter probe. Exact
arguments are retained in each checked report. Decompress each ORFL into a new
ignored directory and follow the existing [flight-log workflow](../../../FLIGHT-LOGGING.md).
This work does not qualify arbitrary-player avoidance, static containment,
additional aircraft, runway activities, live fleet restore or higher populations.

### 2026-11-23 release renewal

The v0.3.4 candidate renews the AppRoot and scenery collision source hashes after
lightweight graphics setup and the Club entrance geometry change. The solver
and companion controller source match the accepted baseline. On Linux with
pinned Godot 4.8 beta2, the production probe ran three companions for 28,800
ticks in calm weather. Both reports give the same minimum ground clearance of
34.57 m and complete without a crash or fault. The [qualification receipt](2026-11-23-v034-behavior-renewal.json)
records the two source pins, report hash and focused admission, shell, scenery
and livery checks. The probe compares the reported scenario outcomes.

### 2026-11-25 FPV tree renewal

Commit `3cd6efa05` (FPV frame obstacle contact and tree profiles) changed the AppRoot and
scenery collision sources without renewing their pins, so every companion profile refused
to load. On Linux with pinned Godot 4.8 beta2, the production probe on the last qualified
tree (`0b4a3998b`) and on `065e21263` with the renewed pins produced byte-identical reports
(28,800 ticks, three companions, 34.57 m minimum clearance, the same report hash as the
2026-11-23 renewal). Twelve focused companion, scenery, paint and livery suites passed. The
[qualification receipt](2026-11-25-fpv-behavior-renewal.json) records the pins, report hash
and suite results. This is bounded headless software evidence.

### 2026-11-28 sound preparation renewal

Fixed-wing loading diagnostics and recorded field ambience changed two
qualified source files, `app_root.gd` and `main.gd`. After renewing their
pins, eight checked companion suites passed. The 28,800-tick Club field
production probe with three companions reproduced the November 25 report
byte for byte, with 34.57 m minimum ground clearance and no crash or fault.
The [receipt](2026-11-28-audio-behavior-renewal.json) identifies the checked
source and headless Linux evidence.

### 2026-12-04 Kyoto landscape renewal

The Kyoto Pontocho landscape work changed three qualified sources, `app_root.gd`,
`main.gd` and `scenery/collision_world.gd`; the other 13 pins are unchanged. After
the [nine-tape solver rebind](../AFC-02/rebinds/2026-12-04-927ce8f8-to-2097ffd1.json)
and renewing the three pins, eight checked companion suites passed. The 28,800-tick
Club field production probe with three companions reproduced the November 25 report
byte for byte, with 34.57 m minimum ground clearance and no crash or fault. The
[receipt](2026-12-04-kyoto-behavior-renewal.json) records the causes, pins and
headless Windows evidence. The probe refuses stale pins, so it ran with the renewed
pins applied.

### 2026-12-10 shell input (V04) renewal

The [optimization review](../../optimization-roi-review-2026-12-04.md) row 5 patch V04 changed `app_root.gd`. The patch is ported from draft PR #22. Shell input now replaces a controller action identity only when it changes. The other 15 pins are unchanged.

Two earlier steps came first. A [nine-tape solver rebind](../AFC-02/rebinds/2026-12-10-2097ffd1-to-b8b007bb.json) renewed the pin left stale by the RCV-41-R1 ground-session change. That rebind found all tapes identical.

After both pins were renewed, the following passed on the official Linux Godot headless build:

- the eight companion suites;
- nine controller-boundary suites;
- the 28,800-tick Club production probe, which reproduced the Windows report of December 4 byte for byte.

The [receipt](2026-12-10-v04-behavior-renewal.json) records the pins, log hashes and the shell input timing. A radio motion event went from 660–699 to 536–575 µs on a debug build.

### 2026-12-10 optimization row 5 renewal

The remaining patches of [optimization review](../../optimization-roi-review-2026-12-04.md) row 5 changed two companion inputs:

- T11 changed the qualified `main.gd` source, by registering the read-only camera clearance adapter for fly-by placement.
- U03 changed the solver directories, by reading the Nitro service state once per query.

The renewal had two parts:

- A [nine-tape solver rebind](../AFC-02/rebinds/2026-12-10-b8b007bb-to-2e4e4a70.json), in which all tapes were identical.
- New pins for `main.gd` and for the profile's manifest.

After that, the eight checked companion suites passed on the official Linux Godot headless build. The 28,800-tick Club production probe reproduced the earlier report byte for byte. The [receipt](2026-12-10-row5-behavior-renewal.json) records the pins and the log hashes.

### 2026-12-10 optimization row 8 renewal

[Optimization review](../../optimization-roi-review-2026-12-04.md) row 8 changed `app_root.gd`. A staged launch that is cancelled while waiting for Home scene preparation no longer builds a candidate flight. An early cancel also queues again the Home rebuild that the launch had set aside. Only the `app_root.gd` pin and the profile's manifest pin were renewed; the solver identity is unchanged.

On the official Linux Godot headless build, the eight companion suites and seven loading and Home suites passed. The 28,800-tick Club production probe reproduced the qualified report byte for byte. The [receipt](2026-12-10-row8-behavior-renewal.json) records the pins and log hashes.

### December 12 multicore baseline

The nine source-qualified fixed-wing tapes reproduced the same 2,881 CSV rows apiece after the ground-vehicle solver source changed. All 16 behavior sources were checked against the candidate. Main and AppRoot required new pins. Eight companion suites passed, including Home launch, pause, roster removal and restart with the production solver check enabled. A direct westbound approach with the native player and three reference companions also advanced successfully. The 28,800-tick Club report matched the previous receipt byte for byte. [Behavior checks and limits](2026-12-12-multicore-behavior-renewal.json) · [Paired solver replays](../AFC-02/rebinds/2026-12-12-8157b7f1-to-030cca40.json)

The later Main presentation change required renewing the Main and manifest hashes for the serial default. Normal Home launch admitted companions on the committed source. The three-companion Club flight reproduced every field of the qualified 28,800-tick report. [Admission checks and production flight](2026-12-12-planning-default-renewal.json)

### December 13 flight and Home renewal

The previous Main pin refused Home flights with companions. With the renewed Main and AppRoot pins, Home launch, restart and checkpoint restore passed with production admission enabled. The three-companion Club probe reproduced every field of the qualified 28,800-tick report. [Source identities, refusal checks and flight evidence](2026-12-13-round4-behavior-renewal.json)

### December 13 audit flight-shell renewal

All nine retained tapes produced 2,881 identical CSV rows apiece when replayed against the previous and current solvers. The renewed Main and AppRoot pins admitted the saved roster for Home flights. Both landing lessons kept the saved roster out of the lesson and preserved the pilot's preferences. [Paired solver replays](../AFC-02/rebinds/2026-12-13-5d690127-to-5d4146e0.json)

The Club flight with three companions reproduced the qualified 28,800-tick report byte for byte. A direct westbound approach advanced the native player and all three reference companions for 48 ticks. [Admission checks and flight evidence](2026-12-13-audit-flight-shell-renewal.json)

### Round 2 controller recovery and flight audio

The nine paired replays each reproduced 2,881 CSV rows. After renewing the shell and solver pins, the strict Home launch and restore checks passed and the three-companion Club flight reproduced the qualified 28,800-tick report. [Checks and production flight](2026-12-13-round2-control-recovery-renewal.json)

### December 13 flight audio shutdown

The three-companion Club flight reproduced the qualified 28,800-tick report. All three pilots were airborne before the window close request, and the audio mixer released the captured playbacks before the shutdown deadline. [Paired solver replays](../AFC-02/rebinds/2026-12-13-3c408a74-to-48f390ba.json) · [Admission and shutdown checks](2026-12-13-quit-audio-combined-renewal.json)

### December 13 Normal wind

A fresh Home flight started the native player and three companion pilots with Normal wind. The three-pilot Club circuit cleared 28,800 ticks in both Normal and Calm. Minimum terrain clearance was 34.46 m in Normal and 34.57 m in Calm. The Calm report matched the previous qualification byte for byte. [Admission and wind checks](2026-12-13-normal-wind-renewal.json)

The Club shell with ambient fireflies and quality-dependent balloon detail also admitted the Normal roster through Home and resolved the direct weather option. [Shell admission checks](2026-12-13-ambient-shell-admission.json)

The Club admitted three companions with either pit trolley load. With scenery seed 1 the three aircraft flew 28,800 ticks with 34.57 m minimum terrain clearance. All nine paired tapes matched. [Club admission and circuit](2026-12-13-club-pits-renewal.json) · [Paired solver replays](../AFC-02/rebinds/2026-12-13-48f390ba-to-f0f6b9d2.json)

### December 13 predictive Home loading

The Home scheduler and flight presentation changes required new AppRoot and Main hashes. Ten companion suites passed on the earlier and renewed trees on Apple M1. Home launch, restart and restore used production solver admission. The previous Linux collision identity did not match this Mac. Both Mac trees produced byte-identical static airspace reports with scenery seed 1. Using that identity, three companions completed 28,800 ticks at Club with 34.57 m minimum ground clearance. [Source hashes, paired checks and circuit](2026-12-13-home-stream-renewal.json)

### December 16 Club admission

The [R4-01 retest](../../../../external%20Audits/OPENRC-CONSOLIDATED-RETEST-2026-12-13.md) reproduced the Home launch refusal with one and three companions. Only AppRoot had drifted on this tree. After renewing its hash and the profile reference, both rosters flew through staged loading. Separate edits to AppRoot and Main still triggered refusal. The headless M1 circuit report matched the December 13 Mac report byte for byte. [Admission, restore, replay and circuit evidence](2026-12-16-club-admission.json)

### 2026-12-17 explorer UI renewal

Four commits after the December 16 renewal changed two pinned sources:

- `app_root.gd` gained the Variants picker and the Explore This Model screen. Multirotor launches now carry the Home paint and finish their staged preparation, and stock paints follow `VehicleRoster.uses_stock_paints`.
- `main.gd` reads the smoke request through `_profile_smoke_request()` and gives the stock Big Gasser a throttle-linked smoke pump.

None of these paths launches or steers a fixed-wing companion. The other fourteen pins are unchanged.

The renewal ran on the Windows workstation together with the [December 17 source requalification](../AFC-02-R5/source-requalification-2026-12-17/README.md), so both trees carry the requalified solver and aircraft identities. One tree kept the December 16 `app_root.gd` and `main.gd`; the other had the renewed sources and pins. Both gave the same results:

- behavior manifest: 39 checks, 0 failed;
- profiles: 95 checks, 0 failed;
- strict Home launch and strict restore (36 checks), without the editor solver override: passed;
- three-companion, 28,800-tick Club circuit: the reports match byte for byte (`a4245a27…`).

Before renewal, both pins refused. After it, appending a comment to either file causes a refusal again. [Sources, checks and reports](2026-12-17-explorer-behavior-renewal.json)

### 2026-12-18 candidate comparison renewal

Commit `15be00164` changed `main.gd` only: the `--experimental-aircraft-data` check now compares a candidate's reference data as numbers within a relative 1e-15 (`_same_data_up_to_float_roundtrip`). That command-line path does not admit or steer companions. The other fifteen pins are unchanged.

It ran on the Windows workstation at `213bcce55`, after the [solver re-bind](../AFC-02/rebinds/2026-12-17-e7f7efed-to-6dd4cf98.json). With the `main.gd` of `2fa6a7ff7` and with the current file, results were the same:

- behavior manifest: 39 checks, 0 failed;
- profiles: 95 checks, 0 failed;
- strict Home launch and strict restore (36 checks), without the editor solver override: passed;
- three-companion, 28,800-tick Club circuit: the reports match byte for byte (`a4245a27…`, the same report as on December 17).

Before renewal, the pin refused. After it, appending a comment to `main.gd` or `app_root.gd` causes a refusal again. [Sources, checks and reports](2026-12-18-candidate-compare-behavior-renewal.json)

### 2026-12-21 keyboard and shell renewal

FWU-60 renewed Main and AppRoot against `6e3dff5e1`. Main now selects
`Keyboard.read_airplane` for the player. Its input changes the commands
a companion observes. AppRoot changes include Home preparation, vehicle
selection, display and Pause handling. The other fourteen behavior pins,
controller and solver qualification are unchanged.

On Primis, compare the previous pinned pair from `8e6ef2293` and the new
pair on the same solver. Both passed the manifest (39), profiles (95),
strict restore (36) and strict shell checks. The shell driver now opens
**More options** before selecting **Flight companions** when the row is
hidden. A separate comment in either renewed file restored refusal.

The [keyboard encounter](../../../../research/ai-companions/keyboard_encounter.gd)
uses Main's player session and injects right, left and release for 12 ticks
each. At 240 Hz, the previous roll commands ended each interval at +0.20,
0 and 0. The new reader produced +0.10, −0.07 and 0. Both runs delivered
nine player samples to the companion and engaged avoidance. The 150 ms
window ends before closest approach. It cannot establish safe separation
or attribute the decision to the roll change. The new reader also passed
with a native player and a reference companion. The traffic lifecycle
suite passed 40 checks and the ordinary shell suite passed with the
library installed.

The separate [Club circuit](../../../../research/ai-companions/production_probe.gd)
constructs the session directly with player input disabled. Three companions
completed 28,800 ticks on both sides. The reports matched byte for byte.
This comparison covers the manager and admitted circuit only.
[Inputs, reproduction and results](2026-12-21-keyboard-renewal.json)

### 2026-12-27 multiplayer shell renewal

MP-PUB-02b adds an optional Club launcher to AppRoot. An ordinary launch
leaves its factory unset. The earlier behavior pins already differed from
Main and AppRoot. Changes since the pinned pair include fireworks, controller
actions, accident handling and telemetry. The [solver rebind](../AFC-02/rebinds/2026-12-27-449c7cce-to-5322521a.json)
covers the two electric Stik data hashes in the macOS admission table.
Each of the nine retained tapes reproduced all 2,881 rows.

On the rebound solver, both the previous pair and the candidate passed the
manifest, profile, strict shell and strict restore checks. The three-companion
Club reports matched byte for byte after 28,800 ticks. Changing either
renewed file alone still refused admission. The other fourteen behavior
pins are unchanged. See the [inputs and checks](2026-12-27-multiplayer-renewal.json)
and [online to offline handoff](../../multiplayer-2026-12-27.md#online-from-home).

### 2026-12-27 telemetry shell renewal

[TELEM-29](../../../plans/telemetry.md#telem-29) reads graphics settings in
AppRoot after consent. The tested AppRoot and Main also include changes to
glider activity, controller guards and firework skins. The solver and the
other fourteen behavior pins are unchanged.

Both source pairs passed manifest, profile, strict shell and strict restore
checks. Admission refused the stale pair and each independent source mutation.
The renewed three-companion Club report matched the previous report byte for
byte over 28,800 ticks. This separate check constructs the manager directly
and skips AppRoot and Main. See the [inputs and results](2026-12-27-telemetry-shell-renewal.json).

### 2026-12-30 vehicle audit renewal

Main and AppRoot changed only in texts and refusals: translated error messages,
the list of vehicle ids after an unknown `--vehicle`, English for the direct
Heron launch, and a plain message when a runway start is refused. The renewal
ran with the [source requalification](../AFC-02-R5/source-requalification-2026-12-30/README.md),
which holds the solver change, the suites, the strict shell and restore checks
and the three-companion Club circuit. The other fourteen behavior pins are
unchanged.

AppRoot was renewed once more when the VR edition joined. It now refuses the VR
launch in the normal Windows package, keeps the VR setup menu on OpenGL, and
gives that menu no update or telemetry channel. None of it touches a companion.
The manifest, profile, strict shell and strict restore checks passed again.

## 2027-01-01 automatic qualification

CI refused the Main, AppRoot and solver fingerprints on `da6f1ef86`. The
[paired solver report](../AFC-02/rebinds/2027-01-01-f30b86a7-to-532531e4.json)
covers changes to the fixed-wing and helicopter session scripts since
`99338d80c`. The local replay checkout at `dea0572e7` and the accepted
`da6f1ef86` have identical app trees (`029a48741`). Their only difference
was documentation. All nine pairs of 2,881-row CSVs matched byte for byte.
The new solver digest starts with `532531e4`.

The behavior renewal covers the committed Main and AppRoot at that app tree
and the new loader for [automatic qualification](../../../../tools/companions/README.md#automatic-qualification).
The other thirteen behavior pins are unchanged. Checked headless runs in an
isolated Linux project used official Godot `4.8.beta2.official.cafc17a19`,
the GDScript reference and existing assets and import cache. The manifest
(40 checks), profile (95), manager (53), restore (36) and Home shell tests
passed, including launch with one and three companions and captured restart.
These results cover the specified software paths and retained tapes only.
Native packages, physical realism and pilot acceptance remain separate checks.

A separate disposable copy added a comment to Main and to the fixed-wing
session. Automatic qualification compared all nine tapes, passed the five
checked scripts and required the nine-check stale-source refusal. A fresh
consumer accepted the same result and passed the profile checks. Editing Main
again caused that consumer to reject the handoff. A small project using the
three desktop presets produced Linux, Windows and macOS resource packs with
the expected binding digest when mounted from an empty project. This smoke
test covers the export filters only.
