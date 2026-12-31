# 5-inch FPV racing drone

**Status.** An experimental FPV quad flies free flight and local three-lap gate races in software, on estimated data. All 19 findings of the 2026-11-16 audit are repaired in software. Real controllers, native 1080p performance, pilot review and physical validation remain [open](#open-work).

**Owner / IDs:** drone track, DR-00…41. **Evidence:** [first playable slice](../research/drone-racing/M1-M3-2026-11-11/README.md) · [audit](../research/drone-racing/audit-2026-11-16/README.md) and [follow-up](../research/drone-racing/audit-2026-11-16/follow-up.md) · [sources](../research/drone-racing/DR-01/README.md), [refresh](../research/drone-racing/DR-01/refresh-2026-10-21.md). **Decisions:** [quad control and races](../decisions/drone-racing.md). The [FPV pack](../../FPV/00_START_HERE.md) holds the detailed contracts the first implementation followed. Section numbers here are cited by code; keep them.

The [AIRMODE comparison](../research/drone-racing/2026-12-29-airmode.md) proposes a radio rate preview, a near-hover thrust test and sector practice.

<a id="open-work"></a>

## Open work

**Next:** a native 1080p session with a real radio and gamepad (DR-14 acceptance, frame pacing, input latency), then whole-tick cost, then DR-40 measurements.

| Owner | What remains |
| --- | --- |
| DR-14/15 · Controls | Physical radio and gamepad sessions: switch behavior through holds, hotplug, focus recovery and visible menu navigation. The guided recovery flow and a rates/settings UI are open; the rates backend exists. |
| DR-21/22 · Performance | Whole-tick p95 is above the 500 µs budget. On the development PC: about 1.0 ms in open air, 2.4 ms in a ground skid, 4.6 ms worst in a 12 m/s dive. Contact ground lookups (up to 10 per stage) and terrain-memo misses are the next targets; they change results bit for bit and need a re-record. Also attribute the kernel guard share of the tick. Ten-minute endurance and 30 pad cycles are unqualified. |
| DR-24 · Forest | [Remaining acceptance](#remaining-acceptance): rendered cost, pilot slalom, motion after a rebound, blade wear and leaf effects. |
| DR-19 · Contact | A touching point that closes fast, such as a belly skid into a bank, is not judged as an impact. Drive cut, rotor stops and depletion act at the end of the tick; a located sub-tick event is open. There is no proven clearance on curved custom terrain. Thresholds, friction and damage are estimates to tune against owner flight logs. |
| DR-04/06 · Airframe | No rotational aerodynamic damping: with both props on one side broken and throttle held, the quad rolls up without bound. No propwash or ground effect. Since 2026-12-25 [thrust falls with speed and in a descent](../research/drone-racing/propeller-advance-trial-2026-12-25.md); a pilot has not flown it. |
| DR-05 · Power | ESC braking, current limit, thermal behavior and LiPo charge acceptance need measurements (DR-40). |
| DR-26/26a · Results | Saves are graceful-session guarantees only. A crash-durable queue and native Windows/macOS replacement are unqualified. A failed record-book write is not retried; [ONE-3e](one-engine-observations.md#one-3e--recover-every-outstanding-write) owns that repair. |
| DR-31/35 · Presentation | No 4:3 mode. OSD, 1080p readability, the edge arrow and the help panel with sources other than the keyboard need native review. The activity calls `World.build` with empty graphics options, so quality presets do not reach the field, gate shadows and halos; settle this with the graphics settings owners. |
| DR-11 | An exact research-aircraft reproduction. |
| DR-28 | Published rule formats, dive/tilted gates, flags and a menu course picker. |
| DR-33/37 · Sound | Speaker and headphone listening for motors, crash and scrape. |
| DR-04, DR-38, DR-39, DR-40 | Advanced rotor law with held-out comparison; experienced FPV pilot review; selected-build measurements. |
| DR-27, DR-33, DR-34, DR-41 | Deferred: ghosts, rich motor audio, particles and capability expansion. [Surface wash](../../app/render/rotor/surface_wash.gd) on grass and lakes already exists. |
| Field and scenery owners | The windsock mast and pilot station have no collision by field design. People use the soft-foliage response class; confirm that choice. Bush, sapling and people proxies were not measured against rendered bounds. |

Required CI and native package checks apply before any complete-verification claim.

## 1. Scope

One **5-inch-class, fixed-pitch electric quad-X racer**: select it on Home, start disarmed on a pad, arm at low throttle, fly Acro or Angle through an onboard camera, land, disarm and reset, or race three laps.

| Milestone | State |
| --- | --- |
| M1 headless flight, M2 experimental FPV free flight, M3 local gate racing | Implemented in software; native, pilot and target-host gates open |
| M4 fidelity qualification (DR-04, 38…40) | Open; promote only supported regimes |

It is not validated for propwash, VRS or exact Betaflight behavior, and data from another quad does not validate this build. Deferred: multiplayer, online rankings, GPS rescue, whoops, 7-inch craft, a track editor, thermal fidelity and RF/video simulation.

## 2. Code ownership

| Area | Code |
| --- | --- |
| Physics and controller | [controlled_plant.gd](../../app/physics/multirotor/controlled_plant.gd), [flight_controller.gd](../../app/physics/multirotor/flight_controller.gd), [electric_bus.gd](../../app/physics/multirotor/electric_bus.gd), [allocator.gd](../../app/physics/multirotor/allocator.gd), [rates.gd](../../app/physics/multirotor/rates.gd) |
| Data | [multirotor_data.gd](../../app/physics/multirotor_data.gd), [openrc-fpv5-x1.json](../../app/data/multirotors/openrc-fpv5-x1.json), [generator](../../research/drone-racing/openrc-fpv5-x1/README.md) |
| Session and logs | [session.gd](../../app/sim/multirotor/session.gd), [flight_log.gd](../../app/sim/multirotor/flight_log.gd) |
| Racing | [app/sim/race/](../../app/sim/race/), [courses](../../app/data/race/tracks/), [records](../../app/vehicles/multirotor/race_records.gd) |
| Activity, OSD, crash effects | [app/vehicles/multirotor/](../../app/vehicles/multirotor/), [multirotor_input.gd](../../app/input/multirotor_input.gd) |

SF owns kernel contracts, EL/BAT energy, HELI inflow, GP/CR shared contact and crash, UI/input profiles, CAM/HUD/AUD presentation, and LU/SC field collision. Extensions to the kernel must be generic, opt-in and leave other vehicles unchanged. The [one-engine plan](one-engine.md) owns convergence of the session, pause and scene shells. Tests use `test_mr_*`, `test_race_*` and `test_dr_*`.

## 3. Build, assets and provenance

Keep three identities separate:

1. **Laboratory fixture** `Plant.research_quad()`: a software fixture, never a catalog aircraft. Its 107 mm motor spacing is smaller than a 127 mm prop.
2. **Research comparison:** one exact NeuroBEM/Agilicious configuration. Do not mix parameter rows from different aircraft.
3. **Product build** `openrc-fpv5-f50-2150-f5146-6s-x1`: F50 2150 KV motors, F5146 5.1-inch props and a 6S 1300 mAh pack on OpenRacer frame geometry. Every value is marked manufacturer-reported, derived, borrowed or estimated. Do not tune toward a guessed thrust-to-weight ratio.

The default visual is the owner-supplied [ION R5](../../research/drone-racing/DR-29/ION_R5.md); the GPL-3.0 [OpenRacer](https://github.com/OpenRacer/OpenRacer) intake remains a separate [asset](../../app/assets/multirotors/openrc-fpv5/NOTICE.md). Prefer suitable licensed downloads, and record URL, author, version or hash, license, changes and redistribution. The Five33 [LightSwitch V2](https://flyfive33.com/pages/lightswitch-v2) is a dimensional reference without redistribution permission. [Asset shortlist](../research/drone-racing/DR-01/refresh-2026-10-21.md#asset-and-data-intake)

## 4. Physics architecture

### 4.1 Fidelity ladder

| Level | Model | Limits |
| --- | --- | --- |
| Laboratory law | Quadratic thrust/torque, linear rotor drag, quadratic body drag, first-order motors | Known-answer reference |
| Experimental product law (current) | Sourced configuration, four motors on one pack, sampled controller, thrust and torque that change with air speed | Estimated; small descent loss, and no propwash, ground effect or racing-envelope claim |
| Advanced law (DR-04) | Prop-specific blade loads, in-plane force, hub moment and qualified HELI inflow/ground effect | Needs its own law identity, refinement and held-out benefit before activation |
| Selected-build validation (DR-40) | Bench characterization and independent flight data | Accepts only the supported hardware, environment and maneuvers |

Thrust alone cannot identify shaft torque, blade drag or wake. Faessler's drag is a whole-vehicle 6-inch prior. [Source corrections](../research/drone-racing/DR-01/refresh-2026-10-21.md#physics-and-controller-evidence)

### 4.2 Frames and rotor signs

NED world, FRD body, float64; rendering converts at `render/frames.gd`. Rotor speed is in **rad/s**. Thrust axis `a = (0,0,-1)`, `s_i = +1` for CCW viewed from above, hub `r_i` from the CG.

Quad-X numbering: 1 rear-right, 2 front-right, 3 rear-left, 4 front-left; spin is explicit data. More right-pair thrust rolls left, more front-pair thrust pitches nose-up, and accelerating the CCW pair gives positive FRD yaw.

### 4.3 Aerodynamic loads

Every RK stage uses that stage's body, rotor speeds and environment:

```text
v_rel,i = v_body - R_world_to_body * wind_at_hub + omega_body × r_i
F_i     = T_i * a + H_i
tau_i   = r_i × F_i - s_i * Q_i * a + hub_moment_i
F_body,k = -0.5 * rho * CdA_k * v_rel,k * abs(v_rel,k)
```

Do not count body and rotor drag twice. HELI's isolated mean-inflow law cannot alone reproduce turbulent multirotor propwash. Before using it, qualify descent, oblique flow, stop, terrain and clearance. Do not add guessed smoothing, noise shake or a second ground-effect multiplier.

### 4.4 Four motors and one battery

All motors share **one stage-local bus voltage** and **one** pack state. Motor, ESC and pack losses stay distinct, with power and energy closure.

- The shipped damped bridge brakes actively and regenerates. Bus law v2 bounds charge acceptance to `(capacity − charge)/0.2 s`, so a full pack accepts none and the excess is counted as pack loss. Clamping charge or clipping pack current does not repair an energy error.
- Hover admission solves the loaded shared pack. Prepared and raw models share one list of physical invariants.
- Do not stack a first-order lag on an electromechanical response, and retune control only after the powertrain is fixed.
- Disarm means zero drive, separate from armed idle; residual RPM decays under the law. Clamping a negative speed after the step does not repair invalid RK stages.

### 4.5 Mass, equilibrium and ground support

Mass, CG and inertia come from a sourced inventory. Discharge changes energy, not mass. Starts are disarmed on a flat pad with solved support equilibrium; sloped pads are a later capability. A resting quad takes fewer contact pieces under a stability bound. [Contact and rest policy](../decisions/drone-racing.md#the-first-quad-law-is-transparent-and-its-continuations-are-declared)

### 4.6 Rotor momentum and body coupling

For locked-rotor inertia `I_locked` and relative rotor momentum `h = sum(s_i J_i Ω_i a)`:

```text
I_locked * alpha = tau_external - omega_body × (I_locked * omega_body + h) - h_dot_relative
J_i * Ω_dot_i    = Q_motor_i - Q_aero_i - s_i * J_i * dot(alpha, a)
```

External torque includes prop aerodynamic reaction and thrust-arm moments. Motor torque is internal, so do not add it again. Solve shaft and body acceleration together and count `-h_dot_relative` once.

### 4.7 Controller and timestep

- Simulator-owned Acro rate PID with feed-forward, anti-windup and bounded allocation with airmode. Angle is an outer attitude loop. Centered Acro sticks request zero rate, not level attitude. [Mode semantics](https://betaflight.com/docs/wiki/guides/current/Modes)
- The loop runs at **240 Hz**. It passed the plan's screen against 960 Hz closed loops with fresh feedback. Yaw feed-forward failed that screen and is off.
- Rates import covers Actual and Betaflight curves (4.5.2 pin). Reject unsupported curves and report ignored PID, filter and motor lines. Firmware code is GPL: implement documented behavior independently or review the obligations before reuse.
- A 240 Hz controller cannot represent filters above 120 Hz, and a one-tick delay is not an equivalent filter. Existing `substeps` refine the plant only; repeating control on stale feedback is not a faster loop. If 240 Hz fails a later qualification, design generic sampled events with SF rather than changing the global tick or running control in render callbacks.

## 5. Data contract

`openrc-multirotor v1` shares the quantity and provenance rules of `openrc-aircraft v2` without airplane requirements. It rejects unknown keys, wrong units, bad axes or spins, impossible inertia, overlapping props, unreachable hover and invalid controller timing. Missing data must not become a silent default. Regenerate through `derive.py`, check with `--check`, and never hand-edit the JSON. Rates (`openrc-rates v1`) and track/rule identity are versioned separately.

## 6. Session, checkpoint and replay

- The opt-in `framed-sampled-v1` protocol samples the controller once per tick from the accepted start-of-tick state; stages read that sample without mutating it. [Kernel protocol](../DECISIONS.md#closed-loop-control-samples-the-accepted-frame-through-an-opt-in-protocol)
- The full envelope covers body, shafts, pack, prop health, controller memory, arm and mode, source generation, identities, pilot tape and race state. A failed tick, prepare, reset or restore leaves the running flight untouched. Holds freeze controller, pack and race clocks.
- SF-04b: a `step_policy` owns the whole tick and cannot also request kernel contact substeps. Located rotor-stop, depletion and contact events (DR-09, DR-16) therefore need one compatible policy, including coincident events.
- `.orfl` records the sampled **pilot tape**. Exact replay reruns the controller. A controller candidate must rerun it too; replaying motor duties would bypass the change. Preserve a complete baseline, check `complete` and `solver_changed`, then compare one candidate. The quad has no user-facing CLI/CSV route like the airplane and blimp. [Flight logging](../FLIGHT-LOGGING.md)
- Restoring an older envelope is a full rewind and replaces the pending result outbox.
- Model, impact-law, collision and scoring changes need new identities. Older logs then replay as mismatched or solver-changed by design; do not rewrite a golden to hide a change.

## 7. Input and lifecycle

- Map roll, pitch, yaw and throttle once, without airplane throws or duplicate expo. Radio throttle is absolute; gamepad and keyboard throttle use an explicit visible policy.
- Arming needs valid input, low throttle and a fresh OFF→ON request. Airmode never overrides disarm.
- A refused saved profile stays unready; never substitute a default mapping. Each physical control has one owner among AUX, arm, mode, Pause and restart. Help is generated from the effective bindings.
- An ordinary hold keeps an armed switch only while source, mapping, connection and a live ON reading persist. Any observed OFF, focus loss or source change makes Resume disarm and say so.

## 8. Racing

Two courses ship on the default field (Club race circuit and Tower sprint), both on the permanent [race ground](#race-ground), with local rules `openrc-local-race-v1`: staged start, gates in order, missed-gate retry, three laps and pad reset. They claim no FAI or MultiGP compliance.

- Time comes from simulation. Race state commits with the accepted physics tick. Path policy `openrc-chord-path-v2` judges the integrator chord and needs the accepted endpoint past the plane. A crash or depletion on a tick voids that tick's crossings, because its time within the tick is unknown.
- Gates collide exactly where their panels are drawn, and course identity hashes the resolved solids and rules. Changed identities start new records; older ones stay as history and are not re-ranked.
- Results carry a stable publication ID with no-clobber writes. The local record book keeps a verified previous copy. Replays do not publish.

[Race decisions](../decisions/drone-racing.md#race-state-commits-with-the-physics-tick)

### Race ground

DR-42. The drone course stands at the front right of the pilot station, beside the RC car circuit, in every flight and activity on the club field. It is solid for every vehicle.

- **Course.** The Club race circuit keeps the six gates of the first practice oval by name and adds eight: 14 gates, about 198 m a lap (the oval had 107 m), from 1.05 m hurdles to a 4.7 m tower. [Course file](../../app/data/race/tracks/openrc-club-circuit-1.json)
- **Around it.** Start arch, lit turn pylons, timing tents, pilots' row, course map screen, safety net, flags and four light masts, on a mown and worn racing line. [Layout](../../app/data/race/venue.json) · [how to change and rebuild it](../../tools/scenery/race_venue/README.md)
- **Light.** Lamps come on at dusk. Mast, arch and pylon light is baked. Each gate lights its surroundings from its LED frame, in the colour the LEDs show at that moment: magenta or blue when calm, green or amber when next in line, white when passed. Ground, props, nets and gate feet receive it in the shaders. One real spot lamp, on the gate nearest the vehicle, carries the colour onto the vehicle. [Shader light](../../app/render/race_venue/light.gdshaderinc)
- **Limits of the light.** Nothing blocks it, so a gate also lights what stands behind a tent. The masts do not light vehicles. Trees and meadow plants take no gate light.
- **Cost.** 1920×1080, RTX 3090, 2026-12-23, three views at night, median of 300 frames, one run: 63–91 more draw calls and 0.09–0.22 ms in Compatibility; 80–110 more and 0.03–0.30 ms in Forward+. Weaker GPUs are unmeasured. [capture_race_venue.gd](../../app/tests/capture_race_venue.gd) repeats it with `--samples`.
- **One record.** The ground is part of the visit's club installation record, which every flight log already stores. [race_venue.gd](../../app/scenery/race_venue.gd) owns the rules. The quad's session owns the gates of the selected course, so its world carries only the props.
- **Off by default in tools.** Traces, captures and scripted tests keep the stock obstacles. `--race_venue=on|off` or `OPENRC_RACE_VENUE` overrides that.
- **Old courses.** The first practice oval and Tower sprint stay in the data for recorded flights. The new places are new course identities, so their records start empty.

## 9. FPV and presentation

FPV is the default view of this activity: rigid mount, full body roll, 40° uptilt adjustable from 0 to 60°, 120° horizontal FOV and no hidden leveling. These are product defaults, not a camera calibration. With `KEEP_HEIGHT`, `vfov = 2 atan(tan(hfov/2) / aspect)`. The [camera-view plan](camera-views.md) and [Universal FPV](universal-fpv.md) own shared mounts.

OSD, audio and effects read accepted or interpolated telemetry only, and discs follow achieved RPM. Do not show readings a law does not model. Added video latency is off by default; a later option must separate transport, controller and glass-to-glass delay. The [OSD research](../../research/drone-racing/DR-31c/README.md) records firmware conventions and costs.

## 10. Delivered steps

Evidence is in the [M1–M3 record](../research/drone-racing/M1-M3-2026-11-11/README.md) unless linked. Unfinished parts are in [open work](#open-work).

| ID | Outcome |
| --- | --- |
| DR-00, DR-01 | Registration, sources and refresh |
| DR-02 | Foundation intake for the one build above. The step was never formally closed; its remaining gaps are DR-40 measurements. |
| DR-03 | [Independent reference oracles](../../research/drone-racing/DR-03/README.md) |
| DR-04a…06a | [Laboratory plant](../research/drone-racing/DR-04a/README.md) |
| DR-05, DR-06, DR-07, DR-08, DR-09a, DR-09b | Shared bus, coupled shaft/body solve, controller, rates import, 240 Hz qualification, endpoint event policy |
| DR-10, DR-11, DR-12, DR-13 | Strict loader, generator and one product candidate (no research-aircraft reproduction yet) |
| DR-14, DR-15 | Input adapter, arming, modes, throttle policies; preset in DR-14d |
| DR-16a, DR-16b, DR-17 | Sampled-control protocol, session, full checkpoint, recording and replay |
| DR-18, DR-19, DR-20, DR-21, DR-22 | Pad equilibrium, contact and strikes, crash/reset, software tune, resting-cost repair |
| DR-23, DR-24, DR-25, DR-26, DR-32, DR-36b | Track format, obstacles, gate director, results, panel gates |
| DR-26a | Local records and medals. Historical evidence and some code call this DR-40 (records); DR-40 now means physical validation. |
| DR-28 (partial) | Tower sprint course and course cycling |
| DR-42 | [Permanent race ground](#race-ground) at the front right of the field, longer course |
| DR-29, DR-30, DR-31, DR-35, DR-36a, DR-37 | ION R5 visual, RPM-driven rotors, FPV and OSD, Home and direct routes, crash and restart flow |
| DR-31b, DR-31c, DR-31d | Betaflight/INAV-style OSD, layouts, custom elements and [drawing cost](../../research/drone-racing/DR-31c/README.md) |
| DR-14d, DR-19c, DR-19d, DR-19e, DR-19f | [Controls preset](#171-dr-14d-preconfigured-controls), [graded crashes](#172-dr-19c-graded-crashes), [presentation](#18-crash-presentation-and-touchdowns-dr-19d), [turtle and collision](#19-turtle-mode-sound-mix-and-collision-dr-19e), [grazes](#20-grazes-and-material-dr-19f) |
| DR-24-R1…R6 | [Forest contact](#22-fpv-forest-flight-and-contact) |

## 11. Acceptance

| Gate | Required proof |
| --- | --- |
| Physics | Independent sign, momentum, work, hover, drag and one-pack energy checks. Fix absolute and relative tolerances first. Refine h/h2/h4 with controller samples held; do not expect fourth-order convergence across discontinuities. |
| Controller | Against a pinned higher-rate reference: rise-time error ≤15%, settling error ≤20%, overshoot difference ≤5 points of the commanded step, with step size and settling band fixed beforehand. Include saturation and low voltage; no growing oscillation. This is an engineering screen, not hardware validation. |
| Transaction and replay | Exact baseline replay on the same build; restore mid-maneuver, paused and depleted; injected failures roll back; identical physics at 30/60/144 fps. |
| Other vehicles | Affected shared input, catalog, checkpoint, contact and camera checks; unchanged trajectories. |
| Performance | Named host and source: ≤500 µs p95 whole tick including contact, ≤16.67 ms p95 rendered frame at 1080p. |
| Race | Exact lap list on replay; ≤0.1 ms error on synthetic straight crossings; no missed or double crossing at the tested maximum speed; deterministic ties. |
| Product | Native check of tilt, roll, FOV, near clipping, OSD, holds, Home switching and a fresh export. Stills cannot prove handling or latency. |
| Model and data | Freeze fit and held-out sets before tuning; compare baseline and candidate on the same samples; report missing descent and high-speed coverage. Published RMSE is context, not a threshold. |
| Physical and pilot | DR-40: mass/CG/inertia, thrust/torque/RPM/current, steps, braking and pack response, Blackbox and independent motion, with uncertainty. Motor commands are not measured RPM. DR-39 records rates and hardware. The owner's quad, firmware dump, radio and goggles would help. |

## 12. Planning decisions

| ID | Decision |
| --- | --- |
| D1, D2 | One 5-inch product build on the shared kernel, separate from research comparisons |
| D3 | Simulator-owned 240 Hz controller with no firmware-equivalence claim |
| D4, D9 | Simple local rules and data-defined tracks; no editor |
| D5 | Sibling strict multirotor format |
| D6, D7 | Four logical channels with explicit arm and mode, Acro plus Angle; FPV default, pilot and chase available |
| D8, D13 | Evidence selects braking and inflow laws |
| D10 | Licensed download first, with a reproducible import |
| D11 | Import rate curves only; never import PID, filters or powertrain silently |
| D12, D14 | Night effects deferred; added latency off by default |

## 13. Stop conditions

- Hidden controller state in stages or listeners: fix the transaction before tuning.
- Energy created by coupling, braking or contact: stop product use.
- A complex rotor law without held-out benefit: keep it inactive.
- A download without a verified license or compatible geometry: do not bundle it.

## 16. Audit remediation programme (2026-11-16)

The [audit](../research/drone-racing/audit-2026-11-16/README.md) found 19 defects (A01–A19). All are implemented with software evidence; native and physical acceptance is still open.

### 16.5 Repair status (2026-11-17)

[Contracts and rejected alternatives](../decisions/drone-racing.md#fpv-audit-repairs-fix-the-quads-control-energy-scoring-and-result-contracts)

| Findings | Repair | Regression | Still open |
| --- | --- | --- | --- |
| A01, A02, A18, A19 | Refusal stays unready; one owner per button; generated help; reconnect re-resolution | `test_mr_controller_authority` | Real radio and gamepad, native hotplug |
| A03 | Arm-switch continuity through ordinary holds; disclosed disarm | same | Physical switch behavior |
| A04, A05 | Direct route uses the managed controller service and UI device | same | Visible menu navigation |
| A06 | Charge-bounded regeneration | `test_mr_pack_charge` | ESC and LiPo measurements (DR-40) |
| A07 | Full-disc terrain contact | `test_mr_rotor_strike_slope` | Clearance on curved custom terrain |
| A08, A09 | Loaded hover solve; shared model invariants | `test_mr_admission` | Sustained and real-FC hover |
| A10, A15 | Terminal ticks void crossings; identity hashes solids | `test_mr_race_integrity`, `test_race_director` | Event locator to reduce false invalidation |
| A11, A12, A13, A14, A16 | Stable publication ID, book recovery, strict entries, informed discard, reset reason | `test_mr_race_integrity` | Crash-durable queue; native replacement |
| A17 | OSD save failure stays visible and retries | `test_mr_race_integrity` | 1080p readability |

After committing solver-relevant source, rerun `tools/companions/rebind.py`: shared physics and `app/scenery/collision_world.gd` are pinned by the companions.

## 17. Pilot feedback (2026-11-17): preconfigured controls and graded crashes

The owner asked for controllers that arrive ready to fly and for crashes whose outcome depends on how hard and where the quad hits. Control conventions come from the [EdgeTX USB joystick manual](https://manual.edgetx.org/color-radios/model-settings/model-setup/usb-joystick), [ExpressLRS switches](https://expresslrs.org/software/switch-config/) and the [Betaflight arming guide](https://www.betaflight.com/docs/wiki/guides/current/Arming-Sequence-And-Safety). Crash numbers are estimates; no source gives fly-on thresholds.

### 17.1 DR-14d: preconfigured controls

| Source | Arm | Flight mode | Restart on the pad | Notes |
| --- | --- | --- | --- | --- |
| EdgeTX/OpenTX radio (USB `1209:4F54` or a family name) | CH5 = axis 4; only the high end arms, so a middle position never does | CH6 = axis 5: low Angle, middle and high Acro | CH9 = joystick button 1 (SDL button 0); put a momentary switch on CH9 | AETR on axes 0–3; calibration still required. CH7/CH8 unused because Windows DirectInput can swap them. |
| SDL gamepad (Xbox, PlayStation) | LB toggle | RB toggle | View/Back or Create/Share | Start pauses |
| Keyboard | E | M | R | |

- The preset is offered for every radio and is the starting draft for a recognized EdgeTX radio. Saved profiles are never rewritten.
- Restart acts only on a fresh OFF→ON edge, never while a menu owns input and never through a button that an AUX channel owns.

### 17.2 DR-19c: graded crashes

A declared deterministic gameplay law, currently `multirotor-graded-impact-v5`. The pause menu offers **Crashes: graded** (default) or **every crash ends the flight** (`multirotor-strict-impact-v3`), applied on the next pad restart. Race attempts continue through non-terminal impacts.

Each prop has a checkpointed health from 0 to 1 that scales thrust, torque and drag; 1 matches the undamaged law. Severity is the closing speed along the contact normal at the contact point.

| Contact | Non-terminal result | Terminal |
| --- | --- | --- |
| Feet or hull on terrain | No event up to `crash_speed` (5 m/s). Above it, spinning props that reach the contact are chipped to 85% | Above 15 m/s, "Hard impact" |
| Spinning prop on terrain | Wear, shaft brake and kick; below 30% health the prop breaks | Never by itself |
| Spinning prop on an obstacle | Wear, brake and kick; breaks above 6/√material m/s (leaves 15.5, hard 6) | Never by itself |
| Frame on an obstacle | Bounce with restitution 0.35 foliage, 0.25 parked airframe, 0.2 others; chips props at the contact above 3 m/s | Foliage and people 12 m/s, foam airframe 11, frangible items and gate fabric 10, buildings, trunks and benches 8: "Obstacle strike" |

A broken prop keeps 30% of its aerodynamic torque and drag. Tree crowns use the leaf law in [§22](#22-fpv-forest-flight-and-contact) instead of a solid. Constants and their reasons live in [controlled_plant.gd](../../app/physics/multirotor/controlled_plant.gd). [Decision](../decisions/drone-racing.md#quad-crashes-are-graded-and-controllers-arrive-preconfigured)

## 18. Crash presentation and touchdowns (DR-19d)

- A touchdown above 3 m/s resolves as one impulse at the contact patch (restitution about 0.15). Fast approaches use pieces of at most 4 mm of travel. Stiff pad springs alone sank the quad by 28 mm and injected spin.
- A ground prop strike halves shaft speed and applies the reaction at the hub, so the quad can flip. Mirrored strikes cancel, and no energy is gained.
- Some tumbling after a flat drop is real: spinning-prop drag tilts a falling quad, and the CG sits 0.6 mm ahead of the feet. Do not tune it away.
- Presentation reuses the project crash kit ([quad_crash_fx.gd](../../app/vehicles/multirotor/quad_crash_fx.gd)), built while loading. Messages and sounds come once per prop and damage step; touches are paced at 0.12 s and impact messages at 1.2 s. Broken blades leave the model, and shake applies only to FPV and chase.

## 19. Turtle mode, sound mix and collision (DR-19e)

### 19.1 Turtle mode (crash flip)

- **Request:** F, or Y on a gamepad. It engages only on an arming edge; a request made while armed waits for the next one. An accepted arm cycle consumes it, and a restart or source change clears it.
- **Law** (`openrc-fc-acro-angle-turtle-v2`): motors opposite the stick run in reverse at −0.4 × √(stick beyond the 0.15 deadband), faded to 35% near vertical. They stop past vertical and latch off once upright (up > 0.8) until disarm.
- **Limits:** needs the damped bridge. A reversed prop keeps 35% of thrust and drag torque (estimate) and is exempt from strike laws, because the per-tick brake would stall every flip on grass. Turtle armed in the air reverses the motors, as on a real flight controller.
- **Check:** `test_mr_turtle`.

### 19.3 Sound mix

FPV levels, relative to the motor loop at hover (−21.5 dBFS, max 50 ms RMS): touches at 3/6/12 m/s sit 10/5/2 dB under, with strength (v/12)^0.6; a prop chip 8 dB under; the rattle 12 dB under for one chipped prop and 4 dB for one broken, with strength 0.5·√missing up to 0.8. Crash voices, motors and rattle share one distance law, `QuadCrashFx.VOICE_UNIT_SIZE_M`.

### 19.4 Collision volumes

- **Frame:** a box across the hubs, from the hull's top point to the feet. **Props:** thin discs with 3 mm half thickness. The former spheres left up to 7.7 cm of invisible cushion.
- Hubs, prop radius, feet and rest height match the ION R5 model within 1 mm.
- The pit-shelter roof and round-bale proxies follow their visuals. No tree or club-house proxy is on a race line.
- **Accepted limits:** a prop that breaks on an obstacle still kicks, one prop can be struck by an obstacle and the ground in the same tick, and quad and airplane terminal speeds are separate tables.

## 20. Grazes and material (DR-19f)

- **Friction:** a Coulomb impulse follows the normal impulse of a frame bounce (μ: leaves 0.3, gate fabric and foam airframes 0.4, others 0.5) and of a touchdown (`contacts.friction`). It is capped so it only removes energy and never closes a separating contact.
- **Local chips:** only spinning props whose disc reaches the contact (hub within prop radius + 2 cm), above 3 m/s along the normal; ground touchdowns from `crash_speed`.
- **Wear per tick** = 0.2 × ω/ω_hover × material × bite. Material: leaves 0.15, gate fabric 0.4, terrain and foam airframes 0.5, stakes, lamps and bales 0.6, hard 1. Bite: depth / 15 mm, at least 0.25.
- **Scrapes:** contact sliding above 2 m/s raises an event, limited on the ground to one per 0.1 s of simulation time; presentation paces it and shows no message.

A 1 m/s graze along a wall at 25 m/s left all four props above half health under v3; v2 destroyed them. Friction and damage remain unmeasured. Check: `test_mr_graded_crashes`.

## 21. Behavior to preserve from the 2026-11-17 audit

- A gate clipped while flying through still scores under path v2, and an unresolved crossing tells the pilot to fly straight through.
- Race results are saved outside the physics tick.
- Installing a collision world rebuilds both obstacle queries.
- A refused arm does not consume a turtle request.
- When the flight pad is unplugged, another connected controller takes over by saved profile, then radio, then known gamepad. A keyboard the pilot chose stays chosen.
- Fine contact pieces run only when a contact can begin in that tick.
- `RcInput.poll` keeps reading 128 buttons (17 µs), because radios expose 32 or more.

## 22. FPV forest flight and contact

DR-24-R1…R6 make Club Field trees flyable in free flight and local races. Trunks and major limbs are solid; leaves are permeable.

| Step | Behavior and checks |
| --- | --- |
| DR-24-R1/R2 · Geometry | Wood and leaves derive from the same placement and source model as each close tree: tapered trunks, up to six major limbs and baked 24³ leaf-density grids. Hedges and bushes are permeable envelopes. Regenerate and compare with `python tools/trees/fpv_profiles.py --check`. [Generator](../../tools/trees/fpv_profiles.py) · [Projection](../../app/scenery/fpv_forest.gd) · [Test](../../app/tests/test_fpv_tree_profiles.gd) |
| DR-24-R3 · Solid contact | Each tick sweeps the frame and spinning discs through translation and rotation; the earliest solid contact wins. Rim uncertainty is below 0.8 mm. [Frame sweep](../../app/sim/multirotor/frame_obstacle_contact.gd) · [Prop sweep](../../app/sim/multirotor/swept_prop_contact.gd) · [Test](../../app/tests/test_mr_frame_obstacle_contact.gd) |
| DR-24-R4 · Leaves | Both crash modes sample density at the hubs and apply an estimated dissipative force, integrated only up to the first solid contact. An off-center brush can turn the quad. [Test](../../app/tests/test_mr_forest.gd) |
| DR-24-R5 · View | Detailed trees follow the camera, entering at 18–40 m by quality with an 8 m exit margin; each one hides its distant card. Buffers are sized at field preparation. [Renderer](../../app/render/fpv_field_trees.gd) · [Test](../../app/tests/test_fpv_field_trees.gd) · [Slot cost](../research/drone-racing/2026-12-11-fpv-tree-slots.json) |
| DR-24-R6 · Race integration | Record keys include the course, effective obstacle inventory and impact law. A paused active race refuses a world replacement. [Session](../../app/sim/multirotor/session.gd) · [Course preparation](../../app/sim/race/track.gd) |

One conservative rejection covers the frame and props before shape sweeps. On a Ryzen 9 5900X the GDScript scenery callback took 9 µs p95 over open ground and 17 µs above the grove at 40 m/s, and 0.54–1.25 ms on a trunk approach. Those figures cover the callback, not the whole tick. [Benchmark](../../app/tests/bench_mr_forest.gd)

### Remaining acceptance

- Measure whole-tick p50/p95/p99 and rendered-frame p95 on named hardware at 1920×1080 in open air, a dense crown and a cold grove, against the §11 budgets.
- Have an Acro pilot fly a held-out slalom both ways and distinguish clean passage, leaves, a prop clip and a trunk strike. Tune leaf resistance from that evidence. Small plants and fine twigs are below the current detail.
- The law resolves the first solid hit in a tick. Integrating the time left after a rebound, and ordering it against terrain, water and gate scoring, is separate work. Blade-specific leaf wear, animated brush feedback and rustle are also open. [Numerical checks](../tools/physics.md#numerical-change-checks)
