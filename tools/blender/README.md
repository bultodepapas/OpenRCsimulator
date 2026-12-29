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

## Checking a removable vehicle body

Use the [Névé generator](../ground/README.md#rcv-53-interchangeable-bodies) for a repeatable build. It runs without a bridge. Reopen the saved assembly, move the body parent and play the articulated chassis. Check mount contact, cable and antenna clearance, then inspect both sides for floating trim or reversed markings. Check the top and underside through the actual camera.

Inspect the saved materials too. Verify that linked maps are packed, roughness and normals are non-colour data, and mesh UVs have a consistent physical scale. Reimport the game GLB in a clean scene and check the neutral transform, visible faces and named surfaces. The game can supply maps at runtime through the [skin registry](../skins/README.md#interchangeable-ground-vehicle-bodies). Check the final result through the production builder at each quality level.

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

Read [openrc-blender](../../.agents/skills/openrc-blender/SKILL.md) first. Its table links the pack skills that suit our work; open only the one you need. OpenRC owns [host limits](../../docs/tools/test-hosts.md), Blender Lab access, immutable deliveries and generated assets. The pack assumes `ahujasid/blender-mcp`.

[blender-skills](https://github.com/arjun988/blender-skills) v1.3.0 (2026-07-10), commit `8f778d2405a214b508d4c7d80742be8e43acdd52`, supplies 94 skills and shared references under both `.agents/skills/` and `.claude/skills/`. MIT © blender-skills contributors. Keep both `blender-skills-LICENSE.txt` files.

Claude Code shows 12 of the 94: `vehicle-artist`, `hard-surface`, `materials`, `uv-workflow`, `texture-workflow`, `asset-optimization`, `lod-pipeline`, `vegetation-artist`, `geometry-nodes`, `character-artist`, `cloth-sim` and `rigging`. The other 82 do not suit our work, and they shortened the descriptions of our own skills. `skillOverrides` in [.claude/settings.json](../../.claude/settings.json) turns them off. To bring one back, delete its line. No skill file was removed, and other clients still see all 94.

The only local patch removes the duplicate `metadata.role` in `blender-director`, retaining `orchestrator`. On updates, preserve project entries, check for duplicate keys, compare both copies, review conflicts and refresh the pin.
