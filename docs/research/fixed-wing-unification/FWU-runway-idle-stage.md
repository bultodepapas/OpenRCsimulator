# Runway start, idle stage: diagnosis, the capacity-cap retry (2026-12-17) and friction sharing (2026-12-18)

This record covers the long-standing refusal `idle support pose unresolved: bounded line search found no feasible descent step`. Sources:
- [ground plan, "Found defect"](../../plans/advanced-ground-flight-physics.md);
- [61FX witness, crosswind](FWU-stik-61fx-witness.md#crosswind-runway-start-reference-backend-reset-probe-built-as-in-fleetgd);
- [R04 sweep](../physics-audit-2026-10-14/remediation/R04/README.md), which already called the 2 m/s case a "placement-boundary numerical nonconvergence".

All results are reference backend, on the tree after the [wake repair](FWU-wake-in-wind-repair.md).

## Diagnosis

- **Engine-off stage:** solves only down, roll and pitch, with free anchors. No contact carries tangential load, and none is needed.
- **Idle stage:** solves all six equations with the anchors latched at the engine-off contact points. Static friction is present as the stuck anchors' springs: −k·(contact − anchor), clamped at the fore-aft hold (breakaway × rolling resistance × N) and at μN.
  - k = m·ω²·share with ω = 19.2 rad/s, a numerical constant (`aircraft_data.gd`, "not tyre data").
  - "Zero lateral request" in the witness record is the report at x = 0, where the springs are unstretched.
- **Running session:** an over-loaded contact releases and re-latches below `STICK_SPEED` (`Ground.anchor_step`). The idle stage instead requires every anchor to stay at its engine-off point.
- **Two refusals:**
  1. **The fore-aft hold binds.** With caps opened in a scratch copy, a main wheel's fore-aft request still reaches its free-rolling hold of about 1 N (requested / available, N):
     - basic Stik crosswind 1.249/1.280;
     - spatial crosswind 1.082/1.082;
     - 2 m/s from 000° 1.087/1.087;
     - 61FX 0.943/0.949;
     - electric Stik 0.951/0.956.

     Side friction is barely used: 0.9–1.3 N against μN 4.9–7.5 N. The yaw moment goes into the mains' fore-aft springs (arm 0.18 m) before the nose's side spring (arm 0.35 m) takes it. By hand (not run) a sharing inside every limit exists; reaching it needs slipped or preloaded anchors.
  2. **The placement caps bound spring flex.** The 0.1° and 10 mm caps bound the numerical springs' flex, F/k = (F/m)/(ω²·share). At a fixed fraction of the weight that flex has the same length at any scale, while the lever arms scale with the model.

## Implemented: capacity-cap retry (`app/physics/ground_start.gd`)

- **When:** only after the unchanged idle solve refuses (and no environment or air-sample error), retry the idle stage once from x = 0 with the shared evaluation budget.
- **Caps:** each raised to max(authored cap, capacity bound). On refusal the first result is returned unchanged; the message is pinned in `research/native-kernel/fleet.gd` and `fleet_campaign.py`. `diagnostics.capacity_fallback` records the bounds, the caps and the outcome.
- **Bound (`_capacity_bounds`):** flex_i = μN_i / k_i, from the friction circle at the engine-off pose. A small planar rigid motion moves contact i by u_i = d + θ ẑ × r_i, with r_i its horizontal body position about the CG. Requiring |u_i| ≤ flex_i gives:
  - |θ| ≤ min over pairs (flex_i + flex_j) / |r_i − r_j|;
  - |d| ≤ min_i (flex_i + θ_max·|r_i|).

  This is an outer bound, so it never refuses a pose whose springs are all inside capacity. Forces stay limited by the existing hold and friction checks. Anchors, unknowns, tolerances and the engine-off stage are unchanged.
- **Tolerance left absolute (1e-11).** A residual-scaled tolerance (1e-12 of g and g/L, L = the gear length scale) admitted the 10 % Workshop Stik. That start creeps 72 mm and turns 1.7° in 10 s, with its anchors changing on 1,441 of 2,400 ticks. Its pre-wake start, admitted by the old caps, crept the same: 72 mm and −5.1°. The absolute tolerance keeps that class refused.

## Evidence

- **Bit-identity.** Sweep: 14 catalog airplanes × `calm`, `steady`, `crosswind`, `spatial-crosswind-v1`; the stock Stik at 2 m/s from 000°; and 23 Workshop runway variants (every catalog airplane, plus the Stik at 0.1–5×).
  - All 53 starts that succeeded before return identical state, aux and continuous bytes (max difference 0).
  - Data hashes were equal before and after, except `mega_stick.json`: another team is still adding it, and it is refused in every case.
- **Newly admitted (12).** Each stays parked 10 s at idle: drift ≤ 8.2e-8 m, heading change ≤ 2.1e-7°, no anchor change. Offsets are from the requested placement:

| Start | Offset | Heading | Largest use (fore-aft hold / friction circle) |
| --- | --- | --- | --- |
| 61FX, 55AX, FS64V, electric Stik · `spatial-crosswind-v1` | 0.87–0.98 mm | −0.129° to −0.149° | 15 % / 4 % |
| Extra 300 EP · `crosswind` | 5.56 mm | −0.632° | 51 % / 66 % (tail) |
| Big Gasser · `crosswind` | 3.61 mm | −0.109° | 85 % / 42 % |
| Twin Porter · `crosswind` | 3.80 mm | −0.227° | 27 % / 37 % |
| Turbo Lumber · `crosswind` | 12.89 mm | −0.107° | 50 % / 51 % |
| Workshop Stik 1.5×, 2×, 2.25×, 5× | 10.2–22.7 mm | ≤ 0.010° | 93 % / 18 % |

- **Still refused:**
  - basic, 61FX, 55AX, FS64V and electric Stik in `crosswind` (fore-aft hold);
  - basic Stik in `spatial-crosswind-v1`, and at 2 m/s from 000°;
  - P-51 in `crosswind`;
  - Workshop Stik at 0.1, 0.2 and 0.35×: the retry's line search, and for 0.1× the absolute tolerance.
- **Tests:**
  - `test_runway_start` 20/0. Two new checks: a 1.5× Workshop Stik starts through the retry (10.195 mm offset, inside a 35.159 mm cap), and the basic Stik crosswind start stays refused after the retry.
  - `test_workshop_starts` 530 checks, 1 failed (`mega-stick`, the other team's). Its expectations now admit every scale ≥ 0.5× and check offsets against the solver's caps.
  - **Lead decision 2026-12-17:** the new expectation stays. Before, the test expected a runway start at 0.1× and at 0.5–1.25× only; now every scale from 0.5× up starts and stays parked. The one start lost, the 10 % Stik, crept 72 mm in 10 s even when it was admitted.
  - 67 further tests that start an airplane or use the start solver, one at a time. 63 pass, among them:
    - `test_wind_flight` 54/0, `test_takeoff_roll` 8/0, `test_extra_runway` 18/0, `test_p51_ground` 14/0;
    - `test_intended_hull_support` 174/0 and `_session` 53/0, `test_flight_log` 4,417/0, `test_runway_transaction` 32/0;
    - all 12 `test_aircraft_ground*` and every `test_workshop*`.
  - Reds not caused by the retry:
    - `test_runway_fleet` 2 and `test_phoenix_flight_calibrations` 5: `mega-stick` only.
    - `test_ground_start_integrity` 1 of 286 ("zero density remains a valid engine-off-load limit") and `test_spatial_wind_start` 2 of 15 (pinned result hashes). Both fail identically with HEAD `ground_start.gd` and HEAD `dynamics.gd`, so the Stik promotion's data causes them.
  - `test_native_ground_guard` ran 0 checks (stale native library).

## Friction-sharing fallback (2026-12-18)

Implemented in `app/physics/ground_start.gd` (`_sharing_fallback`); remaining design is [below](#remaining-design-ground-plan-owner). It runs only after the idle solve **and** the capacity retry have refused, with no environment or air-sample error. A refused fallback restores the engine-off anchors and returns the first refusal; its message is byte-identical.

**Problem solved.** At the current idle pose, find the tangential contact forces F_i = (a_i along the wheel heading, b_i across it) that balance the planar load: horizontal force and yaw moment about the body origin of every other load, normal forces included (free anchors give zero tangential force at rest). Three equations: A·F = c. Contact i's capacity fraction is φ_i = max(|a_i|/H_i, |F_i|/R_i), with H_i = breakaway × C_rr × N_i (fore-aft hold) and R_i = μN_i (friction circle), from `_contact_feasibility`.
1. **Value:** t = min over F of max_i φ_i, approximated by minimising Σ (a_i/H_i)^p + (|F_i|/R_i)^p through p = 2 (closed form), 4, …, 128. At p = 128, t is within (2n)^(1/128) of the exact min-max: 1.4 % for three contacts, 1.6 % for four. Against an exact LP (scipy HiGHS, 720-gon inner and outer circles) the solver's t was 0.0–0.2 % high in every case below.
2. **Choice:** among all F with every φ_i ≤ 1.01·t, the one with the least Σ (a_i/H_i)² + (|F_i|/R_i)², by a log barrier (μ = 1e-1 … 1e-8). This sum is strictly convex and the set convex and nonempty, so the choice is unique and does not depend on contact order. Without this stage, min-max solutions spend spare friction-circle capacity on opposed side forces. On the light-tail Mega Sticks those were ±19–23 N on the two mains, used to gain 1e-4 of the largest fraction.
- **Method and determinism:** fixed-count Newton (60 steps per stage) in an orthonormal null space of A, built by projecting the unit vectors in contact order. Armijo backtracking, float64 only, no randomness and no dictionary order. It refuses a rank-deficient A or a contact with no hold or no friction capacity. Every contact must be a loaded, stuck support; the engine-off stage already requires that. Three- and four-contact layouts use the same code. A contact with zero normal load has zero capacity and is refused, never divided by.
- **Latching:** each anchor is seated so that its spring carries F_i at the shared pose. The anchor sits at contact + (heading, side)⁻¹·F_i/k_i, in north/east, the same two floats per contact the anchor block already stores. The idle solve is then re-run from that state with the original tolerance and the original 10 mm / 0.1° caps. If that refuses, it runs once more with the capacity-derived caps that `_capacity_retry` uses.
- **Passes (at most 5):** each pass shares at the current attitude and height, at the requested placement (horizontal offset reset to 0). A pass whose solve stops continues from its last iterate. A converged pass is confirmed by one more pass from its solved attitude, so the final sharing uses the solved normal loads. The thrust and wind change the tail and leeward loads between the engine-off and idle poses.
- **Admission margin 10 %:** every contact's elastic request at the solved pose must be at or below 0.9 of its capacity. The session's breakaway rule (`Ground.anchor_step`, `GroundWheels.anchor_step`) releases a stuck wheel as soon as its elastic force exceeds its hold or circle, with no hysteresis. In 10 s at idle the largest fraction moved by at most 9e-5 in every hold run below. Starts the normal solve admits already use up to 0.93 (P-51 `steady`) and 0.88 (Stik `calm`) and hold. The margin covers the difference between the planned and the solved forces (up to 0.01 above the min-max) and the gas engines' idle-RPM settle in wind (see below). It is a design margin, not a measured tyre quantity.
- **Length floor:** the fallback is not run when the gear is below the solver's 0.1 m length floor. The only such model, the 10 % Workshop Stik, creeps in the session from any start. With the old caps it crept 72 mm; with a fallback start before this rule, 51 mm and 0.62° in 10 s, its anchors changing on 1,515 of 2,400 ticks.
- **Diagnostics:** `diagnostics.friction_sharing_fallback` holds `accepted`, `margin`, `reason`, `binds` (contacts within 0.1 % of the largest fraction and which limit binds), `largest_fraction`, per-contact `contacts` (forces, normal load, hold and circle fractions), `pinned_sharing` (the fractions the engine-off anchors' stiffness alone would impose), `passes_used` and each pass's problem, sharing and solve. Existing keys are unchanged.
- **State contract:** re-seated anchors are the same `[north, east, stuck]` per contact that the session already stores in `aux` and checkpoints. No new stored quantity.
- **Native:** `app/physics/ground_start.gd` is not a mirrored source; `research/native-kernel/build.py` `REFERENCE_SOURCES` lists only `app/physics/rotorcraft/ground_start.gd`. The installed native library is unaffected.

### Feasibility of every refused case

"Pinned" is the largest fraction the engine-off anchors' stiffness sharing would need, at the engine-off normal loads. "Exact" is the LP min-max at the fallback's final pass. "Solved" is the largest fraction at the admitted pose, followed by what binds there. Reference backend, default field.

| Case | Pinned | Exact | Outcome, solved, binds |
| --- | --- | --- | --- |
| Stik `crosswind` | 1.62 | 0.734 | starts, 0.742, main_right and nose fore-aft hold |
| Stik `spatial-crosswind-v1` | 0.88 | 0.740 | starts, 0.748, nose fore-aft hold |
| Stik 2 m/s from 000° | 0.89 | 0.740 | starts, 0.748, nose fore-aft hold |
| 61FX / 55AX / FS64V `crosswind` | 0.89 / 0.98 / 1.02 | 0.285 / 0.315 / 0.318 | start, 0.289 / 0.320 / 0.323, main_left friction circle |
| Electric Stik `crosswind`, pack and ideal | 0.99 | 0.328 | starts, 0.333, main_left fore-aft hold |
| P-51 `crosswind` | 1.24 | 0.870 | starts, 0.880, main_right fore-aft hold |
| Synthetic light-tail Mega Stick, `calm` | 0.86 | 0.858 | starts, 0.868, mains fore-aft hold |
| Light-tail fixture at ¼ rolling resistance | 3.44 | 3.355 | refused: infeasible, needs 3.36 times the holds; mains fore-aft hold |
| Mega Stick low wing: calm, steady, crosswind, spatial | 0.84–1.03 | 0.836–0.865 | start, 0.845–0.875, mains fore-aft hold |
| Mega Stick forward sweep: calm, crosswind, spatial | 0.87–1.15 | 0.878–0.882 | start, 0.888–0.891, mains fore-aft hold |
| Mega Stick forward sweep `steady` | 0.90 | 0.908 | refused: 0.918 over the 0.9 margin, mains fore-aft hold |
| Mega Stick biplane: calm, steady, crosswind, spatial | 0.74–0.97 | 0.743–0.782 | start, 0.751–0.791, mains fore-aft hold |
| Workshop Stik 0.35× | 0.76 | 0.730 | starts, 0.741, main_left fore-aft hold |
| Workshop Stik 0.1× | — | — | refused: below the length floor |

The record's hand judgement holds: the basic Stik in crosswind has a feasible sharing. Its pinned springs put 1.62 of capacity on the leeward main; shared, every wheel uses about 0.74. No Stik-family or P-51 refusal is infeasible. The two cases still refused are the forward-sweep variant in `steady`, which is feasible but over the margin, and the 10 % Stik.

**The other team's variants.** Their files are in the working tree, untracked; the sweep's catalog lists them. They refuse today exactly as reported: the tail at its hold, for example low wing −0.999 of hold at N 7.3 N. The low-wing, forward-sweep and biplane files as of 04:10 UTC start through the fallback in every weather except forward sweep `steady`. They should still re-run their final files on this commit.

**Synthetic fixture.** The stock `mega_stick.json` with both main contacts moved 100 mm aft (x_aft −0.0412 → +0.0588 m) brings the CG nearer the main axle. Weight 90.67 N; engine-off loads 41.29 / 41.27 / 8.12 N, so the tail carries 8.95 % of weight. Without the fallback, the final idle contacts are requested against held, in N:

| Contact | N | Fore-aft request / hold | Side request / μN |
| --- | --- | --- | --- |
| main_left | 42.52 | −3.927 / 5.315 | 0.057 / 27.21 |
| main_right | 41.04 | −4.012 / 5.130 | 0.056 / 26.27 |
| tail | 5.61 | −0.786 / 0.791 | −0.061 / 3.59 |

Totals: 8.73 N against 11.24 N. This is the same class as the three variants. With the fallback the shared start uses 0.868 on the mains and 0.79 at the tail. The fixture lives only in `test_runway_start` (written to `user://`), never in the tree.

### Bit-identity sweep

Sweep: 121 runway starts through the session, the fleet's setup on the reference backend.
- 18 runway-capable catalog airplanes, the other team's five Mega Stick variants included, × their battery modes × `calm`, `steady`, `crosswind`, `spatial-crosswind-v1`;
- the stock Stik at 2 m/s from 000°;
- 30 Workshop variants: every catalog airplane, plus the Stik at 0.1–5×.

Results:
- **89 identical.** Of the 95 starts that succeeded before, 89 return identical state, aux, continuous and anchor bytes (maximum difference 0).
- **6 checked by solver output.** The other 6 are the untracked Mega Stick aft-sweep and glider in `steady`, `crosswind` and `spatial-crosswind-v1`. The other team regenerated those files at 04:10 UTC, between the before and after sweeps. On the same files the old and new solvers return identical state, anchor and rest-state bytes for all 8 of their weathers.
- **Data hashes** were equal across the final sweeps.
- **No previously successful start was lost.**

### Newly admitted starts and the 10 s hold

24 sweep starts are newly admitted, plus the light-tail fixture. Each ran 10 s at idle in the session (reference backend):
- no anchor changed;
- no fault;
- largest fraction at most 9e-5 above its start value.

| Start | Offset | Drift in 10 s | Heading change | Largest fraction |
| --- | --- | --- | --- | --- |
| Stik family (Stik ×3 weathers, 61FX, 55AX, FS64V, electric ×2), Workshop Stik 0.35× | 0.006–0.09 mm | 0 (below position resolution) | < 1e-12° | 0.29–0.75 |
| Mega Stick variants (11 catalog, 3 Workshop), light-tail fixture | ≤ 0.03 mm | 3.3e-8 – 4.4e-8 m | ≤ 5.9e-7° | 0.75–0.89 |
| P-51 `crosswind` | 0.009 mm | 3.7e-7 m | 2.3e-7° | 0.880 |

The P-51's drift is its own baseline: its normally admitted `calm` and `steady` starts drift 3.67e-7 m in the same 10 s, at fractions 0.915 and 0.929. It is the gas engine's idle RPM settling (zero-inflow RPM; see the remaining design below), not creep. Big Gasser `crosswind` (normal start) drifts 1.2e-8 m.

### Fleet rows whose outcome changes

The rows are in `research/native-kernel/fleet.gd`, which was not edited here; renew them from paired runs. Each changes from refused to started, for both soft-hull settings; the start solver does not read the hull setting.
- `STIK_RUNWAY_REFUSAL_CASES`:
  - `crosswind`: `jensen-das-ugly-stik-60` ideal, `stik-glow-61fx-2t` ideal, `stik-glow-55ax-2t` ideal, `stik-glow-fs64v-4t` ideal, `stik-electric-6s` pack and ideal;
  - `spatial-crosswind-v1`: `jensen-das-ugly-stik-60` ideal.
- `RUNWAY_START_BOUNDARIES`: `p51d-mustang-120` `crosswind` ideal.

No pinned refusal remains in either table. `fleet_campaign.py` pins the same message string, which is unchanged for refusals.

### Tests (reference backend, this tree)

One Godot process at a time, through `tools/godot/run_checked.py`; the verdict is the report's `ok`. "Before" means HEAD's `ground_start.gd` on the same tree.
- **`test_runway_start` 29/0** (20 before). New checks:
  - the light-tail fixture: tail 8.95 % of weight, both refusals, fallback start, largest 0.868, offset 0.08 µm, 10 s parked (4.3e-8 m);
  - the ¼-rolling-resistance fixture refused with the unchanged message, binds "main_left / main_right fore-aft hold 3.393";
  - the Stik crosswind start: both refusals, fallback start, 0.742, offset 0.011 mm, 10 s parked with no motion.
  The 1.5× Workshop Stik still starts through the capacity retry (10.195 mm inside 35.159 mm), without the fallback.
- **`test_workshop_starts` 660/0.** Expectation updated: every Stik scale from 0.35× starts. Placement bounds now also accept the fallback's last-pass caps. Run before with the new expectations, 628 checks and 4 failed: the 35 % Stik, and the other team's three variants, which refuse.
- **`test_spatial_wind_start` 15/0** and **`test_ground_start_integrity` 286/0**, before and after. The pinned start-result hashes did not move.
- **`test_runway_fleet`:** before 256 checks, 4 failed (low wing, forward sweep ×2, biplane refusing); after 276/0.
- **`test_phoenix_flight_calibrations`:** before 9 failed (low wing, forward sweep and biplane refusing on the three turf fields); after 5 failed.
  - Forward sweep on `fronas-field` still refuses.
  - Aft-sweep and biplane on the paved `airfield` and `carrier` strips now start. The other team's restriction list in that test (uncommitted, MGS-16) pins those pairs as refused. The test itself asks for "a fresh qualification decision".
  - 10 s holds of those starts: aft-sweep 0.886 / 0.884 and biplane 0.849 / 0.845 of capacity on `airfield` / `carrier`. The variants newly started on the turf fields use 0.75–0.89. Every hold has no anchor change and drifts 2.9e-8 to 4.9e-8 m. The stock Mega Stick stays refused on `airfield`.
- **Unchanged:**
  - `test_wind_flight` 54/0, `test_takeoff_roll` 8/0, `test_extra_runway` 18/0, `test_p51_ground` 14/0;
  - `test_avanti_ground_effect` 23/0, `test_avanti_smoke` 29/0, `test_timber_handling` 36/0;
  - `test_intended_hull_support` 174/0 and `_session` 53/0;
  - `test_glow_session` 152/0, `test_flight_log` 4,417/0, `test_rc_track_crossing` 96/0, `test_half_power_start` 134/0, `test_hand_launch` 156/0;
  - all 12 `test_aircraft_ground*`: 84, 384, 125, 146, 196, 314, 123, 162, 145, 167, 86 and 130 checks, 0 failed;
  - `test_golden` 4 flights, 0 failed.
- **Independent expectation** ([numerical checks](../../tools/physics.md#numerical-change-checks)): the exact LP min-max (scipy) is computed from the solver's printed problem, not from its formula. The session's own 10 s hold checks the static state. No law, integrator or event policy changed, so refinement does not apply.

## Remaining design (ground plan owner)

- **Session creep of very small Workshop models** (10 % Stik, 27 g): the model creeps from any start. With the old caps it crept 72 mm, and with a shared start 51 mm. The friction-sharing fallback skips gear below the 0.1 m length floor. The cause is in the session at that scale, perhaps the wheel and rim coupling; it is not isolated.
- **Fixed anchor-spring frequency:** k = m·ω²·share with ω = 19.2 rad/s gives a scale-independent flex, F/k. That is a numerical choice, not tyre data. The capacity caps and the fallback both work around it.
- **Gas-shaft idle RPM in wind:** the solver idles gas shafts at the zero-inflow RPM. In wind the shaft then accelerates after the start, and the springs flex to the new thrust: the P-51's 3.7e-7 m in 10 s, in `calm` and `steady` too. It remains a start-solver unknown ([wake repair](FWU-wake-in-wind-repair.md)).
- **Held or braked start:** an airplane whose idle pull exceeds its total hold cannot be parked by friction; the ¼-rolling-resistance fixture needs 3.36 times its holds. It needs a held start (a helper or chocks) or brakes, not a solver change.
- **Sharing margin:** 0.9 is conservative against the 9e-5 drift seen in 10 s. The forward-sweep variant in `steady` (0.918) is the only feasible case it refuses.
- **Native:** the fixed-wing start solver is GDScript only, so nothing to follow up. The refusal rows it changed are listed under [fleet rows whose outcome changes](#fleet-rows-whose-outcome-changes).
