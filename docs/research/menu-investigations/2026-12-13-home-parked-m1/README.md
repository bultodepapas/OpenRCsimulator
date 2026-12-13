# Reusing parked models and textures on Apple M1

[UI-05 / UI-39 plan](../../../plans/instant-home-vehicle-switching.md) · [Prior comparison](../2026-12-13-home-stream-m1/README.md) · [Probe and case generator](../../../../research/performance/README.md#home-vehicle-and-paint-switching)

## Scope

Ángela ran Godot 4.8-beta2 (`cafc17a19`) on Apple M1 with Mobile/Metal, MetalFX, medium detail and Dummy audio. The probe requested fullscreen and 60 FPS and reported a 2880×1800 window. The display evidence does not establish the exact Metal drawable or reconstructed 3D dimensions. The control used `69764020f` and the candidate used `cd09b3d19` with the regenerated catalog in `2d06caa09`. Each run started a new process with private settings and warm import and OS caches. All times below use the input to the first matching 3D draw. The setup row, dwell time and subsequent frames are excluded from the sums. A resource callback or a quick update to the selected label cannot complete a sample.

## Ten real menu actions

Five [paired runs](timed-samples.csv) used the [same inputs](../2026-12-13-home-stream-m1/schedule.jsonl), `--switch-staged --switch-dwell-ms=400 --prefetch=scene_trim`. We alternated which version ran first. After a transport interruption the fifth candidate overlapped preparation for another build. The reported fifth candidate is the clean repeat with the original input files restored. The optional column comes from the separate three-run experiment described below. Every run staged two neighbours.

| Median | Control | Candidate | Candidate with three prepared imports |
| --- | ---: | ---: | ---: |
| First Home draw | 7.27 s | 7.21 s | 7.22 s |
| Additional startup preparation | 739 ms | 761 ms | 769 ms |
| First forward draw | 58 ms | 68 ms | 65 ms |
| Second forward draw | 74 ms | 75 ms | 75 ms |
| Third forward draw | 1,749 ms | 1,797 ms | 1,804 ms |
| Return to second neighbour | 24 ms | 23 ms | 23 ms |
| Avanti factory | 848 ms | 852 ms | 712 ms |
| Avanti Elan 35 | 806 ms | 681 ms | 684 ms |
| F4U factory | 2,835 ms | 2,808 ms | 881 ms |
| F4U Three Tone | 1,668 ms | 1,657 ms | 657 ms |
| MT8 factory | 327 ms | 327 ms | 329 ms |
| MT8 Azul Glaciar | 97 ms | 52 ms | 51 ms |
| Sum of ten waits | 8.52 s | 8.34 s | 5.28 s |
| First Home plus ten waits | 15.80 s | 15.55 s | 12.52 s |

Totals are medians of per-run sums. Ordinary imports saved about 2% on this route. Prepared variants saved about 38% relative to the control, with two of ten inputs targeting the same heavy aircraft family. This route cannot predict a whole-roster improvement of that size. The slowest observed draw gap still exceeded 880 ms in all three configurations.

## Stock tour

One [control](control-roster.csv) and one [candidate](candidate-roster.csv) used `--suite stock`, staged Home and 200 ms dwell after settling. The 68 appearances produced 67 measured selections per run. All drew successfully. The compatible subset pairs the same input rows across both runs, identified by the candidate's completed `repaint_commit` stage. The comparison includes the complete path from the menu action, including texture preparation and display. The smaller `repaint_ms` column measures just the final material work. Its median was 13.3 ms over the 22 completed repaints. Paint job counts are cumulative.

| Selections | Count | Median ms before → after | p95 ms before → after | Sum s before → after |
| --- | ---: | ---: | ---: | ---: |
| Material changes on the same root | 22 | 315 → 102 | 586 → 357 | 7.82 → 2.68 |
| Other paints | 31 | 488 → 472 | 2,017 → 2,118 | 27.67 → 28.87 |
| All paints | 53 | 346 → 216 | 1,944 → 2,042 | 35.50 → 31.54 |
| Row changes | 14 | 659 → 678 | 2,842 → 2,949 | 13.07 → 12.86 |
| All selections | 67 | 484 → 310 | 2,017 → 2,118 | 48.57 → 44.41 |

The stock tour used ordinary portable imports. Both staged two neighbours. Eleven of 22 compatible changes drew within 100 ms, up from three. Across the whole tour the count rose from three to thirteen. The slow tail and worst frame gap grew. The largest gap went from 774 to 864 ms. Peak sampled Godot static memory rose from 657 to 692 MiB and reported video memory from 1,856 to 1,928 MiB. Those counters can overlap on unified memory. A single tour cannot establish the size of a regression. First visits, alternative scenes and the 100 ms p95 remain open.

## Navigation while loading

The [burst and session-paint rows](other-samples.csv) use the probe's forward and reverse schedules at requested intervals of 50 and 100 ms. Each 30-input burst drew six selections and superseded 24. Both ended at a retained root. The last forward draw took 24.25 → 23.96 ms, and the last reverse draw took 23.41 → 23.30 ms. The dispatch interval column reports actual spacing. The [cold ending](followup-samples.csv) used the first five forward actions with 50 ms spacing. It ended on a P-51D cache miss in 763 → 784 ms. Both runs superseded two intermediate selections.

The first four navigation actions with `--switch-session-paint-seed=42` selected the same paints in both versions. The candidate drew the first two in 71 and 72 ms and returned to the second neighbour in 23 ms. Its cold third neighbour took 1,871 ms.

## Presentation and launch

A separate [capture run](visual.jsonl) covered 18 selections, including factory restoration and seven paint transitions. We sampled a six-pixel grid in the projected model rectangle, keeping the interior to the right of 58% of the screen to exclude the gallery. Of the sampled pixels, at most 0.02% had a difference above eight levels in any 8-bit colour channel between the two settled versions. The largest first-to-settled difference by the same threshold was 1.13% before and 1.14% after. This comparison covers sampled pixels only.

A separate Home → Fly → Home launch reached the flight draw in 5.61 s and returned in 842 ms. The selected weather forced the GDScript reference backend. This cycle checks the handoff only. Native flight performance and other devices remain unqualified.

## Rejected shadow experiment

Expanding imported triangle indices directly saved time on some meshes and cost more on others. None of the 15 default vehicles passed the combined comparison of ordered caster vertices, bounds, triangle count and articulated parts against the normal collector. The shipped path keeps that collector. A compatible repaint checks material caster membership before reusing the existing geometry.

## Prepared geometry

The new compact catalog contains 47 appearances across ten distinct geometry records (8,200,262 bytes). The renderer matched all 47 to fresh builds in reverse order (341 checks). A separate provisional macOS PCK qualified 29 of them (255 checks). Its other 18 appearances kept the ordinary live path. The final PCK matched 29/29 advertised appearances (269 checks), with eight distinct geometry records totalling 3,576,584 bytes. It also passed the native texture fixture with the three verified variants. A second export ran the two fixtures from a temporary main scene under the official macOS arm64 release template. Its 270 checks passed, including all 29 approved appearances. This covers the fixtures and exported resources. Unprepared assets can still require full geometry work after selection.

## Native texture experiment

The [offline cook](../../../../tools/home_preview/README.md) used `--compress` and a fresh verification process per appearance. Each row compares one portable load with one native scene load on this renderer. These timings exclude the menu, instantiation and first draw. The reservation includes the serialized scene, the inventory of distinct texture objects and headroom for copies and staging.

| Stock scene | Original → shared textures | Scene bytes | Reserved MiB | Isolated load ms |
| --- | ---: | ---: | ---: | ---: |
| Avanti factory | 20 → 17 | 11,687,555 | 182.63 | 168 → 76 |
| F4U factory | 28 → 6 | 20,730,468 | 141.31 | 1,831 → 93 |
| F4U Three Tone | 28 → 6 | 21,099,220 | 142.37 | 1,218 → 94 |

All three individual charges fit the 192 MiB budget. The queue cannot keep two of these together. The Extra 300 electric trial found no duplicates across 20 textures and failed the fresh-process comparison. It received no verification receipt and kept its portable asset. The optional scenes remain external build inputs. The repository and ordinary checkouts retain the original GLBs. An export must opt in with `OPENRC_HOME_NATIVE_TEXTURES` and pass the source, import, renderer, device and format checks.

For a separate [three-run trial](native-samples.csv), we used `stage_native_trial.py` on a disposable checkout to substitute only the three verified imports. Each run used the same ten inputs as the portable comparison. The input waits summed to 5.23, 5.31 and 5.28 s. Factory Avanti, factory F4U and Three Tone took 712, 881 and 657 ms respectively at the median. The first two forward changes remained staged. The original imports were restored before further runs. This estimates the benefit of prepared texture data on the same editor route. The actual packaged selector and independent flight GLB were exercised separately by the package fixtures.

## Verification boundary

Sixteen focused scripts passed on Ángela. They included 49 parked paint checks, 58 broker checks, 65 request checks, 144 cache checks, 314 gallery checks, 81 shadow checks and 2,187 vehicle paint checks. The repaint fixture uses a low aircraft-detail preset, compares fresh builds, returns to factory paint, delivers an obsolete callback and forces a lighting conflict. The UI fixtures still report the previously observed focus and ObjectDB warnings. After integrating upstream changes through `7f0d35c56`, we repeated the ten-input route (10/10 drawn) and the 49 repaint and 58 broker checks. The final cold ending used this integrated candidate. This is focused software and rendering evidence on one M1.
