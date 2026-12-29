# Advanced graphics and visual quality (VQ-07)

Owner: Visual quality (VQ), with scenery, aircraft, camera, UI and desktop owners. This plan covers the High renderer (Forward+), anti-aliasing and reconstruction, shadows and reflections, atmosphere, and optional vendor features. It owns steps VQ-07a…h and the shared [acceptance gates](#6-measurement-and-acceptance). The [roadmap](../../ROADMAP.md) sets priority and the [global visual plan](global-performance-visual-quality.md) owns the measurement contract.

**State.** High is a real, selectable renderer and Automatic can choose it. Repeated flights, pilot review, package and platform qualification are still open.

## 1. What exists today

| Feature | Default and control | Still open |
| --- | --- | --- |
| Renderer | [Project](../../app/project.godot) base is Compatibility, Mobile on ARM64. Standard uses that base. High uses Forward+. [Automatic](automatic-graphics.md) may choose High on identified dedicated GPUs. | Motion, pacing and package evidence per target |
| High look | [High profile](../../app/render/high_graphics_profile.gd): SSAO, sky reflections, four blended shadow cascades, soft solar shadows (PCSS). [Natural light](../LIGHTING.md#natural-light) is the default. Photographic daylight (scattered sky all day) is Off by default; On and On + bounce (screen-space indirect light) are options. | Visible gain in motion, cost on each target |
| Contact shadows in screen space | Not used. The trial is removed: Godot's version draws [stripes on grass](../research/dynamic-lighting/phase-d-2026-12-25.md#contact-shadows-of-the-engine) | A new look after an engine update |
| Lake reflections | Planar trial (`OPENRC_LAKE_REFLECTIONS=planar`), off. The normal lake probe refreshes on lighting changes. The runway probe [is removed](../research/dynamic-lighting/phase-d-2026-12-25.md#a-reflection-of-the-runway). | [Planar evidence](../research/visual-quality-implementation/VQ-07/planar-lake-2026-10-22/README.md): recognisable reflection, added frame cost. Check clipping, roughness, cost and cleanup |
| Reconstruction | [Automatic](../../app/render/reconstruction.gd) picks MetalFX Spatial when supported with at least 1,000 input rows, else Native. FSR2, FSR3 and DLSS are manual, need High and depend on the engine package. | Motion quality, recovery and pacing. Details: [FSR](amd-fsr-completion.md) · [MetalFX](apple-metalfx.md) · [NVIDIA package](../../tools/graphics/native/README.md) |
| Dynamic resolution | Two controllers on Native bilinear | [Dynamic resolution](dynamic-resolution.md) |
| Home → Fly loading | Shared [timing leases](../research/visual-quality-implementation/VQ-01c/timing-ownership-2026-11-17/README.md) and a [world resource hold](../research/visual-quality-implementation/VQ-01c/loading/world-resource-hold-2026-11-18/README.md) | Background scene warmup was [rejected](../research/visual-quality-implementation/VQ-01c/loading/scene-warmup-2026-10-21/README.md): it slowed Home and added an exit warning |

| Boundary | Owner and paths |
| --- | --- |
| VQ-07 experiments | VQ: `tools/graphics/`, evidence under `docs/research/visual-quality-implementation/VQ-07/` |
| Renderer adaptation | VQ with FW/LU: `app/render/` |
| Aircraft finish | Aircraft owners; AS owns node and binding contracts |
| Vegetation, terrain, scenery | L/LU/SC |
| Sky, time, smoke, incidents | FW/TOD/SUN and SM/CR |
| Profiles, startup, delivery | VQ-06 with UI-23/24 and DT |

## 2. Visible target

Compare on the **Club field** with the **Ugly Stik**, **Extra 300S** and **P-51**, covering runway edge, trees, mountains, lake and buildings. Include an ordinary pilot-camera circuit in every review. Expand to Green Paradise and all enabled vehicles before qualifying a shared change.

- Paint, film, metal, rubber and canopy read correctly up close and at 20/50/100 m, without sparkle or lost attitude.
- Grass, trees, shadows and runway cues stay stable from pilot height.
- Sky, haze, light, clouds and reflections agree by day, cross-sun, dusk, moonlit and moonless night, without clipping or exposure pumping.
- Motion feels responsive, and first use does not hitch.

## 3. What to do first

Correctness, unreadable flight cues and release-blocking pacing come first. Then prefer frequent pilot-view benefit, wide hardware reach, strong evidence and low maintenance cost. An attractive close-up alone has low return.

| Order | Work and owner | Rule |
| ---: | --- | --- |
| 1 | Current baseline and one attributed performance repair · VQ-01c/d, DT-01/10a/11a, LU-10-R1 | Reuse collectors. A failed benchmark is not spare headroom. Limit: 1 day for triage, 2 days per repair before review. |
| 2 | One demonstrated import, filter or marking error · VQ-02a/b | Correct inputs before artistic tuning. No blanket 4K or metallic conversion. |
| 3 | Stable ground and foliage in motion · L9e-R1, [grass](grass-quality.md), [trees](tree-forest-quality.md) | Preserve population and contacts. |
| 4 | Contact and light coherence · VQ-04b, L/FW/TOD/SUN; windsock, foliage and cloud motion · L15a/c, FW-81-R1; smoke · [SM](../SMOKE-PLAN.md) | Use Automatic as the [shipping reference](shadows.md#what-the-game-does-today) and Projected to isolate the planar cue. Visual motion never changes physical wind. |
| 5 | Forward+ qualification · VQ-07a–c | 3 days for parity, 2 days for cost, then review. Stop before effects if parity or cost fails. |
| 6 | One anti-aliasing and one lighting choice · VQ-07d–f | Half a day to screen, 2 days before reviewing a finalist. |
| 7 | Combined High decision and packages · VQ-07g, VQ-06a/b/c | Rerun the final checks after settings and export integration. |

At a limit, stop and record retain, defer or a smaller scope. Keep one runtime candidate per developer and at most two isolated candidates across owners. Each candidate is a separable patch with a known-good fallback. Measured gains and total effort, including failed trials, decide the next item.

For assets, inspect retained packs first, then [Poly Haven](https://polyhaven.com/license) or [ambientCG](https://docs.ambientcg.com/license/) (CC0). Record URL, author, date, licence, hash, scale, channels and import recipe. A photographic sky with a baked sun must not replace dynamic time of day.

## 4. VQ-07 steps

The [October trial](../research/visual-quality-implementation/VQ-07/high-trial-2026-10-21/README.md) proved an integrated Forward+ route on Windows with bounded diagnostics. The owner delegated the default on 2026-11-18.

| ID | Work | Status and proof still needed |
| --- | --- | --- |
| VQ-07a | Freeze manifest, hosts, scenes, motion tapes, cameras and baseline failures, reusing VQ-01c/d | Partly exercised; needs comparable repeated reference runs |
| VQ-07b | Forward+ visual and functional parity with added effects off | Corrections in code; full parity open. If unresolved at the limit, skip d/e/f and go to g |
| VQ-07c | Bare renderer cost, first use, and a total effect budget per named target | First Windows pacing sampled; paired timing, load and memory evidence open. No headroom means no added effects there |
| VQ-07d | Anti-aliasing and reconstruction | FSR2 modes ship as High options ([trial](../research/visual-quality-implementation/VQ-07/fsr2-2026-10-24/README.md)); qualification open. See below |
| VQ-07e | Shadows and reflections: allocation and probes first, then one PCSS, SSR or indirect-light candidate | PCSS, SSAO and optional bounce are in High. Contact shadows and the runway probe are rejected ([LGT-42 and LGT-45](../research/dynamic-lighting/phase-d-2026-12-25.md#tried-and-left-out)). The planar lake is a trial |
| VQ-07f | Bounded atmosphere and effects when FW/SM/CR identify a gap. FW-85 owns the cloud backend | Conditional after c. Volumetric clouds are not required |
| VQ-07g | Renderer decision and qualification of the exact combination | Pending. Early retain or defer is a valid close. Record it in [DECISIONS](../DECISIONS.md) |
| VQ-07h | Vendor packages and [Automatic](automatic-graphics.md) | DLSS, DLAA and Reflex selected by the owner (2026-10-28); wider qualification open. Player frame generation and path tracing are deferred |

For qualification use separate checkouts, import caches and private preferences, with the same engine and assets on both sides. Do not combine an engine upgrade or scenery change with renderer attribution.

### VQ-07b: recheck when renderer code changes

- Sky encoding, exposure, fog and ambient light form one chain ([sky](../../app/render/sky.gdshader), [atmosphere](../../app/render/atmosphere.gd), [exposure](../../app/render/world/exposure.gd)). Do not stack engine auto-exposure on the existing adaptation.
- Depth conventions differ per renderer: test [lake](../../app/render/lake/water.gdshader) depth, refraction and shore. A successful compile is not proof.
- Choose one shadow path per receiver so nothing darkens twice.
- An effect that reads the opaque screen copy can miss canopy, propeller disc, smoke and water. Check ordering before adding a compositor pass. [Godot guidance](https://docs.godotengine.org/en/4.7/tutorials/shaders/advanced_postprocessing.html)
- Keep the interpolated float64 pose as the source for camera, shadow and smoke at 30/60/120/144 Hz. Avoid double interpolation.
- Exercise Home, Workshop, direct flight and every vehicle route through scene replacement and restore.

### VQ-07d: preserve a small moving aircraft

Qualify at **1080p** first, then higher resolutions, then 720p. Apple Retina targets native panel pixels, with drawable, output and internal size recorded separately.

- Name the defect before choosing a treatment: geometric edge, specular sparkle, detail-level loss, dither, history trail or pose jitter.
- Compare one method at a time with other effects and sharpening fixed. FSR2 brings its own temporal AA. Native scale is a quality experiment with extra cost. Try 0.85, then 0.75 only if scaling is needed and the previous step stays readable; 0.67 needs a named reason. Stop at the first lost silhouette or attitude cue, and record actual internal dimensions.
- [Reconstruction](../../app/render/reconstruction.gd) keeps TAA and screen-space AA off, and temporal modes disable MSAA while keeping the saved choice.
- DLSS, DLAA and Reflex are normal settings in the separate Windows NVIDIA package ([evidence](../research/visual-quality-implementation/VQ-07/native-reconstruction-2026-10-24/README.md), [build](../../tools/graphics/native/README.md)). The cross-platform build keeps the [official engine](../../app/get-godot.sh). Player instructions are in the [graphics guide](../../tools/graphics/README.md#fsr2-reconstruction-vq-07d).

### VQ-07e/f: spend headroom selectively

| Candidate | First experiment | Keep the baseline if… |
| --- | --- | --- |
| Directional shadows and PCSS | Tune distance, cascades and bias separately, from two splits (Standard) and four (High), against projected shadows | Contact cues, useful long shadows, flicker or total cost worsen |
| Reflections | Check probe sources across Home, Workshop, Fly, day and dusk. SSR only for a proven water or aircraft gap | Off-screen loss, popping, history lag or update stalls are worse |
| Indirect light | One nearby structure and aircraft: ambient or probe first, then SSAO or bounce | Dark halos, hidden detail or no pilot-view gain |
| SDFGI, VoxelGI, LightmapGI | Only for a building or hangar need | Open-field gain is small, or baked light contradicts time of day |
| Atmosphere | Existing haze first; then sky radiance or a half-resolution cloud pass | The aircraft disappears, lightning trails, or fog applies twice |
| Flight effects | One trail, contact-dust or exhaust candidate from accepted state | Overdraw dominates, or effects lag inputs or reset |

Dust needs surface and contact state; heat haze needs an installed engine. No graphics setting invents humidity, tyre friction, engine force or damage. See [R08, R11, R13, R18, R25](../research/advanced-graphics-2026-10-21/round-2.md).

## 5. Quality profiles and safe adoption

Standard and High are launch choices, Automatic can recommend High, and manual changes persist. On each promoted package verify the renderer that actually launched, invalid or unwritable preferences, failed initialization, kept controller calibration and the fallback appearance.

Keep the pilot view free of compulsory motion blur, depth of field, grain or chromatic aberration. Strong grading, glow and offline supersampling belong to the [trailer workflow](../../tools/trailer/history/cinematic-trailer.md).

## 6. Measurement and acceptance

### Decision rules

Before coding, record the observed problem, one mechanism and owner, baseline, target host, primary measure, protected cues, cost limit and rollback.

- **Optimization** succeeds when the gain exceeds paired-run variation and reaches 5% of the declared complete workload, or removes a named reproducible hitch or memory defect. A faster constructor alone is attribution.
- **Visual improvement** succeeds when the declared defect is repeatably reduced in the pilot view, owner review supports it, and all correctness, readability and cost guards pass.
- **Inconclusive** means keep the control. Allow one predeclared repeat, then stop sampling.
- **Inherited failures** stay failures. New state, shader or readability regressions stop a candidate at once.
- Keep two identities: the frozen baseline for total cost, and the latest accepted control for one candidate's increment. The +0.5 ms allowance does not reset per merge. Percentiles and savings are not additive; remeasure the combination.

### Test order

1. **Valid inputs:** identities, licences, parse and import, actual renderer and AA.
2. **Focused screen:** one reproduced defect, matched A/B, an effect-off control.
3. **Finalist:** full paired sampling, owner checks, blinded review, loading repeats if first use changes.
4. **Combination:** all accepted changes together, stress cases, 20 cycles, total cost. Remove the last harmful addition.
5. **Package:** the exported build on each required platform, startup and recovery, DT cycles and soak, owner circuit. Only this closes shipping gates.

| Changed behaviour | Focused cases before acceptance |
| --- | --- |
| Material or import | Affected aircraft close and at 20/50/100 m, bright and dark background, day and dusk; channels, markings, memory, first load |
| Vegetation, detail levels, batching | Low pass through transitions, aircraft against trees, maximum qualified wind, night lamps; same placements and colliders |
| Renderer, colour, depth | Home/Workshop/Fly, horizon, lake shore, opaque and alpha crossings, contact shadows, night exposure |
| Temporal AA or scaling | Small rolling aircraft, markings, propeller, smoke, disocclusion, zoom, cut, pause and restore |
| Shadows or reflections | Low sun over runway, gear and fences; probe refresh; water with a moving occluder; no double shadow |
| Sky or effects | Named gap plus no-effect control, worst smoke and storm, first emission, reset and restore |
| Preferences or startup | First launch, repeated apply, restart, invalid settings, failed renderer, recovery |

Record unaffected cases as not applicable, never as passed. Stress combined High with small aircraft + foliage + AA, low sun + shadows + reflections, and night or storm + transparent effects.

| Tool | Limit |
| --- | --- |
| [Checked runner](../../tools/godot/README.md), [app commands](../TOOLS.md#app-and-release-commands) | Catches zero-exit engine errors |
| [Visibility runner](../../research/performance/README.md#moving-visibility-reference-vq-01d--cam-22) | Compatibility only, prescribed poses, frozen shader time: it cannot qualify Forward+ history |
| [Shadow](../../tools/shadows/README.md), [tree](../../tools/trees/README.md) and [atmosphere](../../tools/atmosphere/README.md) tools | Check renderer and preconditions first; static fixtures are not flight proof |
| [Native frame evidence](../../research/performance/README.md#native-frame-evidence), [loading probe](../../research/performance/README.md#homefly-loading-and-lake-geometry) | Use `--frametimes` for samples and `--frame-diagnostics` separately for attribution |

### Numerical and human acceptance

| Dimension | Required evidence |
| --- | --- |
| Controlled comparison | Same aircraft, assets, world, inputs, ticks, camera, zoom, sky, resolution, host and driver. No capture overhead inside timed runs. |
| Sampling | At least 10 s warmup + 60 s sample, three alternating A/B pairs. Loading: five fresh-process and five warm repeats with cache state declared. |
| Frame pacing | 60 Hz gate: process-loop p95 ≤18 ms, p99 ≤25 ms, simulation/wall 0.99–1.01. Report uncapped throughput against 16.67 ms. Attribute recurring intervals >50 ms. |
| Visual cost | Compatibility keeps a combined +0.5 ms frame-p95 ceiling. High freezes its measured headroom in VQ-07c per named 1080p/60 target. |
| CPU, GPU and memory | Complete-session CPU, render CPU, GPU where available, draws and primitives, resource counters, real residency if available, process RAM. Missing values stay missing. |
| Loading | Home ≤5 s cold and ≤3 s warm; Fly ≤2 s. Separate construction, import and first draw. Inspect first night, storm and smoke. |
| Simulation | Same accepted state and input results. 240 Hz, float64, collision world and aircraft data unchanged. Never re-record goldens for graphics. |
| Readability | Randomized matched clips and an owner circuit with bright and dark aircraft at close range, 20/50/100 m and beyond. No new repeatable loss of attitude or landing cue. |
| Responsiveness | Same input device, monitor, VSync and scene, with an input-to-photon method and uncertainty. Frame time alone cannot close latency. |
| Presentation | On Windows use PresentMon where useful and keep dropped frames. Separate rendered, displayed and generated counts. |
| Lifecycle | Pause, reset, restore, camera changes, failed setup, field and aircraft switching. No unexplained growth over 20 cycles; DT keeps 50 cycles and a 30-minute soak. |
| Platforms | Actual exported Windows, Linux and macOS runs for each advertised renderer. One Windows GPU cannot set a minimum specification. |

Use the Stik circuit, P-51 high-load flight and Turbo Lumber electric route, with basic coverage of other enabled aircraft, both landscapes, day, dusk, moonlit and moonless night, the strongest qualified storm and maximum smoke.

For flight-feel claims follow [flight logging](../FLIGHT-LOGGING.md): keep a complete baseline `.orfl`, verify exact replay, then compare one candidate on the same tape. Each accepted experiment keeps a manifest, raw measurements, errors, lossless motion samples and an adopt, retain or defer outcome.

## 7. Vendor boundary

Stock FSR2, the Windows NVIDIA package and the AMD SDK candidate have different engine and distribution contracts. Every vendor path needs a pinned SDK or fork, a supported API, OS and GPU, redistribution terms and a maintenance assessment. Run vendor samples first. No vendor feature is required for High, and frame generation cannot rescue a failed native-performance gate. AFMF is a driver feature. [Findings and corrections](../research/advanced-graphics-2026-10-21/README.md#vendor-claims-and-corrections)

## 9. Disposition of the 25 follow-up investigations

The [research ledger](../research/advanced-graphics-2026-10-21/round-2.md) keeps questions, sources and limits. "Selected" means a check, not adoption.

| IDs | Outcome and owner |
| --- | --- |
| R01, R24 | Selected: runtime references and one interpolation phase before judging smoothness · VQ-07a/b, CAM |
| R06, R07, R19 | Selected: GPU attribution, separate presentation metrics, cache conditions, first-use events · VQ-07a/c, DT |
| R15 | Required for a Mac claim: exported startup with an isolated cache · VQ-07c/DT |
| R02, R20 | Conditional: roughness import or one finish adjustment if a defect is shown · VQ-02a/b |
| R03, R22 | Selected: night-light reach, deformed bounds, silhouette transitions · L/LU/SC, VQ-07c |
| R12, R16, R17, R21 | Selected motion matrix separating aliasing from history failures · VQ-07d |
| R04, R05, R11 | Selected: probe sources and shadow allocation before costlier effects. FFT ocean deferred · VQ-04b, VQ-07b/e |
| R13, R23 | Selected where applicable: alpha pass order and first GPU-particle emission · VQ-07b/f, SM/CR |
| R08, R18, R25 | Conditional: bounded sky work for a named gap. Full atmosphere replacement deferred · FW-85/VQ-07f |
| R09 | Deferred: licensed far-field impostor only after a measured scenery bottleneck |
| R10 | Conditional: Material Maker offline if free materials cannot meet a named need · VQ-02b |
| R14 | Conditional: lookup-table addon for trailers only |
