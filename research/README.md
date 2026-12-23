# Research tools and inputs

This directory holds reproducible experiments, measurement reducers, source data and aircraft generators. Reports and accepted evidence live in the [research index](../docs/research/README.md). The [ownership registry](../docs/TRACKS.md) assigns tracks and step IDs; [TOOLS](../docs/TOOLS.md) owns setup and commands.

## Find the right collection

Folder names can differ between tools and reports. Use this map rather than renaming historical paths. A linked folder contains several experiments; read the selected step's README or report before running it.

### Physics, data and validation

| Tools and inputs | Purpose | Evidence / authoritative home |
| --- | --- | --- |
| [Source impact](one-engine/source_impact.py) · [Tick probe](one-engine/observation_probe.cpp) · [Contact probe](one-engine/contact_probe.cpp) | Literal dependencies, evidence scope, native stages and four-wheel forces | [Reproduce the comparisons](../docs/research/one-engine-boundaries-2026-12-11.md#reproduce) |
| [ONE physics probe](one-engine/physics_probe.py) | C++ wheel, energy, drag and lake checks across native source trees | [Reproduction and limits](../docs/research/one-engine-physics-2026-12-11.md#reproduce) |
| [one-engine](one-engine/inventory.py) | Git-based session, activity and vehicle ID inventory | [ONE baseline and reproduction](../docs/research/one-engine-2026-12-11.md#reproduce-the-baseline) |
| [aero](aero/) | Aerodynamic consistency experiments | [Aerodynamics and wake](../docs/research/README.md#flight-model-and-simulation) |
| [d1](d1/) | Early stall-model checks | [Flight repair history](../docs/research/flight-repair-implementation.md) |
| [aircraft-data](aircraft-data/) | Data preparation, stall search and schema checks | [Aircraft validation](../docs/research/aircraft-validation/), [aircraft contract](../docs/AIRCRAFT_CONTRACT.md) |
| [aircraft-standardization](aircraft-standardization/) | Model manifests, migration and conformance | [AS evidence](../docs/research/aircraft-standardization/README.md) |
| [fixed-wing-unification](fixed-wing-unification/fleet_ledger.py) | Fleet ledger: optional laws per aircraft file, first-principles numbers and local-against-oracle lateral ratios | [Fleet audit](../docs/research/fixed-wing-unification/2026-12-16-fleet-audit.md), [FWU plan](../docs/plans/fixed-wing-physics-unification.md) |
| [flight-dynamics](flight-dynamics/) | Elevator, climb/trim and power-step probes | [Flight-dynamics reports](../docs/research/flight-dynamics/) |
| [flight-modes](flight-modes/) | Modal identification and response studies | [Validation tools](validation/README.md), [VAL evidence](../docs/research/validation/) |
| [flight-robustness](flight-robustness/) | Pull-up, regime and reference-comparison experiments | [D8b-R2](../docs/research/flight-robustness/D8b-R2/README.md) |
| [flight-test](flight-test/README.md) | Standard flight card, pilots and fleet comparisons | [FT baselines](../docs/research/flight-test/) |
| [sensitivity](sensitivity/) | Parameter sensitivity sweeps | [Validation research](../docs/research/roadmap-investigations/08-validation-flight-testing.md) |
| [validation](validation/README.md) | Weighing, inertia, propeller, RPM, video and uncertainty reducers | [VAL evidence](../docs/research/validation/) |
| [propulsion](propulsion/) | Propeller import, shaft/electric coupling and operating-range studies | [Propulsion evidence](../docs/research/propulsion/) |
| [propwash](propwash/) | Wake geometry, flow, measurements and optimization candidates | [Propwash evidence](../docs/research/propwash/) |
| [glow-engines](glow-engines/README.md) | Two-/four-stroke profiles, installation generators and verification | [Glow operating guide](../docs/GLOW-ENGINES.md), [NITRO evidence](../docs/research/glow-engines/) |
| [battery](battery/README.md) | Cell fits, pack data and integration verification | [Battery evidence](../docs/research/battery/) |
| [fuel-systems](fuel-systems/) | Fuel-source data, tank/installations and mass/balance experiments | [Fuel standard](../docs/FUEL-SYSTEM.md), [FUEL evidence](../docs/research/fuel-systems/) |
| [ground-contact](ground-contact/) | Taildragger and contact experiments | [Ground-contact evidence](../docs/research/ground-contact/) |
| [ground-physics](ground-physics/README.md) | Terrain, suspension, wheel and gear audits | [GP evidence](../docs/research/ground-physics/README.md) |
| [landing](landing/) | Circuit and landing replay/sensitivity experiments | [Ground-handling evidence](../docs/research/README.md#flight-model-and-simulation) |
| [performance](performance/README.md) | Session/native timing and texture inventory reducers | [VQ evidence](../docs/research/visual-quality-implementation/), [performance commands](../docs/TOOLS.md#native-performance-experiments) |
| [native-slipstream](native-slipstream/) | Isolated native slipstream comparison | [Gate P evidence and limits](../docs/research/simulation-state/Gate-P/README.md) |
| [native-math-spike](native-math-spike/README.md) | NK-1: native vs GDScript elementary-math identity and call cost (Linux) | [Native kernel scoping](../docs/research/native-kernel-scoping-2026-10-27.md) |
| [physics-audit-2026-10-14](physics-audit-2026-10-14/) | Audit probes and bounded remediation experiments | [Dated physics audit](../docs/research/physics-audit-2026-10-14/README.md) |
| [engine-upgrade](engine-upgrade/) | Engine trials, exposure checks and MetalFX probes | [Engine qualification](../docs/plans/godot-4.8-upgrade.md), [GDU evidence](../docs/research/engine-upgrade/) |
| [native-kernel](native-kernel/README.md) | Native builds, backend admission, parity and packaging | [Backend policy](../docs/STACK.md#native-backend-policy), [qualification work](../docs/plans/native-kernel-roadmap.md) |
| [physics-audit-2026-10-23](physics-audit-2026-10-23/) | Audit probes, reference pulses and baseline patch | [October 23 physics audit](../docs/research/physics-audit-2026-10-23/README.md) |

### Aircraft and other vehicles

| Tools and inputs | Evidence / authoritative home |
| --- | --- |
| [ugly-stik](ugly-stik/) | [Stik sources and model history](../docs/research/README.md#ugly-stik), [current guide](../docs/UGLY-STIK-PLAN.md) |
| [extra-300](extra-300/) | [Extra research](../docs/research/README.md#extra-300s), [current guide](../docs/EXTRA-300-PLAN.md) |
| [Big Gasser generators](big-gasser/) | [Engineering flight and reproduction steps](../docs/research/big-gasser/2026-12-16-flight.md) |
| [Exploration pack generators](exploration/) | [Anatomy exploration mode plan](../docs/plans/aircraft-exploration-mode.md) |
| [Mega Stick generators](mega-stick/) | [Source inventory and evidence register](../docs/research/mega-stick/2026-12-17-evidence.md) |
| [avanti-s](avanti-s/) | [Ventage Jet research](../docs/research/README.md#ventage-jet), [current guide](../docs/AVANTI-S-PLAN.md) |
| [p51](p51/) | [P-51 research](../docs/research/README.md#p-51d), [current guide](../docs/P51-PLAN.md) |
| [timber](timber/) | [Timber integration evidence](../docs/research/timber-integration/), [current guide](../docs/TIMBER-INTEGRATION-PLAN.md) |
| [helicopter](helicopter/) | [HELI evidence](../docs/research/helicopter/), [experimental session guide](../docs/HELICOPTER.md) |
| [drone-racing](drone-racing/) | [DR evidence](../docs/research/drone-racing/), [remaining plan](../docs/plans/drone-racing.md) |
| [rc-monster-truck](rc-monster-truck/README.md) | [RCV evidence](../docs/research/rc-monster-truck/README.md), [remaining plan](../docs/plans/rc-monster-truck.md) |
| [f4u-corsair](f4u-corsair/) | [Corsair evidence](../docs/research/f4u-corsair/), [current aircraft guide](../docs/F4U-PLAN.md) |
| [skywalker-x8](skywalker-x8/) | [Historical X8 sources and derivation](../docs/research/README.md#x8-flying-wing), [current MoonRunner guide](../docs/X8-PLAN.md) |
| [rc-airship](rc-airship/) | [Blimp design inputs and data generator](rc-airship/build_data.py), [airship integration](../docs/plans/rc-airship.md) |

### Input, product and incident analysis

| Tools and inputs | Evidence / authoritative home |
| --- | --- |
| [telemetry](telemetry/README.md) | Schema generators, synthetic fixtures, generated consent tests and offline delivery/publication models; [adaptive TELEM evidence](../docs/research/telemetry/TELEM-00-R1/README.md), [implementation plan](../docs/plans/telemetry.md) |
| [input](input/) | [Radio/input evidence](../docs/research/radio-input/) |
| [testqueue/resilience](testqueue/resilience/README.md) | [MCP queue resilience audit and recorded probes, 2026-11-15](../docs/research/testqueue/2026-11-15-resilience/README.md); assertions reproduce baseline limitations, not desired production behavior |
| [radio-latency](radio-latency/README.md) | [F6b latency reduction](../docs/research/radio-input/F6b/README.md) |
| [aircraft-editor](aircraft-editor/) | [Workshop guide and evidence map](../docs/AIRCRAFT-WORKSHOP.md) |
| [flight-overlays](flight-overlays/) | [HUD evidence](../docs/research/flight-overlays/HUD-01-10/README.md) |
| [natural-random](natural-random/) | [NR evidence](../docs/research/natural-random/README.md) |
| [crash-damage](crash-damage/) | [Crash/damage evidence](../docs/research/crash-damage-investigations/README.md) |
| [crash-economics](crash-economics/) | [Replacement-cost evidence](../docs/research/crash-damage-investigations/README.md), [aircraft cost contract](../docs/AIRCRAFT_CONTRACT.md) |
| [ai-companions](ai-companions/) | [Companion lifecycle, flight and performance evidence](../docs/research/ai-companions/README.md) |
| [aircraft-creator](aircraft-creator/) | [Handling and numerical campaigns](aircraft-creator/ac12/README.md), [Phoenix package and definition probes](aircraft-creator/phoenix/README.md) |
| [failure-mode](failure-mode/) | [Wing-loss and knife-edge feasibility](../docs/research/failure-mode/EM-31/README.md), [emergency practice](../docs/plans/failure-mode.md) |
| [desktop-installers](desktop-installers/README.md) | [Package inventory, compression and zero-cost installer study](../docs/research/desktop-delivery-investigations/DT-INS-00/README.md), [installer plan](../docs/plans/desktop-installers.md) |
| [github-updates](github-updates/README.md) | [Offline update-protocol comparison](../docs/research/desktop-delivery-investigations/DT-UPD-00/design.md), [updater plan](../docs/plans/github-updates.md) |
| [reddit-launch-feedback](reddit-launch-feedback/README.md) | [Dated feedback, annotations and analysis](../docs/research/reddit-launch-feedback-2026-10-26/README.md) |

### Presentation, environment and literature

| Tools and inputs | Evidence / authoritative home |
| --- | --- |
| [audio](audio/) | [Audio evidence](../docs/research/audio/), [current guide](../docs/AUDIO-PLAN.md) |
| [camera-views](camera-views/) | [Camera audit](../docs/research/camera-views/CAM-AUD-2026-10-24/README.md), [CAM-23…27 fixes](../docs/research/camera-views/CAM-23-27/README.md), [CAM-02b/17/29](../docs/research/camera-views/CAM-02b-17-29/README.md), [CAM-06/06b/28](../docs/research/camera-views/CAM-06-28/README.md), [CAM-09](../docs/research/camera-views/CAM-09/README.md), [remaining plan](../docs/plans/camera-views.md) |
| [field-world](field-world/) | [World evidence](../docs/research/field-world/), [current guide](../docs/FIELD-WORLD-PLAN.md) |
| [dynamic-lighting](dynamic-lighting/) | [Lighting audit](../docs/research/dynamic-lighting/audit-2026-12-22.md), [every hour and sky](../docs/research/dynamic-lighting/review-2026-12-23.md), [plan](../docs/plans/dynamic-lighting.md) |
| [toy-parachute](toy-parachute/) | [Descent and mount study](../docs/research/toy-parachute-2026-12-12.md), [design studies](../docs/research/toy-parachute-studies-2026-12-12.md), [plan](../docs/plans/toy-parachute-drop.md). `measure_seats.gd` measures pod seats on the current models |
| [time-of-day](time-of-day/) | [TOD evidence](../docs/research/time-of-day-investigations/), [current guide](../docs/LIGHTING.md) |
| [RC airfield field comparisons](rc-airfield-wind/field/README.md) | [Turbulence, terrain and pilot exercises](../docs/plans/rc-airfield-wind.md) |
| [wind](wind/) | [Wind evidence](../docs/WIND-ATMOSPHERE-REFERENCE.md#evidence-wind-implementation), [current guide](../docs/WIND-ATMOSPHERE-REFERENCE.md) |
| [sun](sun/) | [SUN evidence](../docs/research/sun/), [remaining plan](../docs/plans/sun.md) |
| [Flyby lab](scenery/flyby/FlybyLab.cpp) · [Interactive study](scenery/flyby/Flyby-Study.html) · [Movie](scenery/flyby/Blackbird.mp4) | [Projection and sound timing](../docs/research/scenery-investigations/SC-FLYBY-00/README.md) · [Development plan](../docs/plans/ambient-flyby.md) |
| [Frame lab](scenery/FrameLab.cpp) · [Ambient policy](scenery/AmbientPolicy.hpp) · [Linux checks](scenery/verify.sh) | [Combined review](../docs/research/scenery-investigations/SC-SKY-REVIEW/README.md) · [Delivery order](../docs/SCENERY-PLAN.md#native-sky-passes) |
| [Firefly lab](scenery/fireflies/FireflyLab.cpp) · [Field check](scenery/fireflies/check.py) · [Dusk study](scenery/fireflies/Fireflies.html) | [Reproduction and habitat evidence](../docs/research/scenery-investigations/SC-FIREFLY-00/README.md) · [Developer plan](../docs/plans/fireflies.md) |
| [Rainbow lab](scenery/rainbow/RainbowLab.cpp) · [Interactive study](scenery/rainbow/Rainbow-Study.html) | [Optical evidence and reproduction](../docs/research/scenery-investigations/SC-RAINBOW-00/README.md) · [Developer plan](../docs/plans/solar-rainbows.md) |
| [scenery](scenery/) · [Ambient balloon lab](scenery/balloon/BalloonLab.cpp) · [Airliner lab](scenery/airliner/AirlinerLab.cpp) · [Night lab](scenery/NightLab.cpp) · [Light study](scenery/Night-Study.html) | [Sky projection tests](../docs/research/scenery-investigations/SC-JET-00/README.md) · [Route tests](../docs/research/scenery-investigations/SC-BAL-00/README.md) · [Scenery evidence](../docs/research/scenery-implementation/), [current guide](../docs/SCENERY-PLAN.md) |
| [native-shadows](native-shadows/README.md) | [C++ shadow lab and plan](../docs/plans/native-shadows/README.md), [source audit and research](../docs/research/native-shadows-2026-12-11/README.md) |
| [visual-quality](visual-quality/) | [Visual evidence](../docs/research/visual-quality-implementation/), [current guide](../docs/VISUAL-QUALITY-PLAN.md) |
| [reference-library](reference-library/) | [Literature manifests, CSV/BibTeX conversion and original-file verification](../docs/research/flight-dynamics/rc-validation-library-2026-10-18/README.md) |

### Early standalone comparisons

- [Float32/float64 integration](float32_vs_float64_integration.mjs): pre-Gate 1 numerical experiment; context in the [initial notebook](../docs/research/initial-notebook.md).
- [Static propeller comparison](compare_static_propeller.py): early model comparison; source interpretation in the same notebook. Current reducers and validation boundaries live in [validation](validation/README.md).

## Preserve reproducibility

Read the step's inputs, pinned dependencies and output policy before execution. Some probes write beside their script by default; choose an explicit fresh scratch directory where supported and preserve accepted results. [TOOLS](../docs/TOOLS.md) owns clean-checkout, mutation and generated-output rules. [test-tools.sh](test-tools.sh) runs the bounded offline regression set; it is not every experiment or physical acceptance.

Ignored `references/` originals are absent from a Git clone. Their source manifests retain URLs, acquisition limits and hashes. Keep raw sources separate from derived CSV, plots and model coefficients; regenerate outputs through the owning pipeline. Do not infer production adoption from an experiment folder or change a historical receipt to match today's source.
