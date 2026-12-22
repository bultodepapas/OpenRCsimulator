# OpenRC GOD TEST

Automate normal startup, Home selection, fixed-wing, helicopter, drone and
airship flights, RC car drives, and Home return. The [implementation plan](../../docs/plans/god-test.md) owns remaining
work, step status and evidence. The pilot is experimental; a completed command is
not physical validation or a qualified hardware result.

For the repeatable **Ugly Stik → Avanti jet → Corsair** runway circuit and menu
campaign on MacBook, Linux GPU and Windows, use the
[three-aircraft performance tour](PERFORMANCE_TOUR.md). It integrates the existing
continuous stutter watcher, CPU/RSS sampler, per-device GPU observations and a
verified suite report. The same guide owns hardware prerequisites and limits.

The owner's [planned scenic/crash revision, GOD-12-R2](../../docs/plans/god-test.md#4a-planned-scenic-and-crash-tour)
adds low flight after runway takeoff, one/two same-flight circuits, a horizontal
roll, intentional impact/aftermath and settings-preserving menu browsing.
It is not yet implemented; the current CLI and its evidence remain V1.

The [independent audit](../../docs/research/god-test/2026-11-20-plan-audit.md) also
records existing execution and reporting gaps. Read the tour guide's
[managed-host route](PERFORMANCE_TOUR.md#managed-host-admission) and
[verification limits](PERFORMANCE_TOUR.md#current-verification-limits). The
[measurement follow-up](../../docs/research/god-test/2026-11-21-measurement-hardening.md)
now enforces requested rendering evidence, but exit zero still does not mean
performance targets or target hardware passed; the comparator remains exploratory.

## Commands

In Codex, invoke `$openrc-godtest`. In Claude Code, invoke `/openrc-godtest`. Both use the [same workflow](../../.agents/skills/openrc-godtest/SKILL.md) for campaigns and retained reports.

Add the checkout's `tools/godtest` directory to your shell's PATH to use
`godtest` from any directory. The launcher locates the checkout itself.
It uses Python 3 (`py -3` or `python` on Windows, `python3` on Linux/macOS).
Set `OPENRC_PYTHON` to an interpreter path to use a specific installation.

For example, from the checkout root, add the launcher to the current terminal:

```powershell
$env:Path = "$(Resolve-Path tools/godtest);$env:Path"
```

```sh
export PATH="$PWD/tools/godtest:$PATH"
```

```sh
godtest list --brief
godtest run stik-club --dry-run
godtest run stik-club
godtest run stik-club --captures
godtest run stik-club --camera fpv
godtest campaign stik-club bisonte-ramp blimp-turn
godtest run bisonte-ramp-full
godtest graphics-standard --dry-run
godtest graphics-standard
godtest quick --dry-run
godtest quick --headless
godtest run helicopter-hover
godtest run drone-hover --sample-s 8
godtest list --family car --brief
godtest run big-gasser-pass --headless
godtest run soak --vehicle big-gasser-123 --paint diamond_gp123 --camera chase --sample-s 30
godtest campaign porter-pass mustang-pass bisonte-drive nitro-drive blimp-cruise
godtest run bisonte-drive --sample-s 6
godtest campaign bisonte-drive nitro-drive sendero-drive --start track --headless
godtest run blimp-cruise --camera pilot
godtest report --brief /path/to/retained-run-or-suite
godtest report --latest --brief
godtest runs
godtest clean --dry-run
godtest fps --latest
godtest fps /path/to/retained-run-or-suite --out /fresh/directory
```

For a fixed-wing flight, `run --paint` selects a stock VehiclePaint ID in Home before the preview dwell.
The isolated profile pins the startup Ugly Stik to its factory paint and the selected aircraft to the requested paint.
When the Stik itself is selected the requested paint wins. This keeps a random parked livery from changing flight
texture memory between runs. Home also starts with the default sky so the requested preset inherits
consistent cloud motion. See `identity.profile_overrides` for the paint favorites and startup sky policy.
The driver checks the loaded model and records `identity.flight_aircraft.paint` in `runtime.json`.
A missing or substituted paint invalidates the measurement. The soak pilot finishes the circuit after the minimum sample time.

On success the driver seals the measurements, drains Home preparation and retires active audio before
publishing `runtime.json`. Check `identity.preview_retirement` for outstanding Home jobs and
`identity.audio_retirement` for pending playbacks or a timeout.
The supervisor still owns process exit. A complete mixer drain alone cannot rule out other leaks.
To isolate speculative Home previews, repeat the same command with `OPENRC_HOME_PREVIEW_STREAM=off`
in the launcher environment. Keep the control separate from normal startup and memory measurements.

**Big Gasser 123 is experimental.** `big-gasser-pass` selects the aircraft in Home, loads an airborne start, flies the recovery phase and returns Home. Use `run smoke --vehicle big-gasser-123` for a pause and resume check. The stock Stik maneuver and landing profiles remain restricted. See [flight controls and limitations](../../docs/research/big-gasser/2026-12-16-flight.md).

Every completed case prints a one-screen summary and writes it as `summary.json`:
result and verdict fields, the root cause (the earliest decisive failure: supervisor
fault, engine crash, driver fault, first failed phase, first engine error, first
reducer issue) with where to look next, backend and renderer, a phase table
(wall seconds, simulation/wall ratio, frame percentiles, FPS, 1% low, frames over
33 ms), the slowest frames with their phase, loading times against targets, static
memory growth with per-Home-visit values, engine error and warning counts with the
first records, the state snapshot at the first failure, and deduplicated issues.
Cases print `RESULT   PASS | NOT_QUALIFIED | FAIL` and `summary.json` carries the
same `verdict`. `NOT_QUALIFIED` is valid, complete, rendered data whose only shortfall is
required hardware monitoring (for example GPU utilization sampling unavailable or
partial on a shared host); it still exits 1. A suite brief prints `STOPPED` when
a display loss ended it early. A display-server loss shows
`CAUSE    [infrastructure] display server lost: …`. A suite brief starts with
`SUITE PASS|NOT_QUALIFIED|FAIL` (`verdict=pass|not_qualified|fail` for a tour), and a
monitoring issue shared by every case appears once as `MONITOR  (all cases) …`.
`report --brief` prints the same screen for a retained run or suite; `--json`
prints the structured summary; `report` without flags keeps the short verdict JSON.
`report` never rewrites retained `report.json`, `report.html` or `summary.json`
unless `--rebuild` is given. `runs` lists the newest runs and suites under the
output root with their recorded verdicts and root causes; `report --latest`
summarizes the newest one.

For shared graphics changes, `graphics-standard` runs the Ugly Stik and Avanti through a
runway circuit with native physics, then flies an eight-second FPV drone hover and
an eight-second airship cruise. The circuits use the classic sky and the other two
activities use clear skies. All four use seed 1253 and the automatic graphics
profile with Medium scene detail and 100% scale explicitly selected. They
request 1920 × 1080, unlimited FPS, VSync off, and frame and hardware sampling.
The default uses borderless on a 1080p desktop. On a larger desktop, run
`godtest graphics-standard --window-mode windowed` to fit a 1080p window.
The report flags a viewport that misses the requested size. Compare corresponding
phases on the same device and record the effective backend and display settings.
Use `--repeats` for additional passes.

`quick` flies the Stik smoke scenario, the X-Cell .60 trainer and the ION R5 quad.
Each rotor flight starts on its Club Field pad, arms, climbs and holds position
for five simulation seconds by default before returning Home. The helicopter
continues through its staged launch menu, spools up under its governor and
targets 1.2 m above terrain. The drone's rendered loading phase includes a
drawn interval on its Ready screen before it continues and targets 1.5 m in FPV view. Both pilots
sample the accepted state at 60 Hz. The hover window requires altitude within
0.6 m of target, horizontal drift within 3 m of the start and speed at or below
1.5 m/s throughout. Phase records retain the observed bounds and ticks.
Use `--sample-s` to change the hold, `--phase rotor_takeoff` to stop after
takeoff, or `--camera pilot` for an external drone view. These profiles use
calm daytime conditions. The legacy `fleet` and `all` campaigns keep their rosters.

`campaign` runs the named scenarios in the order given and shares the prepared
project across cases. Use `--dry-run` to inspect all cases before launch,
`--repeats` to repeat the sequence, and `--out` for a fresh results directory.
Options on a campaign apply to every case. `list --family` accepts `plane`,
`helicopter`, `drone`, `car` and `airship`. Use `run --vehicle` (also
`--aircraft`) for a compatible model override.

| Scenario | Activity |
| --- | --- |
| `stik-club` | Take off from the runway, turn right, cross the pavilion westbound and stabilize for six seconds. |
| `bisonte-ramp` | Approach the tabletop at 4.55 m/s, release throttle on separation, settle, turn into the eastern hairpin and brake. |
| `bisonte-ramp-full` | Stress the same approach with full throttle until separation. Inspect final damage even on a completed run. |
| `blimp-turn` | Fly east, make a broad right turn, ease throttle on the westbound return and finish close to the pilot. |
| `porter-pass`, `mustang-pass` | Start the Twin Porter or P-51D airborne, stabilize on the initial heading and return Home. |
| `bisonte-drive`, `nitro-drive`, `sendero-drive` | Drive straight and hold a supported stop. Bisonte MT8 and Sendero 318 start on the dirt circuit. Monster Car 2 starts on the runway. All three accept `--start track` or `--start runway`. |
| `blimp-cruise` | Release the 5 m blimp airborne at Club Field and cruise forward with at least 1 m terrain clearance. |

The new maneuvers require calm Club Field and the selected stock vehicle and start. The Stik
turns back after reaching 110 m east of the pavilion. The pilot checks a 220 m horizontal
radius from the pilot station, a 30–60 m crossing height and a 60 s simulation deadline.
The report checks the pilot gates against `trajectory.csv` and plots the sampled path north up.

By default the rendered Stik sequence switches between pilot, chase, FPV, a fixed elevated
view facing south, zoomed flyby and pilot recovery. **JPEG captures are off by default.**
Use `--captures` for a visual inspection or `--no-captures` to keep the same camera changes
without the draw callback, pixel readback or image jobs. Camera changes still affect timing.
Both switches work with `run` and `campaign`. In mixed campaigns only the automatic Stik
sequence can take photos. `--dry-run` lists the planned shots under `club_pass.captures`.

New automatic-view manifests store a boolean `captures`. Legacy manifests with `views: "club"`
and no switch retain their original photo requirement. Override them with `--no-captures`.
The summary records `club.captures`. Both modes check the route and camera sequence.

With `--captures`, review the ten `club-*.jpg` images in `report.html`.
The reducer checks draw order, framing, camera stability across the crossing
and image hashes. A functional pass leaves occlusion, livery and surface motion for manual
review (`club.visual=review_required` in the summary). Capture runs are ineligible for
performance comparisons, including runs with asynchronous readback.
Use `--camera pilot`, `chase`, `orbit`, `closeup`, `flyby` or `fpv` to keep one view and
disable captures. Headless runs also omit the sequence. Use `--phase loading` to stop before flight.
These selections reject an explicit `--captures` request.

The club recorder keeps full output resolution and JPEG quality 0.90. It requests opaque
RGBA8 or RGBA16F pixels from the draw on a main-thread RenderingDevice with the standard
staging layout, up to 1024 tiles of 64×64 pixels. Other layouts, large images and separate
render threads use the viewport image on that draw. Both paths encode, hash and write in
a worker. Two jobs can overlap within 64 MiB of raw inputs. A single image can use up to
256 MiB. These limits exclude encoder scratch and renderer buffers. A full queue, missing
callback or failed write fails the phase. No later draw substitutes for a missing photo.

The ramp cases count consecutive ticks with tires and hull clear, wait for upright wheel
support and require at least 0.25 s stopped at or below 0.30 m/s. The brief reports the
airborne interval, requested full throttle duration and damage. A disabled car fails.
The blimp must stay within 50 m of the pilot and above 3 m datum clearance. Its path must
show eastward travel, southward displacement and a return west to within 12 m of the pilot. Inspect `pilot.maneuver` in
the activity phase for the event ticks.

The car and airship scenarios require at least 0.5 m forward travel and
continuous motion at 0.35 m/s or faster for `--sample-s` simulation seconds
(2 to 8, default 4). The brief report includes measured travel and the final
braking speed or minimum cruise height.

The straight drives target 2.0 m/s except for the Nitro dirt approach at
3.3 m/s. Each car brakes after the requested motion interval. Compare the
reported entry speeds and surfaces before comparing braking distances.

The v2 drive pilot measures horizontal travel from brake application to the
first sample of a sustained stop. Speed must stay at or below 0.30 m/s for
60 consecutive intervals at 240 Hz with the chassis upright, at least two
loaded tires and no wall contact. A bounce or rollback above the limit
restarts the hold. The report checks the hold against sampled positions.
Earlier v1 reports retain their single-sample stop criterion.

### Compare fixed and adaptive resolution

On a [supported Compatibility/OpenGL device](PERFORMANCE_TOUR.md#dynamic-resolution-flight-comparisons),
run the same maneuver first with dynamic resolution off, then with a target of 30 FPS.

```sh
godtest campaign bisonte-drive nitro-drive blimp-cruise --cadence-pair 30 --sample-s 6
godtest fps --latest --fps 30
```

`--cadence-pair` accepts 30, 60, 90 or 120. Both runs use the same render scale
(default 75%, adjustable to 85% or 100%), automatic graphics, low scene detail
and classic sky by default. The adaptive run may lower the scale to 67%.
Keep the default uncapped rate and VSync off to measure throughput. The target
guides the controller. The separate `fps --fps` option sets the offline frame budget.
The pair requires rendering with captures off and native physics for planes and cars.
The airship uses the reference backend. Rotor flights are unsupported.

Read the DRS line or `frame_pacing.cadence` in the JSON report. When available,
`recommended_fps` records the automatic policy before the test overrides it.
The pair does not test first launch with untouched settings.

- `fixed` confirms the off preference and viewport scale at both phase boundaries.
- `verified` confirms controller, draw and decision evidence. Check the minimum and
  final scales, change count and last trial outcome. Zero changes can be valid.
- `observed_unverified` identifies a matching controller with incomplete or invalid
  evidence. For insufficient coverage, inspect the first affected window's interval
  counts and discarded share of elapsed time. `unverified` lacks confirmation.
  Exclude both from performance comparisons.

These runs describe rendered frame intervals. A trial rollback, a stable scale
or a single pair cannot establish a speedup or qualify hardware.

### Compare in-game shadows

Run both techniques for each vehicle in one verified campaign. Add `--dry-run` to
inspect the cases and admission budget. Use a fresh output directory for each campaign.

```sh
godtest campaign mustang-pass porter-pass drone-hover nitro-drive blimp-cruise \
  --shadow-pair auto shadowcore --scene-detail high --render-scale 100 \
  --max-fps 0 --vsync-mode disabled --sample-s 8 --out shadow-screen
godtest compare --vary-shadows --phase loading \
  --baseline shadow-screen/001-mustang-pass --candidate shadow-screen/002-mustang-pass
```

`--shadow-pair A B` accepts any two distinct techniques in the given order. It
shares the other options and cannot be combined with `--shadow-technique`,
`--cadence-pair` or captures. Reverse the order on a repeat to check for warm-up
effects. A single case can set all six controls, for example
`godtest run porter-pass --shadow-technique shadowcore --shadow-quality high --shadow-distance field --shadow-softness soft --shadow-aircraft-cue sun --shadow-cloud on`.

| Option | Accepted values |
| --- | --- |
| `--shadow-technique` | `auto` (usual mix), `shadowcore`, `native` (Godot directional shadows), `projected`, `off` |
| `--shadow-quality` | `current`, `low`, `medium`, `high`, `ultra` |
| `--shadow-distance` | `auto`, `near`, `field`, `far` |
| `--shadow-softness` | `auto`, `hard`, `soft` |
| `--shadow-aircraft-cue` | `auto`, `sun`, `vertical`, `off` |
| `--shadow-cloud` | `on`, `off` |

All scenario and suite launchers accept these overrides, including managed runs.
For a saved scenario use underscore keys such as `"shadow_technique": "shadowcore"`.
Omitted values follow the chosen graphics policy. Explicit options override even
`--graphics automatic`. To disable both direct and cloud shadows, set
`--shadow-technique off --shadow-cloud off`. Cue `vertical` or `off` suppresses the
aircraft depth map. `current` resolves to a profile-dependent ShadowCore tier.

Read `report.html` or `report.json` → `shadows.samples` and each phase's
`shadows` receipt. These show the policy, light states, requested atlas and
phase-end installation. The C++ fitter can be available with zero depth
projectors. `native_projectors` counts depth projectors using it and
`field_maps` counts only the Club base map, excluding the bench and auxiliary
passes. Counts do not measure pixels, draw calls or equivalent visual coverage.
Check the physics backend separately. Headless runs check configuration only.

The default comparator still requires matching settings. `--vary-shadows` allows
only the declared shadow differences and checks the frozen sources, imports,
display, effective policy and selected phase. Check `host_check` for host and boot
identity. Older runs may lack that proof. A named maneuver such as `--phase recover`
can return `exploratory_observations` when all other gates pass. It retains
`eligible=false` and exit 1 because adaptive paths lack geometric qualification.
Use the numbered case directories as inputs. The standalone command below
serves a separate offline workload.

### Inspect standalone native shadow pairs

Use the [native pair workflow](../shadows/README.md#native-pair-admission) to produce
`plan.json`, `runs.json` and a trusted local build of `shadow_pair_stats`.

```sh
godtest shadows /path/to/pair-directory --stats /path/to/shadow_pair_stats
```

This command rechecks the original fixed-tape observations and prints JSON without changing
the directory. Check `status`, `exclusions`, A/B modes, channel, and each metric's
`median_delta` (B minus A) and `unresolved` flag. A rejected pair returns 1. Buffered
cycles require the owning collector and original streams. The result concerns standalone
timing only. Godot shadow selection and visual correctness need separate checks.

### Launch details

The following examples use the Python entry point from the repository root.
Local launches use the pinned editor. Relative `--out`, `--manifest` and
`--snapshot` paths resolve from the calling directory. For separate runs
under a common parent, set `OPENRC_GODTEST_OUTPUT_ROOT`. Each run creates a new
directory. Enrolled workers manage their own engine, snapshot and output paths.
For a Windows system-drive checkout, the default first looks for an existing
`OpenRC` folder on F:, U: and D: in order and refuses to write under the system
drive when none exists (create one or set `OPENRC_GODTEST_OUTPUT_ROOT`). Other
checkouts default to `tmp/godtest` in the repository.

```powershell
python tools/godtest/godtest.py list
python tools/godtest/godtest.py all --dry-run
python tools/godtest/godtest.py run smoke --headless
python tools/godtest/godtest.py run ugly-standard
python tools/godtest/godtest.py run ugly-standard --time night
python tools/godtest/godtest.py run jet-circuit --weather gusty --time sunset
python tools/godtest/godtest.py run ugly-standard --weather calm --sky electrical_storm
python tools/godtest/godtest.py run ugly-standard --phase pause --entry continuous
python tools/godtest/godtest.py run smoke --phase pause --entry isolated
python tools/godtest/godtest.py run ugly-standard --phase landing --entry isolated
python tools/godtest/godtest.py memory --cycles 50
python tools/godtest/godtest.py soak --minutes 30
python tools/godtest/godtest.py fleet --dry-run
python tools/godtest/godtest.py matrix --dry-run
python tools/godtest/godtest.py performance-tour --dry-run --repeats 3
python tools/godtest/godtest.py performance-tour --repeats 3 --out tmp/performance-tour/baseline-01
python tools/godtest/godtest.py report tmp/godtest/<run-id>
python tools/godtest/godtest.py resume tmp/godtest/<suite-id> --out tmp/godtest/<fresh-retry-id>
python tools/godtest/godtest.py compare --baseline <run-a> --candidate <run-b> --phase loading
```

Use `--help` on a command for bounds and options. `--out` must name a fresh directory.
Use `--godot <absolute executable>` to override engine discovery. `--manifest <file>`
on `run <scenario>` reads a complete versioned JSON manifest; `--dry-run` prints an
example including all required fields. Unknown fields and unsupported combinations
are refused. `--repeats` is bounded to 1–20; it repeats runs but does not establish
an alternating A/B campaign or statistical confidence.

`all` expands the fixed `all-v1` list. `matrix` is a fixed risk-based screen, not
exhaustive pairwise coverage. `fleet` performs experimental airborne navigation on
the explicitly enumerated fixed-wing profiles; it does not certify fleet takeoffs
or landings. Helicopter and hidden technical variants are not silently included.
Only the stock Stik currently admits the full maneuver/landing attempt.

Continuous `--phase` includes preceding route phases. Isolated phases start from
a fresh accepted flight. The experimental isolated approach/landing fixture requires
the stock Stik, Club Field, an airborne start and calm weather; its one setup reset
is labeled separately from a continuous circuit. Every phase retains whether it was
requested or setup. An isolated stop currently includes descent/touchdown from this
declared approach fixture; it is not a ground-only braking test.

The complete Stik route attempts progressive takeoff, right climb, farmhouse and
flag gates, a five-wall-second menu pause, right circuit, roll, loop, approach,
landing, stopping, lighting changes, Home weather change/reload and clean close.
Maneuver failure remains visible; earlier samples survive. Exit 1 includes partial
coverage or ineligible data, including `NOT_QUALIFIED`. Exit 2 is
configuration/tool failure, including an unexpected tool exception and a lost display
server: the retained engine log shows `X connection to … broken`, `XIO:  fatal IO error`, `Unable to create
DisplayServer` or `X11 Display is not available` for a process that exited (a
driver fallback that keeps running does not count), `execution.json` records
`infrastructure: {kind: "display_lost", evidence, line}`, and a suite stops before the
next case with `suite.json` `stopped: {reason: "display_lost", after_case: N}`. That is
an infrastructure fault, not a benchmark result; check the compositor log and retry
the suite. Exit 130 is cancellation (Ctrl-C, SIGTERM or SIGHUP);
owned-process cleanup runs and no later suite case starts. The command may finish
its collection while reporting an aircraft accident or failed phase: a benchmark
pilot outcome (deadline, lost clearance, left area) or an accident fails only its
phase, the Home return is still observed and later cycles still run. Only an
instrumentation fault (lost session, simulation fault, lost input ownership)
seals the run early. The driver records a `failure_snapshot` (phase, tick, state,
holds, top screen) at the first failure and every engine error with its phase in
`runtime.json` and `events.jsonl`.
Landing/contact observations include the minimum supported-wheel runway margin.
An observed wheel outside the runway rectangle is shown separately in JSON/HTML;
completed stopping coverage does not establish a successful runway landing.

## Identity and isolation

The runner copies the current tracked/dirty/untracked app and GodTest bytes into
the run's `source/`, verifies copied hashes and copies prepared imported resources.
On an unmanaged Windows or Linux checkout without an import cache, the runner
imports the frozen project with the selected editor in an isolated profile.
The checked import log is under `import-check/`. macOS needs prepared imports;
the test queue prepares the worker's copy for managed runs.
It also freezes the existing sustained-input helper. No copied input is a link back
to the working tree. `snapshot.json` records source/import hashes; post-run checks
detect changes to the frozen inputs. `working_tree_changed` describes unrelated
development after the snapshot and does not invalidate the unchanged copied run.

Frozen copies live in a cache under the output root,
`snapshots/<source>-<imports>-<engine>`, keyed by the source identity, a stat
fingerprint of the live import cache and the engine bytes; a run directory keeps
only its `snapshot.json` (a few MB instead of the copied gigabytes). An unchanged
checkout reuses the cached entry after a stat check of every frozen file against
the stats recorded when its hashes were last verified; any difference triggers a
hash check, a file nobody recorded fails the check, and a changed entry is
discarded and frozen again. The same stat-first check closes each run
(`final_verification` in `execution.json`), and source identity collection reuses
hashes of files whose size and mtime are unchanged (`identity-cache.json` under
the output root, like Git's index). `--fresh-snapshot` forces a new copy.
Retained runs point at their cache entry: `resume`, `--snapshot` and tour reports
need it, and report a pruned entry plainly. A running God Test holds a lease on its entry (`leases/`),
and pruning never removes a leased entry. Before freezing, the runner prunes
unleased entries beyond the newest two or unused for an hour, then the oldest
unleased entries until the copy plus a 512 MB reserve fits. `godtest clean`
prunes to `--keep-snapshots` (default 1), optionally with `--runs-older-than DAYS`;
`--dry-run` lists first. Editing any non-Markdown file under `app/`,
`tools/godtest/` or the GodTest pilots changes the key.
Suite cases share their first verified frozen project and use separate output/profiles.
`--snapshot <prior-run>/snapshot.json` reuses verified frozen inputs without another
project copy. Keep the referenced cache entry intact. `resume` keeps valid
cases from a retained suite index and retries failed cases against their original
frozen inputs, preserving the prior attempts and instrumentation choice. A retry
uses the current external supervisor; its identity is recorded separately.
Tour resume is refused as a standalone command on enrolled hosts. A missing
execution/shutdown receipt or changed host/boot may require a fresh campaign;
manual reconciliation is not currently an accepted resume-receipt format. Retain
all source-suite ancestors and failed attempts at their recorded paths. Selected
case revalidation does not prove every prior attempt artifact remains present.
Preparation checks free space with a reserve before copying. Preparation remains
outside timing. Hashing/copying warms OS caches: these are new
process runs with unknown OS-cache state, not OS-cold measurements.

The existing debug launcher owns the process/port. Linux and Windows redirect the
profile under the run and refuse a user-data directory outside it; macOS verifies
the unique Application Support profile described in the [tour guide](PERFORMANCE_TOUR.md#target-machines-and-display-contract).
It seeds fresh run-only display preferences (windowed by default, with native
3D reconstruction), disables update checks and marks the first
flight hint seen. Normal intro, Home, Fly, menu pause/continue, weather and lighting
Apply routes remain in use. Live radio selection is changed through the ordinary
controller service to keyboard. Crash auto-restart is disabled for visible attempt
boundaries and recorded evidence; no physical law or state trajectory is rewritten.

The launch adds no app user arguments. `OPENRC_GODTEST_CONFIG` activates a debug-only
observer from Startup; ordinary launches allocate no benchmark observer. The source
helpers require a source/debug application. macOS uses a verified private launch
copy and a unique project-name profile, with its own launch receipt; native Mac
hardware qualification remains separate. Exported release adapters are pending.

## Measurements and reports

`runtime.json` keeps execution, data, coverage and flight outcome separately.
`events.jsonl` contains phase/selection/pause boundaries; `trajectory.csv` samples
accepted state at at most 10 Hz. The external owner verifies shutdown and checks
engine errors even when the OS exit code is zero. `progress.json` supports bounded
supervision and is not a performance result.

When late process spikes recur around heartbeat writes, repeat the same frozen
run with a fresh `--out` on fast local storage. On Linux, a small single run can
use tmpfs if the host and container have enough memory for both the simulation
and the output. Check the container limit and existing snapshots first. Keep
the snapshot unchanged, copy the report to durable storage after shutdown and
compare the phase splits. Disk contention can affect the observer itself.

The local launcher prints the output directory and engine log before preparing
the snapshot. While the app runs, it announces the current phase, reports elapsed
time during long phases and shows the first engine error with its log line and
phase. Engine errors are recorded in `execution.json` (`engine_errors_live`) and
the scenario continues, so later phases keep their evidence; the final report still
marks the data ineligible. `--fail-fast` stops at the first error instead. A driver
heartbeat (`progress.json`) that stalls for three minutes, or never starts within
90 s of bridge readiness, ends the wait early with that reason. A crash report from
the first stop attempt (exit code, signal, script stack) is retained even when a
forced stop follows. The final report checks the retained log for errors and the
completion marker. On an enrolled host the worker writes this progress to its
attempt output.

`frametimes.json` has format `openrc-godtest-frames-v1`. It reuses FrameSamples'
bounded v3 stream, percentiles and writer, but its endpoint is a scenario event.
`collection_bound_seconds` is a deadline, not a promised measured duration. Do not
feed this report to the existing fixed-duration native-summary qualification gate.
Phase frames use the phase active at the observed interval end; phase boundary
events retain their own monotonic timestamps. Very short phase percentiles are
exploratory. A whole-session distribution includes loading and pause by design;
phase results keep these separate from active flight. New phase percentiles are
reduced offline from the verified frame stream, avoiding sorting during maneuvers.

`report.json` and `report.html` preserve failed/unsupported phases and explain
ineligibility. The reducer verifies stream sequence, clock continuity, metric shape,
counts, hashes and trailer. Headless data cannot qualify graphics. Requested versus
actual window/viewport dimensions, display/GPU/backend and focus/draw observations
remain separate from physical monitor presentation, which is not measured.
The original requested manifest is required: a resolved manifest cannot turn a
graphics request into headless execution. Every requested phase needs consistent
raw draw/drawability observations and runtime receipts. Phase IDs bind cycle,
index and name. Reducer identities now include the acceptance helper source hashes.

Offline phase reports also show mean callback FPS, time occupied by slow intervals,
and consecutive slow-run counts/durations. They reuse the existing fixed strict
thresholds **16.667, 33.333, 50 and 100 ms**, with no added tolerance. FPS and slow-time
share use the sum of intervals assigned to that phase at interval end, which differs
from event-bounded `wall_seconds`. A phase change breaks a run, including between
stream chunks. Boundary runs may be clipped; maximum frame count and maximum
run duration are separate maxima and need not describe the same run.

A missing `phase_index` channel invalidates phase reduction. Phase percentiles come
from the verified stream; supplied summary values cannot replace it. A completed
requested phase without verified samples is ineligible. Its statistics and pacing
targets remain unavailable, preventing missing data from appearing as a zero-ms pass.
Admission is explicit: identity evidence (`source_changed`, `engine_command_verified`,
`engine_files`, `engine_files_changed`) must be present and clean, not merely absent;
every sampled stream phase needs a runtime phase record and a consistent order; a
phase's `wall_seconds` must agree with its event bounds; malformed phase records make
the report ineligible instead of crashing it; a loaded fixed-wing flight must identify
the selected aircraft. A software renderer keeps the data valid and lists the gap in
`performance_issues` (`PERF` line) with `performance: not_qualified`. A suite report
checks its roster against the planned cases and prints a `ROSTER` verdict instead of
failing as a tool error. `frame_phases.py` marks a stream that fails the reducer's
integrity checks as `UNVERIFIED` and exits 1.
The existing `report` command rebuilds these views from retained original artifacts.
Add `--brief` to read the results in the terminal. Each aircraft line shows
the flight outcome, coverage, data validity, observed physics backend and
rendering status. Verified rotor runs include the hover duration, height
range above ground, maximum drift and maximum speed. Failed phases and
reducer issues appear below the case. Omit `--brief` for JSON output.

Active-flight target rows in child and suite JSON/HTML include phase-total pace,
worst/fastest supported one-second pace and maximum observed accumulated lag.
Tick-derived local pace keeps slowdown/catch-up visible when the total ratio is one.
Missing channels, holds, precision limits and unsupported windows cannot become a
positive local target; unscored partial tails remain inconclusive. The full support
rules are in the [tour metrics contract](PERFORMANCE_TOUR.md#metrics-evidence-and-verdicts).
These are exploratory screens, not target-hardware or statistical qualification.

Debug bridge snapshots have a separate [offline episode report](../debug/README.md#offline-slowdown-analysis-pt1h-r15-s3a)
with target-plus-tolerance flags and interval-start route samples. Neither that
format nor this scenario-event stream can be passed directly to native fixed-duration
frame diagnosis, incident bundling or Perfetto export. Future attachment adapters
must preserve their original files, identities, clocks and coverage contracts.

GPU readings and engine allocation counters retain FrameDiagnostics' scope and
availability; engine memory is not process RSS or free VRAM. Optional OS resources
reuse the pinned existing sampler:

```powershell
& .tools/godot-diagnostics-venv/Scripts/python.exe tools/godtest/godtest.py run smoke --resources
```

See [resource setup and limits](../godot/README.md#process-ram-io-and-storage-pt1h-r4).
Resource sampling covers independently bracketed observer windows after bridge
readiness and setup; it cannot prove full-startup RSS peaks or a prompt observer
start from the bridge boundary. No screenshots or video readback occur during the
timing run. CPU required fields and collection state are checked separately from
first/inter-sample/tail gaps and owner-clock binding. GPU timing is recomputed from
raw query brackets under the fixed sampling policy; both windows must follow the
runner lifecycle. Old artifacts without owner receipts cannot claim complete
monitoring. Engine phases and host clocks are still not joined automatically;
per-phase resources and subsecond crash/menu cost remain unqualified.

The comparator currently admits matched complete transition phases only. Full
adaptive-flight geometric equivalence, fixed input-tape rendered replay, repeated
paired statistics and automatic regression promotion remain pending. An eligible
single pair is still an exploratory screen, not a statistical regression verdict.

### Compact tour summaries

A completed `performance-tour` writes `<suite>/tour-compact.json` automatically: one
compact JSON per suite (per-case verdicts, per-phase FPS, percentiles, typical
render/physics/process split, pace, counters, loading, CPU/RSS) built from the
retained reports and frame streams, without rewriting the suite. Host comes from
the machine name, label from the suite directory name and source from the retained
source identity. `tour_compact.py summarize <suite> [--out file.json]` produces the
same file for an older suite and needs no other flags.
`tour_compact.py compare old.json new.json` prints the flight-circuit and
whole-case Markdown tables used by the dated research records.

### Callback FPS and stutters

Run `godtest fps --latest` or `godtest fps <run-or-suite-directory> --out <fresh-directory>`.
Both use the [saved-run diagnosis](#diagnose-a-saved-run) without launching Godot.
Open `diagnosis.html` to expand episodes or hover over the timeline. Each bar
retains the slowest frame in a group of consecutive frames. Charts use separate
scales per phase. For agents, read `cases[].frame_pacing` with `--json`. A single
case's `report.json` has the same block. `summary.json` keeps the active figures,
up to three active peaks and the largest peak outside pilot phases.

`active` pools complete callback intervals inside requested, completed pilot
phases, including ground vehicles and airships. It excludes loading, menus and
intervals crossing a phase start. `transitions` lists the latter. Older phase
tables and the budget analysis retain endpoint assignment. Unbound phases,
ineligible inputs and headless runs cannot supply active figures. Check
`status`, `excluded`, coverage and performance eligibility separately.

| Field | Interpretation |
| --- | --- |
| `fps_min`, `fps_mean`, `fps_max` | Reciprocals of longest and shortest intervals for extrema. Mean uses total frames divided by elapsed sample seconds. |
| `fps_99_floor` | 1000 / nearest-rank P99 frame time in ms. At least 99% of intervals reach this rate. |
| `fps_p99` | Nearest-rank P99 of instantaneous FPS, toward the fast end. |
| `fps_1pct_low`, `fps_01pct_low` | Reciprocal of mean duration among the slowest 1% and 0.1%. Tail sizes round down, minimum one. An asterisk marks fewer than 100 or 1000 observations respectively. |
| `stutter_frames`, `stall_frames`, `episodes` | Relative spikes, absolute stalls and runs of adjacent flagged frames. A frame can meet both thresholds and counts once toward an episode. |

The offline detector checks each interval against the upper median of the preceding
8–60 intervals in that phase. A stutter must exceed both 1.5 times that median
and the median plus 4 ms. A stall exceeds 50 ms even during warm-up. The
`--fps` budget is independent, so a steady low rate can miss budget without
relative spikes. The live watcher has its own arming and refresh schedule.

Each phase retains up to twelve worst episodes with zero-based stream frame
numbers, phase-relative peak end time, engine clock and available tick and draw
counters. A complete main-loop split can show the largest increase over recent
component medians with at least eight valid samples. Render includes waits.
A club request hint requires a verified main-thread renderer, a measured split and
one draw after the recorded shot counter. A later peak can also show a readback callback
inside its measured interval. Check the same maneuver without
screenshots before attributing a hitch. Host CPU and GPU sensors cannot identify
the cause of a single interval.

For new captures, `frame_pacing.phases[].captures` reports the count, asynchronous
count, total bytes and median/maximum milliseconds. `submit` measures the capture call
on the draw thread. `ready` measures elapsed time from request until pixels arrive,
including intervening frames. `encode` covers image preparation and JPEG compression.
`store` includes the hash and file write. These durations overlap. Inspect
`runtime.json` → `phases[].club_views.samples[].capture` for the per-shot method,
fallback reason and engine timestamps. Older reports omit the timing breakdown.

The distinction between percentile and slow-tail rates follows the
[FrameView guide](https://images.nvidia.com/content/geforce/technologies/frameview/frameview-1-8-user-guide-web-version.pdf#page=15).
[PresentMon](https://github.com/GameTechDev/PresentMon/blob/main/README-CaptureApplication.md)
distinguishes timing domains. GOD TEST measures engine callback intervals and
cannot determine physical presentation from these data.

### Diagnose a saved run

`godtest diagnose <run-or-suite-directory> [--fps 60] [--json] [--out <fresh directory>]`
(alias `fps`, use `--latest` in place of the directory)
reads a retained run or suite without an engine and ranks what to investigate
next. It rebuilds the reducer result in memory (retained files are never
rewritten), then reports per requested phase: callback-budget overruns (`1000/fps`
ms per frame interval, worst burst, excess, periodic cadence) with the frame-phase
split contrast between slow and within-budget intervals, unsupported simulation
pace, loading misses, Home counter growth after the warm-up cycle, the first
supervisor or engine fault, partial coverage and incomplete monitoring. Each
finding names its source file, phase and a next experiment. Phases whose frame
samples fall outside their event bounds (focus or arming waits) are excluded from
attribution and reported as `phase.unbound`. Headless runs give no callback budget.
Watcher incidents overlapping a burst on the engine clock are listed per hotspot.
`--out` writes `diagnosis.json` and a standalone `diagnosis.html` to a fresh
directory outside the input. Exit 0 means no attention needed, 1 that a case needs
attention (invalid data, partial coverage, unbound phases, incomplete required
monitoring or an unreadable suite slot), 2 that the input or options are invalid.
The result is exploratory callback timing: engine draw, presentation and
simulation pace remain separate claims. A [worked example](../../docs/research/god-test/2026-12-10-developer-diagnostics.md)
records the synthetic periodic-hitch case.

## Verification

```powershell
python -m unittest discover -s tools/godtest -p 'test_*.py'
python tools/godot/run_checked.py --timeout 60 -- <absolute-godot> --headless --path app --check-only --script res://debug/godtest_driver.gd
python tools/godot/run_checked.py --timeout 60 --require-text 'GOD_FRAME_TESTS: 0 failed' -- <absolute-godot> --headless --path app --script <absolute-repo>/research/performance/godtest/test_frames.gd -- --test-output=<fresh-absolute-output>
```

`app/test.sh` runs the GOD TEST fixtures under `research/performance/godtest/`
in its required integration-runtime partition, with explicit paths in fresh
disposable profile and output directories (also on macOS, which ignores
XDG_DATA_HOME/APPDATA): `test_graphics_profile.gd` (real policy and preference
writer, driver startup preparation and Home readback), `test_outcome_semantics.gd`
(pilot outcomes end their phase only, accidents keep the Home return, a sealed run
stays quiet), `test_menu_safety.gd`, `test_startup_guard.gd`, `test_pilot.gd`,
`test_runway_circuit.gd`, `test_frames.gd` and `test_club_capture.gd` (encoder parity,
queue limits and shutdown).
The Python fixtures check the matching receipt reducer and resume source binding.
Headless evidence checks configuration consistency only; rendered effects and
target-hardware performance require the admitted rendered tour.

Runtime changes also use the affected existing startup/frame/controller checks.
Rendered campaigns run serially on named real hardware, at verified 1080p first;
Apple Silicon Retina uses the native-panel exception in the
[resolution policy](../../AGENTS.md#display-resolution-priorities). Run without
competing GPU jobs, follow the owning performance gates and retain failures.
