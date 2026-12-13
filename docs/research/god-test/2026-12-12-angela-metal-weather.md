# DT-MAC-06b — Weather changes on Ángela, December 12, 2026

Ángela is a fanless MacBookAir10,1 with an M1 and 8 GiB of unified memory. The ARM64 Godot 4.8 beta 2 editor (cafc17a19) ran Mobile/Metal on macOS 27.0.1. The window and nominal 3D image were 2560 × 1600 at 100% render scale with the frame limit and VSync disabled. Application frame intervals and times between completed draws measure different parts of the pipeline. Display presentation times were unavailable.

## In-flight weather edit

A stock Ugly Stik started in Quick Flight, pilot view, medium detail and clear weather. An isolated driver paused the simulation, applied the production `prestorm` selection and resumed it. It repeated the edit with a different weather seed. Each change requested three distinct cloud maps. The two nearby runs below reported the native physics backend and completed with clean checked-engine reports (`controlY-click` and `qualifiedY-click`).

| Measure | Original | One new cloud map per process frame |
| --- | ---: | ---: |
| Mean FPS, 18-second application capture | 27.25 | 27.33 |
| 1% low FPS | 13.65 | 13.70 |
| P99 frame time | 39.09 ms | 41.03 ms |
| Longest application frame | 200.78 ms | 143.57 ms |
| Longest interval between draws during the second edit | 137.3 ms | 90.3 ms |
| Second edit until all three maps were ready | 249.4 ms | 326.4 ms |

The 1% low uses the mean duration of the slowest 1% of application intervals. The driver measured 32 draw intervals starting immediately before changing the weather. The first edit can compile shaders or load assets. Its timing was sensitive to cache warmth. The stock sky normally loads a previously cooked map. The change targets weather that requires new maps. Temperature and clock speed were uncontrolled across runs.

A separate 24-second scripted Corsair flyby in clear weather averaged 87.2 FPS before and 87.1 FPS after the change. The 1% lows were 54.4 and 54.1 FPS, and the P99 intervals were 18.27 and 18.38 ms. This rendering control used a scripted trajectory. Two additional candidate Ugly Stik weather runs wrote complete frame streams but the checked runner flagged resources retained during shutdown. A verbose control run also flagged resources at exit and listed audio playback objects. The table excludes every run flagged by the checked runner.

## Isolated layer changes and image checks

Each of two requests asked for four layers at once using different seeds. In two control launches, the longest interval per request ranged from 54.8 to 67.7 ms. In the final candidate, the two requests peaked at 23.9 and 24.4 ms. Every seed succeeded on its first attempt and matched the original SHA-256 across the entire 2048 × 2048 two-channel half-float image. The flight also includes the cost of shading the scene while the maps are pending.

On Metal the first attempt retains the four channels until the final two-channel conversion. An opaque retry is available if validation fails. The generator starts at most one new map per process frame and cancels a pending layer when its last consumer leaves. Ground, grass and sky use the same published textures. A four-frame spacing trial took about 0.58 s to settle on the second in-flight weather change. A separate packing shader produced the same pixels but hit a 448 ms first-use frame. Both experiments are retained on Ángela.

The rendered scheduling check exercised cancellation, re-request of the same seed and an intentionally broken first bake that recovered through the opaque retry. Three headless checks passed 96 assertions. At default density settings the production shader passed 10 canvas, 10 spatial and 16 sky cases. The canvas check also rejected a one-pixel strip of uncovered background. The two experimental early-exit density modes still failed their independent strict comparison on M1. Their previous M1 results and default configuration are recorded in the [atmosphere guide](../../../tools/atmosphere/README.md).

## Evidence and reproduction

Ángela retains the isolated checkout, `cloud_burst.gd`, `weather_click.gd`, launch scripts, full frame streams, per-seed hashes, engine logs, checked results, hardware information and `measurements.json` under `~/OpenRC-m1-work/angela-metal-20261212/`. Run `python3 summarize.py .` there to verify the recorded texture hashes and recompute the table inputs. The `checks/` directory also retains unsuccessful experiments and teardown diagnostics. `historical-campaign-progress.json` records completed rendered cases from the separately frozen God Test campaign.

Apple describes how moving attachment data out of tile memory adds bandwidth on Apple GPUs. Godot documents the cost of moving a texture image to the CPU. The measurements cover this M1. Other Mac GPUs and the packaged application have separate qualification gates. [Apple Silicon Metal guidance](https://developer.apple.com/documentation/apple-silicon/porting-your-metal-code-to-apple-silicon) · [Godot Texture2D.get_image](https://docs.godotengine.org/en/stable/classes/class_texture2d.html#class-texture2d-method-get-image)
