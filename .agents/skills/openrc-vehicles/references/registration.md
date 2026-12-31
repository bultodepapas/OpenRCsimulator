# Registration, generated files and tests

About fifteen registries must know a vehicle's ID, and most of them stay silent when it is missing. Two tools find the gaps:

```sh
# What a finished vehicle of the same kind touches. Use the newest one.
rg -l 'a10[-_]thunderbolt|impulso[-_]xl' app research tools assets docs -g '!app/assets/**'
# What yours still lacks. Read-only, about a second.
python3 .agents/skills/openrc-vehicles/scripts/vehicle_status.py YOUR-ID
```

IDs use hyphens and file stems use underscores: `impulso-xl` and `impulso_xl.json`. Do not reuse `skywalker-x8`, an old alias. A deliberate omission goes in a named list with a reason, never in silence.

## 1. Airplane: files you write

| File | If you forget it |
| --- | --- |
| `app/app_state/aircraft_catalog.gd` `ENTRIES`: `id, visual_family, name, short_name, summary, status, status_note, data`. Add `battery_data` for a pack, `variant_of` and `variant_label` for a variant | The airplane does not exist |
| `app/physics/wheel_profiles.gd` with `app/data/ground/<stem>/wheel_profiles.json` | Wheels do not rotate |
| `app/render/airplane.gd`, only for a linkage, crash or visual adapter or a new electric propeller | Wrong propeller size, still parts |
| `app/statistics/profiles.gd`, matching the generated contacts within 1e-6 m | Landings never count. Repeat after any gear change |
| `app/render/camera/fpv_stock_mounts.gd` | No FPV view |
| `app/telemetry/telemetry_contract.gd` (two lists), `research/telemetry/generate_contracts.py`, `tools/telemetry/dashboard.py` | Reported as `unknown`. The live receiver also needs the new list |
| `tools/godtest/catalog.py` `AIRCRAFT` | God Test refuses it, and its fleet run skips it |
| All eight `app/i18n/*.po`: summary, status note, variant label. The name is not translated | English text in every language |
| `app/app_state/firework_choice.gd` `FITS` | No toy fireworks |
| `app/accessories/parachute/toy_parachute_mount.gd`: a measured seat, or the reason there is none | No toy parachute |
| Paint kit, or `NO_KIT` in `app/tests/test_skin_fleet.gd` | Tests fail |
| Parked shell from `tools/scenery/parked/`, or `NOT_PARKED` in `app/tests/test_club_pits.gd` | Test fails |
| `research/native-kernel/build.py`: data, pack and wheel files in `REFERENCE_SOURCES`, ID in its propulsion and gear sets. Same IDs in the matching oracle lists | Data edits do not invalidate the C++ receipt |
| `propeller_blade_count` in `app/audio/flight_audio.gd`, unless it has 2 blades | Sounds like 2 blades |
| `tools/ci/check-sources.sh`: your generator with `--check` | Hand edits go unnoticed |
| `.gitattributes` for hashed text files, and the `.gd.uid` file of each new script | Hashes break on Windows |
| `README.md` when it ships, `docs/TRACKS.md`, the installation table in the [aircraft contract](../../../../docs/AIRCRAFT_CONTRACT.md#capabilities-and-conditional-modules) | The next agent starts blind |

Home, launch, controls, rates, HUD and flight log read the catalog. They need nothing.

## 2. Generate, in this order

Work from data outwards, and run each once its inputs are final. Every command accepts `--check`, except where shown.

1. **Battery**, if electric. Reuse a class pack from `app/data/batteries/packs/` when one fits. Otherwise add it to `LIPO_CLASSES` in `research/battery/bat-05/build_batteries.py`
2. **Aircraft data**: your generator. An electric one also writes the finite-battery aircraft file, `app/data/aircraft/battery/<stem>_pack.json`. Then add the catalog entry
3. **New field or law only**: `build_schema.py` and `parameter_register.py` in `research/aircraft-standardization/`
4. **Ledger**: `python3 research/fixed-wing-unification/fleet_ledger.py --write-profile research/fixed-wing-unification/fleet_profile.json`. Give each waiver its real reason
5. **Model and Workshop**: import the GLB with Godot first ([command](../../../../AGENTS.md#start-here)) and keep its `.import` file, because the manifest hashes it. Then `build_overlay_proof.py` only for an overlay, then `build_models.py` and `build_customization.py`, all in `research/aircraft-standardization/`, then `research/aircraft-editor/build_descriptors.py`
6. **Costs**: hashes, then the [cost commands](damage-and-costs.md#airplane)
7. **Mass and balance**, the one most often forgotten:

   ```sh
   python3 -I research/fuel-systems/mass_balance_report.py --write research/fuel-systems/mass_balance_current.json
   python3 -I research/fuel-systems/mass_balance_report.py --check research/fuel-systems/mass_balance_current.json --fail-on-drift
   ```
8. **FPV hash**, then `research/telemetry/generate_contracts.py`
9. **Companion pins, last.** They hash every script in `app/physics`, `app/sim` and `app/failures`, comments included, plus `main.gd` and `app_root.gd`. Commit first, then follow [the rebind procedure](../../../../tools/companions/README.md) on a build host.

Later changes restart the chain: new aircraft bytes mean steps 4 to 8, and a new model means 5 and 8. Only an intended change to the reference airplane renews golden flights.

Three late traps:

- **P-51 or Ugly Stik data** also changes the recorded flights in `publication_fwu.json`. They need [captures on Linux and Windows](../../../../docs/research/release-readiness/PT1-CI-00/publication-fwu-2026-12-30-vehicle-audit.md) from the hosted workflow, so plan about an hour.
- **Ugly Stik data** also needs the [full companion qualification](../../../../docs/research/ai-companions/AFC-02-R5/source-requalification-2026-12-30/README.md), not only the rebind.
- **Rebuild the native kernel** in your test copy after the last change. With an old one the native tests run on GDScript and still pass. `test_native_tick_driver.gd` then reports 0 checks.

## Activities

Cars, boats, floatplanes, gliders, quads and blimps:

1. `ACTIVITIES` in `app/app_state/vehicle_roster.gd`: `id, family, name, short_name, summary, status_note`.
2. `resource_path` in `app/ui/home_vehicle_preview.gd`. Without it Home freezes while the model loads.
3. Finishes in `app/data/vehicle_paints.json` and `app/assets/vehicle-paints/`, with the source record.
4. Telemetry, as for an airplane.
5. All eight `.po` files, **including the text inside the scene**. Every visible string goes through `tr()`. `test_vehicle_text` fails when one has no translation.
6. God Test: `tools/godtest/catalog.py` and `app/debug/godtest_driver.gd`. A car also needs its own `<name>-drive` scenario. A scene that flies an ordinary flight session, like the glider and the Heron, goes in `FLIGHT_ACTIVITIES` and in `FLIGHTS` in `research/performance/godtest/activity_pilot.gd`. `test_vehicle_campaign.py` fails while a vehicle a player can choose is missing.
7. Tests: `test_home_vehicle_roster` (exact order), `test_telemetry_contract`, `test_vehicle_paint`, `tools/godtest/test_vehicle_campaign.py`.

| Family | Also |
| --- | --- |
| Car | `vehicle_catalog.gd` and `vehicle_data.gd`. The launch flag then works by itself |
| Boat | `BOAT_IDS` in the roster, session, scene and data |
| Floatplane | `app/data/floatplanes/`, the paint family in `app/render/vehicle_paint.gd` |
| Quad, blimp | Its own catalog |
| Glider | One ID is supported. A second one changes roster, Home and `app_root.gd` |

The scene must expose **`vehicle_id`** and **`session`**. Telemetry, God Test and the debug bridge look for exactly those names.

**A new family** also touches every `match` on family in `app_root.gd` and `home.gd`. Search for an existing one, for example `rg -n 'FLOATPLANE|"floatplane"' app`. In `app_root.gd` an unknown family is started as a quad.

## Tests with a fixed list or count

The `rg` command above finds them. Expect about twenty under `app/tests/`, and in Python: `research/aircraft-standardization/test_models.py` and `test_schema_v2.py`, `research/crash-economics/test_cost_profiles.py` and `test_runtime_data.py`, `research/telemetry/test_reference.py`, `research/native-kernel/test_verification*.py`.

Add your vehicle to a list only after you read what the list asserts. **A shared test that fails on a new airplane found either a defect or a limit that was too narrow.** Say which in the commit. Past cases: the A-10 needed more gear travel, and the Impulso rolls faster than the old search range.

Many tests loop over the catalog and pick up the airplane alone, such as `test_attached_flow`, `test_trim_throttle`, `test_half_power_start` and `test_crash_wreck`. The last two take 3–5 minutes, so use a [host](../../../../docs/tools/test-hosts.md).

On the development VM run only generator checks, Python unit tests and one short Godot script at a time.

## Native C++

- **Linux and Windows** accept an airplane by its propulsion family. There is no list of aircraft.
- **macOS** accepts only the file hashes listed in `app/sim/native_macos_domain.gd`. New aircraft use GDScript there, on purpose.
- **Prove it.** The debug bridge shows `flight.physics_backend.kind`. A flight card run with `--physics-backend native` must report `native_ticks` equal to `accepted_ticks`. A refused airplane flies on GDScript and the player sees nothing.

## Rows of `vehicle_status.py`

| State | Meaning |
| --- | --- |
| `ok` | The registry knows the ID, and the stored hash matches where there is one |
| `MISSING` | It should know the ID and does not. See the table above |
| `STALE` | A stored hash belongs to older bytes. Regenerate from the step that owns it |
| `skip` | Absent, and a named list in the source says so |
| `optional` | The vehicle works without it. Decide, do not assume |

It reads names and hashes. It does not judge physics, looks, prices or translations, and it does not replace the `--check` commands.
