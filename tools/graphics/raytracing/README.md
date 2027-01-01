# Ray-tracing engine lane (VQ-RT-E)

The official engine can trace ray queries from compute passes, which is enough for the composited aircraft shadow. Putting ray-traced visibility inside the renderer's own lighting needs a patched engine. This directory holds that lane: the pinned source, an ordered patch set and the build wrapper. The [plan](../../../docs/plans/optional-ray-tracing.md#47-engine-lane) owns scope and gates; the [baseline record](../../../docs/research/ray-tracing/VQ-RT-E1/README.md) shows what an unpatched lane build reproduces.

## Build

```sh
tools/graphics/raytracing/build_lane.sh <work-dir> [editor|template_release]
```

- The first run makes `<work-dir>/godot`, a shallow checkout of the pinned commit `cafc17a192acf67903910a68aeb3c076c0907a4b`.
- Every `patches/*.patch` is applied in name order to a clean tree before each build. With no patches the result must behave like the official engine.
- The build log is `<work-dir>/build-<target>.log`. It starts with the pin and the applied patches with their hashes.
- The script stops the build when any hardware temperature sensor reaches 80 °C.
- Debian packages needed: `build-essential scons pkg-config python3-zstandard` and the X11, Wayland, audio and udev development packages that Godot's Linux guide lists.
- AccessKit is disabled because it needs a separately downloaded SDK. It does not affect rendering.

### Build on Windows

```powershell
powershell -ExecutionPolicy Bypass -File tools\graphics\raytracing\build_lane.ps1 [-WorkDir F:\openrc-rt-lane] [-Target editor|template_release|pair] [-Jobs 8] [-Extra "scons arguments"]
```

- `C:` stays free. Prefer `F:` on the owner’s workstation. With F unavailable use [the selected bulk drive](../../../docs/TOOLS.md#scratch-and-caches), including `D:` on DEVIL. The developer wrapper also supports other non-system drives on standalone machines.
- It makes the same pinned shallow checkout, applies the same patches with `git apply --check` first, and writes `<WorkDir>\build-<target>.log` with the pin and patch hashes. The exit code is SCons' exit code.
- Use Git, Python 3.11+ and `python -m pip install scons==4.10.1 zstandard` in an environment on the bulk drive. SCons detects Visual Studio with C++ tools and the Windows SDK. On a host without MSVC, set `$env:MINGW_PREFIX` to the MinGW-w64 root containing `bin\gcc.exe` and `bin\g++.exe`. The pinned Godot build reads this variable for both targets. Record the compiler version with the pair. Keep `-Extra` empty for a pair.
- It uses `platform=windows arch=x86_64 d3d12=no angle=no accesskit=no winrt=no debug_symbols=no`, the same disabled options as the native build.
- The checkout is set to `core.autocrlf false` so the LF patches apply. There is no temperature guard on Windows.
- For the [regular Club comparison](../../../research/performance/raytracing/realism/README.md#windows-club-and-fin-run) leave `RT_REALISM` unset. Include `vulkan=yes module_openrc_fireflies_enabled=no` in `-Extra`. The builder records `editor_sha256` after a successful build. Keep the complete log with the executable.
- The [X1 Windows editor](../../../docs/research/ray-tracing/VQ-RT-X1/README.md) used MinGW on the RTX 3090 workstation. Export template and package qualification remain separate.

A full editor build took 19 minutes with four jobs on a Ryzen 5 5500. Later builds reuse the objects.

### Windows experimental package

[VQ-RT C.1](../../../docs/plans/optional-ray-tracing.md#63-deliver-the-windows-experiment) produces a private portable candidate for single-player flight. Use a clean, isolated checkout with LF files and a fresh work directory for each command that creates output. Choose a [bulk drive](../../../docs/TOOLS.md#scratch-and-caches) for the checkout, build, tools, caches and export. Substitute `U:` or `D:` for `F:` throughout when needed. Use the [host rules](../../../docs/tools/test-hosts.md) first. Build the pair on an admitted Windows x86_64 host. On an enrolled desktop use the managed export below. Leave the normal release pipeline and enrollment intact.

1. Use the Windows prerequisites above and a short checkout path. Set `OPENRC_NK_TOOL_ROOT` to the directory on the chosen drive containing the [qualified Windows kernel and its oracle evidence](../../../research/native-kernel/README.md#windows-build-nk-4). Install that kernel in the checkout. For the [ground vehicle installation](../../../research/rc-monster-truck/native/README.md#installing-and-exporting), stage the Windows and Linux x86_64 libraries, both current build receipts and the pinned `LICENSE.godot-cpp.md` in `.tools/native-ground-vehicle/`. Run `python -B research/rc-monster-truck/native/build.py --install-only`. Both platforms are required for the installation receipt. The Windows package includes only the Windows library. For reuse, take `rc-native-linux`, `rc-native-windows` and `nk4-native-windows-build` from the same successful [CI workflow](../../../.github/workflows/ci.yml) on the base revision. Verify the archive digests. Use the ground libraries and platform receipts with the Linux artifact’s `godot-cpp/LICENSE.md`. Keep the kernel artifact’s `app/native/kernel` files together, with `tmp/native-kernel-windows` as the tool root. The NK-4 CI archive omits `app/native/kernel/LICENSE.godot-cpp.md`. For matching godot-cpp revisions, copy the verified ground license there too. The [exporter](package_windows.py) checks it against the kernel lock and [license digest](../../../research/native-slipstream/sources.json) before submission and on the final package. Rebuild if the current source or verification evidence fails the receipt checks.
2. Build the regular engine pair. Stop at the first failure. Use a new path after an interrupted job.

```powershell
$env:OPENRC_TELEMETRY_DISABLE = '1'
$rt = 'tools\graphics\raytracing'
$pair = 'F:\rt-c1\engine-pair.json'
powershell -ExecutionPolicy Bypass -File "$rt\build_lane.ps1" -Target pair -WorkDir F:\rt-c1 -Jobs 8
if ($LASTEXITCODE) { throw 'Engine pair failed' }
```

3. **Enrolled Windows desktop.** After releasing the build reservation, submit the [fixed export](windows_export.py) from that same clean checkout. The authority must support [Windows file signatures](../../testqueue/snapshots.py) for tracked launchers. Keep the tracked `.cmd` files in place. Keep the checkout and ticket until the job finishes.

```powershell
$env:OPENRC_TESTQUEUE_OWNER = 'rt-package'
python -B "$rt\windows_export.py" --pair $pair --tool-root "$env:OPENRC_NK_TOOL_ROOT"
if ($LASTEXITCODE) { throw 'Managed export failed' }
```

The [exclusive queue](../../testqueue/README.md#presets) captures the installed native libraries and receipts. The launcher adds both engine binaries, the pair receipt, pinned engine notices, cited oracle JSON files and the negative-control DLL. The worker uses the enrolled official editor for qualification checks. The paired custom editor imports and exports inside the owned attempt. Inspect `verdict.json` and `rt-package/checks`. Only use `rt-package/verified-copy` after a successful verdict and matching manifest digest. Keep that copy and the evidence on the bulk drive before retention runs. Without a validation archive the job stops at copy verification.

#### Check the paired editor and portable copy

For C.1, add `--validation-zip F:\rt-c1\Validation_Layers_Windows_64.zip` to the managed launcher above. Use the unmodified [Khronos Windows x64 archive](https://github.com/KhronosGroup/Vulkan-ValidationLayers/releases/tag/nightly) from revision `0f428195cb9611e92f0f46905d2b005fef7089f8`. Nightly assets rotate. Keep a local copy. The [check](windows_package_check.py) pins the archive SHA-256 and rechecks it in the attempt. A new archive needs a reviewed pin and a matching layer diagnostic. Never put validation DLLs into the portable directory.

The [Vulkan loader](https://github.com/KhronosGroup/Vulkan-Loader/blob/main/docs/LoaderLayerInterface.md#exception-for-elevated-privileges) ignores private layer paths for elevated processes. On an elevated Windows worker the [F2 helper](standard_editor.py) starts the paired editor with a restricted standard user token at medium integrity. It keeps the job, pipes and exit status. Leave the worker configuration and registry alone. The player launches inherit no layer overrides.

1. Read `rt-package/runtime/f2`. Require the paired editor, 91 or more passing surface checks on NVIDIA Vulkan, explicit confirmation of synchronization validation from the layer and no validation errors.
2. Read `runtime/high` and `runtime/standard`. The two checked launches use separate profiles and the same verified executable. Match the commit, experimental variant, native kernel digest, adapter and 1920×1080 Stik close-up at Club Field. Require active Full High with engine ownership and 16/4/1 rays in Vulkan, then a Standard OpenGL capture with tracing off.
3. Keep `runtime/result.json`, the two stills and the editor and package logs with the manifest. The direct captures check startup and binding. Use the [menu route](#menu-and-recovery-evidence) for persistence and recovery, and a separate native flight for timing.

#### Standalone export

**Standalone Windows only.** Use this export command instead of queue submission.

```powershell
python -B "$rt\package_windows.py" export --pair $pair --tool-root "$env:OPENRC_NK_TOOL_ROOT" --output F:\rt-app
if ($LASTEXITCODE) { throw 'Export failed' }
python -B "$rt\package_windows.py" verify --pair $pair --package F:\rt-app\portable
```

Keep the pair, build logs, `checks/` and clean source checkout for verification. Copy the entire portable directory to a new location and repeat `verify` there against that same checkout and pair before running the executable. Keep the previous working build available. This workflow produces a private candidate with no signing, publishing or release qualification.

The [pair builder](build_lane.ps1) freezes the 24 regular [patches](patches.sha256) through 0025 and builds both targets from the same index with Vulkan enabled. Patch 0020 is applied with its module disabled because the kernel registers the same firefly class. Research patches and extra compiler options are excluded. The [exporter](package_windows.py) derives a private Windows preset, retains resource filters and changes the application name in a disposable project. The new name separates even the early `user://renderer.cfg` read from normal profiles. Home shows **RT Experimental**. A fresh profile requests Full High when scene queries are offered. Admission can reduce it or keep raster. The ordinary build keeps its existing default.

`rt-manifest.json` records source, pair, embedded pack and exact file inventory including the kernel, ground vehicle library, [player instructions](windows-player.txt) and notices. Verify compares the executable's PE code with the paired template and checks the packed identity and policy. The NK-4 receipt keeps the official **qualification** editor. The embedded `rt_engine` binds the **export** editor and template separately. Only the Windows experimental feature accepts that combination. The checks cover the solver, mirrored sources, native ABI, descriptor and six embedded qualification scripts. They establish consistency. Qualify each new pair with [F2](../../../research/performance/raytracing/README.md#f2-known-answer-ray-queries), synchronization validation, the two startup checks above and a separate native replay. A different compiler can affect numerical results.

### Menu and recovery evidence

Use an isolated profile, a window at 1920×1080, product telemetry disabled and no developer arguments. Launch `OpenRC Simulator RT Experimental.exe` normally. For the diagnostic run only, set `OPENRC_RT_SMOKE=1` in the launch environment. [The recorder](../../../app/app_state/rt_smoke.gd) appends to `user://rt-smoke.jsonl` under the experimental application name. Keep the file with the manifest and any restart logs. Use a clean log for each attempt. Unset the variable for timing.

- Select High graphics and restart if offered. At Home choose Full at High quality, Keep, then fly the Ugly Stik at Club Field at noon. Fly for several seconds and return Home. Check `home → keep → flight_ready → flight_end → home` within the active build. Match the executable hash, empty package error, GPU, Vulkan Forward+, actual size, no RT or user arguments, menu route and `physics.identity.backend = native`. A ready event alone can still be binding.
- At `flight_end` require effective Full High, a confirmed live engine scene, aircraft and engine ownership, positive submitted frames and traced instances, active rays at 16/4/1, zero debug flags and no effect or engine error. Verify visually. Home should clear ownership, scene and latch. Keep Off, fly again and return Home. Require no controller, admission, active tracing or latch in the Off flight. Restart in Standard, Keep an unrelated display change, then return to High. Confirm Off persists.
- Separately try an unsupported setup such as projected shadows. Check the displayed reason and raster flight. In a disposable profile interrupt only the test process during a latched flight. Relaunch, verify refusal, then Keep Off and confirm recovery. Never clear another process's lease. Compare identical accepted inputs on the same native backend separately. The log cannot prove replay equality, visual quality or frame pacing.

For a **separate C.4 dusk flight**, save Full High and Automatic shadows before starting the diagnostic process. Use one fresh log per aircraft. From Home choose Club Field, Blue hour and Runway. Fly the Ugly Stik or the stock Research Trainer (X-Cell physics, HX-700 model). Capture the aircraft, its paint and the landing beam on the ground. Wait for the scene to settle, end the flight and return Home. Keep the four events separate from the noon sequence. Run the following command with `--dusk stik` or `--dusk hx` on the matching log.

```sh
python3 -B -m tools.graphics.raytracing.windows_menu_check --dusk hx /path/to/rt-manifest.json /path/to/full/rt-smoke.jsonl --off-control /path/to/off/rt-smoke.jsonl
```

- For a paired check, repeat with Off in a fresh log, keeping the same paint, weather, camera, exposure and light mode. The optional `--off-control` checks separate sessions on the same build, GPU and graphics profile, matching paint and an idle raster path. Verify the view, sky, exposure and light mode from the settings and captures. Omit the option only to inspect a single Full flight.
- Require `home → flight_ready → flight_end → home`, one process, the manifest's native kernel, advancing simulation ticks, unchanged paint and a Club sun elevation near −4° at both flight transitions. Use a fresh export containing [the recorder](../../../app/app_state/rt_smoke.gd) with helicopter support. Older logs cannot qualify. The checker rejects a replacement helicopter model.
- Require `landing_selected > 0` at flight end. Compare `nav_selected` to the installed kit and scene light budget. These counts describe selection. Field lights alone can produce positive matches. Check the visible landing beam on grass with All versus Navigation at the same pose.
- For a start with the sun already suspended, check `flight_end` for a live integrated engine scene, `lamps_confirmed=true`, effective Full High and `runtime_reason=shadow_suspended`. The directional counter `frames_submitted` may stay zero, with `scene_confirmed`, `engine_owns_casters` and `owns_aircraft` false. The engine ownership API must still be enabled. Never infer a sun handoff from a lamp match.
- Check positive `engine.tlas_instances`, `engine.traced_instances`, `engine.light_count` and `engine.lights_matched`, four light samples at High, zero debug flags and no engine or effect error. The match count belongs to the last light buffer. It can differ from the submitted count and cannot identify a shaded pixel. Missing counters on older builds mean unknown. Check that Home releases the scene and marker and Settings retains the last flight's result.

For the [offline recorder check](windows_menu_check.py), follow this order on the experimental profile. Fresh High defaults to Full. Keep Off first, then Keep Full so both choices have a saved event. After the two flights and the Standard round trip above, Keep Projected while Off, Keep Full and fly. Return Home, Keep Automatic shadows and interrupt the next Full flight after confirming a live scene and marker. Relaunch and fly once with the warning still present. Return Home, Keep Off, fly again and return Home. From the repository root run

```sh
python3 -B -m tools.graphics.raytracing.windows_menu_check /path/to/rt-manifest.json /path/to/rt-smoke.jsonl
```

Use the verified manifest. If a desktop handoff splits the log, supply all files in launch order. The checker allows repeated Home launches at the three restarts and checks each process. Keep the unmodified preferences, marker and file hashes across any handoff. Check the unrelated Standard setting on disk before and after restart. Review the warnings and flight images separately. Record overlapping F10 logs with the same start and controls, stop recording before interrupting the game and run [exact replay](../../flight_log/flight_log.py) with the verified executable. Compare common ticks. Leave the recorder off for C.2.

## Patches

The table follows build order. Each result applies to its recorded patch set. The [optional realism series](#optional-realism-experiments) is separate.

| Patch | Adds | Evidence |
| --- | --- | --- |
| `0001-openrc-rt-sun-visibility.patch` | The startup setting `rendering/openrc/ray_tracing/scene_queries`, the TLAS and parameter bindings in the Forward+ scene shader, the sun's traced visibility in the directional-light loop, and `RenderingServer.openrc_rt_is_available`, `openrc_rt_set_scene`, `openrc_rt_get_status` | [E3](../../../docs/research/ray-tracing/VQ-RT-E3/README.md) |
| `0002-openrc-rt-light-visibility.patch` | Traced visibility for listed omni and spot lights, and `RenderingServer.openrc_rt_set_lights` | [N1](../../../docs/research/ray-tracing/VQ-RT-N1/README.md) |
| `0003-openrc-rt-lean-idle.patch` | A specialization constant that removes the ray-query code from pipelines while nothing is traced; capped ray-origin offset; `active` in the status | [E3](../../../docs/research/ray-tracing/VQ-RT-E3/README.md#after-patch-0003) |
| `0004-openrc-rt-ambient-visibility.patch` | Ray-traced ambient occlusion joined with the screen-space term, and `RenderingServer.openrc_rt_set_ambient` | [O1](../../../docs/research/ray-tracing/VQ-RT-O1/README.md) |
| `0005-openrc-rt-idle-cost.patch` | Teaches the engine's vendored SPIR-V specializer (`thirdparty/re-spirv`) the ray-query instructions, so scene shaders that declare them are still specialized and pruned. Without it every scene pipeline fell back to unspecialized code while the startup setting was on. SHA-256 `de26d210…a87105c` | [E3](../../../docs/research/ray-tracing/VQ-RT-E3/README.md#patch-0005-the-idle-cost) |
| `0006-openrc-rt-engine-caster-scene.patch` | Stage 1 of the engine-owned caster scene: `instance_set_openrc_rt_caster`, `openrc_rt_set_engine_scene`, BLAS from the raster buffers, a TLAS per frame and 16 engine-computed bounds. The original probe passed validation. [Full](../../../app/render/ray_tracing/settings.gd) requests this scene automatically. `--rt_scene=engine` is a developer override. | [E4](../../../docs/research/ray-tracing/VQ-RT-E4/README.md) |
| `0007-openrc-rt-specular-occlusion.patch` | Ray-traced specular occlusion for glossy surfaces and `RenderingServer.openrc_rt_set_specular`; the parameter block grows to 464 bytes | [R0](../../../docs/research/ray-tracing/VQ-RT-R0/README.md) |
| `0008-openrc-rt-engine-scene-multimesh.patch` | MultiMesh batches in the engine-owned caster scene: one TLAS instance per visible item. Built; its probe passes 14 checks | [E4](../../../docs/research/ray-tracing/VQ-RT-E4/README.md) |
| `0009-openrc-rt-light-shadow-quality.patch` | Lamp shadows with more than one sample share their rays across each 2×2 pixel quad, with the same ray count, so a wide penumbra no longer breaks into single-pixel dots. Shader only. Needs subgroup quad operations in fragment shaders. Built and checked; SHA-256 `36cfce32…7b2c` | [Night light audit](../../../docs/research/night-flight-lighting/night-light-audit-2026-12-11.md#grain-in-traced-lamp-light) |
| `0010-openrc-rt-reflection-hit-color.patch` | Built; its probe passes. A colour per caster, carried in the TLAS instance index, so a blocked reflection shows the caster's colour lit by sky and sun instead of black; `instance_set_openrc_rt_caster_color` | [R0](../../../docs/research/ray-tracing/VQ-RT-R0/README.md) |
| `0011-openrc-rt-engine-shadow-ownership.patch` | Built; its probe passes 28 checks. Applies after 0010: the engine excludes an instance from the sun's shadow maps only in frames where it traces it fully; shading limited to the engine scenario; index range check; `openrc_rt_instance_is_traced` | [E4 review](../../../docs/research/ray-tracing/VQ-RT-E4/README.md#independent-review) |
| `0013-openrc-rt-engine-scene-bounds.patch` | Built on Windows and Linux; its probe shows identical images with the bound tests on and off, and the engine scene's flight cost falls by 0.02 to 0.04 ms at 1080p. One enclosing bound tested before the caster spheres, a sphere reduction that merges by added volume and is cached while nothing moves, and `openrc_rt_set_debug_flags`; the parameter block grows to 512 bytes. Aimed at the engine scene costing three times the script scene for one aircraft. SHA-256 `16526fa8…bd7e` | [X1](../../../docs/research/ray-tracing/VQ-RT-X1/README.md#flight-cost) |
| `0014-openrc-worker-pool-exit-hang.patch` | Built on Linux. Independent of ray tracing; applies on the bare pin too. Fixes the exit that never finishes when low-priority worker tasks are queued at quit (upstream issue #126038): during the pool's exit wait, a worker that finds the queues empty wakes the workers that have not reported idle. The issue's script exits 10 of 10 times and the night capture 3 of 3. Its header is written as an upstream report. SHA-256 `6365f4ff…5a19` | [Host crashes and the shutdown deadlock](../../../docs/research/ray-tracing/2026-12-12-test-host-crashes.md#the-shutdown-deadlock) |
| `0015-openrc-rt-foliage-coverage.patch` | Built on Linux; its probe passes 39 checks with no validation errors, and F2, feature-off identity and the earlier probes still pass. Partially covering casters for foliage (VQ-RT-M1 stage 1, no texture): `instance_set_openrc_rt_caster_coverage(instance, coverage, cells)` makes a caster block a fixed, hashed fraction of each triangle's K×K barycentric cells, the same every frame. The coverage mark also admits alpha-tested surfaces, which are traced opaque at coverage 1. `openrc_rt_set_coverage_rays` chooses the rays that meet them: sun and lamps by default, not ambient or specular. The data travels in the TLAS instance's shader binding table record offset, through a new RD field. A specialization bit keeps scenes without foliage on the opaque-only path: the scripted flight's p50 changed by +0.02 ms on average over four pairs, within the spread of the runs without the patch. SHA-256 `fb10d95b…3883` | [plan step](../../../docs/plans/optional-ray-tracing.md#64-later-tiers) |
| `0016-openrc-rt-lights16-emission.patch` | Built on Linux; its probe passes 33 checks with no validation errors, and F2, feature-off identity and the earlier probes still pass. VQ-RT-N2, engine side. `openrc_rt_set_lights` traces up to 16 lights (`max_lights` in the status). The light storage now matches each omni and spot light to the list once per render on the CPU and stores the slot in the light's unused `LightData` padding, so the shader no longer searches the list per light and fragment. `instance_set_openrc_rt_caster_emission(instance, emission, energy, emission_only)` adds a caster's own light to its reflections, in the units of the scene's `EMISSION`. The emission travels as a slot in bits 8–15 of the TLAS record offset of opaque instances, into a 32-entry table in the parameter block, which grows to 1152 bytes. An emission-only caster carries instance mask `0x04`, which only specular rays include. A specialization bit removes the emission lookup while nothing emits. With a coverage mark below 1, a surface whose shader uses `discard` takes the coverage like an alpha-tested one (`discard_traced_coverage`). Scripted flight p50 with every term traced and nothing emissive: 3.11 ms against 3.26 ms before, over four alternating pairs. SHA-256 `0c13e0b3…2a07` | [plan step](../../../docs/plans/optional-ray-tracing.md#64-later-tiers) |
| `0017-openrc-rt-foliage-receivers.patch` | Built on Linux; its probe passes 61 checks with no validation errors, and F2, feature-off identity and the earlier probes still pass. VQ-RT-M1b: foliage does not shadow foliage. A receiver whose instance has a coverage mark below 1 (plain or MultiMesh) traces its sun and lamp shadow rays against opaque casters only, so leaves and trunks keep the shadows of buildings, terrain, aircraft and trunks but not of leaf cards; every other receiver keeps the leaf shadows, and ambient and specular rays keep `openrc_rt_set_coverage_rays`. The signal is bit 0 of the instance data flags, unused at the pin. `openrc_rt_set_coverage_self_shadow(strength)`: 0 by default, 1 the full self-shadowing of 0015/0016, in between a stratified share of each receiver's rays, each still traced once; `coverage_self_shadow` in the status. In the game the canopy is as bright as with the official engine again while the trees' ground shadows stay. With vegetation traced the scripted flight's frames near trees fall from 9–21 ms to 4–5 ms; with vegetation off its p50 is unchanged (+0.002 and +0.007 ms over two pairs). SHA-256 `94db9e44…abaeb` | [M1 comparison](../../../docs/research/ray-tracing/VQ-RT-M1/foliage-receivers-2026-12-12.jpg) |
| `0018-openrc-rt-quad-shared-occlusion.patch` | Built and checked on Windows (RTX 3090): the shader compiles, F2 passes 90 checks, the feature-off capture equals the official engine's and, with the sharing switched off, the Full-mode close-up equals the 0017 build's byte for byte; built on Linux, not run there. Defect D3 of [S7](../../../docs/research/ray-tracing/VQ-RT-S7/README.md): the traced ambient and specular occlusion share their rays across each 2×2 pixel quad, as 0009 did for lamps, with the same ray count per fragment, so the white fin's speckle is mostly gone. A neighbour shares only when both pixels are covered and their geometric normals differ by less than about 25° and their view distances by less than 5 %; specular shares its blocked hit colour weighted by blockage. `openrc_rt_set_debug_flags` bit 1 (the game's `--rt_debug_flags=2`) turns the sharing off. Cost inside the run-to-run spread (−0.004 ms at 1080p). No API change. SHA-256 `0f2f57e6…47d8` | [S7](../../../docs/research/ray-tracing/VQ-RT-S7/README.md#run-13-patch-0018-and-the-repairs) |
| `0019-openrc-rt-native-light-sources.patch` | Matches spots and omnis by their native light resource ID, including co-located lamps. The renderer reports its source capacity through `max_light_sources`. At Scene lights → Maximum the app offers every eligible active source. Earlier packages use their original positional API. | [32-light receiver check](../../../research/performance/raytracing/native_light_capacity.gd) · [Scene-light budgets](../../../docs/plans/local-lights.md#levels-and-budget) |
| `0020-openrc-fireflies-module.patch` | SC-FIREFLY-RT, independent of ray tracing: a module `openrc_fireflies` that registers `OpenRCNativeFireflies`, the same sparse firefly population and API as the native kernel's binding, for lane builds without the native kernel. The [isolated native flight editor](../../../docs/research/ray-tracing/VQ-RTL-H3/README.md#native-flight-editor) uses the kernel implementation alone to avoid duplicate registration. Its `ambient_fireflies.hpp` is a copy of `research/native-kernel/src/ambient_fireflies.hpp`; `check_firefly_header.py` fails when they differ. Built on Windows (RTX 3090) on 2026-12-13; a headless probe instantiates the class and evaluates a population | [SC-FIREFLY-RT](../../../docs/research/scenery-investigations/SC-FIREFLY-RT/README.md) |
| `0021-openrc-rt-dedicated-vram.patch` | `RenderingDevice.openrc_rt_get_dedicated_vram_mib()` reports the selected discrete Vulkan adapter’s total device-local heap capacity rounded down to MiB. `openrc_rt_get_local_allocations_mib()` reports its current VMA allocations on those heaps rounded up to MiB. Both return zero for unknown capacity. These values cannot establish free memory. | [F3 memory admission](../../../docs/plans/optional-ray-tracing.md#61-foundation) |
| `0022-openrc-rt-surface-receiver.patch` | Sun and lamp shadows keep the material’s light lookup. Ambient and glossy rays leave the visible triangle even when thin covering shifts `LIGHT_VERTEX`. | [Green low-sun bank](../../../research/performance/raytracing/realism/README.md#green-low-sun-bank) |
| `0023-openrc-win32-vulkan-instance.patch` | Supply the application module handle for Win32 Vulkan surfaces when the engine starts with a null instance. | [Windows validation](../../../docs/research/ray-tracing/2026-12-27-audit.md#windows-experimental-pair) |
| `0024-openrc-rt-mixed-caster-ownership.patch` | Keep native sun shadows for a mesh or MultiMesh with a skipped alpha-tested caster. Supported surfaces still contribute to ray queries. | [Mixed-surface ownership probe](../../../research/performance/raytracing/e4_ownership_probe.gd) |
| `0025-openrc-rt-polished-reflections.patch` | Use a stable direction on polished receivers and give the current pixel more weight in a shared glossy estimate. The one-ray budget stays fixed. | [Mustang comparison](../../../docs/research/ray-tracing/2026-12-27-audit.md#workbench-and-polished-reflections) |

There is no patch 0012: it was written from a wrong reading of the exit hang and retired when 0014 fixed the real cause.

With the startup setting off, a build with patches 0001–0011 gave a byte-identical game capture to the official engine and passed the known-answer fixture.

## Rules

- One patch per seam, numbered, each also offered upstream where it is a general fix.
- A lane build is a different engine from the official one. Before it ships it needs its own native-kernel, replay and package checks, like the other custom-engine products under [`tools/graphics/`](../README.md).
- Run GPU checks through [`run_gpu_fixture.sh`](../../../research/performance/raytracing/README.md#guarded-runner).

## Optional realism experiments

Set `RT_REALISM=1` in the build environment to append the [research series](../../../research/performance/raytracing/realism/series) after the regular patches. The default lane excludes the series. Keep a separate disposable work directory for the research build. Both wrappers replace changes in their Godot source directory. Check the build log for the ordered names and hashes. [Runtime switches and fixtures](../../../research/performance/raytracing/realism/README.md) On an enrolled Windows machine use the [Windows wing and coverage run](../../../research/performance/raytracing/realism/README.md#windows-wing-and-coverage-run) for the GPU fixtures.

```sh
RT_REALISM=1 tools/graphics/raytracing/build_lane.sh /path/to/research-work editor
```

```powershell
$env:RT_REALISM = '1'
try {
    powershell -ExecutionPolicy Bypass -File tools\graphics\raytracing\build_lane.ps1 -WorkDir F:\openrc-rt-research
} finally {
    Remove-Item Env:RT_REALISM
}
```
