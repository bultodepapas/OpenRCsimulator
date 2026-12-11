# Classic cloud body at 1920 × 1080, 11 December 2026

The trial replaces five octaves of procedural noise per daytime sky pixel with one filtered lookup in the existing cloud texture. The stock seed uses an offline C++17 cook. The reference uses the original analytic body and a runtime viewport bake for relief. Both arms use the same threshold, clustering, wind offset, camera and lighting. The radiance pass, solar disc and twilight body retain analytic shading. [Shader](../../../app/render/sky.gdshader) · [Cook and independent numerical checks](../../../tools/clouds/README.md)

## Rendered A/B

Godot 4.8-beta2 (`cafc17a19`) rendered the production sky material with seed 1253 and full-resolution 3D on separate 1920 × 1080 Weston displays. Each arm warmed for 30 draws, then collected 120 viewport GPU samples. The three pairs ran analytic/cached, cached/analytic, analytic/cached. GPU columns are per-arm medians of Godot’s last-reported root viewport time in milliseconds. The API can lag or repeat a reading. The flight results below use separate runs. [Checker](../../../app/tests/check_classic_cloud_body.gd)

| GPU and renderer | Pair 1, analytic → cached | Pair 2 | Pair 3 | Displayed-image comparison |
| --- | ---: | ---: | ---: | --- |
| Megatron, Intel UHD 630, Mesa 25.0.7, Compatibility/OpenGL | 27.982 → 24.361 | 27.911 → 24.697 | 28.193 → 24.607 | Worst mean RGB difference 0.127/255. At least 99.927% of pixels differed by at most four levels in every channel. |
| Uranio, RTX 3060 Ti, Forward+/Vulkan, 60 FPS cap | 0.593 → 0.513 | 0.593 → 0.513 | 0.593 → 0.513 | Worst mean RGB difference 0.127/255. At least 99.925% of pixels met the same threshold. |

The four pairs of images covered the cloud deck, the horizon across a texture seam and two offsets at the sun. The 32 × 32 region centered on the partly occluded sun matched exactly on both GPUs. A deliberately blank texture produced a mean difference above 8/255, confirming that the captured sky used the red channel. The stock tile reached ready with zero viewport bake attempts. On Intel, the median wall interval also fell in each pair, from 31.24–31.95 ms to 27.90–28.30 ms. On NVIDIA it stayed near 25.15 ms in the capped fixture. Both hosts shared their GPU with Frigate. These viewport measurements describe a sky-filled frame and cannot be converted directly to flight FPS.

## Full flights

Uranio ran the `ugly-standard` God Test with the native fixed-wing backend, Forward+/Vulkan, Medium scene detail, automatic graphics, a borderless 1920 × 1080 viewport at 100% scale and a 60 FPS cap. The scenario’s clear-sky control flight (seed 20261110) completed with valid data and zero engine errors. Its first launch took 44.5 s and Fly loading took 20.8 s. Both exceeded their separate screening targets. The cloud comparison uses the classic sky, seed 1253, sky caching enabled and ground caching disabled on both arms. During the pause, the live sky reported seed 1253 in both arms, the viewport producer for analytic and the cooked producer for cached. The live Stik shadow receipt reported automatic selection, seven cooked carriers and 104,237 of 165,768 source triangles. [Shadow quality and redraw measurements](../visual-quality-implementation/VQ-04b/cooked-vehicle-casters.md)

Each classic-sky Stik arm completed with valid data and native physics. These flights explicitly selected the two cloud paths before promotion of the default. The following results use one run per arm and a 60 FPS frame-rate limit.

| Uranio Stik phase | Mean FPS, analytic → cached | 1% low FPS, analytic → cached | p95 frame interval, analytic → cached |
| --- | ---: | ---: | ---: |
| Right circuit | 59.98 → 59.99 | 48.66 → 49.32 | 17.304 → 17.447 ms |
| Climb | 59.99 → 60.00 | 51.33 → 53.40 | 17.323 → 17.700 ms |
| Approach | 60.00 → 60.00 | 52.56 → 52.99 | 17.378 → 17.476 ms |

Both arms reached the 60 FPS cap. The 1% lows rose while p95 frame intervals rose slightly. These flights establish the live selection and show comparable pacing under the cap. God Test recorded complete engine draw coverage, partial GPU-utilization sampling and unverified physical presentation, so these are exploratory results.

**Uranio with the frame cap removed.** A second experiment ran the Stik runway circuit on `40db84505`, first with the default cooked cloud body, then with `OPENRC_CLASSIC_CLOUD_BODY=analytic`. Both runs used native physics, Medium detail, the classic sky with seed 1253, automatic graphics and the default ground and sky cache settings. Both runtime reports confirmed `max_fps=0`, VSync disabled, and 1920 × 1080 at 100% render scale. The live bindings confirmed the intended cloud path in each run.

| Run order and cloud body | Mean FPS | 1% low FPS | p95 frame interval |
| --- | ---: | ---: | ---: |
| 1. Cooked (player default) | 267.45 | 131.32 | 5.325 ms |
| 2. Analytic | 275.86 | 129.19 | 5.005 ms |

Each circuit ran for about 67 seconds at real-time simulation speed with valid data and complete coverage. The analytic run had the higher mean and the cooked run had the higher 1% low. One pair in a fixed order on a shared GPU establishes uncapped engine throughput for these runs. It cannot establish a repeatable whole-flight advantage for either cloud path. The GPU sampler had partial coverage and God Test classified both results as `NOT_QUALIFIED` for hardware performance. The earlier capped figures above used a different circuit phase and ground cache setting. [Uranio benchmark settings](../../../tools/godtest/PERFORMANCE_TOUR.md#prepare-a-standalone-benchmark-container)

Uranio’s stock `drone-hover` God Test also passed with complete rendered coverage and zero engine errors. The multirotor used its GDScript reference physics backend, automatic shadows and a clear sky. It held the requested five simulated seconds at 1.27–1.53 m AGL. The projected-only ION R5 shadow geometry was tested separately in the [shadow mask comparison](../visual-quality-implementation/VQ-04b/cooked-vehicle-casters.md).

On Megatron, loading the full Stik scene crossed the campaign’s 2 GiB available-memory reserve in both God Test and a separate direct launch. The observer stopped the owned processes before a timed circuit. The sky fixture supplies the Megatron timing.

Primis ran the final default on its UHD 630 through the standalone benchmark route, with native fixed-wing physics, Low scene detail, OpenGL Compatibility, 1920 × 1080 at 100% render scale, VSync off, and classic sky seed 1253. An uncapped Stik completed the runway circuit. All cloud overrides were unset. The pause receipt showed a ready cooked tile, zero viewport bake attempts and an active classic-body binding. The host reached 82 °C during the pause and the 80 °C guard stopped the process before the final report. A circuit-only run reached the guard uncapped and again with a 30 FPS cap. God Test marked all three reports incomplete. The analytic circuit was not run, so Primis supplies no matched flight FPS result. [Standalone benchmark procedure](../../../tools/godtest/PERFORMANCE_TOUR.md#prepare-a-standalone-benchmark-container)

## Reproduction and source identity

The final implementation is in `0f515f160`. The timed Intel and NVIDIA sky fixtures used the graphics change applied to `d75432669` with an explicit cloud-body switch. The measured shader has SHA-256 `6907fe50aa2d099850334b09da772f3ead5d497de3009729a6c0499398cb1612`. The compressed stock resource has SHA-256 `676e97921e77d5b584c4dad5ac9cbe20e883b3177e9014b751b8375add93620d`. A clean project loaded the image from the final Linux export and verified its size, format, recipe, seed and all 16,777,216 decoded bytes. A display-backed package check also loaded the shipped shader and cache code and observed the default cooked binding with zero viewport attempts. The 36 canvas, spatial and sky agreement cases passed locally on software OpenGL. The asset adds 13,459,543 source bytes and shares the existing 16 MiB resident tile with other material consumers.

Run the display-backed checker with `--resolution 1920x1080 --script res://tests/check_classic_cloud_body.gd -- --profile-frames=120` under the checked runner. The timed A/B explicitly selected `cached`. A second Vulkan run on Uranio with the final code removed that override and confirmed the stock seed reached the cooked binding. A deliberately incorrect texture exercised the solar, twilight and stale-seed guards. All checks passed. Use `OPENRC_CLASSIC_CLOUD_BODY=analytic` for the comparison flight. [Checked runner](../../tools/shared.md#one-godot-script) · [Cache controls](../../../tools/atmosphere/README.md#cache-lifecycle-and-isolated-experiments-dt-mac-06b-r1)

The offline tool suite passed, including the C++ cook's raw hash, independent numerical reference and failed-write checks. The Linux resource rebuilt byte-for-byte with GCC and the pinned Godot. [Offline suite](../../../research/test-tools.sh) · [Rebuild command](../../../tools/clouds/README.md)
