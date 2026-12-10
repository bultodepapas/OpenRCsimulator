# Menu performance tests and release evidence

UI-34c / DT-11a · UI-FS · VQ-07h I2 · [Phased plan](menu-performance.md) · [Native loading checks](menu-native-loading.md#4e-native-merge-conditions)

Use the smallest check that can falsify the proposed change. The first section works offline with Python 3. Run commands from the repository root in Bash. Use the [configured test pool](../../tools/testqueue/README.md) for compatible independent scripts and the owning admission route for enrolled machines. Use the standalone examples only where local execution is allowed. Preserve terminal logs, failures and the run identity. Keep generated evidence outside the app tree.

## Offline check in a checkout

```bash
python3 research/performance/test_menu_loading_summary.py -v
held=docs/research/visual-quality-implementation/VQ-01c/loading/world-resource-hold-2026-11-18/reports
python3 research/performance/menu_loading_summary.py \
  "$held/hold-r1.json" "$held/hold-r2.json" "$held/hold-r3.json"
```

[The reader](../../research/performance/menu_loading_summary.py) groups first and repeat cycles from [existing probe JSON](../../research/performance/loading_probe.gd#L154-L230). Pass one role, workload and build at a time. Keep an external manifest for revision, binaries, actual physics backend, power, audio, cache preparation, focus and any details absent in the probe. The script cannot authenticate these. Per-pair analysis requires a separate invocation for each process in a pair.

**Reference check from the archived [Windows reports](../research/visual-quality-implementation/VQ-01c/loading/world-resource-hold-2026-11-18/README.md).** RTX 3090, Compatibility, 1080p, airborne Stik, Club, prefetch off, zero requested dwell, automatic controls. The following values validate the reduction against [the earlier independent calculation](../research/loading-screen-responsiveness/2026-11-28-windows-loading.md#checks-against-earlier-evidence). They describe that historical build only.

| Group | Cycles / gaps | Median feedback | Median of cycle p95s | Largest gap | Count above 33 / 50 / 100 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| First in process | 3 / 1,051 | 17.297 ms | 38.352 ms | 608.084 ms | 59 / 38 / 29 |
| Repeat | 6 / 339 | 14.269 ms | 239.6455 ms | 284.471 ms | 93 / 63 / 46 |

Compute nearest rank `ceil(0.95 × n)` within each cycle, then take the median of those values. Pool strict exceedance counts. Read `fly_sync_ms` separately because [the handoff window](../../research/performance/loading_probe.gd#L123-L135) starts after synchronous button dispatch. A slow handler can precede an otherwise clean gap distribution. Shorter launches can have fewer intervals and a higher p95. Read the maximum and the full journey as well. Repeated stage names are summed **within** each cycle. The stage ranking reports median when present, worst and coverage. An absent stage is unknown. Older records omit checkpoint waits. Keep those cohorts separate.

For example, the archived median `Preparing flight scene` elapsed work was 2,517.611 ms on first Fly and 7.092 ms on repeats. `Preparing contacts` was 302.582 and 107.2425 ms. These include stage-level waits. They cannot identify a C++ bottleneck. Recheck the ranking under current production settings before choosing work.

The reader rejects mixed recorded configurations, duplicate receipts, camera observation, paused or held starts, failed cleanup and invalid timing inputs. Keep rejected runs in the campaign ledger together with the reason. Never silently replace them with a faster sample. An unpaused first draw leaves first accepted command and physical display latency unmeasured.

## Scale regression

Use the [pinned engine](../../app/get-godot.sh#L4-L12). For a fresh standalone checkout, import once. [The checked runner](../tools/shared.md#one-godot-script) catches engine errors even when the process returns zero. Check the runner's `ok` and log for every run.

```bash
godot_bin="$(app/get-godot.sh)"
"$godot_bin" --headless --path app --audio-driver Dummy --import
probe="$PWD/research/performance/menu_resolution_probe.gd"
python3 tools/godot/run_checked.py --timeout 90 -- \
  "$godot_bin" --headless --path app --audio-driver Dummy --script "$probe" --check-only
python3 tools/godot/run_checked.py --timeout 90 --require-text 'Menu scale probe: cases=16' -- \
  "$godot_bin" --headless --path app --audio-driver Dummy --script "$probe" -- --inspect
```

[The probe](../../research/performance/menu_resolution_probe.gd) reuses the [120 Hz fixture](../../app/tests/test_home_render_budget.gd#L37-L57). It drives four uninterrupted controls and 16 interruptions across two base scales (1.0 and 0.9), two trial steps, cover or focus loss, and settling or mid-sample. Equal frame cost must reject the first provisional reduction. When step one is already proven and step two fails, keep only the first. Every exit must restore the user's base.

**`--inspect` reports deviations and can exit successfully with a defect present.** Run the following strict check before and after the [candidate patch](menu-performance.md#1a-finish-interrupted-resolution-decisions). Expect it to reject the audited defect. The corrected version must pass both commands.

```bash
python3 tools/godot/run_checked.py --timeout 90 \
  --require-text 'cases=16 deviations=0 fixture_errors=0 mode=--verify' -- \
  "$godot_bin" --headless --path app --audio-driver Dummy --script "$probe" -- --verify
python3 tools/godot/run_checked.py --timeout 90 --require-text 'Home render budget:' -- \
  "$godot_bin" --headless --path app --audio-driver Dummy --script res://tests/test_home_render_budget.gd
```

**Branch preparation check, 10 December 2026.** Linux headless Godot 4.7.2, Dummy audio, isolated project with the audited fixture and dependencies. Inspection found 16 deviations and zero fixture errors. Strict mode rejected the original. In a disposable copy with only the two-line change it found zero deviations and zero fixture errors. The stock fixture passed 36/36 on both. This script checks policy transitions. Repeat on 4.8-beta2 and visually inspect a real covered Home before closing the issue.

## Focused regressions

With a configured pool prefer `sim_test_run`. This [CLI fallback](../../tools/testqueue/pool.py#L2631-L2638) runs a single compatible example. Select the required OS. A queued run still needs its terminal result.

```bash
python3 tools/testqueue/testctl.py pool run --platform linux \
  --script res://tests/test_workshop_preview.gd --require 'workshop preview checks: 0 failures'
```

The linked tests are starting points. The right column specifies additional cases for the implementing patch. Use each script's actual success marker and diagnostic checks. An example marker for a different test is unsafe.

| Change | Start with | Add or verify |
| --- | --- | --- |
| 1B–C · Workshop | [Preview](../../app/tests/test_workshop_preview.gd#L304-L310), [preview cache](../../app/tests/test_ui_home_preview_cache.gd) | Same-size Creator return without camera motion, hidden again before deferred rearm, playback on reveal, compact switch, light-layout invalidation. Count actual rendered passes separately. |
| 2A / 2E · Statistics | [Home](../../app/tests/test_ui_home.gd), [records](../../app/tests/test_ui_statistics.gd), [delete](../../app/tests/test_statistics_delete_ui.gd) | Compare all displayed fields to full queries. Switch airplane → car → ES. Force a failed store, delete selected history, verify pending write, return and relaunch. |
| 2B · Settings | [Settings](../../app/tests/test_settings_ui.gd), [screen stack](../../app/tests/test_ui_screen_stack.gd) | Count summary, expanded report and configuration reads separately over 30 s. Trial, stall, focus loss, SDK change, timeout and restore. Test on Pause too. |
| 2C–D · Input and sound | [Layout](../../app/tests/test_ui_home_layout.gd), [radio](../../app/tests/test_radio_menu.gd), [controller](../../app/tests/test_controller_integration.gd), [audio](../../app/tests/test_menu_audio.gd) | Rapid A → B → C including a failed B, search, localized labels, held Accept, unplug/reuse ID, stale release, dynamic and reparented control, first cue exactly once. |
| 2F / 4 · Ownership | [Preparation](../../app/tests/test_home_flight_preparation.gd), [trim](../../app/tests/test_launch_trim_cache.gd), [transaction](../../app/tests/test_flight_loading.gd) | Busy through adoption, latest intent wins, duplicate Fly, Cancel before and after detach, invalid asset, Quit during drain, rejected candidate and clean retry. No new committed preference after failure. |
| 3 · Scene lifetime | [Home layout](../../app/tests/test_ui_home_layout.gd), [real flight capture assertions](../../app/tests/capture_ui.gd#L393-L406) | No blank frames, correct active camera, no old Home scene in flight, held flight behind the loading surface, clean rollback, latest display policy after resize. |
| 4 · Native | [Kernel matrix](menu-native-loading.md#4e-native-merge-conditions) | Exercise reference, actual native and intentional rejection separately. Include installed and packaged paths, exact replay and unchanged physical results. |
| 5 · Pause | [Pause](../../app/tests/test_ui_pause.gd), [magnifier](../../app/tests/test_camera_magnifier.gd), [telemetry](../../app/tests/test_telemetry_app.gd) | Compare frozen checkpoints across nested pages, disconnect controller, move camera, toggle inset, change device/bus, resume. Verify alerts and consent. |

## Rendered Home and Fly

**Normal launch.** Use the no-argument startup and a private profile to capture process launch → first brand → usable Home. Observe presented output externally for loading feedback, wake and the first accepted command. The [loading probe](../../research/performance/README.md#homefly-loading-and-lake-geometry) instantiates AppRoot and emits Fly. It bypasses the intro and physical controls. The [standalone Home capture](../../app/tests/capture_ui.gd#L339-L364) also bypasses AppRoot. Keep both as scoped checks.

**Standalone rendered sample.** Use an admitted, prepared desktop, one visible renderer at a time and ordinary audio. This smoke example creates a fresh directory with two reports. Each process gives one first and five repeat cycles. It is not the entire campaign. Use a private environment and the [scratch policy](../TOOLS.md#scratch-and-caches) of the host.

```bash
set -e
godot_bin="$(app/get-godot.sh)"
mkdir -p "$PWD/tmp"
run="$(mktemp -d "$PWD/tmp/menu-check.XXXXXXXX")"
for dwell in 0 5000; do
  python3 tools/godot/run_checked.py --timeout 600 --require-text 'loading probe: 6 Home/Fly cycles' -- \
    "$godot_bin" --path app --windowed --resolution 1920x1080 \
    --script "$PWD/research/performance/loading_probe.gd" -- \
    --output="$run/dwell-$dwell.json" --cycles=6 --input=keyboard \
    --aircraft=jensen-das-ugly-stik-60 --start=airborne \
    --prefetch=scene_trim --prefetch-delay-ms=350 --dwell-ms="$dwell"
  python3 research/performance/menu_loading_summary.py "$run/dwell-$dwell.json"
done
```

Check actual viewport pixels, renderer, backend and audio. The [probe default](../../research/performance/loading_probe.gd#L23-L32) is `off` and the [rendered app default](../../app/app_root.gd#L185-L193) is `scene_trim`. Keep `off` as a separate diagnostic. Use `--observe-camera` on a fresh diagnostic run only. Its readbacks perturb timings. Do not reuse output or sidecar paths. A failed attempt may leave only a log. Keep it.

**Idle and wake.** Record 30 s for each of settled Home, UI-only interaction, Help, Settings → Sound, Workshop still, Workshop playback and minimized Home. Start once aircraft, paint, camera and budget are stable. Repeat with a heavy jet and Corsair by day and night. Record work per wall second and first event → visible response. The [graphics ladder](../../research/performance/graphics_ladder/ladder.py#L544-L562) samples Home before selecting its later flight aircraft. Verify the actual selection and target viewport. Log both root and child scales when testing retention. Use a GPU trace for 3D passes. Process intervals alone cannot establish savings.

**Regression tour.** Preview the [existing three-aircraft tour](../../tools/godtest/PERFORMANCE_TOUR.md#run-the-complete-workload) with `python3 tools/godtest/godtest.py performance-tour --dry-run --repeats 3`. Follow its admitted execution route, then inspect the saved run with `python3 tools/godtest/frame_phases.py "$SUITE" --phase loading --json`. Inspect Home and menu phases separately. Preserve [draw progress](../../tools/godtest/render_evidence.py#L98-L136). A retained 3D layer can coexist with a drawing UI. Record zero-draw low-processor experiments separately.

## Acceptance and review

- **Match conditions.** Start at 1920 × 1080 on Windows RTX 3090 and Intel UHD 630 Linux. Qualify Apple Silicon at the panel's native Retina target. Then above 1080p and finally 720p. Record output, drawable and internal pixels, refresh, power, VSync, cap, driver, OS, build and actual renderer. Separate Forward+, Mobile and Compatibility.
- **Match journeys.** Alternate A/B then B/A for at least five fresh-process pairs and five warm repetitions per candidate with at least 20 transitions for cadence. Separate immediate from settled launches. Include Club and Green, runway and airborne, electric and fuel, Stik, heavy imported jet, Corsair, day and night. Check EN/ES, reduced motion, keyboard, controller and radio. For shared changes add Natural Random, Workshop trial, rotorcraft, ground and blimp routes.
- **Compare image and interaction.** Save matched baseline and candidate lossless crops of the propeller, tail, decals, gear contact, shadows, lights and sky. Compare stable captures at equal pixels, assess temporal output after convergence, inspect changes on the first visible frame. No stale selection, quality loss, stuck input, wrong focus or extra transitions.
- **Use [the existing gates](home-to-flight-loading.md#acceptance-and-stop-conditions).** Home usable ≤5 s process-cold / ≤3 s warm, first loading draw ≤100 ms, Fly interactive ≤2 s, loading p95 ≤33 ms, account for every main-thread slice over 100 ms. Report all misses, maximums and counts over 33/50/100 ms. Record post-warmup node, orphan, RAM and VRAM trends for 20 transitions. Keep the separate DT-12 soak and package checks open until run.
- **Judge the complete workload.** Follow [VQ-01c](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c). Require improvement beyond paired variation and at least 5% on the affected complete workload, or removal of a named reproducible hitch or memory defect. Report per-pair changes, worst case and observer-off controls. Correctness repairs use their behavioral checks without a speed claim. Reject a gain that moves a stall to launch, first input, audio, smoke, crash, return or Quit.

### Copy into the review

```text
Patch / owner / baseline SHA / candidate SHA / revert point
Hypothesis / primary metric / affected routes / setup and cache identity
Engine and package hashes / actual backend and reason / renderer and host
First vs repeat / dwell / paired values and deltas / worst / rejected attempts
Image pairs / recording and timestamp source / input and controller observations
RAM, VRAM, nodes and orphans across cycles / observers on and off
Tests and terminal results / replay identity when applicable / open platforms
Decision and reason / next smallest action
```
