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

## Consequences

1. The shutdown deadlock after night captures is a defect of the game and is being fixed separately. Until then no run on a shared host may depend on ending a hung engine.
2. The host needs a memory test and its memory set to a speed all modules are rated for. That is the owner's machine and decision.
3. Results taken on this host before the crashes stand: they are images and timings from runs that completed, checked against the known-answer fixture and the feature-off capture on the same build.
4. The flight cost of the full lane, with the engine-owned scene, the static world, MultiMesh casters and all terms, was queued behind the second capture batch and has not run.
