# Solar rainbows at the Club

**SC-RAINBOW.** The mountain rainbow is a player feature. The storm rainbow and the farm sprinkler are developer studies. This plan owns their optical rules, open checks and cost limits. [Scenery plan](../SCENERY-PLAN.md#native-sky-passes) · [Sky and storms](sky-clouds-weather.md) · [Sun](sun.md)

| Effect | State | Code and evidence |
| --- | --- | --- |
| Mountain rainbow | In player flights at the Club | [mountain_shower.gd](../../app/render/weather/mountain_shower.gd) · [native schedule](../../research/native-kernel/src/mountain_shower.hpp) · [evidence](../research/scenery-implementation/SC-RAINBOW-RIDGE/README.md) |
| Storm rainbow | `--ambient-study=rainbow`; needs a visible storm bank | One continuous rain volume (R3c). [Evidence](../research/scenery-implementation/SC-RAINBOW-R3/README.md) |
| Farm sprinkler | `--ambient-study=spray`; one surveyed pasture nozzle | [Study controls](../research/scenery-implementation/SC-SKY-01/README.md#run-a-study) |

## A classic rainbow over the mountains

In Home choose **Club field → Time of day → Northern winter noon**, sky **Classic**, wind **Calm**, and look north over the runway. With the factory sky seed, the first drops arrive at 64 s, reach full strength at 88 s and pass by 191 s. Fair Cumulus gives a darker background. Other daylight times work when the sun reaches the drops at a visible angle.

- **Settings → Graphics → Details → Mountain rainbow** applies to the next flight. It starts on, except for GPUs given the lightweight profile. A saved choice wins. `--mountain-rainbow=off` turns it off for one launch.
- It appears with the Classic, Clear, Cirrus, Fair Cumulus and Broken skies. Scripted flights, Workshop and ambient studies exclude it. It needs the native library and the Club ridge.
- Showers come from the sky seed and simulation time: one 12-minute slot at a time, 75–135 s each, with 24 s of fade at both ends.
- It is one depth-tested draw beyond the far ridge. The runway stays dry and flight is unaffected.

References: [Alaska Travel photograph](https://www.alaskatravel.com/advice/weather/) · [The Nature Conservancy photograph](https://www.nature.org/en-us/newsroom/tnc-supports-pride-month/) · [WMO primary rainbow](https://cloudatlas.wmo.int/en/primary-rainbow.html)

## Visual priorities after the first playable pass

| Order | Open work | How to judge it |
| --- | --- | --- |
| 1 · R2c | Show a cloud shadow crossing the storm's rain. Today one conservative light value covers the whole patch | One end of the bow fades first. Shaded and dry gaps stay dark, also from a second bearing and after a camera cut |
| 2 · R0c, R6e | Follow the shower from the pilot and the Ugly Stik cockpit through a turn. Record how much arc survives in stock weather | At 1080p and pilot zoom, a pilot can still name the bank direction as the aircraft crosses the bow |
| 3 · R4b–c | Add gust history to the sprinkler and check it at close range | Water stays continuous from nozzle to ground in shade. Color appears only on the viewing cone |
| 4 · R5–6 | Move the camera through the volume, settle transparent ordering and measure both effects on hardware | No shimmer or doubled rim. Costs meet R5b before any new player option |

## What should look convincing

- The outer red edge is clear against grey rain. Blue fades into a slightly brighter interior. No hard stripes or neon core.
- The bow breaks where sunlight or water ends. Never widen a shower to complete an arch.
- The second bow is wider, reversed and much fainter. Do not darken the sky between the bows; that band only receives less added light.
- Low sun warms the whole spectrum once. The aircraft, its lamps and its bank stay easy to read.
- From above, or through close spray, part of the bow can lie below the horizon. Only rain-sized drops get saturated color; fine mist stays neutral.

## Optical contract

These rules bind all three effects.

- **R1a–b · spectrum.** The C++ [reference](../../research/scenery/rainbow/RainbowLab.cpp) is baked into one linear lookup, 2048 samples over 0–90° and zero from 78°. It includes a 0.53° solar disc and assumes round drops. Do not blur the sun twice. [Numerical checks](../research/scenery-investigations/SC-RAINBOW-00/README.md#numerical-checks)
- **R1c · geometry.** The angle is between the ray from the **rendering eye** to the drop and the direction away from the apparent sun. The primary red edge is near 42°. Filter by pixel footprint; never widen bands to hide low resolution.
- **R1d · brightness.** One shared response scale. Keep the relative strength of the second bow fixed.
- **R2a · inputs.** Use the visible sun disc's direction and unshadowed color for the current frame. The global light can be the Moon and must not be used. Refraction is already included. Refresh after edits, restore, cuts and preset changes.
- **R2b · sunlight.** Light is tested **at the drops**, not at the observer. A shaded pilot can see a lit bow. Clouds, the storm itself and terrain can block it. Unknown cover, darkness or a missing disc gives zero. Moon, lightning and lamps never create a bow.
- **R2d · culling.** Reject a volume only when its whole cone misses the bow angles or the view. Never cull by horizon height.
- **R3 · storm.** R3c is installed: one finite volume with its own rain mask and depth clipping. R3a and R3b, the crossed-sheet alternative, are not used because the sheets overlap and overstate water. Never change baseline rain to hide a seam.
- **R4a · sprinkler placement.** Only a surveyed parcel, clear of runway, access, water, roads and fences. It stops outside its approved wind and does not collide.
- **R4b · water motion.** Under constant wind `w` with exit speed `v` and drag time `T`: `x(τ) = x0 + wτ + (v − w)T(1 − exp(−τ/T))`. Gusts need time-stamped wind history. Never apply the latest gust to the whole plume.
- **R4c · depth.** Integrate along the same ray from `max(0, t_entry)` to `min(t_exit, t_hit)`. Coverage is `1 − exp(−σL)`, applied once. Invalid depth removes the effect. Shaded water stays neutral.
- **R4d · distance.** Fade spray detail as it becomes too small to resolve. Keep the bow's angular size.

## Integration and cost

**R5a · views.** A bow depends on the eye. Keep it out of sky radiance, reflection probes, GI, shadows and ray-tracing geometry. Lake, magnifier, menu and recovery views must not show another view's bow. Check windshields, water, canopy and cloud in front of it.

**R5b · limits (proposed, not measured on target hardware).** No new full-screen pass, traced light, shadow map, viewport or per-frame allocation. Each visible effect takes one [draw allocation](../SCENERY-PLAN.md#draw-allocation).

| Case | Limit over the matching baseline at 1080p |
| --- | --- |
| Off | No draw, lookup, sampling or resident texture |
| Storm | At most one extra draw; ≤0.10 ms GPU p95 |
| Close spray | One draw; ≤0.20 ms GPU p95, including depth access |
| Combined | ≤0.05 ms CPU p95 and ≤0.25 ms GPU p95 |

**R5c · measurement.** At least five alternating pairs with off/off controls, 30 s of warm-up and 120 s runs, plus a view inside the spray. Cover RTX 3090, MacBook Air M1 and Intel integrated graphics. Noise wider than the limit leaves the gate open.

## Acceptance

R0 supplies the views. **R0a:** repeatable linear and final frames with sky, sun and camera saved. **R0b:** eye (0, 1.7, 0), aim (−6800, 1295, −8500), sun azimuth 141.340° and elevation 34.2°; the center ray is 40.976° from antisolar, and the opposite sun gives no bow. **R0c:** at least one unforced view with lit rain and a dry or shaded pair. **R0d:** an eight-metre fan at 25 m with the sun at 41.68° and at 58°.

| Test | Pass |
| --- | --- |
| R6a · geometry | Bow peak within the larger of 0.1° or one internal pixel of the reference, through roll, pitch and zoom. Red edges on the correct sides |
| R6b · light | Dry gap, shaded water, hidden sun, night, bright Moon and lightning alone add nothing. A shaded observer facing lit drops still sees a bow |
| R6c · depth | An opaque wing in front, inside and behind gives none, part and all of the effect. No outline, ghost or doubled image |
| R6d · motion | p95 error ≤5% of the reference peak in slow and fast camera moves. A visible seam or shimmer fails |
| R6e · flight | From pilot and FPV views the reviewer keeps contact and names the bank. Flight checksums match with the effect on and off |
| R6f · lifecycle | Field changes, pause, seek, restore and a stripped package leave no stale sample or resource |

A failing renderer goes back to ordinary rain and frees the effect. Promote the storm and the sprinkler separately. Wave-optics fringes for small drops and a reflected bow over the lake are later work with their own evidence.

[Art study](../../research/scenery/rainbow/Rainbow-Study.html) · [Original evidence and photographs](../research/scenery-investigations/SC-RAINBOW-00/README.md)
