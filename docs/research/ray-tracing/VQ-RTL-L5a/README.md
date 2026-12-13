# VQ-RTL-L5a · Fixed irradiance volume

[Plan](../../../plans/ray-traced-realism.md) · [Run](../../../../research/performance/raytracing/realism/README.md#fixed-irradiance-volume)

Windows RTX 3090, 621.40, Vulkan Forward+, 1920×1080. The renderer used the series through solid cutouts. The GPU traced 64 directions at each of 75 probes in a 5×3×5 grid with 1 m spacing. A probe stores six directional estimates of irradiance divided by π, distance moments, position and validity in 208 bytes. Total volume storage was 15,600 bytes. Upper limits per update are 4,800 sky queries plus the short relocation tests. Gathering can use up to eight additional visibility segments per receiver.

[Closed room](volume.json) passed ten checks. At 6 cm from the middle of a 4 cm wall, unguarded interpolation leaked 0.765 linear red into a black room. Moments alone leaked the same amount at that point. Adding short probe-to-receiver queries returned zero inside and 0.814 outside against an inline value of 0.817. Fifteen probes moved off the closed partition. Light and door changes invalidated stale samples before refresh. Opening the door restored 0.145 at its centre against 0.149 inline. One interior point still received 0.022 against zero near the doorway. Checking visibility to the probe does not guarantee matching directional visibility at the receiver.

[Club pavilion](pavilion.json) passed eight checks on the 3,996-triangle procedural mesh. At overhead incidence the apron returned 0.557 against 0.570 inline and the shaded porch 0.141 against 0.137. At low incidence the forward wall overestimated red at 0.459 against 0.344. All six samples repeated exactly after restoring the overhead light.

Rows contain estimated RGB, accumulated interpolation weight and a separate 512-direction inline RGB integral. Zero weight means the receiver must use its fallback. This compute fixture measures visibility with an analytic sky and black surfaces. It excludes material bounce, final receiver composition and flight. Both samplers share the scene and lighting function, so agreement is a diagnostic. The fixture is unsuitable as the independent P2 reference.
