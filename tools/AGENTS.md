# Tools

- Index of every tool by task: [docs/tools/README.md](../docs/tools/README.md). Rendering checkers: [graphics](../docs/tools/graphics.md#area-capture-checkers); Godot runner: [tools/godot](godot/README.md).
- Each `tools/<area>/README.md` owns its commands. Many show PowerShell with the Windows engine; on Linux use `"$(app/get-godot.sh)"`.
- Follow [host limits and turns](../docs/tools/test-hosts.md#parallel-work-and-turns) for shared runs. Use a unique output directory for every run; follow [scratch and caches](../docs/TOOLS.md#scratch-and-caches) and the tool's supported output options.
- Running app (menus, keys, state, logs, hitches, leaks, UI fuzzing, regression smoke): [tools/debug](debug/README.md#i-want-to).
- Blender from an agent (MCP server `blender` in `.mcp.json`; skills `openrc-blender` first, then the blender-skills pack): [tools/blender](blender/README.md).
