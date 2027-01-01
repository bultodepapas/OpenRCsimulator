# Choose a test or build host

- **A quick focused check** can run where you are, through the [checked runner](shared.md#one-godot-script). It handles queue admission on shared hosts.
- **Anything heavier** goes to a suitable free machine from the table. Match the required OS, GPU and display first.
- If only one machine fits and it is busy, wait for it or report the blocker.

| Machine | Hardware and OS | Use it for | Pool ID |
| --- | --- | --- | --- |
| **DEVIL** | Windows · RTX 3090 | Primary Windows builds, packages, tests, NVIDIA benchmarks and heavy Blender work. Follow the [Windows storage rules](../TOOLS.md#scratch-and-caches). | `windows` |
| **Uranio** | Linux · RTX 3060 Ti, 8 GiB | Linux builds, NVIDIA rendering, ray tracing and benchmarks. The GPU is shared. Check competing load and record it with results. | Use the GPU guest below |
| **Uranio Android** | Debian CT 616 · 4 CPUs · 14 GiB · KVM | [Trusted Android preview tests](../../tools/android/README.md#run-a-virtual-device). One disposable AVD and software graphics. Leave it stopped between sessions. | Standalone, shares the Uranio node reservation |
| **Primis** | Linux · Intel UHD 630 | Low-end coverage, headless checks and [1080p Vulkan or OpenGL checks](primis-testlab.md). Use a separate performance run for timing. | `primis` |
| **Ángela** | macOS · M1 MacBook Air, 8 GiB | First choice for native Apple builds, tests, visible sessions, Metal profiling and M1 benchmarks. | `angela` |
| **Megatrón** | Linux development VM | **Light checks only**, when a better host is not available. Short unit tests and smoke checks are fine. Heavy load can freeze the whole host, so keep benchmarks, stress tests, full suites and heavy builds off it, including its other guests. | `linux` |
| **Ángel** | macOS · M1 MacBook Air, 8 GiB, modified cooling | **Owner's VS Code Remote SSH workstation.** Ask first when other suitable hosts are busy. Keep approved background tests or small builds off the owner's screen. | `angel` |

## Using Ángel

Give the task, estimated time including setup, and desktop impact. Wait for approval unless the owner already authorized that job.

> Ángela is busy. May I run the M1 smoke test on Ángel for about 10 minutes in the background? It won't open a window or take focus.

Use a separate workspace. Leave the owner's editor, checkout, display settings and active session alone. A background check does not authorize a visible run. Use Ángela for work that needs the screen unless the owner explicitly arranges a session on Ángel.

Both Macs are the same model. Ángel's thermal modification may let it sustain higher performance than Ángela. Record which Mac ran the test and compare baseline and candidate on the **same physical Mac**.

## Parallel work and turns

1. **Look first.** Check `sim_fleet`, and `sim_test_list` if someone may already be running the same work.
2. **Split independent jobs across free machines** when it saves time after counting transfer, import and setup. Send them as [one batch](../../tools/testqueue/README.md#mcp-checked-batches). Use one machine for a short check or a dependent sequence.
3. **Keep jobs apart.** Give each its own output, profile and writable files. Leave the source unchanged until the batch reports `source_frozen`.
4. **Give each run one owner** from launch through cleanup. Wait on the original ticket. A wait timeout does not cancel the job, so check its state before launching it again.

Leave other people's sessions alone, even when they are slowing you down.

### Benchmark turns

- A benchmark needs the whole machine. Keep builds, transfers, imports and other tests off it while timing, and check for load outside the queue.
- Run a complete comparison on one physical machine. Different machines can run separate comparisons at the same time.
- **Managed hosts:** submit through the supported adapter; the [queue](../../tools/testqueue/README.md#parallel-and-exclusive-admission) orders the jobs. The [GOD TEST adapter](../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission) runs locally on Windows. If a managed host has no adapter for your workload, report that instead of bypassing its queue.
- **Standalone hosts:** the pool cannot reserve them. Agree who goes next, and confirm the machine is free before starting.
- Report every requested target as finished, still waiting, or blocked with the reason.

### Uranio Android admission

Use the [Android launcher](../../tools/android/uranio.sh) to retest a prepared package. Check competing workloads first. The launcher waits for the CT 603 pool lock if that guest is running, then the node benchmark lock. It refuses an already running CT 616. Keep both reservations through shutdown. Follow this same order for maintenance and builds in an owned session. Check available memory, temperature, storage and backups before starting. Do not run during a benchmark.

Verify `openrc-android`, use the unprivileged `openrc` account and keep tools and evidence inside CT 616. The [guest configuration](https://pve.proxmox.com/pve-docs/pct.conf.5.html) passes only the KVM device needed for CPU virtualization. Keep SSH and network ADB listeners off in the guest. Leave the GPU guest, its devices and the Proxmox host configuration alone.

## Dispatch and SSH

1. Without MCP, run `python tools/testqueue/testctl.py pool hosts` on the Windows coordinator. For local managed jobs, use [`testctl.py list --json`](../../tools/testqueue/README.md#jobs-and-session-ownership).
2. Use the [test pool](../../tools/testqueue/README.md#mcp-checked-batches) when configured. Set both `platform` and `host` when automatic placement could pick Megatrón or Ángel. For example, use `"platform":"darwin","host":"angela"` for Ángela or `"platform":"linux","host":"primis"` for Primis. The [CLI batch manifest](../../tools/testqueue/README.md#cli-checked-batches) accepts a per-job `host`. Plain `pool run` cannot pin one.
3. For [native builds](../TOOLS.md#native-performance-experiments), [interactive sessions](../../tools/debug/README.md#quick-start) and [benchmarks](../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission), use the dedicated procedures. On shared hosts keep the session handle until cleanup. SSH access does not replace queue admission.

| From | Destination | Configured route |
| --- | --- | --- |
| Linux development VM | Windows | `ssh openrc-devil` |
| Windows or Linux development VM | [M1 Macs](macos-m1.md#select-the-mac-first) | `ssh openrc-m1-angela` or `ssh openrc-m1-angel`. The short alias `openrc-m1` goes to **Ángel**. |
| Windows | [Megatrón development VM](linux-ssh.md) | `ssh openrc-linux` (also `vscode-megatron`) |
| Windows | [Primis test container](primis-testlab.md) | `ssh openrc-primis` via the configured jump account |
| Linux development VM | [Uranio GPU container](linux-ssh.md) | `ssh uranio-pve` reaches the parent node. Follow the private HomeLab runbook to enter CT 603. Run only inside the verified RTX 3060 Ti guest. |

Aliases are client-specific. Inspect the local configuration with `ssh -G openrc-m1-angela`, substituting the intended alias. Verify the destination after login with `hostname` and the workload's device check. Keep host-key checking enabled and credentials outside Git.
