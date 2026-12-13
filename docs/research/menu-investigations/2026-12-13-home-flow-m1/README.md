# Sharing parked shadow geometry on Apple M1

[UI-05 / UI-39 plan](../../../plans/instant-home-vehicle-switching.md) · [Previous measurements](../2026-12-13-home-parked-m1/README.md) · [Switch probe](../../../../research/performance/README.md#home-vehicle-and-paint-switching)

## Where the stall came from

A live preview collected all triangle positions to draw one stationary silhouette. On Ángela a diagnostic read of the indexed surfaces alone took 429 ms on the electric Extra and 656 ms on the second monster truck. Assembling those streams took 17 and 10 ms respectively. Reproducing [Godot’s vertex rounding](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/math/triangle_mesh.cpp#L127) matched all 15 factory models in an isolated comparison, but still required the reads. Spreading them over 24 ms chunks reduced the longest gap on the third forward action from 893 to 373 ms while increasing input-to-draw time from 1.83 to 2.30 s. These pilot runs used an unfocused 1280×720 window. Neither experiment shipped.

The [parked collector](../../../../app/ui/home_preview_geometry.gd) shares immutable imported triangle buffers with the existing mask projector. Every eligible surface must cast. Moving parts, mixed materials and the meshes that determine the frame still use full collection. After measuring those meshes, Home checks that each remaining transformed box fits entirely inside the measured bounds. A second pass collects any that could extend the frame. The mask viewport disables mesh LOD for this representation. Each shared instance adds one proxy for the mask draw, with a limit of 512 entries for this path. Home keeps the existing three-model cache. Set `OPENRC_HOME_MERGED_SHADOW=1` before launch to use the original live collector. Prepared descriptors, custom skins and flight retain their existing paths.

## Visual verification

Using every mesh's transformed box to frame the mask lost precision on a rotated model. Sharing generated meshes also changed a thin feature at low sun. Both experiments failed the existing image checks. The [rendered check](../../../../app/tests/check_cooked_shadow_masks.gd) accepts `--parked` to compare the two collectors after gear extension and parking. It measures the 256×256 masks and the softened receivers over a neutral ground plane at 1920×1080. It uses vertical, oblique and low sunlight for every factory model.

All 391 checks passed on Ángela. Eleven of 15 models shared buffers. The [45 image comparisons](masks.csv) retained every triangle and the same bounds within floating-point tolerance. Minimum silhouette intersection over union was 99.86% or better. Every covered texel had coverage within one texel of its location in the opposite mask. Maximum normalized absolute error was 0.122% for the mask and 0.126% for the receiver. The checks cover these poses and lighting directions. Imported vertex positions can differ slightly from the rounded CPU stream.

## Catalog and regression scope

Regenerating the compact catalog preserved its ten geometry files (8,200,262 bytes) and matched 47/47 appearances against fresh source builds (341 checks). A provisional macOS PCK admitted 29/47 (255 checks). The final PCK matched 29/29 (269 checks). The other 18 use live geometry. This compares normal portable imports. No alternative texture payloads were installed.

Sixteen focused headless scripts ran on Ángela. They included 87 geometry checks, 65 preview requests, 144 cache checks, 49 parked paint checks, 2,187 vehicle paint checks, 314 gallery checks and the projected shadow, collection, deferral, ownership and cue suites. Some UI fixtures still emit the previously observed ObjectDB warnings on exit. Native flight timing, interactive pilot acceptance and other devices remain outside this evidence.

## Switching protocol

The control used the app at `6857642ef` with a fresh source catalog. The candidate applied the [Home changes](../../../../app/ui/home_scene.gd) in `4592b514c` to that same app snapshot and used its own fresh catalog. Both used the official Godot 4.8-beta2 build `cafc17a19` on Apple M1, Mobile/Metal, Dummy audio, private settings per process, a staged startup and warm import and OS caches.

Ángela’s desktop was locked. The normal focus check correctly suppressed predictive loading. To exercise this path in isolation, a disposable copy of the switch probe set `app.window_focus_probe = func() -> bool: return true` after instantiating AppRoot in both arms. The app itself retained all focus and memory checks. The locked session automatically selected low scene detail, which has no measured startup build allowance. The comparison explicitly set `OPENRC_SCENE_DETAIL=medium` and requested a 1920×1080 window and 60 FPS. Timings are from input dispatch to the first matching root at engine draw. They do not measure physical presentation or full-screen Retina performance.

## Stock tour

One [full stock tour per arm](stock.csv) used `--suite stock` and 200 ms of dwell after each settled selection. All 67 actions after setup reached a matching draw in each run. Each arm staged the same two neighbours. The paint subset uses the same 22 in-place repaints and 31 other changes in both arms. The table reports input-to-draw times, including resource preparation.

| Selection class | N | Median ms before → after | p95 ms before → after | Sum s before → after |
| --- | ---: | ---: | ---: | ---: |
| Vehicle rows | 14 | 599 → 587 | 2,737 → 2,555 | 12.06 → 9.92 |
| Same-root material changes | 22 | 92 → 92 | 186 → 195 | 2.24 → 2.22 |
| Other paints | 31 | 348 → 355 | 1,682 → 1,542 | 24.84 → 23.34 |
| All paints | 53 | 189 → 193 | 1,657 → 1,541 | 27.09 → 25.56 |
| All selections | 67 | 285 → 234 | 1,783 → 1,542 | 39.15 → 35.48 |

The geometry-to-commit intervals summed to 7.66 → 4.36 s. The longest draw gap fell from 889 to 649 ms. Three selections exceeded a 500 ms gap in the control and one did in the candidate. On the electric Extra the gap was 889 → 306 ms, and on Monster Car 2 it was 886 → 223 ms. The remaining long gap on the Turbo Lumber grew from 635 to 649 ms and occurred during construction. The worst new-vehicle draw still took 2.56 s, including 2.17 s waiting for the scene. The 100 ms goal remains open.

Peak sampled Godot static memory was 679 → 596 MiB and reported video memory was 1,775 → 1,711 MiB. These counters can overlap on unified memory. A single tour gives screening data. It cannot establish stable memory savings, per-vehicle percentiles or a general speedup for paints. In particular, the compatible paint route bypasses the new collector.

## Repeated navigation

Five pairs of fresh processes alternated order. The [ten actions](cases.jsonl) used 400 ms of dwell after each settled selection. Both arms drew all 50 timed inputs and staged two neighbours on every run. The [sample table](switches.csv) includes each action's worst draw gap, resource wait and geometry time. The following values are medians in milliseconds.

| Input | Draw before | Draw after | Largest gap before | Largest gap after |
| --- | ---: | ---: | ---: | ---: |
| First forward | 67 | 69 | 68 | 70 |
| Second forward | 71 | 71 | 72 | 71 |
| Third forward | 1,803 | 1,201 | 895 | 388 |
| Return to second | 20 | 21 | 21 | 22 |
| Avanti | 795 | 707 | 223 | 139 |
| Elan 35 | 697 | 696 | 670 | 670 |
| F4U | 2,684 | 2,557 | 258 | 195 |
| Three Tone | 1,581 | 1,460 | 271 | 272 |
| MT8 | 312 | 175 | 206 | 70 |
| Azul Glaciar | 48 | 45 | 29 | 26 |

The sum of ten waits fell in every pair. Its median fell from 8.06 to 7.01 s (13%). Including the first Home draw, the median of the per-run sums was 15.36 → 14.35 s. The first Home draw itself was 7.34 → 7.34 s including 769 → 784 ms of additional startup work. The median of the largest gaps per run was 895 → 670 ms. An expensive in-place paint draw now accounts for the largest gap on this route.

## Reversals and handoff

The [burst schedules](bursts.csv) used 30 forward actions at a requested 50 ms interval and 30 reverse actions at 100 ms. In each arm and direction, six selections drew and 24 were superseded. Both runs reached the requested final vehicle in each direction. The last forward action took 25.84 → 26.71 ms, and the reverse took 49.32 → 20.33 ms. The largest observed gap in the forward burst rose from 228 to 285 ms. In reverse it was 415 → 412 ms. These are single burst runs ending at retained models.

A separate Ugly Stik Home → Fly → Home cycle reached flight draw in 5.34 s and returned in 795 ms. The weather selected the GDScript reference backend. The return sample counted 14 orphan nodes, also observed in the previous cycle before this change. A single cycle checks the handoff and cannot establish a trend.

Raw checked logs and disposable comparison harnesses are retained locally under `tmp/home-flow4/`. The committed inputs and CSVs contain the timing samples and image comparison metrics.

## Integrated candidate

The upstream renderer changes through `4fb63c8de` changed the export source digest. A final cook reused all 17 verified full records and regenerated the compact index and package receipts. The source check again matched 47/47 and the final macOS PCK matched 29/29. The [integrated rerun](integrated.csv) staged two neighbours in 771 ms of additional work, drew all ten selections and spent 7.04 s in total selection waits. The first two forward actions took 57 and 69 ms. This rerun is separate from the five paired comparisons.
