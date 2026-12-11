# The 55AX coast through zero

[Audit](README.md) · [Original investigation](rotor-stop.md) · [Reference observations](glow.json) · Base `e3ab8902`

## What the original run establishes

All three paths refused attempt 2,210 after fuel exhaustion and engine shutdown on tick 502. The [probe](../../../research/performance/godot-native-2026-12-11/glow_probe.gd#L13-L32) compares paired digests. Two identically truncated flights can pass. Keep that check and require 2,400 accepted ticks independently for the corrected fixture. The modified fuel inventory and fixed controls preclude any estimate of incident frequency. This shared failure belongs in numerical qualification. It supplies no estimate of time lost to Godot.

The [instrumentation](../../../research/performance/godot-native-2026-12-11/glow_probe.gd#L54-L74) targets a narrow reference window. The stored width of 2⁻⁶¹ s is one binary64 spacing at that **local offset**. Printed decimal times do not identify each retained trial uniquely. Preserve the exact bits of both retained offsets, segment and trial IDs, signed stage RPM, four derivatives and endpoint residual in each backend. The old trace alone cannot establish identical native internals.

### A second discontinuity to test

At `h ≈ 0.00220320291309661 s` the [RK4 update](../../../app/physics/integrator.gd#L30-L42) gives an endpoint sensitivity `h Δk₄ / 6` holding the first three stages fixed. Apply this to the [recorded slopes](glow.json).

| Comparison of fourth-stage RPM | Absolute slope difference in RPM/s | Implied endpoint difference in RPM |
| --- | ---: | ---: |
| Zero versus −1.11 × 10⁻¹⁶ | 248.993274206218 | 0.09143045118 |
| +1.11 × 10⁻¹⁶ versus −1.11 × 10⁻¹⁶ | 0.000064546811 | 2.37 × 10⁻⁸ |

The first value accounts for the observed residual jump to printed precision. The second is about **237 times** the 10⁻¹⁰ RPM tolerance. This sensitivity motivates a separate equality-only control. It does not predict the exact residual of a modified trajectory. Both [script coupling](../../../app/physics/glow/flight.gd#L625-L653) and [native coupling](../../../research/native-kernel/src/nk_glow_coupling.hpp#L54-L132) distinguish exact rest from negative trial RPM. The latter samples a 0.001 RPM surrogate. Check the positive-side torque limit in [script](../../../app/physics/glow/two_stroke.gd#L172-L220) and [C++](../../../research/native-kernel/src/nk_glow_source.hpp#L133-L172) before choosing a continuation.

## Fuel sweep and interventions

The [runner](../../../research/performance/godot-native-2026-12-11/stop_sweep.gd) varies the initial fuel state above slot 17 plus unusable fuel, in 1 mg increments, with the same 55AX runway start, ideal model and fuel controls. All stock cases request native ticks. The [51 unique records](stops.csv) combine 33 initial flights and 21 follow-ups. Three stock repeats matched every recorded field. Each trial has a fresh session. They share an engine process within a series.

**17 of 21 stock margins completed 2,400 ticks.** The four refusals below agree with the full script control on the accepted tick count, public fault and event sequence. All rejected attempts leave a positive last accepted shaft speed. Counts of native requests include the final attempt and do not prove it answered.

| Excess mg | Fuel exhausted and engine off | Accepted ticks | Rejected attempt | Last accepted RPM | Rotor stop tick with incoming trial |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 195 | 495 | 2,183 | 2,184 | 0.707420 | 2,184 |
| 200 | 502 | 2,209 | 2,210 | 0.548622 | 2,210 |
| 201 | 504 | 2,214 | 2,215 | 0.747700 | 2,215 |
| 207 | 512 | 2,245 | 2,246 | 0.740912 | 2,246 |

The experiment uses a full reference session for each intervention. After fuel exhaustion and below 4 positive RPM, the probe wraps the existing event definitions, locator and finish routine. It changes only the derivative input copy for a moving start before the first transition. The event surface still sees the actual trial state. A query can affect all coupled derivatives.

| Intervention | Result on the four failing margins | What the result rules out |
| --- | --- | --- |
| Observe the script without changing queries | All four wrapped digests equal their unwrapped script controls. Each locator reports failure to satisfy time and surface residual bounds | The wrapper alone cannot account for recovery |
| Change exact zero only to 10⁻¹² RPM | Exactly one modified query per case. All four still refuse with their original script digests | Special-casing equality alone is insufficient here |
| Query every nonpositive trial at 10⁻¹⁵, 10⁻¹² or 10⁻⁹ RPM | All 12 finish with one rotor stop each, maximal absolute residual below 6.66 × 10⁻¹¹ RPM and widths below 10⁻¹² s | The refusal depends on which side the coupled derivative samples. These tests cannot isolate a single torque term |

**The intervention also changes healthy cases.** At 190 mg the stop moves from 8.99137270991366 to 8.99137271008074 s, about 167 ps, exceeding the locator tolerance despite each solve meeting it. At 210 mg the digest changes too. At 200 mg all three successful perturbations give different flight digests. Thus the experiment cannot qualify an epsilon, cross-backend replay or a physical model. Compare digests only within the same backend and intended contract. The stored prefix excludes the switch attempt. The controls share it within each margin on the script backend.

### Reproduce the sweep

Use the [import and native receipt](measurements.md#run-the-probes) from the checkout root. The verified Linux artifact and headless build are the same as for the first investigation. Expect the data warning for the experimental glow installation. A fast witness uses `-- --short` for 200 mg alone. The reducer below requires both complete series.

```bash
set -eu
LAB=research/performance/godot-native-2026-12-11
OUT=$(mktemp -d)
ENGINE="$(app/get-godot.sh)"
run_sweep() {
  label="$1"
  shift
  XDG_DATA_HOME="$OUT/data-$label" python3 tools/godot/run_checked.py \
    --out-dir "$OUT/$label" --timeout 700 --require-text STOP_SERIES_DONE -- \
    "$ENGINE" --headless --path app --audio-driver Dummy \
    --script "$PWD/$LAB/stop_sweep.gd" "$@" > "$OUT/$label.log" 2>&1
}
run_sweep full
run_sweep edges -- --edges
python3 -B "$LAB/summarize_stops.py" "$OUT/full.log" "$OUT/edges.log" > "$OUT/stops.csv"
```

The [historical validator](../../../research/performance/godot-native-2026-12-11/summarize_stops.py) checks the case matrix, repeats, completion or exact expected refusal, script prefixes, event order, attempt counts, residual and time bounds. Removing a row, duplicating one, replacing a residual with 2 × 10⁻¹⁰ or deleting the completion marker each produced a nonzero exit. This intentionally pins a historical failure. After a fix, introduce a separate all-complete expectation and preserve these records for comparison.

## Proposed implementation contract

1. Bind the incoming regime from each **accepted segment start**. Carry it through the initial derivative, entire trial, subdivisions and locator retries. The existing [script](../../../app/physics/resource_event_step.gd#L199-L251) and [native](../../../research/native-kernel/src/nk_tick.hpp#L876-L926) trial calls provide stage state and time. Use a segment-local adapter to convey provenance. A tick-wide flag can outlive the stop.
2. For nonfiring forward coast, extend the incoming moving law continuously through the trial overshoot. Derive the limit from positive RPM. Verify torque, body reaction, pressure feedback and work across [every stage evaluation](../../../research/native-kernel/src/nk_glow_stage.hpp#L229-L307). Preserve refusal of invalid committed states. Qualify powered rotation separately.
3. Apply [projection](../../../app/physics/glow/flight.gd#L717-L729) once at acceptance. At fixed mass properties verify continuity of center velocity `v + ω × r_CG` and momentum `Iω + axis J Ω` with relative shaft speed Ω in rad/s. Check the energy change separately. Invalidate the derivative and integrate the remainder under the new regime. Cover [rest and breakaway](../../../app/tests/test_glow_flight_physics.gd#L397-L438) and [native refusal boundaries](../../../research/native-kernel/test_glow_rejection_boundaries.cpp#L133-L162).
4. Assert the actual preprojection `surface_residual` and unit. The [transition](../../../app/physics/glow/flight.gd#L330-L336) writes a constant `rpm_residual` of zero. Require exactly one stop, no trial publications, bounded evaluations, rollback on injected failure and unchanged neighboring controls.

### A separate reporting risk

[Script](../../../app/physics/resource_event_step.gd#L113-L177) and [C++](../../../research/native-kernel/src/nk_tick.hpp#L1120-L1179) recheck tied surfaces after each transition. Reports use the priority winner's time and each candidate's own locator width. Two independent unit-slope surfaces separated by about 0.75 ps passed both tolerances while the displacement exceeded the losing surface’s individual width. Test exact, just-inside and just-outside ties with reversed priority. For an unchanged surface and a bracket enclosing its root, `widthᵢ + |offsetᵢ − boundary|` bounds the local displacement to that bracket's root. This excludes integration error and absolute-time rounding. Review the [published field](../../../research/native-kernel/src/nk_kernel.cpp#L4431-L4444) and replay compatibility before changing semantics. The [synthetic counterexample](tie.md) reproduces the distinction independently of the 55AX refusal. Preserve the local-width meaning until the reporting contract is reviewed.

## Independent evidence and falsification

- [CVODE 7.4.0, §3.4.3.13](https://sundials.readthedocs.io/en/v7.4.0/cvode/Usage/index.html) recommends a smooth incoming extension and restart across a discontinuity. [LLNL's example, case B](https://github.com/LLNL/sundials/blob/main/examples/cvode/serial/cvDisc_dns.c) switches the right-hand side at a known break. OpenRC must also locate the break.
- [SciPy brentq, parameters and notes](https://docs.scipy.org/doc/scipy/reference/generated/scipy.optimize.brentq.html) requires continuity and a sign bracket. Its convergence criterion concerns the root coordinate. A locator swap alone leaves the discontinuous evaluation intact.
- Start with `dN/dt = −a − bN` for positive RPM, `a > 0` and `b ≥ 0`, followed by hold. The exact stop time is `log1p(b N₀/a)/b` or `N₀/a` for zero b. Test adjacent representable step sizes around the stop and fourth-stage zero.
- For the coupled case build an offline cross-check following [Dieci and Lopez, §§3–4, equation (4.3)](https://dieci.math.gatech.edu/preps/DieciLopez-Fili6.pdf#page=5). On a strictly slowing segment set `s = −N`, integrate `dx/ds = f/(ds/dt)` and `dt/ds = 1/(ds/dt)` from the incoming side to zero, then refine and compare time and coupled state. Reject this oracle if deceleration approaches zero, rotation restarts or another event intervenes.
