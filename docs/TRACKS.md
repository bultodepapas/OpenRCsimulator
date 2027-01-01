# Track ownership

Use the step family to find the source owner and the interface to coordinate before editing. The [task-specification index](plans/README.md) routes to contracts under `docs/plans/`. The [roadmap](../ROADMAP.md) sets priorities across tracks. A shared file can contain hooks owned by several tracks.

## Step-ID namespaces

Register a new track's prefix and source scope here. Carry an existing ID through implementation, tests and evidence. Use `<step>-R<n>` for repairs and qualify ambiguous visual IDs as `P51-V01` or `US-V01`. M1–M5 refer to the main flight milestones.

## Simulation, measurement and input

| Step family | Scope and source ownership | Interface owner to involve |
| --- | --- | --- |
| A–H, PT, VAL, DATA, PERC | [Main-line flight physics](STACK.md), `app/physics/`, `app/sim/`, `app/input/`, `app/main.gd` and physical validation fixtures | Aircraft owners supply installation data. Flight-session and model owners control accepted inputs and events. |
| SF | [Simulation kernel](STACK.md#boundaries-and-data-flow), `simulation.gd`, `vehicle_model.gd`, math, integration and shared contact/event protocols | Vehicle models own their laws. Simulation owns tick commit, checkpoint, publication and rollback. |
| NK | [Native evaluation and integration](../research/native-kernel/README.md), `app/sim/native/` and `research/native-kernel/` | SF and the installed vehicle model own reference behavior. DT owns package qualification. |
| ONE | [One vehicle runtime](plans/one-engine.md) coordinates session, activity, recording, input, powertrain bindings and native bridge migration. Since adoption on 2026-12-04, airframe steps own data, assets, generators and validation. The shared layer owns runtime policy. | SF owns the kernel and NK the native backend; each family owner keeps its laws and signs off its adoption. |
| FWU | [One physical baseline for every airplane](plans/fixed-wing-physics-unification.md): which shared laws each airplane must carry, the cross-aircraft adoption order and the [fleet ledger](../research/fixed-wing-unification/fleet_ledger.py) | The main-line physics track owns the laws, each airframe owner its generator and data, NK native parity, AS schema admission and ONE-2d/8f/9d the law-to-installation index and retirement. |
| FL, FT | [Flight logs and replay](FLIGHT-LOGGING.md), `tools/flight_log/`; [flight cards and pilots](../research/flight-test/README.md), `research/flight-test/` | Observe accepted session state. Send a handling defect to the aircraft or physics owner. |
| GP | [Ground contact](plans/advanced-ground-flight-physics.md), wheel state, terrain profiles and force tests | AS owns installation bindings, landscape owns surface geometry, CR consumes accepted contacts. |
| M5-W, M5-W-AUD, W-A/W-B, M5-ATM, M5-ATM-AUD | [Wind and atmosphere](WIND-ATMOSPHERE-REFERENCE.md), wind kernels, atmosphere, weather identity and fixtures | Session owns accepted weather, rendering reads it, engine and trim use density. |
| G2, EL, EL1e-STIK | [Coupled shaft](PROPULSION-CORE-PLAN.md), [electric powertrain](ELECTRIC-PROPULSION-PLAN.md), state/trace adapters and installation tests | BAT owns pack behavior. Airframe owners own generated installations. |
| BAT | [Battery behavior](plans/battery-realism.md), `app/physics/battery/`, generated `app/data/batteries/` and source fixtures | EL owns motor and ESC behavior, AE and aircraft owners own authoring and generated bindings. |
| NITRO, NITRO-2T, NITRO-4T, FUEL | [Glow engines](GLOW-ENGINES.md) and [fuel inventory and mass balance](FUEL-SYSTEM.md), glow profiles, fuel readers and reducers | Keep two-stroke and four-stroke installation evidence separate. Coordinate AS, G2, AV, AE and accepted audio observations. |
| D6-GP, F1/3/4/6-GP, UI-10/12/15-GP | [Controller support](plans/controller-support.md), input profiles, actions and diagnostics | UI owns menus. Flight sessions consume conditioned commands. |
| D6-JETI, F1/4/6-JETI, UI-15-JETI · D6-ETX, UI-15-ETX, HUD-ETX, F1/F4-ETX | [JETI](plans/jeti-support.md) and [EdgeTX](plans/edgetx-airplane-controls.md) recognition, mapping and tests | D6 owns input conditioning. UI/HUD own setup and instrument views. |
| D6-RADIO, HUD-RADIO, UI-15-RADIO, F4-RADIO | [Virtual transmitter firmware, menus and training](plans/radio-display-edgetx.md) | D6 owns the optional runtime and channel admission. HUD/UI own the display and menu focus. Desktop release owns package qualification. |
| UI-15-UX, D6-UX, D6-TRIM, D6-SRV, D6-SAV | [Setup flow](plans/controls-setup-ux.md), trim practice, [servo dynamics](plans/servo-dynamics.md) and [Savox installations](plans/savox-servos.md) | Input owns detection/bindings. Physics owns actuator laws. AE owns editable installations. |

## Aircraft and other vehicles

Airframe owners maintain their source pipeline, geometry, declared bindings and aircraft-specific tests. AS coordinates model bindings in the shared [aircraft presentation adapter](../app/render/airplane.gd) with rendering and the affected model owners. The [aircraft contract](AIRCRAFT_CONTRACT.md) governs shared schemas, units and node names. Use the [openrc-vehicles skill](../.agents/skills/openrc-vehicles/SKILL.md) to add or finish a vehicle of any family.

| Step family | Airframe or vehicle and source scope | Shared interfaces |
| --- | --- | --- |
| AS | [Aircraft standardization](plans/aircraft-standardization.md), shared modules, binding generators and conformance fixtures | Extend shared capabilities with the consumer and the affected airframe owners. |
| US, US-V | [Ugly Stik .60](UGLY-STIK-PLAN.md), `assets/aircraft/ugly-stik-60/` and `ugly_stik_*` model code | Supplies the Stik bindings to the presentation adapter. D-series aero, NITRO and EL own their laws. |
| EX | [Extra 300S .60](EXTRA-300-PLAN.md), `assets/aircraft/extra-300s-60/`, `extra_300s_*`, `research/extra-300/` | Propulsion, generated physics, catalog. |
| AS-VF / Extra 300 EP | [Source and generators](../research/extra-300-electric/README.md), `assets/aircraft/extra-300-electric/`, `app/aircraft/extra_300_electric_*`, `research/extra-300-electric/` | Shared aircraft contract, electric propulsion, wheel profiles, catalog and Workshop. |
| AS-VF / Impulso XL | [Model and generators](../assets/aircraft/impulso-xl/README.md), `app/aircraft/impulso_xl_*` | Shared v2 flight laws, 6S battery, rotating wheels, crash sections, Workshop and Home. |
| AS-VF / A-10 | [A-10 data and generator](../research/a10-thunderbolt/README.md), [model](../assets/aircraft/a10-thunderbolt/README.md), `app/aircraft/a10_*` | Two turbines as one resultant, flaps, retracts and finite fuel through the shared v2 laws. |
| SG | [Gliders](plans/glider-soaring.md), `research/glider-soaring/`, `app/vehicles/glider/`. The Soaring Trainer is in Home. The other steps remain open in the plan. | FWU, SF and FL own shared loads, launch and replay. |
| AS-VF / BG | [Big Gasser](plans/big-gasser.md), proposed 104-inch Extra derivative, installation data and flight cards | G2 and FUEL own the gasoline shaft and fuel, D6 owns controls, NK owns native parity, AUD and SM own sound and smoke. |
| MGS | [Mega Stick](plans/mega-stick.md), experimental aircraft from the owner's Ultra Stick Blender delivery | Source custody, export map, detail tiers and aircraft data. Shares the linkage solver with US, the enclosed-part tag with the Extra EP and the gasoline installation with BG; NK owns native parity. |
| XPL | [Anatomy exploration mode](plans/aircraft-exploration-mode.md), proposed exploded view, assembly film and system labs | Exploration pack format, isolated stage, labs and game layer. UI owns screen-stack rules; laws stay with their physics owners and are only read. |
| AS-VF / GTP | [Guaro3d Twin Porter integration](plans/guaro3d-twin-porter.md), `assets/aircraft/guaro3d-twin-porter/` | Experimental RC data, articulated model, equal-drive approximation, author credits and aircraft-specific verification; full repeated propulsors and physical validation remain separate. |
| AV | [Vantage Jet](AVANTI-S-PLAN.md), `assets/aircraft/avanti-s-a200/` and `avanti_s_*` | Turbine, finite fuel, retracts and flight controls. |
| P51, P51-V | [P-51D Mustang](P51-PLAN.md), `assets/aircraft/p51d-mustang-120/`, `p51d_*` and handling tests | Slipstream, fuel, contact and presentation. |
| TT | [Turbo Lumber Evolution](TIMBER-INTEGRATION-PLAN.md), `assets/aircraft/turbo-lumber-evolution/` and `timber_*` | Electric power, battery, controls and source delivery. |
| F4U | [F4U Corsair](F4U-PLAN.md), `assets/aircraft/f4u-corsair-250/` and `research/f4u-corsair/` | AS bindings, propulsion, flaps and retracts. |
| X8 | [MoonRunner X99](X8-PLAN.md), `assets/aircraft/skywalker-x8/` and `research/skywalker-x8/` | AS elevons, tailless aero and pusher propulsion. |
| HELI | [Helicopter guide](HELICOPTER.md) and [plan](plans/helicopter.md), `app/physics/rotorcraft/`, family session, recorder, schema and tests | SF, ground, input and model owners. |
| DR | [Multirotor flight and racing](plans/drone-racing.md), `app/physics/multirotor/`, `app/sim/multirotor/`, `app/sim/race/`, `app/vehicles/multirotor/` | SF sampled-event protocol, EL/BAT, controller, camera and UI. |
| RCV | [RC trucks and courses](plans/rc-monster-truck.md), [Névé 360 Trail](plans/rc-tracked-groomer.md), `app/physics/ground_vehicle/`, `app/sim/ground_vehicle/`, `app/vehicles/ground/` | GP/SF contact and state, UI routes and landscape material. |
| RCB | [RC speedboat](plans/rc-speedboat.md), hull, propulsion, boat activity and buoy courses | ONE/SF runtime, NK native parity, L lake, UI controls and presentation. |
| AS-VF / FLP | [Heron 110 floatplane](plans/floatplane.md), experimental aircraft generator, twin floats, three installations, lake starts and flight cards | AS/FWU aircraft data and laws, L/RCB water, GP/CR impacts, SF/NK integration, FUEL/G2/EL/BAT power, UI/CAM lakeside pilot. |
| BL | [RC airship](plans/rc-airship.md), `app/physics/airship/`, `app/sim/airship/`, `app/vehicles/airship/` | SF, airframe data, atmosphere, power, contact and session controls. |

## Flight features and authoring

| Step family | Scope and source ownership | Shared interfaces |
| --- | --- | --- |
| UI, UI-FS | [Product shell](MENU-PLAN.md), `app/app_root.gd`, `app/ui/`, preferences and i18n; [flight statistics](FLIGHT-STATISTICS.md) in `app/statistics/` | Sessions own holds and flight/contact facts. DT owns display and package behavior. |
| AE | [Aircraft Workshop](AIRCRAFT-WORKSHOP.md), `app/workshop/`, Workshop UI, previews and data | AS and aircraft owners own capabilities/bindings. Flight owns trial admission. |
| AC, AC-CV, AC-PX, AC-FS, IAQ | [Creator and shared qualification](plans/aircraft-creator.md), `app/workshop/creator/`, Creator data and UI. [ClearView](../site/clearview-import-en.md), [Phoenix](plans/phoenix-aircraft-import.md), [Flight Simulator design](plans/flight-simulator-aircraft-import.md) and [cross-provider quality](plans/imported-aircraft-quality.md) | Adapters own their formats. AE owns trials and storage, physics owns flight admission, authors retain rights to assets. |
| NR, EM | [Natural Random](plans/natural-random-flight.md) in `app/scenarios/` and [emergency practice](plans/failure-mode.md) in `app/failures/` | UI owns briefing/preferences. Weather, actuators, propulsion and session owners retain their laws. |
| AFC | [AI companion use](AI-FLIGHT-COMPANIONS.md), [runtime contracts](COMPANION-ARCHITECTURE.md), `app/ai/companions/` and companion controls | Aircraft/SF own vehicle sessions. Scenery, collision, audio and UI own their consumers. |
| CR | [Crash handling](CRASH-DAMAGE-PLAN.md), `app/render/crash/`; [repair estimates](plans/crash-damage-economics.md), `app/economy/`, `app/data/economy/` | Contact owns physical outcomes. AS/AE own bindings and saved builds. UI and audio consume incident data. |
| CAM, HUD, LENS | [Cameras](plans/camera-views.md), [overlays](plans/flight-overlays.md) and [lens effects](plans/lens-screen-effects.md) in their respective `app/render/` subtrees | Coordinate session/main hooks, crash events, audio listener, menus and HUD settings. |
| CAM-FPV | [Universal FPV, gimbals and OSD](plans/universal-fpv.md), `app/render/camera/fpv_*.gd`, activity adapters and focused FPV tests | CAM/DR own camera writers; AS owns mounts and cockpit geometry; HUD/UI/input own interaction and instruments; NK/DT own optional native packaging. |
| TPD | [Toy parachutes](plans/toy-parachute-drop.md) in `app/accessories/parachute/`, their drawing in `app/render/toy_parachute_*.gd`, Blender generator, Home card and Workshop panel | Reads accepted session state; optional Realism adds one force. UI owns Home, AS seats and airplane loads, AE saved builds, NK the native library, FW light allocation and SC collision shapes. |

## Graphics, world and sound

| Step family | Scope and source ownership | Shared interfaces |
| --- | --- | --- |
| VQ, VQ-04b-S, VQ-07, VQ-RT, VQ-RTL | [Renderer and quality](VISUAL-QUALITY-PLAN.md), [shadows](plans/shadows.md), [standalone C++ shadows](plans/native-shadows/README.md), [advanced graphics](plans/advanced-graphics.md), [automatic settings](plans/automatic-graphics.md), [ray tracing and realism](plans/optional-ray-tracing.md) | UI owns player choices, DT/GDU own platform/engine behavior, PT owns measurement. |
| L, LU, L-PX | [Landscape and integration](LANDSCAPE-PLAN.md), terrain, water, vegetation, `app/render/landscape_upgrade/`; [bundled landscapes and imported Phoenix sites](LANDSCAPES.md) in `app/landscapes/` | Coordinate field/terrain contacts with GP and vehicle owners, selection with UI, site visuals with FW/SC. |
| LGT, TOD | [Dynamic lighting](plans/dynamic-lighting.md): light units, exposure, tone curve, sun-to-sky balance, fill light and time of day, in `world.gd`, `sky_state.gd`, `time_of_day_lighting.gd` and `atmosphere.gd` under `app/render/` | FW owns the world composer and local lights. VQ owns renderers, shadows and ray tracing. Vehicle owners supply lamp data. |
| FW, FW-MOON, SUN | [Field world](FIELD-WORLD-PLAN.md), [sun](plans/sun.md), [moon](plans/moon.md) and [local lights](plans/local-lights.md), `app/render/world/` and `app/environment/` | Weather and the session clock supply observations. UI owns settings and saved state. |
| FW-RGB | [Aircraft lighting](AIRCRAFT-LIGHTING.md) in `app/render/lighting/` | Aircraft owners supply anchors, AE owns customization, FW owns scene-light allocation. |
| SC, SC-HUM, SC-BIRD | [Scenery and field life](SCENERY-PLAN.md), `app/scenery/`, source assets, scenery tooling and tests | Landscape, collision, world rendering and companions own their interfaces. |
| AUD, G3b | [Flight audio](AUDIO-PLAN.md), [field ambience and AUD-17 recordings](plans/field-ambience.md), `app/audio/`, source recordings, soundscape assets and `tools/audio/` | Read accepted observations. Aircraft owners supply installation identity. |
| SM | [Smoke](SMOKE.md), `app/render/smoke/`, profile contracts and `tools/smoke/` | AS owns outlets, AE owns customization, M5 owns wind and FUEL owns physical fluid stores. |

## Tools, platforms and project services

| Step family | Scope and source ownership | Shared interfaces |
| --- | --- | --- |
| GOD, PT1h-R15 | [Session benchmark task](plans/god-test.md) and [commands](../tools/godtest/README.md) in `tools/godtest/` and [stutter capture](../tools/debug/README.md) in `app/debug/` and `tools/debug/` | PT/VQ/DT own timing definitions and device evidence. Flight, UI and scenery retain their behaviors. |
| DX, TQ, TQ-05-F, TQ-06-P, TQ-07-A…H | [Tool guidance](tools/README.md) in `docs/tools/` and repository skill folders; [queue operation and admission](../tools/testqueue/README.md), [test fleet plan (TQ-01…07)](plans/test-fleet.md) in `tools/testqueue/` | Individual tools own commands. Test queue owns admission, session recovery and fleet evidence. CI owns workflow policy. |
| DT, DT-INS, DT-UPD, DT-LNX, DT-MAC | [Desktop delivery](DESKTOP-DELIVERY-PLAN.md), [Installers and portable updates](plans/desktop-installers.md), [GitHub updates](plans/github-updates.md), [Linux distribution](plans/linux-support-distribution.md), [Apple qualification](plans/apple-silicon-performance.md) and `tools/release/` | Export/CI owns packages, UI owns presentation, NK/SF/FL own backend and replay identity, VQ owns renderer behavior. |
| GDU | [Engine upgrades](plans/godot-4.8-upgrade.md), engine/template pin scripts, CI engine pins and engine-upgrade research | DT/PT own release qualification and performance measurement. |
| PT1, PT1-CI, v* tags | [Releases](releases/), build identities, `.github/workflows/`, `tools/ci/`, `app/test.sh`, `app/capture.sh` | DT owns promotion/provenance. Native, numerical and visual owners define their checks. |
| TELEM | [Telemetry](plans/telemetry.md), `app/telemetry/`, `services/telemetry/`, `tools/telemetry/` | UI owns consent, sessions own lifecycle, PT/VQ own metric meaning, operator owns publication. |
| WEB, TRA | [Public website](../site/README.md) in `site/` and [trailer production](../tools/trailer/README.md) in `tools/trailer/` | WEB owns publication. Release owners control build identity. Camera, vehicle and model tracks own source behavior. |

## Proposed work

These IDs identify design work. The [proposal index](plans/README.md#proposed-features) lists the first checks. Existing tracks continue to own shipped behavior.

| Proposal | Owner and dependencies |
| --- | --- |
| [AND-00…07](plans/android.md) | Android phone and tablet delivery. DT owns exports and updates, NK and FL own native qualification and replay, D6 and UI own touch and recovery, VQ and PT own rendering and device measurements. |
| [RCV-33](plans/rc-surface-interaction/README.md) | RCV owns contact, soil and vehicle deposits. L owns terrain and grass, SF and NK own transactions and native parity, VQ and UI own quality and settings. |
| [X-PERC-9](plans/virtual-reality.md) | CAM owns the experimental VR pilot station. VQ checks stereo and pacing, input and UI own transmitter recovery, SF owns pause, AUD owns the listener and DT owns target packages. |
| [A120](plans/aeris-120-3d-gas.md) | Aircraft authors own installations and binding data. FWU, SF and FL own shared loads, launch and replay. |
| [EDF](plans/edf-propulsion.md) | Propulsion with AV, BAT and NK for the fan installation, electrical load and backend parity. [Afterburner](plans/jet-afterburner.md) has separate local design steps. |
| [MP](plans/multiplayer.md) and [MP-PUB](plans/multiplayer/README.md) | Alternative scopes for network play. SF owns accepted state, UI owns joining and leaving, and DT owns deployment and offline fallback. |
| [D6-HH](plans/handheld-controller-automation.md) | Input and UI own handheld detection, mappings and recovery. |
| [UI-FS-07](plans/aircraft-achievements.md) and [AE-24e](plans/sponsor-decal-workshop.md) | Statistics owns awards. Workshop and aircraft authors own appearance, fit and asset provenance. |
| [FW-RGB-19](plans/wingtip-sparks.md) and [SC-PHOTO](plans/photorealistic-flying-sites.md) | Field World owns lighting. Scenery owns site alignment with camera and contact owners. VQ qualifies both on target devices. |
