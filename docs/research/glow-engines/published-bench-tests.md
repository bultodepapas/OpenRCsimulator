# Published bench tests of O.S. two-strokes

2026-12-25. Magazine tests give what the glow plan lacked: torque curves, propeller rpm, static thrust and thrust against throttle stick, all with stock mufflers. They support changing the propeller and the engine curve of the glow Stiks. **No aircraft data has changed yet.**

The transcribed numbers, sources and hashes are in [published_bench_tests.json](../../../research/glow-engines/reference/published_bench_tests.json). [bench_tests.py](../../../research/glow-engines/bench_tests.py) prints every comparison below, and [test_bench_tests.py](../../../research/glow-engines/test_bench_tests.py) checks that each transcribed torque reproduces the printed power.

## Which measurements to trust

Two independent methods agree on the O.S. 46AX. A dynamometer (Model Airplane News, October 2004) gave 0.64 N·m at 9,800 rpm and 1.23 bhp (917 W, corrected) at 13,200. The same article lists the rpm of APC propellers whose power the UIUC measured. The two methods differ by 6 to 11 %.

| APC propeller | rpm | Dynamometer, W | Propeller, W |
| --- | ---: | ---: | ---: |
| 11×5 | 13,150 | 856 | 803 |
| 11×6 | 12,800 | 835 | 896 |
| 11×7 | 12,000 | 786 | 849 |
| 11×8 | 10,500 | 695 | 616 |

The propeller method also gives 726 W at 12,600 rpm for a 46FX and 710 to 840 W for a 50SX. **[Menon 2010](NITRO-06/throttle-power-research.md) measured only about 420 W at 12,000 rpm on a 46FX**, far below every one of these. Do not use the full-throttle level of that thesis to calibrate an engine. The half-throttle rpm ratio that NITRO-06 took from it is supported [below](#throttle-stick).

## Full-throttle torque

**MAX-61FX.** The article behind our secondhand anchor (Gierke, May 2003) prints the whole curve, corrected here to standard air. The `installed` profile fits. The bare profile, which the 61FX Stik uses, is too strong at high rpm.

| rpm | Measured, N·m | Installed profile | Bare profile |
| ---: | ---: | ---: | ---: |
| 9,250 | 0.744 | 0.643 (−14 %) | 0.727 (−2 %) |
| 10,450 | 0.723 | 0.680 (−6 %) | 0.793 (+10 %) |
| 11,750 | 0.699 | 0.680 (−3 %) | 0.831 (+19 %) |
| 13,000 | 0.678 | 0.679 (0 %) | 0.869 (+28 %) |

**MAX-55AX.** Nobody tested this engine, so the 46AX of the same series is compared by torque per cm³. Our curve peaks too late: it is 15 % weak at 8,000 to 10,000 rpm, right at 13,000, and 16 % strong at 16,000. The maker's rating (1.7 PS at 16,000 rpm), which anchors our curve, is not reached with the stock muffler: the 46AX, rated 1.65 PS, gave 1.23 bhp.

## Static thrust

RC Sport Flyer (June 2011) measured a 65AX with the Stik's own propeller, the APC 12×7.

| Setup | rpm | Thrust, N | Thrust coefficient |
| --- | ---: | ---: | ---: |
| 65AX with APC 12×7, measured | 11,525 | 36.5 | 0.094 |
| 65AX with APC 13×6, measured | 11,350 | 38.7 | 0.074 |
| UIUC, APC Sport 11×6 and 11×7, measured near 6,200 | – | – | 0.113 and 0.120 |
| 55AX Stik, 12×7, model | 10,330 | 41.4 | **0.132** |
| 55AX Stik, 13×6, model | 9,650 | 43.4 | 0.115 |
| 61FX Stik, 12×6, model | 12,550 | 56.1 | 0.121 |
| Extra 300S, 12×6 with the measured blade section, model | 10,290 | 32.1 | 0.103 |

The glow Stiks pull too hard. At the same rpm the 12×7 gives 40 % more than on the test stand and at least 10 % more than UIUC. Their symmetric blade section is the cause: the Extra has the cambered section fitted to UIUC data and falls between the two measurements. The stand's own engine blocks part of the flow, so its coefficients are probably a little low.

## Throttle stick

The same test moved the throttle servo in steps with the 12×7. The [NITRO-06](NITRO-06/README.md) carburettor law was calibrated on another engine and matches from 40 % stick up. Near idle it gives too little.

| Stick | rpm, measured / model | Thrust, measured / model |
| ---: | ---: | ---: |
| 20 % | 0.65 / 0.54 | 0.37 / 0.29 |
| 40 % | 0.78 / 0.74 | 0.54 / 0.55 |
| 60 % | 0.89 / 0.87 | 0.74 / 0.75 |
| 80 % | 0.97 / 0.95 | 0.93 / 0.90 |

Values are shares of full throttle. The measured points were read from a chart.

## Fuel in ordinary flying

[FT-07](../flight-test/FT-07/README.md#open-questions-about-the-model) asked whether 74 to 86 minutes at 1.3 Vs on one tank is believable. Three sources say the slow flight is plausible and the flying differs.

- **Low power.** AIAA 2016-5011 weighed the fuel of a 55AX: 28.6 mg/s plus 0.46 mg/s per watt of electrical output. At the roughly 60 W needed near 1.3 Vs that is about 3.5 g/min, against 2.8 in the model. The wattage is our estimate, so read this as the right size, perhaps 20 % low.
- **Mixed flying.** Granelli's 46AX trainer got fewer than twelve flights from a US gallon, each of 15 to 18 minutes. That is more than 315 ml per flight, or about 17 to 21 ml/min. The article does not say how it timed the flights.
- **Part throttle is not less efficient.** Moulton 2007 found the same or better efficiency at quarter throttle on a 100 cc engine.

Pilots therefore land after ten to fifteen minutes because they use a lot of throttle, not because slow flight burns that much.

## Proposed change

**Done:** the [flight trial](glow-stik-thrust-trial-2026-12-25.md) corrected these values and the simulator flies the result since 2026-12-25. "Now" in the table is the Stik before the change.

Give the glow Stiks the cambered blade section, the 61FX its installed profile, and the 55AX a curve shaped like the 46AX. A static balance outside the game gives the size of the effect. It is not a flight result. The [flight trial](glow-stik-thrust-trial-2026-12-25.md) corrected both engine curves: the 61FX row below follows the dynamometer curve, and the `installed` profile itself gives 32.1 N at rest.

| Full-throttle thrust, N | At rest | 15 m/s | 25 m/s | 35 m/s |
| --- | ---: | ---: | ---: | ---: |
| 55AX Stik now | 41.4 | 29.3 | 26.5 | 21.8 |
| 55AX Stik proposed | 34.3 | 26.2 | 22.5 | 19.9 |
| 61FX Stik now | 56.1 | 39.5 | 31.7 | 22.9 |
| 61FX Stik proposed | 34.2 | 25.5 | 21.4 | 17.9 |

Climb, vertical flight and take-off would lose the most. Level top speed would fall less. The change needs flight cards before and after, a dive check, new fleet references and a pilot's opinion.

## Limits

- One engine of each kind was tested, and engines vary. The magazines state no uncertainty.
- The UIUC coefficients come from about 6,200 rpm. The power coefficient falls slightly with rpm, so the propeller method reads a few percent high.
- The 46AX and 65AX stand in for the 55AX. No 55AX torque curve was found.
- RC Universe has owner tachometer readings of the 55AX, but it refuses automated reading. A person could collect them.
