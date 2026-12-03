# Blender MCP for agents

Agents can inspect and drive Blender through the official [Blender Lab MCP server](https://www.blender.org/lab/mcp-server/) ([source](https://projects.blender.org/lab/blender_mcp), GPL-3.0-or-later). It is pinned to v1.0.3 and runs with the project's Blender 5.2.2. Nothing is installed system-wide: the server, its Python packages and the Blender profile with the add-on live in `.tools/blender-mcp/`, which git ignores.

| File | Purpose |
| --- | --- |
| `mcp-setup.sh` | One-time, idempotent install. It clones the pinned tag and checks its commit, installs [requirements-mcp.txt](requirements-mcp.txt) (exact versions and hashes; CPython 3.12, Linux x86_64), then installs the SHA-256-checked add-on zip into an isolated Blender profile |
| `mcp-server.sh` | The stdio MCP server that [.mcp.json](../../.mcp.json) registers as `blender` |
| `mcp-bridge.sh` | Starts Blender with the add-on listening on `127.0.0.1:$BLENDER_MCP_PORT` (default 9876) |

## Use

```sh
tools/blender/mcp-setup.sh                         # once per machine (about 30 s)
tools/blender/mcp-bridge.sh path/to/file.blend     # background Blender: code, scene queries, renders
tools/blender/mcp-bridge.sh --gui path/to/file.blend   # full Blender under Xvfb at 1920x1080 (UI tools too)
```

The agent client starts `mcp-server.sh` itself after you approve the project server (`/mcp` in Claude Code). The bridge must be running for the live tools: `execute_blender_code`, `get_objects_summary`, `render_*`. The `*_for_cli` tools open a `.blend` in a background Blender of their own and need no bridge. The documentation tools (`search_api_docs`, `search_manual_docs`, `get_python_api_docs`) work offline.

## Facts and limits (2026-10-24, this VM)

- Blender refuses the add-on's socket unless online access is allowed, so the bridge passes `--online-mode`.
- Background mode answers only synchronous requests; deferred tools need `--gui`.
- On this GPU-less VM, `get_screenshot_of_window_as_image` returns a black image under Xvfb. `render_thumbnail_to_path` and `render_viewport_to_path` work. They write into Blender's temporary folder (`/tmp/blender_*/blender_mcp/`) whatever path is passed.
- Verified end to end with the MCP Python client: 26 tools listed; `execute_blender_code` and `get_objects_summary` on the Radiolink T12D delivery; a thumbnail render under `--gui`.
- **Security:** the server runs any Python an agent sends, with your user rights and no guard (Blender Lab's warning). It listens on localhost only. Run it on this development VM; stop the bridge when you are done.
- `--gui` runs Blender under `xvfb-run`; stopping the wrapper can leave Blender listening. Check with `ss -ltn | grep 9876` and stop the Blender process by its PID.
- A request longer than 300 s returns a timeout, but Blender finishes the job. For long renders, wait for the output files.
- Blender previews of the merged people blend the atlas alpha, so clothing looks shredded and see-through. Unlink the alpha in previews; the game shader cuts it only on hair and brows.
- Agent code runs in a weak sandbox that blocks only quitting Blender and resetting preferences; `result` must be a dict.
- Use one bridge per port. To run another, set `BLENDER_MCP_PORT` for both the bridge and the `.mcp.json` entry.
- When another agent's bridge holds the port, the live tools would run inside its scene. The `*_for_cli` tools start a separate background Blender for each call. They keep no state between calls, so save a working `.blend` in your scratch folder. They do contact the bridge once per call, with a read-only `is_dirty`/`filepath` query. If that bridge has the same file open with unsaved changes, they also save a numbered copy next to the file, so work on your own copies. A missing `.blend` makes Blender quit: start from a copy of any bundled `.blend` and `read_factory_settings(use_empty=True)`. Each call times out after 120 s (US-V13, 2026-10-25).
- The people generators (`tools/scenery/population/`) run with their own isolated profile in `.tools/sc-hum-authoring/` (MPFB). Review their poses through MCP by opening the `--save-posed` file.

## Skills

Agents get Blender craft from the [blender-skills](https://github.com/arjun988/blender-skills) pack (MIT, © blender-skills contributors), pinned at commit `8f778d2405a214b508d4c7d80742be8e43acdd52` (v1.3.0, 2026-07-10). The 94 skills, shared references and license now live once under [skills/](skills/), outside the default Codex and Claude Code discovery catalogs. Their upstream bytes are preserved in [skills-manifest.json](skills-manifest.json).

Start with [openrc-blender](../../.agents/skills/openrc-blender/SKILL.md). It adapts the pack's community `ahujasid/blender-mcp` assumptions to the official Blender Lab server and the repository's immutable-delivery and generator contracts. Read the [director](skills/blender-director/SKILL.md), then only relevant specialists at `tools/blender/skills/<name>/SKILL.md` and their references. Do not load the full pack.

This reduces default discovery metadata, but individual specialists no longer appear as native `$vehicle-artist` / `/vehicle-artist` commands or implicit client skills. The OpenRC router can read them as task references. If direct invocation is needed, install the pinned pack into an explicitly opted-in user skill location using the client's current installation guidance, preserving its directory tree, shared references and license. Check name collisions and accept that this restores its catalog cost. Do not copy it back into the tracked default catalogs.

To update, obtain the reviewed upstream revision, copy its skill tree into `tools/blender/skills/`, retain the MIT license, review changed instructions against OpenRC contracts, and regenerate the SHA-256 file map in `skills-manifest.json` from the reviewed bytes. Update the pin above and run [skill integrity and link checks](../skills/README.md). Keep project-specific corrections in `openrc-blender`, so the vendor pack remains unmodified. Do not rewrite prior evidence hashes to match a new pack.
