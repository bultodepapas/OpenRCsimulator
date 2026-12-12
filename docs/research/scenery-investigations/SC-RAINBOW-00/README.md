# SC-RAINBOW-00 · Water, light and viewing angle

**Developer evidence · 12 December 2026**

[Implementation sequence](../../../plans/solar-rainbows.md) · [C++ source](../../../../research/scenery/rainbow/RainbowLab.cpp) · [Downloadable study](../../../../research/scenery/rainbow/Rainbow-Study.html) · [Shared checks](../../../../research/scenery/verify.sh)

**Recommendation.** Use one angular response for rain and the coarse part of an irrigation spray. The field determines which droplets exist. Their illumination determines where color is possible. The observer determines which part of the spectrum reaches the eye. This distinction explains a short band on a distant storm, a broken arc over hills and color below an aircraft looking down.

## Photographic controls

The previews below link to the original file pages. Each photographer released the corresponding image under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The remote Wikimedia thumbnails are shown without edits. They are references only and are outside the game package. Use the file links if previews are unavailable.

[<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a3/Partial_double_rainbow_with_a_visible_Alexander%27s_Band.jpg/960px-Partial_double_rainbow_with_a_visible_Alexander%27s_Band.jpg" width="660" alt="A partial double rainbow with a darker sky between the two arcs">](https://commons.wikimedia.org/wiki/File%3APartial_double_rainbow_with_a_visible_Alexander%27s_Band.jpg)

**01 · [Partial double rainbow with a visible Alexander's Band](https://commons.wikimedia.org/wiki/File%3APartial_double_rainbow_with_a_visible_Alexander%27s_Band.jpg) by Forza1000.** Compare the interior brightness, the gap and the pale outer arc. Inspect the edge of the rain shower. Use this to judge continuity and relative contrast. Camera processing makes a photograph unsuitable as an absolute radiometer.

[<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/4/4d/Garden_rainbow_sprinkler.jpg/960px-Garden_rainbow_sprinkler.jpg" width="440" alt="A short rainbow in a garden sprinkler">](https://commons.wikimedia.org/wiki/File%3AGarden_rainbow_sprinkler.jpg)

**02 · [Garden rainbow sprinkler](https://commons.wikimedia.org/wiki/File%3AGarden_rainbow_sprinkler.jpg) by Karlhof26.** Look for ordinary water outside the color. Keep a readable fan and varying droplet density even with the optical contribution disabled.

[<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/a/ae/Sprinkler_rainbow.jpg/960px-Sprinkler_rainbow.jpg" width="440" alt="Rainbow against greenery formed by a sprinkler">](https://commons.wikimedia.org/wiki/File%3ASprinkler_rainbow.jpg)

**03 · [Sprinkler rainbow](https://commons.wikimedia.org/wiki/File%3ASprinkler_rainbow.jpg) by Ak995.** Judge saturation against vegetation. Test the same effect over shadowed foliage and bright soil. Do not raise its intensity when the background brightens.

**Two critical viewpoints.** [Adam Kraft's hose experiment](https://www.atoptics.org.uk/fz795.htm) places a circle around the camera shadow. [NASA's helicopter photograph over Australia](https://science.nasa.gov/image-article/apod-2014-september-30-a-full-circle-rainbow-over-australia/) shows how a higher eye reveals more of the circle. They motivate a downward-looking FPV test and a rule against clipping at the horizon. Neither implies an entire circle should appear in a small spray.

## Research decisions

| Question | Source and observation | Consequence for OpenRC |
| --- | --- | --- |
| Can the weather show only part of a bow? | [WMO International Cloud Atlas](https://cloudatlas.wmo.int/en/primary-rainbow.html) relates the visible fragment and strength to the screen of drops. [Met Office](https://weather.metoffice.gov.uk/learn-about/weather/optical-effects/rainbows) explains observer geometry | Evaluate the ray opposite the Sun and mask it with actual rain or spray. No procedural start and end angle |
| What makes the second bow different? | [Atmospheric Optics](https://www.atoptics.org.uk/rainbows/sec.htm) explains a second internal reflection. [Sadeghi et al., §3](https://cs.dartmouth.edu/~wjarosz/publications/sadeghi11physically.pdf) place the main band around 40.4°–42.3° and the second near 50.5°–53.9° under their assumptions | Integrate both orders. Expect the outer band to reverse and broaden. Compare direction and angular range across assumptions |
| How vivid should spray be? | [Fountain rainbows, measurements in Granada](https://pubmed.ncbi.nlm.nih.gov/19037346/) report limited spectral purity for the observed spray and still weaker color in the secondary | Retain the underlying neutral water. Judge the display result with a fixed exposure and use the same response for nearby coarse water |
| Should thin mist have the same colors? | [Philip Laven's wave-optics study](https://www.philiplaven.com/Publications/JQSRT_89%282004%29257-269.pdf) explores radius-dependent behavior. The [WMO extra bands entry](https://cloudatlas.wmo.int/en/supernumerary-bow.html) describes interference | Avoid saturated fine fog and arbitrary repeated bands. A separate wave-optics bake can address narrow size distributions later |
| How far should we trust the spherical model? | [Disney Research](https://studios.disneyresearch.com/2012/01/01/physically-based-simulation-of-rainbows/) and the [paper](https://graphics.unizar.es/papers/sadeghi11physically.pdf) discuss the effects of nonspherical raindrops | Treat this reference as a reproducible starting point. Test droplet size and shape before promising twinned or unusually shaped rainbows |
| Where do the wavelength functions come from? | [Daimon and Masumura, 20 °C dispersion](https://refractiveindex.info/?shelf=main&book=H2O&page=Daimon-20.0C) gives the four-term formula in µm. [Wyman, Sloan and Shirley](https://jcgt.org/published/0002/02/01/) give analytic CIE fits. See the [paper](https://cwyman.org/papers/jcgt13_xyzApprox.pdf) for the channel coefficients | Use water dispersion and continuous color integration. Do not hard-code color stops or treat rounded sRGB values as radiance |
| Can the cost stay bounded? | [NVIDIA's rainbow and fogbow sample](https://download.nvidia.com/developer/SDK/Individual_Samples/DEMOS/Direct3D9/src/HLSL_RainbowFogbow/docs/RainbowFogbow.pdf) illustrates precomputation. [Godot spatial shader reference](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html) specifies world-space camera inputs and the transparent pipeline | Use an original offline C++ table and the existing spatial material. Recheck the pinned renderer, texture sampling, view identity and blend order on each route. No third-party shader code is bundled |

## Numerical checks

From the repository root on Linux with GCC and Python 3, run the shared suite or just the rainbow executable.

```sh
bash research/scenery/verify.sh
```

```sh
out=$(mktemp -d)
g++ -std=c++17 -O2 -ffp-contract=off -Wall -Wextra -Werror -pedantic \
  research/scenery/rainbow/RainbowLab.cpp -o "$out/rainbow"
"$out/rainbow"
"$out/rainbow" --json > "$out/spectrum.json"
```

**Reproduction environment.** Linux x86-64, GCC 14.2.0. The runner compares the optimized and ASan/UBSan standard output on one host with leak detection off. It checks the 6,144 integers embedded in the HTML against the optimized export. The study divides every integer by 10,000. Cross-platform ports should compare unrounded values with explicit tolerances, especially near rounding boundaries.

**What the lab integrates.** Step wavelength from 380 to 780 nm every 5 nm with half weight at each endpoint. For every wavelength sample 32,768 midpoints in normalized impact parameter b. Compute incidence i = asin(b) and refraction r = asin(b/n), treating the surrounding index as one. For each polarization independently the weight is proportional to b × (1 − F)² × Fᵏ, where F is that polarization's Fresnel reflectance and k is the number of internal reflections. Deposit into adjacent angular bins at |2i − 4r| and |π + 2i − 6r|. Derive the extrema independently by setting the angular derivative to zero.

Divide each annulus by its solid angle up to a common factor. Smooth with the one-dimensional marginal of a uniform solar disc of radius 0.265°, a local approximation near a curved arc. Convert integrated XYZ to linear RGB, balance to neutral under equal energy, remove negative channels and normalize by one common maximum. Fade the truncated outer tail between 62° and 78°. The table excludes the forward peak, diffraction, multiple scattering and propagation through the atmosphere. Solar color modulation at runtime is an RGB approximation. The reference neither predicts absolute brightness nor resolves every drop size.

| Wavelength | Water n | Primary angle | Secondary angle |
| --- | ---: | ---: | ---: |
| 400 nm | 1.34356 | 40.56742° | 53.61980° |
| 550 nm | 1.33468 | 41.83395° | 51.33102° |
| 700 nm | 1.33052 | 42.44048° | 50.23791° |

- Luminance peaks after integration were **41.68213°** and **51.56982°** from the antisolar direction. The secondary peak was **0.13202** times the primary in this specific model. These are peak locations and a ratio, independent of the wavelength-specific extrema above. They are not universal art settings.
- The 2048 samples cover 0°–90° with 0.043945° spacing. Quadrupling the impact parameter count to 131,072 changed normalized channels by at most 4.87 × 10⁻⁶ in the 32°–60° test region. This checks quadrature in b only. Required follow-up includes solar-disc sampling, spectral resolution, channel conversion and GPU filtering.
- The positive synthetic bank pose yields bearing 321.34019° and angular radius 40.97563° at the middle of the rain. It tests the sign of the Sun vector. The two close poses test 41.68° on the same cone at different heights. Neither test proves the drops are illuminated in the game.
- A constant volume from 4 to 9 m with extinction 0.2 m⁻¹ returns coverage **0 / 0.32968 / 0.63212** for opaque blockers at 3, 6 and 12 m. A known clear sky maps to the finite exit. Invalid depth must fail closed. This helper starts from ray distances and cannot verify depth-buffer reconstruction.
- Alpha 0.58 composited three times yields **0.92591**. Equal optical thirds would use **0.25111** each for that one column. Even with that ideal split, sweeping a blocker across 6,001 depths produced **0.13449** maximum absolute error against continuous extinction. This is a deliberately simplified counterexample with samples at the midpoints of thirds. The actual sheets have different masks, positions and sorting. Measure them in motion before accepting the cheap path.

## Source audit

The following observations use [main 2de1aef](https://github.com/bultodepapas/OpenRCsimulator/tree/2de1aefe540f34bc204805b5e0d4dd53d00c2de1). Line numbers identify that revision. The implementation plan owns proposed changes.

| Evidence | Failure to prevent |
| --- | --- |
| [Weather preset](../../../../app/data/sky/weather_presets.json) 173–178 and [curtain construction](../../../../app/render/weather/storm_bank.gd) 79–95 give a cell centered 6.8 km west and 8.5 km north. Each 5400 × 2590 m rectangle is rotated another 60°. [Tests](../../../../app/tests/test_storm_bank.gd) 92 and 170 cap the bank at 33 children | The top of the cloud is a poor test target. Aim at the wet layer. The roughly 28° span of a face-on rectangle at center distance is much smaller than an entire arch |
| [Lens rain](../../../../app/render/lens/rain_model.gd) 24–28 sets distant storm rain to zero at the field. [Storm cell](../../../../app/render/weather/storm_cell.gd) 42–67 translates by the negative transport offset | Using pilot rain or a fixed origin can suppress the only real shower or leave a floating bow after advection |
| [Curtain fragment](../../../../app/render/weather/rain_curtain.gdshader) 15–25 already supplies texture coverage, haze and flash. [StormBank](../../../../app/render/weather/storm_bank.gd) 115–161 skips material updates on a cloud and haze cache hit | Avoid applying coverage twice and avoid stale Sun parameters. A flash changes the background, independently of solar scattering |
| [Sky shader](../../../../app/render/sky.gdshader) 324–334 and [glare helper](../../../../app/render/landscape_upgrade/sun_glare.gd) 132–149 identify the visible Sun, including a Moon fallback in glare. [Time of day](../../../../app/render/time_of_day_lighting.gd) 33–36 distinguishes apparent and clamped elevations. [Frame sky](../../../../app/render/world/world.gd) 1339–1354 restores stepped state | A directional lamp, Moon or previous tick can drive a visibly wrong bow at dusk. Capture solar inputs at their producer |
| [Countryside data](../../../../app/data/scenery/countryside.json) has 54 visual parcels with physical terrain disabled. Parcel index 17 is pasture with NE bounds [−528, −528, −338, −338] m before shear | A near corner lies about 478 m from the origin. This is a scale example, not a chosen crop anchor. Use the surveyed transformed geometry before selecting a sprinkler |
| [Lake probe](../../../../app/render/lake/lake_reflection.gd) 17–31 adds bit 8 to field descendants. [Planar reflection](../../../../app/render/lake/lake_planar_reflection.gd) 91 derives a mask from the active camera | Check both passes after every rebind. A newly reserved primary layer can leak through a copied mask |

## Review the four views

Download [Rainbow-Study.html](../../../../research/scenery/rainbow/Rainbow-Study.html) and open the single file locally. The canvas projects unit rays across a 100° horizontal view using the C++ data. Its background stays fixed so the eye can compare the added light. No web connection, texture import or simulator is needed.

| View | Try | Expected observation |
| --- | --- | --- |
| Passing shower | Compare Bow on and Bow off at 18° | Wide primary, dim secondary and a brighter interior. This deliberately generous water screen exceeds the Club storm |
| Broken rain | Change bearing without touching the water control | The arc moves across a fixed gap. Color cannot cross the dry center |
| Club storm | Compare 25°, 34.2° and 40° | The three projected sheet bounds use the zero-offset cell and 1.7 m eye. Look just above the low ridge at 34.2°. This camera frames the landscape with the bank below center. R0b separately aims the camera directly at mid-rain |
| Farm sprinkler | Compare 43° and 58°, then shade the water | The enlarged fan shows the below-horizon section against vegetation. Shaded water retains its neutral veil. Use R0d for metric poses |

**Verification boundary.** A Node Canvas harness with simulated controls exercised the four views, on/off optical differences, dry and shaded equality, repeatable resets and changed angles. The landscapes, wetness and exposure are illustrative. The demo uses a synthetic droplet mask, approximate lighting and a fixed camera for each scene. It does not validate browser layout, live weather frequency, Godot depth, GPU cost, dynamic shadows, scene readability or the final display transform. Those remain explicit gates in the plan.
