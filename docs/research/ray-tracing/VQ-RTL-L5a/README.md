# VQ-RTL-L5a · Fixed irradiance volume

[Plan](../../../plans/ray-traced-realism.md) · [Run](../../../../research/performance/raytracing/realism/README.md#fixed-irradiance-volume)

Windows RTX 3090, 621.40, Vulkan Forward+, 1920×1080. The renderer used the series through solid cutouts. The GPU traced 64 directions at each of 75 probes in a 5×3×5 grid with 1 m spacing. A probe stores six directional estimates of irradiance divided by π, distance moments, position and validity in 208 bytes. Total volume storage was 15,600 bytes. Upper limits per update are 4,800 sky queries plus the short relocation tests. Gathering can use up to eight additional visibility segments per receiver.

[Closed room](volume.json) passed ten checks. At 6 cm from the middle of a 4 cm wall, unguarded interpolation leaked 0.765 linear red into a black room. Moments alone leaked the same amount at that point. Adding short probe-to-receiver queries returned zero inside and 0.814 outside against an inline value of 0.817. Fifteen probes moved off the closed partition. Light and door changes invalidated stale samples before refresh. Opening the door restored 0.145 at its centre against 0.149 inline. One interior point still received 0.022 against zero near the doorway. Checking visibility to the probe does not guarantee matching directional visibility at the receiver.

[Club pavilion](pavilion.json) passed eight checks on the 3,996-triangle procedural mesh. At overhead incidence the apron returned 0.557 against 0.570 inline and the shaded porch 0.141 against 0.137. At low incidence the forward wall overestimated red at 0.459 against 0.344. All six samples repeated exactly after restoring the overhead light.

Rows contain estimated RGB, accumulated interpolation weight and a separate 512-direction inline RGB integral. Zero weight means the receiver must use its fallback. This compute fixture measures visibility with an analytic sky and black surfaces. It excludes material bounce, final receiver composition and flight. Both samplers share the scene and lighting function, so agreement is a diagnostic. The fixture is unsuitable as the independent P2 reference.

## Snapped cascades

[Uranio](scroll.json) ran eleven synthetic states on the RTX 3060 Ti, with the H5 solid-marked renderer and Khronos synchronization validation. Nine checks passed. Each focus has a 16³ level at 1 m spacing and another at 2 m. Coincident pilot and aircraft windows referenced 7,680 unique world cells. At separation they referenced 15,360. The allocated probe pool was 3,407,872 bytes and the queue and lookup tables used another 73,728 bytes.

Each refresh updates up to 512 missing probes with 64 rays each, plus short relocation checks. With a 128-probe budget and a one-metre step both aircraft levels kept a valid result. The oldest resident sample at that step was eight ticks old (33 ms). Teleporting with no refresh withdrew both aircraft results while preserving the pilot result. A 128-probe update restored both aircraft levels. A change of light epoch discarded the old bright sample immediately. The next refresh returned 0.150 against 0.814 before the change. A 120-tick gap and a backward seek also withdrew stale data.

The GPU stores single-bounce visibility estimates. The reference scheduler uses a CPU sort and uploads the whole indirection table. It has no flight cost qualification. The light step is a synthetic discontinuity. Real strobe timing and feedback from a previous bounce remain untested. After sharing the kernel, the Windows room and pavilion probes reproduced every original row.
