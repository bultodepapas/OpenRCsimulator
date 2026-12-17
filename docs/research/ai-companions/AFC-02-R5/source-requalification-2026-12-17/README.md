# AFC-02-R5 source requalification, 2026-12-17

The existing airborne Stik circuit scope was rechecked after the fixed-wing unification campaign changed shared physics and the Ugly Stik's data. The route is the [2026-11-08 requalification](../source-requalification-2026-11-08/README.md): official Windows Godot `4.8.beta2.official.cafc17a19`, headless GDScript reference, in a clean checkout of `450b2a7059e8cc84c3f709ca0a9c636487c1306a` on the owner's Windows workstation.

That revision contains the final Stik round 2 ([`6aa87fffb`](../../../fixed-wing-unification/FWU-stik-round2-landing.md)) and the earlier [family promotion](../../../fixed-wing-unification/FWU-stik-family-promotion.md). Since the previous accepted solver `3067cabcc`, 34 solver sources changed (listed in the [rebind report](rebind-changed.json)). The normalized solver identity is `e7f7efedb396f1ad14eb196b076716af12eb6f22e5123ac6f78f9f001e8849af`; the raw flight-log identity `c19373a6d818…` is in the [replay reports](replays/). The Stik data SHA-256 is `6fe43754d02732cba69e1de33cd013ec36e36ba2a86818d2a429c97244fc62f5`. Pilot, circuit controller and probes are unchanged.

The rebind report replayed the nine 2026-11-08 tapes against the accepted solver and the current one, both with the current Stik data. Every tape changed from row 2. The largest differences over 12 s were 0.56 mm in position. The data change lies outside that comparison, as the [tool's limits](../../../../../tools/companions/README.md#limits) state, so the requalification below applies.

## Results against the gates

The [matrix](matrix/checked.json) passed all 156 checks. It covers six 28,800-tick calm and gentle-practice scenarios with one to three companions, and both seeded calm repeats are bit-identical. The table gives the extremes over all six scenarios. "Previous" is the [R6 matrix](../../AFC-02-R6/matrix/scenario_metrics.csv) on the physics before this campaign. "First Stik step" is an unpromoted run of the same route on `cf1160216`, which had the family promotion but not round 2.

| Measure | Gate | Previous | First Stik step | Now |
| --- | --- | --- | --- | --- |
| Minimum AGL, m | ≥ 20 | 34.321804 | 34.346685 | 34.349441 |
| Maximum radial error, m | ≤ 40 | 3.904957 | 3.826321 | 3.769737 |
| True airspeed, m/s | 10–25 | 14.583–15.607 | 14.586–15.608 | 14.586–15.608 |
| Minimum player separation, m | ≥ 30 | 122.324777 | 122.316572 | 122.358397 |
| Minimum fleet separation, m | ≥ 15 | 118.771338 | 118.829264 | 118.816822 |
| Maximum bank, deg | — | 26.18 | 26.17 | 26.16 |
| Largest normalized input | ≤ 1 | 0.7578 | 0.7578 | 0.7578 |

No measure moved materially toward its limit. Compared with the first step, fleet separation is 0.012 m lower, but it stays above the previous value.

Both [surveys](surveys/) completed every run with an exact deterministic repeat. All six nominal encounters keep the 30 m player gate. The closest is 58.466 m; it was 58.465 m on 2026-11-08 and 58.392 m on the first step. The constructed two-threat conflict still misses its gate at 29.0 m player and 9.0 m peer separation, unchanged. It remains survey-only and is not a production spawn.

## Tapes and promotion

Nine fresh 2,881-row recordings each passed exact replay with `solver_changed=false` and no engine errors ([validation](replay-validation.json)). [Compressed tapes](tapes/) use deterministic gzip (level 9, no name, mtime 0). The [transport manifest](compressed-tapes-manifest.json) records both SHA-256 values and the sizes. The tapes add 7.0 MB, and the 2026-11-08 tapes remain as dated evidence.

The [promotion](promotion-receipt.json) changes only the profile's aircraft-data and normalized-solver identities. It also points `tools/companions/qualification.json` at the new tapes, with accepted revision `450b2a705`. Activity, weather, engine, roster and start-mode limits are unchanged. The same change renews the Main and AppRoot behavior pins; the [AFC-02-R6 record](../../AFC-02-R6/README.md#2026-12-17-explorer-ui-renewal) covers that renewal.

## Consumer and production checks

On the promoted tree, all 27 `test_companions_*` suites passed with zero failures. The [summary](consumer-checks/summary.json) lists each group, including profiles (95 checks), lifecycle (653) and record (156). Shell and restore also passed in strict variants without the editor solver override, including Home-to-Fly admission of the saved roster. Production solver admission was enforced in those strict runs. The [official current-mode rebind](official-rebind-current.log) validated all nine stored and decompressed hashes with the pinned engine and reported the qualification current.

The [production circuit](production-circuit.json) flew three companions for 28,800 ticks in calm Club conditions with seed 1 and `OPENRC_CLUB_PITS_SEED=1`. It completed without a fault, with a minimum ground clearance of 34.576 m. The earlier M1 and Linux reports were made on other physics and platforms, so they are not byte references for this report.

## Limits

This evidence does not expand the weather, aircraft, activity or roster scope. It does not establish physical validation or qualify native backends, rendered journeys or packaged exports.
