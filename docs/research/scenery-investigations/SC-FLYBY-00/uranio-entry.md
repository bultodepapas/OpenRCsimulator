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
