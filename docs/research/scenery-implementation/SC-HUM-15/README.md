# SC-HUM-15 · Natural poses, hands and clothes

2026-12-23. The 12 people from [SC-HUM-14](../SC-HUM-14/README.md) keep their faces, outfits, placements and collision envelopes. Their stance, arms, hands and clothes were rebuilt, starting with the three pilots.

![Before (top) and after (bottom): two of the pilots at High](before-after.jpg)

Software-rendered field captures, enlarged. Top: SC-HUM-14. Bottom: this step.

## What was wrong

| Seen | Cause | Fix |
| --- | --- | --- |
| Arms curved like rubber, wrists folded about 90° | The rig splits each limb segment into two bones, and Blender's IK bent the splits | Each limb is two rigid segments with one hinge; twist is shared along it |
| Fingers floated beside the transmitter; one thumb bent backwards | Fingers turned about the bones' own axes, up to 45° away from the real joints | The joint axis comes from the way each finger is already curled at rest |
| Hands about 4 cm too low | Grip points were measured from the file's origin | They are measured from the middle of the two sticks |
| Padded shoulders and sleeves, torn seams in cloth simulations | The outfits delete the skin they cover, so cloth had no shoulders or chest to rest on | The generator passes on the complete body as a form for the cloth |
| Missing skin inside the arms | The shirt beside an arm counted as covering it | Only cloth facing the same way as the skin hides it |
| Trousers showing through the polo hem | Nearest-point tests missed pockets | The hem is compared with the trousers all round |

## What changed

- **Pilots.** Weight on one leg, a different stance for each person, and the transmitter hanging in front of the shoulders. The hand position is fitted per person: thumb on the stick, fingers around the rear grips. Wrists bend 16–25°.
- **Spectators.** One keeps their hands behind the back, two have a hand on the hip, and one lets both arms hang.
- **Workers.** They lean over the table with elbows tucked in and both hands close together on the work.
- **Seated people.** Feet flat on the ground, hands on the thighs.
- **Straps.** The neck strap runs straight to the transmitter instead of bowing upwards.

## Cost

Same method as [SC-HUM-14](../SC-HUM-14/README.md#cost), people and cars drawn. Draw calls and texture memory are unchanged.

| View | Medium before → after | High before → after |
| --- | --- | --- |
| Player looking at the nearest pilot | 20,132 → 19,764 | 45,430 → 42,402 |
| Facing the nearest pilot from 5 m | 71,620 → 71,437 | 100,668 → 101,174 |
| Facing the east pilot from 5 m | 53,393 → 53,214 | 83,816 → 86,342 |

High pilots have 27,247 to 30,312 triangles (limit 31,000), Medium pilots 9,039 to 10,310 (limit 11,000). Low people have 1,060 to 1,432.

## Checks

- Thirteen affected headless suites, the club pit tier check in a software renderer, and the outfit tests pass.
- Without an outfit, the generator still writes the same `standing`, `seated` and `working` mesh data as commit 542244afc, byte for byte.
- Blender renders of all 12 people, and field captures at Low, Medium and High.

## Not checked

Frame time was not measured again: triangle, draw and texture counts barely moved, and the [M1 and UHD 630 results](../SC-HUM-14/README.md#frame-time-on-the-m1) belong to the earlier meshes. The look on a real GPU, in Forward+ and with ray tracing, and the owner's visual review (SC-HUM-09) remain open. Two of the veteran pilot's left fingers sink about 2 and 5 mm into the case, on the side away from the player's usual view.
