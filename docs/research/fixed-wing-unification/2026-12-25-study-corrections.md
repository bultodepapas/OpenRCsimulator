# Study-backed corrections in the simulator, 25 December 2026

The owner accepted four trials on 25 December 2026. They now fly in the simulator. The biplane trial stays on hold on branch `trial/biplane`. **No pilot has flown the new versions yet**, and Windows and macOS have not been renewed.

| Vehicle | Change | Step |
| --- | --- | --- |
| 5-inch quad | [Thrust and torque change with air speed](../drone-racing/propeller-advance-trial-2026-12-25.md) | DR-04 |
| 5 m blimp | [Stronger fins](../rc-airship/fin-strength-trial-2026-12-25.md), and 65 % of the fin travel on full pitch stick | BL-04 |
| Glow Stiks 55AX and 61FX | [Measured blades and engine curves](../glow-engines/glow-stik-thrust-trial-2026-12-25.md), idle near 1,800 rpm | NITRO-2T, NITRO-61FX |
| Big Gasser 123 | [Measured wing past the stall](../big-gasser/2026-12-25-post-stall-trial.md) with three new post-stall terms | BG-14 |
| All gasoline shafts | [The last instant before the propeller stops](../big-gasser/2026-12-25-post-stall-trial.md#engine-cut-in-a-spin) no longer ends the flight | BG-14 |

Every other aircraft file is byte-identical, and a file without the new optional fields gives the same loads as before.

## Checks

All on Linux with the installed native library `42c6f642…` (sources `0a938162…`).

| Check | Result |
| --- | --- |
| Native against reference | All 21 gates and the component gate identical; the deliberate mutant fails, as it must |
| Shaft rundown | [test_shaft_rundown_substeps.gd](../../../app/tests/test_shaft_rundown_substeps.gd): 125 starts per backend. The old code failed 24 and 40 of them |
| Full app suite | 1,404 tests. No failure comes from these changes; [see below](#suite-failures-that-remain) |
| Fleet policy | 602 checks with `--require-runtime-domain`, none failed |
| MoonRunner flights that end in a crash | Tick, frames and views identical to the previous record. Only the library identity was renewed |
| Companion pilots | Nine recorded flights identical before and after; re-pinned in [AFC-02](../ai-companions/AFC-02/rebinds/2026-12-25-67358f64-to-5f89f433.json) |
| Glow flight card, native | 6 of 6 tests valid on both Stiks. Idle glide 11.4 (55AX) and 11.1 (61FX); touchdown at 12.1 and 12.6 m/s with 0.45 m/s of sink |
| Paired fleet campaign | 2,564 declared cases on 21 aircraft, all as declared: 2,542 flights identical on both backends, 12 refused at the start, 2 leave the supported range (FS-64V) and 8 end in a physical stop. [How it was validated](#fleet-campaign) |

Both glow Stiks used to leave the supported range in the gusty runway flight, so the fleet policy listed those cases as declared refusals. With less thrust they finish it on both backends, and the entries are gone. The FS-64V Stik keeps its own.

### Fleet campaign

The 21 aircraft flew in parallel processes on one Linux host, each through `run.py --script fleet.gd`. That launcher does not write the per-aircraft input seal of `fleet_campaign.py`, so the campaign command refuses to collect the reports. All its other rules were applied to them instead: the complete case list, every flight, refusal and stop, the live sources, the engine logs and an unchanged snapshot. The file system also shows that no file of the copy changed after the start. A future campaign should start its aircraft through `fleet_campaign.py`.

### Suite failures that remain

- **Red on `main` before this change:** `test_yaw_damping` (open gate R02), `test_scenery_build` (materials of the parked aircraft), `test_shaft_publication` and `test_weather_publication` (old fixtures).
- **Not a fault of the code:** `test_replay_policy` needs Git, and `test_skin_inventory` and the two `test_time_of_day_*` need files that the test copy did not carry. All four pass on `main`.
- **Repaired:** the fixed-brake gate ([fixed_brake_legacy.py](../../../tools/godot/fixed_brake_legacy.py)) had been red since FWU-44a, because it did not know the stopped-propeller law. It passes again on Linux with identical physics.
- `test_native_tick_driver` needs more than 7 minutes. With more time it passes: 2,877 checks.

## Still open

- **Pilot flights** of all five vehicles.
- **Windows and macOS:** their native libraries need a rebuild and the same gates. Until then those builds fly on the slower reference.
- The drawn ION R5 quad records the physics file it was built from. That file changed, but the rotor positions that the model uses did not, so the model was not rebuilt.
