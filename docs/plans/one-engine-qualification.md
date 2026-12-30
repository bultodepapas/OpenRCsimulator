# ONE · Conformance and acceptance

**Release checklist for every ONE step.** [Step status](one-engine.md#steps) · [Branch evidence](../research/one-engine-2026-12-11.md)

Test files named here are in [app/tests](../../app/tests/) and are starting points: the file existing does not mean the new scenario passed. Use [verification scope](../tools/shared.md#verification-scope), the [checked GDScript route](../tools/shared.md#one-godot-script) and the [numerical checks](../tools/physics.md#numerical-change-checks).

## Baseline and test driver

1. **Pin both sides.** Record what the [common protocol](global-performance-visual-quality.md#baseline-protocol) lists, plus artifact and receipt hashes, model and layout, controller profile, start, supply mode and effective rates. Keep the executable and data that exact replay needs.
2. **Use the real boundary.** Drive one parameterized `test_one_vehicle_contract.gd` (proposed) through a small fixture table. Each fixture builds its production adapter, valid data, one invalid variant, legal starts, a valid and an invalid control sequence, a checkpoint, expected outcomes and the supported evidence type. Expected values do not come from the resolver under test.
3. **Capture two traces.** Input: raw sample, calibration, shaped command, owner and tick of consumption. Output: kernel and session outcomes, [event identity](one-engine-observations.md#one-4d--publish-once-at-the-session-boundary), full state, accepted commands, load phase, holds, lifecycle result and save generation. Compare old and new offline in clean sessions, never with two live writers.
4. **Find the first discrepancy.** Report the first tick, stage, slot, units and surrounding events, plus storage faults, terminal outcomes and subscriber order. A hash alone cannot explain a mismatch.
5. **Prove the oracle.** On disposable copies swap left and right control lanes, duplicate a callback, send an old-generation Continue, change the backend identity and remove a race action. Each must fail at its intended boundary.

### First implementation baseline · 12 December 2026

This covers ONE-1b–d and ONE-7e-a. Keep these fixtures as regression controls.

| Scope | Recorded result |
| --- | --- |
| ONE-7e-a, Linux x86-64 | All 3,750 float64 values in 250 gear and airframe cases match the original bytes. GDScript, C++ stage and C++ whole-tick P-51 sessions match for 240 ticks during gear extension, with real native calls (960 stages; 240 whole ticks). [Session regression](../../app/tests/test_native_session.gd) · [Fixture](../../research/one-engine/physics_probe.cpp) |
| ONE-1b, ONE-1c, Linux | 12 original files (airplane, quad and blimp at 0, 239, 240 and 241 ticks) replay in full. The shared transport reproduces them byte for byte. A short frame leaves the intact prefix recoverable and a fresh-path retry works. |
| ONE-1d, Linux | [ABI fixture](../../app/tests/test_native_control_packet.gd): literal bytes, optional flap, refusal order and cache reuse; deliberate faults fail it. [Tick context](../../app/tests/test_native_tick_context.gd) covers runway and airborne starts for five configurations. [Companion comparison](../research/ai-companions/AFC-02/rebinds/2026-12-12-762d0055-to-bb2e0931.json) |
| Windows ground geometry | **Open.** The recorded job reported 1,530 parity failures in 16,422 checks. Reproduce them on the Windows candidate before adopting shared terrain code there. [Job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48922065205/job/150465021134) |
| Companion admission | An [earlier job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48922065205/job/150465021271) refused the saved behavior manifest and solver identity; both were renewed. Scope: stock Stik circuit on headless Linux. [ONE-1b/c comparison](../research/ai-companions/AFC-02/rebinds/2026-12-12-62834355-to-762d0055.json) · [Renewal receipt](../research/ai-companions/AFC-02-R6/2026-12-12-multicore-behavior-renewal.json) |

### Mandatory cases

| Case | Stimulus | Required result |
| --- | --- | --- |
| ONE-0a / identity | Enumerate installations, Home entries, legacy aliases, technical variants, imports and invalid IDs. Clone an eligible descriptor under a synthetic ID in a test-only catalog. | Same gameplay decisions under renaming, raw persisted IDs preserved. The clone gains no telemetry allowlisting, Mac qualification or stock credit. An unknown ID never selects the default. |
| ONE-2c / invalid preparation | Remove a required component, reverse units, duplicate a slot or change a schema version. Delay a completion until another selection wins. | Reject before activation. The old state and owners survive with no orphan listener, pending job or duplicate model. |
| ONE-4a / holds | Pause with two independent holds, release in both orders, lose focus, reconnect using a reused device number. | The tick stays frozen until every hold and gate clears, then exactly one accepted command. No stale action. |
| ONE-4b / reset | A preparation refusal, a publication failure after commit, a reentrant reset callback, and a late refusal after the airship installs a candidate. | A refusal keeps the previous generation; compare the full old model, arrays and field, and record pre-commit side effects. A committed fault keeps the new paused state. No duplicate close, restart credit or success message. |
| ONE-4b / restore | Alter one checkpoint field, then restore an intact checkpoint and replay the next inputs. | A pre-commit refusal keeps the accepted state. Verify paused airplane, X-Cell and truck restores and both saved quad pause states. Only airship replay emits a tick-zero sample and resumes with zero inputs; verify its offset. Test interactive holds separately. |
| ONE-4c / disposal | Start recording, force a write failure, try to switch, cancel, retry, then confirm a discard with an obsolete generation. | The unsaved record is never lost, the stale discard fails, each retired owner disconnects once and a retry saves no duplicate. |
| ONE-6 / incidents | One contact, bounce, survivable gear-up accident and terminal contact where supported. Toggle presentation and graphics. | Physical and semantic events stay distinct, with no duplicate effect or score. State bytes match with rendering and audio disabled. |
| ONE-7 / backend | Missing library, stale receipt, wrong architecture, unsupported weather, changed protected field, evaluator fault mid-step. | Correct selection or refusal for the requested policy. A failed tick publishes no partial result. |
| ONE-8 / eligibility | Change span, support geometry, import origin, consent or package hash independently. | Reject only the affected claim. Workshop and unknown IDs do not leak, and a capability cannot opt into telemetry, native support or statistics. |

**Switch sequence.** In one process through Home, run P-51 → stock Stik → X-Cell → quad free flight on Green Paradise → quad race on Club Field → blimp → electric truck → nitro truck → P-51. Start each quad session from a fresh Home selection and check its pilot/aux/mode widths, documented as `[9, 31, 8]` free and `[10, 40, 18]` race. In the race, consume a race action and check its effect on a gate or result. Club Field installs its practice course by default, so hovering there does not cover free flight. Repeat until resource counts settle, with a proposed minimum of 20 cycles for retirement. At each return compare subscriptions, nodes, voices, input generations, native plans, open files, jobs and memory with warmed Home. A steadily growing live-owner count blocks retirement.

## Family fixtures

| Fixture | Required discriminators | Existing checks to extend |
| --- | --- | --- |
| P-51 and F4U | Airborne and runway gear, downlock, brake routing, gear animation, shaft transient, fuel exhaustion, changing mass. A renamed fixture keeps four versus three blades. | `test_p51_retracts.gd`, `test_p51_ground.gd`, `test_p51_envelope.gd`, `test_shaft_refinement.gd`, `test_liquid_fuel_session.gd` |
| Stik suite, Extra EP, jet, pusher, Twin Porter | Normal, Sport and full rates, fixed and finite supply, glow two- and four-stroke, turbine spool, elevons, supported starts and the aggregate twin. Include hidden technical variants. | `test_aircraft_catalog.gd`, `test_aircraft_modules.gd`, `test_aircraft_propulsion_runtime.gd`, `test_glow_installation.gd`, `test_electric_battery_step.gd`, `test_golden.gd` |
| X-Cell, ground and hover | Zero collective, arm, hold, mode, ramp, load on skids, coast, restart, matching lake identity, refusal of a changed lake, checkpoint phase | `test_heli_lifecycle.gd`, `test_heli_restore_radio.gd`, `test_heli_ground_session.gd`, `test_heli_weather_admission.gd`, `test_native_helicopter_route.gd`, `test_native_helicopter_session.gd` |
| ION R5, free and race | Fresh arm edge, arm held high after reset, pre-expo axes, sampled command held across stages, damped braking, cut and race start. A refused tick advances neither plant nor gate. Under the active terminal policy a crash or depletion voids every crossing in that tick. | `test_mr_activity.gd`, `test_mr_controlled_plant.gd`, `test_sf_framed_sampled.gd`, `test_mr_electric_bus.gd`, `test_mr_activity_race.gd`, `test_race_session_replay.gd` |
| Blimp, air and ground | Centered yaw and low throttle, vectoring, saturated bus, depleted pack, restore, stale UI role, obstacle identity | `test_airship_session.gd`, `test_airship_dynamics.gd`, `test_airship_collision_recording.gd`, `test_airship_activity.gd` |
| MT8, Monster Car 2, Sendero 318, Névé 360 | Neutral and armed recovery, course, steering, braking, service then recovery on one tick, nitro clutch and fuel, separate export | `test_rcv_session.gd`, `test_rcv_nitro_session.gd`, `test_rcv_recovery_replay.gd`, `test_rcv_activity.gd`, `test_rcv_neve_drive.gd`, `test_sf_ground_vehicle_kernel.gd` |

## Controls and recovery

The [forty original control cases](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/docs/research/vehicle-system-unification-2026-11-22-control-cases.json) are proposed tests. Keep their IDs, and record stimulus, observed command and first accepted tick per case and route. The [witness review](../research/one-engine-2026-12-11.md#five-controls-witnesses) says which old assumptions need retesting.

| Cases | Owner and coverage |
| --- | --- |
| C01–C09 | D6/UI, ONE-4 and 5: stale handles, mapping changes, late callbacks, independent holds, verified gamepads, radio evidence, held keys, capture and text input |
| C10–C14 | DR/BL/D6: the five historical witnesses, before moving their handlers. Fix confirmed failures in separate commits with failing-then-passing tests. |
| C15–C20 | D6 and family owners: shaping applied once, quad stick and controller sampling kept distinct, held-fallback recovery, AUX no-command, invalid samples rejected |
| C21–C26 | D6/UI: save, activation, interrupted writes, rollback, direct and trial routes, first tick after a gap. Separate RF loss, USB removal and stationary sticks. |
| C27–C32 | SF/FL/NK: reset order, tentative detach, advisory status, strict evidence and actual backend |
| C33–C40 | UI/DT/QA: gamepad and radio flows, remapped menus, physical devices, latency, lifecycle repetition, packaged builds, accessibility and adversarial sequences |

- Run keyboard, confirmed gamepad and verified transmitter with neutral, ±half travel and both endpoints. Check absolute and incremental throttle separately.
- Test disconnected, hot-plugged and same-number replacement devices, focus loss, a held action, a profile edited while paused and simultaneous UI and flight devices. A radio command may need fresh OFF evidence where a mouse click does not. Keep same-generation verification evidence. Reconnecting never resumes flight by itself.
- Compare [interactive Sport](../../app/main.gd) with the [technical full-rate default](../../app/sim/flight_session.gd). Normal elevator travel differs between P-51 and Stik, a transmitter may own rates, a gamepad may already apply expo, and the quad controller consumes pre-expo inputs.
- Extend `test_controller_conditioning.gd`, `test_controller_pause_recovery.gd`, `test_controller_audit_vehicle_quad.gd`, `test_controller_audit_vehicle_airship.gd`, `test_heli_control_actions.gd` and `test_mr_input.gd`. Replaying conditioned inputs cannot test calibration or a physical device.

## Session publication and recovery

These extend the [session outcome contract](one-engine-observations.md). Record the legacy trace first and keep behavior changes out of the migration.

| Packet and entry points | Inject | Required observation |
| --- | --- | --- |
| 0e, 4d · `test_rcv_damage_session.gd` | Accept one truck step, then reject the next after kernel publication at telemetry or at damage. In another run fail the rollback itself. | A verified rollback matches checkpoint, tapes, damage, braking state and recording interruption, with no new row, sound, score or credit. After recovery one valid step advances once. A failed restore stops with an unverified outcome. |
| 4d · `test_rcv_session.gd`, `test_rcv_nitro_session.gd` | A valid paused sample. Two recoveries at one tick. Service of a stationary paused truck with no outstanding recording, then recovery. | Readiness adds nothing. Both recoveries replay separately, in order, with zero elapsed ticks. Recovery samples and run invalidation are kept. Service is refused while moving or recording. |
| 4d · `test_companions_manager.gd` | One successful player step, one refusal, a reentrant callback, a tick-zero restart, and player scenery damage at acceptance. | Ready companions use the same prior snapshot, advance once per accepted player advance and import new damage only afterwards. |
| 4b, 4d · `test_companions_restore.gd` | The [activity restore](../../app/main.gd) with a live roster. A player-session restore inside an agent's step or damage callback. With no companions, a lighting or water restore failure after the physical commit. | The activity rejects the live roster. The direct restore supersedes old delivery, keeps the restored tick and defers disposal, with no stale credit or complete capture. A later visual failure reports `physics_restored=true`; retry only the failed layer. |
| 4b · `test_mr_race_integrity.gd` | Restart on the pad while racing after one valid lap; let the reset succeed, then refuse the new configuration. Rewind to an empty outbox with an unsaved result or book update. | Committed reset and refused configuration are reported separately. One abort at its pre-reset tick, lap credit once, no second reset on retry. An interactive rewind first resolves outstanding writes; detached replay writes no player file or credit. |
| 0e · `test_sf_local_interval.gd` | Start at tick 5, repeat the tiny-offset interval near 0.6 s, then collapse two ordered events into one timestamp. Abort after the first integrated piece. | Local order, or the existing refusal when it cannot be represented. Trial states stay distinct at equal stage times, the controller advances only at its phase and partial results are discarded. Compare start loads, endpoint pose and event time separately. |
| 3e regression · `test_race_records.gd`, `test_mr_activity_race.gd`, `test_ui_quit.gd` | Allow the attempt write and refuse only the book write, then invert. Exercise Home, replacement, window close, Stay, Retry, a read-only book and an old discard callback. | Stay cancels the exit even if the disk becomes writable; a fresh request retries. A new best survives reload, an attempt is credited once and an older acknowledgement cannot clear a newer revision. |
| 3e regression · `test_mr_session.gd`, `test_airship_session.gd` | Reach tape capacity minus one, capacity and plus one. Separately fail a truck sample after physical acceptance. | The quad stops before overflow, the blimp advances with incomplete evidence, and the truck stays advanced with recording interrupted. No common success flag hides the difference. |
| 6d · `test_race_director.gd`, `test_race_gate_crossing.gd` | A finish crossing at ¼ tick with a terminal at the end. Remove the terminal, then add an impact whose accepted pose bounces back before the gate. | The terminal abort wins for the whole tick. A clean crossing scores once. The bounced crossing stays unresolved, with integrated and accepted endpoints kept. |
| 6d · `test_lens_person_strike.gd`, `test_mr_crash_presentation.gd` | A fence beside a spectator: hit the fence, the person and nearby ground in turn, with helicopter, quad and blimp. | Only the selected person gives a person-specific cue. Check unknown identity separately. Hiding the effect changes no impact, damage or score. |
| 1f, 6d · `test_airship_collision_recording.gd`, `test_mr_fast_paths.gd` | Change a valid proxy but keep its old digest during a paused recording. Repeat with a genuinely rebuilt world, then a horizontal capsule endpoint. | Reject the stale identity without recording rollover; a genuine change follows the normal rollover. Preserve orientation or refuse the shape. |

### Dependency and schema checks

- **1f.** Compare ordered messages, values and accepted identities with `test_ground_surfaces.gd`, `test_aircraft_data.gd` and `test_rcv_airfield_course.gd`, including extra keys on permissive and strict paths. Keep the signed-off alias in `test_stik_wheel_profile_alias.gd`. Compare imports with `--graph-only` from the [source experiment](../research/one-engine-boundaries-2026-12-11.md#reproduce).
- **0d.** Reproduce the [source mutations](../research/one-engine-boundaries-2026-12-11.md#which-edits-change-evidence) against the source, package and companion readers (`test_companions_profiles.gd`). The expected broad keys change even when numbers do not. Check an isolated field edit under its own world identity. Refuse evidence regenerated from an unqualified route.
- **2d, 7f.** Compare the stock damping ratios and the critical control using `test_control_actuators.gd`, `test_rcv_vehicle_dynamics.gd`, `test_heli_electronics.gd` and `test_heli_swash.gd`. Detect a second lag or rate limit, and require a real call on each path claimed active.
- **8b.** Run [all five inventory witnesses](one-engine-propulsion.md#inventory-and-power-observations) with full starts, near-empty starts where supported, reset, restore and a refused stage. Compare inventory with accepted state changes, testing historical and new channels separately.

## Recording and exactness

The common reader identifies a bounded container and payload version, then selects exactly one codec. It rejects unknown versions, truncation, checksum failures, invalid sizes and foreign payloads. Legacy traces and partial recovery stay usable within their declared limits. A new format needs read and write version tests with original fixtures.

**Solver identity (ONE-3a, ONE-7d).** Quad and blimp writers store a solver kind and digest, but their verifiers compare only the digest text. A release without its identity sidecar supplies `unavailable-export` on both sides, so equal rows can pass with no verified solver. Before enabling a common exact verdict, validate both kinds and digests, the recorded engine and platform, and the actual evaluator. Report complete, matching frames, verified identity and exact as separate results. An empty complete recording proves start and stop only; a flight comparison needs an independently expected positive tick count. [Identity producer](../../app/sim/flight_log.gd) · [Fixed-wing verifier](../../app/tools/flight_log_cli.gd)

- Record and replay a quad and a blimp on a disposable export without the sidecar, then with a valid digest and the wrong kind. Both must refuse exact and keep readable frames. Use a good package as the positive control.
- Before adopting a native sub-evaluator, version the recording and checkpoint identity to bind route and artifact. A v1 tape stays on its reference route. With input, script digest and frames fixed, swapping the native artifact must be refused.

**Ticks and events.** The blimp reader already checks each row tick against its checkpoint offset. Still to add: the footer's `first_tick` against the checkpoint and `final_tick` against the last accepted advance, and for the quad every kernel event accounted for once and in order, including across blocks and outside the flown interval. On disposable recordings change one blimp tick, insert a quad kernel event outside the interval, reverse two kernel events from different ticks and change a footer boundary, recomputing checksums and block chain each time. Each must fail its semantic check. Keep a valid zero-row control and the codec's legal marker events.

| Product | Evidence before switching | Hard failure or explicit limit |
| --- | --- | --- |
| [Airplane ORFL](../FLIGHT-LOGGING.md) and [manual trace](../../app/sim/recorder.gd) | Replay the complete original on its matching solver, engine, platform and backend. Test streamed, partial and event-only blocks and trace retries. Use the compatible-candidate workflow for changed sources. | A matching prefix, changed solver, candidate run or manual CSV is not exact replay. |
| [Helicopter trace and checkpoint](../HELICOPTER.md#data-recording-and-replay) | Compare the 46-column v2 trace, reference v8 and native v9 envelopes, a rejected restore and deterministic continuation with fresh control evidence. | No durable command replay exists. ONE-3d needs a versioned command tape, checkpoint, source identity, mode and hold transitions and an independent reader. |
| [Quad ORFL](../../app/sim/multirotor/flight_log.gd) | Replay pilot inputs through the controller. Check every body, continuous, aux and mode byte, tick, ordered event and terminal result. Race adds a tenth action channel and a lap and phase suffix. | Reject a lost start action, mismatched course, reordered events, changed solver or missing terminal frame. Never feed recorded motor outputs back into the plant. |
| [Airship ORFL](../../app/sim/airship/flight_log.gd) | Check completeness, identity, exact state and continuous rows, crash detail and tick offset, and a changed hash whose rows all match. | The verifier reports `exact` only when `solver_changed` is false. Reports made before 2026-12-22 could say `exact` with a changed solver, so check both fields there. |
| [Ground](../../app/sim/ground_vehicle/session.gd) | Reapply throttle, steering, brake and reverse with ordered actions. Bind expected tick count and final checkpoint hash to the original run. Removing complete tail rows must mismatch. Check bounded CSV/JSON export, retry and generation. | Reject incomplete tapes and a changed backend. Exported telemetry alone proves no input replay. |

**Truck packages (ONE-3a, ONE-7c).** The full checkpoint digest covers course and solver artifacts, so a changed artifact can change it while every physical value matches. Replay each build's original tape against its own package and expected digest. For a repack, pin both identities and run both from the same start and tape, then compare float64 state, damage, ordered events and final physical bytes. A changed brake input must be detected. Keep the cross-backend restore refusal and the reference-only rule for older checkpoints.

On every affected source change re-evaluate [companion admission](../COMPANION-ARCHITECTURE.md) and native receipts before updating derived evidence; never rebind by editing a hash alone. Relevant tests: `test_flight_log_streamed_blocks.gd`, `test_manual_trace_integrity.gd`, `test_airship_flight_log.gd`, `test_mr_flight_log.gd`, `test_native_replay.gd`, `test_flight_reset_transaction.gd` and `test_reset_publication.gd`.

## Player-visible proof

- **HUD.** With an aligned body at 32 m above datum, terrain at 20 m, NED ground velocity (3, 4, −12) m/s and wind (3, 0, 0) m/s, expect 12 m AGL, 5 m/s groundspeed, 13 m/s speed, +12 m/s climb and √160 m/s true airspeed where available, in both unit systems. The quad armed timer is separate from session time. Unknown is not zero.
- **World.** Refactors keep current defaults. For a later quad wind feature select a steady 4 m/s crosswind, 8 m/s and just above 8 m/s: Home, accepted field, physical wind, recorded identity, cues and restart must agree. An unsupported gust or turbulence request shows what was done with it.
- **View and sound.** Put one accepted pose through each FPV mount. Keep quad full roll and tilt, the fixed helicopter mount and plane look limits. Pause, reset and switch while voices play; one listener and one camera own the view. `test_overlay_telemetry.gd`, `test_overlay_units.gd`, `test_helicopter_fpv.gd`, `test_fpv_airplane_routes.gd`, `test_mr_camera.gd`, `test_flight_audio_accepted.gd`
- **Statistics.** Compare P-51 tailwheel supports with the jet's nosewheel. A changed span or support identity makes landing credit unavailable. Verify restored-branch suppression, Workshop exclusions, save generations, historical identifiers and the closed telemetry schema. `test_flight_statistics_eligibility.gd`, `test_flight_statistics_resets.gd`, `test_telemetry_contract.gd`

## Physics change propagation

Run the [native probes](../research/one-engine-physics-2026-12-11.md#reproduce) before the live trials.

**Two kinds of acceptance.** A structural extraction keeps same-backend outputs, state and event bytes, operation order, failure shapes and existing cross-backend tolerances, and explicitly rebinds changed source identities. An intentional new law gets a new version, a documented prediction and domain, an independent reference, convergence checks, physical evidence and replay qualification. Keep them in separate commits. A tolerance-based comparison cannot replace byte equality for a refactor. An old recording selects its compatible implementation or receives the documented compatibility verdict.

| Change under test | Expected response | Control or deliberate error |
| --- | --- | --- |
| One field rectangle in a fixture | A rolling P-51 and an electric truck over the same material get the same source row and surface factor. Repeat with nitro and across the track edge. | Change only an airplane tire parameter: field and truck stay fixed. Reversed overlap precedence must fail. |
| Shared wheel-axis or brake calculation | Compare free roll, touchdown spin-up, braking to rest and reverse on the matched wheel rig, then both real vehicles with their own tire and inertia values. | A helicopter skid has no wheel spin. An inverted spin column, omitted suspension work or doubled reaction must fail its work check. |
| Squared speed at gear and fuselage | Use oblique flow with a nonzero lateral component on both routes. Compare each station with its own original bytes, then total loads and replay, and count calls. | Omitting the lateral term fails both active fixtures. Stowed gear bypasses it. Test the helicopter moment with a nonzero arm. |
| A world sample at fixed air density | Plane, helicopter, quad and blimp agree at one location, epoch and steady wind; compare world vectors, then apply orientation. Use gradients only on admitted routes. | A dry truck gains no force. Double body rotation, or an invalid sample turned into calm air, must fail. |
| The lake bed only | Check truck and plane support, airborne clearance, phase-sensitive contact and domain verdicts under each named law. | In the proposed surface-based model the same water surface keeps the same clearance. Legacy replay keeps the bed-based result. |
| Load order, display rate or observer count | Accepted state and event order match on all five routes with the same seed, checkpoint and tape. | Inject a rejected substep, stale stage cache, extra random draw or duplicate work event, and check rollback, retry and first divergence. |

**Existing suites by boundary**

- **Support and work:** `test_ground_terrain.gd`, `test_ground_support_query.gd`, `test_rcv_airfield_course.gd`, `test_rcv_touchdown.gd`, `test_native_wheel_rows.gd`, `test_wheel_geometry.gd`, `test_wheel_coupling.gd`, `test_normal_compliance.gd`, `test_aircraft_ground_traction.gd`, `test_rcv_passivity.gd`, `test_rcv_suspension.gd`, `test_rcv_nitro_session.gd`
- **State and impacts:** `test_sf_generalized_coordinates.gd`, `test_fuel_mass_reference.gd`, `test_dynamic_mass_contact.gd`, `test_heli_skid_bristles.gd`, `test_mr_controlled_plant.gd`, `test_airship_dynamics.gd`
- **Flow and propulsion:** `test_aero_continuity.gd`, `test_spatial_gear_drag.gd`, `test_spatial_propulsion_flow.gd`, `test_heli_airframe.gd`, `test_heli_aerodynamic_stage.gd`, `test_heli_coupling.gd`, `test_rotor_coupling.gd`, `test_rotor_system.gd`, `test_mr_turtle.gd`, `test_glow_propeller_momentum.gd`, `test_turbine.gd`
- **Weather and water:** `test_spatial_wind_field.gd`, `test_spatial_weather_session.gd`, `test_heli_weather_admission.gd`, `test_helicopter_lake_context.gd`, `test_lake_surface.gd`, `test_lake_ground_contact.gd`

**Numerical checks.** Follow the [numerical change checks](../tools/physics.md#numerical-change-checks), halving the internal interval twice for smooth isolated laws. For discontinuous contact compare event times, impulses, rebound, integrated work and the first changed event. Reject negative normal load, energy creation beyond the fixture's uncertainty, stale geometry and unreported solver refusals. Set tolerances before examining the candidate.

**Handling runs.** Record a rolling takeoff and landing, slow taxi over a seam, braking, a truck jump, skid touchdown, quad ground recovery, a blimp wheel touch and a shoreline transect. Compare stopping distance, wheel spin, yaw, peak load, bounce, rotor thrust and first refusal, with commands, geometry, initial state, mass, evaluator, wind and surface histories captured. Calibrate on one set of speeds and surfaces and evaluate on held-out runs. Without experimental data, report software consistency only.

**Impact report.** Per change, give law revision, affected bindings and fixtures, unbound routes, observed call counts, first mismatching station and tick, expected physical deltas, controls, exceptions and rollback revision. Coverage comes from actual execution: a declared consumer with zero calls proves nothing. Report the [four-wheel comparison](../research/one-engine-boundaries-2026-12-11.md#four-loaded-wheels), with moderate combined slip and an isolated lateral change, separately from production approval.

## Campaign and platform checks

Preview these [GOD TEST](../../tools/godtest/README.md) scenarios from the checkout root, then omit `--dry-run` on the configured host.

```sh
./tools/godtest/godtest campaign mustang-pass helicopter-hover drone-hover blimp-cruise bisonte-drive nitro-drive porter-pass --dry-run
```

- Verify every phase and the return to Home. The trucks must drive and brake, and the blimp must clear terrain. The Mustang pass does not test retraction on the runway; add the runway, race, transition, failure and device tests above.
- GOD TEST uses the debug bridge, which release templates disable. On the release executable repeat the affected Home, switch, restore and exit journeys with package checks or a recorded manual run, noting executable hash and backend. [Exported-session limits](../../tools/debug/README.md)
- The hovers target 1.2 m and 1.5 m with the guide's five-second hold, drift and speed limits. The default X-Cell hover is on Club Field with its lake, so record terrain identity and backend. Use `OPENRC_LAKE=off` for a dry comparison. The marker `NK3_NATIVE_HELICOPTER_NATIVE verdict=pass` covers eight dry tapes; the [route test](../../app/tests/test_native_helicopter_route.gd) covers both lake settings. A green fallback test qualifies only the fallback. [Lake selection](../../app/render/lake/lake_world.gd) · [Admission](../../app/sim/helicopter_flight_session.gd)

**ONE-7c package test.** Start with an electric truck and switch to an airplane in one process; reverse the order in a second cold process. On supported Windows and Linux packages observe one verified library load and real answers from both entry points. Repeat with stale automatic registration, and with a descriptor-selected binary that differs from the receipt while an unused candidate matches: both must refuse native. Exercise each platform's documented fallback, then restore the previous installation in a fresh process and run its original smoke.

**Shared optimizations.** Follow the [measurement protocol](global-performance-visual-quality.md#baseline-protocol) and pair baseline and candidate on every OS for which a gain is claimed. A platform-only optimization sits behind the capability check that selects it; test its fallback. [Apple Silicon](apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets) · [Multicore](multicore-performance.md)

| Target | Discriminating check |
| --- | --- |
| Linux x86-64 | The affected package and actual renderer. For graphics work covering integrated GPUs include PRIMIS on Compatibility at verified 1080p with separate cold and warm caches. [Low-end GPU plan](low-end-gpu-performance.md) |
| Windows x86-64 | The downloaded package on Windows. Establish the [geometry parity baseline](#first-implementation-baseline--12-december-2026) before a shared terrain cutover. For frame pacing repeat the maneuver on an idle desktop at verified 1080p. [Delivery gates](../DESKTOP-DELIVERY-PLAN.md) |
| macOS | Both load orders in the verified ARM64 editor, the reference route in the universal ZIP and unexpected preregistration in a cold editor process. A locally prepared native app has its own package identity. For graphics separate Intel and Apple Silicon and record output, drawable and internal 3D pixels. Exercise MetalFX and its fallback when reconstruction changes. [Ground evaluator](../../research/rc-monster-truck/native/README.md) · [Apple routes](apple-silicon-performance.md#display-graphics-and-physics-routes) · [MetalFX](apple-metalfx.md) |

The [five-family M1 comparison](../research/god-test/2026-12-12-m1-vehicle-loading.md) shows why each row needs its own result: peak loading frames fell on the three newly staged routes, yet the Bisonte reached Ready later and the Stik and helicopter had lower motion 1% lows. It was one uncontrolled pair per family.

| Evidence lane | Minimum acceptance |
| --- | --- |
| Reference and native | On an eligible airplane run one tape three ways: GDScript stage and driver, C++ stage with the native tick driver off, and C++ whole tick. `test_native_tick_driver.gd` compares the last two; keep `test_native_tick_context.gd`. Compare committed state and ordered events on every tick and keep each backend's checkpoint identity. Count C++ attempts, answers and committed ticks inside the native path, because a wrapped stage changes [driver eligibility](../../app/sim/simulation.gd). Zero successful answers is no coverage. |
| Platform and packaging | Windows and Linux x86-64, macOS ARM64 and the remaining supported reference configurations on real targets. Validate source and exported packages separately, with missing and stale sidecars, in supported and refused configurations. |
| Rendered and device | 1920×1080 first, native Retina pixels on Apple Silicon. Record requested and actual dimensions, renderer, driver, quality, controller and audio device. |
| Performance | Use the [NK gate](native-kernel-roadmap.md#admission-rule) and [ledger method](../../research/native-kernel/ledger/README.md), adding input-to-accepted-tick time, allocations and retained memory. A repeated slowdown beyond noise blocks adoption. An inconclusive result supports no gain. |

## Release and rollback

Store one receipt per change: source, test roster, expected and observed results, first mismatch, exclusions, actual coverage, code ownership before and after, evidence path, verdict and rollback commit. Distinguish pass, fail, incomplete and unsupported. A missing mandatory row blocks that promotion. Report software, calibrated physics, pilot sign-off and hardware performance separately.

1. Add the switch at preparation only and run both paths on identical fixtures. A new reader recognizes every supported old format before new writes are enabled. Owners never change in the middle of a tick, a save or a live flight.
2. If a check fails, stop adoption for that route and keep the evidence. Return to the old binding on the next clean launch or revert the isolated change. Preserve original data, pending writes and logs under their original codecs, and never resume a checkpoint under a different backend.
3. Enable the new default for the qualified family, then rerun affected consumers, the mixed campaign and required CI on the integrated candidate. Test a downgrade on copies of both generations of user data: the old build opens the new data, then the new build reopens it. Require the documented compatible result or a read-only refusal, with newer data and pending writes recoverable. If the old writer cannot protect the new format, use a separate versioned destination.
4. Delete the previous body, switch and redundant tests only with equivalent coverage and no production callers, then rerun. Broad simulation edits need the full native and reference suites. Close ONE-9 when every family has a named owner, verified behavior and no remaining bypass.
