# VQ-RTL-L3a · What the wing reflects

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#reflection-identity) · [Capture records](classes.json)

Uranio RTX 3060 Ti, driver 620.70.10, Vulkan Forward+, 1920×1080, 4× MSAA. Lane 0018 with the research chain through A4, the graph dependency and L3a, without H2b/H3. The underside capture also included L4 with its lake bit disabled. The installed layout was the electric Stik in Club Regatta paint with fuselage cargo. The ordinary field PNG still matched the [seeded control](../VQ-RTL-A4/README.md). Khronos synchronization validation reported no errors.

The first committed specular hit reads the actual TLAS mask. Red means solid geometry, green means reflection-only geometry and blue means coverage. Only the ground used the reflection-only mask in these runs. Dimmer colours indicate missing face data. Misses and ineligible lit surfaces stay black. Background sky, fog and HUD are still visible.

At 2.5 m the side and tail reflect the field. The [parked view](id-base.jpg) contains 14,151 green pixels in the aircraft rectangle, versus zero without the ground. At 10, 25 and 100 m the counts are 14,495, 14,562 and 14,590. The [view from below](under-rt.jpg) confirms that the wing underside also sees the field. The top of the wing faces the sky. A longer range alone cannot produce a field reflection on every part of the film.

Counts use the original PNG and require one channel to exceed both others by more than 70 RGB8 levels. The JPEGs are half-size previews of OpenRC captures. The rectangular counts are descriptive and can include other objects. Coverage rays, scene membership past the frustum, motion and GPU cost still need independent tests. The parked control ran with reference physics. The underside is a synthetic pose.
