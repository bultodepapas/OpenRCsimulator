# SR-71 on Primis at Low detail

**13 December 2026 · SC-FLYBY S4.** Keep automatic encounters disabled on the Low preset. The development study can still exercise the 752-triangle aircraft. The visible mesh takes one draw. Installing the current traffic presenter and processing the active event are the more important costs on this machine. [Development plan and proposed per-event budgets](../../../plans/ambient-flyby.md#s4--keep-the-cost-bounded) · [Measurement receipts](primis-low.json)

## Test conditions

Frozen source `fb3fcd5faab8df8a44397694cf0640004a14759d`, pinned Godot 4.8 beta 2, Linux, Intel i5-9500T and UHD 630, Mesa 25.0.7, OpenGL Compatibility under Weston/Xwayland. Rendered samples have a 1920 × 1080 output with 1440 × 810 bilinear 3D rendering, VSync and MSAA disabled. The tests use the existing stock Club from that revision. Later Club scenery and physical panel presentation require separate measurements.

## Cold load and idle residency

Four fresh editor processes ran in OFF/ON/ON/OFF order. After 90 frames with just a camera and light, ON loaded the production `passes.gd` and called `setup(primary_layer, false)`. OFF took the same checkpoints without installing it. All remained hidden for another 90 frames. Both ON processes added 3,171,264 bytes of Godot-tracked static memory, against 216 bytes in each control. The resulting incremental **3.02 MiB** exceeds the proposed 0.5 MiB allowance for a cold installation. The rendering server also reported 192,484 additional buffer bytes and zero additional texture bytes. These counters can overlap on an integrated GPU. Whole-process RSS and physical GPU allocations have different accounting.

Loading the script and dependencies took 18.3–18.5 ms. Creating the presenter and its meshes took another 7.2–7.3 ms. This is roughly 26 ms at setup with warm filesystem caches. The module also creates the hidden twinjet, ice, meteor and disc and preloads the pressure clip. This cost applies when the whole module is absent beforehand. An already installed traffic system would need its own incremental test. [Presenter ownership](../../../../app/scenery/ambient/passes.gd)

## Isolated geometry

The production Low mesh was banked at the reference route midpoint, 380 m north and 115 m high. The test toggled visibility on a resident mesh for six adjacent ON/OFF pairs, alternating which came first. Each block settled for 24 frames and sampled 90 uncapped frames. Every visible block drew one surface and 752 triangles. Every hidden block drew zero. Across pairs, the median change in the wall-frame p95 was +0.075 ms. The median change in the reported viewport GPU p95 was +0.085 ms, with individual paired differences from −0.136 to +0.283 ms. That spread and Godot's delayed GPU readings leave the proposed +0.05 ms allowance unresolved. This steady-state test excludes first draw, Club scenery and the audio mixer.

## Flight CPU and audio

Two separate checked runs exercised the native Club flight with the existing [integrated crossing check](../../../../app/tests/check_blackbird_flight.gd) at 30 fixed updates per second on Primis with headless rendering. A disposable instrumentation copy timed the complete presenter call, including its native accept/evaluate work, and accumulated accepted-tick callback time by frame. Each run supplied 96 active and 40 ordinary idle frames. The manual fast-forward interval was excluded. The p95 for the sum of both timed sections was **0.097 ms** on seed 1 and **0.068 ms** on seed 3221225481 during the event, versus **0.020 and 0.028 ms** while idle. The presenter alone accounted for 0.083 and 0.055 ms p95 during the event. These direct timings include timer overhead and exceed the 0.020 ms CPU target in this build. They do not measure the GPU, signal dispatch outside the callbacks or audio mixing.

Both flights used the native kernel and emitted one pressure cue on the Environment bus within the first eligible frame. Dummy audio verifies dispatch. Speaker latency and the incremental cost of an actual device mixer remain open.

## Rendered Club crossing

The paired flights started a native Ugly Stik on the stock runway in clear, calm daylight. The fixed pilot view used azimuth 0°, elevation 1.203°, eye height 1.7 m and no autozoom. Both arms used Low scenery, the same audio and failure seeds, and `--mountain-rainbow=off`. ON added `--ambient-study=blackbird --ambient-seed=1`. The control had no traffic presenter. The GPU drew the Club in both arms.

The full Club initially reached the host's memory or 80 °C thermal guard, including with the effect disabled. These interrupted loads yielded no paired throughput result. The completed comparison used a 30 FPS cap, two available CPU cores, and temperature-paced loading. After the first rendered frames it advanced the uneventful lead-in to tick 2290 in both arms. Loading controls ended there. The event then ran on the normal simulation clock, with regular camera, drawing and mixer updates. The statistics use only intervals with both ends inside ticks 2496–3263. This measures frame pacing through the pass under a cap. Uncapped performance, actual integrated-GPU physical residency and the current Club with later scenery additions remain open.

| Run order | Mean FPS | Frame p95 | Longest frame | Viewport GPU p95 |
| --- | ---: | ---: | ---: | ---: |
| 1 · ON | 29.99 | 33.73 ms | **69.30 ms** | 19.56 ms |
| 2 · OFF | 30.00 | 33.57 ms | 35.94 ms | 19.46 ms |
| 3 · OFF | 30.00 | 33.59 ms | 34.29 ms | 19.47 ms |
| 4 · ON | 30.00 | 33.88 ms | **67.35 ms** | 19.40 ms |

Each run contained 95 measured event intervals and one viewport draw advancement per interval. Each ON run showed the aircraft for 50 frames and triggered one Environment voice. Both long frames ended at tick 2698, immediately after first visibility at tick 2686 and well before pressure arrival at tick 3036. Each control stayed below 36 ms. The timing identifies first appearance as the point to investigate; it does not isolate driver compilation from other first-draw work. The small, opposite-signed GPU p95 differences do not resolve the incremental GPU budget.

The median scene counts rose from 139 to 140 draws and from 190,075 to 190,827 triangles. Median Godot-tracked static memory during the event rose by about 0.55 MiB in both pairs on the loaded Club. Texture counters matched. Sampled peak process RSS was 1,073–1,075 MiB in the controls and 1,082 MiB with the study enabled; these are process-wide peaks. The loaded-flight delta and the isolated cold installation answer different questions.

Prioritize a dedicated Blackbird load path and first-draw warm-up before considering an automatic Low encounter. Retest the first visible frames as well as the CPU and residency budgets on the updated Club.
