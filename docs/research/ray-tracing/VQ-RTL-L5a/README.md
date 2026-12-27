# VQ-RTL-L5a · Fixed irradiance volume

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Run](../../../../research/performance/raytracing/realism/README.md#fixed-irradiance-volume)

Windows RTX 3090, 621.40, Vulkan Forward+, 1920×1080. The renderer used the series through solid cutouts. The GPU traced 64 directions at each of 75 probes in a 5×3×5 grid with 1 m spacing. A probe stores six directional estimates of irradiance divided by π, distance moments, position and validity in 208 bytes. Total volume storage was 15,600 bytes. Upper limits per update are 4,800 sky queries plus the short relocation tests. Gathering can use up to eight additional visibility segments per receiver.

[Closed room](volume.json) passed ten checks. At 6 cm from the middle of a 4 cm wall, unguarded interpolation leaked 0.765 linear red into a black room. Moments alone leaked the same amount at that point. Adding short probe-to-receiver queries returned zero inside and 0.814 outside against an inline value of 0.817. Fifteen probes moved off the closed partition. Light and door changes invalidated stale samples before refresh. Opening the door restored 0.145 at its centre against 0.149 inline. One interior point still received 0.022 against zero near the doorway. Checking visibility to the probe does not guarantee matching directional visibility at the receiver.

[Club pavilion](pavilion.json) passed eight checks on the 3,996-triangle procedural mesh. At overhead incidence the apron returned 0.557 against 0.570 inline and the shaded porch 0.141 against 0.137. At low incidence the forward wall overestimated red at 0.459 against 0.344. All six samples repeated exactly after restoring the overhead light.

Rows contain estimated RGB, accumulated interpolation weight and a separate 512-direction inline RGB integral. Zero weight means the receiver must use its fallback. This compute fixture measures visibility with an analytic sky and black surfaces. It excludes material bounce, final receiver composition and flight. Both samplers share the scene and lighting function, so agreement is a diagnostic. The fixture is unsuitable as the independent P2 reference.

## Snapped cascades

[Uranio](scroll.json) ran eleven synthetic states on the RTX 3060 Ti, with the H5 solid-marked renderer and Khronos synchronization validation. Nine checks passed. Each focus has a 16³ level at 1 m spacing and another at 2 m. Coincident pilot and aircraft windows referenced 7,680 unique world cells. At separation they referenced 15,360. The allocated probe pool was 3,407,872 bytes and the queue and lookup tables used another 73,728 bytes.

Each refresh updates up to 512 missing probes with 64 rays each, plus short relocation checks. With a 128-probe budget and a one-metre step both aircraft levels kept a valid result. The oldest resident sample at that step was eight ticks old (33 ms). Teleporting with no refresh withdrew both aircraft results while preserving the pilot result. A 128-probe update restored both aircraft levels. A change of light epoch discarded the old bright sample immediately. The next refresh returned 0.150 against 0.814 before the change. A 120-tick gap and a backward seek also withdrew stale data.

The GPU stores single-bounce visibility estimates. The reference scheduler uses a CPU sort and uploads the whole indirection table. It has no flight cost qualification. The light step is a synthetic discontinuity. Real strobe timing and feedback from a previous bounce remain untested. After sharing the kernel, the Windows room and pavilion probes reproduced every original row.

## Stik replay

[GPU reports](stik.json) · [Run](../../../../research/performance/raytracing/realism/README.md#flight-irradiance)

On Uranio the RTX 3060 Ti sampled the published flight geometry after each draw at 1080p 4×. The probes now include the reflection field in diffuse rays. A mask-1 pilot run that omitted it saw only 5.3% cosine-weighted hits under the airborne Stik, against 81.7% with the field. Only the aircraft contact queries retain mask 1. At each accepted pose a shot from above and below the model origin selects two surfaces within the caster bounds. The pilot uses two free reference cards.

All three noon arms reproduced the uninstrumented combined High PNGs at five sampled poses and matched the same 481 native states. The primary and secondary references agreed between arms at all 121 draws. Each arm updated 15,872 probes with 64 directions apiece. No active sample exceeded 116 ticks (483 ms). Removing cells in the moving aircraft bounds invalidated 962 samples. Favouring terrain in the 2 m grid shifted work within the same limit.

| Underside, 2 m grid | Prior coverage | Prior RMS | Open sky RMS |
| --- | ---: | ---: | ---: |
| Reuse | 12.88% | 0.001933 | 0.002498 |
| Swept bounds | 12.01% | 0.001908 | 0.002498 |
| Swept with ground priority | 57.89% | 0.001880 | 0.002498 |

Coverage is cosine-weighted among hits with a known face. There were 117 valid underside draws. The face estimate missed 2.56% of the hit weight. Prior coverage rose by 45.88 points over the swept policy, but the RMS change was smaller than the 0.000058 difference between 128 and 256 reference directions. The pilot’s downward card at 1 m spacing improved from 0.01055 open to 0.00272 with ground priority.

**Runway comparison failed.** All 961 states, 241 primary integrals and caster contacts matched at 08:00. Up to 62 display pixels changed in a saved frame. Differences included the landing gear region. Secondary reference luminance differed by up to 0.000141 and resolved face weight by 0.00932. Retain these runs only for diagnosis. The four room, pavilion, scrolling and bounce fixtures passed 33 checks on the shared kernel under Khronos synchronization validation.

Use L2 in flight. Swept bounds cover nearby probes and relocation, leaving distant dynamic shadows exposed to age error. This test uses a diagnostic sky, opaque intersections and the packed colour fallback. It measures neither the final image contribution nor real-time cost.
