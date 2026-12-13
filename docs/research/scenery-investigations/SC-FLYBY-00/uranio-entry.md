# First visible SR-71 frame on the Uranio RTX 3060 Ti

**SC-FLYBY S4 · 13 December 2026.** This test repeats the [Primis Club crossing](primis-low.md#rendered-club-crossing) on an AMD Ryzen 5 5500 and NVIDIA GeForce RTX 3060 Ti (8 GiB, Linux driver 620.70.10). The [per-flight measurements](uranio-entry.csv) include the first visible interval, matched controls, whole-event percentiles, draw counts and voice starts.

## First visible frame

| Cache condition | Low, ON / OFF (ms) | High, ON / OFF (ms) |
| --- | ---: | ---: |
| First pair of each preset in the shared-profile series | **651.86** / 33.47 | 16.79 / 16.72 |
| Repeat with the same profile and driver cache | 33.42 / 33.32 | 16.74 / 16.68 |
| Retained profile, new driver cache per process | 33.51 / 33.48 | 16.91 / 16.59 |
| New profile and driver cache per process | **642.77** / 33.34 | 16.65 / 16.44 |

Low reproduced a first-appearance stall twice. Both spikes ended on the first observed visible mesh, with one additional draw and 752 triangles. The pressure voice started later, at tick 3050. The two slow runs still had a whole-event p95 of 33.65 ms, so that percentile alone misses the stall. Clearing only the driver cache while retaining the populated Godot profile did not reproduce it. These measurements identify the affected frame and cache conditions. They do not identify the responsible driver or engine operation.

High showed the 17,224-triangle mesh in one additional draw. Its four ON crossings stayed at or below 17.70 ms throughout the event. On this GPU the entry timings support keeping the encounter available on High with Vulkan and retaining the automatic Low exclusion. Preset, renderer, resolution scale, model and cap changed together. Isolating their individual contributions requires a different comparison.

## What was measured

The eight main launches used two settings. Low matched Primis at 1920 × 1080 output, 75% bilinear 3D scale, Compatibility/OpenGL, and a 30 FPS cap. High used 1920 × 1080 at 100%, Forward+/Vulkan, and a 60 FPS cap. VSync and MSAA were off. Each setting ran ON/OFF/OFF/ON in fresh engine processes sharing the same test user profile and cache. The primary sequence began with empty test directories. Godot and driver caches could persist between launches.

The source and native kernel matched Primis (`fb3fcd5faab8df8a44397694cf0640004a14759d`, Linux kernel binary SHA-256 `87325f511b8c1ac92bdf6f7077041db81890caf4d005afa16f5cfd3ea94dc244`, Godot 4.8 beta 2). The fixed pilot looked north across the stock Club runway in a native Ugly Stik flight, in calm, clear daylight. ON added `--ambient-study=blackbird --ambient-seed=1`. Both arms advanced the uneventful lead-in to tick 2290, then ran the crossing on the regular flight clock. Window size, effective scale, renderer, GPU, detail geometry, frame cap and native backend were checked. The stock Club is frozen to the same revision for comparison.

The observer recorded elapsed wall time between process frames, render-frame advancement, scene draws and primitives, mesh visibility and audio-player state. The entry measurement is the first sample with visible mesh; controls use the nearest simulation tick from the paired ON run. The event summary covers intervals with both endpoints inside ticks 2496–3263. Weston/Xwayland and Dummy audio support renderer and dispatch measurements. Panel scan-out, perceived speaker latency and an uncapped frame rate remain outside this test.

Eight additional launches ran OFF then ON for each preset and each cache condition. The driver-only condition gave each launch a new XDG cache directory while retaining the populated Godot application profile. The fully fresh condition also isolated XDG data and configuration per launch. All 16 completed runs advanced the viewport once per measured interval. Each ON run showed the aircraft for 50 frames on Low or 100 on High and dispatched one voice. The host guard interrupted one additional attempt before the aircraft entered view when a competing build appeared. The table uses its completed retry.

## First-draw preparation

The native pass computes position as route midpoint plus heading times speed and elapsed time. It tests a 19 m bounding sphere against the view and emits pose and coverage in a fixed-size packet. The presenter assigns the mesh and material during setup, then hides the instance until the first positive visibility packet. On Uranio the cold Low frame added one draw and exactly 752 primitives. It took over 19 frame budgets at 30 FPS. The same route, mesh and sound schedule fit one budget at the next launch. [Native pass](../../../../research/native-kernel/src/ambient_passes.hpp) · [Presenter](../../../../app/scenery/ambient/passes.gd)

Godot's pinned GLES3 backend initializes missing shader variants at bind time. A missing specialization triggers synchronous compilation and can also write a program binary to the cache. Lighting, fog and scaled rendering participate in specialization. Vulkan supports preparing pipelines earlier. The earlier profile comparison and this source path explain why a hidden mesh can still stall on its first draw. The frame timer includes compilation, driver work and any cache I/O together. [GLES3 shader binding](https://github.com/godotengine/godot/blob/cafc17a19/drivers/gles3/shader_gles3.h#L172-L205) · [GLES3 scene renderer](https://github.com/godotengine/godot/blob/cafc17a19/drivers/gles3/rasterizer_scene_gles3.cpp#L2437-L2469) · [Godot rendering guidance](https://docs.godotengine.org/en/stable/tutorials/performance/pipeline_compilations.html)

The admitted Blackbird flight now draws the real mesh and material once in a disposable 32 × 32 viewport during loading on Compatibility. It uses the flight environment, sun, internal scale and MSAA. The loading frame draws the sample offscreen without dispatching the event. The presenter releases the viewport after that draw. The same shader preserves the coverage fade, depth occlusion and detailed canopy response. Reducing the triangle count would still leave the first material bind.

The unmodified code also reproduced the hitch in a separate fresh Uranio process during this comparison. Its first visible frame lasted 651.48 ms. Exactly one GLES3 scene-program cache file was written after the lead-in marker. Its modification time fell inside that frame, about 8.5 ms before the frame ended. The same program key was absent from disabled controls. This localizes first-use work more closely than the viewport GPU timer can.

An intermediate build forced a non-swapping draw of all viewports. It removed the crossing spike but held the calling method for 27.41 s, including initial Club rendering. Its total cold startup took 40.4 s versus 39.9 s in the original enabled run. Scheduling the normal loading frame took 1.845 ms on the instrumented candidate. This measures submission setup only. The rendering work still runs during loading. Direct launches that finish setup before a drawable loading frame wait for that draw before reporting ready.

### Rendered crossings after preparation

| Machine and configuration | First frame, ON | Matched OFF | Longest event frame, ON |
| --- | ---: | ---: | ---: |
| Uranio, Low/OpenGL, 30 FPS | 33.30 ms | 33.50 ms | 34.29 ms |
| Uranio, Balanced/OpenGL, 60 FPS | 16.70 ms | 16.45 ms | 17.46 ms |
| Uranio, High/Vulkan, 60 FPS | 16.84 ms | 17.57 ms | 17.69 ms |
| Primis, Low/OpenGL, 30 FPS, crash effects off | 33.29 ms | 33.55 ms | 35.68 ms |

All runs used the frozen Club and native kernel specified above. The fixed snapshot overlaid the two ambient scripts from `8f03fcc5b` and applied its two-line flight-readiness check to the frozen `main.gd`. Uranio started each process with separate, empty application and driver cache directories. Low used the original 752 triangles at 75% scale. Balanced/OpenGL used the detailed mesh at native resolution and 2× MSAA. High/Vulkan used the detailed mesh at native resolution with MSAA off. The Balanced pair exercised scheduled preparation before the direct-launch readiness check landed. The High path skips preparation. Every enabled flight dispatched one pressure voice. [Per-flight measurements and implementation labels](first-draw.csv)

Two earlier scheduled Low runs entered at 33.56 and 33.31 ms. The final Low flight with crash effects disabled entered at 33.30 ms. The final direct-launch checks inspected the preparation viewport when the flight signalled ready. The sample had drawn once and was queued for deletion in both cases. Neither crossing wrote a GLES3 scene-program cache file. Cold startup in the ordinary final run took 40.55 s versus 39.92 s in the original enabled run. The observed difference was 0.63 s in this pair.

On Primis the physical memory guard interrupted earlier Club loads. The completed comparison used crash effects off in both arms and separate copies of prepared Club caches. The Blackbird program was absent before each run. The original enabled build entered at 86.79 ms under those conditions. The previous standard Club comparison remains a separate configuration. Low automatic admission still requires the presenter CPU and residency budgets. [Primis baseline](primis-low.md#rendered-club-crossing)
