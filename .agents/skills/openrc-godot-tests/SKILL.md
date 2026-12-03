---
name: openrc-godot-tests
description: "Select, write or interpret focused OpenRC Godot script tests, parse checks and checked-runner results. Use when deciding affected test coverage or verifying a local script; managed host execution belongs to openrc-remote-tests."
---

# Select and verify Godot checks

## Choose the smallest useful scope

Read the applicable subtree instructions and [verification scope](../../../docs/tools/shared.md#verification-scope). Trace the changed behavior to affected consumers before choosing existing tests. Use [local impact examples](../../../docs/tools/shared.md#local-impact-examples) as starting points, not an exhaustive dependency map. Parse changed GDScript and run the focused reproducer; expand on a stable candidate when shared boundaries or uncertain impact require it.

For a new app test, follow [test conventions](../../../docs/tools/shared.md#write-a-test) and [`app/tests/AGENTS.md`](../../../app/tests/AGENTS.md). This repository uses `SceneTree` scripts and explicit failure counts, not GUT or GdUnit. Preserve meaningful assertions and existing goldens; do not add a new framework for one check.

## Choose the execution route

Use [openrc-remote-tests](../openrc-remote-tests/SKILL.md) for compatible checks through a configured pool. If the script and scope are already known, go directly to that skill. With no pool configured, follow [one Godot script](../../../docs/tools/shared.md#one-godot-script) and the [checked runner](../../../tools/godot/README.md). An enrolled host still requires admission; a failed service is not a standalone fallback.

Use the repository's pinned engine and prepare imports for fresh source copies. Keep outputs fresh and tied to the intended source. Preserve the command boundary between runner options, engine options and application arguments; use absolute paths for scripts outside `app/`. Read the source-defined completion marker rather than copying a historical assertion count.

## Interpret the result

Inspect the checked verdict, engine log, completion markers and artifacts. Godot can exit zero after script or shader errors; `complete` means collection finished, while `ok` is the checked-runner verdict. A parse check is not runtime coverage, and a focused pass is not full-suite or native-backend qualification.

State the scripts, source, engine and actual platform covered. Use the [full suite](../../../docs/tools/shared.md#full-app-suite) or required CI when the change's scope demands it; route rendered campaigns to [GOD TEST](../openrc-godtest/SKILL.md).
