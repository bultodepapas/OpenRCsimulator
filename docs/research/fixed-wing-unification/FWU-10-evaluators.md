# FWU-10/11 · Strip and tail evaluators

[Phase B](../../plans/fixed-wing-physics-unification.md#phase-b--structure) remains open. The [candidate](../../../research/fixed-wing-unification/evaluators.patch) applies to the four source files at `f6d681fe4`. Its [reproduction instructions](../../../research/fixed-wing-unification/README.md#strip-and-tail-evaluators-fwu-1011) require separate projects. The normal application still uses the original evaluators.

## What must agree

- The selector and wing law wrap the control angle before adding station incidence and wrapping again. For deployed flaps, `loads` selects on the clean wing and adds the local flap increment. Comparing that selector with the camber-shifted angle would test the wrong quantity.
- The [test](../../../app/tests/test_strip_evaluators.gd) varies one station's incidence at a time. It uses the force-producing strip angle to predict an interior blend weight on both sides of zero. It also compares both wake reductions against strip diagnostics, including stagnant flow, checks the P-51's six flapped loads and drives the free tail into the blend with held wake.
- The candidate computes the stall weight once for the induced source and the strip. The shared section calculation uses the induced map, ground effect, polar and flap extension in order. Only force evaluation requests drag and the pre-extension lift used by incremental induced drag. The clean flap moment comparison retains its own unshifted map.
- The aerodynamic and swirl paths share free and fixed tail angles. The axial slipstream calculation keeps its pre-added control and incidence offset and zero-gain guard. Reassociating the additions can change rounding. [Sidewash](../../../app/tests/test_slipstream_sidewash.gd) and [swirl](../../../app/tests/test_swirl_optimization.gd) retain separate comparisons.

## Linux qualification, 20–21 December 2026

Headless Godot `4.8.beta2.official.cafc17a19` on Uranio CT603, Linux x86-64. Both snapshots used the [FWU-01 roster](FWU-01-linux-inputs.csv) and the pinned 240 Hz clock. The build used GCC 13.3.0 and the locked native toolchain. The Linux receipt was built in a disposable project with its own Git history. Use the input digests below to identify the candidate.

| Input or result | SHA-256 |
| --- | --- |
| Patch | `46fa49a5020dbfbe3f20c425969e620793e90c2bdb940655e1886b5282789a4c` |
| C++ sources | `2b09e107e9d6de731055191fdd05189931b3c2db96de2c3879789fa69d27c036` |
| Candidate library | `2feb50d7c29ea35fa0213d02200967f83ae31fbb1b33e20ca681c7162f2780a7` |
| Candidate install receipt | `fa07b4317543f070d4877e3f268ce66cd4b7ecc32fec78a44e5739c07a01c45b` |
| Candidate solver | `1e4ee95994bac379ce62344b55823365c7dc72f8c71006553ad440300b5f6070` |
| Ordered `FWU-10 ` lines including the final count, LF | `2a89310ccbce4b358289b0726bfe0caaa9d63e09d99185cee3b966eb1a08f21d` |

Both versions passed 324 strip checks. All 25 per-file fingerprints matched across 128 states each. The 11 candidate checks covered the four golden flights, induced flow, frozen flow and loads, flap aero and offset, swirl optimization, sidewash, spatial continuation, reverse flow, wing polar and MoonRunner. Goldens use the existing tolerances. No golden was re-recorded.

Three separate mutations of the reference on disposable copies triggered 60 failures for reversing selector twist, four for dropping the selector's free-tail elevator term and 64 for perturbing dimensional wake lift.

The complete reference v5 cards for `jensen-das-ugly-stik-60,p51d-mustang-120` compared with zero changes at `--abs 0 --rel 0`. Only `wall_s` differed in the profiles. Stik had 40 valid tests on both sides. P-51 had 39 on both sides. In `stall_cross_controlled` the left case reached the 60 m floor after 8.3 s without recovering. An earlier run with missing imported scenery was discarded. The rerun used the guest's imported scenery cache for both projects, reported some scenery UID fallbacks to text paths and had zero script errors.

The native run used the [installer's verification roster and arguments](../../../research/native-kernel/build.py) with a 960-tick trajectory. All 1,338,895 comparisons across the 19 positive gates matched. The negative control matched 120,544 of 140,729 and failed as required. This leaves the extended CI trajectory outstanding.

| Oracle | Matches | Oracle | Matches |
| --- | ---: | --- | ---: |
| Stage | 140,729 | Trajectory | 21,878 |
| Propeller | 125,705 | Electric propeller terms | 118,637 |
| Electric | 43,659 | Electric stage | 100,638 |
| Liquid | 55,816 | Liquid stage | 213,833 |
| Glow | 49,713 | Glow stage | 85,648 |
| Helicopter | 50,443 | Helicopter stage | 61,589 |
| Weather | 21,809 | Weather stage | 59,612 |
| Wake | 39,245 | Spatial wake | 21,425 |
| Gear | 63,923 | Legacy ground | 14,913 |
| Prescribed stage | 49,680 | | |

The installer accepted all 20 reports. The candidate's installed native session (368 checks), replay (319) and stage (104) passed and reported native coverage.

## Tick cost

The [96 runs](FWU-10-ticks.csv) used one exclusive turn on the Ryzen 5 5500. The shared RTX 3060 Ti reported 0% utilization before the turn. The original installed [FWU-01 library](FWU-01-native-baseline.md#reproduction-inputs) and the guest-built candidate each ran alongside their own reference. Each case used three pairs in baseline-first, candidate-first, baseline-first order. Each run sampled 600 ticks after 120 warm-up ticks, or 480 for the maneuver. The stalled start rotates the initial velocity to 15° and lets the aircraft recover. All runs completed. For each aircraft and case the typed fingerprints matched across projects, backends and repeats, including initial state and accepted events at every boundary.

Times are medians of three run medians in µs per tick, baseline → candidate.

| Aircraft | Backend | Trim | Maneuver | Runway | Stalled start |
| --- | --- | ---: | ---: | ---: | ---: |
| Stik | Native | 102 → 101 | 102 → 103 | 110 → 108 | 104 → 102 |
| Stik | Reference | 1116.5 → 1126 | 1115 → 1121 | 1719 → 1728 | 1118 → 1117 |
| P-51 | Native | 125 → 126 | 124.5 → 125 | 133 → 132 | 125 → 125 |
| P-51 | Reference | 1665 → 1666 | 1653 → 1671.5 | 2365 → 2398 | 1656 → 1654 |

**The cost gate remains open.** Six reference medians and three native medians rose. The largest absolute increase was 33 µs on the P-51 reference runway, about 1.4%. Three pairs cannot resolve small changes against host variation. Investigate the additional reference section buffer and repeat with matched builds before claiming no regression.

## Promotion boundary

Require the remaining platform and performance evidence before adopting the sources. Renew the [publication fixture](../release-readiness/PT1-CI-00/publication-fwu-2026-12-19.md) with exact Linux and Windows captures, the [companion profile](../../../tools/companions/rebind.py) against its retained tapes and the MoonRunner terminal rows against the rebuilt native identity. Check D11g provenance and the remaining [source consumers](2026-12-16-fleet-audit.md#regression-exposure). Retain the original replay environment. These software checks establish no new physical or pilot acceptance.
