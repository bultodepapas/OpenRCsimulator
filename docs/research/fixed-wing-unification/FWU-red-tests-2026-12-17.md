# Two red tests after the 2026-12-17 physics campaign

Diagnosis of `test_aircraft_ground_battery` (4 of 384) and `test_half_power_start` (1 of 98 on this tree; the brief said 104). Labels: **C** computed here by scratch runs (single scripts and a symlink project outside the tree), **F** read from a file. Nothing under `app/physics`, `app/sim`, data or generators was edited.

## Case 1: fixed-voltage identities (intentional change, re-pinned)

The fixture is `synthetic_stik_electric_4s.json` (loaded in `_electric_fixture`); its bytes equal `HEAD` (**F**, `git diff HEAD --stat` empty). The P-51 loaded first by the base test only donates the authoring profile.

| Loader under the scratch copy of the test chain | (i) candidate = reference bytes | (ii) pins | Checks |
| --- | --- | --- | --- |
| Current tree (FWU-38 step 2 on) | holds, all four | all four differ | 384, 4 failed (reproduces the red) |
| Current loader, only `envelope.induced_map = e_map` (step 2 undone) | holds | all four equal the old pins | 384, 0 failed |
| `HEAD` loader (everything uncommitted undone) | holds | all four equal the old pins | 201, 1 failed: a later pack file hits an unrelated check on the old loader |

So half (i) never failed; half (ii) moved, and step 2 alone moves it (**C**).

Structural diff, current against step 2 undone (`Variant` walk):
- Prepared installation: 37 of 831 leaves differ. 36 are `model.envelope.induced_map` (largest relative change 0.75, in the tip columns; row sums identical), one is the model `identity` hash. No other key of the model or the installation differs.
- Evaluations (3 rpm points): 45 to 47 of 562 leaves differ. `ground`, `source`, `rows` and `propulsion_loads_o` are byte-identical. `external_loads_o` moves in the wing aero terms only, shown for point 0: roll moment −0.1593 → −0.1424 (−10.6 %, the antisymmetric response the step cuts), Fx 2.3 %, Fz 2.7 %, My 0.4 %, Mz 0.1 %, Fy none. The rest are those loads' derivatives and the rotor and wash terms they feed (largest relative change 0.80, on wash derivatives of 4e-5).
- The test's rolling body rate and lateral wind are what make the antisymmetric map visible; this is the change the step-2 record predicts.

Re-pinned in `app/tests/test_aircraft_ground_battery.gd` (half (i) untouched, comment names the cause):

| Constant | Old | New |
| --- | --- | --- |
| `FIXED_PREPARED_HEX_SHA256` | 55c9bc8e…8b76 | 8254413d…be4b |
| `FIXED_RESULTS_HEX_SHA256[0]` | ea0e39db…66ab | 014d3d1b…adc3f |
| `FIXED_RESULTS_HEX_SHA256[1]` | 93b792e6…ddd6 | 6bbed332…1411 |
| `FIXED_RESULTS_HEX_SHA256[2]` | 988e1e14…accc | 1136f647…a5a1 |

Real runs after the edit (**C**, `--script res://tests/...`, report `ok`): battery 384/0, electric 196/0, accuracy 84/0, damage 125/0, dynamics 146/0, impulse 314/0, profile 123/0, source 162/0, stage 145/0, step 167/0, traction 86/0, unloaded 130/0.

## Case 2: F4U holds height 1.636 m (start-trim defect with the new aileron differential)

The start is the six-axis level trim at 50 % throttle (`cruise_trim.gd`, `trim.gd`). It leaves roll rate, pitch and yaw accelerations at zero in its own evaluator; the session then flies pilot-side trims through `ControlSurfaces._aileron`.

Ten hands-off seconds at 300 m, one Godot process per row (**C**). Climb is positive.

| F4U data | Loader | Height | Bank | Heading | Speed |
| --- | --- | --- | --- | --- | --- |
| V0 `HEAD` (0f723eb8) | step 2 on / off | +0.094 m | +0.01° | +0.01° | −0.011 m/s |
| V1 first landing (eeddcb47) | on / off | +1.448 m | −3.54° | −2.88° | −0.154 m/s |
| V2 current (fc951898) | on | +1.636 m | −4.25° | −3.66° | −0.176 m/s |
| V2 current | off | +1.636 m | −4.25° | −3.66° | −0.176 m/s |
| V2, `aileron_down` removed | on | +0.093 m | +0.008° | +0.011° | −0.011 m/s |
| V2, elevator camber fraction removed / crossflow position removed | on | +1.636 m each | −4.25° | −3.66° | −0.176 m/s |
| V2, roll trim scaled so the antisymmetric part is exact | on | +0.758 m | −0.12° | −0.06° | −0.080 m/s |

- Step 2 is irrelevant here. Camber fraction and crossflow position are irrelevant. The jump is V0 → V1, and it follows the new `controls.max_throw.aileron_down` (11.59° against 15.51° up).
- V2 time history, 1 s steps (climb m, θ°, φ°, ψ°, p °/s): 0.0 −1.55 0 0 0 | 1: −0.01 −1.55 −0.55 +0.07 −0.65 | 2: 0.00 −1.52 −1.11 0.00 −0.48 | 3: +0.04 −1.48 −1.60 −0.18 −0.44 | 4: +0.11 −1.43 −2.05 −0.45 −0.42 | 5: +0.24 −1.37 −2.47 −0.80 −0.41 | 6: +0.42 −1.31 −2.86 −1.23 −0.39 | 7: +0.65 −1.25 −3.23 −1.74 −0.37 | 8: +0.93 −1.20 −3.58 −2.31 −0.36 | 9: +1.26 −1.14 −3.92 −2.95 −0.35 | 10: +1.64 −1.09 −4.25 −3.66 −0.34. Speed and α hold; the roll rate settles at once and the bank grows steadily: a lateral drift, with a pitch-up component.
- Cause (**C**, load evaluation at the trim point). `trim.gd` returns `roll_command = −x[4] / throws.aileron` with x[4] the antisymmetric aileron (0.6743° at V2). The runtime gives the right aileron the up throw (0.04348 × 15.507° = 0.6743° up) and the left the down throw (0.04348 × 11.591° = 0.504° down). Realised: antisymmetric 0.589° (87 %), plus both ailerons up 0.085°. Roll moment about the CM −1.611 N·m against 0 trimmed (engine reaction −7.86 N·m), pitch +1.2 °/s². Steady roll rate −1.611 N·m / 271 N·m·s/rad ≈ −0.34 °/s, as flown; the common-mode part gives ~0.76 m of the climb.
- V1 → V2 adds 0.19° of bank: roll damping falls (Clp −0.55 → −0.39) and aileron effectiveness rises 11 %, so the same residual moves the bank faster. That is secondary; with the trim exact there would be no residual to act on.
- Fleet on this tree (m, **C**): Stik 0.000, 61FX 0.483, 55AX 0.382, FS64V 0.145, Stik electric 0.000, GP Extra 0.174, EXE 0.000, Big Gasser 0.020, Twin Porter 0.000, P-51 0.121, F4U 1.636, Avanti 0.701, Timber 0.000, X99 0.000. The Avanti also has a differential but trims zero aileron: its 0.70 m is a pitch drift (bank 0.003°). The F4U is the only airplane whose trim needs aileron and whose data has a differential.
- Verdict: the 1 m bound fits a correctly trimmed F4U (0.09 m with a symmetric throw). The start policy is at fault, not the bound and not today's lateral data.
- Verdict: the 1 m bound fits a correctly trimmed F4U (0.09 m with a symmetric throw). The start policy was at fault, not the bound and not today's lateral data.

### Fix applied (2026-12-17)

`app/physics/trim.gd`, `_deflections` (now takes the model; both call sites pass it). When `controls.throw_rad` carries `aileron_down`, the aileron unknown x[4] is read as the pilot roll command r = −x[4] / throw_up, and both ailerons come from the runtime's own law: `ControlSurfaces.surface_deflections_deg` then `deflections_from_surfaces` (the path `Aero.deflections_from_surfaces` and the session's `_deflections` use). The common-mode part is therefore solved with elevator and alpha. `roll_command` keeps its formula, now exact. Airplanes without `aileron_down`, elevon layouts and rudderless calls take the old branch unchanged, so no helper was factored out of the runtime. Native: `physics/trim.gd` is not in the native kernel's reference sources (only `rotorcraft/trim.gd` is), so the rebuild includes nothing for this.

Bit identity, old `trim.gd` and `cruise_trim.gd` copies against the new files, 7 solves per airplane (level and glide at 1, 1.25 and 1.6 times the start speed, and the 50 % cruise solve), every dictionary compared by bytes and by maximum absolute difference (**C**):

| Airplanes | Result |
| --- | --- |
| 19 without a differential (Stik family incl. 55AX/61FX/FS64V and APC variants, synthetic electric 4S/6S with and without pack, EXE, GP Extra, Big Gasser, Twin Porter, P-51, Timber, X99, Mega Stick) | max difference 0.0, bytes identical |
| Avanti (differential authored, aileron trim 0) | max difference 0.0, bytes identical |
| F4U | changed as intended (below) |

F4U, level trim at the start speed and the half-power flight (**C**):

| | Before | After |
| --- | --- | --- |
| Roll trim | 0.04348 | 0.04974 (50 % cruise solve: 0.04353 → 0.04980) |
| Pitch trim, alpha | −0.14688, −1.549° | −0.14709, −1.538° |
| Trim residual | 6e-14 | 6e-14 |
| 10 s hands-off: climb, bank, heading, speed | +1.636 m, −4.25°, −3.66°, −0.175 m/s | +0.093 m, +0.008°, +0.011°, −0.011 m/s |

Avanti 10 s: +0.701 m, bank 0.003°, as before. Fleet drifts in `test_half_power_start` are unchanged for the other 13 airplanes.

Tests after the fix (real Godot, one at a time, `ok` read from the exit and the summary line): `test_half_power_start` 98/0 (bound untouched), `test_trim` 14, `test_trim_throttle` 55/0 (no red), `test_handling` 9, `test_modes` 42, `test_avanti_handling` 47, `test_rc_track_crossing` 96, `test_runway_start` 18, `test_takeoff_roll` 8, `test_moonrunner_x99` 37, `test_hand_launch` 144, `test_regime_consistency` 143, `test_lateral_regime_consistency` 109, `test_pilot_trim` 196, `test_trim_integrity` 731, `test_trim_density` 35, `test_cruise_trim` 22, `test_launch_trim_cache` 47, `test_launch_trim_async` 24, `test_menu_trim_prepare` 51, `test_out_of_trim` 94, `test_damping_regimes` 20, `test_dynamics` 7, `test_trim_result_rpm` 24, `test_electric_trim_reuse` 18, `test_shaft_equilibrium` 46, `test_big_gasser` 605, `test_electric_propulsion` 20, `test_banked_thermal_glide` 160, `test_thermal_glide_card` 47, `test_tailless_ground_effect` 52, `test_avanti_pitch_reference` 21, `test_avanti_yaw_flight` 28, `test_body_side_force` 60, `verify_f4u` 113, all 0 failed; `test_trim_practice_routes` and `test_ui_atmosphere` print only their pass line. `test_workshop_starts` is 486 checks, 1 failed: a Workshop-scaled Stik (symmetric, bit-identical trim) at scale 0.1 gets no runway start, the known tail-wake finding in the plan's table. No recorded number needed re-recording.

Not run: golden flights and the flight-test card (F4U start and approach numbers move by the trim above), the rendered or interactive checks, the native build. `_result`'s `roll_command` still divides by the caller's `throws.aileron` while the surfaces use the model's `throw_rad`; the session passes the model's, so they agree.

## Case 3: zero density, a 0/0 in the tail wake (fixed)

`test_ground_start_integrity` 1 of 286: "zero density remains a valid engine-off-load limit". The solve at ρ = 0 refused with `idle support pose unresolved: nonfinite or malformed residual evaluation` (**C**). Stripping one block at a time from scratch copies of the Stik data: the slipstream alone gives NaN loads at ρ = 0; normal force with P-factor alone and the body side force alone give exactly zero loads at ρ = 0, at rest and flying (15, 2, 1.5 m/s, 6000 rpm), and solve.
- Cause (`slipstream.gd`, **C**): with T = Q = N = 0 at ρ = 0, `wake()`'s swirl `… · torque / (rho · area · max(u + w, 1))` and `sidewash()`'s jet term `0.5 · g · normal[c] / mass_flow` are 0/0 = NaN, and the NaN enters every segment's flow. `vs = sqrt(maxf(u² + 2T/(ρA), 0))` was already finite (maxf takes 0 for NaN).
- Limit: at fixed rpm T, Q, N and ṁ are proportional to ρ, so w, swirl and N/ṁ are ρ-independent (Stik static: w = 3.40630085996876 m/s at 1.225 and at 1e-12) and every wake load carries ½ρ (tail law `law[10]`, wing strips `.5·rho`). The loads' exact limit is zero for any finite wake. The wake receives thrust in newtons, so its ρ → 0 speed cannot be recovered from T = 0 without the callers; at ρ = 0 the law keeps its existing zero-flow convention (w = 0) and now takes zero swirl and zero jet term too.
- Change: both ratios are formed only when their denominator is nonzero (`swirl_flow`, `mass_flow` == 0 → 0); a NaN density still propagates. Same edit, same operation order, in `research/native-kernel/src/nk_wake.hpp` (`wake_state`, `wake_sidewash`); `slipstream.gd` is a pinned reference source (`build.py REFERENCE_SOURCES`). Native library not rebuilt.
- Continuity (**C**, loads/ρ at 1e-3, 1e-6, 1e-9, 1e-12; at 0 all six loads are 0): Stik flying Fz/ρ −0.8574328801325828, −…26, −…29, −…27; P-51 (swirl 0.6) Fz/ρ −3.37404697655569, constant to 1e-15 relative; 61FX and Extra wake loads alike.
- Bit identity (**C**): old `slipstream.gd` copy against the new file in one process, 12,000 states (basic Stik, 61FX, Extra 300S, P-51D, Turbo Lumber; ρ 1.225 and 0.909254; 4 rpm; random attitude, rates, wind, controls, held downwash): `stage_loads` with and without stage thrust, `wake()` and `sidewash()` byte-identical, 0 differences.
- Other airplanes in the vacuum solve after the fix (**C**): Turbo Lumber solves (no wake). 61FX and Extra 300S still refuse: the glow propeller evaluator refuses ρ ≤ 0 by contract (`glow/propeller.gd`). The P-51 refuses through the retractable-gear drag, which refuses density ≤ 0 by contract; its wake was NaN at ρ = 0 and is now zero. None were in this test.
- Tests (**C**, report `ok`): ground start integrity 286/0, runway start 20/0, propeller wake 23/0 (new zero-density check; it fails on the old law with NaN), slipstream scalar 90,001/0, downwash 15/0, wash profile 20/0, wind flight 54/0, dynamics 7/0, golden 4 flights/0, takeoff roll 8/0, glow stage reuse 2,005/0, P-51 handling 19/0, Extra runway 18/0, Timber handling 36/0, sidewash 10/0, segmented parity 381/0.

## Case 4: `test_spatial_wind_start` pins (intended changes, re-pinned)

2 of 15 failed. The fixture is the basic Stik (`Scenarios.AIRCRAFT`). Attribution on the tree before the Case 3 edit, one scratch process, committed data = `git show HEAD:` (CRLF sha256 5635e7f7, LF 46ece9af; both give the same hashes):

| Data | FWU-38 step 2 | `_wake_downwash` | `ground_start.gd` | Zero wind | Uniform wind |
| --- | --- | --- | --- | --- | --- |
| current | on | on or off | current or HEAD | 5e163501 | 4ea2e595 (on), bc8d6482 (off) |
| current | off | on or off | either | 5e163501 | ce2df809, 8fe1ffe5 |
| HEAD | on | either | either | f8762c8a (pin) | ea8498ae |
| HEAD | off | either | either | f8762c8a (pin) | 79833b3d (pin) |

- Zero wind moves with the data only; uniform wind with the data and step 2 (with the current data the wake also feels `_wake_downwash`). The ground-start retry changes neither. All intended.
- The test has no path-equality half: both checks are pins. Its claim holds on the current tree (**C**): explicit empty callbacks give identical result bytes; a constant-density environment callback and a uniform-wind `candidate_air_at_state` (`WindFlow.stage_air`) give byte-identical state, rest state, anchors, residual and iterations, in calm air and in the uniform wind.
- Re-pinned with a comment: zero wind f8762c8a…35f9 → 5e163501…9135; uniform wind 79833b3d…6ac9 → 4ea2e595…af3e. Run after: 15/0.
