# AFC-02-R5 source requalification, 2026-12-30

The [vehicle audit repairs](../../../vehicle-fleet-2026-12-30/README.md) changed the Ugly Stik's data, so the old solver pin could not be re-bound. This run repeats the [2026-12-17 route](../source-requalification-2026-12-17/README.md) on commit `5d4f95038`: official Linux Godot `4.8.beta2.official.cafc17a19`, headless GDScript reference, on the project's Linux test host.

The Stik change is the corrected propeller blade: less side force and a smaller P-factor moment. The data SHA-256 goes from `6fe43754…` to `07e5e219f80abe61d176d2d4b64ba4538844e25f654e7c9bdb0c73c9d43d8908`. The normalized solver identity is `c3d63ae02226fdf87b5cb61299aea16be4753e846e79e339038bf05b1e35f22a`. The raw flight-log identity `6265b77b718b…` is in the [replay reports](replays/). Pilot, circuit controller and probes are unchanged.

## Results against the gates

The [matrix](matrix/checked.json) passed all 156 checks: six 28,800-tick calm and gentle-practice scenarios with one to three companions, and two seeded calm repeats that match bit for bit. The table gives the extremes over the six scenarios.

| Measure | Gate | 2026-12-17 | Now |
| --- | --- | --- | --- |
| Minimum height above ground, m | ≥ 20 | 34.349441 | 34.349067 |
| Maximum radial error, m | ≤ 40 | 3.769737 | 3.757110 |
| True airspeed, m/s | 10–25 | 14.586–15.608 | 14.586–15.608 |
| Minimum player separation, m | ≥ 30 | 122.358397 | 122.362224 |
| Minimum fleet separation, m | ≥ 15 | 118.816822 | 118.820756 |
| Maximum bank, deg | — | 26.16 | 26.16 |
| Largest normalized input | ≤ 1 | 0.7578 | 0.7578 |

Both [surveys](surveys/) finished every run with an exact repeat. All six nominal encounters keep the 30 m player gate; the closest is 58.523 m (58.466 m before). The constructed two-threat conflict still misses its gate at 29.0 m from the player and 9.0 m from the peer, as before. It stays survey-only and is not a production spawn.

## Tapes and promotion

Nine fresh 2,881-row recordings passed exact replay with `solver_changed=false` and no engine errors ([validation](replay-validation.json)). The [compressed tapes](tapes/) add 7.0 MB; the [transport manifest](compressed-tapes-manifest.json) has both SHA-256 values of each. The 2026-12-17 tapes stay as dated evidence.

The [promotion](promotion-receipt.json) changes the profile's aircraft-data and solver identities and points `tools/companions/qualification.json` at the new tapes. It also renews the `app_root.gd` and `main.gd` behavior pins. Those two files changed only in texts and refusals: translated error messages, the full list of vehicle ids after an unknown `--vehicle`, English for the direct Heron launch, and a plain message when a runway start is refused. Activity, weather, engine, roster and start-mode limits stay the same.

## Consumer and production checks

On the promoted tree all 27 `test_companions_*` suites and `test_toy_drop` passed. Shell and restore also passed without the editor's solver override. The [summary](consumer-checks.json) lists each one. `rebind.py` reports the qualification current after checking the nine tapes, and the source guard reports no mismatch.

The [production circuit](production-circuit.json) flew three companions for 28,800 ticks in calm Club conditions with seed 1 and `OPENRC_CLUB_PITS_SEED=1`. It finished without a fault, with at least 34.575 m of ground clearance.

## Limits

The 2026-12-17 run was made on Windows and this one on Linux, so small differences also include the platform. The old tapes were not replayed against the new solver. This evidence does not widen the weather, aircraft, activity or roster scope. It does not establish physical validation, or qualify native backends, macOS, rendered journeys or packaged exports.
