# Loading more vehicles while browsing Home

[UI-05 / UI-39 plan](../../../plans/instant-home-vehicle-switching.md) · [Previous policy](../2026-12-13-home-idle-m1/README.md) · [Runs](runs.csv) · [Input timings](inputs.csv)

## Coverage

After the next two parked models, Home continued to hold imported scenes even behind Settings. At the end of each stationary selector and Settings check, seven additional scenes were resident on the candidate. These covered the Electric Extra, Twin Porter, Turbo Lumber, Moonrunner, FPV quad, blimp and Bisonte. A scene still needs model construction and validation before display. Cache capacity, graphics headroom, paint choice and browsing direction determine which models fit.

| Where the user waited | Dwell | Previous scenes | Candidate scenes | Last candidate scene first observed |
| --- | ---: | ---: | ---: | ---: |
| Initial Ugly Stik | 8.5 s | 5 | 7 | 4.35–4.89 s |
| Second vehicle | 7.5 s | 5 | 7 | 2.22 s |
| Settings over second vehicle | 7 s | 1 | 7 | 3.50–3.68 s |
| Ugly Stik paint gallery | 7.5 s | 0 | 5 | 1.83 s |

While waiting in Settings, the old version kept its existing Twin Porter and issued no further loads. The new version used 1,328–1,360 MiB of estimated cache capacity. The renderer reported 1,313–1,377 MiB of peak sampled video memory for the whole application, up from 1,089–1,121 MiB. The estimates include possible expansion and staging. They are separate from measured video memory.

## Times

On the Settings route, the fourth aircraft's resource wait fell from 481 and 528 ms to 26 and 32 ms. Input to draw fell from 1,235 and 1,297 ms to 812 and 632 ms. Settings idle p95 frame gaps increased from about 25 to 29 ms, with a 57.5 ms maximum on the candidate. On the gallery route, retained resources rose from 15 to 29, with five paint waits totaling 358 ms versus 428 ms in the single control.

In the stationary selector, both versions already had the fourth scene. Its draw was slower in these two candidate runs (875 and 815 ms versus 623 and 764 ms), despite resource waits below 36 ms. The five arrow waits totaled 2.38 and 2.30 seconds versus 1.98 and 2.17 seconds. The largest idle gap on this route was 71.6 ms. This test establishes wider coverage, with no general latency win on already warm selections. Construction and first draw remain open work.

## Method and limits

Ángela, Apple M1, official Godot 4.8-beta2 `cafc17a19`, Mobile/Metal, fullscreen window 2880×1800, medium detail, Club, Dummy audio, scene and trim prefetch. These are window dimensions. Internal and presented pixels were not qualified. Compare the app at `edd023094` to this change. Each launch used a fresh private profile with warm import and OS caches. The [switch probe](../../../../research/performance/home_switch_probe.gd) used staged startup, 150 ms target focus and settled dispatch. The arrow cases used session paint seed 71 and the same five forward selections. The gallery case used five fixed cards. See the input rows for the selected vehicles and paints.

A temporary observer waited on frame_post_draw and recorded resident paths and active requests. The Settings case waited 350 ms at Home, selected the next vehicle, opened Settings, verified that it stayed on top, then closed it after the dwell. Scene counts include only retained scene paths at the end of the dwell. Times are first observations during that interval and exclude navigation. The two paired Settings and initial selector checks reversed version order on the second pass. Small samples cannot separate renderer, scheduling and thermal variation. Timing ends at the requested-state draw marker, without a pixel comparison.

The candidate also completed two 30-input bursts at requested intervals of 50 and 100 ms. Both returned to the starting vehicle. Each burst superseded 24 intermediate requests, drew six, and showed the final choice in 23.9 ms forward or 26.4 ms reverse. These measurements cover a warm return.

## Checks

Nine headless menu scripts passed, including 80 broker checks. They exercise overlapping reads, a click during background loading, pressure, cancellation and teardown. The paint test reported the intermittent four-object exit warning also seen on the previous version. A rendered Home → Fly → Home smoke completed with the GDScript reference backend selected for weather. This verifies the transition only. The runs do not qualify native flight performance, other hardware or exported builds.

AppRoot is a pinned [companion source](../../../../app/data/ai/companions/behavior-manifest.json). Renewed only its source hash and the aircraft profile's reference to the manifest. Manifest, profile, strict launch and restart, restore, session and manager checks passed. The three-companion Club run matched the [earlier M1 report](../../ai-companions/AFC-02-R6/2026-12-13-home-stream-renewal.json) byte for byte after 28,800 ticks (SHA-256 `da11d94cc1220c2e616aaf6d71239eedf0f7f5b1663ac7b01e04f7a4b77a697f`).

A separate seven-second wait on the Moonrunner left six scenes resident. Four consecutive selections promoted the predicted helicopter, quad, blimp and truck scenes. Resource waits were 34, 24, 22 and 25 ms respectively. Total waits to draw were 667, 173, 280 and 247 ms. No prebuilt startup models were available on this route.

After integrating the Club scenery update at `1254bcd15`, a separate import and Settings smoke retained seven scenes again. The fourth aircraft waited 24.6 ms for its scene and drew in 818 ms. The paired tables use the earlier scenery on both arms.
