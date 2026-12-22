# ONE · When a simulation result becomes final

**Contract for ONE-0e, 3e, 4d and 6d.** 3e is delivered for the quad; 0e is partly captured; 4d and 6d are open. [Step status](one-engine.md#steps) · [Test cases](one-engine-qualification.md#session-publication-and-recovery)

A kernel signal can precede the family's acceptance of a tick, and the loads attached to a new pose can belong to the start of the interval ([numerical example](../research/one-engine-boundaries-2026-12-11.md#tick-experiment)). Recorders, statistics and cues therefore need a result published after the session decides.

## ONE-0e · Capture the current order

The [passive comparison](../../tools/shadows/README.md#passive-session-comparison) covers the Stik (accepted, held, refused, restored, reset and observer fault) and the MT8 (readiness, recovery and a late telemetry refusal with exact rollback). Extend it to the cases below. Capture operation, generation, before and after tick, checkpoint comparison, input row, candidate outcome, family decisions, signals in call order, side effects and refusals. A successful return, a signal and a new physical tick are three separate observations.

| Owner | Where acceptance can diverge | Case still to capture |
| --- | --- | --- |
| [Airplane](../../app/sim/flight_session.gd) · `_on_sim_stepped` | Native bookkeeping, failures and contact decisions run before external listeners. A crash can commit damage before the pause. | A failure that coincides with a landing, and a rejected contact candidate: one final failure state, no impact on rejection. |
| [Helicopter](../../app/sim/helicopter_flight_session.gd) · `_on_stepped` | Advances shaft phase. A mismatch with the preflight body, continuous state or phase pauses an already advanced simulation. | Mutate the pending phase only: committed fault, retained tick, no invented strike, no second integration. |
| [Blimp](../../app/sim/airship/session.gd) · `tick_once` | Checks the kernel fault, appends or flags overflow, evaluates water, obstacle, propeller and hull in that order, then emits `tick_advanced`. It has no tick-delta check. | A driver that makes no progress, terminal water and a full tape. Keep the baseline, then add a progress guard before migration. |
| [Quad](../../app/sim/multirotor/session.gd) · `tick_once` | Checks capacity, race action and one-tick advance, appends the input, handles events and results, then emits `tick_advanced`. | Finish or abort with one result slot left. Paused and refused actions consume no input row. |
| [Truck](../../app/sim/ground_vehicle/session.gd) · `tick_once` | A paused valid sample returns true after observing readiness. While running it checkpoints, steps, validates telemetry and advances damage; either late check can restore. A recording failure after acceptance interrupts recording. `tick_advanced` precedes the event signals. | Damage refusal, failed restore and a bad recording sample. Preserve the requested input and the damage-scaled controls. |

[Simulation](../../app/sim/simulation.gd) emits `events_located` before `stepped`, and can emit a tick-zero sample on initialization or reset. Gameplay observers stay out of the kernel. The truck ignores the return value of its rollback restores, and a restore can change pause and event history, so prove the resulting state before allowing recovery.

## ONE-4d · Publish once at the session boundary

Return a result on the existing driver's stack. The family keeps its commit logic, and old signals keep their order while the new projection is verified. Each side effect has one authoritative path.

1. **Begin.** Capture generation, run, branch revision, operation, prior tick and input sequence. Candidate events stay private. Sample each controller once per its protocol; a readiness sample publishes no flight tick.
2. **Advance and decide.** The driver steps once, and the family finishes everything that can reject the candidate. Damage that affects the next tick, state transitions and race adjudication stay synchronous. Report kernel and session outcomes separately. After an attempted rollback verify physical state, auxiliary memory and dependent ownership, and keep the real pause, interruption and diagnostics.
3. **Seal.** An accepted advance is exactly the next tick. Freeze facts, ordered events, input reference, validity and actual evaluator under `(generation, run, branch, tick, operation sequence, event ordinal)`; a tick number alone is not a durable ID. Distinguish initialization, reset, user restore, same-tick intervention and step. Each accepted intervention gets its own operation sequence at unchanged time. A user rewind increments the branch; private rollback and same-tick state replacement preserve history. Keep the airship offset.
4. **Deliver.** Dispatch the batch in the adapter's established order. Recorder obligations and required evidence failures stay synchronous and visible. Bind optional sinks by generation, honor suppressed notifications, reject stale completions and guard against integrating the same tick again. An agent's step or damage observer can legally restore the player session during [companion delivery](../../app/ai/companions/manager.gd), so recheck generation and branch after each callback. A superseding restore cancels old delivery and credit, marks an interrupted fleet capture incomplete and defers disposal until the callback returns. On an uninterrupted tick, prepare all companions from the common prior snapshot, advance the ready sessions, then import the player's new scenery damage. [Restore cases](../../app/tests/test_companions_restore.gd)
5. **Migrate.** Compare a passive projection with current recordings and notifications, and prove the truck rollback first even though the airplane is the first production adopter. Move one destination at a time and disconnect its old subscription in the same change. Compare legacy bytes, order, eligibility and call counts, then remove the comparison.

| Outcome | Accepted frame | Permitted response |
| --- | --- | --- |
| Ready or held, no advance | None | Update readiness and hold reasons only. |
| Accepted intervention | Same tick, new operation | Keep ordered pit service or manual recovery and its existing recovery sample. No extra integrated tick. |
| Refused, or verified rollback | None | Report the fault and any recording interruption. No new cue, score or accepted row. |
| Restore failed or unknown | Unverified | Stop. Invalidate continuity, keep both receipts and require known-good recovery. No automatic retry. |
| Committed with family fault | Advanced, with explicit invalid channels | Keep state and pause contract. Mark evidence incomplete. No invented clean frame or repeated tick. |
| Accepted, then storage failed | One | Keep the physical outcome. Retry only the pending storage operation where supported. |

## Observations need their own clocks

[Simulation.step](../../app/sim/simulation.gd) obtains `current_loads` at the start of the ordinary stage path with this tick's input, and `_commit_step` stores them beside the accepted endpoint. The [native kernel](../../research/native-kernel/src/nk_kernel.cpp) returns `current.loads` the same way. [Trace](../../app/sim/trace.gd) already separates wind at load time from endpoint wind.

| Quantity | Required origin | Do not infer |
| --- | --- | --- |
| Force, torque, power, wind | Law and station, frame, units, evaluation phase, source tick, local offset and validity | A start reading times elapsed time is an approximation, not an exact impulse or energy. |
| Momentum, charge and work change | Accepted interval, integration rule or state difference, and owner of the contribution | Endpoint current or fuel flow cannot reconstruct an accepted debit. Discrete impulses stay separate from stage forces. |
| State and controller | Accepted tick and branch, sample or hold epoch, reset baseline | A held command does not mean the controller sampled at each RK stage. |
| Incident | Detection method, optional onset bounds, witness time, publication tick, decision ordinal and cause | An endpoint observation gives no exact sub-tick time. Keep unresolved cases. |

Keep `VehicleModel.PROTOCOL_JOINT_INTERVAL_LOCAL` and interval offsets through localization. `t + dt` in an endpoint context can differ from `tick × dt` at publication; keep both original calculations. Reject an unrepresentable event order where the protocol requires it, and never merge distinct events with an arbitrary epsilon. A state-dependent cache needs the same trial state, piece, stage, query, inputs and world revision, and is invalid after a retry, restore or world change.

## ONE-3e · Recover every outstanding write

**Delivered for the quad.** The [scene](../../app/vehicles/multirotor/multirotor_scene.gd) tracks unsaved attempts and the record-book revision separately, retries only what is unacknowledged and offers Stay, Retry or Leave without saving. [AppRoot](../../app/app_root.gd) uses the same decision for Home and window close. [RaceRecords](../../app/vehicles/multirotor/race_records.gd) writes revisioned snapshots. [Recovery test](../../app/tests/test_mr_race_integrity.gd)

Keep these rules in any later change or shared coordinator:

- A retry writes only unacknowledged artifacts and never applies the result to the book again. An older write or acknowledgement cannot replace or clear a newer revision. Writes to one destination are serialized. A read-only or invalid book stays untouched, with its error visible.
- Stay cancels the exit, releases its holds and keeps the scene and unsaved work, even if a save completes later. A new exit request rechecks what is pending. Discard names each unsaved artifact and keeps newer revisions. Cancel and pad reset keep their no-attempt meaning, including eligible lap credit.
- The [quad checkpoint](../../app/sim/multirotor/session.gd) includes pending results, so an older checkpoint can empty the list while book and files keep newer progress. No interactive quad restore exists yet. Before ONE-4b adds one, settle pending attempts and book revisions, or let the player cancel or discard them. Detached replay restores the captured list and publishes nothing to user files. A restored result with an existing publication ID earns no second credit. [Outbox rewind](../../app/tests/test_race_session.gd)
- Input tape policy is separate. At 432,000 ticks the quad pauses before accepting another row, while the blimp keeps flying and flags overflow. A common capacity counter must keep both outcomes and their replay verdicts.

## ONE-6d · Identify what was struck

The [helicopter](../../app/helicopter_main.gd) passes the struck object's kind to the lens effect. The [quad plant](../../app/physics/multirotor/controlled_plant.gd) knows obstacle ID and part, but its session keeps a shorter crash record, and the blimp keeps only a label. Their scenes can then reach the [proximity fallback](../../app/render/lens/lens_stack.gd), which could mistake a spectator beside a fence for the struck object. This is a source-derived risk, not a reproduced defect.

1. Carry proxy ID, kind, struck component and world revision through the private accepted event. Distinguish known ground, known obstacle and unknown. Resolve IDs only against that immutable world. Keep the legacy payload and version any persisted extension.
2. Pass a known kind directly to presentation. Design a neutral cue for unknown causes and review it separately. Gameplay, damage, statistics and camera policy never depend on visual proximity.
3. Reuse signed distances for a box and vertical capsule after comparing both callers. Keep oriented capsules for the quad's [FPV forest](../../app/scenery/fpv_forest.gd): at a horizontal capsule's segment endpoint the distance is `−radius`, and treating it as vertical gives `half_length − radius`. Reject unsupported geometry. Keep the truck's wall budget and each family's broad phase.
4. The blimp's `set_collision_world` checks the header and proxies and compares the supplied identity, but does not recompute the [geometry digest](../../app/scenery/collision_world.gd). Test a changed proxy with the previous identity. If it is accepted, repair the setter separately: verify geometry and query index before any recorder notification, and keep the previous world on refusal.
5. Preserve each family's order. Fixed wing gives qualifying dry ground priority on ties, scenery wins a lake tie and dirt must be strictly earlier. The [helicopter](../../app/physics/rotorcraft/impact_detector.gd) can refuse ambiguous intervals. The blimp checks water first. [Race scoring](../../app/sim/race/race_director.gd) with the nonempty terminal policy voids crossings for the whole terminal tick.
