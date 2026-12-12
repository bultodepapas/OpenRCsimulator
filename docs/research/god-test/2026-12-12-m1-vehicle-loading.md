# Five vehicle families on Ángel's M1, 12 December 2026

God Test ran one saved case per family before and after the changes to loading and pipeline-cache writes. Every pair used the same manifest, pinned Godot 4.8 beta 2 ARM64 editor, Metal Mobile renderer and 2880×1800 viewport. The observed motion phases used bilinear rendering at 100% scale and had zero focus losses. The Bisonte and Ugly Stik used their native source-editor evaluators in both runs. The three other families used their reference evaluators.

| Motion phase | Loading time, s | Longest loading frame, ms | Motion FPS | Motion 1% low FPS |
| --- | ---: | ---: | ---: | ---: |
| ION R5 drone hover | 9.03 → 2.42 | 4781 → 489 | 64.6 → 64.8 | 46.7 → 41.1 |
| X-Cell helicopter hover | 4.26 → 2.71 | 2972 → 728 | 44.6 → 41.4 | 38.5 → 24.5 |
| Bisonte runway drive | 4.80 → 5.67 | 4522 → 2008 | 34.3 → 34.4 | 22.3 → 23.0 |
| Ugly Stik right circuit | 6.28 → 6.82 | 2633 → 2822 | 32.7 → 32.0 | 28.5 → 14.9 |
| Five-metre blimp cruise | 8.47 → 2.83 | 3252 → 659 | 26.1 → 26.7 | 13.2 → 20.1 |

All five candidate cases passed. The three newly staged routes reduced their longest loading frame. The Bisonte took longer overall to reach Ready. The helicopter drifted at most 0.80 m over 35 simulated seconds and the drone held its position for 30 seconds. The Bisonte covered 11.71 m and braked to 0.29 m/s. The blimp covered 17.02 m with at least 5.29 m clearance.

The airplane and blimp already had staged scenery. Cache warmth, background work and thermal conditions were uncontrolled across the single runs. The airplane and helicopter produced lower 1% lows. The frame diagnostics identified higher render time during slow motion frames. The evidence measures application frame intervals on this host. Physical presentation, sustained thermal behavior, MetalFX and Windows FPS need separate measurements.

Ángel retains the raw runs under `~/OpenRC-m1-work/mac-parity-1797076086647/runs/`, both motion diagnostics, and `paired-results.json` with each frame-stream hash, manifest hash, engine identity, loading phase and motion phase. The earlier control cases are in the sibling `m1-godtest-var-20261212-HpP2Se/cases/` directory. The Bisonte's native control is in `rcv-m1-20261212113125/final-14-bisonte-runway/`. Use the [God Test report and diagnostic commands](../../../tools/godtest/README.md#commands) to inspect a case.

## Exported application

The integrated development ZIP from clean commit `af09869ff` has SHA-256 `a20eeebd44251c0337d8c8f78a3c4c6ef8e4b8823b812ed9146274fc551eca4f`. Both slices passed the universal ad-hoc signature check. On Ángel, the extracted app passed strict signature verification and flew the three-second headless trimmed-flight trace with 720 finite ticks, level altitude and the reference evaluator. The checked runner recorded zero errors, three scenery texture UID fallbacks and one object retained at exit. The ZIP, trace and checked-engine report are under `release/` in the same Mac workspace. The FPS in the table came from the rendered source sessions.
