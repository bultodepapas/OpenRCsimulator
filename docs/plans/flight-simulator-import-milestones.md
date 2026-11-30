# Flight Simulator import milestones and contingency evidence

Aircraft Creator owns AC-FS-01–15. Use the [feature plan](flight-simulator-aircraft-import.md#7-work-packages) for interfaces, the [wizard](flight-simulator-import-wizard.md#8-acceptance-journeys) for W01–W19 and the [roadmap](../../ROADMAP.md) for priority.

## Completion rules

AC-FS-00 delivered [research and design](../research/aircraft-creator/flight-simulator-2026-11-16/README.md) on November 16–17, 2026. FS conversion and real-source qualification remain proposed. Creator supports bounded STL/GLB, separate ClearView/Phoenix routes and experimental trials. Its generic servo-v4 [publication check](../../app/workshop/creator/compiled_publication.gd) verifies recompiled physical bytes. Published Creator flight remains unavailable, AC-12/G05 retains failures, and portability and desktop qualification remain open. [Creator gates](aircraft-creator.md#6-gates) · [Published start](../../app/workshop/creator/published_trial.gd)

M1–M5 are partial. M6 can qualify an exact unsaved trial. **M7 is the first bounded automatic release.** W01 takes a complete, uniquely resolvable source and applicable RC profile through in-app conversion to an editable aircraft, saved revision and checked flight with zero follow-up questions. Selection and final Save/Fly are ordinary actions. Other inputs prompt only for unresolved choices. An externally prepared GLB remains partial.

Retain each gate’s tree/commit, owner, source/fixture/profile/recipe versions, preregistered expectation and independent oracle, actual evidence paths, resource observations, limits and invalidated dependents. Record `pass`, `fail`, `blocked`, `not-run` or a justified capability-specific `not-applicable`. Require a supported positive and a discriminating negative for every advertised capability.

## M1. Corpus and shared contracts

**AC-FS-01, AC-FS-02 with AC-CV-05/07 and AC-13/14/19.** Start from AC-FS-00 and a gearless, aft-tail, single-tractor electric RC profile with finite battery and Airborne/Hand-launch starts. Identify a real candidate’s revision, variant, authored/assembled/built form, base, textures, generated dependencies and expected exterior/controls. Record code, geometry, textures, sound and inherited assets separately, including modification, local use, attribution, redistribution and export rights. Use original independent fixtures for repeatable checks. [Rights and fixture policy](../research/aircraft-creator/flight-simulator-2026-11-16/sources-and-examples.md#rights-and-fixture-policy)

Agree versions and owners for capture, observations, per-property provenance/overrides, raw-edit history, closure, reuse and publication reconciliation. Exercise reader migration/refusal and bounded draft/receipt round trips. Assign each remaining gap an owner and discriminating check. Unresolved file-level rights or a missing real-source route block adoption. Synthetic work may continue.

## M2. Bounded source resolution and report

**AC-FS-02, AC-FS-03, after M1.** Discover candidates from bounded metadata. Capture selected roots once. Verify effective declarations and exact closure against concurrent replacement after a file’s capture, malformed tokens, missing bases and cycles. Retain variant/livery/overlay/active LOD choices, ordering and overridden/invalid origins. Distinguish missing, cyclic and ambiguous dependencies, generated files, runtime code and unassembled ingredients. Group shared causes, preserve independent errors, label truncated analysis and verify the required transitive closure. A resolvable fixture yields a complete source report without prompting. Ask only actionable source questions. Unstable capture or unknown essential semantics block completion.

## M3. App-owned conversion runtime decision

**AC-FS-04 with AC-FS-01/02 and desktop/dependency owners, after M1/M2.** Specify the minimum geometry/material/rig subset. Compare Creator/pinned-engine primitives against independent known answers. Demonstrate each required normalization with pinned redistributable libraries, workers or engine calls suitable for every intended target. Record rejected alternatives and unsupported forms. No separate Blender, ModelConverterX, Python CLI or Microsoft SDK installation is required.

Prove expected parts, correspondence, material samples, complete relevant validation and strict GLB re-admission. Qualify the uncached path first. Compare cold import, exact retry, paint/physical edits, changed dependency bytes and changed recipe. Record stage calls, hits/misses, outputs, peaks and stalls. A selected cache rebuilds corrupt entries from available captured inputs or reports them unavailable. Missing bounds, unresolved redistribution, silent loss, hung work or budget breaches require redesign or a narrower requalified profile. [Reuse contract](flight-simulator-aircraft-import.md#45-dependency-readiness-and-reuse-of-derived-work) · [Resource budgets](#resource-and-responsiveness-contract)

## M4. Automatic exterior, materials and controls

**AC-FS-05, AC-FS-06 with AC-17, after M2/M3.** Convert the active exterior, selected LOD, materials and supported rigid controls. Check source/normalized/engine correspondence for landmarks, front faces, pivots, neutral/midpoint/endpoints and propeller direction. Admit all retained resources. Verify edit isolation between instances, preservation of physical/collision inputs and declared repeat determinism. W05/W09/W10 supply visual, binding and source-integrity checks. Bind unique qualified controls automatically and ask only about supported ambiguous mappings. Report missing parts, unsupported pose/materials and excess resources. Preserve the accepted preview on failure. Physical/readiness assertions in W10 depend on M5/M6.

## M5. Automatic editable RC construction

**AC-FS-02, AC-FS-07 with AC-14 and AC-FS-10, after M1–M4.** Apply the eligible profile, separate source calibration from target scale, and build a traceable inventory, equipment and controls. Every meaningful generated value needs a typed editor, governing input or validated override. Verify scale/units/frame, inventory, CG and inertia independently. Exercise the draft slices of W03/W04/W06–W08/W15/W16/W17/W19, including retained raw invalid text, absent versus zero, undo/reset and reimport. A complete fixture compiles without questions and recomputes dependent values while preserving manual properties. Specify the executable readiness predicate. Unsupported topology, inconsistent locked inventory or out-of-domain equipment stays blocked and editable. A compiler pass alone cannot authorize flight.

## M6. Qualified frozen trial

**AC-FS-08, AC-FS-09 with AC-09/11 and physics/SF/FL/energy/start owners, after M4/M5.** Preregister the law, coupled equipment/actuator and inventory-derived CG/inertia domain. Pass the applicable 240/480/960 Hz campaign or a separately preregistered, owner-reviewed alternative, including held-out and just-outside cases. Exercise W11/W17/W19 readiness, C26 context mutation, actual launch, reset, return, crash, recorder and replay for each claimed mode. Freeze source/visual/physical identities and context through the unsaved trial on its actual backend. Current Creator trials select `gdscript_reference`. Preserve prior flight on failure. Check membership after edits and requalify new laws/domains. Report numerical stability, source-simulator agreement and real RC calibration separately. [AC-12 evidence](../research/aircraft-creator/AC-12-numerical-campaign.md)

## M7. Saved, portable and packaged automatic journey

**AC-FS-10, AC-FS-11 with AC-13/14/18/19, after M1–M6.** On the integrated candidate run the complete applicable W01–W19 suite. Run **both W01 and W13 on the exact authorized real source and independent original fixtures** in clean advertised desktop exports. Verify unsaved trial and save → Home → restart with original source unavailable → edit a new immutable revision → checked flight. Verify bounded immutable original/normalized/authoring/physical closure, exact recompiled bytes and access to prior revisions. Prove offline portable import using permitted contents. Local capture does not authorize exporting restricted originals.

Exercise W02/W09/W12/W14/W18 failure and recovery, W10 physical bytes after paint and invalidation after geometry, W15–W17 history/identity and W19 overrides. Cover nested missing versus present cycles and qualified optional absence, changed bytes despite unchanged name/version/timestamp, changed recipes, corrupt/missing closure, pre-commit failure, lost readback, post-commit interruption, subsequent draft quota/conflict and idempotent retry. A failed replacement preserves accepted preview/flight and Store history. All conversion reads come from the captured closure.

Run actual Windows/Linux/macOS exports on each advertised OS/architecture. Record hardware, renderer and effective physics backend. Exercise W14 at 1080p with keyboard and physical controller, focus, enlarged text and localization. General display order is 1920×1080, higher resolutions, then 1280×720. Apple Silicon Retina targets native fullscreen output and reconstructed 3D pixels after MetalFX where applicable. Record output, drawable and internal 3D pixels separately. Headless/cross-built results have narrower scope. Require applicable CI and Creator G09. Publish the tested source/profile/target matrix and unavailable forms. Missing gates block that scope. A revised scope needs a new manifest and matching evidence. [Apple display policy](apple-silicon-performance.md#display-graphics-and-physics-routes)

## M8. Later source families and calibration

After M7, AC-FS-12 qualifies FSX/FS9/P3D dialects, AC-FS-13 native MSFS 2024 composition, AC-FS-14 low-Re calibration and AC-FS-15 additional physical families. Research may start earlier. Each increment needs rights, positive/refusal fixtures, finite limits, domain predicate, lifecycle and packaged evidence. Legacy manual preparation remains partial. Native attachment/substitution or custom laws require their own coverage. Calibration needs identifiable parameters, uncertainty and independent held-out RC measurements. Preserve accepted M7 revisions.

## Required profile and evidence records

AC-FS-02/04 version these shared records. Mark proposed values separately from measured/accepted ones.

| Record | Contents required for its gate |
| --- | --- |
| Source/profile | Exact roots, hash closure, version/dialect and source form, encodings, path/filename rules, precedence, selected variant/LOD/materials/controls, expected parts, dependencies, limits and code/asset/export permissions. |
| Field mapping | Raw key/section/location/version, role, units/frame/datum, absent/zero/invalid/unsupported disposition, producer and inputs, target, source/derived/estimated/manual ancestry, property edit/reset and error/question. |
| Conversion | Exact tools/dependencies, operations/options/order, decoder/extensions/materials, neutral pose, correspondence to engine instances, allowed repair/omission with independent oracle, output identity and determinism. |
| Stage | Generation/stage, captured inputs and recipe, own and transitive result, measured time/resources, complete/partial/refused/cancelled, located causal diagnostics and analysis completeness, verified outputs, next inputs, resume eligibility and completed drain. Only completed work can resume as complete. |
| Optional reuse | Key relevant bytes, positive/negative dependency observations and producer/options/recipe/profile. Verify completed outputs, applicability/integrity, owner, byte/entry limits and hit/miss/invalidation reason. Eviction preserves Store/history. Cached flags confer no admission/readiness. |
| Qualification | Compiler, laws, dataset, backend, preregistered domain, executable predicate, independent oracle, held-out results, linked evidence, visual/start/persistence/platform dependencies and invalidation. |
| Check/launch | Candidate, presentation, source/definition/physical/profile identities, field content/version, normalized weather/seeds, effective backend/integration, finite initial energy and requested/actual start, trim and release. Verify at check and committed launch. |
| Publication | Before commit capture UUID, expected revision/compare-and-swap (CAS), record and closure identities. Reconcile observed Store outcome and pending draft write separately. |

### Resource and responsiveness contract

Each stage owner freezes finite numeric limits, units, hardware, instrumentation, repeat count and warm/cold conditions after the M3 capacity spike and before the production corpus. Blank, unbounded or retrospectively relaxed thresholds cannot pass M3/M7.

| Budget | Required proof |
| --- | --- |
| Capture/expansion | Per-file/aggregate bytes, entries, edges, path length/depth, nesting, expansion ratio, actual compressed/expanded bytes, tokens and decoder workspace. ClearView’s 64 MiB compressed / 256 MiB expanded are ZIP investigation starting points. Establish separate FS directory and archive limits. [ClearView](aircraft-creator.md#clearview-import) |
| Normalized output | Enforce all [Creator limits](../../app/workshop/creator/limits.gd), including 32 MiB/model, 200,000 triangles, 512 nodes, 64 materials, 16 images and 16,777,216 aggregate pixels. Charge all retained/engine-built resources and selected instances. Reduction must preserve required parts and physical inputs. Limit changes need separate measurement and policy revision. |
| Jobs/memory | One active import and one coalesced latest pending selection. Freeze worker/process count and peak bytes. Measure process and import peaks with a prior aircraft/flight, source copies, preprocessing/decoder, decoded textures/GPU, caches, staging and old/new previews. |
| Time/ownership | Record stage deadlines, conversion/serialization/decode, scene creation/fallback rebuilds, longest main-thread stall, draw calls/frame cost, cancellation acknowledgement and full drain. On failure/cancel/retry/close count live workers, handles, scenes, staging and publication state. Reuse budgets only after release. |

For external workers, enforce deadlines, terminate and join/reap children, quarantine outputs and clean staging. For an indivisible in-process/engine call, demonstrate an input-bound completion strategy or isolate/redesign it. Timeouts remain charged and undrained while work lives. A sampled success or cancellation token cannot bound an uninterruptible call.

## Contingency matrix

C01–C26 link the inspected code to proposed original fixtures. AC-FS suffixes identify implementation owners. Use precise refusal for unsupported forms.

| Case | Independent setup and expected outcome | Milestone/AC-FS | Journey |
| --- | --- | --- | --- |
| [C01](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c01) | Resolve in-root sibling `../` from the declaring file. Refuse escapes, symlink, absolute/UNC/URL paths. Keep stricter archive-member rules. | M2/03 | W02,W09 |
| [C02](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c02) | Select active LOD. Report it missing even if a commented alternative or smaller mesh exists. | M2,M4/03,05 | W01,W02,W11 |
| [C03](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c03) | Check two conditional control-expression targets below, at and above the speed threshold, in air and on ground. Report unrepresented dependencies. | M4,M6/06,08 | W05,W11 |
| [C04](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c04) | Diagnose missing generated behavior without running scripts. Supplying generated output resolves that edge only. Unsupported expressions remain limited. | M2,M4/03,05,06 | W02,W11,W13 |
| [C05](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c05) | Distinguish base mesh from replace/append/instance assembly. Verify supplied or qualified assembled landmarks and instances. | M2–M4/03,04,05 | W01,W11 |
| [C06](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c06) | Preserve the custom flight-module indicator alongside readable CFG. Keep it inert. Require separate eligibility for a new RC design. | M2,M6/03,08 | W07,W11 |
| [C07](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c07) | Check left/right visual targets separately from coupled asymmetric control feedback. Expose the unrepresented mixer. | M2,M4,M6/03,06,08 | W05,W11 |
| [C08](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c08) | For conflicting root/file licenses, block adoption pending a file/revision-specific rights decision or select a reviewed alternative. | M1,M3/01,04 | W13 |
| [C09](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c09) | Compare exact supported 16/32-bit indices, interleaved/separate views, UV variants and expected parts. Truncating a required mesh prevents completeness. | M3,M4/04,05 | W01,W11 |
| [C10](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c10) | Compare matrix/TRS, asymmetric parent/pivot, nonzero default scene, winding and UV markers before/after the OpenRC frame/scale transform. | M3,M4/04,05,06 | W03,W05,W07 |
| [C11](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c11) | Remove the middle of three image slots. Preserve indices. Exercise ordered nested fallbacks, duplicate names and cycles. Record origin/ambiguity. | M2–M4/03,04,05 | W02,W10,W11 |
| [C12](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c12) | Compare independent asymmetric normal/ORM/alpha and tangent/color samples. Inject a write failure and verify all original hashes. | M3,M4/04,05 | W09,W10,W13 |
| [C13](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c13) | Distinguish missing/default, zero, nonzero and unsupported material factors or extensions. | M3,M4/04,05 | W04,W10,W11 |
| [C14](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c14) | Preserve quoted comments and `key=a=b`, invalid tables, absent dimensions and raw errors. Legacy-specific positives belong to AC-FS-12. | M2,M8/03,07,12 | W04,W11 |
| [C15](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c15) | Distinguish unknown required extension, validator-known/converter-unsupported, filtered issue and truncated report. Require complete relevant diagnostics and converter registry admission. | M3,M4/04,05 | W11 |
| [C16](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c16) | Collide source/destination or fail a staged worker write. Original hashes hold, partial output stays private and resources drain. | M3,M7/02,04,10,11 | W09,W18 |
| [C17](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c17) | Mark shared indices with nonzero slice/base vertex. Select the exact expected triangle in a known dialect. Refuse ambiguous rebasing. | M3,M4/04,05 | W01,W11 |
| [C18](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c18) | Under a declared half-float encoding `0x3c00`/`0x3800` give 1.0/0.5. Exercise integer, unknown and nonfinite counterparts. | M3,M4/04,05 | W11 |
| [C19](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c19) | Invalid required mesh/skeleton reference remains a missing expected part unless a named qualified repair proves correspondence. | M3,M4/04,05 | W11 |
| [C20](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c20) | Duplicate keys/sections with equal and conflicting values retain line/order/origin. Apply version precedence or expose conflict. | M2/02,03 | W04 |
| [C21](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c21) | Select B then C while A drains. Run C after drain, skip B. Cancel/close during parsing, PNG/native decode, serialization and re-admission. Stale results stay private. | M3,M7/02,04,11 | W09,W13 |
| [C22](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c22) | Near-ceiling paint/binding edits and failed binding trigger fallback. Bound rebuilds, live scenes and main-thread preview stalls at 1080p. | M3,M4,M7/04,05,11 | W09,W10,W14 |
| [C23](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c23) | Selected 100 triangles, orphan 200,001 and unsupported data in another scene. Prove justified pruning, preserve selected parts or refuse. | M3,M4/04,05 | W01,W11 |
| [C24](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c24) | Reorder same-named siblings on optimization/reimport. Prove binding correspondence through the engine or ask for remapping. | M4,M7/06,10 | W05,W12 |
| [C25](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c25) | Test NFC/NFD and case-fold ZIP collisions, directory equivalents where representable. Record filesystem behavior and select uniquely or refuse precisely. | M2,M7/03,11 | W02,W13 |
| [C26](../research/aircraft-creator/flight-simulator-2026-11-16/code-investigations-2026-11-17.md#c26) | Mutate field content, weather, backend, energy or start after check. Preserve prior flight and recheck/refuse. Verify unchanged context through successful launch. | M6,M7/09,11 | W01,W09,W11 |

## Independent oracle requirements

Before converter assertions, independently specify source selection, values/units/axes, expected parts, material samples, node/pivot identities and allowed omissions. Use hand-derived geometry, original uncompressed references, primary format rules or a trusted boundary independent of the candidate and its decoder. Require exact indices/identities/defaults and zero/missing classifications. Freeze reference precision, justified absolute/relative tolerances and deliberately wrong counterparts. Unknown semantics remain unsupported.

A right-handed +90° Z rotation then translation `(10,0,0)` maps `(1,2,3)` to `(8,1,3)` before OpenRC frame conversion. In `[2,1,0,5,4,3,8,7,6]` one triangle starting at index 3 selects `[5,4,3]`, byte offset 6 from the accessor start with unsigned 16-bit indices. These are bounded fixture definitions.

Use the [F01–F24 fixtures](../research/aircraft-creator/flight-simulator-2026-11-16/follow-up-24-investigations/tooling-and-fixtures.md#twenty-four-concrete-fixture-proposals) and [G01–G20 survey](../research/aircraft-creator/flight-simulator-2026-11-16/game-repository-survey-2026-11-17.md) where they extend an existing case.

| Gate | Survey cases and assertions |
| --- | --- |
| M1/M2 | G02/G03/G04/G06/G08–G14/G16. Selection identity, source locations/precedence, missing/cycle/optionality, invalid evidence, metadata discovery and transitive readiness. |
| M3/M4 | G01/G05/G07/G12/G15–G20. Transform/hinges, immutable sharing and edit isolation, captured-only reads, preprocessing, scheduling/indivisible calls, teardown and complete admission. |
| M5/M6 | G01/G02/G09/G11/G14/G16. Separate source/visual/physical roles, preserve manual properties and recompute dependent readiness after source changes. |
| M7 | G04/G05/G07/G09/G12/G14/G15/G17–G20. Exact retries, changed-input misses/corruption recovery where cached, preserved prior aircraft, complete drain and offline clean packages. |

## Requalification and change control

| Changed input | Required action |
| --- | --- |
| Name or paint | Repeat affected presentation/publication checks. Reuse physical/numerical evidence only for identical physical inputs and laws. |
| Source, variant, LOD, materials, nodes or correspondence | Recapture changed bytes and recheck affected closure, visuals/bindings and any physical proposals consuming them. |
| Membership, absence becoming presence, precedence or resolver | Recompute selected manifest and affected stage keys, including negative dependencies. |
| Semantics, units/frame, target size/mass, property overrides | Retain manual edits and recompute mapping/inventory/physics and membership. Block outside the envelope or requalify. |
| Equipment, actuator law, dataset or range | Check the coupled domain. New laws/ranges reopen numerical/calibration gates. |
| Compiler, solver/backend or integration | Recheck exact-byte derivation, numerical/start and replay evidence. |
| Store, resolver or recovery | Reopen readers/migration, CAS/uncertain commits, portability and Home. Retain immutable prior revisions. |
| Codec, worker, OS/architecture or resource limit | Requalify affected conversion, cancellation/drain, resource and packaged-platform results. |
| Source/dependency permission or export scope | Reopen adoption, shipment or export permission. Retain technical evidence with its original scope. |

Review shared changes with their owners, run applicable CI and retain failed, blocked and unrun outcomes against the authoritative profile/recipe.
