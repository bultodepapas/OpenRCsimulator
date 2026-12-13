# VQ-RTL-E2b · Flag handoff

[Plan](../../../plans/ray-traced-realism.md#2a-preserve-behaviour-during-the-port) · [Windows results](flag.json)

`--rt_flag=native` requests the [native flag predictor](../../../../research/performance/raytracing/realism/e2-cloth.patch) for Full whole-field captures. The main thread still owns the nodes. It submits one set of transforms after validating all eight outputs. A missing method, malformed batch or nonfinite transform selects the script calculation on the same grid. The observer switch takes precedence. A frozen grid issues no second batch. Keep the windsock and normal flights on their existing paths.

Run [motion proxies](../../../../app/tests/test_rt_motion_proxies.gd) on the complete experimental editor. The RTX 3090 passed 44 checks including 256 changing flag grids and rotations. All 2,048 transforms matched exactly. The partial response triggered one fallback. Aggregate script and native times over these calls were 2,334 and 2,071 µs. This short fixture cannot establish a flight speedup.

Run the [Club comparison](../../../../research/performance/raytracing/realism/README.md#paired-gpu-cost) as an ordinary 1080p capture at 21:00 with the Stik at 5 m, elevation 20°, `--rt=full --rt_quality=high --rt_realism=combined --rt_profile=on`. Repeat with `--rt_flag=native`. The PNGs matched exactly and the native arm reported one batch without fallback. Live CPU qualification, Home navigation and wider scene ownership remain open.
