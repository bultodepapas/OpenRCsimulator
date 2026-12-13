# Home vehicle and paint switching on Apple M1

On Ángela’s M1, keeping speculative flight loading out of the Vehicles page and paint gallery reduced median first-Corsair selection from 5.08 s to 3.42 s. A previously displayed factory paint returned in about 24 ms. Cold stock appearances still take seconds. [Implementation plan and acceptance targets](../../../plans/instant-home-vehicle-switching.md)

## Matched route

Five fresh processes per build exercised the same eight GUI inputs. Each process started with a private profile, the factory Ugly Stik, the Club field and daytime lighting. The baseline used `85bba2049` with optional stage events. The candidate used the runtime at `830cbf6de`. Both used the same probe, production `scene_trim` mode and 350 ms delay. The timing runs excluded image readback. Baseline and candidate screening ran in alternating order for the scheduling change. The browsing policy was then measured in a separate five-run block. The OS, shader and import caches were warm. These samples support medians for this configuration. [Schedule](schedule.jsonl) · [All timed samples](timed-samples.csv)

The table gives milliseconds from keyboard event dispatch to the engine draw with the matching selected root. Feedback is the matching selected card or row at a draw. The gallery stayed open during try-on.

| Selection | Parent draw | Candidate draw | Parent feedback | Candidate feedback |
| --- | ---: | ---: | ---: | ---: |
| Ugly Stik, Silver Ace | 635 | 582 | 23 | 29 |
| Ugly Stik, restore factory | 24 | 24 | 24 | 24 |
| F4U Corsair, first row visit | 5,080 | 3,418 | 129 | 97 |
| Corsair, Coastal Three Tone | 2,019 | 1,866 | 23 | 24 |
| Corsair, restore factory | 24 | 25 | 24 | 25 |
| Vantage Jet, first row visit | 1,027 | 919 | 71 | 71 |
| Bisonte MT8, first row visit | 524 | 436 | 24 | 24 |
| MT8, Azul Glaciar | 114 | 91 | 23 | 23 |

In candidate run 3 the first Corsair spent 2,621 ms between resource submission and readiness, 471 ms building, and 222 ms in geometry preparation through commit. Its worst draw gap across the five runs was 484 ms. On this route asset preparation and synchronous construction still dominate. The first Silver Ace card also took 6 ms longer to show feedback at the median. Further work needs to improve both response and final draw.

## Correctness and scope

- The separate full-stock tour showed all 68 scheduled appearances across 15 vehicles. The slowest selection in that single ordering took 5.16 s for the Vantage Jet’s `elan_35` paint. Per-appearance numbers include first-use effects. [Full roster samples](full-roster.csv)
- Forward and reverse arrow bursts offered inputs at 50 and 100 ms respectively. Each finished on the requested Ugly Stik. Of 30 inputs in each burst, 27 forward and 28 reverse requests were superseded. The final inputs reached matching draws in 22 and 13 ms.
- In the separate image pass the same model, paint, camera and shadow owner were checked at the first matching draw and two draws later. Parent and candidate settled RGB samples matched at all nine scheduled stops. Samples covered the interior of the projected model rectangle on a six-pixel grid to the right of the gallery. Factory and alternate images differed for both the Stik and Corsair. The first reported draw can still differ from its settled image. Engine timing excludes physical input and screen scanout. [Settled Corsair gallery capture](corsair-gallery.jpg)
- The machine used the stock Godot 4.8-beta2 editor, Metal Mobile, Apple M1, AC power and Dummy audio. The built-in Retina panel is 2560×1600. Godot reported a 2880×1800 window, the capture was 2880×1800 and the per-input viewport scale was 0.666667. The saved graphics configuration and render scale matched across arms. Actual internal drawable dimensions and panel presentation latency were not independently measured.
- A secondary experiment enabled ResourceLoader subthreads. Another skipped Monster Car 2 drive-track compilation for parked models. Neither demonstrated a repeatable 5% improvement across its complete route, so both keep the existing production behavior. Production keeps the three-model limit and the last valid model while an uncached selection prepares.

## Integration and immediate flight

After integrating concurrent Club scenery changes, the control at `b5a392aa5` and the candidate at `8fb7ec629` each drew all eight selections in one further run. The first Corsair took 3.59 s and 3.48 s respectively. Its Coastal Three Tone paint took 3.76 s and 2.01 s. The candidate also passed the checked fixtures for preview requests, cache, resources, preparation, gallery, favorites, aircraft flow, stock selection, launch cancellation and Quit.

A separate candidate run added Godot's `--verbose` flag to the same switch schedule. Between the imported scene load and its completion, the engine logged 28 Basis Universal texture conversions totaling 1,745 ms for the factory Corsair and 28 totaling 777 ms for Coastal Three Tone. The outputs were ASTC 4×4 and ETC2 RG11. Across the Vantage Jet scene load, 20 conversions to ASTC 4×4 totaled 131 ms. These per-texture durations identify the Corsair as the first candidate for a target-native texture packaging trial. GPU upload and the effect on complete switches require a paired trial.

Five fresh processes per arm pressed Fly on the first Home draw with the factory Ugly Stik and returned to Home. Median first Home draw went from 8.77 s to 8.65 s. Fly to first flight draw went from 5.46 s to 5.62 s, and return to Home from 882 ms to 907 ms. Both arms used the GDScript reference flight backend under the probe's weather settings. All ten cycles drained preparation and released audio. This small sample establishes a working handoff on this configuration. The slower launch and return medians remain part of the performance qualification. [Immediate flight samples](home-fly.csv)

To repeat the comparison, use an imported disposable checkout for each arm and the same probe and JSONL schedule across arms. Use `git apply --unidiff-zero` with the [trace-only patch](parent-trace.patch) on the parent for the comparable stage boundaries. Start each process under a fresh output path and profile. Use a separate `--switch-capture` pass to collect the images and projected rectangles. The [probe instructions](../../../../research/performance/README.md#home-vehicle-and-paint-switching) describe platform-specific profiles and output.
