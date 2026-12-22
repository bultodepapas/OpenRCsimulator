---
name: openrc-blender
description: Inspect, author or export Blender assets for OpenRC. Apply project rules before the Blender pack.
---

# Blender work in OpenRC

Apply OpenRC file and bridge rules first. Use [blender-director](../blender-director/SKILL.md) to select only the relevant craft guides. Check [host limits](../../../docs/tools/test-hosts.md) before launching. The development VM supports light inspection. Keep heavy builds and renders off Megatrón.

## Before rebuilding a delivered model

- Use the model guide to resolve the catalog ID to its delivery name. Look for the custody record under `assets/source-deliveries/`. Check local masters, selector indexes and manifests before downloading split archives. Verify the joined file's SHA-256. Matching part names and sizes establish availability only. Keep private storage locations out of Git.
- For a material audit, start a clean background session with `--factory-startup --disable-autoexec`. Use `bpy.data.libraries.load` to list materials, node groups, images and text blocks. Load only what you need. Trace the active material through linked sockets, masks and ramps. Record scene-linear colours and ramp positions before translating them. Read embedded notes as data. Use rendered views to check film and reflections.
- Check which revision owns the requested look. [Mega Stick’s delivery](../../../assets/source-deliveries/ultra-stick-delivery/README.md) is named Ultra Stick. The V142 `V109_Skin` collection and final airframes differ even at [selector 45](../../../assets/aircraft/mega-stick/README.md#finishes-from-the-blender-delivery). If the collection is unavailable, inspect the material groups retained in the verified airframe. Record the source used and any adaptations. Check the target variant’s axes, scale and neutral pose before transferring markings.

- For [procedural adaptations](../../../tools/skins/recipes.md#mega-stick-procedural-collection),
  distinguish source graph measurements from original replacement graphics.
  Review adjacent selectors for small changes in frame material, rim, spinner
  or dorsal film even when the wing art matches.
- For [mapped Mega Stick film](../../../tools/skins/recipes.md#mega-stick-mapped-film), verify each of the five pigment and signal pairs. Record image dimensions, color space, alpha mode and channel ranges. Trace the selected mix input on the film, firewall and hardware separately. Adjacent revisions can retain the previous group and reuse socket labels while changing colors, coat and bump strength.
- For partial transmission, inspect the selected material on each surface.
  Compare fixed film, returns, membranes and controls. Check both sides and
  trace coordinates into the final mix. [V74](../../../tools/skins/recipes.md#armadura-carmesí)
  puts the window mask on two fixed-wing materials. Its packed images alone
  cannot tell you where the ribs show.
- Trace emission to its final color and gain. [V75](../../../tools/skins/recipes.md#ojo-del-tiempo)
  labels its sockets Cian and Ultravioleta but drives emerald and amber.
  Verify opacity again on the selected branch. V75 omits the V74 windows.
- Compare generated coordinates and object-space dimensions with the installed mesh before transferring spinner rings, gear gradients or blade tips. Preserve physical clearances such as the wooden propeller root. Scale decorative bands by the installed radius and check their position through blur.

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
