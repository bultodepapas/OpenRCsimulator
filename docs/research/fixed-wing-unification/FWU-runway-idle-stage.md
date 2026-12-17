# Runway start, idle stage: diagnosis and the capacity-cap retry (2026-12-17)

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

## Remaining design (ground plan owner)

- **Friction-sharing fallback:** choose the contact forces that use the least of each wheel's capacity, then latch each anchor at contact + F/k. Its own run only after today's refusal. This starts the Stik crosswind cases.
- **Session creep of very small Workshop models** (10 % Stik, 27 g): it happens with old and new caps alike; see the 72 mm drift above.
- **Fixed anchor-spring frequency:** a scale-independent flex is a numerical choice, not tyre data.
- **Gas-shaft idle RPM in wind:** filed separately ([wake repair](FWU-wake-in-wind-repair.md)).
- **Native:** the fixed-wing start solver is GDScript only, so nothing to follow up. Pinned refusal rows for `crosswind` and `spatial-crosswind-v1` in `research/native-kernel/fleet.gd` need re-checking: the Stik family's spatial-crosswind starts now start, except the basic Stik's.
