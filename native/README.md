# Standalone shadow lab

VQ-04b-S00/S01/S03/S04/S05/S07/S11. Run the [shelter experiment](../docs/plans/native-shadows/first-slice.md) independently of Godot. The simulator still uses [its own renderer and settings](../docs/plans/shadows.md). This executable accepts a procedural tape or an [offline Stik capture](#ugly-stik-comparison) and owns its own window. It has no flight session, installed model loader or Metal backend.

## Build and run

Use CMake 3.24+, C++20, OpenSSL 3 Crypto and Python 3.9+. For Vulkan add Vulkan 1.3 headers including Vulkan-Hpp, the loader, a driver with dynamic rendering and presentation, GLFW 3.3+, glslangValidator and spirv-val. On Ubuntu 24.04 the CPU packages are `build-essential cmake libssl-dev python3`. Add `libvulkan-dev libglfw3-dev glslang-tools spirv-tools vulkan-validationlayers` for the device tests. For Linux software testing add `mesa-vulkan-drivers xvfb xauth`. Use a separate build directory per backend.

The build consumes system packages. No dependency sources, driver binaries, shaders compiled by third parties or textures are vendored. Keep the lab outside game packages. Before distributing a build, review the linked versions and retain applicable notices, including OpenSSL (Apache-2.0), GLFW (Zlib) and Vulkan headers and loader (see each installed package's license files).

From the repository root, run the CPU suite without a graphics SDK.

```bash
set -eu
work="$(mktemp -d)"
cmake -S native -B "$work/cpu" -DCMAKE_BUILD_TYPE=Release -DSHADOW_DEVICE=none
cmake --build "$work/cpu" --config Release
ctest --test-dir "$work/cpu" -C Release --output-on-failure --no-tests=error
```

The 25 default cases cover [publication](#bounded-publication), writing, ray hits, binary round trip, flattening the roof, malformed inputs, [paired run admission](../tools/shadows/README.md#native-pair-admission) and M01–M17 from the [reviewed vectors](../research/native-shadows/math-vectors.json). The [other reference programs](../research/native-shadows/README.md) run separately. For GCC sanitizer checks use a fresh CPU directory with `-DCMAKE_CXX_FLAGS="-O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer -no-pie"` and run CTest with `ASAN_OPTIONS=detect_leaks=0`.

Continue in the same shell on a display supporting an opaque 1920×1080 surface. The example uses a single-configuration generator. The shader paths refer to this build tree.

```bash
cmake -S native -B "$work/vk" -DCMAKE_BUILD_TYPE=Release -DSHADOW_DEVICE=vk -DSHADOW_VK_TESTS=ON
cmake --build "$work/vk" --config Release
export VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation
export VK_LAYER_ENABLES=VK_VALIDATION_FEATURE_ENABLE_SYNCHRONIZATION_VALIDATION_EXT
ctest --test-dir "$work/vk" -C Release --output-on-failure --no-tests=error
cmp "$work/cpu/shelter.bin" "$work/vk/shelter.bin"
"$work/vk/render/device/vk/shadow_lab" "$work/cpu/shelter.bin" split
```

For a virtual X display prefix each display command with `xvfb-run -a -s '-screen 0 1920x1080x24'`. Check the printed adapter. A software driver exercises API, raster and readback correctness only. The lab picks the first eligible queue. Unavailable display or device prerequisites can return 77. A device suite requires the requested execution and fails on skips, wrong diagnostics or reported validation hazards.

## Bounded publication

The [single-owner C++ handoff](presentation/include/handoff.hpp) and [Q17/Q29 controls](tests/shadows/handoff.cpp) exercise a detached 64-part actor. Call `checkpoint` on initialization, reset or restore. Pass the final session decision to `commit` in operation order. A refused operation leaves the current presentation valid. A conflict, unverifiable repeat or gap suspends publication until a fresh checkpoint. The last four operations retain their full incident lists for duplicate verification. A separate four-event ring allows contiguous recording through `next` and `acknowledge`. An expired reader loses its recording claim even when a complete current snapshot is available.

Use `present` after final pose, view and light selection. Only the owner leases immutable snapshots via `acquire`. Two outstanding leases can span a restore. Release each stamp once after the final read. Process the returned retry immediately, including during pause. Check `update` before submission and acknowledge the actual queued write with `queued`. A skipped sequence or fresh epoch requires a full rebuild. Contiguity alone gives no guarantee of compatible assets or light projections.

These are synthetic controls for the publication contract. They carry pose and view identities, a census and a diagnostic phase. The live session, complete scene data, ordered persistent recording, worker synchronization and device submission are separate integration work.

## What to inspect

Each positive shelter arm submits 19 views across 16 frames. A single slot waits for a fence before reading back pixel samples and reusing the resources. A semaphore per swap image orders presentation. The output identifies the adapter, input digest, epoch, sequence, tick, view, image and triangle draw counts. Each `pX,Y` reports the checked surface ID, red channel, world-map centre depth and final visibility. The checks compare all linear RGB channels, surface and submission stamp. A successful present call establishes only that presentation was queued.

| Mode | Expected coverage |
| --- | --- |
| `off`, `dark` | Zero shadow maps or shadow draws. Unit direct light or no beam. Emission remains red. |
| `hard`, `pcf` | One 1024² D32F map. At the narrow-view edge pixel (960,157) the hard result is 0 and bilinear comparison filtering gives 0.375. |
| `split`, `half` | Hard world and 512² D32F wing maps. Multiply binary visibility, apply strength once, then add ambient. At half strength the runway beneath both blockers gives 0.625. Skip the wing pass on frames 13 and 14 (one-based). |
| `undersized` | A 1 m tile cannot contain the wing. Keep both triangles in the world pass and use the world-only receiver throughout. |

Use `hard --fault=allocation`, `pipeline`, `readback` or `flip` as separate fault values. Use `split --fault=omit` to remove the wing contribution after its world draws have been withdrawn. CTest checks the intended failure message and exit status for each.

Light space uses U = (Ly, −Lx, 0), V = +Z, depth = 0.5 − dot(P,L)/128. The world covers ±16 m on both axes and ±64 m along L. Reject geometry outside the padded volume. The normal wing tile covers 3 m centred on the projected vertices with at least two texels of guard on each side. The shader corrects the receiver reference at each tap for **horizontal** surfaces. The comparison margin of 0.000002 is specific to this fixture. The 5° frame extends the runway to x = −48 m and translates the eye. Unit direct light is held fixed to isolate coverage. This does not calibrate sky brightness, bias for real models, frame rate or display latency.

## Ugly Stik comparison

The [exporter](../tools/shadows/export_stik_fixture.gd) observes the stock Jensen Ugly Stik 60 once using the pinned Godot builder. It selects visible shadow casters at full detail, includes the stationary propeller and hub, and applies the existing surface-level material rules. The Vulkan executable consumes only the resulting binary. It has no engine dependency. The export is a test input under the [comparison exception](../docs/plans/native-shadows/implementation.md#standalone-build-and-input). Keep it out of game packages.

Use the [repository generation command](../tools/shadows/README.md#stock-stik-comparison-export) first. With `work` still set, pass the absolute fixture path to CMake. Omission keeps the original shelter suite. The Vulkan tests need the display and validation setup above.

```bash
cmake -S native -B "$work/stik-build" -DCMAKE_BUILD_TYPE=Release \
  -DSHADOW_DEVICE=vk -DSHADOW_VK_TESTS=ON -DSHADOW_STIK_FIXTURE="$work/stock/stik.bin"
cmake --build "$work/stik-build" --config Release
ctest --test-dir "$work/stik-build" -C Release --output-on-failure --no-tests=error
"$work/stik-build/render/device/vk/shadow_lab" "$work/stock/stik.bin" stik --frames="$work/frames"
```

For CPU only, pass the same fixture to a separate `SHADOW_DEVICE=none` build. Check for `stik_positions` and `stik_admission`. Vulkan adds `shadow_vk_stik` and four fault cases. The optional `--frames` argument requires a new absolute directory with an existing parent. It writes numbered 1920×1080 binary PPM previews in sRGB from the linear attachment. The aircraft uses diagnostic colors. These previews precede display composition.

### Geometry and controls

The [reader](presentation/stik_fixture.cpp) admits the reviewed 6,364,472-byte capture from Linux x86-64 Godot 4.8-beta2. Payload SHA-256 is `c93a46a065dee6cb4b50649c0fdce7f08824bcc77ef1e0e9381549c98fd9ac52`. A changed engine or model can change this digest. Review the model, manifest, vertex order and controls before accepting another baseline. Eight [malformed and altered inputs](tests/shadows/stik_admission.py) include a rehashed change to an otherwise valid rigid surface.

The header is ASCII `ORCSTIK1` followed by 32 SHA-256 bytes. The little-endian payload starts with two u32 counts for 135 surfaces and ten poses. Each surface stores role, vertex count, index count and relative channel count as u32, followed by XYZ binary32 positions, local u32 triangle indices and one XYZ displacement stream per channel. Each pose supplies four XYZ columns per surface (basis and origin), signed binary32 weights and, for flexible surfaces only, independent GDScript position witnesses. Vertex error must stay below 2 µm per component. This checks CPU reconstruction against the exported arithmetic. It does not measure Godot GPU skinning.

Roles 0–6 cover the airframe, left wheel, right wheel, nose wheel, main structure, nose strut and spring. Role 7 is the lab ground. Check the manifest for source hashes, contact IDs, node paths, channel order and per-surface counts. C++ keeps the original 251,158 vertices and 176,364 triangles. One index buffer and a single position upload per changed pose feed the eye and light passes. The held frame reuses the upload. The lab retains decoded poses for comparison and reads back full attachments, so these runs cannot establish production memory or speed.

### Reading the 19 submissions

- Views 1–4 use both light directions at 45° and 5° above the horizon.
- Views 5–10 move the aircraft across three longitudinal offsets each way, 120 mm above a flat receiver. The 3.6 m view centres the full sweep on the longitudinal bounds, with samples 180 mm apart. These are synthetic samples without an assigned airspeed.
- Views 11–19 compress each main separately by 20 mm, then drive the nose through 42, 43, 44 and 60 mm. Bank 12° with −20° steering and asymmetric gear loads, hold, then release. Outside the moving pass, the lowest vertex is kept 2 mm above the plane. This fixture cannot establish the instant of tyre contact.

The aircraft alone writes a 1024² D32F map with 2 m span and 4 m depth. Ground visibility compares the closest caster with the runway plane at each sampled texel centre. The [independent rasterizer](render/device/vk/stik_check.cpp) scores both missing and extra coverage, depth, visible surface roles, camera depth, submission identity and linear ground RGB. Keep raw ideal-geometry errors alongside results after subpixel snapping and top-left edge ownership. Counts are engineering checks for this specific sample grid. A role with zero light-side hits provides no visibility evidence in that view. The strut must contribute in every view.

In the readback, `missed`, `extra`, `eye_errors`, `depth_errors` and `ground_errors` use the unsnapped projection. The three `snapped_*` counters give the comparison after snapping. For the 3.6 m camera the ground row pitch is exactly 1.6 texels per pixel. The shader resolves row boundaries within 1/4096 texel to the integer row, and the CPU independently evaluates the ratio from millimetres. Preserve both comparisons when evaluating a change.

The test rejects more than 100 ideal-map coverage differences, 200 depth differences over 1 mm or 500 ideal ground pixel differences. After snapping, its limits are 8 map texels, 80 ground pixels and 150 camera identity or depth differences (1.28 mm). The gear check allows at most four errors plus 5% of each role's light-side hits. These tolerances leave room for edge ties on this diagnostic fixture. They carry no production quality or performance guarantee.

Inject one fault at a time with `--fault=wire` (remove just the straight wire section from the light pass), `wheel` (remove the left wheel from the eye), `color` (leave shadowed ground bright) or `stale` (freeze translation). The verifier requires each failure to name its intended cause. See the [landing gates](../docs/plans/native-shadows/stik.md) for real flight, self-shadow, material coverage, damage and device work still required.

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

## Frozen tape profile

The [reader](presentation/scene_v1.cpp) accepts a flat little-endian subset of the [planned scene contract](../docs/plans/native-shadows/implementation.md#in-memory-contract). The [fixture](tests/shadows/fixture.hpp) produces 11,288 bytes with SHA-256 `9ae46f9216665f7b1a4041b629812acc127973cad256aa01c9a6aae9bc808db4`. The device runner verifies this identity before opening a window. The [independent layout test](tests/shadows/admission.py) includes rehashed malformed records. Digests detect changes and do not authenticate external assets.

| Byte offset | Fields in order |
| --- | --- |
| 0 | ASCII `ORCSHDW1`, version 1 and render XYZ convention 1 (u32), total bytes (u64), SHA-256 of both descriptors (32 bytes) |
| 56, 120 | Kind and stride (u32), offset, length and count (u64), SHA-256 of the chunk. Kinds 1 and 2 contain frames and triangles respectively. |
| 184 | 16 × 64 bytes. Epoch, sequence, tick (u64), unit direction toward light (3 × f64), first triangle index and count (u64). First stamp is (1,1,0). |
| 1208 | 126 × 80 bytes. Surface ID and casting bit (u32), three XYZ vertices (9 × f64, metres). First vertex is (−12,0,−12). |

The reader bounds file size before allocation and accepts up to 4,096 frames and 200,000 triangles. Each frame consumes the next nonempty contiguous triangle range. A held tick can advance its sequence. Only a fresh epoch permits a tick reset. No external references, asset graph, scene streaming or installation replacement are encoded.
