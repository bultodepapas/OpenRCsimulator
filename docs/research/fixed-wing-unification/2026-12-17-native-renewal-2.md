# Native library renewal 2, 17 December 2026

Linux x86-64 only. Implementation evidence, not physical validation. Procedure:
[morning renewal](2026-12-17-native-renewal.md). No C++ changed. Two oracle assumptions no longer held for today's
data; both oracles were repaired, every gate was rerun, and the library is installed.

## Starting state

- HEAD `6c8cea0e6`, with other teams' uncommitted work; installed receipt binary `575328297533…3d48ca9`, head
  `1ad7c3089`. **No C++ or law source changed:** `git log dccd2a026..HEAD -- research/native-kernel/src app/physics
  app/sim` lists `85f9630ac`, `adf51167f` and `6aa87fffb`, which change only the aircraft hash pins in
  `app/sim/native_macos_domain.gd`; source digest still `af37e51d6152…`. 15 of 148 mirrored sources differ: that file
  (`3d406481` → `b7cf1183`) and 14 data files.
- Every data hash matches its landing record (receipt → now): [Stik round 2](FWU-stik-round2-landing.md) basic
  `9a8c92ae` → `6fe43754`, 61FX `d70f1a95` → `6fcd0ffd`, 55AX `0b1434c4` → `0cedc1f8`, FS64V `f9b42116` → `62472a3c`,
  electric Stik `b4f2a044` → `d71e782f` and pack `95606097` → `94401568`; [EP lineage](FWU-31-34-extra-ep-lineage.md)
  EP `22f404d2` → `b17dd156`, pack `0595b517` → `c1bb8d2e`; [Twin Porter](FWU-33-twin-porter.md) `a6d5f77c` →
  `5d0cafd8`, pack `5df00fd0` → `acf819f3`; [P-51 and jet](FWU-33-p51-jet.md) `2f6673d8` → `d8229469`, `1096be89` →
  `46520f12`; [Turbo Lumber](FWU-33-34-turbo-lumber.md) `06c47dce` → `14c2c438`, pack `1b4be425` → `d8533603`.
  Unchanged: Big Gasser `089de693`, Extra 300S `0fd49750`, F4U `fc951898`, MoonRunner `98d7a0d0` (pack `ee71a47d`).
  Not mirrored: Mega Stick `1477524b`; APC variants `4935dc25`, `89ba29e3`.

## First pass (20:25–20:36 UTC) and harness repairs

`build.py --jobs 4` reused the compiled objects: **the binary is byte-identical to the morning's**
(`575328297533…3d48ca9`; mutant `3c8e63210bd9…`). Every comparison was identical, but two oracle assumptions failed:

- **`electric_propeller_terms`: installation refused** ("specimens must carry each term, all three together, and a
  key-free control"). The controls were the stock EP, electric Stik and MoonRunner files; since FWU-34 the EP and
  electric Stik carry all three terms and the MoonRunner normal force and P-factor, so none was term-free. **Repair:**
  `stik-el-keyfree`, the stock electric Stik with `normal_force`, `pfactor_moment` and `slipstream` erased; the oracle
  requires its loaded propulsion to equal the stock propulsion minus those keys, byte for byte. It is the activity
  control of `stik-el-control` (stock terms change reference loads at 480 of 720 grid points);
  `test_electric_propeller_laws` checks absent keys against explicit absence. The stock files are now real adopters:
  the EP's own swirl-0.6 wake runs in `extra-ep-control` (ideal and pack), and swirl 0.6 also in
  `stik-el-ss`/`stik-el-all` (test wake) and `extra-ep-all` (GP Extra donor). The MoonRunner pair (normal force and
  P-factor, no wake) now tests a table swap.
- **Component oracle (`run.py`): verdict fail** with 646,548 of 646,548 identical, on `prepare_aero
  variant_legacy_horizontal failed: invalid elevator camber gain`: the legacy-tail variant kept the basic Stik's
  FWU-33 camber. **Repair:** it also erases `elevator_camber_fraction` (read by the loader, which requires
  `downwash_gradient`) and `elevator_camber_gain` (`elevator_tau × fraction`). A new D6 case shows both backends
  refuse camber on a legacy tail: native `invalid elevator camber gain` (`nk_kernel.cpp` 223–229), reference loader
  `aero.surfaces.horizontal.elevator_camber_fraction requires downwash_gradient`.

## Final gates (20:47–20:57 UTC), installation

`oracle.gd` is in every gate's harness, so the mutant and all gates reran in sequence with their `ORACLE_ARGUMENTS`
(no rebuild: harness hashes are not in the build receipt). Every comparison was identical:

| Gate | Compared | Gate | Compared | Gate | Compared | Gate | Compared |
| --- | ---: | --- | ---: | --- | ---: | --- | ---: |
| stage_oracle | 140,729 | trajectory | 21,878 | propeller | 83,861 | electric | 43,659 |
| electric_stage | 100,638 | liquid | 21,414 | electric_propeller_terms | 101,665 | liquid_stage | 85,613 |
| glow | 49,713 | legacy_ground | 14,913 | glow_stage | 79,988 | helicopter | 50,443 |
| helicopter_stage | 61,589 | weather | 21,809 | weather_stage | 59,612 | wake | 21,245 |
| wake_spatial | 20,792 | gear | 39,611 | prescribed_stage | 49,678 | component (`oracle.gd`) | 657,048 |

- Mutant failed as required: 120,544 of 140,729 identical. `wake_spatial` (20,554 this morning) gained the new wakes;
  `electric_propeller_terms` (93,263) the term-free specimen. The propeller exact set still matches with `mega-stick`,
  so `build.py` is unchanged.
- Before installation: no Mega Stick variant files in the tree and `aircraft_catalog.gd` unchanged; all 148 mirrored
  sources matched; `--install-app` succeeded. **Receipt:** binary `575328297533…`, sources `af37e51d6152…`, lock
  `f84581d9b037…`, ABI 2, `openrc-native-kernel-stage-v2`, engine 4.8-beta2 `34d0599a1f17…`, head `6c8cea0e6`. All 20
  cited evidence files still match the committed harness.

## Coverage of the new data (gates' seeds; scratch probes reproduce each gate's totals)

- **(a)** `propeller`: normal force nonzero in 873 of 1,192 states (Lumber), 849 of 1,192 (EP), 885 of 1,193 (electric
  Stik); P-factor in 872, 849, 760. `wake_spatial`: wake loads nonzero in 42, 49, 46 of 85 states. On the 720-point
  terms grid, removing one stock term changes reference loads at (normal force / P-factor / wake) EP 348/348/448,
  electric Stik 408/408/376, Lumber 360/360/340. Stock stages: Lumber and EP in `electric` and `electric_stage`, EP
  and electric Stik in `electric_propeller_terms`.
- **(b)** The EP's swirl 0.6 is sampled in `wake_spatial` (49 of 85 nonzero) and `electric_propeller_terms`; swirl 0
  changes reference loads at 396 of 720 grid points.
- **(c)** `wake_spatial`'s direct aero (about 110 states per airplane, both laws, random flaps where simulated):
  camber changes loads or domain in 58–83 states on each of 13 airplanes: P-51 67, jet 66, F4U 70, Stik family 70–83,
  EP 63, Extra 300S 65, Big Gasser 58, Twin Porter 66, Lumber 66.
- **(d)** Ground effect active in the component oracle's `aero_loads` and `ground_effect_factors` in 379 of 1,500
  states (EP) and 582 of 1,500 (Twin Porter, whose propeller terms and wake are waived).

## After installation

66 tests passed through the checked runner, one at a time, each `ok: true` (37,144 counted checks): all 59
`app/tests/test_native*.gd`, `test_glow_audio_state` 48, `test_glow_audio` 47, `test_electric_propeller_laws` 58,
`test_extra_300_native_flight` 111, `test_guaro3d_twin_porter_native_flight` 101 and `test_macos_fleet_domain` 2,080.
Skips are the morning's (helicopter in three fixed-wing tests, Mac-only flights, one MoonRunner event case).

## Scoped native fleet (paired; warmup 60, samples 120; gusty 600/300; the backends never disagreed)

| Aircraft · weather · runway rows | Declared | Observed on both backends | Row now |
| --- | --- | --- | --- |
| Basic Stik · crosswind, spatial-crosswind | refusal | refused | kept |
| Glow Stiks, electric Stik (pack, ideal) · crosswind / spatial-crosswind | refusal / start | refused / start | kept |
| EP, Twin Porter, Big Gasser, Lumber, jet · crosswind | start | start, flights identical | kept |
| P-51 · crosswind | refusal, aircraft `2f6673d8` | refused, all proof bytes identical | pins renewed |
| 61FX · gusty | 873, end (4 calls) | 873, mid-step (2 calls) | renewed |
| 55AX · gusty | 802, mid-step (2 calls) | 801, end (4 calls) | renewed |
| FS64V · gusty | 805 mid-step, aircraft `f9b42116` | 805 mid-step, new trial, context and cause | renewed |

- **P-51** (`fleet.gd`, `fleet_campaign.py`): aircraft `d82294697c76`, outcome `aedaaa8bc4d2`, config
  `8158f077994c`/`a2754b6f062d`, V9 `25505b6e26dc`/`532ddf6616b0`; frame `f1d2292bc0dc`, the legacy live-config pin
  and the unread historical V3/V5/V6 rows unchanged.
- **Glow reverse:** 61FX `{873, 0.5, 2}`, 55AX `{801, 1.0, 4}`; FS64V aircraft `62472a3cc6da`, trial `d1384a493fc1`,
  context `4383d90b7569`, cause bytes. `test_fleet.gd`, `test_fleet_campaign.py` and `test_glow_rejection.gd` carry
  the same values; the two-stroke endpoint control moved from the 61FX to the 55AX.
- **After renewal:** the four renewed runs pass (251/251); `test_fleet.gd` 410/0 and 418/0 with
  `--require-runtime-domain` (`NK3_RUNTIME_DOMAIN_NATIVE verdict=pass`); `test_glow_rejection.gd` 98/0;
  `test_fleet_campaign.py` 67 OK.

**Native flights with the new bytes:** every passing pair (Stik family, EP, Lumber, Twin Porter, Big Gasser, P-51,
jet) reports `actual: native`, every tick covered, binary `575328297533…` and today's aircraft hash. MoonRunner
(unchanged bytes): a calm run passes 257/257.

## Other checks, and what was not run

On the installed library: `test_golden` 4 flights, 0 failed; `test_lateral_regime_consistency` 114/0;
`test_rate_regime_consistency` 310/0; `test_regime_consistency` 153/0; `test_wind_flight` 54/0; `test_runway_start`
20/0; `test_envelope` 15/0. `check-sources.sh` exit 0; `fleet_ledger.py --check` clean (an earlier run failed only on
uncommitted Mega Stick variant files, since removed). **Not run:** Windows and macOS libraries, the full campaign,
tick cost and `.orfl` replay.
