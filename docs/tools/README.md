# Tool index

Choose a tool before writing ad-hoc test or debug code. Read the linked contract for its inputs, outputs and side effects. Commands below assume the repository root and Bash; native Windows uses `python`. [Setup and releases](../TOOLS.md) · [Architecture](../STACK.md).

## Route by task

### Test hosts and runners

| Task | Entry point / contract |
| --- | --- |
| Choose a skill and machine | [Skills by task](../../AGENTS.md#tools) · [Host selection, restrictions and SSH](test-hosts.md) |
| Run alone, split work across machines or wait for a benchmark | [Parallel work and turns](test-hosts.md#parallel-work-and-turns) |
| Connect to the Linux development VM or locate the GPU test containers | [Linux SSH connection](linux-ssh.md) |
| Coordinate agents/worktrees on a shared Windows desktop | [Host test queue](../../tools/testqueue/README.md): explicit ownership, durable waiting, isolated inputs and fail-closed recovery; experimental local adapter. |
| Distribute independent headless checked tests from MCP | [Automatic checked batches](../../tools/testqueue/README.md#mcp-checked-batches): durable launch, status and same-request recovery across eligible hosts. |
| Run a check on Linux with a real GPU (Intel UHD 630, Vulkan or OpenGL, 1080p Wayland), or on a second Linux host | [PRIMIS test host](primis-testlab.md): `sim_test_run` job with `rendering_driver`; GPU verdict, limits and troubleshooting. |
| Connect to the shared M1, prepare a Mac workspace or run native checks | [M1 access and workflow](macos-m1.md): SSH, paths, installed tools, desktop requirements and retained evidence. |
| Full app checks or a CI partition | `app/test.sh`; [suite and snapshot rules](shared.md#full-app-suite). |
| Local quick/full/release preflight | [CI tools](../../tools/ci/README.md); Linux/WSL, no branch creation or publication. |
| One Godot test, probe or parse check | [Checked runner](shared.md#one-godot-script); catches errors even when Godot exits zero. |
| Simulated OpenXR pilot flight | [Managed Windows simulator](../../tools/vr/README.md#managed-windows-simulator), [Windows pilot ZIP](../../tools/vr/README.md#build-the-windows-pilot-zip), [Linux pilot ZIP](../../tools/vr/README.md#build-the-linux-pilot-zip), [Windows launcher](../../tools/vr/README.md#windows-pilot-launcher), [automated Linux flight](../../tools/vr/README.md#automate-the-poses-on-linux), [stereo measurements](../../tools/vr/README.md#measure-a-saved-stereo-pair), [private exports](../../tools/vr/README.md#private-desktop-exports) and [headless checks](../research/virtual-reality/2026-12-29-pilot.md#repeat-the-headless-checks) |

### Flight checks and recording

| Task | Entry point / contract |
| --- | --- |
| Direct flight, weather or headless trace | [Launch flags](shared.md#launch-flags) and [trace validation](physics.md#headless-trace-checks). |
| Understand an aircraft: speeds, rolls, loops, stall, knife-edge, dive | [Benchmark plans](../../research/flight-test/README.md#benchmarks-understand-an-aircraft): `research/flight-test/bench.py`; configurable, with a plain-language report. |
| Aircraft handling comparison | [Flight-test battery](physics.md#flight-test-battery); match baseline/candidate aircraft and case sets. |
| Aircraft data or generated assets | [Source pipelines](physics.md#aircraft-data-and-generators); edit the owner, regenerate, then `--check`. |
| Flight feel, exact replay or candidate replay | [Flight logs](../FLIGHT-LOGGING.md); preserve a baseline and the same input tape. |
| RC blimp flight log replay or CSV | [Blimp logs](../FLIGHT-LOGGING.md#rc-blimp-logs): `res://tools/airship_flight_log_cli.gd`. |
| Recover an interrupted manual T recording | [Telemetry chunk recovery](../../tools/trace/README.md); only verified published prefixes, always marked incomplete. |
| Native flight backend development | [NK-3 C++ tools](../../research/native-kernel/README.md#c-development-tools-nk-3): sanitizers, symbols, exactness and timing. |
| Where a production tick's time goes: kernel, crossings, callbacks, GDScript | [NK-10 cost ledger](../../research/native-kernel/ledger/README.md): a disposable instrumented copy plus the kernel's method timers; never the repository's `app/`. |
| Helicopter or ground vehicle | [Helicopter stands and guide](../HELICOPTER.md#hx-700-laboratory-stands), [ground-vehicle tools](../../research/rc-monster-truck/README.md). |
| Physical measurements | [Mass, inertia, thrust and video reducers](../TOOLS.md#aircraft-measurement-reducers). |

### Rendering and performance

| Task | Entry point / contract |
| --- | --- |
| Rendering, materials, lighting or scenery | [Area checkers](graphics.md#area-capture-checkers); full suite: `app/capture.sh`. |
| Frame time or GPU cost | [Frame diagnosis](graphics.md#frame-diagnosis); use the target display/GPU and record actual pixels. |
| Shadow cost per technique, renderer and view | [Shadow cost matrix](../../tools/shadows/README.md#shadow-cost-matrix): root GPU, delta against Off and offscreen-pass attribution. |
| Cost of each player graphics option on a real display (macOS, Windows/NVIDIA) | [Graphics ladder](../../research/performance/graphics_ladder/README.md): saved settings through Home → Fly, closed-loop orbit and crash, raw frames, GPU utilisation (AGX or `nvidia-smi`), per-thread CPU and host conditions. |
| Sprint 460 and Manta 720 hulls, propulsion, wake, buoy courses, replay and paints | [Boat physics](physics.md#sprint-460), [God Test maneuvers and paint checks](../../tools/godtest/README.md#club-boats), [Blender generators and finishes](../../tools/boat/README.md). |
| Automated vehicle scenarios, mixed campaigns or saved run reports | [God Test commands](../../tools/godtest/README.md#commands) and [report interpretation](../../tools/godtest/README.md#measurements-and-reports). |
| Compare shadow techniques in flight or driving | [God Test shadow pairs](../../tools/godtest/README.md#compare-in-game-shadows) with per-phase policy and depth coverage. |
| Compare two performance-tour suites as Markdown tables | [`tour_compact.py`](../../tools/godtest/README.md#compact-tour-summaries): compact per-case JSON from retained suites, then `compare`. |
| Find frame drops, slow loads or the first fault in a retained God Test run | [`godtest diagnose`](../../tools/godtest/README.md#diagnose-a-saved-run): ranked callback-budget overruns per phase, pace, loading, Home growth and faults with next experiments; no engine needed. |
| Repeatable Ugly Stik, jet and Corsair runway/menu FPS and stutter campaign on MacBook, Linux GPU and Windows | [Three-aircraft performance tour](../../tools/godtest/PERFORMANCE_TOUR.md); `performance-tour --dry-run`, continuous frame watch, CPU/GPU capability evidence and independently rebuilt reports. |
| Ray-tracing builds, device probes or offline cost checks | [Patched engine and research build](../../tools/graphics/raytracing/README.md) · [Guarded GPU fixtures](../../research/performance/raytracing/README.md#guarded-runner) · [Realism measurements](../../research/performance/raytracing/realism/README.md) |
| High profile or Windows NVIDIA package | [Graphics modes](../../tools/graphics/README.md); [NVIDIA build/launch](../../tools/graphics/native/README.md). |

### Running-app diagnostics

| Task | Entry point / contract |
| --- | --- |
| An agent driving the app: menus, options, flights | `debugctl.py look` / `choose` / `catalog` / `setup`, or the MCP server `tools/debug/mcp_server.py`; [agents and MCP](../../tools/debug/README.md#agents-and-mcp-pt1h-r11). |
| Running-app UI, keys, sticks, state, logs or screenshots | `python3 tools/debug/debugctl.py launch`; [debug bridge](../../tools/debug/README.md#quick-start). Add `--headless` when rendering is unnecessary. |
| Running-app regression pass | `python3 tools/debug/debugctl.py smoke`; [scenarios and limits](../../tools/debug/README.md#hunting-stutter-leaks-and-bugs-pt1h-r8). |
| Intermittent FPS drops, stutters or freezes during a whole session | [Session watch](../../tools/debug/README.md#automatic-session-watch-pt1h-r15-s2): `frames watch --out NEW_DIR`; automatic incidents with lead-up/recovery, per-route session statistics, FPS-per-second report. |
| Stutters, FPS lows or sustained slow frames | [Frame-pacing captures](../../tools/debug/README.md#frame-pacing-and-stutter-captures-pt1h-r15): `frames`, `frames --out NEW_DIR`, offline `frames --input frames.json --out NEW_DIR`, `timeline --stutter`; slowdown episodes, HTML, CSV, JSON and Perfetto evidence. [Choose the next investigation](../../tools/debug/README.md#choose-the-next-investigation); [remaining implementation plan](../plans/stutter-diagnostics.md). |
| Script CPU, leaks, watchpoints or UI fuzzing | [Debug bridge diagnostics](../../tools/debug/README.md#hunting-stutter-leaks-and-bugs-pt1h-r8): `profile`, `objects`, `soak`, `break`, `monkey`. |
| What the GPU spends a running frame on; rewinding a flight | [Debug bridge GPU cost and rewind](../../tools/debug/README.md#gpu-cost-and-rewind-pt1h-r9): `render`, `layers`, `ablate`, `viewmode`, `rewind`. |
| Flight-model overlay; a bug report with its exact flight state | [Flight gizmos and BugIt](../../tools/debug/README.md#flight-gizmos-and-bugit-pt1h-r10): `gizmos`, `bugit`, `bugitgo`. |
| GDScript compiler warnings | `python3 tools/debug/gdscript_warnings.py --files 'area/*.gd'`; [warning baseline](../../tools/debug/README.md#hunting-stutter-leaks-and-bugs-pt1h-r8). |
| Crash, exit leaks, process RAM or disk use | [Incident bundles](../../tools/godot/README.md#incident-bundles-and-perfetto-timelines-pt1h-r5), [resource tools](../../tools/godot/README.md#process-ram-io-and-storage-pt1h-r4). |
| Bug investigation | [General playbook](debugging.md), [physics](debugging-physics.md), [graphics](debugging-graphics.md). |

### Authoring and devices

| Task | Entry point / contract |
| --- | --- |
| Aircraft Workshop | [Generation, tests, captures and analysis](../TOOLS.md#aircraft-workshop). |
| Player skin template and texture-only export | [Skin toolkit](../../tools/skins/README.md); [player tutorial](../AIRCRAFT-SKINS.md). |
| Radio/controller diagnostics | [Device report, calibration and latency](../TOOLS.md#radio-diagnostics). |
| Audio | [Audio tool contracts and dependencies](../../tools/audio/README.md). |
| Blender scene inspection or authoring | [Blender bridge and setup](../../tools/blender/README.md); apply `openrc-blender` first. |
| Toy parachute models, cloth shapes and textures | [Generator](../../tools/toy_parachute/README.md): Blender, run from a script. [Pod seats](../../research/toy-parachute/measure_seats.gd) are measured in Godot. |
| Vehicle skins, liveries, decals or material finishes | [Stock vehicle paints](../../tools/skins/README.md#stock-vehicle-paints) (`glb_inspect.py`, `paint_audit.py`, `paint_preview.gd`, `build_vehicle_paints.py`); apply `openrc-skins` first. |

### Services, CI and releases

| Task | Entry point / contract |
| --- | --- |
| See project statistics: players (telemetry), downloads, GitHub visits, clones, stars, receiver health | [Statistics dashboard](../../tools/telemetry/README.md): `dashboard.py fetch`; local operator-only HTML. |
| CI failure or evidence summary | [CI](shared.md#ci); [checked-log summary/JUnit](shared.md#evidence-summary). |
| Startup or public logos | [Startup source](../../app/assets/branding/README.md), [public identity](../../site/BRANDS.md#openrc-identity); use their generator `--check` first. |
| Website languages and metadata | [Website workflow](../../site/README.md#search-metadata-and-static-languages-web-0811). |
| GitHub visits and release download history | [Local analytics collector and daily task](../../tools/analytics/README.md); country attribution is limited to website requests. |
| Export or release | [Release sequence](../TOOLS.md#release-sequence); `app/export.sh` reserves a fresh output directory and preserves previous runs. |
| Prepare/resume a release and wait for CI efficiently | [Patient release automation](../../tools/release/README.md#patient-release-automation); `tools/release/watch.py` observes one pinned tag run, sleeps between polls and alerts on failures. |
| Build and qualify Windows Setup alongside the ZIP | [Windows Setup](../../tools/release/README.md#windows-setup) |
| Build Android test packages alongside PC and test a virtual phone | [Android preview](../../tools/android/README.md) with one bundle, a derived APK and [offline installed-game checks](../../tools/android/README.md#run-a-virtual-device). |
| Release artifact integrity or Linux ABI inventory | [Release tools](../../tools/release/README.md): input capture, final ZIP inspection, manifest and exact transferred-file verification. |

## Rules for every tool

- [Import the engine's resources](shared.md#engine) once in a fresh checkout or copy.
- Write each run to a fresh ignored directory. Read a tool's guide before using `--accept`, exports, generators or cleanup. A few older scripts [run even with `--help`](shared.md#known-broken-or-stale-tools).
- Read the verdict and the log as well as the exit code, and confirm that the cases you asked for ran.
- Keep the source unchanged during a long run. Run one rendered app per desktop, and use the [session handle or port](../../tools/debug/README.md#quick-start) you were given for every command.
- Report the platform, renderer, actual resolution and what the result does not cover.
