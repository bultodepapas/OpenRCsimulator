# FWU · One physical baseline for every airplane

**Proposed plan · 16 December 2026 · FWU-00…50** · [Fleet audit and evidence](../research/fixed-wing-unification/2026-12-16-fleet-audit.md) · [Aircraft contract](../AIRCRAFT_CONTRACT.md) · [Cross-family consolidation](one-engine.md) · [Roadmap](../../ROADMAP.md)

**Give every airplane the same set of physical mechanisms, and let aircraft differ only in geometry, mass, coefficients and installed equipment.** The force laws are already shared code with no aircraft-specific branch. What differs is which optional laws each data file switches on. The [audit](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#mechanism-matrix) traces most gaps to the scope of each airplane's first delivery, not to a recorded physical reason. This plan defines the baseline, closes the gaps one aircraft and one mechanism at a time, and names the parallel formulations to merge when an adopter needs them.

**Scope of every claim.** No airplane has measured installation data or pilot acceptance. Each step below can establish software consistency: the same law, the same bindings, a predicted and explained change. Realism needs the [measurements](#measurements-that-upgrade-a-claim) and the owner's flights.

## Decisions

The owner delegated these on 16 December 2026. They are recorded in the [flight-model decisions](../decisions/flight-models.md#give-every-airplane-the-same-physical-baseline).

| # | Question | Decision |
| --- | --- | --- |
| D1 | Should a fleet baseline sit on top of the per-aircraft opt-in policy? | Yes. A baseline mechanism is present on every applicable airplane unless a recorded waiver says why not. Each adoption still qualifies on its own airplane |
| D2 | May the reference Ugly Stik change? | Yes, as an intentional change with new goldens, after the same change has flown on the finite-glow 61FX Stik. IDs, saves and the default selection stay |
| D3 | Does "Keep the P-51 on its existing calibration" (BG-03) block lateral terms? | No. It covers hub flow. FWU-30 and FWU-37 apply to the P-51 with its rudder-per-sideslip check repeated |
| D4 | What evidence do experimental aircraft need? | Software evidence, with estimates labelled. Physical claims stay behind VAL-5…8 |

**Sequencing.** The roadmap's next shared change stays ONE-0d/1e. Phase A changes no physics source and runs beside it. Data adoptions wait for a quiet tree: they regenerate shared files that other aircraft work also writes.

## Rules

1. **Four kinds of change, never mixed in one commit.** This applies the [ONE rule](one-engine.md#rules-for-every-step) and its [two kinds of acceptance](one-engine-qualification.md#physics-change-propagation).

   | Kind | What changes | Proof |
   | --- | --- | --- |
   | **S** Structure | Code moves; no output changes | Same-backend bytes for loads, state and events; native oracle bytes; goldens; card comparison at zero tolerance; per-regime tick cost on the Stik and the P-51 no worse than before |
   | **A** Admission | The loader accepts a combination it refused | Byte identity for every existing file; a known-answer fixture; refusal cases on both backends; contract, registry, schema, loader, native key lists and receipts changed together; a first adopter named |
   | **D** Data adoption | One aircraft gains one mechanism | A written prediction before the run; exact replay of the preserved baseline log; the candidate on the same command tape; card A/B; identities regenerated; tick cost. Measure each mechanism alone on a scratch copy of the aircraft file. Mechanisms qualified together may land as one byte change, because every byte change renews the native fleet rows and platform receipts |
   | **L** Law | A new or replaced equation | A decision record, a law version, an independent reference or analytic answer, refinement at 240/480/960 Hz, energy and momentum budgets, two consumers and one unaffected control |

2. **A shared fix needs the original failure, a second affected airplane and a negative control** ([review rule](one-engine.md#decision)). Cross families where the behavior is shared.
3. **Parameters stay with the aircraft.** Change them in the owning generator. A fit made for one airframe, such as the Big Gasser's 0.5 camber fraction or the P-51's body-yaw factor, does not transfer.
4. **Donor first.** Two lineages copy data forward: the Stik feeds its glow and electric variants; the Extra 300S feeds the Extra 300 EP, which feeds the Big Gasser and the Twin Porter. A change to a donor regenerates its descendants in the same packet, or records why a descendant keeps the old value. The electric Stik's aero block must stay byte-equal to the basic Stik's, so its aero changes only together with its donor.
5. **Predict, then run.** A data adoption states the expected sign and size of the change in trim, stall speed, roll rate or takeoff roll before the card is flown.
6. **Absence is a statement.** A baseline mechanism that an airplane lacks is either not applicable for a physical reason or waived with a link to a decision. It is never silently missing.
7. **Reference and native move together.** Every A, D and L step ships GDScript, C++, the oracle row and the platform receipts, or states which backend the aircraft flies until parity exists.

## The baseline

Tier 0 applies to every airplane. Tier 1 applies when the equipment or flight regime exists. Tier 2 needs aircraft-specific data and stays optional. "Carries it" means the data key is present; consumers are cited in the audit. Abbreviations are in the [audit](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#fleet-and-lineage).

| Tier | Mechanism | Carries it today | Missing |
| --- | --- | --- | --- |
| 0 | Strip wing with induced map, stall and flat-plate regime; free tail with downwash lag; fin | All | – |
| 0 | Local side force and dihedral effect equal to the attached oracle at small angles | EXG, EXE, BG, F4U, GTP, X99 | Stik family, P51, AV, TL (side force); P51, AV, TL (dihedral). FWU-03 measures all three lateral axes |
| 0 | Ground effect | Stik family, EXG, BG, P51, F4U | EXE, AV, TL, GTP; X99 refused by the loader |
| 0 | Declared rates | Nine | EXE, TL, GTP |
| 0 | Mass, CG and inertia that follow the energy store | All finite-fuel routes | STK (fixed fuel, by decision) |
| 0, propeller | Declared thrust axis | All but STK | STK |
| 0, propeller | Normal force and P-factor | EXG, BG, P51, F4U | STK, SG; SEL, EXE, TL, GTP, X99 refused |
| 0, propeller | Wake on every surface that sits in it | EXG, BG, P51, F4U (tail and fin) | STK, SG; SEL, EXE, TL refused; GTP needs two discs |
| 0, propeller | RPM that responds to load, with spin reaction | All but STK | STK (by decision) |
| 1, aerobatic | Split elevator camber | BG | EXG, EXE first; then every conventional tail by scan |
| 1, aerobatic | Tabulated polar, spanwise progression, separated force offset | EXG (all), BG (offset), AV (polar) | BG, EXE; flapped wings refused |
| 1, hover | In-plane hub force; wake on the wing | BG | EXG, EXE refused |
| 1, flaps | Flap law | P51, F4U, AV | TL, owned by AS-15 |
| 1, retracts | Gear drag; moving gear mass | Drag on all three | Moving mass on all three |
| 1, twin | One wake and one rotor per propeller | – | GTP, owned by AS-16 and GTP-10/11 |
| 1, tailless | Ground effect; lift-dependent dihedral | – | X99 |
| 2 | Tail blanketing, unsteady separation, Reynolds scaling, signed-inflow propeller, hinge loads | – | Phase E candidates and linked plans |

## Work order

Each row is one reviewable packet. Owners follow the [track registry](../TRACKS.md): physics laws belong to the main-line physics track, aircraft data to each airframe owner, native parity to NK.

### Phase A · Baseline and visibility

No physics source changes.

| Step | Work | Exit |
| --- | --- | --- |
| **FWU-00** | Fleet audit | [Record](../research/fixed-wing-unification/2026-12-16-fleet-audit.md) |
| **FWU-01** | Fly [card v5](../tools/physics.md#flight-test-battery) on all twelve configurations and both battery modes on the pinned engine. Keep one baseline flight log per aircraft with exact replay. Record conformance, identities and per-regime tick cost. FT-05 covers eight aircraft on an older engine | A dated baseline that every later comparison names. Aircraft that cannot complete a test are listed with the reason |
| **FWU-02** | Turn the [ledger script](../../research/fixed-wing-unification/fleet_ledger.py) into a check against a committed baseline-and-waiver table. Report-only at first. It is the fixed-wing slice of the law-to-installation index in [ONE-2d](one-engine-physics.md#delivery-order) | A new aircraft or a removed key shows up as a diff in review |
| **FWU-03** | A fleet test of side force, dihedral, yaw stiffness and steady roll rate, local against oracle, with today's ratios as named exceptions: [test](../../app/tests/test_lateral_regime_consistency.gd), [results](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#measured-lateral-consistency). Still to add: native oracle rows for the electric Stik, the Twin Porter and the two APC glow files | The lateral gaps are pinned numbers with owners. A repaired aircraft must drop its exception, or the test fails |

### Phase B · Structure

Kind S. Byte-identical on both backends, with tick cost as an exit.

| Step | Work | Exit |
| --- | --- | --- |
| **FWU-10** | One strip-section helper and one tail-angle helper in GDScript, replacing the copies in audit finding F10. Keep each caller's arithmetic order; a copy that cannot be shared without changing a bit stays and gets an equality test instead | Evaluator-equality tests, including the blend selector's angle against the strip law. Same bytes. Tick cost within noise |
| **FWU-11** | The same factoring in the C++ kernel | Oracle bytes and rebuilt receipts on each platform |
| **FWU-12** | One propeller-block parser for combustion and electric, with an explicit admission table in place of the electric key list. It still refuses what is unqualified | Same accept and refuse results for every existing file and every existing negative fixture |
| **FWU-13** | Always evaluate the loader's `CYb` and `Clb` identities. Warn where a body or wing-body key is absent | The four airframes in F4 produce warnings. No new airplane can reproduce the gap unnoticed |

### Phase C · Admission

Kind A. Each step lifts one exclusion the audit classed as caution and names its first adopter in Phase D.

| Step | Work | First adopter |
| --- | --- | --- |
| **FWU-20** | Electric propeller: normal force, P-factor and an authored rotation sense | SEL, then X99 (normal force aft of the CG) |
| **FWU-21** | Electric propeller: tail and fin wake on the segmented law. The wake needs only thrust, torque, axis and hub | SEL, EXE, TL |
| **FWU-22** | In-plane hub force for any rotor with shaft dynamics, including glow installations and electric | EXG |
| **FWU-23** | Wing wake with a tilted thrust axis and any tractor kind | EXG; BG may then author right thrust |
| **FWU-24** | Ground effect without a horizontal tail | X99 |
| **FWU-25** | Optional body crossflow position, default the aerodynamic reference point. The crossflow term has zero slope at zero sideslip, so no loader identity changes. The attached side-force slope stays at the reference point, where the oracle puts it | Every aircraft with a crossflow area, in one renewal |

### Phase D · Adoption

Kind D. One mechanism on one aircraft per commit, in this order of value against risk. The basic Stik follows the finite-glow 61FX witness (D2); the electric Stik's aero follows its donor (rule 4).

| Step | Work | Aircraft, in order | Notes |
| --- | --- | --- | --- |
| **FWU-30** | Emit the wing-body dihedral term so local roll due to sideslip equals the oracle | P51, AV, TL | A pure couple. The oracle does not change, so small-angle flight keeps its bytes; trajectories change wherever the blend leaves the attached regime, which includes ordinary manoeuvres at large deflection, rate or sideslip. All three generators already hold the inputs |
| **FWU-31** | Ground effect | AV, TL, GTP, EXE; X99 after FWU-24 | Loader preconditions are met on the first four. The jet would be the first airplane with a polar, flaps and ground effect together; test that combination before adopting. EXE can reuse the Big Gasser fit if it is expressed in height over span |
| **FWU-32** | Controls data: Normal rates; aileron differential where the manual gives it | EXE, TL, GTP; F4U | Input-boundary tests, since replay consumes conditioned commands |
| **FWU-33** | Split elevator camber after a tail normal-force scan per aircraft | EXG, EXE; then P51, F4U, TL, GTP, AV, finite-glow Stiks | The reversed pitch response past tail stall is generic to the older tail law |
| **FWU-34** | Thrust axis, normal force, P-factor and tail wake | SG 61FX; SEL, EXE, TL after FWU-20/21; X99 normal force only | Propulsion data sits outside the electric Stik's aero guard. SG 61FX is the witness for the basic Stik. Reuse the R06-A wash candidate. GTP waits for two discs |
| **FWU-35** | Reconcile the Extra family: polar, progression and offset on EXG against BG under the current tail law; then EXE | EXG, BG, EXE | Offset 0.25 against 0.125 was never cross-checked. BG's polar trial used the superseded tail. Note the Reynolds gap between EXE and BG |
| **FWU-36** | Engine-route cleanup: retire the sampled-shaft route if no file uses it; sample air at the hub for every combustion propeller; move the basic Stik to a load-responsive engine route | P51, F4U change slightly; then the basic Stik | The Stik route change is the largest single change to the reference airplane; do it last in this phase |
| **FWU-37** | Body side force and crossflow, so local side force equals the oracle | TL, P51, AV, finite-glow Stiks | Lands with FWU-30 on the same aircraft. The slope is the exact residual of the oracle's `CYb` minus the fin, so the oracle keeps its bytes. The yaw couple fades with sideslip and the side force does not; check yaw at large sideslip. Regenerate the Stik before the P-51 and the jet, whose generators copy Stik settings |
| **FWU-39** | Oracle moment references: build every moment derivative about the CG and transfer it once to the reference point; add the fin to the roll-rate and yaw-rate cross terms where a generator omits it. Guard: the tail-rate-moment test extended to every airplane, roll rate and sideslip | Jet (with its first landing); P51, TL; BG, EXE, GTP; Stik after its donor's reference is established | [Findings](../research/fixed-wing-unification/2026-12-16-oracle-moment-references.md). Changes the oracle, so attached flight changes. Largest: adverse yaw in a roll about four times too large on the Big Gasser and Extra 300 EP; P-51 dihedral effect 13 % weak and pitch damping 8 % low |
| **FWU-38** | Roll damping: re-derive each generator's oracle `Clp` against the strip induced map and a lifting-line reference, so steady roll agrees between the regimes | EXG, EXE, BG, GTP, P51, F4U, AV, TL; X99 separately | FWU-03 measured local damping at 0.76–0.81 of the oracle on all eight. This changes the oracle, so attached roll response changes: an explained change per aircraft. Overlaps D11h; the MoonRunner's identified value is half the strip prediction and needs the opposite repair |

### Phase E · Canonical laws, when an adopter needs them

Kind L. These are candidates, not commitments. Each starts only when a Phase D adopter is blocked on it or FWU-03 measures the gap, and each needs its own decision.

| Step | Law | Replaces | Unlocks |
| --- | --- | --- | --- |
| **FWU-40** | **Station record.** Each strip carries its position, chord, incidence, control coverage and control couple, and sees spanwise flow. The conventional wing is the case with every strip at the reference point | Global aileron effectiveness, the separate tailless switches, the middle-segment rule in the wing wake | Partial-span ailerons at large throws, gull-wing strip heights, sweep, wing drag that turns with sideslip (3–14 % of side force today), and a tail expressed as an optional row |
| **FWU-41** | **Slender-body law.** Crossflow in both planes at the side-area centre, one policy for fading with sideslip, existing aircraft migrated to authored centres | `body_cn_beta` against `body_cy_beta` with different fades | Body yaw terms for EXG, EXE, BG, AV, TL, GTP; pitch-plane body force for harrier and jet trim |
| **FWU-42** | **Flap composition.** A stall shift that works on a tabulated polar; the separated offset on a flapped wing; flaps inside the wake | Three flap exclusions | The post-stall package for P51, F4U and AV; flaps with a blown wing for TL |
| **FWU-43** | **One wake.** Smooth occupancy with swirl, sidewash and transport together; the wing increment fed through the strip law as a local velocity; one source per disc | Segmented, smooth and transported variants; the separate wing pressure law | Right thrust with wake lag and blown wing; GTP-11; a pusher geometry |
| **FWU-44** | **Signed-inflow propeller.** Negative advance, stopped and windmilling disc drag on every route, hub damping moments | Clamp to static; zero load below 1 RPM | Tail slides, descending hover, engine-off glide |
| **FWU-45** | **Tail in the wing wake.** Dynamic-pressure loss on tail pieces at high incidence and fin shielding; section moment that fades with separation | – | Spin mode and recovery, the open D10-R4 work |
| **FWU-46** | Moving gear mass; lift-dependent sweep dihedral | Fixed inventory; constant term | P51, F4U, AV; X99 |
| **FWU-47** | Unsteady separation state per strip (tier 2) | Algebraic stall | Snap entry and stall break |

### Phase F · Enforce

| Step | Work | Exit |
| --- | --- | --- |
| **FWU-50** | Make the ledger check blocking and state the baseline in the contract. Removal of superseded keys, copies and unused routes is [ONE-9d](one-engine-physics.md#delivery-order)'s work; this step supplies its fixed-wing list | Every remaining difference between two airplanes is data or a recorded waiver |

## Delivered

| Step | Aircraft or scope | Evidence |
| --- | --- | --- |
| FWU-00 | Fleet | [Audit](../research/fixed-wing-unification/2026-12-16-fleet-audit.md) |
| FWU-02 | Fleet | [Ledger check and profile](../../research/fixed-wing-unification/README.md) |
| FWU-03 | Fleet | [Lateral consistency test](../../app/tests/test_lateral_regime_consistency.gd) · [measurements](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#measured-lateral-consistency). Native oracle rows still open |
| FWU-20, FWU-21 | Loader, schemas, contract, native admission | [Electric propeller laws test](../../app/tests/test_electric_propeller_laws.gd) · [native parity record](../research/fixed-wing-unification/FWU-20-21-native-parity.md): 93,215 of 93,215 comparisons identical on the Linux library. Windows and macOS libraries need their own oracle pass |
| FWU-30, FWU-37 | Turbo Lumber | [Record](../research/fixed-wing-unification/FWU-30-37-turbo-lumber.md) |
| FWU-30, FWU-37 | P-51D | [Record](../research/fixed-wing-unification/FWU-30-37-p51.md). |
| FWU-25 | Loader, both backends | [Record](../research/fixed-wing-unification/FWU-25-crossflow-position.md): key absent is byte-identical on 12 files; native library rebuilt with all gates passing. The same batch retired the interim native refusal for electric propeller terms |
| FWU-39 | Analysis only | [Oracle moment references](../research/fixed-wing-unification/2026-12-16-oracle-moment-references.md) |
| Native renewal | P-51D, jet, Turbo Lumber | [Record](../research/fixed-wing-unification/2026-12-16-native-renewal.md): Linux library rebuilt, 19 parity gates identical, scoped fleet runs identical for all three. The jet's crosswind runway start, refused before by the start solver, now succeeds on both backends because of its new body side-force terms |
| FWU-39, FWU-25, FWU-31, FWU-32 | Turbo Lumber | [Record](../research/fixed-wing-unification/FWU-25-31-32-39-turbo-lumber.md). |
| FWU-39, FWU-25 | P-51D | [Record](../research/fixed-wing-unification/FWU-25-39-p51.md). The large-sideslip roll reversal from the first landing is gone and yaw is stiffer than the original airplane. Rudder per sideslip stays 0.550°/° |
| FWU-39, FWU-30, FWU-37, FWU-25, FWU-31 | Jet | [Record](../research/fixed-wing-unification/FWU-jet-first-landing.md). The fuselage yaw term was qualified and left out: it damps the Dutch roll better but makes spins unrecoverable, so it waits for FWU-41 |

## Per-aircraft route

| Aircraft | Adopt, in order | Waits for |
| --- | --- | --- |
| Ugly Stik (basic) | Side force, thrust axis, normal force, P-factor and tail wake, each after the SG 61FX witness, with new goldens | SG 61FX witness |
| Finite-glow Stiks | FWU-37 side force; FWU-34 wake and propeller terms; FWU-33 | – |
| Electric Stik | FWU-34 propeller terms and wake. Aero changes arrive with the basic Stik | FWU-20/21 |
| Extra 300S | FWU-33; FWU-35; hub force and wing wake | FWU-22/23; body yaw term after FWU-41 |
| Extra 300 EP | FWU-31; FWU-32; FWU-33; FWU-34; FWU-35. Regenerate the Big Gasser and the Twin Porter after each | FWU-20/21 |
| Big Gasser | FWU-35; right thrust and wake lag | FWU-23, FWU-43; signed inflow FWU-44 |
| P-51D | FWU-30 with FWU-37; FWU-33 | Flap composition FWU-42; moving gear FWU-46 |
| F4U | FWU-32 differential; FWU-33 | Body law FWU-41; gull strip heights FWU-40; FWU-46 |
| Jet | FWU-30 with FWU-37; FWU-31; a flapped stall sweep | FWU-41 body yaw; FWU-42 |
| Turbo Lumber | FWU-30 with FWU-37; FWU-31; FWU-32; FWU-34 | FWU-20/21; flaps AS-15 |
| Twin Porter | FWU-31; FWU-32 | Two discs and two rotors: AS-16, GTP-10/11, FWU-43 |
| MoonRunner | FWU-31; normal force FWU-34 | FWU-20, FWU-24; FWU-46 |

## Linked, not owned

This plan links these steps and does not redefine them.

| Subject | Owner |
| --- | --- |
| Law-to-installation index, propagation proof, retirement | [ONE-2d, ONE-8f, ONE-9d](one-engine-physics.md#delivery-order) |
| Turbo Lumber flaps; repeated propulsion installations; contact profiles | [AS-15, AS-16, AS-17](aircraft-standardization.md#implementation-sequence) |
| Twin Porter wakes and propulsors | [GTP-08…14](guaro3d-twin-porter-flight-realism.md) |
| Hinge moments, servo load and blowback | [D6-SRV](servo-dynamics.md) |
| Tire law, caster, differential braking, wheel-body energy | [Ground physics](advanced-ground-flight-physics.md) and ONE-7f |
| Stik post-stall polar | [D8b-R2](ugly-stik-pullup.md) |
| Turbine start, flame-out and corrected maps; controller current limits | [Turbine realism](turbine-realism.md) · [Electric propulsion](../ELECTRIC-PROPULSION-PLAN.md) |

## Identities to renew on each adoption

A D step changes the aircraft file's bytes. Renew, in one packet: the aircraft data hash and native hash pins, descendants in its lineage, Workshop descriptors and model manifests, card baselines, the conformance baseline, the companion solver pin where physics sources changed, and goldens only for an intentional, explained change to the Stik. Old checkpoints and flight logs keep their recorded identity and replay exactly only on their recorded solver. A loader rule on the body keys also reaches Creator packages. The audit's [regression exposure](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#regression-exposure) lists the artefacts and the tables that name aircraft explicitly.

## Risks

| Risk | Control |
| --- | --- |
| The reference Stik's feel changes without a record of what it was | Keep the pre-change goldens and a baseline flight log; witness on the hidden 61FX Stik first (D2) |
| The crossflow force sits at the reference point, ahead of the side-area centre. Measured on the P-51: directional stability 12–17 % lower from 15° to 40° of sideslip and a rolling moment that reverses above about 27° | FWU-25 comes next and adds the position; adopters author the side-area centre. The attached slope does not move |
| A borrowed calibration is copied with the mechanism | Rule 3. Each adoption cites its own derivation or labels the value estimated |
| A donor changes and its descendants silently keep old values | Rule 4 |
| Tick cost rises from shared helpers or from a wake on every airplane | Cost is an exit of S and D steps. The P-51 was last recorded above the 500 µs target |
| One evaluator is fixed and its copy is not | Phase B precedes any shared law change |
| Phase E laws are built without demand | Each starts only on a named adopter or a measured gap |
| Helper findings marked *reported* are wrong | Each step re-verifies its inputs. The audit lists the claims already corrected |

## Measurements that upgrade a claim

Software steps do not need these. Any one of them turns an estimate into evidence for the airplane measured.

| Measurement | Informs |
| --- | --- |
| Static thrust, torque and current against RPM on a stand | Propeller tables, static point, controller limits |
| Air speed behind the propeller at the tail and at the aileron hinge | Wake strength and radius; the Big Gasser roll balance flips with a 10 % narrower jet |
| Weighed components, balance point and a bifilar swing | Mass, CG and inertia in place of virtual ballast; D11e |
| Power-on and power-off stall speed and break direction | `CL_max`, wake on the wing, flap increments |
| Steady sideslip with rudder and bank recorded | Body side force and dihedral terms |
