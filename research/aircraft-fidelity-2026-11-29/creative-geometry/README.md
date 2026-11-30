# C++17 mathematical probe for aircraft detail research

**AS-VF-00-R2 · 30 November 2026.** This standalone program evaluates synthetic mathematical examples used in the [creative aircraft research](../../../docs/research/aircraft-fidelity-2026-11-29/creative-geometry/README.md). It does not load the Corsair, call Godot, render images, measure execution speed, or run on an RTX 3090 or MacBook M1.

## Retained files

| File | Meaning |
| --- | --- |
| [math_probe.cpp](math_probe.cpp) | C++17 source, standard library only; synthetic inputs are explicit |
| [evidence/math-results.json](evidence/math-results.json) | Actual captured stdout of the successful run |
| [evidence/manifest.json](evidence/manifest.json) | Compiler/host/source/output identities, flags, scope and checked conditions |
| [Mathematical derivation](../../../docs/research/aircraft-fidelity-2026-11-29/creative-geometry/math-and-experiments.md) | Domain, proof, uses and important limitations |

## Reproduce from the repository root

```sh
mkdir -p /tmp/openrc-creative-probe
c++ -std=c++17 -O2 -Wall -Wextra -Wpedantic -D_GLIBCXX_ASSERTIONS \
  research/aircraft-fidelity-2026-11-29/creative-geometry/math_probe.cpp \
  -o /tmp/openrc-creative-probe/math_probe
/tmp/openrc-creative-probe/math_probe > /tmp/openrc-creative-probe/math-results.json
python3 -m json.tool /tmp/openrc-creative-probe/math-results.json
sha256sum research/aircraft-fidelity-2026-11-29/creative-geometry/math_probe.cpp \
  research/aircraft-fidelity-2026-11-29/creative-geometry/evidence/math-results.json
```

`_GLIBCXX_ASSERTIONS` enables supported libstdc++ container assertions; it is not a portable requirement of the C++ algorithm. Use the corresponding checked-library mode on another compiler if desired. Floating-point last digits may differ across standard libraries; compare the assertions and numerical tolerance, not only byte equality. The manifest records the retained run, not a promise of identical compiler output on every platform.

## What was calculated

The compiler emitted no diagnostics and the executable returned zero. The retained run checked:

- A derived perspective bound across 117,504 sampled displacement directions, plus an explicit off-axis counterexample to the simpler estimate and rejection when uncertainty reaches the near plane.
- Minimum circular-profile segment counts for eight distance/resolution cases, positive tolerance, and explicit failure to meet an impossible tolerance under a 64-segment cap.
- A three-upgrade allocation example where exact enumeration obtains benefit 18 and greedy obtains 12 within the same capacity of 10 synthetic units.
- Eighteen signed, partial-turn and multirevolution mask integrals against 200,000 midpoint samples per case, with maximum absolute difference about `8.46e-6`; exact full-turn mean and zero-speed cases are checked separately.
- Tiny positive/negative interior, bin-boundary and periodic-seam sweeps. The signed seam example has phase `−1e−16` and sweep `2e−16`, giving exactly 0.5 in the synthetic mask; the reverse crossing also gives 0.5.

The mask contains three repeated eight-bin blade sectors in 240 bins. Examples labelled 12/24/48 **blade passages per second** use 4/8/16 revolutions per second and an illustrative `1/120 s` shutter. These frequencies are distinct. All lengths, angles, masks, costs and benefits are manufactured inputs, not measured aircraft data.

## Interpretation limits

The proof's domain and correspondence assumptions are required; sampling does not establish a universal geometric guarantee. Circular-profile sagitta does not qualify a full 3D curved surface, material or silhouette under arbitrary viewing. Planar mask coverage does not reproduce three-dimensional propeller occlusion, lighting or acceleration exactly. GPU interpolation and float precision require separate testing. The allocation counterexample does not quantify visual benefit in the simulator.

The functions are bounded research examples, not hardened public APIs for arbitrary floating-point magnitudes, invalid scene inputs or production asset admission. No speed or quality improvement, actual memory reduction, target-device result, production shader or native integration is claimed. Numerical review found and corrected small-sweep cancellation and a tiny negative-angle seam bug before these results were retained.
