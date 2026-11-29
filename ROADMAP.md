# Project roadmap

<a id="roadmap"></a>

**Working early alpha · reviewed against source `c84c2f8b9` on 2026-11-28.** Next, record the owner's manual Ugly Stik runway circuit with a real controller. In parallel, measure the current native paths in ordinary flight. Use those results to choose the next handling and performance repairs.

<a id="research-tracks"></a>

This roadmap sets cross-project priorities, dependencies and gate status. The order is an engineering assessment. For procedures and step ownership, use the [documentation index](docs/README.md) and [track registry](docs/TRACKS.md). The [research index](docs/research/README.md) links the dated investigations.

## Where we are

| Area | Implemented in the reviewed source |
| --- | --- |
| Engine | Godot 4.8-beta2 runs five vehicle families on one 240 Hz float64 simulation contract. Each session installs one model. Simulation owns tick commit, events, checkpoints and rollback. The fixed-wing recorder supports exact and candidate replay. [Architecture](docs/STACK.md) · [Flight logs](docs/FLIGHT-LOGGING.md) |
| Fleet | Home's 13 stock choices comprise eight airplane configurations across seven airframes, one historical helicopter, an FPV quad, a blimp and two trucks. Only the basic Ugly Stik carries the catalog's `FLYABLE` status. Three additional detailed Stik glow installations remain outside the Home selector. [Aircraft catalog](app/app_state/aircraft_catalog.gd) · [Home roster](app/app_state/vehicle_roster.gd) |
| Flying and authoring | Home offers controls/calibration, scenario weather, optional failures and limited companions. Flight statistics, Workshop trials and Creator imports are implemented within their supported configurations. [First flight](docs/FIRST-LAUNCH.md) · [Workshop](docs/AIRCRAFT-WORKSHOP.md) · [Creator](docs/plans/aircraft-creator.md) |
| Fields | Stock landscapes include scenery, time of day, audio and wind cues. Five revision-locked Phoenix sites offer calibrated runway trials. Full-site terrain, contacts and airflow remain unqualified. [Landscape selection and import](docs/LANDSCAPES.md) · [Wind domains](docs/WIND-ATMOSPHERE-REFERENCE.md) |
| Delivery | Windows/Linux x86-64 and universal macOS export as ZIPs. The tree includes v0.4.0 release preparation. Use the releases page to identify published tags/assets. [Downloads](README.md#download-and-fly) · [Version notes](docs/releases/) · [Desktop delivery](docs/DESKTOP-DELIVERY-PLAN.md) |

<a id="rules-for-every-step"></a>

## Execution order and release gates

1. **Fly the Stik.** Record build, installation, field, weather, radio, calibration, backend and owner observations. Collect independent measurements of the real installation. [Flight card](docs/research/menu-investigations/UI-06c/FLIGHT-CARD.md) · [Owner's field kit](#owners-field-kit)
2. **Measure current workloads.** Start with NK-9c and the distinct Windows, M1 and PRIMIS cases. Find the work in a live flight, menu or loading trace before selecting a change. [Performance priorities](#performance-and-desktop-delivery)
3. **Repair one demonstrated issue.** Exact-replay the original flight on its recorded engine/backend, compare the candidate on the same compatible command tape, then fly it. For a graphics or input issue, repeat the interaction on the named device. [Flight investigation workflow](docs/FLIGHT-LOGGING.md) · [Numerical change checks](docs/tools/physics.md#numerical-change-checks)
4. **Qualify the advertised configuration and package.** Expand aircraft, field or backend support as its gate passes. Track work can proceed while a pilot or measurement is unavailable. [Track owners](docs/TRACKS.md) · [Verification scope](docs/tools/shared.md#verification-scope)

| Gate | Status and evidence required to close |
| --- | --- |
| Gate 1 / Gate F | Decided. Godot is the production platform. Component aerodynamics use the corrected linear reference. [Platform comparison](prototypes/stage0/COMPARISON.md) · [Aero decision and evidence](docs/research/flight-repair-implementation.md) |
| <a id="m1--first-flight-owner-flies-the-ugly-stik-with-keyboard-or-radio"></a>D6d / Gate 2, owner handling | **Open.** Record device, OS, setup time, circuits, roll/loop/stall/spin recovery, 100 m attitude readability and the owner's −2…+2 per-axis ratings against a real RC model. [Owner flight card](docs/research/menu-investigations/UI-06c/FLIGHT-CARD.md) |
| E3c/E4 / PT2, M2 circuit | **Open.** Record a manual takeoff, circuit, approach, touchdown and rollout. Mark the largest reproducible blocker. Compare to matched independent ground/flight observations. [Flight-test tools](research/flight-test/README.md) · [Landing studies](research/landing/) |
| VAL-5…8, physical calibration | **Open.** Identify the installation, calibration, uncertainty and held-out observations for each physical claim. [Validation dashboard](research/validation/dashboard.md) · [Measurement workflow](#owners-field-kit) |
| <a id="phase-h--state-contract-and-measured-headroom"></a>Gate P, physics CPU | **Open.** Target ≤500 µs per complete tick at the p95 of **120-tick batch averages** on the accepted host, evaluated per aircraft and regime. Report p50 and individual-tick tails separately. Cover powered ground, active wake and electrical events alongside airborne cases. Record the observed backend. [Gate P method](docs/research/simulation-state/Gate-P/README.md) · [Current workload protocol](docs/plans/global-performance-visual-quality.md) |
| Gate L / Gate SC | **Open.** Score moving-aircraft attitude against ground, trees and horizon. Fly Gate 2 maneuvers with default scenery and record target-hardware pacing, draws and memory. [Visibility kit](docs/research/visual-quality-implementation/L6c/README.md) · [Scenery gate](docs/SCENERY-PLAN.md) |
| Desktop and input | **Open per candidate, device and OS.** Retain CI for the exact candidate, then launch the actual downloaded package and check Home → Fly → pause/return, effective backend/renderer, real controls and target display. F4 compatibility and F6 measured end-to-end latency need a physical device. [Desktop gates](docs/DESKTOP-DELIVERY-PLAN.md) · [Radio diagnostics](docs/TOOLS.md#radio-diagnostics) |

## Engine, physics and measurements

<a id="milestones-from-here-each-one-ends-in-a-build-the-owner-flies"></a>

<a id="completed-foundations"></a>

**Delivered foundations.** A–C established the platform and known-answer math/rigid-body tests. D/H/SF delivered model, input, rollback and replay contracts. VAL-3/4 and DATA/AS support verification and v2 fixed-wing data. D11/E fixtures cover local loads, trim, wake and contact. See the [flight-model evidence index](docs/research/README.md#flight-model-and-simulation), [shared-kernel record](docs/research/simulation-foundation/README.md) and [aircraft contract](docs/AIRCRAFT_CONTRACT.md).

| Track | Next work and dependency |
| --- | --- |
| <a id="m1-follow-up--flight-model-consistency-d11"></a>M1 / D8–D11, aero and handling | Use the pilot report to select the first handling error. D11e needs measured inertia and D11h qualified cross-rate derivatives. Select a production Stik pull-up law only after a matched maneuver, numerical refinement and pilot review. [Stik pull-up](docs/plans/ugly-stik-pullup.md) · [Aero consistency](docs/research/aero-consistency/) |
| <a id="m2--takeoff-and-landing"></a>M2 / GP, wheels and ground | GP-09/10 cover rotation/geometry foundations. GP-12 has two synthetic drops and motor-off shaft capture. Resolve moving axle/steering/retract geometry and inertia, then powered startup and source events. Check work, conservation, refinement and replay. GP-22 needs measured sag/drop/rollout and complete cost before GP-23 stock rollout. [Ground task and receipts](docs/plans/advanced-ground-flight-physics.md) · [Powered-start refusal](docs/research/ground-physics/GP-12/evidence/shaft-capacity/README.md) |
| <a id="m3--radio-breadth-and-measured-latency"></a>M3 / F4/F6, controls | Exercise discovery, mapping, arming, disconnect/reconnect and resume on an actual radio. Record firmware, USB mode, axes and filmed input-to-display latency. Candidate replay consumes already-conditioned commands. [Controller support](docs/plans/controller-support.md) · [Radio evidence](docs/research/radio-input/) |
| <a id="m4--propulsion-response-operating-range-and-sound"></a>M4 / G2, NITRO, EL and BAT | Electric, finite glow and P-51 finite gasoline use coupled integration. Identify each installed powertrain and prop, then measure operating points and throttle transients. Two- and four-stroke glow need separate bench/flight holdouts. Qualify stopped/windmilling drag and wake before broadening the domain. [Coupled shaft](docs/PROPULSION-CORE-PLAN.md) · [Glow qualification](docs/plans/RC_NITRO_ENGINE_REALISM_PLAN.md) · [Electric and battery field targets](#owners-field-kit) |
| <a id="m5--atmosphere-and-advanced-flight-envelopes"></a>M5 / wind and atmosphere | Home helicopter preflight is delivered. Check direct helicopter weather application/refusal, hand-launch RPM and heading against wind-relative inflow, then field identity, stage times and event-interval consistency. Compare the same analytic field at 240/480/960 Hz, measure whole-flight cost and collect independent site measurements before field-specific promotion. [Weather work and evidence](docs/WIND-ATMOSPHERE-ROADMAP.md) |

**M5-GE-1 ground effect.** The opt-in wing/tail law uses fitted generic constants. Current aircraft data installs it in the Stik variants, Extra, P-51 and Corsair. The original Stik software proof still needs matched physical flare/liftoff observations; each other installation needs its own qualification. [Original model and limits](docs/research/ground-effect/M5-GE-1/README.md) · [Current aircraft data](app/data/aircraft/)

<a id="validation-and-aircraft-data-work"></a>

### Owner's field kit

- **VAL-5/6.** Weigh the identified assembly, record CG, geometry, control throws and fuel/pack/gear state. Measure inertia with a calibrated swing rig and record uncertainty. [Measurement reducers](docs/TOOLS.md#aircraft-measurement-reducers)
- **VAL-7.** Record propeller identity, RPM, thrust, power input and response to throttle steps with environment, time alignment and raw observations. Preserve a fit/holdout split. [Propulsion evidence](docs/research/propulsion/)

<a id="m4b--electric-propulsion"></a>

- **M4b / EL5/6 / BAT-27/28.** Turbo Lumber Evolution, electric Stik and MoonRunner default to finite packs and offer ideal supplies. For identified electric installations, project targets are ±10% for current/thrust and ±15% for endurance. Pass when absolute error plus uncertainty fits the limit. Treat an overlapping bound as inconclusive. Fix loaded-voltage and cutoff-time tolerances before testing. [Electric installations](docs/ELECTRIC-PROPULSION-PLAN.md) · [Battery qualification](docs/plans/battery-realism.md)
- **VAL-8 / D6d / PT2.** Film takeoff, rollout and the specified maneuvers against calibrated distances or surveyed features. Pair the owner's observations with the simulator flight record and measured radio setup. Log unknowns such as stabilization, mass or weather with the comparison. [Field card](docs/research/menu-investigations/UI-06c/FLIGHT-CARD.md) · [Flight logging](docs/FLIGHT-LOGGING.md)

## Performance and desktop delivery

**NK-9c / F0–F2 comes first.** Run the standard phase-timed Stik, Vantage Jet and Corsair tour at 1920×1080 on the owner's Windows workstation. Add separate P-51 and detailed glow flights with low approach and sustained contact; the standard tour fixes its aircraft and does not land. Mute output while preserving audio processing. For detailed glow, enter the live flight activity with `-- --quick-flight --aircraft=stik-glow-61fx-2t`; this selects the finite-fuel MAX-61FX technical configuration. Home's basic Stik uses prescribed fuel. Record aircraft ID, engine build, actual backend, frame times and counter deltas for the exercised ground-audio rows, approach speeds and glow-render blocks. Match inputs, camera, observers, cache and renderer. Headless results leave current live cost open. [Standard tour](tools/godtest/PERFORMANCE_TOUR.md) · [Glow launch route](docs/GLOW-ENGINES.md#fly-and-configure) · [Native counters and qualification](docs/plans/native-kernel-roadmap.md)

| Separate bottleneck leads | Next discriminating measurement |
| --- | --- |
| Windows first reveal and menu opening | A November capture saw 105 cold shader pipeline specializations after reveal. A separate Controls trace found work inserting hidden tabs after earlier menu repairs. Compare cold/warm first flight through first impact, and time Controls insertion/first use, focus and reopen independently. [Frame attribution](docs/research/god-test/2026-11-24-frame-attribution.md) · [Measurements and follow-ups](docs/plans/global-performance-visual-quality.md) |
| M1 half-second disturbance | The 500 ms periodic disturbance on ANGEL persisted in paused flight and menus. Its onset lay between engine iterations. Identify the work and shift/remove its period under a controlled change, then repeat a live Retina circuit. The cause remains open. [Clock evidence](docs/research/god-test/2026-11-24-flight-tick-cost.md#the-m1-half-second-disturbance) |
| PRIMIS first use and sustained flight | The Intel route recorded a 6.7 s cold opening flight frame, 1.25 s with Mesa cache warm and 276 ms with both caches warm. Reproduce with fresh/warm private caches. Separately compare terrain, trees and clouds in steady flight at fixed scale, then verify the lightweight Automatic profile and moving-aircraft cues. [Intel study](docs/plans/low-end-gpu-performance.md) |

The [November 28 cost/effort ranking](https://github.com/bultodepapas/OpenRCsimulator/blob/0ef7ba848fee39497cc8cfa8d0c25a8ccd05d3ec/docs/plans/native-kernel-roadmap.md#remaining-work-ranked-by-return-against-effort) is a historical proposal. Its headless probe retained no raw logs, projected savings are estimates, and the first-flight hint write is already deferred. Use the current baseline to choose among the remaining work below; a recurring stall or expensive contact regime can outweigh a small native batch.

| Work after attribution | Dependency and next decision |
| --- | --- |
| F1 / CR, persistent hull contact | Re-measure touching ticks after NK-6f–6l. Only if they still dominate, consider batching persistent hull events and reusing accepted-endpoint mass properties. Existing per-tick hull semantics remain until the ledger, audio and replay gates pass. [Contact experiment](docs/plans/global-performance-visual-quality.md#frame-stalls-and-sustained-fps) |
| F2 / F4, Windows tail and M1 period | Isolate an intervention that removes the attributed delay. On M1, system `sample` permits investigation before full Xcode is available for Instruments. [Host experiments](docs/plans/global-performance-visual-quality.md#frame-stalls-and-sustained-fps) |
| VQ / C3 / L2, sustained GPU work | Compare one ground-detail term at fixed scale on the affected host, then obtain owner acceptance of runway and height cues. Compare the shipped Simple and Full settings on Intel separately from the Retina shader experiment. [Apple render candidates](docs/plans/apple-silicon-performance.md#remaining-dt-mac-work) · [Intel plan](docs/plans/low-end-gpu-performance.md) |
| UI / F5 / F5b / AFC, remaining script work | Price hidden Controls tabs, intermittent copies/writes, 0–3 companions, unchanged render inputs and chase-camera springs. Defer a tab or skip a render update only with its focus, input, ownership and restore checks. [Measurement contracts](docs/plans/global-performance-visual-quality.md#frame-stalls-and-sustained-fps) |
| F3 / VQ / CR, first-use pipelines | If the current cold-cache burst persists, test a shared loading-screen warmup registry at the live MSAA and viewport format. Price loading as well as flight and first impact. The existing crash warmup covers a narrower Compatibility path. [First-use experiment](docs/plans/global-performance-visual-quality.md#frame-stalls-and-sustained-fps) |
| F6, simulation thread | Reopen only if measured F1/F2 repairs leave a PRIMIS-class host below real time. Require an owner-reviewed atomic handoff and complete-product evidence. [Simulation transaction](docs/STACK.md#boundaries-and-data-flow) |

Compare ordinary sessions by frame p50/p95/p99, missed deadlines and sim-time/wall-time ratio. Record CPU, GPU, inter-iteration waits, RAM/VRAM, missing channels and observer cost. Faster catch-up ticks can coexist with the original stall. The host findings above are dated leads. [Tour protocol](tools/godtest/PERFORMANCE_TOUR.md) · [Tick and frame attribution](docs/research/god-test/2026-11-24-flight-tick-cost.md)

**After the live baseline**, rank NK-6x/6y (contact and propulsion), NK-7n/7o (mechanical state and glow-audio handoff) and NK-5h-R2 (additional immutable configuration roots) by measured cost against qualification effort. Require reference parity, mutation/refusal, actual calls and rollback/replay. NK-P qualifies each batch on Windows, Linux and the supported ARM64 route; platform checks can proceed alongside attribution. [Native batch contracts](docs/plans/native-kernel-roadmap.md)

**Package scope.** Verify each Linux/Windows native library with its actual executable. Screened macOS ARM64 source runs and the private R10 development bundle have narrower admission. The generic universal Mac ZIP uses reference flight physics. Developer ID distribution and current hardware qualification remain open. The truck evaluator has a separate ABI. [Platform matrix](docs/STACK.md#native-backend-policy) · [Desktop release gates](docs/DESKTOP-DELIVERY-PLAN.md)

## Graphics, landscape and readability

- **VQ / Automatic.** Test the lightweight Compatibility path on PRIMIS, eligible Forward+ on Windows/Linux, and Mobile/Metal on Apple Silicon. Preserve saved manual overrides and keep unknown or insufficient timing from promoting a quality tier. Use 1080p first on ordinary displays. On Apple Silicon Retina, qualify full-screen native panel pixels and native-size 3D output after MetalFX where available. Record output, drawable and internal pixels separately. [Display policy](AGENTS.md#display-resolution-priorities) · [Renderer selection](docs/VISUAL-QUALITY-PLAN.md) · [Apple qualification](docs/plans/apple-silicon-performance.md)
- **Reconstruction and extensions.** Confirm which provider actually executed, moving-aircraft readability, history reset/recovery and sustained pacing on the target device. Spatial, temporal, interpolation and denoising have different dependencies and receipts. A driver witness or private engine build qualifies only its observed path. [MetalFX contracts](docs/plans/apple-metalfx.md) · [Dynamic resolution](docs/plans/dynamic-resolution.md)
- **L/SC / landscape.** L21–24 selection is delivered. A later October Linux full-fleet check and all three packed-field exports passed on the recorded candidate. Native Mac gameplay and current target-host acceptance remain open. For Phoenix, each additional field or expansion from runway to full terrain needs identified geometry and independent calibration. [Field checks](docs/LANDSCAPES.md#selection-and-release-checks) · [Scenery import](docs/plans/phoenix-scenery-import.md)
- **Field cues.** Close Gate L/SC with the pilot and hardware evidence above. L15c-F09/F10 still need moving flag/windsock and lifecycle/cost qualification. L9d-06 needs both trucks in matched low/chase views, contact identity, owner review and frame tails. Reopen L9d-05 vegetation only if playtest finds a silhouette problem. [Landscape qualifications](docs/LANDSCAPE-PLAN.md) · [Visual acceptance](docs/VISUAL-QUALITY-PLAN.md#evidence-and-acceptance)

## Aircraft and vehicle priorities

Aircraft qualify by installation and maneuver. The reference Stik has first priority.

| Aircraft or family | Next evidence or dependency |
| --- | --- |
| Ugly Stik / US | Gate 2, PT2 and VAL-5…8 anchor the basic airframe. Qualify the 6S installation and each detailed glow installation against its own hardware. [Stik configurations](docs/UGLY-STIK-PLAN.md) |
| Extra 300S / EX | Repeat the hands-off stall, spin and recovery on matched controls and measured propulsion. The controlled stall and snap software comparisons leave a late hands-off wing drop and spiral entries unresolved. [EX-14 evidence](docs/EXTRA-300-PLAN.md#current-model-limits) |
| P-51 / P51 and Corsair / F4U | Match the P-51's mass/CG, rigging and stability before retuning low-speed authority or wake. For the Corsair, log takeoff tail lift and power-on lateral response against a documented RC build. Use both aircraft in the live native comparison. [P-51](docs/P51-PLAN.md) · [Corsair](docs/F4U-PLAN.md) |
| Vantage Jet / AV | Match turbine/airframe installation, mass properties and rollout. Compare flap mixing with the real radio and verify the resulting surface response and flight energy. [Vantage Jet qualification](docs/AVANTI-S-PLAN.md) |
| Turbo Lumber / TT and MoonRunner / X8 | Match the Turbo Lumber pack, drive and flap geometry/forces before enabling physical flaps. Record measured mass/CG/throws and wind-relative hand launches for the MoonRunner pusher. [Turbo Lumber](docs/TIMBER-INTEGRATION-PLAN.md) · [MoonRunner](docs/X8-PLAN.md) |
| Helicopter / HELI | Home flies X-Cell reference physics with older HX-700 visuals. The advanced articulated HX-700 has an inspector and a separate laboratory candidate. Resolve achieved actuators, head/drive/freewheel, ground start and signed maneuver envelope against identified hardware before an independent flight admission. [Helicopter model and limits](docs/HELICOPTER.md) |
| Multirotor / DR, airship / BL, trucks / RCV | The quad has local racing and forest contact. Qualify transmitter behavior, contact and flight pacing on hardware. The blimp needs identified buoyancy/handling, contact costs and both starts on a physical radio. Each truck needs measured suspension, tires and drive response plus rendered driving checks. [FPV qualification](docs/plans/drone-racing.md) · [Blimp](docs/plans/rc-airship.md) · [Trucks](research/rc-monster-truck/README.md) |

## Features, authoring and longer-term decisions

| Work | Current boundary and next action |
| --- | --- |
| Creator / AC, AC-CV, AC-PX | GLB/STL support draft, trial and checked version saving. Supported Phoenix/ClearView models can reach draft and trial. A retained proposal disables **Save aircraft** after confirmation. Resolve the product gap through confirm → actual Save button → reopen; direct handler and corpus checks cover narrower paths. The checked-in player guides describe the working draft flow. [Creator qualification](docs/plans/aircraft-creator.md) · [Public guide](site/clearview-import-en.md) · [Save action](app/ui/aircraft_creator.gd) |
| Creator publication / AC-12/18/19/20 | All published Creator revisions currently refuse live starts. Qualify the estimated numerical domain (AC-12), Home/restart admission (AC-18), portable bundles (AC-19) and clean packaged journeys (AC-20). Microsoft Flight Simulator import remains proposed. [Saved-start gate](app/workshop/creator/published_trial.gd) · [Creator gates](docs/plans/aircraft-creator.md) |
| Flight shell and scenarios / UI, D6, EM | Verify device selection, calibration, pause/rearm, activity switch and return Home with real input. Exercise repeat/restart and changed settings for Natural Random and optional failures. New independent surface failures require authored actuator topology and accepted surface state. [Controls](docs/plans/controls-setup-ux.md) · [Natural Random](docs/plans/natural-random-flight.md) · [Failure mechanisms](docs/plans/failure-mode.md) |
| Companions / AFC | Limited Club-field airborne circuits use source-bound profiles. Qualify long-duration containment and encounter behavior, restore/restart, 0–3 companion cost and packaged admission before widening aircraft, ground traffic or aerobatic activities. [Current operating envelope](docs/AI-FLIGHT-COMPANIONS.md) · [Companion qualifications](docs/plans/ai-flight-companions.md) |
| Release telemetry / TELEM | Opt-in telemetry shipped. Qualify the exact packages, consent, off-state network behavior, receiver outages and observation overhead. Gameplay must work when telemetry is unavailable. [Telemetry delivery and remaining gates](docs/plans/telemetry.md) |
| Practice / FL, UI | FL-05 already produces an offline exact-replay debrief of marked windows. A player-facing debrief and retry need a shell flow, comprehensible feedback and observed pilot use. Compatible checkpoint branching and instructor-reviewed tasks depend on that work. [FL-05 delivery](docs/research/flight-logging/FL-05/README.md) · [Practice sequence](MOONSHOT.md#replay-backed-practice-sequence) |

**Conditional decisions.** MOONSHOT's T1–T8 are proposals. Godot and its qualified native/reference paths remain the production direction. Reopen engine migration or simulation threading for a demonstrated complete-product bottleneck. Learned assistance, connected clubs and XR each need a user case and evidence on their own target. [Vision and alternatives](MOONSHOT.md) · [Decisions](docs/DECISIONS.md)
