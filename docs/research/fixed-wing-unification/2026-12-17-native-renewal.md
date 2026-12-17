# Native library and fleet-row renewal, 17 December 2026

Linux x86-64 only. Implementation evidence, not physical validation. Procedure:
[16 December renewal](2026-12-16-native-renewal.md).

## Starting state

- HEAD `1ad7c3089`, with uncommitted work. All 21 airplane and pack files matched the plan's hashes: basic
  Stik `9a8c92ae`, 55AX `0b1434c4`, 55AX-APC `14aa5e03`, 61FX `d70f1a95`, FS64V `f9b42116`, FS64V-APC `c67ba2e8`,
  electric Stik `b4f2a044` (pack `95606097`), Extra 300S `0fd49750`, Extra 300 EP `22f404d2` (pack `0595b517`),
  Big Gasser `089de693`, Twin Porter `a6d5f77c` (pack `5df00fd0`), P-51 `2f6673d8`, F4U `fc951898`, jet `1096be89`,
  Turbo Lumber `06c47dce` (pack `1b4be425`), MoonRunner `98d7a0d0` (pack `ee71a47d`).
- Not yet in an installed library: `nk_aero.hpp`/`nk_kernel.cpp` (FWU-24), `nk_stage.hpp` (ground-aware wake
  downwash), `nk_wake.hpp` (zero-density swirl and sidewash).
- `mega-stick` (commit `1ad7c3089`, `EXPERIMENTAL` with data) is returned by `airplane_flyable_ids()`. Four
  harness scripts iterate that list: `oracle.gd`, `propeller_oracle.gd`, `wake_spatial_oracle.gd` and, through
  `flyable_entries()`, `fleet.gd`. `REFERENCE_SOURCES` is a fixed list and does not include `mega_stick.json`.

## First pass and harness repairs

On the first pass every comparison was identical, but two gates were refused. The binary,
`575328297533…3d48ca9`, never changed during the day. At 15:29:50 the other team changed the mirrored
`app/app_state/aircraft_catalog.gd`, so I rebuilt and ran the whole sequence once more.

- **stage_oracle: `D6: native stage accepted session_slipstream`.** The oracle's stated intent is "D6 refusals of
  unported session capabilities and data". The C++ (`nk_kernel.cpp` 745, 864–868) now treats `slipstream`,
  `flaps` and `retractable` as flags that must agree with the model. The check set every flag to `true`, and the
  basic Stik now has a wake, so its slipstream case equalled the base. **Repair:**
  `flagged[flag] = not bool(base[flag])` for every flag; the case refuses again with `invalid wake model or
  capability flag`. **Scratch mutation:** a proxy that accepts any slipstream flag disagreeing with the model
  makes the check fail with `D6: native stage accepted session_slipstream`.
- **propeller: `incomplete propeller catalog`.** `mega-stick` was added, with the lead's comment, to the exact
  set in `build.py` `_extended_verification`. The test fixtures in `test_verification.py` and
  `test_verification_families.py` had the same exact set and failed for the same reason; both gained the ID.
  Both suites pass: 37 and 7 tests.
- **New coverage in existing oracles:** (a) `stage_oracle.gd` sets the aux downwash lag to NaN in 10 % of states
  (tally `quasi_static_wake`); (c) `wake_oracle.gd` sets ρ = 0 at `i % 46 == 5` and 1e-9 at `i % 46 == 28`, T and Q
  scaled by ρ/1.225 ([Case 3](FWU-red-tests-2026-12-17.md#case-3-zero-density-a-00-in-the-tail-wake-fixed)).

## Final gates (15:47–15:57 UTC), installation

Every gate passed, every comparison was identical, and the installer accepted all of them:

| Gate | Compared | Gate | Compared | Gate | Compared |
| --- | ---: | --- | ---: | --- | ---: |
| stage_oracle | 140,729 | liquid_stage | 85,613 | weather_stage | 59,612 |
| trajectory | 21,878 | glow | 49,713 | wake | 21,245 |
| propeller | 83,861 | legacy_ground | 14,913 | wake_spatial | 20,554 |
| electric | 43,659 | glow_stage | 79,988 | gear | 39,611 |
| electric_stage | 100,638 | helicopter | 50,443 | prescribed_stage | 49,678 |
| liquid | 21,414 | helicopter_stage | 61,589 | | |
| electric_propeller_terms | 93,263 | weather | 21,809 | | |

- The mutant failed as required: 120,603 of 140,729 identical.
- The component oracle (`run.py`) compared 657,048, all identical.
- All 148 mirrored sources matched before `--install-app`, and still matched after the fleet work.
- **Receipt:** binary `575328297533…3d48ca9`, sources `af37e51d6152…`, lock `f84581d9b037…`, ABI 2,
  `openrc-native-kernel-stage-v2`, engine 4.8-beta2 `34d0599a1f17…`, head `1ad7c3089`.

**Coverage:**
- **(a)** 919 quasi-static wake states (air 216, ground 425, hull 278), all identical.
- **(b)** The FWU-24 tailless variant ran 1,500 states, 775 in ground effect; both new refusals fired.
- **(c)** 176 states at ρ = 0 and 176 at 1e-9, all identical.
- **(d)** A same-seed scratch probe: wake_spatial has 102 wake states per Stik, nonzero for 51 (basic), 53 (55AX),
  57 (61FX) and 64 (FS64V); propeller has the basic Stik's normal force nonzero in 832 of 1,193 states and
  P-factor in 686. The `wake` oracle samples no Stik; `glow_stage` and `prescribed_stage` keep no per-aircraft wake counts.

**After installation:** 61 tests passed through the checked runner, one at a time, each with `ok: true` and no
failures: all 59 `app/tests/test_native*.gd`, `test_glow_audio_state` (48 checks) and
`research/native-kernel/test_macos_fleet_domain.gd` (2,080). Selected counts: `macos_start_guard` 13,715,
`stage` 104, `wake_admission` 21, `endpoint_wash` 13, `pre_step` 258, `ground_guard` 97, `electric_plan` 68,
`endpoint_compressions` 110, `endpoint_facts` 278, `macos_domain_world` 9, `session` 368, `replay` 269,
`tick_driver` 2,247. Skips are by design: Mac-only domain flights, the helicopter in three fixed-wing tests,
and one MoonRunner event case.

## Scoped native fleet (warmup 60, samples 120; gusty rows warmup 600, samples 300)

Every row below is a paired reference/native observation. After renewal every run passes; the electric Stik's
first crosswind run stopped after native refused, and the paired proof came after the refusal was declared.

| Aircraft · weather · runway rows | Declared before | Observed on both backends | Row now |
| --- | --- | --- | --- |
| Basic Stik · crosswind, spatial-crosswind | refusal | refused | kept |
| 61FX, 55AX, FS64V · crosswind | refusal | refused | kept |
| 61FX, 55AX, FS64V · spatial-crosswind | refusal | start, flights identical | refusal removed |
| Electric Stik · crosswind (pack, ideal) | flight | refused (native first, then paired) | refusal added |
| Electric Stik · spatial; Extra 300 EP, Twin Porter · crosswind | flight | start, flights identical | unchanged |
| Big Gasser · crosswind (`c06c3003` pins) | refusal | start, flights identical | boundary removed |
| Turbo Lumber · crosswind (pack, ideal) | refusal | start, flights identical | boundary removed |
| P-51 · crosswind | refusal, aircraft `942866606b09` | refused, all proof bytes identical | pins renewed |
| 61FX · gusty | tick 873, end | 873, end | unchanged |
| 55AX · gusty | tick 801, end of step (4 calls) | 802, mid-step (2 calls), feed factor 0 | renewed |
| FS64V · gusty | 805 mid-step, aircraft `47c09726` | 805 mid-step, new trial, context and cause | renewed |

**Renewed or removed**
- **`fleet.gd`:**
  - Stik refusals are now a weather → aircraft → batteries table (`STIK_RUNWAY_REFUSAL_CASES`, `_fleet_is_stik_runway_refusal`).
  - Big Gasser and Turbo Lumber were removed from `RUNWAY_START_BOUNDARIES` and `RUNWAY_LIVE_CONFIG_V9`.
  - P-51: aircraft `2f6673d8968a`, frame `f1d2292bc0dc`, outcome `1044bc3a3648`, config `ea9d80d021f6`/`b309186e5df1`,
    V9 `d190edddf31b`/`c8510c782f9f`. As on 16 December, I kept the legacy per-row live-config pin.
  - `GLOW_REVERSE_CASES`: 55AX is now `{802, 0.5, 2}`. FS64V aircraft `f9b42116527b`, trial `df26d99d193e`,
    context `5dabac54a430`, cause bytes renewed.
- **The same values went into:** `fleet_campaign.py` (`RUNWAY_START_CASES`, `RUNTIME_CASES`), `test_fleet_campaign.py`
  (the FS64V hex, the hash and the 55AX tuple), `test_fleet.gd` (the FS64V hex, the hash, 55AX tick 802, 14 Stik
  refusals, 2 bounded runway rows) and `test_glow_rejection.gd` (FS64V aircraft, trial and context bytes and hashes).
- **Checks after the renewal:** `test_fleet.gd` 410/0, and 418/0 with `--require-runtime-domain`
  (`NK3_RUNTIME_DOMAIN_NATIVE verdict=pass`); `test_glow_rejection.gd` 98/0; `test_fleet_campaign.py` 67 OK.

## Other checks, and what is open

- `check-sources.sh` exit 0; `fleet_ledger.py --check` clean.
- `test_golden`: 4 flights, 0 failed; worst error below 1e-14 on the reference backend. There is no
  native-parity golden test.
- `test_lateral_regime_consistency` 114/0, `test_regime_consistency` 153/0 (no Mega Stick red),
  `test_wind_flight` 54/0, `test_runway_start` 20/0.
- **Mega Stick, open for its track:** its `REFERENCE_SOURCES` pin; the fixed rosters that do not sample it
  (`LIQUID_IDS` in `build.py` and `liquid_oracle.gd`, `liquid_stage_oracle.gd` `AIRCRAFT_IDS`, `gear_oracle.gd`
  `LIVE_HULL_IDS`, the `wake_oracle.gd` list and `build.py` wake set, and their `test_verification_families.py`
  mirrors); its fleet rows, if its starts refuse.
- **Not run:** Windows and macOS libraries, the full campaign, tick cost and `.orfl` replay.
