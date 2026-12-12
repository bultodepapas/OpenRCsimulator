# VQ-RT-S1 probe: ray-traced composite against the shadow map — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#62-shadows-on-the-official-engine) · [F6 ledger](../VQ-RT-F6/README.md) · [Fixtures](../../../../research/performance/raytracing/README.md)

**Result:** seam A2 works on the official engine under 4× MSAA. A compute pass after the transparent pass puts a ray-traced aircraft shadow on every surface in view, in the place and with the darkness of the engine's own shadow map, and keeps its shape at a height where the shadow map breaks down. This is a probe in a small test scene, not the game: nothing is wired into flight, settings or the projected cue yet.

![Shadow map on the left, ray-traced composite on the right](native-vs-composite.jpg)

| Identity | Value |
| --- | --- |
| Engine and device | Godot `4.8.beta2.official.cafc17a19`; NVIDIA GeForce RTX 3060 Ti, driver 620.70.10; Forward+ on Vulkan; 1920×1080 |
| Effect | [`shadow_composite.gd`](../../../../app/render/ray_tracing/shadow_composite.gd), 16 samples, bounds early-out, through [`scene_registry.gd`](../../../../app/render/ray_tracing/scene_registry.gd) |
| Probe | [`s1_composite_probe.gd`](../../../../research/performance/raytracing/s1_composite_probe.gd): ground plane, a box and a tilted slab under the aircraft, procedural sky, one directional light with a 0.53° disc |
| Method | The same view is captured without an aircraft shadow, with the shadow map only, with the composite only, with both and as raw visibility. The shadow-map capture is the reference. |
| Kept here | Five probe reports, one receipt, two comparison sheets and one raw-visibility crop |

## Measurements

Shadow masks are the pixels at least 8% darker than the capture without an aircraft shadow. Ratios are linear luminance in the shared umbra divided by the unshadowed value.

| Case | Mask overlap (IoU) | Shadow-map only | Composite only | Umbra ratio, shadow map | Umbra ratio, composite |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik at 6 m, 4× MSAA | 0.77 | 1,927 px | 1,161 px | 0.34 | 0.37 |
| Ugly Stik at 6 m, MSAA off | 0.77 | 1,932 px | 1,183 px | 0.34 | 0.37 |
| P-51D at 6 m, 4× MSAA | 0.92 | 2,102 px | 483 px | 0.29 | 0.32 |
| Ugly Stik at 20 m, 4× MSAA | 0.51 | 11,392 px | 1,397 px | 0.46 | 0.59 |

## Findings

1. **Position and shape agree with the shadow map** on the ground, on the top and side of the box and on the tilted slab. The depth reconstruction, the camera transform and the sun direction need no correction.
2. **MSAA makes no measurable difference** to the composite: 4× and off give the same overlap and darkness. The effect runs after the transparent pass on the resolved colour and depth.
3. **At 20 m the shadow map is the wrong reference.** Its filter spreads the shadow into a grainy patch of 11,392 extra pixels with no recognisable outline. The ray-traced shadow keeps the outline with a penumbra of the computed width. The low overlap in that row measures the shadow map's error.
4. **A fixed darkening factor is not enough.** The first version removed the same fraction of colour everywhere and came out neutral grey and too dark on faces turned away from the sun. The effect now models a diffuse surface lit by ambient light plus the sun: it keeps `(1 + k·f·v) / (1 + k·f)` of each colour channel, where `k` is direct sun over ambient light for that channel, `f` the cosine between the surface and the sun, and `v` the traced visibility. With `k` taken from the flat ground, umbra darkness is within 9–11% of the shadow map on all faces and the blue cast of the shadow is kept.
5. **`k` has to come from the lighting state in the game.** The probe calibrates it from the shadow-map capture, which fails when that capture has no clean umbra, as at 20 m.
6. **Self-shadowing is clean in a close view.** With the aircraft parked on the box and the camera 5 m away, the composite shadows the fuselage under the wing and the tail with no acne on lit surfaces. In the same view the shadow map shows stippling on the tail boom and stair-stepped edges on the box. One static pose each for the Ugly Stik and the P-51D; no motion and no distant view.

   ![Close view: shadow map on the left, ray-traced composite on the right](self-shadow-native-vs-composite.jpg)

7. **Known limits of this seam, unchanged:** specular highlights, emission and other lights inside the shadow are scaled with the diffuse light; a transparent surface drawn over a shadowed pixel is darkened with it; a silhouette pixel under MSAA takes the shadow of its resolved depth.

## In the game

The same day the effect was wired into the flight behind a developer argument, `--rt=aircraft_shadows`, through [`controller.gd`](../../../../app/render/ray_tracing/controller.gd). Players see no change.

![Club field: shadow map on the left, ray-traced composite on the right](in-game-club-stik.jpg)

- The controller binds the aircraft at flight load, rebuilds the TLAS before every frame is drawn, and takes the aircraft out of the shadow maps only after the composite has traced two frames. In the capture it owned 128 meshes through 6 instances of the Ugly Stik's 7 casters.
- It stands down with the reason `native_shadows_inactive` when the sun is not casting, restores the cast settings before the shadow cue rebinds or the wreck is built, and suppresses the projected Sun cue only while it owns the aircraft.
- **The light balance had to be fitted.** The game's ambient light comes from the sky, so there is no single ambient colour to read. The balance is now estimated from the atmosphere's horizon and zenith colours with a share of 0.77, fitted so the umbra matches the shadow map on the Club field at the default daytime sky: sRGB (0.184, 0.176, 0.104) against (0.185, 0.170, 0.107). Other skies, times of day and fields are not checked.
- The capture is tonemapped, so ratios measured on screen are not linear ratios. The first estimate ignored this and came out too dark.
- Captured through the game's own capture mode on the test host, Forward+ at 1920×1080 with native shadows enabled, official engine.

Not done in the game: any setting, admission check or telemetry; the magnifier inset and the lake reflection, where the aircraft now casts no shadow while owned; aircraft drawn through the flight shell; motion; frame cost.

## What this does not show

- No flight, no real field, no terrain shader, vegetation or water as receivers.
- No interaction with the projected cue or with the shadow map of the same aircraft; the "both" capture simply shows the two shadows doubled.
- No frame cost of the composite in the game. [F6](../VQ-RT-F6/README.md) measured the tracing alone.
- No motion: one static pose per capture.
- Self-shadowing in motion or at a distance, where the footprint-scaled ray offset matters most.
