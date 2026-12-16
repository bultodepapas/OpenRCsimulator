# FWU · One physical baseline for every airplane

**Proposed plan · 16 December 2026 · FWU-00…50** · [Fleet audit and evidence](../research/fixed-wing-unification/2026-12-16-fleet-audit.md) · [Aircraft contract](../AIRCRAFT_CONTRACT.md) · [Cross-family consolidation](one-engine.md) · [Roadmap](../../ROADMAP.md)

**Give every airplane the same set of physical mechanisms, and let aircraft differ only in geometry, mass, coefficients and installed equipment.** The force laws are already shared code with no aircraft-specific branch. What differs is which optional laws each data file switches on, and the [audit](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#mechanism-matrix) shows that pattern follows delivery order. This plan defines the baseline, closes the gaps one aircraft and one mechanism at a time, and then merges the parallel formulations that grew up beside each other.

**Scope of every claim.** No airplane has measured installation data or pilot acceptance. Each step below can establish software consistency: the same law, the same bindings, a predicted and explained change. Realism needs the [measurements](#measurements-that-upgrade-a-claim) and the owner's flights.

## Decide first

These choices belong to the owner. Phase A does not depend on them.

| # | Decision | Recommendation |
| --- | --- | --- |
| D1 | **Policy.** [Current decisions](../decisions/flight-models.md#extend-aerodynamic-regimes-without-hiding-missing-physics) admit each new law as a per-aircraft opt-in with its own qualification. A fleet baseline adds a rule: a baseline mechanism is present on every applicable airplane unless a recorded waiver says why not | Adopt the baseline with waivers. Keep per-aircraft qualification for each adoption. Record it in the flight-model decisions |
| D2 | **Reference Ugly Stik.** The [two-variants plan](ugly-stik-two-variants.md) freezes the basic Stik's bytes, prescribed RPM, start and goldens. It is also the airplane with the largest propeller-wake and side-force gaps, and the owner's handling flight (Gate 2) is still open | Keep the basic Stik unchanged until the Gate 2 flight is recorded. Adopt each candidate on the hidden finite-glow 61FX Stik first. Promote to the basic Stik as one intentional change with new goldens after the owner has flown both |
| D3 | **P-51 calibration.** BG-03 keeps the P-51 on its existing hub-flow law | Read that as scoped to hub flow. Allow FWU-30 on the P-51 and repeat its rudder-per-sideslip check |
| D4 | **Evidence standard for experimental aircraft.** Eleven of twelve configurations are experimental and built on estimates | Accept software-only adoption for them, labelled as estimates. Keep physical claims behind VAL-5…8 |
| D5 | **Priority.** The roadmap's next shared change is ONE-0d/1e | Run Phase A now; it changes no physics source. Start Phase B when the Big Gasser elevator work has settled in `aero.gd` |

## Rules

1. **Four kinds of change, never mixed in one commit.** This applies the [ONE rule](one-engine.md#rules-for-every-step) and its [two kinds of acceptance](one-engine-qualification.md#physics-change-propagation).

   | Kind | What changes | Proof |
   | --- | --- | --- |
   | **S** Structure | Code moves; no output changes | Same-backend bytes for loads, state and events; native oracle bytes; goldens; card comparison at zero tolerance |
   | **A** Admission | The loader accepts a combination it refused | Byte identity for every existing file; a known-answer fixture; refusal cases; contract, registry, schema, loader and native guard changed together; a first adopter named |
   | **D** Data adoption | One aircraft gains one mechanism | A written prediction before the run; exact replay of the preserved baseline log; the candidate on the same command tape; card A/B; identities regenerated; tick cost |
   | **L** Law | A new or replaced equation | A decision record, a law version, an independent reference or analytic answer, refinement at 240/480/960 Hz, energy and momentum budgets, two consumers and one unaffected control |

2. **A shared fix needs the original failure, a second affected airplane and a negative control** ([review rule](one-engine.md#decision)). Cross families where the behavior is shared.
3. **Parameters stay with the aircraft.** Change them in the owning generator. A fit made for one airframe, such as the Big Gasser's 0.5 camber fraction or the P-51's body-yaw factor, does not transfer.
4. **Predict, then run.** A data adoption states the expected sign and size of the change in trim, stall speed, roll rate or takeoff roll before the card is flown.
5. **Absence is a statement.** A baseline mechanism that an airplane lacks is either not applicable for a physical reason or waived with a link to a decision. It is never silently missing.
6. **Reference and native move together.** Every A, D and L step ships GDScript, C++, the oracle row and the platform receipts, or states which backend the aircraft flies until parity exists.

## The baseline

Tier 0 applies to every airplane. Tier 1 applies when the equipment or flight regime exists. Tier 2 needs aircraft-specific data and stays optional. The last column is the work this plan owes; abbreviations are in the [audit](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#fleet-and-lineage).

| Tier | Mechanism | Has it today | Missing |
| --- | --- | --- | --- |
| 0 | Strip wing with induced map, stall and flat-plate regime; free tail with downwash lag; fin | All | – |
| 0 | Local law equal to the attached oracle at small angles in all six axes | EXG, EXE, BG, F4U, GTP, X99 | Stik family, P51, AV, TL (side force); P51, AV, TL (dihedral) |
| 0 | Body side force and crossflow | Same six | Stik family, P51, AV, TL |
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
| 2 | Tail blanketing, unsteady separation, Reynolds scaling, signed-inflow propeller, hinge loads | – | Phase E and linked plans |

## Work order

Each row is one reviewable packet. Owners follow the [track registry](../TRACKS.md): physics laws belong to the main-line physics track, aircraft data to each airframe owner, native parity to NK.

### Phase A · Baseline and visibility

No physics source changes.

| Step | Work | Exit |
| --- | --- | --- |
| **FWU-00** | Fleet audit | Done: [record](../research/fixed-wing-unification/2026-12-16-fleet-audit.md) |
| **FWU-01** | Fly [card v5](../tools/physics.md#flight-test-battery) on all twelve configurations and both battery modes on the pinned engine. Keep one baseline flight log per aircraft with exact replay. Record conformance, identities and per-regime tick cost. FT-05 covers eight aircraft on an older engine | A dated baseline that every later comparison names. Aircraft that cannot complete a test are listed with the reason |
| **FWU-02** | Turn the [ledger script](../../research/fixed-wing-unification/fleet_ledger.py) into a check against a committed baseline-and-waiver table. Report-only at first. It is the fixed-wing slice of the law-to-installation index in [ONE-2d](one-engine-physics.md#delivery-order) | A new aircraft or a removed key shows up as a diff in review |
| **FWU-03** | Extend the regime-consistency test to side force, dihedral and yaw stiffness, and to steady roll rate, local against oracle. Record today's ratios as named exceptions. Add native oracle rows for the electric Stik, the Twin Porter and the two APC glow files | The lateral gaps in audit finding F4 are pinned numbers with owners. Missing parity rows exist |

### Phase B · Structure

Kind S. Byte-identical on both backends.

| Step | Work | Exit |
| --- | --- | --- |
| **FWU-10** | One strip-section helper and one tail-angle helper in GDScript. Today the strip lift formula has four copies and the free-tail angle six | Evaluator-equality tests, including the blend selector's angle against the strip law. Same bytes |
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

### Phase D · Adoption

Kind D. One mechanism on one aircraft per commit, in this order of value against risk. The basic Stik follows decision D2.

| Step | Work | Aircraft, in order | Notes |
| --- | --- | --- | --- |
| **FWU-30** | Emit the wing-body dihedral and body side-force terms so the local law equals the oracle | P51, AV, TL; then the Stik family | The oracle does not change, so small-angle flight keeps its bytes. Trajectories change wherever the blend leaves the attached regime, which includes ordinary manoeuvres at large deflection, rate or sideslip. Three generators already compute the missing parts. Recheck the P-51 rudder-per-sideslip calibration |
| **FWU-31** | Ground effect | AV, TL, GTP, EXE; X99 after FWU-24 | Preconditions are already met on the first four. EXE can reuse the Big Gasser fit if it is expressed in height over span |
| **FWU-32** | Controls data: Normal rates; aileron differential where the manual gives it | EXE, TL, GTP; F4U | Input-boundary tests, since replay consumes conditioned commands |
| **FWU-33** | Split elevator camber after a tail normal-force scan per aircraft | EXG, EXE; then P51, F4U, TL, GTP, AV, Stik family | The reversed pitch response past tail stall is generic to the older tail law |
| **FWU-34** | Thrust axis, normal force, P-factor and tail wake | SG 61FX; SEL, EXE, TL after FWU-20/21; X99 normal force only | SG 61FX is the witness for the basic Stik. Reuse the R06-A wash candidate. GTP waits for two discs |
| **FWU-35** | Reconcile the Extra family: polar, progression and offset on EXG against BG under the current tail law; then EXE | EXG, BG, EXE | Offset 0.25 against 0.125 was never cross-checked. BG's polar trial used the superseded tail. Note the Reynolds gap between EXE and BG |
| **FWU-36** | Engine-route cleanup: retire the unused sampled-shaft route; sample air at the hub for every combustion propeller | P51, F4U change slightly | The basic Stik's prescribed RPM stays under D2 |

### Phase E · Canonical laws

Kind L. Each replaces parallel formulations with one law and needs its own decision. Order follows what Phase D adopters need.

| Step | Law | Replaces | Unlocks |
| --- | --- | --- | --- |
| **FWU-40** | **Station record.** Each strip carries its position, chord, incidence, control coverage and control couple. The conventional wing is the case with every strip at the reference point | Global aileron effectiveness, the separate tailless switches, the middle-segment rule in the wing wake | Correct roll rates for partial-span ailerons, gull-wing strip heights, sweep, and a tail expressed as an optional row |
| **FWU-41** | **Slender-body law.** Side force and crossflow at an authored body centre in both planes, plus a residual yaw couple. The loader identity becomes fin plus couple plus force times arm | `body_cn_beta` against `body_cy_beta` at the reference point | Body yaw terms for EXG, EXE, BG, AV, TL, GTP without doing the work twice; pitch-plane body force for harrier and jet trim |
| **FWU-42** | **Flap composition.** A stall shift that works on a tabulated polar; the separated offset on a flapped wing; flaps inside the wake | Three flap exclusions | The post-stall package for P51, F4U and AV; flaps with a blown wing for TL |
| **FWU-43** | **One wake.** Smooth occupancy with swirl, sidewash and transport together; the wing increment fed through the strip law as a local velocity; one source per disc | Segmented, smooth and transported variants; the separate wing pressure law | Right thrust with wake lag and blown wing; GTP-11; a pusher geometry |
| **FWU-44** | **Signed-inflow propeller.** Negative advance, stopped and windmilling disc drag on every route, hub damping moments | Clamp to static; zero load below 1 RPM | Tail slides, descending hover, engine-off glide |
| **FWU-45** | **Tail in the wing wake.** Dynamic-pressure loss on tail pieces at high incidence and fin shielding; section moment that fades with separation | – | Spin mode and recovery, the open D10-R4 work |
| **FWU-46** | Moving gear mass; lift-dependent sweep dihedral | Fixed inventory; constant term | P51, F4U, AV; X99 |
| **FWU-47** | Unsteady separation state per strip (tier 2) | Algebraic stall | Snap entry and stall break |

### Phase F · Enforce and retire

| Step | Work | Exit |
| --- | --- | --- |
| **FWU-50** | Make the ledger check blocking. State the baseline in the contract. Remove superseded keys, copies and the legacy routes that no file uses, under [ONE-9d](one-engine-physics.md#delivery-order) | One reference owner and at most one native implementation per law. Every remaining difference between two airplanes is data or a recorded waiver |

## Per-aircraft route

| Aircraft | Adopt, in order | Waits for |
| --- | --- | --- |
| Ugly Stik (basic) | Nothing until D2. Then side force, thrust axis, normal force, P-factor, tail wake as one promoted change | Gate 2 flight; SG 61FX witness |
| Finite-glow Stiks | FWU-30 side force; FWU-34 wake and propeller terms; FWU-33 | – |
| Electric Stik | Regenerated from the Stik donor after each Stik change; FWU-34 | FWU-20/21; the donor lineage guard |
| Extra 300S | FWU-33; FWU-35; hub force and wing wake | FWU-22/23; body yaw term after FWU-41 |
| Extra 300 EP | FWU-31; FWU-32; FWU-33; FWU-34; FWU-35 | FWU-20/21 |
| Big Gasser | FWU-35; right thrust and wake lag | FWU-23, FWU-43; signed inflow FWU-44 |
| P-51D | FWU-30; FWU-33 | Flap composition FWU-42; moving gear FWU-46 |
| F4U | FWU-32 differential; FWU-33 | Body law FWU-41; gull strip heights FWU-40; FWU-46 |
| Jet | FWU-30; FWU-31; flapped stall sweep | FWU-41 body yaw; FWU-42 |
| Turbo Lumber | FWU-30; FWU-31; FWU-32; FWU-34 | FWU-20/21; flaps AS-15 |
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

A D step changes the aircraft file's bytes. Renew, in one packet: the aircraft data hash and native hash pins, dependent generated files in its lineage, Workshop descriptors and model manifests, card baselines, the conformance baseline, the companion solver pin where physics sources changed, and goldens only for an intentional, explained change to the Stik. Editing the shared wheel-profile file changes every aircraft that uses it. The audit's [regression exposure](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#regression-exposure) lists the artefacts and the tables that name aircraft explicitly.

## Risks

| Risk | Control |
| --- | --- |
| The reference Stik's feel changes before the owner has recorded it | Decision D2: witness on the hidden 61FX Stik, promote once |
| Body yaw terms are authored now and re-derived after FWU-41 | FWU-30 adds only terms that leave the oracle unchanged. Terms that change `Cnb` wait for FWU-41 |
| A borrowed calibration is copied with the mechanism | Rule 3. Each adoption cites its own derivation or labels the value estimated |
| Tick cost rises as every airplane gains a wake | Cost is an exit criterion of each D step. The P-51 was last recorded above the 500 µs target |
| One evaluator is fixed and its copy is not | Phase B precedes any shared law change |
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
