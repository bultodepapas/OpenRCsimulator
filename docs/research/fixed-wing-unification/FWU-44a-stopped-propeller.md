# FWU-44a drag of a stopped propeller (2026-12-25)

First part of step FWU-44 of the [fleet plan](../../plans/fixed-wing-physics-unification.md). A propeller that stood still made no force at all, so the electric aircraft glided too well. This happened with the motor off and also at closed throttle, because the modelled speed controller lets the propeller stop: every approach was affected. [FT-04](../flight-test/FT-04/README.md) found it and [FT-07](../flight-test/FT-07/README.md#open-questions-about-the-model) listed it as open.

The five electric aircraft now declare the drag. Fuel engines keep turning after a cut and already brake through their propeller tables, so they do not need it. The original electric-start Ugly Stick 60 (`jensen-das-ugly-stik-60`, prescribed rpm) still has a still propeller without drag; see [limits](#limits).

## The law

`propulsion.propeller.stopped_drag` is c = T/(ρV²D²) of the locked propeller. NACA Report 464 measured this number, which it calls Tc. The code is `stopped_drag()` in [propulsion.gd](../../../app/physics/propulsion.gd), mirrored in [nk_prop.hpp](../../../research/native-kernel/src/nk_prop.hpp).

| Propeller state in forward flow | Axial force |
| --- | --- |
| Advance ratio J inside the measured `ct_table` | The table, unchanged |
| J past the table | The table's straight continuation, until it meets −max(0.1, c J²) |
| J beyond that, down to a stop | −max(0.1, c J²) in Ct, which becomes −c ρV²D² at low rpm |
| Stopped (below 1 rpm) | −c ρV²D² |

Before this change Ct stayed at its floor of −0.1. The force then vanished as the propeller slowed down, because it scales with rpm squared. The new force is continuous through the stop, and the loader refuses a table whose continuation does not reach the locked drag by twice its last advance ratio.

The force acts at the hub, along the shaft, with the hub's own air velocity. It changes neither the shaft torque nor the wake, and reverse flow keeps its earlier law.

## The values

A stopped blade is close to a plate across the flow, so its drag follows its area. The Report 464 propeller (4412) has a solidity of 0.0569, from the blade widths in Report 306. Its coefficient then equals a drag of 1.1 on the blade area, as expected of a plate. [stopped_propeller.py](../../../research/aero/stopped_propeller.py) reads the coefficient at each propeller's blade angle and scales it by solidity.

| Aircraft | Propeller | Blade angle at 0.75R | Solidity | `stopped_drag` | Added CD on the wing |
| --- | --- | ---: | ---: | ---: | ---: |
| Ugly Stick electric 6S | APC 12×8E, blade from the maker's file | 15.8° | 0.0717 | 0.0291 | 0.0116 |
| Extra 300 EP | APC 9×6E, blade from the maker's file | 15.8° | 0.0868 | 0.0353 | 0.0194 |
| MoonRunner X99 | APC 12×6E, blade from the maker's file | 12.0° | 0.0725 | 0.0307 | 0.0076 |
| Turbo Lumber | EFL5962 11×7.3 three-blade, area measured on the drawn model | 15.7° | 0.1262 | 0.0513 | 0.0245 |
| Twin Porter | Two unidentified three-blade 0.31 m, area measured on the drawn model | 20.0° (donor) | 0.1254 each | 0.0979 | 0.0589 |

The Turbo Lumber and the Twin Porter borrow thrust maps from other propellers. Their blade area comes from the drawn propellers instead ([blade_frontal_area.py](../../../research/aero/blade_frontal_area.py)): the Twin Porter's donor has much wider blades (0.186) and the Turbo Lumber's has two blades, not three (0.076).

**Checks against other measurements:**

- The function reproduces the report's drag table (5.9 to 94.4 lb between 25 and 100 mph) within 1 %.
- NACA Report 641 measured a 3-blade propeller at 0.035 and a 20° blade angle, and found little difference per blade between 2, 3 and 4 blades. That gives 0.023 for two blades; Report 464 reads 0.022.
- Southampton measured 0.01 to 0.03 of added CD from the two stopped 12×6 propellers of a 5.5 kg model aircraft (wing area 0.488 m²). The same rule gives 0.023.
- Heide (University of Minnesota, 2019) measured the MoonRunner's propeller, an APC 12×6E, on a braked motor. Read from the report's figure, c is 0.022 to 0.025 below 22 m/s and 0.028 to 0.031 above 24 m/s. This step uses 0.0307. The report shows no drag at all at 9 m/s, even for the bare motor, so its low-speed values are probably too small. The slope against V², which such an offset does not affect, gives 0.032.

The full list of sources is in the [data registry](../flight-dynamics/rc-aero-data-sources.md#lift-drag-and-propeller-drag-references).

## Results

[Flight-test card v7](../flight-test/FT-07/README.md) with the default battery and the native kernel, before and after, flown by the same test pilot.

| Aircraft | Glide ratio, motor off | Sink rate, m/s | Furthest start of a dead-stick landing, m | Height for a 180° turn back, m |
| --- | ---: | ---: | ---: | ---: |
| Ugly Stick electric 6S | 10.6 → 8.6 | 1.20 → 1.47 | 307 → 248 | 9.3 → 10.9 |
| Extra 300 EP | 8.0 → 6.1 | 1.41 → 1.82 | 230 → 174 | 9.8 → 10.9 |
| Turbo Lumber | 13.7 → 9.3 | 0.88 → 1.28 | 400 → 269 | 7.2 → 9.5 |
| Twin Porter | 10.2 → 5.0 | 1.28 → 2.55 | 295 → 140 | 10.7 → 17.8 |
| MoonRunner X99 | not flown | not flown | not flown | 18.5 → 20.4 |

The MoonRunner is hand-launched, so the card flies no landing with it. Every dead-stick landing still ends in a valid touchdown. The Twin Porter changes most because it carries two three-blade propellers on a small wing. Its propellers are also the least certain input: nobody has identified them.

Flight under power does not change. The eight MoonRunner flights that end in a crash in the fleet campaign keep every recorded frame, contact and stop bit for bit.

## Checks

Linux x86-64 only. This is implementation evidence.

- **Native library:** rebuilt and installed with the new force. Library `2b59f9f3eee0e0fd69964861f108c2daf6cde39dd7b9dd6bb3b14d4dc63ec56d`, source digest `27bf973d…`, build receipt `70d3cbf83c68451d9fd9dd480a01306da303fa6edfee0fa8e253bbf44e3d64b4`. All 21 stage gates and the component oracle match the GDScript reference exactly, and the negative control fails as it must.
- **New branches:** the propeller oracle compares 5,970 stopped or slow propeller loads. It reaches all three branches of the law on each of the five aircraft.
- **[test_stopped_propeller.gd](../../../app/tests/test_stopped_propeller.gd):** 166 checks of the law, its continuity, the loader's refusals and the five aircraft.
- **Fleet policy:** 612 checks with `--require-runtime-domain`, none failed. The recorded start refusals of the Twin Porter and the MoonRunner were observed again on both backends: same reason and same frame, new configuration identities.
- **Application tests:** 292 scripts on a Linux test host. `test_weather_publication` fails as before, because its P-51 capture is due again. `test_replay_policy` fails there because the copy has no Git history, and passes in the checkout.
- **Full paired fleet campaign**, on a Linux test host with this library: 2,564 declared cases on 21 aircraft, none failed. 2,538 flights match on both backends, 12 are refused at the start, 6 leave the supported range and 8 end in a physical stop, all as declared.
  - The shards were started with `run.py`, so the campaign's own record of inputs before and after each shard is missing. The rest of its validator passed on all 21 reports. File change times show that no script or data file changed after the first shard started.
- **Not done:** the Windows and macOS libraries have not been renewed.

## Limits

- The coefficients are full-size wind-tunnel data scaled to small propellers. Only the MoonRunner's propeller has a measurement at its own size, and it agrees above 24 m/s. The others have none.
- A real electric propeller with the brake off may turn slowly in the glide. Report 464 found 64 % of the locked drag for a free-wheeling propeller at 17° and more than the locked drag for one that turns a dead engine. The simulator's motor stops, so it uses the locked value.
- The torque of a locked propeller and the slower air behind it, which reaches the tail, are not modelled. Report 464 also found that the body behind the propeller changes the result.
- The Ugly Stick 60 with prescribed rpm is a donor and reference for many tools, so it needs its own change and re-recorded references.
- The rest of FWU-44 stays open: signed inflow in tail slides and descending hover, and hub damping moments.
- Implementation evidence and published data support this step. No pilot has judged it.
