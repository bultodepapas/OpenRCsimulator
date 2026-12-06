# Recovered review transcript

Original author working notes captured before the temporary filesystem reset. Terminal output was bounded. Where a truncation marker occurs this is a partial transcript. Use the author's original if recovered. Source paths, hash verification limits and unverified claims remain as recorded.

Warning: truncated output (original token count: 2522)
Total output lines: 52

# Native rendering architecture review, 29 November 2026

Role 2. Requested configuration: GPT-6.2 Astra, ultra reasoning. Reviewed the merge of the prior audit and main at `33d3947a3` (parents `a46dc92c9`, `d57e8b44c`) and the follow-up integration at `1d93f9075` (second parent `db992f9da`). This review used source, a binary32 reproduction, and primary references. No engine, device, or remote session ran for this role.

## A pre-existing rain clock boundary

The held rain captures support the projection and clipping changes. Moving rain at an equal simulation tick can take a different position after rendering the same interval at a different cadence.

- In normal fixed-wing flight, `app/main.gd:1528,1558,1646` passes both the accepted simulation time and the render callback's delta to the lens. `app/render/lens/lens_stack.gd:558–572,754–801` samples weather using the former and accumulates `_streak_travel` using the latter. The accumulator is a `Vector3` declared at line 156 and reset at line 248. The 50,000 m rebase threshold is at line 31. `app/render/lens/rain_streaks.gdshader:39–48` multiplies this uniform by each streak's fixed jitter before wrapping its position. These source expressions predate the follow-up.
- A stock prestorm supplies 1.6 mm/h. At the upper 1.55 burst multiplier, the model returns at most 1.507495604 m/s, below the 2 m/s lower bound applied before multiplication by 2.6. With calm horizontal wind the vertical travel therefore accumulates at exactly the same nominal 5.2 m/s throughout. Source: `app/render/lens/rain_model.gd:11–29,54–58,82–90`, `app/render/lens/lens_stack.gd:45,766–774`. The policy at `app/project.godot:54–55` gives 240 ticks/s and allows 12 ticks/frame. Uniform 30 and 120 FPS require 8 and 2 ticks per frame, respectively.
- A 600 s binary32 integration from zero yields **−3120.11181640625 m** at 30 FPS and **−3117.095703125 m** at 120 FPS, a **3.01611328125 m difference in the travel uniform**, before wrapping and per-instance jitter, at accepted tick 144,000. This is a numerical witness, not a measured displacement between two captured pixels. Identical constant drift in double precision gives approximately −3120 m at either cadence. The existing capture at `research/performance/native_visual_audit/capture_followup.gd:309–336` records the uniform and intentionally holds delta at zero. Held-scene evidence remains valid within that scope.
- If deterministic moving rain is pursued, own accumulated travel at a presentation-side accepted-tick boundary with double scalar components, writing the vector uniform only for drawing. Preserve integration of changing wind and rain speed. Merely multiplying the most recent velocity by absolute time would introduce discontinuities. A floating-point width change alone would reduce rounding but leave cadence-dependent sampling of changing winds. Qualify positive-rain 30/60/120 FPS and irregular frame partitions at shared ticks, pause/held frames, resets, weather transitions and the rare rebase. This is host work outside the shader-only change set.

Independent recurrence reproduction (Python standard library, no engine):

```python
from ctypes import c_float

for fps in (30, 120):
    rate = c_float(-5.2).value
    dt = c_float(1.0 / fps).value
    step = c_float(rate * dt).value
    travel = 0.0
    for _ in range(600 * fps):
        travel = c_float(travel + step).value
    print(fps, travel)
```

The official Vector3 documentation specifies the default binary32 coordinate type, and the scheduling documentation specifies the render callback's cadence. The IEEE arithmetic discussion explains why a different number of rounded additions can yield a different result. [Vector3](https://docs.godotengine.org/en/stable/classes/class_vector3.html) · [Idle and physics processing](https://docs.godotengine.org/en/stable/tutorials/scripting…572 tokens truncated…pus-primer/chapter-34-gpu-flow-control-idioms) · [Apple shader profiling](https://developer.apple.com/documentation/xcode/inspecting-shaders.md)

## Current-main integration checks

The production shader list from `git diff --name-only 71306784 a46dc92c -- app` contains ten files. None of those blobs changes between `a46dc92c` and `1d93f9075`. Across all shader files the latter comparison has precisely four changed paths: main's ridge material and the three integrated follow-up shaders. The three follow-up blobs, rain LensStack owner, rotor material builder, and plant builder are identical between `db992f9da` and `1d93f9075`. Main also changed scene inputs; matching blobs does not make an earlier whole-scene capture a current-main capture.

| Current host boundary | Source check |
| --- | --- |
| Lens rain and FPV camera | `app/render/camera/camera_rig.gd:371–383` installs the final optical pose and converts a mount's horizontal FOV to the appropriate camera setting. `app/main.gd:1600–1603,1641–1646` places the camera before the lens update. The shader reads the draw's projection and viewport height at `app/render/lens/rain_streaks.gdshader:66–71`. The 1.6 px floor remains an approximation using radial distance; a wide-angle/off-axis FPV flight is an appropriate integration control. The dark exact-zero instance path emits a finite point beyond the side clip plane at lines 48–54. |
| Rotor | `app/helicopter_main.gd:362–389` supplies displayed rotor phase and speed. `app/render/rotor/heli_night_rotor.gd:62–75,86–99,114–140` uploads them, owns the 1/60 s shutter, and assigns radial vectors to its annular vertices. The shader differentiates per-pass projected centerline position with respect to sweep angle at `heli_night_rotor.gdshader:50–77`. Historical camera/phase evidence establishes component behavior. |
| Lake foliage | `app/render/lake/lake_plants.gd:89–105,115–130` builds upright instances with positive scale, custom shore distances and 35/50 mm offsets. The same coordinate and clock contract is read at `app/render/lake/lily_pad.gdshader:19–34`. `app/render/world/world.gd:1040` publishes the world shader clock, and `lake_terrain.gd:75–82` positions the receiving lake at its water level. |
| Twilight and Moon | `app/render/world/world.gd:1197–1232,1278–1287,1315–1349` uses either the ordinary interpolated Moon inputs or the frame sky; the frame sky publishes the same direction/rotation and temporarily installs visual state in the sky, then restores stepped state. Water materials watched by the probe keep the stepped cadence. `app/render/atmosphere.gd:825–843` binds the lunar inputs consumed by `app/render/sky.gdshader:61` and the audit's Moon include. |
| Other retained owners | Ground registration precedes assigning its shader at `app/render/atmosphere.gd:957–964`; `app/render/rc_ground_material.gd:4` also consumes it. Roofs remain attached by `app/scenery/building_roofs.gd:6` and `scenery.gd:42,216–218`. Both windsock fabric and its shadow mask include the shared deformation at line 4 of their shaders. The paint catalog selects the Aserradero material at `app/data/vehicle_paints.json:708–710`; its resource names the shader at line 3. The distant curtain still receives its texture at `app/render/weather/storm_bank.gd:79–82`. Main's new `rain_at` feeds `app/audio/field_audio_scene.gd:56`. The lens film material remains owned by `app/render/lens/lens_stack.gd:1070–1075`. |

The spatial API defines the per-pass viewport, projection, coordinate frames and light inputs. Vulkan places clipping before perspective division, viewport mapping and rasterization. [Shader built-ins](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html) · [Vulkan fixed-function vertex post-processing](https://docs.vulkan.org/spec/latest/chapters/vertexpostproc.html)
