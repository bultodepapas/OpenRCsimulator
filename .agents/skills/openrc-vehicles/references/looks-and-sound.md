# Looks and sound

Read the README of the nearest vehicle first: `assets/aircraft/a10-thunderbolt/` for a jet with paint in three sizes, `assets/aircraft/impulso-xl/` for an electric airplane, `tools/boat/` or `tools/ground/` for the rest. The contracts are [model packages](../../../../docs/aircraft/model-packages.md) and [Blender delivery §2–4](../../../../docs/aircraft/BLENDER-AIRCRAFT-DELIVERY.md#2-package-and-reproducibility). Use [openrc-blender](../../openrc-blender/SKILL.md) for assets and [openrc-skins](../../openrc-skins/SKILL.md) for paint. Skip the F4U and Timber handoff letters.

## Airplane steps

1. **Freeze the source.** Put a delivery in `assets/source-deliveries/` or `assets/aircraft/<id>/source/` and never edit it. Write `assets/aircraft/<id>/README.md` with author, tools, commands and scale. Add rows to `ASSET-LICENSES.md` and `docs/AIRCRAFT-LICENSING.md`. No test checks the rights, so ask the owner for them now.
2. **Export with a script.** The A-10 and Impulso builders write the GLB and `app/aircraft/<stem>_geometry.gd`, and both have `--check`. The A-10 one also needs its delivered GLB through `--source`.
3. **Bind the nodes** in `assets/aircraft/<id>/model-bindings.json`: hinges, propeller, wheels, datum, retraction, crash provider. Add the family to `MODEL_REGISTRIES` in `research/aircraft-standardization/build_models.py`.
4. **Bind paint, smoke and light slots** in `assets/aircraft/customization-bindings.json`.
5. **Generate** in the [registration order](registration.md#2-generate-in-this-order).
6. **Set the FPV mount** in `app/render/camera/fpv_stock_mounts.gd`: family, manifest hash, nose station. Repeat it after every manifest change.
7. **Check the drawn propeller.** `airplane.gd` scales it to the physics diameter only for glow, shaft and four named electric families. Add a new electric family to that list.
8. **Add paint.** One factory finish is enough to ship. Alternatives go in `app/data/vehicle_paints.json` with Low, Medium and High.
9. **Player paint kit**, or the family in `NO_KIT` in `app/tests/test_skin_fleet.gd`. The kit builder runs inside Blender.
10. **Test.** Copy `test_impulso_xl_visual.gd`. Then `test_aircraft_render_contract`, `test_fpv_stock_mounts`, `test_vehicle_paint`, `test_smoke_outlets`, `test_night_kit`.

Home draws the preview live. A new vehicle needs no stored picture.

## Conventions

| Item | Rule |
| --- | --- |
| Axes | Metres. +X right, +Y up, nose −Z. From Blender: `(x, z, −y)`. Every node at scale 1 |
| Physics to model | `(right, up + model_y_thrust, aft + model_z_le)` |
| Hinges | `*_hinge`, turning about local +X. The sign lives in the geometry file |
| Control signs | Aircraft data: trailing edge down and left are positive. Pilot side: up and right |
| Wheels | Axle on +X. **Everything under the axle node spins**, so keep wires, forks and brackets outside it |
| Propeller | It must turn clockwise seen from behind, with the leading edge first. In a GLB, name the node `propeller_spin` or similar, directly under a thrust frame. **The name `propeller` is refused**, because the loader creates that node. `rotor.axis` in `model-bindings.json` is the shaft, pointing forward or aft: the game reads which from the built node and turns it the right way for any engine |
| Crash sections | `openrc_section` on every mesh and moving pivot ([values](damage-and-costs.md#airplane)) |
| Detail | Godot makes the mesh levels on import. Do not ship copies |
| Size | 175,000–500,000 triangles in recent airplanes. Each surface is a draw call: 70 in the A-10, 236 in the Impulso ([fleet](../../../../docs/research/vehicle-fleet-2026-12-30/fleet-tables.md#models)) |

**The propeller has a fleet test.** [test_propeller_direction.gd](../../../../app/tests/test_propeller_direction.gd) builds every catalog airplane and checks, against its flight data, that each propeller turns clockwise seen from behind and that its blades push forward with the leading edge first. A mirrored blade fails it. On a twin with one drive, both sides need the same propeller, not a mirrored pair. `test_airship_assets.gd` does the same for the blimp.

## Other families

| Family | Model made by | Code to touch |
| --- | --- | --- |
| Ground | `research/rc-monster-truck/`, `tools/ground/` | `app/vehicles/ground/<stem>_model.gd`, GLB hashes in the data file |
| Boat | `tools/boat/` | `app/vehicles/boat/visual.gd`, `boat_scene.gd` |
| Floatplane | `assets/aircraft/heron-110/generate.py` | `app/vehicles/floatplane/heron.gd` |
| Glider | `assets/aircraft/glider-trainer/build.py`, `verify.py` | `app/vehicles/glider/glider_visual.gd` |
| Blimp | `assets/aircraft/rc-blimp-5m/export_blender.py` | `airship_catalog.gd`, `airship_visual.gd` |
| Quad, helicopter | See [rotors and blimps](rotor-and-airship.md) | |

An activity vehicle needs at least two finishes in `app/data/vehicle_paints.json` when it uses stock paints, with sources in the shared `app/assets/vehicle-paints/SOURCE.txt`.

## Sound

`profile_for` in `app/audio/powertrain_audio.gd` picks the family (electric, glow, gasoline, turbine) from the physics data. You add:

- **Blade count**, if it is not 2, in `propeller_blade_count` of `app/audio/flight_audio.gd`. The second table in `powertrain_audio.gd` is not used for sound. Keep both equal. Add the row to `test_engine_sound.gd`.
- **An unusual engine**: the family in `powertrain_audio.gd` and the mechanical noise in `flight_audio.gd`.
- **Cars, boats and rotors** have their own voices. The shared electric car voice assumes 8:1 gearing.

Read "Installed family selection" in the [audio plan](../../../../docs/AUDIO-PLAN.md) before you add a voice. Nobody has heard a vehicle until someone listens on a machine with sound. Say so in the handover.

## Fails without an error

- A stale manifest hash removes the FPV view, and on some airplanes the light shadow model.
- A material name shared by unrelated parts paints both. Bind the node instead.
- `thrust_line_offset` is measured from the fuelled balance point. Checked against `plan_cg`, a correct propeller looks 5–24 mm out of place.
- Editing a shared lighting or smoke source renews the customization hashes of every family. Regenerate them.
