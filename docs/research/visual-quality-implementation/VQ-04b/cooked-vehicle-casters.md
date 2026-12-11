# Stock vehicle projected-shadow geometry at 1080p

The Ugly Stik and ION R5 use a 256 × 256 mask to draw a moving shadow onto the ground. This trial changes the geometry submitted when that mask redraws. The source and cooked variants use the same receiver shader, mask resolution, MSAA setting, animation and redraw policy. [Renderer](../../../../app/render/projected_shadow.gd) · [Selection policy](../../../plans/shadows.md#rendering-ownership-and-limits)

| Stock visual | Rigid casters | Original triangles | Cooked triangles | Reduction per full redraw | Pack bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Jensen Das Ugly Stik .60 | 7 | 165,768 | 104,237 | 37.1% | 711,077 |
| ION R5 FPV quad | 5 | 50,212 | 44,404 | 11.6% | 299,187 |

These are bind-time totals with parked blades. Hidden blades and reused masks can reduce the work submitted on an individual frame. Comparing submitted triangles alone cannot establish frame time.

The Stik originally needed 497,304 nonindexed positions. Its cooked meshes store 54,776 positions and 312,711 16-bit indices, or 1,282,734 bytes of geometry streams versus 5,967,648 bytes. The quad goes from 1,807,632 to 548,952 bytes. These counts use the uncompressed position and index arrays. Driver allocations and peak process memory were outside this measurement.

## Isolated GPU result

Megatron CT 206 ran the frozen source snapshot `c2ed6f5014b58fdb4b5c68654377bdb3eb1e86a002722ac3406f5a95ba350fcd` on an Intel UHD Graphics 630, Mesa 25.0.7 and Godot 4.8-beta2 Compatibility/OpenGL. The output and receiver readbacks were 1920 × 1080 at 1.0 render scale. The isolated mask was 256 × 256 with 4× MSAA.

All 106 checks passed. The lowest silhouette intersection-over-union was **0.99905 for the Stik** under bank and low sun and **0.99556 for the quad** after the spinning rotors hid their blades. In both directions every covered texel was within one texel on each axis of coverage in the other mask. The largest normalized receiver difference was 0.0402% for the Stik and 0.5791% for the quad. Repeating a held pose reused the mask in both paths. Hiding the model stopped the receiver and mask draws.

Each pair used 30 warmup frames and 120 samples per arm. The second pair reversed the order. All four arms per vehicle redrew every frame and the reported primitive counts matched their bound geometry. Numbers below are per-arm medians in milliseconds. The wall interval includes the root viewport, scheduling and submission. The mask columns use Godot viewport timings, whose frame association can lag.

| Vehicle / pair | Mask GPU, full → cooked | Mask CPU, full → cooked | Wall interval, full → cooked |
| --- | ---: | ---: | ---: |
| Stik 1 | 0.919 → 0.350 | 0.197 → 0.322 | 12.17 → 13.38 |
| Stik 2 | 1.065 → 0.338 | 0.287 → 0.347 | 14.71 → 13.84 |
| Quad 1 | 0.411 → 0.291 | 0.298 → 0.553 | 13.80 → 16.98 |
| Quad 2 | 0.425 → 0.292 | 0.292 → 0.584 | 14.42 → 16.80 |

The indexed geometry reduced the reported mask GPU median in both orders. The Stik wall result changed sign with order. The quad took longer on the CPU and in wall time in both pairs. These short, forced-redraw measurements do not establish a steady flight FPS improvement.

## Production flight

On the same UHD 630, starting a fresh stock Stik flight with the cooked option selected bound all seven carriers and reported 104,237 of 165,768 triangles. The native physics backend and projected-shadow path were active at an internal and output resolution of 1920 × 1080. Manually rebinding the moving model 68 simulated seconds into a flight matched six carriers and drew 164,504 triangles. The static group's stream had changed since the neutral cook. Full-detail fallback kept the actual geometry. Restart the flight between A/B arms to compare the representation players receive at launch.

Six fresh airborne launches flew the Club Field runway circuit in pilot view with autozoom, root MSAA off, mask MSAA 4×, VSync disabled and no FPS cap. The feedback pilot targeted a 120 m radius at 20.60 m/s. Each flight warmed for 10 seconds and recorded 60 seconds of process frame intervals. Every flight completed a lap with the intended geometry and native physics. All six entered the comparison. The controller followed the same route from slightly different starting ticks. The largest paired end-position difference was 3.60 m.

| Pair and run order | Mean FPS, full → cooked | FPS change | p95 interval, full → cooked | p99 interval, full → cooked |
| --- | ---: | ---: | ---: | ---: |
| 1, full then cooked | 28.876 → 28.804 | −0.25% | 45.33 → 45.57 ms | 50.83 → 49.71 ms |
| 2, cooked then full | 28.863 → 29.200 | +1.17% | 45.38 → 45.07 ms | 49.49 → 48.98 ms |
| 3, full then cooked | 28.468 → 28.665 | +0.69% | 47.32 → 45.51 ms | 57.15 → 48.69 ms |

The arithmetic mean of the three run rates was **28.74 FPS full and 28.89 FPS cooked**. The projector redrew 1,946 times in 10,430 draws (18.7%). The gain changed sign between pairs. The final pilot-view capture looked up at the aircraft with the ground receiver outside the picture. Takeoff and taxi views can have different receiver coverage. Flight GPU timestamps were unavailable, so these are throughput and pacing observations. These measurements were taken with explicit overrides. On 11 December 2026 the owner selected both eligible stock packs for automatic use on the strength of the mask agreement and lower redraw GPU time. The flight figures above give the observed range for the Stik. A corresponding whole-flight quad gain remains unmeasured.

## Reproduction

1. Build the C++ simplifier and run the cook twice in separate directories. Compare the resulting resource hashes. The cooked files for this trial are `a625efd134c7aab12f5568a51543125ea9da5c550ff988cf054edf4ad247abe2` for the Stik and `d06cfea88f00fd6cf516061b6b8ecec08cc0eb4139b4bfd17e0e2fdb631c58c8` for the quad. [Build instructions](../../../../tools/shadows/README.md#offline-vehicle-caster-cook)
2. Run the display-backed checker on the pinned engine with `--rendering-method gl_compatibility --resolution 1920x1080 --script res://tests/check_cooked_shadow_masks.gd -- --out=<fresh-absolute-directory> --profile-frames=120`. It compares raw alpha and the actual softened receiver against a ground-only image. It exercises control deflection and rotor visibility after binding, bank under a low sun, a repeated pose and a hidden model. [Rendered checker](../../../../app/tests/check_cooked_shadow_masks.gd)
3. For a production comparison, launch the same stock flight with `OPENRC_AIRCRAFT_SHADOW_PROXY=full` and `cooked`. Record the effective projected-shadow technique and the geometry receipt. In fixed-wing flight the receipt is under `render_settings.projected_aircraft_geometry`. A parked frame, a frame reusing its mask and a frame redrawing it have different costs.

The native cook's synthetic fixture checks tiny components, inclined rods and sheets, invalid inputs and nonfinite coordinates. Headless integration checks verify bind-time bounds, moving paths, exact fallback for changed geometry and the stock vehicle entry points. An independent empty project loaded both resources and all twelve indexed meshes from a Linux PCK produced with the prepared beta2 native package manifest. [C++ fixture](../../../../tools/shadows/test_simplify_casters.py) · [Integration test](../../../../app/tests/test_cooked_shadow_caster.gd)
