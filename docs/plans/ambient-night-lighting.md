# Light in the night sky over the Club

**SC-SKY-N.** This plan owns how ambient sky subjects look after sunset: the balloon burner, aircraft lights, sunlit ice trails and shooting stars. Movement and scheduling belong to the [balloon](ambient-balloon.md) and [airliner](ambient-airliner.md) plans. The [scenery plan](../SCENERY-PLAN.md#native-sky-passes) owns the shared host and draw budget.

## Status

| Part | State in code |
| --- | --- |
| N1 · native host | Working. [ambient_sky.gd](../../app/scenery/ambient_sky.gd) hosts native C++ evaluators |
| N2 · balloon burner | In player flights |
| N3 · aircraft lights and lit ice | Developer study only: `--ambient-study=traffic`, `jet-east`, `jet-west` or `ice` |
| M1–M3 · shooting star | Developer study only: `traffic`, `meteor` or `combined` |
| N4 · internal study | Forced fixture only. No schedule, saved record or player option |
| N0, M4, N5, N6 · comparison, isolation, promotion | Open |

Code: [ambient_passes.hpp](../../research/native-kernel/src/ambient_passes.hpp) · [ambient_balloon.hpp](../../research/native-kernel/src/ambient_balloon.hpp). Reference photographs and measurements: [SC-SKY-NIGHT](../research/scenery-investigations/SC-SKY-NIGHT/README.md). The [interactive study](../../research/scenery/Night-Study.html) shows intent; open it locally.

**Decisions.** The effect must work on the raster path with global bloom off. Each subject is lit inside its own draw. Add no light node, traced lamp, viewport, reflection pass, sound or physics body. RC lights, field exposure and the pilot's view of the aircraft come first.

## Open work

| Step | Work | Done when |
| --- | --- | --- |
| N0a | Capture a reference from the pilot position with and without sky subjects | Motion, linear frame, final frame and camera data are saved |
| N0b | Capture sun at +12, +3, 0, −2, −4 and −12°, a dark night and a moonlit night, with fixed and flowing time | No jump when the main light changes to the Moon |
| N0c | Stage ridge, thin cloud, opaque deck, tree, cockpit and moving wing in front of each subject | Controls repeat with the same pose and exposure |
| N0d | Prove which layers and views see the subjects | Near geometry reaches only the main view and adds no ray-tracing candidate |
| N2 review | Check glow measurements and pilot orientation with a fired burner | Image targets below |
| N3 promotion | Qualify lights, ice and cloud masking for normal flights | N5 and N6 pass. Cloud matching belongs to the airliner plan |
| N3d | The ice study uses one shadow height for the whole pass. Compare it with a per-parcel transition | No visible seam at the edge of Earth's shadow, or the single softened weight is kept |
| M4 | Shooting-star checks | See [below](#a-shooting-star-on-a-clear-night) |
| N5a–f, N6a–e | Isolation, captures, cost and rollback | See the gates below |

## Contracts

### N1 — Feed one native presentation sample

- **N1a · placement.** Subjects sit beside the field, not inside it, so lake and field masks do not catch them. They attach after the field and session are ready, and detach before a rebuild or return to Home. Count them in the [scene budget](../../tools/scenery/scene_budget.json).
- **N1b · clocks.** One evaluator per subject reads the accepted simulation sample. No per-lamp nodes, shader `TIME`, wall clock or shared random numbers. Subtract the integer tick origin first. Pause holds the last flash. Stale or invalid samples hide only the affected subject.
- **N1c · twilight.** Fixed time uses `solar.elevation_deg`; the top-level elevation can be clamped. Flowing time uses the interpolated sun direction, which already includes refraction. Never add refraction again. Night weight is `n = smoothstep(0,1,(3−e)/7)`, with `e` in degrees. It changes visibility, never motion or burner timing.
- **N1d · color.** Emission is `min(radiance × gain, displayCap / world_exposure)` with a unit-peak tint. Apply flash duty, direction, coverage and foreground visibility once each. Apply the cap before the duty. For clouds use `W = T × smoothstep(0.025,0.08,T)` once; an opaque deck gives zero.
- **Reduced flashes** acts on the next draw, also while paused. It keeps steady orientation lights and removes pulses.

Events that depend on night use the sky state at their own tick, following the [history contract](../SCENERY-PLAN.md#time-and-history). If that state is unknown, the event is consumed without being drawn.

### N2 — A balloon lit from the inside

[Captures, six skins and GPU comparison](../research/scenery-implementation/SC-BAL-models/README.md#night-burner)

- **N2a · fabric.** Light starts at the mouth and fades toward the shoulder. Pale panels turn cream, red panels amber and indigo stays muted. Load tapes, crown, skirt and basket do not glow. The pattern stays visible.
- **N2b · ignition.** The glow follows the real burner command: 12 ticks of rise, 960 ticks of burn.
- **N2c · cutoff.** The fabric fades over 72 ticks. Lift follows the heat model, not the light. Reduced flashes softens the rise to 144 ticks, dims the fabric and hides the flame.
- **N2d · detail.** The far model must glow in one draw, because a normal view shows the balloon at 36–40 px. Closer models add burner and metal highlights within their budget.

Proposed image targets, on a fixed clear night: lower panels gain at least 0.02 in linear display luminance; crown and tapes gain at most 10% of that; neighboring detail levels match within 10%. Reject a brighter balloon if pilots lose roll orientation.

### N3 — A cruise pass after sunset

- **N3a · direction.** Red to port, green to starboard, white aft, soft sector edges. An eastbound jet north of the field shows green; a westbound one shows red. No landing beams, window sprites or streaks.
- **N3b · flashes.** White double pulse at [0,60) and [160,220) ms of each second; red at [500,580) ms. Light is integrated over the exact display interval, so low frame rates do not lose flashes. A gap above 24 ticks, a seek or a new aircraft resets the history.
- **N3c · point size.** Below one internal pixel the lights merge; from 1 to 3 px they separate, with constant energy. Do not copy the RC lamps' minimum size to the jet. The target blend is `B × (1 − W·A) + W × (A·body + L)` in linear light. Order: stars, ice, body. Never move the camera far plane.
- **N3d · ice.** High ice can stay sunlit while the field is dark. The transition is about one degree wide around the sun elevation plus the horizon dip at that height. A bright visible Moon leaves a dim grey trail; a dark sky leaves none. Ice emits no light.

## A shooting star on a clear night

- **M1 · schedule.** Counts only flight ticks with the sun at or below −12°. The interval is 8–22 eligible minutes; the first is a random fraction of one. The path is fixed in the sky above the ridge and never aims at the camera. A missed or hidden event is not replayed.
- **M2 · look.** A 12° track in 144 ticks, a compact white head and a short cool tail, gone at 174 ticks. It fades toward dawn and retires at −6°. Pause holds its age. Unclear sky, a time edit or reduced flashes removes it.
- **M3 · cost.** One strip drawn at the star distance, with depth test on and writes off. Nothing is drawn while idle. No particles, sound, light or second view.
- **M4 · open checks.** Clear, moonlit, overcast and daylight controls; a cloud edge, the ridge and an RC wing; equal ages at 30, 60 and 144 Hz; pause at the peak; seek past the end; the 1,024 s shader wrap; vertical fields of view of 50°, 6° and 1°. Reject dotted motion, a streak fixed to the screen, or losing sight of the RC aircraft.

## N4 — Internal art review

<details>
<summary>Reveal Study C · contains the surprise</summary>

**A classic flying saucer.** The code has only a forced 12-second fixture, `--ambient-study=disc`. Everything about scheduling below is proposed. There is no player option, announcement, map marker or patch note.

- **N4a · admission (proposed).** At least 45 eligible flight minutes between visits and about four hours on average. Credit lives in a separate, versioned local record written by the normal profile save. Save the next record before showing a visit. A corrupt, stale or failed write shows nothing and never blocks flying.
- **N4b · fixed visit.** Decide day or night at the deadline and freeze the path. Sky edits change only shading. An invalid restore removes it.
- **N4c · shape.** A 12 m metal disc with a shallow dome and dark belly. No beam, runway light, halo, trail or lens flare.
- **N4d · lights.** Sixteen recessed openings in one material: `0.5 + 0.35 × cos(2π(j + 0.5 − phase)/16)`, moving 7.2°/s. Below 1 px show an even dim arc; blend from 1 to 3 px. Reduced flashes gives a steady band.
- **N4e · motion.** Glints at 2–5 km, crossings, approaches at 250–600 m and rare passes at 100–200 m. The path must clear terrain and the RC flying area, and never depends on the camera. The fixture holds to 9.8 s, banks and leaves by 12 s. Faster, longer and paired visits exist only in the [timing study](../../research/scenery/TransientPass.hpp).

</details>

## N5 — Prove isolation in raster and ray tracing

Follow [local raster lighting](raster-local-lighting.md), [night flight](night-flight-lighting.md) and [ray tracing](optional-ray-tracing.md). A saved preference or launch option does not prove that tracing ran; keep the [controller's](../../app/render/ray_tracing/controller.gd) effective state with each capture.

| Step | Prove | State |
| --- | --- | --- |
| N5a | Subjects use only the primary layer and cast no shadow or GI. They stay out of lake, probe and magnifier views | The planar lake clears the layer. Other views need a test |
| N5b | No subject enters ray-tracing geometry. [Static rules](../../app/render/ray_tracing/static_casters.gd) can accept meshes with shadows off | Open. Test a mesh and a batch within 120 m, before and after a field rebuild |
| N5c | RC and field lamp selection is unchanged by the subjects | Open |
| N5d | The traced shadow composite does not paint a foreign shadow onto glowing or translucent parts | Open. Withhold the material on a failing path and keep field shadows |
| N5e | Missing hardware, refusal, reset and recovery leave no owned resource | Open |
| N5f | Stars, meteor, ice, body and nearer weather draw in the right order, with and without a storm | Open |

Capture raster Forward+ and Mobile first (R0). Then capture traced aircraft shadows on the stock engine (R1), the patched receiver with lights on and off (R2), the traced world with script and engine scenes (R3), and a refusal case (R4). Compare on/off pairs inside one path. A skipped case is untested, not passed.

## N6 — Promotion and rollback

- **N6a · tests.** Add subject fixtures. Existing lamp, probe and ray-tracing suites do not cover them.
- **N6b · motion.** 1080p first, then 4K and 720p, and native Retina on the M1. Include Windows RTX 3090, Apple Silicon and Linux integrated graphics. Vary antialiasing, zoom, roll, cuts, frame rate, pause, restore and 50 attach/detach cycles.
- **N6c · image gates (proposed).** Centroid error below 0.25 px, integrated error at most 10% over a flash cycle, and lamp color dominance at least 1.4×. Zero light at zero coverage or `T ≤ 0.025`. Repeat wing-low and reacquisition trials with OgleStick, Avanti and a dark aircraft. A repeated orientation miss stops promotion.
- **N6d · cost.** Zero extra lighting draws, lights, full-screen passes or repeated allocations. Obey the [shared draw order](../SCENERY-PLAN.md#draw-allocation), including forced overlaps. Use at least five alternating pairs, 30 s of warm-up and a two-hour soak. Flight checksums and random numbers stay unchanged.
- **N6e · release.** Ship only qualified combinations. Simplify highlights and wake shading before the far glow, occlusion or reduced flashes. Withhold a failed subject on that renderer. Never change simulation rate, RC lights or field shadows to pay for it. [Gate SC](../SCENERY-PLAN.md) owns admission.
