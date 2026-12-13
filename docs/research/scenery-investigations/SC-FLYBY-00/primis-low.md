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
