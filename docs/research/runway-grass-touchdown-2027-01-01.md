# Club runway grass at touchdown

**1 January 2027 · L11a-R5 · `1f6383d4c`**

**Fix contact and camera continuity before increasing density.** A wheel can miss a blade that intersects its sidewall. A camera moving just 2 mm can relocate nearly the entire foreground patch. Adding more flowers would make that jump easier to see. Keep the option experimental and off by default.

Three reviewers examined the implemented effect from the perspectives of environment art, landing dynamics and game engineering. The resources are now tracked, the circuit entrance has a shared exclusion, and filtered wash fades at the strip edge. Short grass, taller verges, broad leaves, cream and brown flower heads, temporary tyre bending and tip clipping are already in the game. The next steps below are proposals.

## What to fix first

| Priority | Evidence | Smallest useful change and check |
| --- | --- | --- |
| 1. Tyre sidewall | The counterexample below gives zero bend despite penetration. | Test the actual cylinder first. Mirror the case, graze the end cap and lift clear. Check only pixels around the affected leaf. |
| 2. Foreground continuity | In `runway_grass.gd::_foreground`, face −Z at x = 12 m, y = 0.17 m and 50° vertical FOV. Changing z from −7.419 to −7.421 m moves the target from −9.00 to −7.98 m. | Blend between the edge and ground targets in field metres. Scrub both edges with wind off. Surviving roots must remain fixed on the return trip. |
| 3. High-resolution detail | `present` can read 1,080 logical rows at native 4K. At 50° the nominal 200 pixels/m threshold moves from 11.58 to 5.79 m before patch margins. | Use `Reconstruction.viewport_output_size` and `nominal_input_size`. Compare CPU submission and actual coverage from 6–12 m at 1080p, 1440p, 4K and half-scale 4K. |

The last two results follow from the camera and scaling equations. Their visibility in motion remains open. The relevant code is in `app/render/runway_grass.gd`, `app/ui/ui_scale.gd` and `app/render/reconstruction.gd`.

## A tyre test that can fail on one leaf

Use the Stik main wheel with X along its axle. Its radius is 38.1 mm and its half-width is 12 mm. In tyre-relative millimetres, use a root at (45, −38.1, 0), joint at (27.62, −17.41, 13.03) and tip at (5.06, −4.82, 29.95). These points follow from a 60 mm stem, bend (−1.2, 0.9), curl 0.4, no bow and full scale.

In `app/render/runway_grass.gdshader`, `tyre_gap` searches for the nearest radial point inside the width plus a 2 mm margin. The lower segment misses. On the upper segment the minimum is at fraction 0.604 on the outer margin, where `brush` gives zero touch. The tip is already **6.94 mm inside** the nearest cylinder boundary. The independent audit and a second calculation agree. The frequency of this geometry on the field is unknown.

Intersect the axial interval with the radial interval for the rubber itself. Reserve the margin for falloff. Then test slow steering over one clump. If the tips flip abruptly as the signed axle position crosses zero, soften the sideways push over the central quarter of each half-width. Keep downward pressure at the centre.

## What a moving landing adds

A second problem can occur even with a perfect intersection test. In the two enabled Stik departures the model travelled 25.19 m east over 370 and 368 frames, about **68 mm per displayed frame** on average. Those runs include lift-off. They supply a stress-test speed, not a measurement of landing contact.

Consider one upright 15 mm leaf directly in the wheel path. Assume constant speed of 7 m/s, level ground, full detail and a rigid wheel tangent to the ground. With dimensions in millimetres, the length of the path that produces nonzero bend is `2 × sqrt((38.1 + 2)² − (38.1 − 15)²) = 65.56`. Shading reaches farther than bending.

| Display rate | Distance per frame | Entry phases with no sampled bend |
| --- | ---: | ---: |
| 30 Hz | 233.3 mm | 71.9% |
| 60 Hz | 116.7 mm | 43.8% |
| 100 Hz | 70.0 mm | 6.3% |
| 120 Hz | 58.3 mm | 0.0% |

We checked 10,000 evenly spaced entry phases per rate against `max(0, 1 − 65.56 / distance_per_frame)`. This example describes one leaf. It cannot predict a visible miss rate across the field. Lean, speed, frame pacing and contact height all vary in flight.

Film a banked touchdown, bounce and recontact from both sides at 30, 60 and 120 Hz. Follow the Stik from main contact to nosewheel contact. On the Extra, follow the tailwheel as it lifts and settles. Check the inside and outside of each wheel separately in sunlight and shadow. Separate blade brushing from wheel load. In a test with one unloaded 240 Hz tick between displayed frames, a future track must have a break. Until both backends supply equivalent accepted wheel samples, keep the instantaneous brush. A straight line joining displayed poses could paint across a bounce.

## What the current frames show

In `openrc-grass-verge.png`, two small flower heads sit among crossing blades. The pale one catches the eye and the brown one recedes. Below them the broad leaves look like folded diamonds. Above them a dense fringe gives way to a stretch of flat turf with three conspicuous brown ovals. The isolated upright plants near the fence make the gap easier to see. One frame cannot tell us how much of that gap comes from the mowing boundary, the moving foreground window or the other scenery layers.

In `openrc-grass-tyre.png`, the short cut is easy to distinguish from the verge. Look just left of the near wheel. Pale stems break up a thin spot, then almost disappear in the wing shadow. A few roots look like black wedges even out in the sun. The bottom of the tyre is hard to separate from the shaded grass. That matters when judging the instant the wheel lifts.

### Ten photographic references

These are visual references. The sites, seasons and aircraft differ. None of the photographs supplies dimensions or colours for Club.

| Photograph | Detail worth studying |
| --- | --- |
| [Large electric RC P-51 on dry turf](https://commons.wikimedia.org/wiki/File:P-51_Large_Scale_Electric_RC_Airplane.jpg) | The leading edge of the aircraft shadow has a fine broken outline. Most of the lawn reads as one light mass. A single green tuft stands out near the right end of the shadow. |
| [UMX Yak 54 resting among leaves](https://commons.wikimedia.org/wiki/File:E-flite_UMX_Yak_54_3D_on_grass_IMG_4408_FRD.jpg) | A torn brown leaf by the spinner and another beyond the wing are much broader than the surrounding straw. Short round leaves overlap in little islands. The model is small, so use the relative shapes cautiously. |
| [Morogoro grass airstrip](https://commons.wikimedia.org/wiki/File:Morogoro_Airstrip.jpg) | On the left, rusty soil shows in broken, loosely connected streaks. On the right, the sunlit taller grass reads as a soft continuous bank over a dark edge. The photograph does not establish what caused the bare spots. |
| [Mown runway beside a fence](https://commons.wikimedia.org/wiki/File:Runway_-_geograph.org.uk_-_369188.jpg) | An intermediate band of darker turf separates the smooth passes from the fence. Pale tangles occur at intervals along the wire. |
| [Penn State bluegrass cross-section, figure 1](https://extension.psu.edu/managing-thatch-in-lawns) and [fresh clippings beside stones](https://www.flickr.com/photos/38523785@N00/461786535) | The buried mat is dense and ochre, with stems lying across one another. Loose fresh cuts can still be green, blunt and almost parallel. |
| [Penn State white clover, figures 3 and 4](https://extension.psu.edu/lawn-and-turfgrass-weeds-white-clover) | Three rounded leaflets meet at one point. Pale markings run across them. Cream florets surround a greener centre and fold down around the lower rim. |
| [Orchardgrass clumps against bare soil](https://extension.psu.edu/orchardgrass-and-quackgrass) | The lowest leaves arc outward. Only a few fine stems continue high above the dense base. Use that distribution of height at a much smaller scale on the verge. |
| [Earthworm casts on golf turf](https://extension.psu.edu/earthworms-in-golf-and-athletic-field-turf-making-a-mess-in-fall) | Little crumbs surround irregular raised lobes. Blades poke through some clusters. This is a reference for small bumps, separate from worn depressions. |
| [NTSB propeller cut through turf, figure 2 on page 7](https://data.ntsb.gov/carol-repgen/api/Aviation/ReportMain/GenerateNewestReport/103289/pdf#page=7) | Long stems overhang an abrupt exposed soil face. This full-size impact is an extreme comparison. The review found no verified close sequence of an RC propeller clipping only soft tips. |

### Art trials within the current budget

Treat the numbers below as starting values for an A/B comparison. Preserve the current five windows and 61,680 source triangles. Check the GPU cost even when the triangle count stays fixed.

1. **Readable contact in shadow.** On sparse ground, raise the root brightness from 0.17 to 0.24 and compare against a separate version that shortens the 21 mm contact shade. Keep the wing shadow unchanged. Reject any halo around a lifted wheel.
2. **Soil, clippings and bumps.** Let the third channel of the shared patch pattern break up the wear threshold. Keep the overall bare area constant. Use the existing fibre texture to leave a few stems at the perimeter. Shade irregular crumbs with the existing normal slopes. Keep the load-bearing surface fixed. Try small groups of green, blunt cuttings before adding a rare torn leaf.
3. **Taller clumps with a softer edge.** Give a clump a dense, low, outward-curving base and only a few upright stems near the existing 96 mm cap. View it across and along the strip. If the bank travels with the camera, fix the moving window first.
4. **Clover at wheel height.** Reuse two ribbons and a pair of short triangles for three leaflets meeting at one point. Round the outer ends and vary their orientation as a group. Give an occasional flower a green centre and a drooping rim. Keep existing counts and honour Meadow off.

## Wash, cutting and recovery

Treat air movement, clipping and ground impact as separate events. A powered prop can bend a tuft without touching it. The current 7,200 RPM threshold represents half a revolution of a two-bladed rotor per 240 Hz tick. The shader clips eligible tips inside a slab extending 3 mm to each side of the disc plane. It skips pressed blades. The cut disappears when overlap ends. A shaft moving at 12 m/s advances 50 mm per tick, so full angular coverage alone cannot guarantee a continuous cut.

Use a fixed camera and the same tuft for three passes. First clear the tips under power, then lower the disc just into the canopy, then repeat with the rotor stopped. Compare 7,199 and 7,200 RPM separately. A broken prop must stay inactive. Check the frame after separation for a sudden return to full height. If the entire tip flashes pale, test limiting that tint to the cut edge. Reserve soil ejection for a separately validated impact.

On the level Extra, the projected hub is about 0.64 m from the centre of an aircraft window with a 0.75 m half-width. That puts it near the taper on an axis-aligned heading. Inspect coverage with the foreground isolated before blaming the intersection code for a missing cut. The Stik's lower clearance makes it the first aircraft to try in taller grass.

Only prototype a lasting wheel impression if the accepted endpoints can distinguish load from a brush. The existing proposal caps each wheel at 109 observations and eight visible segments. Start with a 75 ms half-life, retire by 450 ms, freeze on pause and clear on seek, reset or sleep. A missing tick breaks a track. Keep all of this work outside the flight solver.

## Performance and decision

The earlier Uranio measurements used an RTX 3060 Ti, 1920 × 1080, Vulkan Forward+ and an older native snapshot with an ambient sky refusal. The extra viewport cost was **0.704 ms at the paused wheel** and **0.578 ms at the paused verge**, comparing average block medians. These numbers cannot certify a frame-time p95 budget. Live departure throughput overlapped across settings.

Changes are enabled minus disabled. Each timing column compares the means of two block statistics per setting. A pooled p95 cannot be reconstructed from those rows.

| Scene | FPS off → on | Viewport median change, ms | Wall p95 change, ms |
| --- | ---: | ---: | ---: |
| Live pilot | 100.6 → 97.9 | +0.036 | +0.670 |
| Paused wheel | 127.2 → 113.8 | +0.704 | +1.397 |
| Paused verge | 154.5 → 139.4 | +0.578 | +0.651 |
| Paused airborne | 322.6 → 328.6 | 0.000 | −0.182 |
| Live departure | 102.3 → 102.6 | Unmeasured | −0.399 |

The two enabled rolls ended at tick 1102 and the disabled rolls at 1103. Their approximately 81 mm distance difference therefore compares different endpoints. Check the same inputs and accepted ticks before drawing a physics conclusion. The next profiling case should put a close foreground and a distant aircraft in the same frame. Both broad windows share one instance count, which can submit 1,491 unnecessary distant tufts before shader rejection.

Before expanding the feature, benchmark the current native build with unchanged Ultra, the candidate switched off and the candidate running. Include first descent, landing, takeoff and cruise. Log actual internal resolution, backend, per-pass GPU time, p95, p99 and the worst transition frame. Verify zero grass submissions by 0.90 m clearance and full disarm at 1 m.

This review used existing captures, source, logs and numerical checks. No new game session, Windows run or GPU benchmark was performed.

## Source trail

- [First review](runway-grass-review-2027-01-01.md) and [implementation and measurements](interactive-runway-grass-2026-12-31.md#follow-up-after-the-field-review).
- [Grass presentation](../../app/render/runway_grass.gd), [blade deformation](../../app/render/runway_grass.gdshader), [shared wear pattern](../../app/render/runway_grass_pattern.gdshaderinc) and [ground shading](../../app/render/ground.gdshader).
- [Stik diameter](../../app/aircraft/ugly_stik_geometry.gd), [rubber width](../../app/aircraft/ugly_stik_equipment.gd), [Extra geometry](../../assets/aircraft/extra-300s-60/geometry.json) and [posed gear](../../app/render/ground_gear.gd).
- [Reference wheel model](../../app/physics/ground_wheels.gd), [native wheels](../../research/native-kernel/src/nk_wheels.hpp) and [wheel impression proposal](../plans/grass-quality.md#optional-wheel-impressions).
- [Rendered fixture](../../app/tests/test_interactive_runway_grass.gd), [flight captures](../../app/tests/check_runway_grass_flight.gd), [timing harness](../../app/tests/bench_runway_grass.gd) and [qualification plan](../plans/grass-quality.md#experiments-and-stop-conditions).
