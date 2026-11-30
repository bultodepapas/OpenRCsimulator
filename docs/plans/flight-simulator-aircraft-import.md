# Flight Simulator aircraft import and RC conversion plan

**Scope:** proposed AC-FS architecture, source adapters and RC construction. **AC-FS-00 research/design is delivered; AC-FS-01–15 are unimplemented and no Flight Simulator aircraft is qualified.** Current Creator foundations are described below. The [roadmap](../../ROADMAP.md) owns project priority, the [wizard](flight-simulator-import-wizard.md) owns product behavior and W01–W19, and the [qualification contract](flight-simulator-import-milestones.md) owns M1–M8, budgets, contingencies and evidence.

The [original investigation](../research/aircraft-creator/flight-simulator-2026-11-16/README.md), [24 follow-up investigations](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/README.md), [26 pinned code cases](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md) and [20 game/pipeline studies](../research/aircraft-creator/flight-simulator-2026-11-16/game-repository-survey-2026-11-17.md) retain dated findings, primary sources and proposed fixtures. None selects a converter or proves compatibility. [Consequential decisions and rationale](../decisions/aircraft-import.md#flight-simulator-import-performs-conversion-inside-the-application)

## 1. Product result

The owner-approved goal is **select supported source → automatic in-app conversion → unresolved questions only → editable RC aircraft → checked flight and saved usable revision**. Complete, unambiguous supported input with an applicable declared RC profile requires zero follow-up questions. Source selection and final Save/Fly are ordinary actions. Automatic inputs remain editable; their origins and dependent recomputation remain visible.

### First completed feature and development increments

The first release must handle a bounded, documented **MSFS 2020 source profile**, including its qualified visual/material dependencies, inside OpenRC. AC-FS-04 must select a redistributable app-owned runtime and admitted subset. Prepared GLB plus readable CFG remains an engineering or optional recovery route. Requiring an external converter, manual CFG edits or a user-prepared GLB does not complete the automatic feature.

The first flight domain is a conventional aft-tail, single-tractor electric RC airplane with finite energy and Airborne/Hand-launch starts. A declared **Create an RC version** profile may choose target span, estimated construction and supported equipment. An ideal/estimated power profile may qualify for simulation with borrowed data and unmodeled ratings disclosed; real hardware validation is separate. Preserve the source facts and give the RC design its own identity. Do not remove engines, change topology, invent controls or clamp explicit values to fit a package.

### Availability states

| Result | Meaning and gate |
| --- | --- |
| Analyzing/converting | Bounded, owned source and jobs; responsive progress and cancellation. |
| Needs input | An actionable unresolved dependency or target choice. Resolved inputs do not require confirmation. |
| Converted/editable | Admitted visual and recoverable authoring draft, with origins and blockers. |
| Ready for supported flight | Exact candidate passes the applicable domain, numerical and check-to-launch gates. An unsaved trial is allowed. |
| Saved usable aircraft | Published revision supports Home, restart, reopening, new-version editing and flight. Portability and advertised packaged targets pass. |
| Calibrated RC configuration | Independent installation measurements and held-out flight evidence support a bounded handling claim. |

Visual, source-observation and physical outputs retain separate status and identity. Runtime admission uses qualified recipes and exact candidate inputs; it does not rerun the research campaign on every import. [Completion rules](flight-simulator-import-milestones.md#completion-rules)

## 2. Existing foundations and dependencies

The [Creator guide](aircraft-creator.md) owns current source-specific status. Direct [model admission](../../app/workshop/creator/source_importer.gd) accepts bounded captured STL/GLB; ClearView ZIP and Phoenix model routes have separate adapters. No FS package adapter is installed.

| Existing boundary | Reuse and remaining FS work |
| --- | --- |
| Source/visual admission | Capture once, inspect owned bytes, validate self-contained GLB/PNG, then build fresh runtime instances. Normalized FS output must pass the same boundary; source glTF, external textures, skins and animations cannot pass through unchecked. [Preflight](../../app/workshop/creator/glb_preflight.gd) · [Player visual builder](../../app/workshop/creator/visual_builder.gd) |
| ZIP/cancellation | Review the bounded [ClearView reader](../../app/workshop/creator/clearview/archive.gd) before sharing it. Its dialect, ASCII paths and capacities do not establish FS support. |
| Source declarations | The [observation envelope](../../app/workshop/creator/clearview/observations.gd) is closed and ClearView-specific. Generalizing it requires versioned provider validation and coordinated readers. |
| Placement/rigid movement | Reuse explicit orientation, positive uniform scale, leading-edge datum and limited role/node/pivot bindings. [Placement](../../app/workshop/creator/placement.gd) · [Parts](../../app/workshop/creator/visual_parts.gd) |
| Authoring/physics | [Definition](../../app/workshop/creator/definition.gd), [packages](../../app/workshop/creator/packages.gd) and [compiler](../../app/workshop/creator/compiler.gd) produce ordinary v2 aircraft. Multiple estimated airframe/power packages and source-derived routes exist; each has its own domain. FS field adoption and editable equipment still need qualification. |
| Raw edits | [Authoring](../../app/workshop/creator/authoring.gd) already retains rejected inventory mass/position text in snapshots and dirty state. Size/datum raw buffers and complete history remain part of the [wizard's recovery work](flight-simulator-import-wizard.md#5-editable-results-and-coupled-recomputation). |
| Trial/publication | Unsaved reference-backend trials and immutable storage exist. [Compiled publication](../../app/workshop/creator/compiled_publication.gd) reproduces physical bytes for its supported servo-v4 path; that path excludes source observations/installations. [Published starts](../../app/workshop/creator/published_trial.gd) remain unavailable for every Creator aircraft. |
| Home/portability | AC-18/19/20 own saved-flight admission, the Creator bundle and exported-platform journeys. Stock Workshop variants and skins have separate contracts. |

**AC-12 remains a flight dependency.** Its preregistered campaign did not pass. Qualify the selected domain through its owner, or preregister and pass a separately specified domain. Retain failed results; changing thresholds after a run cannot convert it into a pass. Parsing, compilation or successful trim is insufficient. [Numerical and lifecycle gates](aircraft-creator.md#6-gates)

Creator already has fixed-gear/runway slices and source-specific Phoenix flaps. These do not expand the first FS domain automatically. Stock Workshop scaling is restricted to its supported propulsion contract. Reuse AC/AE services instead of adding another Store, Home catalog or package format. Importer work preserves the 240 Hz float64 kernel, ordinary aircraft loader and stock generators. New imported trials use `gdscript_reference`; stock native qualification does not transfer.

## 3. Compatibility policy

Record source form, detected dialect, exact aircraft revision and achieved result. Installation branding, declared version and file extension cannot establish support.

| Source family | Proposed route and boundary |
| --- | --- |
| MSFS 2020 authoring source | First automatic subset: readable CFG plus qualified glTF, materials, model XML, LOD and dependency closure. |
| MSFS 2020 built Community package | Inspect accessible data and actual visual encodings. Built glTF is not necessarily authoring glTF; request an authorized export where needed. The official authoring importer excludes package-built input. |
| FSX boxed/Acceleration/Steam | Later legacy adapter; CFG/prepared geometry can support interim reports. Qualify MDL/AIR dialects separately; Steam branding proves no equivalence. |
| Prepar3D | Later version-qualified adapter. Custom systems, PBR and AIR behavior require explicit coverage. |
| FS2004/FS9 | Later older MDL/AIR/animation adapter; no universal native reader commitment. |
| MSFS 2024 running a legacy package | Route by the detected legacy form. |
| Native MSFS 2024 authoring source | Later common/preset/attachment/livery composition, substitution and material/texture adapter. |
| Livery/enhancement mod | Require its separately supplied base closure; the patch may contain no aircraft. |
| Protected/encrypted package or incomplete stream cache | Explain unavailable input and request an authorized export. No decryption, cache reconstruction, installer execution or access-control workaround. |

These are design candidates, not a supported-formats list. The [source/version matrix](../research/aircraft-creator/flight-simulator-2026-11-16/README.md#version-and-source-matrix) owns evidence and uncertainty.

Initial flight conversion excludes helicopters, VTOL/tiltrotors, custom WASM/DLL flight models, multiple engines, jets/turboprops, unsupported mixers, compound/biplane lifting systems, flexible surfaces, flight-control computers and cockpit/gauge systems. An admitted exterior may have a limited preview outcome. Each additional flight law/layout needs AS/AC/physics work; retracts follow fixed-contact and deployment qualification.

## 4. Architecture

```mermaid
flowchart TD
    A["Local source selection"] --> B["Bounded capture and dependency resolution"]
    B --> C["Visual source adapter"]
    B --> D["Versioned source observations"]
    C --> E["Creator GLB admission and preview"]
    D --> F["RC construction and gap resolution"]
    E --> F
    F --> G["Existing compiler and flight gates"]
    G --> H["Trial and immutable saved revision"]
```

Adapters stay upstream of Creator. Imported scripts remain inert; adapters cannot change global weather/controls, generate executable GDScript or add simulator-specific branches to `Simulation`. Actual OpenRC control and shaft state drives presentation.

### 4.1 Source capture and dependency graph

Select explicit local roots or a supported ZIP, then resolve a unique aircraft/variant automatically. An optional prepared GLB association is user-declared unless common source evidence establishes it. Work offline after selection. Later stages consume captured owned bytes.

Capture a bounded dependency closure with root/origin, normalized relative path and SHA-256 per file. Rooted no-follow access or a reviewed equivalent must reject symlink/reparse escapes and replacement races. Check per-file and whole-closure stability before/after capture, including additions, removals and a file changing while another is read. Refuse observed changes. Such checks cannot establish a globally atomic revision against every concurrent writer: describe independently captured files unless an actual snapshot or established quiescence supports more. ZIP admission checks structure, CRC and actual expansion without blind extraction.

Resolve active manifests/layouts where present, selected `[FLTSIM.n]`, effective CFG, `model.cfg`, exterior XML/LOD, buffers, textures, fallbacks and base aliases. Legacy sources can lack manifests. Record ordered overlays, variant/livery, declared host and resolution-rule version; directory order and a file list are neither precedence nor authentication. Preserve effective, overridden and invalid declarations before deriving lookup maps. Generated files and unsupported expression semantics are separate problems: supplied authorized output may resolve a missing file while its semantics remain unsupported. Source build scripts stay inert. [R07/R08](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/aircraft-mod-cases.md) · [R19/R20/R23](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/packages-and-tools.md) · [C02–C07](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#aircraft-and-build-system-cases)

Resolve dependency references relative to their declaring file under the pinned dialect. An in-root `..` sibling reference can be valid; archive extraction traversal cannot. Reject actual root escape, absolute/UNC/URL references, cycles, same-root normalized collisions and unresolved same-tier alternatives. Retain distinct origins when qualified overlay rules allow them. Try exact names first; a unique case-insensitive fallback must be recorded. Freeze directory/ZIP encoding and normalization rules, preserve original name bytes and test NFC/NFD/case-fold representability on the actual filesystem. Missing inputs stay missing; do not search other installations, download replacements or borrow another aircraft. [C01](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c01) · [C25](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c25)

Where supported, build a bounded metadata index before decoding the selected meshes/images, reusing those bytes in the final stability-checked closure. Keep visual, livery and physical selections independent under their compatibility rules. A removed/invalid explicit selection becomes unresolved. A new source creates a new capture/generation. Retain per-model and per-stage outcomes even when a unique source or retained selection avoids the picker; the selected variant keeps its own identity.

Each edge retains declaring file/location, logical target, selected/overridden origins, role, rule and affected capabilities. Distinguish missing nodes, cycles, conflicts and ambiguity; group shared causes without hiding independent failures. Required/optional roles and fallback need qualified semantics. Optional absence may need no question; it cannot excuse a corrupt required overlay. Diagnostic exhaustion reports incomplete analysis. [G02/G04/G12 and dependency cases](../research/aircraft-creator/flight-simulator-2026-11-16/game-repository-survey-2026-11-17.md#reuse-decisions-carried-into-the-plan)

Freeze source, parser, decoder and cancellation budgets before the corpus campaign. The [resource contract](flight-simulator-import-milestones.md#resource-and-responsiveness-contract) owns FS budget qualification and reports the current Creator limits and ClearView ZIP investigation baseline. [Creator's limit policy](../../app/workshop/creator/limits.gd) remains the authority for runtime admission. These are separate from measured FS capacity. Qualified LOD selection/reduction may fit a larger bounded source into the existing normalized-output limits; an oversized result needs refusal or optional preparation, not an unmeasured limit increase.

### 4.2 CFG/XML readers and source observations

Use bounded data parsers with complete finite numeric tokens, explicit encoding/BOM policy, comments, quoted strings, case-insensitive keys, indexed/repeated records and source locations. Retain raw text/order and unknown observations. Diagnose duplicates and apply only documented version-specific precedence. Split/embedded CFG sections, defaults, model selectors and custom-flight-logic indicators precede physical interpretation. Performance prose is not a numeric authority.

Separate declared simulator family/build, detected package/model dialect and CFG section version. A section's `major=6.0` does not identify FS6 or native MSFS 2024; indistinguishable legacy sources remain `fsx-family/unknown`.

The semantic registry keys family/build, section/field, mode, flags, defaults and subsystem role. Sign, magnitude, normalization and autopilot uses can differ. Retain the `pitch_moment_delta_elevator` modern-model exception and `point.N[9]` ratio/feet switch under `set_max_compression` as qualified counterexamples. Disputed roles remain unknown. Record declared visual/CFG/runtime discrepancies; geometry cannot establish hidden shaft state, blade count or completeness. [R10/R11](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/aircraft-mod-cases.md) · [R16/R18](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/physics-and-calibration.md)

Reject XML DTD/entities/external resolution and bound depth/text/references. Parse supported declarative structures only. Behavior/RPN expressions, HTML/JavaScript, WASM/DLLs and installers remain unexecuted. Essential pose, controls or FDM dependencies that lack an adapter retain a limited/refused result.

AC-FS-02/07 extend the shared provider-discriminated observation and field-adoption contracts with AC-CV. Today's authoring evidence accepts `manual`, `measured` and `estimated`, with generic source strings. Version Authoring, Definition, Compiler, UI, Store and readers to retain adopted field identity, mapping history and evidence through physical emission; a provider envelope alone does not enable adoption. Keep history outside the closed v2 quantity and reference it through `source`. Refuse unsupported reader versions without losing evidence. Extraction, evidence kind and flight qualification remain separate.

Property ownership is also distinct from evidence. Current inventory recomputation preserves or replaces whole items by `kind`. The FS contract must preserve a manual mass while recomputing that item's estimated position/size, without freezing or relabeling unrelated properties. [Editing and merge rules](flight-simulator-import-wizard.md#5-editable-results-and-coupled-recomputation)

### 4.3 Visual normalization

AC-FS-04 selects a qualified app-owned normalizer; both automatic output and optional prepared GLB pass Creator admission. Inspect container, accessor encodings, index slices/base vertices, buffer bounds, graph, selected scene, matrix/TRS and required extensions before allocation/decoding. A `src` directory or integer storage type does not establish a supported encoding.

Choose an exterior/LOD automatically when active declarations and its role uniquely justify the selection. An admitted limited preview may retain unknown completeness without asking the player to repeat a resolved choice. Inventory each candidate's closure, geometry/image cost and unsupported features. Independent expected parts, source correspondence or player confirmation support completeness; otherwise it is unknown. Exclude cockpit/collision/effect helpers by role. Qualified reduction must preserve required silhouette, UVs and distinct moving parts.

Convert admitted materials to Creator core PBR and embedded checked PNG under profiles specifying codec/extensions, channels, color space, UV transforms, normals and alpha. DDS decoding alone does not implement MSFS materials; 2024 KTX2 needs its own gate. Unsupported required extensions block completion; optional omissions require a valid reported fallback. Keep image indices through missing files and distinguish zero factors from absent fields. Count all retained/engine-built nodes and unreferenced meshes against output limits.

Retain captured originals and source-to-output part/material correspondence. Use independent asymmetric UV/normal/ORM/alpha fixtures and bounded inspectable references. Optimizer flags, substituted textures or repaired-away references do not prove fidelity. Pin validator versions/options and require complete applicable checks: zero errors can coexist with informational unknown extensions or a truncated report. Standards validation, Creator admission, visual fidelity and flight are separate results. [R01–R05](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/visual-and-legacy.md) · [R21/R22](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/packages-and-tools.md) · [C09–C19/C23](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#converter-and-validator-cases)

Do not bundle SDK compilers or SDK aircraft samples. Compare licensed existing tools before writing a converter. The separately licensed Asobo Blender plugin, Blender/Khronos export, ModelConverterX and DirectXTex remain optional author-operated preparation/reference candidates with documented limits. The automatic route must ship its required runtime and pass clean exported-build checks without those tools installed. Pin versions after the conversion, dependency/license and workspace spike. [Tool assessment and primary sources](../research/aircraft-creator/flight-simulator-2026-11-16/sources-and-examples.md#tool-assessment)

### 4.4 Placement, dimensions and articulation

Resolve nose/up/right, source physical span, target span, neutral pose and leading-edge datum through qualified rules/profile; show landmarks and ask only about unresolved intent. A mesh bounding box can include antennas, propellers or folded wings. Keep CFG datum, mesh origin, leading edge, ARP and loaded CG distinct.

Use **source units/frame → source physical coordinates → target scale → OpenRC leading-edge frame**. Record model-unit calibration separately from RC scale. Transform vertices, normals, winding, pivots, controls, landmarks and proposed contacts consistently. Bake reflections correctly before positive-scale admission or refuse them. Final trial presentation scale stays one; values already entered in physical units are not scaled again.

Qualified source animation/XML mappings may identify roles. Check automatic bindings at neutral/midpoint/endpoints and propeller direction; ask only for ambiguity/correction. Current rigid bindings use mesh-bearing nodes or proper-subset groups, their own origins and local cardinal axes, limited roles and no overlapping bound ancestors/descendants. An unsupported hinge needs explicit re-pivoting/normalization or an AC-17 extension. Skins, morphs and animation cannot pass directly; static preview requires an admitted rigid result. Copying keyframes cannot establish control mechanics. [Current binding contract](../../app/workshop/creator/visual_parts.gd)

Track file/node/instance correspondence through normalization and engine construction. Duplicate names or reordered siblings cannot swap bindings; unverifiable reimport requires remapping. Conditional visibility, hydraulics and custom FDM stay separate from the target RC law. [C03/C07/C24](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c24)

### 4.5 Dependency readiness and reuse of derived work

AC-FS-02/03/04/05/10/11 own this boundary; AC-FS-07 owns field recomputation. Reuse [Authoring](../../app/workshop/creator/authoring.gd), [result envelopes](../../app/workshop/creator/result.gd) and [Store](../../app/workshop/creator/store.gd). A general asset framework or second catalog is not selected by the [G01–G20 survey](../research/aircraft-creator/flight-simulator-2026-11-16/game-repository-survey-2026-11-17.md).

A stage's own completion and required transitive readiness are separate. Pending/failed edges retain cause and generation; terminal results wake matching consumers only. Placeholders, dropped records or log messages cannot satisfy dependencies. Correct uncached execution comes first; reuse is optional and justified by measurement.

| Reuse contract | Required behavior |
| --- | --- |
| Key | Versioned exact-byte identity of relevant inputs/dependencies, source-reference context, variant/LOD, resolution rules, positive/negative presence observations, stage/schema, effective tool/codec/engine/options and consumed target/profile inputs. Names, UUIDs, timestamps and watchers are insufficient. A new capture rechecks membership and absence. |
| Entry | Completed bounded output plus identities and recipe/validation versions. Verify integrity/applicability and reconstruct accepted handles through current admission. Serialized `ok`, old readiness, failed/cancelled stages and earlier valid numeric edits cannot authorize a current invalid draft. |
| Lifetime | Start with job-local completed-stage reuse; cross-generation running-task sharing is unnecessary. Bound count, bytes and lifetime, including old previews/cache in peak use. Evict only owned unreferenced derivatives; preserve accepted Store objects, drafts and history. |
| Recovery | Rebuild corrupt/incompatible entries from available captured inputs. Missing input needs recovery guidance, never a replacement download. Persistent caching needs separate ownership/quota proof. |
| Isolation | Share immutable geometry only for matching content/semantics/options. Retain every instance's transform/control identity; isolate mutable nodes/materials/paint. Defer GPU work for physical-only data without dropping required inputs or accounting. |
| Equivalence | Recompute declared dependents, not assumed independence from names or equal values. Prove equivalence to uncached output before claiming speed. A correct uncached retry can pass within the same budgets. |

[Resource ownership and full drain](flight-simulator-import-milestones.md#resource-and-responsiveness-contract) apply to workers, native calls, serialization, re-admission and preview creation.

## 5. Flight data and RC conversion

The default constructs an RC design from attributed observations and a declared target profile. Keep original full-scale geometry, mass, inertia and performance as reference. Translate qualified facts and estimates into target inventory, equipment, controls and aerodynamic inputs, then validate the coupled result. Source tuning coefficients are not RC measurements.

| Mode | Scope |
| --- | --- |
| Keep source as reference | Planned observations/preview; no full-scale flight promise. |
| Create an RC version | Default automatic construction, editable before qualification/save. No extra mode screen when already resolved. |
| Dynamic-similarity estimate | Later Froude-based scaling under stated unchanged-coefficient assumptions. |
| Calibrate to RC evidence | Later identifiable parameter fitting with independent held-out observations. |

The [conversion specification](../research/aircraft-creator/flight-simulator-2026-11-16/conversion-and-scaling.md) owns formulas, units, axes/tensors, scaling powers and worked examples. Preserve these obligations:

- Scale geometry uniformly; compute final mass/CG/inertia once from target inventory. A source aggregate tensor is a comparison/fit target, never an additional mass component.
- Retain active/inactive/unknown field decisions. Legacy magnitudes, remaining signs/subsystem uses, AIR tables, CFD and custom code need semantic evidence.
- Resolve each moment reference. OpenRC already moves ARP loads to CG; do not apply that transfer twice.
- Qualify the coupled propulsion law/data and edited equipment. Full-scale horsepower/thrust cannot specify an electric motor/ESC/battery/propeller. Distinguish simulation estimates, enforced ratings and real-installation validation; retain required finite energy/depletion.
- Enforce the entire package envelope: aspect ratio, taper, wing loading, static margin, tail volume and thrust/weight. Independent span/mass checks cannot substitute.
- Disclose low-Re uncertainty in stall, drag, controls and post-stall behavior. Similarity is an estimate under assumptions.
- Keep requested values/overrides on reimport. Source, compiler, scale or equipment changes create new configurations; saved identities remain immutable.

Additional stock capabilities do not establish a complete Creator authoring/publication path. Unqualified combinations remain drafts.

## 6. Records, persistence and user flow

`openrc-flight-simulator-receipt v1` is a proposed adapter record, not an accepted schema. Under the common exact-byte policy, bind captured closure/rights declarations, aircraft/variant/LOD and detected versions, conversion/limit/profile/producer identities, normalized GLB and transforms, observations/adopted mappings, overrides and invalidation/validation evidence. Preserve separate original-source, visual, definition, physical and full-trial identities. Paint-only edits do not rewrite physics. Hashes establish byte identity, not authorship, permissions, physical truth or archive membership without original evidence.

Extend the existing [compiled-publication derivation check](../../app/workshop/creator/compiled_publication.gd) to the admitted FS definition. Reproduce exact physical bytes with pinned compiler/package versions or supply an independently reviewed compatibility proof. Internally consistent unrelated hashes must fail; migration creates a new revision. A receipt's compiler-profile claim cannot authenticate the executing code.

AC-FS-02/10 and AC-CV-07/AC-19 must design bounded immutable original-source closure, object/reference validation, quota, CAS, migration and recovery. Store's single model slot and raw records cannot hold an arbitrary multi-file simulator package. Until extended, retain originals externally with identity and disclose that a saved draft is not their archive. Derived and original assets can have different export permissions.

Use AC-18's exact resolver for Home. Missing/corrupt closure stays unavailable with recovery guidance. Portable results must reopen on a clean profile/machine without the source installed. Physics replay and identical visual reconstruction remain separate checks.

Reimport compares old capture, new capture and current target. Preserve overrides, surface same-field conflicts and invalidate renamed/removed node/attachment bindings. Reimport/tool/compiler changes produce a new revision or explicit copy. Equal numeric values need not have equal physical bytes when provenance changes. [R23/F23](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/tooling-and-fixtures.md#twenty-four-concrete-fixture-proposals)

The [wizard](flight-simulator-import-wizard.md#4-conditional-wizard-and-controls) owns conditional screens, editable naming, exact entries/sliders, raw-edit history and stale-readiness invalidation. Its [publication outcomes](flight-simulator-import-wizard.md#6-execution-recovery-and-publication) distinguish before-commit failure, confirmed save with failed draft update and uncertain readback. Preserve intended UUID/revision through reconciliation; retries cannot duplicate publication and cancellation cannot undo a confirmed commit.

## 7. Work packages

AC-FS-00 records the research and owner direction. Every executable FS step below remains proposed; existing Creator work is a dependency.

| ID | Owned result and gate |
| --- | --- |
| AC-FS-00 | Delivered November 16–17 research/design, pinned R/C/G studies and fixture proposals; no converted or flown FS aircraft. |
| AC-FS-01 | Rights-aware synthetic and authorized real-source corpus; exact source profile, resource limits and per-model/per-stage outcomes. Assign F/C/G assertions without duplicate tests or SDK samples. |
| AC-FS-02 | Version shared capture/provenance/provider, property overrides, raw edits/history and publication-reconciliation contracts with AC-CV-05/07 and AC-13/14/19. |
| AC-FS-03 | Bounded metadata/CFG/variant/closure resolution, independent selections, transitive readiness and source-located conditional help. Explicit optional GLB association and W15 naming. |
| AC-FS-04 | Select app-owned conversion runtime through independent visual/decoder/optimizer and resource/drain trials. Freeze exact licensed subset; correct uncached path precedes optional reuse. |
| AC-FS-05 | Automatic bounded MSFS 2020 exterior/material conversion, re-admission and precise unsupported outcomes. W01/W13 without external preparation. |
| AC-FS-06 | AC-17 role/hinge/propeller binding: neutral/midpoint/endpoints, signs, instances, overlap and ambiguity. W05. |
| AC-FS-07 | Profile/scale/field adoption, target inventory and coupled editing. Preserve pilot/actuator/travel/aerodynamic distinctions, evidence, exact derivation and AC-14 history. W03/04/06/07/08/16/17/19. |
| AC-FS-08 | Passing preregistered AC-12 or separately owned domain; complete v2 topology/energy, executable inventory/CG/inertia/equipment envelope and exact readiness. W17/19. |
| AC-FS-09 | AC-09/11/FL trial, frozen check/launch, starts, reset, return, crash, logs/checkpoints/replay. Preserve stock goldens. |
| AC-FS-10 | AC-13/14/18/19 immutable save, Home, clean restart, portable closure, reimport/conflicts and binding invalidation. W15–W18 raw-edit/evidence/name round trips, commit faults, quota and retry reconciliation. |
| AC-FS-11 | Clean Windows/Linux/macOS packages, app-owned dependencies and W01/W09/W13/W14/W18 UX/recovery slices, with localization/accessibility and frozen performance/cancellation budgets at project display targets. M7 joins the complete applicable suite across owners. |
| AC-FS-12 | Later FSX/FS2004/P3D dialects, permitted preparation, MDL/animation diagnostics and a separately evidenced bounded AIR whitelist. |
| AC-FS-13 | Later native 2024 menu/flight composition, indexing/renumbering, aliases/rebind/substitution, parameter precedence and material/texture/inertia cases; protected/streamed refusal. |
| AC-FS-14 | Later similarity and identifiable aerodynamic fitting; low-Re solver/data and prop-curve provenance, timing-aware measurement/observability, separately authorized telemetry use and independent RC holdouts. |
| AC-FS-15 | Additional AC-21–25/AS/GP/energy families, each layout/law separately admitted and published in the exact source/revision/outcome matrix. |

### Execution sequence and stop points

M1–M5 are engineering increments, M6 qualifies an exact trial, M7 is the first complete saved/packaged automatic release and M8 expands capability. The [milestone contract](flight-simulator-import-milestones.md#completion-rules) owns entry/exit/stop evidence and invalidation. Shared contracts and rights precede integration; runtime selection precedes promised automatic compatibility; numerical/lifecycle gates precede saved flight. Re-estimate only after AC-FS-04 establishes actual runtime/source/platform costs. No delivery date follows from these plans.

## 8. Verification and release contract

Use [focused verification](../tools/shared.md#verification-scope) and existing [tools](../tools/README.md). The [contingency matrix](flight-simulator-import-milestones.md#contingency-matrix) and [independent oracles](flight-simulator-import-milestones.md#independent-oracle-requirements) own fault cases, positive fixtures, expected values and source mappings. Tests must exercise public boundaries with independently prepared answers; converter formulas, forum workarounds, screenshots or successful process exit cannot supply their own oracle. Third-party CI assets require explicit redistribution rights.

Preserve the [F01–F24 campaign](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/tooling-and-fixtures.md): conditional CFG roles/units and finite parsing; accessor/extension/material/image fidelity; asymmetric frames, off-diagonal tensors and scale-once answers; target inventory and complete equipment envelope; exact frozen flight context; and evidence/raw-edit/persistence round trips. Original forum-failure fixtures test the reported mechanism without adopting a workaround as a rule.

For affected physics, retain control-sign, trim, glide, throttle-step and upset cases, preregistered 240/480/960 Hz refinement, finite/depletion checks and the [flight-log workflow](../FLIGHT-LOGGING.md). Preserve baseline `.orfl`, complete matching-backend exact replay and compatible same-tick/command comparisons. Numerical correctness, source-simulator agreement and physical RC calibration are separate claims.

M7 requires an exact authorized real source plus original fixtures completing the automatic, editable, saved/restarted/new-version flight journey on every advertised packaged target. W01 must have zero follow-up questions when source/profile suffice; all applicable [W01–W19 journeys](flight-simulator-import-wizard.md#8-acceptance-journeys), required CI and Creator G09 still apply. Publish tested revisions/profiles and limited/unavailable outcomes.

The [resource contract](flight-simulator-import-milestones.md#resource-and-responsiveness-contract) includes source/decoder work, ordinary GLB/PNG re-admission, main-thread preview, complete cancellation drain and C26 check-to-launch context. Freeze finite thresholds before campaigns; changing visual quality cannot change physical geometry or forces. No fidelity percentage or performance result is promised by this design.

## 9. Ownership and unresolved decisions

AC owns adapters/authoring; AC-CV co-owns shared source readers; AE owns Workshop/Trial/Store; AS owns aircraft/visual contracts; physics/SF/FL owns numerical, start and replay admission; EL/BAT/NITRO/FUEL owns energy; GP/CR owns contacts; UI/DT owns Home and packaged-platform journeys. Coordinate shared changes without per-aircraft exceptions.

Proposed paths are `app/workshop/creator/flight_simulator/`, schemas under `app/data/creator/` and `app/tests/test_creator_flight_simulator_*.gd`. They are proposals, not existing FS implementation. Optional offline corpus tools belong under `research/aircraft-creator/flight-simulator/`; retained evidence belongs under `docs/research/aircraft-creator/`.

Resolve an authorized first conventional source/profile, app-owned material/DDS runtime and workspace, default editable RC equipment policy, actual closure budgets, versioned field adoption/original-package storage and passing numerical domain. AIR-reader versus RC reauthoring remains an evidence-led choice. Existing research does not close these decisions.
