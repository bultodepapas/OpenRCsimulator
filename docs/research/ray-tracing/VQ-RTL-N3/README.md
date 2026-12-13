# VQ-RTL-N3 · Tape visibility and reflections

[Windows measurements](windows.json) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#strip-emitters)

RTX 3090, Vulkan Forward+, 1920×1080, 4× MSAA. The N3 fixture passed 21 checks and N1 repeated all 32 disc checks. A thin blocker halfway between the source and receiver clips an 80 cm line. At ±30 pixels the expected unblocked fractions are 0.75 and 0.25. Four samples per pixel gave 0.745 and 0.240 for the omni, 0.745 and 0.238 for the spot. Turning the line parallel to the edge gave 1 and 0. The test reverses the axis, rejects invalid geometry and preserves zero-axis disc images.

Red, green and blue pulses reached a grass-coloured matte tile and the metal insert. The second lamp remained blocked. The visible blue reflection at the sampled centre was 160/255 with or without the spill's specular control. Shortening the trace to 0.5 m restored that control. Clearcoat and a receiver beyond the roughness cutoff retained their direct highlights. A dark pulse removed the spill and reflection.

The trial integrates **visibility** along a straight line. Direction, cone falloff, range and unblocked irradiance still use the owner's centre light. The footprint test associates reflected emission spatially. The controller requires a marked tape and falls back if another marked emitter intersects its tolerance. Changing emitter membership can lag one submission. A line disables quad sharing of specular rays for that view. Measure noise and cost before promotion. The fitted Stik exercised the controller separately in a headless Neon RGB installation. The GPU fixture uses isolated geometry.
