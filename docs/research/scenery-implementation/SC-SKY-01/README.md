# Native ambient scenery at the Club

**13 December 2026.** The stock airplane flight can display a balloon, scheduled traffic, night signals and finite water effects under a developer option. These are presentation objects. The flight simulation owns the 240 Hz clock, weather and aircraft state. Gate SC remains open. [Qualification contract](../../../SCENERY-PLAN.md#native-sky-passes) · [Pixel measurements and frame hashes](measurements.json)

## Run a study

Use the pinned editor with the matching native stage installed. On a standalone host, this opens the stock Ugly Stik in the Club scene with a forced eastbound pass.

```sh
"$(app/get-godot.sh)" --path app --rendering-method forward_plus --resolution 1920x1080 res://main.tscn -- \
  --aircraft=jensen-das-ugly-stik-60 --physics-backend=native --weather=calm --sky=clear --ambient-study=jet-east
```

Check the console for `ambient study bound class=OpenRCNativeAmbient`. The owner checks the actual native flight backend, the bundled Club field and scenery, the weather model and the renderer. A scripted flight, Workshop trial, replacement layout or active RC track fails admission. OpenGL Compatibility admits the witness. The field subjects use Mobile or Forward+. Ordinary flights default to off. Shared hosts use their admitted launch routes. [Flight entry point](../../../../app/scenery/ambient_sky.gd) · [Native installation](../../../../research/native-kernel/README.md) · [Host admission](../../../../tools/testqueue/README.md)

| Study option | What to look for |
| --- | --- |
| `witness` | A magenta triangle on the primary camera. This exercises native dispatch and presentation independently of the field subjects. |
| `balloon` | One full-size envelope, suspended basket and burner in the northern corridor. `--ambient-skin=0` through `5` select the six cloth patterns. |
| `traffic`, `jet-east`, `jet-west`, `ice` | Scheduled clear-sky traffic or a forced pass. The contrail can remain in view after the aircraft leaves. |
| `blackbird`, `meteor`, `disc` | Forced crossing, shooting star or disc. Twilight, clear sky, camera direction, admission and reduced-flash controls affect what appears. |
| `fireflies`, `rainbow`, `spray` | High-detail meadow at dusk, a sunlit rain shaft, or low flight near the irrigated pasture. Each requires its own weather, support and viewing geometry. |
| `combined` | All eligible study subjects share the grant. `--ambient-draws=0` through `8` adjust the developer allowance. `--ambient-seed` selects the scenery sequence. |

## Implementation and limits

| Track | Implemented | Evidence still needed for promotion |
| --- | --- | --- |
| [Balloon](../../../plans/ambient-balloon.md) | Native horizontal drag, heat, buoyancy, bounded burner pulses, displayed interpolation and sample drain. The solo route checks the installed Club obstacles against its swept corridor. Three original, one-surface meshes share six skins. A separate two-slot transfer fixture exercises reservation, crossfade, ordinary departure and clearance revocation at a fixed view. | Pilot and FPV footage of the complete solo exit and each handoff, signed lens and weather coverage, automatic successor admission, optional layer-return forecasting and hardware cost. |
| [Airliner](../../../plans/ambient-airliner.md) | Seeded schedules, separate air and ground tracks, clipped independent ice geometry, subpixel coverage and viewing sectors for the lamps. | Moving-camera readability and terrain occultation with the RC aircraft present, upper-wind and ice calibration, measured cost. |
| [Night sky](../../../plans/ambient-night-lighting.md) | Burner and cloth response, integrated airliner pulses, moonlight input and one finite-duration meteor. Reduced flashes suppress transient emission. | Sunset and moonless moving footage, normal adaptation, aircraft-light priority and pass isolation on each renderer. |
| [Blackbird](../../../plans/ambient-flyby.md) | Forced rigid silhouette. The native timing fixture computes a pressure arrival and emits one cue for a witnessed crossing. The presentation fixture exercises a short Environment-bus voice. | An automatic reservation across sessions, corridor and flight-phase eligibility, an acknowledged live listener and output-device latency, mix and pilot review. |
| [Fireflies](../../../plans/fireflies.md) | Four candidate meadow patches checked against retained High vegetation, rough ground and fixture clearance. A single batch receives the lit flyers and delayed replies. Per-ID schedules use accepted time. | Dry reed-bank support, landing-light cross-checks, moving foliage and pilot/FPV occlusion. |
| [Rain and irrigation](../../../plans/solar-rainbows.md) | One 2,048-sample spectral lookup for wet rain and spray. The rain proxy reads the installed storm geometry. The sprinkler follows a retained sheared-pasture vertex and finite droplet paths under steady wind. Opaque scene depth clips the light reaching the eye. | Reproducible unforced sunlit storm, moving-cloud calibration, gust history, transparent ordering and close flight acceptance. |

The developer host checks session and source identity, accepted tick range, view serial and draw allowance. Its native weather domain supports steady, uniform conditions. Unknown inputs withhold the dependent subject. Qualification still requires longer on/off flights, combined allocations and actual primary and secondary draw counts through restart, lens changes, reflections, magnification and ray tracing. [Binding](../../../../research/native-kernel/src/nk_ambient_binding.cpp) · [Shared acceptance criteria](../../../SCENERY-PLAN.md#qualification-tools)

## Flight backend and lifecycle

The Linux x86-64 package passed the 18 native parity oracles and detected the deliberately changed solver in the negative control. The two Linux verification manifests had the same SHA-256. A headless stock flight using the admitted native binary bound the witness at tick 0. It checked withdrawal and restoration of a draw grant, a 12-tick batch, a camera cut during pause, accepted and rejected checkpoint restores, stale-generation rejection and reattachment. The witness reported seven evaluations, one accepted batch and zero failures. [Flight witness](../../../../research/scenery/flight_witness.gd) · [Verified binary and manifest hashes](measurements.json)

The Ugly Stik and Avanti each produced 961 identical CSV rows in paired headless flights with the study off and with the witness enabled. All headers matched after excluding the creation timestamp. A second pair for each aircraft compared the complete combined study against off at High detail in clear weather. The normal trace path advanced the native scenery in 12-tick batches. All 961 data rows and all headers except the timestamp matched within each pair. All flights used the binary identified above. The native-session suite passed 368 checks, and the planar-reflection contract passed 75. The additional God Test smoke campaign stopped before launch when its frozen snapshot exceeded the available disk space. [Per-aircraft flight record hashes](measurements.json) · [Native session regression](../../../../app/tests/test_native_session.gd) · [Reflection contract](../../../../app/tests/test_lake_planar_reflection.gd)

A separate headless test opened the normal High-detail Club flight with all study owners. At an explicit 1920 × 1080 viewport and tick 12 it found five habitat anchors and submitted the balloon. With the allowance reduced to zero on that same tick the presenter withdrew the entire draw. [Combined native flight test](../../../../research/scenery/flight_effects.gd)

## Witness in the Club flight

The real Club scene rendered the native witness at accepted tick 240 in OpenGL Compatibility on llvmpipe. With the view fixed, enabling the witness changed 2,488 pixels. Every difference lay inside its 74 × 65 pixel bounding box. The renderer reported 93 draws and 108,222 primitives in the control, and 94 draws and 108,223 primitives with the triangle visible. A separate live run kept the witness visible for all 90 sampled frames across accepted ticks 23–1103. This pair used Low detail, the pilot camera at noon, calm weather and disabled optional lake and landscape upgrades. The source PNGs were compared before the full-size witness frame was encoded as JPEG. [Capture options, frame hashes and bounds](measurements.json)

![Magenta native witness above the treeline in the 1920 by 1080 Club flight](club-witness-1080.jpg)

## Balloon handoff fixture

The two-slot study fixes the Club pilot camera at 50° vertical FOV and 1920 × 1080, with 1.5 m/s westward wind. It requires two reserved Far slots and weather/field clearance through tick 269132. The outgoing balloon reaches zero coverage before its ID retires at tick 118412. The successor is visible in the fixed view at tick 150732. Each Far-only slot now loads just the 540-triangle mesh. The Mid and Close meshes together contain another 8,528 triangles. All three Vulkan control PNGs were byte-identical after limiting the resident geometry. The headless Godot scene accepted both presenter slots through tick 150732. The standalone C++ regression checked six handoffs, the skin cycle, the presentation drain and ordinary departure when a reservation fails. The normal developer flight option selects the solo route. [Transfer director](../../../../research/native-kernel/src/ambient_balloon_transfer.hpp) · [Native regression](../../../../research/native-kernel/ambient_balloon_transfer_test.cpp) · [Fixed-camera scene and capture](../../../../app/tests/test_ambient_balloon_transfer.gd)

The dedicated scene also rendered the complete before, concealed and successor views over the Club with OpenGL Compatibility at Low detail. Against matched hidden-hull images, the first skin changed 1,119 pixels in its checked region and the successor changed 1,131. All differences from the concealed frame lay within a 39 × 48 pixel box around each hull. The first full-size view below shows the apparent scale at the pilot camera. The normal flight admission policy is separate from this fixture. [Rendered scene inputs and hashes](measurements.json)

![First balloon over the Club at 1920 by 1080 in the dedicated transfer scene](club-balloon-1080.jpg)

The isolated balloon control uses the same collision survey, wind and camera with a uniform, lit sky. On Linux Vulkan Forward Mobile at 1080p, the first and successor hulls changed 1,126 and 1,131 pixels in the checked 51 × 51 regions. At tick 114572 the complete frame was background. The image compares both sets of captures in the same 120 × 72 region at twice its original size. Run the fixed-camera scene with `-- --require-transfer --transfer-sky-only --transfer-out=<fresh-directory>` to reproduce the control. [Original first frame at 1920 × 1080](balloon-first-1080.png) · [Frame hashes and crop coordinates](measurements.json)

![The two skins and concealed interval over the Club field above and the uniform sky below](balloon-transfer-crops.png)

## Raster controls

Linux x86-64, Godot 4.8 beta 2, Vulkan Forward+, LLVM 20.1.2 llvmpipe, 1920 × 1080. Each fixture used the production presentation code in an isolated scene with a fixed camera. The source was the SC-SKY implementation integrated at `a86770e85` with the tested shader and fixture revisions. These measurements cover pixels at fixed instants. Paired frame-time distributions on the target GPUs, a real mixer and pilot trials have separate gates. All images below are crops of project-rendered frames. [Measured values and hashes of the full frames](measurements.json)

**Traffic.** The normal 50° jet changed three pixels. At 6° it changed 50. The ice-only view changed 1,787 with the body out of view. The Blackbird, meteor and disc changed 147, 100 and 22 pixels respectively. The meteor's initial Vulkan control was empty. Taking the magnitude of the projection scale restored the streak. Each 76 × 24 crop below is enlarged three times with nearest-neighbour sampling. [Native packet tests](../../../../research/native-kernel/test_ambient_passes.cpp) · [Scene and mixer regression](../../../../app/tests/test_ambient_passes.gd)

![Measured traffic at two view angles, the Blackbird, a surviving trail, the meteor and the disc](traffic-crops.png)

**Water.** The fixture places a rain volume 2,500 m away, then changes only its direct sunlight or the opaque foreground. Maximum absolute display-channel change was 0.333 against dry sky and zero in the shaded and foreground masks. The spray retained neutral water in shade. Lighting it added up to 0.259. Four uniform samples through the original proxy missed the crest. Integrating the clipped optical depth of each stream segment kept all six interior knots visible. The weakest changed by 0.055. The image crops share a pose within each pair. [Renderer and light packet](../../../../app/scenery/ambient/habitat.gd) · [Spectral bake](../../../../research/native-kernel/ambient_habitat_lut.py)

![Direct-sun and foreground controls above, lit and shaded sprinkler below](water-crops.png)

**Insects.** Two close signals had positive energy at their projected centres. Reduced flashes restored both regions to the control background. This 156 × 83 crop is enlarged twice. The native cadence test also compared integrated flyer and reply energy at 24, 30, 50, 60, 90, 120, 144, 165 and 240 Hz. [Native schedule and weather tests](../../../../research/native-kernel/ambient_habitat_test.cpp)

![Two yellow-green lanterns in the dusk fixture](lantern-crop.png)

To regenerate the nine water and insect frames, give the [rendered regression](../../../../app/tests/test_ambient_habitat.gd) a fresh directory and a Vulkan display. It writes PNGs and `capture.json` and checks positive light, darkness, a foreground mask and continuous water. Run these commands from the repository root.

```sh
OPENRC_HABITAT_CAPTURES="$PWD/tmp/habitat-review" python3 tools/godot/run_checked.py \
  --timeout 180 --require-text 'ambient habitat regression: 0 failed' -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --rendering-method forward_plus \
  --rendering-driver vulkan --resolution 1920x1080 --script res://tests/test_ambient_habitat.gd
python3 research/native-kernel/ambient_habitat_lut.py --check
python3 tools/scenery/balloon/bake.py --check
```

## Device coverage

Uranio restarted during project import. The study ended with zero RTX captures or GPU timing samples. On the local Linux host, the complete Club field exceeded the available memory during the 1080p Forward+ and Mobile Vulkan captures. Both reached the native backend before the runs stopped. A lighter Mobile run was stopped at 4.8 GB process RSS with 670 MiB available. The frozen Linux candidate repeated the 1080p habitat controls on llvmpipe with zero engine errors or warnings. All nine PNGs matched the original controls byte for byte. [Device and image results](measurements.json)

### Apple Silicon

Ángela's M1 ran the standalone C++ balloon, two-slot transfer, traffic and habitat regressions with Apple Clang 21. The software check exercises the native scenery calculations. On 13 December the pinned ARM64 Godot editor matched its recorded SHA-256. The installed pool worker advertised headless checks only, and the 17 retained Mac native-stage receipts under the shared work directory predated the ambient binding. Metal images, Retina resolution and Mac frame budgets remain open for this implementation. [Host routes and engine identity](../../../tools/macos-m1.md) · [Route requirements](../../../plans/apple-silicon-performance.md)
