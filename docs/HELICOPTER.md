# RC helicopters · guide

One helicopter is flyable today: **RC Helicopter Research Trainer** (`xcell-60-research`). The articulated electric **HX-700** can be inspected and run on laboratory stands, but the flight session refuses it. The [HELI plan](plans/helicopter.md) owns open work, acceptance and the order of the HX-700 release.

| What you can do | What it represents |
| --- | --- |
| [Fly the research trainer](#historical-playable-reference-start-and-controls) | Published X-Cell .60 SE physics with estimated assistance and drive, shown with the first HX-700 visual. |
| [Inspect the articulated HX-700](#advanced-inspector-and-candidate) | A driven mechanism and an elastic bench. It is not a flight model. |
| [Run the HX-700 stands](#hx-700-laboratory-stands) | Servo, linkage, sampled controller and radio experiments without flight. |
| [Try a converted ClearView helicopter](../app/workshop/creator/clearview/heli_donor.gd) | Appearance only. It flies with the X-Cell's mass, rotors and skids. The visual is scaled when the main-radius ratio falls outside 1/1.5 to 1.5. [Creator restrictions](../app/workshop/creator/source_installation.gd) |

**Sections:** [controls](#historical-playable-reference-start-and-controls) · [radio and modes](#radio-and-pitch-curves) · [impacts](#impacts-and-wreckage) · [night flight](#night-flight) · [physics](#physics-and-state) · [recording and replay](#data-recording-and-replay) · [HX-700](#advanced-inspector-and-candidate) · [limits](#limits)

<a id="historical-playable-reference-start-and-controls"></a>

## Fly the research trainer

Select **RC Helicopter Research Trainer** on Home.

- **Club Field** starts on a flat grass pad at north 6 m, east 0 m, facing east beside the runway midpoint. Choose **Start: hover** for airborne practice.
- **Green paradise** offers hover only.
- To change landscape, use **End flight → Home**.
- **Weather:** steady wind and repeatable gusts work. Home removes turbulence, and vertical atmosphere profiles are unsupported. If the start is refused, reduce wind speed or gust strength. The [startup check](#low-speed-and-wake-boundaries) counts delayed gusts too, because you can release hold at any time.

To take off from the pad:

1. Check for a stopped rotor, disarmed motor, hold engaged and zero pitch (about 17% stick on Normal).
2. Center cyclic and yaw. Press **B** to arm, then **H** to release hold.
3. Wait for **GOVERNED**, then raise collective with **W**. The startup ramp takes 12 s.

Reduce collective as you slow down near the ground. At the same height the ground cushion strengthens as drift decreases. A firm arrival can flex the skids and lift them off the surface again.

### Controls

| Keyboard | Action |
| --- | --- |
| Arrows, A/D, W/S | Cyclic, yaw and collective. Up pitches the nose down, Down pitches it up. |
| B, H | Arm/disarm and toggle rotor hold. In hold the rotor coasts without drive. |
| G, I | Toggle trainer/direct cyclic and request a curve change. |
| P, Esc, R | Pause/resume, open the Pause menu and repeat the selected start. |
| C, Shift+C, 1/2/5 | Next camera, previous camera, pilot/chase/orbit. |
| =/−, Backspace | Adjust zoom, or return to the helicopter's own zoom. |
| K and Enter, L, T | Radio calibration, cycle lights, record a trace. |

Recognized gamepads get these defaults automatically:

| Action | Xbox / PlayStation |
| --- | --- |
| Arm / disarm | A / Cross |
| Engage / release rotor hold | B / Circle |
| Normal / idle-up curve | RB / R1 |
| Trainer / direct cyclic | Left stick click (L3) |
| Latched motor cut | LB / L1 |
| Camera | Y / Triangle |
| Restart selected flight, then Continue | View / Share or Create |
| Pause menu | Menu / Options |

Controller settings shows the active assignments. **Remap**, **Clear** and **Save** keep your choices, and the flight HUD shows the actual bindings. Raw radios and unmapped joysticks need manual configuration.

<a id="radio-switches"></a>

**Radio switches.** On a radio, arm, hold, mode, trainer and motor cut follow the position of their switch, and their keys do nothing. Use switches that stay where you leave them: a momentary one releases hold when you let go. To start, set hold ON and arm ON, then move hold to OFF.

- A flight from the pad always starts disarmed and in hold, whatever the arm and hold switches say. An airborne start is armed until you use the arm switch. Mode and trainer follow their switches from the start.
- A switch moved in Pause never starts the rotor. Move it back and forth after continuing.
- With the rotor running, Continue waits until hold and motor cut are OFF, and until an arm switch that you turned off is back ON.
- OpenRC cannot read a switch that has not moved since the radio was connected.

Gamepad and joystick buttons change state at each press.

Safety behavior:

- Release motor cut before releasing hold. Releasing cut alone never restarts the rotor.
- Pause, modal holds and controller loss block arming, hold release and curve or trainer changes.
- A radio must arm its input at low collective, then match the displayed zero pitch before the motor can arm. For an airborne start, or after the window loses focus, lower collective to arm the input, then return to the displayed value before resuming. A gamepad keeps the selected starting collective.
- Pause freezes simulation time and the startup ramp. Resume is explicit.

<a id="radio-and-pitch-curves"></a>

### Modes, curves and radio input

**Trainer** adds attitude and rate feedback through cyclic. **Direct cyclic** removes it. Both keep heading and rate feedback on the tail. Neither holds position or altitude, and direct cyclic is not an aerobatic controller: its tail feedback uses Euler heading, which is unsuitable inverted.

| Profile | Pitch demand at 0/25/50/75/100% stick | Drive fraction | Feedback |
| --- | --- | --- | --- |
| Trainer normal | −0.2, 0.1, 0.45, 0.7, 1 | 0.85 | Attitude up to 0.35 rad, rate demand up to 1.5 rad/s, tail heading and rate |
| Trainer idle-up | −1, −0.5, 0, 0.5, 1 | 1 | Same choices as normal |
| HX laboratory 3D | −1, −0.5, 0, 0.5, 1 | 1 | Body rates up to 6/6/4 rad/s, proportional cyclic, tail PI. Not flyable. |

Multiply the trainer pitch demand by 0.22 rad. On Normal, zero pitch is at 16.67% stick and mid-stick gives +5.67°. On idle-up, mid-stick gives 0°. Both curves use the same 167 rad/s governor target; 0.85 changes torque feed-forward, not head speed.

A curve change that would move pitch by more than 0.5° needs a second press of **I** or the mapped action. On a radio, flip the mode switch back and forth once. Check the pitch shown first. The proposal [expires if its inputs change](research/helicopter/HELI-20/README.md#current-mode-change-consent-heli-20-h04-2026-11-07).

Calibrated radio axes bypass gamepad deadzone and expo. The "throttle" input is the **collective stick**. The [EdgeTX starter](../app/input/edgetx_radio.gd) covers airplane and FPV layouts and has no helicopter layout. [Controller profiles](../app/input/controller_profile.gd) · [Actions](../app/input/controller_actions.gd)

### Launch directly

After [developer setup](TOOLS.md#developer-setup), run from the repository root. In PowerShell, set `$GodotWindows` to the pinned engine:

```powershell
& $GodotWindows --path app -- --aircraft=xcell-60-research
& $GodotWindows --path app -- --aircraft=xcell-60-research --start=airborne
```

On Linux use `"$(app/get-godot.sh)" --path app -- --aircraft=xcell-60-research`.

`--trace` and `--capture` start airborne unless you pass `--start=ground`. `--alt` implies an airborne start and conflicts with a ground start.

## Impacts and wreckage

Gentle landings and ordinary skid support create no wreckage. A terminal impact cuts the motor and replaces the model with loose parts. **P** pauses the aftermath, **Esc** opens the menu and **R** restores the selected start.

- **Detection.** The report names the struck component, contact point, normal and speed. Body probes sweep against terrain and obstacle proxies. Over solid terrain the fast main disc follows the body and interpolates its tilt between the two flap states. Stopped or slow rotors use finite blades at the end-of-tick phase. Onset is bracketed within 2⁻¹⁶ of a tick. A search that cannot prove clearance or contact order refuses the tick.
- **Thresholds.** Skids fail beyond 40 mm of travel normal to the surface. A boom, fin or rotor can hit first. The disc check applies from 20 rad/s on each rotor, which the tail reaches at only about 4.29 rad/s of main-shaft speed. These are estimates, not fracture limits.
- **Water.** The session checks hull, skids and rotor discs against the moving lake surface. A conservative thickness covers changes in main disc tilt. Possible contact or an unresolved sweep refuses the tick. There is no water landing.
- **Wreckage.** Parts release by contact and estimated severity. Blades keep tangential motion bounded by their share of shaft energy. Dust, chips and sounds continue while the flight solver is stopped. The grey plume is fracture dust. No battery fire is shown, because this aircraft declares no crash battery.

Debris, severity and effects are presentation estimates. Against scenery, a fast rotor disc is approximated by 32 padded diameters. Some slow-rotor, body and scenery contacts are still sampled rather than swept. [HELI-33 evidence](research/helicopter/HELI-33/README.md)

## Night flight

**L**, or the controller's light action, cycles **automatic → all → navigation → off**. Automatic fades the kit in as the sun falls from +3° to −4°. Lights work with the motor stopped. Direct launch accepts `--heli-lights=auto|all|nav|off`.

- Red marks the left side, green the right and white the tail. Warm strips outline the canopy and boom; blue-cyan strips outline the skids and fin.
- Main-blade LEDs look amber from above and blue-cyan from below, and become arcs as the rotor speeds up.
- A landing lamp lights nearby ground. The red beacon flashes only while the motor is armed.
- Navigation mode keeps the position lights and armed beacon only.

The light kit changes no mass, aerodynamics or motor load. Use pilot zoom at long range: a 32° view at 100 m shows too few pixels to read attitude. [HELI-30 night evidence](research/helicopter/HELI-30-NIGHT/README.md)

## Physics and state

[HelicopterFlightSession](../app/sim/helicopter_flight_session.gd) installs the model, and [Simulation](../app/sim/simulation.gd) runs one float64 1/240 s transaction. [Flight dynamics](../app/physics/rotorcraft/flight_dynamics.gd) couples the controller, aerodynamics, shaft, body and contact in every RK stage. Pilot commands stay fixed over a tick.

The state has 13 body values and six rotor values: shaft speed, two flap harmonics, induced velocity, heading reference and yaw integral. Both starts carry eight additional skid friction strains so an airborne start can land and hold on the same pad. Telemetry, camera, sound and animation only read accepted state.

| Part | Implemented law |
| --- | --- |
| [Main rotor](../app/physics/rotorcraft/main_rotor.gd) | Mean untwisted disc with first-harmonic flapping, a hard thrust-coefficient cap and constant section drag. It follows the [Gavrilets X-Cell model](https://users.encs.concordia.ca/~bwgordon/mit_heli_report.pdf#page=1), simplified. |
| [Inflow](../app/physics/rotorcraft/inflow.gd) | Signed normal, transition and windmill-brake branches after [Johnson](https://ntrs.nasa.gov/citations/20060024029), with [wake lag](../app/physics/rotorcraft/dynamic_inflow.gd). The extra instability term is off. |
| Ground effect | [Hayden multiplier](research/helicopter/HELI-04/README.md) on target inflow. The [wake angle estimate](research/helicopter/HELI-20/landing-2026-12-27.md#ground-effect) weakens the correction with shaft-plane airspeed. Not qualified over water. |
| [Tail rotor](../app/physics/rotorcraft/tail_rotor.gd) | Geared to the main shaft, with linearized pitch and normal-flow response, a thrust cap and blockage. [HELI-06](research/helicopter/HELI-06/README.md) |
| [Airframe](../app/physics/rotorcraft/airframe.gd) | Drag areas plus fin and stabilizer forces with wake interference. [HELI-06b](research/helicopter/HELI-06b/README.md) |
| [Drive](../app/physics/rotorcraft/drive.gd) | Torque feed-forward plus a proportional governor, with torque and power limits. The motor and rotor share [one geared speed](../app/physics/rotorcraft/geared_coupling.gd). There is no battery and no freewheel. |
| [Skids](../app/physics/rotorcraft/skid_contact.gd) | [Progressive compression damping](research/helicopter/HELI-20/landing-2026-12-27.md), unilateral release and surface friction. The flat pad stores tangential strain. Other surfaces use sliding contact. |

The main-rotor law uses radians, positive shaft speed Ω, solidity σ, lift slope a and hub air velocity (u, v, w):

```text
μx = u/(ΩR)        μy = v/(ΩR)       μz = w/(ΩR)       μ² = μx² + μy²
λ = vi/(ΩR)        S = ρπR²(ΩR)²
CT = clamp((aσ/2)[θ75(1/3 + μ²/2) + (μz − λ)/2], −CTmax, CTmax)
CQ = CT(λ − μz) + CD0 σ(1 + 7μ²/3)/8
T = S CT           Qmain = S R CQ
n = normalize(−sin a1, sin b1, −cos a1 cos b1)
F = T n            M = rhub × F + (K b1, K a1, −sense Qmain)
dvi/dt = (vi_target − vi)/τ
τ = 0.849 R / [4 max(hypot(Vcross, vi + Vclimb), Vfloor)]     Vfloor = 0.1 m/s
```

The two flap states lag by `16/(γeffective Ω)`. Body rates subtract directly from the flap rates. Do not add a separate 90° phase rotation. The response to horizontal motion uses one wind direction. With positive flapback gain the disc tilts aft in forward flight and left in rightward flight. This also projects the axial-flow contribution into roll as the helicopter passes through pure sideflow.

At the tail hub, the air-relative velocity before interference is `(u − hq, v − Lr + hp, w + Lq)` for body rates `(p, q, r)`, aft distance L and height h above the center of gravity. Here u, v and w are measured at the center of gravity. A finite wake can enter, cross and leave the tail as the forward, lateral and vertical speeds change. The tail rotor, fin and stabilizer share an estimated downwash increment. [HELI-06d equations, comparisons and limits](research/helicopter/HELI-06d/README.md)

**Lake terrain.** Skids, impacts, ground effect, camera clearance and wreckage share one validated bank and lake bed. Pad starts need dry support.

**Native backend.** Ordinary flights on qualified Windows and Linux builds request the native rotor stage. macOS uses the GDScript reference. The tick integration is GDScript on every platform. Backend status shows the installed evaluator and any fallback reason. [Native guide](../research/native-kernel/README.md#normal-flight-backend-selection)

### Low-speed and wake boundaries

At low head speed the main and tail rotors blend an estimated startup law into the flight equations. The blend spans `Ωlo` to `Ωhi`:

```text
Ωhi = min(0.20 Ωnom, max(0.08 Ωnom, Vcross/(0.15 R)))        Ωlo = Ωhi/2
```

Strong crossflow can make the flight equations invalid inside that band: they reject μ² ≥ 2 and divide by `1 − μ²/2`. The pole reaches the lower join near **18.30 m/s** for the X-Cell and **21.77 m/s** for the HX. The tail reaches its trim cap at **15.449 m/s** (X-Cell) and **19.897 m/s** (HX). These describe the equations and are not safe weather limits.

A ground start is therefore refused before it begins when either check fails:

- **Main rotor:** the pole factor must stay positive at the lower join for both the mean wind and the peak gust.
- **Tail rotor:** the trim thrust coefficient must stay below its cap for the full wind magnitude at any heading.

The checks assume a stationary aircraft, so they can refuse a start that a lucky release would survive. Motion after release is still guarded: an invalid stage rolls the tick back. Airborne starts use their own trim checks. [Domain tests](../app/tests/test_heli_rotor_domain.gd) · [Refusal tests](../app/tests/test_heli_rotor_refusal.gd) · [Open low-speed work](plans/helicopter.md#low-speed-wake-and-descent)

### Lifecycle and constrained yaw

- **Start.** The ground start solves four-skid support with a stopped rotor and no wake. Arming needs hold, centered cyclic and yaw, and collective within 1° of zero pitch.
- **Spool.** A 12 s ramp begins when hold is released. GOVERNED needs the ramp finished and at least 95% of target speed. A 4 s ramp turned the aircraft about 155°, because the pad resists only about 3.65 N·m of yaw. [HELI-20](research/helicopter/HELI-20/README.md)
- **Stop.** A bounded event step locates the rotor stop inside a tick and prevents reverse rotation. Hold removes drive only. It is not a clutch, brake or qualified autorotation mode.
- **Tail reference.** The trainer takes a calm-air hover reference at 3 m to pre-compensate the tail. The yaw integral does not grow while skids are loaded.
- **Heading on the ground.** While a skid carries load, the trainer adopts the actual heading and clears the yaw integral if the tick began stopped, or if a manual yaw command is active and the rotor ends turning. This prevents a delayed opposite yaw after the skids release. Centered heading hold with a turning rotor and unloaded flight are unaffected. [Test](../app/tests/test_heli_ground_heading.gd) · [Collision order test](../app/tests/test_heli_scenery_response.gd)

## Data, recording and replay

**Aircraft data.** Regenerate both profiles and their shared schema with `python3 research/helicopter/xcell/derive.py` and `python3 research/helicopter/hx700/derive.py`. Do not edit the generated JSON. The loader rejects invalid units, evidence, inertias, gearing, controller capabilities and contact values.

**Trace.** **T** records `openrc-helicopter-trace v2` with 46 columns of state, commands, loads, power, mode and rotor phase. Loads belong to the *start* of the interval: align them with `loads_t_s` and the state with `t_s`. Mixing the two shifts a response by 4.167 ms. Friction columns start at zero in the air and can change on landing. A failed recording cannot save a misleading partial trace, and a recovered prefix does not qualify a whole flight. [Recorder](../app/sim/rotorcraft_recorder.gd) · [Chunk recovery](research/memory-2026-11-08.md#interactive-telemetry-chunks--c7--heli-16-continuation)

**Checkpoint.** The reference writes `openrc-helicopter-checkpoint v10`. The native evaluator writes v11 with its backend identity. Both checkpoints and the v2 trace metadata identify the main rotor, tail rotor and wake laws. Reset the same aircraft and start before restoring. Restore checks aircraft, weather, field, lake, obstacles, trim, commands, phase, laws and lifecycle, then pauses. A failed restore changes nothing. Files from v1–v9 and earlier wake, contact or heading laws are refused. The current heading law is `loaded-skid-stopped-or-manual-yaw-v4`. Crashed sessions cannot save one.

Helicopters have no command-tape replay yet. [HELI-17a](plans/helicopter.md#recording-and-replay) proposes it. Fixed-wing [`.orfl` logs](FLIGHT-LOGGING.md) are separate.

<a id="advanced-inspector-and-candidate"></a>

## Articulated HX-700: inspector and candidate

**Inspector.** In PowerShell, set `$GodotWindows` as above and run:

```powershell
& .\research\helicopter\inspect-mechanics.ps1 -Godot $GodotWindows
```

It shows collective, cyclic, four servo horns, nine rigid links and tail pitch with close cameras and slow rotation. Travel is ±13° collective, a 10° cyclic ring and ±20° tail. Select **Usar mando** to use the device configured on Home. Mode 2 uses left vertical for collective, left horizontal for tail and the right stick for cyclic. Mode 1 swaps the vertical functions. [Controls, sources and limits](../assets/aircraft/hx-700/articulated/README.md) · [Input and recovery](../assets/aircraft/hx-700/articulated/README.md#radio-gamepad-and-joystick-input) · [HELI-26a verification](research/helicopter/HELI-26a/README.md)

**Candidate.** `hx700_electric_3d_experimental.json` comes from `research/helicopter/hx700/derive.py`. The playable session refuses it until all [six flight gates](plans/helicopter.md#delivery-order-and-flight-admission) pass. It shares the X-Cell-derived rotor and tail equations.

| Candidate quantity | Evidence |
| --- | --- |
| 5.2 kg, 2,100 rpm, motor and tail ratios | Blender design declarations. Not measured. |
| Inertia, aerodynamic coefficients, controller gains, drive losses | Laboratory estimates |
| Skid contact points | Provisional, inherited from the older HELI-25 visual. The physical center of gravity is unknown. |
| Inspector elastic modes | A separate estimated experiment. They do not feed the flight contact law. [Elasticity](research/helicopter/HELI-26a/elasticity.md) |

## HX-700 laboratory stands

The stands exercise the path from command to blade without flight. No stand closes a physical gate: speeds, lags, loads and linkage compliance are synthetic or unmeasured. Run them from an imported checkout on an eligible host. The [checked runner](tools/shared.md#one-godot-script) reports script errors.

```sh
stand=servo   # servo, linkage, fbl or radio
report="$(mktemp -d)/$stand.json"
python3 tools/godot/run_checked.py --timeout 90 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/helicopter/hx700/${stand}_stand.gd" -- --out="$report"
```

For `radio`, add `--input="$PWD/research/helicopter/hx700/radio_example.json"` before `--out`. For `servo`, check the report with `python3 research/helicopter/hx700/verify_servo_stand.py "$report"`.

**Channel orders differ between stands. Do not transfer indices, signs or travel.**

| Stand | Channels |
| --- | --- |
| Normalized servo stand | Swash rise at front, rear-right, rear-left, then effective tail pitch in radians |
| Articulated linkage (r1) | Horn radians at front-left, front-right, rear, tail |

### Four-servo stand (HELI-13a)

The [held interval](../app/physics/rotorcraft/servo_interval.gd) samples the 3D controller once and holds four limited targets. Each servo then follows `dx/dt = clamp((u−x)/τ, −vmax, +vmax)` from its own position. Zero rate holds position and zero lag gives pure slew. The [stand](../research/helicopter/hx700/servo_stand.gd) runs collective, mixed, reversal and release commands and reports targets, achieved positions, blade pitch, flap rates and thrust.

The [independent check](../research/helicopter/hx700/verify_servo_stand.py) integrates the same equation with RK4 at 960, 3,840 and 15,360 Hz. Error must fall and end below 10⁻⁶ in each channel's units. Airspeed, body rates and wake are fixed at zero, so thrust shows pitch sensitivity only. [Tests](../app/tests/test_heli_servo_interval.gd)

### Achieved horn and blade motion (HELI-13a)

The [linkage stand](../research/helicopter/hx700/linkage_stand.gd) applies the same servo response to horn angles and solves the real rig geometry.

1. The [float64 solver](../app/physics/rotorcraft/hx700_linkage.gd) accepts ±13° collective, ±10° cyclic on each axis and ±20° tail. It applies the 10° cyclic ring and the 53.13° virtual phase once, and refuses horn targets beyond ±40°.
2. It solves the swash, both grip links and the tail chain from achieved horn positions. It refuses unreachable poses and any rod error above 10⁻¹⁰ m.
3. Each quarter-second command ends with a projection of blade pitch onto mean, cosine and sine terms, plus the largest residual. The phase reference is the drawn shaft, not aerodynamic azimuth.

The [regression](../app/tests/test_heli_hx700_linkage.gd) compares 44 captured Blender poses within 2 × 10⁻⁵ rad and 2 µm. It shows agreement with this rig revision, not manufacturing tolerance or backlash.

### Sampled HX-700 controller (HELI-15c)

The [sampled controller](../app/physics/rotorcraft/sampled_fbl.gd) connects the laboratory gains and 3D curve to the linkage. Body rates and shaft phase are prescribed, so the motion does not feed back into the gyro.

| Stage | Contract |
| --- | --- |
| Input at tick k | Receiver and gyro samples both carry k. Commands are in [−1, 1] and body rates in rad/s. Stale, future, malformed or replaced sources are rejected. |
| Controller at 240 Hz | The first measurement primes the gyro filter, whose weight is `1 − exp(−2πf/240)`; zero cutoff bypasses it. Rate limits, yaw deadzone, proportional cyclic and tail PI use the previous integral. There is no heading hold or leveling. |
| Allocation | Demands go directly to the articulated mixer, once. The ±0.24 rad collective request is traced, then limited to ±13°. |
| Servo timing | Targets latch every 1, 2 or 4 ticks from tick zero. Horns keep moving at 240 Hz. |
| Integral | Growth stops when a tail stop, jam or slew limit blocks the demand. It may still unwind. |
| Acceptance | A successful step returns tick k + 1 and a new in-memory state. A late refusal leaves the earlier frame reusable. No checkpoint or replay file is written. |

The [stand](../research/helicopter/hx700/fbl_stand.gd) writes six one-second traces: 60, 120 and 240 Hz servo updates with the gyro filter off or at 20 Hz. Compare `input_tick` with endpoint `tick`. The first horn motion appears 4, 2 or 1 ticks after the first stick step for those rates, excluding USB and display delay. [Regression](../app/tests/test_heli_sampled_fbl.gd)

### Eight-channel radio monitor (HELI-15c)

The [monitor](../app/input/hx700_radio_monitor.gd) takes a complete receiver sample per tick and drives the sampled controller. It has no connection to a real radio, motor or flight. Copy the [example tape](../research/helicopter/hx700/radio_example.json) to try other mappings and switch sequences.

Each array in `runs` starts a new receiver generation. Each row holds eight values in [−1, 1] in `channel_order`. The example uses CH1 roll, CH2 nose-up pitch, CH3 drive, CH4 yaw, CH5 arm, CH6 signed collective, CH7 bank and CH8 hold. Inputs must be linear: the simulator owns curves, rates and mixing, and cannot detect hidden transmitter shaping.

| Function | Behavior |
| --- | --- |
| Cyclic and yaw | The bank selects one of three rate fractions, applied after the yaw deadzone and before gyro subtraction. Banks change at ±0.6 and return to center within ±0.4. |
| Pickup | Zero drive, cyclic and yaw within ±0.05 and requested collective within 1° of zero pitch. Blades may still be moving. |
| Arm and hold | A switch takes an endpoint at magnitude 0.8 and keeps it down to 0.6. First show arm off with hold on, then arm, then release hold on a later sample. A refused edge needs a fresh switch movement. Disarm or hold removes the drive preview at once. |
| Motor | `motor_enabled` is always false. `drive_preview` only displays the accepted fraction. |
| Recovery | Loss, pause, focus change, bad data or a failed solve ends the run. Start again with a higher generation and repeat pickup. |

[Receiver regression](../app/tests/test_heli_radio_monitor.gd)

## Limits

- The trainer combines three sources: instrumented X-Cell physics, estimated assistance and drive, and an HX-700 visual with a flybarless head. It does not represent one real aircraft.
- Skid stiffness, friction, startup laws, impact thresholds and wreckage are estimates. Slope and water starts are unqualified.
- There is no blade stall, compressibility, elastic blade, battery, freewheel or qualified autorotation.
- No independent flight data validates the trainer or the HX candidate.

## Development

These headings keep older links working. The plan holds the content.

- <a id="delivery-order-and-flight-admission"></a>[Release order and the six HX-700 flight gates](plans/helicopter.md#delivery-order-and-flight-admission)
- <a id="achieved-actuators-and-articulated-hx-700"></a>[Achieved actuators and articulated HX-700 integration](plans/helicopter.md#achieved-actuators-and-articulated-hx-700)
- <a id="what-to-share-across-vehicles"></a>[What to share across vehicles](plans/helicopter.md#what-to-share-across-vehicles)
- <a id="verification-and-work-register"></a>[Verification and work register](plans/helicopter.md#verification-and-work-register)
