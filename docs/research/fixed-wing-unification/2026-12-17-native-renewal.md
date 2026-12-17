# Native library renewal attempt, 17 December 2026

Linux x86-64 only. Implementation evidence, not physical validation. Procedure:
[16 December renewal](2026-12-16-native-renewal.md). **Result: every comparison is identical, but two gates are
not accepted by `build.py`. The library was not installed. The fleet rows and the checks that depend on the
installed library were not run.**

## Starting state

- HEAD `1ad7c3089`, with uncommitted work. All 21 airplane and pack files matched the plan's hashes: basic
  Stik `9a8c92ae`, 55AX `0b1434c4`, 55AX-APC `14aa5e03`, 61FX `d70f1a95`, FS64V `f9b42116`, FS64V-APC `c67ba2e8`,
  electric Stik `b4f2a044` (pack `95606097`), Extra 300S `0fd49750`, Extra 300 EP `22f404d2` (pack `0595b517`),
  Big Gasser `089de693`, Twin Porter `a6d5f77c` (pack `5df00fd0`), P-51 `2f6673d8`, F4U `fc951898`, jet `1096be89`,
  Turbo Lumber `06c47dce` (pack `1b4be425`), MoonRunner `98d7a0d0` (pack `ee71a47d`).
- None of these C++ changes had been installed: `nk_aero.hpp` and `nk_kernel.cpp` (FWU-24 tailless ground
  effect), `nk_stage.hpp` (ground-aware wake downwash) and `nk_wake.hpp` (zero-density swirl and sidewash).
- **The gate rosters pick up the Mega Stick automatically.** Commit `1ad7c3089` lists `mega-stick` as
  `EXPERIMENTAL` with flight data, so `AircraftCatalog.airplane_flyable_ids()` returns it. Four scripts iterate
  that list: `oracle.gd` (catalog aero cases), `propeller_oracle.gd`, `wake_spatial_oracle.gd` and, through
  `flyable_entries()`, `fleet.gd`. `REFERENCE_SOURCES` is a fixed list and does not include `mega_stick.json`.

## Build and gates

`build.py --jobs 4` and `--mutant` produced binary `575328297533…3d48ca9` and sources `af37e51d6152…`, with
148 mirrored sources.

The first gate pass started at 15:25 UTC. At 15:29:50 the Mega Stick team changed the mirrored
`app/app_state/aircraft_catalog.gd` (MGS-16 variants, `cbaef9b1` → `bfa22cc6`). `run.py` then refused every
later gate: `Current mirrored sources differ from the selected build receipt`. I rebuilt both libraries; the
binary did not change. The complete second pass ran from 15:31 to 15:40 UTC. After it, the mirrored sources still
matched the build.

| Gate | Compared = identical | Accepted | Gate | Compared = identical | Accepted |
| --- | ---: | --- | --- | ---: | --- |
| stage_oracle | 140,771 | **no** | glow_stage | 79,988 | yes |
| trajectory | 21,878 | yes | helicopter | 50,443 | yes |
| propeller | 83,861 | **no** | helicopter_stage | 61,589 | yes |
| electric | 43,659 | yes | weather | 21,809 | yes |
| electric_stage | 100,638 | yes | weather_stage | 59,612 | yes |
| liquid | 21,414 | yes | wake | 21,245 | yes |
| electric_propeller_terms | 93,263 | yes | wake_spatial | 20,554 | yes |
| liquid_stage | 85,613 | yes | gear | 39,611 | yes |
| glow | 49,713 | yes | prescribed_stage | 49,678 | yes |
| legacy_ground | 14,913 | yes | | | |

The mutant failed as required: 120,092 of 140,771 identical (20,679 differing). The component oracle
(`run.py`, not an install gate) compared 657,048, all identical.
"Accepted" means that `build.find_verification` found this evidence. I called it read-only; nothing was installed.

**Neither failure is a mirror defect, and no C++ was changed:**

- **stage_oracle: stale refusal premise.** Its only failure is `D6: native stage accepted session_slipstream`.
  `_check_stage_refusals` sets each capability flag to `true` on the basic Stik's config and expects a refusal.
  The basic Stik now has a slipstream, so the base config already has `slipstream = true`. The flagged config
  is therefore the base config, and the stage correctly accepts it. On 16 December the same case refused with
  `invalid wake model or capability flag`. A possible owner fix is to invert the flag
  (`flagged[flag] = not base[flag]`), which keeps the flag–model mismatch refusal. That would be a gate change.
- **propeller: Mega Stick roster.** The verdict is pass, but `build.py` reports `incomplete propeller catalog`.
  The coverage now includes `propeller_mega-stick`, and `_extended_verification` requires exactly the previous
  ten-aircraft set. Either that set gains `mega-stick` or the oracle uses a fixed roster. This is a roster decision
  for the Mega Stick registration.

## Oracle coverage

- **(a) Ground-aware wake branch in `stage_evaluate`: not exercised.** The branch runs only when the aux
  downwash lag is NaN on a free-tail airplane with a ground. Every stage oracle that installs a lag (`stage`, `glow_stage`,
  `electric_stage`, `electric_propeller_terms`) sets it finite. The wake component oracles call
  `Slipstream.stage_loads` directly. The GDScript counterpart, `Dynamics._wake_downwash`, runs in quasi-static
  reference evaluations.
- **(b) FWU-24 tailless ground effect: exercised.** `variant_tailless_ground_effect` ran for 1,500 states, of
  which 775 had ground effect active. Both new refusals fired: `tailless ground effect has no tail downwash
  constants` and `missing downwash_exponent`.
- **(c) Zero-density branch in `nk_wake.hpp`: not exercised.** The wake and wake_spatial oracles sample density
  only between 0.9 and 1.3; the stage oracles use 1.225 or 0.9–1.3.
- **(d) Stik terms.** A scratch subclass probe used the same seed and states, and its totals equal the gates'.
  - **wake_spatial:** 102 wake states per Stik, all identical. States with a nonzero wake load: basic Stik 51,
    55AX 53, 61FX 57 and FS64V 64.
  - **propeller:** basic Stik, 1,193 states. Normal force was nonzero in 832 and P-factor in 686. The glow Stiks
    are skipped by design. The electric Stik had 0 nonzero states because its file has no slipstream or
    propeller side terms.
  - **No per-aircraft wake count:** the `wake` oracle samples no Stik (fixed four-aircraft list). `glow_stage`
    samples the three glow Stiks and `prescribed_stage` samples the basic Stik on `legacy-no-gear`. Both compare
    whole stage loads and do not count wake activity per aircraft.

## Not run

- `--install-app` and every post-install test. The installed library is still the refused 16 December build,
  so normal flights fall back to the reference backend.
- All scoped fleet runs and row renewals: `fleet.gd` requires the installed library. The rows and the
  fleet tests are unchanged.
- `check-sources.sh`, `fleet_ledger.py --check`, `test_golden`, `test_lateral_regime_consistency`,
  `test_regime_consistency`, `test_wind_flight` and `test_runway_start`.
- Windows and macOS libraries, the full campaign, tick cost and `.orfl` replay.
- The new gate evidence pins the harness. Any change to `stage_oracle.gd`, `propeller_oracle.gd` or `build.py`
  requires the gate pass again.
