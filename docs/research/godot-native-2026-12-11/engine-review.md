# Where the renderer can block

> The [12 December matrix](review.md#thread-identity) adds independent thread witnesses and a disposable correction in both consumers. Rendered export coverage remains open.

Audit of OpenRC at `e3ab8902` against the [project pin](../../../app/get-godot.sh#L4-L5) and [Godot 4.8 beta 2](https://godotengine.org/download/archive/4.8-beta2/). The engine links below use the full revision `cafc17a192acf67903910a68aeb3c076c0907a4b`. These findings identify synchronization points and conditions for reaching them. The amount of time lost on a given GPU remains an experimental question.

## 1. Determine which thread actually renders

[Calibration](../../../app/render/auto_calibration.gd#L234-L241) and [frame phases](../../../app/render/frame_phases.gd#L144-L155) read `rendering/driver/threads/thread_model == 2`. That choice controls the [50 ms throttle](../../../app/render/auto_calibration.gd#L43-L47) and whether [phase splits are suppressed](../../../app/render/frame_phases.gd#L214-L219). Godot parses [`--render-thread safe` and `separate`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/main/main.cpp#L1533-L1545) before the [project setting fallback](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/main/main.cpp#L2786-L2797). The editor, project manager and builds without threading force shared execution. In separate mode the server [defers post-draw work](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.cpp#L129-L134), including [emission of the signal](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.cpp#L228-L229).

**Gate A.** At startup on the main thread after renderer initialization, log the configured value, command line, active renderer and [`RenderingServer.is_on_render_thread()`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server.cpp#L3595). The [implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.h#L1226-L1237) compares caller and server thread IDs. A false answer from a worker alone proves nothing about the main thread. Cross the two settings with omitted, safe and separate overrides. For every supported rendered case require both consumers to use the observed model. Reject mismatched historical phase attribution. Repeat on resize and restart, and distinguish headless behavior from rendered behavior.

### Reproduced override mismatch

The [thread probe](../../../research/performance/godot-native-2026-12-11/thread_probe.gd) starts the actual phase collector, yields two process frames and checks the caller from the main thread. On the pinned headless Linux build both runs completed successfully. The final column evaluates the calibration predicate with synthetic times 110,000 and 100,000 µs. No timing getter was invoked to obtain that column.

| CLI override | Project value | Caller is on render thread | Calibration says separate | Phase metadata says separate | Would poll again after 10 ms |
| --- | ---: | --- | --- | --- | --- |
| `safe` | 1 | yes | no | no | yes |
| `separate` | 1 | no | no | no | yes |

The second launch also emitted the engine's experimental-mode warning. The override changes thread identity while both decisions still follow the project. In a rendered session this combination could remove the throttle and allow an invalid phase split. Headless has no display timing evidence. Recheck the two consumers on a rendered export before attributing any historic frame result to this mechanism.

```bash
set -eu
OUT=$(mktemp -d)
export XDG_DATA_HOME="$OUT/data"
for mode in safe separate
do
  python3 tools/godot/run_checked.py --out-dir "$OUT/$mode" --timeout 40 \
    --require-text THREAD_OBSERVATION -- "$(app/get-godot.sh)" --headless --path app \
    --audio-driver Dummy --render-thread "$mode" \
    --script "$PWD/research/performance/godot-native-2026-12-11/thread_probe.gd"
done
```

## 2. Separate measurement overhead from drawing

[God Test](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/debug/godtest_driver.gd#L1263-L1270) calls [sample](../../../app/render/frame_diagnostics.gd#L117-L146). With a valid enabled viewport there are three timing reads. The [lease](../../../app/render/render_timing_lease.gd#L26-L47) coordinates enabling measurements. [Calibration](../../../app/render/auto_calibration.gd#L146-L155) independently reads GPU time and only requests [CPU plus setup](../../../app/render/auto_calibration.gd#L267-L273) for a positive finite GPU reading.

| Operation | What the pinned engine does |
| --- | --- |
| Viewport CPU or GPU | [Both getters](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.h#L814-L815) expand through [`FUNC1RC`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/server_wrap_mt_common.h#L153-L165). An [off-server caller](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.h#L116-L119) submits a [synchronous command](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/templates/command_queue_mt.h#L245-L250), [enters a wait](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/templates/command_queue_mt.h#L135-L147) and [waits for queue progress](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/templates/command_queue_mt.h#L215-L221). On the server thread the wrapper flushes pending commands before calling directly. The pair can impose two round trips. Neither wait duration is a GPU timer. |
| Frame setup CPU | [Direct member read](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.cpp#L232-L234). Counting a third command-queue wait overstates the mechanism. The code also provides no atomic snapshot of all three readings. |
| Draw and video memory counters | [Performance monitor dispatch](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/main/performance.cpp#L277-L288) uses [rendering information](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.cpp#L307-L325). Measure this path independently before treating it as a neutral baseline. |

**Gate B.** Lock route, resolution, cap, VSync, warm-up and profile. Randomize paired runs within each active thread model. Start with production and an externally timed interval trace. Add counters without a lease, then a lease without polling, setup alone, each viewport getter alone and both together. Compare the pair at 50 ms and every interval, then enable both clients together. Record wall duration per getter, poll counts, omitted samples, frame interval tails and calibration decisions. Keep raw intervals even when timing is invalid. [Headless sampling](../../../app/render/frame_diagnostics.gd#L215-L220) cannot settle this comparison.

If a polling penalty survives coalescing, test one outstanding [render-thread callable](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server_default.h#L1230-L1237) publishing a bounded read-only result per viewport generation. The callback can run inline. Never hold a lock across submission, touch scene nodes there or make the producer wait for the consumer. Require zero stale-generation deliveries and no hang on viewport destruction, resize or shutdown before considering an engine patch.

## 3. Verify sample identity before correlating a hitch

The server stores [begin and end markers](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_viewport.cpp#L1710-L1729) by viewport and [returns differences](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_viewport.cpp#L1591-L1602). A positive value alone cannot identify a fresh draw. RenderingDevice [retrieves results and swaps timestamp arrays before assigning the frame index](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_device.cpp#L8331-L8340). Validate any use of the [reported frame index](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_device.cpp#L9086-L9105) against tagged submissions.

**Gate C.** In a diagnostic build carry a unique draw ID and viewport generation through paired markers and delayed results. Exercise a deliberately skipped draw, a second viewport and viewport recreation. Report missing, duplicate, late and mismatched results separately. Only correlate complete matched pairs. Follow the [engine accounting rule](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/RenderingServer.xml#L4164-L4178) for render CPU by including all drawn viewports and setup once. Root timing alone omits separate viewport timings. It cannot establish which internal passes ran or when the image reached the display.

For a Vulkan trace, keep GPU intervals in their native clock domain unless synchronization is available. If [calibrated timestamps](https://docs.vulkan.org/refpages/latest/refpages/source/vkGetCalibratedTimestampsKHR.html) are available, record the chosen domains, calibration pairs and `pMaxDeviation` in ns. Capture again at the end. Leave order ambiguous where uncertainty overlaps the separation. A frame ID links work but cannot transform clocks. Keep backend-specific calibration separate for Metal and Compatibility.

## 4. Trace skyline source misses to the backend

[Source lookup](../../../app/render/sun/skyline.gd#L94-L118) can call `surface_get_arrays` for each eligible surface. [ArrayMesh](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/mesh.cpp#L1871-L1874) and [PrimitiveMesh](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/3d/primitive_meshes.cpp#L171-L178) reach [surface retrieval and decoding](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_server.cpp#L1720-L1723).

- **RenderingDevice.** [Mesh storage](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/storage_rd/mesh_storage.cpp#L671-L713) reads vertex data and can also retrieve attributes, skinning, indices, LOD indices and blend shapes. For each buffer reaching the [synchronous transfer path](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_device.cpp#L1372-L1394), the engine stages a copy, invokes [`_flush_and_stall_for_all_frames`](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/rendering_device.cpp#L8557-L8567), maps and copies. A C++ port calling the same getter keeps this dependency. The [asynchronous buffer API](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/RenderingDevice.xml#L70-L89) requires a buffer and delayed result handling. It cannot directly replace the mesh getter.
- **MultiMesh.** [OpenRC](../../../app/render/sun/skyline.gd#L201-L216) limits the instance work by visibility but reads `mm.buffer` first. [RD storage](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/storage_rd/mesh_storage.cpp#L2213-L2232) copies the full instance payload from a CPU cache if available and otherwise requests device data. A buffer access count is insufficient evidence of GPU transfers.
- **Compatibility.** [Surface retrieval](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/storage/mesh_storage.cpp#L617-L642), [instance retrieval](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/storage/mesh_storage.cpp#L2133-L2154) and [GL buffer access](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/storage/utilities.cpp#L123-L148) follow another path. Measure driver waits separately. Do not extrapolate RD stalls to GL.

**Gate D.** Count unique mesh IDs, surfaces, cache hits, bytes copied, actual device reads, flush durations and join time separately on cold field construction, initial eye, completed eye revisited and interrupted rebuild. Keep the same geometry and optics. Compare a fixture supplied with identical CPU geometry against the original lookup. Require matching skyline bins and visibility, fewer measured waits and no unacceptable increase in load time or peak memory. Only then price a bounded field-owned source cache. Restrict worker migration to detached arithmetic, consistent with the [thread safety guide](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html#rendering).

## 5. Test the cost that can remain after the optics fix

[Quad](../../../app/vehicles/multirotor/multirotor_scene.gd#L380-L385) and [ground](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/app/vehicles/ground/ground_scene.gd#L456-L458) use the [synchronous field builder](../../../app/render/field.gd#L115-L128). The [staged alternative](../../../app/render/field.gd#L132-L155) is distinct. [Field collection](../../../app/render/field.gd#L389-L421) traverses eligible MeshInstance3D nodes without consulting camera optics and checks the time budget after a capture. [Capture](../../../app/render/sun/skyline.gd#L124-L132) attaches sources to meshes. Only [touched sources](../../../app/render/sun/skyline.gd#L217-L229) enter the [completion cleanup](../../../app/render/sun/skyline.gd#L63-L89).

A [lens returns before stepping](../../../app/render/landscape_upgrade/sun_glare.gd#L237-L254). Lens-only use can therefore retain captured sources while meshes remain alive. Switching mid-build can defer reaping a completed worker until another eye update or [teardown](../../../app/render/landscape_upgrade/sun_glare.gd#L66-L69). [Joining](../../../app/render/sun/skyline.gd#L146-L149) remains necessary under the [pool contract](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/WorkerThreadPool.xml#L61-L72). These are lifetime risks. A persistent leak has yet to be demonstrated.

**Gate E.** Extend [skyline tests](../../../app/tests/test_sun_skyline.gd#L105-L124) with lens-only startup, eye to lens during work, return to pilot, 1.99 m and 2.01 m displacement, same-pose field replacement and exit. Track retained bytes per unique mesh, first-switch latency, task starts and reaps, and field generations. Require zero lens-triggered starts, zero outstanding work after teardown, no reuse across incompatible fields and no deletion of another owner's cache. Reject savings that merely shift a long stall into the first pilot switch.

## Skyline lifetime across lens and eye switches

Two runs of the [lifetime probe](../../../research/performance/godot-native-2026-12-11/skyline_lifetime.gd) produced identical counts on Linux x86-64, OpenRC `e3ab8902` and Godot `4.8.beta2.official.cafc17a19`. The checked parser and headless execution passed with warnings treated as errors. Each case uses a fresh field, a 1.6 m camera, a 1 m box and a 4 m subdivided box. Both qualify for [capture](../../../app/render/sun/skyline.gd#L124-L132). Only the tall box passes the [eye-height filter](../../../app/render/sun/skyline.gd#L221-L229).

| Observation | Meshes with source metadata | Vertices | Indices | Worker state |
| --- | ---: | ---: | ---: | --- |
| Preload and 60 consecutive lens calls | 2 | 888 | 4,392 | No skyline |
| One eye call, then 60 lens calls with a frame yield each | 2 | 888 | 4,392 | First task completed and still held at the final check |
| Resume eye at the same position until completion | 1 | 24 | 36 | Four task IDs seen in total, none outstanding |
| Separate run exiting glare directly from the interrupted lens state | 2 | 888 | 4,392 | Task reaped on exit |

The tall box has 864 vertices and 4,356 indices. Its 1,452 triangles and 864 vertices account for 2,316 [planned samples](../../../app/render/sun/skyline.gd#L247-L261), consistent with four batches at [600 samples per step](../../../app/render/landscape_upgrade/sun_glare.gd#L29-L32). The [lens branch](../../../app/render/landscape_upgrade/sun_glare.gd#L237-L254) bypasses stepping. [Completion](../../../app/render/sun/skyline.gd#L63-L89) clears touched metadata. [Glare exit](../../../app/render/landscape_upgrade/sun_glare.gd#L66-L69) joins work. After each scene was freed and the probe dropped its strong references, [both weak references](../../../research/performance/godot-native-2026-12-11/skyline_lifetime.gd#L17-L26) were empty on the next frame. **This fixture shows delayed cleanup and selective source retention. It provides no evidence of a persistent mesh leak.**

The [probe](../../../research/performance/godot-native-2026-12-11/skyline_lifetime.gd#L66-L123) calls the prior directly with an explicit optics flag. It checks completion only at the end of the interrupted interval. The instant the task finished is unknown. Counts describe logical array contents and task IDs. Measuring actual memory, GPU waits and the first pilot switch on the Club field remains necessary before changing the preload policy.

### Reproduce the lifetime check

Run from the repository root after [project import](../../TOOLS.md#developer-setup) on a standalone Linux host. The probe characterizes this revision. Update its expected observations when changing the lifetime policy.

```bash
set -eu
engine="$(app/get-godot.sh)"
scratch="$(mktemp -d)"
export XDG_DATA_HOME="$scratch/data"
probe="$PWD/research/performance/godot-native-2026-12-11/skyline_lifetime.gd"
python3 tools/godot/run_checked.py --out-dir "$scratch" --timeout 60 --warnings-as-errors -- \
  "$engine" --headless --path app --audio-driver Dummy --check-only --script "$probe"
python3 tools/godot/run_checked.py --out-dir "$scratch" --timeout 60 --warnings-as-errors \
  --require-text SKYLINE_LIFETIME_OK -- \
  "$engine" --headless --path app --audio-driver Dummy --script "$probe"
```
