# Test host crashes during ray-tracing runs — 12 December 2026

[Plan](../../plans/optional-ray-tracing.md) · [Fixture runner](../../../research/performance/raytracing/README.md) · [E4 record](VQ-RT-E4/README.md)

**What happened:** the Linux RTX 3060 Ti test host went down twice in one hour, at 12:39 and 13:21 UTC, while game captures of the ray-tracing lane ran in its test container. The whole node restarted each time, with every other guest on it. No simulator data was lost.

**Finding:** the second crash left a kernel trace. It is a kernel fault while a killed engine process released its memory, and the corrupted pointer differs from the expected one by exactly one bit. That is the signature of a memory error in the machine, not of a wrong write by software. The node has no error-correcting memory and runs mixed modules, one pair above its rated speed, and it had three unclean restarts in the four days before this work began. The engine process only made the fault visible by freeing about 2 GiB at once.

This is the lead's reading of one trace. It has not been confirmed with a memory test.

## Evidence

| Item | Value |
| --- | --- |
| Kernel message, 13:21:54 UTC | `list_del corruption. prev->next should be fffff0994f4c2bc8, but was fffff1994f4c2bc8`, then `BUG: unable to handle page fault` in `lru_gen_del_folio`, process `godot.linuxbsd.`, `Fixing recursive fault but reboot is needed!` |
| Difference between the two pointers | One bit (bit 40) |
| Call path | Fatal signal, process exit, unmapping of the process's memory, release of page-cache folios. No graphics-driver function in the trace. |
| Memory | No error correction. 8 GiB modules rated 3000 MT/s and 16 GiB modules rated 3200 MT/s, all configured at 3200 MT/s |
| Earlier unclean restarts | 6 December twice, 9 December; before this work used the host |
| First crash, 12:39:50 UTC | No kernel message was saved. It came seconds after a capture was launched, following two captures that the runner had stopped at their timeout |
| GPU temperature in the runs before each crash | 34 to 40 °C |

## What the runs were doing

- Both crashes followed the same pattern: a game capture wrote its image, then never exited, and the guarded runner ended it at its timeout.
- The process that was ended before the second crash had every thread asleep for twelve minutes, with no CPU or GPU use. That is a deadlock in the game's shutdown after a night capture. It also occurs on the official engine without ray tracing, where ending the process did not crash the host on 11 December.
- Day captures and scripted flights of the same build exited by themselves in 17 to 54 seconds.

## The shutdown deadlock

The engine's worker pool loses a wake-up while the game quits. It is upstream issue godotengine/godot#126038, open, reproduced there on 4.6.2 to 4.8-beta4; no fix is merged.

- **Cause.** At exit the pool waits until every worker reports idle. A worker reports idle only when both task queues are empty. The pool runs only a few low-priority tasks at once, 30 % of its threads and at least one, and keeps the rest queued. Workers that check while tasks are still queued go back to sleep; the one worker that then runs the queue to its end wakes nobody. The main thread waits forever in `WorkerThreadPool::exit_languages_threads()`.
- **Why night captures on Linux, most likely.** A night field compiles many light variants in the background, as low-priority tasks, up to the moment it quits. The queue had emptied before the debugger read it, so the task type was not seen directly; the game's own wait, below, measured 1.65 s of queued work on a first night run and none on later ones. The Linux host has six threads, so one such task runs at a time and two outstanding ones are enough. The Windows workstation has more threads and exits.
- **Evidence.** A hung lane process was read with a debugger on the Linux host: main thread in that wait, runlevel "before exit", six threads, one reported idle, both queues empty, every worker asleep without a pending signal. The issue's eight-line script (64 queued tasks, then quit) hangs 3 of 3 times on the official pinned engine on the development machine.
- **Engine fix, [patch 0014](../../../tools/graphics/raytracing/README.md#patches).** While the pool is in that exit state, a worker that finds both queues empty also wakes every worker that has not reported idle. On the Linux host, with the patch added to the lane: the script exits 10 of 10 times; the night capture with everything traced exits 3 of 3 times in 23 to 25 s with identical images; the known-answer fixture passes 90 of 90. The final build, without patch 0012, repeats the fixture, the feature-off identity, the bounds probe, the day capture and the night capture, and each exits by itself.
- **Game fix, for the official engine players run.** `app/render/pipeline_cache_gate.gd` leaves the tree last. It now waits there, for at most 15 s, until the low-priority tasks queued so far have started, by queueing a marker task behind them, and serves rendering-server calls meanwhile; it still keeps background cache saves off from then on. This is a mitigation: it bounds the wait and cannot repair the engine. The same script with this wait exits 3 of 3 times on the official engine, in 3.7 s. On the Linux host the official engine's night capture, which had hung the day before, exits 4 of 4 times in 17 to 20 s; the first run, with new shaders to compile, waited 1.65 s for queued tasks and the later ones 2 ms. Checks: `test_quit_teardown` 14, `test_pipeline_cache_gate` 15, `test_exit_transaction` 41.
- **Withdrawn.** Two earlier readings of the engine source blamed the pipeline-cache save and the rendering-device lock. The debugger showed no thread in that path. Patch 0012, written from that reading, is retired; it fixed nothing that was observed. The Windows night captures that "confirmed" it exit with and without it.
- A developer argument `--quit_trace` prints a timestamped line for each owner's teardown, ending with the gate's; a hang after that line is inside engine cleanup.
- Open: a quit that exceeds the 15 s limit on a slow machine can still hang on the official engine; offering patch 0014 upstream on #126038 is the owner's decision.

## Consequences

1. No run on a shared host may depend on ending a hung engine. The fixture runner now leaves such a process running and reports it.
2. The host needs a memory test and its memory set to a speed all modules are rated for. That is the owner's machine and decision.
3. Results taken on this host before the crashes stand: they are images and timings from runs that completed, checked against the known-answer fixture and the feature-off capture on the same build.
4. The flight cost of the full lane, with the engine-owned scene, the static world, MultiMesh casters and all terms, was measured on the Windows RTX 3090 instead ([X1](VQ-RT-X1/README.md)). It has not run on this host.
5. The container was restarted the same afternoon without disturbing the node, the lane rebuilt, and the checks above repeated. The host is back in use as the second machine, for lighter runs.
