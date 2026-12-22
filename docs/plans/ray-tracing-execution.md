# Ray tracing execution order

**Goal.** From the pilot station the Ugly Stik should look like it belongs in the field. As it banks, the upper wing catches the sky and the underside picks up light from the ground. Its shadow shows its height through flare and touchdown. The aircraft stays legible against grass, trees and sky.

**First delivery.** One repeatable [Club daylight circuit](#4--keep-motion-clean-and-meet-the-flight-budget) at 1920×1080. Compare the current Full High flight with directional light, a lit reflection and a moving contact shadow, one change at a time, at normal viewing size. Water, extra bounces and vendor SDKs do not replace this result.

This page owns the **order and the proof of each row**. [VQ-RT](optional-ray-tracing.md#60-status) owns modes, admission and the status of its steps. [VQ-RTL](ray-traced-realism.md#3-phases-at-a-glance) owns the lighting trials, results and budgets. [Evidence](../research/README.md#ray-tracing)

## Start here

**Next work: [Entry 2](#entry--protect-the-player-route).** Entry 1 is in the code and passes headless tests; its real-device repeat belongs to row 7.2. Every row below without a verdict is open.

1. Take the first open row of the current phase, from Entry through 7. Read its contract and last evidence. Use the owning VQ-RT or VQ-RTL step ID in changes and evidence; row numbers only locate work here.
2. Name one defect, the exact route that shows it and the expected result. Reproduce it with an existing tool and show that a negative control fails. Change one variable per comparison.
3. Meet the row's proof and the [common checks](#common-checks). A changed shared input reopens the rows that depend on it.
4. Write the verdict and its evidence link in the row, and update **Next work**. A phase closes when every row is resolved and its exit is shown.

| Outcome | Next |
| --- | --- |
| Pass | It becomes the control for later rows. |
| Optional experiment rejected | Restore the previous path. Record the failed criterion and what would reopen it. |
| Required result fails | Stay on the row, isolate the cause, repair and repeat. |
| Blocked or inconclusive | Name the missing input and the resumption step. Keep the row open and take the next independent row of this phase. |

**Handoff.** Row and step ID, revision and build, defect and control, the single change, commands, expected and observed results, fallback, verdict and next action. Raw captures stay outside Git.

## Entry · Protect the player route

**Exit.** A player can try RT, understand a refusal and return to raster without losing settings. Keep the official Off default, the patched Full default and Automatic unchanged. [Contract and open gaps](optional-ray-tracing.md#46-settings-admission-and-fallback)

| Row and owner | Work and proof |
| --- | --- |
| Entry 1 · VQ-RT-F3 | **Done in code.** A failed marker write now refuses RT before the tracer exists, keeps the preference and gives a reason, on the menu and `--rt=settings` routes ([code](../../app/render/ray_tracing/flight_session.gd), [test](../../app/tests/test_rt_flight_session.gd)). The player message is still missing; close it with Entry 3. |
| Entry 2 · VQ-RT-F3 | Compare [real device facts](../../app/render/ray_tracing/capabilities.gd) with the [policy](../../app/data/gpu/ray_tracing_policy.json). Reject insufficient VRAM and report unknown without claiming headroom: test unknown, insufficient, exact and sufficient. Require `tested_hardware=false` for a probe-only record, another OS or driver, and an unreadable version. Use a synthetic matching render record as the positive control. Keep admission independent of this label. |
| Entry 3 · VQ-RT-F4 | Compare preview, saved request and flight receipt for: official Full → aircraft shadow; Extra shell → raster; patched Full → engine scene; unsupported renderer; ShadowCore, Projected and Off shadows; saved Maximum → High. Exercise Keep, Revert, Restore, failed self-test, stale marker and recovery through Off. Show the player why a flight refused RT. Repeat one shared case on the helicopter or MT8. |

## 0 · Establish the visual and timing controls

**Exit.** Saved inputs reproduce the defect, identify the rendering path and reject an invalid comparison. Freeze budgets with [F0](optional-ray-tracing.md#61-foundation).

| Row and owner | Work and proof |
| --- | --- |
| 0.1 · VQ-RT-F0 / VQ-RTL-V1a | Pin the [control matrix](ray-traced-realism.md#0a-reconstruct-the-baseline), Club visit seed `VQ-RTL`, 4× MSAA and native scale. Record official Off and A2, patched Off and Full High, and research Full High before changing one term. Run the [route checks](#prove-the-rendering-path) with a deliberately disabled table. |
| 0.2 · VQ-RTL-V1b/V1c | Rebuild the [six Club views](../research/ray-tracing/VQ-RTL-00/README.md#captures-run-24) and the F0 Green controls. Freeze masks for wing faces, tail, gear, shadow, grass, roof and wall, shore and sky. Keep first and settled frames apart. Set noise floors and [independent linear references](../research/ray-tracing/VQ-RTL-P2/README.md). |
| 0.3 · VQ-RTL-V1d | Use the [flight recorder](../research/ray-tracing/VQ-RTL-V1d/README.md). Add the missing pilot circuit, approach, flare and ground roll on one complete tape. Reject any pose, FOV, state, tick or length mismatch. |
| 0.4 · VQ-RTL-V2/E1 | Reproduce the [native CPU overrun and stalls](../research/ray-tracing/VQ-RTL-V2/README.md#native-linux-chase) with the [live host and cache gate](../../research/performance/raytracing/realism/README.md#live-cpu-profile) identical in all arms. Split cold setup, warm updates, render waits and first presentation, at noon and 21:00. Confirm the repair in uninstrumented pairs. Unresolved costs go to 2.2 and 4.3 as failures. |

## 1 · Give the field and aircraft believable daylight

**Exit.** One calibrated lighting control for the circuit. Up, down and vertical surfaces respond correctly and the pilot can still read bank. Credit shared lighting and RT separately.

| Row and owner | Work and proof |
| --- | --- |
| 1.1 · VQ-RTL-A0/A1/A2 | Compare the [sky combinations](../../research/performance/raytracing/realism/README.md#lit-reflections-and-field-lighting) and the player's [Photographic daylight](../VISUAL-QUALITY-PLAN.md#photographic-daylight). Measure cards and the Stik underside against known irradiance at noon, low sun and overcast, and after a paused sky edit. Require one solar contribution, the correct lower hemisphere and an unchanged displayed sky. Resolve the [dark underside](../research/ray-tracing/VQ-RTL-L1/README.md#windows--rtx-3090) before choosing sky ambient. |
| 1.2 · VQ-RTL-M1/M2/M4 | Run [film](../../app/tests/capture_rt_film.gd), [low-sun grass and soil](../../app/tests/capture_rt_canopy.gd) and [field materials](../../app/tests/capture_rt_materials.gd) separately. Track the highlight on banked film at 20, 50 and 100 m. Check grass at grazing sun against dirt, and glass against an opaque wall. Keep the current values where the reference shows no gain. |
| 1.3 · VQ-RTL-A3/S3 | With inputs locked, compare the [colour and atmosphere trials](ray-traced-realism.md#1c-colour-and-atmosphere) through dawn and dusk in both directions. Measure clipping and wing contrast at fixed exposure. Keep the day curve if a candidate loses contrast. A shared change needs its owner's review and an Off comparison. |

## 2 · Keep the right geometry and materials in every frame

**Exit.** Each visible surface gets light from the correct geometry and material through motion, failure and replacement. Prove each fallback with a forced failure first.

| Row and owner | Work and proof |
| --- | --- |
| 2.1 · VQ-RT-F2/E2 / VQ-RTL-H0/H1 | Run [F2](../../research/performance/raytracing/README.md#f2-known-answer-ray-queries) on the installed engine and the strict invalid-input profile on the [guarded research build](../research/ray-tracing/VQ-RTL-V1e/README.md#invalid-geometry) only. Exercise [table overflow](../../research/performance/raytracing/realism/README.md#renderer-owned-surface-table-h0) and [publication](../../research/performance/raytracing/realism/README.md#transactional-publication-and-geometric-normals-h1-h2a): failed upload or build, reorder, world replacement. Check presented hit IDs, generations, rollback and idle retirement under synchronization validation. |
| 2.2 · VQ-RT-F5/E4 / VQ-RTL-E2a/E2b | Compare an independent raster census with the [engine marks](../../app/render/ray_tracing/engine_scene.gd) and real hits: incomplete MultiMesh, Extra shell, P-51 gear, flag in wind, light swap, Home. Run the [native handoff checks](ray-traced-realism.md#2a-preserve-behaviour-during-the-port) one family at a time. Require one owner, same-frame fallback, no stale rows and the CPU allowance before retiring a script path. |
| 2.3 · VQ-RTL-H2a/H2b/H3 | Match winding, normals, UVs, mips and decals at a mirrored seam. Compare the [layer and data-map trials](../../research/performance/raytracing/realism/README.md#hit-data-maps) with the saved player route. Reload a skin, withdraw a layer and exceed residency. Each surface reads its current material or the declared fallback. |
| 2.4 · VQ-RTL-H4a/H4b | Repeat the [800 m crossing](../research/ray-tracing/VQ-RTL-H4b/README.md#moving-across-the-seam) both ways, including the first admission frame. Count misses, missing edges, bound materials and lit pixels separately. Claim lit terrain only for proven spans. |

## 3 · Make the daylight improvement visible

**Exit.** On the same Stik pass, a field reflection moves with bank and the shaded underside responds to its surroundings, both at fixed exposure and in motion. If the effect vanishes from the pilot view, inspect the contributing pixels before spending more rays.

| Row and owner | Work and proof |
| --- | --- |
| 3.1 · VQ-RTL-L1 | Use the [reflection blocker](../research/ray-tracing/VQ-RTL-L1/README.md) with a protected white witness: zero direct response when blocked, half at half opacity, the linear response when clear. Then move the off-camera blocker across a reflected wing detail. The rest of the primary view must not change. |
| 3.2 · VQ-RTL-L2/A4 | Compare lit-only, raw and filtered diffuse on the [field fixture](../../research/performance/raytracing/realism/README.md#field-and-diffuse-fixtures), lawn, Stik underside and porch. Toggle SSAO and forced missing spans separately. Reject double darkening, light leaks and bleed between adjacent emitters. |
| 3.3 · VQ-RTL-L3a | Classify what the fin and raised wing reflect with the [hit masks](../research/ray-tracing/VQ-RTL-L3a/README.md). Sweep reach with everything else fixed. Choose the shortest reach that shows field detail through bank, without an abrupt change as scenery leaves view. Use the MT8 rim as the glossy control. |

## 4 · Keep motion clean and meet the flight budget

**Exit.** The first daylight circuit: more convincing light and contact than Full High from the pilot camera, with no trail, no grain that hides orientation, no added stalls and no budget violation. It becomes the baseline for later work.

| Row and owner | Work and proof |
| --- | --- |
| 4.1 · VQ-RT-S2/S4 / VQ-RTL-S1 | Hold [moving disc shadows](../../research/performance/raytracing/realism/README.md#moving-solar-shadow) to the [visibility and darkness gates](optional-ray-tracing.md#5-budgets-and-gates) at 2, 30 and 100 m, with struts, wheels, a fast pass, flare, low sun, magnifier and shell transition. Check first draw, vacated pixels, contact and ownership through failure. Compare transparent and emissive receivers on A2 and B. |
| 4.2 · VQ-RTL-L6a/V1d | Compare full-resolution spatial filtering and the three-ray rotation on matched motion with the [sequence reader](../../research/performance/raytracing/realism/README.md#sequence-quality). Inspect worst frames, the first draw after a camera cut and the shoreline. Repeat the thin-blocker failure. Reject lost geometry or a persistent ghost. |
| 4.3 · VQ-RTL-V2/D5 | Measure this exact candidate over Off at 1080p on the 3060 Ti against the [RTL budgets](ray-traced-realism.md#12-budgets-and-verification). Cover first use, warm repeats and real presentation. A missing peak-memory figure or an unverified display cadence is inconclusive. If over budget, remove one measured cost and rerun its image controls first. |
| 4.4 · VQ-RTL-V1b/V1d | Review matched pilot and chase clips of takeoff, bank, low pass, flare and landing in Club and Green under the [pilot gate](#common-checks). Run the Extra shell and a second affected family. Ask which clip looks more like an aircraft flying in the field and which cue decided it. A tie proves readability but leaves the realism goal open. Record the settings and effects that contributed. |

## 5 · Extend the accepted flight to difficult scenes

**Exit.** Credible light and usable guidance at low sun and night, and sound water and foliage, without losing the daylight result. Each replacement needs its own benefit and cost comparison.

| Row and owner | Work and proof |
| --- | --- |
| 5.1 · VQ-RTL-H5/S2 | Compare [cutouts and contacts](ray-traced-realism.md#9-phase-5-bounce-light-foliage-and-night) with coverage and native controls: hedge, trunk, gaps, workers and grass at wheel height. Require correct holes and stable grounding on the first draw, with no change to distant trees and no edge pops. |
| 5.2 · VQ-RTL-N1/N3 | Fly a 21:00 beacon crossing both ways and a blue-hour approach. Account for each lamp ID, housing stop and slot. At 11–13 m check brightness continuity and landing-beam priority. Test a strip-equipped variant separately. Measure emission, reflected image and spill independently. Require the [blocked-receiver test](night-flight-lighting.md#discriminating-acceptance-fixtures) on two aircraft. |
| 5.3 · VQ-RTL-M3/L4 | Compare static probe, active planar and traced water at the same wave phase, cold and settled apart. Bank off screen, cross the shore, change provider and force missing data. Require one sun glint, valid markings, no black frames or feedback, and mask recovery. Replace planar only if [paired p95](../../research/performance/raytracing/realism/README.md#active-planar-timestamps) is no worse and the whole flight still passes. |
| 5.4 · VQ-RTL-V2 | Repeat 4.3 and 4.4 with all retained features, including dusk and night. Then test the 3090 at 1080p before the 1440p lake, under its [own limit](ray-traced-realism.md#12-budgets-and-verification). |

## 6 · Decide which experiments earn a place

**Exit.** The smallest set of effects that passes the chosen flight and device. Reopen a branch only for a named defect in the accepted flight with a changed input. A documented decision to keep the existing path closes the branch.

| Row and owner | Question that reopens it | Comparison |
| --- | --- | --- |
| 6.1 · VQ-RTL-L5a/L5b/L7 | Does a missing second bounce explain a measured error under cover or on the runway? | Keep L2 until the [runway disagreement](../research/ray-tracing/VQ-RTL-L5a/README.md#stik-replay) is explained. Require lower independent error through the circuit, no wall leak, no stale cells after teleport and bounded cost. |
| 6.2 · VQ-RTL-L6b/L3b/N2 | Does the trial remove a visible defect of the spatial or exhaustive path? | One signal at a time, against the [current cutoff and filter](ray-traced-realism.md#4a-supply-the-right-data-at-the-right-time). Zero history reuse on newly exposed pixels. Keep exhaustive lights until [variance](../research/ray-tracing/VQ-RTL-N2/README.md) and protected lights pass. |
| 6.3 · VQ-RTL-D7/P2/S4 | Can a higher tier improve a specific failed reference region? | Use [P2 and shaft controls](ray-traced-realism.md#10-phase-6-top-tier) for that signal only, with an independent gain over phase 5 on the real target hardware. |

## 7 · Verify the actual player build

**Exit.** A named package, device, driver and resolution pass the complete route. Only this phase can recommend promotion. Saved preferences and defaults stay unless separately approved.

| Row and owner | Work and proof |
| --- | --- |
| 7.1 · VQ-RTL-D7 / VQ-RT-E1/E2 | Map each retained effect to its source, runtime binding, quality control and disable path. Repeat strict validation, the Off matrix and the phase 4 and 5 comparisons **without developer overrides**. Show material residency, light IDs and effective settings from the menu during flight. |
| 7.2 · VQ-RT-X1 | Verify the Windows export, matching template, [native backend](../../research/native-kernel/README.md#normal-flight-backend-selection), exact replay, licences, Standard recovery launcher and negative hosts. Exercise the [21-cycle lifecycle](../../research/performance/raytracing/realism/README.md#native-lifecycle) and the player route, including a failed marker write and recovery after a controlled interrupted start on an isolated test process. |
| 7.3 · VQ-RT-S6 | Run the [package pairs and verification matrix](optional-ray-tracing.md#7-verification). Repeat pilot review on the exported build. Record independent review, CI, budgets, accepted and refused configurations, rollback and platform gaps. |

## Prove the rendering path

- **Build and startup.** The [realism switch](../../tools/graphics/raytracing/README.md#optional-realism-experiments) adds patches; [the project](../../app/project.godot) sets scene queries; the [surface table](../../research/performance/raytracing/realism/README.md#renderer-owned-surface-table-h0) needs its own startup setting. Verify capability, flags, rays, ownership and lit counts. Disable the table in a control and require fallback.
- **Which comparison ran?** [Named arms](../../research/performance/raytracing/realism/README.md#flight-comparisons) change reach, field, apertures and samples together, and explicit numeric flags bypass them. The [V1 recorder](../../research/performance/raytracing/realism/v1_flight_probe.gd) expects combined flags for Full. A deliberately mismatched arm must fail.
- **Which materials ran?** [Saved Maximum](../research/ray-tracing/VQ-RTL-D7/README.md) can select combined lighting. [Baked layers](../../app/render/ray_tracing/hero_layers.gd) need the developer `--rt_baked` path. Record baked, normal and roughness counts separately; the [native H3 trial](../research/ray-tracing/VQ-RTL-H3/README.md#native-chase-replay) had no mapped roughness on the stock aircraft.
- **Which samples ran?** [Interleaving](../../research/performance/raytracing/realism/l6a-quad-azimuth.patch) needs its switch, three diffuse rays, frame index zero, sharing, filtering and 4× MSAA. Remove one condition and check the ordinary path. [V2 live](../../research/performance/raytracing/realism/v2_live_probe.gd) reads the final state only.

## Common checks

- **Software.** Follow [verification scope](../tools/shared.md#verification-scope) and run the matching `app/tests/test_rt_*.gd` group below through the test pool. Schedule [GPU fixtures](../../research/performance/raytracing/README.md#guarded-runner) separately.
- **Images.** Freeze regions, reference, tolerance and exposure first, under the [quality protocol](ray-traced-realism.md#12-budgets-and-verification). Show linear values, matched full frames, crops, worst moving frames and withdrawal. High sample counts on the same renderer measure sampling error only. Without an independent reference, physical accuracy stays open.
- **Pilot gates (4.4, 5.4, 7.3).** Randomize A/B labels. Record which version the pilot accepts, and why, for bank direction, height, touchdown, tracking against trees and night guidance. A lost cue, trail or flicker fails the candidate.
- **Timing.** Use [paired cost](../../research/performance/raytracing/realism/README.md#paired-gpu-cost) for GPU work and [live flight](../../research/performance/raytracing/realism/README.md#live-flight) for CPU, pacing and simulation ratio. Keep readbacks and validation out of timing runs.

| Affected path | `test_rt_` scripts |
| --- | --- |
| Admission, persistence, activation | `capabilities`, `admission`, `settings`, `settings_ui`, `flight_session` |
| Geometry, ownership, handback | `scene_geometry`, `engine_scene`, `static`, `whole_field`, `magnifier_hold`, `motion_proxies` |
| Daylight, foliage, reflected colour | `daylight`, `foliage_coverage`, `caster_color` |
| Night and emission | `lights`, `light_priority`, `emissive_casters` |
