# AFC-24 · Companion command planning on hardware

Each measured process flew the stock Ugly Stik from the Club airborne start with three companions, seed 20261020, neutral player controls and held trim throttle. The player eventually flies away from the pilot camera. The fleet uses its ordinary circuit pilot. The fixed 240 Hz simulation, owner-thread aircraft advancement, renderer and selected solver are identical within each pair.

The candidate gives each slot a private, identically configured pilot. At the first command after an accepted player tick, it restores all three pilots from their owners and copies the common traffic snapshot once. It submits slots 0 and 1 to Godot's worker pool and computes slot 2 on the caller. The caller joins the tasks and installs each packet and proposed pilot memory in the original order. The trial assumes a healthy fixed roster and uses the original slot zero to initiate each batch. If that slot stops requesting commands, a later slot would reject the batch. This blocks use in ordinary flights with crashed or removed agents. Active pilot diagnostics also require separate ownership of the diagnostic state. [Candidate](../../../../../../research/ai-companions/planning_batch.gd)

## Headless control

Five fresh processes on Megatron used the frozen application from `c5bb709ff`, the pinned Linux editor, a verified native player and reference companions. Each ran counts 0–3 through 240 warm-up and 2,400 measured ticks. Across the serial, one-worker, batch-inline, two-worker and final serial arms, all actor state and applied-input hashes matched. The observed planning packets and the owners' serializable pilot memories matched for every active count. Off kept zero fleet callbacks. The order supplies a screen for the next comparison. It is a single trial per worker count on a shared VM. [Counts, source identities, fingerprints and timing](headless.json)

## Ángela · Apple M1

Ten checked fullscreen flights ran with Metal Mobile, CoreAudio, balanced scenery, uncapped output and VSync off. The built-in Retina panel is 2560×1600. The engine reported a 2880×1800 window and estimated the internal 3D resolution at 2880×1800. Physical drawable dimensions were unavailable. The stock companion route selected reference physics for all four aircraft. The APFS source copy matched 7,080 application files before isolating the project name. Five fresh-process pairs alternated execution order. Pair 1 shared its private profile, pair 2 used cold independent profiles, and pairs 3–5 used independent profiles cloned from the experiment's warm shader cache.

| Metric | Median paired change with two workers |
| --- | ---: |
| Prepare p95 on planning ticks | −47.16% |
| Complete fleet callback p95 on planning ticks | −9.36% |
| Frame p95 | −0.90% |
| Frame p99 | −0.42% |
| Process CPU seconds per wall second | +1.84% |

The launcher recorded a successful import. Its detailed import report was lost during scratch cleanup. Per-flight checked reports and frame data were collected before teardown. The capture stores percentile summaries of the fleet and preparation timers and retains individual frame durations and accepted tick numbers. The 60-second captures cover the multicore screen; the longer 120-second AFC pacing gate remains open.

Each 60-second capture averaged within 1% of the 240 Hz clock. In the fifth serial capture the one-second observations ranged from 0.9875 to 1.0122 times wall time. Average FPS declined from about 69 to 59 over the campaign. Cache conditions varied between pairs and the campaign did not establish a separate A/A noise floor. The largest frame improvement came in pair 4, where serial p95 rose to 20.087 ms. Two-worker p95 was 17.849 ms in that pair. Across all pairs, the frame gain is below the 5% promotion threshold and CPU cost rose. Keep serial planning as the default for this route. The program spent less time preparing commands and waiting for the fleet on planning ticks, which leaves this worker option available for further experiments on other hardware. [Per-flight data and hashes](angela.json) · [Frame durations and accepted ticks](angela-frames.csv.gz) · [Final flight image](angela.jpg)

## PRIMIS · Intel UHD 630

The four flights ran under Xwayland at 1920×1080, OpenGL Compatibility, Low scenery, full internal 3D scale, MSAA off, Dummy audio, VSync off and no frame cap. All six container CPUs were available for flight. The native player and three reference companions remained active. The compositor produced images on the physical iGPU. Display-panel latency was unavailable. An earlier import reached the host's 80 °C guard. A flight attempt with 4× MSAA stopped under the node's memory guard. Only the four completed flights with MSAA off enter this comparison.

| Three companions | Serial A1 | Two workers B1 | Two workers B2 | Serial A2 |
| --- | ---: | ---: | ---: | ---: |
| Frame p95 (ms) | 63.679 | 63.527 | 63.874 | 63.934 |
| Simulated seconds per wall second | 0.8341 | 0.8354 | 0.8363 | 0.8304 |
| Prepare p95 on planning ticks (ms) | 1.195 | 1.042 | 1.039 | 1.205 |
| Worst planning-tick prepare (ms) | 1.669 | 6.883 | 6.351 | 1.499 |

Both worker runs reduced the typical planning delay and both produced a larger worst delay. Neither recovered real-time flight. The two-pair rejection screen supplies no basis to enable workers by default on PRIMIS. [Per-flight data and hashes](primis.json) · [Frame durations and accepted ticks](primis-frames.csv.gz) · [Final flight image](primis.jpg)

## Reproduce the rendered comparison

Use the physical host's normal admission and the [checked render fixture](../../../../../../research/ai-companions/native_performance_probe.gd) beside the candidate script. Launch the same pinned engine, project, graphics settings, sound and backend policy in both arms. Pass new absolute paths for each run.

```sh
"$GODOT" --path app --script "$PROBE" -- --quick-flight --start=airborne \
  --companions=3 --companions-seed=20261020 --warmup=10 --t=60 \
  --planning-arm=two-workers --frametimes="$OUT/frames.json" \
  --fixture-out="$OUT/fixture.json" --fixture-image="$OUT/frame.png"
```

Use `--planning-arm=serial` for the control. The fixture enables the same manager timers in both arms. It takes the screenshot after the frame sample closes. The phase observer timestamps each accepted tick and includes only ticks inside the frame report's measured monotonic interval. Each percentile is nearest rank within its run. Planning-tick fleet time includes the manager's before/after callbacks and excludes the intervening player solver. The frame interval includes the complete game loop. Validate the raw frame capture, roster, backend identities, clock, window, phase cadence and checked shutdown with the [capture assessor](../../../../../../research/ai-companions/native_performance_report.py). Its workload check and its clock and rendering budget checks are separate.
