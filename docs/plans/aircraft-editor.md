# Aircraft experiment editor plan

**Status:** the Aircraft Workshop is usable today. It edits size, mass, power, controls, appearance, lighting, smoke and sound, and saves, compares and test-flies local variants. Editable hardware, component moves, full-fleet conformance, target-hardware performance and user acceptance are open. **Steps:** AE-00…26.

| Need | Home |
| --- | --- |
| Current player behavior, formats, storage and compiler policy | [Aircraft Workshop guide](../AIRCRAFT-WORKSHOP.md) |
| Smoke profiles, bounds and outlets | [Smoke guide](../SMOKE.md); its acceptance is in the [SM plan](../SMOKE-PLAN.md) |
| Physical schema, stable IDs and descriptor authoring | [Aircraft contract](../AIRCRAFT_CONTRACT.md#workshop-authoring-standard) |
| Commands for generators, tests and captures | [Workshop commands](../TOOLS.md#aircraft-workshop) |
| Importing new models | [Aircraft Creator plan](aircraft-creator.md) |
| RC blimp editing | [Airship plan](rc-airship.md) |

This plan owns the remaining work, the contracts that new work must keep, and acceptance.

## 0. Implemented slice and remaining acceptance

Delivered steps are listed in [section 6](#6-delivered-steps-and-evidence). This table holds what is still open.

| Steps | Remaining work |
| --- | --- |
| AE-01, AE-02 | Richer module composition and descriptor migration. Revalidate the fleet after propulsion-module changes. |
| AE-03 | Cross-platform process termination, partial filesystem writes, orphan and crash-staging maintenance, orphan-lock proof and power-loss durability. |
| AE-04…07 | A second compatible prescribed-RPM airframe fixture (see [section 5.6](#56-implementation-packages-and-order)). Wider combinations and refinement. |
| AE-08, AE-09 | AE-09e and AE-09f: full directional and controller journeys, constrained layouts, performance and user acceptance. |
| AE-10 | Full crash, replay, recording and longer-duration trial matrix. |
| AE-11 | Broader field, weather and configuration matrix, runtime reporting and native start-choice journey. |
| AE-11-R1 | Containment only: glow installations whose gear needs several contact substeps are refused. Composing glow events with contact subdivision stays unsupported. |
| AE-12, AE-13 | AE-12b, AE-12c, AE-13b and AE-13c: mount envelopes, component moves, ballast, guided measurement and geometry matching. |
| AE-14…18 | Editable propulsion, battery, turbine and control-package modules. |
| AE-19 | Current-fleet conformance, fresh-install, cross-platform package and migration matrix. |
| AE-20 | Domain and recipe coverage, refinement cost, field integration and any measured or physical claim. |
| AE-21, AE-21b, AE-22 | Aerodynamic packages, optional shape packages and shared recipes. |
| AE-23 | Broader size combinations, sustained flights, field clearance and isolated runtime cost. |
| AE-24 | Patterns, spinner and propeller-tip accents, preview scrubber, dense smoke overlap, general frame and GPU budget, platform and user acceptance. |
| AE-25, AE-26 | Twenty-airframe onboarding, then documentation closeout. |

## 1. Scope and delivery gates

The Workshop creates detached, experimental variants of a shipped aircraft. It preserves the source, explains requested and effective changes, and prepares each trial as a new validated flight. A numerically valid candidate is not a physical-validation claim.

| Gate | Steps | Exit condition |
| --- | --- | --- |
| V1 shared experiment loop | AE-00…10 | The Stik and the finite-glow Extra use their supported operations through one save, trial, return and rollback path. AE-06 and AE-07 separately keep two compatible prescribed-RPM fixtures |
| V2 current-fleet standard | AE-11…19 | Every eligible fixed-wing catalog entry passes binding, module, session, persistence and conformance checks. An ordinary supported aircraft adds data, assets and bindings, not editor behavior |
| V3 research and scale-out | AE-20…25 | Bounded tools and recipes stay truthful, the declared ranges are qualified, and a twentieth ordinary airplane is onboarded with the editor frozen |
| Closeout | AE-26 | Behavior, contracts, evidence and limits each have one linked home |

No gate needs a CAD editor, arbitrary physics scripts, cloud sharing, multiplayer or a new vehicle branch in the kernel. Rotorcraft stay outside airplane conformance.

## 2. Ownership and fleet onboarding

AE owns `app/workshop/`, `app/ui/workshop*.gd`, `app/data/workshop/`, `app/tests/test_workshop_*.gd` and `research/aircraft-editor/`. Extend these paths rather than adding a parallel subsystem. The [guide's source table](../AIRCRAFT-WORKSHOP.md#common-implementation-and-authoring-interface) maps each file to its job.

Physical schemas and generated bindings belong to the [aircraft-standardization track](aircraft-standardization.md) and the model owners. The menu shell, preferences, routing and localization belong to UI. `FlightSession` belongs to physics.

### 2.1 Common aircraft editing standard

- The validated physical model and the closed module registry decide which operations are available. Descriptor assertions must match that classification; they do not select a solver law or carry transformation rules.
- The compiler, recipe and launch path never branch on aircraft ID, name, maker, filename or inventory text. Catalog lookup and provenance may use IDs.
- Descriptors bind source bytes, module assertions, presentation identity and model manifests without copying physical values. Stable component keys survive an inventory rename or reorder; exact source and manifest pins still require regeneration.
- Saved variants keep their historical identity. They are never silently rewritten or rebound.
- A new physical capability needs an owned schema or module change and reusable tests.

### 2.2 Current fleet coverage

Catalog discovery defines the fleet, so new entries are checked automatically. Physical editing and visual registration are separate coverage. The guide lists the [supported adjustments and visual families](../AIRCRAFT-WORKSHOP.md#supported-adjustments).

- Size, dry-weight and power transforms need the prescribed-RPM capability, which only the baseline Stik provides today. The Extra 300S moved to finite glow, so its early scaling evidence is historical.
- The start matrix in the evidence covers the eight default configurations of its date and five Stik scale trials. All defaults passed runway and airborne starts. Stik 150% and 200% refused the runway and stayed available airborne. Later catalog entries need their own rows under AE-11 and AE-19.

### 2.3 Fleet onboarding and twenty-airframe proof

For an airplane that uses existing capabilities:

1. Create physical data, model manifests and assets through their source pipelines.
2. Declare its vehicle class and physical identities in the source contract.
3. Generate and check its Workshop descriptor.
4. Run catalog-discovered module, compiler, persistence, session and presentation conformance.
5. Record source identities, commands, results and limits in the evidence report.

AE-25 freezes the editor before onboarding the twentieth ordinary airplane. It passes only if that aircraft adds data, assets, bindings and evidence, with no airplane-specific editor branch, formula, recipe copy or screen change. Reaching twenty catalog entries does not close the gate by itself.

## 3. Delivery sequence and acceptance gates

These are the acceptance conditions for steps with open work. A step may split into smaller reviews, but its condition stays.

| ID | Work; dependency | Acceptance evidence |
| --- | --- | --- |
| AE-03 | Library, immutable revisions, delete and recovery; AE-02 | Interrupted write, corrupt record, stale delete, trash generation, duplicate identity and restart all keep a recoverable record |
| AE-06 | Prescribed-RPM propulsion transform; AE-04 | Power, RPM, thrust and trim bounds on two compatible airframes |
| AE-07 | Uniform geometry, virtual propeller and suspension; AE-05/06 | Six exposed Stik sizes plus a second airframe's declared envelope; derived geometry and mass checks; real session start |
| AE-09 | Library UI, routes, history and localization; AE-03/08 | [Section 5.9.7](#597-interface-delivery-and-verification) |
| AE-10 | Transactional trial, return, restart and frozen identity; AE-04/09 | Failed-start rollback, retained draft, correct trace and checkpoint identity |
| AE-11 | Runway-start qualification of the frozen trial; AE-10 | Default-fleet and Stik-scale matrix, selected-field and bounded-time fixtures. A refusal stays explicit and never falls back to another route |
| AE-12 | Component editing, ballast and mass/CG fitting; AE-05/10 | Independent first-moment and full-tensor oracles. Impossible targets, negative ballast and unsupported mounts reject. Hubs stay fixed in structural coordinates while their offsets follow the new CG |
| AE-13 | Match-my-airplane wizard and measurement provenance; AE-12 | Measured mass/CG round trip; unknown inputs stay estimated; reference chord and MAC stay distinct |
| AE-14 | Coupled shaft, thrust-axis and optional wake modules; AE-01/12 | No-op parity, source-backed ranges, correct composition with geometry, gear and loads |
| AE-15 | Electric motor and battery modules; AE-01/12, [BAT](battery-realism.md) | Fixed-voltage, OCV/resistance and pack-ECM behavior stay distinct; pack mass and energy, stiffness, reset/replay and unsupported combinations |
| AE-16 | Finite-glow 2T and 4T modules, independent of each other; AE-01/12 | Fixed-hardware transforms first; exact dependency identity, moving mass/CG, thermal and fuel lifecycle, reset/replay. Never apply 2T rules to 4T or the reverse |
| AE-17 | Turbine module and start/gear qualification; AE-01/12 | Spool, intake, timestep, identity and start modes without aircraft-specific editor behavior |
| AE-18 | Parameter pages generated from module definitions; AE-14…17 | UI, compiler and tests share bounds and labels; physical and rendered travel agree; radio shaping is applied once; unsupported operations are explained |
| AE-19 | Data-only bundles and read-only launch; AE-03/11…18 | Full fleet, migration, fresh-install and cross-platform proof. Bundles refuse executable resources and unsafe paths |
| AE-20 | Bounded experiments, sweeps and discovery; AE-10 | Results bind exact initial state, commands, environment and termination. Static outputs are labelled separately from scripted flights |
| AE-21 | Drag, polar, incidence and tail-law packages; AE-01/20 | Domain, trim, stall-join and numerical limits per field |
| AE-22 | Shared recipes, sweeps and seeded discovery; AE-20/21 | One recipe applies to compatible bases, explains incompatibility and searches within fixed bounds |
| AE-23 | Wider size combinations | Field clearance, sustained flight, 240/480/960 Hz refinement and isolated runtime cost. Ordinary aircraft bounds stay strict; only compiler-emitted dimensional transforms use the virtual context |
| AE-24 | Appearance, lighting, smoke, playback and reuse | [Sections 5.4](#54-small-delivery-slices-and-acceptance) and [5.8](#58-performance-and-evidence-gates). Appearance keeps physical identity and trace values unchanged |
| AE-25 | Twenty-airframe onboarding, cross-platform, accessibility and playtest; AE-19…24 | [Section 2.3](#23-fleet-onboarding-and-twenty-airframe-proof) plus fresh-clone and package checks |
| AE-26 | Consolidate guide, authoring standard and evidence links; AE-25 | Superseded planning text removed, evidence retained |

## 4. Cross-cutting acceptance rules

- Compile from a detached copy. Opening a draft never edits shipped files or a live flight.
- Classify every affected quantity as invariant, transformed by an identified rule, recomputed from dependencies, or unsupported. Reject incomplete transforms and conflicting writers.
- Validate the complete candidate with the aircraft contract, module validators, trim and start checks, and the selected session path.
- Bind a trial to its exact base, recipe, descriptor, compiler, dependencies and resolved model. Restart, replay and checkpoint restore use those frozen inputs. A changed dependency refuses the trial without deleting the saved variant.
- Prove no-op parity, independent transform arithmetic, invalid-input refusal and rollback. Do not validate a helper only by calling it twice.
- Compare effective datum, CG, hinges, rotor, hull and contacts in the real flight builder. A still preview does not prove flight alignment.
- Keep software consistency, measured aircraft data and pilot acceptance as separate claims, and record the tested envelope beside each result.
- Editor-only work never re-records golden flights. For physics or control tuning use the [flight logging workflow](../FLIGHT-LOGGING.md).

## 5. Planned player-facing work

**Product target.** Choose an aircraft, pick a supported preset, change a few understandable settings, preview, save a copy and test-fly. An idea becomes a requirement only when its bounded slice and evidence are chosen.

### 5.1 A simple editor first

- Show controls only where the aircraft registers the capability. Explain an unsupported control in a short reason.
- Keep technical parameters out of the first view. Presets come first; More options holds the rest.
- Distinguish a painted region from a wingtip shape that changes flight.
- Pending text never changes its target silently. Physical and visual edits share Undo, Redo and Reset.
- Preview playback never advances a flight or changes trial conditions.

### 5.2 Idea catalogue

Only pending ideas are listed. A change to hardware or aerodynamic shape follows its physical gate even when the control looks simple.

| Idea | Example | Gate or owner |
| --- | --- | --- |
| Stripes and patterns | Stripe, checker or roundel with an accent color | AE-24; bounded pattern regions and shader support |
| General names and numbers | "RC-27" on a declared panel beyond the fixed registration mounts | AE-24; no user-defined coordinates |
| Spinner and propeller-tip accents | Match a spinner to the tail | AE-24a; rotor and blur checks |
| Reusable palettes | Apply one palette to compatible slots, then reset one part | AE-24a/d; slot mapping |
| Mass and CG wizard | Move an allowed battery or ballast component | AE-12/13 |
| Battery, powerplant and propeller packages | Lighter pack; compatible engine; qualified diameter and pitch with matching blades | AE-14…17; BAT laws, load maps, inertia and clearance |
| Servo packages | Compatible servo mass, speed and response | AE-12/18; [servo plan](savox-servos.md) |
| Travel, response, flaps and mixing | Trainer or Sport throws; differential, flaps or airbrake | AE-18; input shaping applied once |
| Wingtip and tail shapes | Rounded tip, tip plate, winglet, fin or stabilizer package | AE-21b; geometry, aero and mass agree |
| One-change experiments | Suggest one bounded change while keeping locked settings | AE-22 |
| Glide and bench cards, goal recipes | Power-off glide; static thrust, RPM and torque; "lighter trainer" | AE-20/22/23; show predicted results and conditions |
| Build notes | Measured dimensions, weighing date and setup notes | AE-03/13; provenance separate from cosmetic data |
| Trial view presets | Choose an existing camera or HUD preset for the trial | AE-24d; [camera](camera-views.md) and [HUD](flight-overlays.md) owners |
| Preview scrubber | Move through the illustrative pass | AE-24b |

VQ keeps its [material-repair scope](global-performance-visual-quality.md#vq-02b--conditional-aircraft-repair); AE owns only per-build controls. Slot authoring follows the [customization bindings](aircraft-standardization.md#workbench-customization-bindings).

### 5.3 Smoke presets and understandable controls

The Workshop presets are Clear Trainer, Twin Ribbons, Tricolor, Tail Comet, Rainbow Burst and Classic Exhaust. An incompatible selection says why. The [smoke guide](../SMOKE.md#profiles-and-visual-controls) owns fields and ranges. These rules bind new presets:

- Turning emission off stops new puffs. Existing puffs keep their birth color, drift and fade.
- A show plume needs an authored show endpoint. It never activates engine exhaust or claims installed smoke hardware. Source endpoints keep their physical gates.
- Smoke controls describe visual fullness, timing and shape. Fluid volume and endurance belong to the [fuel plan](fuel-mass-balance.md).
- Profile, seed and timing have their own identity. Physical `.orfl` replay does not reconstruct GPU particle history.

### 5.4 Small delivery slices and acceptance

| Slice | Still needed |
| --- | --- |
| AE-24a — appearance | Patterns, spinner and propeller-tip accents; native readability of label fit at constrained sizes |
| AE-24b — smoke and preview | Dense overlap, wider materials and endpoints, old-puff color after live edits, scrubber, measured frame and GPU cost |
| AE-24c — airshow profiles | Native proof for multiple emitters: no double transform, material isolation, no stale plume, bounded cost |
| AE-24d — reusable profiles | Fresh-install, platform and migration matrix; broader fleet and GPU measurements for thumbnails |
| AE-21b — shape packages, later | Geometry, mass, CG, inertia, aero, hinges, hull, gear and trim agree; source limits and assumptions visible |

AE-21b is optional. It blocks AE-22 or AE-25 only if the chosen release advertises shape packages.

Performance displays distinguish measured inputs, static evaluator results and scripted simulation. Speed, climb, roll and endurance labels need a declared setup, duration rule and supported domain. A cosmetic preset never installs hardware, alters weather or adds stabilization.

<a id="55-presentation-contract-to-implement"></a>

### 5.5 Accepted presentation contract and remaining work

The contract is implemented in [`presentation.gd`](../../app/workshop/presentation.gd), which owns versions and bounds, and [`presentation_sources.gd`](../../app/render/presentation_sources.gd), which owns the pinned source list and engine version.

| Requirement | Rule |
| --- | --- |
| Separate records | The physical recipe keeps a closed allowlist. Recipe and presentation profile publish in the same immutable revision |
| Stable bindings | The companion declares exact paint targets, marking mounts and source/show endpoints with stable IDs. Names, labels, node order and runtime guessing cannot bind a slot |
| Provenance | Companion slots bind to the physical model-manifest hash. Cosmetic sources and the engine version sit in a separate proof package, so stale proof fails closed without changing physical identity |
| Physical identity | With the same physical inputs, changing only appearance leaves `trial_id`, physical bytes, model hashes, state and trace values unchanged |
| Presentation identity | Hash the canonical profile, binding hashes, seed and schedule policy separately. Library names are metadata; aircraft markings are content |
| Strict data | Refuse unknown keys or versions, duplicate slots, unsafe paths and unregistered IDs. Marking text is 1–12 supported EN/ES letters, digits, spaces or hyphens |
| Color | Store canonical sRGB `#RRGGBBAA`; convert once at the rendering boundary |
| Migration | Old records resolve to explicit legacy defaults without rewriting bytes. Newer versions or missing pins stay readable as unavailable and cannot launch. A migration creates a new copy and reports the change |

The [AE-00 investigation](../research/aircraft-editor/AE-00/README.md#official-sources-and-resulting-decisions) separates Godot facts from project policy.

### 5.6 Implementation packages and order

Deliver one reviewable slice with positive and negative proof before building on it. A subphase does not close its parent.

| Package | Next deliverable | Exit proof |
| --- | --- | --- |
| AE-03 durability | Cross-platform termination, partial writes, orphan-stage maintenance | Public save API, bounded staging cleanup and captured delete/restore keep passing. Never steal a lock by age or promote an uncommitted stage |
| AE-06/07 fixture | With the aircraft owner, choose a second genuinely compatible prescribed-RPM airframe | Two distinct airframes. Synthetic IDs do not count, and Extra scaling is not re-enabled to make a fixture pass |
| AE-08 | Broader imported and procedural families, supported transforms | Duplicate, dangling and unsupported slots refuse closed; native capture review |
| AE-12b — mounting evidence | AS owns a versioned, source-pinned mount declaration: component and mount IDs, LE-frame stations or envelope, supported hardware and mass, dated evidence. The v2 inventory rejects unknown fields, so do not add ad hoc bounds to it | One real battery or ballast case. Boundary, outside, NaN, duplicate and reordered-ID tests. No mount is inferred from a name or mesh. No movement control before the generator, schema, descriptor and export proof |
| AE-12c — movement and ballast | Opt-in evaluator that consumes the mount contract; keeps fuel-line ownership and structural propulsion points explicit | Independent first moments and six tensor entries, asymmetric cases, fixed hub/intake checks, visible alignment, real trim/start, tick refinement. A failed candidate leaves draft, flight and records untouched |
| AE-13b — guided measurement | Collect units, fuel state, datum and axis convention, date, instrument and evidence. Separate a measured component mass from one inferred by total mass/CG | Round trip keeps provenance and raw corrections. Impossible, ambiguous and underdetermined targets refuse before Apply. Keyboard, Spanish and 200% text journeys |
| AE-13c — expanded matching | Geometry and hardware matching after the relevant AS and AE-14…18 contracts. Do not hide a mismatch by changing aero coefficients, source CG, power or fuel | Frozen original and candidate, one reviewed Apply and Undo, baseline replay and same-input candidate evidence |
| AE-14…18 | One fixed hardware configuration per family, then supported replacements, then generated UI | No-op, dependency identity, mass/energy lifecycle, reset/replay and timestep limits before any engine, pack or Trainer/Sport preset |
| AE-20/22/23 | One compatible shared recipe, then broader sweeps | Every result records initial state, environment, tick/input tape, domain, stop condition and failure reason. Wide-scale optimization waits for refinement and cost proof |
| AE-21b.1 — shape feasibility, optional | List geometry, aero, mass, contact and hinge changes and missing data for one wingtip or tail package before UI work; AE-20/21 and AS/model owners | Independent mass and full-tensor calculations, trim/start and refinement agree with rendered geometry. Without source-backed coefficients the package stays experimental or unavailable |

### 5.7 Required test matrix

Focused `test_workshop_*` suites cover the logic. Extend them for these cases; rendered, performance and user gates are separate.

| Area | Cases to keep or add |
| --- | --- |
| Profile (AE-02a) | Equivalent inputs give identical identity; one changed color, text or seed changes presentation identity only. Unknown keys or versions, booleans as numbers, nonfinite values, duplicate slots and stale manifests refuse. RGB converts once and alpha is unchanged |
| Bundles (AE-24d.2, AE-19) | Malicious, malformed, duplicate, trailing and oversized input; unsafe paths; unknown IDs. A refusal leaves draft, library and original untouched, and imported paths never reach `ResourceLoader`. Add missing or changed slot proof, fresh package and path-case behavior |
| Store (AE-03a/b/c) | Cut points for first save and update, corrupt current and backup, stale revision, selection change during delete, clock reversal, orphan versus active lock, exact trash restore. No overwritten revision, wrong-target delete or lost recoverable record |
| Bindings (AE-08a, AE-24a) | Preview A cannot alter preview B, a trial or shared materials. Expected transforms are independent |
| Smoke and clock (AE-24b/c) | Source/show gates, frame discontinuities, long frames, no catch-up or double queue, no frozen or immortal plume, bounded resources |
| Trial isolation (AE-10a) | Two profiles, one physical recipe and one input tape give identical physical bytes and state. A detectable failure before activation restores flight, recorder, camera, audio and input. A dependency replaced between freeze and build is rejected. Device or GPU failure after activation is outside the rollback guarantee |
| Starts (AE-11) | Assert the route actually committed. Checking flyability after a fallback is not evidence. Half-power airborne requests refuse; a missing runway refuses only that choice |
| Experiments (AE-20) | Candidate caps, exact trial, solver and build identities, failure reports; outputs labelled as fixed-tick software results |

### 5.8 Performance and evidence gates

- The [VQ/DT targets](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c) are authoritative. The combined new-visual allowance is **+0.5 ms frame p95**, while the 60 Hz profile still meets p95 ≤18 ms, p99 ≤25 ms and simulation/wall 0.99–1.01. This is not an allowance per emitter or preset. The 500 µs/tick physics gate is unchanged.
- All active smoke entries share 768 particle slots. That is an allocation bound, not a quality or cost result. If supported endpoints miss the budget, reduce exposed choices or get a measured budget decision. Reconfiguration never silently recolors or erases old puffs.
- The [pinned 4.7.2 Compatibility renderer](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/gles3/storage/particles_storage.cpp) lacked manual `emit_particle`, subemitters, built-in ribbon trails and 3D SDF particle colliders, which is why the project uses a swept-birth shader. Recheck the current engine before replacing it. World-space endpoints must not receive the emitter transform again, and `CUSTOM` channels keep their phase, age, random and opacity meanings.
- For each adopted preset record allocation, enabled slots, maximum life, visible bounds, birth density, overdraw and paired frame distributions using the [baseline protocol](global-performance-visual-quality.md#baseline-protocol): 10 s warmup, 60 s sample and at least three alternating pairs, plus a separate uncapped diagnosis. Report inconclusive if variability hides 0.5 ms.
- Exercise calm and gusty wind, the 150/300/600 m LOD boundaries, offscreen aging, dense overlap, all supported cameras and longest-life settings.
- After warmup, 20 Home/Fly/Workshop/reset cycles show no unexplained growth. DT-12 separately requires 50 cycles and a 30-minute soak.
- GPU pixels need a stated same-renderer tolerance, not cross-driver bit identity.

### 5.9 Menus, workflow and visual design

The six pages, on-demand library, large preview and loss guards are delivered; the [guide](../AIRCRAFT-WORKSHOP.md#using-the-workshop) describes them. AE owns these screens and reuses the [shared menu shell](menu-redesign.md#7-screen-flows-and-behavior), `ScreenStack`, theme, scale and device routing. Do not add a second theme, modal manager, input router or preferences store. New pages appear only when their capability exists.

#### 5.9.1 Information hierarchy and destinations

- Page order: Appearance, Lighting, Smoke, Mechanical audio, Flight setup, Compare. After an aircraft change keep the current page if supported; otherwise select the first supported page and say why.
- One active build spans all pages. There are no separate appearance, smoke and flight builds.
- Browsing the library never replaces the editor. Open and New build are explicit and pass the loss guard.
- Test fly is the one primary action. Saving is optional before a trial, and a name is needed only to save.
- Starting a build never changes Home's selected aircraft or the retained flight.
- The part list is authoritative and works without a mouse; picking on the model is a convenience.

#### 5.9.2 Layout and inspection

- The aircraft dominates. Inspect aims for about 55–75% of usable preview width with every tip, tail and gear visible, and preview areas of at least 900×520 at 1080p and 560×320 at 720p with default text.
- When content does not fit, use View/Edit destinations on the same draft instead of shrinking controls or the aircraft. Only the inspector or library body scrolls. There is no horizontal form scrolling or nested scrolling.
- Apply the shared canvas scale once. Resize, language and text changes keep page, draft, selection and focus, and never alter recipe values.
- Compare size uses one camera, pose, grid and zoom fitted to the larger model, so two sizes never look equal.
- No automatic orbit, and no camera travel on each slider change.

#### 5.9.3 State and action rules

- Track draft origin, changed content, validation, operation and preview state separately. A saved build can be readable but unavailable for a new trial. A preview failure differs from a physical-validation failure.
- "Changed" compares the full persisted payload with its baseline: source identity, recipe, profile, name, pins and compiler. Camera, page, scroll, selection and playback do not count. An empty undo stack alone does not prove a clean draft.
- External drift marks a build unavailable. It never rebases the payload.
- A pending operation disables repeated Save and Test fly, and a stale result cannot overwrite a newer draft. Offer Cancel only where cancellation exists.
- Every route that abandons a changed draft uses the same guard: Save and continue, Discard changes, or Cancel with safe focus. Capture the destination first. An invalid draft cannot use Save and continue.
- On quit, resolve the draft decision before stopping recorders, including when the editor is detached during a trial. Erase the draft only when the transition commits.
- After a failed trace save, say that recording has stopped. Keep the trace and offer Stay, Retry save or an explicit discard. A second Back or close press never counts as discard. Trial and retained-flight recordings have separate outcomes. Streaming `.orfl` recovery keeps its own rules.
- A delete shows the captured name and revision and never follows a newly highlighted row.

#### 5.9.4 Page design and understandable copy

- Compare shows changed values first with units. A missing value is unavailable with a reason, never zero.
- Status says what happened and what to do next. "Ready" means accepted for this experimental session, not physically validated.
- Keep one blocking summary, field-level corrections and optional technical Details. Do not show raw JSON, stack traces or solver terms in the normal journey.
- Hardware packages, the CG wizard and response controls appear only after their physical gates.

#### 5.9.5 Visual language, feedback and motion

Use the shared theme tokens and type roles. Amber marks the primary action and focus; selection also needs an underline, border or label. Reserve danger styling for deletion, discard and blocking errors. Keep a neutral, well-lit background and a readable grid. Fades never delay input or errors, and automatic focus makes no sound. Motion and preview costs stay inside [section 5.8](#58-performance-and-evidence-gates).

#### 5.9.6 Input, focus and accessibility

- Define focus neighbors after reflow. Lists take navigation, sliders take value changes, text fields take typing, and Enter activates only the focused action.
- Back resolves the top popup, then an uncommitted edit or expanded view, then the exit guard. Each event is consumed once. If a focused control disappears, focus moves to the nearest visible group.
- An unavailable field has a reachable reason; do not assume a disabled button can take focus.
- Radio flight channels never drive menus, and held AUX never leaks into a trial.
- Targets: ≥4.5:1 for essential text and ≥3:1 for focus and boundaries on the actual background, EN/ES with 30–40% text growth at 100/150/200%, reduced motion and opaque mode. Design references: [XAG 112](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/112), [XAG 102](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/102), [WCAG focus order](https://www.w3.org/WAI/WCAG22/Understanding/focus-order.html) and [error identification](https://www.w3.org/WAI/WCAG22/Understanding/error-identification.html). These are targets, not a certification.

#### 5.9.7 Interface delivery and verification

AE-09a…d and AE-08b are delivered. Two subphases remain:

| Subphase | Required proof |
| --- | --- |
| AE-09e — input and localization | Keyboard-only end-to-end journey; Xbox and DualSense routing; focus at every breakpoint and popup; loss and reconnect; held Accept/Back/AUX isolation. Hardware claims need real devices |
| AE-09f — native and user acceptance | The matrix, journeys and review below; accurate trial-return and trace-recovery labels; restored focus; owner review that the too-small preview reported in [UI-29-R3](../research/menu-investigations/UI-29-R3/README.md) is resolved |

**Native matrix.** EN/ES at 1920×1080 and 1280×720 with 100/150/200% text; real fullscreen 3840×2160 and ultrawide at default text; one small-window case at 200%. Include opaque and reduced motion, long labels, an empty library, unavailable and invalid builds, pending and failed states and an open popup. Record actual output, DPI and logical canvas.

**Journeys**, each by keyboard and by a supported menu pad:

1. Stock → one edit → Undo/Redo → Save a copy → reload.
2. Twin Ribbons → change an emitter → playback → reset and undo.
3. Unsaved valid edit → choose a start → Test fly → Pause → the same editor.
4. Changed build → open another → Cancel.
5. Invalid edit → review and correct, or discard, without losing the saved build.
6. Stale save or delete and a failed trial keep the right target.

Assert retained simulation state, recording ownership, draft, page, focus and destination.

**User review.** At least three first-time users complete the physical and appearance/smoke journeys. Target ≥90% unassisted completion, no critical loss or wrong launch, and owner approval of model visibility and copy. Check that users distinguish Save from Test fly and puff lifetime from burst duration. Report the small sample. Measure warm page switching separately from cold model loads.

## 6. Delivered steps and evidence

| Steps | Outcome | Evidence |
| --- | --- | --- |
| AE-00, AE-00a | Source audit, engine facts, diagnostic baseline | [AE-00](../research/aircraft-editor/AE-00/README.md) |
| AE-01…10 initial slice, AE-10a | Descriptors, compiler, store, trials, first UI, frozen visual trial | [AE-01–10](../research/aircraft-editor/AE-01-10/README.md) |
| AE-01-R1 | Per-surface control travel | [AE-01-R1](../research/aircraft-editor/AE-01-R1/README.md) |
| AE-03a, AE-03b | Library save boundaries, revision-bound delete and restore | [AE-03a](../research/aircraft-editor/AE-03a/README.md) |
| AE-03c | Draft recovery snapshot | [AE-03c](../research/aircraft-editor/AE-03c/README.md) |
| AE-08b, AE-08-R1, AE-09a, AE-09b, AE-09c, AE-09d, AE-09d-R1…R5 | Inspection, library, guards, history, neutral light; preset, name, Lighting-text and unavailable-build repairs | [AE-08b/09](../research/aircraft-editor/AE-08b-09/README.md) |
| AE-11 | Runway and airborne start qualification | [Guide](../AIRCRAFT-WORKSHOP.md#supported-adjustments) · [test](../../app/tests/test_workshop_starts.gd) |
| AE-11-R1, AE-12a, AE-13a | Glow contact admission; measured masses at fixed stations and proposal-only solve | [AE-12/13](../research/aircraft-editor/AE-12-13/README.md) |
| AE-19, AE-20 first slices | Strict bundles, read-only launch, bounded experiments and command line | [AE-24](../research/aircraft-editor/AE-24/README.md) |
| AE-23a, AE-23b | Virtual size, 35–225% and then 10–500% | [AE-23a](../research/aircraft-editor/AE-23a/README.md) · [AE-23b](../research/aircraft-editor/AE-23b/README.md) |
| AE-02a, AE-08a, AE-24a.1, AE-24a.2, AE-24b.1, AE-24b.2, AE-24c.1…c.3, AE-24d.2 (SM-10…15) | Profiles, slots, paint, registration, smoke, isolated pass, timing, emitters, portable files | [AE-24](../research/aircraft-editor/AE-24/README.md) |
| AE-24d.1 | Library reuse and isolated thumbnails | [AE-24d.1](../research/aircraft-editor/AE-24d-1/README.md) |

Put each new report under its step in `docs/research/aircraft-editor/`, link it from the [research index](../research/README.md), and state whether the gate is complete or partial. Leave dated results as recorded.
