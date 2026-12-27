# VQ-RTL-H0 · Reading a surface at a reflection hit

13 December 2026. A Vulkan Forward+ fragment shader can read a renderer-owned buffer by the committed TLAS instance ordinal. The probe runs on Godot 4.8 beta 2 with the lane through 0020 on Windows and 0018 on Linux plus the same [experimental patch](../../../../research/performance/raytracing/realism/h0-surface-table.patch). The patch is outside the default lane. The [plan](../../../plans/optional-ray-tracing.md#phase-d--wing-light-and-materials) owns the remaining H0 and H1 gates.

## What the pixels prove

The red and white boxes keep their raster materials. The probe assigns red and blue to their **ray-traced caster colours**. Only a successful table lookup swaps the red and blue channels of the reflected colour. The regular hit path reads the packed custom index and preserves those channels. Fixed camera, fixed sample frame zero, one specular sample, 4× MSAA, 1920×1080 output. Each measurement uses a declared 17×17 region after 12 settling frames.

| Scene in order | Traced entries | Published rows | Expected reflection |
| --- | ---: | ---: | --- |
| Probe off, colours set | 2 | 0 | Ordinary red and neutral white |
| Probe on | 2 | 2 | Blue on the left, red on the right |
| Exchange the caster colours | 2 | 2 | Red on the left, blue on the right |
| Remove left, then right | 1 → 0 | 1 → 0 | Left returns to sky, then right returns to sky |
| Two visible MultiMesh items plus the regular caster | 3 | 3 | Both batch items reflect red, regular caster reflects blue |
| Show all 4,096 batch items | 4,097 | 0 | Entire scene falls back to packed colour, reason `capacity_exceeded` |
| Restore two batch items | 3 | 3 | Same full frame as the first batch capture |
| Clear the diagnostic and restore the boxes | 2 | 0 | Same full frame as the original hit-colour capture |

[Lossless diagnostic frame](surface-lookup.png) · [Fixture and reproduction](../../../../research/performance/raytracing/realism/README.md#renderer-owned-surface-table-h0)

On Windows, the RTX 3090 passed 54/54 checks with the table enabled and 54/54 with its startup setting disabled. The unpatched control failed 35/54 checks when asked to produce table results. In the enabled two-box capture the left and right decoded RGB means were (0.0007, 0.0012, 0.1370) and (0.0963, 0.0012, 0.0011). The two final image equalities in the table held byte for byte. Both builds passed the 91 valid-geometry F2 checks. Swapping the UV charts failed all 225 interior hits. The short-ray control failed the six expected target checks. The [packed-colour blocker images](../VQ-RTL-V1e/README.md#reflected-shadow) matched the retained reference on both builds. All four ordinary fixture modes produced the same PNGs with the probe setting on or off while the debug bit was clear. RenderingDevice reported 1,048,576 storage descriptors per set and per stage. Windows requested Vulkan validation and the loader warned that the registry lookup for layer manifests failed. These runs establish the image result on the RTX 3090. [Windows executables, settings and results](windows-rtx3090.json)

On Uranio, the RTX 3060 Ti also passed both 54-check arms. All twelve diagnostic frames matched the Windows PNGs byte for byte. The trace contained the same 4,097 entries in the overflow arm and the renderer reported the same descriptor limits. The GPU loader confirmed insertion of the Khronos device layer in all six candidate runs. The logs contained no VUID, synchronization hazard or engine error. F2 passed 91/91, the swapped charts failed all 225 interior hits, and the short-range and blocker controls reproduced their expected outcomes. The Linux build reused the 0018 object cache and compiled the four units affected by H0. The source tree was checked against the pinned engine and ordered patches. [Linux executable, inputs and measurements](linux-rtx3060ti.json)

## Ugly Stik with RT off

The application rendered the scripted Ugly Stik at noon, 1.5 s into its circle, from an inspection camera 2.51 m away. All six 1920×1080 PNGs were byte-identical. Each comparison covered all 2,073,600 pixels, including the legacy HUD.

| Engine | Scene-query startup switch | H0 startup switch | Application RT |
| --- | --- | --- | --- |
| Official 4.8 beta 2 | Project setting on | Default | Off |
| Lane through 0020 | On, then off | Default | Off |
| Same lane plus H0 | On, then off | Default | Off |
| Same lane plus H0 | On | On, debug bit clear | Off |

The [capture](ugly-stik-off.png) shows the actual aircraft and field. The [paired measurements](ugly-stik-off.json) retain the app revision, executable hashes, fixed pose, camera, reconstruction scale, GPU and every image comparison. This is one static presentation with a scripted pose. GPU duration, moving flight, other lighting conditions and pilot review remain separate gates.

## Ownership and remaining tests

The new startup switch controls the shader declaration and set 1 binding 41. The probe checks storage descriptor limits before enabling it. Debug bit 4 controls table allocation and reads. With a valid engine-built TLAS the renderer copies its final ordered instance colours to the buffer after expansion and surface rollback. A zero published count prevents indexing. Empty scenes retain the allocated 16,384-byte GPU payload until the diagnostic or engine scene is disabled. The table has no rows for a script-owned TLAS.

The byte counter measures the live table payload. CPU staging, allocator overhead and retired allocations still need measurement. The fixture observes settled frames. Per-frame generation matching, allocation/upload failure, actual material overrides, shader variants on tighter devices and an invalid-ordinal counter remain open. The two MultiMesh items share one caster colour. They establish batch expansion alongside a distinguishable regular caster. Per-item material identity needs a separate fixture.

The result advances surface addressing. Direct light, sky and a shadow at the secondary hit still belong to L1. The pilot continues to see the existing lighting in ordinary builds.
