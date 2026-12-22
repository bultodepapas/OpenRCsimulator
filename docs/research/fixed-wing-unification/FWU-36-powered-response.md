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
- **Power.** The 61FX shaft was still faster at the end of the short idle interval than at throttle closure. The [longer run](#glow-throttle-closure-and-the-61fx-propeller) resolves the peak and subsequent deceleration. Airspeed continued to rise on all five runs. This interval cannot establish glide drag or stopping distance.
- **Electric supply.** The dynamic pack started fully charged and supplied 11.69 C during this pulse. The ideal source is fixed at 22.2 V. A fully charged pack and a nominal fixed bus are different comparison points.
- **Roll.** Each sign uses its own fresh trim and a quarter-command step for 60 ticks with throttle held at trim. Roll rates are the endpoints of these separate runs. Yaw rate opposed roll at the sampled endpoint in every case. Keep the [lateral calibration decision](FWU-stik-lateral-oracle-study.md) open.

All 15 maneuvers matched frame digests across native and GDScript reference. All 30 logs replayed exactly on their recorded backend. Ticks 0–120 cover the power test and 0–60 the rolls.

## Glow throttle closure and the 61FX propeller

The stock 61FX accelerates after the command falls because drive torque still exceeds propeller torque. At tick 60 the servo is at 79% travel, the effective opening is 48% and drive exceeds load by 0.301 N·m. After the idle command, the difference falls to +0.024 at tick 90 and −0.035 at tick 91. RPM peaks 125 ms after the pulse ends. The fuel flow lags the falling air charge. The mixture reaches 3.21 times nominal and the modeled firing fraction falls to zero for 76 ticks. The engine remains running and firing recovers.

The [extended pulse](../../../research/fixed-wing-unification/README.md#glow-throttle-closure-fwu-36) holds idle for two seconds after the same 60 ticks at 80%. The stock 61FX reproduces the original CSV through tick 120. Each installation starts full at its own trim. The zero-firing interval includes both listed endpoints. These timings describe the estimated transport and combustion laws.

| Installation | Trim RPM | RPM at closure | Peak RPM | Peak delay (ms) | Zero-firing ticks | RPM after 2 s at idle | Fuel used (g) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Stik 61FX stock | 6530 | 7281 | 8120 | 125 | 97–172 | 5497 | 0.147 |
| Stik 61FX cambered | 5025 | 5622 | 6290 | 142 | 102–165 | 4117 | 0.123 |
| Stik 61FX cambered, original linkage | 5025 | 5632 | 6322 | 146 | 103–166 | 4120 | 0.124 |
| Stik 55AX | 5491 | 6097 | 6765 | 133 | 100–166 | 4615 | 0.116 |
| Stik FS-64V | 5618 | 5923 | 6458 | 158 | 110–186 | 4676 | 0.073 |
| Extra 300S 61FX | 5594 | 6262 | 6810 | 117 | 97–165 | 4325 | 0.130 |

The [trial generator](../../../research/glow-engines/stik_section.py) takes the Extra's [cambered APC Sport section](../extra-300-realism/EX-14/README.md#ex-14f--propeller-section-camber) and retains the Stik's catalog engine, tank, feed, rotor inertia and hub. The section fit transfers measured 11×6 data by diameter ratio. It lacks a measured 12×6 map. Regenerating the Stik changes its normal-force and P-factor tables and recalibrates the barrel travel exponent from 0.5540 to 0.5144. The control retains 0.5540. All three use the same servo, air and fuel time constants.

Full-throttle static equilibrium changes from 12,550 RPM and 56.10 N to 11,284 RPM and 38.66 N. At 22 m/s axial inflow it changes from 14,521 RPM and 33.85 N to 11,374 RPM and 26.15 N. These steady solves use nominal mixture at 1.225 kg/m³.

### Sustained throttle

The [v5 throttle card](../../../research/flight-test/README.md) starts at 20 m/s, holds height and commands full throttle from 1 to 7 s, then idle until 12 s. Native coverage was 2,880 of 2,880 ticks in each run. The card measures speed and full RPM at 6.9 s relative to a 0.9 s start sample. The trace contains 241 samples at 20 Hz.

| 61FX Stik | Full RPM | Samples above 15,833⅓ RPM | Speed gain (m/s) | Rise 10–90% (s) | Fall 90–10% (s) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Stock | 17557 | 85 | 17.21 | 2.754 | 3.538 |
| Cambered | 13872 | 0 | 17.57 | 3.542 | 3.321 |
| Cambered, original linkage | 13873 | 0 | 17.57 | 3.546 | 3.321 |

At the configured propeller limit and 37 m/s axial flow, the [independent cycle calculation](../../../research/glow-engines/test_stik_section.py) changes net torque from +0.431 to −0.526 N·m. At 50 m/s the cambered case reaches +0.079 N·m. High-speed overspeed remains possible. Retain the cambered version for the next full flight card and [dive regression](../../../app/tests/test_glow_dive_support.gd). Keep the stock data pending those checks, the basic Stik's shared section review and static and level-pass tachometer evidence. No transient measurement supports changing the time constants.

### Verification and identities

All six pairs matched native and reference frame digests and shaft CSVs. All twelve recordings replayed exactly from tick 0 through 540. The maximum absolute difference between net shaft work and relative spin energy change, corrected for body rotation by endpoint trapezoids, was below 0.000003 J. This checks the shaft balance only.

Two open-loop candidate runs used the stock 61FX tapes with the recalibrated installation. Both preserved the initial row and every command through tick 540 and produced identical CSVs on the reference backend. `solver_changed` was false for the reference tape and true for the native tape. Restoring 6,530 RPM in place of the trial's own 5,025 RPM led to 6,505 RPM at tick 60, compared with 5,622 from fresh trim.

Use the baseline engine, solver and library above. SHA-256 identities for the generated pairs follow. All three use the [same bare engine profile](../../../app/data/glow/os_max_61fx_candidate.json) with SHA-256 `5e6fec165cf5b5a122a9dc1672436dac5004714cc3534cb075e94aad86ef4df4`.

| 61FX Stik | Aircraft | Installation |
| --- | --- | --- |
| Stock | `6fcd0ffd19e76aaf70ad31eb4b7a7473cc0aa8537e12ccbc64916c2238ac3570` | `03d8412fa7dd579b4853264d3987a164a7c34cb558332f621ae90c98fe035c0e` |
| Cambered | `91d2d3d6831b019981e83b2699679db32051828656ede13dfb7c3051c570cd28` | `4a0cc083669909f8fc620f5d0a7b232352e723ed81c533acac6facfe31221140` |
| Original linkage | `73ee1448185536d8b44e86f48462c0a51e15686202f78938cccd787534753a83` | `531a9dd471f8e34731d1d5e31b25e8b24df9e3546c1be35fb5f00e7e0b9a72d9` |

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
