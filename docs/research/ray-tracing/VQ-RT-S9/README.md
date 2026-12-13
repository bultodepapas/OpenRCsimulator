# VQ-RT-S9: ray tracing of the objects near the pilot — 13 December 2026

[Plan](../../../plans/optional-ray-tracing.md#63-engine-lane-and-integrated-shadows) · [S7, the Full mode](../VQ-RT-S7/README.md) · [S8, the day cycle](../VQ-RT-S8/README.md)

**Question (owner, 13 December 2026):** do the objects around the pilot take part in ray tracing: the flag, the windsock, the pilot stations, the main barrier, the runway lights at night and the rest?

**Result:** the pilot station, the three companion stations, the flightline barrier, the pavilion, the shelters, the clubhouse, the people, the cars and the picnic furniture were already traced. Three things were not, and now are in the Full mode: the windsock (refused whole as animated), the flag (no shadow at all in either renderer) and the field lamps' hardware (light masts, runway fixture rail), which lives beside the field where the collector never looked. At night the runway lights were already traced as lights; the barrier and the pilot stations block them.

## Census

[`s9_near_pilot_census.gd`](../../../../research/performance/raytracing/s9_near_pilot_census.gd) builds the Club field headless, runs the collector under the engine rules with the whole field and lists every geometry within 80 m of the pilot with its verdict. Headless, batches have no bounds (the dummy renderer computes none), so their verdicts come from the GPU runs' status lines instead.

| Object | Distance | Before | Now |
| --- | ---: | --- | --- |
| Pilot station, companion stations 1–3 | 0–16 m | Traced | Traced |
| Flightline barrier | 4.5 m | Traced (its soil collars are blended overlays) | Traced |
| Windsock support, basket | 12.8–13.4 m | Refused, `animated:windsock` | Traced; the basket turns by its transform |
| Windsock fabric | 12.5 m | Refused, `animated:windsock` | Six rigid tapered segments that follow the drawn centreline |
| Flag cloth | 18 m | Never collected; no shadow in either renderer | Eight thin rigid patches fitted to its cloth grid |
| Flag pole | 18 m | Traced (part of the clubhouse cell) | Traced |
| Light masts and the runway fixture rail | 8–11 m and along the runway | Never collected (under `FieldLights`/`AirfieldLighting`, beside the field) | Traced: 4 parts on Club |
| Roof skins (`BuildingRoofs`) | 17–53 m | Not collected | Not needed: material skins over the structural roofs, which the cells trace |
| Lamp faces, glows, flowers, birds, ground cover, hedge impostors | — | Out | Out |

## How the moving cloth is traced

The windsock fabric and the flag deform in their vertex shaders, so their rest meshes do not match what is drawn. Both publish their motion on the CPU: the windsock its drawn centreline and inflation, the flag its cloth points. [`motion_proxies.gd`](../../../../app/render/ray_tracing/motion_proxies.gd) builds rigid stand-ins (shadow-only, visible only while the engine scene marks them) and moves them each frame; the engine traces them by their transforms, like the aircraft's control surfaces. The windsock's soft projected cue hides only when the engine confirms the support, the basket and all six fabric segments traced, and returns at once otherwise. Under the Native technique the fabric segments stay unmarked, because the sock already casts there.

The lamp hardware is collected in `controller.gd` (`_add_fixture_casters`) from the same owners the lamp list reads: solid opaque meshes only, no quads, sprites, blended or animated parts. A part that casts natively is handed over like a shared prop; one that does not is traced only.

## On the GPU

Windows, RTX 3090, driver 621.40, 1920×1080, 4× MSAA; official Godot `4.8.beta2` against the lane with patches 0001–0011 and 0013–0018, default route (Full High). Run 21: the baseline before the change, 16 steps; run 22: with the stand-ins, 9 steps; run 23: with the lamp hardware, 14 steps; all passed, no error lines. Status in Full: `motion_proxies` 1 windsock, 1 flag, 14 segments; 9 projected cues handed over (8 before: the windsock's is the ninth); `static.fixture_nodes` 4.

![Windsock from the pilot station: official engine, Full before, Full now](windsock-official-before-after-2026-12-13.jpg)

The official engine and Full before the change draw the soft projected cue: a blurred pole and a blob for the sock. Full now draws the pole's crisp shadow with the sock's shape on it.

![Flag at noon and the south light mast in the afternoon: official engine left, Full right](flag-and-lamp-mast-2026-12-13.jpg)

At noon the flag pole, the benches, the people and the picnic tables cast crisp shadows in Full. The light mast's long, soft shadow-map shadow becomes a clean traced line.

![The barrier at night under the runway floods (1.5× brighter) and by day: official engine left, Full right](barrier-day-and-night-2026-12-13.jpg)

At night the runway floods are traced lamps, so the barrier and the pilot stations block their light; the official engine lights through them. By day the barrier's slats cast sharp shadows.

## Not shown

- The flag's own shadow in a close view: at noon it falls next to the pole base, just outside these frames.
- Moving wind: the captures are paused, so the stand-ins were placed once (`updated_frames` 1). Their per-frame update is covered headless only (`test_rt_motion_proxies`, 35 checks).
- Another field than Club, and the helicopter, car, quad and blimp activities near their own pilot positions.
