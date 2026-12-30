# Cars, crawlers and tracked vehicles

One session, camera, garage, damage model, recorder and replay serve every ground vehicle. A new one costs a data file, a GLB, a visual adapter and registration. Only new physics touches the shared law.

Read first: [data and signs](../../../../docs/plans/rc-monster-truck.md#3-architecture-and-state-contracts), [coordinates and articulation](../../../../docs/plans/rc-monster-truck.md#132-coordinates-and-articulation-contract), [launch and laboratory](../../../../research/rc-monster-truck/README.md). For tracks add [the groomer plan](../../../../docs/plans/rc-tracked-groomer.md). Skip the dated `RCV-*` evidence unless you trace a number.

## Steps

1. **Pick the nearest car.** Bisonte MT8 (electric 4WD, the one for most cars), Monster Car 2 (nitro and clutch), Sendero 318 (crawler with ESC speed loop), Névé 360 (tracks). The loader knows only `electric_4wd`, `nitro_4wd` and `electric_tracks`, so a two-wheel-drive car is new physics.
2. **Model.** Origin at the chassis datum. Four wheel pivots and meshes named `Body`, `Frame`, `Bumper_F` and `Bumper_R`. The bumper camera and the dents depend on those names.
3. **Data.** `app/data/vehicles/ground/<stem>.json`, format `openrc-ground-vehicle`. Every number is `{value, unit, kind, source}`. Write a generator with `--check`. Copy `research/rc-monster-truck/build_vehicle_data.py` or the one in `monster-car-2/`. The Sendero and Névé have none for their numbers. The loader checks types, signs and inertia. It does **not** check sag, frequency, damping, top speed, or that the GLB matches, so use the table below. Renew the `geometry_source` hashes after each export.
4. **Loader and catalog.** Path and `match` branch in `app/physics/ground_vehicle/vehicle_data.gd`. `IDS` and `ENTRIES` in `app/vehicles/ground/vehicle_catalog.gd` with `nitro`, `crawler` and `tracked` flags, camera scale and garage pose.
5. **Adapter.** `app/vehicles/ground/<stem>_model.gd` with `build(skin)` and `draw(...)`. Copy `mt8_model.gd` for independent suspension, the Sendero for solid axles or the Névé for tracks.
6. **Preview.** A branch in `app/ui/home_vehicle_preview.gd`. Without it Home builds the model on the main thread.
7. **Voice.** Electric cars share one sound with 8:1 gearing and a 14-tooth pinion. Add a voice in `ground_scene.gd` if that is wrong for yours.
8. **Test.** Copy `test_rcv_sendero.gd`: settle, top speed, steer, brake, reverse, checkpoint, exact replay. Then `test_rcv_vehicle_data`, `test_rcv_passivity`, `test_rcv_session`.
9. **Ride height on the practice course.** A low car starts at truck height until its ID joins the list in `app/sim/ground_vehicle/session.gd` that holds `sendero-318`.
10. **Register.** [Telemetry, God Test, translations, paints, roster](registration.md#activities).

Only for new physics: change the GDScript law **and** the C++ in `research/rc-monster-truck/native/src/`, raise `SOLVER_VERSION` and rebuild on a build host. A stale library falls back to the script, which is correct and slow.

## Sanity ranges

Engineering limits around today's cars, not measured rules. [Values for each car](../../../../docs/research/vehicle-fleet-2026-12-30/fleet-tables.md#ground-vehicles).

| Quantity | Range |
| --- | --- |
| Track ÷ (2 × CG height) | at least 1.2, or it rolls over in normal turns |
| Static sag | 10–35 % of travel, unless preloaded or a stiff bogie |
| Body frequency, damping ratio | 2–6.5 Hz, 0.3–0.8 |
| Wheel-hop frequency | below 40 Hz, for the 240 Hz step |
| Wheel inertia | 0.4–1.0 × corner mass × r². More if it carries belts or gears |
| Inertia | Ix + Iy > Iz in every order |
| Brake force | 0.6–1.0 × weight |
| Top speed | no-load wheel speed × tire radius, then compare with the class |

## Shared limits to check against your car

The first three are optional parameters. **A file that omits them gets the MT8's water and damage, and no air drag, without an error.** Give all the values of a group or none. `FIELD_GROUPS` in `vehicle_data.gd` lists them.

- **Water:** `water_cell_*` and `water_wheel_*`. The MT8 displaces 2.6 L, so a car under about 2.6 kg floats with its values. Check with `test_rcv_vehicle_water`: the tires must stay on the lake bed and the car must drive.
- **Damage:** `impact_*_energy_j`. The MT8 needs 180 J to destroy a body face and 300 J for the drive. Choose energies your car can reach, then add it to `test_rcv_impact_scale`.
- **Air drag:** `drag_area_m2`, the frontal area × an estimated coefficient. It sets the top speed above about 15 m/s. `test_rcv_air_drag` checks it.
- **Energy:** electric cars never run out. Only nitro burns fuel.
- Damage reduces drive, and steering on tracks. There is no breakup. Repairs cost money: add your vehicle to the [price list](damage-and-costs.md#cars-tracks-and-boats).
- Crawler and track fields belong to one `drive_configuration`. A nitro crawler is refused.

Steering, checkpoints and events belong to the session. The vehicle ID is `_vehicle_id` there, `id` in the JSON, and absent in the catalog entry.
