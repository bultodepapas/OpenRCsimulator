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
`--check`. Pillow 12.3.0 and NumPy 2.5.3 produce the byte-checked 4096 × 2048 atlas.
`--output-dir` supports a separate authoring/reproducibility directory.

The generator projects artwork in the actual model's metre coordinates through
its existing cylindrical UVs. Each flank has independently upright lettering.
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

## Verification on 11 December 2026

The generator's byte check passed from a fresh Git archive of its final inputs.
The final atlas is 969,220 bytes, SHA-256
`7327769c7ca6cd72e52c63d468c0f548235cd28ae6049cfa14e8519c8aa024c9`.
The original three GLBs and exporter manifest are unchanged.

Godot 4.8-beta2 checked runs passed: vehicle paint (2,104 checks), blimp
presentation (102), asset/articulation parity (21) and Home/activity (22).
The activity check explicitly selects Open Horizon in Pause, checks the accepted
tick, reloads the saved preference and returns to Home with that skin selected.
The presentation check covers instance isolation, stock restoration and Low.
Existing scenery UID fallback warnings remain; these are scoped software checks,
not the full CI suite or hardware-performance qualification.

The production builders were reviewed in Home and the blimp activity. Final
activity captures show both flanks, crown, underside and a three-quarter view at
1920 × 1080 output and viewport pixels, with 3D scale 1.0. They used Compatibility
on Linux llvmpipe, High detail, at paused tick zero. A further render rebuilt the
blimp's materials at Low in the existing High world; this reviews the skin's Low
finish, not the complete Low landscape preset. Reproduce visual review through
the [debug bridge](../../../debug/README.md) with `--airship=open_horizon`, an
isolated profile and the stated resolution. Orbit around the paused model and
inspect the crown, both flanks and underside; keep captures in ignored scratch.
