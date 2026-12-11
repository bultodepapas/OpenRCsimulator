# RCV-44 — Truck cost diagnosis, 11 December 2026

The [broad baseline](../../god-test/2026-12-11-broad-baseline.md) ran both trucks with **GDScript reference physics**: the separate ground-vehicle extension was missing from those source installations. The installed aircraft kernel cannot accelerate trucks. This is a preparation limitation of that baseline, not evidence that the existing C++ evaluator is slow.

The reference session reproduces the cost without rendering or scene listeners. Installing the existing verified evaluator improves local headless throughput substantially. No production physics source change was retained. A small reference-loop experiment preserved exact outputs but did not show a gain beyond shared-host timing noise, so it was reverted.

## Attribution

The physics/session measurement inputs are committed `0cc8a9cfdaa6fc60fcd8226bbf108f915154eaa3`, using pinned Godot `4.8.beta2.official.cafc17a19` on Linux development VM `vscode-megatron`, i5-10500. The cost-tool repairs and regression cases were tested as working files identified by SHA-256 in `summary.json`, then committed in `364dad5fb`; the earlier timing probes did not use that later tool version. The relevant car/kernel sources match baseline `d73405fcd`; the separate Uranio preparation checked 596 committed files. Unrelated ray-tracing work was preserved and excluded from the car source comparison.

The synthetic practice-course benchmark measured Bisonte at **11.56 ms mean / 18.31 ms p95 per tick** before native installation, without recording. Recording measured 12.23 / 18.37 ms. At 240 Hz the wall-time interval is **4.167 ms**; the model cannot maintain real time with these tick costs.

In a separate instrumented 600-tick reference run, `Session.tick_once` accumulated 8.02 s, `_evaluate` 6.93 s and `_solve_tangent_friction` 3.81 s. These are nested inclusive times and must not be added. The profiler counted 637,508 generalized dot products and 284,722 friction-circle calls. The solver can perform 128 contact sweeps, with a 32-iteration projection for a saturated friction circle. Backend-identity checks were not a material part of this cost. Changing convergence tolerances or reducing sweep caps was rejected as an unverified numerical change.

The native airfield profile still contains substantial terrain/callback work: 29,767 road samples over its 540 ticks. GDScript profiler self time around a native call includes that call and does not isolate C++ from its reentrant road callbacks. This study does not assign a precise CPU percentage to each native/bridge subcomponent.

## Existing native evaluator control

Linux and Windows `rc-native-*` artifacts came from [CI run 48830842188](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48830842188), commit `7424e1d31`. Native/car source paths are unchanged through `0cc8a9cf`. ZIP SHA-256 values were checked against GitHub's artifact digests; `native/build.py --install-only` then verified current native source, platform/toolchain/binary receipts and the pinned godot-cpp license before installing ignored outputs under `app/native/ground_vehicle/`. Each retained historical platform parity log reports **744 checks**. The overall CI run had unrelated failures; it is not reported as a fully green CI run.

| Production-airfield session probe | Reference mean / p95 | Native mean / p95 | Mean ratio |
| --- | --- | --- | --- |
| Bisonte, straight-drive tape | 7.377 / 11.265 ms | 3.671 / 5.534 ms | 2.01× |
| Monster Car, mixed-control tape | 23.954 / 38.343 ms | 4.636 / 6.204 ms | 5.17× |

Each vehicle uses the same tape within its pair. Bisonte's complete trajectory hash remains `5fca0b17386ab69953b47cbfc58928b682c225b877497bf986a56f3638c5722e`; Monster's remains `7da6584b0478e423010776859b39252036c7c8cc2af8e9c267679980a59ea1c6`. Monster also passes checkpoint restoration, official replay and complete trajectory replay. These observed hashes are stronger than a same-build self-replay alone; they do not establish calibrated tire/vehicle physics.

These are single-cycle, shared-host VM timings, not repeat-qualified hardware results. Other work appeared during the investigation. The tiny loop experiment's untouched control varied by about ±18%, while its candidate median improved only about 1.5%; no speedup is claimed for that rejected patch. The large native/reference differences above are descriptive controls, not GPU FPS predictions. Native Bisonte p95 and Monster mean/p95 still exceed 4.167 ms in these measurements. The 500 µs target remains open.

## Cost-tool repair and checks

[`bench_runtime.gd`](../../../../research/rc-monster-truck/bench_runtime.gd) now accepts either exact vehicle ID and optional `--require-native`. It reports the composite solver and the body backend separately, checks arming/resume/recording start and all 300 accepted ticks, and names its synthetic practice-course scope. Its no-argument `measure()` source API remains compatible with the Bisonte package consumer.

An inherited measurement bug was also reproduced: `Session.tick_once` may accept a valid physical tick while interrupting an invalid recording sample, so the old tool could label an interrupted run as recording-enabled. A disposable subclass rejects recording sample tick 3 without rejecting the physical tick. The regression first failed because the tool returned success; the repaired tool refuses the run unless recording remains active with the initial sample and all 300 tick samples (**301 samples**). The simulation/recording implementation itself was not modified.

Five installed-native suites pass: vehicle dynamics **55**, passivity **30**, Bisonte session **183**, nitro session **41**, shared-kernel ground adapter **23** — **332 checks, zero failures**. The cost-tool's **12 cases** cover interrupted recording, unknown/repeated/conflicting/empty options, both vehicle IDs, the no-argument CLI, the zero-argument source package-consumer call and native-required refusal with an explicit reference override. Expected negative exits are checked separately from engine diagnostics. Actual exported-package execution, full CI and rendered acceptance were not performed.

## GPU control and remaining work

The prepared Uranio control requests the original 1080p Automatic/Medium/100% Forward+/Vulkan profile, uncapped FPS and VSync off, with native required for both eight-second drive/brake scenarios. Another ray-tracing campaign repeatedly resumed between free-process checks and did not share the reservation lock. Admission refused the control before any owned Godot launch. **Zero new Uranio cases ran and no extension was installed into its target copy.** Its owner/guard closed cleanly with an empty cgroup, no trip and CT603 left running as found. No foreign process, source or service was stopped or changed.

The improvement is installed in the local development checkout; the old Megatron/Uranio baseline snapshots remain unchanged. A coordinated target window is required to stage the native evaluator into a fresh target source and measure whole-app frame times and simulation pace. Do not substitute VM tick timings for that evidence. Reference-only platforms still bear the measured reference cost. Native/reference checkpoint identities remain distinct under the existing guards.

Next optimization should use an exclusive paired native run to distinguish road sampling/bridge cost from the contact solve, including braking, combined slip, water and obstacle cases. Keep the 240 Hz clock, solver caps and numerical contracts intact.

## Evidence and reproduction

[summary.json](summary.json) retains the native platform identities, both timing pairs, matched trajectory hashes, runtime check results and the blocked target receipt. Local raw evidence is `tmp/rcv-perf-20261211b/`; target-admission evidence is `tmp/uranio-car-native-20261211/` and `/srv/openrc/car-native-d73405fcd-20261211` in CT603. The original baseline and rejected attempts are retained. Benchmark timing claims require the stated engine/backend/source and comparable host load.

Use the [operating cost check](../../../../research/rc-monster-truck/README.md#cost-and-backend-check) and [native installation guide](../../../../research/rc-monster-truck/native/README.md). For the local airfield comparison, run `performance-r2/bench_active_session.gd` and `monster-car-2/rcv37/bench_session.gd` through the checked runner, each with a fresh absolute `--output=<file.json>`, before and after verified installation. Retain source/backend identities and inspect complete trajectories and replay fields. On enrolled hosts first obtain the applicable exclusive benchmark admission; the independent checked-job preset does not accept arbitrary script options.
