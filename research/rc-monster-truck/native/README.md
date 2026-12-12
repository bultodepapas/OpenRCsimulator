# Native ground-vehicle evaluator

This optional GDExtension accelerates the experimental monster-truck evaluator. The GDScript implementation remains the reference and fallback. The extension does not change the aircraft catalog or aircraft dynamics, and its software parity is not physical validation of the estimated truck model.

## Contract and identity

`OpenRCGroundVehicleNative.evaluate(state, model, controls, road_batch, calculate_energy, adaptive_friction)` evaluates the same boundary as `VehicleDynamics._evaluate`. State is the existing 31-value `PackedFloat64Array`; model and controls are normalized dictionaries. Controls may include `external_generalized_force`, a finite 14-value `PackedFloat64Array` added to the generalized right-hand side before the mass solve and contact-friction solve. Omitting it follows the legacy evaluator path. The road callback receives one flat batch of north/east coordinates and returns the corresponding height, NED normal, friction and rolling values. The result uses the production evaluator's keys and packed-array types. Malformed inputs, invalid road samples and singular geometry return `{ok: false, error: ...}` without a partial result.

`OpenRCGroundVehicleNative.sample_lake_terrain(lake, north, east, base)` is an optional terrain helper for validated lake dictionaries. It receives the three-float dry microrelief sample and returns `[height_up_m, slope_north, slope_east, signed_shore_distance_m]`, or an empty array for malformed input. Its float64 polygon, bank/shore, bed-profile and ±0.025 m finite-difference operations match the shared GDScript implementation. It uses an outer bank AABB early-out and does not approximate the lake surface with a terrain cache. `AirfieldCourse` uses it only when the native backend is active; the reference path continues to use the shared GDScript sampler.

The numerical core stores simulation values as IEEE-754 `double`; it does not use Godot vector types as simulation state. Its identity is ABI `1`, backend version `openrc-ground-vehicle-native-evaluate-v3`, and solver version `openrc-ground-vehicle-dynamics-rk4-v6`. `backend_identity()` reads the current platform row from `build-receipt.json` and reports the backend, ABI/solver versions, and source, toolchain and binary SHA-256 values. A session freezes this identity and rejects a checkpoint or replay from another backend build.

Session also binds the GDScript integration source or exported bytecode artifact, since native force evaluation does not replace the GDScript RK orchestration. The [2026-10-15 audit](../../../docs/research/rc-monster-truck/RCV-audit-2026-10-15/native/README.md) records Windows/Linux v5 builds, 733 evaluator parity checks per platform and exact lake-sampler parity. Those and the earlier release-package results below remain dated evidence for their original solver.

The [v6 passivity evidence](../../../docs/research/rc-monster-truck/RCV-runtime/README.md#tire-and-brake-passivity-rcv-09-r3--a6-f6-2026-11-08) records the isolated Windows evaluator build and its scope.

The [RCV-09-R2 handling revision](../../../docs/research/rc-monster-truck/RCV-handling/README.md) adds mobility-metric friction-circle projection, a 128-sweep cap with adaptive update tolerances, cached mobility blocks, corrected hub slip-angle telemetry and optional fixed axle brake allocation. Cap exhaustion remains a bounded result, not a convergence certificate.

## Prepared airfield geometry

Current builds also expose `prepare_airfield_geometry(surface_rects, track)`. It validates and copies the legacy float64 surface table and the track's geometry once, returning a session-owned `OpenRCAirfieldGeometry` context. `sample(north, east)` returns separate dry terrain and track overlay channels; it does not cache coordinates or sampled values. The optional stateless `sample_airfield_geometry` entry exercises the same calculations with per-call decoding for comparison checks. Unsupported preparation returns null, and malformed queries return an empty dictionary.

Ground sessions opt into `AirfieldCourse.prepare_road`, which owns a separate snapshot of the sampler inputs, including explicit copies of packed leaves. Lake composition precedes the track overlay; normals, materials, wet metadata, nearby walls and scenery diagnostics retain their script paths. Public `AirfieldCourse.sample` and the default `Environment.course_road` continue to observe their caller's current course. Missing optional methods and the forced reference backend use the script samplers.

The context is compiled into the existing ground extension, so its source and binary hashes enter the existing session/backend identities. It has no mutable configuration methods and adds no global cache. The build parity harness compares both geometry entry points against the script samplers by float64 bytes. The standalone `geometry_parity.gd` additionally checks complete prepared-road outputs, source mutation isolation and fallback; run it through the checked runner with a current verified extension installed. [RCV-45](../../../docs/research/rc-monster-truck/RCV-45/README.md) records the measured inputs, results and platform limits.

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

## Apple Silicon source builds

Use a task-owned source checkout and the verified official ARM64 editor. Select the profile matching the installed Apple Clang and macOS SDK. [M1 host setup](../../../docs/tools/macos-m1.md) · [Pinned Apple toolchains](../../native-kernel/README.md#experimental-macos-arm64)

```sh
python3 research/rc-monster-truck/native/build_macos.py --godot "$OPENRC_GODOT" \
  --toolchain-profile apple-clang-2100.4.1.1-sdk-27.2 --jobs 4 --install-host-only
```

The other supported profile is `apple-clang-2100.3.34.2-sdk-27.0`. The builder checks the Mach-O slice, compiler flags, link command and ad-hoc signature, then runs the ground evaluator's load and parity checks. It prints the directory containing the build log, receipts and `parity-macos-latest.log` under `.tools/native-ground-vehicle/`.

Successful host installation writes the dylib, manual descriptor, receipt and dependency license under `app/native/ground_vehicle/macos/`. The directory contains `.gdignore` to prevent automatic extension discovery. Restart the source project after installation and check the ground session's backend identity. The universal release packages its own verified copy.

## Installing and exporting

Build outputs and their per-platform receipts live in the ignored `.tools/native-ground-vehicle/` cache by default. The checked-in project intentionally has no generated native binary. `--install-app` builds the host library and runs smoke/parity checks unless explicitly skipped, then installs. To install existing Windows and Linux libraries without building or downloading, stage both libraries, `build-receipt.windows.json`, `build-receipt.linux.json`, and the pinned godot-cpp `LICENSE.md` as `LICENSE.godot-cpp.md` in that cache, then run `python3 research/rc-monster-truck/native/build.py --install-only`. Both modes validate the two current-source receipts and binary hashes before writing the libraries, `openrc_ground_vehicle.gdextension`, aggregate receipt and license under `app/native/ground_vehicle/`. Install-only also checks the license against the pinned source record. Receipts establish artifact identity, not successful smoke/parity results: retain those results separately. CI requires successful native jobs before downloading their exact artifacts and using install-only ahead of `app/export.sh`; the generated app directory is ignored by Git.

For **local development on one supported x86_64 host**, `python3 research/rc-monster-truck/native/build.py --install-host-only` stages the existing current-host library, receipt and pinned license after the same identity checks, without building or downloading. Run smoke/parity separately before using that artifact. Close Godot processes using this checkout before installation, and verify in a freshly started process afterward: the extension is not reloadable. Files are replaced through sibling temporary files, with the receipt published last; a running process still needs a restart to identify its loaded code correctly.

Replacement is atomic per file, not across the whole installation. If staging fails after replacing a library, keep the app closed and rerun a successful installation before launching; do not interpret the previous receipt as evidence for that partial state.

This mode writes `development_host_only: true` and exactly one platform row. Any other library already present is left on disk but receives no qualification from this installation; native selection on the other OS falls back until a full matching installation is restored. The checked `app/export.sh` gate still requires both current-source platform rows and both matching exported binaries. `check_native_pack.gd` checks two-row identity consistency and the running host's sidecar. Use normal `--install-only` once both current builds are available for export.

The descriptor selects the Windows DLL or Linux shared library, and Godot exports the library declared by its `.gdextension` entry. The Linux and Windows presets use `all_resources`, include the receipt JSON and license, and allow Godot's resource dependency export to carry the declared extension library. The macOS preset excludes source-installed ground files. Its package-specific inputs enter through the Mac export procedure below. At runtime, `VehicleDynamics` checks the receipt and binary SHA before loading; it searches the resource path and executable-relative native locations so a packaged library can load when Godot relocates it beside the executable. The Windows DLL currently depends only on `KERNEL32.dll`; it does not require an extra bundled runtime DLL. The native-enabled Windows RC-only release passed import, export, startup and backend-identified tick measurement; see the [dated evidence](../../../docs/research/rc-monster-truck/RCV-runtime/README.md#release-tick-cost). Its mean/p95 passed the 240 Hz interval, but its maximum ticks exceeded that interval and the 500 µs mean target remains open.

Godot's [4.7 `.gdextension` file documentation](https://docs.godotengine.org/en/4.7/engine_details/engine_api/gdextension/gdextension_file.html) describes platform library selection, export and dependency placement. The native Windows and Linux CI jobs passed in [workflow run 38911589589](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/38911589589), producing platform artifacts and receipts for that revision. A clean export preflight at commit `7a4db6e5` (`v0.1.1-97-g7a4db6e5`, numeric version `0.1.1`) exported all three desktop packages; the SHA-256 manifest and archive CRC checks passed, as did the field/rotorcraft pack checks and Linux native-package/trimmed-flight smoke. Windows and macOS binaries were not executed on those target systems. The preflight predates the pending v0.1.2 release commit, so the full application, capture and release gate remains pending. These software checks do not establish physical accuracy or target-machine performance.

### Universal macOS release

CI builds the ARM64 evaluator on a Mac and runs the float64 smoke and reference parity checks. The Linux release job receives the signed dylib, Mac receipt row, parity log and pinned godot-cpp license under `.tools/native-ground-vehicle/macos-release/`. Override that directory with `OPENRC_GROUND_MACOS_ARTIFACTS` when running `app/export.sh` locally.

For a focused Mac export, prepare a fresh staging directory from the same inputs, then export the ordinary macOS preset with the pinned editor and the repository's checked runner:

```sh
python3 research/rc-monster-truck/native/package_macos.py prepare \
  --artifacts "$GROUND_ARTIFACTS" --template "$(app/get-templates.sh)/macos.zip" --out "$STAGING"
OPENRC_GROUND_MACOS_EXPORT="$STAGING" python3 tools/godot/run_checked.py \
  --timeout 600 --out-dir "$CHECKS" --label ground-macos-export -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --export-release macOS "$OUT_ZIP"
python3 research/rc-monster-truck/native/package_macos.py verify --artifacts "$GROUND_ARTIFACTS" --zip "$OUT_ZIP"
```

Use absolute paths and import a fresh project before export. The temporary template carries the signed ARM64 Mach-O slice inside a single-slice universal container. Godot preserves its bytes and signs the containing app. The packager checks the current C++ sources, exact compiler profile, binary, parity evidence and license. It verifies the final dylib under `Contents/Frameworks`, the manual descriptor under `Contents/Resources`, and the receipt and license in the app's PCK. A native Mac release job executes the signed, extracted application with both cars. Intel Macs use the GDScript evaluator.

## Parity scope

The harness compares evaluator accelerations, steering, suspension and tire forces, slips, contact flags, friction sweeps and energy for rest, driving, steering, braking, reverse, bumps, airborne/inverted states, non-flat road, malformed inputs, singular geometry and seeded valid states. It also covers high-speed axle-brake allocations, legacy equal allocation and invalid fractions. External-load cases compare body forces and moments and wheel suspension/spin generalized forces with the GDScript reference, including malformed arrays and static tire response. Lake terrain compares 669 points and all four output channels against the shared GDScript reference, with 2,676 bit-exact scalar results on both platforms. The dated lake terrain parity and microprofile results are in the [RCV water native report](../../../docs/research/rc-monster-truck/RCV-water/native/README.md). Current integrated checks and runtime measurements belong to the [handling evidence](../../../docs/research/rc-monster-truck/RCV-handling/README.md). The earlier release evidence qualifies evaluator-v2/solver-v3. Software parity does not establish tire calibration or target-machine frame pacing.
