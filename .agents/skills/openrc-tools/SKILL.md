---
name: openrc-tools
description: Select OpenRC checks for GDScript, physics, graphics, generators or CI. Run traces, flight cards, captures and compiler diagnostics.
---

# Which OpenRC tool?

Check [host limits and turns](../../../docs/tools/test-hosts.md#parallel-work-and-turns) before dispatch.
On enrolled shared hosts follow [host admission](../../../tools/testqueue/README.md).
Retain the owning session handle through teardown; a port alone is insufficient.

Use the [tool index](../../../docs/tools/README.md) to find the owning check. For a vehicle campaign or saved God Test report, use [openrc-godtest](../openrc-godtest/SKILL.md). For interactive inspection through the debug bridge, use [openrc-debug](../openrc-debug/SKILL.md).

For independent headless GDScript checks without a configured pool, use the [checked local runner](../../../docs/tools/shared.md#one-godot-script). With a pool, use [checked batches](../../../tools/testqueue/README.md#mcp-checked-batches).

1. Check `sim_fleet` and look up overlapping requests with `sim_test_list`. One agent can submit one script or split a single `jobs` array across free hosts. Set `platform` and `host` per job to avoid restricted machines. Omitted platforms use reviewed routing or the caller's OS. Reserve `any` for reviewed portable checks.
2. Use `sim_test_run` for a compact result (`wait_s` up to 300). Repeat with identical inputs and the same `request_id` to wait longer. For detached work, use `sim_test_launch` with a stable ID and cached `sim_test_status`. Keep inputs stable until `source_frozen: true`.
3. Check final outcomes and evidence. Use `sim_test_recover` with the same ID for a stopped supervisor. If MCP is unavailable, use a [CLI manifest](../../../tools/testqueue/README.md#cli-checked-batches) for host pins. Plain `pool run` defaults to `--platform any`.

Benchmarks, composite suites and interactive sessions keep their dedicated tools.

## Common checks from the repository root

| Task | Command |
| --- | --- |
| Linux check rendered on a real GPU (Intel UHD 630, 1080p, Wayland) | `sim_test_run` job with `"platform":"linux","host":"primis","rendering_driver":"vulkan"` (or `opengl3`); runs on host `primis`, [guide](../../../docs/tools/primis-testlab.md) |
| Full local app verification for broad changes or release preparation; CI runs it as a required gate | `app/test.sh` on a stable snapshot |
| Headless flight trace | `"$(app/get-godot.sh)" --headless --path app -- --trace=tmp/t.csv --t=3 --aircraft=<id>` |
| Handling change: before/after | `python3 research/flight-test/run.py --out tmp/ft-base --aircraft <id> --only trim_sweep,vmax,roll_rate`, then `compare.py` |
| GDScript compiler warnings | `python3 tools/debug/gdscript_warnings.py --files 'area/*.gd'` |
| Visual change during development | the affected [area checker or capture](../../../docs/tools/graphics.md#area-capture-checkers); CI runs `app/capture.sh` |

## Verification

- For tools that create run directories, use a fresh destination on the [configured scratch drive](../../../docs/TOOLS.md#scratch-and-caches). Check logs and exit status. Stage only your changes.
- Follow the [verification scope](../../../docs/tools/shared.md#verification-scope); repeat a check when its inputs change, it fails or evidence remains inconclusive.
- A fresh checkout or copy needs `"$(app/get-godot.sh)" --headless --path <app> --audio-driver Dummy --import` once.
- Use one interactive app per desktop. Leave studio concurrency to the queue. Never stash shared work.
- Known broken tools are listed in [docs/tools/shared.md](../../../docs/tools/shared.md#known-broken-or-stale-tools).
- Software checks are not physical validation; llvmpipe numbers are not target-hardware performance.
