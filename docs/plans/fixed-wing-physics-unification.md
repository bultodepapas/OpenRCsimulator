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
| 0 | Ground effect | Stik family, EXG, EXE, BG, P51, F4U, X99, AV, TL, GTP | – |
| 0 | Declared rates | All | – |
| 0 | Mass, CG and inertia that follow the energy store | All finite-fuel routes | STK (fixed fuel, by decision) |
| 0, propeller | Declared thrust axis | All but STK | STK |
| 0, propeller | Normal force and P-factor | EXG, EXE, BG, P51, F4U, X99, TL, SEL | STK, SG; GTP |
| 0, propeller | Wake on every surface that sits in it | EXG, EXE, BG, P51, F4U, TL, SEL (tail and fin) | STK, SG; GTP needs two discs. TL: wing wake and flaps open (FWU-42/43, AS-15) |
| 0, propeller | RPM that responds to load, with spin reaction | All but STK | STK (by decision) |
| 1, aerobatic | Split elevator camber | BG, EXG, F4U, TL, EXE, P51, AV, GTP, Stik family (STK, SG, SEL) | Every other conventional tail by scan |
| 1, aerobatic | Tabulated polar, spanwise progression, separated force offset | EXG (all), BG (offset), AV (polar) | BG, EXE; flapped wings refused |
| 1, hover | In-plane hub force; wake on the wing | BG | EXG, EXE refused |
| 1, flaps | Flap law | P51, F4U, AV | TL, owned by AS-15 |
| 1, retracts | Gear drag; moving gear mass | Drag on all three | Moving mass on all three |
| 1, twin | One wake and one rotor per propeller | – | GTP, owned by AS-16 and GTP-10/11 |
| 1, tailless | Ground effect; lift-dependent dihedral | X99 (ground effect) | X99 (lift-dependent dihedral, FWU-46) |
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
| **FWU-03** | A fleet test of side force, dihedral, yaw stiffness and steady roll rate, local against oracle, with today's ratios as named exceptions: [test](../../app/tests/test_lateral_regime_consistency.gd), [results](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#measured-lateral-consistency). The rate derivatives (`Clp`, `Cnr`, `Cnp`, `Clr`, `CYp`, `CYr`, `CLq`; `Cmq` stays in `test_regime_consistency`) are pinned by [`test_rate_regime_consistency`](../../app/tests/test_rate_regime_consistency.gd), 31 named exceptions ([record](../research/fixed-wing-unification/FWU-03-rate-derivatives.md)). Still to add: native oracle rows for the electric Stik, the Twin Porter and the two APC glow files | The lateral gaps are pinned numbers with owners. A repaired aircraft must drop its exception, or the test fails |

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
| **FWU-22** | In-plane hub force for any rotor with shaft dynamics, including glow installations and electric. Delivered 2026-12-17 ([record](../research/fixed-wing-unification/FWU-22-23-hover-admissions.md)); the prescribed-RPM route and the transported wake stay refused | EXG |
| **FWU-23** | Wing wake with a tilted thrust axis and any tractor kind. Delivered 2026-12-17 as a generalisation: the jet tube follows the shaft; an axial shaft keeps its bytes ([record](../research/fixed-wing-unification/FWU-22-23-hover-admissions.md)) | EXG; BG may then author right thrust |
| **FWU-24** | Ground effect without a horizontal tail | X99 |
| **FWU-25** | Optional body crossflow position, default the aerodynamic reference point. The attached side-force slope stays at the reference point, where the oracle puts it. At incidence the crossflow term has a slope, so an authored position shifts local yaw and roll due to sideslip slightly | Aircraft that also carry a body yaw couple, or whose side-area centre is ahead of the CG. An aft position alone adds only the stabilising half of the body's yaw: on the Extra 300S it made full-power knife-edge sink 5 m/s worse, so there it waits for FWU-41 |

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
| **FWU-38** | Roll damping. Step 1: a shared generator helper computes the oracle `Clp` from each wing's own lift slope and a lifting-surface ratio for its planform, with stabiliser and fin terms, and every generated airplane is regenerated. Step 2: the local induced map gets a separate antisymmetric lift slope fitted to its own converged limit, with aileron effectiveness re-derived | Step 1: EXG, EXE, BG, GTP, P51, F4U, AV, TL. Step 2: all, including the Stik. X99 separately | [Investigation](../research/fixed-wing-unification/FWU-38-roll-damping.md): the generators apply strip theory to the finite-wing lift slope, so the oracle is 34–43 % too damped on eight airplanes; the local law is 4–12 % too damped because three strips per side are coarse. Step 1 changes attached flight: full-aileron roll rate rises 30–43 %. The MoonRunner's identified value is half of theory and of three of four published sets |

### Phase E · Canonical laws, when an adopter needs them

Kind L. These are candidates, not commitments. Each starts only when a Phase D adopter is blocked on it or FWU-03 measures the gap, and each needs its own decision.

| Step | Law | Replaces | Unlocks |
| --- | --- | --- | --- |
| **FWU-40** | **Station record.** Each strip carries its position, chord, incidence, control coverage and control couple, and sees spanwise flow. The conventional wing is the case with every strip at the reference point | Global aileron effectiveness, the separate tailless switches, the middle-segment rule in the wing wake | Partial-span ailerons at large throws, gull-wing strip heights, sweep, wing drag that turns with sideslip (3–14 % of side force today), and a tail expressed as an optional row. First adopter for more than one lifting surface: the Mega Stick biplane variant, which flies today as one Prandtl-equivalent wing (gap over span 0.198, σ 0.488, estimated) |
| **FWU-41** | **Slender-body law.** [Design study](../research/fixed-wing-unification/FWU-41-slender-body-design.md): fuselage stations with local velocity, a faded Munk term with afterbody recovery, and crossflow in both planes; today's four keys migrate exactly. **Not started as code:** the study shows it does not unblock its adopters alone. The fuselage gives about a tenth of the yaw damping the Stik spiral needs; the Extra knife-edge needs a wing-body interference side force that no step owns; jet spin recovery is unproven; the MoonRunner yaw-damping gap is not a body term | `body_cn_beta` against `body_cy_beta` with different fades | Body rate damping; a physical split of body and fin yaw stiffness. It needs a wing-body side-force law beside it before EXG, EXE, BG adopt. [Second study](../research/fixed-wing-unification/FWU-41b-large-sideslip-side-force.md): measured wing-on to fuselage-alone ratios are about 1.0 for a mid wing and 1.9 to 2.9 for a high or low wing, and section drag depends on corner radius; with both added (`slender-body-v2`) no physically grounded law makes the Extra hold level knife-edge at full rudder (lift 0.75 of weight), and the Stik holds it today only through its borrowed side-force slope. The remaining gap sits in rudder throws, canopy and gear side area and the section coefficient, and no measured knife-edge trim was found for any airplane |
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

### Phase G · Native first

The C++ kernel is the product and the GDScript model is its specification and checking tool ([decision](../decisions/native-execution.md#native-acceleration-keeps-the-reference-as-its-specification); the owner confirmed this on 17 December 2026). The [native-kernel roadmap](native-kernel-roadmap.md) owns the order of kernel work, its cost evidence and its admission rule; this phase adds only what the fixed-wing campaign must do and what it found. The [implementation map](../research/native-kernel/2026-12-17-physics-implementation-map.md) is the inventory: of 26 steps in a fixed-wing tick none is C++ only and 8 are GDScript only; Godot's own physics engine takes no part in flight.

**What the evidence says about performance.** The live tick measured 0.35–0.42 ms on the Windows workstation and 0.53–0.66 ms on the M1 in November, against a 500 µs budget, and most of it is glue around the kernel, not the laws ([roadmap](native-kernel-roadmap.md#where-the-cost-is)). Packaged releases carry a verified kernel and cannot go stale; a stale library is a developer-checkout problem. So more C++ is justified by correctness and maintainability, and by measured cost only where the roadmap's rule admits it.

| Step | Work | Owner | Exit |
| --- | --- | --- | --- |
| **FWU-60** | Keep CI running for this campaign's changes. Since 16 December the source-identity preflight has stopped every run before the kernel qualification jobs, because the AI companions pin the physics sources and the Stik. Requalify the companions on the new physics and renew the behaviour pins. **Done 2026-12-17** ([record](../research/ai-companions/AFC-02-R5/source-requalification-2026-12-17/README.md)) | AFC-02 procedure | The Linux, Windows and macOS kernel jobs run on main and every gate compares identical |
| **FWU-61** | Price what this campaign added. A tail wake, propeller terms and ground effect now run on many more airplanes. Add their rows to the [cost ledger](native-kernel-roadmap.md#nk-10--cost-ledger) by its method, on the accepted host, and check them against Gate P | NK-10 | Ledger rows for an airplane with and without the new terms; no airplane newly over budget, or a named follow-up |
| **FWU-65** | New laws are written in C++ first and mirrored in GDScript for the gate, from FWU-22 onward. The mirror is a weak oracle when the same author writes both, so each law step also names an independent answer (analytic, literature or refinement) as rule L requires | This plan | Each law step names its oracle, its independent answer and its sampled states |

Proposed to their owners, not owned here:

| Finding | Proposal | Owner |
| --- | --- | --- |
| One changed data file refuses the kernel for every airplane on a developer checkout: the receipt pins 148 files all-or-nothing | Keep the pin, but record data hashes per aircraft, so a changed file refuses only the airplanes that use it and only their fleet rows rerun. Admitting data by decoder validation alone would be unsound: a never-sampled combination of laws could fly natively | NK |
| Fallback is disclosed only in the Pause menu ("Physics: compatibility. Native physics is not running: …") | Decide whether that is enough; if not, a start-of-flight notice and a test of a fallback case | UI, [decision](../decisions/native-execution.md#native-acceleration-keeps-the-reference-as-its-specification) |
| The start trim, runway start solver and loader derivation are GDScript only (about 4,700 lines). Both solver defects of this campaign were logic errors there; a byte-equal port would have copied them | Guard first: the regime-consistency tests that caught them, and a start-state residual check evaluated through the native stage. Port later, for loading time and one implementation, not for frame time | Unowned |
| Per-tick GDScript around the kernel | – | [NK-11, NK-12](native-kernel-roadmap.md) |
| Native tests skip without a library and there is no native-parity golden flight; the macOS release ships the reference backend | – | NK-P, DT-MAC |
| An RC track disables the kernel for the flight | – | NK |

## Delivered

| Step | Aircraft or scope | Evidence |
| --- | --- | --- |
| FWU-00 | Fleet | [Audit](../research/fixed-wing-unification/2026-12-16-fleet-audit.md) |
| FWU-02 | Fleet | [Ledger check and profile](../../research/fixed-wing-unification/README.md) |
| FWU-03 | Fleet | [Lateral consistency test](../../app/tests/test_lateral_regime_consistency.gd) · [measurements](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#measured-lateral-consistency). Rate half 2026-12-17: [test](../../app/tests/test_rate_regime_consistency.gd), 15 airplanes, 330 checks, [record](../research/fixed-wing-unification/FWU-03-rate-derivatives.md). Native oracle rows still open |
| FWU-20, FWU-21 | Loader, schemas, contract, native admission | [Electric propeller laws test](../../app/tests/test_electric_propeller_laws.gd) · [native parity record](../research/fixed-wing-unification/FWU-20-21-native-parity.md): 93,215 of 93,215 comparisons identical on the Linux library. Windows and macOS libraries need their own oracle pass |
| FWU-30, FWU-37 | Turbo Lumber | [Record](../research/fixed-wing-unification/FWU-30-37-turbo-lumber.md) |
| FWU-30, FWU-37 | P-51D | [Record](../research/fixed-wing-unification/FWU-30-37-p51.md). |
| FWU-25 | Loader, both backends | [Record](../research/fixed-wing-unification/FWU-25-crossflow-position.md): key absent is byte-identical on 12 files; native library rebuilt with all gates passing. The same batch retired the interim native refusal for electric propeller terms |
| FWU-39 | Analysis only | [Oracle moment references](../research/fixed-wing-unification/2026-12-16-oracle-moment-references.md) |
| FWU-38 | Analysis only | [Roll damping](../research/fixed-wing-unification/FWU-38-roll-damping.md) |
| FWU-38 | Shared tool | [`research/aero/roll_damping.py`](../../research/aero/roll_damping.py): dependency-free κ-Weissinger `Clp/CLα`, strip ratio and `f3D`; 21 tests reproduce the record's anchors to the digits given. No airplane data changed yet. |
| FWU-38 step 2 | Loader, every airplane with an induced map | [Record](../research/fixed-wing-unification/FWU-38-step2-antisymmetric-map.md): the local map's rolling response now equals the 48-strip map (wing `Clp` 10–14 % lower); symmetric loading is unchanged to rounding. Local `Clδa` falls to 0.86–0.93 until each generator re-derives `wing_aileron_effectiveness`. The three affected Stik goldens were re-recorded with the [Stik family promotion](../research/fixed-wing-unification/FWU-stik-family-promotion.md#goldens-re-recorded-2026-12-17-reference-backend); the native library needs renewal |
| FWU-41 | Analysis only | [Slender-body design](../research/fixed-wing-unification/FWU-41-slender-body-design.md) with prototypes in [`research/fixed-wing-unification/fwu41/`](../../research/fixed-wing-unification/fwu41/). The law reproduces Letko and Williams' square-body side force within 5 % at 20–32° and is 32 % high at 16°. The Stik's lateral re-reference (FWU-39) needs ΔCnr −0.022 or the flight-identified Cnβ 0.046; the fuselage supplies −0.0024. That item moves to the D10 fin and Cnβ work. |
| Native renewal | P-51D, jet, Turbo Lumber | [Record](../research/fixed-wing-unification/2026-12-16-native-renewal.md): Linux library rebuilt, 19 parity gates identical, scoped fleet runs identical for all three. The jet's crosswind runway start, refused before by the start solver, now succeeds on both backends because of its new body side-force terms |
| Native renewal 2026-12-17 | Fleet: FWU-24, the wake repairs and today's data | [Record](../research/fixed-wing-unification/2026-12-17-native-renewal.md): the Linux library was rebuilt, all 19 parity gates matched identically and the library is installed. Two oracle repairs: the stage refusal check now covers both directions of a capability flag that disagrees with the model, and `mega-stick` was added to the exact propeller ID set. New coverage checks are identical: quasi-static wake on the ground (919 states) and zero or near-zero density (352 states). 61 native tests pass. In scoped paired fleet runs, the P-51 runway refusal pins were renewed. The Big Gasser and Turbo Lumber crosswind runway starts now succeed, so their boundaries were removed. Stik refusal rows now list each weather separately, and the electric Stik's crosswind refusal was added. The glow-reverse rows were renewed: 55AX at tick 802 (mid-step) and the FS64V capture |
| FWU-39, FWU-25, FWU-31, FWU-32 | Turbo Lumber | [Record](../research/fixed-wing-unification/FWU-25-31-32-39-turbo-lumber.md). |
| FWU-39, FWU-25 | P-51D | [Record](../research/fixed-wing-unification/FWU-25-39-p51.md). The large-sideslip roll reversal from the first landing is gone and yaw is stiffer than the original airplane. Rudder per sideslip stays 0.550°/° |
| FWU-39, FWU-30, FWU-37, FWU-25, FWU-31 | Jet | [Record](../research/fixed-wing-unification/FWU-jet-first-landing.md). The fuselage yaw term was qualified and left out: it damps the Dutch roll better but makes spins unrecoverable, so it waits for FWU-41 |
| FWU-24 | Loader, contract, schema, both backends | [Record](../research/fixed-wing-unification/FWU-24-tailless-ground-effect.md): tailless ground effect with the induced pair only; key absent byte-identical on 25 files (324,025 comparisons); native oracle identical, library built but not installed |
| FWU-31, FWU-25, FWU-34 | MoonRunner X99 | [Record](../research/fixed-wing-unification/FWU-moonrunner-landing.md). Ground effect gives a nose-up trim change near the ground on this swept wing. The propeller terms tip the rudderless stall departure into a spin, a branch that 1 % of rotor inertia also flips |
| FWU-33 | Extra 300S | [Record](../research/fixed-wing-unification/FWU-extra-300s-landing.md). Fraction 0.5 from this tail's own scan removes the up-elevator reversals past the tail stall; the spin stays a spiral. Its FWU-25 crossflow position was qualified and not adopted: without a fuselage yaw couple it adds only the stabilising half of the body yaw and made full-power knife-edge sink 12.8 → 18.2 m/s, so it waits for FWU-41. The EP and its descendants keep their bytes |
| FWU-25, FWU-32, FWU-33 | F4U | [Record](../research/fixed-wing-unification/FWU-f4u-landing.md). Fraction 0.6 from this tail's scan (0.5 left six reversals) removes the installed up-elevator reversals (31 of 48 cases) and both card spins now recover; CARF 20/15 mm differential. The centroid 0.40 m aft of the CG puts Cnβ at 1.12, a named exception |
| FWU-33 | P-51D | [Record](../research/fixed-wing-unification/FWU-33-p51-jet.md). Fraction 0.6 from this tail's own scan (0.5 is the first with positive small-signal authority, +0.063 /rad, and still leaves 2 down-elevator reversals): installed reversals 19 up and 23 down of 48 states → 0 and 0. Attached flight is unchanged at zero tolerance (13 of 17 card tests identical); both spins still recover, flatter (turns in 6 s −18 / −25 %), left recovery 0.94 → 2.22 turns; the snap-roll autorotation now ends short of the finish
| FWU-33 | Jet | Same record. Fraction 0.6 (0.5: +0.028 /rad, 16 down-elevator reversals): 24 up and 40 down → 0 and 0. 10 of 17 card tests identical; the spin entries become spirals that recover faster (0.60 → 0.18 turns); a 1 s full-up pull now reaches α 58° (31° before), since the elevator no longer collapses past the tail stall. `test_avanti_keyboard` keeps its pre-existing failure |
| FWU-38 step 1 | Turbo Lumber | [Record](../research/fixed-wing-unification/FWU-38-step1-f4u-turbo-lumber.md). Wing `Clp` by the κ-Weissinger ratio plus a new stabiliser and strip-drag term (−0.721 → −0.509), aileron effectiveness 0.3054 → 0.3448; roll helix 1.29 → 1.03, exception removed; flight-card peak roll at start speed +7 to +9 %. The pack file moves with the aircraft file |
| FWU-33, FWU-34 | Turbo Lumber | [Record](../research/fixed-wing-unification/FWU-33-34-turbo-lumber.md). Normal force and P-factor from the borrowed APC Sport 11x7 blade (σ 0.0761, estimated), a swirl-free tail wake from its own planform and split camber 0.5 from its own scan (16 of 24 up-elevator reversals gone). Swirl 0.6 turns the rudder-free swing left (−15.5° against +15.3°) but fails the source-off check of `test_timber_handling` (515 rpm), so 0 is landed. Trim α 4.3°: Cnβ +8.5 %, rudder authority ×9.7 at 5 m/s, takeoff rudder 0.70 → 0.19. Crosswind runway start still succeeds. The pack file moves with the aircraft file |
| FWU-38 step 1 | F4U | [Record](../research/fixed-wing-unification/FWU-38-step1-f4u-turbo-lumber.md). Measured-chord wing term × f3D 0.694, stabiliser on its measured chords, strip drag (−0.552 → −0.394), effectiveness 0.2766 → 0.3079; roll helix 1.32 → 1.05, exception removed; peak roll at start speed +41 % (61/74 → 87/105 °/s) |
| FWU-38 step 1 | Extra 300S | [Record](../research/fixed-wing-unification/FWU-38-step1-extra-p51-jet.md). Wing `Clp` by the κ-Weissinger ratio plus a new stabiliser and strip-drag term (−0.598 → −0.419), aileron effectiveness 0.4679 → 0.5266; roll helix 1.31 → 1.03, exception removed; flight-card peak roll at start speed +40 % (306 → 430 °/s). EP, Big Gasser and Twin Porter would-be output unchanged by this landing |
| FWU-38 step 1 | P-51D | [Record](../research/fixed-wing-unification/FWU-38-step1-extra-p51-jet.md). Same terms with the 5° dihedral (−0.561 → −0.416), effectiveness 0.2779 → 0.3078; roll helix 1.25 → 1.03, roll exception removed (Cnβ kept); peak roll at start speed +13 to +17 % (140 → 160 °/s), coordinated roll +35 % |
| FWU-38 step 1 | Jet | [Record](../research/fixed-wing-unification/FWU-38-step1-extra-p51-jet.md). One taper for the wing term (−0.607 → −0.444), stabiliser on its own taper, effectiveness 0.3806 → 0.4285; roll helix 1.24 → 1.03, exception removed; peak roll at start speed +13 % (467 → 527 °/s). `test_avanti_gamepad_flight` fails its uncommanded-roll bound (4.0 → 5.3 °/s against 5.0) in a full-stick pull at 45 m/s: open |
| FWU-38 step 1, FWU-39 | Extra 300 EP | [Record](../research/fixed-wing-unification/FWU-38-39-extra-ep-gasser-porter.md). κ-Weissinger wing, measured-polygon stabiliser, strip drag and fin (`Clp` −0.580 → −0.428); fin in `Clr` (0.086 → 0.123) and `Cnp` (−0.043 → −0.010) with ARP moment arms; effectiveness 0.5357 → 0.6028; roll helix 1.24 → 1.04, exception removed. Full-stick roll flies in the local law (card peak unchanged); spiral, already divergent, doubles in 4.3 s instead of 7.7 s at start speed |
| FWU-38 step 1, FWU-39 | Big Gasser | Same record. The EP's wing and stabiliser terms by similarity, its own strip drag, fin arms and wet CG (`Clp` −0.580 → −0.428, `Clr` 0.085 → 0.123, `Cnp` −0.043 → −0.010); roll helix 1.24 → 1.04, exception removed; spins still recover; spiral doubling at start 12.4 → 6.9 s |
| FWU-38 step 1, FWU-39 | Twin Porter | Same record. Stabiliser taper 0.6 assumed (`Clp` −0.732 → −0.527, `Clr` 0.131 → 0.138, `Cnp` −0.065 → −0.052); effectiveness 0.4730 → 0.5313; roll helix 1.26 → 1.02, exception removed; card roll +4 %, spiral doubling at start 4.6 → 3.7 s |
| FWU-38 step 1 | MoonRunner | [Record](../research/fixed-wing-unification/FWU-38-step1-moonrunner.md). Oracle `Clp` −0.2124 → −0.4208 by the κ-Weissinger ratio (κ 0.9), winglet side force and strip drag, replacing the NTNU 2026 flight identification (decision of the project lead under the owner's delegation; the published flight sets scatter from −0.16 to −0.47, XFLR5 and CFD −0.40); `Clδa` kept. Roll helix 0.55 → 1.08, exception removed; card peak roll at start speed −44 % (147/160 → 83/91 °/s), roll τ 0.117 → 0.061 s; the never-recovering spiral dive became a recovering spin; the card's left snap-roll case now departs (closed-loop cliff, reported). Pack file moves with the aircraft file |
| FWU-37, FWU-25, FWU-34 | Finite-glow 61FX Stik (witness, D2) | [Record](../research/fixed-wing-unification/FWU-stik-61fx-witness.md). Body side force and crossflow, propeller terms and a swirl-free tail wake; swirl 0.6 yaws the scripted full-throttle dive off. FWU-39 was qualified and not adopted: the donor re-reference makes the spiral double in 7.9 s, against D10-R2's 20 s; it stays with the D10 lateral work and the Cnβ split. On a scratch basic Stik the set meets the D10-R2 criteria, with Dutch-roll ω·b/2V at 1.181 of a 1.2 limit; the wake alone fails it (1.229). The crosswind runway start still refuses in the start solver's idle stage |
| FWU-37, FWU-25, FWU-34, FWU-38 τ | Ugly Stik family (basic, five glow variants; electric Stik aero) | [Record](../research/fixed-wing-unification/FWU-stik-family-promotion.md). Data, identities and recorded bands landed; both blockers (wake in wind, Workshop transform) were repaired. `roll_15`, `pull_throttle` and `rudder_doublet` were re-recorded (reference backend) with per-mechanism evidence; `glide_15` is unchanged and keeps its bytes. The fixed-brake Stik chain and D8b-R2 candidates are renewed. **Open:** the fixed-brake gate now admits the step-2 map and passes its comparison (258 checks, 0 failed), but awaits one run on a tree no one edits mid-run; D11g (stored CLq becomes 2.358); the publication fixture (needs a commit); companion requalification; the one-engine `SOURCE`; native library, fleet rows and card baselines |
| FWU-34 | Electric Stik | [Record](../research/fixed-wing-unification/FWU-34-electric-stik.md). Normal force and P-factor with σ 0.0717 from APC's own 12x8E blade table (hub and section as the family), and the family's swirl-free tail wake, all from the one rule in `research/glow-engines/stik_witness.py`; the same prediction table as the glow Stik, takeoff roll −15 %, Dutch roll +16 %, spiral τ +32.6 s. The D10-R2 Dutch-roll ratio is 1.277 at B0 and 1.468 landed: the excess is the inventory's yaw inertia (0.277 against 0.466 kg·m²), not the wake (+14.9 % against +13.9 % on the basic Stik). Swirl 0.6 swings the rudder-free takeoff −24.5°. The crosswind runway start still refuses; `spatial-crosswind-v1` starts. The pack file moves with the aircraft file |
| FWU-31, FWU-32, FWU-33, FWU-34 | Extra 300 EP | [Record](../research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md). Ground effect from its own image-lattice fit (bit-equal to the Big Gasser's: same planform, scale-free lattice); Normal rates 0.205/0.278/0.419 carrying the Extra 300S manual's low-rate response through its own oracle; split camber 0.5 from its own scan (reversal cells 15 → 1); McCormick normal force and P-factor with σ 0.0868 from APC's 9x6E blade table; tail wake with swirl 0.6. Both spins now recover (the left-spin simulation fault is gone) at α 71–77°; takeoff roll −13 %, rudder-free swing −11.8°. The pack file moves with the aircraft file |
| FWU-31, FWU-33 (lineage) | Big Gasser | Same record. Regenerated from the landed EP: bytes unchanged. Its own fit, camber 0.5, rates and propeller replace every inherited leaf |
| FWU-33 | Twin Porter | [Record](../research/fixed-wing-unification/FWU-33-twin-porter.md). Fraction 0.5 from this tail's own scan (+0.204 /rad; 0.4 is −0.065; the stabiliser taper assumed for `Clp` does not enter the scan): installed reversals 12 up and 12 down of 24 states → 0 and 0 (also on a 156-state grid). Attached flight, landing, roll and modes are unchanged at zero tolerance (12 of 17 card tests identical); spins still recover, flatter (turns in 6 s −35 %), max α 32° → 44°; a 1 s full-up pull moves only +0.3° |
| FWU-31, FWU-32 | Twin Porter | Same record. Ground effect from its own high-wing, low-stabilizer fit (landing sink −29 %, touchdown pitch −0.8°); Normal rates 0.934/0.400/0.469 carrying the Turbo Lumber manual's low-rate response. NF, PF and the wake are waived until two discs exist. The pack file moves with the aircraft file |
| FWU-39, FWU-33, D11g | Ugly Stik family, round 2 (basic, five glow variants, electric Stik and pack) | [Record](../research/fixed-wing-unification/FWU-stik-round2-landing.md). Candidate GD of the [lateral oracle study](../research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md), the lead's decision under the owner's delegation: the fleet rule's `Clβ`, `Clp`, `Clr`, `CYp`, `CYr` and `wing_body_cl_beta` (in `stik_witness.py`), `CYβ`, `Cnp`, `Cnβ` kept, split camber 0.5, D11g `Cnr` −0.1376 and `CLq` 2.358, swirl 0. H1 (rule `Cnp` with a power-off `Cnβ`) is the evidence-preferred set and passes every accepted criterion, but it changes what a pilot feels in a roll (roll-entry sideslip 12.6° → 23.2°, roll rate −14 % at speed) and no Stik roll entry has been measured; it awaits the owner's flight judgement. GD moves the airplane onto the fleet rule everywhere the evidence and the accepted criteria agree, without changing the roll feel. Landed: Dutch roll 1.155, ζ 0.325, spiral stable τ 20.8 s, decay 6.2/6.0 %; hands-off bank at 30 s 16.4° → 6.9°; rudder-step bank at 2.75 s 136° → 210°; roll −2 to −3 %; stall height lost 38.5 → 33.6 m. Rate exceptions 18 → 8. `roll_15`, `pull_throttle`, `rudder_doublet` re-recorded with per-mechanism evidence; `glide_15` keeps its bytes. Fixed-brake gate 258/0. Native library and fleet rows not renewed |
| Native renewal 2 2026-12-17 | Fleet: round-8 data (Stik family round 2, electric Stik, EP lineage, Twin Porter, P-51, jet, Turbo Lumber) | [Record](../research/fixed-wing-unification/2026-12-17-native-renewal-2.md): no C++ changed; the Linux binary is byte-identical and was requalified on the new data. Two oracle assumptions that today's data broke were repaired: the electric propeller-terms oracle gained a term-free control (the stock EP and electric Stik now carry all three terms), and the component oracle's legacy-tail variant drops the free-tail-only camber keys, with a two-backend refusal case. All 20 gates identical (component 657,048), mutant 120,544 of 140,729; installed. 66 post-install tests pass. Scoped paired fleet runs: native flights on today's bytes for every changed airplane. Renewed: the P-51 runway refusal pins, and the glow-reverse rows (61FX tick 873 mid-step, 55AX tick 801 end, new FS64V capture). Every other row was confirmed unchanged |
| FWU-22, FWU-23 | Loader, contract, registry, schema, both backends | [Record](../research/fixed-wing-unification/FWU-22-23-hover-admissions.md): hub force admitted on glow installations and electric motors (no law change); the wing jet generalised to a tilted shaft and any propeller tractor (an axial shaft keeps its bytes). Old against new loader and wake: 26 files, 14,271 comparisons, 0 differences; known answers from independent scripts. All 20 gates identical with new glow, electric and wake specimens; mutant 120,544 of 140,729; installed |

## Per-aircraft route

| Aircraft | Adopt, in order | Waits for |
| --- | --- | --- |
| Ugly Stik (basic) | Done 2026-12-17: side force and crossflow, axial thrust axis, normal force, P-factor, swirl-free tail wake and the FWU-38 aileron gain ([promotion](../research/fixed-wing-unification/FWU-stik-family-promotion.md)); round 2: FWU-39 lateral rule (candidate GD: `Clβ`, `Clp`, `Clr`, `CYp`, `CYr`; `CYβ`, `Cnp`, `Cnβ` kept), FWU-33 camber 0.5 and the D11g values ([record](../research/fixed-wing-unification/FWU-stik-round2-landing.md)). Next: H1 (the rule's `Cnp` with a power-off `Cnβ`) on the owner's flight judgement of its roll entry; then the power-on fin dynamic pressure | Owner's flight judgement (H1); D10 lateral work |
| Finite-glow Stiks | Done 2026-12-17 with the basic Stik, one rule in `research/glow-engines/stik_witness.py`; round 2 (lateral rule, FWU-33, D11g) inherited ([record](../research/fixed-wing-unification/FWU-stik-round2-landing.md)). Next: H1 with the basic Stik | `Clr` stays an exception while the variants inherit one constant at the basic Stik's CL_ref |
| Electric Stik | Done 2026-12-17: side force and aileron gain with the basic Stik; FWU-34 propeller terms and swirl-free wake from APC's 12x8E blade table ([record](../research/fixed-wing-unification/FWU-34-electric-stik.md)); round 2 aero (lateral rule, FWU-33, D11g) with the basic Stik ([record](../research/fixed-wing-unification/FWU-stik-round2-landing.md)). Next: H1 with the basic Stik (its lateral `Cnβ` band then binds, 1.105 against 1.10) | Native renewal; D10 lateral work (the yaw inertia sets the Dutch-roll level) |
| Extra 300S | FWU-35; hub force and wing wake | FWU-22/23; body yaw term and crossflow position (FWU-25) with FWU-41 |
| Extra 300 EP | Done 2026-12-17: FWU-38 step 1 and FWU-39 ([record](../research/fixed-wing-unification/FWU-38-39-extra-ep-gasser-porter.md)); FWU-31, FWU-32, FWU-33 and FWU-34 ([record](../research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md)). Next: FWU-35. Regenerate the Big Gasser and the Twin Porter after each | Spiral and dihedral with the body yaw term FWU-41 |
| Big Gasser | Done 2026-12-17: FWU-38 step 1 and FWU-39 with its own fin arms; regenerated after the EP's FWU-31…34 with no byte change. Next: FWU-35; right thrust and wake lag | FWU-23, FWU-43; signed inflow FWU-44 |
| P-51D | Done: FWU-30 with FWU-37; FWU-33 ([record](../research/fixed-wing-unification/FWU-33-p51-jet.md)) | Flap composition FWU-42; moving gear FWU-46 |
| F4U | – | Body law FWU-41 (the body side force at the ARP overlaps the DATCOM yaw by 18 %); gull strip heights FWU-40; FWU-46 |
| Jet | Done: FWU-30 with FWU-37; FWU-31; FWU-33 ([record](../research/fixed-wing-unification/FWU-33-p51-jet.md)). Next: a flapped stall sweep | FWU-41 body yaw; FWU-42 |
| Turbo Lumber | Done 2026-12-17: FWU-30 with FWU-37; FWU-31; FWU-32; FWU-38 step 1; FWU-33 and FWU-34 ([record](../research/fixed-wing-unification/FWU-33-34-turbo-lumber.md)). Next: swirl 0.6 once its check is rebuilt | Wing wake and flaps inside it: FWU-42/43, AS-15 |
| Twin Porter | Done 2026-12-17: FWU-38 step 1 and FWU-39 (stabiliser taper assumed); FWU-31 and FWU-32 ([record](../research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md)); FWU-33 ([record](../research/fixed-wing-unification/FWU-33-twin-porter.md)). Next: propeller terms and wake once two discs exist | Two discs and two rotors: AS-16, GTP-10/11, FWU-43 |
| MoonRunner | Pilot review of the spin, the flare and the roll rate; elevon roll power against the new damping; FWU-38 yaw damping | FWU-46 |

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

## Found on the way

Defects and gaps the adoptions exposed. Each is fixed at its owner or listed here until it has one.

| Finding | Evidence | State |
| --- | --- | --- |
| RC-track crossing search refused slow, ordinary contacts | [F4U landing](../research/fixed-wing-unification/FWU-f4u-landing.md) | Fixed 2026-12-17 |
| The start trim ignored aileron differential: it trimmed an antisymmetric pair and flew the up throw on one side and the down throw on the other (F4U: 87 % of the needed roll, bank −4.25° and +1.6 m in 10 s) | [Red tests 2026-12-17](../research/fixed-wing-unification/FWU-red-tests-2026-12-17.md#case-2-f4u-holds-height-1636-m-start-trim-defect-with-the-new-aileron-differential) | Fixed 2026-12-17 |
| The Stik family refuses a crosswind runway start in the start solver's idle stage | [Witness record](../research/fixed-wing-unification/FWU-stik-61fx-witness.md); [idle-stage diagnosis](../research/fixed-wing-unification/FWU-runway-idle-stage.md): with elastic-only anchors a main wheel's fore-aft hold binds, and the 0.1° cap bounds spring compliance | Caps fixed 2026-12-17 (capacity-cap retry; 12 starts admitted, all parked; successful starts bit-identical). `crosswind` still refused on the fore-aft hold; friction-sharing design with the [ground plan](advanced-ground-flight-physics.md) owner |
| On the runway in wind, the start solver gave a tail wake a different wing downwash than the session (no ground effect in the wake's source). The P-51, F4U and Big Gasser starts were affected too | [Wake-in-wind repair](../research/fixed-wing-unification/FWU-wake-in-wind-repair.md) | Fixed 2026-12-17 in `dynamics.gd` and the native stage source; calm air byte-identical |
| Gas-shaft airplanes (P-51, F4U, Big Gasser) solve idle RPM at zero inflow, so a headwind leaves a shaft acceleration and an angular residual of 1.2e-3 to 2.4e-2 rad/s² at the runway start | Same record | Open: RPM as a start-solver unknown |
| Propeller normal force removed an airplane's Workshop scale, weight and power recipes | [Transform record](../research/fixed-wing-unification/FWU-workshop-normal-force-transform.md): the tables are nondimensional like the thrust table, so the existing diameter transform carries them | Fixed 2026-12-17 |
| A Workshop-compiled Stik at 10–35 % gets no runway start in calm air once it has a tail wake (`idle support pose unresolved`): the idle stage needs a heading shift of 0.1007° against a 0.1° limit, and 0.0986° without the wake | [Wake-in-wind repair](../research/fixed-wing-unification/FWU-wake-in-wind-repair.md); [idle-stage diagnosis](../research/fixed-wing-unification/FWU-runway-idle-stage.md) | 1.5–5× now start through the capacity-cap retry. 10–35 % stay refused: the 10 % start, admitted before the wake, creeps 72 mm in 10 s, so the absolute tolerance was kept |
| `test_workshop_store` pins a historical MoonRunner snapshot that it rebuilds from the current file; false since 2026-10-29 | Same record | Open: needs a stored fixture of the original bytes |
| The Extra 300 EP's left card spin ends in a simulation fault (`RK joint stage evaluation is nonfinite`), before and after this work | [EP, Gasser, Porter record](../research/fixed-wing-unification/FWU-38-39-extra-ep-gasser-porter.md) | Not reproduced since FWU-33 (2026-12-17): with split camber the left spin reaches α 77° and recovers; ground effect, rates and the propeller terms alone leave it in place ([record](../research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md)). The fault's cause was not isolated |
| The local law's `Clr` and `Cnp` differ from the oracle and no test compares them (EP `Cnp` −0.026 against −0.011; Twin Porter −0.108 against −0.052) | Same record | Measured and pinned 2026-12-17 ([FWU-03 rate record](../research/fixed-wing-unification/FWU-03-rate-derivatives.md): the strips' wing gives 0.71–0.99 of CL/4 `Clr` and 1.0–1.6 of −CL/8 `Cnp`; Stik `Cnp` has the opposite sign); repair open. Stik round 2 ([record](../research/fixed-wing-unification/FWU-stik-round2-landing.md)) put the family's `Clr`, `CYp`, `CYr` on the fleet rule (rate exceptions 18 → 8); its `Cnp` keeps the donor value until H1 |
| The Twin Porter freezes its lift-dependent cross terms at 14 m/s, not its 13 m/s start speed; its spiral doubles in 3.7 s | Same record | Open: its own track |
| The MoonRunner's P-factor uses the loader's single rotation sense; a pusher probably turns the other way. Its strip yaw damping is −0.016 against −0.107 identified | [MoonRunner landing](../research/fixed-wing-unification/FWU-moonrunner-landing.md) | Open: authored rotation sense; yaw damping has no owner |
| Propeller swirl is zero on the Stik family and the Turbo Lumber, 0.6 on the Extra 300S and P-51D. With 0.6 the rudder-free takeoff swing has the physically right sense (Stik −20° in 3 s, electric Stik −24.5°, Turbo Lumber −15.5°), but two scripted checks that fly hands-off under power then miss their set-up: the glow dive-support dive ends at −59° instead of −70°, and the Lumber's source-off check sees a windmilling 515 rpm | [Witness](../research/fixed-wing-unification/FWU-stik-61fx-witness.md), [Turbo Lumber](../research/fixed-wing-unification/FWU-33-34-turbo-lumber.md), [electric Stik](../research/fixed-wing-unification/FWU-34-electric-stik.md) | Open: make those two scripts hold heading or stop the propeller properly, then adopt swirl fleet-wide. The Stik round 2 byte change ([record](../research/fixed-wing-unification/FWU-stik-round2-landing.md)) kept 0 by decision; the study's ME and H1E arms repeat the left swing (−8.2° and −26.1°) |
| The electric Stik's yaw inertia is 0.277 kg·m², 59 % of the glow Stik's, which puts its Dutch-roll frequency ratio at 1.28 before any wake (1.47 with it) | [Electric Stik](../research/fixed-wing-unification/FWU-34-electric-stik.md) | Open: check the aligned-box inventory estimate |
| Lift due to pitch rate differs by up to a factor of two between the laws on five airplanes. The tails agree; the whole gap is the wing. The strip law is kinematically exact but omits the thin-airfoil rate (effective camber) term; four generators add half of it with the wrong reference. Flight effect is small: about 0.03 g in a 2 g pull, modes within 2 % | [CLq study](../research/fixed-wing-unification/FWU-03-clq-study.md) | Open, low priority. Decision 2026-12-17: do not move the oracles onto the strips' value, which would store the omission as data. The repair is the rate term in the strip law, C++ first, with corrected generator formulas; the five exceptions stay named until then |
| No airplane's knife-edge is anchored to a measurement. The reduced model puts side force at full rudder at 0.6 to 0.9 of weight for the Extra, the Stik with a geometric side-force slope and the P-51; the Stik sustains knife-edge only through a borrowed slope. `test_body_side_force.gd` asserts a knife-edge threshold a physical Stik may fail | [Side-force study](../research/fixed-wing-unification/FWU-41b-large-sideslip-side-force.md) | Open: needs a pilot's observation (throttle and fuselage angle that hold knife-edge on a real Stik or Extra) or a measured rudder throw before the body law is implemented |
| The 48-strip reference solve adds about 36 ms to each aircraft load | [Step 2 record](../research/fixed-wing-unification/FWU-38-step2-antisymmetric-map.md) | Open: measure against the Home loading budget |
| At zero air density the tail wake's swirl and Ribner jet term were 0/0, so every airplane with a wake got NaN loads and the zero-density runway start (`test_ground_start_integrity`) refused once the Stik gained its wake | [Red tests 2026-12-17](../research/fixed-wing-unification/FWU-red-tests-2026-12-17.md#case-3-zero-density-a-00-in-the-tail-wake-fixed) | Fixed 2026-12-17 in `slipstream.gd` and `nk_wake.hpp`; positive density byte-identical. 61FX/Extra (glow propeller) and P-51 (retract drag) still refuse ρ = 0 by contract |
| `test_spatial_wind_start` pinned pre-FWU no-callback start hashes; the Stik promotion data and FWU-38 step 2 moved them | [Red tests 2026-12-17](../research/fixed-wing-unification/FWU-red-tests-2026-12-17.md#case-4-test_spatial_wind_start-pins-intended-changes-re-pinned) | Re-pinned 2026-12-17; no-callback and callback paths byte-identical |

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
