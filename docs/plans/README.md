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
| Other vehicle families | [Helicopter flight admission](helicopter.md) · [FPV racing quad](drone-racing.md) · [RC truck and courses](rc-monster-truck.md) · [Névé 360 Trail](rc-tracked-groomer.md) · [Native truck dynamics](rc-native-dynamics.md) · [RC car performance](rc-car-performance.md) · [RC blimp](rc-airship.md) · [RC speedboat](rc-speedboat.md) |

## Aircraft authoring and import

| Work on | Open the relevant plan |
| --- | --- |
| Aircraft data and Workshop builds | [Aircraft standardization and bindings](aircraft-standardization.md) · [Workshop editing and trial flights](aircraft-editor.md) |
| Big Gasser | [Experimental 104-inch Extra 300 with GP123-class power, controls and flight tests](big-gasser.md) |
| Heron 110 floatplane (experimental) | [Flight controls, three power options, shared water fixes and Blender stages](floatplane.md) |
| Mega Stick (experimental) | [Experimental ultra-detailed aircraft: reduction tiers, working linkages, fuel level and variants](mega-stick.md) · [Anatomy: exploded view, assembly film and system labs](aircraft-exploration-mode.md) |
| Guaro3d Twin Porter | [Current aircraft and flight-realism steps GTP-08…14](guaro3d-twin-porter.md) |
| Source-model import | [Creator and ClearView](aircraft-creator.md) · [Phoenix aircraft](phoenix-aircraft-import.md) and its [format contracts](phoenix-aircraft-import/contracts.md) · [Quality across import formats](imported-aircraft-quality.md) |
| Proposed Flight Simulator import | [Conversion architecture and work packages](flight-simulator-aircraft-import.md) · [Player wizard and editing](flight-simulator-import-wizard.md) · [Qualification milestones, budgets and contingencies](flight-simulator-import-milestones.md) |

## Controls, activities and menus

| Work on | Open the relevant plan |
| --- | --- |
| Controller behavior and setup | [Shared input and device qualification](controller-support.md) · [Setup and calibration interface](controls-setup-ux.md) · [Physical EdgeTX controls](edgetx-airplane-controls.md) · [EdgeTX firmware menus and trainer](radio-display-edgetx.md) · [JETI](jeti-support.md) |
| Practice and flight records | [Natural Random scenarios](natural-random-flight.md) · [Emergency practice](failure-mode.md) · [AI companions](ai-flight-companions.md) · [Flight statistics](flight-statistics.md) |
| In-flight toys | [Toy parachutes](toy-parachute-drop.md) · [Rocket and bomb improvements](toy-fireworks.md) |
| Views and instruments | [Camera views](camera-views.md) · [FPV mounts, gimbals and OSD](universal-fpv.md) · [Flight overlays](flight-overlays.md) · [Selectable transmitter faceplates](transmitter-faceplates.md) · [Rain, impact and grime on the lens](lens-screen-effects.md) |
| Menus and transitions | [Menu redesign](menu-redesign.md) · [Cinematic Home camera and optimization](home-showcase.md) · [Menu and paused-flight performance](menu-performance.md) · [Fast vehicle and skin switching on Home](instant-home-vehicle-switching.md) · [Home-to-flight loading, feedback and timing](home-to-flight-loading.md) |

## Graphics, landscapes and sound

| Work on | Open the relevant plan |
| --- | --- |
| Graphics moonshot | [Visual impact, return on effort and the Club flight comparison](graphics-moonshot.md) |
| Game feature planning | [One-by-one comparisons for graphics, controls, motion, sound and performance](game-feature-plan.md) |
| Renderer and quality settings | [Advanced graphics](advanced-graphics.md) · [Automatic settings](automatic-graphics.md) · [Proposed player-guided benchmark](in-game-graphics-benchmark.md) · [Simulator shadows](shadows.md) · [Standalone C++ shadows](native-shadows/README.md) · [Work packages and exits](native-shadows/work-packages.md) |
| Vehicle skins and liveries | [Skin quality contract](vehicle-skin-quality.md) · [Multi-file skins and part finishes](vehicle-skin-quality.md#one-skin-with-separate-texture-files) · [Sunlight, reflections and tinted glass](vehicle-skin-quality.md#sunlight-reflections-and-transparency) |
| Ray tracing | [NVIDIA experiment, implementation, delivery phases and later realism work](optional-ray-tracing.md) · [Evidence by step](../research/README.md#ray-tracing) |
| Resolution and reconstruction | [Dynamic resolution](dynamic-resolution.md) · [AMD FSR](amd-fsr-completion.md) · [Apple MetalFX](apple-metalfx.md) |
| Club flight line and pit shelters | [Waiting airplane, helicopter bench, transport trolley and graphics options](parked-club-aircraft.md) |
| Dynamic lighting | [Phases, order and acceptance](dynamic-lighting.md) · [Local lights and light budget](local-lights.md) · [Current behavior](../LIGHTING.md) |
| Sky and night lighting | [Ambient delivery order](../SCENERY-PLAN.md#native-sky-passes) · [Clouds and storms](sky-clouds-weather.md) · [Rainbows](solar-rainbows.md) · [Sun and glare](sun.md) · [Moon](moon.md) · [Aircraft lighting at night](night-flight-lighting.md) · [Ambient sky at night](ambient-night-lighting.md) |
| Vegetation, wildlife and imported fields | [Trees and forests](tree-forest-quality.md) · [Club property: boundary, entrance and farmland](club-property/README.md) · [Earlier north hedge and verges](club-field-hedgerow/README.md) · [Grass layers](grass-quality.md) · [Ground surface realism rework](ground-surface-realism.md) · [Birds](birds-sky-life.md) · [Fireflies at dusk](fireflies.md) · [Ambient balloon](ambient-balloon.md) · [Distant airliner](ambient-airliner.md) · [Rare crossing](ambient-flyby.md) · [Phoenix flying sites](phoenix-scenery-import.md) |
| Smoke rendering | [Smoke qualification](../SMOKE-PLAN.md) · [October 2026 renderer design study](../research/smoke-renderer-choices-2026-10-20.md) |
| Sound | [Engine audio and mix qualification](audio-realism.md) · [Field ambience](field-ambience.md) |

## Performance and desktop delivery

| Work on | Open the relevant plan |
| --- | --- |
| Session cost and frame pacing | [Full-workload and visibility measurements](global-performance-visual-quality.md) · [1080p graphics priorities and measurements](graphics-performance-1080p.md) · [GOD TEST benchmark, maneuvers and reporting](god-test.md) · [Stutter diagnostics](stutter-diagnostics.md) |
| Multicore performance | [Worker scheduling, render overlap and simulation ownership](multicore-performance.md) |
| Hardware qualification | [Intel UHD 630](low-end-gpu-performance.md) · [Apple Silicon performance](apple-silicon-performance.md) |
| Engine and simulation backend | [Godot upgrade](godot-4.8-upgrade.md) · [Native kernel qualification](native-kernel-roadmap.md) |
| CI, packaging and updates | [Release and CI efficiency](release-ci-efficiency.md) · [Linux distribution](linux-support-distribution.md) · [GitHub update discovery and updater design](github-updates.md) · [Installers for Windows, macOS and Linux](desktop-installers.md) |

## Shared tests and project services

| Work on | Open the relevant plan |
| --- | --- |
| Test queue and hosts | [Queue resilience, multi-host routing, PRIMIS and fleet automation](test-fleet.md) |
| Telemetry and website measurement | [Product telemetry, consent, data and verification](telemetry.md#task-navigation) · [Website analytics](website-analytics.md) |

## Proposed features

These designs have no delivery date. Start with the question in the last column. The source reviews, provider assumptions and measurements in each proposal describe its original revision. Use the [track registry](../TRACKS.md#proposed-work) to find the current owner. The [branch review](../research/branch-integration-2026-12-27.md) also covers fixes, prototypes and experiments that remain outside the game.

| Area | Design and tests | First decision or check |
| --- | --- | --- |
| Android | [AND-00…07 · Phones and tablets](android.md) · [Distribution research](../research/android-delivery-2027-01-01.md) | Build an ARM64 preview on every PC release tag. Verify both installs, then fly the Ugly Stik at Club Field on a phone. |
| Ground vehicles | [RCV-33 · Mud, tire tracks and deformable ground](rc-surface-interaction/README.md) | Trace one loaded wheel from a muddy strip across grass and into water. Prove accepted contacts and local wash before changing support or grip. |
| Virtual reality | [Experimental VR from the pilot station](virtual-reality.md) | Fly one Stik at Club Field through a simulated OpenXR runtime. Keep headset compatibility and comfort open until pilots test real devices. |
| Aircraft | [AERIS-120](aeris-120-3d-gas.md) · [Reference kit](../../research/aeris-120/README.md) | Establish asset rights and measurements. Compare the proposed installation with [Big Gasser](big-gasser.md) before creating another 3D aerobat. |
| Soaring | [Launch, thermal flight and tow](glider-soaring.md) · [AI tow mission](glider-soaring/10-ai-aerotow.md) · [Blender modeling](glider-soaring/09-blender-modeling.md) · [Acceptance scenarios](glider-soaring/07-acceptance-scenarios.md) | Admit a power-free airframe and verify a still-air glide before adding lift, launch equipment or a second aircraft. |
| Jet power | [Electric ducted fan](edf-propulsion.md) · [Planning calculations](../../research/edf-propulsion/README.md) · [Afterburner](jet-afterburner.md) | Keep the existing turbine as a control. EDF needs its own fan map and battery load. An exhaust effect provides no evidence of increased thrust. |
| Multiplayer | [Public airshow](multiplayer/README.md) · [Private LAN alternative](multiplayer.md) · [LAN protocol](multiplayer-protocol.md) · [Comparison](multiplayer/history.md) | [Play experimental multiplayer for up to four pilots](../../services/multiplayer/PLAY.md) · [Cross-machine results and release limits](../research/multiplayer-2026-12-27.md#standalone-preview-and-release-review) |
| Input | [Handheld controls](handheld-controller-automation.md) · [Acceptance matrix](handheld-controller-acceptance.md) | Test initial detection, disconnect and reconnect on real devices. Preserve existing transmitter profiles and explicit mappings. |
| Statistics | [Achievements](aircraft-achievements.md) · [Earned finishes](earned-aircraft-finishes.md) · [Aircraft effects](aircraft-effects.md) | Recheck save recovery and duplicate landing counts under [UI-FS](flight-statistics.md) before awarding a finish. Validate unlocks separately from rendering. |
| Workshop | [Sponsor decals](sponsor-decal-workshop.md) | Prove placement and undo on an original test mark. Clear distribution rights before bundling any brand artwork. |
| Night flight | [Wingtip sparks](wingtip-sparks.md) · [Qualification](wingtip-sparks/qualification.md) | Test readability on Stik and Extra, reduced flashes, pause and disabled cost against [aircraft lighting](night-flight-lighting.md). |
| Scenery | [Photographic and hybrid sites](photorealistic-flying-sites.md) | Verify capture rights, camera limits and alignment between visible ground and contact geometry at one site. |
