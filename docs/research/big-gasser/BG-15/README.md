# BG-15: audit and rework of the Big Gasser's finishes

2026-12-26 · **Status: implemented and checked in software. Player review, real-GPU cost, Metal and Windows are open.**

- All ten finishes were photographed from twelve angles and compared with photographs of large aerobatic models and the airplanes they pay tribute to.
- Base, Hot Rod and Transparent have new coverings. Silver Mustang, Blackbird, Fauxrari, Monza and both Diamonds were repaired and refined. Delirio keeps the owner's artwork.
- Shared faults were fixed at their source: smeared artwork on the fuselage and fin, paint on hidden inner walls, a plain propeller, and glass drawn twice.
- Geometry, UVs, physics and player kits are unchanged. No GLB was edited.

Prefix: BG-15. [Big Gasser plan](../../../plans/big-gasser.md) · [Recipe](../../../../tools/skins/recipes.md#big-gasser-finishes) · [Skin standard](../../../plans/vehicle-skin-quality.md)

![Rear quarter, before and after](before-after.jpg)

![Nose, before and after](nose.jpg)

The ground in the "before" captures is grey-blue and in the "after" captures it is grass. Light, sky and cameras are the same.

## Defects shared by several finishes

| Defect | Cause | Repair |
| --- | --- | --- |
| Stretched, blurred artwork on the fuselage flanks, fin and cowl of Base, Hot Rod and Transparent | The exported images are read through coordinates that collapse on vertical sides | The covering is now drawn from the airplane's own dimensions in a shader. Each mark is placed in millimetres and has no seam |
| The delivered liveries could not receive a finish at all | The registry had rules for named skins only; the four delivered models all counted as "factory" | New `liveries` section, one entry per delivered model |
| Logos visible inside the cowl through the cooling outlet | Cowl and wheel pants have a modelled inner wall that took the paint | Inner walls are painted plain |
| Saw-tooth colour edge along the leading edge | Top and bottom colours were chosen from vertex normals | Chosen by height, with a 4 mm lap as on a real covering job |
| Toy-like propeller | One plain dark material | White tips and a red band, which also show in the spinning disc |
| Milky canopy | The glass was drawn on both faces | Only the outer face is drawn |
| Bright metal horns and gear on dark schemes | No skin covered them | Dark nylon horns; lacquered gear on Blackbird, Fauxrari and Monza |

## What changed in each finish

| Finish | Before | Now |
| --- | --- | --- |
| Base | Smeared sunburst, blurred registration, plain red cowl | Crisp sunburst with dark edging, lettering, fin checks, two-colour cowl and pants, and a checked underside |
| Hot Rod | Blurred flames that stopped at joints, flat black | Flames that run across cowl, wings, tail and pants, coachlines, number discs, candy-red underside |
| Transparent | Pale film, tail without a scheme, faint registration | Dyed film over the real frame, sunburst on every surface, white trim and checks |
| Silver Mustang | Same grey everywhere, "123" under the tailplane | Bare-metal body and silver-lacquer wing as on the real fighter, serial 413123 on the fin, mitred lettering |
| Blackbird | Flat black with heavy red outlines | Heat-bleached corrugated inner wing, panel tones, thinner and fewer red lines |
| Fauxrari | Same red and layout as Monza; lettering upside down on one shoulder | Scarlet, ivory underside with a red 27, lettering upright on both sides |
| Monza 27 | Same red as Fauxrari, stretched sponsor plates | Deep red, yellow underside with black lettering, sponsor plates in their own proportions |
| Diamond (both) | Grey and foggy, solid shadow, GP123 as a black lump | Clearer stones, a broken shadow, and readable castings on the GP123 |
| Delirio | Owner's artwork, sound | Canopy and propeller only |

## How it was judged

- Three read-only helpers measured coverage, materials and design. The lead reviewed every capture, wrote the plan and made the changes.
- Each finish was captured before and after at High detail from the same twelve angles: six of the whole airplane and six close.
- Reference photographs stay in the ignored `references/big-gasser-123/liveries/` folder with their source addresses.
- Left alone on purpose: Monza's sponsor names, Delirio's drawing and the size of Diamond's facets.

## Verification

Run on the Linux development VM, headless or with software rendering:

- `test_vehicle_paint`, `test_big_gasser`, `test_home_parked_paint`, `test_custom_skin`, `test_skin_bindings`, `test_skin_quality`, `test_skin_inventory`, `test_skin_fleet`, `test_skin_tools`, `test_aircraft_detail`, `test_propeller_blur`, `test_projected_shadow`, `test_home_preview_geometry_cache`, `test_home_skin_favorites`, `test_livery_picker`, `test_lighting_skin_patterns`, `test_procedural_skin` and `test_cloud_shade`: no failures. `test_vehicle_paint` now checks the finish of each delivered model and that a player kit still starts from the imported film.
- `audit_stock_paints.py` (16 families, 1,017 rules, 259 images) and its tests pass. The six image generators reproduce their files in the pinned visual environment.
- `check_cloud_shade.gd`: every new shader matches the engine's own light. One failure belongs to `campfire_fuel.gdshader`, which this work does not touch.
- All ten finishes viewed in Compatibility at High. Eight viewed at Low, and nine in Forward+ (software Vulkan), without shader errors.
- In the running game: nine finishes selected in turn in the skin picker, then one flight, without errors.

Not checked: Metal, Windows, frame cost on a real GPU, ray tracing, and a player's opinion.

## Known limits

- Silver Mustang's flanks mirror the grass, as polished metal does. On a green field they read slightly olive.
- Where the game draws a projected shadow instead of a shadow map, Diamond's shadow stays solid.
- Monza's winged-horse shield stays close to a well-known car maker's crest. Keeping it is the owner's decision.
