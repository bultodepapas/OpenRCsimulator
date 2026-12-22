# How production renderers spend their shadow budget

**13 December 2026 · VQ-04b-S00–S12** · [Trial order](../../plans/native-shadows/qualification.md#optional-quality-experiments-q41q45) · [Earlier thirty investigations](investigations.md) · [Reproduction commands](../../../research/native-shadows/README.md)

A distant mountain, a wheel and the reflection of the wheel pose different visibility questions. Work backwards from the missing cue. The strongest transferable ideas are a stable outer fit for a stationary pilot, independent aircraft resolution and a separate solution for distant terrain only if the field actually needs it. Two tempting shortcuts failed synthetic tests below. No new simulator, display or GPU measurements were collected here.

## What changed in OpenRC

Compared [the last integrated main revision](https://github.com/bultodepapas/OpenRCsimulator/compare/79b4c0820b36fe3e265a958ff529f91ee9814262...53a607fad64c40b96eb9060af324f570dcf45ad4) with main through **53a607f**. Six upstream commits update 65 paths. The following existing results change what this plan should test.

- [VQ-RTL-V1e](../ray-tracing/VQ-RTL-V1e/README.md) isolates an engine reflection defect on Windows RTX 3090. In a fixed sample the red face darkens from 0.18368 to 0.09926 in decoded display luminance. All 289 pixels of its reflected crop are unchanged. Test visibility from the **secondary hit** toward the sun, compare the raw direct component there, then compare the image. Do not apply pilot-eye visibility to the reflected image. Repeat the swapped UV negative control, which failed on all 225 interior hits despite passing the earlier checks. See [Q11 and H04](../../plans/native-shadows/gpu-routing.md#match-the-current-realism-experiment).
- [SC-FIREFLY-RT, run 29](../scenery-investigations/SC-FIREFLY-RT/README.md) reports a visible flash but equal changed pixels across Full and Off at its pilot viewpoints. The engine [sprite and lamp setup](../../../app/scenery/ambient/fireflies.gd) separates a noncasting glow, raster shadowless lamps and a traced path. Add a sub-metre FPV or controlled close view, with and without an intervening leaf, to Q40. Record the direct term before exposure. A visible sprite cannot prove an occluded lamp.
- Keep [ambient pass instances](../../../app/scenery/ambient/passes.gd) in their declared view and shadow role. A new detailed model must not silently join the field depth list or acceleration structure through a generic mesh collector. Freeze an appearance and disappearance while checking the contributing instance IDs.

## Shipped techniques and decisions

Each source describes its own renderer. The right column is an OpenRC proposal. Game budgets, layouts and timings do not transfer.

| Production source | Mechanism | Decision for the RC field |
| --- | --- | --- |
| [Microsoft Flight Simulator, Asobo, GDC 2022, p. 79](https://media.gdcvault.com/GDC%2B2022/Speaker%2BSlides/Designing_Terrain_System_Fuentes_Lionel.pdf#page=79) | Aircraft and cockpit get the first cascade. A terrain height map covers a 300 km square for large relief. Small detail also uses screen-space rays. | Borrow the separation of scales. Test ridges behind the pilot before funding terrain traversal. Screen edges, missing depth and overhangs require complete coverage elsewhere. |
| [War Thunder, Gaijin, ground and air battles](https://warthunder.com/en/news/10336-development-eagles-shadow-new-rendering-part-3-en) | Ground battles budget changed static pages over levels of detail. In flight the renderer can trace toward the sun against a compact CPU-prepared set of large objects beyond mapped reach. | Q44 compares static triangle traversal to one extended split for airfield structures. Preserve full detail for nearby struts. Investigate horizontal streaming beneath a high aircraft independently of the shadow test. |
| [The Climb, Crytek, GDC 2017, pp. 68–69](https://media.gdcvault.com/gdc2017/Presentations/Erjavec_Rok_AAAOnVRBudget.pdf#page=69) | Similar panning defects came from missing coverage, absent casters, depth clipping and fit motion. A player-centred fit cost precision. | Q41 logs those four failures separately. Spend that precision only on a coarse layer, with a stationary pilot station. |
| [Hogwarts Legacy, Avalanche, GDC 2024, pp. 63–76](https://media.gdcvault.com/gdc2024/Slides/GDC%2Bslide%2Bpresentations/Hall_Rob_OpenWorldRendering.pdf#page=64) | A projected hull identifies reusable 128 m tiles with a limited refill budget. The talk also describes compromises while the sun changes. | Stress delayed updates in a cut and during sunrise. Require complete coverage and exact eligibility for the current frame. Do not disable the direct source to hide a stale edge. |
| [Call of Duty Infinite Warfare, Infinity Ward, ESM cache](https://www.activision.com/cdn/research/2017_DD_Rendering_of_COD_IW.pdf#page=21) | Static D16 depth can seed an active copy before dynamic geometry and filtering. | Try a fixed night fixture first. Compare fresh draws to copy plus dynamic draws. Include filtering, stores, synchronization and cache misses in the total. A parked aircraft becoming live must leave static ownership. |
| [Killzone 2, Guerrilla, GDC 2009, lighting passes](https://www.guerrilla-games.com/media/News/Files/GDC09_Valient_Rendering_Technology_Of_Killzone_2_Extended_Presenter_Notes.pdf#page=6) | An occlusion query on the affected light volume can suppress unnecessary shadow work on GPU. Farther sunlight cascades can cost less to shade. | Q44 tests complete lamp grants only. A receiver outside the depth prepass invalidates the shortcut. Keep an independent cost record per cascade. |
| [Fortnite on mobile, Samsung and Epic, GDC 2019, pp. 6 and 27](https://www.khronos.org/assets/uploads/developers/library/2019-gdc/Vulkan-Bringing-Fortnite-to-Mobile-Samsung-GDC-Mar19.pdf#page=27) | Forward directional cascades and specialized depth work for material coverage. | Keep a cheap rigid opaque depth path, then test masked foliage, deformed windsocks and animated propellers independently. Compare on integrated hardware. |
| [The Division, Story and Wyman, 2016](https://cwyman.org/abstracts/sig2016_hfts.pdf) | Irregular depth samples preserve contact. Blocker distance helps transition into filtered map shadows. | Compare Q45 receiver lists with B3a using identical gear triangles. The [separate subpixel research](https://research.nvidia.com/labs/rtr/publication/wyman2016frustum/) motivates camera sample coverage. A camera sample and a solar direction are different dimensions. |

## Code, guides and scripts to inspect

These are design references. No external implementation, shaders or assets were imported. The public code links use a revision or release tag. The Dagor sources illustrate techniques independently of any particular game build.

| Inspect | What to take into the lab |
| --- | --- |
| Dagor [cascade spheres](https://github.com/GaijinEntertainment/DagorEngine/blob/9639942de5a8e5b01d91977f60ed82cda22d5f41/prog/gameLibs/render/cascadeShadows.cpp#L661-L679), [fit after border](https://github.com/GaijinEntertainment/DagorEngine/blob/9639942de5a8e5b01d91977f60ed82cda22d5f41/prog/gameLibs/render/cascadeShadows.cpp#L1103-L1120) and [anisotropic texels](https://github.com/GaijinEntertainment/DagorEngine/blob/9639942de5a8e5b01d91977f60ed82cda22d5f41/prog/gameLibs/render/raytracedToroidalStaticShadow/raytraced-toroidal-static-shadow-spec.md#L777-L799) | Fit coverage in metres and recompute pitch after guard allocation. The low-sun stretch inspired Q42. The actor-map aspect swap and its finite strips are our experiments. |
| Dagor [scheduler](https://github.com/GaijinEntertainment/DagorEngine/blob/9639942de5a8e5b01d91977f60ed82cda22d5f41/prog/gameLibs/render/raytracedToroidalStaticShadow/core/rtssScheduler.cpp#L470-L510) and [scheduler fixtures](https://github.com/GaijinEntertainment/DagorEngine/blob/9639942de5a8e5b01d91977f60ed82cda22d5f41/prog/gameLibs/render/raytracedToroidalStaticShadow/tests/rtssSchedulerTests.cpp#L515-L570) | Test dirty geometry at different border widths and job limits. Force budget exhaustion during a pan. Never promote stale results by age. |
| [Luanti 5.11.0 update and swap](https://github.com/luanti-org/luanti/blob/5.11.0/src/client/shadows/dynamicshadowsrender.cpp#L269-L365) and [lag warning](https://github.com/luanti-org/luanti/blob/5.11.0/builtin/settingtypes.txt#L1897-L1902) | Q41 borrows a future static layer and a complete swap. Account for both copies. The actor always follows the current presentation. |
| [SuperTuxKart 1.4 wheel-relative geometry](https://github.com/supertuxkart/stk-code/blob/1.4/src/graphics/shadow.cpp#L61-L103) | Record a per-wheel gap and suspension overlay during a landing. Keep the physically projected airborne shadow. Never draw this diagnostic in the scored frame. |
| [Filament border treatment](https://github.com/google/filament/blob/e0f90eb519105fa148c750c0f771fce2404043ed/filament/src/ShadowMap.cpp#L1253-L1292) | A point-light face can require neighbour data. Test all edges of a complete cube. A directional clear border cannot be transplanted there. |
| The Forge [shadow playground variants](https://github.com/ConfettiFX/The-Forge/blob/cd5046893faba2dc7869243873bf01f02a6f0df9/Examples_3/Unit_Tests/src/09_LightShadowPlayground/09_LightShadowPlayground.cpp#L489-L497), [adaptive script](https://github.com/ConfettiFX/The-Forge/blob/cd5046893faba2dc7869243873bf01f02a6f0df9/Examples_3/Unit_Tests/src/09_LightShadowPlayground/Scripts/Test_ASM.lua) and [exponential script](https://github.com/ConfettiFX/The-Forge/blob/cd5046893faba2dc7869243873bf01f02a6f0df9/Examples_3/Unit_Tests/src/09_LightShadowPlayground/Scripts/Test_ESM.lua) | Script the **same** camera, effective technique and source reset. Record defaults and variant-specific controls separately. A script selecting an option still needs an execution receipt. Keep parallax-corrected stale depth as a fault arm. |
| [Metal vertex amplification](https://developer.apple.com/documentation/metal/improving-rendering-performance-with-vertex-amplification) and [Vulkan multiview](https://docs.vulkan.org/refpages/latest/refpages/source/VkPhysicalDeviceMultiviewFeatures.html) | Test common batches only. Reusing vertex data can still execute work for each view. Probe the two APIs separately. |
| [Vulkan gather footprint](https://docs.vulkan.org/spec/latest/chapters/textures.html#textures-gather) and [Reed on coordinate precision](https://www.reedbeta.com/blog/texture-gathers-and-coordinate-precision/) | Prove which four integer centres were returned. Compare individual depths with their own references. Do not adopt a driver-specific fractional adjustment. |

### Forum reports as failure cases

- [Scrolling CSM and culling](https://forums.unrealengine.com/t/csm-caching-and-objects-culling-questions/2684008) suggests charging each extra render-target copy. Pan one texel at a time, then jump a full span. Plot dirty area against bytes and total duration.
- [Runtime opacity](https://forums.unrealengine.com/t/unreal-5-material-runtime-opacity-problem-with-shadows/1388474) suggests a stationary-camera failure. Change the alpha mask while the mesh and transform stay fixed. Check the old footprint before moving the camera.
- [Virtual shadow invalidation](https://forums.unrealengine.com/t/constant-invalidation-of-vsm-dynamic-shadows-in-5-7-0/2686534) distinguishes partial receiver coverage from the geometry actually redrawn. Record eligible, invalid, scheduled, rasterized and sampled regions separately. Check deformation against forced fresh draws. A page-colour overlay cannot establish cost.

## Research worth testing

### Terrain entry test

[AMD's terrain example](https://gpuopen.com/learn/optimizing-terrain-shadows/) motivates a narrow question. For a hard ray from P toward L starting on or above a continuous opaque heightfield H, define clearance `g(t)=P.y+tL.y−H(P.xz+tL.xz)`. At a first entry from above, the incoming derivative cannot be positive. Within a piecewise affine patch it is `L.y−∇H·L.xz`.

Bound the maximum `D=max(∇H·L.xz)` over every relevant triangle, seam and active morph. If `L.y>D+ε` for an outward error bound ε, the patch interior cannot contain the first entry. Include both incident sides at seams. Keep uncertain boundaries and the origin's self-hit policy explicit. Test a bank just above and below the azimuth-aligned critical slope `tan(5°)=0.08749`, a flat field, a submerged start and a sharp lip. Compare independently to full hard rays and unculled raster. The argument does not prove the same source-nearest stored depth or the same answer for shifted PCF rays starting below the surface.

- [Bittner et al., shadow caster culling, section 4.4](https://www.cg.tuwien.ac.at/research/publications/2011/bittner-2011-scc/bittner-2011-scc-draft.pdf#page=3) gives a useful counterexample to receiver masks. A single large ground primitive can fill the mask even when most of it is hidden. Record CPU stalls and the cost of building the mask along with vertices saved.
- [Chajdas et al., terrain shadows](https://diglib.eg.org/bitstream/handle/10.2312/egsh.20151014.057-060/057-060.pdf?sequence=1#page=3) combine distant samples with live near work. Inject inconsistent near and far directions at dusk and look for seams and duplicate edges. Retain a single authoritative source direction.
- [Treyarch's Sparse Shadow Tree](https://www.activision.com/cdn/research/SparseShadowTree.pdf) compresses spatial depth into planar quadtree leaves. Reopen only for a large **fixed-light** immutable field with measured bandwidth pressure. Compare decode, rebuild, extra storage and errors at fence and roof discontinuities against direct draws. A time-of-day edit invalidates the premise.

### Sampling and motion

[footprint.cpp](../../../research/native-shadows/footprint.cpp) tests complete absence of a lattice centre inside a horizontal rectangular patch. The fixed total tile is 3×3 m in light space. At D16 each 256² layout occupies 0.125 MiB and each 512² layout 0.5 MiB, including their equal-area alternatives. Coordinates use across-sun first, then along the solar azimuth. At each setting we translate the grid through all 64×64 phases `(i/64,j/64)`. Width and length are on the receiver. A boundary counts as covered. The diagonal case rotates the 5×180 mm rectangle by 45°. A second implementation enumerates fine lattice points and marks their phase residues, checking the **identity** of all diagonal misses.

| Elevation | Grid | Ground pitch, mm | 120×20 mm misses | 5×180 mm misses | Diagonal misses |
| --- | --- | --- | ---: | ---: | ---: |
| 5° | 256² | 11.72 × 134.46 | 3520 | 2368 | 1761 |
| 5° | 128×512 | 23.44 × 67.23 | 2880 | 3264 | 2364 |
| 2° | 512² | 5.86 × 167.89 | 3648 | 576 | 982 |
| 2° | 256×1024 | 11.72 × 83.95 | 3136 | 2368 | 1300 |
| 5° | 512² | 5.86 × 67.23 | 2880 | 576 | 0 |
| 5° | 256×1024 | 11.72 × 33.61 | 1600 | 2368 | 78 |
| 30° | 512² | 5.86 × 11.72 | 0 | 576 | 0 |
| 30° | 256×1024 | 11.72 × 5.86 | 0 | 2368 | 0 |

Each row's denominator is 4,096. Each adjacent pair has the same number of texels. For the 20 mm dimension at 5°, [M06](math-review.md#m06--lost-coverage) predicts 70.25% and 40.50% under continuous uniform translation at 512² and 256×1024. The finite grid samples just 64 distinct offsets along each axis, so its count differs slightly. A single centre hit can still reconstruct the wrong area. No actual landing gear, occlusion depth or GPU raster rules were tested. **Reject a universal rectangular default.**

The second check holds a point h metres above a plane. For elevations a and b with azimuth change φ, let `r=h cot(a)` and `s=h cot(b)`. Planar displacement is `hypot(r−s,2√(rs) sin(φ/2))`. At h=20 m, increasing elevation by 0.01° moves the footprint 458.617 mm from 5° and 6.980 mm from 45°. Changing only azimuth by 0.01° moves it 39.898 and 3.491 mm respectively. These geometric distances explain why a fixed number of frames is a poor validity rule.

### Four tap order

[order.py](../../../research/native-shadows/order.py) compares the scalar per-tap calculation with two mask orderings for 16³ binary masks, five blend weights, five fades and two tap-weight sets. All **204,800** cases agree in exact integer arithmetic. Run a dark actor against a lit field, then swap them. In an overlap, 32 lanes with four active taps would issue 384 logical point reads. An entirely dark actor permits 128 reads actor-first. A completely dark field with zero fade permits 256 field-first. One disagreeing lane defeats the respective group skip. At full fade the baseline already needs only 128. Single-layer endpoints charge one field layer.

This is a count under an explicit coherent-group model. It excludes instruction scheduling, derivatives, caches, compiler speculation and physical memory traffic. Check each API separately. A result of zero from disjoint lit masks `0011` and `1100` illustrates why multiplying independently filtered means would be wrong.

### Solar chords

[Billen and Dutré](https://graphics.cs.kuleuven.be/publications/BD2016LSFDI/) study line sampling for direct illumination. [Sintorn, Eisemann and Assarsson](https://graphics.tudelft.nl/Publications-new/2008/SEA08a/softshadows2008EGSR.pdf) use receiver lists and per-light-sample coverage masks. The following test adapts line integration to the [M17](math-review.md#m17--solid-angle-strip) strip. Neither paper supplies these results.

[chords.cpp](../../../research/native-shadows/chords.cpp) uses a 0.53° uniform solar disc, a 20 mm wide opaque strip at 100 m along the central ray and 2,001 offsets from −100 to +100 mm. With half angle α and `k=tan α`, the slope disc is `x²+y²≤k²`. At fixed y, the primitive for solid angle along x is `x/((1+y²)√(1+x²+y²))`. Use `y=k sin θ` with Jacobian `k cos θ`, normalize by `4π sin²(α/2)`. An independent longitude integral uses composite Simpson at 32 and 64 panels. It agrees between resolutions within 1e−12 over this crop.

| Variant | Centre blockage | Worst absolute blockage error across the crop |
| --- | ---: | ---: |
| Independent longitude control | 0.02752658033 | Reference |
| 64 midpoint rows, strip parallel to chords | 0 | 0.02752658033 |
| 64 midpoint rows, perpendicular | 0.02753148920 | 0.00001798333 |
| Parallel, split at known strip edges, eight midpoints inside | 0.02752664735 | 0.00000006702 |

The closest unsplit row at the centre is 11.351 mm away, outside the 10 mm half-width. Parallel rows completely miss the strip at **227 of 2,001** offsets. The split variant knows the edges and the two outside intervals contribute zero. It does not price finding events for real triangles. This test measures solid-angle blockage alone. Q45 adds geometry, cosine, material response, surface horizon, active ownership and independent reference convergence before an image can be scored.

## Reproduction scope

Run [the offline suite](../../../research/native-shadows/README.md) from the repository root. On Linux x86-64 with GCC 14.2.0 the eleven C++20 programs passed release and ASan/UBSan builds with leak detection disabled. The C++ mutation harness rejected 124 faulty variants with their expected diagnostics and accepted the harmless ordering change. The separate integer experiment ran under Python 3.12.16. Keep engine results above attached to the upstream runs. The lab checks establish no frame rate, cross-device result or pilot acceptance.
