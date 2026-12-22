# Adaptive scene lighting budget

**Settings → Graphics → Scene lights** sets how many local lights are drawn, for normal rendering and ray tracing (RT). RT has its own control.

- **Manual** offers **1 Essential, 2 Nearby, 3 Balanced, 4 Decorative and 5 Maximum**. The choice persists and stays in effect even below 60 FPS.
- **Automatic** should recommend the highest level that holds **60 FPS at 1920×1080** (16.67 ms per frame) in the full scene. If even Essential misses it, use Essential and report the measured FPS. **Today Automatic keeps the original light allocation**, because the recommendations are not measured. `-- --managed-scene-lights` tests the experimental recommendation.

A higher level adds capacity. It never changes a lamp's brightness or the player's switches. Essential keeps the fitted landing or guidance light and allows no optional lights. Nearby adds functional lights, Balanced local scenery, Decorative accents. Maximum admits every installed, powered light up to the renderer's limits.

## In the code

- [Policy](../../app/render/lighting/scene_light_policy.gd): levels, **provisional count caps** per renderer and light type, and the experimental recommendation. That recommendation only maps the graphics detail level to a lighting level; it measures nothing.
- [Selector](../../app/render/lighting/scene_light_selector.gd): ranks fixtures by reservation, importance, visible contribution and coverage, keeps current lights when tied, and protects landing and guidance lights. A refused lamp can keep its visible lens or marker.
- [RT selection](../../app/render/ray_tracing/light_selection.gd) uses the lights actually admitted. At Maximum it offers all of them.
- [Player guide](../AIRCRAFT-LIGHTING.md) · level changes verified on an [RTX 3060 Ti](../research/night-flight-lighting/adaptive-uranio.json) and an [Intel UHD 630](../research/night-flight-lighting/adaptive-primis.json)

**Maximum at 1080p**, dark Club scene with 17 powered local lights, 60 s of active simulation. P95 is whole-frame time.

| Device and renderer | Active lights | Mean FPS | P95 |
| --- | ---: | ---: | ---: |
| RTX 3090, normal | 17 | 372.92 | 3.19 ms |
| RTX 3090, Full RT | 17 | 164.04 | 7.14 ms |
| Apple M1, Forward+ Metal | 17 | 29.49 | 36.23 ms |
| Apple M1, Mobile Metal | 13 | 54.67 | 20.15 ms |

The normal Windows row used production physics and the RT package reference physics, so the two rows are not a pair. On the RT package itself, Full added 0.55 ms at p95. On Mobile, four shelter spots hit the per-surface limit. [Windows, with receiver checks to 32 lights](../research/night-flight-lighting/adaptive-windows-maximum.json) · [M1, including Retina](../research/night-flight-lighting/adaptive-angela.json)

## Next · Measure cost against light count (phase 2)

Use a fixed 1920×1080 night scene with the same camera, exposure and settings on every device.

1. Start at zero local lights, add one, then double. Add samples where cost jumps or crosses the target. Continue past the target to measure Maximum.
2. Stop when fixtures run out, the renderer admits no more, or a resource or thermal limit is reached. Record the reason. Running out of fixtures gives only a lower bound.
3. Test lights overlapping on one surface and lights spread out, to separate per-surface limits from scene capacity.
4. Measure unshadowed spots, then omnis, then the shadowed classes the game uses.

| Hardware | Runs |
| --- | --- |
| RTX 3090 (Windows) and RTX 3060 Ti (Linux) | Normal and RT, each with its own zero-light baseline |
| Intel UHD 630 and other Intel GPUs | Each supported renderer. Mark thermal interruptions as incomplete. |

Record requested, rendered and traced counts, GPU ms, frame p50 and p95, and repeat variation. Marginal cost is the change in GPU time divided by the change in active lights. Publish the highest count that meets the target and the highest count actually drawn or traced. Label any projection to an untested GPU as an estimate and name its benchmark.

## Then · Cost classes and budgets (phase 3)

Fixture groups already declare importance, minimum level and reservation. **Missing: a cost class**, meaning native type, shadow mode and expected screen coverage. One shared lookup maps it to a normal and an RT cost from phase 2. Measure a new class when no sample represents it.

Set five increasing budgets per renderer from those costs. Admit powered lights in priority order while they fit. Keep the current selector and the hard device limits. Until then the count caps stay provisional.

## Finally · Verify and ship (phase 4)

On each measured renderer switch between Automatic, Essential and Maximum in the loaded Club. Confirm real light counts, GPU cost and frame p95; that a decorative light yields to a functional one; and that manual Maximum survives low FPS and a restart. Publish the budget table with the settings change. Keep the original allocation for unsupported configurations.

Related: [near-field exposure and receiver work](raster-local-lighting.md#implementation-and-verification) · [Replay independence](../../app/tests/test_lighting_flight_independence.gd) · [Earlier plan and phase IDs](https://github.com/bultodepapas/OpenRCsimulator/blob/964432aa7093b2d23c1465de69060efd37f82121/docs/plans/adaptive-lighting-budget.md)
