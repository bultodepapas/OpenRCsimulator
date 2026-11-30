# SC-HUM-07-R1…R8 — Natural hands and arms, natural eyes and brows, varied stances, a logo-free shirt

Status: **implemented and software-verified, 2026-10-25.** Owner: Scenery and field life. Plan: [field people plan](../../../SCENERY-PLAN.md#field-people). Revises [SC-HUM-07](../SC-HUM-07/README.md) (outfits), [SC-HUM-06](../SC-HUM-06/README.md) (work pose) and the hand part of [SC-HUM-01](../SC-HUM-01/README.md).

Work was done through the [Blender MCP](../../../../tools/blender/README.md) with the `openrc-blender`, `qa-review` and `character-artist` skills. Changes went into the generator, never into the shipped files.

## Review findings (all 11 people, Blender renders of the shipped GLBs)

| People | Defect | Cause |
| --- | --- | --- |
| Standing (4) and workers (3) | Claw hands: knuckles straight, tips bent, fingers spread | The CC0 `standing02` BVH flexes only the outer finger joints |
| Seated veteran | Right hand raised beside the head (a frozen wave) | The CC0 `anrico_sitting03` pose |
| Veteran (pilot and seated) | "MAKE HUMAN" logo on the chest, back and sleeve | The CC0 `male_casualsuit06` texture |
| Pilots | Fingers bent about the wrong axis | SC-HUM-01 curled about local X |

A Blender preview of the merged atlas shows shredded, see-through clothing. This is an artefact, not a defect: Blender blends the atlas alpha, while the game shader cuts alpha only on strand classes. Previews link no alpha.

## Measured rig facts (MPFB 2.0.18 default rig)

The MCP measured these on posed rigs by moving each bone and checking which way the fingertip went relative to the thumb and the wrist:
- A finger flexes about its **local Z** axis: positive on the left hand, negative on the right.
- The thumb tucks toward the index about **local −X** on both hands.
- Rotation about X does not close a finger.

## Changes ([generate_people.py](../../../../tools/scenery/population/generate_people.py), outfit people only; the LU-21 default recipe is unchanged)

| Pose | Hands |
| --- | --- |
| All | `FINGERS_RELAXED` (flexion grows from the index to the little finger) and thumb tucked 15° |
| Pilot | `FINGERS_GRIP` around the transmitter grips; the thumb's first joint keeps its aim at the stick |
| Working | `FINGERS_GRIP`; each wrist aimed 0.16 m ahead of and 0.07 m below where the IK left it, so the palms face the model |
| Seated | Both hands on the thighs: IK to 55 % of the hip-to-knee line, 0.10 m up, with the fingers aimed past the knee |

- **Logo patch.** Outfit option `texture_patches` (in [veteran_cap.json](../../../../tools/scenery/population/outfits/veteran_cap.json)) copies plain fabric from just below each logo box, feathered at the edges, before the texture is resized.
- **Review hook.** `--save-posed <file.blend>` saves the posed rig and meshes before the static bake, so the hands can be reviewed and tuned through the MCP.

All 11 people were regenerated, merged and packaged:
- **Diffuse atlas:** 2720 × 4064 (`1490c907…`), replacing `aa996a41…`.
- **Normal atlas:** unchanged.
- **Triangles:** unchanged (pilots 8,180 and 8,413 exported).

## Verification

| Check | Result |
| --- | --- |
| Blender lineup through MCP (front, hands close-ups, before and after) | No claw hands. Seated hands rest on the thighs. No logo |
| Worker on a table and model stand-in (0.80 m top, model to 1.02 m) | Grip, relaxed and flat presets compared; with the grip, the fingers hold the fuselage sides |
| `capture_population_assets`, native: veteran seated, mechanic working, shirt standing | In the game renderer, hands on thighs, logo-free tee and relaxed standing hands. Motion, pause, reset, wrap and wind pass; overalls have no wind, by design |
| `test_landscape_population_assets`, `test_field_people_gaze`, `test_landscape_population`, `test_scenery_build`, `test_field_projected_shadows` | Pass (disposable app copy, same files as installed) |
| `test_outfits.py` | Pass after the fix below |

**Import regression found and fixed.** Commit `914ba567` ("Add audio assets…") had re-created the people normal atlas `66c9f49e….png.import` with Godot defaults: no VRAM compression, no mipmaps, not a normal map. `test_outfits.py` caught it. The settings from `1335b79d` are restored, with the current uid kept.

## Limits

- Fingers are posed, not contact-solved; tips may touch or enter the model or thigh by a few millimetres.
- Isolated captures show the workers' hands in the air; the table and model are in the field scene.
- The final T12D (another team) needs only the pilot regeneration in [SC-HUM-01](../SC-HUM-01/README.md#limits-and-open-items); the hand presets apply automatically.

## SC-HUM-07-R2 — Faces and licence audit (2026-10-25)

Faces were reviewed in the game renderer: a scratch close-up capture at 1920×1080 of every variant, before and after. Blender previews hide alpha-cut hair, beards and brows, so they are not used to judge faces.

| Person | Defect | Change ([outfits](../../../../tools/scenery/population/outfits/)) |
| --- | --- | --- |
| Veteran (pilot, seated) | A `short03` fringe came out under the fedora and covered one eye | `short01` stays under the hat |
| Bearded spectator | A jet-black beard on light-brown hair, with harsh spikes | Brown CC0 `culturalibre_faun_beard`, decimated to 0.1 (7,681 triangles, below the previous 7,743) |
| Bearded spectator, woman | Eyebrows read as thin pen lines | `eyebrow012` and `eyebrow010` (fuller, textured CC0) |

Rejected: `mindfront_eyebrows_*`. They are untextured strand geometry, so the merge would class them as rigid (class 4) and they would not turn with the head.

**Licence audit of every outfit asset.**
- The `.mhclo` headers of `wdg_scruffy_beard`, `frankyaye_glasses_library_male` and `kwnet_at_optical_glasses` say AGPL3. `cortu_cargo_pants` has no licence line.
- The official asset-pack catalogs (`bodyparts05`, `glasses01`, `pants01`) list all four as CC0. The packs were released as `*_cc0.zip`, so the catalog is the licence of record.
- `HUMAN_SOURCES.json` claimed "'license CC0' in each used .mhclo"; it now records the discrepancy.
- The AGPL-headed beard is no longer used.

**Install check.** While installing, the two new atlas `.import` files were first assigned the wrong roles: the diffuse atlas got normal-map settings, and the skin rendered yellow in the face capture. That was fixed before installing. `test_outfits.py` now reads each GLB's material roles and requires the normal atlas to import as a normal map and the diffuse atlas not to (checked by mutation).

**Verification.** All 11 people were regenerated, merged and packaged.
- Atlases: diffuse `64ff2b45…`, normal `2bf58ece…`.
- Game face captures, before and after: both eyes are visible under the fedora, the beard matches the hair, and the eyebrows are fuller.
- The same five Godot tests pass, and `test_outfits.py` passes 7 of 7.

## SC-HUM-07-R3 — Varied standing stances (2026-10-25)

All four standing spectators used the CC0 `standing02` pose, and read as clones. Through the MCP, the CC0 MakeHuman poses (`standing01`–`06`, sitting variants) were rendered on the real outfits:

| Pose | Verdict |
| --- | --- |
| `standing04`, hand on hip | **Bearded spectator** (`casual_shirt`) |
| `standing03`, weight on one leg | **Woman** (`woman_tee`) |
| `standing02` | Kept for the jacket and overalls spectators |
| `standing01` | Rejected: frozen mid-stride |
| `standing05` | Rejected: pointing arm |
| `standing06` | Rejected: foot raised on a missing prop |
| `callharvey3d_sittinglegscrossed` | Rejected: leans back on a backrest the field seats lack |

The poses are set by the outfit option `pose_files`; the work pose stays on `standing02`.

**Envelope.** A foot forward makes these two people 0.50–0.51 m deep.
- `person_standing` depth goes from 0.36 to 0.52 m. The collision capsule radius stays 0.325 m (the larger of the 0.65 m width and the depth, halved).
- `test_scenery_build`'s lower bound on the drawn size had required every variant to fill 75 % of the envelope on each axis. It now requires 75 % in height and 60 % in plan, because the envelope is the largest variant and slim standing people are 0.32–0.33 m deep.

**Verification.**
- The pipeline is deterministic: only the two changed GLBs differ, and both atlases are byte-identical.
- `capture_population_assets` (native) for three standing variants: motion, pause, reset, wrap and wind pass.
- `test_landscape_population(_assets)`, `test_field_people_gaze`, `test_scenery_build`, `test_field_projected_shadows`, `test_landscape_collision_support`, `test_outfits.py` and `place.py --check` pass.

## SC-HUM-07-R4 — Relaxed arms in `standing02` (2026-10-25)

The MCP measured the jacket and overalls spectators. The CC0 `standing02` pose holds the arms out in an A: wrists 0.29–0.32 m from the centre, against shoulders at 0.17 m, and 0.07–0.10 m ahead of the body.

**Change.** [generate_people.py](../../../../tools/scenery/population/generate_people.py) adds an IK for outfit people in `standing02`:
- each wrist goes `ARM_HANG_OUT_M` (0.055 m) outside its shoulder joint and `ARM_HANG_AHEAD_M` (0.03 m) ahead of the hip, at the wrist's own height;
- the pole sits 0.60 m behind the shoulder.

A first pole at 0.10 m out and 0.45 m behind flared the overalls' elbows outward, so it was moved directly behind the shoulder. The working pose, which also starts from `standing02`, keeps its own IK.

**Verification.**
- Only the two `standing02` GLBs change; both atlases are byte-identical.
- Native `capture_population_assets` of all four standing variants: arms hang beside the thighs, and motion, pause, reset, wrap and wind pass (the overalls have no wind, by design).
- The six scenery and people tests and `test_outfits.py` pass.

## SC-HUM-07-R5 — Natural eyes and eyebrows; relaxed arms in `standing03` (2026-10-25)

**Defects at 1080p close-ups (game renderer).**
- Every person had the default MakeHuman `brown_eye` iris, which reads blood-red.
- The eyebrows were solid black strokes for any hair colour: their textures are near black in RGB (7–15 of 255), and only the alpha carries the shape.

**Changes ([generate_people.py](../../../../tools/scenery/population/generate_people.py), outfit people only).**
- Eyebrow textures take the mean colour of the person's hair texture × `EYEBROW_FROM_HAIR` (0.8), keeping their alpha: brown brows for brown hair, near-black for black hair.
- The outfit option `eye_texture` names a CC0 iris from `eyes/materials` (all "explicitly released as CC0 in September 2020"):

| Outfit | Iris |
| --- | --- |
| Pilot, polo shirt | Light brown |
| Veteran | Grey |
| Bearded spectator | Green |
| Jacket and mechanic | `mindfront_brown_eye_02` |
| Woman | Blue |

- **Arms.** The MCP measured the woman's `standing03` wrists at 0.13–0.15 m outside the shoulders. `ARM_HANG_POSES` now covers `standing02` and `standing03`. `standing04` keeps its hand on the hip.

**Verification.**
- Diffuse atlas `f40b9e60…`; the normal atlas is unchanged. A GLB-role check confirms each atlas imports in its role.
- Game face captures, before and after: natural iris colours and brows that match the hair.
- Native `capture_population_assets` for the woman (standing), the veteran (seated) and the polo pilot: the woman's arms hang beside her hips; motion, pause, reset, wrap and wind pass.
- `test_landscape_population(_assets)`, `test_field_people_gaze`, `test_scenery_build`, `test_field_projected_shadows` and `test_outfits.py` pass.

## SC-HUM-07-R6 — The two flight-line pilots stand differently (2026-10-25)

The flight-line pilots are the people seen most in flight ([SC-HUM-00 census](../SC-HUM-00/README.md)), and both stood on the same `standing02` legs.

**Change.** The veteran now uses the CC0 `standing03` pose (weight on one leg) under the unchanged transmitter hold, set by outfit `pose_files: {"pilot": "standing03"}`. The two candidates were compared through MCP renders; the radio grip is kept.

**Envelope.** The veteran is 0.556 m deep, so `person_pilot` depth goes from 0.47 to 0.57 m. The collision capsule radius stays 0.335 m (the larger of the 0.67 m width and the depth, halved).

**Verification.**
- Only `veteran_cap_pilot.glb` changes; the atlases are identical.
- Native capture: both pilots grip the radio, and motion, pause, reset, wrap and wind pass.
- The six scenery and people tests and `test_outfits.py` pass.

**Tried and not shipped: alpha-to-coverage hairlines.** `render_mode alpha_to_coverage` with `ALPHA_ANTIALIASING_EDGE` changed 0 pixels in the 1080p face captures on this VM (llvmpipe under Xvfb). Whether MSAA or Compatibility ignores it here is unknown, so the change cannot be verified and was not kept. The hard hairline edge is visible only at about 1 m.

## SC-HUM-07-R7 — The pilots' hands hold the transmitter by contact (2026-10-25)

**Measurement (Blender MCP, posed pilots, BVH of the transmitter surface).**
- Thumb tips sat 25–32 mm from the transmitter: they aimed at the sticks without touching them.
- Index and middle tips sank up to 16 mm into the housing.
- Ring and little fingers floated 13–28 mm off it.

**Change ([generate_people.py](../../../../tools/scenery/population/generate_people.py)).**
- The thumb's first-joint aim is replaced by an IK over its three joints onto the stick tip.
- `fit_fingers_to_surface` scales each finger's grip flexion, 0–2× in 0.05 steps, so the tip rests `FINGER_REST_GAP_M` (2.5 mm) outside the transmitter surface and never inside. The generator logs the result as `FINGER_FIT`.
- Both are computed from the transmitter mesh, so the other team's final T12D gets a fitted grip on regeneration.

**Results.**
- Thumb-to-stick distance 0 mm on both pilots.
- Finger gaps 1.9–3.7 mm, all outside. The generator reproduced the MCP prototype's values exactly.
- MCP renders, front and over the shoulder: the fingers wrap the rear grips and the thumbs sit on the sticks.
- Game-renderer close-up at 0.75 m: the hands read as holding the transmitter.

**Verification.**
- Only the two pilot GLBs change; the atlases are identical.
- Native capture: motion, pause, reset, wrap and wind pass.
- `test_landscape_population_assets`, `test_field_people_gaze`, `test_scenery_build`, `test_field_projected_shadows` and `test_outfits.py` pass.
- Only fingertips are tested against the surface; middle phalanges are checked visually.

## SC-HUM-07-R8 — Neck straps on the two flight-line pilots (2026-10-25)

Planned with the `blender-director` skill (route: `prop-artist`, `realistic-style`, `godot-export`, `qa-review`; `openrc-blender` rules win), prototyped through the Blender MCP on the posed pilots, then built by [generate_people.py](../../../../tools/scenery/population/generate_people.py) (`build_neck_strap`).

**Strap.**
- A flat black nylon ribbon, 20 × 2 mm, 240 triangles. A loop lies 4 mm off the clothing around the neck and meets at the sternum. A tail runs to the transmitter's handle bar, which is the topmost transmitter vertex on the centre line.
- The material is `RC_Transmitter_Strap`: a swatch in the shared atlas and rigid class 4, like the transmitter. It adds no draw.
- The tail end comes from the transmitter mesh, so the final T12D reattaches on regeneration.

**Iterations the QA loop caught.**
1. `test_field_people_gaze` failed: strap vertices behind the neck fell inside the runtime head-turn band (eye height − 0.15 m), so the neck would have turned through a rigid strap. The loop now stays 3 mm below that band, measured on the **posed** eyes; the rest mesh had given a 6 mm higher band for the veteran's `standing03`.
2. The loop was too wide, reading like a harness: a horizontal ray toward the neck axis hit the shoulders first.
3. A nearest-point projection then hid the loop under the shirt, on the body mesh.
4. The loop is now projected onto clothing only: it rings the veteran's T-shirt collar and passes under the polo collar.

**QA verdict (`qa-review`): SHIP WITH NOTES.**
- Budgets: pilots 8,280 and 9,039 triangles (≤ 9,200 with the transmitter allowance), one draw each, automatic LOD 8,280 → 4,139 → 2,064 (polo).
- Game-renderer captures: three-quarter, profile and chest views of both pilots.
- No blockers. Minor: the polo collar flaps hide part of the loop.
- `test_landscape_population(_assets)`, `test_field_people_gaze`, `test_scenery_build`, `test_field_projected_shadows`, `test_landscape_collision_support` and `test_outfits.py` pass. Motion, pause, reset, wrap and wind pass.
- Diffuse atlas `422b4a26…`: the strap swatch moved every person's UVs, so all 11 GLBs change.

## Optimization round (2026-10-25)

Audited with the `asset-optimization` skill through the Blender MCP and the game renderer.

| Item | Measurement | Decision |
| --- | --- | --- |
| Atlas texture memory | Diffuse 14.7 MB and normal 3.7 MB of VRAM (S3TC with mipmaps). Native A/B of all 11 people with import `process/size_limit` 2048/1024: at 5 m the worst person had 4,877 changed pixels, all in the fine shirt stripes and invisible at ×2 zoom; 250 px at 15 m; 15 px at 40 m | **Adopted**: 3.75 + 0.94 MB, **13.7 MB less (75 %)**. Flight-line pilots are 13 m or more from the player. `test_outfits.py` now requires the limits |
| Skin hidden under clothing | 5,529 of 83,955 triangles (6.6 %), counted only where clothing covers the face in three directions within 6 cm | **Not done**: about 500 triangles per person (1.5 % of the population budget), with a risk of gaps where the hem moves in the wind or the neck turns under a collar |
| Draws and materials | One draw and one material per person; Godot LODs at 15 m and beyond (pilot 8,280 → 4,139 → 2,064) | Already optimal |
| Rebuild workflow | Each round hand-ran 11 generations, the merge, packaging, install and manifests | `rebuild_people.sh` and `install_people.py` ([README](../../../../tools/scenery/population/README.md)) |
