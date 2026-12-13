# SC-RAINBOW R0c / R3 · A classic bow beyond the Club ridges

13 December 2026. The primary bow spans both slopes and the sky above the runway. The same optics produce a quieter rim in the Classic sky and a brighter one against darker cumulus clouds. Both views use the standard 50° pilot lens at 1.7 m above the field. The lens rain model reads 0 mm/h.

![The primary bow and faint secondary above the Club ridges under fair cumulus](cumulus.jpg)

[Classic sky at 0 s](dry.jpg) · [Forming at 76 s](forming.jpg) · [Full mountain arc at 96 s](classic.jpg) · [Fair cumulus with the shower gone](cumulus-dry.jpg) · [Player controls and photographic references](../../../plans/solar-rainbows.md#a-classic-rainbow-over-the-mountains)

## Capture and comparison

The [capture script](../../../../research/scenery/rainbow/mountain_view.gd) constructs the production sky, terrain, ridge meshes, tree belt, pilot camera and shower. The images use this reduced scene. The separate flight check launches the aircraft through the simulator. An additional graphical full-flight attempt initialized the native aircraft and Vulkan scene. A memory guard stopped it before image readback. The published JPEGs preserve the full frame of the reduced scene. Measurements use the original PNGs after the standard HDR-to-display readback conversion.

| 1920 × 1080, looking north at 12° elevation | Classic | Fair cumulus |
| --- | --- | --- |
| Sun and sky seed | Northern winter noon, Sun 15.46°, seed 1253 | 15 February at 12:12 UTC, 62° N, 0° E, Sun 15.49°, seed 25 |
| Native shower time, wet / dry | 96 s / 0 s | 0 s / 60 s |
| Peak extra display value in R, G, B (out of 255) | 43, 23, 12 | 129, 75, 38 |
| Red versus blue separation at the two flanks and crown, in display levels | 19, 35, 14 | 62, 83, 38 |

At each bearing the probes compare the outer 42.0° rim to the inner 40.9° rim, after subtracting the dry frame. In both pairs the dry and hidden images match byte for byte. The bottom quarter of the frame also matches between dry and wet. No pixel in any of the four PNGs reaches 254 in any RGB channel. In Classic, the crown at 76 s had 56% of the full outer-red display increment. The visible secondary is weaker and shows the reverse color order.

The headless Home → Fly check selected Northern winter noon through Home, then launched the native Ugly Stik. The measured Sun elevation was 15.46°. At launch the shower had no mesh. After 96.000 s of accepted simulation time, one mesh was visible with the stock Classic sky and factory seed. The check passed on the isolated Linux production installation (binary SHA-256 prefix `7670915ad2ad`) and again in the main project on the installed native binary `51dbb6e67efb`. The latter passed 18 positive qualification oracles, the deliberate fault control and 368 native-session checks.

The source at `07cbecdc7` includes the mountain shader (SHA-256 prefix `8b5321d5ab4f`), the native schedule (`bddd143baa47`) and the shared spectrum (`2331c97818bf`). Headless daylight controls also exercised a high Sun, a disabled solar disc, night, overcast and an orthographic camera.

The working scene used Godot 4.8-beta2 and Vulkan Mobile on Linux llvmpipe. The renderer interpolates sunlight across a single subdivided sheet 9 km north of the pilot. The shower density is art-directed. The measurement establishes the composition and timing on this renderer. The software driver emitted its existing dynamic vector extraction warning. A separate Forward+ regression reproduced all 17 existing rain and sprinkler PNGs byte for byte. Hardware frame cost, transparent cockpit and water ordering, and pilot tracking through the bow remain open.

## Reproduce

Start from an imported project with a current [qualified native installation](../../../../research/native-kernel/README.md#normal-flight-backend-selection). On a standalone host with a Vulkan display, choose a fresh scratch directory. Shared hosts use the [admission procedure](../../../../tools/testqueue/README.md).

```bash
run=$(mktemp -d)
engine=$(app/get-godot.sh)
script="$PWD/research/scenery/rainbow/mountain_view.gd"
for sky in classic cumulus; do
    args=()
    if [ "$sky" = classic ]; then args=(--time_of_day=winter_noon); fi
    OPENRC_MOUNTAIN_CAPTURE="$run/$sky" python3 tools/godot/run_checked.py --timeout 240 \
      --require-text 'SC-RAINBOW ridge failures=0' -- "$engine" --path app --audio-driver Dummy \
      --resolution 1920x1080 --rendering-method mobile --rendering-driver vulkan --script "$script" -- "${args[@]}"
done
OPENRC_MOUNTAIN_CAPTURE="$run/home" python3 tools/godot/run_checked.py --timeout 240 \
  --require-text 'SC-RAINBOW flight failures=0' -- "$engine" --headless --path app --audio-driver Dummy --script "$script"
```

To open the boreal scene directly, launch the stock flight and look over the mountains. The first shower arrives while the flight clock is running.

```bash
"$(app/get-godot.sh)" --path app res://main.tscn -- --quick-flight --weather=calm \
  --time_of_day=winter_noon --sky=classic --look_az=0 --look_el=12 --autozoom=0
```
