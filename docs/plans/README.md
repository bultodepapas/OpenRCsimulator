# Task specifications and design notes

This index covers the task specifications and supporting design notes under `docs/plans/`. Choose the subject you need, then follow its own scope and evidence. The [documentation map](../README.md) routes to operating guides and plans maintained elsewhere, including the [airframe guides](../TRACKS.md#aircraft-and-other-vehicles). The [track registry](../TRACKS.md) identifies source owners and step IDs; the [project roadmap](../../ROADMAP.md) owns cross-project priority. A filename containing “plan” does not establish whether its work is proposed, implemented or qualified.

## Physical models and vehicles

| Work on | Open the relevant plan |
| --- | --- |
| A change shared by vehicles or desktop targets | [Consolidated work order, completed ports and next steps](one-engine.md#consolidated-work-order) |
| The same physical mechanisms on every airplane | [Baseline, gaps per aircraft and adoption order](fixed-wing-physics-unification.md) |
| Propulsion and stored energy | [Glow engines](RC_NITRO_ENGINE_REALISM_PLAN.md) · [Jet turbines](turbine-realism.md) · [Battery behavior](battery-realism.md) · [Fuel mass and balance](fuel-mass-balance.md) |
| Control actuators | [Servo load, power and failure](servo-dynamics.md) · [Savox hardware and installations](savox-servos.md) |
| Wind and light-aircraft handling | [Airfield wind, gusts, thermals and crosswind landing experiments](rc-airfield-wind.md) |
| Ground contact and accidents | [Ground, takeoff and landing physics](advanced-ground-flight-physics.md) · [Recoverable contacts and crash presentation](crash-realism.md) · [Damage assessment and repair costs](crash-damage-economics.md) |
| Ugly Stik handling or installations | [High-speed pull-up and aerodynamic polars](ugly-stik-pullup.md) · [Glow and electric stock variants](ugly-stik-two-variants.md) |
| Other vehicle families | [Helicopter engineering and flight plan](../HELICOPTER.md#delivery-order-and-flight-admission) · [FPV racing quad](drone-racing.md) · [RC truck and courses](rc-monster-truck.md) · [Native truck dynamics](rc-native-dynamics.md) · [RC car performance](rc-car-performance.md) · [RC blimp](rc-airship.md) |

## Aircraft authoring and import

| Work on | Open the relevant plan |
| --- | --- |
| Aircraft data and Workshop builds | [Aircraft standardization and bindings](aircraft-standardization.md) · [Workshop editing and trial flights](aircraft-editor.md) |
| Big Gasser | [Experimental 104-inch Extra 300 with GP123-class power, controls and flight tests](big-gasser.md) |
| Mega Stick (experimental) | [Experimental ultra-detailed aircraft: reduction tiers, working linkages, fuel level and variants](mega-stick.md) · [Anatomy: exploded view, assembly film and system labs](aircraft-exploration-mode.md) |
| Guaro3d Twin Porter | [Experimental RC integration and credits](guaro3d-twin-porter.md) · [Flight-realism research and ranked GTP-08…14 plan](guaro3d-twin-porter-flight-realism.md) |
| Source-model import | [Creator and ClearView](aircraft-creator.md) · [Phoenix aircraft and format-specific contracts](phoenix-aircraft-import.md) · [Quality across import formats](imported-aircraft-quality.md) |
| Proposed Flight Simulator import | [Conversion architecture and work packages](flight-simulator-aircraft-import.md) · [Player wizard and editing](flight-simulator-import-wizard.md) · [Qualification milestones, budgets and contingencies](flight-simulator-import-milestones.md) |

## Controls, activities and menus

| Work on | Open the relevant plan |
| --- | --- |
| Controller behavior and setup | [Shared input and device qualification](controller-support.md) · [Setup and calibration interface](controls-setup-ux.md) · [Physical EdgeTX controls](edgetx-airplane-controls.md) · [EdgeTX firmware menus and trainer](radio-display-edgetx.md) · [JETI](jeti-support.md) |
| Practice and flight records | [Natural Random scenarios](natural-random-flight.md) · [Emergency practice](failure-mode.md) · [AI companions](ai-flight-companions.md) · [Flight statistics](flight-statistics.md) |
| Views and instruments | [Camera views](camera-views.md) · [FPV mounts, gimbals and OSD](universal-fpv.md) · [Flight overlays](flight-overlays.md) · [Selectable transmitter faceplates](transmitter-faceplates.md) · [Rain, impact and grime on the lens](lens-screen-effects.md) |
| Menus and transitions | [Menu redesign](menu-redesign.md) · [Cinematic Home camera and optimization](home-showcase.md) · [Menu and paused-flight performance](menu-performance.md) · [Fast vehicle and skin switching on Home](instant-home-vehicle-switching.md) · [Home-to-flight loading and cancellation](home-to-flight-loading.md) · [Loading feedback and timing](loading-screen-responsiveness.md) |

## Graphics, landscapes and sound

| Work on | Open the relevant plan |
| --- | --- |
| Graphics moonshot | [Visual impact, return on effort and the Club flight comparison](graphics-moonshot.md) |
| Game feature planning | [One-by-one comparisons for graphics, controls, motion, sound and performance](game-feature-plan.md) |
| Renderer and quality settings | [Advanced graphics](advanced-graphics.md) · [Automatic settings](automatic-graphics.md) · [Proposed player-guided benchmark](in-game-graphics-benchmark.md) · [Simulator shadows](shadows.md) · [Standalone C++ shadows](native-shadows/README.md) · [Work packages and exits](native-shadows/work-packages.md) |
| Vehicle skins and liveries | [Skin quality contract](vehicle-skin-quality.md) · [Multi-file skins and part finishes](vehicle-skin-quality.md#one-skin-with-separate-texture-files) · [Sunlight, reflections and tinted glass](vehicle-skin-quality.md#sunlight-reflections-and-transparency) |
| Ray tracing | [Execution order and acceptance per task](ray-tracing-execution.md#start-here) · [VQ-RT engine modes, admission and qualification](optional-ray-tracing.md) · [VQ-RTL lighting, reflections and performance](ray-traced-realism.md) |
| Resolution and reconstruction | [Dynamic resolution](dynamic-resolution.md) · [AMD FSR](amd-fsr-completion.md) · [Apple MetalFX](apple-metalfx.md) |
| Club flight line and pit shelters | [Waiting airplane, helicopter bench, transport trolley and graphics options](parked-club-aircraft.md) |
| Sky and night lighting | [Ambient delivery order](../SCENERY-PLAN.md#native-sky-passes) · [Clouds and storms](sky-clouds-weather.md) · [Rainbows](solar-rainbows.md) · [Sun and glare](sun.md) · [Moon](moon.md) · [Aircraft lighting at night](night-flight-lighting.md) · [Ambient sky at night](ambient-night-lighting.md) |
| Vegetation, wildlife and imported fields | [Trees and forests](tree-forest-quality.md) · [Club Field hedge and verges](club-field-hedgerow/README.md) · [Grass layers](grass-quality.md) · [Ground surface realism rework](ground-surface-realism.md) · [Birds](birds-sky-life.md) · [Fireflies at dusk](fireflies.md) · [Ambient balloon](ambient-balloon.md) · [Distant airliner](ambient-airliner.md) · [Rare crossing](ambient-flyby.md) · [Phoenix flying sites](phoenix-scenery-import.md) |
| Smoke rendering | [Smoke qualification](../SMOKE-PLAN.md) · [October 2026 renderer design study](smoke-system-overhaul.md) |
| Sound | [Engine audio and mix qualification](audio-realism.md) · [Field ambience](field-ambience.md) |

## Performance and desktop delivery

| Work on | Open the relevant plan |
| --- | --- |
| Session cost and frame pacing | [Full-workload and visibility measurements](global-performance-visual-quality.md) · [GOD TEST benchmark](god-test.md) · [Robustness and agent reporting](god-test-robustness.md) · [Close passes, vehicle maneuvers and shadow checks](god-test-maneuvers.md) · [Stutter diagnostics](stutter-diagnostics.md) |
| Multicore performance | [Worker scheduling, render overlap and simulation ownership](multicore-performance.md) |
| Hardware qualification | [Intel UHD 630](low-end-gpu-performance.md) · [Apple Silicon performance](apple-silicon-performance.md) |
| Engine and simulation backend | [Godot upgrade](godot-4.8-upgrade.md) · [Native kernel qualification](native-kernel-roadmap.md) |
| CI, packaging and updates | [Release and CI efficiency](release-ci-efficiency.md) · [Linux distribution](linux-support-distribution.md) · [GitHub update discovery and updater design](github-updates.md) · [Installers for Windows, macOS and Linux](desktop-installers.md) |

## Shared tests and project services

| Work on | Open the relevant plan |
| --- | --- |
| Shared-host test execution | [Host admission and orchestration](agent-test-orchestrator.md) · [Queue resilience](mcp-queue-resilience.md) |
| Multi-host test routing | [Fleet execution](mcp-agent-fleet.md) · [PRIMIS Intel/Linux host](primis-intel-test-host.md) · [Fleet automation](test-fleet-autopilot.md) |
| Telemetry and website measurement | [Product telemetry, consent, data and verification](telemetry.md#task-navigation) · [Website analytics](website-analytics.md) |
