# Ugly Stik: two stock variants, one basic reference

**Status.** EL1e-STIK-00…08 is implemented in software with bounded verification. Broader native coverage, performance, release and physical/pilot gates remain [open](#open-work). Fixed-wing physics and aircraft data own this, with NITRO, EL/BAT, AS, AE, AFC, UI, US and native-backend owners. [Implementation evidence](../research/propulsion/ugly-stik-implementation-2026-11-08.md) · [Stik guide](../UGLY-STIK-PLAN.md) · [Tracks](../TRACKS.md)

## Current behavior

Home and the Workshop's new-stock picker offer exactly two Ugly Stiks. Selection does not mean physical validation.

| Configuration | Canonical ID | Role |
| --- | --- | --- |
| Basic / MAX-61FX reference | `jensen-das-ugly-stik-60` | Application default, first in every list and common test reference. MAX-61FX/APC 12x6 representation, prescribed fuel and its existing RPM law, 15 m/s airborne start. |
| Electric 6S (experimental) | `stik-electric-6s` | Scorpion SII-4020-540KV, APC 12x8E, 6S 4000 mAh LiPo. Normal flight defaults to the finite `pack_ecm` pack; ideal fixed voltage is an explicit choice. |

The finite-glow `stik-glow-61fx-2t`, `stik-glow-55ax-2t` and `stik-glow-fs64v-4t` stay in the technical [catalog](../../app/app_state/aircraft_catalog.gd) with `player_selectable = false`. Explicit CLI launch, tests, generators and saved Workshop builds still use them.

## Decisions

- **Do not replace the basic aircraft with `stik-glow-61fx-2t`.** It shares the engine name but has finite fuel, a coupled shaft and a 20 m/s start, so it changes physics, state and saved identities. Promotion would be a separate physics decision; [FWU-36](../decisions/flight-models.md#give-every-airplane-the-same-physical-baseline) records the current conditions.
- **Baseline physics may change.** That same decision lifted this plan's original freeze on the basic aircraft's data and goldens for baseline mechanisms. Each change must be intentional and explained, and fly first on the finite-glow 61FX. IDs, saves and the default selection stay.
- **The basic JSON is a donor.** The [glow](../../research/glow-engines/build_installations.py), [Extra](../../research/extra-300/ex05/derive_physics.py), [P-51](../../research/p51/p51-05/derive_physics.py) and [Avanti](../../research/avanti-s/av06/derive_physics.py) generators read it. Do not move or rename it, and check their outputs when it changes. Its hash is also pinned by the companion profile, Workshop records and native receipts.
- **Modes are not aircraft.** One electric ID owns ideal `data` and finite-pack `battery_data`, generated from one installation source. Only the declared energy and supervisor fields differ.
- **The Workshop is ideal-only for the electric aircraft.** It labels fixed voltage without depletion and refuses finite-pack trial claims instead of downgrading them. Pack-mode editing would be a separate AE/BAT feature.
- **Natural Random v1 and companions are unchanged.** The seeded five-aircraft pool and seed mapping stay fixed. The electric aircraft has no companion support until qualified.

## Catalog and saved-selection contract

| Boundary | Contract |
| --- | --- |
| Technical registry | `ENTRIES`, `entry`, `has`, `ids`, `can_fly`, `step` and fleet lists cover every configuration. Keep `ENTRIES` literal: Workshop and economy generators parse it. Tests, validators, generators and native oracles use this list, so do not filter `airplane_flyable_ids()` globally. |
| Player selection | `is_player_selectable`, `player_entries`, `player_ids` and `player_step` filter in technical order and return canonical IDs. An omitted flag means selectable. Shape variants (`variant_of`) stay out of the main list. Hidden or unknown origins return an explicit empty result. The `skywalker-x8` → `moonrunner-x99` alias still resolves. |
| Saved hidden selection | Home resolves it to basic for the session, with a localized notice. Loading never writes. Unrelated saves keep the original ID until an explicit choice or successful Fly is saved. |
| Preference writes | Schema 6. Serialize to a temporary sibling, reload and validate, then publish, keeping one verified previous version for recovery. A failed save retains the original bytes and marker. Future schemas and read-only files stay protected. No power-loss durability is claimed. [Recovery](../TOOLS.md#preference-file-recovery) |
| Programmatic and debug selection | Reject hidden or unknown stock IDs before changing any state. Composed `setup`/`fly` requests are validated as a whole and never start the previous aircraft after a rejection. |
| Explicit hidden-ID CLI | Launch the exact historical configuration, labeled research-only. Unknown IDs fail. |
| Workshop documents | Basic and hidden-glow documents keep loading, editing and exporting under their own identity. Do not convert their physics. |
| Replays and checkpoints | Source, configuration and solver checks stay strict. Unchanged JSON alone does not guarantee replay across builds. |
| Synthetic `--electric-demo` | Keep its fixtures; they are not the sourced 6S aircraft. |

## Electric installation contract

The [installation dossier](../../research/propulsion/stik-6s/README.md) owns source points, the motor fit, residuals and operating limits. The [selection record](../research/propulsion/ugly-stik-6s-selection-2026-11-08.md) pins the pack and ESC references (Gens ace GEA406S60X9GT, Scorpion Tribunus III 06-80A).

- **Selection.** 12x8E replaced 13x8E and 13x6.5E, whose estimated full-charge currents exceeded the 68 A screening level.
- **Mass.** The estimated inventory is 2.600082 kg after removing glow hardware, the receiver pack, the unused throttle servo and the donor's virtual balance fixture. Do not add ballast to reach the original 3.0–3.4 kg screening aim.
- **Screening targets.** At least 350 W/kg electrical input and 1.2 static thrust/weight at the declared nominal bench point. These are not measured acceptance.
- **Limits.** The steady full-charge screen passes at sampled axial speeds of 0–30 m/s. It does not qualify startup: the ideal ESC has no current limiter, and the estimated zero-speed, full-duty transient is about 195 A. If a hardware check fails, revise the installation rather than adding an unsupported throttle cap or invented ESC protection.
- **Contact.** The lighter aircraft needs two contact substeps at 240 Hz. The dynamic-battery whole-tick policy owns that subdivision and samples the ESC supervisor once at the outer endpoint. Do not lower gear stiffness or add fictitious mass. Check the installed callback identity before suppressing the kernel's own substep request.
- **Wheels.** The electric entry shares the donor's wheel-profile key through a closed default-registry alias. Explicit profiles keep precedence, and a missing donor is refused.
- **Provenance.** Do not label the class-curve pack or ideal ESC as measured brand behavior, or copy Turbo Lumber wiring, cooling or cutoff settings. Keep nominal motor values separate from the fitted Kv and resistance. One static point cannot serve as fit, check and validation.

### Sources and generation order

| Source | Output |
| --- | --- |
| [`installation.json`, `build_aircraft.py`](../../research/propulsion/stik-6s/) | [Ideal](../../app/data/aircraft/stik_electric_6s.json) and [pack](../../app/data/aircraft/battery/stik_electric_6s_pack.json) aircraft |
| [Battery builder](../../research/battery/bat-05/build_batteries.py) | Pack record `lipo-6s1p-4000-gea406s60x9gt-est-v1` |
| [`assets/aircraft/stik-electric-6s/`](../../assets/aircraft/stik-electric-6s/) | Independent visual family, registered through the closed [model overlay](../../app/aircraft/model_overlay_registry.gd) |
| [Economy sources](../../research/crash-economics/) | Costing for every technical ID; electric prices remain explicitly missing |

Regenerate in this order: pack → ideal/pack aircraft → [overlay proof](../../research/aircraft-standardization/build_overlay_proof.py) → model manifests → customization proofs → Workshop descriptors → economy → native identity and receipts. Use each tool's `--check` and the [Workshop workflow](../TOOLS.md#aircraft-workshop), then run the actual loader.

- Do not add this family to the global `model-bindings.json`: its hash enters every legacy physical manifest.
- An overlay-registry change legitimately refreshes MoonRunner's proof chain. Check its model and saved records, and reject any physical-data change.
- Register entries atomically. An incomplete entry can break crash-cost lookup for every aircraft, including the basic one.
- Never mutate shared geometry, materials or caches to hide glow equipment.

## Open work

| Gate | What remains |
| --- | --- |
| Electrical characterization | The conditional fit differs from the manufacturer's nominal static point by about −12% current and +15% thrust. Measure motor, propeller and pack; startup current; thermal behavior; ESC firmware and BEC setting. |
| Physical fit | Pack bay, wiring, cooling, retention, actual CG range, and prop clearance in taxi and landing. |
| Flight | Held-out flight and endurance measurements, powered stability and pilot acceptance. |
| Native and performance | Broader fleet and weather coverage, Windows/macOS admission and 1080p Gate P for the electric aircraft. Only scoped calm Linux rows were qualified in November; later data or source changes need fresh receipts. |
| Release | Required CI, full platform exports, and a companion rebind on a stable committed source. |

[ROADMAP](../../ROADMAP.md) owns priority and the measurement tolerances, and lists the electric Stik's smoke-profile lookup gap.

## Acceptance for changes

Select the checks that match the change:

| Change | Focused checks (under `app/tests/`) |
| --- | --- |
| Visibility, preferences, automation | `test_stik_stock_selection.gd`, `test_aircraft_catalog.gd`, `test_ui_aircraft.gd`, `test_ui_preserved_choices.gd`, `test_ui_battery_mode.gd`, `test_debug_bridge.gd`, `test_debug_bridge_contracts.gd` |
| Pack and installation | `test_stik_electric_6s.gd`, `test_stik_electric_6s_ground.gd`, `test_stik_electric_6s_low_soc.gd`, `test_electric_contact_step.gd`, `test_stik_wheel_profile_alias.gd` and the battery suites, including Turbo Lumber cases |
| Models and registration | `test_stik_electric_overlay.gd`, `test_moonrunner_overlay.gd`, `test_aircraft_model_manifest.gd`, `test_aircraft_package_proofs.gd`, `test_presentation_sources.gd`, `test_economy_catalog.gd` and generator freshness |
| Workshop | Descriptor, compiler, store, bundle, trial and presentation suites with basic, hidden-glow and historical MoonRunner/Skywalker documents |
| Physics and backend | `test_golden.gd`, `test_glow_connected_trial.gd`, `test_contact_policy.gd`, `test_native_replay.gd` and [native qualification](../../research/native-kernel/README.md) |

Judge results by case identity as well as totals: compare enumerated IDs and admitted, skipped and refused cases. Switching electric → basic → electric and running both at once must not leak equipment, paint, smoke or audio. A package with missing or corrupt pack data, proofs or economy records must fail visibly instead of falling back to the basic model.

Stop and investigate unexplained base or golden changes, missing cases, hidden-ID substitution, lost Workshop capability, false battery labels or stale native receipts. Do not delete tests, loosen tolerances or redirect finite-engine cases to prescribed physics to get a green suite.

## Delivered steps

Results are in the [implementation evidence](../research/propulsion/ugly-stik-implementation-2026-11-08.md).

| ID | Outcome |
| --- | --- |
| EL1e-STIK-00 | Sourced motor, propeller, pack and ESC selection; preservation policy |
| EL1e-STIK-01 | Baseline identities, goldens and case rosters frozen |
| EL1e-STIK-02 | Player APIs, saved-selection resolution, recoverable preference writes, atomic debug rejection |
| EL1e-STIK-03a | Pack record and deterministic ideal/pack generator |
| EL1e-STIK-03b | Closed overlay registry and independent electric presentation |
| EL1e-STIK-03c | Atomic technical registration with descriptor, proofs and economy entry |
| EL1e-STIK-04 | Lifecycle, visuals, ideal-only Workshop and compatibility checks |
| EL1e-STIK-05 | Visibility cutover to exactly two stock Stiks |
| EL1e-STIK-06 | Regression roster reconciled; technical coverage retained |
| EL1e-STIK-07 | Exported-package smoke test and scoped Linux native receipts; wider gates are listed above |
| EL1e-STIK-08 | Owning guides updated |
