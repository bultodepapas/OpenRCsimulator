# Twin Porter flight-realism plan

**Owner:** AS-VF / GTP-08…14. This is the flight-physics continuation of the
[Guaro3d integration plan](guaro3d-twin-porter.md). The requested outcome is a
more credible **1.60 m RC high-wing twin** in OpenRC Simulator. Implement the
highest-return, independently testable changes first. Physical validation,
pilot acceptance, software correctness and target-hardware performance remain
separate claims. The source is a print model; an exact flight-tested RC Twin
Porter target does not exist until an identified flying build is measured.

The [10 December GTP-08/09 record](../research/guaro3d-twin-porter/GTP-08-09-2026-12-10.md)
documents the first rate-moment reference repair and its bounded evidence.

## 1. Identity: what aircraft is this?

| Reference | Relevant evidence | Transfer limit |
| --- | --- | --- |
| [Guaro3d's Twin Porter concept](https://cults3d.com/en/3d-model/game/twin-porter-aircraft-concept-guaro3d) and [OpenRC source intake](../../assets/aircraft/guaro3d-twin-porter/README.md) | A 1:48 print-oriented concept supplied as an OBJ with unknown units. OpenRC chose a flyable RC scale and installation. | The mesh supplies no airfoil, propulsion, mass, CG or flight measurements. The artist's precise full-scale reference is unverified. |
| [Pilatus company chronicle](https://www.pilatus-aircraft.com/assets/media/10-History/Pilatus_Chronik_2023-EN.pdf#page=9) | Pilatus really built the **PC-8D Twin Porter** proof of concept using main Porter components, two 290 hp piston engines above the wings; Pilatus dates HB-KOA's first flight to **15 November 1967**. The [German chronicle](https://www.pilatus-aircraft.com/assets/media/10-History/Pilatus_Chronik_2023-DE.pdf#page=9) says no series production followed. | Do not claim Guaro3d's geometry or OpenRC's electric RC behavior precisely reproduce HB-KOA. |
| [Pilatus PC-6/B2-H4 data](https://www.pilatus-aircraft.com/assets/files/Model-Building-Plans/PC-6-Model-Building-Plan.pdf#page=2) | The single-engine Porter ancestor has a 15.87 m span, 30.15 m² wing and 58/52 KEAS clean/full-flap stalls at its stated maximum takeoff weight. | Its full-scale polar, turbine response and obstacle takeoff distance are not RC targets. |
| [Viking DHC-6 Twin Otter Series 400 specification](https://www.vikingair.com/sites/default/files/Viking-Twin-Otter-Series-400-Technical-Specifications-R-01-2018.pdf#page=2) | A production high-wing twin STOL comparator with wing-mounted engines and complex flaps/aileron linkage. | Its feathering/reversible turboprops and geometry are different; no coefficient transfers. |
| [E-flite Twin Otter 1.4 m manual](https://assets.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/dw5169d4cd/Manuals/EFL32050_EFL32075_MANUAL_EN.pdf#page=3) | A useful RC size and installation comparator: 1.45 m, 1.895 kg with recommended 4S pack, two CW/CCW 8 × 6.5 three-blade props, flap servos, preflight CG/throw checks and staged flight advice. | Nosewheel, counter-rotation, optional differential thrust and AS3X+/SAFE stabilization prevent copying its CG, throws or passive handling to this taildragger. |
| [Dornier Do 28 A-1 investigation](https://www.sust.admin.ch/inhalte/AV-berichte/48.pdf#page=4) | A twin, high-wing, fixed-tailwheel short-field analogue. | Its low underwing-stub engines place wakes differently; use only qualitative comparisons. |

Pilatus's PC-8D is the best historical lineage clue, the PC-6 explains the
Porter ancestry, and the DHC-6/E-flite examples inform twin and RC mechanisms.
Do not amalgamate their specifications into a fictional PC-6 twin flight manual.
Manufacturer RC setup guidance is a practical model-aircraft baseline, not a
universal aerodynamic standard. The [FAA multiengine handbook](https://www.faa.gov/sites/faa.gov/files/regulations_policies/handbooks_manuals/aviation/airplane_handbook/14_afh_ch13.pdf)
supplies test concepts, not a certifiable RC VMC. The [UIUC low-Re airfoil study](https://m-selig.ae.illinois.edu/pubs/McGranahanSelig-2003-AIAA-2003-4067-LRN-Airfoils.pdf#page=2)
shows why a small model's separation and drag cannot be inferred from the PC-6.

The [2026 FAI F4 scale-flight judging guide](https://www.fai.org/sites/default/files/2026-06/SC4_volume_CIAM_F4_Scale_2026.pdf#page=92)
offers a useful **aeromodelling observation protocol**: judge the whole flight,
including takeoff, transit between manoeuvres and landing, and assess speed,
attitude, balance and smoothness rather than one aerobatic peak. Its scale
judging compares a model with a documented full-size subject; this fictional
adaptation has no proven exact subject, so use the categories as pilot-review
prompts, not an official F4 score or a numerical speed target. Preflight mass,
CG, control-direction/throw, motor and failsafe checks follow the [E-flite RC
manual](https://assets.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/dw5169d4cd/Manuals/EFL32050_EFL32075_MANUAL_EN.pdf#page=10)
as a practical sequence, with the Twin Porter's own measured values.
The manual's [flight advice](https://assets.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/dw5169d4cd/Manuals/EFL32050_EFL32075_MANUAL_EN.pdf#page=15)
calls for gradual throttle and gentle rotation, then some power into the
approach until flare. Turn those observations into GTP-08/13 test inputs;
the manual's nosewheel, stabilization and exact throttle fractions are not
Twin Porter acceptance values. The available [FAI scale manoeuvre guide](https://www.fai.org/sites/default/files/2026-06/SC4_volume_CIAM_F4_Scale_2026.pdf#page=92)
also separates slow flight, asymmetry and landing observations; compare them
as distinct pilot experiences rather than one overall "realistic" score.

## 2. Current game model and quantitative baseline

The [generator](../../research/guaro3d-twin-porter/build_aircraft.py) owns both
[`openrc-aircraft v2` variants](../../app/data/aircraft/guaro3d_twin_porter.json).
It chooses a 1.60 m span, 0.31944 m² projected wing area, 2.0448 kg inventory
mass, 0.19965 m **area/span** chord (not a measured mean aerodynamic chord),
13.0 m/s start speed, `CL_max=1.2`, and a default 4S 3200 mAh class pack. The
GTP-07 battery shift gives a calculated 12.8% static margin from the model's
own coefficients; the CG and margin are unmeasured. Its estimated throws are
±18° aileron, ±22° elevator, ±25° rudder and 0.14 s neutral-to-stop servo time.

| Diagnostic, with ρ = 1.225 kg/m³ and ν = 1.5 × 10⁻⁵ m²/s **assumed** | Result and limit |
| --- | --- |
| `W/S=mg/S`, `AR=b²/S` | 62.8 N/m² (6.40 kg/m²), AR ≈ 8.01; inventory/shape consequences, not observed performance. |
| `V_s≈sqrt(2W/(ρ S CL_max))` | ≈9.24 m/s from the **estimated** `CL_max`. The GTP-07 card separately predicted a 9.33 m/s power-off break. |
| `Re_c=Vc/ν` at 9.33, 13.0 and 26.8 m/s | ≈124k, 173k and 357k. This is a model-scale low-Re regime; propeller blade Re is a separate quantity. |
| [GTP-07 card](../../research/guaro3d-twin-porter/README.md#ground-balance--4-december-2026), ideal bus | 16.2 m/s liftoff after 12.8 m; 281°/s full-aileron roll at start speed; 26.8 m/s maximum level speed; 0.59 m/s landing sink with the card pilot. These are simulated predictions, not RC measurements. The 1.74 × stall-speed liftoff and rapid roll are **investigation prompts**, not proven defects. |

The current Twin Porter is physically a **single centerline electric drive**:
one shaft state, one common 0.31 m equivalent propeller map, two times the
borrowed `C_T/C_P`, 610 rpm/V, 0.072 Ω parallel-winding proxy, 1.584 A no-load
current and one shared pack. Both visible rotors follow the same RPM. The
[motor sample](https://innov8tivedesigns.com/pub/propcharts/BA2814-600-Specs.htm)
does not identify installed hardware; using its published phase resistance as
a commutated DC resistance is unverified. The [UIUC DA4052 9 × 6.75 donor](https://m-selig.ae.illinois.edu/props/volume-2/data/da4052_9x6.75_3b_1084ga_5041.txt)
was enlarged to 0.31 m without matching tests. Equal-drive equivalence is
defensible only at equal duty, RPM and axial inflow within represented donor
knots; extrapolation and the common `C_T` floor weaken it further.

The [flight session](../../app/sim/flight_session.gd) installs one vehicle in
the shared [240 Hz float64 transaction](../STACK.md#boundaries-and-data-flow).
[Aero](../../app/physics/aero.gd) blends an attached-flow oracle with six local
wing strips and tail/body laws. [Propulsion](../../app/physics/propulsion.gd)
and [wheels](../../app/physics/ground_wheels.gd) supply stage loads. Native
mirrors admitted stages; confirm the **actual** backend before a flight-feel or
performance claim. This aircraft currently supplies no `slipstream` block,
removes optional `wing_polar` and `ground_effect`, and declares
`flaps=not_simulated`. Thus it has no modeled blown wing/tail, independent
engine-out, differential thrust or individual rotor strike. The outboard hull
probes do not create separate rotor-contact events. Activating the existing
single centerline wake would put flow in the wrong place. The claim that the
outboard props cannot blow the tail is also unverified: their lateral disc
projections overlap the outer horizontal-tail span, but wake contraction,
vertical location, cant and swirl determine actual interception.

The governing diagnostics for a **future** two-drive model are:

```text
q = ½ρ|V_air|²;                 Re = |V_air|c/ν
J_i = V_axial,i/(n_i D_i)
T_i = ρ n_i² D_i⁴ C_T,i(J_i,Re_i); P_i = ρ n_i³ D_i⁵ C_P,i(J_i,Re_i)
F_prop = Σ T_i a_i
M_prop,external = Σ[(r_i-r_CG) × (T_i a_i) + M_prop-aero,i]
H_total = I_locked ω + Σ I_rotor,i Ω_i a_i
I_locked ω_dot = M_external - ω × H_total - Σ I_rotor,i Ω_dot_i a_i
N_asym ≈ (T_R-T_L)y_engine;     |N_rudder| ≈ qSb|C_nδr δ_r|
```

`n_i` is revolutions/s; `Ω_i` and aerodynamic propeller moment carry the
correct rotation signs. `I_locked` includes rotor inertia once, while the
additional relative rotor momentum uses the same signed axes. Motor torque
between shaft and carrier is internal; aerodynamic propeller torque enters
external moments once. This fixed-mass, fixed-axis schematic is coupled to each shaft's
spin equation, not a standalone update. Reuse the existing
[rotor-coupling system](../../app/physics/rotor_coupling.gd) where its admitted
domain fits. `V_axial,i` is **local air-relative** flow including body rotation. During
yaw or crosswind, one global `J` is insufficient. An illustrative risk check:
one *estimated* 16.5 N static prop at the authored ≈0.242 m arm creates
≈4.0 N·m yaw moment, while the estimated `|C_nδr|≈0.063/rad`, 25° rudder and
9.33 m/s supply ≈0.75 N·m in the simple `qSbC_nδrδ_r` expression. This omits
thrust loss with speed, sideslip, bank and propwash. It motivates an engine-out
control study; it is **not** a VMC prediction or justification to inflate rudder
authority. [FAA flight-test guidance](https://www.faa.gov/documentlibrary/media/advisory_circular/ac_23-8c.pdf#page=84)
explains why engine power, windmilling, bank, CG and rudder travel matter.

## 3. Priority and dependencies

| Rank | Step and return to the pilot | Cost, output and stop condition |
| --- | --- | --- |
| **1** | **GTP-08: freeze and diagnose** — quickest way to avoid tuning the wrong cause. | Small implementation cost. Identity-bound current envelope and three falsifiable handling hypotheses. Stop when source/backend identity is uncertain. |
| **2** | **GTP-09: calibrate existing airframe and equal-power flight** — trim, stall, roll, power and takeoff affect every flight. | Aircraft-owned source/data changes, one parameter family per candidate. Without independent measurements, publish an estimated envelope, not physical fidelity. |
| **3** | **GTP-11a: two geometric wakes from the common drive** — possible early return in power-on slow flight. | Admit only equal-power/equal-inflow regimes; qualify native/reference and the wake law. Choose this order after GTP-08 shows a material wake gap and the scoped cost is lower than GTP-10. |
| **4** | **GTP-10: two physical propulsors** — defining twin behavior, power yaw and engine-out. | Larger shared capability with native/reference, state, pack and replay costs. Stop if atomic tick/rollback or backend parity cannot be retained. |
| **5** | **GTP-11b: wakes driven by each branch** — asymmetric power and yaw realism. | Depends on GTP-10 and bounded geometry/flow evidence; retire the equal-inflow surrogate. A centerline wake is not an acceptable shortcut. |
| **6** | **GTP-12: flaps, then ground effect** — STOL/approach return if the geometry and coefficients are defensible. | Two separate candidates; defer flaps if their source hinges cannot be established. Clean-wing twin can ship experimentally. |
| **7** | **GTP-13: taildragger/contact** — runway and flare return after thrust/CG change. | Needs measured wheel/gear/clearance behavior. Resolve contact and presentation together. |
| **8** | **GTP-14: integrated qualification** — promotion gate. | Match software, physics, pilot, package and hardware evidence to the exact candidate; keep `EXPERIMENTAL` if a required gate remains open. |

GTP-09 data experiments can proceed while GTP-10 is designed. GTP-11a may
precede GTP-10 only within its explicit symmetric-flow domain. GTP-11b and
engine-out handling depend on GTP-10. Flaps and ground effect remain separate
so their effects can be attributed. Every slice must remain small, working and
reviewable.

## 4. Execution contracts

### GTP-08 — Current-source baseline and fault isolation

1. Record commit, dirty paths, exact ideal/pack data hashes, visual manifest,
   pinned Godot and actual native/reference backend. The old 101-assertion
   native fixture predates the GTP-07 CG regeneration: its recorded pack hash
   differs from today's file, and [GTP-07](../../research/guaro3d-twin-porter/README.md#ground-balance--4-december-2026)
   explicitly leaves native parity open. Do not describe those old checks as
   current-data native coverage.
2. Preserve a complete current `.orfl` with takeoff, cruise/power change,
   slow flight and landing markers; prove complete **exact replay** with its
   matching source/engine/backend. For an aircraft-only candidate comparison,
   also make an explicit-reference baseline: the candidate runner uses reference.
   For **compatible aircraft-data changes with unchanged state layout**, compare
   the same tick and conditioned command tape and require `solver_changed=false`;
   candidate replay does not retrim or reproduce pilot
   adaptation. Follow the [flight-log workflow](../FLIGHT-LOGGING.md).
3. Run valid [flight-card](../../research/flight-test/README.md) cases for
   `trim_sweep`, `stall_power_off`, `stall_power_on`, `throttle_response`,
   `power_step`, `vmax`, `roll_rate`, `rudder_step`, `modes`, `takeoff`, `landing`,
   `go_around` and `dead_stick_landing`. Verify each `--only` name in the card
   profile, compare ideal and finite-pack variants separately, and report pilot
   saturation or invalid cases. The existing card is calm-air and flaps-up.
4. At the decisive ticks collect `q`, α, β, strip lift/separation, tail flow,
   body rates, wheel normals, duty, V/I/RPM, thrust, torque, pack state, `J`,
   table interpolation/extrapolation and weather. Check whether takeoff and
   slow flight use the donor table outside its measured range or hit the
   coefficient floor. Reuse the [tool index](../tools/README.md).
5. Publish three falsifiable hypotheses with a maneuver that separates each
   from alternatives; for example late rotation due to thrust/CG versus
   elevator authority, rapid roll due to `Clda` versus inertial estimate, or
   absent power-on lift due to the missing wakes. A subjective complaint alone
   is not a coefficient target.

**Exit:** one source-bound baseline, complete replay and a metric table with
confidence/uncertainty. No physical-realism claim yet.

### GTP-09 — Calibrate mass, aerodynamics, controls and equal-power drive

1. If a specific flying RC build is available, identify it. Weigh the complete aircraft
   and components; measure pack-dependent CG, span/chords, dihedral, hinge
   limits, servo transit, motor axes, wheels and prop dimensions. Measure the
   pitch/roll/yaw inertia with a calibrated swing rig. Record instrument,
   repeats and uncertainty through the [VAL reducers](../TOOLS.md#aircraft-measurement-reducers).
   Maintain the full inventory tensor and physical identity.
2. For an identified installation, bench each motor/ESC/prop on the real pack over duty and state
   of charge: V, I, RPM, static thrust, shaft power/torque and current/thermal
   limits. Seek wind-on prop data before claiming cruise thrust. Fit
   `C_T(J)`/`C_P(J)` within tested bounds and audit energy balance, `J=0`,
   high-`J` thrust reversal, windmilling and cutoff. Keep measured winding
   behavior distinct from the present phase-resistance proxy. One shared pack
   must supply the **sum** of branch currents later.
3. For a measured build, estimate clean-wing `CL(α)`, `CD(CL)`, `Cm(α)`,
   stall onset/post-stall, adverse yaw and modes at the RC Reynolds range. Use
   observed stall, glide, trim, modes and roll as **different** constraints:
   `CL_max` controls stall; `CD0/k` influence power and glide; CG/`Cma/Cmde`
   affect trim and pitch; `Clp/Clda` affect roll. Unknown section roughness and
   laminar bubbles are material at this scale. Do not copy the PC-6 full-scale
   `CL_max`, tune every derivative at once or hide a physical defect with radio
   expo. [UIUC's measurements](https://m-selig.ae.illinois.edu/uiuc_lsat.html)
   are context unless the actual section is identified.
4. Without an identified build, use geometry, bounded published RC analogue
   data and sensitivity sweeps to define an **estimated-design envelope**.
   Compare predicted trim, stall, glide, roll and takeoff across that envelope;
   do not fit residuals against another airplane or call simulator cases
   held-out physical observations. Seek pilot comparisons as subjective evidence.
5. Change one source family in [build_aircraft.py](../../research/guaro3d-twin-porter/build_aircraft.py),
   regenerate both variants, use the real v2 loader and compare a frozen
   baseline with one candidate. Run sensitivity ranges for non-identifiable
   parameters and, only for a measured build, reserve a separate real flight
   sequence as held-out physical validation.
   Check takeoff and landing consequences and cross-fleet guards. Never patch
   generated JSON or re-record a golden to hide unexplained drift.

**Exit with a measured build:** provenance and uncertainty for every changed
parameter, bounded fit residuals, held-out physical results and pilot review
on an identified input device. **Exit without one:** documented estimated
envelope, sensitivity, independent software cards and pilot observations;
physical calibration remains open and the aircraft stays `EXPERIMENTAL`.

### GTP-10 — Genuine independent twin propulsion

Specify a versioned repeated-electric-installation capability with named left
and right hub poses, rotation signs, axes, prop maps, motor/ESC settings and
continuous shaft states. Sample local stage air at each hub, including body
angular velocity. Solve both branch demands against **one** finite battery,
then sum their stage external forces/moments and solve signed rotor momentum,
spin acceleration and carrier reaction **simultaneously**. Reserve each
rotor's intrinsic inertia once in the locked tensor and avoid adding internal
motor torque again as an external body couple. Check whether the existing
[multi-rotor system](../../app/physics/rotor_coupling.gd) can own this
partition rather than creating another solver. Keep `Simulation`'s one-vehicle atomic
tick, checkpoints, accepted events and rollback, and preserve the existing
single-installation data/recordings. Version new layout, checkpoints, hashes and
recorded commands. Implement and qualify reference and C++ native stages under
the [backend policy](../STACK.md#native-backend-policy); keep float64 and the
required numeric/parity behavior. Rendering, audio, telemetry and damage must
observe accepted per-branch state rather than an invented visual split.

Before pilot tuning, check: equal thrust at parallel mirrored hubs produces
zero **thrust-arm** yaw in a zero-rate/zero-sideslip fixture; equal-drive
results reduce to the admitted old aggregate only when axes are parallel and
local inflows match. The visual hub axes have opposite lateral cant, which the
old centerline law omits, so cant-on results need separate expectations.
Swapping left/right commands mirrors the *incremental thrust-arm yaw* at a
fixed state; whole-aircraft yaw need not mirror with co-rotating rotor momentum,
same-sign vertical torque components and swirl. Mirror the full state **and**
rotation signs before asserting a complete dynamics symmetry. Check that
current, power and thrust equal the sum of branch bench curves at the **same
solved bus voltage**, duty, RPM and inflow, counting auxiliary draw once. A
stopped/windmilling branch has correct drag; an engine cut does not directly
overwrite the other shaft state, while later shared-pack voltage response may
change its RPM. Pack cutoff,
one-branch faults, rejected ticks and restore preserve energy and state.
Check signed angular-momentum conservation in isolated spin-up/down and body
rotation cases, with no double-counting of shaft reaction or inertia.
Include numerical refinement and event-order checks from the
[numerical rules](../tools/physics.md#numerical-change-checks), then current
native/reference parity and **exact replay within the new layout and backend
identity**. The old single-shaft recording cannot be assumed compatible with
the new checkpoint; compare matched flight cards across layouts and attempt
same-command transfer only through an explicitly qualified conversion. Only then add
independent failure or differential-thrust player commands with defined
recording, arming, UI and recovery semantics. Test both engine-out sides over
airspeed, power, bank and CG, measuring yaw acceleration, rudder margin,
sideslip and climb/height loss. A real RC twin may be unable to climb on one
motor; do not invent a certified VMC or tune the rudder to force a recovery.

### GTP-11 — Two local propeller wakes

**GTP-11a, limited early candidate.** If GTP-08 shows missing powered lift or
tail response as a dominant pilot issue, split the existing aggregate
stage thrust and aerodynamic torque equally between the two authored hub
locations. Retain the common shaft and shared energy law. Generate two
geometric wakes only in the admitted equal-power, equal-axial-inflow regime;
bound sideslip/yaw/crosswind or reject wake claims there. This is an explicit
surrogate, not independent thrust, engine-out, local `J` or a new physical
propulsion state. Compare its engineering cost and measured flight-card effect
with GTP-10 before adopting it. It still requires a two-wake wing/tail law,
native/reference parity, replay identity and numerical checks. It must not
change the common-drive record's meaning silently.

**GTP-11b, full candidate after GTP-10.** Replace the equal split with each
branch's measured/predicted thrust, torque, RPM and local inflow. Qualify yaw,
crosswind and engine-out wakes only here.

For GTP-11b, drive two bounded axial/swirl wakes from branch thrust/RPM and actual hub
geometry. Model contraction, cant, distance decay and partial coverage; sample
each wing strip and tail at its own position and stage time. Combine overlapping
wakes without double-counting undisturbed flow or creating energy. Check mirror
symmetry, a defined steady **zero rotor-loading** case with no induced wake,
half/full power, engine cut, yaw, crosswind, windmilling and negative thrust;
zero net thrust alone may still have positive shaft torque and swirl,
plus continuity at disc edges. [NASA's powered-wing experiment](https://ntrs.nasa.gov/citations/19940025432)
shows that slipstream and high-lift changes alter lift **and drag**; it supplies
the mechanism, not this model's coefficients. The [UIUC slipstream study](https://m-selig.ae.illinois.edu/pubs/ChadhaPomeroySelig-2016-AIAA-Paper-2016-3132-LiftingSurfaces-in-PropSlipstreams.pdf)
is a low-Re **computational** actuator-disc example, not measured Twin Porter
wake data. Obtain independent flow or flight measurements for calibration.
Measure or bound actual tail interception;
the current no-tail-blowing statement is not a geometric proof. Compare
power-on stall, pitch after throttle steps, low-speed turn, one-engine yaw and
takeoff with the GTP-08 baseline and held-out observations.

### GTP-12 — High lift and ground effect as distinct candidates

The source has inboard aft panels, but the game conversion leaves them fixed
after clipping the moving ailerons. First establish whether their geometry
supports physical left/right flap hinges. If so, author flap geometry,
deflections, actuator state, input mapping and visual pivots together under the
[conditional flap contract](../AIRCRAFT_CONTRACT.md#controls-and-flaps).
Fit `ΔCL`, `ΔCD`, `ΔCm`, downwash/trim and stall changes at the RC Reynolds
range. Zero deflection must reproduce the clean case; asymmetric or failed
flaps need a modeled, recorded state or explicit rejection. Pilatus and
E-flite flaps are qualitative references, not angles to copy. In a separate
candidate, consider the existing opt-in [ground-effect law](../AIRCRAFT_CONTRACT.md#aerodynamics)
using bounded height/span evidence; evaluate flare, sink, rotation and induced
drag. Extend the present flaps-up/calm-air flight card with admitted flap
positions, go-around, stall and appropriate wind/pack cases. Do not attribute a
combined flap/ground-effect improvement to either law alone.

### GTP-13 — Taildragger and ground contact

After thrust and CG changes, measure main/tailwheel load share, tire radius,
rolling/side friction, tailwheel steering, gear compression and both propeller
clearances. Compare gradual versus step throttle, neutral/held-up elevator,
crosswind, aborted takeoff, touchdown and uneven terrain. Resolve thrust-line
pitch moment against the main-gear lever and observe tail lift; eliminating a
prop strike alone is not proof of plausible rotation. Use source geometry for
both contact and visual alignment. Independent prop strikes require the new
rotor lifecycle; otherwise keep the hull-only limit explicit. Check contact
energy, penetration and event order at fixed 240 Hz, then inspect moving
aircraft/gear at verified 1920 × 1080 on a target renderer.

### GTP-14 — Acceptance and promotion

| Claim | Evidence required on the same stable candidate |
| --- | --- |
| Software/numerical | Generator freshness, v2 load/reject behavior; focused aero, drive, wake, actuator and wheel checks; independent analytic/conservation/refinement checks for changed laws; fault/rollback, current native/reference parity, exact replay and required CI. |
| Controlled handling | Valid matched flight-card cases and exact `.orfl` replay **within each version's own** source/layout/backend identity. Use same-tape candidate replay only where checkpoint/layout compatibility is proven; GTP-10's new shaft layout instead needs matched cards and a separately qualified command-transfer experiment if desired. New trim/closed-loop cards cover pilot adaptation. Report actual backend, `solver_changed` when applicable, hashes and invalid cases. |
| Physical RC | Identified mass/CG/inertia, controls, motor/prop/pack and held-out speed/stall/climb/landing observations with uncertainty. Set error bands from instrument uncertainty and repeated-flight dispersion **before** comparing the candidate; do not invent a target after seeing it. If no exact build is available, describe a coherent estimated design, not validated reproduction. |
| Pilot feel | Project protocol: at least three experienced fixed-wing RC pilots, each flying both versions twice in counterbalanced ABBA/BAAB order on the same radio, rates, field, weather and display. Capture independent scores for takeoff, power change, coordination, slow flight, stall, approach and landing, plus free observations; retain recordings and disagreements. Predeclare the minimum useful change and avoid interpreting a preference as a physical coefficient. |
| Product and hardware | Actual native selection on supported targets, exported package/replay, real-device calibration and conditioning, two-rotor/hinge/audio presentation at verified resolution, and complete-session CPU/GPU/memory cost against the [roadmap gates](../../ROADMAP.md). Headless results have narrower scope. |

Keep the Twin Porter `EXPERIMENTAL` until each applicable gate is documented.
Record build/host/source identities in dated evidence linked from the owning
step. Choose the next slice from a measured discrepancy and its expected pilot
effect, not from the number of unimplemented features.
