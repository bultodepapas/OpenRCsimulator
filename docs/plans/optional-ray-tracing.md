# Ray tracing in OpenRC Simulator

**VQ-RT and VQ-RTL share this plan.** The experimental menu already exists. The official engine can trace a vehicle shadow. Full scene lighting needs a different engine. No exported Full build has passed the player checks below.

[Next task](#start-here) · [Implementation](#4-implementation-map) · [Phases and exits](#60-status) · [Cost limits](#5-budgets-and-gates) · [Source and visual audit, 27 December 2026](../research/ray-tracing/2026-12-27-audit.md) · [Evidence by step](../research/README.md#ray-tracing)

## Start here

**Next task — [A.1](#61-foundation), VQ-RT-F3.** In [capabilities.gd](../../app/render/ray_tracing/capabilities.gd) separate hardware evidence from permission to try RT. The only [policy record](../../app/data/gpu/ray_tracing_policy.json) is an extension probe. [The current test](../../app/tests/test_rt_capabilities.gd) rewards a false positive. Change the expectation with the resolver. Then take A.2. The package owner can start [C.1](#63-deliver-the-windows-experiment) independently.

**Estimate — about 60% of the first experimental Full option.** This is an engineering estimate of deliverables, with [the breakdown and exclusions](../research/ray-tracing/2026-12-27-audit.md#completion-estimate). The renderer is ahead of delivery. A player still needs a reproducible build, honest feedback, a visible gain in motion and measured headroom.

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
| [Engine marks](../../app/render/ray_tracing/engine_scene.gd) and [engine patches](../../tools/graphics/raytracing/README.md#patches) | Use raster buffers for rigid surfaces and MultiMesh, including shell silhouettes. Build up to eight surfaces per frame. Skinned and morphing geometry cannot be assumed current. Verify partial batches, off-camera casters, damage and new world generations. |
| [Static selection](../../app/render/ray_tracing/static_casters.gd), [foliage](../../app/render/ray_tracing/foliage_coverage.gd), [motion proxies](../../app/render/ray_tracing/motion_proxies.gd) | Field selection starts at load. Refreshing existing marks does not discover a new field. Some parked objects cast only in RT. People use solid rest poses, trees and hedge use fixed coverage, and flags and windsocks have rigid stand-ins. Distant impostors and ground cover stay out. |
| [Caster colour](../../app/render/ray_tracing/caster_color.gd) and [emission](../../app/render/ray_tracing/emissive_casters.gd) | Regular Full uses an average from the casting surface with most triangles, plus approximate lighting and eligible emission. It cannot reproduce every painted marking or a secondary shadow. Check in-place material changes as well as material replacement. |

### 4.3 Caster ownership and composition

For the integrated sun use the lesser of raster and traced visibility, then apply opacity once. The engine excludes a caster from the sun map only when fully traced. Script ownership changes the instance's casting flag and can affect other lights. Confirm tracing before hiding a projected Sun cue. Restore it on withdrawal. Preserve the Vertical aid and the separate missing-skylight contact patch.

Admission requires native shadows under [Automatic or Native](../../app/render/shadow_settings.gd). Projected, ShadowCore and Off block activation. During a flight, a lost casting sun can suspend the aircraft shadow while lamp or ambient work continues. Check the actual light, especially at twilight or during lightning. The magnifier yields tracing while open. Do not infer ownership from an enabled setting or a nonempty TLAS.

### 4.4 Sampling

[Profiles](../../app/render/ray_tracing/settings.gd) use 4, 8 or 16 solar samples for Low, Medium or High. Full adds 2, 4 or 4 ambient rays out to 1.5, 3 or 5 m and one glossy ray (normally 2.5 m). Vegetation reach is 150, 300 or 300 m. Quad sharing reduces grain. Use a fixed sample pattern without temporal reconstruction. Keep conservative cone bounds and the 0.53° solar diameter. [Sparse early rejection](../research/ray-tracing/VQ-RT-F6/README.md) lost thin penumbrae. A centre miss cannot clear the disc.

### 4.5 Frame order

After the accepted pose, shell and camera updates, the controller samples the scene at `frame_pre_draw`. Publish transforms, light identity, visibility and generation for the same draw. B shades during lighting, A2 after transparency. Verify a late gear movement against the displayed transform. On failure restore raster, stop submissions and retire resources after their last use. The controller still performs main-thread work and synchronous status queries.

### 4.6 Settings, admission and fallback

[Settings → Graphics → Ray tracing (experimental)](../../app/ui/settings_screen.gd) predicts the next flight. [Preferences](../../app/app_state/display_preferences.gd) omit values equal to that engine's defaults. A missing key follows the reader's defaults when moving between engines. Check both explicit and absent keys.

| Route | What it proves |
| --- | --- |
| Menu → Keep → Fly | Saved request, applied preference, [admission](../../app/render/ray_tracing/admission.gd), self-test, crash marker and actual flight. Required for the player verdict. |
| Direct `--rt=settings` | Loads `user://settings.cfg.display` and takes admission and marker handling. Useful for repeatable captures. It skips menu interaction. |
| Direct with no mode | Engine default through admission, without a player marker. |
| `--rt=full` or `--rt=aircraft_shadows` | Developer rendering only. Bypasses admission and recovery. Clear `OPENRC_RT_ARGS` and all individual overrides for player checks. |

[Device admission](../../app/render/ray_tracing/capabilities.gd) checks policy validity, ray query and pipeline support, software exclusions, adapter type, known driver minimums and known memory limits. The current policy accepts discrete adapters. Unknown driver and memory values can pass. Use the main viewport on Forward+.

A pending [self-test](../../app/render/ray_tracing/self_test.gd) may start binding. A failed result or open marker blocks it. The key includes adapter, driver and build. The registry and engine bind functions both run the device check even when a previous pass exists. A failed marker write refuses before controller allocation with `latch_write_failed`. A live lease can produce `crash_latch_open`. A token and loopback lease protect the live owner. Keeping Off clears an abandoned marker and respects a live one. A stranded marker `.lock` directory needs manual removal with every simulator closed.

### 4.7 Engine lane

The [project](../../app/project.godot) sets `rendering/openrc/ray_tracing/scene_queries`. Only a supporting build and device can expose it. The [build wrappers](../../tools/graphics/raytracing/README.md) apply the pinned regular series through 0020, with 0012 retired. Patch 0019 adds native lamp IDs and 0020 adds fireflies. Avoid double registration with the native kernel. Only `RT_REALISM=1` appends the [research series](../../research/performance/raytracing/realism/series). Its surface table has a separate startup switch.

The [export presets](../../app/export_presets.cfg) include the policy file. [Export](../../app/export.sh) uses official inputs and the [release manifest](../../tools/release/manifest.py) rejects custom Windows and Linux release templates. Building a patched editor or placing it beside a pack does not qualify an installed Full option. See C.1.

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
| [A. Player trust](#61-foundation) | Partial | Reliable admission and a clear refusal |
| [B. First flight](#62-compare-aircraft-shadows-and-full-in-flight) | Both paths implemented, pilot review open | Matched daylight circuit with visible benefit |
| [C. Windows experiment](#63-deliver-the-windows-experiment) | Editor demonstrated, package open | An installable, measured NVIDIA option |
| [D. Materials and light](#phase-d--wing-light-and-materials) | Research | A more readable bank and convincing paint |
| [E. Coverage](#phase-e--extend-coverage) | Mixed | Stable field, lamp and vehicle coverage |
| [F. Additional techniques](#phase-f--conditional-work) | Deferred | Promote a measured gain or stop |

For M1a people and M1b vegetation, see [scene limits](#42-scene-contract) and the [Club measurements](../research/ray-tracing/VQ-RT-M1/README.md). E.1 owns remaining coverage.

### 6.1 Foundation

**Phase A — Make the player route trustworthy.** F1 guarded launches, F2 query fixtures and the F3 marker-write refusal are implemented. Settings and ownership already have focused tests. Do not rebuild them.

| Subphase and state | Work | Complete when |
| --- | --- | --- |
| A.1 · F3 · open | Match a tested result to the rendering adapter, OS, normalized driver and relevant render scope. Keep this label independent of admission. | Probe-only, different OS or driver, unknown version and similar model names stay untested. A synthetic exact render record passes. An unlisted capable card can still try the self-test. |
| A.2 · F3 · open | Supply trustworthy dedicated total VRAM and required footprint in MiB from the active device where available. Use native device reporting if needed. Godot allocation totals cannot stand in for capacity. | Test below, exactly at and above both 6,000 MiB and required + 1,024 MiB. Reject known insufficiency. Report unknown separately and never certify headroom from it. |
| A.3 · F3/F4 · partial | Add localized marker-write and bind-failure feedback. Carry observed mode and failure from flight to a readable status. Check Keep, Revert, Restore, failed self-test, stale marker and interrupted start. | Preview, persisted request and final outcome agree or give a clear reason. A blocked flight draws raster, retains the request and recovers through Off without deleting another process's marker. Repeat on a helicopter or MT8. |
| A.4 · F4/E4 · partial | Exercise unsupported renderer, inactive native shadows, Extra shell, saved Maximum and an engine missing its caster API. Inspect the actual controller after binding. | Supported Full reports integrated engine ownership. A downgrade to the script scene, aircraft-only mode or raster is visible. Off starts no controller. |

**Exit A.** All four rows pass on the supported development route. Keep a failed-start case for the packaged repeat. Continue with B.

<a id="62-shadows-on-the-official-engine"></a>

### 6.2 Compare aircraft shadows and Full in flight

**Phase B — Make one flight look better.** Use the official option as the fallback and the regular patched engine as the Full candidate. The [composite](../research/ray-tracing/VQ-RT-S3/README.md), [integrated sun](../research/ray-tracing/VQ-RT-E3/README.md) and [Full profiles](../research/ray-tracing/VQ-RT-S7/README.md) already run in editor builds.

| Subphase and state | Work | Complete when |
| --- | --- | --- |
| B.1 · F0, RTL-V1a–d · partial | Record Club with current natural light, seed `VQ-RTL`, 4× MSAA, native scale and fixed exposure per comparison. Save a normal pilot approach, bank, low pass, flare and roll, plus chase and close-up. Reuse [recorded inputs](../research/ray-tracing/VQ-RTL-V1d/README.md) with the route checks below. | The same accepted poses, camera, time and FOV play on both sides. Official Off vs aircraft, patched Off vs Full and both Off views have route receipts. Reject a deliberately wrong camera or inactive trace. |
| B.2 · S1–S4, RTL-S1 · partial | Fix the largest visible contact or self-shadow defect. Check moving wheel/strut detail, shadow width, fast pass, cut, low sun, overcast, transparent and emissive receivers. | Contact follows height and old pixels clear on the next draw. No doubled cue, unexpected lamp dimming or obvious edge noise. A2 limitations are bounded or it yields to raster. |
| B.3 · F5/F6, E4, S5/S9 · partial | Compare the raster caster list with traced and deliberately excluded surfaces. Check shelter and occupants, off-camera caster, gear, Extra shell, magnifier, partial MultiMesh, break-up and Home. Force one failed build. | The presented frame has the intended owner, or an explained omission and a working fallback. No stale shadow or missing contact during return. A second affected vehicle still works. |
| B.4 · S7/S8, RTL-A0–A2 · open | Compare matched, randomly labelled pilot clips at normal size against the same build Off. If the gain is invisible, isolate sun, ambient and specular contributions. Fix the dominant cue first. Pull D.1 or D.2 forward if lighting or a missing reflection limits readability. | A reviewer can point to an improved flight cue and see a better close view without losing orientation. Check Green briefly for a field-specific regression. A tie leaves the visual goal open. |

**Recorder change for B.1.** The [V1 fixture](../../research/performance/raytracing/realism/v1_flight_probe.gd) tests an explicit Full argument, research flags and lit hits. Preserve those checks for research. Add separate expectations for A2 (active composite), regular Full (integrated scene, live rays and `owns_aircraft` in daylight) and Off (no submissions). Keep pose and camera validation for every route. Use the menu for C.3.

**Exit B.** Retain the smallest visibly better preset. If only Aircraft shadows passes, keep it available and leave Full open. Preserve fallback views and the matched flight for C. Do not spend the first milestone on water or global illumination.

<a id="63-engine-lane-and-integrated-shadows"></a>

### 6.3 Deliver the Windows experiment

**Phase C — Package and measure Full.** C.1 can proceed alongside A and B. Use the regular lane and its [engine caster scene](#42-scene-contract), without the research bundle or a required vendor SDK. [Static decisions](../research/ray-tracing/VQ-RTL-E2a/README.md) and [flag and light selection](../research/ray-tracing/VQ-RTL-E2b/README.md) already have C++ comparisons. The script still manages ordinary flights.

| Subphase and state | Work | Complete when |
| --- | --- | --- |
| C.1 · E1/E2, X1 · open | Build matching Windows editor and `template_release` from the [pin and patch list](../../tools/graphics/raytracing/README.md#build-on-windows). Add an explicit experimental export and manifest path. Keep ordinary template checks strict. Identify engine, patch hashes, pack, native libraries, build identity and notices. | A clean install runs Vulkan High and the production native backend. The receipt identifies the RT variant. Mixed or missing components fail safely. Standard recovery works. Run F2 and synchronization validation on the candidate engine. |
| C.2 · RTL-E1/E2a/E2b, RTL-V2 · partial | Add [moving flight timing](#7-verification) for regular Full. Separate first compile, world marking, warm updates, render waits and presentation. Compile at loading boundaries. Compare noon and night. Profile light selection and synchronous status reads. Move only a measured hot path to C++ with immutable main-thread inputs and one submitter. | Before switching owners compare ordered operations, replacement, world exit and failure against the script control. Recheck B and the [budget](#5-budgets-and-gates) with profiling disabled. If over, reduce one costly background term or tier and repeat. |
| C.3 · F3/F4, X1 · open | In the installed build select High, restart if required, choose Full, Keep, Fly, return Home, select Off and fly again. Repeat with one refused setup and one interrupted start in an isolated profile. | No developer arguments. Evidence shows effective settings, a live engine scene, active rays, aircraft ownership, clean teardown and usable raster recovery. Replaying identical inputs on the same native backend gives identical accepted state. |
| C.4 · S6 experimental checkpoint · open | Review B's daylight sequence and a short dusk/night smoke flight on the package. Check cold entry, warm paired cost, peak memory, stable presentation and a second vehicle. Record supported configurations and known limits. | Pass the [visual and performance checks](#7-verification) on the named target, including the menu route. Label only the tested hardware/build combination. Keep the prior package and Off available for rollback. |

**Exit C.** A player can install, understand, enjoy and disable Full without console flags. The 3060 Ti Linux and 3090 Windows rows remain distinct. Do not infer Windows 3060 Ti performance from Linux. A limited experiment does not authorize a default change or public release.

### 6.4 Later tiers

A research result below means a fixture or a specific build worked. Port only the selected pieces, one at a time, with an Off switch, a matched improvement and a measured cost. Keep the previous flight when a trial loses.

#### Phase D — Wing light and materials

**Goal.** A banking Stik picks up the sky on one side and the field on the other. Keep the pilot's orientation cues. Reuse the [lighting baseline](../LIGHTING.md#natural-light) and the [research controls](../../research/performance/raytracing/realism/README.md).

| Subphase and state | Next change and exit |
| --- | --- |
| D.1 · RTL-A0–A3, S3, M1 · shared changes landed | Hold exposure and weather. Compare current ambient against the [sky/field variants](../research/ray-tracing/VQ-RTL-L1/README.md) on up, down and vertical cards, at noon and low sun. Keep one solar contribution, a readable underside and an unchanged sky. Retain the current day/night curves. Credit shared gains to lighting. |
| D.2 · RT-R0, RTL-H0–H2a, V1e, L1 · research | Publish the final TLAS, primitive spans, material and geometric normal together or roll back together. Start with one opaque reflected surface. Check the [off-camera blocker](../research/ray-tracing/VQ-RTL-L1/README.md), mirrored seam, failed upload and overflow. The reflected direct component falls with the blocker, the visible source stays fixed and a missing span uses the declared fallback. |
| D.3 · RTL-H2b/H3, M1/M2/M4 · research | Start with film, painted markings, metal and canopy on one aircraft. Decode albedo once, use linear masks, tangent normals, roughness and distance mips. Check the developer `--rt_baked` [layer path](../../app/render/ray_tracing/hero_layers.gd), skin swap, unbound map and residency overflow. Require the right marking and a stable highlight at 20/50/100 m. Count actual mapped hits. Extend to grass, soil and glass only for a visible error. |
| D.4 · RTL-H4a/b, L3a · partial field | Compare the nearest terrain and mesh hit. Increase glossy reach from 2.5 m only until useful. Cross the [800 m seam](../research/ray-tracing/VQ-RTL-H4b/README.md) both ways. First draw and settled draws must have valid normals and materials or fade to the environment. No blind terrain rejection, sudden cut or stale tile after teleport. |
| D.5 · RTL-L2/A4/L6a, S1 · research | Replace ambient once with cosine-weighted sky and lit hits. Remove overlapping SSAO on the replaced term. Compare raw and spatially filtered underside and porch, with SSAO toggled. Try [4/3/1](../research/ray-tracing/VQ-RTL-L6a/README.md) against the accepted preset. Keep full-resolution mirror rays. The interleaved trial requires its switch, three diffuse rays, sharing, filtering, frame index zero and 4× MSAA. Remove one condition and verify fallback. Pass if bounce reads in motion without grain, leaks, lost struts or trails and fits the budget. |

**Exit D.** The pilot sees a gain during the bank and the close view holds through a livery change. Required materials survive the saved settings path without a developer layer directory. Reuse C's timing and withdrawal checks on the chosen effects.

#### Phase E — Extend coverage

| Subphase and state | Next change and exit |
| --- | --- |
| E.1 · RT-M1/M2/S9, RTL-H5/S2 · approximate | Prioritize visible gaps in people, hedge, trunks, grass by wheels and wind motion. Compare [alpha cutouts](../research/ray-tracing/VQ-RTL-H5/README.md) with fixed coverage. Use the right mip and threshold. Keep existing approximations where there is no visible gain. Pass when holes, wheel contact and off-screen casters survive a pan without edge pops or distant darkening. |
| E.2 · RT-N1/N2/O1/O2, RTL-N1/N3 · partial | Compare [lamp selection](../../app/render/ray_tracing/light_selection.gd) to active native IDs and receivers at dusk and 21:00. Check housing stops, beam priority, beacon crossings and a strip variant on two aircraft. Separate visible emission, reflected pulse and spill. Pass the [blocked-light fixture](night-flight-lighting.md#discriminating-acceptance-fixtures), with no slot flicker or doubled contact. Respect [Scene lights](local-lights.md#levels-and-budget). |
| E.3 · RTL-M3/L4 · retain planar and probe | [Traced water](../research/ray-tracing/VQ-RTL-L4/README.md) tracked an off-screen aircraft but lost at paired p95. Reopen for a visible lake defect. Compare at the same wave phase from displaced water, cold and warm. Require readable markings, one glint, no black frame or feedback, restored masks on failure and no simultaneous planar draw. |
| E.4 · RT-E4/S5/S7/S8, RTL-V2 · open | Extend selection across field changes, vehicle families, moving gear and camera distance. Check the first newly visible object and a replacement after damage. Add deformation/refit only for an observed silhouette error. Exit with a coverage list and fallback for every omission and unchanged B/C results. |

**Exit E.** Each retained extension earns its cost on its own scene and the combined daylight and night flights. Repeat the chosen 1080p row before the 3090 lake at 1440p.

#### Phase F — Conditional work

| Trigger | Trial and stop rule |
| --- | --- |
| F.1 · RTL-L3b/L6b/N2 · persistent noise | Keep the 0.25 gloss cutoff and exhaustive eligible lights. Test wider lobes or resampling only if the [mottled rim](../research/ray-tracing/VQ-RTL-L3b/README.md) and [red variance](../research/ray-tracing/VQ-RTL-N2/README.md) improve. Reuse history only for indirect light on static receivers. Reject moving hits and reset on disocclusion, cuts, resize, seek and generation changes. |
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

**Moving flight timing for C.2.** The [Club timing reader](../../research/performance/raytracing/realism/viewport_cost.py) requires a frozen scene, 100 m reach and lit, textured hits. Keep those checks for research. Add a separate Off versus regular Full path to the recorder and reader. Verify the actual profile, reach, active terms and owner. Match each GPU timestamp pair to one unique draw and the same tape position, simulation clock, pose and camera in both runs. Reject missing, duplicate or mismatched draws.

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

Home previews, XR, frame generation and volumetric tracing stay outside this effort. The standalone lab's H01–H10 proposals remain behind its own raster decision. They are independent of Full.

## 12. Mapping to the audited phases

The [unmerged audit](https://github.com/bultodepapas/OpenRCsimulator/blob/78a55683ee61aa0494601773cfaab3bfac2175d6/docs/plans/optional-ray-tracing.md) numbered its work 00–19. Use F0–F6 for foundation, E1–E4 for the engine, S1–S9 for shadows and delivery, N/O/M/R for coverage and X for platforms. VQ-RTL-L1–L5 replace RT-R1/R2/G1. [Original inputs](../research/ray-tracing/2026-12-11-plan-inputs.md) · [Tool survey](../research/ray-tracing/2026-12-13-toolbox-survey.md)
