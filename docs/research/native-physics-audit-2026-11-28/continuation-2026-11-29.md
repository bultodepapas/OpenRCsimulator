# Current-source reconciliation and implementation handoff

**29 November 2026 · reviewed main `d57e8b44cd7a8179788e84397de333a93c9ceab6` · audit parent `364367dfb0d39914e62ac26e5915c283d0d91d5b`.**

The audit's 39 primary classifications remain the starting ledger: **18 confirmed bugs, 12 documented simplifications, six implementation limitations and three performance opportunities**. This continuation turns their proposed remedies into first-commit contracts, reconciles newer source and CI, and maps overlapping work to existing pull requests. The [implementation handoff](handoff/README.md), domain packages and [independent review](continuation-verification.md) govern the new qualifications. The original [implementation plan](improvement-plan.md) remains the broader roadmap.

The audit branch contains research, documentation and reproducible probes. It introduces no production physics fix. All proposed authoritative numerics remain project-owned float64 C++; existing host, reference, recording and package boundaries must be admitted explicitly.

## What changed on main

The [reconciliation receipt](../../../research/native-physics-audit-2026-11-28/evidence/source-reconciliation.json) compares pinned Git objects and preserves the earlier execution receipts. It finds:

- **269 of 272 original inventory entries unchanged.** The changed files are `app/sim/flight_session.gd`, `app/sim/native_stage.gd` and `research/native-kernel/src/nk_kernel.cpp`. Their additions implement an endpoint smoke-wash observer. The `app/physics` and separate ground-native source trees are unchanged; the aircraft-native force-law headers are unchanged.
- **56 of 60 original cited-file hashes unchanged.** The other four are the flight session, native binding, native README and project version. The version changes from `0.4.0` to `4.0.1`; it does not change the simulation clock.
- **All 27 originally executed suite scripts unchanged.** That preserves script identity; the old 6,527-assertion result is still a result on its recorded source, not a new run on this merge.
- Nine changed `app/data` paths. Companion/customization hashes and scenery bindings change; two visual elevation grids also change. These changes cannot all be described as provenance-only.

The exact current materialized-byte aggregate over the same 616 paths is `ec4744b6315c89303bc1661d303d65244d043ff5ac2249edf4b530e6d0e14c19`, using `run_baselines.py`'s convention. Historical aggregates remain in their original receipts. The new reconciliation also records normalized Git-object aggregates separately: preserved CRLF materializations and Git blobs can have different byte hashes without a numerical parameter change.

### Visual elevations and physical terrain

`horizon.json` changes 728 elevations on four radial rings: 253, 253, 111 and 111 at 1,687.5, 1,875, 2,062.5 and 2,250 m. Its old and new signed-int16 payload hashes validate. `mountains.json` changes 2,005 of 14,089 elevations. The reviewed consumers create distant meshes, countryside presentation and house foundations. Physical ground sampling uses the separately defined analytic microrelief, lake and optional RC-track composition. Collision-world construction derives its own normalized proxy tuples. The visual grids are not new contact-equation inputs. [Mechanics source trace](handoff/mechanics.md)

There is an indirect startup dependency: `LakeWorld.attach` requires the visual ground cut to succeed before publishing `lake_context`. Aircraft and helicopter setup consume that context; ground setup refuses its reported error. The stock lake's bank vertices remain within about 213.19 m, and clipping works in XZ with unchanged radial coordinates. This supports the stock geometry/source transfer, but does not replace an installed startup check. Preserve lake publication, physical world identity and startup/refusal tests before claiming a new complete-flight result.

## Native smoke wash: preserve its evidence boundary

NK-8c answers a read-only presentation query for a matching accepted state, auxiliary state and time. It uses private scratch for endpoint air and wash. It does not replace an authoritative propulsion force law or establish that the native driver integrated that tick. A valid stage context can serve an observer when integration later uses the reference; an event can clear the publication marker on an otherwise native tick. Record these populations separately. [Native ownership package](handoff/native-engine.md)

The checked-in Windows receipt reports median helper-call costs of **39–40 to 23–24 µs for the Ct/Cp examples**, and **70–74 to 26–27 µs for the glow example**, from an alternating-arm headless workload. Those are upstream reported measurements, not a new benchmark here. `PresentationCadence.DEFAULT_EVERY_FRAMES=1` and `main.gd::_flush_presentation_observers` normally coalesce consecutive ticks into one eligible smoke sample per rendered frame, with immediate discontinuity and maximum-gap handling. Four physics ticks therefore do not establish four helper calls in the default frame. The [NK-8c report](../native-kernel/NK-8c/README.md) corrects that extrapolation. There is no new production frame-time or FPS measurement.

The physical propulsion correction must also preserve the separate observer contract. PROP-01 needs hub-relative velocity for propeller thrust/torque. The physical wake source then uses corrected thrust with ambient convection; a render observer currently mirrors datum-air arithmetic. At the specified P-51 component fixture the three constructions give **3.717980, 3.758232 and 3.779790 m/s** respectively. Blindly substituting the rotating hub velocity in every wake argument does not implement the intended physical change. [Propulsion contract and limits](handoff/propulsion.md)

## New qualifications for the first patches

These are nested source observations, proposed acceptance controls and independent equations. They add no new primary finding IDs and no engine assertions.

### Helicopter ground input

Under **HELI-02**, a measured normalized clearance exactly equal to the legacy OGE sentinel, −1, bypasses the source's below-ground predicate. For the level stock X-Cell on flat ground, three adjacent binary64 CG down coordinates around 1.01 m produce h/R values immediately above −1, exactly −1 and immediately below −1. The current predicate refuses only the outside two. Separate measured plane geometry, explicit no-ground/OGE and invalid input before changing the ground-effect law. This proves the guard alias; it does not establish an accepted underground flight tick. [Helicopter package](handoff/helicopter.md)

After that contract, qualify wake-to-plane intersection and a continuous finite-range taper independently. The NDARC construction supplies a horizontal-ground engineering reference; applying the geometry to an inclined plane does not physically calibrate that extension. The bounded HELI-03 sideflow projection is a separately versioned candidate, not a claim of a full high-advance-ratio rotor model. [NASA NDARC, §12-4.1.2](https://ntrs.nasa.gov/api/citations/20250010468/downloads/Johnson%20TP-202510468.pdf)

### Electric initialization

Under **ELEC-01**, return the exact accepted RPM, body state and rested electrical block together. The electric trim Newton path and its final result path are distinct: correcting iteration inputs alone can leave finalization recomputing RPM with the old default inputs. Cruise trim starts with air-relative velocity, whereas the direct throw starts with a ground-relative velocity. Their conversion rules must be explicit. Reuse a steady solution only when the prepared hub, environmental and source inputs actually match; bank perturbations of an offset hub in spatial wind need a discriminating control. These are traps for the proposed correction, not claims that a correction has shipped. [Electric package](handoff/electric.md)

### Airship geometry and contact admission

For **MATH-03**, form the near-sphere eccentricity from the difference of the actual axes before taking their ratio. Compare scaled rotational added mass against the independent oracle's squared eccentricity, not the candidate's own value; otherwise the known 43.75% adjacent-axis bias can cancel out of the test. A standalone candidate checked at 19 inputs against a high-precision closed-form oracle has maximum translational error about 6.26 output ulps and scaled rotational absolute error about 5.34e−16. This is a formula result, not an installed native-airship result. [Mathematics package](handoff/mathematics.md)

The independent review further bounded MATH-03's prospective domain: `0<b<a` is necessary geometry, not a guarantee that the retained elongated formula is finite. A separate ultra-slender scalar control exposes its logarithm's singularity. Require finite coefficients and valid total mass or explicit refusal; no accepted aircraft at those axes is claimed.

For **MATH-04**, use the installed total spatial mass and all potentially simultaneous contact rows. A manufactured centered mass of `1.225π/3 kg` with one 100,000 N/m spring needs 12 pieces under the proposed `hω≤0.1` gate; two co-located rows need 17 and must be refused under a 16-piece budget. Testing the rows independently admits both. Damping ramp derivatives, changing contact geometry, whole-piece reach and friction still need their own bounds. The proposed thresholds are conservative engineering choices with explicit refusal, not a proof for every authorable model.

### Fuel and source limits

For **PROP-02**, brake idle power must come from the full capped torque evaluation. Merely subtracting friction from indicated admission fails when the brake map binds: the manufactured 1,200-rpm control gives 100 W against an incorrect 202.300888 W. Changing the fuel reference also touches strict native snapshot validation, recording identities and family selectors. Keep that correction separate from a torque-law change. [Reproducible algebra](../../../research/native-physics-audit-2026-11-28/probes/handoff_oracles.py)

## Use the existing implementation tracks

These heads were observed open and unmerged. Their work is not present merely because the audit merges newer main.

| Track | Relevant existing work | Remaining audit boundary |
| --- | --- | --- |
| [PR #16](https://github.com/bultodepapas/OpenRCsimulator/pull/16), `ef87c8b1` | Native helicopter lake composition, snapshot v2 and reference water-contact gate | Coordinate the plane/snapshot changes; stage support does not establish whole-tick ownership or autorotation realism |
| [PR #17](https://github.com/bultodepapas/OpenRCsimulator/pull/17), `09d6fc6b` | MATH-02 overlaps its airship depletion event and connection latch. Inspected final law is v3, state layout v2; passive-fin work is separate | Port and qualify the final behavior natively. MATH-03 spheroid and MATH-04 admission remain separate |
| [PR #18](https://github.com/bultodepapas/OpenRCsimulator/pull/18), `aaa21996` | EDF research, offline arithmetic, 14 reviewed studies, 40 proposed software cases and six physical cards | No runtime EDF implementation or admitted installed flight follows from this documentation |
| [PR #27](https://github.com/bultodepapas/OpenRCsimulator/pull/27), `40c6d61a` | Shared fixed-wing control encoding and ORFL transport/short-write work | Reuse its boundary if integrated; it does not correct FPV attitude control, anti-windup or servo stage exposure |

## Latest completed hosted CI

[Run 1332 / 46182937514](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46182937514) completed with **failure** on audit head `364367df`. Its actual test checkout was merge `d5b4451767e8abd72a2657b8d7aa7befe18ac9a6`, combining that audit head with main `4bf5b399`. The workflow's earlier setup `Commit:` string is not the checkout identity. [Selected API/job-log receipt](../../../research/native-physics-audit-2026-11-28/evidence/ci-1332.json)

| Population | Observed result |
| --- | --- |
| Aircraft-native Linux and Windows; experimental Apple source correctness | Passed |
| Separate ground-native Linux and Windows build and editor production paths | Passed |
| Integration 0 and units 7, which failed in the older run | Passed in this run |
| Visual captures | Failed: FPV nose startup image changed with aircraft/propeller visibility, on Linux llvmpipe at 1920×1080 with the reference backend |
| Required aggregate | Failed because of the failed visual job |
| Release builds, Windows package qualification and release | Skipped |

The visual failure is observed; its cause is not established here. Later main changes that test, but this record does not prove the later check passes. These job outcomes predate NK-8c and the newly merged candidate. They establish neither exported-game qualification nor physical validity. Inspect the newly triggered PR run separately after publication; do not relabel this older run as a current-head pass.

## Reproduction and independent review

The original 27-suite, nine component-group and 48 production-function assertion receipts remain intact. The previous six-group refresh receipt remains intact. This continuation adds a standard-library source reconciler, four small algebra groups, a 19-input near-sphere/coupled-contact oracle and an exact rational rotor/body impulse check at a translated datum. It runs no engine, native build or controlled target benchmark. [Commands and evidence](../../../research/native-physics-audit-2026-11-28/README.md)

The ten specialist roles again use explicitly requested `gpt-6.2-astra` helper routing, with no more than three helpers active at once. The active lead session remains in place; the requested helper routing is not provider-level model attestation. The independent verifier reviews the 39 carried classifications, source changes, new numerical claims, overlap mapping and the publication candidate separately from their authors. Its [signed-off scope and objections](continuation-verification.md) set the final limits.
