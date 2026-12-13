# SC-RAINBOW R0c / R3c / R4c · The Club shower at dawn

13 December 2026. The previous Club material produced a barely visible patch at the right edge of the rain shaft. At the same eye, Sun and exposure, the revised material shows a short warm outer rim and a softer interior above the tree belt. The small size follows from the extent of the sunlit water. The original background is visible in both images. [Visual priorities and release gates](../../../plans/solar-rainbows.md#visual-priorities-after-the-first-playable-pass)

![Matched native-pixel crops of the same Club shower before and after at 16° FOV](club-comparison.png)

[Full 1920 × 1080 pilot view at 50° FOV](club-pilot.png). Look just above the trees near the horizontal center. The detail comparison uses a second Godot capture at 16° from the same eye. Each panel is a 624 × 400 pixel crop with its original color and brightness.

## What changed

- The finite storm volume samples the existing storm alpha texture at two scales. The pattern falls on the accepted simulation clock, with varying wet and dry regions across the arc. The three depth intervals filter across the pixel and along the visible rain column. An opaque hit shortens the last interval.
- A shared scene-linear source multiplier of 3 converts the peak-normalized optical table into an art-directed brightness. A previous trial at unity reached 11/255 in this view. The final setting reached 32/255. The phase table, its relative primary and secondary lobes, the solar input and the camera exposure were held fixed. This gain has no absolute radiometric calibration.
- The sprinkler now accumulates the neutral water column and a narrower coarse-drop column separately. The coarse fraction falls toward the plume edge and downstream. Its width is an artistic estimate. The shaded-spray PNG matched the original byte for byte.

## What the captures establish

The stock native Ugly Stik flight supplied the rain geometry, light and camera at accepted tick 12. Independent headless launches exported identical packet files (SHA-256 `9212118f2f11d79fc17ec028af8e1719be62d0a646b873d37c4da81305828e20`). The flight used the working checkout based on `546abf8c0`, ambient host script `a66915c6ac93` and native binary `8dd8239dab10` (SHA-256 prefixes). The rendered reconstruction uses the production Club sky, storm bank, terrain and tree belt. It omits the aircraft, cockpit, UI and population. The complete rendered flight reached the optical draw but was stopped before readback under memory pressure.

| Input | Value |
| --- | --- |
| Preset / local time | Distant Storm, seed 1253, Calm physical weather, 21 January 2026 at 06:56, reference location 0°/0°, UTC |
| Pilot / focus | Eye (0, 1.7, 0) m, azimuth 330°, elevation 3°. Rain center (−4964, 466.2, −8500) m |
| Light | 41.459° between the center ray and the antisolar direction; incident transmission 1.0, wetness 0.58, direct linear RGB (0.6484, 0.3247, 0.1584) |
| Time / exposure | 0.05 s accepted time, fixed tonemap exposure 0.6 for the Club reconstruction |
| Render route | Pinned Godot 4.8-beta2, Vulkan Mobile for the Club and Vulkan Forward+ for the isolated controls. Linux llvmpipe, 1920 × 1080 |

Peak is the largest absolute display-channel difference against the same frame with zero incident light. Colors remained within display range. At 50° the old material peaked at 9/255 and the candidate at 32/255. The candidate changed 2,900 pixels inside the projected 132 × 83 pixel box. At 16° the candidate changed 31,936 pixels inside a 428 × 264 box. At each FOV the two zero-light controls were byte-identical and zero pixels changed outside the box. The llvmpipe Mobile run reported `OpVectorExtractDynamic is not supported yet` while drawing the Club scene. The captures establish this software-rendered composition.

![Fixed-exposure rain at two times, double-bow control and sprinkler comparison](water-controls.png)

These are unretouched crops from the isolated 1080p Forward+ fixture. In the tall-water control both arches have a red edge toward the space between them. The sprinkler panels show the same water path. The wider dark-background fixture makes the change in wetness easier to see than the low-Sun Club view.

| 1080p fixture control | Result |
| --- | --- |
| Dry, shaded rain, view toward Sun | All three PNGs matched byte for byte |
| Same pose at 0 s and 16 s | Maximum sampled difference 116/255. Holding 16 s reproduced the frame byte for byte. Wrapping to 0 s reproduced the initial frame |
| Opaque obstacle before / inside / behind the wet volume | Maximum sampled changes over the matte foreground patch were 0, 90 and 137 display levels out of 255 |
| Primary and secondary | Four probes at 40.9°, 42.0°, 51.1° and 53.0° resolved the reversed color order. Directly regenerating the 2048-sample spectral resource matched the installed asset |
| Sprinkler | The lit plume gained local color. All six interior knots retained neutral water in shade. No color channel reached 255 in either revised daylight-water fixture |

The UV field uses the storm texture with its own projection. The three existing curtain masks do not describe a common three-dimensional droplet field. Spatially resolved cloud shadows, transparent-layer ordering, pilot/FPV tracking, depth convergence during pans and GPU cost remain open. Uranio did not respond over SSH, the Primis pool coordinator configuration was unavailable and Ángela's graphical login was locked. The scene has no hardware timing or Retina qualification from this review.

## Open the pilot view

On a standalone development host with native flight support, the normal scene accepts the same weather, date and pilot aim as the recorded opportunity. Look above the tree belt to the right of the shower.

```bash
"$(app/get-godot.sh)" --path app --resolution 1920x1080 --rendering-method mobile res://main.tscn -- \
  --quick-flight --aircraft=jensen-das-ugly-stik-60 --start=runway --physics-backend=native \
  --ambient-study=rainbow --weather=calm --sky=distant_storm --date=2026-01-21 --time-of-day=06:56 \
  --look_az=330 --look_el=3 --autozoom=0 --scene_detail=low --lake=off --landscape-upgrade=off
```

## Reproduce the matched captures

Use a checked-out, imported project with the pinned engine and an installed native kernel suitable for the host. These Bash commands target an unenrolled Linux development host with a Vulkan display. For shared hardware follow [host admission](../../../../tools/testqueue/README.md). Use a fresh scratch directory. The optional old-material comparison expands the previous shader include from the identified Git revision.

```bash
run=$(mktemp -d)
engine=$(app/get-godot.sh)
script="$PWD/research/scenery/rainbow/club_view.gd"
export OPENRC_RAINBOW_PACKET="$run/flight.bin"
python3 tools/godot/run_checked.py --timeout 180 --require-text 'SC-RAINBOW Club failures=0' -- \
  "$engine" --headless --rendering-method mobile --path app --audio-driver Dummy --script "$script" -- \
  --scene_detail=low --lake=off --landscape-upgrade=off

export OPENRC_RAINBOW_BASELINE_SHADER="$run/baseline.gdshader"
python3 - <<'PYSHADER'
import os, subprocess
from pathlib import Path
def previous(name):
    return subprocess.check_output(["git", "show", "546abf8:app/scenery/ambient/" + name], text=True)
include = "habitat_droplets.gdshaderinc"
source = previous("habitat_rain.gdshader").replace('#include "res://scenery/ambient/' + include + '"', previous(include))
Path(os.environ["OPENRC_RAINBOW_BASELINE_SHADER"]).write_text(source)
PYSHADER
OPENRC_RAINBOW_CLUB="$run/club" python3 tools/godot/run_checked.py --timeout 240 \
  --require-text 'SC-RAINBOW Club failures=0' -- "$engine" --path app --audio-driver Dummy \
  --resolution 1920x1080 --rendering-method mobile --rendering-driver vulkan --script "$script" -- \
  --scene_detail=low --lake=off --landscape-upgrade=off

OPENRC_HABITAT_CAPTURES="$run/controls" python3 tools/godot/run_checked.py --timeout 180 \
  --require-text 'ambient habitat regression: 0 failed' -- "$engine" --path app --audio-driver Dummy \
  --resolution 1920x1080 --rendering-method forward_plus --rendering-driver vulkan \
  --script res://tests/test_ambient_habitat.gd
python3 research/native-kernel/ambient_habitat_lut.py --check
```

[Club capture harness](../../../../research/scenery/rainbow/club_view.gd) · [Rendered water controls](../../../../app/tests/test_ambient_habitat.gd) · [Rain material](../../../../app/scenery/ambient/habitat_rain.gdshader) · [Spray material](../../../../app/scenery/ambient/habitat_spray.gdshader) · [Optical references and model assumptions](../../scenery-investigations/SC-RAINBOW-00/README.md) · [Storm texture provenance](../../../../app/assets/sky/weather/LICENSES.md). Screenshots were generated from the simulator.
