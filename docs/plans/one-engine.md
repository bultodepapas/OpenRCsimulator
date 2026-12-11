# One engine: a single vehicle runtime with options

**ONE · Implementation plan · 11 December 2026**

The [architecture decision](../decisions/runtime-lifecycle.md#one-vehicle-runtime-with-family-adapters) was adopted on 4 December. This revision ties the migration contracts to the source inventory, native experiments and session behavior. Runtime migration, device qualification and performance measurements remain open. The [roadmap](../../ROADMAP.md#execution-order-and-release-gates) owns project priorities.

**Start with ONE-0a and ONE-1a.** Freeze the five families' existing behavior and replace the duplicated statistics label in two consumers. In parallel, prepare the three-recorder packet tests. Put the P-51, X-Cell and ION R5 in the first regression run, even though the quad adopts the lifecycle later.

**Start physics in parallel with ONE-0d.** Capture the [wheel power discrepancy and drag comparisons](../research/one-engine-physics-2026-12-11.md). Pair airplane and truck for contact, and airplane and helicopter for aero. [Delivery order](one-engine-physics.md#delivery-order) separates exact consolidation from physically changed models.

**Add ONE-0e before sharing consumers.** The truck can restore a step after the kernel has signaled it. Publish each result only after the [session's final decision](one-engine-observations.md). Model source dependencies and qualification keys separately. The [latest experiments](../research/one-engine-boundaries-2026-12-11.md) also show where tire and steering responses diverge.

| If you are changing… | Open |
| --- | --- |
| A feature, model-specific exception or family boundary | [Decision test](#decision) and [runtime contract](#target) |
| Wheels, suspension, forces, wind, water or aerodynamics | [Shared physics and execution order](one-engine-physics.md) · [Change propagation tests](one-engine-qualification.md#physics-change-propagation) |
| Engines, motors, batteries, fuel or C++ routing | [Powertrain and native bindings](one-engine-propulsion.md) |
| Loaders, world setup or source hashes | [Remove two dependencies](#one-1f--isolate-loaders-and-world-setup) · [Evidence scopes](../research/one-engine-boundaries-2026-12-11.md#which-edits-change-evidence) |
| Tick consumers, incidents or unsaved results | [Session acceptance and delivery](one-engine-observations.md) |
| A migration, replay, input device or release gate | [Conformance and acceptance](one-engine-qualification.md) |
| A previous branch, old failure or inventory count | [Source audit, PR reconciliation and reproducer](../research/one-engine-2026-12-11.md) |

## What is fragmented today

[Simulation](../../app/sim/simulation.gd) already advances one installed [VehicleModel](../../app/sim/vehicle_model.gd) per simulation at 240 Hz in float64. Each family still assembles and runs a different game around that contract. A new feature can reach the Mustang and miss the quad even when both need exactly the same behavior.

| Example on the reviewed main | Shared owner after migration | Difference that must survive |
| --- | --- | --- |
| The audio bank and live sound independently decide propeller blade count. | One prepared installation supplies both consumers. | P-51 and Corsair have different blades, despite sharing gasoline and retractable gear. |
| Plane and helicopter enter the flight pause flow. The quad opens its own menu. | One action dispatcher, hold policy and player-facing recovery reason. | The helicopter checks collective and drive state. The quad owns arming and race eligibility. |
| A steady wind is admissible to quad physics but absent from the normal launch options. | One supported-options query feeds Home, preparation, world, HUD and replay identity. | The quad admits calm or steady wind through 8 m/s. Enabling the new choice is a separate feature. |
| Four frequently cited recorder scripts omit the airplane manual trace and the truck's separate export. | One recording coordinator, typed payloads and a common reader entry point. | Every legacy format keeps its own completeness and replay contract. |
| One native request can mean stage evaluation, a full eligible integration or a fallback. | One installation result with actual coverage counters and reason. | Native helicopter stages do not establish whole-tick integration. |

## Decision

For every difference ask these questions in order.

1. **Should a player action mean the same thing?** Pause, Continue, restart, save, exit, device loss, display units and failure reporting get one shared policy. The same intent under the same admissible conditions gets one outcome.
2. **Does installed equipment change the answer?** Resolve actual gear, control surfaces, propulsion, camera mounts, lights, energy store and recording support once during preparation. An absent capability is unavailable. An invalid required binding refuses preparation with its field and source.
3. **Does a physical law or control protocol differ?** Bind an existing versioned law through the adapter when the physics matches. Keep a distinct law when the physical relationship differs. A different propeller, fuel quantity or gain belongs in installation data. A new clutch degree of freedom belongs to the physics owner.
4. **Is there only a name or historic exception?** Reproduce it with a second model, classify it and remove the name test. Keep persistent IDs, aliases, signed-off geometry and qualification evidence in their owning tables. Never grant native, statistics, telemetry or Workshop eligibility through resemblance.

**Review rule.** A fix to a shared behavior includes the original failure, an affected second consumer and a negative control. A PR adding a new airframe with an existing capability set changes source data, assets, generated bindings and tests only. A new capability requires a typed contract, absence behavior and at least two consumers before a general-purpose extraction is complete. A genuine one-off law stays with its specialist owner.

## Target

```mermaid
flowchart TD
    Home["Home, direct launch, Workshop"] --> Resolve["Resolve and validate installation"]
    Resolve --> Activity["Shared activity and input gate"]
    Activity --> Session["Shared session and lifecycle"]
    Resolve --> Binding["Family adapter and prepared bindings"]
    Binding --> Session
    Session --> Model["Installed VehicleModel"]
    Model --> Sim["Simulation commit or refusal"]
    Sim --> Decide["Family validation and final outcome"]
    Decide --> Facts["Accepted frame and ordered events"]
    Decide --> Fault["Refusal, rollback or committed fault"]
    Facts --> Log["Recording and evidence"]
    Facts --> View["Camera, HUD, audio and effects"]
    Facts --> Stats["Eligible statistics and telemetry"]
```

Arrows show data flow. `Simulation` invokes the model callbacks. The existing driver for a given session remains its sole tick caller. Autonomous physics processing and explicit stepping must be mutually exclusive. Player, companion, preview and test instances must never share mutable state.

### Resolve once at the entry point

Extend [VehicleRoster](../../app/app_state/vehicle_roster.gd) as the public resolver. Keep the aircraft, truck, blimp and multirotor catalogs as validated data providers. Today `family()` groups helicopters and planes as `aircraft`. Preserve this Home-facing category during the transition. Resolve a separate simulation adapter key from validated model data. Reconcile [AircraftCatalog](../../app/app_state/aircraft_catalog.gd) aliases at lookup and retain the original persisted ID for round trips.

Proposed contract names below describe responsibilities. They do not establish a new engine API.

| Record | Required contents | Lifetime and authority |
| --- | --- | --- |
| Vehicle descriptor v1 | Canonical and requested identity, source kind and revision, Home visibility, family schema and version, adapter version, capability and module references, source hashes, visual bindings | Validated at selection. A technical installation may be resolvable while absent from Home. A preview may be renderable without flight admission. |
| Prepared installation | Exact data/variant, layout, law IDs, state offsets, command order, view profiles, field and weather identity, native plan, eligibility decisions and reasons | Owned by one session generation. Build privately and validate before activation. Never accept method names or executable callbacks from imported data. |
| Live command | Operation, activity and generation, role, connection generation, active profile revision, edge or sample, expected target | Revalidate against current owners immediately before use and again after any yield. A stale command cannot release a hold or act on the replacement flight. |
| Transition result | Operation, target, generation, supported, committed, paused, reason, observer or storage error, outstanding data decision | Issued by the owner of the transaction. Preserve whether the physical state changed even if a subsequent observer failed. |
| Accepted facts | Generation, run, branch, tick, operation sequence, per-channel phase and validity, pose, speeds, power, contacts, ordered events and actual backend | Detached, bounded view after family acceptance. Separate the sample epoch from publication. Reset and restore invalidate interpolation and derived caches. |

At load time, reuse [AircraftModules](../../app/physics/aircraft_modules.gd) and `openrc-aircraft v2` unchanged for fixed wing. Other families retain their own validated sections. Generate the shared envelope from these sources. Reject unknown required versions, ambiguous public lookups, duplicate installation keys or slots, incompatible units, cyclic dependencies and missing required modules. Distinguish [technical variants sharing a model ID](one-engine-propulsion.md#installation-identity-and-preparation) by provider, variant, exact source and revision. Historical IDs remain stable. A missing cosmetic resource may follow its documented fallback. Unknown physics never defaults to a Stik. Imported and Workshop revisions keep separate origin and admission.

### Adapter surface and ownership

Keep the interface small. Compose existing implementations through these six responsibilities. Reject new methods named for airframes.

| Responsibility | Adapter supplies | Shared code owns |
| --- | --- | --- |
| Resolve | Schema validation, supported starts, family capability projection | Catalog lookup, provenance, route and conflict checks |
| Prepare | One model, layout, evaluator bindings, domain and checkpoint validators | Candidate lifetime, generation, activation and rollback |
| Condition | Mapping from calibrated axes and action edges to the declared command layout, readiness predicates | Input ownership, focus, holds, edge consumption, operation ordering |
| Transition | Prepare/validate the family reset, restore or start and report its commit boundary | Re-entry guard, result normalization, save decisions and release order |
| Observe | Final session outcome, typed channel descriptors, ordered events, checkpoint and payload codec, view bindings | Single delivery, common formats, eligibility filtering and cleanup |
| Bind native | Declarative supported entry points, layout and refusal conditions | Build/ABI checks, backend choice, actual coverage, invalidation and diagnostics |

Run resolution, string matching, validation and binding on configuration changes. Use prepared indices and typed float64 buffers for hot paths. Prefer C++ for qualified numerical work. Keep the GDScript reference, transactional owner and UI at their current boundaries while extracting. An adapter must never create a second scheduler, duplicate the entire family session or own a parallel copy of the world.

### Lifecycle and input

| Operation | Required sequence and failure behavior |
| --- | --- |
| Start or switch | Validate route, generation, controller, field and data. Prepare a private candidate. Resolve outstanding saves before retiring the active owner. On cancel, drain pending jobs and detach only candidate listeners. Revalidate after loading. Activate a paused candidate and apply the route's explicit launch policy. |
| Pause or Continue | Acquire independent holds for menu, focus, loading, device and fault as applicable. Release only the hold owned by the request. Check live screen, role, profile, generation, readiness and family predicates. Mask held menu keys and permit the next tick only after all gates pass. A readiness read cannot integrate throttle. |
| Reset or restart | Preserve the old accepted state until physical commit. Track recorder side effects separately. A refusal and a committed reset followed by a publication fault require different receipts. Keep the latter paused on the new state. Never repeat a committed reset as recovery. |
| Restore | Verify schema, installation, field, layout, backend and checkpoint. Restore the family envelope and rebuild its guards. The normal kernel restore emits no step. The airship replay route commits a reset, emits its tick-zero sample and uses an offset. Preserve paused airplane, helicopter and truck restores, the quad’s saved pause flag and the running airship replay restore. Keep any future interactive pause requirement in the live shell, separate from internal replay. |
| Exit or replacement | Stop, save, retry, cancel or explicitly discard the correct recording generation and outstanding race results. Keep the old owner alive on a deferred decision. After retirement release subscriptions, job handles, camera, audio, device role and native bindings exactly once. |

The table defines target guarantees. Test [late airship refusal](../research/one-engine-2026-12-11.md#transaction-hazards-found-during-review) before relying on complete rollback. The current fixed-wing ORFL recorder closes after physical reset commit. Airship and quad can notify recorders before a later refusal. First preserve and test each sequence. Move irreversible notifications behind a validated commit only in a separate behavior change with owner approval and fault injection. A refused physical reset alone says nothing about recording continuity.

One dispatcher owns the meaning of UI actions across keyboard, gamepad and radio. It consumes an action once, including remapped edges. Verify role selection and calibration before conditioning. Keep gamepad first-valid-poll behavior, radio evidence and center requirements, family arming, trim, rates and mixing with their qualified owners. Preserve a valid Fly or restart as explicit intent where already allowed. The [acceptance matrix](one-engine-qualification.md#controls-and-recovery) specifies the negative cases.

### Shared presentation and world

Use one view of what the installed vehicle supports and a separate view of what is available right now. Menus, hints and controls derive from the same decisions. Show the specific hold and recovery action. Use one units formatter. Standardize pause and reset effects, origin conversion, camera ownership, voice cleanup, contact timestamps, recording status and failure reasons. Render from detached snapshots. Preserve specialized rotor, gear, fuel, OSD and race instruments.

Bind the field revision, collision geometry, lake, terrain, wind, atmosphere and clock once per installation. Contact adapters retain wheels, skids, hull, gate and tire responses. Resolve any damage that can reject a tick or change the next input inside the session. Publish the resulting incident once to sound, visuals, records and eligible statistics. A cosmetic switch, changing FPS or hiding a widget must leave accepted physics unchanged. Keep physically unsupported combinations explicit in Home and on direct launches.

**First player-visible proof.** Implement a shared “Why can't I continue?” message for a lost controller. The service returns a reason and a recovery action from the live gate. Each surface renders that result using its normal layout. One wording or policy change should work for every supported family without five scene edits. Test a reconnect with the same device ID and a new generation. The prompt must change when the pilot meets that family's prerequisites. It must never authorize a tick.

## Steps

The [physics work](one-engine-physics.md#delivery-order) extends these steps with ONE-0d, 1e, 2d, 7e–f, 8e–f and 9d. [Session acceptance](one-engine-observations.md) adds 0e, 4d, 3e and 6d. [Loader isolation](#one-1f--isolate-loaders-and-world-setup) adds 1f. Each substep is a reviewable work packet. Complete its evidence before enabling the migrated path. Use [track owners](../TRACKS.md#simulation-measurement-and-input) and the [verification matrix](one-engine-qualification.md). ONE coordinates existing owners.

| Step and owner | Implementation sequence | Exit condition |
| --- | --- | --- |
| **ONE-0 · SF, FL, QA** | **0a** Pin source, fixtures, identities, before/after captures and existing failures. **0b** Classify the [inventory](../research/one-engine-2026-12-11.md#reproduce-the-baseline) and add a CI ratchet per path, ID and use. **0c** Add refusal, rollback and device-loss witnesses before touching live code. **0d** Record source dependencies and physical baselines. **0e** Capture session decisions and notification order. | Each family has a runnable baseline in its supported format. A new runtime ID use in an already listed file fails. No unsupported replay is marked passed. |
| **ONE-1 · UI-FS, FL, NK** | **1a** Share the historical aircraft label. **1b** Extract the byte-level ORFL transport. **1c** Repair short writes separately. **1d** Consolidate the seven deflection packet sites. Follow the [port instructions](../research/one-engine-2026-12-11.md#port-pr-27-by-behavior). **1e** Share terrain selection. **1f** Remove loader dependencies and duplicated preparation. | Two label consumers, three log writers and seven packet sites use one body per operation. Streamed blocks and native fast paths remain intact. |
| **ONE-2 · AS, SF, UI** | **2a** Build a validated descriptor alongside the existing lookup. **2b** Diff all stock, hidden, alias, import, trial and refusal cases. **2c** Bind airplane and helicopter adapters, then exercise all families through the same test driver before migrating each. | Home, direct and Workshop resolve the same underlying installation where supported. Keep route-specific permissions. No duplicate family lookup in converted callers. |
| **ONE-3 · FL** | **3a** Share the ORFL envelope reader and strict verdict. **3b** Share save/retry/discard ownership between the two manual traces. **3c** Adopt the truck export and race results through explicit codecs. **3d** Add a versioned helicopter command tape as separately tested functionality. **3e** Track attempt files and pending record-book writes independently. | One recording coordinator and reader dispatch. Legacy files remain readable at their original guarantees. Verify new exact replay before claiming fleet-wide support. |
| **ONE-4 · SF and family owners** | **4a** Extract pause and hold transitions first. **4b** Move prepare, reset and restore with explicit commit results. **4c** Migrate retirement and cancellation. **4d** Publish after family validation. Run 4d before switching consumers. Repeat by family. | One lifecycle owner per migrated route. Fault injection on each side of commit matches the documented outcome. One driver and no leaked owner after switching. |
| **ONE-5 · D6, UI** | **5a** Reproduce historical control cases on today's paths. **5b** Repair confirmed defects individually. **5c** Unify role resolution, binding/conflict checks, release evidence and recovery dispatch. **5d** Validate physical devices. | An enabled assignment reaches its real consumer once. Every refusal names the cause. No held action fires after a route change. |
| **ONE-6 · UI, CAM, HUD, AUD** | **6a** Adopt the recovery message and shared pause menu actions. **6b** Standardize units, time and world observations. **6c** Attach camera, audio, lights, smoke, damage presentation and HUD components from the prepared descriptor. **6d** Carry the winning collision identity to each cue. | The pilot feature changes in one shared owner. Repeated family changes leave one active camera, listener and action route. |
| **ONE-7 · NK, SF, DT** | **7a** Bind the native table at preparation. **7b** Remove rebuilt helicopter context under measurement. **7c** Unify the ground build and receipt chain after parity. **7d** Expose optional future acceleration through existing gates. | One simulation library per target, one lock and one receipt pipeline. Unsupported routes keep honest reference results. See [native cutover](one-engine-propulsion.md#native-cutover). |
| **ONE-8 · AS and consumers** | **8a** Move blade, bank and mount facts first. **8b** Share source, installation, power and event observations. **8c** Migrate remaining visual, scenario, import and UI decisions. **8d** Generate independently reviewed eligibility tables for statistics, telemetry and native admission. | A second installation and renamed-ID fixture require no new runtime condition. No stock identity or platform permission is inferred from capabilities. |
| **ONE-9 · ONE, QA, DT** | **9a** Remove retired routes and switches. **9b** Compare pre/post inventories and prove eligibility and package parity. **9c** Update [architecture](../STACK.md), track ownership and maintenance checks. | One shared owner per layer, all five families admitted, zero unreviewed identity branches and a passing retirement matrix. |

### Dependency and adoption order

1. Start baseline collection and port preparation together. Each ONE-1 change needs its own ONE-0 witness before landing. Record the 0d identity impact before changing solver inputs. Gate each ONE-2 adapter on its own baseline and relevant ports. Unrelated loader cleanup cannot block a validated adapter.
2. After ONE-2 for a given adapter, run recording, lifecycle, native and data work in parallel on disjoint files. Assign one integrator for `flight_session.gd`, `native_stage.gd`, `app_root.gd` and each shared schema. Serialize edits that alter the same source fingerprint. Rebind evidence on the combined commit.
3. For the session shell, prove a slice on fixed wing, then adopt **helicopter → airship → multirotor → ground**. The helicopter shares the aircraft route. The small airship exposes assumptions about conventional controls. The quad adds sampled feedback and atomic race state. Ground waits for ONE-7c before its final cutover. Keep all five in regression from day one.
4. Run 0e before 4d. Compare a passive projection during 4a–b, then qualify 4d before changing live recording, statistics or incident consumers. Codecs, read-only comparisons and 3e recovery tests can start immediately. Adopt 3e before retiring the quad scene in 4c. The helicopter's new tape is independent of preserving existing formats.
5. ONE-5 and ONE-6 follow the relevant 4a–b transitions, with ONE-5 action ownership in place before replacing menu handlers. Require 4d for 6d. ONE-9 waits for every migrated route, including removal of the old subscriptions.

### ONE-1f · Isolate loaders and world setup

AS, SF, RCV, DR and BL should split the following changes into independent reviews. Capture the [original graph and evidence keys](../research/one-engine-boundaries-2026-12-11.md#two-dependencies-worth-removing) first. Keep the environment as the common query interface.

| Change | Preserve | Proof before deletion |
| --- | --- | --- |
| Move `course_road` construction into the [truck session](../../app/sim/ground_vehicle/session.gd), where both course providers are already bound. Supply the callable to [SimEnvironment](../../app/sim/environment.gd). | Airfield and standard dispatch, defensive copies, sampler lifetime, terrain overlays, `course()`, field identity and checkpoint reconstruction. | Compare both road types at seams, off track, after caller mutation and after restore. Migrate the test caller too. No flight session needs the truck providers through this factory. |
| Extract [AircraftData._q](../../app/physics/aircraft_data.gd) into a pure reader below aircraft and [surface validation](../../app/physics/ground_surfaces.gd). Preserve the legacy wrapper where callers still need it. | Field paths, units, ordered provenance and diagnostics. Missing or nonnumeric values can return null. A wrong unit, kind or bound can append errors while still returning a number. The caller must still reject errors. | Golden-test valid, missing, malformed and multiple bad fields. Preserve friction 0.05–1, rolling 0.5–20 and airframe friction 0.05–1.2, including exact edges. The surface reader must have no import of aircraft data. |
| Share the identical `_install_lake` in the quad and blimp preparation paths. | Empty option removal, validation order, geometry identity recomputation, error strings, deep copy and private candidate lifetime. | Try empty, wrong type, invalid definition, stale digest and mutation after success. Compare replay options and prior active context after a refusal. Keep airplane hull refresh, automatic Mac restrictions and helicopter pause and start guards. |

Next, remove private calls to [WheelProfiles._validate_quantity](../../app/physics/wheel_profiles.gd) from [actuators](../../app/physics/control_actuators.gd), [normal compliance](../../app/physics/normal_compliance.gd), [traction](../../app/physics/aircraft_ground_traction.gd) and [ground profile](../../app/physics/aircraft_ground_profile.gd). Provide a separate strict scalar entry point in the same neutral reader. This contract rejects extra keys and reports multiple missing keys. Keep wheel bounds, brake specifications, profile aliases and registry lookup in their owner. [Blimp](../../app/physics/airship/airship_data.gd) accepts different provenance names and [battery](../../app/physics/battery/battery_data.gd) has minimum vector sizes. Keep their schema decisions local. The graph experiment models only the first two rows.

Require removed imports, unchanged normalized outputs and ordered errors, measured script loads and requalified evidence where applicable. Revert a failing extraction independently. A lower script count alone cannot pass the change.

## Rules for every step

- Preserve the [kernel transaction](../STACK.md#boundaries-and-data-flow), numerical order, source identity checks, event ordering, existing saves and approved backend behavior. Refactors, behavior repairs and new physical models land separately.
- A shared service must remove a duplicated decision in two real consumers in the same or next change. The packet and label ports are narrower within-domain cleanups. Moving a factory back to its sole caller removes an unnecessary shared dependency. It creates no service. Two airplane adapters alone do not count as two vehicle families.
- Use a temporary installation-time switch for each risky path, never a hot swap in flight. Keep the old implementation callable until the [rollback gate](one-engine-qualification.md#release-and-rollback) passes. Delete switch and old body together. A switch surviving two landed steps is a defect.
- Report deleted and added lines including moved helpers, old call sites removed, remaining exceptions, actual backend and untested coverage. Tests and evidence are tracked separately. No success through file splitting.

## What stays per family

The family owns its validated section, composition, specialist laws, control mixing, start geometry, state layout, specialized instruments and physical qualification. Airframe IDs remain valid for source assets, data derivation, provenance and validation. Runtime policy belongs to the shared track. Future gliders, EDF installations and other vehicles use existing families when their model contract fits. New families pass the same adapter suite.

## Relation to pull request 27

[PR 27](https://github.com/bultodepapas/OpenRCsimulator/pull/27) supplies three useful extractions, control witnesses and forty proposed acceptance cases. Its VRC schedule remains historical. ONE owns the delivery order. Use the [commit-pinned reconciliation](../research/one-engine-2026-12-11.md#branch-decisions) before porting code. Leave PR disposition to the maintainers after the three ports have current evidence.

## Measures of success

| Measure | Reviewed baseline | Completion |
| --- | --- | --- |
| Lifecycle and activity owners | Five session entry files, five activity entry files | One session shell and one activity shell with five admitted adapters |
| Session footprint | 13,843 lines in the five entry files | Retain the adopted target below 9,000 lines, counting extracted session helpers too. Correctness gates take precedence. |
| Recording | Three ORFL routes, two manual traces and a separate ground recording path | One coordinator, one reader entry point and versioned codecs with precise verdicts |
| Simulation builds | Aircraft kernel and separate ground evaluator | One build chain per target with explicit coverage by configuration |
| ID coupling | 69 files outside the two main registries contain exact current IDs in the scan | Zero ID-driven runtime policy outside generated bindings and reviewed identity boundaries. Count remaining data and evidence references separately. |
| Shared physical calculations | [Native evidence](../research/one-engine-physics-2026-12-11.md) for wheel kinematics, coupling and drag | A wheel kinematics fix reaches airplane and truck through one implementation. Each traction change reaches the installations that explicitly bind its law. An air-load fix reaches two families. Each has an independent negative control and measured coverage. |
| Session publication | Kernel signals can precede family rollback | No rejected tick reaches a durable consumer. Retried saves cannot create a second attempt or event. |
| Cross-family change | Separate pause surfaces and recovery checks | One policy edit demonstrated across all five families with the fault and recovery tests |

## Risks

The highest risks are a false success after a committed fault, replay identity drift, weakening signed-off admission, duplicate sampling of a controller and loss of unsaved work. Each has a [specific negative test](one-engine-qualification.md). Block the affected slice until its invariant holds. Continue unrelated slices with their own evidence.

## Decisions

The [adopted decision](../decisions/runtime-lifecycle.md#one-vehicle-runtime-with-family-adapters) still governs. This revision makes the existing family replay contracts explicit, separates current evidence from future exact replay, and defines a reproducible baseline for identity references. It changes no live physics, controls, saved data, CI policy or platform eligibility.
