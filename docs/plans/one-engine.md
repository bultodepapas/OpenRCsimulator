# One engine: a single vehicle runtime with options

**ONE · Implementation in progress · 12 December 2026**

The Ugly Stik supplies the reference flight for handling and regression. A defect first seen there can belong to an installation, a family, the shared simulator or a desktop backend. Find the owning code and a second real consumer before choosing the scope of a shared fix. The five families already use one simulation kernel. Most of the remaining work is in the code that prepares a vehicle, runs its activity and consumes its results. [Current architecture](../STACK.md#supported-vehicle-paths) · [Adopted decision](../decisions/runtime-lifecycle.md#one-vehicle-runtime-with-family-adapters)

## Consolidated work order

| Existing owner | What the source and retained evidence establish | Next delivery and acceptance |
| --- | --- | --- |
| ONE-1a–d, ONE-7e-a · retain delivered work | Two statistics views share historical labels. Airplane, quad and blimp share ORFL packet framing and short-write handling. Fixed-wing native callers share the deflection layout. Native gear and helicopter drag share ordered squared speed. [Recorded scope and checks](one-engine-qualification.md#first-implementation-baseline--12-december-2026) | Keep the original bytes, fault and dispatch fixtures as regression controls. Shared framing leaves family replay guarantees intact. A shared arithmetic operation still leaves each force law with its owner. |
| ONE-0d → ONE-1e · next terrain change, GP/RCV | Airplane wheels and contact code repeat the rectangle lookup. The truck airfield sampler calls the contact version. [Wheels](../../app/physics/ground_wheels.gd) · [Contact](../../app/physics/ground_contact.gd) · [Truck course](../../app/physics/ground_vehicle/airfield_course.gd) | Capture current row offsets at a runway edge, overlap and catch-all. Use one terrain lookup through both production callers. Compare the same points before/after, preserve empty-table behavior and verify the separate tire responses. [Implementation and native scope](one-engine-physics.md#share-the-surface-first) |
| ONE-0e → ONE-4d · first session baseline, SF/FL | The truck can reject telemetry or damage after the kernel steps. The airplane has a different notification order. [Session observations](one-engine-observations.md#one-0e--capture-the-current-order) | Capture an accepted airplane tick, an accepted truck tick and a late truck refusal now. Check state, tick, event order and recorder output. Before switching durable consumers, inject restore failure and verify the final outcome. |
| AS-06–18 / ONE-2, ONE-8 · prepare equipment once | Flight and Workshop already share the aircraft module classifier. Home's roster groups airplanes and helicopters under one display category. Model-specific lookups still appear in audio. [Delivered AS scope and open work](aircraft-standardization.md#current-foundation-and-remaining-scope) · [Home roster](../../app/app_state/vehicle_roster.gd) | ONE owns runtime resolution. AS owns the schema, generated bindings and its distinct-model onboarding trial. Bind the P-51 and Corsair blade counts once for the bank and live audio. Preserve renamed-model behavior, hidden installations, saved aliases and preview-only admission. [AS onboarding gate](aircraft-standardization.md#implementation-sequence) |
| ONE-2 → ONE-4a/5/6a · first player-facing change, UI/D6 | Airplane and helicopter share Pause. The blimp owns a separate Resume handler and checks yaw and throttle. [Existing handlers and adoption sequence](#shared-presentation-and-world) | Use the shared recovery decision in the blimp menu. Exercise device loss, replacement and explicit Resume through both menus. Then adopt the quad and ground controls with their arming rules. |
| ONE-3e → live quad restore and retirement · FL/DR | Saving a race attempt and crediting the local record book are separate writes. The attempt can reach disk while the book write still needs recovery. [Outstanding writes](one-engine-observations.md#one-3e--recover-every-outstanding-write) | Fail the second write, request exit and retry. Preserve the attempt and award credit once. Pass this case before replacing the quad's live restore or removing its scene. |
| ONE-7, ONE-9 · native and desktop delivery, NK/DT | Aircraft and ground still build separate C++ artifacts. Source-editor and release coverage differ by family and OS. [Native cutover](one-engine-propulsion.md#native-cutover) | Cover the shared include inputs in both receipts before moving headers. Qualify the actual loaded route, original recordings and vehicle switches on each advertised package before retiring a builder or fallback switch. [Platform checks and rollback](one-engine-qualification.md#campaign-and-platform-checks) |

The terrain and session baselines can start independently. The [substep dependencies](#dependency-and-adoption-order) govern adoption. The [roadmap](../../ROADMAP.md#execution-order-and-release-gates) owns priority, including the pilot flight. The four ONE specifications below own their detailed contracts. Link overlapping proposals to the existing step and carry unique evidence and open acceptance to its owner before retiring superseded text. [Plan retirement procedure](../DOCUMENTATION.md#retire-a-plan)

| If you are changing… | Open |
| --- | --- |
| A feature, model-specific exception or family boundary | [Decision test](#decision) and [runtime contract](#target) |
| Wheels, suspension, forces, wind, water or aerodynamics | [Shared physics and execution order](one-engine-physics.md) · [Change propagation tests](one-engine-qualification.md#physics-change-propagation) |
| Engines, motors, batteries, fuel or C++ routing | [Powertrain and native bindings](one-engine-propulsion.md) |
| Loaders, world setup or source hashes | [Remove two dependencies](#one-1f--isolate-loaders-and-world-setup) · [Evidence scopes](../research/one-engine-boundaries-2026-12-11.md#which-edits-change-evidence) |
| Tick consumers, incidents or unsaved results | [Session acceptance and delivery](one-engine-observations.md) |
| A migration, replay, input device or release gate | [Conformance and acceptance](one-engine-qualification.md) |
| A performance change first measured on one desktop | [Common workload and budgets](global-performance-visual-quality.md#baseline-protocol) · [Multicore experiments](multicore-performance.md) · [Desktop delivery](../DESKTOP-DELIVERY-PLAN.md) · [Apple Silicon qualification](apple-silicon-performance.md) |
| A previous branch, old failure or inventory count | [Source audit, PR reconciliation and reproducer](../research/one-engine-2026-12-11.md) |

## What is fragmented today

[Simulation](../../app/sim/simulation.gd) already advances one installed [VehicleModel](../../app/sim/vehicle_model.gd) per simulation at 240 Hz in float64. Each family still assembles and runs a different game around that contract. A new feature can reach the Mustang and miss the quad even when both need exactly the same behavior.

| Example on the reviewed main | Shared owner after migration | Difference that must survive |
| --- | --- | --- |
| The [audio bank](../../app/audio/powertrain_audio.gd) and [live sound](../../app/audio/flight_audio.gd) independently decide propeller blade count. | One prepared installation supplies both consumers. | P-51 and Corsair have four and three blades respectively. A jet has no propeller blade-pass cue. |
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

Choose witnesses by what they exercise. Use a second airplane for a fixed-wing capability, a ground vehicle for a shared runway query, and the blimp for a recovery action also used in flight. Retain Stik-specific geometry, measured parameters, old save identifiers and qualified flight cards with their respective owners. For example, the [direct approach exercise](../../app/main.gd) admits the default Stik on its reference runway. Extending that exercise to another aircraft requires its own start and handling evidence.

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

The table defines target guarantees. Test [late airship refusal](../research/one-engine-2026-12-11.md#transaction-hazards-found-during-review) before relying on complete rollback. The current fixed-wing ORFL recorder closes after physical reset commit. Airship and quad can notify recorders before a later refusal. First preserve and test each sequence. Move irreversible notifications behind a validated commit in a separate family-owned behavior change. Inject a failure on each side of commit and verify recording continuity and recovery. A refused physical reset alone says nothing about recording continuity.

One dispatcher owns the meaning of UI actions across keyboard, gamepad and radio. It consumes an action once, including remapped edges. Verify role selection and calibration before conditioning. Keep gamepad first-valid-poll behavior, radio evidence and center requirements, family arming, trim, rates and mixing with their qualified owners. Preserve a valid Fly or restart as explicit intent where already allowed. The [acceptance matrix](one-engine-qualification.md#controls-and-recovery) specifies the negative cases.

### Shared presentation and world

Use one view of what the installed vehicle supports and a separate view of what is available right now. Menus, hints and controls derive from the same decisions. Show the specific hold and recovery action. Use one units formatter. Standardize pause and reset effects, origin conversion, camera ownership, voice cleanup, contact timestamps, recording status and failure reasons. Render from detached snapshots. Preserve specialized rotor, gear, fuel, OSD and race instruments.

Bind the field revision, collision geometry, lake, terrain, wind, atmosphere and clock once per installation. Contact adapters retain wheels, skids, hull, gate and tire responses. Resolve any damage that can reject a tick or change the next input inside the session. Publish the resulting incident once to sound, visuals, records and eligible statistics. A cosmetic switch, changing FPS or hiding a widget must leave accepted physics unchanged. Keep physically unsupported combinations explicit in Home and on direct launches.

For ONE-6c, share immutable source meshes and textures across Home, Workshop and the active vehicle. Reuse a derived mesh only when all its build inputs match, including geometry, paint, transform and detail level where used. Keep mutable materials, control poses and audio voices per instance. Open two Twin Porters with different liveries. Repainting one must preserve the other's finish and propeller mesh. Repeat the switch and compare retained resources with warmed Home before accepting a cache change. [Godot resource ownership](../STACK.md#godot-runtime-boundaries) · [Vehicle paint checks](../../app/tests/test_vehicle_paint.gd)

**First player-visible proof.** Airplane and helicopter already enter [AppRoot.continue_flight](../../app/app_root.gd) through the same [Pause menu](../../app/ui/pause_menu.gd). Characterize the current explanation, Controls shortcut and keyboard recovery on both. Resolve the block reason and permitted next action once for the command handler and its prompt. Then use that decision in the [blimp's own Resume handler](../../app/vehicles/airship/airship_scene.gd). Require the two independent menus to observe a lost or replaced device and refresh the correct action. The blimp retains its low-throttle and centered-yaw check. Only a valid explicit Resume permits the next tick.

## Steps

The [physics work](one-engine-physics.md#delivery-order) extends these steps with ONE-0d, 1e, 2d, 7e–f, 8e–f and 9d. [Session acceptance](one-engine-observations.md) adds 0e, 4d, 3e and 6d. [Loader isolation](#one-1f--isolate-loaders-and-world-setup) adds 1f. Each substep is a reviewable work packet. Complete its evidence before enabling the migrated path. Use [track owners](../TRACKS.md#simulation-measurement-and-input) and the [verification matrix](one-engine-qualification.md). ONE coordinates existing owners.

| Step and owner | Implementation sequence | Exit condition |
| --- | --- | --- |
| **ONE-0 · SF, FL, QA** | **0a** Pin source, fixtures, identities, before/after captures and existing failures. **0b** Classify the [inventory](../research/one-engine-2026-12-11.md#reproduce-the-baseline) and add a CI ratchet per path, ID and use. **0c** Add refusal, rollback and device-loss witnesses before touching live code. **0d** Record source dependencies and physical baselines. **0e** Capture session decisions and notification order. | Each family has a runnable baseline in its supported format. A new runtime ID use in an already listed file fails. No unsupported replay is marked passed. |
| **ONE-1 · UI-FS, FL, NK** | **1a** Share the historical aircraft label. **1b** Extract the byte-level ORFL transport. **1c** Repair short writes separately. **1d** Share the seven native deflection packet sites and the whole-tick cache's encoding on a miss. Follow the [port instructions](../research/one-engine-2026-12-11.md#port-pr-27-by-behavior). **1e** Share terrain selection. **1f** Remove loader dependencies and duplicated preparation. | Two label consumers, three log writers and eight deflection packet sites use one body per operation. Streamed blocks and native fast paths remain intact. |
| **ONE-2 · AS, SF, UI** | **2a** Build a validated descriptor alongside the existing lookup. **2b** Diff all stock, hidden, alias, import, trial and refusal cases. **2c** Bind airplane and helicopter adapters, then exercise all families through the same test driver before migrating each. | Home, direct and Workshop resolve the same underlying installation where supported. Keep route-specific permissions. No duplicate family lookup in converted callers. |
| **ONE-3 · FL** | **3a** Share the ORFL envelope reader and strict verdict. **3b** Share save/retry/discard ownership between the two manual traces. **3c** Adopt the truck export and race results through explicit codecs. **3d** Add a versioned helicopter command tape as separately tested functionality. **3e** Track attempt files and pending record-book writes independently. | One recording coordinator and reader dispatch. Legacy files remain readable at their original guarantees. Verify new exact replay before claiming fleet-wide support. |
| **ONE-4 · SF and family owners** | **4a** Extract pause and hold transitions first. **4b** Move prepare, reset and restore with explicit commit results. **4c** Migrate retirement and cancellation. **4d** Publish after family validation. Run 4d before switching consumers. Repeat by family. | One lifecycle owner per migrated route. Fault injection on each side of commit matches the documented outcome. One driver and no leaked owner after switching. |
| **ONE-5 · D6, UI** | **5a** Reproduce historical control cases on today's paths. **5b** Repair confirmed defects individually. **5c** Unify role resolution, binding/conflict checks, release evidence and recovery dispatch. **5d** Validate physical devices. | An enabled assignment reaches its real consumer once. Every refusal names the cause. No held action fires after a route change. |
| **ONE-6 · UI, CAM, HUD, AUD** | **6a** Adopt the recovery message and shared pause menu actions. **6b** Standardize units, time and world observations. **6c** Attach camera, audio, lights, smoke, damage presentation and HUD components from the prepared descriptor. **6d** Carry the winning collision identity to each cue. | The pilot feature changes in one shared owner. Repeated family changes leave one active camera, listener and action route. |
| **ONE-7 · NK, SF, DT** | **7a** Bind the native table at preparation. **7b** Remove rebuilt helicopter context under measurement. **7c** Unify the ground build and receipt chain after parity. **7d** Report reference-only routes, then qualify the quad and blimp C++ candidates separately. **7e–f** Share compatible mechanics across two installed families. | One simulation library per target, one lock and one receipt pipeline. Unsupported routes keep honest reference results. See [native cutover](one-engine-propulsion.md#native-cutover). |
| **ONE-8 · AS and consumers** | **8a** Move blade, bank and mount facts first. **8b** Share source, installation, power and event observations. **8c** Migrate remaining visual, scenario, import and UI decisions. **8d** Generate independently reviewed eligibility tables for statistics, telemetry and native admission. | A second installation and renamed-ID fixture require no new runtime condition. No stock identity or platform permission is inferred from capabilities. |
| **ONE-9 · ONE, QA, DT** | **9a** Remove retired routes and switches. **9b** Compare pre/post inventories and prove eligibility and package parity. **9c** Update [architecture](../STACK.md), track ownership and maintenance checks. | One shared owner per layer, all five families admitted, zero unreviewed identity branches and a passing retirement matrix. |

### Dependency and adoption order

1. Start baseline collection and port preparation together. Each ONE-1 change needs its own ONE-0 witness before landing. Record the 0d identity impact before changing solver inputs. Gate each ONE-2 adapter on its own baseline and relevant ports. Unrelated loader cleanup cannot block a validated adapter.
2. After ONE-2 for a given adapter, run recording, lifecycle, native and data work in parallel on disjoint files. Assign one integrator for `flight_session.gd`, `native_stage.gd`, `app_root.gd` and each shared schema. Serialize edits that alter the same source fingerprint. Rebind evidence on the combined commit.
3. For the session shell, prove a slice on fixed wing, then adopt **helicopter → airship → multirotor → ground**. The helicopter shares the aircraft route. The small airship exposes assumptions about conventional controls. The quad adds sampled feedback and atomic race state. Adopt the truck shell using its installed evaluator and verify both its native and reference routes. ONE-7c changes the ground artifact independently, with separate ABI, installer and package tests. Keep all five in regression from day one.
4. Run 0e before 4d. Compare a passive projection during 4a–b, then qualify 4d before changing live recording, statistics or incident consumers. Codecs, read-only comparisons and 3e recovery tests can start immediately. Adopt 3e before switching the live quad restore in 4b or retiring its scene in 4c. Detached replay can continue to restore the recorded outbox. The helicopter's new tape is independent of preserving existing formats.
5. ONE-5 and ONE-6 follow the relevant 4a–b transitions, with ONE-5 action ownership in place before replacing menu handlers. Require 4d for 6d. ONE-9 waits for every migrated route, including removal of the old subscriptions.

### ONE-1f · Isolate loaders and world setup

AS, SF, RCV, DR and BL should split the following changes into independent reviews. Capture the [original graph and evidence keys](../research/one-engine-boundaries-2026-12-11.md#two-dependencies-worth-removing) first. Keep the environment as the common query interface.

| Change | Preserve | Proof before deletion |
| --- | --- | --- |
| Move `course_road` construction into the [truck session](../../app/sim/ground_vehicle/session.gd), where both course providers are already bound. Supply the callable to [SimEnvironment](../../app/sim/environment.gd). | Airfield and standard dispatch, sampler lifetime, overlays, field identity and restore. The public airfield sampler observes caller edits. Session staging requests a frozen airfield copy with an optional prepared C++ context. The practice-course support-altitude comparison uses its own copy. | Compare live and frozen samplers at seams, off track, after caller mutation and after restore, including refused or absent native geometry. Migrate the test callers too. No flight session needs the truck providers through this factory. |
| Extract [AircraftData._q](../../app/physics/aircraft_data.gd) into a pure reader below aircraft and [surface validation](../../app/physics/ground_surfaces.gd). Preserve the legacy wrapper where callers still need it. | Field paths, units, ordered provenance and diagnostics. Missing or nonnumeric values can return null. A wrong unit, kind or bound can append errors while still returning a number. The caller must still reject errors. | Golden-test valid, missing, malformed and multiple bad fields. Preserve friction 0.05–1, rolling 0.5–20 and airframe friction 0.05–1.2, including exact edges. The surface reader must have no import of aircraft data. |
| Share the identical `_install_lake` in the quad and blimp preparation paths. | Empty option removal, validation order, geometry identity recomputation, error strings, deep copy and private candidate lifetime. | Try empty, wrong type, invalid definition, stale digest and mutation after success. Compare replay options and prior active context after a refusal. Keep airplane hull refresh, automatic Mac restrictions and helicopter pause and start guards. |

Next, remove private calls to [WheelProfiles._validate_quantity](../../app/physics/wheel_profiles.gd) from [actuators](../../app/physics/control_actuators.gd), [normal compliance](../../app/physics/normal_compliance.gd), [traction](../../app/physics/aircraft_ground_traction.gd) and [ground profile](../../app/physics/aircraft_ground_profile.gd). Provide a separate strict scalar entry point in the same neutral reader. This contract rejects extra keys and reports multiple missing keys. Keep wheel bounds, brake specifications, profile aliases and registry lookup in their owner. [Blimp](../../app/physics/airship/airship_data.gd) accepts different provenance names and [battery](../../app/physics/battery/battery_data.gd) has minimum vector sizes. Keep their schema decisions local. The graph experiment models only the first two rows.

Require removed imports, unchanged normalized outputs and ordered errors, measured script loads and requalified evidence where applicable. Revert a failing extraction independently. A lower script count alone cannot pass the change.

### Consolidation beyond vehicle sessions

PR 27 also found repeated decisions in the shell, authoring tools and delivery pipeline. Use the existing track for each change. When two callers already share an owner, close the finding with their source paths and a regression case. The [original U01–U10 and R01–R17 inventory](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/docs/plans/vehicle-runtime-consolidation.md#11-unified-consolidation-backlog-by-surviving-authority) supplies the individual cases.

| When and who | Work and proof |
| --- | --- |
| ONE-2 / ONE-5 · UI, D6 | Follow Home and direct launch through the actual route selector and controller service. Exercise two device roles, a stale selection and a held action across replacement. Compare Keep, Revert and restart with the startup reader after a failed display settings save. [Home loading](home-to-flight-loading.md) · [Controller service](../../app/input/controller_service.gd) · [Display preferences](../../app/app_state/display_preferences.gd) |
| ONE-2 / ONE-8 · AS, AC, AE | Share validated installation identity between Creator, Workshop and flight. Check preview-only content, an alias and a flight-qualified revision. For shared preview bounds, preserve traversal and refusal for an empty model. Cancel an import or thumbnail request during replacement, drain pending jobs and reject a late result against the new generation. Keep overlay proof versions with their registry. [Creator](aircraft-creator.md) · [Workshop](../AIRCRAFT-WORKSHOP.md) · [Overlay registry](../../app/aircraft/model_overlay_registry.gd) |
| ONE-6 · VQ, SC, AUD | Reuse Godot's MultiMesh, scene lifecycle and accepted presentation clock for scenery and effects. First compare hidden, paused and reactivated views. Birds already batch instances and settle transitions when the clock stops. Preserve this behavior, independent quality controls, and one listener and camera on every switch. Price any additional C++ buffer preparation on two real consumers with matched captures, upload counts and frame times. [Birds](../../app/scenery/birds.gd) · [Meadow](grass-quality.md) · [Display qualification](one-engine-qualification.md#campaign-and-platform-checks) |
| ONE-7 / ONE-9 · NK, DT, GOD | Declare shared native qualification cases once and retain an independent required case list. Check actual loaded inputs, executable, platform and terminal result. Remove a required case or change a loaded helper on a disposable checkout and require the verifier to fail. Keep existing CI coverage until the replacement runs both routes. [CI inventory](release-ci-efficiency.md#one-inventory-existing-runners) · [Native qualification](native-kernel-roadmap.md#qualification) |
| ONE-8 / ONE-9 · statistics, TELEM | Share accepted observations and display labels. Retain stored identities, consent and the wire schema under their respective owners. Round-trip a historical ID and exercise a boundary value through client, receiver and rollup before removing a duplicated classification. [Statistics storage and history](../FLIGHT-STATISTICS.md) · [Telemetry contract](telemetry/data-contract.md) |

## Rules for every step

- Preserve the [kernel transaction](../STACK.md#boundaries-and-data-flow), numerical order, source identity checks, event ordering, existing saves and approved backend behavior. Refactors, behavior repairs and new physical models land separately.
- A shared service must remove a duplicated decision in two real consumers in the same or next change. The packet and label ports are narrower within-domain cleanups. Moving a factory back to its sole caller removes an unnecessary shared dependency. It creates no service. Two airplane adapters alone do not count as two vehicle families.
- Use a temporary installation-time switch for each risky path, never a hot swap in flight. Keep the old implementation callable until the [rollback gate](one-engine-qualification.md#release-and-rollback) passes. Delete switch and old body together. After two landed steps, review each open switch against its missing evidence and name the owner of the next check.
- Report deleted and added lines including moved helpers, old call sites removed, remaining exceptions, actual backend and untested coverage. Tests and evidence are tracked separately. No success through file splitting.

## What stays per family

The family owns its validated section, composition, specialist laws, control mixing, start geometry, state layout, specialized instruments and physical qualification. Airframe IDs remain valid for source assets, data derivation, provenance and validation. Runtime policy belongs to the shared track. Future gliders, EDF installations and other vehicles use existing families when their model contract fits. New families pass the same adapter suite.

## Relation to pull request 27

[PR 27](https://github.com/bultodepapas/OpenRCsimulator/pull/27) supplied the label, packet and native-control extractions, control witnesses and forty proposed acceptance cases. Its VRC schedule is historical. The [original December proposal](https://github.com/bultodepapas/OpenRCsimulator/tree/2edd641c59bd7f07929f3d968c26d643fed24718), [branch reconciliation](../research/one-engine-2026-12-11.md#branch-decisions) and [adversarial review](../research/one-engine-review-2026-12-12.md) retain the rationale, source revisions and unresolved cases. Use the consolidated work order above for delivery.

## Measures of success

The original inventory below is pinned to `48530df42`. Repeating `python3 research/one-engine/inventory.py bb261c790 --summary` found 233 exact vehicle-ID literals in 67 files outside the two registries across 892 scanned production GDScripts. These counts include valid bindings and admission checks. Classify each touched use before moving it and measure success by the duplicated decisions removed from real callers. Repeat the [scanner](../../research/one-engine/inventory.py) on the candidate.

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

[Runtime ownership and the family adoption order](../decisions/runtime-lifecycle.md#one-vehicle-runtime-with-family-adapters) govern each cutover. Track native support by installation, platform and execution path. Promote the stage or whole-tick path only after its own evidence passes.
