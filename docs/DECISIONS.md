# Decisions

Scope: consequential architecture and product choices, their rationale and alternatives. Choose the subject needed for your task; each record keeps related decisions and supersession context together. Implementation and qualification status belong in [architecture](STACK.md), the linked subject guide and the [current roadmap](../ROADMAP.md).

| Subject | Decision record |
| --- | --- |
| Platform and qualification | [Platform and qualification](decisions/platform.md) |
| Simulation transactions and replay | [Simulation transactions and replay](decisions/simulation-transactions.md) |
| Native execution and qualification | [Native execution and qualification](decisions/native-execution.md) |
| Flight-model choices | [Flight-model choices](decisions/flight-models.md) |
| Ground contact and terrain | [Ground contact and terrain](decisions/ground-contact.md) |
| Airship model and authoring | [Airship model and authoring](decisions/airship.md) |
| Quad control and race contracts | [Quad control and race contracts](decisions/drone-racing.md) |
| Aircraft authoring and identity | [Aircraft authoring and identity](decisions/aircraft-authoring.md) |
| Aircraft import and Creator admission | [Aircraft import and Creator admission](decisions/aircraft-import.md) |
| Flight sessions and controls | [Flight sessions and controls](decisions/flight-sessions.md) |
| Damage and repair assessment | [Damage and repair assessment](decisions/damage.md) |
| Graphics selection and recovery | [Graphics selection and recovery](decisions/graphics-policy.md) |
| World presentation and accepted observations | [World presentation and accepted observations](decisions/presentation.md) |
| FPV camera, gimbal and OSD boundaries | [FPV presentation](decisions/fpv.md) |
| Runtime preparation and lifecycle | [Runtime preparation and lifecycle](decisions/runtime-lifecycle.md) |
| Debugging and shared-host admission | [Debugging and shared-host admission](decisions/debugging-and-admission.md) |
| Release and repository artifacts | [Release and repository artifacts](decisions/delivery.md) |
| Agent instructions and delegation | [Agent instructions and delegation](decisions/agent-workflows.md) |
| Product telemetry boundaries | [Product telemetry boundaries](decisions/telemetry.md) |
| Trailer production identity | [Trailer production identity](decisions/trailer.md) |

## Existing decision links

The headings below preserve incoming links. Each opens its authoritative subject record.

## Product and platform

### [Native desktop Godot, with an explicit engine pin](decisions/platform.md#native-desktop-godot-with-an-explicit-engine-pin)

### [Aircraft first; broader vehicles share the foundation](decisions/platform.md#aircraft-first-broader-vehicles-share-the-foundation)

### [Separate software preservation from product acceptance](decisions/platform.md#separate-software-preservation-from-product-acceptance)

## Simulation authority

### [One float64 kernel, vehicle-owned laws](decisions/simulation-transactions.md#one-float64-kernel-vehicle-owned-laws)

### [Native acceleration keeps the reference as its specification](decisions/native-execution.md#native-acceleration-keeps-the-reference-as-its-specification)

### [Preserve each event law's valid continuation](decisions/simulation-transactions.md#preserve-each-event-laws-valid-continuation)

### [Closed-loop control samples the accepted frame through an opt-in protocol](decisions/simulation-transactions.md#closed-loop-control-samples-the-accepted-frame-through-an-opt-in-protocol)

### [Publish session changes only after physical acceptance](decisions/simulation-transactions.md#publish-session-changes-only-after-physical-acceptance)

### [Replay binds complete state and execution identity](decisions/simulation-transactions.md#replay-binds-complete-state-and-execution-identity)

## Physical models

### [Extend aerodynamic regimes without hiding missing physics](decisions/flight-models.md#extend-aerodynamic-regimes-without-hiding-missing-physics)

### [Project helicopter flapping along the wind axis](decisions/flight-models.md#project-helicopter-flapping-along-the-wind-axis)

### [Give every airplane the same physical baseline](decisions/flight-models.md#give-every-airplane-the-same-physical-baseline)

### [Share mechanics while keeping propulsion sources distinct](decisions/flight-models.md#share-mechanics-while-keeping-propulsion-sources-distinct)

### [Keep finite resources and mass properties physically coherent](decisions/flight-models.md#keep-finite-resources-and-mass-properties-physically-coherent)

### [Version physical weather separately from visual atmosphere](decisions/flight-models.md#version-physical-weather-separately-from-visual-atmosphere)

### [Ground support follows authored geometry and actual surfaces](decisions/ground-contact.md#ground-support-follows-authored-geometry-and-actual-surfaces)

### [Helicopter terrain follows the accepted scene context](decisions/ground-contact.md#helicopter-terrain-follows-the-accepted-scene-context)

### [Helicopter skid support follows load through touchdown and release](decisions/ground-contact.md#helicopter-skid-support-follows-load-through-touchdown-and-release)

### [The RC circuit is terrain under aircraft, never decoration](decisions/ground-contact.md#the-rc-circuit-is-terrain-under-aircraft-never-decoration)

### [RC trucks share running gear and specialize the power source](decisions/ground-contact.md#rc-trucks-share-running-gear-and-specialize-the-power-source)

### [The Workshop admits the blimp as a second family through format dispatch](decisions/airship.md#the-workshop-admits-the-blimp-as-a-second-family-through-format-dispatch)

### [The RC blimp owns a coupled added-mass law with a declared afterbody loss](decisions/airship.md#the-rc-blimp-owns-a-coupled-added-mass-law-with-a-declared-afterbody-loss)

### [The first quad law is transparent, and its continuations are declared](decisions/drone-racing.md#the-first-quad-law-is-transparent-and-its-continuations-are-declared)

### [Advanced contact and structural failure remain gated foundations](decisions/ground-contact.md#advanced-contact-and-structural-failure-remain-gated-foundations)

## Authoring and identity

### [Strict aircraft data and reusable capability admission](decisions/aircraft-authoring.md#strict-aircraft-data-and-reusable-capability-admission)

### [Stock selection does not redefine technical aircraft identity](decisions/aircraft-authoring.md#stock-selection-does-not-redefine-technical-aircraft-identity)

### [Home lists every vehicle; the aircraft catalog stays aircraft-only](decisions/aircraft-authoring.md#home-lists-every-vehicle-the-aircraft-catalog-stays-aircraft-only)

### [Declarative imported models retain authored identity](decisions/aircraft-authoring.md#declarative-imported-models-retain-authored-identity)

### [One Workshop pipeline; separate physical and appearance builds](decisions/aircraft-authoring.md#one-workshop-pipeline-separate-physical-and-appearance-builds)

### [Aircraft Creator imports a model but never its physics](decisions/aircraft-import.md#aircraft-creator-imports-a-model-but-never-its-physics)

### [Flight Simulator import performs conversion inside the application](decisions/aircraft-import.md#flight-simulator-import-performs-conversion-inside-the-application)

### [Reuse source assets without erasing their terms](decisions/aircraft-authoring.md#reuse-source-assets-without-erasing-their-terms)

## Flight sessions and observation

### [Launch from a supported physical initial condition](decisions/flight-sessions.md#launch-from-a-supported-physical-initial-condition)

### [Distinguish device ownership, input shaping and aircraft mechanics](decisions/flight-sessions.md#distinguish-device-ownership-input-shaping-and-aircraft-mechanics)

### [Rigging offsets and loaded servos are different models](decisions/flight-sessions.md#rigging-offsets-and-loaded-servos-are-different-models)

### [Something the airplane carries is an input, not part of its mass](decisions/flight-sessions.md#something-the-airplane-carries-is-an-input-not-part-of-its-mass)

### [Resolve random scenarios and failures before advancing physics](decisions/flight-sessions.md#resolve-random-scenarios-and-failures-before-advancing-physics)

### [Race state commits with the physics tick](decisions/drone-racing.md#race-state-commits-with-the-physics-tick)

### [Race gates are drawn as their collision panels](decisions/drone-racing.md#race-gates-are-drawn-as-their-collision-panels)

### [Race records are local, per course identity, with geometry-derived medals](decisions/drone-racing.md#race-records-are-local-per-course-identity-with-geometry-derived-medals)

### [FPV audit repairs fix the quad's control, energy, scoring and result contracts](decisions/drone-racing.md#fpv-audit-repairs-fix-the-quads-control-energy-scoring-and-result-contracts)

### [Quad crashes are graded and controllers arrive preconfigured](decisions/drone-racing.md#quad-crashes-are-graded-and-controllers-arrive-preconfigured)

### [Reuse flight logs for factual analysis](decisions/flight-sessions.md#reuse-flight-logs-for-factual-analysis)

### [Companions need their own admission, scheduling and replay proof](decisions/flight-sessions.md#companions-need-their-own-admission-scheduling-and-replay-proof)

### [Separate damage evidence, repair assessment and prices](decisions/damage.md#separate-damage-evidence-repair-assessment-and-prices)

## Presentation

### [Graphics calibration is evidence; Restore is a transaction](decisions/graphics-policy.md#graphics-calibration-is-evidence-restore-is-a-transaction)

### [Compatibility baseline and a Windows NVIDIA package](decisions/graphics-policy.md#compatibility-baseline-and-a-windows-nvidia-package)

### [Compatibility is a frozen legacy renderer](decisions/graphics-policy.md#compatibility-is-a-frozen-legacy-renderer)

### [Apple features follow verified engine boundaries](decisions/graphics-policy.md#apple-features-follow-verified-engine-boundaries)

### [Scene detail and birds](decisions/presentation.md#scene-detail-and-birds)

### [Share landscape identity and reuse static scenery](decisions/presentation.md#share-landscape-identity-and-reuse-static-scenery)

### [One read-only camera rig, with a ground-pilot reference](decisions/presentation.md#one-read-only-camera-rig-with-a-ground-pilot-reference)

### [Universal FPV separates camera pose, vehicle telemetry and OSD style](decisions/fpv.md#universal-fpv-separates-camera-pose-vehicle-telemetry-and-osd-style)

### [Effects consume accepted observations and per-instance state](decisions/presentation.md#effects-consume-accepted-observations-and-per-instance-state)

### [Flight overlays read accepted state](decisions/presentation.md#flight-overlays-read-accepted-state)

### [Audio follows the installed source, with explicit fallbacks](decisions/presentation.md#audio-follows-the-installed-source-with-explicit-fallbacks)

## Runtime and delivery

### [Accepted transition identity owns companion restart](decisions/runtime-lifecycle.md#accepted-transition-identity-owns-companion-restart)

### [Native controls own interaction; styling follows a shared shell](decisions/runtime-lifecycle.md#native-controls-own-interaction-styling-follows-a-shared-shell)

### [Preserve exact weather values across settings saves](decisions/runtime-lifecycle.md#preserve-exact-weather-values-across-settings-saves)

### [Prepare selected work privately and drain cancellation](decisions/runtime-lifecycle.md#prepare-selected-work-privately-and-drain-cancellation)

### [Loading bars count completed stages; motion only shows activity](decisions/runtime-lifecycle.md#loading-bars-count-completed-stages-motion-only-shows-activity)

### [Use the debug bridge and engine diagnostics for agent work](decisions/debugging-and-admission.md#use-the-debug-bridge-and-engine-diagnostics-for-agent-work)

### [Preserve stutter evidence before extending attribution](decisions/debugging-and-admission.md#preserve-stutter-evidence-before-extending-attribution)

### [Qualify exported artifacts separately from their source tree](decisions/delivery.md#qualify-exported-artifacts-separately-from-their-source-tree)

### [Preserve Git history and limit future artifact growth](decisions/delivery.md#preserve-git-history-and-limit-future-artifact-growth)

### [Keep landscape fabric in the presentation layer](decisions/presentation.md#keep-landscape-fabric-in-the-presentation-layer)

### [Keep host admission outside worktrees and retain uncertain claims](decisions/debugging-and-admission.md#keep-host-admission-outside-worktrees-and-retain-uncertain-claims)

### [Keep a senior lead with bounded, evidence-producing helpers](decisions/agent-workflows.md#keep-a-senior-lead-with-bounded-evidence-producing-helpers)

### [One shared agent rule source, with task-specific detail](decisions/agent-workflows.md#one-shared-agent-rule-source-with-task-specific-detail)

### [Adapt ClearView visuals upstream of Creator admission](decisions/aircraft-import.md#adapt-clearview-visuals-upstream-of-creator-admission)

### [AC-CV v1 parity](decisions/aircraft-import.md#ac-cv-v1-parity)

### [Phoenix aeroplanes join the declared estimated-configuration route](decisions/aircraft-import.md#phoenix-aeroplanes-join-the-declared-estimated-configuration-route)

### [Phoenix aeroplanes fly on packages derived from their own data](decisions/aircraft-import.md#phoenix-aeroplanes-fly-on-packages-derived-from-their-own-data)

### [Creator fixed landing gear](decisions/aircraft-import.md#creator-fixed-landing-gear)

### [Creator directional terms follow the Stik study](decisions/aircraft-import.md#creator-directional-terms-follow-the-stik-study)

### [One owner and one strength for direct shadows](decisions/graphics-policy.md#one-owner-and-one-strength-for-direct-shadows)

### [Default to native physics on supported Apple Silicon flights](decisions/native-execution.md#default-to-native-physics-on-supported-apple-silicon-flights)

### [Transparent telemetry as a separate product data boundary](decisions/telemetry.md#transparent-telemetry-as-a-separate-product-data-boundary)

### [Telemetry schema v2 reports the physics backend](decisions/telemetry.md#telemetry-schema-v2-reports-the-physics-backend)

### [Start graphics from the active GPU and keep manual choices](decisions/graphics-policy.md#start-graphics-from-the-active-gpu-and-keep-manual-choices)

### [Natural light is the default](decisions/graphics-policy.md#natural-light-is-the-default)

### [V2 — Bind the shooting package to one explicit revision](decisions/trailer.md#v2--bind-the-shooting-package-to-one-explicit-revision)

### [The accident ledger samples gear support once per frame](decisions/damage.md#the-accident-ledger-samples-gear-support-once-per-frame)

### [A native flight freezes its guarded configuration](decisions/native-execution.md#a-native-flight-freezes-its-guarded-configuration)

### [A session's collision world is frozen on acceptance](decisions/native-execution.md#a-sessions-collision-world-is-frozen-on-acceptance)

### [A native flight freezes its weather containers](decisions/native-execution.md#a-native-flight-freezes-its-weather-containers)

### [Gate P targets](decisions/native-execution.md#gate-p-targets)

### [Track drives require an explicit native capability](decisions/native-execution.md#track-drives-require-an-explicit-native-capability)

## Maintaining this record

Follow the [decision-record conventions](DOCUMENTATION.md#decision-records). Historical dates and measurements do not establish present-day implementation.
