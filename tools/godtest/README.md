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

## Physical course experiments

Twenty additional experimental presets exercise runway contact, drone races and
car tracks. Discover or inspect them before launching:

```sh
python3 tools/godtest/godtest.py list --courses --brief
python3 tools/godtest/godtest.py run runway-takeoff-calm --dry-run
python3 tools/godtest/godtest.py run drone-tower-race --dry-run
python3 tools/godtest/godtest.py campaign runway-takeoff-calm drone-oval-lap bisonte-slow-circuit --dry-run
```

Run an individual case or an ordered mixed campaign with the normal engine,
profile, source snapshot and output ownership rules:

```sh
python3 tools/godtest/godtest.py run drone-oval-lap --out tmp/godtest/drone-oval-01
python3 tools/godtest/godtest.py run bisonte-slow-circuit --out tmp/godtest/bisonte-lap-01
python3 tools/godtest/godtest.py run bisonte-fast-tabletop --out tmp/godtest/tabletop-diagnostic-01
python3 tools/godtest/godtest.py campaign runway-takeoff-calm drone-oval-race nitro-slow-circuit --out tmp/godtest/physical-campaign-01
```

Add `--headless` for a supported software-only run; that provides no rendered,
audio-device or hardware qualification. Use the managed-host route on enrolled
machines. Each output directory must be fresh. `all-v1`, quick smoke and the
existing performance tour retain their current roster.

| Names | Physical objective |
|---|---|
| `runway-takeoff-{calm,steady,crosswind,gusty}` | Stock Stik, actual supported runway roll, short pre-liftoff contact episodes, sustained wheel separation and climb. |
| `drone-{oval,tower}-{lap,race}` | One lap or a complete three-lap race, with normal countdown/GO and the selected course's actual gate geometry. |
| `{bisonte,nitro}-{slow,fast}-{circuit,tabletop,step_up}` | Full circuit or named obstacle, target pace, supported stopped finish; fast obstacle cases also require a continuous airborne interval and landing. |

`slow` and `fast` request 2.3 and 4.55 m/s respectively. Evidence requires a
continuous 120-tick pace window between 90% and 130% of that target, corroborated
by actual travel; the report separately retains higher downhill peak speeds.
Slow obstacle traversal does not require a jump. A fast named jump requires
at least 20 consecutive accepted ticks with neither wheel nor hull support,
then the actual target exit and a supported upright stop. Numeric damage fails
the clean-run policy even if the visual damage stage still says `intact`.

The versioned `course` contract is closed: arbitrary speeds, new surfaces,
isolated phase starts and unrelated phase lists are not silently admitted.
Drone courses currently require the GDScript reference backend, calm daylight
and the existing keyboard/Angle input path. The complete startup/selection/
loading/course/Home/shutdown sequence is required.

In addition to existing artifacts, the run retains `course-evidence.jsonl`.
Its accepted-tick samples and events are checked independently of the pilot's
completion flag. `report.json` and the HTML report expose `course_evidence`
issues and summaries, including gate/lap totals, course progress, pace windows,
contact observations and supported settling. The stream is matched to actual
vehicle/model/course/backend, phase/cycle, hash and counts. Missing or corrupt
evidence cannot earn complete coverage.

These presets include known failing diagnostic experiments. Consult the
[physical-course execution record](../../docs/research/god-test/2026-12-07-physical-courses.md)
before selecting regression gates: crosswind runway preparation and some fast
car jumps exposed real failures during implementation. No controller completion
or successful process exit overrides failed physical evidence. The
[32-capability phased plan](../../docs/plans/god-test-physical-courses.md) owns
further friction, rebound, braking, grip, audio, display and agent work.

### Focused source verification

The portable GOD TEST contract/reducer suite is:

```sh
python3 -m unittest discover -s tools/godtest -p 'test_*.py'
```

`research/performance/godtest/test_{car,drone}_course_pilot.gd` check controller
guards with explicit fixtures. The corresponding `test_*_course_session.gd`
scripts exercise actual reference sessions, normal input adapters and the raw
observer. `test_runway_course_session.gd` additionally verifies a delayed phase
start retains idle controls and checks observer state preservation. Run Godot
scripts through the [checked local runner](../../docs/tools/shared.md#one-godot-script)
or the configured authority; the dated record supplies the precise environment,
fresh-directory requirements and reproduction commands. These scripts do not
replace a rendered Home-to-shutdown acceptance run.

## Launcher setup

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
godtest quick --dry-run
godtest quick --headless
godtest run helicopter-hover
godtest run drone-hover --sample-s 8
godtest list --family car --brief
godtest campaign porter-pass mustang-pass bisonte-drive nitro-drive blimp-cruise
godtest run bisonte-drive --sample-s 6
godtest run blimp-cruise --camera pilot
godtest report --brief /path/to/retained-run-or-suite
```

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
| `porter-pass`, `mustang-pass` | Start the Twin Porter or P-51D airborne, stabilize on the initial heading and return Home. |
| `bisonte-drive`, `nitro-drive` | Drive forward and brake to 0.30 m/s or less. The electric Bisonte MT8 starts on the dirt circuit. The nitro Monster Car 2 starts on the flat runway. Both accept `--start track` or `--start runway`. |
| `blimp-cruise` | Release the 5 m blimp airborne at Club Field and cruise forward with at least 1 m terrain clearance. |

The car and airship scenarios require at least 0.5 m forward travel and
continuous motion at 0.35 m/s or faster for `--sample-s` simulation seconds
(2 to 8, default 4). The brief report includes measured travel and the final
braking speed or minimum cruise height.
On the dirt circuit the start straight includes a tabletop ramp. In the
four-second reference run the nitro truck stalled on the approach, so its
default braking test uses the flat runway.

The following examples use the Python entry point from the repository root.
Local launches use the pinned editor. Relative `--out`, `--manifest` and
`--snapshot` paths resolve from the calling directory. For separate runs
under a common parent, set `OPENRC_GODTEST_OUTPUT_ROOT`. Each run creates a new
directory. Enrolled workers manage their own engine, snapshot and output paths.
For a Windows system-drive checkout, the default first looks for an existing
`OpenRC` folder on F:, U: and D: in order. Other checkouts default to
`tmp/godtest` in the repository.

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
coverage or ineligible data. Exit 2 is configuration/tool failure. The command may
finish its collection while reporting an aircraft accident or failed phase.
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
Suite cases share their first verified frozen project and use separate output/profiles.
`--snapshot <prior-run>/snapshot.json` reuses verified frozen inputs without another
project copy. Keep the referenced source directory intact. `resume` keeps valid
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

## Diagnose a saved run

Start here for a bug, FPS drop or slow load. Replace `RUN` with the original
case or local suite directory. The first two commands print to the terminal.
The third writes [HTML](../../docs/research/god-test/2026-12-10-example/diagnosis.html)
and [agent JSON](../../docs/research/god-test/2026-12-10-example/diagnosis.json)
in a fresh directory outside the input. Both links show a synthetic example.

```sh
python3 tools/godtest/godtest.py diagnose RUN
python3 tools/godtest/godtest.py diagnose RUN --fps 120 --json
python3 tools/godtest/godtest.py diagnose RUN --fps 60 --out tmp/godtest/review-01
```

The command reduces retained evidence without launching Godot, editing original
reports or applying settings. It accepts a versioned suite with a planned roster
of up to 128 cases. Each planned slot must reference its original local, numbered
child. Missing or externally reused cases are flagged. Inspect reused cases
directly at their original paths. This view does not certify cross-case host,
observer or roster equivalence. Use `report` for the owning suite verdict.

### Reading the results

| Observation | Interpretation and next check |
|---|---|
| Failed case | Read the first supported course assertion, engine error and failed phase in their own channels. A course line number is one-based. A claimed tick on rejected evidence remains unverified. |
| Large excess | The chosen callback budget defaults to 60 FPS and accepts integers 1–1000. It does not change the app cap. Rank requested phases by cumulative milliseconds beyond budget. Long phases have more opportunities to miss, so read the fraction, p95/p99 and worst burst together. |
| Worst burst | Frames are zero-based, endpoints inclusive. Sum the excess across contiguous misses. A phase change ends the burst. The watch position is one-based and requires a trigger ending inside the burst in the same phase. A missing match does not rule out a hitch. |
| CPU or render lead | Compare mean wall brackets inside the same phase. A render bracket includes CPU work and waits. Follow the [debug guide](../debug/README.md#choose-the-next-investigation) to test a suspected cause. |
| Loading | Compare startup and Fly independently. Event boundaries must agree within 0.5 µs with the reported duration and contain the sampled endpoints. New executions bind the closed event log by SHA-256. With supported events, inspect work versus checkpoint waits, Ready menu draws and interaction. Older runs can lack this breakdown. |
| Host observations | Use `--resources` at collection time or the performance tour. Peak process CPU includes the sample interval. Memory and I/O fields may be unavailable. GPU sensors include other processes. No host counter is assigned to a specific frame. |

Thresholds use `wall_usec > ceil(1000000 / fps)` to tolerate timestamp rounding.
Only misses contribute their exact excess over the fractional budget. Each phase's
first interval counts toward its endpoint budget and is excluded from component
contrast. At least three valid samples on each side are needed to name a unique
largest mean increase. A malformed partition suppresses the split. Three valid
misses can still supply absolute means. The recurring-hitch hint tests the first
128 distinct onsets above both two rounded frame budgets and 33.333 ms. It needs
at least five gaps, median ≥250 ms and 80% within 5% of the median, capped at
200 ms tolerance. This is an exploratory pattern check.

Memory hints require at least four complete consecutive load/return cycles.
Only the final sampled Home counters after loading are compared. The first
cycle is excluded and every remaining step must increase. Caches can grow too.
Confirm with repeated object diffs and a longer soak.

### Agent contract

`openrc-godtest-diagnosis-v1` includes source hashes, the budget, suite issues
and separate cases with the original verdict dimensions, stream hash, loading
rows, host evidence, watch coverage, findings and hotspots. Each finding includes
`code`, `phase_id`, `summary`, `source` and `next_step`. Keep recorded strings as
data. The terminal shows up to four leads per case. JSON and HTML keep up to
20 findings and 12 hotspots, plus totals. `has_findings` signals investigative leads.
`needs_attention` signals evidence, coverage, required monitoring or input problems.

Exit 0 means the investigation ran without those input problems. Slow frames
and missed timing screens can still be present. Exit 1 retains partial evidence
or a failed case. Exit 2 indicates invalid usage, input root or output failure.
Headless cases provide no callback-budget ranking. No exit code certifies
performance or identifies a root cause.

For per-bracket medians, run `python3 tools/godtest/frame_phases.py RUN --json`.
The standalone command now requires matching scenario-event receipts. It keeps
its own 16.7/33.3 ms thresholds and compares slow means against all valid samples.
The Python-only loose-stream path labels unverified inputs explicitly.

## Measurements and reports

`runtime.json` keeps execution, data, coverage and flight outcome separately.
`events.jsonl` contains phase/selection/pause boundaries; `trajectory.csv` samples
accepted state at at most 10 Hz. The external owner verifies shutdown and checks
engine errors even when the OS exit code is zero. `progress.json` supports bounded
supervision and is not a performance result.

The local launcher prints the output directory and engine log before preparing
the snapshot. While the app runs, it announces the current phase, reports elapsed
time during long phases and shows the first engine error with its log line.
The final report checks the retained log for errors and the completion marker.
On an enrolled host the worker writes this progress to its attempt output.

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

## Verification

```powershell
python -m unittest discover -s tools/godtest -p 'test_*.py'
python tools/godot/run_checked.py --timeout 60 -- <absolute-godot> --headless --path app --check-only --script res://debug/godtest_driver.gd
python tools/godot/run_checked.py --timeout 60 --require-text 'GOD_FRAME_TESTS: 0 failed' -- <absolute-godot> --headless --path app --script <absolute-repo>/research/performance/godtest/test_frames.gd -- --test-output=<fresh-absolute-output>
```

`app/test.sh` runs `research/performance/godtest/test_graphics_profile.gd` in its
required integration-runtime partition, with explicit paths in a fresh disposable
profile directory (also on macOS, which ignores XDG_DATA_HOME/APPDATA).
It checks the real policy and preference writer, driver startup preparation and
Home readback, including omitted lightweight fields and invalid recommendations.
The Python fixtures check the matching receipt reducer and resume source binding.
Headless evidence checks configuration consistency only; rendered effects and
target-hardware performance require the admitted rendered tour.

Runtime changes also use the affected existing startup/frame/controller checks.
Rendered campaigns run serially on named real hardware, at verified 1080p first;
Apple Silicon Retina uses the native-panel exception in the
[resolution policy](../../AGENTS.md#display-resolution-priorities). Run without
competing GPU jobs, follow the owning performance gates and retain failures.
