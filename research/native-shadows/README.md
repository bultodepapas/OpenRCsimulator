# Native shadow reference tests

VQ-04b-S03/S05/S07 · Standalone C++20 experiment · 11 December 2026

Run from the repository root on a Linux development machine. The [single source](reference.cpp) needs only the standard library. No editor, renderer, assets or network. The executable returns nonzero on the first failed check, including release builds with assertions disabled.

```sh
set -eu
work="$(mktemp -d)"
g++ -std=c++20 -Wall -Wextra -Wpedantic -Werror -ffp-contract=off \
  -O2 -DNDEBUG research/native-shadows/reference.cpp -o "$work/reference"
"$work/reference"
g++ -std=c++20 -Wall -Wextra -Wpedantic -Werror -ffp-contract=off \
  -O1 -g -fsanitize=undefined,address -fno-omit-frame-pointer \
  -fno-sanitize-recover=all -no-pie research/native-shadows/reference.cpp -o "$work/sanitized"
ASAN_OPTIONS=detect_leaks=0 "$work/sanitized"
```

## Observed results

Linux x86-64, GCC 14.2.0, against the proposed file on base `48326b906b0185e9877164d4a326e35c3b503e7b`. Both commands above passed **59,239 individual checks** across four groups. The count includes loop iterations, not independent scenarios. LeakSanitizer could not initialize under tracing in this host. The second command retains address and undefined-behavior checks but supplies no leak verdict.

| Group | Result and interpretation |
| --- | --- |
| Splits and snap | 1–4 cascades, three distances, four blend factors. Integer light-plane steps and bounded support across 385 positions for each radius, side and guard combination. A half-texel counterexample defeats the unpadded fit. |
| Filtering | All 64 binary six-sample rows × 257 subtexel phases. Maximum difference between direct and paired 1-D PCF was 1.11×10⁻¹⁶ in double precision. Complementary blockers give 0 joint visibility, 0.25 after multiplying independent means and 0.5 after taking their minimum. The two-moment bound admits 0.39024 for a blocked case. |
| Section through a wing | Ray intersections vs 256²/512² caster-only depth cross-sections at six elevations and four receiver heights. Separated-plane matches exclude the analytical half-texel edge band. At 5° and 20 m height the bounded 12° cue differs by 134.50844 m. A 3 m map has 0.13446/0.06723 m ground pitch. An empty texel stays lit downstream. Two deliberately wrong near-contact comparisons flip to the expected result with the horizontal plane correction. |
| Sun and energy | A 0.53° diameter gives 0.04625155 m radius at 10 m along the light. At 41 edge offsets, 256×256 uniform slope-disc strata agree with the circular-segment integral to 0.00014047 maximum absolute error. Zero beam, disabled occlusion and linear energy scaling pass. |

The 2-D wing section samples a horizontal segment and horizontal receivers. The correction uses a tiny double-precision test tolerance. It does not calibrate D16 or D32F bias. The independent disc check assumes a uniform projected disc. The paired-kernel check uses a constant depth reference. No result establishes 3-D raster correctness, device filtering, visual quality, pilot acceptance, hardware timing or production integration.
