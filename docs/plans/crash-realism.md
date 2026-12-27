<a id="crash-realism-plan-causes-proportional-outcomes-fire-and-cost"></a>

# Qualify crash realism and recoverable contacts

The crash track owns the evidence needed to tell a near miss from a damaging contact, and to make a wreck look and sound like the aircraft, part and surface involved. The [crash guide](../CRASH-DAMAGE-PLAN.md) describes what players can use. The [roadmap](../../ROADMAP.md) owns project priority and Gate CR. Physics owns accepted motion and contact events, model owners supply geometry, and CR owns their presentation in `app/render/crash/`. Repair estimates consume independently admitted observations. [Track ownership](../TRACKS.md) · [Ground physics](advanced-ground-flight-physics.md) · [Assessment and repair](crash-damage-economics.md)

<a id="1-historical-baseline-code-on-13-october-2026"></a>
<a id="2-scope"></a>
<a id="3-design"></a>
<a id="6-decisions"></a>
<a id="7-risks"></a>

## What the presentation estimates

The original baseline found that whole-aircraft mass, slide speed and absolute joule bins overrated glancing hits (F1–F3). Guessed parts, radial bursts and name-based fuel detection made different crashes look alike (F4–F6). The cause display, soft hull contact and bounded setup addressed the other findings (F7–F9). For example, the Stik wingtip engaged about 5–7% of the aircraft mass in the surveyed poses. A tip brush and a nose-in at the same airspeed should look different. [Impact-model research](../research/crash-damage-investigations/05-architecture-impact-model.md) · [Original presentation and budgets](../research/crash-damage-investigations/CR-22a/README.md)

<a id="31-impact-measure-cr-08b"></a>
<a id="32-named-contact-points-cr-01d"></a>

### Grade the contact point

**CR-01d / CR-08b / D1.** Bind the selected point to the aircraft's generated `crash_hull_components`. A label identifies a probe. Structural sections, inventory items and financial groups have their own mappings. Mark a geometric guess, missing point or CG velocity proxy explicitly. If a future nearest-feature approximation is used, report its distance. The Stik's 26 model-derived points improve flat-plane coverage. Narrow obstacles still fit between probes and control deflection moves trailing edges. [Aircraft contract](../AIRCRAFT_CONTRACT.md) · [CR-01d](../research/crash-damage-investigations/CR-01d/README.md) · [GP-07 coverage and limits](../research/ground-physics/GP-07/README.md)

For a rigid point against static geometry, `1/m_eff = 1/m + (r × n)ᵀ I⁻¹(r × n)`, with a unit normal and inertia about the live CG. CR-08b takes the highest of three estimated classes. The surface transfer, sliding friction and aircraft `crash_tolerance.presentation_durability` (default `d = 1`) are presentation inputs. The undeformed gear location identifies a leg. Without wheel kinematics the director pairs whole mass with the velocity of the center of gravity (CG). In a fixed-datum body the CG velocity is the datum velocity plus angular velocity crossed with the offset to the CG. Use the swept mass sample when available and the accepted endpoint otherwise. [Effective mass](../../app/physics/effective_mass.gd) · [Estimator](../../app/render/crash/severity.gd) · [Director](../../app/render/crash/director.gd)

| Channel | Quantity and use |
| --- | --- |
| Normal | `E_n = ½ m_eff v_n²`. Grade `transfer × E_n / (m × d)` with inclusive C0/C1/C2/C3 ceilings 0.5/2.5/25/150 J/kg. Above 150 is C4. Dividing by aircraft mass makes comparable nose-ins size-consistent. |
| Slapdown | Grade `transfer × max(0, ½ m v_CG,n² − E_n) / (m × d)` when a closing CG speed is available. It bounds what may reach a second contact without adding residual rotational energy. Do not add a second measured impact. |
| Abrasion | `min(μ m_eff v_n v_t, ½ m_eff v_t²) / (m × d)` reaches C1 at 1 J/kg and cannot release structural sections. It represents a short-impact proxy. Sustained rubbing needs an accepted work history. |

Use the worst qualifying new normal impact when testing soft-hull terminal admission. Its default transfer-free threshold is **≥ 2.5 J/kg**, with a separate **> 0.08 m** deep-crush backstop and aircraft-specific overrides. The director floors a soft-rule terminal display at C2. Secondary wreck exposure may grow a visual breakup estimate. Only physics decides whether flight continues. [Hull law](../../app/physics/hull_contact.gd) · [Gear and moving CG check](../research/crash-damage-investigations/CR-08b/README.md#gear-travel-and-moving-cg-correction--2026-12-22) · [Grade examples and parity](../research/crash-damage-investigations/CR-08b/README.md)

<a id="33-proportional-outcome-ladder-cr-09b-cr-03b-cr-02b"></a>

### Read the visual and audio ladder

| Display class | Wreck and sound |
| --- | --- |
| C0 touch / C1 scrape | Keep the airframe together. Use a soft surface thud for C0 and a short scrape tail from C1. The live prop-strike latch can already have removed the blades. |
| C2 local damage | Release only an available mapped small part. An unmapped tip or belly can stay intact. Use a light crack, local chips and rattle. Propeller/engine hits can add an engine-cut cue. |
| C3 structural / C4 destroyed | Start with the struck assembly at C3. A concentrated C4 nose impact can leave the tail attached. The most severe cases release all available sections. Use heavy crack, tear and debris. Release from the contact outward in time. Parts inherit rigid point velocity at their own centers of mass. |

The visual scatter budget is at most **12% of normal impact energy and 600 J**. Horizontal momentum leads the scatter when available. The club's `runway` is mown turf. Grass, soil, bark and foliage have distinct ejecta; hard paving produces no dust. Hard-surface sparks require a C2+ metal-group slide at ≥10 m/s, or a hot turbine at C3+. Airframe colors carry into chips, and scorch accompanies fire. Keep the fixed-wing pilot camera steady. The class ladder assigns neither real failure nor repair prices. D4 rejected invented prices inferred from visual damage; CR-40's separate sourced or labeled estimates preserve that boundary. [Breakup and delays](../research/crash-damage-investigations/CR-09b/README.md) · [Material cues](../research/crash-damage-investigations/CR-03b/README.md) · [Playback](../../app/render/crash/crash_audio.gd) · [Damage decisions](../decisions/damage.md)

### Local breakup and ground trails

**Visual targets.** The [RC crash gallery](https://www.rc-airplane-world.com/rc-airplane-crashes) shows intact panels beside much smaller debris. In a [documented wing repair](https://library.modelaviation.com/article/arf-wing-repair), a stake tore through the leading edge, ribs and spar structure on one side. Keep recognizable assemblies among the debris and mix exposed wood with covering. A [helicopter inspection](https://www.modelaviation.com/post-crash-inspections) can find damage beyond what is visible on the blades and boom. These observations guide appearance only. They supply no joint strengths, probabilities or prices.

1. **Localize the initial break (CR-09).** Use the direct and slapdown channels separately. On a graded C3 nose, belly or gear strike, spread to the wing mounts above 75 J/kg direct or with C3+ slapdown. A C3 wing strike stays on its side unless both channels reach C3. At C4 a front strike up to 300 J/kg direct with less than C3 slapdown can spare the tail. These provisional display thresholds use half and twice the C4 reference. A later secondary hit can change the result. Prefer the closest matching leg or drive where the contact locates one. Keep the helicopter's own blade and boom rules. [Selection](../../app/render/crash/wreck.gd) · [Locality cases](../../app/tests/test_crash_locality.gd)
2. **Show the material (CR-03c).** Reuse the stock profile's construction class only for a matching aircraft and input hash. Use slender wood splinters, bulkier foam or short composite chips, mixed with painted fragments. Unmatched builds keep the model palette. Keep authored fracture interiors and premium parts. On other separable half-wings, [fit a hidden cut face](../../app/render/crash/wing_fracture.gd) once during preparation using the existing scuff queries. Sample the top and bottom skins across 22 stations. Require five consecutive valid samples, prepare up to four faces and expose only released sections. Wood shows rib webs and broken spars, foam has shallow tears and laminate shows dark shards. These details are visual estimates. Skip ambiguous or merged sections. [Root tests](../../app/tests/test_crash_wing_fracture.gd) Rotor chips follow bounded blade motion even when the fuselage has little forward speed. Reuse the chip MultiMesh, cached mark texture and prepared emitters within the [existing limits](#measure-presentation-cost-on-the-target-host). [Effects](../../app/render/crash/effects.gd) · [Helicopter](../../app/render/rotor/heli_crash_presentation.gd)
3. **Trace ground contact (CR-03c).** Orient the first gouge with the contact velocity. Sample the sliding core at most once per 85 ms while it contacts the wreck ground plane at 1.5 m/s or faster along the surface. Reuse the touch emitter at most once per 320 ms. Use shorter, fainter scuffs on light contact and suppress soil on pavement and water. Debris hitting another piece in the air cannot create a ground mark. A local tangent and the core position approximate the path. [Ground tests](../../app/tests/test_crash_wreck_surface.gd)
4. **Explain the estimate (CR-40).** Show the recorded contact readings with the [parts breakdown](../CRASH-DAMAGE-PLAN.md#accident-costs-in-the-current-game). Preserve unknowns and label independent peaks. Visual release, scorch, chip count and fire do not change the bill. The [X-Cell preview](crash-damage-economics.md#x-cell-contact-preview) uses the accepted terminal contact and the speed of the struck shaft. A verified installation, secondary damage and repair options remain open.

[Aircraft bindings](../../app/aircraft/crash_bindings.gd) only affect the wreck. The Mustang uses its two dihedral frames beneath the common incidence pivot. The detached panel takes its fittings and its attached main gear unless the leg releases separately. For the Avanti, [the section map](../../assets/aircraft/avanti-s-a200/compile_crash_sections.gd) returns the right root fillet to its panel without replacing the stock model. Regenerate it with the checked script runner after import. Pass `-- --check` to verify it. On the next Avanti export, match complete side tokens so `_Low_R` stays on the right, then retire the map after both sides pass [the wing checks](../../app/tests/test_crash_wing_fracture.gd).

### Other aircraft

- **Training glider and experimental Minuet.** The [lesson adapter](../../app/vehicles/glider/glider_crash.gd) uses the fixed-wing impact snapshot and shared wreck. Belly support leaves the model intact. Wingtip contacts can release one panel and its fittings while the tail stays on the core. A [soaring repair account](https://library.modelaviation.com/article/radio-control-soaring-201007) illustrates the different repair scopes of a wing and a tail boom. The Minuet study requires the external GLB. Its Blender section IDs identify the folding propeller, motor, canopy, undercarriage and lifting surfaces.
- **FPV quad.** [Rotor health](../../app/vehicles/multirotor/multirotor_visual.gd) drives wobble below full health. Below 75%, a single estimated tip is missing. At zero, only short painted roots and the motor bell remain. The rotor index locates [chip bursts](../../app/vehicles/multirotor/quad_crash_fx.gd) at each hub. Only terrain contacts can scuff the ground. Water suppresses the dry impact burst.
- **Blimp.** A hard hull strike loads the [skin](../../app/vehicles/airship/airship_crash.gd) through the envelope, fin or gondola. The deepest buried probe in the accepted pose approximates the loaded patch. Up to 15.5 cm of compression plus shallow folds, a damped rebound and a residual crease illustrate fabric motion. The blimp uses one slope-aligned mark and 24 dust particles on confirmed ground. Motors coast down. The [repair distinction between small holes and envelope replacement](https://rcblimp.net/blimp_repairs.htm) remains an inspection question. Gas loss and tearing are unmodeled.
- **X-Cell.** A local C2 [vertical fin contact](../../app/render/rotor/heli_wreck.gd) can shed the fin by itself. Stronger tail strikes can release the boom. A rotor hit uses blade speed and the contact position, including the horizontal offset of a fence strike.

These are visual estimates. See [specialty inspections](crash-damage-economics.md#specialty-flight-inspections) for the independent cost inputs.

**Next checks.** Compare light brushes, one-sided strikes, nose-ins and rotor contacts against pilot footage at the usual flying distance and in inspection view. Check 1080p frame cost on an idle target before changing pool sizes. Prioritize missing part boundaries and exposed ribs in the source models where a merged mesh hides the damage. For CR-02c/03c, qualify per-piece contact positions and loaded slip distance before adding sustained scrape sound or wear. Any future damage that changes flight belongs in the accepted vehicle model with native/reference, checkpoint and replay tests.

<a id="35-causes-cr-01e"></a>

### Explain the cause

The propeller severity group includes the spinner. A ground-roll hit in that group needs a matching powered disc observation on the impact tick to identify a terminal prop strike. With no observation the card reports the contact area. An earlier continuing-flight strike remains a separate factor. The terminal observation is available with accident recording enabled and leaves the shaft and wreck release rules unchanged. [Ground and dive checks](../../app/tests/test_crash_cause.gd)

**CR-01e / D5.** The director keeps up to 5 seconds of read-only telemetry at a nominal 20 Hz of simulation time, sampled from render updates. Scenery comes first. With sufficient history the rules distinguish ground handling/prop strike, dead stick, spin/tip stall/stall, dive or late pullout, gear/hard landing, steep bank and flight into ground. Missing history can yield unknown. The diagnostics card and `CRASH CAUSE` log include the contributing observations. For gear overtravel the card shows one leg in authored order and the excess at the detected tick. The reported speed includes separating motion. Only closing motion supplies normal impact energy. The grade remains an estimate and never enters accident costs. A disconnected input device triggers the session's safety pause. The [simulated receiver-loss profile](failure-mode.md#mechanisms-and-aircraft-eligibility) keeps flight running. Receiver loss, gust, an empty tank and low battery have no dedicated crash-cause rule. Pilot-labeled cases and a later log-screen decision belong with the owner/menu track. [Classifier and thresholds](../../app/render/crash/cause.gd) · [Examples and limits](../research/crash-damage-investigations/CR-01e/README.md)

<a id="34-energy-sources-fire-fluid-and-smoke-cr-22b"></a>

### Sources and ignition

[Turbine incident guidance](https://www.bvmjets.com/Pages/Safety/safety-march02.htm) and [RC jet fire experience](https://library.modelaviation.com/article/radio-control-jets-28) motivate checking fuel and a hot source separately. Use the accepted kerosene sample from the first frame of the effect. High speed alone cannot ignite an empty jet. The short flash gives way to flames rooted at the spill, with smoke leaning farther downwind. Keep elevated impacts off the ground mark layer.

**CR-22b/d / D1 / D3.** Inventory declares `energy_source`. Hot turbine kerosene needs estimated rupture and C3+. Running gasoline can ignite on a central C4 hit. Unignited ruptured liquid can leave a wet stain, including glow fuel. LiPo at C3+ on a central component can vent after an estimated 5–30 s and flare only in the worst band. A tagged pack is not a measured battery-section strike. Fuel ignition can add a short size-limited flash. The current kerosene/gasoline duration comes from the selected fuel outcome. A source-less impact produces no fire or blast. Rates, rupture and delay remain presentation estimates. [Outcome and constants](../../app/render/crash/effects.gd) · [Source review](../research/crash-damage-investigations/CR-22b/research.md) · [Source tags](../research/crash-damage-investigations/CR-22b/README.md) · [Ignition flash](../research/crash-damage-investigations/CR-22d/README.md)

<a id="9-recoverable-contact-and-near-misses--19-november-2026"></a>
<a id="91-preserve-the-implemented-foundation"></a>

## Qualify a recoverable contact

**E3d1/2/3 / D2.** Eligible interactive airplanes already have spring/damper/friction hull support and a nonterminal ground-prop strike. Scripted, capture, trace, `--soft-contacts=off` and servo-interval-law routes keep hard hull contact. Scenery, raised track dirt and selected water contacts have separate policies. GP-19 observes loaded dry hull contact at accepted endpoints, including dry ground outside actual lake coverage. Stable IDs and the bounded scrape queue preserve short brushes between render frames. The signal is instantaneous `−F_t · v_t`, in watts. It cannot establish accumulated friction work, temperature, wear or damage. Unloaded contact is silent. Pausing, reset, water and terminal ownership cancel live scrape cues. [E3d1](../research/crash-damage-investigations/E3d1/README.md) · [E3d2](../research/crash-damage-investigations/E3d2/README.md) · [GP-19 audio and limits](../AUDIO-PLAN.md) · [Nonfatal audit](../research/crash-damage-investigations/CR-AUD-2026-11-17/nonfatal-contact-review-2026-11-19.md) · [Pinned probes and reproduction](../research/crash-damage-investigations/CR-AUD-2026-11-17/nonfatal-contact-verification-2026-11-19.md)

<a id="92-outcome-contract"></a>

### Outcomes and recovery

| Case | Evidence and required result |
| --- | --- |
| True near miss | All relevant physical features clear the physical/compliant boundary plus declared uncertainty throughout the accepted interval. No impulse, damage, accident charge, scrape or mark. Independent flyby audio can continue. Preserve an unresolved tolerance band as unknown. |
| Vegetation brush | An explicitly authored compliant plant has its own material/force response. Rendered grass height, wind animation and graphics settings cannot produce the physical contact. |
| Brief solid touch | Identify the actual feature, relative normal/tangent motion and bounded response. A localized cue can accompany continued supported motion. A scuff alone says nothing about strength. |
| Sustained scrape | Accepted duration, slip path and load/work can change roll, yaw or a later contact. Pace marks/audio with loading and stop or decay on release. Wear needs evidence for the material pair. |
| Local damage with continuation | Qualify a component or mount transition under CR-07 / GP-16/17. Update affected mass, inertia, propulsion, aerodynamics and control authority. Leave a noncritical or unresolved nick unquantified. |
| Terminal escalation | Record the actual contact, cause and supported loss of continuation, or the explicit versioned fallback. Proximity, total speed or elapsed rubbing time alone cannot establish it. |

An episode can release, snag and escalate later, or pass directly to a terminal event. To claim recovery, prescribe a post-contact maneuver/command and follow-on interval. Demonstrate sustained flight or landing within the admitted model domain using energy/airspeed, attitude/rates, clearance, configuration and secondary contacts. A finite tick or moving control is insufficient. CR-11–15 damaged-flight work depends on H8 state/replay, G4b mass changes, E3d contact and CR-07 component evidence. Keep healthy flight and goldens unchanged for presentation work. [Ground-contact decisions](../decisions/ground-contact.md) · [Crash gate](../CRASH-DAMAGE-PLAN.md)

<a id="93-contact-geometry-and-timing-before-severity"></a>

### Geometry, witness and time

Use `v_point = v_reference + ω × r` in one frame and subtract the target's actual point velocity. The kinematic arm starts at the velocity reference. The impulse arm starts at the live CG, with inertia about that CG. For two dynamic bodies include both masses and inertias. A parked-aircraft proxy supplies no evidence of mutual dynamic exchange. Separate positive normal approach, tangential slip and blade spin.

At 300 km/h a reference point travels 0.3472 m per 240 Hz tick. A continuous 1 mm positive gap to an ideal plane stays clear; at 1° downward the same gap closes in about 0.688 ms. These are timing controls within a declared model domain, not fleet tolerances. Keep conservative broad-phase bounds to catch interior crossings with clear endpoints. Refine the actual rotating feature against uninflated geometry before publishing contact, or report a bounded unresolved result. A rotating-point counterexample tests one feature. Preserve the scenery and lake queries' separate earliest-anchored ties, the session's ground/scenery/lake/raised-dirt precedence and its unresolved-order refusal. Events v2 carry the earliest crossing witness separately from the selected point. [Scenery sweep](../../app/sim/scenery_collision.gd) · [Lake sweep](../../app/sim/lake_collision.gd) · [Event identities](../../app/sim/aircraft_contact_events.gd)

For a nonterminal hit at fraction `f`, consume the remaining `(1−f) × dt` and requery, or verify an equivalent time-consistent method. The current scenery path can return the response at contact time with an end-of-tick clock. Bound positional separation, added energy, event count, iterations and minimum progress. On exhaustion, report the explicit fault or unsupported state. Bind any new policy to configuration, checkpoint, replay and native admission. [Session arbitration and response](../../app/sim/flight_session.gd)

<a id="94-duration-rubbing-and-progressive-damage"></a>

### Account for a rubbing episode once

GP-14 owns entry, persistence, release, recontact and incident counting independently of pause. GP-16/17 own accepted normal/tangent impulse, duration, slip distance and dissipated work `W_f = ∫(−F_t · v_t,relative) dt`. Declare the frame and external work. Endpoint power times a whole tick can miss the entire brush. Commit work once per accepted solver piece and physical patch. Rejected stages, extra mesh probes, repeated render frames and duplicate callbacks must not multiply it. Coalesce probes under one force/work budget. If a patch law is admitted it replaces its point response. GP-07c's numerical rate bound does not calibrate friction or failure.

Distinguish coating scuff, deformation, weakening and detachment using pressure/area, construction, the material pair and measured uncertainty. Test actual snag torque, loss of support, attitude progression and secondary impacts before admitting cartwheel escalation. The CR-08 proxy is insufficient for physical wear. CR-40 may consume independently admitted evidence. A near miss adds no cost, and unknown water or prop exposure remains unknown. [GP owners and acceptance](advanced-ground-flight-physics.md) · [Repair decisions](../decisions/damage.md)

<a id="95-propellerrotor-and-water-branches"></a>

### Blade and water trials

**Propellers and rotors.** The E3d2 nonterminal fixed-wing guard uses accepted shaft speed **≥300 rpm** and positive sampled depth, including after a source cut while the shaft coasts or windmills. It stops the source and records a strike. The separate simultaneous terminal economics observation remains powered-only. Near the lake bank, 64 rim samples supplement the exact flat-plane low point (0.18 mm chord sagitta at 0.15 m radius). A sampled hit proves intersection at that point. A micrometre penetration can trigger the binary rule; clearance between samples and stopped-blade phase remain unknown. For a local nick resolve translation, body rate, signed shaft-relative rate, strike radius, blade phase/shape or declared envelope, target response and finite shaft/mount work. Partial loss needs imbalance, thrust, vibration and retained-mass changes. The published reference velocity alone cannot supply blade-contact velocity. Helicopter main/tail rotors, skids and quad props retain separate adapters. [Disc geometry](../../app/physics/hull_contact.gd) · [Coasting controls](../../app/tests/test_prop_strike_coasting.gd) · [Bank-rim controls](../../app/tests/test_prop_bank_rim.gd)

**Water.** Selected fixed-wing water contacts, including calm tangency, are terminal. Water aftermath clears the wreck pool. A versioned transient policy needs an authored wet feature, evolving wetted area/penetration, duration, impulse/drag, release and a supported continuation domain; distinguish tip, blade, wheel and fuselage. The wave interface's gap rate and fluid-particle/current velocity are different quantities. A rising surface can do work on a stationary aircraft. Depth or total speed cannot determine the load. Update typed events, checkpoint/replay, economics and presentation together. Wet feedback must preserve live-aircraft visibility and count the incident once. Floats, buoyancy, righting, boats and planing require their own model. Full-scale entry sources inform mechanisms only. [Lake event and interface speed](../../app/sim/lake_collision.gd) · [Terminal water presentation](../../app/render/crash/director.gd)

<a id="4-steps"></a>
<a id="8-round-3-analysis-and-next-steps-2026-10-13"></a>
<a id="96-existing-owners-and-implementation-order"></a>
<a id="102-dependency-order-and-reviewable-slices"></a>
<a id="103-shared-contracts-that-prevent-duplicated-systems"></a>
<a id="112-concrete-next-slices"></a>

## Which track takes the work

| Dependency | Execution contract |
| --- | --- |
| **Contact → accepted feedback.** E3d3, CR-01/02/03/08, GP-07/08/10/14/19, LU/SF/session | Qualify fixed-plane geometry, real witness, relative motion and remaining time first. General terrain coordinates with L12. Measure no-contact cost early. Then add local trails and release/recontact to the existing GP-19 dry observations. Extend the [core slide marks and puffs](#local-breakup-and-ground-trails) to qualified scrape audio and per-piece observations. Scenery/wet/wreck observations need separate admission. |
| **Support → fragment motion.** CR-06/09d3/19, CR-AUD, GP-18 | CR-09d1/d2 supply inventory mass/COM and surface friction/rebound. CR-09e/f add Stik per-leg release, tail carriers, explicit wheels/hinged controls, paired visible fracture details and torn hinges. Imported parts use `openrc_section` or a validated map on the disposable twin. The old TT-13c map applied to Timber r1. R2 uses authored sections; TT-13 retains owner readability/target-cost review. Qualify convex/simple support shapes and secondary contacts before reducing protective air damping. [Mass and surface trials](../research/crash-damage-investigations/CR-09d/README.md) · [Fracture authoring](../research/crash-damage-investigations/CR-09e/README.md) · [CR-09c map and fallback](../research/crash-damage-investigations/CR-09c/README.md) · [R2 captures and source checks](../research/timber-integration/TT-19/README.md) · [Timber gates](../TIMBER-INTEGRATION-PLAN.md) |
| **Source lifetime → plume, sound and allocation.** CR-22b/c/d/e, SM-19–21, AUD/PT, GP-22 | Use one proposed receipt with incident/event/source IDs, evidence or estimate basis, part-local anchor or explicit world fallback, start/expiry and residual lifetime. Bound released fuel by admitted onboard fuel; partition retained/unknown, unburnt mist/spill, flash and continuing burn once. A refused sample needs a disclosed fallback. Handoff cannot refill the source. Quiet battery damage, finite vent/flare pulses and residual smoke are valid outcomes. Emitting origins follow their parts; emitted puffs drift and age independently. Terminal freeze and manual holds differ. Bind elapsed aftermath time to the event and define replay/reset, frame stalls, culling and residual aging. Live profile exhaust requires advancing presentation time and needs a separate crash adapter. [Smoke ownership](../SMOKE-PLAN.md) · [Audio ownership](../AUDIO-PLAN.md) |
| **Structure → supported damaged flight.** CR-06/07/11–15/20, GP-11/12/16/17/18 | Author material/joint evidence and a small attachment graph. Qualify one component's reversible/permanent/damaged response before releasing flight mass. A connection can be rigid, hinged, tethered or separated; graph connectivity supplies no strength law. Commit retained/released mass, first moment, inertia, shapes and linear/angular momentum in one frame at the physical release instant. Optional visual seams/tethers can precede physical articulation. Godot joints, cosmetic chips and delayed visuals cannot feed forces back or defer physical failure. Qualify local blade, transient-water, restitution and optional GP-21 patch laws independently. |

<a id="10-research-integration-twenty-investigations--19-november-2026"></a>
<a id="101-selected-additions-and-existing-owners"></a>

### Twenty engineering investigations

These are proposed experiments under existing steps. The frozen report supplies alternatives, primary references, trade-offs and one qualification question per investigation at source `a866d880`. Its numbers identify research questions. [Investigations and twelve matched scenarios](../research/crash-damage-investigations/CR-AUD-2026-11-17/crash-inspiration-20-2026-11-19.md) · [43 source records](../research/crash-damage-investigations/CR-AUD-2026-11-17/crash-inspiration-sources-2026-11-19.json)

| ID | Experiment and existing owner |
| --- | --- |
| 01 | E3d3 / GP-08/10/14 / CR-01. Refine continuous grazing after broad-phase selection, including interior crossings and remaining time. |
| 02 | GP-10/12/14/16/19/21. Optional bounded contact patches distribute one load and moment budget after exact feature admission. |
| 03 | GP-11/12 / E3d1/3 / CR-09d3. Separate elastic return, damper losses and stabilization; avoid applying restitution twice. |
| 04 | E3d3 / GP-10/14/16/17 / lake. Trial one wet feature with release, recontact and local cues. |
| 05 | E3d2/3 / GP-16/17/18 / CR-20. Test spin/phase and finite shaft work, including tangential fragment birth. |
| 06 | CR-06/07 / GP-16/17. Authored bonds, alternative load paths and deterministic separated sets. |
| 07 | CR-07 / aircraft / CR-33a. Measure grain, core, layup and interface failure with uncertainty. Economics consumes the result. |
| 08 | GP-16/17 / CR-07/11–15. Extend the experimental fixed-hub attached response toward permanent set with accepted-only mutation. |
| 09 | CR-09 / GP-18. Check delayed visual mass/COM/inertia/shape transactions and separately timed physical detachment. |
| 10 | CR-06/09 / GP-17/18 / CR-11–15. Test paired interior surfaces, hinge/tether anchors and independent load-bearing qualification. |
| 11 | CR-03/09/22c. Compare optional film, chip, foam and heavy-fragment motion relative to wind after support is qualified. |
| 12 | CR-09d3/19. Prepare support proxies and test rest, wake, secondary contact and reimpact before damping changes. |
| 13 | E3d3 / GP-14/19 / CR-02c/03c. Space trails by loaded slip distance; qualify wet, live and wreck observations separately. |
| 14 | CR-22c / SM-19/21. Probe CPU/GPU support for soft particles, flipbooks and bounded secondary effects; keep fallback cues. |
| 15 | CR-22b/c / SM-19–21. Adapt wind entrainment, curl, dilution, growth and lighting to the aftermath timeline. |
| 16 | CR-22b/d. Partition a finite release into mist, spill, flash and fire. Luminous effects impart no physical blast. |
| 17 | CR-22b / GP/CR. Trial deterministic quiet/vent/flare/residual battery alternatives, distinct from thermal failure or charges. |
| 18 | CR-22b/d / SM. One finite source receipt and emitter anchor with independently aging residual particles. |
| 19 | GP-14/19 / CR-02c/03c / AUD-11/15/16. Test material impact, tear/rattle tails, held scrape/release and listener delay. |
| 20 | CR-22c/e / GP-22 / SM-21 / AUD/PT. Account for all simultaneous sources, geometry, particles, decals, lights, voices, queued births, callbacks and memory. |

<a id="11-game-source-integration-two-rounds-of-ten--20-november-2026"></a>
<a id="111-accepted-increments-and-ownership"></a>

### Twenty simulator and game studies

G01–G20 identify two research rounds at `48580b75`. Eighteen inspect pinned public code. BeamNG.drive and Teardown use first-party documentation, and PicaSim has noncommercial terms. Use the experiments and provenance when evaluating a design. No external code or assets were admitted through this research. [Study report and discriminating experiments](../research/crash-damage-investigations/CR-AUD-2026-11-17/game-collision-studies-20-2026-11-20.md) · [109 source anchors](../research/crash-damage-investigations/CR-AUD-2026-11-17/game-collision-sources-2026-11-20.json) · [Provenance](../research/crash-damage-investigations/CR-AUD-2026-11-17/game-collision-provenance-2026-11-20.json)

| Study | Question to carry into the owning step |
| --- | --- |
| G01 PicaSim | E3d2/3, GP-10/14/16/17, CR-20. Can a physical component witness distinguish overlap from a strike? |
| G02 Rigs of Rods | GP-11/12/16/17/19, CR-07. Can one component distinguish directional elastic response, permanent set and failure? |
| G03 BeamNG.drive | CR-06/07, GP-16/17. Test trigger/follower links against spurious cross-side damage while allowing real transmitted loads. |
| G04 VDrift | CR-09, GP-18. Verify an active caller/build and reconcile retained, pending and released mass at every transition. |
| G05 SuperTuxKart | GP-14/19, CR-02c/03c, AUD. Deduplicate exact requests while preserving simultaneous patches, layers, grains and recontacts. |
| G06 Pioneer | E3d1/3, GP-10/14/19. Use point-relative normal/tangent response. Future mutual contact needs AFC-23. |
| G07 OpenClonk | CR-06/07/09/22c/e. Test construction-specific cosmetic mixtures and secondary-birth identity without removing flight mass. |
| G08 OpenRA | CR-09/22b/d, SM-19/20, AUD. Hand sources from aircraft to wreck, retire each once, and keep paint damage local. |
| G09 Teardown | CR-06/09/19/22c/e. Distinguish disconnected material from removed material; use actual support before resting chips. |
| G10 Space Station 14 | CR-09/22c/e, GP-22, SM-21, AUD. Account for spawned pieces, backlog and overflow without delaying physical damage. |
| G11 FlightGear | E3d2/3, GP-10/14/16/17/18, CR-20. Compare moving support, wet contact and rotor claims against independent blade geometry. |
| G12 DOOM 3 | E3d3, GP-08/10/14, CR-09d3/19, CR-02c/03c, AUD. Check remaining live time and support/COM before tuning wreck rest. |
| G13 Overgrowth | CR-AUD-30, GP-14/19, CR-02c/03c, AUD. Bind contact to the actual entity, region and material; proximity cannot identify a person strike. |
| G14 Beyond All Reason | CR-09/19/22b/c/e, GP-14. Preserve major-part readability and source identity. Its game/compiled-script/engine pairing was unverified. |
| G15 Veloren | CR-22c/d/e, SM-19–21. Bound fractional emissions, expiry/debt, upload and allocation costs under jitter. |
| G16 Endless Sky | CR-09/22b/c/d, SM-19/20. Distinguish source and emission velocities; assign birth age only at supported times. |
| G17 Warzone 2100 | CR-09d3/19, CR-02c/03c/22c/e. Compare important bodies and expiring chips under rest, wake and reimpact. |
| G18 Mindustry | CR-22b/c/d/e, SM-21. Keep source kind, released amount, allocation and visual demand separate through handoff. |
| G19 The Powder Toy | CR-07/22b/c/d, SM-19–21. End finite emission while retaining appropriate material appearance after cooling. |
| G20 VoxeLibre | GP-10/14, CR-09/19/22b/d. Distinguish contact, water and shielding queries; carry known/unknown causal provenance through delayed effects. |

<a id="12-cr-aud-remediation--20-november-2026"></a>

## Open audit work

The [CR-AUD-01…34 ledger](../research/crash-damage-investigations/CR-AUD-2026-11-17/remediation-2026-11-20.md) identifies each counterexample, regression, batch, source and qualification limit. R1 delivered 02/03/18/19/24/34 (helicopter body response, coasting prop, ground precedence, pause publication, bank rim, moving-wave interface). R2 delivered 20/21/22/25 (quad aftermath, kick energy bound, airship recording identity, finite-disc witnesses). R3 delivered 14 (rigid scenery proxies for both cars). Preserve the ledger's other fixed controls: 01, 04–13, 15–17, 26 and 28–30. In particular, pending sections stay on the core until mass, first moment and box transfer together; effect age consumes the whole supplied time while chip integration is bounded to eight 50 ms steps; `apply_energy` owns fire duration from the selected fuel outcome. [Wreck release](../../app/render/crash/wreck.gd) · [Effects clock and fuel](../../app/render/crash/effects.gd)

| Batch | Open work and gate |
| --- | --- |
| R1b · 27 | Sweep the compressed bottom of each deployed wheel against obstacle proxies through a separate `gear_probes` binding. Copying undeformed supports into the hull would hit buried geometry and corrupt indices. For frangible/soft contacts test the dissipative wheel impulse; for hard contacts grade the impulse and gear observation against a declared tolerance. Earliest incident wins, hull wins a tie, damage counts once. Cover the Avanti taxi box, curbs, gear-up belly support, ordinary landings, replay and native requalification. |
| R4 · 23 / 31 / 32 / 33 | Resolve submicron capsule entry (23), rotational padding misread as contact (31), remaining-time scenery response (32) and owner decision on transient water (33). Compare 240/480 Hz flight logs, true penetrations and positive gaps, with no false clears. Promote the original failing witness to the owning suite. |
| R5 · presentation | Trial per-section compound proxies against the current attached-set box. Earlier compounds tripped on gear boxes in a sideways slide; retune and verify rebound/rest. Quad and airship lens strikes need authoritative obstacle identity. Capture asymmetric, sloped-ground and scenery crashes at 1080p. |

Check each vehicle adapter independently. In particular, helicopter nonterminal body/scenery response lacks a matching damage/event/statistic and the response retains a contact-time body against tick-end subsystems. Quad/blimp water termination supplies no flotation, quad disc sampling has finite coverage and its kick is bounded rather than a solved blade impulse. Cars use bounded rigid wall proxies with disclosed omissions and drivable foliage. Preserve the actual contacted obstacle/entity; nearby people, parked vehicles and aircraft are separate cases. [Helicopter response](../../app/sim/helicopter_flight_session.gd) · [Quad plant](../../app/physics/multirotor/controlled_plant.gd) · [Airship session](../../app/sim/airship/session.gd) · [Car scenery](../../app/physics/ground_vehicle/scenery_walls.gd)

<a id="5-acceptance"></a>
<a id="97-qualification-matrix-and-efficiency"></a>
<a id="104-fleet-performance-and-visual-acceptance"></a>
<a id="113-acceptance-additions-from-the-game-studies"></a>

## How to qualify a change

**Numerical controls.** Declare geometry, uncertainty, tolerances, solver identity and equal initial conditions before each experiment. Match clear/tangent/penetrating geometry, including both sides of the bound. Vary normal approach independently from tangential speed (0, 15, 41.67, 83.33 m/s within the admitted domain), direction, body rates, contact duration and release/recontact. Exercise both wingtips, leading/trailing edge, belly/tail, extended/partial/retracted gear, prop and rotor. Compare plane, slope/edge, hard obstacle, breakable vegetation, separately authored grass, calm water and rising/receding waves. Include interior crossings, multiple patches, short brushes between frames, actual shaft/source state, live mass/fuel, failed candidates, bounded exhaustion and no-event parity. Verify reset, checkpoint, rollback and affected reference/native paths. Numerical fixtures and exact replay require separate physical and pilot gates. [Numerical verification](../tools/physics.md#numerical-change-checks) · [Flight logs](../FLIGHT-LOGGING.md)

**Capture the outcome.** Reproduce the eight CR-08b grading cases: Stik tip brush (normal/tangent 0.5/15 m/s, C0), belly touch (1.5/12, C1), cartwheel entry (10/8, C2 normal or C3 with slapdown), nose-in at 15 and 30 m/s (C3/C4), P-51 paved belly (1/25, C1 abrasion) and 15 m/s nose-in (C3), and Vantage/Avanti paved tip touch (1/30, C1 abrasion). Use `asphalt` for the paved cases. Add a tree strike and LiPo hit. Record pilot-station and inspection views with sound. Ask whether the brush reads as local, release stops rubbing, sections separate in order, and the wreck comes to rest on its support. Check the cause against pilot labels and repeat across balsa/foam/composite and relevant fuel/jet cases. [Exact grading inputs](../../app/tests/test_crash_proportional.gd) · [Fleet comparisons](../research/crash-damage-investigations/CR-08b/README.md)

Use the twelve matched research scenarios: true clear pass, loaded-tip release, material-seam scrape, blade variants, wet entry/exit, repeated attached load, asymmetric separation, rest/reimpact, wind-driven fragments, finite fuel, battery alternatives and concurrent cold/warm stress. Compare source/layer/patch identity at real release/recontact, including simultaneous events. Keep endpoint and known sub-tick times distinct. Test 200 and 250 ms stalls, manual pause, terminal freeze, culling re-entry and reset. Account for admitted, dropped and expired births. Ten synthetic concurrent sources test a component budget; production companion crash attachment needs its own proof. Match accepted flight, incidents and independent economic results across effects off/low/high and observer on/off. CR-07 requires aircraft-specific material/joint evidence with uncertainty before calibrated failure or Gate CR. [Research scenarios](../research/crash-damage-investigations/CR-AUD-2026-11-17/crash-inspiration-20-2026-11-19.md#cross-investigation-acceptance-scenarios)

<a id="36-cost-cr-22c"></a>

### Measure presentation cost on the target host

CR-22c-R1 prepared scuff BVHs, warms Compatibility shaders and starts only applicable emitters. R2 avoids repeated same-tick feedback and unnecessary shadow/sort work. R3 skips settled chips and repeated particle-clock writes. CR-22e defers valuation/archive work and stages nearby wreck scenery. Remaining work includes projected-size particle/chip LOD (the pilot can be 100–200 m away), renderer-capability probes and class/distance budgets, fresh-session first-impact GPU spikes, contact-tick cost and owner visual/listening acceptance. Probe `CPUParticles3D.amount_ratio` on the target renderer before choosing ratios or prepared per-class pools; avoid crash-time reallocation. Measure an idle target before attributing a spike to shader compilation. [CPU benchmark](../research/crash-damage-investigations/CR-22c/README.md) · [R1 native fleet rerun](../research/crash-damage-investigations/CR-22c-R1/README.md) · [R2](../research/crash-damage-investigations/CR-22c-R2/README.md) · [R3](../research/crash-damage-investigations/CR-22c-R3/README.md) · [CR-22e benchmark](../research/crash-damage-investigations/CR-22e/README.md)

| Measure | Existing budget or qualification target |
| --- | --- |
| Frame and script | CR-22a uses a 33.3 ms full-scene p95 ceiling, 1.5 ms director-update p95, 10 ms impact setup and 50 ms first impact on its stated protocol. The CR-01e targets are <5 µs for the buffer write per frame and <1 ms for once-per-crash classification. |
| Local allocation | At most 24 wreck bodies, 700 crash particles, 160 chips, 16 marks, one unshadowed light and eight crash voices per crash instance. Profile smoke has a separate 768-particle instance budget. Prepare/reuse pools; disabled features should avoid allocations. Track scene-wide counts, omitted candidates and overflow independently. |
| Audio | Historical combined Master target −1 dBFS, linear roundoff tolerance 0.00001, no clipping or dropped frames. Repeat the current ladder on the native output and obtain listening, summed Master/fleet headroom and device timing. One source-pinned Stik CrashFX tape covers loaded and silent controls. [Native scrape evidence](../research/ground-physics/GP-19/evidence/native-hull-scrape/README.md) · [Crash-owner retests](audio-realism.md#crash-owner-coordination) |

Run paired no-contact, first-contact, sustained scrape and many-contact cases. Keep prepared geometry, spatial bins, cheap proven-clear rejection, bounded queues and adaptive local refinement. Preserve the fixed 240 Hz clock. Record p50/p95/p99 and worst tick/frame, broad/narrow candidate and exhaustion counts, native solver/mixer/GPU cost, transparent coverage, allocations, RAM/VRAM, pool occupancy and repeated-session growth. Use 1920×1080 first on ordinary systems, then higher resolutions and 720p fallback. On Apple Silicon Retina, use native display pixels and record output, drawable and internal 3D size. Test the admitted renderer, Compatibility/CPU fallback and target Metal path. Headless timings and a tested resolution qualify only their measured configuration. [Display policy](../../AGENTS.md#display-resolution-priorities) · [Apple acceptance](apple-silicon-performance.md)

From the repository root, `python research/crash-damage/cr-22a/qualify.py --godot <engine> --out <new-output-directory>` runs the historical 720p/60 FPS scenarios with native display/audio. Two descending flights use the solver; scrape and wingtip use manufactured intervals. Its [protocol and capture checks](../research/crash-damage-investigations/CR-22a/README.md#budget-and-reproduction) include audio-asset verification. Run the [four-aircraft healthy-trace comparison](../../research/crash-damage/cr-22a/trace_parity.py) with `--godot <engine> --baseline <pre-change-app> --out <folder>` against a preserved baseline. Use the [1080p bench](../research/crash-damage-investigations/CR-22e/README.md) and the additional class/distance and player-view cases for current hardware qualification.
