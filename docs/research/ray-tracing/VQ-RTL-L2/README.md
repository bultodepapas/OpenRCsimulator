# VQ-RTL-L2 · Field reflections and diffuse light

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#field-and-diffuse-fixtures)

## Two ceiling panels

Uranio CT603, RTX 3060 Ti, driver 620.70.10, Vulkan Forward+ at 1920×1080 with 4× MSAA. The editor used Godot 4.8-beta2 through lane 0018 with the [L1 chain](../VQ-RTL-L1/README.md) and L2. [Linear RGB, analytic checks and hashes](diffuse.json)

All 27 checks passed across 16 captures. The white ceiling preserved the open sky value of 0.14233. Under the red panel, the old visibility term gave neutral 0.03015. Four diffuse rays gave (0.08594, 0.00471, 0). The largest channel error relative to open sky was 0.086%. The test changes reach through 1.5, 3, 5 and 10 m and compares half strength with the matching half-strength visibility control. An oversized plane exceeds the 16 MiB edge limit. Its colour still blocks the sky. With the field mask the panel contributes to diffuse light and stays out of ordinary occlusion.

Khronos validation with synchronization checks reported no errors in these fixtures. The L1 and N3 controls passed 42 and 33 checks. All 23 and 13 PNGs respectively matched the previous engine.

## Parked Ugly Stik

[Ten capture records](field.json) cover the noon runway at 0.2 s in inspection and pilot views. The research editor failed the native physics executable identity check and used the GDScript reference. These are still images only. The final controller also permits a diffuse-only field request. These captures used both specular and ambient samples.

The consolidated ground had one valid reflection-only span, zero emission and no sun shadow ownership. The actual ground mesh supplies intersections. Its mean grass colour omits mowing detail, soil and the bank. The enclosing sphere grew to 1,131 m. Measure culling cost before enabling it outside the experiment.

At 2.5 m the field changed 14,209 pixels by more than three RGB8 levels in the aircraft rectangle. The most visible changes were on the side and fin. The rectangle repeated exactly. Relative to that 2.5 m field image, 10, 25 and 100 m changed 754, 861 and 1,014 pixels there. The rectangle includes background. This does not establish which object a wing ray hit. Four diffuse samples showed visible grain.

Every full-scene run, including the Full control without the new bits, reported ten Vulkan synchronization hazards between buffer copies. Instance counts also varied between launches, even after pending builds reached zero. Resolve both before claiming scene parity, timing or flight acceptance. Keep the experimental features disabled by default.
