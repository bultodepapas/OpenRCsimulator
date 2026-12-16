# Fixed-wing fleet physics audit

16 December 2026 · FWU-00 · [Unification plan](../../plans/fixed-wing-physics-unification.md) · [Aircraft contract](../../AIRCRAFT_CONTRACT.md) · [Ledger script](../../../research/fixed-wing-unification/fleet_ledger.py)

**The shared flight model is one code path. The airplanes differ in which of its optional laws their data switches on, and most gaps trace to the scope of each airplane's first delivery, not to a recorded physical reason.** Six of ten tractor airplanes fly without any propeller wake on the tail. When the model leaves its small-angle regime, four airframes keep 44–77 % of their side force and three keep 0–58 % of their dihedral effect. No airplane has measured installation data or pilot acceptance, so every statement here is about software consistency.

## Method and identity

| Item | Value |
| --- | --- |
| Source | `main` at `6954c265b`. Helpers read `e34b2683d` plus the staged Big Gasser elevator work, committed unchanged as `b3e343110`. `git diff` shows no change under `app/physics`, `app/sim`, `app/data/aircraft` or `research/native-kernel` from `6954c265b` through `a2c550b4f` |
| Investigators | Sixteen source-read-only helpers (requested Opus, high effort; unverified): eleven per-aircraft audits, three shared-law inventories (aero, propulsion and mass, ground and controls), one evidence and plan audit, one literature benchmark |
| Lead checks | Mechanism matrix and fleet numbers computed from the JSON files by the [ledger script](../../../research/fixed-wing-unification/fleet_ledger.py). Loader rules, force laws and decisions below were re-read at the cited lines unless marked *reported* |
| Not done | For the audit itself no test, flight card, trim, replay or native build was run. Hand arithmetic in helper reports was replaced by script output where a table quotes a number. The [measured section](#measured-lateral-consistency) was added the same day by FWU-03 |

Reproduce the two data tables with `python3 research/fixed-wing-unification/fleet_ledger.py`. Presence of a key is not proof of a consumer; consumers are cited separately.

## Fleet and lineage

| Short | File and ID | Generator | Propulsion route | Catalog |
| --- | --- | --- | --- | --- |
| STK | `jensen_ugly_stik_60` · `jensen-das-ugly-stik-60` | Hand-authored sections | Prescribed RPM with lag, fixed fuel mass | Default, the only `FLYABLE` |
| SG | `stik_glow_{55ax_2t,61fx_2t,fs64v_4t}` and two `_apc_13x6` files | [build_installations.py](../../../research/glow-engines/build_installations.py) copies STK | Glow installation, finite fuel | Technical, hidden; the APC files have no catalog entry |
| SEL | `stik_electric_6s` | [build_aircraft.py](../../../research/propulsion/stik-6s/build_aircraft.py) copies STK aero byte for byte | Electric, pack or ideal bus | Experimental |
| EXG | `gp_extra_300s_60` | [ex05](../../../research/extra-300/ex05/derive_physics.py), EX-14 polar and ground effect | Glow installation, finite fuel | Experimental |
| EXE | `extra_300_electric` | [build_aircraft.py](../../../research/extra-300-electric/build_aircraft.py) copies EXG, then removes rates, ground effect, polar and separated offset | Electric | Experimental |
| BG | `big_gasser_123` | [build_aircraft.py](../../../research/big-gasser/build_aircraft.py) scales EXE by 2.567 | Gasoline shaft balance, finite fuel | Experimental |
| P51 | `p51d_mustang_120` | [p51-05](../../../research/p51/p51-05/derive_physics.py) | Gasoline shaft balance | Experimental |
| F4U | `f4u_corsair_250` | [F4U-07](../../../research/f4u-corsair/F4U-07/derive_physics.py) | Gasoline shaft balance | Experimental |
| AV | `sebart_avanti_s_a200` | [av06](../../../research/avanti-s/av06/derive_physics.py), AV-17-R2 polar | Turbine, RK4 spool, finite fuel | Experimental |
| TL | `turbo_lumber_evolution` | [tt07](../../../research/timber/tt07/derive_physics.py) | Electric | Experimental |
| GTP | `guaro3d_twin_porter` | [build_aircraft.py](../../../research/guaro3d-twin-porter/build_aircraft.py), reads EXE | Electric, two motors as one centreline drive | Experimental |
| X99 | `moonrunner_x99` | [X8-06](../../../research/skywalker-x8/X8-06/derive_physics.py) | Electric pusher | Experimental |

Two lineages carry settings from one airplane to the next. STK feeds SG and SEL directly. EXG feeds EXE, which feeds BG and GTP. A change to a donor reaches its descendants only when their generators run again. The four `synthetic_stik_electric_*` fixtures keep an older Stik aero block without ground effect or body terms, yet they are the Creator donor and the fixture for most electric-law tests (*reported*, electric Stik audit).

## Mechanism matrix

● = the aircraft file carries the key. SG stands for all five finite-glow Stik files, which are identical in this table.

| Law (key) | STK | SG | SEL | EXG | EXE | BG | P51 | F4U | AV | TL | GTP | X99 |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| Ground effect `aero.ground_effect` | ● | ● | ● | ● | · | ● | ● | ● | · | · | · | refused |
| Tabulated polar `aero.wing_polar` | · | · | · | ● | · | · | refused | refused | ● | · | · | · |
| Spanwise stall progression | · | · | · | ● | · | · | · | · | · | · | · | · |
| Section pitching moment `wing_section_cm_ac` | · | · | · | · | · | · | ● | ● | · | ● | ● | derived |
| Separated force offset | · | · | · | ● | · | ● | refused | refused | refused | · | · | refused |
| Strip incidence `wing_station_incidence` | · | · | · | · | · | · | ● | ● | ● | · | · | ● |
| Free tail and downwash lag `downwash_gradient` | ● | ● | ● | ● | ● | ● | ● | ● | ● | ● | ● | n/a |
| Split elevator camber | · | · | · | · | · | ● | · | · | · | · | · | n/a |
| Body yaw couple `body_cn_beta` | ● | ● | ● | · | · | · | ● | ● | · | · | · | · |
| Body side force and crossflow | · | · | · | ● | ● | ● | · | ● | · | · | ● | ● |
| Wing-body dihedral `wing_body_cl_beta` | ● | ● | ● | ● | ● | ● | · | ● | · | · | ● | ● |
| Flaps | n/a | n/a | n/a | n/a | n/a | n/a | ● | ● | ● | · | · | n/a |
| Thrust angles | · | ● | ● | ● | ● | ● | ● | ● | n/a | ● | ● | ● |
| Propeller normal force and P-factor | · | · | refused | ● | refused | ● | ● | ● | n/a | refused | refused | refused |
| Hover in-plane force | refused | refused | refused | refused | refused | ● | · | · | n/a | refused | refused | refused |
| Slipstream on tail and fin | · | · | refused | ● | refused | ● | ● | ● | n/a | refused | refused | n/a |
| Slipstream on wing `wing_stations` | · | · | refused | refused | refused | ● | refused | refused | n/a | refused | refused | n/a |
| Shaft torque balance or glow installation | · | glow | electric | glow | electric | shaft | shaft | shaft | turbine | electric | electric | electric |
| Finite fuel or pack | · | ● | pack | ● | pack | ● | ● | ● | ● | pack | pack | pack |
| Rates `controls.rates.normal` | ● | ● | ● | ● | · | ● | ● | ● | ● | · | · | ● |

"Refused" means the loader rejects the key for that aircraft today. The rules are listed under [loader exclusions](#loader-exclusions).

## Fleet numbers

From authored data at ρ = 1.225 kg/m³. Margin is the neutral point minus the plan CG, in percent of `S/b`. Static thrust uses the authored tables at the authored static RPM or the motor torque balance on the ideal bus; a glow installation flies on its own blade model and has no table-defined static point. The wake ratio is the ideal far-wake dynamic pressure at static full throttle over free-stream dynamic pressure at the clean stall speed.

| Aircraft | Mass kg | kg/m² | AR | Stall m/s | Margin % | Static T N | T/W | Wake q / stall q | CYβ local / oracle | Clβ local / oracle | Measured values |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| STK | 2.88 | 6.2 | 5.00 | 9.5 | 3.8 | 41 | 1.46 | 10.2 | **0.51** | 1.00 | 0 |
| SG 61FX | 3.03 | 6.5 | 5.00 | 9.7 | 3.8 | – | – | – | **0.51** | 1.00 | 0 |
| SEL | 2.60 | 5.6 | 5.00 | 9.0 | 3.8 | 37 | 1.44 | 10.1 | **0.51** | 1.00 | 0 |
| EXG | 3.82 | 8.0 | 5.51 | 11.0 | 12.9 | – | – | – | 1.00 | 1.00 | 11 |
| EXE | 0.80 | 4.2 | 5.56 | 8.0 | 14.6 | 13 | 1.68 | 8.2 | 1.00 | 1.00 | 0 |
| BG | 12.97 | 10.3 | 5.56 | 12.6 | 20.6 | 266 | 2.09 | 7.0 | 1.00 | 1.00 | 0 |
| P51 | 21.5 | 15.7 | 5.79 | 15.7 | 7.5 | 235 | 1.12 | 4.6 | **0.68** | **0.46** | 10 |
| F4U | 21.5 | 14.9 | 5.36 | 14.4 | 11.6 | 275 | 1.30 | 4.8 | 1.00 | 1.00 | 13 |
| AV | 11.4 | 16.3 | 5.70 | 17.5 | 8.8 | 92 | 0.82 | n/a | **0.77** | **0.58** | 5 |
| TL | 2.19 | 6.7 | 7.39 | 8.2 | 26.0 | 22 | 1.03 | 8.8 | **0.44** | **0.00** | 4 |
| GTP | 2.04 | 6.4 | 8.01 | 9.2 | 12.8 | 35 | 1.76 | 9.0 | 1.00 | 1.00 | 0 |
| X99 | 3.13 | 4.2 | 5.88 | 8.0 | 4.8 | 35 | 1.13 | 12.2 | 1.00 | 1.00 | 4 |

"Measured" counts quantities whose evidence kind is `measured`. Helpers report that these are geometry or mesh metrology, and in one case a mislabelled estimate; none is a flight or bench measurement of the installed airplane.

## Cross-fleet findings

| # | Finding | Evidence |
| --- | --- | --- |
| F1 | **No aircraft-specific branch exists in the force laws.** Every difference is data presence or a loader rule. Aircraft IDs appear only in wheel-profile aliases, native hash pins and presentation | Grep of `app/physics` and `flight_session.gd`; [wheel_profiles.gd:7-17](../../../app/physics/wheel_profiles.gd) |
| F2 | **The electric propeller is a closed key list.** It rejects normal force, P-factor, slipstream and the hover force for all five electric airplanes. The load code is family-neutral and electric already samples air at the hub | [aircraft_data.gd:1349-1351](../../../app/physics/aircraft_data.gd), [propulsion.gd:612-615](../../../app/physics/propulsion.gd). Recorded as schema scope, not physics, in the electric plan (*reported*) |
| F3 | **Propeller wake reaches the tail on four of ten tractor airplanes.** At static full throttle the ideal wake carries 4.6–12 times the dynamic pressure of flight at stall speed on every propeller airplane. Without the law the tail has no force at rest | Matrix and numbers above; open since audit finding F04 ([2026-10-14](../physics-audit-2026-10-14/README.md)); Stik wash candidate R06-A never promoted |
| F4 | **The local law and the attached oracle disagree laterally on four airframes.** The loader checks `CYb` and `Clb` against fin plus body only when the body key is present. The Stik family, P51, AV and TL therefore blend to a local law with 44–77 % of the oracle's side force. P51, AV and TL keep 46 %, 58 % and 0 % of its dihedral effect | [aircraft_data.gd:2697-2710](../../../app/physics/aircraft_data.gd), [aero.gd:687-708](../../../app/physics/aero.gd); ratios from the ledger script |
| F5 | **Two body formulations split the fleet.** `body_cn_beta` is a yaw couple that fades to zero between the sideslip-blend angles. `body_cy_beta` with crossflow is a force at the aerodynamic reference point that never fades. F4U carries both. The two regimes agree at small angles: the oracle also places its side force at the reference point and transfers it to the CG. They part at large sideslip, where the couple has faded and the force has not, and the crossflow force sits at the reference point instead of the side-area centre | [aero.gd:236-245, 683-708](../../../app/physics/aero.gd). F4U audit: its generator derives the body couple as the total body yaw, so the force arm adds 19 % to it in both regimes (*reported*; a derivation question for each generator) |
| F6 | **Three wake variants are mutually exclusive.** Sidewash requires the segmented wake. Transport requires the smooth wake and zero swirl. The wing increment runs only on the segmented branch. No aircraft can have right thrust, wake lag and a blown wing together | [aircraft_data.gd:2004-2014](../../../app/physics/aircraft_data.gd), [slipstream.gd:257-266](../../../app/physics/slipstream.gd), [aircraft_contract.gd:296-299](../../../app/physics/aircraft_contract.gd) |
| F7 | **The reference airplane flies the oldest engine route.** RPM is a prescribed first-order lag, independent of propeller load, with no windmilling, no spin-acceleration reaction and constant mass. Steady torque reaction and gyroscopics are applied | Lag: [propulsion.gd:63-70](../../../app/physics/propulsion.gd). Torque reaction: [propulsion.gd:704-707](../../../app/physics/propulsion.gd). Rotor momentum: [dynamics.gd:17-26](../../../app/physics/dynamics.gd). Split, not coupled, shaft: [flight_session.gd:2496-2497](../../../app/sim/flight_session.gd). Fixed fuel mass is the `prescribed_fuel` capability. Kept deliberately by the [two-variants plan](../../plans/ugly-stik-two-variants.md) |
| F8 | **Steady roll rate differs between the two regimes on every airplane but the Stiks, and the cause is roll damping.** Local strip roll damping is 0.76–0.81 of the oracle's on the conventional non-Stik airplanes, so full-aileron roll is 24–32 % faster in the local law. Full-throw aileron moment at zero roll rate matches the oracle on EXG, P51, F4U and TL. A conventional wing adds one effectiveness to all three strips per side, while the tailless law uses per-strip coverage | [Measured](#measured-lateral-consistency); [aero.gd:330-338](../../../app/physics/aero.gd) |
| F9 | **The elevator defect repaired on the Big Gasser is generic.** On the effective-angle tail law the whole deflection shifts the stall angle, so up-elevator can lose authority past tail stall. Split camber needs only the free tail, which every conventional airplane has | [aircraft_data.gd:2684-2686](../../../app/physics/aircraft_data.gd), [elevator record](../big-gasser/2026-12-16-elevator.md). Each recipient needs its own tail scan; 0.5 was fitted to the Big Gasser tail |
| F10 | **Strip and tail logic is copied.** The flap stall-shift line appears four times and the free-tail branch in six places across `aero.gd`, `slipstream.gd` and `swirl_loads.gd`. The aero inventory also counts four copies of the strip lift law and found no test that pins the blend selector's strip angle to the strip law's (*reported*) | Stall shift: [aero.gd:357, 480, 944, 1283](../../../app/physics/aero.gd). Free tail: [aero.gd:737, 774, 886, 1339](../../../app/physics/aero.gd), [slipstream.gd:117](../../../app/physics/slipstream.gd), [swirl_loads.gd:39](../../../app/physics/swirl_loads.gd) |
| F11 | **Ground contact is already one law.** Every geared airplane uses the rotating-wheel route. Three per-aircraft profile folders exist to keep the shared file's hash stable | [wheel_profiles.gd:11-17](../../../app/physics/wheel_profiles.gd); ground inventory (*reported*) |
| F12 | **Numerical treatment follows propulsion family.** Electric with a dynamic pack owns contact subdivision inside its step policy; other families use kernel substeps. Stop-domain refinement covers gasoline shafts and excludes glow | [flight_session.gd:6606-6622](../../../app/sim/flight_session.gd) |
| F13 | **Dead and stale data.** `CLadot` is loaded and never evaluated. `engine.lag_time_constant` is validated on shaft airplanes that do not use it. Source texts quote superseded masses and stall speeds | [aircraft_data.gd:449-450](../../../app/physics/aircraft_data.gd); per-aircraft lists below |
| F14 | **Baselines are uneven.** Golden flights cover STK only. The current card baseline FT-05 covers eight aircraft on Godot 4.7.2 and predates SEL, EXE, BG, F4U, GTP and X99 | [FT-05](../flight-test/FT-05/README.md) |

## Measured lateral consistency

FWU-03 added [test_lateral_regime_consistency.gd](../../../app/tests/test_lateral_regime_consistency.gd): each law evaluated alone at level trim and start speed, sideslip ±0.25°, loads about the CG in body axes, no propulsion. Values are oracle / local and the ratio local over oracle. Roll is the steady helix angle at full aileron. Run of 16 December 2026 on the tree described above with the parallel Big Gasser edits present; 166 checks pass with the gaps below pinned as named exceptions.

| Aircraft | CYβ | Clβ | Cnβ | Roll helix | Roll damping `Clp` |
| --- | --- | --- | --- | --- | --- |
| Ugly Stik | −0.536 / −0.251 · **0.47** | −0.0791 / −0.0658 · 0.83 | 0.0654 / 0.0705 · 1.08 | 0.127 / 0.118 · 0.93 | −0.451 / −0.485 |
| Electric Stik | −0.535 / −0.251 · **0.47** | −0.0774 / −0.0651 · 0.84 | 0.0614 / 0.0687 · 1.12 | 0.127 / 0.119 · 0.93 | −0.451 / −0.484 |
| Extra 300S | −0.515 / −0.500 · 0.97 | −0.0257 / −0.0261 · 1.01 | 0.1633 / 0.1637 · 1.00 | 0.175 / 0.229 · **1.31** | −0.597 / −0.459 |
| Extra 300 EP | −0.556 / −0.530 · 0.95 | −0.0396 / −0.0401 · 1.01 | 0.1536 / 0.1543 · 1.01 | 0.354 / 0.440 · **1.24** | −0.579 / −0.467 |
| Big Gasser | −0.556 / −0.530 · 0.95 | −0.0393 / −0.0397 · 1.01 | 0.1595 / 0.1600 · 1.00 | 0.354 / 0.440 · **1.24** | −0.579 / −0.467 |
| Twin Porter | −0.490 / −0.468 · 0.96 | −0.0458 / −0.0450 · 0.98 | 0.0818 / 0.0822 · 1.00 | 0.183 / 0.231 · **1.26** | −0.733 / −0.583 |
| P-51D | −0.458 / −0.285 · **0.62** | −0.0640 / −0.0271 · **0.42** | 0.0460 / 0.0500 · 1.09 | 0.111 / 0.139 · **1.25** | −0.557 / −0.448 |
| F4U | −0.408 / −0.394 · 0.96 | −0.1237 / −0.1238 · 1.00 | 0.0411 / 0.0418 · 1.02 | 0.078 / 0.103 · **1.32** | −0.551 / −0.418 |
| Jet | −0.898 / −0.662 · **0.74** | −0.1368 / −0.0789 · **0.58** | 0.1916 / 0.1948 · 1.02 | 0.227 / 0.284 · **1.25** | −0.606 / −0.491 |
| Turbo Lumber | −0.319 / −0.120 · **0.38** | −0.0800 / −0.0076 · **0.10** | 0.0497 / 0.0508 · 1.02 | 0.222 / 0.289 · **1.30** | −0.722 / −0.561 |
| MoonRunner | −0.319 / −0.275 · 0.86 | −0.0648 / −0.0647 · 1.00 | 0.0183 / 0.0186 · 1.02 | 0.165 / 0.090 · **0.55** | −0.213 / −0.452 |

The three finite-glow Stiks measure as the basic Stik within 0.01.

What the measurements add to the data-level ratios above:

- **Side force is lower than the key arithmetic says.** The oracle turns wing drag with the wind, a body-axis side force of −`CD`·β. The local strips ignore spanwise flow, so their drag stays in the symmetry plane. Airplanes whose keys match still measure 0.95–0.97, and the MoonRunner 0.86.
- **Yaw about the CG agrees wherever side force agrees**, within 2 %. This confirms that a side force at the reference point is consistent between the two laws. Where side force is missing, yaw shifts by the missing force times its arm: 1.12 on the electric Stik.
- **The Stik's roll due to sideslip is 0.83 although its dihedral key matches.** The missing side force acts 7 cm above its CG.
- **Roll damping is the fleet's second systematic gap.** Which side is right is not yet established. The lead's unverified expectation is that finite-wing roll damping at these aspect ratios sits nearer the local strip result than the generators' strip-theory oracle `Clp`; FWU-38 must check that against a lifting-line reference before changing either. The Stik's oracle value is flight-identified from a related airframe and already agrees within 7 %. The MoonRunner goes the other way: its identified damping is half the strip prediction.

## Loader exclusions

"Physics" means the combination is meaningless. "Caution" means it is physically sensible and was left unqualified at first delivery.

| Rule | Location | Verdict |
| --- | --- | --- |
| Electric propeller accepts seven keys only | [aircraft_data.gd:1349-1351](../../../app/physics/aircraft_data.gd) | Caution. Lifted the same day by FWU-20/21 for normal force, P-factor and the segmented wake |
| Hover in-plane force requires `engine.shaft`, normal force and thrust angles; excludes glow installation, electric and transported wake | [aircraft_data.gd:1294-1297](../../../app/physics/aircraft_data.gd), [aircraft_contract.gd:289-297](../../../app/physics/aircraft_contract.gd) | Caution |
| Wing slipstream requires `glow_prop`, an exactly axial shaft, sidewash, no flaps, no strip incidence, not tailless | [aircraft_data.gd:559-567](../../../app/physics/aircraft_data.gd) | Caution; the tractor geometry is a real limit of the present formula |
| Separated force offset refused with flaps or tailless | [aircraft_data.gd:256-258, 538-539](../../../app/physics/aircraft_data.gd) | Caution |
| Flap stall-shift fraction refused with a tabulated polar | [aircraft_data.gd:340-346](../../../app/physics/aircraft_data.gd) | Caution |
| Ground effect refused on tailless; requires the strip induced map and the free tail | [aircraft_data.gd:550-551, 2342-2345](../../../app/physics/aircraft_data.gd) | Caution; the message says "yet" |
| Transport requires the smooth wake and zero swirl; sidewash requires the segmented wake | [aircraft_data.gd:2004-2014](../../../app/physics/aircraft_data.gd) | Caution |
| Split elevator camber requires `downwash_gradient` | [aircraft_data.gd:2684-2686](../../../app/physics/aircraft_data.gd) | Structural; satisfied by every conventional airplane |
| Electric rotation is the +1 sense only | [aircraft_data.gd:1313](../../../app/physics/aircraft_data.gd) | Caution |
| One propulsion installation per aircraft | [aircraft_propulsion_runtime.gd](../../../app/sim/aircraft_propulsion_runtime.gd), module registry | Capability owned by AS-16 |
| Turbine has no propeller laws; rudder terms are zero on elevon aircraft | Module registry | Physics |

## Per-aircraft findings

Each row gives the largest gaps for that airplane, what a unification must keep, and defects met on the way. Magnitudes are helper estimates unless a table above carries the number.

| Aircraft | Largest gaps | Preserve | Defects and open checks |
| --- | --- | --- | --- |
| **STK, SG** | No tail wake (in flight at 10 m/s and full throttle the wake carries about 9 times the free-stream dynamic pressure over 45 % of the stabiliser span, *reported*). Local side force 51 % of the oracle, so knife-edge lacks roughly one weight of crossflow force. No propeller normal force or P-factor. STK only: prescribed RPM | Basic ID, bytes, 15 m/s start and four goldens under the [two-variants decision](../../plans/ugly-stik-two-variants.md). D11g rate derivatives, D10-R2 and D10-R5 body terms, tail incidence that joins the regimes | 0.25 kg virtual ballast carries about 37 % of pitch inertia. Propeller named 12x6 with 11x6 tables. SG gear stiffness is 0.8 of STK with no stated reason. The wake opt-out cites a gate (`E0b2`) that no current plan owns. Margin 3.8 % with empty tank |
| **SEL** | Everything STK lacks in the airframe, with the wake and propeller terms refused by the electric loader. No stopped-propeller drag; no current limit (195 A start transient against an 80 A controller, *reported*) | Aero and reference blocks byte-identical to STK, guarded by `test_regime_consistency.gd`; the 30 % elevator band is valid only while that holds | Gear stiffness carried over from the heavier donor; donor source texts wrong for this mass. Not listed in any native electric oracle |
| **EXG** | Split camber not adopted although unblocked. No body yaw couple; knife-edge sinks. Hover force and wing wake refused (glow installation, 2° right thrust). Spin is a spiral dive at α 18–23° against 34° in the reference data | FASER-fitted polar stored unrounded, spanwise progression, offset 0.25, installed 61FX profile, plan thrust angles | Tail wake about 16 % of the ideal jet pressure, from a calibration borrowed from the P-51. Legacy `max_rpm_static` beside the installation's own static RPM. EX-14 README says native refuses the offset; it does not |
| **EXE** | No wake: in a hover the tail sees no flow. No ground effect, separated offset or rates; all three were removed by its generator, not blocked | Owner geometry, linkage-audited throws, UIUC propeller table with provenance, gear tuned for propeller clearance | Balsa at 4.2 kg/m², not a foam 3D model. Static current near the controller rating. Local roll rate 40 % above the oracle (*reported*) |
| **BG** | Propeller table clamps negative advance to static, so tail slides see static thrust. No tabulated polar; reported spin descent 50 % faster than reference. No wake lag, no right thrust (both excluded by its own laws). No body yaw couple | Own mass and inertia, shaft with peak placed for admission, own ground-effect fit, offset 0.125, Sport expo | All aero copied from EXE at about 2.6 times lower Reynolds number. Margin 20.6 %. Polar rejection was tested with the superseded tail law. The frozen scalar oracles erase its three new laws before comparing |
| **P51** | Local dihedral 46 % and side force 68 % of the oracle; the generator already computes both missing parts. Flaps exclude it from the offset, polar and wing wake | Body yaw calibrated to 0.55° rudder per degree of sideslip, tail flow calibrated to XP-51 trim, flap fit. The withdrawn P51-22 patch stays withdrawn. BG-03 keeps its hub-flow law unchanged | 1.4 kg virtual ballast. Gear mass does not move on retraction (about 8 mm of CG). Suite status unknown; plan notes a current failure. Bench tick 1182 µs is above the 500 µs target (dated) |
| **F4U** | Body side force placed at the reference point. Gear mass does not move (about 17 mm, a quarter of its margin). Gull panels sit at one height with vertical normals | Gull strip-integral dihedral, gull-planform ground effect, slotted-flap fit, right thrust standing in for fin offset | Thrust-to-weight 1.3 and static torque equal to 7° of aileron at 16 m/s. Fuel-flow, servo and brake values copied from the P-51. Aileron differential from the manual averaged away. Plan text on flaps is stale |
| **AV** | Local dihedral 58 % and side force 77 % of the oracle. No ground effect although every precondition is met. Body yaw term computed in its derivation and left out, so `Cnb` is about 28 % high. Wheel brakes about a tenth of a physical value (*reported*) | Turbine force budget and RK4 spool, progressive polar, aileron differential, flap mix ownership | Flaps shift the polar coordinate; the separated-lift extension adds some lift, so the flapped stall speed needs a measured sweep before any claim. Gear drag is 81 % of clean drag. Device shaping lives in this file only. Comments in `turbine.gd` still say fuel mass is fixed |
| **TL** | Flaps, slats and tail wake define a short-takeoff airplane and are all absent. Local dihedral is zero above the blend, though the generator inputs contain the term. No ground effect, no rates, no stabilisation law | Manual throws, virtual ballast reconciliation, soft cutoff pack | `CL_max` 1.6 clean. Borrowed two-blade table for a three-blade propeller. `thrust_angles` labelled measured and sourced as estimated. Margin 26 % |
| **GTP** | One centreline drive for two wing propellers: no blown wing (27–39 % of span), no asymmetric thrust, no engine-out. Doubling the coefficients is exact for thrust, torque and current; the induced velocity of one disc at twice the thrust is high by √2 at rest | Equal-drive decision GTP-03 and its identities, true motor masses at ±0.242 m | Vertical tail volume 0.041 against an engine-out yaw about 2.7 times full rudder at 1.3 stall speed (*reported*). Roll card 65 % above the oracle. Native binary predates the current data |
| **X99** | Ground effect refused, yet the wing lands on its belly at h/b ≈ 0.02. Constant dihedral term where sweep makes it grow with lift. Strip roll damping is twice the identified value. Propeller normal force aft of the CG is refused | Oracle-fitted elevon derivation with refusal bounds, exact elevon decomposition, bank-instead-of-rudder trim, NTNU coefficients | Margin 4.8 % on an estimated reference point; NTNU flew 7.6 %. Induced-drag factor 71 % above the flight fit. Hand launch releases at 0.81 stall speed on a bridged thrust table. Four native fleet rows unqualified |

## Physics absent from every airplane

Ranked by the literature benchmark and the two shared-law inventories. Sources are listed at the end.

| Mechanism | Where it matters | Reference approach |
| --- | --- | --- |
| Tail blanketing by the wing wake and fin shielding by the stabiliser | Spin mode and recovery, deep stall | Wake-geometry dynamic-pressure factor on tail pieces [1][2] |
| Unsteady separation and stall hysteresis | Snap entry, stall break, wing rock | One relaxation state per strip (Goman–Khrabrov) [3] |
| Fuselage normal force in the pitch plane and Munk moment | Harrier and flat-spin trim, jet pitch stiffness | Segmented crossflow in both planes [1] |
| Signed-inflow propeller with hub damping moments | Tail slides, descending hover, torque roll | Selig propeller model [2] |
| Control effectiveness at large deflection for aileron and rudder | 3D throws | Section data over angle and deflection [1] |
| Section pitching moment that fades with separation | Post-stall pitch | Already done for the elevon couple; `wing_section_cm_ac` is not faded ([aero.gd:612-614](../../../app/physics/aero.gd)) |
| Reynolds dependence of `CL_max` and `CD0` | Slow flight, three sizes of one design | Reynolds-indexed section and propeller data [4] |
| Hinge moments and load-limited servos | Dives on the warbirds and the jet | Owned by [servo dynamics](../../plans/servo-dynamics.md) |
| Moving gear mass | Retract airplanes | Inventory split on the retraction path |
| Tire load sensitivity, caster, differential braking | Taildragger ground handling | Owned by [ground physics](../../plans/advanced-ground-flight-physics.md) and ONE-7f |

## Regression exposure

Reported by the evidence audit; each owner's guide has the regeneration command.

| Artefact | Changes when |
| --- | --- |
| Golden flights (`app/tests/golden/`, STK only) | Any STK trajectory change. Re-record only for an intentional, explained change |
| D11g provenance record and the regime-consistency bands | Any edit to physics sources; any data change that moves local against oracle derivatives |
| Card baselines under [flight-test](../flight-test/) | Every trajectory change |
| Companion solver pin and its [re-bind tool](../../../tools/companions/rebind.py) | Any edit under `app/physics`, `app/sim` or `app/failures`; accept only when retained tapes stay byte-identical |
| Conformance baseline, Workshop descriptors, model manifests | Any aircraft file byte |
| Creator packages | They map the body yaw, side-force and dihedral keys from a package (*reported*, `app/workshop/creator/packages.gd`), so a loader rule on those keys reaches Creator aircraft |
| Native build inputs, mirrored-source hashes, macOS domain pins | Aircraft bytes, wheel-profile bytes, physics sources |
| Checkpoints and flight logs | Configuration identity; old logs replay exactly only on their recorded solver |

Tables that name aircraft explicitly and need an edit when a file or ID changes include [build.py](../../../research/native-kernel/build.py), [native_macos_domain.gd](../../../app/sim/native_macos_domain.gd), [test_regime_consistency.gd](../../../app/tests/test_regime_consistency.gd), [telemetry_contract.gd](../../../app/telemetry/telemetry_contract.gd), [powertrain_audio.gd](../../../app/audio/powertrain_audio.gd) and the native oracles. The evidence audit counted about ninety files where two or more aircraft IDs occur together; search before relying on this list.

## Corrections to helper reports

| Claim | Check |
| --- | --- |
| "Downwash lag is off because no file authors `downwash_lag_length`" (three audits) | Wrong. The loader derives the length whenever the free tail exists ([aircraft_data.gd:1010](../../../app/physics/aircraft_data.gd)) |
| "Flaps on a tabulated polar add no maximum lift" (jet audit) | Not established. The flap shifts the polar coordinate, and a separated-lift extension adds lift in proportion to separation ([aero.gd:546-554](../../../app/physics/aero.gd)). A flapped sweep is needed |
| "The Extra 300 EP is a foam 3D model" (lead brief) | Wrong. Balsa, 4.2 kg/m² |
| "The Turbo Lumber has a card baseline" against "no card found" | FT-05 includes it on an older engine and data state |
| "A side force at the reference point makes local yaw differ from the oracle" (plan review) | Wrong at small angles. The oracle transfers its own side force from the reference point to the CG ([aero.gd:236-245](../../../app/physics/aero.gd)), so with `CYb` equal to fin plus body the two agree. The difference appears only where the yaw couple has faded |

## Sources

1. Selig, M. S., "Modeling Full-Envelope Aerodynamics of Small UAVs in Realtime", AIAA 2010-7635. [PDF](https://m-selig.web.engr.illinois.edu/pubs/Selig-2010-AIAA-2010-7635-FullEnvelopeAeroSim.pdf). Read by the benchmark helper.
2. Selig, M. S., "Modeling Propeller Aerodynamics and Slipstream Effects on Small UAVs in Realtime", AIAA 2010-7938. [PDF](https://m-selig.web.engr.illinois.edu/pubs/Selig-2010-AIAA-2010-7638-PropAeroSim.pdf). Read by the benchmark helper.
3. Goman, M., Khrabrov, A., "State-Space Representation of Aerodynamic Characteristics of an Aircraft at High Angles of Attack", Journal of Aircraft 31(5), 1994. Abstract only.
4. Brandt, J. B., Selig, M. S., "Propeller Performance Data at Low Reynolds Numbers", AIAA 2011-1255, and the [UIUC propeller database](https://m-selig.ae.illinois.edu/props/propDB.html). Abstract only.
5. Khan, W., Nahon, M., "Development and Validation of a Propeller Slipstream Model for Unmanned Aerial Vehicles", Journal of Aircraft 52(6), 2015, doi:10.2514/1.C033118. Abstract only.
6. Phillips, W. F., Hunsaker, D. F., "Lifting-Line Predictions for Induced Drag and Lift in Ground Effect", Journal of Aircraft 50(4), 2013. Record only.
7. Ribner, H. S., "Propellers in Yaw", NACA Report 820, 1945. [NTRS](https://ntrs.nasa.gov/citations/19930091897). Record only.
8. Project registry of local aerodynamic data: [RC aero data sources](../flight-dynamics/rc-aero-data-sources.md).
