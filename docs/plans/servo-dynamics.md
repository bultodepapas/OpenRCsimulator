# Servo load, power and failure plan

Scope: the **proposed** fixed-wing control-servo model, its data dependencies and acceptance work. D6-SRV-00 has a source and decision packet; the loaded product model is not implemented. Existing normalized slew and interval integration do not establish torque, current, heat or receiver-bus behavior. [Current aircraft contract](../AIRCRAFT_CONTRACT.md) · [Project priorities](../../ROADMAP.md#engine-physics-and-measurements) · [Track ownership](../TRACKS.md)

The first intended installations are the Stik, then the P-51 load case. The [Savox hardware plan](savox-servos.md) owns product records, installation topology, mass substitution and catalog-speed conversion. This plan expands its D6-SAV-06 loaded-response work. **D6-SAV-01–04 precede D6-SRV-03; D6-SAV-05 also precedes the Workshop page.** Manufacturer data and held-out validation must precede physical claims; fleet implementation alone cannot qualify a product.

## Current implementation and boundaries

| Area | What exists and what remains |
| --- | --- |
| Ordinary fixed-wing actuation | `FlightSession._pre_step` advances roll, pitch and yaw with a common normalized rate and supported failure factors. Flaps and the glow carburetor have separate mechanisms. There is no per-product loaded flight-control servo. [Session](../../app/sim/flight_session.gd) · [Actuator helpers](../../app/physics/control_actuators.gd) |
| Alternative integration | `step_normalized` has callers in `slew_interval.gd` and `slew_trajectory.gd`. The opt-in `normalized-slew-arrivals-v1` adapter samples accepted linear trajectories within the tick and pins its partition policy. Its restricted electric-aircraft domain includes propulsion, but no servo motor, hinge-load or receiver-bus law. Preserve its identity and admission independently of this proposal. [Interval adapter](../../app/sim/servo_interval_flight.gd) · [AC-12 registration and revisions](../research/aircraft-creator/AC-12-servo-arrivals-2026-11-16.md#explicit-policy-identity-and-complete-candidate-registration) |
| Prescribed-angle mechanics | The bounded prescribed-angle helper supplies an ideal massless carrier's angle and kinematics. Its slew/lag parameters are not measured servo power or heat. [Law and preparation](../../app/physics/control_actuators.gd) |
| Failures and incidents | EM already stages supported logical-control, source and receiver-profile failures. Physical servo overload events and their repair-cause adapter remain proposed. Reuse the existing event/report contracts. [Failure scope](failure-mode.md#implementation-checkpoint--current-scope) · [CR-37 dependencies](crash-damage-economics.md) |
| Electrical supply | `pack_ecm` includes prescribed auxiliary **propulsion-pack current**. A receiver supply, BEC conversion and individual servo demand need a new qualified capability; the auxiliary field is not receiver-bus current. [Pack solver](../../app/physics/battery/pack_ecm.gd) |
| Workshop | The compiler scales inventory masses and refuses measured `mass_edits` with changed scale, weight or tank capacity. Product substitution on scaled aircraft needs an explicit compiler rule. Existing saves keep their identity. [Compiler](../../app/workshop/compiler.gd) · [Hardware contract](savox-servos.md) |
| Presentation and prices | Mechanical audio accepts an optional `load`; the economy catalog already has servo and gear-set prices. Neither supplies physical product validation. [Audio contract](../servo-retract-audio-implementation.md) · [Economy catalog](../../app/data/economy/catalog.json) |

AS owns aircraft schema, geometry and installations; AE owns recipes, compilation and Workshop; EM owns failure episodes and receiver semantics; BAT owns supply integration; CR owns incidents and repairs; HUD/AUD own presentation. Coordinate shared files with those owners. Proposed new implementation lives under `app/physics/servo/`, with dedicated tests, scripts under `research/servos/` and dated records under `docs/research/servos/`. Existing `test_servo.gd` and interval-integration tests retain their owners.

## Data and geometry prerequisites

Derive the installation from generated aircraft geometry and identified hardware. A rendered servo count is not an actuator topology. The Stik visual has two aileron servos while the intended stock physical installation uses one central servo. Split grouped inventory items before substitution; replace hardware mass once at its declared station and preserve the full inertia calculation. [Stik geometry](../../app/aircraft/ugly_stik_geometry.gd) · [Visual controls](../../app/aircraft/ugly_stik_controls.gd) · [Savox installation rules](savox-servos.md)

Investigation 06's estimated 0.08 × 0.6 m Stik elevator is not the generated 0.0368 × 0.559 m surface. Because the rectangular hinge estimate scales with chord squared, that difference changes the illustrative load by about a factor of five. Re-derive each surface, balance and gap before predicting authority. The Stik inventory's 4.8 V pack also differs from D6-SAV's explicitly selected 6 V comparison; never infer servo voltage from the propulsion pack.

Product quantities need units, provenance, voltage and uncertainty. Missing deadband, frame timing, lag, holding, back-drive or thermal data remain absent or explicitly estimated **class** values. A nominal voltage outside the product's published range refuses that installation. Prices remain outside physical identity. The [D6-SRV-00 packet](../research/servos/D6-SRV-00/README.md) and [source manifest](../research/servos/D6-SRV-00/sources.json) record the reviewed datasheets and their limitations; they are dated evidence, not a completed catalog or fleet qualification.

Proposed aircraft data separates `surfaces[]` (hinge geometry and coefficient provenance), `installations[]` (product, channel, driven surfaces, linkage, station and bus) and `buses[]` (source, wiring and receiver). AS must admit the eventual schema. `actuation.servo_load`, `servo_installations` and `servo_supply` are **proposed names**, not accepted keys. Real hardware would keep its mass, torque and speed under virtual scaling while the airframe and linkage scale. This requires a new compiler identity and a bounded servo-only exception to the current mass-edit restriction; no saved build migrates silently.

## Proposed physical model and unresolved laws

The levels separate deliverables: **L2** adds product speed, deadband, lag and frame timing; **L3** adds hinge load and holding response; **E** adds electrical supply; **T** adds thermal response; **D** adds sourced damage. Existing slew remains the compatibility baseline for ordinary aircraft; the separately selected interval law retains its own contract. Neither is silently upgraded.

### Hinge load and linkage

Use `H = q S_f c_f C_h`, with `C_h = C_h0 + C_hα α_s + C_hδ δ + C_h,tab δ_tab`. Obtain local speed and incidence from the aerodynamic model's own flow definitions, including propwash where admitted. Hinge torque loads the mechanism; adding it again to body loads would double-count the existing aerodynamic force/moment. Preserve `aero.conventions` signs.

Investigation 06 proposes Roskam/DATCOM methods through FAST-GA, with plain-surface illustrative bands `C_hδ = −0.9…−0.5 /rad` and `C_hα = −0.5…−0.2 /rad`. These are provisional inputs, not calibrated coefficients for every RC surface. Geometry, balance/horn/gap corrections and uncertainty belong in the record. [Derivation and sources](../research/roadmap-investigations/06-radio-input-servos-latency.md#4-servo-model)

The approximate linkage is `δ = asin((r_s/r_h) sin θ)`; use a qualified four-bar solution for raked arms or differential. Test both directions, invalid geometry, stops and the investigation's −22°/+15° raked-arm case. For driving an opposing load, virtual work gives input-torque magnitude `|T_s| = |H (dδ/dθ)|/η_link`. Back-driving/aiding loads need their own signed power and loss convention; the same efficiency division cannot be assumed. A longer surface horn reduces required servo torque and **improves angular resolution per pulse**, while requiring more shaft travel and slowing the surface. Do not claim a universal 0.5° approximation error without its geometry domain.

Sampling hinge load once from committed state and holding it through the tick is an initial coupling proposal. Current propulsion already has stage-coupled paths, so it is not precedent for freezing every load. Compare the proposed split against a refined reference before admission.

### Drive, holding and timing

Map commands through the installation's actual pulse/travel calibration. The former 1500 µs centre and 1100–1900 µs endpoints are examples, not universal limits. Deadband and accepted frame rates are product data. Record frame phase for replay. A 333 Hz frame source cannot be implemented faithfully by one 240 Hz sample; choose and qualify intratick events, a declared averaging approximation or a restricted domain.

The proposed small-signal lag uses `x += (1 − exp(−dt/τ))(u − x)` for constant demand. Investigation 06 fits `τ ≈ 0.075 s` to a measured HD-1810MG response. Borrowing that value for a class remains an estimate, not another product's measurement. The proposed opposing-load line is `ω = ω₀(V) max(0, 1 − T_opp/T_stall(V))`; aiding load is capped at no-load speed in this approximation. Published speed and stall torque are endpoints, not a measured torque–speed curve. The source packet's KST HS08 rated-point comparison is one consistency check, not general validation.

Holding needs signed position error and a finite proportional band, for example torque magnitude `T_stall min(1, |e|/e_sat)`. The HS-755HB source reports 8.8 kgf·cm at 5° hold-out against 11 kgf·cm stall, giving `e_sat ≈ 6.25°` under that proposed linear rule. Thus partial load can produce droop before stall. A torque-balance root is a static oracle under specified assumptions; it does **not** establish stable dynamic equilibrium, back-drive speed or the motion after loss of power. Those laws and their data remain open.

The candidate `servo-voltage-twopoint-v1` uses straight-line interpolation between published voltage points for torque, speed and current. Specify whether “speed” interpolates angular speed or catalog transit time (s/60°); their reciprocals give different interior values. The earlier proposal uses proportional extrapolation from the lowest published point **only during sag**, labelled `derived`, down to an identified and qualified cut-out. A generic “servos stop below 3.8 V” observation is not a named-product threshold. The nominal installation stays within published limits. This candidate still needs independent validity evidence. Exact lag integration alone does not prove stability of the coupled hinge, drive and electrical model. Require 240/480/960 Hz refinement and rollback across frame and mode transitions.

### Current, receiver supply and heat

**The current law is unresolved.** The earlier expression `I_idle + I_stall |T|/T_stall` incorrectly adds idle current to a published *total* stall current. Even replacing its slope with `I_stall − I_idle` does not represent both holding and unloaded motion: the HS-755HB packet lists 8 mA idle, 230 mA moving unloaded and 1,500 mA stall. Specify load, speed and electrical states, validate endpoints and obtain response data before using a current law for brownout or heat.

The proposed supply includes a receiver pack or BEC, wiring/switch resistance and source limits. Reusing `pack_ecm` requires qualified NiMH/LiFe parameters for the intended pack. A BEC needs conversion efficiency/input power, current limiting and declared foldback; reflect its demand to the propulsion pack at the correct voltage, retain other auxiliary loads and avoid double counting. An independent receiver pack is a separate energy source. BAT owns this seam. A resistive relation such as `V_bus = V_src − ΣI R` still requires a defined solution of the voltage/current feedback.

Keep **RF loss, receiver undervoltage/reboot and servo power loss distinct**. A powered EM-17 hold/failsafe profile is not automatically valid during electrical failure; a receiver crossing its threshold does not prove every servo is unpowered. Identify each receiver's threshold, tolerated dip and recovery time, and each servo's supply behavior. The source packet distinguishes the AR6335's approximately 0.04 s recovery from the AR6110's possible seconds and other manuals that give only a minimum voltage. Measured sub-tick current peaks also cannot be replaced by tick averages when claiming a peak-driven reboot. EM-18 needs this qualified electrical law before a causal overload → sag → reboot claim.

The proposed lumped motor model is `C dT/dt = I²R_m + P_friction − (T − T_amb)/R_th`, using actual atmospheric temperature and the frozen-input exponential as an oracle. Motor constants, protection, binding current, shutdown and burnout require data. A commanded mechanical stop is a distinct load condition, not proof of perpetual catalog stall current. CR-35a provides a software pattern, not servo parameters. [Thermal precedent](../research/crash-damage-investigations/CR-35a/README.md)

### Damage and free surfaces

Enable a named-product damage mode only with manufacturer-supported thresholds and publication rights. Exceeding published stall torque is **not** a strip threshold. A product can have a declared load/holding approximation while lacking any qualified gear, spline, clevis or burnout mode. Synthetic threshold fixtures remain `experimental_unvalidated` and cannot rank products.

The confidence rule for damage when a hinge-load uncertainty band straddles a sourced threshold remains unresolved. Preserve that uncertainty through admission; neither the advisor's upper band nor an arbitrary percentage error establishes a physical damage law.

Gear/spline failure or a disconnected clevis may use the explicitly declared EM massless float surrogate. With zero resisting torque, its root is `δ_float = −(C_h0 + C_hα α_s + C_h,tab δ_tab)/C_hδ` where defined. This omits surface inertia, dynamic backlash and flutter; stops, residual friction and degenerate coefficients need explicit handling. Loss of electrical power and motor burnout need their own holding/friction law. Repair resolves the actual failed part, using a compatible gear kit where available. [EM topology and surrogate limits](failure-mode.md) · [CR component and cause contract](crash-damage-economics.md)

## Illustrative calculations, not installation qualification

These recomputed estimates retain the earlier comparison's assumptions: density 1.225 kg/m³, `C_hδ = −0.7 /rad` (the **midpoint**, not upper bound), `C_h0 = 0`, zero incidence/tab contribution, rectangular surfaces, unit linkage efficiency and constant stated `dδ/dθ`. P-51 uses one elevator half, chord `0.35 × 0.2525 m`, span 0.503 m, 15° deflection and ratio 15/45; it gives no credit for horn balance. Stik uses chord 0.0368 m, span 0.559 m, 20° and ratio 20/45. [P-51 geometry](../../app/aircraft/p51d_geometry.gd) · [Stik geometry](../../app/aircraft/ugly_stik_geometry.gd)

| Case | Estimated shaft load |
| --- | --- |
| P-51 half elevator, 45 / 55 m/s | 3.04 / 4.53 kgf·cm |
| Stock-size Stik, 35 m/s | 0.63 kgf·cm |
| Stik at twice linear scale, same 35 m/s | 5.03 kgf·cm |
| Twice scale with mass proportional to scale³, same lift coefficient, speed `35√2 ≈ 49.5 m/s` | 10.06 kgf·cm |

At equal airspeed, hinge load scales as `s³`. With geometrically scaled mass, wing loading grows as `s`; keeping lift coefficient then gives speed proportional to `√s` and load proportional to `s⁴`. This is **not equal wing loading**. The calculated loads are not evidence of stripping, actual blowback angles or safe product selection.

Under the proposed linear speed law at the source's 6 V catalog points, SA-1258TG+ (0.08 s/60°, 12 kgf·cm) and SA-1230SG+ (0.16 s/60°, 36 kgf·cm) have equal speed at 7.2 kgf·cm. This illustrates why no-load speed alone cannot order loaded response. It does not measure a whole surface movement, whose load and linkage ratio vary, or validate either installation. Manufacturer/held-out data remain D6-SRV-13 work.

## Integration and player tools

Proposed pure float64 modules separate hinge load, linkage, drive, bus, heat, damage and installation preparation. Use validated prepared data and typed numeric state; do not add vehicle branches to `Simulation`. The initial proposal places flap/mix and EM effective commands before bus/frame/drive/heat/damage evaluation. Resolve electrical feedback and event ordering before freezing that contract. Only aircraft-data functions belong in a per-tick data memo.

Position, temperature, energy, frame phase and discrete health/receiver states need explicit versioned layout and model identity, transactional rejection, exact checkpoint/restore and recorded replay. Bind accepted law and catalog bytes through the compiler. The earlier checkpoint-v2 claim is obsolete; the current optional servo interval adapter uses v16, which is not an approved layout for this new model. Rejected ticks must not emit notices, spend energy or retain damage.

Before independent-actuator topology exists, several servos on one logical channel can only share a declared position/load-split surrogate. Do not claim independent surfaces or halve an elevator derivative. New events such as `servo_overload`, `servo_stripped`, `servo_thermal_shutdown`, `servo_burnout` and `receiver_brownout` are proposed adapters to EM, versioned logs and CR, not existing emitted events. Presentation reads accepted observations. Audio may consume the existing load input only after power and motion semantics are defined.

The proposed Workshop selector is D6-SAV-05's selector, not another hardware UI. Compare compatible products at actual bus voltage, show installation/arm/horn travel, mass/CG change, sourced limits and uncertainty, and explain refusals. The advisor's proposed margin is `T_stall(V_bus) / T_required(V_dive, δ_max, upper coefficient band)`. Aircraft-specific `V_dive`, the coefficient band and badge rules remain unresolved; a computed terminal dive is not automatically an approved design envelope. Show holding error only for an admitted holding law. Too little servo travel can lose resolution; a longer surface horn does not inherently do so.

A proposed bench uses the same flight module for step/sine input and airspeed or arm-weight loading. Bench damage must not mutate the draft or economy. Use ordinary Apply/undo/reset/save/trial transactions. Qualify keyboard/controller use, EN/ES, 1080p first and the repository's separate Retina policy. Telemetry can expose load, bus voltage, temperature and receiver state; a post-flight report can summarize accepted stress/events and their causal repair chain. These interfaces remain pending.

## Work sequence and acceptance

Project priority belongs to the [roadmap](../../ROADMAP.md). The durable [OD1–OD7 decisions](../decisions/flight-sessions.md#rigging-offsets-and-loaded-servos-are-different-models) constrain every step. Source intake can proceed alongside software, but unsupported physical claims and product damage remain blocked.

| ID | Dependency, next action and closure evidence |
| --- | --- |
| **D6-SRV-00 — partial** | Prefix is registered; source/decision packet exists. Still derive geometry, coefficient methods/bands, `V_dive`, advisor criteria and the manufacturer request/intake template. This guide corrects the illustrative arithmetic; independent implementation oracles and physical calibration remain required. |
| D6-SRV-01 — hinge observer | After geometry admission: same aerodynamic local flow, signs and analytic surface oracles. Observer-only reference flights must remain byte-identical; compare 240/480/960 Hz. |
| D6-SRV-02 — linkage | Both-direction four-bar, differential, derivative, travel and binding oracles; refuse invalid geometry. |
| D6-SRV-03 — L2 drive | Requires D6-SAV-01–04. Qualify speed conversion, deadband, lag, frame crossings and exact replay; preserve inactive behavior and the separately selected interval law. Existing helper callers do not complete this step. |
| D6-SRV-04 — L3 load | Requires 01–03 and admitted holding/back-drive laws. Stik then P-51 comparisons: torque balance under stated assumptions, energy behavior, refinement and complete matched-command candidate replay. |
| D6-SRV-05 — bus | After loaded drive and BAT/EM contract agreement: current/speed data, BEC/pack power balance, catalog-voltage checks, dip/reboot semantics, deterministic causal fixtures and rollback. |
| D6-SRV-06 — heat | After electrical dissipation is defined: exponential oracle, sourced constants/protection, binding and repeated-call/rejected-tick behavior. |
| D6-SRV-07 — damage | Requires electrical/thermal laws and supported thresholds. Synthetic transition, float-surrogate, checkpoint and once-only accepted-event tests; no named-product mode without its data. |
| D6-SRV-08 — Workshop | Requires loaded drive and D6-SAV-05. Qualify recipe/compiler identity, mass substitution/scaling, save/load, undo and failed launch; navigation, localization and displayed limits. |
| D6-SRV-09 — bench | After admitted drive: identical-input bench/session parity; isolated draft and economic state. |
| D6-SRV-10 — observation | After accepted event/state contracts: versioned log channels, HUD/debug fields and audio mapping; rendered and listening evidence separate from physics. |
| D6-SRV-11 — report | CR-37 adapter, causal incident and correct part/kit quote. Price edits must leave trajectories identical. |
| D6-SRV-12 — fleet adoption | Admit each declared installation with software evidence, sourced/estimated parameters and explained golden changes; retain experimental status where physical validation is incomplete. Stik variants, Extra, P-51, F4U, Vantage Jet, MoonRunner X99 (historical X8 route) and Turbo Lumber need their own proof. Proposed cards `servo_authority_dive`, `servo_blowback_recovery`, `rx_bus_sag` do not exist yet. |
| D6-SRV-13 — physical validation | Manufacturer intake with publication permission; tolerances fixed before fitting and independent held-out traces. Owner bench is optional. This gates physical claims separately from SRV-12 software adoption and does not close pilot handling. Named-product damage thresholds must already be supported before that mode is admitted. |
| D6-SRV-14 — extensions | Separate evidence for compliance/buckling, multiple drives per surface, flaps/retracts/steering/throttle and helicopter cyclic. Flutter, persistent wear and per-unit scatter remain excluded by OD3/4/7. |
| D6-SRV-15 — consolidation | After accepted delivery: update Workshop/aircraft contracts and release notes, then retire completed plan material through Git history. |

All steps except the stated partial SRV-00 packet remain pending. The original sequence places SRV-12 software adoption before SRV-13 physical closure; whether production promotion must wait for all physical and pilot gates remains an explicit policy decision. No software admission establishes physical accuracy. Full application, package, real-device and pilot evidence retain their own scope.

The initial performance target is **≤1% of a complete aircraft tick at 240 Hz**, to be measured on the accepted workload; it is not an achieved budget. Measure allocation and observer cost without recomputing the physics in HUD/log code. Use the existing [physics verification](../tools/physics.md), [flight-log workflow](../FLIGHT-LOGGING.md), [flight-test process](../../research/flight-test/README.md) and [checked app/UI tools](../tools/README.md).
