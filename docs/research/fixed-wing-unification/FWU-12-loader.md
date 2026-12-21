# FWU-12/13 · Fixed-wing loader · 21 December 2026

[Phase B](../../plans/fixed-wing-physics-unification.md#phase-b--structure) covers two separate changes. These results apply to the [loader](../../../app/physics/aircraft_data.gd) at `23f175940` over the `9cefee53f` test roster. The [strip and tail candidate](FWU-10-evaluators.md) remains separate. Both the C++ stage and the reference consume the same model. Parsing runs before flight. No equation, integration step, aircraft data or golden flight changed.

## Boundaries

- [Propeller parsing](../../../app/tests/test_propeller_parsing.gd) shares dimensions, tables, thrust axis, forces and wake input. Only electric and legacy shaft drives admit negative power coefficients. Installed glow also admits the hover force with normal force. Prescribed RPM does not. An implicit axial electric drive cannot opt into optional loads. Electric evidence stays closed and Workshop scaling stays on the combustion path.
- Preserve insertion order and key types. An early candidate changed the serialized model for 19 aircraft even though the values compared equal. The four-drive test checks the original combustion `StringName` and electric `String` keys.
- [Side force](../../../app/tests/test_body_side_force.gd) and [roll](../../../app/tests/test_wing_body_roll.gd) use the fin contribution about the aerodynamic reference point. Above an absolute difference of 1e-8, a missing optional contribution warns and an inconsistent supplied contribution fails. A zero value counts as supplied. The four synthetic electric Stik files each gain two warnings.

## Linux checks

Uranio CT603, x86-64, headless Godot `4.8.beta2.official.cafc17a19`, 240 Hz. Use the [FWU-01 inputs](FWU-01-linux-inputs.csv) and the [checked runner](../../tools/shared.md#one-godot-script). The remote copies had local Git history. Identify the inputs by their file hashes.

| Input | SHA-256 |
| --- | --- |
| Original loader | `a828220c54b5e79b7454542d8de318195597e8343b179a057ca4b01a3d067fd5` |
| Shared loader | `f506e5b1d9a3ac1119b1acb9da39e06590bee9e04be9a7e23abb17613f6b3586` |
| Rebuilt Linux library | `831cd8dfb2dc0f90608dd581e1e6bc4a2a3a398ea7fd9c01ccc2a95d1d235dcc` |

1. Both versions passed the [195 schema cases](../../../research/aircraft-standardization/test_schema_v2.py). For the direct comparison, generate the cases once with `build_cases` and add the five pack files. Pass each identical path to both loaders. Compare acceptance and `var_to_bytes` of the model, errors and pre-existing warnings. All 74 accepted and 126 refused inputs matched. Only the two new warning kinds appeared, 20 instances including derived fixtures. Regenerating the duplicate-ID case independently can change which inventory index is reported.
2. The four-drive test passed 56 checks on both versions. The revised loader passed 64 side-force and 20 roll checks, the aircraft contract, electric, shaft, glow, hover, Creator and Workshop tests and all four goldens. The [D11g](../aero-consistency/D11g/README.md) generator and updater passed. Only the loader digest changed among the 157 source entries. Numerical and provenance fields matched.
3. [Card v5](../../../research/flight-test/README.md) compared at `--abs 0 --rel 0 --fail-on-change`. Only elapsed wall time differed in the profiles. The Stik completed 40 valid cases. The P-51 completed 39. Its left cross-controlled stall reached the 60 m floor at 8.3 s on both versions.
4. [Native replay](../../../research/fixed-wing-unification/README.md#native-recording-and-exact-replay-fwu-01) passed all 25 inputs on each installation with its matching backend. Each recording includes ticks 0 through 240 with unchanged solver identity during exact replay. Replaying the original native Stik and P-51 ideal tapes as reference candidates produced byte-identical CSVs with 241 rows each and `solver_changed=true`. Those two comparisons cover the recorded commands only.
5. All nine [companion tapes](../ai-companions/AFC-02/rebinds/2026-12-21-eed04c7a-to-ed609671.json) matched at 2,881 rows apiece. The solver pin check and 49 rebind tests passed. The separate UI behavior manifest already disagreed with the Home scripts on the test roster. No UI pins were changed.

The [fleet probe](../../../research/aircraft-standardization/fleet_probe.gd) matched 50 complete 240-tick flights including replay from tick 120. The [contact probe](../../../research/aircraft-standardization/contact_probe.gd) matched seven cases. The original and revised projects produced identical reports with the same rebuilt library.

## Publication

[Hosted collection](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/50717519978) compared the [accepted baseline](../release-readiness/PT1-CI-00/publication-fwu-2026-12-19.md) at `afa56b531` with `23f175940`. All eight Linux and Windows captures matched on the first attempt. The [receipt](../release-readiness/PT1-CI-00/publication-fwu-2026-12-21.json) changes one of 19 source pins. The family payloads, event tapes and historical fixture remain unchanged. The Linux publication tests passed 214 shaft and 313 weather checks. The packer and collector passed 14 Python tests. Windows coverage here is limited to the captures.

## Native evidence

The [Linux builder](../../../research/native-kernel/build.py) accepted all 20 fresh reports against the renewed harness and the pinned toolchain. The 19 positive gates matched all 1,338,895 comparisons including the 960-tick trajectory. The negative control matched 120,544 of 140,729 and failed as required. The installed session, replay and stage checks passed 368, 319 and 104 checks with native coverage. The installed receipt SHA-256 was `7e49d09ed00f31fe9d4519b7aaeb2cb6628c73aec49b3052f585da50f2966241`.

The [previous Linux observations](FWU-01-native-baseline.md#moonrunner-and-twin-porter) bind the earlier library. The original loader with that library reproduced the four prior configuration hashes. Switching the original loader to the rebuilt library changed just the checkpoint digest in each live configuration. The new loader on that same binary reproduced all four new hashes. Only the binary and those four pins changed in the [harness](../../../research/native-kernel/fleet.gd) and [independent verifier](../../../research/native-kernel/fleet_campaign.py).

For each MoonRunner battery and contact setting, run the declared spatial-crosswind hand launch with 600 warm-up and 2,400 requested sample ticks. Both loaders on the rebuilt library produced identical full terminal reports. The pack reached the tree at tick 1,582 and ideal supply at 2,015. The four-row JSON SHA-256 was `664954dca76ffeffce493f09525f574f53eb0e517138f1a27abd5d81b24bcc45` using the declared order and full-precision serialization. The Python verifier accepted each row and refused a substituted binary identity. The [fleet policy](../../../research/native-kernel/test_fleet.gd) passed 686 checks with both proof options. The campaign verifier passed 69 tests.

## Tick cost

The [96 runs](FWU-12-ticks.csv) used the [structure probe](../../../research/fixed-wing-unification/structure_probe.gd) on an exclusive turn with the same compiled library on both sides. The shared RTX 3060 Ti reported 0% utilization before the turn. Each case used three alternating pairs with the baseline first in pairs one and three. Sample 600 ticks after 120 warm-up ticks, or 480 for the maneuver. The stalled start begins at 15° and allows recovery. Every boundary fingerprint matched across revisions, repeats and backends, including loads, state and events.

**Cost remains open.** Five native and three reference medians rose. The largest increases were 3 µs on the native P-51 maneuver and 23 µs on the reference P-51 stalled start. The [session probe](../../../research/performance/session_probe.gd) loads data before timing ticks. Three paired observations cannot resolve small differences against host variation. Repeat the measurements before closing Phase B. These results do not qualify other native platforms, the complete campaign, physical accuracy or pilot acceptance.
