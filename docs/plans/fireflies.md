# Fireflies at the Club

**SC-FIREFLY.** A light climbs a handspan above the dark grass, soft yellow with a green edge, and goes out. Two seconds after it began, a dimmer one answers from a stem. Then the bank is quiet again. Sparse and sporadic is the goal; a view with no firefly is correct.

**Status.** A native population runs by default at dusk and night in ordinary flights. A second, older four-pocket study sits behind a developer option. **No promotion gate is passed:** pilot identification, landing-light control, cost, reproducibility and owner review are open.

[Field owner](../SCENERY-PLAN.md#native-sky-passes) · [Runtime record](../research/scenery-investigations/SC-FIREFLY-RT/README.md) · [Photographs and biology](../research/scenery-investigations/SC-FIREFLY-00/README.md) · [C++ lab](../../research/scenery/fireflies/FireflyLab.cpp) · [Interactive preview](../../research/scenery/fireflies/Fireflies.html)

## SC-FIREFLY-RT runtime population

| Topic | In the code |
| --- | --- |
| Where | [fireflies.gd](../../app/scenery/ambient/fireflies.gd) surveys the field once: meadow, edges, tree crowns and reeds, near and far. Ground sites must pass the grass rules (runway, paths, structures, lamp pools); nothing comes within 6 m of the pilot. |
| Behaviour | [Native model](../../research/native-kernel/src/ambient_fireflies.hpp): active bouts, J-shaped flashes every 5.4–6.9 s, occasional perched replies. It fades with sun elevation, wind and rain, and stops with reduced flashes. |
| Light | A physically faint 0.0025 cd lantern. The nearest flashes lend up to four real lights with a 1.2 m range, which the ray-tracing lane traces. |
| When it runs | Any flight where the native class exists, except Workshop trials, donor visuals and `--trace`. On the official engine the class comes from the native kernel; on the patched engine from [patch 0020](../../tools/graphics/raytracing/README.md#patches). |
| Switches | `--fireflies=off`, `--fireflies-seed=<n>`, `--fireflies-sites` (diagnostics) |

**Known defects and limits**

- **The hedge is never found.** The survey looks for nodes named exactly `ImportedHedge`, but the scenery builder names them `ImportedHedge_<id>`. The [test](../../app/tests/test_fireflies.gd) uses the unsuffixed name, so it passes. The record also reports that woodland edges were not found on Club.
- Edge and tree-crown sites skip the grass rules. Nothing yet protects the approach or the runway view beyond those rules and the 6 m pilot clearance.
- Fixture changes after flight start do not repeat the survey.

## Four-pocket study

`--ambient-study=fireflies` runs up to 24 flyers and three replies in one draw, on the native Club flight with the High meadow. The [pocket check](../../app/scenery/ambient/habitat.gd) tests four fixed positions against retained tussocks, grass exclusions and every lamp's beam, and refuses fields with an RC track. [How to run it](../research/scenery-implementation/SC-SKY-01/README.md)

It keeps two properties the runtime population should also meet: flash energy is integrated over the displayed interval, and a reply depends on eligibility at the time of the call.

## Open gates

### F0 · Look and pilot protection

- **F0a/F0b · Look and views.** Record a close grass view at 3–8 m, the pilot turned to each flank, the pilot looking along final and low FPV beside the reeds; add a wing and a moving stalk in front of the light. A short yellow-green point must emerge from a dark body, with no painted streak, bright lawn or row of equal lights. Include a control without fireflies.
- **F0c · Pilot.** Fix camera aim, FOV and aircraft size. Compare blind, with the effect on and off: wing-low identification, reacquisition and runway alignment. **Stop** if the pilot repeatedly takes an insect for a wingtip, loses the model or sees a distracting flash on final. Move or omit the site before changing the aircraft.
- **F0d · Landing-light control.** Extend the [approach capture](../../app/tests/test_landing_approach_lighting.gd) in its own test case. Cross landing lights off/on with insects off/on at the same tick, with a fixed eye and then with adaptation. Require identical beam energy, unchanged aircraft-light allocation and zero insect energy over the runway and aircraft masks. Include a forced active patch as positive control.

### F1 · Habitat

- **F1a/F1b.** Recheck sites against the current [Club hedge](club-field-hedgerow/README.md), trees, mown margins, shelters and paths. Expand hazards by body excursion. A stripped or empty field must not show lights in bare space. An imported field needs its own validated sites.
- **F1c · Reeds.** For radius R including excursion require the [bank region](../../app/physics/lake_surface.gd), signed shore distance < −(R + 0.4 m) and signed outer-bank distance > R + 0.4 m. Reject water, lilies, bare banks and disabled lakes.
- **F1d · Shade.** Check field floods, [club work lights](../../app/render/landscape_upgrade/club_fixtures.gd), veranda, hearth and pilot lamp at body height, from their effective activation. An unpowered lamp still excludes its own space. Aircraft strobes must not reset the population.
- **Exit.** A top-down overlay of sites, exclusions, lamp cones and camera frusta, with at least one passing close shot and one passing pilot pan. Keep a natural gap rather than pushing lights into the approach.

### F2 · Timing and motion

- Presentation only: no simulation state, replay, weather random stream or physics clock is written. A malformed packet hides the batch.
- Identity comes from the seed, site, insect and event, so camera, quality or renderer changes keep every surviving insect's schedule. Do not force a minimum visible count.
- In flowing time the light must follow the displayed solar state and never the accelerated astronomical clock. A test lamp or the Moon must not start daytime insects.
- After a cut, seek or long gap start a fresh short interval; never replay a backlog of flashes. Compare integrated energy per insect at 24, 30, 50, 60, 90, 120, 144, 165 and 240 Hz, paused and with a forced empty interval.
- Check calm, crosswind, gust reversal, slope, pause, seek and recovery. No insect may drift onto the strip.

### F3 · Rendering

- Depth-tested, additive, no depth write. The core must not show through foreground grass, canopy, wing or [water](../../app/render/lake/water.gdshader).
- Unresolved points conserve flux; apply view haze once and the engine colour conversion once. Compare the colour with both red and green RC navigation lamps.
- Fade very close flashes so one cannot fill an FPV view. A dark body with a lit belly is an optional close study.
- Verify that lanterns stay out of [lake captures](../../app/render/lake/lake_reflection.gd), menus, previews, magnifiers, GI and shadow maps. A close FPV or grass view must show the light on leaves and its traced occlusion.

### F4 · Cost and acceptance

| Step | Gate |
| --- | --- |
| F4a · Cost | First target at 1080p: ≤ 0.05 ms CPU and ≤ 0.10 ms GPU at p95. No recurring allocation, simulation callback, viewport or post-process. **Unmeasured**, including the four lights. |
| F4b · Shared budget | Respect [N6d](ambient-night-lighting.md#n6--promotion-and-rollback), [scene totals](../../tools/scenery/scene_budget.json) and the [draw allocation](../SCENERY-PLAN.md#draw-allocation). Never displace aircraft lights. |
| F4c · Quality | Decide the levels it runs at. Bright day, stripped packages, missing habitat and [reduced flashes](../../app/render/lighting/lighting_policy.gd) stay empty. Release resources when disabled. |
| F4d · Reproducibility | Same route at 24–165 Hz, 12-tick catch-up, single-step, pause, view change, field restart, seek and a failed transition. Same per-insect times and unchanged flight checksums. |
| F4e · Image | Against a supersampled control: ≤ 10% integrated pulse error and ≤ 0.25 px centroid error at a fixed pose. Zero in exclusions, when off and when occluded. Inspect trails, upscaling, zoom, bloom, fog, exposure and cuts. |
| F4f · Hardware | At least five alternating baseline/candidate and baseline/baseline pairs in the [shared night campaign](ambient-night-lighting.md#n6--promotion-and-rollback): M1 8 GB, Intel integrated, Windows RTX 3090 and Linux, plus 720p and native high DPI. Noise above the budget is inconclusive. |

### F5 · Order

1. Fix the hedge survey and record the F0 controls and the site overlay.
2. Run the pilot and landing-light gates. Move or omit any site that fails.
3. Measure cost and reproducibility. Qualify the lake bank separately.
4. Attach the evidence and the owner's flight review to Gate SC. Roll back by hiding the batch, clearing its packet and releasing its resources.
