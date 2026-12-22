# Mathematical review of native shadows

[Delivery gates](../../plans/native-shadows/math.md#numerical-gates-af) · [Numerical vectors](../../../research/native-shadows/math-vectors.json) · [Reviewed plan at 7846342](https://github.com/bultodepapas/OpenRCsimulator/tree/78463423c4a00ea39f11b30af00299b10274a5e2/docs/plans/native-shadows) · 11 December 2026

Six independent reviews covered geometry, radiometry, numerical analysis, time integration, experiment design and discrete optimization. The checks below are synthetic constructions. They isolate mechanisms before a GPU exists. The ground truth changes with the measure being integrated. State explicitly whether each test concerns a texel, slope area, solid angle, lobe energy, elapsed time or displayed frame.

The numerical pass used binary64 arithmetic in a separate JavaScript environment, with explicit binary32 rounding where marked. The JSON gives inputs, expected outputs, absolute tolerances and a falsifier per case. Keep the equations and expected data independent of the future C++ implementation. No compiler, production renderer or physical device was exercised in this pass. These examples expose assumptions in the proposal. They do not establish defects in a shipped native renderer.

## M01 · Last address

The old continuous argument and the [original CPU fit check](https://github.com/bultodepapas/OpenRCsimulator/blob/6f60f5db466082a24f55b4748aad854409791121/research/native-shadows/reference.cpp#L69-L82) allow equality. Use integer texel edges and centers at i+½. In an M=8 layer with radius R=2.5, g=1 point offset and p=1, center C=−0.5 snaps to −1. The rightmost request is `M/2+(C−snap(C)+R)/p+g=8`. Its floor is invalid. Closed geometric containment is weaker than a legal load.

Use the [strict pitch bound](../../plans/native-shadows/math.md#coordinates-and-stable-bounds). The worst normalized edge is 7.9375 with t=1/16 and p=40/39 in this exact toy case. Choose t from measured and bounded transform, interpolation and packing errors plus positive slack for each actual path. Recheck after rounding p up, recomputing the center and storing GPU transforms. For a manual bilinear pair inspect both integer indices. A zero-weight neighbor still needs a valid address if fetched. See [Vulkan texture addressing](https://docs.vulkan.org/spec/latest/chapters/textures.html).

## M02 · Symmetric perspective slice

Reflection symmetry and convexity allow a minimum sphere centered on the view axis. At depth z the squared distance to the farthest corner is `(z−c)²+k²z²` where `k=tan(FOVy/2) hypot(1,aspect)`. A convex quadratic attains its maximum on [n,f] at an endpoint. Between the endpoints the near term increases while the far term decreases. Equalize them unless the crossing lies beyond f, where the far term already reaches its minimum. Hence `c=min(f,(n+f)(1+k²)/2)`. Use the larger endpoint radius. [Zhang's derivation](https://lxjk.github.io/2017/04/15/Calculate-Minimal-Bounding-Sphere-of-Frustum.html) gives a geometric construction.

With n=1 m, f=100 m, FOVy=45° and aspect 16/9, c=86.548308 m. R drops from 97.921034 to 85.552480 m. A 100-iteration independent ternary search of the maximum agreed within 10⁻⁹ m. At fixed guard, b=0 and equal side the pitch decreases 12.6312%. A larger enclosing bucket can absorb the entire difference. Test the far-end solution, an orthographic lens and an asymmetric frustum as separate controls.

## M03 · Separate capture from evaluation

A shadow map containing **all** actor occluders may extend its empty part analytically. Keep rasterization, motion and numerical guards. The evaluation domain for receiver classification is the Minkowski sum of the caster footprint with the reflected support of every possible lookup, including blocker search and interpolation. If consecutive offsets accumulate, bound their sum. A texture boundary does not bound where the shadow is evaluated.

At elevation 5° and height 20 m the axial distance is 229.474265 m. With half-angle α=0.265° the slope-disc radius is r=1.061354 m. For M=512, total guard g+t=2 and actor half-width 1.35 m, a fully padded map gives `2(1.35+r)/507=9.5122` mm pitch. A capture-only map gives `2(1.35)/507=5.3254` mm. For an edge at u=1.35 m extending across the entire relevant chord, a receiver at u=1.70 m still has blocked fraction `F((1.35−1.70)/r)=0.293933` using the [slope-disc CDF](../../plans/native-shadows/math.md#filtering-ladder). A center-only early return loses all that coverage. Simpson integration over the chord angle independently reproduced it.

For a certified actor tile, out-of-range depth taps mean no blocker. Include their original weight as lit in PCF, omit them from the blocker count in PCSS and preserve the full denominator in final visibility. Use explicit checks before memory access. A world crop can omit upstream geometry, so this proof does not extend to it. Compare actual cost including larger kernels in texels, branches, extra receiver work and cache traffic.

## M04 · Inclined strip

Use [Fernando's PCSS](https://download.nvidia.com/developer/presentations/2005/SIGGRAPH/PCSS.pdf) as an approximation. Let z increase away from the source, P=0, light elevation a=2°, h=0.2 m, D=h/sin a and m=cot a. The receiver plane is z=−mu. Put an opaque strip on z=−D−mu with `abs(u)≤r=Dk`, `abs(v)≤0.1 m` and `k=tan α`. The planes are parallel. In a symmetric continuous search that spans the strip, all blocker depths are upstream and the mean is −D. A centered disc of radius r lies inside the strip. This ideal mean-depth model predicts zero visibility.

A source ray with direction proportional to (sᵤ,sᵥ,−1) meets the inclined plane at `(u,v)=D(sᵤ,sᵥ)/(1−m sᵤ)`. The horizontal endpoints become −23.406 and +30.552 mm. The largest absolute v is below 0.1 m. A ray escapes when `sᵤ>k/(1+mk)`. Thus exact slope-area visibility is `1−F(1/(1+mk))=0.02358149`. For uniform solid angle the factor `(1+‖s‖²)^(−3/2)` gives a lower bound 0.02358073. Directly checking 100,000 horizontal slopes against the intersection and integrating the circular segment confirmed the construction. One pixel cannot settle a crop-average gate.

For a proven single plane with depth gradient g the offset is `D s/(1+g·s)` and its norm is bounded by `Dk/(1−k‖g‖)` if k‖g‖<1. Test a plane-aware warp only on that domain. Unknown silhouette depth, a second blocker or an unbounded denominator requires a different reference. A receiver gradient alone cannot identify the blocker plane.

## M05 · Distance to the cone

For an inflated sphere of radius r at axial t and perpendicular distance ρ from a receiver, reduce by symmetry to a meridian. Project onto the unit generator (cos α,sin α). With `q=t cos α+ρ sin α` the distance to the **solid** cone is `hypot(t,ρ)` for q≤0, otherwise `max(0,ρ cos α−t sin α)`. Reject only if a lower bound on distance exceeds an upper bound on r. Retain tangent cases, missing data and uncertain signs. This infinite cone test is conservative for a finite beam. See [Eberly on sphere and cone intersection](https://www.geometrictools.com/Documentation/IntersectionSphereCone.pdf).

At α=0.265°, r=1 m and (t,ρ)=(200,1.927) m, the loose bound keeps the sphere. Distance 1.001958 m allows rejection with adequate precision. At (−0.9,0.9) the apex is closest. Across 44,080 points, t=−50…500 m in metre steps and ρ=0…3.95 m in 0.05 m steps, compare to minimizing `(t−x)²+max(0,ρ−kx)²` over x≥0. Use `x=max(0,t,(t+kρ)/(1+k²))`. The loose rule admitted every unit sphere intersecting the cone in that set. Keep the simpler rule unless tightening pays.

## M06 · Lost coverage

Overhead light, grid centers (j+½)p, ground depth 1 m, roof depth 0 covering u<e. Pick e=0.1p then 0.4p. Every center depth agrees across scenes. The same ground hit at u=0.25p, visible from an oblique camera, changes from lit to blocked. Any deterministic function of those depths and the common hit alone must answer identically. A continuous bias sweep or more PCF taps on this grid cannot recover the missing bit.

For an axis-aligned horizontal ribbon of width d along the light azimuth, the projected width is d sin a. A translation uniform over one pitch misses every center with probability `max(0,1−d sin(a)/p)`. With d=20 mm and p=3/512 m this is 88.09% at 2° and 70.25% at 5°. A 200,000-phase midpoint sweep agreed within one phase. These are synthetic widths and phases. Measure the real tire, strut and projected wheel clearance separately.

Trigger any refinement using conservative projected geometry. Try bins of overlapping original triangles for the affected hard-shadow rays, projected edge tests at the actual receiver and an upstream depth test. Handle shared edges, sidedness, coverage and overflow. Compare to brute triangle rays. [Frustum-traced irregular Z-buffers](https://research.nvidia.com/labs/rtr/publication/wyman2016frustum/) motivate this experiment. A conservative raster mask alone can over-darken a thin part.

## M07 · Feasibility before bias

On continuously covered affine surfaces, write hR,hB for the receiver and blocker gradients in metres per light-plane metre. At the requested ray let G be the true positive separation along the beam. Sampling at displacement δ and applying receiver-plane correction declares blockage when `G+(hR−hB)·δ+e>b`. Here e is combined numeric error and b is nonnegative bias. For nearest-center offsets bounded by pᵢ/2, `A=Σᵢ pᵢ abs(hRᵢ−hBᵢ)/2`. If `abs(e)≤E`, self comparison with identical slopes is safe for b≥E. A blocker at G≥Gmin is preserved if b<Gmin−A−E. A guaranteed shared interval requires **Gmin>A+2E**. Use actual support bounds for other samplers. Missing blocker slopes require independent test geometry or conservative bounds.

At 5°, hR=−cot 5°, hB=0, p=3/512 m and δ=0.49p, a 20 mm central gap loses 32.817 mm even at E=0. This is a local comparison counterexample. The two extended planes can cross. Across a depth step use M06.

For screen-to-texel J, a normalized determinant measures angle only. `diag(1,0.001)` has orthogonal axes but condition 1000. A 2⁻¹⁴ m/pixel derivative error along the small axis produces 30.518 mm at half a texel. For measured Ĵ and ĝ solving `Ĵᵀ ĝ=ẑ′`, bound input errors by εJ, εz in compatible 2-norms. From the residual and the smallest singular value, bound the correction error by

`‖δ_tex‖ (εz+εJ ‖ĝ‖)/(σmin(Ĵ)−εJ)`

only for a positive denominator. Include solve residual in εz. Compute σmin via `abs(det Ĵ)/σmax` after scaling, with an error bound. Reject an uncertain denominator or derivative quad crossing a primitive discontinuity. Add the resulting error bound to E.

## M08 · Representation and sentinels

At a fitted 3 m D16 span q=3/65535 m. Take zR=32768q and zB=zR−20 µm/sin 89°. Round-to-nearest maps both to 32768. For a 300 m D32F span at 0.75 a step is 17.881 µm. One step of bias and half a step of rounding exceed 20 µm even before transform error. The [original double test](../../../research/native-shadows/reference.cpp) checks sensitivity. It cannot establish GPU resolution.

Under nearest rounding the penultimate UNORM16 code converted to binary16 becomes 1, colliding with clear. Binary32 also collapses 600 m + 20 µm to 600 m and 100,000 m + 3 mm to 100,000 m. Q02/Q23 must inspect the uploaded encoding, clear, real last legal code and far-downstream comparisons after each rebase. Include adjacent-code conversion uncertainty until narrower device guarantees are established. See [Vulkan conversions](https://docs.vulkan.org/spec/latest/chapters/fundamentals.html) and [PBRT's error propagation](https://pbr-book.org/4ed/Shapes/Managing_Rounding_Error).

## M09 · Opposite halves

Use [the finite-source contract](../../plans/native-shadows/lighting.md#one-direct-light-evaluation) and [PBRT's reflection equation](https://pbr-book.org/4ed/Radiometry%2C_Spectra%2C_and_Color/Surface_Reflection). A Lambertian patch sees the center of a uniform solar cap at β above its tangent plane. Let θ be angular distance from the center, φ measured from the transverse projection of the normal. The cosine is `sin β cos θ + cos β sin θ cos φ`. For β≥α, integrating the two azimuthal halves gives integrands `π sin β cos θ sin θ ± 2 cos β sin²θ` in θ. Divide by the unoccluded integral `π sin β sin²α`. Each mask leaves half the solid angle. Their fractions of diffuse energy are

`1/2 ± cot β (α−sin α cos α)/(π sin²α)`.

At α=β=0.265° the two fractions are **0.712206 and 0.287794**. At 2° and 5° the brighter fractions are 0.528106 and 0.511218. At β=0 clip the cosine first. All energy comes from the positive half, with total just 0.000981484 of normal incidence. Save absolute radiance alongside relative error. Evaluate the numerator near zero as `2α³/3−2α⁵/15+4α⁷/315+…`. Simpson integration over 1,024 panels confirmed the three positive elevations.

## M10 · A bound per lobe

On the same finite direction set let normalized uⱼ be geometric quadrature weights and aⱼ nonnegative incident radiance times transmittance, cosine and BRDF for one channel and lobe. If `m=Σuⱼaⱼ=0`, that term is zero. Otherwise take `pⱼ=uⱼaⱼ/m`. Replacing lobe-weighted attenuation by geometric attenuation incurs absolute error at most

`Ω m TV(p,u) = Ω m Σ abs(pⱼ−uⱼ)/2`.

Indeed the coefficients sum to zero. A binary mask selecting just their positive part attains the bound for arbitrary masks in [0,1]. Restricting strength or available masks can only reduce it. With u=(0.1,0.3,0.2,0.4) and a=(0,1,4,2), enumerating all 16 masks gives maximum relative error 0.242105. This bounds **factorization on that quadrature**, leaving quadrature, reconstruction and geometry errors separate. To avoid doing expensive material work merely to select a shortcut, certify material, light and normal ranges offline or classify the shortcut as empirical. Do not infer safety from sparse probe agreement.

As a stress control use normal incidence, `a(θ) ∝ cos^(p+1) θ` with one cosine from incidence and a synthetic lobe power p. The equal-solid-angle inner half ends at `q=(1+cos α)/2` in cosine coordinates. Its energy fraction is `(1−q^(p+2))/(1−cos^(p+2) α)`. Use log1p and expm1 with `1−cos α=2 sin²(α/2)`. The result changes from 0.50000134 at p=0 to 0.99526466 at p=10⁶. Integration in normalized cosine over 4,096 panels agreed. This synthetic lobe isolates angular dependence. Test actual vehicle lacquer and water separately. [Projected spherical caps](https://iliyan.com/publications/ProjectedSphericalCaps/) suggest a diffuse sampling comparison. [Veach and Guibas](https://graphics.stanford.edu/papers/combine/) cover combining proposals with different densities.

## M11 · Lunar profile

The frozen arrays in M11 reproduce the following scalar rule. For d≥3.9 use 1. Otherwise interpolate the two base-10 log tables linearly at min(1,d/2.7), giving a=log_677 and b=log_503. Each channel at spectral weight w uses `max(F((d−2.7)/0.6−1),10^(b+w(a−b)))` with clamped F from M03.

The [lunar model](../../../app/render/world/lunar.gd) lines 265–319 tabulates a transmission law. The [eclipse fixture](../../../app/tests/test_world_moon_eclipse.gd) lines 61–84 uses umbra and penumbra radii 2.7 and 3.9. Re-evaluate its scalar equations in double at synthetic offset 3.3 lunar radii. For N rings, M spokes take midpoint r=(i+½)/N, φ=2π(j+½)/M, `d=√(3.3²+r²+6.6r cos φ)`. Accumulate r times the dot of (0.2126,0.7152,0.0722) with transmission RGB. Divide each half by the full accumulated light. This is the existing planar area model.

At 24×48 the mean is 0.528720. The half with cos φ>0 delivers 81.9594% of that light. At 192×384 the shares are **81.9356% and 18.0644%**. This is a synthetic occlusion during eclipse, independent of any eclipse date. [Sky state](../../../app/render/world/sky_state.gd) lines 274–298 already scales the moon beam by the mean luminance. Preserve the scalar baseline. A later profile trial accepting that beam must divide its pattern by its own matching full-disc mean, use a zero-beam branch and prove unchanged unblocked energy. For chromatic transport start from explicitly declared pre-eclipse RGB or agree on channel normalization. Apparent moon enlargement still leaves physical α unchanged.

## M12 · Time occupancy

The [fixed-wing presentation](../../../app/main.gd) lines 1580–1587 and [helicopter interpolation](../../../app/helicopter_main.gd) lines 495–500 have distinct phase rules. Honor the accepted producer law. A full interval of linear interpolation needs just two knots. Do not infer the same law across samples or a reset. [Semi-analytical temporal visibility](https://doi.org/10.1145/2010324.1964949) motivates integrating occupancy in time.

Take a fixed perpendicular ray at radius 40 mm, no hub intersection, two opposite 22.5° blade sectors, constant light and box shutter T=1/60 s. In passage phase q=θ/π the ray is blocked on [3/16,5/16) modulo one. Define the two strictly increasing inverse phase laws

`t±(q)/T=q ± 0.05(1−cos(2πq))/(2π)`.

Both start and end at 1,800 rpm with the same phases and signed sweep. Uniform angular midpoint rules at 64, 256 and 1,024 all give occupancy 0.125. Subtracting the two crossing times gives `1/8 ± 0.05 sin(π/8)/π`, or 0.131090596 and 0.118909404. Every estimator sharing only those endpoints misses at least one by 0.006090596 or more. A frame-difference metric can remain zero indefinitely.

For a periodic blocked mask M(x), let F(x) integrate M from 0 to x, preserving complete periods by floor division for either sign. On a certified affine segment [tᵢ,tᵢ₊₁] add

`(Δtᵢ/T) [F(θᵢ₊₁)−F(θᵢ)]/Δθᵢ`

or `(Δtᵢ/T) M(θᵢ)` on a hold. Clip to the shutter first. Use fractional end cells, subtract nearby phase origins before narrowing and handle tiny sweeps by explicit interval overlap. Two prefix queries per moving segment suffice regardless of revolutions. With 16 equal **time** segments, invert the test curves by 64 bisections per knot. The worst error was 0.00005271. For a twice differentiable phase with a certified acceleration bound A, linear interpolation errs by at most Ah²/8 on a segment of duration h. Erode and dilate angular intervals by this bound for a bracket. This says nothing about radial motion or profile error. Integrate overlapping rotors on the same time axis by union of blocked intervals. Use a moving-ray reference when geometry, radiance or footprint changes.

## M13 · Shutter beat

Two blades at 1,815 rpm give 60.5 passages per second. At 60 frames/s, rotate the mask to [0,d) with d=1/8. For frame n set x=n/120 modulo one and `P(x)=d floor(x)+min(d,x−floor(x))`. Occupancy is `[P(x+h)−P(x)]/h`, h=121/240 for a 1/120 s shutter and 121/120 for 1/60 s. Across 120 frames both means are 0.125. The first harmonic amplitude `2 abs(DFT[1])/120` at 0.5 Hz falls from 0.153810 to 0.002014. Counting exact 1/240 phase cells reproduced each frame. Replacing the waveform by its mean destroys the short-shutter signal. Require an explicit separate display policy for pilot comfort.

## M14 · Discrete allocation

For fixed splits, lens, valid views, guards and filter define Jᵢᵣ mapping light-plane metres to output pixels on receiver r, projected unit edge normal nᵣ and allowed edge displacement τᵣ>0 in pixels. The support function of the half-texel square along Jᵀn is `p ‖Jᵀn‖₁/2`. Use this dimensionless first-order proxy

`Aᵢ=(Rᵢ+bᵢ) maxᵣ ‖Jᵢᵣᵀnᵣ‖₁/τᵣ` and `Eᵢ(M)=Aᵢ/(M−2(gᵢ+tᵢ)−1)`.

Include each eligible view and overlap, fit shared layers to their union first and reject singular cases. The ideal pitch model omits bucket rounding. Recompute with actual rounded pitch. It cannot certify coverage, bias or perceptual quality.

Use D16, g+t=3, radii (20,40,80,1.5) m, scales (48,24,6,640) px/m and 1 px tolerances. A=(960,960,480,960). Enumerate 512/1024/2048 for each world side and 256/512/1024 for the actor. Of 81 layouts, 23 fit 6.5 MiB logical. The unique minimizer of max Eᵢ under this cap is **1024/1024/512 + 1024 actor** with 0.950495 versus 1.900990 for 1024/1024/1024 + 512 actor. Improving strictly on 480/505 requires at least 1024 everywhere, or 8 MiB. Padding the smaller world slice to a common array loses the saving. Require separate size classes and measure binding and footprint costs.

For N layers and K options, sort the NK losses. Binary search the smallest feasible loss. For threshold e take the smallest legal size in each layer with loss ≤e. This vector is coordinatewise minimal. If all costs are nondecreasing, failure of any cap rules out every other vector at that threshold. Sort in O(NK log(NK)), then O(log(NK)) trials of O(N log K) plus a cost evaluation. The search and exhaustive enumeration agreed for 53 caps from 0 to 26 MiB in half-MiB steps, including infeasible caps. Enumerate layouts and sharing policies separately. With nonmonotone measured costs enumerate the small menu offline. Unknown timing never closes a gate. Keep separate depth memory, actual peak committed bytes, CPU schedule, GPU interval and per-view shading costs.

## M15 · Percentile traps

Use 1-based nearest rank `ceil(pN)` on the sorted series. Store complete aligned observations.

| Constructed tape | First statistic | Second statistic |
| --- | ---: | ---: |
| 100 frames. A has ten 14 ms, rest 10. B keeps those ten and raises the next ten to 12. | Q95(B)−Q95(A) = 0 ms | Q95(B−A) = 2 ms |
| 100 frames. A has five 14 ms, rest 10. B raises one additional frame to 14. | Q95(B)−Q95(A) = 4 ms | Q95(B−A) = 0 ms |
| Two serial stages at 0.05 ms each except four disjoint frames each at 0.40 over 100 | Sum of stage Q95 = 0.10 ms | Q95 of serial sum = 0.45 ms |
| 3,600 frames at 16 ms except spikes of 100 ms | 36 spikes give Q99 = 16 ms | 37 spikes give Q99 = 100 ms |

For aircraft RT the first pair crosses the proposed 0.7 ms matched increment. The serial schedule crosses the 0.25 ms CPU screen even when isolated timers appear safe. For concurrent schedules reconstruct the actual critical path. Retain stall count, longest run, surplus wall time, presentation drops, event IDs and sim/wall. An incomplete timer sequence cannot prove a quantile limit. Adding one missing 50 ms sample to 28×10 ms and 1×40 ms changes Q95 from 10 to 40 ms. Never impute it.

## M16 · Confirmation after exploration

The [existing comparison design](../../plans/native-shadows/qualification.md#comparison-design) supplies screening runs. Here is a proposed supplemental rule for a **typical paired gain**. Select one complete-workload lower-is-better positive metric q. From a separate A/A pilot freeze a relative drift allowance δ, the device, arms, session unit and the number n before the holdout. Let τ=max(0.05,δ). Retain the raw paired difference. A strict win requires `1−q(B)/q(A)>τ`. Count ties as nonwins. For independent comparable pairs under win probability at most ½, the one-sided probability of at least k wins is bounded by `2^(−n) Σⱼ₌ₖⁿ C(n,j)`. A version of the [sign test](https://www.itl.nist.gov/div898/software/dataplot/refman1/auxillar/signtest.htm) motivates the binomial calculation. The strict indicator here keeps all scheduled valid pairs.

| Fixed k of n | Fair tail | Power at win probability 0.8 |
| --- | ---: | ---: |
| 3 of 3 | 0.12500 | 0.5120 |
| 5 of 5 | 0.03125 | 0.3277 |
| 9 of 11 | 0.03271 | 0.6174 |
| 13 of 18 | 0.04813 | 0.8671 |

Enumerating 262,144 fair sequences of length 18 and independently propagating surviving binomial mass gave 0.080616 for stopping at the first of 5/5, 9/11 or 13/18. Ten independent null alternatives tested at 9/11 have probability 0.282957 of at least one apparent success. Preselect one finalist and confirm on untouched sessions, or allocate the error budget across claimed alternatives, for example 0.05/m for m claims. Never extend an unsuccessful fixed test until it passes.

Counterbalance AB and BA. Investigate thermal or order dependence before pooling. For coupled pairs predefine independent ABBA/BAAB blocks, score the smaller of the two improvements per block and count **blocks** as n. If independence or comparable sampling is untenable, report the ordered data and leave inference open. Preserve every existing device, failure and sustained-flight gate. A test of typical relative gain cannot certify tail latency, reliability or support on a different GPU. See [Kalibera and Jones](https://kar.kent.ac.uk/33611/) for repetition at appropriate levels.

## M17 · Solid angle strip

An exact scalar reference strengthens the [100 m thin-strip case](../../plans/native-shadows/gpu-routing.md#two-cases-that-break-shortcuts). Let k=tan α and c=cos α. In the slope disc x²+y²≤k² the solid-angle measure is `dx dy/(1+x²+y²)^(3/2)`. Integrating over y gives the marginal `2c √(k²−x²)/(1+x²)`. Substitute x=k sin θ. Integrating from zero yields twice the difference between `atan2(sin θ,c cos θ)` and `c θ`. To avoid cancellation use

- `s=clamp(x/k,−1,1)`, `v=√max(0,1−s²)`, `δ=2 sin²(α/2)` and `e=δ/c`.
- `H(x)=1/2+2[atan2(e s v,1+e s²)+δ asin s]/(2πδ)` for 0<α<π/2. Handle the hard direction separately.
- At beam distance D, half-width a and transverse offset u, blockage is `H((u+a)/D)−H((u−a)/D)`. This formula assumes the strip spans the full relevant chord. No incident cosine or BRDF is included.

For D=100 m, a=10 mm and α=0.265°, the blockage ranges from **0.026875260** at ±0.1 m to **0.027526580** at zero because the marginal decreases with distance from zero. Independent integration of the marginal after substitution over 8,192 Simpson panels agreed within 2×10⁻¹² at nine offsets. The nearest 16-ray equal-weight blockage is zero across the crop. This is a lower bound on error even before choosing a sampling pattern.

For the one-dimensional test use midpoints `(j+½)/N` of equal probability. Bisect the positive half of H on [0,k] for 64 steps, reflect pairs and assign the odd central quantile exactly zero. Build offsets from integer indices −1000…1000 in units of 0.1 mm. For D=100 m count a hit if `abs(10⁶ xⱼ−i)≤100`. Require mirrored counts and, at N=37, exactly two hits at both i=−100 and +100. Both edges are closed. [The adversarial check](good-enemy.md) found a one-sided tie in the earlier 37-ray result. This correction changes its mean alone.

| N | Mean absolute error | Maximum | Positions with no hit |
| ---: | ---: | ---: | ---: |
| 16 | 0.030423 | 0.035371 | 1,201 |
| 32 | 0.006983 | 0.027527 | 261 |
| 36 | 0.000856 | 0.027527 | 29 |
| 37 | 0.000590 | 0.026836 | 0 |
| 64 | 0.005948 | 0.011900 | 0 |

A low mean can conceal a completely missed feature. The curious 37-ray result is specific to this width and projection. Equal-mass midpoints in one dimension count an interval with discrepancy at most 1/N by rounding its two endpoints. This explains the tighter worst-case bound at 64 and does not imply monotone mean error. Test other widths, orientations, phases, partial chords and lobe weights. This is an oracle experiment only. Keep native raster as the fallback for unqualified or expensive soft paths.
