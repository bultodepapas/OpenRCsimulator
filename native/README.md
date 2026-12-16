# Standalone shadow lab

VQ-04b-S00/S01/S03/S04/S05/S07/S11. See the [implementation status](../docs/plans/native-shadows/README.md) and [shelter reference](../docs/plans/native-shadows/work-packages.md#analytic-scene-for-01). Run the lab independently of Godot. The simulator still uses [its own renderer and settings](../docs/plans/shadows.md). This executable accepts a procedural tape, [airborne transactions](#airborne-stik-stream), the [neutral Stik asset](#neutral-stik-asset) or an [offline Stik capture](#ugly-stik-comparison) and owns rendering on Vulkan or Metal. A separate process owns the flight.

Read each result with its original inputs, host and test selection. Counts from different builds are independent. See [regression coverage](../docs/plans/native-shadows/work-packages.md#regression-coverage-for-03) for the automated checks.

| Task | Start here |
| --- | --- |
| Build a test configuration | [CPU and Vulkan](#build-and-run) · [Metal](#metal-on-apple-silicon) · [Install and move the lab](#relocatable-diagnostic) |
| Inspect a shadow | [Shelter modes](#what-to-inspect) · [Receiver cuts](#receiver-cuts) · [Cascade fitting](#cascade-fitting) · [Sector culling](#sector-culling) |
| Check the Stik | [Neutral asset](#neutral-stik-asset) · [Wreck groups](#wreck-groups) · [Self-shadow](#stik-self-shadow) · [Apron split](#stik-split-control) · [Tire edges](#nose-tire-edge-check) · [Offline comparison](#ugly-stik-comparison) |
| Fly or replay a diagnostic | [Keyboard window](#keyboard-flight-window) · [Input stream](#airborne-stik-stream) · [Low sun](#low-sun-in-flight) · [Off](#flight-with-shadows-off) · [Club ground](#club-ground-registration) |
| Interpret delivery | [Publication](#bounded-publication) · [Direct presentation](#direct-presentation) · [Window recovery](#restoring-the-metal-window) · [Timing](#flight-timing) |

## Build and run

Use CMake 3.24+, C++20 and Python 3.9+. SHA-256 uses CommonCrypto on Apple platforms, BCrypt on Windows and OpenSSL 3 Crypto on Linux. For Vulkan add Vulkan 1.3 headers including Vulkan-Hpp, the loader, a driver with dynamic rendering and presentation, GLFW 3.3+, glslangValidator and spirv-val. On Ubuntu 24.04 the CPU packages are `build-essential cmake libssl-dev python3`. Add `libvulkan-dev libglfw3-dev glslang-tools spirv-tools vulkan-validationlayers` for the device tests. For Linux software and window tests add `mesa-vulkan-drivers xvfb xauth xdotool`. Use a separate build directory per backend.

The build consumes system packages. No dependency sources, driver binaries, shaders compiled by third parties or textures are vendored. Keep the lab outside game packages. Before distributing a build, review the linked versions and retain applicable notices, including OpenSSL (Apache-2.0), GLFW (Zlib) and Vulkan headers and loader (see each installed package's license files).

### CPU test coverage

From the repository root use this Linux configuration to include the ONE producer, [incident journal](tests/shadows/incidents.py) and [pilot hold](tests/shadows/pilot_hold.cpp). Use the full checkout. The [CPU tests](tests/shadows/CMakeLists.txt) read vectors from `research/` and pair controls from `tools/`. The producer also compiles adjacent research sources. No graphics SDK is required.

```bash
set -eu
work="$(mktemp -d)"
cmake -S native -B "$work/cpu" -DCMAKE_BUILD_TYPE=Release \
  -DSHADOW_DEVICE=none -DSHADOW_BUILD_STIK_STREAM=ON
cmake --build "$work/cpu" --config Release
ctest --test-dir "$work/cpu" -C Release -N
ctest --test-dir "$work/cpu" -C Release --output-on-failure --no-tests=error
```

The [CPU workflow](../.github/workflows/native-shadows.yml) builds with the producer on Linux GCC 13 and Windows MinGW-w64 GCC 15.2. Use Ninja and the pinned Windows compiler for the producer. Its kernel math uses GCC-specific assembly. The workflow checks the generated arithmetic options and runs CTest. With the default `SHADOW_BUILD_STIK_STREAM=OFF`, the short-write and journal cases are absent. An external producer still enables `pilot_hold`. Stock motion, [wreck geometry](#wreck-groups), landing and passive session comparisons need their own fixtures. Check the test list before interpreting a pass.

**15 December 2026 · [e7c562aec](https://github.com/bultodepapas/OpenRCsimulator/tree/e7c562aeca2bd2aa38b1fd420fd40ff23aa45d57).** Linux x86-64, GCC 13.3, CMake 3.28.3, OpenSSL 3.0.13 and Python 3.12.3 passed 43/43 Release tests with the producer enabled and no optional fixtures. The build used temporary Ubuntu package headers and the system Crypto library. The [full tire sweeps](#nose-tire-edge-check) ran separately. No device, Windows, sanitizer or pilot claim follows.

The default cases cover [the neutral aircraft](#neutral-stik-asset), [wreck group counts](#wreck-groups), [cascade fitting](#cascade-fitting), [receiver cuts](#receiver-cuts), [mesh admission](#opaque-mesh-admission), [publication](#bounded-publication), writing, ray hits, binary round trip, flattening the roof, malformed inputs, [paired run admission](../tools/shadows/README.md#native-pair-admission) and M01–M17 from the [reviewed vectors](../research/native-shadows/math-vectors.json). The [other reference programs](../research/native-shadows/README.md) run separately. For GCC sanitizer checks use a fresh CPU directory with `-DCMAKE_CXX_FLAGS="-O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer -no-pie"` and run CTest with `ASAN_OPTIONS=detect_leaks=0`.

### Device test coverage

A CPU build does not create `shadow_lab`. Configure a separate device tree with the matching test option. The [registration script](render/device/device_tests.cmake) adds connected flight cases only with a producer. Add `-DSHADOW_BUILD_STIK_STREAM=ON` or configure an [external producer](#relocatable-diagnostic) in that tree too. The Vulkan and Metal configure commands below omit the producer. With either device test option, [checked and direct shelter capture](../tools/shadows/README.md#capture-a-shelter-pair) runs independently of the producer. Set `SHADOW_TEST_ADAPTER` to require a specific adapter class in that test.

On Linux with Vulkan tests and a producer, configuration requires `xdotool`, `Xvfb`, `xvfb-run` and `xauth`. CMake checks registration of the pilot and five window comparisons. Check `ctest -N` against the requested fixtures. A Vulkan test build requires the Khronos layer to report synchronization validation enabled and no disabled checks. An unavailable or unrecognized startup report fails the run. A persistent debug messenger reports errors through teardown and forces exit 3, distinct from a deliberate fault. Use a separate build with `SHADOW_VK_TESTS=OFF` for timing.

Continue in the same shell on a display supporting an opaque 1920×1080 surface. The example uses a single-configuration generator. The build [embeds](render/device/embed.py) the validated SPIR-V modules in the host.

```bash
cmake -S native -B "$work/vk" -DCMAKE_BUILD_TYPE=Release -DSHADOW_DEVICE=vk -DSHADOW_VK_TESTS=ON
cmake --build "$work/vk" --config Release
ctest --test-dir "$work/vk" -C Release --output-on-failure --no-tests=error
cmp "$work/cpu/shelter.bin" "$work/vk/shelter.bin"
"$work/vk/render/device/vk/shadow_lab" "$work/cpu/shelter.bin" split
```

For a virtual X display prefix each display command with `xvfb-run -a -s '-screen 0 1920x1080x24'`. Check the printed adapter. A software driver exercises API, raster and readback correctness only. The lab picks the first eligible queue. Unavailable display or device prerequisites can return 77. Registered fixture cases reject unexpected exits, wrong diagnostics and reported validation hazards.

### Regression evidence

15 December 2026 · VQ-04b-S11 (0.3 and 1a) at `efb901561`. The candidate used CMake 3.31.6 Release, the built-in producer, the committed Stik asset (`a41e47290dbeadd42ccc05076b319d99295ede4cbfa2dd03dfba7ad8c48a8a73`) and no optional comparison files. The Linux input digest after the flag audit update was `d1def8f37c4e9ea8afcd14e67a5eae8487e22820c8419a32ca5a849c1e0425eb`. Reproduce it in a clean LF checkout with GNU tools.

```bash
find native research/one-engine/stik research/native-kernel/src research/native-shadows tools/shadows \
  -type f ! -name '*.md' ! -name '*.pyc' -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum
```

| Host and build | Result and scope |
| --- | --- |
| Debian 13 x86-64, GCC 14.2, Python 3.13 | 46/46 CPU tests. The [compiler check](tests/shadows/strict_fp.py) accepted all 26 translation units. |
| Windows 10.0.26300 x86-64, MinGW-w64 GCC 15.2, Python 3.12 | 46/46 CPU tests and 26 compiler commands. Includes the [real child process](tests/shadows/pilot_hold.cpp), pause, resume, expiry, synthetic short-write transitions and idle event pumping. A separate manual MinGW link used GLFW 3.4, the system Vulkan loader and Linux-generated embedded shaders. The executable rejected a truncated input before graphics startup. No Windows display result. |
| Debian, lavapipe LLVM 19.1.7, Khronos validation 1.4.309, Xvfb 1920×1080 | 119/119 including CPU cases, 28 compiler commands, API and synchronization validation. [One live dive](tests/shadows/incident_session.py) joined 423 accepted operations to seven selected submissions. The [pilot test](tests/shadows/pilot.py) matched ten injected key commands to source records and checked the rendered subset. No physical display timing. |

For Vulkan add `-DSHADOW_BUILD_STIK_STREAM=ON` to the device configuration. Add `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON` to audit either build with `python3 -B native/tests/shadows/strict_fp.py BUILD/compile_commands.json`. The [CPU workflow](../.github/workflows/native-shadows.yml) passed local workflow lint. See [0.3](../docs/plans/native-shadows/work-packages.md#regression-coverage-for-03) for hosted results.

A separate Linux ASan/UBSan build passed all seven selected pipe, pilot, incident, flight input and handoff checks. Disposable controls rejected a missing short-write case, missing pilot case, missing xdotool, contraction overrides and unsafe arithmetic flags. The Vulkan checker rejected a hidden validation layer, an allocation refusal mislabeled as a pipeline failure and an injected debug-utils error during the allocation case (exit 3). These checks establish diagnostic behavior only.

### Replay and Metal evidence

15 December 2026 · ONE-4d / 1a.1. Adding [clocked replay](../research/one-engine/stik/README.md#replay-a-clocked-trace) changed the producer. For the replay changes in `9d1f1d4ec`, the [input digest](#regression-evidence) before the final display checks was `9e81af808dd59c2a61fbde50dbde643bb2792a63c77fe32ee464fe2513fb2a81`. After tightening display checks, the digest became `92b95ec8e92166f123f8cf257f5f4720a2039585f92c36ce398ea2eef2ee9fea`. The affected connected incident case passed again on all three device builds.

| Configuration | Result |
| --- | --- |
| Linux and Windows CPU, same toolchains as above | 47/47 each, including keyboard replay with a checkpoint, pause, rejected step, redraw and reset. Linux ASan/UBSan passed eight targeted cases. |
| Linux lavapipe at 1920×1080 | 120/120 with validation. The stalled pipe revealed only launch and reset. Replay regenerated 422 records and matched both observed endpoints. |
| Ángela, M1, macOS 27.0.1, internal 2560×1600 | 116/116 offscreen with Metal API validation. |
| Ángel, M1, macOS 27.2.1, internal 1920×1080 | 116/116 offscreen with Metal API validation. |

Both Apple builds used Apple Clang 21, CMake 3.30.5 and the built-in producer without optional files. The [connected dive](tests/shadows/incident_session.py) joined 423 operations plus two redraws to seven selected direct submissions. The renderer withdrew the aircraft at impact. The test makes no claim about a visible wreck, physical keyboard input, display latency or sustained speed.

The subsequent [solver-state check](tests/shadows/replay_test.py) used input digest `8acaef062d8798f62c354baa7bb084c66ac8b0051481fc7a121bbe7f5b690118`. Linux and Windows passed 47/47 CPU cases each. A one-bit load change failed at operation 3 with the visible pose intact. Linux passed both replay and incident tests under ASan/UBSan and three Vulkan incident and pilot cases on lavapipe. Ángela passed four replay, incident and pilot-channel cases including offscreen Metal. The [visible tests](#restoring-the-metal-window) used the earlier producer.

### Interrupted recording evidence

15 December 2026 · ONE-4d / 1a.1. The [recording check](tests/shadows/recording_test.py) leaves the pose pipe unread after launch, terminates the producer after hull contact and [verifies the synchronized prefix](../research/one-engine/stik/README.md#recover-an-interrupted-recording). It recovered 424 decisions through operation 421 including strike and withdrawal. A torn final marker exposed only an earlier prefix. Altered incident and solver rows failed verification. The writer refused to replace an existing recording.

- Input digest `1c67b36719d3c660f502f2d64f3f2dabd9313dd222677cf2cd68c3b0571764c0` passed 48/48 CPU cases on Linux and Windows, 121/121 on Linux lavapipe and 117/117 on Ángela offscreen. A separate Linux GCC 14 ThreadSanitizer run through impact, restore and reset reported no race.
- Input digest `8eb19746943d14fa36183c14a8ec2910c70282d16f634c38b460b75eb867e21a` added pilot expiry and a journal comparison to the connected dive. The expired pilot produced a prefix without a clean completion. The dive required matching shutdown and journal histories. A separate test rejected substitution of an unrelated session. Linux and Windows passed 48/48 CPU tests each. Ángela passed five selected cases including offscreen Metal. Linux passed three Vulkan cases and nine ASan/UBSan controls.

The [blocked redraw control](tests/shadows/incidents.py) used digest `81cb773b06a6a7da9ac353a8056c0d3fb07cf339a754e8f51b6dea72ea838860`. Only launch and reset reached the POSIX reader. The pending reset blocked the paused redraw. Replay without the pending-write marker failed. Linux and Windows passed 48/48 CPU cases each. The actual stalled pipe ran on Linux and Ángela. Windows exercised malformed replay requests and short writes separately.

## Metal on Apple Silicon

Use the macOS 15+ SDK and an Apple Silicon Mac. Build this standalone comparison with the command line tools. It compiles the [Metal shader](render/device/metal/lab.metal) at runtime with safe math. The host embeds the source and compiles it on the selected device. No offline Metal compiler, editor, game executable or extension is needed. Use the same reviewed Linux comparison binaries on both platforms. Omit both fixture options and the final landing command to skip the stock and landing comparisons. The neutral asset and procedural checks still run.

```bash
sdk="$(xcrun --sdk macosx --show-sdk-path)"
flags="-isystem $sdk/usr/include/c++/v1"
cmake -S native -B "$work/metal" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=15.0 -DCMAKE_OSX_SYSROOT="$sdk" \
  -DCMAKE_CXX_FLAGS="$flags" -DCMAKE_OBJCXX_FLAGS="$flags" \
  -DSHADOW_DEVICE=metal -DSHADOW_METAL_TESTS=ON -DSHADOW_RETINA=ON \
  -DSHADOW_STIK_FIXTURE="$work/stock/stik.bin" -DSHADOW_LANDING_FIXTURE="$work/landing/stik.bin"
cmake --build "$work/metal" --config Release
ctest --test-dir "$work/metal" -C Release --output-on-failure --no-tests=error
"$work/metal/render/device/metal/shadow_lab" "$work/landing/stik.bin" landing --frames="$work/retina-frames"
```

The Metal suite enables API validation and requires its startup marker. Use a second build with `SHADOW_RETINA=OFF` for 1920×1080. The Retina build uses 2560×1600 internal pixels. Both render offscreen by default, with no drawable or physical output. For an unlocked desktop use `--window` instead of a capture or fault argument to present through AppKit and CAMetalLayer. The host checks the drawable size and GPU completion. Windowed runs independently require a Metal presentation callback per verified submission. This lab uses no MetalFX.

The devices share [probe selection, split fitting and depth checks](render/device/trial.hpp). A probe must match either the ideal world-map depth or the depth interpolated after snapping the horizontal edge coordinates to 1/256 texel, within 0.000002 normalized depth. For example, the 5° control at 1080p yields about 0.46654438 and 0.46654861 respectively. A constant 0.5 fails. The close PCF probe is 1.5 pixels inside the edge. Its expected visibility is 0.375 at 1920 pixels wide and 0.40625 at 2560. The Stik checker uses the reported Vulkan subpixel precision and tests a 1/256 grid hypothesis on Metal.

### Flight camera depth

At the start of checked flight, a [control draw](render/device/camera_probe.hpp) uses the same camera pipeline as the aircraft. Four two-pixel triangles have opposite slopes on the horizontal and vertical axes and a displacement of 3/8 of a subpixel. Copy one 16-pixel diagnostic row before the actual frame clears the attachments. This adds no presentation or flight receipt. Direct flight skips the control entirely.

All four roles must match. Every interior depth must agree within 0.00002 with the same plane convention. Mixed, ambiguous and missing samples fail. The [CPU tests](tests/shadows/camera_probe.cpp) exercise both conventions and reject corrupt rows. Read `camera_plane` once per checked session.

| Result | Depth used for the camera check |
| --- | --- |
| `snapped` | Interpolate between vertices rounded to the subpixel grid. |
| `projected` | Evaluate the original projected plane at the covered pixel centre. |
| `snapped-unprobed` | At 11 or more reported bits the two tolerance intervals overlap. Retain the existing snapped reference. The device convention remains unverified. |

The [comparison](render/device/stik_check.cpp) keeps snapped coverage, winding and edge ownership in all three cases. The ideal camera and light references remain independent. Require matching roles and depth error below 0.00004, with at most 150 camera mismatches per image. See the [moving impact checks](../docs/plans/native-shadows/stik.md#motion-control-for-1a2) for measured configurations.

### Device evidence

On 13 December 2026, Apple M1, macOS 27.0.1, Apple Clang 21 and CMake 3.30.5 passed all 51 checks in each offscreen build with Metal API validation. Linux x86-64 GCC 13 passed the same 51 cases at 1920×1080 through Vulkan lavapipe with synchronization validation. Both used the reviewed Stik and landing payloads below. The following are maximum differences per view over the 24 landing samples. Each column counts pixels or texels. A diagnostic discrepancy within the stated limits does not qualify pilot visibility.

| Device and internal pixels | Ideal ground | Snapped ground | Snapped light mask | Snapped eye | Ideal depth errors |
| --- | ---: | ---: | ---: | ---: | ---: |
| Apple M1 1920×1080 | 6 | 0 | 1 | 1 | 25 |
| Apple M1 2560×1600 | 8 | 1 | 1 | 2 | 25 |
| Linux software Vulkan 1920×1080 | 6 | 2 | 2 | 1 | 9 |

The Mac desktop was locked during this comparison. A separate window check follows. Runs include readback and validation overhead. Keep them out of performance comparisons.

### Window feedback

On an unlocked M1 desktop with the intended output available, run the [connected check](tests/shadows/flight.py) against a [relocated build](#relocatable-diagnostic).

```bash
python3 -B native/tests/shadows/flight.py "$work/lab/bin/stik_stream" "$work/lab/bin/shadow_lab" \
  "$work/lab/share/openrc/stik.asset" metal --window
```

The first drawable can be skipped as AppKit attaches the layer. Issue up to three neutral clears before flight. Each `startup` record identifies one attempt. Only a finite positive time on the expected drawable can establish the baseline. A zero time permits another clear after 50 ms of AppKit event processing. Never retry a skipped flight frame as startup. The host checks the active display, backing dimensions and content rectangle before drawing. The window may still be partially covered.

Join `verified` and `presented` by the submission number. The first carries the accepted input and operation, the second the drawable ID and Metal host time in seconds. Each callback owns only its own result. A zero timestamp, wrong drawable, three-second callback timeout, suspended or fully occluded window, or regressed [display order](render/device/display.hpp) fails the diagnostic. The one-slot host waits for feedback while pumping AppKit. This path is for correctness checks. It cannot qualify throughput or physical input latency.

On 13 December 2026 the relocated M1 builds delivered ten ordered flight callbacks each with API validation. The scripted sequence included four redraws, rejected commands, reset and restore. The first clear received time zero in both final runs. Clear 1 established the baseline and flight drawables 2–11 arrived in order. A separate run failed on occlusion at submission 3. The [ordering test](tests/shadows/display.cpp) rejects startup identity and timing errors. Both offscreen suites passed 89/89 without display receipts.

| Built-in panel | Desktop backing | Window points | Drawable | Internal 3D |
| --- | --- | --- | --- | --- |
| 2560×1600 | 2880×1800 | 960×540 | 1920×1080 | 1920×1080 |
| 2560×1600 | 2880×1800 | 1280×800 | 2560×1600 | 2560×1600 |

These are window callbacks on a scaled desktop. Full-screen pixel mapping, physical input and delivery rate remain unqualified.

## Relocatable diagnostic

Configure either device in a fresh tree with `-DSHADOW_BUILD_STIK_STREAM=ON` to build the separate `stik_stream` executable from the adjacent research sources, portable handoff and shared SHA-256 library. It needs no engine or graphics library. To supply a [prebuilt producer](../research/one-engine/stik/README.md#build-and-compare), use only `-DSHADOW_FLIGHT_STREAM="$work/stream"`. Install to a fresh prefix. Replace `vk` with `metal` for the Apple build.

```bash
cmake --install "$work/vk" --config Release --component lab --prefix "$work/stage"
mv "$work/stage" "$work/lab"
printf '1 step 0 0 0 0.3\n2 pause\n3 reset\n' | "$work/lab/bin/stik_stream" --runway --view | \
  "$work/lab/bin/shadow_lab" "$work/lab/share/openrc/stik.asset" flight
```

The [relocation check](tests/shadows/relocate.py) moves the installed files, records their SHA-256 digests and linked libraries, then runs the connected comparison from an empty working directory with fresh user cache paths. The profile installs the host, `stik.asset`, `stik.wreck` and the producer when configured. The [wreck control](#wreck-groups) and [classified transfer](#classified-wreck-transfer) load the layout. With the built-in producer, the moved package must accept a late release without the impact draw. Changing one inventory byte in the disposable install must fail with the layout digest diagnostic. Linux still needs the system libraries including GLFW, the Vulkan loader and OpenSSL. Apple uses system libraries and frameworks. The tests do not certify a clean OS image, package signing, interactive display or redistribution.

On 13 December 2026, Linux Vulkan lavapipe passed 71/71 at 1920×1080. Apple M1 Metal offscreen passed 70/70 at both resolutions. Separate Linux 1080p and M1 2560×1600 rebuilds used only `native/` and the 38 source files reported by the producer compiler's `-MM` dependency scan. Neither source tree contained an app, GDScript or extension. Both ran the then-current five-frame [connected test](tests/shadows/flight.py) after moving the source, build and install directories. The installed asset SHA-256 was `027f0dd20fee1b251e7f6df8d329fbe38b7e8d4bf0033c1793cd6aef77c449a1` on both.

## Bounded publication

The [single-owner C++ handoff](presentation/include/handoff.hpp) and [Q17/Q29 controls](tests/shadows/handoff.cpp) exercise a detached 64-part actor. Call `checkpoint` on initialization, reset or restore. Pass the final session decision to `commit` in operation order. A refused operation leaves the current presentation valid. A conflict, unverifiable repeat or gap suspends publication until a fresh checkpoint. The last four operations retain their full incident lists for duplicate verification. A separate four-event ring allows contiguous recording through `next` and `acknowledge`. An expired reader loses its recording claim even when a complete current snapshot is available.

Use `present` after final pose, view and light selection. Only the owner leases immutable snapshots via `acquire`. Two outstanding leases can span a restore. Release each stamp once after the final read. Process the returned retry immediately, including during pause. Check `update` before submission and acknowledge the actual queued write with `queued`. A skipped sequence or fresh epoch requires a full rebuild. Contiguity alone gives no guarantee of compatible assets or light projections.

These synthetic controls carry pose and view identities, a census and a diagnostic phase. The [Stik incident recorder](../research/one-engine/stik/README.md#ordered-incident-history) also exercises the journal with live owner decisions and a blocked pose reader. Persistent recording, complete scene leases, worker synchronization and device submission remain separate integration work.

The optional [passive session comparison](../tools/shadows/README.md#passive-session-comparison) feeds 15 observed decisions from the Stik and MT8 to the C++ consumer. Ten operations publish, including reset, rewind, a same-tick recovery and a committed aircraft fault. A truck kernel step followed by telemetry rollback never replaces the prior accepted pose. The fixture contains hashes and receipt order only. Its pose IDs are equality classes within each trace. It supplies no geometry, camera or clock for rendering.

## What to inspect

The base shelter modes submit 19 views across 16 frames. A single slot waits for a fence before reading back pixel samples and reusing the resources. A semaphore per swap image orders presentation. The output identifies the adapter, input digest, epoch, sequence, tick, view, image and triangle draw counts. Each `pX,Y` reports the checked surface ID, red channel, world-map centre depth and final visibility. The base tape checks all linear RGB channels, surface and submission stamp. A successful present call establishes only that presentation was queued.

| Mode | Expected coverage |
| --- | --- |
| `off`, `dark` | Zero shadow maps or shadow draws. Unit direct light or no beam. Emission remains red. |
| `hard`, `pcf` | One 1024² D32F map. At the narrow-view edge pixel (960,157) the hard result is 0 and bilinear comparison filtering gives 0.375. |
| `split`, `half` | Hard world and 512² D32F wing maps. Multiply binary visibility, apply strength once, then add ambient. At half strength the runway beneath both blockers gives 0.625. Skip the wing pass on frames 13 and 14 (one-based). |
| `undersized` | A 1 m tile cannot contain the wing. Keep both triangles in the world pass and use the world-only receiver throughout. |

Use `hard --fault=allocation`, `pipeline`, `readback`, `depth` or `flip` as separate fault values. Use `split --fault=omit` to remove the wing contribution after its world draws have been withdrawn. CTest checks the intended failure message and exit status for each.

Light space uses U = (Ly, −Lx, 0), V = +Z, depth = 0.5 − dot(P,L)/128. The world covers ±16 m on both axes and ±64 m along L. Reject geometry outside the padded volume. The normal wing tile covers 3 m centred on the projected vertices with at least two texels of guard on each side. The shader corrects the receiver reference at each tap for **horizontal** surfaces. The comparison margin of 0.000002 is specific to this fixture. The 5° frame extends the runway to x = −48 m and translates the eye. Unit direct light is held fixed to isolate coverage. This does not calibrate sky brightness, bias for real models, frame rate or display latency.

## Geometric horizon

Run `shadow_lab /absolute/path/shelter.bin horizon` for the [Q38](../docs/plans/native-shadows/lighting.md#geometric-horizon) material control. The [fixture](render/device/horizon_check.hpp) uses the shelter sequence and a separate flexed triangular patch. It exercises 24 cases in both mirror orientations, including back-face culling, two-sided reflection, geometric and shading horizons, independent world fade and actor masks, zero strength and opposite straight edges. These analytic masks require zero depth passes. A hard beam samples one direction. A separate uniform 0.53° disc uses 16 equal-solid-angle rings of 128 samples with unit normal-incidence irradiance. The diagnostic material has a unit diffuse response and a separate 16th-power half-vector response.

Both hosts compile the [same light functions](render/device/horizon.inc). Check each direct lobe before exposure, within 0.000005 for the hard beam and 0.000008 for the disc. Compare to binary64 Cartesian integration at the same density and check quadrature convergence against 128 rings of 1,024 samples. Check diffuse against the independent [straight-edge moment](../research/native-shadows/grazing.cpp) as well. `--fault=shading` discards the geometric gate. `--fault=centre` applies one centre decision to the entire disc. The first must fail the hard comparison and the second the disc comparison.

The Stik diagnostic uses the hard beam. Orient the geometric normal toward the camera for its two-sided surfaces. Reject reflected direct light from behind and retain the 0.25 indirect term. Compare linear airframe channels to the deformed edges on the CPU. Select triangles of at least 32 projected pixels², all barycentric coordinates above 0.05, and matching ideal and grid-snapped first hits. Require at least 250 witnesses and at most 1% with channel error above 0.003. The `asset --fault=backlight` control restores the old absolute cosine. Finite-source visibility in flight, real material lobes, normals from textures and sky calibration remain open.

## Stik self-shadow

Run `shadow_lab native/assets/stik.asset self` for the [19 submissions](#reading-the-19-submissions). Use `sided` as the control with identical geometry and no self-shadow. Both flight viewers enable reception automatically, including the broken propeller. The aircraft and runway share the current hard map. Only direct light changes. A lit triangle outside the map fails the frame.

For a positive geometric cosine (c), the [shader](render/device/horizon.inc) compares the receiver plane at the selected texel centre. In beam metres, multiply the depth gap by (c) and add the dot product of the in-plane offset and normal. This avoids dividing by a near-zero cosine. The margin is 8 µm times (c) plus 4 µm times the sum of the absolute in-plane normal components. Half a subpixel at 2 m / 1024 / 256 is 3.815 µm. Vulkan requires at least eight subpixel bits for `self`, `apron`, `flight` and `flight-north`. On Metal this grid is a tested hypothesis. The `horizon` fixture checks both signs of a 0.9 mm displacement for cosines 0.001, 0.019, 0.020 and 0.021. An isolated plane must remain lit and a blocker 10 mm closer must darken it. Removing the shift with `--fault=tangent` must fail.

The [CPU comparison](render/device/stik_check.cpp) inverts the eye projection and intersects a ray through the selected light texel with the deformed triangle plane in binary64. Score positive-cosine witnesses using the [interior rule](#geometric-horizon) for all roles. Log missing and extra shadows against ideal depth, then disagreement against snapped and device depth separately. `grazing` counts included cosines below 0.02. Require at least 100 samples and at most five differences plus one per thousand. Each gear role allows two plus one per hundred. In `self_roles`, 0/0 means no receiver evidence for that part. `self --fault=no-self` must fail.

These checks measure agreement with a biased hard map. At very low incidence, even a 10 mm separation can fall inside the margin. Physical gap accuracy, critical-part coverage, installed fields and pilot acceptance remain open.

### Rudder and elevator

16 December 2026 · VQ-04b-S04/S05/S11 · [Input digest](#regression-evidence) `b1337ab3d119237abc5c69a6d8f00ccc8771d2d3ecbd41ad499dea8162d968da` before moving a comment. Uranio passed 61/61 Linux CPU tests and 11/11 selected checks with Vulkan synchronization validation on RTX 3060 Ti at 1920×1080. Ángela passed 10/10 selected checks with Metal validation on M1 at 2560×1600. Both selections include the tail, stale hinge, [strut](#circuit-strut-visibility) and [articulated recovery](#live-moving-recovery). These checks do not measure speed or panel output.

Run `shadow_lab native/assets/stik.asset tail`. Add `--frames=/absolute/new/directory` for full views. Each pose gives four images in order, with and without rudder depth for each side light at 45°. Only the elevator is orange. The [asset](assets/stik.json) binds it to slot 45 and the moving rudder skin to 53 and 54. The control removes those two surfaces from light depth only. The camera, fixed fin, horn and linkage stay in place.

The [checker](render/device/stik_check.cpp) chooses 32 blocked and 32 lit elevator pixels per pair from CPU geometry. For each blocked pixel a ray toward the sun intersects only rudder skin, and both ideal and snapped light maps identify the rudder. The lit controls have clear rays. Require the first set to regain direct light and the second to stay lit. The log gives a sample pixel, receiver triangle, ray blocker and map blocker. Triangle numbers index the full asset. The ray and map sample different points.

The seven submissions per light and control cover neutral, yaw +18°, pitch −10°, both (−6°, +10°), both (+6°, −10°), hold and neutral restore. Compare the selected samples on hold and restore. With `--fault=stale-hinge` the first yaw change leaves the previous rudder in light depth. Require `wrong rudder shadow on elevator`. This isolates the tail in the diagnostic view. Repeat during flight with the installed materials.

#### Rudder shadow in flight

Run `ctest --test-dir "$build" -V -R '_tail_flight(_large)?$'` with the built-in producer. The [test](tests/shadows/tail_flight.py) uses `flight-contact-north --audit-tail` to draw each accepted pose twice. Only the second aircraft light pass omits the rudder skin. Keep every camera role, camera depth and runway visibility value unchanged. Match the original image to the direct flight on the same device. Require one receipt for each pair.

The airframe shares the elevator's material in flight. Remove the elevator in two extra CPU projections and reject a competing hit within twice the depth tolerance, both before and after grid rounding. Require eight isolated shadow samples and eight lit controls for a matched view. Keep smaller sets unqualified and continue to the next pose. `--audit-tail-stale` puts only the initial rudder back in the second pose's aircraft map. It must fail before that pose gets a verified receipt. This audit requires a fixed roster. Reject a propeller strike before drawing with obsolete indices.

16 December 2026 · 3.1 · [Input digest](#regression-evidence) `4ff3492ecdfcf274336c3680672f9d3a394f5a10efdbcc551317a12b8045a1d3`. Uranio Vulkan at 1920×1080 and Ángela Metal at 2560×1600 each matched both reciprocal launches, tick 4690 and all three [first compressions](#visible-wheel-separation). Each device also rejected stale rudder depth on both headings. At yaw input ±0.35 with pitch +0.25 the westbound return at tick 100 and its hold supplied six isolated samples on Uranio and eight on Ángela. At full input reversal the rudder reached −22.62°. No ray touched its skin among 1,027 eligible samples on Uranio and 1,979 on Ángela. Both recovered eight after reset. These results cover selected pixels in the tracking view with diagnostic materials. They do not establish continuous coverage, GPU triangle identity or pilot visibility.

##### Isolated rays and triangle attribution

Compare `flight-contact-north` and `flight-contact-2048-north` under 45° north light. At **every** eligible elevator centre with only rudder intersections, compare signed visibility and linear colour with the skin present and omitted. Count dark → lit, always lit and always dark separately. Reject new darkening. The original quota additionally requires a definite interior light-map triangle in both ideal and grid-rounded rasters, separated from the receiver by more than 1 mm. Hits within 5% barycentric weight of a triangle edge cannot supply that identity.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `ef7649f45aecbd40be4478ddacb32d7bb93ae16d3dc54ee13fff8d89e37d597a`. Primis Vulkan 1080p, westbound partial reversal at tick 100 and its hold. Both runs found eight isolated rays among 931 candidates. Both **remain unqualified** for the eight strict witnesses. The full reversal has no isolated rays. The [5° east-light test](#changing-the-flight-light-grid) measures different receivers.

| D32 grid | Dark → lit | Always lit | Strict transfers | Edge hits | Other taps |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1024² | 7 | 1 | 6 | 1 | 1 |
| 2048² | 8 | 0 | 5 | 3 | 0 |

At 2560×1600 on Ángela Metal, both grids matched the strict quota in the partial reversal and at all six wheel contacts. The all-ray check still exposed differences. Westbound at tick 100 both changed 13/17. At the initial westbound pose the larger grid changed 41/43 against 43/43 at 1024². Report the misses even when the quota passes.

## Stik apron

Run `shadow_lab native/assets/stik.asset apron` for the combined hard-map control in packets 2.1 and 3.1. Append three two-sided surfaces to the full Stik geometry. The roof (8), inclined ramp (9) and angled panel (10) stay fixed in both passes. The runway (7) receives only. A negative diagnostic stamp marks an occluded non-ground receiver. Color alpha retains the positive submission and role.

Compare both headings at 45° and 5° with a fixed light azimuth, then six translations at 120 mm clearance and nine articulated poses at 22–182 mm clearance. Keep the [self-shadow tests](#stik-self-shadow). Count a transfer only where both CPU light rasters agree on the nearest role, device depth matches within 1 mm, and the ideal, device-depth and fragment tests agree on shadow. Require at least 500 aircraft-on-aircraft witnesses per view. Require 1,000 aircraft-on-ramp at 45°, 1,000 roof-on-aircraft in centered 45° views and 1,000 panel-on-aircraft at 5°. Omit only the roof from light with `--fault=roof` or flatten only the camera ramp with `--fault=flat`. Both must fail.

The crossed lines over the wing centre correspond to the [authored retainers](../app/aircraft/ugly_stik_equipment.gd). The hard map can still alias thin parts. This scene uses a fixed camera, diagnostic colors and zero world fade.

## Stik split control

Run `shadow_lab native/assets/stik.asset apron-split` for the first [3.2 fade comparison](../docs/plans/native-shadows/math.md#preserve-the-actor-through-world-fade). Split the [same scene](#stik-apron) at its first field index. Five aircraft batches and one field batch write separate D32 maps. Both use the same 1024² lattice over 2 m with 4 m depth (8 MiB total raw depth). This isolates ownership and fade from changes in sampling. Only the split test allocates the extra Stik map and readback.

- Inspect both maps before taking their minimum for the combined control. Independent CPU rasters separate by vertex role. Allow at most 16 field and 200 aircraft depth errors over 1 mm. Apply the gear depth limits to the independent aircraft map too. The inferred nearest role can remain ambiguous between nearly coincident surfaces in a single map.
- Each ground pixel and each interior lit receiver use aircraft visibility multiplied by field visibility faded toward one. If only the field blocks, the direct fraction is the fade. If the aircraft blocks, the direct fraction is zero. For shaded mesh pixels subtract the direct fraction from the negative stamp and role. Decode the role from color alpha because a fraction near one can round to the next integer. Require at least 1,000 confirmed ground samples each for field only, aircraft only and both. The apron transfer counts in this mode require one blocking map and one clear map before fade. Report dual blockers separately as `joint_mesh`. `field_actor_active` separately counts remaining darkened aircraft samples over confirmed field-only hits. Require at least 1,000 such hits in centered views.
- Before recording, check every transformed vertex with 10 mm reserve. Between the original ten views and the nine articulated poses, add six pairs at fixed pose. For each heading at 45° run fade 0, ½ and 1. In every pair request 2 m first, then force a failed 1 m fit. Reuse the enclosing 2 m allocation with freshly drawn geometry. Compare all linear RGB components exactly within each pair. Require six confirmed fallbacks across 31 submissions.
- Inject `--fault=joint` to fade both shadows together, `swap` to exchange write targets, `clipped` to upload the wrong span, `duplicate` to draw the field into both maps, `strut` to omit the nose strut from aircraft depth or `unfit` to deny the enclosing map before submission. Each failure has a dedicated check.

### Moving field fade

Run `shadow_lab native/assets/stik.asset apron-fade`. At 45° move the Stik 156.25 mm along Z in ten equal steps, then reverse the heading and course. Keep the field and orthographic camera fixed. At each of the 11 stations per heading draw a 2 m control and a forced 1 m fit failure as above. Require all 22 fallback images to match the primary linear RGB exactly.

The [shared shader](render/device/horizon.inc) evaluates smoothstep at each receiver's camera-axis depth. The band is 0.5 m wide. Its centre moves from 17.5 to 14.5 m and back. The [CPU check](render/device/stik_check.cpp) reconstructs the station from submission order and evaluates the cubic using the camera raster for meshes and the ground plane for the runway. Allow 0.00005 absolute error for partial visibility, including signed-stamp rounding of up to 1/32768. Keep binary decisions exact and apply the existing mismatch limits.

Require the roof, ramp, self-shadow, dual mesh blockers and all three ground cases throughout. At each midpoint at least 1,000 field-only aircraft samples must have visibility between 0.01 and 0.99. At full fade the field must leave all confirmed field-only aircraft samples lit while the aircraft still blocks light. `--fault=lag` uploads the previous station's band and must fail comparison.

15 December 2026 · VQ-04b-S05 / 3.2. [Input digest](#regression-evidence) `4a1aa99f37ef4f36069afd01c153765533324382001e0f9315b0ead656322e63`. The full suites passed on Ángela (140/140, M1 Metal 2560×1600 offscreen) and Debian (145/145, Vulkan lavapipe 1920×1080 under Xvfb). On Ángel the 1080p Metal apron and horizon selection passed 17/17. On Uranio the RTX 3060 Ti passed 30/30 selected 1080p Vulkan checks with synchronization validation, including the apron sweep and matched incident. The two midpoints had 7,471 and 14,175 partially lit aircraft pixels on Ángela and 4,094 and 6,532 on lavapipe. Both backends rejected the lagged band.

This sweep isolates the cutoff on identical grids. Keep it as the baseline for the independent fit.

### Independent apron grids

Run `ctest --test-dir <build> -R '_apron_' --output-on-failure` on a device build. Each mode below repeats both headings of the [moving fade](#moving-field-fade). At each station compare the fitted image with the fallback from a forced 1 m request. Require identical linear RGB within every pair.

- `apron-grid` keeps the 2 m field fixed. Project the final aircraft vertices, round the centre to the nearest texel and try spans in 125 mm increments. Recheck the uploaded fit with 10 mm to spare. These poses select 1.375 m at 22 distinct positions. Both D32 maps use 1024² texels and the same 4 m depth interval. Compute each tap, receiver plane and runway depth on its own grid. Outside the proven aircraft footprint and guard, skip the actor fetch. Still require 1,000 confirmed field-only ground samples outside the actor map per draw.
- `apron-mask` removes the roof from the camera draw only. Require zero roof pixels and keep testing its shadow on the aircraft.
- `apron-pan` moves the orthographic camera from −156.25 to +156.25 mm and back. At each step translate the 2 m field grid by ten texels in U and one in the opposite V direction. Include its origin when reconstructing the runway depth. Hide the roof from the camera at the middle five stations of each heading. Keep drawing it in field depth. Check the camera, both grids and roof visibility against submission order.
- `apron-crop` raises clearance from 2 to 122 mm so the shadow extends past the ramp. Centre a 1.5 m orthographic view at X = −1.67 m. All aircraft vertices must lie beyond its right edge. Require zero aircraft pixels and at least 1,000 confirmed aircraft shadow samples each on the ramp and on runway clear of field shadows. This crop tests those two transfers only.

Inject a missing actor origin, shared tap addresses, a roof missing from depth or an aircraft culled from depth. Require the corresponding ownership, visibility or draw failure. In `apron-pan` delay the camera, eye mask, field origin or aircraft origin separately by one station. Require a camera mismatch for the first two and a depth ownership mismatch for the others. A startup error cannot pass a fault test.

16 December 2026 · VQ-04b-S05 / 3.2 · [Input digest](#regression-evidence) `75578a4f209e7a8d583105ecbb0f1998c8424dc5c29fdb577d906d71a970eae0`. Ángela passed 147/147 Metal tests at 2560×1600. At 1920×1080 Ángel passed 24/24 selected Metal tests. On Uranio 63/63 selected tests passed with lavapipe and 27/27 with the RTX 3060 Ti. The runs used Metal API validation or Vulkan synchronization validation. At `909eb0af7` the [Ubuntu](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49682733785/job/153036056796) and [Windows](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49682733785/job/153036056109) jobs each passed 59/59 CPU tests and 32 strict compiler commands. These are correctness checks.

On Ángel (M1 Metal) and Uranio (Vulkan lavapipe), at 1920×1080, the roof went from 33,698 visible pixels to zero. Both modes retained at least 12,313 roof-to-aircraft samples per image. With the aircraft out of view, the minima were 1,363 on the runway and 59,075 on the ramp across all 44 images on each device.

**Moving grids · 16 December 2026 · VQ-04b-S05 / 3.2.** [Input digest](#regression-evidence) `d76233cc6276f74d2edbf620b8419e5b425c4f4f04fd738e67c7e90bc3baf696`. Each device matched all 22 fallback pairs, hid the roof in 20 of 44 views and rejected all four delays. Counts below are minimum confirmed samples per view, except the last column. The roof count measures blockers before applying the fade.

| Device and offscreen target | Roof → aircraft | Aircraft → ramp | Aircraft → aircraft | Maximum runway disagreements |
| --- | ---: | ---: | ---: | ---: |
| Uranio · RTX 3060 Ti · Vulkan 1920×1080 | 12,310 | 3,928 | 5,313 | 4 |
| Ángela · M1 · Metal 2560×1600 | 24,016 | 6,993 | 9,190 | 5 |

On a disposable Metal build, omitting the field origin from runway depth raised first-view disagreements from 2 to 6,759. This test used the same pan before the aircraft delay case was added.

At `2cdbf59f2` the [Ubuntu](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49690828867/job/153063810112) and [Windows](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49690828867/job/153063810511) builds passed 59/59 CPU cases each. The device runs above cover the moving grids.

The pan uses one directional light, a fixed field span and a scripted camera. Multi-layer split movement, pilot perspective, contact quality, resource pressure and display performance remain open.

### Projected D16 on Vulkan

Run `ctest --test-dir <build> -R '_apron_d16' --output-on-failure`. This [L1 experiment](../docs/plans/native-shadows/gpu-routing.md#raster-first-on-weak-devices) keeps the camera at D32. `apron-grid-d16` samples a 1024² field and a 256² aircraft tile. Only the runway and field objects receive the local cue. The field can still shadow the aircraft. `apron-field-d16` omits the local image, descriptor, fit, depth pass and readback.

Use a half-code allowance over the 4 m depth range (30.52 µm) and bound the slope term for a half subpixel at eight fractional bits. Check the continuous raster first. Where both CPU rasters agree on role and D16 code, require clear to remain clear and covered depths to agree within one code. The negative controls offset the grid origin and corrupt decoded depths by two codes.

On 16 December 2026 Primis (UHD 630) and Uranio (RTX 3060 Ti) ran 44 views per setting at 1920×1080 with Vulkan synchronization validation. Both retained identical field depth across the sweep and identical linear colour on the aircraft and runway outside a guarded caster rectangle in each matched pair. The projected tile produced one depth hash per heading. Each device confirmed 3,983–4,873 aircraft → ramp and 12,363–12,468 roof → aircraft blockers per enabled view, zero aircraft → aircraft, zero mesh visibility disagreements against the snapped oracle and up to four runway disagreements. The 22 forced undersized fits recovered the original image.

| Shadow images | Logical | Primis allocation | Uranio allocation |
| --- | ---: | ---: | ---: |
| Field only | 2 MiB | 2,560 KiB | 2,048 KiB |
| Field and cue | 2.125 MiB | 2,720 KiB | 2,176 KiB |

These are image memory requirements, excluding camera, staging and other resources. The two settings run separately. Fit fallback reuses an allocation. Transition peaks, pressure and display cost are unmeasured.

Two rejected Primis trials explain the scope. A geometric 256² tile missed 220 mesh shadows on submission 19 even after rounding the CPU comparison to D16. With Projected and a world-snapped origin, submission 31 lost 157 depth samples and disagreed on 1,037 runway pixels. Snap relative to the rigid translation in this fixed-pose test. Keep the geometric flight path separate.

### Projected approach

The Vulkan `_apron_d16_flight` case reuses the [two accepted approach segments](#reciprocal-approaches-through-the-fade) at ticks 4683–4693. Run `apron-flight-d16` and `apron-flight-d16-field` with the same moving camera, changing roof visibility and shifting field grid. Compare protected colours and field depths per submission. Require 22 distinct aircraft maps, identical depths and colour after each forced fit failure and rejection of a previous pose's light mesh on submission three.

Centre the aircraft tile on the projected bounds of each final pose. Rounding to a fixed world grid gave up to 30 continuous and 26 snapped runway disagreements on Primis. Compare perspective fade at the actual receiver plane except at grazing angles. For the flight tile only, report discrepancies above one depth code separately. Accept one only when both rasters identify the same interior triangle and the difference fits its slope over half a raster subpixel plus rounding, capped at four codes.

On 16 December 2026 both Primis and Uranio completed 44 enabled and 44 field-only views with Vulkan synchronization validation at 1920×1080. Both found up to 15 continuous and zero snapped runway disagreements, up to two snapped mesh disagreements, and one steep texel differing by two codes at west 4686 and its repeat. The enabled draws retained 3,505–6,772 aircraft → ramp and 11,766–29,290 roof → aircraft blockers. This short reciprocal pass leaves full taxi, lift, contact quality and fallback under allocation pressure open.

### Moving Stik perspective

Run `ctest --test-dir "$build" -V -R '_apron_zoom'` with device tests enabled. Both modes use the [moving grids](#independent-apron-grids), a 16 m eye distance and 11 lens widths per heading. Every primary draw has a forced 1 m request that must recover the same complete 1.375 m tile before drawing. Require identical paired RGB. `bad-backup` uploads the rejected tile width on the backup draw and must change the image. Keep the separate lens delay, fade delay and missing off-camera caster failures.

- `apron-zoom` pans while the target width changes from 3.34375 to 3.65625 m and back. Hide the roof in the middle five stations of each pass. The full sweep must still identify aircraft self-shadow, roof shadow on the aircraft and aircraft shadow on the ramp. A wider exploratory sweep lost the last joint aircraft and field witness at 4 m on Vulkan. Leave that lens unqualified.
- `apron-zoom-crop` keeps the Stik outside the view and changes the width from 1.296875 to 1.453125 m and back. Verify its shadow on both the ramp and exposed runway.

The [shader](render/device/zoom.inc) reconstructs axial depth for the fade and intersects the pixel ray with the runway. Near a texel edge, compare the undivided ray to that edge. The orthographic tie rule moved 251 pixels to a different result from the snapped reference at submission 11 on Ángela (3.5 m). Keep the [binary64 comparison](render/device/stik_check.cpp) and the 80-pixel rejection limit.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `1b0babe4f0a1b3bbc68ef3c91997aedc6e6b30c8a3697ab18d7377626961284d`. Both devices matched all 22 fallback pairs per mode. Counts are minimum transfer samples per view. The last column gives the maximum snapped runway differences across both modes.

| Device | Roof → aircraft | Aircraft → ramp | Aircraft → aircraft | Off-camera aircraft → runway | Maximum differences |
| --- | ---: | ---: | ---: | ---: | ---: |
| Uranio · Vulkan 1920×1080 | 11,876 | 4,237 | 4,459 | 1,468 | 1 |
| Ángel · Metal 2560×1600 | 23,137 | 7,539 | 8,029 | 2,569 | 3 |

The aircraft translates with a fixed control pose. The scripted camera and forced preflight fit do not establish pilot visibility, articulated flight or recovery from allocation failure.

### Reciprocal approaches through the fade

Run `ctest --test-dir "$build" -V -R '_apron_flight$'` with the built-in producer and device tests. The [runner](tests/shadows/apron_flight.py) takes the west and east runway sessions from initialization through ticks 4683–4693. Each leg contributes eleven consecutive accepted poses before nose compression. Keep their height, attitude, moving surfaces and displacement. Anchor each field at the tick 4688 site with a 236 mm longitudinal offset and rotate the grid 32° to fit the track. Recover the source position from three vertices per pose within 2 µm. A missing step or reversed approach must fail before drawing.

- `apron-flight` pans a 16 m perspective camera with target widths of 4.09375–4.40625 m. Hide the roof only in the eye pass at the middle five stations. Check its contribution to the aircraft through the fade, the aircraft's self-shadow and its shadow on the ramp.
- `apron-flight-crop` keeps the moving aircraft outside the camera. Check its shadow on both the ramp and the clear runway. Both modes fit each pose independently, reject the 1 m request and require the recovered image to match the primary. Inject a stale aircraft depth pass with a current eye, a clipped backup and a missing off-camera caster.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `83ec835f10cdcbd6303ea649de23b0ef61b3a365089357e5f970ae9ae18e19f9`. Each device passed 44 pairs and all five negative cases. Moving the recorded north origin by 1 mm in disposable reports failed on each leg. The first three columns count minimum confirmed samples in the full view. The next two use only the crop.

| Device | Roof → aircraft | Aircraft → aircraft | Aircraft → ramp | Off-camera → ramp | Off-camera → runway | Max snapped runway differences |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Uranio · Vulkan 1920×1080 | 11,657 | 2,475 | 3,512 | 16,147 | 8,992 | 1 |
| Ángela · Metal 2560×1600 | 21,723 | 4,540 | 6,240 | 28,703 | 21,157 | 1 |

**Corrections.** On Ángela, submission 13 in the full view disagreed with the ideal visibility at 153 mesh samples. Intersecting the pixel ray with the receiver plane for the fade reduced this to zero. The separate device-depth comparison still measures the difference from raw raster depth. On Uranio, submission 15 disagreed with the snapped runway at 211 pixels on row 659. Evaluating the smaller tail of the cubic before complementing it reduced this to zero. Keep the [independent comparisons](render/device/stik_check.cpp) and the original rejection limits.

**Limits.** The longer roof and shorter ramp keep all transfer directions observable. In a prior crop with the ramp toe at −1.095 m, only 909 isolated runway samples remained at east tick 4692 on Ángela, below the required 1,000. The final toe is −1.05 m and crop centre −1.625 m. The [shader](render/device/zoom.inc) retains raster depth when the absolute ray and normal dot product is below 0.01. Test both sides of that threshold. These scripted cameras do not establish pilot visibility, touchdown, installed scenery or real allocation recovery.

### Crossing the field map edge

The same runner adds `apron-flight-span`. Change the field width from 1.875 to 2.03125 m and back, shift its second axis by 96 texels and keep the camera and aircraft fit from the full view. Reverse the fade so the moving band intersects the exposed aircraft shadow. Check each caster against its own map with a 10 mm margin. An out-of-bounds field tap is clear only because the entire field caster set fits. Always test the aircraft map independently on runway and mesh receivers. Reject an undersized field before drawing and a stale field width at submission 3.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `ea3354c98929c7876dfcd20d9aceacad73e8535c2da234b4729c45a5a3e55fa3`. The original shaders rejected the first west view as an invalid surface and skipped aircraft shadows on runway samples beyond the field. Both corrected paths passed all 22 additional fallback pairs, the 44 earlier pairs and seven negative cases. Each device found isolated aircraft shadows outside the field in seven of the 22 primary runway views.

| Device | Outside field on runway, west 4683 / east 4693 | Outside field on aircraft, west 4683 | Min roof → aircraft / aircraft → aircraft / aircraft → ramp | Max runway differences, ideal / snapped |
| --- | ---: | ---: | ---: | ---: |
| Uranio · Vulkan 1920×1080 | 12,782 / 5,441 | 3,024 | 11,626 / 2,499 / 3,512 | 3 / 0 |
| Ángela · Metal 2560×1600 | 22,848 / 9,735 | 5,457 | 21,645 / 4,591 / 6,240 | 4 / 1 |

At west tick 4684 Uranio confirmed 6,965 runway and 1,278 self-shadow samples outside the field and inside the fade band simultaneously. Ángela confirmed 12,270 and 2,337. At east tick 4692 the same runway control counted 2,453 and 4,303 respectively.

Use the west endpoint for the outside self-shadow check. At east tick 4693 only seven such samples were confirmed on Ángela and none on Uranio. These counters qualify one procedural light and the two recorded resolutions. An incomplete field inventory still requires a conservative fallback.

### Pilot lens cuts

Run `ctest --test-dir "$build" -V -R '_pilot_lens$'` on the [same approaches](#reciprocal-approaches-through-the-fade). Aim from 1.7 m above ground at a moving point on the runway. Alternate 20, 50 and 100 m slant ranges. Compare the 50° vertical lens with the [constant autozoom law](../app/render/pilot_camera.gd) for 1.524 m and 30 pixels at 1080 rows. Only the eight 100 m views narrow. The other 14 must match linear image hashes, including the forced backups. Reject a stale lens at submission 3. Check sky separately from the runway and require the same visible triangle before comparing mesh shading.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `d8a9b0a3d39409c9296164154ff81c6a42cfe8268754bd070776e3d0c31fa9ce`. Both devices passed 66 primary and backup pairs. **All eight distant views lost the isolated aircraft shadow at pixel centres with either lens.** Zoom increased aircraft coverage. Neither lens gave a single runway pixel 50% coverage by the isolated shadow on the 41×41 CPU grid.

| Device | Aircraft pixels, fixed → auto | Isolated shadow area in output pixels, fixed → auto (41×41) | Min recovered / max extra at 16× |
| --- | ---: | ---: | ---: |
| Uranio · Vulkan 1920×1080 | 7–17 → 30–46 | 0.68–1.07 → 2.07–2.66 | 97.59% / 0.75% |
| Ángela · Metal 2560×1600 | 20–37 → 66–103 | 1.41–2.21 → 4.61–6.06 | 98.46% / 0.80% |

The [CPU reference](render/device/stik_check.cpp) projects triangles onto the runway and excludes camera occlusion and field overlap at 16, 23, 32 and 41 samples per axis. `apron-flight-detail` magnifies the central autozoom region 16× at 100 m for **all 22 poses**. Compare with the identical 16×16 subpixel grid, require at least 90% of reference samples and at most 10% extra per pose, and reject a missing runway caster. Recovery and extra use that grid's reference count. The grid estimates differ. This crop diagnoses coverage without changing the normal image. Check the final output separately, including mesh silhouettes. The synthetic cuts do not exercise the installed Club station, continuous tracking or pilot acceptance.

### Distant runway coverage

Run `ctest --test-dir "$build" -V -R '_pilot_resolve$'`. `apron-flight-resolve` keeps the [100 m autozoom lens](#pilot-lens-cuts) at output resolution through all 22 poses. Project the bounds of both depth maps onto the runway. Inside their screen rectangle, distribute 256 hard comparisons per pixel over 16×16 cells, sampling each 1/256 strip once on both axes. Apply the field fade before averaging. `apron-flight-field` removes only the aircraft term on the runway. Require identical non-runway pixel positions and linear colors, a positive difference on the runway and identical primary and backup images. Reject the centre-only path at the first submission.

- Check the summed absolute visibility error against the snapped maps (≤0.05 equivalent pixel per image). Compare every runway color with the inferred lighting. Subtract the reconstructed field-only loss per pixel to isolate the aircraft.
- Separately project the original triangles at 83×83 and 127×127 samples per pixel. At each subpixel, check the first camera hit and attenuate the aircraft contribution by the fraction of light already blocked by the field. Credit the smaller of reference and recovered area in each pixel. Require ≥90% recovered and ≤10% added area against **each** grid on **each** image. Report the sum of absolute differences between the grids relative to the 83×83 total.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `584437a152966cfc2812692c88fad92ec9a3e1251c867b4b1122661d4a7974be`. A regular 16×16 resolve on Ángela recovered 98.85% or more on a matching grid but only 78.94% on the worst 41×41 comparison. The same rows repeatedly missed a narrow shadow. Keep the independent grids.

| Device | Runway difference in equivalent pixels | Min recovered, 83 / 127 | Max extra, 83 / 127 | Max grid disagreement |
| --- | ---: | ---: | ---: | ---: |
| Uranio · Vulkan 1920×1080 | 2.10–4.50 | 95.17% / 97.46% | 4.60% / 3.34% | 6.47% |
| Ángela · Metal 2560×1600 | 4.64–9.88 | 97.17% / 97.74% | 2.71% / 1.40% | 4.82% |

This diagnostic estimates the **whole aircraft** contribution. The GPU tests camera visibility at pixel centres. The reference counts partially hidden pixels, so silhouette error is included. Neither grid proves continuous area or individual tire and wire coverage. Check actual pilot motion, transition cost and legibility before enabling any flight path.

## Stik phase search

Run `BUILD/tests/shadows/shadow_stik_phases native/assets/stik.asset` in a release build for the offline part of [3.2a](../docs/plans/native-shadows/math.md#joint-phase-and-local-refinement). Add `--all` for every sample. The [part table](render/device/phase_grid.hpp) binds six features by stable installation slot before compaction. Cases 0–239 retain their original order and geometry. They isolate eight straight nose wire segments between coil and bend, the left main axle sleeve, the aluminum nose hub and the nose tire with 0 and 60 mm nose compression. Cases 240–359 isolate the left and right main tires with both mains at 0 or 20 mm and the nose unloaded.

The sweep uses the intact roster. A separate loaded, steered pose requires identical selected triangles after swapping propeller blades for stubs, despite the change in index offsets. Reject duplicate, absent, wrong-sized and two-sided replacements. The [manifest check](tests/shadows/asset_admission.py) verifies critical paths, culling and flex channel order against the installed roles. These controls depend on the pinned Stik asset.

For each unloaded and compressed part use 2°, 5°, 12°, 30° and overhead light toward +X, both 0° and 45° light-grid rotations, and 3 m / 256, 3 m / 512 and 2 m / 1024. The grid origin is the model datum. A tap samples position `(k + ½ + i/64, l + ½ + j/64)` in texels. Evaluate the union of front-facing projected triangles. Compute covered area by quadrature on a separate half-step lattice with a summed-area table for each reconstructed cell. Each area unit is 1/4096 texel². A quarter-texel rectangle tests negative coordinates, both edges, overlap and ties. The neutral wire has a separate analytical 4 mm strip check.

Each `sample` row gives case number, i, j, occupied taps, missed area and excess area. The case summary records the first worst loss and excess in increasing (i,j) order. `empty` counts total disappearances among 4,096 phases and `axial_empty` among the 252 axial phases. Six end-on wire projections have no reference area and supply no positive evidence.

At 5° with zero compression and rotation the isolated wire has 2,688, 1,280 and zero empty phases in increasing resolution order. Even the 1024² case loses projected area. These counts measure isolated hard taps before depth competition, bias, receiver visibility or filtering. They cannot certify a contact gap, a temporal streak or a quality tier.

16 December 2026 · VQ-04b-S05 · [Input digest](#regression-evidence) `bbb141c35354974a09928dd0981037df6fb8198b9099e1094d6a6c214188a21a`. Neither main tire disappeared across 120 settings × 4,096 phases. The worst losses and excesses below are independent maxima over 40 settings per row, relative to reference area. Even a surviving silhouette can lose substantial area.

| Span and depth grid | Worst loss | Worst excess |
| --- | ---: | ---: |
| 3 m / 256² | 32.70% | 46.78% |
| 3 m / 512² | 16.33% | 21.55% |
| 2 m / 1024² | 4.77% | 6.37% |

All 120 main tire [atlas](#stik-phase-atlas) submissions per device matched the snapped reference on Primis and Uranio Vulkan and Ángela Metal. The separate static contact masks still isolate four features.

## Stik phase atlas

Run `shadow_lab native/assets/stik.asset phase-wire`. Repeat with `phase-sleeve_left`, `phase-hub_nose`, `phase-tire_nose`, `phase-tire_left` and `phase-tire_right`. Each run covers 60 [phase search](#stik-phase-search) settings. The host reuses one vertex buffer after command completion. Every submission packs 256 disjoint 64² crops in the 1024² D32 map. The first 252 use each axial pair exactly once. The next two repeat the CPU-selected maximum loss and excess, even if already axial. The last two straddle a texel centre at the minimum V vertex by ±1/128 texel. `crossing` reports total occupied taps per crop. The contours can also change elsewhere in the crop.

The CPU places projected triangles at constant depth to isolate raster coverage. Recover the axial and worst phases from the packed binary32 vertices before drawing. Read every depth sample after rendering. `changed` counts axial crops whose tap counts differ from ideal unsnapped geometry. `loss` and `excess` report the selected (i,j) and device/ideal tap counts. An empty crop is a sampling result. Only agreement with the raster reference passes this check.

The [reference](render/device/stik_check.cpp) rounds viewport coordinates to binary32, then snaps to the subpixel lattice with upper/left edge ownership. For this projection, test ties to even at Vulkan's reported precision (at least eight bits) and upward ties at eight bits for Metal. These are measured hypotheses on llvmpipe and M1. Require zero depth disagreements above 10⁻⁶. Shifting the draw a quarter texel with `--fault=shift` or collapsing a phase axis during packing with `--fault=collapse` must fail. The atlas does not test competing depths, actual output receiver samples, gap or streak boundaries, or standalone allocation cost at each map size.

## Stik ground contributions

Run `BUILD/tests/shadows/shadow_stik_contact native/assets/stik.asset` for the offline full-geometry [Q03 subset](../docs/plans/native-shadows/qualification.md#contact-and-display-acceptance). CTest uses `--screen` for four positive controls. Print both pinned manifests with `--manifest`. After the asset and sampling settings, four rows identify the [features](#stik-phase-search) by first intact index and count. Subsequent rows give elevation in degrees, lift in mm, camera centre X and Y in output pixels and the dimensions of the centered crop.

- Freeze a 1920×1080 orthographic camera 3.6 m wide, looking toward (0, −0.6, −0.8). Track each shadow footprint by whole pixels. The unloaded aircraft starts at its lowest vertex and rises by 0, 20, 100 or 500 mm. Use parallel rays at noon and 2°, 5°, 12° and 30° toward +X. Keep a separate 5° +Z manifest. The +X series has no qualifying positive for the left sleeve.
- Trace every opaque triangle with its authored sidedness. Since the model is entirely above the plane, record all blockers per ground ray as a bit set. Skip samples where an aircraft triangle covers the ground in the unchanged camera. The visibility change from removing one feature is one only if its bit alone is set. Check the crop centre and an exclusive sample when present with direct 3D intersections. Compare the six finite grids from the phase search at the model origin, without a phase offset.
- Select pixels with at least half the full sample weight changed on uniform 4², 8² and 12² patterns. Report inconsistent classifications as ambiguous. Measure recovery at one quarter weight using the same 12² ground samples. Require four full pixel equivalents of reference area for the 90% screen. `lost_samples` and `extra_samples` count disagreements directly at 12², including ambiguous pixels, in units of 1/144 pixel. They are estimates. An unresolved row has insufficient reference area or ambiguous pixels. It can also have a rejection on its stable subset. A zero rejection flag is no quality guarantee.

For the 5° +X wire at zero lift, the unrotated 3 m / 512 grid recovers none of 225 stable pixels. The 2 m / 1024 grid recovers 221. The latter still misses 9,232 subpixel samples and adds 5,806. With +Z and a rotated 1024² grid the wire recovers only 408 of 625. Keep all three settings unqualified. This [CPU screen](tests/shadows/stik_contact.cpp) measures ideal hard coverage on ground. It excludes camera-visible aircraft receivers, GPU quantization, continuous motion and measured contact gaps.

## Bounded gear refinement

Run the [ground contribution screen](#stik-ground-contributions) with `--refine` for the offline [B3a experiment](../docs/plans/native-shadows/math.md#joint-phase-and-local-refinement). CTest uses `--refine-screen` for the four directional controls and a forced link refusal. Only the flat opaque upstream case is admitted. This experiment recomputes a crop on CPU at 12² samples per pixel.

Partition the intact 18 gear surfaces, including the bearing, from the rest of the aircraft. Project their 8,736 current triangles through the light plane into the ground sample grid. The [coverage evaluator](render/shadows/core/gear.hpp) bins guarded rectangles into 32² sample tiles. On each affected ray keep positive upstream height, nearest to the source, and the set of feature tags for the removal tests. Replace the entire gear term. Only the non-gear bits of the original map participate after replacement. Check every refined tag against the exhaustive ground mask before scoring.

Limit each crop to 9,000 triangles, 32,768 grid tiles, 524,288 links, 250 million rectangle sample tests and 24 MiB logical storage for projected input, bins, tile scratch and output. This excludes the existing map, reference, host and allocator overhead. Report occupied tiles and reserved work. On refusal, discard the partition and score the current complete hard map. The [limit checks](tests/shadows/gear_limits.cpp) cover exact capacity, each cap reduced by one, invalid input, reversed faces, hidden owners and tile edges.

The 5° +X wire control recovers all 225 stable pixels after refinement at 512². A denied refinement reproduces the original loss. The coarse non-gear term can still suppress the nose tire under +Z light. Retain the ambiguity and gap gates. This CPU result carries no speed, GPU or pilot qualification.

### Nose tire edge check

Run `shadow_stik_contact native/assets/stik.asset --edges` and repeat with `--refine-edges`. CTest runs `--edge-screen` on the two 5° controls at zero lift. Use the same contribution crops. Add a 13² reference pattern to challenge the even patterns near 50% coverage. At each lift keep the eye mask fixed. Scan along the projected beam toward −X or −Z. For the overhead control scan toward increasing image Y. This tests the **change** in separation against the true-lift image. It does not measure absolute wheel clearance.

1. Compare the first visible band where removing the nose tire alone changes at least half the pixel. Require all four reference patterns to agree on the first pixel. Stop the stable band at the first disagreement or uncovered pixel. Count empty and unstable lines separately. Require at least four pixel equivalents across the stable mask, weighted at 12².
2. Find the first overlapping candidate band at the same 50% contour, using the 12² samples. Follow it back to its start. Report detached earlier bands and splits within the reference interval. Pair disjoint bands only when both are unique on that line and the reference ends unambiguously. Otherwise mark them unpaired. A missing line has no candidate band at all.
3. Report signed offsets in whole output pixels. Positive means more separation. `gap_reject` tests the maximum against 2 px. `coverage_reject` flags missing, detached or split bands and new pixels where every reference pattern fell below half coverage. Count these new pixels even on empty lines. Report extra and lost samples independently. The [scan tests](tests/shadows/stik_contact.cpp) include isolated false positives, disjoint one-pixel bands shifted in both directions and the 2/3 px boundary.

The [15 December CPU build](#cpu-test-coverage) reproduced the full sweep. Across 144 grid, lift and light combinations the hard maps exceeded the gap limit in 77 and failed coverage in 120. All 77 gap failures also failed coverage. At 5° and zero lift the unrotated 512² map added up to 3 px under +X and 22 px under +Z. CPU refinement matched all 1,104 stable leading edges. It still lost some subpixel samples. In both arms all 144 combinations lacked sufficient evidence or contained ambiguous pixels or unpaired lines. Overhead lighting gave no qualifying tire edge in this view. Counts of failures and unresolved combinations can overlap. This screen leaves flight sequences and displayed gaps open.

## Runway projection

Run `shadow_lab native/assets/stik.asset contact` for the 19 [self-shadow views](#stik-self-shadow). For a [runway session](#runway-view) use `flight-contact` or `flight-contact-north` with the corresponding stream. Both accept [direct presentation](#direct-presentation). For example, from the installation root run the following and enter numbered commands.

```sh
bin/stik_stream --soft --live-view | bin/shadow_lab share/openrc/stik.asset flight-contact --present
```

Keep the aircraft map for self-shadow. Draw the same five batches again with the same face policy into a separate D32 target at output resolution. For each vertex at height h above the horizontal runway, shift X by −h times the light X/Y ratio. Project this ground point with the eye transform. Use depth 1 − h/128 and strict less against clear depth one to exclude buried geometry. Heights within about 4 µm of contact can round to the clear depth. Read the corresponding texel only on visible runway pixels. Raw added depth costs 7.91 MiB at 1920×1080 and 15.625 MiB at 2560×1600.

Compare device visibility with two CPU projections using continuous and grid-rounded vertex coordinates. Allow 500 and 80 differing pixels respectively. `tile_reference_errors` compares the conventional ideal map to continuous projection. `ground_errors` compares device output to that projection. The [session check](tests/shadows/contact.py) requires the latter count below half the former for each pose, including a lowered aircraft, both headings, strike, hold and reset. `contact --fault=old-map` samples the original map and must fail. At 1080p on software Vulkan, the intact and broken views at tick 4708 each differed by one pixel, against 468 and 447 for the ideal map.

On 13 December 2026 the installed M1 viewer with Metal API validation delivered 18 presentation callbacks at 2560×1600 on the scaled desktop. The clocked command reached tick 113, paused, redrew and reset. The viewer coalesced 98 steps. Each draw used one color target with no readback.

This single-sample full-aircraft experiment assumes one flat receiver and a hard light. It leaves general field reception, subpixel coverage, temporal gaps and cost on target devices open. The [bounded gear refinement](#bounded-gear-refinement) remains a separate CPU experiment.

### Moving gear contributions

Run `ctest --test-dir "$build" -V -R '_gear_(east|west)$'` with the built-in producer. The [test](tests/shadows/gear_flight.py) sends the initial pose and **every accepted tick from 4692 through 4699** on both reciprocal approaches. Nose compression starts at 4694, right at 4697 and left at 4698. Keep the launch as a separate control. It is not adjacent to touchdown.

Use `--audit-gear` with `flight-contact-north` (45°) or `flight-low-north` (5°). For each pose, draw the intact aircraft, then omit only the ground shadow from one part at a time. Keep the aircraft map, eye geometry and camera fixed. The [checker](render/device/stik_check.cpp) cuts the GPU index batches and independently skips triangles by installation slot in the CPU projection. In order, the wire, left sleeve, nose hub and nose, left and right tires use slots 95, 88, 91, 89, 79 and 83. The first four use the [phase intervals](render/device/phase_grid.hpp). Each main tire uses all 2,400 indices. The checked pose receipt follows all seven submissions. Compare the unmodified color with direct output on the same device.

Count a contribution only where removal exposes light at a runway sample. Record missing and extra samples, camera disagreement and the signed shift of the first connected edge on each row, scanning from the light. Reject recovery below 90% for a reference of at least four pixels or a matched edge more than two pixels late. Require a clean positive control per part across the experiment. The 45° east-light launch supplies the otherwise unobserved sleeve. A zero-area reference cannot establish why a part is unobserved. The gear diagnostic reports `MEASURED` even on successful completion. Keep ordinary checked flight strict about an absent nose strut.

16 December 2026 · VQ-04b-S05 · [Input digest](#regression-evidence) `b77b4534836c358133eec045c7a8eb1ebd7a5e740dd0e4d1ec7200aa90c2f39c`. Each north-light row sums 18 poses × 6 omissions, excluding the transverse launch. Errors count output pixel samples across the sequence. Ambiguous receiver counts can overlap errors.

| Device and sun | Recovered / reference | Extra | Ambiguous | First edge shift (px) |
| --- | ---: | ---: | ---: | ---: |
| Uranio · Vulkan 1080p · 45° | 1,538 / 1,538 | 0 | 0 | 0 |
| Uranio · Vulkan 1080p · 5° | 28,800 / 28,809 | 16 | 3 | −1 to +1 |
| Ángela · Metal 2560×1600 · 45° | 2,752 / 2,752 | 0 | 0 | 0 |
| Ángela · Metal 2560×1600 · 5° | 51,485 / 51,489 | 13 | 2 | −1 to 0 |

Primis (Intel UHD 630, Vulkan driver 104857607, 1080p) used the Debian binaries built on Uranio. After an initial thermal stop, five separate cooled runs covered the four heading/light combinations and the transverse control. All 222 contribution records matched Uranio, including extras and ambiguous samples. The full-color checks compared direct and checked paths **within** each device. This is the D32 projection control, with no timing or [L1/L2](../docs/plans/native-shadows/gpu-routing.md#raster-first-on-weak-devices) qualification.

At 5° eastbound tick 4694 on Ángela, the wire recovered 165/165 and the nose tire 811/811. Both still gained a pixel. Retain these edge cases and compare individual receiver hits under supersampling. These pixel centres do not establish signed separation from the wheel, continuous motion outside the eight ticks, a displayed result or [Q03 acceptance](../docs/plans/native-shadows/qualification.md#contact-and-display-acceptance).

### Visible wheel separation

Run the [gear tests](#moving-gear-contributions) for both headings. The side modes retain the launch and each first compression. At 45° sunlight, `flight-contact-side` uses the east beam and `flight-contact-side-north` uses north. Below 0.35 m the inspection camera looks across the runway from about 15° above it. By 2.1 m it returns to the tracking view.

For each wheel, [scan](tests/shadows/contact_edge.hpp) from right to left. Count clear runway pixel centres between its silhouette (including the hub) and the first isolated tire shadow. Reject ambiguous depth, interference, clipped edges and disconnected spans. Keep missing and unobservable rows separate. Compare the device and CPU projection on the same eligible rows. Zero clear centres does not measure physical clearance or hidden overlap.

16 December 2026 · 3.2a · [Input digest](#regression-evidence) `45426872823b1eecc7c18dc67270a0f5e54872e4db1a13665841797bcd9597f2`. Eight selected tests passed on each device and both builds passed 37 strict compiler checks. Each cell gives usable / total rows and minimum clear pixels. Every eligible row in these views had a signed device minus reference difference of zero.

| First compression · heading · beam | Uranio 1920×1080 | Ángela 2560×1600 |
| --- | ---: | ---: |
| Nose 4694 · west · north | 12/26 · 2 px | 14/34 · 1 px |
| Right 4697 · west · east | 1/21 · 11 px | 2/28 · 6 px |
| Left 4698 · east · north | 15/28 · 0 px | 17/37 · 0 px |

Only one or two rows support the right-wheel result. Vary the azimuth and subpixel phase before setting limits. To inspect an omission use `--audit-gear=/absolute/new/directory` on a short input. Each group writes seven P6 previews, starting at `view-1.ppm` in the order above. For launch followed by a compression, compare view 8 with 12 (nose), 13 (left) or 14 (right). Ordinary `--frames` still requires a visible nose strut and stops at west launch under the east side light. Keep these captures outside timed runs.

#### Runway area at first compression

Run the [same gear tests](#moving-gear-contributions). The low side camera also measures each of six parts at ticks 4694, 4697 and 4698, on both approaches with both beams. Project the part into the output and add a one-pixel rim. Reject clipped crops and changes outside the rim. At each subpixel keep the camera hit fixed. Count the part only if the camera sees runway and its removal exposes the light.

[Report](tests/shadows/gear_flight.py) equivalent pixel area at 16², 23², 32² and 41² centres per pixel. Compare each binary device centre to a half-covered reference pixel when all four grids agree. Save changes outside this mask and split votes separately. Require a positive gap control for each tire with ≥4 equivalents on every grid, ≥4 agreed pixels and ≥90% recovery even if all disputed unchanged centres were misses. Other rows retain individual loss, sensitivity, small or unobserved results. An initial 4²/8²/12²/13² screen left 13 disputed pixels for the eastbound nose at 4694 under the east beam on Metal. The denser grids left one.

16 December 2026 · 3.2a · [Input digest](#regression-evidence) `95dce0fb867ed085d14b027aa48da915eefafe44fb71422d206f474c50e6478c`. Both gear tests and 37 strict compiler checks passed per device. Each entry follows the [wheel rows](#visible-wheel-separation) above and gives recovered / agreed, extra and disputed pixel counts.

| Wheel | Uranio 1920×1080 | Ángela 2560×1600 |
| --- | --- | --- |
| Nose | 117/119 · 0 · 0 | 198/205 · 0 · 0 |
| Right | 87/96 · 1 · 0 | 158/165 · 3 · 1 |
| Left | 126/132 · 0 · 1 | 220/232 · 0 · 0 |

**Keep 3.2a open.** Of 72 rows per device, 41 had no sampled contribution. Under the east beam the westbound left tire fell below 90% recovery at 4694 on both devices (42/47 and 70/78). Uranio also fell short for that tire at 4697 (36/42) and the eastbound nose at 4698 (62/69). At 4697 the GPU matched 40/40 centre samples, so inspect primary coverage and partial shadows before changing map bias. Grid agreement cannot exclude missed slivers. These comparisons leave [matched subpixel receivers](../docs/plans/native-shadows/qualification.md#receiver-identity), visible widening and shadowing on the gear itself unqualified.

### Low sun in flight

All shadowed flight modes use the aircraft depth correction below. A [moving wreck at 45°](../docs/plans/native-shadows/stik.md#motion-control-for-1a2) reproduced the same sampling problem first seen at 5°. Each regenerated aircraft map now incurs fragment work even in intact flight. Its cost on target hardware is unmeasured. Off allocates neither a shadow map nor a depth correction pipeline.

Use `flight-low` for the north approach and `flight-low-north` for reciprocal east and west passes. Both enable [runway projection](#runway-projection) and [self-shadow](#stik-self-shadow) under a fixed 5° beam. At height h rotate the orthographic camera away from the beam by atan(k/h), with k = 1.6 m times sin(5°). This keeps projected separation between the aircraft origin and its footprint below 1.6 m throughout the 45 m descent. Centre the 6 m view halfway between those points. At shallow angles expand the runway quad in screen space. Continue to intersect the actual plane for the reference. This camera tracks the shadow for inspection.

- The light and camera share the Z axis. Reconstruct the light row from the fragment centre and physical spans. At 1080p one output row spans 1.6 texels. Interpolated world Z can select either neighbour at exact ties. The [flight check](render/device/stik_check.cpp) uses integer millimetres independently. At westbound tick 4800 the change reduced software Vulkan self-shadow disagreements from 69 to 0 in 18,880 samples.
- At tick 4708 both the M1 and RTX 3060 Ti matched the grid-rounded plane yet missed the continuous-depth limit. [Metal](render/device/metal/lab.metal) and [Vulkan](render/device/vk/plane.frag) interpolate the original light coordinates and depth together. Derive the plane from both screen derivatives and evaluate depth at the actual sample. Keep hardware coverage and use ordinary depth when the projected Jacobian magnitude falls below 0.25 or the adjustment would exceed 1 mm. The runway pass still uses hardware depth.
- On 14 December 2026, eight snapped light texels accounted for 40 of 27,864 disagreements on the intact northbound 1080p view on the RTX 3060 Ti. The correction reduced the count to one, matching the earlier M1 result. The two missed light texels and four depth errors were unchanged. Software Vulkan retained two disagreements. The limit remained 32. This adds fragment work to the aircraft map. The check measures agreement with the continuous reference, without qualifying cost or physical display.
- The [session test](tests/shadows/contact.py) checks both headings, spring loading, a terminal hold, lowered geometry, a strike, redraws, restore and reset. It also exercises direct rendering on the damage trace. This comparison excludes installed scenery and pilot cameras.

On 13 December 2026, software Vulkan and M1 Metal used identical eastbound records at ticks 0, 4650, 4694, 4707 and 4800. Compare [PPM previews](#reading-the-19-submissions) at 1080p. Classify (173,181,186) and (86,90,92) as lit and shadowed runway. Allow 300 silhouette differences and 160 shadow differences on common ground per view, twice the respective grid comparison limits. The five pairs had identical silhouette masks. One common-ground pixel differed at tick 4707. Total differing RGB pixels were 9, 8, 14, 17 and 32. These snapshots do not quantify how often Metal retains hardware depth.

## Receiver cuts

Packet 2.1 uses a second [procedural tape](tests/shadows/fixture.hpp) with SHA-256 `9d26348b68b6391f3079a8c60c0062cadfd8d2a0528778d0ac75110ff53682b6`. CTest writes `section.bin` beside `shelter.bin`. Run `shadow_lab /absolute/path/section.bin section` using the selected backend. The original camera path, roof (2 m), runway (0 m) and hard 1024² map stay fixed. Raise the 4 m wing by 0, 2, 10 and 50 cm during the two crossings.

- At z = 0.125, 1.875, 2.125 and 4.125 m, sample 32 columns starting at x = −1.9375 m with 0.25 m spacing. Seventeen wide submissions yield 2,176 samples. Keep the close and grazing views as separate runway controls.
- The [CPU oracle](tests/shadows/oracle.hpp) intersects the triangles at exact camera pixel centres. It checks the nearest visible ID, geometric height and blockers against analytic rectangle intersections. The GPU compares these analytic answers with the nearest rasterized ID, receiver height within 0.00001 m, linear red and blue, hard visibility and world-map depth. Only the diagnostic green channel changes to carry height. The displayed color remains intact.
- Force receiver evaluation at zero height with `--fault=flat` or cap it at 4 m with `--fault=frozen`. Both must fail on height while retaining the camera geometry. The cuts sample horizontal surfaces away from ties. Slopes, water, real field cuts, cascades and motion budgets require their own checks.

## Cascade fitting

Packet 2.2 starts with a [CPU fitter](render/shadows/core/cascades.hpp) for up to four unjittered perspective or orthographic layers. Supply a rigid camera basis, the actual lens bounds, source direction, finite distance and activity caps, support including the filtering reach and the full swept caster bounds. The result keeps double-precision absolute centres and expanded receiver corners. It reduces layer count if split or overlap endpoints collapse in float. Select by positive axial depth. Pack relative to the current render origin and reject unsafe depth, projection error or border addresses.

The [CPU cases](tests/shadows/cascades.cpp) cover uniform and logarithmic splits, both proposed blends, 5% overlap, half-cell ties, zoom, 257 pan and roll poses, 360 light directions, reflected off-axis views, an upstream caster and large-origin rejection. These tests use corner samples and a scalar float evaluation.

`CascadeTracker::prepare` keeps one scale history per view and light. The presentation owner supplies a strictly increasing sequence across pauses and cuts. Reject late or duplicate requests before changing history and compare the returned frame with the current frame again at submission. Coverage grows immediately. A smaller fit must remain smaller for the caller's delay in accepted presentation seconds. Paused calls cannot advance that clock. A cut, light or basis replacement, origin shift, lens mode, support or layer count change discards prior scales. The tracker recomputes current centres, corners, depth and upload rows. A failed layer leaves the previous history intact. Never reuse a depth map because its pitch survived.

The CPU sweep uses a 250 ms test delay and sample rates of 30, 60, 120 and 144 Hz. It moves the camera and light during an off-axis zoom, checks overlap corners and rejects a bad upload and an unexplained clock rewind. The first device control uses a fixed orthographic lens and the stateless fitter. Pilot lenses, filter addresses, world cutoff and the complete [Q02/Q05/Q15 matrix](../docs/plans/native-shadows/qualification.md) remain open.

Run `shadow_lab /absolute/path/section.bin cascade` on Vulkan or Metal. The 1024² near and 512² far maps each draw all active blockers. Both use the shared fit for snapped XY centres and pitch, a 2 m diagnostic margin and the same conservative ±64 m depth span. The camera looks down from 16 m and pans in 6.25 cm steps before the final 5° control. The split moves across the roof in 7.5 cm steps. The 30 cm overlap produces far weights of 0, 0.15625, 0.5, 0.84375 and 1. Compare hard visibility in each map before interpolating visibility. The diagnostic build samples both layers, including outside the overlap.

The 18 ordinary submissions use 128 cross-section pixels each. The low-sun submission adds two runway samples. Read the near depth and visibility as usual. Green now records far depth and blue records far weight. Red retains the linear result. The CPU checks each depth against the projected geometry and each weight against the axial split. `--fault=layer` substitutes the near depth at the far comparison. `--fault=overlap` replaces the smooth transition with a step. Require the corresponding far-depth and weight failures.

### Perspective zoom

Run `ctest --test-dir <build> -R 'shadow_zoom|_cascade_' --output-on-failure`. The [CPU check](tests/shadows/zoom.cpp) casts independent triangle rays through the camera and both addressed light texels. On a device, `shadow_lab /absolute/path/section.bin cascade-zoom` alternates two camera rolls 180° apart over all 16 section poses. Each view has its own trackers at 100 ms intervals with 250 ms shrink delay. The [sweep](render/device/zoom_check.hpp) pans, changes the horizontal half-angle tangent from 0.735 to 0.56 to 0.76 and moves the far plane between 22.75 and 24.75 m. The near plane stays at 10 m. The rolls use split parameters 0.5 and 0.75 respectively. Both maps share a symmetric depth span fitted to both expanded slices and the active casters.

For these horizontal rectangles the [shared shader](render/device/zoom.inc) intersects the pixel ray with the visible plane. It snaps caster U to 1/256 texel and adjusts depth along that plane before interpolation. This avoids a neighbouring tap from rounded camera vertices and a depth error from moving an edge while keeping its old depth. Vulkan requires at least eight raster subpixel bits. Metal tests the same grid assumption. This control changes the zoom fixture only. Arbitrary triangles and edge ties need separate qualification.

Check 128 samples per image, including the roof shadow edge and an elevated wing. Require exact surface and submission IDs, normalized depth error below 0.000002 on each map, exact binary decisions and errors below 0.00001 on intermediate weights, visibility and linear red. Both rolls must include blends of opposing visibility decisions. Inject radial depth, a step transition, omitted blending, stale overlap and a stale far grid separately. Halving the far span must fail the expanded corner check before submission.

**16 December 2026 · VQ-04b-S03 / 2.2.** The [input digest](#regression-evidence) `78a2e58ab047ca01dcc9f81131b439c4d8f729245cd6762047d771352db17173` passed 168/168 on Uranio (RTX 3060 Ti, Vulkan synchronization validation at 1920×1080), 163/163 on Ángela (M1, Metal API validation at 2560×1600) and 61/61 CPU cases on DEVIL (Windows). With stricter visibility and weight checks at `badb8b66523ebf51b7b0f5ad17fdde76d1c120a869ac1035f2ee3b0a0f502b6f`, both devices passed 17/17 focused cases. Ángel passed both CPU grids under ASan and UBSan. Each device checked 4,096 samples with a 34–80 m beam span. The two rolls mixed opposing visibility decisions at 150 and 66 pixels on Vulkan and 111 and 164 on Metal. These counts depend on the probe grid.

## Sector culling

Packet 2.3 uses [light-space sector admission](render/shadows/core/sectors.hpp). Supply the current swept world box and surviving triangle count for each sector. An empty range stays empty. Missing or invalid bounds and unknown filter reach keep the full range. The optional depth test needs a bound for the maximum positive correction. Omit it to keep every overlapping depth. [The implementation](render/shadows/core/sectors.cpp) rounds box projections outward and accounts for basis error over long rays. For a fitted layer, `receiverCrop` uses all eight expanded corners, pitch and the same support as fitting. Include the furthest reachable tap centre in each axis, at least 0.5 texels for a hard fetch or 1 for a linear pair.

Run `shadow_lab /absolute/path/shelter.bin sectors` on either device. The [paired test](render/device/sector_check.hpp) uses a 4 m runway view. Each of 16 poses has a full draw followed by a filtered list with identical camera, projection, caster order and depth range. Two added sectors exercise the [hard-fetch counterexample](../docs/plans/native-shadows/math.md#caster-admission-and-the-aircraft-inset) and a blocker at y = 17 m behind the camera. The last pixel centre reaches ±0.01 pitches, while the blocker strip covers 0.4–0.6 pitches in the corresponding direction. Both signs run at 45° and 5°. A cut clears both sectors before reset.

The hard map uses 32 m across 1,024 texels and 1,024 m along the beam. The test allows 2 mm for conversion and grid error beyond half a texel. Its positive depth allowance includes the horizontal plane slope over that footprint plus 4 mm. These margins belong to this bounded fixture. At each receiver pixel compare the actual addressed depth and visibility exactly. Check the stamped surface and all three linear channels on both draws. Unaddressed map texels can differ. The two fault options `--fault=tap` and `--fault=behind` each lose a different blocker and must fail the comparison.

[CPU cases](tests/shadows/sectors.cpp) include empty, invalid and unknown bounds, hard and paired support, grazing depth, long rays, reflected cameras and 46,080 corner cases across four overlap-expanded layers. Green and Club geometry, filter variants on device, performance and live field changes remain open.

## Airborne Stik stream

A separate [ONE-4d session](../research/one-engine/stik/README.md) sends accepted poses over a pipe. Build its `$work/stream` and one device host in the same shell. For the optional connected CTest add `-DSHADOW_FLIGHT_STREAM="$work/stream"` at configure time. The renderer build has no kernel dependency. The following commands run the Linux diagnostic and the corresponding offscreen Metal diagnostic on their respective machines.

```bash
"$work/stream" --live-view | "$work/vk/render/device/vk/shadow_lab" native/assets/stik.asset flight
"$work/stream" --live-view | "$work/metal/render/device/metal/shadow_lab" native/assets/stik.asset flight
```

Use [clocked terminal input](../research/one-engine/stik/README.md#clocked-terminal-input). For example, send `1 step 0 0 0 0.3`, then `2 pause`, `3 save`, `4 reset` and `5 restore` on separate lines. Send EOF to finish. For a deterministic command sequence use `--view` on the producer. The Metal host also accepts `--window` with an available desktop. Both hosts accept `--frames=/absolute/fresh/directory` instead of a window option to retain diagnostic frames.

The [reader](presentation/stik_stream.cpp) admits the fixed STIKA1 clear-air profile. Each record supplies input ID, run, branch, operation, tick, kind, NED position, body quaternion, actual servo angles, effective throttle, steering, instantaneous propeller phase and model CG. Wheel speeds start and remain zero in this installation above the ground-effect boundary. The reader transforms vertices about the CG, tracks the aircraft horizontally over a flat receiver and rejects heights above 80 m. The aircraft remains at its accepted altitude. The two-metre caster map looks along a 45° light. An orthographic camera with horizontal-to-vertical slope 0.96 fits both the aircraft and the ground projection at altitude. An initial near-vertical test hid the nose wire. A view without observable strut depth still fails the diagnostic.

A single frame slot is reused after GPU completion. Each successful readback prints `verified` with the submission, input, run, branch, operation and tick. The producer can drop complete intermediate records under backpressure and retains a pending final pose. Refusals generate no new frame. The consumer checks monotonic identities and permits complete snapshots across gaps for this single installation. There is no persistent incident journal. Rendering and readback can lag the flight. CPU readback checks correctness after submission and never supplies the displayed pixels.

On 13 December 2026 the [connected test](tests/shadows/flight.py) drove separate clocked producer and viewer processes with scripted commands. It verified initialization, a step, reset, paused restore and another step, with no publication for either held refusal. Linux x86-64 Vulkan lavapipe at 1920×1080 passed 69 tests. The CPU build passed 40 under ASan/UBSan. Apple M1 Metal with API validation passed 68 tests at each of 1920×1080 and 2560×1600 offscreen. Linux also checked 17 sampled command endpoints through tick 960. These are diagnostic views. Pilot-controlled device input, sustained delivery, production camera and full flight ownership remain open under [packet 1a](../docs/plans/native-shadows/implementation.md#admission-of-a-live-producer).

The extended trace starts with a refused restore, then exercises two refused steps, a reset, two restores to the same tick and four paused redraws. Each STIKR1 reference must name the current renderable run, branch, operation and tick and carry a newer request ID. The host keeps the previous vertex upload and issues a new stamped draw. The check requires identical raster diagnostics for repeats and distinct presentation IDs. No physical tick is charged for redraw.

### Direct presentation

For a visible flight on either platform, install the [relocatable diagnostic](#relocatable-diagnostic) and use the window directly.

```bash
"$work/lab/bin/stik_stream" --soft --live-view | \
  "$work/lab/bin/shadow_lab" "$work/lab/share/openrc/stik.asset" flight --present
```

Both `flight` and `flight-north` accept `--present`. Keep the camera depth, D32F light map and one display color target. The [Vulkan shader](render/device/vk/stik.frag) compiles without diagnostic outputs. The [Metal shader](render/device/metal/lab.metal) returns the display result of the shared shading function. Both hosts omit the two extra color attachments, readback buffer, image copies and CPU comparison. Each completed frame reports `rendered` with the input and operation. Only the [Metal window](#window-feedback) also reports `presented`. Both hosts accept `--color-only` for offscreen flight without color readback. Vulkan uses a private 1920×1080 BGRA8 UNORM target with no window, surface or swapchain. Use the ordinary viewer for `verified` pixel results and frame captures.

The direct path keeps one completed depth set. Each new flying pose writes five caster ranges per map. A [held pose](#live-moving-recovery) can reuse depth only when its camera and light match. Materials, targets and device stay fixed. A new operation, including a same-tick strike or restore, rewrites all maps. A redraw still submits the eye draws and gets a new ID. `depth_source` names the last completed writer. The checked path always recomputes depth.

On Linux with `xvfb-run`, [window_pair.py](tests/shadows/window_pair.py) compares two independent virtual displays outside the viewer. It holds each pose and hashes the 1920×1080 XWD pixel payload. All twelve pairs matched on lavapipe, including distinct intact and broken frames at tick 4708, holds and reset. This test cannot measure display timing. On M1 the installed direct viewers delivered ten presentation callbacks each at 1920×1080 and 2560×1600 on the scaled desktop with Metal API validation. These hosts still wait for each submission. No sustained rate or pixel comparison on Metal follows from those callbacks.

On Vulkan and Metal, flight options `--audit` and `--audit-direct` copy the checked or direct offscreen BGRA8 target into a test buffer and report its SHA-256. The direct audit reports its byte count. Both audit paths process every input, even on a [held command](#held-command-backlog). Keep color copies out of the live and timed paths.

For Metal, check the fifteen samples through terminal withdrawal and recovery, then two successive redraw references after reset. Compare the entire output separately for `flight`, `flight-contact` and `flight-low`. Keep the zero-readback check on `--color-only` and the window path.

On 13 December 2026, all 36 Linux Vulkan pairs and 42 Metal pairs per output matched with the retained depth. The installed 2560×1600 M1 viewer also delivered 145 moving callbacks and a separate held redraw with overlap. Estimated endpoint age was 36.95 ms at p95 during motion. Zero repeated caster draws on pause makes no claim about moving performance.

### Paused camera and sun

In the [keyboard window](#keyboard-flight-window), press Escape during flight or after a retained crash. Use the number row while paused. The [producer](../research/one-engine/stik/README.md#paused-view-requests) accepts the same choices over its command pipe.

| Key | Request | Effect on this submission |
| --- | --- | --- |
| 1 | `redraw` | Launch settings |
| 2 | `redraw wide` | Increase the orthographic width by 25% |
| 3 | `redraw high` | Set the sun to 60° and refit the tracking camera |
| 4 | `redraw wide-high` | Combine the 60° view and wider framing |

[FlightPipe](render/device/flight_pipe.hpp) resolves the view after the pose, ownership and map scale. The 60° setting preserves the launch azimuth. Each change keeps the mesh and invalidates the depth set, including camera-dependent runway projection. Repeating the same view can reuse completed depth. Off performs no shadow draws. Modified receipts include `view_edit`. Resume returns to the launch settings.

Run `ctest --test-dir "$build" -R 'view_edit|shadow_vk_pilot' --no-tests=error --output-on-failure`. The [replay and image test](tests/shadows/view_edit.py) also drops the entire crash sequence before the first edited wreck redraw. The [Linux window test](tests/shadows/pilot.py) checks four distinct server images and the exact return to the original one. See [scope and evidence](../docs/plans/native-shadows/work-packages.md#regression-coverage-for-03).

### Keyboard flight window

Use the [relocated lab](#relocatable-diagnostic) on Linux Vulkan or macOS Metal with a desktop session. Set `prefix` to its absolute path. The viewer launches one stock Stik flight owner and starts at the initial pose. The ordinary application is unchanged.

```bash
bin="$prefix/bin"
"$bin/shadow_lab" "$prefix/share/openrc/stik.asset" flight-low-north --pilot-east="$bin/stik_stream"
```

Select `--pilot-west` for the reciprocal [Club final](../research/one-engine/stik/README.md#club-crosswind-finals) or `--pilot` for calm soft contact. Use `flight-off-north` to inspect the same camera without shadow work. The window drives the direct path. Metal waits for a verified presentation before accepting another pose. Vulkan waits for the first queued presentation and completed GPU work before arming the keyboard. It has no display timestamp.

Append `-impact` to keep the [first wreck pose](#first-impact-transfer) or `-breakup` to [enable delayed releases](#classified-wreck-transfer). Append `-trace` last for [ordered command, incident and timing records](../research/one-engine/stik/README.md#ordered-incident-history) at shutdown. For recovery during flight, supply `--journal=` with a fresh absolute file path. Add `-trace` explicitly to get both. With tracing enabled, save both output streams separately in files or drain them throughout shutdown. A blocked trace can prevent a clean exit. The Windows launcher suppresses telemetry on inherited stdout pipes to avoid blocking the event loop.

```bash
run=$(mktemp -d)
shasum -a 256 "$bin/stik_stream" > "$run/producer.sha256"
"$bin/shadow_lab" "$prefix/share/openrc/stik.asset" flight-contact-mesh \
  --pilot-east-articulated-trace="$bin/stik_stream" --journal="$run/flight" \
  >"$run/viewer.log" 2>"$run/owner.log"
```

A recorded Club launch holds 65,536 decisions (about 273 active seconds at 240 Hz). Other launches hold 8,192 (about 34 seconds). Extra commands, visual updates and resets consume the same budget. All profiles retain 256 checkpoint or removal rows including launch. Overflow leaves only a prefix and fails at exit. With the journal alone a successful flight writes no routine producer diagnostics. Use the trace for timing and both history footers.

Preserve the producer and its digest independently before launch. [Recovery](../research/one-engine/stik/README.md#recover-an-interrupted-recording) checks the recorded producer identity and source history up to the last complete seal. The file excludes key dispatch times, renderer receipts and display feedback. The [launcher test](tests/shadows/pilot_recording.py) compares the actual pipe records through impact and reset with regenerated output and rejects an existing journal.

Press P to start or resume with a fresh key set. Left/Right control roll, Up/Down pitch, A/D yaw and S/W throttle. Escape or losing focus pauses flight and clears the pressed set. Moving the title bar on Metal also pauses. The viewer brings an out-of-bounds window back onto the same screen. Release held keys before resuming. R resets to the initial pose and waits for P. After a terminal incident use R. Q exits. Use the [keyboard contract](../research/one-engine/stik/README.md#keyboard-input) for rates, centering and expiry.

With `-articulated`, press Escape during flight, then **5** to save the paused aircraft or moving wreck. Press **6** while paused or after R to return to that checkpoint. Press P to resume. Saving replaces the previous checkpoint for this session. Earlier transfer modes reset wheel and propeller phase on restore, so these keys are disabled there. A checkpoint is separate from the journal on disk.

Join `pilot_input` to `input` in the rendered receipt, then the same submission to Metal presentation feedback. Commands can be superseded before display. A stale input channel ends the run. Discard logs marked `incomplete pilot telemetry`. The [isolated X11 test](tests/shadows/pilot.py) drives press, release, focus loss, resume, reset and exit after installation. A separate interrupted run checks the previously sealed flight prefix.

16 December 2026 · VQ-04b-S11 · [Input digest](#regression-evidence) `21b032553f1d9befde31bd7f676df9b93d1a242cc4dbf6b542f573fe2f4a296b`. On Uranio the installed Vulkan test passed twice at 1080p. Its articulated session sends 24 commands, compares Xvfb images before reset and after restore, checks both depth passes on restore and verifies reuse during a hold. After resume the wreck moves at a fixed solver tick. Restoring a later intact flight advances the solver on resume. The Xvfb samples establish stable virtual images only. Separate controls cover blocked telemetry, [idle event pumping](tests/shadows/pipe_pump.py) and startup failure. The [channel test](tests/shadows/pilot_channel.py) checks expiry while poses are blocked. These automated checks leave physical controls, pilot assessment and display latency open.

A pending frame that takes 350 ms without completing the display check pauses the pilot, even if the window continues to service events. Each retry belongs to the original frame. Once the picture returns, press P to resume. The [stall test](tests/shadows/pilot_hold.cpp) checks that a real producer stops sampling the held keys, rejects early starts and waits for a new key after recovery.

#### Keyboard checkpoint replay

On Linux run `ctest --test-dir "$build" -V -R '^shadow_vk_pilot$'`. After the 24-command run, [recover](tests/shadows/recover_journal.py) the sealed publications and verify the full history against the producer report. [Select ten settled or advancing endpoints](tests/shadows/pilot.py) by request, run, branch, operation, tick and wreck frame. Include the first rendered motion after each resume. Replay them with runway projection and Off in separate Xvfb displays on the same adapter. Require the Hard images of the reset, saved wreck and saved aircraft to reproduce their live keyboard snapshots. Check depth reuse, motion and resets in each arm. Off must issue zero caster draws and change the color in all ten pairs.

16 December 2026 · 1a.1–1a.3 · [Input digest](#regression-evidence) `adabe207d6f8ba8c88d40bfef8fd108e6c4a06f8ccfacd0be6108256021aaeb3`. Three installed Vulkan runs on Uranio passed at 1920×1080. Each included a separate interrupted flight. The [Metal moving session](#articulated-runway-recovery) uses scripted input. Physical keyboard timing, panel response and replay of interrupted display history remain open.

#### Club from the ground

The [Club launch](../research/one-engine/stik/README.md#calm-club-launch) starts in calm air at idle. Use the installed `bin` and `prefix` above. Choose `flight-off-station-aa-north` before launch for the same camera with shadows disabled.

```sh
run=$(mktemp -d)
"$bin/shadow_lab" "$prefix/share/openrc/stik.asset" flight-station-aa-north \
  --pilot-club-articulated-trace="$bin/stik_stream" --journal="$run/flight" \
  >"$run/viewer.log" 2>"$run/owner.log"
```

Press P to start, W to increase throttle and S to reduce it. Escape pauses. Use 5 to save while paused, R to reset, 6 to restore and P to resume. Quit with Q to finish the trace. Stay within the diagnostic view, at most 80 m altitude and at least four scaled model units from the camera. The [station](#club-pilot-station) has additional view limits.

The [panel runner](tests/shadows/pilot_panel.py) accepts `--metal-club "$prefix" "$run/panel"` on an available, unobstructed Mac display. It opens the window, records window key events, calibrates clocks and checks the journal against confirmed presentations. Hold a flight key until its response and release it. Automatic pauses are separate. A software event alone cannot establish physical input, a visible control change or pilot acceptance.

For automated checks use the [local trajectory and frames](../research/one-engine/stik/README.md#calm-club-launch) with the exact producer under test. Run [club_flight.py](tests/shadows/club_flight.py) outside performance work. Use `device=vk` on Linux or `device=metal` on macOS.

```sh
test=native/tests/shadows/club_flight.py
viewer="$build/render/device/$device/shadow_lab"
python3 -B "$test" "$viewer" native/assets/stik.asset "$work/club.frames" "$device" \
  "$build/stik_stream" "$work/club.bin"
# Linux Xvfb only. Use separate new directories for hard and off.
python3 -B "$test" --clocked "$viewer" native/assets/stik.asset "$work/club.frames" \
  "$build/stik_stream" "$work/club.bin" "$work/live-hard" hard
```

16 December 2026 · 1a · [Input digest](#regression-evidence) `77971b9bccb806ef35fb7087c268733ecd7897ee91f2b395c0003a60bad37682`. Godot 4.8.beta2.cafc17a19 with the native kernel on Uranio produced tape SHA-256 `d648e1df93dd034cbb99529d4dc2a1b37a8f4f96051ecd513ea3e040eecfdfa8`. One 39,629-step circuit lasted 165.12 simulated seconds. The nose unloaded at 1337 and the mains at 1368 and 1381. Both mains compressed at 32640 and the nose at 32664. The smallest runway margin was **0.420 m** at the last supported endpoint. This is a narrow stop in calm air. The circuit starts with the takeoff roll. It does not include a separate taxi manoeuvre.

Uranio matched the 57 values at every accepted tick. On Ángela the maximum CG difference against that Linux reference was 8.36 × 10⁻¹¹ m or less. Wheel support changed on the same ticks. Both local restores repeated exactly. The [paired test](tests/shadows/club_flight.py) regenerated 42,347 publications including a separate dive into the ground at tick 2663 after reset. It compares the stopped aircraft, the moving wreck held at visual age 42 and the next age after restoration.

| Offscreen target | Circuit pairs changed by Hard | Recovery pairs changed by Hard |
| --- | --- | --- |
| Ángela M1 Metal · 2560×1600 | 420/420 | 15/15 |
| Uranio RTX 3060 Ti Vulkan · 1920×1080 | 418/420 | 15/15 |

Sample every 120 ticks and within eight ticks of each wheel transition. At 11520 and 11640 on Vulkan the images matched. The checked renderer reported zero visible runway shadow pixels and no reliable sun-facing self-shadow sample. Treat those poses as unobserved. A changed image alone cannot prove which part cast a shadow or whether its edge is correct.

**Clocked control.** Uranio's first Xvfb run sent a separate request per tick through the default 65,536-byte pipe. The viewer missed the stop and wreck. Four redraws were refused and the largest gap was 2,138 publications. With the [Linux queue guard](../research/one-engine/stik/README.md#calm-club-launch) the same Hard run queued 3,056 of 42,370 publications and the largest gap was 60. It retained the stop, impact, the paused redraws, restores and resumed wreck motion. Off queued 3,236 and skipped at most 61 in succession. Both reports retained the same 43,820 decisions and byte-identical command, state and incident records. Journal batch boundaries varied with scheduling. The scripted control allows 96 pause slots between actions. The [stalled reader test](tests/shadows/replay_test.py) also requires immediate pause then redraw, ordered output at EOF and failure on a closed reader. These are virtual window submissions. Neither count is an FPS or physical latency measurement.

**Separate taxi control.** On each host send one [keyboard mask](../research/one-engine/stik/README.md#keyboard-input) per step from tick 1 in `--club --keyboard --view`. Repeat W for 86 ticks, release for 310, A for 36, release for 50, D for 36, S for 86 and release for 6,000. The numbered LF commands have SHA-256 `fbf3c87f8c5e5fab2a3a7e6ad5023dab3c502edaa8364462c2e06e59b629de0f`. The horizontal path measured 15.25 m, peaking at 1.98 m/s. All wheels stayed loaded. Horizontal speed stayed below 0.001 m/s in the final second. The two hosts differed by less than 4 × 10⁻¹⁵ m in CG position.

For the taxi comparison replay the masks with articulated transfer. Pause and save at tick 6604, redraw, reset, restore, redraw, resume, send one released step and reset. Draw ticks 0, 86, 396, 432, 482, 518, 604, 960, 1440, 1920, 2400, 3600, 4800, 6000 and 6604 plus the six later publications. Hard and Off differed in all 21 pairs on each device. Within each mode the restored image matched the stopped aircraft and both resets matched launch.

**Installed keyboard control.** On Uranio, `python3 -B native/tests/shadows/pilot.py "$(command -v cmake)" "$build" Release "$(command -v xdotool)" --long-club` holds idle past the former 8,192-decision limit. Xvfb injected throttle, pause, save, redraw, reset and restore. The held window pixels returned exactly. The journal replayed 8,542 publications with 622 viewer receipts. Keep the producer trace separate from the live viewer pipe to avoid muting telemetry during the final drain. Physical input and the full Metal display run remain open.

#### Pilot timeline

The [rehearsal](tests/shadows/pilot_panel.py) drives the keyboard handler directly with 24 commands. It uses a single installed `stik_stream`, articulated impact and the mesh floor. Run it on Linux with `python3 -B native/tests/shadows/pilot_panel.py "$prefix"` for an isolated Xvfb window. On a reserved Mac with an unlocked desktop use `python3 -B native/tests/shadows/pilot_panel.py --metal-window "$prefix" "$run/rehearsal"`. The latter opens a visible window and requires a fresh output directory. It keeps the journal, window report and clock brackets.

The [timeline check](tests/shadows/pilot_timeline.py) regenerates the publications from the sealed journal. Join each reported submission to a later entry in this ordered history by request, run, branch, operation, tick, wreck age and view edit. Some poses can be superseded. Require the first and final publications. Check dispatch against the producer's [clock](../research/one-engine/stik/README.md#accepted-endpoint-clock). `ready_ns` follows pose decoding and precedes GPU recording. `receipt_ns` belongs to the viewer. Only Metal can add a drawable time. Require an ordered presentation for every stamp after clock calibration. Dispatch starts at the software command and excludes keyboard hardware latency.

16 December 2026 · 1a.1–1a.3 · [Input digest](#regression-evidence) `f3f7a49cfa180d5289eb307a29a46f40f5b03f610a486f3232ecbe490cfb78bc`. On Uranio the installed test rejected five altered timelines and compared held and restored keyboard images. The scripted Vulkan window exposed a long queue of wreck draws before request 6, the first wide redraw after pausing. Preserve the [backlog comparison](#held-command-backlog) separately from panel delivery. Physical input and final pilot acceptance remain open.

**16 December 2026 · Ángela M1 · `58907ff07`.** The installed [station rehearsal](tests/shadows/pilot_panel.py) with `--metal-station-aa` ran with Metal API validation, Hard, north station and the east final. The window measured 1280×800 points at 2× on a 2880×1800 display. Drawable and internal image were 2560×1600. The 24 scripted commands produced 502 ordered history rows including 441 publications. All 60 submitted draws received ordered presentation callbacks. Publications may be superseded. This count measures delivery, not FPS.

The hull struck at tick 355. The wreck appeared at 357. Draw 46 restored the moving wreck held at visual frame 41, draw 47 reused depth and draw 48 resumed at 42. Request 21 restored intact tick 10, request 23 advanced beyond it and request 24 reset. No drawable was discarded, so this run cannot verify retries. The scripted dispatch excludes physical keyboard latency. See the [physical trial and discard controls](#restoring-the-metal-window) separately.

[Input digest](#regression-evidence) `be80be556e949dab050c0adbeb906ac0cb3404c71ee443badf0b0a1608aaa4cc`. Retained `window.log` SHA-256 `8041057bae8dfa92ff254272a2a4c9aad58862157699ba89babeb037c27de622`.

### Restoring the Metal window

The keyboard window and `--resume-window` drain drawable and command references before waiting for display feedback. A held layer can otherwise withhold the callback for a discarded drawable. A callback with time zero retires that drawable as `unpresented` and retries the eye pass up to six times. The frozen stamp, camera, mesh and depth sources remain unchanged. Only a new drawable with a strictly increasing positive time confirms presentation. An expired callback, identity mismatch or exhausted retry budget fails. The strict `--window`, `--present` and `--overlap` comparisons still reject any discarded flight frame.

On an unlocked desktop run the [idle test](tests/shadows/window_resume.py). It holds for six seconds before a step and again after a redraw before reset. A run without a discard covers only the normal path.

```bash
python3 -B native/tests/shadows/window_resume.py "$bin/stik_stream" "$bin/shadow_lab" "$prefix/share/openrc/stik.asset"
```

For the [seven-frame incident comparison](tests/shadows/incident_session.py) on the same unlocked desktop, use the installed binaries. Keep the window visible. Require an increasing presentation time per submission, including the terminal withdrawal and both recovery operations. Discarded attempts receive no display credit.

```bash
python3 -B native/tests/shadows/incident_session.py "$bin/stik_stream" "$bin/shadow_lab" \
  "$prefix/share/openrc/stik.asset" metal --resume-window
```

On 15 December 2026 the installed `9d1f1d4ec` lab on Ángela (M1, macOS 27.0.1, Metal API validation) reported 2880×1800 screen backing, a 2560×1600 drawable and 2560×1600 internal rendering. The scripted dive confirmed all seven submissions in order. Input 6 reached tick 415 intact on drawable 6 and withdrawal at tick 419 on drawable 7. Restore, redraw and reset reached drawables 8–10. Two attempts for submission 3 were discarded. The idle check confirmed all five submissions after two six-second holds, with two discarded attempts before each recovery. Each window also discarded one startup clear. This verifies presentation callbacks on the scaled desktop. It leaves physical-key latency, visible wreck geometry and sustained delivery open.

On 14 December 2026 the M1 idle check observed four discarded drawables and five confirmed poses per window at 1920×1080 and 2560×1600. Both holds recovered the original stamp, with two discards before the step and two before reset.

The physical keyboard trial used a second M1, a 1920×1080 drawable and a 2880×1800 scaled desktop. Of 34 commands, two resume commands had no pose of their own. All 32 other IDs reached confirmed frames. Input 3 (Up) reached operation 570 at tick 569, submission 50 and drawable 54. After reset, strike tick 1153 reached submission 270. Gear failure at tick 1160 withdrew the aircraft on submission 273. Reset input 34 reached submission 274 and drawable 280. Five discarded attempts received no display credit. These 274 ordered observations are a partial trace. Moving the view 32 points beyond the left screen edge ended that run. A separate instrumented window reproduced that position after the correction, paused, reset, resumed and exited with 35 confirmed submissions. The physical run predates that correction and the 350 ms pause guard. No physical latency or full-screen result follows.

### Flight with shadows off

Select `flight-off` or `flight-off-north` at launch. These use the same camera, directional light, depth test, clipping, materials and ambient contribution as `flight` or `flight-north`. The two fragment variants have no shadow textures. The camera still needs its own depth attachment. Off skips shadow maps, depth pipelines for casters, map fitting, rest and blend bounds, caster draws and shadow readback. Expect `shadow_maps=0`, `shadow_bytes=0` and, on the direct path, `depth_source=0` even on a redraw.

The [comparison](tests/shadows/flight_off.py) checks the accepted IDs and aircraft pixel counts with both settings, including both Club headings. Checked Off compares the visible geometry and lighting against the CPU camera projection and requires fully lit runway pixels. [Window pairs](tests/shadows/window_pair.py) exercise the direct output through damage, terminal withdrawal and recovery. This setting is fixed for the lab process. Persistent preferences, a live change and rollback remain open under [5.2](../docs/plans/native-shadows/work-packages.md).

### Overlapping Metal feedback

On a visible M1 desktop run the [window motion check](tests/shadows/window_motion.py) once per option. Keep the window unobstructed.

```bash
python3 -B native/tests/shadows/window_motion.py "$work/lab" --present
python3 -B native/tests/shadows/window_motion.py "$work/lab" --overlap
```

With `--overlap`, prepare and draw the next flight pose while waiting for one prior display callback. Keep one GPU command buffer in flight. Wait for completion before reusing geometry or depth. Poll previous feedback before submitting, while waiting for the GPU and on idle input. Retire callbacks in submission order, including the last at EOF. A failure can leave one subsequent draw already queued. Abort on a three-second GPU wait or on missing or late feedback. Compare callback arrival on the monotonic clock against the deadline set before requesting presentation. Use Metal's display timestamp separately to check actual order.

The [test](tests/shadows/display.cpp) injects late and absent callbacks. The manual check waits for the initial display, sends a held command for 2.4 s, pauses, requests a redraw, waits for its display and resets. Require all accepted ticks accounted for by drawn or combined steps, and one observed presentation per render ID. The peak number of rendered frames awaiting confirmation must reach one in serial and two with overlap.

On 13 December 2026 two earlier starts exhausted three immediate clears. After pacing the clears, the installed builds yielded the following short runs with API validation on the [scaled M1 desktop](#window-feedback). Only command 1 contributes to these counts. Elapsed time runs from its first to its last displayed pose.

| Window pixels | Feedback | Ticks | Moving frames | Elapsed s | Largest interval ms |
| --- | --- | ---: | ---: | ---: | ---: |
| 1920×1080 | Serial | 578 | 73 | 2.417 | 50.001 |
| 1920×1080 | Overlap | 578 | 144 | 2.400 | 33.334 |
| 2560×1600 | Serial | 579 | 74 | 2.433 | 33.334 |
| 2560×1600 | Overlap | 578 | 145 | 2.400 | 16.667 |

These are independent clocked runs with scripted input. The [live delivery gate](../docs/plans/native-shadows/qualification.md#contact-and-display-acceptance) still requires a confirmed display rate, synchronized endpoint and input times, sustained trials and actual pilot response.

### Flight timing

The [motion check](#overlapping-metal-feedback) requires the [timed producer](../research/one-engine/stik/README.md#accepted-endpoint-clock). Preserve both logs in the test output. The [clock comparison](tests/shadows/window_clock.py) joins every displayed pose to run, branch, operation and tick. Account for all intermediate steps. A redraw inherits the original sample time. A reset must point to a new run.

Bracket Core Animation time with POSIX monotonic samples before and after the run, after initialization and redraw, and every 300 ms during motion. Take the tightest of nine pairs each time. Allow one reported clock resolution or 1 µs on each side, whichever is larger. Reject observed offset spread above 100 µs. Estimate age using the largest observed offset and the start of the step that produced the endpoint. This includes time spent accepting the step. The observed spread cannot rule out drift between samples. The [portable check](tests/shadows/motion_test.py) uses actual source stamps and synthetic display times, including a held redraw and corrupted records.

On 13 December 2026 the installed M1 builds gave these estimates on the scaled desktop with Metal validation. Each arm had one scripted step command. Write delay runs from the test's pipe write to the first presentation carrying its ID. Report the nearest-rank p95 and maximum age across moving poses. Keep the single held redraw separate.

| Output | Schedule | Moving samples | Spread µs | Age p95 ms | Maximum ms | Redraw ms | Write delay ms |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1920×1080 | Serial | 74 | 30.0 | 34.95 | 58.77 | 92.10 | 32.71 |
| 1920×1080 | Overlap | 145 | 28.0 | 37.16 | 49.49 | 52.66 | 41.12 |
| 2560×1600 | Serial | 73 | 29.6 | 37.03 | 64.97 | 98.30 | 32.49 |
| 2560×1600 | Overlap | 145 | 26.9 | 34.31 | 50.13 | 49.79 | 41.65 |

All four estimates exceeded 33.33 ms at p95. A passing trace verifies timing identities only. These short runs leave the two-refresh target at 60 Hz, continuous clock uncertainty, visible control response and physical input latency unqualified.

A follow-up M1 trial based on `8b80b58f9` delayed reads relative to the previous presentation. Across 2.4 s of movement, a fixed 4.17 ms deadline yielded 114 and 109 samples at 1080p and 2560×1600, with estimated p95 ages of 47.73 and 49.42 ms. Waiting for another burst up to that deadline, rounded up to whole milliseconds, gave 145 and 135 samples at 31.87 and 49.43 ms. Rounding down gave 145 and 144 at 33.04 and 34.81 ms. Discarded both delays. The viewer continues to consume available input immediately.

### Held command backlog

On POSIX and Windows byte pipes, direct viewers can combine up to 128 complete steps already in a 64 KiB input buffer. Consecutive steps must have the same profile, run, branch and pilot request. Tick and operation must both advance by one. Validate each superseded pose against the installation before skipping vertex evaluation. Build only the last pose in the group. Keep changes of ownership, the first recovered damage roster, reset, restore, terminal holds, redraws and changes of input separate. Never wait for a partial next line. Checked and capture modes still process every delivered pose.

For a moving wreck, `coalesced_visual` counts superseded ages in groups of at most 16. Keep the first motion, both sides of each release and every control change. Require the complete next packet in memory with identical bytes except for the next age. Integrate both contact ticks per age until rest. A gap already in the source can exceed the group limit. The limit bounds added work per group, without guaranteeing a wall-clock deadline.

16 December 2026 · 1a · [Input digest](#regression-evidence) `c32065fb184ae6d3e35d9c7eaa4a3b800904896b679a7edcfbf689b1d355a98b`. On Uranio and Ángela the [rigid C4 replay](tests/shadows/aftermath.py) crossed nine roster changes including first impact and restore. For each support policy, grouped Hard skipped 961 intermediate draws and matched the ungrouped Off reader at every retained age through eight seconds and reset. Compare the full body state, ownership, contact history, geometry and view map. Prepared boxes reached rest. With mesh support, gear group 7 still turned at 4.66 rad/s at cutoff in both readers. Keep [trajectory acceptance](../docs/plans/native-shadows/stik.md#motion-control-for-1a2) open.

For a `coalesced` count N at operation K, the skipped operations are K−N through K−1. The [clocked test](tests/shadows/backlog.py) buffers at least 64 real steps before replay to the viewer, checks two redraws and reset, then injects an invalid intermediate servo angle. The first five records must also produce five matching checked and direct audit images, even when the host can combine live steps. The [reader tests](tests/shadows/flight_input.cpp) cover the group limit, gaps, partial lines, an explicit strike and recovery without a strike record. A short 2560×1600 M1 window run reached tick 195 with 26 submitted motion samples and 169 superseded poses. Initialization, paused redraw and reset brought the total to 29 presentation callbacks. This bounds work per group. End-to-end age and reliable delivery across a saturated pipe remain open.

Three successive scripted runs per build on Uranio, 1920×1080 Xvfb with Vulkan validation, measured software dispatch to first viewer receipt in ms. The first wide redraw after pause went from 1904, 1621, 1602 on `a614727c4` to 256, 208, 204 with bounded grouping. Reset after resumed motion went from 469, 372, 409 to 167, 161, 108. Frame counts varied with scheduling. These are diagnostic upper bounds from the [pilot timeline](#pilot-timeline). They exclude input waiting in the OS and physical presentation. The installed pilot test also runs an independent Off session, checking zero shadow storage and draws through both restores. Drain initial Vulkan focus events before arming input. Losing focus in flight still pauses it.

### Runway view

The clocked profiles use [atomic runway records](../research/one-engine/stik/README.md#atomic-runway-records) on both hosts. The reader accepts either the compact live pose or the ordinary decimal pose. Use matching producer and viewer builds.

Use [the flat runway profile](../research/one-engine/stik/README.md#flat-runway) for STIKG1. A session keeps the same profile across resets. Both paths use the same geometry for light and eye. During descent from 2.10 to 0.35 m the camera slope eases to −0.65 to expose the shadow. Its centre tracks the midpoint of the CG and its projection. Each depth tap uses the plane intersection at the texel centre. Camera fragments below the runway are discarded. The CPU comparison clips against the independently reconstructed runway depth.

On 13 December 2026 the [runway check](tests/shadows/runway.py) fed roll from the last published attitude for 5,400 steps and checked 14 selected frames, including nose, right and left contact at 4,694, 4,697 and 4,698. The optional device suites passed 70/70 on Linux Vulkan lavapipe at 1920×1080 and 69/69 each on M1 Metal offscreen at 1920×1080 and 2560×1600 with API validation. Linux CPU checks passed 40/40 with ASan and UBSan. The follow-up check reset the flight, drove a dive to tick 785, received one `held=hull_contact` status and reset again. Both device suites passed with two additional submissions for the resets. These samples establish diagnostic coverage only.

The default terminal notice (STIKH1, STIKH2 or STIKH3) withdraws the source aircraft, empties the current bounds and keeps the previous bounds for invalidation. The viewer reports the cause and recovery action and submits the runway alone at the last view. It clears each depth map, drops the redraw reference and emits `roster=withdrawn`. A terminal notice has no pose or new wind samples. Steps in the stopped branch are rejected. Reset or restore supplies a new key. A checkpoint on the terminal boundary remains held. An active checkpoint reinstalls the complete roster even if the notice was the only record of a strike. The [incident journal](../research/one-engine/stik/README.md#ordered-incident-history) can retain withdrawals locally. Use [first impact transfer](#first-impact-transfer) to keep the wreck in view.

For the [soft profile](../research/one-engine/stik/README.md#soft-contact-and-propeller-strikes) use `--soft --view` with the same `flight` viewer. An STIKS1 record selects the complete intact or broken roster even after missed frames. The reader counts one extra operation for a strike, rejects a change of strike tick in a branch and forbids intact blades returning without a reset or restore. The two reviewed index counts differ. Both backends switch buffers after prior GPU use completes. STIKH2 carries damage status through a terminal hold without drawing an impact pose.

The [damage test](tests/shadows/damage.py) checks both passes on the same physical endpoint before and after the strike, paused redraw, reset, restored damage and a dropped strike followed by gear failure. A synthetic 35 mm descent checks clipping with a missed event. In this profile the plane clips buried fragments and light taps compare against plane depth. Legacy profiles enforce the 10 mm geometry clearance check during active flight. Projection, depth and raster error limits stay fixed.

On 14 December 2026 both hosts cleared all aircraft and shadow pixels after the missed strike at 2,411 and gear failure at 2,417. Restoring the earlier broken checkpoint reinstated its exact image, including on redraw. The checked and direct outputs matched for 45 pairs on Linux Vulkan lavapipe at 1920×1080 and 51 pairs per output on M1 Metal offscreen at 1920×1080 and 2560×1600. The [Club test](tests/shadows/weather.py) also drops all intermediate poses before hull contact at 419 on each final. A restored terminal checkpoint clears the aircraft again.

On 13 December 2026 Linux passed 75/75 tests on Vulkan lavapipe at 1920×1080 with synchronization validation and 41/41 CPU tests with ASan and UBSan. The same tick 4,708 had 73,391 shadow pixels intact and 72,892 broken in the sampled Vulkan view. M1 Metal offscreen with API validation passed 74/74 at each of 1920×1080 and 2560×1600. These are diagnostic measurements with scripted input.

Use `--runway-east` and `--runway-west` with host mode `flight-north` for the reciprocal control. The shared camera and beam use north as horizontal +X and east as +Z for both passes. The original `flight` mode lights from the east. With that light the westbound launch has zero first-hit nose strut texels. The test retains that failure as an occlusion control and requires measurable strut depth under the north light. Neither basis changes the input attitude or physics.

### First impact transfer

The optional [impact packet](../research/one-engine/stik/README.md#first-impact-packet) transfers the surviving Stik geometry to one stationary wreck at the accepted endpoint. The consumer rebuilds both passes from that packet even if it missed every damaged pose. It keeps both sets of bounds for invalidation. `roster=wreck` reports the fragment mask, cursor, cause and point. A paused redraw reuses that depth. Reset replaces the wreck. Restoring a terminal checkpoint reconstructs it at cursor zero.

The [impact checks](tests/shadows/impact.py) compare all committed states to the default path. Reciprocal Club dives strike the propeller at tick 415 and stop at 419. The rigid control stops at 801 with intact blades. Only the terminal packet permits compression beyond 120 mm, bounded by gear reach and altitude. The runway clips buried fragments. The rigid control uses `flight` because the north projection hides the entire nose strut at impact and fails the required depth witness.

The clocked east dive joins eight selected direct submissions to the replay and the synchronized journal. The west dive compares seven complete checked and direct images including redraw, restored impact and reset. Reinstating the blades at the same pose must change the image. Both west and rigid controls also check Off. These are scripted tests. The [product director](../app/render/crash/director.gd) takes the displayed pose and the detected velocities separately. The [wreck](../app/render/crash/wreck.gd) releases groups on a visual clock. Its stock pose differs from the endpoint used here. Displayed-pose parity, live breakup, lamps, crash focus and physical input through presentation remain open.

15 December 2026 · VQ-04b-S11 / ONE-4d. The [input digest](#regression-evidence) for the first transfer was `37cd94a9dae2d9eabc6e84856a32e594d331de1420566d0b953b0d17702e37dc`. Windows CPU passed 50/50, Debian lavapipe 124/124 at 1920×1080 with synchronization validation and Ángela M1 Metal 120/120 offscreen at 2560×1600 with API validation. The [visible window trial](#restoring-the-metal-window) predates the impact mode.

Adding pilot journals gave digest `fcb1f6dc939d75f9d1436a5371421d3c8f5e1a74969105d27faed793aaacfd3e`. Windows CPU passed 51/51. The launcher replay, saturated error pipe and 257th checkpoint rejection passed on Windows, Linux and macOS. Only Xvfb exercised a window interruption. No physical presentation timing follows from these runs.

#### Matched live incident

Run `ctest --test-dir "$build" -V -R '_incident_pair$' --no-tests=error` with a [device test build](#device-test-coverage) and the built-in producer. The [paired check](tests/shadows/incident_pair.py) starts separate clocked east finals with `--impact`. Both use the north view. Off must have zero shadow maps and caster draws. Hard must draw the expected casters and reuse depth only for redraws.

Each arm verifies the journal, replays the 423 commits and follows 12 requests through the strike, hull stop, pause, paused restore and reset. Compare the target description, decision and solver history, all 426 regenerated publications, the eight selected wire records and their rendered ownership and weather receipts. The first difference identifies the channel and row. The test prints SHA-256 for each channel over its UTF-8 lines joined by LF without a trailing newline.

The active ratio uses 418 tick intervals at 240 Hz divided by wall time from the end of tick 1 to the end of tick 419. The extra operation at tick 415 advances no simulation time. The test checks event matching only. It deliberately skips poses and measures neither display latency nor shadow cost. Use [separate performance trials](../docs/plans/native-shadows/qualification.md#pair-admission) to assess delivery.

#### Short flight response

For [0.2](../docs/plans/native-shadows/work-packages.md#short-flight-response-for-02), run the [serialized diagnostic](tests/shadows/flight_response.py) on an idle target. Use a Release build with `SHADOW_BUILD_STIK_STREAM=ON`. Vulkan requires `SHADOW_VK_TESTS=OFF` for timing and the Khronos layer for flight `--audit` and `--audit-direct`. Both audits now request synchronization validation even in this build. Leave validation overrides unset. Record power, clocks, OS and competing load separately.

```bash
# From the repository root, point build at the 2× Metal tree.
run="$(mktemp -d)/flight"
python3 -B native/tests/shadows/flight_response.py "$build/stik_stream" \
  "$build/render/device/metal/shadow_lab" native/assets/stik.asset \
  metal 2560x1600 "Apple M1" "$run"
# Set receipt to the printed response_sha256 and retain it outside the run.
python3 -B native/tests/shadows/flight_response.py --replay "$run" "$receipt"
```

For Linux use `"$build/render/device/vk/shadow_lab"` and `vk 1920x1080 "NVIDIA GeForce RTX 3060 Ti"` with the actual adapter name. Preserve the entire new directory, including failed trials. Replay verifies its digest, rechecks the completed pose sequence and recomputes statistics.

Use the east final through tick 414, before the strike. Compare checked and direct color at 0, 95, 254 and 414 with validation enabled. Require all four images to change between Off and hard. For timing start fresh `--color-only` processes with one outstanding request, six eye draws, zero or five caster draws, no readback and no validation. Each interval starts before writing a pose and ends when the flushed `rendered` line arrives after GPU completion. It includes pipe, host, scheduling and GPU wait. It excludes flight simulation, physical input and display. This test cannot estimate sustained frame rate.

### Wreck groups

Run `shadow_lab native/assets/stik.asset wreck` with [Vulkan or Metal](#device-test-coverage). The [trial](render/device/stik_check.cpp) draws ten submissions from 0 to 270 ms with a hold at 80 ms. It prescribes rotations and offsets relative to the core. Both passes use the same indexed geometry. Rebuild draw ranges on ownership changes and update positions on motion. The checker verifies the release sequence, camera and light results. Append `--fault=frozen` to leave the last upload stale and require `FAIL Stik camera mismatch`.

The [layout](presentation/stik_wreck.cpp) binds 137 original surfaces through 140 runs to 18 groups including the core. Fifteen additional fracture surfaces have separate visibility triggers and owners. A wheel may travel with a leg before releasing. A broken propeller keeps its stubs and cannot release intact blades. The caller supplies severity, selected sections, direct hits and optional model-space contact. The plan resolves the nearest C2 member, unnamed C3 wings and tails, carriage and release times. Each rigid transform maps the prepared model frame into the current scene. Its translation locates the model origin.

The required [CPU test](tests/shadows/stik_wreck.cpp) checks per-body triangle counts, release order, ground placement, redraw, bounds and invalid inputs. The separate [Godot comparison](../tools/shadows/README.md#stik-wreck-authoring-and-comparison) checks every visible triangle exactly once on the same body with identical sidedness, corner order and at most 2 µm error per coordinate. Two independent Linux x86-64 captures with the pinned Godot 4.8 beta 2 produced SHA-256 `779a74b9b0b7f8cd7ff63094ebcfebaee59521df0b5cffbcbd4f85616bec95e9`.

- **Ownership.** Twelve C1–C4 samples cover an unnamed hit, nearest gear, carried tail, intermediate releases and both propeller states. Start 1 m above ground and remove that translation before giving each owner a distinct transform.
- **Placement.** Four more samples keep the actual flat-ground transforms before any physics step. The level core rises 273.1 mm. A 30° pitch with tail separation and separate 90° roll and pitch cases reach the 350 mm core correction limit. At each release the new collision box starts from the corrected core. The visible geometry retains its parent's displacement. On the rolled Stik the left aileron inherits the wing's lift if it leaves second. Reversing the order in the native control changes its total lift from 1.05 m to 0.70 m.

For [live transfer](../docs/plans/native-shadows/stik.md#from-impact-to-moving-wreck-groups), the prepared stock twin retained its original propeller angle after a 0.7 rad change on the live model. The `wreck` diagnostic uses prepared articulation. The [live option](#articulated-transfer) freezes moving parts at impact. The [original packet](#first-impact-transfer) retains one stationary wreck. The flat-ground comparison covers initial positions only. It leaves terrain slope, rebound velocities, solver motion and displayed moving parts open.

15 December 2026 · VQ-04b-S11 / 1a.2. Initial twelve cases, [input digest](#regression-evidence) `c67ccc1e0910af5047f6a7a8d3932dcfd0f10c9b1d052d260830fc4d599da8ad`. Debian 13 GCC 14.2 passed 129/129 with the optional reference, source checks, Vulkan lavapipe, synchronization validation and 1920×1080 Xvfb. The strict arithmetic audit covered 30 translation units. Ángela M1, macOS 27.0.1 and Apple Clang 21 passed 124/124 with Metal API validation at 2560×1600 offscreen. Both detected the stale upload, ran the moved package and refused a one-bit layout mutation. Linux also passed 14 focused ASan/UBSan tests with leak detection disabled and rejected a stale authoring source hash and an altered witness. These are correctness checks. Display timing and pilot response remain unmeasured.

The flat-ground addition gave digest `ce03a58c94893c92d670a5884e28e541aac5362b1672b8741766fd45e6d13025`. The first roll comparison failed at the left aileron (slot 15) until the placement preserved the parent's lift. All 16 samples then matched without relaxing the tolerance. The same Linux build passed 14/14 sanitizer checks and the strict arithmetic audit. Both device builds passed the wreck, frozen upload and relocation controls.

### Classified wreck transfer

The [classified packet](../research/one-engine/stik/README.md#classified-impact-packet) under `--breakup` selects the prepared Stik sections at the detected endpoint. The [reader](presentation/stik_stream.cpp) loads the sibling `stik.wreck` on demand. It corrects the core and immediate releases against flat ground, then feeds identical positions to color and depth. Reinstall the index buffer on transition even when the number of triangles stays constant. Reusing it gave a camera mismatch. A redraw keeps the same upload. A terminal restore rebuilds the saved release set with cursor zero.

#### First crossing

Use `--crossing` on the producer or `--pilot-east-crossing-trace` on the viewer. Keep `--breakup` for the detected control. The [display packet](../research/one-engine/stik/README.md#displayed-impact-packet) drives the model origin, local contact, group selection, ground placement and Club registration. The [launch](presentation/stik_launch.cpp) rotates velocity and spin with the detected attitude and computes each group’s arm with the displayed attitude. The receipt adds `display_fraction` and `articulation=prepared`. The prepared model keeps its original blade orientation or broken stubs. The incoming phase describes the flying model only.

Run `ctest --test-dir "$build" -R crossing --no-tests=error --output-on-failure`. The [five CPU cases](tests/shadows/crossing.py) check solver history, fractional placement, fallback, damaged packets, missing frames and a paused restore. The device test also checks eight clocked submissions and two sequences through 350 ms, including direct and checked images on Linux and Metal. Keep the [stock launch and trajectory comparison](../docs/plans/native-shadows/stik.md#first-contact-pose) separate.

#### Articulated transfer

Use `--articulated` on the producer or `--pilot-east-articulated-trace` on the viewer. The [packet](../research/one-engine/stik/README.md#articulated-impact-packet) supplies one frozen pose for each wreck operation. The receipt reports `articulation=live`. Rebuild from that pose at every ownership change, including late release and restore. Only the moving sides of torn hinges follow the deflected surfaces. A prior propeller strike keeps the stubs.

Run `ctest --test-dir "$build" -R 'articulated|stik_wreck|flight_input|pilot_recording' --no-tests=error --output-on-failure`. The [geometry check](tests/shadows/stik_wreck.cpp) compares all original indexed corners against the flight asset in a common model frame for intact and broken blades. The [reader](tests/shadows/flight_input.cpp) checks the terminal pose with shadows on and off. The [five flight cases](tests/shadows/articulated.py) cover both flying and wreck checkpoints. The [measured clearance](../docs/plans/native-shadows/stik.md#first-contact-pose) still depends on neutral collision boxes.

For the first impact only, the test reader accepts `--clearance` with the installation and one impact packet. Per owner it reports group, lowest indexed role, X/Y/Z in metres, inherited visual lift and lowest active box Y. Y is relative to the flat runway. X and Z are CG-relative. The [Python check](tests/shadows/articulated.py) compares both displayed poses byte for byte, reconstructs the initial origin from the installation and checks all eight corners of each active box against `--contacts`. For an articulated launch before separation, the `nose` row compares wheel Y with only its compression removed against the submitted wheel Y. Require the difference to match reported travel within 2 µm. Keep the gear-limit packet intact.

#### Detected control

The [seven scripted cases](tests/shadows/breakup.py) match the app observer on rough grass. The rigid dive stops at tick 801 on engine point 21 although the spinner crossed first. The soft dive stops on the spinner. Both are C4 and schedule all 17 detachable groups. Only the struck group releases immediately. Both steep Club finals stop at 419 after a strike at 415 and keep the C2 engine assembly together. A C2 right wingtip at 2091 also stays together. The gear limit at 2092 releases one gear group. The Club nose gear reaches 120.301 mm at tick 838. It stops the flight but grades C0. The [observer](../research/one-engine/stik/README.md#classified-impact-packet) compares triangle counts and the six bounds of each visible body in a horizontal CG frame. All seven matched within 0.12 µm on Linux.

The CPU test compares decisions and solver states to `--impact`, regenerates the packets and rejects malformed transfers without replacing the pose. Device checks drop every intermediate pose, compare shadows and Off and verify reset after the rigid dive, west final and gear limit. Use north light for the latter two to expose the strut. The rigid comparison requires identical checked and direct images and a visible difference from the original wreck.

On the M1 at 2560×1600 the rigid impact failed with 30 self-shadow disagreements in 23,855 samples. One inclined face accounted for 29 disagreements with the sampled depth. In [Metal](render/device/metal/lab.metal) and [Vulkan](render/device/vk/stik.frag) the shared screen row selects the texel. Measure the plane offset from the interpolated receiver that supplied the depth. This reduced M1 disagreements to two under the original limit of 28.

The [clocked east approach](tests/shadows/incident_session.py) checks eight submissions, including a broken wreck and its redraw, against the same journal and replay. The [installed Linux pilot](tests/shadows/pilot.py) follows a focus loss and reset with a held dive and another reset. It joins 20 injected commands, including five [paused views](#paused-camera-and-sun), to the command history and received submissions. It permits only the next automatic step to report the terminal guard.

`scheduled` and `released` are group bitsets. Bit zero is reserved for the core. The [visual clock](../research/one-engine/stik/README.md#classified-impact-packet) advances through frame 960 at the fixed incident tick. All releases fall within the first 42 frames. A changed mask rebuilds owners, fracture faces and draw ranges. Motion updates vertices and bounds even with the same mask. Only a held pose or a sleeping wreck can reuse direct depth.

The [recovery test](tests/shadows/aftermath.py) covers a lost impact, skipped releases, redraw, stale input and a paused restore halfway between frames three and four. For the rigid C4 dive the engine starts alone, the first delayed groups release at 25 ms and all 17 are out by frame ten. The soft C4 spinner strike follows a different schedule. In the C3 Club case the blades leave at tick 280, the spinner stops the flight at 281 and only the engine releases at 25 ms. Use east light for the stationary launch control. In motion both 45° views hide the nose strut at frame two. Use `flight-low-north` to check its depth before and after engine release.

Use `flight-launch` to compare the three release schedules to Godot at all 43 ages with motion suspended. In ordinary `flight`, the device test compares thirteen checked and direct images in the rigid case on Vulkan/Xvfb and offscreen Metal, including a restored branch, one second, the last two frames and reset. Separate runs skip from launch to soft frame 27 and to Club frames 2 and 43. The fully separated geometry needs fourteen caster ranges instead of five. Held frames write none. Windows direct submissions alone cannot establish image agreement.

#### Launch state

The [layout reader](presentation/stik_wreck.cpp) distributes the 20 inventory items over individual member boxes. It caps the share per group, normalizes overlapping shares and leaves the remainder on the core. The stock inventory totals 2.878662138389796 kg. Scale each mass and first moment to the transferred mass before applying floors. Reject a transfer if all scheduled releases would leave less than 15 g on the core. Each 15 g section floor comes from the core at the section centre. A carried part contributes its mass and first moment to its carrier.

At release [C++](presentation/stik_launch.cpp) updates both centres of mass and removes the released bounds from the core collision box. Each body inherits the velocity at its new centre, `v + ω × (r_new − r_old)`, with offsets rotated to world axes. Limit initial spin and each newly released body to 30 rad/s. If collisions accelerated the core, use its full spin for both point velocities and leave the core spin unchanged. A child can retain a visual offset from its parent while its collision body starts relative to the core. Initial ground correction includes bounded lift and surface restitution.

For C3 and C4, divide 12% of the incoming normal energy (up to 600 J) among scheduled groups by prepared weight. A carrier takes the shares of its attached pieces. The core receives none. Each funded release uses the next three seeded PCG32 samples. Reconstruct them in activation order after a lost frame. Horizontal travel above 1 m/s leads the direction. Otherwise the part moves outward. Solve the velocity increment along that direction from the allocated energy, limit it to 14 m/s and cap the resulting speed at 120 m/s. Measure the positive kinetic energy change before rebound. Unused energy stays unspent.

The [CPU control](tests/shadows/stik_wreck.cpp) rolls the installed inventory 90° clear of the ground. With zero scatter it checks mass, first moment and linear momentum after every release. A sliding impact exercises direction, capped energy, carried shares, absent blades and identical launch velocities across release prefixes. The [passive comparison](../research/one-engine/stik/README.md#classified-impact-packet) uses stock scatter on both sides without intervening solver steps.

#### Motion after impact

The [presentation solver](presentation/stik_motion.cpp) advances the core and released groups twice at 240 Hz before each 120 Hz release update. Release from the current core pose, centre velocity and spin. Keep a carried member's visible offset when it separates. A late first packet or restore reconstructs every interval from the endpoint and seed. Subsequent packets on the same operation advance from the last accepted pose. No wreck state feeds back into the flight.

Keep a section's prepared collision box when a child changes parent. Only the visible mesh inherits the parent's offset. The default uses both placements of the section box to test floor support. Enlarging the body itself to cover the visual offset changed its inertia and collisions with neighbouring pieces. The [observer](../research/one-engine/stik/README.md#classified-impact-packet) compares each active mass, centre and local collision box at every sampled age.

Apply damping before gravity. At the start of each tick, build the contact patch once. Always check all separating axes. For penetration over 10 mm an edge within 1° of the best face normal can use the clipped face if at least three corners remain and every corner agrees with the edge depth within 1 mm. Otherwise retain the edge witness. This avoids applying the entire correction to one corner of nearly parallel faces.

Solve the initial patch for 16 passes. Each point accumulates a nonnegative normal impulse and a friction vector limited by that load. Apply only the change. Bound the friction step using the sum of mobilities in the tangent plane so a change of slip direction cannot select too large a step. Revisit the floor when a neighbour can reload it. Swept contacts still use the centre first, then the closing corners, with up to four passes. The [CPU controls](tests/shadows/stik_wreck.cpp) check a spinning face strike, near-parallel beams in both orders and energy and momentum in a three-body slide.

Solve overlap separately. Keep the physical spin axis fixed when overlap correction turns a box. Rescale its angular speed by the square root of the ratio of old to new inertia about that axis, including the centre offset. This preserves rotational energy without turning corrective displacement into physical speed. Following the [pinned solver's bias calculation](https://github.com/godotengine/godot/blob/cafc17a19/modules/godot_physics_3d/godot_body_pair_3d.cpp#L480-L525), use 16 passes, an 80% correction above 10 mm between boxes and a 22.5° limit per angular increment. Transfer residual correction through the centres without extra torque. Include the signed distance to the plane even before ground contact. Sweep displacement and rotation together with physical travel, projecting new overlaps and remaining floor penetration after each substep. Target 15 mm per substep, capped at 64. Fast contacts can still escape detection.

After the release window and a ground contact, the wreck sleeps together if all centre speeds stay within 0.25 m/s and all box corners stay within 1 cm of their starting positions for 60 ticks. A sleeping redraw retains the last two contact masks at the same age. A later age clears them even when reusing the mesh. The clock stops at eight seconds even if motion continues.

Keep previous and current caster bounds in the impact frame. Centre and scale the diagnostic view around the complete wreck and apply the same mapping to colour, depth and the Club ground with shadows on or off. This framing can change between draws. The [moving comparison](../docs/plans/native-shadows/stik.md#motion-control-for-1a2) measures differences from Godot. Terrain, changing fuel mass, [articulated ground clearance](../docs/plans/native-shadows/stik.md#first-contact-pose) and the final camera remain open.

#### Posed mesh floor

For the standalone [articulated transfer](#articulated-transfer), select `flight-mesh` (45°), [`flight-contact-mesh`](#articulated-runway-recovery) (45° with runway projection), `flight-low-mesh-north` (5° with runway projection) or `flight-off-mesh` (shadows disabled). Supply the same `--articulated` incident stream to each. Check for `articulation=live floor=mesh` on the wreck receipts. A prepared classified packet fails this mode. The original flight modes keep their box support.

The [support tree](presentation/stik_floor.cpp) freezes the indexed moving parts and all scheduled fracture faces during the first mesh emission at impact or restore. Combine adjacent vertex ranges from the leaves up. Cache each ordered release prefix, including intermediate releases within one frame. Keep hidden cuts out of the submitted indices until their release. Project the lowest actual vertex through the owner's visible transform. Lift just enough to clear the flat runway. Reject a required correction over 350 mm. Check existing owners again when a cut exposes its other face.

Gather up to four distinct diagonal extremes within 1 mm of the lowest point only for an initial overlap constraint or a floor contact. Include the visible bounds in sweep and sleep checks. Body-to-body collision, inertia and mass allocation retain the prepared boxes. Ground impulses can change subsequent velocities and contacts. This visual solver never changes the sealed flight.

Run `ctest --test-dir "$build" -R 'stik_wreck|stik_articulated|mesh_floor' --no-tests=error --output-on-failure` with the built-in producer. The [CPU checks](tests/shadows/articulated.py) compare indexed minima with accelerated support at every drawn age and compare dense motion with a late first draw, pause and restore. They also require the same geometry with shadows off. The device case compares checked and direct offscreen color hashes for five sequences. See [first-frame distances and limits](../docs/plans/native-shadows/stik.md#posed-mesh-clearance).

#### Live moving recovery

Run `ctest --test-dir "$build" -V -R '_moving_session$' --no-tests=error` with the built-in producer and [device tests](#device-test-coverage). The [live test](tests/shadows/moving_session.py) keeps the clocked producer and viewer running together. It drops the impact and early releases. After at least 42 visual frames it pauses, saves and sends the full wreck on redraw. It resumes to at least frame 120, pauses again, resets, restores the saved wreck, redraws and resets. The producer journal and replay cover all 805 operations. Seven selected records reach the viewer.

The [C++ reader](tests/shadows/flight_input.cpp) checks that the full roster, vertices, indices, local bounds, view mapping and moving body state return on restore. It injects the earlier branch after both reset and restore. Only the held redraw can reuse depth. A separate image check replays the selected records. The Metal test compares complete offscreen image hashes. Windowed Vulkan compares settled Xvfb samples on Linux, which can miss a delayed presentation. On Windows the windowed case only checks draw receipts. None of these checks observes panel output.

Run `ctest --test-dir "$build" -V -R '_moving_mesh$'` for the articulated variant. The producer sends `STIKVA` wrecks. Check live articulation and [mesh support](#posed-mesh-floor) across missed delivery, pause, resume and restore. Replay the seven records through the CPU mesh check and compare checked and direct offscreen images separately under Hard and Off on both devices. Require the restored image to match the saved wreck and each reset to match launch. The original Metal offscreen session also checks Off.

**Late completion control.** The [single-slot viewer](render/device/flight_pipe.hpp) numbers each delivered pose, including a redraw, once. Skipped inputs do not consume submission numbers. Reset and restore continue the sequence. The direct path accepts one matching completion before it publishes a receipt or retains depth. Vulkan waits on a fence and Metal waits on the command buffer before the next pose can overwrite the mesh.

The [recovery test](tests/shadows/aftermath.py) replays the same seven wire records through that boundary on CPU. It injects earlier, future and duplicate completion stamps around each valid completion. Require exactly seven matching receipts, unchanged geometry and depth sources `1 2 3 4 5 5 7`. On a second pass, withhold the first completions for submissions 3–5 until the next input each time. The hold must then redraw all 14 caster batches and establish source 6. These injected notifications exercise admission. They cannot establish safe buffer reuse with overlapping GPU writes or confirm display.

For **offscreen Vulkan**, configure `SHADOW_DEVICE=vk`, `SHADOW_VK_TESTS=ON` and `SHADOW_BUILD_STIK_STREAM=ON`. Run the single case below with the Khronos validation layer available. This test clears the display variables. Other Linux window cases still require Xvfb.

```bash
ctest --test-dir "$build" -C Release -V -R '^shadow_vk_moving_offscreen$' --no-tests=error
```

The live process uses `--color-only`. Replay the same seven wire records under `--audit` and `--audit-direct` for both `flight` and `flight-off`. Require ordered pose keys, validation with synchronization, one adapter UUID and driver, and unchanged input files. Compare all 8,294,400 color bytes per image by hash. Each mode must reproduce the restored wreck and launch image after reset. Each hard image must differ from its Off counterpart. The Metal comparison binds the live and audit processes to the same device registry ID.

For a separate Metal display check, keep the desktop unlocked and the window unobstructed. Use a Retina device build on a 2× display. The [display observer](tests/shadows/window_resume.py) requires seven ordered presentation callbacks. Image inspection still runs separately.

```bash
python3 -B native/tests/shadows/moving_session.py "$build/stik_stream" \
  "$build/render/device/metal/shadow_lab" native/assets/stik.asset metal --resume-window \
  "$build/tests/shadows/shadow_flight_input"
```

#### Articulated runway recovery

Use `flight-contact-mesh` for [runway projection](#runway-projection) with the articulated wreck floor. The hard light map still supplies aircraft self-shadow. The ground pass projects all five intact or fourteen wreck batches. Only an unchanged held view can reuse both depths.

Run `ctest --test-dir "$build" -V -R '_moving_contact_mesh$'` on a device build with the producer. The [live test](tests/shadows/moving_session.py) adds four paused redraws to [moving recovery](#live-moving-recovery) before the final reset. Widen the view, raise the sun, hold, then return to the original view. Require five distinct images across eleven submissions, an exact return to the saved image and the initial pixels after reset. Replay the same records under `flight-mesh` and `flight-off-mesh`. Require direct and checked hashes to match within each mode and a visible change from each alternative on every frame. The journal covers all commands and 805 operations. The delayed CPU completion test keeps the seven geometry endpoints.

16 December 2026 · VQ-04b-S05/S11 · [Input digest](#regression-evidence) `15b3dec0030969cbde4119e6230f1420eb327e25881260b53c33673ef65d1bf5`. All three runs paused at visual frame 42 and resumed through 120. Each projected image had less than half the runway disagreement of the ideal 1024² map. Ranges below are pixel counts against continuous projection, including repeated frames.

| Device | Ideal map | Device projection | Selected tests passed |
| --- | ---: | ---: | ---: |
| Uranio · Vulkan 1920×1080 | 255–718 | 1–2 | 7/7 |
| Ángel · Metal 1920×1080 | 255–718 | 0–4 | 15/15 |
| Ángela · Metal 2560×1600 | 457–1,377 | 1–4 | 47/47 |

Across two selections (47 and 130, two shared fixtures), all 175 distinct CTests passed on Ángela. Ángela also repeated the [perspective test](#moving-stik-perspective). The 251 snapped disagreements at submission 11 fell to zero. The offscreen checks cover scripted recovery on a flat runway.

On the [moving gear build](#moving-gear-contributions), Ángela also ran `moving_session.py` with `metal --resume-window` and `flight-contact-mesh`. Metal confirmed 11/11 ordered presentations at 2560×1600 on a 2880×1800 backing surface. The first wreck image required two retries. Drawables 3 and 4 returned zero and drawable 5 confirmed submission 2. Holds 6 and 9 reused depths 5 and 8 respectively. The separate offscreen replay matched all 11 direct images. This scripted test leaves physical input latency, final wreck trajectories and sustained display cadence open.

### Club weather receipts

Use the [crosswind producer](../research/one-engine/stik/README.md#club-crosswind-finals) with `flight-low-north`. STIKW1 fixes the v3 field, epoch zero and 240 Hz rate on initialization. Reject an unknown digest, epoch, rate or later switch of profile. STIKH3 carries terminal status. Preserve the strike and recovery rules of STIKS1. The diagnostic view covers positive heights through 80 m. A higher pose ends the viewer with an explicit altitude diagnostic, even if the weather field still permits flight.

The pose extends the 23 runway values with the north wind at the CG and at the installed windsock pole head, then the existing strike tick. The first line also carries the field SHA-256, epoch and rate. The [clocked check](tests/shadows/weather.py) compares each 25-word binary64 payload with decimal playback and exercises reset, restore, redraw and resume through the direct path. The packed initial line takes 503 bytes including the newline. The existing 512-byte write limit still applies. A redraw uses the same two observations and accepted time. No weather query is performed by the renderer.

`weather_s` is the accepted tick multiplied by the simulation step. The reported coordinates locate the CG in NED metres. `cg_wind_n` and `mast_wind_n` are signed m/s. This specific field has zero east and vertical velocity. The samples characterize two locations only. No windsock geometry, cloud opacity or wind-driven shadows are inferred from these receipts.

On 14 December 2026 Linux matched both GDScript wind observations at every endpoint of both finals. The 26 checked submissions and 12 clocked direct submissions passed on Vulkan lavapipe at 1920×1080 and M1 Metal offscreen at 1920×1080 and 2560×1600. The M1 comparison used Linux commands only.

### Club ground registration

Each STIKW1 pose anchors the [flat turf control](render/device/club.inc) to the accepted CG. A terminal withdrawal retains the last camera and ground origin. Invert the orthographic ray at each pixel centre, including the camera slope and altitude. Convert XZ to north/east for both camera bases. The 20 m origin cells contain exactly 13, 100 and 460 lattice periods. Add the integer cell offset after computing the local fractions. At 10 km, rounding absolute coordinates to binary32 before the finest octave displaced the pattern.

Use the [Club rectangle](../app/data/fields/default.json) at 15 m north and 0 m east, 100 m by 12 m. The [ground shader](../app/render/ground.gdshader) supplies the border filter, mowing response, 1.5 m stripes and wear distances. The lab substitutes deterministic value noise and a fixed grass palette. It omits taxi paths, rotor pad, relief geometry and vegetation. The plane and the flight owner's contact tables are unchanged. Keep these images separate from terrain and production material qualification.

The [comparison](render/device/stik_check.cpp) checks every ground pixel against the lit or occluded colour range. One pixel in 32 also uses an independent binary64 intersection and material calculation with a linear RGB tolerance of 0.001 per channel. The [paired test](tests/shadows/window_pair.py) translates a fixed pose over both runway edges, the touchdown zone and a fractional location near the coordinate limit. It compares complete images in `flight`, `flight-off` and `flight-low-north`, including held redraw and reset. The translated sites test registration only. Use the [reciprocal finals](../research/one-engine/stik/README.md#club-crosswind-finals) for physical motion.

### Club pilot station

Use the [installed viewer](#keyboard-flight-window) with the Club crosswind profile. Substitute `west` for `east` to reverse the approach, or `flight-off-station-north` for zero shadow resources. Use `vk` or `metal` for `device`. The last two commands use the build tree and run offscreen.

```sh
"$bin/shadow_lab" "$prefix/share/openrc/stik.asset" flight-station-north --pilot-east-articulated="$bin/stik_stream"
ctest --test-dir "$build" -V -R '_pilot_station$|_view_edit$|_pilot$'
python3 -B native/tests/shadows/station.py "$build/stik_stream" "$build/render/device/$device/shadow_lab" native/assets/stik.asset "$device" research/native-shadows/stik-finals-2026-12-16.bin.gz continuous
```

The [flight camera](render/device/flight_pipe.hpp) looks from the Club origin at 1.7 m above the plane toward the accepted CG or the displayed wreck tile centre. With a north light X is north, Y up and Z east. The [east-light control](#changing-sun-azimuth) rotates the render basis while retaining the station. Preserve physical scale as the wreck spreads. Use the [constant autozoom](../app/render/pilot_camera.gd) target of 30 pixels at 1080 rows for a 1.524 m span, clamped to 6°–50° vertical. The four paused edits select auto or 50° and a north light at 45° or 60°. Reject horizontal separation ≤1 mm and ranges below four scaled model units. This centred view omits camera lag, eye offsets and scenery beyond the [flat turf](#club-ground-registration).

[Shared shader math](render/device/zoom.inc) intersects the plane out to the 21 km far limit. Resolve the [256 hard comparisons](#distant-runway-coverage) only where a pixel could overlap the aircraft's 1024² depth tile. The [CPU check](render/device/stik_check.cpp) projects the tile corners independently, traces from the station in metres and compares the visibility sum against the device depths. Allow ≤0.1 equivalent pixel of summed absolute error per image. Check depths separately against the mesh. For lighting, exclude ambiguous triangle IDs and centres within one raster subpixel of a snapped edge. At pilot scale, a frame can have no usable sun-facing sample. Report it explicitly. Require such samples in every selected control and in every second of each extended approach.

[Station tests](tests/shadows/station.py) step all [6,600 commands](../research/native-shadows/README.md#club-pilot-commands) at 240 Hz. Check first compression on each wheel, the preceding tick and ten other poses in each direction, then hold and reset. A separate 419-step strike adds ten images including mesh contact, motion, a paused save, two resets and a restore at visual age 42. Compare all 46 Hard/Off pairs with direct output. Require runway loss on Hard, none on Off. The longer check samples every fourth tick from 0 through 3300 twice, plus holds and resets. Compare checked Hard with direct Hard and require a distinct direct Off image at every sample.

16 December 2026 · VQ-04b-S03/S05/S11 · [Input digest](#regression-evidence) `8538608edabd94ffe5f50536b17d04ef1b335635b2fa832ae60cb2dd676c22f0`. Uranio at 1920×1080 Vulkan and Ángela at 2560×1600 Metal passed all 46 pairs and the paused edits. The 24-command Vulkan rehearsal also passed on a virtual display. For a separate occupied-screen check on macOS, reserve the screen first and run `python3 -B native/tests/shadows/pilot_panel.py --metal-station "$prefix" "$new_directory"`.

**Extended approaches** · [Input digest](#regression-evidence) `24551d6e2aabaf082d885ea246240c7d8ed3bf9a49445afb41a2e01b50cec88a`. Both devices retained the runway shadow in all 1,652 moving pairs at 15.47–144.84 m. Maximum error against the device map was 0.01954 equivalent pixel on Vulkan and 0.02735 on Metal. The Vulkan image at east tick 1848 had 37 reliable lighting samples, none facing the sun. Count it as unobserved for self-shadow. All other moving frames on both devices had sun-facing samples. These offscreen checks do not establish physical input, panel delivery or a sustainable frame rate.

### Gear from the pilot station

Run `ctest --test-dir "$build" -V -R '_station_gear$'`. For each [Club final](#club-pilot-station), replay initialization and each wheel's first compression. Repeat with the [pilot silhouette resolve](#pilot-silhouette-resolve) and `flight-station-detail-north`, a central crop at the same target and sun (8× at contact). The initial airborne shadow is outside the enlarged view. Compare the intact image with direct output. In six further draws exclude one [gear component](#moving-gear-contributions) at a time from the single depth map. Require identical camera roles and mesh depths. Score only ground changes. The shared map can also change self-shadow on aircraft pixels.

The [independent projection](render/device/stik_check.cpp) casts the triangles onto the plane and projects them through the pilot lens. On the CPU, test first camera hits and exclude below-ground fragments. A vertical test face crosses the ground halfway through a pixel and must cover exactly 128 of 256 samples. Compare 83² and 127² samples per output pixel at normal size and 32² and 41² at 8×. If the magnified grids disagree on any half-covered pixel, repeat the entire crop at 83² and 127² and report `area_refined=1`. Limit each of three temporary rasters to 4,194,304 samples. Their combined storage can reach 192 MiB with 16-byte hits, excluding full-frame resources.

- `area_isolated` measures ground uniquely blocked by the part before camera occlusion. `area_reference` keeps only visible ground. `area_mesh_deficit` and `area_ground_deficit` sum per-pixel shortfalls against the fine reference separately where the centre sees mesh or ground. Both can include camera, shadow map and integration errors.
- `area_recovered` sums the smaller of the visible reference and the device change per pixel. Report excess separately. Require a positive nose tyre control through all six contact poses in both views. With at least four agreed half-covered pixels, require 90% to contribute at least 0.25 each. Report disputed votes and grid differences above 10% of visible area as uncertain. Empty, hidden and small features cannot qualify [3.2a](../docs/plans/native-shadows/qualification.md#contact-and-display-acceptance).

16 December 2026 · VQ-04b-S05 / 3.2a · [Input digest](#regression-evidence) `8c8874dd2c33ad87337da236e2e31351ccd5e771445c5294185ad9b9e9a11caa`. All three devices passed the 46 station pairs and 112 gear submissions, including initialization. Primis ran the Uranio executables on the Intel UHD 630. Values below are the range of recovered **nose tyre area** divided by the finer grid estimate over six contact poses. They include uncertain and subpixel estimates.

| Offscreen device | Pilot view | 8× view |
| --- | ---: | ---: |
| Uranio · Vulkan 1920×1080 | 90.17–97.87% | 90.21–98.19% |
| Primis · Vulkan 1920×1080 | 90.17–97.87% | 90.26–98.25% |
| Ángela · Metal 2560×1600 | 59.08–94.72% | 92.67–98.31% |

No nose tyre contribution reached half a pixel at an individual sample in the ordinary view. The main tyres contributed no isolated ground samples at this light angle. At east tick 2209 on Metal, the nose tyre contributed 0.2524 equivalent pixel in the reference. The camera centre hid 0.1009 pixel. Recovery rose from 0.1491/0.2524 to 15.8546/16.1874 in the enlarged view, where the grids still disputed the half-coverage classification. The enlarged view changes sampling and does not repair normal output. Keep the [side views](#visible-wheel-separation) as positive controls.

### Pilot silhouette resolve

Run `ctest --test-dir "$build" -V -R '^camera_probe$|_station_aa$|_station_gear$|_pilot$'`. Select `flight-station-aa-north` or `flight-off-station-aa-north` for the optional lab pass. Both add one 1024² camera draw of ground and aircraft (12 MiB of RGBA16F and D32F attachments before allocation overhead). Hard reuses the same shadow map. Off needs none. Keep the ordinary station as the cost and image control.

[Project the pose bounds](render/device/station.hpp) through the same lens. Fit the largest 8×, 4× or 2× grid per axis that contains the silhouette and one output pixel of guard. Keep at least 1.25 m on each side at target depth. Align the fine grid to output pixel edges. At 1× retain the ordinary result and report the view as unresolved. [Average linear colour](render/device/zoom.inc) when the centre or any fine hit sees aircraft. On ground alone, apply the fine visibility to the centre material. Keep the original sky. Only ground samples contribute to visible ground loss.

- `--frames=ABSOLUTE_NEW_DIRECTORY` on the offscreen AA and detail paths writes the centre image (`view-N.ppm`) and the final colour attachment (`display-N.ppm`) in sRGB. The detail camera renders the matching grid separately. Normal presentation needs no capture.
- Compare 46 paired poses including both approaches and crash recovery. Require matching grids across Off, Hard, direct and checked draws. At east ticks 2209, 2600, 3000 and 3300 average the detail capture on CPU. Check high-contrast paint and dark edges in the central 96² pixels where the centre differs by ≥0.05 in linear RGB. Require ≥8 samples per view, mean maximum channel error <0.02 and ≤10% above 0.03. Check dark edges separately across views and preserve pure sky.
- The [installed rehearsal](tests/shadows/pilot_panel.py) checks each tile stamp, actual draw count and logical attachment bytes against the main submission. Xvfb exercises both Hard and Off with 24 scripted commands per run. For one reserved Metal display run, use `python3 -B native/tests/shadows/pilot_panel.py --metal-station-aa "$prefix" "$new_directory"`. See the [M1 display result](#pilot-timeline). A tile record alone proves neither completion nor display.
- The gear run now checks 168 submissions. For each first compression require estimated nose tyre recovery ≥90% and excess ≤10% of visible reference area plus grid disagreement in the AA arm. This subpixel diagnostic cannot satisfy the [per-part mask gate](../docs/plans/native-shadows/qualification.md#contact-and-display-acceptance).

16 December 2026 · VQ-04b-S03/S05/S11 · [Input digest](#regression-evidence) `d822f8401864fa21ff440c6b5e88aeecff96b09fcbc60bfdf09df3d75cf928eb`. All three devices passed offscreen. No selected colour exceeded 0.03. Substituting the centre image for the resolved capture at Uranio tick 2209 failed all 122 selected pixels. The table compares recovered nose tyre area at first nose compression. The other four compression poses were unchanged.

| Device | East 2209 · centre → AA | West 2211 · centre → AA | Selected pixels (dark) |
| --- | ---: | ---: | ---: |
| Ángela · Metal 2560×1600 | 59.08 → 99.04% | 90.22 → 94.64% | 1031 (401) |
| Uranio · Vulkan 1920×1080 | 97.56 → 97.56% | 97.87 → 92.00% | 817 (324) |
| Primis · Vulkan 1920×1080 | 97.56 → 97.56% | 97.87 → 92.06% | 817 (324) |

On Metal east, excess rose from 0.0071 to 0.0141 equivalent pixel. On Uranio west the reference was only 0.1134 pixel and recovered area fell from 0.1110 to 0.1043. This first version kept centre visibility on pure ground. See the [follow-up](#sun-elevation-at-touchdown) for the remaining loss and the main tyres at other elevations. Changes of grid in motion, cost and physical display timing remain open.

### Sun elevation at touchdown

Run `ctest --test-dir "$build" -V -R '_station_sun$'` for `flight-station-aa-{90,30,12,5,2}-north` (one angle per invocation). Each starts at the actual initial pose and advances to the three first compressions of each heading. Verify the light direction, identical camera and direct output against each checked full draw. Compare six omissions per pose for 280 checked draws. At 2° and 5° the initial gear shadow is outside the image. Require no changed ground anywhere for that crop. At contact require nonempty projected crops. Process long shadows in blocks of at most 4,194,304 fine samples per raster. Reject projections behind the eye.

At 2°, 5° and 12° require a positive wire, hub and three tyre contributions **at every compression**. For each tyre require agreement within 10% of geometric area, no disputed half-pixel vote, ≥90% recovery and excess ≤10% plus reference disagreement. This is a regression screen for the selected controls. The sleeve has no isolated reference area here. At 30° and 90° other parts can hide the tyres. Record each part independently. Do not infer continuity or qualify an empty or uncertain mask.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `6ee41ffce55e5549c88cd68d8d0d5c2fbb7ff1ce8b96056fbda0c234268547fe`. Each entry is the **minimum** recovered visible area across three tyres and six poses at that angle. These fractional estimates do not yield a four-pixel mask.

| Offscreen | 2° | 5° | 12° |
| --- | ---: | ---: | ---: |
| Primis UHD 630 · 1080p | 95.80% | 97.73% | 97.14% |
| Uranio RTX 3060 Ti · 1080p | 95.78% | 97.73% | 97.14% |
| Ángela M1 · 2560×1600 | 92.73% | 97.18% | 97.49% |

Before reusing fine ground visibility, the 2° minima were 89.0%, 88.8% and 91.3% respectively. At 45° the Vulkan westbound nose shortfall persists. At tick 2211 Uranio recovered 0.1034 of 0.1134 pixel with zero excess. The wire at 2° still reached only 70.4% on Vulkan with an uncertain reference. Recheck mixed camera pixels, retain the [sleeve control](#changing-sun-azimuth) and keep [3.2a](../docs/plans/native-shadows/qualification.md#contact-and-display-acceptance) open.

### Changing sun azimuth

Run `ctest --test-dir "$build" -V -R '_station_east$'`. The modes `flight-station-aa-5-east` and `flight-station-aa-12-east` use X east and Z south. Transform the pilot into the same basis as the mesh, then recover physical north and east for [turf](render/device/club.inc) and the camera receipt. Check the receipt against the original accepted position on both approaches. A change of renderer axes must preserve the world-space lens and runway pattern.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `4c4a94f5b56e52a0310ea7c6407e444a7bba9ba8ad26122a517761a0447581da`. Each device completed 112 checked draws and matched direct images. At 5° all six compression poses on Primis, Uranio and Ángela exposed the **left main sleeve**. Its footprint was below 0.04 equivalent pixel. Excess reached 27% of the reference on Metal. At 12° west tick 2211 the sleeve lost its isolated reference. An empty mask cannot validate a part.

Apply the same tyre area limits to both mains and to the nose at first nose compression under 5° east light. Require a visible sleeve and nose contribution even before nose compression. Report shortfalls separately. At west tick 2163 the still airborne nose recovered only 84.5% on both Vulkan devices and 85.6% on Metal. The [magnified check](#low-sun-nose-detail) isolates the remaining deficit. The 12° case records occlusion and loss without qualifying contact.

### Low-sun nose detail

Run `ctest --test-dir "$build" -V -R '_station_detail$'`. Pair `flight-station-aa-5-east` with `flight-station-detail-5-east` at 8× magnification on both approaches. Keep the station, sun, full 1024² light map and geometry fixed. Use the [same omissions](#gear-from-the-pilot-station) and compare each full image to direct rendering. The crop includes the projected half-texel footprint plus a 1/128 texel snap guard. This expands the search for excess without dilating the reference mask. Require every changed ground sample to lie inside the crop.

16 December 2026 · VQ-04b-S03/S05 · [Input digest](#regression-evidence) `50c76535593b55fd915e9c519af8d9a26c529bec690621f0f9e5bf93d57a83af`. At eastbound nose compression on Ángela, the original ground reconstruction differed from the CPU by 0.1172 equivalent pixel summed over the magnified runway. Evaluate the local intersection relative to the tracked point and reconstruct the independent ray from the physical Club coordinates in double precision. The error fell to 0.0234, below the unchanged 0.1 limit. Keep this numerical check separate from the tyre contribution.

The westbound nose remains airborne at ticks 2163 and 2166. Its area at 2163 is 0.052 pixel on Uranio and 0.113 on Ángela. The values below are recovered fractions at 8×. At 2211 the agreed half-coverage masks recovered 19/19 and 53/53 pixels respectively. Neither earlier pose has four agreed pixels. The deficit persists with magnification, including on pixels whose centres see only ground.

| Offscreen | 2163 | 2166 | 2211 |
| --- | ---: | ---: | ---: |
| Uranio · Vulkan 1080p | 83.2% | 85.6% | 95.9% |
| Ángela · Metal 2560×1600 | 83.1% | 84.8% | 96.2% |

### Changing the flight light grid

Pair `_station_detail` with `_station_large`. The latter runs `flight-station-aa-2048-5-east` and `flight-station-detail-2048-5-east`. A single 2048² D32 map serves both the aircraft and ground. This increases logical light depth from 4 to 16 MiB. The fine camera remains 1024² and the 2 m light span and 4 m depth range stay fixed. Keep 1024² as the default. This experiment makes no timing claim.

Check both physical and uploaded camera rays against the sampled depth map with independent 0.1 pixel accumulated error limits. Require the larger grid to recover at least 90% of each tyre contribution, including the airborne nose, under the same excess and uncertainty limits. These are resolved areas per pixel. Opposite subpixel errors in one pixel can cancel. Use the [matched ground rays](#matching-ground-rays-before-resolve) to detect these cancellations.

16 December 2026 · [Same inputs as the tail comparison](#isolated-rays-and-triangle-attribution). At west tick 2163, changing only the grid improved nose recovery on the selected light. The improvement does not extend to all poses or to [every self-shadow](#isolated-rays-and-triangle-attribution).

| Offscreen | 1024² · pilot | 2048² · pilot | 1024² · 8× | 2048² · 8× |
| --- | ---: | ---: | ---: | ---: |
| Uranio · Vulkan 1080p | 84.4% | 93.7% | 83.2% | 93.0% |
| Ángela · Metal 2560×1600 | 85.6% | 94.6% | 83.1% | 93.6% |

Primis repeated the 2048² Vulkan result at 1080p. Keep this grid opt-in. The original 1024² mode remains covered, including the failure to recover the airborne nose.

### Matching ground rays before resolve

Run `ctest --test-dir <build> -R '_station_rays$' --output-on-failure`. The [runner](tests/shadows/station_rays.py) replays the west final at 5° east light with the normal pilot lens and both grids. At ticks 2162–2164 only the selected gear blocker leaves the light draw. The six omissions retain the whole eye mesh. First nose compression comes later, at 2211. The initial pose puts the nose outside the fine tile and must receive no credit.

`--audit-rays` adds two RGBA32Uint masks and one R32Uint record to the 1024² fine pass (36 MiB extra attachments, plus readback and CPU copies). Each ground centre retains 256 hard decisions at the shader's actual stratified offsets. A mesh centre stores its role, world position and depth instead. Within the tile, reject changed receivers, darkening after omission, inconsistent bit counts or a difference from the ground loss encoded in the resolved pixel. Verify the full image against a direct draw. Only this diagnostic allocates the masks.

The CPU rasterizes the same positions with continuous triangles. Keep missing, extra, hidden by a mesh centre, wrong receiver and outside-tile samples separate. Compare bit addresses with both device depth maps. Skip near-texel and near-depth ties in the address check only. The [test](tests/shadows/station_rays.py) reports six omitted parts. Only tyres must have visible matches at the three nonzero ticks. For each tyre, require disagreement with the hypothetical reversed bit order, at least 70% matched and at most 20% extra or crossed. The 2048² run must strictly increase matches and reduce false hits against the same reference. This preserves a historical result. Even a tie after improving 1024² would fail. Judge proposed changes to either grid independently against geometry. These checks do not set the [Q03 acceptance limits](../docs/plans/native-shadows/qualification.md#contact-and-display-acceptance).

16 December 2026 · [Input digest](#regression-evidence) `be80be556e949dab050c0adbeb906ac0cb3404c71ee443badf0b0a1608aaa4cc`. Nose tyre at west 2163. One ray covers 1/16,384 output pixel at the selected 8×8 fine rate.

| Offscreen target | 1024² matched / visible | Extra | 2048² matched / visible | Extra |
| --- | ---: | ---: | ---: | ---: |
| Primis and Uranio · Vulkan 1920×1080 | 671 / 841 (79.8%) | 89 | 752 / 841 (89.4%) | 43 |
| Ángela · Metal 2560×1600 | 1,477 / 1,860 (79.4%) | 191 | 1,671 / 1,860 (89.8%) | 86 |

All three targets recovered fewer rays than the resolved-area estimates suggest. Each reference occupies less than 0.12 pixel. The right main also revealed differences between the fine centre and the receiver at an offset. This checks visible runway samples only. Mesh primitive identity and barycentrics, magnified contact, complete lift sequences and display remain open.

Two disposable span trials failed the paired control on Primis and Ángela. Round the guarded square up in 125 mm increments, keeping either the centre of gravity or the projected bounds midpoint. Both selected 1.625 m. At 2048² on Primis the first recovered 797 of 841 nose samples at 2163 but added 64. With the second, increasing resolution at 2164 dropped nose matches from 796 to 794. On Ángela the same change at 2162 increased left tyre extras from 186 to 195. Keep the 2 m control and test grid phase before changing pitch.

## Neutral Stik asset

The lab builds and runs this mode without an engine, import cache or reference capture. After the device build run one of the following commands.

```bash
"$work/vk/render/device/vk/shadow_lab" native/assets/stik.asset asset
"$work/metal/render/device/metal/shadow_lab" native/assets/stik.asset asset
```

[The installation](assets/stik.json) comes from the [stock model sources and owner-supplied engine](../assets/aircraft/ugly-stik-60/README.md). Keep their provenance with the asset. [Authoring and comparison](../tools/shadows/README.md#neutral-stik-authoring) are separate operations. The [reader](presentation/stik_asset.cpp) accepts the single reviewed ORCASST2 file by length and SHA-256 before decoding. The intact roster contains 89 visible mesh nodes, 135 opaque surfaces, 251,158 vertices and 529,092 indices. One additional mesh node carries two normally hidden surfaces. After a strike the hub remains, the blade mesh disappears and the stubs enter both passes. The broken roster has 136 surfaces, 250,072 vertices and 528,006 indices. The asset retains one-sided and double-sided metadata. The diagnostic raster uses flat role colors. No texture, livery or display equivalence is claimed.

Use `shadow_lab native/assets/stik.asset sided` to exercise authored face policy. The `flight` and `flight-north` viewers use this policy automatically. The earlier `asset` control and the offline captures still draw both sides. The [admission check](tests/shadows/asset_admission.py) checks positive orientation at rest and across the matrix tracks by bounding the determinant over all endpoint-column combinations. Only the reviewed Stik is admitted.

Both hosts keep clockwise front faces and disable culling for the 15 double-sided surfaces. The CPU evaluates the sign after projection separately for eye and light. Five contiguous ranges preserve triangle order. The ground draws separately in the camera. The strike, restore and reset paths install the current ranges with the index buffer. Use `--fault=reverse` for a camera winding fault or `--fault=reverse-depth` to reverse only the light pass. Require the corresponding camera and nose-strut errors.

The caller supplies [the displayed angles and wheel travel](presentation/include/stik_asset.hpp). The shared position stream uses the actual hinge axes, including wing dihedral, and signed rotor and wheel phases. Each of 31 linkage nodes has a single independent actuator with 65 uniformly spaced transform samples. Linear interpolation between matrices is an approximation. Relative gear channels use world up expressed in the model and steering frames. The nose spring slides before the strut bows, with surplus travel going into the mount. A pose outside the supported domain preserves the previous output. Crash replacement, blade blur, contact ownership and final camera selection remain outside this asset.

On 13 December 2026, the separate installed Godot comparison on Linux x86-64 measured a worst coordinate difference of 0.12 µm in ten gear poses and a largest vertex distance of 5.79 µm across 72 mixed control poses. The latter includes reverse sweeps and alternating extremes. Four additional broken poses measured at most 1.97 µm per vertex. Assuming horizontal hinge axes had produced a 5.45 mm aileron error. The [test](tests/shadows/stik_asset.cpp) limits those errors to 2 µm per coordinate and 20 µm per vertex respectively. Those bounds apply to these samples.

The [device sweep](render/device/stik_check.cpp) runs 19 scripted submissions with identical C++ positions for the eye and depth passes. Its software raster checks the device with those same vertices. A separate negative control removes the wire only from the depth pass. Linux GCC 13 passed 39 CPU tests under ASan/UBSan and 67 tests with lavapipe and synchronization validation at 1920×1080. Apple M1 Metal offscreen with API validation passed 66 tests each at 1920×1080 and 2560×1600. The Linux runs include the independent motion witnesses. The Metal runs include the stock and landing fixtures without those additional witnesses. These runs establish neither live delivery nor physical display performance.

### Per-surface bounds

The [asset reader](presentation/stik_asset.cpp) records rest and signed displacement extrema per surface. For each displayed pose, multiply both extrema by the channel weight, take the smaller and larger products, and add them in vertex order. Round outwards at each operation. Both the surface transform and the flight rotation use all eight corners and the vertex arithmetic with floating-point contraction disabled. The [flight reader](presentation/stik_stream.cpp) keeps the previous and current extents in the CG-relative map frame. Slots follow the 137 installed surface ordinals, including empty entries for hidden blades or stubs. A redraw preserves both sets. A rejected operation replaces neither.

Before drawing the flight view, require 10 mm of clearance at the sides and depth ends of the 2 m × 2 m × 4 m tile. If a box crosses a limit, check every vertex of that surface before deciding. A missing range or an actual escape fails the view. The [bounds checks](tests/shadows/stik_bounds.cpp) exercise 63 signed poses, mirrored transforms, cap crossings, stale extents, old-only coverage and the exact fallback. [Flight tests](tests/shadows/flight_input.cpp) check compound rotations with flex in both map bases, reset, restore and the same-tick propeller replacement. Endpoint unions cover the two sampled states only. Keep the full redraw for motion between them.

## Ugly Stik comparison

The [exporter](../tools/shadows/export_stik_fixture.gd) observes the stock Jensen Ugly Stik 60 once using the pinned Godot builder. It selects visible shadow casters at full detail, includes the stationary propeller and hub, and applies the existing surface-level material rules. Both device executables consume only the resulting binary. It has no engine dependency. The export is a test input under the [comparison exception](../docs/plans/native-shadows/implementation.md#standalone-build-and-input). Keep it out of game packages.

Use the [repository generation command](../tools/shadows/README.md#stock-stik-comparison-export) first. With `work` still set, pass the absolute fixture path to CMake. Omission skips the stock comparison. The Vulkan tests need the display and validation setup above.

```bash
cmake -S native -B "$work/stik-build" -DCMAKE_BUILD_TYPE=Release \
  -DSHADOW_DEVICE=vk -DSHADOW_VK_TESTS=ON -DSHADOW_STIK_FIXTURE="$work/stock/stik.bin"
cmake --build "$work/stik-build" --config Release
ctest --test-dir "$work/stik-build" -C Release --output-on-failure --no-tests=error
"$work/stik-build/render/device/vk/shadow_lab" "$work/stock/stik.bin" stik --frames="$work/frames"
```

For CPU only, pass the same fixture to a separate `SHADOW_DEVICE=none` build. Check for `stik_positions` and `stik_admission`. Vulkan adds `shadow_vk_stik` and four fault cases. The optional `--frames` argument requires a new absolute directory with an existing parent. It writes numbered binary PPM previews at the build resolution in sRGB from the linear attachment. The aircraft uses diagnostic colors. These previews precede display composition.

### Geometry and controls

The [reader](presentation/stik_fixture.cpp) admits the reviewed 6,364,472-byte capture from Linux x86-64 Godot 4.8-beta2. Payload SHA-256 is `c93a46a065dee6cb4b50649c0fdce7f08824bcc77ef1e0e9381549c98fd9ac52`. A changed engine or model can change this digest. Review the model, manifest, vertex order and controls before accepting another baseline. Eight [malformed and altered inputs](tests/shadows/stik_admission.py) include a rehashed change to an otherwise valid rigid surface.

The header is ASCII `ORCSTIK1` followed by 32 SHA-256 bytes. The little-endian payload starts with two u32 counts for 135 surfaces and ten poses. Each surface stores role, vertex count, index count and relative channel count as u32, followed by XYZ binary32 positions, local u32 triangle indices and one XYZ displacement stream per channel. Each pose supplies four XYZ columns per surface (basis and origin), signed binary32 weights and, for flexible surfaces only, independent GDScript position witnesses. Vertex error must stay below 2 µm per component. This checks CPU reconstruction against the exported arithmetic. It does not measure Godot GPU skinning.

Roles 0–6 cover the airframe, left wheel, right wheel, nose wheel, main structure, nose strut and spring. Role 7 is the lab ground. Check the manifest for source hashes, contact IDs, node paths, channel order and per-surface counts. C++ keeps the original 251,158 vertices and 176,364 triangles. One index buffer and a single position upload per changed pose feed the eye and light passes. The held frame reuses the upload. The lab retains decoded poses for comparison and reads back full attachments, so these runs cannot establish production memory or speed.

### Reading the 19 submissions

- Views 1–4 use both light directions at 45° and 5° above the horizon.
- Views 5–10 move the aircraft across three longitudinal offsets each way, 120 mm above a flat receiver. The 3.6 m view centres the full sweep on the longitudinal bounds, with samples 180 mm apart. These are synthetic samples without an assigned airspeed.
- Views 11–19 compress each main separately by 20 mm, then drive the nose through 42, 43, 44 and 60 mm. Bank 12° with −20° steering and asymmetric gear loads, hold, then release. Outside the moving pass, the lowest vertex is kept 2 mm above the plane. This fixture cannot establish the instant of tyre contact.

The aircraft alone writes a 1024² D32F map with 2 m span and 4 m depth. Ground visibility compares the closest caster with the runway plane at each sampled texel centre. The [independent rasterizer](render/device/stik_check.cpp) scores both missing and extra coverage, depth, visible surface roles, camera depth, submission identity and linear ground RGB. Keep raw ideal-geometry errors alongside results after subpixel snapping and top-left edge ownership. Counts are engineering checks for this specific sample grid. A role with zero light-side hits provides no visibility evidence in that view. The strut must contribute in every view.

In the readback, `missed`, `extra`, `eye_errors`, `depth_errors` and `ground_errors` use the unsnapped projection. The three `snapped_*` counters give the comparison after snapping. For the 3.6 m camera the ground row pitch is exactly 1.6 texels per pixel. The shader resolves row boundaries within 1/4096 texel to the integer row, and the CPU independently evaluates the ratio from millimetres. Preserve both comparisons when evaluating a change.

The test rejects more than 100 ideal-map coverage differences, 200 depth differences over 1 mm or 500 ideal ground pixel differences. After snapping, its limits are 8 map texels, 80 ground pixels and 150 camera identity or depth differences (1.28 mm). The gear check allows at most four errors plus 5% of each role's light-side hits. These tolerances leave room for edge ties on this diagnostic fixture. They carry no production quality or performance guarantee.

Inject one fault at a time with `--fault=wire` (remove just the straight wire section from the light pass), `wheel` (remove the left wheel from the eye), `color` (leave shadowed ground bright) or `stale` (freeze translation). The verifier requires each failure to name its intended cause. See the [landing gates](../docs/plans/native-shadows/stik.md) for real flight, self-shadow, material coverage, damage and device work still required.

### Complete circuit replay

Run the long [direct replay](tests/shadows/flight_circuit.py) separately from timed work. Use `device=metal` on macOS or `device=vk` on Linux with a [device build](#device-test-coverage). The [pose tape](../docs/research/native-shadows-2026-12-16/README.md#replay-inputs) samples every fourth recorded tick. The STIKA1 sequence rebases tick 4588 to zero. It adds a held redraw and a reset to the first sample.

```bash
python3 -B native/tests/shadows/flight_circuit.py "$build/render/device/$device/shadow_lab" \
  native/assets/stik.asset research/native-shadows/stik-circuit-2026-12-16.txt.gz "$device"
```

16 December 2026 · S04/S11 · [Input digest](#regression-evidence) `a567b314cc0b14cd33d9b6614064d5440921c6730bec0e44d1b7c36cd987587c`. Each arm produced 4,035 distinct images. Every pair differed. Hard drew both depth passes per pose and reused them for the hold. Off drew neither. Each hold preserved the last color and each reset restored the first. The table hashes the ordered binary BGRA digests before hold and reset. Compare arms on the same adapter at the same size.

| Device | Hard with runway projection | Off |
| --- | --- | --- |
| Uranio · RTX 3060 Ti · Vulkan 1920×1080 | `5724dcc79ac1afab0c12cf7c4252993881697643ea4e006672b43154ff576a1f` | `38f04ec03fc3349897a155bf1e58f16bb4ddbbcb0b73de4d7607caf827d1a509` |
| Ángela · M1 · Metal 2560×1600 | `05a35bb9e0e47d058a9320e3325d6ac915098ea3dcf194631a300cd1429602bc` | `1ddf8ab23690288c08566255c1e3b2f1c952fe7c37bd043bd54a05f011da23e6` |

Both logs rejected seven changes to disposable copies covering input identity, missing, repeated and equal images, stale reset, extra Off work and adapter identity. This offscreen control detects frozen output and loss of all visible shadow differences. It cannot establish per-part accuracy, performance, physical input or display delivery. Keep the separate occlusion checks below.

### Circuit strut visibility

Run `ctest --test-dir "$build" -V -R 'stik_strut|_strut_circuit'` on a [device build](#device-test-coverage). The [test](tests/shadows/stik_strut.py) pins the decompressed [circuit](../research/native-shadows/README.md) and preserves the original east-light failures. The [CPU probe](tests/shadows/stik_strut.cpp) counts first hits on the nose strut at 1024².

| Beam · pose index | 0 | 768 | 891 | 1629 | 1953 | 2017 | 4034 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| East | 81 | 0 | 0 | 0 | 0 | 0 | 27 |
| North | 142 | 13 | 47 | 133 | 46 | 29 | 0 |

The fuselage and left wing intercept rays in all five empty east views. The isolated part has samples, but none reach it first, even at the tested face centres and 8×8 grid offsets. This establishes occlusion at those samples only. Removing the wire alone changes depth by more than 1 mm at all 195 exposed wire taps across both beams. Device checks require the specific missing-strut failure for all six empty views and matching direct and checked image hashes for the other eight. Keep the strict diagnostic. This test cannot qualify contact detail during motion.

### Landing endpoints

Use the [landing export](../tools/shadows/README.md#landing-endpoints) with the build and validation environment above. Keep the static Stik input enabled to retain the separate wire-only rejection.

```bash
cmake -S native -B "$work/stik-build" -DCMAKE_BUILD_TYPE=Release \
  -DSHADOW_DEVICE=vk -DSHADOW_VK_TESTS=ON -DSHADOW_STIK_FIXTURE="$work/stock/stik.bin" \
  -DSHADOW_LANDING_FIXTURE="$work/landing/stik.bin"
cmake --build "$work/stik-build" --config Release
ctest --test-dir "$work/stik-build" -C Release --output-on-failure --no-tests=error
"$work/stik-build/render/device/vk/shadow_lab" "$work/landing/stik.bin" landing --frames="$work/touchdown"
```

The reviewed Linux x86-64 payload has SHA-256 `5d962b9cb05cd21f1ca5b67c250e94732d63a572992eae4d8b806118356c6ff6`. The 7,561,368-byte `ORCLAND1` file uses the stock surface layout with 24 poses. Each pose begins with a u32 accepted tick, seven binary64 values (CG north, east and down in metres, phase in radians, three signed compressions in metres) and three unloaded binary32 XYZ axle centres. Check each axle against its unloaded centre plus positive world-up compression before drawing. Reuse the independent flexible vertex checks. The runway clips both camera and light rays. No lift correction is applied.

| Run | Weather and direction | First contact tick | Wheel order |
| --- | --- | ---: | --- |
| 1 | Calm east | 2165 | Left, right, nose |
| 2 | Calm west | 2166 | Both mains at 2166, nose at 2213 |
| 3 | [Moving band](../app/data/scenarios/traveling_crosswind_final_v1.json) east | 2160 | Left, right, nose |
| 4 | Moving band west | 2163 | Right, left, nose |

The six poses per run sample the first clearance below or equal to 60 mm, first contact and 3, 12, 48 and 240 ticks later. The camera follows the CG horizontally. A 45° light faces the nose on both headings to expose the strut. Keeping the same world light on the reciprocal leg can hide the entire strut, so these views test visibility under controlled lighting. Use `--fault=strut` to remove the nose strut from just the first contact shadow pass. The camera still draws it.

The card evaluates wheel rotation every tick, presents the accepted endpoint, then updates gear flex. It integrates a diagnostic propeller phase at 240 Hz with opaque blades. Flight uses display cadence and can substitute blurred geometry. The camera, propeller visibility and material appearance here cannot qualify the displayed application frame. The standalone executable has no control over flight acceptance, recording or the simulation clock.

## Opaque mesh admission

Packet 1.1 adds [shadow_cook](tools/cook_scene/mesh.hpp), a CPU library independent of either device. The [tests](tests/shadows/mesh.cpp) pass all 16 shelter frames through a mixture of plain and indexed surfaces and require the same encoded device input byte for byte. The original tape stays frozen. This is a rigid, constant opaque, two-sided profile. Effective materials, UVs, textures, cutouts and deformation remain outside this cook. The [neutral Stik](#neutral-stik-asset) has a separate reader and manifest.

1. Bind an installation generation to an immutable material table. Source material IDs start at 1. Resolve each surface before calling the cook. Unsupported bindings fail admission. Explicit excluded line records retain their surface identity and carry no material or vertex data.
2. Call `encode` on one complete replacement or an empty removal. Supply little-endian f32 or f64 XYZ and optional u16, u32 or nonnegative i32 indices. The 3×4 row-major affine transform bakes coordinates into metres. Parents identify ownership only. The cook checks the original strides, counts, local indices and transformed coordinates before emitting each stream.
3. Call `Installation::apply` on the owner thread. It validates the record, parents, material bindings, ranges and budgets, expands plain draws and checks the resulting f32 triangle areas. A failure throws and leaves the last admitted revision intact. Read the mesh through `find` until its next successful edit. No GPU is involved.
4. Load parents before children and remove children first. Revisions increase strictly per ID, including after removal. Start a fresh installation with a new nonzero generation and reload its complete roster before exhausting revisions or identity space. Never reuse a generation. Old records fail even when the ID and revision fit. The largest u64 revision is reserved.

The record starts with 64 ASCII lowercase SHA-256 digits over all remaining bytes. Its little-endian body holds ASCII `MESH`, version 1, object and parent IDs (u32), revision (u64), edit and surface count (u32), generation (u64). Each surface stores draw, surface ID, material ID, vertex count and source index count (u32), then densely packed XYZ triples (f64) and local indices (u32). Edit 1 replaces, 2 removes. Draw 1 is plain, 2 indexed, 3 an excluded line marker. The digest detects changes. It cannot authenticate the source.

The [I12 limits](../docs/plans/native-shadows/work-packages.md#geometry-admission) apply per object. The lab defaults allow 4,096 live objects, 8,192 distinct identities including removals, 65,536 surfaces, eight million vertices and four million triangles in one installation. Decoded mesh payloads have a 256 MiB resident limit and a 384 MiB replacement peak. Estimated f32 XYZ and u32 upload payloads have a 160 MiB limit. File bytes, allocator overhead and bounded metadata tables are separate. These controls measure payloads only. Production device budgets require an asset inventory.

## Frozen tape profile

The [reader](presentation/scene_v1.cpp) accepts a flat little-endian subset of the [planned scene contract](../docs/plans/native-shadows/implementation.md#in-memory-contract). The [fixture](tests/shadows/fixture.hpp) produces 11,288 bytes with SHA-256 `9ae46f9216665f7b1a4041b629812acc127973cad256aa01c9a6aae9bc808db4`. The device runner verifies this identity before opening a window. The [independent layout test](tests/shadows/admission.py) includes rehashed malformed records. Digests detect changes and do not authenticate external assets.

| Byte offset | Fields in order |
| --- | --- |
| 0 | ASCII `ORCSHDW1`, version 1 and render XYZ convention 1 (u32), total bytes (u64), SHA-256 of both descriptors (32 bytes) |
| 56, 120 | Kind and stride (u32), offset, length and count (u64), SHA-256 of the chunk. Kinds 1 and 2 contain frames and triangles respectively. |
| 184 | 16 × 64 bytes. Epoch, sequence, tick (u64), unit direction toward light (3 × f64), first triangle index and count (u64). First stamp is (1,1,0). |
| 1208 | 126 × 80 bytes. Surface ID and casting bit (u32), three XYZ vertices (9 × f64, metres). First vertex is (−12,0,−12). |

The reader bounds file size before allocation and accepts up to 4,096 frames and 200,000 triangles. Each frame consumes the next nonempty contiguous triangle range. A held tick can advance its sequence. Only a fresh epoch permits a tick reset. No external references, asset graph, scene streaming or installation replacement are encoded.
