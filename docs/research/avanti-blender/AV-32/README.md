# AV-32: audit and rework of the jet's finishes

2026-12-26 · **Status: implemented and checked in software. Player review, real-GPU cost and native macOS captures are open.**

- The factory paint and the eight stock finishes were photographed from twelve angles and compared with photographs of real A200s, warbirds and veneer work.
- Seven finishes were redrawn or repaired, and "Avanti Clásico" was added. Élan 35 keeps its artwork.
- Defects shared by every finish were fixed at their source: dark shards inside the canopy, wrong-colour lines along the hinges, hardware left in factory colours and paint that lit itself.
- Geometry, UVs, physics and player kits are unchanged. `avanti_s.glb` was not edited.

Prefix: AV-32. [Jet scope](../../../AVANTI-S-PLAN.md) · [Recipes](../../../../tools/skins/recipes.md#avanti-artwork) · [Skin standard](../../../plans/vehicle-skin-quality.md)

![The nine finishes after the rework](finishes.jpg)

![Before on the left, after on the right](before-after.jpg)

## Defects shared by every finish

| Defect | Cause | Repair |
| --- | --- | --- |
| Dark shards inside the canopy | The exported glass is a closed shell drawn on both sides, so its far wall shows through | New `cull` field in the registry; the jet's glass draws only its outer face |
| Wrong-colour lines at flaps, ailerons and elevators | Hinge coves share texels with the skin and could win them in the bake | Wing and tailplane positions now come from the exact UV layout instead of a raster of the mesh |
| Bright gold tail ring and blond plywood in the wheel wells | No finish covered those materials | Steel ring and dark plywood in the shared base rules |
| Factory paint and carbon trim lit themselves | The GLB adds 18 % of the paint image as emission, so the jet glowed at dusk | Emission off in the shared base rules; only the neon, furnace and instrument details glow |
| Glowing finishes too bright at night after a switch in Home | Repainting a parked model skipped the step that follows the exposure (about five times too bright at −12° sun) | `vehicle_paint.gd` now holds the glow of the new finish too, for every vehicle |
| Factory paint without lacquer | The importer drops the clearcoat authored in the GLB | Restored in the registry for the factory finish |
| Metals and lacquer judged too dark | The preview tool and two guides still assumed no sky reflections; the game has reflected the sky since 2026-12-24 | Preview default and guides corrected |

## What each finish got wrong, and what changed

| Finish | Before | Now |
| --- | --- | --- |
| Avanti Clásico | Did not exist; the best-known A200 scheme was missing | Red, blue, white and gold curves traced from photographs, over the whole airframe |
| Verde Neón Carbono | Opaque gold canopy, weak carbon, scattered labels, white slashes | Visible twill, large black numbers, labels in clear places, smoked glass |
| Sabre Plata | Chalky metal, same tone above and below, marks across joints | Clean metal with small tone changes between panels, leaning yellow band, red tips below |
| Steampunk Cobre | Brown and dirty, clashing fences and doors | Clean copper, brass and blued iron, readable gear train, verdigris below |
| Camuflaje Selva | Dark and hard to read in flight, dark hardware on a pale belly | Four readable tones with soft edges, shark mouth, pale belly |
| Marquetería Real | Dark, same tone above and below, muddled patterns | Fan inlay on wings and fin, planked deck, satinwood flanks, brass fittings |
| REVOC Custom | Flat colour on 91 % of the area, factory cockpit | Lacquer, shell joints, graphite canopy surround with a red coachline, matched cockpit |
| JETI Ruby | Flat silver, smudged bevels | Real lacquer, crisp ruby tips, cooler silver, matched glass and cockpit |
| Élan 35 | Best of the set; gold tail ring and factory hinges | Hardware repairs only |

## How it was judged

- Two read-only helpers measured coverage, contrast between neighbouring parts, UV density, texture content and tiers. The lead reviewed every capture, wrote the plan and made the changes.
- Each finish was captured before and after at High detail from the same twelve angles: six of the whole jet and six close.
- Reference photographs stay in the ignored `references/avanti-liveries/` folder with their source addresses.

## Verification

Run on the Linux development VM, headless or with software rendering:

- `test_vehicle_paint` 2,815 checks, `test_skin_fleet` 1,074, `test_home_parked_paint` 79 (now also compares glow at an evening exposure), `test_skin_bindings` 45, `test_skin_quality` 33, `test_custom_skin` 61, `test_home_skin_favorites` 24, `test_lighting_skins` 18: no failures.
- `audit_stock_paints.py` (16 families, 980 rules, 259 images), its tests, the player kit tests and `check_revoc.py`: pass. The generator reproduces the committed Avanti Clásico doors.
- Every finish viewed in Compatibility at High with the imported full-size textures; seven also viewed at Low. The factory paint and all nine finishes also viewed in Forward+ (software Vulkan) from the front quarter, without shader errors.
- The set adds 2.1 MB of source images.

Not checked: Metal, Windows, frame cost on a real GPU, and a player's opinion.

## Known limits

- The leading-edge vertices sit in the middle of the wing image. The first 3 mm below the edge shows a fine dotted line from very close in front. Fixing it needs a split seam in the GLB, which would invalidate player kits.
- Left and right wings share one image, so a wing cannot carry readable lettering or a different mark on each side.
- The nose door and fences have no usable UVs and keep plain, matched colours.
