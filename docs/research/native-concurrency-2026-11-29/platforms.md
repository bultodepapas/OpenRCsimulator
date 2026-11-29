# Platform adaptations and profiling procedures

These are follow-up procedures for PT-MC-00/PT-MC-06. No macOS or Windows target capture was executed in this investigation. Current Linux executions are the isolated diagnostics described in the [evidence report](README.md), not a native package, GPU or physical-display qualification. The [matrix](benchmark-matrix.md) owns fixed workloads and acceptance.

## Shared execution budget

Leave shipped worker settings unchanged initially. Inventory all engine/render/audio/application threads and child processes. For a new optional interactive job, start with one active job and at most one coalescible pending request; admission spans all outstanding application groups. Compare the exact detached inline computation before one-worker offload, then two workers. Four or more requires measured headroom and better complete-workload tails. Do not turn a local group cap into a global pool configuration change.

The pinned Godot pool supplies native callbacks and group indexing. It does not reserve CPU cores. Its high-priority flag bypasses low-priority admission but appends to the ready list; it is neither preemption nor OS QoS. The renderer's culling jobs use the same pool and wait for completion. Preserve existing skyline priority in the baseline and instrument contention before changing it. See [pinned pool](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/object/worker_thread_pool.cpp) and [pinned culling](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_scene_cull.cpp#L3466-L3482).

Use named threads and job IDs, predicate-based waits, bounded ownership and short nonblocking publication. Measure wakeup and queue delay as well as compute. Never change a borrowed pool worker's lasting QoS/affinity/FP environment without a documented restoration contract.

## macOS and Apple Silicon

**Default policy.** Let the operating system schedule performance and efficiency cores. Express urgency only for a specific owned work class whose deadline is known. Speculative asset/trim work, required first-input work and audio refill have different deadlines. A small CPU-count formula cannot guarantee P-core placement or protect the GPU on unified memory. Avoid spinning: it consumes energy and may obstruct the very dependency that should wake the worker.

Record arm64 versus Rosetta/Intel, exact OS, hardware, AC/battery and thermal state. Record source or signed bundle identity, admission marker, actual backend and qualifying domain; a source build's native eligibility does not prove a delivered package selected it. The main-line documentation refresh at `9b6f436` explicitly leaves NK-8c endpoint-wash M1 parity open.

Use installed Instruments templates (discover with `xcrun xctrace list templates`) for Time Profiler, scheduling/System Trace and Metal/Game Performance as supported. Capture sampled hot code, runnable/wait time, main-thread waits, GPU command execution, drawable acquire/present and memory pressure. Run a separate low-overhead control. Thread Performance Checker can expose priority inversion and main-thread work but does not establish a performance gain. CPU-counter and processor-trace availability depends on the actual SoC/toolchain.

For Retina record logical window points, backing/drawable pixels, physical panel/output, internal 3D resolution and reconstruction output. The November 28 M1 tour's 2880×1800 backing image was downsampled to 2560×1600; that is distinct from a physical-native-pixel campaign. Obtain actual presentation feedback such as drawable presented time where accessible. Present requests, CPU post-draw callbacks and physical photons remain distinct observables.

Metal permits independently recorded command buffers and specific parallel render encoders. Godot owns the rendering device, queue and resources. Those Metal mechanisms are not an entry point for arbitrary application workers to mutate Godot's command buffers. First identify CPU encoding as the bottleneck; a GPU-bound flight needs GPU pass evidence and the owning visual-quality plan.

Sources: [Apple Silicon tuning](https://developer.apple.com/documentation/apple-silicon/tuning-your-code-s-performance-for-apple-silicon/), [QoS](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/PrioritizeWorkAtTheTaskLevel.html), [performance checker](https://developer.apple.com/documentation/xcode/diagnosing-performance-issues-early), [Metal Instruments](https://developer.apple.com/documentation/xcode/analyzing-the-performance-of-your-metal-app), [presented time](https://developer.apple.com/documentation/metal/mtldrawable/presentedtime), [Metal command model](https://developer.apple.com/library/archive/documentation/Miscellaneous/Conceptual/MetalProgrammingGuide/Cmd-Submiss/Cmd-Submiss.html).

## Linux

**Default policy.** Start with ordinary scheduling, no hard affinity and no real-time class. Inventory each relevant TID's effective affinity; unique SMT sibling groups, sockets, NUMA nodes and hybrid capacity where exported; then resolve the target process's cgroup from its own mount and cgroup namespaces. Visible allowed CPU IDs are eligibility, not dedicated capacity.

For cgroup v2 inspect effective cpus/mems, visible ancestors' cpu.max, cpu.stat, cpu.pressure and memory limits; v1/hybrid has separate controller paths. Quota/period bounds CPU-seconds per wall-second, while cpu.weight is a competitive share. Hidden parent quota or shared siblings can invalidate a naive worker count. A leaf value of max is insufficient. If topology or enclosing quotas are unavailable, retain that uncertainty.

The following are bounded diagnostic examples for an admitted workload with counters authorized by the host. Populate PID and TIDS from its receipt. Profile one question per pass; preserve tool version, symbols, lost events and unsupported counters.

```sh
uname -a
perf --version
lscpu -e=CPU,CORE,SOCKET,NODE,ONLINE
cat /proc/"$PID"/cgroup
cat /proc/"$PID"/mountinfo
ps -L -p "$PID" -o tid,comm,cls,ni,psr,pcpu
taskset -apc "$PID"
perf stat -p "$PID" -e task-clock,context-switches,cpu-migrations,page-faults -- sleep 15
perf stat -p "$PID" -e cycles,instructions,cache-misses -- sleep 15
perf sched record -o sched.data -- sleep 15
perf sched timehist -i sched.data --tid "$TIDS" --wakeups --migrations
```

The scheduler capture is system-wide; use it only where that scope is permitted and needed to retain wakers, otherwise use supported process-scoped tracing and disclose missing wake attribution. The taskset command above reads masks. Production affinity is a separate experiment.

perf c2c plus symbols/layout can attribute cache-line sharing where supported. Distinguish true sharing from unrelated fields before padding. perf lock reports kernel lock contention; add application mutex wait/hold spans and futex observations for user-space synchronization. Neither kernel-lock counts nor futex counts capture every C++ lock operation. Do not lower host security settings to obtain counters.

Record actual GPU/DRM device, driver, compositor and audio route. The pinned app's hardware sampler lacks an Intel utilization provider. Where exported, per-client DRM fdinfo can report engine counters: deduplicate client/device identities, retain units and scope, and compute interval deltas. A device-wide busy number includes other clients. Direct rendering in a container and virtual output cannot certify monitor delivery. A historical ALSA-null spinning audio path is a reminder to distinguish real audio from Dummy.

For display cadence, use compositor presentation feedback when exposed and record its clock domain, output and presented/discarded outcome. For a supported Vulkan swapchain, VK_GOOGLE_display_timing supplies presentID-matched desired, actual and earliest presentation times; verify extension availability. When feedback is absent, retain the app-loop proxy and mark displayed cadence unmeasured, or use an independent external capture. DRM engine-busy time does not supply presentation timestamps. [Vulkan timing specification](https://docs.vulkan.org/refpages/latest/refpages/source/VkPastPresentationTimingGOOGLE.html).

Consider NUMA first-touch and per-worker private storage only on verified multi-node hardware with an attributed remote-access problem. Measure page residency, migrations, bandwidth, tails and memory. io_uring is a candidate only after storage wait, concurrency and durability needs justify a native platform path; preserve buffered fallback, completion/buffer lifetime and errors. SQPOLL itself consumes scheduling capacity.

Sources: [cgroup v2](https://docs.kernel.org/admin-guide/cgroup-v2.html), [affinity](https://man7.org/linux/man-pages/man2/sched_setaffinity.2.html), [Perfetto scheduling](https://perfetto.dev/docs/data-sources/cpu-scheduling), [perf security](https://docs.kernel.org/admin-guide/perf-security.html), [false sharing](https://www.kernel.org/doc/html/latest/kernel-hacking/false-sharing.html), [NUMA policy](https://www.kernel.org/doc/html/latest/admin-guide/mm/numa_memory_policy.html), [DRM usage stats](https://docs.kernel.org/gpu/drm-usage-stats.html), [io_uring](https://man7.org/linux/man-pages/man7/io_uring.7.html).

## Windows

**Default policy.** Keep normal process priority. Inventory CPU Sets/topology, SMT, core efficiency class, NUMA and processor groups with current APIs. Windows 11 normally spans processor groups on large systems; a legacy mask or explicit group-affinity call can restrict that behavior. CPU Sets provide soft placement subject to other affinity constraints. Do not hard-pin engine, render, audio or driver work merely to increase an application's utilization.

Use WPR/WPA CPU sampled stacks plus precise context-switch/ready-thread data. For the frame that initiates a stall distinguish running with useful compute, blocked on a dependency, and ready but not scheduled. Follow readier/wait stacks; inspect file I/O, GPU, DPC/ISR and power only where implicated. Match symbols, versions and actual PIDs. Direct ETL, symbol cache and bulk artifacts to the host's designated data volume.

Pair app frame/tick events with ETW QPC through documented start/end anchors and uncertainty. PresentMon's submission intervals and displayed-image intervals answer different questions; retain runtime/presentation mode, dropped frames, swapchain and display observations. Vulkan/OpenGL have reduced CPU-pacing instrumentation, and HAGS can affect GPU metrics. A zero unsupported field is unknown. GPUView can connect command queues and compositor activity. None of these measures physical radio-to-photon without an external synchronized method.

Trial per-thread EcoQoS only for discretionary work after measuring contention, including queue age and completion lag. Multimedia task scheduling applies to specific audio responsibilities and service budgets; verify the existing backend before considering it. Raising everything to HIGH/REALTIME can starve dependencies. Timer-resolution changes do not improve QPC precision or guarantee the 240 Hz tick deadline.

IOCP matters for many overlapped operations, not automatically for two ordered chunks. Native OVERLAPPED state and buffers live through completion/cancellation; completion order is not application commit order. A process helper requires launch-to-ready, bounded framing, validation, crash handling and reap. Job Objects can contain process trees when their assignment/inheritance policy is correct. Include helper memory/commit and all CPU, and keep authoritative per-tick IPC out of the initial plan.

Sources: [CPU Sets](https://learn.microsoft.com/en-us/windows/win32/procthread/cpu-sets), [processor groups](https://learn.microsoft.com/en-us/windows/win32/procthread/processor-groups), [QoS](https://learn.microsoft.com/en-us/windows/win32/procthread/quality-of-service), [WPR profiles](https://learn.microsoft.com/en-us/windows-hardware/test/wpt/built-in-recording-profiles), [WPA wait analysis](https://learn.microsoft.com/en-us/troubleshoot/windows-server/support-tools/support-tools-xperf-wpa-wpr), [QPC](https://learn.microsoft.com/en-us/windows/win32/sysinfo/acquiring-high-resolution-time-stamps), [PresentMon](https://github.com/GameTechDev/PresentMon), [GPUView](https://learn.microsoft.com/en-us/windows-hardware/drivers/display/using-gpuview), [IOCP](https://learn.microsoft.com/en-us/windows/win32/fileio/i-o-completion-ports), [Job Objects](https://learn.microsoft.com/en-us/windows/win32/procthread/job-objects).

## Floating point, memory and API fallback

Keep project-native compiler/FP options and target-specific scalar math. Verify the worker's rounding/FPCR/MXCSR controls; an x86 result does not validate ARM64 memory ordering or NaN behavior. The current kernel owns mutable tick caches, ground anchors and reusable buffers. Allocate private evolving state and scratch per independent trial.

Use contiguous disjoint output ranges and local counters, merge once in original order, and measure cache-line sharing before padding. Intel's documented line-size guidance is not a universal Apple cache-line constant. A 64-byte-aligned diagnostic counter is not a production cross-platform layout decision. Wider worker-local scratch also multiplies peak memory and cache pressure.

Retain supported portable paths when OS counters, async-I/O operations, topology or presentation feedback are unavailable. No API's availability, algorithmic bound or engine precedent supplies an OpenRC speedup without a matched experiment.
