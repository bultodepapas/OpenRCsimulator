# Optional ray tracing (VQ-RT)

- **Status:** in execution since 2026-12-11 with the owner's decisions of that day (section 10). Step evidence lives under [`docs/research/ray-tracing/`](../research/ray-tracing/); until a step's record exists there, treat it as not done. No device, image, frame time or package is qualified.
- **Owner:** Visual quality (VQ), with GDU/DT for the engine lane and packages, VQ-04b for shadows, FW/TOD/SUN for lighting, L/LU/SC for scenery and UI for settings.
- **Step prefix:** `VQ-RT-` followed by a family letter and a number: F foundation, S shadows, E engine lane, O occlusion, M materials, R reflections, G indirect light, P path tracing, X platforms.
- **Inputs:** the [evidence record of 2026-12-11](../research/ray-tracing/2026-12-11-plan-inputs.md) holds the probes, the findings carried over from the external audit branches and the source review. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) owns priority.

## 1. Outcome and scope

Add ray tracing as a graphics option for hardware that supports it. It is never required. On the official engine it is Off by default; on the ray-tracing engine lane the Full mode, every delivered tier, is the default (owner decision of 2026-12-12, section 10). The existing raster renderer stays the primary renderer and the fallback on every machine.

The option is delivered as a ladder. Each tier is a visible improvement on its own, has its own cost budget and gate, and can be the last one delivered.

| Tier | Player-visible result | Family |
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

The next goal, realism (lit reflections, sky and bounce light, surface data at hits, and the raster inputs they depend on), is planned in [ray-traced realism](ray-traced-realism.md) after the [VQ-RTL-00 review](../research/ray-tracing/VQ-RTL-00/README.md) of 2026-12-13.

The owner's target, stated on 2026-12-11, is ray tracing across the whole game: sun and moon shadows, the aircraft, lighting, night flying, LEDs and lamps. The hardware ladder is the RTX 3060 Ti first, then the RTX 3090, then current top cards with NVIDIA's technologies.

| Hardware class | Intended preset | Tiers |
| --- | --- | --- |
| RTX 3060 Ti class, 8 GiB | Ray tracing: shadows | 1, 2, and 3 with a small light count |
| RTX 3090 class, 24 GiB | Ray tracing: full hybrid | 1–6 |
| RTX 5090 class | Ray tracing: maximum | 1–7, and 8 through the NVIDIA lane |

These are targets to qualify, not measurements.

Out of scope: any change to simulation, physics, collision, replay or the 240 Hz clock; Compatibility and Mobile renderers; frame generation; making ray tracing a default on the official engine or an Automatic recommendation.

## 2. Starting point

| Fact | Evidence |
| --- | --- |
| The pinned engine exposes BLAS, TLAS, ray-tracing pipelines and the `SUPPORTS_RAY_QUERY` flag to scripts. It has no BLAS refit or compaction and no acceleration-structure address getter. Vulkan only. | [API probe](../research/ray-tracing/2026-12-11-plan-inputs.md#11-pinned-engine-api-executed) |
| `tlas_build` requires a nonzero hit-SBT range even for ray queries; upstream closed the fix unmerged. | [Godot review](../research/ray-tracing/2026-12-11-plan-inputs.md#31-godot-upstream) |
| Uranio's RTX 3060 Ti (8 GiB) exposes the full Vulkan ray-tracing extension set inside its test container. | [Host probe](../research/ray-tracing/2026-12-11-plan-inputs.md#12-uranio-test-host-executed) |
| The application has no `CompositorEffect`, compute shader or ray-tracing code. High graphics is Forward+ with SSAO; nothing enables SSR, SSIL or SDFGI. | [`high_graphics_profile.gd`](../../app/render/high_graphics_profile.gd); source search of `app/`, 2026-12-11 |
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
3. **Three integration seams, built in order of engine cost.**
   - **Seam A1, official engine, shadow window.** A compute pass traces the aircraft from a sun-aligned window of ground texels around its shadow and writes a visibility texture. OpenRC's own ground and field shaders sample it in their sun term, where the projected cue is applied today. Lighting is correct by construction, MSAA is unaffected, and the ray count is a fraction of a full screen. Receivers are limited to the shaders that sample it.
   - **Seam A2, official engine, screen composite.** A `CompositorEffect` compute pass after the transparent pass traces from the resolved depth and scales the colour by a diffuse lighting model. It reaches every receiver and the S1 probe showed it matching the shadow map's place and darkness under 4× MSAA. It cannot separate specular light, emission or other lights from the sun's share. It ships only if S3 confirms it in flight.
   - **Seam B, patched engine, integrated.** The Forward+ scene shader issues the sun visibility query itself in the directional-light path. The result is the light's own shadow term for every receiver that uses the engine's light path, including transparent surfaces and custom `light()` functions, and it is evaluated per shaded fragment under MSAA.
4. **No screen-space shadow history.** Soft shadows come from several solar-disc samples, not from one sample plus a temporal denoiser. A fast aircraft's shadow then cannot lag or ghost, no guide or motion buffers are needed, and the 56 bytes per pixel of the audited design disappear. If the result is too noisy or too slow, the fallback is a spatial-only filter, which cannot lag.
5. **One owner per caster.** Each shadow caster belongs either to the shadow maps or to the ray-traced scene, never both and never neither. The lit term is the minimum of the two results. Vegetation stays in shadow maps until tier 5.
6. **Ray tracing refines native shadows; it does not override the player's shadow choice.** It is effective only while the native directional shadow is effective for the selected light. With the shadow technique set to Projected or Off, it stays ineffective and says why.
7. **Application-side scene registry.** OpenRC creates all its content, so each producer registers its casters explicitly. A census test compares the registry with the casters the raster renderer actually draws.
8. **Thin engine lane.** Engine patches are limited to RD repairs and one lighting seam per tier, kept separable from the vendor upscaler patches and offered upstream where they are general fixes.
9. **Reference is ray-traced ground truth.** Visibility is judged against a many-sample trace of the intended geometry, not against the shadow map. Darkness is judged against a relit reference.
10. **Admission by capability and self-test.** A device is admitted when the feature flags, a deny list, driver minimums, memory headroom and a runtime known-answer test all pass. Tested and untested hardware are labelled differently.
11. **Requested, effective and observed state stay distinct**, following the reconstruction and shadow settings.
12. **Linux on Uranio is the first development row**, Windows the first packaged row.
13. **Spike before specification.** Steps F0–F6 are specified in full. The shadow and engine steps are specified to the level their inputs allow and are re-planned, not stretched, after F6. Later tiers get their own specification when their trigger fires.

The [evidence record](../research/ray-tracing/2026-12-11-plan-inputs.md#22-changed-with-reasons) explains where these differ from the audited plan.

## 4. Architecture

### 4.1 Components

| Proposed path | Responsibility |
| --- | --- |
| `app/render/ray_tracing/settings.gd` | Pure normalization and effective-policy resolution with reasons. No GPU objects. |
| `app/render/ray_tracing/capabilities.gd` | Feature flags, deny list, driver and memory checks, self-test result, crash latch. |
| `app/data/gpu/ray_tracing_policy.json` | Deny list and driver minimums as data, with provenance, so they change without code. |
| `app/render/ray_tracing/scene_registry.gd` | Caster records, ownership, BLAS cache, TLAS instance list, generations. |
| `app/render/ray_tracing/controller.gd` | Per-world activation, per-frame update, retirement, status receipt. Render-only consumer. |
| `app/render/ray_tracing/shadow_window.gd`, `shadow_composite.gd` and shaders | Seams A1 and A2. |
| `app/tests/test_rt_*.gd` | Policy, settings, registry and lifecycle tests. GPU tests must fail, not skip, when run without a device. |
| `research/performance/raytracing/` | Known-answer fixture, feasibility microbenchmarks, reference tracer. |
| `tools/graphics/raytracing/` | Engine-lane intake, ordered patches, build and verify wrappers, following [`tools/graphics/native/`](../../tools/graphics/native/README.md). |
| `docs/research/ray-tracing/<step>/` | Step evidence. |

If the per-frame instance update or BLAS preparation exceeds the CPU budget in GDScript, move the registry's hot path to native code. Decide from the F6 measurement.

### 4.2 Scene contract

- **Geometry.** Build each BLAS from decoded mesh surface arrays into buffers owned by the registry, once per unique mesh, surface and LOD identity. Do not assume raster vertex buffers are usable as build inputs. Validate spans and indices on the CPU, with 64-bit arithmetic, before any build.
- **What is traced.** The geometry that is drawn, at its highest LOD, not a simplified shadow mesh. The flight shell's merged batches and its source parts describe the same vertices; register one of them per carrier.
- **Which parts cast.** A part casts in the ray-traced scene exactly when it casts natively. Alpha-blended canopies, the propeller blur disc, smoke and flames do not cast. An alpha-tested aircraft part stays raster-owned until tier 4 and is listed by the census.
- **Traced-only casters (added 2026-12-12, engine scene only).** Field objects whose own shadow is off only because a shadow map for them was too costly also cast in the ray-traced scene: parked cars, parked aircraft, rocks, and static meshes outside the three cells that have projected cues. The Club census found that every such batch is built with shadow casting off, so the first rule alone would leave the field without them. There is nothing to hand over for these: they have no shadow-map shadow and no cue. Flat overlays, decals, people and anything that alpha-tests or moves vertices stay out.
- **People as traced-only casters (M1a, engine scene only).** An exception to the rule above, made by an explicit rule for the people's shader: people batches whose only sun cue is the contact patch (the workers on Club) are traced-only casters and are never owned. They are traced in their rest pose as solid triangles, with two accepted approximations: the shader's vertex motion (head turn about the neck, centimetre sway, hem flutter) is ignored, and alpha-cut texels such as brows and hair edges cast solid. A batch the field policy casts natively keeps that shadow with its real alpha cut, and a batch that a projected cell cue may draw is traced only while those cues are off. The person contact patch does not follow the sun and stays. The lane engine still skips alpha-tested surfaces, so people cast only after an engine change traces this shader's surfaces as solid.
- **Vegetation and coverage marks (M1b, engine scene only).** With lane patch 0015 every marked people batch gets a solid coverage mark, and trees with real 3D geometry and the club hedge join by an explicit allow-rule for their builders' own materials: the vegetation builder's batches of catalog role "tree" (tree-wind shaders or opaque and alpha-cut standard materials) and, under a Scenery hedge, the clump quads and twig meshes. Foliage blocks light in the engine's fixed pattern with the fraction of the leaf texture that passes the material's alpha cut, measured once per texture on the CPU and clamped to 0.15–0.95; the pattern has about one cell per 10 cm of the median leaf-card edge, 2–16 per triangle. Accepted approximations: the rest pose (wind is ignored), LOD 0, a pattern that ignores the leaf texture, and the bark of a tree-wind mesh takes its foliage's coverage because the engine treats that shader's discard as solid. Front trees and hedges have no other sun shadow and are traced only. An in-field tree that casts in the shadow maps is handed over like a prop; when the scenery also draws its sun-following contact hull, it is traced only while the projected cues are off. Camera-facing cards (distant treeline, hedge impostors, woodland cards) and all ground cover stay out. Vegetation has its own reach and a nearest-first budget of 1,024 TLAS instances and 4 million instanced triangles inside the engine's 4,096: hedge meshes within 700 m, tree batches within 300 m by default because the 3D front trees 300 to 600 m away cost about 0.5 ms a frame on the RTX 3060 Ti for shadows the pilot can hardly see (`--rt_vegetation=<metres>` up to 700 for measurements). On Club the default therefore traces the hedge, and the in-field trees while their contact hulls are not drawn. The collector's `vegetation_casters` switch, on by default, turns all of this off; an engine without the coverage method keeps the M1a behaviour.
- **Rigid parts.** One BLAS per rigid part. Control surfaces, gear, propeller and flight-shell carriers move by instance transform only. Nothing is refitted.
- **Per-frame and replaced meshes.** Crash fragments, wreck parts and any mesh rebuilt during flight are not admitted in tiers 1–2. When the aircraft breaks, ray tracing for that aircraft retires and its casters return to the shadow maps.
- **Static world.** Merge static opaque casters into a small number of world-space BLAS so the TLAS stays small.
- **TLAS.** Rebuild every frame with fast-trace preference.
- **Casters, not the frustum.** The TLAS holds every registered caster that can shadow a visible receiver, including offscreen ones.
- **Masks.** Apply the full-width native layer and cast-shadow tests before admission. Admitted instances use one fixed instance mask.
- **Facing.** Preserve double-sided and mirrored parts through instance flags. Test rays from both sides.
- **Level of detail.** Offset each ray origin along the geometric normal by a distance proportional to the pixel footprint at that depth, which bounds the raster LOD error, plus a scale-aware minimum.
- **Lifetime.** Every record carries a world generation. Retire GPU objects after their last dependent frame completes. Changing or freeing a mesh never invalidates a submitted frame.
- **Deformation.** Wind-deformed and skinned geometry stays with the shadow maps unless a measured per-frame rebuild fits the budget.

### 4.3 Caster ownership and composition

The invariant: while ray tracing is effective, a ray-traced caster does not appear in the selected light's shadow map, and when it is not effective, the caster does.

1. **Mechanism.** F5 chooses between two candidates with a rendered test.
   - *Per-instance cast-shadow setting*, turned off for ray-traced casters while effective. This is the default candidate. It also removes the caster from every other light's shadow map; F5 lists which lights that affects.
   - *The light's caster mask.* This works only if a ray-traced caster carries no layer bit that the mask includes. Aircraft carry layer 1 and the magnifier layer today, the flight shell groups batches by layer, and the lake reflection and decals select by layer, so this route means moving casters off shared layers.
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
4. Seam A1 traces its window before the scene is drawn. Seam A2 traces after the opaque pass and composites before transparency. Seam B traces during lighting.
5. Nothing flows back to simulation.

A test moves a registered node later than every existing presentation update and checks that the traced transform equals the drawn one.

### 4.6 Settings, admission and fallback

- **Setting.** One saved key, `ray_tracing`. Values: `off`, `aircraft_shadows` and `full` (every tier the running engine offers; on the official engine it traces the aircraft shadow and says so). The default follows the engine: `off` on the official engine, `full` on the lane, and a value equal to the running engine's default is not written to the profile, so a profile moves between the two builds without switching the official one on ([S7](../research/ray-tracing/VQ-RT-S7/README.md)). A second key, `ray_tracing_quality`, selects sample counts. Follow the [`ShadowSettings`](../../app/render/shadow_settings.gd) pattern: `normalize`, pure `resolve` with reasons, single `apply`, `describe` receipt.
- **Persistence and UI.** Add the keys to defaults, optional keys, validation and `graphics_default_keys` in [`display_preferences.gd`](../../app/app_state/display_preferences.gd). The Settings row shows requested and effective state with the reason when unavailable, as the reconstruction row does. Keep and Revert apply. Restore defaults returns `off`.
- **Automatic graphics** never enables ray tracing and never treats a GPU name as support.
- **Admission chain**, evaluated in order, each with a reason code:
  1. Forward+ on a RenderingDevice, fixed-wing flight in the main viewport. Other activities are added one at a time.
  2. Native directional shadows effective for the selected light.
  3. `SUPPORTS_RAY_QUERY`, plus `SUPPORTS_RAYTRACING_PIPELINE` while the hit-SBT workaround is in use.
  4. Not software or emulated: deny lavapipe, llvmpipe, RADV emulation and adapters without hardware traversal.
  5. Discrete GPU. Integrated GPUs are refused unless a later step qualifies one.
  6. Driver minimums per vendor.
  7. Memory headroom for the tier's measured peak.
  8. Runtime self-test, run when the player first enables the option and again when GPU, driver or build changes. It is timed and covers a hit and a miss, a non-identity instance transform, a flipped-facing instance and a masked-out instance.
  9. No open crash latch.
- **Untested hardware** is labelled as such in Settings. The self-test catches gross failure, not a subtly wrong image on a driver the project has never seen; the Off switch stays one step away.
- **Crash latch.** Set a durable marker before activation and clear it on clean deactivation or exit. A start that finds the marker keeps the request, runs raster, and tells the player why.
- **Failure.** Any failed check, device loss, build failure or budget overrun selects raster for the whole world, keeps the saved request and releases RT resources after GPU completion.
- **Off.** With the option off, and after it has been used and turned off, there are no recurring scene scans, builds, traces or retained RT resources.
- **Compile cost.** Compile ray-tracing shader variants at a loading boundary, never mid-flight.
- **Telemetry** records requested and effective tier with the existing graphics profile.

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

- **Relation to the shared visual allowance.** The [global plan](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c) allows +0.5 ms at frame p95 for all added visual work together. That allowance governs default visuals. Ray tracing is opt-in and Off by default, so its On cost is budgeted here instead, and its Off cost counts against the shared allowance. This exemption is an owner decision in section 10.
- **Where each gate can be measured.** Uranio shares its GPU with another workload. Limits below 0.2 ms are qualified only on a dedicated host, the RTX 3090 Windows row. Uranio results are shared-host evidence.
- Evidence levels are reported separately and never merged: source-reviewed, compiled, submitted, GPU-completed, image-correct, performance-qualified, package-qualified. Record output, drawable, internal and traced extents on every run.

## 6. Steps

Each step ends with evidence under `docs/research/ray-tracing/<step>/` and a retain, revise or stop decision. Timeboxes are first review limits for one developer. At a limit, re-plan the step; do not extend it silently.

### 6.0 Status

| Step | State on 2026-12-11 | Evidence |
| --- | --- | --- |
| F0 | Not started | — |
| F1 | Done on the Linux RTX 3060 Ti host | [F1 and F2](../research/ray-tracing/VQ-RT-F2/README.md) |
| F2 | Done: 90 of 90 checks, validation clean | [F1 and F2](../research/ray-tracing/VQ-RT-F2/README.md) |
| F3, F4 | Done in code: saved keys, admission with self-test record and crash latch, Settings rows with reason text in nine languages, shown since the aircraft shadow was delivered on 2026-12-12. Tests: 56 + 60 + 84 + 105 checks. Open: negative-host and forced-kill checks on real hardware | — |
| F5 | Geometry intake, device wrapper and registry written and run with real aircraft. Open: census, flight shell, static world, ownership test | [F3, F5, F6](../research/ray-tracing/VQ-RT-F6/README.md) |
| F6 | Done for one aircraft at a time on a shared host. Open: static world, dedicated-host timing | [F3, F5, F6](../research/ray-tracing/VQ-RT-F6/README.md) |
| S1 | Seam A2 runs in the game behind the developer argument `--rt=aircraft_shadows`: controller, ownership, cue handoff and a fitted light balance, checked on one Club capture. Open: settings and admission, magnifier and lake views, flight shell, motion, other skies, frame cost | [S1 record](../research/ray-tracing/VQ-RT-S1/README.md) |
| E1 | Done on Linux: an unpatched lane build passes F2 and gives a byte-identical game capture. Open: export template, Windows, native-kernel and replay checks | [E1 baseline](../research/ray-tracing/VQ-RT-E1/README.md) |
| E3 | Sun seam works in a probe and in the game on the patched engine; validation clean with synchronization checks; feature-off identity holds with patches 0001–0005; paired cost runs done; independent review done. patch 0005 removes the idle cost of the startup setting (0.19 ms to under 0.01 ms in the lead's repeat); the aircraft shadow costs 0.16 ms and all delivered tiers together 0.40 ms in flight. Open: first-launch compile time, a hang at exit on a cold cache, export template, Windows | [E3 record](../research/ray-tracing/VQ-RT-E3/README.md) |
| N1 | Engine patch 0002 and the controller's light collection work: probe and one night capture of the game with a landing light and six field floods traced. Open: LED spill lights, cost, soft edges, hysteresis as lights enter and leave range | [N1 record](../research/ray-tracing/VQ-RT-N1/README.md) |
| N2 | Application side implemented, headless checks (114 + 36): carried lights are traced by role (landing, navigation and strobe apertures, LED strip, lamp wash, field) with per-role stops, reserved slots for strobes, aircraft and field lamps, and a rescan when a light enters the tree, so a strobe is listed in the frame it first lights. On the RTX 3090 at dark night and at blue hour the stock kit's landing beam and both navigation aperture lights are traced by role beside four field lamps in that capture; the green and red navigation light shows on the grass at blue hour in both renderers. The game no longer swaps the aperture lights for the lamp wash in a traced flight, and a capture now advances an RGB rig. The RGB rig is now seen: with the Neon RGB kit the strips' light on the grass is blocked by gear, fuselage and tail when traced and passes through them in the normal renderer. Owed: the strobe: its light stays dark at the flash because the normal renderer's light budget grants it none on Standard. N2b (application side on patch 0016; headless 121 + 44 + 232 + 42 checks): the list reads the installed engine's reported capacity and reports `lights_matched`, and while specular rays show hit colours the kit's lit bulbs and LED strips are emission-only casters (their opaque hardware; the halo surface is never traced), which on the RTX 3060 Ti at dark night puts the port lamp's red on the wingtip film (14 px, up to +113 red levels) and the strobes' white only in their pulse, absent without specular rays and on the official engine, while no strip reflection shows in the close-up and five field lamps were out of reach in that Club capture | [Picture](../research/ray-tracing/VQ-RT-N1/windows-rtx3090-lamps-by-role-2026-12-12.jpg) · [N2b](../research/ray-tracing/VQ-RT-N1/emissive-reflections-2026-12-12.jpg) · [RGB strips](../research/ray-tracing/VQ-RT-N1/README.md#rgb-strips-vq-rt-n2-12-december) |
| O1 | Engine patch 0004 works in an overcast probe and in the game under the overcast sky; four rays cost 0.03 ms in flight. Open: night capture, close-view cost, a setting | [O1 record](../research/ray-tracing/VQ-RT-O1/README.md) |
| S5 | Static field objects trace behind `--rt_world=on`: 7 objects on Club, 0.17 ms in flight, review fixes made. Open: GPU captures after the fixes and under the Native technique, the barrier's large bound, people and vehicles | [S5 record](../research/ray-tracing/VQ-RT-S5/README.md) |
| M1a | Implemented, headless checks: people join the engine scene as traced-only batches. On Club 3 worker batches qualify (3 items, 22,147 triangles); the 8 batches of pilots, standing and seated people keep their native or projected cue shadow. GPU capture owed to the lead. The lane engine skips alpha-tested surfaces; with patch 0015 M1b marks these batches solid, so they cast | — |
| M1b | Application side implemented, headless checks (static 255, engine scene 219, coverage 23): people get a solid coverage mark; trees and the club hedge trace with measured foliage coverage. Club at High detail (the headless default): 21 tree batches, 143 items, 286 TLAS instances, 1.08 million instanced triangles, plus 10 hedge meshes; Extreme: 50 batches, 496 items, 992 instances, 3.79 million triangles; nothing over budget. Leaf coverage 0.16–0.36, hedge clumps 0.62. The in-field trees with a contact hull trace only under the Native technique; the maple batch is refused because one maple stands 900 m away. First captures on the RTX 3060 Ti: trees and hedge cast ground shadows (828 TLAS instances, none failed); the canopies shadowed themselves too darkly until patch 0017, which restores their brightness and keeps the ground shadows. Cost series on that card at 1080p: the hedge adds 0.24 ms to a flight frame (0.60 ms at p95) and the front trees 300 to 600 m away another 0.31 ms (0.51 ms), so tree batches are now traced within 300 m by default and the hedge at full reach. Owed: the Windows row, a cheaper hedge, a quality level that offers the far trees | [M1 record](../research/ray-tracing/VQ-RT-M1/README.md) |
| R0 | Patch 0007 works in a probe: glossy surfaces lose the sky reflection where a caster blocks it, with no double darkening against the ambient term. The blocked area is black, which is wrong on a mirror; a hit colour is the next step. Open: game capture, cost | [R0 record](../research/ray-tracing/VQ-RT-R0/README.md) |
| P1 | First look on Linux: the fork's path tracer renders the aircraft but not the game's own shaders. Decision, delegated by the owner: stop. Reopen if the fork gains ray-differential support for custom shaders | [P1 record](../research/ray-tracing/VQ-RT-P1/README.md) |
| E4 | Stage 1 works on the lane: patch 0006 builds the caster scene in the engine and a box and the Stik cast traced shadows through it; known-answer fixture and feature-off identity hold. The revision is validation-clean and the game gives the same shadow through it behind `--rt_scene=engine`. Open: cost, stage 2 (drafted as patch 0008) and stage 3 | [E4 record](../research/ray-tracing/VQ-RT-E4/README.md) |
| X1 | Windows rows on the RTX 3090: the lane builds with MinGW; five evidence runs, 218 steps, all passed, the last on the final patch set (0001 to 0011, 0013, 0014). Feature-off captures are byte-identical to the official engine. Everything traced costs 0.18 ms per frame at 1080p and 0.49 ms at 4K after patch 0013 (0.74 ms before it). The exit that never finished on Linux is an engine bug in the worker pool, fixed on the lane by patch 0014 and bounded in the game for the official engine; patch 0012 is retired. Open: export template and package, DLSS combination, merging aircraft surfaces into fewer TLAS instances (now a 0.08 ms question at 4K) | [X1 record](../research/ray-tracing/VQ-RT-X1/README.md) · [exit hang](../research/ray-tracing/2026-12-12-test-host-crashes.md#the-shutdown-deadlock) |
| S2, S3 | Done. On the RTX 3090 the composite on the official engine keeps gear legs and self-shadows the shadow map loses, matches the lane's integrated shadow, and costs 0.04 ms at 1080p and 0.18 ms at 4K. Decision: offered as an experimental option, off by default; the lane stays. The mode yields while the magnifier inset shows the aircraft, and the player route (saved option, admission, self-test, crash latch) passed on the RTX 3060 Ti and on the RTX 3090 (+0.05 ms in flight with the saved option). **Delivered 2026-12-12**: Settings shows the row. Owed: a capture with the inset, the antialiasing matrix, pilot judgement | [S2/S3 record](../research/ray-tracing/VQ-RT-S3/README.md) |
| S7 | Full mode added and made the lane's default request on 2026-12-12 at the owner's request: one start routine for every vehicle family, quality profiles Low/Medium/High, the field's buildings and people traced under the default shadow technique (D1), lamps chosen by what the camera sees (D2), occlusion grain removed by lane patch 0018 (D3). On the RTX 3090 (runs 11–13, 159 steps, all passed): better than the official engine in every daytime view reviewed; the default route runs Full; `--rt=off` is byte-identical to the official engine; the whole fleet, the flight shell, the helicopter, the MT8, the quad and the blimp trace; Full High costs +0.34 ms at 1080p and +0.66 ms at 4K. Mottled glossy metal (D4) repaired with a 0.25 specular roughness cut-off (runs 14–15). Independent review: two defects found and fixed. Open: the Full levels on the RTX 3060 Ti, pilot judgement in flight, the antialiasing matrix | [S7 record](../research/ray-tracing/VQ-RT-S7/README.md) |
| S8 | Day-cycle review on 2026-12-13 at the owner's request (runs 16–20 on the RTX 3090): Full is active and better from sunrise to sunset; the largest gains are morning and afternoon roof shade and the sunset shadows beyond the shadow-map range. The vegetation reach stays 300 m at every hour (700 m doubled the golden-hour cost for shadows too faint to see). The ambient rays' reach became part of the Full profile (High 5 m, Medium 3 m, Low 1.5 m) so covered spaces read as covered at low sun and under overcast. Faint low-sun shadows on grass and the firm overcast sun shadow belong to the grass and sky plans | [S8 record](../research/ray-tracing/VQ-RT-S8/README.md) |
| S9 | Objects near the pilot on 2026-12-13 at the owner's request (census `s9_near_pilot_census.gd`; runs 21–23 on the RTX 3090): the stations, barrier, buildings, people, cars and furniture were already traced; the windsock (support and basket as rigid casters, the fabric through moving rigid stand-ins), the flag (stand-ins; it had no shadow in either renderer) and the field lamps' masts and runway fixture rail now are, in the Full mode. At night the runway lights were already traced lamps. Open: the stand-ins in moving wind on a GPU, other fields | [S9 record](../research/ray-tracing/VQ-RT-S9/README.md) |
| S4, S6, E2, X2 to X4 | Not started | — |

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

**VQ-RT-S1 — Aircraft shadow window, seam A1 (4 days)**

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

- Decide, from image, cost and pilot evidence, which of A1 and A2 ships as an experimental option on the official engine, if either.
- Decide whether seam B is still worth its engine lane.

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

The caster scene moves from GDScript into the engine lane, following the owner's direction of 2026-12-11 towards native code. Today the application extracts triangles on the CPU, uploads its own buffers and rebuilds the TLAS through the scripting API; MultiMesh batches and skinned meshes cannot join. Reference: the NVIDIA fork builds its acceleration structures in C++ from the raster buffers ([P1 record](../research/ray-tracing/VQ-RT-P1/README.md)); it is MIT-licensed, so the reusable parts may be adapted with the notice kept.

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

1. F0 and F1.
2. F2. It decides the route.
3. F3, F4 and F5 in parallel on separate files. Then F6.
4. S1, S2, S3. E1 can run alongside them after F2.
5. E2, then E3, then S4 and S5. E4 follows S5 and replaces its script-side intake on the lane engine.
6. X1, then S6.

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
| Ship a seam A shadow in the official build as an experimental option | Decide at S3 from evidence. It would reach every RT-capable Forward+ player without a custom engine. |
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
