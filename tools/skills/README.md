# Maintain repository skills

DX-SKILL. Skills encode repeatable OpenRC workflows; tool guides own commands,
scoped `AGENTS.md` files own invariants and source/configuration owns implemented
behavior. The [tool index](../../docs/tools/README.md) remains the execution map.

## Select by outcome

| Skill | Load for | Skip for |
| --- | --- | --- |
| [openrc-tools](../../.agents/skills/openrc-tools/SKILL.md) | Choosing an unfamiliar tool route | A known workflow or ordinary prose edit |
| [openrc-godot-tests](../../.agents/skills/openrc-godot-tests/SKILL.md) | Selecting/writing a script check and interpreting its verdict | A known batch's lifecycle or a performance tour |
| [openrc-remote-tests](../../.agents/skills/openrc-remote-tests/SKILL.md) | Managed jobs, host admission, uncertain submissions or remote preparation | Local code analysis that needs no host |
| [openrc-debug](../../.agents/skills/openrc-debug/SKILL.md) | An owned running app, controls or diagnostics | Standalone test scripts or connection setup |
| [openrc-mcp](../../.agents/skills/openrc-mcp/SKILL.md) | Registration, discovery, missing tools, transport or server integration | Every ordinary `sim_*` call |
| [openrc-godtest](../../.agents/skills/openrc-godtest/SKILL.md) | Vehicle scenarios, mixed campaigns, performance tours and saved reports | Generic Godot unit tests |
| [openrc-native-cpp](../../.agents/skills/openrc-native-cpp/SKILL.md) | Native implementation, migration, measurement and build/parity/backend qualification | General C++ education or unchanged-library use |
| [openrc-blender](../../.agents/skills/openrc-blender/SKILL.md) | Blender scene, mesh, rig or GLB work | Simulator MCP or paint-only changes |
| [openrc-skins](../../.agents/skills/openrc-skins/SKILL.md) | Stock paint/livery authoring and verification | Mesh topology or player `.orskin` packaging |
| [openrc-release](../../.agents/skills/openrc-release/SKILL.md) | Release preparation, resumption or authorized publication | Routine commits and branch pushes |

Read the selected skill directly when the route is known. Load another only when
its decisions become relevant: choosing a regression can need `openrc-godot-tests`,
then executing it on the fleet can need `openrc-remote-tests`. A known batch needs
only the latter. Conditional references retain detailed paint, native and diagnostic
knowledge without making each detail another discoverable skill.

## Canonical source and client mirrors

Edit `.agents/skills/openrc-*/` and register intentional additions/removals in
[`catalog.json`](catalog.json). [`manage.py`](manage.py) copies only that explicit
first-party set into `.claude/skills/`. CodeRabbit `autofix` and `code-review` stay
Codex-only under the [existing integration](../../docs/TOOLS.md#local-cli-and-agents).
`openrc-release` is now available in both clients with the same authorization
boundaries; loading a release skill does not authorize publication.

From the repository root, with standard-library Python only:

```sh
python3 tools/skills/manage.py sync
python3 tools/skills/manage.py check
python3 -m unittest discover -s tools/skills -p 'test_*.py'
python3 tools/skills/manage.py metrics
```

`sync` updates known mirrors and leaves unrelated skills untouched. It refuses
symlinks and mirror-only files/skills instead of deleting them. Review and retire
obsolete files explicitly in Git. `check` is read-only: it checks names, a strict
two-field YAML subset, unfinished templates, mirrors and pinned Blender bytes.
Use a `name` line and a JSON-quoted `description` line; adding other metadata syntax
requires extending the validator rather than silently accepting unparsed YAML.
Markdown/YAML mirror files use LF on
Windows as well as POSIX systems.

After committing, verify skill links and anchors against that exact Git tree:

```sh
python3 tools/skills/manage.py check --ref HEAD
```

This combines working-tree structural checks with links from the **specified Git
revision**, not uncommitted links. CI uses its checked-out commit. The link check
reuses `tools/ci/check_docs.py`, works with sparse checkouts and does not fetch web
URLs. When changing other docs or moving paths, inspect their inbound links too.

## Keep the discovery catalog small

The pinned [Blender pack](../blender/README.md#skills) lives once under
`tools/blender/skills/`, outside both default client catalogs. Its 94 specialists
remain available as files through `openrc-blender`. Existing trailer guides also
remain task-loaded. Preserve the license, shared references and hash manifest when
updating the pack; do not mirror it back by default.

Measure both catalog metadata and activated bodies. `metrics --ref COMMIT` measures
a committed baseline; plain `metrics` measures the current tree. Counts are Unicode
characters and whitespace words, **not tokenizer usage or measured model latency**.
An optional specialist reference is not counted as startup metadata.

## Validate workflow behavior

Use the [routing cases](routing-cases.json) for positive and nearby negative
examples, with held-out phrasing in fresh contexts. Expected sets are review
criteria, not an automatic keyword router. Preserve observed selected skills,
action/recovery sequence, evidence interpretation and unsupported capabilities.
Do not run live fleet mutations merely to evaluate a description.

Structural checks cannot prove native client discovery or better task success.
Test actual supported clients separately and compare old/new or skill/no-skill
outcomes before making a performance claim. The
[research and validation record](../../docs/research/agent-skills-2026-12-03/README.md)
states what was observed, what changed and what remains untested.
