# Ray-traced realism (VQ-RTL)

**Research only. No realism tier is qualified; keep the existing Full mode as the control.** The research build can fly the Ugly Stik with a reflected field, a shaded wing, filtered diffuse light and traced water. The regular patched engine does not contain this [patch series](../../research/performance/raytracing/realism/series).

This page owns the lighting trials, their results, the quality protocol and the budgets. [Execution order](ray-tracing-execution.md#start-here) sets what comes next. [VQ-RT](optional-ray-tracing.md) owns modes, admission and the shipping routes. Step IDs below take the prefix `VQ-RTL-`. This plan replaced VQ-RT-R1, R2 and G1.

[Build](../../tools/graphics/raytracing/README.md#optional-realism-experiments) · [Flight comparisons](../../research/performance/raytracing/realism/README.md#flight-comparisons) · [Decisions](../decisions/graphics-policy.md#ray-traced-realism-adds-light) · [Audit and sources](../research/ray-tracing/VQ-RTL-01/README.md) · [Roadmap](../../ROADMAP.md#graphics-landscape-and-readability)

**Reading the counts.** 16/4/1 means sun / ambient / reflection rays per pixel. [Maximum](../research/ray-tracing/VQ-RTL-D7/README.md) is 16/4/1 with combined lighting and needs `OPENRC_RT_MAXIMUM=1` plus renderer support. The 4/3/1 `balanced` and 4/1/1 `reduced` arms are developer comparisons.

## Qualification priorities

**Keep the existing presets.** Ranges are paired GPU p95 increases over lane Off across three rounds in a frozen viewport ([V2](../research/ray-tracing/VQ-RTL-V2/README.md)). Whole-flight and image gates are separate.

| Test and limit | Result | Decision |
| --- | --- | --- |
| RTX 3060 Ti, Club 1080p, 2.5 ms | [16/4/1: 4.13–4.20 ms; 4/1/1: 1.16–1.26 ms](../research/ray-tracing/VQ-RTL-V2/README.md#club-and-lake); [4/3/1: 2.07–2.09 ms](../research/ray-tracing/VQ-RTL-V2/README.md#three-ambient-rays) | Reject 16/4/1. 4/1/1 adds grain. Profile 4/3/1 further. |
| RTX 3090, lake 1440p, 4 ms | [Maximum 7.30–7.62](../research/ray-tracing/VQ-RTL-V2/README.md#maximum-at-the-lake), [4/3/1 4.54–5.40](../research/ray-tracing/VQ-RTL-V2/README.md#balanced-at-the-lake), [4/2/1 5.28–6.18](../research/ray-tracing/VQ-RTL-V2/README.md#two-ambient-rays-at-the-lake), [4/1/1 2.52–2.54 ms](../research/ray-tracing/VQ-RTL-V2/README.md#club-and-lake) | Only 4/1/1 fits, and it loses detail. Board load varied between series. |
| RTX 5090, 4K, 6 ms | No measured row | Open |

**Blocking problems.**

- **V2/E1 · CPU and stalls.** On [native Linux](../research/ray-tracing/VQ-RTL-V2/README.md#native-linux-chase) 4/3/1 held pacing but added **0.534 ms per frame on the main thread** against 0.25 ms allowed. The [Windows chase](../research/ray-tracing/VQ-RTL-V2/README.md#real-time-chase) stalled with both Off and balanced, and so did the first Linux Off run. The cause is unknown.
- **E2/H3/L4 · Coverage and fallback.** Parity under failure and scene change is not proven. Traced water lost to active planar at paired p95, so the [water fallbacks](../research/ray-tracing/VQ-RTL-L4/README.md#active-planar-cost) stay.
- **V1/V2 · Acceptance.** Missing: production native backend, matched inputs, peak memory, real display timing, independent references, and pilot review at low sun and night.

## 1. Diagnosis

The [six Club views](../research/ray-tracing/VQ-RTL-00/README.md#captures-run-24) improve under the clubhouse roof and in the aircraft shadow. The pilot still sees a largely uniform field, the shadow loses contrast at golden hour, and the wing lacks a convincing reflection of the ground. More changed pixels do not mean a more accurate picture.

| What the code does | Improvement to prove |
| --- | --- |
| The patched engine returns approximate reflected colour and emission per caster, and shares samples across pixel quads. | Shade the **actual hit**, with its normal, material and shadow. Keep the old result as a measured fallback. |
| By default the sky shader clamps downward directions to the horizon, so ambient and reflections see no field. Trials and an [optional daylight setting](#1a-give-the-sky-and-field-separate-roles) already fill that hemisphere. | Separate diffuse irradiance, directional radiance and the displayed sky. |
| The [Stik](../../app/aircraft/ugly_stik_finish.gd) has an atlas, film normals and propeller grain. Some shadow meshes have no visible material. | Find which sources survive a reflection, a flight-shell switch and distance. |

Read the [scene audit](../research/ray-tracing/VQ-RTL-01/geometry.md) before changing data layouts, the [signal audit](../research/ray-tracing/VQ-RTL-01/signals.md) before changing a light sum, and the [shipped games review](../research/ray-tracing/VQ-RTL-01/games.md) for test ideas.

## 2. Principles

1. **Judge from the pilot's position.** Orientation, contact and motion cues come first. A cleaner screenshot does not excuse a trail during a pass.
2. **One owner per contribution.** Raster owns primary visibility. Replace a diffuse or specular term with a complete estimate in the same units. Keep visibility, radiance and material response distinct.
3. **Native first.** Per-frame scene work and GPU scheduling in C++, shading in GLSL, settings and orchestration in GDScript, offline analysis in Python.
4. **Protect the controls.** Keep saved choices, both engine defaults, Automatic, shadow settings, self-test and crash marker. No RT work on Compatibility or Mobile; check shared changes there, including Apple Silicon. [Metal trials](apple-metalfx.md) are separate.
5. **Recover one step at a time.** Every technique has its own off switch and a known lower tier. No shader compilation, scene discovery or texture readback in steady flight.

## 3. Phases at a glance

Phases group the research by subject. The execution page sets the working order.

| Phase | Exit question |
| --- | --- |
| [0 · Measure](#4-phase-0-measure) | Can a failed test tell bad inputs, a missed ray and a bad reconstruction apart? |
| [1 · Inputs](#5-phase-1-repair-the-inputs) | Which gains survive fixed exposure and moving pilot review? |
| [2 · Native foundation](#6-phase-2-native-foundation) | Are IDs correct through motion, failure and material swaps? |
| [3 · Added light](#7-phase-3-ray-tracing-adds-light) | Is each light contribution reproduced before coverage widens? |
| [4 · Clean signal](#8-phase-4-clean-signal) | Is detail recovered without trails? |
| [5 · Bounce, foliage, night](#9-phase-5-bounce-light-foliage-and-night) | Does each effect pass its own cost and failure tests? |
| [6 · Top tier](#10-phase-6-top-tier) | Does each addition improve on phase 5? |

**Dependencies.** V1 → H0 → H1 → H2a → L1 gives the first opaque hit. H4a → L2 and H2b/H3 → L3a → L4 extend it. V2 and E1 measure throughout. L6a guide design starts in H0. L3b waits for L6. C1, C3 and C4 are independent. No SDK blocks the first lit reflection.

## 4. Phase 0: measure

### 0a. Reconstruct the baseline

**V1a · Identity.** Follow the [measurement protocol](global-performance-visual-quality.md#baseline-protocol). Pin revision, patch list and hashes, backend, settings and effective route, GPU and driver, every pixel size, camera, weather, tick and presentation fraction, seeds, AA, exposure and sky generation. Log built, traced and rejected instances by reason. For stills freeze camera and clock and wait for matching generations. Save linear EXR before the tone curve, a display PNG and object masks. A timeout is inconclusive.

| Control pair | Question |
| --- | --- |
| Official Off vs lane Off, startup setting both ways | Does the patched engine change pixels or allocate inactive resources? |
| Official Off vs official aircraft shadows | Is the composite calibrated on diffuse receivers, including overcast? |
| Lane Off vs Full High, then Full vs one changed term | What does integrated RT add? |
| Full vs the same build with hit colour, ambient, specular or sharing off | Does the defect enter through geometry, lighting or reconstruction? |

Keep a coverage matrix of renderer × graphics profile × fixed or flowing time × effective ambient and reflection sources. Turning off sharing (patch 0018) also changes sample directions: freeze the ray stream to isolate pooling. [Launch switches](../research/ray-tracing/VQ-RTL-01/README.md#capture-controls)

| Step | Result | Open |
| --- | --- | --- |
| V1a | [Six startup configurations, identical pixels with RT off](../research/ray-tracing/VQ-RTL-H0/README.md#ugly-stik-with-rt-off) in a still view | Repeat in a moving pilot view, with linear radiance and GPU time |
| V1b · Fixed views | Run 24 poses at 1920×1080, 4× MSAA | Masks for noon and golden-hour film, underside, fin, wheels and shadow; chase runway; lake and shore; porch and wall; pilot grass and treeline. Add the MT8 rim, Extra shell transition, canopy, overcast Stik, windblown flag, runway lamps and strips. Repeat the flight on Green. |
| V1c · Reference | [Independent Cycles batches, 30 linear patches](../research/ray-tracing/VQ-RTL-P2/README.md) for diffuse, mirror, GGX and emission | Field-scene calibration. Use Mitsuba for a disputed material. A field that cannot be matched is for paired review only. |
| V1d · Motion | [Scripted pilot pass, takeoff, camera cut and image quality](../research/ray-tracing/VQ-RTL-V1d/README.md) | 30 m/s low pass at 30, 60 and 120 Hz, then faster than one shadow width per frame; bank against trees, pause, seek, reset, world replacement. Large errors grew near the camera cut. |
| V1e · Surface identity | [Two-geometry, miss and malformed-input controls](../research/ray-tracing/VQ-RTL-V1e/README.md) on both devices | — |

### 0b. Establish where time goes

**V2.** Label scene upload, BLAS, TLAS, prepass, direct visibility, secondary queries, hit shading, filtering, composition, lake and probes with device timestamps. Do not sum overlapping spans. Measure the inline path by changing one specialization per run. Count rays, hits, misses and rejections in a separate pass, never in timing runs. Results: [budget table](#qualification-priorities) and [display](../research/ray-tracing/VQ-RTL-V2/README.md#display-comparison) and [lake](../research/ray-tracing/VQ-RTL-V2/README.md#lake-sampling-quality) quality, which favour three ambient rays among the reduced counts. Both quality references use the same renderer.

**E1.** Profile the [controller](../../app/render/ray_tracing/controller.gd): light selection, marks, cloth, reconciliation, waits and render thread, at noon and night. [Peak marking fell](../research/ray-tracing/VQ-RTL-E1/README.md) from 118 to 81 ms at noon and from 114 to 79 ms at night. Open: the [night cost of light selection](../research/ray-tracing/VQ-RTL-E1/README.md#native-chase-at-noon-and-night), one 462 ms stall and render-thread attribution. The [compiler trial](../research/ray-tracing/VQ-RTL-E1/README.md#dynamic-vector-reads) stays outside the series.

## 5. Phase 1: repair the inputs

### 1a. Give the sky and field separate roles

**In the code.** [atmosphere.gd](../../app/render/atmosphere.gd) reads `OPENRC_RT_SKY` on High Forward+ (`color-haze`, `color-field`, `sky-haze`, `sky-field`, `stock-field`, variants without the solar disc, and `column`). The player setting [Photographic daylight](../VISUAL-QUALITY-PLAN.md#photographic-daylight) (Off by default) uses the daylight column, a neutral lower hemisphere and no solar disc in the lighting cubemap; its bounce option turns on SSIL. The displayed sky keeps its own clamp.

**Results.** [Official-engine flight](../research/ray-tracing/VQ-RTL-L1/README.md#vq-07e--field-reflections-in-flight): keep normal lighting. `stock-field` helps close inspection but changed only 137 pilot pixels, and sky ambient without the disc darkens the wing. [Cards and blocker](../research/ray-tracing/VQ-RTL-L1/README.md#windows--rtx-3090): sky ambient with a lit field gives a dark underside.

- **A0.** Four captures cross ambient source (colour or sky) with lower hemisphere (haze or lit field), with one sun and exposure. Record the state that finally resolved, also after a paused sky edit. A control that resolved to another setting is invalid.
- **A1.** Fill negative `EYEDIR.y` only in `AT_CUBEMAP_PASS`: mean field reflectance × incident sun and sky irradiance / π, blended at the horizon. Derive it independently of the cubemap being updated. Leave the displayed sky byte-identical. Do not count the solar disc twice, and use the engine's horizon factor once. Coordinate with [Sun](sun.md) and [sky](sky-clouds-weather.md).
- **A2.** Compare upward, vertical and downward cards under `AMBIENT_SOURCE_SKY`. If the roughest environment lookup fails as irradiance, compare low-order spherical harmonics. Compatibility keeps colour. Test fog and emission separately.

### 1b. Separate surface response from lighting

| Step | Result | Open |
| --- | --- | --- |
| M1 · Aircraft finishes | [Film glints at 20, 50 and 100 m](../research/ray-tracing/VQ-RTL-M1/README.md) | Keep F0 near 0.04 and sweep roughness 0.12–0.22 around 0.20. Test metal, varnish, coat and canopy on their own parts. Check the engine's roughness limiter first. Keep [aircraft contracts](../AIRCRAFT_CONTRACT.md) and [graphics gates](advanced-graphics.md). |
| M2, M4 · Field materials | [Low-sun grass, foliage and pane response isolated](../research/ray-tracing/VQ-RTL-M2/README.md) | Calibrated lawn colour, macro variation, blade lean and the [low-sun response](../research/ray-tracing/VQ-RT-S8/README.md); tree roughness, treeline sheen and glass on one asset each. Hand changes to [grass](grass-quality.md) and [ground](ground-surface-realism.md). [Data shortlist](../research/ray-tracing/VQ-RTL-01/README.md#reference-assets) |
| M3a · Black lake | [Cold capture reproduced](../research/ray-tracing/VQ-RTL-M3/README.md). Still captures now [warm the probe up](../../app/render/lake/lake_reflection.gd). | Other renderers; provider changes in flight. A zero mask during active planar rendering prevents an override; restore it on exit or failure. |
| M3b · Water interface | [Ten linear checks pass](../research/ray-tracing/VQ-RTL-M3/README.md#m3b-surface-and-transmission), but the matched shader darkened the lake. Capture-only behind `OPENRC_LAKE_CAPTURE`. | Separate transmitted radiance, body scatter and reflection, using underwater path length and Fresnel once per path. Compare exact air–water Fresnel at 0°, 60° and 80°; changing SPECULAR from 0.76 to about 0.357 matches normal incidence only. Verify calm, windy, dark and backlit water. |

### 1c. Colour and atmosphere

- **A3 · Tone curve.** Today: ACES by day, AgX below a [sun-elevation switch](../../app/render/world/sky_state.gd). All-day AgX is the D2 candidate, but it [reduced daytime wing contrast](../research/ray-tracing/VQ-RTL-M1/README.md). Keep both defaults until an alternative passes. Open: white 6–16, contrast 1.0–1.25, Mix glow 0.03–0.08, PBR Neutral if readability drops, a calibrated field photograph with a grey card, the [readability checks](../tools/graphics.md#compare-captures), FW/TOD gates and owner review.
- **S3 · Atmosphere.** The [daylight column](../research/ray-tracing/VQ-RTL-S3/README.md) reduced near-white coverage at sunrise and kept the night control. Its [2–6° transition](../research/ray-tracing/VQ-RTL-S3/README.md#dawn-and-dusk) cut the largest reversal difference from 220 to two display levels. It now runs inside Photographic daylight. Open: a live circuit, accelerated twilight and pilot acceptance; then a full atmosphere (transmittance, multiple scattering, sky view, aerial perspective) under the sky owner, with limb darkening under SUN-D2 and A1/A2 recalibrated.

## 6. Phase 2: native foundation

### 2a. Preserve behaviour during the port

**Contract.** One path submits work. Keep tree reads on the main thread. Publish immutable changes before render-thread shadow culling. Skip unchanged uploads. One native scene service per world. Restore ownership in the same frame on failure. Switch one family at a time and retire a script path only after parity and the CPU gate. Keep the official composite.

| Step | Result | Open |
| --- | --- | --- |
| E2a · Shadow mode | Native predictions match the script for [static gates](../research/ray-tracing/VQ-RTL-E2a/README.md), [light slots](../research/ray-tracing/VQ-RTL-E2a/README.md#light-slots), [cloth](../research/ray-tracing/VQ-RTL-E2a/README.md#cloth-transforms) and [world handoff](../research/ray-tracing/VQ-RTL-E2a/README.md#scene-handoff-and-repeated-rows) | Remaining inputs, failure paths and costs. GDScript stays in control. |
| E2b · Native control | [Flag transforms](../research/ray-tracing/VQ-RTL-E2b/README.md) and [light selection](../research/ray-tracing/VQ-RTL-E2b/README.md#native-light-selection) match, behind developer switches (`--rt_flag=native`, `--rt_slots=native`) | Incomplete batches, node replacement, load failure, return Home, a night scene with no sun; other families |

### 2b. Make a hit addressable

| Step | Result | Contract and open work |
| --- | --- | --- |
| H0 · Surface table | [Startup-gated lookup](../research/ray-tracing/VQ-RTL-H0/README.md), identical on both devices, with overflow and recovery | Prove generation matching for every presented frame, expose invalid ordinals, account for transient and retired memory. Forced feature absence and teardown leave no stale references. |
| H1 · Identity | [Material and instance from committed hits](../research/ray-tracing/VQ-RTL-H1/README.md); [transactional publication](../research/ray-tracing/VQ-RTL-H2a/README.md) | Map the final TLAS ordinal to geometry span and material. Publish or roll back TLAS and table together. The script TLAS stays independent. Qualify failures on the production path. |
| H2a · Geometric normal | [Per-primitive edge stream](../research/ray-tracing/VQ-RTL-H2a/README.md#what-surface-did-the-ray-hit) through mirrored, compressed geometry | Offset secondary origins along the geometric normal with a tested error bound. Check struts and near contact for acne. Verify position fetch before comparing it. |
| H2b, H3 · Attributes and materials | [UVs, one albedo, scalar response, reflected normals, one normal and one roughness map](../research/ray-tracing/VQ-RTL-H3/README.md); [clearcoat](../research/ray-tracing/VQ-RTL-H3/README.md#secondary-clearcoat); [baked arrays](../research/ray-tracing/VQ-RTL-H3/README.md#baked-arrays); [aircraft layers](../research/ray-tracing/VQ-RTL-H3/README.md#flight-albedo-layers) | Mapped coats and ORM stay on the fallback. Extend residency to scenery after the hero result holds in motion. Decode colour once; treat masks, normals and roughness as data. Ray-cone mips. Distinguish unsupported, unset and black. No runtime dependency on writable compressed images. |

**Next flight gate.** The [parked field](../research/ray-tracing/VQ-RTL-A4/README.md) lit 446 of 560 instances: rank the missing spans by visible contribution. Check the copy-dependency cost with RT off. Before temporal reuse, invalidate history for changed textures, rebuilt geometry and reassigned MultiMesh slots.

## 7. Phase 3: ray tracing adds light

### 3a. Prove one lit hit before extending reach

**L1 contract.** At the nearest accepted hit compute outgoing scene-linear radiance. On the diffuse fixture: `Le + ρd × (E_direct + E_sky) / π`. Count source colour, cosine, secondary shadow and cloud once; check the engine's π convention; apply haze to the travelled segment; do not recurse. Replace the old hit estimate **before** quad averaging. Blend hit and environment with complementary weights. Pass incident reflection to the receiver's BRDF and keep the coat separate. A shaded metal hit needs a specular response or a labelled approximation. When a blocker enters the light path the reflected face must fall while the unblocked reflection stays in its repeat band; repeat with zero sun. [Packed-colour control](../research/ray-tracing/VQ-RTL-V1e/README.md)

| Step | Result | Open |
| --- | --- | --- |
| L1 | [Unseen blocker measured in the reflection pass](../research/ray-tracing/VQ-RTL-L1/README.md); direct term matches a diffuse face | Coat toggle, full occlusion, adjacent bright and dark materials, a visible Stik close-up gain |
| H4a · Parked terrain | [Field comparison](../research/ray-tracing/VQ-RTL-L2/README.md) | Take the nearest of terrain and mesh. A caster-sphere early exit cannot reject terrain. |
| H4b · Wider terrain | [Runway and grass materials, horizon closed at the 800 m seam](../research/ray-tracing/VQ-RTL-H4b/README.md) | The [moving scan](../research/ray-tracing/VQ-RTL-H4b/README.md#moving-across-the-seam) found no edge buffers for new hits. Residency, first-draw streaming, field edge, empty tile, teleport and cost. No second ground bounce. |

### 3b. Replace ambient and widen the useful field

- **L2, A4.** For cosine-weighted rays, mean radiance estimates irradiance / π. A free ray samples the sky, a hit uses L1. Blend complete alternatives at the range boundary, and bypass traced visibility and SSAO on the replaced term. [Fixtures](../research/ray-tracing/VQ-RTL-L2/README.md) and a [spatial filter](../research/ray-tracing/VQ-RTL-A4/README.md) exist; four samples show grain. Open: compare 1.5, 3, 5 and 10 m; 8 or 16 samples only in measured regions; a coloured underside, porch occlusion and constant-sky conservation.
- **L3a.** Keep one narrow reflection ray and the 0.25 roughness cutoff. Extend from 2.5 m towards the 100 m cap in measured steps, and fade partial coverage and out-of-range hits to valid environment light. [Hit classes](../research/ray-tracing/VQ-RTL-L3a/README.md) show field hits on the parked fin, fuselage and raised wing. The 100 m trial is diagnostic. **L3b** is in phase 4.

### 3c. Make the lake a separate receiver

**L4 contract.** Trace from the displaced water with its wave normal, one ray per eligible pixel. Opaque depth sees through this surface, so use the water pass or its own depth and normal. Sample sky on a true miss; use a valid probe where data is missing, per pixel or for the whole frame with its mask restored. The static probe does not contain the moving aircraft; the traced path must. Keep the sun glint in one path. No feedback into planar or probe captures, and no planar render at the same time.

**Result.** [Off-screen Stik on displaced water](../research/ray-tracing/VQ-RTL-L4/README.md), [wing markings](../research/ray-tracing/VQ-RTL-L4/README.md#aircraft-covering) and [tracking across 13 positions](../research/ray-tracing/VQ-RTL-L4/README.md#moving-target). Against [active planar](../research/ray-tracing/VQ-RTL-L4/README.md#active-planar-cost) it lowered the median but added 0.66–1.42 ms at paired p95. **Keep planar and probe.** Open: competing skins, shore transitions, motion and total marginal cost.

### 3d. Spend rays where the pilot can see the result

| View | Protect first | Reduce first under pressure |
| --- | --- | --- |
| Pilot, distant aircraft | Thin parts and the moving shadow; the aircraft in visible reflections | Broad gloss, then indirect updates on distant scenery |
| Chase or parked | Film, chrome, canopy, reflected wing; mixed silhouettes at full resolution | Rough background |
| Lake in view | Visible water tiles and off-screen geometry | Half extent away from shore and aircraft edges |
| Night circuit | Landing and guidance lights, housing stops, lit strips | Decorative shadow samples |

Compare the inline path with a tile list only once material and coverage guides exist. Do not read GPU counts back to schedule the next frame. Never change a saved setting or simulation work to meet a render budget. [Smaller ground budgets](../research/ray-tracing/VQ-RTL-L6a/README.md#ground-sampling) still added 4.23–4.28 ms at paired p95 on the 3060 Ti: rejected at 1080p.

## 8. Phase 4: clean signal

### 4a. Supply the right data at the right time

| Step | Result | Decision and open work |
| --- | --- | --- |
| L6a · Spatial | [Quad strata, three-ray azimuths](../research/ray-tracing/VQ-RTL-L6a/README.md): lower error than High in both passes, below 2.25 ms on Uranio. [Half resolution](../research/ray-tracing/VQ-RTL-L6a/README.md#half-resolution-spatial-reconstruction) lost a thin reflected blocker. | Keep full-resolution mirror rays. Request depth and normal/roughness even with SSAO off. Filter diffuse and specular separately. Evaluate mixed MSAA edges inline. Give transparent layers an explicit fallback. Keep buffers per view. |
| L6b · Indirect history | [Post-opaque motion and rejection](../research/ray-tracing/VQ-RTL-L6a/README.md#l6b-post-opaque-motion); [subpixel pan](../research/ray-tracing/VQ-RTL-L6a/README.md#subpixel-motion) | Outside flight presets. Only static receivers may reuse history, for indirect light. Reject disocclusion, moving hits, changing light, new generations and invalid coverage. Reset on resize, seek, cut, world or mode change. [Pass order](../research/ray-tracing/VQ-RTL-01/signals.md#make-l6-feasible-before-selecting-a-filter) |
| L3b · Wider gloss | [Bronze rim still mottled at 0.30 with four rays](../research/ray-tracing/VQ-RTL-L3b/README.md) | Keep 0.25. Reopen after L6. Use the reflected-direction PDF and weight the lobe once. |

### 4b. Resolve moving shadows without history

- **S1.** Keep conservative cone bounds. A centre miss does not clear the disc. For a perpendicular receiver the full projected diameter is `2d tan(0.265°)`. Test 2, 30, 50, 100 and 300 m with the 24.52% strip against 256 or more samples, inside the [VQ-RT limits](optional-ray-tracing.md#5-budgets-and-gates). [Result](../research/ray-tracing/VQ-RTL-S1/README.md): four stratified rays with a spatial filter gave 75.26% visibility against 75.48% analytic, and a [moving strip](../research/ray-tracing/VQ-RTL-S1/README.md#moving-strip) cleared its old shadow in one draw. Open: banked aircraft and glancing angles.
- **N1.** Each lamp keeps its own disc radius, mask, housing stop and count. The regular lane (patch 0019) takes omni and spot IDs, separate stops and one shared count; it skips area lights. [Result](../research/ray-tracing/VQ-RTL-N1/README.md): four rays put the shadow width within one pixel of the analytic one, and a [disc transition](../research/ray-tracing/VQ-RTL-N1/README.md#range-crossings) smooths range crossings. Open: landing beams, the five-ray cost in live flight and the [stock night pose](../research/ray-tracing/VQ-RTL-N1/README.md#club-at-night). Repeating a frozen frame repeats the same samples, so use a fixture with independent samples as the reference.

### 4c. Compare providers independently

- **C2.** Start with the open spatial filter. FidelityFX reflection filtering only where history and guides hold; its binary temporal shadow filter cannot take the multisample mask. NRD only in an optional build, with memory receipts and zero-history SIGMA for direct shadows. One provider per signal per device. [Provider memory](../research/ray-tracing/VQ-RTL-01/signals.md#provider-memory)
- **P1.** DLSS Ray Reconstruction is a separate temporal route: noisy colour and matched guides, no MSAA, upscaler or second filter on top, and the propeller disc composited once. Experimental until D3 and the package gates are resolved. Keep Windows Streamline and Linux NGX trials apart.

## 9. Phase 5: bounce light, foliage and night

| Step | Result | Open, stop or expand |
| --- | --- | --- |
| L5a · One irradiance volume | [18 room and pavilion checks](../research/ray-tracing/VQ-RTL-L5a/README.md). Distance moments alone leaked through a wall; short visibility segments fixed the sealed case. | Keep L2 as the receiver control. Explain the [runway disagreement](../research/ray-tracing/VQ-RTL-L5a/README.md#stik-replay) and the error near an open door. |
| L5b · Snapped volumes | [Overlap, teleport, invalidation and seek](../research/ray-tracing/VQ-RTL-L5a/README.md#snapped-cascades) | 16³ cascades cost 65,536–262,144 primary rays before shading. Budget updates by changed cells, distance, age and visibility. Measure bytes and age, a split pilot and aircraft, and strobe decay. |
| H5 · True alpha | [Cutouts on both devices](../research/ray-tracing/VQ-RTL-H5/README.md); [solid marks for people](../research/ray-tracing/VQ-RTL-H5/README.md#solid-marks) improved residency but reduced opaque hit coverage | Sample the correct mip and threshold before confirming a hit. Test bark, gaps, wind and hedge against hashed coverage. Micromaps only after measuring candidates and memory. |
| N2 · Many lights | [Mean recovered, protected lamp kept](../research/ray-tracing/VQ-RTL-N2/README.md); four samples more than doubled red variance at 16 lights | Keep the flight path exhaustive. A resampler must give every eligible light nonzero probability, use correct weights and preserve [functional priority](local-lights.md#levels-and-budget). |
| N3 · Strips | [21 checks: pulses, occlusion, highlights](../research/ray-tracing/VQ-RTL-N3/README.md) | Tie strip geometry to a lamp ID and avoid duplicate specular. A pulsing strip over grass. [Night lighting](night-flight-lighting.md) owns intensity and stops. |
| S2 · Grass contact | [Distant tree changes removed](../research/ray-tracing/VQ-RTL-S2/README.md); [camera pan](../research/ray-tracing/VQ-RTL-S2/README.md#camera-pan) keeps the screen edge clean, with up to six foreground pixels off on return | Experimental. Screen rays ≤ 1 m for missing grass only. Reject dark fringes, grazing loss and edge popping. |

## 10. Phase 6: top tier

| Step | Result | Open |
| --- | --- | --- |
| L7 · Second bounce | [Recovered with L5 and L6](../research/ray-tracing/VQ-RTL-L7/README.md), including [moving receivers](../research/ray-tracing/VQ-RTL-L7/README.md#moving-receivers) | Stop if the ordinary circuit does not gain enough |
| P2 · Offline reference | [256-sample HDR frame; 0.00114 RMSE between P2 and Cycles averages](../research/ray-tracing/VQ-RTL-P2/README.md); [recorded poses repeat exactly](../research/ray-tracing/VQ-RTL-P2/README.md#recorded-poses) | Full-scene calibration. One frozen state at a time; reset on any change. An estimator is never its own only reference. |
| S4 · Shafts | [Reduced Stik contrast at 20 and 50 m](../research/ray-tracing/VQ-RTL-S4/README.md) | Keep ordinary fog. A traced version only for a documented range failure. |

## 11. Licensing track

C1, C3 and C4 run with the [package owner](../../tools/graphics/native/README.md) before public distribution of any NVIDIA package, including the existing one. Follow [project licensing](../../LICENSING.md) and the [licensing record](../research/ray-tracing/2026-12-13-rtx-sdk-licensing.md). This plan grants no redistribution permission.

- **C1.** Keep OpenRC and the open build independent. Per platform list component, source, version, hashes, licence revision, allowed files, notice and excluded developer tools. Fetch restricted sources outside the repository. Review generated shader blobs as well as libraries. Verify a clean build without vendor downloads.
- **C3.** Per SDK review attribution, mark approval, splash, about box, credits, end-user terms, first-run notice and release notification. Check the [DLSS supplement](https://github.com/NVIDIA/DLSS/blob/main/LICENSE.txt), [NRD](https://github.com/NVIDIA-RTX/NRD/blob/master/LICENSE.txt) and Reflex separately. Packages stay private while a right or approval is unresolved.
- **C4.** The Windows package notes and [FAQ](../../tools/graphics/native/README.md#can-i-use-this-package-for-certified-training-or-vehicle-control) state the recreational scope. Exclude certified training and real vehicle control. Review again if the scope changes.

## 12. Budgets and verification

D5 working limits are **total added GPU time over lane Off** on the same inputs, including acceleration structures and reconstruction. Freeze them after L1/L2. Start every device at a real 1920×1080. The [VQ-RT tier and Off limits](optional-ray-tracing.md#5-budgets-and-gates) also apply.

| Device and output | Candidate | GPU p95 of paired differences | Added peak VRAM |
| --- | --- | ---: | ---: |
| RTX 3060 Ti 8 GiB · 1080p | High with lit near reflections, skylight and eligible lake | ≤ 2.5 ms | ≤ 256 MiB |
| RTX 3090 · 1440p | Maximum trial with filtering and probes | ≤ 4 ms | ≤ 512 MiB |
| RTX 5090 · 4K | Maximum experiments chosen by evidence | ≤ 6 ms | ≤ 512 MiB |

**Cost.** At least three alternating pairs on an idle host, ≥ 10 s warmup and ≥ 60 s measured per arm. Run the same tape to completion in every arm; if any run is too short, extend the tape and rerun the series. Use the [paired cost tool](../../research/performance/raytracing/realism/README.md#paired-gpu-cost) and report every round. Every valid paired p95 must be within budget. Incomplete evidence is inconclusive. In a separate live flight report main-thread delta (≤ 0.25 ms), render work, waits, process-loop p95/p99 (≤ 18/25 ms), simulation-to-wall (0.99–1.01), stalls, peak memory and 20 warm transitions. Shared visual changes stay in the common +0.5 ms p95 allowance. A shared host cannot settle claims below 0.2 ms.

**Quality.**

- Fix views, masks, exposure, viewing conditions and tolerances before seeing candidates. The tolerance is the larger of the repeat spread and the change after doubling reference samples. If the spread hides the target, improve the reference.
- Stochastic candidates need at least three independent paired seeds; compare the median of the paired changes. Deterministic paths must repeat exactly.
- Require a mean FLIP gain beyond repeatability on each targeted region, with region p95, edge width and signed linear error. Other views stay in their repeat band. Keep HDR-FLIP and display FLIP apart. Compare clips with ColorVideoVDP and inspect the worst frames.
- Report shadow displacement, residual contrast in vacated regions and decay in milliseconds. A visible trail, lost orientation or new flicker fails regardless of the average.
- Noon shade of 15–25% is a diagnostic on one diffuse patch only. Compare 25° and 6° sun, haze and overcast with their own references.

**Replay evidence so far.** [Off and Full match all 481 recorded samples](../research/ray-tracing/VQ-RTL-V1d/README.md#accepted-inputs), [every frame has a matching pose through a camera cut](../research/ray-tracing/VQ-RTL-V1d/README.md#continuous-frames-and-camera-cut), the [native chase repeats in four Full arms](../research/ray-tracing/VQ-RTL-H3/README.md#native-chase-replay), and [21 returns Home clear the RT counters](../research/ray-tracing/VQ-RTL-V2/README.md#home-transitions). Open: an earlier timeout, exit diagnostics and peak allocation.

**Release evidence.** Record source review, software tests, GPU results, pilot review and package checks separately. Run synchronization validation, F2 and affected fixtures on Windows and Linux. Keep the same accepted simulation tape with RT off and on. Follow [render rules](../../app/render/AGENTS.md) and [shadow ownership](shadows.md). Rebind companion pins with [rebind.py](../../tools/companions/rebind.py) when presentation sources change. Ask for blinded review of ordinary circuits before promotion.

## 13. Risks and stop rules

| Failure | Action |
| --- | --- |
| Unknown hit, proxy or stale generation | Keep the shadow owner, use validated colour or environment, count failures, hold the new path |
| Device loss, build failure, unsupported feature, scene replacement | Stop submission, restore ownership and effective settings, retire after fences |
| The port changes a deterministic frame | Run the reference path alone and compare ordered inputs before touching lighting |
| Temporal trail, edge loss, unstable water | Return that signal to spatial or inline, or to probe or planar |
| Probe leak, energy growth, missing coverage | Return to L2/A2; inspect moments, ownership and stale cells |
| GPU or memory overrun | Reject the preset. Test one reduction at a time and recheck quality. Keep the player's stored override. |

## 14. Decisions

The [delegated decisions](../decisions/graphics-policy.md#ray-traced-realism-adds-light) keep their IDs.

| ID | Direction and boundary |
| --- | --- |
| D1 | Directional ambient, lit ground, traced sky and probe GI. Replace overlapping terms. |
| D2 | All-day AgX candidate behind the readability gate, with PBR Neutral as fallback |
| D3 | Probe history, and motion-gated screen history on static receivers, for indirect light only. Whole-frame temporal reconstruction is **still undecided**. |
| D4 | Open baseline plus optional NVIDIA components, chosen per signal and package. Compare RTXDI for N2 and SHaRC for L5 only against a working open control. |
| D5 | The budgets in section 12. No performance claim from a GPU name. |
| D6 | Relative lighting units and calibrated cards until S3 |
| D7 | [Maximum trial](../research/ray-tracing/VQ-RTL-D7/README.md): combined lighting at High sample counts, opt-in through [settings](../../app/render/ray_tracing/settings.gd). Scene lights Maximum is independent. |
| D8 | Physically based sky under the sky owner's gates |
| D9 | 512² and 256² starting texture sizes, subject to quality and residency |
| D10 | C++ scene service and native GPU work, GDScript orchestration |

## 15. Toolbox

[Implementation references](../research/ray-tracing/VQ-RTL-01/README.md) · [GPU fixtures](../../research/performance/raytracing/README.md) · [Offline controls](../../research/performance/raytracing/realism/README.md) · [Tool survey](../research/ray-tracing/2026-12-13-toolbox-survey.md). Pin version, licence, inputs and output identity of each adopted tool. A survey entry is a candidate; only a test on the target build shows support.
