---
name: openrc-blender
description: Inspect, author or export Blender assets for OpenRC. Apply project rules before the Blender pack.
---

# Blender work in OpenRC

Apply OpenRC file and bridge rules first. Use [blender-director](../blender-director/SKILL.md) to select only the relevant craft guides. Megatrón, the Linux development VM, supports light inspection. Run heavy builds and renders on [another host](../../../docs/tools/test-hosts.md), such as the Windows PC, which has Blender.

## Before rebuilding a delivered model

Check whether the work already exists. Find the delivery through the model guide and its record under `assets/source-deliveries/`, then look at local masters and manifests before downloading anything. Confirm which revision owns the look you were asked for, and verify hashes: matching names and sizes do not prove a match.

To inspect materials, masks, emission or transparency in a delivery, follow the [delivery audit](references/delivery-audit.md).

## Connect

1. Follow the [Blender Lab setup](../../../tools/blender/README.md#use) for the local development VM. Use a dedicated scene and port. Use `--gui` for deferred tools.
2. List the available tools. For scene queries use `get_objects_summary`, `get_blendfile_summary_*` or `get_object_detail_summary`. Edit with `execute_blender_code`. Use `*_for_cli` on isolated working copies. Consult `search_api_docs` or `search_manual_docs` for API details. The vendored pack assumes a different server. Its Poly Haven, Hyper3D and Hunyuan tools are unavailable here.
3. For black Xvfb screenshots, use `render_thumbnail_to_path`, `render_viewport_to_path` or a light Eevee render. Copy the result from Blender's temporary directory to [task scratch](../../../docs/TOOLS.md#scratch-and-caches).

## Files

- **Owner deliveries are immutable.** These include `assets/source-deliveries/**` and the aircraft and vehicle `source/` folders. Never `save_mainfile` over them. Use `save_as_mainfile` to create a working copy in [task scratch](../../../docs/TOOLS.md#scratch-and-caches).
- **Shipped assets come only from their generators.** Each asset guide names its generator, for example `tools/scenery/population/` for people, the aircraft generators and `tools/landscape/`. Change the generator or its inputs and rerun it; never hand-edit a shipped `.glb`. Follow [AIRCRAFT_CONTRACT.md](../../../docs/AIRCRAFT_CONTRACT.md) and keep node names such as `airplane`, `propeller` and `*_hinge` stable.
- **Prefer free downloads to modelling** (CC0 or a compatible licence, with provenance recorded in the area's sources manifest).
- **Do not commit images** unless they are required evidence. Keep renders in task scratch.

## Export to Godot (pack: godot-export)

- glTF 2.0 / GLB, metres, +Y up (the exporter converts), `export_apply=True`, no animation unless needed. Godot's front is −Z.
- Use the [pinned Godot engine](../../../docs/TOOLS.md#developer-setup) and target renderer. Prefer shared atlases, one material per draw and VRAM-compressed textures with mipmaps. Check imported LODs and area budgets (`tools/scenery/budget.sh`, per-area tests).
- Verify in game with the [area checker or capture](../../../docs/tools/graphics.md#area-capture-checkers) at the [target resolution](../../../AGENTS.md#display-resolution-priorities).

## Safety

The server runs any code you send with the user's rights. Keep it on localhost and this VM, and stop the bridge when done. Use one bridge per port: `BLENDER_MCP_PORT` for both the bridge and the `.mcp.json` entry.
