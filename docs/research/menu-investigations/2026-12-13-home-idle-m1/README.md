# Idle preloading on Apple M1

[UI-05 / UI-39 plan](../../../plans/instant-home-vehicle-switching.md) · [Runs](runs.csv) · [Individual inputs](inputs.csv)

The fourth aircraft appeared about half a second sooner. Home kept the same three model slots. Both next aircraft were already constructed on all eight starts. With the menu untouched, the next two imported scenes were both resident by the samples at 4.01 and 3.51 seconds. The second of those scenes also fit under the previous policy.

## Two runs per route and version

| Measure | Previous | Idle pass |
| --- | ---: | ---: |
| Fourth aircraft, resource wait | 524, 524 ms | 35, 25 ms |
| Fourth aircraft, input to draw | 1,282, 1,320 ms | 796, 816 ms |
| Sum of five arrow waits | 2.30, 2.35 s | 1.82, 1.85 s |
| Sum of five paint waits | 446, 454 ms | 451, 353 ms |
| Resources held after gallery dwell | 7, 7 | 15, 15 |
| Idle Home frame gap, p95 | 24.5, 24.5 ms | 29.0, 24.8 ms |
| Idle Home frame gap, maximum | 34.5, 29.7 ms | 60.1, 37.8 ms |

Preloading paid for scene I/O before selection. Construction and the first draw still cost time. The fourth aircraft had a gap of about 404 ms between draws in both candidate runs. Gallery residency improved, with no consistent time saving across both runs. First Home across all four starts per version had a median of 7.17 seconds before and 7.42 seconds after. Idle work can introduce longer gaps. These samples do not establish the switch or smoothness targets.

At the end of Home dwell the candidate held 9–13 optional resources costing 1,020–1,023 MiB under the admission estimate. Peak sampled renderer video memory rose from 1,089 MiB to 1,281–1,313 MiB. The estimate includes staging and possible expansion. It is separate from measured renderer use. Per-run stock predictions varied. The selected appearances were fixed.

## Method

Ángela, Apple M1, Godot 4.8-beta2 official `cafc17a19`, Mobile/Metal, fullscreen window 2880×1800, medium detail, Club, Dummy audio, scene and trim prefetch. The window measurement does not qualify internal or presented pixels. Each run used a new process and private settings, with existing import and OS caches. The two control runs preceded the two candidate runs. The control used the app at `0756bd599` and the candidate applied the idle changes to the same app sources.

The [switch probe](../../../../research/performance/home_switch_probe.gd) used staged startup, settled dispatch and 200 ms target focus. A temporary observer waited on frame_post_draw for 6.5 seconds after the initial Ugly Stik draw on the arrow route. The gallery route waited 5.2 seconds with the first requested card focused. The observer sampled retained paths, memory and outstanding requests every 500 ms and measured consecutive draw gaps. File times in the table of runs are first observations during the dwell, rounded up to the next sample. The two schedules are in the input rows. Times exclude dwell and use the probe's requested-state draw marker. No pixel comparison was performed.

In two additional 30-input bursts the last requested Stik drew in 24.2 ms forward and 23.7 ms reverse at requested input intervals of 50 and 100 ms. Each run superseded 24 intermediate requests and drew six. These are final-input measurements on a returning vehicle.

## Boundaries

Nine checked headless menu scripts passed on the same M1. The preview broker exercised 74 checks including budget pressure, an interrupted source scan, promotion to foreground and the export estimator. A separate rendered Home → Fly → Home cycle completed. Weather selection used the GDScript reference backend. This establishes the handoff only. It does not qualify native flight performance, an exported build or other GPUs.

The [companion manifest](../../../../app/data/ai/companions/behavior-manifest.json) tracks both the Home scheduler in AppRoot and the previously changed flight shadow and capture code in Main. Reviewed the two source changes and renewed the manifest and profile hashes. Manifest, profile, launch/restart, restore, session and manager checks passed, including launch and restore without the test solver override. The three-companion Club circuit completed 28,800 ticks with 34.57 m minimum clearance. Its report matched the [previous M1 run](../../ai-companions/AFC-02-R6/2026-12-13-home-stream-renewal.json) byte for byte (SHA-256 `da11d94cc1220c2e616aaf6d71239eedf0f7f5b1663ac7b01e04f7a4b77a697f`).
