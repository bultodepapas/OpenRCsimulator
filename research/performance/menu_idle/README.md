# Menu rendering experiments

These observers compare the same player journey on two revisions. They run outside the shipped game. The [measurement record](../../../docs/research/menu-investigations/2026-12-12-menu-performance/README.md) identifies the exact source bytes, hardware, results and rejected variants. Use the pinned engine, a complete checkout with aircraft authoring data, current imports, and a fresh profile and output path per process. On enrolled hosts, run inside the owning rendered attempt. [Checked runner and host admission](../../../docs/tools/shared.md#one-godot-script)

## Prepare the observers

From the repository root on Linux, reconstruct the historically measured loading observer from Git. The cadence and opt-in policy observers each extend that version. The input helper timestamps an external X11 Tab press and loads the system X11 and Xtst libraries. The only change to each reconstructed pacing script is how it locates that helper.

```sh
scratch=$(mktemp -d)
probes=research/performance/menu_idle
git show a44ea03fe:research/performance/loading_probe.gd > "$scratch/loading_probe.gd"
patch -s -o "$scratch/menu.gd" "$scratch/loading_probe.gd" < "$probes/menu.gd.patch"
for observer in pause_help warm held_aircraft; do
  patch -s -o "$scratch/$observer.gd" "$scratch/menu.gd" < "$probes/$observer.gd.patch"
done
patch -s -o "$scratch/return_memory.gd" "$scratch/warm.gd" < "$probes/return_memory.gd.patch"
patch -s -o "$scratch/cap.gd" "$scratch/menu.gd" < "$probes/cap.gd.patch"
patch -s -o "$scratch/policy.gd" "$scratch/menu.gd" < "$probes/policy.gd.patch"
cp "$probes/key.py" "$scratch/"
patch -s -o "$scratch/workshop_app.gd" "$probes/workshop_pixels.gd" < "$probes/workshop_app.gd.patch"
```

[The Pause UI patch](pause-ui.patch) contains the covered-label and status updates used in the isolated Pause comparison. Apply it with `patch -p1 < research/performance/menu_idle/pause-ui.patch` at `a44ea03fe` for the reference-baseline comparison. For the headless native control, apply it to `42a46daca` with a matching verified Linux kernel installed, then run `res://tests/test_ui_pause.gd`. Require both the completion marker and the observed `"backend":"native"` identity. [Linux source installation](../../native-kernel/README.md#verification-and-local-installation)

## Run the comparisons

Use a fresh absolute output filename in an existing directory. For the measured 1920×1080 Linux journey, the engine arguments inside the checked runner were:

```sh
--display-driver x11 --audio-driver Dummy --rendering-method forward_plus \
  --resolution 1920x1080 --path /path/to/app --script /path/to/menu.gd -- \
  --output=/path/to/fresh.json --cycles=1 --input=keyboard \
  --prefetch=scene_trim --dwell-ms=5000 --start=runway
```

| Observer | Completion marker | Reproduce and interpret |
| --- | --- | --- |
| `menu.gd` | `loading probe: 1 Home/Fly cycles` | Alternate baseline and candidate across five pairs of fresh processes. Match Home, Pause and Help over Pause by name. Join process CPU and board power samples by each 30-second window's start and end wall time. |
| `pause_help.gd` | `loading probe: 1 Home/Fly cycles` | Use the same journey and arguments. This observer omits the 30-second Home sample and saves the chronological frame intervals after each flight-menu window. Use identical arguments and private profiles in both arms. |
| `warm.gd` | `loading probe: 6 Home/Fly cycles` | Set `--cycles=6`. The first journey primes the process. Each of the five scored journeys measures 5 seconds per view and runs four Pause → Help → Pause → Continue circuits. Compare ticks, first post-draw, pilot camera and the resource counts after returning Home. |
| `return_memory.gd` | `loading probe: 13 Home/Fly cycles` | On Linux, set `--cycles=13` and run the candidate first. After priming, record 12 returns and a final eight-second Home dwell. Compare resident, proportional and private process memory from `/proc` alongside Godot object counts and video memory. |
| `held_aircraft.gd` | `loading probe: 1 Home/Fly cycles` | Run on the candidate with the same journey arguments. Two inspection cameras draw the paused flight's Stik in its own world against a fixed background. Each view alternates the candidate and original setters, then captures the empty background to verify the model occupies the crop. The PNGs are written beside the report. |
| `cap.gd` | `menu cap: 32 focus responses` | Use the journey arguments above. The diagnostic temporarily controls cadence and parks resolution adaptation. Each of four windows sends eight external Tab presses and checks the changed focus at post-draw. |
| `policy.gd` | `production cap: 8 keyboard focus changes` | Use identical production files in both launches. Run with the variable unset and then with `OPENRC_MENU_IDLE_CAP=1`. Keep the real resolution controller active. Compare the cap, scale, readiness, external input timestamps, and first visible focus response. |
| [retained_home.gd](retained_home.gd) | `Home retained experiment complete` | Use a visible Vulkan renderer with `-- --output=/path/to/fresh.json --window-ms=30000`. Compare live root, retained child, and live child on the same camera. Inspect the per-target GPU timestamps, the Stik crops and the first result after selecting the Corsair. Readbacks occur between windows. |
| [workshop_pixels.gd](workshop_pixels.gd) | `Windows Workshop observations complete` | On Linux or Windows, supply a visible 1920×1080 renderer and no script arguments. Compare the 12 stationary samples after Creator, 12 playback samples, camera and target size, and the same-backend day/orbit/night image hashes. |
| `workshop_app.gd` | `Workshop checked through AppRoot; requesting normal Quit` | Supply `-- --output=/path/to/fresh.json`. AppRoot opens Workshop after initializing its world and shader clock. Require successful process exit after the normal Quit request. |

Godot post-draw marks submission of the changed frame. Physical keyboard, radio, audio and scanout measurements require the relevant device.

On an admitted Apple Silicon host, use the macOS display driver and Metal renderer with the built-in panel in fullscreen. Record panel pixels, logical points, the active backing mode, the actual Metal drawable and the internal 3D target separately. The menu observer reports viewport coordinates. Platform measurements supply the drawable and internal target. [M1 operating guide](../../../docs/tools/macos-m1.md) · [Apple display contract](../../../docs/plans/apple-silicon-performance.md)
