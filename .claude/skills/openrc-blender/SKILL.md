---
name: openrc-blender
description: "Inspect or author Blender scenes and 3D assets for OpenRC with its Blender Lab bridge and pinned craft guides. Use for .blend, mesh, rig or GLB work; ordinary simulator MCP and paint-only tasks use their own workflows."
---

# Work on an OpenRC Blender asset

Use the [Blender bridge guide](../../../tools/blender/README.md) for setup and
live tool discovery. The configured server is Blender Lab; the vendored craft
pack describes a different server. Use the guide's supported tools, not copied
upstream tool names. Obtain an owned bridge/working file before modifying a scene.

## Load the relevant craft

Read the [director](../../../tools/blender/skills/blender-director/SKILL.md), then
only the specialists its task table selects. Resolve a specialist by the explicit
path `tools/blender/skills/<name>/SKILL.md`; read its relevant references as needed.
These are on-demand files, not separately registered client commands. The
[pack guide](../../../tools/blender/README.md#skills) owns provenance and optional
personal installation. OpenRC's accepted contracts take precedence over generic
craft recommendations; do not load the full pack.

## Preserve source and runtime contracts

- Treat owner deliveries and aircraft/vehicle source folders as immutable. Save a
  working copy to the permitted scratch volume before edits. Preserve shared scenes.
- Change the owning generator or inputs and regenerate shipped assets; do not
  hand-edit generated GLBs. Preserve stable node/hinge names, units, axes and
  [aircraft contracts](../../../docs/AIRCRAFT_CONTRACT.md).
- Reuse suitable free assets with recorded licenses and provenance. Keep scratch
  renders out of Git except required evidence.
- Read the engine pin and the relevant renderer/export contract from current
  source and [graphics guide](../../../docs/tools/graphics.md). Do not infer a
  single renderer or engine version from the vendored pack.
- Inspect a render or supported thumbnail when viewport capture is unavailable;
  check the production Godot result at the applicable display target. Blender
  previews do not establish in-game visual or performance acceptance.
- Keep the bridge local, use its assigned port and stop only the bridge you own.
  Arbitrary Blender code runs with the user's rights; tool availability does not
  grant permission to modify another scene or original delivery.
