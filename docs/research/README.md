# Research index

`docs/research/` contains investigation reports and step evidence. This index points to the best starting document for each topic; detailed test records remain beside their step. Write new research in English. Older Spanish reports are translated when revised. See the [documentation map](../README.md) for document roles and the [initial research notebook](initial-notebook.md) for pre-Gate 1 background.

| Evidence needed | Start with |
| --- | --- |
| A publication, dataset or model reference | [Sources, data and conversions](#sources-data-and-conversions) · [Aircraft source index](aircraft-reference-index.md) · [Earlier model snapshots](#earlier-source-and-model-snapshots) |
| A physical law or handling result | [Flight model and simulation](#flight-model-and-simulation) · [Ground physics](#ground-physics) · [Flight-test battery](#flight-test-battery) · [Wind and atmosphere](#wind-and-atmosphere) |
| Cross-family runtime | [Adversarial review and accepted findings](one-engine-review-2026-12-12.md) · [ONE source inventory, branch comparison and port decisions](one-engine-2026-12-11.md) · [Wheel, airflow and lake experiments](one-engine-physics-2026-12-11.md) · [Dependencies, four-wheel forces and tick timing](one-engine-boundaries-2026-12-11.md) |
| A vehicle family | [Fleet audit and comparison tables, 2026-12-30](vehicle-fleet-2026-12-30/README.md) · [Fixed-wing sources](aircraft-reference-index.md) · [Floatplane feasibility and boat water audit](floatplane-2026-12-29.md) · [Helicopter](#helicopter-and-shared-rotor-foundations) · [Quad](#drone-racing-shared-foundation-review) · [Truck](#rc-monster-truck) · [Airship](#rc-airship) · [RC speedboat and native water animation](rc-speedboat/README.md) |
| A flight feature | [Workshop](#aircraft-workshop) · [Flight logging](#flight-logging) · [Controller support](#controller-support) · [Emergency practice](#random-failures-and-emergency-practice) · [Toy rocket trials](toy-fireworks-2026-12-27.md) · [Multiplayer flight and QUIC trials](multiplayer-2026-12-27.md) |
| A visual change or platform measurement | [Visual quality and landscape](#visual-quality-and-landscape) · [Intel UHD 630](#intel-uhd-630) · [Desktop delivery](#desktop-delivery) · [Android packaging and distribution](android-delivery-2027-01-01.md) · [Android virtual devices and test automation](android-virtual-2027-01-01.md) |
| A project investigation or product-data result | [Whole-project audits](#whole-project-audit) · [Product telemetry](#product-telemetry) · [Roadmap studies](#roadmap-knowledge-base-all-phases) |

## Two folders, one rule

| Location | Purpose | Example |
| --- | --- | --- |
| `docs/research/` | Reports, sources, measurements, probes and step evidence | [VQ-04a](visual-quality-implementation/VQ-04a/README.md) |
| root [`research/`](../../research/README.md) | Reproducible scripts, input data and aircraft measurement pipelines; indexed by topic and evidence home | [Extra 300S derivation](../../research/extra-300/ex05/derivation.md) |

Some tools use local-only material from `references/`; their reports say when a fresh clone cannot reproduce the original measurement. Commit the resulting evidence and source identity, not private reference files.

## Sources, data and conversions

| Need | Authoritative collection |
| --- | --- |
| Evaluate open code, reserved artwork, contributor grants and project identity | [Licensing foundations, 2026-11-30](licensing-foundations-2026-11-30.md): twenty investigations, primary precedents, scoped rights records and a proposed official/community distribution boundary; research does not change existing terms |
| Compare another flight simulator's design with OpenRC | [Tailfin source review, 2026-12-17](tailfin-2026-12-17.md) ranks seven ideas for practice, control hints, photography, model checks and rendering |
| Analyze first-public-release Reddit feedback, repeated requests and votes | [Reddit launch feedback, 2026-10-26](reddit-launch-feedback-2026-10-26/README.md): transcript, full coding ledger, constructive insights, current-capability comparison and coverage limits |
| Identify the exact aircraft and distinguish geometry from flight evidence | [Aircraft reference index](aircraft-reference-index.md) |
| Search published studies, datasets and acquisition limits | [RC validation source library](flight-dynamics/rc-validation-library-2026-10-18/README.md#topics) |
| Filter literature as a table or import bibliography records | Library [CSV](flight-dynamics/rc-validation-library-2026-10-18/catalog.csv) and [BibTeX](flight-dynamics/rc-validation-library-2026-10-18/catalog.bib); both derive from topic `sources.json` manifests |
| Verify originals and regenerate those conversions | [Library verification workflow](flight-dynamics/rc-validation-library-2026-10-18/README.md#recheck-the-collection) and [inventory](flight-dynamics/rc-validation-library-2026-10-18/inventory.json) |
| Find free asset/code candidates and retained source limitations | [Asset-source review](asset-sources-catalog-2026-10-06.md), [audio/animation review](asset-audio-animation-sources-2026-10-06.md), [scenery sources](scenery-investigations/01-prop-asset-sources.md) |
| Reproduce a measurement or experiment | [Tools/input map](../../research/README.md) and the selected step's report |

Keep four identities distinct: publication/dataset, exact downloaded file, derived measurement, and simulator run. A repeated source under several topics is not another experiment. A PDF text extraction is a reading aid; retain page/table references and the original hash. A published plot is not raw telemetry. Preserve units, axes, uncertainty and configuration when reducing data; numerical predictions and software checks do not become physical measurements through conversion.

Use the existing library generator for its CSV/BibTeX outputs rather than editing them directly. Other source manifests retain their owning formats and generators. Historical hashes identify their recorded snapshots, even when a linked guide has since changed.

## Product telemetry

- [Desktop field audit, 2027-01-01](telemetry/field-audit-2027-01-01.md) covers release compatibility, intake gaps, lab exclusion and monthly fleet coverage.

- [Production field audit, 2026-12-12](telemetry/field-audit-2026-12-12.md): intake, host load, six defects and the same-day repair and deployment receipt.
- [System audit, 2026-11-22](telemetry/TELEM-AUDIT-2026-11-22/README.md): 13 findings (2 High, 10 Medium, 1 Low) across client, receiver, publication, operations, local HUD and recording; a second pass with five additional findings, two validation gaps and three optimization opportunities, plus baseline evidence, with explicit deployment and native-platform limits.
- [Transparent telemetry, 2026-11-18](telemetry/TELEM-00/README.md): 38 primary-source investigations, repository integration audit, independent review, versioned schemas, synthetic examples and offline contract tests. The [TELEM plan](../plans/telemetry.md) owns implementation phases; at that research snapshot, no runtime collection or receiving service was active.
- [Telemetry implementation verification, 2026-11-18](telemetry/TELEM-02/README.md): client, UI, receiver and release-configuration checks for TELEM-02…11, with review dispositions and remaining activation limits.
- [Adaptive telemetry follow-up, 2026-11-18](telemetry/TELEM-00-R1/README.md): 30 additional investigations in ten/review/ten/ten sequence, including eight non-English source languages; revised operational and publication contracts, test-only generative coverage and a frozen-intent reference. The method record discloses corrected discovery-query deviations.

## Whole-project audit

- [PT1-CI GitHub Actions and desktop releases, 2026-12-16](release-readiness/PT1-CI-00/ci-audit-2026-12-16.md) traces repeated failures, queue time, package gates and visual costs to runs and source. The [efficiency plan](../plans/release-ci-efficiency.md) owns proposed changes.
- [Development-practice selection, 2026-11-19](development-practices-2026-11-19.md) evaluates 34 Godot, simulation and agent-instruction practices against the current source, with explicit apply/retain/reject/defer decisions and primary references. The selected guidance lives in existing architecture, verification and instruction documents; no runtime optimization is claimed.
- [Unmerged optimization proposals ranked by return on effort, 2026-12-04](optimization-roi-review-2026-12-04.md) consolidates the optimization proposals of 24 unmerged branches and pull requests and the external evaluators' queue into one ordered list at `e61f5e1f`: 19 ranked rows with evidence grade and source-check status, the benchmark defects to repair first, measured negatives and delivered items. No benchmark ran; the roadmap and the owning plans keep priority and acceptance.
- [CPU/GPU optimization audit, 2026-11-19](performance-audit-2026-11-19/README.md) records 35 findings and review items at `894357de`: four reproduced defects, two source-supported defects, measurement gaps and qualified optimization/policy candidates. Includes pinned-engine counterexamples, calibration checks, native/math recommendations, source identities and implementation verification plans; no new rendered performance claim.
- [MCP reliability audit, 23–25 November 2026](testqueue/2026-11-23-mcp-reliability.md) preserves the 119-request cohort, protocol reproductions, repair witnesses and deployment follow-up. The [current fleet task](../plans/test-fleet.md) owns subsequent implementation and rollout.
- [MCP queue and resource-pool resilience, 2026-11-15](testqueue/2026-11-15-resilience/README.md) records 14 prioritized findings and baseline reproductions. The [implementation handoff](testqueue/2026-11-15-resilience/implementation.md) adds a tested review candidate, migration rules and remaining limits. The [test fleet plan](../plans/test-fleet.md) separates these repairs from open guardian continuity, physical-host budgets, measured concurrency and native fleet qualification.
- [Agent orchestration investigation, 2026-11-15](agent-orchestration-2026-11-15.md) challenges the Codex/Claude guidance through 21 distinct questions: configuration, model routing, permissions, handoffs, verification, skills, inspected GitHub examples, firsthand Reddit reports and empirical counterevidence. Records adopted and rejected changes plus validation limits; its [19 November instruction-file refresh](agent-orchestration-2026-11-15.md#instruction-file-audit--2026-11-19) adds current official/GitHub guidance and repository findings. [SUBAGENTS](../SUBAGENTS.md) owns current operating policy.
- [Two-round project audit, 2026-11-09](project-audit-2026-11-09/README.md) retains the original reports and evidence at `45d86d2`, a separate 2026-11-15 source and CI snapshot, and the A35 F06–F08 remediation evidence. The [consolidated audit queue](../../external%20Audits/CONSOLIDATED-AUDITS.md) owns remaining qualification work.
- [Moonshot vision](../MOONSHOT.md), researched 2026-10-28: [engine/world](moonshot/engine-world-2026-10-28.md), [physics/AI](moonshot/physics-ai-2026-10-28.md) and [product/platform](moonshot/product-platform-2026-10-28.md) investigations. The current vision retains eight conditional proposals and engine decision gates; its original schedule remains in Git history. FL-05 below records the offline first slice.
- [Debugging tools investigation, 2026-10-19](debugging-tools-2026-10-19.md) reviews 20 official, GitHub, Reddit and forum sources against local diagnostic gaps; records checked-run summaries, evidence integrity and performance-rerun preservation under PT1h-R2 / VQ-01b.
- [Stutter diagnostics: 24 investigations, 2026-11-19](release-readiness/PT1h-R15/research-2026-11-19.md) extends the [R15 implementation evidence](release-readiness/PT1h-R15/README.md) with exact-engine monitor/GPU semantics, external profiler implementations, clock/coverage integrity and comparison methods. The [active plan](../plans/stutter-diagnostics.md) distinguishes the existing capture tool from proposed incident collection and qualification; this follow-up adds no runtime performance result.
- [Stutter tools integration: eight follow-up investigations, 2026-11-19](release-readiness/PT1h-R15/tools-integration-2026-11-19.md) maps existing tools, adds offline slowdown episodes/reanalysis and GOD TEST phase guards, and records focused software checks. Live incident collection and native 1080p qualification remain open.
- [Native kernel scoping, 2026-10-27](native-kernel-scoping-2026-10-27.md) sizes a GDExtension port of the simulation tick from the repository's native evidence: interface options with expected gains, determinism and delivery constraints, phases NK-0…8 and owner decisions D1–D8. Research only. First steps: the [NK-1 math spike](../../research/native-math-spike/README.md) (Linux: native math bit-identical to GDScript) and [NK-2a](native-kernel/NK-2a/README.md), a per-tick memo of the session's aircraft capability answers (identical fingerprints, session tick −8 to −16%). [NK-3 milestone 1](native-kernel/NK-3/README.md) ports the Stik's terrain, wheel and aero components to a GDExtension, bit-identical to the reference including NaN signs.
- [Godot optimization scan, 2026-10-27](godot-optimization-scan-2026-10-27.md) collects CPU, profiling/loop and Compatibility-rendering techniques with sources, corrects two assumptions (alpha-to-coverage is a no-op and pipeline-compilation counters read 0 on Compatibility) and ranks a backlog by output risk and hardware need. Research only.
- [Godot performance and visual review, 2026-10-14](godot-global-review-2026-10-14.md) compares current source and retained native evidence with Godot 4.7 documentation, repositories and community reports. Its [second round](godot-global-review-2026-10-14.md#9-second-research-round-creative-directions) adds 24 creative experiment ideas; the [execution plan](../plans/global-performance-visual-quality.md) sequences work under existing track owners. No new runtime benchmark or implementation is claimed.
- [Branch integration, 2026-12-27](branch-integration-2026-12-27.md) maps 100 GitHub heads to recovered plans, fixes, regression checks and archived candidates.
- [Branch review, 2026-11-28](branch-review-2026-11-28.md) compares 85 GitHub branches with `main` and records what each one still offered.
- [Branch integration, 2026-10-10](branch-integration-2026-10-10.md) records merge decisions and clean-checkout checks.
- [PT1h release-readiness audit](release-readiness/PT1h/README.md) reconciles code, documents and rc6 evidence; [tool workflows](../TOOLS.md) lists current commands and measurement limits.
- [Project technical audit](project-audit-2026-10-06/README.md) reviews physics, runtime, tests, export and roadmap at its recorded commit. Its recommendations are planning input, not proof that issues are fixed.
- [Physics audit, 2026-10-14](physics-audit-2026-10-14/README.md) retains the original findings, source/run identities and remediation evidence. Read its dated results alongside the current physics guides; collection does not imply finding closure.
- [Physics audit, 2026-10-23](physics-audit-2026-10-23/README.md): eleven independent specialist reviews, FUEL-04-R1 reference-inertia repair, isolated replay comparison, scripted flight observations and an open reverse-flow applicability finding.
- [Documentation audit, 2026-10-06](documentation-audit-2026-10-06.md) preserves the earlier navigation and consistency findings; the [documentation map](../README.md) owns current roles and track boundaries.
- [Graveacre asset workflow review](graveacre-ai-workflow-2026-10-09.md) records primary links, access limits and practical asset-pipeline findings.

## Contributor flight-mechanics investigation

[Stall and 3D diagnosis, 2026-10-18](stall-and-3d-aerobatics-findings-2026-10-18.md) and the [proposed equations and integration disposition](flight-mechanics-stall-hover-knife-edge-2026-10-18.md) preserve PR #1’s research. Independent Workshop surface travel is retained; proposed aerodynamic changes remain deferred pending consistent laws and validation.

## Entry points per track

### God Test vehicle coverage

The [1 January vehicle playthrough](god-test/2027-01-01-vehicle-playthrough.md) takes every selectable vehicle through a workout on the Intel UHD 630, newest first, and lists the errors, freezes and gaps found in flight and in the menus, with steps to reproduce each one.

The [23 December four-host tour](god-test/2026-12-23-four-host-tours.md) compares `56dcd5cd4` with the 11 December source on an RTX 3060 Ti, RTX 3090, UHD 630 and M1. The [graphics-option study](god-test/2026-12-23-graphics-options.md) measures each option on three of them, shows what layered skies cost, and records the cloud and default changes that followed.

The [16 December ShadowCore screen](god-test/2026-12-16-shadowcore.md) compares moving phases on Windows and macOS, localizes the Mustang's early slow frames and records which vehicles had depth maps installed.

The [3 December three-host fleet run](god-test/2026-12-03-three-host-fleet.md) records the rendered scenarios for 15 vehicles on Megatron, Uranio and ANGEL, with a per-attempt ledger and the reasons for incomplete or ineligible results.

The [11 December broad Megatron/Uranio baseline](god-test/2026-12-11-broad-baseline.md) covers all 15 selectable vehicles, stock skins, day/night FPV and camera switching, additional glow installations and five continuous runway-to-impact recordings with exact native replays, retaining shared-host and performance limits.

### Intel UHD 630

The [2 December three-aircraft screen](god-test/2026-12-02-megatron-tour.md) records current native physics, 1080p output at 75% scale, FPS/stutter, shared-host GPU observations and temperature monitoring. All routes completed; partial tool coverage and missed pacing targets prevent hardware qualification.

The [10 December baseline at `4577471af`](god-test/2026-12-10-baseline.md) repeats the corrected Automatic workload on the current source and adds the capped NVIDIA screen, with per-phase FPS, render and physics-per-tick splits, loading, CPU and memory. The [GPU attribution study](god-test/2026-12-10-uhd630-gpu-attribution.md) then measures each render consumer in-session and records the Low-detail smoke and cirrus changes. The [Primis tour A/B](god-test/2026-12-11-primis-tour-ab.md) measures those changes over the whole route and shows that the standard clear-sky tour cannot see sky-cloud costs. The [11 December tour of `main` at `d75432669`](god-test/2026-12-11-head-vs-baseline.md) repeats both skies on Primis and the capped NVIDIA screen on Uranio against the baseline, with compact summaries from `tour_compact.py`.

The [classic cloud body A/B at native 1080p](god-test/2026-12-11-classic-cloud-body.md) compares the shared daytime sky with its C++-cooked texture on the Intel UHD 630 and RTX 3060 Ti. The [shared horizon LOD measurements](god-test/2026-12-11-horizon-lods.md) cover the field geometry on the same GPU models.

The [complete Automatic profile correction and rerun](god-test/2026-12-02-megatron-automatic-profile-fix.md) records the omitted-policy fix, persisted/Home/flight readback contract, regression checks and a separate three-repeat Megatron campaign. The earlier screen retains its original workload and verdicts.

The [22 November external investigation](god-test/2026-11-22-intel-gpu-investigation.md) revisited the [Linux tour results](god-test/2026-11-22-linux-uhd630-comparison.md). The [render-internals study](god-test/2026-11-22-intel-render-internals.md) identified sixteen hypotheses. The [adversarial audit](god-test/2026-11-22-intel-plan-adversarial-audit.md) checked their evidence and the [experiment design](god-test/2026-11-22-intel-gpu-experiments.md) describes the proposed Green/Club comparisons. Each study links its original inputs where available. The current execution order and acceptance criteria live in the [Intel performance plan](../plans/low-end-gpu-performance.md).

The [6 December code audit](god-test/2026-12-06-code-audit.md) and the [7 December deep code audit](god-test/2026-12-07-deep-code-audit.md) record the external review of the God Test tool with their evidence JSON and `research/god-test/` reproducers; the [10 December developer diagnostics study](god-test/2026-12-10-developer-diagnostics.md) introduces `godtest diagnose` on a synthetic periodic-hitch case. The [robustness plan](../plans/god-test.md) tracks what was adopted.

### NVIDIA shared-host screen

The [2 December NVIDIA CT and capped tour](god-test/2026-12-02-uranio-tour.md)
records nine valid, complete 1080p routes, native backend checks, frame pacing and
temperatures. It preserves the uncapped thermal abort, kiosk-shell failure and
the separate desktop-shell/capped workload. GPU monitoring limits keep the result
unqualified for full hardware acceptance.

### RC airship

- [Five-metre RC blimp physics, 2026-11-08](rc-airship/physics-2026-11-08.md): primary-source research on buoyancy, gas and mass accounting, coupled added mass, wind, hull/fin loads, controls and measurement. The [BL implementation plan](../plans/rc-airship.md) maps the current simulator boundaries and staged acceptance; no airship runtime or physical validation is claimed.
- [Twenty-four follow-up investigations and decisions](../plans/rc-airship.md#13-twenty-four-follow-up-investigations-and-resulting-decisions), 2026-11-08: [I01–08 physics/identification](rc-airship/investigations-physics-2026-11-08.md), [I09–16 propulsion/controls](rc-airship/investigations-propulsion-controls-2026-11-08.md), and [I17–24 integration/numerics](rc-airship/investigations-integration-2026-11-08.md). Each records evidence, a concrete plan change, an acceptance check and remaining limits; no matching-model physical tests were available.
- [BL-12 first playable RC blimp](rc-airship/BL-12/README.md), 2026-11-10: analytical and session test results, Good Enemy review resolution, the Munk/afterbody divergence probe and 1080p capture inventory.

### Cinematic trailer

[TRA-00 source investigation, 2026-10-17](../../tools/trailer/history/2026-10-17.md) records vehicle/capture/economics boundaries, 16 expanded web investigations, five music candidates, code-effect references and video-skill comparisons. [TRA-01…07 production evidence](../../tools/trailer/history/production-2026-10-17.md) records the first delivery and source identities; [revision 6](../../tools/trailer/history/revision-6-2026-10-17.md) removes the abrupt ending reset for a 58-second cut, retaining the cinematic feature titles, MONSTER CAR 2 jump, twilight Lumber, two Extra rolls, formation opening and continuous score. The [production plan](../../tools/trailer/history/cinematic-trailer.md) retains creative targets and remaining release gates.

### Flight logging

- [FL-01…04: flight logging design, sources and verification](flight-logging/FL-01/README.md); [current manual](../FLIGHT-LOGGING.md). Bounded fixed-wing recorder, exact replay, explicit candidate experiments and CSV analysis.
- [FL-05: exact-replay marker debrief](flight-logging/FL-05/README.md). Offline descriptive windows with explicit state/command timing, complete replay and artifact identities; no pilot grading or physical validation.

### Flight-test battery

[FT-07 card v7, 2026-12-25](flight-test/FT-07/README.md) adds six practical tests, the player's battery and a report that explains the numbers. [FT-06 card v6 and benchmark plans, 2026-12-25](flight-test/FT-06/README.md) adds twelve character tests, configurable plans and the fleet report on all twenty fixed-wing aircraft. [FT-05 card v5 baseline](flight-test/FT-05/README.md) records the eight-aircraft campaign and its validity/physical-evidence limits. Earlier [FT-01](flight-test/FT-01/README.md), [FT-03](flight-test/FT-03/README.md) and [FT-04](flight-test/FT-04/README.md) retain their original cards, source identities and results; compare only compatible tests and configurations. The [tool/card guide](../../research/flight-test/README.md) owns running and comparing campaigns.

[Twin Porter GTP-08/09 rate-moment repair, 2026-12-10](guaro3d-twin-porter/GTP-08-09-2026-12-10.md) records the first source-bound handling diagnosis, CG/ARP rate-moment correction, replay, selected cards and remaining native/physical gates.

### Controller support

[Controller review, 2026-10-14](controller-support-2026-10-14/README.md) records the original gamepad/radio audit, Godot 4.7.2 and SDL sources, and subsequent implementation evidence: explicit device ownership, V2 profiles, safe transitions, menu navigation, free glyphs and native Windows checks. The [implementation plan](../plans/controller-support.md) retains Xbox/DualSense physical and package qualification and optional feedback as open gates. API/synthetic checks do not establish hardware support.

[Radio, dongle and gamepad compatibility audit, 2026-12-31](controller-support-2026-12-31/README.md) holds the device matrix with sources, calibration measurements, fifteen fixes and the open findings. No physical device was tested.

[D6-JETI-00, 2026-10-19](radio-input/D6-JETI-00/README.md) preserves JETI's email, four-page PDF, USB descriptors and simulator profile, with a dated source audit. [D6-JETI-01 implementation](radio-input/D6-JETI-01/README.md) records conservative family recognition, clean defaults, maintained-switch input/setup, native regressions and EN/ES captures. The [JETI support plan](../plans/jeti-support.md) owns remaining physical mapping and qualification; the reported DC-16II basic flight does not close full model/platform qualification.

### Servos

[D6-SAV-00](servos/D6-SAV-00/README.md) retains manufacturer correspondence, catalog sources, conflicting specifications and price-observation limits. The [Savox plan](../plans/savox-servos.md) owns proposed catalog and actuator work. Catalog acquisition does not establish installed hardware identity or measured servo response. [D6-SRV-00](servos/D6-SRV-00/README.md) records the servo load plan's decisions and dated sources (holding torque, voltage scaling, receiver brownout, simulator practice, flutter, product naming; [manifest](servos/D6-SRV-00/sources.json)); the [servo load plan](../plans/servo-dynamics.md) owns loaded response, receiver power and overload work.

### Random failures and emergency practice

[EM-00 source review](failure-mode/EM-00/README.md) records RC receiver/servo/ESC/engine manuals, numerical and damaged-aircraft references, documented one-wing RC landings, and the original session/control limitations. [EM-01 implementation evidence](failure-mode/EM-01/README.md) records software verification of the initial logical-control/throttle mode. [EM-05 evidence](failure-mode/EM-05/README.md) adds capability-bound glow/electric source loss, historical-plan compatibility and transactional replay. [EM-03a evidence](failure-mode/EM-03a/README.md) records the shared actuator kernel, accepted-surface observation, healthy parity and aircraft-specific availability screen. The [EM-00-R1 failure library](failure-mode/EM-00-R1/README.md) catalogs real RC failures, symptoms, recoveries and incidence evidence. [EM-29/30 evidence](failure-mode/EM-29/README.md) records per-type selection, severity bands, onset windows, seven new mechanisms and the elevon exclusion. The [EM-31 study](failure-mode/EM-31/README.md) shows which fleet aircraft could survive partial or full wing loss and why the current aerodynamic model would show a false recovery; its tools are in [`research/failure-mode/em31/`](../../research/failure-mode/em31/). The [failure-mode plan](../plans/failure-mode.md) owns current scope, probability, menus, remaining mechanisms and acceptance. Software verification does not establish physical or pilot validation.

### Natural Random flight

[NR initial implementation](natural-random/README.md) records the stock-only scenario generator, menu/lifecycle checks, numerical flight matrix and native captures. [Active plan](../plans/natural-random-flight.md) retains pilot/readability acceptance and future sky, runway and catalog work.

### Aircraft Workshop

[AE-23b virtual sizes](aircraft-editor/AE-23b/README.md), 2026-10-19, records 10–500% aircraft scaling, saved-build/bundle round trips, strict base/import validation, endpoint flight refinement and exact candidate replay. Native EN/ES captures, unchanged legacy identities, pre-existing golden mismatches and remaining physical/performance limits are retained. [AE-23a](aircraft-editor/AE-23a/README.md) preserves the earlier 35–225% slice.

[AE-03a library save boundaries](aircraft-editor/AE-03a/README.md), 2026-10-19, records 35 injected/native Windows abrupt-writer cases and bounded cleanup of handled first-save failures. It verifies complete records, immutable retries, live-owned cleanup and explicit orphan-lock behavior; partial writes, orphan-stage maintenance and wider filesystem/platform qualification remain open.

[AE-03c recovery](aircraft-editor/AE-03c/README.md), [AE-12/13 measured mass and CG](aircraft-editor/AE-12-13/README.md), and [AE-24d.1 thumbnails](aircraft-editor/AE-24d-1/README.md), 2026-10-19, record detached invalid-draft recovery, fixed-station measured masses and copied-pixel library rendering. Their software/native scopes and remaining physical/platform gates are explicit.

[AE-08b/09 interface delivery, 2026-10-19](aircraft-editor/AE-08b-09/README.md) records the current inspection, compact menus, full-payload draft guards, explicit trace recovery and storage-target safeguards, with software/native evidence and remaining acceptance.

[AE-01–10 initial implementation](aircraft-editor/AE-01-10/README.md) records the initial compiler/store/descriptor/trial/UI checks and native captures. The [Workbench entry point and evidence map](../AIRCRAFT-WORKSHOP.md#verification) also links later identity, imported-model, menu and fuel integration evidence. The [consolidated AE plan](../plans/aircraft-editor.md) owns remaining acceptance.

[AE-00 customization investigation, 2026-10-19](aircraft-editor/AE-00/README.md) records the current code seams, official Godot research, moving-tree diagnostics and an isolated retained-color probe. Compiler/legacy-trial failures and the probe's pause/reset assertions remain open. The resulting requirements and subphases live in the [AE implementation packages](../plans/aircraft-editor.md#56-implementation-packages-and-order).

### RC monster truck

[RCV-33 mud, tire tracks and grass research, 2027-01-01](rc-monster-truck/RCV-33-2027-01-01.md) links the game, soil, water, rendering and tool references behind the [implementation plan](../plans/rc-surface-interaction/README.md). The [runtime checks](rc-monster-truck/RCV-33-runtime-2027-01-01.md) cover the four rigs, HD grass, C++ transport and the separate soil experiment.

Three independent Astra 6.3 reviews of RCV-33 at `1f6383d4c` on 2027-01-01 cover [game engineering](rc-monster-truck/RCV-33-audit-2027-01-01/engineering.md), [the player experience](rc-monster-truck/RCV-33-audit-2027-01-01/player.md) and [release readiness](rc-monster-truck/RCV-33-audit-2027-01-01/release.md).

The [audit follow-up](rc-monster-truck/RCV-33-audit-2027-01-01/follow-up.md) records the fixes, four-wheel soil experiment, rendered grass checks and remaining release gates.

[RCV-53 Névé 360 Trail driving audit](rc-monster-truck/RCV-53/README.md) compares the tracked vehicle with the three wheeled RC cars and documents steering, braking, hill restarts and driver feedback.

[RCV-52 natural ground](rc-monster-truck/RCV-52/README.md) records the reference photographs, matched before/after captures, checks and frame cost of the mounds, soil finish and plants around the airfield circuit.

[RCV-45 prepared native geometry](rc-monster-truck/RCV-45/README.md) ports the unchanged terrain and track calculations into a session-owned native context, with exact sampler comparisons, two-car controls and qualified-scope performance evidence.

[RCV-44 cost diagnosis](rc-monster-truck/RCV-44/README.md) separates the missing native source installation from solver CPU cost, records matched reference/native session trajectories and adds explicit two-car benchmark admission and recording completeness checks. Rendered target qualification remains open.

[RCV-00](rc-monster-truck/README.md) records the original repository/session/menu audit, primary vehicle-physics references, T-Maxx scale and mechanism evidence, free asset candidates and measurement gaps. Later [runtime evidence](rc-monster-truck/RCV-runtime/README.md) and the [operating/research guide](../../research/rc-monster-truck/README.md) describe the experimental ground activity. The [active plan](../plans/rc-monster-truck.md) owns remaining integration and qualification gates; the original source review does not establish physical validation.

### Ground physics

[GP-00–05 evidence index](ground-physics/README.md) covers terrain, per-wheel contact, spin and suspension, profile/session integration, traces, numerical checks and remaining physical calibration. [GP-07](ground-physics/GP-07/README.md) derives the Stik's crash hull from its drawn model and sets airframe sliding friction per field surface from proxy sources ([manifest](ground-physics/GP-07/sources.json); no film-on-grass measurement exists). The [integrated ground model](ground-physics/GP-05/README.md) records current scope and open gates.

### Aircraft standardization

[AS-00–05 evidence index](aircraft-standardization/README.md) covers the fleet audit, v2 contract/schema, source migration, authoring template and verification. The [aircraft data contract](../AIRCRAFT_CONTRACT.md) defines current authoring; measured aircraft mass properties and physical validation remain separate work.

### Extra 300S flight realism

[EX-06/08/09 realism audit](extra-300-realism/README.md) links the manual/source audit, corrections, behavior matrix, regression results and remaining physical gaps. The [Extra guide/plan](../EXTRA-300-PLAN.md) owns current scope and pending work; the research retains dated results and physical gaps.

<a id="avanti-s-flight-realism"></a>

### Ventage Jet flight realism

[AV-14…17 realism investigation](avanti-realism/README.md) records the A200/P100-RX source audit, geometry and mass-property corrections, full-session behavior checks, and remaining physical-validation gaps. The [Ventage Jet plan](../AVANTI-S-PLAN.md) owns pending aircraft work.

[AV-17-R1 keyboard pitch and dive recovery](avanti-realism/AV-17-R1/README.md) records the 2026-10-14 manufacturer/parameter audit, accelerated-stall reproduction, progressive keyboard response, before/after traces and regression evidence.

[AV-17-R2 gamepad pitch and progressive stall](avanti-realism/AV-17-R2/README.md) records the reproduced pure-elevator roll departure, source-based estimated wing polar, fixed gamepad travel, paired traces and remaining physical-validation limits.

[AV-17-R3 rudder release](avanti-realism/AV-17-R3/README.md) records the yaw-moment reference correction, progressive Normal gamepad rudder, paired release traces and preserved pitch behavior.

[AV-18 fuel-turbine source review](turbine-realism/AV-18/README.md) compares identified JetCat revisions, Xicoy and KingTech manufacturer data with original engine experiments, and fingerprints the current propulsion/fuel gaps. The [turbine realism plan](../plans/turbine-realism.md) owns detailed response, ECU, fuel/mass and integration work.

[AV-18…20 implementation](turbine-realism/AV-20/README.md) records continuous turbine RPM, explicit model selection, checkpoint/trace guards, analytic and paired-flight proofs, and remaining physical/ECU/fuel gates. The [AV-10b reference](../../research/avanti-s/av10/README.md) verifies open-system mass mechanics separately from production fuel integration.

### Turbo Lumber Evolution (Timber)

[D6e-R1 climb investigation](flight-dynamics/climb-trim/README.md) records five-aircraft equilibrium and power-step checks, the unresolved reported hands-off Timber climb at 25% power, and the separately verified manual elevator-trim improvement. [D6e-R3 (2026-10-19)](flight-dynamics/power-climb-2026-10-19/README.md) measures hands-off throttle steps on all eight aircraft with the card v5 `power_step` test, traces the glow aircraft's part-throttle climb to the throttle law ([NITRO-06](glow-engines/NITRO-06/README.md)) and checks the fleet's neutral points.

[TT-00](timber-integration/TT-00/README.md) starts the CAD/import and code-seam review; [TT-00-R1](timber-integration/TT-00-R1/README.md) reviews the r1 delivery. [TT-01](timber-integration/TT-01/README.md) freezes the r1 bytes, [TT-02](timber-integration/TT-02/README.md) measures the imported scene and resolves the forward-extent discrepancy, [TT-03](timber-integration/TT-03/README.md) puts the GLB in the app with its model contract and captures, [TT-05](timber-integration/TT-05/README.md) proves the articulation signs, propeller sense, gear wrappers and clearances, and [TT-06](timber-integration/TT-06/README.md) registers the catalog preview entry with the shared test sweep. [TT-07–12](timber-integration/TT-10/README.md) enables experimental electric flight, product controls, runway start and sound with bounded software proofs. [TT-19](timber-integration/TT-19/README.md) records the r2 delivery, authored crash sections and source/package checks; [AS-09/10](aircraft-standardization/AS-09-10-import/README.md) records migration to the shared GLB builder. [TT-20](timber-integration/TT-20/README.md) records the visual finish, contact-driven presentation, factory lamp layout and native review. Current source/pipeline instructions live in the [asset guide](../../assets/aircraft/turbo-lumber-evolution/README.md); remaining TT work and gates live in the [integration plan](../TIMBER-INTEGRATION-PLAN.md).

[TT-21](timber-integration/TT-21/README.md) records Turbo Lumber's render-only optimization: bounded finish caches, batched hub hardware and reduced airborne dust work, with paired timing and unchanged-render evidence.

[TT-22](timber-integration/TT-22/README.md) records the Turbo Lumber parts/price audit, separated propeller and spinner billing, and the parts-first accident report with native English, Spanish and crash verification.

### X8 flying wing

[X8-01](skywalker-x8/X8-01/README.md) collects the NTNU Skywalker X8 tunnel, CFD and flight-identification sources, measured masses and inertia, retail data, UIUC propeller tables and EPO data. [X8-02](skywalker-x8/X8-02/README.md) binds the r4 model with elevon roles; [X8-04](skywalker-x8/X8-04/README.md) records the elevon, tailless, pusher and tolerant-hull contract extensions; [X8-06](skywalker-x8/X8-06/README.md) derives the physics data; [X8-07](skywalker-x8/X8-07/README.md) the hand-launch start and its throw sources; [X8-12](skywalker-x8/X8-12/README.md) the optimization round (trim solver stagnation, steady-rpm reuse); [X8-13](skywalker-x8/X8-13/README.md) the roll response identified from raw flight logs; [X8-14](skywalker-x8/X8-14/README.md) the pitch response and the negative stall from the same logs; [X8-09](skywalker-x8/X8-09/economy.md) the cost dossier; [X8-10](skywalker-x8/X8-10/README.md) the verification and flight-test card. Remaining work lives in the [integration plan](../X8-PLAN.md).

### Desktop delivery

[DT-UPD-00, 2026-11-17](desktop-delivery-investigations/DT-UPD-00/README.md)
investigates GitHub-only game updates: current-source audit, framework comparison,
authenticated metadata and native recovery design, zero-budget constraints, 82 future
acceptance cases and an offline protocol draft. The
[27 additional game/component studies](desktop-delivery-investigations/DT-UPD-00/game-update-survey.md)
add 115 pinned primary files, reusable-component spikes and player help drafts. The
[update system plan](../plans/github-updates.md) owns implementation; no installed
updater, delta savings or native recovery is claimed.

[DT-INS-05, 2026-12-26](desktop-delivery-investigations/DT-INS-05/README.md) checks SignPath Foundation eligibility for Windows, with comparable games and a draft inquiry about bundled assets and signing scope.

[DT-INS-22, 2026-12-20](desktop-delivery-investigations/DT-INS-22/README.md) records a Universal DMG trial, installed reference identity and the local Gatekeeper rejection on an M1.

[DT-INS-00, 2026-12-16](desktop-delivery-investigations/DT-INS-00/README.md) measures the v0.6.6 package
(content by group, repeated data, long-range compression) and compares zero-cost installer trust routes and
answers to GitHub's 2 GiB release limit. The [installer plan](../plans/desktop-installers.md) owns the work;
no installer was built.

Start with [DT-00](desktop-delivery-investigations/DT-00/README.md), then see [DT-00-R1](desktop-delivery-investigations/DT-00-R1/README.md) and [DT-00-R2](desktop-delivery-investigations/DT-00-R2/README.md) for platform, installer, display, performance and native-test research. The [desktop delivery plan](../DESKTOP-DELIVERY-PLAN.md) tracks acceptance.

[DT-LNX-00, 2026-10-28](desktop-delivery-investigations/DT-LNX-00/README.md) audits current Linux exports/native sidecars, the pinned Wayland fallback risk, ARM64 gaps, AppImage/Flatpak/DEB/RPM policy, update/removal, GitHub promotion and download UX against primary sources. The [Linux execution plan](../plans/linux-support-distribution.md) assigns DT-LNX-01…13; no new Linux hardware, package or performance acceptance is claimed.

[DT-LNX-02a/b](desktop-delivery-investigations/DT-LNX-02/README.md) records implemented export output isolation, checkout locking, exact CI package selection and installed-template integrity checks. Full release manifests and native platform acceptance remain open.

[DT-LNX-02c/03a](desktop-delivery-investigations/DT-LNX-02/manifest-abi.md) extends that foundation with actual input hashes, strict release-manifest/transfer checks, a static final-ZIP ELF inventory and current-tag verification. Source/SBOM/signed provenance and provisioned/native acceptance remain open.

The [November 2 technical background](apple-silicon-technical-background-2026-11-02.md) preserves the source audit and rejected alternatives. The [Apple Silicon qualification plan](../plans/apple-silicon-performance.md) owns current work and acceptance. The [Apple/Godot audit, 2026-10-28](desktop-delivery-investigations/DT-MAC-00-R2/README.md), [twenty investigations, 2026-10-24](desktop-delivery-investigations/DT-MAC-00-R1/README.md) and [initial review](apple-silicon-performance-2026-10-24.md) retain dated source evidence. [DT-MAC-02](desktop-delivery-investigations/DT-MAC-02/README.md) records implemented Windows preparation and incomplete native qualification; no Mac performance result is inferred from those fixtures.

[MetalFX and frame-generation research, 2026-11-14](desktop-delivery-investigations/metalfx-frame-generation-2026-11-14.md) distinguishes Apple API/M1 eligibility from the pinned engine's Mobile/Forward+ integration, preserves the existing short Retina Spatial result, and separates generated cadence, control latency and shader/presentation stutter. This is desk research, with no new hardware result or default change.

[Twenty MetalFX implementation investigations, 2026-11-14](desktop-delivery-investigations/metalfx-20-investigations-2026-11-14.md) examine exact engine callbacks, capabilities, motion/history/color contracts, frame presentation, synchronization, RT reuse, denoised masks, memory, compilation and deployment. Official documentation, pinned GitHub code/issues and scoped forum cases are translated into changes and prepared fixtures in the [four-technology plan](../plans/apple-metalfx.md); native checks remain unexecuted.

[First MetalFX implementation evidence, DT-MAC-11a/07a1](desktop-delivery-investigations/DT-MAC-11a/README.md) records native M1 prerequisite tests, a 1080p Spatial GPU witness, actual four-descriptor allocation observations, reproducible engine intake and failure-adapter work. The observed M1 denoised support/allocation disagrees with the Apple9 feature-table floor; execution, the real RT producer, production presentation and performance remain separate gates.

[External Apple Silicon handoff integration, 2026-11-14](desktop-delivery-investigations/external-handoffs-2026-11-14.md) consolidates both supplied reports with hashes and overlap verification, routes all twenty original and twelve second-pass entries to existing owners, and preserves the synthetic allocation witness's limits. The [master work order](../plans/apple-silicon-performance.md#17-external-handoff-work-order-2026-11-14) owns implementation and acceptance; no pasted command or new runtime optimization was executed during intake.

[Apple Silicon cross-platform audit, 2026-11-06](apple-silicon-cross-platform-audit-2026-11-06.md) distinguishes optimizations already in shared game code, Apple-specific policy, remaining branch/release integration, rejected experiments and the next non-Apple qualification work. It is a source/evidence review, not a new benchmark.

[Apple Silicon comparable projects, 2026-11-12](native-kernel/apple-silicon-comparables-2026-11-12.md) records primary CPU-library, GPU-physics, rendering and energy measurements, their numerical/workload limits and their implications for the conditional native evaluator plan. These are external results, not measured OpenRC Mac gains.

[Twelve investigations reinforcing the native Apple plan, 2026-11-12](native-kernel/apple-silicon-plan-reinforcement-2026-11-12.md) records source-backed findings, concrete plan changes, negative controls and stop conditions for numerics, measurement, ownership, ABI, distribution, replay and CI. It records the completed desk-research stage before the subsequent hardware work and implementation below.

[M1 access and isolated numerical experiments, 2026-11-12](native-kernel/apple-silicon-m1-experiments-2026-11-12.md) follows that desk research with successful SSH, checked math tests and a standalone ARM64 build. It records a NaN odd-tail counterexample in disposable NEON/vDSP code, a differing max helper and exploratory timing limits; no native evaluator or product qualification is claimed.

[DT-MAC-04n1 implementation evidence](native-kernel/DT-MAC-04n1/README.md) records the scalar ARM64 port, strict experimental builder, exact numerical corpus, 1,386 verified stock flight cases with 42 open rows, source CPU screen and package controls. The bounded assessment retains explicit experimentation and defers automatic admission and production delivery; full fleet, normal hardened-package and product-performance gates remain open.

[DT-MAC-04n4 source-default ledger](native-kernel/DT-MAC-04n4/README.md) records the adopted guarded source-editor M1 route, current-source numerical/CI qualification, actual paired callback/live/resource observations and canonical/prepared replay consumers. It distinguishes retained B4 results from B5, explicitly limits the audio-off technical Home check and retains the audio-enabled shutdown failure; public signed distribution remains deferred.

### Roadmap knowledge base (all phases)

[Roadmap investigations](roadmap-investigations/README.md) collects pre-work research for numerics, aerodynamics, propulsion, ground handling, radio, weather, validation, aircraft data and presentation. Read the relevant phase brief before starting its implementation step.

### Crash and damage

[Crash investigation index](crash-damage-investigations/README.md) covers contact diagnostics, structural-source work and presentation evidence. The [crash and damage guide](../CRASH-DAMAGE-PLAN.md) separates implemented experimental effects from structural validation and damaged-flight work.

### Flight model and simulation

Use the [flight-model audit](flight-model-robustness-audit.md), [repair implementation record](flight-repair-implementation.md) and [D8b-R2 pull-up investigation](flight-robustness/D8b-R2/README.md) (with the [D8b-R2d analog evidence: measured Ultra Stick 120 lift retention and roll damping, scoring bench and candidate results, 2026-10-19](flight-robustness/D8b-R2/analog/README.md)) for the main handling history. Current implementation boundaries are in [STACK](../STACK.md); the [roadmap](../../ROADMAP.md) owns remaining gates.

| Topic | Evidence entry points |
| --- | --- |
| Aerodynamics and wake | [D11-R1 aileron calibration and D6e-R5 sport dual rates](aero-consistency/D11-R1/README.md), [D11d induced flow](aero-consistency/D11d/README.md), [E0a2a/b downwash](aero-consistency/E0a2b/README.md), [D11f yaw damping](aero-consistency/D11f/README.md), [D11g rate derivatives](aero-consistency/D11g/README.md), [elevator root-cause investigation, closed 2026-10-18](flight-dynamics/elevator-repair-2026-10-13.md), [D10-R2 Ugly Stik lateral-directional stability: predicted fin-efficiency/fuselage Cnβ adopted against flight-identified Stiks, reference-based recovery criteria, R02 induced operator (2026-10-18)](flight-dynamics/stik-lateral-directional-2026-10-18/README.md), [D10-R4 developed spin and post-stall lift retention against measured RC data (2026-10-19)](flight-dynamics/spin-post-stall-2026-10-19/README.md), [D10-R5 Ugly Stik roll due to sideslip across the load regimes: wing-body couple (2026-10-19)](flight-dynamics/stik-roll-sideslip-2026-10-19/README.md), [E0a2c/D11i/D11j regime consistency of the generated aircraft](aero-consistency/E0a2c/README.md), [E0b1 actuator-disc wake](propwash/E0b1/README.md), [E0b6 swirl](propwash/E0b6/README.md), [E0b6p cost work](propwash/E0b6p/README.md), [E0b7 observation preparation](propwash/E0b7/README.md), [M5-GE-1 ground effect](ground-effect/M5-GE-1/README.md) |
| Trim and launch point | [D6-TRIM-01 natural out-of-trim airframes: rigging offsets, fleet hands-off calibration and trim persistence (2026-10-27)](radio-input/D6-TRIM-01/README.md); [D6e-R3/R4 part-throttle climb across the fleet, the 50 % level trim and the launch trim throttle (2026-10-19/20)](flight-dynamics/power-climb-2026-10-19/README.md) with its [neutral-point check](flight-dynamics/power-climb-2026-10-19/neutral-point-check.md) and [trim-practice comparison](flight-dynamics/power-climb-2026-10-19/trim-practice-comparison.md); [D6e-R1 climb investigation](flight-dynamics/climb-trim/README.md) |
| Simulation state, replay and cost | [simulation foundation SF-00…09 and SF-04b (kernel contract, event locators, substeps, environment, law harness)](simulation-foundation/README.md), [H4–H5 profiling](simulation-state/H4-H5/README.md), [H8 checkpoints](simulation-state/H8/README.md), [H9 tolerance replay](simulation-state/H9/README.md), [H11 contacts](simulation-state/H11/README.md), [H12 local-strip aero](simulation-state/H12/README.md), [H13 slipstream](simulation-state/H13/README.md), [H14 tilted shaft](simulation-state/H14/README.md), [H15 attached flow](simulation-state/H15/README.md), [H16 ground-stage layout queries](simulation-state/H16/README.md), [H17 segmented-slipstream invariants](simulation-state/H17/README.md), [H18 ground-effect wake reuse](simulation-state/H18/README.md), [Gate P native-kernel comparison](simulation-state/Gate-P/README.md) |
| Ground handling and circuits | [E5a taildragger breadth](ground-contact/E5a/README.md), [E3b2 runway equilibrium](ground-contact/E3b2/README.md), [E3c1a landing baseline](ground-contact/E3c1a/README.md), [E3c2a circuit](ground-contact/E3c2a/README.md), [E4a replay regression](ground-contact/E4a/README.md), [PT2 pilot preparation](ground-contact/PT2/README.md) |
| Propulsion | [G1a1 propeller sources](propulsion/G1a1/README.md), [G1b1 operating range](propulsion/G1b1/README.md), [G2a coupled shaft](propulsion/G2a-RK4/README.md), [EL1a-R1 sources](propulsion/EL1a-R1/README.md), [EL1a-R2 implementation research](propulsion/EL1a-R2/README.md), [EL2a-P3 optimization](propulsion/EL2a-P3/README.md), [EL2a-E1 ground scenarios](propulsion/EL2a-E1/README.md); see the [electric propulsion plan](../ELECTRIC-PROPULSION-PLAN.md). Battery: [BAT-00 sources](battery/BAT-00/README.md), [BAT-04 specification](battery/BAT-04/specification.md), [BAT-05 cell fits and packs](battery/BAT-05/README.md), [BAT-06…13 integration](battery/BAT-10/README.md), [BAT-14/15 telemetry overlay](battery/BAT-15/README.md); see the [battery plan](../plans/battery-realism.md) |
| Two-stroke and four-stroke glow engines | [NITRO-00 manufacturer sources and limits](glow-engines/NITRO-00/README.md), [NITRO-01 standalone mean-cycle/profile proof](glow-engines/NITRO-01/README.md), [NITRO-06 throttle as a flow restriction (2026-10-19)](glow-engines/NITRO-06/README.md) with its [part-throttle literature note](glow-engines/NITRO-06/throttle-power-research.md); separate family milestones and acceptance belong to the [RC glow engine realism plan](../plans/RC_NITRO_ENGINE_REALISM_PLAN.md) |
| Fuel, mass and balance | [FUEL-00 audit and sources](fuel-systems/FUEL-00/README.md): fleet CG shift and static margin from full to empty, glow variable-mass law check, consumption and feed numbers, fuel densities, tank placement and balance practice, JSBSim tank model; [FUEL-12 completion evidence](fuel-systems/FUEL-12/README.md); behavior belongs to the [fuel standard](../FUEL-SYSTEM.md), remaining qualification to its [plan](../plans/fuel-mass-balance.md) |
| Validation and data | [VAL-3 reference dashboard](validation/VAL-3/README.md), [VAL-5a weighing](validation/VAL-5a/README.md), [VAL-6a inertia](validation/VAL-6a/README.md), [VAL-7a propeller](validation/VAL-7a/README.md), [VAL-7b throttle](validation/VAL-7b/README.md), [VAL-7c uncertainty](validation/VAL-7c/README.md), [VAL-8a ground-run video](validation/VAL-8a/README.md), [VAL-8b roll video](validation/VAL-8b/README.md), [DATA-1 freshness](aircraft-validation/DATA-1/README.md), [DATA-4a schema checks](aircraft-validation/DATA-4a/README.md) |
| Weather and input | [wind implementation](../WIND-ATMOSPHERE-REFERENCE.md#evidence-wind-implementation), [M5-W04a turbulence](../WIND-ATMOSPHERE-REFERENCE.md#evidence-wind-implementation-m5-w04a), [M5-ATM-1 density kernel](../WIND-ATMOSPHERE-REFERENCE.md#evidence-atmosphere-m5-atm-1-kernel), [D6b-R2 calibration rearming](radio-input/D6b-R2/README.md), [D6e dual rates and expo](radio-input/D6e/README.md), [F1 diagnostics](radio-input/F1/README.md), [F3b1 event cost](radio-input/F3b1/README.md), [F6a latency capture](radio-input/F6a/README.md), [F6b latency reduction](radio-input/F6b/README.md) |
| Integrity checks | [C7-R2 trace metadata](trace-integrity/C7-R2/README.md), [D4-R2 trim integrity](trim-integrity/D4-R2/README.md), [DATA-3 input identity](aircraft-validation/DATA-3/README.md) |

### Ugly Stik

The [two-variant integration plan](../plans/ugly-stik-two-variants.md) preserves the existing basic Ugly Stik and its tests unchanged, adds one electric 6S stock choice, and retains hidden glow configurations as technical fixtures. The [2026-11-08 motor selection](propulsion/ugly-stik-6s-selection-2026-11-08.md) compares manufacturer sources and records the initial Scorpion candidate; implementation and physical validation remain pending.

Start with the [current model guide and remaining acceptance](../UGLY-STIK-PLAN.md) and [authoring/capture pipeline](../../assets/aircraft/ugly-stik-60/README.md). Dated evidence includes the [source and local-reference map](ugly-stik-resources.md), [model investigations](ugly-stik-investigations/README.md), [v4 delivery](ugly-stik-model-v4.md), [engine v5](ugly-stik-engine-v5.md) and [US-V09…12 finish/feedback passes](ugly-stik-finish-v6.md). Visual and authoring work is indexed under [visual investigations](ugly-stik-visual-investigations/README.md) and [tooling investigations](ugly-stik-tooling-investigations/README.md).

### Extra 300S

The [BG-15 finish audit](big-gasser/BG-15/README.md) records the defects, repairs and checks of the Big Gasser's stock paints.

The experimental **Big Gasser 123** has a [flight and God Test guide](big-gasser/2026-12-16-realism.md), [research register](big-gasser/2026-12-16-evidence.md), [delivery and Blender audit](big-gasser/2026-12-16-delivery.md), [first engineering flight](big-gasser/2026-12-16-flight.md) and [integration plan](../plans/big-gasser.md). Later trials cover [post-stall flight](big-gasser/2026-12-25-post-stall-trial.md), [wing inertia and roll response](big-gasser/2026-12-27-wing-inertia.md) and [aileron linkage, hover and snap exits](big-gasser/2026-12-27-3d-controls.md).

**Mega Stick** · [Delivery and measurements](mega-stick/2026-12-17-delivery.md) · [Low tier](mega-stick/2026-12-17-low-tier.md) · [Assembly and mechanisms](mega-stick/2026-12-17-assembly-audit.md) · [Variant physics and ground handling](mega-stick/2026-12-18-variants.md) · [Stock finishes and shadow checks](mega-stick/2026-12-20-covering.md) · [Mechanical revision and GP123 inspection](mega-stick/2026-12-21-mechanical-audit.md)

**Explore This Model** · [GP123 engine lab](exploration/engine-lab.md) · [Airframe structure and D-tube sheeting](exploration/airframe-structure.md)

Read the [family research](extra-300-family-research.md), [integration audit](extra-300-integration-audit.md), [realism audit](extra-300-realism/README.md), and [generated physics derivation](../../research/extra-300/ex05/derivation.md). Shared authoring tools are in [extra-aircraft-tooling](extra-aircraft-tooling/README.md). The [Extra guide/plan](../EXTRA-300-PLAN.md) owns current implemented scope, verification gaps and remaining work.

<a id="avanti-s"></a>

### Ventage Jet

The [AV-32 finish audit](avanti-blender/AV-32/README.md) records the defects, repairs and checks of the jet's stock paints.

The [AV-09 landing-gear evidence](avanti-gear/AV-09/README.md) covers the Blender retract mechanism, runtime actuator, runway support, steering, brakes, replay and exported-package captures.

The [AV-09-F flap evidence](avanti-flaps/AV-09/README.md) covers the manufacturer's detents and elevator mix, estimated aerodynamic model, sampled travel, keyboard/controller/AUX integration, paired input-tape comparisons and exact replay.

The simulator name is Ventage Jet; the source aircraft is the SebArt Avanti S (A200). Start with [family research](avanti-s-family-research.md), the [integration audit](avanti-s-integration-audit.md), and [AV-06 physics model](avanti-s-av06-physics-model.md). The current imported model, turbine installation, control rig, collision witnesses and Windows package proof are in [AV-31 Blender integration](avanti-blender/AV-31/README.md), with regeneration in the [asset guide](../../assets/aircraft/avanti-s-a200/README.md). The [v4 contour study](avanti-s-refinement-v4.md) describes the superseded visual blockout. Generated measurements and viewers remain in [research/avanti-s](../../research/avanti-s/). The [Ventage Jet guide/plan](../AVANTI-S-PLAN.md) owns current implemented scope, verification gaps and remaining aircraft work.

### P-51D

Use [family research](p51-family-research.md), the [P-51 flight-realism brief](p51-flight-realism.md), and the [P51-15 airborne results](p51-realism/P51-15/airborne-results.md) with its [ground results](p51-realism/P51-15/ground-results.md) and [source/physics audits](p51-realism/P51-15/physics-audit.md). Silhouette and finish reviews are [P51-02](../../research/p51/p51-02/silhouette/README.md), [visual review v1](p51-visual-review-v1.md) and [visual review v2](p51-visual-review-v2.md); the current shape is [P51-V16](p51-realism/P51-V16/README.md). The [P-51 guide and remaining plan](../P51-PLAN.md) owns current scope and pending acceptance; the reports retain dated results. The [physics derivation](../../research/p51/p51-05/derivation.md) owns generated calculations.

### Menus and product shell

[Menu investigations](menu-investigations/README.md) is the index for UI- and input-focused probes. See the [vehicle switching audit](menu-investigations/2026-12-13-vehicle-switching.md) for Home preview loading and cache behavior. Start with [UI-06d](menu-investigations/UI-06d/README.md) for the current interactive launch profile and [UI-20](menu-investigations/UI-20/README.md) for the shell audit. The [menu plan](../MENU-PLAN.md) and [redesign plan](../plans/menu-redesign.md) own follow-up work.

### Loading responsiveness

[28 November Windows measurements](loading-screen-responsiveness/2026-11-28-windows-loading.md) retain normal-audio and reduced-motion trials, source identities, reductions and foreground/exit limits. The [27 pinned implementation studies](loading-screen-responsiveness/2026-11-28-source-studies.md) supply experiment rationale. The [active task](../plans/home-to-flight-loading.md) owns current experiments and acceptance.

### AI flight companions

The [companion evidence index](ai-companions/README.md) separates dated behavior, source/solver identity, lifecycle, traffic and performance receipts. Use the [current admission guide](../AI-FLIGHT-COMPANIONS.md#current-admission) before planning a live companion check.

### Flight overlays

[HUD-01…10 evidence](flight-overlays/HUD-01-10/README.md) records the overlay tests, trace identity with overlays on and the per-frame cost. The [six-face transmitter checks](flight-overlays/HUD-15-19/README.md) cover picker behavior, flight invariance and headless M1 callback timings. The [flight overlays plan](../plans/flight-overlays.md) owns open work.

### Camera views

[Pilot-station VR research, 2026-12-29](virtual-reality/README.md) compares headset routes, existing simulators and Godot's XR implementation. The [headset-free protocol](virtual-reality/headset-free.md) separates test doubles, runtime simulation and device evidence.

[CAM-00…10 first delivery](camera-views/CAM-01-10/README.md) records camera math, routing, native comparisons, trace identity and measured cost in its stated environment. The [2026-10-24 camera audit](camera-views/CAM-AUD-2026-10-24/README.md) measures the remaining defects (resolution-dependent auto-zoom, chase frame-rate dependence, overhead flip, crash and route bypasses) and surveys simulators, real cameras, comfort and Godot 4.7/4.8. [CAM-23…27](camera-views/CAM-23-27/README.md) fixes its first findings: resolution-independent auto-zoom and FAR, frame-rate-independent chase, wreck framing after a crash, helicopter camera parity, truck near plane and the jitter-fix setting. [CAM-02b/17/29](camera-views/CAM-02b-17-29/README.md) adds per-view near planes, the Settings Camera page and eased orbit controls; [CAM-06/06b/28/14](camera-views/CAM-06-28/README.md) the pilot-view aids as options and the fly-by view; [CAM-09](camera-views/CAM-09/README.md) obstacle clearance for chase, orbit and fly-by and the 3D-follow chase. The [camera plan](../plans/camera-views.md) owns remaining view, audio-listener and pilot-acceptance work.

### Dynamic lighting

[Dynamic lighting audit, 22 December 2026](dynamic-lighting/audit-2026-12-22.md) compares calculated light levels with published values, lists every local light, shows the night defects on trucks and in the High sky, and grades the public sources. [Phase 0 results](dynamic-lighting/phase-0-2026-12-22.md) of the same date hold the night repairs for trucks, crash fire and the High sky, the grey-card checks and the first cost table. [Phase 1 results, 23 December 2026](dynamic-lighting/phase-1-2026-12-23.md) cover the lamp table, the shared limit for light pools and the lamps that never reached the turf. [Exposure results](dynamic-lighting/exposure-2026-12-23.md) of the same date cover the new exposure rule, dusk and night views before and after, and the cost of Phase 1 on a real GPU. The [review of every hour and sky](dynamic-lighting/review-2026-12-23.md) of the same date finds what still looks wrong at sunset, in late twilight, under heavy cloud and on the snapshot route. [Phase A results](dynamic-lighting/phase-a-2026-12-23.md) show the repairs: a twilight compared with measurements from 1952, one route for every time choice and glow that keeps its level at night. All support the [plan](../plans/dynamic-lighting.md). [Phase B, 24 December 2026](dynamic-lighting/phase-b-2026-12-24.md) holds the new daylight: light and shade before and after, soft contact, the tone-curve comparison, faults found on an RTX 3060 Ti and an M1, and its cost. [Natural light becomes the default, 25 December 2026](dynamic-lighting/natural-light-default-2026-12-25.md) shows every hour before and after, the repairs that made Standard match High, start-up times and cost. [Air, golden hours and night eyes](dynamic-lighting/phase-c-2026-12-25.md) of the same date holds Phase C: haze with colour, morning mist, the last light on clouds and summits, a dawn that passes, the lit storm tower and night vision. [Contact and surfaces](dynamic-lighting/phase-d-2026-12-25.md) of the same date holds Phase D: sun through film and leaves, shade under the shelters, one shadow per tree, and three trials that were measured and left out. [Lamps at night, before Phase E](dynamic-lighting/night-lamps-2026-12-25.md) of the same date measures when each lamp comes on, how strong it is drawn against its real light, which lamps a Mac drops on the turf, and whether a beam would show in the air. [When a lamp comes on](dynamic-lighting/phase-e1-2026-12-26.md), 26 December 2026, is the first delivery of Phase E: one rule for every lamp, the hours of an evening under three sky cards, and lamps in a dark storm by day.

### Visual quality and landscape

[Flight image and lighting](moonshot/flight-image-2026-12-21.md) and [field rendering](moonshot/field-rendering-2026-12-21.md), 21 December 2026, connect retained views, screen size, lighting samples and production techniques to the [graphics moonshot](../plans/graphics-moonshot.md).

[AAA vehicle finishes and visibility, 20 December 2026](vehicle-skin-rendering-2026-12-20.md) connects production techniques and reference code to skin UV measurements, normal filtering and shadow collection.

[Flight pacing implementation, 16 December 2026](visual-quality-implementation/VQ-07/flight-pacing-implementation-2026-12-16.md) compares staged preparation and daylight lighting changes on the UHD 630, including the cost of returning to full resolution.

[Dynamic resolution and long frames in flight, 16 December 2026](visual-quality-implementation/VQ-07/flight-frame-pacing-2026-12-16.md) compares fixed and adaptive UHD 630 flights, first and repeated launches, scene shader cache activity, delayed transition stalls and controller blind spots.

[Dynamic resolution audit, 16 December 2026](visual-quality-implementation/VQ-07/dynamic-resolution-audit-2026-12-16.md) covers device support, raster checks, recovery failures and 32 research questions applied to flight.

[Intel and AMD integrated graphics, 16 December 2026](visual-quality-implementation/VQ-07/integrated-graphics-2026-12-16.md) covers pauses at 100% scale, staged draws, Mesa timing, CAS and target reuse on the UHD 630, plus AMD policy checks.

The [external 3D environment survey, 2 December 2026](3d-environment-research-2026-12-02.md) catalogs 79 candidates and their source and license evidence. [Kyoto · Pontocho](../LANDSCAPES.md#kyoto-pontocho) adapts entry A07.

[Stik shadow comparison, 16 December 2026](native-shadows-2026-12-16/README.md) separates the Uranio GPU comparison from four-host viewer response and preserves the failing gear views.

[Standalone C++ shadow audit](native-shadows-2026-12-11/README.md) covers the renderer proposal, main integration and numerical experiments.

Shadow follow-up: [runtime and primary-source audit, 2026-10-31](shadows-2026-10-31.md) checks current projection/native paths, engine-pin capabilities, free tools and negative contact-shadow evidence. Its [18 further internet investigations](shadows-2026-10-31.md#second-round-18-internet-investigations) evaluate Godot internals, techniques, libraries, addons and GPU tools. [Six additional C++ investigations](shadows-2026-10-31.md#third-round-six-c-efficiency-investigations) assess bulk APIs, geometry helpers, worker jobs, native submission/import and extension-versus-engine integration. Each has an experiment and disposition. The [VQ-04b shadow plan](../plans/shadows.md) integrates the findings into detailed shadows, settings, targeted efficiency work and 1080p-first qualification. Check that plan for current implementation and open evidence.

DLSS/FSR follow-up: [2026-10-24 investigation](advanced-graphics-2026-10-21/dlss-fsr-2026-10-24.md), [stock FSR2 evidence](visual-quality-implementation/VQ-07/fsr2-2026-10-24/README.md), and [custom-engine FSR3/DLSS evidence](visual-quality-implementation/VQ-07/native-reconstruction-2026-10-24/README.md) retain their build-specific scope. The [2026-10-28 AMD re-audit](advanced-graphics-2026-10-21/amd-fsr-2026-10-28.md) verifies SDK2.4's new Vulkan path and informs the [FSR completion plan](../plans/amd-fsr-completion.md). FSR4 and frame generation remain pending implementation/qualification.

Advanced graphics: [independent source audit, 2026-10-21](advanced-graphics-2026-10-21/README.md) preserves the supplied AAA graphics brief, checks Godot/vendor capabilities and identifies current sky/water migration risks. A [second round of 25 investigations](advanced-graphics-2026-10-21/round-2.md) adds GitHub, Reddit, Godot Forum, tool and documentation evidence with explicit experiment decisions. The [VQ-07 upgrade plan](../plans/advanced-graphics.md) owns the isolated comparison and conditional High-profile proposal; no new runtime or performance result is claimed.

Tree/forest follow-up: [source and current-code audit, 2026-10-17](tree-forest-quality-2026-10-17.md), with [25 additional investigations](tree-forest-quality-2026-10-17.md#second-round-25-additional-investigations). The [first implementation evidence](visual-quality-implementation/L6a-R1/README.md) records seven retained CC0 forms, a downloaded realistic sapling comparison, same-count irregular forest placement, imported-tree wind, source validation and native checks. The [tree/forest quality plan](../plans/tree-forest-quality.md) retains remaining qualification gates; no tree geometry was modeled. Later tree evidence, with status in the plan's [follow-ups](../plans/tree-forest-quality.md#follow-ups-2026-10-21): [L15b-R2 close-tree wind](visual-quality-implementation/L15b-R2/README.md), [L6c-R1 beech, young oak and distant crowns](visual-quality-implementation/L6c/species-variety/README.md), [L7-R3 near woods](visual-quality-implementation/L7-R3/README.md), [L7-R4 far woods](visual-quality-implementation/L7-R4/README.md), [L8a-R1 3D trees in front of the pilot](visual-quality-implementation/L8a-R1/README.md), [L8a-R2 matte foliage](visual-quality-implementation/L8a-R2/README.md), [L6c-R2 club bark LOD](visual-quality-implementation/L6c-R2/README.md), the [LU-34 scene budget](landscape-upgrade/LU-34/README.md) with its per-instance correction, and the [VQ-06b Scene detail preset](visual-quality-implementation/VQ-06b-scene-detail/README.md).

Grass-specific follow-up: [44 source investigations, 2026-10-17](grass-quality-2026-10-17.md), comprising the original 20 plus 24 additional studies of Godot documentation, free assets, papers, libraries, forums and Reddit. The [grass quality plan](../plans/grass-quality.md) maps findings to implementation steps, triggers and acceptance criteria. [Opt-in implementation evidence](visual-quality-implementation/grass-quality/README.md) covers shared photographic turf, species allocation, imported wind and the remaining full-session/owner gates.

The [runway grass study, 2026-12-31](interactive-runway-grass-2026-12-31.md) estimates what the pilot can see during takeoff. [Six follow-up rounds](interactive-runway-grass-2026-12-31.md#six-rounds-of-follow-up-research) cover the altitude cutoff, placement, native buffers, GPU work, wheel impressions and profiling.

The [runway grass review, 2027-01-01](runway-grass-review-2027-01-01.md) brings together real turf photographs, a landing and propeller interaction proposal, and an independent game development audit. It records simulated propeller clearances for the Stik and Extra and a terrain overlap at the circuit entrance.

The [touchdown review, 2027-01-01](runway-grass-touchdown-2027-01-01.md) checks the implemented effect against ten more photographs and the recorded takeoffs. It gives reproducible cases for a missed tyre contact, a moving foreground patch and early loss of detail at higher resolutions.

Current implementation guidance is in the [visual quality guide](../VISUAL-QUALITY-PLAN.md) and [landscape guide](../LANDSCAPE-PLAN.md). The [landscape-upgrade evidence index](landscape-upgrade/README.md) preserves LU-00…27 verification and remaining limits. Evidence entry points:

- Direction, sources and baseline: [landscape research](landscape-research.md), [visual tools](visual-quality-tools-2026-10-05.md), [tree resources](tree-resource-review-2026-10-06/README.md), and [asset-source catalog](asset-sources-catalog-2026-10-06.md).
- Readability and rendering: [VQ-01a/b capture protocol](visual-quality-implementation/VQ-01a/README.md), [L6c blinded owner kit](visual-quality-implementation/L6c/README.md), [VQ-04a projected silhouette](visual-quality-implementation/VQ-04a/README.md), [VQ-05 propeller blur](visual-quality-implementation/VQ-05/README.md), [L9e filtered turf](visual-quality-implementation/L9e/README.md), and [L15b tree motion](visual-quality-implementation/L15b/README.md), [L15d cloud shadows](visual-quality-implementation/L15d/README.md).
- Field details and upgrade evidence: [L10c barrier](visual-quality-implementation/L10c/README.md), [L10d contact cue](visual-quality-implementation/L10d/README.md), [landscape improvements](landscape-improvement-2026-10-07/README.md), [LU-00–07 upgrade evidence](landscape-upgrade/README.md), and [LU-05 collision report](landscape-upgrade/LU-05/collision-report.md).
- Scenery source rationale: [field imagery](scenery-investigations/05-landscape-image-review.md), [tree review](tree-resource-review-2026-10-06/README.md), and the [landscape research index](landscape-investigations/README.md).
- Earlier controls and trials: [initial visual baseline](visual-quality-baseline-2026-10-05/README.md), [second-round techniques and probes](visual-quality-round2/README.md), [material trial](visual-quality-material-trial-2026-10-06.md), [nature trial](visual-quality-nature-trial-2026-10-06.md), [asset supplement](visual-quality-supplement-2026-10-06.md) and [plugin supplement](visual-quality-supplement-plugins-2026-10-06.md). These snapshots retain their original workload and date.
- Ground-vehicle materials: [close-view audit](rc-ground-closeup-2026-10-15/README.md) and [L9d implementation evidence](rc-ground-implementation-2026-10-15/README.md) distinguish source candidates, adopted textures, paired views and unresolved cost/qualification limits.
- Sun ([plan](../plans/sun.md)): [SUN-00 audit, glare physiology and prior art](sun/SUN-00/README.md) with its [tagged source snapshot](sun/SUN-00/research-2026-10-19.md), [SUN-01…05 disc, veil, bleaching and lens results](sun/SUN-01-05/README.md), and [SUN-02b/05b/06/09 veil colour, real-flight checks, eyewear and skyline](sun/SUN-02b-06-09/README.md).

### Ray tracing

[Unified plan](../plans/optional-ray-tracing.md) · [Source and visual audit, 27 December 2026](ray-tracing/2026-12-27-audit.md) · [GPU fixtures](../../research/performance/raytracing/README.md) · [Offline measurements](../../research/performance/raytracing/realism/README.md)

| Question | Evidence by step |
| --- | --- |
| What informed the design? | [Engine and host probes, external audits](ray-tracing/2026-12-11-plan-inputs.md) · [Scene census](ray-tracing/2026-12-11-next-tier-inputs.md) · [Host crashes and shutdown](ray-tracing/2026-12-12-test-host-crashes.md) · [SDK licensing review](ray-tracing/2026-12-13-rtx-sdk-licensing.md) · [Tool survey](ray-tracing/2026-12-13-toolbox-survey.md) |
| VQ-RT · Official engine | [F2 Query fixture](ray-tracing/VQ-RT-F2/README.md) · [F6 Registry and cost](ray-tracing/VQ-RT-F6/README.md) · [S1 Composite](ray-tracing/VQ-RT-S1/README.md) · [S3 Player path](ray-tracing/VQ-RT-S3/README.md) |
| VQ-RT · Patched engine | [E1 Baseline](ray-tracing/VQ-RT-E1/README.md) · [E3 Sun](ray-tracing/VQ-RT-E3/README.md) · [E4 Scene ownership](ray-tracing/VQ-RT-E4/README.md) · [X1 Windows](ray-tracing/VQ-RT-X1/README.md) · [P1 NVIDIA fork](ray-tracing/VQ-RT-P1/README.md) |
| VQ-RT · Scene coverage | [S5 Static objects](ray-tracing/VQ-RT-S5/README.md) · [M1 Vegetation](ray-tracing/VQ-RT-M1/README.md) · [N1 Lamps and LEDs](ray-tracing/VQ-RT-N1/README.md) · [O1 Ambient](ray-tracing/VQ-RT-O1/README.md) · [R0 Specular](ray-tracing/VQ-RT-R0/README.md) |
| VQ-RT · Full mode | [S7 Fleet and profiles](ray-tracing/VQ-RT-S7/README.md) · [S8 Day cycle](ray-tracing/VQ-RT-S8/README.md) · [S9 Near the pilot](ray-tracing/VQ-RT-S9/README.md) |
| VQ-RTL · Baselines and cost | [00 Visual review](ray-tracing/VQ-RTL-00/README.md) · [01 Source audit](ray-tracing/VQ-RTL-01/README.md) · [V1d Pilot passes](ray-tracing/VQ-RTL-V1d/README.md) · [V1e Geometry controls](ray-tracing/VQ-RTL-V1e/README.md) · [V2 GPU, live CPU and Home](ray-tracing/VQ-RTL-V2/README.md) · [D7 Maximum](ray-tracing/VQ-RTL-D7/README.md) |
| VQ-RTL · Native work | [E1 Controller profiles](ray-tracing/VQ-RTL-E1/README.md) · [E2a Prediction](ray-tracing/VQ-RTL-E2a/README.md) · [E2b Handoff](ray-tracing/VQ-RTL-E2b/README.md) · [H0 Surface lookup](ray-tracing/VQ-RTL-H0/README.md) · [H1 Material identity](ray-tracing/VQ-RTL-H1/README.md) · [H2a Publication and normals](ray-tracing/VQ-RTL-H2a/README.md) |
| VQ-RTL · Materials | [H3 Textures and native replay](ray-tracing/VQ-RTL-H3/README.md) · [H4b Terrain](ray-tracing/VQ-RTL-H4b/README.md) · [H5 Cutouts](ray-tracing/VQ-RTL-H5/README.md) · [M1 Film and tone curves](ray-tracing/VQ-RTL-M1/README.md) · [M2 Low sun](ray-tracing/VQ-RTL-M2/README.md) · [M3 Water](ray-tracing/VQ-RTL-M3/README.md) |
| VQ-RTL · Light and reflections | [A4 Sky](ray-tracing/VQ-RTL-A4/README.md) · [L1 Reflected shadow](ray-tracing/VQ-RTL-L1/README.md) · [L2 Diffuse](ray-tracing/VQ-RTL-L2/README.md) · [L3a Hit classes](ray-tracing/VQ-RTL-L3a/README.md) · [L3b Gloss](ray-tracing/VQ-RTL-L3b/README.md) · [L4 Lake](ray-tracing/VQ-RTL-L4/README.md) |
| VQ-RTL · Indirect light | [L5a Irradiance and Stik replay](ray-tracing/VQ-RTL-L5a/README.md) · [L6a Spatial and temporal tests](ray-tracing/VQ-RTL-L6a/README.md) · [L7 Second bounce](ray-tracing/VQ-RTL-L7/README.md) · [P2 Offline reference](ray-tracing/VQ-RTL-P2/README.md) |
| VQ-RTL · Shadows and night | [S1 Disc](ray-tracing/VQ-RTL-S1/README.md) · [S2 Contact](ray-tracing/VQ-RTL-S2/README.md) · [S3 Daylight column](ray-tracing/VQ-RTL-S3/README.md) · [S4 Shafts](ray-tracing/VQ-RTL-S4/README.md) · [N1 Lamps](ray-tracing/VQ-RTL-N1/README.md) · [N2 Clusters](ray-tracing/VQ-RTL-N2/README.md) · [N3 LED strips](ray-tracing/VQ-RTL-N3/README.md) |

### Time of day

The [lighting guide](../LIGHTING.md) describes selectable time and the [dynamic lighting plan](../plans/dynamic-lighting.md#time-of-day-steps) owns the open steps. Begin with [TOD-00 architecture and sources](time-of-day-investigations/TOD-00/README.md), then [TOD-09b lighting updates](time-of-day-investigations/TOD-09b/README.md) and [TOD-09c1 clock/checkpoint evidence](time-of-day-investigations/TOD-09c1/README.md). Primary field-world sources are in [2026-10-10 research](field-world/web-research-2026-10-10.md); the related world-flow and night kit are indexed below.

### Scenery and field life

The [firefly study](scenery-investigations/SC-FIREFLY-00/README.md) links timed observations, field placement checks, the C++ pulse model and the interactive dusk preview. The [SC-FIREFLY-RT record](scenery-investigations/SC-FIREFLY-RT/README.md) adds the native field-wide population near and far, its ray-traced lights and the RTX 3090 captures at blue hour and dark night.

The [rainbow study](scenery-investigations/SC-RAINBOW-00/README.md) connects storm and sprinkler photographs to the C++ spectral bake, depth tests and four interactive views.

The [night sky study](scenery-investigations/SC-SKY-NIGHT/README.md) links the field captures, 13 photographic references and the C++ exposure, projection and pulse checks.

The [rare crossing study](scenery-investigations/SC-FLYBY-00/README.md) checks the aircraft outline, the available traffic window and the delayed pressure arrival.

The [toy parachute study](toy-parachute-2026-12-12.md) holds the descent estimates and the pod's place on each airplane, and the [design studies](toy-parachute-studies-2026-12-12.md) compare drop rhythm, canopies and lights. Current work follows the [plan](../plans/toy-parachute-drop.md).

The [combined ambient audit](scenery-investigations/SC-SKY-REVIEW/README.md) tracks the current native boundary, clock, draw grants, evidence and open device checks.

The [joint native sky review](scenery-investigations/SC-SKY-00/README.md) records the recheck against the updated wind provider, presentation deadlines and subpixel tests.

The [distant airliner study](scenery-investigations/SC-JET-00/README.md) tests far clipping, pass timing and contrail drift.

The [ambient balloon study](scenery-investigations/SC-BAL-00/README.md) tests wind-driven routes and handoff timing.

The [scenery guide](../SCENERY-PLAN.md) records current default-on behavior and open acceptance. Research starts with [prop sources](scenery-investigations/01-prop-asset-sources.md), [flora and ambience](scenery-investigations/02-flora-and-ambience.md), [field-layout references](scenery-investigations/03-rc-field-layout-references.md) and [Godot techniques](scenery-investigations/04-godot-techniques-and-prior-art.md); the proposed [birds plan](../plans/birds-sky-life.md) rests on the [birds web survey](scenery-investigations/06-birds-sky-life-survey.md) and the [SC-BIRD-00 resource audit](scenery-investigations/SC-BIRD-00/README.md) (models, silhouettes, sounds, tracks), and the [field people implementation and open gates](../SCENERY-PLAN.md#field-people) on the [field people survey](scenery-investigations/07-field-people-survey.md). Implementation evidence: [SC-01](scenery-implementation/SC-01/README.md), [SC-02a](scenery-implementation/SC-02a/README.md), [SC-03](scenery-implementation/SC-03/README.md), [SC-25](scenery-implementation/SC-25/README.md) and the bird slices [SC-BIRD-01…05](scenery-implementation/SC-BIRD-01-05/README.md) and [SC-BIRD-08](scenery-implementation/SC-BIRD-08/README.md).

### Field world (time of day and night)

The [field-world guide](../FIELD-WORLD-PLAN.md) owns composition and night acceptance. Key evidence: [FW-02 parity](field-world/FW-02/README.md), [FW-20 ephemeris](field-world/FW-20/README.md), [FW-23 night rendering](field-world/FW-23/README.md), [FW-24 stars](field-world/FW-24/README.md), [FW-35 aircraft/field lights](field-world/FW-35/README.md), and the [world tools](../../tools/world/README.md).

[FW-MOON-00 moon audit and sources](field-world/FW-MOON-00/README.md), 2026-10-19, audits the current moon, measures the ephemeris against the NASA SVS 2026 hourly table, surveys where the pilot can see the moon, and registers texture, photometry, earthshine, orientation, extinction, halo, night-vision and eclipse sources ([manifest](field-world/FW-MOON-00/sources.json); local copies in the ignored `references/moon/`). The [moon plan](../plans/moon.md) owns the proposed FW-MOON-01…14.

[FW-76 sky/cloud planning research](field-world/FW-76/README.md) compares free Godot cloud resources, renderer constraints, tutorials, first-hand Reddit reports and primary storm/wind references, including night lightning, reusable bolt VFX and CC0 thunder recordings. The [implementation plan](../plans/sky-clouds-weather.md) owns proposed FW-76–90, with electrical-storm delivery in FW-84a–e; this source review is not an addon, performance or physical-validation result.

[FW-78/82 implementation evidence](field-world/FW-78/README.md) records the sky editor, preferences, deterministic transport and checkpoint contracts. [FW-79](field-world/FW-79/README.md) retains the initial native nine-profile and night-storm gallery; [FW-83](field-world/FW-83/README.md) records the subsequent world-anchored distant cloud bank, rain curtain, CC0 texture intake and day/dusk/moonlit views. [FW-84](field-world/FW-84/README.md) records the electrical event/mesh/audio slice and free-resource provenance. Spatial storms/tornadoes and final flight/performance/export qualification remain open.

### Immersive audio

The [audio guide](../AUDIO-PLAN.md) owns the current soundscape. Read [AUD-01 sources and licenses](audio/AUD-01/sources.md), [AUD-02 asset record](audio/AUD-02/assets.md), [AUD-03 integration](audio/AUD-03/README.md), [AUD-04 acceptance](audio/AUD-04/README.md), [AUD-05 export qualification](audio/AUD-05/README.md), and the [AUD-06/07 bench and first fixes](audio/AUD-06/README.md) for historical implementation evidence. The [audio qualification task](../plans/audio-realism.md) owns remaining engine/mix work. The earlier [G3b engine-audio research](audio/G3b/README.md) is a separate responsive-engine path. [AUD-14](audio/AUD-14/README.md) records the downloaded CC0 wind/fabric sources, editing pipeline and windsock-audio verification. [AUD-11](audio/AUD-11/README.md) and [AUD-12](audio/AUD-12/README.md) retain propagation and mix measurements. [AUD-15](audio/AUD-15/validation.md) owns recorded powertrain/contact checks; [AUD-16](../servo-retract-audio-implementation.md) owns mechanical cues; [AUD-17](../../research/audio/AUD-17/README.md) owns field-library import, auditions and integration evidence.

### Smoke

The [October 2026 renderer choices](smoke-renderer-choices-2026-10-20.md) keep the alternatives compared before the current design.

The [smoke guide](../SMOKE.md) owns current behavior; the [remaining plan](../SMOKE-PLAN.md) owns qualification and proposed customization. The [SM-00…09 evidence](smoke-investigations/SM-00-09/README.md) separates the original GPU campaign from current headless rechecks. Research entry points are [exhaust smoke](rc-exhaust-smoke.md), [smoke investigations](smoke-investigations/README.md), and the [Godot emission probe](smoke-investigations/godot-evidence/README.md).

### Wind and atmosphere

The [technical reference](../WIND-ATMOSPHERE-REFERENCE.md) owns implemented environmental physics, source-grounded findings and the consolidated [historical evidence index](../WIND-ATMOSPHERE-REFERENCE.md#historical-evidence), including the acquired wind/thermal/terrain source collection. The [airfield wind plan](../plans/rc-airfield-wind.md#open-work) owns remaining work. Earlier dedicated narratives were consolidated; their data, source overlays, recordings and provenance remain at their original paths.

### Helicopter and shared rotor foundations

[HELI-01](helicopter/HELI-01/README.md) records the aircraft and source survey. [HELI-03a/04](helicopter/HELI-04/README.md) supplies the steady inflow reference and published crossflow seams; [HELI-04-R1](helicopter/HELI-04-R1/README.md) qualifies dimensional transient flow with prescribed events. [HELI-05/05a](helicopter/HELI-05/README.md) verifies main-rotor loads/flapping and the fixed-body joint stage; [HELI-06a](helicopter/HELI-06/README.md) verifies the standalone linearized tail. [HELI-13](helicopter/HELI-13/README.md) verifies the pure swash kernel. [HELI-25a](helicopter/HELI-25/README.md) audits and exports the supplied HX-700 Blender visual. The [helicopter plan](../HELICOPTER.md#verification-and-work-register) owns remaining aircraft, session and acceptance work.

[HELI-06b/c](helicopter/HELI-06b/README.md) records the passive airframe extension, source-sign audit, joint aerodynamic stand and unresolved cost gate. [HELI-07/08](helicopter/HELI-07/README.md) audits drivetrain/rotor-momentum ownership and remaining finite-startup/freewheel requirements.

[HELI-06d](helicopter/HELI-06d/README.md) compares the projected flap response, finite wake and tail hub velocity on X-Cell and HX-700, with X-Cell session checks.

[HELI-09](helicopter/HELI-09/README.md) records the immutable prepared aerodynamic stage, parity and invalid-input tests, and paired compact-hover timing.

[HELI-20](helicopter/HELI-20/README.md) records the implemented flat-pad trainer, passive static skid support, low-RPM/stop lifecycle, 30 repeated ground flights, checkpoint/phase replay, separate laboratory FBL profile and remaining performance/physical gates.

[HELI-30-NIGHT](helicopter/HELI-30-NIGHT/README.md) records the dedicated RC helicopter night kit, blade-side orientation cues, ground lamp, automatic/manual modes, native captures and presentation verification.

### Drone racing (shared-foundation review)

[DR-01](drone-racing/DR-01/README.md) retains the original quadrotor, data, controller, racing and presentation survey. The [2026-10-21 refresh](drone-racing/DR-01/refresh-2026-10-21.md) corrects stale integration assumptions, audits five-inch geometry and downloadable assets, and separates software evidence from hardware validation. [DR-04a](drone-racing/DR-04a/README.md) records the implemented laboratory plant; its 15 checks were rerun during the refresh. The [5-inch FPV integration plan](../plans/drone-racing.md) owns remaining session/controller, free-flight, racing and fidelity gates; none is a playable drone route yet.

### Cross-aircraft

The [16 December fixed-wing audit](fixed-wing-unification/2026-12-16-fleet-audit.md) records the original mechanism matrix, loader exclusions and fleet estimates (FWU-00). FWU-03 added [lateral comparisons](fixed-wing-unification/2026-12-16-fleet-audit.md#measured-lateral-consistency) and a [rate-derivative study](fixed-wing-unification/FWU-03-rate-derivatives.md). Follow the [unification plan](../plans/fixed-wing-physics-unification.md#per-aircraft-route) for later evidence by aircraft and the [native checks](../plans/fixed-wing-physics-unification.md#phase-g--native-first) for platform coverage.

[Aircraft reference index](aircraft-reference-index.md) maps the owner-supplied local references by aircraft identity; the source files themselves are local only. [RC-class aerodynamic data sources](flight-dynamics/rc-aero-data-sources.md) registers flight-identified and wind-tunnel data of other RC airframes (Ultra Stick 25e/120 incl. NASA FASER, ShowTime 50, scale Cessna) with URLs and hashes.

[RC flight-dynamics validation library, 2026-10-18](flight-dynamics/rc-validation-library-2026-10-18/README.md) expands the scientific source collection with Stik-family studies, other RC airplanes, jets, helicopters, sailplanes, flying-wing research, real flight logs, low-Reynolds polars and propeller/slipstream experiments. Downloaded originals remain local-only under ignored `references/`; topic manifests and the searchable catalogue retain provenance and comparison limits.

The [2026-10-19 further aircraft and flight recordings](flight-dynamics/rc-validation-library-2026-10-18/more-flight-models/README.md) add Mini Talon, Sky Surfer/Skysurfer, RC Cessna 182, Cyclone tailsitter, experimental-aircraft studies and selected multirotor numeric records, distinguishing processed measurements, published plots and inaccessible originals.

## Earlier source and model snapshots

These reports preserve the source interpretation, geometry revisions and experimental baselines behind the topic entry points above. Their dates and model revisions define their scope; current guides own operating instructions and acceptance. Companion folders retain the corresponding evidence.

| Collection | Reports and evidence |
| --- | --- |
| Stik identity and supplied references | [Variant/source distinctions](ugly-stik-sources.md), [local audit](ugly-stik-local-audit.md), [supplied package](ugly-stik-new-files.md), [CAD inspection](ugly-stik-new-files-cad.md), [visual inspection](ugly-stik-new-files-visual.md), [owner photo brief](ugly-stik-visual-photo-brief.md) |
| Stik model v1/v2 | [v1](ugly-stik-model-v1.md), [calibration](ugly-stik-model-v1-calibration.md), [rig](ugly-stik-model-v1-rig.md), [visuals](ugly-stik-model-v1-visual.md), [v2](ugly-stik-model-v2.md), [v2 review](ugly-stik-model-review-v2.md) |
| Stik model v3/v4 and finish | [v3](ugly-stik-model-v3.md), [installation](ugly-stik-model-v3-installation.md), [metrology](ugly-stik-model-v3-metrology.md), [readability](ugly-stik-model-v3-readability.md), [v4 controls](ugly-stik-model-v4-controls.md), [v4 equipment](ugly-stik-model-v4-equipment.md); [engine-v5 evidence](ugly-stik-engine-v5-evidence/), [finish-v6 evidence](ugly-stik-finish-v6-evidence/) |
| Stik handling history | [2026-10-05 rudder diagnosis](ugly-stik-rudder-audit.md), [probe/sweep/results](rudder-audit/), [revalidation evidence](ugly-stik-revalidation-2026-10-05/); later handling work is indexed under [flight model and simulation](#flight-model-and-simulation) |
| Extra source and visual studies | [Source inspection](extra-300-resources.md), [photo investigation](extra-300-photo-investigation.md), [round 2](extra-300-round2.md), [model v1](extra-300-model-v1.md), [visual review](extra-300-visual-review-v1.md) |
| Avanti source interpretation | [Resources](avanti-s-resources.md), [user profile](avanti-s-user-profile.md), [turbine research](avanti-s-turbine-research.md), [control installation](avanti-s-controls-and-installation.md), [additional angles](avanti-s-additional-angle-sources.md), [new angles](avanti-s-new-angles.md) |
| Avanti geometry and physics groundwork | [AV-01 metrology](avanti-s-av01-metrology.md), [AV-02 preview](avanti-s-av02-preview.md), [geometry follow-up](avanti-s-geometry-followup.md), [contour refinement](avanti-s-contour-refinement.md), [v3 contours](avanti-s-contour-refinement-v3.md), [transparency comparison](avanti-s-transparency-comparison.md), [AV-05 requirements](avanti-s-av05-physics-requirements.md), [turbine dynamics](avanti-s-av05-turbine-dynamics.md), [AV-06 aerodynamic sources](avanti-s-av06-aero-references.md), [airframe data](avanti-s-av06-airframe-data.md) |
| P-51 silhouette | [First silhouette review](p51-silhouette-review-v1.md); subsequent visual/physics work is indexed under [P-51D](#p-51d) |
| Early ground-contact laws | [E1 landing-gear contact](landing-gear-contact-e1.md), [E2 friction](ground-friction-e2.md), [E3a surfaces](ground-surfaces-e3a.md); current integration is indexed under [ground physics](#ground-physics) |

## Naming

| Pattern | Use | Example |
| --- | --- | --- |
| `<track>-<topic>.md` | Topic report | `extra-300-integration-audit.md` |
| `<track>-model-v<N>[-<part>].md` | Model revision | `ugly-stik-model-v3-wing.md` |
| `<track>-<topic>-YYYY-MM-DD.md` | Dated snapshot | `visual-quality-tools-2026-10-05.md` |
| `<track>-investigations/NN-<topic>.md` | Numbered research, indexed by its README | `landscape-investigations/04-trees-and-impostors.md` |
| `<area>-implementation/<STEP-ID>/` | Step evidence | `visual-quality-implementation/L6b/` |
| `research/<track>/<step-id>/` | Reproducible scripts and data | `research/extra-300/ex05/` |

## Adding research

1. Put reports in `docs/research/` and scripts/raw data in root `research/<track>/<step>/`. Record date, sources and licenses, method, result, limits and reproduction command when available.
2. Keep evidence beside the report or in its step folder. Link the report from the owning guide and this index; merge reusable lessons into [LEARNINGS.md](../LEARNINGS.md#keeping-this-useful).
3. Do not link local-only `references/` or ignored `app/captures/` as repository artifacts. Third-party assets need redistribution-compatible licenses and a `sources.json` with author, URL, license and hash.
