# UHD 630 flight GPU attribution, 10 December 2026

The [baseline tour](2026-12-10-baseline.md) showed that flight on the Intel UHD 630 host is render-bound. Flight frames took 32–35 ms, of which 23–25 ms was render. The [optimization review](../optimization-roi-review-2026-12-04.md) had not timed any render cost, so this study first read the render code and then measured each candidate on the real GPU.

## Method

Four source-read-only research helpers audited ground and vegetation, sky and shadows, aircraft and effects, and the pipeline, pause and Home. The lead verified the claims the measurements depend on, then measured on Megatron CT 206:

- **Host and renderer:** i5-10500 + UHD 630, Mesa 25.0.7, Compatibility/OpenGL, 1920×1080, 75% bilinear 3D scale, MSAA off.
- **Settings:** the player's Automatic profile (Low scene detail, Simple trees and ground, projected shadows), the default `classic` sky and `evening` time of day.
- **Measurement:** within one debug-bridge session with the simulation frozen (`render`, `ablate`, and scripted toggles through `eval`). Each toggle alternated baseline, change, baseline at least three times on 90–120 frames.
- **Why in-session:** separate runs on this shared iGPU drift by about ±5 ms. A cross-run comparison first suggested that the UI crystal glass cost 7–11 ms; the control run refuted it.

Values below are root-viewport GPU medians, except the aircraft-shadow row, which is a SubViewport and is reported as wall frame time. The two views differ (aircraft against a mostly sky background; evening sun), so compare rows only within this study.

## Where the flight frame goes (~22 ms root GPU)

| Consumer | GPU saved when removed | Source of the cost |
| --- | ---: | --- |
| Whole 3D scene at half scale (`@half_res`) | 11.7 ms (53%) | The frame is pixel-bound |
| Sky background | 5.9–6.5 ms | `sky.gdshader` runs per sky pixel. Classic clouds cost ~3 ms of this, almost all of it the thin cirrus deck (2.2–3.1 ms). Lobes ~0.5 ms; the Compatibility sRGB Newton encode ~0.6 ms; aureoles ~0 |
| Ground `Field/rough` | 2.5–4.6 ms | One 85k-triangle horizon mesh covering most of the lower screen. The unguarded `club_turf` and surface-rectangle loop in `ground.gdshader` measured ≈0 |
| Scenery | 1.9–3.1 ms | Spread over merged static cells (pylons, buildings); imported vegetation ~0.8 ms |
| HUD (`@canvas`) | 1.6–1.8 ms | Spread over the default widgets, 0.2–0.4 ms each |
| Field flood lights while ramping on at dusk | 1.0–2.2 ms | Five `SpotLight3D` at energy 0.02–0.07. At energy 0 they cost nothing; this is the legitimate dusk/night cost, not daytime waste |
| Engine smoke pools | 0.7–1.3 ms with the pools idle | `GPUParticles3D` pools stayed drawn with no live puff; proximity fade forces a depth read (0.54–0.68 ms of that) |
| Aircraft at 1.4 km | 1.1–1.6 ms | 157 unbatched draws; only the Extra uses the flight shell |
| Aircraft projected-shadow redraw | ~1.3 ms per redraw (wall) | A 165,768-triangle silhouette into a 256² target. MSAA 4x versus off made no difference. The redraw rate in normal flight is not yet measured |
| Fog, card trees, lake, ridges, countryside, stars, regional night lights, campfire | ≈0 | — |

Two candidates were tested and rejected. The cloud density early-out variants `OPENRC_CLOUD_DENSITY_BOUNDS=two_three|three` saved nothing on this GPU (−0.5 to +0.1 ms). The cloud relief off made no difference within noise.

## Implemented

Commit `aa55b59ce` and the following Settings text change:

- **Idle smoke pools are hidden.** `exhaust.gd` and `profile_smoke.gd` show a pool only while it emits or holds a live puff within its lifetime. A reset or a new pool starts hidden. The image is unchanged.
- **Low scene detail omits two measured costs.** `SceneDetail.PROFILES` gains `soft_particles` and `sky_cirrus`, both false only on Low.
  - Smoke built on Low draws hard-edged billboards without the depth read.
  - The classic sky's cirrus strength is 0 on Low, and `SkyMirror` reads the same uniform.
  - Medium and above are unchanged. Automatic already selects Low on the UHD 630.
- **The Settings tooltip says so.** "Scene detail" adds one line in all eight catalogs.

Verification: [`test_render_low_end_costs.gd`](../../../app/tests/test_render_low_end_costs.gd) (20 checks), plus 28 smoke/scene-detail and 71 sky/atmosphere suites, and the Settings and language suites. Presentation identity pins were regenerated for the two smoke sources. On Megatron the patched build showed cirrus 0 on Low, the idle show-smoke pool hidden, the running glow exhaust drawn without proximity fade, and no engine errors.

Expected effect on Low, from the A/B rows above:
- about 2.5 ms with the default classic sky;
- about 1 ms while a smoke pool is idle (Megatron only; Primis measured ≈0, see below);
- about 0.6 ms while smoke is drawn (Megatron only).

These are UHD 630 headless-compositor measurements, not a complete-route FPS claim.

The [Primis tour A/B](2026-12-11-primis-tour-ab.md) then measured the whole route. With the default classic sky, circuit FPS rose 6–11% and p50 fell 1.4–2.0 ms; the standard clear-sky tour, which has no clouds, did not change.

## Ground follow-up

The ground cost depends on the view. With the aircraft against the sky, hiding the ground saved 0.4–0.9 ms; facing the horizon it saved 1.4–1.7 ms. Shader and mesh variants swapped in-session split that cost:

| Variant (measurement only) | Ground triangles | Frame saved | Image |
| --- | ---: | --- | --- |
| Flat unshaded shader on the same mesh | 85,219 | ~0.3 ms (noise level) | changed |
| Full shader, no lighting | 85,219 | ≈0 | changed |
| 4-triangle plane | 2 | 0.45–0.69 ms (sky view) | changed |
| Relief at 360 azimuth samples | 21,240 | 1.55–1.70 ms (horizon view) | changed |
| Re-triangulated flat interior (centre to 800 m) | 79,110 | ≈0 | 806 pixels ±1/255 |
| **Near disc + 16 far azimuth sectors** | 85,219 drawn as 17 pieces; ~42k culled | **0.23–0.37 ms (horizon view, Primis)** | **identical (0 pixels)** |

So the ground costs vertex work, not shading. The single 360° mesh surrounds the pilot camera at the origin, so the GPU transformed all of it every frame, including the half behind the view. Splitting it into 16 azimuth wedges from the centre did not help: every wedge's bounding box contains the camera, so none was culled. Keeping the near disc whole and splitting only the far annulus did help.

**Implemented:**
- `Horizon.split_far()` cuts the near disc (≤ 800 m) and 16 far sectors from the same float arrays as `Horizon.mesh()`, before vertex compression. Cutting an existing mesh instead re-quantized 4,560 normals by up to 4.2·10⁻⁵.
- `field.gd` keeps the disc on `rough` and adds the sectors as children with its material and layers.
- The lake cut already walks every ground-material mesh, so the bank polygon is still removed.

**Verification:**
- `test_horizon.gd` checks that the pieces hold exactly the source triangles, positions and normals, that the near disc and the sectors respect their radii, and that the sectors exclude the origin.
- `test_scenery_build.gd` and `check_field_pack.gd` now measure the ground extent across the pieces.
- 35 field suites pass; `check_field_pack` needs an exported pack and was not run.
- On Megatron the production build matched the former single mesh in two byte-identical capture pairs.

**Measured saving.** On Primis (same UHD 630, quieter host) the production build, sectors against the former single mesh in the horizon view, saved 0.23–0.37 ms GPU and 0.22–0.38 ms wall in all 6 baseline–toggle–baseline repetitions, with 0 differing pixels. Megatron's in-session 0.52–0.86 ms was inflated by host noise; its production A/B could not resolve the saving because baselines moved 15.5–19.7 ms within seconds.

## Primis re-check of the Low options

The same view on Primis, 4 baseline–toggle–baseline repetitions each:
- **Cirrus:** restoring it on Low adds 2.26–2.29 ms GPU, so Low saves about 2.3 ms. This confirms the Megatron 2.2–3.1 ms.
- **Idle smoke pool:** drawing the idle pool with proximity fade added −0.14 to +0.05 ms, that is nothing measurable. This contradicts Megatron's 0.7–1.3 ms, which was likely host noise. Hiding idle pools stays correct, since it avoids work at no visual cost, but its saving is not established.
- **Active smoke without proximity fade:** not measured. The paused session had no emitting source, so the Low saving while smoke is drawn remains the Megatron estimate.


## Open candidates

- **Base sky:** about 3 ms without clouds. Its remaining cost is spread over the gradient, sun disc and encode, with no single exact early-out found.
- **Aircraft projected shadow:** measure its redraw rate in a flown circuit. Then consider the existing LOD proxy for the Stik and Avanti; MSAA is not the lever.
- **Unbatched aircraft (~1.35 ms):** extending the flight shell beyond the Extra.
- **Dusk and night field lights (~1.5 ms):** a Low option would change night visuals and needs an owner decision.

The raw ablation output and driver scripts are kept on the Megatron benchmark container, not in Git; the Primis scratch workspace was deleted after the runs.
