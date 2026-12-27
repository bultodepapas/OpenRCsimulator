# VQ-RTL-H2b and H3 · Textured reflected hits

13 December 2026 · [Plan](../../../plans/optional-ray-tracing.md#64-later-tiers) · [Reproduction](../../../../research/performance/raytracing/realism/README.md#hit-attributes-and-albedo) · [Measurements](results.json)

Windows RTX 3090, 621.40, Vulkan Forward+ at 1920×1080. The Godot 4.8-beta2 engine used lane 0018 and the research chain through H3. Engine logs were clean. These runs did not request Khronos synchronization validation.

The eight committed hits cover unindexed, reordered indexed, UV-only edited and compressed surfaces. Normals and tangents vary at the three corners. Maximum errors were 0.000008 for barycentrics, 0.000065 for UV, 0.000044 for local normals and 0.000061 for local tangents. Both tangent signs matched exactly. Exchanging two weights in the UV oracle rejected all eight hits. Attribute edits retire only the affected stream while H2b is active.

All twelve H3 comparisons passed. Measured linear RGB divided by the packed-white control agreed with the product of decoded albedo and tint within 0.00118 per channel. The second target stayed stable. Coverage includes the repeat boundary, a uniquely coloured 1×1 mip, in-place upload, same-material exchange, override replacement, removal, restoration and disable.

This experiment samples one eligible texture per publication. The choice depends on scene order. Unrepresented materials keep the packed estimate. The seam check assumes linear filtering and repeat. A selected final mip does not establish the accuracy of the cone approximation at intermediate distances. Material arrays, other sampler modes, reflected normal maps, metal, coat and cutout visibility still need separate validation.

## Bounded residency

[Windows checks](residency.json) used the combined series through E2a plus the resident albedos patch. On the RTX 3090, both the original texture probe and the new two-target fixture passed all twelve checks each. Count triples give resident maps, textured instances and eligible overflow instances. Five distinct eligible images occupied four slots. One instance fell back to its packed colour. Removing the extra targets restored both linear windows exactly.

One seam image was used on two targets at the same out-of-bounds UV. The repeated instance returned red and the clamped instance blue. The previous single-image mode, a shared image, a swap, an in-place update and removal all produced the expected transitions. The independent image order is bounded by publication order. The one-slot low-limit device path still requires hardware coverage.

## Scalar response

[Windows](response.json) used the series through the surface response patch at 1080p. Nine checks passed. Relative to a white Lambertian hit, the metal returned 0.804 at roughness 0.50 and 0.499 at 0.90. Independent Smith lambda calculations at the centre of the 17×17 linear window gave 0.791 and 0.502. The dielectric returned 1.033 against 1.032. The tint and texture trials each agreed with the predicted colour within 0.011. A blocker removed the direct contribution. Both restoration and withdrawal reproduced the original linear samples.

[Uranio](club-response.json) used the same Club capture setup as [the lake](../VQ-RTL-L4/README.md) with lane 0018, the renderer through the clamped atlas, split water, residency and scalar response. Five captures passed Khronos synchronization validation. Four slots served 38 instances with six overflow instances. Toggling the response changed 450 pixels in the lake view and 1,226 in the raised aircraft view by more than three RGB8 levels. The repeat lake PNG matched byte for byte. These are rendering checks with reference physics.

This measures the aggregate image change. Direct lighting is calibrated on the mirror. Environment specular still uses the available sky estimate. Coat, ORM and textured roughness need separate coverage.

## Secondary clearcoat

[Windows receipt](coat.json) · [Procedure](../../../../research/performance/raytracing/realism/README.md#secondary-clearcoat)

A single scalar hit coat uses the geometric normal, GGX, Kelemen visibility and Fresnel attenuation of the underlying response. The direct and sky paths attenuate independently. A mapped coat, ORM texture or cutout keeps its previous fallback. Blue tint is stored as a half on coated records. The other half holds two unsigned bytes for strength and roughness. UVs and the four albedo slots keep their precision and layout.

The RTX 3090 passed 21 checks. Red radiance relative to the white Lambertian control was 0.8041 with zero coat, 0.7909 at half strength and 0.7777 at full strength with coat roughness 0.9. The independent centre-ray estimate at full strength was 0.7654. The measured ratio averages a 17×17 region and includes finite material precision. The hidden blocker removed the direct contribution.

The first disable assertion incorrectly required both windows to return to Lambertian. The coated window did return to its fallback. The uncoated white window correctly retained its active base response. The corrected check requires those two exact results independently. This trial does not change the receiver's existing coat.

## Baked arrays

Two offline bakes matched byte for byte. [Manifest and GPU checks](arrays.json) cover the Stik film, carbon, grass and dirt. On Uranio the RTX 3060 Ti reported a 2,048-layer limit. Two layers per array across both sizes, three roles and every mip including 1×1 gave 58,368 sampled positions across both formats. Peak absolute channel error against CPU decode was 0.001167. BC7 used 2,621,760 payload bytes and RGBA8 used 10,485,744. These exclude driver allocation and staging.

Four H2b committed-hit cases then addressed those arrays by triangle and UV. Peak error stayed below 0.001 across 240 hero BC7, 216 scenery BC7 and 240 hero RGBA8 role samples. Swapping layers failed all four cases (peak 0.452). Match shader precision before converting repeated UVs to integer texels. A double-precision wrap near −0.25 selected the adjacent texel in the initial CPU check. The original H2b fixture also passed. No validation errors were reported.

These checks use immutable arrays, explicit mip levels and synthetic layer indices. They do not qualify residency across scene changes or replace the flight renderer's four albedo slots.

## Reflected shading normals

[GPU results](normals.json) cover an otherwise flat opaque card with authored local normal (0.6, 0, 0.8). Relative to flat lighting after subtracting the dark floor, Uranio measured 1.14620, 1.13884 and 0.45366 with identity, double X and reversed X scale. All three are within 0.00021 of the inverse-transpose prediction. Blocking only secondary sunlight, restoring the target and withdrawing the stream passed with the feature on and off. L2, scalar response, texture and coat fixtures passed 69 further checks with Vulkan validation.

Windows exercised Club at noon and the lake at 08:00 in 1920×1080 combined mode. Each view advertised 112 eligible instances. Switching on changed 581 and 352 pixels respectively. With the switch off, the lake PNG matched the prior E2a capture byte for byte. The two views establish reach, not a perceptual improvement. Keep the switch off by default.

The Windows editor used the full series. The Linux editor omitted independent aperture, cluster, strip, clipmap and cloth trials. Fresh Linux dry builds selected both lanes and the Windows series matched all 37 modified source files.

## Flight albedo layers

[GPU evidence](layered.json) · [Launch](../../../../research/performance/raytracing/realism/README.md#flight-albedo-layers)

The renderer can now use a baked layer for an eligible active aircraft material without consuming a regular texture slot. Matching uses the live material and source texture RID. A material swap drops the selection, an in-place source update withdraws the pack, and the controller clears its parameters on failure or retirement. Each publication validates the array, format, mip count and layer. One additional texture descriptor is compiled only with the startup switch.

Uranio passed 16 mirror checks with the switch on, 16 off and 12 earlier H3 checks under synchronization validation. The first implementation expected the view's sRGB format in RD metadata and all five layer checks caught the fallback. The corrected check requires the distinct sRGB view and tests its parent format. The final fixture covers both layers, out-of-range UV repeat versus clamp, a green 1×1 mip, replacement, in-place update, invalid layer, retirement and rebind. The maximum absolute channel ratio error was 0.00311.

Windows traced the 08:00 Club lake at 1920×1080 with combined lighting. Both formats covered 34 instances. Total textured instances rose from 38 to 39 and overflow fell from six to five. BC7 changed 1,276 pixels and RGBA8 changed 954. The unbound control matched the previous lake image byte for byte. All three emitted the same eight `OpVectorExtractDynamic` diagnostics on Windows. The Linux run used the same subset as the corner-normal comparison. These checks do not qualify all scenery, data maps, same-surface editing before registration or a performance budget.

## Live normal and roughness maps

[Fixture results](hit-data.json) · [Source and build hashes](hit-data-build.json) · [Run](../../../../research/performance/raytracing/realism/README.md#hit-data-maps)

A registered hero surface can now read its active UV1 normal and roughness textures at a reflected or diffuse hit. Normal strength and roughness channel occupy one extra word per instance. Albedo remains sRGB. Both data views use linear sampling and their own texture dimensions for the footprint. The shader transforms and normalizes each corner before interpolation, preserves authored tangent handedness and face-forwards only the normal. Geometric offsets still use the triangle face.

Uranio passed 27 mirror checks enabled and 27 disabled on the RTX 3060 Ti with 4× MSAA at 1080p. The largest error in reflected linear intensity relative to the diffuse calibration was 0.00540. Red, green, blue, alpha and grayscale reproduced the matching scalar GGX responses. The RGB8 tilt, half strength, inverted X and Z, occlusion, in-place update, triplanar fallback, release and withdrawal checks passed. The original layer, scalar, corner-normal and diffuse fixtures passed 58 further checks. No Vulkan synchronization hazard or validation error was reported.

The 57 patches produced exactly the 37 source files present in the build above the pinned Godot revision. This editor was built with the standalone firefly module disabled for the native kernel experiment. It is a research build. This fixture uses a box and constant data textures. It does not establish image quality on a curved aircraft, a global residency budget or compatibility with another editor.

## Native flight editor

[Oracle results](hit-data-oracles.json) · [Staging procedure](../../../../research/native-kernel/README.md#isolated-vq-rtl-editor-on-linux)

The Linux editor above passed extension API validation against the official beta 2 dump. Both executables rejected the missing-class control. The same verified NK-3 library repeated all 917,059 comparisons exactly across 18 positive runs. The mutated library failed as expected with 28,305 differences. The checker requires the official installation and matches each new report to its original inputs and coverage.

On an isolated source project, native stage (104), replay (249) and session (368) checks passed with their native markers. A different custom executable was refused before loading the kernel. Repeating the staging operation on an occupied project was also refused. The oracle runs bind the kernel, harness and mirrored inputs. They do not certify every asset or the rendering configuration.

This build gets `OpenRCNativeFireflies` from the kernel. Loading both implementations registered the class twice. A launch without the kernel can omit fireflies, so keep it out of cross-backend night comparisons. Production installation, package verification and default backend selection are unchanged.

## Native chase replay

[Flight measurements](hit-data-flight.json) · [Replay procedure](../../../../research/performance/raytracing/realism/README.md#hit-data-maps)

On Uranio the RTX 3060 Ti drew 121 chase frames per arm at 1920×1080 with 4× MSAA. The native Stik simulated two seconds at 240 Hz. Four Full runs matched all 481 states from the Off recording, including the initial state. At ticks 0, 120, 240, 360 and 480 the camera transform, field of view and state matched exactly in all five runs. The 7,547-file source and asset inventory excluding `.godot` matched during the Off run and after the final run. It includes the explicit surface table override. All 7,381 tracked app files matched 7a37d45a3. The same editor passed 105 strict F2 checks and the separate 91-check valid geometry profile. No synchronization hazard or Vulkan validation error appeared.

| Difference between consecutive variants | Changed RGB pixels per frame | Largest code difference |
| --- | ---: | ---: |
| Off to combined High | 1,528,325–1,545,645 | 182 |
| Combined High to BC7 layers | 63–572 | 32 |
| BC7 layers to BC7 with normal maps | 61–94 | 2 |
| BC7 to RGBA8 with normal maps | 13–67 | 1 |

All Full arms lit 166 instances at the sampled ticks. The packs served 34 instances and the UV1 data path bound 19 normals. The stock aircraft supplied no mapped roughness here. The small differences do not justify mandatory data descriptors or the larger colour pack. These are display comparisons in a chase view. They cannot establish mirror accuracy or real-time speed.
