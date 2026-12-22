# Light-space math, visibility and numerical gates

**VQ-04b-S03/S04/S05/S07.** Equations for the [standalone lab](README.md). Lengths are metres unless marked. [Executable checks](../../../research/native-shadows/README.md) · [Research 01–03, 11–13, 17, 20–23 and 30](../../research/native-shadows-2026-12-11/investigations.md)

**Status.** The lab implements hard maps, a manual 2×2 filter, [cascade fitting](../../../native/README.md#cascade-fitting) for up to four layers with a delayed shrink, and [sector culling](../../../native/README.md#sector-culling). It has no PCSS, no paired 5×5 kernel and no rays. B3a is a [CPU experiment](../../../native/README.md#bounded-gear-refinement). The rest of this page is a proposed convention for both backends.

**Next.** Resolve the B3 losses and find a feasible B4 bias interval. [Gates A–F](#numerical-gates-af)

[Coordinates](#coordinates-and-stable-bounds) · [Casters and inset](#caster-admission-and-the-aircraft-inset) · [Phases](#joint-phase-and-local-refinement) · [World fade](#preserve-the-actor-through-world-fade) · [Compare and filter](#compare-then-filter-once) · [Bias](#bias-without-detached-wheels) · [Filters](#filtering-ladder) · [Gates](#numerical-gates-af)

## Coordinates and stable bounds

1. Decode the detached NED position as `(east, -down, -north)`. With the same signed permutation M compute `R = M R_ned transpose(M)`. The visual root is `cg_world − R cg_model`. Apply the installation transform, pivot hierarchy, instance scale and deformation in the same order in color and depth. Convert once. Physics is never rounded to a render type.
2. Use double precision for world origins, bounds and light fits. Let L point **to** the selected source and W = −L point down the light rays. For a finite unit celestial W=(x,y,z) choose the shortest rotation from −Y to W applied to +X. With `k=x/(1−y)` this gives `U=(1−xk, x, −zk)` and `V=W×U`. This is Rodrigues' formula, with U=X at zenith. Normalize in double, reject zero length and guard `1−y ≥ 0.5` in the celestial path, which includes twilight just below the horizon. Out-of-domain inputs require a diagnostic, never a clamp of the physical direction. Other lights use their own source frame. Invalidate history on a seek. Recompute from W alone. Transporting the previous U produces a path-dependent texel grid even if the final sun direction matches.
3. In each layer use `u=dot(P−O,U), v=dot(P−O,V), z=dot(P−O,W)`. Absolute light-plane centers are snapped **before** subtracting the floating origin. Compute receiver UV as `0.5 + (u,v)/side_m` in canonical coordinates with +V up. Exactly one backend transform maps raster and sample coordinates to its texture convention. Camera reverse Z, if present, never changes the light comparison. Front face and normal orientation must agree for mirrored instances.
4. Depth increases away from light. Fit conservative extrema z0,z1 including caster motion and numerical guard. Encode `d=(z−z0)/(z1−z0)` in [0,1], clear 1, write LESS, sample lit for `reference ≤ stored`. Keep real casters strictly below 1 even after quantization. Reject nonfinite inputs, flat spans without padding and invalid extents before upload. A diagnostic layer may distinguish cleared and out-of-coverage samples.
5. For an ordinary perspective view let n be the positive camera near and f the smallest applicable camera far, selected distance and activity cap. Resolve Auto explicitly. Reject an empty interval. For i=0…N and t=i/N use

   `s_i = (1−λ)(n + t(f−n)) + λ n (f/n)^t`.

   Compute the geometric term as `exp(lerp(log(n),log(f),t))` to avoid overflow of the ratio. Preserve both endpoints exactly. Validate strict ordering of the entire list in double **and** the uploaded representation. Collapse unusable adjacent layers by refitting a smaller count, never dividing by a zero blend interval. Compare λ = 0.5 and 0.75 with a fixed baseline. Use linear partitions for orthographic views. Use positive camera-axis depth, never radial distance. Build the eight corners of each **unjittered**, overlap-expanded slice from the actual projection including off-axis offsets. Start overlap at 5% of the smaller adjacent slice length on each side of a boundary. Smoothstep across that overlap. Fit both slices to it. Outside final coverage fade world visibility toward one over a declared band.
6. Start with the corner mean C and maximum distance R in local view space. For an exactly symmetric perspective slice test the [minimum enclosing sphere](../../research/native-shadows-2026-12-11/math-review.md#m02--symmetric-perspective-slice) instead. Use the **expanded slice** near/far n,f. With `k=tan(FOVy/2) hypot(1,aspect)`, the axial center is `min(f,(n+f)(1+k²)/2)`. Recompute R from all eight corners, including numerical padding. Keep the general fit for asymmetric, cropped or combined views. Preserve rigid-motion invariance for a fixed lens.
7. Let M be the side in pixels, b the additional metric support, g the maximum sample reach per side in texels including interpolation and t a strict reserve larger than the bounded evaluation error in texels. Choose `p ≥ 2(R+b)/(M−2(g+t)−1)` with a positive denominator. Round the pitch outward. Snap each absolute light-plane center to the nearest multiple of p with half ties away from zero and use side Mp. Then `(R+b)/p + 1/2 + g ≤ M/2−t`. Include search reach and at least three texels for the paired kernel. Check actual fetched integer addresses after upload, including both neighbors when used. A closed fit alone admits index M. Count guard failures and refit or reject an invalid layer. Never silently clamp. See [M01](../../research/native-shadows-2026-12-11/math-review.md#m01--last-address).
8. On zoom-out enlarge immediately or use a prewarmed enclosing size bucket. On zoom-in keep the old enclosing bucket during hysteresis. Reset on lens mode, camera cut, origin, light identity or basis discontinuity. A slowly changing source still changes the projection. Rebuild affected layers or prove a bounded reprojection error. No snapping guarantee applies across rotations of L, changed lens or size buckets.

## Caster admission and the aircraft inset

Build a separate caster hierarchy. Find potential receiving points from the expanded camera slice, optional reflected views and all relevant materials, including water skipped by a depth prepass. Sweep the receiver volume **toward** L to the finite scene boundary. In the light frame use the expanded receiver XY box and retain upstream casters whenever `zCasterMin ≤ zReceiverMax + margin`. Use the same support bound below for culling and sampling. Test using actual instance bounds or an inflated aggregate. For inward plane `n·x+d ≥ 0`, a box with center c and half-extent e lies outside only if `n·c+d+abs(n)·e < −ε`. A missing bound triggers inclusive submission or a rejected asset. Camera frustum and camera Hi-Z alone are invalid shadow cullers.

**One support calculation per layer and variant.** Pass a versioned support record from fit to caster culling, receiver admission, cache invalidation and shader validation. Construct the union of physical search offsets, comparison offsets and actual evaluated sample centers. In each axis add conversion error, bias displacement, motion and the applicable view jitter once. Express the bounds relative to the same unjittered receiver domain. Include reflected views, both overlap layers and every reachable filter radius. Use the resulting light-plane bounds for b and g in the fit. Recompute if pitch or mode changes. A missing finite bound forces brute submission and a validated fit or disables the variant.

- With texel centers at `i+½` even a point test can move by half a pitch per axis. For a linear pair enumerate the centers at `floor(x−½)+{0,1}+½` in texel units, including a zero-weight neighbor if fetched. Bound all addresses of a paired kernel. Use the same rounding and backend transform as the load. Expand dirty regions by both old and new support.
- For a plane correction with gradient h and axis radii r in light-plane metres, add `Σ abs(hᵢ) rᵢ` plus depth error and any positive reference shift to the upstream z bound. Include caster motion and depth offsets in caster bounds. On a discontinuity or rejected derivative use the supported uncorrected comparison and refit, or retain all upstream candidates. No depth rejection using an unknown correction.
- At a crop ending at `0.01p`, a strip covering `[0.4p,0.6p]` covers the hard fetch at `0.5p` and misses the true receiver ray. Mirror the case and reverse the slope. The [CPU check](../../../research/native-shadows/reference.cpp) separates culled versus brute raster equality from either image's geometric error. Q02/Q05 must repeat with packed transforms, interpolation and real shader addresses.

At elevation a, horizontal travel on a flat surface is `h cot(a)`. At 5°, 20 m gives 228.60 m. A 100 m pilot radius is not an upstream caster rule. Avoid division by the horizon angle in culling. Disable directional work at zero direct contribution. For positive low-angle light prefer the finite swept volume.

**One controlled vehicle per active world and source.** Start with an articulated bounding sphere or precomputed conservative set enclosing deployment extremes, blades and expected damage states. Refit if scale or topology changes. Snap a light-aligned orthographic tile about that center. Reserve 256²/512² as first experiments, include the support margin, and log occupied pixels, slope and projected pitch. Use the actor's current generation, never the previous footprint. Allow a larger next bucket when the fit grows. A detached fragment becomes an ordinary dynamic caster in the same transaction that removes it from the parent.

- Split the complete caster set into field and controlled actor **before** issuing draws. Draw other actors, obstacles and terrain in the world layers. Draw the chosen actor in the inset, including its own surfaces. The actor still receives field visibility. Static and dynamic membership are orthogonal to this partition.
- A caster-only tile fits z to the caster, including quantization padding. A receiver farther downstream can be valid far beyond z1. Test the raw empty value first. Compare in metres or clamp the reference after bias to [0,1] with strict sentinel reservation. Never reject merely because receiver depth exceeds one. Return lit for an out-of-range **tap** only with certified complete caster capture and a valid evaluation domain. Test a [virtual lit border](../../research/native-shadows-2026-12-11/math-review.md#m03--separate-capture-from-evaluation) against the fully padded control. Expand receiver admission by the full bounded filter and search reach. Do not drop a receiver on its center alone or renormalize surviving taps. Distinguish a certified miss from an invalid tile.
- The surface being shaded supplies the world point. Roof, tilted bank, ground, strut, canopy receiver and lake each evaluate visibility at their own depth. No vertical terrain search. A lit roof can occlude the ground independently. A translucent water surface and bed have separate paths.
- Before submission, on a failed fit, select the [qualified fallback](#preserve-the-actor-through-world-fade). After submission discard an incomplete result. Do not sample a recycled layer or repair a submitted frame with a future draw.
- Test equal-cost alternatives using the same allocation allowance. For a 3 m **total** tile at 512², pitch is 5.86 mm perpendicular to the light and 67.2 mm on horizontal ground at 5°. At 20 m AGL the 5° beam spans 229.47 m. A full solar radius then needs about 1.061 m or 181 texels, leaving under 0.44 m per side for a centered caster and snap. Compare the virtual border, a larger bucket, a declared radius cap with telemetry and narrower PCF. This is an axis-aligned spacing. For a ground direction with light-grid rotation φ the worst horizontal nearest-sample offset is `p(|cos φ|+|sin φ|)/(2 sin a)`. At 45° it reaches 47.54 mm instead of 33.61 mm. This follows by projecting the two independent half-pitch errors. On general surfaces project the texel square through the actual receiver-plane Jacobian, detect singular grazing views and bound or reject the approximation. This is a sampling error estimate, never a larger allowed contact gap. If wheels detach in close views, try tighter validated fits or a small landing-gear refinement whose coverage replaces its owner. Never add a fixed black blob.

### Joint phase and local refinement

**B3 · Find missing geometry before bias.** Use [the analytical controls](../../research/native-shadows-2026-12-11/landing-review.md#sampling-counterexamples). For each registered critical part, projection, orientation and pose, translate the relative grid by (i,j)/64 pitch for i,j from 0 to 63. An axial GPU sweep with either index 0 or 32 covers 252 unique pairs. Run the full 4,096 pairs on CPU offline for the isolated projected geometry. Retain phase, projected feature, missed area, excess area and depth order. Include the authored wire cross section. Probe just inside and outside a center crossing as well. Finite samples give empirical coverage only.

Replay on device the union of the axial set, each part's worst loss, excess, gap and longest-miss boundaries, plus the documented positive and negative controls. Break score ties by increasing (i,j). Freeze selection from both implementations and share it between arms. Recheck the actual packed phase. A snap that collapses two requested cases reduces the tested set. Never charge this search to active flight.

**B3a · Bounded hard-shadow experiment after a reproduced miss.** Project current full-detail gear triangles into the light plane and conservatively bin their footprints plus numeric error. Mark affected receiver tiles without using sampled depth to decide whether the thin feature exists. Start with an exhaustive gear list inside the marked tiles. Test original triangles at each actual receiver ray, retaining nearest upstream depth, material coverage, handedness and self-hit policy. Partition gear from other actor depth before shading. Inside the proven region replace only that gear term, then evaluate the normal actor/world expression once. Preserve full support through tile edges. Do not draw a corrective dark overlay or combine a refined visibility with a map still containing the old gear.

Predeclare a cap for candidate triangles, tiles, memory and query work. On uncertain bounds, overflow or unsupported material, cancel the experiment for the affected view before using the partition. Fall back to the unmodified current full raster control and record the failed quality case. Compare against a larger actor bucket at equal total cost, with displacement, false-positive coverage, p95 and peak bytes. Keep the simplest qualifying result. Expand to PCF only after matching every supported tap.

### Preserve the actor through world fade

The full profile retains an independent aircraft visibility term A through the whole world fade f. For one binary tap the intended answer is `A ((1−f) W + f)`. A merged map with nearest-depth visibility U gives `(1−f) U + f`. Even if U equals AW exactly, the latter adds `f(1−A)`. At half fade a nearer field occluder yields the same depth and owner with or without a second aircraft blocker. The two correct answers are 0 and ½. No additional precision or nearest-owner tag can restore that bit.

1. **Full route.** Try a prequalified enclosing bucket or another complete current split representation. Keep its actor term available even after cancelling RT. Validate pose, support, masks, receiver extent and memory before recording. A previous pose never qualifies. The initial merged world control may be used for a comparison where f is zero throughout the evaluated region and every required caster is captured. Verify projection error separately.
2. **Reduced experiment.** A single map fading all casters together is a different visual profile. Label it `JointFadeLab` in captures and compare the whole band and beyond. Exclude it from full-profile acceptance, automatic promotion and RT backup. If no valid full route remains, use only the [admitted policy](implementation.md#effective-routing) at a safe boundary, counting any loss of service. Otherwise fail the trial.
3. **Rejection test.** Run [the scalar counterexample](../../../research/native-shadows/hybrid.cpp) at f = 0, ½, 1 with neither, either and both blockers in both depth orders. In Q05/Q31 force failed fit and RT cancellation independently. Compare per-sample visibility and linear direct lobes before, during and after each transition against the current full raster control. Charge every standby allocation and rejected frame.

## Compare, then filter once

Use increasing depth. For matching depth grids, combine opaque blockers by nearest depth at each texel. For different grids define common tap offsets Δ_m in **light-plane metres** around the receiver, then transform each tap into each map. Use a positive normalized kernel. Convert all depths to a shared origin before comparing blocker statistics. Bilinear PCF results from separate maps cannot recover the joint visibility.

```text
for each tap j with weight w[j] and common offset delta[j]
    a = actor_visible_at(P, delta[j])                 # 1 outside certified support
    b0 = world_visible_at(P, delta[j], first)
    b1 = world_visible_at(P, delta[j], second)       # overlap only
    b = lerp(b0, b1, split_weight)
    b = lerp(b, 1, world_distance_fade)
    V += w[j] * a * b
```

This is a matched-footprint raster approximation. Use point tests per map in joint regions. A single-map fast path may use hardware PCF only after establishing equivalent coverage at the boundary. The split weight is common to all taps. Do not average raw depths across levels. At hard settings use just the center. With distinct penumbrae at different depths a shared PCF radius is only an approximation. In joint PCSS use the closest blocker per common tap across owners with the **same metric origin**. Never count one caster twice across split overlap. Resolve a complete joint estimate on each valid split and blend the two estimates when search results or filter radii differ. Only distribute the split blend into the per-tap loop for identical kernels and offsets. The multi-direction [reference](qualification.md) is the arbiter.

Counterexample: half the taps blocked by field, the complementary half by wing. True V=0, product of means=0.25, smaller mean=0.5. Duplicating a single half-visible layer instead gives product 0.25 where 0.5 is correct. Accumulate the direct light only once. Where coverage changes route, blend two complete mutually exclusive estimates.

**Optional constant regions.** After the per-tap control passes, [Q39](gpu-routing.md#skip-only-proven-constant-comparisons) can replace an entire vector of one owner's comparisons only when the bound proves every bit. Derive the reference range from actual selected centres. For a rectangular enclosure with centre c and half-size h in texels relative to the receiver, use `zR−bias + g·c ± (|g|·h + E)` with outward error E. A 5×5 query with zR−bias=392, slope (4,0) in code units, selected centre offset (+0.25,0) and stored depth 400 has column references 385,389,393,397,401. Visibility is 0.8. Omitting phase predicts all lit. Recompute c and h independently across grids.

### Hybrid visibility when the other owner uses rays

The [game's ray-traced route](../optional-ray-tracing.md#43-caster-ownership-and-composition) takes the minimum of two visibility results. Use it only as a comparison. For co-registered binary visibility masks A and B over the same light directions, the correct visible fraction is `P(A ∩ B)`. Given only their means a,b, the exact range is `max(0,a+b−1) ≤ P(A ∩ B) ≤ min(a,b)`. The upper bound is exact if the smaller visible set is entirely inside the larger, including a shared hard ray. Distinct owners do not prove this nesting.

For equal-weight n-ray masks there are `4ⁿ` ordered pairs. Each containment direction admits `3ⁿ` possibilities, and the `2ⁿ` equal pairs are counted twice. Thus `4ⁿ−2·3ⁿ+2ⁿ` pairs disprove universal equality. The [executable census](../../../research/native-shadows/adversarial.cpp) verifies all 4- and 8-direction pairs plus specific 16-direction controls. It does not estimate how often scenes hit them.

For a mixed path, require [exclusive contributions](gpu-routing.md#the-ownership-decision) for each receiver and light sample. Keep the raster backup available. Apply [world fade](gpu-routing.md#sampling-and-field-distance) separately from the aircraft. A raster PCF kernel does not automatically correspond to physical disc directions. If sample identity cannot be established, trace all relevant owners for the selected pixels or keep the complete raster solution. Compare the minimum as an explicitly approximate alternative under Q24. Never replace the final color or silently count the same caster twice.

## Bias without detached wheels

Let J map screen steps to light texel coordinates. With subscripts indicating screen derivatives, `D = u_x v_y − v_x u_y`. Estimate the receiver gradient in metres per texel as

`g = ((z_x v_y − v_x z_y), (u_x z_y − z_x u_y)) / D`.

Take derivatives of a continuous light projection before divergent sampling or derive `g=−(N_u p_u,N_v p_v)/N_w` from the geometric normal in light space, with signs matching stored axes. For each **actual sampled center** offset δ_tex, compare `z_ref = z_receiver + dot(g,δ_tex) − b`. Convert the common requested Δ_m to each map, select the texel, then use `δ_tex = (sampleCenter_m − receiverXY_m) / pitch_i` including the rounding shift. In the single flat-section test the correction is `−cot(a) Δu` for Δu in metres. Biasing in normalized camera space would change with the view.

- First classify coverage. [M06–M08](../../research/native-shadows-2026-12-11/math-review.md#m06--lost-coverage) separate missed samples, infeasible bias and representational loss. For a continuous locally affine comparison require `E ≤ b < Gmin−A−E`, using metric error E, target minimum gap along the beam Gmin and worst differential-slope displacement A. Here b denotes bias. If empty, tighten the fit or change representation. Across steps use an independent coverage test.
- Reject nonfinite derivatives, almost parallel screen axes and nearly grazing planes. Start a sensitivity sweep with `abs(D) ≤ 10⁻⁵ max(norm(Jx) norm(Jy),10⁻¹²)` and `abs(N_w) < 0.02`. The angular threshold alone misses anisotropy. Also bound the inverse-Jacobian error with [M07](../../research/native-shadows-2026-12-11/math-review.md#m07--feasibility-before-bias). Prefer a validated geometric plane. Never use a shading normal. Use a bounded fallback slope term or center tap on invalid gradients and qualify the resulting error. Mark each fallback in debug output.
- Quantization floor for D16 is proportional to `(z1−z0)/65535`. A 300 m span costs 4.58 mm per code. Reserve the top code after rounding. Subtract layer-local origins before narrowing and keep full sampling precision through the empty test. For D32F use local representable spacing times the span plus measured transformation error. Test 1/2/4 depth steps, a separately capped slope sweep and zero raster bias first. Never silently stack raster, normal and receiver offsets. Losing the wheel gap or thin struts fails even with zero acne.
- A single hardware comparison reference covers several texels. It cannot perform exact per-texel correction. Use manual comparison for the validation build, high slopes and overlapping heterogeneous footprints. Test two-sided thin sheets separately from closed solids.

## Filtering ladder

1. Hard point → manual four comparisons → qualified hardware 2×2. Prefer single-sample depth. MSAA on the output is a separate decision.
2. For smooth single layers try Castaño's separable kernel `[1,3,4,3,1]/12`. Let `s=fract(uv*M−0.5)`. Zero-extend k indexed −2…2. Form six weights `q_i=(1−s)k_i+s k_(i−1)`, i=−2…3. Pair neighbors. Each bilinear lookup sits at `i+q_(i+1)/(q_i+q_(i+1))` relative to the preceding center, weighted by the pair sum. Cross three pairs per axis. With normalized k the weights sum to one. Only the raw integer variant needs division by 144, once. Nine bilinear comparisons replace 25 under a fixed reference with linear comparison filtering. Test the actual hardware interpolation. The CPU result establishes the algebra only.
3. Optional near-field PCSS. Use the **diameter** 0.53° for the solar experiment, `k=tan(0.53π/360)≈0.00462516`. In an orthographic map search raw depths within `min(Rcap,k max(0,zR−zNearCaster))`. At each common tap count the closest valid upstream blocker across all owners once in shared depth metres. Use `r=min(Rcap,k max(0,zR−mean(zBlocker)))`, then convert to texels per layer. At 10 m **along the beam**, radius ≈46.25 mm on a light-normal plane. No division by absolute blocker depth. Use the actual moon parameter if available, otherwise PCF. Try eight search and twelve filter taps, deterministic patterns, narrow PCF for empty or subtexel searches. Report saturation, early-outs and dual-map reads. Check [M04](../../research/native-shadows-2026-12-11/math-review.md#m04--inclined-strip) even for one blocker plane. Reject unstable or energy-losing cases.
4. For a straight edge at normalized signed distance t toward the lit side, a uniform slope-disc gives `F(t)=1/2+(asin(t)+t sqrt(1−t²))/π` after clamping t to [−1,1]. This checks the normalized edge shape. The separate 10 m dimensional test catches radius/diameter errors. Compare real occluders against multi-ray integration. Use [the finite-cap moment](../../research/native-shadows-2026-12-11/field-review.md#finite-sun-on-a-tilted-surface) for the uniform straight-edge diffuse control. Limb darkening, general materials and complex occlusion require separate integration.

## Numerical gates A–F

[Derivations and counterexamples M01–M17](../../research/native-shadows-2026-12-11/math-review.md) · [Numeric vectors](../../../research/native-shadows/math-vectors.json) · [Work packages](work-packages.md) · [Qualification](qualification.md)

A passing vector covers only its inputs.

| Gate | Current evidence | Remaining work |
| --- | --- | --- |
| A · References | A1 frozen CPU cases and A2 synthetic statistics run in CTest. | Live pair admission and A3 packed device transforms and depth. |
| B · Hard shadows | B1–B2 procedural controls and B3 phase and contact tests exist. B3a has a bounded CPU experiment. | Verify moving coverage, resolve B3 losses and establish a feasible B4 bias interval. |
| C · Allocation | M03 and M14 test the arithmetic. | C1–C3 need matched layouts, real views and weak-device measurements. C4 is conditional. |
| D · Finite sources | [Horizon control](../../../native/README.md#geometric-horizon) covers part of D1. | D1 material integration, D2 soft raster and D3 rays are optional. |
| E · Exposure | M12–M13 cover synthetic motion. | E1–E3 need actual phase histories, integrated lighting and pilot review. |
| F · Promotion | The [fixed-tape reader](../../../tools/shadows/README.md#native-pair-admission) covers part of F1. | F1–F3 require complete comparisons, independent confirmation and release evidence for each proposed promotion. |

### A · Build the independent references

Run the [CPU suite](../../../native/README.md#build-and-run) for all 17 rows. The [reader](../../../native/tests/shadows/math_vectors.py) passes only the named inputs to C++. The [negative controls](../../../native/tests/shadows/math_admission.py) exercise bad inventories and values, a missing measurement, swapped percentiles and repeated looks.

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| A1 | QA, 0.1 | Freeze the M vectors and units. Put C++20 tests under `native/tests/shadows/`. Use finite double inputs, exact integer checks, a per-case absolute tolerance and an independently computed result. Reject NaN, negative tolerances, absent IDs, duplicate rows and an unknown schema. Keep the JSON outside runtime content. |
| A2 | QA and performance, 0.2 / H01 | Implement M15 and M16 on synthetic tapes before real clocks. Inspect a deliberate swapped percentile, repeated-look test and missing measurement. Freeze camera, light direction, source units, coordinate basis, crop, adverse translations, exposure clock and error budget. |
| A3 | Platform, 1.2 setup, 1.3 readback | Run M01 and M08 through packed Vulkan and Metal transforms and actual depth readback. Probe each boundary, reversed view orientation, large origins, last legal depth and empty. Sweep signs of exact half ties. Out-of-bounds, stale generation or a sentinel collision blocks that format and path. |

### B · Establish the hard-shadow domain

B1 and B2 have [procedural fitting and culling tests](../../../native/README.md#cascade-fitting). B3 includes [joint phases](../../../native/README.md#stik-phase-search), [device replay](../../../native/README.md#stik-phase-atlas) and [bounded CPU refinement](../../../native/README.md#bounded-gear-refinement). The [edge results](../../../native/README.md#nose-tire-edge-check) keep B3 open. An M07 vector does not establish B4 on a moving aircraft.

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| B1 | World, 2.1–2.2 after A3 | Implement the [strict fit](#coordinates-and-stable-bounds) in double. Compare corner mean and M02 only on eligible projections. Check every expanded corner and actual sample address after upload. Sweep FOV across the far-center transition. Reject a bucket that exposes a border on zoom. |
| B2 | World, 2.3 / H04 | Full draw first, then coarse bounds, then optional M05 distance. Compare accepted IDs to brute intersections including tangents and behind-apex spheres. An uncertain bound admits the caster. Profile the extra arithmetic and survivors per view. |
| B3 | Geometry, 3.1–3.2a | Run the [early Stik screen](gpu-routing.md#raster-first-on-weak-devices) at 3.2a. Run M06 roof pair and translated ribbons before any slope sweep. Test the Stik tire, wire and sleeve through [joint phase translations](#joint-phase-and-local-refinement) and grid rotations at 2°, 5° and 30°. Keep the reference caster list independent of the map. If coverage vanishes, refine the fit or test exact triangle bins on a bounded region. A bin overflow returns to a qualified complete path before use. |
| B4 | Lighting, after B3 | Reproduce M07 with the true common-tap offset. Save coverage class, depth codes, minimum preserved gap, transform error, estimated gradient error and chosen bias. Verify both ends of the feasible interval. Empty interval, uncertain geometry or discontinuity blocks a bias-only fix. |

### C · Spend the raster budget

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| C1 | Aircraft, after B4 and the 3.2a screen | Hold pitch and samples fixed first. Compare the fully padded control and M03 virtual border including centers outside the texture. For each requested tap record logical address, valid owner, lit weight and any fetch. Require the same result for the same represented depths. Only then compare equal-byte layouts with different pitch. |
| C2 | Rendering, 5.1 / 6.1–6.2 | Reproduce the 81 M14 profiles offline. Refit using actual main, magnifier, overlap and reflected receivers. Use conservative bounds or mark empirical coverage. Retain the [proposed Medium control](qualification.md#budgets-to-test). Compare the winner with packed and padded backing, including frame overlap, transitions and heap high water. No per-frame size search. |
| C3 | Device team, after C2 | On the weakest supported device try the simplest passing hard or narrow PCF path first. Verify Off and low-memory recovery. Measure CPU scheduling and complete GPU intervals. A quality loss in a different view, exceeded cap or allocation churn rejects the proposed switch. No default changes from synthetic scores. |
| C4 | GPU, optional within 6.2 after C3 | Run [Q39 with and without a block summary](gpu-routing.md#skip-only-proven-constant-comparisons). Start with the existing skips. Validate all substituted bits, then sweep occupancy and kernel size. An 8×8 reduction is a candidate for measured wide kernels only. Reopen on a format, phase, support or driver change. |

### D · Qualify finite sources independently

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| D1 | Lighting, 4.4 / 6.3 | Prove unit, zero and constant-radiance limits. Run [Q38](lighting.md#geometric-horizon) at the geometric and shading horizons separately. Compare [per-lobe integration](lighting.md#one-direct-light-evaluation) to the hard scalar path using M09–M11. Save RGB lobes before tone mapping, geometric visibility, quadrature error and factorization error independently. Keep the cheap hard path available. |
| D2 | Raster, 6.3 after C1 | Compare PCF and PCSS against M04. Change only blocker model or support per trial. Track edge displacement, energy and search saturation. Decline the warp if the blocker plane or denominator is uncertain. |
| D3 | RT, H06–H08 after D1 | Freeze per-direction hits, then test lobe transport with identical masks, then compare sampling with M17. Check both closed-edge hits and mirrored counts before aggregating errors. Keep raw errors separate from any reconstruction. Rotate the strip and vary its width and distance. Retain raster on mixed coverage or tier budget failure. D2 is independent of RT. |

### E · Integrate propeller exposure

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| E1 | Vehicle presentation, 4.5–4.6 | Publish timestamped phase segments with the frame lease. Check strict time order, shutter coverage, holds, reversals, multi-turn signed phases, installation generation and epoch. Missing history uses instantaneous geometry and a reason code. |
| E2 | Lighting and QA, 6.3 after E1 | Compute the M12 prefix integral. Target absolute occupancy error ≤10⁻⁴ for the 16-segment synthetic trajectory against its continuous truth. Check the discrete implementation against the tighter JSON target. Verify joint time occupancy on two overlapping rotors. |
| E3 | Pilot QA, after E2 | Match M13 mean and first harmonic on the synthetic sequence. Test altered frame pacing and shutter length. Report signed bias and maximum error on stable tracks as well as flicker. Score a deliberately softened display mode separately. Preserve physical time and replay state. |

### F · Confirm or roll back

| Subphase | Owner and dependency | Implementation and exit |
| --- | --- | --- |
| F1 | Performance, 6.1–6.3 / H09 | Run the existing paired screens, A/A and quality gates. Reject missing data or a mismatch in required pass inventory. Require separate [display evidence](qualification.md#contact-and-display-acceptance) for a live claim. Explore freely, label the selected candidate and freeze a fresh holdout. |
| F2 | QA, 7.1 / H10 | For a typical ≥5% speed claim use the [fixed confirmation rule](../../research/native-shadows-2026-12-11/math-review.md#m16--confirmation-after-exploration). Propose 13 wins in 18 independent pairs if the design assumes 80% win probability. Preserve the separate device and sustained schedules. A named hitch repair needs direct reproduction and elimination of that hitch. |
| F3 | Release, 7.2 | File a per-device report with the failed mutation, passing evidence, measured headroom, worst crop, selected fallback and reason for each withheld mode. Keep a rejected variant off. Reopen the first failed subphase when geometry, storage layout, driver or lighting assumptions change. |

Each result carries `case_id, input_hash, variant, reference_measure, units, expected, observed, bound, validity, reason, frame_key, device, build`. Never import a JSON double tolerance as a shipping image threshold.
