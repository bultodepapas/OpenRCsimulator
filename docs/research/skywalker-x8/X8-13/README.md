# X8-13: MoonRunner X99 roll response from raw flight data

Checked 2026-12-24 · Aircraft/model owner · Reference (GDScript) backend. The MoonRunner X99 rolled too slowly. Its roll control power is now set by the roll response measured on a real Skywalker X8, and its elevons sit where the real ones were scanned. On 23 real manoeuvres that the fit never saw, the simulator now explains 76 % and 90 % of the roll-rate variance, up from 59 % and 80 %.

This is a comparison with recorded flights of the same airframe type. No pilot has reviewed the result, and the [native fleet evidence](#identities-and-native-evidence) still has to be renewed.

## Why this aircraft

The X8 is the only catalog airframe with tunnel tables, CFD and raw flight logs of the same type. [FWU-38](../../fixed-wing-unification/FWU-38-step1-moonrunner.md) replaced an implausibly low roll damping with the lifting-surface value (Clp −0.4208) and left one question open: with that damping the steady roll rate was the lowest of any published X8 pairing. It asked for a measured roll rate at a known elevon deflection. The NTNU logs contain that measurement.

## Data and method

| Set | Use | Manoeuvres |
| --- | --- | --- |
| [NTNU 2026 deposit](https://doi.org/10.18710/NNHVBP), clean airframe, flown 2024 | fit | 15 |
| Same deposit, the authors' validation split | check only | 15 |
| [NTNU 2024 deposit](https://doi.org/10.18710/U4TLYV), flown 2023 | independent check | 8 |

[flight_id.py](../../../../research/skywalker-x8/X8-13/flight_id.py) integrates the measured roll equation through each manoeuvre and fits the roll rate (output error). It scans damping and one servo-and-logging delay per manoeuvre on a grid and solves the other coefficients exactly, so it cannot stop at a local minimum. The 90 % intervals come from resampling whole manoeuvres, with the delays solved again in each draw. Full output: [identification.json](identification.json).

δa is half the difference between the elevons. The steady roll of an aileron step is `pb/2V = (−Clδa/Clp)·δa`.

## What the flights determine

| Quantity | Fit | 90 % interval | Use |
| --- | --- | --- | --- |
| −Clδa/Clp | **0.339** | 0.330 to 0.354 | adopted |
| Clp | −0.451 | −0.533 to −0.359 | agrees with the −0.4208 in use |
| Clδa | 0.153 | 0.122 to 0.186 | follows from the ratio and Clp |
| Clβ | −0.052 | −0.068 to −0.036 | agrees with the model |

- **The ratio is firm.** It is 0.340 on the validation manoeuvres, 0.341 on the 2023 flight, 0.336 to 0.341 with one common delay, and 0.339 to 0.343 with a 30 or 50 rad/s servo. Single manoeuvre families give 0.324 to 0.393.
- **Clp alone is weak.** Subsets give −0.25 to −0.70, because more damping with proportionally more control power fits almost equally well. The published flight values scatter for the same reason. The theoretical damping stays, and the flights set the control power against it.
- **Yaw is not identifiable here.** The yaw fit explains at most 16 % of the validation variance. Yaw coefficients are unchanged.

## The change

Both values live in [derive_physics.py](../../../../research/skywalker-x8/X8-06/derive_physics.py), which writes the ideal-bus and 6S-pack files.

| Quantity | Before | After | Source |
| --- | --- | --- | --- |
| Clδa per elevon | ±0.04325 | ±0.071319 | 0.339 × 0.4208 / 2 |
| Elevon span for the strip law | 244–878 mm (drawn) | 500–987.5 mm (NTNU 3-D scan) | Table E.1 of the scan report |
| Coverage per strip, root to tip | 0.025 / 1.0 / 0.647 | 0 / 0.202 / 0.872 | derived from the span |

The strip law gets its own Clδa from geometry. It gave 0.093 with the drawn elevons and gives 0.120 with the scanned ones, against 0.143 from flight. The visual model still has the drawn elevons.

## Replay of real flights

[replay.gd](../../../../research/skywalker-x8/X8-13/replay.gd) feeds the recorded elevons, airspeed and other states to the simulator's own `Aero.loads` and integrates the roll rate. Gain is the simulated amplitude over the measured one; 1 is ideal.

| Manoeuvres not used in the fit | R² before → after | Gain before → after | Error (rms) before → after |
| --- | --- | --- | --- |
| 2024 validation (15) | 0.586 → **0.755** | 0.44 → **0.75** | 10.7 → 8.2 °/s |
| 2023 flight (8) | 0.795 → **0.904** | 0.62 → **0.94** | 17.0 → 11.7 °/s |

The model still under-rolls by 6 % to 25 %.

**Correction, 2026-12-24.** The first version of the 2023 rows used the column `TrueSpeed`, which equals the ground speed. These rows use the airspeed, `IndicatedSpeed`. The fit and the adopted value use only 2024 data and did not change.

## Flight card

All 40 tests of the [flight card](../../../../research/flight-test/README.md) (v5) flown by its autopilot, before and after:

| Measure | Before | After |
| --- | --- | --- |
| Peak roll rate at 1.3 Vs, left / right | 77 / 84 °/s | 137 / 145 °/s |
| Peak roll rate at 12.8 m/s | 83 / 91 °/s | 144 / 149 °/s |
| Peak roll rate at 21 m/s | 103 / 105 °/s | 164 / 165 °/s |
| Full roll at 12.8 m/s | not completed in 5 s | 3.6 to 3.7 s |
| Full roll at 21 m/s | 4.2 to 4.3 s | 2.6 s |
| Height lost, slow roll / point roll | 40 / 62 m | 16 / 17 m |
| Bank left after a left snap roll | −55° | −0.2° |
| Peak sideslip in the rolls | 10 to 20° | 12 to 25° |
| Stall speed | 8.77 m/s | 8.99 m/s |
| Glide ratio | 9.17 | 9.0 |
| Top level speed | 26.3 m/s | 26.3 m/s |

Both cards have 30 valid tests of 40 and no step faults. `snap_roll` became valid and `stall_turn` became invalid. Four runway tests do not apply to an aircraft without gear, and `inverted`, `inverted_speeds`, `inverted_turn`, `turn_60` and `glide_turn` were already invalid.

A set of repeats with ±1 % and ±3 % propeller inertia separates real changes from chance:

- **Chance:** the outcomes of `spin` and `stall_turn` flip between repeats in the old model too, so the changed `stall_turn` verdict is not evidence either way.
- **Repeatable and worse:** after an engine cut with a 2 s pilot delay, height lost in 10 s rises from 41 m to 62–65 m.
- **Repeatable:** the inverted spin now always enters and recovers in about 2.9 s. [X8-14](../X8-14/README.md) later traced this tumble to a negative stall that came too early; it no longer occurs.

No X8 flight data beyond the stall was found to judge the last two. The 2023 longitudinal manoeuvres do reach high angles of attack, and X8-14 uses them.

## Verification

42 affected Godot suites pass, including the aircraft contract, lateral, rate and regime consistency, hand launch, crash, Workshop and golden flights; the four golden flights are unchanged. The generator, Workshop, economy, schema and fleet-ledger checks pass. [test_moonrunner_x99.gd](../../../../app/tests/test_moonrunner_x99.gd) now guards the measured ratio and the strip law's Clδa. The full application suite was not run.

The local law's roll helix is 0.85 of the oracle's, just inside the 15 % limit of the consistency test.

## Identities and native evidence

The aircraft files changed, so their pins changed in the native macOS domain, the native-stage test, the cost profiles, the Workshop descriptor and the economy catalog. No C++ changed.

**Open:** [test_fleet.gd](../../../../research/native-kernel/test_fleet.gd) fails 12 of 590 checks, all of them MoonRunner rows; it has no failures without this change. Those rows bind the old aircraft bytes to recorded native flights. Replacing only the hashes would claim a comparison nobody ran. The fix is a rebuilt library and a new paired campaign for this aircraft. Until then the native job in CI fails, and native macOS and Windows flight with the new data is not qualified.

## Limits and next steps

- Yaw damping still differs between the strip law (−0.016) and the oracle (−0.106). These logs cannot settle it; it needs a flight with yaw excitation.
- The 2.5 % higher stall speed follows from the elevon position. [X8-14](../X8-14/README.md) supports the positive lift limit from below only.
- The propeller, motor and throws remain estimates, so the maximum roll rate also depends on an estimated elevon throw.
- A pilot should review roll feel, the engine cut and the inverted spin.

## Repeat it

Extract the two deposits (local copies: `references/rc-validation-library-2026-10-18/flying-wings/`) into empty folders outside the repository.

```sh
python3 -I research/skywalker-x8/X8-13/flight_id.py --data26 DIR26 --data24 DIR24 --out report.json
python3 -I research/skywalker-x8/X8-13/export_tapes.py --help
"$(app/get-godot.sh)" --headless --path app --script "$PWD/research/skywalker-x8/X8-13/replay.gd" -- tapes.json "$PWD/app/data/aircraft/moonrunner_x99.json"
```
