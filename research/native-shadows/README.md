# Native shadow reference tests

VQ-04b-S03/S05/S07 · Standalone C++20 experiment · 11 December 2026

For the recorded flight, use the [Stik circuit tape](stik-circuit-2026-12-16.txt.gz) with the [replay instructions and failing angles](../../docs/research/native-shadows-2026-12-16/README.md#replay-inputs).

## Club pilot commands

The [station replay](../../native/README.md#club-pilot-station) reads [two approaches](stik-finals-2026-12-16.bin.gz) from the [Club crosswind finals](../one-engine/stik/README.md#club-crosswind-finals). Each block has 3,300 little-endian binary64 tuples of roll, pitch, yaw and throttle. East precedes west. No states, poses or images are stored. The 211,200 uncompressed bytes have SHA-256 `541b6294245c532813e681ca02a94b3c30c27ec2b459d6eb8e42c2aecdecde4d`.

Rebuild from the two Linux reference files in `$work` at the repository root.

```sh
PYTHONPATH=research/one-engine/stik python3 -B - "$work" <<'PYTHON'
from pathlib import Path
import gzip, sys
from verify import AXES
from verify_final import tape
commands = b"".join(AXES.pack(*map(float, row.split()[1:]))
                    for heading in ("east", "west")
                    for row in tape(Path(sys.argv[1])/f"final-{heading}.bin")[0])
Path("research/native-shadows/stik-finals-2026-12-16.bin.gz").write_bytes(gzip.compress(commands, mtime=0))
PYTHON
```

16 December 2026 · Linux matched 6,600 steps and 2,760 restored steps exactly. The Mac used command playback. Its state first differed from Linux at tick 5. Both reproduced first positive travel for left, right and nose wheels at ticks 2160/2163/2209 east and 2166/2163/2211 west.

## Mathematical controls

The separate [M01–M17 data](math-vectors.json) and [derivations](../../docs/research/native-shadows-2026-12-11/math-review.md) are test inputs and binary64 targets for [C++ coverage](../../docs/plans/native-shadows/math.md#numerical-gates-af). This mathematical pass used a separate numerical environment. The C++ probes include a strict M01 address case and an M17 strip calculation. The Python harness checks the clean hybrid output against the five M17 profile rows in the JSON. The [standalone C++ suite](../../native/README.md#build-and-run) now checks all 17 rows against the frozen data. Platform and device comparisons remain open.

**Current expectation and latest check.** The [13 December production-techniques run](#production-techniques-on-13-december-2026) defines the current expected result: eleven executables per configuration, 124 rejected C++ faults, one harmless control and 204,800 integer cases. Older dated sections below keep their own counts. On 15 December 2026 at `e7c562aec` all eleven programs built with `-Werror` and passed in the release configuration with GCC 13.3 on Linux x86-64. `order.py` passed 204,800 cases. The sanitized configuration and `mutations.py` were not rerun.

Run from the repository root on a Linux development machine. The [mathematical reference](reference.cpp), [adversarial fixtures](adversarial.cpp), [gear and mesh intake](intake.cpp), [receiver cases](receivers.cpp), [hybrid contracts](hybrid.cpp), [ownership handoff](handoff.cpp), [Stik flex](stik.cpp), [finite sunlight](grazing.cpp), [block depth ranges](tiles.cpp), [grid and source motion](footprint.cpp) and [solar chords](chords.cpp) use only the C++ standard library. No editor, renderer, assets or network. Each executable returns nonzero on the first failed check, including release builds with assertions disabled.

```bash
set -eu
work="$(mktemp -d)"
g++ -std=c++20 -Wall -Wextra -Wpedantic -Werror -ffp-contract=off \
  -O2 -DNDEBUG research/native-shadows/reference.cpp -o "$work/reference"
"$work/reference"
g++ -std=c++20 -Wall -Wextra -Wpedantic -Werror -ffp-contract=off \
  -O1 -g -fsanitize=undefined,address -fno-omit-frame-pointer \
  -fno-sanitize-recover=all -no-pie research/native-shadows/reference.cpp -o "$work/sanitized"
ASAN_OPTIONS=detect_leaks=0 "$work/sanitized"
# Additional adversarial, geometry and receiver checks.
for mode in release sanitized; do
  flags=(-O2 -DNDEBUG)
  if [ "$mode" = sanitized ]; then
    flags=(-O1 -g -fsanitize=undefined,address -fno-omit-frame-pointer -fno-sanitize-recover=all -no-pie)
  fi
  for test in adversarial intake receivers hybrid handoff stik grazing tiles footprint chords; do
    g++ -std=c++20 -Wall -Wextra -Wpedantic -Werror -ffp-contract=off "${flags[@]}" \
      "research/native-shadows/$test.cpp" -o "$work/$test-$mode"
    ASAN_OPTIONS=detect_leaks=0 "$work/$test-$mode"
  done
done
# Exact four-tap ordering and logical reads. Python 3, standard library.
python3 research/native-shadows/order.py
# Optional test instrumentation. Requires Python 3 and a GCC-compatible CXX.
python3 research/native-shadows/mutations.py
```

### Production techniques on 13 December 2026

[Results and assumptions](../../docs/research/native-shadows-2026-12-11/production-techniques.md#sampling-and-motion) cover the two additional C++ programs and [order.py](order.py). Expect eleven successful executables in each configuration, 124 rejected C++ faults, one harmless control and 204,800 separate integer cases. These are offline comparisons. The Python script counts logical point reads in hypothetical groups of 32 lanes. It uses no driver or GPU.

### Field review on 13 December 2026

This earlier review covered the first nine executables. The [review and formulas](../../docs/research/native-shadows-2026-12-11/field-review.md) include the exact compiler scope, failure controls and counts. The two new experiments extend the gates independently of the M01–M17 JSON.

- `grazing.cpp` compares a boundary integral with slope-space quadrature. Its domain is a uniform solar cap, coplanar normal directions, a straight edge or interval and constant diffuse response. Keep it in binary64.
- `tiles.cpp` checks min/max classification for integer D16 codes with a reserved clear value. It counts logical reads on three synthetic maps, including a deliberately unfavorable checkerboard. The standalone trial still needs packed transforms, mixed map pitches, actual GPU execution and flight data.

<a id="current-landing-review-on-12-december-2026-utc"></a>

### Landing review on 12 December 2026 UTC

The [follow-up review](../../docs/research/native-shadows-2026-12-11/landing-review.md) covers the new gear markers, joint phase sweep, wire section, fixed primary surfaces, flex binding, event payloads and signed motion. Run the block above. On that revision all seven programs passed release and ASan/UBSan with GCC 14.2.0 on Linux x86-64. Leak checks were disabled. All 91 deliberately broken versions failed for the expected reason. The harmless permutation passed. The 87,021 counter belongs to reference.cpp only.

The markers use millimetres and the authored visual recipe. The wire and ellipse tests isolate a sampling effect. Neither reconstructs the full shaded Stik. The lease and replay checks use one writer, two slots and a tiny journal. They cannot prove thread safety. The handoff checks geometry identity and effective mask tokens supplied to it. A real BLAS and actual GPU reads still need verification. The following sections are historical results at their respective revisions.

### Independent challenge on 12 December 2026 UTC

The [review decisions](../../docs/research/native-shadows-2026-12-11/good-enemy.md) and [reproduction](../../docs/research/native-shadows-2026-12-11/good-enemy.md#what-was-reproduced) describe the revised suite. Run the block above. GCC 14.2.0 on Linux x86-64 passed all six release and ASan/UBSan executables with leak checks disabled. That reference reported **87,021 checks** including loop iterations. That harness rejected **63 faulty variants** with their named diagnostic and accepted the harmless phase reversal. Results below retain their historical dates.

- The fit checks integer point addresses at both boundaries and retains the excluded upper-address example. A one-dimensional crop and slope test exposes missing hard-fetch support. Complete GPU addresses and physical aliasing remain separate tests.
- The event model covers a two-entry snapshot ring, a two-event recovery window, held redraws, checkpoint recovery, stale epochs and conflicting payloads. Display sequences exercise distinct, repeated, alternating and late render IDs. Neither model runs a live queue or measures a monitor.
- The handoff control rejects absent ordering, stale geometry bindings, swapped ranges, multiple-surface loss and cross-world or slot-generation reuse. It assumes the recorded build provenance is trustworthy. Actual descriptor verification and GPU consumer evidence remain open.
- The soft and hard RT gates require a split backup. All five M17 profiles pass the JSON comparison. The 37-ray midpoint is exactly zero. The visibility controls include a field occluder hiding the actor at partial fade.

### Earlier integration check on 12 December 2026 UTC

The [handoff oracle](handoff.cpp) tests one admitted, nonempty domain with independent expected membership, pose and material revisions, device, epoch, scene, operation, render sequence, view, light, domain and sample-pattern identity. It rejects a field-only TLAS, missing hinge, duplicated primitive, pending rebuild, dropped batch item and unordered consumption. Test the exact batch boundary at 4,095/4,096/4,097 items. This fixture models a coverage decision. It never reads an actual acceleration structure.

All six executables passed in both configurations on Linux with GCC 14.2.0. The expanded fault harness rejected 36 changes including six new handoff faults. The reversed iteration control passed. See [verification scope](../../docs/research/native-shadows-2026-12-11/upstream.md#native-checks-on-this-revision).

## Observed results

Linux x86-64, GCC 14.2.0, against the proposed file on base `48326b906b0185e9877164d4a326e35c3b503e7b`. The revised reference passed **59,253 individual checks** across four groups in release and ASan/UBSan builds. Both builds of the separate adversarial fixtures also passed. The count includes loop iterations, not independent scenarios. LeakSanitizer could not initialize under tracing in this host. The sanitized builds retain address and undefined-behavior checks but supply no leak verdict.

| Group | Result and interpretation |
| --- | --- |
| Splits and snap | 1–4 cascades, three distances, four blend factors. Integer light-plane steps and bounded support across 385 positions for each radius, side and guard combination. A half-texel counterexample defeats the unpadded fit. |
| Filtering | All 64 binary six-sample rows × 257 subtexel phases. Maximum difference between direct and paired 1-D PCF was 1.11×10⁻¹⁶ in double precision. Complementary blockers give 0 joint visibility, 0.25 after multiplying independent means and 0.5 after taking their minimum. The two-moment bound admits 0.39024 for a blocked case. |
| Section through a wing | Ray intersections vs 256²/512² caster-only depth cross-sections at six elevations and four receiver heights. Separated-plane matches exclude the analytical half-texel edge band. At 5° and 20 m height the bounded 12° cue differs by 134.50844 m. A 3 m map has 0.13446/0.06723 m ground pitch. An empty texel stays lit downstream. Two deliberately wrong near-contact comparisons flip to the expected result with the horizontal plane correction. |
| Sun and energy | A 0.53° diameter gives 0.04625155 m radius at 10 m along the light. At 41 edge offsets, 256×256 uniform slope-disc strata agree with the circular-segment integral to 0.00014047 maximum absolute error. Zero beam, disabled occlusion and linear energy scaling pass. |

## Additional CPU results from the internal review

The [internal investigations](../../docs/research/native-shadows-2026-12-11/internal.md) identify the upstream source revisions and limitations. Linux x86-64 GCC 14.2.0, release and ASan/UBSan with leak detection disabled. These fixtures have no renderer dependency.

| Case | Result and boundary |
| --- | --- |
| I03 · right main gear | Four authored P-51 positions in the permanent fixture. A temporary full sweep replaced the four samples with all 129 right-contact triples, permuted from (aft,right,up) to (right,up,aft), at extension i/128. All were within 10 µm. Projected center differences for a frozen wheel at half and full retraction were 0.864965 and 3.314514 m under a synthetic 5° ray. No image or tire contact was measured. |
| I05 · rendered receiver | A 5 cm wave with 8 m wavelength at a crest centered on an edge. Projecting the smooth crest instead of the triangle midpoint changes the flat-plane intercept at 5° by 10.98, 43.50 and 167.39 mm for 0.5, 1 and 2 m edges. These are constructed sections. |
| I12 · list topology | Three invalid per-surface lists passed a merged-only check. Local validation rejected all three. A mixed indexed quad and unindexed triangle retained the expected nine indices. Explicit removal, empty replacement and removal-with-data gave distinct results. |
| I12 · rejection and bias | A sheared box defeats the positive diagonal plus slack. The conservative enclosure contains all eight corners. A 20 mm gap distinguishes a 16 mm and 46 mm ray offset. The 1 µm reference epsilon is synthetic and does not specify production bias. |

The 11 December fault harness passed in that run. It covers the 11 historical faults below plus ten geometry and receiver mutations and nine hybrid routing faults. It disables pivot rotation, compression and local validation, permits unsafe removal, substitutes a mean plane or smooth crest, changes shore fade or angle units, drops affine coverage and moves the ray origin by eye distance. The hybrid mutations bypass backend, pose or field checks, omit pending memory, ignore a second strip or fade the aircraft incorrectly. They also force an inclusive depth map, a partially available aircraft or unauthorized field RT. Require all 30 faulty variants to fail with their own diagnostic and the harmless control to pass. Historical `--original` mode tests only the old numerical source.

## Hybrid routing and visibility

[hybrid.cpp](hybrid.cpp) ran with the same release and sanitized builds. [H01–H10](../../docs/plans/native-shadows/gpu-routing.md) define what a device implementation still has to demonstrate.

- 2,359,296 input tuples cover all combinations of 12 boolean gates, three base modes, three explicit requests including a lab-only union route, hard/soft and five domain bits. Only 13 combinations in the revised truth table select an RT estimator, comprising eight hard pairs, four clear-field actor cases and one union experiment. The previous table allowed five additional soft selections without a split backup. Counts reflect the synthetic input enumeration, never an activation rate. The capacity tests include equality, one byte over and overflow.
- 327,680 joint visibility checks cover every pair of eight-bit masks at five world fades. A hidden second strip changes the four-direction reference from 0.5 to 0 with identical central depth. An unfiltered 16-direction estimator cannot reach 0.02 mean absolute error on the specified thin-strip crop. Its best pointwise error there is at least 0.026874.
- The resolver assumes validated boolean facts. It tests no capability discovery, real shader, lifetime, driver or measured speed.

## What the independent attacks changed

[Mutations](mutations.py) compiles private temporary copies. One fault is injected at a time. A compiler error, timeout, missing mutation anchor or unexpected failure reason fails the harness. The unmodified source and a benign reversal of subpixel iteration order must both pass.

| Mutation family | Original at 29b5e52 | Revised control |
| --- | --- | --- |
| All-linear splits and ties-to-even snapping | Both escaped | Quarter split for n=1, f=81, λ=.75 must be 7.5. Positive and negative exact ties round outward. |
| Changed kernel with the same sum | Escaped both implementations sharing the array | Independent unit impulses at phase ¼ must return 1/16 and 5/16. |
| Extra 1 mm bias | Escaped the original 5° gap | Repeat contact at 5°, 45° and 89° with a 20 µm gap in the ideal double model. This is a mathematical sensitivity test. |
| Squared fade and forced binary visibility | Both escaped | Under half strength and quarter visibility, a unit beam must return 5/8. |
| Snap to origin, wrong roof height, absent slope correction, squared transmission and doubled radius | All five rejected | Retain rejection with named diagnostics. |

The original reference rejected 5 of 11 injected faults. The revised numerical reference rejected all 11. The combined run also tests geometry, receivers and hybrid routing. The control that merely reverses sample iteration passed both versions. To reproduce the original blind spots in a checkout with history, write `git show 29b5e52:research/native-shadows/reference.cpp` to a temporary file and pass that path via `python3 research/native-shadows/mutations.py --original PATH`. This historical mode checks for the six known escapes and the earlier snap diagnostic. It never qualifies a revised source.

The second executable tests a different level. It exposes a path-dependent hard-shadow sample (+0.5 vs −0.392586 pitch), a 45° rotated nearest-sample footprint (47.54 vs 33.61 mm), two independently rotated image stores across a lost present, 16 fixed-wing settings with and without a beam, and the original wreck handoff's pool-order dependency. The hybrid test enumerated 110 of 256 four-direction pairs and 52,670 of 65,536 eight-direction pairs where taking the lesser mean differs from joint visibility. It also exercises nested and complementary half-masks at 16 directions. Those counts characterize the enumerated masks only. The layer test models one ordered queue. The wreck test reproduces the handoff arithmetic with two constructed fragments. These are contract models, not executions of a device driver or the current game.

The 2-D wing section samples a horizontal segment and horizontal receivers. The correction uses a tiny double-precision test tolerance. It does not calibrate D16 or D32F bias. The independent disc check assumes a uniform projected disc. The paired-kernel check uses a constant depth reference. No result establishes 3-D raster correctness, device filtering, visual quality, pilot acceptance, hardware timing or production integration.
