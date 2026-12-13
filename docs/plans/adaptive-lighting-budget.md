# Adaptive Scene Lighting Budget

**Settings → Graphics → Scene lights** offers two choices for native raster and ray tracing (RT):

- **Automatic** targets **60 FPS at 1920×1080** on every GPU. Recommend the highest measured lighting level that sustains that target in the full scene (16.67 ms per frame). If even Essential misses it, use Essential and report the measured FPS.
- **Manual** lets the player choose **1 Essential** through **5 Maximum**. A player can choose more lights and accept lower FPS. Keep that choice across restarts and leave it in effect even below 60 FPS.

RT stays under its own graphics control.

At Essential, allow zero optional direct lights and keep the active landing or guidance light where fitted. Nearby adds functional lights, Balanced adds local scenery, and Decorative adds accents. At Maximum, every installed, powered light is eligible, up to the measured budget and renderer limits. A higher level increases capacity while preserving each lamp’s brightness and the player’s switches.

## Phase 1 · Controls and priorities

- The Graphics picker supports Automatic and five persistent manual levels, with preview, Keep and Revert. Automatic starts low on modest or unknown GPUs. Manual levels work in a normal launch. Automatic uses the original allocation by default while the hardware recommendations are being measured. Use `-- --managed-scene-lights` to test the experimental Automatic recommendation. [Current policy and trial caps](../../app/render/lighting/scene_light_policy.gd)
- The Club allocator already ranks fixtures by importance and visible contribution, accounts for spot and omni lights, and protects landing and guidance cues before spending capacity on scenery. Aircraft, vehicles, FPV gates and field fixtures already use the detail setting. Denied lamps can retain visible lenses or markers. RT uses the lights actually admitted to the scene. [Selector](../../app/render/lighting/scene_light_selector.gd) · [Aircraft lighting](../AIRCRAFT-LIGHTING.md) · [RT selection](../../app/render/ray_tracing/light_selection.gd)
- Earlier Essential and Maximum captures verified level changes on the RTX 3060 Ti and Intel UHD 630. PRIMIS supplied the low-end GPU checks in place of Megatrón. [Uranio](../research/night-flight-lighting/adaptive-uranio.json) · [PRIMIS](../research/night-flight-lighting/adaptive-primis.json)

**Measured Maximum at 1080p.** The dark Club scene had 17 powered local lights. Each timing covered 60 seconds of active simulation. P95 is whole-frame time.

| Device and renderer | Active local lights | Mean FPS | P95 |
| --- | ---: | ---: | ---: |
| Windows RTX 3090, native raster | 17 | 372.92 | 3.19 ms |
| Windows RTX 3090, Full RT | 17 | 164.04 | 7.14 ms |
| Ángela M1, Forward+ Metal | 17 | 29.49 | 36.23 ms |
| Ángela M1, Mobile Metal | 13 | 54.67 | 20.15 ms |

The Windows native renderer used production physics. The RT package used reference physics. On that same package and physics backend, RT Off measured 187.00 FPS and 6.59 ms p95. Enabling Full RT added 0.55 ms to p95 in this run. In the close-up, the RT renderer matched 14 of the 17 submitted lights in its last light-buffer update. A wide view within range of the shelter lamps matched all 17. An isolated receiver test matched all 32 test lights and verified the shadow from light 32. On Mobile, four shelter spots reached the per-surface limit. The macOS package supports raster lighting. [Windows timing and receiver checks](../research/night-flight-lighting/adaptive-windows-maximum.json) · [Ángela timing, including Retina](../research/night-flight-lighting/adaptive-angela.json)

## Phase 2 · Measure how cost scales with light count — next

Start at zero local lights in a fixed 1920×1080 night scene. Add one light, then double the requested count to cover the range efficiently. Add intermediate samples where frame cost changes sharply or crosses the target. Continue beyond the frame target to measure Maximum separately. End the sweep when all available test fixtures are active, the renderer stops admitting more lights, or the device reaches a resource or thermal limit. Record the stopping reason. If the test runs out of fixtures, the last result is a lower bound on capacity.

Use identical camera, exposure and render settings across devices. Test overlapping lights on one surface and lights spread across visible surfaces to distinguish per-surface limits from whole-scene capacity. Start with unshadowed spots, repeat with omnis, then measure the shadowed classes the game uses.

| Hardware | Runs |
| --- | --- |
| Windows RTX 3090 and Uranio RTX 3060 Ti | Native raster and RT, each with its own zero-light baseline. Compare common counts, then extend each sweep independently. |
| PRIMIS Intel UHD 630 and other available Intel GPUs | Run each supported raster route and record the GPU and renderer. Mark thermal interruptions as incomplete. |

At each step record the requested, rendered and traced counts, GPU milliseconds per frame, whole-frame p50/p95 and repeat variation. Estimate marginal cost between neighboring samples by dividing the change in GPU time by the change in active count for that route. Report where cost changes with load and where active count plateaus. Publish both the highest tested count meeting the frame target and the highest count actually rendered or traced. Any projection for an untested GPU such as the RTX 5090 must name its benchmark and be labeled an estimate.

## Phase 3 · Give each light a cost and set the budgets

When adding a light, its owner declares **role, priority (1 highest to 5 lowest), minimum level, and cost class**. The class describes its native type, shadow mode and expected screen coverage. A shared lookup maps that class to a **raster cost** and an **RT cost** from Phase 2. Lights can reuse a measured class. Measure a new class when the existing samples do not represent it. For example, a landing spot and a decorative spot can cost the same while the landing spot wins the last available slot.

Use those costs to set five increasing budgets per renderer. Keep the current selector and hard device limits. Admit powered lights in priority order while their cost fits. Until measured, the existing count caps are provisional.

## Phase 4 · Verify and ship

On each measured route, switch between Automatic, Essential and Maximum in the loaded Club. Confirm the actual light counts, GPU cost and frame p95, that a decorative light yields to a functional light under pressure, and that manual Maximum stays selected below 60 FPS and after restart. Publish the measured budget table with the settings change. Keep the original route available for unsupported configurations.

Existing work on receiver limits, field switching, exposure, replay and pilot visibility remains available. The Forward+ near-field clipping issue is tracked with the raster lighting work. [Raster findings](raster-local-lighting.md#implementation-and-verification) · [Replay check](../../app/tests/test_lighting_flight_independence.gd) · [Earlier detailed plan and phase IDs](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/docs/plans/adaptive-lighting-budget.md)

For the toy accessory, retain the [earlier LB work packages and admission tests](https://github.com/bultodepapas/OpenRCsimulator/blob/8d08c1f6adcd31cae3e4f6e65e3b51d93a46f358/docs/plans/adaptive-lighting-budget.md) and [receiver audit](../research/lighting-budget-2026-12-12.md) as historical references. Use the installed scene policy above for new integrations.
