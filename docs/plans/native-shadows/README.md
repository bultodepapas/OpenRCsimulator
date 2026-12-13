# Native C++ shadows for OpenRC Simulator

**VQ-04b-S00–S12 · Implementation in progress · Updated 13 December 2026 UTC**

The rendering team owns this proposal alongside platform, vehicle presentation, field, lighting, graphics settings and performance. The [roadmap](../../../ROADMAP.md) sets priority. The [current guide](../shadows.md) describes the shipping controls. The [standalone lab](../../../native/README.md) runs separately from the flight package. Existing settings and defaults remain in force.

**Start with [the main flight comparison](#integration-with-the-current-simulator) and [the first lab slice](first-slice.md).** The C++ lab provides a reproducible CPU scene, reader, Vulkan window and [Metal offscreen comparison](../../../native/README.md#metal-on-apple-silicon). Live input, visible Metal presentation and product migration have separate gates. The [current boundary](#what-main-already-provides) identifies reusable implementations and what to measure again.

The [30 work-package rows](work-packages.md) cover a complete raster renderer. The [ten RT subphases](ray-tracing.md#implementation-subphases) share scene preparation, lighting and QA with that work. Standalone RT is Off by default and cannot delay a qualified raster release. Start with the provider inventory and procedural C++ proof. Use the existing engine experiments as comparison cases.

The [six mathematical phases](math-gates.md) refine the existing packets. Test coverage before tuning bias. Keep direction-dependent lighting and shutter timing available for optional soft modes. Run [Q38–Q39](qualification.md#integration-cases-for-the-current-source) where applicable and the [17 analytical cases](../../research/native-shadows-2026-12-11/math-review.md) before using a device trend to promote a quality profile.

## Choosing the next quality experiment

Use [the quality ladder](quality-ladder.md) to compare short reach with fine contact, a stable pilot view, balanced flight, Ultra and a separate Super replay reference. The [production survey and test results](../../research/native-shadows-2026-12-11/production-techniques.md) include eight game examples, source and script links, failure reports and the new [main evidence](ray-tracing.md#match-the-current-realism-experiment). Keep square maps as the reference. The equal-byte rectangular trial helps one strip but misses more transverse and diagonal geometry at 5°.

## Start with the Stik

Read [the first-flight checklist](stik.md) and [the landing review](../../research/native-shadows-2026-12-11/landing-review.md). Freeze the full-detail manifest, prove a procedural presented frame, then qualify the real gear flex. A landing can stay on raster indefinitely. Do not fund dynamic RT to close a raster task.

## Review decision

**Proceed with the standalone lab proof. Keep live integration and release open.** The [independent challenge and verified corrections](../../research/native-shadows-2026-12-11/good-enemy.md) cover nine findings. Assign [1a.1–1a.3](implementation.md#admission-of-a-live-producer) separately from ONE, prove the [actor survives world fade](math.md#preserve-the-actor-through-world-fade), and test the [weakest target](gpu-routing.md#raster-first-on-weak-devices) immediately after the Stik split. A queued render and an observed display have [different evidence requirements](qualification.md#contact-and-display-acceptance).

## What main already provides

This plan incorporates the full proposal and experiments from [`plan/native-cpp-shadows-2026-12-11` at `3d94371b6`](https://github.com/bultodepapas/OpenRCsimulator/tree/3d94371b6c090b16c80956bc94edd36145656173/docs/plans/native-shadows). The branch last incorporated `main` at `53a607fad`. The comparison below includes subsequent work through `2f65960d1`. Preserve the revision printed on each research result. Refresh the affected rows on a newer build before using them for acceptance.

| Path | Reuse in the comparison | Missing proof |
| --- | --- | --- |
| [Current Native, Auto, Projected and Off](../shadows.md#current-player-controls) | Use [the resolver](../../../app/render/shadow_settings.gd), registered light receipts and [ownership tests](../../../app/tests/test_shadow_ownership.gd) to record the actual map, cue, field and cloud paths. Include unsupported Native, low sun and the magnifier. | The engine owns the directional atlas. A submitted allocation alone proves neither pixels nor memory consumption. |
| [Cooked casters](../../../tools/shadows/README.md#offline-vehicle-caster-cook) and [native part helpers](../../../app/tests/test_native_shadow_parts.gd) | With Projected and a visible Sun cue, force `OPENRC_AIRCRAFT_SHADOW_PROXY=full`, then repeat with `cooked` and the default separately. Check a matching and a mismatched rigid part on Jensen Ugly Stik and ION R5. Record per-part selection and triangle counts. | This switch selects projector geometry only. It leaves the engine directional atlas unchanged. In Native or near the camera under Auto the cue can be absent. |
| [Experimental engine RT](ray-tracing.md#match-the-current-realism-experiment) | Separate official composite, scene-query aircraft and Full, and opt-in realism patches. Compare saved requests with actual executed effects and fallback reasons under [Q30](gpu-routing.md#persistence-and-evidence). | No automatic transfer of engine RT, profile defaults, performance results or eligibility to the standalone host. |
| [Field](work-packages.md#new-presentation-and-scenery-dependencies), [runway lights](lighting.md#club-runway-lights) and [Home](work-packages.md#loading-and-preview-ownership) | Pin Club visit, population, parked detail, emitter roles and displayed paint. Repeat the same selection, lighting and damage transitions across arms. | These are presentation inputs. A parked preview, scene inventory or illuminated lens cannot establish a live caster or a granted shadow. |
| [Standalone CPU experiments](../../../research/native-shadows/README.md) | Preserve the eleven executables, filter ordering script, mutations and M01–M17 vectors as independent controls. | Run M01–M17 on other targets and complete 1.1–1.3 and [1a](implementation.md#admission-of-a-live-producer). No independent flight renderer is installed. |

For packet 0, freeze full-mesh projected cues, default flight and unmodified engine depth as distinct controls. Where they differ, compare the candidate to the [independent ray reference](qualification.md) for correctness and to the actual default for player impact. Keep the [current moving-flight qualification](../../../ROADMAP.md#graphics-landscape-and-readability) active while the standalone experiment runs.

## Integration with the current simulator

The [current stack](../../STACK.md) and [shared presentation owner](../one-engine.md#shared-presentation-and-world) remain in charge of flight. Run these steps under VQ-04b-S00/S11. The standalone packets below define a separate experiment. Packet 1a gates an independent **live** host only. It places no prerequisite on fixes in the existing application.

1. **Capture the defect or cost first.** Use the [current qualification protocol](../shadows.md#qualification-protocol) on a full-detail Ugly Stik over Club in both directions. Record default Auto and forced Native, then Projected and Off as controls with RT disabled. Include a stationary hold, 5° approach, roof crossing, wheel contact, zoom, magnifier and reset. Attach the actual route and the first failing view, frame and surface. Reproduce on ION R5 for a shared projected-caster defect or a second applicable vehicle for a world-light defect. If no player-visible failure or measurable bottleneck exists, keep product behavior unchanged.
2. **Find the first divergence.** From the same accepted pose compare source membership, final vertices, light eligibility, submitted map or mask, receiver sample and linear direct light in order. Test [NK-8a](../../../app/tests/test_native_shadow_parts.gd) and [NK-8b](../../../app/tests/test_native_render_terrain.gd) against their references with actual native execution recorded. Classify a skipped library as missing coverage. A correct terrain sample does not imply a roof hit. A collection issue belongs to the supplying owner, a handoff issue to the [current routing owners](../shadows.md#rendering-ownership-and-limits).
3. **Prototype one bounded change.** For an attributed CPU cost follow [the existing helper contract](../shadows.md#native-helpers-and-conditional-geometry-work). Compare a pure C++ calculation on detached inputs with the current result before it can submit anything. Use the same neutral fixtures as the lab where applicable. For a visibility defect first test the existing engine material and light interfaces. If they cannot expose the required depth or per-light ownership, isolate a renderer experiment in an opt-in build with matched editor and export templates. Require an upgrade owner before adoption. Keep all GPU resources, queue ordering, viewport lifetime and presentation with the engine. No second device, second window or CPU texture shuttle.
4. **Admit or roll back.** Keep one writer per source and view. Inject unsupported capability, stale world, missing helper, canceled preparation and failed resource creation before handoff. Verify the incumbent still produces complete current coverage or reports its explicit supported fallback. Check that disabling the trial releases its resources after the last use and skips future work. Rerun the original failure, adjacent consumer, [ownership and motion cases](qualification.md#fixture-register) and matched performance pairs before proposing a default. Save the prior package for failures that require restart.

Use Forward+ and Mobile for new product work. Preserve [Compatibility recovery](../../decisions/graphics-policy.md#compatibility-is-a-frozen-legacy-renderer) and the [Apple renderer boundary](../../decisions/graphics-policy.md#apple-features-follow-verified-engine-boundaries). Direct Metal in the lab proves only that experiment. Advancing the standalone design to a product replacement would require a separate architecture decision, a supported platform and package plan and the evidence in packets 1a and 5–7. Neither an engine improvement nor this document makes that decision.

## Current integration order

The [earlier 13 December review](../../research/native-shadows-2026-12-11/field-review.md) reconciles the engine, the updated [ray-traced realism plan](../ray-traced-realism.md) and the standalone proposal. The engine now delivers two experimental RT choices. The Vulkan and Metal targets run the procedural tape and a [stock Stik comparison](../../../native/README.md#ugly-stik-comparison). A live provider remains open. Keep the [previous measurements](../../research/native-shadows-2026-12-11/upstream.md) attached to their original builds.

1. **First review.** Run the [eleven C++ checks and the filter script](../../../research/native-shadows/README.md) and freeze a full-detail Stik manifest and an unmodified depth control. Defer reduced shadow-only geometry to 3.4 after the 3.3 baseline. Keep the full-mesh switch. In parallel establish the [accepted session handoff](implementation.md#match-the-one-session-boundary) against the ONE interface. Assign a separate standalone provider. An engine extension or patch cannot supply the standalone live host. Keep 1a open.
2. **First flight.** Test low sun, shelter and wheel contact with the latest material and field revisions. At 20 m include both missed and extra pixels. A common-darkness measurement alone hides coverage loss. Keep flight and magnifier geometry shared, preview worlds isolated, and verify same-tick changes and crash ownership before optimizing.
3. **Lighting and cost.** Before adding samples, check [the illuminated side of the surface](lighting.md#geometric-horizon) and separate the sky, ground, beam and exposure controls. Try [block depth ranges](gpu-routing.md#skip-only-proven-constant-comparisons) only if a wide fixed filter is expensive. Treat [RT coverage](ray-tracing.md#prove-coverage-before-transferring-ownership) and local face grants independently.
4. **Promotion.** Use the [45 qualification cases](qualification.md#fixture-register) by applicability. Track delivered modes, defaults and actual use separately. A 60 Hz release candidate, a 1080p optimization, an optional RT comparison and a 120 FPS claim each require their own evidence.

## First decision

For the independent lab, build a standalone C++20 renderer slice that draws a moving aircraft, runway, roof and their lighting into its **own presented frame**. Prove it with the editor, engine binary, project, extension bindings and caches absent. Start with direct Vulkan on Windows and Linux, and a Metal backend on macOS. OpenRC owns the visibility algorithm, shaders, resources, render graph, diagnostics and fallback. Hardware shader kernels run on the GPU. C++ owns their inputs and dispatch. The [source audit](../../research/native-shadows-2026-12-11/README.md) explains why the current Native option and the C++ kernel do not provide this path.

The first flight target is a Jensen Stik flare past a shelter at low sun. The pilot must read the wheels and wing as the footprint crosses roof, slope and runway. Give the controlled aircraft a small independent depth map, evaluated on real receivers. Spend the rest of the budget on stable world cascades. Keep a simpler world-only build as the first control. At 20 m above flat ground a 5° ray and the current 12° bounded cue land **134.51 m apart**. Even a 512² map covering 3 m has about 6.7 cm horizontal pitch at 5°. Precision, sampling and contact must each be tested.

| If you are implementing… | Start with |
| --- | --- |
| First code reviews, owners, dependencies and failure tests | [Detailed work packages](work-packages.md) |
| Current source, RT builds, scene coverage and measured menu controls | [Main boundary](#what-main-already-provides) · [Field review at its recorded revision](../../research/native-shadows-2026-12-11/field-review.md) · [Earlier evidence](../../research/native-shadows-2026-12-11/upstream.md) |
| Earlier code paths, evidence and counterexamples | [Twelve internal investigations](../../research/native-shadows-2026-12-11/internal.md) |
| Which pixels to trace and when to stay raster | [Ray tracing integration](ray-tracing.md) |
| Low-end GPUs, Vulkan, Metal, budgets and recovery | [GPU selection and qualification](gpu-routing.md) |
| What previous RT hardware measurements actually establish | [Ten rechecked reports](../../research/native-shadows-2026-12-11/rt-evidence.md) |
| Engine-independent data, device, frame graph, settings and cache | [C++ contracts and integration](implementation.md) |
| Projection, bias, shared visibility taps and sunlight | [Math and algorithms](math.md) |
| Aircraft mechanisms, vegetation, atmosphere, local lights and water | [Content and lighting](lighting.md) |
| Benchmarks, captures, regression tests and rollout | [Qualification](qualification.md) |
| Trade-offs and original references | [Three research rounds](../../research/native-shadows-2026-12-11/investigations.md) |
| A first executable test before GPU work | [C++ reference and measured results](../../../research/native-shadows/README.md) |

## What counts as done

Within the standalone proposal, the lab proof, integrated native flight and production cutover are **three separate gates**. The current application presents through Godot. Changing a shader, using an extension, borrowing the scene tree, or feeding a texture back to an engine material cannot close the last two gates. An independent presenter must own receiver shading, color, depth, final output and the native scene/material feed. An offline fixture can qualify a proof only. If the product host cannot supply that boundary, keep the candidate in the lab and report the missing host. Do not ship a second window, synchronous texture readback or hidden engine fallback.

The goal concerns all shadow producers and consumers. Keep unrelated UI and simulation changes outside this work. The eventual host must publish detached, versioned data without an engine dependency in the shadow build, input producer, asset cook, rendering or validation path. Any remaining application dependency is recorded at handoff. The existing game may continue as a separate comparison build during migration. No engine process is required to run the new tests.

## Delivery order

Use the [work packages](work-packages.md) to split each packet into changes with explicit acceptance and stop conditions. The packet numbers below are local to this proposal. Each maps to an existing VQ-04b step. A packet is one reviewable change or series with its own failure path. Do not combine a new filter, geometry reduction and adaptive resolution in the same comparison.

| Packet and owner | Deliverable and dependencies | Exit or stop condition |
| --- | --- | --- |
| 0 · S00/S11 · QA + platform | Freeze the [comparison build and selected routes](#what-main-already-provides), an immutable input tape, analytic fixtures, matching camera/exposure, asset hashes, resource and timing counters. Separate current-build history from fresh measurements. | Record the legacy boot and effective renderer. Freeze the analytic expected results and negative controls. Freeze each host identity. Use component tests for unmatched builds and withhold cross-host timing claims until the workload is comparable. |
| 1 · S00/S01 · C++ host | Start with the [CPU checks](../../../research/native-shadows/README.md). Create the native targets, schema reader, minimal fixture producer, device, offscreen target, swapchain and linear lighting pass. Implement one unfiltered directional map and Off. | In a clean engine-free build show an asymmetric moving occluder on ground and roof, both camera orientations and a failed allocation. Read back diagnostics asynchronously. Repeat native A/A and require injected jitter and missing shadows to fail. Bring up both APIs before freezing the ABI. |
| 2 · S03/S06/S07 · world | From 1, implement full-detail casters, light-space receiver bounds, fixed split control, stabilized splits, per-layer depth and guarded PCF. Add the CPU conservative culler only after the brute draw passes. | Compare against brute force at the same projection. No missing upstream caster, seam or stale split on pan, zoom and light change. Revert to full lists on uncertainty. |
| 3 · S04/S05/S07 · aircraft | From 2, move one controlled actor to the [inset](math.md), maintain live parts and deformation, route current-frame visibility to actual surfaces. Compare full and cooked geometry separately. | Low pass, wheel contact, offscreen caster, roof, damage, folded gear, inverted pilot view and lost-generation tests. On failure require a qualified current split backup for full coverage or declare a downgrade. Run 3.2a before extending to the fleet. |
| 4 · S06/S08/S09 · field + lighting | From 2–3, integrate masked foliage, field props, clouds, sun/moon, water, vehicle spills and remaining views. Each feature gets its own receipt and test. | Match lit-patch energy, cloud continuity, grants, owner transitions and night behavior. Record unsupported receivers explicitly. No silent removal of a supported effect. |
| 5 · S01/S02/S10 · product + platform | After 1a, connect detached live snapshots and the native asset cook, real host presentation, settings migration, preview isolation, suspend, resize, device recovery and package. | Require the live session and presentation provider from 1a and engine-independent flight for each claimed family. A fixture alone is insufficient. |
| 6 · S03/S10/S11 · performance | After comparable 2–5, isolate one cost at a time. Try better batching, reuse, precision, paired PCF and constrained PCSS. Compare each against a simpler qualified build. | Keep only wins that survive matched flight, tails, memory and pilot review. Drop cache or advanced filters first on weak devices. |
| 7 · S11/S12 · release | After 5–6, run the [full gates](qualification.md) on each promoted package and publish support, recovery and known gaps. | Switch routing per qualified platform. Remove old producers only when every consumer is accounted for. Revert the complete release if a product regression escapes. Native runtime fallback remains C++ only. |

### Packet 1a · Live-host feasibility

Before investing in fleet-specific rendering, require a named session owner and a [live-provider feasibility report](implementation.md#admission-of-a-live-producer) for the Stik. Inventory the clean build dependency graph, accepted-frame publisher, neutral asset sources, presenter, settings and replay/package ownership. Either demonstrate the live boundary or restrict subsequent work to independently useful lab experiments. The existing C++ evaluator is loaded via GDExtension. It cannot by itself close this dependency. Preserve all existing vehicle and physics admission gates.

The [independent review and repair record](../../research/native-shadows-2026-12-11/review.md) identifies the original assumptions that failed, the adverse inputs and the outstanding device and product gates.

## Decisions to revisit after every comparison

| First observed failure | Run next | Decision |
| --- | --- | --- |
| Gear or wire missing before filtering | Full caster list, Q03 phase sweep, Q42 if directional, then B3a at equal cost | Fix pose, support or representation before changing bias. Reject a larger tile that still loses the wire. |
| Correct outline but low contrast at dawn | Q38, then a fixed-exposure patch under and outside the shelter | If direct energy agrees, change the sky or material experiment. Keep shadow strength fixed. |
| Trail on the runway behind a fast pass | Lock the camera, move only the actor at 30 m/s, stop, reverse, then remove it | Inspect the first incorrect stage from current depth to final display. Disable shadow history. Retest upscaling separately. |
| Shadows wobble during a stationary pan | Q41 with the light fixed, then change elevation by 0.01° | Separate coverage, missed casters, depth clipping and fit motion. Check cache validity again after moving the sun. |
| Direct shadow correct but its reflection unchanged | Q11 and the [V1e/L1 control pair](ray-tracing.md#match-the-current-realism-experiment) | Check the actual reflected light path and surface identity before tuning the mirror. |
| Excess frame time | Separate depth draws, receiver taps, submission and stalls in 6.1–6.2 | Test one dominant cost. Drop Q39 if the reduction costs more than the filter it avoids. |
| Main changes ownership, defaults or emitter inventory | Repeat the affected rows in Q30–Q33 and Q40 on the new revision | Update the comparison and input hash. Retain unaffected analytical results. Reopen a release decision when its inputs change. |

## First pull request

Submit [0.1 and the CPU portion of 1.1](first-slice.md) first. Preserve the independent expectations and a failing mutation. Follow with the device and filter changes separately. Link each review to the passing cases and the exact remaining gate. Reopen tracing, virtual pages, temporal reconstruction or a larger atlas only under the [recorded criteria](../../research/native-shadows-2026-12-11/investigations.md).
