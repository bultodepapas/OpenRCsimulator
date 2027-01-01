---
name: openrc-godtest
description: Run repeatable OpenRC vehicle scenarios, check toy fireworks on airplanes, the helicopter and the blimp and capture their effects, run mixed campaigns and performance tours, or interpret saved reports.
---

# OpenRC God Test

Use the source checkout's launcher. From the repository root it is `.\tools\godtest\godtest.cmd` in PowerShell and `./tools/godtest/godtest` on Linux or macOS. With that directory on PATH, the examples below work from any directory. The launcher uses the checkout's pinned editor for local runs. [Setup and commands](../../../tools/godtest/README.md#commands)

## Choose the workload

Check [host limits and benchmark turns](../../../docs/tools/test-hosts.md#benchmark-turns), including local runs. For multi-host requests, run complete tours on independent free targets in parallel. Wait for busy targets and follow each ticket through cleanup.

For a gameplay investigation, use the [multi-device playbook](references/gameplay.md). It covers Ángel and Ángela, both Linux GPU guests, Windows and Megatrón, with vehicle-specific runs, manual impact checks, temperature and focus checks, and cold versus warm comparisons.

To search the whole fleet for bugs, or to explain a freeze that happens only once, read [bug hunt](references/bug-hunt.md) first. It covers player settings, telling a test fault from a game fault, and finding first-use freezes.

- Use `godtest list --brief` to find scenario names. Narrow the list with `--family plane`, `helicopter`, `drone`, `car`, `airship`, `boat`, `glider` or `floatplane`. Pass a **scenario name** to `run` or `campaign`. Use `run --vehicle` to override the model within a compatible scenario.
- For [Club boats](../../../tools/godtest/README.md#club-boats), compare each drive on calm water and waves. Verify the hull, effects, energy source and ordered gates. For [boat paints](../../../tools/godtest/README.md#boat-paints), run `godtest run manta-electric-waves --paint arrecife --headless`. Check the installed paint and the selection on return to Home. Use [openrc-skins](../openrc-skins/SKILL.md) for visual checks.
- For Stik timing, use `godtest run stik-club` with automatic views and JPEGs off. Add `--no-captures` when reusing a saved manifest. For visual inspection run `godtest run stik-club --captures` and review the route and ten images in `report.html` even on PASS. Use `--camera fpv` or another single camera to skip the cuts and captures. Use `godtest campaign stik-club bisonte-ramp blimp-turn` for a mixed inspection. Select `bisonte-ramp-full` explicitly for stress and report damage.
- For retained standalone shadow timings, [recheck native pairs](../../../tools/godtest/README.md#inspect-standalone-native-shadow-pairs). Preserve unresolved deltas and distinguish viewer evidence from Godot flights.
- For [Compatibility resolution pairs](../../../tools/godtest/README.md#compare-fixed-and-adaptive-resolution), use `godtest campaign bisonte-drive nitro-drive blimp-cruise --cadence-pair 30 --sample-s 6`. Check `frame_pacing.cadence` for fixed and verified runs. Distinguish the policy recommendation, actual controller activity and measured gains.
- For shared graphics throughput changes, use `graphics-standard` for uncapped Stik and Avanti circuits, a drone hover and airship cruise. Verify the effective viewport, scale and VSync on each device. [Campaign and display mode](../../../tools/godtest/README.md#commands)
- To check every vehicle, use `godtest vehicles`, or name some: `godtest vehicles a10-thunderbolt neve-360`. Add `--vary` for different times, weather, skies and cameras. [What it does](../../../tools/godtest/README.md#every-vehicle-one-by-one).
- Use `quick` for the standard Stik, helicopter and drone smoke campaign. Use `campaign` for a requested vehicle order. Campaign options apply to every case. Run cases separately when they need different settings.
- Use `--dry-run` to inspect the expanded cases and configuration. For an execution request, run the chosen command without that flag and follow it to completion. Use `--headless` for a functional check and rendered mode for drawing, resolution or frame timing. For repeatable FPS and stutter measurements of the Stik, Avanti and Corsair, use `performance-tour` and its [measurement guide](../../../tools/godtest/PERFORMANCE_TOUR.md).

```sh
godtest list --family car --brief
godtest campaign mustang-pass helicopter-hover drone-hover bisonte-drive blimp-cruise --dry-run
godtest run nitro-drive --start runway --sample-s 6
```

## Check Corsair toy fireworks

Use the [fireworks scenario](../../../tools/godtest/README.md#corsair-fireworks) for bombs, rockets, smoke, flames, audio cues and confetti.

- Start with `godtest run corsair-fireworks --headless` for both launch paths on the default Corsair. Use `--fireworks bombs` or `--fireworks rockets` to isolate a failure.
- To compare airframes, add `--vehicle jensen-das-ugly-stik-60` or any airplane from `godtest list --family plane`, including `mega-stick-biplane`. All use airborne starts. Check `size_factor` and the contact height when an effect appears misplaced.
- Use `--vehicle xcell-60-research` for a pad takeoff and release in a daytime hover, or `--vehicle rc-blimp-5m` for an airborne blimp cruise. Both use calm Club Field. Check `rotor_hover` or `airship_cruise` for the release evidence.
- For visuals run `godtest run corsair-fireworks --captures`. Inspect the four images in `report.html` for flame alignment, smoke obscuring the toy, and confetti at contact. Repeat on airplanes or the blimp with `--time night` for exposure. Do not use capture runs for timing comparisons.
- Use `--salvo --firework-vfx high` for all six toys together. With `--firework-vfx reduced` or `off`, omit captures and expect zero particle instances with both sound events intact.
- Check `godtest report --latest --brief`, then `runtime.json` under `phases[].fireworks.launches` for the affected rack. Report the release and impact counts, surfaces and last cleanup tick. Review the launch path and contact height or proxy on a mismatch. Older runs without contact geometry and voice cleanup observations need a fresh run. Master is muted. Confirm audible balance in ordinary gameplay.

## Launch and interpret the result

1. **Launch once.** Honor the requested host. On [enrolled hosts](../../../tools/godtest/PERFORMANCE_TOUR.md#managed-host-admission), the worker owns the engine, snapshot and output. Keep the handle through teardown. Reconcile uncertainty before retrying.
2. **Standalone runs.** Use the printed output path or a fresh `--out`. For [long remote tours](../../../tools/godtest/PERFORMANCE_TOUR.md#launch-detached-and-poll), detach and log the process. Check `progress.json` with bounded waits. The default clear sky omits cloud cost. Use `--sky classic` for the player default.
3. **Check coverage.** Read `summary.json` or `godtest report --brief <run-or-suite-directory>`. Report the roster, phase outcomes, data validity, actual backend, renderer and resolution. Include braking speed and distance for cars, drift and hold time for helicopters, and distance and clearance for blimps. Separate scenario success from hardware qualification. `NOT_QUALIFIED` limits performance claims.
4. **Diagnose exceptions.** Follow the first cause into `execution.json` for supervisor faults, `bridge/engine.log` for engine failures, `runtime.json` and `events.jsonl` for driver state, or `trajectory.csv` for movement. Use [godtest fps](../../../tools/godtest/README.md#callback-fps-and-stutters) with a retained directory or `--latest`. Read `cases[].frame_pacing.active` and `phases[].peaks` with `--json`. Check short tails and capture overlap before attributing spikes. A lost display server requires a compositor check and [recovery](../../../tools/godtest/PERFORMANCE_TOUR.md#recovery-and-verification). Preserve failed attempts.
5. **Compare and retain.** Use [compact tour summaries](../../../tools/godtest/README.md#compact-tour-summaries) for paired suites. Link the retained [measurements and verdicts](../../../tools/godtest/README.md#measurements-and-reports). Record the output root and [snapshot dependencies](../../../tools/godtest/README.md#identity-and-isolation) for later cleanup.

## Retire a standalone snapshot

Follow the [cleanup rules](../openrc-cleanup/SKILL.md) on the owning host. Each scratch checkout can have its own multi-gigabyte cache. Point `--root` at the **output directory containing `snapshots/`**. Check the run record for a custom output root.

```sh
./tools/godtest/godtest clean --root "$output_root" --dry-run
```

The default keeps the newest complete snapshot. The cleaner skips leases it sees when listing entries. Coordinate a window without new launches against this root through deletion. A stopped suite can still need its snapshot for `resume` or `--snapshot`.

To include the last copy, preview again with `--keep-snapshots 0`. This can select **all** unleased complete snapshots regardless of age. Check every proposed removal against the cleanup rules before repeating the reviewed command without `--dry-run`. Verify the result on disk. Leave run reports and managed queue storage alone.
