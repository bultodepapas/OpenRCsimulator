# Light-space math and visibility

[VQ-04b-S03/S04/S05/S07 · Delivery order](README.md) · [Research 01–03, 11–13, 17, 20–23 and 30](../../research/native-shadows-2026-12-11/investigations.md) · [Executable checks](../../../research/native-shadows/README.md)

All lengths below are metres unless marked otherwise. These are proposed conventions for both native backends. Match physical light and stable cues, not legacy pixel values.

## Coordinates and stable bounds

1. Decode the detached NED position as `(east, -down, -north)`. With the same signed permutation M compute `R = M R_ned transpose(M)`. The visual root is `cg_world − R cg_model`. Apply the installation transform, pivot hierarchy, instance scale and deformation in the same order in color and depth. Convert once. Physics is never rounded to a render type.
2. Use double precision for world origins, bounds and light fits. Let L point **to** the selected source and W = −L point down the light rays. Project the previous U onto the plane perpendicular to W, normalize, then V = W × U. At startup or degeneracy use the least-aligned cardinal axis projected into the plane, ties X/Y/Z in order. On discontinuities reset the basis and caches. Preserve U while paused. For a seek, restore the recorded basis or reinitialize with a new history generation.
3. In each layer use `u=dot(P−O,U), v=dot(P−O,V), z=dot(P−O,W)`. Absolute light-plane centers are snapped **before** subtracting the floating origin. Compute receiver UV as `0.5 + (u,v)/side_m` in canonical coordinates with +V up. Exactly one backend transform maps raster and sample coordinates to its texture convention. Camera reverse Z, if present, never changes the light comparison. Front face and normal orientation must agree for mirrored instances.
4. Depth increases away from light. Fit conservative extrema z0,z1 including caster motion and numerical guard. Encode `d=(z−z0)/(z1−z0)` in [0,1], clear 1, write LESS, sample lit for `reference ≤ stored`. Keep real casters strictly below 1 even after quantization. Reject nonfinite inputs, flat spans without padding and invalid extents before upload. A diagnostic layer may distinguish cleared and out-of-coverage samples.
5. For an ordinary perspective view let n be the positive camera near and f the smallest applicable camera far, selected distance and activity cap. Resolve Auto explicitly. Reject an empty interval. For i=0…N and t=i/N use

   `s_i = (1−λ)(n + t(f−n)) + λ n (f/n)^t`.

   Compare λ = 0.5 and 0.75 with a fixed baseline. Use linear partitions for orthographic views. Use positive camera-axis depth, never radial distance. Build the eight corners of each **unjittered**, overlap-expanded slice from the actual projection including off-axis offsets. Start overlap at 5% of the smaller adjacent slice length on each side of a boundary. Smoothstep across that overlap. Fit both slices to it. Outside final coverage fade world visibility toward one over a declared band. Test aid and aircraft routes separately.
6. Let C be the average of corners and R the maximum corner distance from C. Keep R invariant under rigid camera motion at a fixed lens, using view-local corners to avoid cancellation. For M pixels and g texels of total support per side choose `p = 2R/(M−2g−1)`, snap each absolute light-plane coordinate of C to the nearest multiple of p, and use side Mp. Round exact half ties away from zero. Reject M ≤ 2g+1. The inequality `R + p/2 + gp ≤ Mp/2` leaves room for both sampling and snapping. If additional support b is specified in metres replace R with R+b. Cap support explicitly, including PCSS search and bilinear reach, before fitting. Count clamps. For the paired kernel reserve at least three texels.
7. On zoom-out enlarge immediately or use a prewarmed enclosing size bucket. On zoom-in keep the old enclosing bucket during hysteresis. Reset on lens mode, camera cut, origin, light identity or basis discontinuity. A slowly changing source still changes the projection. Rebuild affected layers or prove a bounded reprojection error. No snapping guarantee applies across rotations of L, changed lens or size buckets.

## Caster admission and the aircraft inset

Build a separate caster hierarchy. Find potential receiving points from the expanded camera slice, optional reflected views and all relevant materials, including water skipped by a depth prepass. Sweep the receiver volume **toward** L to the finite scene boundary. In the light frame use the expanded receiver XY box and retain upstream casters whenever `zCasterMin ≤ zReceiverMax + margin`. Expand XY for the maximum supported penumbra, bias and animation. Test using actual instance bounds or an inflated aggregate. For inward plane `n·x+d ≥ 0`, a box with center c and half-extent e lies outside only if `n·c+d+abs(n)·e < −ε`. A missing bound triggers inclusive submission or a rejected asset. Camera frustum and camera Hi-Z alone are invalid shadow cullers.

At elevation a, horizontal travel on a flat surface is `h cot(a)`. At 5°, 20 m gives 228.60 m. A 100 m pilot radius is not an upstream caster rule. Avoid division by the horizon angle in culling. Disable directional work at zero direct contribution. For positive low-angle light prefer the finite swept volume.

**One controlled vehicle per active world and source.** Start with an articulated bounding sphere or precomputed conservative set enclosing deployment extremes, blades and expected damage states. Refit if scale or topology changes. Snap a light-aligned orthographic tile about that center. Reserve 256²/512² as first experiments, include the support margin, and log occupied pixels, slope and projected pitch. Use the actor's current generation, never the previous footprint. Allow a larger next bucket when the fit grows. A detached fragment becomes an ordinary dynamic caster in the same transaction that removes it from the parent.

- Split the complete caster set into field and controlled actor **before** issuing draws. Draw other actors, obstacles and terrain in the world layers. Draw the chosen actor in the inset, including its own surfaces. The actor still receives field visibility. Static and dynamic membership are orthogonal to this partition.
- A caster-only tile fits z to the caster, including quantization padding. A receiver farther downstream can be valid far beyond z1. Test the raw empty value first. Compare in metres or clamp the reference after bias to [0,1] with strict sentinel reservation. Never reject merely because receiver depth exceeds one. Out-of-footprint rays are lit **only** if the complete actor and reachable filter footprint were covered. Distinguish a certified miss from an invalid tile.
- The surface being shaded supplies the world point. Roof, tilted bank, ground, strut, canopy receiver and lake each evaluate visibility at their own depth. No vertical terrain search. A lit roof can occlude the ground independently. A translucent water surface and bed have separate paths.
- If the inset is invalid before submission, rebuild the world lists with the actor included. Outside world reach this degrades coverage and must be reported. If a failure occurs after submission, discard the incomplete result and use an explicitly qualified reduced route at the next safe boundary. Never sample a recycled layer.
- Test equal-cost alternatives using the same allocation allowance. For a 3 m **total** tile at 512², pitch is 5.86 mm perpendicular to the light and 67.2 mm on horizontal ground at 5°. At 20 m AGL the 5° beam spans 229.47 m. A full solar radius then needs about 1.061 m or 181 texels, leaving under 0.44 m per side for a centered caster and snap. Grow the bucket, explicitly clamp with telemetry, or switch to narrower PCF. The bound grows as `p/sin(a)`. If wheels detach in close views, try tighter validated fits or a small landing-gear refinement whose coverage replaces its owner. Do not improve a screenshot with a fixed black blob.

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

This is a matched-footprint raster approximation. Use point tests per map in joint regions. A single-map fast path may use hardware PCF only after establishing equivalent coverage at the boundary. The split weight is common to all taps. Do not average raw depths across levels. At hard settings use just the center. With distinct penumbrae at different depths a shared PCF radius is only an approximation. The multi-direction [reference](qualification.md) is the arbiter.

Counterexample: half the taps blocked by field, the complementary half by wing. True V=0, product of means=0.25, smaller mean=0.5. Duplicating a single half-visible layer instead gives product 0.25 where 0.5 is correct. Accumulate the direct light only once. Where coverage changes route, blend two complete mutually exclusive estimates.

## Bias without detached wheels

Let J map screen steps to light texel coordinates. With subscripts indicating screen derivatives, `D = u_x v_y − v_x u_y`. Estimate the receiver gradient in metres per texel as

`g = ((z_x v_y − v_x z_y), (u_x z_y − z_x u_y)) / D`.

Take derivatives of a continuous light projection before divergent sampling or derive `g=−(N_u p_u,N_v p_v)/N_w` from the geometric normal in light space, with signs matching stored axes. For each **actual sampled center** offset δ_tex, compare `z_ref = z_receiver + dot(g,δ_tex) − b`. Convert the common requested Δ_m to each map, select the texel, then use `δ_tex = (sampleCenter_m − receiverXY_m) / pitch_i` including the rounding shift. In the single flat-section test the correction is `−cot(a) Δu` for Δu in metres. Biasing in normalized camera space would change with the view.

- Reject nonfinite derivatives, almost parallel screen axes and nearly grazing planes. Start a sensitivity sweep with `abs(D) ≤ 10⁻⁵ max(norm(Jx) norm(Jy),10⁻¹²)` and `abs(N_w) < 0.02`. Never use a shading normal. Use a bounded fallback slope term or center tap on invalid gradients. Mark each fallback in debug output.
- Quantization floor for D16 is proportional to `(z1−z0)/65535`. A 300 m span costs 4.58 mm per code. For D32F use local representable spacing times the span plus measured transformation error. Test 1/2/4 depth steps, a separately capped slope sweep and zero raster bias first. Never silently stack raster, normal and receiver offsets. Losing the wheel gap or thin struts fails even with zero acne.
- A single hardware comparison reference covers several texels. It cannot perform exact per-texel correction. Use manual comparison for the validation build, high slopes and overlapping heterogeneous footprints. Test two-sided thin sheets separately from closed solids.

## Filtering ladder

1. Hard point → manual four comparisons → qualified hardware 2×2. Prefer single-sample depth. MSAA on the output is a separate decision.
2. For smooth single layers try Castaño's separable kernel `[1,3,4,3,1]/12`. Let `s=fract(uv*M−0.5)`. Zero-extend k indexed −2…2. Form six weights `q_i=(1−s)k_i+s k_(i−1)`, i=−2…3. Pair neighbors. Each bilinear lookup sits at `i+q_(i+1)/(q_i+q_(i+1))` relative to the preceding center, weighted by the pair sum. Cross three pairs per axis and divide by 144 for unnormalized k. Nine bilinear comparisons replace 25 under a fixed reference with linear comparison filtering. Test the actual hardware interpolation. The CPU result establishes the algebra only.
3. Optional near-field PCSS. Use the **diameter** 0.53° for the solar experiment, `k=tan(0.53π/360)≈0.00462516`. In an orthographic map search raw depths within `min(Rcap,k max(0,zR−zNearCaster))`. At each common tap count the closest valid upstream blocker across all owners once in shared depth metres. Use `r=min(Rcap,k max(0,zR−mean(zBlocker)))`, then convert to texels per layer. At 10 m **along the beam**, radius ≈46.25 mm on a light-normal plane. No division by absolute blocker depth. Use the actual moon parameter if available, otherwise PCF. Try eight search and twelve filter taps, deterministic patterns, narrow PCF for empty or subtexel searches. Report saturation, early-outs and dual-map reads. Reject unstable or energy-losing multi-blocker cases.
4. For a straight edge at normalized signed distance t toward the lit side, a uniform slope-disc gives `F(t)=1/2+(asin(t)+t sqrt(1−t²))/π` after clamping t to [−1,1]. This checks the normalized edge shape. The separate 10 m dimensional test catches radius/diameter errors. Compare real occluders against multi-ray integration. A finite solar cap, limb darkening, inclined surfaces and complex occlusion are outside that closed form.
