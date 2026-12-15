# Ray-traced realism (VQ-RTL)

**Research only · reviewed 15 December 2026 against `1812e1bea`.** The research build can fly the Ugly Stik with a reflected field, shaded wing, filtered diffuse light and traced water. Keep existing Full as the control.

[Start the next task](ray-tracing-execution.md#start-here) · [Roadmap](../../ROADMAP.md#graphics-landscape-and-readability) · [VQ-RT admission, defaults and tests](optional-ray-tracing.md) · [Decisions](../decisions/graphics-policy.md#ray-traced-realism-adds-light) · [Audit and sources](../research/ray-tracing/VQ-RTL-01/README.md) · [Offline checks](../../research/performance/raytracing/realism/README.md)

Visual quality owns the image. The native renderer team owns the [engine patches](../../tools/graphics/raytracing/README.md). This plan supersedes VQ-RT-R1, R2 and G1. All step IDs below take the prefix `VQ-RTL-`. No new realism tier has been qualified. VQ-RT still owns the existing shipping and experimental routes.

Use the [research build](../../tools/graphics/raytracing/README.md#optional-realism-experiments) and [flight controls](../../research/performance/raytracing/realism/README.md#flight-comparisons). [Maximum](../research/ray-tracing/VQ-RTL-D7/README.md) combines the tested lighting components at 16/4/1 rays. The 4/3/1 balanced arm and its [rotated sampling](../research/ray-tracing/VQ-RTL-L6a/README.md#three-ray-azimuths) are developer comparisons. The regular patched engine excludes the [research series](../../research/performance/raytracing/realism/series). Maximum also requires `OPENRC_RT_MAXIMUM=1` and suitable renderer support. [Verify the effective path](ray-tracing-execution.md#prove-the-rendering-path) before comparing it with a developer capture. Counts below mean sun / ambient / reflection rays.

## Qualification priorities

**Keep the existing presets.** These [V2 comparisons](../research/ray-tracing/VQ-RTL-V2/README.md) report the range of paired GPU p95 increases over lane Off for three rounds per configuration. They cover a frozen viewport. [Whole-flight and image gates](#12-budgets-and-verification) are separate.

| Test and working limit | Result | Decision |
| --- | --- | --- |
| Linux RTX 3060 Ti, Club 1080p, 2.5 ms | [16/4/1 and 4/1/1](../research/ray-tracing/VQ-RTL-V2/README.md#club-and-lake) took 4.13–4.20 and 1.16–1.26 ms. [4/3/1](../research/ray-tracing/VQ-RTL-V2/README.md#three-ambient-rays) took 2.07–2.09 ms. | Reject 16/4/1 here. The lowest count increases grain. Keep 4/3/1 for profiling. |
| Windows RTX 3090, lake 1440p, 4 ms | [Maximum](../research/ray-tracing/VQ-RTL-V2/README.md#maximum-at-the-lake) took 7.30–7.62 ms, [4/3/1](../research/ray-tracing/VQ-RTL-V2/README.md#balanced-at-the-lake) 4.54–5.40 ms and [4/2/1](../research/ray-tracing/VQ-RTL-V2/README.md#two-ambient-rays-at-the-lake) 5.28–6.18 ms. | All three exceed the limit. [4/1/1](../research/ray-tracing/VQ-RTL-V2/README.md#club-and-lake) fits at 2.52–2.54 ms but loses detail. Board load varied between series. |
| RTX 5090, 4K, 6 ms | No measured row. | Leave open. |

- **V2/E1 · Cost and stalls.** On the [native Linux repeat](../research/ray-tracing/VQ-RTL-V2/README.md#native-linux-chase), 4/3/1 held process pacing but added **0.534 ms per frame on the main thread** against 0.25 ms allowed. Isolate setup, render waits and scene updates at 1080p. Capture cold and warm starts with Off controls. The [Windows chase](../research/ray-tracing/VQ-RTL-V2/README.md#real-time-chase) stalled with both Off and balanced. The first Linux Off run also stalled. Their cause remains unresolved.
- **E2/H3/L4 · Coverage and fallback.** Finish parity under failure and scene changes before ordinary flight use. Keep the [water fallbacks](../research/ray-tracing/VQ-RTL-L4/README.md#active-planar-cost) because traced water lost to active planar at paired p95. Recheck thin geometry and shoreline stability in motion.
- **V1/V2 · Acceptance.** Repeat on the production native backend with matched inputs, measured peak memory and actual display timing. Compare pilot circuits at fixed exposure, including low sun and night. Require independent references and pilot readability before changing a preset.

[Progress and exit criteria by phase](#3-phases-at-a-glance) · [Detailed verification protocol](#12-budgets-and-verification)

## 1. Diagnosis

The [six Club views](../research/ray-tracing/VQ-RTL-00/README.md#captures-run-24) show improvements under the clubhouse roof and in the aircraft shadow. The pilot still sees a largely uniform field. At golden hour the shadow loses contrast. Close up, the wing lacks a convincing reflection of the ground. The two morning lake images differ dramatically. A change in pixel count says little about which version is more accurate.

| What the code actually does | Improvement to prove |
| --- | --- |
| The official build defaults to Off and can composite an aircraft shadow. The patched Vulkan Forward+ build requests Full by default. Patches 0010 and 0016 already return approximate reflected colour and emission. 0018 shares samples. | Shade the **actual hit**, with its normal, material and shadow. Keep the old result as a measured fallback. |
| Time of day and appearance can select flat ambient. High restores sky reflections. The sky clamps negative elevation to the horizon. Forward+ already attenuates reflections at the horizon. | Give downward rays a field to see. Separate diffuse irradiance, directional radiance and the displayed sky. |
| The [Stik](../../app/aircraft/ugly_stik_finish.gd) already has an atlas, film normals and propeller grain. The [ground](../../app/render/ground.gdshader) has a distinct dirt response. Some shadow meshes have no visible material. | Preserve authored detail and identify which sources survive a reflection, a flight-shell switch and distance. |
| [Run 13](../research/ray-tracing/VQ-RT-S7/README.md#run-13-patch-0018-and-the-repairs) reported +0.340 ms at 1080p and +0.662 ms at 4K on one RTX 3090. These are differences of **frame p50** with patch 0018. | Measure matched GPU durations and whole-flight pacing separately. Run 24 is a still comparison. Neither record establishes spare GPU time. |

Read the [native scene audit](../research/ray-tracing/VQ-RTL-01/geometry.md) before changing data layouts and the [signal audit](../research/ray-tracing/VQ-RTL-01/signals.md) before changing any light sum. The [shipped games review](../research/ray-tracing/VQ-RTL-01/games.md) turns nine production examples into tests.

## 2. Principles

1. **Judge from the pilot's position.** Preserve orientation, contact and motion cues first. Assess close-up finish, chase reflections and water separately. A cleaner screenshot cannot excuse a trail during a pass.
2. **One owner per contribution.** Raster remains responsible for primary visibility. Replace a particular diffuse or specular term with a complete estimate in the same units. Keep one shadow owner per caster and light. Keep visibility, radiance and material response distinct.
3. **Native first.** Put per-frame scene work and GPU scheduling in C++ and shading in GLSL. Keep player settings, admission, diagnostics and test orchestration in GDScript. Run offline analysis in Python. Use detached render state, the accepted simulation clock and the isolated Workshop clock. Preserve the fixed 240 Hz simulation, replay and vehicle contracts.
4. **Protect the controls.** Preserve saved choices and effective reasons, the official Off default, lane Full default, Automatic policy, shadow settings, self-test and crash latch. No new RT work on Compatibility or Mobile. Check shared changes on those renderers, including Apple Silicon. [Metal experiments](apple-metalfx.md) remain separate.
5. **Recover one step at a time.** Keep an open build. Every optional technique needs an independent disable path and a known lower tier. No shader compilation, full-scene discovery or texture readback in steady flight.

## 3. Phases at a glance

These phases group the research by subject. Follow the [execution rows](ray-tracing-execution.md#start-here) for implementation order. They bring the moving sun shadow into the first daylight circuit and keep water and extra bounces separate.

| Phase and scope | Evidence and open work | Exit decision |
| --- | --- | --- |
| **0** · Repeatable frames, analytic controls, timings and corrected hit fixture | [Geometry](../research/ray-tracing/VQ-RTL-V1e/README.md), [recorded flights](../research/ray-tracing/VQ-RTL-V1d/README.md) and [timing](../research/ray-tracing/VQ-RTL-V2/README.md) now have controls. [Native replay](../research/ray-tracing/VQ-RTL-H3/README.md#native-chase-replay) matched on the isolated Linux editor. Independent visual calibration remains open. | Can a failed test distinguish bad inputs, a missed ray and a bad reconstruction? |
| **1** · Shared sky, materials, lake diagnosis and colour, each isolated | Keep today's tone curve and primary materials. [Wing contrast](../research/ray-tracing/VQ-RTL-M1/README.md) fell under AgX. Field photography and pilot review are missing. | Retain only gains that survive fixed exposure and moving pilot review. |
| **2** · Native ownership parity and a readable surface at the nearest hit | [Native flag updates](../research/ray-tracing/VQ-RTL-E2b/README.md), [aircraft albedo layers](../research/ray-tracing/VQ-RTL-H3/README.md#flight-albedo-layers) and [UV1 data maps](../research/ray-tracing/VQ-RTL-H3/README.md#live-normal-and-roughness-maps) are opt-in. Wider scene ownership and data residency beyond the active aircraft remain open. | Demonstrate correct IDs through motion, failure and material swaps. |
| **3** · One lit reflection, then ground, skylight and water | [Club lighting](../research/ray-tracing/VQ-RTL-L4/README.md#combined-flight-comparison) reaches supported hits. Preserve packed and environment fallbacks for remaining surfaces. Night visibility needs review. | Reproduce individual light contributions before widening coverage. |
| **4** · Spatial filtering, optional indirect history and wider gloss | Keep inline mirrors and spatial filtering. [Thin geometry](../research/ray-tracing/VQ-RTL-L6a/README.md#half-resolution-spatial-reconstruction) escaped the half-resolution guard. History and vendor providers stay outside flight presets. | Recover detail without trails, then consider vendor alternatives. |
| **5** · Visibility-aware probe GI, true alpha, night budgets and grass contact | The [short Stik replay](../research/ray-tracing/VQ-RTL-L5a/README.md#stik-replay) sampled prior irradiance. Resolve runway disagreement, leakage, [night resampling variance](../research/ray-tracing/VQ-RTL-N2/README.md) and circuit cost. | Keep only effects that pass their own cost and failure tests. |
| **6** · Maximum candidates and an offline reference mode | [Offline accumulation](../research/ray-tracing/VQ-RTL-P2/README.md) works at recorded poses. [Second bounce](../research/ray-tracing/VQ-RTL-L7/README.md) still needs a circuit benefit. The 4K RTX 5090 row is unmeasured. | Admit each separately where it improves phase 5. |

**Dependencies.** V1 → H0 → H1 → H2a → L1 establishes the first opaque hit. H4a → L2 and H2b/H3 → L3a → L4 extend it. V2 and E1 measure cost throughout. A0 and lake diagnosis need valid frames. C1/C3/C4 can proceed independently. [H3 research flights](../research/ray-tracing/VQ-RTL-H3/README.md#native-chase-replay) exercise the material service while [E2 parity](#2a-preserve-behaviour-during-the-port) remains open. Keep those trials isolated. L6a guide design starts in H0. Wide gloss L3b depends on L6. No SDK blocks the first lit reflection.

## 4. Phase 0: measure

### 0a. Reconstruct the baseline

**V1a · Capture identity.** Follow the [measurement protocol](global-performance-visual-quality.md#baseline-protocol). Pin app revision, applied patch list and hashes, native backend, settings, effective route, GPU, driver, internal, traced, drawable and output sizes, camera matrices, weather, accepted tick, presentation fraction, random seed, sample index, AA, exposure and sky generation. Log selected, built, traced and rejected instances by reason. Freeze the camera and clock for stills. Wait for matching scene, sky and probe generations and GPU completion. Time out as inconclusive. Save pre-tonemap linear EXR with colour space and pre-exposure, display PNG without HUD, object masks and an independent diagnostic overlay.

| Control pair | Question |
| --- | --- |
| Official Off vs lane Off, startup setting both ways, identical shared inputs | Does the patched engine change pixels or allocate inactive resources? |
| Official Off vs official aircraft shadows | Is the composite calibrated on diffuse receivers, including overcast? |
| Lane Off vs Full High, then Full vs one changed term | What does integrated RT add? What is the marginal change? |
| Full vs the same build with hit colour, ambient, specular or quad sharing disabled individually | Does the defect enter through geometry, lighting or reconstruction? |

The [first matched Ugly Stik control](../research/ray-tracing/VQ-RTL-H0/README.md#ugly-stik-with-rt-off) compared six startup configurations on the RTX 3090. All 2,073,600 output pixels matched with application RT off at noon in the scripted inspection view. Repeat the comparison on the moving pilot view and record linear radiance and GPU duration separately.

Keep a coverage matrix of renderer × graphics profile × fixed or flowing time of day × effective ambient and reflection sources, including paused edits. Mark unavailable combinations explicitly. Use the [actual launch switches](../research/ray-tracing/VQ-RTL-01/README.md#capture-controls). For patch 0018, disabling sharing also changes sample directions. Freeze the ray stream to isolate pooling. Keep an original Off capture and a new Off capture for intentional shared changes. Compare engine identity on the **same** shared revision.

**V1b · Fixed views.** Match run 24 at 1920×1080, 4× MSAA. Mask the noon and golden-hour Stik film, underside, fin, wheels and shadow, morning chase runway, 40 m morning lake and shore, afternoon clubhouse porch and wall, noon pilot grass and treeline. Add the MT8 bronze rim, an Extra 300 electric shell transition, a canopy close-up, overcast Stik, windblown flag, runway lamps and RGB strips. Repeat the chosen flight on Green. Store pose and mask definitions before evaluating variants.

**V1c · Reference.** Build a neutral fixture with a diffuse grey card (0.18), white card, coloured panels, mirror, roughness ramp, thin blocker, porch and an unlit emissive stripe. Start with the [analytic checks](../../research/performance/raytracing/realism/README.md). Match camera, geometry, material lobes, lights, sky, fog, time, scene units and colour transform in Cycles. Converge independent reference batches and record residual disagreement. Use Mitsuba for a disputed material. If the field cannot be matched, use it for paired review only. Exclude the implementation under test from its own reference. Do not score a changed reference as an improvement.

[The neutral V1c fixture](../research/ray-tracing/VQ-RTL-P2/README.md) now has independent Cycles batches. Its 30 linear patches cover diffuse, mirror, GGX and emission.

**V1d · Motion.** Lock the pilot camera for a 30 m/s low pass at 30, 60 and 120 Hz, then fly faster than one shadow width per frame. Include takeoff, a bank against trees, reflection outside the frustum, pilot/chase switch, pause, seek, reset and world replacement. Capture raster and TLAS poses, raw visibility, hit ID, raw and filtered light, rejection mask and final image for the same frame. Repeat with two different histories ending in the same state.

[The scripted pilot pass](../research/ray-tracing/VQ-RTL-V1d/README.md) matched held pilot crops and vertical ray hit IDs at all four steps. Windows Off matched the official editor through motion. [Takeoff and frozen draws](../research/ray-tracing/VQ-RTL-V1d/README.md#runway-and-held-frames) matched all 961 reference samples. The first draw and held image differed slightly in both arms. [Moving image quality](../research/ray-tracing/VQ-RTL-V1d/README.md#moving-image-quality) improved against High in the central crop. Large errors increased near the camera cut.

### 0b. Establish where time goes

**V2.** Label scene upload, BLAS, TLAS, prepass, direct visibility, secondary queries, hit shading, filtering, composition, lake and probes. Use device timestamps with availability checks, submission IDs and valid queue domains. Do not sum overlapping spans. Measure the inline path by changing one specialization per run. Collect ray counts, eligible pixels, hits, range misses, absent representation, alpha candidates and history rejection in a separate instrumentation pass. Keep traces out of timing runs.

The [isolated mirror](../research/ray-tracing/VQ-RTL-V2/README.md) measured 0.970–1.062 ms paired p95 between two enabled modes. Use the [Off comparisons](#qualification-priorities) for budget decisions. [Club FLIP](../research/ray-tracing/VQ-RTL-V2/README.md#display-comparison) and [lake sampling](../research/ray-tracing/VQ-RTL-V2/README.md#lake-sampling-quality) favour three ambient rays among the reduced counts against 16/4/1. Both use the same renderer as their reference.

**E1.** Profile [controller](../../app/render/ray_tracing/controller.gd) pre-draw, light selection, marks, cloth, reconciliation, waits and render-thread cost at noon and night. Measure dynamic changes and a quiet world.

[Club profiling](../research/ray-tracing/VQ-RTL-E1/README.md) reduced peak marking time from 118 to 81 ms at noon and from 114 to 79 ms at night. PNGs repeated exactly on the same binary. [Native flight profiles](../research/ray-tracing/VQ-RTL-E1/README.md#native-chase-at-noon-and-night) show the higher night cost of light selection. The first night run had a 462 ms stall. Render-thread attribution remains open. The [compiler trial](../research/ray-tracing/VQ-RTL-E1/README.md#dynamic-vector-reads) removed eight specialization notices with unchanged noon pixels in isolation. It remains outside the research series.

**V1e · Surface identity.** The [two-geometry and miss controls](../research/ray-tracing/VQ-RTL-V1e/README.md) now run in F2. Both Windows engines passed the original 90 checks and the two new checks. Swapping the UV charts failed all 225 interior hits. The official Linux editor and lane through 0018 passed the 91 valid-geometry checks on the RTX 3060 Ti, and the UV mutation failed on the same 225 hits. Both complete blocker images matched Windows. All five Linux arms repeated with verified Khronos device-layer insertion and no reported validation errors. H0/H1 now move from synthetic attributes to renderer-owned data, reorder and rollback.

[Full F2 validation](../research/ray-tracing/VQ-RTL-V1e/README.md#invalid-geometry) now rejects malformed BLAS inputs before driver access. Uranio passed 105 checks with no Vulkan validation errors.

## 5. Phase 1: repair the inputs

### 1a. Give the sky and field separate roles

- **A0.** Timebox the first comparison to two developer days. Factor ambient source (colour or sky) against lower hemisphere (haze or lit field) in four captures. Use identical sun and exposure. Record final state after [environment construction, time updates and appearance](../../app/render/atmosphere.gd) and [High](../../app/render/high_graphics_profile.gd), including sky contribution, energy and reflection source. Repeat after a paused sky edit. A control that resolved to another setting is invalid.
- **A1.** In [the sky shader](../../app/render/sky.gdshader) use negative `EYEDIR.y` before the clamp, only in `AT_CUBEMAP_PASS`. Start with mean field diffuse reflectance times incident sun and sky irradiance divided by π. Blend at the horizon. Derive inputs independently of the cubemap being updated. Keep the displayed sky and disc intact. Separate the direct solar disc from sampled lighting where the sun is already explicit. Reuse the engine's horizon factor once. Check upper and lower hemispheres, cloud steps, seams, incremental refresh and byte-identical displayed sky with exposure frozen. Coordinate with [Sun](sun.md) and [sky](sky-clouds-weather.md).
- **A2.** On Forward+ test `AMBIENT_SOURCE_SKY` with calibrated sky contribution. Compare upward, vertical and downward cards. The roughest environment lookup needs validation as diffuse irradiance. If it fails, compare native low-order spherical harmonics updated with the sky. Compatibility keeps colour. The official composite already reads actual colour ambient. Replace only the fitted sky estimate if it fails. Test fog and emission separately. Restore the validated native shadow route if a receiver cannot be isolated safely.

### 1b. Separate surface response from lighting

- **M1.** Retain Stik film F0 near 0.04, atlas and normal scale. Sweep roughness 0.12–0.22 around today's 0.20 with a masked variation trial. Inspect highlights at 20/50/100 m before adding detail. Test metal, varnish, a painted composite with a single coat layer and a transparent canopy on their own parts. Check the engine roughness limiter first. Treat roughness, chrome and wear as hypotheses until matched. Preserve [aircraft contracts](../AIRCRAFT_CONTRACT.md), skin tooling and [graphics gates](advanced-graphics.md).
- **M2, M4.** Under [grass](grass-quality.md) and [ground](ground-surface-realism.md), compare the matte control with calibrated lawn colour, macro variation beyond the near detail, blade lean and the [low-sun response](../research/ray-tracing/VQ-RT-S8/README.md). Recheck dirt separately. Trial tree roughness, treeline sheen and window glass on one asset each. Use the [data and texture shortlist](../research/ray-tracing/VQ-RTL-01/README.md#reference-assets). Hand changes to their owners.
- [M2 and M4 on Windows](../research/ray-tracing/VQ-RTL-M2/README.md) isolated low-sun grass, foliage and pane response. The dirt control and every restored image matched.
- **M3a.** Reproduce black water before tuning. S7 suspected early capture. Run 24 also saw it. Record first visible frame and settled result. Toggle probe, planar, transmitted background, direct, body and fog individually. Log the [probe refresh](../../app/render/lake/lake_reflection.gd), mask, camera, capture generation and [planar activation](../../app/render/lake/lake_planar_reflection.gd). A zero mask during active planar rendering prevents an override. Restore it on exit, invalid capture or failure. Fix a capture race in the harness if the settled lake is correct.
- [M3a on Windows](../research/ray-tracing/VQ-RTL-M3/README.md) reproduced the black lake on the second draw with the static probe. Draws 16, 32 and 60 agreed in the measured region. Forward+ still captures now give a visible lake a bounded warm-up before reconstruction. Verify on other renderers and test in-flight provider changes separately.

**M3b.** [Water](../../app/render/lake/water.gdshader) already has absorption, two wave inputs and a custom direct light. Test replacing the relighting of sampled scene colour with separate transmitted radiance, body scatter and reflection. Use underwater path length, single exposure and fog. Compare exact air–water Fresnel against the engine fit at 0°, 60° and 80°. Changing SPECULAR from 0.76 to about 0.357 matches normal incidence only. Apply Fresnel once per path. Keep wave displacement and shore fade. Trial visual detail normals on the same clock, subtracting resolved slope variance from the unresolved roughness budget. Ocean wind statistics are a sensitivity check for this sheltered lake. Verify calm, windy, dark and backlit water.

[M3b](../research/ray-tracing/VQ-RTL-M3/README.md#m3b-surface-and-transmission) passed ten linear interface checks on Windows. On Uranio the matched shader darkened the lake and both night controls were black. Retain it as a capture experiment.

### 1c. Colour and atmosphere

**A3.** Retain all-day AgX as the D2 candidate. Re-run the L1b sweep with [day ACES](../../app/render/atmosphere.gd) at exposure 0.6 and glow off as control. Include the [−1° switch](../../app/render/world/sky_state.gd) and [readability checks](../tools/graphics.md#compare-captures). Test white 6–16 and contrast 1.0–1.25 where supported. Verify applied values. Score a separate calibrated field photograph with a grey card, fixed white balance and matched exposure. Check the day/night transition and orientation at speed. Test Mix glow at 0.03–0.08 separately. Compare PBR Neutral if readability drops. Retain today's curve until an alternative passes. Require FW/TOD gates, the readability sweep and owner review of paired captures before promoting phase 1 changes.

[Stik film and tone curves](../research/ray-tracing/VQ-RTL-M1/README.md) compare 20, 50 and 100 m glints and the −1° switch. AgX reduced local daytime wing contrast on Windows. Keep both current defaults.

**S3.** Under the sky owner, compare a physically based atmosphere using transmittance, multiple scattering, sky view and aerial perspective tables. Share sun colour, sky and haze, including reflected paths. Keep limb darkening under SUN-D2. Recalibrate A1/A2 and revisit units only after this works. S3 is a later sky milestone. It does not block the first L1 test.

[Daylight column](../research/ray-tracing/VQ-RTL-S3/README.md) reduced near-white coverage in the sunrise view and preserved the night control. The [2–6° transition](../research/ray-tracing/VQ-RTL-S3/README.md#dawn-and-dusk) reduced the maximum reversal difference from 220 to two display levels. Keep it experimental.

## 6. Phase 2: native foundation

### 2a. Preserve behaviour during the port

**E2a.** Replay ordered marks, light roles and IDs, handback, moving proxies, transforms and world generations through a native service in shadow mode. Only one path submits work. Keep tree reads on the main thread. Publish immutable changes before render-thread shadow culling. Deduplicate unchanged uploads and measure the TLAS build separately. Keep aircraft updates independent of scenery refresh.

[E2a static gates](../research/ray-tracing/VQ-RTL-E2a/README.md) now compare ordered native predictions with the live GDScript submissions. Six transitions matched on Windows. [Light slot prediction](../research/ray-tracing/VQ-RTL-E2a/README.md#light-slots) matched 258 night lists and 2,048 synthetic inputs. [Buffer membership](../research/ray-tracing/VQ-RTL-E2a/README.md#last-view) traced the difference to the windsock light outside the north view. [Cloth prediction](../research/ray-tracing/VQ-RTL-E2a/README.md#cloth-transforms) matched 734 transforms. [World handoff and row reuse](../research/ray-tracing/VQ-RTL-E2a/README.md#scene-handoff-and-repeated-rows) passed 24 samples per arm and preserved the lake image while skipping 35 of 77 row uploads. Keep GDScript in control until the remaining inputs, failure paths and costs are covered.

**E2b.** Compare inputs, receipts and deterministic capture bytes against the GDScript control on the same device. Force incomplete batches, node replacement, load failure, return Home and a night scene with no sun. Restore native ownership on failure in that frame. Switch one family at a time. Retire the old lane path only after parity and the CPU gate. Preserve the official composite. Use one native scene service per world and measure clean registration, updates and retirement independently.

[E2b flag trial](../research/ray-tracing/VQ-RTL-E2b/README.md) moves one family of transforms behind an explicit switch. All 2,048 transforms and the Club night image matched. An incomplete batch used the script on the same frame. [Native light selection](../research/ray-tracing/VQ-RTL-E2b/README.md#native-light-selection) matched 2,048 ordered lists and [258 night frames](../research/ray-tracing/VQ-RTL-E2b/README.md#night-in-the-club) without fallback. Both native switches remain opt-in.

### 2b. Make a hit addressable

| Step | Native change | Proof before proceeding |
| --- | --- | --- |
| H0 | Check actual device features, shader compiler, descriptor limits, specialization, barriers, memory and empty-scene bindings. Start with a bounded storage buffer and fixed arrays. Probe position fetch separately. Defer descriptor heaps. Specify L6 guide lifetimes here. | Forced feature absence, disabled startup, idle and teardown create no stale references. Log persistent, transient and peak-live bytes. |
| H1 | Preserve custom index RGB, coverage, emission and masks. For engine-built scenes, map final TLAS instance ordinal to geometry span and resolved material, then use geometry and primitive indices. Keep stable instance and material generations for history. Publish or roll back TLAS and table together. | Two materials on one mesh, shared geometry with overrides, MultiMesh, swapped textures, reorder and deletion all resolve correctly. Script TLAS stays independent. |
| H2a | Use a primitive face-normal stream. Compare optional position fetch on BLAS built for data access. Transform edges to world, handle mirrored winding and keep position decoding separate from normal transforms. Offset secondary origins along the geometric normal with a tested error bound. | Match the CPU **geometric** normal on flat, compressed and nonuniform geometry. Check struts, near contact and distant objects for acne and detached shadows. |
| H2b, H3 | Recover indexed UVs, tangent sign and shading normals by barycentrics. Resolve override, linear colour, emission, roughness, metalness, alpha, coat and UV transform. Use explicit ray-cone mip selection. Keep packed colour for unrepresented surfaces. After E2 parity, unify the unset and unsupported greys in a separate calibrated change. | Raster and reflected decals agree on seams, mirrored UVs and mips. Distinguish unsupported, unset and black. Check a reloaded skin, Extra shell and windsock in motion. |

The [H0 surface-table experiment](../research/ray-tracing/VQ-RTL-H0/README.md) adds a startup-gated native lookup to the research build. It copies the packed colour in final TLAS order after MultiMesh expansion and surface rollback. The settled-frame fixture distinguishes the table from the ordinary packed path, including overflow and recovery. All twelve diagnostic images matched between the RTX 3060 Ti on Linux (0018) and the RTX 3090 on Windows (0020). Both devices passed the 54 enabled and 54 disabled checks. Linux also ran with verified Vulkan device-layer validation. Keep this opt-in until the renderer proves generation matching for every presented frame, exposes invalid ordinal accesses and accounts for transient and retired resources.

The [first H1 hardware result](../research/ray-tracing/VQ-RTL-H1/README.md) resolves base material and instance identity from committed GPU hits on an engine-owned TLAS. It covers same-colour overrides, a texture-binding exchange on the same materials, MultiMesh expansion, deletion and ordinal compaction. A nine-surface caster stays out for its partial build and joins with all nine rows on recovery. A script-owned TLAS exposes no engine rows.

The [H1 publication and H2a normal tests](../research/ray-tracing/VQ-RTL-H2a/README.md) exercise an inactive TLAS and table slot, GPU generation tags, retained hits after injected failure and withdrawal on BLAS retirement and world handoff. H2a constructs a portable per-primitive edge stream from the mesh buffers used to build the BLAS. The orientation follows transformed winding, including mirrored, compressed geometry. The new passes run in opt-in research builds.

The [L1 reflection and A0–A2 sky fixtures](../research/ray-tracing/VQ-RTL-L1/README.md) now measure the shadow of an unseen blocker in the actual Forward+ reflection pass and isolate sky versus field lighting on Windows. The direct component matched a calibrated diffuse face. Sky ambient with a lit field produced a dark underside.

[H4a and L2](../research/ray-tracing/VQ-RTL-L2/README.md) now have a parked field comparison, a reflection reach sweep and a calibrated diffuse fixture. Four diffuse samples show grain. Full-scene validation reported buffer copy hazards in both the control and experimental builds.

[A4 and V1](../research/ray-tracing/VQ-RTL-A4/README.md) add a spatial diffuse filter and carry copy dependencies across graph resets. Uranio reported zero synchronization hazards in the repeated controls. Pinning the Club visit reproduced a complete parked image. Only 446 of 560 instances had lit spans.

**Next flight gate.** Check the cost of the copy dependency with RT off and prioritize missing spans by their visible contribution. Check near contact and thin struts in motion. Compare the sky inputs at fixed exposure, including a pilot pass. Verify the optional position-fetch device and BLAS features before comparing that route. Before temporal reuse, invalidate history for changed texture pixels, rebuilt geometry and reassigned MultiMesh slots. Verify generations at presentation and qualify failures on the production binding path.

[H2b and H3](../research/ray-tracing/VQ-RTL-H3/README.md) now interpolate local frames and UVs and sample one opaque albedo texture in the hit shader. Override, repeat seam, final mip, replacement and withdrawal passed on Windows. A [four-slot trial](../research/ray-tracing/VQ-RTL-H3/README.md#bounded-residency) covers sharing, clamp, overflow and retirement. [Scalar GGX](../research/ray-tracing/VQ-RTL-H3/README.md#scalar-response) passed nine mirror checks and five Club captures. [Reflected shading normals](../research/ray-tracing/VQ-RTL-H3/README.md#reflected-shading-normals) passed nonuniform and mirrored transforms. [Live UV1 data](../research/ray-tracing/VQ-RTL-H3/README.md#live-normal-and-roughness-maps) now supports one normal and one roughness texture on registered hero materials. Mapped coats remain open.

[Offline 512² hero and 256² scenery arrays](../research/ray-tracing/VQ-RTL-H3/README.md#baked-arrays) passed BC7 and RGBA8 sampling through the mip tails on Uranio. Decode colour once. Treat masks, normals and roughness as data. [Flight albedo layers](../research/ray-tracing/VQ-RTL-H3/README.md#flight-albedo-layers) reached 34 aircraft instances over the lake. Extend residency to scenery after checking the hero result in motion. Avoid a runtime dependency on writable compressed images. Test the hit stream and retirement with GPU validation and multiple frames in flight.

## 7. Phase 3: ray tracing adds light

[H3 secondary clearcoat](../research/ray-tracing/VQ-RTL-H3/README.md#secondary-clearcoat) passed 21 checks on Windows. Keep mapped coats and ORM textures on the fallback.

### 3a. Prove one lit hit before extending reach

**L1.** Begin with a mirror, a textured test card and a blocker that shadows only the reflected card. For the first opaque diffuse target use the H1 constant material and H2a normal. Compare the textured target once H2b/H3 land. At each nearest accepted hit, compute outgoing scene-linear radiance toward the receiver. In the diffuse fixture use `Le + ρd × (E_direct + E_sky) / π`. Include source colour, cosine, secondary shadow visibility and cloud transmission exactly once. Check the engine's π convention. Apply haze to the travelled segment. Do not recurse into the same gather.

Keep the [packed-colour blocker control](../research/ray-tracing/VQ-RTL-V1e/README.md) as the paired reference. Run both arms on the same lane binary with the same sample frame. With L1 enabled, require the raw direct component at the reflected red face to fall when the blocker enters the light path. The receiver with RT specular disabled and the unblocked white reflection must stay within their repeatability bands. Then repeat with zero sun to isolate sky and emission. Use the V1c converged reference to set the expected radiance change.

Replace the old hit estimate **before** quad averaging. Blend the hit and environment with complementary weights. Pass incident reflection to the existing receiver BRDF and separate coat once. A correctly shaded metal hit needs a specular response. Retain a labelled approximation until it has one. Compare emission-only, full occlusion, coat toggle and adjacent bright/dark materials with sharing off. Proceed when an unseen blocker changes only the expected reflection and the Stik close-up improves.

**H4a.** Add a bounded terrain intersection for the parked wing. Use the actual field surface or a validated coarse proxy and the surface owner's linear colour. Choose the nearest of terrain and mesh hits. A caster-sphere early exit cannot reject terrain independently. Keep the lower hemisphere for misses. **H4b.** Extend coverage with a top-down clipmap, field-specific materials, terrain LOD and explicit invalid tiles. Test the bank, field edge, empty tile and camera teleport. Avoid a second ground bounce.

[H4b secondary materials](../research/ray-tracing/VQ-RTL-H4b/README.md) distinguish runway and mown grass on the existing field mesh. [Horizon sectors](../research/ray-tracing/VQ-RTL-H4b/README.md#horizon-crossing) closed 32,768 gaps at the 800 m seam for a banked Stik. The [moving scan](../research/ray-tracing/VQ-RTL-H4b/README.md#moving-across-the-seam) found no edge buffers for the new hits. Check residency, first-draw streaming and cost before promotion.

### 3b. Replace ambient and widen the useful field

- **L2, A4.** For cosine-weighted directions, the mean incoming radiance estimates irradiance divided by π. Sample directional sky on a free ray and L1 on a hit. Compare with A2 on identical geometry. Blend complete alternatives at the range boundary. Patch 0004 currently combines AO by minimum. Bypass both traced visibility and SSAO on the replaced diffuse term. Leave untraced materials on their existing path. Compare bent normals for the remaining IBL only. Test 1.5/3/5/10 m before changing limits. A 20 m request currently exceeds both app and engine caps. Test 4 samples first, then 8/16 only on measured regions. Prove a coloured underside, porch occlusion and constant-sky conservation.
- **L3a.** Keep one narrow reflection ray and the 0.25 cutoff. Extend 2.5 m in profiled steps up to the current 100 m engine cap. Record which off-camera surfaces actually enter the scene, including ordinary scenery within its 120 m selection rule. Test explicit coverage masks for tree crowns. Fade partial coverage and out-of-range hits to valid environment lighting. Check a hangar leaving the frame, the Stik fin, chrome and pilot view. Extend limits only if measured omissions justify the extra scene. **L3b** waits for phase 4.

[L3a hit classification](../research/ray-tracing/VQ-RTL-L3a/README.md) identifies field hits on the parked fin, fuselage and the underside of the raised wing. The 100 m reach trial remains diagnostic.

### 3c. Make the lake a separate receiver

**L4** replaces VQ-RT-R1 after M3, H4 and L3a. Trace from the actual displaced water and its wave normal, initially one ray per eligible pixel. Use the water pass or a dedicated surface-depth and normal buffer. Opaque depth sees through this surface. Sample sky on a true miss and fall back to a valid probe on unavailable data. Suppress automatic probe overwrite while traced radiance is valid. Sample the fallback explicitly per invalid pixel or hand the whole frame back and restore its mask. The static probe excludes the moving aircraft. Require that reflection on the traced path. Keep the direct sun glint in one path. Prevent feedback into the planar or probe capture.

Compare probe, planar and traced water at the same wave phase. Require correct off-screen aircraft and trees, no black frames during switching, stable shore and one highlight. Measure total marginal cost against **active** planar at its actual resolution, including extra scene work and filtering. If slower or unstable, retain planar and probe. No concurrent planar render in the accepted traced path.

[L4 water tests](../research/ray-tracing/VQ-RTL-L4/README.md) reproduced the off-screen Stik on the displaced lake. All 4,468 changed pixels matched the solid hit mask. A [single resident atlas](../research/ray-tracing/VQ-RTL-L4/README.md#aircraft-covering) restored the wing markings in the reflection. In the [active planar comparison](../research/ray-tracing/VQ-RTL-L4/README.md#active-planar-cost) traced water reduced median viewport time but added 0.66–1.42 ms at paired p95. Retain planar and probe. Verify competing skins, shore transitions and motion before considering replacement. The [moving Stik](../research/ray-tracing/VQ-RTL-L4/README.md#moving-target) tracked across 13 lake positions and recovered on the first draw after switching back from the static probe.

### 3d. Spend rays where the pilot can see the result

Compare the full-resolution inline path with a tile list only after the corresponding material and coverage guides exist. Instrument eligible pixels, queries per eligible pixel, hit rate, fallback fraction, queue overhead, and the error change per region. Keep a deterministic work order. Do not read GPU counts back to schedule the next frame.

| View | First allocation | First reduction under pressure |
| --- | --- | --- |
| Pilot, distant aircraft | Preserve thin-part coverage and the moving shadow. Keep an off-screen aircraft in reflections where visible. | Drop broad low-confidence gloss and reduce indirect updates on distant scenery. |
| Chase or parked | Protect the film, chrome, canopy and reflected wing. Use full resolution on mixed silhouettes. | Reduce rough-background work before lowering aircraft detail. |
| Lake in view | Schedule visible water tiles with valid displaced-surface data. Keep off-screen reflected geometry eligible. | Test half extent away from shoreline and aircraft edges before reverting to the validated fallback. |
| Night circuit | Preserve landing and guidance lights, housing stops and lit strip images. | Reduce decorative shadow sample counts within the chosen scene-light policy. |

[Ground sampling](../research/ray-tracing/VQ-RTL-L6a/README.md#ground-sampling) tests smaller solar and diffuse budgets on complete rough quads. The initial layer test also changed the refracted lake bed. Specializing the reduction to the consolidated field shader restored exact agreement in the lake view. Reducing diffuse samples still changes much of the foreground. The combined reduction added 4.23–4.28 ms at paired p95 over Off on the RTX 3060 Ti. Reject this High variant at 1080p.

Test each reduction against the fixed-quality control, including transitions through the classification threshold. Never change a saved setting or reduce simulation work to meet a rendering budget.

## 8. Phase 4: clean signal

### 4a. Supply the right data at the right time

**L6a.** Keep the inline full-resolution path as reference. Request depth and normal/roughness even with SSAO disabled. Decode packed roughness and the dynamic bit before reduction. Generate a validity and surface-class mask. The current pre-opaque pass lacks current-frame motion and full material data. First implement a spatial path. For eligible opaque surfaces trace at half width and height, filter diffuse and specular separately with edge-aware à-trous passes, then upsample by depth, normal, roughness and hit distance. Preserve per-sample coverage or evaluate mixed MSAA edges inline. Give transparent layers an explicit fallback. Measure bandwidth and synchronization alongside ray savings. Keep camera-dependent buffers and generations separate for magnifier, reflection and main views.

[L6a diffuse strata](../research/ray-tracing/VQ-RTL-L6a/README.md) shares four radial bands in complete 4× MSAA quads. Windows coverage and fallback checks passed. The four-sample variant is too noisy to promote. [Three-ray azimuths](../research/ray-tracing/VQ-RTL-L6a/README.md#three-ray-azimuths) reduced display error against High in both passes. The paired viewport increase stayed below 2.25 ms on Uranio.

[Half-resolution filtering on Uranio](../research/ray-tracing/VQ-RTL-L6a/README.md#half-resolution-spatial-reconstruction) reduced partial-occlusion diffuse error from 0.147 to 0.035. A thin reflected blocker disappeared between samples. Keep full-resolution mirror rays for general content.

**L6b.** For indirect history, either produce guides early or delay its separate composition until valid opaque motion exists and before downstream consumers need colour. Validate velocity sign, jitter, reversed depth and exposure. Keep state per view and provider. Only static receivers may reuse screen history for indirect light. Give moving receivers the current spatial or inline result. Reject disocclusions, moving secondary hits, changing light, new instance generations and invalid coverage. Reset on resize, seek, camera cut, world or mode switch. Keep a spatial result on rejection. Use deterministic scrambled Sobol dimensions per signal. Rotate only for accumulating signals. See [pass order and rejection tests](../research/ray-tracing/VQ-RTL-01/signals.md#make-l6-feasible-before-selecting-a-filter).

[L6b on Windows](../research/ray-tracing/VQ-RTL-L6a/README.md#l6b-post-opaque-motion) verified one-pixel motion, dynamic coverage, disocclusion and replayed starting frames. The fixed-view experiment resets the whole view when a blocker moves. On Uranio the [fractional pan](../research/ray-tracing/VQ-RTL-L6a/README.md#subpixel-motion) reduced error in four draws and rejected history on the uncovered panel region.

**L3b.** After L6, trial roughness 0.25 → 0.30 → 0.40 and 1/2/4 rays independently. For stochastic GGX use the reflected-direction PDF and replace the already integrated lobe only if the estimator includes its BRDF. Never weight twice. Stop at the last passing combination on bronze rims, film, chrome, moving reflections and cockpit glass.

[L3b on the RTX 3090](../research/ray-tracing/VQ-RTL-L3b/README.md) retained 0.25. The bronze rim still mottled at 0.30 with four rays. All 102 images matched between control and observer over 20 warm vehicle changes per arm.

### 4b. Resolve moving shadows without history

**S1.** Keep conservative cone bounds. A closest centre hit can estimate penumbra width. A miss does not clear the disc. Use off-axis blocker distances when needed, test multiple depths and take first-accepted hits only for binary visibility. For a perpendicular receiver the full projected diameter is `2d tan(0.265°)`. Project the footprint onto the actual receiver. Test 2/30/50/100/300 m, including the 24.52% strip fixture. Use 256 or more reference samples and check convergence. Preserve the [VQ-RT thin-part and visibility limits](optional-ray-tracing.md#5-budgets-and-gates).

[S1 on the RTX 3090](../research/ray-tracing/VQ-RTL-S1/README.md) passed the centre-miss strip, two depths and filter withdrawal. Four stratified rays with spatial filtering gave 75.26% visibility against the analytic 75.48%. A [moving strip](../research/ray-tracing/VQ-RTL-S1/README.md#moving-strip) cleared the previous shadow in one draw at three simulated frame intervals. Check banked aircraft and glancing angles separately.

**N1.** [Patch 0019](../../tools/graphics/raytracing/patches/0019-openrc-rt-native-light-sources.patch) accepts omni/spot IDs, separate stop distances and one shared sample count. It skips area lights. Extend the native record with aperture geometry and a per-light count before testing 4 near and 1 far rays by role. Keep a distinct housing stop distance and the [landing-light test](../research/ray-tracing/VQ-RT-N1/README.md). Keep independent light masks. Compare edge width, bias and noise with a converged reference starting at 64 samples. Keep sun and lamp shadows spatial. Use a dedicated fixture with independent samples or offline integration for both references. The live sun override tops out at 32, patch 0019 caps lamps at 8 and repeating a frozen frame repeats the same samples.

[N1 on Windows](../research/ray-tracing/VQ-RTL-N1/README.md) now tests independent disc radii, masks, stops and counts. Four rays gave a shadow width within one pixel of the analytic reference on both receivers. Both controller modes matched 32 native sources. The [disc transition](../research/ray-tracing/VQ-RTL-N1/README.md#range-crossings) reduced the largest tested adjacent shadow change in the edge fixture. Both beacon lights followed the scripted Stik range sweep. Check landing beams and the five-ray cost in live flight.

### 4c. Compare providers independently

- **C2.** Begin with the open spatial filter. Test FidelityFX reflection filtering only where history and guide requirements hold. Its single-light binary temporal shadow filter cannot consume the existing continuous multisample mask unchanged. In an optional build test pinned NRD with matching distance and normal encoding, demodulation, memory receipts and zero-history SIGMA for direct shadows. Compare one provider per signal on each actual device. Use the [memory check](../research/ray-tracing/VQ-RTL-01/signals.md#provider-memory) before building a 4K preset.
- **P1.** Treat DLSS Ray Reconstruction as a separate temporal AA and reconstruction route. Prove support through the selected API and driver, including equal input/output size if available. Feed noisy colour and matched guides. Do not stack MSAA, another upscaler or a competing filter. Composite a premultiplied prop disc once. Test withdrawal, loss of support and restoration of saved AA. Keep experimental until the D3 history question and package gates are resolved. Separate Windows Streamline upgrades from a Linux NGX Vulkan trial. No preset is prequalified.

## 9. Phase 5: bounce light, foliage and night

| Step | Experiment | Stop or expand |
| --- | --- | --- |
| L5a | Start with one fixed irradiance volume at the pavilion. Store directional irradiance and distance moments with visibility-aware weights, probe validity and relocation. Compare **replacing** L2, with A2 fallback. | Check both sides of a thin wall, doorway, changing sun and a dark room. Reject leakage and stale light. |
| L5b | Trial snapped 16³ cascades near pilot and aircraft, 16–64 rays per updated probe. Budget updates by changed cells, distance, age and visibility. Invalidate scrolled cells. Read the previous generation only for extra bounces. Share overlap. | A complete cascade costs 65,536–262,144 primary rays before hit shading. Measure bytes and age in seconds. Test a split pilot/aircraft, strobe decay and teleport. Compare a hit cache only if repeated shading dominates. |
| H5 | Before confirming a non-opaque candidate, sample the correct alpha mip and threshold. Use stable coverage for fractional leaves, true cutouts for people and the opaque fast path for trunks. Separate leaf transmission. | Test bark, gaps, wind, hedge and coverage self-shadow policy. Compare with today's hashed coverage. Probe micromaps only after measuring candidate cost, memory and fallback. |
| N2 | Begin with the [scene-light policy](adaptive-lighting-budget.md) and patch 0019 light IDs. Check the 32-source fixture and legacy positional API. Profile per-cluster overlap before testing per-pixel resampling of 8–16 candidates with 1–4 fresh shadow rays. | Include every eligible contributor with nonzero probability and correct selection weights. Compare mean and variance with exhaustive lighting on a small fixture, including co-located lights, an occluded bright one and a dim coloured one. Preserve functional light priority. |
| N3 | Use analytic strip geometry tied to an N1 omni/spot ID, or extend the area-light loop explicitly. Let the emissive surface supply its visible image. Exclude duplicate specular contributions. | Check a pulsing RGB strip over grass, a blocked lamp and its reflection separately. Keep the [night lighting](night-flight-lighting.md) owner's intensity and stops. |
| S2 | Re-test the pinned engine's contact shadows first. Trial a ≤1 m screen ray for missing grass only. Keep off-screen tree and aircraft ownership. | Compare a minimum visibility merge with the unmodified path. Reject dark fringes, grazing-angle loss and screen-edge popping. |

[The fixed volume](../research/ray-tracing/VQ-RTL-L5a/README.md) passed 18 room and pavilion checks. Distance moments alone leaked through a wall. Short visibility segments fixed the sealed case, with interpolation error near the open door. [Snapped volumes](../research/ray-tracing/VQ-RTL-L5a/README.md#snapped-cascades) passed overlap, teleport, light invalidation and seek checks on Uranio. The [Stik replay](../research/ray-tracing/VQ-RTL-L5a/README.md#stik-replay) increased prior coverage below the aircraft, with inconclusive accuracy gain and a failed runway comparison. Keep L2 as the receiver control.

[H5 cutout trials](../research/ray-tracing/VQ-RTL-H5/README.md) passed secondary shadow tests on Windows and nearest-visible-hit tests on Uranio. [Solid-marked cards](../research/ray-tracing/VQ-RTL-H5/README.md#solid-marks) now include the population shader. Club residency improved at the expense of opaque hit coverage.

[N2 on Windows](../research/ray-tracing/VQ-RTL-N2/README.md) preserved the protected lamp and recovered the exhaustive mean within the fixture tolerances. Four samples still more than doubled red variance at 16 lights. Keep the flight path exhaustive.

[N3 line visibility](../research/ray-tracing/VQ-RTL-N3/README.md) passed 21 checks including RGB pulses, occlusion and reflected highlights. The [stock night pose](../research/ray-tracing/VQ-RTL-N1/README.md#club-at-night) still needs a visibility review.

[S2 ground contacts](../research/ray-tracing/VQ-RTL-S2/README.md) removed distant tree changes in all three still views. The [camera sweep](../research/ray-tracing/VQ-RTL-S2/README.md#camera-pan) kept the outer 64 pixels clean. Up to six foreground pixels differed by more than one code on return. Keep the effect experimental.

## 10. Phase 6: top tier

- **L7.** Compare one diffuse ray per eligible pixel with L5 as a secondary cache and L6 reconstruction. Replace the receiver's previous indirect estimate. Stop if the ordinary circuit does not gain enough to justify it.
- **P2.** Accumulate linear samples at one frozen state. Reset on camera, lighting, material, weather, tick or geometry changes. For replay, accumulate one selected pose at a time. Compare independent batches with Cycles. Never use the same estimator as its sole reference.
- **S4.** Try shadow-mapped volumetric shafts at low density. Test a traced alternative only for a documented range failure. Protect aircraft contrast against haze. Each step must beat its phase 5 control independently.

[L7 on Uranio](../research/ray-tracing/VQ-RTL-L7/README.md) recovered the changing second bounce using L5 and L6. The [moving receiver test](../research/ray-tracing/VQ-RTL-L7/README.md#moving-receivers) covers a short chase. The ordinary circuit comparison remains open.

[P2 on Windows](../research/ray-tracing/VQ-RTL-P2/README.md) exported a 256-sample HDR frame. Independent P2 and Cycles batch averages differed by 0.00114 RMSE over the measured patches. [Recorded Stik poses](../research/ray-tracing/VQ-RTL-P2/README.md#recorded-poses) now produce linear HDR batches on Uranio. Returning to tick 120 repeated both EXRs exactly. Full-scene calibration remains open.

[S4 on Windows](../research/ray-tracing/VQ-RTL-S4/README.md) reduced Stik contrast at 20 and 50 m. Retain ordinary fog. No range fault justified a traced alternative.

## 11. Licensing track

C1/C3/C4 run with the [package owner](../../tools/graphics/native/README.md) before public distribution of any NVIDIA package, including the existing one. C2 is the optional implementation in phase 4. Preserve [project licensing](../../LICENSING.md) and the [licensing record](../research/ray-tracing/2026-12-13-rtx-sdk-licensing.md). Record the terms of each **actual drop**. This plan grants no redistribution permission.

- **C1.** Keep OpenRC and the open build independent. List component, source, version, hashes, licence revision, allowed files, notice and excluded developer tools per platform. Fetch restricted sources outside the repository. Review generated shader blobs as well as libraries and archives. Verify a clean build without vendor downloads.
- **C3.** Review attribution, mark approval, splash, about box where present, credits, end-user terms, first-run notice and release notification per SDK. Check the [DLSS supplement](https://github.com/NVIDIA/DLSS/blob/main/LICENSE.txt) separately from [NRD](https://github.com/NVIDIA-RTX/NRD/blob/master/LICENSE.txt) and Reflex. Record answers on free distribution, mirrors and acceptance. Keep packages private while required rights or approvals are unresolved.
- **C4.** The Windows package notes and [FAQ](../../tools/graphics/native/README.md#can-i-use-this-package-for-certified-training-or-vehicle-control) state the recreational simulation scope. New product receipts inventory staged notices for C1. Exclude certified training and real vehicle control. Reopen review on a scope change.

## 12. Budgets and verification

D5 working limits are **total added GPU time over lane Off** on the same shared inputs. Freeze after L1/L2 measurements. Start every device at actual 1920×1080 before its larger target. Retain [VQ-RT tier and Off limits](optional-ray-tracing.md#5-budgets-and-gates). A candidate pays for the work it uses, including acceleration structures and reconstruction.

| Device and output | Candidate | GPU p95 of paired differences | Added peak VRAM |
| --- | --- | ---: | ---: |
| RTX 3060 Ti 8 GiB · 1080p | High, lit near reflections, skylight and eligible lake | ≤2.5 ms | ≤256 MiB |
| RTX 3090 · 1440p | Maximum trial with filtering and probes | ≤4 ms | ≤512 MiB |
| RTX 5090 · 4K | Maximum experiments selected by evidence | ≤6 ms | ≤512 MiB |

**Cost.** See the [measured ranges and decisions](#qualification-priorities). Use at least three alternating pairs on an idle host, at least 10 s warmup and 60 s measured per arm. Size the fixed sample tape in a pilot run for the faster arm to exceed 60 s. Run the same tape to completion in every arm and round. If any run is too short, extend the tape and rerun the series. Report each round and range using the [paired cost tool](../../research/performance/raytracing/realism/README.md#paired-gpu-cost). Require every valid paired p95 within budget. An overrun fails the proposed preset. Incomplete or disputed evidence stays inconclusive. Do a separate live-flight run for pacing. Report CPU main-thread delta (≤0.25 ms), render work, waits, process-loop p95/p99 (≤18/25 ms), sim/wall (0.99–1.01), stalls, memory peak and 20 warm transitions. Keep shared visual changes in the common +0.5 ms p95 allowance. A shared host cannot settle sub-0.2 ms claims. Label missing hardware rows.

**Quality.** Before seeing candidates fix views, masks, exposure, viewing conditions and tolerances. Estimate repeatability from independent same-build runs and reference convergence. For each region and metric freeze an absolute tolerance equal to the larger of the observed repeat spread and change after doubling reference samples. If the spread obscures the target, improve the reference or repeat the run. For stochastic candidates use at least three independent paired seeds and compare the median of the paired metric changes. For deterministic paths verify repeat identity. Require target-region mean FLIP improvement beyond repeatability on each targeted view, with region p95, edge width and signed linear error reported. Other views stay within the predeclared repeatability band of their baseline error. Separate HDR-FLIP from display FLIP. Match colour transforms. Compare fixed-rate clips with ColorVideoVDP and inspect the worst frames. Report shadow displacement, vacated-region residual contrast and decay in milliseconds. A visible trail, lost orientation or new flicker fails regardless of the average. Use noon shade 15–25% only as a diagnostic on the same diffuse patch. Compare 25° and 6° sun, haze and overcast with their own references.

[Off and Full on Uranio](../research/ray-tracing/VQ-RTL-V1d/README.md#accepted-inputs) matched all 481 recorded reference-backend samples on the same lane editor. [Every frame through a camera cut](../research/ray-tracing/VQ-RTL-V1d/README.md#continuous-frames-and-camera-cut) now has a matching pose at 60 Hz with the 4/3/1 `balanced` trial. [Live Windows flights](../research/ray-tracing/VQ-RTL-V2/README.md#real-time-chase) held the pacing limits on repeat. The [native chase replay](../research/ray-tracing/VQ-RTL-H3/README.md#native-chase-replay) matched all 481 states in four Full arms. [Native Linux flights](../research/ray-tracing/VQ-RTL-V2/README.md#native-linux-chase) met repeat pacing limits but added 0.534 ms per frame on the main thread. The [21 returns including 20 warm transitions](../research/ray-tracing/VQ-RTL-V2/README.md#home-transitions) cleared the sampled RT counters at Home. The earlier timeout, exit diagnostics and peak allocation remain open.

**Release evidence.** Record source review, software tests, GPU results, pilot review and package checks separately. Run validation and synchronization checks, F2 and affected fixtures on Windows and Linux. Verify the same accepted simulation tape and backend with RT Off and On. Preserve [render rules](../../app/render/AGENTS.md), [verification scope](../tools/shared.md#verification-scope), [shadow ownership](shadows.md) and the display priorities in [AGENTS.md](../../AGENTS.md). Follow companion pins through [rebind.py](../../tools/companions/rebind.py) for changed presentation sources. Request blinded review of ordinary circuits before promotion.

## 13. Risks and stop rules

| Failure | Immediate action |
| --- | --- |
| Unknown hit, proxy or stale generation | Keep the shadow owner. Use validated colour or environment, count failures and hold the new path. |
| Device loss, build failure, unsupported feature or scene replacement | Stop submission, restore valid ownership and effective settings, retire after fences. Exercise crash recovery and unsupported launch. |
| Port changes a deterministic frame | Keep the reference path active alone. Compare ordered inputs before changing lighting. |
| Temporal trail, edge loss or unstable water | Revert that signal to spatial or inline, or restore probe/planar. Check membership and raw rays first. |
| Probe leak, energy growth or missing coverage | Revert to L2/A2. Inspect moments, ownership and stale cells. |
| GPU or memory overrun | Reject the proposed preset. Test one reduction at a time on the offending signal. Recheck quality and preserve the user's stored override. |

## 14. Decisions

The [delegated decisions](../decisions/graphics-policy.md#ray-traced-realism-adds-light) retain their IDs. This audit refines the implementation order and evidence required for adoption.

| ID | Direction and boundary |
| --- | --- |
| D1 | Directional ambient, lit ground, traced sky and probe GI. Replace overlapping terms. |
| D2 | All-day AgX candidate with the readability gate and PBR Neutral fallback. |
| D3 | Probe history and motion-gated screen history on static receivers only, both for indirect light. Whole-frame temporal reconstruction needs explicit resolution before promotion. |
| D4 | Open baseline plus optional NVIDIA components. Select filters per signal and package. Compare RTXDI for N2 and SHaRC for L5 only against a working open control. |
| D5 | Working budgets in section 12. No performance inference from a GPU name. |
| D6 | Relative lighting units and calibrated cards until S3. |
| D7 | [Maximum trial](../research/ray-tracing/VQ-RTL-D7/README.md) adds combined lighting at High sample counts. The opt-in [settings](../../app/render/ray_tracing/settings.gd) path covers UI, persistence, Restore and capability fallback. Keep Scene lights Maximum independent. |
| D8 | Physically based sky under the sky owner's gates. |
| D9 | 512² and 256² starting texture sizes subject to measured quality and residency. |
| D10 | C++ scene service and native GPU work with GDScript orchestration. |

## 15. Toolbox

Start with the [audit's implementation references](../research/ray-tracing/VQ-RTL-01/README.md), [GPU fixtures](../../research/performance/raytracing/README.md), [offline controls](../../research/performance/raytracing/realism/README.md) and [original survey](../research/ray-tracing/2026-12-13-toolbox-survey.md). Pin the version, licence, inputs and output identity for each adopted tool. A survey entry is a candidate. A completed test on the target build determines support.
