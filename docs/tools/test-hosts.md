# Choose a test or build host

Match the required OS, GPU and display first. For portable work, choose an available compatible host from the first four rows. If a specific machine is required, wait for it or report the blocker. The limits below also apply when your shell is already on the machine.

| Machine | Hardware and OS | Use it for | Pool ID |
| --- | --- | --- | --- |
| **DEVIL** | Windows · RTX 3090 | Primary Windows builds, packages, tests and NVIDIA benchmarks. Follow the [Windows storage rules](../TOOLS.md#scratch-and-caches). | `windows` |
| **Uranio** | Linux · RTX 3060 Ti, 8 GiB | Linux builds, NVIDIA rendering, ray tracing and benchmarks. The GPU is shared. Check competing load and record it with results. | Use the GPU guest below |
| **Primis** | Linux · Intel UHD 630 | Low-end coverage, headless checks and [1080p Vulkan or OpenGL checks](primis-testlab.md). Use a separate performance run for timing. | `primis` |
| **Ángela** | macOS · M1 MacBook Air, 8 GiB | First choice for native Apple builds, tests, visible sessions, Metal profiling and M1 benchmarks. | `angela` |
| **Megatrón** | Linux development VM | **Last resort for light checks only.** Short unit tests and smoke checks are fine. Heavy load can freeze the host. No benchmarks, stress tests, full suites or heavy builds, even in another guest. | `linux` |
| **Ángel** | macOS · M1 MacBook Air, 8 GiB, modified cooling | **Owner's VS Code Remote SSH workstation.** Ask first when other suitable hosts are busy. Keep approved background tests or small builds off the owner's screen. | `angel` |

## Using Ángel

Give the task, estimated time including setup, and desktop impact. Wait for approval unless the owner already authorized that job.

> Ángela is busy. May I run the M1 smoke test on Ángel for about 10 minutes in the background? It won't open a window or take focus.

Use a separate workspace. Leave the owner's editor, checkout, display settings and active session alone. A background check does not authorize a visible run. Use Ángela for work that needs the screen unless the owner explicitly arranges a session on Ángel.

Both Macs are the same model. Ángel's thermal modification may let it sustain higher performance than Ángela. Record which Mac ran the test and compare baseline and candidate on the **same physical Mac**.

## Parallel work and turns

One agent can drive several machines. Use the [skill for the task](../../AGENTS.md#tools) and give each run one owner from launch through cleanup.

1. **Check existing work.** Inspect `sim_fleet` and, when earlier work may overlap, `sim_test_list` and assigned [subagent tasks](../SUBAGENTS.md#track-delegated-work-through-closure). Check the target for other agents' jobs, builds, reservations and shared GPU load outside the pool. An idle report is a snapshot. Confirm admission before starting.
2. **Use one machine** for a short check, a dependent sequence or a shared device. Count transfer, imports and setup when deciding whether another host saves time.
3. **Split independent work** across free, eligible machines. For example, build the Windows package on DEVIL while Ángela runs a Mac check. For independent scripts, send [one batch with a host per job](../../tools/testqueue/README.md#mcp-checked-batches). Keep the source stable until `source_frozen` and isolate each job's writable files, profile and output. Never race duplicate submissions.
4. **Wait efficiently.** Prefer completion notifications or a bounded wait. Keep one status request in flight per batch and respect the next probe time. While waiting, advance unrelated work elsewhere. Read compact summaries first. Fetch logs only for failures, blockers or required evidence. A wait timeout leaves ownership unchanged. Reconcile uncertain work before retrying.

### Benchmark turns

- For a fleet run, track one line per target with host, owner, workload, job ID, state and result path. Keep private handles out of reports. Start independent targets as they become free. Keep each complete comparison on one physical machine.
- **Managed hosts.** Submit once through the supported adapter. The [local queue](../../tools/testqueue/README.md#parallel-and-exclusive-admission) orders eligible jobs by arrival and protects an eligible exclusive waiter. Follow the same ticket through teardown. The [managed GOD TEST adapter](../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission) is Windows-local. If an enrolled target lacks a suitable adapter, report that blocker and keep admission in force.
- **Standalone hosts.** Use existing bookings. Otherwise have one coordinator order ready requests by arrival per shared device, including requests from helpers. Record the current owner and next request. Confirm release and recheck occupancy before handing over. Resolve unclear ownership before launching. The checked pool cannot reserve a standalone benchmark.
- **Busy targets.** Keep the original place in line. Wait for the active owner, even when all other targets have finished. Never stop another session or ask the user to close it for speed. Distinguish a busy target from a failed service or an unknown attempt that needs reconciliation.
- Keep builds, transfers, imports and other tests off the measured hardware during timing. Confirm cleanup before handing it on. Finish every requested target or identify the specific blocker for each missing result. A busy host stays pending.

## Dispatch and SSH

1. Without MCP, run `python tools/testqueue/testctl.py pool hosts` on the Windows coordinator. For local managed jobs, use [`testctl.py list --json`](../../tools/testqueue/README.md#jobs-and-session-ownership).
2. Use the [test pool](../../tools/testqueue/README.md#mcp-checked-batches) when configured. Set both `platform` and `host` if automatic placement could reach a restricted machine. For example, use `"platform":"darwin","host":"angela"` for Ángela or `"platform":"linux","host":"primis"` for Primis. The [CLI batch manifest](../../tools/testqueue/README.md#cli-checked-batches) accepts a per-job `host`. Plain `pool run` cannot pin one.
3. For [native builds](../TOOLS.md#native-performance-experiments), [interactive sessions](../../tools/debug/README.md#quick-start) and [benchmarks](../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission), use the dedicated procedures. Keep the owning handle through teardown on enrolled hosts. SSH access never bypasses admission.

| From | Destination | Configured route |
| --- | --- | --- |
| Linux development VM | Windows | `ssh openrc-devil` |
| Windows or Linux development VM | [M1 Macs](macos-m1.md#select-the-mac-first) | `ssh openrc-m1-angela` or `ssh openrc-m1-angel`. The short alias `openrc-m1` goes to **Ángel**. |
| Windows | [Megatrón development VM](linux-ssh.md) | `ssh openrc-linux` (also `vscode-megatron`) |
| Windows | [Primis test container](primis-testlab.md) | `ssh openrc-primis` via the configured jump account |
| Linux development VM | [Uranio GPU container](linux-ssh.md) | `ssh uranio-pve` reaches the parent node. Follow the private HomeLab runbook to enter CT 603. Run only inside the verified RTX 3060 Ti guest. |

Aliases are client-specific. Inspect the local configuration with `ssh -G openrc-m1-angela`, substituting the intended alias. Verify the destination after login with `hostname` and the workload's device check. Keep host-key checking enabled and credentials outside Git.
