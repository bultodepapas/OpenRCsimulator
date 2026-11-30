# Automatic Flight Simulator import wizard

Aircraft Creator owns this proposed AC-FS contract. The product direction dates to 2026-11-16. The [roadmap](../../ROADMAP.md) owns priority, the [feature plan](flight-simulator-aircraft-import.md) owns the adapter and work packages, and the [milestones](flight-simulator-import-milestones.md) own qualification. This page defines player decisions, editing, recovery and W01–W19.

**Current boundary.** Workshop's **Create aircraft…** opens Creator. Its model reader captures and hashes a bounded STL or self-contained GLB. ClearView ZIP and Phoenix MOD have separate routes. The player preview uses an admitted source, and the compiler reloads the physical bytes it emits. An experimental unsaved trial has its own start check. Published Creator starts currently refuse flight. Microsoft Flight Simulator conversion and the wizard below remain proposed. [Workshop](../../app/ui/workshop.gd) · [Creator UI](../../app/ui/aircraft_creator.gd) · [Model admission](../../app/workshop/creator/source_importer.gd) · [Visual builder](../../app/workshop/creator/visual_builder.gd) · [Compiler](../../app/workshop/creator/compiler.gd) · [Trial](../../app/workshop/creator/trial.gd) · [Published start](../../app/workshop/creator/published_trial.gd)

## 1. Product contract

The player selects a permitted Flight Simulator source. OpenRC resolves the aircraft, converts its model, paint and supported movement, constructs an RC installation, and shows an editable result with its available flight modes. **A complete, uniquely resolvable supported source with an applicable qualified RC profile requires zero follow-up questions.** Source selection and the final **Save aircraft / Fly** action are ordinary actions. Resolved values remain editable before saving and later in Workshop.

W01 starts from the advertised source, including its qualified buffers, textures and declarative references. Readable CFG plus a prepared GLB is an optional fixture or recovery route. The normal player journey requires no manual CFG edits, separately installed converter, external script or GLB export. Versioned semantic rules and checked inference suffice without a cloud service or generative model. Source code stays inert.

## 2. Automatic pipeline and responsibilities

1. **Capture and resolve.** Search deterministically inside the player-selected directory, ZIP or package roots. Capture the bounded immutable dependency closure. Apply versioned base/overlay/variant precedence and retain effective and overridden declarations. Ask to locate an outside root only for a required dependency. Never crawl the whole installation or download missing aircraft.
2. **Normalize and bind.** The adapter selects an evidenced exterior/LOD and neutral pose, converts supported buffers, textures, materials and transforms, and re-admits the GLB through Creator. Preserve pivots, source-to-output correspondence and expected pose/sign. AC-FS-04 selects redistributable app-owned libraries or packaged workers, exact builds and recipes. AC-FS-11 proves the shipped route on clean exports. [Tool and fixture evaluation](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/tooling-and-fixtures.md)
3. **Plan and check.** A target planner resolves typed inputs in dependency order. Creator Authoring/Definition/Compiler own accepted inputs and physical emission. The controller sends intents and displays questions and readouts. A readiness coordinator joins the exact candidate, trial and Store/Home results. These are proposed responsibilities. Use finite candidate/profile choices and explicit time/iteration limits for fitting or repeated searches. On exhaustion report the unresolved decision and keep locked inputs.

## 3. Resolution policy and provenance

Revalidate the user's explicit target override first. Then use an unambiguous source declaration with matching meaning, a documented conversion/derivation or qualified geometric/rig inference, then an applicable versioned RC profile/estimator. A retained applicable policy can resolve competing choices. Otherwise ask the smallest actionable question. Apply a version-specific source default only to genuine absence where the semantics permit. Retain invalid tokens, contradictory units/overlays and invalid edits with their diagnostics until corrected or explicitly excluded from the mapping by a recorded decision. Unsupported laws, topology, runtime dependencies or encodings receive a capability-specific outcome.

**Create an RC version** may choose target size, estimated construction and a finite-electric installation under a declared policy. Full-scale span and mass are observations. Show the resulting span, flying mass, equipment, estimated behavior and assumptions together. Pin profile topology, units, estimator, equipment, dependency versions and coupled domain before qualification. Explain when no profile fits. Matching mass/span alone cannot admit a design. Uniform scale preserves aspect ratio. Never reshape a wing/tail or silently delete an engine to fit.

Record the producer/version, input identities, units/frame, active conditions, assumptions, uncertainty, evidence kind, override and dependent outputs. Preserve estimated ancestry through exact arithmetic. Omit unsubstantiated confidence percentages. AC-FS-02/07 must extend shared readers and emitted quantities to distinguish source, derived, estimated and manual inputs. Definition currently defaults omitted field evidence to manual, and Authoring replaces estimated inventory items as whole items. Keep source observations immutable. [Definition](../../app/workshop/creator/definition.gd) · [Authoring](../../app/workshop/creator/authoring.gd) · [Conversion and scaling](../research/aircraft-creator/flight-simulator-2026-11-16/conversion-and-scaling.md)

Use the selected variant's display metadata, then its source basename, then **Imported aircraft**. A versioned naming rule removes control characters, trims whitespace, truncates to the Store bound and validates each candidate. Fall through on empty results and retain the raw observation. Duplicate display names are valid. Generate and persist one UUID per new import, reuse it across retry/resume, and preserve an explicit user name on reimport. Keep an invalid user-entered name editable. [Store name bound](../../app/workshop/creator/limits.gd)

## 4. Conditional wizard and controls

Show progress, then skip directly to the result when all required inputs resolve. Group remaining decisions in dependency order. Key each answer to the semantic decision and its dependencies. Recompute questions after each accepted answer. Reuse answers still applicable to this variant, component or binding.

| Decision | Control and effect |
| --- | --- |
| Source, variant, livery or missing dependency | Offer identified thumbnails for alternatives or a locate action naming the missing item. Refresh the affected closure. |
| Source units, frame or scale | Offer units, a known dimension and axis/landmark preview. Keep model calibration separate from target scale. |
| Target span or scale | One independent size control, slider and exact entry, unit toggle and derived ratio. Prepopulate the profile default. |
| Flying weight and balance | Pair total-mass slider and exact entry with component contributions. Move the battery/other components within confirmed mounting bounds, with a 3D marker and computed CG and margin. |
| Power and movement | Filter equipment/parameters by supported law. Highlight ambiguous parts, show hinge/direction and animate neutral and endpoints. Give travel and timing unit-aware exact controls. Distinguish source limits, RC throws, servo speed and aerodynamic effectiveness. |

Show value, unit, origin, dependency-specific bounds, reason for attention and **Use automatic value**. Support undo/redo, precise input and keyboard/controller use at 1080p. Retain invalid or out-of-domain requests for correction. The final preview exposes edits even for skipped questions, estimated versus measured values, material omissions and available starts. Keep CFG keys, hashes and rule traces in the expanded report. AC-FS-07 depends on unfinished shared AC-14 undo/redo.

### Source help and recovery

Reuse Creator diagnostic codes, localized arguments and field/step routing. AC-FS-02/03 own versioned reader changes for source path/line, dependency chain, capability and actions. Show winning and overridden declarations, conversion/units, target disposition and override. Bound message count, text and depth. Mark incomplete analysis explicitly and leave its gate unresolved. [Diagnostic envelope](../../app/workshop/creator/result.gd) · [Game-code studies](../research/aircraft-creator/flight-simulator-2026-11-16/game-repository-survey-2026-11-17.md#reuse-decisions-carried-into-the-plan)

- Group consequences of a missing base or texture under one locate request. Recompute affected dependencies and retain unrelated choices. Skip optional absence only when the profile proves it nonessential.
- For equal-precedence alternatives show both variant/root identities. For a present-node cycle show the involved references and offer reselection. For a contradictory field, identify the value and offer a supported source choice or typed override.
- Unsupported essential geometry, encoding or control semantics leave only the valid limited draft/preview. Failed or cancelled replacement preserves the accepted aircraft and edits. Offer specific retry/reselection where possible.

## 5. Editable results and coupled recomputation

Use one versioned Creator document before saving and in **Workshop → Edit aircraft**. Publish edits as new immutable revisions. On reimport compare old source, new source and target overrides. Flag incompatible or removed component/binding IDs. A typed edit advances the generation and invalidates dependent checks/proposals. Ignore stale background completions.

Persist every input's raw text, unit, validity and override intent, including size, datum, inventory and equipment. A rejected edit is dirty, undoable and recoverable. The old number can drive only an explicitly stale preview. Immediately before freezing a trial or publication validate the whole current edit state. Save/leave/reopen and backup recovery must preserve invalid input. A failed recovery write keeps unsaved state and the retry/discard/cancel guard. Authoring already stores rejected inventory mass/position text. Raw wingspan/datum text still lives in the UI.

Track override ownership separately from evidence for each stable component/property, down to an editable coordinate. Retain the automatic producer/baseline. Reset removes just that override and resolves against current inputs. Undo/redo restores values, ownership and origins together. For mixed-origin vectors/aggregates emit supported derived evidence with a stable reference to complete property lineage within the closed v2 quantity shape. Version Definition, Compiler, snapshots and readers together.

| Edit | Required recomputation |
| --- | --- |
| Size | Apply one uniform transform to source-derived geometry, landmarks, pivots and eligible layout. Recompute estimated construction, aero and package checks. Retain target-metre inputs and locked hardware. Surface conflicts. |
| Flying mass | Redistribute only eligible estimated airframe masses. Include every item once. Preserve measured/manual/locked properties and selected motor, propeller, ESC and battery masses. Show infeasibility without hidden ballast. |
| Balance | Derive CG and inertia from inventory and supported mount changes. Direct CG/tensor or raw coefficient overrides require separate validated contracts. |
| Equipment and controls | Recheck finite energy, installation, loading, thrust/weight, controls and coupled laws/data. A motor, voltage, propeller or battery edit needs a qualified combination/envelope. Disclose borrowed data and unmodeled current/thermal limits. Real-hardware or rated-limit claims need a supported law and evidence. Size never rescales hardware mass, capacity, timing or horsepower. |
| Paint or bindings | Update presentation identity and affected visual checks. Pure paint or hinge-label edits preserve physical bytes. A geometry change also invalidates its physical checks and readiness. |

The field registry must give each player-meaningful generated value a typed editor, governing input/constraint or validated override. Keep derived readouts consistent. A fixed package selector alone cannot deliver parameter editing. Creator has several existing packages. AC-FS-02/07 still own editable generated aero/equipment inputs and visible limits on fixed parameters. Preserve resolved geometry against bounding-box trainer estimates. [Package proposals](../../app/workshop/creator/packages.gd) · [Propulsion and controls](../research/aircraft-creator/flight-simulator-2026-11-16/conversion-and-scaling.md#propulsion-controls-and-contact)

## 6. Execution, recovery and publication

Use owned captured bytes, bounded jobs and stage receipts. Admit one active import and one coalesced latest pending selection. Charge superseded work until drained, including internal workers. Measure serialization, GLB/PNG re-admission, preview creation, fallback rebuilds, retained old/new scenes and main-thread stalls. Report completed work and outstanding dependencies. Keep independent previews responsive and give a time estimate only when measured. [Resource contract and C21/C22](flight-simulator-import-milestones.md#resource-and-responsiveness-contract)

Keep a replacement private until its required closure and visual admission pass. A placeholder cannot replace the accepted preview. Report cancellation complete only after owned work drains/stops. Retry verified stages only on matching source bytes, inputs, profile, recipe and validation identity. Rebuild damaged derived indexes/cache from available captured inputs, preserving edits. Use shared draft/quota recovery. [Dependency readiness and reuse](flight-simulator-aircraft-import.md#45-dependency-readiness-and-reuse-of-derived-work)

Use the ordinary Store/Home and checked launch route. Use Store's expected-revision compare-and-swap. Source, normalized visual, authoring definition, physical bytes, rule/profile versions and readiness receipt must describe the same revision. Before Store's root-pointer commit persist bounded intent for restart reconciliation, including UUID, expected revision and exact record/closure identity. Treat publication and the subsequent draft/backup write as separate outcomes. [Creator Store](../../app/workshop/creator/store.gd)

| Outcome | Player result and recovery |
| --- | --- |
| Confirmed failure before commit | Keep draft and diagnostics. Retry publication from accepted Store state only after checking for conflicts. |
| Confirmed commit | Show the saved version. If its draft/backup write failed, retain the publication identity and retry only that write. |
| Interrupted or uncertain commit/readback | Show **Checking save status**. Reopen and reconcile exact intent against accepted state. If already committed, acknowledge once. If confirmed absent, check conflicts before retry. If bounded reconciliation fails, retain uncertainty, edits and an actionable diagnostic. Withhold a saved/Home result and any second publication. |
| Different concurrent revision | Preserve accepted data and local edits. Offer the existing conflict/new-version or copy choice. |

Cancellation after commit cannot roll it back. A frozen unsaved trial keeps its separate identity.

## 7. Meaning of ready

**Ready for the stated OpenRC flight mode** requires whole-document validation, complete source/visual/physical closure, loader acceptance, coupled package-domain checks, supported controls/start/energy and applicable numerical and lifecycle gates. The preview names the start and estimated/calibrated status. Keep a source report, static preview or experimental compilation distinctly labeled. If a required gate is unavailable, name it and retain the valid editable result. A resolved choice stays question-free in M2/M5 drafts even when flight qualification is unavailable.

The release campaign qualifies the profile, laws, datasets and numerical domain. Pin its evidence and executable membership predicate to the profile/ready receipt. At import, evaluate every permitted behavior-affecting input, including inventory-derived CG/inertia and edited actuators/equipment. Restrict untested ranges. An inertia warning or static mass/span/thrust bounds cannot qualify arbitrary arrangements. The 240/480/960 Hz campaign belongs to development. AC-12's numerical gate is open. AC-FS-08…11 own qualification and end-to-end enforcement. [Creator gates](aircraft-creator.md) · [AC-12 evidence](../research/aircraft-creator/AC-12-numerical-campaign.md)

A qualified unsaved test flight needs the exact frozen candidate/launch identity. A saved usable aircraft also needs its confirmed Store revision and Home/restart coverage. Freeze actual field contents, normalized weather/seeds, backend/integration, energy and start/trim/release context through committed launch. Refuse or recheck a changed input while preserving the previous flight. [M6 and C26](flight-simulator-import-milestones.md#m6-qualified-frozen-trial)

## 8. Acceptance journeys

These are proposed checks. The owner column gives AC-FS work-package suffixes.

| ID | Independent setup and required result | Owner |
| --- | --- | --- |
| W01 | Select a permitted, complete, uniquely resolvable advertised source with an applicable qualified RC profile. OpenRC converts model/paint/controls/physics in-app. Reach the editable result with zero follow-up questions, save, reopen through Home after restart and fly via checked launch. | 03…11 |
| W02 | Give two equally valid variants or a missing external base, a nested dependency and a separate present-node cycle. Show only the relevant picker/locate action, group shared causes, identify cycles, skip proven optional absence and retain valid answers on resume. | 02/03/11 |
| W03 | Omit target size with and without an applicable default. Apply the editable default or ask for size once, respectively. Independent landmarks of a 10 m source converted to 1.5 m scale by 0.15 exactly once. | 06/07 |
| W04 | Compare missing target mass, invalid/conflicting source mass and invalid typed text. Apply the estimator only for eligible missing data. Retain errors and block hidden defaults or stale numbers. | 02/03/07 |
| W05 | Compare a documented rigid mapping with two plausible hinges. Check automatic binding against independent poses/signs. Ask one targeted question for the ambiguous hinge. | 06 |
| W06 | Edit span, mass request, battery position and equipment. Independently verify emitted inventory, CG, inertia, loading, margin and thrust/weight. Preserve fixed/locked items and expose infeasibility. | 07/08 |
| W07 | Uniformly scale a source outside aspect-ratio or topology limits. Diagnose the invariant incompatibility. Keep the wing and engines intact. | 03/07/08 |
| W08 | Override a resolved field, undo, restore automatic and save/reopen. Retain origin, history and exact revision, recompute dependencies and preserve source observations. | 02/07/10 |
| W09 | Cancel, retry, change source or edit during conversion. Exercise exact-input retry and same-path/same-version byte replacement. Reuse only verified matching work if caching is enabled. Changed inputs/rules need current results. Preserve edits and prior revisions, exclude incomplete/stale closure, bound cleanup and keep UI responsive. Apply W18 to interrupted publication. | 02/04/10/11 |
| W10 | Change only livery, then edit geometry. Paint preserves physical bytes. Geometry invalidates affected physical/visual checks and readiness. | 05/07/10 |
| W11 | Supply an unsupported decoder/law, missing closure or unavailable numerical gate. Show the specific limited/unavailable outcome. A generic template cannot enable readiness or launch. | 03/08/09/11 |
| W12 | Reimport changed source with manual edits and renamed control nodes. Show three-way conflicts, retain overrides, invalidate affected bindings, publish a new revision and keep the old version accessible. | 02/06/10 |
| W13 | In clean exported desktop installs without separately installed Blender, MCX, Python CLI or Microsoft SDK, convert the advertised source and run the conditional wizard within measured memory, time and cancellation bounds. | 04/05/11 |
| W14 | At 1080p, use keyboard/controller, change units and reject a numeric edit. Match slider and exact entry, preserve the physical value, usable focus and errors, and skip resolved screens. | 07/11 |
| W15 | Repeat W01 with absent, whitespace/control-only or overlong display metadata and duplicate names. Generate valid editable names without prompting. Distinct aircraft have distinct UUIDs. Retry/restart retains identity and reimport keeps the user's name. | 02/03/10 |
| W16 | Make invalid inventory mass, size or datum text the sole edit to a saved valid draft. Exercise save/reopen and backup recovery separately. Preserve dirty-until-saved status, text, unit, invalidity and history. Refuse stale publication/trial. A rejected recovery write retains unsaved state and departure choices. | 02/07/10 |
| W17 | Override a wing's mass and one position coordinate. Change size/profile, undo/redo, restore one property and save/reopen. Verify the restored property's current automatic value. Preserve the other override, update eligible size/position and independent origins, and compare inventory/CG/inertia with independent expectations. Out-of-envelope distributions lose readiness. | 02/07/08/10 |
| W18 | In separate attempts, fail before pointer commit, lose readback, interrupt after commit, or fail the subsequent draft save through quota/conflict. Reopen and verify accepted UUID/revision/record. Distinguish absent, confirmed and uncertain outcomes. Preserve a committed version across a draft failure and prevent duplicate publication or false rollback. | 02/10/11 |
| W19 | Inspect an ideal/estimated profile, edit motor/voltage/propeller/battery beyond its qualified combination and request unsupported rated behavior. Remove readiness and disclose unavailable limits. A 60 A hardware description supplies no enforced ESC limit. Borrowed 11×6 data remain borrowed on a nominal 12×6. If a rated-limit profile is advertised, independently test an exceedance. The initial ideal profile need not add such a law. | 07/08 |

M7 requires all applicable W01–W19 positive, negative and recovery journeys. Run W01/W13 on an exact authorized real source and original fixtures in clean advertised exports, including restart with the original unavailable, edit/new revision and checked flight. Keep content export rights separate from local conversion. Publish the tested source/profile and target envelope, retain end-to-end evidence, and measure completion rate, required questions and conversion time by source/profile and outcome. Earlier milestones close only their stated assertions. [26-case contingency matrix](flight-simulator-import-milestones.md#contingency-matrix) · [24 investigations](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/README.md)
