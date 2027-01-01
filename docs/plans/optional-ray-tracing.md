# Ray tracing in OpenRC Simulator

**VQ-RT and VQ-RTL share this plan.** The official engine can trace a vehicle shadow. The private Windows build offers integrated Full through Settings. The owner accepted the visuals. [Phase C passed on DEVIL](../research/ray-tracing/2026-12-27-audit.md#candidate-cost-on-devil) for the private RTX 3090 configuration.

[Next task](#start-here) · [Implementation](#4-implementation-map) · [Phases and exits](#60-status) · [Cost limits](#5-budgets-and-gates) · [Source and visual audit, 27 December 2026](../research/ray-tracing/2026-12-27-audit.md) · [Evidence by step](../research/README.md#ray-tracing)

## Start here

**Next task — [finish the RTX 3090 comparison for Phase E](#phase-e--extend-coverage).** [Moving shadows and retracts passed](../research/ray-tracing/2026-12-27-audit.md#moving-ground-shadows-and-gear) in the research editor. The [aerial lake correction](../research/ray-tracing/2026-12-27-audit.md#lake-entry-and-reflection-ownership) is the only shading change from Phase E. The separate [Mustang finish](../research/ray-tracing/2026-12-27-audit.md#mustang-bare-metal) is in source and outside the existing Windows package. Keep High at 16/4/1, terrain reservation off and pilot zoom optional.

**Before promoting the next build.** [The controller review](../research/ray-tracing/2026-12-27-audit.md#controller-and-visual-review) reproduced missed night repairs, stale Full status after scene failure and a repeated recovery warning. Extend the existing engine and Settings fixtures. Require correct marks after a mesh change, bounded recovery with or without sun, and no warning for Home's own marker. Verify on the H1 failure-injection editor before repeating C.4. Keep a separate check for the normal TLAS error because H1 suppresses that message.

**Home follow-up.** The [workbench](#home--aircraft-on-the-workbench) uses Full in source. Verify it on a fresh integrated Windows build before promoting it. The installed Phase C package predates this change.

1. [Uranio completed the 1080p sequence](../research/ray-tracing/2026-12-27-audit.md#combined-chase-cost). On an idle DEVIL, run the [combined chase](../../research/performance/raytracing/realism/README.md#moving-shadows-and-vehicle-changes) at noon, 21:00 and noon again at native 1920×1080. Compare the same 120 poses in both orders. Require complete timestamps, uninterrupted cache deferral on each draw, no pending builds and correct ownership at each block boundary. Inspect the held images. Repeat the 3090 lake at 2560×1440 only after its own 1080p sequence passes. Keep the platforms separate.
2. Continue [B.2 and B.3](#62-compare-aircraft-shadows-and-full-in-flight) independently. The [Mustang comparison](../research/ray-tracing/2026-12-27-audit.md#mustang-flight-and-home-handoff) fixed a missing section of the nose shadow. On the H1 research editor, reject a candidate acceleration structure build in flight. Compare the first affected draw and recovery with the same poses in Off and Full. Check for one moving silhouette, no missing contact and no retained caster. Leave F conditional.
3. Keep private build `fbcb2256b657` on DEVIL as the baseline. Run `C:\OpenRC-C4m48\Play\OpenRC Simulator RT Experimental.exe`, choose Settings → Graphics → Details + → Ray tracing (experimental) → Full and High, then Keep changes. Retain Off and the previous 0023 package for rollback.

**[Candidate qualification](../research/ray-tracing/2026-12-27-audit.md#candidate-cost-on-devil).** RTX 3090, driver 621.40, Vulkan Forward+, native 1920×1080, 4× MSAA, High 16/4/1, 120 FPS cap, VSync off, 120 Hz desktop. Three alternating pairs passed. Full and Off each had a valid output window on separate attempts. [Ordinary 60 FPS missed](../research/ray-tracing/2026-12-27-audit.md#windows-high-at-controlled-and-ordinary-clocks) on the earlier circuit. Off overhead is resolved only at controlled 60 FPS. Profile entry waits separately. Keep player defaults and driver policy unchanged.

**[Estimated completion](../research/ray-tracing/2026-12-27-audit.md#completion-estimate) — about 95% of the first experimental Full option.** Keep distribution private.

## 1. Outcome and scope

Deliver an **experimental NVIDIA option** in a separately identified Windows build. Use Vulkan Forward+, first at native 1920×1080. Develop on Uranio's RTX 3060 Ti 8 GiB and verify the installed package on DEVIL's RTX 3090. These are separate results. Keep the ordinary distribution and Standard recovery route usable without the patched renderer.

**The first scene** is the Ugly Stik at Club Field in daylight. From the pilot station a low bank should be easy to read against trees. The shadow should cross grass and runway, soften with height and meet the wheels on touchdown. In chase or close-up, struts should shade the fuselage and the shelter roof should shade the people beneath it. Require a visible improvement at normal size. A difference visible only in a magnified crop is a reason to keep working.

| Player path | What the code offers today |
| --- | --- |
| Official engine, fresh profile Off | Aircraft shadows uses a screen composite (A2). Full resolves to Aircraft shadows with a note. A batched shell such as the Extra 300 EP needs the engine scene and keeps raster here. |
| [Regular patched engine](../../tools/graphics/raytracing/README.md), scene queries available, fresh profile Full | Integrated lighting (B). Aircraft shadows still uses script casters. Full requests the engine scene, eligible field objects, foliage, lamps, ambient and glossy occlusion, approximate reflected colour and emission. |
| [Research engine](../../tools/graphics/raytracing/README.md#optional-realism-experiments) | Adds a separate patch series. Lit surfaces, filtered diffuse and traced water require runtime controls. [Maximum](../research/ray-tracing/VQ-RTL-D7/README.md) also needs renderer support and `OPENRC_RT_MAXIMUM=1`. A saved unavailable Maximum runs at High. |

The experiment targets NVIDIA first. Capability checks still apply to every adapter. Automatic graphics never selects RT. Preserve both engine defaults unless the owner changes them. Installing the experimental build is a choice and its Full default must be clear before first flight.

## 2. How to work

1. Take the first open subphase in [delivery order](#60-status). Use its existing VQ step IDs in code and evidence. VQ owns rendering, UI owns settings, GDU/DT own engine and packaging. [Lighting](dynamic-lighting.md), [shadows](shadows.md), scenery and aircraft owners supply shared inputs.
2. Reproduce one problem using [the smallest relevant check](#7-verification). Keep a matched Off or last accepted control. Change one thing. Compare the actual draw, including any fallback.
3. Mark the row **done** only when its exit is observed. Link the dated result and advance **Next task**. A partial row has working code and an outstanding check or repair. If blocked, state what would unblock it and take an independent row. An optional trial can close by retaining the cheaper path.
4. Record revision, changed files or patches, actual settings and device, reproduction, before/after result, cost, limits and rollback. Include output, drawable, internal and traced sizes. Reopen only affected rows when an input changes. Keep captures and logs outside Git except for concise supporting evidence.

## 3. Rendering design

Raster owns primary surfaces, the sky, transparent layers and UI. Trace selected lighting terms. No renderer writes into the 240 Hz simulation.

- **A2** reconstructs world position from resolved depth after transparency. The [compute composite](../../app/render/ray_tracing/shadow_composite.gd) estimates the sun's share using diffuse lighting and scales the entire pixel. This can darken glass, highlights and emission, especially at MSAA edges. The [sun-aligned window A1](../research/ray-tracing/VQ-RT-S1/README.md) was retired.
- **B** queries visibility inside the patched Forward+ lighting shader. It can shadow the affected light independently. The shader cannot supply lighting to a material that bypasses that path. Record custom receivers explicitly.
- Keep direct moving shadows free of screen history. Give each lighting contribution one owner. Preserve the environment or raster result on a missing hit, failed build or unsupported material. [Graphics decisions](../decisions/graphics-policy.md#ray-traced-realism-adds-light)

## 4. Implementation map

### 4.1 Components

[FlightSession](../../app/render/ray_tracing/flight_session.gd) starts and retires one [controller](../../app/render/ray_tracing/controller.gd) for fixed wing, helicopter, ground vehicle, multirotor or airship. [Device](../../app/render/ray_tracing/device.gd) manages rendering resources. The script route needs both ray queries and a minimal pipeline for the pinned engine's hit shader binding table requirement. Keep the [known-answer fixture](../research/ray-tracing/VQ-RT-F2/README.md) when changing this workaround.

### 4.2 Scene contract

| Source | Working boundary and failure to check |
| --- | --- |
| [Geometry intake](../../app/render/ray_tracing/scene_geometry.gd) and [script registry](../../app/render/ray_tracing/scene_registry.gd) | Validate vertex and index spans before submission. Reuse rigid mesh acceleration structures (BLAS) and move instances in the top-level structure (TLAS). The registry caps aircraft at 400,000 triangles and refuses flight shells. Check mirrored parts and replaced meshes. |
| [Engine marks](../../app/render/ray_tracing/engine_scene.gd) and [engine patches](../../tools/graphics/raytracing/README.md#patches) | Use raster buffers for rigid surfaces and MultiMesh, including shell silhouettes. Build up to eight surfaces per frame. Skinned and morphing geometry cannot be assumed current. A slow refresh forgets missing bases and retakes the largest visible aircraft samples after part or shell changes. Check partial batches, off-camera casters, damage and new world generations. |
| [Static selection](../../app/render/ray_tracing/static_casters.gd), [foliage](../../app/render/ray_tracing/foliage_coverage.gd), [motion proxies](../../app/render/ray_tracing/motion_proxies.gd) | Field selection starts at load. Refreshing existing marks does not discover a new field. Some parked objects cast only in RT. People use solid rest poses, trees and hedge use fixed coverage, and flags and windsocks have rigid stand-ins. Distant impostors and ground cover stay out. |
| [Caster colour](../../app/render/ray_tracing/caster_color.gd) and [emission](../../app/render/ray_tracing/emissive_casters.gd) | Regular Full uses an average from the casting surface with most triangles, plus approximate lighting and eligible emission. It cannot reproduce every painted marking or a secondary shadow. Check in-place material changes as well as material replacement. |

### 4.3 Caster ownership and composition

For the integrated sun use the lesser of raster and traced visibility, then apply opacity once. The engine excludes a caster from the sun map only when fully traced. Script ownership changes the instance's casting flag and can affect other lights. Confirm tracing before hiding a projected Sun cue. Restore it on withdrawal. Preserve the Vertical aid and the separate missing-skylight contact patch.

On A2 the first dispatches leave colour untouched until the script takes over casting. The [collector](../../app/render/projected_shadow.gd) identifies meshes that supplied faces. Only these leave the shadow maps. Hubs and drives skipped by the rotor filter keep their original casting mode. A handoff refuses stale sources if a mesh was freed, moved outside the model or replaced since binding. Rebind for geometry changes during flight. Check rising `applied_frames` as well as `traced_frames`. The receiver bias caps at 50 mm along the normal plus 2 mm toward the sun. This still exceeds the radius of small wheels. Inspect contact in motion.

Admission requires native shadows under [Automatic or Native](../../app/render/shadow_settings.gd). Projected, ShadowCore and Off block activation. During a flight, a lost casting sun can suspend the aircraft shadow while lamp or ambient work continues. Check the actual light, especially at twilight or during lightning. The magnifier yields tracing while open. Do not infer ownership from an enabled setting or a nonempty TLAS.

### 4.4 Sampling

Keep separate positions for direct and secondary rays in Full. [Thin covering](../../app/render/world/cloud_shade.gdshaderinc) moves `LIGHT_VERTEX` toward the sun so transmitted light can reach the shaded side. Use that lookup for sun and lamp shadows. Start ambient and glossy rays at the visible triangle with its own geometric normal and distance for bias. Use the original view for reflection.

[Profiles](../../app/render/ray_tracing/settings.gd) use 4, 8 or 16 solar samples for Low, Medium or High. Full adds 2, 4 or 4 ambient rays out to 1.5, 3 or 5 m and one glossy ray (normally 2.5 m). Vegetation reach is 150, 300 or 300 m. Quad sharing reduces grain. Use a fixed sample pattern without temporal reconstruction. Keep conservative cone bounds and the 0.53° solar diameter. [Sparse early rejection](../research/ray-tracing/VQ-RT-F6/README.md) lost thin penumbrae. A centre miss cannot clear the disc.

### 4.5 Frame order

After the accepted pose, shell and camera updates, the controller samples the scene at `frame_pre_draw`. Publish transforms, light identity, visibility and generation for the same draw. B shades during lighting, A2 after transparency. Verify a late gear movement against the displayed transform. On failure restore raster, stop submissions and retire resources after their last use. The controller still performs main-thread work and synchronous status queries.

### 4.6 Settings, admission and fallback

[Settings → Graphics → Details + → Ray tracing (experimental)](../../app/ui/settings_screen.gd) predicts the next flight. A pending self-test shows the mode it will try. A separate line shows the current or last menu flight in this process, including the quality that ran and any fallback reason. Starting an Off flight clears the previous line. Shared [preferences](../../app/app_state/display_preferences.gd) omit values equal to the running engine’s defaults. The experimental Windows profile always writes the selected mode on save so Off survives High → Standard → High. A fresh profile or a missing key follows the running engine’s defaults.

| Route | What it proves |
| --- | --- |
| Home → Hangar or Change skin | Integrated Full can own the visible workbench. Check the [preview](../../app/ui/home_scene.gd) independently of flight. Closing Settings reapplies the chosen quality. The flight history line still refers to a flight. |
| Menu → Keep → Fly | Saved request, applied preference, [admission](../../app/render/ray_tracing/admission.gd), self-test, crash marker and actual flight. Required for the player verdict. |
| Direct `--rt=settings` | Loads `user://settings.cfg.display` and takes admission and marker handling. Useful for repeatable captures. It skips menu interaction. |
| Direct with no mode | Engine default through admission, without a player marker. |
| `--rt=full` or `--rt=aircraft_shadows` | Developer rendering only. Bypasses admission and recovery. Clear `OPENRC_RT_ARGS` and all individual overrides for player checks. |

[Device admission](../../app/render/ray_tracing/capabilities.gd) requires the main Forward+ view, valid policy, ray queries, the pipeline workaround and an eligible discrete GPU. Software renderers and known old drivers are refused. Capable unlisted devices can try the self-test.

- **Tested hardware.** One [policy record](../../app/data/gpu/ray_tracing_policy.json) must match the entire RenderingDevice name, OS, normalized driver release and render scope. Use `engine_full`, `integrated_aircraft_shadows` or `script_aircraft_shadows` (official composite). Windows NVIDIA driver-store versions normalize to release numbers. The shipped extension probe grants no label. Keep unknown or ambiguous versions untested.
- **Memory.** Patch 0021 reads total device-local capacity on the selected discrete Vulkan adapter. Admission samples current local Vulkan Memory Allocator (VMA) allocations and adds the [working allowance](#5-budgets-and-gates) of 32 MiB for aircraft, 256 MiB for Full or 512 MiB for supported Maximum. Refuse known capacity below 6,000 MiB or less than 1,024 MiB above this estimate. Equality passes. Missing values, including on older and official engines, leave headroom unknown unless the capacity alone fails. The flight report separates `local_allocations_mib` and `reserve_mib`. Their sum is `required_mib` when allocations are known. Zero for the allocation and total means unknown. Other processes and allocations outside VMA are excluded. Check peak usage separately.
- **Flight result.** Read `FlightSession.status().admission`. Compare `requested`, `planned_mode` and startup `profile` with `effective_mode`, `effective_quality`, `runtime_reason` and `memory`. Binding and failed starts report Off. Check `state`, `seam`, `caster_scene.effective`, `engine_owns_casters` and `owns_aircraft` together. A missing engine scene or ownership API falls back to the script aircraft profile, or raster for a shell.
- **Dusk.** `scene_live` means submission. At a dark start Settings shows Unconfirmed until a draw is confirmed. `lamps_confirmed` can establish Full with `shadow_suspended` independently of `scene_confirmed` and aircraft shadow ownership. On a flight through sunset, `scene_confirmed` may persist while the same scene continues tracing. Check the [dusk receipt](../../tools/graphics/raytracing/README.md#menu-and-recovery-evidence) and inspect the actual receiver.

A pending [self-test](../../app/render/ray_tracing/self_test.gd) may start binding. A failed result or open marker blocks it. The key includes adapter, driver and build. The registry and engine bind functions both run the device check even when a previous pass exists. A failed marker write refuses before controller allocation with `latch_write_failed`. A live lease can produce `crash_latch_open`. A token and loopback lease protect the live owner. Keeping Off clears an abandoned marker and respects a live one. A stranded marker `.lock` directory needs manual removal with every simulator closed.

### 4.7 Engine lane

The [project](../../app/project.godot) sets `rendering/openrc/ray_tracing/scene_queries`. Only a supporting build and device can expose it. The [build wrappers](../../tools/graphics/raytracing/README.md) apply the pinned regular series through 0023, with 0012 retired. Patch 0019 adds native lamp IDs, 0020 adds fireflies, 0021 adds memory reporting and [0022](../../tools/graphics/raytracing/patches/0022-openrc-rt-surface-receiver.patch) separates the ray origins. [0023](../../tools/graphics/raytracing/patches/0023-openrc-win32-vulkan-instance.patch) fixes the Windows Vulkan surface handle. Avoid double registration with the native kernel. Only `RT_REALISM=1` appends the [research series](../../research/performance/raytracing/realism/series). Its surface table has a separate startup switch. [Live Stik paint](../../research/performance/raytracing/realism/README.md#flight-albedo-layers) and [terrain normals](../../research/performance/raytracing/realism/README.md#horizon-crossing) are opt-in research paths. The [directional fill comparison](../../research/performance/raytracing/realism/README.md#directional-wing-cards) also runs on the regular patched editor and affects Off and Full equally.

The [export presets](../../app/export_presets.cfg) include the policy file. [Export](../../app/export.sh) uses official inputs and the [release manifest](../../tools/release/manifest.py) rejects custom Windows and Linux release templates. The separate [experimental exporter](../../tools/graphics/raytracing/package_windows.py) derives a temporary preset and isolated application name. Its embedded manifest retains the native kernel's official qualification and adds the paired patched engine. Only the Windows experimental preset accepts both. The [0023 menu checks](../research/ray-tracing/2026-12-27-audit.md#windows-menu-and-recovery) cover this separate package.

## 5. Budgets and gates

**Working targets.** Freeze before comparing a candidate. Budget over Off on the same binary, content, backend, viewport, scale and input tape. Use the 1080p envelope on the 3090 first as a proposed conservative check. Report each device separately. Higher resolutions come later, 720p last.

| Scope | Added GPU time, p95 of matched differences | Added peak GPU memory |
| --- | ---: | ---: |
| Aircraft alone | ≤ 0.7 ms | ≤ 32 MiB |
| Aircraft and field shadows alone | ≤ 1.5 ms | ≤ 128 MiB |
| First Full preset, RTX 3060 Ti 1080p | ≤ 2.5 ms total | ≤ 256 MiB |
| Later Maximum trial, RTX 3090 1440p | ≤ 4 ms total | ≤ 512 MiB |
| Conditional RTX 5090 4K | ≤ 6 ms total | ≤ 512 MiB |

The Full envelope adapts the existing D5 target to the first build. It includes structures, tracing and filtering. Component limits diagnose regressions and do not add to the total. Measure the cost per night light. A water replacement must also beat or match active planar at paired p95.

- Added main-thread time ≤ 0.25 ms/frame. No recurring tree traversal or mesh readback. Live process-loop p95 ≤ 18 ms, p99 ≤ 25 ms, simulation/wall 0.99–1.01. Check real presentation and first-use hitches separately. A GPU median or a capped FPS readout cannot clear this gate.
- Off has no active RT work or increasing RT counters. Patched Off overhead ≤ the larger of 0.10 ms or 1% of control p95. Shared changes stay under the [common allowance](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c). Treat the separate On allowance as proposed until the owner approves it.
- For a shadow algorithm change, require hard queries to match the float64 CPU oracle exactly away from edges. At 16 samples target mean visibility error ≤ 0.02 and p95 ≤ 0.10 against ≥ 256 samples at 2, 30 and 100 m. Include thin gear, stopped propeller and glancing angles. Aim for umbra within 5% of native on the same diffuse receiver. Report the same errors at 4 and 8 samples and check visually for dither. Reject a detached shadow, trail, lost bank cue or new flicker even if the averages pass.

## 6. Delivery order

### 6.0 Status

**Phases A through C deliver the initial option.** D and E improve it. F is conditional. Product qualification is separate. A row label such as A.2 is a location in this plan. Use the listed track IDs for evidence. RT and RTL stand for VQ-RT and VQ-RTL. A prefix carries to the next step in a group. Unprefixed groups in A–C start with RT.

| Phase | Current state | Next handoff |
| --- | --- | --- |
| [A. Player trust](#61-foundation) | [Menu and Off restart](../research/ray-tracing/2026-12-27-audit.md#official-menu-and-cold-start) and [fresh Linux launches](../research/ray-tracing/2026-12-27-audit.md#linux-startup-order) passed in development | [Windows menu, recovery and corrected instructions passed](../research/ray-tracing/2026-12-27-audit.md#windows-recovery-on-the-blue-hour-build) |
| [B. First flight](#62-compare-aircraft-shadows-and-full-in-flight) | [0022 restores the wing and preserves the ground shadow on Windows](../research/ray-tracing/2026-12-27-audit.md#windows-0022-flight-and-cost) | [0023 bank and landing captured](../research/ray-tracing/2026-12-27-audit.md#windows-solar-comparison). Owner accepted the experimental visuals. [Pilot diagnosis complete](../research/ray-tracing/2026-12-27-audit.md#bank-size-and-background) |
| [C. Windows experiment](#63-deliver-the-windows-experiment) | [Private export and paired dusk](../research/ray-tracing/2026-12-27-audit.md#windows-blue-hour-on-two-aircraft) and [recovery](../research/ray-tracing/2026-12-27-audit.md#windows-recovery-on-the-blue-hour-build) passed on the RTX 3090 | [C.4 passed](../research/ray-tracing/2026-12-27-audit.md#candidate-cost-on-devil) at 1080p and a 120 FPS cap. Repeat after a renderer change |
| [D. Materials and light](#phase-d--wing-light-and-materials) | Recovered underside color. [Fin sampling](../research/ray-tracing/2026-12-27-audit.md#eight-ambient-rays-in-flight) and [pilot framing](../research/ray-tracing/2026-12-27-audit.md#bank-size-and-background) compared. Fixed sunlight in the optional inset. [Mustang close reflections](../research/ray-tracing/2026-12-27-audit.md#mustang-bare-metal) in source | [D.2 passed on the research editor](../research/ray-tracing/2026-12-27-audit.md#mirrored-seam-and-material-recovery). [D.3 paint audit](../research/ray-tracing/2026-12-27-audit.md#stik-paint-coverage). [D.4 retained the control](../research/ray-tracing/2026-12-27-audit.md#terrain-at-the-club-tower). [D.5 retained High](../research/ray-tracing/2026-12-27-audit.md#diffuse-light-under-the-wing-and-porch). No new preset qualified |
| [E. Coverage](#phase-e--extend-coverage) | [Field coverage](../research/ray-tracing/2026-12-27-audit.md#field-coverage-in-wind), [night lamps](../research/ray-tracing/2026-12-27-audit.md#night-lamps-and-spill) and [lake reflections](../research/ray-tracing/2026-12-27-audit.md#lake-entry-and-reflection-ownership) compared on DEVIL | [Moving ground shadows passed](../research/ray-tracing/2026-12-27-audit.md#moving-ground-shadows-and-gear). [Combined chase](../research/ray-tracing/2026-12-27-audit.md#combined-chase-cost) passed at 1080p on Uranio. DEVIL remains open |
| [Home. Aircraft selection](#home--aircraft-on-the-workbench) | [Five models and the bench](../research/ray-tracing/2026-12-27-audit.md#home-workbench) compared in Off and Full on Uranio | Check the orbit and transfer to flight on a new Windows package. |
| [F. Additional techniques](#phase-f--conditional-work) | [F.1 isolated fin grain](../research/ray-tracing/2026-12-27-audit.md#f1-fin-grain), F.2 and F.3 deferred | Defer higher ray counts until the measured cost fits |

For M1a people and M1b vegetation, see [scene limits](#42-scene-contract) and the [Club measurements](../research/ray-tracing/VQ-RT-M1/README.md). The [wind comparison](../research/ray-tracing/2026-12-27-audit.md#field-coverage-in-wind) records the limits of the retained approximations.

### 6.1 Foundation

**Phase A — Make the player route trustworthy.** F1 guarded launches, F2 query fixtures and the F3 marker-write refusal remain in place. [Implementation evidence and remaining device run](../research/ray-tracing/2026-12-27-audit.md#phase-a-follow-up).

| Subphase and state | Implementation | Exit check |
| --- | --- | --- |
| A.1 · F3 · done | Admission and the tested label are independent. Evidence follows the rendering path. | Exact synthetic record passes. Probe, different OS, driver, scope or similar name stays untested. A capable unlisted card can try. |
| A.2 · F3 · done | [Regular High](../research/ray-tracing/2026-12-27-audit.md#club-shadow-isolation) recorded 603 + 256 = 859 MiB against 24,322 MiB. Official reported unknown. | The reported baseline plus the active tier allowance equals the estimate. Missing usage stays unknown. Measure actual peak separately in C.2. |
| A.3 · F3/F4 · done | Settings separates the next request from the observed result. Localized text covers failed marker writes, binding and fallback. | Keep, Revert, Restore, failed self-test and interrupted markers pass. Fixed-wing and helicopter failures retain the choice and leave raster available. Keeping Off clears an abandoned marker and preserves a live owner's marker. The Windows package refused projected shadows and an interrupted session. |
| A.4 · F4/E4 · done | [Official Home](../research/ray-tracing/2026-12-27-audit.md#official-menu-and-cold-start) showed the fallback. Full at High ran Aircraft shadows. Home released the claim and crash marker. Keep Off survived a process restart. | The next flight had no controller, active tracing, claim or marker. [Integrated Full](../research/ray-tracing/2026-12-27-audit.md#club-shadow-isolation) has separate saved-setting evidence. |

**Exit A met.** [Linux NVIDIA Vulkan](../research/ray-tracing/2026-12-27-audit.md#linux-startup-order) now starts the Home loader after the cloud shader primer exits. Two fresh profiles and a warm restart passed Home → Fly → Home → Quit with normal priming. Keep this order when changing startup. The [Windows portable run](../research/ray-tracing/2026-12-27-audit.md#windows-menu-and-recovery) covers Full and Off.

<a id="62-shadows-on-the-official-engine"></a>

### 6.2 Compare aircraft shadows and Full in flight

**Phase B — Make one flight look better.** Use the official option as the fallback and the regular patched engine as the Full candidate. See the [headless landing and RTX fixture results](../research/ray-tracing/2026-12-27-audit.md#phase-b-follow-up). The [composite](../research/ray-tracing/VQ-RT-S3/README.md), [integrated sun](../research/ray-tracing/VQ-RT-E3/README.md) and [Full profiles](../research/ray-tracing/VQ-RT-S7/README.md) already run in editor builds.

| Subphase and state | Work | Complete when |
| --- | --- | --- |
| B.1 · F0, RTL-V1a–d · done | The [Club recorder](../../research/performance/raytracing/realism/README.md#club-flight-comparison) matched 841 draws per arm from pilot, chase and close-up. Reuse natural light, seed `VQ-RTL`, 4× MSAA, native scale and fixed exposure. | The same accepted poses, camera, time and FOV play on both sides. Official Off vs aircraft, patched Off vs Full and both Off views have route receipts. Reject a deliberately wrong camera or inactive trace. |
| B.2 · S1–S4, RTL-S1 · partial | [Low pass and touchdown](../research/ray-tracing/2026-12-27-audit.md#club-shadow-isolation) show a cleaner shadow. The bounds shortcut made no difference. [Green](../research/ray-tracing/2026-12-27-audit.md#green-paradise-at-0800) matched across a low-sun cut. [Mustang side views](../research/ray-tracing/2026-12-27-audit.md#mustang-flight-and-home-handoff) cover gear travel, two heights and the bank. Check shadow width at fixed framing, overcast, transparent and emissive receivers. | Contact follows height and old pixels clear on the next draw. No doubled cue, unexpected lamp dimming or obvious edge noise. A2 limitations are bounded or it yields to raster. |
| B.3 · F5/F6, E4, S5/S9 · partial | [A2 preserves both drives and hub](../research/ray-tracing/2026-12-27-audit.md#aircraft-handoff-and-shadow-review). Full confirmed 85 parts and a Club field mesh. HX-700 handoff, Extra shell, partial batches, magnifier, gear and failure have headless checks. The [scripted gear and field change](../research/ray-tracing/2026-12-27-audit.md#moving-ground-shadows-and-gear) passed. [Live gear, Home, yield and controller failure](../research/ray-tracing/2026-12-27-audit.md#mustang-flight-and-home-handoff) have GPU evidence. Inspect shelter occupants, a caster outside the camera, break-up and a rejected build during motion. | The presented frame has the intended owner, or an explained omission and a working fallback. No stale shadow or missing contact during return. A second affected vehicle still works. |
| B.4 · S7/S8, RTL-A0–A2 · partial | [0022 on Windows](../research/ray-tracing/2026-12-27-audit.md#windows-0022-flight-and-cost) clears the dark band, keeps the shadow connected through contact and passes the short cost comparison. [C.4 repeated the bank and contact windows](../research/ray-tracing/2026-12-27-audit.md#windows-native-motion-review) in a native diagnostic export. The small aircraft still blends into trees. | Preserve the close view and touchdown cue. Require readable orientation, pilot review and matched cost before changing High. |

**B.1 controls.** [Club](../../research/performance/raytracing/realism/club_flight_probe.gd) drives the saved settings route. It records official Off once and checks accepted inputs on all three replays. Require applied A2 frames, or integrated Full with engine ownership, a confirmed field mesh after warm-up and 16/4/1 rays. A2 reports bind eligibility and raster handoff only for individual meshes. Off must keep its controller absent. [Compare](../../research/performance/raytracing/realism/club_compare.py) all four runs before blind review. Keep explicit Full, research flags and lit hits in [V1](../../research/performance/raytracing/realism/v1_flight_probe.gd). Use the menu for C.3.

**Exit B.** Retain the smallest visibly better preset. If only Aircraft shadows passes, keep it available and leave Full open. Preserve fallback views and the matched flight for C. Do not spend the first milestone on water or global illumination.

<a id="63-engine-lane-and-integrated-shadows"></a>

### 6.3 Deliver the Windows experiment

**Phase C — Package and measure Full.** C.1–C.4 passed for the private configuration in [Start here](#start-here). Use the regular lane and its [engine caster scene](#42-scene-contract), without the research bundle or a required vendor SDK. [Static decisions](../research/ray-tracing/VQ-RTL-E2a/README.md) and [flag and light selection](../research/ray-tracing/VQ-RTL-E2b/README.md) already have C++ comparisons. The script still manages ordinary flights.

| Subphase and state | Work | Complete when |
| --- | --- | --- |
| C.1 · E1/E2, X1 · done on DEVIL | [C.4 repeated the paired export](../research/ray-tracing/2026-12-27-audit.md#windows-blue-hour-on-two-aircraft). [0023](../research/ray-tracing/2026-12-27-audit.md#portable-0023-result) passed 91 F2 checks with synchronization validation, copy verification and native High and Standard captures. For a new build repeat the [paired export](../../tools/graphics/raytracing/README.md#windows-experimental-package) with `--validation-zip`. Keep all receipts and logs. | The patched editor passes F2 and synchronization validation. The clean copy starts Vulkan High on the production native backend. Missing or mixed components fail verification. Standard works. |
| C.2 · RTL-E1/E2a/E2b, RTL-V2 · done on DEVIL at 1080p High, 120 FPS cap, VSync off | [All three ordinary pairs, live CPU and pacing passed](../research/ray-tracing/2026-12-27-audit.md#windows-ordinary-flight-and-preset-choice). [Controlled 60 FPS GPU and Off](../research/ray-tracing/2026-12-27-audit.md#windows-high-at-controlled-and-ordinary-clocks), [entry](../research/ray-tracing/2026-12-27-audit.md#windows-entry-and-steady-flight), [present requests and peak allocations](../research/ray-tracing/2026-12-27-audit.md#windows-swapchain-and-peak-allocations) measured separately. [Output timing passed](../research/ray-tracing/2026-12-27-audit.md#windows-display-output). Off overhead remains unresolved at ordinary 120 FPS. Ordinary 60 FPS Full remains over budget. | Pass the [budget](#5-budgets-and-gates) on a full tape with profiling off. Report first use and presentation separately. If over, reduce one measured term and repeat B. Compile at loading boundaries. Move a proven CPU bottleneck to C++ only after matching ordering, replacement, exit and failure with immutable inputs and one submitter. |
| C.3 · F3/F4, X1 · done on DEVIL | [C.4 verified the recovery wording and 939 matching native ticks](../research/ray-tracing/2026-12-27-audit.md#windows-recovery-on-the-blue-hour-build). [0023](../research/ray-tracing/2026-12-27-audit.md#windows-menu-and-recovery) passed the menu route and matched 872 shared native ticks. Repeat on a new package with the [opt-in menu recorder](../../tools/graphics/raytracing/README.md#menu-and-recovery-evidence). Select High, restart if needed, Keep Full, fly, return Home, Keep Off and fly again. Repeat with a refused setup and an interrupted flight. | Without developer arguments, confirm effective settings, active rays, live engine scene, aircraft ownership, clean teardown, a visible refusal and raster recovery. Save another display setting in Standard and verify Off survives the return to High. Replaying identical inputs on the same native backend gives identical accepted state. |
| C.4 · S6 experimental checkpoint · done for private 1080p | [Windows Blue hour](../research/ray-tracing/2026-12-27-audit.md#windows-blue-hour-on-two-aircraft) passed for the Stik and Research Trainer. Both landing beams reached the grass with the sun suspended. Use the [paired dusk check](../../tools/graphics/raytracing/README.md#menu-and-recovery-evidence) after changes. [Native motion pairs](../research/ray-tracing/2026-12-27-audit.md#windows-native-motion-review) passed capture checks. The owner accepted the visuals. [Candidate timing, memory and display checks passed](../research/ray-tracing/2026-12-27-audit.md#candidate-cost-on-devil) on the [private target](#start-here). Entry remains slow. | Pass the [visual and performance checks](#7-verification) on the named target, including the menu route. Label only the tested hardware/build combination. Keep the prior package and Off available for rollback. |

**Exit C met on DEVIL for this private target.** A player can install, understand, enjoy and disable Full without console flags. The 3060 Ti Linux and 3090 Windows rows remain distinct. Do not infer Windows 3060 Ti performance from Linux. A limited experiment does not authorize a default change or public release.

### 6.4 Later tiers

A research result below means a fixture or a specific build worked. Port only the selected pieces, one at a time, with an Off switch, a matched improvement and a measured cost. Keep the previous flight when a trial loses.

#### Phase D — Wing light and materials

**Goal.** A banking Stik picks up the sky on one side and the field on the other. Keep the pilot's orientation cues. Reuse the [lighting baseline](../LIGHTING.md#natural-light) and the [research controls](../../research/performance/raytracing/realism/README.md).

| Subphase and state | Next change and exit |
| --- | --- |
| D.1 · RTL-A0–A3, S3, M1 · comparison complete | [Linux](../research/ray-tracing/2026-12-27-audit.md#surface-receiver-correction) and [Windows](../research/ray-tracing/2026-12-27-audit.md#windows-0022-flight-and-cost) confirm the underside fix. Keep [High](../research/ray-tracing/2026-12-27-audit.md#eight-ambient-rays-in-flight) and [optional zoom](../research/ray-tracing/2026-12-27-audit.md#bank-size-and-background). The [inset](../../app/main.gd) shares the flight sun. Default-size body contrast and the dark tail remain polish work. For any new lighting change require a clearer bank at matched framing on both paints, one sun, plausible metal, unchanged sky and day/night response, the Green marking at 156/160/164, linkage at 320 and contact at 420/480. Check cost before adoption. |
| D.2 · RT-R0, RTL-H0–H2a, V1e, L1 · done in research | [Mirrored seam, failed upload, overflow, recovery and fixed-face reflection passed](../research/ray-tracing/2026-12-27-audit.md#mirrored-seam-and-material-recovery). Retain the [per-draw wing checks](../../research/performance/raytracing/realism/README.md#wing-light-in-flight). On any change, match hit geometry and material generations, withdraw unsafe bindings and recover on the first valid update. The regular renderer still uses packed hit color. |
| D.3 · RTL-H2b/H3, M1/M2/M4 · Stik audit complete | [Measured paint hits, overflow, missing maps and return](../research/ray-tracing/2026-12-27-audit.md#stik-paint-coverage). Keep four ordinary slots. Preserve a single sRGB decode and linear data. Before adopting a new Stik finish, require a cleaner 4 m fin and fuselage on both paints without lost markings, linkage, pilot bank or contact. Check 20/50/100 m and repeat C cost. Test a mapped metal response separately, then canopy on an aircraft with glazing. |
| D.4 · RTL-H4a/b, L3a · comparison complete | [Both reservations](../research/ray-tracing/2026-12-27-audit.md#terrain-at-the-club-tower) covered the 800 m seam, recovered on the first draw and passed the fade. Both flattened the tower footings. Leave the reservation off and glossy reach at 2.5 m. Reopen only for a change that preserves foreground contrast and current terrain bindings within 16 MiB on the [same crossing](../../research/performance/raytracing/realism/README.md#compare-the-terrain-reservations). |
| D.5 · RTL-L2/A4/L6a, S1 · comparison complete | The [linear fixture](../research/ray-tracing/2026-12-27-audit.md#diffuse-light-under-the-wing-and-porch) confirmed diffuse replacement and the custom irradiance fallback. The four-ray switch showed no clear effect within repeat variation. The underside brightened but the bank showed no clear gain and the shadow grew grainier. Leave diffuse and interleaving in research. Keep full-resolution glossy rays. Reopen for a visible gain in motion with clean shadow edges and stable thin parts. |

**D.3 follow-up · [Mustang bare metal](../research/ray-tracing/2026-12-27-audit.md#mustang-bare-metal) · implemented in source.** Keep the distance-filtered finish on the bare fuselage and fixed tail. The shared material also changes the close highlight in Off. Full uses the existing glossy ray for the wing and tail reflections. Keep player sheets, sprayed wing roughness, global cutoff, sample counts and texture budgets unchanged. At the next Windows package check, compare factory and Red Tail at 4 m through a bank, confirm the silver and red reflections and check the 20/50/100 m silhouette. Include the Mustang in the next C cost run before qualifying the package.

**D.3 follow-up · [Aserradero varnish](../research/ray-tracing/2026-12-27-audit.md#aserradero-varnish) · implemented in source.** Keep the Turbo Lumber’s satin upper wing and horizontal tail, polished fin and grain-dependent fuselage highlight. Full uses seven part swatches for reflection hits. Off shares the base finish. Keep the global cutoff and texture budget unchanged. On the next Windows package, bank through the glint, check the stamp and reflected stabilizer, then switch to JR Servos Tribute and back. Require legible grain, a stable tail reflection, clean paint changes and unchanged distant readability before qualifying the finish in flight.

**Next surface comparisons.** Work on one material at a time. At 1080p High, hold the light and pose, compare Full with its glossy ray disabled, then check Off. Keep a visible improvement only if it survives motion without extra shimmer or lost contact. Measure the winning view before expanding coverage.

1. **Pit objects and wood.** Start with an isolated timber prop within the 2.5 m glossy reach. Hold the polished aircraft still and compare the prop present and hidden with the glossy ray on and off. Require a localized reflection that follows the bank and leaves the hardware neutral. Reuse the [shelter wood maps](../../app/scenery/pit_shelter_roof.gdshader) for direct detail. Keep the [flightline barrier](../../app/render/flightline_barrier.gdshader) and [pavilion](../../app/scenery/pavilion_finish.gdshader) out of any whole-object wood tint. They mix materials. Split hits by surface only if the comparison shows a visible error.
2. **Ground and grass.** Reuse the E.1 wheel and low pans. Start with the existing [damp ground mask](../../app/render/ground.gdshader). Compare a damp strip and dry control at the same grazing angle. Check the reflected ground color on metal, contact at the wheels and wind in [near grass](../../app/render/near_grass.gdshader). Leave dry turf and blades diffuse. Reject broad glare, sparkling edges or a rolling brightness change at a material boundary.

**Promotion gate for D.** No new engine effect or preset cleared this gate. High remains the baseline for E. To promote a change, require a visible gain during the bank and a stable close view through a livery change. Required materials survive the saved settings path without a developer layer directory. Reuse C's timing and withdrawal checks on the chosen effects.

#### Phase E — Extend coverage

| Subphase and state | Next change and exit |
| --- | --- |
| E.1 · RT-M1/M2/S9, RTL-H5/S2 · comparison complete | [Six 09:00 pans in wind](../research/ray-tracing/2026-12-27-audit.md#field-coverage-in-wind) kept gaps, parked wheel contact and the off-screen fence shadow. Meadow blades moved separately from the wheel view. Ordinary alpha testing tied. Reserving the map slots darkened the fuselage. Keep fixed vegetation coverage, solid rest poses and existing ground cover. Reopen only for a visible improvement on the [same pans](../../research/performance/raytracing/realism/README.md#ground-contacts) without losing lit materials, edge stability or distant brightness. Time a visible winner. |
| E.2 · RT-N1/N2/O1/O2, RTL-N1/N3 · comparison complete on Vulkan | [HX-700 spill, Stik beacon crossing and two fitted strips](../research/ray-tracing/2026-12-27-audit.md#night-lamps-and-spill) passed the [research checks](../../research/performance/raytracing/realism/README.md#night-receivers-and-beacon-crossing). Keep [Scene lights](local-lights.md#levels-and-budget) unchanged and lines developer-only. The tail is still dark and the glossy card shows a broad highlight. Reopen for a visible flight improvement with automatic strip selection, actual airframe occlusion and measured cost. [Night pilot acceptance](night-flight-lighting.md#discriminating-acceptance-fixtures) stays separate. |
| E.3 · RTL-M3/L4 · comparison complete on Vulkan | [Matched chase views](../research/ray-tracing/2026-12-27-audit.md#lake-entry-and-reflection-ownership) isolated the bands in shared water shading. High now blends in airborne ripples. Keep the reflection probe, optional planar capture and developer-only water rays. [Handoff checks](../../research/performance/raytracing/realism/README.md#lake-entry-and-handoff) recovered the masks and image. Reopen traced water only for legible moving markings, a single glint, no black frames or feedback and a paired p95 win over [active planar](../research/ray-tracing/VQ-RTL-L4/README.md#active-planar-cost). |
| E.4 · RT-E4/S5/S7/S8, RTL-V2 · comparison complete on Vulkan | [Stik and P-51D](../research/ray-tracing/2026-12-27-audit.md#moving-ground-shadows-and-gear) matched all 24 first and settled pairs. Headless checks cover all three gear pivots and pose ordering. [B.3](../research/ray-tracing/2026-12-27-audit.md#mustang-flight-and-home-handoff) checked projection throughout the gear cycle on Uranio. Raster covers the field change until Full takes over. Keep the [coverage and omission rules](../../research/performance/raytracing/realism/README.md#moving-shadows-and-vehicle-changes). Reopen for a stale or doubled silhouette before adding deformation or refit. The accepted B/C package is unchanged. |

**Exit E · open on DEVIL.** Each retained extension must earn its cost on its own scene and the combined daylight and night flights. [Uranio completed both and repeated noon](../research/ray-tracing/2026-12-27-audit.md#combined-chase-cost). Repeat the 1080p sequence on the 3090 before its lake run at 1440p. Keep the existing budgets. Use the full [preset protocol](#7-verification) if a quality setting changes.

#### Home — Aircraft on the workbench

**Implemented in source.** Use the [same integrated controller](../../app/render/ray_tracing/controller.gd) and the saved Full quality in the main viewport. See the [Uranio comparison](../research/ray-tracing/2026-12-27-audit.md#home-workbench). This pass adds no flight effect or new setting.

| Step and state | Implementation and exit |
| --- | --- |
| Home.1 · verified on Vulkan | [Home](../../app/ui/home_scene.gd) binds the displayed aircraft and the combined table, tools and shelf alongside the field. Require normal admission and recovery. Keep the raster cues until engine confirmation. A late failure must close the marker and stay idle until selection, screen or quality changes. Off, Aircraft shadows, unsupported builds, non-aircraft activities, XR and isolated inspection stay on the existing preview path. |
| Home.2 · verified on Vulkan | The [table material](../../app/ui/home_workbench.gdshader) reads matching grain normals, keeps dry boards matte and gives oil and tagged steel separate highlights. Compare the same parked poses with glossy rays disabled. Check the Stik, Mustang, Aserradero, glider and floatplane. Preserve paint selection and contact when changing models. |
| Home.3 · Linux comparison complete, Windows open | [Work lights](../../app/ui/home_workbench.gd) follow field activation and the Scene lights level. At Club, compare Day and Blue hour at 1920×1080. Require readable propeller and gear, local shadows, visible background lights and stable table coverage. Record settled GPU time. Inspect the orbit, change paint, open Settings, then Fly → Home → Off on the updated Windows package. Require one owner and no stale marker after release. Repeat with field lights disabled. |
| Home.4 · [verified on Linux](../research/ray-tracing/2026-12-27-audit.md#night-on-the-workbench), Windows open | Full preserves dim gradients and reflected lamps. A cool cross-light separates the wing and tail at night. Repeat Club at 1080p with the Stik under a full moon and Red Tail and Aserradero without a moon. Require smooth shadows, readable gear, no dropped emissions, stable table tracing and comparable settled cost. Check field lights off, Blue hour, Settings and Day. Require unit gain on release and unchanged daylight. |
| Home.5 · [verified on Linux](../research/ray-tracing/2026-12-27-audit.md#navigation-and-strobes), Windows open | In Full with Standard or High aircraft lighting, check the stock Stik and Red Tail at night. Keep port and starboard colours distinct. Require the double flash, dark gap and separate red beacon in the [lens](../../app/ui/home_bench_lens.gdshader) and reflected emission. Keep Reduced flashes steady, the world clock fixed and stock materials restored on exit. Repeat on Windows, then inspect a moonless Neon RGB flight. |
| Home.6 · [verified on Linux](../research/ray-tracing/2026-12-27-audit.md#led-light-on-the-deck), Windows open | In Full at Club, compare the same moonless view with and without [strip lighting](../../app/ui/home_bench_signals.gd). On High, check both wings on the Stik and Aserradero and the ventral fallback on Red Tail. On Standard, check the single central pool. Preserve wood grain, tyre contact and both navigation lights. Isolate strip shadows by removing just those sources from the ray list. Require no strip lights on Low, in daylight or after release. Repeat at 1080p on Windows. |

Next, inspect grazing reflections during a slow orbit before adding more samples. The combined bench has one material hit color. If this visibly flattens reflections, isolate timber from hardware at the mesh source before considering more texture fetches.

#### Phase F — Conditional work

| Trigger | Trial and stop rule |
| --- | --- |
| F.1 · RTL-L3b/L6b/N2 · sampling comparison closed | [The four-ray pattern](../research/ray-tracing/2026-12-27-audit.md#four-rays-on-the-fin) missed the threshold. [Eight rays](../research/ray-tracing/2026-12-27-audit.md#eight-ambient-rays-in-flight) improved the close-up but left the bank hard to read. Keep 16/4/1. Reopen only for a visible close-view need. Require a matched cost pass before changing a preset. |
| F.1 · residual noise | Keep the 0.25 gloss cutoff and exhaustive eligible lights. Test wider lobes or resampling only if the [mottled rim](../research/ray-tracing/VQ-RTL-L3b/README.md) and [red variance](../research/ray-tracing/VQ-RTL-N2/README.md) improve. Reuse history only for indirect light on static receivers. Reject moving hits and reset on disocclusion, cuts, resize, seek and generation changes. |
| F.2 · RTL-L5a/L5b/L7 · missing bounce | Resolve the [runway disagreement](../research/ray-tracing/VQ-RTL-L5a/README.md#stik-replay) before expanding probes or a second bounce. Require lower independent error than L2, no wall leaks, stale cells or light left after a flash. |
| F.3 · RTL-C2/P1/P2/S4, RT-P1/P2/X3 · reference or top tier | Keep [offline references](../research/ray-tracing/VQ-RTL-P2/README.md) independent. Retain ordinary fog if shafts cost contrast. Compare one reconstruction provider per signal only after guides and motion work. Whole-frame temporal reconstruction needs a D3 decision. The [NVIDIA fork](../research/ray-tracing/VQ-RT-P1/README.md) stays stopped pending custom shader support. |

**Exit F.** Retain a trial only if it beats the current control on the target device without losing a flight cue. Otherwise document the counterexample and close it.

### 6.5 Platforms

- **X1.** Windows is the first package. Linux is the development row. Each installed platform needs its own receipt and recovery test. The [earlier Windows demonstration](../research/ray-tracing/VQ-RT-X1/README.md) used an editor.
- **X2.** Keep capable AMD and Intel trials labelled untested until measured. Verify refusal on unsupported devices, Compatibility and Mobile.
- **X3/X4.** DLSS, DLAA, Reflex and Ray Reconstruction are separate choices. Plan the first trial without them. Ray Reconstruction needs noisy radiance and matched guides, with no competing upscaler, MSAA or second denoiser. [MetalFX](apple-metalfx.md) and the [standalone C++ lab](native-shadows/gpu-routing.md#optional-ray-tracing) have independent prerequisites. Their results cannot qualify the in-game renderer.

## 7. Verification

**During development** run the nearest [checked script](../tools/shared.md#one-godot-script) and one matched visual comparison. For admission use `test_rt_capabilities`, `test_rt_admission`, `test_rt_settings`, `test_rt_settings_ui` or `test_rt_flight_session` under [app/tests](../../app/tests/). For ownership use `test_rt_engine_scene`, `test_rt_whole_field` or `test_rt_magnifier_hold`. Use [guarded GPU fixtures](../../research/performance/raytracing/README.md#guarded-runner) for device claims. A missing device is inconclusive.

**For a visual decision** compare at normal size before crops. Lock seed, weather, clock, camera, exposure, AA and actual resolution. Separate cold and settled frames. Check the worst moving frame and the first draw after a switch. Save the controller status, effective scene, light IDs, active terms and any rejected materials. Explicit numeric overrides can bypass the named comparison. Disable the tested term once to prove attribution. More samples in the same shader only measure sampling error.

**For a realism claim or promotion** choose views, target and control masks, independent reference and tolerances before reviewing candidates. Require exact deterministic repeats or use the median change over at least three paired seeds. Require a gain beyond both repeat variation and the shift from doubling reference samples. Control regions must stay within tolerance. Keep display comparisons separate from linear light error. Randomize matched clip labels for pilot review and record which cues improved or regressed.

**For research comparisons** record the [named configuration](../../research/performance/raytracing/realism/README.md#flight-comparisons), debug flags, reach, sample counts, lit instances and material hits. Check the surface table enabled and disabled. [Live V2](../../research/performance/raytracing/realism/v2_live_probe.gd) reads final status. Use per-draw evidence to diagnose transitions.

**Moving flight timing for C.2.** Use the [14 s approach](../../research/performance/raytracing/realism/README.md#moving-club-gpu-timing) to diagnose individual draws. Use the [60 s native circuit](../../research/performance/raytracing/realism/README.md#sustained-native-circuit) to compare 3,601 tagged root viewport intervals at 60 FPS or 7,201 at 120 FPS (`--cap 120`). Keep both arms at the same cap, with no image readbacks or per-draw ownership reads. Reject different accepted inputs, states, poses or timestamps out of order. Use `--repeat-off` to measure paired variation between two identical Off flights before attributing a cost to tracing. Use `--alternating --clock-offset-minutes <offset>` for the six flights, with `--power-context` when collecting the extended driver log. Reject paused or incomplete runs. Time live process intervals separately. Use `--sync-control` to check an Off repeat with only VSync changed. Require displayed intervals and dropped frames for the game's swap chain. The [desktop marker](../../research/performance/raytracing/realism/README.md#windows-desktop-observation) is a separate composition check. Process intervals and DxgKrnl Present events alone cannot prove display cadence. Measure peak allocations and CPU waits independently. Night needs a separate light and ownership check when the sun is suspended. Keep the [frozen research reader](../../research/performance/raytracing/realism/viewport_cost.py) for its lit, textured 100 m configuration.

**For a preset decision** reuse the [paired GPU protocol](../../research/performance/raytracing/realism/README.md#paired-gpu-cost) on an idle admitted host. Run three alternating pairs with at least 10 s warm-up and 60 s on the same complete tape per arm. Every paired p95 must meet budget. A short tape or missing peak memory or presentation evidence leaves the result inconclusive. Exclude image readbacks and validation from timing. A shared host cannot resolve claims below 0.2 ms.

Measure CPU, waits, stalls, backend and pacing separately in [live flight](../../research/performance/raytracing/realism/README.md#live-flight). For the standalone recorder set `OPENRC_RT_FLIGHT_HOST=1` in both arms and verify the [cache gate](../research/ray-tracing/VQ-RTL-E1/README.md#native-chase-at-noon-and-night) at both endpoints.

**For product promotion only — VQ-RT-S6.** Repeat on the actual package with no overrides. Use the [baseline protocol](global-performance-visual-quality.md#baseline-protocol), eleven alternating process pairs, the [performance tour](../../tools/godtest/PERFORMANCE_TOUR.md), [exact replay](../FLIGHT-LOGGING.md), first launch and 20 warm Home returns. Cover forced interruption, teardown, negative hosts and recovery. Check changed receivers, validation, package identity and CI. Obtain blind pilot review of tracking, height, landing and night guidance. Publish the supported rows, exclusions and rollback. A new default needs a separate decision.

## 8. Packaging and licences

**VQ-RTL-C1/C3/C4.** Preserve a clean build without vendor downloads. Inventory redistributed code, generated shaders, libraries, versions, hashes, licences and notices per platform. Keep restricted inputs outside Git and developer tools out of packages. Before adding an SDK, have the package owner review its exact terms, attribution, marks, credits, end-user notices, release notification and recreational scope. Keep vendor packages private while rights are unresolved. [Licensing record](../research/ray-tracing/2026-12-13-rtx-sdk-licensing.md) · [Package guide](../../tools/graphics/native/README.md) · [Project policy](../../LICENSING.md)

## 9. Risks and stop rules

On device or publication failure restore the last valid owner, release safely and report the reason. If a level misses budget, remove the most expensive low-value term first. Never lower a saved choice silently or change physics. If two different fixes fail the same gate, record the failing case, keep that capability blocked and advance independent work. Avoid widening the matrix without a new risk.

## 10. Owner decisions

The December 11–12 decisions retain the two engine defaults, experimental A2, trials on capable unlisted cards, Linux development and Windows delivery. The separate On allowance and any mandatory DLSS/Reflex bundle remain undecided. An engine upgrade follows [GDU](godot-4.8-upgrade.md).

Keep these VQ-RTL decision IDs with the [graphics rationale](../decisions/graphics-policy.md#ray-traced-realism-adds-light).

| IDs | Direction |
| --- | --- |
| D1, D2, D6, D8 | Directional sky and lit ground replace overlapping terms. Use calibrated relative units. The sky owner controls atmosphere. LGT-25 superseded the all-day AgX trial. |
| D3, D4 | Limit screen history to indirect light on static receivers. Compare optional providers against an open implementation of each signal. |
| D5, D7 | Use the [cost gates](#5-budgets-and-gates). RT Maximum combines research terms at High sample counts. Scene lights Maximum controls light selection independently. |
| D9, D10 | Start texture trials at 512² and 256², then adjust for visible quality and residency. Use C++ for hot paths and GDScript for orchestration. |

## 11. Deferred work

Keep the [strict geometry checks](../research/ray-tracing/VQ-RTL-V1e/README.md#invalid-geometry) on the guarded research build until ported. For VQ-RT-E2, move validated span and stride checks to the ordinary engine and retire the minimal pipeline only once a query-only TLAS passes the original and invalid-input cases. Verify the fallback on the official engine and report general repairs upstream. Keep skinned BLAS refit conditional on a visible defect and a measured budget.

XR, frame generation and volumetric tracing stay outside this effort. The standalone lab's H01–H10 proposals remain behind its own raster decision. They are independent of Full.

## 12. Mapping to the audited phases

The [unmerged audit](https://github.com/bultodepapas/OpenRCsimulator/blob/78a55683ee61aa0494601773cfaab3bfac2175d6/docs/plans/optional-ray-tracing.md) numbered its work 00–19. Use F0–F6 for foundation, E1–E4 for the engine, S1–S9 for shadows and delivery, N/O/M/R for coverage and X for platforms. VQ-RTL-L1–L5 replace RT-R1/R2/G1. [Original inputs](../research/ray-tracing/2026-12-11-plan-inputs.md) · [Tool survey](../research/ray-tracing/2026-12-13-toolbox-survey.md)
