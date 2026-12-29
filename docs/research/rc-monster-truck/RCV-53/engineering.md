# Névé 360 Trail engineering audit

[RCV-53 audit index](README.md) · 29 December 2026 · Independent review in English

## Engineering follow-up

| ID | Change and verification |
| --- | --- |
| E1 | Compare steering and mean drive in the same units before the session applies damage. The mixer follows falling and rising steering, with a separate branch for opposing tracks. Tested one-sided Shift transitions at full and half authority, small analogue inputs around zero and zero drive authority. The recorded format still has four channels. |
| E2 | Conventional keyboard samples now carry physical key neutrality to the garage. Opposing keys cannot authorize resume. [Névé](../../../../app/tests/test_rcv_track_controls.gd) and [wheeled controller](../../../../app/tests/test_controller_car.gd) tests exercise both key pairs. |
| E3 | The scorer accumulates signed yaw on consecutive accepted ticks inside the start box, rejects wrong-way sweeps and requires a settled finish. The uphill hold requires 180 consecutive accepted brake samples above 5%. [Pose checks](../../../../app/tests/test_rcv_precision_trail.gd) reject a left 270°, an extra revolution, a neutral hold, a brake release and a dropped tick. |
| E4 | Leaving a pending lesson clears its restart proposal. Entering a new lesson on a driven or assisted run now requires confirmation even when both locations are Bridge. Only a real reset clears the run history. The [garage test](../../../../app/tests/test_rcv_neve.gd) checks cancellation, recovery, switching modes and restart. |

[Sampler checks](../../../../app/tests/test_rcv_input.gd) · [Ground session checks](../../../../app/tests/test_rcv_session.gd) · [Handling audit](handling.md)

The one-sided check compares applied mean drive with the differential at the start of each integration step. Full release still commands neutral while the servo decays. Actual belt speed also depends on ground contact. Damage was injected through a valid test snapshot. This is separate from the undamaged replay and checkpoint tests. The lesson scores a signed turn in the box with a settled finish. A small arc inside the box remains valid.

## Original review

The reviewer received a fresh context and inspected the working tree based on `d0b99ff92` before these fixes. References to line numbers, local probes and outstanding work below describe that snapshot. The follow-up above records the subsequent changes.

**Recommendation — fix E1 and E2 before release.** Independent control can drive a belt the player left idle. The conventional keyboard layout can also resume with both direction keys held. The precision trail has two further scoring defects that make its results unreliable as evidence of a successful lesson.

## Scope and evidence

Reviewed the local working tree over `d0b99ff92`, including the uncommitted input, dashboard, scene, model data and tests, plus the new precision trail. Traced input through the shared ground session, damage, native and reference dynamics, recording, checkpoint and replay paths.

Ran one focused, headless checked probe on Linux with Godot `4.8.beta2.official.cafc17a19`. The session reported `openrc-ground-vehicle-native-evaluate-v3`. The runner reported `ok: true`, exit 0 and no diagnostics. The probe used the actual garage, airfield and simulation with injected keyboard states, disabled course rendering, effects and audio. It injected a valid damage snapshot for the damaged-drive case. Its completion marker confirms that the observations were collected. It does not indicate that the observed behaviors were correct.

The local script is `tmp/fresh-engineering/probe.gd`. The log and report are under `tmp/fresh-engineering/fresh-engineering-mpte30dx/`. No production files, tracked tests or documentation were changed. No hardware controller, visible session, full suite, cross-platform replay or performance run was exercised.

## E1 · High — A stationary track receives reverse demand during a slowdown and after drive damage

**Locations.** `app/input/ground_vehicle_input.gd:116–144`, `app/vehicles/ground/ground_scene.gd:674–685`, `app/sim/ground_vehicle/session.gd:526–529`, `app/physics/ground_vehicle/vehicle_damage.gd:280–290`, `app/physics/ground_vehicle/vehicle_dynamics.gd:1910–1917`, `research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp:1029–1035`.

**Trigger and evidence.** Enable Independent tracks. Hold W alone until the differential settles, then press Shift without touching either right-track key. The differential limit is 0.47. From the source equations, the mean drive falls immediately to 0.188 while the filtered differential is still approximately 0.47. The right command therefore starts at approximately −0.282, despite a zero right request. `follow_track_mixer()` compensates only while the differential is building.

Damage makes the mismatch persistent. With 50% drive authority injected and W alone held for 150 ticks, the probe measured steering state 0.499998, effective mean drive 0.117499 and normalized right command **−0.117499**. The right rotor was turning at −0.451 rad/s. The nonzero motor command establishes the defect independently of whether ground contact also rolls that belt.

**Impact.** An ordinary precision-speed change can induce an unexpected turn. With drive damage, a one-sided request can permanently power the opposite belt backward. The HUD correctly shows the untouched side at 0% input.

**Cause and fix.** The input adapter compares a pre-damage target with a post-damage servo state. The session then scales the corrected mean again. Express the target and measured differential in the same units, handle both rising and falling demand, and apply damage once. Preserve brake priority, a safe zero-authority branch and the existing four-channel tape. Make this correction before recording the command if it stays in the input adapter, so replay consumes the same conditioned sample exactly once.

**Regression test.** Extend `app/tests/test_rcv_track_controls.gd` with mirrored one-sided launches, full-to-Shift transitions and analog reductions at intact, partial and zero authority. Reconstruct each side’s motor command from accepted steering state and applied drive. Assert that an idle side receives no sustained reverse demand and bound the transient at the integration interval. Check checkpoint continuation and byte-equal replay from a reproducible damage history. The existing `app/tests/test_rcv_input.gd:35–62` checks settled ratios and rising differential only.

## E2 · High — Opposing keyboard keys bypass the garage’s release requirement

**Locations.** `app/input/ground_vehicle_input.gd:85–113`, `app/vehicles/ground/ground_scene.gd:714–737,1205–1244`, `app/tests/test_rcv_input.gd:91–103`, `app/tests/test_rcv_track_controls.gd:156–164`.

**Trigger and evidence.** Use the conventional keyboard layout. Let the garage see a neutral sample, then hold W and S together and select Drive. The probe observed `paused=false`. Release S while continuing to hold W. The first accepted tick had **throttle 1.0** with no fresh accelerator press. The same cancellation exists for A and D.

**Impact.** A driver can launch immediately on releasing one key, despite the garage requiring all driving controls to be released. The sampler and garage are shared with the wheeled vehicles. The probe reproduced this on the Névé. Shared exposure follows from the conventional input branch.

**Cause and fix.** The sampler computes raw `key_neutral` but discards it once conventional keyboard control is armed. Opposing keys cancel numerically, and `_controls_ready()` treats an absent `track_neutral` field as true. Carry physical neutrality through every layout and require it when resuming. Preserve opposing-key cancellation during normal driving.

**Regression test.** After a neutral garage sample, hold W+S or A+D, request Drive, release one key and request Drive again. Both attempts must remain paused with the tick and control tape unchanged. Release all keys, resume, then verify that a fresh press drives. Run this for the Névé and a wheeled vehicle, retaining the independent-track test.

## E3 · Medium — The precision trail awards a right pivot for a left turn and a brake hold without braking

**Locations.** `app/vehicles/ground/precision_trail.gd:77–114,160–180`, `app/vehicles/ground/ground_scene.gd:907–912`, `app/physics/ground_vehicle/vehicle_dynamics.gd:717–727`, `app/tests/test_rcv_precision_trail.gd:56–62,76–83,99–112`, `docs/plans/rc-tracked-groomer.md:32–36`.

**Trigger and evidence.** Enter Precision trail at Bridge, hold A to turn left until the accumulated heading passes −264°, then brake. The actual native run settled at **−279.79°** and advanced to Reverse at tick 401. The lesson asks for a 90° right pivot. Its check compares wrapped final heading and ignores signed rotation history.

The uphill stop similarly checks pose, speed and elapsed ticks alone. The test advances to Crest with synthetic stationary poses and only `{"airborne": false}` as telemetry. No brake request reaches the scorer. Neutral ESC hill hold can therefore satisfy the same scoring predicate as a deliberate brake hold. This second observation comes from source and test inspection.

**Impact.** The lesson can award success for the opposite turn and for omitting a required control. Its elapsed time and clean-gate count cannot establish that the advertised maneuvers were performed.

**Cause and fix.** Accumulate signed, unwrapped yaw from consecutive accepted poses while inside the start box. Reset or invalidate the attempt on departure, discontinuity or a wrong-way sweep beyond a small correction allowance. Require the intended rightward sweep and settled final heading. Pass the accepted driver brake request to the lesson for the full 180-tick stop. Distinguish deliberate braking from automatic ESC hold. Keep the scorer read-only.

**Regression test.** Reject a −270° turn and an extra full revolution. Accept a +90° pivot crossing the ±180° heading boundary. Reject a stationary neutral hold and a 179-tick brake hold followed by release. Accept 180 consecutive braked ticks. Include at least one real session-driven maneuver alongside the synthetic pose tests.

## E4 · Medium — Changing modes erases recorded assistance from the trail score

**Locations.** `app/vehicles/ground/ground_scene.gd:1274–1278,1533–1549,1573–1608`, `app/vehicles/ground/precision_trail.gd:41–74,149–155`, `app/sim/ground_vehicle/session.gd:683–725`, `app/tests/test_rcv_neve.gd:202–234`, `docs/plans/rc-tracked-groomer.md:34–36`.

**Trigger and evidence.** Recover with R during the Bridge lesson. In the garage, switch to Free drive and immediately return to Precision trail without restarting. The probe saw the recovery count change from **1 to 0** at the same session tick, 401. `run_valid` remained false and the recovery tape still contained the Bridge recovery at tick 401.

**Impact.** The final score can show zero recoveries for an assisted run. The session retains the correct action history, so this is a disagreement between the player-facing score and the recorded run. No loss of the recovery event was observed.

**Cause and fix.** The recovery tally belongs to a disposable presentation node. Mode changes free that node and its replacement calls `restart()` with a zero count. Keep assistance associated with the current run or initialize the tally from accepted manual-recovery actions on entry. Clear it on an actual restart. Preserve the documented behavior that restoring a checkpoint exits the lesson.

**Regression test.** Extend the existing Bridge activity test to recover twice, leave and re-enter the lesson at the same tick, and verify that the tally matches the action history. Repeat after a garage pause and controller change. An explicit restart must clear the tally and action history together.

## Recording and persistence assessment

The new layout maps driver requests into the established four control channels before the session captures them. Existing tests cover mixed-drive checkpoint restore and byte-equal belt-phase replay in `app/tests/test_rcv_neve_drive.gd:307–330`, plus full-turn tape replay in `app/tests/test_rcv_track_controls.gd:59–100`. I found no independent evidence of a broken recording format. Those tests do not establish correct command generation under damage or preservation of lesson assistance across mode changes.

The working tree changes the Névé’s longitudinal contact stations, speed gain and steering fraction in `app/data/vehicles/ground/neve_360.json:62–73,270–281`. Vehicle identity incorporates the data file digest, and checkpoint admission compares that identity in `app/sim/ground_vehicle/session.gd:904–916`. Earlier calibration checkpoints should be expected to fail compatibility checks. Retain that protection and verify the incompatible-save message before distributing the new calibration.
