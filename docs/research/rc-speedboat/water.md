# Sprint 460 · Water research and test plan

28 December 2026 · RCB-06 / RCB-07 · [Original research](README.md) · [Implementation audit](audit.md)

**Question.** How can a 460 mm deep-V craft show weight transfer, wetting and a short freshwater wake without adding simulation state or a second full-screen water pass? Review the mechanics first, compare real-time rendering options, then check integration and cost. Each entry separates a published observation or documented capability from a proposed OpenRC experiment. Publisher abstracts and excerpts are sufficient for qualitative screening only. No source supplies calibrated Sprint coefficients. The repositories are references only.

## A. Hull, propeller and freshwater

### 01 · Which side should throw water in a turn?

[Planing hulls in yaw](https://www.sciencedirect.com/science/article/pii/S002980181500089X) connects oblique entry to asymmetric hydrodynamic loading. Use [rigid-body point velocities](https://ingmec.ual.es/tmm/L02_01b_rigid_body_kinematics.html) at the appendages. Calculate the two wetted widths from the actual heel and relative surface slope. Mirror the roll and check that the two sides exchange roles. Steering input alone fails this test during countersteer.

### 02 · Where should a spray sheet originate?

[Spray rail and chine strip experiments](https://www.sciencedirect.com/science/article/pii/S0141118722000803) compare several distinct geometries on a common hull. The result depends on the deflecting surface. Start at the wetted intersection of the existing V rather than assuming the entire 135 mm beam throws spray. Check a level shallow cut against deadrise geometry.

### 03 · How should a re-entry differ from steady running?

[Wedge entry experiments](https://pureportal.strath.ac.uk/en/publications/an-experimental-investigation-into-the-constant-velocity-water-en/) measure velocity and force during controlled vertical immersion. A fast entry merits a transient response. Use a positive gap-closing rate at the contact point as an indicator. Compare approach and separation at equal forward speed. Avoid a second slamming load without calibration.

### 04 · Does shaft speed imply useful thrust?

[SINTEF on partial immersion](https://www.sintef.no/en/publications/publication/0198cc911cd7-4466d71f-17d5-4c46-be6a-2de409e10812/) reports greater load variation and lower average loads during emergence. Retain the wet-disc gate even as the shaft spins up. Check fully exposed, partially immersed and loaded conditions. A disc-area approximation cannot resolve blade impacts.

### 05 · Should prop wash look like a pair of hull waves?

[Propeller wake velocimetry](https://onepetro.org/JSR/article/48/02/168/174980/Experimental-Investigation-of-the-Propeller-Wake) distinguishes blade wakes and trailing vortical structures at different loads. Give the centreline an independent churning texture and time scale. A wet spinning prop with a dry transom must still be able to produce a narrow wash. Do not synthesize individual blade pulses at display frequency.

### 06 · How long should the white track stay bright?

[Freshwater and saltwater breaking waves](https://journals.ametsoc.org/view/journals/phoc/30/7/1520-0485_2000_030_1809_bpbbwi_2.0.co_2.xml) document differences in bubble populations and persistence. Prefer a brief bright core followed by a thin broken trail for the Club lake. Compare the same track immediately before cutting power and one second later. No ocean lifetime transfers directly.

### 07 · Should froth disappear uniformly?

[Laboratory foam decay](https://journals.ametsoc.org/abstract/journals/phoc/43/6/jpo-d-12-0148.1.xml) identifies a bubble-fed stage and the influence of surfactants. Separate fast loss of white coverage from a weaker remnant. Verify bounded extinction, even after a long pause. The local water chemistry is unknown.

### 08 · Is one wake angle valid across the basin?

[Finite-depth wakes](https://arxiv.org/abs/1505.04336) distinguish the outer wedge and the line of strongest peaks. Depth Froude number matters. Keep the existing speed-dependent envelope as a visual estimate. A future depth law needs runs at equal speed and several known depths, especially near critical flow.

## B. Real-time graphics and game references

### 09 · What separates spray, foam and bubbles?

[SideFX whitewater](https://www.sidefx.com/docs/houdini/fluid/whitewater.html) assigns different motion to airborne ejecta, surface material and buoyant bubbles. Here the affordable split is ballistic spray plus a surface bubble mask. Test that spray meets a moving surface while foam follows it. Defer submerged volume tracking.

### 10 · Could a particle change its state after impact?

[Ihmsen and colleagues](https://citeseerx.ist.psu.edu/document?doi=72ec134f3c87c543be5f95330f73f4eb383c5511&repid=rep1&type=pdf#page=1) classify diffuse material by surrounding fluid. This model has no particle neighbourhood. Compare droplet height with the local free surface and stop drawing after contact. Avoid relabelling every crest fragment as airborne.

### 11 · Why retain history through a turn?

[Wave particles](https://cemyuksel.com/research/waveparticles/waveparticles.pdf#page=1) use local wave contributions that travel after emission. Keep a world-space history of each deposit's orientation and side contact. A left-to-right reversal should leave the old curve in place, even when the camera moves.

### 12 · When does a shallow-water solver help?

[Dispersive shallow-water research](https://research.nvidia.com/labs/prl/shallow-water-simulation/files/Dispersive_Waves_in_SWE.pdf#page=11) adds wavelength-dependent propagation to a depth model. Interactive waves require additional state, boundaries and stability checks. Defer until crossing the boat's own wake has an energy budget and a replay contract. Test the present approximation for identical dynamics with graphics disabled.

### 13 · How should a shoreline limit propagation?

[Crest's ocean simulation](https://crest.readthedocs.io/en/4.12/user/ocean-simulation.html) uses depth information for attenuation and foam. Use available distance to shore as a conservative limit on local visual expansion. Check that moving the source onto land cannot allocate or prolong a wake. A full dynamic grid is a separate cost.

### 14 · Which wavelengths need geometry?

[GPU Gems on water](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models) separates mesh-scale motion from fine normal variations. Preserve long-wave heights for contacts and markers. Put short trailing ripples into the existing local wake shading. Compare the waterline in calm and wave modes with fine detail disabled.

### 15 · How can foam move without sliding across a turn?

[Directional flow](https://catlikecoding.com/unity/tutorials/flow/directional-flow/) treats orientation and speed separately. Keep the large eddy field in lake coordinates and move a finer layer along the deposited direction, bounded by age. Inspect joins on a straight and in alternating turns. Excessive distortion creates visible seams.

### 16 · Is persistent foam the same as breaking water?

[A Godot 4 shader example](https://github.com/emilje/godot-water-shader) demonstrates persistent foam and Gerstner displacement. Borrow the distinction between a source and its persistence. Keep the existing height law authoritative. A horizontal Gerstner offset would move the visible contact away from the physics query.

### 17 · What should a player read at a glance?

[Interviews on game oceans](https://www.washingtonpost.com/video-games/2023/03/28/video-game-water/) describe designing the scale of waves around a game's experience. Test the boat from shore, chase and deck height. Keep the next buoy, hull attitude and heading readable. Deep-sea swell dimensions would dwarf this hull.

### 18 · Would a half-resolution particle pass be cheaper?

[GPU Gems 3 on off-screen particles](https://developer.nvidia.com/gpugems/gpugems3/part-iv-image-effects/chapter-23-high-speed-screen-particles) discusses transparent fill cost and reduced-resolution compositing. The Sprint trail occupies a small moving area. Collapse expired and dry primitives before fragment shading. Require measured fill pressure before adding a separate render target.

## C. Godot, C++ and verification

### 19 · How many draw submissions are necessary?

[Godot MultiMesh](https://docs.godotengine.org/en/stable/classes/class_multimesh.html) batches repeated geometry and culls the batch as a unit. Keep a single bounded trail. Verify visible count, index count, capacity, reset and frame draw calls. Dispersing unrelated trails across the map would invalidate this culling assumption.

### 20 · What can the shader reconstruct reliably?

[Godot spatial shader inputs](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html) include instance transforms, custom data and a global engine clock. Store per-deposit state once. Derive age from accepted presentation time, including pause and wrap. Test exact repeats around the eight-second rebase and the shared 1,024-second wrap.

### 21 · Can transparent sorting hide a defect?

[Godot 3D performance guidance](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html) explains the expense and ordering of transparent surfaces. Avoid stacking multiple independent trails at the same depth. Inspect both banks, oblique hull angles and the deck camera. Reject obvious translucent rectangles or spray visible through the hull.

### 22 · What happens when time jumps?

[Godot interpolation guidance](https://docs.godotengine.org/en/stable/tutorials/physics/interpolation/physics_interpolation_quick_start_guide.html) calls out teleport streaks. Keep accepted observations distinct from interpolated presentation. Clear emissions on a real restart and preserve them across a pause. Exercise retrieval and replay at different render cadences.

### 23 · Where should the per-tick calculations live?

[Godot's C++ extension example](https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/gdextension_cpp_example.html) demonstrates the native method boundary. Extend the existing stern observation with compact numeric results. Keep node creation on the scene side. Check sample values directly against the reference and verify which backend loaded.

### 24 · Can an old extension masquerade as a successful test?

[godot-cpp](https://github.com/godotengine/godot-cpp) distinguishes binding versions and API targets. Rebuild with the project's matching headers and library. Confirm the local receipt and actual native selection before claiming parity. A reference-only pass remains useful for portability.

### 25 · Should every tick upload a full buffer?

[Godot MultiMesh optimization](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) describes contiguous C++ buffers for large updates. Here most accepted ticks change zero or one record. Compare incremental writes with the bytes required to rewrite the entire ring. Retain sparse writes unless the measured bottleneck is submission overhead.

### 26 · Where can C++ save memory traffic?

[Godot CPU optimization](https://docs.godotengine.org/en/stable/tutorials/performance/cpu_optimization.html) explains locality costs. Compute both sides from one plane and body snapshot. Avoid separate scene queries for each chine or blade. Count repeated reads and ensure no preallocated per-particle nodes appear.

### 27 · How should expired slots be reused?

[Nystrom on object pools](https://dokk.org/library/game_programming_patterns_2021_Nystrom) makes exhaustion and stale fields explicit design concerns. Overwrite all attributes on slot reuse. Force a wrap with reversed heel and verify old side weights disappear. Hide all stale entries at reset.

### 28 · Which clock decides the number of deposits?

[Fixed time stepping](https://gafferongames.com/post/fix_your_timestep/) separates integration and presentation. Emit only from accepted 240 Hz ticks and compare all live deposit attributes at 30 and 60 Hz presentation. A moving camera must never produce an extra deposit.

### 29 · What is a credible performance comparison?

[GPUOpen profiling guidance](https://gpuopen.com/learn/unreal-engine-performance-guide/) stresses reproducible work. Fix inputs, view, renderer, screen dimensions and seed. Run timings apart from capture readbacks. Compare repeated medians and tail intervals, exclude stopped runs, and report small differences as variation unless independently established.

## Implementation order and rejection criteria

1. Audit the existing wetness gate, source placement, release, replay and inactive cost. Freeze a baseline before editing runtime code.
2. Validate the V-section geometry and entry kinematics in isolation. Match the C++ and reference observers on synthetic and accepted states.
3. Feed only bounded visual signals into the existing trail. Separate the two sides, churn, crest and spray. Preserve the effects switch and the Low budget.
4. Reject any change that moves a course finish through a visual setting, revives expired deposits or creates a visible wake on a dry cut. Compare stills and a turn in motion, then measure identical scripted workloads. Record limits in the [audit](audit.md).
