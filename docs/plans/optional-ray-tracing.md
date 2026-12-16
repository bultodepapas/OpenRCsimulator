# Optional ray tracing (VQ-RT)

**Experimental · reviewed 15 December 2026 against `1812e1bea`.** The official engine offers a vehicle shadow. The patched engine adds scene lighting. No RT configuration has passed product qualification. [Start the next task](ray-tracing-execution.md#start-here) · [Step status](#60-status) · [Evidence index](../research/README.md#ray-tracing) · [Realism experiments](ray-traced-realism.md) · [Roadmap](../../ROADMAP.md#graphics-landscape-and-readability)

Visual quality owns the image, GDU/DT the engine and package, VQ-04b shadows, FW/TOD/SUN lighting, L/LU/SC scenery and UI settings. Use `VQ-RT-` for the steps below. The [original inputs](../research/ray-tracing/2026-12-11-plan-inputs.md) cover the pin, hardware and external audits.

## 1. Outcome and scope

Rasterization remains the primary renderer and fallback. The [settings resolver](../../app/render/ray_tracing/settings.gd) chooses a request for a fresh profile or Restore defaults. [Flight setup](../../app/render/ray_tracing/flight_session.gd) checks whether it can run.

| Build | Default request | What can run after admission |
| --- | --- | --- |
| Official engine | Off | Aircraft shadows uses the screen composite (A2). Full falls back to that same shadow with a notice. A batched flight shell such as the Extra 300 EP keeps raster shadows. |
| [Patched engine](../../tools/graphics/raytracing/README.md) with scene queries available | Full | Integrated shadows (B). Full adds engine-managed casters, vegetation coverage, local lights, ambient and specular occlusion, approximate hit colour and emission. |
| [Optional realism build](../../tools/graphics/raytracing/README.md#optional-realism-experiments) | Same as the patched engine | Explicit trials add lit hits, diffuse replacement and water. [Maximum](../research/ray-tracing/VQ-RTL-D7/README.md) is a separate quality opt-in. |

The [standalone C++ lab](native-shadows/README.md) runs raster shadows only. Its [optional RT subphases](native-shadows/ray-tracing.md#implementation-subphases) remain proposals. The engine tiers below each need their own benefit and budget evidence.

| Tier | Target result | Family |
| --- | --- | --- |
| 1 | The aircraft casts a geometrically exact sun or moon shadow at any distance and on every surface, with a penumbra that widens with height. Sharp self-shadowing of tail, struts, gear and control surfaces. | S |
| 2 | Buildings, props, people, vehicles and terrain features cast ray-traced shadows; shadow maps keep only vegetation. | S |
| 3 | Night lights cast ray-traced shadows: aircraft LEDs and landing lights no longer shine through the airframe, and field lamps shadow the aircraft and objects on the ground. | N |
| 4 | Ray-traced ambient occlusion: the aircraft and field objects stay grounded under overcast sky, at dusk and at night, when there is no sun shadow. | O |
| 5 | Vegetation joins the ray-traced scene through a material table with alpha. | M |
| 6 | The lake reflects the real scene, including the aircraft, without rendering the world a second time. | R |
| 7 | Indirect light from ground and sky on the aircraft and under cover. Conditional. | G |
| 8 | Path tracing with NVIDIA's reconstruction for the fastest cards, and as a reference for stills and replays. Conditional. | P |

Inputs for tiers 3 to 6 beyond the first delivery: [content census and technique review](../research/ray-tracing/2026-12-11-next-tier-inputs.md).

[VQ-RTL](ray-traced-realism.md) owns lit reflections, field and sky response, water and bounce experiments following the [image review](../research/ray-tracing/VQ-RTL-00/README.md).

The owner's target, stated on 2026-12-11, is ray tracing across the whole game: sun and moon shadows, the aircraft, lighting, night flying, LEDs and lamps. The hardware ladder is the RTX 3060 Ti first, then the RTX 3090, then current top cards with NVIDIA's technologies.

| Hardware class | Intended preset | Tiers |
| --- | --- | --- |
| RTX 3060 Ti class, 8 GiB | Ray tracing: shadows | 1, 2, and 3 with a small light count |
| RTX 3090 class, 24 GiB | Ray tracing: full hybrid | 1–6 |
| RTX 5090 class | Ray tracing: maximum | 1–7, and 8 through the NVIDIA lane |

These are targets to qualify, not measurements.

Out of scope: any change to simulation, physics, collision, replay or the 240 Hz clock; Compatibility and Mobile renderers; frame generation; making ray tracing a default on the official engine or an Automatic recommendation.

## 2. Starting point

| Baseline on 11 December 2026, before implementation | Evidence |
| --- | --- |
| The pinned engine exposes BLAS, TLAS, ray-tracing pipelines and the `SUPPORTS_RAY_QUERY` flag to scripts. It has no BLAS refit or compaction and no acceleration-structure address getter. Vulkan only. | [API probe](../research/ray-tracing/2026-12-11-plan-inputs.md#11-pinned-engine-api-executed) |
| `tlas_build` requires a nonzero hit-SBT range even for ray queries; upstream closed the fix unmerged. | [Godot review](../research/ray-tracing/2026-12-11-plan-inputs.md#31-godot-upstream) |
| Uranio's RTX 3060 Ti (8 GiB) exposes the full Vulkan ray-tracing extension set inside its test container. | [Host probe](../research/ray-tracing/2026-12-11-plan-inputs.md#12-uranio-test-host-executed) |
| At intake the application lacked a `CompositorEffect`, compute shader or ray-tracing code. High used Forward+ with SSAO. SSR, SSIL and SDFGI were inactive. | [`high_graphics_profile.gd`](../../app/render/high_graphics_profile.gd); source search of `app/`, 2026-12-11 |
| One `DirectionalLight3D` named Sun serves sun and moon. [`ShadowSettings`](../../app/render/shadow_settings.gd) is the single owner of directional shadow policy and returns the casting sun for a world. Native shadow distance is 100–600 m; beyond its fade the aircraft uses a projected cue. | [`atmosphere.gd`](../../app/render/atmosphere.gd) · [`shadow.gd`](../../app/render/shadow.gd) · [shadow plan](shadows.md) |
| Aircraft meshes carry render layer 1 and the magnifier layer. Layer and mask tests pass on any shared bit. | [`magnifier.gd`](../../app/render/camera/magnifier.gd) |
| Near grass, the treeline and field-tree detail cast no shadows. Imported vegetation casts through MultiMesh batches with wind in the vertex shader and alpha-tested leaves. | [`imported_vegetation.gd`](../../app/scenery/imported_vegetation.gd) · [`near_grass.gd`](../../app/render/near_grass.gd) |
| The Extra 300 electric flight shell draws through server-only instances, including a shadow-only silhouette. | [`aircraft_flight_shell.gd`](../../app/render/aircraft_flight_shell.gd) |
| Ground and field shaders already consume projected-shadow and cloud-shadow textures in their sun term. | [`field_projected_shadows.gd`](../../app/render/field_projected_shadows.gd) · [`cloud_shadow_map.gd`](../../app/render/cloud_shadow_map.gd) |
| The project default is 4× MSAA, and Automatic graphics selects 2× to 8× by GPU class. A design limited to MSAA Off would exclude the default configuration. | [`project.godot`](../../app/project.godot) · [Automatic graphics](automatic-graphics.md) |
| A separate Metal ray-tracing experiment exists for Apple Silicon and its product gate is closed. | [MetalFX plan, section 8](apple-metalfx.md#8-denoised-upscaling-and-its-rt-prerequisite) |
| The Windows NVIDIA package is built from a fork whose main addition is a path tracer with DLSS Ray Reconstruction. OpenRC uses only its DLSS and Reflex parts. | [NVIDIA review](../research/ray-tracing/2026-12-11-plan-inputs.md#32-nvidia-fork-and-vendor-sdks) |

**Answered by F2 on 2026-12-11** ([record](../research/ray-tracing/VQ-RT-F2/README.md)):

1. `SUPPORTS_RAY_QUERY` returns true on the pinned binary on RT hardware.
2. `rayQueryEXT` compiles, validates and traces correctly in an RD compute shader and in a fragment shader.
3. A TLAS built with a minimal pipeline and one shared hit-SBT range is traced correctly by ray queries.
4. A ray-query front face is counter-clockwise from the ray origin, the opposite of Godot's raster front face. Casters are traced two-sided.
5. `blas_create` accepts wrapped spans, zero counts and undersized strides. The application validates geometry before creation.

**Still assumed:** spatial `.gdshader` code cannot issue ray queries, which is why the integrated form needs an engine patch; and every statement about AMD and Intel drivers, for which no hardware is available.

## 3. Design decisions

1. **Hybrid.** Rasterization draws primary visibility, materials, sky, transparency and UI. Ray tracing replaces one lighting term at a time.
2. **Ray queries, not pipelines.** Every effect in tiers 1–7 is a visibility or short-range query. Inline queries need no shader tables and, by the Vulkan specification, run in compute and fragment shaders on any driver that exposes them.
3. **Three integration designs.** A1 remained a feasibility experiment. A2 and B run in the application.
   - **Seam A1, official engine, shadow window.** A compute pass traces the aircraft from a sun-aligned window of ground texels around its shadow and writes a visibility texture. OpenRC's own ground and field shaders sample it in their sun term, where the projected cue is applied today. Lighting is correct by construction, MSAA is unaffected, and the ray count is a fraction of a full screen. Receivers are limited to the shaders that sample it.
   - **Seam A2, official engine, screen composite.** A `CompositorEffect` compute pass after the transparent pass traces from the resolved depth and scales the colour by a diffuse lighting model. The S1 probe matched the position and darkness of the shadow map under 4× MSAA on the sampled receivers. It cannot separate specular light, emission or other lights from the sun's share. [S3](../research/ray-tracing/VQ-RT-S3/README.md) selected it for the experimental option.
   - **Seam B, patched engine, integrated.** The Forward+ scene shader issues the sun visibility query itself in the directional-light path. The result is the light's own shadow term for every receiver that uses the engine's light path, including transparent surfaces and custom `light()` functions, and it is evaluated per shaded fragment under MSAA.
4. **No screen-space shadow history.** Soft shadows come from several solar-disc samples, not from one sample plus a temporal denoiser. A fast aircraft's shadow then cannot lag or ghost, no guide or motion buffers are needed, and the 56 bytes per pixel of the audited design disappear. If the result is too noisy or too slow, the fallback is a spatial-only filter, which cannot lag.
5. **One owner per caster.** When tracing replaces a shadow-map caster, admit its contribution once. The lit term takes the minimum of the two visibility results. [Coverage marks](#42-scene-contract) extend this design to vegetation.
6. **Ray tracing refines native shadows; it does not override the player's shadow choice.** It is effective only while the native directional shadow is effective for the selected light. With the shadow technique set to Projected or Off, it stays ineffective and says why.
7. **Caster registration.** The composite uses a script registry. The integrated scene takes marks from the application. Compare each against the raster caster census in F5.
8. **Thin engine lane.** Engine patches are limited to RD repairs and one lighting seam per tier, kept separable from the vendor upscaler patches and offered upstream where they are general fixes.
9. **Reference is ray-traced ground truth.** Visibility is judged against a many-sample trace of the intended geometry, not against the shadow map. Darkness is judged against a relit reference.
10. **Admission by capability and self-test.** The [runtime checks and gaps](#46-settings-admission-and-fallback) distinguish device eligibility from qualification.
11. **Requested, effective and observed state stay distinct**, following the reconstruction and shadow settings.
12. **Linux on Uranio is the first development row**, Windows the first packaged row.
13. **Spike before specification.** Steps F0–F6 are specified in full. The shadow and engine steps are specified to the level their inputs allow and are re-planned, not stretched, after F6. Later tiers get their own specification when their trigger fires.

The [evidence record](../research/ray-tracing/2026-12-11-plan-inputs.md#22-changed-with-reasons) explains where these differ from the audited plan.

## 4. Architecture

### 4.1 Components

| Source or evidence | Responsibility |
| --- | --- |
| `app/render/ray_tracing/settings.gd` | Pure normalization and effective-policy resolution with reasons. No GPU objects. |
| `app/render/ray_tracing/capabilities.gd` | Feature flags, deny list, driver and memory checks, self-test result, crash latch. |
| `app/data/gpu/ray_tracing_policy.json` | Deny list and driver minimums as data, with provenance, so they change without code. |
| `app/render/ray_tracing/scene_registry.gd` | Caster records, ownership, BLAS cache, TLAS instance list, generations. |
| `app/render/ray_tracing/controller.gd` | Per-world activation, per-frame update, retirement, status receipt. Render-only consumer. |
| [Flight session](../../app/render/ray_tracing/flight_session.gd) and [admission](../../app/render/ray_tracing/admission.gd) | Request routing, device facts, self-test record and recovery. |
| [Shadow composite](../../app/render/ray_tracing/shadow_composite.gd) | A2 on resolved depth. |
| [Engine scene](../../app/render/ray_tracing/engine_scene.gd) | Marks casters for the native renderer and reads scene status. |
| `app/tests/test_rt_*.gd` | Policy, settings, registry and lifecycle tests. GPU tests must fail, not skip, when run without a device. |
| `research/performance/raytracing/` | Known-answer fixture, feasibility microbenchmarks, reference tracer. |
| `tools/graphics/raytracing/` | Engine-lane intake, ordered patches, build and verify wrappers, following [`tools/graphics/native/`](../../tools/graphics/native/README.md). |
| `docs/research/ray-tracing/<step>/` | Step evidence. |

The script registry serves A2 and the integrated aircraft-only path. Full on the patched engine uses the engine scene. [VQ-RTL-E1/E2](ray-traced-realism.md#2a-preserve-behaviour-during-the-port) measures and moves further per-frame work into native code.

### 4.2 Scene contract

- **Script geometry.** Build each BLAS from decoded mesh surface arrays into buffers owned by the registry, once per unique mesh, surface and LOD identity. Do not assume raster vertex buffers are usable as build inputs. Validate spans and indices on the CPU, with 64-bit arithmetic, before any build.
- **What is traced.** Use the highest-detail geometry for ordinary rigid parts. For a batched flight shell, the [engine scene](../../app/render/ray_tracing/engine_scene.gd) marks the shadow silhouettes once per carrier. The script registry refuses the shell.
- **Which parts cast.** A part casts in the ray-traced scene exactly when it casts natively. Alpha-blended canopies, the propeller blur disc, smoke and flames do not cast. An alpha-tested aircraft part stays raster-owned until tier 4 and is listed by the census.
- **Traced-only casters (engine scene).** Field objects whose own shadow is off only because a shadow map for them was too costly also cast in the ray-traced scene: parked cars, parked aircraft, rocks, and static meshes outside the three cells that have projected cues. The Club census found that every such batch is built with shadow casting off, so the first rule alone would leave the field without them. There is nothing to hand over for these: they have no shadow-map shadow and no cue. Flat overlays, decals, people and anything that alpha-tests or moves vertices stay out.
- **People as traced-only casters (M1a, engine scene only).** An exception to the rule above, made by an explicit rule for the people's shader: people batches whose only sun cue is the contact patch (the workers on Club) are traced-only casters and are never owned. They are traced in their rest pose as solid triangles, with two accepted approximations: the shader's vertex motion (head turn about the neck, centimetre sway, hem flutter) is ignored, and alpha-cut texels such as brows and hair edges cast solid. A batch the field policy casts natively keeps that shadow with its real alpha cut, and a batch that a projected cell cue may draw is traced only while those cues are off. The person contact patch does not follow the sun and stays. Patch 0015 supplies the solid coverage mark for these batches.
- **Vegetation and coverage marks (M1b, engine scene only).** With lane patch 0015 every marked people batch gets a solid coverage mark, and trees with real 3D geometry and the club hedge join by an explicit allow-rule for their builders' own materials: the vegetation builder's batches of catalog role "tree" (tree-wind shaders or opaque and alpha-cut standard materials) and, under a Scenery hedge, the clump quads and twig meshes. Foliage blocks light in the engine's fixed pattern with the fraction of the leaf texture that passes the material's alpha cut, measured once per texture on the CPU and clamped to 0.15–0.95; the pattern has about one cell per 10 cm of the median leaf-card edge, 2–16 per triangle. Accepted approximations: the rest pose (wind is ignored), LOD 0, a pattern that ignores the leaf texture, and the bark of a tree-wind mesh takes its foliage's coverage because the engine treats that shader's discard as solid. Front trees and hedges have no other sun shadow and are traced only. An in-field tree that casts in the shadow maps is handed over like a prop; when the scenery also draws its sun-following contact hull, it is traced only while the projected cues are off. Camera-facing cards (distant treeline, hedge impostors, woodland cards) and all ground cover stay out. Vegetation has its own reach and a nearest-first budget of 1,024 TLAS instances and 4 million instanced triangles inside the engine's 4,096: hedge meshes within 700 m, tree batches within 300 m by default because the 3D front trees 300 to 600 m away cost about 0.5 ms a frame on the RTX 3060 Ti for shadows the pilot can hardly see (`--rt_vegetation=<metres>` up to 700 for measurements). On Club the default therefore traces the hedge, and the in-field trees while their contact hulls are not drawn. Set `vegetation_casters` to false to disable this collection. An engine without the coverage method keeps the M1a behaviour.
- **Rigid parts.** One BLAS per rigid part. Control surfaces, gear, propeller and flight-shell carriers move by instance transform only. Nothing is refitted.
- **Per-frame and replaced meshes.** Crash fragments, wreck parts and any mesh rebuilt during flight are not admitted in tiers 1–2. When the aircraft breaks, ray tracing for that aircraft retires and its casters return to the shadow maps.
- **Static world.** S5 proposed merging opaque casters. [E4](#63-engine-lane-and-integrated-shadows) instead shares mesh surfaces across instances in the engine scene.
- **TLAS.** Rebuild every frame with fast-trace preference.
- **Casters, not the frustum.** The TLAS holds every registered caster that can shadow a visible receiver, including offscreen ones.
- **Masks.** Apply the full-width native layer and cast-shadow tests before admission. Admitted instances use one fixed instance mask.
- **Facing.** Preserve double-sided and mirrored parts through instance flags. Test rays from both sides.
- **Level of detail.** Offset each ray origin along the geometric normal by a distance proportional to the pixel footprint at that depth, which bounds the raster LOD error, plus a scale-aware minimum.
- **Lifetime.** Every record carries a world generation. Retire GPU objects after their last dependent frame completes. Changing or freeing a mesh never invalidates a submitted frame.
- **Deformation.** Wind-deformed and skinned geometry stays with the shadow maps unless a measured per-frame rebuild fits the budget.

### 4.3 Caster ownership and composition

For each shadow-map caster, exclude it from the selected light's shadow map only while its traced replacement is effective. Restore it on handback.

1. **Mechanism.** The [controller](../../app/render/ray_tracing/controller.gd) can disable per-instance casting on the script path, affecting other lights too. With [engine ownership](../research/ray-tracing/VQ-RT-E4/README.md#patches-0008-and-0011-on-the-gpu), the engine decides before sun culling each frame. F5 still needs rendered proof across views and transitions. A light-mask alternative requires separating shared aircraft, magnifier and flight-shell layers.
2. The lit term for the selected light is `min(shadow_map_visibility, ray_traced_visibility)`, followed by the light's existing opacity, fade and cloud multiplication, applied once.
3. Ray tracing follows `ShadowSettings.casting_sun(world)`. When that returns no light, because of technique, source veto, low-sun fade or zero energy, ray tracing is ineffective.
4. **Transitions.** Ownership changes and the TLAS for a frame are published together before that frame is drawn. A build failure at that point flips ownership back before the draw. A failure detected later, such as a lost device, may leave the aircraft without a sun shadow for a measured number of frames; S1 records that number and it must not exceed two.
5. **Projected cue.** The Sun cue is suppressed only after the controller has confirmed a good ray-traced frame, and returns at once when ray tracing stops being effective. The integration points are `native_handoff` and `cue_strength` in [`shadow.gd`](../../app/render/shadow.gd). The Vertical pilot aid is untouched.
6. **Receipt.** `ShadowSettings` reports ray tracing as the owner of the affected casters, so diagnostics do not show the sun as not casting.
7. Ownership is per world. Each viewport that renders the world either traces the same scene or has a declared, tested omission. With seams A1 and A2 the lake reflection and the magnifier inset are declared omissions; they must show neither a doubled nor a wrong-side shadow.
8. Verify the selected light by identity every frame. Lightning adds a second directional light.

### 4.4 Sampling

- **Hard.** One ray toward the light centre, terminate on first hit.
- **Soft.** Stratified samples on the solar disc at the effective angular size, 0.53° for the sun: 4, 8 or 16 by quality level, every one traced.
- **Early-out by bounds, not by probes.** A receiver whose cone toward the light disc misses every caster's bounding sphere is lit without tracing. The test is exact and has no noise. Inside the cone all samples are traced.
- **Rotation.** A per-pixel or per-texel pattern, advanced by a render-frame index only when a temporal antialiasing or reconstruction provider is active. The index is owned by the controller, pinned by capture tools, and never read from `TIME`, simulation random streams or weather.
- **Withdrawn:** three probe samples that skip the rest when they agree. F6 measured it: at 100 m it lost more than half of the penumbra and left speckle ([record](../research/ray-tracing/VQ-RT-F6/README.md)).
- **Open:** with MSAA alone the pattern is fixed on screen and a moving penumbra can shimmer; four samples quantise visibility to steps of 0.25; a close view where the footprint fills the screen costs 1–4 ms at 16 samples. S2 measures the first two; the third needs per-part bounds or a sample cap.

### 4.5 Frame order

1. Simulation commits its tick. Presentation interpolates and poses the aircraft.
2. The flight shell and camera run their late updates.
3. On `RenderingServer.frame_pre_draw`, the controller snapshots registered transforms, updates changed BLAS, rebuilds the TLAS, publishes the frame's parameters and applies any ownership change. With a separate render thread the GPU calls run on that thread.
4. Seam B traces during lighting. The [A2 composite](../../app/render/ray_tracing/shadow_composite.gd) runs after transparency and uses resolved depth. It can darken a transparent layer over a shadowed pixel. The proposed A1 window stayed outside the flight path.
5. Nothing flows back to simulation.

F5 requires a test that moves a registered node after the other presentation updates and checks the traced transform against the drawn one.

### 4.6 Settings, admission and fallback

[Display preferences](../../app/app_state/display_preferences.gd) store `ray_tracing` (Off, Aircraft shadows, Full) and `ray_tracing_quality` (Low, Medium, High). Restore follows the [engine defaults](#1-outcome-and-scope). Automatic never opts in. A saved Maximum request survives a build change and uses High without the [research opt-in](../../research/performance/raytracing/realism/README.md#maximum-trial).

- **Player path.** The menu and direct `--rt=settings` use the preference, admission and crash marker. Direct launches without `--rt` use the engine default and do not create the marker. Explicit `--rt=aircraft_shadows` and `--rt=full` are developer overrides that bypass admission. They cannot verify player recovery.
- **Eligibility.** [Settings](../../app/render/ray_tracing/settings.gd) requires Forward+, the main viewport, native directional shadows and a supported activity (fixed wing, helicopter, ground vehicle, multirotor or airship). The [UI](../../app/ui/settings_screen.gd) estimates eligibility for the selected vehicle. Stock aircraft with a flight shell require Full and engine scene queries. Flight checks the actual visual and caster scene. Check the controller’s `owns_aircraft` status for shadow ownership and magnifier handoff.
- **Device.** [Capabilities](../../app/render/ray_tracing/capabilities.gd) checks ray queries, pipeline support for the hit-SBT workaround, adapter type, deny patterns and comparable driver versions against [policy](../../app/data/gpu/ray_tracing_policy.json). A pending [self-test](../../app/render/ray_tracing/self_test.gd) can start the test. A failed result or open crash marker blocks activation. The key includes adapter, driver and build.

The player route records a random session token and holds an ephemeral UDP lease on loopback. It sends no packets. Saving Off leaves a held lease alone. Clean retirement checks the token before removing the marker. A busy file transaction or unavailable lease blocks acquisition. A crash during the short file transaction can leave a `.lock` directory beside the marker. Remove an abandoned directory only after closing all simulator instances. Older markers lack ownership data, so close older builds before using Off to recover them.

**F3/F4 audit findings.** These are code paths to exercise before qualification.

| Gap in the current path | Closure check |
| --- | --- |
| [Flight setup](../../app/render/ray_tracing/flight_session.gd) requires a verified marker before creating the controller. Settings can clear an abandoned marker when the player saves Off. | Exercise write failure, competing launches, interrupted ownership and recovery on each packaged platform. Check that the request survives raster fallback. |
| `device_facts()` supplies zero for VRAM and required MiB. `evaluate()` skips the memory check at zero. The [policy tests](../../app/tests/test_rt_capabilities.gd) allow unknown memory and driver versions. | Supply measured requirements and available device facts. Test unknown, insufficient and sufficient memory and unreadable drivers. Report unknown coverage explicitly. |
| `tested_hardware` uses an adapter substring and a comparable driver. The sole policy entry covers a Linux RTX 3060 Ti extension probe. Its OS, exact driver and scope are ignored. | Distinguish a probe from a qualified configuration. Vary OS and driver for the same model and verify the untested warning. |

**Acceptance contract.** Preserve the request and recover to raster on failure. Retire GPU resources after completion. Verify no recurring scans, builds or traces while Off, including after deactivation. Check compilation at loading boundaries, requested and effective telemetry, Keep, Revert and Restore on both engines.

### 4.7 Engine lane

| Patch | Content | Needed for |
| --- | --- | --- |
| Lane | Intake of the official pin, ordered and hashed patches, matched editor and export templates for Linux then Windows, isolated import caches and player profiles, own native-kernel, companion and package identity. | Everything below |
| RD repairs | Whatever F2 finds: ray-query-only TLAS without a hit-SBT range, checked 64-bit span arithmetic, the SPIR-V target for query shaders, any defect the validation layers report. | Removing the pipeline workaround; safety |
| Sun seam | A separate scene-shader version, compiled only on devices with ray query, that binds the TLAS and issues the sun visibility query in the directional-light shadow path. A server call sets scene, light identity and parameters per world; another returns status. Ordinary devices keep the unmodified shader. | Seam B |
| Light seam | Ray-traced visibility for chosen omni and spot lights in the same light loop. | Tier 3 |
| Occlusion seam | Ray-traced gather feeding the existing ambient-occlusion buffer. | Tier 4 |
| Later seams | Specified by their tier. | Tiers 5–8 |

- Leave Compatibility and Mobile compiling. Do not adopt a path-tracing fork as the application engine.
- The sun seam reaches receivers that use the engine's directional-light path. A shader that computes its own lighting does not see it; S4 lists those shaders.
- The ray-traced term keeps the light's opacity and cloud multiplication but is not cut off by the shadow-map distance fade, so the aircraft shadow survives beyond the native range.
- Known costs to measure, not assume: compile time for the extra shader version across every scene-shader permutation, and the effect of a query loop on the lighting shader's speed for fragments that never trace.
- The API is tagged experimental upstream. Start the lane on the engine pin that main carries at that time, and prefer starting after a pin move to 4.8 stable.

## 5. Budgets and gates

These are proposed limits to freeze in F0. They are not measurements. Reference device: RTX 3060 Ti at an actual 1920×1080 output and internal resolution.

| Gate | Limit |
| --- | --- |
| Frame pacing | Existing gates: process-loop p95 ≤ 18 ms and p99 ≤ 25 ms, simulation-to-wall ratio 0.99–1.01, in ordinary flight. |
| Added GPU time, complete effect | Tier 1 ≤ 0.7 ms; tiers 1–2 ≤ 1.5 ms; tier 3 is set from the N1 measurement; tier 4 adds ≤ 1.5 ms; tier 6 must cost no more than the planar reflection it replaces. p95 of matched per-frame differences. |
| Added CPU work | ≤ 0.25 ms per frame, with no recurring full-scene traversal or mesh readback. |
| Added peak GPU memory | Tier 1 ≤ 32 MiB; tiers 1–2 ≤ 128 MiB; all tiers ≤ 512 MiB. |
| Off overhead | No RT counters advance. On the patched engine, Off costs at most the larger of 0.10 ms or 1% of the control p95. |
| Hard correctness | Known-answer cases match a float64 CPU oracle exactly away from declared geometric boundaries. |
| Soft correctness, 16 samples | Mean absolute visibility error ≤ 0.02 and 95th-percentile error ≤ 0.10 against a 256-sample reference, in predeclared regions with the caster 2 m, 30 m and 100 m above the receiver. |
| Soft correctness, 8 and 4 samples | Reported against the same reference. Limits are set in S2 from the measurement; a level that shows visible dither at the default MSAA configuration is not offered. |
| Thin parts | Struts, wires and a parked propeller are separate predeclared regions with the same limits as their quality level. |
| Darkness | Umbra luminance within 5% of the native shadow-map umbra for the same receiver, inside native range, at noon, low sun and under haze. Applies to any seam that composites. |
| Motion | No lag, trail or detachment of the aircraft shadow at any tested speed, including a pass faster than one shadow width per frame. |
| Benefit | The predeclared defect regions improve against the raster control, and a blinded pilot review of ordinary circuits prefers or accepts the result. A showcase still alone does not qualify. |
| Simulation tripwire | Same input tape, backend and checkpoints give the same accepted state with ray tracing on and off. This shows absence of coupling, not renderer correctness. |
| Higher resolutions | 1440p and 4K rows are budgeted separately after 1080p; 720p last. |

- **Relation to the shared visual allowance.** The [global plan](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c) allows +0.5 ms at frame p95 for all added visual work together. That allowance governs default visuals. On the official engine RT is opt-in. Its On cost is budgeted here and its Off cost counts against the shared allowance. This exemption is an owner decision in section 10.
- **Where each gate can be measured.** Uranio shares its GPU with another workload. Limits below 0.2 ms are qualified only on a dedicated host, the RTX 3090 Windows row. Uranio results are shared-host evidence.
- Evidence levels are reported separately and never merged: source-reviewed, compiled, submitted, GPU-completed, image-correct, performance-qualified, package-qualified. Record output, drawable, internal and traced extents on every run.

## 6. Steps

Each step ends with evidence under `docs/research/ray-tracing/<step>/` and a retain, revise or stop decision. Timeboxes are first review limits for one developer. At a limit, re-plan the step; do not extend it silently.

### 6.0 Status

The linked records identify the tested builds. A step can share a record with another step. The work descriptions below this table retain the original tests and timeboxes.

| Steps | Implemented or demonstrated | Remaining work or decision |
| --- | --- | --- |
| F0–F2 | [Host and query fixture](../research/ray-tracing/VQ-RT-F2/README.md) on Linux. [V1e](../research/ray-tracing/VQ-RTL-V1e/README.md#invalid-geometry) later rejected malformed geometry in the research build. | Complete the F0 Club/Green baseline and freeze budgets. Keep original and strict F2 results separate. |
| F3–F4 | Saved settings, policy, self-test and crash marker exercised on the [player path](../research/ray-tracing/VQ-RT-S3/README.md#the-player-route-on-a-real-gpu). | Close the [admission gaps](#46-settings-admission-and-fallback), unsupported-host and forced-exit cases. |
| F5–F6 | [Aircraft registry and feasibility measurements](../research/ray-tracing/VQ-RT-F6/README.md). The original Extra 300 electric geometry added 169.9 MiB against 32 MiB allowed. [S7](../research/ray-tracing/VQ-RT-S7/README.md) later traced the shell silhouettes on the patched engine. | Complete the cross-field caster census, ownership and motion tests. Measure world cost and retiring memory. |
| S1–S3 | [S1 composite](../research/ray-tracing/VQ-RT-S1/README.md) led to the [A2 decision](../research/ray-tracing/VQ-RT-S3/README.md) on 12 December. The composite yields for the magnifier. | Capture the handoff, lake and shell fallback. Check MSAA and reconstruction combinations, moving thin parts and pilot readability. |
| E1–E3, S4 | [Linux baseline](../research/ray-tracing/VQ-RT-E1/README.md), [integrated sun and Off controls](../research/ray-tracing/VQ-RT-E3/README.md). E2 geometry checks exist in the [research series](../../research/performance/raytracing/realism/series). | E2 still needs the ordinary lane and removal of the pipeline workaround. S4 needs receiver, viewport and non-RT regression coverage. |
| E4, S5 | [Static world](../research/ray-tracing/VQ-RT-S5/README.md), [rigid and MultiMesh stages with engine ownership](../research/ray-tracing/VQ-RT-E4/README.md#in-the-game-with-patches-0001-to-0011). | Skinned refit remains open. Check partial batches, contact cues and bounds under failure. |
| S7–S9 | [Full profiles and vehicle families](../research/ray-tracing/VQ-RT-S7/README.md), [day cycle](../research/ray-tracing/VQ-RT-S8/README.md) and [nearby objects](../research/ray-tracing/VQ-RT-S9/README.md) on Windows. | Check moving proxies in wind, other fields and Full levels on the 3060 Ti. Keep frame medians separate from GPU p95. |
| N1–N2 | [Landing lights and RGB strips](../research/ray-tracing/VQ-RT-N1/README.md), [lamps by role](../research/ray-tracing/VQ-RT-N1/windows-rtx3090-lamps-by-role-2026-12-12.jpg), [emissive hardware](../research/ray-tracing/VQ-RT-N1/emissive-reflections-2026-12-12.jpg) and [source selection](../../app/render/ray_tracing/light_selection.gd). | Verify strobe spill under the Standard light budget, source changes, blocked receivers and per-light cost. A reflected flash alone does not prove spill. |
| O1–O2, R0 | [Ambient visibility](../research/ray-tracing/VQ-RT-O1/README.md) and [specular occlusion](../research/ray-tracing/VQ-RT-R0/README.md) now run in Full. Patches 0010 and 0016 add approximate hit colour and emission. | Check SSAO overlap and night cost. [VQ-RTL](ray-traced-realism.md#7-phase-3-ray-tracing-adds-light) owns R1, R2 and G1. |
| M1a–M1b, M2 | [People and vegetation](../research/ray-tracing/VQ-RT-M1/README.md) use solid or fractional coverage. Tree reach is 150 m on Low and 300 m on Medium and High. | Check worker batches and hedge cost. True alpha and wind deformation remain separate from coverage estimates. |
| P1–P2 | [NVIDIA fork trial stopped](../research/ray-tracing/VQ-RT-P1/README.md) on custom shaders. | Reopen only with shader support. [VQ-RTL-P2](../research/ray-tracing/VQ-RTL-P2/README.md) is offline accumulation at recorded poses. |
| X1, S6 | [Windows editor](../research/ray-tracing/VQ-RT-X1/README.md) and [shutdown repair](../research/ray-tracing/2026-12-12-test-host-crashes.md#the-shutdown-deadlock) demonstrated. | Export, recovery launcher, production native backend, replay, package and pilot gates remain open. X2–X4 have [separate platform requirements](#65-platforms). |

### 6.1 Foundation

**VQ-RT-F0 — Baseline and budgets (1 day)**

- Freeze source, engine, content and driver identity in a manifest.
- Capture the raster control on Uranio at 1080p: Club and Green; Ugly Stik circuit, approach, landing and ground roll; Extra 300 electric with the flight shell; noon, low sun, overcast and moonlit night.
- Record frame-time distributions with the existing collectors.
- Declare the defect regions ray tracing must improve: aircraft shadow beyond the native range, contact under the gear, self-shadow of tail and struts, shadow on non-ground receivers.
- Freeze the limits of section 5.
- Proof: manifest, lossless captures, distributions, declared regions.

**VQ-RT-F1 — Host readiness (0.5 day)**

- Write the Uranio GPU session procedure: ownership, thermal cutoff, Frigate baseline and health, scoped cleanup.
- Install Vulkan validation layers in the test container and import the project with the pinned engine.
- Confirm that the ordinary test pool does not route ray-tracing GPU jobs to hosts without ray tracing.
- Proof: a recorded dry run that renders one Forward+ frame under the guards, with validation active.

**VQ-RT-F2 — Known-answer GPU fixture on the official pin (2 days)**

- A script under `research/performance/raytracing/` builds analytic triangles into BLAS and TLAS and traces them with a compute shader using `rayQueryEXT`. A float64 CPU oracle computes the expected hit and miss matrix.
- Answer the five assumptions of section 2 as explicit pass or fail results.
- Cases: the minimal-pipeline hit-SBT route; indexed and non-indexed geometry; instance translation, rotation, non-uniform and mirrored scale; instance masks; back-face culling, cull-disable and flip-facing; ray `t_min` and `t_max`; an empty scene; several BLAS per TLAS; rebuild and free while a frame is in flight; a fragment-shader query in an RD draw list.
- Negative cases: wrapped 32-bit spans, out-of-range indices, wrong buffer usage, zero counts. Rejected inputs must reach no native build.
- Run under validation layers. Attribute every message.
- Proof: matrix equals the oracle; validation log; a list of the RD repairs the engine lane must carry; a decision on whether seams A1 and A2 can run unpatched.

**VQ-RT-F3 — Capability and admission (2 days)**

- `capabilities.gd` with typed reasons; policy data file with provenance; runtime self-test reduced from F2; crash latch.
- Proof: headless policy tests with synthetic adapters, including software and emulated devices; self-test pass on Uranio; refusal with the correct reason on PRIMIS and under Compatibility. The M1 is an optional row.

**VQ-RT-F4 — Settings shell (2 days)**

- First the pure resolver and receipt with their tests. A mode whose effect is not in the build resolves ineffective with reason `effect_unavailable`.
- Persistence, the Settings row, Keep and Revert, Restore defaults, Automatic exclusion, telemetry and the owner state in the `ShadowSettings` receipt land together with the first effect in S1, so main never shows an option that does nothing.
- Proof: settings, transaction, reset and telemetry tests; the row on a host without ray tracing; a saved request surviving an unsupported launch.

**VQ-RT-F5 — Scene registry and ownership (3 days)**

- Census of current layers, cull masks and cast-shadow settings: aircraft, flight shell, magnifier, lake reflection, decals, field policy for each shadow technique, ground-vehicle distance cap.
- Registry with producers for aircraft parts, the flight shell and static field objects. BLAS preparation from decoded surface arrays with CPU validation.
- Choose the ownership mechanism of section 4.3 with a rendered test of both candidates.
- Proof: for Ugly Stik, Extra 300 electric with shell on and off, and P-51, on Club and Green, the set of registered casting parts equals the set the raster renderer casts; no ray-traced caster overlaps the selected light's shadow map; the late-moving-node test of section 4.5; a list of alpha-tested and per-frame parts left raster-owned.

**VQ-RT-F6 — Feasibility ledger (2 days)**

- Measure on Uranio, from real content: BLAS sizes and build times per aircraft and for the static world of each field; per-frame TLAS build cost in GDScript; memory peak including retiring generations.
- Measure trace cost at 1080p: one and sixteen samples per pixel against the aircraft alone and against aircraft plus static world; a 512×512 shadow window at 16 and 64 samples.
- Compare seams A1 and A2 on cost.
- Proof: ledger against section 5, and a go, narrow or stop decision for the shadow steps, which are then re-planned in detail.

### 6.2 Shadows on the official engine

**VQ-RT-S1 — Aircraft shadow window, seam A1 (original proposal, 4 days)**

- Sun-aligned window that follows the aircraft's shadow footprint; hard shadow first.
- First consumer: the existing projected cue. The window replaces the cue's silhouette mask and keeps the cue's native handoff, so the aircraft stays in the shadow maps and no ownership changes. This alone gives the exact shape and, in S2, the true penumbra wherever the cue is drawn today.
- Finding of 2026-12-11: the projected cue already draws an exact silhouette with a blur proportional to height, so a ray-traced ground window improves it little. The larger gains are non-flat receivers and the shadow's shape at height inside native range, where the shadow map degrades. The S1 probe therefore went to seam A2 first, and found it clean for self-shadowing in a close view.
- Second consumer: the ground, grass and water shaders' sun term, following the cloud-shadow include. This needs the ownership transition of section 4.3 so the window can replace the shadow-map blob inside native range; it is adopted only if the rendered ownership test in F5 passes and aircraft self-shadowing does not regress.
- Debug view of the raw window.
- Proof: known-answer scene through the real pipeline; matched captures against the reference tracer; no double or missing shadow across activation, deactivation, low-sun fade, technique changes and aircraft break-up; measured worst-case frames without a shadow.

**VQ-RT-S2 — Soft penumbra and seam A2 comparison (4 days)**

- Stratified disc sampling in the window; penumbra at 2 m, 30 m and 100 m.
- Seam A2 screen composite for receivers the window cannot reach: buildings, vegetation, the aircraft itself.
- Antialiasing matrix: MSAA off, 2×, 4×, 8×, and each reconstruction provider available on the host.
- Proof: soft correctness, thin-part, darkness and motion gates; a judgement of visible grain at each quality level under the default MSAA.

**VQ-RT-S3 — Checkpoint (1 day)**

- A2 was selected from image and cost evidence. Pilot acceptance remains open.
- Keep seam B for integrated lighting.

### 6.3 Engine lane and integrated shadows

**VQ-RT-E1 — Lane tooling and identities (3 days)**

- `tools/graphics/raytracing/`: intake, ordered patch manifest, build and verify wrappers for Linux. An empty patch set must reproduce the official engine's behaviour.
- Native-kernel admission, replay and package identity for the lane build.
- Proof: matched editor and template; the full application suite and exact replay on the lane build.

**VQ-RT-E2 — RD repairs (3 days)**

- The repairs F2 listed, each as a separate patch with an upstream report.
- Proof: F2 passes without the pipeline workaround; the negative cases are rejected in debug and release; non-RT rendering regression checks.

**VQ-RT-E3 — Sun seam (6 days)**

- First a two-day spike: one scene-shader version with a query in the directional path, to measure compile time and the lighting cost on fragments that never trace.
- Then the seam of section 4.7 with its server calls and status.
- Proof: Off overhead gate; the unmodified shader on a device without ray query; validation clean.

**VQ-RT-S4 — Integrated aircraft shadows, seam B (4 days)**

- Opaque, transparent and custom-light receivers; every viewport of the world; MSAA; removal of the seam A omissions.
- A list of shaders that compute their own lighting and therefore keep seam A1's texture or stay unshadowed.
- Proof: all tier 1 gates; lighting from every other source unchanged with the sun disabled.

**VQ-RT-S5 — Static world casters (4 days)**

- Move static opaque world casters to the ray-traced set with merged BLAS. Decide terrain by measurement.
- Proof: census; tier 2 budget; low-sun long-shadow cases; no change to vegetation shadows.

**VQ-RT-E4 — Engine-owned caster scene (added 2026-12-11; three stages)**

The official composite extracts triangles on the CPU and uploads its own buffers. The patched engine builds from raster buffers in native code. [E4](../research/ray-tracing/VQ-RT-E4/README.md) covers stages 1 and 2. The [NVIDIA fork](../research/ray-tracing/VQ-RT-P1/README.md) supplied a reference for that approach. Retain applicable notices for any reused code.

- **Marking.** A server call marks an instance as a ray-traced caster and keeps a list per scenario. Not a render layer: layers are taken by the game.
- **Stage 1, static and rigid meshes.** One BLAS per mesh surface, built from the raster vertex and index buffers without a copy, cached and freed with the mesh; a TLAS over the scenario's marked instances rebuilt each frame before the pass that reads it; caster bounds and a status record with counts, bytes and build times computed by the engine.
- **Stage 2, MultiMesh.** One BLAS instanced per item from the batch's transforms. This brings people, parked vehicles and parked aircraft into tier 2.
- **Stage 3, skinned meshes.** Build from the skinning output buffer and refit each frame; needs a refit call in the RD layer.
- **Rules.** The startup setting gates everything, including the extra buffer usage flags the fork adds to every mesh on capable devices: with the setting off no buffer, list or code path changes, and the feature-off image stays byte-identical. Memory is counted where structures are created, with a budget and eviction. BLAS builds per frame are capped.
- **Application.** The controller marks casters and keeps ownership, admission, the self-test and the developer arguments. The GDScript registry stays as the route for the official engine's composite seam and as the reference the engine scene is compared against.
- **Ownership in the engine (added 2026-12-12 after review).** The engine, not the application, decides per instance and per frame whether a caster leaves the sun's shadow maps: only while that instance is fully traced. A caster the engine skips, loses or has not built yet keeps its shadow-map shadow. The application marks casters and hides its projected cues; it no longer switches shadow casting in engine mode.
- Proof: the same visibility image as the GDScript registry on the F6 aircraft and the Club static world; F2 and feature-off identity unchanged; validation clean; CPU cost per frame not above the registry's 0.1 ms; a people batch and a parked vehicle casting on the Club field after stage 2.

**VQ-RT-S6 — Product qualification (5 days, needs X1)**

- Eleven alternating Off and On process pairs on the exported package; recovery and crash-latch cases; Windows row on the RTX 3090; owner flight review.
- Proof: section 7 protocol; package identity; a qualified-row table naming device, driver, build, content and resolution.

### 6.4 Later tiers

Each starts only after its trigger is shown on captures from the delivered tiers, and gets its own specification first.

| Step | Trigger | Work | Gate |
| --- | --- | --- | --- |
| VQ-RT-N1 | Requested by the owner on 2026-12-11; needs the engine lane's sun seam | Ray-traced shadows for positional lights in the engine's light loop: one to four rays toward the light, jittered over its size. Lights are chosen by the existing lighting budget: aircraft landing and spill lights first, then field lamps near the pilot. The emitter's own lamp housing is excluded by a short minimum ray distance. | Light no longer passes through wings and fuselage at night; cost per light measured; tier budget set from the measurement |
| VQ-RT-N2 | Added 2026-12-11: the lighting track's open leakage item ([17D.1](night-flight-lighting.md#research-informed-follow-up-work)) and the [census](../research/ray-tracing/2026-12-11-next-tier-inputs.md#night-lights) | Ray-traced shadows as the occlusion mode for aircraft spill lights and the landing light, checked with the lighting track's blocked-receiver fixture. First capture of the traced LED spill. The [scene-light setting](adaptive-lighting-budget.md) governs the requested budget. At Maximum, submit every eligible active light that fits the installed renderer. Record any remaining limitation and its cause. New lights come from the owning plans, for both renderers: [FW-RGB-18](night-flight-lighting.md#lamps-that-light-their-surroundings-fw-rgb-18) for aircraft and [FW-91 to FW-96](../FIELD-WORLD-PLAN.md#night-light-review-fw-9196) for the field. | Blocked increment within the lighting track's 5 % gate with ray tracing on; nothing changes with it Off; cost per light measured. Application side (2026-12-12): roles, stops and reserved slots in [light selection](../../app/render/ray_tracing/light_selection.gd), discovery in the [controller](../../app/render/ray_tracing/controller.gd) |
| VQ-RT-O1 | Aircraft or objects look detached under overcast, dusk or night after tier 2 | Compare SSAO, ray-traced gather and both. Rays of a few metres, half resolution, reuse of the engine's blur. Decide how vegetation keeps its occlusion. | Demonstrated gap and a chosen design |
| VQ-RT-O2 | O1 positive | Occlusion seam and application wiring; double-darkening check against SSAO and contact cues | Tier 4 budget and benefit |
| VQ-RT-M1 | Tier 5 wanted for tier 6, or vegetation shadows judged the limiting defect | Material table: one texture array of albedo and alpha per registered material, sampled at candidate hits. Static vegetation first. | Alpha decision matches the reference; cost per alpha layer measured |
| VQ-RT-M2 | M1 positive | Move static vegetation to the ray-traced set. Wind-deformed trees only if a per-frame rebuild fits. Trial opacity micromaps where the device accelerates them. | Tier budgets hold on Club |
| VQ-RT-R0 | Added 2026-12-11: glossy aircraft surfaces reflect the sky where the airframe or the ground blocks it | Ray-traced specular occlusion in the engine's reflection path: for pixels below a roughness limit, one ray along the reflection direction against the caster scene scales the sky and probe reflection. No material table. | Canopy, film and metal lose the false sky reflection in a close view; cost measured; no change on rough surfaces |
| VQ-RT-R1 | Superseded on 2026-12-13 by [VQ-RTL-L4](ray-traced-realism.md#7-phase-3-ray-tracing-adds-light) | Lake reflection as a drop-in for the planar texture: trace the mirrored view ray, shade hits from the material table, sun visibility and sky. One ray per pixel, no denoiser. | Costs no more than the planar path; aircraft, trees and horizon present and stable |
| VQ-RT-R2 | Superseded on 2026-12-13 by [VQ-RTL-L1 and L3](ray-traced-realism.md#7-phase-3-ray-tracing-adds-light) | Mirror-like canopy reflection only | Its own budget |
| VQ-RT-G1 | Superseded on 2026-12-13 by [VQ-RTL-L2 and L5](ray-traced-realism.md#9-phase-5-bounce-light-foliage-and-night) | A sparse probe field updated over many frames | Separate plan before code |
| VQ-RT-P1 | Owner wants a maximum-quality NVIDIA mode | Bounded trial of the fork's path tracer on the RTX 3090 with Club and one aircraft: does OpenRC content render at all, and what is missing | A coverage list and a stop or continue decision |
| VQ-RT-P2 | P1 or M2 positive, and a stills or replay need | Accumulating reference renderer for paused views | Separate plan before code |

### 6.5 Platforms

| Step | Work |
| --- | --- |
| VQ-RT-X1 | Windows build and package of the engine lane, with receipts, licences and a Standard launcher for recovery. Three days once E3 passes on Linux. Its relation to the NVIDIA package is an owner decision. |
| VQ-RT-X2 | AMD and Intel rows as hardware becomes available. Until then they are admitted by self-test and labelled untested. |
| VQ-RT-X3 | Combination with the NVIDIA lane: DLSS and DLAA with integrated shadows. Ray Reconstruction only with a radiance tier. |
| VQ-RT-X4 | Apple Silicon stays with [DT-MAC-13d](apple-metalfx.md#8-denoised-upscaling-and-its-rt-prerequisite). Share the registry contract and the settings key. |

### 6.6 Order

Use the [execution plan](ray-tracing-execution.md#start-here) for the next open row, closure criteria and handoff. This document owns the mode, admission and package contracts. The [realism specification](ray-traced-realism.md) owns the lighting experiments and their evidence.

One runtime candidate at a time. GPU measurements on Uranio are serialized under one owner.

## 7. Verification

| Family | Covers | Where |
| --- | --- | --- |
| Known-answer GPU | BLAS, TLAS, query results, validation layers | F2 fixture, Uranio and RTX 3090 |
| Policy and settings | Resolver, persistence, Keep and Revert, Restore defaults, Automatic exclusion | Headless, test pool |
| Negative hosts | Unavailable text and zero RT work | PRIMIS and Megatron (UHD 630), Compatibility; M1 when reachable |
| Census | Registry equals raster casters per technique, shell and aircraft; single ownership | Headless plus one GPU capture |
| Image | Reference tracer and relit comparison, thin parts, low sun, both fields | GPU hosts, lossless captures |
| Motion | Fast pass, hover, landing flare, camera cuts, pause, reset, world replacement | GPU hosts |
| Lifecycle | Enable and disable, Home to Fly to Home over 20 cycles, aircraft break-up, device loss, crash latch | GPU hosts |
| Performance | Matched Off and On runs of the [performance tour](../../tools/godtest/PERFORMANCE_TOUR.md) and an ordinary circuit | GPU hosts |
| Simulation tripwire | Exact replay with ray tracing on and off | [Flight-log workflow](../FLIGHT-LOGGING.md) |
| Package | Exported build identity, missing-component refusal, recovery launcher | Target OS |

- Use the [checked runner](../tools/shared.md#one-godot-script) and the [test pool](../../tools/testqueue/README.md) for headless work, and [verification scope](../tools/shared.md#verification-scope) to choose checks.
- Product qualification in S6 uses eleven alternating Off and On process pairs, per-frame matched differences and the [baseline protocol](global-performance-visual-quality.md#baseline-protocol). Earlier steps use three pairs and make no claim below 0.2 ms.
- A result qualifies only the measured device, driver, build, content and resolution. Software Vulkan, a successful allocation or another GPU's result qualifies nothing.

## 8. Delegation during execution

The lead keeps design, integration and verification. Follow the [subagent guide](../SUBAGENTS.md).

| Work | Helper |
| --- | --- |
| Engine source questions, SDK and driver facts | Research helper, source-read-only, one question each |
| Fixture, policy module, registry, engine patch drafts | Writer on an isolated worktree with exact paths; the strongest available model for engine and shader code |
| Pool runs, captures, reducers | Test helper with a fixed command list and a stop condition |
| Every consequential candidate | Good Enemy on the actual diff |

At most three helpers at once. One owner for the Uranio GPU. Authors do not review their own drafts.

## 9. Risks and stop rules

| Risk | Response |
| --- | --- |
| An assumption of section 2 fails in F2 | Patch the RD layer in the engine lane and run seam A on the lane build, or go straight to seam B. |
| Seam A2 over-darkens or fails under MSAA | It stays a development fixture. Seam A1 covers the ground; other receivers wait for seam B. |
| The engine API changes before 4.8 stable or in 4.9 | Keep all RD ray-tracing calls behind the registry and controller. Recheck at each engine upgrade. |
| Soft shadows show grain or shimmer at the default MSAA | Offer only the levels that pass; add a spatial-only filter; never a temporal one without a new decision. |
| A close view fills the screen with the shadow footprint | Per-part bounding spheres, fewer samples at close range, or a cap on the traced area. Measured worst case: 1–4 ms at 16 samples. |
| An aircraft's caster set is too heavy | The registry refuses a set above 400,000 triangles. The Extra 300 electric needs a lighter caster before it is admitted. |
| Fragment-stage queries cost more than the budget | Trace only where the shadow map cannot decide, lower sample counts, or keep seam A1 as the product. |
| The extra shader version multiplies compile time | Measure in the E3 spike. If unacceptable, restrict the version to the permutations flight uses, or stop seam B. |
| Level-of-detail mismatch causes self-shadow acne | Footprint-scaled offset; if insufficient, pin the traced part's raster LOD while ray tracing is effective. |
| The patched engine diverges from the official pin | Small ordered patches, upstream reports, and the option to stop at seam A. |
| Driver crashes or wrong images on untested hardware | Self-test, crash latch, data-driven deny list, untested label, Off by default. |
| A tier shows no pilot-visible benefit | Stop that tier. A smaller delivered ladder is a valid result. |
| Uranio overheats or its shared workload degrades | Stop the run; never bypass the guards. |
| The audit branches are deleted | Their commits are linked by full hash and held by the two `audit/VQ-RT-…-evidence` tags. |

After two materially different failed approaches to one gate, record the counterexample and leave that capability blocked. Do not lower a limit after seeing a result.

## 10. Owner decisions

| Decision | Recommendation |
| --- | --- |
| Scope and hardware | **Decided 2026-12-11:** ray tracing across the whole game, including night lighting, LEDs and lamps; RTX 3060 Ti first, RTX 3090 next, then top cards with NVIDIA's technologies. The Linux test host is fully available for this work, including engine builds. |
| Accept the level of detail: F0–F6 fully specified, shadow and engine steps re-planned after F6, later tiers specified at their trigger | **Decided 2026-12-11:** delegated to the lead, who accepts it. The alternative is to specify against unknowns that F2 and F6 remove in a week. |
| Exempt opt-in ray tracing from the shared +0.5 ms visual allowance while On, using the budgets of section 5 | Yes. Off cost stays inside the shared allowance. |
| Ship a seam A shadow in the official build as an experimental option | [S3 chose A2](../research/ray-tracing/VQ-RT-S3/README.md) on 12 December 2026. It is experimental and Off by default. |
| Offer ray tracing on RT hardware the project has not tested | **Decided 2026-12-11: yes**, offered clearly as an option to try, behind the self-test and crash latch and labelled untested. |
| Carry a patched engine lane for Linux and Windows | **Follows from the 2026-12-11 scope:** yes. Night-light shadows, integrated sun shadows and every later tier need it. Seam A2 remains the route for the official engine. |
| Must the Windows ray-tracing build also carry DLSS and Reflex | Not for the first qualified row. Combining with the NVIDIA lane is X3. |
| Move the engine pin to 4.8 stable before the engine lane starts | Yes, if GDU has qualified it by then. |
| Keep or tag the two audit branches | **Done 2026-12-11:** tags `audit/VQ-RT-ray-tracing-2026-11-20-evidence` and `audit/VQ-RT-nvidia-2026-12-06-evidence` are pushed. |
| Use NRD under NVIDIA's proprietary licence if a denoiser becomes necessary | Defer. The design avoids a temporal denoiser. |
| Try the NVIDIA fork's path tracer on the RTX 3090 | **Decided 2026-12-11, delegated to the lead:** stopped after the [first look](../research/ray-tracing/VQ-RT-P1/README.md). The game's own shaders do not compile as hit shaders there. The top tier is built from the hybrid tiers inside the project's own engine patches instead. Reopen if the fork gains ray-differential support for custom shaders. |
| Default in ray-tracing mode | **Decided 2026-12-12 by the owner:** everything enabled by default in ray-tracing mode, as an experimental feature. Implemented as the Full mode, the default request on the lane engine; the official engine stays Off by default and Automatic still never enables ray tracing. |
| Direction for all later tiers | **Stated 2026-12-11:** towards native engine code in C++, robustness and optional graphical quality. New ray-tracing work goes into the engine lane first; GDScript keeps orchestration, settings and admission. |

## 11. Not planned

Cloud and volumetric shadows, frame generation, multiview and XR, Home and Workshop previews, photographic scenery with baked light. Each needs its own trigger and plan.

## 12. Mapping to the audited phases

The [audited plan](https://github.com/bultodepapas/OpenRCsimulator/blob/78a55683ee61aa0494601773cfaab3bfac2175d6/docs/plans/optional-ray-tracing.md) numbered its phases `VQ-RT-00` to `VQ-RT-19` on unmerged branches. Those numbers are not step IDs in main. Its contracts are useful detail for the matching step; where they conflict with this plan, this plan governs.

| This plan | Audited phases | Still applies | Replaced |
| --- | --- | --- | --- |
| F0, F1 | 00 | Identity freeze, drift table, measurement discipline | — |
| F2, E2 | 01, 02 | Span checks, typed inputs, synchronization table, negative cases | Pipeline-only positive fixture |
| F3, F4 | 03, 04, 12 | Requested and effective state, inert Off, native-shadow precondition | Exact-row-only support |
| F5, F6 | 05–08 | Caster rules, masks, facing, generations, feasibility ledger | Whole-viewport fallback; alpha whitelist |
| S1–S5, E3 | 09–11 | Light identity, receiver rules, sampling mathematics | Prepass mask, guides, temporal denoiser |
| S6, X1, E1 | 13–15 | Recovery, lifetime, paired statistics, package admission | — |
| X2, X3, X4 | 16–18 | Per-lane prerequisites | — |
| O, M, R, G, P | Section 10, deferred | Their stated prerequisites | Indefinite deferral |
