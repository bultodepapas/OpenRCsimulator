# SC-FIREFLY-00 · A light in the grass

**Developer evidence · 12 December 2026**

[Implementation plan](../../../plans/fireflies.md) · [Interactive study](../../../../research/scenery/fireflies/Fireflies.html) · [C++17 model](../../../../research/scenery/fireflies/FireflyLab.cpp) · [Placement and playback checks](../../../../research/scenery/fireflies/check.py)

**Result.** In the one-hour synthetic run, 24 independent flyers and up to three perched partners yielded a mean of 2.15535 active signals per 30 Hz frame. About one frame in ten had none. That count precedes occlusion, attenuation and display thresholds. In the real field, a pilot looking north will see fewer. Review the close bank and a pilot pan separately.

## Visual references

[<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b0/F2019-07-02_1982.jpg/960px-F2019-07-02_1982.jpg" width="460" alt="A flying firefly seen in a short exposure">](https://commons.wikimedia.org/wiki/File:F2019-07-02_1982.jpg)

**Terry Priest · [Photinus pyralis in flight](https://commons.wikimedia.org/wiki/File:F2019-07-02_1982.jpg) · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).** The file reports a 1/30 s exposure. Inspect the small light under the abdomen and its contrast with the dark body. This is a shape reference. Do not derive a radiometric value from a processed photograph.

[<img src="https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1d/Field-of-fireflies-wilkes-ecology-preserve-photo-by-tyler-savitski.jpg/960px-Field-of-fireflies-wilkes-ecology-preserve-photo-by-tyler-savitski.jpg" width="570" alt="Multiple exposures of a meadow surrounded by trees">](https://commons.wikimedia.org/wiki/File:Field-of-fireflies-wilkes-ecology-preserve-photo-by-tyler-savitski.jpg)

**Tyler Savitski · [Field of fireflies at Wilkes University Ecology Preserve](https://commons.wikimedia.org/wiki/File:Field-of-fireflies-wilkes-ecology-preserve-photo-by-tyler-savitski.jpg) · [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).** This image combines brightness maxima from 206 five-second exposures. Use the silhouette of the meadow and forest edge. Copying its concurrent density would put more than seventeen minutes of exposure into a single frame.

Both remote Commons thumbnails are unmodified. The linked file pages provide credit and metadata if the previews are unavailable. The original illustration in the HTML uses neither photograph. No external assets ship in the game.

**Motion reference.** [Fallon et al., eLife, Video 1](https://doi.org/10.7554/eLife.36495.004) documents a courtship exchange. See also [Figure 1, video and Appendix 1](https://pmc.ncbi.nlm.nih.gov/articles/PMC6191289/). Follow one insect at a time. Distinguish movement of a single luminous point from an accumulated photographic trail.

## What the evidence supports

| Observation | Design consequence |
| --- | --- |
| [National Park Service comparison](https://www.nps.gov/grsm/learn/nature/firefly-flash-patterns.htm) describes an upward yellow signal in *Photinus pyralis*. Other species use repeated or synchronized bursts | Use one continuous rising light per event. Preserve independent timing. Do not combine incompatible patterns into one insect |
| [Stanger-Hall and Oakley, p. 458](https://labs.eemb.ucsb.edu/oakley/todd/sites/labs.eemb.ucsb.edu.oakley.todd/files/biblio/stanger-hall_and_oakley_2019.pdf#page=11) describe low flight over lawns, about 600 ms light every 6.5 s at 20 °C and a perched reply at roughly two seconds. [Firefly Atlas timing explanation](https://www.fireflyatlas.org/firefly_observation/45703) distinguishes pulse duration from repeat period | Define onset-to-onset spacing, measure emitted area and reserve real dark intervals. The lab widths are a shorter artistic range. Temperature dependence is deferred |
| [Fallon et al., Appendix 1](https://pmc.ncbi.nlm.nih.gov/articles/PMC6191289/) connects onset to ambient light and describes differences between shaded and open habitats. [Artificial lighting study](https://link.springer.com/article/10.1007/s10905-024-09849-8) reports changes in signaling under artificial light | Prefer shaded, vegetated margins. A fixed clock hour or common streetlamp switch would erase the difference. The suggested solar, wind and rain thresholds are design values |
| [Emission across populations](https://pmc.ncbi.nlm.nih.gov/articles/PMC6119266/) reports 558–568 nm across sampled *P. pyralis* populations. [Adult light color study](https://pmc.ncbi.nlm.nih.gov/articles/PMC5014620/) found greener female peaks in some species, including *P. pyralis* | Start with a warm yellow-green look. Keep the response variation subtle and measure under the actual display transform |
| [Colombian Lampyridae checklist](https://ipt.biodiversidad.co/sib/resource?r=lamp&v=1.1) includes *Photinus* at genus level | Use the North American signal as an art reference only. No claim of a Colombian species, local abundance or season |
| [Godot MultiMesh](https://docs.godotengine.org/en/4.8/classes/class_multimesh.html) and [performance guide](https://docs.godotengine.org/en/4.8/tutorials/performance/using_multimesh.html) describe a shared draw with coarse visibility. [Spatial shader reference](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html) documents the shader inputs | Filter patches before packing the batch. Prove its bounds and visibility in the pinned build. A planned single draw still needs a GPU capture |

## Candidate pockets

Source review used [ambient branch 96636f6](https://github.com/bultodepapas/OpenRCsimulator/tree/96636f6a463fbc8ff6be62a425b11fab5247e6f8) and [main 953a55c](https://github.com/bultodepapas/OpenRCsimulator/tree/953a55cce832d0b55b1c984ac64fd62b35f03633), synchronized in [48540fa](https://github.com/bultodepapas/OpenRCsimulator/commit/48540fa8e8d6231388225d4451f4492b3c12e5da). The coordinates below are test candidates, measured in the authored scene.

| Site | North, east (m) | Radius including movement | Plan distance from pilot | Purpose |
| --- | --- | ---: | ---: | --- |
| East flank | −7.942, 21.965 | 1.5 m | 23.36 m | A side glance toward grass |
| West flank | −7.056, −22.787 | 1.5 m | 23.85 m | Compare against the windsock area and service lights |
| East meadow | 38.206, 41.731 | 1.5 m | 56.58 m | Approach pan toward the east |
| West meadow | 36.340, −45.402 | 1.5 m | 58.15 m | Opposite heading |
| Reeds by vertex 3 | 136, 158 | 1.0 m | 208.47 m | Dry side of the bank. Shore and outer-edge clearance 2.48 / 2.86 m |
| Reeds by vertex 9 | 134, 89.5 | 1.0 m | 161.14 m | Dry side. Clearance 3.20 / 2.91 m |
| Reeds by vertex 16 | 82, 136 | 1.0 m | 158.81 m | Dry side. Clearance 2.24 / 2.18 m |

The [survey](../../../../research/scenery/fireflies/check.py) reads the [default field](../../../../app/data/fields/default.json), [lake polygons](../../../../app/data/fields/lake.json) and [fixture data](../../../../app/data/fields/lights.json). It checks each disc against non-rough rectangles, uses signed nearest-segment distances on the two polygons and compares a sphere enclosing the disc from 0 to 1.2 m above field datum with all five authored spotlight cones and ranges. All seven passed this preliminary screen. The bank calculation tests the real polygons, including their concave sections.

The pilot is at the origin, eye 1.7 m high. The runway spans north 9–21 and east −50 to 50 m. The first two sites are behind a pilot facing north. The next two are approximately 48° east and 51° west of north. A narrow lens may exclude both. The last three are access shots for FPV or a nearby camera. Do not increase lantern size to make distant reeds sparkle from the pilot station.

**Remaining survey work.** The [meadow generator](../../../../app/scenery/runway_meadow.gd) 345–408 includes placement and thinning. Verify retained tussocks on the running quality level. The [grass exclusions](../../../../app/scenery/imported_near_grass.gd) 212–240 consume the entire bank. Compare against actual [reed locations](../../../../app/render/lake/lake_plants.gd), personnel, companion and track masks, work lights, active flood intensities, obstacle heights, terrain and rendered plant cover. The script does not model these.

**Integration recheck.** [Field assembly](../../../../app/render/field.gd) 286–307 feeds track and field-light masks into scenery construction. [World lighting](../../../../app/render/world/world.gd) 1017–1026 weights target and runway contribution by actual fixture activation. The [landing approach test](../../../../app/tests/test_landing_approach_lighting.gd) 33–38 already compares blue hour, night and selected field-off arrangements. Preserve those controls and add the four-way comparison in F0d. The merged changes did not modify the three JSON inputs to the placement screen.

## Reproduce the checks

From the repository root, run the [shared Linux runner](../../../../research/scenery/verify.sh) with GCC and Python 3. The focused commands below also regenerate the exported rows for comparison.

```sh
bash research/scenery/verify.sh
```

```sh
dir=$(mktemp -d)
g++ -std=c++17 -O2 -ffp-contract=off -Wall -Wextra -Werror -pedantic \
  research/scenery/fireflies/FireflyLab.cpp -o "$dir/flies"
"$dir/flies"
"$dir/flies" --json > "$dir/frames.json"
python3 research/scenery/fireflies/check.py "$dir/frames.json"
```

The shared runner compares optimized output against AddressSanitizer and UndefinedBehaviorSanitizer on the same host with leak detection disabled. The local run used Linux x86-64 and GCC 14.2.0. The [study](../../../../research/scenery/fireflies/Fireflies.html) is self-contained. For intentional regeneration replace the JSON body of the `signals` element with the export, preserving its start and end tags. Verify any selected exchange again. Quantized samples are a same-build check. Port comparisons should allow rounding at half units.

## Lab results and limits

| Check | Observed on this fixture |
| --- | --- |
| Schedule and motion | 24 independent flying tracks. Measured onset gaps 5.38333–6.92500 s. Sampled flying heights 0.415–0.895 m. Maximum sampled horizontal excursion 0.64524 m. Replies stay at 0.32 m. Analytic horizontal bound 0.42 + 0.12 + 0.12 = 0.66 m |
| Population over 108,000 samples | One simulated hour at 30 Hz. Mean active 2.15535, peak 9, empty 10.11296%. 612 scheduled replies for initiating events in the hour. Potential signals only, before depth, light response and flight policy |
| Analytic energy | Over 60 s the unscaled moving signals integrate to 59.53465 equivalent full-brightness seconds. Maximum aggregate difference from 60 Hz across 24, 30, 50, 60, 90, 120, 144 and 165 Hz was below 5 × 10⁻¹³ s |
| Integer tick check | The same rate set through the integer tick sampler, including uneven spans, amplitudes and replies, gave ≤1.5 × 10⁻¹⁴ s per-ID difference from a 240 Hz sum. Tests signal energy, independently of movement, depth and exposure |
| Optical scale | At 1080 px height and 50° vertical FOV the assumed 3 mm source projects to 0.695 px at 5 m, 0.174 px at 20 m and 0.022 px at 160 m. The display footprint needs filtering and distance attenuation |
| Interactive study | 1,080 frames at 60 Hz over 18 s. Each group of five integers contains ID, right/up/forward millimetres and gain × 10,000. A synthetic camera at 1.63 m uses 68° horizontal FOV. The selected exchange begins on frames 188 and 308, a 120-frame interval. The 60 Hz preview and 30 Hz population run use different integration windows |

**Adversarial review.** A first timing key used interchangeable XOR terms. Exchanging the track and event numbers could repeat the same jitter. The replacement mixes the fields sequentially and checks two former collision cases. A second issue was the lack of a separate uneven-tick test. It now runs on the actual sampler. Faster playback sampling improves the motion reference. Rapid FPV and zoom still require a projected-motion test. The selected pair, playback speed, pause, seek, replay and reduced-motion startup were checked using a Node Canvas harness with simulated controls.

**Scope.** The lab uses analytic, bounded motion, constant gentle wind and synthetic centers placed for the study. The eligibility function has unit checks. Its outputs are not driven by in-game weather in the clip. The illustration uses a simple display-space glow, with no occlusion buffer or live lighting. The test is independent of Godot. Browser layout, native binding, exact replay through the engine, aircraft readability, edge occlusion, TAA, ray tracing and hardware cost remain open.
