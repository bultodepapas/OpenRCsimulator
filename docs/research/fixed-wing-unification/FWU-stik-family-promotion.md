# FWU-37/25 and FWU-34 promoted to the Ugly Stik family (2026-12-17)

The lead's promotion of the [61FX witness](FWU-stik-61fx-witness.md) (decision D2). It covers W2 (body side force and crossflow), W3 (propeller normal force and P-factor) and W4 (segmented tail wake, swirl 0). It also lands the aileron gain that FWU-38 step 2 owes ([record](FWU-38-step2-antisymmetric-map.md)). The basic Stik, all five glow variants and the electric Stik with its pack move. Baseline and candidate always ran on the same tree, after FWU-38 step 2.

## One rule, three owners

- `research/glow-engines/stik_witness.py` is now the family rule. `apply()` derives W2–W4 for any Stik-family installation from its own Ct(J), blade section and hub; `aileron()` re-derives τ with `research/aero/aileron_effectiveness.py` from the D11-R1 inputs. W1 stays in the file, unshipped.
- **Basic Stik (hand-owned, no generator).** `python3 research/glow-engines/stik_witness.py [--check]` strips the keys this rule owns, re-derives them and writes or compares the bytes.
  - W3 takes Ct(J) from the Stik's own `ct_table` (UIUC APC 11×6 proxy) and the blade section of the same APC 12×6 from `app/data/glow/stik_61fx_2t.json`.
  - The loader requires an authored shaft for these laws, so `thrust_angles` [0, 0] is added (estimated, axial, as on every glow variant).
  - The diff holds only these additions and the aileron value and source.
- **Glow variants (`build_installations.py`).** The fx61-only branch is gone. W2 and τ arrive with the donor copy; each variant's W3 and W4 are re-derived from its own Glow surrogate and hub. The 61FX is an ordinary variant. Against the witness bytes `d129cb4d…`, its values differ only in τ, its key order is identical, and 25 source strings now name this record.
- **Electric Stik (`research/propulsion/stik-6s/build_aircraft.py`).** Its aero and reference block is the donor's, so W2 and τ follow and the lineage guard holds.
  - W3 and W4 were **not** adopted: the electric propeller's data has no blade section (chord, count, section slope), so the rule cannot derive its tables cleanly.
  - The ledger keeps NF, PF and SS as open gaps with that reason.
  - The synthetic electric fixtures were not touched; no test required them to follow.

## Files (sha256, old → new)

| File | Old | New | What moved |
| --- | --- | --- | --- |
| `jensen_ugly_stik_60.json` | `5635e7f7…` | `9a8c92ae…` | W2, W3, W4, `thrust_angles`, τ 0.215115 → 0.249700 |
| `stik_glow_55ax_2t.json` | `a71cf12e…` | `0b1434c4…` | W2, τ (donor); W3/W4 (own surrogate) |
| `stik_glow_55ax_2t_apc_13x6.json` | `19b319f1…` | `14aa5e03…` | same |
| `stik_glow_61fx_2t.json` | `d129cb4d…` | `d70f1a95…` | τ; sources |
| `stik_glow_fs64v_4t.json` | `47c09726…` | `f9b42116…` | same as 55AX |
| `stik_glow_fs64v_4t_apc_13x6.json` | `877cd05d…` | `c67ba2e8…` | same |
| `stik_electric_6s.json` | `830137e2…` | `b4f2a044…` | W2, τ |
| `battery/stik_electric_6s_pack.json` | `fbbfd745…` | `95606097…` | W2, τ |

The five `app/data/glow/*` installation profiles keep their bytes.

## Prediction (from the scratch basic-Stik candidate, before landing)

The [witness record's qualification](FWU-stik-61fx-witness.md#promotion-qualification-w2--w3--w4-swirl-0-on-a-scratch-basic-stik) predicted:
- Dutch roll ω·b/2V 1.181 of the 25e (band 0.8–1.2), ζ 0.315.
- Spiral stable at the 25e CL, τ 46 s; λ at 15 m/s −0.0031 1/s.
- Doublet decay 6.5/6.4 %.
- 16 `test_modes` bands to re-record.
- Lateral ratios CYβ 0.93, Clβ 0.97, Cnβ 1.04.
- On the card: roll −2 to −4 %, knife-edge full-power sink ≈ 0, takeoff roll −2.8 m.

τ was not part of that candidate. It raises local aileron power by 1/0.8615, which matters only where the local law carries the roll: the helix ratio should go from 0.92 to about 1.07.

## Landed measurement (basic Stik)

- **`test_rudder_authority`, 34/0:** Dutch roll 1.181× (0.769 Hz at 18.82 m/s), ζ 0.315, spiral τ 45.96 s stable, decay 6.5 %/6.4 %. This equals the prediction.
- **`test_lateral_regime_consistency`:** the Stik reads CYβ 0.93, Clβ 0.97, Cnβ 1.04, and roll helix 1.07 (0.127 oracle against 0.136 local, local Clp −0.422).
- **Other Stik tests on the landed data, 0 failures each:** `test_modes` 42 (after the re-record below), `test_handling` 9, `test_damping_regimes` 20, `test_regime_consistency` 143.

## Tests re-recorded or repaired

- **`test_modes`:** BANDS re-recorded. Old → new, in the order short period Hz, ζ; phugoid Hz, ζ; roll τ; Dutch roll Hz, ζ; spiral λ; lag root:
  - **10 m/s:** 0.9806 → 0.9755, 0.7805 → 0.7852, 0.1692 → 0.1682, 0.0681 → 0.0688, 0.08318 → 0.08299, 0.5439 → 0.6549, 0.3095 → 0.3287, 0.2699 → 0.2853, −10.978 → −10.962.
  - **15 m/s:** 1.3317 → 1.4206, 0.9439 → 0.9345, 0.1010 → 0.1110, 0.2457 → 0.2132, 0.05142 → 0.05137, 0.5587 → 0.6440, 0.3239 → 0.3172, −0.0388 → −0.0031, −15.370 → −14.855.
  - **25 m/s:** 2.1342 → 2.3090, 0.9931 → 0.9763, 0.0594 → 0.0709, 0.7639 → 0.6242, 0.03061 → 0.03059, 0.8720 → 0.9884, 0.3239 → 0.3155, −0.0467 → −0.0279, −25.199 → −24.148.
  - Its physics checks are unchanged and pass.
- **`test_lateral_regime_consistency`:** the stale exceptions for the basic, 55AX and FS64V Stiks (CYβ 0.56, Clβ 0.19) are removed. So is the electric Stik's (CYβ, Clβ, Cnβ 0.14): its Cnβ went from 1.12 to 1.04.
- **`test_propeller_wake`:** the four Stik-family files now must carry the wake with swirl 0 (22/0).
- **`test_body_side_force`:** the Stik must carry the side force. The opt-out form stays the test's undeclared copy, and the basic Stik joins the reverse-flow loop (60/0).
- **`test_takeoff_roll`:** the record reads "wash ON" (8/0).
- **`test_runway_start`:** a physics repair. The static balance now includes the idle wake's force from `Slipstream.loads` at the solved pose: the horizontal force [−0.00489, −0.00229, 0.00677] N, and lift in the vertical balance. Both close to 1e-9 N (18/0).
- **Scoped identities in other tests:**
  - `test_aircraft_data`: the v1 contract fixture strips the v2-only `body_crossflow_position`, because the adapter passes v2 keys through so that the v1 path refuses them (`test_aircraft_contract`, 6,128/0). The axial hub-move identity now leaves out the in-plane normal force and P-factor (88/0).
  - `test_intended_hull_support`: the same v1 strip (174/0).
  - `test_glow_hub_inflow`: the hub-power closure now covers the axial shaft only (168/0).
  - `test_glow_stage_reuse`: the combined call passes the stage's thrust and torque, as `physics/glow/flight.gd` does and the `dynamics.gd` contract requires for washed installations (2,005/0).
  - `test_trim`: the 30 s hands-off flight integrates `Dynamics.loads`, the model the trim balances (14/0). Before, it omitted the wake, so the trim was not an equilibrium: the heading drifted −150° in 30 s.
  - `test_wing_body_roll`: its "fin only" form also strips the body side force (17/0).
  - Recorded "Stik has no wake" statements now read the other way in `test_trace_metadata`, `test_slipstream_downwash` (15/0) and `test_wash_profile` (20/0).

## Goldens (re-recorded 2026-12-17, reference backend)

Each golden's own command tape, reference backend (`gdscript_reference`), Godot 4.8-beta2. OLD is the stored file (checkpoints every 60 ticks, so its pinned values are sampled there); STEP2 is the current tree with the pre-promotion Stik bytes (`5635e7f7…`, loaded from scratch); NEW is the current tree. Peak / final differences: position m, attitude °, airspeed m/s; "first" is the first tick (OLD: checkpoint) with any state component > 1e-9.

| Golden | OLD → STEP2 | STEP2 → NEW (tape) | Pinned quantity, OLD / STEP2 / NEW | Mechanism |
| --- | --- | --- | --- | --- |
| `roll_15` | 0.34/0.34 m, 2.8/2.6°, 0.08 m/s; first 120 | 1.29/1.29 m, 7.1/4.8°, 0.15/0.12 m/s; first 0 | p peak 122.5/122.5/122.7 °/s; time to 90° bank 0.935/0.960/0.898 s; bank at pulse end 96.9/94.6/101.6° | step 2 (local `Clδa` −13.9 %); then τ: without it NEW takes 0.967 s and banks 93.6° |
| `pull_throttle` | 0.22/0.22 m, 0.8/0.8°, 0.01 m/s; first 120 | 4.77/4.77 m, 15.5/15.5°, 0.86/0.86 m/s; first 0 | q peak 83.6/83.7/94.9 °/s; height gain 27.40/27.39/25.70 m; speed change −5.29/−5.28/−4.42 m/s | W4: without it q 84.8 °/s, 27.15 m, −5.15 m/s |
| `rudder_doublet` | 0.23/0.23 m, 1.8/0.7°, 0.02 m/s; first 180 | 2.03/2.03 m, 5.8/3.8°, 0.38/0.03 m/s; first 0 | r +79.3/−84.4 → +83.2/−88.4 °/s; β +19.6/−24.7 → +22.6/−24.1°; first half-cycle β ratio 0.41 → 0.32 (OLD sampled: r +78.3/−73.0, β +19.1/−23.5) | W4 raises β (without it +18.0°); W2 cuts it (without it −25.9°, ratio 0.37) |
| `glide_15` | ≤ 7.1e-15; none | 0; none | sink 1.619 m/s, glide angle −6.20° on all three | none: engine stopped, β 0, no aileron |

- **Explanation.** Step 2 moves the three powered goldens at the record's ticks (61, 63, 121; first blended tick 140, 116, 142) by 0.2–0.3 m, through the wake source and the local roll law. The promotion then moves them through its mechanisms, isolated by removing one from the NEW file each time:
  - **`roll_15`:** τ raises the post-blend roll rate (tick 180) from 97.4 to 110.7 °/s (+14 %). The record's local aileron power is 1/0.8615 (+16 %), with helix ratio 0.92 → 1.07.
  - **`pull_throttle`:** W4 raises pitch authority at full power (+13 % q). The witness wake table has the same sign (dMy/dδe ×4 at 10 m/s, held rpm).
  - **`rudder_doublet`:** W4 raises rudder power, and W2 cuts sideslip and adds large-β damping.
  - **Small doublets** (stick 0.05 and 0.2, scratch): the Dutch roll goes from 0.526–0.530 to 0.605–0.611 Hz (+15 %), or 0.506–0.509 Hz without W4. That matches `test_modes` 0.5587 → 0.6440 Hz. At full rudder (β 20–25°) both half-periods are about 0.83 s: a nonlinear fin and body regime, not a contradiction.
- **Trim.** The NEW trim differs: pitch 0.13842 → 0.14538, yaw 0.01892 → 0.02131, throttle 0.28256 → 0.28460. Flown with its own trim, the tape is therefore new; against STEP2 it differs at the end by 0.96 m (`roll_15`), 5.30 m (`pull_throttle`) and 2.14 m (`rudder_doublet`).
- **Re-recorded** with `tests/record_golden.gd`. The new checkpoints equal the own-trim probe runs within 5e-14. New sha256: `roll_15` `3c808a4d…` → `b2075ad4…`, `pull_throttle` `26e5c25a…` → `f4ea79eb…`, `rudder_doublet` `5313e924…` → `47079bf2…`. The old bytes stay in Git (`HEAD`).
- **`glide_15` keeps its bytes** (`dc1323fb…`): no physics change reaches it. The recorder rewrote it, and the original was put back.
- **Replay.** `test_golden` ran twice in two processes: 4/0 each, identical output, worst error ≤ 7.1e-15 m, 3.6e-15 m/s, 5.6e-17 (quaternion) and 2.2e-16 rad/s, with auxiliary and discrete state ok. Golden v1 is a tolerance replay, not `.orfl` byte replay. Its consumers also pass: `test_replay_policy` 50/0 and `test_replay_integrity` 153/0.

## Stopped before the goldens (resolved)

The lead's rule is that a failing physics criterion stops the promotion, and one failed. The data, identities and recorded bands above landed first; the goldens and derived-artefact renewals followed after both blockers below were resolved. The native step is still open.

- **Physics, `test_wind_flight`: 3 of 51 failed, 0 with the old bytes.** The failing checks were the same-state session-against-Dynamics loads, the mild-wind runway residual (8.7e-5 m/s², 5.0e-4 rad/s² against 1e-8) and a 1.4 µm idle creep in 10 s. W4 alone caused all three. **Resolved** ([repair](FWU-wake-in-wind-repair.md)): the runway solver's quasi-static wake ignored ground effect in its downwash source (shared code, also on the P-51, F4U and Big Gasser), and the test passed wheel rim speeds as wake state. Now 54/0.
- **Workshop, a regression on the stock Stik.** The module registry gave normal-force coupling no V1 virtual transform, so W3 removed the scale, weight and power recipes: `test_workshop_compiler` failed 32 of 357 and `test_workshop_virtual_size` 7 of 47. **Resolved:** the tables are nondimensional, so the restriction was removed; now 441/0 and 181/0 ([transform record](FWU-workshop-normal-force-transform.md)). `test_workshop_store`'s 2 failures pin a MoonRunner snapshot, not Stik bytes.
- **Pins:** see [Identities](#identities-that-depend-on-the-stik-bytes).

## Identities that depend on the Stik bytes

- **(a) `tools/godot/fixed_brake_legacy.py`.** `STIK_PRIOR` is `5635e7f7…`; `STIK_CURRENT` is `9a8c92ae…`. `STIK_FWU_EDITS` holds four exact (current, prior) blocks, applied in order: τ; W2 (three keys); W3 (`thrust_angles`, `normal_force`, `pfactor_moment`); W4 (`slipstream`). The two tables are written as byte rows through `_stik_rows`. Every intermediate parses as JSON. The gate reads only the basic Stik; the glow variants are not candidate inputs, and the historical tree keeps its own pins for them. `test_fixed_brake_legacy.py` failed 6 errors before the chain, all "candidate Stik is not the pinned identity". With the chain and the new `test_stik_fwu_blocks_are_the_only_change_from_the_prior_pin` it passes 33/0.
  - **First full gate run:** `candidate differs: gp-extra-300s-60 checkpoint`. All four aircraft differed: the Avanti only in its configuration hash, the others also in trims at about 1e-9.
  - **Diagnosis** on a matched reference rebuilt with the gate's own functions (beta2). Without the change below, all four differ, reproducing the gate's capture byte for byte. Backporting only the seven FWU-38 step 2 hunks of `aircraft_data.gd` makes all four checkpoints, metadata, CSV and three-tick states byte-identical. So step 2 alone explains every difference: (ii) the wake repair, (iii) the trim change and (iv)–(vii) contribute nothing. The scenario is a calm, airborne, trimmed launch, so the ground-only wake branch never runs.
  - **Admitted** as `FWU38_STEP2_EDITS`: the candidate's exact hunks, appended to the pinned `aircraft_data.gd` identity edits (new patched hash `9a327ea0…`) and required once each in the candidate (`CANDIDATE_IDENTITY_MARKERS`). The FWU-24 tailless hunks are excluded. New test `test_fwu38_step2_backport_is_the_candidate_loader_law_exactly`; the unit tests pass 34/0.
  - **Two more gate runs.** Both reproduced the 16 historical goldens, passed the matched comparison and printed `Fixed brake candidate: 258 checks, 0 failed`. Both then ended `Fixed-brake gate failed: candidate inputs changed during the comparison`, because other sessions edited `app/` mid-run: first `physics/slipstream.gd` (a zero-density guard) and explore/test files, then `tests/test_propeller_wake.gd`. Certification needs one more run (about 6 min) on a quiet tree.
  - **Certified 2026-12-17 15:25 UTC.** Run by the lead on a frozen copy of `app/` (`--project`), because another session was editing `app/`: `Fixed brake candidate: 258 checks, 0 failed`, then `Fixed-brake: all 16 beta1 original goldens and beta2 same-host candidate values and digests match`, exit 0. Captures: `tmp/fixed-brake-evidence/fixed-brake-yj7kj_r7/` (local, not committed).
- **(b) `research/flight-robustness/d8b-r2/make_candidates.gd`.** `--check` was stale. Regenerated through the tool, `--check` now reports "3 synthetic polar candidates verified".
  - **Diff, in each of `steep`, `intermediate` and `retained`:** W2, W3 and W4 added; τ value and source. τ is written as 0.24969956187487055: Godot's JSON round trip, one ulp below the file's literal, and the same double the runtime reads.
  - **Also in the diff:** eight `wing_polar` samples moved by ≤ 7e-16 relative. That is FWU-38 step 2's row-mean rounding, not this promotion: the pre-promotion bytes give the same samples on the current loader.
  - **Not regenerated:** the same folder's `faser-analog.json` (`analog/make_analog.gd`) and `post-stall-v2.json` (`analog/make_v2.gd`). Both `--check` stale. Their regenerated post-peak knots move 0.2–2.2 % (analog) and 7.1–7.5 % (two v2 knots), and the pre-promotion bytes give the same knots on the current tree. The cause is therefore earlier tree work, not attributed here, so their bytes were kept.
- **(c) D11g rate derivatives: not renewed.** The generator on the current file derives, about the ARP at the 15 m/s trim, Cmq −8.08188, CLq 2.35802 and Cnr −0.13598. Stored to four digits: −8.082, **2.358**, −0.136.
  - The pre-promotion bytes give CLq 2.35743 → 2.357, with identical sensitivity rows at fixed α. The promotion moves only the trim point (W3/W4 in the trim), and that crosses CLq's rounding boundary.
  - `apply_rate_derivatives.py --check` reports `CLq.value: 2.357 -> 2.358` plus the three stale source strings. The source strings were already stale through the solver inventory.
  - The qualification may be renewed only when the stored values still match, so it was not renewed. Renewal needs `apply_rate_derivatives.py --report <report> --write` (CLq 2.358, the v4 source strings; an aircraft-data change with a new Stik hash and its own cascade), then the README's baseline/candidate reconstruction before the `QUALIFIED_*` hashes move.
  - **Lead's decision (2026-12-17), open item:** not renewed. A 0.04 % CLq drift does not justify another Stik byte change; it is batched with the next Stik data change.
- **(d) `research/one-engine/stik/prepare.gd` `SOURCE`: not renewed.** It pins the Stik for `stock.inc`, which the C++ one-engine program compiles against `nk_tick.hpp`/`nk_stage.hpp`. Its installation carries no body side force, normal force, P-factor or segmented wake fields. A renewed `SOURCE` would therefore emit a different `stock.inc` that cannot reproduce the promoted reference. The README requires reviewing the changed installation and the native-against-reference comparison (`verify.py`) before updating it. This belongs with the native rebuild.
- **(e) `app/tests/fixtures/publication_fixture_bridge.json`: not run.** The collector refuses a dirty `app/` and requires `--candidate` to equal `HEAD`. It builds two isolated full app copies plus 3 GiB headroom, about 13 GB against 13 GB free here, and pairs a Linux run with the Windows `publication-rebind` queue partition. Its pins were already stale: the P-51 and nine physics/sim scripts. After the commit, run `python3 tools/godot/collect_publication_rebind.py --candidate <HEAD> --godot "$(app/get-godot.sh)" --out tmp/<run>/linux`, run the Windows partition (`tools/godot/README.md`, "Shaft and weather publication evidence"), then `tools/godot/audit_fixture_pack.py`.
- **(f) AI companion profile: requalification, not run.** `tools/companions/rebind.py` covers solver edits with byte-identical tapes only. A data change is a separate profile pin, and the behaviour changed. The [2026-11-08 requalification](../ai-companions/AFC-02-R5/source-requalification-2026-11-08/README.md) shows the route: the reference backend on Godot 4.8-beta2, on Windows, with no native library needed. It runs:
  - the `research/ai-companions/pilot_probe.gd` matrix (six 28,800-tick scenarios and two repeats, 148 checks; 368 s there);
  - the crossing and parallel `encounter_probe.gd` surveys;
  - nine fresh 2,881-row tapes, each with exact replay (`solver_changed=false`);
  - the profile and `qualification.json` promotion (aircraft and solver SHA-256), the 22 consumer-check groups and a production admission.

  Estimate: 45–90 min of Godot. The solver pin was already stale.
- **(g) Remaining old hashes** (`grep -rn` of the first 12 hex under `app`, `research`, `tools`):
  - **History, on purpose:** `STIK_PRIOR` in `fixed_brake_legacy.py`; the trailer `shot-plan-r5/6/7.json` input lists (basic, electric); `research/propulsion/stik-6s/README.md`, the identity table of its dated 32-check evidence (basic, electric, pack).
  - **Native, renewed after the rebuild:** `app/native/kernel/package.json` and `build-receipt.json` (basic, 55AX, FS64V, electric, pack); the FS64V `47c09726…` in `research/native-kernel/fleet.gd:178`, `fleet_campaign.py:112`, `test_fleet.gd:28`, `test_fleet_campaign.py:80` and `test_glow_rejection.gd:38`. Other rows that need a new proof carry no hash: `fleet.gd:21–24` (`STIK_RUNWAY_REFUSAL`, four Stiks × two crosswind presets) and `fleet.gd:173–176`, `fleet_campaign.py:109–111` (`GLOW_REVERSE_CASES`: 61FX tick 873, 55AX tick 801, FS64V tick 805).
  - **Renewed here:** `STIK_CURRENT` (a).
  - **Current, not renewed:** the publication fixture (e), the companion profile (f), and `research/one-engine/stik/prepare.gd` with `stock.inc` (d, native-dependent).
  - **No hits:** the 61FX, both APC-13×6 variants and the old 61FX witness hash.
- **Native (not touched):** the library receipt, the Stik-family rows of `research/native-kernel/fleet.gd` (including `GLOW_REVERSE_CASES` and the `STIK_RUNWAY_REFUSAL` pins) and `fleet_campaign.py`.

## Tests after the renewal (reference, one process at a time, `run_checked` `ok`)

- **0 failed:**
  - Replay and flight: `test_golden` 4, `test_replay_policy` 50, `test_replay_integrity` 153, `test_flight_log` 4,417.
  - Handling and trim: `test_handling` 9, `test_modes` 42, `test_rudder_authority` 34, `test_trim` 14, `test_wind_flight` 54, `test_dynamics` 7.
  - Runway: `test_runway_start` 20, `test_takeoff_roll` 8.
  - Consistency and laws: `test_regime_consistency` 153, `test_lateral_regime_consistency` 114, `test_propeller_wake` 22, `test_body_side_force` 60.
  - All 31 `test_glow*.gd`.
- **Skipped:** `test_glow_audio_state` passes with 0 checks (`GLOW_AUDIO_SKIP`, stale native library).
- **Known reds, not this work:** `test_yaw_damping` (R02 gate, 7.88 %); `test_workshop_starts` 1 of 530, now the `mega-stick` runway start.
- **Not run:** `test_fixed_gear_brake_input`. The gate runs it only after its comparison passes.

## Card baselines

`docs/research/flight-test/FT-01`, `FT-03`, `FT-04` and `FT-05` (cards v2–v5) each keep `profile.json` for the basic Stik, the 55AX, the 61FX and the FS64V. No test or script consumes them; `research/flight-test/compare.py` reads them only by hand. They stay dated pre-promotion baselines. A new fleet card is a separate, later step.

## Other failures seen in the batch, not caused by this change

195 tests ran one at a time: 162 passed on the first pass, and the repairs above cleared nine more. The remaining failures come from other work in the tree:
- **The new `mega-stick` catalog entry (no economy dossier, wheel profile, kit or energy class):** `test_economy_catalog`, `test_cost_profiles`, `test_crash_cost_*`, `test_economy_cr39`, `test_crash_energy`, `test_aircraft_catalog`, `test_fuel_system_contract`, `test_flight_statistics_detector`, `test_skin_fleet`, `test_phoenix_flight_calibrations`, `test_trim_throttle`, `test_trace_metadata` (2 checks).
- **The prepared-model hash after FWU-38 step 2:** `test_aircraft_ground_battery` (synthetic electric donor, untouched).
- **Other airplanes' ongoing work:** `test_half_power_start` (F4U); `test_spatial_powered_stage` (Big Gasser, as before); stale P-51 and F4U Cnβ exceptions in `test_lateral_regime_consistency`.
- **Not resolved here:** `test_workshop_lighting_drafts` (UI), and `test_fixed_gear_brake_input` (needs the gate runner).
- **`test_yaw_damping`:** its open R02 gate is unchanged at 7.879 %.
