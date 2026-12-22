# GPU tiers, cost and optional ray tracing for the lab

**VQ-04b-S01/S02/S10/S11 · VQ-RT-F0–F6/S1–S3/X1–X4.** Proposed device policy for the [standalone lab](README.md). For the game use [optional ray tracing](../optional-ray-tracing.md#1-outcome-and-scope).

**Status.** The lab draws raster only. No profile has qualified on any GPU. H01–H10 have no GPU code. Only [CPU controls](../../../research/native-shadows/README.md) exist.

**Next.** Run the [weak-device raster screen](#raster-first-on-weak-devices) for 3.2a. Preference import (5.2) and ray tracing (6.3) wait. A qualified raster release does not need ray tracing.

[Weak devices](#raster-first-on-weak-devices) · [Work counts](#count-work-before-tuning) · [Block test](#skip-only-proven-constant-comparisons) · [Devices](#device-and-workload-matrix) · [Preferences](#persistence-and-evidence) · [Optional RT](#optional-ray-tracing)

**Rules.** Qualify raster quality, RT capability and RT cost separately. Raster runs without RT extensions, shaders or package. Automatic graphics never enables standalone RT. An [explicit untested trial](../optional-ray-tracing.md#10-owner-decisions) stays possible for a delivered mode on capable hardware after safety checks.

## Raster first on weak devices

**3.2a.** After the split Stik proof run only the raster parts of L0–L2 on the weakest named target, with the Stik, a procedural field and simulated RT refusal. Package equivalence waits for H03. Lake, hover and gate wait for packet 4.

One [sampling bound](../../research/native-shadows-2026-12-11/math-review.md#m06--lost-coverage) shows the difficulty. For a 20 mm ribbon at 5°, a 3 m / 256 tile misses about 85.13% of shift phases. One 1024² layer fitted to the M02 sphere has pitch ≥167.09 mm and misses about 98.96%. Measure the real tires and struts before choosing a tier.

The [Vulkan D16 trial](../../../native/README.md#projected-d16-on-vulkan) checked the L1 resource split and [both approaches](../../../native/README.md#projected-approach) on Primis and Uranio. The 256² geometric trial **failed**. Leave L2 open.

Apply the [contact and delivery gates](qualification.md#contact-and-display-acceptance) before accepting a fallback. Inject lost inset fit, denied allocation with retirement pending, and RT refusal. Record peak bytes for full, standby, scratch and retiring sets. A standby that fits only after a blocking teardown cannot provide a seamless switch. Stik evidence does not qualify other families or the full Q19 field.

| Step | Experiment | What must survive |
| --- | --- | --- |
| L0 | Build without RT. Compare an RT-enabled package with RT Off on the same machine. Then request RT on an unsupported device. | No acceleration allocation, RT cache, self-test, scene scan, extra target or recurring job. The disabled shader declares no RT. |
| L1 | Match [Basic settings](../../../app/render/auto_graphics_policy.gd) with [Projected](qualification.md#budgets-to-test): 1024² D16 field plus a 256² D16 aircraft tile, 2.125 MiB. | The field stays with the aircraft aid Off. Contact stays legible. No self-shadow claim. If D16 cannot be sampled, recalculate the cost of an alternative. |
| L2 | Low: two 1024² D16 world layers plus the tile, 4.125 MiB. Hard first, 2×2 separately. | Gear, hover, gate aperture, lake and off-camera casters. Do not trade contact precision for range. |
| L3 | Separate CPU-bound from pixel-bound flight. Full vs culled lists, then internal 100%, 75% and the current scale at the same drawable. | Lower internal scale cuts receiver work, not map allocation. Repeat after thermal settling. |
| L4 | Green → Club → Green in both orders, fresh boot, first crash and field reload, with the [Intel study's](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/plans/low-end-gpu-performance.md) scenarios. | Report trees, clouds, ground or startup cache as their own cost. |

Under pressure follow the [base fallback](implementation.md#settings-and-fallback): remove optional RT, then local shadow faces, expensive filtering and distant coverage, one measured change at a time. Lamps and clouds stay independent. Never select a projected pilot aid silently or switch modes every frame.

## Count work before tuning

Packet 6.2 starts from one hard direction. For a four-tap filter let Cₐ, C₁ and C₂ be the shaded samples that need the actor, first world and overlapping second world. Planned comparisons are `4(Cₐ+C₁+C₂)`. For mixed radii or early exits add the real taps per owner. Count pixels, samples, overdraw, views and executed fetches separately.

- One 1920×1080 view shaded once per pixel needs up to 16,588,800 comparisons without overlap and 24,883,200 if every sample overlaps. With four shaded samples: 66,355,200 and 99,532,800. These counts do not predict milliseconds.
- Skip actor reads only on a proven support miss. Skip both world reads at exact full fade for a fixed radius, and the second outside valid overlap. Compare with a forced full-fetch control. Test both overlap ends, a moving camera, a 5° flare and mirror reveal.
- Count in a separate instrumented build. Time clean builds. Reject a lower fetch count that fails quality or costs total time. Page systems, full-frame RT masks, dynamic builds, PCSS and temporal filtering each wait for a specific defect and headroom.

## Skip only proven constant comparisons

**6.2a · Measure first.** Keep Hard and four-tap free of extra passes. Apply the exact skips above. Only for a measured wide fixed-kernel bottleneck, compare the [block experiment](../../research/native-shadows-2026-12-11/field-review.md#when-a-depth-summary-pays-for-itself). A cold four-tap case already loses on bytes.

**6.2b · Build once per changed depth revision.** One min/max pair per 8×8 block, no pyramid, reduced on the device from the stored values including clear. Invalid fringe lanes reach barriers and add neutral extrema. Use ceiling dimensions. Keep D16 codes only with verified conversion, otherwise outward bounds. Two uint16 per block add 64 KiB per 1024² layer. Two float32 add 512 KiB per 2048² layer. No CPU readback.

**6.2c · Classify each owner separately.** For one receiver and layer take all blocks its real [support](math.md#caster-admission-and-the-aircraft-inset) touches. Let [a,b] enclose every corrected comparison reference and [m,M] every stored sample, including slopes, phase, rounding, bias and conversion error. With increasing depth, reserved clear C and lit equality, apply in order:

1. Invalid or stale table, uncertain bound, discontinuity or uncertified border → original taps. If the map itself is invalid, use the base fallback. A certified virtual miss contributes one, so include C in the maximum or keep its bit apart. Two virtual misses and two blocked hits give 0.5.
2. All clear or `b ≤ m` → this owner's bits are one.
3. `M < C` and `a > M` → those bits are zero.
4. Otherwise run the full comparisons. Keep the joint per-tap expression, split weights, fade and filter weights. A blocked world alone cannot black out a partly faded field. Do not infer PCSS statistics, hardware PCF or angular clearance from this test.

**6.2d · Budget or drop.** Order depth writes → compute reads → summary writes → lighting reads, and protect readers before reuse. Profile with and without the table, including reduction, transitions, all views and p95/p99. Drop it when the holdout misses the [promotion rule](qualification.md#comparison-design) or one substitution differs from the point control. Keep the original kernel on noisy foliage until shown otherwise.

## Device and workload matrix

| Adapter | First raster route | RT |
| --- | --- | --- |
| Intel HD/UHD 620/630 and older integrated PC GPUs | Basic field plus actor on Vulkan. Low separately. | Negative hosts: no RT compile, geometry, polling or allocation. |
| Intel Mac, integrated | Basic or Low on Metal at real drawable pixels | Raster. Probe again on a GPU switch. |
| GTX 10/16, AMD Polaris/Vega, RDNA 1 | Low or Medium by measurement | Raster. A visible extension does not prove inline queries or acceleration. Check emulation. |
| RX 6400 4 GB and other small RT cards | Measured raster | Positive hardware, but fails the 6,000 MiB rule. A hit test does not waive headroom. |
| RTX 3060 Ti, shared Linux host | 1080p High control against the F6 inputs | Vulkan candidate and place to start. Rerun in isolation before claiming small gains. |
| RTX 3090, Windows | 1080p, then 1440p and 4K. Linux separately. | Main discrete timing candidate. Reconstruction and latency extensions off at first. |
| Other RTX, RDNA 2+ and Arc discrete | Verified tier for the real driver, memory and power | Candidate after checks. No generation-wide promotion. |
| Integrated Arc or Radeon with RT | Basic or Low first | Excluded by the discrete-only policy. |
| M1/M2, above all M1 Air 8 GB | Metal Low and Medium on the built-in display | No RT in ordinary flight at first. Keep the [M1 hit test](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/plans/apple-metalfx.md#L60-L68) as a diagnostic. |
| M3 and later | Metal raster control | Candidate after OS, stage, memory, close-view and sustained checks. |
| Software, emulated, virtual, unknown | Check that raster and presentation work at all | Refuse. A missing presenter is a startup error, not an engine fallback. |

Sources: [NVIDIA Vulkan history](https://developer.nvidia.com/vulkan-driver) · [RTX 3090](https://www.nvidia.com/en-us/geforce/graphics-cards/30-series/rtx-3090-3090ti/) · [Intel Arc](https://www.intel.com/content/www/us/en/support/articles/000090081/graphics/intel-arc-dedicated-graphics-family.html) · [RX 6400](https://www.amd.com/en/products/graphics/desktops/radeon/6000-series/amd-radeon-rx-6400.html) · [RDNA 3 traversal](https://gpuopen.com/download/RDNA3_Beyond-the-current-gen-v4.pdf#page=18) · [Mesa features](https://docs.mesa3d.org/features.txt) · [RADV overrides](https://docs.mesa3d.org/envvars.html). RDNA 2/3 mix shader traversal with hardware intersection, so do not require fixed-function traversal. Check `RADV_PERFTEST=emulate_rt` as a token. A name list cannot catch every override.

## Memory

The game's [RT policy](../../../app/data/gpu/ray_tracing_policy.json) uses a provisional 6,000 MiB total floor, a 1,024 MiB margin and discrete adapters, and its [check](../../../app/render/ray_tracing/capabilities.gd) lets unknown VRAM pass. The lab needs a reliable budget instead. A zero fact means unknown. Do not apply the discrete numbers to unified memory.

Per heap use `free=max(0,budget−usage)` with saturated subtraction, then check each charge before subtracting it: reserve, pending retirement, overlapping drafts, scratch, structures, alignment, upload slots, descriptors, debug targets and visibility buffers. Count shared backing once and do not subtract what usage already includes. Use [Vulkan memory budget](https://docs.vulkan.org/refpages/latest/refpages/source/VK_EXT_memory_budget.html), or on Metal the [recommended working set](https://developer.apple.com/documentation/metal/mtldevice/recommendedmaxworkingsetsize) with system pressure and sustained tests. Budgets are not reservations, so handle a real allocation failure.

A 1080p R16F visibility target is 3.96 MiB. Two are 7.91 MiB. Added to the historical Stik's 25.84 MiB binding change that is **33.75 MiB**, already above the 32 MiB trial limit. Do not allocate a full-frame output by default.

## Persistence and evidence

Keep the six shadow choices apart from the two RT preferences. The [settings writer](../../../app/app_state/display_preferences.gd) omits an RT key equal to the running engine's default, so a missing key does not reveal the previous build or consent. Keep raw presence, validity, source and normalized request per key. Never write back to the engine file.

| Input in `[graphics]` | Official engine | Engine with scene queries | Proposed lab import |
| --- | --- | --- | --- |
| Missing mode or fresh profile | Off | Full | Off, no inherited consent |
| `off` | Off | Off | Off, keep the explicit choice |
| `aircraft_shadows` | Aircraft candidate | Aircraft candidate | Keep the preference. Offer a trial only after H03–H05 and explicit opt-in. |
| `full` | Aircraft fallback with `scene_queries_unavailable` | Full candidate | Keep the request. Report `effect_unavailable`. |

These rows are requests. [Admission](../../../app/render/ray_tracing/admission.gd) may bind while a self-test is the only pending reason, and needs its success before crediting use. Quality is `low`, `medium`, `high` (default) or `maximum`, which the game offers only with Full on a capable engine. Native Hard uses exactly one center direction.

- **Q30.** Try each row with both key orders, a missing key, a malformed key and a denied save. Move the same file between engines, then import it. Compare hashes. A GPU recommendation never sets lab RT. Changes apply at the next flight.
- **Reset.** [Restore shadow defaults](../../../app/ui/settings_screen.gd) keeps RT. Restore graphics uses the running engine's defaults. The lab restores Off/High. A native activation clears only its own marker, after drain.
- **Record.** Keep requested, delivered, admitted, attempted, submitted, completed, applied and qualified separate. Log device, effect build, profile, source, world, epoch, view, sequence, estimator, reasons, expected and covered owners, BLAS and scratch bytes, instances, rays, fallback pixels and invalid samples.

## Optional ray tracing

<a id="native-raster-shadows-and-optional-ray-tracing"></a>

**Deferred design for packet 6.3 (H01–H10).** Start only when a measured raster defect justifies it. RT stays Off by default. First trial: the Stik over a shelter on approach and at 20 m with moving surfaces, against a correct raster depth tile. Then the P-51. Keep raster if the gain fails the full-frame budget.

**Outside the first tier.** Companions, static field, clouds, water, lamps, foliage, contact, aids, atmosphere, Home, Workshop, smoke, reflections, AO and photographic backgrounds. Mirror and magnifier use complete raster from their own view. Helicopter, quad, truck and airship stay raster in the lab.

### Implementation subphases

| Step | Needs · owner | Deliverable and reason to stop |
| --- | --- | --- |
| H01 | 0.1–0.2 · QA / F0 | Frozen Stik, P-51 and Extra manifests, full raster, matched sequence, light, crops and statistics. No matched baseline, no timing claim. |
| H02 | 1.1 · Cook / F5 | One census per primitive with intended raster and RT form, exclusions and owner. Shell, cutout, livery, gear, damage, off-camera poses. A missing required owner blocks the installation. |
| H03 | 1.2, 5.2 · Platform, UI / F3–F4 | A raster-only package and a dormant optional package with the same default. Negative hardware, saved unsupported request, recovery. Off creates no RT resource. |
| H04 | 1a, 2.2, 3.1–3.2, H01–H03 · Devices / F1–F3 | Show the raster defect and a budget. Then a query-only lab with known answers on one device: bad index, flags, reflection, missing feature. |
| H05 | H02, H04 · RT / F5–F6 | Rigid BLAS, rotated TLAS slots, stamped debug output. H05a–c and the binding part of Q31. H05d is optional. Test reload, reparent, crash and overlapping generations. |
| H06 | H05 · Lighting / S1 | Hard world + hard tile against hard world + one actor ray, on plane, roof, wall, slope and aircraft. Cancel RT at each fade. Roll back on self-hit, lost or doubled caster. |
| H07 | H06 · Math, QA / S2 | Soft actor on certified clear receivers at 4/8/16 samples. Pass Q25 and M17. For the hidden-strip pair it must decline and match raster in both scenes. No probe consensus. |
| H08 | H07, 4.1–4.4 · World | Only after overlap is a shown limit: complete static geometry and joint hits. Hidden-strip answers 0.5 and 0. H08a–b. Broken ownership or budget returns that domain to raster. |
| H09 | H06 or H07, 5.3 · Performance / S3 | Matched Off/On, counter overhead, cold and sustained runs per device. Hard and soft qualify separately. |
| H10 | H09, packet 7 · Release / X1–X4 | The real package, fallback and pilot verdict, per OS and backend. It never delays the raster release. |

### Activation order

Resolve the base technique first, including overrides and [startup fallback](implementation.md#effective-routing). A missing capability removes only the optional part.

1. **Scope.** With RT Off stop before any RT setup. If the mode is absent report `effect_unavailable`. Require a geometric base and supported activity, and for direct light a valid beam, current world and admitted views. First scope: fixed-wing, main view, sun. A moon or lightning change voids the old source.
2. **Device.** Read-only discovery on the rendering adapter. Record it, the display adapter, backend, OS, driver and shader build. A support bit, marketing class, total VRAM or another machine's test grants nothing. Refuse software, emulation and known bad setups. If a missing version hides a required safety floor, keep raster.
3. **Budget.** Check installation, headroom, transition peak, receiver coverage and time before creating structures. Return a reason such as `memory_unknown`, `scene_over_budget`, `unsupported_material` or `view_over_budget`.
4. **Recovery.** Write a durable crash marker before any RT device creation, restart or pipeline build. For a planned restart pass a one-use nonce to the new process. Refuse activation if writing fails. A stale marker starts raster and keeps the saved request. Clear it only on clean deactivation after resource release. An old callback cannot clear a newer marker.
5. **Functional check.** Run the [ten query fixtures](../../../app/render/ray_tracing/self_test.gd) as neutral data on the backend, plus a negative determinant, a masked hole and the [90-case control](../optional-ray-tracing.md#60-status). Cache success by adapter, backend, OS, driver, binary, shader and fixture revision. Never cache performance eligibility there.
6. **Warm and use.** At load validate one known output with readback. Then use current-frame dependencies for every draw. A skipped view or empty dispatch cannot pass H06.

### Backend checks

- **Vulkan.** Proposed minimum 1.2 with [VK_KHR_ray_query](https://docs.vulkan.org/refpages/latest/refpages/source/VK_KHR_ray_query.html), [VK_KHR_acceleration_structure](https://docs.vulkan.org/refpages/latest/refpages/source/VK_KHR_acceleration_structure.html) and VK_KHR_deferred_host_operations. Check **and enable** the extensions and the `rayQuery`, `accelerationStructure` and `bufferDeviceAddress` features. Verify limits, vertex format, scratch alignment, descriptors and queues. If the device lacks them, stage a safe restart, never during flight. The raster path keeps a plain pipeline layout.
- **Engine comparison.** The game's [wrapper](../../../app/render/ray_tracing/device.gd) requires the pipeline feature. A [native inline query](https://docs.vulkan.org/tutorial/latest/Building_a_Simple_Engine/Advanced_Topics/Ray_Query_Rendering.html) does not. Test an adapter with that feature withheld, without weakening the wrapper.
- **Metal.** Check [supportsRaytracing](https://developer.apple.com/documentation/metal/mtldevice/supportsraytracing), limits, and [supportsRaytracingFromRender](https://developer.apple.com/documentation/metal/mtldevice/supportsraytracingfromrender) for queries in vertex or fragment stages. With compute only, the separate visibility target must pass receiver identity and bandwidth. See [GPU families](https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf), [hardware guidance](https://developer.apple.com/videos/play/tech-talks/111375/) and the [X4 / DT-MAC-13d boundary](https://github.com/bultodepapas/OpenRCsimulator/blob/54cab7a4a09c31fd324dba1319e0da0c432448b9/docs/plans/optional-ray-tracing.md#L350-L357). Do not apply the discrete-only rule to Apple Silicon.
- **Synchronization.** One queue per backend at first. Input write → build read, BLAS write → TLAS read, TLAS write → query read, visibility write → light read. Separate scratch for overlapping builds. Retire after last use. Test a forced rebuild while an older frame still reads.

### Divide the work once

| Owner | Shared | Separate | Handoff test |
| --- | --- | --- | --- |
| Presentation, cook | One immutable scene revision with stable primitive IDs, coverage, transforms, handedness, damage and deformation | Raster may use depth LODs. RT may build another validated mesh per rigid carrier. | Compare draws, batches, masks and IDs when parked, flying, damaged and restored. Every primitive has a disposition. |
| Shadow core | One source identity, energy, angular size, basis, views, eligibility and ownership decision | Raster: cascades, tile, bias, PCF. RT: structures, masks, offsets, samples. | Change sun/moon, lightning, views, coverage and eligibility one at a time. |
| Lighting | One scene-linear evaluation ([lobe contract](lighting.md#one-direct-light-evaluation)) | Soft returns geometry per direction with validity. Hard keeps one scalar. | A blocked primary leaves lamps and emission alone. |
| Platform | Device identity, budgets, lifetime tokens, failure classes, trace | Vulkan and Metal own their own feature, allocation and hazard rules. | Wrong-device completion, stale epoch, partial view, out of memory. |
| Product, QA | One preference owner, explicit opt-in, one tape, blind pilot tests, CPU reference | Upscaling, frame generation and Reflex stay independent. | Changing image scaling cannot enable RT. |

### The ownership decision

The [game](../optional-ray-tracing.md#43-caster-ownership-and-composition) compares with the lesser visibility and has two takeover paths in its [controller](../../../app/render/ray_tracing/controller.gd): with [patch 0011](../../../tools/graphics/raytracing/patches/0011-openrc-rt-engine-shadow-ownership.patch) the engine decides per instance and frame, otherwise `_take_casting` can disable aircraft casting globally. In the lab, scope the choice to world, epoch, sequence, source, view, receiver sample and logical blocker. Apply attenuation once.

Require a complete, current split raster backup first, and pay for it. Keep the [aircraft term through world fade](math.md#preserve-the-actor-through-world-fade). Merged depth cannot do that. A failed split cancels RT.

| Situation, in order | Value at the receiver | Work |
| --- | --- | --- |
| Global Off, Projected, no primary, incompatible activity, inactive RT | The [base route](implementation.md#effective-routing) with its allowed Vertical aid | No RT work. |
| Missing backup, invalid identity, failed job, incomplete actor, unaffordable frame, unsupported view | The current base | No stale texture. A failed device recovers before the next present. |
| Certified actor miss | Base raster. Field alone only when the full actor footprint with filter support is excluded. | No ray. |
| Hard source, valid actor-free world test, complete opaque actor | One center world comparison plus one actor any-hit | No PCF averaging. |
| Soft source, actor possible, field certified clear over the whole disc or fully faded | RT actor over the agreed directions | Include self-occlusion. |
| Soft source and any unrepresented blocker: tree, companion, fence, cutout, wire, unknown bound | Complete joint raster | A bright central depth does not prove an empty cone. |
| Separately approved union with complete coverage | The full union per direction, keeping classes apart in the fade | Needs a world RT tier. |

For the first soft test classify a **whole receiver region** before choosing its estimator. Start with a plane and no field blockers. If overlap would split one connected footprint, use raster for the view. Never blend two separately darkened colors.

### Sampling and field distance

Let `Aⱼ` and `Wⱼ` be binary visibility of actor and world for the same receiver and source direction, with one meaning visible. Let `f` be world fade, zero in range and one beyond it. With normalized nonnegative weights:

`V = Σⱼ wⱼ Aⱼ [(1−f) Wⱼ + f] = (1−f) V_union + f V_actor`

This is **geometric visibility**. Keep both masks, or their product per direction, until after the sum whenever the lobe varies. Apply strength and the [lighting equation](lighting.md#one-direct-light-evaluation) once. Use the same diameter, sample IDs and coordinates in both arms.

- Without fade any opaque blocker ends the ray. At full fade trace only the actor. During partial fade test the actor first: blocked gives zero, otherwise the world gives f or 1. A nearest world hit can hide a second actor hit and leak light.
- PCF samples neighbors in a light map. A source-direction offset moves sideways by `d tan θ` at distance d. A PCF tap index is not an angular sample. The raster baseline uses [common spatial taps](math.md).
- **Cone rejection.** L points toward the source, C is the caster sphere center, P the receiver, `t=dot(C−P,L)` and `ρ=length(cross(C−P,L))`. Expand r for deformation, tile extent, origin uncertainty and numeric error. For half-angle α below 90° reject only if `t+r<0` or `ρ>r+max(0,t+r) tan α`. Round outward and keep tangents. [M05](../../research/native-shadows-2026-12-11/math-review.md#m05--distance-to-the-cone) can tighten it. Use posed bounds including off-camera objects. Never ignore the receiver mesh as a whole.

### Two cases that break shortcuts

1. **Same central depth, different visibility.** P at the origin, light along +Z. A world strip at z=10 m spans |x|≤10 mm. Add a second strip at z=2 m with the same projection: the central depth map does not change at any resolution. An aircraft half-plane at z=3 m covers x<0. Four disc slopes (±0.002,±0.002) pass the far strip at |x|=20 mm and meet the near one at 4 mm. Visibility falls from 0.5 to 0. No method using one central world map and the same aircraft rays can tell the scenes apart. Extend Q24 with both.
2. **Quantization on a thin part.** A vertical 20 mm strip 100 m along the light. With `R=100 tan(0.265°)` and the [circular segment CDF](math.md#filtering-ladder), `B(x)=F((x+0.010)/R)−F((x−0.010)/R)`. For the solid-angle cap multiply the lower bound by `cos³ α` and divide the upper by it. Over |x|≤0.1 m blockage lies between 0.026874 and 0.027528. Raw 16-ray visibility moves in steps of 0.0625, so its closest value misses by more than 0.0268. A 0.02 mean-error goal can fail with perfect hits.

Keep the thin crop and the threshold. Report sample correctness apart from resolved quality. Compare with [M17](../../research/native-shadows-2026-12-11/math-review.md#m17--solid-angle-strip) and converged references. Add samples only on the affected footprint. Never pad the crop with empty sky. Models: [GPU Gems on PCF](https://developer.nvidia.com/gpugems/gpugems/part-ii-lighting-and-shadows/chapter-11-shadow-map-antialiasing), [PBRT on direct light](https://www.pbr-book.org/4ed/Light_Transport_I_Surface_Reflection/A_Better_Path_Tracer).

### Prove coverage before transferring ownership

The game's [scene verdict](../../../app/render/ray_tracing/engine_scene.gd) checks errors, pending builds and a positive instance count. That does not prove this frame's coverage. A truncated MultiMesh can keep raster while some items entered the TLAS, an overlap risk to test. In Q31 drop one item while a roof stays healthy, rebuild a shell and add a parallel light. Match IDs and masks against the [handoff oracle](../../../research/native-shadows/handoff.cpp). Never wait on the device for the verdict.

1. **H02a · Independent inventory.** Derive required surfaces from eligible draws and receivers before culling, proxies or BLAS build, with a reason per exclusion. Validate local indices before adding an offset: index 3 into three vertices aliases the next surface when streams are concatenated first, as in the [game's geometry path](../../../app/render/ray_tracing/scene_geometry.gd). A reparented hinge needs a new binding even if its [old rest pose](../../../app/render/ray_tracing/scene_registry.gd) exists.
2. **H05a · Prove the build.** Map BLAS ranges and TLAS instances back to primitive IDs, for every batch item. Resolve the bound instance through an immutable build record to slot generation, topology digest, range, surface and mask. Copying requested IDs onto a new header proves nothing. Require exactly one match per owner and domain. An unrelated queued job need not disable a disjoint domain.
3. **H05b · Prove consumption.** Stamp the full [frame key](implementation.md#in-memory-contract), device, slot generation, view, domain, light and sample pattern. A missing producer dependency is invalid. A build never proves a shader read. Zero contributions cannot support an image or timing claim. Incomplete domains keep full raster. Release before cloning a wreck or rebinding.
4. **H08a · Field sources.** The game's [whole-field admission](../../../app/render/ray_tracing/static_casters.gd) adds traced-only groups. Build a graph of projected cues and the batches they cover, remove ineligible members until stable, and transfer only complete components with all people. In Q32 put two cues on one people batch, remove and restore a member at one tick, and cycle Auto → Native → Projected → Off.
5. **H08b · Deforming field.** Compare [motion proxies](../../../app/render/ray_tracing/motion_proxies.gd) with final cloth vertices, including windsock support, basket, six segments and eight flag patches. Withhold a segment, reverse a gust, pause, resume, remove the mount. Reject a rigid stand-in that shifts the apparent wind.

### Flexible geometry at H05

The [Stik landing](stik.md#publish-final-geometry) has two main legs on one deformable mesh and a bowing nose wire. An instance matrix cannot bend a rigid BLAS. A resting part may use a rigid form only if its vertex stream is exactly equal. An airborne pass says nothing about touchdown.

1. **H05c · Reject unsupported motion first.** Use bounds over old and new geometry plus angular, spatial and bias support. Start with the whole view on raster when such a part exists. Never drop the gear from the inventory to pass a count.
2. **H05d · Optional dynamic build.** Only after a measured defect and budget. Write final vertices once per changed stream into a free slot. Order position write → BLAS → TLAS → query. Try a full rebuild before an update, and always on topology change. If no slot or budget is free, choose raster before recording.
3. **Q31.** With fixed root, tag and topology, put a stale vertex revision under a fresh header, remove the query mask and replay the nose at 42/43/44 mm. Compare stamps from the real bound input.

### Match the current realism experiment

Engine evidence is comparative only. Record executable, patch hashes, `RT_REALISM`, flags, GPU and driver ([build guide](../../../tools/graphics/raytracing/README.md), [realism sequence](../ray-traced-realism.md)). VQ-RTL-H1 and lab H01 are different tests.

| Engine evidence | Repeat in the lab | Must be rejected |
| --- | --- | --- |
| [VQ-RTL-E2a](../ray-traced-realism.md#2a-preserve-behaviour-during-the-port) compared six transitions and eleven ordered operations. | H02/H08: compare the caster inventory with [engine marks](../../../app/render/ray_tracing/engine_scene.gd) and sampled IDs separately. | A corrupt shared input that makes both observers agree. |
| [VQ-RTL-H0–H3](../ray-traced-realism.md#2b-make-a-hit-addressable): instance order, overrides, slots, mirrored normals, UVs, textures. Coat and textured roughness are open. | H04/H05: reuse primitive zero in two geometries, both miss sentinels, texture swap, and the [V1e control](../../research/ray-tracing/VQ-RTL-V1e/README.md). | A valid distance with the wrong generation. |
| [VQ-RTL-L1](../../research/ray-tracing/VQ-RTL-L1/README.md): an off-camera blocker cut a reflected red face from 0.15996 to 0.08547. The packed-color control missed it. | Q11: keep the unchanged 17×17 crop as a negative control. Read raw direct RGB at the second hit. | Applying the pilot's shadow to the reflection. |
| [VQ-RTL-L4 and M3](../ray-traced-realism.md#3c-make-the-lake-a-separate-receiver): displaced water, off-screen aircraft. | Planar, probe and traced views at one wave phase, terms kept apart. | A reflection hit used as blocker coverage. |
| [VQ-RTL-S1](../ray-traced-realism.md#4b-resolve-moving-shadows-without-history): a 50 mm strip on a plane. [VQ-RTL-N1](../ray-traced-realism.md#9-phase-5-bounce-light-foliage-and-night): disc radius and housing stop. | The 30 m/s strip at 2/4/8 ticks, then a moving wing and flexing gear. The [runway lights](lighting.md#club-runway-lights) separately. | A cadence claim from runs with readback stalls. |
| [VQ-RTL-V2](../ray-traced-realism.md#0b-establish-where-time-goes): three pairs of 3,660 draws, both arms with RT. | 0.2: positive, ordered timestamps and unique draws. | A saving from a near-zero median. |

The [A4 and V1 field check](../ray-traced-realism.md#2b-make-a-hit-addressable) kept lit spans for 446 of 560 instances. Classify the missing ones before calling a match complete.

Use independent directions and no history for direct shadows. Repeat at 30 m/s across a static runway, stop and reverse. Track the vacated footprint, fast surfaces and camera motion. At night inspect sun, local, ambient and specular work separately. A magnifier starts with full raster in its own view.

### Proposed C++ boundaries

None of these files exist. They extend the [module list](implementation.md#standalone-build-and-input) under `native/render/`.

| File | Inputs → result | Invariant |
| --- | --- | --- |
| `shadows/core/eligibility.hpp` | `resolve_base(preferences, caps, world)`, then `resolve_rt(request, base, deviceFacts, sceneFacts, budget)` → decisions with ordered reasons | Missing optional code gives a valid base. No device calls. |
| `shadows/core/coverage.cpp` | `classify(region, light, receiverBounds, casterIndex, policy)` → raster, hard pair, clear-field actor or union | Unknown fields count as overlap. One result per region. |
| `device/{vk,metal}/ray_scene.*` | Mesh spans and instances → structures per slot, dependencies, tokens | Raster links without it. Never change a BLAS an open query can read. |
| `shaders/primary_visibility.*` | Receiver sample, route, resources → hard scalar or indexed masks with validity | Compile with and without queries. Same BRDF, fog, units and tone mapping. |
| `tests/shadows/hybrid_cases.cpp` | The [CPU cases](../../../research/native-shadows/hybrid.cpp), captures and injected failures | The oracle stays independent of the device. |

### Publication and failure behavior

1. **At load.** Prepare raster first. Then run [activation](#activation-order). Build one BLAS per rigid mesh and revision outside flight. Opaque traversal cannot accept a masked triangle. Never use a rest pose for a released part.
2. **After the last presentation change.** Latch the final [frame](implementation.md#in-memory-contract). Use the same matrices for color, maps and TLAS. A transform-only change may reuse a BLAS. Start with a full TLAS build per slot. Test the last hinge update, negative determinant, released blade, shell transition, late damage and seek.
3. **Before shading.** Check regions and ray demand over all views. On a known failure publish raster before drawing. A compute version writes private masks keyed by receiver, source, pattern and generation. Two 16-bit owner masks cost 7.91 MiB at 1080p. Clear validity on each reuse. Never run a shader with an invalid structure and expect a flag to protect it.
4. **At the receiver.** Validate the actual hit, primitive, depth, normal, coverage and sample. Resolved depth cannot identify a transparent foreground, displaced water or an MSAA edge, so exclude those types or query in the right pass. Any missing sample selects raster for the whole region. No CPU wait.
5. **On failure.** Stop scheduling and retire on completion. A device loss voids the frame. Recover, start with raster and require an explicit retry. Never present a frame with a missing caster during a switch.

### Promotion gates

Proposed limits from [VQ-RT section 5](../optional-ray-tracing.md#5-budgets-and-gates) and [packet 6](qualification.md#comparison-design). None is marked passed. Do not pool devices, APIs, views or engine experiments.

| Gate | Limit |
| --- | --- |
| Complete flight | p95 ≤18 ms, p99 ≤25 ms, sim/wall 0.99–1.01, unchanged physics. Paired and Apple sustained schedules. |
| Disabled | No recurring RT work and no RT allocation after drain. Investigate changes beyond max(0.10 ms, 1% of control p95) against a build without the code. |
| Aircraft tier | Added complete GPU p95 ≤0.7 ms, CPU ≤0.25 ms, peak GPU memory ≤32 MiB, including TLAS, queries, output, resolve and barriers. Report raster standby separately. |
| Later combined tier | GPU p95 ≤1.5 ms and ≤128 MiB in total. A failed aircraft tier cannot borrow it. |
| Image | Hard hits agree away from declared edges. For 16 raw samples visibility MAE ≤0.02 and p95 error ≤0.10 at 2/30/100 m. 4 and 8 need their own limits. Report thin parts, motion and resolved output separately. |
| Reversibility | Failed allocation, missing queue, stale result, suspend, device loss, stale latch, restart. No unrequested reactivation. Memory returns to baseline. |

For a deterministic pair compute **p95 of per-frame GPU differences** on matched presentation IDs, and also the [per-run percentile change](qualification.md#pair-admission). [M15](../../research/native-shadows-2026-12-11/math-review.md#m15--percentile-traps) shows why both are needed. Never add isolated pass percentiles. The +0.5 ms allowance covers default visuals together. [Existing RT measurements](../../research/native-shadows-2026-12-11/rt-evidence.md) · [Application inputs](../../research/native-shadows-2026-12-11/field-review.md#what-main-now-supplies)
