# Névé 360 Trail — driving and instruction audit

[RCV-53 audit index](README.md) · 29 December 2026 · Independent review in English

## Engineering follow-up

| ID | Change and verification |
| --- | --- |
| H01 | Added fine-control instructions, a 30 Hz pivot cue based on 95 ms of current yaw rate, a left correction for overshoot and a neutral prompt during the hold. In six native Bridge runs, immediate release at the cue settled at 86.29° to 93.86° with no corrective input. The six runs cover conventional and independent control with full keyboard, fine keyboard and partial simulated gamepad input. |
| H02 | The approach aims toward the centre. The guide uses the rotated footprint to distinguish a short stop, a lateral miss, a long stop and a misaligned vehicle. Pose checks cover both 11 cm misses, the exact lateral boundary, a stop 5 cm short, a diagonal and an overshoot. |
| H03 | Entering from a driven run requests an explicit restart, including at the same Bridge spawn. Cancelling keeps the run. Only a fresh start can open a new lesson immediately. The activity test covers the same spawn and another spawn. |
| H04 | A recovery restarts the attempt timer while retaining the run’s assistance count. Switching modes cannot produce a clean score on that run. A new lesson requires an actual restart. See E4 in the [engineering audit](engineering.md). |
| H05 | The first active source owns the left track until both sources are neutral. The larger demand wins a simultaneous start, with a tie going to the trigger. Tested forward and reverse stick sweeps through the trigger threshold, brake priority, release and controller loss. |
| H06 | Reverse guidance identifies the side and distance to the gate, the compensating heading and the current camera binding. It keeps an explicit camera selection. A 20 cm offset to either side calls for the opposite 14° nose correction. |

[Bridge pose checks](../../../../app/tests/test_rcv_precision_trail.gd) · [Live control and replay checks](../../../../app/tests/test_rcv_track_controls.gd) · [Garage transitions](../../../../app/tests/test_rcv_neve.gd) · [Driving guide](../../../plans/rc-tracked-groomer.md#precision-trail)

The release tests inject inputs at the simulation boundary. They do not model a player's reaction time. The conventional right pivot and both independent directions crossed 360° in 299 ticks at 240 Hz on the practice fixture, with 0.03 mm maximum centre drift. This is a simulation result for that surface.

The Spanish interface was captured at 1920×1080 and 1280×720 on Linux with Vulkan Forward+ and a GeForce RTX 3060 Ti. The FPV and Orbit frames show the same offset from the reverse gate. The camera prompt uses the existing view cycle. The first 720p pass also revealed that the restart options fell below the visible portion of the menu. The garage now scrolls them into view. [Layout checks](../../../../app/tests/test_rcv_dashboard.gd) cover both resolutions in English and Spanish.

## Original review

The reviewer received a fresh context and inspected the working tree based on `d0b99ff92` before these fixes. References to line numbers, local probes and outstanding work below describe that snapshot. The follow-up above records the subsequent changes.

The Névé has a convincing gameplay identity. A driver can pivot on the spot, watch the belts counter-rotate, then switch to one control per side without changing vehicle or lesson. The biggest obstacle to learning is inconsistent coaching. The Bridge guide can ask for a correction too late or tell a driver to go straight when that guarantees a miss. **Fix the guide and lesson entry before changing the steering calibration.**

## Evidence and scope

Two checked headless runs on Megatrón used Godot 4.8 beta 2 and the working tree, including local changes. Both reports passed with zero engine errors or warnings.

- `app/tests/test_rcv_track_controls.gd` passed 40 checks. On its practice fixture, conventional and independent right pivots took 299 ticks, about 1.25 s, with 0.03 mm maximum displacement. Independent left was symmetric. The test also checked neutral arming, device loss and exact replay.
- `tmp/fresh-handling/bridge.gd` drove the actual ground activity on the Club Bridge using simulated keyboard polling at 240 Hz. The session reported the native body backend. Audio and course visuals were disabled. The probe also supplied two synthetic positions directly to the guide, identified below.
- Camera behavior and gamepad edge cases below come from source inspection. No rendered assessment, physical transmitter trial, full-course completion or real vehicle comparison was performed.

Preserve the distinct controls. Unlike the Sendero 318, the Névé offers independent tracks, a stationary turn meter and a raised, world-aligned lesson orbit. The garage blocks stale drive input on layout changes, and the Home paint tooltip correctly explains that shell changes are cosmetic. See `app/vehicles/ground/vehicle_catalog.gd:15–24`, `app/vehicles/ground/ground_scene.gd:529–538`, `app/vehicles/ground/ground_camera.gd:43–54,138–156` and `app/ui/home.gd:2681–2692`.

## H01 · P1 — Teach the release point for the opening pivot

**Observed.** Select Precision trail at Bridge, press Drive and hold D from rest. The 12 Hz guide went from “Right 17°” at tick 100 to “Left 8°” at tick 120. Releasing there gave 97.76° at release and 121.90° after settling. Stage 1 still needed a 32° correction. After reset, Shift+D for 300 ticks followed by release settled at 95.04° and advanced to reverse. The pivot meter tracked both maneuvers accurately.

**Impact.** The first exercise asks for a settled 90° turn within 15°. A driver following the main cue at full lock can miss even with immediate release. Shift is mentioned in the footer, but the lesson suppresses general driving tips.

**Fix and verify.** Put “Hold Shift and tap D” or the corresponding low-stick instruction in the opening prompt. Give an early lift cue based on yaw rate and remaining angle. Keep the actual angle visible. Repeat both input traces and check that following the release cue reaches the 0.25 s hold without countersteering. Cover independent tracks and gamepad partial lock.

**Source.** `app/vehicles/ground/precision_trail.gd:13–16,98–112,129–130,161–168`, `app/vehicles/ground/ground_scene.gd:729–734`, `app/vehicles/ground/ground_dashboard.gd:554–556,709–712`.

## H02 · P1 — The stop-box guide directs a centered gate exit outside the box

**Reproduced with synthetic guide positions.** Exit the right gate at `(2.75, +0.36)` m facing along the bridge. Stage 5 displays “Straight · 1.49 m”. Continuing parallel to `(4.20, +0.36)` gives “Straight · 0.36 m”. A square vehicle can only pass with its center within ±0.25 m laterally, because the box half-width is 0.43 m and the scoring extent is 0.18 m. The outside track misses by 11 cm. STOP leaves the target heading at zero and only diagnoses longitudinal overshoot.

**Impact.** A driver can stop, hold the brake indefinitely and receive no explanation for the failed hold.

**Fix and verify.** Guide the approach toward the box center, then ask the driver to square up. Show signed lateral clearance and the specific unmet hold condition. Test both ±0.36 m offsets, the exact footprint boundary, angled entries and overshoots. Drive through the right gate and uphill stop in one continuous recorded run.

**Source.** `app/vehicles/ground/precision_trail.gd:9–15,93–113,156–189`. The existing `app/tests/test_rcv_precision_trail.gd` supplies individual poses and does not check the intervening advice.

## H03 · P1 — Choosing the lesson from a driven Bridge run can strand the start behind the vehicle

**Observed.** Begin Free drive at Circuit · Bridge, hold W for 190 ticks and Space for 100, open the garage and choose Precision trail. No restart proposal appeared. The initial guide showed 0.00 m. After 20 neutral driving ticks it showed “Start in the box facing the bridge” and “Straight · 1.55 m”. The vehicle was already 1.55 m **past** the box.

**Impact.** The same lesson starts differently depending on the previous spawn. A player following “Straight” here drives farther away. The clock also runs while the player searches for the start.

**Fix and verify.** Offer an explicit “Restart lesson at Bridge” alongside “Keep current run” when a driven session is outside the start box, even if its spawn ID matches. Initialize the guide from the accepted pose and distinguish “Back up” from “Drive forward”. Preserve recordings and state on cancellation. Test fresh entry, same-spawn entry ahead of and behind the box, and entry from another spawn.

**Source.** `app/vehicles/ground/ground_scene.gd:431–445,1573–1614`, `app/vehicles/ground/precision_trail.gd:62–84,161–168`.

## H04 · P2 — Switching modes clears the lesson’s recovery history

**Observed.** Recover with R during Precision trail. The lesson reports one recovery and the session is assisted. Switch to Free drive and immediately reselect Precision trail. The count becomes zero while `session.run_valid` remains false. Recovery also restarts the lesson clock, although the dashboard continues to show session time.

**Impact.** The completion summary can imply an unassisted attempt while the underlying run remains assisted. The two elapsed times have different meanings.

**Fix and verify.** Define the result as an attempt or a session. Persist assistance across mode changes for the same run, or explicitly start a fresh attempt and show session assistance separately. Label the elapsed time accordingly. Verify recovery, mode changes, reset and finish against the session’s recovery history.

**Source.** `app/vehicles/ground/ground_scene.gd:1533–1549,1576–1605`, `app/vehicles/ground/precision_trail.gd:62–66,149–155`, `app/sim/ground_vehicle/session.gd:705–715`.

## H05 · P2 — A light trigger touch can take the left track away from the stick

**Source-derived.** With Independent tracks enabled, push both sticks fully forward. Raising the right trigger from 0.04 to 0.05 replaces the left stick’s +100% request with approximately +1.04%, while the right request stays at +100%. Releasing the trigger restores the left stick immediately. The help describes both left-track inputs without explaining takeover.

**Impact.** A small trigger squeeze during a straight approach can request a hard turn. The resulting chassis motion was not measured.

**Fix and verify.** Offer distinct dual-stick and trigger-plus-stick bindings, or latch the first active left-track source until neutral. Keep the shared brake authoritative. Sweep the trigger through its threshold with both sticks held forward and backward. Verify no unintended takeover and check the displayed requests, accepted commands and yaw.

**Source.** `app/input/ground_vehicle_input.gd:5–7,57–66,119–133`, `app/vehicles/ground/ground_dashboard.gd:519–522`.

## H06 · P2 — Give FPV drivers a way to locate the reverse gate

**Source-derived.** Select FPV before entering Precision trail. Automatic Orbit only engages from Chase. After the pivot, the reverse gate is 0.78 m behind the vehicle. The fixed forward bumper camera cannot show it. The stage gives unsigned distance and a heading target of 90° regardless of lateral displacement. The heading arrow is limited to Pilot and Overview.

**Impact.** FPV drivers must change views or reverse without knowing which side of the gate they are approaching. This is most consequential after a slightly displaced pivot.

**Fix and verify.** Keep the player’s camera choice. Offer a temporary rear view or a signed left/right gate-offset cue with a device-specific Orbit shortcut. At 1920×1080, verify the reverse exercise from FPV and Orbit with centered and offset starts, then check gamepad-only operation and camera restoration.

**Source.** `app/vehicles/ground/ground_camera.gd:60–74,112–121`, `app/vehicles/ground/ground_scene.gd:1008–1015,1609–1614`, `app/vehicles/ground/precision_trail.gd:9–12,169–171,183–189`.
