---
name: openrc-tools
description: Select and run OpenRC repository checks for GDScript, physics, graphics, generated assets and CI. Use for headless traces, flight-test cards, captures, compiler diagnostics or choosing a verification tool.
---

# Which OpenRC tool?

Check [host selection and restrictions](../../../docs/tools/test-hosts.md) before dispatch.
On enrolled shared hosts follow [host admission](../../../tools/testqueue/README.md).
Retain the owning session handle through teardown; a port alone is insufficient.

Use the [tool index](../../../docs/tools/README.md) to find the owning check. For a vehicle campaign or saved God Test report, use [openrc-godtest](../openrc-godtest/SKILL.md). For interactive inspection through the debug bridge, use [openrc-debug](../openrc-debug/SKILL.md).

For compatible independent headless GDScript checks, use `sim_test_run` by default: it launches
and waits (`wait_s`, default 60) for the compact result in one call; repeat it with the returned
`request_id` while tests still run. `sim_fleet` shows which hosts are online, idle or busy and why.
For long detached batches use `sim_test_launch` with a stable client-chosen `request_id`.
Both take a `jobs` array; each job requires `script`
and accepts `require` (literal completion markers), `timeout`, `platform` and `host`.
Optional `source` selects another checkout.
For headless jobs, omitting `platform` uses the reviewed routing registry or falls back to the caller's OS.
Use `any` only for reviewed portable checks. Pin `host` if placement could reach a restricted machine.
The launch is nonblocking and its detached supervisor survives the client. Keep the
candidate stable until `sim_test_status(request_id)` reports `source_frozen: true`.
Status shows cached progress and automatically collected artifacts; inspect the final
outcomes and evidence, since an accepted ticket is not a pass.
`sim_test_recover(request_id)` resumes the same snapshot, IDs and hosts without rerunning
failed or uncertain attempts. If MCP is unavailable, use a
[CLI batch manifest](../../../tools/testqueue/README.md#cli-checked-batches) for host pins.
Otherwise `testctl.py pool run --platform <os>` selects an OS and defaults to `any` if omitted.
Benchmarks, composite suites and interactive sessions use their existing tools; Linux GPU-rendered checks use the pool (below).

Most-used commands (repository root, Bash):

| Task | Command |
| --- | --- |
| Independent headless tests | `sim_test_run` with one job per script (or `sim_test_launch` + `sim_test_status`); `sim_fleet` for hosts |
| Linux check rendered on a real GPU (Intel UHD 630, 1080p, Wayland) | `sim_test_run` job with `"platform":"linux","rendering_driver":"vulkan"` (or `opengl3`); runs on host `primis`, [guide](../../../docs/tools/primis-testlab.md) |
| Full local app verification for broad changes or release preparation (40+ min); CI runs it as a required gate | `app/test.sh` (on a stable snapshot when other sessions edit the tree) |
| Headless flight trace | `"$(app/get-godot.sh)" --headless --path app -- --trace=tmp/t.csv --t=3 --aircraft=<id>` |
| Handling change: before/after | `python3 research/flight-test/run.py --out tmp/ft-base --aircraft <id> --only trim_sweep,vmax,roll_rate`, then `compare.py` |
| GDScript compiler warnings | `python3 tools/debug/gdscript_warnings.py --files 'area/*.gd'` |
| Visual change during development | the affected [area checker or capture](../../../docs/tools/graphics.md#area-capture-checkers); CI runs `app/capture.sh` |

Rules that save hours:

- For tools that create run directories, use a fresh destination on the [configured scratch drive](../../../docs/TOOLS.md#scratch-and-caches). Check the engine log alongside the exit code.
- Follow the [verification scope](../../../docs/tools/shared.md#verification-scope); repeat a check when its inputs change, it fails or evidence remains inconclusive.
- A fresh checkout or copy needs `"$(app/get-godot.sh)" --headless --path <app> --audio-driver Dummy --import` once.
- Other agents may share this machine: one rendered app at a time; never `git stash`; stage only your own paths.
- Known broken tools are listed in [docs/tools/shared.md](../../../docs/tools/shared.md#known-broken-or-stale-tools).
- Software checks are not physical validation; llvmpipe numbers are not target-hardware performance.
