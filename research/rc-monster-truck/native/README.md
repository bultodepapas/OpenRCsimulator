# Native ground-vehicle evaluator

This optional GDExtension accelerates the experimental monster-truck evaluator. The GDScript implementation remains the reference and fallback. The extension does not change the aircraft catalog or aircraft dynamics, and its software parity is not physical validation of the estimated truck model.

## Contract and identity

`OpenRCGroundVehicleNative.evaluate(state, model, controls, road_batch, calculate_energy, adaptive_friction)` evaluates the same boundary as `VehicleDynamics._evaluate`. State is the existing 31-value `PackedFloat64Array`; model and controls are normalized dictionaries. Controls may include `external_generalized_force`, a finite 14-value `PackedFloat64Array` added to the generalized right-hand side before the mass solve and contact-friction solve. Omitting it follows the legacy evaluator path. The road callback receives one flat batch of north/east coordinates and returns the corresponding height, NED normal, friction and rolling values. The result uses the production evaluator's keys and packed-array types. Malformed inputs, invalid road samples and singular geometry return `{ok: false, error: ...}` without a partial result.

`OpenRCGroundVehicleNative.sample_lake_terrain(lake, north, east, base)` is an optional terrain helper for validated lake dictionaries. It receives the three-float dry microrelief sample and returns `[height_up_m, slope_north, slope_east, signed_shore_distance_m]`, or an empty array for malformed input. Its float64 polygon, bank/shore, bed-profile and ±0.025 m finite-difference operations match the shared GDScript implementation. It uses an outer bank AABB early-out and does not approximate the lake surface with a terrain cache. `AirfieldCourse` uses it only when the native backend is active; the reference path continues to use the shared GDScript sampler.

The numerical core stores simulation values as IEEE-754 `double`; it does not use Godot vector types as simulation state. Its identity is ABI `1`, backend version `openrc-ground-vehicle-native-evaluate-v3`, and solver version `openrc-ground-vehicle-dynamics-rk4-v9`. `backend_identity()` reads the current platform row from `build-receipt.json` and reports the backend, ABI/solver versions, and source, toolchain and binary SHA-256 values. A session freezes this identity and rejects a checkpoint or replay from another backend build.

Session also binds the integration adapter source or exported bytecode artifact. Both the adapter and the verified binary participate in the selected policy. The [2026-10-15 audit](../../../docs/research/rc-monster-truck/RCV-audit-2026-10-15/native/README.md) records Windows/Linux v5 builds, 733 evaluator parity checks per platform and exact lake-sampler parity. Those and the earlier release-package results below remain dated evidence for their original solver.

The [v6 passivity evidence](../../../docs/research/rc-monster-truck/RCV-runtime/README.md#tire-and-brake-passivity-rcv-09-r3--a6-f6-2026-11-08) records the isolated Windows evaluator build and its scope.

The [RCV-09-R2 handling revision](../../../docs/research/rc-monster-truck/RCV-handling/README.md) adds mobility-metric friction-circle projection, a 128-sweep cap with adaptive update tolerances, cached mobility blocks, corrected hub slip-angle telemetry and optional fixed axle brake allocation. Cap exhaustion remains a bounded result, not a convergence certificate.

## Native integration for both trucks

[RCV-46](../../../docs/plans/rc-native-dynamics.md) adds two methods to the existing ABI.
Rebuild and install after updating the checkout. A valid older library can still
report `native` for force evaluation alone.

- `integrate_body` advances the shared 31 values. The Bisonte session supplies
  its existing first derivative. The independent body step and the nitro adapter
  request the first derivative inside C++. The stage callback returns a dry
  road batch or the derivative composed by the existing water and wall handlers.
  Wrapped Bisonte stages keep all their callbacks through the script policy.
- `nitro_midpoint` advances engine speed and fuel and returns signed wheel
  torque. Instantaneous telemetry still evaluates the script powertrain.
- Empty results from either selected operation reject the tick. The selection
  guard, transaction and checkpoint identity remain in the session.
  The optional v4 checkpoint field `event_values_f64_base64` preserves event
  and in-progress braking measurements across JSON conversion. The metadata
  hash covers it. Older matching checkpoints retain their JSON path.

Run [the installed check](../../../app/tests/test_rcv_native_steps.gd) through
the [checked runner](../../../docs/tools/shared.md#one-godot-script) with
`--require-text 'RCV_NATIVE_STEPS verdict=pass'`. It checks the changes in
`VehicleDynamics.native_body_steps` and `NitroDynamics.native_midpoint_steps`
for both cars under automatic and forced reference selection. These process
counters count successful operations, including replay and standalone calls.
The session tick counts accepted steps. A missing method produces a skip and
fails the required marker check.

## Prepared airfield geometry

Current builds also expose `prepare_airfield_geometry(surface_rects, track)`. It validates and copies the legacy float64 surface table and the track's geometry once, returning a session-owned `OpenRCAirfieldGeometry` context. `sample(north, east)` returns separate dry terrain and track overlay channels; it does not cache coordinates or sampled values. The optional stateless `sample_airfield_geometry` entry exercises the same calculations with per-call decoding for comparison checks. Unsupported preparation returns null, and malformed queries return an empty dictionary. A course with `mounds` or `berm_back_m` needs `prepare_sculpted_eight_geometry`, which adds the [RCV-52 earthworks](../../../docs/research/rc-monster-truck/RCV-52/README.md) to the figure eight. A build without that method leaves the course on the script samplers.

Ground sessions opt into `AirfieldCourse.prepare_road`, which owns a separate snapshot of the sampler inputs, including explicit copies of packed leaves. Public `AirfieldCourse.sample` and the default `Environment.course_road` continue to observe their caller's current course.

Outside both the lake bank stencil and the wet query bounds, [RCV-47](../../../docs/research/rc-monster-truck/RCV-47/README.md) can use `sample_dry` on that context. It combines terrain, track and surface selection in C++ and returns eight float64 values (height, three normal components, friction, rolling, coverage and row index) plus the feature ID. The script validates this result and owns surface metadata, nearby walls and scenery diagnostics on both paths.

With a lake, [RCV-48b](../../../docs/research/rc-monster-truck/RCV-48b/README.md) uses the optional `prepare_lake_geometry(surface_rects, track, lake)` to validate both polygons and store the bed profile once. Inside either query region, `sample_lake` composes the bank and bed before the track and appends signed shore distance as a ninth float64 channel. The course still applies wet-zone, water depth and mud rules. The prepared road also stores the expanded track wall limits in authored order. Mutable queries, missing capabilities and rejected results retain the separate sampling routes. Forced reference selection keeps the script samplers.

The context is compiled into the existing ground extension, so its source and binary hashes enter the existing session/backend identities. It has no mutable configuration methods and adds no global cache. The build parity harness compares both geometry entry points against the script samplers by float64 bytes. The standalone `geometry_parity.gd` additionally checks complete prepared-road outputs, source mutation isolation and fallback; run it through the checked runner with a current verified extension installed. [RCV-45](../../../docs/research/rc-monster-truck/RCV-45/README.md) records the measured inputs, results and platform limits.

### Prepared contact batches

The optional [RCV-48b dry path](../../../docs/research/rc-monster-truck/RCV-48b-dry/README.md) pairs the full point sampler with `sample_dry_batch` on the same frozen context. Each eligible request returns height, three normal components, friction and rolling in solver order for up to four wheels and 64 hull probes. Scalar and batch queries share `compose_surface`. Duplicate coordinates reuse the first result within this request, including opposite signs of zero. Every center still gets a full observation.

A cached center match or prior wet cell sampling excludes the dry batch. Any point in the bank stencil or wet bounds declines the whole batch with an empty packed array. A null result or malformed channels refuse the evaluation. The forced reference path, older libraries and custom roads retain point queries. Rebuild and verify the development extension to enable this capability.

The ordinary batch declines bins that could overflow the scenery wall budget. During contact evaluation the prepared course can still sample dry terrain in one native call. It counts nearby scenery from frozen box bounds and publishes omissions in sample order after accepting the whole batch. Overlapping track walls, a nearby bridge or a repeated overflowing point in those bins send the batch back to scalar queries. The center still selects the nearest walls for collision forces.

### Prepared wet queries

On a wet center, [the wet batch](../../../docs/research/rc-monster-truck/RCV-48b-wet/README.md) can populate the current evaluation cache in two passes. The first uses all four body cells followed by the four wheel hubs. The second takes only missing coordinates from the native tire and hull request. The original full center observation remains cached. A match with the initial tick center outside that cache or possible scenery overflow defers the group to ordered point queries.

The optional `sample_lake_batch` returns the six contact channels before mud blending plus signed shore distance for lake queries. Outside both lake regions its last channel is unused. The course checks all channels and applies the same wet bounds, depth and mud functions as the full sampler. Cache entries contain just physical and wet fields. Malformed selected output rejects the evaluation. The forced reference path, older extensions and user callbacks still sample each missing point separately.

## Pinned build tools

The [toolchain lock](toolchain-lock.json) pins Godot `4.8.beta2.official.cafc17a19`, extension API `4.7`, godot-cpp `10.0.0-stable` at `507ed9d840c01a3c5b2a39af8bb4000bfac30bf5`, SCons `4.10.1` (including the wheel hash), and Python `3.9+`. The [GDU-03 checks](../../../docs/research/engine-upgrade/GDU-03/native/README.md) used beta1; their results and earlier evidence retain their original engine identity.

| Host | Compiler and SDK | Flags |
| --- | --- | --- |
| Windows x86_64 | Visual Studio `18.9.12128.139`, MSVC `14.51.36231`, Windows SDK `10.0.26100.0` | `/fp:strict`, `/EHsc` |
| Linux x86_64 | Ubuntu 24.04, GCC `13.3.0` (`13.3.0-6ubuntu2~24.04.1`) | `-fno-fast-math`, `-ffp-contract=off`, `-fexceptions` |

The per-platform exception flag is appended after godot-cpp's base compiler flags; the Linux template disables exceptions, so `-fexceptions` is needed for the evaluator's guarded input and road-callback boundary. Each build uses Godot's float64 bindings and runs a load/float64 smoke check plus the native-versus-GDScript parity harness.

On Windows, open the x64 Native Tools prompt for the pinned Visual Studio and run:

```powershell
python -B research/rc-monster-truck/native/build.py --jobs 2
```

The build script uses `.tools/Godot_v4.8-beta2_win64_console.exe` on Windows and `.tools/Godot_v4.8-beta2_linux.x86_64` on Linux by default. Pass `--godot PATH` to use a different copy of the same pinned engine. The configured Linux app CI step targets an Ubuntu 24.04 x86_64 host with the locked GCC and runs:

```sh
python3 research/rc-monster-truck/native/build.py --jobs 2 --godot "$(app/get-godot.sh)"
```

For an isolated WSL qualification that does not touch the shared `.tools` cache, run `python3 -B research/rc-monster-truck/native/verify_linux.py --jobs 2` inside Ubuntu 24.04. It writes the `.so`, parity log and verification report under `tmp/rcv-native-linux/`; use `--source-root` or `--godot` if the checkout or pinned Linux Godot binary is elsewhere.

The CI workflow uploads the Linux library, platform receipt and parity log from the Linux native job, and the matching Windows files from the Windows native job. Both uploads explicitly enable hidden-path inclusion because these generated files live under `.tools`; the [pinned upload action](https://github.com/actions/upload-artifact/blob/ea165f8d65b6e75b540449e92b4886f43607fa02/action.yml) otherwise excludes hidden paths by default.

The previous Windows and isolated WSL Ubuntu builds passed GDExtension load/float64 smoke and 50 evaluator parity checks for evaluator-v2/solver-v3. Their dated evidence is retained in [the handling verification](../../../docs/research/rc-monster-truck/RCV-handling/performance-native-final/README.md); it does not qualify evaluator-v3/solver-v4. Windows used the pinned MSVC/SDK; its installed Visual Studio shell reported 18.10.4, while the lock's distribution label remains 18.9.12128.139. WSL qualification used Ubuntu 24.04, GCC 13.3.0 and the pinned Linux Godot binary. The timing probe used a debug Godot engine with a `template_release` extension; these short evaluator timings do not qualify exported-release performance.

## Windows development with MinGW

The Névé 360 requires `evaluate_tracks_v2`. An older DLL can run trucks natively while the tracked vehicle falls back to GDScript. Check the selected backend before timing a drive.

On a managed Windows machine with the NK-4 toolchain, set `OPENRC_TEST_PART=rcv-qualify` for one [exclusive suite submission](../../../tools/testqueue/README.md). The worker builds in a private attempt off `C:`, runs the load, float64 and parity checks, and verifies installation. Copy the four files from the successful attempt's `rcv/` directory into `.tools/native-ground-vehicle/mingw/` in the matching checkout. Run the second command below to install them.

On an unmanaged Windows x86_64 development host with GCC 15.2.0 and MinGW-w64 runtime 11.0.1, run both commands from the repository root with Godot closed.

```powershell
python -B research/rc-monster-truck/native/build.py --mingw-dev --jobs 8
python -B research/rc-monster-truck/native/build.py --mingw-dev --install-host-only
```

For a shared development checkout with a matching Linux build, use `--mingw-dev --install-only` instead of the second command. The installer checks the parity result against the engine, binary, sources and toolchain. Distribution builds still require the pinned MSVC toolchain.

Start a fresh process and run [the installed test](../../../app/tests/test_rcv_native_steps.gd) through the [checked runner](../../../docs/tools/shared.md#one-godot-script). Require both `RCV_NEVE_NATIVE verdict=pass` and `RCV_NATIVE_STEPS verdict=pass`. The second marker alone permits the legacy tracked fallback.

## Apple Silicon source builds

Use a task-owned source checkout and the verified official ARM64 editor. Select the profile matching the installed Apple Clang and macOS SDK. [M1 host setup](../../../docs/tools/macos-m1.md) · [Pinned Apple toolchains](../../native-kernel/README.md#experimental-macos-arm64)

```sh
python3 research/rc-monster-truck/native/build_macos.py --godot "$OPENRC_GODOT" \
  --toolchain-profile apple-clang-2100.4.1.1-sdk-27.2 --jobs 4 --install-host-only
```

The other supported profile is `apple-clang-2100.3.34.2-sdk-27.0`. The builder checks the Mach-O slice, compiler flags, link command and ad-hoc signature, then runs the ground evaluator's load and parity checks. It prints the directory containing the build log, receipts and `parity-macos-latest.log` under `.tools/native-ground-vehicle/`.

Successful host installation writes the dylib, manual descriptor, receipt and dependency license under `app/native/ground_vehicle/macos/`. The directory contains `.gdignore` to prevent automatic extension discovery. Restart the source project after installation and check the ground session's backend identity. Release builds use a separate installation.

## Apple Silicon releases

Keep the app and its adjacent `.openrc-reference-receipt` together. A released
arm64 process selects native ground physics automatically. Intel and Rosetta
processes, missing receipts and mismatched libraries retain the reference path.
Aircraft and display preferences have independent defaults.

CI builds the `rc-native-macos` artifact after the Mac smoke and parity checks.
For a local export use the [source build command](#apple-silicon-source-builds)
with `--stage-export` in place of `--install-host-only`. Transfer
`app/native/ground_vehicle/macos-release/` including `.gdignore` to the same
location in the Linux export checkout. Install the Windows and Linux artifacts
as usual. Run `app/export.sh` to check all three platforms.

The Mac preset excludes loose desktop installations. The native export plugin
places the arm64 library in `Contents/Frameworks` and embeds the manual descriptor,
build receipt and dependency license in the pack. The export gate compares the
library's arm64 code section and UUID across signing. Godot changes the file
hash when signing. At startup the app pins the external bundle receipt. On
first use the ground loader checks its signed library entry and records that
hash for the session. Keep the same signed build for exact replay.

## Installing and exporting

Build outputs and their per-platform receipts live in the ignored `.tools/native-ground-vehicle/` cache by default. The checked-in project intentionally has no generated native binary. `--install-app` builds the host library and runs smoke/parity checks unless explicitly skipped, then installs. To install existing Windows and Linux libraries without building or downloading, stage both libraries, `build-receipt.windows.json`, `build-receipt.linux.json`, and the pinned godot-cpp `LICENSE.md` as `LICENSE.godot-cpp.md` in that cache, then run `python3 research/rc-monster-truck/native/build.py --install-only`. Both modes validate the two current-source receipts and binary hashes before writing the libraries, `openrc_ground_vehicle.gdextension`, aggregate receipt and license under `app/native/ground_vehicle/`. Install-only also checks the license against the pinned source record. Receipts establish artifact identity, not successful smoke/parity results: retain those results separately. CI requires successful native jobs before downloading their exact artifacts and using install-only ahead of `app/export.sh`; the generated app directory is ignored by Git.

For **local development on one supported x86_64 host**, `python3 research/rc-monster-truck/native/build.py --install-host-only` stages the existing current-host library, receipt and pinned license after the same identity checks, without building or downloading. Run smoke/parity separately before using that artifact. Close Godot processes using this checkout before installation, and verify in a freshly started process afterward: the extension is not reloadable. Files are replaced through sibling temporary files, with the receipt published last; a running process still needs a restart to identify its loaded code correctly.

Replacement is atomic per file, not across the whole installation. If staging fails after replacing a library, keep the app closed and rerun a successful installation before launching; do not interpret the previous receipt as evidence for that partial state.

This mode writes `development_host_only: true` and exactly one platform row. Any other library already present is left on disk but receives no qualification from this installation; native selection on the other OS falls back until a full matching installation is restored. The checked `app/export.sh` gate still requires both current-source platform rows and both matching exported binaries. `check_native_pack.gd` checks two-row identity consistency and the running host's sidecar. Use normal `--install-only` once both current builds are available for export.

The descriptor selects the Windows DLL or Linux shared library, and Godot exports the library declared by its `.gdextension` entry. The Linux and Windows presets use `all_resources`, include the receipt JSON and license, and allow Godot's resource dependency export to carry the declared extension library. On Windows and Linux, `VehicleDynamics` checks the receipt and binary SHA before loading; it searches the resource path and executable-relative native locations so a packaged library can load when Godot relocates it beside the executable. The MSVC build used in the release test depends only on `KERNEL32.dll`. The development MinGW build also uses the Windows library `msvcrt.dll`. The native-enabled Windows RC-only release passed import, export, startup and backend-identified tick measurement; see the [dated evidence](../../../docs/research/rc-monster-truck/RCV-runtime/README.md#release-tick-cost). Its mean/p95 passed the 240 Hz interval, but its maximum ticks exceeded that interval and the 500 µs mean target remains open.

Godot's [4.7 `.gdextension` file documentation](https://docs.godotengine.org/en/4.7/engine_details/engine_api/gdextension/gdextension_file.html) describes platform library selection, export and dependency placement. The native Windows and Linux CI jobs passed in [workflow run 38911589589](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/38911589589), producing platform artifacts and receipts for that revision. A clean export preflight at commit `7a4db6e5` (`v0.1.1-97-g7a4db6e5`, numeric version `0.1.1`) exported all three desktop packages; the SHA-256 manifest and archive CRC checks passed, as did the field/rotorcraft pack checks and Linux native-package/trimmed-flight smoke. Windows and macOS binaries were not executed on those target systems. The preflight predates the pending v0.1.2 release commit, so the full application, capture and release gate remains pending. These software checks do not establish physical accuracy or target-machine performance.

## Parity scope

The harness compares evaluator accelerations, steering, suspension and tire forces, slips, contact flags, friction sweeps and energy for rest, driving, steering, braking, reverse, bumps, airborne/inverted states, non-flat road, malformed inputs, singular geometry and seeded valid states. It also covers high-speed axle-brake allocations, legacy equal allocation and invalid fractions. External-load cases compare body forces and moments and wheel suspension/spin generalized forces with the GDScript reference, including malformed arrays and static tire response. Lake terrain compares 669 points and all four output channels against the shared GDScript reference, with 2,676 bit-exact scalar results on both platforms. The dated lake terrain parity and microprofile results are in the [RCV water native report](../../../docs/research/rc-monster-truck/RCV-water/native/README.md). Current integrated checks and runtime measurements belong to the [handling evidence](../../../docs/research/rc-monster-truck/RCV-handling/README.md). The earlier release evidence qualifies evaluator-v2/solver-v3. Software parity does not establish tire calibration or target-machine frame pacing.
