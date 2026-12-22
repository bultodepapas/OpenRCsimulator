<a id="wind-atmosphere-and-airflow-phased-engineering-roadmap"></a>

# Airfield wind: practice conditions and qualification plan

This plan owns open wind, thermal and atmosphere work: the M5-W audit steps, the crosswind practice flights and the gates for promoting a preset. The [technical reference](../WIND-ATMOSPHERE-REFERENCE.md) describes the laws in use today and lists findings F01–F17. The [roadmap](../../ROADMAP.md) sets priority.

## Status

| Topic | State |
| --- | --- |
| Approaches in both runway directions, gusty final, traveling band, thermal transect | Available from the command line on the Jensen Ugly Stik |
| Traveling band law | Admitted as an opt-in law for flat-site fixed-wing practice |
| Turbulence spectrum | Keep the equal-mode spectrum. Field data did not justify a change |
| Thermals | Keep the single balanced cell. No evidence yet for a population or stronger low-level lift |
| Terrain, ridge, rotor, obstacle wakes | Research only. Not released |
| Pilot comparison deck | Ready. Human ratings are pending |
| **Open** | Field calibration, blinded pilot ratings, display-target timings and the audit steps below |

## Fly the crosswind approach

The aircraft starts 94 m before the threshold, 6 m above the field, trimmed at 12 m/s, with its heading corrected for the wind. The pilot flies the descent, flare and rollout. Restart repeats the same weather. A start with too much crosswind, or with no forward ground speed, is refused. [Setup](../../app/scenarios/runway_approach.gd)

```sh
"$(app/get-godot.sh)" --path app -- --approach=east --weather=spatial-crosswind-v1
```

Use `--approach=west` for the reciprocal final. Other conditions:

| Exercise | Options after `--` | What it teaches |
| --- | --- | --- |
| Head or tailwind | `--approach=west --weather=steady`, or `east` for the tailwind | 3 m/s from the west; ground speed at touchdown and roll distance |
| [Gusty final](../../app/data/scenarios/gusty_crosswind_final_v1.json) | `--approach=east --weather-file=res://data/scenarios/gusty_crosswind_final_v1.json` | 5 m/s north wind, twelve modes, and gusts peaking at 2.75, 7.5 and 15.5 s |
| [Traveling band](../../app/data/scenarios/traveling_crosswind_final_v1.json) | `--approach=east --weather-file=res://data/scenarios/traveling_crosswind_final_v1.json` | Flying into, with and out of a gust. The band is 200 m wide and moves east at 1 m/s |
| [Thermal transect](../../app/data/scenarios/convective_core_transect_v1.json) | `--alt=100 --weather-file=res://data/scenarios/convective_core_transect_v1.json` | Lift, then sink, across one 45 m cell |
| Control | `--approach=east --weather=calm` | Comparison |

### Repeat the measurements

Use a qualified Linux native build and a new output name each time.

```sh
mkdir -p tmp
python3 tools/godot/run_checked.py --timeout 600 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script res://tests/test_longitudinal_wind_landing.gd -- --backend=native --until-stop
python3 tools/godot/run_checked.py --timeout 360 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script res://tests/test_traveling_band_flight.gd -- --backend=native --contact-refinement --record="$PWD/tmp/band-native.orfl"
python3 tools/flight_log/flight_log.py replay tmp/band-native.orfl --godot "$(app/get-godot.sh)" --out tmp/band-native-replay
```

Other cards: [crosswind landing](../../app/tests/test_crosswind_landing.gd) · [band arrival](../../app/tests/test_traveling_crosswind_band.gd) · [thermal glide](../../app/tests/test_thermal_glide_card.gd) · [banked thermal glide](../../app/tests/test_banked_thermal_glide.gd)

### Measured Stik response

These are simulated results for the recorded build and test pilot, not measurements of a real aircraft. [Identities, hashes and errors](../../research/rc-airfield-wind/linux-flight-results.json)

| Wind | Final | Air-track correction | Touchdown drift | Max wheel sink |
| --- | --- | ---: | ---: | ---: |
| Uniform 1.5 m/s | East / West | −7.18° / +7.18° | +0.51 / −0.50 m/s | 0.35 m/s |
| Spatial 5 m/s at 10 m | East / West | −22.34° / +22.34° | +0.82 / −0.81 m/s | 0.39 m/s |

- With the same recorded commands, first contact was at −16.2 m with a 3 m/s headwind, +10.8 m in calm and +38.0 m with a tailwind. On a 500 m test strip the roll was 31.0, 87.9 and 232.6 m.
- Holding idle and neutral controls in the spatial crosswind ended with the airframe striking the ground, in both directions.
- In a dead-stick glide the Stik still sank at 0.29 m/s inside a 1.20 m/s core. Updraft speed is not climb rate.
- Refining the band flight from 240 to 960 Hz moved first contact by 28 ms. That matters when judging flare timing.
- The compared native and reference trajectories were identical.

## Public field comparisons and release decisions

| Data | Result | Decision |
| --- | --- | --- |
| [SPLASH sonic, 4.62 m](https://doi.org/10.5281/zenodo.10313895) | Band-energy error for equal modes, weighted modes and OU: 0.793, 0.722, 0.694 on the matched hour; 3.225, 4.597, 5.418 on the holdout | Keep the production spectrum. One sensor cannot settle wing-to-wing coherence |
| [HATS, two sonics 0.63 m apart](https://backend.orbit.dtu.dk/ws/files/132539279/Chougule_us_2017_JAS_buoyRDT_5param_.pdf#page=17) | Measured coherence read by eye: 0.15–0.35. Simulated: about 0.714 | The field is probably too coherent across a wing. The original records are needed to fit it |
| [Askervein hill](https://zenodo.org/records/4095052) | Speed-up error fell from 0.347 to 0.204 with a simple terrain fit; largest miss 0.424 | Keep the terrain model offline |
| [NASA soaring UAV](https://ntrs.nasa.gov/api/citations/20070005019/downloads/20070005019.pdf) | Mean gain 172 m over 23 thermals with a 0.4 m/s sink sailplane | Use each airframe's own banked sink. Do not apply this to the Stik |

[Reproduce the comparisons](../../research/rc-airfield-wind/field/README.md)

## Open work

Rules for every step:

- Freeze source, configuration, engine, backend and inputs first. Contract fixes, law changes and optimizations go in separate commits.
- A changed law gets a new version. Old recordings replay under their own law or are refused with a message.
- For forces or handling, compare a baseline and a candidate flight log on the same ticks and command tape, and record `solver_changed`. A changed start needs separate resets. [Workflow](../FLIGHT-LOGGING.md#compare-a-physics-change)
- A failed comparison narrows the claim or repairs the responsible law. Never add shake, attitude kicks, lift bonuses or weather multipliers per aircraft.
- `M5-W-AUD-22` names two things: the finished **WOPT-02 observer reuse**, and the open **Phase 5 field calibration**. Always say which one.

### Phase 0 — Freeze a useful baseline

| Step | Work | Done when |
| --- | --- | --- |
| M5-W-AUD-00 | Record provider, aircraft, session and native inputs for each run | A manifest identifies every input |
| M5-W-AUD-01 | Add failing tests for F01–F10 and a vehicle/weather route matrix | Each defect has a test that fails before its fix |
| M5-W-AUD-02 | Record calm, OU, spatial, gust, thermal and powered-gradient tapes for conventional, tailless, glow, shaft, electric and turbine aircraft | All replay exactly, and each tape is shown to meet its gust or gradient |

### Phase 1 — Correct route, cue and planning inputs

Physics laws stay unchanged.

| Step | Work | Done when |
| --- | --- | --- |
| M5-W-AUD-03 · F03 | Share the airplane's weather command-line parser with the helicopter launch | Helicopter options apply or fail visibly. No silent calm |
| M5-W-AUD-04a · F17 | Hand launch uses the initial combined wind for RPM and heading. Launch velocity stays ground-relative | MoonRunner headwind, tailwind and seeded turbulence starts match an independent calculation. Compare fresh resets, because replay does not rerun the start |
| M5-W-AUD-06 · F05 | Put the player's `wind_ned` at the common tick in the companion snapshot. The pilot code already reads it | Predictions use the player's wind. Observers change no physics or random state |
| M5-W-AUD-07 · F08 | Sample wind at the listener, vegetation and campfire instead of at the aircraft. Sock and flags already do this. Aircraft airflow sound stays separate | Moving the aircraft does not move fixed cues. Bad samples have a safe fallback. Reviewed at 1080p with sound |
| M5-W-AUD-08 · F09 | Remove the windsock's frame-rate dependence | 30, 60 and 144 FPS agree, or a stated bound holds. Pause, rewind and gaps over 0.5 s stay defined |
| M5-W-AUD-09 · F10, F16 | Show domain limits, usable horizon and finite gust or thermal life. Mark "Realistic" as unvalidated. The gust-replacement warning exists | Leaving the domain gives a clear message. Thermal scenarios have clearance above their useful region |

Smoke and debris may keep an approximate wind.

### Phase 2 — Enforce field and stage contracts

| Step | Work | Done when |
| --- | --- | --- |
| M5-W-AUD-10 · F06 | `matches_stage` also checks time, model and provider, including the native preview | Stale time, model or provider is refused. Valid reuse still works |
| M5-W-AUD-11 · F07 | Validation and evaluation use the same interval test | `start=.2, duration=.5, new_start=.7` and thermal `999.9, 120.2, 1120.1` agree. Other configurations keep their bytes |
| M5-W-AUD-12 · F01 | Correct the wrong smoothness comments. If smooth crossing is needed, use a height envelope whose first and second derivatives vanish at floor and top, under a new law name | Slopes, divergence and flux converge at `h=0,H` and `r=0,4R,5R` |
| M5-ATM-AUD-01 · F11 | Measure `div(rho W)` with the vertical air column. Accept a bound or build a density-weighted law | Mass residuals are reported on boxes that cut the core. Constant density gives the reference result |
| M5-W-AUD-13 · F14 | Settle the weak `Environment.wind` noise check | Both functions handle bad noise in a declared way. Valid input is unchanged |

### Phase 3 — Qualify numerics and force ownership

Required before claiming strong gradients, realistic soaring or more vehicles.

| Step | Work | Done when |
| --- | --- | --- |
| M5-W-AUD-14 · F12 | Measure component RMS, covariance, spectra and time behavior over several seeds | Results match independent finite-mode and OU statistics within stated uncertainty |
| M5-W-AUD-15 | Fly the same analytic field at 240, 480 and 960 Hz across joins, rings, gust ends and domain edges | Errors converge in a declared norm. Tolerances are fixed first. Do not claim fourth order |
| M5-W-AUD-16 | Add a ledger of each force's owner | The parts sum to the total. Rotation, wash and moment transfer each appear once. Mirrored gradients mirror the roll |
| M5-W-AUD-17 | Measure how the point-inflow law differs from older routes at nonzero body rate | The hub `omega × r` effect is known. Any unification is a new version |
| M5-W-AUD-18 | Test wing-to-tail response in gradients | The held-wake domain has stated limits. New wake transport must not count tail force twice |
| M5-W-AUD-19 | Make native weather coverage explicit in the oracles | Both weather oracles pass with `include-spatial=true`. A missing platform counts as unavailable, not passed |

### Phase 4 — Optimize measured cost without changing the field

| Step | Work | Done when |
| --- | --- | --- |
| M5-W-AUD-20 | Profile full sessions on a quiet host with 8, 24 and 64 modes, active gusts and thermals | Distributions name the backend, host and workload, and separate physics, observers and rendering. 1920×1080 comes first |
| M5-W-AUD-21 · F14 | Remove the largest repeated work, such as fixed station geometry and batched points. WOPT-01 is done | Paired runs show identical bytes and a full-session gain. No stale geometry after fuel, damage or reset |

An optimization must not lower modes, skip stations, vary weather by aircraft, reduce the physics rate or change interpolation. Gate P asks for ≤500 µs per tick at the p95 of 120-tick batch averages. Report single-tick tails separately and compare them with the 4,167 µs tick. [Gate P](../../ROADMAP.md#phase-h--state-contract-and-measured-headroom) · [Workloads](../tools/physics.md#spatial-wind-workload-verification-and-timing)

Four native approaches on a shared i5-10500 gave a p95 of 1.055–1.822 ms, above the target. The noise hides the band's own cost. Repeat on an idle host:

```sh
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/rc-airfield-wind/probe_band_cost.gd" -- --output="$PWD/tmp/band-cost.json"
```

### Phase 5 — Validate physical claims and release presets

| Step | Work | Done when |
| --- | --- | --- |
| M5-W-AUD-22 · field calibration | Compare public wind data with the profile, modes and thermals | Calibration and holdout records are separate. Uncertainty and valid heights are stated, and failed fits are kept |
| M5-W-AUD-23 | Compare trim, crosswind landing, gust response and thermal glide with an identified real aircraft | Mass, CG, propeller and controls match. Climb is compared only after subtracting banked still-air sink |
| M5-W-AUD-24 | Close the W-A steady and W-B variable wind pilot gates | Order is masked, calm is included and disagreement is recorded. Changing a default also needs a preference migration |

### Phase 6 — Extend only demonstrated missing capabilities

Each step waits for a scenario that needs it.

| Step | Trigger and work | Required evidence |
| --- | --- | --- |
| M5-W-AUD-25 | Companions need spatial weather: share one provider and world epoch | Equal wind at the same point and time, whatever the query order. Resetting one agent does not reset the world |
| M5-W-AUD-26 | Thermals must evolve: add explicit surface heating | Heat source and zero-heat case are defined. Held-out drift, radius, strength and life match. Never infer heat from a sunny sky |
| M5-W-AUD-27 | A site needs ridge or obstacle flow | See [obstacle rules](#terrain-and-obstacle-rules) |
| M5-W-AUD-28 · F15 | Rotorcraft need richer weather: add disk sampling and rotor laws that respond to density and axial inflow | Thrust, torque and hover match at equal density. Start, trim, replay and native parity pass |
| M5-W-AUD-29 | Data shows the mode spectrum is inadequate: test an existing reference first | Two-point and time statistics improve at acceptable full cost. A path-filtered Dryden trace stays an analysis tool |

**Finished:** M5-W-AUD-04 Home check for helicopter weather · M5-W-AUD-05 cloud reference wind · WOPT-01 (part of M5-W-AUD-21) · WOPT-02 (recorded as M5-W-AUD-22). Evidence is in the [reference](../WIND-ATMOSPHERE-REFERENCE.md#historical-evidence). M5-W00…08 and M5-ATM-1…4 keep their original meanings.

## Rules for the physics

### Signs on an approach

For runway bearing `chi`, `t = (cos chi, sin chi)` points along the runway and `r = (-sin chi, cos chi)` points right. Headwind is `H = -W·t`. Crosswind toward the right is `C = W·r`. In level flight at airspeed `V` with zero sideslip:

```text
correction = arcsin(-C / V)
ground speed along runway = V cos(correction) - H
```

The approach is possible only if `|C| ≤ V` and that ground speed is positive. For the crosswind preset at 12 m/s, the correction is 24.6° at 10 m, 22.3° at 6 m, 17.5° at 2 m and 11.6° at 0.5 m. A pilot who holds the high crab angle into the flare will overcorrect.

A steady crosswind costs no lift. Losing 2 m/s of headwind at 12 m/s cuts dynamic pressure to 0.694 of its value. Wind test pilots must control airspeed and sideslip from **air** data. Tire slip and track use **ground** velocity. [FAA glider handbook, chapter 5](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/glider_handbook/gfh_chapter_5.pdf)

### From a gust to a load

- Each station's air velocity includes its own wind and `omega × r`. Forces are moved to the CG with the full arm.
- A small upgust changes incidence by about `w/V` radians. At 12 m/s, 1 m/s gives about 4.8°, and near stall the linear estimate already fails.
- An upgust on the right wing gives a **negative** roll moment. For a rectangular strip wing with `w = a·y`, lift does not change and `ΔMx = -q S CLα a b² / (12V)`. Use this as an independent test of sign and geometry.
- Test a narrow gust between the six wing stations too. It can load a real wing and miss every station.
- For load statistics use `J Σ Jᵀ` with the cross-station terms. Dropping them underestimated roll variance by 44.4% in one audit. [Audit](../../external%20Audits/seeded-wind-joint-statistics-cusp-timestep-review-181d7ca.md)
- If errors survive station refinement, compare a Küssner response with the quasi-steady sections. Stateful corrections belong to the aircraft and need replay support. [Wing–gust experiment](https://link.springer.com/article/10.1007/s00348-018-2586-0)

### Choosing a wind model

| Candidate | Rule |
| --- | --- |
| Existing curl modes | Keep them if calibrated parameters fit held-out data. The 2 m minimum wavelength and wall taper limit detail near the flare |
| Dryden or von Kármán path spectra | Cheap comparison only. They cannot say which wing meets a gust first. Adding angular gusts to station gradients counts roll twice. [NASA](https://ntrs.nasa.gov/citations/20190000875) |
| Weighted spatial modes | First replacement to try. Verify the covariance after the wall taper. [Mann](https://doi.org/10.1017/S0022112094001886) · [Kaimal et al.](https://doi.org/10.1002/qj.49709841707) |
| Offline wind box, such as TurbSim | Independent comparison. Record scale, wraparound and coordinates. [Guide](https://openfast.readthedocs.io/en/v4.0.5/_downloads/cb14d3e2d3533d76e405d730fea19846/TurbSim_v2.00.pdf) |

- Fit the neutral height profile first. Add stability only if errors follow it. Roughness length is neither grass height nor tire friction. [NCAR method](https://www.eol.ucar.edu/content/calculation-roughness-length-and-displacement-height)
- Keep a stationary background as the control. Add bursts only if they improve held-out gust and calm durations. [Observed intermittency](https://repository.library.noaa.gov/view/noaa/43129/noaa_43129_DS1.pdf)
- A finite gust patch needs a return flow. Multiplying wind by a footprint creates air. The band avoids this because its flow runs along the band.
- State averaging time and sensor bandwidth for every quoted gust. Compare models after the same filtering, and keep phase as well as coherence. [Spanwise measurements](https://doi.org/10.1017/S0001924000006412) · [HATS array study](https://researchmgt.monash.edu/ws/portalfiles/portal/41411526/41411442_oa.pdf)
- Epoch and seed mix into 32 bits, so two configurations can share a mode pattern. Check for duplicates in statistical runs.

### Thermals and energy

The stock cell gives 0.115 m/s of lift at 20 m, 0.600 at 50 m and 1.200 at 100 m on its axis. Weak lift at circuit height is expected.

1. Qualify one cell with the propeller stopped: measure still-air sink, then straight crossings and circles both ways.
2. Change the vertical shape only if measured profiles justify it. Derive both velocities from one streamfunction. A second uniform sink would break the balance. [NASA updraft model](https://ntrs.nasa.gov/citations/20060004052)
3. Build a population only after that, from a physical surface buoyancy flux `B0` and mixed depth `zi`, with `w* = (B0·zi)^(1/3)`. Zero flux gives no new cells. [Scaling](https://journals.ametsoc.org/abstract/journals/atsc/55/4/1520-0469_1998_055_0580_tsadri_2.0.co_2.xml)
4. If shear tilts the core by `c(h,t)`, add `w·∂c/∂h` to the horizontal velocity to conserve volume. [Lidar observations](https://amt.copernicus.org/articles/16/5103/2023/)

Check flights with energy height `He = -D + |v_air|²/(2g)`, at constant mass with the datum at the CG:

```text
dHe/dt = v_air·F/(m g) - W_D - v_air·[∂W/∂t + (∇W) v_ground]/g
```

`F` excludes gravity. This is a diagnostic. Never add the wind derivative as a force. [Derivation](../../external%20Audits/wind-production-experiments-sensitivities-energy-347905c.md)

### Terrain and obstacle rules

Start with one obstacle whose shape and inflow can be measured. Soil microrelief and tree meshes are not wind geometry.

| Mechanism | Required before release |
| --- | --- |
| Porous fence or tree belt | Reproduce measured mean deficit, vertical flow and fluctuations at several distances, with a held-out transect. A mean deficit alone releases mean shelter only. [USDA fences](https://www.ars.usda.gov/ARSUserFiles/30200525/1124%20Turbulent%20velocity%20fluctuations%20and%20vertical%20flow%20as%20affected%20by%20windbreak%20porosity.pdf) |
| Attached ridge lift | Flow follows the slope, vanishes on flat ground, reverses with the wind and converges with the grid. A log law by local height fails this. A separated rotor or valley wind needs its own evidence |
| Rotating eddy | A smooth finite core with zero speed on its axis, finite life and closed support. [Vortex measurements](https://doi.org/10.1029/2003JE002161) |
| Downburst | A separate storm scenario checked against an independent event at real scale. A signed thermal or a drawn storm does not qualify. [NASA model](https://ntrs.nasa.gov/citations/19880018674) · [JAWS](https://ntrs.nasa.gov/citations/19840064034) · [Sky plan](sky-clouds-weather.md) |

## Acceptance

### Landing cards

Record aircraft, controls, start, field and runway with every result. Include calm runs and failed approaches. A crash rate is never a tuning target.

| Card | Change | Compare |
| --- | --- | --- |
| Steady crosswind, both ways | Low wind first, then the preset | Heading, air track, ground track and sideslip at matched heights |
| Shear, lull and gust | Onset before flare, in flare and after contact. Never triggered by the player's action | Local wind, airspeed, peak and time of roll, pitch and yaw, sink, control left |
| Aligned or drifting touchdown | Crab removal, wing-low, rollout, go-around | Control limits, wheel order, per-wheel slip and force, bounce, runway margin. Tire work must oppose slip |
| Uneven gust along the span | Narrow upward patch from tip to tip | Fine integral against six stations. Report the smallest resolved width |

### Field measurements

- Record sensor height, exposure, surface, clock, response and averaging. Proposed start: 20 Hz sonic wind and 50–100 Hz motion and controls. A 20 ms timing error is 7.2° of phase at 1 Hz.
- One sonic measures one point. Two synchronized sonics can measure shear or coherence along their separation. A pitot cannot give three wind components.
- CASES-99 removes mean vertical wind, so it cannot show ridge lift. [CASES-99](https://www.eol.ucar.edu/content/sample-rate-isff-data-cases99) · [TRACER UAS](https://essd.copernicus.org/articles/16/2525/2024/) · [Data inventory](../research/flight-dynamics/rc-validation-library-2026-10-18/wind-weather/sources.json)
- Set tolerances before fitting. Hold out whole days and wind sectors. If two models tie, keep the cheaper one. If none fits, narrow the claim. [Motion bias](https://amt.copernicus.org/articles/14/173/2021/) · [SUMO trial](https://amt.copernicus.org/articles/9/4901/2016/)

### Masked pilot comparison

Each pilot flies twelve trials: calm, steady, band and turbulent in both directions, plus one repeat and one new realization per direction. Groups of eight balance the order. Use the next participant number and a fresh seed. [Deck](../../research/rc-airfield-wind/pilot_deck.py)

```sh
python3 research/rc-airfield-wind/pilot_deck.py prepare tmp/pilot-001 --participant 0 --seed 814205
python3 research/rc-airfield-wind/pilot_deck.py fly tmp/pilot-001 --trial 1 --godot "$(app/get-godot.sh)"
```

The facilitator keeps `operator-key.csv` and starts each trial. Record transmitter, calibration, rates, camera, display and backend once per block. Before revealing the key, enter outcome, workload (0–10), realism (0–10), perceived wind and comments in `pilot-ratings.csv`. Report individual ratings, go-arounds and excursions. Automated flights cannot replace pilot ratings.

### Practice conditions to offer

Three proposed conditions, once their gates pass: **steady crosswind**, **gusty final** and **convective afternoon**. Show reference height, FROM direction, mean speed, gust definition and runway component. Retry repeats the weather; a new day uses a new seed. Weather belongs to the world and never adapts to the aircraft or the player's skill.

## Delivery order and stop conditions

| Order | Deliver | Continue only if |
| --- | --- | --- |
| 1. Baseline · M5-W-AUD-00, 02, 23 | Physical baseline and local wind records | Both directions match the sign equations. Controller faults go to the controller first |
| 2. Traveling gust · M5-W-AUD-10, 11, 14–19 | Band law: delivered, opt-in | Arrival order, refusal and native checks pass. Do not make it a default |
| 3. Turbulence · M5-W-AUD-14, 20, 21, 29, and 22 field calibration | Compare the present modes with one weighted candidate | Held-out field and load gains justify the full cost. Otherwise keep the present law |
| 4. Thermals · M5-W-AUD-12, 15, 18, 23, 26, M5-ATM-AUD-01 | Shape, population and tilt as separate changes | Energy, flux and held-out lift agree. Otherwise keep the authored cell |
| 5. Terrain · M5-W-AUD-27, then FW-86/87 | One barrier or attached ridge | Transects, time histories and flight checks pass for that domain |
| 6. Pilot and cost · W-A, W-B, M5-W-AUD-05, 07–09, 24 | Harder conditions with real transmitters and fresh seeds | Field, pilot, replay and target-host gates pass for the named aircraft and site |
