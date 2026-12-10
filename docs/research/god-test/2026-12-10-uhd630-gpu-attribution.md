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
- about 1 ms while a smoke pool is idle;
- about 0.6 ms while smoke is drawn.

These are UHD 630 headless-compositor measurements, not a complete-route FPS claim.

## Open candidates

- **Ground:** 3–4 ms and the largest remaining fixed cost. Next, shader-variant swaps in-session to split coverage, the custom `light()` and the base colour.
- **Base sky:** about 3 ms without clouds. Its remaining cost is spread over the gradient, sun disc and encode, with no single exact early-out found.
- **Aircraft projected shadow:** measure its redraw rate in a flown circuit. Then consider the existing LOD proxy for the Stik and Avanti; MSAA is not the lever.
- **Unbatched aircraft (~1.35 ms):** extending the flight shell beyond the Extra.
- **Dusk and night field lights (~1.5 ms):** a Low option would change night visuals and needs an owner decision.

The raw ablation output and driver scripts are kept on the benchmark container, not in Git.
