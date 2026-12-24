# X8-14: MoonRunner X99 pitch response and negative stall from raw flight data

Checked 2026-12-24 · Aircraft/model owner · Reference (GDScript) backend. The MoonRunner X99 already pitches like the real Skywalker X8 in normal flight, so its pitch coefficients stay. Its **negative** stall came too early: the model stalled in four hard manoeuvres that the real aircraft flew without stalling. Moving that limit from CL −0.70 to −0.85 corrects those manoeuvres and lets the aircraft hold inverted flight.

This compares the model with recorded flights of the same airframe type. No pilot has reviewed it.

## Data and method

The data are the longitudinal manoeuvres of the two NTNU deposits used in [X8-13](../X8-13/README.md): 12 from 2024 for the fit, 11 from 2024 for validation, and 9 from 2023 as an independent flight with larger elevon movements (up to 26°).

- [pitch_id.py](../../../../research/skywalker-x8/X8-14/pitch_id.py) identifies the linear coefficients. It integrates angle of attack and pitch rate together and compares pitch rate and normal acceleration with the gyro and the accelerometer.
- [replay.gd](../../../../research/skywalker-x8/X8-14/replay.gd) sends the same manoeuvres through the simulator's own `Aero.loads`, stall included.
- The logged angle of attack is not used. It is a filter estimate that depends on an assumed vertical wind, and the two flights disagree by about 7° at the same lift.
- Each manoeuvre gets its own constant trim moment and command delay.

**Airspeed column.** In the 2023 files `TrueSpeed` equals the ground speed; the airspeed is `IndicatedSpeed`. X8-13 first used the wrong column for its 2023 check. That check is corrected there and now agrees better with the adopted value.

## Pitch in normal flight: no change

| 2024 validation (11 manoeuvres) | Pitch rate R² | Normal acceleration R² |
| --- | --- | --- |
| Simulator | 0.930 | 0.921 |
| Best refit of all five coefficients | 0.935 | 0.925 |

The lift the simulator gives matches the measured lift within 0.04 in CL from −6° to +10°, in the fit and validation manoeuvres alike. The refit asks for more elevon power and pitch damping (Cmδe −0.299, Cmq −1.30, against −0.233 and −0.82), but it gains only 0.005 in R² on the validation set. That does not justify replacing the published values. Full output: [identification.json](identification.json).

## The negative stall

With CL_min −0.70, the full model does much worse on the 2023 flight than its own linear coefficients do (pitch rate R² 0.78 against 0.93). Changing one envelope value at a time shows why:

| CL_min | Pitch rate R² (2023) | Error (rms) |
| --- | --- | --- |
| −0.70 (before) | 0.782 | 14.7 °/s |
| −0.76 | 0.870 | 11.3 °/s |
| −0.80 | 0.922 | 8.8 °/s |
| **−0.85 (adopted)** | **0.925** | **8.6 °/s** |
| −0.95 to −1.20 | 0.925 | 8.6 °/s |

- **The evidence comes from four manoeuvres,** all four of the 2023 doublets. Their R² rises from 0.53–0.66 to 0.91–0.94. The other five 2023 manoeuvres and all of 2024 do not reach the limit and barely change.
- **It is a bound, not a measured stall.** Beyond −0.80 the data cannot tell values apart, because the real wing did not stall. The adopted value is that bound plus 6 %, the effect of a 3 % airspeed error on CL. The sign of the result holds with airspeed 3 % higher or lower. A search found no published negative stall for the X8, so the value stays labelled as an estimate.
- **CL_max stays at 1.05.** Lowering it to 0.95 cuts the validation R² from 0.94 to 0.76 on the large 2024 manoeuvres. Raising it to 1.30 changes nothing. So 1.05 is supported from below only, and the upright stall speed of 9.0 m/s is an upper estimate.

## Flight card

[Flight card](../../../../research/flight-test/README.md) v5, flown by its autopilot with X8-13 before and after this change:

| Measure | Before | After |
| --- | --- | --- |
| Inverted hold | sinks 1.0 m/s, not achieved | **held at 16.3 m/s** |
| Down elevator to hold inverted | 55 % | 41 % |
| Depth of the outside loop | 63 m | 49 m |
| Inverted stall speed | 7.1 m/s | 7.4 m/s |
| Inverted spin entry | "spin", tumbling to −180° angle of attack | spiral, out in 0.25 s |
| Valid tests | 30 of 40 | 31 of 40 |

Upright results are unchanged or move by less than 1 m. `inverted_speeds` and `inverted_turn` are still invalid. `stall_turn` also moved, but X8-13 showed that its outcome flips with 1 % of propeller inertia.

The tumbling inverted spin that X8-13 reported came from the early negative stall. No flight data exist for a real X8 spin, so the new outcome is not confirmed either.

## Verification

The 42 Godot suites affected by the aircraft data pass, as do the generator, Workshop, economy and fleet-ledger checks. The four golden flights are unchanged. [test_moonrunner_x99.gd](../../../../app/tests/test_moonrunner_x99.gd) now guards the negative lift limit. The full application suite was not run.

**Open:** the aircraft bytes changed again, so the [native fleet renewal](../X8-13/README.md#identities-and-native-evidence) from X8-13 must use this version. One campaign covers both steps.

## Limits and next steps

- In the 2023 flight the model's normal acceleration is 9 % too strong, mostly above 6° angle of attack. The 2024 flight does not show this, so no lift change was made.
- A slow approach to the stall, upright and inverted, would turn both bounds into measurements.
- A pilot should review inverted flight and outside manoeuvres.

## Repeat it

```sh
python3 -I research/skywalker-x8/X8-14/pitch_id.py --data26 DIR26 --data24 DIR24 --out report.json
python3 -I research/skywalker-x8/X8-14/export_tapes.py --data26 DIR26 --data24 DIR24 --out tapes.json
"$(app/get-godot.sh)" --headless --path app --script "$PWD/research/skywalker-x8/X8-14/replay.gd" -- tapes.json "$PWD/app/data/aircraft/moonrunner_x99.json"
```
