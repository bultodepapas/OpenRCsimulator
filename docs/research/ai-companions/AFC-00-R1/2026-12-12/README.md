# AFC-00 / NK · Serial companion solver cost on Megatron

The first candidate for the Club fleet is the existing native aircraft evaluator, running each admitted aircraft in slot order. With three companions, the production reference solvers spent a median 3.55 ms advancing held commands. Wrapping command planning in worker jobs would leave that cost on the owner on three ticks out of four. The serial native trial reduced median advance on those ticks to 0.99 ms. It also exposed planning as a significant cost on the fourth tick. The current production profile and its qualification receipts are linked in [AFC-02-R6](../../AFC-02-R6/README.md#december-12-multicore-baseline).

## Fleet cost

These are the pooled `fleet_callbacks` distributions in the final two runs. The timer adds the manager's callbacks on either side of a single accepted player tick. It excludes the intervening player solver and includes observation, preparation, agent advance, world publication and manager overhead. Each distribution contains 2,400 measured ticks. The player used the verified native binary in both runs.

| Active companions | Production reference p95 / p99 (ms) | Serial native trial p95 / p99 (ms) |
| ---: | ---: | ---: |
| 0 | 0 / 0 | 0 / 0 |
| 1 | 2.494 / 4.066 | 0.839 / 1.464 |
| 2 | 4.831 / 6.453 | 2.283 / 3.756 |
| 3 | 7.454 / 11.219 | 3.514 / 5.024 |

The native trial met the 2 ms p95 and 3 ms p99 fleet targets at one companion in this run. At three, the native held-command fleet p95 was 1.983 ms. The planning-tick fleet p95 was 4.807 ms, including a 2.893 ms preparation p95 and 2.296 ms advance p95. These percentiles describe different distributions and cannot be added. World publication was at most 1 µs at p95 in each phase. The highest measured pooled tick was 18.888 ms in production and 10.923 ms in the trial at three companions. [Per-run timings, fingerprints and sources](measurements.json)

## Method and checks

- Megatron Linux x86-64 VM, Intel Core i5-10500 host, Godot `4.8.beta2.official.cafc17a19`. Each process started a fresh player and fleet at each count, in order 0, 1, 2, 3. The test used the default Club scenery and collisions, calm weather, seed 20261020, audio and visuals off, 240 warm-up ticks and 2,400 measured ticks. Enabled cases produced 600 planning and 1,800 held-command ticks. The Off case installed zero manager callbacks.
- The probe checked admission and read each session's actual backend before and after the run. SHA-256 covers each measured tick's current and previous state, auxiliary and continuous state, modes, loads, applied inputs and companion command packet. Every actor fingerprint matched across eight runs, including the all-reference control, native player with reference companions, and all-native trials. Source hashes were stable within every run.
- The two initial native-player controls and the subsequent native-companion / production / native-companion sequence used separate engine processes. At three companions the planning-tick fleet p95 in that sequence was 5.473 / 8.842 / 5.246 ms. Two final runs used the same probe with a pooled summary computed after measurement. Other jobs were active on the VM. Use these ranges to prioritize work. Target-device frame pacing requires a rendered comparison with controlled host load.
- On the private native candidate the recorder passed 156 checks, including 260-tick per-session replay. The lifecycle suite passed 653 checks across 50 headless and 10 presentation-enabled cycles. The seed and timing suite passed 83 checks. The checked logs contained zero engine errors and warnings in those three suites. [Measurement and check identities](measurements.json)

## Reproduce

Use an isolated checkout of the production sources at `f06598e21`, the [instrumented probe](../../../../../research/ai-companions/performance_probe.gd) with the digest recorded for `pooled-qualification`, the pinned engine and the matching Linux native library. Import the project and give each run its own user-data and output directory. From the repository root, with the probe path in `PROBE` and a fresh absolute directory in `OUT`:

```bash
mkdir -p "$OUT"
XDG_DATA_HOME="$OUT/user-data" python3 tools/godot/run_checked.py --out-dir "$OUT/checks" --timeout 600 \
  --require-text 'AFC PERFORMANCE PROFILE COMPLETE' -- "$(app/get-godot.sh)" --headless --path app \
  --audio-driver Dummy --script "$PROBE" -- --player-backend=native --out="$OUT/profile.json"
```

Repeat with `--player-backend=gdscript_reference` for the control. On a separate copy of the same checkout, apply the [trial diff](serial-native-trial.patch) with `git apply --index --unidiff-zero` and repeat the native-player run. The diff selects native before each agent session is configured and updates the two experimental behavior pins to those exact source bytes. The source hashes, collision identity, rosters, per-actor backend and traces must match the corresponding report. A fresh production qualification is required for any change to the shipping admission policy.

## Rendered follow-up

[Ángel Metal flights](angel-metal.md) compare the complete three-companion flight, native versus reference actor identities and per-tick determinism on Apple M1. The Linux callback distributions above remain specific to Megatron.

## Next experiment

Run the serial trial against production at 1080p on Primis and a supported Windows GPU. Check frame tails, sim/wall, backend actually used, native refusal and reference fallback, recording, removal and restart. Keep the player's explicitly selected reference path and backend-specific replay. If the rendered three-aircraft planning ticks still miss budget, compare detached-inline planning against one bounded shared-worker dispatch. Include the traffic snapshot copy, barrier and ordered commit in the timer. The Linux callback study covers headless CPU work. The Metal follow-up above covers rendered M1 flight frames. Radio latency and sustained thermal behavior remain open.

## Detached-inline pilot screen on the Club hedge

The phase 3.2 fixture compares the serial pilot with a second pilot configured from the same slot, count, seed, accepted trim and field. Both arms run through the admitted manager on the same 240 Hz clock. In the detached arm, each slot copies the common traffic array, selects its own observation from that copy, restores the owner's pilot memory and computes the command. The owner accepts the proposed memory before the agent stages the controls. The pilot, agent, session and manager in the application keep their production implementations. The experiment runs on the calling thread.

All four Linux headless runs completed at counts 0–3 with a native player and reference companions. Each enabled count produced 600 measured planning ticks and 1,800 held-command ticks. The four reports matched for every actor's state and applied commands, and for the returned packets and pilot memory at every measured planning tick. Off installed zero callbacks. A fifth process with the original unwrapped pilot reproduced every actor state and applied-command digest.

| Three companions, planning ticks only | Serial A1 | Detached B1 | Detached B2 | Serial A2 |
| --- | ---: | ---: | ---: | ---: |
| Pilot interval p95 (ms) | 2.863 | 3.078 | 2.899 | 2.744 |
| Remaining preparation p95 (ms) | 0.150 | 0.164 | 0.131 | 0.137 |
| Complete player + fleet callback p95 (ms) | 10.683 | 10.366 | 9.633 | 10.294 |
| Complete player + fleet callback p99 (ms) | 13.025 | 13.260 | 12.329 | 15.012 |

The detached pilot interval cost more at p95 in both pairs. The complete callback's p99 moved in opposite directions. These two pairs on a shared VM support isolating pilot work for experiments. They do not establish a player-visible gain. The fixture covers the nominal fixed roster with diagnostics off. Refusals, resets, removal, recorder replay and contention with a real worker remain open.

To reproduce on Megatron, use the checked command above with application revision `972a0a9c5`, the probe identified in the [planning measurements](planning-inline.json) and the matching native installation. Add `--planning-arm=serial` or `--planning-arm=detached-inline` after the engine's argument separator. Run serial, detached, detached, serial in four fresh processes with private user data and new output paths. Omit the planning option to run the existing unwrapped probe.

Compare each count's `trace_fingerprints` and `decision_sha256` across the four reports after checking completion, source hashes, world, backend identities and accepted tick counts. The decision digest covers each measured planning tick, in slot order, with the full returned command packet and the owner's serializable pilot memory. Attribution sums per-slot wall time on each tick. The detached pilot interval includes traffic copies, restoration, command calculation and installation. The remaining preparation interval includes packet staging, session validation and timer overhead. Fingerprinting runs outside the callback timer.
