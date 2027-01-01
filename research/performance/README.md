# Session performance evidence tools

VQ-01c CPU attribution and native-frame reduction; VQ-02a read-only import inventory.
The [implementation plan](../../docs/plans/global-performance-visual-quality.md) owns order and gates.
These tools do not change aircraft data, simulation, graphics settings or user preferences.

[Home switch cases](home_switch.py) read the stock catalog and print settled cache estimates. Run `python3 -B research/performance/test_home_switch.py` from the repository root, then `python3 -B research/performance/home_switch.py --suite stock` for all stock looks, `--suite paint` for repeated gallery try-ons, or `--favorites` for the private control profile's factory choices. No game process or settings writes are involved. [Suites, assumptions and expected counts](../../docs/research/menu-investigations/2026-12-13-vehicle-switch-studies.md#offline-control) · [Rendered test plan](../../docs/plans/instant-home-vehicle-switching.md)

[Menu rendering observers](menu_idle/README.md) cover settled Home, Pause, Workshop and input to the first changed focus frame.

[2026-11-19 audit reproduction](audit-2026-11-19/README.md) runs isolated, source-hashed event/calibration counterexamples and the existing 54-check solver control. These are baseline correctness/policy observations, not a performance benchmark; the [full audit](../../docs/research/performance-audit-2026-11-19/README.md) owns findings and limits.

On an enrolled shared host, `session_baseline.py` and `run_visibility_capture.py`
require an exclusive inherited test-queue attempt with headless and rendered scope,
respectively. Standalone admission adapters are unavailable. See the
[host admission contract](../../tools/testqueue/README.md#parallel-and-exclusive-admission).

`controller_voice_probe.gd` screens the complete binding resolver and engine-voice
renderer against explicit historical source files. Retain `git show <revision>:app/input/controller_actions.gd`
and `git show <revision>:app/render/engine_voice.gd` as `.gd` files outside `app/`,
then run through the checked runner with the pinned engine:

```powershell
python tools/godot/run_checked.py --timeout 180 --require-text 'component screen complete' -- `
  .tools/Godot_v4.8-beta2_win64_console.exe --headless --path app --audio-driver Dummy `
  --script "$PWD/research/performance/controller_voice_probe.gd" -- `
  --baseline-actions=C:/captures/controller-baseline.gd `
  --baseline-voice=C:/captures/voice-baseline.gd --output=C:/captures/components-new.json
```

Create the output parent first. The JSON path must be fresh. Seven pairs alternate
variant order after warmup; raw batch means and source hashes are retained.
Resolver values are µs/call; voice values are µs per generated audio second.
Run without competing measurements. This headless component screen does not
qualify frame pacing, GPU work, physical input latency or listening quality.
[Integration and Windows evidence](../../docs/research/performance-report-2026-11-09.md).

`timber_companion_probe.gd` compares prior Timber paint-repair and companion-pilot
sources against the current tree. Extract `app/aircraft/timber_visual_details.gd`
and `app/ai/companions/pilot.gd` from the intended baseline commit as `.gd` files
outside `app/`; verify their recorded SHA-256 values against that commit. The probe
loads the supplied files against current dependencies; passing the candidate as its
own baseline is only a null control. Create the output parent first:

```powershell
python tools/godot/run_checked.py --timeout 180 --require-text '0 failed; paint_identity=' -- `
  .tools/Godot_v4.8-beta2_win64_console.exe --headless --path app --audio-driver Dummy `
  --script "$PWD/research/performance/timber_companion_probe.gd" -- `
  --pilot-baseline=C:/captures/pilot-baseline.gd `
  --timber-baseline=C:/captures/timber-baseline.gd --out=C:/captures/timber-companion-new.json
```

The output path must be new. Seeded score/trace, split-array/ownership and command/latch comparisons
precede five alternating ABBA/BAAB timing groups per workload. Timber timing covers
complete cache-cold repair of the actual imported hierarchy in a warm process;
instantiation and byte comparisons are untimed. Warm-cache repair is a control.
Mesh parity covers arrays, serialized LOD records, formats, names and transforms;
the separate skin-fleet suite checks paint admission and material lifetime.
Command fixtures use fixed synthetic snapshots with one/three nearby threats,
300 warmup/parity calls and 400 commands per timed batch. Source hashes are checked
before/after; these are component screens without a full asset/import dependency
identity or a native 1080p frame qualification. Run without competing measurements.

Add `--parity-only` after the engine's `--` for correctness-only work: one
ABBA mesh group, all seeded comparisons and no command timing batches. The JSON
sets `timing_mode=correctness_only`; its incidental repair durations are not
performance evidence. The 300 split cases include interleaved groups, duplicate
indices, aliased source channels and scalar-fallback shapes. Native screens use
the same command without `--headless`, adding `--rendering-method gl_compatibility`
and `--resolution 1920x1080` before `--script`. They measure construction/submission,
not drawn frames. [Unsmoothed-split qualification](../../docs/research/timber-integration/TT-21/unsmoothed-split-20261109/README.md).

`trace_export_probe.gd` saves 120,001 synthetic fixed-wing telemetry rows through
the production exporter. The [C7 / RCV-43 / SC-09-R2 memory follow-up](../../docs/research/memory-2026-11-08.md)
records the baseline source, commands, exact CSV digest, allocator counters and
limitations. It is an export component witness, not a flight, FPS or GPU benchmark.

`trace_chunk_probe.gd` compares retained numeric storage for 120,001 synthetic rows.
Use `-- --chunks` for the interactive bounded store or `--trace-source=<frozen-script>`
for an in-memory reference. It forces a drain every 1,024 candidate rows; this is a
controlled storage witness, not scheduler or frame-pacing qualification. The same
[memory follow-up](../../docs/research/memory-2026-11-08.md#interactive-telemetry-chunks--c7--heli-16-continuation)
retains its identities, exact CSV hash and observed limits.

`field_validation_probe.gd` compares complete field validation and file loading
with explicit source/data snapshots and a no-tree control. Its [DT-11a / L6b report](../../docs/research/visual-quality-implementation/VQ-01c/loading/field-validation/README.md)
retains normalized-data/diagnostic parity, paired CPU batches, immutable-input
guards and regression results. It runs headless and does not measure full startup or FPS.

`ground_noise_probe.gd` compares complete seeded image generation and cache-empty
ground-material creation with an explicit reference source. Its [DT-11a report](../../docs/research/visual-quality-implementation/VQ-01c/loading/ground-image/noise/README.md)
retains exact native image/mip/material checks, paired timings and a separate warm
control. It requires a native renderer and measures CPU construction/submission,
not GPU completion, full loading or FPS.

`grass_validation_probe.gd` compares complete grass validation and direct grass
construction against an explicit reference source. Its [DT-11a / L11a report](../../docs/research/visual-quality-implementation/VQ-01c/loading/grass-validation/README.md)
retains native buffer/mesh/material parity, malformed-input comparisons, paired
timings and existing native test diagnostics. It requires a native renderer and
does not measure full default-world loading or FPS.

`stars_build_probe.gd` compares complete star-field construction with an explicit
reference source. Its [DT-11a / FW-24-R1 report and command](../../docs/research/visual-quality-implementation/VQ-01c/loading/stars/README.md)
cover native placement/buffer/material parity, warm and cache-empty timings, and
separate startup/full-loading limits. It requires a native renderer.

`scenery_empty_probe.gd` compares complete scenery-contact queries against an explicit
reference source, including occupied bins with an empty hull envelope and real-hit
controls. [LU-10-R1 evidence and commands](../../docs/research/landscape-upgrade/LU-10-R1/README.md)
define its paired batches, exact-parity checks and separate full-session limits.

`woodland_build_probe.gd` compares the current woodland builder with an explicit reference
using native-renderer scene snapshots and alternating construction timings. Its
[measurement report and commands](../../docs/research/visual-quality-implementation/L6c/tree-completion/optimization/woodland/README.md)
define the retained baseline, quality tiers, resource-ownership checks and timing limits.

## Home vehicle and paint switching

Run a stock selection schedule through the Flight arrows, Vehicles rows, paint gallery or shape variant cards. The timer starts at engine input dispatch. The report records card feedback, the first pre/post-draw with the matching visible model and camera, cache hits, request stages and draw gaps. Settled trials also follow the next two draws. The first row establishes the starting vehicle.

For a rendered Linux checkout with its assets imported, use a fresh output directory.

```bash
run=$(mktemp -d)
python3 research/performance/home_switch.py --suite paint > "$run/cases.jsonl"
XDG_DATA_HOME="$run/result.json.profile" "$(app/get-godot.sh)" --path app --audio-driver Dummy \
  --script "$PWD/research/performance/loading_probe.gd" -- \
  --switch-cases="$run/cases.jsonl" --output="$run/result.json" --prefetch=scene_trim
```

On Windows set `APPDATA` to the absolute `<output>.profile` directory for the process. On macOS use a disposable [M1 project copy](../../docs/tools/macos-m1.md). In its `app/override.cfg`, set `[application]` and `config/name="openrc-switch-<digest>"`. The digest is the lowercase SHA-256 of the normalized absolute report path encoded in UTF-8, without a newline. This gives each run its own Godot user directory. Keep the application visible and run the checked runner around the engine command.

Use `--suite variants` for two laps through Mega Stick's shape cards. The panel stays open by default. Repeat the same schedule with a fresh output and `--switch-close-variants` to press Done immediately after each choice. Check `closed_while_pending` on a miss. The probe verifies the exact model and the family row and position. `launch_selection` records the final Home vehicle and launch paint without starting a flight.

For each opening in `galleries`, subtract `opened_us` from `focus_draw_us` and `thumbnails_draw_us` for the first observed draw with a focused card and with the thumbnail queue empty. Missing timestamps mean the milestone was not observed before dismissal or the end of sampling. For variants, `card_marked_us` records the synchronous selection check. After immediate dismissal, `feedback_draw_us` measures Home's label. Subtract `dispatch_us` from these timestamps or from `draw_us`. Each sample's `longest_operation` compares dispatch with synchronous build, pose, geometry and repaint spans bounded by same-frame events in its generation. Uninstrumented engine work can still cause longer draw gaps.

Use `--switch-staged` for the staged Home builder behind an opaque cover. The probe measures from adding AppRoot to the first uncovered draw, excluding the branded intro. `startup_warmup.elapsed_usec` covers only the optional work remaining after the selected model has drawn. `ready_models` counts detached models available at installation. Inspect each sample's `model_cache_hit`, `descriptor_route`, `geometry_lookup_us` and `resource_cache` alongside draw time. The byte counter is a reservation estimate for optional resources.

With `--switch-dwell-ms=400` the intended control has focus for at least 400 ms before selection. The timed switch still starts at dispatch. By default the probe pins the first scheduled paint for each vehicle. Use `--switch-session-paint-seed=42` with a matching schedule to exercise normal session selection without favorites. [Staged trials and schedule](../../docs/research/menu-investigations/2026-12-13-home-stream-m1/README.md)

The default `--switch-interval-ms=settled` waits for each model. For arrow bursts use the `forward` or `reverse` suite with `--switch-interval-ms=50` or `100`. The output records actual input intervals, superseded selections and the last result. Use `--switch-capture` in a separate diagnostic run. It saves first-draw and settled PNGs with the projected model rectangle. Compare the visible vehicle region before interpreting dispatch-to-draw timings as a visual improvement. These timings exclude physical input and panel scanout. [Paired Metal results and exact schedule](../../docs/research/menu-investigations/2026-12-13-home-switch-m1/README.md)

## Home/Fly loading and lake geometry

`loading_probe.gd` uses the real Home Fly signal and End flight route, private settings
beside its output, and the first `frame_post_draw` after each transition. Use a native
renderer; headless execution is rejected. It preserves normal callbacks and focus
safety, records pause/tick state, and never forces a pose or advances physics manually.

```powershell
& .tools/Godot_v4.8-beta2_win64_console.exe --path app `
  --resolution 1920x1080 --windowed `
  --script "$PWD/research/performance/loading_probe.gd" -- `
  --output="$PWD/tmp/loading-new.json" --cycles=3
```

Create the parent directory first; output and its `.settings.cfg` sidecar must not exist.
Verify the recorded `viewport_size`: fullscreen can use the desktop's resolution despite
`--resolution`, so a 4K desktop does not establish a 1080p sample.
Use the intended audio device and mix for normal-playback measurements; the Dummy driver is a
control and does not qualify the device path.
Optional `--aircraft=<id>` selects a flyable fixed-wing aircraft. `--start=airborne|runway`
selects its start (default `airborne`).
`--input=auto|keyboard` keeps automatic device selection by default or explicitly
selects keyboard flight/menu controls through the ordinary controller service in
the private profile. Use the same mode for both roles; a paused first draw does not
establish interactive readiness.
`--dwell-ms=0..30000` waits after each Home draw before pressing Fly. `--prefetch=off|scene|trim|scene_trim`
selects the preparation experiment (default `off`); `--prefetch-delay-ms=0..10000`
sets its stable-selection delay (default 350 ms). Non-off modes require an app that
implements preparation. Compare identical dwell and delay settings across roles.
`--observe-camera` adds bounded per-draw camera/aircraft placement and loading-cover observations,
waits 12 extra frames after handoff, and saves the first and tenth uncovered frames beside the JSON.
Use an ignored `tmp/` output path. Readbacks can stall rendering; these runs diagnose first reveal
and must not be mixed with timing acceptance samples. The option never bypasses focus safety.
`--trace-sound` enables AppRoot's existing sound preparation hook. The loading record then contains
`sound_preparation_stamps` when the flight supplies them, and each cycle reports
`sound_preparation_trace_captured`; false means no stamps were captured. These monotonic microsecond
timestamps mark existing boundaries inside the Preparing sound stage; they do not measure audio skips.
`--observe-collision-cache` captures the existing collision-world diagnostics immediately before Fly
and after the completed handoff. Each cycle retains both snapshots and the changes in `hits`, `misses`
and `bypasses`; a missing counter or detected decrease yields a null delta with a reason. A reset
followed by enough new operations to exceed the earlier count cannot be detected from these snapshots.
These are aggregate main-thread cache operations during the interval, not an attribution to one build.
Off-thread builds bypass this cache without incrementing its counters, so a zero delta does not establish a hit or miss.
Both options default off, identify themselves in the report and add observation overhead. Compare
diagnostic-on and diagnostic-off runs before using timing samples. An app without a requested hook is refused.
Report completion does not mean an optional trace or counter delta was captured; inspect each cycle.
Cycles are bounded to 1–50. Keep logs and inspect errors even on exit zero. Apply an external timeout for
unattended runs. A fresh process is not a cold OS/import/shader cache. Engine elapsed
time excludes parent-process launch overhead. `fly_sync_usec` measures only dispatch
of `pressed.emit()`; Home now acknowledges Fly before its deferred handoff.
`fly_ready_usec` includes that handoff and validated flight creation, while
`fly_first_draw_usec` additionally waits for post-draw. `home_to_ready_usec` includes
dwell; `home_dwell` records actual elapsed time and frame intervals. Preparation
snapshots and static engine allocation counts before/after dwell are additive fields;
static allocation is not process RSS or VRAM. The probe allows at most 7,200 process
frames and 60 seconds for the handoff and rejects cancellation, retry-ready rejection,
startup errors and unflyable sessions. An external timeout bounds blocking construction.
A paused first draw is not interactive readiness. Three cycles do not establish the
DT-12 soak or package gate.

Each cycle's `stage_backend_at_first_draw` snapshots the live fixed-wing session's
`stage_backend_status()` after that draw. Its status retains the requested backend, actual installed
`identity` and reason, including native binary/source/lock hashes when the session reports them.
Unavailable or malformed identities are explicit rather than inferred from a request. A reference
fallback therefore remains visible; review the actual identity for every sample that requires native.
The snapshot does not prove backend continuity later in flight, package qualification or physics parity.

`trim_cache_before_fly` / `trim_cache_after_fly` expose worker starts, adoption and cache
ownership. When Main supports overlapping preparation, `startup_preparation` records
acquisition, world construction and post-world setup durations plus worker counts.
`finish_setup_usec` includes any remaining wait, final validation and initial reset;
it is not pure worker time. Timings overlap and must not be added as independent costs.

After the last sample, the probe stops and awaits any Home preparation before freeing
its scene, then observes weak references to the
latest playback of each audio player. It allows up to one second for the mixer to
release them; this teardown is outside all loading timings. The additive `shutdown`
record reports audio elapsed time, tracked/remaining playbacks, preparation drainage and sidecar removal. A timeout
or sidecar removal failure marks the report incomplete and exits nonzero. Failures also
free the owned scene and remove successfully created settings; existing files are never
removed. This distinguishes asynchronous audio retirement from persistent retention;
it is not a general memory/RSS or production quit guarantee.

Run its isolated handoff, evidence, success/failure/retention and file-preservation checks with the
pinned engine on an unenrolled host or within an admitted headless session. On the owner's Windows
workstation, create a scratch directory on `F:` and set `TMPDIR` to it first, for example:

```powershell
$env:TMPDIR = 'F:/OpenRC/tmp'
python research/performance/test_loading_probe.py --godot .tools/Godot_v4.8-beta2_win64_console.exe
```

On Linux and Windows, the evidence fixture also exercises two staged Home/Fly handoffs headlessly,
after verifying its Godot user directory is in a private temporary profile. It skips that live route
on macOS and other systems until the harness can establish a private profile there. It verifies
plumbing, not first-draw timing or renderer behavior.

[Audio retirement evidence](../../docs/research/visual-quality-implementation/VQ-01c/loading/audio/README.md)
records the reproduction, external Godot finding and packaged lifecycle run.

`lake_geometry_probe.gd` compares the current lake renderer against an explicit prior
`lake_terrain.gd` source. Extract that file from the recorded pre-change revision outside
`app/`, preserve its `res://` dependencies, then run:

```powershell
& .tools/Godot_v4.7.2-stable_win64_console.exe --headless --path app --audio-driver Dummy `
  --script "$PWD/research/performance/lake_geometry_probe.gd" -- `
  --reference="$PWD/tmp/lake_terrain_reference.gd" --output="$PWD/tmp/lake-parity-new.json"
```

The probe hashes both sources and all returned geometry arrays, water placement/bounds
and triangle metadata. Eight alternating serial comparisons cover cold/warm default,
changed water level, bed, shoreline, bank and ground surface data. Changed lake inputs
deliberately retain their identity label to exercise content-based invalidation. Optional
`--candidate=<path>` checks a draft before integration. Timing covers CPU construction,
not render throughput; reject any mismatch or engine error. Retained results and the
bounded production cache contract live in [DT-11a evidence](../../docs/research/visual-quality-implementation/VQ-01c/loading/README.md).

## Complete callback CPU probe

From the repository root, after importing the app with the pinned Godot build:

```powershell
python research/performance/session_baseline.py `
  --godot .tools/Godot_v4.8-beta2_win64_console.exe `
  --out tmp/session-baseline-new --case trim
```

On Linux/macOS, pass the matching native Godot executable. Output must be new or empty.
Run alone on an idle host. The default is three alternating observer-on/off pairs for
Stik, P-51 and electric Timber, each with 2,400 warmup and 14,400 measured ticks.
This is **10 + 60 seconds of simulated time**, not the 10 + 60 wall-second native-render
qualification protocol. Neither the uncapped CPU loop nor a headless driver measures
GPU performance, display latency or a pilot circuit.

Omitting `--case` runs `trim`. Other explicitly selected fixtures are:

| Case | Workload and limitation |
| --- | --- |
| `trim` | Default trimmed flight, neutral raw stick demand; no autopilot or circuit |
| `maneuver` | Repeated bounded roll/pitch pulses through the real input-shaping path; synthetic workload, not high-load handling acceptance |
| `runway` | Supported runway start, throttle held at idle; wheel/contact cost, not a takeoff or landing |
| `lake` | Trimmed airborne start at NED `[110, 125, -10]`; an evolving trajectory, not a constant over-lake fixture |

`--aircraft=<catalog-id>` and `--case=<case>` can be repeated or comma-separated.
`--warmup-ticks=24 --sample-ticks=240 --repeats=1` is a smoke test only.
The fixed-wing probe rejects rotorcraft and unsupported runway starts (including the
current P-51 runway route). Failed cases
stay in the report; do not shorten a failing workload merely to claim it passed.

The detached session loads the production field, lake and scenery collision inventory.
It calls `FlightSession._physics_process(dt)` then `Simulation._physics_process(dt)`
exactly once per tick. This preserves the real input shaping, session checks, paused
guard, integrator, post-step collision and accepted-step callbacks without adding a
second physics implementation. No session enters the scene tree, so OS devices,
focus notifications and engine scheduling cannot change the declared input sequence.

`openrc-session-cost v2` records:

- Raw integer microseconds per tick, partitioned into the session/input callback and
  the simulation callback. The former includes session contact/health work, not just
  keyboard input. The simulation callback includes collision and synchronous signals.
- Setup phases for data loading, collision construction, aircraft preparation and
  environment/reset. These exclude rendering and **are not Home/Fly loading times**.
- Exact requested/completed tick counts, one input read per accepted tick, world
  identities, engine/CPU identity and failure reason.
- The requested and installed backend, solver and aircraft hashes, and a SHA-256
  fingerprint of the typed, length-delimited body/previous/auxiliary/continuous
  arrays, effective inputs, loads and modes at the initial boundary and every
  warmup and sample tick. This is not complete checkpoint/event equality or
  independent physical validation. Historical v1 reports remain readable but
  cannot be used for backend comparisons.

Clock reads bracket only the two callbacks. Array retention, guards and fingerprints
are outside each per-tick interval but inside `measured_wall_usec`. Observer-off uses
the same trajectory, guards and fingerprints with no per-tick clocks/arrays. Paired
total-loop differences estimate incremental instrumentation cost and host variation;
they are not a claim of exact observer overhead or a speedup. Negative differences
remain visible. Do not subtract a noisy overhead estimate from individual ticks.

The runner retains raw reports/logs, command lines, engine hash, Git commit/status and
dirty/untracked code hashes. It rejects nonzero exit, engine errors even with exit zero,
timeouts, incomplete ticks, malformed samples and mismatched pair identities. It uses
nearest-rank percentiles and keeps aircraft/case distributions separate. Stop on faults;
never bypass a pause/crash, weaken numerical guards or re-record goldens to finish a run.

### Production native/reference and native build comparisons (NK-3)

Install a verified native stage using the [NK-3 build procedure](../native-kernel/README.md#normal-flight-backend-selection).
The original Linux x86_64 qualification covers the stock Ugly Stik. ABI 2 implements capability-based
fixed-wing and helicopter admission; its current release limits are recorded in the
[native-kernel guide](../native-kernel/README.md). This probe measures fixed-wing sessions;
helicopter coverage requires its separate session checks. Use a fresh output directory, the
pinned executable, and a quiet host:

```sh
python3 research/performance/session_baseline.py --godot "$(app/get-godot.sh)" \
  --out tmp/nk3-before --aircraft jensen-das-ugly-stik-60 --case trim,maneuver,runway \
  --warmup-ticks 600 --sample-ticks 2400 --repeats 3 --compare-backends
```

The runner alternates the reference/native order and collects per-callback stopwatch
samples for both. Each session selects the backend before setup. A native run fails if
the installed backend falls back, changes, or its stage/context counters do not cover
every warmup and sample tick. Each pair requires equal fingerprints, complete ticks,
input counts, solver/aircraft/world and machine identities. Native binary and C++ source
hashes must match the installed receipt and current sources; application code/text data,
probe and engine identities must remain unchanged during the campaign. Fingerprint and
backend/counter checks run outside each stopwatch and can perturb subsequent samples.

For an actual Linux package, add `--release-executable` and set `--godot` to its exported executable.
The runner uses the fixed embedded probe through the ordinary application entry point, checks the executable
and sibling-library hashes before/after each run, and requires a package identity and completion marker.
It never substitutes a different main scene or a diagnostic executable. Keep the source probe identical to the
embedded one. See [package commands and qualification](../native-kernel/README.md#linux-release-packages).

The guard verifier defaults to reference-only and also runs on systems without the
optional library. On Linux, after installing a verified native library, include native
fallback and tick-coverage checks using a new output directory:

```sh
python3 research/performance/verify_session_probe.py --godot "$(app/get-godot.sh)" \
  --out tmp/nk3-probe-guards --native-guards --trim-guards
```

The native checks require the staged library and reuse the imported asset cache; their
absent and stale library cases use disposable project metadata and copies of the native
receipt/library. They never mutate the installed files. With both guard
options the verifier also compares the solved start and trajectory for a
production-trim runway launch on the reference and native backends.

To compare two verified native builds, retain the first campaign and its raw reports,
build and install the candidate, then repeat the command with a new output directory.
Compare the two completed campaign reports:

```sh
python3 research/performance/session_baseline.py --compare-campaigns \
  tmp/nk3-before/session_baseline.json tmp/nk3-after/session_baseline.json --out tmp/nk3-comparison
```

The comparison reopens and hashes raw reports, validates each pair, and rejects changes
to the reference trajectory, workload, application sources, engine, probe, machine or
native ABI/lock. Only native source and binary identities may differ. Campaigns occur
in separate blocks, so drift and other host activity can bias before/after results;
neither this test nor a headless result qualifies 1080p rendering or physical realism.
Mac release comparisons require the same linked native and reference bundle
identities. Different Mac release bundles are deliberately refused because the
reference identity includes native artifacts; `--compare-campaigns` cannot qualify
two separately packaged Mac candidates. Use the same bundle's reference/native
`--compare-backends` study, or a separately scoped source-mode before/after study
whose existing comparability checks pass. Repeating the command with a new bundle
does not relax those checks.
`--physics-backend=native` instead runs the normal observer-on/off study with native;
the default remains `gdscript_reference`.

Use `--compare-identical` for an A/A control: both roles use the selected backend
with observation enabled, in alternating a/b order. For an experimental Mac
source install, for example:

```sh
python3 research/performance/session_baseline.py --godot "$OPENRC_GODOT" \
  --project "$PREPARED_APP" --out tmp/mac-source-aa \
  --aircraft jensen-das-ugly-stik-60 --case trim --physics-backend native \
  --experimental-native-macos --compare-identical \
  --warmup-ticks 2400 --sample-ticks 14400 --repeats 5
```

This writes the separate `session_identical.json` format
`openrc-session-identical-campaign v1`. It reports paired callback-mean ratios
and absolute differences as variation, with the same completion, fingerprint,
native-coverage and artifact guards. Existing backend-campaign readers refuse
this format. A/A does not establish a speedup or an acceptance threshold; retain
its raw reports and the observer-on/off controls without subtracting noise from
individual ticks. The ordinary observer and backend report formats are unchanged.

Without a battery option, the probe retains its historical `Catalog.entry(id).data`
selection, which can be ideal supply rather than Home's finite-pack default.
`session_baseline.py --battery=ideal|pack` explicitly selects an available catalog
mode. For example, `--aircraft=stik-electric-6s --battery=pack` selects the finite
6S pack; `--battery=ideal` selects its ideal supply. Reports bind the mode, data
path and hash, and actual dynamic/pack flags. Unsupported combinations refuse.
Keep the modes separate: timings for one do not establish the other.
The fixed release-session probe also accepts explicit `--trim-profile=reference|production`;
production requests and verifies the 0.5 cruise trim before placement. On a runway
the pilot throttle still starts at zero. Native macOS ARM64 requires the opted-in
stock domain guard. The probe checks that this Mac guard stays absent on Linux
and Windows x86-64 and on the reference backend. Omitting either option retains
the historical probe defaults. The release host validates both values before invoking
the fixed probe, and retained Mac backend campaigns bind the exact command and results.

### FlightAudio sound-speed accessor microprobe

`sound_speed_probe.gd` instantiates and freezes the production `main.tscn` flight scene for Stik,
Extra and P-51, checks exact equality between the full audio snapshot and the direct
sound-speed accessor at each accepted atmosphere, then times nine alternating batches
of 150 calls per method. Its JSON retains every batch, engine version, and SHA-256
identities for the probe and relevant source files. It records the display server and
scopes timings to these per-call CPU methods on a frozen real scene; it does not measure
full callback or native-frame cost. Nine batches support a median screen, not a stable
tail percentile.

```powershell
$Probe = (Resolve-Path research/performance/sound_speed_probe.gd).Path
$Out = Join-Path $PWD 'tmp/engineering-perf/cpu/sound-speed-new.json'
& .tools/Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy `
  --path app --script $Probe -- "--output=$Out"
```

The output parent must exist and the destination must be new.
[Dated CPU batches, native comparison and verification limits](../../docs/research/visual-quality-implementation/VQ-01c/game-engineering-2026-10-24/README.md).

## Native frame evidence

For neutral keyboard collection with a connected radio, explicitly select the
keyboard through `ControllerService` before attaching the normal session. The
[retained lake bootstrap](../../docs/research/visual-quality-implementation/VQ-07/planar-lake-2026-10-22/README.md#native-keyboard-cost-screen-2026-10-22)
demonstrates this without changing saved preferences or bypassing focus-loss
pause. Such a workload does not establish pilot-flight acceptance. Reject paused
runs and overlapping GPU processes; keep exclusions and minimum-run gates visible.

Frame reports also record `session_at_report`: the session's display
`pause_reason`, active hold names, crash-presence flag and window focus at the end
of collection. A hold may have an empty reason; a focus-triggered simulation pause
may have no session reason. These fields do not establish pause history or prove
which event caused a pause. The reducer retains and type-checks this optional
context; older reports show `null`. Eligibility still uses the existing paused,
fault, input and raw tick/time gates. [Producer checks and limits](../../docs/research/visual-quality-implementation/VQ-07/planar-lake-2026-10-22/README.md#engine-lifetime-attribution-and-session-context-2026-10-22).

### CPU, GPU and memory diagnosis

For OS process RAM, system memory pressure, process I/O and project disk usage,
use the [resource and storage tools](../../tools/godot/README.md#process-ram-io-and-storage-pt1h-r4).
These complement the engine allocation counters below.

Add `--frame-diagnostics` after Godot's `--` to the existing `--frametimes` command
to retain root-viewport render CPU/GPU timings, global render setup CPU time,
Godot-tracked memory/resource/orphan-node counters and observer polling cost.
The mode is off by default and does not modify simulation state. Example from
the repository root, with a new output directory and the Windows console engine:

```powershell
$run = Join-Path $PWD ('tmp/frame-diagnostics-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $run | Out-Null
$godot = (Resolve-Path '.tools/Godot_v4.8-beta2_win64_console.exe').Path
python tools/godot/run_checked.py --out-dir "$run/checks" --timeout 100 -- $godot --path app --audio-driver Dummy --resolution 1920x1080 --windowed --max-fps 60 -- --scripted --frametimes="$run/run-1.json" --warmup=10 --t=60 --frame-diagnostics --frametimes-max-frames=60000
$captureExit = $LASTEXITCODE
$log = (Get-ChildItem "$run/checks" -Directory | Select-Object -First 1).FullName + '/engine.log'
python research/performance/frame_diagnose.py --report "$run/run-1.json" --log $log --out "$run/diagnosis.json" --budget-ms 16.667 --top 10
if ($captureExit -ne 0 -or $LASTEXITCODE -ne 0) { throw "Capture or diagnosis failed; retained evidence: $run" }
```

`--scripted` is a repeatable rendering workload, not active flight or an exact
physics replay. Omit it to investigate a controlled physical flight. Use the
matching native engine on Linux/macOS. Headless runs retain counters but explicitly
report render timing unavailable. macOS Compatibility timing is conservatively
disabled. Viewport timing is shared through
[`render_timing_lease.gd`](../../app/render/render_timing_lease.gd): the observer, the
debug bridge probe and GOD TEST each hold a lease, and timing stops only when the
last one ends. Standalone capture tools that write the flag directly own their
process and must not run beside another observer.

Diagnostics metadata v2 adds a per-sample integer `render_gpu_status` with the
codebook in `frame_diagnostics.render_gpu_status_codebook`: 0 `not_measured`,
1 `zero_ambiguous`, 2 `positive_freshness_unverified`, 3 `invalid_reading` (raw
value recorded as 0.0). No code means a fresh GPU result: the stock viewport timer
returns a cached last reading with no completed-frame identity or age, so it cannot
drive dynamic resolution. The diagnoser counts the codes, labels positive polls
`positive_freshness_unverified` even with observed render progress, and refuses a
report with unknown codes or codes that contradict `render_gpu_ms`. v1 reports
remain readable without the column.

Every new frame report also records render-server draw progress and main-window
drawability, including the first measured interval, without requiring
`--frame-diagnostics`. `render_progress` is separate from `complete`: a complete
headless or non-drawing stream remains valid data but cannot qualify rendered
performance. The native reducer and grass profiler require progress through all
sampled intervals; counter resets, skipped draws and hidden-window samples refuse
that gate. Historical reports without these fields remain readable as unknown.
These counters do not establish GPU completion, main-viewport pixels or actual
presentation. The diagnoser preserves raw GPU polls while marking them unverified
when render-progress evidence is missing.

For a bounded Mac campaign, the existing `/usr/bin/caffeinate -di <runner-command>`
can hold idle display/system-sleep assertions for that command's lifetime. Record
its use and keep the test window visible; an assertion does not establish drawing
or presentation. This avoids changing persistent power settings. [Apple implementation](https://github.com/apple-oss-distributions/PowerManagement/blob/main/caffeinate/caffeinate.c).

`--frametimes-max-frames` bounds retained samples: default 60,000, range 1–120,000.
It requires `--frametimes`, as does `--frame-diagnostics`. Warm-up frames do not
consume the limit. Hitting the limit writes an incomplete prefix and exits nonzero;
shorten `--t` or choose a larger limit. Exact completion on the last allowed frame
succeeds. This default v2 mode has a 300-second duration bound. Use a fresh frame
JSON path: the legacy v2 writer still accepts replacement of an existing path.

### Geometry-audit follow-up (VQ-01c / VQ-06b, 2026-11-09)

Frame reports now retain `scene_at_report`: the installed landscape, collision-world
status/hash, built scenery tier, detailed-tree count and meadow inventory, separately from the
currently requested Scene detail and live viewport LOD threshold. A changed preference
can describe the next world; these endpoint observations do not establish settings
or visibility history. Runtime provenance now includes `scenery/` and `landscapes/`;
its declared source scope still does not inventory every imported asset or driver.

`native_summary.py` rejects campaigns mixing aircraft, case, engine, renderer/driver,
adapter, resolution, recorded source hashes, installed worlds/tiers, LOD, reconstruction,
AA, effective shadows/grass or camera configuration, including mixed known/unknown fields. It ignores changing
camera poses and autozoom's terminal FOV. Fixed-camera FOV must match. Historical
all-unknown metadata remains readable for the existing numeric gate.

Add `--require-1080p` to the existing reducer to require both recorded window size and
the scoped render-target estimate to be 1920×1080, a named native adapter/renderer, runtime source hashes
and an identified installed world. The usual active-flight, rendering, pacing,
duration and three-run gates still apply. Software rendering and incomplete legacy
context cannot pass this additional gate. The legacy `window` and `camera.viewport`
fields describe the logical canvas; `window_size_at_report` records the separate
DisplayServer window size. The output estimate comes from `Reconstruction.describe()`
with scope `viewport_render_target_estimate_v1`; it does not prove physical drawable
or presentation pixels. The sustained fixture also checks dimensions throughout
sampling; live-input endpoint metadata does not establish that history.
The gate covers only the measured workload;
the full aircraft/view/lighting matrix and hardware acceptance remain separate.

Use the active-flight fixture below for a complete-session baseline, with
`--resolution 1920x1080 --windowed`. Preserve its full checked receipts and source
hashes. A scripted camera fixture remains a rendering diagnostic. Retained local
checks and measurements: [geometry-audit evidence](../../docs/research/visual-quality-implementation/VQ-06b-scene-detail/geometry-audit-20261109.md).

### Repeatable active flight (DT-MAC-03)

`sustained_flight.gd` reuses the existing companion circuit pilot through the
player session's normal rate-limited keyboard input. Its legacy reference route
flies the Stik at Club in calm weather, starting from the accepted 15 m/s airborne
trim with seed 20261021. The production session retains automatic 240 Hz physics; the
fixture does not reposition the aircraft or manually step the solver. It selects
native reconstruction and 4x MSAA, redirects accident/controller files beside
its receipt, and labels the route `benchmark-input-circuit`.
Frame and receipt outputs and their sidecars must be fresh, distinct absolute
paths outside `app/`, with existing directories and no `.` or `..` path
components. The fixture refuses symbolic links or junctions in the project or
output directory ancestry rather than assuming their targets; use real paths
(for example `/private/tmp` instead of macOS `/tmp`). This prevents outputs from
entering the visible source inventory. It is not a concurrent-filesystem guard.
The optional Godot path regression in `test_native_summary.py` runs when
`OPENRC_SUSTAINED_TEST_GODOT` names a Godot editor binary and the project has been imported.

For the named M1 built-in-display campaign, after importing and freezing the
source, authoring inputs and imported resources, use a fresh directory:

```sh
run="$PWD/tmp/sustained-new"
mkdir "$run"
godot="/absolute/path/to/Godot.app/Contents/MacOS/Godot"
OPENRC_CLOUD_SHADOW_MAP=0 /usr/bin/caffeinate -dis python3 tools/godot/run_checked.py \
  --resources --resource-interval 1 --resource-max-samples 2500 \
  --out-dir "$run/checks" --timeout 2100 -- "$godot" --path app \
  --resolution 2560x1600 --windowed --always-on-top --disable-vsync --max-fps 0 \
  --rendering-method gl_compatibility --rendering-driver opengl3 \
  --script "$PWD/research/performance/sustained_flight.gd" -- \
  --frametimes="$run/run-1.json" --sustained-receipt="$run/health-run-1.json" \
  --warmup=30 --t=1800 --view=pilot --autozoom=0 --scene_detail=medium --sustained-hash
capture_status=$?
cp "$run/checks"/*/engine.log "$run/run-1.log"
cp "$run/checks"/*/report.json "$run/checked-run-1.json"
```

For a matched Mac source-editor backend pair, add
`--sustained-backend=gdscript_reference` or `--sustained-backend=native` and
`--experimental-native-macos=true` after the final `--`. Keep the single
`--sustained-hash` already present in the example. Both roles require the same
verified installation and enabled observation. The `openrc-benchmark-health v2`
route selects the production 0.5-throttle airborne trim; its solved airspeed is
bounded by the actual trim search, not fixed at 15 m/s. It records the full
solved-start hash, installation and backend identity. Every accepted native tick
and checkpoint must retain the actual Mac domain guard and context/stage coverage;
the reference role must remain reference. Run
`python3 research/performance/native_summary.py --compare-circuit <reference.json> <native.json> --out <new-summary.json>`
to revalidate both reports and match their start, scenario and complete 6,000-tick
state/input windows. A fallback, missing guard or unmatched window is not a native
pass. Observation itself adds work and must be included in timing interpretation.

Automatic source admission requires five matched short pairs and three matched
30-minute pairs as inputs to the [marker generator](../native-kernel/README.md#experimental-macos-arm64).
Those are required evidence, not a claim that the current candidate has completed
them. The legacy `openrc-benchmark-health v1` reference and v2 production-trim
receipts describe different workloads and must not be combined.

Use the resource tool's pinned Python environment. Optional
`--host-state-helper <frozen binary>` belongs before the runner's `--`; follow
the [native helper build and observation contract](../../tools/godot/README.md#optional-macos-host-state-companion-dt-mac-02e).
Keep the window visible and focused. The viewport request does not independently
prove physical presentation pixels. Preserve the checked exit status and all
sidecars, then apply the long-capture reducer minima below. Three independent
runs per role and matched settings remain required; a short preflight is not a
sustained result. Uncapped throughput and the separate 60 Hz pacing target are
different claims.

The bounded health receipt binds the frame report, stream, source and scenario
identities. It rejects observed crashes, contacts, pauses, holds, faults, lost
focus, changed input/physics ownership and missing accepted ticks. The frame
collector separately checks drawability and render progress. The fixture stays
alive for at least 2.5 seconds after sealing the frame report so the 1 Hz resource
sampler can bracket its endpoint; verify the actual clock alignment afterward.
After writing the health receipt, the fixture detaches and frees the flight, then
waits up to 250 ms (checked once per process frame) for weakly observed audio
playbacks to retire. `SUSTAINED_FLIGHT_AUDIO_TEARDOWN` reports `observed_released`
or `timeout`; a timeout also emits a warning. The observations cover at most the
playback exposed by each player, not every server-owned object, and do not prove
the process leak-free. Teardown follows timing and keeps the capture's exit code;
an outer runner may separately treat warnings as errors.
Predeclare the circuit envelope and inspect the retained 1 Hz trajectory over
the measured interval. Endpoint health alone cannot establish the whole flight.

Each fixture receipt hashes the visible application resource tree before and after
the capture, including scripts, shaders, assets, import recipes and `project.godot`,
plus both fixture scripts. Hidden engine caches and linked files are not part of this
source identity; a linked input causes refusal. Keep the separately frozen imported
resources, engine and hardware identities. Hashing occurs outside the timed sample.
The reducer requires the expanded source scope; older receipts lacking these fields
are ineligible under the new gate, not proof their historical measurements were wrong.

Set `OPENRC_CLOUD_SHADOW_MAP` explicitly to `0` or `1`; the example selects the
analytic baseline. `OPENRC_CLOUD_SHADOW_MAP_GROUND` and `_SKY` can independently
override it with `0` or `1`. An unset global is admissible only when both paths
have explicit overrides. The receipt records the raw settings, requested modes,
live consumers, required seeds, sampled bake results and an interval change counter.
It also records the counter before and after the first and final diagnostic snapshots,
the preceding-frame counter and the first observed change, if any. The reducer
requires these records for new acceptance; a missing record is not evidence of stability.
Every enabled mode must have a live consumer whose tile is ready before the first
sample and remains stable through the seal; pending, failed and analytic fallback
states are ineligible for that enabled configuration. `ready` means a validated tile
is bound to that material, not that displayed pixels or all weather-layer lookups
used the cache: layers with different seeds can still use analytic noise. A bake's
sample checks are not full image or target-hardware qualification.

The receipt also records the requested and bound `OPENRC_CLOUD_DENSITY_BOUNDS`
variant (`off`, `three` or `two_three`). These are separate workload identities;
the experimental variants require their own numerical, visual and hardware evidence.

`--sustained-hash` retains independent 6,000-tick hashes of accepted state,
inputs, auxiliary state and modes. Compare identical tick windows and full
scenario/collision identities on the same host; matching partial windows with
different endpoints is invalid. Hashing and health observation have a cost.
`--sustained-observation=off` retains the same pilot and normal input path but
disables the accepted-tick audit; it refuses hashing and is always ineligible
for flight qualification. Use it only as a separately checked overhead control.
Embedded elapsed counters do not establish whole-observer overhead.

`--sustained-diagnostic-ticks=<1..432000>` is an explicitly non-timing trajectory
check, normally with headless Godot `--fixed-fps 30`. Its wall-time frame stream
is deliberately incomplete. It cannot qualify FPS even when the trajectory
receipt completes. Native timing admission additionally checks the matching
runner command, because Godot consumes some engine flags before exposing them
to GDScript. This technical fixture does not establish normal Home/Fly routing,
package delivery, physical fuel endurance or pilot acceptance.

For DT-MAC-03b attribution sweeps, `--sustained-render-scale=<0.25..1>` keeps
Native bilinear scaling and lowers only the 3D input scale. `--sustained-msaa=<0..3>`
selects `Viewport.MSAA` (0 off, 1 2×, 2 4×, 3 8×). The receipt records them as
`scenario.render_override`, and the applied viewport/policy as `effective_render`.
`native_summary.py` requires explicit checked `--rendering-method` and
`--rendering-driver` values matching the observed renderer. It checks requested
reconstruction, provider, scale, MSAA and window/viewport dimensions against the
frame report and observations from the frame before sampling through the seal,
and refuses fallbacks or changes. The receipt must show contiguous observations
for every retained frame and a preceding process-frame bracket. A deferred seal
can sample the last retained frame again; its state is compared without counting
it as a new frame.
An explicit temporal MSAA request must be zero. The current MetalFX policy reports
execution as unknown, so it cannot meet effective-provider acceptance until an
independent execution observation is available. Renderer policy and viewport
properties alone do not prove displayed output. These per-frame observations add
measurement overhead; retain them in both roles and compare observer cost separately.
The reducer treats differing effective settings and overrides as different benchmark scenarios,
so a campaign cannot pool them with each other or with default captures.
For example, append `--sustained-render-scale=0.75 --sustained-msaa=1` after
the fixture's other user options. A sweep is a screening diagnostic: the frame
report distinguishes `logical_canvas_size` from the estimated `output_size` and
the scaled `nominal_3d_size`.

The technical fixture still requests Native by default; it does not exercise the
player's Auto default. To observe Auto explicitly, add `--sustained-reconstruction=auto`.
The receipt records `auto_selected` and the scoped viewport output-size estimate
used for that selection; the window size is recorded separately and can differ.
All reconstruction modes record the window, visible canvas and output and nominal
input estimates through the sample under `per_frame_viewport_estimate_v1`. The reducer
accepts Auto selecting Native only when these records and the frame report agree.
Auto selecting MetalFX remains ineligible while execution is reported as unknown.
New reconstruction reports distinguish `logical_canvas_size` from `output_size`
with scope `viewport_render_target_estimate_v1`; CanvasItems scaling can make
these differ. `nominal_3d_size` uses the pinned renderer's positive-size truncation
and remains a scaled viewport estimate, not an SDK execution or allocation query.
The reducer validates both sizes and their scopes. Older receipts remain readable,
but those missing per-frame dimensions, contiguous-coverage provenance or the Auto
selection scope cannot satisfy the current gate.
Missing dimensions are reported as `legacy_unobserved` or `legacy_auto_window_canvas_only`.
Those size properties do not independently prove physical drawable or presentation
pixels, and the fixture does not establish the normal Home/Fly preference path.

Two further options remove or alter visible work for GPU attribution. With
Godot's `--gpu-profile` engine flag, they price individual materials or stages.
`--sustained-hide-shader=<name>[,...]` hides geometry drawn with
`<name>.gdshader`, rescanning every 60 frames for streamed chunks.
`--sustained-shader-param=<shader>.<param>=<number>[,...]` forces a uniform on
every material of that shader, including the `WorldEnvironment` sky material, writing only on
change and keeping the uniform's int or bool type.
The receipt records hidden instance counts, the pre-override values and the
read-back values. `native_summary.py` refuses both options and `--gpu-profile` for
performance qualification; profile runs are diagnostic even without an override.

### Long continuous captures (DT-MAC-02b)

Add the bare `--frametimes-stream` flag to opt into `openrc-frametimes v3` and
`<report>.frames.jsonl`. The report and sidecar must both be new; the v3 writer
checks the report path again at finalization. Use a unique output directory owned
by one writer. The existence check followed by file creation is not an atomic
no-overwrite guarantee against a noncooperating concurrent writer, including for
the sidecar. Warm-up is
0–3,600 seconds; sample duration is greater than zero and at most 3,600 seconds.
The stream defaults to 500,000 sampled frames; `--frametimes-max-frames` can set
1–1,000,000. Its sidecar has a 256 MiB hard cap and holds at most 512 frames per
chunk. The collector retains two bounded float64 timing series for exact reported
percentiles, with at most 64 numeric metrics and 128 characters per metric name;
the report does not embed the full per-frame arrays. Warm-up frames do not consume
the frame limit. Default v2 options and short-report fields are unchanged.

For example, after installing and identifying the matching native Mac editor,
use a new empty output directory and the repository's checked runner:

```sh
run="$PWD/tmp/long-frame-example"
mkdir "$run"
trial=run-1
godot="/absolute/path/to/Godot.app/Contents/MacOS/Godot"
python3 tools/godot/run_checked.py --out-dir "$run/checks/$trial" --timeout 2100 -- "$godot" --path app --audio-driver Dummy --resolution 1920x1080 --max-fps 60 -- --scene_detail=medium --frametimes="$run/$trial.json" --frametimes-stream --warmup=30 --t=1800 --frame-diagnostics
capture_status=$?
cp "$run/checks/$trial"/*/engine.log "$run/$trial.log"
python3 research/performance/frame_diagnose.py --report "$run/$trial.json" --log "$run/$trial.log" --out "$run/diagnosis-$trial.json" --max-input-bytes 320MiB --budget-ms 16.667
python3 research/performance/native_summary.py --input "$run" --out "$run/summary-$trial.json" --minimum-warmup-s 30 --minimum-sample-s 1800
```

Retain `capture_status` and the checked runner's report. The summary defaults to
three individually eligible runs, so one valid run does not pass its campaign
gate. Keep the directory, set `trial=run-2` then `trial=run-3`, and repeat the
capture/reduction commands under matched conditions. Each trial needs a fresh
report, log and checked-output parent; do not retry into an earlier trial's paths.
The explicit duration options enforce 30 seconds of warmup and at least 1,800
seconds per eligible run. Omitting them retains the historical 10/60-second
defaults; a short-run campaign cannot establish a 30-minute soak.
The command is a direct flight route and bypasses normal Home preference
selection; record effective settings and test the actual Home-to-flight product
path separately. Dummy audio does not qualify audio output. A requested 1080p
window does not prove 1080p drawable pixels on a Retina display. Mac launch,
rendering, performance, thermal and packaging remain unverified by these changes.

Chunks carry sequence and frame offsets, monotonic wall intervals/endpoints,
engine deltas and all recorded metrics. Completion writes a trailer; the report
records the sidecar byte count, SHA-256, chunk/frame counts and first/last
metric endpoints. `native_summary.py` and `frame_diagnose.py` validate the sidecar,
continuity, schema, hash and completion before using it. Other report consumers
and trailer workflows are not qualified for v3. A clean early exit, frame cap, byte cap or write
failure is incomplete; an abrupt termination can leave only a prefix without a
trailer or report. Do not treat a recovered prefix as a completed soak. The hash
detects accidental changes, not who produced the files.

One worker can encode a detached full chunk while sampling continues. The app
thread drains it before the next full chunk or orderly close, encodes any final
partial chunk and owns ordered writes, flushes and hashing. A busy worker pool
can delay that drain. The report's `stream.write_calls`, `write_total_usec`,
`write_max_usec` and `write_timing_scope` include encoding and synchronous file
work. They exclude queue time and sampling. `rejected_frames` and `unstored_frames` identify
known loss; a complete report requires zero of each. Compare otherwise matched
observer-on/off runs before drawing performance conclusions. `observer_poll_usec`
only measures diagnostic polling, separately from chunk writes.

`frame_diagnose.py` applies its existing `--max-input-bytes` limit to report,
sidecar and log together. Its default is 64 MiB; larger captures need an explicit
limit, up to 1 GiB. The shared stream reader separately limits retained numeric
arrays to 128 MiB and rejects oversized inputs rather than dropping data. The
native summary reads stream chunks under the same stream caps. Historic v2 reports
remain readable without a sidecar.

The offline diagnosis reuses the native report validator, requires the matching
process log, and reports budget overruns, contiguous bursts, worst-frame indices
and timestamps, accompanying counters, and memory start/end/peak changes. It
preserves errors and warnings with log context. `--budget-ms` is an explicit
investigation threshold, not an automatic performance acceptance gate.

`sustained_resources.py` reduces checked process counters to polls strictly inside
the measured flight window. It reports CPU core-seconds, clock and poll-boundary
uncertainty, omitted edges, sampled RSS and available host context. CPU covers the
whole Godot process, including benchmark observation; it is separate from the
headless callback stopwatch. The reader does not add an admission gate or qualify
GPU, energy or performance gains.

Add `--window-seconds 300` to also summarize polls inside the first and final
five minutes of a measured flight. The capture must contain at least 600 seconds
of measured flight; shorter captures report these windows as unavailable. Each
window retains its own clock uncertainty, omitted edges and sampled host context.

```sh
python3 research/performance/sustained_resources.py \
  --run "$reference/run-1.json" --run "$native/run-1.json" \
  --out "$new_resource_summary"
```

Retain each run's frame stream, health receipt, copied checked report and log,
plus the original `checks/godot-*/` directory with `report.json`, `engine.log`,
`resources.json` and `host-state.jsonl`. The copied report must equal its original;
the reader verifies telemetry hashes, capture/process identity and clock evidence
without rewriting receipts. Missing host channels stay unknown. Memory peaks are
sampled, and thermal/low-power transitions near uncertain boundaries remain
visible. The focused reader tests run with
`python3 research/performance/test_sustained_resources.py`.

Reducer limits: `--top` defaults to 10 (1–1,000); `--max-input-bytes` defaults to
`64MiB` combined report/sidecar/log input (maximum `1GiB`, plus one overflow-detection byte).
It refuses an existing diagnosis destination. Exit 0 means valid source data,
1 means invalid/missing/incomplete data, engine errors or invalid observer readings,
and 2 means invalid options or output failure. Warnings remain visible without
failing. Budget overruns are observations even with exit 0. The caller must supply
the matching log; hashes identify those files but do not prove their association
or process exit status. Preserve the checked runner's exit status separately.

Interpretation matters:

- Render CPU time excludes scripts and physics; global setup time is separate.
  Root-viewport GPU time excludes other viewports. These channels must not be
  summed with wall-frame or broad process CPU time.
- Render timer queries refer to previously available rendering work; GPU results
  may lag. Same-index counters are context, not proof of a hitch's cause. Zero GPU
  readings mean unavailable-or-zero, never a demonstrated free GPU frame.
- Memory figures are engine-tracked allocations/estimates, not process RSS or
  available VRAM. Growth and orphan counts suggest a repeatable lifecycle probe;
  they do not establish a leak.
- `observer_poll_usec` measures diagnostic polling/merge work only. It excludes
  retention, report writing and driver instrumentation cost. Measure performance
  separately with the observer off before accepting an optimization.

For deep attribution, use Godot's existing [Profiler and Visual Profiler](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/debugger_panel.html),
or its `--gpu-profile` engine flag (before `--`, confirmed in the pinned engine's
`--help`). Keep GPU/API validation in a separate debugging session. The
[RenderingServer timing reference](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html#class-renderingserver-method-viewport-get-measured-render-time-gpu)
and [Performance monitors](https://docs.godotengine.org/en/stable/classes/class_performance.html)
define measurement scope and platform/build limitations. No new profiler or
plotting dependency is required.

### Capture without the additional observer

Use the existing app logger, with one foreground flight at a time:

```powershell
& .tools/Godot_v4.8-beta2_win64_console.exe --path app `
  --audio-driver Dummy --resolution 1280x720 --max-fps 0 -- `
  --frametimes=C:/absolute/new/run-1.json --warmup=10 --t=60
```

This control uses the shipped uncapped engine setting with normal VSync. Retain
`--max-fps 60` as a separately labelled capped comparison when reproducing earlier
campaigns; never pool the two. The [2026-10-21 release comparison](../../docs/research/visual-quality-implementation/VQ-01c/pacing-2026-10-21/README.md)
shows why the distinction matters on this host. The diagnostic example above
deliberately uses the historical capped condition.

New frame reports record `max_fps`, `vsync_mode`, display server, screen index and
reported refresh rate at collection end. These are settings/observations, not
continuous configuration tracking or physical-display qualification. A headless
VSync enum does not imply presentation; its screen/refresh values are -1.
The reducer rejects mixed caps/modes, mixed known/unknown configuration and
partially specified configuration at campaign level. Historical reports lacking
both fields retain numeric compatibility with `pacing_configuration_complete=false`;
unknown never means uncapped. Keep their checked command lines as separate evidence.

Frame reports and capture sidecars also record `render_settings.lake_reflections`:
normalized environment request, installed `mode` (`absent`, `probe`, `planar`),
`planar_active_at_report` and `capture_size_at_report`. The installed path comes
from the scene; requesting planar in Standard still reports `probe`. Activity
and size are end snapshots, not continuous visibility/cost measurements. A
temporarily inactive planar helper remains installed in `planar` mode.
The reducer rejects malformed descriptors, mixed installed modes and mixed
known/missing modes within a campaign. All-historical missing modes retain
numeric compatibility with `lake_reflection_configuration_complete=false`;
unknown does not mean probe or qualify a reflection configuration. Equal modes
alone do not establish equal workloads. [Reproduction and native checks](../../docs/research/visual-quality-implementation/VQ-07/planar-lake-2026-10-22/README.md#reflection-measurement-identity-2026-10-22)
retain the mixed-mode failure and correction.

Retain combined stdout/stderr as `run-1.log`, repeat with new filenames, and record
display refresh, VSync, power plan, driver and source/package identity. Dummy audio
excludes output-device acceptance. A process-cold launch says nothing about GPU cache
temperature. Focus loss must keep its normal pause behavior; never suppress it to
obtain a passing number. `complete=true` in the frame logger means collection completed,
not that the aircraft advanced throughout the sample or the process exited cleanly.

Native reductions use first-to-last sampled frame endpoints for simulation/wall ratio,
excluding the first sampled interval from both sides. A paused/scripted/disabled/faulted
run or an engine-error log cannot qualify active flight. Pacing and active-flight validity
are separate results. No native reduction closes hardware, pilot or physical gates.

## Verification

```powershell
python -m unittest discover -s research/performance -p "test_*.py"
& .tools/Godot_v4.8-beta2_win64_console.exe --headless --path app `
  --check-only --script ../research/performance/session_probe.gd
```

The probe stays outside `app/` and must be parsed/run explicitly. The Python reducers
belong to `research/test-tools.sh`; they do not require Godot or external dependencies.
Actual probe smoke/failure campaigns complement reducer tests; mock reports alone do
not verify production callback coverage. Dated results belong in
[VQ-01c evidence](../../docs/research/visual-quality-implementation/VQ-01c/README.md).

Run the real guard verification with a fresh output directory:

```powershell
python research/performance/verify_session_probe.py `
  --godot .tools/Godot_v4.8-beta2_win64_console.exe --out tmp/probe-guards-new
python research/performance/native_summary.py `
  --input tmp/native-runs --out tmp/native-summary-new.json
python research/performance/texture_inventory.py `
  --app app --out tmp/texture-inventory-new.json
```

Guard verification mutates disposable script copies outside `app/`: paused simulation,
missing input sampling, an exact stop boundary and an observer that changes controls.
Expected rejection is a passing guard check, never a successful performance sample.
The import inventory reads PNG/JPEG headers and text metadata, validates GLB chunk and
bufferView boundaries, and inspects embedded PNG/JPEG headers with streamed SHA-256.
Exact glTF core material references describe channel/color semantics; reuse ambiguity
is retained. External/data URIs and unsupported formats remain explicit gaps. Hashing
is capped at 512 MiB per image and per GLB; JPEG header scans are capped at 4 MiB.
It does not decode pixels, resolve runtime-built bindings or determine resident VRAM.
Multiple shader assignments in one
resource file produce unknown shader context rather than a guessed binding. No review
candidate means these checks found none; it does not establish that all assets are correct.

### Runtime texture inventory (VQ-02a)

Run `texture_runtime_probe.gd` with the pinned native renderer against a separate,
imported snapshot. Keep its sibling `texture_runtime_inventory.gd` beside it. Use a
pristine extraction for the static inventory: the editor import normalizes sidecars
and can extract embedded images. Record both identities, as in the
[VQ-02a evidence](../../docs/research/visual-quality-implementation/VQ-02a/README.md).

```powershell
& .tools/Godot_v4.8-beta2_win64_console.exe --path <snapshot-app> --audio-driver Dummy --script C:/DEVELOPMENT/OpenRCsimulator/research/performance/texture_runtime_probe.gd -- --output=F:/path/to/new-inventory.json --source-commit=<40-character-commit>
& .tools/Godot_v4.8-beta2_win64_console.exe --path <snapshot-app> --audio-driver Dummy --script C:/DEVELOPMENT/OpenRCsimulator/research/performance/test_texture_runtime_inventory.gd
python -m unittest research.performance.test_texture_inventory -v
```

By default the probe builds the fixed-day world and the catalog's fixed-wing visual
families off-tree. It starts no flight or node processing. It follows assigned stored
resources, mesh surface materials, MultiMesh resources, overrides, overlays, next
passes and scalar shader sampler defaults. Resource IDs are case-local; consumer
edges resolve through `resource_links`. Hidden, disabled and overridden assignments
are included: this is not an effective draw list. Resolved scenery options are recorded.

Texture records contain dimensions and, when available, the returned Image format,
compression flag, mip count, byte size and hash. These CPU image bytes are **not VRAM**
and must not be summed as resident memory. Viewport readback is excluded. Shader filter
hints remain in the static inventory; BaseMaterial3D filter/channel enums are recorded.
Home/UI, aircraft night kits, conditional weather, flight-only effects, rotorcraft/ground vehicles,
sampler arrays/global textures and deep containers remain outside this bounded probe.
Persistent campfire and club-lighting assignments are included even when disabled.
The observer reads one complete image at a time without a per-image allocation cap;
review asset sizes before extending the scene scope. The supplied commit is a provenance
label, not a verified checkout identity; retain separate archive/import hashes.

The fixture checks shared identity, MultiMesh and material overrides, shader defaults,
mip byte counts, repeated-scan equality and unchanged assignments. Both probes refuse
existing output files. Image readback requires a native renderer. Capture stdout
**and stderr through process exit**: the current world probe reports two GL texture
teardown warnings even though it writes a repeatable inventory and exits zero.

#### One stock appearance (VQ-02-SK0)

Append `--vehicle=mt8-bisonte --skin=azul_glaciar --tier=low` to the probe's
user arguments for a single off-tree Home model. Use the selectable vehicle or
variant ID and the [Home build ID](../../app/app_state/home_paints.gd). Omit
`--skin` for the first stock choice, including the blimp's named default.
Unknown vehicles, skins and tiers fail. The tier accepts `low`, `medium`,
`high` or `scene` (default). Player archives and history are excluded.

This produces a schema 2 report in place of the default schema 1 world survey.
`build_options` records the request, Scene detail and Aircraft detail.
`cases[0].skin_quality` records the resolved tier. Join each
`inventory.active_surfaces[].material_id` to `inventory.materials[].id` to
identify the base material after surface and instance overrides. A null ID
means no material was assigned. For example, a texture whose `consumers` lists
`r12:albedo_texture` supplies the color map of material `r12`. Hidden meshes,
overlays and next passes remain in the wider resource inventory. The survey
precedes Home positioning and lighting and does not determine visibility.

For a smaller headless check, add `--metadata-only` with `--vehicle`. This
skips image readback and shader sampler reflection. Texture dimensions come
from assigned resources. Run the [checked runner](../../docs/tools/shared.md#one-godot-script)
with `--headless --path app --audio-driver Dummy --script "$PWD/research/performance/test_texture_runtime_inventory.gd" -- --metadata-only`
and require `TEXTURE_STOCK_TEST_OK`. The fixture checks variant and activity
defaults, an MT8 paint, override precedence and repeated scans.

### Moving visibility reference (VQ-01d / CAM-22)

#### 1080p Stik roll

Use one imported snapshot and the [rendered test host rules](../../docs/tools/test-hosts.md).
The [capture](../../app/tests/capture_stik_visibility.gd) starts a native Ugly Stik
in fair cumulus. It records a 640-tick roll at ten ticks per frame, then pauses
and turns the rendered model through 36 attitudes at each of 5, 20, 50, 100
and 200 m. The inspection poses do not enter simulation. The pilot camera uses
constant autozoom. The 100 m arc is at 2.3° elevation and the others at 10°.

On a free local graphics host with a clean user profile, from the repository root
in Bash, use a fresh absolute output directory for each launch.

```bash
set -eu
unset OPENRC_RT_SKY OPENRC_RT_SHAFTS
export OPENRC_GRAPHICS_PROFILE=high OPENRC_SCENE_DETAIL=high OPENRC_SCENERY=on OPENRC_CLUB_PITS_SEED=123
engine="$(app/get-godot.sh)"
out="$(mktemp -d)"
for name in stock panels film flat mip5 repeat; do
  arm=$name
  if [ "$name" = repeat ]; then arm=stock; fi
  python3 tools/godot/run_checked.py --timeout 210 --require-text "VQ-01d 247 captures, errors []" -- \
    "$engine" --path app --audio-driver Dummy --rendering-method forward_plus --resolution 1920x1080 \
    --script res://tests/capture_stik_visibility.gd -- --arm="$arm" --out="$out/$name" --rc_track=off --scene_detail=high
done
python_visual="$(app/tests/visual-env.sh)"
for pair in stock-repeat stock-film stock-flat stock-mip5 film-panels stock-panels; do
  "$python_visual" research/performance/compare_stik_visibility.py \
    "$out/${pair%-*}" "$out/${pair#*-}" > "$out/$pair.json"
done
```

`stock` uses the original material. `mip5` starts the colour atlas at its
64 × 64 level and keeps all coarser levels. `flat` disables just the wing film
normal map. `film` passes the original art through the trial shader. Compare
it with `panels` to isolate the underside bands. The script restores the
original overrides and checks the paused checkpoint. Each report includes full
1080p keyframes and centred 480 × 480 crops for other samples. The
[comparator](compare_stik_visibility.py) checks matching receipts and PNG hashes,
then counts pixels changing by at least 4, 16 or 64 codes in any RGB channel
inside the crop. First difference is a review cue, never an orientation score.

For a manual flight replace `--out=…` with `--live` and omit the capture runner
and its timeout. Use `--arm=stock` or `--arm=panels`. The technical direct
route uses keyboard or legacy first-device input and bypasses Home's selected
controller profile. It does not capture or command the roll.
See the [1080p evidence](../../docs/research/visual-quality-implementation/VQ-01d/README.md#1080p-stik-roll).

#### Compatibility reference

`visibility_capture.gd` reuses the existing aircraft/field builders, CG conversion
and pilot CameraRig in an isolated native Compatibility SubViewport, 1280×720,
4× MSAA. It samples prescribed render poses at 30 Hz along a 100 m arc; it does not
run flight physics. Shader time is zero, node processing is disabled, and there is
no aircraft shadow, moving propeller, HUD or night kit. Background names select
historical L6c elevations; they do not certify the current background's pixels.

```powershell
python research/performance/run_visibility_capture.py --godot .tools/Godot_v4.7.2-stable_win64.exe --app <imported-snapshot-app> --out tmp/visibility-new --source-commit <archived-40-character-commit> --background trees --pose knife_left --autozoom on --frames 60
python research/performance/visibility_pack.py --input tmp/visibility-new/capture --out tmp/visibility-package-new --frame-count 60
python -m unittest research.performance.test_visibility_pack -v
```

Use the actual Windows engine executable so the runner waits through process exit.
The runner minimizes its window; explicit off-screen draws continue. It retains
complete logs and requires exit zero, no engine error/warning, a completion marker
and a valid capture. A zero-exit partial run is rejected. All destinations must be
new. Keep the archive, import normalization and tool hashes with accepted results;
the source-commit option is a caller label, not automatic Git verification.

Options: six existing poses (`level`, `inverted`, `knife_left`, `knife_right`,
`climb`, `dive`), four requested backgrounds (`sky`, `horizon`, `trees`, `ground`),
fixed-wing family ID, autozoom on/off and 2–600 frames (default 90). Frame count
changes traversal duration across the same arc. Manual zoom stays 1. Every frame
records timestamp, NED target, prescribed Euler angles, camera transform/FOV,
face-on reference span, CG screen location, projected AABB and PNG hash.
These geometric quantities do not measure pixel contrast or visible pixel area.

The validator checks path containment, PNG hash/dimensions, exact frame order/time,
finite and bounded projection data, and actual pixel change. Packaging uses the
existing pinned Pillow **12.3.0** visual environment and preserves original pixels
in APNG, with 33/34 ms durations summing to the exact requested 30 Hz clip length.
It decodes and compares every frame and duration, including repeated adjacent
frames. This verifies the file, not a browser/display's presentation timing.
The packager holds the clip's decoded frames in memory; use bounded case sizes.

[VQ-01d evidence and numbered review clips](../../docs/research/visual-quality-implementation/VQ-01d/README.md)
retain the initial four-clip subset, repeat/minimization parity, guards and a
rejected partial collection. Human orientation, controlled reaction time, other
aircraft/views/weather and the full acceptance matrix remain open.

## Lake validation reuse (LU-25-R1)

`lake_validation_benchmark.py` creates a disposable imported app copy and compares
the original structural guard with bounded successful-definition reuse through
two production sessions. It alternates 120-tick batches, compares complete
checkpoints and hashes every measured numeric state. No benchmark switch is
installed in the production application.

```powershell
python research/performance/lake_validation_benchmark.py --godot .tools/Godot_v4.7.2-stable_win64.exe --work tmp/lake-validation-new
```

Use a new work directory on the repository volume; assets/imports are hard-linked
as read-only inputs. Do not import the disposable copy. Run timing alone on the
host when possible. Defaults are 2,400 warmup and 14,400 sample ticks; `--aircraft`
and `--case` select the workload. The native Windows executable is required so a
timeout owns the engine rather than its console launcher.

[Measured results, retained unfavorable runs and regression limits](../../docs/research/landscape-upgrade/LU-25-R1/README.md)
describe the CPU-only scope. The runner rejects engine errors, incomplete runs,
sample-count discrepancies and unequal trajectories.

## Ground-stage layout queries (H16)

`session_pair_probe.gd` compares two complete flight-session implementations through
production input and simulation callbacks. It alternates 120-tick batches, hashes
all measured numeric states and compares complete checkpoints after every batch.
For the H16 method change, the original-method oracle can be compared with the
current session:

```powershell
$probe = (Resolve-Path research/performance/session_pair_probe.gd).Path
.tools/Godot_v4.7.2-stable_win64.exe --headless --path app --audio-driver Dummy --script $probe -- --reference=res://tests/ground_stage_reference.gd --candidate=res://sim/flight_session.gd --aircraft=jensen-das-ugly-stik-60 --case=trim --warmup=2400 --samples=14400 --output="$PWD/tmp/h16-pair-new.json"
```

Use a new output file. Run timing alone when possible and retain stdout/stderr
through native engine exit; reject nonzero exit, engine errors, incomplete results
or unequal fingerprints. The probe does not enforce CPU affinity; the retained
Windows campaign runner did. The current-dependency oracle command is a repeatable
method comparison, not a recreation of the dated working tree. Defaults measure
10 warmup + 60 sampled simulation seconds. The result is CPU callback cost, with
rendering and GPU work excluded.

`--battery=ideal|pack` selects the catalog data explicitly (default `ideal`, preserving
the original probe). Unsupported aircraft/mode combinations are refused before setup.
Reports include the selected mode, data path/hash and actual dynamic/pack flags; use
`--aircraft=turbo-lumber-evolution --battery=pack` for the finite ECM battery route.

[H16 results, complete before/after scripts, commands and regression evidence](../../docs/research/simulation-state/H16/README.md)
retain all three airborne repeats per aircraft and the flat runway result.

## Contact-only lake bounds (LU-25-R2)

The same complete-session probe measures conservative lake bounds rejection at
the ground-terrain and prop-disc callers. The [LU-25-R2 record](../../docs/research/landscape-upgrade/LU-25-R2/README.md)
retains the recoverable baseline commit, candidate dependency generator, exact
commands, three runway repeats, airborne controls, unfavorable component timings
and boundary/oracle regressions. Follow its reproduction steps for a frozen
before/after comparison; the H16 oracle above isolates a different change.

## Ground-patch construction cache (DT-11a)

The [plank-color follow-up](../../docs/research/visual-quality-implementation/VQ-01c/loading/timber-colors/README.md)
retains original/candidate dependency snapshots, paired field/prefab probes and a
scalar color oracle. It reuses shared vertex samples within each plank and records
the rejected generic MeshKit experiments. No persistent cache is introduced.

The [botanical spacing follow-up](../../docs/research/visual-quality-implementation/VQ-01c/loading/botanical-spacing/README.md)
retains a separate field/metadata comparison and traced layout probe for moving
cheap spacing rejection ahead of shoreline sampling. Its report includes original
scripts, reconstruction commands, unfavorable whole-field results and the repaired
habitat regression. It introduces no additional cache.

`ground_patch_cache/prepare.py --work <new-directory> --reference <original-ground_features.gd>`
copies the current field/scenery callers outside `app/` and redirects only their
ground-patch dependency. Run the emitted `field_compare.gd` with the native engine,
`--path app --script <absolute-probe> -- --output=<new.json>`; `--reverse` changes
the initial order. It checks six whole-field geometry pairs, input immutability
and cache retention. Pair zero includes first-use caches and is excluded from warm
medians. Run serially and retain checked logs. This measures detached construction;
use `loading_probe.gd` separately for the real Home/Fly route.

[Dated measurements, exact baseline, commands and limitations](../../docs/research/visual-quality-implementation/VQ-01c/loading/ground-patch-cache/README.md).
The permanent regression is `res://tests/test_ground_patch_cache.gd`.

## Segmented slipstream invariants (H17)

[H17](../../docs/research/simulation-state/H17/README.md) uses the same full-session
probe to compare local geometry/interval reuse in segmented slipstream evaluation.
It retains three P-51 trim repeats, a maneuver case, an unchanged Stik control,
component measurements and exact parity tests. Its frozen baseline includes
LU-25-R2 and H16. Follow the report's candidate generator and campaign commands;
the original-method regression fixture checks the changed law directly.

## Glow feed-target reuse (VQ-01c)

`glow_feed_reuse_probe.gd` loads original and candidate Glow flight scripts,
compares full outputs and input immutability across four aircraft, then alternates
nine timing batches. It rejects an existing output file. Export the before source
from commit `044e2590` with a UTF-8 writer; use absolute paths for both scripts.

```powershell
$probe = (Resolve-Path research/performance/glow_feed_reuse_probe.gd).Path
.tools/Godot_v4.7.2-stable_win64.exe --headless --audio-driver Dummy --path app --script $probe -- --reference=D:/evidence/glow_before.gd --candidate=$PWD/app/physics/glow/flight.gd --output=D:/evidence/glow-result.json
```

Wrap execution with `tools/godot/run_checked.py` to retain errors and exit status.
`--correctness-only` skips timings. Timing measures these method calls, not FPS;
run it alone for timing comparisons. [Dated evidence and limits](../../docs/research/visual-quality-implementation/VQ-01c/game-engineering-2026-10-24/helpers.md).

## Whole-app tick CPU (VQ-01c)

`app_cpu_per_sim.py` launches one headless debug-bridge session, explicitly selects the
default Stik, flies a scripted case (`airborne` climb or `runway` idle) and reports
process CPU per simulated second. Both endpoint states must identify that Stik. Unlike
the session probes, this includes every accepted-tick
observer (audio, statistics, crash presentation, windsock, people) that `Simulation.step_usec`
excludes. Through the bridge it caps frames at 30, because uncapped headless frames
absorb saved time. It also halves `Engine.time_scale`: ticks still arrive at 240 per
wall second, but delta-driven presentation work shrinks, so a slow host's main thread
stops saturating. The workload is therefore not normal play; compare roles only under
identical settings.

```sh
python3 research/performance/app_cpu_per_sim.py <label> airborne 10 40
```

Linux also reports main-thread CPU. On macOS the direct process is sampled using the
[pinned psutil resource backend](../../tools/godot/README.md#process-ram-io-and-storage-pt1h-r4);
run the benchmark with the Python environment containing that dependency. The JSON
sets `main_ms_per_sim_s` to `null` and `main_thread_cpu_scope` to `unsupported on darwin`.
Process CPU includes user and system time for the launched PID, excluding descendants.
The output identifies the backend, PID, wall and simulation intervals, and frame progress.
Unavailable or decreasing CPU counters, changed PID identity, and invalid intervals fail
the run. `boundary_timing` records the state-call and CPU-sample brackets, cached snapshot
ages, and signed wall-time offset bounds. The bounds assume comparable clock rates and no
discontinuity; they do not bound simulation-time error. A missing or invalid snapshot age
leaves the corresponding bound `null`. A cached final state can predate the final CPU sample.

On macOS, set `OPENRC_APP_DIR` to a separate
[prepared research app](../../tools/graphics/README.md#isolated-mac-renderer-trials-dt-mac).
The tool refuses to launch unless the existing research-project validator confirms a
unique project-name `user://` identity, separate cache and required research settings.
It records the validated project name and settings hashes before launch. This protects
the regular profile when selecting the aircraft and start; it does not verify all source
or asset contents. The debug bridge cannot isolate that profile with its usual environment
variables alone.

`OPENRC_DETACH_PRESENTATION=1` disconnects the six presentation observers from
`Simulation.stepped` after the flight starts, keeping the session's contact commit and
the recorder, and refuses an unexpected connection set. Use it only to measure what the
observers cost; audio, statistics and crash presentation stop working in that session.

Run one session at a time on an idle host and alternate baseline/candidate runs.
Swapping scripts in a shared working tree is unsafe while others commit: restore the
candidate on disk as soon as the flight has loaded its scripts. The numbers are headless
CPU attribution on the measured host, not FPS, GPU or target-hardware qualification.
[Tick attribution and paired results](../../docs/research/visual-quality-implementation/VQ-01c/tick-observers-2026-10-27/README.md).

## Lake polygon edge walk (LU-25-R3)

`lake_polygon_pair.gd` compares an explicit prior `lake_surface.gd` with the working
tree on the default lake: 7,001 points (grid, vertices, edge midpoints, edge offsets
from 1e-9 to 0.03 m, seeded random) through the polygon helpers and the full terrain,
covered and shore-distance queries, bytewise. It then alternates 12 timing rounds of
`sample_terrain_validated` over the points inside the expanded bank box.

```sh
mkdir -p tmp/lu25r3 && git show f9e6dbe8d:app/physics/lake_surface.gd > tmp/lu25r3/lake_surface_ref.gd
python3 tools/godot/run_checked.py --timeout 600 -- "$(app/get-godot.sh)" --headless --path app \
  --script "$PWD/research/performance/lake_polygon_pair.gd" -- --reference="$PWD/tmp/lu25r3/lake_surface_ref.gd"
```

Any `PARITY mismatches` other than 0 rejects the candidate. [LU-25-R3 evidence](../../docs/research/landscape-upgrade/LU-25-R3/README.md).

## Hull-scrape observation key (GP-19e)

`hull_scrape_pair.gd` runs a prior and the current `flight_session.gd` side by side on
the hull-scrape test's sliding wingtip contact, for the electric and glow Stik, calling
`hull_scrape_observation()` one to three times per tick with a pause toggle. It
compares every packet and the final state bytewise, mutates returned rows to check
detachment, checks the memoized `HullContact.law()` against the prior formatter and
times the first call per tick.

```sh
mkdir -p tmp/gp19e && git show f9e6dbe8d:app/sim/flight_session.gd > tmp/gp19e/flight_session_ref.gd
git show f9e6dbe8d:app/physics/hull_contact.gd > tmp/gp19e/hull_contact_ref.gd
python3 tools/godot/run_checked.py --timeout 900 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/hull_scrape_pair.gd" -- \
  --reference="$PWD/tmp/gp19e/flight_session_ref.gd" --hull-reference="$PWD/tmp/gp19e/hull_contact_ref.gd"
```

[GP-19e evidence](../../docs/research/ground-physics/GP-19/evidence/scrape-observation-cost/README.md).

## Hull lake bounds rejection (LU-25-R4)

`hull_lake_pair.gd` compares an explicit prior `hull_contact.gd` with the working tree on
the default Stik prepared hull and lake: 2,081 near-ground states (a grid across the bank
bounds ± 40 m and 400 around the runway, quaternion length 0.9–1.1) through `loads`
without and with both diagnostic collectors, and `terminal`, bytewise. It then times
`loads` on the runway states.

```sh
mkdir -p tmp/lu25r4 && git show d434865f2:app/physics/hull_contact.gd > tmp/lu25r4/hull_contact_ref.gd
python3 tools/godot/run_checked.py --timeout 1400 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/hull_lake_pair.gd" -- --reference="$PWD/tmp/lu25r4/hull_contact_ref.gd"
```

The near-lake states sample the lake at every point, so a run takes several minutes.
Session-level pairs use `session_probe.gd --case=runway`. [LU-25-R4 evidence](../../docs/research/landscape-upgrade/LU-25-R4/README.md).

## Carburettor root solve (NITRO-06-R1)

`carburetor_pair.gd` compares an explicit prior `app/physics/glow/carburetor.gd` with the
working tree: `charge_ratio` over 506,348 demand ratios including edge values, and
`admission` over 60,802 opening/speed/capacity combinations, bytewise; then it times
20,000 interior solves.

```sh
mkdir -p tmp/nitro06r1 && git show b6e3fe7d4:app/physics/glow/carburetor.gd > tmp/nitro06r1/carburetor_ref.gd
python3 tools/godot/run_checked.py --timeout 1100 -- "$(app/get-godot.sh)" --headless --path app \
  --script "$PWD/research/performance/carburetor_pair.gd" -- --reference="$PWD/tmp/nitro06r1/carburetor_ref.gd"
```

It also replays the sweep as (a, b, a, b) pairs and runs five concurrent callers through
the root memo (NITRO-06-R2), comparing every root with the reference.
[NITRO-06-R1 evidence](../../docs/research/glow-engines/NITRO-06-R1/README.md),
[NITRO-06-R2 evidence](../../docs/research/glow-engines/NITRO-06-R2/README.md).
For NITRO-06-R3's closed-form root, pass `--max-ulp=32`: positive roots and admissions are
then compared by ulp distance (worst reported), everything else stays bytewise, and the memo
concurrency check is skipped because the solve keeps no shared state.
[NITRO-06-R3 evidence](../../docs/research/glow-engines/NITRO-06-R3/README.md).

## Ground-audio unloaded rows (GP-19f)

`ground_audio_far_pair.gd` flies three real descents to touchdown and feeds an explicit prior
`app/audio/ground_audio_model.gd` and the working tree into two accepted `GroundAudio`
observers per tick. Near-ground rows must be bytewise equal and the captured touchdown cues
identical; far rows must be unloaded.

```sh
mkdir -p tmp/gp19f && git show b6e3fe7d4:app/audio/ground_audio_model.gd > tmp/gp19f/ground_audio_model_ref.gd
python3 tools/godot/run_checked.py --timeout 1400 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/ground_audio_far_pair.gd" -- --reference="$PWD/tmp/gp19f/ground_audio_model_ref.gd"
```

[GP-19f evidence](../../docs/research/ground-physics/GP-19/evidence/unloaded-rows/README.md).

## Product telemetry observer cost

Use [telemetry_observer_cost.gd](telemetry_observer_cost.gd) on a [free exclusive host](../../docs/tools/test-hosts.md#benchmark-turns). Keep the project, credentials and player preferences isolated. The checked runner disables production telemetry. The probe requires a debug engine, a local qualification URL and a fake sender. It never contacts a receiver.

```sh
python3 tools/godot/run_checked.py --timeout 150 --require-text "OBSERVER PASS" -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/telemetry_observer_cost.gd" -- --app-context
```

- Omit `--app-context` to measure the service with a fixed synthetic provider. With it, the probe loads the Ugly Stik on the runway, simulates focus and keeps the scene fixed during timing. Both drive the observer clock at 60 Hz. No frame renders. Use `--smoke` for wiring only.
- For a paired run use `--baseline` in a disposable project copy. Place the prior compatible telemetry scripts under `res://baseline/` and redirect only their `res://telemetry/` preload paths to `res://baseline/`. When comparing against the old eager backend reader with `--app-context`, also copy the old AppRoot context method into the disposable AppRoot as `_baseline_telemetry_context()`. Record the source hashes before rewriting. Both versions must support the same test seam and notice. Never package this tree.
- Preserve the checked log. Exclude warmup cycle −1 and report all six alternating cycles. The off case measures timer overhead. Normal uses five-minute summaries. Early splits the first into 30 and 270 seconds. `us`, `seal_2` and `seal_16` are median, p95 and maximum microseconds. Divide `total_us` by `frames` for the inclusive mean. Each seal series times 64 synchronous seals including validation, JSON encoding and queue insertion. Sixteen performance windows exercise the event count limit. This does not prove the largest possible byte payload.
- Compare normalized messages only within a mode. Random IDs are removed before equality checks. A passing full run also requires five fake acknowledgements and 300 seconds of summarized activity without drops. These timings exclude real HTTP, driver work, display presentation and gameplay cadence. Use the [target campaign](../../docs/plans/telemetry/verification.md#target-hardware-performance-campaign) for release decisions.

For a rendered diagnostic, replace `--headless` with `--rendering-method gl_compatibility --rendering-driver opengl3 --fullscreen --resolution 1920x1080`, use `--rendered` as the sole user argument and require `RENDERED PASS` with a 300-second timeout. Confirm the real GPU in the engine log. Keep controllers disconnected. The probe loads the runway on an isolated display, requests uncapped rendering and keeps the native simulation advancing. Each of six pairs after warmup alternates the order of two six-second legs. Each enabled leg closes and seals one partial window near the midpoint with a fake acknowledgement. Disabled legs leave processing off. Compare the observer median, p95, maximum and the observer duration in the slowest frame with the separate forced seal duration and its enclosing frame. Times are in microseconds. The final DISPLAY rows report median, p95 and maximum across 64 separate calls per query after timing. Report draws divided by measured elapsed time, frame interval percentiles, backend, viewport and observed scale. Account for drift between legs. This is a short source-build diagnostic under neutral controls. It cannot qualify a shipped flight tape or physical display.

For a visible [Apple Silicon run](../../docs/tools/macos-m1.md#select-the-mac-first), use an isolated research project with a verified source kernel. Set `OPENRC_RC_TRACK=off` for this process and append `--mac-stock` to the user arguments for the headless AppRoot or rendered probe. This selects the fixed Club inventory and calm weather. The interactive default may select reference physics. Confirm the backend from the checked log. Request the arm64 default Mobile renderer with Metal and 2560×1600 fullscreen for the M1 Air. The rendered probe uses real focus on macOS, preserves the requested size and fails if the window loses focus or stops drawing during the measured pairs. Use `--visible` on other platforms for the same checks. Record actual output and nominal internal sizes separately.

## Statistics observer cost (UI-FS-08-R1)

`statistics_sample_pair.gd` compares an explicit prior `fixed_wing_adapter.gd` with the
working tree on one real session (two descents to touchdown and a runway idle), bytewise per
sample. `statistics_detector_pair.gd` feeds identical real samples to a prior and the
current `detector.gd` and compares returned events and complete snapshots after every tick.

```sh
mkdir -p tmp/uifs08r1 && git show b6e3fe7d4:app/statistics/fixed_wing_adapter.gd > tmp/uifs08r1/adapter_ref.gd \
  && git show b6e3fe7d4:app/statistics/detector.gd > tmp/uifs08r1/detector_ref.gd
python3 tools/godot/run_checked.py --timeout 1400 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/statistics_sample_pair.gd" -- --reference="$PWD/tmp/uifs08r1/adapter_ref.gd"
python3 tools/godot/run_checked.py --timeout 1400 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/statistics_detector_pair.gd" -- --reference="$PWD/tmp/uifs08r1/detector_ref.gd"
```

[UI-FS-08-R1 evidence](../../docs/research/flight-statistics/UI-FS-08-R1/README.md).

## Lake collision early rejection (LU-25-R6)

`lake_collision_pair.gd` compares an explicit prior `app/sim/lake_collision.gd` with the
working tree over 5,844 tick pairs around and far from the default lake, comparing events by
content (nested records included), then times distant airborne ticks.

```sh
mkdir -p tmp/lu25r6 && git show b6e3fe7d4:app/sim/lake_collision.gd > tmp/lu25r6/lake_collision_ref.gd
python3 tools/godot/run_checked.py --timeout 1400 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/lake_collision_pair.gd" -- --reference="$PWD/tmp/lu25r6/lake_collision_ref.gd"
```

[LU-25-R6 evidence](../../docs/research/landscape-upgrade/LU-25-R6/README.md).

## Lake bank bounds memo (LU-25-R7)

`lake_aabb_pair.gd` compares an explicit prior `app/physics/lake_surface.gd` with the working
tree over a seeded interleaving of polygons chosen to exercise the bounds memo: equal and
±0-different copies, NaN, empty and one-vertex polygons, and one array edited in place between
calls, with points exactly on each bound ± margin and its neighbouring doubles. It then runs
the covered-terrain and shore-distance queries through the default lake. Any mismatch fails.

```sh
mkdir -p tmp/lu25r7 && git show d434865f2:app/physics/lake_surface.gd > tmp/lu25r7/lake_surface_ref.gd
python3 tools/godot/run_checked.py --timeout 800 -- "$(app/get-godot.sh)" --headless --path app \
  --script "$PWD/research/performance/lake_aabb_pair.gd" -- --reference="$PWD/tmp/lu25r7/lake_surface_ref.gd"
```

[LU-25-R7 evidence](../../docs/research/landscape-upgrade/LU-25-R7/README.md).

## Terrain sampler (GP-19g)

`terrain_pair.gd` compares an explicit prior `app/physics/ground_terrain.gd` with the working
tree: the table guard, `max_height` and every terrain sampler over tables that interleave the
default field's table with ±0, NaN, invalid, empty and edited-in-place variants (with and
without the default lake), plus 200,000 raw microrelief samples. It then times the table guard
with one runway sample. Any mismatch fails.

```sh
mkdir -p tmp/gp19g && git show df4e1ca5c:app/physics/ground_terrain.gd > tmp/gp19g/ground_terrain_ref.gd
python3 tools/godot/run_checked.py --timeout 1100 -- "$(app/get-godot.sh)" --headless --path app \
  --script "$PWD/research/performance/terrain_pair.gd" -- --reference="$PWD/tmp/gp19g/ground_terrain_ref.gd"
```

[GP-19g evidence](../../docs/research/ground-physics/GP-19/evidence/surface-table-check/README.md).

## Aero oracle reuse (H18)

`aero_pair.gd` compares an explicit prior `app/physics/aero.gd` with the working tree through
`Aero.loads`, `_wing_flow`, `wing_wake_velocity` and `local_flow_weight`, bytewise, for seven
catalog aircraft (electric and glow Stik, Extra, P-51, X8, Avanti, Timber). Each gets
`--states` random states (default 3,000): half within 3 m of the ground, random attitude,
velocity, rates, servo and flap positions, and a downwash-lag value where the aircraft has
that state. Any mismatch fails.

```sh
mkdir -p tmp/h18 && git show df4e1ca5c:app/physics/aero.gd > tmp/h18/aero_ref.gd
python3 tools/godot/run_checked.py --timeout 1700 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/aero_pair.gd" -- --reference="$PWD/tmp/h18/aero_ref.gd"
```

[H18 evidence](../../docs/research/simulation-state/H18/README.md).

## Release-template session probe (VQ-01c / NK-0)

Export templates ignore `--path` and `--script`. `release_session_probe/build.sh` exports a
hard-linked snapshot of `app/` with `session_probe.gd` and a wrapper main scene, so the probe
runs inside an official release template; the shared `app/` is never written and the snapshot
is removed on exit. Install the matching template first (`linux_release.x86_64` and
`version.txt` from the official `Godot_v4.8-beta1_export_templates.tpz`, checked against the
release's `SHA512-SUMS.txt`, into `~/.local/share/godot/export_templates/4.8.beta1/`). The
binary is about 1.5 GB.

```sh
research/performance/release_session_probe/build.sh tmp/release-run/probe.x86_64
tmp/release-run/probe.x86_64 --headless --audio-driver Dummy -- \
  --aircraft=jensen-das-ugly-stik-60 --case=trim --output="$PWD/tmp/release-run/trim.json"
```

The wrapper prints `RELEASE_SESSION_PROBE complete debug=false release=true` and exits with the
probe's status. [Release tick evidence](../../docs/research/visual-quality-implementation/VQ-01c/release-tick-2026-10-27/README.md).

## Observer cadence (VQ-01c-R1)

The windsock/people, profile-smoke, ground-gear and flight-audio observers on `Simulation.stepped`
run once per rendered frame ([`presentation_cadence.gd`](../../app/render/presentation_cadence.gd);
`--presentation-cadence=<0..4>` after `--` or `OPENRC_PRESENTATION_CADENCE`; 0 is per tick).

`observer_cadence_pair.gd` flies four real Stik descents with aileron pulses. One `FlightAudio` rig per
cadence observes the same session (per tick; 1–4 frames at 60 fps; one frame at 30 and 144 fps) while a
rig-free session steps in lockstep. It reports observation counts, touchdown cues and servo transitions
per rig, and fails on a physics difference or a touchdown cue that differs from per tick.

```sh
python3 tools/godot/run_checked.py --timeout 2400 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/observer_cadence_pair.gd"
```

`observer_cadence_bench.py` alternates `app_cpu_per_sim.py` runs of a baseline app copy and a candidate
app copy at each cadence, and appends JSON lines. Two roles alternate their order every pair. With
three or more roles, reversed rotations balance pairwise order and, over `2 × role count` pairs,
place each role twice in each position. Freeze both copies first (scripts copied, not hard-linked),
so later edits cannot reach a run. Choose a new output path to keep runs separate.

The baseline clears `OPENRC_PRESENTATION_CADENCE` and uses its snapshot's default; each candidate
uses the requested cadence. Verify those settings match when measuring a code change rather than a
cadence change. On macOS invoke this harness with the same psutil-enabled Python: it passes its
interpreter to `app_cpu_per_sim.py`.

```sh
python3 research/performance/observer_cadence_bench.py tmp/ab-snap-<base>/app tmp/ab-snap-<cand>/app \
  tmp/cadence-airborne.jsonl airborne 3 1,2,3,4
```

[Retained audio observer comparison](../../docs/research/visual-quality-implementation/VQ-01c/observer-cadence-2026-10-27/audio-pair.json).

## Packaged direct-flight collection (DT-MAC-11a / PT)

`app/tools/package_flight_observer.gd` is an explicit, fixed Mac ARM64 release
diagnostic selected by `--package-flight-receipt=ABSOLUTE_HEALTH_PATH`. It hooks
the real AppRoot direct-flight route before tick zero, then supplies the existing
circuit pilot through FlightSession's ordinary rate-limited input seam. It never
owns simulation steps. `--scripted` and release debug-bridge injection are not used.
Normal launches do not load the observer.

Keep `--frametimes=ABSOLUTE_FRAME_PATH --frametimes-stream` and name the health
file `health-<frame filename>` in the same new directory outside the app bundle.
Run the signed executable with `tools/godot/run_checked.py --resources`, an explicit
reference/native backend, full rates, airborne Stik, calm weather and Club field.
Retain the checked report/log/resources and independent signed package/engine pins.
The fixed route has no radio, Home interaction or physical pilot. It records actual
audio/lens/weather/companion activation rather than assuming product coverage.

The observer fails on unexpected delivered live input, changed render scope,
tick/backend/ownership gaps, unhealthy physics or output substitution. The per-frame
scope includes local aircraft shadow mode and autozoom. Programmatic changes
restored between callbacks and input consumed before the observer remain limits.
Package identity is checked at boundaries, not continuously.

`package_flight_summary.py FRAME_REPORT --pins PACKAGE_PINS --minimum-seconds 120`
validates the frame/health/resource/process join. Use 1800 for long runs. A five-second
wiring smoke must be refused by this reader. A valid single collection always has
`promotion_eligible=false`; it does not qualify a campaign or automatic default.
Optional acquired-framebuffer dimensions require the separate ordinary-Metal
observation API; an unavailable API reports `not_observed`. Logical/fullscreen size
is not acquired-texture or physical-presentation proof. Completed GPU pacing and
scanout remain separate unresolved evidence.
