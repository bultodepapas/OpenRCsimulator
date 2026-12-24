# Smoke checks and native comparison tools

Run these checks from the repository root. Use the pinned Godot 4.8-beta2 executable and import resources on a fresh checkout. The examples use PowerShell and the `$GodotWindows` variable from developer setup. On Linux the resolver is `app/get-godot.sh`. Send compatible headless checks through the configured test pool. Without a pool, the checked runner on an enrolled host requires local admission. Use the rendered and performance commands on a private runner or through the qualified shared-host route. Record the actual display, renderer and adapter. [Developer setup](../../docs/TOOLS.md#developer-setup) · [Running a focused check](../../docs/tools/shared.md#one-godot-script) · [Shared-host admission](../testqueue/README.md)

On Windows, set both `TEMP` and `TMP` to an approved scratch location off `C:` before running this block. Each command below uses its own output label and file or subdirectory. Start a new run directory when repeating an example. [Scratch locations](../../docs/TOOLS.md#scratch-and-caches)

```powershell
$SmokeRun = Join-Path $env:TEMP ("openrc-smoke-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $SmokeRun | Out-Null
$Checks = Join-Path $SmokeRun "checks"
$Compat = @('--rendering-method', 'gl_compatibility', '--rendering-driver', 'opengl3', '--audio-driver', 'Dummy')
```

## Contracts and focused checks

The customization generator emits v4 companions and their registered overlays. Presentation proof v3 covers 28 ordered text paths. Record the app and native backend identities separately. Updating generated pins leaves saved immutable revisions on their original pins. Follow the generation order when changing authored inputs, then check the output and fixtures. [Generation order](../../docs/aircraft/model-packages.md#regenerate-and-verify) · [Outlet authoring and migration](../../docs/SMOKE.md#authoring-outlets-and-sources)

```sh
python3 research/aircraft-standardization/build_customization.py --check
python3 -m unittest discover -s research/aircraft-standardization -p test_customization.py
```

```powershell
python tools/godot/run_checked.py --out-dir $Checks --label smoke-bindings --timeout 60 --require-text '0 failed' -- $GodotWindows --headless --path app --audio-driver Dummy --script res://tests/test_smoke_bindings.gd
```

Use the appropriate script and completion marker. The checked runner's `report.json` records the verdict in `ok`. The common app test runner also discovers the focused suites. [Checked runner](../godot/README.md) · [App suite](../../docs/tools/shared.md#full-app-suite)

| Scope | Scripts under `app/tests/` |
| --- | --- |
| Profile schema, migration and authored transforms | `test_workshop_presentation.gd`, `test_aircraft_customization.gd`, `test_smoke_bindings.gd` |
| Source, renderer and scheduling | `test_smoke_system.gd`, `test_smoke_renderer_v2.gd`, `test_smoke_air.gd`, `test_smoke_profiles.gd`, `test_smoke_schedule_steady.gd` |
| Native propeller wash | `test_native_endpoint_wash.gd`. Require `native endpoint wash: 13 checks, 0 failed` with the verified library. A successful process can report `NK8C_SKIP`. |
| Presentation proof and package fixtures | `test_presentation_sources.gd` |
| Workshop controls, preview and history | `test_workshop_smoke_controls.gd`, `test_workshop_customization.gd`, `test_workshop_smoke.gd`, `test_workshop_smoke_preview.gd` |
| Immutable storage, bundles and reviewed copies | `test_workshop_store.gd`, `test_workshop_bundle.gd`, `test_workshop_profile_transfer.gd` |
| AUX, controller and stock flight | `test_smoke_aux.gd`, `test_controller_aux_runtime.gd`, `test_controller_aux_setup.gd`, `test_engine_smoke.gd`, `test_avanti_smoke.gd` |

## Native stock/profile comparison

`benchmark_flight.gd` runs the production activity without live pilot input. It resumes bare focus-loss pauses and preserves crash, fault and hold guards. This example selects Vantage Jet at half power in chase view. Use the same settings and a new filename for each OFF and ON arm. Select a single-source stock `glow_prop` installation such as the standard Stik for a matched legacy arm (`--smoke=on --smoke-pump=on --smoke-backend=legacy`). Keep timing separate from capture and readback. The smoke qualification plan owns the workload, repetition, platform and adoption gates. [Benchmark harness](benchmark_flight.gd) · [Qualification](../../docs/SMOKE-PLAN.md#performance-rollout-and-removal)

```powershell
$Bench = (Resolve-Path tools/smoke/benchmark_flight.gd).Path
$Flight = @('--aircraft=sebart-avanti-s-a200-p100rx', '--start=airborne_half_power', '--alt=200', '--view=chase', '--warmup=10', '--t=60', '--soundscape=off', '--scenery=off', '--birds=off', '--crash-effects=off', '--companions=0')
python tools/godot/run_checked.py --out-dir $Checks --label smoke-off --timeout 115 -- $GodotWindows --path app @Compat --script $Bench -- @Flight --smoke=off "--frametimes=$SmokeRun/off.json"
python tools/godot/run_checked.py --out-dir $Checks --label smoke-on --timeout 115 -- $GodotWindows --path app @Compat --script $Bench -- @Flight --smoke=on --smoke-pump=on "--frametimes=$SmokeRun/on.json"
```

Keep the frametimes JSON and its `.json.smoke.json` sidecar. Read sample completion and sim/wall time from the frametimes report. Inspect crash, hold and pause state and any unattended resumes. The harness counts emitting frames and peak capacity only on the profile renderer, and includes warmup in the observed-frame count. For legacy, inspect its own activity and captures. Retain source/configuration, allocation, frame intervals, draw calls and observer settings. Capped desktop frame intervals cannot isolate GPU cost. [Historical matched runs and final-source retry](../../docs/research/smoke-investigations/SM-16-23/README.md#captures-performance-and-remaining-qualification)

```powershell
python tools/godot/run_checked.py --out-dir $Checks --label smoke-lifecycle --timeout 180 -- $GodotWindows --path app @Compat --script res://tests/test_smoke_renderer_v2.gd -- --native "--out=$SmokeRun/native" --lifecycle-cycles=50 "--lifecycle-out=$SmokeRun/lifecycle"
$StockCapture = (Resolve-Path tools/smoke/capture_avanti.gd).Path
python tools/godot/run_checked.py --out-dir $Checks --label smoke-stock --timeout 150 -- $GodotWindows --path app @Compat --script $StockCapture -- "--out=$SmokeRun/stock" --presentation-cadence=0
```

The renderer fixture writes `native.json`, images and `lifecycle.json`. Three warmup cycles precede 50 isolated configure, play, reset, stop, pause, expire and free cycles. The reports cover Godot allocator and renderer counters. Full Home/flight transitions, OS process memory and the 30-minute soak need their own measurements. [Renderer fixture](../../app/tests/test_smoke_renderer_v2.gd)

The stock capture accepts `--aircraft=<catalog-id>` for a stock profile and defaults to Vantage Jet. It manually advances eight 240 Hz ticks per 30 Hz frame. Its manual loop omits the flight activity's normal observer flush. The example explicitly requests per-tick observation for this diagnostic. The tool writes two-draw and eight-additional-draw stills of the outlet, trail and OFF residuals. Nine seconds after OFF all admitted show puffs have expired. Ordinary exhaust can continue. Use the renderer fixture for same-draw outlet attachment. [Stock capture](capture_avanti.gd) · [Flight observation cadence](../../docs/SMOKE.md#flight-observations-and-lifecycle)

## Retained legacy probes

```powershell
python tools/godot/run_checked.py --out-dir $Checks --label smoke-spacing --timeout 120 -- $GodotWindows --path tools/smoke @Compat -- "--out-dir=$SmokeRun/spacing"
python tools/godot/run_checked.py --out-dir $Checks --label smoke-legacy-stik --timeout 240 -- $GodotWindows --path app @Compat --script res://tests/capture_engine_smoke.gd -- --aircraft=jensen-das-ugly-stik-60 "--out=$SmokeRun/legacy" --soundscape=off --scenery=off --birds=off --crash-effects=off
```

The standalone Compatibility scene uses hard quads at 40 m/s and 30 FPS to compare point and swept births, seeded replay, pause, off-camera aging and alpha order. Inspect the checks and measurements in `result.json` because the scene exits normally after writing it. Image hashes cover decoded pixels. The Stik harness forces the historical backend (96 exhaust and 768 pump slots), isolates smoke/aircraft/background layers, and records real flight separately from its synthetic RPM, fast-pass and attitude cases. Its `--parse-only` mode exits before rendering. Accepted cut, depletion and restart need a flight source test. [Spacing probe](probe.gd) · [Stik capture](../../app/tests/capture_engine_smoke.gd) · [Original campaign](../../docs/research/smoke-investigations/SM-00-09/README.md)

For an exported build, use the target executable and an external harness from an isolated working directory, with `--main-pack <absolute.pck>` where supported. Retain package proofs and actual renderer/platform identity. The focused proof suite mounts positive and negative export fixtures. The full package and GPU still require their own run. The generated mask uses the project's MIT license. Future artwork needs its own license, source bytes, digest and import settings. [Package verification](../../docs/aircraft/model-packages.md#regenerate-and-verify) · [Project license](../../LICENSE)
