# FWU · One physical baseline for every airplane

**Fixed-wing physics unification · In progress · Reviewed 22 December 2026**

[Track owners](../TRACKS.md#simulation-measurement-and-input) · [Aircraft contract](../AIRCRAFT_CONTRACT.md) · [Fleet ledger](../../research/fixed-wing-unification/README.md) · [Adoptions by aircraft](#per-aircraft-route) · [Roadmap](../../ROADMAP.md#aircraft-and-vehicle-priorities)

Apply the same physical mechanisms wherever the equipment and flight regime call for them. Keep geometry, mass, coefficients and calibration with each installation. FWU coordinates adoption across airplanes. [ONE](one-engine.md#decision) owns consolidation across vehicle families. The Ugly Stik remains the reference flight.

**Current position.** The original [16 December audit](../research/fixed-wing-unification/2026-12-16-fleet-audit.md) predates the Stik promotion and the Mega Stick family. The [current fleet profile](#the-baseline) accounts for every absent tier-0 key. The two aerodynamic models still disagree in [named cases](#regime-checks). Physical calibration, owner acceptance and [Gate P](../../ROADMAP.md#execution-order-and-release-gates) each need separate evidence.

**Next work within FWU**

1. Complete the [FWU-01 baseline](#phase-a--baseline-and-visibility) by measuring production cost per aircraft and regime under [FWU-61](#phase-g--native-first). Use the [v5 exceptions](../research/fixed-wing-unification/FWU-01-card-v5-exceptions.csv) when selecting follow-up checks.
2. Use the [structure checks](#phase-b--structure) to protect unchanged behavior. Retain the [FWU-36 compatibility routes](../research/fixed-wing-unification/FWU-36-installed-checks.md#shaft-routes). Keep the proposed Stik roll-entry change behind owner review.
3. Require a documented shortfall and an independent answer before starting a [new law](#phase-e--canonical-laws-when-an-adopter-needs-them). Keep the [FWU-50 gate](#phase-f--enforce) clean as each installation changes.

## The baseline

The [aircraft contract](../AIRCRAFT_CONTRACT.md#fixed-wing-fleet-baseline) defines the baseline. Recheck the [ledger profile](../../research/fixed-wing-unification/fleet_profile.json) with the [ledger commands](../../research/fixed-wing-unification/README.md). Follow a declared mechanism through the [loader](../../app/physics/aircraft_data.gd), [force laws](../../app/physics/aero.gd) and installed backend to establish its effect.

| Population | Scope |
| --- | --- |
| [Catalog](../../app/app_state/aircraft_catalog.gd) | 22 airplane IDs, including three hidden glow Stiks and six Mega Sticks. Six electric IDs also have [pack files](../../app/data/aircraft/battery/). |
| Ledger | 36 installations on 30 December 2026. The 28 catalog inputs above, two APC 13×6 glow alternatives, two gliders and four synthetic electric Stiks, including a [Creator donor](../../app/workshop/creator/packages.gd). `fleet_ledger.py --check` prints the current count. It does not read `app/data/floatplanes/`. |
| Tier-0 exceptions | Zero open gaps. Of 52 waivers, 36 cover synthetic inputs, eight cover the two gliders, six cover the two Twin Porter configurations with one equivalent drive, and two cover the basic Stik under FWU-36. Both MoonRunner configurations have a physically inapplicable wake. |

The table describes catalog base files. The ledger checks authored inputs, including shaft and fuel route indicators. It does not execute the flight laws.

| Tier | Mechanism | Current coverage and limits |
| --- | --- | --- |
| 0 | Wing strips, induced flow, stall, fin, ground effect and Normal rates | All 22. The 21 conventional aircraft use a free tail with downwash lag. The tailless MoonRunner uses swept strips and the induced part of ground effect. |
| 0 | Small-angle side force and dihedral | All carry `body_cy_beta`, `body_crossflow_area` and `wing_body_cl_beta`. Compare actual loads below. |
| 0 | Mass, CG and inertia follow fuel use. Propeller speed responds to load with spin reaction | Check the installed propulsion route separately. The basic Stik retains fixed fuel mass and prescribed RPM with lag under the [FWU-36 waiver](../research/fixed-wing-unification/FWU-36-installed-checks.md#stik-trial). |
| 0 | Propeller axis, normal force, P-factor and wake on surfaces in the stream | All 20 propeller aircraft declare an axis, 19 carry both force and moment terms and 18 carry slipstream data. The two exceptions to wake coverage are explained above. Wing exposure needs its own check. |
| 1 | Elevator camber and separated flow | All conventional tails have split camber. Extra 300S and Big Gasser have a tabulated polar, spanwise progression and separated force offset. Extra 300 EP and Impulso XL have the offset and the Vantage Jet has a polar. See FWU-35/42. |
| 1 | Hover and twin propulsion | Big Gasser, Extra 300S and Impulso XL carry both hub force and wing wake. Extra 300 EP remains a candidate. Twin Porter needs one rotor and wake per disc. |
| 1 | Flaps, retracts and sweep | P-51, F4U, Vantage Jet and A-10 have flap laws and gear drag. Moving gear mass and MoonRunner lift-dependent dihedral remain open. Turbo Lumber needs AS-15 for flaps. |
| 2 | Tail blanketing, unsteady separation, Reynolds scaling, signed inflow and hinge loads | See Phase E and the [specialist plans](#related-work-and-owners). |

### Regime checks

Here *oracle* means the attached-flow equations in `Aero._global_loads`. The local model resolves wing strips, tail and body forces in `Aero._local_loads`. Compare them separately about the CG at start-speed level trim. Agreement at that point leaves the stall blend, powered wake and real-aircraft response unqualified.

| Source of truth | What the check covers | Named exceptions at this revision |
| --- | --- | --- |
| [Lateral test](../../app/tests/test_lateral_regime_consistency.gd) · [original measurements](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#measured-lateral-consistency) | Sideslip derivatives and steady roll helix | Five pairs. Side force (`CYb`) on MoonRunner and the Mega Stick glider and biplane. Yaw stiffness (`Cnb`) on P-51 and F4U. |
| [Rate test](../../app/tests/test_rate_regime_consistency.gd) · [method and initial results](../research/fixed-wing-unification/FWU-03-rate-derivatives.md) | Central differences in normalized roll, pitch and yaw rates, with a half-step comparison. [Pitch damping](../../app/tests/test_regime_consistency.gd) checks `Cmq` separately. | 25 aircraft/derivative pairs. 13 for `Cnp`, four for `Clr`, five for `CLq` and one each for `Cnr`, `CYp` and `CYr` on MoonRunner. None for `Clp`. |

These are counts in the test sources. Both tests iterate catalog base data. Remove an exception when the result returns inside the normal band. A regression allowance does not justify a physical discrepancy.

## Decisions

The owner delegated these on 16 December 2026. They are recorded in the [flight-model decisions](../decisions/flight-models.md#give-every-airplane-the-same-physical-baseline).

| # | Question | Decision |
| --- | --- | --- |
| D1 | Should a fleet baseline sit on top of the per-aircraft opt-in policy? | Yes. A baseline mechanism is present on every applicable airplane unless a recorded waiver says why not. Each adoption still qualifies on its own airplane |
| D2 | May the reference Ugly Stik change? | Yes, as an intentional change with new goldens, after the same change has flown on the finite-glow 61FX Stik. IDs, saves and the default selection stay |
| D3 | Does "Keep the P-51 on its existing calibration" (BG-03) block lateral terms? | No. It covers hub flow. FWU-30 and FWU-37 apply to the P-51 with its rudder-per-sideslip check repeated |
| D4 | What evidence do experimental aircraft need? | Software evidence, with estimates labelled. Physical claims stay behind VAL-5…8 |

The [roadmap](../../ROADMAP.md) sets shared priorities. Coordinate generator runs on a stable tree because several aircraft renew the same files.

## Rules

Keep the four change kinds in separate commits. Apply the [ONE review rule](one-engine.md#rules-for-every-step), [propagation checks](one-engine-qualification.md#physics-change-propagation) and [numerical checks](../tools/physics.md#numerical-change-checks).

| Kind | Change | Evidence required |
| --- | --- | --- |
| **S** Structure | Move code without changing behavior | Same-backend bytes for loads, state and events, native oracle parity, goldens, zero-tolerance card comparison and no per-regime tick-cost regression on Stik and P-51. |
| **A** Admission | Accept a previously refused combination | Preserve existing aircraft bytes and results. Include a known answer, refusal cases on both backends and a named first adopter. Update contract, registry, schema, loader, native key lists and receipts together. |
| **D** Data | Enable a mechanism through the owning generator | Predict the sign and size of a change in trim, stall speed, roll rate or takeoff roll before flying. Isolate each mechanism on a scratch copy, compare cards and command tapes, measure tick cost and renew identities. Separately qualified mechanisms may land together for one aircraft and its descendants. |
| **L** Law | Add or replace an equation | Record the decision and law version. Require an analytic or independent reference, 240/480/960 Hz refinement, energy and momentum budgets, two consumers and an unaffected control. |

1. Reproduce a shared defect on the original installation, exercise a second affected installation and keep a negative control. Cross families where the behavior is shared.
2. Derive each fit from its own aircraft or label the estimate. Record a physical exclusion or waiver for every missing baseline mechanism.
3. Work donor first. The Stik feeds glow and electric variants. The electric aero block stays byte-equal to the basic Stik's. The [Mega Stick generator](../../research/mega-stick/build_aircraft.py) reads the 61FX. Extra 300S feeds Extra 300 EP, which feeds Big Gasser and Twin Porter. Regenerate descendants together or explain each retained value.
4. For A, D and L, qualify the reference and native paths together. Record actual backend, oracle coverage and platform receipts, or identify the supported route until parity is established.

## Identities to renew on each adoption

- Preserve a complete baseline `.orfl` and verify exact replay on its recorded engine, backend and solver. For a [compatible candidate](../FLIGHT-LOGGING.md#compare-a-physics-change), compare at the same ticks on the recorded command tape. Retain identities, completeness and `solver_changed`. Candidate runs and recovered prefixes cannot establish exact equivalence. Check rates, expo and mapping at input and in live flight because the tape already contains conditioned commands.
- Refresh affected aircraft and pack hashes, native pins, profile, descendants, Workshop descriptors, model manifests, conformance and card baselines. Check Creator packages, companion solver pins, D11g and publication fixtures when their inputs change. Keep historical identities intact. See [regression exposure](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#regression-exposure).
- Preserve the previous Stik goldens. Re-record only an intentional, explained change after the 61FX witness. Compare each affected maneuver and retain unchanged tapes.

## Work order

The [track registry](../TRACKS.md#simulation-measurement-and-input) assigns laws to main-line physics, installations to airframe owners, admission to AS and native parity to NK. Phase letters group work. The adoption records below show which steps already ran.

### Phase A · Baseline and visibility

| Step | State and exit |
| --- | --- |
| **FWU-00** | [Original fleet audit](../research/fixed-wing-unification/2026-12-16-fleet-audit.md) recorded. Its counts apply to its source revision. |
| **FWU-01** | **Open.** The [20 December baseline](../research/fixed-wing-unification/FWU-01-native-baseline.md) established file identities, reference trim and short exact native replay. The [21 December v5 card](../research/fixed-wing-unification/FWU-01-card-v5.md) matched all 1,000 results between reference and native stage across 25 inputs, including rejected steps and unsupported cases. The [matching conformance run](../research/fixed-wing-unification/FWU-01-linux-campaign.md#matching-conformance) passed 57 checks and reproduced 50 flights and seven contact cases exactly. Per-regime cost remains open. [FT-05](../research/flight-test/FT-05/README.md) covers earlier inputs. |
| **FWU-02** | [Ledger and profile](../../research/fixed-wing-unification/README.md) implemented. Review presence changes and reasons together. This supplies the fixed-wing inventory for [ONE-2d](one-engine-physics.md#delivery-order), which also needs actual bindings, tests and routes. |
| **FWU-03** | [Reference comparisons](#regime-checks) implemented. Trace remaining exceptions to their owners. Establish equivalent native sampling and account explicitly for electric Stik, Twin Porter and both non-catalog APC files. [Propeller coverage](../../research/native-kernel/build.py) includes the first two but tests a different quantity. |

**FWU-01 coverage**

1. Reconcile the [automatic card list](../../research/flight-test/flight_test.gd) with all 20 base IDs. It selects successful trimmed starts and loads `entry.data`. Record omissions and failed cases with reasons.
2. Add five separate pack cases using [one explicit aircraft ID and `--data`](../../research/flight-test/run.py) per file. Check that the data ID matches the base and retain the selected file hash.
3. Keep the [reference card](../../research/flight-test/README.md#standard-workflow) and `--physics-backend native` runs separate. Check actual stage identity and accepted ticks. Static tests contribute no stage ticks. Measure production costs through the [qualified native path](#phase-g--native-first).

### Phase B · Structure

Kind S, open. Complete the affected structure checks before changing shared equations. Recheck [finding F10](../research/fixed-wing-unification/2026-12-16-fleet-audit.md#cross-fleet-findings) before changing the shared law. Preserve evaluation order. Where sharing changes a bit, keep the separate computations and test their agreement.

| Step | Work and exit |
| --- | --- |
| **FWU-10** | [Reference candidate and evidence](../research/fixed-wing-unification/FWU-10-evaluators.md) for shared strip-section and tail-angle evaluation. The [selector test](../../app/tests/test_strip_evaluators.gd) uses clean geometric angles before flap camber. Keep adoption open through the byte, cost and source renewal checks. |
| **FWU-11** | The [paired C++ candidate](../../research/fixed-wing-unification/evaluators.patch) mirrors the reference factoring. Rebuild receipts and compare oracle bytes per platform before promotion. |
| **FWU-12** | [Shared propeller parsing](../research/fixed-wing-unification/FWU-12-loader.md) retains four drive policies and the typed model used by both backends. The [regression test](../../app/tests/test_propeller_parsing.gd) covers drive-specific bounds, refusals, key order and types. |
| **FWU-13** | The [loader](../../app/physics/aircraft_data.gd) checks both lateral identities. Disagreement with the fin alone warns when the optional term is absent. An inconsistent authored term still fails. See [side-force](../../app/tests/test_body_side_force.gd) and [roll](../../app/tests/test_wing_body_roll.gd) cases. |

### Phase C · Admission

The [aircraft contract](../AIRCRAFT_CONTRACT.md) owns the exact combinations and refusals. These are kind A changes. Adopters still need separate kind D evidence.

| Step | Admitted combination | Boundary or remaining work |
| --- | --- | --- |
| **FWU-20** | Electric normal force and P-factor, including the MoonRunner pusher. [Test](../../app/tests/test_electric_propeller_laws.gd) · [Linux parity](../research/fixed-wing-unification/FWU-20-21-native-parity.md) | Authored rotation sense remains open. Verify the pusher's sign against the actual installation. |
| **FWU-21** | Electric segmented tail and fin wake on tractors. Same parity record as FWU-20. | Requires the hub ahead of the reference point. Electric Stik, Extra 300 EP and Turbo Lumber adopted it. |
| **FWU-22** | [Hover hub force](../research/fixed-wing-unification/FWU-22-23-hover-admissions.md) extended to installed glow and electric rotors | Requires shaft dynamics and normal force. Prescribed RPM and transported wake remain excluded. |
| **FWU-23** | [Wing wake](../research/fixed-wing-unification/FWU-22-23-hover-admissions.md) follows the tilted tractor shaft. Axial case retains its arithmetic. | Requires segmented sidewash and a conventional, untwisted, unflapped wing. Extra 300S adopted both FWU-22 and 23. |
| **FWU-24** | [Tailless ground effect](../research/fixed-wing-unification/FWU-24-tailless-ground-effect.md) | Use the induced pair at swept strip stations. No horizontal-tail correction on MoonRunner. |
| **FWU-25** | [Body crossflow position](../research/fixed-wing-unification/FWU-25-crossflow-position.md) defaults to the aerodynamic reference point (ARP) | Move only the crossflow term. Retain the attached side-force slope at the ARP. Check roll and yaw at incidence and large sideslip before adopting an aft centroid. |

### Phase D · Adoption

Use the [per-aircraft route](#per-aircraft-route) for individual results and outstanding work. The [installed checks](../research/fixed-wing-unification/FWU-36-installed-checks.md) cover FWU-30…39. Separate new equations and route retirement from data changes.

| Step | Scope and acceptance |
| --- | --- |
| **FWU-30** | Wing-body dihedral couple adopted on P-51, jet and Turbo Lumber. Preserve the attached oracle and check roll through the blend. |
| **FWU-31** | Ground effect present throughout the catalog. Check polar plus flaps on the jet and the swept moment arms on MoonRunner. |
| **FWU-32** | Normal rates on Extra 300 EP, Turbo Lumber and Twin Porter, and differential on F4U. Exercise trim and both input and live-flight boundaries. |
| **FWU-33** | Split camber on conventional tails. The [full-throw scan](../../research/fixed-wing-unification/installed_tail.gd) reproduces the P-51 and jet controls. Up elevator passed on all 19 conventional tails. Keep the 13 down-elevator exceptions bounded pending separated-flow work. |
| **FWU-34** | Propeller terms and applicable wake. Keep the Twin Porter waiver until the installation resolves two discs. Check swirl separately. |
| **FWU-35** | [Extra comparison](../research/fixed-wing-unification/FWU-35-extra-post-stall.md) under the current tail law. Retain the three fits and isolate Gasser regeneration from EP polar changes. The divergent spiral persists. EP inverted recovery can trigger a rejected step. |
| **FWU-36** | [Installed routes and trials](../research/fixed-wing-unification/FWU-36-installed-checks.md). Zero default sampled shafts in 31 inputs. Retain explicit split support. Verified hub response on P-51 and F4U against Big Gasser. Retry low-power trim after the standard shaft seeds fail. Keep the basic Stik on lag under D1 after the 61FX and isolated shaft trials. |
| **FWU-37** | Body side force and crossflow adopted. Recover the attached `CYb` residual after subtracting the fin. Check large-sideslip yaw because the yaw couple and side force fade differently. |
| **FWU-38** | [Roll damping study](../research/fixed-wing-unification/FWU-38-roll-damping.md) led to the [κ-Weissinger helper](../../research/aero/roll_damping.py) for generator `Clp` and a [separate antisymmetric slope](../research/fixed-wing-unification/FWU-38-step2-antisymmetric-map.md) fitted to a 48-strip-per-side reference. [Step 3](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md) puts aileron and dihedral power on the same lattice for eight aircraft. Retain the derived aileron gains and the [strip, roll and load checks](../research/fixed-wing-unification/FWU-36-installed-checks.md#airframe-checks). |
| **FWU-39** | [Moment references](../research/fixed-wing-unification/2026-12-16-oracle-moment-references.md). Form derivatives about the CG, include fin contributions to `Clr` and `Cnp`, then transfer moments once to the ARP. The [tail moment checks](../../app/tests/test_tail_rate_moments.gd) now cover 21 conventional installations, roll rate and sideslip. Stik roll entry and other rate exceptions remain open. |
| **FWU-48** | [Wing yaw and roll terms in body axes](../research/fixed-wing-unification/FWU-48-wing-body-axes.md). Adopted on every airplane, glider and floatplane except the Stik family and MoonRunner, whose terms come from flights. The Minuet's spiral now diverges slowly; a pilot should judge it. The strips' induced drag needs a law change in both backends. |

### Phase E · Canonical laws, when an adopter needs them

These are kind L candidates. Start only when an adopter is blocked or a measured discrepancy warrants a decision. Keep the prototypes outside the flight model until the law and its independent verification are accepted.

| Step | Candidate | Trigger and limits |
| --- | --- | --- |
| **FWU-40** | [Offline strip and sideslip trial](../research/fixed-wing-unification/FWU-40-spanwise-drag.md). Both drag projections pass the small-slip comparison. The F4U component check leaves the force allocation unresolved. Keep the five exceptions. [F4U-22](../research/f4u-corsair/F4U-22/README.md#still-open) found that the dihedral fade needs its own sideslip range; [FWU-38 step 3](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md) repaired its other finding, the missing aileron factor. | Resolve spanwise flow with positions, chords, incidence, coverage and couples. Check partial-span controls, gull heights and sweep before replacing the global aileron gain, tailless switches or middle-segment wake shortcut. Preserve the conventional wing at the ARP and an optional tail. Start multiple wings with the Mega Stick biplane. |
| **FWU-41** | [Slender-body study](../research/fixed-wing-unification/FWU-41-slender-body-design.md) and [wing-body interference](../research/fixed-wing-unification/FWU-41b-large-sideslip-side-force.md). Use local velocities at fuselage stations, faded Munk moment, afterbody recovery and crossflow in both planes. | The [prototypes](../../research/fixed-wing-unification/fwu41/) supply too little yaw damping to resolve Stik spiral stability. Keep fin pressure and `Cnβ` with D10. Require recoverable jet spins. See adoption conditions below. |
| **FWU-42** | Compose flap stall shifts with tabulated polars, separated offsets and blown wings. | Test P-51, F4U and jet post-stall response. Turbo Lumber also needs AS-15 and FWU-43. |
| **FWU-43** | Combine smooth occupancy, swirl, sidewash and transport. Feed local velocity through the strip law from one source per disc. | Replace separate wake variants and wing pressure increments only after testing tilted thrust with lag, twin geometry and a pusher control. [Blown-wing measurements](../research/flight-dynamics/rc-studies-2026-12-25.md#third-round-other-airplanes-and-topics) up to 90° are available as a check. |
| **FWU-44** | Signed inflow, stopped and windmilling disc drag, hub damping moments. [FWU-44a](../research/fixed-wing-unification/FWU-44a-stopped-propeller.md) gives the five electric aircraft the drag of a stopped propeller; the Ugly Stick 60 with prescribed rpm, tail slides, descending hover and hub damping stay open. For reversed flow, use the thrust [measured on 26 model propellers](../research/flight-dynamics/rc-studies-2026-12-25.md#second-round) (Shetty, Selig 2011). | Compare against static clamping and the low-RPM cutoff in tail slides, descending hover and engine-off glide. |
| **FWU-45** | [Spin and tail-wake study](../research/fixed-wing-unification/FWU-45-spin-and-tail-wake-study.md). Model separated wing drag as a wake deficit, stabiliser shadow on the fin and a fading section moment. Activate only with root or stabiliser separation. | FWU-41 and native spin-state sampling come first. Compare attitude, full rotation, sink and recovery turns with [D10-R4](../research/flight-dynamics/spin-post-stall-2026-10-19/README.md). The study indicates fin blanketing at spin incidence. Extra spin entry also needs EX-14h. |
| **FWU-46** | Moving gear mass and lift-dependent sweep dihedral | Qualify separately on P-51, F4U and jet for gear, MoonRunner for dihedral. |
| **FWU-47** | Replace algebraic stall with unsteady separation per strip | Require evidence for snap entry and stall break. |

**FWU-41 adoption conditions**

- Before implementation, obtain either a measured rudder throw or a pilot's observation of throttle and fuselage angle in steady knife-edge on a real Stik or Extra. Revisit the [Stik threshold](../../app/tests/test_body_side_force.gd) against that evidence.
- With the proposed `body` block, refuse the four legacy body keys, keep `wing_body_cl_beta` and derive residuals to preserve small-angle slopes. Without the block, preserve the existing path byte for byte. Document changes at large sideslip for each adopter.
- Extra 300S, Extra 300 EP and Big Gasser require a qualified wing-body interference side force alongside the fuselage law. Account for existing interference terms once.

### Phase F · Enforce

**FWU-50 · Implemented.** [CI preflight](../../.github/workflows/ci.yml) and the [local runner](../../tools/ci/check-local.sh) require a clean ledger. The [negative controls](../../research/fixed-wing-unification/test_fleet_ledger.py) remove mechanisms from disposable base and pack inputs, regenerate the profile and require failure. Changing a pusher to a tractor invalidates the wake exception. Zeroed crossflow, force tables and wash gain also fail. A passing inventory leaves flight qualification open.

#### Fixed-wing retirement list for ONE-9d

Apply the [shared retirement checks](one-engine-physics.md#cost-observability-and-retirement) before deleting a route. FWU owns the reference calculations and NK owns their native mirrors.

| Route | Action and evidence |
| --- | --- |
| Drive-specific propeller parsers | FWU-12 consolidated parsing. Keep the four installation policies and [refusal and type tests](../../app/tests/test_propeller_parsing.gd). Reject new per-drive copies of the common parser. |
| Repeated strip-section and tail-angle evaluation | FWU-10/11 still need same-backend bytes, cost and renewed receipts. Retire duplicate arithmetic only after the [paired candidate](../../research/fixed-wing-unification/evaluators.patch) and [selector checks](../../app/tests/test_strip_evaluators.gd) pass on the integrated build. |
| Global aileron gain, tailless dispatch and middle-segment wake sample | Retain until FWU-40/43 establish equivalent controls and local flow. Keep [strip response](../../app/tests/test_strip_antisymmetric.gd) and [segmented wake parity](../../app/tests/test_segmented_slipstream_parity.gd). |
| Sampled shaft and lagged RPM | Preserve explicit fixed-fuel and replay routes, plus the FWU-36 Stik exception. Zero default sampled installations is insufficient grounds for deletion. [Integrator and checkpoint tests](../../app/tests/test_shaft_coupled.gd) |
| Attached oracle, local law and five lateral exceptions | Both laws still contribute to flight. Remove each exception only when the installed laws meet the [default bands](../../app/tests/test_lateral_regime_consistency.gd). Offline FWU-40 results do not qualify. |

### Phase G · Native first

Use the [qualified native backend](../../research/native-kernel/README.md#normal-flight-backend-selection) on supported flights. Keep the [reference implementation](../decisions/native-execution.md#native-acceleration-keeps-the-reference-as-its-specification) for specification, checks, unsupported cases and recorded-backend replay. Verify the observed selection. Generic macOS exports and the experimental ARM64 package have different qualification paths.

| Step | Evidence and remaining gate |
| --- | --- |
| **FWU-60** | Keep the companion and publication identities current so CI reaches the kernel jobs. See [companion requalification](../research/ai-companions/AFC-02-R5/source-requalification-2026-12-17/README.md), [CI repair history](../research/fixed-wing-unification/FWU-60-ci-repair.md) and [shaft and weather captures](../research/release-readiness/PT1-CI-00/publication-fwu-2026-12-19.md). The [21 December Linux checks](../research/fixed-wing-unification/FWU-60-linux-2026-12-21.md) cleared source admission, publication, stage parity and 25 trim replays at `6e3dff5e1` with the renewed pins. Verify the hosted Linux, Windows and macOS jobs, including their rejecting controls. Historical runs qualify only their inputs. |
| **FWU-61** | Earlier costs cover [Windows](../research/native-kernel/NK-10/2026-12-18-fwu-terms.md) and [Primis](../research/native-kernel/NK-10/2026-12-21-fwu-terms.md). Primis and Uranio matched eight trajectories across five installations in each study of [reference rolling](../research/native-kernel/NK-10/2026-12-22-fwu-rolling-uranio.md), [production rolling](../research/native-kernel/NK-10/2026-12-22-fwu-production-trim.md) and [airborne cruise](../research/native-kernel/NK-10/2026-12-22-fwu-airborne.md). Both hosts reproduced the [6S Stik soft cut](../research/native-kernel/NK-10/2026-12-22-fwu-soft-cut.md) through the full duty ramp. [Windows on DEVIL](../research/native-kernel/NK-10/2026-12-22-fwu-windows.md) met budget on all 52 initial production timing runs. After [sharing hull event checks](../research/native-kernel/NK-10/2026-12-22-fwu-contact.md), Primis went from 12 [sustained hull](../research/native-kernel/NK-10/2026-12-22-fwu-hull.md) overruns to zero in 16 runs. DEVIL missed twice on Corsair, then met budget on all 16 runs in a full repeat. Keep the platform results separate. Next, verify how long the [lake trajectory](../../research/performance/README.md#complete-callback-cpu-probe) stays over water and measure that window separately. **Gate P remains open.** Extend the production measurements to the remaining [NK-10](native-kernel-roadmap.md#nk-10--cost-ledger) regimes and fleet inputs. Compare complete-tick p95 of 120-tick batch means against 500 µs per installation, regime and host. Report regressions with and without the adopted terms. |
| **FWU-65** | Implement new laws in C++ first and mirror them in GDScript. Record sampled states, parity and an independent analytic, literature or refinement answer for each law. |

**Native evidence.** The [16 December renewal](../research/fixed-wing-unification/2026-12-16-native-renewal.md), [17 December rebuild](../research/fixed-wing-unification/2026-12-17-native-renewal.md) and [second renewal](../research/fixed-wing-unification/2026-12-17-native-renewal-2.md) document successive Linux inputs. The [18 December paired runs](../research/mega-stick/2026-12-18-variants.md#native-gates-and-installation) supersede earlier Stik and P-51 runway refusal rows. They also record two remaining forward-sweep runway refusals. Separate fleet shards do not establish a complete campaign.

**Campaign scope.** The [22 December Linux campaign](../research/fixed-wing-unification/FWU-01-linux-campaign.md#result) passed all 2,564 rows on one frozen installation. It recorded 2,538 completed flights, 12 reset refusals, six runtime refusals and eight physical stops. The [campaign driver](../../research/native-kernel/fleet_campaign.py) distinguishes the pre-step session guard from accepted impacts, verifies the stock collision world and binds each report to the project inputs. This qualifies the recorded Linux inputs only. Repeat the aggregate when those inputs change; the [24 December renewal](../research/fixed-wing-unification/2026-12-24-native-renewal.md) repeated it on 25 December for the later MoonRunner, Corsair and P-51D data and the six FWU-38 step 3 aircraft, with all rows passing and the same totals.

**Proposals for other owners.** NK owns receipt scope, production admission, package parity and [tick overhead](native-kernel-roadmap.md). Investigate per-aircraft data invalidation while retaining source pins and verifying all affected combinations. Check RC-track selection, skipped tests without a library and native golden coverage. UI owns fallback visibility. Before porting loader, trim or start logic, measure load time and check start residuals through the native stage. See the dated [implementation map](../research/native-kernel/2026-12-17-physics-implementation-map.md).

## Per-aircraft route

The links preserve the predictions, isolated comparisons and limits for each revision. An adoption means the aircraft data changed. Qualification of the current flight still requires the [evidence for its change kind](#rules).

| Aircraft | Adopted and recorded | Next check or dependency |
| --- | --- | --- |
| Ugly Stik, basic | [61FX witness](../research/fixed-wing-unification/FWU-stik-61fx-witness.md) then [family promotion](../research/fixed-wing-unification/FWU-stik-family-promotion.md) for FWU-25/34/37 and the FWU-38 aileron gain. [Round 2](../research/fixed-wing-unification/FWU-stik-round2-landing.md) adds FWU-33, part of FWU-39 and [D11g](../research/aero-consistency/D11g/README.md). | Keep candidate GD. [H1](../research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md) pairs the fleet `Cnp` with power-off `Cnβ`. Predicted roll-entry sideslip rose from 12.6° to 23.2° and roll rate fell 14% at speed. Await owner judgment, then address power-on fin pressure with D10. |
| Finite-glow Stiks | [Shared rule](../../research/glow-engines/stik_witness.py) for three catalog and two APC files, including the round 2 data. | Follow the basic Stik on H1. Check `Clr` at both 15 and 20 m/s because the constant uses the donor's reference lift coefficient. |
| Electric Stik | Family aero plus [FWU-34](../research/fixed-wing-unification/FWU-34-electric-stik.md) from the APC 12×8E table and swirl-free wake. | Check the estimated 0.277 kg·m² yaw inertia and Dutch roll in both supply modes. Recheck the `Cnβ` band before any H1 adoption. |
| Mega Stick, six configurations | [High wing](../research/mega-stick/2026-12-17-low-tier.md) and [five variants](../research/mega-stick/2026-12-18-variants.md). The [generator](../../research/mega-stick/build_aircraft.py) estimates sweep effects and treats the biplane as one equivalent wing. | [MGS-16](mega-stick.md) owns the installations. Check `Cnp` on the five configurations other than the biplane and `CYb` on glider and biplane. Use FWU-40 for resolved geometry. |
| Extra 300S | [Camber](../research/fixed-wing-unification/FWU-extra-300s-landing.md), [roll damping](../research/fixed-wing-unification/FWU-38-step1-extra-p51-jet.md) and [hub and wing wake](../research/fixed-wing-unification/FWU-22-23-hover-admissions.md), then [aileron power](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md). The modeled jet misses the ailerons. | Retain the graded table and 0.25 chord offset (FWU-35). Defer the aft crossflow position to FWU-41. Moving it alone increased full-power knife-edge sink from 12.8 to 18.2 m/s. |
| Extra 300 EP | [FWU-38/39](../research/fixed-wing-unification/FWU-38-39-extra-ep-gasser-porter.md) then [FWU-31…34](../research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md). The previous nonfinite left spin stopped reproducing after split camber. Its cause remains unknown. [Step 3](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md#in-the-simulator) corrects aileron power. The [post-stall step](../research/extra-300-electric/2026-12-25-post-stall.md) adopts the 0.25 chord offset from low-Reynolds wing tests: snaps complete at two thirds elevator and a held stall recovers in under 3 s. | Study the full-elevator spin. Retain the blend: the table loses the measured spin until separation dynamics exist (D8b-R2d-v3). Investigate the inverted recovery rejection separately from the historical left spin. Hub force and wing wake remain open. |
| Big Gasser | [FWU-38/39](../research/fixed-wing-unification/FWU-38-39-extra-ep-gasser-porter.md) with its own fin arms. [EP regeneration](../research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md) preserved its bytes. [Step 3](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md) corrects aileron power. | Retain the blend and 0.125 chord offset (FWU-35). Tilted thrust is admitted. Qualify right thrust separately from wake lag (FWU-43) and signed inflow (FWU-44). |
| P-51D | [FWU-30/37](../research/fixed-wing-unification/FWU-30-37-p51.md), [FWU-25/39](../research/fixed-wing-unification/FWU-25-39-p51.md), [roll damping](../research/fixed-wing-unification/FWU-38-step1-extra-p51-jet.md) and [camber](../research/fixed-wing-unification/FWU-33-p51-jet.md), then [P51-27](../research/p51-realism/P51-27/README.md) roll power from flight tests. The large-slip roll reversal cleared and rudder per sideslip stayed 0.550°/°. | Retain D3 and the yaw-stiffness check. Revisit spin recovery, flap composition and moving gear under FWU-42/46. |
| F4U Corsair | [FWU-25/32/33](../research/fixed-wing-unification/FWU-f4u-landing.md) including CARF differential and 0.6 camber, then [FWU-38](../research/fixed-wing-unification/FWU-38-step1-f4u-turbo-lumber.md) and [F4U-22](../research/f4u-corsair/F4U-22/README.md) against full-size flight tests. | Renew the Windows and macOS native libraries. Check gull-wing heights, flaps and gear under FWU-40/41/42/46. |
| Vantage Jet | [FWU-25/30/31/37/39](../research/fixed-wing-unification/FWU-jet-first-landing.md), [roll damping](../research/fixed-wing-unification/FWU-38-step1-extra-p51-jet.md) and [camber](../research/fixed-wing-unification/FWU-33-p51-jet.md), then [aileron and dihedral](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md). | Run a flapped stall sweep. The rejected yaw term prevented spin recovery. Recheck FWU-41/42/46. |
| A-10 | Built on the baseline in December 2026. [Data and generator](../../research/a10-thunderbolt/README.md). | Apply the [step 3](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md) dihedral factor and allow a gear-up landing ([audit](../research/vehicle-fleet-2026-12-30/README.md#flight-and-physics)). |
| Impulso XL | Built on the baseline in December 2026. [Flight checks](../research/impulso-xl-2026-12-29.md). | The original has no measured flight traces. |
| Gliders | Built on the baseline with recorded waivers. [Plan](glider-soaring.md). | Derive `Clp` and `Clda`, which are still typed by hand. Ask a pilot about the Minuet's [spiral](../research/fixed-wing-unification/FWU-48-wing-body-axes.md#second-round-mega-sticks-a-10-gliders-and-heron). |
| Turbo Lumber | [FWU-30/37](../research/fixed-wing-unification/FWU-30-37-turbo-lumber.md), [FWU-25/31/32/39](../research/fixed-wing-unification/FWU-25-31-32-39-turbo-lumber.md), [roll damping](../research/fixed-wing-unification/FWU-38-step1-f4u-turbo-lumber.md) and [FWU-33/34](../research/fixed-wing-unification/FWU-33-34-turbo-lumber.md), then [aileron and dihedral](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md). | Check `Cnp` and the source-off test before adopting swirl. Blown flaps depend on AS-15 and FWU-42/43. |
| Twin Porter | [FWU-38/39](../research/fixed-wing-unification/FWU-38-39-extra-ep-gasser-porter.md) with estimated stabiliser taper, [ground effect and rates](../research/fixed-wing-unification/FWU-31-34-extra-ep-lineage.md) and [camber](../research/fixed-wing-unification/FWU-33-twin-porter.md), then [aileron power](../research/fixed-wing-unification/FWU-38-step3-aileron-dihedral.md). | Check 14 m/s cross terms at the 13 m/s start and the divergent spiral. Keep the three waivers pending AS-16, GTP-10/11 and FWU-43. |
| MoonRunner X99 | [FWU-24/25/31/34](../research/fixed-wing-unification/FWU-moonrunner-landing.md) and [FWU-38](../research/fixed-wing-unification/FWU-38-step1-moonrunner.md). The new damping reduced card peak roll by 44%; [X8-13](../research/skywalker-x8/X8-13/README.md) then set elevon roll power from flight logs. | The [24 December renewal](../research/fixed-wing-unification/2026-12-24-native-renewal.md) covers Linux; Windows and macOS remain. Verify rotation sense and review spin, flare and roll feel with a pilot. Investigate the yaw-damping gap separately from roll damping. FWU-46 covers sweep dihedral. |

## Shared findings and follow-up

| Boundary | Evidence and action |
| --- | --- |
| Runway start and rollout | [Friction sharing](../research/fixed-wing-unification/FWU-runway-idle-stage.md) restored starts. The [crosswind landing test](../../app/tests/test_crosswind_landing.gd) separately changed its approach power reduction from 0.12 to 0.14. The [19 December comparison](../research/fixed-wing-unification/FWU-60-ci-repair.md#controlled-stik-approaches-and-shadow-contacts-2026-12-19) found over 2 m of margin on four approaches with unchanged physics and thresholds. This is a closed-loop pilot comparison. |
| Start loads | [Differential trim, zero-density wake and start pins](../research/fixed-wing-unification/FWU-red-tests-2026-12-17.md) and [wake downwash in wind](../research/fixed-wing-unification/FWU-wake-in-wind-repair.md) were repaired. Investigate solving idle RPM with the support pose for gas shafts in wind. Preserve the [loaded-idle pulse case](../../research/ground-contact/e5a/session.gd) for Extra refinement. |
| Workshop and contact | [Scale recipes restored](../research/fixed-wing-unification/FWU-workshop-normal-force-transform.md). The [historical X8 fixture](../../app/tests/fixtures/skywalker_x8.json) now backs [store compatibility](../../app/tests/test_workshop_store.gd). The [35% Stik parks but 10% still creeps](../research/fixed-wing-unification/FWU-runway-idle-stage.md). Retain the [slow-contact repair](../research/fixed-wing-unification/FWU-f4u-landing.md). |
| Swirl | The [glow dive](../research/fixed-wing-unification/FWU-stik-61fx-witness.md) and [Lumber source-off](../research/fixed-wing-unification/FWU-33-34-turbo-lumber.md) setups changed with 0.6 swirl. Hold heading or stop the propeller as each test requires. Requalify separately before changing the zero setting on Stiks or Lumber. |
| Spin evidence | The [scaled Extra 260 comparison](../research/fixed-wing-unification/FWU-45-spin-and-tail-wake-study.md#summary) found spirals on both Extras and slow rotation with excess sink on the Stik. Use total angular speed for the reference spin parameter (0.34–0.44). Using yaw rate alone gave 0.20. Keep spin entry and recovery as separate checks. |
| Pitch-rate lift | The [CLq study](../research/fixed-wing-unification/FWU-03-clq-study.md) isolates the wing contribution. Keep all five exceptions pending a strip rate term and corrected generator references. Fitting the oracles to the existing strips would preserve the omission. |
| Loading and identity | Compare the [48-strip solve](../research/fixed-wing-unification/FWU-38-step2-antisymmetric-map.md) against the [loading budget](home-to-flight-loading.md). Consider binding the [wheel profile](../../app/physics/wheel_profiles.gd) in aircraft data so roster additions need fewer shared source renewals. |

## Related work and owners

| Subject | Owner |
| --- | --- |
| Law-to-installation index, propagation proof, retirement | [ONE-2d, ONE-8f, ONE-9d](one-engine-physics.md#delivery-order) |
| Turbo Lumber flaps; repeated propulsion installations; contact profiles | [AS-15, AS-16, AS-17](aircraft-standardization.md#implementation-sequence) |
| Twin Porter wakes and propulsors | [GTP-08…14](guaro3d-twin-porter.md) |
| Hinge moments, servo load and blowback | [D6-SRV](servo-dynamics.md) |
| Tire law, caster, differential braking, wheel-body energy | [Ground physics](advanced-ground-flight-physics.md) and ONE-7f |
| Stik post-stall polar | [D8b-R2](ugly-stik-pullup.md) |
| Turbine start, flame-out and corrected maps; controller current limits | [Turbine realism](turbine-realism.md) · [Electric propulsion](../ELECTRIC-PROPULSION-PLAN.md) |

## Measurements that upgrade a claim

Match the installation, conditions and uncertainty to the claim. Follow the [owner’s field kit](../../ROADMAP.md#owners-field-kit) for VAL-5…8 and retain independent observations for validation.

| Measurement | Informs |
| --- | --- |
| Static thrust, torque and current against RPM on a stand | Propeller tables, static point, controller limits |
| Airspeed behind the propeller at the tail and at the aileron hinge | Wake strength and radius. Check the Big Gasser roll balance against a 10% narrower jet |
| Weighed components, balance point and a bifilar swing | Mass, CG and inertia in place of virtual ballast (D11e) |
| Power-on and power-off stall speed and break direction | `CL_max`, wake on the wing, flap increments |
| Steady sideslip with rudder and bank recorded | Body side force and dihedral terms |
| Roll-entry sideslip, roll rate and airspeed on the Stik | GD versus H1 and the owner's handling review |
| Throttle, rudder throw and fuselage angle during steady knife-edge | FWU-41 side force and rudder authority |
