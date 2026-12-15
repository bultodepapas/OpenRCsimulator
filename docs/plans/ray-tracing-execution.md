# Ray tracing execution plan

**Goal.** From the pilot station, the Ugly Stik should look like it belongs in the field. As it banks, the upper wing should catch the sky and the underside should pick up light from the ground. Its shadow should tell the pilot how high it is through flare and touchdown. Keep the aircraft legible against grass, trees and sky.

**First visual delivery.** One repeatable [Club daylight circuit](#4--keep-motion-clean-and-meet-the-flight-budget) at 1920×1080. Compare the current Full High flight with directional lighting, a lit reflection and a moving contact shadow, one change at a time. Show the improvement at normal viewing size. Water, extra bounces and vendor SDKs cannot substitute for this result.

[Roadmap](../../ROADMAP.md#graphics-landscape-and-readability) · [VQ-RT implementation status](optional-ray-tracing.md#60-status) · [VQ-RTL research results](ray-traced-realism.md#3-phases-at-a-glance) · [Evidence by step](../research/README.md#ray-tracing)

## Start here

**Next work · [Entry 1](#entry--protect-the-player-route) · open at `c110d77e1`.** The [flight session](../../app/render/ray_tracing/flight_session.gd) continues into controller configuration after a failed marker write. Reproduce this on the player path before editing it. Earlier experiments provide controls for later rows. A row without a linked verdict is open.

1. Take the first unresolved row in the current phase. Start at Entry, then follow 0 through 7. Read its linked contract and last evidence. Use the owning VQ-RT or VQ-RTL ID in changes, tests and evidence. Keep the [existing repair numbering](../TRACKS.md#step-id-namespaces). Row numbers only locate work here. Preserve [repository rules](../../AGENTS.md) and scoped instructions.
2. Name one defect, the exact route that exhibits it and the expected result. Reproduce with the existing tool. If a measurement is missing, add the smallest observation and show that a negative control fails. Keep the same inputs during the repair. Change one independent variable per comparison.
3. Verify the row's exit and the [common checks](#common-checks). Reuse evidence only when the relevant inputs, implementation and scope still match. A changed shared input reopens affected rows. Keep separate commits or reviewable diffs for separate repairs.
4. Keep one current verdict and evidence link in the row here. Update **Next work** above with the next row and any unresolved blockers. Continue immediately within the assigned scope. Close a phase only after resolving every row and demonstrating its stated outcome. Require independent review of the integrated candidate for consequential changes.

| Outcome | What the next agent does |
| --- | --- |
| Pass | Carry the verified result forward as the control. |
| Reject an optional experiment | Restore and verify the previous path. Record the failed criterion and what new evidence would justify reopening it. Continue with that fallback. |
| Required result fails | Stay on the row. Isolate the cause, repair it and repeat the failed check and affected controls. A phase cannot close by rejecting its required outcome. |
| Blocked or inconclusive | Name the missing input, host, decision or instrument and the exact resumption step. Keep the row open. Finish independent checks and take the next independent row in this phase. If all remaining rows need the same external input, prepare controls for the next phase only. Keep the earliest blocked row and any test request ID in the handoff. Resume it when the input arrives. |

**Handoff.** Record the row and owning ID, revision and build, defect and control, single change, commands, expected and observed results, fallback, verdict and next action. Store dated results [with the relevant evidence](../DOCUMENTATION.md#evidence-and-link-checks). Keep raw captures and temporary logs outside Git. A handoff without the outcome and reproducer leaves the row open.

## Entry · Protect the player route

**Exit.** A player can try RT, understand a refusal and return to raster without losing settings. Use [F3/F4 admission](optional-ray-tracing.md#46-settings-admission-and-fallback) and isolated test profiles. Keep the official Off default, the scene-query Full default and Automatic behaviour.

| Row and owner | Work and proof required |
| --- | --- |
| Entry 1 · VQ-RT-F3 | Extend [flight session tests](../../app/tests/test_rt_flight_session.gd). Make only the [marker write](../../app/render/ray_tracing/admission.gd) fail after an otherwise admissible request. Prove the failure is reached on both menu and direct `--rt=settings`. Require a specific refusal reason, effective Off, unchanged preference, no self-test or trace started, no retained controller or claim. Restore writes and demonstrate normal activation and clean retirement. |
| Entry 2 · VQ-RT-F3 | Compare [real device facts](../../app/render/ray_tracing/capabilities.gd) with [policy](../../app/data/gpu/ray_tracing_policy.json) and [synthetic tests](../../app/tests/test_rt_capabilities.gd). Test unknown, insufficient, exact threshold and sufficient VRAM. Reject insufficient memory and report unknowns without claiming headroom. Require `tested_hardware=false` for a probe-only record, mismatched OS or driver and unreadable version. Prove these negatives fail where applicable before the fix. Use a synthetic matching render record as positive control. Keep admission independent of this label. |
| Entry 3 · VQ-RT-F4 | Run [admission](../../app/tests/test_rt_admission.gd), [resolver](../../app/tests/test_rt_settings.gd) and [Settings UI](../../app/tests/test_rt_settings_ui.gd) checks. Compare preview, saved request and actual flight receipt for official Full → aircraft shadow, Extra shell → raster, patched Full → engine scene, unsupported renderer and saved Maximum → High. Exercise Keep, Revert, Restore, failed self-test, stale marker and recovery via Off. Repeat one shared case on the helicopter or MT8. |

## 0 · Establish the visual and timing controls

**Exit.** The saved inputs reproduce the defect, distinguish the selected rendering path and reject an invalid comparison. Freeze proposed budgets with the [F0 baseline](optional-ray-tracing.md#61-foundation). Keep failures visible in the baseline.

| Row and owner | Work and proof required |
| --- | --- |
| 0.1 · VQ-RT-F0 / VQ-RTL-V1a | Pin the [control matrix](ray-traced-realism.md#0a-reconstruct-the-baseline), Club visit seed `VQ-RTL`, 4× MSAA and native scale. Record official Off/A2, patched Off/Full High and research Full High before changing one term. Match assets, pose, weather, exposure, camera, accepted ticks and backend. Verify inactive counters, pixels and cost separately. Exercise the [route checks](#prove-the-rendering-path) including a deliberately disabled table. |
| 0.2 · VQ-RTL-V1b/V1c | Rebuild the [six Club views](../research/ray-tracing/VQ-RTL-00/README.md#captures-run-24) and F0 Green controls. Freeze masks for wing faces, tail, gear, shadow, adjacent grass, roof and open wall, shore and sky. Keep first and settled frames separately. Establish noise floors and [independent linear references](../research/ray-tracing/VQ-RTL-P2/README.md) for the terms under test. A mismatched photograph or pose remains review-only. |
| 0.3 · VQ-RTL-V1d | Use [the flight recorder](../research/ray-tracing/VQ-RTL-V1d/README.md) for the runway roll, bank, low pass and camera cut. Add the missing pilot circuit, approach, flare and ground roll on a complete matching tape. Reject any pose, FOV, state, tick or length mismatch. Keep the first moving draw separate from held draws. Check the [replay contract](../FLIGHT-LOGGING.md) independently. |
| 0.4 · VQ-RTL-V2/E1 | Reproduce the [native CPU overrun and stalls](../research/ray-tracing/VQ-RTL-V2/README.md#native-linux-chase) with the [live host and cache gate](../../research/performance/raytracing/realism/README.md#live-cpu-profile) identical in all arms. Split cold setup, warm updates, render waits and first presentation. Profile noon and 21:00 separately. Identify the work to reduce with a controlled removal or trace. Verify the change in uninstrumented pairs. Carry unresolved costs as failures into 2.2 and 4.3. |

## 1 · Give the field and aircraft believable daylight

**Exit.** Select a calibrated lighting control for the circuit. Demonstrate the response of up, down and vertical surfaces and preserve the pilot's ability to read bank angle. Attribute changes to shared lighting or RT separately.

| Row and owner | Work and proof required |
| --- | --- |
| 1.1 · VQ-RTL-A0/A1/A2 | Use [the four sky combinations](../../research/performance/raytracing/realism/README.md#lit-reflections-and-field-lighting) in [atmosphere](../../app/render/atmosphere.gd) and [sky](../../app/render/sky.gdshader). Measure the cards and Stik underside against known irradiance at noon, low sun and overcast. Recheck a paused sky edit. Require one solar contribution, the correct lower hemisphere and unchanged displayed sky for an environment-only edit. Resolve the [dark underside](../research/ray-tracing/VQ-RTL-L1/README.md#windows--rtx-3090) before choosing sky ambient. |
| 1.2 · VQ-RTL-M1/M2/M4 | Run [film](../../app/tests/capture_rt_film.gd), [low-sun grass and soil](../../app/tests/capture_rt_canopy.gd) and [field materials](../../app/tests/capture_rt_materials.gd) comparisons separately. Track highlight width and position on banked film at 20/50/100 m. Check grass at grazing sun against dirt, glass against an opaque wall and shadowed against open lawn. Preserve markings, horizon and blade detail. Keep existing material values where the reference cannot distinguish a gain. |
| 1.3 · VQ-RTL-A3/S3 | Lock the chosen inputs. Compare the [colour and atmosphere trials](ray-traced-realism.md#1c-colour-and-atmosphere) separately through dawn and dusk in both directions. Measure clipping and local wing/background contrast at fixed exposure. Retain day ACES if a candidate loses contrast. A shared sky or tone change must pass its owner's review and Off comparisons before adoption. |

## 2 · Keep the right geometry and materials in every frame

**Exit.** A visible surface receives light from the correct geometry and material through motion, failure and replacement. Prove each fallback with a forced failure before using that data in phase 3.

| Row and owner | Work and proof required |
| --- | --- |
| 2.1 · VQ-RT-F2/E2 / VQ-RTL-H0/H1 | Run [F2](../../research/performance/raytracing/README.md#f2-known-answer-ray-queries) for the installed engine. Run the strict invalid-input profile only on the [guarded research build](../research/ray-tracing/VQ-RTL-V1e/README.md#invalid-geometry). Exercise [H0 overflow](../../research/performance/raytracing/realism/README.md#renderer-owned-surface-table-h0) and [H1 publication](../../research/performance/raytracing/realism/README.md#transactional-publication-and-geometric-normals-h1-h2a). Inject upload/build failure, reorder and world replacement. Check presented hit IDs and table generations, full rollback, recovery and idle retirement under synchronization validation. |
| 2.2 · VQ-RT-F5/E4 / VQ-RTL-E2a/E2b | Compare the independent raster census with [engine marks](../../app/render/ray_tracing/engine_scene.gd) and actual hits. Exercise an incomplete MultiMesh, Extra shell, P-51 gear, flag in wind, light swap and Home. Run the [native handoff checks](ray-traced-realism.md#2a-preserve-behaviour-during-the-port) one family at a time. Require one owner, same-frame fallback, no stale rows and the CPU allowance before retiring a script path. |
| 2.3 · VQ-RTL-H2a/H2b/H3 | Match winding, normals, UVs, mips and decals at a mirrored seam. Compare [H3 layer and data-map trials](../../research/performance/raytracing/realism/README.md#hit-data-maps) to the actual saved route. Reload a skin, withdraw a layer and exceed residency. Each surface must read its current material or the declared fallback. Verify release on replacement. |
| 2.4 · VQ-RTL-H4a/H4b | Repeat the [800 m crossing](../research/ray-tracing/VQ-RTL-H4b/README.md#moving-across-the-seam) forward and back, including the first admission frame. Count misses, missing edges, bound materials and lit pixels separately. The earlier zero misses still left 32,768 hits without edges. Verify visible continuity and the packed fallback under the memory cap. Claim lit terrain only for proven spans. |

## 3 · Make the daylight improvement visible

**Exit.** On the same Stik pass, show a field reflection that moves with bank and a shaded underside that responds to its surroundings. Demonstrate both at fixed exposure and keep them visible in motion. If the effect vanishes from the pilot view, inspect the contributing pixels before spending more rays.

| Row and owner | Work and proof required |
| --- | --- |
| 3.1 · VQ-RTL-L1 | Use the [reflection blocker](../research/ray-tracing/VQ-RTL-L1/README.md) with a protected white witness. Require zero direct response when blocked, half at half opacity, and the expected unblocked linear response. Then move the off-camera blocker across a reflected wing detail. Keep the primary view unchanged outside the affected reflection. |
| 3.2 · VQ-RTL-L2/A4 | Compare lit-only, raw diffuse replacement and filtered diffuse on the [field fixture](../../research/performance/raytracing/realism/README.md#field-and-diffuse-fixtures), open lawn, Stik underside and porch. Match card energy, preserve the open wall and distinguish grass from roof shade. Toggle SSAO and forced missing spans separately. Reject double darkening, light leaks and bleed between adjacent emitters. |
| 3.3 · VQ-RTL-L3a | Classify what the fin and raised wing reflect with the [hit masks](../research/ray-tracing/VQ-RTL-L3a/README.md). Sweep reach with the same receiver, sky, surface response and samples. Require visible field detail through bank, no abrupt change as scenery leaves view and a valid environment on misses. Select the shortest reach that passes. Compare the MT8 rim as a glossy control. |

## 4 · Keep motion clean and meet the flight budget

**Exit.** Deliver the first daylight circuit. Show more convincing lighting and contact than Full High from the pilot camera, without a trail, grain that obscures orientation, added stalls or a budget violation. Keep this result as the baseline for subsequent work.

| Row and owner | Work and proof required |
| --- | --- |
| 4.1 · VQ-RT-S2/S4 / VQ-RTL-S1 | Compare [moving disc shadows](../../research/performance/raytracing/realism/README.md#moving-solar-shadow) to the [visibility and darkness gates](optional-ray-tracing.md#5-budgets-and-gates) at 2/30/100 m. Repeat with struts, wheels, a fast pass, landing flare, low sun, magnifier and shell transition. Check first draw, vacated pixels, contact and ownership through failure. Compare transparent and emissive receivers separately on A2 and B. A clear centre ray cannot discard a partial penumbra. |
| 4.2 · VQ-RTL-L6a/V1d | Compare full-resolution spatial filtering and the three-ray rotation on matched motion. Run the [sequence reader](../../research/performance/raytracing/realism/README.md#sequence-quality), inspect worst frames, the first camera-cut draw and the shoreline separately. Repeat the thin-blocker failure. Reject any lost geometry or persistent ghost. Preserve inline mirrors and history-free moving shadows. |
| 4.3 · VQ-RTL-V2/D5 | Measure this exact candidate over Off at 1080p on the 3060 Ti. Verify every paired GPU p95 ≤2.5 ms, added peak VRAM ≤256 MiB, main thread increase ≤0.25 ms/frame and [live pacing limits](ray-traced-realism.md#12-budgets-and-verification). Check first use, warm repeats and actual presentation. Treat a missing peak-memory measurement or an unverified display cadence as inconclusive. Resolve the prior stall and CPU failures. If over budget, remove one measured cost and rerun its image controls before retiming. |
| 4.4 · VQ-RTL-V1b/V1d | Review matched pilot and chase clips of takeoff, bank, low pass, flare and landing in Club and Green. Require the [image and pilot checks](#common-checks) on the daylight target. Run the Extra shell and a second affected family on shared paths. Ask which clip looks more like an aircraft flying in the field and which cue led to that choice. A tie can establish readability but leaves the realism goal open. Record the retained settings and exactly which effects contributed. Carry that build and those views into phase 5. |

## 5 · Extend the accepted flight to difficult scenes

**Exit.** Demonstrate credible light and usable guidance at low sun and night. Check water and foliage without losing the daylight result. Each optional replacement needs its own benefit and cost comparison. Retain the validated fallback whenever a replacement loses.

| Row and owner | Work and proof required |
| --- | --- |
| 5.1 · VQ-RTL-H5/S2 | Compare [cutouts and contacts](ray-traced-realism.md#9-phase-5-bounce-light-foliage-and-night) against coverage and native controls. Pan past a moving hedge, trunk, gaps, workers and grass at wheel height. Require correct holes and stable grounding on first draw, no distant tree changes from short contacts and no new silhouette loss or edge pops. |
| 5.2 · VQ-RTL-N1/N3 | Fly a 21:00 beacon crossing in both directions and an approach at blue hour. Account for each selected and sampled lamp ID, housing stop and slot. At 11–13 m check brightness continuity and landing-beam priority. Use a strip-equipped variant separately. Measure emission, reflected image and receiver spill independently. Require the [blocked-receiver test](night-flight-lighting.md#discriminating-acceptance-fixtures) on two aircraft and preserve runway and orientation cues. |
| 5.3 · VQ-RTL-M3/L4 | Compare static probe, active planar and traced water at the same wave phase. Separate cold and settled frames. Bank off screen, cross the shore, change provider and force missing data. Require one sun glint, valid markings in traced reflections, no black frames or feedback, and correct mask recovery. Replace planar only if [paired p95 against active planar](../../research/performance/raytracing/realism/README.md#active-planar-timestamps) is no worse and the whole flight still passes. |
| 5.4 · VQ-RTL-V2 | Repeat 4.3 and 4.4 with the retained features together, including dusk and night. Then test the 3090 at 1080p before the 1440p lake. Apply its [separate limit](ray-traced-realism.md#12-budgets-and-verification). A failed higher resolution stays outside the recommended configurations. |

## 6 · Decide which experiments earn a place

**Exit.** Produce the smallest set of effects that passes the selected flight and device target. For each optional branch below, use its existing disposition unless a specific unresolved defect in the accepted flight and a changed input justify a new comparison. A documented decision to retain the existing path closes that optional branch. Skip new implementation when none qualifies.

| Row and owner | Reopen only for this question | Required comparison |
| --- | --- | --- |
| 6.1 · VQ-RTL-L5a/L5b/L7 | Does a missing second bounce explain a measured error under cover or on the runway? | Keep L2 until the [runway disagreement](../research/ray-tracing/VQ-RTL-L5a/README.md#stik-replay) is explained. Require lower independent error through the circuit, no wall leak, no stale cells after teleport and bounded cost. |
| 6.2 · VQ-RTL-L6b/L3b/N2 | Does the trial remove a visible defect left by the spatial or exhaustive path? | Test one signal. Retain [0.25 gloss cutoff and spatial filtering](ray-traced-realism.md#4a-supply-the-right-data-at-the-right-time) until thin detail and the bronze rim survive motion. Require zero history reuse on newly exposed pixels. Retain exhaustive lights until [variance](../research/ray-tracing/VQ-RTL-N2/README.md) and protected lights pass. |
| 6.3 · VQ-RTL-D7/P2/S4 | Can a higher tier improve a specific failed reference region? | Use [P2 and shaft controls](ray-traced-realism.md#10-phase-6-top-tier) only for the relevant signal. Require an independent gain over phase 5 and actual target hardware for any higher-tier claim. Keep Maximum experimental and the stopped NVIDIA fork closed under its [reopening rule](optional-ray-tracing.md#10-owner-decisions). |

## 7 · Verify the actual player build

**Exit.** A named package, device, driver and resolution pass the complete route. This is the only phase that can recommend promotion. Preserve saved preferences and defaults unless separately approved.

| Row and owner | Work and proof required |
| --- | --- |
| 7.1 · VQ-RTL-D7 / VQ-RT-E1/E2 | Map each retained effect to its source, runtime binding, quality control and disable path. Integrate only verified dependencies into a candidate build. Repeat strict validation where supported, the Off matrix and phase 4/5 comparisons **without developer overrides**. Show actual material residency, light IDs and effective settings from the menu during flight. A missing feature returns to its owning row. |
| 7.2 · VQ-RT-X1 | Verify the Windows export, matching template, [native backend](../../research/native-kernel/README.md#normal-flight-backend-selection), exact replay, licences, Standard recovery launcher and negative hosts. Exercise the [21-cycle lifecycle](../../research/performance/raytracing/realism/README.md#native-lifecycle) and the player route separately. Require clean retirement, no pending builds, no leaked ownership and recovery after a controlled interrupted start on an isolated authorized test process. |
| 7.3 · VQ-RT-S6 | Run [eleven alternating package pairs and the verification matrix](optional-ray-tracing.md#7-verification). Repeat pilot review on the exported configuration. Record independent review, required CI, measured budgets, accepted and refused configurations, rollback and remaining platform gaps. Hold promotion for missing evidence. |

## Prove the rendering path

- **Build and startup.** The [build switch](../../tools/graphics/raytracing/README.md#optional-realism-experiments) adds patches. [The project](../../app/project.godot) sets scene queries. The [surface table](../../research/performance/raytracing/realism/README.md#renderer-owned-surface-table-h0) also needs its own startup setting in the isolated project. Verify capability, actual flags, rays, ownership and lit counts. Disable the table in a control and require fallback.
- **Which comparison ran?** [Named arms](../../research/performance/raytracing/realism/README.md#flight-comparisons) can change reach, field membership, apertures and samples together. Explicit numeric flags bypass expansion. The [V1 recorder](../../research/performance/raytracing/realism/v1_flight_probe.gd) expects combined flags for Full. Use the matching fixture for a single term. Keep the combined assertion intact. Confirm a deliberately mismatched arm fails the check.
- **Which materials ran?** [Saved Maximum](../research/ray-tracing/VQ-RTL-D7/README.md) can select combined lighting. [Baked layers](../../app/render/ray_tracing/hero_layers.gd) currently require the developer `--rt_baked` path. Record baked, normal and roughness counts separately. The [native H3 trial](../research/ray-tracing/VQ-RTL-H3/README.md#native-chase-replay) had no mapped roughness on the stock aircraft.
- **Which samples ran?** [Interleaving](../../research/performance/raytracing/realism/l6a-quad-azimuth.patch) requires the switch, three diffuse rays, frame index zero, sharing, filtering and 4× MSAA. Remove one condition and check the ordinary path. [V2 live](../../research/performance/raytracing/realism/v2_live_probe.gd) reads the final state. Use separate instrumented draws to verify transitions during flight.

## Common checks

- **Software.** Follow [verification scope](../tools/shared.md#verification-scope). Use the test pool for eligible scripts. The [unit roster](../../tools/ci/phase_roster.py) discovers `app/tests/test_rt_*.gd` through `test_*.gd`. Run the relevant groups below and check completion markers and failure counts. [Offline tests](../../research/performance/raytracing/realism/README.md#analytic-controls) validate measurement tools. Schedule [GPU fixtures](../../research/performance/raytracing/README.md#guarded-runner) separately.
- **Image changes.** Before looking at results, freeze target and protected regions, reference, tolerance and exposure under the [quality protocol](ray-traced-realism.md#12-budgets-and-verification). Require target improvement beyond repeatability and reference uncertainty with protected regions inside tolerance. Show linear values, matched full frames, crops, worst moving frames and withdrawal. Same-renderer high sample counts measure sampling error only. Where no independent reference exists, mark physical accuracy open.
- **Pilot gates.** At 4.4, 5.4 and 7.3 randomize A/B labels. Record which version the pilot accepts and why for bank direction, height, touchdown, tracking against trees and night guidance where applicable. Inspect full-size clips before crops. A lost cue, trail or flicker fails the candidate. Keep human review pending until supplied.
- **Timing changes.** Use [paired cost](../../research/performance/raytracing/realism/README.md#paired-gpu-cost) for GPU work and [live flight](../../research/performance/raytracing/realism/README.md#live-flight) for CPU, pacing and simulation ratio. Record drawable, internal and output pixels, actual backend and presentation separately. Keep readbacks and validation outside timing. Preserve the [render clock and simulation boundary](../../app/render/AGENTS.md).

| Affected path | Unit scripts in [app/tests](../../app/tests/) with prefix `test_rt_` and suffix `.gd` |
| --- | --- |
| Admission, persistence and activation | `capabilities`, `admission`, `settings`, `settings_ui`, `flight_session` |
| Geometry, ownership and handback | `scene_geometry`, `engine_scene`, `static`, `whole_field`, `magnifier_hold`, `motion_proxies` |
| Daylight, foliage and reflected colour | `daylight`, `foliage_coverage`, `caster_color` |
| Night and emission | `lights`, `light_priority`, `emissive_casters` |
