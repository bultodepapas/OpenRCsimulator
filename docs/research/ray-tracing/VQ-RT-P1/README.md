# VQ-RT-P1: NVIDIA fork path tracer, first look — 11 December 2026

[Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [NVIDIA lane for Windows](../../../../tools/graphics/native/README.md) · [Probe](../../../../research/performance/raytracing/p1_pathtrace_probe.gd)

**Result:** the fork's path tracer runs on the Linux RTX 3060 Ti and renders the game's aircraft with reflections and exact shadows. It does not render the game: the ground, grass, sky, trees and buildings are missing, because the game's own shaders fail to compile as ray-tracing hit shaders. **Decision, delegated to the lead by the owner on 2026-12-11: stop the path-traced mode.** The hybrid tiers inside the project's own engine patches stay the product path, including the top tier.

This is a Linux look without DLSS. The Windows trial with Ray Reconstruction on the RTX 3090 is still open, but it cannot change the coverage finding.

| Identity | Value |
| --- | --- |
| Engine | `https://github.com/NVIDIA-RTX/godot` at `135dff3887a3d2ccf45cafbd9bdffa7b718e1e76`, the commit the Windows NVIDIA lane pins; no local patches; `scons platform=linuxbsd target=editor accesskit=no use_streamline=no`; built in 18 minutes; reports `4.8.dev.custom_build.135dff388` |
| Device | NVIDIA GeForce RTX 3060 Ti, driver 620.70.10, Forward+ on Vulkan, 1920×1080 |
| Project | A copy of the application at the lane's base revision, imported by the fork with no script error |

## What the fork offers

- The path tracer is compiled in by default and selected at run time with `Environment.pathtracing_enabled`. It replaces rasterized lighting; shadow maps and the screen-space effects are bypassed.
- `Environment` members found on this build: `pathtracing_samples_per_pixel` (1), `pathtracing_max_bounces` (3), `pathtracing_denoiser` (1, DLSS Ray Reconstruction; 0 is none) and `pathtracing_debug_mode`.
- Streamline, and with it DLSS and Ray Reconstruction, is built on Windows only. On Linux there is no denoiser.

## Probe scene

Ugly Stik, a plain ground, a red wall and a glossy panel under a procedural sky; 4 samples per pixel, 3 bounces, no denoiser. Left rasterized, right path traced:

![Rasterized and path-traced probe scene](probe-raster-vs-pathtraced.jpg)

- The aircraft renders with its paint, markings and engine. Its materials are the engine's standard material.
- The glossy panel reflects the wall and the aircraft, and shadows are exact down to the wheels. The rasterized side has neither reflection.
- The image is grainy, as expected without a denoiser or accumulation.
- The probe's frame times were capped by the display and say nothing about cost. [Report](probe.json).

## The game

Club field, same fork, path tracing switched on through a hook in the test host's copy of the flight scene:

- The aircraft renders. The ground, the grass, the sky, the tree line and the buildings are missing; the frame is the background colour with the aircraft and a few distant objects.
- The engine reports 25 hit-shader groups that failed to compile and dumps them. It prints no compiler message, even with `--verbose`.
- Of the 25 dumped shaders, 16 use screen-space derivatives (`dFdx`, `dFdy`), 14 use `fwidth` and 10 use `discard`. None of these exist in a closest-hit shader. That is the likely cause; it was not confirmed with a compiler.
- No capture was kept, because the frame shows no scene.

## What it would take

Every custom spatial shader of the game would need a variant without derivatives and `discard`, or the fork would need to supply ray-differential replacements. The sky is a custom shader too. That is a rewrite of the game's look for one vendor's engine fork, with a closed denoiser that already has a preset problem on the RTX 3090. The step's own decision was stop or continue on whether the game's content renders at all; it does not. The [risk table](../../../plans/optional-ray-tracing.md#9-risks-and-stop-rules) allows a smaller ladder.

## Not done

- No Windows run, no Ray Reconstruction, no cost measurement.
- The fork's branch tip (`nvidia-pt-dlss`, November 2026) was not tried; it may handle derivatives differently.
- The fork also has a ray-query shadow mode for the path tracer (`rendering/pathtracing/use_simple_shadows`). Whether its acceleration structures can serve the plan's hybrid tiers on that fork was not examined.
