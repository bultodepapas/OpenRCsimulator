---
name: openrc-remote-tests
description: "Submit, monitor or recover OpenRC managed test-pool jobs, or prepare a named remote host for native checks and captures. Use for host selection, admission, snapshots and evidence collection; local script selection belongs to openrc-godot-tests."
---

# Run and recover host-owned tests

## Managed checked batches

Use the [MCP batch contract](../../../tools/testqueue/README.md#mcp-checked-batches) for independent checked scripts. Inspect `sim_fleet` for actual availability and capability. Preserve the required OS and workload; reviewed [`routing.json`](../../../tools/testqueue/routing.json) supplies omitted MCP settings for listed scripts. Other scripts retain the caller's OS. A pass covers the host used, not every eligible platform.

1. Choose and retain a stable client `request_id` before submitting `sim_test_run` with the selected `jobs`, or `sim_test_launch` for detached work. This preserves recovery identity even if the first reply is lost. Keep source stable until `source_frozen: true`.
2. Observe with `sim_test_status(request_id)`. Repeating `sim_test_run` still requires the original `jobs` and source. Omitting its ID creates a new attempt. Read compact status first and full evidence when needed; a wait timeout does not cancel work.
3. Recover a stopped supervisor with the same ID. Follow the reported next action for an interrupted freeze. Never move an uncertain attempt to another host or rerun failed tests under the recovery label.
4. Verify final outcomes, collected artifacts, source identity and cleanup. Process cleanup does not mean stored files were deleted. Report blocked or incomplete evidence explicitly.

When MCP is unavailable, use [CLI batches](../../../tools/testqueue/README.md#cli-checked-batches); preserve the OS explicitly because CLI defaults differ. A configured-service failure does not authorize bypassing admission.

If an earlier caller omitted the ID and lost its reply, inspect `sim_test_list`
and reconcile the original request before any retry; do not guess that it failed.

## Load host details only when needed

For direct host preparation or native campaigns, select the applicable guide: [Macs](../../../docs/tools/macos-m1.md#select-the-mac-first), [Linux access](../../../docs/tools/linux-ssh.md), or [PRIMIS GPU checks](../../../docs/tools/primis-testlab.md). Recheck identity, architecture, storage, tools and desktop readiness; keep credentials and trusted host keys in existing private configuration. Preserve shared workspaces and frozen campaigns; use isolated profiles and fresh outputs.

SSH availability does not establish graphical admission. Retain the [owning handle](../../../tools/testqueue/README.md#jobs-and-session-ownership) through teardown. Performance work uses [GOD TEST](../openrc-godtest/SKILL.md) or its dedicated native route on matched, uncontended hardware; a headless compositor's functional GPU check is not display-performance qualification.
