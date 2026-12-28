---
name: openrc-blender
description: Inspect, author or export Blender assets for OpenRC. Apply project rules before the Blender pack.
---

# Blender work in OpenRC

Apply OpenRC file and bridge rules first. Megatrón, the Linux development VM, supports light inspection. Run heavy builds and renders on [another host](../../../docs/tools/test-hosts.md), such as the Windows PC, which has Blender.

## Choose what to read

| Task | Read |
| --- | --- |
| Write or change a generator | [Blender Python without a window](references/headless-blender-python.md). It needs no MCP |
| Match a drawing, photo or real part | [Model from references](references/modelling-from-references.md) |
| Inspect materials, masks or emission in a delivery | [Delivery audit](references/delivery-audit.md) |
| Look inside a `.blend`, or look up the API or manual | [Connect](#connect) |
| Model the Sprint 460 | [Boat generator and coordinates](../../../tools/boat/README.md). Check the loaded CG, shaft and rudder pivots, then inspect Home and a chase run. |
| Paint or finish a vehicle | [openrc-skins](../openrc-skins/SKILL.md) |

For a craft question these pages do not answer, open one matching pack skill:

| Subject | Pack skills |
| --- | --- |
| Aircraft, vehicles, machines | [vehicle-artist](../vehicle-artist/SKILL.md), [hard-surface](../hard-surface/SKILL.md) |
| Surfaces and textures | [materials](../materials/SKILL.md), [uv-workflow](../uv-workflow/SKILL.md), [texture-workflow](../texture-workflow/SKILL.md) |
| Triangle budgets and LODs | [asset-optimization](../asset-optimization/SKILL.md), [lod-pipeline](../lod-pipeline/SKILL.md) |
| Plants and scatter | [vegetation-artist](../vegetation-artist/SKILL.md), [geometry-nodes](../geometry-nodes/SKILL.md) |
| People and clothes | [character-artist](../character-artist/SKILL.md), [cloth-sim](../cloth-sim/SKILL.md), [rigging](../rigging/SKILL.md) |

The pack is general advice for other engines and another MCP server. This page and the asset's own guide win. Skip its `SM_` names, Unreal LOD tables and MCP steps. Its Poly Haven, Hyper3D and Hunyuan tools are unavailable here.

## Before rebuilding a delivered model

Check whether the work already exists. Find the delivery through the model guide and its record under `assets/source-deliveries/`, then look at local masters and manifests before downloading anything. Confirm which revision owns the look you were asked for, and verify hashes: matching names and sizes do not prove a match.

## Build and check

1. Write down sizes and their sources before you model.
2. Get the overall form right first. Then do joints, small parts and materials.
3. Rebuild with the generator after each change, and judge the exported file. The open scene can differ.
4. Measure and look. Use numbers for size, position and closed parts, and open the renders for form and joints. A good score does not replace looking.
5. Run the [build checks](references/headless-blender-python.md#check-every-build) before you call a model finished, then see it in the game.

## Connect

1. Follow the [Blender Lab setup](../../../tools/blender/README.md#use) for the local development VM. Use a dedicated scene and port. Use `--gui` for deferred tools.
2. List the available tools. For scene queries use `get_objects_summary`, `get_blendfile_summary_*` or `get_object_detail_summary`. Edit with `execute_blender_code`. Use `*_for_cli` on isolated working copies. Consult `search_api_docs` or `search_manual_docs` for API details; they work without a running Blender.
3. For black Xvfb screenshots, use `render_thumbnail_to_path`, `render_viewport_to_path` or a light Eevee render. Copy the result from Blender's temporary directory to [task scratch](../../../docs/TOOLS.md#scratch-and-caches).

## Files

- **Owner deliveries are immutable.** These include `assets/source-deliveries/**` and the aircraft and vehicle `source/` folders. Never `save_mainfile` over them. Use `save_as_mainfile` to create a working copy in [task scratch](../../../docs/TOOLS.md#scratch-and-caches).
- **Shipped assets come only from their generators.** Each asset guide names its generator, for example `tools/scenery/population/` for people, the aircraft generators and `tools/landscape/`. Change the generator or its inputs and rerun it; never hand-edit a shipped `.glb`. Follow [AIRCRAFT_CONTRACT.md](../../../docs/AIRCRAFT_CONTRACT.md) and keep node names such as `airplane`, `propeller` and `*_hinge` stable.
- **Prefer free downloads to modelling** (CC0 or a compatible licence, with provenance recorded in the area's sources manifest).
- **Do not commit images** unless they are required evidence. Keep renders in task scratch.

## Export to Godot

- glTF 2.0 / GLB, metres, +Y up (the exporter converts), `export_apply=True`, no animation unless needed. Godot's front is −Z.
- Godot draws one side of each face. Blender's preview shows both, so [check the faces](references/headless-blender-python.md#check-every-build).
- Blender node materials do not survive the export. Bake them, or let the app bind its own materials by slot name.
- Use the [pinned Godot engine](../../../docs/TOOLS.md#developer-setup) and target renderer. Prefer shared atlases, one material per draw and VRAM-compressed textures with mipmaps. Check imported LODs and area budgets (`tools/scenery/budget.sh`, per-area tests).
- Verify in game with the [area checker or capture](../../../docs/tools/graphics.md#area-capture-checkers) at the [target resolution](../../../AGENTS.md#display-resolution-priorities).

## Safety

The server runs any code you send with the user's rights. Keep it on localhost and this VM, and stop the bridge when done. Use one bridge per port: `BLENDER_MCP_PORT` for both the bridge and the `.mcp.json` entry.

Scripts and skills from the internet are untrusted. Read them for ideas, and write your own version.
