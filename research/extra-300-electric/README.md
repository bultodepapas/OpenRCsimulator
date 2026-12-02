# Extra 300 EP

The experimental `extra-300-electric` is the 1.029 m Roger Hardie design from the [owner's delivery](../../EXTRA%20300%20Electric/). Select **Extra 300 EP** in the aircraft menu. The GP Extra 300S .60 has its own catalog entry, powerplant and geometry.

![Extra 300 EP in the simulator's 1080p studio, showing the pilot, clear canopy and red and white covering](studio.webp)

## Airframe and propulsion

The [delivery audit](../../EXTRA%20300%20Electric/Auditoria_Extra300.md) documents the modeled airframe and installation. The flight model derives its 0.19053 m² wing area from the planform stations. The configured mass is 0.8022 kg with the simulator's 170.16 g, 3S 2,200 mAh pack. The delivery's mass estimate uses a 180 g battery. Each physical quantity in the [generated aircraft](../../app/data/aircraft/extra_300_electric.json) records its source.

The normal stock flight offers a finite LiPo pack. The ideal configuration supplies a fixed 11.1 V for Workshop trials and controlled comparisons. The 2830-class outrunner drives a 9 × 6 in propeller. The propeller's thrust and power coefficients use UIUC measurements of the APC 9×6E. The generator identifies the RPMs, the interpolation between measured points and the extrapolation limits. [Physical generator](build_aircraft.py) · [UIUC Propeller Database](https://m-selig.ae.illinois.edu/props/volume-1/propDB-volume-1.html)

Both reference configurations completed trim, stall, maximum speed, roll, inverted flight, slow roll, takeoff and landing on Windows. The predicted power-off stall was 8.07 m/s. Maximum level speed was 28.3 m/s on the ideal bus and 29.7 m/s on the initially charged pack. Full aileron at 14 m/s produced 767°/s. The 30° aileron throw comes from the delivered controls. Mass distribution, aerodynamic derivatives, motor performance, gear compliance and the resulting handling still need bench, pilot and flight measurements.

Fixed-wing flight uses the existing native electric motor, battery and contact evaluators. The Windows production-session comparison covers six 96-tick runs across runway, touchdown and airborne starts on the two power supplies. It checks physical state and events at every tick, observes native substeps during contact, and replays all 97 samples of each complete flight log. The modeled reserve drop produced 21.7 mm maximum main-gear compression and 17.6 mm at the tail. The minimum propeller clearance across the level and three-point drop cases was 39.4 mm.

## Presentation

The [visual generator](build_visual.py) uses the complete GLB for the cockpit, pilot, covering, cowl and structure. It uses the separate animated GLB to sample the four servo arms, pushrods and clevises over 240 frames. Each control follows its own achieved hinge angle. The renderer restores the delivered rest transform at neutral.

Following the [aircraft fidelity research and native import census](https://github.com/bultodepapas/OpenRCsimulator/tree/d1eb34b31e129a7eec8f3bd7d567bb9a4cf2de48/research/aircraft-fidelity-2026-11-29), the build joins compatible rigid primitives within each assembly and crash section. All 1,189,741 triangles remain at full detail. The 479 delivered surfaces become 313 surfaces across 293 mesh instances. On the pinned Godot importer, 272 surfaces acquire native mesh LODs. Counting the smallest available level for each surface gives 28,181 triangles. Actual rendered triangle counts depend on camera distance and viewport settings.

All 20 delivered textures retain their decoded pixel values. The importer uses lossless PNGs because the pinned Windows engine rejected the embedded JPEGs. The canopy and instrument glass have explicit alpha-blend fallbacks for renderers that ignore glTF transmission. The studio image was captured at 1920 × 1080 on a GeForce RTX 3090 with the Compatibility renderer. It documents appearance on that configuration.

The generator pins the PNG compressor as well as the image decoder. Windows and Ubuntu 24.04 regenerated the same complete GLB byte for byte. [Linux reproduction](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46478917011)

The linkage renderer prepares compact native math channels once per model and skips unchanged hinge bases. A Windows component comparison measured 37.08 to 17.85 microseconds per moving-control update, with 12,396 exactly matching component poses. The GLB, textures and physics inputs are unchanged. This does not establish a whole-frame FPS gain. The updated script changes the model manifest identity: previously saved Extra Workshop variants remain readable, but their old presentation pin prevents a trial against this revision. [Measurement, verification and reproduction](../../docs/research/extra-300-electric/2026-11-30-linkage-optimization.md)

The [downloadable paint kit](../../app/assets/skin-kit/extra-300-electric.zip) includes a Blender starter, four covering textures and their UV guides. The kit uses 3072 × 1536 copies of the wing and fuselage textures to fit the simulator’s player-skin pixel budget. Both tail textures keep their delivered dimensions. The stock aircraft uses all four at full resolution.

The exported Windows game also ran the scripted close-up at 1920 × 1080 on a Ryzen 9 5900X and GeForce RTX 3090. With the Compatibility renderer and a 60 FPS cap, the game drew 1,799 frames in 30.02 seconds. Median frame time was 16.66 ms, the 95th percentile was 22.29 ms and the 99th was 29.65 ms.

## Aircraft detail and breakup

In **Settings → Graphics → Aircraft detail**, Low selects coarser imported mesh LODs. Balanced uses the authored LOD bias. Full keeps finer LODs and draws the entire internal structure at every distance. On the Extra, the renderer stops drawing 103 enclosed meshes beyond 4 m on Low and 18 m on Balanced. The wing covering, canopy, pilot and exterior silhouette remain visible.

The 1920 × 1080 Compatibility renderer on a GeForce RTX 3090 reported the following visible geometry for the isolated Extra, with the same camera angle and a 1 px viewport LOD threshold. Each cell shows draw calls and rendered primitives.

| Camera distance | Low | Balanced | Full |
| --- | ---: | ---: | ---: |
| 1.2 m | 313 / 85,185 | 313 / 179,307 | 313 / 329,325 |
| 8 m | 210 / 31,231 | 313 / 50,031 | 313 / 63,241 |
| 25 m | 210 / 26,825 | 210 / 27,817 | 313 / 45,257 |

The table counts the separate meshes of the aircraft as built, without shadow passes. In a flight, the simulator batches the rigid airframe by material once the aircraft is small in every view, and enclosed parts leave the shadow passes. In the scripted flight on the same host this halved the frame's draw calls, from 261 to 130, and lowered the median frame time from 1.80 to 1.53 ms. Low and Balanced also draw untextured parts from vertex-coloured batches at greater distances; Full keeps every material. Inspection, the Workshop and the wreck use the separate meshes. [Measurement, verification and limits](../../docs/research/extra-300-electric/2026-12-02-flight-shell.md)

The wreck uses the aircraft's painted assemblies. A strike can release one control or wheel. A structural wing failure can carry its aileron with it. In a destructive simulated impact the Extra separated into 15 rigid bodies, including the core, both wings, the cowl and motor assembly, the propeller, the canopy, the four moving controls and both main wheels. All 20 moving pivots and linkage components take their last flight pose into the wreck. Exposed ribs and spars keep their distance LODs at every quality setting. Godot handles debris motion after impact, independently of the 240 Hz flight model. The component labels and break thresholds describe the simulator's presentation.

![Extra 300 EP after a simulated inverted impact, showing the separate cowl, wings, controls and main gear](breakup.webp)

The C++ kernel groups touching part bounds during wreck preparation. The reference path uses the same strict bounds and deterministic order. Paint-mark preparation now indexes 14 exterior meshes, down from 275 meshes. The [section test](../../app/tests/test_extra_300_premium_sections.gd) covers graded impacts, player paint, motion and reset. The [native test](../../app/tests/test_native_wreck_clusters.gd) compares grouping with a separate graph traversal.

## Regenerate and verify

From the repository root, install the pinned visual dependency in a development Python environment and run:

```sh
python -m pip install -r research/extra-300-electric/requirements.txt
python research/extra-300-electric/build_aircraft.py --check
python research/extra-300-electric/build_wheel_profile.py --check
python research/extra-300-electric/build_visual.py --check
python research/extra-300-electric/test_visual.py
python research/aircraft-standardization/build_models.py --check
python research/aircraft-standardization/build_customization.py --check
python research/aircraft-editor/build_descriptors.py --check
python research/extra-300-electric/build_costing_entry.py --check
```

Omit `--check` on a generator to write its outputs. After a reviewed costing change, regenerate the runtime catalogs with `research/crash-economics/build_runtime.py`. The [wheel routing](../../app/tests/test_extra_300_wheel_profile.gd), [gear clearance](../../app/tests/test_extra_300_gear_envelope.gd), [control and rotor](../../app/tests/test_extra_300_electric_linkage.gd) and [native flight](../../app/tests/test_extra_300_native_flight.gd) checks cover the simulator entry points. Use the [checked runner](../../docs/tools/shared.md#one-godot-script) and the [native installation workflow](../native-kernel/README.md) for the production backend.
