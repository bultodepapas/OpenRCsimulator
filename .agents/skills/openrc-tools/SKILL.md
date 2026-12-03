---
name: openrc-tools
description: "Choose an OpenRC repository check or tool for GDScript, physics traces, flight-test cards, graphics captures, compiler diagnostics or CI. Use when the execution route is unclear, before inventing a probe."
---

# Choose an OpenRC workflow

Use the [tool index](../../../docs/tools/README.md) to locate the existing owner.
Read only the selected workflow and its relevant references; this router is not
a prerequisite for every repository edit.

| Intended outcome | Read |
| --- | --- |
| Select or verify a Godot script/parse check | [openrc-godot-tests](../openrc-godot-tests/SKILL.md) |
| Submit, observe or recover a managed test; prepare a remote test host | [openrc-remote-tests](../openrc-remote-tests/SKILL.md) |
| Connect or repair MCP discovery, registration or transport | [openrc-mcp](../openrc-mcp/SKILL.md) |
| Drive or diagnose a running simulator | [openrc-debug](../openrc-debug/SKILL.md) |
| Run a vehicle scenario, mixed campaign or performance tour; explain a saved GOD TEST report | [openrc-godtest](../openrc-godtest/SKILL.md) |
| Change, build or qualify native C++/GDExtension code | [openrc-native-cpp](../openrc-native-cpp/SKILL.md) |
| Author a Blender asset or stock paint | [openrc-blender](../openrc-blender/SKILL.md) or [openrc-skins](../openrc-skins/SKILL.md) |
| Prepare, resume or publish a release | [openrc-release](../openrc-release/SKILL.md) |
| Collect a physics trace, compare flight handling/replay or inspect a rendered change | [flight evidence](../../../docs/tools/physics.md) or [graphics checks](../../../docs/tools/graphics.md) |
| Inspect compiler diagnostics or CI failures | [GDScript warnings](../../../tools/debug/gdscript_warnings.py) or [CI checks](../../../docs/tools/shared.md#ci) |

Commands, engine/tool pins and host capabilities belong to the linked owners.
Preserve the requested platform, admitted resource ownership, source identity and
[verification scope](../../../docs/tools/shared.md#verification-scope).
Choose the smallest check that supports the requested claim; report its limits.
Use fresh outputs on the [configured scratch drive](../../../docs/TOOLS.md#scratch-and-caches).
