# Graphics performance at 1080p

Target: **120 newly rendered frames per second at 1920 × 1080**, or **8.33 ms per frame**, on every supported rendering path. This plan ranks shared rendering costs, records which reductions already ship, and sets the test for the next one. No route is qualified at 120 FPS yet.

A shared saving earns priority only after a second vehicle family exercises it. On lightweight hardware the [automatic policy](../../app/render/auto_graphics_policy.gd) already selects simple ground and trees, projected shadows, reduced effects and a lower 3D scale. Set the scale to 100% explicitly for a native-1080p experiment.

## What already ships

| Change | Current default and how to disable it | Evidence and limits |
| --- | --- | --- |
| Cached classic cloud body | The daytime sky samples a [cooked cloud tile](../../app/render/cloud_shadow_map.gd) (2048² RG16F, 16 MiB resident, at most four seeds). Radiance, twilight and the solar disc stay analytic. A missing or invalid tile falls back to a GPU bake or the analytic shader. Compare with `OPENRC_CLASSIC_CLOUD_BODY=analytic`. | [Sky GPU time fell on two devices; no repeatable flight gain shown](../research/god-test/2026-12-11-classic-cloud-body.md) · [Rebuild](../../tools/clouds/README.md) |
| Layered cloud tiles | Weather skies read the shape and relief of each cloud layer from its noise tile, on every renderer. The cloud shape stays analytic in radiance, in twilight and over the solar disc. Cirrus and layers without a ready tile are always analytic. Compare with `OPENRC_LAYERED_CLOUD_TILES=analytic`. | [`prestorm` sky GPU time fell by 33–51% on three GPUs](../research/god-test/2026-12-23-graphics-options.md#result-layered-clouds) |
| Distant terrain detail levels | The 40 km field loads cooked sectors and lets the viewport pick the level. `OPENRC_HORIZON_LOD=off` restores the full mesh. [Loader](../../app/render/horizon.gd) | [65–70% fewer terrain triangles at 1080p](../research/god-test/2026-12-11-horizon-lods.md) |
| Shared grass sampling | Fixed pilot tone and texture offsets come from [cooked tables](../../app/render/grass_sampling_tables.gdshaderinc). A similar table for fine turf normals failed close-view image tests. | [Four-vehicle measurements](../research/god-test/2026-12-11-grass-sampling.md) · [Rebuild](../../tools/ground/README.md#shared-grass-sampling-constants) |
| Cooked shadow casters | Stock Ugly Stik and ION R5 use [compact mask geometry](../../app/render/cooked_shadow_caster.gd). Particular stock Extra 300 and Corsair builds use an [imported-LOD proxy](../../app/render/aircraft_shadow_proxy.gd). Anything else uses full geometry. `OPENRC_AIRCRAFT_SHADOW_PROXY=full` forces the baseline. | [Mask redraw fell; circuit FPS changes were mixed](../research/visual-quality-implementation/VQ-04b/cooked-vehicle-casters.md) · [Rebuild](../../tools/shadows/README.md#offline-vehicle-caster-cook) |
| Extra 300 flight shell | The [shell](../../app/render/aircraft_flight_shell.gd) batches rigid parts for small views of the Extra 300 Electric only. `--aircraft-flight-shell=off` disables it. | Existing prototype for section 6 |
| FPV tree slots (DR-24-R5) | [Nearby trees](../../app/render/fpv_field_trees.gd) keep stable MultiMesh slots, so few transforms are rewritten. | [Camera-update CPU time fell; whole-flight time is open](../research/drone-racing/2026-12-11-fpv-tree-slots.json) |
| Bounded sun afterimage | The [afterimage](../../app/render/sun/sun_afterimage.gdshader) draws only a bounded area. | [Sun crossing comparison](../research/visual-quality-implementation/VQ-07/flight-pacing-implementation-2026-12-16.md#sun-crossing-optimization) |
| Imported tree grouping | Kept at one batch per asset (`OPENRC_TREE_CELL_SIZE_M=0`). Splitting won in narrow views and lost around the club. | [Ten-view comparison](../research/aaa-geometry-2026-12-20/README.md#uranio-experiment) |

## What to try next

| Order | Experiment | Who benefits | First measurement |
| ---: | --- | --- | --- |
| 1 | Bake one macro layer of the ground near the runway | Full-detail ground, especially low FPV, helicopter and car views | Extra sampler against analytic arithmetic on an integrated GPU |
| 2 | Extend cooked shadow casters to a rotor or other family | Projected shadows on lightweight settings | Full against compact masks with rotors stopped and turning |
| 3 | Fuse the lens veil and ghost passes | Chase, orbit and close-up views toward the sun | Same view toward and away from the sun |
| 4 | Cook a second vehicle flight shell | Detailed vehicles seen from outside | Draw calls by carrier, Extra shell on and off first |
| 5 | Cut lake and rain screen copies | Lake and wet views | Actual copies in a capture with each reader active |
| 6 | Half-resolution cloud pass | RenderingDevice renderers only | Sky-heavy and ground-heavy views |

**Weakest GPU first.** If half-resolution 3D barely changes frame time while render submission is expensive, move the vehicle shell forward. Return to full-detail ground for quality levels that can pay for it.

## 1. Reuse the cloud field across visible sky pixels

The cached body ships for the classic and the layered skies. The open experiment is a half-resolution density pass on a verified RenderingDevice backend, with the solar disc, moon and horizon at full resolution. It can lose in a ground-heavy view, so keep the tile-only path for Compatibility. Check a fixed seed under drift, zoomed edges, cloud-shadow alignment, sunlight through clouds, reflective paint, and the change from pending to ready. [Godot sky passes](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/sky_shader.html)

## 2. Bake the ground quantities that cannot change during flight

- **Macro tone.** Precompute the four world-space noise octaves of [grass_surface.gdshaderinc](../../app/render/grass_surface.gdshaderinc) for a bounded region around the runway. Keep each octave's own footprint fade before combining them, because that is the distant anti-aliasing rule. Keep the analytic path outside the region. Ground and blade roots must keep the same colour.
- **Material packing.** Near photo grass and dirt use six textures ([rc_ground_detail.gdshaderinc](../../app/render/rc_ground_detail.gdshaderinc)). Putting linear roughness in the albedo alpha would leave four. Compare compressed mips, highlights and memory on integrated and discrete GPUs first; alpha can force a larger block format.
- **Far parcels.** Bake a parcel texture only after the macro layer wins alone. Limit it to the parcel band and keep the analytic path for custom layouts.

Check a low FPV pass, a car along the runway, pilot eye level and an elevated view. Preserve runway contrast, track paint, wheel contact and terrain sampling. [Godot GPU guide](https://docs.godotengine.org/en/stable/tutorials/performance/gpu_optimization.html)

## 3. Give each vehicle a cheap shadow silhouette

The [projected shadow](../../app/render/projected_shadow.gd) uses a 256² mask and reuses it while pose, light and moving parts stay within tolerance. A visible receiver still filters it on reused frames.

- Cook one position-and-index caster per rigid moving part and use mask texels as the error unit. Validate contour and coverage over light directions, gear poses and control deflections. Do not use Godot's `ArrayMesh.shadow_mesh`: it needs matching vertex positions across LODs. Unknown customizations keep the full geometry.
- Log triangles per redraw, redraw count, receiver area, and mask and receiver time separately. Prefiltering the mask pays only if saved receiver pixels outweigh the extra pass.
- Test contact, steep bank, low sun, slopes, gear motion, parked and spinning rotors, a held pose and an out-of-view model.
- **High directional shadows are a separate trial.** High requests an 8192² 32-bit atlas with four cascades (256 MiB nominal). Compare the 4096 tier of [shadow_settings.gd](../../app/render/shadow_settings.gd) with cascades and filter fixed. Preserve the near-ground cue used to flare.

## 4. Share the solar-disc visibility calculation between glare passes

[sun_glare.gdshader](../../app/render/landscape_upgrade/sun_glare.gdshader) reads depth at the disc centre and eight surrounding points for every fragment, and lens views draw a second pass for ghosts. Combine both in one shader with the original blend: opacity `g + (1 − g) × v` and matching premultiplied colours, with zero opacity handled explicitly. First confirm that no transparent draw must stay between them. An eye view, which draws only the veil, is the control.

Reducing the nine reads to one value per camera needs engine work in the same viewport. Consider it only if the remaining cost justifies it. Validate an aircraft crossing the sun, tree occlusion, off-screen entry and zoom.

## 5. Partition the scenery where it reduces submitted geometry

Keep the default tree grouping. The [treeline](../../app/render/treeline.gd) already uses sectors and [detailed field trees](../../app/render/field_tree_detail.gd) use 256 m cells. If a new comparison is needed, sweep `OPENRC_TREE_CELL_SIZE_M` over 0, 64, 128 and 256 on a pilot pan, an FPV transit and a car approaching trees. Record colour and shadow submissions, visible primitives and render-thread time. Preserve instance identity, damage visibility, wind-expanded bounds and detail in zoom views.

For grass, first identify the [provider](../../app/render/field.gd) in the capture, then tighten only that one. For merged club props, an indexed mesh could reduce vertex work, but [damage](../../app/scenery/damage_batches.gd) slices contiguous vertex ranges, so a reordered mesh needs that ownership kept. Compare intact and damaged cells.

## 6. Cook distant vehicle meshes by material and moving part

Run the Extra 300 with its shell on and off first. Then try the Avanti S, and next a different family such as the HX-700 with rotors stopped and turning. Reuse the shadow cooker's grouping by moving part. Preserve UV seams, normals, layers, materials and skin overrides, and keep glass and blur separate. Choose the variant from its error in **every active view**: a distant plane can fill the magnifier. Keep the original nodes for inspection, unsupported poses and crashes. Compare silhouettes, switch-point flicker, liveries, night lights and landing gear, and count colour and shadow calls separately.

## 7. Reduce screen copies and secondary draws

- **Lake.** [Water](../../app/render/lake/water.gdshader) reads scene colour and depth even without planar reflection. Try an opaque distant-water material with a baked depth tint, and keep the current shader near the shore. The optional planar view adds a 2× MSAA capture at up to half each axis, capped at 1280 × 720. The update-once probe is the baseline.
- **Rain and lens.** [Rain streaks](../../app/render/lens/rain_streaks.gdshader) read a filtered copy of the scene. Try a streak material that needs no copy. The afterimage and lens use separate canvas layers, which can trigger separate copies; confirm that in a capture with each one active. Scripted runs can disable lens effects by default. [Screen-reading shaders](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html)
- **Magnifier.** It is off by default and disables its viewport when hidden. When on, measure its sky, 2× MSAA and effect on shell choice.

## Model-specific native opportunities

Port one of these to C++ only if CPU samples show it on the critical path.

| Model | Current cost | Candidate and proof |
| --- | --- | --- |
| Ugly Stik linkages | [Five mechanisms](../../app/aircraft/ugly_stik_controls.gd) solve crank closures whenever controls are presented. | Solve only mechanisms whose inputs changed, in one typed call per actor. Invalidate on rebuild, reset, maintenance or rebind. Check rod lengths, branch continuity and three companions. |
| Turbo Lumber suspension | Above a 0.00005 rad change, [cables and springs](../../app/aircraft/timber_visual_motion.gd) clear and rebuild their meshes. | Bake the weights as vertex attributes and send two endpoint displacements, or use blend shapes. Measure hard landings, allocations and p99. Keep the wreck path and expanded bounds. |
| Monster Car 2 rig | [205 non-wheel tracks and four wheel pivots](../../app/vehicles/ground/monster_car_2_model.gd) are sampled per draw. | One native sampler with the same float32 rounding and apply order. Compare every output transform at table edges and clamps. |
| Quad rotor blur | Four [blur discs](../../app/render/propeller_blur.gd) keep full tessellation at any size. | A lower mesh for discs a few pixels wide, with hysteresis. It helps little if transparent pixels dominate. |

## Implementation and proof

1. **Baselines.** Measure the production preset, then 1920 × 1080 output, drawable and 3D size at scale 1.0 with dynamic resolution and frame generation off. Remove the cap and VSync for throughput and check both in the live receipt. Record anti-aliasing, field of view, renderer, driver, physics backend, shadows, weather and power mode. Report upscaled and Retina results separately.
2. **Views.** Replay a stored input and camera sequence: a sky-heavy fixed-wing pass, low helicopter hover, FPV treeline crossing, blimp pan and a car lap. Add a disabled-feature control and one alternate field. Rotor routes and car or airship runs in the current [driver](../../app/debug/godtest_driver.gd) accept only calm, clear Club Field; other routes need their own recording.
3. **Attribution.** Start with the [render probe](../../app/debug/render_probe.gd) and its `@half_res`, `@msaa`, `@shadows` and `@canvas` ablations, and check that each held for the whole sample. Root GPU readings can be stale; use a native capture for single passes. Keep CPU submission and presentation waits apart from GPU time.
4. **Decision.** Use five alternating warmed pairs per view, at least 30 s per arm. Report p50, p95, p99, the share of frames above 8.33 ms, peak memory and paired deltas. Accept a gain that repeats beyond run-to-run noise while controls and visual checks hold.
5. **Reach.** Start with an integrated GPU on Compatibility, an Apple Silicon GPU on its production renderer and a discrete GPU on Forward+. Add another vendor when available. [Renderer coverage](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html)

**Native boundary.** Build arrays and index buffers on workers, publish at the rendering boundary, guard pending work against a scene or seed change, and release resources on teardown. Physics stays at 240 Hz and the [visual clock](../../app/render/shader_clock.gd) stays intact. A RenderingDevice-only experiment needs a working Compatibility path.

**Proposed 120 FPS qualification.** Name the GPU, driver, renderer, quality and vehicle route. On each claimed route, record three warmed 60 s moving runs at thermal steady state. Each uncapped run averages at least 120 newly rendered FPS with at least 99% of intervals at or below 1000/120 ms. Report the longest frame and explicit misses. Check presentation pacing separately on a 120 Hz or faster display. Below target, publish the measured times and the remaining gap.

**Checks.** Reuse the [cloud cache](../../app/tests/test_cloud_shadow_map.gd), [projected shadow](../../app/tests/test_projected_shadow.gd), [vehicle cue](../../app/tests/test_vehicle_shadow_cue.gd), [scenery build](../../app/tests/test_scenery_build.gd) and [horizon](../../app/tests/test_horizon.gd) tests, then compare images in motion on a real GPU.
