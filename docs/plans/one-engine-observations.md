# ONE · When a simulation result becomes final

**Implementation contract · Planned.** This extends the [master sequence](one-engine.md#steps). Start with an instrumented truck rejection and a normal airplane tick. Together they disprove two shortcuts that would otherwise spread to all recorders. A kernel signal can precede session acceptance, and the loads attached to a new pose can belong to the start of the interval. [Reproduce the numerical example](../research/one-engine-boundaries-2026-12-11.md#tick-experiment).

## ONE-0e · Capture the current order

SF and each session owner should add a read-only observer in the test harness. Capture operation, generation, before/after tick, checkpoint comparison, input row, candidate outcome, family decisions, signals in call order, side effects and any refusal. Capture suppressed harness paths separately. A successful method return, a signal and a new physical tick are three independent observations.

| Existing owner | Where acceptance can diverge | First test to write |
| --- | --- | --- |
| [Airplane](../../app/sim/flight_session.gd) · `_on_sim_stepped` | Applies native bookkeeping, failure changes and contact decisions before external listeners. A crash can commit damage before pause. | Record a failure coinciding with a landing and a rejected contact candidate. Verify one final failure state and no impact on rejection. |
| [Helicopter](../../app/sim/helicopter_flight_session.gd) · `_on_stepped` | Advances shaft phase. A mismatch with the preflight body, continuous state or phase pauses an already advanced simulation. | Mutate pending phase only. Require a committed fault, retained tick, no fabricated strike and no automatic second integration. |
| [Blimp](../../app/sim/airship/session.gd) · `tick_once` | Checks the kernel fault after stepping, appends or flags overflow, evaluates water, obstacle, prop and hull in priority order, then emits `tick_advanced`. No explicit tick-delta check here. | Exercise a no-progress driver in a harness, terminal water and full tape. Preserve the baseline, then require an explicit progress guard before migration. |
| [Quad](../../app/sim/multirotor/session.gd) · `tick_once` | Checks capacity, race action and one-tick advance, appends the kernel input, handles pending events and results, then emits `tick_advanced`. | Finish or abort with one remaining result slot. Paused and refused actions consume no input row. Check all notifications and the final frame. |
| [Truck](../../app/sim/ground_vehicle/session.gd) · `tick_once` | A valid paused sample returns true after observing neutral readiness. While running it checkpoints, steps, validates telemetry and advances damage. Either late check can trigger restore. Accepted recording failure interrupts recording. `tick_advanced` precedes individual event signals. | Inject telemetry rejection, damage rejection, restore failure and a bad recording sample independently. Preserve requested input and the damage-scaled controls used by the model. |

[Simulation](../../app/sim/simulation.gd) emits `events_located` before `stepped` when there are events. It can also emit a tick-zero sample during initialization or reset. Do not move gameplay observers into the kernel. The truck's rollback calls currently ignore the restore return value. Restore can change pause and event history. Prove the resulting state explicitly before permitting recovery. The [qualification matrix](one-engine-qualification.md#session-publication-and-recovery) defines the cases.

## ONE-4d · Publish once at the session boundary

Introduce a result on the existing driver's stack. The family keeps its own commit logic. Use local typed storage and detached bounded copies for asynchronous readers. Preserve the old public signals and ordering while verifying the new projection. There is one authoritative path for each side effect.

1. **Begin.** Capture the installation generation, run and branch revision, operation, prior tick and input sequence. Keep candidate events private. Sample each controller once according to its protocol. A readiness-only sample can change readiness without publishing a flight tick.
2. **Advance and decide.** The driver steps once. The family completes all work that can reject the candidate. Keep damage that affects the next tick, state transitions and race adjudication synchronous. Report the kernel outcome and the final session outcome separately. On rejection discard scratch data. On attempted rollback verify restoration of physical state, auxiliary memory and dependent ownership. Preserve the real pause, interruption and diagnostic effects.
3. **Seal.** For an accepted advance require exactly the next tick. Freeze facts, ordered events, input reference, validity and actual evaluator. Use `(generation, run, branch, tick, operation sequence, event ordinal)`. Distinguish initialization, reset, user restore, same-tick intervention and step. Give each accepted intervention its own operation sequence even at unchanged time. Increment the branch revision on a user rewind. Private rollback and same-tick state replacement must preserve the existing history. Keep the airship offset. An integer tick alone is not a durable ID.
4. **Deliver.** Dispatch the sealed batch in the adapter's established order. The legacy signal can be a projection of the batch once its comparison passes. Keep synchronous recorder obligations and required evidence failures visible. Bind optional sinks by generation, honor suppressed notifications and reject stale completion callbacks. Prevent reentry into the same driver. Keep [companion scheduling](../../app/ai/companions/manager.gd) synchronous across independent simulations. Prepare every companion from the common prior snapshot, advance the ready sessions, then import the player's new scenery damage. A global reentry guard would block valid companion steps.
5. **Migrate.** First compare a passive projection with current recordings and notifications. Prove the truck rollback case immediately, even while the airplane is the first production adopter. Move one destination at a time and disconnect its previous subscription in the same change. Compare legacy bytes, order, eligibility and actual call counts. Remove the comparison path after qualification.

| Outcome | Accepted physical frame | Permitted response |
| --- | --- | --- |
| Ready or held with no advance | None | Update readiness and hold reasons only. |
| Accepted intervention | Same tick, new operation | Preserve ordered pit service or manual recovery. Allow the existing recovery sample. Consume no extra integrated tick. |
| Refused or verified rollback | None | Report the fault and any recording interruption. Emit zero new physical cues, scores or accepted rows. |
| Restore failed or result unknown | Unverified | Stop. Invalidate continuity, preserve both receipts and require known-good recovery. Never retry automatically. |
| Committed with family fault | Advanced with explicit invalid channels | Preserve state and pause contract. Mark evidence incomplete where required. No fabricated clean frame or repeated tick. |
| Accepted, then storage failed | One accepted frame | Preserve the physical outcome. Retry only the pending storage operation where supported. |

## Observations need their own clocks

[Simulation.step](../../app/sim/simulation.gd) obtains `current_loads` at the start of the ordinary stage path with this tick's input. `_commit_step` stores them beside the accepted endpoint. The [native kernel](../../research/native-kernel/src/nk_kernel.cpp) also returns `current.loads` on the corresponding route. [Trace](../../app/sim/trace.gd) already separates wind at load time from endpoint wind. The truck's six generic load slots are placeholders. Use its own telemetry and the nitro composite's declared phases.

| Quantity | Required origin | Prohibited inference |
| --- | --- | --- |
| Force, torque, power, wind | Law and station, frame, units, evaluation phase, source tick and local offset, validity | A start reading times elapsed time is generally an approximation. Never label it an exact impulse or energy. |
| Momentum, charge and work change | Actual accepted interval, integration rule or state difference, contribution ownership | Endpoint current or fuel flow alone cannot reconstruct an accepted debit. Keep discrete impulses separate from stage forces. |
| State and controller | Accepted tick and branch, sample or hold epoch and any reset baseline | A held command does not imply that the controller sampled at each RK stage. |
| Incident | Detection method, optional onset bounds, witness time, accepted publication tick, decision ordinal and cause | An endpoint observation gives no exact sub-tick time. Preserve unresolved cases. |

Retain `VehicleModel.PROTOCOL_JOINT_INTERVAL_LOCAL` and interval offsets through localization. `t + dt` in an endpoint context can differ from `tick × dt` at publication. Keep the original arithmetic on both paths. Reject an unrepresentable event ordering where the existing protocol requires it. Never merge distinct events with an arbitrary epsilon. Cache a state-dependent result only with its trial state, piece, stage, query, inputs and world revision fixed. Invalidate on retry, restoration and world changes. Reuse state-independent tables freely within their validated scope.

## ONE-3e · Recover every outstanding write

The [quad scene](../../app/vehicles/multirotor/multirotor_scene.gd) calls `save_results`, applies the result to the record book and separately writes that book. `_retry_pending_saves` checks only pending attempts. A successful attempt write and a failed book write can therefore leave a new best only in memory. [Quit enumeration](../../app/app_root.gd) collects flight and truck recorders. Confirm Home, scene replacement and window close independently before changing behavior.

- Extend the existing [trace recovery](../../app/ui/trace_recovery.gd) decision flow with a typed pending-work provider. Preserve the different codecs. Track attempt keys, dirty book revision, immutable snapshot, destination and owner generation separately. A terminal result updates the in-memory book once.
- On Retry, write only unacknowledged artifacts. Never call `RaceRecords.apply` again. Respect read-only or invalid existing books. Keep their errors visible without overwriting them. A completion or discard can clear only the matching revision. An older write must never replace a newer saved book. Serialize writes per destination.
- On Stay, retain the scene, pending work and outstanding exit intent according to the UI contract. On explicit Discard, name each unsaved artifact and retain newer revisions. Home and window close must use the same decision. Preserve the no-attempt semantics of cancel and pad reset, including eligible lap credit.
- Keep input tape policy independent. At 432,000 ticks the quad pauses before accepting another row. The blimp can keep flying and flag overflow on the next row. A common capacity counter must preserve both outcomes and their distinct replay verdicts.

## ONE-6d · Identify what was struck

The [strict quad plant](../../app/physics/multirotor/controlled_plant.gd) can retain obstacle ID and struck part. Its session projects a shorter crash record. The blimp reduces its selected proxy to a label. The [quad](../../app/vehicles/multirotor/multirotor_scene.gd) and [blimp](../../app/vehicles/airship/airship_scene.gd) scenes can reach [lens fallback](../../app/render/lens/lens_stack.gd) with no authoritative kind. A spectator next to a fence can then be mistaken for the struck object. [Helicopter](../../app/helicopter_main.gd) already supplies the kind. This is a source-derived risk.

1. Carry the selected proxy ID, kind, struck component and world revision through the private accepted event where available. Distinguish known ground, known obstacle and unknown. Resolve IDs only against that immutable world. Preserve the legacy payload projection. Version any persisted extension.
2. Pass the known kind directly to presentation. For unknown causes, design an explicit neutral cue and review that behavior change separately. Keep original gameplay, damage, statistics and camera policy independent of visual proximity.
3. Reuse signed distances for a box and vertical capsule after comparing both callers. Keep oriented capsules for the quad's [FPV forest](../../app/scenery/fpv_forest.gd). At a horizontal capsule's segment endpoint the distance is `−radius`. Treating the same segment as vertical gives `half_length − radius`. Reject unsupported geometry. Keep the truck's wall budget and family-specific broad phases.
4. [CollisionWorld](../../app/scenery/collision_world.gd) builds a digest from geometry. The blimp's `set_collision_world` checks the incoming header and proxies, compares the supplied identity to decide recording rollover and copies the data. Test a valid changed proxy with the previous identity. If accepted, repair the setter independently by verifying the geometry and derived query index before any recorder notification. Preserve the previous world on refusal.
5. Preserve adjudication. Fixed wing gives qualifying dry ground priority on ties, scenery wins a lake tie and dirt must be strictly earlier. [Helicopter](../../app/physics/rotorcraft/impact_detector.gd) can refuse ambiguous intervals. The blimp checks water first. [Race scoring](../../app/sim/race/race_director.gd) with the nonempty terminal policy voids crossings for the whole terminal tick. A shared serializer must retain the family's order.

For each packet, roll back by switching the affected installation to its original owner at the next preparation. Keep pending writes and historical files under their original codecs. A rollout never changes owners in the middle of a tick, a save or a live flight.
