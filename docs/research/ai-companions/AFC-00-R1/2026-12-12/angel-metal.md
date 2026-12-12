# AFC-24 · Rendered companion flights on Apple M1

The first Linux trial cut the time spent advancing companion physics. This test asks whether that saving reaches the complete flight on Ángel, an 8 GiB MacBook Air with a seven-core M1 GPU. It also tests whether companion recordings made with the experimental native backend can reopen through the ordinary replay path.

## Workload and controls

- Frozen game source `81973d9ae`, official Godot `4.8.beta2.official.cafc17a19`, macOS 27.2.1 on AC. A private project and user-data directory kept the runs separate from the owner's installation. Each launch owned the machine's checked-pool lock through engine exit. Other desktop applications remained open.
- The game ran its regular AppRoot, Club field, stock Ugly Stik, three companions with seed 20261020, 240 Hz physics and held neutral commands at the accepted trim throttle. Each measured flight used a fresh process, at least 10 seconds of warm-up and 60 seconds of measurement. The short startup smoke is excluded from comparisons.
- Fullscreen Metal Forward+, high scenery, 4× MSAA, native reconstruction at 100%, VSync disabled and unlimited FPS. The panel is 2560×1600. Godot reported a 2880×1800 window and viewport in the active macOS display mode. Its nominal internal estimate was also 2880×1800. The fixture measured game frames and render-server draw progress. The OS reported the physical panel separately. Drawable dimensions and physical presentation timing were unavailable.
- Both experimental arms selected the same native player. A used the stock reference companions. B used the [research change](macos-research-trial.patch) to request the same native library for each companion under the explicit Mac research option. Each run recorded the actual actor identities after spawning and at the end, including the binary, source and lock hashes for native actors. Both arms used Dummy audio and the Safe render thread.
- A separate pair used the stock player and companion policy, requested CoreAudio, and varied the render-thread argument. These runs have their own results. A checked shutdown error disqualifies a configuration even when its frame JSON is complete.

## Results

Five same-host pairs measured a **39.53% median paired reduction in flight CPU time per wall second**. The paired reduction was 1.93% at frame p95 and 2.68% at p99. Mean FPS was essentially level. Each pair used the same probe revision in both arms.

| Fullscreen, three companions | Reference companions | Native companions |
| --- | ---: | ---: |
| Median mean FPS | 37.34 | 37.27 |
| Median frame p95 | 30.40 ms | 29.89 ms |
| Median frame p99 | 32.13 ms | 31.32 ms |
| Median sampled CPU seconds / wall second | 0.716 | 0.435 |
| Median run-wide simulation / wall time | 1.000 | 1.000 |

These are medians of per-run values. The paired percentages use each pair's own baseline. The five pairs are 01, 02, 04, 05c/native with 05b/reference, and 06. The run order alternated A/B, B/A, A/B, B/A, A/B. Consecutive reference runs 02/03 gave frame p95 of 30.35/30.51 ms. Reference 03 and native 05b are additional observations outside the paired table. Two launches lost focus before flight and produced no frame samples. The fixture now allows up to three seconds for the initial fullscreen focus transition before refusing a run. Once flight starts, normal focus and pause behavior applies.

One additional windowed pair at 2560×1600 used Forward+, high detail and CoreAudio. The reference companions reached 44.53 FPS with p95/p99 of 26.12/27.41 ms. Native reached 42.85 FPS and 26.96/29.17 ms. CPU seconds per wall second fell from 0.823 to 0.492. Two earlier reference runs paused at ticks 12 and 41. The latter reported 140 FPS while the simulation was stopped. Both are excluded. The final reference run used an extra startup focus-settling check, and a single pair cannot establish a frame-time effect.

The stock Safe/CoreAudio flight passed the checked run at 37.22 FPS, frame p95 30.92 ms and p99 33.31 ms. Separate reached 37.02 FPS and 31.08/33.40 ms, then failed the checked run after writing its flight report. Godot reported a rendering-device finalization call on the wrong thread and two leaked objects. A separate project containing only a camera and box reproduced both shutdown diagnostics with Separate. It observed the M1, CoreAudio and the actual separate render thread. Safe closed cleanly in the same minimal project. Keep Safe for this pinned Metal configuration.

A separate fresh-profile run entered through Home, used the Fly button and returned to Home. Ángel selected Mobile Metal, medium detail, CoreAudio, fullscreen, VSync on and Safe. The first stock aircraft reached a drawn flight at tick 11 and returned with all tracked audio playbacks released. Its normal solo player requested native but selected reference because the collision world differed from the screened stock context. The Forward+ comparison above used the direct flight entry and a different graphics configuration. A separate pair matched Home’s Mobile, medium, CoreAudio, Safe and VSync settings at the observed 2880×1800 output. With a native player in both flights, reference companions reached 59.96 FPS and 16.82/16.95 ms at p95/p99. Native companions reached 60.00 FPS and 16.87/17.02 ms. Flight CPU seconds per wall second fell from 0.839 to 0.541. The initial reference launch reported 1280×720 and is excluded from this comparison. These direct-entry flights used the explicit research option.

The [per-run measurements](angel-metal.json) include CPU, memory, frame percentiles, clock, roster and file identities. The [compressed frame observations](angel-frames.csv.gz) retain each duration, monotonic endpoint and simulation tick. Frame percentiles use nearest rank within each run. Flight CPU is sampled process user plus system time divided by elapsed wall time between the first and last resource observations wholly inside the measured interval. The join uses both recorded clock anchors and their uncertainty. It excludes startup and shutdown.

## Physics and replay

A, B and an all-reference control each ran counts 0–3, with 240 warm-up and 2,400 measured ticks per count. For each count, every actor produced identical per-tick state and command fingerprints across all three runs. The trace covers current and previous state, auxiliary and continuous state, modes, loads, applied inputs and companion command packets. This covers the deterministic circuit and does not establish equivalence for every flight regime.

| Three-companion fleet callbacks | p95 | p99 |
| --- | ---: | ---: |
| Native player, reference companions | 2.469 ms | 3.592 ms |
| Native player, native companions | 1.106 ms | 2.231 ms |

The 2 ms p95 and 3 ms p99 AFC targets apply to the complete fleet callback within an accepted tick. The Metal frame includes work outside that callback.

The first recorder fixture installed its collision world after resetting the native session and was refused a valid checkpoint. Repeating it with the field, collision world, lake and 0.5 player trim installed before reset passed 46 checks, including exact 260-tick replay with the explicit Mac option. This initialization order matters when checking a native session.

The rendered game then recorded the player and one companion at tick zero and finalized both logs at tick 661. Each contained 662 rows. Ordinary fixed-wing replay rejected the companion's external start and trim and could not match the player's recorded backend. With the research option, the same CLI completed both exact replays through tick 661 with matching native binary identity and `solver_changed=false`. Enabling that option automatically would expand Mac's admitted domain. The two complete input streams and all four replay reports are identified by SHA-256 in the measurements.

The portable collision guard on the physical M1 failed exactly two checks with the old stock pin. It measured 6,139 proxies, ARM64 identity `0310f7eb…` and portable fingerprint `9c3d0ede…`. The hosted M1 independently produced the same identity and count. The old pin rejects this revised Club geometry on ordinary solo flights. The existing domain renewal procedure and the companion external-start qualification cover different launches. [Hosted M1 guard](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48983854947/job/150664684086) · [Stock domain renewal](../../../../plans/apple-silicon-performance.md#native-admission-after-a-world-change)

## Repeat

Use a fresh copy of the frozen project and the official engine with the matching verified Mac native library. Import once and use a separate user-data directory. The ordinary Mac flight uses the stock sources and omits `--experimental-native-macos`. For the two experimental arms, use identical launch commands and add `--experimental-native-macos=true --physics-backend=native` after the Godot argument separator. Apply the research patch only to B with `git apply --unidiff-zero`. Use fresh absolute output paths in each invocation.

```sh
"$GODOT" --path app --audio-driver Dummy --fullscreen --rendering-method forward_plus \
  --rendering-driver metal --render-thread safe --disable-vsync --max-fps 0 \
  --script "$PROBE" -- --quick-flight --start=airborne --companions=3 \
  --companions-seed=20261020 --warmup=10 --t=60 --fixture-out="$OUT/fixture.json" \
  --frametimes="$OUT/frames.json" --experimental-native-macos=true --physics-backend=native
python3 research/ai-companions/native_performance_report.py --frames "$OUT/frames.json" \
  --fixture "$OUT/fixture.json" --count 3 --platform macOS --renderer forward_plus \
  --window 2880x1800 --player-backend native --companion-backend "$AGENT_BACKEND" \
  --checked "$CHECKED_REPORT" --out "$OUT/assessment.json"
```

Set `PROBE` to the absolute path of [the rendered fixture](../../../../../research/ai-companions/native_performance_probe.gd) and `AGENT_BACKEND` to `gdscript_reference` for A or `native` for B. Use the repository's checked launcher with resource sampling around the engine invocation and set `CHECKED_REPORT` to its report.json. The actor receipt is sealed when the frame report is written. For the deterministic screen, run the [headless tick probe](../../../../../research/ai-companions/performance_probe.gd) with `--experimental-native-macos`, `--player-backend=native` and a fresh `--out`. Repeat on A with a reference player and compare the state and command fingerprints for every actor and count.

## Default decision

Keep the production companion policy on macOS. Serial native execution frees CPU capacity in this circuit and meets the fleet callback budget. The measured complete fullscreen flight stays above the frame budget in both arms. Its frame-tail improvement is below the multicore plan's 5% promotion threshold. The research option also admits external starts beyond the stock Mac domain. Qualify those starts and their recorded checkpoints through ordinary launch, replay and restart before selecting native automatically. [Phase 3 and its acceptance criteria](../../../../plans/multicore-performance.md#phase-3--use-spare-cores-for-independent-aircraft-work-afc-242527-nk)
