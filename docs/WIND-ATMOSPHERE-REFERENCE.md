# Wind, atmosphere and airflow: technical reference

This page describes the air that flight physics uses today: configuration, equations, vehicle limits, consumers and known defects. The [airfield wind plan](plans/rc-airfield-wind.md) owns open experiments, step IDs and qualification gates. The [roadmap](../ROADMAP.md) sets priority.

**In short**

- Weather is one validated object. It is fixed at reset and cannot change during a flight.
- Airplanes accept uniform wind, seeded turbulence, spatial wind, thermals and a vertical atmosphere. Other vehicles accept less.
- The laws are authored practice models. None is calibrated to a real airfield, and no preset has passed a pilot gate.
- Sky appearance, storms, birds and rain never change the physical air.

## Scope and architecture

| Part | Code | Job |
| --- | --- | --- |
| Configuration | [wind_config.gd](../app/physics/wind_config.gd) · [weather_presets.gd](../app/environment/weather_presets.gd) | Versioned objects, bounds and presets |
| Spatial configuration | [wind_spatial_config.gd](../app/physics/wind_spatial_config.gd) · [wind_spatial_presets.gd](../app/physics/wind_spatial_presets.gd) | Domain, profile, gusts, modes, thermals and band |
| Providers | [wind_field.gd](../app/physics/wind_field.gd) · [wind_spatial_field.gd](../app/physics/wind_spatial_field.gd) · [wind_thermal_field.gd](../app/physics/wind_thermal_field.gd) | Pure queries of velocity and air |
| Turbulence | [wind_turbulence.gd](../app/physics/wind_turbulence.gd) | Seeded temporal noise, owned by the session |
| Environment | [environment.gd](../app/sim/environment.gd) | `wind_world` and `air_world`; adds the noise once |
| Session | [flight_session.gd](../app/sim/flight_session.gd) | Setup, reset, starts, checkpoints and telemetry |
| Aircraft airflow | [air_data.gd](../app/physics/air_data.gd) · [wind_aircraft_flow.gd](../app/physics/wind_aircraft_flow.gd) | Wind relative to the body and to each station |
| Loads and wakes | [aero.gd](../app/physics/aero.gd) · [propulsion.gd](../app/physics/propulsion.gd) · [slipstream.gd](../app/physics/slipstream.gd) | Turn airflow into forces |
| Native | [nk_weather.hpp](../research/native-kernel/src/nk_weather.hpp) · [nk_spatial_weather.hpp](../research/native-kernel/src/nk_spatial_weather.hpp) · [nk_stage.hpp](../research/native-kernel/src/nk_stage.hpp) · [weather_adapter.gd](../app/sim/native/weather_adapter.gd) | Same laws in C++, checked against the reference |

Weather belongs to the model and session. The shared simulation kernel has no weather force.

### Frames, units and clock

World vectors are North, East, Down (NED) in metres and m/s. Body axes are forward, right, down. `q` rotates body to NED. Wind direction is the direction it comes **from**, clockwise from north.

```text
Wmean = [-U cos(theta), -U sin(theta), 0]
v_air,O = v_ground,O - R(q)^T W(xO,t)
TAS = |v_air,O|; qbar = rho TAS²/2
alpha = atan2(w,u); beta = atan2(v,sqrt(u²+w²))
```

Wind changes forces only through relative flow. There is no separate wind force, position drift or `dW/dt` term. Ground contact uses ground-relative velocity.

The tick is 240 Hz. Each RK stage samples its own position and time. `wind_at(t)` without a state uses the accepted endpoint, so it is not a historical-position query. Spatial world time is `simulation_time_s + epoch_offset_s`. Pausing freezes the weather, and a reset repeats it.

## Configuration and admission

Unknown or missing keys, wrong types, nonfinite values and unknown versions are refused.

| Format | Adds | Limit |
| --- | --- | --- |
| `openrc-weather v1` | Mean wind and a repeating cosine gust | No noise or custom air |
| v2 | Three-component temporal turbulence | Same value everywhere in space |
| v3 | `reference` or `custom` uniform air | Fixed for the flight |
| v4 | `standard_column` air | Dry standard air by altitude |
| v5 | A nested spatial field: v1 background, v2 with thermals, or v3 with one traveling band | Legacy mean, gust and noise must be zero |

Ranges for v1–v4: speed 0–15 m/s, horizontal gust 0–8 m/s, upward gust ±8 m/s, gust duration 0.5–20 s, period 0.5–120 s and at least the duration, delay 0–3,600 s, noise RMS 0–3 m/s per axis, correlation time 0.2–30 s, uint32 seed.

**Defaults.** New interactive profiles use **Normal**: 1.5 m/s from 070°, a 4.5 s gust every 12 s, and light turbulence. On the eastbound Club runway that is 1.41 m/s of headwind and 0.51 m/s from the left. Saved weather wins. Direct technical flights start calm. On macOS ARM64, Normal runs on the GDScript reference, because native coverage there admits only screened presets. [Mac coverage](../research/native-kernel/README.md#experimental-macos-arm64)

**Quick presets.** Home offers calm, gentle practice, normal, steady, crosswind, gusty, updraft and turbulent in one step. Rotorcraft skip turbulent. [wind_presets.gd](../app/ui/wind_presets.gd)

### Spatial parameters

`resolve` in the spatial configuration owns all limits. "Height" means height above a flat plane at `ground_down_m = 0`, not above terrain.

| Group | Bounds (default) |
| --- | --- |
| Identity | uint32 seed and world epoch, epoch offset 0–86,400 s. A SHA-256 over the full configuration identifies the field |
| Domain | North/east half-extents 100–10,000 m (10,000), height 20–1,000 m (200), horizon 60–86,400 s (86,400), gust wall transition 0.1–50 m (3) |
| Profile | Reference speed 0–20 m/s (0) at 0.1–200 m (10), roughness 0.001–0.5 m (0.03), displacement 0–20 m (0), wall join 0.1–100 m (0.3), surface top 1–500 m (80), join thickness 0.1–200 m (20), free-air wind ±30 m/s |
| Layers | At most 16, ordered and separate. Half-thickness 0.1–100 m, ±5 m/s per component |
| Gusts | At most 32 horizontal events, ±2.5 m/s per component, 0.1–120 s, four at once, amplitudes summing to ≤8 m/s |
| Traveling band (v3) | One band, law `traveling-transverse-c2-v1`: unit normal, origin ±20,000 m, width 1–200 m, speed ±15 m/s, amplitude ±2.5 m/s. No thermals |
| Turbulence modes | Nominal RMS 0–1 m/s (0), 8–64 modes (24), wavelengths from 2–100 m (5) to 2–500 m (50), coherence 0.1–600 s (4) |
| Thermals (v2) | At most 16 cells, four at once. Radius 10–80 m, top 200–1,200 m and inside the domain, life 120–720 s, peak ±3 m/s, summed peaks ≤6 m/s, drift ±20 m/s |

A thermal needs `max(|c0|, |c0 + drift × duration|) + 5R ≤ half_extent` on each axis. A query outside the domain returns invalid wind, and the flight step is refused. Nothing clamps an aircraft back into valid weather.

The spatial presets come from `entries()` in [wind_spatial_presets.gd](../app/physics/wind_spatial_presets.gd): light training, light breeze, crosswind, gusty, shear, thermal soaring and strong wind. Ridge lift, terrain rotor and valley wind are listed as unavailable. The "Realistic" label is a name, not a validation. Gusty has 24 events and ends near 1,797 s; it does not repeat. The thermal preset has one cell, born at 15 s, with a 360 s life, 35 m radius, 200 m top and 1.2 m/s peak.

## Implemented field equations

### Uniform mean and repeating gust

After the delay, `p = fposmod(t-delay, period)`. Inside a pulse, `g = 0.5*(1-cos(2*pi*p/duration))`; otherwise `g = 0`. The wind is `Wmean + g*[-G cos(theta), -G sin(theta), -Gup]`. The set speed is the background, not the time average. The "updraft" preset is uniform rising air, not a thermal.

### Temporal OU turbulence

```text
a = exp(-dt/tau)
x_next = a*x + sigma*sqrt(max(0,1-a*a))*normal
```

The first state is already random. The session keeps the previous and current samples, and stages interpolate between them. A refused step consumes no random numbers. Interpolation lowers the variance inside a tick. This is a practice model with one time constant. It is not Dryden, and every station sees the same value. Restoring a flight needs the saved generator state, not only the seed.

### Spatial background, layers and gusts

With `h = -D` and `S(s) = s³(10-15s+6s²)`:

```text
U(h) = Uref * log((h-d)/z0) / log((href-d)/z0)
Wlog = [-U(h)*cos(theta), -U(h)*sin(theta), 0]
```

Below the wall height a cubic joins the profile to zero wind at the ground. Above the surface top it blends to a constant free-air wind. Each layer adds `deltaW*(1-S(|h-center|/half_thickness))`.

A gust event adds its horizontal amplitude times `B(s) = 64*s³*(1-s)³`, times `S(h/ground_transition_height)`. It affects the whole horizontal plane at once.

The traveling band has unit normal `n = (nN,nE)`. Its leading edge is at `origin_normal_m + speed_mps * epoch_time`, and `s` is the distance past the edge divided by the width. Inside the band it adds `(-nE,nN) * amplitude_mps * B(s) * S(h/ground_transition_height)`. The flow runs along the band, so it creates no air. A mast, wing and tail meet it at different times. [Fly it](plans/rc-airfield-wind.md#fly-the-crosswind-approach)

### Finite-mode spatial perturbations

Seed and epoch fix every mode once. Wavelengths are spread evenly in log space. For each mode, `k = 2*pi/lambda`, `kz/k` lies in `[0.5,1)`, and the horizontal potential axis is `a = (aN,aE)`.

```text
c = -aE*kN + aN*kE
A = 2*sigma / sqrt(mode_count) / sqrt(kz²+c²)
omega = signed(2*pi/coherence)*(0.5+u) - kN*Wref,N - kE*Wref,E
phi = kN*N + kE*E + phase0 + omega*epoch
f(h) = S(kz*h/(2*pi))*sin(kz*h)
Wmode = [aE*A*f'(h)*cos(phi), -aN*A*f'(h)*cos(phi), A*f(h)*c*sin(phi)]
```

`f'` includes the wall taper, which keeps the field divergence-free. The nominal RMS is not a guaranteed local or component RMS. The coherence time sets mode frequencies, not a decay time. The field is not a Dryden or von Kármán spectrum.

### Balanced kinematic thermals

A drifting cell uses one streamfunction, with age fraction `s`, distance `r`, radius `R`, top `H` and signed peak `P`:

```text
L(t) = 64*s³*(1-s)³                        inside the lifetime
w(h) = P*sin²(pi*h/H)                      inside 0<h<H
T(r) = 1 for r≤4R; 1-S(r/R-4) for 4R<r<5R; 0 outside
Psi = 0.5*L*w(h)*r²*exp(-r²/R²)*T(r)
u_r = -(1/r)*dPsi/dh
u_up = (1/r)*dPsi/dr
W = [u_r*offsetN/r, u_r*offsetE/r, -u_up]
```

The core rises and a surrounding ring sinks, so the volume flux closes. On the axis `u_up = L*w(h)`. Cells add linearly. Temperature, cloud, sun and terrain do not drive them. The flow conserves volume, not mass, when the air density varies with height (F11).

### Atmosphere

[atmosphere.gd](../app/physics/atmosphere.gd) has three routes:

- `standard()`: the rounded reference, 1.225 kg/m³, 101,325 Pa, 288.15 K. The density is not recomputed.
- `evaluate(elevation, temp, QNH, RH)`: uniform custom air. Elevation −500 to 4,000 m, −20 to 45 °C, QNH 870–1,085 hPa, humidity 0–100% over liquid water.
- `standard_column(altitude)`: dry standard air, −500 to 11,000 m. Custom temperature, QNH and humidity are kept but not used.

With `Re=6356766 m`, `g0=9.80665`, `L=0.0065 K/m`, `Rd=287.05287`, `Rv=461.523329`, `T0=288.15`:

```text
Hgeo = Re*z/(Re+z)
b = g0/(Rd*L)
p_custom = 100*QNH*(1-L*Hgeo/T0)^b
T_custom = temp_C+273.15
e_sat = 611.21*exp((18.678-temp_C/234.5)*temp_C/(257.14+temp_C))
e = RH/100*e_sat
rho_dry = (p-e)/(Rd*T); rho = rho_dry + e/(Rv*T)
sigma = rho/1.225; engine_charge_ratio = rho_dry/1.225
T_column = T0-L*Hgeo; p_column = 101325*(T_column/T0)^b; e_column=0
rho0 = 101325/(Rd*T0); Hrho = T0/L*(1-(rho/rho0)^(1/(b-1))); zrho = Re*Hrho/(Re-Hrho)
```

`zrho` is density altitude, a diagnostic. EAS is `TAS*sqrt(rho/1.225)`. Airplanes sample density once per stage at the datum. Field elevation changes the air, not the terrain height.

## Airflow, loads and induced flow

### Fixed-wing station ownership

```text
x_i = x_O + R*r_i
delta_i = R^T*(W_O-W_i)
v_air,i = v_air,O + omega_body × r_i + delta_i
```

There are six wing stations, one horizontal tail, one vertical tail and an optional propulsion point. Powered spatial stages require the propulsion point. Tailless aircraft use their swept wing positions and leave the tail slot at zero. Winglets share one vertical station. Rotation enters once. Moving fuel changes the mass and moment transform, never the weather datum.

### Aerodynamic baseline and matched correction

```text
Lspatial = Lbaseline
         + Lraw_sections(v_reference + station_delta, held_wake)
         - Lraw_sections(v_reference,                 held_wake)
```

The baseline keeps the normal aircraft law. The two extra passes share density, controls, state and wing wake, so only the wind difference adds load. With zero differences the baseline is unchanged. The wake is held, so a gradient does not alter downwash at the tail. Finite results in strong gradients do not prove correct stalled flow.

### Propulsion and wake interfaces

| Consumer | Airflow used |
| --- | --- |
| [propulsion.gd](../app/physics/propulsion.gd) | Hub flow including `omega × r` on stage receipts. Prop maps use axial advance clipped at zero |
| Glow, electric and shaft drives in [dynamics.gd](../app/physics/dynamics.gd) | Detailed drives and all spatial stages use hub or intake air. Older shaft routes use datum air. Engine charge is separate from air density |
| [turbine.gd](../app/physics/turbine.gd) | Intake air, gross thrust and captured-air momentum |
| [slipstream.gd](../app/physics/slipstream.gd) | Tail wash with `vi = 0.5*(sqrt(max(u²+2*T/(rho*A),0))-u)`. Does not reach other vehicles |
| [wash_transport.gd](../app/physics/wash_transport.gd) | Optional delay between propeller and tail |
| [ground_effect.gd](../app/physics/ground_effect.gd) | Proximity correction only; it creates no wind |

Choosing spatial weather also chooses the point-inflow law, even when the wind is zero. Loads at a nonzero body rate can then differ from the older route.

<a id="helicopter-multirotor-and-ground-vehicles"></a>

### Helicopter, multirotor, airship and ground vehicles

| Vehicle | Accepted air | Known limits |
| --- | --- | --- |
| Helicopter · [session](../app/sim/helicopter_flight_session.gd) | Mean wind, repeating gusts, uniform custom air | Refuses spatial wind, turbulence and vertical air. One wind sample for the whole rotor. Inflow lag, low-RPM blend and vortex-ring handling are chosen approximations. [Inflow](../app/physics/rotorcraft/inflow.gd) · [dynamic inflow](../app/physics/rotorcraft/dynamic_inflow.gd) · [main rotor](../app/physics/rotorcraft/main_rotor.gd) |
| FPV quad · [session](../app/sim/multirotor/session.gd) | Calm or steady uniform wind up to 8 m/s | Density affects airframe drag. Rotor thrust and torque follow the air speed at each hub and ignore density. Flights started from Home are always calm. [Rotor](../app/physics/multirotor/rotor.gd) |
| Airship · [session](../app/sim/airship/session.gd) | Calm or steady uniform wind up to 4 m/s | Density is fixed at release. [Hull law](../app/physics/airship/airship_dynamics.gd) |
| Ground vehicles · [session](../app/sim/ground_vehicle/session.gd) | None | No aerodynamic wind load |

## Lifecycle, publication and reproducibility

- `setup_weather` validates first and refuses changes after tick zero. Reads wait until the reset completes.
- An airborne start trims in still relative air, then adds the local wind to ground velocity. It does not solve for a gradient. A runway start refuses an equilibrium it cannot support.
- Hand launches are ground-relative throws. See F17.
- Invalid wind, air or loads reject the whole step and restore the last accepted state.

| Record | Weather content |
| --- | --- |
| Checkpoint | Spatial weather uses `openrc-flight-checkpoint v12` with the field hash, epoch and laws. Out-of-trim (v13) and native (v14) wrappers can add to it |
| CSV trace | Spatial flights use trace v16. Trace v17 is the fixed-brake wrapper. The k1 load belongs to the previous state and time |
| Flight log (ORFL) | Full weather, checkpoint and solver identity. Exact replay needs the same source and runtime. [Workflow](FLIGHT-LOGGING.md) |
| Preferences | Spatial weather saves with schema 6. Schema 7 also stores an exact-weather witness. [preferences_file.gd](../app/app_state/preferences_file.gd) |

Native flight receives resolved modes and the prepared turbulence interval; it has no second random generator. A reference-only test does not prove native parity. The oracles are [weather_oracle.gd](../research/native-kernel/weather_oracle.gd) and [weather_stage_oracle.gd](../research/native-kernel/weather_stage_oracle.gd), the latter with `include-spatial=true`.

## UI, scenarios, companions and presentation

| Consumer | Behavior |
| --- | --- |
| [Airplane CLI](../app/main.gd) | Presets, files and numeric options are validated. Helicopter launches ignore them (F03) |
| [Weather dialog](../app/ui/weather_dialog.gd) · [spatial controls](../app/ui/spatial_weather_controls.gd) | Draft with Apply and Cancel. Untouched values keep full precision. Editing a gust replaces the whole agenda, and the dialog says so |
| [Home](../app/app_root.gd) | Checks helicopter weather before launch and offers Review Conditions. Saved airplane turbulence is preserved |
| [Natural Random](../app/scenarios/natural_random.gd) | Uses v3 weather only |
| [Companions](../app/ai/companions/manager.gd) | Refuse v5 and strong weather. They share mean wind and gusts. Each has its own turbulence seed, derived so it never equals the player's. [seed_allocator.gd](../app/ai/companions/seed_allocator.gd) |
| [Windsock and flags](../app/render/field.gd) | Sample spatial wind at their own position. The sock can depend on frame rate (F09) |
| [Vegetation, campfire, smoke and sound](../app/main.gd) | Use the aircraft's wind (F08). Sock inflation uses its own motion |
| [Clouds](../app/render/weather/cloud_transport.gd) | *Follow wind* uses the configured mean or spatial reference. [Transport versions](plans/sky-clouds-weather.md#cloud-transport-and-restore) |
| Birds and storms | Visual only. Circling birds do not mark a thermal, and storms add no wind, rain load or downdraft |

## Findings

IDs come from the October 2026 audit. **Defect** is a wrong input or a contradiction. **Gap** is a promise the code does not enforce. **Limit** is a deliberately incomplete model. The plan step owns the repair.

| ID | Status in code | Plan step |
| --- | --- | --- |
| F01 · defect | A thermal's radial velocity has a slope kink at the floor and top, because `w` uses `sin²`. The comment in `wind_spatial_field.gd` that claims a smooth wall is wrong. Velocity itself is continuous | M5-W-AUD-12 |
| F02 | Fixed. Clouds follow the spatial reference wind | M5-W-AUD-05 |
| F03 · defect | `helicopter_main.gd` ignores `--weather` and weather files without a message | M5-W-AUD-03 |
| F04 | Fixed. Home and AppRoot share the helicopter's weather check. [Evidence](research/menu-investigations/UI-32/README.md#launch-recovery-and-saved-build-diagnostics-ui-32-r4-2026-11-07) | M5-W-AUD-04 |
| F05 · defect | The companion manager's snapshot of the player has no wind. The pilot code already reads one, and falls back to its own wind | M5-W-AUD-06 |
| F06 · gap | `matches_stage` compares state, density and a finite time. It cannot detect a stale time, model or provider. No live reuse was found | M5-W-AUD-10 |
| F07 · defect | Overlap checks use `t < start+duration`; the evaluators use `t-start < duration`. Rounding can admit a fifth event at a zero-strength endpoint | M5-W-AUD-11 |
| F08 · limit | One aircraft wind drives distant scenery and listener sound | M5-W-AUD-07 |
| F09 · defect | Windsock catch-up steps all use the newest wind, so motion depends on frame rate | M5-W-AUD-08 |
| F10 · limit | The default 200 m ceiling equals the thermal top, so a wing can leave the domain before the datum. An epoch offset shortens the horizon | M5-W-AUD-09 |
| F11 · limit | Vertical flow in a varying-density column does not conserve mass locally | M5-ATM-AUD-01 |
| F12 · limit | Mode RMS and coherence are nominal, not calibrated | M5-W-AUD-14, M5-W-AUD-22 |
| F13 · limit | Held wake, changed hub inflow and full-angle section loads are unvalidated in strong gradients | M5-W-AUD-15 to M5-W-AUD-18 |
| F14 · debt | GDScript and C++ repeat each law. `Environment.wind` ignores noise of the wrong length; `wind_world` refuses it. No batch sampling | M5-W-AUD-13, M5-W-AUD-21 |
| F15 · limit | The vehicle limits in the table above | M5-W-AUD-28 |
| F16 · limit | The "Realistic" label lacks measured support. The replaced gust agenda is now explained in the dialog | M5-W-AUD-09 |
| F17 · defect | Older weather formats start a hand launch from ground-relative speed and ignore the first turbulence sample. A gearless aircraft can start at the wrong RPM or face the wrong way | M5-W-AUD-04a |

Also absent: terrain height in spatial wind, obstacle wakes, shared aircraft wakes, live weather changes and a common world epoch for companions.

## Verification

The 31 October 2026 audit ran 24 focused programs: 4,579 checks, no failures. Those passes do not close the findings. [Commands and hashes](research/wind-implementation/audit-2026-10-31.json)

Main suites: [wind field](../app/tests/test_wind_field.gd) · [turbulence](../app/tests/test_wind_turbulence.gd) · [atmosphere](../app/tests/test_atmosphere.gd) · [column](../app/tests/test_atmosphere_column.gd) · [spatial field](../app/tests/test_spatial_wind_field.gd) · [spatial contract](../app/tests/test_spatial_wind_contract.gd) · [spatial session](../app/tests/test_spatial_weather_session.gd) · [thermal field](../app/tests/test_balanced_thermal_field.gd) · [aerodynamics](../app/tests/test_spatial_wind_aerodynamics.gd) · [propulsion flow](../app/tests/test_spatial_propulsion_flow.gd) · [world consumers](../app/tests/test_wind_world_consumers.gd)

## Historical evidence

Each entry applies only to its recorded source, engine and backend. Old timings are not current performance claims.

### Observer datum reuse (M5-W-AUD-22 / WOPT-02, 2026-11-09)

`observer_air_and_wind` gives the overlay its air data and datum wind from one observation. It removes one duplicate sample and keeps the old bytes. 161 overlay checks passed. No frame-time gain was measured. [Receipt](research/wind-implementation/M5-W05d-R6/wopt02-20261109.json)

### Thermal query reuse (M5-W-AUD-21 / WOPT-01, 2026-11-08)

`_cell_velocity` allocates its zero result only when needed and computes one sine once. 63,613 comparisons matched the old provider exactly. [Receipt](research/wind-implementation/M5-W05d-R6/wopt01-2026-11-08.json) · [Comparator](../research/wind/thermal_parity.gd)

### Evidence index

| Record | Files |
| --- | --- |
| <a id="evidence-wind-implementation"></a>M5-W01d · implementation index | [folder](research/wind-implementation) |
| <a id="evidence-wind-implementation-m5-w01a"></a><a id="evidence-wind-m5-w01a"></a>M5-W01a | [folder](../research/wind/M5-W01a) |
| <a id="evidence-wind-implementation-m5-w03b"></a>M5-W03b | [folder](../research/wind/M5-W03b) |
| <a id="evidence-wind-implementation-m5-w04a"></a>M5-W04a | [folder](research/wind-implementation/M5-W04a) |
| <a id="evidence-wind-implementation-m5-w04b-r1"></a>M5-W04b-R1 | [folder](research/wind-implementation/M5-W04b-R1) |
| <a id="evidence-wind-implementation-m5-w05b-r1"></a>M5-W05b-R1 | [folder](research/wind-implementation/M5-W05b-R1) |
| <a id="evidence-wind-implementation-m5-w05c-r1"></a>M5-W05c-R1 | [folder](research/wind-implementation/M5-W05c-R1) |
| <a id="evidence-wind-implementation-m5-w05c-r2"></a>M5-W05c-R2 | [folder](research/wind-implementation/M5-W05c-R2) |
| <a id="evidence-wind-implementation-m5-w05d-r1"></a>M5-W05d-R1 | [folder](research/wind-implementation/M5-W05d-R1) |
| <a id="evidence-wind-implementation-m5-w05d-r2"></a>M5-W05d-R2 | [folder](research/wind-implementation/M5-W05d-R2) |
| <a id="evidence-wind-implementation-m5-w05d-r3"></a>M5-W05d-R3 | [folder](research/wind-implementation/M5-W05d-R3) |
| <a id="evidence-wind-implementation-m5-w05d-r4"></a>M5-W05d-R4 | [folder](research/wind-implementation/M5-W05d-R4) |
| <a id="evidence-wind-implementation-m5-w05d-r5"></a>M5-W05d-R5 · untimed workloads | [folder](research/wind-implementation/M5-W05d-R5) |
| <a id="evidence-wind-implementation-m5-w05d-r6"></a>M5-W05d-R6 · one timing pair is contaminated | [folder](research/wind-implementation/M5-W05d-R6) |
| <a id="evidence-wind-investigations"></a>Wind investigations | [folder](research/wind-investigations) |
| <a id="evidence-atmosphere-m5-atm-1-kernel"></a><a id="evidence-atmosphere-m5-atm-1-sources"></a>M5-ATM-1 · formula check | [folder](research/atmosphere/M5-ATM-1/kernel) |
| <a id="evidence-atmosphere-m5-atm-2"></a>M5-ATM-2 | [folder](research/atmosphere/M5-ATM-2) |
| <a id="evidence-weather-publication"></a>GP-14h · weather publication | [folder](research/ground-physics/GP-14/evidence/weather-publication) |
| <a id="evidence-atmosphere-reset-baseline"></a>LU-06 · trim refusal in extreme air | [folder](research/landscape-upgrade/LU-06) |
| <a id="evidence-wind-godot-integration"></a><a id="evidence-wind-physics-primary-sources"></a><a id="evidence-roadmap-investigations-07-atmosphere-wind-turbulence"></a>Retired notes | Early Godot integration, physics-source and roadmap notes were merged into this page. Their text is in Git history |
| <a id="evidence-wind-source-collection"></a>Measured wind, thermal and terrain sources | [Catalog with licenses and limits](research/flight-dynamics/rc-validation-library-2026-10-18/wind-weather/sources.json) |

### Primary sources

**Atmosphere:** [U.S. Standard Atmosphere 1976](https://ntrs.nasa.gov/api/citations/19770009539/downloads/19770009539.pdf) · [water vapor formulas](https://www.eol.ucar.edu/data-software/conventions-and-standards/water-vapor-pressure-formulations) · [moist air density, CIPM-2007](https://www.nist.gov/system/files/documents/calibrations/CIPM-2007.pdf) · [NWS TM-215, density altitude](https://www.weather.gov/media/wrh/online_publications/TMs/TM-215.pdf) · [NACA TR-426, humidity and engine power](https://ntrs.nasa.gov/archive/nasa/casi.ntrs.nasa.gov/19930091500.pdf) · [NDARC theory](https://rotorcraft.arc.nasa.gov/Publications/files/NDARCTheory_v1_6_938.pdf)

**Wind and gusts:** [NWS wind direction](https://forecast.weather.gov/glossary.php?word=WIND+DIRECTION) · [FAA AC 25.341-1, gust loads](https://www.faa.gov/documentLibrary/media/Advisory_Circular/AC_25_341-1.pdf) · [14 CFR 25.341](https://www.govinfo.gov/content/pkg/CFR-2022-title14-vol1/pdf/CFR-2022-title14-vol1-sec25-341.pdf) · [NASA-CR-2288, surface-layer shear and turbulence](https://ntrs.nasa.gov/citations/19730018294) · [Businger et al., flux profiles](https://doi.org/10.1175/1520-0469(1971)028%3C0181:FPRITA%3E2.0.CO;2) · [FAA AC 150/5345-27F, wind cones](https://www.faa.gov/documentLibrary/media/Advisory_Circular/150-5345-27F-Wind-Cone.pdf)

**Turbulence:** [NASA Dryden verification](https://ntrs.nasa.gov/citations/20190000875) · [NASA-TM-78141, turbulence simulation](https://ntrs.nasa.gov/archive/nasa/casi.ntrs.nasa.gov/19780004071.pdf) · [Yeager, NASA/CR-1998-206937](https://ntrs.nasa.gov/citations/19980028448) · [NASA-CR-2886, low-altitude measurements](https://ntrs.nasa.gov/citations/19770025195) · [NASA-CR-178288, spanwise gust gradients](https://ntrs.nasa.gov/citations/19880000625) · [Fung et al. 1992](https://doi.org/10.1017/S0022112092001423) · [Mann spectral tensor](https://doi.org/10.1017/S0022112094001886) · [TurbSim guide](https://www.nrel.gov/docs/libraries/wind-docs/turbsim_v2-00-pdf.pdf?sfvrsn=5a0a30f8_1)

**Thermals:** [Allen, NASA updraft model](https://ntrs.nasa.gov/citations/20060004052)
