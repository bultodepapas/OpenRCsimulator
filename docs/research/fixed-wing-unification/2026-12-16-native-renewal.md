# Native library and fleet-row renewal, 16 December 2026

Linux x86-64 only. Implementation evidence, not physical validation.

## Starting state

- HEAD `bbf27e171`, with uncommitted work. The four aircraft files hashed as the plan expects: P-51 `942866606b09…`, jet `cde5e976b666…`, Turbo Lumber (TL) `f60d13643bfc…` and TL pack `6f93586ac3ef…`.
- The installed library (binary `1cd060f1…84f738dd`) was refused. Its receipt still pinned the earlier aircraft bytes: P-51 `dcd4fe48d87b`, jet `77674df18312`, TL `4bab2845af87` and pack `5190069674c0`. It also pinned `app/sim/native_macos_domain.gd` as `c19708689d15`, which is now `28e587bce071`. The loader reports the first mismatch in receipt order: `mirrored source differs from the verified native build: app/data/aircraft/battery/turbo_lumber_evolution_4s_pack.json`. Nobody else was editing a pinned source; the only files newer than the receipt were these five inputs.

## Roster additions: none made

- **`stik-electric-6s` in the electric oracles:** declined. `build.py` checks exact ID sets (`_named`). The ID would have to enter `ELECTRIC_IDS`, which also drives the electric, electric-stage, propeller and `wake_spatial` validators and `test_verification_families.py`. That makes it a gate change, not a roster edit.
- **The two `_apc_13x6` glow files:** declined. `GLOW_IDS` is checked the same way. The glow-stage trajectory picks its weather from `[0, 2, 3, 6][index]`, which covers only four aircraft. Both APC files also reuse their base aircraft IDs (`stik-glow-55ax-2t`, `stik-glow-fs64v-4t`), and the audit records that they have no catalog entry, so they cannot be selected as separate catalog rows.
- **APC files in `REFERENCE_SOURCES`:** not added. No oracle reads them, and an unflown fixture would make the library stale whenever it changes.

## Build and gates (23:21–23:32 UTC)

`build.py --jobs 4` and `--mutant` reused the compiled objects. Sources were unchanged, so the binary is the same: `1cd060f1…84f738dd`. Every gate ran in sequence with its `ORACLE_ARGUMENTS`. All passed, with every comparison identical:

| Gate | Compared | Gate | Compared |
| --- | ---: | --- | ---: |
| stage_oracle | 140,771 | glow_stage | 79,988 |
| trajectory | 21,878 | helicopter | 50,443 |
| propeller | 75,479 | helicopter_stage | 61,589 |
| electric | 43,659 | weather | 21,809 |
| electric_stage | 100,638 | weather_stage | 59,612 |
| liquid | 21,414 | wake | 21,245 |
| electric_propeller_terms | 93,215 | wake_spatial | 19,823 |
| liquid_stage | 85,613 | gear | 39,611 |
| glow | 49,713 | prescribed_stage | 49,678 |
| legacy_ground | 14,913 | | |

The mutant control failed, as required: 112,466 of 140,771 comparisons identical. Before installation, all 148 mirrored sources still matched the build. `build.py --install-app` succeeded.

**Receipt:** binary `1cd060f188ea…84f738dd`, sources `232cbbd57f65…cb2bc64`, lock `f84581d9b037…`, ABI 2, `openrc-native-kernel-stage-v2`, engine 4.8-beta2 `34d0599a1f17…`, head `bbf27e171`.

**After installation**, both tests passed through the checked runner with `report.json` `ok: true`: `test_native_macos_start_guard` (13,715 checks, `NK_M1B_START_GUARD_NATIVE verdict=pass`) and `test_native_stage` (104 checks, `NK3_NATIVE_STAGE_NATIVE verdict=pass`).

## Scoped native fleet: crosswind, warmup 60, samples 120

Rows exist only for crosswind. Command: `run.py --script fleet.gd --app-library --option aircraft=<id> --option weather=crosswind --option warmup=60 --option samples=120`.

- **P-51:** 4 flight pairs pass. Both runway rows (soft hull on and off) refused identically on both backends: same reason, same frame, configuration, outcome and live-configuration bytes. Before renewal they failed only on pins, 249 of 251 identical. After renewal: pass, 251/251, 4 flights and 2 paired refusals.
- **TL:** 8 flight pairs pass (pack and ideal). The 4 runway rows refused identically. Before: 253 of 257 identical. After: pass, 257/257, 8 flights and 4 paired refusals.
- **Jet:** 4 flight pairs pass, 249 of 251 identical. Both runway rows used to refuse on both backends with `runway start: idle support pose unresolved: bounded line search found no feasible descent step`. Now both backends **start** them (`reference unexpectedly started`, `native unexpectedly started`), so the boundary no longer exists.
- **Why the jet starts:** a reference-only reset probe (runway, crosswind, soft hull on and off) refuses with HEAD's jet bytes (`32be5e3a841e…`, not the earlier pinned `77674df1`). It also refuses with today's file minus `wing_body_cl_beta`, `body_cy_beta`, `body_crossflow_area` and `body_crossflow_position`. It starts with today's file, and also with today's file minus `ground_effect`. The body lateral terms make the idle support pose feasible; ground effect plays no part.
- **Jet boundary removed:** removed from `RUNWAY_START_BOUNDARIES` and `RUNWAY_LIVE_CONFIG_V9` (`fleet.gd`) and `RUNWAY_START_CASES` (`fleet_campaign.py`). The old pins were aircraft `77674df18312`, frame `0de0b838cd3d`, outcome `6daae9ec4959`, config `538382d692b3`/`847a2023caa0` and V9 `a5633c297f9a`/`d8809ee228bd`. The `test_fleet_campaign.py` fixtures now use `p51d-mustang-120`, and `test_fleet.gd` expects 8 bounded runway rows instead of 10. Re-run: pass, 251/251, 6 flight pairs. The runway pairs complete 60 + 120 ticks with native coverage on every tick and identical fingerprints.

## Rows renewed

Renewed in `fleet.gd` (`RUNWAY_START_BOUNDARIES`, `RUNWAY_LIVE_CONFIG_V9`) and in `fleet_campaign.py` (`RUNWAY_START_CASES`). Values are 12-character prefixes, old → new. Each old value occurred once per file. The legacy per-row `live_config_sha256` in `fleet.gd`, which the Linux check does not read, was kept.

| Pin | P-51 ideal | TL pack | TL ideal |
| --- | --- | --- | --- |
| aircraft | `45a9b854007e` → `942866606b09` | `5190069674c0` → `6f93586ac3ef` | `4bab2845af87` → `f60d13643bfc` |
| frame | `51cd43739d1a` → `3d7192977ca1` | `027e61fc3c40` → `191b78a6b77e` | `81e991aaadd6` → `cdf86b56ec20` |
| outcome | `81c03ca68d0e` → `b25f2cfcca3e` | `930c7d240cac` → `f37f60d1574a` | `9a3a97512a1a` → `8a2ddc28ebc6` |
| config on | `ebca46e332e7` → `0792fc028e98` | `5a7a2abc82b5` → `6d66bf29e0c4` | `a03114fc2e43` → `74c2f052a74a` |
| config off | `a06be6a7cf1f` → `43079daab064` | `4504f2571d08` → `f9f98c5b286e` | `4ce743ba8c63` → `5b45b2a32d27` |
| V9 on | `d9f51aea351f` → `a44d68a917f7` | `bd420ac380fc` → `b8d860177a0a` | `a4e467b5ba1e` → `a9dd11722984` |
| V9 off | `3f4ae13d4450` → `55ab01f88ad9` | `995f86b45741` → `10be3973a84a` | `1f7282d8b3a0` → `a40bf6dce9b3` |

The frames changed for the P-51 and TL. The P-51 pin `45a9b854` already differed from the earlier receipt's `dcd4fe48`, so that row was stale before today.

**Checks:** `test_fleet.gd`: before the jet removal, 639 checks with 5 failures, all on the jet's runway rows; after it, 633 checks and 0 failures. `test_fleet_campaign.py`: 67 tests OK. `fleet_ledger.py --check`: clean. `tools/ci/check-sources.sh`: exit 0. `git diff --check`: clean.

## Open

- The full fleet campaign qualification (`fleet_campaign.py --warmup 600 --samples 2400`); Windows and macOS libraries and receipts; exact `.orfl` replay and tick cost.
- FWU-03 native oracle rows for the electric Stik and the APC files, which need gate-validator changes in `build.py`.
