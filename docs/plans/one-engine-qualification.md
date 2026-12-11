# ONE · Conformance and acceptance

[Implementation sequence](one-engine.md#steps) · [Powertrain tests](one-engine-propulsion.md#numerical-reuse-tests) · [Branch evidence](../research/one-engine-2026-12-11.md)

This is the proposed release checklist. Existing tests below are starting points in [app/tests](../../app/tests/). An existing filename does not establish that a new scenario passed. Use [verification scope](../tools/shared.md#verification-scope), the [checked GDScript route](../tools/shared.md#one-godot-script) and the [numerical checks](../tools/physics.md#numerical-change-checks) as applicable.

## Baseline and test driver

1. **Pin both sides.** Record original and candidate commits, dirty and generated inputs, engine, target, artifact/receipt hashes, actual backend, model and layout, field and weather, seed, controller and profile, start, supply mode and effective rates. Freeze the original executable and data needed by exact replay.
2. **Exercise the real boundary.** Drive one proposed parameterized `test_one_vehicle_contract.gd` through a small fixture table. Each fixture constructs its production family adapter, valid data, a deliberately invalid variant, legal starts, a valid and invalid control sequence, a checkpoint, expected outcomes and supported evidence type. Keep expected values independent of the resolver under test.
3. **Capture two traces.** At input, capture raw sample, calibration, shaped command, owner and tick of consumption. At commit, capture tick, ordered events, state, continuous, aux, modes, accepted commands, loads, control memory, pause/hold state, lifecycle result and save generation where defined. Compare the old and new paths offline in clean sessions with the same inputs. Never drive two live writers.
4. **Find the first discrepancy.** Compare declared field bytes and event order, then report the first tick, stage, slot, units and surrounding command/event window. Log storage faults, terminal outcomes and any differences in subscriber order. Hash comparisons alone cannot explain a mismatch. Keep evidence outside the shipping assets.
5. **Prove the oracle.** On disposable copies, swap left/right control lanes, duplicate a callback, send an old-generation Continue, change the backend identity and remove a race action. Each mutation must fail at its intended boundary before trusting the corresponding gate.

### Mandatory cases

| Proposed case | Stimulus | Required result |
| --- | --- | --- |
| ONE-0a / identity | Enumerate all current installations and Home entries, legacy aliases, technical variants, imports and invalid IDs. Clone an eligible descriptor under a synthetic ID in a test-only catalog. | Same supported gameplay decisions under renaming. Preserve raw persisted IDs. The clone gains no telemetry allowlisting, Mac qualification or stock credit. Unknown IDs cannot silently select the default. |
| ONE-2c / invalid preparation | Remove a required component, reverse units, duplicate a slot or change a schema version. Delay a completion until another selection wins. | Reject before activation. Old accepted state and its owners survive. No orphan listener, pending job or duplicate model. |
| ONE-4a / holds | Pause with two independent holds, release in both orders, lose focus and reconnect using a reused device number. | Tick stays frozen until all applicable holds and live gates clear. Exactly one accepted command on the next eligible tick. No stale action. |
| ONE-4b / reset | Trigger a preparation refusal, a publication failure after commit and a reentrant reset callback. Observe save ownership and statistics separately. | Refusal retains the previous physical generation. A committed fault retains the new paused state. No duplicate close, restart credit or success message. Inject late refusal after the airship installs a candidate. Compare the full old model, arrays and field. Repair any violation separately. Record pre-commit side effects. |
| ONE-4b / restore | Alter one checkpoint field, then restore an intact checkpoint. Replay the next compatible inputs. | Invalid restore leaves the existing state untouched. Verify paused airplane, X-Cell and truck restores and both saved quad pause states. Only the airship replay reset here emits a tick-zero sample and resumes with zero inputs. Verify the recorded offset. Test interactive control holds separately from replay. |
| ONE-4c / disposal | Begin recording, force a write failure, attempt to switch, cancel, retry, then confirm a discard with an obsolete generation. | Never lose the current unsaved record. A stale discard fails. One disconnect per retired owner. No duplicate save on retry. |
| ONE-6 / incidence | Produce one contact, bounce, survivable gear-up accident and terminal contact where supported. Toggle presentation and graphics. | Accepted physical and semantic events remain distinct. No duplicate effects or scoring. Preserve state bytes with rendering and audio disabled. |
| ONE-7 / backend | Missing library, stale receipt, wrong architecture, unsupported weather, changed protected field, evaluator fault mid-step | Correct selection/refusal for the requested policy. No native credit on a skip. A failed tick cannot publish a partial result. |
| ONE-8 / eligibility | Change span, support geometry, import origin, consent or package hash independently. | Reject only the affected reviewed claim. Prevent Workshop/unknown ID leakage. A data capability cannot opt into telemetry, native support or statistics. |

Run the switch sequence **P-51 → stock Stik → X-Cell → quad free flight → quad race → blimp → electric truck → nitro truck → P-51** in a single process through Home. Repeat until resource counts stabilize after warmup, with a proposed minimum of 20 cycles for retirement. At each return compare subscriptions, owned nodes, audio voices, input generations, native plans, open files, outstanding jobs and memory against the same warmed Home state. Explain caches separately. A monotonically growing live-owner count blocks retirement. Launching independent processes cannot prove teardown.

## Family fixtures

| Fixture | Required discriminators | Existing checks to extend |
| --- | --- | --- |
| P-51 and F4U | Airborne versus runway gear, downlock, brake routing, gear animation, shaft transient, fuel exhaustion and changing mass properties. A renamed fixture must preserve the four- versus three-blade distinction. | `test_p51_retracts.gd`, `test_p51_ground.gd`, `test_p51_envelope.gd`, `test_shaft_refinement.gd`, `test_liquid_fuel_session.gd` |
| Stik suite, Extra EP, jet, pusher and Twin Porter | Normal/Sport/full, fixed versus finite electrical supply, glow two/four stroke, turbine spool, elevons, supported starts and aggregate twin approximation. Include hidden technical variants outside Home. | `test_aircraft_catalog.gd`, `test_aircraft_modules.gd`, `test_aircraft_propulsion_runtime.gd`, `test_glow_installation.gd`, `test_electric_battery_step.gd`, `test_golden.gd` |
| X-Cell, ground and hover | Collective zero, arm, hold, mode, ramp, load on skids, coast, restart, rejected lake/native combination and checkpoint phase. | `test_heli_lifecycle.gd`, `test_heli_restore_radio.gd`, `test_heli_ground_session.gd`, `test_heli_weather_admission.gd`, `test_native_helicopter_session.gd` |
| ION R5 free and race | Fresh arm edge, held high after reset, pre-expo axes, sampled command held across stages, damped braking, cut and race start. A refused tick advances neither plant nor gate. Crash/depletion precedence survives a simultaneous crossing. | `test_mr_activity.gd`, `test_mr_controlled_plant.gd`, `test_sf_framed_sampled.gd`, `test_mr_electric_bus.gd`, `test_mr_activity_race.gd`, `test_race_session_replay.gd` |
| Blimp, air and ground | Center yaw and low throttle, vectoring, saturated bus, depleted pack, restore, stale UI role and obstacle identity. | `test_airship_session.gd`, `test_airship_dynamics.gd`, `test_airship_collision_recording.gd`, `test_airship_activity.gd` |
| MT8 and Monster Car 2 | Neutral/armed recovery, course, steering, braking, service then recovery on the same tick, nitro clutch/fuel state and separate export. | `test_rcv_session.gd`, `test_rcv_nitro_session.gd`, `test_rcv_recovery_replay.gd`, `test_rcv_activity.gd`, `test_sf_ground_vehicle_kernel.gd` |

## Controls and recovery

The [forty original control cases](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/docs/research/vehicle-system-unification-2026-11-22-control-cases.json) are proposed tests. Preserve the IDs. Record a new result per relevant case and route, with stimulus, observed command and first accepted tick. The [historical witness review](../research/one-engine-2026-12-11.md#five-controls-witnesses) identifies which old assumptions need retesting.

| Cases | Owner and required coverage |
| --- | --- |
| C01–C09 | D6/UI and ONE-4/5. Stale handles, mapping changes, late callbacks, independent holds, verified gamepads, radio evidence, held keys, capture and text input. |
| C10–C14 | DR/BL/D6. Exercise the five historical witnesses before moving their handlers. Fix confirmed failures in isolated commits with red-to-green tests. |
| C15–C20 | D6 and family owners. Apply shaping once, keep quad stick and controller sampling distinct, recover a held fallback, preserve AUX no-command and reject invalid samples. |
| C21–C26 | D6/UI. Verify save, activation, interrupted writes, rollback, direct/trial routes and first post-gap tick. Separate RF loss, USB removal and stationary sticks. |
| C27–C32 | SF/FL/NK. Exercise reset order, tentative detach, advisory status, strict evidence and actual backend. |
| C33–C40 | UI/DT/QA. Exercise gamepad and radio flows, remapped menus, physical devices, latency, lifecycle repetition, packaged builds, accessibility and adversarial sequences. |

Run keyboard, confirmed gamepad and verified transmitter scenarios with neutral, ±half travel and both endpoints where applicable. Check throttle separately for absolute and incremental modes. Test disconnected, hot-plugged, same-number replacement, focus loss, held action, profile edited while paused and simultaneous UI and flight devices. A radio command may need fresh OFF evidence even where a mouse click does not. Preserve existing same-generation verification evidence. Never auto-resume on reconnect.

Compare [interactive Sport](../../app/main.gd) with the [technical full-rate default](../../app/sim/flight_session.gd) deliberately. Normal elevator travel differs between P-51 and Stik. A transmitter may own rates, a gamepad may already apply expo and the quad controller consumes pre-expo inputs. Test `test_controller_conditioning.gd`, `test_controller_pause_recovery.gd`, `test_controller_audit_vehicle_quad.gd`, `test_controller_audit_vehicle_airship.gd`, `test_heli_control_actions.gd` and `test_mr_input.gd`. Replaying conditioned inputs cannot test calibration or a physical device.

## Recording and exactness

The common reader first identifies a bounded container and the payload version, then selects exactly one codec. Reject unknown versions, truncation, checksum failures, invalid sizes and foreign payloads. Legacy traces and partial recovery remain usable within their declared limits. A new format gets separate read/write version tests and original fixtures.

| Existing product | Evidence required before switching | Hard failure or explicit limit |
| --- | --- | --- |
| [Airplane ORFL](../FLIGHT-LOGGING.md) and [manual trace](../../app/sim/recorder.gd) | Replay the complete original on its own matching solver, engine, platform and backend. Test streamed and partial blocks, event-only blocks and trace retries. Use the compatible candidate workflow for changed sources. | A matching prefix, changed solver, candidate run or manual CSV cannot count as exact replay. Preserve all source checks. |
| [Helicopter trace and checkpoint](../HELICOPTER.md#data-recording-and-replay) | Compare 46-column v2 trace, reference v8/native v9 envelopes, rejected restore and deterministic continuation with fresh control evidence. | Existing trace support does not establish durable exact command replay. ONE-3d needs a new versioned command tape, checkpoint, source identity, mode/hold transitions and independent reader. |
| [Quad ORFL](../../app/sim/multirotor/flight_log.gd) | Replay pilot inputs through the controller. Check every body, continuous, aux and mode byte, tick, ordered events and terminal result. Race adds a tenth action channel and lap/phase suffix. | Reject a lost start action, mismatched course, reordered events, changed solver or missing terminal frame. Do not feed recorded motor outputs back into the plant. |
| [Airship ORFL](../../app/sim/airship/flight_log.gd) | Check complete, matching identity, unchanged solver, exact state and continuous rows, crash detail and tick offset. Verify changed-hash negative case even when all rows match. | Require `solver_changed == false` independently of the current verifier's `exact` bit and CLI exit. Repair reporting separately. |
| [Truck](../../app/sim/ground_vehicle/session.gd) | Reapply throttle, steering, brake and reverse with ordered actions. Bind expected tick count and final checkpoint hash to the independent original run. Remove complete tail rows and require a mismatch even if the shortened tape runs to its end. Compare final state and events. Check bounded CSV/JSON export, retry and generation. | Reject incomplete tapes and changed backend. An exported telemetry file alone cannot prove input replay. |

On every affected source change, re-evaluate the [companion admission](../COMPANION-ARCHITECTURE.md) and native receipt dependencies before updating any derived evidence. Never rebind by editing a hash alone. Use `test_flight_log_streamed_blocks.gd`, `test_manual_trace_integrity.gd`, `test_airship_flight_log.gd`, `test_mr_flight_log.gd`, `test_native_replay.gd`, `test_flight_reset_transaction.gd` and `test_reset_publication.gd` for the relevant boundaries.

## Player-visible proof

- **HUD quantities.** Use a synthetic aligned body with altitude 32 m above datum, terrain 20 m above datum, NED ground velocity (3, 4, −12) m/s and wind (3, 0, 0) m/s. Expect 12 m AGL, 5 m/s horizontal groundspeed, 13 m/s speed magnitude, +12 m/s climb and √160 m/s true airspeed where available. Exercise both unit systems. Keep the quad armed timer independent from total session time. Unknown is distinct from zero.
- **World.** Preserve current defaults during a refactor. In a later quad wind feature, select a steady 4 m/s crosswind, then 8 m/s and just above 8 m/s. Check Home, accepted field, physical wind, recorded identity, world cues and restart agree. Verify an unsupported gust or turbulence request shows its actual disposition.
- **View and sound.** Put the same accepted pose through each installed FPV mount. Keep quad full roll and tilt, fixed helicopter mount and plane look limits. Pause, reset and switch while voices play. Exactly one listener and camera own the active view. Exercise `test_overlay_telemetry.gd`, `test_overlay_units.gd`, `test_helicopter_fpv.gd`, `test_fpv_airplane_routes.gd`, `test_mr_camera.gd` and `test_flight_audio_accepted.gd`.
- **Statistics.** Compare the approved P-51 tailwheel supports with the jet's nosewheel supports. Alter span or support identity and require unavailable landing credit. Verify restored-branch suppression, Workshop exclusions, save generations and historical identifiers via `test_flight_statistics_eligibility.gd`, `test_flight_statistics_resets.gd` and `test_telemetry_contract.gd`. Preserve the closed telemetry schema and consent boundary.

## Physics change propagation

Use the [shared physics plan](one-engine-physics.md#delivery-order) and [native probes](../research/one-engine-physics-2026-12-11.md#reproduce) before the live trials below. A passing probe is a starting point. The existing scripts listed here need extensions for the proposed cross-family checks.

**Two kinds of acceptance.** A structural extraction keeps same-backend outputs, state and event bytes, operation order, failure shapes and existing cross-backend tolerances. Explicitly rebind changed source identities. An intentional new law gets a new version, a documented prediction and domain, an independent reference, convergence checks, physical evidence and replay qualification. Keep the two changes in separate commits. An old recording either selects its compatible implementation or receives the documented compatibility verdict.

| Change under test | Consumers and expected response | Control or deliberate error |
| --- | --- | --- |
| Change one field rectangle in a fixture | Put a rolling P-51 and an electric truck over the same material. Confirm source row and surface factor at the actual points. Repeat with nitro and across the track edge. | Change only an airplane tire parameter. The field and truck result stay fixed. Reverse overlap precedence and require a failure. |
| Fix a shared wheel-axis or brake calculation | Compare free roll, spin-up at touchdown, braking to rest and reverse on the matched airplane and truck wheel rig. Then check both real vehicles with their own tire and inertia values. | A helicopter skid has no wheel-spin state. Invert the spin column, omit suspension work or count a reaction twice. The corresponding work check must fail. |
| Change one full-speed drag helper | Require both deployed gear and helicopter fuselage to exercise it. Check blimp gondola once bound. Compare force at each station and moment about a common datum. | Stowed gear and the independent quad component law remain unchanged. Use an oblique flow that separates the formulas. |
| Change a world sample at fixed air density | Evaluate admitted plane, helicopter, quad and blimp fields at the same location, epoch and steady wind. Compare world vectors, then apply each orientation. Exercise spatial gradients only on admitted routes. | A dry truck with no atmospheric load gains no force. Add body rotation twice or silently turn an invalid sample into calm air and require a failure. |
| Move only the lake bed | Check truck and plane support, airborne clearance, phase-sensitive contact and field-domain verdicts separately under each named law. | In the proposed surface-based aerodynamic model the same water surface keeps the same clearance. Preserve the historical bed-based result in legacy replay. |
| Vary load order, display rate or observer count | Repeat all five routes with the same seed, checkpoint and input tape. Match accepted state and event order within each supported replay contract. | Inject a rejected substep, stale stage cache, extra random draw or duplicate work event. Check rollback, retry and first-divergence reports. |

**Run these existing suites by affected boundary.** Use the repository's [test routing](../tools/shared.md#one-godot-script). The production scenarios below extend these tests and require separate receipts.

- **Support and work.** `test_ground_terrain.gd`, `test_ground_support_query.gd`, `test_rcv_airfield_course.gd`, `test_native_wheel_rows.gd`, `test_wheel_geometry.gd`, `test_wheel_coupling.gd`, `test_normal_compliance.gd`, `test_aircraft_ground_traction.gd`, `test_rcv_passivity.gd`, `test_rcv_suspension.gd` and `test_rcv_nitro_session.gd`.
- **State and impacts.** `test_sf_generalized_coordinates.gd`, `test_fuel_mass_reference.gd`, `test_dynamic_mass_contact.gd`, `test_heli_skid_bristles.gd`, `test_mr_controlled_plant.gd` and `test_airship_dynamics.gd`.
- **Flow and propulsion.** `test_aero_continuity.gd`, `test_spatial_gear_drag.gd`, `test_spatial_propulsion_flow.gd`, `test_heli_airframe.gd`, `test_heli_aerodynamic_stage.gd`, `test_heli_coupling.gd`, `test_rotor_coupling.gd`, `test_rotor_system.gd`, `test_mr_turtle.gd`, `test_glow_propeller_momentum.gd` and `test_turbine.gd`.
- **Weather and water.** `test_spatial_wind_field.gd`, `test_spatial_weather_session.gd`, `test_heli_weather_admission.gd`, `test_helicopter_lake_context.gd`, `test_lake_surface.gd` and `test_lake_ground_contact.gd`.

**Numerical and handling checks.** For smooth isolated laws, halve the internal test interval twice at fixed physical duration and compare against an analytic or independently refined solution. Estimate observed order only where the differences exceed roundoff. For discontinuous contact, compare event times, impulses, rebound, integrated work and the first changed event. Keep the production clock and sampled controller times fixed. Reject negative normal load, implausible energy creation outside the fixture's numerical uncertainty, stale geometry or unreported solver refusal. Establish quantitative tolerances from the owning model, data uncertainty and baseline before examining the candidate.

Record a rolling takeoff and landing, low-speed taxi over a seam, braking and a truck jump with suspension travel. Add skid touchdown, quad ground recovery, a blimp wheel touch and a shoreline transect. Compare stopping distance, wheel spin, yaw, peak load, bounce, rotor thrust and first refusal where applicable. Capture commands, geometry, initial state, mass, actual evaluator, wind and surface histories. Calibrate on one set of speeds and surfaces, then evaluate on held-out runs. Without experimental data, report software consistency only.

**Developer handoff.** Generate one impact report per change with law revision, affected bindings and fixtures, unbound routes, observed call counts, first mismatching station and tick, expected physical deltas, negative controls, remaining exceptions and rollback revision. Derive coverage from the active installation and actual execution. A declared consumer with zero calls cannot establish propagation.

## Campaign and platform checks

From the checkout root, preview these [GOD TEST](../../tools/godtest/README.md) scenarios before a live run.

```sh
./tools/godtest/godtest campaign mustang-pass helicopter-hover drone-hover blimp-cruise bisonte-drive nitro-drive porter-pass --dry-run
```

For execution, use the configured host route and omit the dry-run flag. Verify every phase and Home return. The two hovers target 1.2 m and 1.5 m respectively with the guide's five-second hold, drift and speed limits. The trucks must drive and brake and the blimp must clear terrain. The airborne Mustang pass does not test retraction on the runway. Add the separate runway, race, transition, failure and device tests above. Keep proposed physical-course presets separate from the main catalog.

| Evidence lane | Minimum acceptance |
| --- | --- |
| Reference and native | Matching original and candidate fixtures. Require actual library identity and nonzero relevant counters. Check the helicopter stage and eligible airplane whole-tick paths separately. `test_native_tick_context.gd` and `test_native_tick_driver.gd` may skip on missing libraries. |
| Platform and packaging | Verify Windows and Linux x86-64, macOS ARM64 and remaining supported reference configurations on their actual targets. Validate source and exported packages independently, including missing and stale sidecars. Exercise both supported and refused configurations. |
| Rendered and device | Desktop 1920×1080 first, native Retina pixels on Apple Silicon. Record requested and actual dimensions, renderer, driver, quality, controller and audio device. Keep headless and real-device evidence separate. |
| Performance | Retain the [NK gate](native-kernel-roadmap.md#admission-rule) and [ledger method](../../research/native-kernel/ledger/README.md). Compare same-host interleaved runs, include null noise, effective backend, tick batches, p50/p95/p99 frame time, hitches, input-to-accepted-tick time, allocations and retained memory. A repeated slowdown beyond measurement noise blocks adoption. An inconclusive result cannot support a gain. |

## Release and rollback

Store a receipt per change with source, test roster, expected and observed results, first mismatch, exclusions, actual coverage, before/after code ownership, evidence path, verdict and rollback commit. Distinguish pass, fail, incomplete and unsupported. A mandatory missing row blocks the corresponding promotion. Keep software, calibrated physics, pilot sign-off and hardware performance separate.

1. Introduce a switch at preparation only. Keep the old path available and run both configurations against identical fixtures. A new reader must recognize every supported old format before enabling new writes.
2. If a check fails, stop adoption for that route. Keep failed evidence. Reopen with the old binding on the next clean launch or revert the isolated change. Preserve original data and logs. Never resume an incompatible checkpoint under a different backend.
3. Enable the new default for the qualified family. Re-run its affected consumers and the mixed campaign on the integrated candidate, with required CI. Keep an explicit revert path for newly written formats.
4. Delete the previous body, switch and redundant tests only after equivalent coverage exists and no production callers remain. Re-run after deletion. Broad simulation edits require the full applicable native and reference suites. Close ONE-9 only when every family has a named owner, verified behavior and no remaining bypass.
