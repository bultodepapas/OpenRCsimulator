# How to read a time bound when two events share a timestamp

[NK-6d review](math-review.md) · [Probe](../../../research/performance/godot-native-2026-12-11/tie_probe.gd) · GDScript at `e3ab8902` · Linux x86-64 · Godot 4.8.beta2.official.cafc17a19

In **8 of 40 synthetic reports**, the difference between the published time and the event's exact root exceeded `time_error_bound_s`. All 20 calls committed both events exactly once. All residuals and individual locator widths passed their existing tolerances. This is a warning about how to interpret the metadata. It establishes neither a lost event nor a cause of the 55AX refusal.

## Experiment

Call [ResourceStep.advance](../../../app/physics/resource_event_step.gd#L17-L23) over [0, 1] seconds with zero derivatives and two falling surfaces `target − t`. Each transition increments its own flag, disabling only that event. Root A is exactly 0.5 s. Root B is A plus a whole number of binary64 spacings above A, each `u = 2⁻⁵³ s`. Both roots are exactly representable. The default surface tolerance is 100 ps on these time surfaces. The tie threshold is 1 ps. No state integration error enters either surface.

Run each separation with A or B preferred and both declaration orders. Reversing declaration order gave identical report rows in all ten pairs. The existing [resource suite](../../../app/tests/test_resource_event_step.gd#L223-L240) passed 90 checks. Its [near-tie helper](../../../app/tests/test_resource_event_step.gd#L280-L288) uses a tighter 10⁻²² s tolerance and checks ordering.

| Gap in u | Gap in ps | Published time policy | Reports outside own width |
| ---: | ---: | --- | ---: |
| 0 | 0 | Same root | 0 / 8 |
| 2,048 | 0.227374 | Both at preferred root | 0 / 8 |
| 6,755 | 0.749956 | Both at preferred root | 4 / 8 |
| 9,007 | 0.999978 | Both at preferred root | 4 / 8 |
| 9,008 | 1.000089 | Each at its own root | 0 / 8 |

At 9,007 u, preferring A reports B early by 9,007 u against a width of 4,504 u. Preferring B reports A late by 9,007 u against 4,503.5 u. These are paired deterministic controls, unsuitable for estimating fleet prevalence.

## Decision for migration

The [locator](../../../app/physics/resource_event_step.gd#L280-L290) records `hi − lo`. The [tie policy](../../../app/physics/resource_event_step.gd#L119-L174) publishes one boundary and preserves each individual width. [C++](../../../research/native-kernel/src/nk_tick.hpp#L1133-L1179) follows that assignment and [the bridge](../../../research/native-kernel/src/nk_kernel.cpp#L4431-L4444) exports the field. The [standalone C++ test](#standalone-c-control) below exercises native state surfaces directly.

Retain local bracket semantics and document them for resource events, consistent with the [battery precedent](../propulsion/EL2a-P2/README.md#L13). If consumers need timestamp accuracy, log the signed shift from each located offset to the shared boundary separately. Check the production bridge and replay compatibility before changing published fields. Do not adjust event priorities or global tolerances to remove a reporting discrepancy.

## Reproduce

Run from the root after [initial import](../../TOOLS.md#developer-setup) on a standalone Linux host.

```bash
OUT=$(mktemp -d)
export XDG_DATA_HOME="$OUT/data"
python3 -B tools/godot/run_checked.py --out-dir "$OUT/checks" --timeout 30 --require-text TIE_DONE --warnings-as-errors \
  -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/godot-native-2026-12-11/tie_probe.gd"
```

Each `TIE_PAIR` row lists event ID, published offset from A, signed error relative to its own root and width, all numerical entries in units of u. `TIE_DONE cases=20 reports=40 outside_width=8` confirms reproduction of the historical behavior. For the control replace the script argument with `res://tests/test_resource_event_step.gd` and the marker with `"checks, 0 failed"`.

## Standalone C++ control

The [native probe](../../../research/performance/godot-native-2026-12-11/tie_native.cpp) calls the unmodified [resource_advance](../../../research/native-kernel/src/nk_tick.hpp#L1043-L1048) with the built-in [RotorStop and MainTankUnusable surfaces](../../../research/native-kernel/src/nk_tick.hpp#L823-L848). A starts at 0.5 RPM and falls at 1 RPM/s. B starts at `0.5 + gap × u` kg and falls at 1 kg/s with zero reserve and line inventory. Synthetic callbacks stop each rate independently upon projection. The [stock priority](../../../app/physics/glow/flight.gd#L326-L342) prefers A. Its reversal is a control.

Each build reproduced **8 of 40** displacements outside the reported width in 20 solves. All 20 displayed report rows across the ten order pairs matched the script probe exactly on ID, timestamp offset, signed error and width. The final C++ column is the signed residual divided by the magnitude of the active slope, expressed in u. It equaled the negative signed time error here. [RK4](../../../research/native-kernel/src/nk_tick.hpp#L192-L195) evaluates `(dt / 6) × (−6)` for these rates. The probe checks time and residual separately with rounding allowances of 1 u and 2 u on this fixture. No allowance is added when comparing the measured displacement to the width.

GCC 14.2.0 on Linux x86-64 produced identical standard output in optimized and UBSan runs. Both exited zero with no sanitizer diagnostics. This exercises the native solver directly. The [locked Linux compiler](../../../research/native-kernel/toolchain-lock.json#L40-L47) is 13.3.0. Extension loading, Godot dictionary conversion, real flight dynamics and replay remain outside this check.

Run in Bash at the repository root. Both executables must emit `TIE_NATIVE_DONE cases=20 reports=40 outside_width=8`.

```bash
set -eu
OUT=$(mktemp -d)
SRC=research/performance/godot-native-2026-12-11/tie_native.cpp
FLAGS=(-std=c++17 -Wall -Wextra -Werror -fno-fast-math -ffp-contract=off -Iresearch/native-kernel/src)
g++ "${FLAGS[@]}" -O3 "$SRC" -o "$OUT/tie"
g++ "${FLAGS[@]}" -O1 -g -fsanitize=undefined -fno-sanitize-recover=all "$SRC" -o "$OUT/tie-ubsan"
"$OUT/tie" > "$OUT/optimized"
"$OUT/tie-ubsan" > "$OUT/sanitized"
cmp "$OUT/optimized" "$OUT/sanitized"
cat "$OUT/optimized"
```
