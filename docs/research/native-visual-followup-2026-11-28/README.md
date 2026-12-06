# Native visual audit: second pass — 28 November 2026

This continuation examines camera presentation, smaller aircraft effects, material boundaries, foliage, the lake bake and other vehicle families. It follows the [first audit](../native-visual-audit-2026-11-28/README.md) under [VQ-07](../../plans/advanced-graphics.md). The first pass's final evidence commit, `a46dc92c99e9ac8d7780548cb2d06139e6e3ce92`, is the immutable baseline for this pass.

Tracking: [issue #23](https://github.com/bultodepapas/OpenRCsimulator/issues/23), on [`audit/native-visual-followup-2026-11-28`](https://github.com/bultodepapas/OpenRCsimulator/tree/audit/native-visual-followup-2026-11-28). This branch is stacked on the first audit. Its three production changes are compiled project shaders. Capture orchestration is test tooling; the existing native engine host, simulation, aircraft data and 240 Hz clock retain their ownership.

## Implementation candidates

| Finding | Correction | Established source/component evidence | Native acceptance |
| --- | --- | --- | --- |
| P2-LILY | Convert the analytic world-space wave height back into the plant instance's model units before adding it to `VERTEX.y` | Stock leaf scales are 0.28–0.47 and flower scale is 1.25. Previously they multiplied the intended vertical motion by that scale. The corrected world displacement passes 240 source-bound EGL cases; 108 baseline cases fail the same independent oracle | Matched close crest/trough, calm control and existing field view, with the shipped plants and water |
| P2-RAIN | Use the magnitude of the vertical projection coefficient in the streak's pixel-width floor | The pinned normal-camera shader paths flip projection Y on both renderers. At 12 m, 50° vertical FOV and 1080p, the baseline nominal width is 0.869 px; the intended floor is 1.6 px. Forty-eight arithmetic cases pass, with eight baseline counterexamples | Actual medium rain volume, isolated 3 m/12 m streaks and rain-off control; exact-zero clipping is qualified separately below |
| P2-ROTOR | Differentiate the projected rotor centerline with respect to angle, including perspective division, for angular pixel coverage | The old estimate uses the radial direction. A 40×8 px projected ring gives about 0.4/10 px at the two principal angles instead of the intended 2/2 px. The exact quotient derivative passes 533 cases, including fitted main/tail radii, off-axis perspective, orthographic projections and both projection signs | Stopped shallow/face-on/off-axis views, signed shutter traces and the reverse side, using the production annular meshes |

The three shader suites, across two probe executables, total **821 cases**, not 821 scenes. They execute extracted shader arithmetic inside an EGL fragment wrapper. The independent verifier separately recomputed the expected world displacement and projected derivatives, checked production SHA-256 values and reviewed the integrated changes. Native images and timings are recorded separately; the initial source commit does not establish their outcome.

The lily correction preserves the builder's intentional 35 mm leaf and 50 mm flower offsets. It assumes the actual upright, positive-scale instance contract and does not assert exact contact with the piecewise-linear water mesh. The rain correction retains the current distance approximation and may increase fragment coverage. The rotor correction retains radial widening, brightness compensation, side visibility, shutter direction, overlap and the one-pixel-per-radian lower bound. It adds vertex arithmetic; its GPU cost must be measured.

### Rain: remove invisible work before accepting the cost

The initial width-only native runs restored the distant streak on both renderers while leaving the near and rain-off controls pixel-identical. They also recorded lower software throughput in both order pairs: −0.01%/−1.78% on OpenGL and −1.18%/−6.09% on Vulkan. Within-job baseline variation was substantial, so neither an exact cost attribution nor performance parity follows.

Independent enumeration of the retained 4,032-streak volume found **1,811 exactly zero-fade instances**. Their 192 viewport-intersecting quads account for 34.1% of summed projected rain-quad area before overlap or MSAA. The shader now clips all four vertices of an exactly zero-fade instance to a finite position outside `x = w`. Every positive-fade expression and the complete fragment stage retain their values. This removes a concrete opportunity for invisible raster work; the screen copy, mip generation, submitted vertices and draw calls remain.

The [full vertex-stage probe](../../../research/performance/native_visual_audit/rain_fade_probe.py) compiles the shipped helper and vertex bodies under OpenGL transform feedback, with rasterization disabled. Across 48 scenario/projection combinations and **76,960 vertices**, all 47,872 positive-fade clip/fade/UV records match the width-only comparator bit for bit, and all 29,088 zero-fade records are finite and outside the clip volume. Boundary cases preserve positive fade as small as `3.29e-15`; an epsilon-culling mutation is rejected. These counts are separate from the earlier 821 component cases and are not screenshots or timing samples.

Native acceptance compares the final rain shader both against the original baseline and against frozen width-only `7e7645d89dde8ca754f24911e101b7eaafe82252`. Each comparison has its own same-worker A/B/B/A sequence. The width-only comparison requires all four views to remain exactly pixel-identical across all four processes before it can pass. Its performance result remains pending until the hosted output is independently reviewed.

## Wider findings

These findings have reproducible source or geometry evidence. None of the descriptions below is a claim that the corresponding artifact has been seen in a captured game frame. Their proposed corrections need separate production-boundary and native acceptance work.

| Area | Independently checked evidence | Next implementation and acceptance |
| --- | --- | --- |
| Hedge culling | Camera-facing opaque atlas texels can extend about 1.190 m beyond the static aggregate bounds in a stock hedge | Supply yaw-independent bounds in the builder; inspect grazing-frustum motion and counters before claiming that popping is fixed |
| Stars and Moon | A shipped catalog star lies inside the simulator’s computed lunar disc for an accepted date/location; the additive star shader has no lunar occultation mask | Share the actual displayed Moon geometry with the star path; verify illuminated and dark hemispheres, horizon and Moon-off controls |
| Orthographic LEDs | Perspective-style view vectors produce different one-sided visibility for parallel rays in the existing orthographic inspection fixtures | Respect the projection mode. No normal player-camera route has been established for this issue |
| Barrier normal maps | The first stock octagonal bevel has `dot(N,T) = 0.7071`; the native material uses that skew frame | Orthogonalize after both UV projections, preserving texture placement; compare bevel, flat and pilot views |
| Pavilion flowers | Mipmapped shader sampling conflicts with source sidecars that disable mip generation; the pinned importer can rewrite this after 3D detection | Runtime absence of mips is conditional. Inspect the actual resources and decoded red-channel mask, then compare coverage-preserving masks with subpixel pans and supersampling |
| Profile smoke | Encoded midtone swatches enter Forward+ linear albedo without the material's sRGB decode flag: `#808080` supplies 0.502 instead of 0.216 | Fix the material boundary and check both renderers, gray/tinted swatches and authored presentation proofs. The stock near-white swatches have a smaller discrepancy |
| Impact-splatter runners | A 2D transform's z-axis column supplies zero positional phase, so equal-growth impact runners share the same normalized meander | Use a defined deterministic positional phase; qualify resize behavior and fixed-seed repeatability |
| Pilot magnifier | At 89° elevation due north, its screen-up vector opposes the main view's; the same case due east differs by 90° | Preserve the main camera's final screen orientation while retargeting the inset; test overhead passes, smoothing and horizon bias |
| Multirotor pilot camera | Within 2.563° of vertical, it retains its previous aim after moving to the pilot eye; a chase-to-pilot overhead witness is 98.531° off target | Reuse a continuous pole fallback; check view switching and crossings at multiple presentation rates |
| Lake-bank cloud shade | A controlled cloud density of 0.8 and strength 0.22 gives direct-light transmission 0.824 on the field, while the adjacent bank has no such factor | Register the bank as a cloud receiver and preserve its own lighting model; compare normalized direct-only response, cloud-off and local-light controls |
| Baked water topology | The shipped 19,008-triangle sheet has 296 hanging vertices on 264 interior coarse edges. Stock waves separate the two sides by up to 6.856 mm over the sampled four-second cycle | Repair the shared mesh generator used by the bake and runtime fallback, regenerate the resource and source stamp, then verify shoreline, displacement and native grazing motion |
| Blimp field wind | The selectable stock 3 m/s preset reaches simulation/HUD, while the scene publishes zero to the field; the windsock model's settled inflation is therefore 0 instead of 0.389. The default preset is calm | Cache the same detached wind at successful start/restart and update the presentation boundary; compare calm/windy native views and pause behavior |
| Blimp propellers | Opaque blades remain at operating speeds. Accepted normalized motor state `n = 0.25` maps to 1,800 visual rpm; at exactly 30 fps, its pose repeats once per frame and the auxiliary disc is transparent | Adapt existing coverage-based blur to all four shaft axes and skins; qualify stopped/reverse motion and fixed-cadence phase controls. This is a presentation-speed witness, not measured physical shaft RPM |

Source-supported opportunities outside the three shaders remain deferred. This avoids adding an unmeasured change to camera orchestration, material import, mesh baking or another vehicle's presentation under a shader-only comparison. The [independent ledger](independent-review.json) owns the exact dispositions, rejected extrapolations and source references.

## Reproduction

From the repository root, with the baseline commit available:

```sh
python3 research/performance/native_visual_audit/displacement_width_probe.py --out tmp/followup-displacement-width-new.json
python3 research/performance/native_visual_audit/projected_arc_probe.py --out tmp/followup-rotor-new.json
python3 research/performance/native_visual_audit/rain_fade_probe.py --out tmp/followup-rain-fade-new.json
python3 research/performance/native_visual_audit/followup_capture.py --plan --renderer gl_compatibility --workload lily --out /tmp/followup-plan-new
```

The [all-component capture](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46191456008) runs six isolated jobs: three workloads on OpenGL Compatibility and Vulkan Forward+. The [workflow](../../../.github/workflows/native-visual-followup.yml) scopes subsequent pushes to the new rain change, with original and width-only comparisons; manual dispatch retains all three workloads. Each uses the checksum-verified pinned `4.8.beta2.official.cafc17a19` executable, Mesa software rendering, 1920×1080 output, four-sample MSAA, medium detail and two Mesa worker threads. The workflow leaves the prior campaign and ordinary CI gates unchanged.

The [fixture](../../../research/performance/native_visual_audit/capture_followup.gd) uses the real field/plant, lens-stack and rotor builders. It supplies 15 held-state views per renderer. Rain's checkerboard is an explicit component test background. The rotor fixture uses stock fitted dimensions without a complete aircraft. Each A/B/B/A workload uses four separate natural process exits on the same worker. It restores the named benchmark state, warms up for at least 60 draws and three seconds, records 31 intervals and excludes the first interval in reduction. Image readback is outside the timed loop.

The harness checks actual shader identities, geometry counts, expected view roster, camera/settings equality, process completion, logs, source restoration and PNG hashes. It records actual CPU model/core count, OS, renderer and checked process CPU/RSS samples. Viewport GPU-query age remains unverified. These are software component timings, not physical-GPU or whole-flight FPS results. Engine allocation totals are not measured physical VRAM residency.

The [first hosted attempt](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46189189351) stopped both rotor jobs at the baseline image guard: `rotor_shallow_p0`, `rotor_offaxis` and `rotor_backside` contained only the background, while the four other rotor controls rendered. Two independent triangle/projection reconstructions predict that the old angular footprint misses the pixel centres in those exact states. The guard now retains only those named baseline dropouts, requires the same background as the positive controls, rejects every blank candidate, and requires exact within-variant repeatability. The fixture and all three production shaders are unchanged by this evidence-handling correction. Failed-attempt artifacts remain evidence; they do not qualify a completed A/B/B/A comparison.

The local pinned-engine fixture parse completed naturally with zero errors or warnings. Surfaceless component probes and source review are available locally; this host does not supply a usable native drawing display or physical GPU. Native campaign results will be appended after the hosted artifacts have been validated.

## Review coverage

All ten requested roles were run again in bounded batches with `gpt-6.2-astra` and ultra reasoning: art/reference, native architecture, shader mathematics, lighting, PBR/imports, reflections/water, atmosphere/VFX, aviation, GPU/performance and independent verification. The verifier checked every reported issue, including conditional importer behavior and camera claims, and reviewed the three integrated shader bytes independently of their authors.

[Primary research and design rationale](research.md) links the findings to projection mathematics, watertight tessellation, real wind cues and camera-relative aircraft readability. Techniques are adapted to the existing project; no external game or engine code was copied into production.
