# Checked Godot commands

`run_checked.py` runs one Godot command and fails on engine, script and shader errors even when Godot exits zero. It keeps
the log and a JSON report. The other tools here summarize those runs, package evidence and collect platform receipts.

| Task | Tool |
| --- | --- |
| Run one script, import or parse check | [`run_checked.py`](#run-a-checked-command) |
| Summarize a set of runs, write JUnit | [`summarize.py`](#collection-summaries-and-junit-pt1h-r2) |
| Sample process RAM, CPU and I/O | [`run_checked.py --resources`](#process-ram-io-and-storage-pt1h-r4) |
| Find the largest project files | [`storage_audit.py`](#storage-audit) |
| Package a failed or slow run | [`incident_bundle.py`](#incident-bundles-and-perfetto-timelines-pt1h-r5) |
| View frames and OS counters on a timeline | [`perfetto_export.py`](#incident-bundles-and-perfetto-timelines-pt1h-r5) |
| Check Home, flight and Workshop for retained objects | [`lifecycle_check.py`](#repeated-scene-lifecycle-checks-pt1h-r6) |
| Set up or inspect an Apple Silicon Mac | [`macos_preflight.py`](#native-apple-silicon-setup-and-preflight-dt-mac-02a) |
| Verify the fixed-brake legacy gate | [`fixed_brake_legacy.py`](#fixed-brake-legacy-gate-gp-12) |
| Collect shaft and weather publication evidence | [`collect_publication_rebind.py`](#shaft-and-weather-publication-evidence) |

`audit_fixture_pack.py`, `get_historical_godot.py` and `macos_universal_template.py` support those publication and
historical checks; the last one applies only to beta1 templates. Use `--help` on any tool for its full options.

## Run a checked command

Import the project first (`--import`); the runner does not change engine options or project settings.

```sh
python3 tools/godot/run_checked.py --label simulation --timeout 90 --require-text '11 checks, 0 failed' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script res://tests/test_simulation.gd
```

```powershell
$GodotWindows = (Resolve-Path '.tools/Godot_v4.8-beta2_win64_console.exe').Path
python tools/godot/run_checked.py --label simulation --timeout 90 --require-text '11 checks, 0 failed' -- $GodotWindows --headless --path app --audio-driver Dummy --script res://tests/test_simulation.gd
if ($LASTEXITCODE -ne 0) { throw 'Simulation check failed; inspect the reported log and JSON.' }
```

Put the whole command after the first `--`, including Godot's own `--` before application arguments. There is no shell
expansion. On Windows use the console executable, except with [`--resources`](#process-ram-io-and-storage-pt1h-r4). Engine
flags are in the
[Godot CLI manual](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html).

**Where it runs.** On an enrolled shared host, focused script commands go through the
[admitted checked preset](../testqueue/README.md); broader engine work needs an admitted suite. When
`OPENRC_TESTPOOL_CONFIG` is set, a headless `--script` command with the approved engine goes to the shared test pool. On an
enrolled host, `--resources` works only inside an exclusive performance attempt. Other machines run the command directly.

<a id="options-and-evidence"></a>
### Options and evidence

| Option | Behavior |
| --- | --- |
| `--timeout SECONDS` | Wall-clock deadline, default 60. Ends the process group (POSIX) or active process tree (Windows). |
| `--require-text TEXT` | Require a literal, single-line completion marker. Repeatable. Use it for tests that could exit before their assertions. |
| `--warnings-as-errors` | Also fail on `WARNING:` records, including leak warnings. |
| `--label NAME` | Label in the JSON and the folder name. |
| `--out-dir DIRECTORY` | Parent of the unique run folders, default `tmp/godot-checks/`. Earlier runs are never replaced. |
| `--max-log-bytes BYTES` | Stop beyond this output size, default 8 MiB, and keep the prefix. |
| `--resources …` | [OS counters](#process-ram-io-and-storage-pt1h-r4). |

Each run keeps `engine.log` (stdout and stderr) and `report.json` (`openrc-godot-check v1`): command, times, exit status,
policy, diagnostic counts, up to 20 samples with context, and the log's size and hash. Remove old run folders yourself.

- `ok` is the verdict. `complete` only means that the process and capture finished; it does **not** mean the test passed.
- `Validate extension JSON:` failures also fail the run, because the pinned editor can print them and exit zero. Text that
  merely mentions an error, such as `expected ERROR: example`, does not count.
- A completion marker cannot override an engine error. Without a marker, the runner cannot prove that assertions ran.
- The child process receives `OPENRC_CHECK_PYTHON`, the runner's own interpreter, for tests that call a Python generator.
- Detached children are outside the cleanup guarantee. An inherited output pipe that stays open fails the run.
- Headless success does not qualify graphics, hardware or physics.

| Exit | Meaning and next action |
| --- | --- |
| 0 | Passed the exit, log and marker policies. |
| 1 | Error record or missing marker; read the log. Also used for child statuses that cannot be preserved. |
| 2 | Invalid options or unwritable output. A child's own exit 2 has `reason=process_exit`. |
| 3–123 | The child's failure status. |
| 124 | Timeout. Check the last output for a hang before raising the limit. |
| 125 | Output limit or capture failure; read `detail`. |
| 127 | The executable could not start. |
| 130 | Interrupted. |

<a id="integration-and-verification-pt1h-r1"></a>
### Integration and verification

`app/test.sh` uses this runner for the import and every checked command. `OPENRC_CHECK_OUT` changes its evidence folder. CI
uploads `godot-diagnostics-<part>-<shard>` artifacts for seven days, including failures. Python tools that start their own
processes keep their own acceptance rules.

```sh
python3 -m unittest discover -s tools/godot -p 'test_*.py'
OPENRC_TEST_GODOT="$(app/get-godot.sh)" python3 tools/godot/test_run_checked.py NativeGodotTests
python3 app/tests/test_ci_partitions.py       # needs Bash and Linux; use WSL on Windows
```

`OPENRC_TEST_GODOT` enables the tests that run a real engine, including the frame-capture regressions, after the project has
been imported. The background is in the
[debugging tools investigation](../../docs/research/debugging-tools-2026-10-19.md). For CPU, GPU and memory counters inside the
engine see the [performance guide](../../research/performance/README.md#cpu-gpu-and-memory-diagnosis).
`app/tests/visual_quality_cases.py --performance-only` needs a fresh `--out`; it refuses to replace existing evidence.

<a id="collection-summaries-and-junit-pt1h-r2"></a>
## Collection summaries and JUnit

Use one new folder per intended collection, and summarize after every run has stopped:

```sh
checks="tmp/checks-$(date +%Y%m%d-%H%M%S)"
python3 tools/godot/run_checked.py --out-dir "$checks" --label simulation -- <godot command>
python3 tools/godot/summarize.py "$checks" --junit "$checks/results.xml"
```

- The summary checks each immediate run folder: JSON, log size and hash, counts and completion policy. Missing, changed or
  linked evidence is an error. Loose files at the collection root are ignored.
- Exit 0 means no retained run failed or was invalid, 1 a failed or invalid run, 2 an empty or missing collection, bad
  options or an output failure. A skipped run is not a pass.
- The XML file must be new. It counts **commands**, not GDScript assertions, and cannot show that every intended suite
  started; the shell or CI exit status decides that.
- Limits: `--max-runs` 10,000 (also the maximum), `--max-log-bytes` 64 MiB per log, `--max-total-log-bytes` 512 MiB.
- A passing script that prints `<subject> SKIPPED: <reason>` becomes a JUnit `<skipped>` case. A failed run is never turned
  into a skip.
- Four lighting pixel scripts (bulb, spill receivers, segment filter and skin patterns) must show either their exact
  headless skip message or a zero-failure result with the minimum check count in `PIXEL_CONTRACTS`. Contradictory evidence
  is invalid, and `--check-only` is exempt. A skip does not qualify the rendered 1920×1080 checks: CI-09 stays open until
  those and their negative controls are qualified.
- This is a consistency check on trusted local files, not protection against forged evidence.

<a id="process-ram-io-and-storage-pt1h-r4"></a>
## Process RAM, I/O and storage

`--resources` samples OS counters outside the game with a pinned
[`psutil`](https://github.com/giampaolo/psutil/tree/release-7.2.2). Install it in its own environment:

```powershell
python -m venv .tools/godot-diagnostics-venv
.tools/godot-diagnostics-venv/Scripts/python.exe -m pip install -r tools/godot/requirements-resources.txt
$GodotDirect = (Resolve-Path '.tools/Godot_v4.8-beta2_win64.exe').Path
.tools/godot-diagnostics-venv/Scripts/python.exe tools/godot/run_checked.py --resources --resource-disk-path . --timeout 300 -- $GodotDirect --path app
```

On Linux create `.tools/godot-diagnostics-venv-linux` and use its `bin/python`. Start the engine **directly**: a shell, a
launcher or `_console.exe` (which is refused) would be measured instead of the game. Close the game before the timeout.

| Option | Default and purpose |
| --- | --- |
| `--resources` | Off. Samples only the launched process, not its children. |
| `--resource-interval SECONDS` | 1; 0.1–60. Brief peaks can still be missed. |
| `--resource-max-samples COUNT` | 2,100; 1–10,000. Sampling stops there, the game does not. |
| `--resource-disk-path DIRECTORY` | Record free and total space of a volume; up to eight times. |
| `--resource-threads` | Off. Adds thread counts, which are expensive on Windows. |
| `--host-state-helper PATH` | The [macOS companion](#optional-macos-host-state-companion-dt-mac-02e). |

The run folder gains `resources.json`. `report.json` records its hash and coverage. Telemetry failure does not change the
engine verdict, and `summarize.py` does not check this file.

- `capped`, `partial` and `no_samples` need a look at the retained errors. `required_coverage` tells whether every sample has
  RSS, CPU time and available memory. Even `complete` does not prove that the whole flight was covered: compare the first
  and last timestamps with the frame capture.
- RSS includes shared pages. VMS means address space on Unix and private commit on Windows. Neither is Godot's allocator
  count or a leak diagnosis.
- CPU can exceed 100%. I/O counts process activity, including cached reads and pipes, not disk throughput.
- System memory and free space include other applications.
- Unknown or unsupported values stay `null` with a reason; process I/O is unsupported on macOS.

<a id="storage-audit"></a>
### Storage audit

```sh
python3 tools/godot/storage_audit.py . --out tmp/storage-review.json --top 20 --max-seconds 30
```

It lists the largest files, Godot storage categories and free space, and reads or deletes nothing. Sizes are logical bytes per
path, hard links count once per path, links are not followed and `.git` is excluded. Options: `--top` (1–100),
`--max-seconds` (default 10, at most 300), `--max-entries`, `--max-depth` and `--exclude` (repeatable). The output must be new.
Exit 0 is a complete scan, 1 a partial one whose totals are lower bounds, 2 bad arguments or an output failure.

<a id="incident-bundles-and-perfetto-timelines-pt1h-r5"></a>
## Incident bundles and Perfetto timelines

These tools read native fixed-duration `openrc-frametimes v2/v3` reports. Debug bridge snapshots have
[their own exporter](../debug/README.md#offline-slowdown-analysis-pt1h-r15-s3a), and GOD TEST streams have
[their own reports](../godtest/README.md#measurements-and-reports). Do not relabel one format as another; see the
[stutter plan](../../docs/plans/stutter-diagnostics.md#existing-tool-integration).

Capture frames and OS counters in the **same** checked run, with a new frame file:

```powershell
$GodotDirect = (Resolve-Path '.tools/Godot_v4.8-beta2_win64.exe').Path
$Frames = Join-Path (Get-Location) 'tmp/incident-frames.json'
.tools/godot-diagnostics-venv/Scripts/python.exe tools/godot/run_checked.py --resources --timeout 180 -- $GodotDirect --headless --path app --audio-driver Dummy --max-fps 60 -- --scripted "--frametimes=$Frames" --frame-diagnostics --warmup=1 --t=10
python tools/godot/incident_bundle.py RUN_DIR --frames tmp/incident-frames.json --out tmp/incident.zip --note "Describe the trigger and expected behavior"
python tools/godot/perfetto_export.py --frames tmp/incident-frames.json --resources RUN_DIR/resources.json --out tmp/timeline.json
```

`RUN_DIR` is the folder printed by the runner. Remove `--headless` for a rendered capture. The two offline tools need only the
standard library, and all output paths must be new. Stop the capture before packaging.

### Incident bundle

- The ZIP holds the report, engine log, resource file, the selected frame files and a manifest with hashes and missing or
  damaged items. It never collects the rest of the run folder and uploads nothing. Logs, arguments and paths are kept
  verbatim, so review them before sharing.
- `--flight-log PATH.orfl` attaches a flight log without checking it. Use the
  [flight logging workflow](../../docs/FLIGHT-LOGGING.md) for replay.
- A v3 `--frames` report brings its sidecar with it. After a crash without a report, attach the sidecar with
  `--frame-stream PATH.frames.jsonl`; it stays unverified and no reducer accepts it as complete.
- A complete bundle of a failed run is still a failed run. A verified lighting skip has `run.status` `skipped` and `run_ok`
  false.
- Exit 0 complete, 1 partial evidence, 2 configuration or output error. Limits: 256 MiB per file (`--max-input-bytes`) and
  512 MiB in total (`--max-total-bytes`, at most 1 GiB). Larger attachments are left out and listed.
- To run the [long-capture reducers](../../research/performance/README.md#long-continuous-captures-dt-mac-02b) on an extracted
  bundle, copy `engine.log` beside the frame report with the report's name and a `.log` extension.

### Perfetto timeline

- Open the result in [Perfetto](https://ui.perfetto.dev/). Frame slices are wall intervals, including waits. GPU zeros are
  omitted. GPU timers may describe an earlier frame, and spikes at the same time do not prove a cause.
- A combined timeline needs matching capture IDs and two clock anchors from both files. If both have macOS raw-uptime
  anchors, those offsets align them. Otherwise UTC anchors only **estimate** the alignment, with at least 20 ms uncertainty
  per anchor; do not match single short frames to OS samples. `--max-clock-drift-ms` (default 50, 0–1,000) applies to the UTC
  route only. More drift rejects the merge; each file can still be exported alone.
- A v2 prefix is marked partial. A damaged v3 stream is rejected. Unknown values never become zero.
- Budgets: `--max-input-bytes` 320 MiB (at most 1 GiB), 256 MiB per JSON document, `--max-events` 500,000 (at most
  1,000,000). Nothing is dropped silently; when the budget is exceeded, select a window or counters:

```sh
python3 tools/godot/perfetto_export.py --frames tmp/long-frames.json --out tmp/window.json --start-frame 60000 --end-frame 90000 --frame-metric draw_calls --frame-metric physics_step_usec
```

- Frame indexes start at zero and the end is exclusive. Resource tracks keep all their samples.
- Exit 0 complete or explicitly selected scope, 1 partial or invalid source, 2 configuration, budget or output error.

<a id="repeated-scene-lifecycle-checks-pt1h-r6"></a>
## Repeated scene lifecycle checks

After an import, this runs Home → flight → Home and Workshop open/close, headless and in a fresh process with isolated
preferences:

```sh
python3 tools/godot/lifecycle_check.py --godot "$(app/get-godot.sh)" --scenario both --cycles 3
```

On Windows use the direct `Godot_v4.8-beta2_win64.exe`. The engine must be a debug build.

| Option | Default and meaning |
| --- | --- |
| `--scenario` | `both`; or `flight`, `workshop`. |
| `--cycles` | 3 measured cycles; 2–30. |
| `--warmup-cycles` | 1 cycle before the baseline; 1–5. |
| `--settle-frames` | 8 frames per checkpoint; 3–300. |
| `--dwell-seconds` | 0.25 extra seconds per checkpoint; 0–10. |
| `--timeout` | 300 s; at most 3,600. |
| `--max-node-growth`, `--max-orphan-growth` | 0 above the settled baseline; 0–10,000. |
| `--max-static-growth-mib` | Off; optional allocator budget, 0–4,096 MiB. |
| `--resources` | Adds process RAM, CPU and I/O (needs the psutil environment). |
| `--out-dir` | Parent of the run folders, default `tmp/godot-lifecycle`. |

The run folder holds `summary.json`, `probe/lifecycle.json` and the checked log. The check fails on node or orphan growth,
retired objects that are still alive, engine errors, incomplete evidence or shutdown leak warnings. Exit 0 passed, 1 failed or
incomplete, 2 configuration or output error.

Static memory and object counts are trends, not RSS. A pass covers these routes only and is not a performance, physics or
long-session result. To find the owner of a growing count, compare snapshots of the same settled Home state in Godot's
[ObjectDB Profiler](https://docs.godotengine.org/en/stable/tutorials/scripting/debug/objectdb_profiler.html).

Set `OPENRC_TEST_GODOT` and run `python3 -m unittest discover -s tools/godot -p 'test_lifecycle*.py'` after changing the
tool. The slower full-app smoke also needs `OPENRC_TEST_LIFECYCLE_NATIVE=1`. Results and open questions:
[diagnostic evidence](../../docs/research/visual-quality-implementation/VQ-01c/diagnostics/README.md#pt1h-r6-lifecycle-retention-checks).

<a id="native-apple-silicon-setup-and-preflight-dt-mac-02a"></a>
## Native Apple Silicon setup and preflight

This is step DT-MAC-02a. For the shared M1, start with its [access and workflow guide](../../docs/tools/macos-m1.md). In a new native checkout, from an
ARM64 shell with Git, Bash, curl, unzip, `shasum`, `file` and Python 3.11 or newer:

```sh
godot_exe="$(app/get-godot.sh)"
app/get-templates.sh
python3 tools/godot/macos_preflight.py --godot "$godot_exe"
python3 tools/godot/run_checked.py --timeout 600 --out-dir tmp/dt-mac-import --label dt-mac-import -- \
  "$godot_exe" --headless --path app --audio-driver Dummy --import
```

- The getters download the pinned official editor and templates, verify their hashes and check the cache on later runs. They
  never overwrite a changed, incomplete or corrupt cache: inspect it and move it aside, then retry. Inspect a stale
  `.<archive>.lock` or `.openrc-<version>.lock` before removing it.
- The preflight writes a JSON receipt under `tmp/macos-preflight/` (`--out-dir` changes it): model, OS, memory, architecture,
  GPU and display inventory, engine identity and tool paths. Display serial numbers are left out, but local paths can appear.
- It also checks Rosetta and reads the thermal state and Low Power Mode once. Memory pressure stays unknown.
- Exit 0 means that the inventory was collected, not that the machine or renderer is qualified. Exit 1 writes a partial
  receipt with reasons. Exit 2 is invalid setup, another OS or an output failure. The whole run is limited to 55 s.
  `--dry-run` prints the scope on any OS.
- Display sizes come from the system report and are not render pixels.

<a id="optional-macos-host-state-companion-dt-mac-02e"></a>
### Optional macOS host-state companion

This helper (DT-MAC-02e) records thermal state, Low Power Mode, power source and memory-pressure events during a capture. Build it before
timing:

```sh
mkdir -p tmp/macos-host-build
xcrun --sdk macosx clang -arch arm64 -fobjc-arc -fblocks -O2 -mmacosx-version-min=12.0 \
  -framework Foundation -framework IOKit -framework CoreFoundation \
  tools/godot/macos_host_state.m -o tmp/macos-host-build/host-state
shasum -a 256 tools/godot/macos_host_state.m tmp/macos-host-build/host-state
```

Keep the compiler and SDK versions (`xcrun clang --version`, `xcrun --sdk macosx --show-sdk-version`), the command and the
hashes as the build receipt. Then add
`--resources --host-state-helper "$PWD/tmp/macos-host-build/host-state"` to a checked run that starts Godot directly. Leave time
for launch, warm-up and the whole
[long capture](../../research/performance/README.md#long-continuous-captures-dt-mac-02b), and do not rebuild the helper while it
runs.

The run folder gains `host-state.jsonl` and `host-overhead.json` (CPU and RSS of the helper and the runner). A helper failure is
reported without stopping the game.

- The helper stops at 3,600 s, 4 MiB, 4,096 snapshots or 1,024 events. A cap, dropped notification, missing trailer, changed
  file, two-second snapshot gap or possible sleep of more than 50 ms makes the coverage partial.
- Memory pressure is an event stream. No event does **not** mean no pressure. A nominal thermal state can also be the system's
  fallback value.
- Streams share the capture ID and the macOS raw-uptime clock. This works only for the exact official beta1 and beta2 engines,
  whose [tick source](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/unix/os_unix.cpp)
  uses [the same clock](https://github.com/apple-oss-distributions/Libc/blob/main/gen/clock_gettime.c). Failed anchors leave the
  alignment unavailable, and older captures cannot be repaired.
- `coverage=complete` describes the helper only. Compare its first and last times with the whole frame capture, and run
  diagnostics-on and -off controls before making performance claims.
- The incident and Perfetto tools do not read this stream.

Check the helper on a Mac without causing real pressure:

```sh
OPENRC_TEST_MAC_HOST_HELPER="$PWD/tmp/macos-host-build/host-state" \
  python3 -m unittest discover -s tools/godot -p 'test_macos_host_state.py'
```

<a id="fixed-brake-legacy-gate-gp-12"></a>
## Fixed-brake legacy gate

This GP-12 gate shows that the current code still reproduces the captured no-brake states and ticks. Run it through
`app/test.sh`, or directly after an import:

```sh
python3 tools/godot/fixed_brake_legacy.py --godot "$(app/get-godot.sh)" --out-dir tmp/godot-checks
```

1. It rebuilds the pinned pre-brake source and requires all 16 original goldens for this OS with the verified beta1 editor.
2. It imports that source with the current engine. It then applies the reviewed aircraft-data and law changes as exact,
   hash-pinned edits, so that both sides fly the same inputs.
3. For four aircraft it compares the checkpoint, metadata, CSV and three-tick states with the candidate. Values are compared
   exactly, without normalization, and the goldens are never rewritten.
4. It runs `test_fixed_gear_brake_input.gd` through the checked runner.

- **When a reviewed change alters one of these aircraft or laws**, the gate fails until the change is added as an exact block
  in [`fixed_brake_legacy.py`](fixed_brake_legacy.py). That file holds the accepted blocks, their reasons and their pins.
  `reference-overlays.json` in the evidence folder records the derived hashes.
- Evidence goes to `tmp/fixed-brake-evidence/` (`--scratch-dir`), which must not overlap `--out-dir`. Other options are
  `--repo`, `--project` and `--historical-godot PATH`.
- The beta1 editor is downloaded and verified in `.tools/` on Linux and Windows x86-64. A changed cache fails and is kept.
  Inspect a stale `.fixed-brake-beta1.lock` before removing it.
- The two historical commits, their blobs and the repository's `assets/` tree must be available, so a shallow clone fails.
- A pass covers the captured states only. It shows neither general equivalence of the old and new laws nor physical validity.

## Shaft and weather publication evidence

On an enrolled Windows host, submit the fixed `publication-rebind` part from a clean checkout that has the accepted
publication revision in its history:

```powershell
$previousPart = $env:OPENRC_TEST_PART
try {
    $env:OPENRC_TEST_PART = 'publication-rebind'
    python tools/testqueue/entry.py suite
} finally { $env:OPENRC_TEST_PART = $previousPart }
```

The part takes no arguments or other suite settings. The result names the retained `publication-rebind/windows/manifest.json`;
collect its folder before queue cleanup. Pair it with the Linux collection for the strict comparison in
`audit_fixture_pack.py`. A private runner can call the collector directly:

```sh
python3 tools/godot/collect_publication_rebind.py --candidate <40-hex commit> --godot <editor> --out tmp/<run>/linux
```

`--candidate` must be the checked-out commit, and `--out` a new `linux` or `windows` folder under `tmp/`.
