# Native library renewal 2, 17 December 2026: stopped before installation

Linux x86-64 only. Implementation evidence, not physical validation. Procedure:
[morning renewal](2026-12-17-native-renewal.md). **Status:** every gate compared identically, but the installer
refused the `electric_propeller_terms` evidence, so the library was **not installed**; the morning's installed build
stays stale for today's data. Post-install tests, fleet rows and native-flight checks were not run.

## Starting state

- HEAD `6c8cea0e6`, with other teams' uncommitted work. The installed receipt has binary `575328297533…3d48ca9` and
  head `1ad7c3089`.
- **No C++ or law source changed.** `git log dccd2a026..HEAD -- research/native-kernel/src app/physics app/sim` lists
  `85f9630ac`, `adf51167f` and `6aa87fffb`. They touch only `app/sim/native_macos_domain.gd`, whose aircraft hash pins
  changed. The native source digest is still `af37e51d6152…`.
- **The receipt's mirrored-source comparison:** 15 of 148 sources differ. All 14 data files changed in today's
  landings. The 15th is `native_macos_domain.gd`, `3d406481` → `b7cf1183`.

Each data hash matches its landing record:

| File | Receipt → now | Record |
| --- | --- | --- |
| basic Stik | `9a8c92ae` → `6fe43754` | [Stik round 2](FWU-stik-round2-landing.md) |
| 61FX, 55AX, FS64V | `d70f1a95` → `6fcd0ffd`, `0b1434c4` → `0cedc1f8`, `f9b42116` → `62472a3c` | same |
| electric Stik, pack | `b4f2a044` → `d71e782f`, `95606097` → `94401568` | same (after [FWU-34](FWU-34-electric-stik.md)) |
| Extra 300 EP, pack | `22f404d2` → `b17dd156`, `0595b517` → `c1bb8d2e` | [EP lineage](FWU-31-34-extra-ep-lineage.md) |
| Twin Porter, pack | `a6d5f77c` → `5d0cafd8`, `5df00fd0` → `acf819f3` | [Twin Porter](FWU-33-twin-porter.md) |
| P-51, jet | `2f6673d8` → `d8229469`, `1096be89` → `46520f12` | [P-51 and jet](FWU-33-p51-jet.md) |
| Turbo Lumber, pack | `06c47dce` → `14c2c438`, `1b4be425` → `d8533603` | [Turbo Lumber](FWU-33-34-turbo-lumber.md) |

Unchanged: Big Gasser `089de693`, Extra 300S `0fd49750`, F4U `fc951898`, MoonRunner `98d7a0d0` (pack `ee71a47d`). Not
mirrored: Mega Stick `1477524b`; APC variants `4935dc25` and `89ba29e3` (round-2 record).

## Build and gates (20:25–20:36 UTC)

`build.py --jobs 4` reused the compiled objects in 1.9 s. **The binary is byte-identical to the morning's:
`575328297533…3d48ca9`.** The mutant is `3c8e63210bd9…`. Every gate ran in sequence with its `ORACLE_ARGUMENTS`.
Every comparison was identical:

| Gate | Compared | Gate | Compared | Gate | Compared |
| --- | ---: | --- | ---: | --- | ---: |
| stage_oracle | 140,729 | liquid_stage | 85,613 | weather_stage | 59,612 |
| trajectory | 21,878 | glow | 49,713 | wake | 21,245 |
| propeller | 83,861 | legacy_ground | 14,913 | wake_spatial | 20,792 |
| electric | 43,659 | glow_stage | 79,988 | gear | 39,611 |
| electric_stage | 100,638 | helicopter | 50,443 | prescribed_stage | 49,678 |
| liquid | 21,414 | helicopter_stage | 61,589 | | |
| electric_propeller_terms | 93,263 | weather | 21,809 | | |

- The mutant failed as required, with 120,544 of 140,729 comparisons identical.
- `wake_spatial` rose from 20,554 because the EP, Turbo Lumber and electric Stik now carry wakes. The other counts
  equal the morning's.
- The propeller gate's exact set still matches the catalog with `mega-stick`, so `build.py` was not changed. All 148
  mirrored sources still matched the build after the gates.

## Why installation was refused

`build.py --install-app` stopped with this error: `needs complete passing electric_propeller_terms evidence`. The
cause was `_electric_terms_verification`, which reports: "specimens must carry each term, all three together, and a
key-free control".
`electric_propeller_terms_oracle.gd` uses the **stock** EP, electric Stik and MoonRunner files as its controls. Its
header says the specimens are written "from stock electric files (unchanged otherwise)". Today's landings gave the
EP and the electric Stik all three terms, and the MoonRunner already carried normal force and P-factor. So no
specimen is key-free any more. **This is a gate-harness premise broken by data, not a C++ defect.** Every
comparison is identical, and all 19 other evidence files are accepted. The repair would go in the oracle or in
`build.py`'s rule, and both are outside this task's write scope.

- **Candidate repair, tested in scratch only:** add one key-free specimen. It is the stock electric Stik with
  `normal_force`, `pfactor_moment` and `slipstream` removed, and it serves as the activity control of
  `stik-el-control`. On the same seed: 101,761 of 101,761 comparisons identical. `_electric_terms_verification`
  accepts it. The stock terms change the reference loads at 480 of 720 grid points.
- **Component oracle (`run.py`, not an install gate):** 646,548 of 646,548 identical, but the verdict is fail. The
  error is `prepare_aero variant_legacy_horizontal failed: invalid elevator camber gain`.
  `_aero_variant_legacy_tail` removes the free-tail keys from the basic Stik but keeps its new camber. Both the loader
  and `nk_kernel.cpp` 223–229 refuse camber without a free tail, so native refuses correctly. In scratch, also
  removing the two camber keys gives 657,048 of 657,048 identical (the morning's count). Editing `oracle.gd` changes
  the harness hash of every gate, so every gate would need to be rerun after that edit.

## Coverage of the new data (gates' seeds; scratch probes reproduce each gate's totals)

- **(a) Electric propeller terms and wakes.**
  - **`propeller`:** normal force is nonzero in 873 of 1,192 states for the Turbo Lumber, 849 of 1,192 for the EP
    and 885 of 1,193 for the electric Stik. P-factor is nonzero in 872, 849 and 760 states.
  - **`wake_spatial`:** wake loads are nonzero in 42 (Lumber), 49 (EP) and 46 (electric Stik) of 85 states each.
  - **`electric_propeller_terms`:** uses the stock EP (ideal and pack) and the stock electric Stik as controls,
    under five weathers with grid, tape and events.
  - **`electric` and `electric_stage`:** sample the Lumber, the EP and the MoonRunner (`ELECTRIC_IDS`, not the
    electric Stik).
  - **Stock terms on the 720-point terms grid** (points where reference loads change; normal force / P-factor /
    wake): EP 348/348/448, electric Stik 408/408/376, Lumber 360/360/340. The Lumber's stock stage is compared
    natively in `electric_stage`, not in this gate.
- **(b) The EP's swirl 0.6 is sampled.** Its wake is compared in `wake_spatial` (85 states, 49 nonzero) and in
  `electric_propeller_terms` (stock control). Setting swirl to 0 changes the reference loads at 396 of 720 grid
  points.
- **(c) Split camber past the tail limit.** `wake_spatial`'s direct aero (`spatial_aero_loads`, both laws, every
  flyable airplane) compares about 110 states per airplane. The camber changes the loads or the domain in: P-51 67,
  jet 66, F4U 70, basic Stik 79, 61FX 76, 55AX 83, FS64V 70, electric Stik 77, EP 63, Extra 300S 65, Big Gasser
  58, Twin Porter 66, Lumber 66. `tail_lift` uses camber only past the tail's local limit. Flaps are deflected at
  random where they are simulated. The component oracle also compares `aero_loads` for every catalog airplane.
- **(d) Ground effect.** In the component oracle's `ground_effect_factors` and `aero_loads`, ground effect is active
  in 379 of 1,500 states for the EP and 582 of 1,500 for the Twin Porter. In `wake_spatial` it is active in none,
  because the states are 1–100 m up. The Twin Porter has no propeller terms or wake (waived): it shows 0 nonzero
  states in `propeller` and no wake states.

## Checks run, and what was not run

- **Reference backend, through the checked runner, each `ok: true`:** `test_golden` 4 flights, 0 failed (worst
  position error 1.4e-14 m); `test_lateral_regime_consistency` 114/0; `test_rate_regime_consistency` 310/0;
  `test_regime_consistency` 153/0; `test_wind_flight` 54/0; `test_runway_start` 20/0 (the basic Stik's
  crosswind start still refuses in the start solver); `test_envelope` 15/0.
- **`check-sources.sh`:** exit 0.
- **`fleet_ledger.py --check`:** exit 1, with five findings. Each one names an uncommitted Mega Stick variant file
  (`mega_stick_{aft_sweep,biplane,forward_sweep,glider,low_wing}.json`) that its team created at 20:42 during this
  run. The ledger has 0 open gaps otherwise. None of these files is mirrored or in the catalog.
- **Not run, because nothing was installed:** the post-install tests (59 `test_native*`, `test_glow_audio_state`,
  `test_macos_fleet_domain`, `test_guaro3d_twin_porter_native_flight`, `test_extra_300_native_flight` and
  `test_glow_audio`), every paired fleet run, the fleet-row renewals and their unit tests, and the native-flight
  evidence for each family. The installed receipt still pins the morning's data. The loader refuses a library on the
  first mirrored mismatch, as recorded on [16 December](2026-12-16-native-renewal.md#starting-state), so local
  flights stay on the reference backend. I did not run a check of this.
- **Not run at all:** the Windows and macOS libraries, the full campaign, tick cost and `.orfl` replay.
