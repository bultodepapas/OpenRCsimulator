# LU-27 water impact after the splash expires

The [optimization review](../../optimization-roi-review-2026-12-04.md#ranked-queue) lists expired splash updates under row 17, R2-PERF-01. The water effect reaches its final phase at 3.2 s. That update still publishes the final material clocks and retires the meshes. Subsequent frames keep applying the sunk aircraft pose because Main writes the aircraft transform before the crash director runs.

## Functional checks

On Linux, the [original audit probe](https://github.com/bultodepapas/OpenRCsimulator/blob/cf8b1242cd5aa4cb0cdc47f0c774e4edc55a9172/research/swarm-systems-audit-2026-11-28/probes/water_after_expiry.gd) drove 60 ordinary and 60 held Main callbacks after a synthetic water impact. In **each** condition, splash synchronizations fell from 60 to zero, droplet-hide calls from 960 to zero, and material-clock calls from 180 to zero. Both variants reapplied the sunk pose 60 times, kept all splash meshes hidden and retained the same effect checkpoint across the 60 frames.

The candidate on `dc3caa488` and the integrated commit `2c43ad1db` each passed 45 effect checks, 22 director checks and 18 paired-checkpoint checks. They cover the update crossing expiry, Main overwriting the aircraft pose, pause/resume, a second impact, and restoring active or expired effects without replaying the splash sound. The installed native receipt on this checkout refused the changed `app/sim/environment.gd`, so the Main integration checks used reference physics. [Effect](../../../../app/tests/test_water_effects.gd) · [Director](../../../../app/tests/test_water_director.gd) · [Checkpoint](../../../../app/tests/test_water_checkpoint.gd)

## Native CPU comparison

The [timing probe](../../../../research/performance/water_aftermath_probe.gd) starts the Stik above the stock lake using the [lake-entry fixture](../../../../app/tests/capture_lake_entry.gd). Neutral inputs and 240 Hz simulation steps take it to a terminal water contact. The engine stops and the crash pauses physics. Once the splash expires, the probe measures one complete `Main._process` per frame and samples the director's own nested `last_update_usec` timer. Each process warms up for 10 s and measures for 60 s. Times are inclusive CPU-side elapsed microseconds.

On the Megatron Linux development VM (i5-10500), both variants of `ea2e1c601` reached the lake impact at tick 47 with the qualified native stage. A second Godot workload appeared during the comparison. Those timing samples were excluded, and a subsequent attempt yielded the VM to the other session. The baseline effect file SHA-256 starts with `4d444d93eb8b`, and the candidate with `7ad0b62d4668`.

Windows used the exclusive `checked` performance preset on a Ryzen 9 5900X. The two source snapshots of `1c7bcdd91` differed only in `water_effects.gd` across 7,731 files. The recorded source digests start with `d6f2a3332d18` and `2178f01538fd`, respectively. The probe sets and checks a 60 FPS cap. Dummy audio was enabled and the normal soundscape setting was shared by both variants.

On an unenrolled development machine, this runs the same probe from an imported project with the matching native installation. On a managed host, include the probe under `res://tools/` in both snapshots and submit it with `workload: performance`. [Host admission](../../../../tools/testqueue/README.md#parallel-and-exclusive-admission)

```sh
python3 tools/godot/run_checked.py --timeout 180 --require-text WATER_AFTERMATH -- \
  "$(app/get-godot.sh)" --headless --path app --max-fps 60 --audio-driver Dummy \
  --script "$PWD/research/performance/water_aftermath_probe.gd"
```
