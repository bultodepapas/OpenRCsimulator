# Toy parachutes • Three rounds of design research

December 12, 2026 · [Implementation plan](../plans/toy-parachute-drop.md) · [Starting revision](https://github.com/bultodepapas/OpenRCsimulator/commit/8602e24a1e172b16842cb3d0286e83e321f2ecea) · [Earlier audit](toy-parachute-2026-12-12.md) · [Reproduce the experiments](#reproduce)

**Can a pilot recognize the same tiny toy from the moment it leaves the pod until the next circuit?** Start with a cream stripe visible beneath the wing. As the lines stretch, the stripe opens into broad panels. When the figure touches grass the same fabric folds to one side. A weak result at any of these three distances tells us where to spend the next rendering budget.

This ledger adds **45 external sources, 15 per round**. Each row separates the observation from the team's proposed use. Community accounts suggest player stories. Physical studies constrain what to observe, with no assumption that coefficients transfer across scales. Graphics references suggest techniques to compare on the pinned engine. The three experiments below use synthetic inputs. None qualifies a simulator build, a real toy, a player experience or a device.

## Round 1

**What makes a flight memorable and what can we actually measure?** Start with club traditions and science exhibits. Compare their visual cues against experimental observations of descent. The resulting design keeps size in the dynamics, identity in the fabric and two independent cues for motion. This informs TPD-02c, 03a/c, 05b/c and 07d.

| ID | Source | Observation | Decision or test for OpenRC |
| --- | --- | --- | --- |
| A01 | [Boyacá tourism · Festival del Viento y las Cometas](https://situr.boyaca.gov.co/ferias-y-fiestas/festival-del-viento-y-las-cometas/) | Miniature, giant and acrobatic kites share the windy season over Villa de Leyva. | Try **August in Boyacá** with a common hem across a mixed-size trio. Evoke scale and color without adding kites or reproducing an event. |
| A02 | [J. Sedovic · Model Aviation](https://library.modelaviation.com/article/radio-control-skydiving) | An RC skydiver recalls gusty conditions at Muncie and long walks to recover jumpers. | After one circuit, have a spectator identify where a toy came to rest. His parafoils were steerable. Leave steering out. |
| A03 | [Neroche · The Grand Teddy Bear Jump](https://www.nerochevillages.org.uk/media/Newsletter/Neroche%20Newsletter%20Summer%202024.pdf#page=4) | The community account describes 33 entrants, announced by number, name and owner. | Number swatches 1–4. Cancel halfway and verify the next number after restore. Borrow identity from the tower event, never its launch mechanics. |
| A04 | [National Model Aviation Museum · Dolly Bears](https://www.modelaviation.com/dolly-bears-aldenhuysen) | The museum keeps handmade bears associated with a modeler and the hobby community. | Compare an original round-eared stitched toy and a tiny plain aviator at the same triangle budget. Check silhouette only at close range. No replicas. |
| A05 | [Nagoya Science Museum · Slow Falling Shape](https://www.ncsm.city.nagoya.jp/cgi-bin/en/exhibition_guide/exhibit.cgi?id=S210&keyword=fly) | The exhibit uses windborne seeds to explain slow descent. | Sketch **Dandelion** with a dark hub, pale ribs and simple boundary. Remove fine ribs first at distance. Do not give it seed aerodynamics. |
| A06 | [Museum of Life and Science · Launch Lab](https://www.lifeandscience.org/explore/launch-lab/) | Visitors compare floating and spinning objects at five wind stations. | Offer a paused, optional comparison of two saved or synthetic samples in Workshop. Change only size or airflow at a time. No live weather writes. |
| A07 | [Otterndorf kite festival · programme](https://www.drachenfest-otterndorf.de/programm/) | The programme lists many kite forms, plush-toy parachuting and possible evening flying. | Test two toys against a cluttered treeline and bright clubhouse windows. The schedule does not establish night drops. |
| A08 | [JSME Fluids Engineering Division · Parachute](https://www.jsme-fed.org/experiment-e/2013_10/002.html) | The demonstration contrasts a falling ball with and without a canopy and describes the initial acceleration. | Separate elapsed descent time, opening interval and late steady speed in traces. Its shape and mass differ from ours. |
| A09 | [Johari and Desabrais · Journal of Fluid Mechanics](https://doi.org/10.1017/S0022112005004490) | Flexible water-tunnel models showed periodic diameter changes related to wake motion. | Evaluate a subtle radial pulse separately from whole-canopy lean. Compare constant and speed-scaled timing. The reported ratio belongs to the tested flow. |
| A10 | [JSME · Oscillation of a concave body](https://doi.org/10.1299/jsmemecjo.2008.5.0_357) | Model tracks changed between straight, curved and circular motion under different constraints. | Plot the canopy center in two axes for a cross-gust and a rotating gust. Reject a locked single-axis loop. Keep amplitudes provisional. |
| A11 | [Martins et al. · UTFPR](https://periodicos.utfpr.edu.br/rbfta/article/view/18034) | Different vent variants showed different drag-force variability under the experimental conditions. | Report mean descent and variability separately. A decorative crown mark stays cosmetic. Do not infer toy vent dimensions or coefficients. |
| A12 | [Dynamics of a Small Unmanned Aircraft Parachute System](https://www.scielo.br/j/jatm/a/rDFPNWbHLhSVrGTY4PhqtQB/) | Wind-tunnel results challenged extrapolation of inflation timing to a different scale. | Repeat the same opening law at zero, low and high relative speeds. Compare visual fill times. Keep a fixed game clock pending toy observations. |
| A13 | [NASA · Photographic Volume Estimation](https://ntrs.nasa.gov/citations/20170003950) | Combined side and upward imagery revealed non-circular sections and tilt effects. | Capture rim, crown and suspension points from two axes at equal ticks. A single silhouette cannot establish volume or drag. |
| A14 | [Tracker · Calibration points](https://tracker.physlets.org/help/calibration.html) | Two visible reference points with known coordinates establish image scale and orientation. | For a consented observation, record reference plane, frame times and scale uncertainty. Avoid measuring absolute speed from an uncalibrated moving camera. |
| A15 | [ESA CanSat · Parachute design, pp. 19–20](https://cansat.esa.int/wp-content/uploads/2023/09/T10_Parachute_Design_EN.pdf#page=19) | The guide connects wind, time aloft and drift, and separates height and speed graphs. | Compare co-moving open canopies over a plane. Equal horizontal position at equal age can coexist with different final positions. See experiment 1. |

**Decision carried forward.** A rolled stripe must read as the same fabric from both sides and at rest. A width change and a swinging center can be confused in one camera. Record both axes, and judge the effect again when the medium canopy spans only five pixels. [Experiment 1](#experiment-1) isolates the time that each size spends in the air.

## Round 2

**How much of that story survives projection?** Investigate shape construction, fabric shading, color filtering, view ownership and accessible cues. Apply the results in TPD-02c, 03e, 05a–d and N04b. Borrow techniques and test questions only. No third-party models, shaders, sound files or libraries enter the build.

| ID | Source | Observation | Decision or test for OpenRC |
| --- | --- | --- | --- |
| B01 | [GPU Gems 3 · Detail bending](https://developer.nvidia.com/gpugems/gpugems3/part-iii-rendering/chapter-16-vegetation-procedural-animation-and-shading-crysis) | Artist-controlled vertex channels separate edge stiffness and phase. | Generate independent seam, hem and delay weights. Repaint all sectors and compare the exact rim points. Borrow the control scheme only. |
| B02 | [Gillette et al. · Real-Time Dynamic Wrinkling](https://www.cs.ubc.ca/labs/imager/tr/2015/CoarseClothWrinkle/gillette_2015_CoarseClothWrinkle.pdf) | Wrinkles tend to form perpendicular to compression in the model. | Test sparse radial pleats when the skirt bunches circumferentially. Fade them as tension grows. Skip runtime tessellation. |
| B03 | [Dynamic Wrinkling on Coarsely-Meshed Cloth](https://rupeshkmr.github.io/wrinkle-dynamics/) | The work separates coarse shape from wrinkle parameters and reconstructs a coherent phase. | Keep folds indexed by material coordinates and age. Verify no crawling at a seam after re-entry. Skip two-way cloth coupling. |
| B04 | [GPU Gems · Surface orientation](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models) | Parametric surface derivatives give deformed normals. | Test canopy tangents against finite differences away from the crown and a finite fallback at the pole. The water model does not transfer. |
| B05 | [Khronos · glTF 2.0 doubleSided](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html) | Back faces use reversed lighting normals in the double-sided material convention. | Light the same test patch from each side. Expect one effective reversal. Verify the engine result before adding any manual flip. |
| B06 | [Filament · Cloth model](https://google.github.io/filament/main/filament.html) | Its fabric reference describes a softer specular response than hard surfaces. | Compare broad fabric highlights against the compact shiny pod in low sun and lantern light. No new BRDF dependency. |
| B07 | [GPU Gems · Fast Filter-Width Estimates](https://developer.nvidia.com/gpugems/gpugems/part-iv-image-processing/chapter-25-fast-filter-width-estimates-texture-maps) | The pixel footprint helps prefilter procedural patterns. | Filter alternating color coverage before the stripe phase wraps. Compare against a dense reference in experiment 3. Avoid copying the legacy implementation. |
| B08 | [Godot · Procedural geometry](https://docs.godotengine.org/en/4.8/tutorials/3d/procedural_geometry/index.html) | ArrayMesh supports indexed surfaces with per-vertex data. | Bake radial topology and stable seam coordinates once. Compare steady mesh creation and submission counters on four slots. |
| B09 | [Godot · GeometryInstance3D](https://docs.godotengine.org/en/4.8/classes/class_geometryinstance3d.html) | Custom bounds and culling margins control the visible envelope. | Bound all shape extremes including the collapsed sideways pose. Test the most displaced vertex just inside the frustum. Avoid a world-sized bound. |
| B10 | [Godot · Camera3D](https://docs.godotengine.org/en/4.8/classes/class_camera3d.html) | Screen projection alone can produce a result for a point behind the camera. | Reject behind-camera overlays. Near-plane straddlers need conservative clipping. The aircraft inset is a separate view contract. |
| B11 | [Godot · Spatial shaders](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html) | The shader exposes facing, and reading or writing ALPHA puts a material on the transparent path. | Keep the cloth opaque. Compare underside and crown over sky and trees. Reserve transparency for a granted halo or existing effect. |
| B12 | [Godot · Shading language](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shading_language.html) | Instance parameters belong to geometry instances. Uniform counts and some sampler patterns are constrained. | Pack colors, fill and phase in a small fixed layout. Test two unlike toys sharing a material on Compatibility. Do not assume one per-node setting can address a MultiMesh element. |
| B13 | [Xbox XAG 102 · Contrast](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/102) | The guide recommends 4.5∶1 for important standard-sized UI. | Measure the composited count over clouds, water, grass and dusk. Add local backing if needed. This threshold applies to UI, never to illuminated fabric. |
| B14 | [Xbox XAG 103 · Additional channels](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/103) | Color alone cannot convey essential information. | Use the slot number, pattern name, status text and swatch. Test four identical colors, no sound, grayscale and keyboard navigation. |
| B15 | [Xbox XAG 117 · Motion](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/117) | Moving and automatically changing UI can interfere with reading. | Open comparisons paused. Let the player step through stills. Editing a color or moving focus leaves both clocks still. |

**Decision carried forward.** Use a shared dome with cheap near detail, a filtered midrange pattern and a simple far silhouette. [Experiment 3](#experiment-3) compares sampling methods. Separately, OpenRC's [aircraft magnifier](../../app/render/camera/magnifier.gd) shows a sky backdrop with a carrier-specific mask and clipping range. A detached toy in this view could appear clear of terrain even when the main view correctly hides it. Keep the mounted pod eligible. Check masking on the exact separation tick.

## Round 3

**How would we disprove these choices?** Test input races, missed first contacts, cold restores, temporal artifacts, a misleading performance comparison and a sound cue that a player might never hear. Carry these controls into TPD-03d/e, 04d, 06a/c/d and 07b–d.

| ID | Source | Observation | Decision or test for OpenRC |
| --- | --- | --- | --- |
| C01 | [Godot · Input](https://docs.godotengine.org/en/4.8/classes/class_input.html) | An action can be just pressed even after a rapid release. The API distinguishes event queries from polling. | Inject a full tap between ticks while polling is also enabled. Expect one intent. Test key echo, duplicate sources and reconnect held high. |
| C02 | [Hypothesis · Stateful tests](https://hypothesis.readthedocs.io/en/latest/stateful.html) | Rule-based tests compose actions with preconditions and invariants. | Generate sequences of load, edge, interrupt, accepted advance, fault and restore. Minimize a failure to the shortest reproducible command trace. No shipping dependency. |
| C03 | [SciPy · solve_ivp events](https://docs.scipy.org/doc/scipy/reference/generated/scipy.integrate.solve_ivp.html) | A sign test at interval endpoints can miss multiple crossings. | Add the analytic crest and grazing controls in experiment 2. An exhausted search without a clearance proof cannot return a clean miss. |
| C04 | [Box2D · Determinism](https://box2d.org/posts/2024/08/determinism/) | Scheduling, ordering and floating-point contraction can alter repeated outcomes. | Run tick 328 with reversed presentation-pool order and different worker completion order. Compare event bytes and native counters. Keep OpenRC's own FP policy. |
| C05 | [Factorio · Friday Facts 270](https://www.factorio.com/blog/post/fff-270) | The developers use observable equivalence after save, exit and load to test deterministic serialization. | Resume ticks 147, 184 and 327 in fresh processes. Compare the very next row and first divergent field. Do not equate a same-process seek with a cold restart. |
| C06 | [JCGT · Bounds of a clipped sphere](https://jcgt.org/published/0002/02/05/paper.pdf) | Off-axis perspective and near-plane clipping complicate projected bounds. | Move an enclosing sphere across the near plane. Preserve a visible rim even as the center goes behind the eye. Bounds are a conservative test, never the visible outline. |
| C07 | [Yang et al. · Temporal antialiasing](https://research.nvidia.com/labs/rtr/publication/yang2020survey/) | Temporal accumulation requires history validation. | Move a toy behind a tree, toggle an uplight, then restore. Compare stale outline duration with temporal processing disabled where possible. Never reset global history for a toy without evidence. |
| C08 | [Mantiuk et al. · ColorVideoVDP](https://www.cl.cam.ac.uk/~rkm38/pdfs/mantiuk2024_ColorVideoVDP.pdf) | The comparison includes display response and temporal perception. | For an optional offline check compare synchronized slow pans at matched exposure, resolution, display and frame rate. Inspect local errors separately from full-frame averages. No score substitutes for pilots. |
| C09 | [ITU-T P.910 · July 2022 §7.4](https://www.itu.int/rec/dologin_pub.asp?id=T-REC-P.910-202207-S%21%21PDF-E&lang=e&type=items) | This edition describes subjective pair comparison in both orders. | Hide variant labels and counterbalance AB/BA. Ask about naturalness separately from recognition. This is a playtest adaptation of a dated method, with no certification claim. |
| C10 | [NIST · Randomized blocks](https://www.itl.nist.gov/div898/handbook/pri/section3/pri332.htm) | Blocks control nuisance factors that would otherwise obscure treatment differences. | Pair runs within device, power state, scene, tape and preset. Never pool a weak GPU with a desktop to clear a budget. |
| C11 | [Google Benchmark · Interleaving](https://google.github.io/benchmark/user_guide.html) | Varying repetition order helps reduce drift from changing machine state. | Shuffle matched pairs with a recorded seed and balance order. Add unchanged A/A pairs. If the sign flips by order or falls inside control noise, report inconclusive. |
| C12 | [Godot · RenderingServer](https://docs.godotengine.org/en/4.8/classes/class_renderingserver.html) | GPU measurements must be enabled. Each drawn viewport contributes its own timing. | Collect each completed viewport once and keep inset-off and inset-on controls. Missing or disabled timings are unmeasured. Log caps and power state. |
| C13 | [Intel PresentMon · Console metrics](https://github.com/GameTechDev/PresentMon/blob/main/README-ConsoleApplication.md) | Display interval and render-present latency describe different parts of the pipeline. | On a supported Windows host compare displayed cadence with engine render time. Retain tool version and metric names. Neither metric establishes input latency by itself. |
| C14 | [Godot · AudioStreamPlayer3D](https://docs.godotengine.org/en/4.8/classes/class_audiostreamplayer3d.html) | A positive maximum distance sets an audible boundary and interacts with attenuation. | Audition one short rustle at opening in a close view. Let the audio owner handle distance exactly once. Silence at distance is acceptable. |
| C15 | [Xbox XAG 104 · Captions](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/104) | Captions can convey non-speech effects and other important audio cues. | Keep count and release status understandable with audio muted. If a new sound conveys additional information, provide a localized equivalent and check for duplicate notifications. |

**Decision carried forward.** Preserve a third collision result for an unresolved interval. Verify presentation on cold restarts and near-plane crossings. Compare variants inside a matched device block, recording both direction and noise. Keep pilot recognition separate from timing and from judgments of beauty.

## Reproduce

From the repository root with Python 3.10 or later, run the [new checks](../../research/toy-parachute/observations.py) alongside the [original reference](../../research/toy-parachute/probe.py).

```sh
python3 -B research/toy-parachute/probe.py
python3 -B research/toy-parachute/observations.py
```

The second command imports the first file's constants and split step. It requires only the standard library. An invariant violation raises an error. The numbers below are rounded outputs from this study. Compare invariants before interpreting last-digit differences between math libraries.

Before measuring drift, the script checks the [capture sheet](../plans/toy-parachute-drop.md#51-state-and-release-lifecycle) using integer comparisons on the nominal opening ramp. The 10%, 50% and 90% endpoint crossings are at 213, 256 and 300. It also checks the coincidence of full opening and fourth departure at 328. This checks the authored tape arithmetic only. The session still needs to demonstrate the actual events.

### Experiment 1

**Does a larger canopy drift faster?** Start fully open, 12 m above a flat plane, vertically at rest, moving east at the same 2.25 m/s as the air. Use zero vertical wind, the earlier constant density and unchanged test mass and coefficients. Relative horizontal speed stays zero. At one second every size has moved 2.25 m east. They reach the same plane at different times.

For terminal speed V, height H and gravity g, the analytic contact time from vertical rest is `V/g × acosh(exp(gH/V²))`. Look near that time for two consecutive 240 Hz states bracketing the plane. Interpolate their chord. Require absolute time error under 3 ms and east displacement within 1e-9 m of wind speed times numerical contact time. This test uses the known solution to locate the interval. It does not validate a general collision search.

| Open diameter | Analytic time (s) | Chord time (s) | East at chord contact (m) |
| --- | ---: | ---: | ---: |
| 0.35 m | 3.948841 | 3.948772 | 8.884737 |
| 0.55 m | 5.992173 | 5.991893 | 13.481759 |
| 0.80 m | 8.604621 | 8.603743 | 19.358423 |

**Design consequence.** In this fixture the extra distance comes entirely from time aloft. Use two stills at the same age and then one still per arrival to teach this visually. A banked release, opening delay or wind gradient changes the comparison.

### Experiment 2

**Can a fixed series of gap checks certify clearance?** Along a normalized chord s from 0 to 1, use the synthetic signed gap `(s − c)² + b` in metres. Both endpoints are clear in every row. Compare known first roots with the boolean result of sampling all 33 endpoints of 32 equal intervals.

| Center c | Offset b (m) | First contact s | Any sampled gap ≤ 0? |
| ---: | ---: | ---: | --- |
| 0.5 | −0.0625 | 0.25 | Yes |
| 25/64 | 0 | 0.390625, tangent | No |
| 25/64 | +0.0001 | None | No |
| 25/64 | −0.0001 | 0.380625 | No |

The final case exits again at 0.400625. The nearest probes show +0.144140625 mm while the true minimum is −0.1 mm. A post-hit penetration tolerance says nothing about whether a hit was found. This is a counterexample to uniform sampling alone. It establishes no defect in an installed field query.

**Positive control.** The script also queries an exact minimum on any closed subinterval by clamping the parabola’s vertex to its endpoints and using rational arithmetic. One initial query proves a miss or establishes contact somewhere. If contact exists, each subsequent query asks whether the left half contains contact. Retain it if so, otherwise keep the right half. After 12 splits all three first roots lie in intervals of width 1/4096 of the chord, including the tangent. With only four queries the hit intervals remain unresolved at that precision. An unavailable certificate also returns unresolved. This oracle depends on the known quadratic. Actual terrain providers must establish their own bounds and cost.

**Design consequence.** Require a conservative clearance proof before discarding an interval. A certified minimum can identify a tangent without a change of sign. Subdivide uncertain intervals left first. When the bounded search cannot certify the earliest outcome, report the unresolved interval and follow the precommit fault path. An uncertain earlier candidate takes priority over a definite later hit. Use this fixture to review the provider contract before optimizing C++.

### Experiment 3

**Can we preserve alternating panels without unstable color?** Use a planar disk with eight alternating sectors valued 0 and 1 in linear space. The 5.144 px case approximates a face-on 0.55 m diameter at 100 m with 1080 px vertical resolution and a 60° vertical field of view. Foreshorten the disk vertically for the tilted cases. Compare center sampling with a box approximation in panel space. The filter estimates angular width from the local sum of absolute phase derivatives, integrates the periodic pattern with a piecewise linear primitive and uses its mean at the center or for spans of at least two panels. This last step is an approximation for nonintegral periods.

Use three starting offsets (0.07, 0.41 and 0.83 panel widths) and nine frames of horizontal movement at 1/8 px per step. Keep only pixels fully inside the disk. The reference is a regular 16 × 16 grid per pixel. Require the four aggregate metrics to change by less than 0.01 when compared with an 8 × 8 reference. Check periodicity, the angular seam, finite center and coverage bounds separately.

**MAE** is mean absolute coverage error against the reference. **Change** is mean absolute change in signed error at a fixed screen pixel across adjacent frames in which it is fully inside the disk. Both metrics are unitless. Smaller is better. Change measures sampling behavior and cannot establish perceived flicker.

| Width (px) | Tilt | Center MAE | Filter MAE | Center change | Filter change |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 5.144 | 0° | 0.269568 | 0.062404 | 0.148698 | 0.028063 |
| 5.144 | 45° | 0.347528 | 0.069127 | 0.151910 | 0.035169 |
| 12.000 | 0° | 0.109711 | 0.030721 | 0.062599 | 0.012825 |
| 12.000 | 45° | 0.135831 | 0.036121 | 0.063136 | 0.014516 |
| 32.000 | 0° | 0.039734 | 0.011680 | 0.022836 | 0.004710 |
| 32.000 | 45° | 0.048425 | 0.013691 | 0.023139 | 0.005067 |

Both errors fell in all six cases. This isolates the interior pattern on a plane. A curved lit dome, its edge, the lines, shadows, actual anti-aliasing, occlusion, display response and GPU cost remain untested. Compare the filter against a single mean color and a mipmapped alternative on each renderer. Choose the least expensive option that passes the pilot and motion checks in [the plan](../plans/toy-parachute-drop.md#9-test-and-evidence-matrix).
