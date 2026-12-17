# FWU: tail wake in wind on the runway start (2026-12-17)

Repairs the `test_wind_flight` failures that stopped the [Stik family promotion](FWU-stik-family-promotion.md). The cause is shared code, not the Stik data. Measured on the reference backend; native follows after the library rebuild.

## Two different quantities

1. **The wake's downwash source at the runway start (physics).** At the same windy runway state (Stik, 1.5 m/s from 090°, idle 2,800 rpm):
   - The session passes its held downwash lag to `Dynamics.loads_from_air`. The lag is `FlightSession._wing_cl`, which is `Aero.wing_wake_velocity` with ground effect: −0.0747233 m/s.
   - The runway solver passes `downwash_cl = NAN` with the ground. `Aero.loads` then resolves the tail's source with ground effect. `Slipstream.stage_loads` resolves its own source without ground: −0.0673700 m/s.
   - The wake therefore differs by ΔFz 2.5e-4 N and ΔMy 1.83e-4 N·m. With 2.88 kg and Iyy 0.369 kg·m², that is the reported residual: 8.7e-5 m/s² and 5.0e-4 rad/s². The session holds the lag, so the airplane creeps 1.44 µm in 10 s.
   - In calm air at rest the wing lift-velocity is 0 with or without ground, so the runway balance closed.
2. **The test's reference call (contract).** The same-state check passed all of `sim.continuous` as `transported_dv`. On the Stik that block holds three wheel rim speeds, not wake state: the Stik's wake has no transport. The reference therefore read a 0 m/s wake on each piece. `dynamics.gd` defines `transported_dv` as one wash speed per piece; the session passes `continuous.slice(0, _rotor_index())`. The test was wrong. A test-side probe of the old call shows wake [2.4e-5, …] N against the true [−0.0141, −0.0062, 0.0373, …].

## Rule

One evaluation has one downwash source for the tail law and the wake. When `downwash_cl` is NAN and a ground is given (only the runway start does this), the wake uses the same ground-aware instantaneous wing lift-velocity as `Aero.loads`. The session's lag starts at that value and relaxes to it. The wake strength itself was already consistent: thrust from the air-relative hub inflow, drift with the free stream, and the tail sees wind plus wake on both paths.

## Scope across routes (1.5 m/s from 090°, reference)

| Airplane (route) | Idle rpm at start | Wake ΔF quasi-static vs held lag | Affected |
| --- | --- | --- | --- |
| Basic Stik (prescribed) | 2,800 | 2.5e-4 N | yes |
| P-51D (coupled gas shaft) | 1,400 | 0.0318 N | yes |
| F4U (coupled gas shaft) | 900 | 0.0290 N | yes |
| Big Gasser (coupled gas shaft) | 1,500 | 0.0255 N | yes |
| 61FX, 55AX Stik; Extra 300S (glow) | 0 (engine not started) | 0 | no |
| Turbo Lumber, Extra 300 EP (electric) | 0; Turbo Lumber has no wake | 0 | no |

In flight, every route passes the held lag: no session tick took the faulty branch.

## Change

- `app/physics/dynamics.gd` (mirrored source, `REFERENCE_SOURCES`): new `_wake_downwash()`, called before `Slipstream.stage_loads`. It applies only when the lag is NAN, the ground is finite and the tail has `free_slope`; otherwise it returns the argument. The `loads()` contract comment states the rule.
- `research/native-kernel/src/nk_stage.hpp` `stage_evaluate`: the same guard, using `ge_factors` and `wing_lift_coefficient_with(…, true)` before `wake_loads`. The native stage passes NAN only for a model without a lag.
- `app/tests/test_wind_flight.gd`:
  - The reference passes the wash block only, with a comment.
  - New regression check on the P-51: at its windy runway state, the quasi-static loads equal the held-lag loads byte for byte. Before the repair they differed by 0.0318 N.

## Evidence

- **Calm air, byte identity.** Old and new code on the same data hashes (`sha256` of every aircraft file and of `app/physics`, recorded before and after). Basic Stik, 61FX, 55AX, Extra 300S, P-51D, Turbo Lumber, F4U, Extra 300 EP and Big Gasser were compared:
  - Airborne: reset state, 240 ticks, final state and loads.
  - Runway: solved state, loads, `Dynamics.loads(NAN, ground)` and the state after 2,400 ticks.
  - All are identical in calm air, also airborne in wind, and for the 3 m/s from 200° case.
- **Wind, only the runway rows of the four affected airplanes changed:**
  - Stik residual 8.7e-5 m/s², 5.0e-4 rad/s² → 1.9e-12 m/s², 3.8e-12 rad/s²; hold drift 1.44 µm → 0.
  - Big Gasser linear residual 1.5e-3 → 6.7e-13 m/s².
  - P-51, F4U and Big Gasser keep an angular residual (5.8e-3, 2.4e-2 and 1.2e-3 rad/s²). It is not the wake: see open items.
- **Discrimination.** A scratch session whose wake thrust uses ground speed fails the corrected same-state check (1.8e-3 N). The old `dynamics.gd`, loaded from a scratch copy, fails the P-51 rule by 0.0318 N.
- **Tests (reference, one at a time, `run_checked` `ok`):**
  - `test_wind_flight` 54/0, `test_runway_start` 18/0, `test_propeller_wake` 22/0, `test_slipstream_scalar` 80,001/0, `test_slipstream_downwash` 15/0, `test_wash_profile` 20/0, `test_takeoff_roll` 8/0, `test_trim` 14/0, `test_handling` 9/0, `test_modes` 42/0, `test_rudder_authority` 34/0.
  - `test_glow_stage_reuse` 2,005/0, `test_glow_installation` 370/0, `test_spatial_wind_aerodynamics` 231/0, `test_spatial_aero_continuation` 91/0, `test_tailless_spatial_wind` 121/0, `test_extra_runway` 18/0, `test_timber_handling` 36/0, `test_flight_log` 4,417/0.
  - All other wind-and-wash tests passed except two: `test_dynamics` 3 of 7 (the promotion's; repaired below, now 7/0) and `test_spatial_powered_stage` 2 of 417 (Big Gasser, known).
  - `test_aircraft_ground_battery` 384/0.
  - `test_workshop_starts` 1 of 486 (below).
  - Native skips: `test_native_endpoint_wash` (NK8C_SKIP) and `test_native_pre_step` (NK5G_SKIP, stale receipt).

## `test_dynamics` repair (follow-up)

- Its manual composition now adds the wake through `Slipstream.loads` (the public entry; quasi-static, out of ground effect):
  - the load and derivative checks, at a windy flight state;
  - the no-rotor mode function behind the gyroscopic check, with the same held lag.
- The Jacobian difference then isolates the rotor term again: 0.40742445619443235 against J⁻¹(0,0,h)z 0.40742445619443224. Tolerances are unchanged; 7/0.
- **Scratch mutations** (copies of `dynamics.gd`, `flight_modes.gd` and the test):
  - Wake dropped from `Dynamics`: the load, derivative and gyroscopic checks fail (ΔA 0.40690).
  - Rotor momentum dropped: the gyroscopic check fails (ΔA 0).
  - The derivative check does not see a dropped rotor, because its expected h also comes from `Dynamics.rotor_momentum`.

## Open items

- **Native:** rebuild, then the wake oracle (`research/native-kernel/wake_oracle.gd`), the fleet parity and the two skipped tests.
- **Coupled gas shafts in wind:** the runway start solves at `steady_rpm(0, 0)`. With 1.48 m/s axial inflow the shaft accelerates: P-51 −10.6 rpm/s (0.022 N·m reaction), Big Gasser +2.5 rpm/s. A fix needs the idle rpm as a solver unknown.
- **Workshop 10 % Stik (`test_workshop_starts`):** not a wake inconsistency.
  - The wake is constant in pose at rest.
  - Without the 0.1° heading limit the idle stage converges quadratically, at a heading shift of 0.1007°; without the wake it is 0.0986°. The wake's longitudinal load tips the 27 g model 10.85° → 11.04°.
  - At that shift the absolute 1e-11 tolerance also stalls at 2.8e-11 rad/s² (roundoff).
- **Stik-family `crosswind` start:** still refused, also by the electric Stik (no wake, rpm 0). Every idle-stage trial, down to ⅛ of the clipped step, exceeds the 0.1° heading or 10 mm placement limit.
- Both refusals were followed up in the [idle-stage record](FWU-runway-idle-stage.md), which fixed the caps.
