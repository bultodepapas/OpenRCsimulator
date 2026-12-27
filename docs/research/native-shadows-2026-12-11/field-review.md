# Native shadow field review

**13 December 2026 · VQ-04b-S03/S05/S07/S08/S11** · [Plan before review](https://github.com/bultodepapas/OpenRCsimulator/tree/f02f460405fe15f9937946e03d9c721b59b72db0/docs/plans/native-shadows) · [Compared main](https://github.com/bultodepapas/OpenRCsimulator/tree/79b4c0820b36fe3e265a958ff529f91ee9814262) · [Current sequence](../../plans/native-shadows/README.md) · [Reproduce](../../../research/native-shadows/README.md)

**Decision.** Keep the full-detail Stik and a split raster control. First prove sidedness on a flexed surface. Keep hard shadows first and a direct four-tap comparison for low-cost filtering. Measure a block depth summary only where wide fixed filtering already dominates. A source review and offline C++ tests support these changes. No standalone frame, timing result or pilot acceptance was produced.

## What main now supplies

The first read at [07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/tree/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) was followed by the [next 12 commits](https://github.com/bultodepapas/OpenRCsimulator/compare/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6...79b4c0820b36fe3e265a958ff529f91ee9814262). The second pass added the updated [VQ-RTL baseline](../../plans/optional-ray-tracing.md#64-later-tiers), the flash pool and its source stop. Use the following evidence only for its named build.

| Boundary | Evidence checked | Consequence |
| --- | --- | --- |
| Player selection | [Resolver](../../../app/render/ray_tracing/settings.gd), [persistence](../../../app/app_state/display_preferences.gd) and [S3 saved launches](../ray-tracing/VQ-RT-S3/README.md#the-player-route-on-a-real-gpu) | The saved route ran on the 3060 Ti candidate and 3090 build. The later run table supersedes the one-card caveat for that test. The Windows 1.400 → 1.447 ms scripted frame median across three pairs says little about first use, mirrors or pilot acceptance. Apply [Q30](../../plans/native-shadows/gpu-routing.md#persistence-and-evidence). |
| Full cost | [S7 run 13](../ray-tracing/VQ-RT-S7/README.md#run-13-patch-0018-and-the-repairs) and [S8](../ray-tracing/VQ-RT-S8/README.md#sky-occlusion-reach) | RTX 3090 frame p50 differences against lane Off were +0.340 ms at 1080p and +0.662 ms at 4K on patch 0018. Run 19 at golden hour used a 5 m override (+0.57 ms at 1080p). The p95 result was unsettled. Repeat with the current default, patch inventory and a free device. These numbers cannot establish a native pass budget. |
| Pilot surroundings | [S9](../ray-tracing/VQ-RT-S9/README.md), [motion proxies](../../../app/render/ray_tracing/motion_proxies.gd), [field coverage](../../../app/render/ray_tracing/static_casters.gd) and [controller](../../../app/render/ray_tracing/controller.gd) | GPU cloth evidence was paused. Reproduce motion, technique changes and partial compound ownership before trusting the proxy. A nonempty scene can still miss the Stik. |
| Local light costs | [Aircraft grant](../../../app/render/lighting/lighting_scene_budget.gd), [field selector](../../../app/render/landscape_upgrade/airfield_lighting.gd), [club fixtures](../../../app/render/landscape_upgrade/club_fixtures.gd), [controller selection](../../../app/render/ray_tracing/light_selection.gd), [0019](../../../tools/graphics/raytracing/patches/0019-openrc-rt-native-light-sources.patch) | A source grant, a raster face grant and a traced source have different costs. Test an unavailable ID limit, an ambiguous positional pair and a re-used [flash slot](../../../app/scenery/ambient/fireflies.gd) under Q40. |
| Display timing | [Flight order](../../../app/main.gd), [Metal cloud jobs](../../../app/render/cloud_shadow_map.gd) and [realism audit](../ray-tracing/VQ-RTL-01/README.md) | Close the input transaction after camera and lamp updates. Time first-use work, asynchronous retirement, active GPU work and observed display separately. Keep moving direct shadows free of history. |

## Finite sun on a tilted surface

**Q38.** [PBRT figure 9.2](https://pbr-book.org/3ed-2018/Materials/BSDFs) explains how shading normals can admit light from behind geometry. [Disney's terminator study](https://disneyanimation.com/publications/taming-the-shadow-terminator/) motivates checking the visible transition as well. [NVIDIA's offset analysis](https://developer.nvidia.com/blog/solving-self-intersection-artifacts-in-directx-raytracing/) treats finite precision separately. Do not import its device constants without validation. The [lighting rule](../../plans/native-shadows/lighting.md#geometric-horizon) keeps these three issues distinct.

Take a uniform cap of half-angle α=0.265° centred on L. Use orthogonal U in the direction of increasing elevation with respect to the receiver and V=L×U. Let `x=(ω·U)/(ω·L)`, `k=tan α`, `s=sin α`, `c=cos α`. Let `N(b)=sin b L + cos b U`. Here β and γ are the geometric and shading elevations respectively, both inside (−90°,90°). The fixture uses a constant diffuse factor divided out of the result. Measure energy relative to πs² at unit radiance.

For a cut `x > tk`, the vector moment of the visible cap is `Z(t)L + X(t)U`. Use the boundary form `∫ ω dΩ = ½ ∮ ω × dω` as in the vector irradiance construction in [Arvo, chapter 3](https://www.cs.cornell.edu/courses/cs667/2005sp/readings/ArvoThesis.pdf). The following circular-rim evaluation is specific to this fixture.

- For −1<t<1 let `q=acos t`, `y=s sin q`, `h=hypot(c,st)` and `d=atan2(y,h)/h`. On the rim use `ω=cL+s(U cos φ+V sin φ)` from −q to q. The half cross integral gives `s²q L − cy U`. The closing great-circle arc spans twice atan2(y,h), adding `−st d L + cd U`.
- Thus `Z=s²q−st d` and `X=c(d−y)`. Return (πs²,0) at or below −1 and (0,0) at or above 1. For a visible interval [l,r] of x/k, raise l to `max(l,−tan β/k,−tan γ/k)`. Empty intervals have zero response. Otherwise use `[(Z(l)−Z(r))sin γ + (X(l)−X(r))cos γ]/(πs²)`.
- [grazing.cpp](../../../research/native-shadows/grazing.cpp) independently integrates `max(0,sin γ+x cos γ)/(1+x²+v²)²` over the front-side slope disc. The two powers of the denominator combine the solid-angle Jacobian and cosine. Integrate v analytically and apply composite Simpson after `x=k cos θ`, splitting at both horizons. Use binary64. Subtracting nearly equal arc terms in binary32 is unsafe. This control assumes coplanar normals and a straight cut. General visibility and glossy response require the direction-resolved reference.

| Input | Expected | Wrong shortcut |
| --- | ---: | --- |
| β=−1°, γ=29°, clear source | 0 | Shading normal alone admits 0.484810 |
| β=0°, γ=30°, clear source | 0.250849990321 | Centre-only rejection loses the upper half |
| β=α, γ=0°, clear source | 0.000981484281 | A centre-only shading cosine vanishes |
| β=γ=α, mirrored outer segments [0.5,1] and [−1,−0.5] | 0.333330680 and 0.057668591 of unobstructed diffuse | Both have slope-area fraction 0.195501109 |
| [M04](math-review.md#m04--inclined-strip) at 2° | 0.020676241 of unobstructed diffuse | The slope-area result 0.02358149 measures a different quantity |

In M04 the geometric normal points toward decreasing u. The escaping positive slope in that section is negative along U here. Evaluate the lower segment ending at `−1/(1+k cot 2°)`. Mirroring that sign changes the expected diffuse energy.

## When a depth summary pays for itself

**Q39.** [GPU Gems 2 chapter 17](https://developer.nvidia.com/gpugems/gpugems2/part-ii-shading-lighting-and-shadows/chapter-17-efficient-soft-edged-shadows-using) describes adaptive branching. A few agreeing probes can miss a wire between them. [Microsoft's filtering discussion](https://learn.microsoft.com/en-us/windows/win32/dxtecharts/cascaded-shadow-maps) explains why the comparison result matters. [Chen et al.](https://dspace.mit.edu/entities/publication/bce6beb1-7e68-47b1-a90a-0742fe0bca26) use min/max bounds for a different volumetric problem. Here we test one level of 2D blocks against every required point comparison.

[tiles.cpp](../../../research/native-shadows/tiles.cpp) uses three 127² maps with 8² blocks including partial edges, a 123² sweep and five values each of world fade and split weight. It tests each active owner before joining. Fixed four-tap and 25-tap boxes use integer point comparisons. Skip worlds with exactly zero weight in **both** cost columns. The reference still evaluates every bit for verification. Counts exclude auxiliary controls.

| Fixture | Owner queries resolved / active | Direct reads without table | Remaining depth reads | Pair reads | Nominal bytes without → with cold table |
| --- | ---: | ---: | ---: | ---: | ---: |
| Shapes, 4 taps | 30,743 / 34,435 | 137,740 | 14,768 | 43,354 | 275,480 → 302,798 |
| Checker, 4 taps | 0 / 34,435 | 137,740 | 137,740 | 43,354 | 275,480 → 548,742 |
| Shapes, 25 taps | 29,401 / 34,435 | 860,875 | 125,850 | 76,267 | 1,721,750 → 656,614 |
| Checker, 25 taps | 0 / 34,435 | 860,875 | 860,875 | 76,267 | 1,721,750 → 2,126,664 |

For a hypothetical packed D16 pair use `2 × remaining + 4 × pairs + 2 × 48,387 + 4 × 768`. The last two terms read three complete source maps and write three 16² tables. The C++ oracle uses two ints for a range. These counts model operands only. Caches, stores, wave divergence, early depth, padding and transitions can reverse the ordering. A cold table already loses in both four-tap examples. In particular, 89% of queries resolved in the four-tap shapes test does not imply a saving. Require [6.2a–d](../../plans/native-shadows/gpu-routing.md#skip-only-proven-constant-comparisons) before enabling any profile.

[Vulkan reduction samplers](https://docs.vulkan.org/refpages/latest/refpages/source/VkSamplerReductionMode.html) cover only their defined footprint. Do not infer an arbitrary 8² reduction from a filtered lookup. Follow the [depth-to-compute dependency](https://docs.vulkan.org/guide/latest/synchronization_examples.html) and include the return to fragment reads. [Apple memoryless targets](https://developer.apple.com/documentation/metal/mtlstoragemode/memoryless) cannot carry depth across passes. [FidelityFX tile classification](https://gpuopen.com/manuals/fidelityfx_sdk/techniques/denoiser/) works on a noisy shadow mask. It supplies no geometric clearance proof for an unseen direction.

## Verification and limits

On Linux x86-64 with GCC 14.2.0, the [documented commands](../../../research/native-shadows/README.md) passed all nine executables in release and ASan/UBSan with leak detection off. The mutation run rejected 108 faulty variants with the required diagnostic, accepted one harmless permutation and matched five M17 rows. The 87,021 checks belong to reference.cpp alone.

- Q38 compared 4,896 intervals over nine elevations, four normal offsets and 136 intervals on a 17-point grid. Maximum absolute difference from the 512-panel integration was 4.90×10⁻¹² or less. The 256-to-512 difference remained below 10⁻⁹. The independent review prompted a separate partial shading-horizon case.
- Q39 retained the signed-slope, strict equality, fractional phase, stale-generation, empty-sentinel, missing neighbour, interior wire and overlap mutations after the first review found one-axis shortcuts could escape. The bulk sweep uses equal pitches and centred anchors. The phase checks are separate. Packed GPU transforms, real foliage, moving cloth, receiver images, qualified fallbacks, sustained timings and pilot acceptance remain open.
