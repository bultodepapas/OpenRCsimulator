# Where each piece of flight physics is implemented and where it runs, 17 December 2026

Read-only code audit of `main` (HEAD `e7fd362f9` when reading began) plus the uncommitted tree of that moment. Linux checkout; Windows and macOS rows come from code and recorded evidence, not from runs. Nothing was built or flown. Claims I could not confirm in code say "unverified". Existing plans own the work: [ONE](../../plans/one-engine.md) ([physics](../../plans/one-engine-physics.md), [propulsion](../../plans/one-engine-propulsion.md), [qualification](../../plans/one-engine-qualification.md)), [NK roadmap](../../plans/native-kernel-roadmap.md), [FWU](../../plans/fixed-wing-physics-unification.md). Backend policy: [STACK](../../STACK.md#native-backend-policy), [native guide](../../../research/native-kernel/README.md#normal-flight-backend-selection).

## Summary for the owner

1. A normal Windows or Linux x86_64 flight asks for the C++ kernel by default (`app/main.gd:3847`). When the kernel is admitted it evaluates the aerodynamic, propeller, wake, wheel, hull, engine, fuel and battery laws and integrates the whole 240 Hz tick (RK4, substeps, events).
2. Every one of those laws also exists in GDScript. The GDScript copy is the specification and the fallback. It flies instead of C++ whenever native is refused: macOS release builds, Workshop/Creator trials, RC-circuit terrain, the servo law, an unsupported weather or start, or a stale native library.
3. Right now this Linux checkout is stale: 10 of the 148 files the library pins differ from the working tree, so a flight started here today runs GDScript. Only an engine warning and the debug bridge say so.
4. Some physics has no C++ at all: the aircraft loader and its derived laws, the start trim, the runway-start solver, pilot input conditioning, surface-deflection mapping, crash and contact resolution (C++ only proves "no contact"), checkpoint and rollback, and the ESC supervisor.
5. Even in a native flight the kernel calls back into GDScript each tick (contact step, ESC supervisor, event transitions). The last recorded split puts GDScript callbacks at 24-128 us against 30-61 us of kernel time per tick (NK-10, Windows, 2026-12-03).
6. Godot's own physics engine does not touch flight. Godot supplies the 240 Hz clock, the math library and the random generator that the kernel reproduces. After a crash, Godot rigid bodies animate debris, for presentation only.
7. Packaged Windows and Linux releases always carry a verified kernel. The universal macOS release flies GDScript.
8. Gap 1: the start path and loader are GDScript-only, and two of the defects found today (start trim, wake downwash) lived there.
9. Gap 2: native is silently refused in many configurations and the player sees no notice, although the owner requires one.
10. Gap 3: the per-tick GDScript around the kernel (input, deflections, contact resolution, callbacks) is still about half of a native tick.

## 1. One 240 Hz tick of a fixed-wing airplane

Backend for a normal flight: `main.gd:706` requests `str(args.get("physics-backend","native"))` unless a Creator trial pins reference (`main.gd:3847`) or a scripted/trace/capture harness runs. Windows/Linux x86_64: any admitted session (`native_stage.gd:1297`). macOS: `automatic_native_macos = OS.get_name()=="macOS" and arm64 and not experimental opt-in and not companion_config.enabled` (`main.gd:701`) plus the screened stock domain (`native_macos_domain.gd:161`); the universal release uses reference. "Both" means C++ runs when admitted and GDScript otherwise. Gate names are in `build.py:197`; `t:` names an `app/tests` script outside the receipt roster.

| # | Step | GDScript (file:function) | C++ (src/) | Gate | Notes and fallback |
| --- | --- | --- | --- | --- | --- |
| 1 | Clock and order | `simulation.gd:_physics_process`, `flight_session.gd:3255`; Godot runs both at 240 Hz (`project.godot:54`) | none | trajectory | Godot's scheduler, 12 catch-up ticks. Session runs before the `Simulation` child. |
| 2 | Pilot input, calibration, expo, rates, trims | `flight_session.gd:3255,5308 flown_commands`, `input/commands.gd` | none | none | Per tick, GDScript only. Conditioning is outside replay (`FLIGHT-LOGGING.md`). |
| 3 | Pre-tick guards: hull/terminal, gear collapse, prop strike | `flight_session.gd:3303,3605,3503` | `nk_contact_reach`, kernel `hull_guard`, `guard_collapsed`, `prop_strike_clear` | t:`native_ground_guard`, `native_pretick_share` | Native answers only when it proves "quiet"; else GDScript decides. |
| 4 | Failures, out-of-trim rigging | `flight_session.gd:28,89`, `app/failures` | none | none | Active failures force the GDScript pre-step (`flight_session.gd:6744`). |
| 5 | Pre-step: flap travel, rpm lag, servo rate limit, wheel anchors, downwash lag, gear actuator, OU gust | `flight_session.gd:6897 _pre_step` | `nk_pre_step.hpp` | t:`native_pre_step` | Reproduces Godot PCG32 in integers. Refuses on failures, pending resets, RC track. |
| 6 | Sampled shaft and turbine rpm | `propulsion.gd shaft_step`, `turbine.gd spool_step` via `_pre_step` | none (`rpm_turbine`, `rpm_shaft` refuse) | none | Prescribed split routes only. |
| 7 | Servo dynamics beyond rate limit | `servo_interval_flight.gd`, `slew_trajectory.gd`, `control_actuators.gd` | none | none | `flight_session.gd:804` refuses native; reference must be explicit. Plan D6-SRV. |
| 8 | Surface deflections (differential, hinge map, trim offsets) | `flight_session.gd:6523 _deflections`, `aero.gd:41` | receives packed result | t:`native_control_packet` | GDScript each tick; cache keyed on servo values. |
| 9 | Atmosphere, steady wind, gusts, OU | `wind_field.gd`, `atmosphere.gd`, `wind_turbulence.gd`, `environment.gd` | `nk_weather.hpp` | weather, weather_stage | Provider and layout checks refuse non-built-in sources. |
| 10 | Spatial wind, thermals, aircraft point flow | `wind_spatial_field.gd`, `wind_thermal_field.gd`, `wind_aircraft_flow.gd` | `nk_spatial_weather`, `nk_wake_spatial_flow/aero` | wake_spatial, weather_stage | Spatial continuation law included. |
| 11 | Aero: oracle, strip law, blend, ground effect, body terms, flaps, polar, tail | `aero.gd:1025 loads`, `dynamics.gd:87`, `ground_effect.gd`, `flaps.gd`, `wing_polar.gd` | `nk_aero.hpp` | stage_oracle, trajectory | `Aero.LOADS_LAW` must equal the kernel's. |
| 12 | Propulsion, prescribed (legacy rpm, turbine, shaft split/coupled) | `propulsion.gd`, `turbine.gd`, `flight_session.gd:5669 _turbine_evaluate` | `nk_prop`, `nk_prescribed_stage`, `nk_liquid_propulsion` | propeller, prescribed_stage | |
| 13 | Propulsion, finite glow 2T/4T | `glow/*.gd`, `glow/flight.gd` | `nk_glow_*` (9 headers) | glow, glow_stage | Stopped-engine runway/gusty cases end in documented runtime refusals. |
| 14 | Propulsion, finite liquid gas and turbine | `liquid_fuel.gd`, `liquid_fuel_flight.gd`, `turbine.gd` | `nk_liquid_*` | liquid, liquid_stage | |
| 15 | Propulsion, electric motor, ESC, pack | `electric_motor.gd`, `electric_supply.gd`, `battery/pack_ecm.gd`, `flight_session.gd:6053 _coupled_response` | `nk_electric*`, `nk_battery`, `nk_pack_ecm` | electric, electric_stage | ESC supervisor `esc_supervisor.gd` stays GDScript; C++ calls `_supervise_pack` (`nk_kernel.cpp:4256`). |
| 16 | Propeller side terms (normal force, P-factor, hub force) | `propulsion.gd`, `swirl_loads.gd` | `nk_prop`, `nk_wake` | electric_propeller_terms | |
| 17 | Slipstream and wake (segmented, transported, wing wake) | `slipstream.gd`, `wash_transport.gd`, `aero.gd wing_wake_velocity` | `nk_wake`, `nk_wake_binding` | wake, wake_spatial | Native wake is in the pre-step only when the guard admits it (`flight_session.gd:6740`). |
| 18 | Wheels, tyres, anchors, terrain, lake bed | `ground_wheels.gd`, `ground_terrain.gd`, `lake_surface.gd`, `ground_contact.gd` | `nk_wheels`, `nk_terrain`, `nk_legacy_ground` | gear, legacy_ground | |
| 19 | Soft hull, airframe friction, retractable drag | `hull_contact.gd`, `retractable_gear.gd` | `nk_hull`, `nk_retractable`, `nk_gear_binding` | gear, stage_oracle | |
| 20 | Mass, CG, inertia with burn | `mass_inventory.gd`, `fixed_datum_body.gd`, `glow/fuel_mass.gd` | `nk_liquid_mass`, `nk_glow_mass` | liquid_stage, glow_stage | Electric and prescribed mass is constant. |
| 21 | Rigid body, RK4, substeps | `simulation.gd:483`, `rigid_body.gd`, `integrator.gd`, `flight_session.gd:6580` | `nk_tick`, `nk_substeps` | trajectory, t:`native_substeps` | Whole tick only if `_native_integrator()` passes (see below). |
| 22 | Resource events (fuel out, pack cut-off, glow) | `event_step.gd`, `event_bracket.gd`, `resource_event_step.gd`, `electric_*step.gd` | `nk_tick.hpp` | electric_stage, glow_stage, liquid_stage | Transitions are GDScript owner callbacks. |
| 23 | Crash, scenery, lake and ground contact resolution | `flight_session.gd:4077 _resolve_collision_step`, `scenery_collision.gd`, `lake_collision.gd`, `impact_snapshot.gd` | `nk_contact_reach` proves "clear" only | t:`native_clear_contact`, `native_contact_reach` | Any real contact is resolved in GDScript. |
| 24 | RC-track crossing | `rc_track_crossing.gd`, `flight_session.gd:4692` | none | none | `flight_session.gd:812` refuses native for the whole flight. |
| 25 | Checkpoint, rollback, fault | `simulation.gd:1021,1091`, `flight_session.gd:7467,7699` | none (backend identity only) | t:`native_replay`, trajectory faults | Envelope `openrc-flight-checkpoint v14`. |
| 26 | Publication to rendering, HUD, audio, log | `simulation.gd:718 _commit_step`, `flight_session.gd:2642`, `flight_log.gd`, `render/frames.gd` | endpoint rows (`nk_audio_rows`, `nk_stats_*`, kernel `endpoint_*`) | t:`native_endpoint_*` | Orchestration is GDScript. |

Counts: 26 steps; 8 GDScript only (1, 2, 4, 6, 7, 8, 24, 25); 18 with both implementations; 0 C++ only. Steps 3, 15, 22, 23 and 26 call or fall back to GDScript even when native is installed.

**Whole-tick eligibility** (`simulation.gd:740`): native integrates only if the model has a continuous block, uses the legacy callback protocol, has no interval/endpoint protocol, its step policy is `_electric_step` or `step`, and its stage is the kernel's unwrapped `stage`. Otherwise native supplies loads and GDScript integrates. Which stock airplanes lack a continuous block: unverified.

### Refusals and stale state that move a flight to GDScript

Every row below leaves `stage_backend_error` set and the session on the reference. The classifier `native_fallback.gd` labels it `native`, `selected`, `domain`, `stale` or `missing`. A mid-flight guard failure is not a fallback: it pauses with a fault.

| Where | Reason (abridged) | Trigger |
| --- | --- | --- |
| `flight_session.gd:771-815` | "stage backend must be native or gdscript_reference and selected before setup"; "servo law requires an explicit gdscript_reference backend"; "pending configuration requires reset"; "native stage does not model the RC circuit terrain" | Late request; `ServoFlight` aircraft; pending weather/shaft reset; any RC track |
| `native_stage.gd:_load_library` | "Linux/Windows x86_64 or experimental macOS ARM64 source only"; "library not installed"; "receipt is malformed or for another backend version or ABI"; "requires the exact verified Godot executable"; "descriptor differs"; "binary does not match its receipt"; "loaded before verification"; "failed to load"; "class is missing"; "identity does not match its receipt" | Any other CPU/OS; no library; wrong engine hash; edited descriptor; wrong binary |
| `native_stage.gd:1610 _source_error` | "mirrored source differs from the verified native build: <path>"; "receipt lists no mirrored sources" | Any of 148 pinned files differs from the receipt (first differing path is named) |
| `native_stage.gd:410 prepare` | "no committed aircraft and simulation"; "native contract differs from the loaded application"; "unsupported session owner"; "native stage refused: <C++ error>"; "native preparation identity changed before installation" | Wrong session class; law or ABI mismatch; decoder refusal |
| macOS (`native_stage.gd:410-470`, `native_macos_*.gd`) | "supports experimental fixed-wing sessions only"; "requires an Apple Silicon app session or explicit research opt-in"; "Mac native default requires the stock production trim profile"; "...differs from the loaded receipt"; 9 domain refusals ("custom flight configuration is outside the screened stock scope", "custom spawn...", "field or lake differs...") | Helicopter, Workshop, custom start, custom field or fuel fill, any change after tick 0 |
| `native_configuration.gd:85-123` | "unsupported prescribed source"; "unregistered native stage config builder"; "pending shaft or mismatched reference stage owner"; "mismatched reference split callback owner"; "incomplete config"; "config, gravity or inertia differs from its live source" | Unrecognised propulsion route; wrapped or overridden session callbacks |
| `weather_adapter.gd:36-82`, `native_weather.gd:82-99` | 15 reasons: provider is not built-in, turbulence callback differs, pending weather, invalid tick, spatial provider or thermal differs, values differ from validated config | Custom weather or environment objects |
| `helicopter_stage_adapter.gd`, `weather_adapter.gd:108-130` | 6 + 6 reasons: "helicopter weather requires uniform wind and no turbulence callback", invalid lake identity | Helicopter only |
| C++ `nk_kernel.cpp:721 decode_stage` | "multiple stage source families"; "capability flag missing/unsupported session capability: <flag>"; "invalid prepared electric/glow/liquid source"; snapshot-differs refusals (`nk_stage_snapshot.hpp`); 87 `fail()` sites | Unknown keys (D6), resource budgets, data the port does not know |
| `flight_session.gd:1421-1500` | Setters (`set_field`, `set_lake_context`, `set_collision_world`, `soft_hull_contacts`) call `_refresh_stage_backend`; a refused re-prepare drops to reference | Live change on Linux/Windows can switch backend mid-flight (macOS refuses instead) |

**What makes the installed library stale.** The loader checks, once per process (`_library_checked`, `native_stage.gd:112`), the descriptor text, receipt format/ABI, engine version, SHA-256 of the running Godot executable, and SHA-256 of the library. Every `prepare` then rehashes all 148 mirrored files against the receipt (`native_stage.gd:1587`). Any difference refuses native for that flight and the player gets the GDScript reference, the same bytes of physics but about twice the physics CPU (warning text in `native_fallback.gd`; measured 1.58-2.77x, NK-3, Intel i5-10500 Linux, 2026-10-28). A first failure cached in `_library_error` persists until restart. Packaged releases bind the executable and an embedded manifest instead, so they cannot go stale.

## 2. Physics that exists only in GDScript

Cost class: L = load, S = per start, T = per tick, E = on events. "Step" is the plan step that covers a native port.

| What | File (lines) | When | Calls it | Step |
| --- | --- | --- | --- | --- |
| Aircraft loader and every derived law: induced map (LU solve), closure identities, tailless, ground effect, polar, wheel and hull derivation | `aircraft_data.gd` (3,026) | L/S, each start, Workshop compile, Creator trial | `flight_session.gd:1839`, `workshop/compiler.gd` (616), catalog | none for porting. ONE-1f only extracts the `_q` reader. FWU adopts data. |
| Start trim (level, glide, banked, electric) | `trim.gd` (487), `cruise_trim.gd` (182), `launch_trim_job.gd` thread, `launch_trim_cache.gd` | S, menu worker and session | `flight_session.gd:1028,1092` | none. Found today: ignored aileron differential (FWU table). |
| Runway start solver (support pose, idle equilibrium, capacity retry, 2 linear solvers, 2 Newton loops) | `ground_start.gd` (1,052) | S | `flight_session.gd:3237,5049` | none. Found today: wake downwash differed from session; shaft idle rpm open. |
| Linearisation and modes | `flight_modes.gd`, `linearize.gd` (272) | research only | no `app/` caller (grep) | not needed |
| RC-track crossing | `rc_track_crossing.gd` (189) | T/E, RC-track fields | `flight_session.gd:4692` | none. Fixed a slow-contact refusal today (FWU). |
| Crash hull, scenery, lake hits and wreck facts | `hull_crossing.gd`, `scenery_collision.gd`, `lake_collision.gd`, `impact_snapshot.gd`, `gear_damage.gd` | E | `flight_session.gd:4077-4330` | NK-5d/6v/11d prove "clear" only; ONE-7e(c) ports lake geometry; hits: none |
| ESC supervisor and low-voltage cut-off | `battery/esc_supervisor.gd`, `flight_session.gd:6449` | T (pack aircraft) | C++ callback | none |
| Failure injection, out-of-trim airframes | `app/failures`, `out_of_trim.gd` | T/S | `flight_session.gd:28,89,6897` | none |
| Servo-interval and slew laws | `servo_interval_flight.gd`, `slew_trajectory.gd` | T (opt-in) | `ServoFlight` | D6-SRV, reference only |
| Pilot input, rates, expo, trims, calibration | `input/commands.gd`, `radio`, `controller_*` | T | `flight_session.gd:3255` | ONE-5 owns controls; no native step |
| Workshop virtual transforms (scale, mass, tank, wheel inheritance) | `workshop/compiler.gd`, `AircraftData.validate_virtual_scale` | S | Workshop | none |
| Flight-log write and replay | `flight_log.gd`, `trace.gd`, `tools/flight_log_cli.gd` | T/S | recorder, CLI | ONE-3 (formats); replay drives the same `Simulation` and chosen backend |
| Checkpoint, rollback, fault handling | `simulation.gd`, `flight_session.gd:7467` | E | kernel | none; contract preserved by policy |
| Dormant ground-stage cluster GP-11..14: `aircraft_ground_*` (12 files), `contact_assembly_*`, `contact_capacity`, `normal_*`, `wheel_coupling`, `gear_damage` | 6,992 lines | not run in flight | tests only (grep: no `app/sim` caller) | GP-12/22/23 ([ROADMAP M2](../../../ROADMAP.md)) |

Battery pack ECM is mirrored (`nk_pack_ecm`), not GDScript-only. Other families, one line each: helicopter has native stage and whole-tick refusal until ONE-7b (macOS excludes it); ground vehicle has a separate C++ extension `research/rc-monster-truck/native` (2,790 lines, own receipt, ONE-7c); airship and multirotor are reference-only (ONE-7d).

## 3. Physics that exists twice

Sizes are `wc -l`, grouped by what the oracle compares. GDScript is the specification and the fallback. In production it flies only when native is refused (section 1) and on macOS releases. Every row has a gate in section 1.

| Pair | GDScript lines | C++ lines | Gate |
| --- | ---: | ---: | --- |
| Aero, air data, ground effect, flaps, polar, dynamics | 1,944 | 1,052 | stage_oracle, trajectory |
| Propeller and prescribed shaft | 761 | 270 | propeller |
| Wheels, terrain, lake bed, legacy ground | 1,888 | 873 | gear, legacy_ground |
| Soft hull | 888 | 403 | gear |
| Wake, swirl, wash transport | 1,197 | 863 | wake |
| Spatial flow | 438 | 560 | wake_spatial |
| Weather, atmosphere, spatial fields | 2,547 | 1,095 | weather, weather_stage |
| Electric motor, supply, pack | 984 | 1,121 | electric, electric_stage |
| Liquid, turbine, mass inventory | 1,133 | 955 | liquid, liquid_stage |
| Glow (14 files) | 4,504 | 1,778 | glow, glow_stage |
| Tick, RK4, events, substeps | 1,295 | 1,311 | trajectory |
| Retractable gear, rotor coupling | 655 | 478 | gear |
| Pre-step | in `flight_session.gd` | 368 | t:`native_pre_step` |
| Helicopter (23 pinned files) | 6,940 | 2,005 | helicopter, helicopter_stage |

**Copies inside one language.**

| Copy | Evidence | Step |
| --- | --- | --- |
| Flap stall shift, 4 places; free-tail branch, 6 places; 4 strip lift laws; no test pins the blend selector's angle to the strip law | audit F10: `aero.gd:381,506,983,1322`; `aero.gd:776,813,925,1378`, `slipstream.gd:117,692`, `swirl_loads.gd:39,121`. The C++ mirrors the same copies. | FWU-10 (GDScript), FWU-11 (C++) |
| Linear solvers: `trim.gd:441`, `ground_start.gd:918,1005`, `aircraft_data.gd:1330,1362`, `rotorcraft/trim.gd:210`; Newton: `ground_start.gd:481,637` | grep | none |
| `_finite_number` x7, `_norm` x5, `_all_finite` x2 across physics files | grep | none |
| Five stage evaluators repeat the airframe + ground assembly: `_wheel_evaluate`, `_coupled_evaluate`, `_turbine_evaluate`, `LiquidFlight.evaluate`, `GlowFlight.evaluate` | `flight_session.gd:5773,6195,5669`; the C++ header says the liquid and prescribed couplings share a core. Whether the GDScript cores are textual copies: unverified. | ONE-9d (audit dispatch sites) |
| RK4: `simulation.gd:900` mirrors `integrator.gd`; helicopter, ground, quad and blimp each carry their own RK4 | grep | ONE-7c/7d for ground and quad |
| Trim and start solvers call the shared `Dynamics.evaluate` and `Ground.*`, not copies of the laws, but run them in GDScript | `trim.gd:71`, `ground_start.gd:440-465` | none |

## 4. Godot engine systems that touch physics

Search over `app/`, `tools/`, `research/` for physics bodies, servers, areas, shapes, rays, `_integrate_forces`, `move_and_slide`. The float64 guard is `app/test.sh:434` (greps `sim/` and `physics/` for `Vector2/3/4`, `Basis`, `Quaternion`, `Transform3D`, comments excluded); I ran its grep and it found nothing. `Vector2i` appears as integer cell keys in `sim/multirotor`, `sim/race` only.

| Use | Where | Class | Evidence |
| --- | --- | --- | --- |
| 240 Hz clock, 12 catch-up ticks, `Engine.physics_ticks_per_second` | `project.godot:54`, `simulation.gd:194,396` | (a) timing | Godot's main loop calls `_physics_process`; ticks are fixed steps, but input sampling shares that cadence. |
| `ProjectSettings` tick rate read inside physics derivation | `aircraft_data.gd:690`, `wheel_profiles.gd:152`, `rotorcraft_data.gd:115`, `workshop/compiler.gd:534` | (a) parameter | An engine setting enters the derived data and its refusals. Value is fixed at 240 today. |
| Godot `RandomNumberGenerator` (PCG32) | `wind_turbulence.gd:76`, `out_of_trim.gd:64` | (a) state | OU gust state lives in `sim.modes[1]`; C++ reimplements PCG32 bit for bit (`nk_pre_step.hpp`). Seeds the rigging offsets. |
| Engine `sin/cos/exp/log/pow` through `math3d.gd` | `math3d.gd`; `check_transcendentals.py` (H6) | (a) numerics | The C++ binding calls the engine's math so results match per platform (`nk_pre_step.hpp:5-8`). |
| `RigidBody3D` debris, `StaticBody3D` ground and obstacles, `PhysicsMaterial` | `render/crash/wreck.gd:108-1242`, `render/rotor/heli_wreck.gd`, `render/landscape_upgrade/scenery_bodies.gd` | (b) | One way: reads the impact snapshot and session mass; only `secondary_impact` goes to audio and effects (`director.gd:93,789`). |
| `PhysicsServer3D.body_set_state` to reset pooled bodies | `heli_wreck.gd:131-135` | (b) | Debris pool only. |
| `Engine.get_physics_interpolation_fraction()` | camera, ground gear, ambient sky, vehicle scenes (11 files) | (b) | Renders between two accepted states. |
| `physics_interpolation_mode` flags | `multirotor_camera.gd:147`, `multirotor_visual.gd:58` | (b) | Presentation. |
| `RayCast3D`, `Area3D`, `CharacterBody3D`, `direct_space_state`, `move_and_slide` | none in `app/` outside tests | none | Birds, people, cameras and UI picking use none. A comment names `Area3D` in a vendored reflector. |
| Physics-body scenes in tools and research | `tools/trailer`, `tools/grass`, `research/crash-damage`, `research/rc-monster-truck`, `research/timber` | (c) | Benches and captures. |
| Jolt or GodotPhysics3D selection | not set in `project.godot` | none | No flight body is created, so the default engine never steps a flight. |

No Godot physics result feeds simulation state. The class (a) rows are dependencies on engine scheduling, settings, RNG and math, not on its dynamics.

## 5. Platform and packaging reality

| Platform | How the library arrives | Receipt pins | Stale behaviour | Build and CI |
| --- | --- | --- | --- | --- |
| Linux dev | Built per machine: `python3 research/native-kernel/build.py` then 20 gates then `--install-app`; or `--install-app` from the CI artifact `nk3-native-linux-build`. `app/native/kernel/` is git-ignored (`.gitignore:27`). | Binary, 148 mirrored sources (106 `.gd`, 42 data JSON), lock, builder, engine SHA-256, compiler flags, 20 gate reports | Any pinned byte changed: GDScript until a fresh install. Install needs fresh gate reports for the new source hashes, even if the binary is unchanged (10 min of gates on 2026-12-17). | CI `native-kernel-linux`: build, mutant, 20 gates, install, 13 named scripts (`ci.yml:449-621`) |
| Windows dev | `build_windows.py` with MinGW-w64, `OPENRC_NK_TOOL_ROOT`; writes `build-receipt-windows.json` beside the Linux files | Same shape | Same. Aircraft JSON is CRLF by attribute on every OS (`.gitattributes:92`), so hashes agree; `.gd` line endings on a Windows checkout: unverified. | CI `native-kernel-windows` (`ci.yml:705`), LF checkout |
| Linux / Windows release | DLL or `.so` beside the executable, embedded `package.json` manifest, executable-bound sidecar (`package.py`) | Final executable and manifest | Cannot go stale; export fails without a qualified kernel (owner decision 2026-11-18) | `export` waits on both kernel jobs; `native-kernel-windows-package` qualifies the ZIP |
| macOS source | `build_macos.py`, research bundle | Screened stock domain | Fixed-wing stock only; helicopter excluded | `native-macos.yml` (called from `ci.yml:443`, runner `xcode-27`) |
| macOS release (universal) | no kernel | n/a | Reference physics, no warning (`native_fallback.gd:warning`) | `macos-package.yml` smoke |

CI does rebuild, requalify and install the kernel in its own workspace on every production change, because the `app` scope covers `app/**` including aircraft data (`tools/ci/policy.py:108-115`: any path outside safe docs, site and prototype selects production); it does not update a developer's checkout. Not run here: a Windows or macOS stale-library flight (unverified).

Library pins not covering every input: `mega_stick.json` and its `ground/mega_stick/wheel_profiles.json`, `stik_glow_55ax_2t_apc_13x6.json`, `stik_glow_fs64v_4t_apc_13x6.json`, four synthetic electric files, three glow and several pack files are not in `REFERENCE_SOURCES` (`build.py:41`). Native admission is by capability, so these airplanes can fly native with unpinned data. The README says the list "is not a manifest of every environment input".

## 6. Numbers

| Quantity | Value | Source |
| --- | --- | --- |
| GDScript `app/physics` / `app/sim` | 55,171 / 29,689 lines (top level 31,391 / 21,289; `sim/native` 1,129) | `wc -l` |
| of `app/physics` in other families | airship 1,304; battery 716; glow 4,504; ground vehicle 7,319; multirotor 3,734; rotorcraft 6,203 | `wc -l` |
| C++ kernel `research/native-kernel/src` | 29,526 lines in 83 files; about 7,400 audio, ambient, stats and probes; 2,005 helicopter; about 20,100 fixed-wing laws and guards | `wc -l` |
| `REFERENCE_SOURCES` | 148 entries: 106 `.gd` (44,790 lines, 23 helicopter) and 42 data files | `build.py:41` |
| Gates in the receipt | 20 (19 must pass, `negative_control` must fail) | `build.py:197` |
| Last recorded run, 2026-12-17 Linux | 19 gates passed with 1,060,210 comparisons; mutant 120,603 of 140,729 identical; component oracle 657,048; 61 installed-library tests | [native renewal](../fixed-wing-unification/2026-12-17-native-renewal.md) |
| Fleet qualification 2026-10 | 1,238 declared cases: 1,202 flights, 28 start refusals, 6 runtime refusals, 2 terminal collisions | native README |
| Not run on 2026-12-17 | Windows and macOS libraries, full campaign, tick cost, `.orfl` replay; no native-parity golden test | same record |
| Tick cost, reference to native | paired ratio 1.58-2.77x, Intel i5-10500 Linux, 2026-10-28 ([NK-3](NK-3/README.md)); step 455 to 338-356 us (Corsair), 303 to 204 (Stik), live Windows 2026-11-26 ([NK-6a](NK-6a/README.md#gain)); headless airborne Stik 234 to 135 us | records |
| Native tick split | pristine tick 117-251 us; kernel 30-61 us; GDScript callbacks inside `integrate_tick` 24-128 us; guards 14-18 us; Windows, 2026-12-03 ([NK-10](NK-10/README.md#first-rows)) | record |
| Native tick split, caution | The [roadmap](../../plans/native-kernel-roadmap.md#nk-10--cost-ledger) quotes 15.5–44.2 µs of callbacks airborne and 114 µs on the runway, and the 3 December clear-marker may postdate the row above. Treat the split as indicative until the ledger is rerun | note |
| Live tick | 0.35-0.42 ms Windows, 0.53-0.66 ms M1, 2026-11-28; Gate P is open | NK roadmap |
| This checkout today | receipt head `1ad7c3089`; 10 of 148 pinned files differ from the tree (9 aircraft and pack JSON, `native_macos_domain.gd`) | my hash check |

## What stands between today and "C++ is the one implementation"

| # | Gap | Evidence | Owner | Risk |
| --- | --- | --- | --- | --- |
| 1 | The start path runs GDScript: loader derivation, trim, runway solver. Both backends fly from what they produce, and two defects were found there. | Section 2 rows 1-3; FWU "Found on the way" | unowned (ONE-1f touches only the reader) | Start bytes pin replay identity and every card baseline; a port needs byte-equal results first. |
| 2 | Native refusal is disclosed only in the Pause menu. Stale library, Workshop, RC track, servo law, weather and start cases fly GDScript; `app/ui/pause_menu.gd` `physics_backend_text` then shows "Physics: compatibility. Native physics is not running: <reason>" (test `test_ui_pause.gd`), and an engine warning fires for a stale or missing library. Nothing appears during flight or at its start. (Corrected 2026-12-17: an earlier wording said no player-visible disclosure existed.) | Refusal table; `main.gd:1392`; `pause_menu.gd:730-751` | decision [native-execution](../../decisions/native-execution.md); whether Pause-only is enough is undecided | Flight feel and cost differ; recorded backend identity differs. |
| 3 | Pins do not cover all inputs, and every data change stales every dev library until 20 gates rerun. | Section 5; `native_stage.gd:1610` | ONE-0d, ONE-7a; Mega Stick open in the 2026-12-17 record | Admits unqualified data natively; renewal cost slows data work. |
| 4 | Per-tick GDScript around the kernel: input conditioning, deflection mapping, pre-step residue (failures, shaft/turbine rpm), guards. | Table 1 rows 2, 4, 6, 8 | ONE-5 (controls); NK-11, NK-12 (crossings); rest unowned | Half the native tick; changes touch replay inputs. |
| 5 | Contact, crash, scenery, lake and RC-track resolution is GDScript. C++ only proves "clear". RC track disables native. | Rows 23-24 | NK-5d/6v/11d delivered; ONE-7e(c) lake; hits unowned | Terminal events decide crashes and statistics. |
| 6 | Whole-tick integration has narrow eligibility; the ESC supervisor, events and contact step call back into GDScript. | `simulation.gd:740`; `nk_kernel.cpp:4256` | NK-11, NK-12 | Parity contract is atomic tick and rollback. |
| 7 | Platforms: macOS release ships reference; macOS source is stock fixed-wing only; helicopter excluded; airship and quad reference-only; ground vehicle has a separate build. | Section 5, family lines | ONE-7c, ONE-7d, DT-MAC | Separate receipts and replay identities per artifact. |
| 8 | Copies inside each language: F10, four linear solvers, five stage evaluators. | Section 3 | FWU-10, FWU-11; rest unowned | Must keep each caller's arithmetic order. |
| 9 | About 7,000 lines of dormant ground-stage code with no flight caller. Promote it native-first or keep it out of the tree. | Section 2 last row | GP-12, GP-22, GP-23 | Promotion changes ground handling for every airplane. |
| 10 | Native tests skip without a library; CI names 13 scripts, the other `test_native_*` only run where one is installed. No native-parity golden flight. | `test_native_pre_step.gd:9`; `ci.yml:536-592` | NK-P | A parity regression can pass CI unseen. Which `test_native_*` run in CI: unverified. |
| 11 | Engine dependencies of simulation state: tick-rate setting in derivation, Godot RNG, engine libm. | Section 4 (a) rows | none needed; keep guarded | Cross-platform byte parity rests on them. |

### Documents that disagree with the code

| Document | Says | Code shows |
| --- | --- | --- |
| `nk_wake.hpp:1-4`, `nk_retractable.hpp:1-4` | "draft", "research-only", "not qualified for native admission" | Both run in production and have gates (wake, wake_spatial, gear). |
| `nk_stage.hpp:1-6` | One stage for "calm weather, fixed gear, no glow/live mass" | The stage also covers weather, retractable gear and finite mass via other headers. |
| [STACK](../../STACK.md#native-backend-policy) | source installs check "source/data identities" | Only the 148 pinned files; at least 10 shipped data files are unpinned. |
| `native-kernel` decision | fallback must be visible to the player beyond a log | Shown in the Pause menu only (`pause_menu.gd:730-751`); otherwise `push_warning`, debug bridge and telemetry kind. |

Unverified: Windows and macOS runtime behaviour on a stale library; which stock airplanes have no continuous block; CI coverage of the 50-odd `test_native_*` scripts; whether the GDScript glow, liquid and prescribed cores are textual copies.
