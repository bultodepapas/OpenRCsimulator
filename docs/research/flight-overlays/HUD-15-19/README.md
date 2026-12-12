# HUD-15–19 · Selectable transmitter faceplates

Recorded 2026-12-12 with Godot 4.8-beta2, official build `cafc17a19`. Six model-specific shells, stick caps and thumbnails share one renderer. The M1 timing and six-model gallery used base `15490249f` and [these 61 application inputs](hud-inputs.sha256). The [faceplate plan](../../../plans/transmitter-faceplates.md) records the manufacturer sources, presentation rules and visual qualification targets.

## In the simulator

![Six transmitter HUDs displaying the same held flight sample](six-transmitters.jpg)

Each cell is a crop of the actual transmitter panel in a fixed-wing flight. Top row displays JETI DS-24 II, RadioMaster Pocket and RadioLink T16D. Bottom row displays JETI DC-16 II, RadioMaster TX16S Mark II and RadioLink T12D. Every LCD receives the same 98 ft AGL sample. The footer identifies the keyboard input independently of the selected body.

The gallery ran at 1920 × 1080 in a 1920 × 1080 X11 window with the Godot Compatibility renderer and Mesa llvmpipe. The flight resumed with the selected Pocket. The six-frame animation shows the actual reduced-motion preview at its center and endpoints, including the lamp test. [English picker](selector-en.jpg) · [Pocket during flight](pocket-in-flight.jpg) · [Animated stick and lamp test](pocket-motion.gif)

A separate 1080p flight launched from Home with Spanish saved as the interface language and units set to follow the language. The Pocket LCD, the enlarged preview and the flight data panel all showed 30 m above ground when Pause opened. [Spanish picker](selector-es.jpg)

## Flight behavior

| Boundary | Observation |
| --- | --- |
| Fixed-wing controls and state | The Stik Electric 6S flew a 240-tick deterministic four-channel tape in seven fresh sessions, once with O2 hidden and once per face. Each visible case loaded its actual shell, sampled sticks 60 times and refreshed numbers nine times across Controls, Flight and Power. All 1,440 per-tick comparisons matched byte for byte for commands and recorded state fields. The tape SHA-256 was `3b22b86bcf1b86880cc0081bb221168aeddf9d4339dd108eda9f1b4c7c1c264f`. The trajectory SHA-256 was `f4715a47378e3fb8bf4e0be58fbf11cc9af5c63aa5d40bfcd30b71e88a5ddd1e`. [Repeatable comparison](../../../../research/flight-overlays/check_faceplate_trajectory.gd) |
| Controls, telemetry and loss | 51 checks cover the catalog, rapid selection, legitimate zero, unavailable AGL, shared pack voltage, finite fuel, reset, virtual flap detents and controller loss. A bound switch is unknown through pause and reconnect until fresh OFF. Changing language updates the held LCD in automatic units and keeps an explicit unit selection. A direct flight can resume on keyboard. [Face tests](../../../../app/tests/test_transmitter_faces.gd) |
| Picker and persistence | 21 checks exercise Home → flight → Pause with O2 hidden, pointer and simulated gamepad selection, keyboard focus, reduced-motion stepping, pending selection on tab change or Back, saved model/page and an unchanged held flight. The existing overlay manager suite passed 221 checks. [Picker test](../../../../app/tests/test_transmitter_picker.gd) · [Overlay tests](../../../../app/tests/test_overlay_manager.gd) |
| Layout | A headless layout check exercised English and Spanish at 100% and 200% text scale, at 1920 × 1080, 2560 × 1600 and 1280 × 720. The tall TX16S and short DC-16 preview, choice controls and summary stayed within the scroll area's horizontal bounds in all 24 cases. Scrolling to the model picker brought the entire focused control into view. |
| Resource failure and teardown | Removing Pocket from a disposable imported project fell back to JETI on startup. Removing both produced working plain gimbals. Selecting a missing shell kept the accepted face. Corrupting a texture header produced the expected Godot asset errors and preserved the current selection. Freeing the manager during another cold request drained the engine token. |
| Packaged assets | A clean empty project mounted the ordinary macOS reference data pack exported on Linux. The catalog resolved all 18 textures, including six 360-pixel-wide shells, six 24 × 24 caps and six 48 × 48 thumbnails. Their source PNGs total 968,998 bytes. The Linux release exporter rejected the installed simulator kernel receipt because its mirrored sources differ. This run qualifies packaged asset resolution only. |

The [Pillow builder](../../../../tools/ui/build_transmitter_overlays.py) reproduced all 18 PNG files byte for byte with Pillow 12.3.0. The Linux flight checks selected the GDScript reference backend because the installed native receipt differed at `app/sim/environment.gd`. The renderer uses native Godot canvas items, font rendering, transforms and resource loading. All presentation reads occur outside the 240 Hz simulation step.

To repeat the trajectory comparison, run the command below from the repository root after importing the project. Use the configured host admission route where applicable. [Checked runner](../../../tools/shared.md#one-godot-script)

```sh
python3 tools/godot/run_checked.py --timeout 150 \
  --require-text 'FACE_TICK_RESULT comparisons=1440 errors=0' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/flight-overlays/check_faceplate_trajectory.gd"
```

## Apple M1 callback and selection measurements

Two baseline and two candidate processes flew the same airborne Ugly Stik tape on a MacBook Air M1 with 8 GB RAM, macOS 27.2.1 (26B131). Godot requested native physics and selected the reference backend because the receipt qualifies a different OS build. All processes used a 2560 × 1600 headless UI layout and a 60 Hz process cadence. Each window contained 96 changed-stick frames. State hashes matched at ticks 503, 911 and 1,319 across all four runs. [Source identities, method and per-run measurements](m1-headless.json)

| CPU callback, p95 across windows | Baseline JETI | Candidate JETI |
| --- | ---: | ---: |
| Stick update, visible | 10–14 µs | 18–42 µs |
| Stick update, hidden | 5 µs | 2–3 µs |
| Whole Pilot HUD, visible | 205–232 µs | 228–266 µs |
| Whole Pilot HUD, hidden | 213–215 µs | 206–228 µs |

Seven cold selections through the actual Pause picker took **16.46–20.60 ms** from the request to acceptance by the model and the preview. Only the selected full-size shell remained cached after each ordinary swap. A separate fixture deliberately retained the Pocket texture and measured **1.90 ms** for the resident selection. The timing ends before screen presentation.

The largest uncompressed base-level RGBA8 shell is 360 × 444 pixels, or 639,360 bytes. The two largest shells together account for 1,278,720 bytes during a swap. Each thumbnail adds 9,216 bytes and each stick cap adds 2,304 bytes. These sizes describe pixel payloads. Driver allocation, texture upload and temporary decoder memory require a rendered memory trace.

HUD-18 still requires presented-frame timing on target GPUs, native Retina output, input-to-photon measurement with a physical radio and pilot readability at the target sizes. Hardware-specific lamp identities need qualified bindings before they can represent live positions.
