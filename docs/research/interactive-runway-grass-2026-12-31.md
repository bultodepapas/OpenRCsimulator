# What can the pilot see in the grass during takeoff?

**31 December 2026 · L11a-R5.** Source review at `dea0572e7`, retained images, published work and projection estimates for the [interactive runway grass experiment](../plans/grass-quality.md#interactive-runway-grass). The design study predates implementation. For the first rendered checks see [the implementation follow-up](#implementation-follow-up).

**The two camera positions call for different detail.** In the [historical pilot frame](menu-investigations/UI-06b/captures/flight-runway-en.png) the entire aircraft is small beyond the fence. In the [1080p chase frame](ground-surface-rework/club-runway-uranio.jpg) the wheel silhouettes meet an uninterrupted stretch of textured turf. The [later field review](dynamic-lighting/field-review-2026-12-29.md#meadow-lighting) also separates the taller meadow plants from the strip. None of those stills can show whether bending reads in motion.

## Scale from the actual cameras

The [Club field](../../app/data/fields/default.json) has a 100 × 12 m runway at north 9–21 m, east −50 to +50 m. The pilot's eye is at north 0, east 0, height 1.7 m. [Eastbound line-up](../../app/physics/ground_start.gd) puts the CG 3 m inside the west end. On a [historical Stik takeoff card](flight-test/FT-04/jensen-das-ugly-stik-60/profile.md) ground roll was 14.7 m. Applied to that start, it would put liftoff around east −32.3 m, well before the plane passes the pilot. Capture the actual release tick on the new run. A patch near midfield alone could miss the entire roll.

Use the [pilot camera projection](../../app/render/pilot_camera.gd). At height H pixels and vertical field of view F, focal length in pixels is `f = H / (2 tan(F/2))`. A small face-on length L at centre-frame distance d spans about `f L / d` pixels. These examples use H = 1080 and the [50° pilot setting](../../app/render/camera/camera_settings.gd) unless indicated. They compare a 20 × 3 mm leaf and a 24 mm tyre width. Each dimension is shown face-on for scale. Real orientation, occlusion, zoom and internal resolution matter.

| View or point on the strip | Distance | Leaf height | Leaf width | Tyre width |
| --- | ---: | ---: | ---: | ---: |
| Pilot to eastbound start | 49.36 m | 0.47 px | 0.07 px | 0.56 px |
| Pilot to example liftoff | 35.65 m | 0.65 px | 0.10 px | 0.78 px |
| Pilot to centreline abeam | 15.10 m | 1.53 px | 0.23 px | 1.84 px |
| Pilot to nearest cut edge | 9.16 m | 2.53 px | 0.38 px | 3.03 px |
| Nominal chase boom, 55° | 5.65 m | 3.67 px | 0.55 px | 4.41 px |
| Low inspection shot | 2.00 m | 11.58 px | 1.74 px | 13.90 px |

The [chase rig](../../app/render/camera/chase_view.gd) starts with 3.5 spans of horizontal offset and 0.35 times that in height. The [Stik](../../app/data/aircraft/jensen_ugly_stik_60.json) spans 1.524 m. The boom estimates distance to its target. Measure wheel depth in the real frame. At native 4K these pixel spans double. Even then the line-up leaf is narrower than 0.15 px. For the near edge, a 40 mm verge blade can reach about 5 px high at 1080p. The useful geometry can sit well in front of the aircraft.

At 1080p, the proposed 1.5 px height and 0.2 px width limits imply a face-on range of `min(f × 0.020 / 1.5, f × 0.003 / 0.2) ≈ 15.4 m` for the example blade. Even the full 1.98 m jet cannot reach such blades from the example liftoff point. This predicts a gap in the unzoomed pilot shot. See the [pilot view decision](../plans/grass-quality.md#pilot-view-decision) for the comparison that could resolve it.

## Why the wash can disappear

Ultra already sends an aft jet from the [interpolated propeller](../../app/main.gd) to the [shared flow shader](../../app/render/rotor/surface_wash.gdshaderinc). Its maximum axial extent is 13 radii, about 1.98 m for the Stik's 0.3048 m propeller. The [source](../../app/render/rotor/propeller_wash.gd) fades out by four radii of hub clearance, about 0.61 m. Both are visual bounds. The ground also filters the effect independently of that height.

In [ground.gdshader](../../app/render/ground.gdshader), the flow multiplier reaches zero when the larger component of `fwidth(world_pos.xz)` reaches 0.32 radii. For this propeller that is **48.8 mm per pixel**. At the centre of an image aimed at level ground, the approximate spans of one pixel across and along the sightline on the ground are `d / f` and `d² / (eye_height × f)`. The latter grows quickly at grazing angles.

At the centreline abeam the pilot, the axes align with the field. The spans are about **13 and 116 mm** at 1080p. At the threshold, the oblique view gives about **43 mm and 1.24 m** before rotation into field axes. [Godot’s derivative definition](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shader_functions.html) sums absolute screen derivatives per component. Even projecting the longer span onto a diagonal leaves at least one component above the cutoff at both positions. These estimates predict suppression of the ground contribution near the aircraft under these viewing conditions. They say nothing about the separate plant shaders.

Test this prediction with a diagnostic view of the wash before and after filtering. Position a second camera across the jet. Keep both ground derivatives from before divergent branches. Compare a smooth jet averaged along the pixel's long axis with a high-sample reference over the same footprint. Filter the jet edges across its width and remove the sinusoidal ripple when unresolved. Conserve average coverage as the projected footprint narrows. [PBRT on anisotropic footprints](https://www.pbr-book.org/4ed/Textures_and_Materials/Image_Texture) motivates measuring both directions. A full EWA texture filter is unnecessary for this comparison. Compare against existing Ultra away from the jet and with power off to catch double lighting.

## Wheel observations

| Source | Use and limitation |
| --- | --- |
| [Wheel profiles](../../app/data/ground/wheel_profiles.json), [Stik](../../app/aircraft/ugly_stik_equipment.gd) and [Extra](../../app/aircraft/extra_300s_model.gd) | Stik main and nose radii are 38.1 and 34.925 mm. Drawn widths are 24 and 22 mm. Extra main and tail widths are 22 and 10 mm. Its 12.7 mm tail radius is a useful check for excessive burial. Widths come from the visual builders and give no measurement of loaded contact area. |
| [Ground gear](../../app/render/ground_gear.gd) and [field update order](../../app/main.gd) | Derive the lowest point from the displayed axle, wheel radius and local surface normal after interpolation. Use the wheel axis to orient the contact width. Check left, right, steering and tail mappings. A projected shadow or whole-aircraft bounding sphere cannot locate these points. |
| [FlightSession](../../app/sim/flight_session.gd) and [native kernel](../../research/native-kernel/src/nk_kernel.cpp) | `published_wheel_rows` accepts a matching current endpoint under specific native guards. `stage_wheel_rows` runs `nk::wheels_evaluate` again. Empty means unavailable, while `[0]` means all wheels are beyond reach. No per-tick history is returned. |
| [Ground observations](../../app/audio/ground_audio_model.gd) and [audio cadence](../../app/audio/flight_audio.gd) | The reference fallback calls `Ground.evaluate`. Ground audio can defer observations to a displayed frame. Neither the audio stream nor interpolated compression establishes continuous positive load. |

At the example card's 16.21 m/s, the aircraft travels **27 cm per 60 Hz frame** and **6.8 cm per 240 Hz tick**. A loaded wheel at ticks 0 and 4 can have zero load at tick 2. A frame-to-frame sweep would draw over that bounce. **The current inputs support instantaneous brushing only** under the proposed constraint against solving contact again. A future feed must establish load at each accepted endpoint, exclude tentative or rolled-back stages and match [the native/reference comparison](../../app/tests/test_native_wheel_rows.gd). Record actual native coverage because that test can skip.

**How often would a root-only effect hit?** At 128 tufts/m², a 12 mm radius disk around a parked Stik main covers `128 × π × 0.012² ≈ 0.058` tuft centres on average over uniform offsets in unmasked turf. Even three separately positioned roots per tuft give only 0.174 expected roots. A straight sweep adds about `128 × 0.024 × 16.21 / 60 ≈ 0.83` new tuft centres per frame at 60 Hz, a quarter as many at the sparse setting. These are expectations for the proposed flat footprint. The finite tyre body can meet leaning leaves rooted outside it. Measure actual intersections and the resulting pixels before fixing density.

## Design audit

An independent C++ and rendering review challenged the proposal against the working source. These are design changes and tests to run. No runtime result is implied.

| Risk found in source | Change to the experiment and failure test |
| --- | --- |
| The [pilot geometry](#scale-from-the-actual-cameras) and [existing wash filter](#why-the-wash-can-disappear) predict little visible interaction during the roll. | Qualify the unzoomed takeoff separately. A chase clip can show the wheel effect while the normal pilot sees no change at the aircraft. |
| Frame-only observations can miss an unload. The current wheel query repeats work. Sparse roots can miss an entire tyre. | Use the [wheel checks above](#wheel-observations) before adding history. A silent bounce with a one-tick unload must never draw a connected impression. Count visible hits over many offsets, including the narrow Extra tail wheel. |
| [GroundGear](../../app/render/ground_gear.gd) can return before compression. [Field preferences](../../app/render/field_detail_preferences.gd) can return when the tier stays Ultra. | Treat invalid observations as a retirement event. Toggle only the new option, cancel a preview, reset, switch aircraft and leave the scene with a visible patch. Reject stale draws or callbacks. |
| [Meadow layout cancellation](../../app/scenery/runway_meadow.gd) waits for the job and suppresses cache insertion. Destruction can join it. | Use a small synchronous native selection over load-time data. Instrument work in flight and worst-case slot replacement. A clear queue alone cannot prove the CPU stopped. |
| [Field children and treeline tint](../../app/render/field.gd), [ground rim and cloud receivers](../../app/render/atmosphere.gd) and [RC materials](../../app/render/rc_ground_material.gd) depend on existing bindings or shader identity. [Ray tracing](../../app/render/ray_tracing/engine_scene.gd) and the [grass observer](../../app/render/grass_scene_snapshot.gd) also inspect resource paths. | Keep the stock material in the first trial. Independently verify new blade lighting and any later ground filter across sector edges, moving clouds, sky changes, sleep and re-entry. Reject changes outside the intended footprint. |
| The [existing profile](../../tools/grass/profile_session.py) selects an unsupported renderer for this feature. The [state check](../../tools/grass/check_state_invariance.gd) cannot prove active rendering. | Use a new effective-mode check and positive evidence from an active window. A three-second event fills only 5% of a 60-second interval by time and could be missed entirely during warmup. Report that phase separately, including its frame count. |

## Implementation follow-up

**1 January 2027.** The [focused test](../../app/tests/test_interactive_runway_grass.gd) passed 52 headless checks and 57 checks with a 1920 × 1080 Forward+ viewport in Godot 4.8 beta 2 on Linux. Vulkan used Mesa llvmpipe (LLVM 20.1.2) under Xvfb. Wheel dimensions and state transitions were checked on the Ugly Stik and Extra 300S .60. The rendered fixture uses the Stik, a flat Club surface, one light, a stationary model and controlled wash inputs.

An initial run had visible batches but no blade pixels. The Vulkan projection's Y scale can be negative. Taking its magnitude in the projected blade size calculation restored coverage. In the final close-up the primitive counter rose from 101,996 to 171,692 and returned to 101,996 on sleep. The off and sleeping images matched exactly. Disabling only the left tyre response changed the image. Changing the jet with the ground hidden also changed blade pixels. With blades hidden at the example pilot distance, the filtered and stock ground images differed.

These observations cover the fixture. See [desktop measurements](#desktop-measurements) for the later discrete GPU tests. [The current design and qualification steps](../plans/grass-quality.md#interactive-runway-grass) supersede the exploratory densities and worker alternatives below.

## Desktop flight checks

**1 January 2027.** Both isolated source copies used the same 25 grass, settings, test and translation files over the app tree `029a48741309e6a90c444dc3f162204f23a99ef0`. Godot 4.8 beta 2 (`cafc17a19`) rendered through Vulkan Forward+ at 1920 × 1080. The [settings checks](../../app/tests/test_advanced_graphics_settings.gd) ran headless. Each checked runner required completion text and scanned the engine diagnostics.

| Host | Display and driver | Settings | [Rendered grass checks](../../app/tests/test_interactive_runway_grass.gd) | Club flights |
| --- | --- | ---: | ---: | --- |
| Uranio, Linux, RTX 3060 Ti | Weston headless with GL renderer, Wayland, 620.70.10 | 201 passed | 72 passed | Stik and Extra on runway, Stik airborne |
| DEVIL, Windows, RTX 3090 | Windows, 621.40 | 201 passed | 72 passed | Stik and Extra on runway, Stik airborne |

The first Windows flight exposed a stale reference in the incremental sun skyline when grass was switched off. The [grass layer](../../app/render/runway_grass.gd) now uses an internal child of the field. Static scenery walks skip it and the observer still releases it immediately. Both aircraft passed the live toggle check after that change.

The desktop checks opened Graphics, verified Ultra alone left the option off, saved the choice and launched normal flights. After the simulation advanced, an inspection camera held the left wheel in view with the simulation paused. Each GPU submitted 5,808 candidate tufts in five batches on the Stik and 5,408 in four on the Extra in those views. Switching off removed the layer and left the accepted state unchanged. The airborne start was a separate test. Near 30 m the layer remained disarmed for 12 rendered frames with zero weight, batches and candidate tufts.

The [combined check](../../app/tests/check_runway_grass_flight.gd) subsequently repeated the three launches on Uranio with daylight and paired captures, passing 48 checks. Windows used the separate checks. Weston had no keyboard seat, so the Linux harness supplied the initial focus probe after verifying the game paused without focus. The compositor reported no FIFO support. GPU utilization was 0–1% at launch. Both source copies reported `gdscript_reference` because the native stage was absent. These runs establish functional rendering coverage for the earlier, narrower verge.

## Desktop measurements

**1 January 2027 · L11a-R5.** The [benchmark](../../app/tests/bench_runway_grass.gd) ran on Uranio, Linux, RTX 3060 Ti, driver 620.70.10, Godot 4.8 beta 2 `cafc17a19`, Vulkan Forward+, 1920 × 1080 at 1×, High, Ultra ground, clear daylight, Ugly Stik .60 at Club. The private Weston session used the focus override above, VSync disabled and no frame cap. The GPU was idle at launch. A separate attempt overlapping a VR session was stopped and excluded.

The native figures use an isolated compatible source snapshot with the grass changes applied. The kernel receipt identifies `99338d80c`. The session reported `native`, ABI 2 and binary SHA-256 `be47f7bda758a1651f0e956f89165273b5f3162a6073cf1a5029321bd4d6fcc2`. This older snapshot reported an ambient sky schema, weather or route refusal. Do not extrapolate these numbers to the current native build or compare absolute throughput across source snapshots.

| View | Physics | FPS off | FPS on | Viewport GPU ms off → on | Submitted tufts when on |
| --- | --- | ---: | ---: | ---: | ---: |
| Parked pilot | Live | 100.0 | 99.3 | 4.33 → 4.35 | 497 |
| Departure through 1.5 m CG height | Live | 99.1 | 100.1 | Unmeasured | Varies |
| Left wheel | Paused | 127.3 | 118.0 | 5.22 → 5.93 | 5,140 |
| Near verge | Paused | 154.9 | 141.9 | 4.42 → 5.05 | 1,988 |
| Airborne start | Paused | 328.4 | 332.0 | 1.37 → 1.37 | 0 |

Each fixed view used 45 warmup frames and 160 measured frames per block in off/on/on/off order. FPS divides total frames by total elapsed wall time for each setting. GPU time averages the two block medians reported by the viewport. It includes the scene and may lag presentation. The paused views isolate rendering throughput. Their FPS do not describe flying.

Four separate departures used the same keyboard ramp from tick 240. Timing began at ticks 240–242. All crossed 1.5 m at tick 1,103 after 25.27 m eastward travel. The enabled runs submitted grass in 351 of 359 and 353 of 362 frames and disarmed by the finish. The off runs spanned 97.3–100.8 FPS. The on runs spanned 99.6–100.5 FPS. They overlap. There is no evidence the grass improves flight FPS.

The presenter now omits 668 of the previous 5,808 candidate tufts at full coverage (11.5%). The earlier, shorter verge added 0.41 ms of GPU time in its close view and 0.68 ms at the wheel on the same native snapshot. Wider coverage and taller tips increase pixel work, especially at the verge. A first tall version added 0.70 ms and 0.79 ms respectively. Spreading the foreground over 1.125 m and interpolating the air terms brought those estimates to 0.62 ms and 0.71 ms. The differences are small relative to run variability. The [pixel check](../../app/tests/test_interactive_runway_grass.gd) passed 76 checks, including tips above 5 cm one metre beyond both sides of the strip, short grass inside and a clear rotor pad.

The second source copy used the current grass files on the earlier desktop check's app tree. It requested native physics and reported `gdscript_reference` because the stage library was absent. The parked pilot ran at 18.9 FPS off and 18.6 FPS on, with 1,920 physics ticks per 160 rendered frames in each block. The initial narrow version also gave 18.9 and 18.6 FPS. This slowdown was present with the layer removed. In paused close views the updated layer added 0.71 ms at the wheel and 0.60 ms on the verge. No grass was submitted in the airborne capture. The final combined flight check passed 48 checks with the shared gear attachment in place. The Stik wheel view submitted 5,140 candidate tufts in five batches. The Extra submitted 4,752 in four. At 29.98 m the Stik submitted zero.

The Windows host was offline for this revision. Its earlier functional checks do not establish Windows FPS. Pilot review of the transition, motion aliasing and low-light appearance remains open.

## Follow-up after the field review

**1 January 2027 · L11a-R5.** The [review](runway-grass-review-2027-01-01.md) identified the raised circuit access and the hard edge of filtered wash. The [implementation guide](../plans/grass-quality.md#interactive-runway-grass) describes the shared exclusion, filtered boundary, wheel brush, temporary cuts and optional meadow accents.

The [flight check](../../app/tests/check_runway_grass_flight.gd) passed 52 checks on Uranio with the reference physics backend. It captured the Stik and Extra tyres and the Stik's pilot-side verge with the option off and on. The verge view showed a pale head beside a brown head in a patch of broad leaves. The pilot-side window was the only one submitted there. The airborne start reported 29.98 m and zero grass batches. The [rendered fixture](../../app/tests/test_interactive_runway_grass.gd) passed 97 checks, including a foreground window crossing the access shoulder. It moved one posed tyre with the aircraft meshes hidden. That isolates bending and shade through approach, contact and rebound. It also compared a synthetic rotating shaft at different heights, tilts and speeds. Neither fixture establishes that an actual landing or propeller trim looks convincing in motion.

The [gear pose check](../../app/tests/test_ground_gear_pose_cache.gd) passed 97 checks on Uranio. The local headless runs passed 62 grass presentation checks and 62 [ground material checks](../../app/tests/test_grass_ground_material.gd).

The following timings use the same **older native snapshot**, driver, renderer, resolution, Ultra ground settings and short alternating protocol as [the earlier run](#desktop-measurements). Weston lacked FIFO pacing. The native sky refusal persisted. The viewport column compares the means of the two 160-frame block medians per arm. The frame-time column compares the means of the two wall-time p95s per arm. Both are in milliseconds.

| View | FPS off | FPS on | Viewport GPU off → on | Frame p95 off → on |
| --- | ---: | ---: | ---: | ---: |
| Parked pilot, live | 100.6 | 97.9 | 4.47 → 4.50 | 10.60 → 11.27 |
| Powered departure, live | 102.3 | 102.6 | Unmeasured | 11.17 → 10.77 |
| Left wheel, paused | 127.2 | 113.8 | 5.23 → 5.94 | 8.35 → 9.74 |
| Near verge, paused | 154.5 | 139.4 | 4.42 → 5.00 | 6.90 → 7.55 |
| Airborne, paused | 322.6 | 328.6 | 1.39 → 1.39 | 3.46 → 3.27 |

The departure blocks covered 25.19–25.27 m. The two enabled runs submitted grass for 362 of 370 and 361 of 368 frames. The off runs spanned 99.5–105.1 FPS and the enabled runs 102.3–103.0 FPS. They overlap. The fixed-view benchmark passed 104 checks and the departure benchmark passed 25.

Before the extra culling and mip filtering, this revision added 0.630 ms at the verge and 0.696 ms at the wheel. The final measurements were 0.578 and 0.704 ms respectively. The verge showed a small reduction. Wheel cost stayed near 0.7 ms. These short samples cannot qualify the performance budget or establish a general speedup. The benchmark's verge position differs from the flower capture. Windows was offline for this revision.

## Implementation after the touchdown review

**1 January 2027 · L11a-R5.** The [touchdown review](runway-grass-touchdown-2027-01-01.md) supplied the sidewall and camera regression cases. The [contact shader](../../app/render/runway_grass_contact.gdshaderinc) now uses both end-cap and radial distances to find the deepest point along each leaf segment. An independent numerical check compared a float32 evaluation with a double-precision interval search over 20,000 segments, including cases parallel and perpendicular to the axle. The largest absolute gap difference was below 0.00002 mm. This tests the equations in isolation.

The checked presentation script passed 76 headless checks and 119 checks with rendering, including the original sidewall case in both orientations. It ran on Uranio at 1920 × 1080 Vulkan Forward+ and in a separate small llvmpipe smoke test. Ground material checks passed 62 of 62. The two broad patches switched independently between 497 and 1,988 tufts with the same first 497 transforms. That avoids 35,784 submitted source vertices per pass in the mixed-distance fixture at the cost of an extra 23.30 KiB of transforms. The nominal 1440p, 4K and half-scale 4K cases tested input sizing and submission. They did not measure higher-resolution frame rates.

The reference flight check passed 52 checks with both Club aircraft. It captured the two wheels and a verge with grass disabled and enabled. The airborne Stik at 29.98 m submitted zero grass batches. The updated verge shows three-leaf clusters among the mown edge and taller stems. The soil openings still read as smooth patches in the middle distance.

The same older native snapshot and Uranio configuration as the earlier [desktop measurements](#desktop-measurements) passed 104 fixed-view checks. The sky refusal and Weston pacing caveats still apply. The GPU columns compare mean block medians with the switch off and on in the updated build. The final column gives the previous build’s added cost for context.

| View | FPS off → on | Viewport GPU ms off → on | Previous added GPU ms |
| --- | ---: | ---: | ---: |
| Parked pilot, live | 100.3 → 96.6 | 4.395 → 4.408 | +0.036 |
| Left wheel, paused | 124.0 → 113.2 | 5.270 → 5.967 | +0.704 |
| Verge, paused | 155.9 → 142.4 | 4.421 → 5.029 | +0.578 |
| Airborne, paused | 325.9 → 331.6 | 1.378 → 1.373 | 0.000 |

The four powered departures passed 25 checks. Combined throughput was **99.1 FPS off and 97.1 FPS on**. Individual runs spanned 97.9–100.3 FPS off and 93.7–100.4 FPS on. Both settings had one run ending at tick 1102 and another at 1103. The enabled runs submitted the layer on 329 of 337 and 352 of 361 frames.

These short samples do not establish an overall speedup. The wheel remains the most expensive close view. The Windows workstation was offline. A moving, banked landing, persistent marks and reliable contact between widely separated displayed frames remain open.

## Desktop defaults and clover contact

**1 January 2027 · L11a-R5.** The [desktop recommendation](../plans/grass-quality.md#interactive-runway-grass) pairs Ultra ground with the grass switch. Injected adapter names covered all 20 selected models and controls including laptops, family-only and unknown adapters. The GPU policy passed 258 checks, display preferences 342 and advanced graphics 212. The automatic graphics snapshot passed 1,584 checks. Its compact rows omit both grass settings, so the direct policy and Settings tests establish their values.

The updated contact fixture places a 14 mm leaflet 17 mm from the wheel centre. Its midrib clears the 12 mm tyre half-width. The shoulder must press against either sidewall when it crosses the wall and stay clear after a quarter turn. The [presentation test](../../app/tests/test_interactive_runway_grass.gd) passed 76 headless checks and 123 checks with Vulkan Forward+ on llvmpipe at 480 × 270. Straight shoots use one segment test per nearby tyre. The earlier desktop timings predate this change and compared grass at fixed Ultra ground. They cannot quantify the total cost of moving from Full ground to the new bundle.

## Vehicles at Club

**1 January 2027 · L11a-R5.** The [vehicle check](../../app/tests/check_vehicle_grass.gd) now iterates the [Drive catalog](../../app/vehicles/ground/vehicle_catalog.gd). It passed 92 headless checks and 120 checks including capture writes on Uranio, Linux, RTX 3060 Ti, Godot 4.8 beta 2, Vulkan Forward+ at 1920 × 1080. The [presentation test](../../app/tests/test_interactive_runway_grass.gd) passed 145 checks on the same GPU, including isolated fourth-wheel contact, release, radial rotor outflow, tread pressure and [mud retained after recovery](rc-monster-truck/RCV-33-runtime-2027-01-01.md#mud-on-interactive-turf). These are functional checks. The reference build under Weston provides no native frame-rate or Windows evidence.

- The quad armed, accelerated and climbed in race and free flight. Both runs exceeded 1.1 m by tick 200 with zero visible batches. Restart restored the grass. The initial race view concentrated the shoots near the centre. Widening the foreground grid on the apron spread them across more of the pad edge without adding instances. The three FPV comparisons show two parked views and the start of motor spin-up.
- After settling and applying steering and throttle, the largest distance between a displayed wheel centre and its accepted hub was under 0.01 mm on the Bisonte, 2.0 mm on the Sendero and 4.9 mm on MONSTER CAR 2. The close views use a posed camera at the right rear support. All four vehicles submitted six windows with 5,528 candidate tufts each in the initial check. Toggle checks preserved vehicle state.
- The Névé support positions matched the displayed outer rollers within 0.01 mm. The 88 mm shoe width now drives both the soil stamp and grass response. The original 36 powered ticks at low throttle gave no stamp. The test now drives the belts for 120 ticks at 55% throttle to exercise the existing stroke threshold. Both the Névé and Sendero exercised map sharing, live removal and reinstallation. A separate GPU fixture checks pressure midway along the run, the clear space between the belts, the rounded ends and release on lift.
- The helicopter check used the ground start and posed low and high skid passes. Powered helicopter flight remains unverified. All seven image pairs keep Ultra ground and the vehicle pose fixed and toggle only the geometry. They do not measure the full setting or establish physical accuracy.

The [driving plan](../plans/grass-quality.md#cars-and-rotorcraft-at-club) lists the next manoeuvre per vehicle. These checks do not qualify a moving camera, extreme articulation or transfer onto elevated terrain.

## Mixed verge plants, 1 January 2027

The [interactive layer](../plans/grass-quality.md#c-and-gpu-workload) now varies the height limit and hue of neighbouring tufts. Plantain and dandelions reuse the foreground mesh. The flower head uses a procedural petal edge with fragment discard. This can affect early depth rejection, so the [desktop comparison](../../app/tests/bench_runway_grass.gd) includes the ordinary wheel and pilot views as well as the verge.

Uranio ran Godot 4.8 beta 2 on Linux under Weston, RTX 3060 Ti, Vulkan Forward+, 1920 × 1080 at 100%, VSync off, clear sky. Both columns use the interactive setting **on**. Each value averages two 160-frame samples per revision. GPU times are the mean of the two main-view medians. The draw counts cover the whole view.

| Stik view | FPS before → after | GPU ms before → after | Draw calls in both |
| --- | ---: | ---: | ---: |
| Pilot, running | 18.63 → 18.53 | 18.619 → 18.587 | 956 |
| Wheel, paused | 113.16 → 116.01 | 5.946 → 5.957 | 1,095 |
| Verge, paused | 139.12 → 138.16 | 5.028 → 5.005 | 627 |
| Airborne, paused | 318.49 → 321.98 | 1.372 → 1.387 | 656 |

The native stage library was unavailable. Both runs used the GDScript reference and reported the ambient sky refusal. The live pilot view also ran at about 19 FPS with the interactive layer off. GPU clocks varied over the run. These short samples do not establish a speedup or native gameplay performance. Airborne frames submitted zero grass batches. The rendered grass checks passed 149 assertions on Uranio and software Vulkan. The controlled two-vehicle mud check passed 57.

## Flower contact and moving foreground

**1 January 2027 · L11a-R5.** The [GPU fixture](../../app/tests/test_interactive_runway_grass.gd) uses a 38.1 mm tyre radius and a 12 mm half-width. A stalk at 21 mm clears the sidewall while a 10.8 mm projected flower radius reaches it. The test covers both sides, an edge-on miss, basal leaves, the lower belt run, approach and release. The fixed-lens check moves only the window. At partial coverage at least 85% of the remaining sampled gold pixels must coincide with their original positions. It passed on software Vulkan. This detects the old geometric shrink, though it cannot judge flicker during playback.

Uranio ran Godot 4.8 beta 2, Linux, Weston, RTX 3060 Ti, Vulkan Forward+, 1920 × 1080 at 100% scale without VSync. The Stik comparison used the existing native test snapshot with the updated grass files. Both launches confirmed the native stage v2 backend (binary SHA-256 prefix `be47f7bd`). The snapshot refused ambient sky. Each cell averages the corresponding metric from two 160-frame arms. The [benchmark](../../app/tests/bench_runway_grass.gd) ran off/on/on/off. The live pilot and the moving camera are separate tests. Only the camera moves during the traverse.

| View | Full off → Ultra on FPS | Full off → Ultra on wall p95 ms | Full off → Ultra on wall p99 ms | Grass alone, Ultra off → on GPU p95 ms |
| --- | ---: | ---: | ---: | ---: |
| Pilot | 102.6 → 97.3 | 10.52 → 11.10 | 11.47 → 11.89 | 4.59 → 4.60 |
| Wheel | 132.2 → 118.5 | 7.76 → 8.84 | 7.95 → 9.29 | 5.44 → 6.13 |
| Verge | 159.8 → 138.4 | 6.47 → 7.80 | 6.63 → 8.07 | 4.70 → 5.29 |
| Traverse | 138.9 → 123.9 | 7.64 → 8.42 | 7.93 → 8.61 | 5.50 → 6.19 |
| Airborne | 327.6 → 331.3 | 3.33 → 3.21 | 3.54 → 3.37 | 1.39 → 1.39 |

Four live takeoffs covered 25.19–25.35 m each. Full off reached 104.0 and 107.6 FPS, Ultra on reached 99.2 and 102.7 FPS. The mean wall p95 went from 10.42 to 11.24 ms. Both enabled departures disarmed the layer. The airborne view submitted zero grass batches.

The same native comparison passed 128 checks at each higher resolution. Each pair below compares Full off with Ultra on. The isolated layer comparison and live takeoffs were only measured at 1080p.

| View | 2560 × 1440 FPS | 2560 × 1440 wall p95 ms | 3840 × 2160 FPS | 3840 × 2160 wall p95 ms |
| --- | ---: | ---: | ---: | ---: |
| Pilot | 85.5 → 82.5 | 12.70 → 13.09 | 56.3 → 56.6 | 19.36 → 18.78 |
| Wheel | 97.1 → 86.2 | 10.88 → 12.23 | 54.8 → 48.6 | 18.92 → 21.35 |
| Verge | 115.2 → 101.6 | 9.16 → 10.36 | 64.3 → 58.0 | 16.08 → 17.90 |
| Traverse | 104.6 → 90.7 | 9.86 → 11.78 | 61.3 → 54.3 | 16.65 → 19.15 |
| Airborne | 259.7 → 259.5 | 4.17 → 4.24 | 181.1 → 189.6 | 6.24 → 5.53 |

The final contact and coverage fixture passed 161 checks on the RTX 3060 Ti and software Vulkan. Adapter policy checks passed 258 assertions on simulated inputs. Neither check substitutes for performance measurements on the recommended cards.

The [vehicle comparison](../../app/tests/check_vehicle_grass.gd) passed 219 checks in a separate reference snapshot. It timed fixed poses in on/off/off/on order, including the first powered rise. Drive did no extra simulation steps during the timing loop.

| Pose | Full off → Ultra on FPS | Full off → Ultra on GPU p95 ms |
| --- | ---: | ---: |
| Bisonte | 164.9 → 141.4 | 4.77 → 5.51 |
| Monster Car 2 | 133.2 → 118.7 | 5.44 → 6.20 |
| Sendero | 169.4 → 146.0 | 4.55 → 5.25 |
| Névé | 190.8 → 162.8 | 4.18 → 4.89 |
| Quad race start | 305.1 → 232.8 | 2.01 → 2.25 |
| Quad free start | 291.9 → 266.0 | 2.38 → 2.46 |
| Quad lifting | 270.5 → 258.0 | 2.62 → 2.78 |

The full combination exceeded the shared +0.5 ms wall p95 allowance in several views on this host. Clock rates and frame pacing varied. The RTX 3060 Ti remains outside the automatic list. The [target hardware protocol](../plans/grass-quality.md#experiments-and-stop-conditions) still needs enrolled NVIDIA and AMD devices. The Windows workstation was unreachable during these checks.

## Visibility and component costs

**1 January 2027 · L11a-R5.** On the same Linux RTX 3060 Ti host, the [benchmark](../../app/tests/bench_runway_grass.gd) ran with `--grass-require-native --grass-motion --grass-breakdown`. Godot 4.8 beta 2 used Vulkan Forward+, 1920 × 1080, 100% scale, Ultra and no VSync. Both comparisons used the Stik native snapshot above (binary prefix `be47f7bd`) with the respective grass sources. The new version ran first. Each paused view used 45 warmup frames and 160 measured frames per sample. Each column averages two samples per configuration.

| View | Tufts submitted before → after | Complete FPS before → after | Complete wall p95 ms before → after | Blade GPU ms before → after |
| --- | ---: | ---: | ---: | ---: |
| Wheel | 5,140 → 5,140 | 114.8 → 116.6 | 9.34 → 8.81 | 0.585 → 0.595 |
| Verge | 1,988 → 1,988 | 141.5 → 141.8 | 7.34 → 7.34 | 0.469 → 0.461 |
| Traverse | 1,988 → 1,988 | 123.2 → 123.2 | 8.50 → 8.44 | 0.605 → 0.590 |
| Overhead at 6 m | 5,140 → 2,158 | 195.1 → 193.9 | 5.34 → 5.54 | 0.042 → 0.023 |

Blade GPU time estimates the difference between the complete and ground-only median main viewport times. The ground response alone added 0.10–0.14 ms in the new close views. At 6 m the near texture is out of range and the new distance bound saves 35,784 submitted triangles per frame. The change in overall FPS is inconclusive. Even the wheel view without grass differed by eight scene draw calls between launches. An experimental variant interpolating cloud transmission across leaves showed little benefit under clear skies and was dropped.

Four live Stik departures with the updated renderer held Ultra fixed. The two disabled runs averaged 98.6 FPS and the two enabled runs averaged 95.9 FPS. Mean wall p95 was 11.56 ms off and 11.92 ms on. The enabled runs recorded 337 and 336 active frames before disarming. This measures the cost of enabling the option on this host. The four runs cannot establish a general performance budget.

In a separate rendered fixture, all 63 fixed-state image readbacks matched the original byte for byte on this GPU. These include repeated states. The expanded fixture passed 173 checks on the RTX and on software Vulkan, including shading at wide tyre and belt corners. The [vehicle check](../../app/tests/check_vehicle_grass.gd) passed 120 checks in the reference snapshot, including both quad starts, helicopter, Bisonte, Monster Car 2, Sendero and Neve. Both quad climbs submitted zero batches past one metre. The surface track test also passed. These are presentation checks. Windows and recommended-tier GPU performance remain unverified.

## Four grass levels

**1 January 2027 · L11a-R5.** The [Stik benchmark](../../app/tests/bench_runway_grass.gd) ran with `--grass-require-native --grass-motion --grass-levels` on Uranio. The existing Linux native test snapshot used the new grass grids and selector with the previous native kernel (binary prefix `be47f7bd`). Godot 4.8 beta 2 ran Vulkan Forward+ on an RTX 3060 Ti at 1920 × 1080, 100% scale, Ultra ground and no VSync. Each view ran from Disabled through High and back. Each cell gives the average of two 160-frame samples after 45 warmup frames each. The flight was paused during measurement.

| Level | Wheel tufts | Wheel FPS | Wheel GPU ms | Verge GPU ms | Traverse GPU ms | Overhead GPU ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Disabled | 0 | 114.1 | 5.228 | 4.442 | 5.238 | 3.260 |
| Low | 1,285 | 108.7 | 5.517 | 4.695 | 5.534 | 3.266 |
| Medium | 2,570 | 109.6 | 5.666 | 4.800 | 5.688 | 3.266 |
| High | 5,140 | 105.9 | 5.911 | 5.000 | 5.948 | 3.264 |

GPU figures are median main viewport times. Subtract the disabled value in the same view to estimate incremental cost. Near the wheel, Low saved about 0.39 ms against High. Both broad windows had already reached their common sparse grid at 6 m. Frame pacing varied enough to put Medium ahead of Low in FPS. This run does not establish performance on Windows or on the recommended GPU families.

## Reference choices

| Evidence | Design consequence for Club |
| --- | --- |
| [OTOW RC Flyers field construction](https://www.modelaviation.com/article/otow-rc-flyers-construct-new-site) and [Virginia Tech’s Kentucky bluegrass profile](https://weedid.cals.vt.edu/profile/477/) | The club describes a deliberately smooth rolled runway. The plant profile gives an example of 1–3 mm blades. Use these as separate references for maintenance and scale. Neither identifies the species or cut height at Club. |
| [Kim, Texas A&M, Table 7](https://archive.lib.msu.edu/tic/thesdiss/kim1983.pdf#page=47) | At a 38 mm cut the reported common bermudagrass sample had 62.7 leaves per 25 cm², or about 25,080 per m². Even that one example implies about 30 million leaves across 1,200 m². Represent most cover with the retained texture and spend sparse geometry on silhouettes. |
| [University of Minnesota mowing experiment](https://turf.umn.edu/light-reflection-and-mowing-patterns) | Lean relative to the viewer changes reflected light. Reverse the camera to check the response. A permanent dark decal would miss the change in appearance. |
| [Sucker Punch at GDC](https://gdcvault.com/play/1027214/) and [AMD GPUOpen](https://gpuopen.com/learn/mesh_shaders/mesh_shaders-procedural_grass_rendering/) | Use individual blade variation, curved profiles and progressive thinning. Test modest width compensation only if thinning opens visible gaps. AMD's mesh-shader pipeline and field sizes do not establish a Godot budget. |
| [Jahrmann and Wimmer, i3D](https://www.cg.tuwien.ac.at/research/publications/2017/JAHRMANN-2017-RRTG/) and [GPU-based Responsive Grass](https://www.cg.informatik.uni-siegen.de/sites/www.cg.informatik.uni-siegen.de/files/data/Publications/2009/orthmann09grass.pdf) | Cull by contribution and recover toward wind-driven motion after contact. A full solver per blade would add state and replay work for a small, transient effect. |
| [Godot grass interaction](https://hexaquo.at/pages/grass-rendering-series-part-3-animating-and-interacting-with-grass-in-godot/) and [chunk LOD walkthrough](https://hexaquo.at/pages/grass-rendering-series-part-4-level-of-detail-tricks-for-infinite-plains-of-grass-in-godot/) | Prototype displacement and separate near and far chunks. Replace a single point influence with wheel sweeps to handle narrow tyres at speed. |
| [Godot MultiMesh](https://docs.godotengine.org/en/4.8/tutorials/performance/using_multimesh.html), [spatial shaders](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html) and [3D antialiasing](https://docs.godotengine.org/en/4.8/tutorials/3d/3d_antialiasing.html) | Visibility applies to a whole MultiMesh. Use ranked prefixes within cells and `INSTANCE_CUSTOM` for variation. Check moving subpixel edges for shimmer and temporal ghosting on the [pinned beta](../../app/get-godot.sh). |
| [GPU Gems grass cards](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-7-rendering-countless-blades-waving-grass), [lit volume slices](https://pubmed.ncbi.nlm.nih.gov/19363956/) and [view-dependent textures](https://stars.library.ucf.edu/scopus2000/3298/) | Cards can fill rough margins. Slices and directional textures can supply depth or lighting at scale. Overlapping transparent layers and additional directional data need their own cost and filtering studies. Start with opaque tips that can separate at the wheel. |

## Six rounds of follow-up research

The 36 questions below extend the first review. The sources supply techniques and trade-offs. The tests and cutoffs are proposals for [L11a-R5](../plans/grass-quality.md#interactive-runway-grass). No library, plug-in, shader code or artwork was imported.

### Round 1 · When can all extra work stop?

| Question and source | Finding and decision for Club |
| --- | --- |
| 01 · [Where should distance begin?](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/CullingGroup.SetBoundingDistances.html) | Unity's distance bands measure to the near side of a bound. For Club, measure clearance at the lowest eligible wheel point. Pitch the model at fixed CG height to catch an early cutoff at rotation. |
| 02 · [How can the switch avoid chatter?](https://docs.godotengine.org/en/4.8/tutorials/3d/visibility_ranges.html) | Godot visibility margins illustrate hysteresis. Arm below 0.90 m, disarm at 1.00 m and fade the geometry inside the band of visible activity. Godot's built-in range measures from a camera, so the aircraft needs its own test. |
| 03 · [Can the first frame rely on a visibility signal?](https://docs.godotengine.org/en/4.8/classes/class_visibleonscreennotifier3d.html) | Godot's screen notifier needs a frame to evaluate on insertion. A sudden low start can miss that frame. Decide from the current pose and camera before submission. |
| 04 · [How much of the ground is in view?](https://docs.godotengine.org/en/4.8/classes/class_camera3d.html) | Godot exposes six world-space frustum planes. Intersect them with the padded cell boxes after the height test. A cell can touch an image corner while its centre lies outside. Test a fast pan. |
| 05 · [Is one big batch always cheaper?](https://dev.epicgames.com/documentation/unreal-engine/scalability-and-best-practices-for-niagara) | Epic's Niagara guide trades fewer instances against finer culling. Compare 2 m and 4 m cells over the same 48 m² with identical roots. Count both extra draws and wasted vertices at grazing angles. |
| 06 · [Will the first landing hitch?](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html) | Godot can precompile pipelines during loading, with renderer-dependent coverage. Test cold air starts and first descent. If needed, prepare the actual MultiMesh format and shader during opt-in loading. A hidden node alone proves nothing about the first draw. |

### Round 2 · How can a small patch look continuous?

| Question and source | Finding and decision for Club |
| --- | --- |
| 07 · [What should follow the player?](https://gdcvault.com/play/1024120) | Guerrilla describes placement around the player in Horizon Zero Dawn. Here the eye and vehicle can be 49 m apart. Select cells around projected contact and in the visible foreground separately. Keep root positions fixed in both. |
| 08 · [Can a moving window update only its edges?](https://developer.nvidia.com/gpugems/gpugems2/part-i-geometric-complexity/chapter-2-terrain-rendering-using-gpu-based-geometry) | GPU Gems geometry clipmaps retain the overlapping region. Reuse slots by world cell ID. On a one-cell move retire the outgoing column and populate only the incoming one. Invalidate assignments on teleport. |
| 09 · [Can density drop without random holes?](https://github.com/cemyuksel/cyCodeBase/blob/master/cySampleElim.h) | Yuksel's sample elimination supports progressive ordering and tiling. First compare our retained ordering against an offline progressive sample on a test tile. Inspect the first quarter of points and joins between different tiles before considering a dependency. |
| 10 · [Which random variation stays stable?](https://www.jcgt.org/published/0009/03/02/paper.pdf#page=1) | Jarzynski and Olano compare GPU hash quality and speed. Seed variation by integer field cell and local rank. Reuse existing deterministic selection first. Only try another integer hash if repeating bands are visible. Check negative coordinates and return visits. |
| 11 · [Can individual leaves flex without individual materials?](https://developer.nvidia.com/gpugems/gpugems3/part-iii-rendering/chapter-16-vegetation-procedural-animation-and-shading-crysis) | The Crysis vegetation breakdown encodes stiffness and phase in vertex attributes. Bake base-to-tip weight once in the shared mesh and vary phase per tuft. Check that the root stays fixed and a gust travels coherently across cells. |
| 12 · [How should the roots match the cut?](https://advances.realtimerendering.com/s2023/Etienne%28ATVI%29-Large%20Scale%20Terrain%20Rendering%20with%20notes%20%28Advances%202023%29.pdf#page=61) | Activision's terrain presentation samples a coarser colour for ground clutter. Derive a low-frequency tint from OpenRC's existing cut and dry patches. Compare shadow and sun at the transition before adding any per-fragment photographic fetches. |

### Round 3 · Which work belongs in C++?

| Question and source | Finding and decision for Club |
| --- | --- |
| 13 · [How can allocations stay bounded?](https://isocpp.github.io/CppCoreGuidelines/CppCoreGuidelines) | C++ Core Guidelines Per.14 recommends minimizing allocation churn. Allocate the cell slots and per-wheel segment rings once. Record peak occupancy and fail the steady-roll check on repeated pool growth. |
| 14 · [Is a structure of arrays worthwhile?](https://www.intel.com/content/www/us/en/docs/dpcpp-cpp-compiler/developer-guide-reference/2024-0/vectorization-programming-guidelines.html) | Intel describes contiguous components for vectorizing many independent tests. Try separate X/Z and rank arrays only in bulk placement. Keep three wheel records together and compare compiler output and timing before introducing SIMD-specific code. |
| 15 · [What should cross the extension boundary?](https://docs.godotengine.org/en/4.8/tutorials/scripting/cpp/core_types.html) | Godot's C++ guidance recommends contiguous packed-array access. Use one validated, pre-sized output for a changed cell and fill it in a single write scope. Reacquire pointers after resizing. Count copies at the binding as well as native work. |
| 16 · [How much data does a tuft need?](https://docs.godotengine.org/en/4.8/classes/class_renderingserver.html) | Godot's 3D transform plus custom data uses 16 floats. Encode three leaves in one tuft mesh. A separate instance per leaf would triple the instance payload. Inspect the stride and first and last records in a capture. |
| 17 · [What can a worker safely prepare?](https://docs.godotengine.org/en/4.8/tutorials/performance/thread_safe_apis.html) | Godot warns about scene access and GPU synchronization on workers. Prepare immutable layouts at load. Keep live selection synchronous in the first trial. Any later worker needs detached inputs, cooperative cancellation and proof of completion before sleep. |
| 18 · [How do we tell whether native code helps?](https://github.com/google/benchmark/blob/main/docs/user_guide.md) | Google Benchmark supports warmup, repetitions and interleaving. If profiling warrants it, measure empty, unchanged, one-column and full-replacement cases with consumed outputs. Include the extension boundary in a separate in-engine measurement. |

### Round 4 · Where can the GPU waste work?

| Question and source | Finding and decision for Club |
| --- | --- |
| 19 · [Should detail change geometry or shading?](https://media.gdcvault.com/gdc2018/presentations/gilbert_sanders_between_tech_and.pdf) | Guerrilla's grass tiers also change shader cost at similar triangle counts. Compare a simple static lean plus wash with detailed tip motion at identical density. Keep the cheaper version wherever the difference disappears in motion. |
| 20 · [Does a depth prepass make hidden plants free?](https://docs.godotengine.org/en/4.8/tutorials/performance/optimizing_3d_performance.html) | Godot's Forward+ depth pass reduces wasted fragment shading. Count the depth and colour submissions separately. Compare against removing invisible cells before submission and inspect secondary viewports. |
| 21 · [Why would a thin leaf still be expensive?](https://gpuopen.com/learn/unreal-engine-performance-guide/) | AMD flags foliage in quad overdraw analysis. Compare the same projected coverage with fewer, slightly broader opaque tips. Reject the change if it gives the strip a plastic or combed appearance. |
| 22 · [How many materials should twelve cells need?](https://docs.godotengine.org/en/4.8/classes/class_shadermaterial.html) | A ShaderMaterial mutation affects all its users. Share a material within a field, use per-instance parameters for cell data and [respect the practical uniform limit](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shading_language.html). Never allocate a material per tuft. |
| 23 · [Should every vertex loop over every tyre segment?](https://gpuopen.com/learn/occupancy-explained/) | AMD explains how register demand affects occupancy. Bin the short sweeps against cell bounds and compare a packed list against an unconditional loop. Look for spills and GPU time. Occupancy alone cannot pick the winner. |
| 24 · [Would indirect draws remove more CPU work?](https://docs.vulkan.org/samples/latest/samples/performance/multi_draw_indirect/README.html) | Khronos demonstrates GPU frustum culling and indirect instance counts. Godot's [RenderingServer](https://docs.godotengine.org/en/4.8/classes/class_renderingserver.html) exposes an indirect command buffer. Defer it for twelve cells unless submission dominates. Charge compute, synchronization and portability costs in the comparison. |

### Round 5 · Can the grass recover without a simulation per leaf?

Questions 25–28 apply only to the optional history experiment after continuous load data becomes available.

| Question and source | Finding and decision for Club |
| --- | --- |
| 25 · [What shape fits a rolling wheel?](https://box2d.org/documentation/md_collision.html) | A capsule is a segment with round ends. Measure squared distance to the closest point on the swept tyre centreline in field coordinates. Use half the drawn width as a starting radius. A stationary wheel reduces to a disk. |
| 26 · [What prevents dots at speed?](https://box2d.org/documentation/md_simulation.html) | The tunnelling problem illustrates how much motion can occur between samples. Sweep continuous accepted contact even across a long rendered frame. Check unload and recontact inside that frame with a deliberately bouncing case. |
| 27 · [Can a long straight roll fit a short history?](https://doc.cgal.org/4.10.2/Polyline_simplification_2/index.html) | CGAL measures the maximum squared deviation of original points from a replacement segment. Try merging only when all retained witnesses stay within one quarter of tyre width and their times still agree. Split on reversal and reject shortcuts through turns. |
| 28 · [Can recovery use a timestamp alone?](https://www.rorydriscoll.com/2016/03/07/frame-rate-independent-damping-using-lerp/) | Driscoll describes frame-rate-independent decay. Evaluate remaining bend from elapsed accepted time and a half-life. Compare at the same tick at 30, 60 and 120 fps. A [critically damped curve](https://www.theorangeduck.com/page/spring-roll-call) is an alternative if the first release looks abrupt. |
| 29 · [Could dithering hide the last LOD step?](https://research.nvidia.com/publication/2022-07_spatiotemporal-blue-noise-masks) | NVIDIA's blue-noise study distinguishes spatial and temporal error. Keep stable world ranks first. A time-varying mask risks noisy thin tips, particularly without temporal integration. Test one only after reproducing a transition failure. |
| 30 · [Will reconstructed frames smear the wake?](https://gpuopen.com/manuals/fidelityfx_sdk/techniques/super-resolution-upscaler/) | AMD's FSR guide calls for motion consistent with vertex effects. Compare native, TAA and available upscalers against the same lateral pan. Check for ghost blades on a held aircraft and trail persistence after the history clears. |

### Round 6 · How can the team prove the work stopped?

| Tool and source | What to inspect and how to use the result |
| --- | --- |
| 31 · [Godot custom monitors](https://docs.godotengine.org/en/4.8/tutorials/scripting/debug/custom_performance_monitors.html) | Add development counters for gate transitions, eligible cells, live segments, queued jobs and upload bytes. Keep a per-frame trace for rapid transitions. A sparsely sampled monitor can miss an entire bounce. |
| 32 · [RenderDoc](https://github.com/baldurk/renderdoc/blob/v1.x/docs/getting_started/quick_start.rst) | Compare identical frames on the runway, just above the cutoff and on re-entry. Inspect event lists, instance counts, vertex data and bound resources in every pass. Confirm that stock ground bindings stay intact. |
| 33 · [Nsight Graphics](https://developer.nvidia.com/blog/identifying-shader-limiters-with-the-shader-profiler-in-nvidia-nsight-graphics/) | On supported NVIDIA hardware, locate expensive shaders using a GPU trace and shader profiler. Compare the geometry-only and filtered-wash frames before changing triangle counts or math. |
| 34 · [Radeon GPU Profiler](https://gpuopen.com/rgp/) | On supported AMD hardware, inspect event timing, barriers and pipeline stalls. Reject a compute-map experiment that shifts its cost into a graphics wait. |
| 35 · [Tracy](https://github.com/wolfpld/tracy) | If existing diagnostics cannot explain a hitch, trace native cell selection, packing, allocation and handoff in an instrumented build. Check contention on the first approach after a reset. |
| 36 · [PresentMon](https://github.com/GameTechDev/PresentMon/blob/main/README-ConsoleApplication.md) | On Windows, correlate displayed frame intervals and GPU busy time with the approach window. Separate dropped or generated frames and the correct swap chain. Use engine counters to attribute a cost to grass. |

All profiling tools are optional diagnostics. Select them by the observed bottleneck and supported host. Keep instrumented runs separate from acceptance timing.

## When a map might help

[Todisco's GDC slides](https://media.gdcvault.com/GDC%2B2022/Speaker%2BSlides/Resurrecting%2Ba%2BClassic_Todisco_Kevin.pdf#page=129) describe force maps that flatten grass around objects. [Franzin et al.](https://www.sbgames.org/sbgames2019/files/papers/ComputacaoFull/198047.pdf) store local orientation and recovery in cell-based vector fields. A small field could preserve a curving wheel path if the bounded sweep history loses detail.

One trial would cover **4 × 4 m at 512²**. A texel spans 7.8 mm, about three samples across a Stik main tyre. Two RG16F buffers hold 2 MiB of raw lean vectors before allocation overhead. Anchor the grid in world units, scroll by whole texels, retain overlapping values and clear entering strips. Reject out-of-bounds samples. A centred grid leaves only 2 m behind the axle, about 0.12 s at 16.21 m/s. Test a trailing bias and fade before the edge. If a cut-off is visible, prefer the analytic history. Follow [Godot's compute guidance](https://docs.godotengine.org/en/4.8/tutorials/shaders/compute_shaders.html) and keep the result GPU-local without a synchronous readback.
