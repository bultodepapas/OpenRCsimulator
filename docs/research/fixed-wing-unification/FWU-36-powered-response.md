# FWU-36 · Powered Stik response and electric start equilibrium

22 December 2026. [Reproduction](../../../research/fixed-wing-unification/README.md#powered-response-and-pack-temperature-fwu-36). Linux x86-64 on the [same engine, installed native library and baseline solver](FWU-03-signed-onset.md#scope-and-adoption). The results describe these simulated installations. The glow transport model and pack resistance at different temperatures include estimates.

## What changes between Stiks

Start in calm, level trim with weight divided by dynamic pressure and wing area equal to 0.55. This matches the lift demand per unit area and dynamic pressure. It allows different masses to start at different speeds. Each run uses the installed throws and servo dynamics. The recorded commands are post-conditioning.

| Configuration | Mass (kg) | Trim speed (m/s) | Speed gain after 0.25 s at 80% (m/s) | RPM at 0.25 s | RPM after another 0.25 s at idle | Left / right roll rate (°/s) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| MAX-61FX full | 3.029 | 13.777 | 0.038 | 7281 | 7464 | −28.21 / 28.25 |
| MAX-61FX quarter | 2.804 | 13.255 | 0.008 | 6747 | 7097 | −27.12 / 27.40 |
| Basic Stik | 2.879 | 13.431 | 0.544 | 7730 | 4614 | −27.57 / 27.57 |
| Electric 6S ideal | 2.600 | 12.765 | 1.108 | 8564 | 5402 | −26.07 / 26.06 |
| Electric 6S pack | 2.600 | 12.765 | 1.243 | 9075 | 5598 | −26.07 / 26.06 |

- **Fuel.** Going from full to quarter tank takes 225 g off the 61FX and moves the CG 15.97 mm aft. The full and quarter starts consumed 0.0904 and 0.0753 g respectively in the half-second power test. Total mass loss matched the fuel loss. Basic Stik mass stayed fixed under the [FWU-36 waiver](FWU-36-installed-checks.md#stik-trial).
- **Power.** The 61FX shaft was still faster at the end of the short idle interval than at throttle closure. Measure the complete spin-down and compare it with engine data before tuning the throttle response. Airspeed continued to rise on all five runs. This interval cannot establish glide drag or stopping distance.
- **Electric supply.** The dynamic pack started fully charged and supplied 11.69 C during this pulse. The ideal source is fixed at 22.2 V. A fully charged pack and a nominal fixed bus are different comparison points.
- **Roll.** Each sign uses its own fresh trim and a quarter-command step for 60 ticks with throttle held at trim. Roll rates are the endpoints of these separate runs. Yaw rate opposed roll at the sampled endpoint in every case. Keep the [lateral calibration decision](FWU-stik-lateral-oracle-study.md) open.

All 15 maneuvers matched frame digests across native and GDScript reference. All 30 logs replayed exactly on their recorded backend. Ticks 0–120 cover the power test and 0–60 the rolls.

## Correcting initial electric torque

The [trial](../../../research/fixed-wing-unification/pack-start-temperature.patch) passes the launch temperature into the existing rested-pack solve. Standalone queries retain 288.15 K. Only a detached trim request carries the temperature to the worker and cache. The live pack still starts at the temperature of the air at the launch position. In-flight battery, motor and propeller laws are unchanged.

At tick zero, compare the accepted motor shaft torque against propeller torque at the accepted RPM, local density and axial airspeed. All five pack-equipped airplanes failed at 5°C and 35°C before the change, as did both MoonRunner hand launches. The ideal electric Stik and reference-temperature starts passed. Across 168 trial checks, residuals stayed below 1e−9 N·m. Coverage includes same-density temperature changes, half-power trim, altitude, restart and a rejected hand launch followed by a successful retry.

| Start | Original | Trial |
| --- | ---: | ---: |
| Electric Stik trim duty at 5°C | 36.9199% | 36.9601% |
| Electric Stik trim duty at 35°C | 37.0572% | 37.0106% |
| MoonRunner full-power release at 5°C | 11337.9 RPM | 11248.5 RPM |
| MoonRunner full-power release at 35°C | 11671.0 RPM | 11776.1 RPM |

The cold and hot tests use the cool-dense and hot-high presets, so their air densities also differ. Holding density at 1.2 kg/m³, the electric Stik half-power equilibrium moved from 6534.3 RPM at 5°C to 6557.9 RPM at 25°C. A weather change during staged setup also exposed stale trim (0.05061 N·m residual). The trial refits on reset before the first accepted frame.

## Replay limits

Four additional 24-tick tapes held the initial commands for the two electric starts in both presets. Both baseline backends matched and replayed exactly. Four fresh reference trial starts replayed exactly as well. At 35°C the MoonRunner's first-tick rise fell from 9.84 to 0.05 RPM.

The combined signed-onset, wind and temperature trial solver was `3048344650a1dd6472401a68438c2ad753a2b041b7f33140201d52a0c5b099c4`. All 19 [candidate comparisons](../../FLIGHT-LOGGING.md#compare-a-physics-change) on the baseline reference tapes completed at the recorded ticks with `solver_changed=true` and identical CSVs. These tapes restore the original startup state. The fresh launches above exercise the corrected setup. All four reference goldens passed.

The integrated native stage, companion rebind, publication fixtures and full affected flight cards still require qualification before adoption. The baseline and trial math guard both flagged the same three direct trigonometric calls in ground-vehicle airfield geometry. No aircraft coefficient, hardware calibration or golden recording changed.
