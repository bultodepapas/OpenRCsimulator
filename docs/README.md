# Documentation map

Start here and open the guide for your task. Follow its linked contract, source or evidence only when that context is needed. The [project roadmap](../ROADMAP.md) owns cross-project priorities and gates; the [track registry](TRACKS.md) identifies owners. The [task-specification index](plans/README.md) groups the contracts and design notes under `docs/plans/`. Dated research records qualify their recorded inputs.

## Start here

| I want to… | Start with |
| --- | --- |
| Download a build and fly | [Downloads](../README.md#download-and-fly) · [First launch, controls and troubleshooting](FIRST-LAUNCH.md) · [Release notes by tag](releases/) |
| Build, run or export the simulator | [Developer setup and commands](TOOLS.md) · [Contribution workflow](../CONTRIBUTING.md) |
| Check code, resource or brand rights | [Licensing scope](../LICENSING.md) · [Asset register](../ASSET-LICENSES.md) · [Contributor permission record](ASSET-PERMISSION.md) |
| Find a test, recorder, profiler or debugging procedure | [Tool index by task family](tools/README.md#route-by-task) · [Choose the scope of verification](tools/shared.md#verification-scope) |
| Change Home, menus or flight loading | [Product shell](MENU-PLAN.md) · [Home-to-flight loading](plans/home-to-flight-loading.md) |
| Trace a tick from controls to the displayed aircraft | [Engine architecture and data flow](STACK.md#boundaries-and-data-flow) |
| Investigate handling with repeatable controls | [Record, replay and compare flights](FLIGHT-LOGGING.md) · [Fly a test card](../research/flight-test/README.md) |
| Change an aircraft, landscape or flight feature | [Aircraft and flight features](#aircraft-and-flight-features) · [Graphics and landscapes](#graphics-and-landscapes) |
| Find the owner of a file, subsystem or step ID | [Track ownership](TRACKS.md) |
| Find a detailed task contract or supporting design note | [Specifications by subject](plans/README.md); airframe-specific guides also appear in the track registry |
| Explore longer-term product ideas | [Product vision and conditional proposals](MOONSHOT.md) |
| Find out why a design was chosen or what a result proves | [Decisions](DECISIONS.md) · [Reusable lessons](LEARNINGS.md) · [Research and verification records](research/README.md) |

## Engine and physics

| Subject | Guide |
| --- | --- |
| Upgrade Godot or assess an engine-dependent feature | [Engine pin, adoption evidence and remaining qualification](plans/godot-4.8-upgrade.md) |
| Fixed clock, numerical state, model boundaries and native backend selection | [Architecture](STACK.md) · [Native backend coverage and verification](../research/native-kernel/README.md) |
| Change behavior shared by aircraft, ground vehicles or desktop targets | [Consolidated work order and links to the detailed contracts](plans/one-engine.md#consolidated-work-order) |
| Check which physics mechanisms each airplane uses | [Fixed-wing unification plan](plans/fixed-wing-physics-unification.md) · [Adoptions and open checks by aircraft](plans/fixed-wing-physics-unification.md#per-aircraft-route) · [Fleet ledger](../research/fixed-wing-unification/README.md) |
| Companion admission, lifecycle and tick ownership | [Companion architecture](COMPANION-ARCHITECTURE.md) |
| Aircraft laws, inputs, units and model identity | [Aircraft contract](AIRCRAFT_CONTRACT.md) · [Numerical change checks](tools/physics.md#numerical-change-checks) |
| Servo hardware, loaded response and receiver power | [Catalog/installation prerequisites](plans/savox-servos.md) · [Current actuator boundary and proposed loaded model](plans/servo-dynamics.md) |
| Wind, atmosphere and contact | [Wind and atmosphere reference](WIND-ATMOSPHERE-REFERENCE.md) · [Ground contact work and evidence](plans/advanced-ground-flight-physics.md) |
| Propulsion, batteries and mass | [Shaft coupling](PROPULSION-CORE-PLAN.md) · [Electric installation](ELECTRIC-PROPULSION-PLAN.md) · [Battery pack behavior](plans/battery-realism.md) · [Glow engines](GLOW-ENGINES.md) · [Turbines](plans/turbine-realism.md) · [Fuel system](FUEL-SYSTEM.md) |
| Physical measurements | [Field measurement reducers](TOOLS.md#aircraft-measurement-reducers) · [Turbine measurement and qualification](turbines/qualification.md) · [Validation dashboard](../research/validation/dashboard.md) |

## Performance and delivery

| Task | Guide |
| --- | --- |
| Measure a slow frame or stutter | [Graphics tools](tools/graphics.md) · [Session capture and diagnostics](../tools/debug/README.md) · [Full-session benchmark](../tools/godtest/README.md) |
| Compare native and reference physics | [Backend policy](STACK.md#native-backend-policy) · [Native qualification work](plans/native-kernel-roadmap.md) |
| Qualify a graphics change on hardware | [Display targets](../AGENTS.md#display-resolution-priorities) · [1080p priorities and measurements](plans/graphics-performance-1080p.md) · [Intel integrated GPU investigation](plans/low-end-gpu-performance.md) · [Apple Silicon qualification](plans/apple-silicon-performance.md) |
| Schedule tests, builds or benchmarks | [Host selection and SSH](tools/test-hosts.md) · [Parallel work and turns](tools/test-hosts.md#parallel-work-and-turns) · [Test queue](../tools/testqueue/README.md) |
| Package and qualify a release | [Release commands](TOOLS.md#release-sequence) · [Desktop qualification](DESKTOP-DELIVERY-PLAN.md) · [Linux packaging](plans/linux-support-distribution.md) |
| Change CI selection or release promotion | [Current CI contract and remaining efficiency work](plans/release-ci-efficiency.md) |
| Change update notices or investigate automatic installation | [Current discovery, proposed updater and recovery gates](plans/github-updates.md) |

## Graphics and landscapes

| Subject | Guide |
| --- | --- |
| Renderer, quality presets and hardware selection | [Visual quality](VISUAL-QUALITY-PLAN.md) · [Automatic settings](plans/automatic-graphics.md) · [Graphics debugging](tools/debugging-graphics.md) |
| Upscaling and frame pacing | [Dynamic resolution](plans/dynamic-resolution.md) · [AMD FSR](plans/amd-fsr-completion.md) · [Apple MetalFX](plans/apple-metalfx.md) |
| Proposed player-guided graphics tuning | [In-game benchmark design and dependencies](plans/in-game-graphics-benchmark.md); distinct from passive calibration in Automatic settings and the developer GOD TEST tour |
| Add a landscape or import a Phoenix flying site | [Landscape registration and validation](LANDSCAPES.md) · [Phoenix scenery player guide](PHOENIX-SCENERY.md) |
| **Dynamic lighting** (start here for any light, sky or exposure change) | [How it works today](LIGHTING.md) · [Development plan](plans/dynamic-lighting.md) · [Local lights](plans/local-lights.md) · [Every hour and sky](research/dynamic-lighting/review-2026-12-23.md) · [Audit and sources](research/dynamic-lighting/audit-2026-12-22.md) · [All evidence](research/README.md#dynamic-lighting) |
| Terrain and scenery | [Landscape integration](LANDSCAPE-PLAN.md) · [Scenery](SCENERY-PLAN.md) · [Field world](FIELD-WORLD-PLAN.md) |
| Sun, Moon and night appearance | [Solar disc, glare and acceptance](plans/sun.md) · [Moon routes, rendering and open gates](plans/moon.md) |
| Sky, clouds and visual storms | [Player controls](FIELD-WORLD-PLAN.md#sky-and-cloud-controls) · [Transport, storm contracts and qualification](plans/sky-clouds-weather.md) · [Physical weather](WIND-ATMOSPHERE-REFERENCE.md) |
| Vegetation and wildlife | [Trees, forests and collision boundaries](plans/tree-forest-quality.md) · [Grass layers and qualification](plans/grass-quality.md) · [Bird behavior and proposals](plans/birds-sky-life.md) |
| Direct, contact and cloud shadows | [Simulator settings and qualification](plans/shadows.md) · [Standalone C++ plan and progress](plans/native-shadows/README.md) · [Build and test the lab](../native/README.md#build-and-run) · [Shadow policy decisions](decisions/graphics-policy.md#one-owner-and-one-strength-for-direct-shadows) |
| Optional ray tracing | [Current behavior, next task and phase exits](plans/optional-ray-tracing.md) · [Evidence by step](research/README.md#ray-tracing) |
| Aircraft lighting | [Lighting controls and authoring contract](AIRCRAFT-LIGHTING.md) · [Night-lighting qualification and remaining work](plans/night-flight-lighting.md) |
| Aircraft smoke | [Current behavior and outlet authoring](SMOKE.md) · [Qualification and remaining SM work](SMOKE-PLAN.md) · [Renderer research and design choices](research/smoke-renderer-choices-2026-10-20.md) |
| Rain, impact blood and camera grime | [Lens controls, activity inputs and qualification](plans/lens-screen-effects.md) |
| Camera views, FPV mounts and instruments | [Camera controls and ownership](plans/camera-views.md) · [Universal FPV implementation and remaining work](plans/universal-fpv.md) · [Flight overlays](plans/flight-overlays.md) |
| Experimental virtual reality | [Pilot-station VR plan](plans/virtual-reality.md) · [Platforms, code reviews and headset-free testing](research/virtual-reality/README.md) |

## Aircraft and flight features

| Task | Guide |
| --- | --- |
| Identify an aircraft and its authoring owner | [Aircraft overview](../README.md#aircraft) · [Airframe guides and source owners](TRACKS.md#aircraft-and-other-vehicles) |
| Build, change or finish any vehicle | [openrc-vehicles skill](../.agents/skills/openrc-vehicles/SKILL.md) · [Fleet audit and comparison tables](research/vehicle-fleet-2026-12-30/README.md) |
| Author a physical aircraft configuration | [Aircraft contract](AIRCRAFT_CONTRACT.md#add-an-aircraft-using-supported-laws) |
| Bind and package an aircraft model | [Model packages](aircraft/model-packages.md) · [Blender delivery](aircraft/BLENDER-AIRCRAFT-DELIVERY.md) |
| Agree a partner model's distribution scope | [Public simplified-source and optional-pack routes](AIRCRAFT-LICENSING.md#partner-delivery-routes) · [Permission and release record](AIRCRAFT-LICENSING.md#permission-request-and-release-record) |
| Repaint a model | [Skins tutorial](AIRCRAFT-SKINS.md) · [Stock finishes and quality tiers](plans/vehicle-skin-quality.md) · [Asset licensing](AIRCRAFT-LICENSING.md) |
| Change or qualify contact, crashes and repair estimates | [Current behavior and owners](CRASH-DAMAGE-PLAN.md) · [Contact/presentation work and gates](plans/crash-realism.md) · [Assessment, recovery and economic qualification](plans/crash-damage-economics.md) |
| Author damage and repair costs | [Damage and cost dossiers](aircraft/damage-cost-dossiers.md) |
| Edit an aircraft or import a source model | [Workshop](AIRCRAFT-WORKSHOP.md) · [Creator](plans/aircraft-creator.md) · [ClearView player guide](../site/clearview-import-en.md) · [Phoenix aircraft](plans/phoenix-aircraft-import.md) |
| Drop toy parachutes, or give an airplane a pod | [Toy parachutes](TOY-PARACHUTES.md) |
| Design or qualify Flight Simulator import | [Proposed architecture and AC-FS work](plans/flight-simulator-aircraft-import.md) · [Automatic wizard and editing](plans/flight-simulator-import-wizard.md) · [Milestones, budgets and independent proof](plans/flight-simulator-import-milestones.md) |
| Set up a radio or check stick response | [Radio setup](FIRST-LAUNCH.md#radio-setup) · [Controller diagnostics](TOOLS.md#radio-diagnostics) |
| Change or qualify controller support | [Shared input and recovery contract](plans/controller-support.md) · [EdgeTX layout, rate ownership and remaining checks](plans/edgetx-airplane-controls.md) · [JETI identity, maintained switches and device evidence](plans/jeti-support.md) |
| Configure or extend emergency practice | [Failure behavior, eligibility and remaining mechanisms](plans/failure-mode.md) · [Natural Random scenarios](plans/natural-random-flight.md) |
| Fly companions or review statistics | [Companions](AI-FLIGHT-COMPANIONS.md) · [Flight statistics](FLIGHT-STATISTICS.md) |
| Change aircraft or field sounds | [Flight audio](AUDIO-PLAN.md) · [Engine/mix qualification](plans/audio-realism.md) · [Field ambience](plans/field-ambience.md) · [Mechanism recording provenance](audio-asset-sources.md) |
| Work on another vehicle family | [Floatplane](plans/floatplane.md) · [Gliders](plans/glider-soaring.md) · [RC boats](plans/rc-speedboat.md) · [Tracked Névé 360](plans/rc-tracked-groomer.md) · [Helicopter guide](HELICOPTER.md) and [plan](plans/helicopter.md) · [FPV racing](plans/drone-racing.md) · [Truck integration and qualification](plans/rc-monster-truck.md) · [Truck garage and driving](../research/rc-monster-truck/README.md#drive-and-experiment) · [RC airship](plans/rc-airship.md) |

## Records and project services

| Need | Home |
| --- | --- |
| Find a study, script, data file or provenance record | [Studies and verification](research/README.md) · [Research scripts and datasets](../research/README.md) · [Source deliveries](../assets/source-deliveries/README.md) · [Documentation media credits](media/README.md) |
| Review telemetry implementation, rationale or remaining qualification | [Current status and gates](plans/telemetry.md) · [Decisions and trade-offs](decisions/telemetry.md) |
| Review telemetry consent or data collection | [Consent, disclosure and controls](plans/telemetry/consent.md) · [Data contract](plans/telemetry/data-contract.md) |
| Operate a project service or prepare a trailer | [Telemetry receiver](../services/telemetry/README.md) · [Private dashboard and archive](../tools/telemetry/README.md) · [Project website](../site/README.md) · [Website analytics](plans/website-analytics.md) · [Trailer production](../tools/trailer/README.md) |
| Find proposed features, recovered tests or archived branch code | [Designs and first checks](plans/README.md#proposed-features) · [Branch integration and recovery](research/branch-integration-2026-12-27.md) · [Roadmap](../ROADMAP.md#unresolved-proposals) |
| Review outside audit reports | [Pending findings](../external%20Audits/CONSOLIDATED-AUDITS.md) · [Completed work](../external%20Audits/COMPLETED-AUDIT-WORK.md). Reproduce a finding on current source before acting on it. |

## Agent instruction files

Start with the [repository rules](../AGENTS.md) and the [skill for your task](../AGENTS.md#tools). See [subagents](SUBAGENTS.md) for delegation and [documentation maintenance](DOCUMENTATION.md) for writing guides, recording evidence, retiring plans and updating instructions.

## Tracks, plans and step IDs

- The [track registry](TRACKS.md) lists owners, interfaces and [step-ID prefixes](TRACKS.md#step-id-namespaces).
- The [plans index](plans/README.md) lists detailed specifications.
- The [roadmap](../ROADMAP.md) owns cross-project priority and gate status.
