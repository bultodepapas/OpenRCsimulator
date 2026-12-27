# Gliders, soaring and aerotow

**SG-00…SG-17 · Experimental solo lessons · 27 December 2026.** [Try the trainer](glider-soaring/README.md#fly-the-trainer) or see the [implementation status](#7-delivery-sequence-and-canonical-step-status). The audit records the interfaces at `5be55f1fe4e7` before this work. The [November design and research](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/plans/glider-soaring.md) describe an earlier build.

Start with the [implementation handoff](glider-soaring/README.md). Build a conventional, gearless, unpowered **engineering trainer** in the existing fixed-wing family. Prove a calm descent, belly landing and exact replay before exposing a soaring activity. Start [Blender modeling](glider-soaring/09-blender-modeling.md) as soon as the installation geometry is defined. A separate synthetic tow experiment can run alongside solo work.

[Plan index](README.md#proposed-features) · [Source audit](#3-what-exists-and-what-this-project-must-add) · [Milestones and dependencies](#milestones-and-dependencies) · [Open decisions](#8-decisions-and-explicit-limits)

## 1. Recommended outcome

Deliver a coherent RC soaring activity with an explicitly unpowered aircraft, credible gliding and landing, repeatable weather, and these four player journeys:

1. Throw the glider by hand and fly it from release to landing.
2. Start airborne in a valid trimmed glide and practice soaring.
3. Control the glider while an AI tug performs the tow.
4. Fly the tug manually while AI flies the glider, then release and transfer control to the glider while AI continues flying the tug.

Treat the paired aircraft as one coupled physical transaction while they share a tow activity. Control ownership and camera target are separate state. Changing either must not reset, teleport, freeze, or retune an aircraft.

The preferred first physical target is a **MULTIPLEX EasyGlider 4 in its documented pure-glider configuration**, followed by a **FunCub-class tug matched to the exact manufacturer-documented pairing**. The [aircraft dossier](glider-soaring/03-aircraft-and-weather.md#1-first-aircraft-and-tow-pair) identifies the missing measurements and configuration limits. A measured named replica is the target; a clearly labelled engineering prototype can unblock software work while its physical evidence is incomplete.

After calm solo flight, hand launch and finite thermal exercises can advance independently. Airborne towing starts with an AI tug. Manual tug, takeover and finally ground tow each require additional evidence. The [milestone table](#milestones-and-dependencies) defines the dependencies.

## 2. Read this handoff by responsibility

| Document | Authoritative topic | Primary readers |
| --- | --- | --- |
| This plan | Scope, architecture choice, ten ideas, dependencies, and step status | Technical lead, product, all owners |
| [Launch and control](glider-soaring/01-launch-and-control.md) | Player journeys, launch state, AI duties, ownership transfer, interruption and UI behavior | UI/input, AFC, session, camera |
| [Physics and towing](glider-soaring/02-physics-and-tow.md) | Aerodynamics, trim, energy, two-body mechanics, integration and event contracts | Physics, SF, AS, GP/CR |
| [Aircraft and weather](glider-soaring/03-aircraft-and-weather.md) | Aircraft comparison, data intake, speeds, thermal scenarios and asset provenance | Aircraft/data, M5, art, product |
| [Acceptance and delivery](glider-soaring/04-acceptance-and-delivery.md) | Work packages, verification matrix, rollout, risks and evidence receipts | Engineering lead, QA, release |
| [Team entry point](glider-soaring/README.md) | Reading routes and first work to assign; points to this plan for status | Team lead and new implementers |
| [Implementation packets](glider-soaring/05-implementation-packets.md) | Dependencies, source boundaries, deliverables and review criteria | Implementers and reviewers |
| [Proposed interface contracts](glider-soaring/06-interface-contracts.md) | Current source boundaries versus proposed identity, transaction, action, timing, record and replay semantics | AS/SF/session/AFC/input/FL |
| [Acceptance scenarios](glider-soaring/07-acceptance-scenarios.md) | Test inputs, expected outcomes and evidence for the gates in 04 | Implementers and QA |
| [Data and evidence kit](glider-soaring/08-data-and-evidence-kit.md) | Build, parameter, measurement, exclusion, installation and claim-receipt templates | Aircraft/FT, QA and release |
| [Blender modeling phase](glider-soaring/09-blender-modeling.md) | SG-02B geometry, rig, export, Godot integration and acceptance | Aircraft art, AS, rendering, GP/CR |
| [AI aerotow mission](glider-soaring/10-ai-aerotow.md) | Experimental Trainer and Minuet pairs, release interaction, AI recovery, wind and runway progression | AFC, aircraft, physics, input, QA |
| [Dated source review](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-source-review.md) | Exact inspected paths, existing-work reconciliation, primary references and research limits | Reviewers and future implementers |
| [24 follow-up investigations](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-investigations.md) | Decision evidence, applicability limits and discriminating experiments in four research volumes | Aircraft/physics, SF/M5, AFC/input, QA/product |
| [November plan audit](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-plan-audit.md) | Inspected gaps, their disposition, evidence limits and closure checks | Technical lead, implementers and reviewers |

The [aircraft contract](../AIRCRAFT_CONTRACT.md), [kernel contract](../STACK.md#boundaries-and-data-flow), [wind reference](../WIND-ATMOSPHERE-REFERENCE.md), [flight-log workflow](../FLIGHT-LOGGING.md), and [tool index](../tools/README.md) remain authoritative for existing systems. Do not copy their commands or silently change another track's policy.

## 3. What exists, and what this project must add

This table describes the pre-implementation baseline. The original review predates the [native execution decision](../decisions/native-execution.md) and the [one-engine plan](one-engine.md#decision). The following findings determine the implementation order. Runtime and engine pins live in the [stack](../STACK.md) and [project settings](../../app/project.godot).

| Finding in the reviewed source | Consequence for SG |
| --- | --- |
| [Mega Stick Glider](../../app/data/aircraft/mega_stick_glider.json) is an extended-wing GP123 airplane with a propeller and finite fuel. The [module registry](../../app/data/schema/aircraft-modules-v1.json) has no motorless installation. | Keep its ID, powertrain and behavior. Give the new trainer separate data and test absence against both a running and a stopped powered airplane. |
| [Physical identity](../../app/physics/physical_identity.gd) and [contact](../../app/physics/aircraft_contact_contract.gd) require an installation ID for authored identities. [Runtime observation](../../app/sim/aircraft_propulsion_runtime.gd) expects engine RPM. | WP-01 must carry explicit absence from schema through loads, contacts, observations, audio and recording. A no-rotor visual alone proves nothing about propulsion. |
| [FlightSession](../../app/sim/flight_session.gd) normally selects level or throttle trim. [Glide placement](../../app/sim/scenarios.gd) hardcodes the view and zero sideslip. [Trim](../../app/physics/trim.gd) uses negative flight-path angle in descent. | Resolve a capability-specific start before cruise selection. Preserve the actual trim solution, placement and wind convention through staged setup, reset and replay. [Signed glide check](glider-soaring/02-physics-and-tow.md#3-trim-polar-speeds-cg-and-launch) |
| [Authored hull support](../../app/physics/intended_hull_support.gd) needs a gearless build and accepted soft-hull contacts. The [imported model](../aircraft/model-packages.md) already supports visual rotor absence. | Separate physical authoring (SG-02A) from [Blender production](glider-soaring/09-blender-modeling.md) (SG-02B). Verify the same datum, hinge roles and support geometry on the exported asset. |
| [NativeStage](../../app/sim/native_stage.gd) can fall through to a wheel adapter. [C++ preparation](../../research/native-kernel/src/nk_kernel.cpp) expects a propeller on the ordinary non-turbine route. [Whole-tick dispatch](../../app/sim/simulation.gd) has narrower eligibility than stage dispatch. | Design the C++ path with the reference. Explicitly admit or decline each boundary and [prove the path that ran](glider-soaring/06-interface-contracts.md#native-execution). |
| [Framed sampling](../../app/sim/vehicle_model.gd) supports one model. Integration projects the primary rigid body. [Companions](../../app/ai/companions/manager.gd) step separate sessions. Kernel signals can precede [final session acceptance](one-engine-observations.md). | Prove both bodies advance, reject, restore and publish together before interactive tow. Test effective release time independently from publication time. |
| [Spatial thermals](../WIND-ATMOSPHERE-REFERENCE.md) and [flight recording](../FLIGHT-LOGGING.md) already exist. | Reuse the field and recording conventions. Qualify finite soaring tasks and a complete pair record separately. A seed or a pair of independent logs cannot restore the activity. |

## 4. Product scope and capability admission

### Initial product scope

One conventional unpowered trainer; calm and a small set of finite thermal exercises; hand and air starts; two explicit towing roles; physical release and a measured or clearly synthetic towline; receiver/control power assumptions; landing; paired pause/reset/logging; and readable RC controls. Both aircraft continue in the same pair transaction with zero line force after release, until an explicit activity-end transition.

Deliver this scope in independently reviewable slices. The claim made by a slice determines its additional evidence; it never changes the implemented forces or bypasses repository checks.

| Declared claim | Evidence needed before making it | What can remain open |
| --- | --- | --- |
| Bounded experimental playtest | Versioned estimated/synthetic inputs with provenance; applicable software, numerical, contact/clearance, control, lifecycle and replay gates; usable supported device/viewport and package evidence for any distributed playtest | Independent aircraft/rope measurements, with physical-fidelity claims withheld |
| Physically representative configuration | Independent measurements and final held-out validation for the exact aircraft, mode and conditions; uncertainty and limitations | Other modes/configurations; solo qualification does not require a tug/rope dossier |
| Practice exercise | Defined objective, achievable admitted scenario, usable controls/cues and honest accepted outcomes | A causal learning-effect claim; that requires a separately designed controlled study |
| Supported package/platform | The existing CI/export/backend rules and actual source/package, device, native 1080p and host evidence for advertised support | Unadvertised platform/device combinations, subject to the repository's required coverage |

These claims are independent: deterministic replay does not establish physical fidelity, and a physically supported model does not establish learning gains. An engineering fixture may start with unmeasured values without closing SG-03/09/16's physical obligations. The tightly separated, contact-disabled SG-07 fixture is not an interactive towing release.

Absent propulsion does not imply absent electrical power. Include the receiver pack, servos and any fitted release actuator in the trainer inventory. Assume an ideal control supply in the first fixture. Battery depletion and radio/servo failure are separate capabilities; they cannot be inferred from deleting the motor.

Ground tow is a later gate within this plan because it combines glider belly/skid contact, tug wheels, line take-up, AI takeoff, event ordering, and both aircraft's terrain clearance. A complete airborne tow milestone must not be marketed as ground takeoff support.

Minimum solo landing uses the existing authored intended-hull-support observation and statistics chain within its qualified flat-solid/no-lake scope. Contact forces, intended-support observations and landing/stop outcomes remain distinct. For airborne pair use, qualify swept-aircraft exclusion and a truthful rope-clearance outcome before SG-10/11 admission; ground expansion belongs to SG-12. Unknown slack clearance cannot earn successful-tow credit.

### Capability map

The following names describe proposed semantics, not accepted current schema identifiers:

| Capability | Meaning and consumers |
| --- | --- |
| Explicit absent propulsion | No thrust, shaft, propeller wake, fuel draw or engine sound; receiver/servo power remains a separate question |
| Hand release | Supported grip/release geometry, configuration-specific throw envelope and ground clearance |
| Air start | A valid trimmed or explicitly authored airborne state |
| Tow receiver / tow source | Hook geometry, release actuation, compatible line and installation evidence |
| Airbrake / spoiler / flaperon | Only the surfaces and mixes actually installed, with physical and visual response |
| Pair activity | Two actors, shared world, ordered events, whole-pair persistence and ownership |
| Soaring instruments | Explicit altitude-rate, TE and estimated-netto meanings and assistance level |

AS chooses the final names and schema evolution. Unknown combinations refuse launch with an actionable explanation. An absent engine must not be represented by a fake stopped motor. Workshop must not inherit powered-aircraft transformations automatically.

## 5. Architecture recommendation

**Use one coupled model and one transaction for the pair.** Reuse aerodynamic and propulsion evaluators, environment contracts and controller infrastructure. Keep tow-specific laws outside the generic kernel.

~~~mermaid
flowchart TD
  Human["Player input"] --> Commands["Per-actor command ownership"]
  AI["Tug and glider controllers"] --> Commands
  Commands --> Pair["Coupled vehicle model"]
  Weather["Shared weather and terrain"] --> Pair
  Pair --> Kernel["One simulation transaction"]
  Kernel --> Accepted["Accepted pair frame"]
  Accepted --> Commands
  Accepted --> Observers["Views, audio, logs and debrief"]
~~~

The source can carry extra continuous state, but this is not finished multi-body support. In particular, existing integration and stage validation privilege the primary 13-value body, and normal publication exposes that primary body. The plan therefore requires SG-07 before towing:

1. Prove the [airborne composite](glider-soaring/06-interface-contracts.md#first-pair-experiment) with a reference trajectory and a matched C++ evaluator using both same-stage poses and derivatives.
2. Declare and verify both quaternion paths: finite/nondegenerate validation and a consistent q-to-rotation/inverse convention at trial stages, then projection at qualified accepted integration, substep and event boundaries, resets and restores. Do not blindly normalize stored RK trials and thereby change the method.
3. Establish a generic SF-owned layout/projection extension if the adapter cannot satisfy the contract without hidden corrections. No aircraft-type branches in `Simulation`.
4. Qualify event composition before any admitted airborne tow: line release can intersect tug propulsion, energy or failure events even without ground contact. Unsupported intersections reject the whole candidate and pause with a diagnostic. Expand that policy to both bodies' contact events before ground towing; never suppress requested substeps to fit the current single-event interface.
5. Publish and restore the complete pair, including controller memory, weather epoch and ownership. Bring the minimum SG-15 paired recording/replay slice into SG-07/10/11; richer debrief and scoring can follow.

The [proposed interfaces](glider-soaring/06-interface-contracts.md) make the remaining source boundaries explicit: a checkpointed external envelope is not automatically transactional; the current reset/restore observer guard does not protect ordinary ticks; and final actuator commands alone cannot replay timed release/ownership interventions or evolving AI state. SF/session/AFC/input/FL must freeze the intent effective-time/cadence convention, state ownership, ordinary publication-fault behavior and replay comparison domain before pair admission. A rejected candidate may produce fault diagnostics at the old accepted tick; it must not produce an accepted physics sample or transition.

A second rigid body packed in the continuous tail is a prototype representation to assess, not an adopted public format. The architecture decision must include the smallest generic alternative and its legacy-vehicle equivalence evidence. Separate independently advanced `FlightSession` objects connected by a one-frame-old rope force are not the proposed solution.

Prefer C++ for production stage and per-tick work. Keep GDScript selectable as the behavioral reference and use it for orchestration. Follow the [native backend policy](../STACK.md#native-backend-policy) for fallback, replay and package admission. Qualify the installed solo stage independently of whole-tick execution and the coupled model.

## 6. Exactly ten simulator ideas

These ideas are proposed development opportunities. Launch, towing and soaring are the core activity; the ideas below turn it into useful RC practice without claiming unimplemented physics.

| ID | Idea | Value | Priority / dependency | Observable acceptance |
| --- | --- | --- | --- | --- |
| I01 | Guided hand-launch and recovery lessons | Makes the first session understandable | P1; SG-04/05 | Guidance identifies release, airspeed margin and landing; any automatic help is recorded and does not secretly change forces |
| I02 | Energy and variometer trainer | Teaches speed, height, sink and lift | P1; SG-03/06 | A zoom climb is distinguishable from sustained rising air; TE/netto labels, filters and units are correct |
| I03 | Repeatable weather challenges | Allows fair comparisons of decisions | P1; SG-06 | Full law, agenda, epoch, aircraft and assistance identity reconstruct the exercise |
| I04 | Flight debrief and comparison | Connects stick use to aircraft behavior | P1; SG-03/15 | Event timeline, ground track, speed and thermal circles match the accepted flight and show missing data honestly |
| I05 | Tow instructor and abort practice | Teaches slack, climb, turns and release | P2; SG-08…12/14 | Successful and aborted runs use the same pair dynamics; interventions and line assumptions are visible |
| I06 | Trim, CG and ballast laboratory | Explains wing loading and stability | P2; AS/AE and SG-03 | Inventory changes recalculate mass/CG/inertia and predicted performance, with measured comparisons identified separately; invalid builds refuse and baseline can be restored |
| I07 | RC transmitter and mixed-surface trainer | Practices real control assignments | P2; SG-13, AS/AE | Commanded and achieved surfaces, rates, differential and mixes agree; saved mapping and role handoff do not cause surprise deployment |
| I08 | Landing accuracy and approach drills | Adds skill goals beyond duration | P2; SG-04/12/15 | Scoring uses actual touchdown/contact and identifies overspeed, damage and assistance |
| I09 | Two-pilot club aerotow | Makes cooperation a meaningful activity | P3; complete local pair/authority first | One controller owns each aircraft and both observe one release; later network authority handles latency explicitly |
| I10 | Ridge and terrain soaring | Adds slope decisions and new flying sites | P3; M5/LU terrain-flow work | Implemented physical terrain flow passes its tests; calm air does not produce ridge lift from scenery alone |

P1/P2/P3 are recommended sequencing, not estimates of completed work. Competition tasks can be added through I03/I08 with pinned rule editions; no full-scale or competition altitude/speed limit becomes a universal RC rule.

## 7. Delivery sequence and canonical step status

The [experimental trainer](glider-soaring/README.md#fly-the-trainer) is selectable in Home. It covers parts of SG-01 through SG-06, SG-13, SG-15 and SG-17. It is an original engineering design with estimated inputs. The [Home activity](../../app/app_state/vehicle_roster.gd) owns the dedicated field, keyboard controls and three solo lesson starts. The paused scene also offers two airborne tow conditions. The powered aircraft catalog and Workshop keep their existing contracts. The [Home test](../../app/tests/test_glider_home.gd) exercises immediate and staged launch, focus loss, recording, return and preservation of the prior airplane start.

- **SG-01 and SG-02A.** The [generated trainer](../../research/glider-soaring/build_trainer.py) and [data checks](../../app/tests/test_glider_aircraft_data.gd) exercise v2 absence, inventory, contact identity, Workshop restrictions and intended support.
- **SG-02B.** The [Blender source and import checks](../../assets/aircraft/glider-trainer/README.md) supply an articulated GLB. Home preview and flight use the same [imported scene and four control bindings](../../app/vehicles/glider/glider_visual.gd). The three export presets include the trainer data and geometry receipt. Verify exported builds separately. The stock model-family manifest remains a separate gate before Workshop or fleet integration.
- **SG-03 and SG-04.** The [session test](../../app/tests/test_glider_flight.gd) covers staged and immediate starts, signed trim, one second of equilibrium, reset, checkpoint continuation, exact replay of a control reversal and low-altitude belly contact. See the [trainer and Minuet calibration record](../../research/glider-soaring/calibration/2026-12-27-soaring.md) for comparable polar, power and control results. Its pitch inertia trips the scaled-reference plausibility warning. The [calibration tool](../../research/glider-soaring/calibration/README.md) independently integrates the estimated boxes and compares observations against power-off trim. The calculated receiver location targets the assumed CG. Measurements of the airframe and steady flight remain unavailable. The lesson scene uses the existing fixed-wing statistics adapter and detector. In the reference landing check a banked approach triggers an incident. After reset the level approach from 1.4 m completes a controlled stop. The local debrief clears on restart. Broader SC-03 cases, including mid-landing restore of the detector, remain open.
- **SG-05.** The [estimated release](../../app/sim/scenarios.gd) puts the CG 8 m north of the pilot and 1.7 m above flat ground. It travels east at 10.5 m/s ground speed on a 3° rising path with 7° pitch and zero initial rates. This profile assumes a grip below the CG. The session checks steady wind through 1.5 m/s. The scene offers calm throws. The [keyboard test](../../research/glider-soaring/test_hand_landing.gd) uses one 26-tick flare, then replays the accepted inputs through contact and a controlled stop. Measured throws, radio pickup and pilot evaluation remain open.
- **SG-06.** [Wide first lift](../../app/vehicles/glider/thermal.gd) places the core 20 m east of the 80 m start. The [field and instrument check](../../research/glider-soaring/test_thermal.gd) compares the same position, initial airspeed, controls and weather epoch with and without the cell. The trainer starts at 8.5 m/s and the [experimental Minuet](glider-soaring/README.md#fly-the-experimental-minuet-42) at 10 m/s with its motor off. Both tests target 35° of bank and stop after one complete heading change. Flight durations differ. The controller runs only in the test. The display uses filtered ground climb and assisted bearings. Instrument history is local to the lesson. Total energy, netto, return and landing feasibility, and physical qualification remain open.
- **SG-07/08 and SG-15.** The [synthetic two-body experiment](../../research/glider-soaring/tow/README.md) exercises a compliant, tension-only line, rotating attachments, acknowledged release, rollback, checkpoint continuation and two bounded replay modes. The C++ and Godot reference fixtures compare 144 ticks. The zero-gravity fixture has no aircraft aerodynamics. The fixture remains independent of the airborne trial.
- **SG-07–10, SG-13 and SG-15 · airborne trial.** [Fly the AI tow](glider-soaring/README.md#fly-the-experimental-ai-tow) from the paused trainer or Minuet study. A sampled pair advances both aircraft together. The pilot can release into free glide while the tug flies a circuit. The [flight cards](../../research/glider-soaring/tow/README.md#airborne-flight-cards) cover calm and light wind, rejection, checkpoints and a separate paired decision log. M2b remains open for installation geometry, contact and landing, continuous events, traffic avoidance, controller and pilot qualification. Runway tow remains SG-12.
- **SG-17.** The [detached C++ check](../../research/native-kernel/test_glider_stage.gd) compares body loads and sampled controls under reference RK4 for calm glide, spatial breeze, hand launch and Wide first lift. Each case checks 48 accepted ticks and 16 repeated ticks after restore. Home, calm glide, held hand launch and flying in lift were captured at 1920×1080 on Linux with Vulkan Forward+ and an RTX 3060 Ti using the native stage. The Linux x86-64 source build passed the native installer gates. The [installed trainer test](../../research/native-kernel/test_glider_installed.gd) verified 4,800 native load calls and 1,200 native pre-steps against reference glide, hand launch, thermal flight and touchdown, including checkpoint continuation. Body-only RK4 stays in GDScript. Exported builds, other platforms and whole-tick qualification remain open.

| Step | Work | Proof / status required |
| --- | --- | --- |
| SG-00 | Reconcile source, owners, aircraft choice, constraints and decisions | Review captured. Record accepted interfaces as their packets land |
| SG-01 | Extend absent-propulsion data/runtime contract | Versioned absence through identity, normalized data, observations, rotor/contact metadata, logs and consumers; invalid data refuses; legacy powered identities/behavior preserved |
| SG-02A | Author trainer data and landing support | Generated inventory, datum, control geometry, hull IDs and pose, source polar meaning and explicit evidence quality |
| SG-02B | [Model the glider in Blender](glider-soaring/09-blender-modeling.md) | Reproducible editable model, articulated GLB, manifest, geometry and in-engine checks against SG-02A |
| SG-03 | Qualify aerodynamic model, trim and speed/sink outputs | Bounded prototype trim/polar first; independent physical data, model-selection/final-holdout separation and uncertainty for the declared Re/rigidity/configuration claim |
| SG-04 | Deliver solo airborne flight, landing and replay | Valid descending start; authored intended-hull support, accepted landing/stop/incident outcome; basic recording, restart and exact same-identity replay |
| SG-05 | Deliver unpowered hand launch | Correlated measured ground-relative release state, marker-to-CG conversion, no extra energy injection and real-controller checks |
| SG-06 | Add finite thermal presets and instruments | Current weather schema, analytic field checks, matched flight and honest TE/netto |
| SG-07 | Establish joint body, event, projection and persistence contract | Both-body normalization, atomic rollback/publication, pair checkpoint and legacy equivalence |
| SG-08 | Implement the compliant line and releases | Mechanics/passivity, stiffness admission, convergence and release/event evidence |
| SG-09 | Qualify tow installations and joint tow envelope | Synthetic prototype bounds or measured installation identified; hook moments, joint trim/control margins and power always checked; physical claims additionally need installed rope/pair evidence; wake limits explicit |
| SG-10 | Airborne tow: AI tug, player glider | Controller/shared-weather envelope, airborne swept exclusion, release, deterministic recovery/fault outcome and minimum full-pair record/replay |
| SG-11 | Airborne tow: player tug, AI glider, then transfer | Combined and release-first/later takeover; bounded AI free-glide/recovery; one writer, actuator/pickup continuity, airborne exclusion and complete pair replay |
| SG-12 | Ground aerotow and aborts | Take-up, dual contact/events, takeoff, clearance, cable-scope and recovery gates |
| SG-13 | Complete input, camera, HUD, accessibility and localization | Native 1080p visibility/response timing, actual radios, applied-command/actuator continuity, focus/reconnect and English/Spanish coverage |
| SG-14 | Add bounded failure practice | Evidence-based break if available; engine/control faults and consistent pair lifecycle |
| SG-15 | Recording, lessons, debrief, challenges and statistics | Minimum solo outcome/record with SG-04; paired format/replay with SG-07/10/11; richer accepted-event lessons/debrief later, without duplicate rollback/restore credit |
| SG-16 | Physical, pilot and instrument validation | Evidence per advertised claim: independent RC measurements, final holdout, uncertainty and applicable device/usability checks; controlled studies for causal learning claims |
| SG-17 | Performance, backend, CI and package qualification | Applicable evidence at every distributed slice; required supported matrix/CI, 1080p target-host and exact source/package identities |

SG-02A and SG-02B divide SG-02 without renumbering later steps. SG-13/15/17 start with the first affected slice and progress with each new mode. SG-16 measurement design starts with SG-02; causal learner studies are conditional on the claim. SG-07/08 can proceed in synthetic fixtures while aircraft evidence is collected, but must not establish a named-aircraft realism claim.

### Milestones and dependencies

M1 and M2 have smaller checkpoints so the first useful slice is explicit. All milestone sign-offs remain pending. The [acceptance guide §12](glider-soaring/04-acceptance-and-delivery.md#12-select-gates-for-the-declared-milestone-and-claim) owns the applicable proof matrix.

| Checkpoint | Depends on | Deliverable and completion condition |
| --- | --- | --- |
| M0 — Contract and data entry | SG-00 reviewed first-slice interfaces | SG-01 and SG-02A admit a generated fixture with intended support. Test absence on a detached candidate. Preserve powered flights and keep the trainer out of player selection |
| M0B — Blender model and binding | SG-02A geometry for blockout, M0 for final agreement | SG-02B passes the SC-21 import and rig checks. Deliver one default finish. An interactive flight check follows in M1a |
| M1a — Calm solo, first playable slice | M0 + M0B and bounded SG-03 trim | Complete integrated SG-01 and SG-04 with the first SG-13/15/17 slices. Verify air start, descending flight, control, landing, stop, incident, basic debrief, restart and exact replay |
| M1b — Hand launch | M1a | SG-05 release state, cancellation and one-shot action; estimated or measured release clearly identified, with the claimed launch envelope checked |
| M1c — Finite soaring exercise | M1a; SG-06 field/instrument checks | At least one admitted finite thermal recipe with useful cues, expiry and return; each additional recipe qualifies separately |
| M2a — Coupled feasibility proof | Independent of real-aircraft data; SF/physics fixture scope | SG-07/08 bounded same-stage pair, line, rotation/event/rollback proofs; choose production representation from this evidence; establish the minimum pair state/record contract |
| M2b — AI tug, player glider | M1a + M2a, SG-09 envelope and both installed hook bindings | SG-10, airborne T13 exclusion, release, tug recovery, separated glider landing, faults and full pair replay. Physical installation remains experimental until separately validated |
| M2c — Player tug, then glider | M2b; admitted follower/free-glide and tug recovery | SG-11 combined action and release-first/later takeover, input readiness, one effective writer, landing after takeover, accepted-event replay and post-release failure outcome |
| M3 — Ground activity and richer lessons | M2c; GP/CR/SF ground event proof | SG-12 ground take-up/release/abort and dual contact; applicable SG-14 failure practice; SG-15 richer debrief/scoring and no unsupported success credit |
| M4 — Release of the declared slice | Applicable earlier checkpoint and required repository gates | SG-13/16/17 evidence supports exactly the advertised aircraft, modes, weather, devices, platforms and claims; an earlier scoped release does not require completion of later optional modes |

Hand-launch/thermal work and the coupled feasibility work can overlap. Nonzero-weather towing waits for its own pair/controller/weather evidence; solo thermal completion does not admit it. M4 is applied to each distributed release candidate, including a scoped experimental release, rather than delaying all use until the largest feature set exists.

### First implementation packets

Use the [dependency map](glider-soaring/05-implementation-packets.md#dependency-map) for accountable owners and the [first changes](glider-soaring/README.md#initial-work-packages) for parallel work. A headless trim experiment may proceed during modeling. The first playable slice requires the imported aircraft, usable controls and the recorded flight.

## 8. Decisions and explicit limits

Planning defaults to carry into the owning design decisions, with the implemented choice and evidence recorded in `docs/DECISIONS.md`:

- D1: pure EasyGlider 4 configuration is the first named physical target; FunCub pairing is the initial towing reference.
- D2: solo gliding precedes paired and ground towing.
- D3: one physical transaction owns both aircraft during the activity.
- D4: v5 spatial weather is shared by position/time; no actor-specific substitute turbulence for a tow pair.
- D5: “release and take glider” is a recorded atomic intent, with release-only followed by later takeover also supported; camera animation does not determine ownership.
- D6: finite thermal recipes and training assistance are labelled explicitly.
- D7: physical aircraft/rope coefficients and software tuning fixtures have separate evidence.
- D8: initially omit unqualified wake, rope entanglement, dynamic soaring, full DLG launch, and networked towing; add through their own gates.

The remaining engineering decisions have named owners and deadlines in the sequence. They are implementation work, not requests for new user approval.

| Open decision | Owner | Resolve before / required output |
| --- | --- | --- |
| Absent propulsion, identity and observation version | AS + SF/FL | M0 fixture admission with a compatible normalized model, trace/log and consumer contract and negative cases |
| Blender geometry and budgets | Aircraft art + AS/render | Freeze datum and per-landmark tolerances with SG-02A. Close SC-21 import checks at M0B and exercise flight views at M1a |
| Native eligibility and recording identity | NK + SF/FL | WP-01 defines explicit absence and fallback. Run SC-22 before promoting each native configuration |
| Minimal pair layout, trial rotations, projections and events | SF + physics | Production adoption after M2a; fixture comparison, bounded failure and legacy-equivalence evidence |
| Pair timing, intent identity and transactional state | SF + session/AFC/input | M2a contract choice and before pair admission; explicit interval/cadence/effective-event timeline, typed encoding, persistent duplicate handling and proved frame/sidecar commit/rejection/restore |
| Ordinary pair publication and replay domain | SF + session/FL | M2a–M2b; rejected-diagnostic versus committed-observer fault behavior, complete pair record, timed interventions and declared physical-projection versus full decision replay |
| Synthetic/installed line, solver policy and admitted envelope | Physics + aircraft/FT | M2b; versioned law/parameters, convergence, joint trim and cost; physical claims additionally need installed measurements |
| Input pickup, free-glide/recovery and terminal policies | AFC + input/session + FL | M2b/M2c; one-writer state transitions, source/device identity and both takeover/failure paths |
| Belly support and landing observation | AS + GP/UI-FS | M1a; generated hull identity/pose, accepted support and correct outcome in supported terrain |
| Weather, instrument identity and task feasibility | M5 + scenarios/HUD | M1c and each later weather admission; complete field/epoch/sensor object and return/expiry proof |
| Named build, permitted assets and final validation data | Aircraft/AS + FT | Any named physical claim; exact installation, file provenance and independent held-out evidence |

Do not invent calendar estimates while the data and coupled-model feasibility are unresolved. The first packets can start now, and evidence from them determines subsequent sizing. Implementation and qualification results belong in the owning evidence records.

## 9. Research refinements adopted into this plan

The [GI-01…24 investigation set](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-investigations.md) strengthens the existing sequence without adding new SG implementation steps. The four supporting guides now require:

- **Aircraft evidence:** independent air-motion-aware polars and mass/inertia, meaningful low-Re and rigid-airframe domains, actual surface mixing and correlated release samples.
- **Tow evidence:** installed line histories, joint trim/control authority, both-body energy ledgers, solver/event comparison, swept clearance and attainable AI commands.
- **Weather and instruments:** shared-field coherence and M5 boundary/flux qualification, bank/sink/return tasks, explicit truth-versus-sensor cues and complete atmosphere/epoch identity.
- **Usability and delivery:** controller-state tracking at the correct command boundary, RC camera/latency evidence, exact pair replay, file-specific reuse checks and decision-based lesson evaluation.

The first wake-omitted tow remains experimental with respect to wake exposure. The cited small-propeller measurement range does not justify a three-diameter clearance rule, and no such rule is adopted. A future wake capability needs its own installation-specific data and law identity. Existing independent collision gates still apply.

Start the measurement program with SG-02/03 and GI-01…06/GI-22 while SG-07/08 uses bounded synthetic fixtures. Prioritize unresolved inputs by their demonstrated effect on the intended flight or lesson, and keep prototype, physical, human and platform claims separate. The [acceptance additions](glider-soaring/04-acceptance-and-delivery.md#11-research-driven-acceptance-additions) map every investigation to an observable gate.

The [November audit](https://github.com/bultodepapas/OpenRCsimulator/blob/9cfd3aacfd7fa16cf79ca876465e86a2ce78f059/docs/research/glider-soaring/2026-11-15-plan-audit.md) preserves the original evidence and reasoning. Use the current handoff for source integration, the signed trim convention, native execution, Blender delivery and test selection.
