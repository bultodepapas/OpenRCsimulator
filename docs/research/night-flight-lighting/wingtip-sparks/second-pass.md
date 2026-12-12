# Wingtip sparks · second design review

**FW-RGB-19A–G · 12 December 2026** · [Plan](../../../plans/wingtip-sparks.md) · [Initial studies](README.md) · [Acceptance cards](../../../plans/wingtip-sparks/qualification.md)

Three independent reviews covered visual direction, evaluation cost and the author’s workflow. The baseline was [8bfe7ba](https://github.com/bultodepapas/OpenRCsimulator/tree/8bfe7ba98a83676762d9b9b27888d2a3d077c195). The integration target was [1a9c2ea](https://github.com/bultodepapas/OpenRCsimulator/tree/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453). The lighting subdirectory stayed unchanged. The [seat fitter](../../../../app/render/world/aircraft_lights.gd), [contact checks](../../../../app/tests/test_lighting_fleet_attachment.gd), [traced capture handoff](../../../../app/main.gd) and [budget proposal](../../../plans/adaptive-lighting-budget.md) warrant new integration tests. The review adds 23 distinct external URLs to the initial 75, counting URLs without fragments and excluding project links. The governing decisions are in the plan. This page records how to challenge them.

## What changed the decision

| Question | Evidence | Consequence |
| --- | --- | --- |
| Will the two Aurora palettes meet? | With life 120 and packet stride 15, run 144 leaves the newest old packet aged 105 at the transition. Its maximum coverage from the age term is 4.419%. Run 240 leaves it aged 15, up to 81.849%. | Use the longer run, retain birth colors and inspect the crossover at 2,160. A relative coverage ceiling cannot establish displayed brightness. |
| Does the original strip keep flowing? | [Resolution](../../../../app/render/lighting/lighting_patterns.gd) restarts the cue-local clock. The [shader](../../../../app/render/lighting/rgb_patterns.gdshaderinc) treats segment offset as space. The phase check below matched all 3,840 quarter-tick samples of the split wave. Zeroing each new offset disagreed on 2,880. | Copy the period, offset by elapsed turns and verify actual LED pixels. Do not shift spatial segments. |
| Can an individual brightness cap stop a white launch? | With all four sample weights 1/0.65/0.50/0.25 repeated eight times at one point the peak-weight sum is 19.2. Full-packet normalization bounds the initial sum at one for every retained prefix. | Measure release over 2–6 ticks and preserve a black swatch. Check the end-on pass separately. |
| Can a frame boundary invent a burst? | A full pool dies at 112. A new 32-lane offer arrives at 108. Expiring at display first leaves 0 versus 32 at tick 120 for two cadences. Processing by packet tick leaves 0 in both and rejects 32 each. | Preserve chronological capacity tests, even for packets dead before submission. |
| Why might a short accent disappear? | In [the existing order](../../../../app/render/lighting/lighting_vfx.gd), the owner can write before allocation. The simple cold-grant model loses 4/8 first-sample offsets at 30 FPS for uniform life 12. Resolving before submission loses 0/8 in the same model. | Test grant decisions, uploads and rendered visibility separately. Reversal of competing owner order remains an engine test. |
| Is the 18 px cap reliable? | With W values 0.05 and 0.35, naive linear trimming leaves 78.75 px of a 180 px segment. A view-space fraction of 0.015625 gives 18 px. The inverse-projection check covers 45 tuples. | Require the clipped endpoint’s own depth and test near intersections in every view. |
| Can an independence test pass without an active show? | [The original fixture](../../../../app/tests/test_lighting_flight_independence.gd) checks emission on generic lenses around a box. Optional fitted sockets could be skipped. | Q09 requires both sides in a real fitted case and a deliberately missing side that fails the positive test. |

## Reproduce the checks

Run from the repository root with a C++17 compiler and Python 3.9 or later. Put executables and evidence outside the checkout. These commands use a disposable directory on Linux.

```sh
out=$(mktemp -d)
c++ -std=c++17 -O2 -Wall -Wextra -Werror -pedantic research/wingtip-sparks/probe.cpp -o "$out/probe"
"$out/probe"
c++ -std=c++17 -O3 -ffp-contract=off -Wall -Wextra -Werror -pedantic research/wingtip-sparks/cpp-lab.cpp -o "$out/lab"
"$out/lab"
python3 -I -B research/wingtip-sparks/cues.py
python3 -I -B research/wingtip-sparks/cues.py --csv > "$out/packets.csv"
```

[Original numerical check](../../../../research/wingtip-sparks/probe.cpp) · [Event and projection lab](../../../../research/wingtip-sparks/cpp-lab.cpp) · [Audition schedule](../../../../research/wingtip-sparks/cues.py)

**Compare a build.** The CSV contains 194 packet rows for the four cue-only looks over two loops, grouped by look, side and cycle. Keys are `look, cycle, side, start, birth`. Sort or join by all five. Compare `offered` before quality reduction. Treat `death_limit` as exclusive and `max_live_after_birth` as an upper bound for the stated full-life fixture. The death limit is for this packet. It need not empty the entire pool. A zero-row trace or a missing expected key fails. Randomized lives, reduced density and optional lighting do not change this fixture's offer times. A cold join, denied show, rehearsal or deliberate gap needs a separate expected trace. Run `python3 -I -B research/wingtip-sparks/cues.py --compare TRACE.csv` on the combined four-look audit once the engine emits it. Required headers are `look,cycle,side,start,birth,offered`. Use the manifest’s zero-based cycles, absolute ticks and lowercase IDs. Extra columns and reordered rows are allowed. A duplicate, missing, unexpected or miscounted offer must fail. To test the comparator now, pass the generated manifest itself, then remove a row on a scratch copy and require failure. This checks the tool alone. The script does not read game profiles or assign production colors.

## CPU experiment

Linux, GCC 14.2, virtualized AMD EPYC 9V74. One observed run of the final lab, nanoseconds per batch of two endpoints per lane. Entries are medians of 11 round means with their ranges, 24,000 batches per round after warmup. Alternate execution order. Compare within a row. Shared inputs use drag 8, an 8 ms shutter and 50 ms between group ages. The youngest tail often clamps to age zero.

| Groups × lanes | Per lane, ns | Shared, ns | Next test |
| --- | ---: | ---: | --- |
| 1 × 4 | 135 (89–139) | 58 (46–60) | One Spray packet |
| 8 × 4 | 1,466 (1,055–2,036) | 525 (425–1,086) | Full Spray, include run discovery |
| 1 × 32 | 1,027 (783–1,708) | 164 (109–705) | One Burst, vary drag within it |
| 32 × 1 | 1,790 (1,644–2,858) | 1,760 (1,634–2,917) | No convincing benefit on singletons |

Endpoint values matched by numeric equality at six drag values and 201 offsets per group shape. GCC’s `-fopt-info-vec-all` also showed vectorization of the shared inner loop in a diagnostic build. Compiler behavior contributes to the difference. The timing omits finding groups, compaction, bounds, uploads, callbacks and rendering. This isolated result cannot predict FPS or justify a new binary. Address and undefined-behavior sanitizer checks passed in a separate build with leak detection disabled. Memory lifetime still requires engine coverage.

## Visual references

The visual review used the first two photographic previews. The third is an indexed video description only. Use these to plan shots. Exposure, scale and timing cannot be calibrated from this material. No third-party media is included.

| Study | What to borrow and how to challenge it |
| --- | --- |
| [Weston Park Model Airshow, DSC01527](https://www.airshowinternational.co.uk/images/DSC01527.jpg) · [event page](https://www.airshowinternational.co.uk/index.php/get-involved/volunteers) | Bright, bending tracks compete with a much smaller colored center. Use this as the excessive-density control. At actual pilot size ask which wing is lower before showing the crop. |
| [Airshow Display, Airborne Pyrotechnics](https://airshowdisplay.fr/medias/equipe/image/vignette/airborne-pyrotechnics.jpg) | Two full-size sailplanes appear against fields. Warm off-white fans lie inside longer, softer grey wakes. Keep the bright stroke short. Existing smoke may supply a separate dim shape. Repeat with smoke absent. |
| [Dom Mitchell for Essential RC, Steve Haughty, Weston Park 2022](https://www.youtube.com/watch?v=IhgnWWBqKh8) | A documented RC glider display combines lighting and pyrotechnics. Review at full speed before studying stills. Use as a scale and staging lead only. |
| [Riot Games, Art Education episode 7](https://www.riotgames.com/en/artedu/visual-effects) | Apply its emphasis on visual restraint to the entire installed rig. Blind reviewers to the finish and ask for bank, upright state and active side first. |
| [Christensen, Kensler and Kilpatrick, Progressive Multi-Jittered Sample Sequences, figure 1](https://research.pixar.com/docs/2018.Others.CKK.pdf#page=1) | Borrow the progressive ordering principle for angle and speed. Compare 1, 2, 4, 8, 16 and 32 retained candidates. Avoid sorting the fan from its left edge. The paper studies sampling in rendering. |
| [Unity, particle renderer, Stretched Billboard](https://docs.unity.com/en-us/engine/6000.7/manual/visual-effects/particle-systems/particle-system-modules/part-sys-renderer-module) | Camera motion and particle speed can influence stretch separately. Compare a ground observer and a camera matching the aircraft. A stationary relative point should collapse in a shutter simulation. Label a fixed world segment as a stylized trace. |
| [Brian Karis, Real Shading in Unreal Engine 4, pp. 15–18](https://blog.selfshadow.com/publications/s2013-shading-course/karis/s2013_pbs_epic_notes_v2.pdf#page=18) | Compare a point with a finite source in an approved paint material. Capture a moving glint across roughnesses with equal total energy. The paper is a model reference only. |

## Implementation references

| Source | Use in the next experiment |
| --- | --- |
| [FNV diffusion](https://www.rfc-editor.org/rfc/rfc9923.html) and [Jarzynski and Olano, Hash Functions for GPU Rendering](https://jcgt.org/published/0009/03/02/paper.pdf) | Across 40 packets × 4 lanes, selecting an eight-color index from the fixture's bottom three bits gave XOR 1 across sides in 160/160 pairs. Changing both channel and side aliased every pair. Keep the identity vector and test a separate sampler with cross-channel plots. |
| [GCC optimization reports](https://gcc.gnu.org/onlinedocs/gcc/Developer-Options.html) and [Intel data layout](https://www.intel.com/content/www/us/en/developer/articles/technical/memory-layout-transformations.html) | Inspect vectorization and alias checks before changing layout. Repeat with mixed drag and partially occupied groups. |
| [Godot CPU optimization](https://docs.godotengine.org/en/stable/tutorials/performance/cpu_optimization.html) and [Google Benchmark guide](https://google.github.io/benchmark/user_guide.html) | Compare with the actual working set and preserve observable output. No extra benchmark dependency required. |
| [PackedFloat32Array](https://docs.godotengine.org/en/latest/classes/class_packedfloat32array.html) and [server reads](https://docs.godotengine.org/en/stable/tutorials/performance/using_servers.html#getting-data-from-the-servers) | Own the staging data. Check the pinned runtime for copy costs. Keep GPU interrogation outside the timing pass. |
| [Per-instance uniforms](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/shading_language.html#per-instance-uniforms) | Distinguish node-level state from individual MultiMesh attributes. Count new skin and VFX writes separately from the lamp budget. |

## Authoring and review

| Source | Decision |
| --- | --- |
| [Niagara editor](https://dev.epicgames.com/documentation/en-us/unreal-engine/editor-ui-reference-for-niagara-effects-in-unreal-engine) and [debugger](https://dev.epicgames.com/documentation/en-us/unreal-engine/niagara-debugger-for-unreal-engine) | Reuse the existing lighting timeline with two readable tip rows, conflict navigation and a bounded diagnostic filter by side and cue. |
| [Unity VFX control API](https://docs.unity3d.com/Packages/com.unity.visualeffectgraph@17.0/manual/ComponentAPI.html) | Rehearse, pause, step and replay with the same seed. Keep isolated rehearsal distinct from a full loop with suppression. |
| [Godot screen reader integration](https://docs.godotengine.org/en/stable/tutorials/ui/creating_applications.html#screen-reader-integration) | Provide an equivalent list, stable focus and an explanation of silence. Avoid announcing particle counts every frame. |
| [Xbox XAG 118](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/118) and [W3C G15](https://www.w3.org/WAI/WCAG22/Techniques/general/G15) | Review the final moving picture for combined flash exposure, including saturated red. Use W3C as a complementary video-analysis method. No compliance or medical claim follows from the schedule. |

The photos, videos and engine references guide experiments. The checked-in work contains original notes and numerical fixtures only. Live Godot, GPU timings, installed hardware and pilot acceptance remain open.
