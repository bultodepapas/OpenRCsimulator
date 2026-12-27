# VQ-RTL-A4 · Directional sky and scene repeatability

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#directional-sky-and-copy-synchronization)

## Directional sky

Windows RTX 3090, Forward+ Vulkan at 1920×1080 with 4× MSAA, lane 0018 with research patches through A4, the buffer dependency and H2b. All [18 linear checks](sky.json) passed. A vertical card receives equal green ground and blue sky. Tilting the shading normal clips part of the lobe below the geometric face. Keeping those zero contributions in the denominator preserves the expected 90% total. The geometric face still controls the ray origin.

For the central 1400×600 pixels starting at (200, 200), four samples gave a green RGB8 standard deviation of 13.43. Sharing incident light reduced it to 6.44. Sixteen samples gave 1.71. Disabling sharing restored the exact raw PNG. These display statistics describe grain on one flat receiver. Two different emitters at the same distance can still bleed across a quad. Test edges and motion before considering a preset.

## Buffer copies and the Club visit

Uranio RTX 3060 Ti, Vulkan at 1920×1080, lane 0018 with L2, A4 and the buffer dependency. A graph reset clears the last write command. Reusing a buffer as a copy destination in the following graph now preserves the dependency on earlier writes. The [L2 control](../VQ-RTL-L2/README.md) reported ten hazards. Khronos synchronization validation reported zero in the five unseeded repeats, [six seeded captures and four regressions](seeded.json). This renderer-wide change still needs cost measurements including lane Off.

The Club chooses a new parked aircraft and equipment on each visit. Pinning the visit selected the same electric Stik in every run. The Full control had 559 instances. Adding the field brought all five other captures to 560, with 446 lit spans. The two field-only PNGs matched byte for byte. The 16 MiB limit still leaves some surfaces on packed colour. These captures used the GDScript reference after the native executable identity check declined the custom editor. The seeded series predates the capture manifest change and records the parked model from the controller log.
