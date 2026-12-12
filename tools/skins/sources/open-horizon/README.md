# Open Horizon: blimp art direction

Research checked on 11 December 2026, before authoring the covering:

- [OpenAI's website](https://openai.com/) places useful assistance and applications
  of research at the centre of its presentation.
- [OpenAI's design guidelines](https://openai.com/brand/) describe a balance of
  human warmth and geometric precision, with generous space around its marks.
  The wordmark and Blossom have separate uses; their artwork must retain its
  proportions and approved monochrome treatment.
- [The Charter](https://openai.com/charter/) centres broad benefit, safety and
  cooperation. The visual interpretation here is an open horizon: an ordered
  field of points becomes outward, flowing trajectories.

The warm ivory, graphite, peach, lavender and sea-glass accents are an original
OpenRC composition, not an assertion of an official OpenAI palette. Flat coated
fabric, restrained sheen and quiet lettering fields suit a real airship surface.

## Reproduce

Run the pinned visual venv's Python on
[`build_airship_open_horizon.py`](../../build_airship_open_horizon.py), then with
`--check`. Pillow 12.3.0 and NumPy 2.5.3 produce six byte-checked PNGs: a
4096 × 2048 envelope, 2048-square gondola and four 512-square door/fixed-fin maps.
`--output-dir` supports a separate reproducibility directory. `--only envelope`
and `--only details` restrict a bake or check during authoring; use the default
`all` for final verification.

The generator projects artwork in the actual model's metre coordinates through
its existing UVs. Each envelope flank has independently upright lettering.
The original Histórico GLB and its exporter manifest remain unchanged. Source
pins checked by the generator:

| Source | SHA-256 |
| --- | --- |
| `app/assets/airships/rc-blimp-5m/historico.glb` | `525d17e8af1f311b49a065446b439fcc1bc1f475ae21f84cd453afa10f6de4e0` |
| `app/assets/fonts/NotoSansCJKjp-Regular.otf` | `68a3fc98800b2a27b371f2fb79991daf3633bd89309d4ffaa6946fd587f375b5` |

The model comes from the [owner's existing delivery](../../../../assets/aircraft/rc-blimp-5m/README.md).
Lettering uses the bundled Noto font under its
[SIL Open Font License](../../../../app/assets/fonts/OFL-NotoSansCJK.txt).
The lines, points, palette and layout are generated original artwork.

## Sponsor artwork

The owner confirmed permission to use OpenAI's marks and the requested sponsor
acknowledgment in this distributed skin on 11 December 2026 in the authoring
conversation. This is the owner's permission statement, not an independent
verification of the sponsorship. OpenAI retains its copyright and trademark
rights; the marks are not covered by the repository's code license.

The official source archive is
[OpenAI-Logos-2025.zip](https://cdn.openai.com/brand/OpenAI-Logos-2025.zip), SHA-256
`b2c4cd1e86bbe76bdc4946a72d014efa455240c177f4878fd68cc9b88c71d2ec`.
The two PNG entries below are preserved byte for byte beside this record. The
generator extracts their alpha masks, trims only empty transparent padding and
projects the complete black artwork at its original physical aspect. No source
ink is cropped, stretched, recoloured or filled with imagery. The isolated
Blossom sits on the crown, separately from the wordmarks on the flanks. The
OpenRC name has comparable size and a separate graphite field.

| Archive entry under `OpenAI-logos(new)/PNGs/` | SHA-256 |
| --- | --- |
| `OpenAI-black-wordmark.png` | `fdcf43c956d70530517f8bc519b527adb6253dbf45ba7cfeb831fc9ed732f879` |
| `OpenAI-black-monoblossom.png` | `47aafab7d76a62cf6f693f5526ce8ad8ed896428bdd394eccdb267e727850a67` |

The source PNGs remain outside runtime assets; only their baked artwork ships
in the covering. Follow the linked OpenAI brand guidelines for any further use.

## Second design audit

The second pass inspected both flanks, crown, belly and front/rear quarters,
then close-ups of the gondola, both side motors and deflected fins. Independent
visual review and source-geometry inspection informed these corrections:

| Finding | Final treatment |
| --- | --- |
| Crown Blossom touched the acknowledgment in elevated views. | A complete, smaller badge sits forward on the nose crown, separate from the flank wordmarks. The acknowledgment sits in its own ivory strip below the flow. |
| The aft caption crossed the trajectories; dense dots read as dirt. | Five lower trajectories and a lighter, sparser point field leave quiet fields for both names and the caption. |
| Dark gondola and motor cases hid the model's shapes. | Ivory shell and cases, graphite sill, sea-glass keyline, smoked glazing and contrasting seals reveal the existing construction. Fittings retain restrained partial-metal finishes. |
| Small gondola lettering showed a mirrored impression through the windows. | Omit the serial from the thin shell; retain paired service witnesses on solid lower panels. |
| The inherited propeller tip boundary was ragged in close-up. | Continuous graphite blade/tip colour and ivory spinners. Node rules leave structural aluminium separate. The stock neutral speed disc remains. |
| Fins needed a related detail without cutting an emblem at a hinge. | Three separate fixed-fin maps carry sea-glass cuffs and paired graphite witnesses. Their marks end before z=1.88 m; moving fabric begins at 1.912 m. |

The shell, door and three fixed fins have separate maps because their UVs differ.
The rotors have no UVs, and the static hardware uses a single UV coordinate;
their finishes therefore use registry material/node rules. No geometry, UV,
hinge, light, blur or simulation changes are part of this pass. Original logo
artwork and its physical aspect remain unchanged.

Use [`airship_paint_preview.gd`](../../airship_paint_preview.gd) for focused
authoring at `--size=1920x1080`. `--focus=x,y,z --zoom=N --views=...` frames parts;
`--vector-deg=0..120`, `--fin-deg=-20..20` and `--rotor-speed=0..1` pose the
production visual adapter on detached state. The stern vector is capped at 90°.
These stills inspect hinge clearance and the speed disc, not flight dynamics.
The cabin views use focus `0,-.575,-.96`, zoom 9; the port rotor uses
`-.578114,-.168617,-.898142`, zoom 13, front/front34. Use zoom 0.75 for complete
top/below views. Keep captures in ignored scratch.

## Generated outputs

All paths below are under `app/assets/vehicle-paints/rc-blimp-5m/`.

| PNG | Bytes | SHA-256 |
| --- | ---: | --- |
| `open_horizon_envelope.png` | 777,851 | `c7543dd2dd1a127a4edc795df180aa0fee3b8b98fc6fca7caf9264e0c017e7b1` |
| `open_horizon_gondola.png` | 95,128 | `52835151204aead9e9b9e78359bc4a4daaa7e96a0b2d535f4983c21273609660` |
| `open_horizon_door.png` | 6,510 | `723bc10990613f0dac1a3c3fe9e789037fcf8e04c4dd88443fd2d5b88cce7bde` |
| `open_horizon_fin_port.png` | 5,321 | `7e327f1e9a2b9c32aa74678d57202cefea6a30dffcd4a6fa1952b68c49a00981` |
| `open_horizon_fin_dorsal.png` | 5,241 | `5ba7a3a75494cceb9d070a66d17eb5251dddb47e53f775f621525e8aa298ada0` |
| `open_horizon_fin_starboard.png` | 5,522 | `0a8d20d204d610f04e8f57747ccdc365e707823b5ae46db90fc61a26ac5c5267` |

## Visual verification on 11 December 2026

Godot 4.8-beta2 production builders were inspected in 1920 × 1080 studio views
at High detail: both flanks, top, belly, front/rear quarters, cabin close-ups,
both side motors, 20° fin deflection and a posed 80% shaft-speed/90° vector view.
Independent review confirmed removal of the mirrored cabin serial and ragged
blade-tip colour boundary, and clear space around the complete crown Blossom.

The running app was then inspected at 1920 × 1080 window and root-viewport pixels,
3D scale 1.0, Compatibility on Linux llvmpipe. Both the full landscape and skin
used Low detail from launch (`OPENRC_SCENE_DETAIL=low`), rather than rebuilding
only the aircraft's materials. Paused activity views at tick zero covered both
flanks, top, belly and a three-quarter view; Home showed the saved skin at
evening light. These are visual checks, not target-hardware performance evidence.
The original three GLBs and exporter manifest remain byte-identical to baseline
`84ffddbe2`.

The generator's full `--check` passed for all six maps from a fresh Git archive
of its pinned inputs and outputs (tree `a2e43840c4ae9a888f913aa77f1a31e206186931`).
The generator and paint family still matched the inputs used by the final
renders. Source pins and output hashes above identify the reproducible artwork.

Final checked headless runs passed: vehicle paint (2,151 checks), blimp
presentation (110), asset/articulation parity (21) and Home/activity (22), all
with zero failed assertions or engine errors. Presentation checks cover all five
new detail bindings, untinted colour maps, transparent glazing, rotor material
isolation, source mesh identity and Low. The activity check selects Open Horizon
in Pause, reloads its saved preference and returns to Home with the skin selected.
Existing scenery UID path-fallback warnings and the expected rejected-presentation
warning remain. These focused checks do not constitute the complete CI suite.

Reproduce the app views through the [debug bridge](../../../debug/README.md),
using an isolated profile and the stated resolution. `--airship=open_horizon`
opens the paused activity directly. Without that argument, choose the blimp in
Home and select **Open Horizon · OpenAI**. Use separate launches for direct
activity and Home: leaving a direct activity intentionally quits the app.
