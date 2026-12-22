# One engine: a single vehicle runtime with options

**ONE · In progress.** The [step table](#steps) holds the status, checked against the code on 22 December 2026.

All vehicle families already run on one [Simulation](../../app/sim/simulation.gd), which steps one installed [VehicleModel](../../app/sim/vehicle_model.gd) at 240 Hz in float64. Each family still prepares its vehicle, runs its activity and reads its results with separate code, so a new feature can reach the airplane and miss the quad. This plan moves that code behind one runtime with family adapters.

[Current architecture](../STACK.md#supported-vehicle-paths) · [Adopted decision](../decisions/runtime-lifecycle.md#one-vehicle-runtime-with-family-adapters) · [Source audit](../research/one-engine-2026-12-11.md)

| If you are changing… | Open |
| --- | --- |
| A feature, model-specific exception or family boundary | [Decision test](#decision) and [target contracts](#target) |
| Wheels, forces, wind, water or aerodynamics | [Shared physics](one-engine-physics.md) |
| Engines, motors, batteries, fuel or native C++ routing | [Powertrain and native bindings](one-engine-propulsion.md) |
| Tick consumers, incidents or unsaved results | [When a result becomes final](one-engine-observations.md) |
| Loaders, world setup or source hashes | [ONE-1f](#one-1f--isolate-loaders-and-world-setup) · [Evidence scopes](../research/one-engine-boundaries-2026-12-11.md#which-edits-change-evidence) |
| A migration, replay, input device or release gate | [Conformance and acceptance](one-engine-qualification.md) |

## Consolidated work order

The [roadmap](../../ROADMAP.md#execution-order-and-release-gates) owns priority. The first two rows can start independently.

| Next work | Why | First delivery |
| --- | --- | --- |
| ONE-0d → ONE-1e · GP, RCV | The same rectangle scan exists in [contact](../../app/physics/ground_contact.gd), [wheels](../../app/physics/ground_wheels.gd), [support](../../app/physics/ground_support.gd) and two native sources. | One terrain lookup with airplane and truck callers. The [runway-edge, overlap, outside and empty-table comparison](../../app/tests/test_rcv_touchdown.gd) already exists. [Scope](one-engine-physics.md#share-the-surface-first) |
| ONE-0e → ONE-4d · SF, FL | A family can reject a tick after the kernel has published it. | Extend the [passive session comparison](../../tools/shadows/README.md#passive-session-comparison) from the Stik and MT8 to the other families, damage refusal and failed restore. [Contract](one-engine-observations.md#one-4d--publish-once-at-the-session-boundary) |
| ONE-2, ONE-8 · AS | [VehicleRoster](../../app/app_state/vehicle_roster.gd) reports helicopters as `aircraft`, and audio still chooses blade counts by model ID in two places. | A validated descriptor beside the existing lookup, then one [installed sound profile](one-engine-propulsion.md#first-two-deliveries). AS-06–18 keep the schema, generated bindings and the [onboarding trial](aircraft-standardization.md#implementation-sequence). |
| ONE-2 → ONE-4a, 5, 6a · UI, D6 | Airplane and helicopter share Pause. The blimp, quad and ground vehicles have their own. | Use one recovery decision in the shared menu and the blimp's. [First player-visible proof](#shared-presentation-and-world) |
| ONE-7, ONE-9 · NK, DT | Aircraft and ground build separate C++ libraries, each with its own loader and receipt. | Cover shared headers in both receipts before moving one. [Native cutover](one-engine-propulsion.md#native-cutover) |

## Decision

For every difference between vehicles, ask these questions in order.

1. **Should a player action mean the same thing?** Pause, Continue, restart, save, exit, device loss, units and failure reporting get one shared policy. The same intent under the same conditions gets the same outcome.
2. **Does installed equipment change the answer?** Resolve gear, control surfaces, propulsion, camera mounts, lights, energy store and recording support once, at preparation. Report an absent capability as unavailable. Refuse preparation for an invalid required binding, and name its field and source.
3. **Does a physical law or control protocol differ?** Bind the existing versioned law when the physics matches, and keep a separate law when the relationship differs. A different propeller, fuel quantity or gain is installation data. A new clutch degree of freedom belongs to the physics owner.
4. **Is there only a name or a historic exception?** Reproduce it with a second model, classify it and remove the name test. Keep persistent IDs, aliases, signed-off geometry and qualification evidence in their own tables. Resemblance never grants native, statistics, telemetry or Workshop eligibility.

**Review rule.** A shared fix includes the original failure, an affected second consumer and a case that must not change. A new airframe with an existing capability set changes only data, assets, generated bindings and tests. A new capability needs a typed contract, defined absence behavior and two consumers before it is extracted as general code. A one-off law stays with its specialist owner.

Choose the second consumer by what it exercises. Extending a Stik-specific exercise, such as the [direct approach](../../app/main.gd), to another aircraft needs that aircraft's own start and handling evidence.

### What stays per family

The family owns its validated data section, composition, specialist laws, control mixing, start geometry, state layout, specialized instruments and physical qualification. Airframe IDs remain valid for source assets, data derivation, provenance and validation. Gliders, EDF installations and other new vehicles use an existing family when its model contract fits. A new family passes the same adapter suite.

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

Each session keeps one tick caller: autonomous physics processing and explicit stepping are mutually exclusive. Player, companion, preview and test instances share no mutable state.

### Records

The names describe responsibilities. They are not an existing API.

| Record | Contents | Lifetime and authority |
| --- | --- | --- |
| Vehicle descriptor v1 | Canonical and requested identity, source kind and revision, Home visibility, family schema and version, adapter version, capability and module references, source hashes, visual bindings | Validated at selection. An installation can resolve while hidden from Home, and a preview can render without flight admission. |
| Prepared installation | Data and variant, layout, law IDs, state offsets, command order, view profiles, field and weather identity, native plan, eligibility decisions with reasons | Owned by one session generation. Built privately and validated before activation. Imported data cannot supply method names or callbacks. |
| Live command | Operation, activity and generation, role, connection generation, profile revision, edge or sample, expected target | Checked against the current owners immediately before use and again after any yield, so a stale command cannot release a hold or act on a replacement flight. |
| Transition result | Operation, target, generation, supported, committed, paused, reason, observer or storage error, outstanding data decision | Issued by the transaction owner. Says whether physical state changed even if an observer failed later. |
| Accepted facts | Generation, run, branch, tick, operation sequence, phase and validity per channel, pose, speeds, power, contacts, ordered events, actual backend | Detached, bounded view after family acceptance. Reset and restore invalidate interpolation and derived caches. |

Extend VehicleRoster as the public resolver and keep the four catalogs as validated data providers. Keep the Home category that groups helicopters with airplanes, and resolve a separate simulation adapter key from model data. Resolve [AircraftCatalog](../../app/app_state/aircraft_catalog.gd) aliases at lookup and keep the original persisted ID for round trips.

Fixed wing reuses [AircraftModules](../../app/physics/aircraft_modules.gd) and `openrc-aircraft v2` unchanged. Other families keep their own validated sections, from which the shared envelope is generated. Reject unknown required versions, ambiguous lookups, duplicate installation keys or slots, incompatible units, cyclic dependencies and missing required modules. Unknown physics never defaults to a Stik; a missing cosmetic resource may use its documented fallback. Technical variants that share a model ID are told apart by [provider, variant, source and revision](one-engine-propulsion.md#installation-identity-and-preparation).

### Adapter surface and ownership

| Responsibility | Adapter supplies | Shared code owns |
| --- | --- | --- |
| Resolve | Schema validation, supported starts, capability projection | Catalog lookup, provenance, route and conflict checks |
| Prepare | One model, layout, evaluator bindings, domain and checkpoint validators | Candidate lifetime, generation, activation and rollback |
| Condition | Mapping from calibrated axes and action edges to the command layout, readiness predicates | Input ownership, focus, holds, edge consumption, operation order |
| Transition | Prepare and validate the family reset, restore or start, and report its commit boundary | Re-entry guard, result normalization, save decisions and release order |
| Observe | Final session outcome, typed channels, ordered events, checkpoint and payload codec, view bindings | Single delivery, common formats, eligibility filtering and cleanup |
| Bind native | Supported entry points, layout and refusal conditions | Build and ABI checks, backend choice, actual coverage, invalidation and diagnostics |

Resolution, string matching and validation run when the configuration changes. Hot paths use prepared indices and typed float64 buffers. An adapter adds no second scheduler, copy of the family session or copy of the world, and no method named for an airframe.

### Lifecycle and input

| Operation | Required sequence and failure behavior |
| --- | --- |
| Start or switch | Validate route, generation, controller, field and data. Prepare a private candidate and settle outstanding saves before retiring the active owner. On cancel, drain pending jobs and detach only the candidate's listeners. Revalidate after loading, activate paused, then apply the route's launch policy. |
| Pause or Continue | Take independent holds for menu, focus, loading, device and fault. A request releases only its own hold. Check live screen, role, profile, generation, readiness and family predicates. Mask held menu keys, and allow the next tick only when every gate passes. Reading readiness cannot integrate throttle. |
| Reset or restart | Keep the old accepted state until the physical commit. Report a refusal differently from a committed reset whose publication failed; the latter stays paused on the new state and is not repeated as recovery. |
| Restore | Verify schema, installation, field, layout, backend and checkpoint, then restore the family envelope and rebuild its guards. A normal kernel restore emits no step. Airship replay instead commits a reset, emits a tick-zero sample and uses an offset. Keep paused airplane, helicopter and truck restores, the quad's saved pause flag and the running airship replay. |
| Exit or replacement | Stop, save, retry, cancel or explicitly discard the correct recording generation and outstanding race results. Keep the old owner alive while a decision is pending. After retirement release subscriptions, jobs, camera, audio, device role and native bindings exactly once. |

These are target guarantees. Two known gaps need a test and a separate repair before a migration relies on rollback:

- [Airship preparation](../../app/sim/airship/session.gd) installs the candidate model, and its reset notifies recorders and overwrites live inputs, before the kernel can refuse. [Hazard record](../research/one-engine-2026-12-11.md#transaction-hazards-found-during-review)
- Airship and quad can notify recorders before a later refusal, while the fixed-wing recorder closes after the physical commit. Preserve and test each order first. Move irreversible notifications behind a validated commit in a separate change, with a failure injected on each side of the commit.

One dispatcher owns the meaning of UI actions across keyboard, gamepad and radio, and consumes each action once, including remapped edges. First-valid-poll behavior, radio evidence and center requirements, arming, trim, rates and mixing stay with their qualified owners. A valid Fly or restart remains explicit intent where it already is. [Negative cases](one-engine-qualification.md#controls-and-recovery)

### Shared presentation and world

- Keep what the installed vehicle supports separate from what is available now. Menus, hints and controls derive from the same decisions and show the specific hold and recovery action.
- Share one [units formatter](../../app/render/overlays/units.gd), pause and reset effects, origin conversion, camera ownership, voice cleanup, contact timestamps, recording status and failure reasons. Keep specialized rotor, gear, fuel, OSD and race instruments.
- Bind field revision, collision geometry, lake, terrain, wind, atmosphere and clock once per installation. Resolve damage that can reject a tick or change the next input inside the session, then publish the incident once.
- Presentation settings, FPS and hidden widgets leave accepted physics unchanged. Home and direct launch both state which physical combinations are unsupported. The quad, for example, admits calm or steady wind [through 8 m/s](../../app/sim/multirotor/session.gd) with no launch option for it; adding one is a separate feature.

**ONE-6c resources.** Share immutable meshes and textures across Home, Workshop and the active vehicle. Reuse a derived mesh only when geometry, paint, transform and detail level all match. Keep mutable materials, control poses and voices per instance. Open two Twin Porters with different liveries: repainting one must preserve the other's finish and propeller mesh. Repeat the switch and compare retained resources with warmed Home. [Resource ownership](../STACK.md#godot-runtime-boundaries) · [Paint checks](../../app/tests/test_vehicle_paint.gd)

**First player-visible proof.** Airplane and helicopter already resume through [AppRoot.continue_flight](../../app/app_root.gd) and the same [Pause menu](../../app/ui/pause_menu.gd). Record their current explanation, Controls shortcut and keyboard recovery. Resolve the block reason and next permitted action once, for both the command handler and its prompt, then use that decision in the [blimp's Resume handler](../../app/vehicles/airship/airship_scene.gd). Both menus must notice a lost or replaced device and refresh the action. The blimp keeps its low-throttle and centered-yaw check, and only a valid explicit Resume permits the next tick. The quad and ground controls follow with their arming rules.

## Steps

Each substep is a reviewable work packet. "Open" means no delivery was found in the code. [Track owners](../TRACKS.md#simulation-measurement-and-input) keep their responsibilities; ONE coordinates them.

| Substep | Scope | Status and evidence |
| --- | --- | --- |
| **ONE-0** · SF, FL, QA | | |
| ONE-0a | Pin source, fixtures, identities, captures and existing failures for each family. | Partly: [recorded Linux baseline](one-engine-qualification.md#first-implementation-baseline--12-december-2026). No shared contract fixture. |
| ONE-0b | Classify the ID inventory and add a CI ratchet per path, ID and use. | Open. The [scanner](../../research/one-engine/inventory.py) exists; CI does not run it. |
| ONE-0c | Add refusal, rollback and device-loss witnesses before touching live code. | Partly: late truck refusal and a Stik observer fault in [observe_session.gd](../../tools/shadows/observe_session.gd). |
| ONE-0d | Record source dependencies and physical baselines. | Partly: [mutation probe](../../research/one-engine/physics_probe.py) in CI and the surface comparison. Both builders still hash only their own directory. |
| ONE-0e | Capture session decisions and notification order. | Partly: Stik and MT8. Helicopter, blimp, quad, damage refusal and restore failure remain. |
| **ONE-1** · UI-FS, FL, NK | | |
| ONE-1a | Share the historical aircraft label. | Delivered: [aircraft_label.gd](../../app/statistics/aircraft_label.gd) |
| ONE-1b | Extract the byte-level ORFL transport. | Delivered: [orfl_packet.gd](../../app/sim/orfl_packet.gd), used by all three writers |
| ONE-1c | Repair short writes. | Delivered: [fault probe](../../app/tests/probe_orfl_packet_write_error.gd) in the suite |
| ONE-1d | Share the native deflection packet and the servo cache's encoding. | Delivered: [stage_config.gd](../../app/sim/native/stage_config.gd), [ABI fixture](../../app/tests/test_native_control_packet.gd) |
| ONE-1e | Share terrain selection. | Open: [five copies](one-engine-physics.md#share-the-surface-first) |
| ONE-1f | Remove loader dependencies and duplicated preparation. | Open: [three changes](#one-1f--isolate-loaders-and-world-setup) |
| **ONE-2** · AS, SF, UI | | |
| ONE-2a | Build a validated descriptor beside the existing lookup. | Open |
| ONE-2b | Compare all stock, hidden, alias, import, trial and refusal cases. | Open |
| ONE-2c | Bind the airplane and helicopter adapters, then run every family through one test driver before migrating it. | Open |
| ONE-2d | Bind [stations, materials, joints and laws](one-engine-physics.md#prepare-once). | Open |
| **ONE-3** · FL | | |
| ONE-3a | Share the ORFL envelope reader and strict verdict. | Partly: the readers share packet parsing. Verdicts are separate. |
| ONE-3b | Share save, retry and discard ownership between the two manual traces. | Mostly: [manual_trace_save.gd](../../app/sim/manual_trace_save.gd) and [trace_recovery.gd](../../app/ui/trace_recovery.gd) serve both. No recording coordinator. |
| ONE-3c | Adopt the truck export and race results through explicit codecs. | Partly: both join the exit decision in [app_root.gd](../../app/app_root.gd). No shared coordinator or codec. |
| ONE-3d | Add a versioned helicopter command tape. | Open |
| ONE-3e | Track attempt files and record-book writes separately. | Delivered: [quad scene](../../app/vehicles/multirotor/multirotor_scene.gd), [race integrity test](../../app/tests/test_mr_race_integrity.gd). [Rule for interactive restore](one-engine-observations.md#one-3e--recover-every-outstanding-write) |
| **ONE-4** · SF and family owners | | |
| ONE-4a | Extract pause and hold transitions. | Open: each session has its own |
| ONE-4b | Move prepare, reset and restore, with explicit commit results. | Open in the sessions. The kernel already has [prepared reset and commit](../../app/sim/simulation.gd). |
| ONE-4c | Migrate retirement and cancellation. | Open |
| ONE-4d | Publish after family validation. | Open: consumers still attach to kernel or family signals. Passive comparison only. |
| **ONE-5** · D6, UI | | |
| ONE-5a | Reproduce the historical control cases on current paths. | Partly: [quad](../../app/tests/test_controller_audit_vehicle_quad.gd) and [blimp](../../app/tests/test_controller_audit_vehicle_airship.gd) audits |
| ONE-5b | Repair confirmed defects individually. | Open |
| ONE-5c | Unify role resolution, conflict checks, release evidence and recovery dispatch. | Open |
| ONE-5d | Validate physical devices. | Open |
| **ONE-6** · UI, CAM, HUD, AUD | | |
| ONE-6a | Adopt the recovery message and shared Pause actions. | Open beyond airplane and helicopter |
| ONE-6b | Standardize units, time and world observations. | Partly: units formatter |
| ONE-6c | Attach camera, audio, lights, smoke, damage and HUD from the prepared descriptor. | Open |
| ONE-6d | Carry the [struck object's identity](one-engine-observations.md#one-6d--identify-what-was-struck) to each cue. | Helicopter only: [helicopter_main.gd](../../app/helicopter_main.gd) |
| **ONE-7** · NK, SF, DT | [Work packets](one-engine-propulsion.md#native-cutover) | |
| ONE-7a | Bind the native table at preparation. | Open: [NativeStage](../../app/sim/native_stage.gd) branches per family and capability |
| ONE-7b | Remove rebuilt helicopter context, under measurement. | Open: the [adapter](../../app/sim/native/helicopter_stage_adapter.gd) rebuilds a dictionary every tick |
| ONE-7c | Unify the ground build and receipts after parity. | Open: two libraries |
| ONE-7d | Report reference-only routes, then qualify quad and blimp C++ separately. | Open: no native code for either |
| ONE-7e | Share compatible [native calculations](one-engine-physics.md#delivery-order). | 7e-a delivered: `squared_speed` in [nk_math.hpp](../../research/native-kernel/src/nk_math.hpp). 7e-b and 7e-c open. |
| ONE-7f | Share contact rows, work checks and solves. | Open |
| **ONE-8** · AS and consumers | | |
| ONE-8a | Move blade, bank and mount facts first. | Open |
| ONE-8b | Share source, installation, power and event observations. | Open |
| ONE-8c | Migrate remaining visual, scenario, import and UI decisions. | Open |
| ONE-8d | Generate reviewed eligibility tables for statistics, telemetry and native admission. | Open |
| ONE-8e | Bind [world queries and wind observations](one-engine-physics.md#wind-air-and-water). | Open |
| ONE-8f | Bind common air loads, rotating systems and work observations. | Open |
| **ONE-9** · ONE, QA, DT | | |
| ONE-9a | Remove retired routes and switches. | Open |
| ONE-9b | Compare inventories and prove eligibility and package parity. | Open |
| ONE-9c | Update [architecture](../STACK.md), track ownership and maintenance checks. | Open |
| ONE-9d | Retire [replaced physics copies](one-engine-physics.md#cost-observability-and-retirement). | Open |

**Exit conditions**

| Step | Complete when |
| --- | --- |
| ONE-0 | Each family has a runnable baseline in its supported format. A new runtime use of an ID fails even in an already listed file. No unsupported replay is marked passed. |
| ONE-1 | Each extracted operation has one body for all its callers. Streamed blocks and native fast paths are intact. |
| ONE-2 | Home, direct launch and Workshop resolve the same installation where supported, with route-specific permissions kept and no duplicate family lookup in converted callers. |
| ONE-3 | One recording coordinator and reader dispatch. Legacy files keep their original guarantees. New exact replay is verified before fleet-wide support is claimed. |
| ONE-4 | One lifecycle owner per migrated route. Fault injection on each side of the commit matches the documented outcome. One driver and no leaked owner after switching. |
| ONE-5 | An enabled assignment reaches its consumer once. Every refusal names its cause. No held action fires after a route change. |
| ONE-6 | A pilot-facing feature changes in one shared owner. Repeated family changes leave one active camera, listener and action route. |
| ONE-7 | One simulation library per target, one lock and one receipt pipeline. Unsupported routes report reference results. |
| ONE-8 | A second installation and a renamed-ID fixture need no new runtime condition. Capabilities do not imply stock identity or platform permission. |
| ONE-9 | One shared owner per layer, all five families admitted, no unreviewed identity branch and a passing retirement matrix. |

### Dependency and adoption order

1. Each ONE-1 change needs its own ONE-0 witness, and its effect on source identities recorded, before it lands. Gate each ONE-2 adapter on its own baseline and relevant ports; unrelated loader cleanup does not block it.
2. After ONE-2 for an adapter, recording, lifecycle, native and data work can run in parallel on separate files. Assign one integrator for `flight_session.gd`, `native_stage.gd`, `app_root.gd` and each shared schema. Serialize edits that change the same source fingerprint, and rebind evidence on the combined commit.
3. Prove the session shell on fixed wing, then adopt **helicopter → airship → multirotor → ground**. The helicopter shares the aircraft route, the airship exposes assumptions about conventional controls, and the quad adds sampled feedback and atomic race state. Verify the truck on both its native and reference routes. ONE-7c proceeds independently. All five stay in regression throughout.
4. Run 0e before 4d. Compare a passive projection during 4a–b, and qualify 4d before changing live recording, statistics or incident consumers. Read-only codecs and comparisons can start now, and the helicopter tape (3d) is independent of existing formats. Settle 3e's pending writes before adding an interactive quad restore in 4b or retiring its scene in 4c.
5. ONE-5 and ONE-6 follow the relevant 4a–b transitions, with ONE-5 action ownership in place before menu handlers are replaced. 6d requires 4d. ONE-9 waits for every migrated route, including removal of the old subscriptions.

Physics uses its own [pairing order](one-engine-physics.md#delivery-order).

### ONE-1f · Isolate loaders and world setup

AS, SF, RCV, DR and BL own three independent reviews. Capture the [original graph and evidence keys](../research/one-engine-boundaries-2026-12-11.md#two-dependencies-worth-removing) first.

| Change | Preserve | Proof before deletion |
| --- | --- | --- |
| Move `course_road` out of [SimEnvironment](../../app/sim/environment.gd). The [truck session](../../app/sim/ground_vehicle/session.gd) already binds both course providers and supplies the callable. The [ground scene](../../app/vehicles/ground/ground_scene.gd) is a third caller, for its render road, and needs the same source. | Airfield and standard dispatch, sampler lifetime, overlays, field identity and restore. The public sampler sees the caller's edits; staging uses a frozen copy with an optional prepared C++ context. The scene's render road is frozen except on Windows, where the native geometry differs from the reference. | Compare live and frozen samplers at seams, off track, after the caller mutates its data and after restore, with refused or absent native geometry. Migrate test callers too. |
| Extract [AircraftData._q](../../app/physics/aircraft_data.gd) into a reader below aircraft and [surface validation](../../app/physics/ground_surfaces.gd). Keep the legacy wrapper while callers need it. | Field paths, units, ordered provenance and diagnostics. A missing or nonnumeric value can return null; a wrong unit, kind or bound can append errors and still return a number, so callers must still reject errors. | Golden-test valid, missing, malformed and multiple bad fields. Preserve friction 0.05–1, rolling 0.5–20 and airframe friction 0.05–1.2, including the exact edges. The surface reader no longer imports aircraft data. |
| Share the identical `_install_lake` of the [quad](../../app/sim/multirotor/session.gd) and [blimp](../../app/sim/airship/session.gd). | Empty option removal, validation order, geometry identity recomputation, error strings, deep copy and private candidate lifetime. | Try empty, wrong type, invalid definition, stale digest and mutation after success. Compare replay options and the prior context after a refusal. Keep airplane hull refresh, automatic Mac restrictions and helicopter pause and start guards. |

Next, give the private [WheelProfiles._validate_quantity](../../app/physics/wheel_profiles.gd) a strict public entry point in the same reader. It rejects extra keys and reports several missing keys. Its outside callers are [actuators](../../app/physics/control_actuators.gd), [normal compliance](../../app/physics/normal_compliance.gd), [traction](../../app/physics/aircraft_ground_traction.gd), [ground profile](../../app/physics/aircraft_ground_profile.gd), `intended_hull_support.gd` and `aircraft_ground_accuracy.gd`. Wheel bounds, brake specifications, aliases and registry lookup stay with wheels. [Blimp](../../app/physics/airship/airship_data.gd) provenance names and [battery](../../app/physics/battery/battery_data.gd) vector sizes stay local.

Accept each change on removed imports, unchanged normalized outputs and ordered errors, measured script loads and requalified evidence. A lower script count alone is not enough. Revert a failing extraction on its own.

### Consolidation beyond vehicle sessions

The [U01–U10 and R01–R17 inventory](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/docs/plans/vehicle-runtime-consolidation.md#11-unified-consolidation-backlog-by-surviving-authority) holds the individual cases. When two callers already share an owner, close the finding with their source paths and a regression case.

| When and who | Work and proof |
| --- | --- |
| ONE-2, ONE-5 · UI, D6 | Follow Home and direct launch through the actual route selector and [controller service](../../app/input/controller_service.gd). Exercise two device roles, a stale selection and a held action across replacement. Compare Keep, Revert and restart with the startup reader after a failed [display settings](../../app/app_state/display_preferences.gd) save. [Home loading](home-to-flight-loading.md) |
| ONE-2, ONE-8 · AS, AC, AE | Share validated installation identity between [Creator](aircraft-creator.md), [Workshop](../AIRCRAFT-WORKSHOP.md) and flight. Check preview-only content, an alias and a flight-qualified revision. Shared preview bounds still refuse an empty model. Cancel an import or thumbnail during replacement, drain pending jobs and reject a late result. Overlay proof versions stay in their [registry](../../app/aircraft/model_overlay_registry.gd). |
| ONE-6 · VQ, SC, AUD | Reuse Godot's MultiMesh, scene lifecycle and accepted presentation clock. Compare hidden, paused and reactivated views first. [Birds](../../app/scenery/birds.gd) already batch and settle when the clock stops; keep that, independent quality controls, and one listener and camera on every switch. Measure any extra C++ buffer preparation on two real consumers with matched captures, upload counts and frame times. [Meadow](grass-quality.md) |
| ONE-7, ONE-9 · NK, DT, GOD | Declare shared native qualification cases once, with an independent list of required cases. Check loaded inputs, executable, platform and terminal result. Removing a required case or changing a loaded helper on a disposable checkout must fail the verifier. Keep current CI coverage until the replacement runs both routes. [CI inventory](release-ci-efficiency.md#one-inventory-existing-runners) · [Native qualification](native-kernel-roadmap.md#qualification) |
| ONE-8, ONE-9 · statistics, TELEM | Share accepted observations and display labels. Stored identities, consent and wire schema stay with their owners. Round-trip a historical ID and a boundary value through client, receiver and rollup before removing a duplicated classification. [Statistics](../FLIGHT-STATISTICS.md) · [Telemetry contract](telemetry/data-contract.md) |

## Rules for every step

- Preserve the [kernel transaction](../STACK.md#boundaries-and-data-flow), numerical order, source identity checks, event order, existing saves and approved backend behavior. Land refactors, behavior repairs and new physical models separately.
- A shared service removes a duplicated decision from two real consumers in the same or the next change. Two airplane adapters do not count as two families. Narrow cleanups within one domain, or moving a factory back to its only caller, are fine but create no shared service.
- Use a temporary installation-time switch for each risky path, never a swap in flight. Keep the old implementation callable until the [rollback gate](one-engine-qualification.md#release-and-rollback) passes, then delete switch and old body together. After two landed steps, review each open switch and name who runs its missing check.
- Report lines added and removed including moved helpers, call sites removed, remaining exceptions, actual backend and untested coverage.
- Link an overlapping proposal to the existing step, and move its unique evidence and open acceptance to the owner before [retiring it](../DOCUMENTATION.md#retire-a-plan).

## Measures of success

Counts come from `python3 research/one-engine/inventory.py HEAD --summary` at `58178a8c9`, against the [pinned baseline](../research/one-engine-2026-12-11.md#reproduce-the-baseline) `48530df42`. They include valid bindings and admission checks, so judge success by duplicated decisions removed from real callers.

| Measure | Baseline → now | Completion |
| --- | --- | --- |
| Lifecycle and activity owners | Five session and five activity files, unchanged | One session shell and one activity shell with five adapters |
| Lines in the five session files | 13,843 → 13,979 | Below 9,000 including extracted session helpers. Correctness gates take precedence. |
| Exact vehicle-ID literals outside the two registries | 239 in 69 files (18 IDs) → 318 in 79 (26 IDs) | No ID-driven runtime policy outside generated bindings and reviewed identity boundaries; data and evidence references counted separately |
| Cross-family proof | One shared native operation | One policy edit shown in all five families. A wheel-kinematics fix reaches airplane and truck; an air-load fix reaches two families. |

The main risks are a false success after a committed fault, replay identity drift, weaker signed-off admission, a controller sampled twice and lost unsaved work. Block an affected slice until its [negative test](one-engine-qualification.md#mandatory-cases) passes; unrelated slices continue.

[PR 27](https://github.com/bultodepapas/OpenRCsimulator/pull/27) supplied the first extractions, control witnesses and proposed acceptance cases. The [original proposal](https://github.com/bultodepapas/OpenRCsimulator/tree/2edd641c59bd7f07929f3d968c26d643fed24718), [branch reconciliation](../research/one-engine-2026-12-11.md#branch-decisions) and [review](../research/one-engine-review-2026-12-12.md) hold the rationale.
