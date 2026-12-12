# Night light audit for both renderers — 11 December 2026

[Aircraft lighting plan](../../plans/night-flight-lighting.md#lamps-that-light-their-surroundings-fw-rgb-18) · [Field world plan](../../FIELD-WORLD-PLAN.md#night-light-review-fw-9196) · [Ray-tracing plan](../../plans/optional-ray-tracing.md) · [Ray-tracing census](../ray-tracing/2026-12-11-next-tier-inputs.md)

**Question:** which night lights glow without lighting anything, light through solid objects, or are missing, in the normal renderer and in the optional ray-traced mode?

**Method:** two helpers read the lighting code and the owning plans; the lead checked the quoted lines marked **checked** and looked at one existing dark-night capture of the Club field. No new capture, no measurement. Everything else is a reading of the source.

**Owner request, 2026-12-11:** fix what is found, in both modes, in small steps. This opens club and aircraft lamp work that the field plan had parked behind Gate FW-N.

## Aircraft

| Light | What is drawn | What it lights | Shadows |
| --- | --- | --- | --- |
| Navigation lamps | Physical bulb with halo | Nothing: no light node (**checked**, `aircraft_lights.gd` `bulb()`) | — |
| Strobes | Physical bulb, double flash each second | Nothing | — |
| Landing light | One or two spot lights, 80 m, 16° | Ground and objects ahead; only in the All mode | Off |
| LED tape | Tape, diodes and halos | The airframe, through up to two omni spill lights per aircraft, 2.7 m range | High level only, Forward+ and Mobile |
| Covering glow | Additive pass on the Stik's film | Itself | — |
| Helicopter | Beacon sprite, landing spot 12 m, frame fill 0.65 m | Ground and frame | Off |

Spill lights per world: none on Low, two on Standard, four on High. With two aircraft on Standard one aircraft gets both.

| # | Defect a pilot can see | Standing |
| --- | --- | --- |
| A1 | Strobes and navigation lamps light nothing. A strobe never flashes on the wing, the fuselage or the ground. | Not owned. The lighting plan rules out one light per tape diode; it says nothing about a lamp. |
| A2 | Spill light passes through the wing on Low and Standard. | The lighting plan's open item 17D.1. Its 5 % blocked-receiver gate now has a fixture: [test_lighting_spill_receivers](../../../app/tests/test_lighting_spill_receivers.gd). |
| A3 | The landing beam ignores the gear, propeller and nose in front of it. | A code choice, not discussed in a plan. |
| A4 | No light reaches the ground below the aircraft at low height, except ahead in the landing beam. | Not owned. |
| A5 | Halo brightness and lit-surface brightness are tuned separately. Whether they agree is unmeasured. | Open in the lighting plan (17E.1, 17F.1). |

## Club field

| Light | What is drawn | What it lights | Shadows |
| --- | --- | --- | --- |
| Mast floods | Lamp heads with sprites and spot lights | Runway and field | Off, by decision: a shadow pass per light was judged too costly |
| Runway edge markers, threshold, pilot-station lamp | Sprites | Nothing | — |
| Runway edge pools | One flat decal batch | Looks like light on the grass; does not light an aircraft above it | — |
| Pavilion windows and sconces | Emissive panes over shallow painted interiors | Nothing | — |
| Veranda | Two weak omni lights at the sconces, 8 m | Porch | Off |
| Campfire | Flame sprites, embers, one omni light, 4.2 m | Ground and objects near the hearth | Off |
| Houses, church and farm in the distance | Window, beacon and pool billboards | Nothing, by design at that distance | — |

| # | Defect a pilot can see | Standing |
| --- | --- | --- |
| W1 | Windows glow but throw no light on the porch or the ground. In the existing dark-night capture the pavilion is two orange rectangles on a black wall. | Not owned; parked behind Gate FW-N until now. |
| W2 | Floods and veranda lamps light through the pavilion roof, its posts and people. | Deliberate for the normal renderer. |
| W3 | The pilot-station lamp is only a sprite: the pilot, the table and an aircraft at the pilot's feet stay black. | Not owned. |
| W4 | The campfire lights through its own logs and through people. Its flicker is two fixed sine waves (**checked**, `campfire.gd`), with no change of colour or position. | Flicker delivered; the rest not owned. |
| W5 | The veranda lights are created for the first pavilion only (**checked**, `airfield_lighting.gd`). Whether a field has more than one pavilion was not checked. | Not owned. |
| W6 | The runway pools are painted, so an aircraft taxiing through one is not lit by it. | Deliberate, for cost. |

Not covered: parked vehicles, flag and windsock at night, people near lights, quality-level differences for field lights.

## What ray tracing changes

- A2, A3, W2 and W4's light through objects are occlusion defects. The patched engine's traced light shadows remove them for the lights in its list, with no shadow map per light. Aircraft parts are in the caster scene; pavilion, posts and hearth need the [static world](../ray-tracing/VQ-RT-S5/README.md); people need the engine-owned scene's MultiMesh stage.
- A1, A4, W1 and W3 are missing lights. No renderer can fix them until a light exists. They are normal-renderer work first, and ray tracing then shadows the new lights for free.
- The traced list holds 8 lights: landing lights first, then spill lights, then field lamps within 60 m. Every light added below competes for it, so the list needs a contribution rule before it needs more lights.

## Decisions by the lead

| Decision | Reason |
| --- | --- |
| Add real lights only where a lamp visibly should light something near the pilot or on the aircraft: one lamp wash per aircraft, the pilot-station lamp, window spill on the porch. | These are the defects in view from the pilot station. Each must fit the existing light budgets and do no work in daylight. |
| Distant houses, runway pools and edge markers stay painted. | At their distance or count a real light buys nothing visible. |
| No shadow maps for positional lights in the normal renderer beyond what the High level already has. | Cost was measured and rejected by both owning tracks. Occlusion is the ray-traced mode's job. |
| Captures first: one night review set on both engines before and after each step. | No step here has a picture yet. |

## First captures, same day

Club field, dark night, Soft club lights with the fire on, RTX 3060 Ti at 1920×1080. Left the normal renderer on the official engine, right the ray-tracing lane with traced lights, the static world and four ambient rays:

![Flightline barrier and pilot station at night, normal and ray traced](night-review-2026-12-11.jpg)

- Top row, the flightline barrier under the mast floods: in the normal renderer it casts no shadow; traced, it throws a sharp one. W2's defect is real and the traced mode removes it for the barrier.
- Bottom row, the pilot station after FW-93: the new lamp lights the station in both renderers. Before FW-93 that corner of the frame was black.
- Traced, the station shows grain where the lamp's light is sampled close to it. The traced lights use one to four jittered rays and no filter. Limiting the lamp disc to about 2° as seen from the receiver was tried the same day and changed nothing, so the grain is not penumbra sampling. The likely cause is rays from thin rails hitting the station's own geometry beside the lamp. Open; it must be resolved before the mode is delivered.
- The pavilion looks the same in all three captures from 28 m: glowing windows and sconces, a faint porch, black ground around it. W1 stands.
- The campfire is a small warm patch at that distance. Its new flicker cannot be judged from a still; a sequence from the side is still owed.
- A1 and A4 after step 18C: [lamp wash capture](../../plans/night-flight-lighting.md#lamps-that-light-their-surroundings-fw-rgb-18).
- The traced list was full: 8 lights with the landing light, the floods, the veranda, the fire and the new lamp competing.

## Grain in traced lamp light

Resolved on 2026-12-12 by a helper with six shader builds on the test host. From left: the station with its lamp untraced, the traced grain, and the result with engine patch 0009:

![The pilot station untraced, traced before the patch and traced with the patch](lamp-grain-2026-12-12.jpg)

- **Cause.** The shadow is real. The lamp added by FW-93 sat 5 cm above and 8.5 cm in front of the station's slatted front barrier, so most of the station is lit only through the gaps between slats, and an occluder that close to the lamp spreads every edge into a wide penumbra. One to four rays per pixel, each pixel with its own rotation, turn that into single-pixel dots. In the normal renderer the lit station was light passing through the barrier.
- **Ruled out by a new probe** ([`n2_lamp_grain_probe.gd`](../../../research/performance/raytracing/n2_lamp_grain_probe.gd)): self-intersection on thin rails, a mismatch between traced and drawn geometry, and the caster scene's source. Rails with nothing between them and the lamp trace exactly as untraced, on the script and the engine scene alike.
- **Engine fix.** [Patch 0009](../../../tools/graphics/raytracing/README.md#patches) lets the four pixels of each 2×2 quad share their rays. Measured grain between neighbouring pixels on the station floor falls from 0.082 to 0.014 with the same ray count. A faint 2×2 texture remains in wide penumbrae. The sun's shadow, the known-answer fixture and the feature-off capture are unchanged.
- **Field fix.** The lamp moves 0.35 m above its stake to clear the barrier, takes its colour from the red marker fixture it belongs to, and gets a 5 cm ray stop because it has no housing. Done with headless checks; a capture is owed.

Steps: [FW-RGB-18](../../plans/night-flight-lighting.md#lamps-that-light-their-surroundings-fw-rgb-18) for aircraft, [FW-91 to FW-96](../../FIELD-WORLD-PLAN.md#night-light-review-fw-9196) for the field, [VQ-RT-N2](../../plans/optional-ray-tracing.md#64-later-tiers) for the traced list.
