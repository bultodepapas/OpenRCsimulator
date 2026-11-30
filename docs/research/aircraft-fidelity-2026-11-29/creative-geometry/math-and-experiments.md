# Mathematical models and combined experiments

**AS-VF-00-R2 · 30 November 2026.** These models guide candidate preparation and experiment design. The [C++17 probe](../../../../research/aircraft-fidelity-2026-11-29/creative-geometry/README.md) evaluates synthetic instances; the [studies](studies.md) provide the external implementation and research references. Rendered quality, hardware cost and semantic correctness require independent evidence.

## 1. Convert geometric error into a conservative pixel bound

For output image height `H` and vertical field of view `α`, the focal scale is

$$
f_y=\frac{H}{2\tan(\alpha/2)}.
$$

This derivation assumes an ordinary rectilinear perspective projection with diagonal pixel focal scales. Use its actual `f_x` and `f_y`, including aspect, field-of-view and viewport changes; a fixed principal-point offset cancels between corresponding points. Projection skew, nonlinear lens distortion and post-projection warps require a separate bound or validation. Let a camera-space reference point be `p=(x,y,z)` with **positive forward** depth `z`. Godot's signed view-space Z must be converted consistently. Let the displacement to its corresponding candidate point be `d`, with Euclidean norm at most `δ`. If `z−δ` is beyond the actual near plane, perspective projection gives

$$
\Delta u=\frac{f_x(z d_x-x d_z)}{z(z+d_z)},\qquad
\Delta v=\frac{f_y(z d_y-y d_z)}{z(z+d_z)}.
$$

The numerator without focal scaling is the matrix

$$
A=\begin{bmatrix}z&0&-x\\0&z&-y\end{bmatrix},\qquad
AA^T=z^2I+\begin{bmatrix}x\\y\end{bmatrix}\begin{bmatrix}x&y\end{bmatrix}.
$$

Its spectral norm is `sqrt(z²+x²+y²)`. Bounding the denominator from below therefore yields

$$
\boxed{\lVert\Delta\mathbf{p}_{px}\rVert_2
\leq
\frac{\max(f_x,f_y)\,\delta\,\sqrt{z^2+x^2+y^2}}
{z(z-\delta)}}.
$$

For an entire rigid part, use a certified displacement bound, conservative minimum depth `z_min`, and maximum off-axis radius `r_max=sqrt(x²+y²)` over its relevant geometry. The expression increases with radius and decreases with positive depth above `δ`, so substituting those extrema is conservative. If the displacement certificate is in local coordinates, first multiply it by the spectral norm of the complete local-to-camera linear transform, including nonuniform scale. Rotation alone preserves length; general scale does not.

If `z_min−δ` reaches the near plane, the bound is unavailable. Retain the full representation or use a separately validated clipping-aware method. Sampled vertices, a simplifier's optimization score and a handful of screenshots are not certified whole-surface correspondence bounds. Even a valid bound controls **corresponding-point displacement**, not visibility changes, silhouette topology, shadows, surface normals or pilot recognition. Those need their own checks.

The usual approximation `fδ/z` is useful for intuition close to the optical axis and at small relative error. It is not a general acceptance bound. In the executed example, `H=1080`, `α=60°`, `p=(10,0,10)` m and `δ=0.01` m. Displacing along `(1,0,−1)/sqrt(2)` gives **1.323660 px**, while the approximation predicts **0.935307 px**. The conservative expression gives **1.324049 px**. This point is within a 1920×1080 view at that FOV; the example is not an off-screen pathology. [Raw results](../../../../research/aircraft-fidelity-2026-11-29/creative-geometry/evidence/math-results.json).

## 2. Spend segments according to curvature and distance

For a circular profile of radius `R`, a regular inscribed `n`-gon has maximum radial error

$$
s=R\left(1-\cos\frac{\pi}{n}\right)
=2R\sin^2\frac{\pi}{2n}.
$$

The second expression is numerically stable for small angles. For a **front-parallel profile at constant depth** `z` and equal pixel focal scales `f_x=f_y=f`, as in the probe, its projected error is exactly `fs/z`. If the scales differ, using `f=max(f_x,f_y)` gives a conservative bound; the resulting count is sufficient, not necessarily minimal. Given positive tolerance `τ`, define `q=τz/(fR)`. If `q≥0.5`, three sides already satisfy this geometric condition. Otherwise a candidate minimum under the equal-scale assumptions is

$$
n=\left\lceil\frac{\pi}{2\arcsin\sqrt{q/2}}\right\rceil,
$$

with `n≥3`, then verify the error after rounding. A finite cap must report an unmet tolerance if it cannot satisfy the request. Zero tolerance admits no finite exact polygon and must not silently produce a purportedly perfect mesh.

Executed example: `R=0.1 m`, `α=60°`, `τ=0.25 px`.

| Distance | Sides at 1080 px image height | Sides at 1600 px image height |
| --- | ---: | ---: |
| 0.5 m | 61 | 74 |
| 2 m | 31 | 37 |
| 10 m | 14 | 17 |
| 50 m | 7 | 8 |

These are mathematical profile counts, not a proposed aircraft's complete triangle counts. The higher pixel density requires more segments at the same distance. At oblique angles or on a tube with varying depth, use the more general projection bound and rendered verification. A smooth normal field can hide faceting in lighting but cannot repair a polygonal silhouette.

For a swept cable or spring, use

$$
S(t,\phi)=c(t)+r(t)\bigl(N(t)\cos\phi+B(t)\sin\phi\bigr).
$$

Transport the frame along the centerline to avoid unstable choices at straight sections or inflections. The local centerline chord estimate `κℓ²/8` is an approximation for short, nearly circular arcs; changing curvature, radius and twist need additional subdivision or an independent deviation check. N02 supplies concrete C++ references. Prebuild a small number of verified tiers and retain attachment endpoints; benchmark fixed-topology region updates before introducing topology changes during flight.

## 3. Integrate the propeller's exposure

For one radial ring, let `M(θ)` be a periodic angular coverage mask and `F` its continuous antiderivative, extended over full turns. Under uniform signed angular velocity `ω`, exposure time `T` and sweep `Δ=ωT`, the trailing-shutter average in the **current rotating disc frame** is

$$
A(\theta_{local},\Delta)=
\frac{F(\theta_{local}+\Delta)-F(\theta_{local})}{\Delta}.
$$

The existing disc copies the propeller's world transform. Its local angle already includes that rotation, so subtracting the current propeller phase again is wrong. For a nonrotating reference frame and start phase `φ0`, the equivalent numerator is `F(θ−φ0)−F(θ−φ0−Δ)`. The [existing implementation](https://github.com/bultodepapas/OpenRCsimulator/blob/a3706c1ddce787ec2fb107e0aea30c14a8d58d3a/app/render/propeller_blur.gd) owns the current mask, transforms and lifecycle.

The mask may be piecewise constant in its 240 angular bins; the prefix sum is then linearly interpolated within each bin. Full integer turns produce the same ring mean as the current full-revolution disc. At zero sweep use the instantaneous mask or the original blade mesh; at tiny nonzero sweep integrate the local bin or bin boundary directly to avoid subtracting nearly identical prefix values. Retain a signed remainder near zero: mapping `−1e−16` into `[0,240)` can round to 240 and lose both the bin index and seam distance. The probe exercises both signed seam crossings explicitly.

OpenRC's transition is defined in **blade passages per second**, `blade_count × abs(RPM)/60`, not revolutions per second. The synthetic three-blade examples at 12, 24 and 48 passages/s correspond to 4, 8 and 16 rev/s. At a shutter duration of `1/120 s`, an example bin can have coverage 1, 0.5 or 0.25 rather than its full-revolution mean 0.1. This demonstrates phase dependence; it does not prescribe the artistic shutter or show that the current blur looks wrong.

For continuously changing RPM, partition time into intervals, integrate each interval with its own phase and speed, and weight by interval duration. This is a piecewise constant-speed approximation whose error must be convergence-tested; total angle alone does not encode time spent at each orientation. The planar-mask integral also omits blade thickness, varying illumination and 3D occlusion. Validate against a converged 3D shutter reference, including edge-on views and hub intersections.

The retained C++ probe compares 18 synthetic cases to 200,000 midpoint samples per case; maximum absolute coverage difference is approximately `8.46e-6`. It additionally exercises zero/reverse motion, full turns and tiny signed boundary/seam crossings. GPU texture interpolation, precision, filtering and synchronization are **not** tested by this CPU result. C++ can prepare prefix data once; runtime fragment evaluation belongs in the GPU shader.

## 4. Allocate detail globally, then measure the complete candidate

Let `x_ik` select one representation `k` for semantic part `i`, and `y_jm` select a resident texture level `m` for unique texture `j`. An offline surrogate is

$$
\min_{x,y}D(x,y)\quad\text{subject to}\quad
\sum_kx_{ik}=1,\quad\sum_my_{jm}=1,
\quad G(x)+\sum_jT_j(y_j)\leq B.
$$

Include hard compatibility and semantic predicates separately: node/pivot identity, paint/UV binding, skin and snapshot proofs, required moving surfaces, component survival and legal part/texture combinations. `D` should summarize rendered silhouette, landmarks, markings and temporal behavior over declared poses; it is not automatically a sum of independent vertex errors. N07/N09 cite the perceptual and discrete-allocation research.

Count shared textures once. For block-compressed texture format block size `b_w×b_h` and bytes per block `b`, a mip's storage model is

$$
T_\ell=\left\lceil\frac{W_\ell}{b_w}\right\rceil
\left\lceil\frac{H_\ell}{b_h}\right\rceil b.
$$

Sum only the intended resident levels, then measure driver allocation, copies, padding and transient uploads separately. Omitting the largest mip approaches a quarter of a full square mip chain's bytes, but file compression and actual residency are different measurements. Existing native index LOD does not discard the original vertex streams; smaller geometry residency needs a different prepared package.

Greedy benefit/cost ranking is only a baseline. Three optional upgrades above a fixed valid baseline have `(cost,benefit)` values `(6,12)`, `(5,9)`, `(5,9)`. At capacity 10, greedy chooses the first and obtains benefit 12; exact enumeration selects the other two and obtains 18. These are **synthetic units**, not milliseconds or an OpenRC quality improvement. Actual GPU costs can be non-additive because of shared passes, batching, overdraw and bottleneck shifts. Remeasure the selected complete candidate.

## 5. Six combined experiments

The IDs below are local to AS-VF-00-R2; they refine the owning AS-VF plan rather than create a parallel production track. Numerical thresholds in individual studies are proposed screening targets and must be declared before comparison; the owning device campaign and semantic gates remain authoritative.

### E01 — Semantic parts, parametric detail and constrained geometry

Prepare one Corsair family from the correct authoring reference. Preserve named controls and wing folds, constrain UV/material boundaries and protect outer wing/tail contours. Pair an offline constrained/progressive body candidate with a small parametric-detail prototype on Timber's spring/cable. Generate curves at a few verified error bands; compare the existing rebuild with fixed-topology region updates before attempting dynamic topology. Bake appropriate subpixel surface detail only from a valid high-detail reference with tangent parity.

Compare uniform and targeted allocations at matched realized geometry/texture budgets. Use native Godot LOD as the required runtime baseline. Record preparation/upload bytes, surfaces and pass counts as well as triangles; evaluate folded wings, deflected controls, deployed gear, varied liveries and independent instances. Stop if the same budget does not yield better held-out silhouette, markings or detail, or if semantics/proofs fail. N02/N04/N07/N09 and earlier R03/R12/R13/R16/R19 supply the components.

### E02 — Finite shutter plus existing propeller ownership

Keep the present hub, radial material identity, accepted phase/time and lifecycle. Preserve angular mask information and construct periodic prefix data. Prototype bounded GPU lookups with explicit shutter duration and a stable small-sweep fallback. Compare current VQ-05, optional multiple-mesh sampling, and the candidate against 128/256 shutter samples, increasing reference samples until the result converges sufficiently.

Include forward/reverse, acceleration, phase wrap, zero speed, full turns, camera cuts, front/rear/edge-on, paint, pause, break/repair, attach/detach and source destruction. Record reference-relative error, flicker, overdraw, GPU duration and additional residency. Stop if the actual pilot view has no measurable benefit or the flat proxy creates wrong occlusion. N06 owns the coordinate and frequency caveats.

### E03 — Joint geometry, texture and specular quality

Begin with construction-time geometry/texture sets and supported Godot roughness controls. On one representative panel, compare existing filtering with slope-moment/LEAN-style appearance against a supersampled reference. Keep the BRDF difference explicit: a roughness heuristic is not full LEAN reconstruction. Add complexity only when visible temporal aliasing improves beyond the supported baseline.

Separately isolate the texture-import change: original embedded Basis → extracted/rebound textures with streaming off → the same resources with streaming on → those textures plus a smaller prepared geometry package. Verify exact paint/UV/material equivalence first. Inspect actual binary support, active renderer, feedback, resident mip formats, CPU/GPU tails, upload peaks and total memory. Compatibility keeps a normal nonstreamed path. Stop on pop-in, proof failures, tail spikes or no meaningful memory benefit. N05/N08 define the source-specific constraints.

### E04 — Offline allocation and conservative runtime adaptation

Start with **18 construction-time candidates**: three realizable geometry levels × three texture sets × two policies (uniform and targeted), plus the current baseline. Geometry-only, texture-only and combined ablations reveal interactions. Reserve different viewpoints, liveries and a repeated session; use counterbalanced runs under the existing device campaign. Compare exact enumeration or a small deterministic model against simple search before pagmo2.

Only after establishing feasible fixed candidates, consider an asynchronous timing controller for existing per-instance index LOD. Associate delayed timings with their originating frame/quality; use separate degrade/recover thresholds, dwell, rate limits and history reset after major changes. Compose user preferences, paint's `lod_bias` floor and controller intent through one owner. Do not independently overwrite paint's saved/restored value or modify the viewport-wide scene-detail threshold for an aircraft-only policy. Index bias changes drawing, not geometry residency, and do not automatically stabilize all camera-driven LOD transitions. Stop if held-out pacing or transition counts worsen. N09–N11 own these limits.

### E05 — Rigid impostors with retained moving geometry

Start with a parked/fixed pose or a rigid fuselage section; retain separate controls as meshes. Bake full-sphere directional views, including underside, and explicitly compare depth reconstruction and independent light-direction shadows. Port the Godot 3 reference deliberately. Measure atlas bytes, sampling/overdraw, draw/pass count and transitions; a triangle reduction alone is insufficient. Stop for thin-wing/marking ghosting, pose inconsistency or no matched-quality benefit over native LOD. N01 supplies the implementation and its actual depth behavior.

### E06 — Bounded alternative representations

For one small unpainted fitting, compare mesh, exact analytic primitive intersection and bounded SDF marching. Track projected coverage and overlap; qualify depth, normals, shadows and grazing behavior on each target renderer. For Gaussian splats, keep the first exercise in a separate static reference/capture viewer and compare with a mesh under changed illumination and viewing angle. No active-aircraft integration follows merely from a convincing still image. Stop when shading, depth, hierarchy/paint support, memory or portability fails the intended use. N03/N12 describe the concrete code and limits.

## 6. Native C++ responsibilities and experimental receipts

A proposed offline preparation batch can consume immutable source geometry and semantic constraints, return candidate meshes, curve tiers, prefix/moment textures and validation reports, then let existing owners publish accepted resources. Cache identities include exact source, toolchain, constraints, output format and proof. This is a design boundary, not an added API or schema. Preserve the separate qualified physics ABI and existing bounded job/cancellation rules. A runtime native batch is justified only by profiling a remaining CPU task; shader work and GPU traffic are unaffected by merely changing the host language.

For each candidate retain source/engine/tool versions, device and active renderer, internal/output dimensions, quality choices, pose/camera/livery identity, warm/cold status, CPU and GPU distributions, memory categories, image masks/reference and acceptance outcome. CPU and GPU timing must not be blindly summed into a predicted frame rate; their overlap and pipeline bottleneck need measurement. Record rejected candidates as useful evidence. Neither this derivation nor another project's demo establishes the maximum worthwhile aircraft complexity on the RTX 3090 or M1.
