# Mathematical gates for the native renderer

[Core work packages](work-packages.md) · [Derivations and counterexamples](../../research/native-shadows-2026-12-11/math-review.md) · [17 numeric vectors](../../../research/native-shadows/math-vectors.json) · [Qualification](qualification.md)

These six phases subdivide existing packets. Start A alongside the live-host feasibility work. B and C decide whether the first Stik flight is credible. D and E are independent optional experiments. F applies separately to each proposed promotion. A failed optional experiment retains the last qualified native profile. There is no dependency on engine rendering, an RT device or a research interpreter in the product.

## A · Build the independent references

Run the [CPU suite](../../../native/README.md#build-and-run) for all 17 rows. The [reader](../../../native/tests/shadows/math_vectors.py) passes only the named inputs to C++. The [negative controls](../../../native/tests/shadows/math_admission.py) exercise bad inventories and values, a missing measurement, swapped percentiles and repeated looks. These binary64 comparisons cover the frozen A1 cases and the synthetic statistics in A2. Live pair admission and device precision in A3 require separate evidence.

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| A1 | QA, 0.1 | Freeze the M vectors and units. Put C++20 tests under `native/tests/shadows/`. Use finite double inputs, exact integer checks, a per-case absolute tolerance and an independently computed result. Reject NaN, negative tolerances, absent IDs, duplicate rows and an unknown schema. Keep the JSON outside runtime content. |
| A2 | QA and performance, 0.2 / H01 | Implement M15 and M16 on synthetic tapes before real clocks. Inspect a deliberate swapped percentile, repeated-look test and missing measurement. Freeze camera, light direction, source units, coordinate basis, crop, adverse translations, exposure clock and error budget. |
| A3 | Platform, 1.2 setup, 1.3 readback | Run M01 and M08 through packed Vulkan and Metal transforms and actual depth readback. Probe each boundary, reversed view orientation, large origins, last legal depth and empty. Sweep signs of exact half ties. Out-of-bounds, stale generation or a sentinel collision blocks that format and path. |

## B · Establish the hard-shadow domain

B1 and B2 have [procedural fitting and culling tests](../../../native/README.md#cascade-fitting). B3 includes [joint phases](../../../native/README.md#stik-phase-search), [device replay](../../../native/README.md#stik-phase-atlas) and [bounded CPU refinement](../../../native/README.md#bounded-gear-refinement). The [edge results](../../../native/README.md#nose-tire-edge-check) keep B3 open. A passing M07 vector alone cannot establish B4 on a moving aircraft.

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| B1 | World, 2.1–2.2 after A3 | Implement the [strict fit](math.md#coordinates-and-stable-bounds) in double. Compare corner mean and M02 only on eligible projections. Check every expanded corner and actual sample address after upload. Sweep FOV across the far-center transition. Reject a bucket that exposes a border on zoom. |
| B2 | World, 2.3 / H04 | Full draw first, then coarse bounds, then optional M05 distance. Compare accepted IDs to brute intersections including tangents and behind-apex spheres. An uncertain bound admits the caster. Profile the extra arithmetic and survivors per view. |
| B3 | Geometry, 3.1–3.2a | Run the [early Stik screen](gpu-routing.md#raster-first-on-weak-devices) at 3.2a. Run M06 roof pair and translated ribbons before any slope sweep. Test the Stik tire, wire and sleeve through [joint phase translations](math.md#joint-phase-and-local-refinement) and grid rotations at 2°, 5° and 30°. Keep the reference caster list independent of the map. If coverage vanishes, refine the fit or test exact triangle bins on a bounded region. A bin overflow returns to a qualified complete path before use. |
| B4 | Lighting, after B3 | Reproduce M07 with the true common-tap offset. Save coverage class, depth codes, minimum preserved gap, transform error, estimated gradient error and chosen bias. Verify both ends of the feasible interval. Empty interval, uncertain geometry or discontinuity blocks a bias-only fix. |

## C · Spend the raster budget

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| C1 | Aircraft, after B4 and the 3.2a screen | Hold pitch and samples fixed first. Compare the fully padded control and M03 virtual border including centers outside the texture. For each requested tap record logical address, valid owner, lit weight and any fetch. Require the same result for the same represented depths. Only then compare equal-byte layouts with different pitch. |
| C2 | Rendering, 5.1 / 6.1–6.2 | Reproduce the 81 M14 profiles offline. Refit using actual main, magnifier, overlap and reflected receivers. Use conservative bounds or mark empirical coverage. Retain the existing Medium control. Compare the winner with packed and padded backing, including frame overlap, transitions and heap high water. No per-frame size search. |
| C3 | Device team, after C2 | On the weakest supported device try the simplest passing hard or narrow PCF path first. Verify Off and low-memory recovery. Measure CPU scheduling and complete GPU intervals. A quality loss in a different view, exceeded cap or allocation churn rejects the proposed switch. No default changes from synthetic scores. |
| C4 | GPU, optional within 6.2 after C3 | Run [Q39 with and without a block summary](gpu-routing.md#skip-only-proven-constant-comparisons). Start with the existing skips. Validate all substituted bits, then sweep occupancy and kernel size. An 8×8 reduction is a candidate for measured wide kernels only. Reopen on a format, phase, support or driver change. |

## D · Qualify finite sources independently

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| D1 | Lighting, 4.4 / 6.3 | Prove unit, zero and constant-radiance limits. Run [Q38](lighting.md#geometric-horizon) at the geometric and shading horizons separately. Compare [per-lobe integration](lighting.md#one-direct-light-evaluation) to the hard scalar path using M09–M11. Save RGB lobes before tone mapping, geometric visibility, quadrature error and factorization error independently. Keep the cheap hard path available. |
| D2 | Raster, 6.3 after C1 | Compare PCF and PCSS against M04. Change only blocker model or support per trial. Track edge displacement, energy and search saturation. Decline the warp if the blocker plane or denominator is uncertain. |
| D3 | RT, H06–H08 after D1 | Freeze per-direction hits, then test lobe transport with identical masks, then compare sampling with M17. Check both closed-edge hits and mirrored counts before aggregating errors. Keep raw errors separate from any reconstruction. Rotate the strip and vary its width and distance. Retain raster on mixed coverage or tier budget failure. D2 is independent of RT. |

## E · Integrate propeller exposure

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| E1 | Vehicle presentation, 4.5–4.6 | Publish timestamped phase segments with the frame lease. Check strict time order, shutter coverage, holds, reversals, multi-turn signed phases, installation generation and epoch. Missing history uses instantaneous geometry and a reason code. |
| E2 | Lighting and QA, 6.3 after E1 | Compute the M12 prefix integral. Target absolute occupancy error ≤10⁻⁴ for the 16-segment synthetic trajectory against its continuous truth. Check the discrete implementation against the tighter JSON target. Verify joint time occupancy on two overlapping rotors. |
| E3 | Pilot QA, after E2 | Match M13 mean and first harmonic on the synthetic sequence. Test altered frame pacing and shutter length. Report signed bias and maximum error on stable tracks as well as flicker. Score a deliberately softened display mode separately. Preserve physical time and replay state. |

## F · Confirm or roll back

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| F1 | Performance, 6.1–6.3 / H09 | Run the existing paired screens, A/A and quality gates. Reject missing data or a mismatch in required pass inventory. Require separate [display evidence](qualification.md#contact-and-display-acceptance) for a live claim. Explore freely, label the selected candidate and freeze a fresh holdout. |
| F2 | QA, 7.1 / H10 | For a typical ≥5% speed claim use the [fixed confirmation rule](../../research/native-shadows-2026-12-11/math-review.md#m16--confirmation-after-exploration). Propose 13 wins in 18 independent pairs if the design assumes 80% win probability. Preserve the separate device and sustained schedules. A named hitch repair needs direct reproduction and elimination of that hitch. |
| F3 | Release, 7.2 | File a per-device report with the failed mutation, passing evidence, measured headroom, worst crop, selected fallback and reason for each withheld mode. Keep a rejected variant off. Reopen the first failed subphase when geometry, storage layout, driver or lighting assumptions change. |

Each result should carry `case_id, input_hash, variant, reference_measure, units, expected, observed, bound, validity, reason, frame_key, device, build`. A numerical identity, synthetic trajectory, image tolerance and performance screen have different meanings. Never import a JSON double tolerance as a shipping image threshold.
