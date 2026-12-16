# ShadowCore in motion at Club Field

**VQ-04b-S11 · 16 December 2026 · Exploratory God Test screen**

We ran Automatic and ShadowCore 11 times each. Six pairs shared source and import digests within the pair. Three of those showed a vehicle depth projector and a Club map at phase end. **None establishes equal visual coverage or a performance win.** The [development plan](../../plans/shadows.md#delivery-order) uses these observations to choose the next tests.

## Moving phases

Each cell reads **Automatic → ShadowCore**. Higher mean callback FPS and lower frame times are better. “Maps” counts ShadowCore vehicle depth projectors and Club base maps at the end of that phase. All installed vehicle depth projectors reported the C++ fit.

| Series and scenario | Phase | Maps | FPS | p95 ms | p99 ms |
| --- | --- | --- | --- | --- | --- |
| W · P-51D Mustang | `recover` | 1 + 1 | 189.3 → 189.6 | 6.998 → 9.002 | 8.333 → 13.993 |
| W · Twin Porter | `recover` | 1 + 1 | 346.4 → 360.8 | 3.644 → 3.482 | 4.266 → 4.059 |
| M · P-51D Mustang | `recover` | 1 + 1 | 62.8 → 65.5 | 17.988 → 17.440 | 19.005 → 18.051 |
| M · FPV5 X1 | `rotor_hover` | 0 + 0 | 76.2 → 83.3 | 14.293 → 13.114 | 14.830 → 13.477 |
| M · Nitro | `car_drive` | 0 + 0 | 32.9 → 35.3 | 33.369 → 31.329 | 45.941 → 37.639 |
| M · 5 m blimp | `airship_cruise` | 0 + 0 | 41.1 → 43.2 | 26.855 → 25.661 | 28.714 → 26.629 |

- **W** ran on DEVIL, Windows RTX 3090, Forward+ Vulkan, 1920×1080 window and viewport, ShadowCore High. One paired campaign matched host and boot. The comparator accepted the loading comparison only. The fixed-wing physics guard found a catalog mismatch in the installed build.
- **M** ran on Ángela, macOS M1, Mobile Metal, 2880×1800 borderless window, 1920×1200 viewport, ShadowCore Medium. Two campaigns used the same snapshot. The comparator lacked host/boot proof. Drawable, native Retina presentation and input latency remain unverified. The Mustang collision world fell outside the screened native context.
- **X**, the first Windows attempt, used separate campaigns. Source and import digests differed after scene reimport. Keep the five pairs in the [22-run ledger](2026-12-16-shadowcore.csv) for diagnosis only. The Mustang's apparent 173.2 → 204.7 FPS improvement did not survive W. Bisonte advanced only 0.312 → 0.327 simulated seconds per wall second. Resolve pace before measuring graphics. Uranio supplied no usable in-game sample in this campaign.

Only Nitro ran native physics. All other cases used the GDScript reference. Each ShadowCore case reported an available C++ fitter, a parked directional atlas and a non-casting world light. Automatic used a casting light. The [activity cue](../../../app/render/vehicle_shadow_cue.gd) permits planar shadows only. A zero count therefore matters even if the callback rate improves. The counts exclude the bench and auxiliary layers and cannot show when a map drew or what pixels it shaded. No helicopter, touchdown, explicit Godot Native comparison or matched image review was included.

## Where the Mustang slowed down

The W median fell from 4.700 to 4.468 ms and the worst interval fell from 93.842 to 32.816 ms. Yet intervals over 16.667 ms rose from six to eighteen. All ended within the first eight seconds. Splitting the same phase **after inspection** gives a testable lead.

| Time since recovery began | Frames | p95 ms | p99 ms | Intervals over 16.667 ms |
| --- | ---: | ---: | ---: | ---: |
| First 8 s | 1,537 → 1,261 | 6.767 → 12.598 | 8.028 → 17.168 | 6 → 18 |
| Remainder through about 19.7 s | 2,199 → 2,473 | 7.232 → 6.398 | 8.530 → 6.789 | 0 → 0 |

In the first window the p95 physics tick count rose from two to three per frame. A late frame can itself trigger catch-up ticks. Reproduce the first late interval and the preceding work before blaming the GPU, physics or map creation. Keep the entire phase in the verdict. Use the Porter as a second installation and reverse run order.

The [Mustang interval data](2026-12-16-shadowcore-mustang.json) retain all 7,470 recovery intervals and their physics tick counts in callback order. To reproduce the split, start at `first_interval_start_usec` and add each `wall_usec` in sequence. Assign the entire interval to the first window when its end precedes `phase_start_usec + 8000000`. The first interval straddles the phase boundary. Keep it as God Test does.

## Inputs and reproduction

The runs used Godot 4.8 beta 2 (`cafc17a192acf67903910a68aeb3c076c0907a4b`) and local God Test changes based on [471bd6367](https://github.com/bultodepapas/OpenRCsimulator/commit/471bd6367176f75fde6fc8ecdf1505f310c8d7de). The shadow options require the corresponding [God Test changes](../../../tools/godtest/README.md#compare-in-game-shadows). The ledger identifies the actual snapshots, imported resources and reports by hash. The original imports, local builds and raw streams are external evidence. A fresh checkout can repeat the workload but cannot recreate those bytes from the commit alone.

The local evidence set is `~/OpenRC-evidence/ShadowCore-GodTest-20261216` on Megatrón. W cases are under `Matched/`, M under `Angela/r2auto/` and `Angela/r2shadowcore/`, and X under `Windows/auto/` and `Windows/shadowcore/`. Match each numbered case by scenario and report digest. Preserve these directories together when moving the reports. The ledger and interval extract can be checked without launching the game.

Use the [God Test launcher and host rules](../../../tools/godtest/README.md#commands). All cases used continuous entry, Club Field, day, clear sky, calm weather, seed 20261110, uncapped rendering, VSync disabled, 100% scale and high scene detail. Quality was Current. The sample parameter does not set the duration of an adaptive maneuver.

```sh
godtest campaign mustang-pass porter-pass --shadow-pair auto shadowcore \
  --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
  --scene-detail high --render-scale 100 --max-fps 0 --vsync-mode disabled --sample-s 8 --out win-pair
godtest compare --vary-shadows --phase recover \
  --baseline win-pair/001-mustang-pass --candidate win-pair/002-mustang-pass
```

For M use `mustang-pass drone-hover nitro-drive blimp-cruise` with `--rendering-method mobile --rendering-driver metal --resolution 2880x1800 --window-mode borderless`. M and X ran all cases with `--shadow-technique auto` then `--shadow-technique shadowcore` in fresh output directories. X used W's options plus `drone-hover blimp-cruise bisonte-drive` after the two planes. Prefer a single paired campaign for new work. The [comparison rules](../../../tools/godtest/README.md#compare-in-game-shadows) keep adaptive maneuvers exploratory (`eligible=false`, exit 1). Each arm lasted about 8–28 s in motion, with one pass per variant and no estimate of run variation.

To regenerate a ledger row, take the named phase from `report.json`, its `shadows.installed`, effective policy, frame statistics, hitch counts and sim/wall seconds. Join the camera and backend from `runtime.json`, IDs from `manifest.requested.json` and digests from `snapshot.json`. Hash the report bytes with SHA-256. We checked all 22 frame counts, FPS, p50/p95/p99 and 16.667 ms counts against `frametimes.json.frames.jsonl`. Select intervals by `metrics.phase_index` at interval end. FPS is the count divided by summed interval seconds. Use nearest-rank percentiles of `wall_usec` and split at `end_usec - start_usec < 8000000` using the phase start. Phase wall duration can differ from summed intervals.

The [held Stik screen and standalone GPU study](../native-shadows-2026-12-16/README.md#club-in-game-comparison) use different workloads and timing boundaries. Keep those results separate.
