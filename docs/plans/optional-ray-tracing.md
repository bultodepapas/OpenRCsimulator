# Optional ray tracing (VQ-RT)

**Experimental. No ray-tracing (RT) configuration has passed product qualification.** The official engine can trace an aircraft shadow, Off by default. The patched engine traces the whole scene and requests Full by default.

| Question | Owner |
| --- | --- |
| Modes, admission, scene rules, engine lane, product gates, status of `VQ-RT-` steps | This page |
| Lit reflections, sky and ground light, water, bounce light, and their budgets (`VQ-RTL-` steps) | [Ray-traced realism](ray-traced-realism.md) |
| What to do next, in which order, and how to close it | [Execution order](ray-tracing-execution.md#start-here) |

[Evidence index](../research/README.md#ray-tracing) · [Original inputs](../research/ray-tracing/2026-12-11-plan-inputs.md) · [Roadmap](../../ROADMAP.md#graphics-landscape-and-readability)

VQ owns the image, GDU/DT the engine and package, VQ-04b shadows, FW/TOD/SUN lighting, L/LU/SC scenery and UI the settings.

## 1. Outcome and scope

Rasterization stays the primary renderer and the fallback.

| Build | Default request | What runs after admission |
| --- | --- | --- |
| Official engine | Off | **Aircraft shadows** uses the screen composite (seam A2). Full falls back to it with a notice. Aircraft drawn by a batched flight shell, such as the Extra 300 EP, keep raster shadows. |
| [Patched engine](../../tools/graphics/raytracing/README.md) with scene queries | Full | Integrated shadows (seam B). Full adds field casters, vegetation coverage, local lights, ambient and specular occlusion, and approximate hit colour and emission. |
| [Realism build](../../tools/graphics/raytracing/README.md#optional-realism-experiments) | As the patched engine | Developer trials of lit hits, diffuse light and water. [Maximum](../research/ray-tracing/VQ-RTL-D7/README.md) is a separate opt-in. |

**Target (owner, 2026-12-11).** Ray tracing across the whole game: sun and moon shadows, the aircraft, lighting, night flying, LEDs and lamps. RTX 3060 Ti first, then RTX 3090, then the top cards.

| Tier | Result wanted | Steps |
| --- | --- | --- |
| 1 | Exact sun or moon shadow of the aircraft on every surface at any distance, with a penumbra that widens with height; sharp self-shadows | S |
| 2 | Buildings, props, people, vehicles and terrain features cast traced shadows | S, E |
| 3 | Night lights stop at the airframe and shadow objects on the ground | N |
| 4 | Traced ambient occlusion under overcast, at dusk and at night | O |
| 5 | Vegetation in the traced scene, with alpha | M |
| 6 | The lake reflects the real scene without rendering it twice | R, now VQ-RTL |
| 7 | Indirect light on the aircraft and under cover. Conditional | G, now VQ-RTL |
| 8 | Path tracing for the fastest cards and for stills. Conditional | P |

| Hardware to qualify | Intended preset |
| --- | --- |
| RTX 3060 Ti, 8 GiB | Tiers 1–2, and 3 with few lights |
| RTX 3090, 24 GiB | Tiers 1–6 |
| RTX 5090 | Tiers 1–7, and 8 through the NVIDIA lane |

**Out of scope.** Changes to simulation, physics, collision, replay or the 240 Hz clock; the Compatibility and Mobile renderers; frame generation; RT as a default on the official engine or in Automatic. The [C++ shadow lab](native-shadows/README.md) is raster only; its [RT phases](native-shadows/gpu-routing.md#implementation-subphases) are proposals.

## 2. Engine facts

- The pinned official engine exposes acceleration structures and ray queries to scripts, on Vulkan only. It has no BLAS refit or compaction.
- `tlas_build` needs a nonzero hit-SBT range even for ray queries, so scripts build a minimal pipeline first. [Upstream closed the fix unmerged](../research/ray-tracing/2026-12-11-plan-inputs.md#31-godot-upstream).
- [F2](../research/ray-tracing/VQ-RT-F2/README.md) proved ray queries in RD compute and fragment shaders. A front face is counter-clockwise from the ray origin, the opposite of raster, so casters are traced two-sided. `blas_create` accepts malformed spans, so the application validates geometry first.
- A spatial `.gdshader` cannot issue ray queries. That is why the integrated form needs an engine patch.
- **Assumed:** everything about AMD and Intel drivers. No such hardware is available.

## 3. Design decisions

1. **Hybrid.** Raster draws primary visibility, materials, sky, transparency and UI. RT replaces one lighting term at a time.
2. **Ray queries, not pipelines.** They need no shader tables and run in compute and fragment shaders.
3. **Three integration designs.**
   - **Seam A1**, a sun-aligned shadow window on the official engine: a feasibility experiment, not in the application.
   - **Seam A2**, a [screen composite](../../app/render/ray_tracing/shadow_composite.gd) on the official engine: traces from resolved depth after the transparent pass and scales the colour by a diffuse model. It cannot separate specular light, emission or other lights from the sun's share, and it can darken a transparent layer over a shadowed pixel. [Chosen for the official build](../research/ray-tracing/VQ-RT-S3/README.md).
   - **Seam B**, integrated in the patched Forward+ scene shader: the query is the light's own shadow term for every receiver on the engine's light path, per shaded fragment under MSAA.
4. **No screen-space shadow history.** Penumbrae come from several samples on the light's disc, so a fast aircraft's shadow cannot lag or ghost. If the result is too noisy, filter in space only.
5. **One owner per caster.** A traced caster leaves the shadow map; the lit term takes the minimum of both visibilities.
6. **RT refines native shadows and never overrides the player's shadow choice.** It works only while the native directional shadow is active. Projected, Off and ShadowCore make it ineffective, with the reason `native_shadows_inactive`.
7. **Two registries.** A2 and the aircraft-only path use the [script registry](../../app/render/ray_tracing/scene_registry.gd). Full on the patched engine [marks casters](../../app/render/ray_tracing/engine_scene.gd) and the engine builds the scene. Compare both with the raster caster census.
8. **Thin engine lane.** One separable patch per seam, offered upstream where general. No path-tracing fork as the application engine.
9. **Traced ground truth.** Judge visibility against a many-sample trace, not against the shadow map. Judge darkness against a relit reference.
10. **Admission by capability and self-test**, not by GPU name.
11. **Requested, effective and observed state stay distinct.**
12. **Linux on Uranio is the first development row**, Windows the first packaged row.

[Differences from the audited plan](../research/ray-tracing/2026-12-11-plan-inputs.md#22-changed-with-reasons)

## 4. Architecture

### 4.1 Components

| Source | Responsibility |
| --- | --- |
| [settings.gd](../../app/render/ray_tracing/settings.gd) | Modes, profiles and pure policy resolution with reasons |
| [capabilities.gd](../../app/render/ray_tracing/capabilities.gd), [policy](../../app/data/gpu/ray_tracing_policy.json) | Device facts, deny list, driver minimums, tested list |
| [admission.gd](../../app/render/ray_tracing/admission.gd), [self_test.gd](../../app/render/ray_tracing/self_test.gd) | Self-test record, crash marker and its ownership |
| [flight_session.gd](../../app/render/ray_tracing/flight_session.gd) | Player and developer routes into a flight |
| [controller.gd](../../app/render/ray_tracing/controller.gd) | One active world: activation, per-frame update, retirement, status |
| [device.gd](../../app/render/ray_tracing/device.gd) | Ray-tracing GPU objects for one consumer |
| [static_casters.gd](../../app/render/ray_tracing/static_casters.gd), [foliage_coverage.gd](../../app/render/ray_tracing/foliage_coverage.gd), [motion_proxies.gd](../../app/render/ray_tracing/motion_proxies.gd) | Field casters, leaf coverage, rigid stand-ins for the windsock and flags |
| [light_selection.gd](../../app/render/ray_tracing/light_selection.gd), [emissive_casters.gd](../../app/render/ray_tracing/emissive_casters.gd) | Traced lamps and glowing hardware |
| `app/tests/test_rt_*.gd` | Headless policy, settings, registry and lifecycle tests |
| [research/performance/raytracing](../../research/performance/raytracing/README.md) | Known-answer fixture and measurement tools |
| [tools/graphics/raytracing](../../tools/graphics/raytracing/README.md) | Patches, build and verification |

Moving more per-frame work into native code belongs to [VQ-RTL-E1/E2](ray-traced-realism.md#2a-preserve-behaviour-during-the-port).

### 4.2 Scene contract

- **Which parts cast.** A part casts in the traced scene exactly when it casts natively. Blended canopies, the propeller disc, smoke and flames do not. Alpha-tested aircraft parts stay in raster and the census lists them.
- **Script geometry.** Build each BLAS from decoded mesh arrays, once per mesh, surface and LOD. Check spans and indices on the CPU with 64-bit arithmetic. The registry refuses a flight shell and any set above its triangle limit.
- **Flight shell.** The engine scene marks the shadow silhouettes once per carrier.
- **Rigid parts.** One BLAS per part, moved by instance transform only. Nothing is refitted.
- **Replaced meshes.** Crash fragments and rebuilt meshes are not admitted. When the aircraft breaks, RT retires for it and its casters return to the shadow maps.
- **Traced-only casters (engine scene).** Field objects whose shadow is off only because a shadow map cost too much are also traced: parked cars and aircraft, rocks and distant static meshes. They have no other shadow, so nothing is handed over. Flat overlays and decals stay out.
- **People (M1a).** Batches whose only sun cue is the contact patch are traced as solid triangles in their rest pose. Accepted approximations: vertex motion is ignored and alpha-cut hair casts solid. Where a native shadow or an active projected cue exists, that one stays. The contact patch stays too.
- **Vegetation (M1b).** Real 3D trees and the club hedge join through an explicit allow-rule. Leaves block a fixed pattern with the measured fraction of the leaf texture. Accepted approximations: rest pose, LOD 0, a pattern that ignores the texture, and bark that takes its foliage's coverage. Cards, impostors and ground cover stay out. A tree with a projected contact hull is traced only while projected cues are off. Reach and budgets are constants in [static_casters.gd](../../app/render/ray_tracing/static_casters.gd); `--rt_vegetation=<metres>` overrides the reach for measurements.
- **Wind and skinning.** Deforming geometry stays with the shadow maps unless a measured per-frame rebuild fits the budget.
- **TLAS.** Rebuild every frame. Include offscreen casters that can shadow a visible receiver.
- **Masks and facing.** Apply the full native layer and cast-shadow tests before admission. Keep double-sided and mirrored parts through instance flags.
- **Ray origin.** Offset along the geometric normal in proportion to the pixel footprint, plus a scale-aware minimum. This bounds the raster LOD error.
- **Lifetime.** Each record carries a world generation. Retire GPU objects after their last dependent frame.

### 4.3 Caster ownership and composition

1. **Mechanism.** On the script path the controller turns off casting per instance, which affects other lights too. With [engine ownership](../research/ray-tracing/VQ-RT-E4/README.md#patches-0008-and-0011-on-the-gpu) the engine decides every frame, before sun culling. A caster it skips, loses or has not built keeps its shadow-map shadow.
2. **Lit term.** `min(shadow_map_visibility, ray_traced_visibility)`, then the light's opacity, fade and cloud multiplication, applied once.
3. **Selected light.** Follow `ShadowSettings.casting_sun(world)` and check its identity every frame; lightning adds a second directional light. No casting sun means RT is ineffective.
4. **Transitions.** Publish ownership and the TLAS before the same draw. A late failure may leave the aircraft without a sun shadow for at most two frames.
5. **Projected cue.** Suppress it only after a confirmed good traced frame and restore it at once. The Vertical pilot aid is untouched.
6. **Receipt.** `ShadowSettings` reports RT as the owner of the affected casters.
7. **Other views.** Each viewport either traces the same scene or has a declared, tested omission. With A2, the lake reflection and the magnifier are declared omissions. They must show neither a doubled nor a wrong-side shadow.

### 4.4 Sampling

- **Soft.** 4, 8 or 16 stratified samples (Low, Medium, High) on the light's disc, 0.53° for the sun. Every sample is traced.
- **Early-out by bounds only.** A receiver whose cone misses every caster bound is lit without tracing. This is exact. Three probe samples that skip the rest were [rejected](../research/ray-tracing/VQ-RT-F6/README.md): they lost more than half of the penumbra at 100 m.
- **Rotation.** Advance the pattern only while a temporal antialiasing or reconstruction provider is active. The controller owns the index. It never comes from `TIME`, simulation random streams or weather.
- **Open.** With MSAA alone a moving penumbra can shimmer, and four samples quantise visibility in steps of 0.25. A close view that fills the screen with the footprint cost 1–4 ms at 16 samples.

### 4.5 Frame order

1. The simulation commits its tick; presentation poses the aircraft; the flight shell and camera finish their late updates.
2. On `RenderingServer.frame_pre_draw` the controller reads the transforms, updates the scene, publishes the frame and applies ownership.
3. Seam B traces during lighting. A2 runs after transparency.
4. Nothing flows back to simulation.

F5 still needs a test that moves a node late and compares the traced with the drawn transform.

### 4.6 Settings, admission and fallback

[Display preferences](../../app/app_state/display_preferences.gd) store `ray_tracing` (Off, Aircraft shadows, Full) and `ray_tracing_quality` (Low, Medium, High). Automatic never turns RT on. A saved Maximum survives a build change and runs as High without the [research opt-in](../../research/performance/raytracing/realism/README.md#maximum-trial).

| Route | Preference and admission | Crash marker |
| --- | --- | --- |
| Menu, or `--rt=settings` | Yes | Written before the tracer starts |
| Direct launch without `--rt` | Engine default, with admission | None |
| `--rt=aircraft_shadows`, `--rt=full` and the other `--rt_*` arguments | Developer override, no admission | None. These routes cannot verify player recovery. |

- **Eligibility.** Forward+, the main viewport, native directional shadows and a supported activity. The [Settings screen](../../app/ui/settings_screen.gd) estimates it for the selected vehicle; flight checks the real scene. Read `owns_aircraft` in the controller status for shadow ownership and the magnifier handoff.
- **Device.** Ray queries, pipeline support for the hit-SBT workaround, a discrete adapter, deny patterns, a minimum driver and a passed self-test. The self-test key holds adapter, driver and build. A pending self-test may start the test. A failed one, or an open marker, blocks RT.
- **Marker ownership.** The route writes a random token and holds a loopback UDP lease that sends no packets. Clean retirement checks the token before it removes the marker. If the marker cannot be written, flight stays on raster with the reason `latch_write_failed`, or `crash_latch_open` when another session holds it.
- **Manual recovery.** Saving Off clears an abandoned marker and leaves a held lease alone. A crash during the short file transaction can leave a `.lock` directory beside the marker; remove it only with all simulators closed. Markers from older builds carry no owner, so close those builds first.

**Open admission gaps.**

| Gap in the code | Closure |
| --- | --- |
| `device_facts()` leaves VRAM and required MiB at zero, and `evaluate()` then skips the memory check. | Supply measured facts. Test unknown, insufficient, exact and sufficient memory. Report unknown as unknown. |
| `tested_hardware` matches an adapter substring and a comparable driver only. The one policy entry is a Linux RTX 3060 Ti *extension probe*; its OS, driver and scope are ignored, and [the test](../../app/tests/test_rt_capabilities.gd) expects `true` for it. | Separate a probe from a qualified configuration. Vary OS and driver for the same model. |
| `latch_write_failed` has no player text in `reason_text`, and a refusal at flight start is only logged. | Tell the player why RT did not start. |
| Marker failure, competing launches and interrupted ownership are [tested headless](../../app/tests/test_rt_flight_session.gd) only. | Exercise them on each packaged platform. |

**Acceptance contract.** Keep the player's request and recover to raster on failure. Retire GPU resources after completion. No scans, builds or traces while Off, including after deactivation. Compile shaders at loading boundaries. Show requested and effective state. Keep, Revert and Restore work on both engines.

### 4.7 Engine lane

The [patch table](../../tools/graphics/raytracing/README.md#patches) lists what each patch adds, with its evidence and [rules](../../tools/graphics/raytracing/README.md#rules).

- The startup setting `rendering/openrc/ray_tracing/scene_queries` gates every RT code path. With it off, a frame must stay byte-identical to the official engine ([checked through patch 0018](../../tools/graphics/raytracing/README.md#patches)).
- Compatibility and Mobile must keep compiling.
- The sun seam reaches receivers on the engine's directional-light path only. S4 must list the shaders that compute their own lighting.
- The traced term keeps the light's opacity and clouds but not the shadow-map distance fade.
- A lane build is a different engine: it needs its own native-kernel, replay and package checks.
- The upstream API is experimental. Recheck it at each pin move.

## 5. Budgets and gates

Proposed limits, to freeze in F0. Reference device: RTX 3060 Ti at a real 1920×1080 output and internal resolution.

| Gate | Limit |
| --- | --- |
| Frame pacing | Process-loop p95 ≤ 18 ms and p99 ≤ 25 ms, simulation-to-wall ratio 0.99–1.01, in ordinary flight |
| Added GPU time, p95 of matched per-frame differences | Tier 1 ≤ 0.7 ms; tiers 1–2 ≤ 1.5 ms; tier 3 from the N1 measurement; tier 4 adds ≤ 1.5 ms; tier 6 costs no more than the planar reflection it replaces |
| Added CPU | ≤ 0.25 ms per frame; no recurring scene traversal or mesh readback |
| Added peak GPU memory | Tier 1 ≤ 32 MiB; tiers 1–2 ≤ 128 MiB; all tiers ≤ 512 MiB |
| Off | No RT counters advance. On the patched engine, at most the larger of 0.10 ms or 1% of the control p95 |
| Hard shadows | Known-answer cases match a float64 CPU oracle exactly away from declared edges |
| Soft shadows, 16 samples | Mean visibility error ≤ 0.02 and p95 ≤ 0.10 against 256 samples, with the caster 2, 30 and 100 m above the receiver |
| Soft shadows, 8 and 4 samples | Reported against the same reference; S2 sets the limits. Do not offer a level with visible dither at the default MSAA. |
| Thin parts | Struts, wires and a parked propeller are separate regions with the limits of their level |
| Darkness | Umbra within 5% of the native umbra on the same receiver, at noon, low sun and haze |
| Motion | No lag, trail or detachment, including a pass faster than one shadow width per frame |
| Benefit | The predeclared defect regions improve, and a blinded pilot review of ordinary circuits prefers or accepts the result. A still alone does not qualify. |
| Simulation tripwire | Same inputs, backend and checkpoints give the same accepted state with RT on and off |

- Budget 1440p and 4K after 1080p; 720p last.
- RT is opt-in on the official engine, so its On cost is budgeted here. Its Off cost counts against the [shared visual allowance](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c).
- Uranio shares its GPU. Qualify limits below 0.2 ms only on a dedicated host.
- Report source review, compilation, GPU completion, image, performance and package evidence separately. Record output, drawable, internal and traced sizes.

## 6. Steps

Evidence goes under `docs/research/ray-tracing/<step>/`. Each step ends with retain, revise or stop.

### 6.0 Status

**The code runs; qualification is missing.** The tables below hold the only status of each VQ-RT step. [Execution order](ray-tracing-execution.md#start-here) sets the next task. The people and vegetation rules (M1a, M1b) are in [the scene contract](#42-scene-contract).

### 6.1 Foundation

| Step | Done | Open |
| --- | --- | --- |
| VQ-RT-F0 · Baseline | Proposed limits in section 5 | Club and Green raster controls at 1080p: Ugly Stik circuit, approach, landing and ground roll; Extra 300 electric with its shell; noon, low sun, overcast and moonlit night. Declare the defect regions: shadow beyond native range, gear contact, tail and strut self-shadow, non-ground receivers. Freeze the budgets. |
| VQ-RT-F1 · Host | [Guarded GPU session](../research/ray-tracing/VQ-RT-F2/README.md#f1-guarded-session) | — |
| VQ-RT-F2 · Known-answer fixture | [Answers and cases](../research/ray-tracing/VQ-RT-F2/README.md); [malformed geometry rejected](../research/ray-tracing/VQ-RTL-V1e/README.md#invalid-geometry) in the research build | Keep the original and strict results separate |
| VQ-RT-F3 · Admission | Policy, self-test, marker and refusal in code; [player path on a real GPU](../research/ray-tracing/VQ-RT-S3/README.md#the-player-route-on-a-real-gpu) | The [gaps above](#46-settings-admission-and-fallback); unsupported hosts; forced exit |
| VQ-RT-F4 · Settings | Resolver, persistence, Settings row, Keep, Revert, Restore | Compare preview, saved request and flight receipt on both engines |
| VQ-RT-F5 · Registry and ownership | [Aircraft registry](../research/ray-tracing/VQ-RT-F6/README.md#f5-caster-scene), engine ownership | Census across fields, shell and shadow techniques: traced set equals raster set. Rendered ownership and motion tests. |
| VQ-RT-F6 · Feasibility | [Ledger](../research/ray-tracing/VQ-RT-F6/README.md#f6-ledger). The Extra 300 electric parts cost 169.9 MiB against 32 allowed; the engine scene later used the shell silhouettes. | World cost and retiring memory |

### 6.2 Shadows on the official engine

| Step | Done | Open |
| --- | --- | --- |
| VQ-RT-S1 · Aircraft shadow | [Composite probe](../research/ray-tracing/VQ-RT-S1/README.md). The ground window (A1) gained little over the projected cue and was not adopted. | Handoff, lake, magnifier and shell-fallback captures; frames without a shadow across transitions |
| VQ-RT-S2 · Soft penumbra | [Sampled disc in the composite](../research/ray-tracing/VQ-RT-S3/README.md) | MSAA off to 8× and each reconstruction provider; moving thin parts; visible grain per level |
| VQ-RT-S3 · Checkpoint | A2 selected on 12 December 2026 | Pilot readability |

### 6.3 Engine lane and integrated shadows

| Step | Done | Open |
| --- | --- | --- |
| VQ-RT-E1 · Lane tooling | [Linux baseline](../research/ray-tracing/VQ-RT-E1/README.md), Windows in X1 | Native-kernel admission, replay and package identity |
| VQ-RT-E2 · RD repairs | Geometry checks in the [research series](../../research/performance/raytracing/realism/series) | Bring them into the ordinary lane, remove the pipeline workaround, report upstream |
| VQ-RT-E3 · Sun seam | [Integrated sun, Off controls and idle cost](../research/ray-tracing/VQ-RT-E3/README.md) | [Listed there](../research/ray-tracing/VQ-RT-E3/README.md#open) |
| VQ-RT-E4 · Engine caster scene | [Stage 1 rigid meshes, stage 2 MultiMesh, engine ownership](../research/ray-tracing/VQ-RT-E4/README.md) | Stage 3: refit skinned meshes from the skinning output, which needs an RD refit call. Partial batches and bounds under failure. |
| VQ-RT-S4 · Integrated aircraft shadows | Runs in the game on the lane | Opaque, transparent and custom-light receivers; every viewport; other lights unchanged with the sun off; list of shaders with their own lighting |
| VQ-RT-S5 · Static world | [Club casters](../research/ray-tracing/VQ-RT-S5/README.md) | Contact cues, long low-sun shadows, tier 2 budget, terrain decision |
| VQ-RT-S6 · Product qualification | [Shutdown repair](../research/ray-tracing/2026-12-12-test-host-crashes.md#the-shutdown-deadlock) | Everything in [section 7](#7-verification) on the exported package, with owner flight review. Needs X1. |
| VQ-RT-S7 · Full mode | [Profiles and vehicle families](../research/ray-tracing/VQ-RT-S7/README.md) on the RTX 3090 | Full levels on the 3060 Ti; [items not shown](../research/ray-tracing/VQ-RT-S7/README.md#not-shown-yet). Its frame medians are not GPU p95. |
| VQ-RT-S8 · Day cycle | [Day and dusk](../research/ray-tracing/VQ-RT-S8/README.md) | Other fields |
| VQ-RT-S9 · Nearby objects | [Moving stand-ins](../research/ray-tracing/VQ-RT-S9/README.md) | Windsock and flags in wind; other fields |

E4 rules: keep the script registry as the A2 route and as the comparison reference; count memory where structures are created; cap BLAS builds per frame. Retain notices for code reused from the [NVIDIA fork](../research/ray-tracing/VQ-RT-P1/README.md).

### 6.4 Later tiers

Start a new tier only when captures show its trigger. Write its specification first.

| Step | Done | Open, or trigger to start |
| --- | --- | --- |
| VQ-RT-N1 · Positional lights | [Landing lights and lamps](../research/ray-tracing/VQ-RT-N1/README.md) | Cost per light, then the tier 3 budget |
| VQ-RT-N2 · Occlusion for aircraft and field lamps | [Roles, stops and reserved slots](../../app/render/ray_tracing/light_selection.gd), [emissive hardware](../research/ray-tracing/VQ-RT-N1/emissive-reflections-2026-12-12.jpg), [strips](../research/ray-tracing/VQ-RT-N1/README.md#rgb-strips-vq-rt-n2-12-december) | Blocked increment within the lighting track's [5% gate](night-flight-lighting.md#research-informed-follow-up-work); strobe spill at the Standard light budget; source changes. A reflected flash does not prove spill. |
| VQ-RT-O1 · Ambient occlusion | [Runs in Full](../research/ray-tracing/VQ-RT-O1/README.md) | Overlap with SSAO; night cost |
| VQ-RT-O2 · Occlusion wiring | In Full with O1 | Double-darkening check against SSAO and contact cues; tier 4 budget and benefit |
| VQ-RT-M1 · Coverage | [People and vegetation](../research/ray-tracing/VQ-RT-M1/README.md) | Worker batches and hedge cost. True alpha is [VQ-RTL-H5](ray-traced-realism.md#9-phase-5-bounce-light-foliage-and-night). |
| VQ-RT-M2 · Static vegetation | Trees and hedge within the profile's reach | Wind deformation, only if a per-frame rebuild fits; opacity micromaps |
| VQ-RT-R0 · Specular occlusion | [One ray for glossy surfaces](../research/ray-tracing/VQ-RT-R0/README.md), with approximate hit colour and emission | [Listed there](../research/ray-tracing/VQ-RT-R0/README.md#open) |
| VQ-RT-R1, R2, G1 | Superseded on 2026-12-13 | [VQ-RTL-L1 to L5](ray-traced-realism.md#7-phase-3-ray-tracing-adds-light) |
| VQ-RT-P1 · NVIDIA path tracer | [Trial stopped](../research/ray-tracing/VQ-RT-P1/README.md): the game's shaders do not compile there | Reopen if the fork gains ray-differential support for custom shaders |
| VQ-RT-P2 · Reference renderer | [Offline accumulation](../research/ray-tracing/VQ-RTL-P2/README.md) as VQ-RTL-P2 | A paused-view mode needs its own plan |

New lights come from their owners: [FW-RGB-18](night-flight-lighting.md#lamps-that-light-their-surroundings-fw-rgb-18) for aircraft and [FW-91 to FW-96](../FIELD-WORLD-PLAN.md#night-light-review-fw-9196) for the field. The [scene-light setting](local-lights.md#levels-and-budget) governs how many are drawn; at Maximum, submit every eligible active light that fits the renderer and record any limit. [Content census for tiers 3 to 6](../research/ray-tracing/2026-12-11-next-tier-inputs.md)

### 6.5 Platforms

| Step | Status and work |
| --- | --- |
| VQ-RT-X1 · Windows | [Editor build demonstrated](../research/ray-tracing/VQ-RT-X1/README.md). Open: export, licences, receipts, Standard recovery launcher, production native backend, replay. |
| VQ-RT-X2 · AMD and Intel | Waits for hardware. Admitted by self-test and labelled untested. |
| VQ-RT-X3 · NVIDIA lane | DLSS and DLAA with integrated shadows. Ray Reconstruction only with a radiance tier. |
| VQ-RT-X4 · Apple | Stays with [DT-MAC-13d](apple-metalfx.md#8-denoised-upscaling-and-its-rt-prerequisite). Share the registry contract and the settings key. |

### 6.6 Order

[Execution order](ray-tracing-execution.md#start-here). One runtime candidate at a time, and one owner for the Uranio GPU.

## 7. Verification

| Family | Covers | Where |
| --- | --- | --- |
| Known-answer GPU | BLAS, TLAS, query results, validation layers | F2 fixture on Uranio and RTX 3090 |
| Policy and settings | Resolver, persistence, Keep, Revert, Restore, Automatic exclusion | Headless, test pool |
| Negative hosts | Clear refusal and zero RT work | Intel UHD 630, Compatibility, M1 when reachable |
| Census | Traced set equals raster casters per technique, shell and aircraft | Headless plus one GPU capture |
| Image | Reference tracer and relit comparison, thin parts, low sun, both fields | GPU hosts, lossless |
| Motion | Fast pass, hover, flare, camera cuts, pause, reset, world replacement | GPU hosts |
| Lifecycle | On and off, Home to Fly to Home over 20 cycles, break-up, device loss, crash marker | GPU hosts |
| Performance | Off and On runs of the [performance tour](../../tools/godtest/PERFORMANCE_TOUR.md) and an ordinary circuit | GPU hosts |
| Simulation | Exact replay with RT on and off | [Flight-log workflow](../FLIGHT-LOGGING.md) |
| Package | Exported identity, missing-component refusal, recovery launcher | Target OS |

- S6 uses eleven alternating Off and On process pairs, matched per-frame differences and the [baseline protocol](global-performance-visual-quality.md#baseline-protocol). Earlier steps use three pairs and make no claim below 0.2 ms.
- A GPU test must fail, not skip, without a device.
- A result qualifies only the measured device, driver, build, content and resolution.

## 9. Risks and stop rules

| Risk | Response |
| --- | --- |
| A2 over-darkens or fails under MSAA | Keep it as a development fixture; other receivers wait for seam B |
| The engine API changes | Keep RD ray-tracing calls behind the registry and controller |
| Grain or shimmer at the default MSAA | Offer only the levels that pass. Add a spatial filter, never a temporal one without a new decision. |
| A close view fills the screen with the footprint | Per-part bounds, fewer samples at close range, or a cap on the traced area |
| A caster set is too heavy | The registry refuses it; that aircraft needs a lighter caster |
| Fragment queries exceed the budget | Trace only where the shadow map cannot decide, or lower the samples |
| The extra shader version multiplies compile time | Restrict it to the permutations flight uses, or stop seam B |
| LOD mismatch causes acne | Footprint-scaled offset; if that fails, pin the traced part's raster LOD |
| Crashes or wrong images on untested hardware | Self-test, crash marker, deny list, untested label |
| A tier shows no benefit the pilot can see | Stop it. A smaller set is a valid result. |
| Uranio overheats or its shared workload degrades | Stop the run. Never bypass the guards. |

After two materially different failures of one gate, record the counterexample and leave that capability blocked. Do not lower a limit after seeing a result.

## 10. Owner decisions

| Decision | State |
| --- | --- |
| Scope and hardware order | **Decided 2026-12-11:** section 1. |
| Default in the patched engine | **Decided 2026-12-12:** Full, as an experimental feature. The official engine stays Off. |
| Ship seam A2 in the official build | Experimental option, Off by default ([S3](../research/ray-tracing/VQ-RT-S3/README.md)). |
| Offer RT on untested RT hardware | **Decided 2026-12-11: yes**, behind the self-test and crash marker, labelled untested. |
| Carry a patched engine for Linux and Windows | **Yes**, it follows from the scope. |
| Direction | **Stated 2026-12-11:** native engine code in C++, robustness and optional quality. GDScript keeps orchestration, settings and admission. |
| NVIDIA fork's path tracer | **Stopped.** See P1 for the condition to reopen. |
| Specify later tiers only at their trigger | Accepted by the lead, 2026-12-11. |
| Exempt opt-in RT from the shared +0.5 ms allowance while On | **Pending.** Recommended: yes; Off stays inside it. |
| Must the Windows RT build carry DLSS and Reflex | **Pending.** Recommended: not for the first qualified row (X3). |
| NRD under NVIDIA's licence if a denoiser becomes necessary | Deferred. |
| Move the lane to 4.8 stable | **Pending** GDU qualification. |

Audit branches are kept by the tags `audit/VQ-RT-ray-tracing-2026-11-20-evidence` and `audit/VQ-RT-nvidia-2026-12-06-evidence`.

## 11. Not planned

Cloud and volumetric shadows, frame generation, multiview and XR, Home and Workshop previews, photographic scenery with baked light. Each needs its own trigger and plan.

## 12. Mapping to the audited phases

The [audited plan](https://github.com/bultodepapas/OpenRCsimulator/blob/78a55683ee61aa0494601773cfaab3bfac2175d6/docs/plans/optional-ray-tracing.md) used `VQ-RT-00` to `VQ-RT-19` on unmerged branches. They are not step IDs here. This page governs where they conflict.

| This plan | Audited | Still useful |
| --- | --- | --- |
| F0, F1 | 00 | Identity freeze, drift table, measurement discipline |
| F2, E2 | 01, 02 | Span checks, typed inputs, synchronization table, negative cases |
| F3, F4 | 03, 04, 12 | Requested and effective state, inert Off |
| F5, F6 | 05–08 | Caster rules, masks, facing, generations |
| S1–S5, E3 | 09–11 | Light identity, receiver rules, sampling mathematics |
| S6, X1, E1 | 13–15 | Recovery, lifetime, paired statistics, package admission |
| X2–X4 | 16–18 | Per-lane prerequisites |
| O, M, R, G, P | Section 10 | Their prerequisites |
