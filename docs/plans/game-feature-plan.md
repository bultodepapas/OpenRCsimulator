# OpenRC game feature plan

**Start with one flight.** Can a pilot tell which way the Ugly Stik is banking at 100 m, then see when the wheels touch the Club runway? Compare the same circuit under the existing daylight modes before building another lighting system. A visible error in attitude, contact or control response takes priority over a richer still image.

This proposal turns **345 entries in 17 categories** into 14 ordered passes. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) sets project priority. The [graphics moonshot](graphics-moonshot.md) defines the visual direction. Each pass links to the implementation or [track owner](../TRACKS.md) that should receive the work. Use that owner's step IDs for code, tests and evidence. Pass numbers and list numbers are navigation aids.

## First five working days

A suggested timebox for one developer with a free test machine. End with a decision about one change. Leave hardware, package and pilot gates open where evidence is missing.

| Day | One task | What to keep or do next |
| --- | --- | --- |
| 1 | **Freeze the reference** (#335, #336). Confirm renderer restart and recovery, then record Home → Fly → Home and the first Stik circuit using the [baseline protocol](global-performance-visual-quality.md#baseline-protocol). | Keep the run identity, flight log, camera samples, cache state and frame timeline. Choose a native-supported Stik setup and verify the RC track setting and actual backend. If the control misses budget, isolate its largest repeatable stall before adding cost. |
| 2 | **Find the first lost cue** (#332, #49). Repeat takeoff, reverse bank, tree crossing, low pass, flare and rollout. Compare with a contrasting P-51. Include identical clips under different labels. | Record first failing tick, distance, projected size and pilot answer. Trace a lost stripe to #163, sparkle to #78, a detached shadow to #55 and smearing to #248. Fix the earliest verified cause first. |
| 3 | **Compare daylight** (#21, #11). Run the [daylight fixture](../../app/tests/capture_daylight.gd) for stills and record a separate live circuit for motion and pacing. Compare Off → On, then On → On + bounce in separate High launches. Leave the sky experiment, circuit override and strip probe unset. | The first comparison changes the whole daylight treatment. Only the second isolates screen-space bounce. Keep the cheaper path on a tie. Reject lost underwing detail, an offscreen pop, a lost bank cue or a new hitch. |
| 4 | **Investigate one defect.** Reproduce the first failure and change a single input at its owner. When device checks are blocked, use #182 below for an independent comparison. | Keep a failing regression case and a clean control. If the issue cannot be reproduced, record the limit and run the [runway reflection comparison](../VISUAL-QUALITY-PLAN.md#runway-reflections) with daylight On, changing the probe alone. |
| 5 | **Challenge the candidate.** Reverse the approach, repeat at Green Paradise and exercise a second affected family such as the HX-700 for lighting. For airplane-only sky controls, use a second airplane and verify unaffected activities retain their own weather. | Compare original, candidate and restored original. Keep the small change only if its benefit transfers. Otherwise restore the control, record why and choose the next unresolved row. |

### First repair candidate

**#182 · M5-W-AUD-05 / FW-81.** The [sky adapter](../../app/environment/sky_appearance_config.gd) now reads the spatial profile’s reference wind for visual drift. Previously the required-zero legacy speed kept the clouds stationary. The [transport contract](sky-clouds-weather.md#cloud-transport-and-restore) preserves older checkpoints.

1. Run the [appearance](../../app/tests/test_sky_appearance_config.gd) and [transport](../../app/tests/test_cloud_transport.gd) checks for `spatial-light-breeze-v1`. Retain Still, explicit aloft, legacy, reversed and calm controls.
2. Verify the [checkpoint comparison](../../app/tests/test_sky_checkpoint.gd) on the Stik and P-51. Keep physics bytes identical with cloud updates on and off. Verify old stationary decks survive restore and subsequent edits use the new policy.
3. Compare Fair-Weather Cumulus in Follow wind with Wind aloft set to 2.5 m/s FROM east and with Still. Check the [rendered shadow masks](../../app/tests/check_sunbreak_projection.gd), then inspect the visible deck and shade in flight through pause and resume.
4. For #54 the [painted wing reference](shadows.md#s11d--restore-direct-lighting-and-realistic-edges) isolates the missing response on stock Stik film. The [pilot review](../../tools/shadows/README.md#pilot-motion-and-viewport-samples) compares matched bank and rollout clips. The [range review](../../tools/shadows/README.md#bank-direction-at-50-100-and-200-m) adds both bank directions at 50, 100 and 200 m with auto zoom and fixed FOV. Collect blind responses before revealing the material. Keep the film opt-in until readability and live performance pass.

## How to work through the list

Read top to bottom within each pass. **List** is the original bullet position, including repeated terms. Follow a cross-reference before starting dependent work. Select only rows whose conditions apply. For example, a clean trial of the current runway probe can close the reflection question without building screen-space or traced alternatives. A deferred character feature never blocks flight work.

| Action | Meaning |
| --- | --- |
| Check | Inspect an existing route or establish a control. Record the outcome and change it only for an observed failure. |
| Improve | Reproduce a documented risk first. Repair the smallest cause if confirmed. |
| Trial | Compare one bounded, reversible alternative with the current result. Require a visible or measurable benefit. |
| Share | Fold this occurrence into the referenced test. Retain its distinct viewpoint or acceptance check. |
| Hold | Wait for the specific need, prerequisite or evidence in the row. |
| Skip | Exclude from the current simulator scope. The row explains why or when to reconsider. |

These are recommendations based on source and design review. A row does not certify that a technique ships or that any particular device supports it. A branded technique names a comparison goal and creates no dependency on its SDK.

### Decision after each change

Select checks by affected behaviour and the claim being made. Start with the smallest reproducer. A UI transition needs input and accessibility checks, an audio change needs listening and timing, and a shared flight renderer needs the full moving, lifecycle and hardware comparisons before promotion. Record a verdict for every trial.

- **Match inputs.** Use the [pinned engine](../../app/get-godot.sh), normal pilot camera and matched aircraft, commands, ticks, FOV, field, weather, exposure, aids and observers. Use the [qualified native backend](../STACK.md#native-backend-policy) where supported. Check supported reference and fallback routes separately. Record actual backend, revision and local changes. Capture images separately from timing. For a visual change verify matching committed state and events. Follow [replay limits](../FLIGHT-LOGGING.md) and [numerical checks](../tools/physics.md#numerical-change-checks) for a physical change. Test input conditioning on the real device.
- **Judge in motion.** Use [blinded comparisons](graphics-moonshot.md#how-a-candidate-wins) at 20, 50, 100 and 200 m with day, dusk and relevant night controls. Record orientation errors, uncertainty, response time, longest loss and touchdown judgement before asking about appearance. Reject repeatable new cue loss. A closer camera cannot qualify a pilot view.
- **Measure the complete workload.** Follow [VQ-01c](global-performance-visual-quality.md#baseline-protocol). For ordinary steady comparisons use at least three alternating pairs with 10 s warmup and 60 s measured per arm. The 60 Hz targets are process-loop p95 ≤18 ms, p99 ≤25 ms and unpaused sim/wall 0.99–1.01. The initial **combined** allowance for added visuals is +0.5 ms at frame p95. Report cold stalls, CPU, GPU, draws, RAM and VRAM separately. Apply stricter owner gates where applicable.
- **Keep a fallback.** Use [renderer policy](../VISUAL-QUALITY-PLAN.md) and existing independent controls for detail, plants, light, shadows, reflections and effects. Start at 1920×1080, native scale, 4× MSAA, Automatic shadows and RT off on Forward+ High. Check Mobile on Apple Silicon at native Retina output with [MetalFX evidence](apple-silicon-performance.md) where applicable. Record output, drawable and internal pixels separately. Keep Compatibility as a recovery and regression path. Preserve manual choices and avoid disabled allocations.
- **Verify lifecycle.** Check camera cuts, pause, resume, reset, cancellation, field switch, Workshop return and teardown. Keep rendering downstream of accepted 240 Hz state. Follow the [clock rules](../../app/render/AGENTS.md). Prefer existing Godot features or the shared native owner before introducing a new renderer or simulation path.
- **Record one verdict.** Keep the owner ID, baseline, one changed variable, expected and observed result, cost, evidence link, fallback and next decision together. Adopt, retain the control or name the missing evidence. Repeat affected checks after integration. Use [verification scope](../tools/shared.md#verification-scope) and [host admission](../tools/test-hosts.md) before execution. Separate software checks, pilot verdict, physical validation and target-device qualification.

### Choose a pass

Use the first five days to pick the highest-impact failure. Then take the next applicable pass. The ordering puts frequent pilot cues ahead of occasional close-ups and keeps engine research independent of routine fixes.

| Pass | Start when | Decision |
| --- | --- | --- |
| [01 Flight baseline and cost](#01-flight-baseline-and-cost) | Before any comparison | Can we reproduce the issue at the same speed, size and cost? |
| [02 Daylight and indirect light](#02-daylight-and-indirect-light) | The baseline is repeatable | Which existing light treatment keeps the bank readable? |
| [03 Ground, trees and visibility](#03-ground-trees-and-visibility) | Light is fixed | Can we improve runway scale without losing the aircraft? |
| [04 Geometry and field layout](#04-geometry-and-field-layout) | The visible cues are known | What can be simplified without popping or moving obstacles? |
| [05 Contact, occlusion and moving weather](#05-contact-occlusion-and-moving-weather) | The static reference is stable | Do wheels, wings and ground agree as shadows move? |
| [06 Aircraft materials and reflections](#06-aircraft-materials-and-reflections) | Lighting and surface references match | Which paint, mip or reflection change survives a roll? |
| [07 Lake and surface weather](#07-lake-and-surface-weather) | The dry control passes | Can a low pass reveal coherent depth and reflection without a hitch? |
| [08 Night, practical lights and staging](#08-night-practical-lights-and-staging) | Daylight and exposure are understood | Are lamps readable and correctly blocked in motion? |
| [09 Camera, controls and finishing](#09-camera-controls-and-finishing) | A fixed-camera comparison exists | Can the view improve without hiding or delaying input? |
| [10 Reconstruction and scaling](#10-reconstruction-and-scaling) | Native image and pacing are recorded | Which provider preserves cues at lower cost on this device? |
| [11 Vehicle motion, effects and impact](#11-vehicle-motion-effects-and-impact) | The source event can be reproduced | Do animation and effects match accepted events through reset? |
| [12 Sound and spatial cues](#12-sound-and-spatial-cues) | Source and listener paths are fixed | Can listeners judge approach and power reliably? |
| [13 People at the pits](#13-people-at-the-pits) | Approved poses need visible improvement | Does extra motion justify the cost at pilot distance? |
| [14 Advanced lighting research](#14-advanced-lighting-research) | A measured lighting gap survives cheaper paths | Does one alternative justify its recurring cost and maintenance? |

## 01 Flight baseline and cost

**VQ-01c/d · PT · DT** · [Automatic recovery](automatic-graphics.md), [frame diagnosis](../tools/graphics.md#frame-diagnosis) and [timing](../../app/render/frame_diagnostics.gd). Verify restart, recovery and effective settings before comparing machines. Repeat the winning combined scene here after every pass.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 335 | Frame Budget | Check | Freeze the Club circuit and the cap. Record cold launch, steady flight and the slowest landing frame separately. |
| 336 | GPU Profiling | Check | Time one suspect pass with it on and off. Confirm the same stall moves in a complete flight without instrumentation. |
| 332 | Silhouette Readability | Check | Score the [paired pilot zoom clips](../../tools/graphics/README.md#pilot-zoom-comparison) before revealing the settings. Log errors and longest loss at 100 m. Repeat live on reverse banks against trees, cloud and sky. |
| 301 | Responsive Controls | Check | Film transmitter movement and display together. Repeat after focus loss and reconnect with the same device and rates. |
| 245 | MSAA | Check | Use native 4× as the High reference. Compare 2× on struts and moving leaves at fixed pixels before reducing cost. |
| 339 | Shader Caching | Check | Compare private cold and warm caches through the first close pass. Separate driver compilation from scene construction. |
| 340 | PSO Precaching | Trial | Warm only the pipeline behind a confirmed first-use stall. Reject a slower Home start, longer exit or retained resources. |
| 342 | Overdraw Reduction | Trial | Mask smoke, grass and canopy passes separately. Trim transparent area in the largest offender and check edge coverage. |
| 337 | Draw Call Batching | Trial | Batch one repeated static prop by material and cell. Keep it only if traversal improves without widening visible draws. |
| 343 | Memory Streaming | Hold | If repeated field changes grow memory, trace retained owners first. Stream one large resource only after leaks are excluded. |
| 338 | Async Compute | Hold | Require a GPU trace with independent work and idle capacity before testing queue overlap and synchronization cost. |
| 341 | Variable Rate Shading | Hold | Only test coarse shading on distant terrain if fill limited. Exclude the model and HUD and check thin antennas. |
| 344 | Bindless Rendering | Hold | Require measured texture binding overhead after batching and a portable fallback before changing descriptor management. |
| 345 | Render Graph | Skip | Keep pass scheduling in the engine. Revisit only with a reproducible dependency or resource lifetime defect. |

## 02 Daylight and indirect light

**VQ-07 · VQ-RTL-S3 · FW · TOD** · [High profile](../../app/render/high_graphics_profile.gd), [atmosphere](../../app/render/atmosphere.gd) and [daylight column](../../app/render/weather/daylight_column.gd). High already offers Off, On and On + bounce. Establish a clear day first. Continue only while a specific light error remains.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 21 | Physical Sun & Sky | Check | Compare the sun disc, shadow direction and wing highlights through a turn. Require one coherent solar direction. |
| 22 | Directional Light | Check | Move the sun through low angles and overhead. Verify the directional light and ground shade respond once. |
| 165 | Physical Sky Atmosphere | Check | Compare the optional daylight column with stock at noon and low sun. Look for seams at the horizon and twilight cutoff. |
| 166 | Rayleigh Scattering | Check | Hold aerosol input fixed. Compare clear zenith and horizon colour against a matched reference before tuning the molecular term. |
| 167 | Mie Scattering | Check | Vary aerosol extinction alone. Reject a washed-out model, clipped halo or second sun near the disc. |
| 177 | Sky Dome | Check | Pan and roll through the horizon. Keep the visible sky and sampled lighting aligned across a camera cut. |
| 15 | Sky Light | Check | Compare upper and lower wing values in shade. Keep directional sky fill if it reveals the bank without flattening it. |
| 19 | Image-Based Lighting (IBL) | Check | Rotate painted film and metal under fixed sky lighting. Verify reflected features stay in world space. |
| 1 | Global Illumination (GI) | Check | Use a grey underside, turf and shelter as targets. Identify a missing bounce after direct sun and sky fill are correct. |
| 2 | Real-time GI | Trial | Compare moving indirect light through the shelter entrance with fixed exposure. Reject lag or brightness changes from camera rotation alone. |
| 11 | Screen-Space GI (SSGI) | Check | Isolate the existing High screen-space indirect lighting by comparing On with On + bounce. Pan the source offscreen and watch for a sudden loss. |
| 14 | Color Bleeding | Check | Put a neutral patch above grass and then gravel. Bound the reflected tint against the reference and preserve white markings. |
| 39 | Light Leaking Prevention | Check | Inspect both sides of a closed pit roof at noon. Fix openings, normals or receiver masks before increasing sample counts. |
| 16 | Skylight Occlusion | Trial | For a bright roof underside, attenuate only obscured sky directions. Check that open turf and practical lights stay unchanged. |
| 168 | Aerial Perspective | Check | Match extinction across ridge, trees, grass and lake at the same distance. Reject a visible boundary during climb. |
| 183 | Dust / Haze | Check | Separate distant haze from local tyre dust. Compare clear and dusty passes for stable horizon contrast. |
| 42 | Time-of-Day Lighting | Check | Step through noon, sunset and night. Pause, restore and resume without a jump in exposure or shadow direction. |
| 213 | HDR Rendering | Check | Inspect bright values before mapping and after display conversion. Keep detail in white film and distinguish HDR scene data from HDR display output. |
| 214 | Tone Mapping | Check | Lock exposure and compare highlight roll-off on the same white wing, dark tyre and red fin. Keep readable markings. |
| 215 | ACES | Check | Record the existing ACES option as a control with fixed white point. Count clipped markings at low sun. |
| 217 | AgX | Check | Repeat the ACES shots with AgX. Judge hue and shadow separation blind before proposing any default change. |
| 216 | Filmic Tone Curve | Hold | Test another curve only if both available choices fail the same highlight or hue target. |
| 220 | Auto-Exposure / Eye Adaptation | Check | Fly across the sun and back into shade. Time recovery and check that a paused sky edit preserves adaptation. |
| 239 | White Balance | Trial | Check neutral cards under matched light first. Apply one documented white balance only if a consistent capture bias remains. |
| 40 | Physically Based Light Units (Lux, Lumens, Candela) | Hold | Collect measured lamp output, distance and exposure before attempting a units migration. Verify one fixture at two distances. |
| 41 | Kelvin Color Temperature | Hold | Use measured lamp chromaticity for a white source before adding a temperature control. Preserve coloured navigation lights. |
| 221 | EV100 Exposure | Hold | Calibrate one reference exposure against known scene luminance before assigning photographic exposure labels. |
| 222 | Local Exposure | Skip | Avoid local brightening of the moving model. Reopen only if a controlled trial preserves edges and sky contrast without halos. |

## 03 Ground, trees and visibility

**L9b/e · L11a · LU · SC** · [Surface comparison](ground-surface-realism.md#build-the-first-comparison), [grass](grass-quality.md), [trees](tree-forest-quality.md), [scenery](../SCENERY-PLAN.md) and [wind sampling](../WIND-ATMOSPHERE-REFERENCE.md). Full already shares a dry pattern with the meadow. Hold strip geometry, plant quotas and contact data fixed. Repeat at wheel height, pilot height and altitude.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 333 | Scale Reference | Check | Use wheel diameter and the 100 × 12 m Club strip to verify texel scale, path width and plant height. |
| 212 | Landscape Layers | Check | Trace runway, verge and path masks over the built geometry. Confirm each landscape retains its own material boundaries. |
| 211 | Terrain Blending | Trial | Match soil exposure on the verge and walking tread. Check both directions for a visible seam without changing contact surfaces. |
| 124 | Tileable Textures | Trial | Compare one evenly lit turf tile at the same metres per repeat and texture budget against current Full. |
| 125 | Texture Bombing / Anti-Tiling | Check | Disable existing de-tiling alone and count repeated landmarks in a slow climb. Retain only visible reductions. |
| 126 | Stochastic Texturing | Hold | Try randomized tile blending only if #125 leaves repetition. Reject extra fetches that blur the grass or flicker in motion. |
| 121 | Detail Textures | Check | Fade fine grain by projected footprint and watch a grazing pan for sparkle or an abrupt loss of texture. |
| 106 | Layered Materials | Trial | Split turf, thatch and soil on one worn shoulder. Require a convincing close view and a quiet landing background. |
| 107 | Material Blending | Check | Compare the dry mask on ground alone, plants alone and both. Keep coupling if the worn edge reads better blind. |
| 108 | Vertex Color Blending | Trial | Paint a broad verge weight on existing vertices. Reject visible triangles or mismatches between detail tiers. |
| 109 | Height-Based Blending | Hold | If the verge looks painted on, compare a height-weighted edge at fixed coverage. Reject bright seams at lower mips. |
| 100 | Height Maps | Hold | Acquire measured relief for one gravel patch before adding a height channel. Check scale against a wheel. |
| 101 | Parallax Occlusion Mapping (POM) | Hold | Only test relief on a close static wall with grazing-angle evidence. Reject silhouette swimming or extra flight cost. |
| 102 | Displacement | Skip | Keep visual terrain on the accepted surface. Route a genuine shape change through terrain and contact regeneration. |
| 103 | Tessellation | Skip | Use authored mesh tiers for field geometry. Reconsider adaptive subdivision only for measured silhouette errors. |
| 104 | Micro-Displacement | Skip | Keep subpixel grain in filtered normals. A moving wheel must never appear buried by decorative geometry. |
| 105 | Triplanar Mapping | Trial | On one stretched bank, compare world projection against repaired UVs. Check seams and texture fetch cost. |
| 137 | Procedural Materials | Check | Regenerate the same seed twice and cross a patch boundary. Require stable placement and continuous physical scale. |
| 130 | Wear & Tear / Edge Wear | Check | Match touchdown scuffs to plausible wheel tracks. Verify the active strip remains legible from the return leg. |
| 131 | Weathering | Trial | Weather one exposed shelter panel from a reference. Preserve the material difference between sheltered and exposed faces. |
| 132 | Grime / Dirt Masks | Trial | Break up one truck wheel arch with a fixed dirt mask. Compare clean and dusty versions without obscuring the livery. |
| 133 | Curvature Maps | Hold | Bake curvature only if it saves repeated manual mask work. Suppress wear on hidden joints and UV seams. |
| 136 | Moss / Age Layers | Hold | Require site photographs of weathered stone before adding damp age layers. Keep maintained turf free of generic stains. |
| 127 | Decals | Trial | Use one worn course marking to compare a decal with the current surface mask. Require no shimmer on banks. |
| 128 | Deferred Decals | Hold | Try a renderer decal only if #127 needs dynamic placement and the fallback preserves the same course cues. |
| 129 | Mesh Decals | Trial | Fit one mesh marking to a curved bank if projection bleeds. Check depth fighting and draw cost at distance. |
| 207 | Procedural Scattering | Check | Rebuild seeded patches at each detail level. Verify repeatability and runway, road and approach exclusions. |
| 208 | Biome Rules | Trial | Vary cover by slope and moisture at one boundary. Check the result against site references before using another field. |
| 209 | Ground Cover | Check | Compare Full and Ultra on the pilot sightline. Remove coverage that hides wheels or mistakes bare soil for grass. |
| 210 | Rocks & Debris Scattering | Hold | Add stones only to an identified bare shoulder. Keep loose decoration outside the swept wheel path and runway. |
| 200 | Grass Instancing | Check | Compare grass cell counts, visible instances and frame cost through a low pass with the same population. |
| 197 | Foliage Wind Animation | Check | Check uniform wind input and sway axis over a full cycle. In spatial weather compare plants to aircraft wind and the windsock to pole wind. |
| 198 | Vertex Wind | Check | Inspect rooted vertices and wind-expanded bounds. Require fixed bases and no clipping at maximum bend. |
| 199 | Pivot Painter | Hold | Add per-branch pivots only if rigid crown motion is visible. Budget the extra attributes against the current wind shader. |
| 117 | Two-Sided Foliage Shading | Check | View the same leaves from above and below. Repair flipped normals or dark backs before adding another lighting term. |
| 116 | Translucency | Trial | Compare one thin covering sample against light. Require visible thickness cues without an opaque shadow turning luminous. |
| 203 | Foliage Translucency | Trial | Add a bounded transmitted term to one leaf type. Compare front and rear views with the sun masked. |
| 204 | Leaf Backlighting | Share | Use #203 for the backlit case. Check that leaf rims fade when the sun moves behind the canopy. |
| 205 | Alpha-to-Coverage | Trial | Compare cutout edges with coverage under MSAA. Check an independent no-MSAA fallback for disappearing grass. |
| 206 | Dithered LOD Transition | Trial | Cross one tree switch in both directions. Reject visible stipple, doubled canopy cost or a jump in shadow size. |
| 201 | Grass Interaction | Check | Compare existing Ultra wash with a stationary control. Verify a helicopter and single prop disturb only nearby turf and recover after reset. |

## 04 Geometry and field layout

**L · LU · SC · AS** · [Scene detail](../../app/render/scene_detail.gd), [landscapes](../LANDSCAPES.md) and [model packages](../aircraft/model-packages.md). Start from the same visible objects as pass 03. Change one representation or culling rule, then compare approach, chase and FPV. Keep collision and bindings intact.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 138 | Level of Detail (LOD) | Check | Cross each active detail threshold slowly and at flight speed. Log projected size, popping and retained hinge motion. |
| 153 | Silhouette Detail | Check | Compare silhouettes of fin, struts and landing gear across tiers. Preserve parts that identify attitude. |
| 149 | Mesh Simplification | Trial | Simplify one high-cost distant asset in its source pipeline. Compare outline, normals and material slots before rollout. |
| 150 | Bevel / Chamfer Edges | Trial | Bevel a visible cowling edge to real scale. Compare a raking highlight with the original at normal viewing distance. |
| 151 | Weighted Normals | Trial | Reweight normals on that same part without a bevel change. Reject shading dents or incorrect mirrored faces. |
| 152 | Smoothing Groups | Check | Audit hard edges on exported wing and hub seams. Compare final imported normals with the authoring mesh. |
| 144 | Instancing | Check | Count repeated field props and grass draws. Verify per-instance variation and stable visibility after cell splits. |
| 156 | Frustum Culling | Check | Sweep camera edges past bending crowns, spinning rotors and smoke. Extend bounds only where an object vanishes early. |
| 159 | Distance Culling | Check | Approach a distance threshold from both sides. Retain wires, landmarks and collision cues through their useful range. |
| 145 | Hierarchical Instanced Meshes | Trial | Split one dense instance group into spatial cells. Weigh extra draws against fewer submitted invisible plants. |
| 139 | HLOD (Hierarchical LOD) | Trial | Merge one distant pit cluster into a proxy. Require the same skyline and no duplicate geometry in the transition. |
| 148 | Billboards | Check | Orbit one distant vegetation card and cross its edge. Reject hard flips, transparent halos and incorrect shade. |
| 146 | Impostors | Trial | Replace one distant prop mesh with an atlas view only if the draw or triangle saving exceeds added overdraw. |
| 202 | Tree Impostors | Share | Apply #146 to one crown against the ridge. Check wind continuity and the trunk at the transition. |
| 147 | Octahedral Impostors | Hold | If flat cards fail in a steep bank, price a multi-angle atlas for one crown and compare memory with the mesh. |
| 157 | Occlusion Culling | Trial | Test the covered truck route first. Reject occluders that hide the vehicle or cost more than the work saved on open fields. |
| 158 | Hi-Z Occlusion | Hold | Require a large, repeatable hidden draw cost after #157. Test camera cuts for stale depth before considering GPU culling. |
| 142 | GPU-Driven Rendering | Hold | If CPU submission still dominates after #337 and #145, measure one GPU-managed field cell against the same visible set. |
| 143 | Indirect Draw | Hold | Try indirect submission only for #142 with stable instance counts, bounds checks and a working direct fallback. |
| 141 | Meshlets / Cluster Culling | Hold | Require dense geometry and a measured triangle bottleneck before a cluster prototype. Include preprocessing and memory costs. |
| 140 | Virtual Geometry (Nanite-style) | Skip | Keep conventional detail tiers until an identified asset exceeds their reach. A new geometry pipeline needs a separate maintenance case. |
| 160 | Streaming | Hold | Trigger on measured field load or residency pressure. Stage one distant visual cell and test cancellation on return Home. |
| 318 | World Partition / Streaming | Share | Use #160 for partitioning. Preserve the complete physical field and stable object identities during a visual unload. |
| 319 | Open World Streaming | Hold | Reopen for a continuous multi-site route only after #160 survives fast traversal, teleport and reset. |
| 161 | Virtual Texturing | Hold | Test texture paging only after mips and atlas budgets fail on a named site. Record missing pages on a rapid turn. |
| 162 | Runtime Virtual Texturing | Hold | Consider a generated terrain cache only if repeated layer evaluation dominates. Invalidate it on site and material changes. |
| 164 | Texture Streaming | Trial | On a residency spike, load one distant high mip later. Require sharp livery on first close view and release after departure. |
| 320 | Procedural Content Generation (PCG) | Check | Regenerate one landscape twice from identical inputs. Compare placement, exclusions and named obstacle inventory. |
| 321 | Data Layers | Trial | Separate visual dressing from obstacle records in one busy area. Turning dressing off must preserve collision identity. |
| 322 | Level Instances | Trial | Share one shelter scene across two placements. Verify unique transforms, lighting and cleanup after reload. |
| 323 | Landscape Sculpting | Hold | Require survey or calibrated reference before reshaping a slope. Regenerate visual and contact surfaces and compare heights. |
| 324 | Spline Tools | Trial | Preview width, curvature and grade along one existing track centreline. Flag discontinuities before mesh generation. |
| 325 | Road Generation | Trial | Derive one shoulder from the approved path. Check joins, bank angle and physical alignment in both driving directions. |
| 154 | Kitbashing | Trial | Recombine approved pit parts into a single new workbench. Check provenance, dimensions and repetition from the runway. |
| 155 | Modular Assets | Trial | Standardize a shelter bay at measured spacing. Reuse the bay only if joins, shadows and obstacle bounds line up. |
| 326 | Set Dressing | Check | Survey the approach and pit line before adding props. Remove any placement that competes with aircraft tracking. |
| 327 | Environmental Storytelling | Trial | Build one believable maintenance vignette with existing trolley and tools. Check scale and clear sightlines at pilot height. |
| 328 | Composition | Check | Compare Home framing with the first flyable view. Keep the selected model identifiable through the transition. |
| 329 | Leading Lines | Trial | Use existing mowing direction to guide the eye toward the threshold. Reject stripes mistaken for course boundaries. |
| 330 | Value Hierarchy | Check | Compare greyscale frames across trees and cloud. Lower background contrast first when the aircraft disappears. |
| 331 | Color Scripting | Trial | Review a noon, dusk and night sequence under the same palette. Preserve navigation colours and site identity. |
| 334 | Clutter / Props | Check | Remove one prop group in a busy pilot view. Restore it only if it aids scale or orientation at acceptable cost. |

## 05 Contact, occlusion and moving weather

**VQ-04b · FW-81 · M5-W-AUD-05** · Follow the [shadow sequence](shadows.md#delivery-order) for ShadowCore, including Mustang startup and missing family coverage. Use [shadow settings](../../app/render/shadow_settings.gd) and [weather transport](sky-clouds-weather.md#cloud-transport-and-restore). Keep Automatic as the control. Judge attachment through liftoff and flare before softness.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 49 | Contact Shadows | Check | Track the gap between each wheel and its shadow. Compare projected, native and experimental paths separately through touchdown. |
| 43 | Shadow Maps | Check | Verify caster membership, atlas allocation and one direct shadow owner per route. Count duplicate silhouettes. |
| 44 | Cascaded Shadow Maps (CSM) | Check | Fly through the active two- and four-split configurations at fixed camera settings. Locate the first strut dropout. |
| 45 | Cascade Blending | Check | Compare blended and unblended transitions at the failing split. Reject a brightness step or double edge. |
| 55 | Shadow Bias / Slope Bias | Trial | Sweep one bias term at a time on gear, wing and slope. Keep the smallest change that removes acne without detaching wheels. |
| 47 | PCF Soft Shadows | Check | Compare hard and filtered edges at fixed atlas size. Inspect moving thin casters as well as the broad wing. |
| 48 | PCSS (Percentage-Closer Soft Shadows) | Check | Compare the High solar soft path against #47 through climb. Require plausible widening and no noisy contact. |
| 50 | Screen-Space Shadows | Trial | Use the High contact experiment only when supported. Pan a caster offscreen and reject loss of the primary wheel cue. |
| 46 | Virtual Shadow Maps | Hold | Require a measured cascade coverage failure after #44–48 before budgeting virtual pages and eviction tests. |
| 51 | Distance Field Shadows | Hold | Reopen for a distant rigid caster that still fails. Check thin sections and memory before building distance fields. |
| 52 | Capsule Shadows | Skip | Reserve capsules for a visible articulated actor. Keep the actual wheel and strut outline on aircraft. |
| 56 | Ambient Occlusion (AO) | Check | Separate ambient darkening from direct shade under the fuselage. Reject a second dark contact patch. |
| 57 | SSAO | Check | Toggle High SSAO alone beneath the gear and shelter. Check radius, edge halos and disappearance offscreen. |
| 62 | Baked AO | Trial | Bake only static recesses on one hub. Verify the patch never carries a sun direction as the wheel turns. |
| 63 | Specular Occlusion | Trial | Attenuate impossible reflections inside one recessed hub. Keep exposed metal and sky highlights intact. |
| 64 | Micro-Shadowing | Hold | Test normal-scale visibility only on persistent overbright rough material. Check for double attenuation with #62. |
| 65 | Horizon-Based Occlusion | Hold | If #57 misses broad terrain shelter, compare a horizon mask with one open ridge and one covered valley. |
| 59 | GTAO | Hold | Compare a single alternative to #57 only on a demonstrated halo or quality failure. Match cost and camera path. |
| 58 | HBAO+ | Skip | Avoid another dedicated AO integration unless #57 and #59 fail on identified supported hardware. |
| 61 | Distance Field AO | Hold | Reuse distance data only if #51 justifies it independently. Check open grass for broad false darkening. |
| 180 | Weather System | Check | Apply, cancel and restore clear, broken and electrical presets. Verify identical physical weather and command results. |
| 182 | Wind System | Improve | Verify the repaired v5 Follow wind motion on a live circuit against Still and explicit aloft controls. Include pause, reversal and restore. |
| 54 | Cloud Shadows | Improve | Score the close and distant bank clips by zoom mode. Confirm the result on a live circuit and compare sustained cost before expanding coverage. |
| 176 | Cloud Shadows | Share | Reuse #54 for the sky view. Translate the camera and compare the same deck intersection before adding a second layer. |
| 169 | Height Fog | Trial | For a confirmed low mist gap, compare one bounded layer against existing haze. Keep runway and ridge depth ordered. |
| 170 | Exponential Height Fog | Hold | Compare an exponential falloff only if #169 needs it. Inspect transitions at ground level and from altitude. |
| 171 | Volumetric Fog | Hold | Require a visible depth failure after #169. Try one local volume and check cost, ghosting and a no-volume fallback. |
| 172 | Froxel Fog | Share | Evaluate grid density and temporal trails inside #171 only if that implementation uses a froxel grid. |
| 173 | God Rays / Light Shafts | Hold | Require a credible occluder and scattering reference. Test shafts through a moving gap without masking the model. |
| 174 | Crepuscular Rays | Share | Use #173 for cloud breaks with the same sun and shade coordinates. Reject rays through solid cover. |
| 175 | Volumetric Clouds | Hold | Require a fly-through need after existing storm qualification. Test one deck, entry, interior, exit and a cheaper distant fallback. |
| 181 | Rain / Snow Particles | Trial | After local precipitation is defined, trial rain over one shaft. Require dry exits and paused particles. Reserve snow for #135. |
| 184 | Heat Shimmer | Hold | Limit a distortion trial to visible hot exhaust. Reject any displacement of the horizon, overlays or control surfaces. |

## 06 Aircraft materials and reflections

**VQ-02 · VQ-07e · AS** · Use [stock finishes](vehicle-skin-quality.md), [vehicle paint](../../app/render/vehicle_paint.gd) and [the runway probe](../../app/render/field_reflection.gd). Compare Stik film and metal, then HX-700 glazing. Review markings before paying for another specular effect.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 94 | PBR (Physically Based Rendering) | Check | Compare film, rubber, metal and glass from Workshop to runway under fixed light. Correct the first inconsistent material. |
| 95 | Metallic / Roughness Workflow | Check | Audit metal masks on painted versus exposed parts. Keep rough plastic distinguishable from polished metal. |
| 96 | Albedo / Base Color | Check | Inspect source colour space and baked highlights on the fin. Change just the offending map and compare identical poses. |
| 163 | Mipmapping | Check | Follow a stripe through its mip chain at 20, 50 and 100 m. Preserve area and contrast without distant crawling. |
| 97 | Normal Maps | Check | Test a known raised seam under moving light. Correct tangent handedness or channel inversion at import. |
| 98 | Detail Normal Maps | Trial | Remove the fine weave normal as a control. Fade detail with footprint if it sparkles in motion. |
| 99 | Roughness Maps | Trial | Adjust one roughness region against photos while holding colour constant. Check the highlight width across a bank. |
| 77 | Specular Highlights | Check | Track one glint on the hub during a roll. Reject clipped flashes or highlights fixed in the paint. |
| 78 | Specular Anti-Aliasing | Trial | If #98 isolates sparkle, compare normal-aware roughness filtering. Preserve close gloss and reduce moving outliers. |
| 76 | Fresnel | Check | Sweep canopy and water from head-on to grazing. Look for increasing reflection without an opaque front view. |
| 75 | Glossy Reflections | Check | Compare a polished hub and satin film against the same sky. Preserve distinct reflection blur through mips. |
| 120 | GGX / Microfacet BRDF | Check | Use the lake shader’s existing microfacet response as a test case. Compare roughness extremes before changing any light model. |
| 119 | Multi-Scatter Energy Compensation | Hold | Require a measured energy loss on a rough sample. Compare a uniform-light reference and reject double compensation. |
| 110 | Clear Coat | Trial | On one documented coated part, compare the existing finish with a second lobe. Reject duplicate sun highlights. |
| 111 | Anisotropy | Hold | Require visible directional brushing on a real part. Rotate one sample and verify tangent continuity at seams. |
| 112 | Sheen | Hold | Reserve for close fabric under grazing light. Test a windsock hem only if roughness alone fails. |
| 113 | Thin-Film Iridescence | Skip | Require a documented iridescent finish and a visible gameplay angle before authoring spectral variations. |
| 114 | Subsurface Scattering (SSS) | Hold | Try one backlit translucent foam part only if the thin material test fails and a physical reference exists. |
| 115 | Screen-Space Subsurface Scattering | Skip | Avoid a full-screen diffusion pass for distant actors. Revisit for a qualified close-up with visible scattering. |
| 118 | Transmission | Trial | Compare one tinted canopy over a readable cockpit. Check sorting, double tint and night light visibility. |
| 122 | Texture Atlases | Check | Inspect bleed between atlas islands at the last useful mip. Adjust padding before increasing resolution. |
| 123 | Trim Sheets | Trial | Use one shared strip for repeating shelter edges. Check UV scale, seams and whether actual draw count falls. |
| 68 | Reflection Probes | Check | With daylight On, compare the opt-in strip probe against sky alone at Club and Green Paradise. Watch the boundary. |
| 69 | Reflection Captures | Check | Compare first visible, settled and refreshed captures after a sun edit. Exclude vehicle feedback and measure the refresh hitch. |
| 70 | Box-Projected / Parallax-Corrected Cubemaps | Trial | If hangar reflections slide, compare a tight box projection inside one bay. Require a clean transition back to the open sky. |
| 66 | Screen-Space Reflections (SSR) | Trial | Only after a documented probe miss, try one glossy receiver. Maintain a stable probe or sky fallback beyond the screen. |
| 67 | Hi-Z SSR | Hold | Profile #66 first. Test hierarchical traversal only for a dominant ray march and check thin edge misses. |
| 74 | Stochastic SSR | Hold | Require a rough-reflection failure in #66. Compare temporal noise against the filtered probe through a camera cut. |

## 07 Lake and surface weather

**L · VQ-07e · FW · LENS** · Use the [finite lake shader](../../app/render/lake/water.gdshader), [planar pass](../../app/render/lake/lake_planar_reflection.gd) and [lens contracts](lens-screen-effects.md). Match first and settled views across the bank. Keep the analytic water surface aligned with physical contact.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 194 | Water Reflections | Check | Compare reflection content at first view and after settling. Turn toward the opposite shore and watch the skyline. |
| 71 | Planar Reflections | Check | Keep planar optional. Fly one low pass with and without it, measuring clipping, roughness, extra draws and resource release. |
| 193 | Depth-Based Water Color | Check | Compare shallow shelf and deep water against known geometry. Check depth conversion at the bank on each renderer. |
| 189 | Refraction | Check | Sweep the bank at grazing angles. Clamp or reject distorted samples that drag foreground objects into the water. |
| 191 | Shoreline Waves | Check | Step through one full wave period at a fixed shore point. Verify the wet edge follows the accepted wave and shore fade. |
| 190 | Foam | Check | Inspect foam against the same shore distance. Remove any floating band or abrupt cutoff as the camera descends. |
| 196 | Ripples | Check | Compare rotor wash and calm water. Require ripples to decay after departure without moving the contact plane. |
| 186 | Gerstner Waves | Skip | The lake shares analytic vertical waves with physics. Reopen horizontal displacement only with a matching water model and contact tests. |
| 185 | FFT Ocean | Skip | Reserve a spectral ocean for a large-water site with measured sea state and a separate physical contract. |
| 192 | Flow Maps | Hold | Introduce one flow map only for a surveyed inlet or current. Verify direction and continuity without implying new forces. |
| 187 | Water Caustics | Hold | If a shallow bed is visible in normal play, try one bounded light pattern. Require no projection onto the bank. |
| 188 | Underwater Fog | Skip | Wait for an underwater camera use case. Test the surface crossing and recovery before adding submerged haze. |
| 134 | Wetness / Rain Puddles | Hold | First establish local rain coverage and drying time. Trial reduced roughness on one patch with an adjacent dry control. |
| 195 | Wet Surfaces | Share | Extend #134 to one exposed vehicle panel only after the surface trial. Keep sheltered areas dry and tyre grip unchanged. |
| 135 | Snow Accumulation | Hold | Require a winter field and accumulation inputs. Compare exposed and sheltered patches and review contact cues separately. |

## 08 Night, practical lights and staging

**FW-MOON · FW-RGB · AE · SUN** · Follow [Moon routes](moon.md), [night fixtures](night-flight-lighting.md) and [aircraft lighting](../AIRCRAFT-LIGHTING.md). Start with the current catalog and blocked receivers. Review orientation without glow before tuning spill. Keep Workshop lighting isolated.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 178 | Star Field / Night Sky | Check | Compare clear and overcast star visibility through dusk. Verify the star field restores at the same time and heading. |
| 179 | Moonlight | Check | Compare moonlit and moonless circuits. Trace phase, direction and restored state through each supported activity. |
| 27 | Emissive Lighting | Check | Review wingtip colours and blink phase at rest, in a roll and after pause. Recheck with bloom disabled. |
| 28 | Practical Lights | Improve | Compare an actual lamp with exposed and blocked panels. Correct leakage at the emitter or receiver and repeat on a second installation. |
| 23 | Point / Spot / Rect / Area Lights | Trial | Start with one bounded point or spot at a measured mount. Compare a rectangular source only if the footprint still fails. |
| 29 | Motivated Lighting | Check | Match each visible pool of light to a fixture, sun or sky. Switch the source off and check that its contribution disappears. |
| 223 | Bloom | Trial | Isolate glow on a night pass. Keep red and green signals separable and ensure nearby detail survives. |
| 26 | Light Functions / Gobos / Cookies | Hold | If a landing lamp needs an asymmetric beam, trial one measured mask. Verify off-axis cutoff and supported fallback. |
| 25 | IES Light Profiles | Hold | Obtain a fixture-specific profile with rights and units. Compare beam samples with #26 before adding an importer. |
| 24 | LTC Area Lights | Hold | Require a visible rectangular highlight mismatch at Workshop scale. Compare a fitted area solution to a simple reflector. |
| 30 | Three-Point Lighting | Trial | In Workshop only, balance key, fill and rim around one neutral model. Check front, rear and underside views. |
| 31 | Rim Light | Hold | If a dark fin merges with the preview background, test a weak edge light. Ensure no glow follows the vehicle outside. |
| 32 | Bounce Card / Fill Light | Check | Rotate the Workshop model against its neutral reflectors. Keep film shape readable without washing out the metal. |
| 20 | HDRI Environment Lighting | Trial | Use a licensed calibrated panorama as a studio comparison. Match exposure and avoid a second solar highlight. |
| 34 | Clustered Forward / Deferred Lighting | Check | Profile the actual Forward+ light list under the busiest admitted scene. Keep renderer choice and a deferred rewrite separate. |
| 35 | Tiled Lighting | Skip | Leave light binning with the engine unless a trace identifies a tile bottleneck after fixture limits. |
| 36 | Many-Light Sampling | Hold | Count overlapping active lamps and compare bounded selection first. Require unresolved popping before sampling more sources. |
| 37 | ReSTIR | Hold | If #36 fails, test one reservoir reuse experiment. Count ghost lights after flashing, camera cuts and reset. |
| 38 | MegaLights-style Stochastic Lighting | Skip | Reconsider stochastic many-light rendering only when a documented night scene exceeds bounded lights and #36 cannot meet cost. |

## 09 Camera, controls and finishing

**CAM · CAM-FPV · F4/F6 · UI · LENS** · Use [camera acceptance](camera-views.md#7-budgets-and-acceptance), [chase view](../../app/render/camera/chase_view.gd), [controls](controller-support.md) and [sun](sun.md). The pilot needs a reliable view through rapid reversals. Confine stylization to a justified camera or optional capture.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 294 | Camera Lag / Smoothing | Check | Repeat one turn at 30, 60 and 144 fps. Compare chase settling, clipping and lag against the same underlying trajectory. |
| 295 | Camera Look-Ahead | Check | Test the existing capped lead at launch, stall and touchdown. Keep the model in frame after a sudden reversal. |
| 237 | Focal Length / Sensor Size | Check | Match projected span at a known range and aspect. Preserve the intended FOV on resize and camera switches. |
| 238 | Camera Shake | Check | Exercise quad impact shake and the stable pilot control. Verify reset, comfort options and no residual camera offset. |
| 293 | Screen Shake | Share | Use #238 for the same impact. Avoid a second screen transform and leave HUD text readable. |
| 302 | Easing Curves | Check | Inspect menu motion with reduced motion enabled and disabled. Confirm no transition delays first usable input. |
| 300 | Haptics / Rumble | Trial | After device qualification, map one accepted touchdown to optional rumble. Stop on pause, disconnect and exit. Test an unsupported device. |
| 297 | Input Buffering | Skip | Avoid queuing old stick commands across focus changes. Check dropped UI taps independently of live control sampling. |
| 292 | Hit Stop | Skip | Preserve uninterrupted flight time. An incident replay can present a freeze only on an isolated playback clock. |
| 296 | Coyote Time | Skip | A grace jump has no flight control equivalent. Preserve actual liftoff and ground-contact timing. |
| 298 | Animation Canceling | Skip | Keep controls responsive during visual transitions. Require a cancellable character action before adding animation rules. |
| 299 | Juice | Trial | Test one subtle UI confirmation for a saved setup. Keep it only if users identify success faster without delaying flight. |
| 303 | Squash & Stretch | Skip | Preserve airframe scale. Use #272 for deformation supported by real suspension or structural evidence. |
| 304 | Anticipation | Trial | Preview an imminent camera change in the UI only if pilots lose orientation. Never move an aircraft ahead of accepted state. |
| 305 | Follow-Through | Check | Verify antenna, cloth or camera settling stops naturally after motion. Clear any residual offset on a hard reset. |
| 218 | Color Grading | Trial | Match one approved reference with exposure fixed. Verify white film, grass and navigation colours in daylight and dusk. |
| 219 | LUTs | Hold | Bake a lookup only for a repeatable accepted grade. Compare neutral ramps for banding and provide an identity bypass. |
| 224 | Lens Flare | Check | Compare sun crossings with glare enabled and disabled. Time the longest lost sighting and check occlusion by solid scenery. |
| 225 | Anamorphic Flare | Skip | Reserve streaks for a requested cinematic lens. Keep them out of the normal pilot view. |
| 235 | Physical Camera (Aperture, Shutter, ISO) | Hold | For a matched real camera, calibrate lens and sensor first. Vary aperture, shutter and ISO separately against reference shots. |
| 236 | Cine Camera | Trial | For a capture request, record a reproducible path and lens changes. Ensure entering and leaving it restores the live camera. |
| 226 | Depth of Field (DoF) | Hold | Trial shallow focus in Workshop only if subject separation fails. Keep wing tips and editing targets sharp. |
| 227 | Bokeh | Share | Judge highlight shapes during #226 only after focus and depth boundaries pass. |
| 228 | Motion Blur | Skip | Avoid full-frame blur during piloting. Compare the existing RPM-driven propeller effect against blade visibility instead. |
| 229 | Per-Object Motion Blur | Hold | For captures, test one fast wheel with valid #250 vectors. Reject bleeding onto stationary gear and HUD. |
| 230 | Chromatic Aberration | Skip | Require measured lens fringing in a named FPV camera before introducing colour separation. |
| 231 | Vignette | Hold | Restrict edge falloff to a calibrated FPV view. Check peripheral instruments and aircraft visibility. |
| 232 | Film Grain | Skip | Keep grain out of moving visibility tests. Reopen for a specific capture reference only. |
| 233 | Lens Distortion | Trial | Fit one measured FPV distortion model to a grid. Verify straight-line residuals, FOV, crop and overlay alignment. |

## 10 Reconstruction and scaling

**VQ-07d · DT-MAC · DT** · Use [reconstruction](../../app/render/reconstruction.gd), [history tests](../../app/tests/test_reconstruction_history.gd), [dynamic resolution](dynamic-resolution.md), [FSR](amd-fsr-completion.md) and [MetalFX](apple-metalfx.md). Repeat pass 01 on native pixels first. Provider settings alone cannot establish execution.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 246 | FXAA | Trial | If MSAA is too costly on an eligible renderer, compare one spatial filter at fixed scale. Check fin markings and text. |
| 247 | SMAA | Hold | Only compare a second spatial filter if #246 leaves measurable stair steps or blur at the affordable tier. |
| 250 | Motion Vectors | Check | Inspect relative motion on propeller, wing, trees and stationary background. Verify zero stale velocity after a cut. |
| 249 | Jitter | Check | Inspect subpixel sample positions through a pause and resize. Confirm stable framing and unjittered overlays. |
| 248 | Temporal Reprojection | Check | Force disocclusion and a hard camera switch. Verify history invalidation before the first new frame. |
| 240 | TAA (Temporal Anti-Aliasing) | Trial | Compare temporal smoothing against native MSAA in a reverse bank. Reject trailing wingtips and missing stripes. |
| 241 | TSR (Temporal Super Resolution) | Share | Use #248 and one active temporal upscaler below for this goal. Require actual input/output dimensions and reset evidence. |
| 243 | FSR | Check | Exercise FSR2 and any eligible FSR3 build independently. Capture provider execution, failure fallback and clarity on wires. |
| 242 | DLSS | Check | Use the supported NVIDIA package on matching hardware. Verify active provider, recovery and latency separately from image quality. |
| 244 | XeSS | Hold | Require a target device gap after existing providers. Prototype one supported configuration with a native fallback and maintenance estimate. |
| 234 | Sharpening | Trial | At fixed reconstruction scale, vary sharpening alone. Stop before edge halos or false double markings appear. |
| 251 | Dynamic Resolution | Improve | Reproduce early stalls at fixed scale and across 100% before tuning. Test a single scale change, recovery and no repeated oscillation. |
| 252 | Frame Generation | Check | Keep the MetalFX developer trial separate. Count real and generated presents, measure physical latency and check failure recovery. |

## 11 Vehicle motion, effects and impact

**AS · SM · CR · GP · SF** · Start with [Stik linkages](../../app/aircraft/ugly_stik_controls.gd), [gear flex](../../app/aircraft/ugly_stik_gear_flex.gd), [smoke](../SMOKE-PLAN.md) and [crash presentation](crash-realism.md). Follow the [simulation boundary](../STACK.md#boundaries-and-data-flow) for every physical change.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 286 | Rigid Body Physics | Check | Replay a baseline contact case on its recorded backend. Require identical committed body state and event order across visual settings. |
| 287 | Vehicle Physics | Check | Compare the Stik and another affected installation at the shared owner. Route handling differences to separate numerical and field validation. |
| 264 | Procedural Animation | Check | Sweep hinge travel through neutral and limits. Verify linkage endpoints and propeller speed follow accepted poses. |
| 272 | Blend Shapes / Morph Targets | Check | Compare loaded and unloaded Stik gear with axle positions, then HX-700 flex. Check reset and permanent offsets. |
| 275 | Secondary Motion | Check | Inspect windsock and flag settling after wind reversal. Compare timing across render rates and pause. |
| 267 | Physical Animation | Trial | Drive one visible suspension linkage from accepted travel. Reject lag, penetration or any return path to physics. |
| 268 | Cloth Simulation | Hold | Compare flag or shirt motion against references first. Try bounded cloth only for a visible failure of prescribed motion. |
| 288 | Soft Body | Hold | Require deformation evidence that morphs cannot reproduce. Test one part offline before considering runtime dynamics. |
| 277 | Particle Systems | Check | Audit emitter attachment, lifetime and cleanup from engine start through reset. Require zero leftover emitters when disabled. |
| 278 | GPU Particles | Check | Measure GPU smoke overdraw separately from CPU uploads. Repeat with overlapping trails and the effect disabled. |
| 283 | Smoke / Fire Simulation | Check | Compare smoke onset, drift and decay against the installed outlet and wind. Reserve fire for an admitted incident source. |
| 280 | Flipbook Textures | Trial | If repeated smoke sprites are visible, test one small licensed or generated atlas. Check loop seams and memory. |
| 281 | Soft Particles | Trial | Fade one plume near terrain using depth. Reject halos around wings, shoreline discontinuities or lost density. |
| 279 | Niagara-style VFX | Skip | Keep effects with smoke, weather and crash owners. Reconsider a shared graph only for repeated authoring failures. |
| 282 | Fluid Simulation | Hold | Use offline flow as a comparison if wash or smoke visibly fails. Any force change requires separate calibrated physics. |
| 290 | Impact Effects | Check | Compare a hard landing with a crash. Trigger sound and visuals once per accepted event and verify reset silence. |
| 284 | Destruction | Check | Audit breakaway parts against admitted damage. An intact landing must preserve geometry and controls. |
| 285 | Fracture | Hold | Pre-author a single break seam only for a supported failure. Check material continuity and detached transforms. |
| 289 | Debris | Check | Cap visible fragments, test expiry and clear them on reset. Keep decorative pieces outside collision accounting. |
| 291 | Screen-Space Effects | Check | Activate lens rain, grime and cracks separately. Verify dry bypass, readable instruments and no carryover between activities. |

## 12 Sound and spatial cues

**AUD · G3b** · Use [flight audio](../AUDIO-PLAN.md), [mix qualification](audio-realism.md), [propagation](../../app/audio/soundscape_model.gd) and [field ambience](field-ambience.md). Record with a real output driver. Repeat one near pass and a distant return at matched listening level.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 306 | Spatial Audio | Check | Fly left to right and switch listener views. Check source position, distance and continuity against a fixed pilot recording. |
| 316 | Doppler Effect | Check | Compare approaching, passing and receding tones at fixed RPM. Verify delay and pitch once with a stationary control. |
| 312 | Procedural Audio | Check | Compare the procedural glow voice with a matched engine across throttle and coast. Record underruns and label surrogate sources. |
| 314 | Dynamic Mixing | Check | Mix engine, landing, storm and companions. Check limiter recovery, clipping and intelligible engine cues at each volume. |
| 317 | Ambient Soundscapes | Check | Compare field wind, birds, rain and shoreline at fixed listener points on airplane and helicopter routes. Check scene exit. |
| 308 | Occlusion / Obstruction | Check | Measure existing canopy screening with a blocked and open ray. Trial one additional obstruction only for an audible gap. |
| 307 | HRTF | Hold | If headphone listeners confuse front and rear, compare one optional binaural path blind. Avoid double spatialization. |
| 309 | Reverb Zones | Trial | If entering a shelter sounds implausible, fade one short reflection zone across its boundary. Check rapid re-entry. |
| 310 | Convolution Reverb | Hold | Require an identified space and licensed impulse response. Beat #309 in blind listening within the audio thread budget. |
| 311 | Ambisonics | Hold | Require a spatial field recording and a supported decoder. Verify head rotation and a stereo fallback. |
| 313 | Adaptive Music | Skip | Keep pilot engine cues clear. Reopen adaptive music for a defined menu or spectator experience with independent mute. |
| 315 | Footstep Surface Detection | Hold | Trigger footsteps from actual walking contacts only after a walker exists. Keep implied field ambience independent. |

## 13 People at the pits

**SC-HUM · SC** · Follow [population and licensing](../SCENERY-PLAN.md). Keep existing gaze, wind response and static Low as controls. Require SC-HUM-09 review and cleared assets before expanding character motion. The camera must see the difference at normal size.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 261 | State Machines | Check | Exercise companion arrival, departure and crash glance. Verify the correct fallback target with no stale gaze. |
| 265 | Additive Animation | Trial | After approval, blend a small gaze offset over the base pose. Keep hands fixed on the transmitter. |
| 276 | Retargeting | Hold | At SC-HUM-10, retarget one cleared clip. Compare shoulder alignment and planted hands to the authored pose. |
| 253 | Skeletal Animation | Hold | After clip and baked-animation comparisons, evaluate the SC-HUM-12 skeleton at 1, 8 and 20 actors. Test pause and cost. |
| 254 | Control Rig | Hold | Build an offline rig only for repeated posing work. Export one verified grip without adding a runtime dependency. |
| 255 | IK (Inverse Kinematics) | Hold | Use a two-bone arm adjustment only for a demonstrated grip mismatch. Check both hand contacts through the clip. |
| 256 | Full-Body IK | Skip | Reopen only for a full-body task where local arm correction cannot preserve balance. |
| 257 | Foot IK / Foot Placement | Hold | Require walking on uneven terrain. Compare planted foot height and sliding on a slope against a flat control. |
| 259 | Animation Blending | Hold | With two approved clips, compare transition seams at hands and feet. Freeze and resume halfway through. |
| 260 | Blend Spaces | Hold | Require enough authored poses to interpolate a meaningful parameter. Compare gaze extremes with the simple #265 offset. |
| 262 | Root Motion | Skip | Keep spectators at their registered placements until approved locomotion owns world movement and collision updates. |
| 263 | Motion Warping | Hold | Require an admitted moving interaction and a missed target. Limit correction to a clip window and check foot sliding. |
| 258 | Motion Matching | Skip | There is no proposed locomotion library large enough to justify pose search. Reopen after measured clip-selection failures. |
| 266 | Ragdoll | Skip | Keep incident reactions within the approved scenery scope. A dynamic human fall has no current training objective. |
| 269 | Hair / Groom | Hold | Trial a low-cost hair silhouette only for a visible close character. Check hats and transparency at normal distance. |
| 270 | Strand Hair | Skip | Require a close character view where #269 demonstrably fails before allocating strand simulation. |
| 271 | Facial Animation | Hold | Require a close speaking character. Verify one expression is visible before creating an animation library. |
| 273 | Eye Shading | Hold | For a confirmed close portrait, test one eye highlight and gaze direction against the existing mesh at final scale. |
| 274 | Skin Shading | Hold | For that same view, compare neutral skin colour and roughness first. Require a visible gain before #114. |

## 14 Advanced lighting research

**VQ-RT · VQ-RTL · GDU** · These are competing research options. Follow the [RT execution order](ray-tracing-execution.md#start-here), [admission](../../app/render/ray_tracing/flight_session.gd) and [realism limits](ray-traced-realism.md). Official defaults to Off with an experimental vehicle shadow available. Full scene queries require their own engine path. Verify current code against earlier investigation notes.

| List | Feature | Action | Next step or condition to revisit |
| ---: | --- | --- | --- |
| 79 | Hardware Ray Tracing | Check | Force a failed player marker write and an unsupported device. Confirm effective Off and retained preferences, then demonstrate successful activation and teardown. |
| 80 | Ray Queries / Inline Ray Tracing | Check | On an admitted build, trace a known hit and miss. Verify the active scene source and raster recovery when queries are unavailable. |
| 81 | BVH (Bounding Volume Hierarchy) | Check | Compare a known rigid caster set with independent visibility rays. Repeat after removing the vehicle to catch stale acceleration data. |
| 82 | TLAS / BLAS | Check | Separate per-mesh builds from instance updates. Move a hinge, swap a model and measure build cost, memory and release. |
| 53 | Ray-Traced Shadows | Check | Compare a single traced owner with matched raster shadow through flare. Verify struts, moving contact and clean fallback on failure. |
| 85 | RT Shadows | Share | Use #53 for the second shadow entry. Record the executing engine and caster coverage once. |
| 60 | Ray-Traced AO (RTAO) | Check | Isolate the research ambient occlusion term against #57 at the same camera. Reject doubled darkness or moving noise. |
| 72 | Ray-Traced Reflections | Check | Compare one field reflection on moving metal with #68. Check offscreen content, self-hit errors and update cost. |
| 84 | RT Reflections | Share | Use #72 for the second reflection entry. Keep the separate lake comparison behind #194. |
| 83 | RT Global Illumination (RTGI) | Trial | Compare research diffuse bounce against unchanged Full and #11. Require a visible gain on a real wing through motion. |
| 88 | Path Tracing | Trial | Render a matched offline reference for one parked model. Record lights, materials, exposure and convergence before judging residual error. |
| 92 | Importance Sampling | Trial | At a fixed ray count, compare one sampling distribution with the control. Measure bias and noise against #88. |
| 93 | Blue Noise Sampling | Trial | Compare a fixed noise pattern against existing sampling through a roll. Check crawling, repeatability and stable pause. |
| 89 | Denoising | Check | Compare raw and spatially filtered indirect light. Preserve thin gear, shadow timing and texture boundaries. |
| 90 | SVGF / Temporal Denoiser | Hold | Consider temporal filtering for indirect light only after #248 passes. Reject stale history on disocclusion. Keep direct shadows history-free. |
| 91 | NRD-style Denoising | Hold | Require a persistent noise problem after #89 and a supported integration. Verify memory, normals, motion inputs and removal cost. |
| 73 | Hybrid Reflections (SSR + RT Fallback) | Hold | Only combine #66 with #72 after both stand alone. Force a screen miss and check continuity and worst-case cost. |
| 86 | RT Translucency | Hold | Require a reproducible canopy ordering error after #118. Test one thin pane, silhouettes and a working raster fallback. |
| 87 | RT Caustics | Skip | Revisit only if the shallow-water comparison in #187 shows a material visual gap despite cheaper treatment. |
| 3 | Baked GI | Hold | Restrict a bake trial to fixed lighting and static geometry in a separate fixture. Reject stale outdoor lighting when time changes. |
| 4 | Lightmaps | Hold | For #3, unwrap a single static bay with padded UVs. Check seams, import size and unload before expanding. |
| 5 | Light Probes | Hold | If a moving vehicle looks disconnected in #3, sample at bench and door height. Watch for boundary jumps. |
| 6 | Irradiance Volumes | Hold | Require a demonstrated interpolation gap in #5. Bound one test volume and compare memory against extra probes. |
| 17 | Bent Normals | Hold | If baked recesses face the wrong sky, compare a directional occlusion bake to #62. Verify tangent orientation. |
| 18 | Spherical Harmonics (SH) Lighting | Hold | If directional probe storage dominates, compare low-order coefficients with reference diffuse samples under rotation. |
| 33 | Light Portals | Skip | Require an enclosed interior and an identified opening-related lighting failure before investigating portals. |
| 7 | DDGI (Dynamic Diffuse Global Illumination) | Hold | Try one dynamic probe grid only for unresolved offscreen bounce in #83. Measure leaks, update lag and memory as the model crosses it. |
| 8 | Radiance Cache | Hold | Cache only after repeated queries dominate #7. Invalidate on lighting edits, vehicle removal and reset. |
| 9 | Surfel GI | Hold | Consider a surface-sample alternative only if #7 fails at thin walls. Compare coverage and churn in the same bay. |
| 10 | Voxel GI (VXGI) | Hold | For a sealed static test bay only, compare a bounded voxel solution against probes. Measure light leaks and memory at two resolutions. |
| 13 | Multi-Bounce Indirect Light | Hold | Require a remaining error against #88 after one bounce. Keep a second bounce only if visible at pilot scale. |
| 12 | Lumen-style Hybrid GI | Skip | Avoid a second full lighting architecture. Reopen only if existing paths fail the same moving scene and a maintained engine integration is viable. |
