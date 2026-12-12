# Soil, gravel and surface relief

[Study and test results](field-study.md) · [Ground plan](../../plans/ground-surface-realism.md) · 12 December 2026

**Start at a real Club join.** Use the existing worn tread where it reaches gravel. The compacted centre should give way to broken edges, displaced grit and a few visible stems. Use a wheel of known diameter to judge the size of the aggregate. Reserve pavement examples for a surfaced site. Keep the Club runway grass.

Try the existing dirt maps at their retained 2 m footprint first. S01 is a challenger if the retained source fails a named scale or repetition test. S02–S04 affect the appearance of existing surfaces. S05 and S06 address residual repetition or lost contrast. S07–S08 need a visible lighting defect. S09–S12 separate old dirt, present moisture and temporary disturbance.

These are offline or opt-in material experiments. Godot owns the current field renderer. A native C++ tool fits repeatable preprocessing if the existing bakers cannot do it cheaply. Follow the [test plan](../../plans/ground-surface-realism.md#acceptance) for all hardware or adoption claims.

## S01 · Calibrate dirt against the actual model

[Ground 048 · ambientCG](https://ambientcg.com/view?id=Ground048) is a CC0 soil material captured with surface photogrammetry. The stated footprint is approximately 1.4 × 1.4 m. That establishes horizontal scale. The listing gives no calibration for vertical relief.

**Trial.** Map one repeat to 1.4 m and park an aircraft with a known wheel diameter beside it. Compare 1K and 2K versions at the nearest supported camera pose. A 2,048-pixel map gives about 0.68 mm per texel before filtering. Decode color as sRGB and sample the normal, height and roughness data as linear values. Verify the normal map’s green-channel convention under a moving light.

**Decision.** Keep the smaller version if stones and contact detail look the same during taxi. Doubling each dimension quadruples the texel count at a given format. Never derive collision heights from an uncalibrated grayscale range.

## S02 · Break up the verge without disturbing the runway

[FastNoise Lite · Auburn](https://github.com/Auburn/FastNoiseLite) provides C++ implementations of 2D noise, domain warping and fractal sampling. These are useful ingredients for shaping irregular ground. They do not predict erosion or the strength of soil.

**Trial.** In an offline C++ bake, sample continuous field coordinates with a fixed seed. Test shallow undulations with wavelengths of 0.25–1 m outside the prepared strip. Compare a normal-only residual against the existing analytic relief. Taper it to zero at the prepared edge. Generate a separate, finer mask for scattered grit. Stop if these cues imply a new contact height. Only the ground physics track can propose and qualify a change to the surface.

**Decision.** Compare adjacent tile borders and roll the smallest wheel across them. Reject seams, visible wheel penetration or apparent bumps without matching wheel motion. Keep features too small for the collision grid in the shading layer.

## S03 · Give the road shoulder a cross section

[Landscape Splines · Epic Games](https://dev.epicgames.com/documentation/unreal-engine/landscape-splines-in-unreal-engine) documents a road authoring method that changes terrain height and painted material weights along a curve. Left and right falloff can differ.

**Trial.** Bake signed lateral distance to a centerline and distance along it. Locate the existing crown, gravel edge and any surveyed drainage hollow in that frame. Vary shoulder width along the curve, then let dirt intrude locally onto the pavement. Preserve a smooth height transition even where the material boundary breaks up.

**Decision.** Drive diagonally over the seam and inspect the turnout from above. Reject a continuous pale outline, a step at the blend boundary or overlapping shoulder bands at the junction. Bake the final masks so the fragment shader avoids a nearest-spline search.

## S04 · Put wear where the wheels actually go

[IBL Road & Curb Shaders · Studio 397](https://docs.studio-397.com/pages/viewpage.action?pageId=37945407) describes rFactor 2’s separate controls for road detail, dust, traffic grooves, wear and puddles. It also documents how the groove affects multiple material properties.

**Trial.** Use recorded truck wheel paths. For an offline aircraft study, use measured gear spacing and an authored taxi line, clearly labeled as a mock-up. Build independent masks for compacted soil, displaced dust, pavement scuffs and low spots. Use turning and braking zones to concentrate scuffs. Leave the aircraft’s centerline clear except where nose or tail wheels travel.

**Decision.** Compare the masks against a top-down contact trace. Reject equally dark parallel stripes through every turn or any mark that crosses a gap in wheel contact. A 1,024² RGBA8 mask costs 4 MiB before mipmaps and compression. Allocate it only where these distinctions survive the pilot view.

## S05 · Remove the repeating grid from loose soil

[Practical Real-Time Hex-Tiling · Morten S. Mikkelsen](https://jcgt.org/published/0011/03/05/) blends randomized samples from the original texture. The [author’s shader](https://github.com/mmikk/hextile-demo/blob/main/hextile-demo/hextiling.h) shows three coordinate transforms and three gradient-aware samples for a color texture.

**Trial.** Apply the technique to an undirected gravel patch. Reuse the same offsets and rotations across related maps, transform texture derivatives for mip selection and rotate sampled slopes back into a common frame. Keep wheel marks, painted lines and runoff in fixed field coordinates.

**Decision.** Compare a low pass along the strip and a slow overhead orbit. Reject hexagonal seams, stones whose highlights drift away from their color, or an obvious pattern change at the distance cutoff. Three calls per treated texture can become nine across three maps, before hardware filtering.

## S06 · Preserve color contrast when blending dirt

[Procedural Stochastic Textures by Tiling and Blending · Thomas Deliot and Eric Heitz](https://eheitzresearch.wordpress.com/738-2/) describes a histogram transform using three one-dimensional mappings and prefiltered lookup tables to reduce color changes at coarser mip levels. The authors link an OpenGL demo.

**Trial.** If S05 washes out dark and light grains, compare its color output against the transformed approach on the same soil patch. Keep the randomized coordinates fixed. Capture a gradual climb with exposure locked and compare mean color and luminance spread at corresponding mip levels.

**Decision.** Adopt the extra preprocessing and lookup textures only if they recover visible contrast without a hue shift during the climb. Exclude recognizable objects and directional patterns from the source patch.

## S07 · Keep bumps consistent across road edges and decals

[Surface Gradient–Based Bump Mapping Framework · Morten S. Mikkelsen](https://jcgt.org/published/0009/03/04/) explains how to combine detail from different texture coordinates, projected decals and triplanar mappings through surface gradients.

**Trial.** Place a shallow tire impression across the transition from a flat shoulder to a sloping bank in a material test scene. Convert the base material and impression to gradients in a common surface frame. Blend by coverage and reconstruct the final shading normal once. Compare with the existing normal blend as the sun sweeps across the bank.

**Decision.** Reject any variant that flips the impression into a ridge or produces a bright seam. Limit triplanar projection to steep faces where ordinary mapping stretches visibly. Every added projection increases texture work.

## S08 · Control sparkling gravel during a low pass

[LEAN Mapping · Marc Olano and Dan Baker](https://userpages.cs.umbc.edu/olano/papers/lean/) stores filterable statistics of bump slopes so unresolved detail can widen a specular highlight. Its published shading model uses modified Ward. Direct use with a different reflection model needs validation.

**Trial.** Demonstrate a specular lobe on the receiver first. The [countryside shader](../../../app/render/landscape_upgrade/countryside_surface.gdshader) sets specular to zero and uses diffuse lighting. Use [lit RC dirt](../../../app/render/ground.gdshader) or a separate calibrated swatch. Treat LEAN as a reference. First test a cheaper approximation that increases roughness in coarse mips according to lost normal variation. Compare both with conventional normalized mips along a shallow approach toward a low sun. Use a supersampled reference crop and inspect consecutive frames.

**Decision.** Prefer the approximation if it suppresses isolated flashing pixels while preserving the width and brightness of the highlight. Reject extra moment textures unless they visibly improve directional grooves or wet gravel at the target resolution.

## S09 · Leave evidence of runoff after the ground dries

[Flow and Changes in Appearance · Julie Dorsey, Hans Pedersen and Pat Hanrahan](https://graphics.stanford.edu/papers/flow/) models water movement, absorption and deposits to produce washes and stains. Its demonstrations concern a façade and a statue. The terrain application below is an adaptation.

**Trial.** Route a small number of offline flow paths down the baked shoulder from a turnout. Remove loose dust along the steeper sections and accumulate a thin fan of silt where the slope flattens. Save the result as a persistent stain mask independent of current rain.

**Decision.** Inspect the dry version with the flow paths overlaid. Reject marks climbing the bank, trails that restart at tile edges or deposits that disappear as soon as the weather clears.

## S10 · Separate damp earth from a reflective water film

[Rendering of Wet Materials · Henrik Wann Jensen, Justin Legakis and Julie Dorsey](https://graphics.stanford.edu/~henrik/papers/egwr99/) distinguishes water within a material from water on its surface. Its examples show that apparent brightness depends on the substrate, lighting and view direction.

**Trial.** Use a separate test swatch for dry soil, damp soil, wet asphalt and a flooded rut under the same sky. Tune the soil’s diffuse response separately from the smooth reflection on standing water. Keep exposed clods rough. Check all four samples from overhead and near grazing incidence.

**Decision.** Reject a single global darkening factor if it turns every surface into the same glossy material. Use the paper as an appearance reference. The proposed real-time approximation does not reproduce its subsurface transport model.

## S11 · Fill hollows and let them dry at different rates

[Water drop 2b – Dynamic rain and its effects · Sébastien Lagarde](https://seblagarde.wordpress.com/2013/01/03/water-drop-2b-dynamic-rain-and-its-effects/) combines an authored puddle mask with fine height data, separate flood controls and a general wetness state. The article explains the limitations of assuming a common puddle depth.

**Trial.** Compare a dry crown, a shallow wheel groove and a closed depression. Bake each basin’s spill elevation from the terrain where practical. Fill only below that elevation, keep the water surface level and retain roughness near the receding mud line. Animate rain onset and drying with the same fixed camera.

**Decision.** Reject uphill pools, synchronized disappearance of shallow and deep puddles, or reflections that follow every pebble. Begin with baked masks and scalar controls. Profile any extra reflection pass separately.

## S12 · Bound the cost of live mud tracks

[SCMTerrain class reference · Project Chrono](https://api.chrono.projectchrono.org/classchrono_1_1vehicle_1_1_s_c_m_terrain.html) documents access to the grid heights changed in the last step and warns that its sparse history can grow as more ground is covered. This is useful evidence for designing local updates.

**Trial.** Compare a fixed pool of isolated truck stamps first. Test a visual footprint mask on damp soil only when the pool fails. Require continuous contact for a sweep. A bounce between samples must leave a gap. Update dirty rectangles around each swept contact and keep a fixed pool of tiles. Deeper physical ruts are outside this work. They would require a separate terrain and contact proposal.

**Decision.** Replay a touchdown, a tight turn and a long route across fresh terrain. Count bytes uploaded per frame and resident tiles. Reject marks before touchdown, an ever-growing memory footprint or rendered trenches that leave the wheels visibly floating.
