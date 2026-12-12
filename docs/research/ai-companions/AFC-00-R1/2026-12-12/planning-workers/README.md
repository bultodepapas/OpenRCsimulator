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

## Uranio · NVIDIA RTX 3060 Ti

Four consecutive 1080p flights used the physical RTX 3060 Ti, Forward+/Vulkan, balanced detail, a native player and reference companions. The trial started a fresh Xwayland compositor for each flight. It excluded two earlier flights separated by a competing ray-tracing campaign. GPU and CPU temperatures peaked at 52.7 and 55.1 °C respectively during the consecutive sequence. These captures cover the rendered image and engine frames.

| Three companions | Serial A1 | Two workers B1 | Two workers B2 | Serial A2 |
| --- | ---: | ---: | ---: | ---: |
| Frame p95 (ms) | 16.243 | 16.319 | 16.444 | 16.296 |
| Frame p99 (ms) | 17.223 | 17.491 | 19.241 | 17.184 |
| Prepare p95 on planning ticks (ms) | 0.764 | 0.769 | 0.766 | 0.764 |

All four flights maintained real time. Serial planning had lower p95 and p99 frame times in both pairs and remains the default. [Per-flight data and hashes](uranio.json) · [Frame durations and accepted ticks](uranio-frames.csv.gz) · [Final flight image](uranio.jpg)

## Windows · NVIDIA RTX 3090

The Windows authority launched each run in an owned checked-preset attempt at 1920×1080 on the physical desktop. Both arms used Forward+/Vulkan, VSync off, balanced scenery, uncapped output and Dummy audio. The preset accepts a script path without application arguments. Each frozen wrapper therefore injects its fixed inputs into the ordinary application and writes evidence into that attempt. Its SHA-256, actual checked command and snapshot manifest bind the wrapper to the reported arm. The wrapper assessment validates that binding before supplying the effective application arguments to the common frame/roster assessor. The original process report is retained separately. To reconstruct the measured preset scripts in a disposable snapshot, apply the [Windows checked-preset adaptation](windows-checked.patch) with `git apply --unidiff-zero` to the research probe at `240575f40`, place it in `app/tools/afc_multicore_serial.gd` and place `planning_batch.gd` beside it. The second script is `afc_multicore_two_workers.gd` with just `--planning-arm=serial` changed to `--planning-arm=two-workers`.

The first snapshot let Godot register the native extension before the production loader could verify its identity. The player fell back to reference. During that pair the frame p95 went from 49.717 to 21.456 ms. Held-command fleet time also fell substantially. This pair is retained as fallback evidence. The corrected snapshot included the native installer's discovery exclusion and subsequently observed the same verified native player in both arms, with reference companions. [Fallback run reports and identities](windows-reference.json) · [Fallback frame samples](windows-reference-frames.csv.gz)

The first native A/B pair improved frame p95 from 26.027 to 23.772 ms. In the reverse pair the two-worker run measured 24.250 ms and the serial run 12.597 ms. Within the first serial flight, p95 in successive ten-second intervals ranged from 12.58 to 37.86 ms. The second serial flight stayed between 12.33 and 12.86 ms across those intervals. This serial-to-serial variation exceeds the first pair's gain, with matching reported graphics settings and a large change even on held ticks. [Native run reports and identities](windows-native.json) · [Native frame samples](windows-native-frames.csv.gz) · [Final flight image](windows.jpg)

Across all five native-player pairs, the median paired change was −2.41% for frame p95 and +6.33% for frame p99. Planning-tick fleet p95 fell 5.11%. The ten checked flights passed the active-workload and mean clock checks with zero engine errors or warnings. In pairs 3–5, one-second device-wide samples gave median system CPU utilization of 5.74–6.38% and GPU utilization of 37–40%. In pair 5 the median GPU graphics clock changed from 660 to 780 MHz, and held-tick fleet p95 fell 13.24%. The full-frame result varied more than the median gain. Keep serial planning as the Windows default on the tested configuration.

| Native-player pair | Frame p95 change | Frame p99 change |
| --- | ---: | ---: |
| 1 (A/B) | −8.66% | −9.83% |
| 2 (B/A) | +92.51% | +136.90% |
| 3 (A/B) | +0.05% | +8.92% |
| 4 (B/A) | −2.41% | +6.33% |
| 5 (A/B) | −46.29% | −19.12% |

A negative value is a shorter two-worker frame interval relative to the serial control in that pair. Device utilization was observed only in pairs 3–5. The checked preset supplied Dummy audio and synthetic input throughout. This comparison covers the source installation and rendered frame delivery on the desktop. Radio latency and exported-package behavior require their own evidence.

## Windows follow-up with other player vehicles

One pair per airplane ran on the Windows RTX 3090 at 1920×1080, Vulkan Forward+, from commit `4fc49ee98`. Both runs used a native player and the same three reference Ugly Stik companions. The worker setting changes how those companions prepare commands. The jet flew serial first and the Corsair flew workers first. Each run requested 10 seconds of warm-up and 20 seconds of measurement.

| Player | Comparable flight | Frame p50, serial → workers | Frame p95 | Frame p99 |
| --- | --- | ---: | ---: | ---: |
| Vantage Jet | 20 s per arm | 11.215 → 11.482 ms | 25.613 → 13.287 ms | 36.081 → 16.505 ms |
| F4U-1D Corsair | 6 s before impact per arm | 12.260 → 11.928 ms | 26.682 → 27.251 ms | 31.676 → 36.577 ms |

On the jet, p95 fell 48.12% and p99 fell 54.26%. Median frame time increased 2.38%. Fleet p95 also fell on ticks that reused earlier commands (3.342 to 2.629 ms), so the full change cannot be attributed to parallel command preparation from this pair. Both Corsair flights hit the same pylon at tick 3934. The full-flight checks rejected both captures. The table uses only frames with both tick endpoints between 2400 and 3840 inclusive, chosen before examining the serial frame times. Each segment advanced within 1% of real time. The jet is a candidate for replication if the phase is reopened. Serial remains the default.

The ordinary X-Cell .60 helicopter and MT8 Bisonte truck activities each ran for six seconds on the same GPU. The helicopter advanced 1,429 ticks and rendered 179 frames. The truck advanced 430 ticks and rendered 36 frames. Neither activity instantiated a companion manager. [Run receipts](windows-other-vehicles.json) · [Per-frame durations and ticks, including the excluded Corsair aftermath](windows-other-vehicles-frames.csv.gz)

## Reproduce the rendered comparison

Use the physical host's normal admission and the [checked render fixture](../../../../../../research/ai-companions/native_performance_probe.gd) beside the candidate script. Launch the same pinned engine, project, graphics settings, sound and backend policy in both arms. Pass new absolute paths for each run.

```sh
"$GODOT" --path app --script "$PROBE" -- --quick-flight --start=airborne \
  --companions=3 --companions-seed=20261020 --warmup=10 --t=60 \
  --planning-arm=two-workers --frametimes="$OUT/frames.json" \
  --fixture-out="$OUT/fixture.json" --fixture-image="$OUT/frame.png"
```

Use `--planning-arm=serial` for the control. The fixture enables the same manager timers in both arms. It takes the screenshot after the frame sample closes. The phase observer timestamps each accepted tick and includes only ticks inside the frame report's measured monotonic interval. Each percentile is nearest rank within its run. Planning-tick fleet time includes the manager's before/after callbacks and excludes the intervening player solver. The frame interval includes the complete game loop. Validate the raw frame capture, roster, backend identities, clock, window, phase cadence and checked shutdown with the [capture assessor](../../../../../../research/ai-companions/native_performance_report.py). Its workload check and its clock and rendering budget checks are separate.
