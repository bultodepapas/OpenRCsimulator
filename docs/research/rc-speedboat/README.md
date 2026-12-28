# RC speedboat research, 28 December 2026

[Implementation plan](../../plans/rc-speedboat.md) · [Local inventory and direct sources](inventory.tsv) · [Implementation audit](audit.md) · [29 follow-up water investigations](water.md)

The first 20 investigations concern an RC monohull and its water. The next ten address native animation with Godot. Each identifies an observation, an inference or limitation and a test. These are source reviews, visual inspections and engineering calculations. These source investigations preceded the [playable implementation](../../plans/rc-speedboat.md). See the [software checks](../../../research/rc-speedboat/README.md) for subsequent evidence. Measured RC performance remains unavailable.

**Main finding.** The provisional oval crosses a depth-dependent wave regime at the proposed course speed. Test the same boat at the same speed in two depths before spending time on detailed foam. Keep the two existing lake waves synchronized, generate wake geometry and spray in C++, and make the detailed surface response optional.

## Local collection

Open `references/rc-speedboat/index.html` from the repository root on the collecting machine. The offline gallery contains 27 manufacturer images, two silent RC clips, one animated fluid example, 12 PDFs and 15 engineering references including one foam image. It occupies about 39 MiB. The [inventory](inventory.tsv) lists the 57 source files and derivatives with origin, treatment, byte count and SHA-256. External discussions and publisher abstracts are linked below.

The archive is for reference. Keep it outside the game, release and Git. Retain original attribution. Manufacturer photographs and the manual remain Horizon Hobby material. The Celina archive item carries a public-domain marker. No reuse grant was established for the onboard film. Treat papers, demonstrations and code as third-party work under their individual terms. Review the exact revision, dependencies, license and notices before any reuse. No external code was executed or incorporated into OpenRC.

To reconstruct the collection, create the inventory subdirectories under `references/rc-speedboat/`. Download original rows directly from the source column. Use the matching SHA-256 to detect changed upstream branches. For the Celina excerpt request bytes 0–5999999 inclusive of the listed MP4, remux up to 62 seconds with FFmpeg 6.1.1 stream copy, then remux only video stream 0. For Ride keep only video stream 0 from the entire download. Both original audio paths raised AAC decode errors. Verify the silent copies by full video decode. Container metadata may vary between FFmpeg builds. The HTML page is a local viewing aid. The inventory remains usable independently.

### Repository notices

Eight upstream notices are stored in the local notices folder alongside the 57 references. The inventory includes both groups. The retrieved notices identify MIT for godot-cpp, SPlisHSPlasH, Godot OceanFFT and EffekseerForGodot4, Unlicense for godot-cpp-template, CC BY 3.0 for the Godot documentation, zlib for GridFluidSim3D and GPLv3 for FFTOcean. No license was identified for the shallow-water example. Keep that and FFTOcean as reading material. Repository notices do not resolve rights for every embedded asset.

## Twenty boat and water investigations

### B01 · Hull lines from multiple views

[Horizon Hobby gallery](https://www.horizonhobby.com/product/recoil-2-18-self-righting-brushless-deep-v-rtr/PRB08053.html) images A05–A10 give opposite sides, bow, transom, deck and bottom. A25–A28 make the lighter underside easier to read. Match the outline across all six views in Blender. Fit camera focal length and perspective before tracing. Treat obscured sections as estimates. Compare silhouette residuals after holding out the three-quarter A04 view.

### B02 · Transom assembly and asymmetric loads

A08, A21 and A26 in the [same gallery](https://www.horizonhobby.com/product/recoil-2-18-self-righting-brushless-deep-v-rtr/PRB08053.html) separate the shaft, offset steering hardware, fittings and hose. Never mirror the finished assembly with the hull. Our first inline rudder is a design choice. Compare inline and measured lateral offsets at equal shaft power. Check clearance, zero-command yaw and left/right turn radius separately.

### B03 · Waterline and spray visibility

[Running photographs](https://www.horizonhobby.com/product/recoil-2-18-self-righting-brushless-deep-v-rtr/PRB08053.html) A01, A11, A19, A30 and A31 show very different amounts of visible spray. A31 has a broad fan while the hull remains visible near its leading edge. Use side, rear and oblique captures to measure spray height and length in projected hull lengths. Reject a permanent symmetrical white plume. Shutter time and unknown speed preclude fitting absolute velocities.

### B04 · Shore spectator motion

The [Celina RC race](https://archive.org/details/CelinaRcBoatRaces6307) excerpt is 320 × 240, about 61 s. Around 00:37–00:45 a plume trails a small fast silhouette. Around 00:50–01:00 curved tracks remain as the craft changes direction. Test a locked shore view before adding camera assistance. Mark hull position, wake origin and the last visible trail on each pass. Panning prevents direct speed estimation.

### B05 · Deck camera and comfort

The [onboard RC camera](https://archive.org/details/CVS_Camcorder__RC_Boat) clip is 360 × 240, about 81 s. From 00:20 onward, a fixed foreground feature provides a reference while the pool edge sweeps and rolls. Keep a piece of deck visible. Compare full roll with a damped horizon and measure image motion at the same input. Pool reflections and unknown camera alignment limit comparisons with lake waves.

### B06 · Radio, energy and righting

The [Recoil manual](https://www.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/Manuals/PRB08053_Recoil_2_Brushless_RTR_Manual_EN.pdf) describes a throttle limiter, steering rate and commanded self-righting. The [manufacturer video listing](https://www.youtube.com/watch?v=OnQXAZcXd-M) is a supplemental reference. Distinguish a limited transmitter command, available battery torque and a recovery action. First test capsize and retrieval with no assisted torque. A later powered recovery must consume charge and may fail.

### B07 · Porpoising hypothesis

[RC operators discuss recurring bounce](https://www.reddit.com/r/rcboats/comments/1rr25lf) and changes to tabs and thrust angle. These reports suggest variables to isolate. Sweep CG in ±5 mm steps around the baseline, then change thrust angle alone. Measure pitch peaks after the same small disturbance at fixed tow speed. Compare growth at refined time steps before attributing it to the hull.

### B08 · Spinout diagnosis

A [modified RC boat report](https://www.reddit.com/r/rcboats/comments/17db4zb) describes loss of directional control under power. Record yaw rate, sideslip, disk immersion, RPM, shaft torque and rudder flow through a throttle step. Repeat with mirrored steering and opposite prop rotation in a diagnostic model. Separate prop torque, flow loss and lateral chine forces before assigning a cause.

### B09 · Deep-V tow benchmark

[Fu and colleagues](https://arxiv.org/abs/1410.1818) measured resistance, attitude, pressure and wave cuts across length Froude numbers 0.31–2.5. Figures 4–5 separate trim and heave with tab settings. Our 0.46 m length gives approximately 1.41, 2.82 and 3.77 at 3, 6 and 8 m/s. Only the first lies inside that range. Compare trends on matched geometry and keep extrapolation flagged. Preserve the sign of upward heave when importing plots.

### B10 · Resistance and tow attachment

The [ITTC high-speed procedure](https://www.ittc.info/media/11846/75-02-05-01.pdf) treats appendages, model preparation and attitude as experimental conditions. Tow first without drive appendages, then with the passive shaft and rudder. Log the tow point relative to CG. A 2 N pull with a 10 mm perpendicular offset supplies 0.02 N·m of pitch moment. A resistance-only fit could hide the wrong running angle.

### B11 · Variable wetted area and center of pressure

[Savitsky](https://onepetro.org/MTSN/article-abstract/1/04/71/172383/Hydrodynamic-Design-of-Planing-Hulls) connects loading, trim and pressure position for prismatic planing surfaces. The [Naples series](https://www.sciencedirect.com/science/article/pii/S0029801817302251) explores warped forms. Fit a straight aft run first. Hold out a warped bow case and compare wetted chine and keel lengths independently. A single speed-to-lift table cannot distinguish equal speed at different incidence.

### B12 · Maneuver identification

[ITTC free-running tests](https://www.ittc.info/media/11864/75-02-06-01.pdf) motivate recording command timing and trajectory together. Use paired constant-command circles, a heading-triggered zigzag and a pull-out to neutral. Log advance, transfer, tactical diameter, yaw overshoot and residual yaw. Normalize distances by hull length while retaining metres for course layout. Exclude camera smoothing from the measurement path.

### B13 · Wave encounters

[ITTC seakeeping experiments](https://www.ittc.info/media/11888/75-02-07-021.pdf) support controlled headings and synchronized wave and motion records. For each [Club component](../../../app/data/fields/lake.json), compute signed encounter frequency as `1/T − U cos(heading difference)/λ`. At 6 m/s directly into the 7 m, 2 s component the encounter rate is 1.36 Hz. Following it gives −0.36 Hz, reversing phase progression. Test each alone, then both. Compare phase lag as well as amplitude.

### B14 · Depth along the planned oval

[Finite-depth wake research](https://arxiv.org/abs/1505.04336) distinguishes the angle of peak amplitude from the outer wedge. Repeating the [route sampling](../../plans/rc-speedboat.md#lake-and-route-feasibility) with both endpoints included gives 924 samples including joins. Apply the [lake depth interpolation](../../../app/physics/lake_surface.gd) to shoreline inset using the cubic smoothstep between profile knots. Sampled mean depth spans 2.489–5.000 m. The launch point has about 1.122 m.

| Speed | Depth Froude range on the sampled centerline | Experiment |
| --- | --- | --- |
| 3 m/s | 0.43–0.61 | Establish slow wake width at both ends. |
| 6 m/s | 0.86–1.21 | Cross unity near 3.67 m depth. Compare continuous width, crest motion and resistance around the crossing. |
| 8 m/s | 1.14–1.62 | Check supercritical geometry and available runout before timed use. |

These use `U/√(9.81 d)` at mean depth. Theoretical steady uniform-depth wakes do not directly predict a turning hull over a sloping bed. Do not trigger a force or visual discontinuity at unity.

### B15 · Capillary ripples

[Moisy and Rabaud](https://arxiv.org/abs/1406.0422) investigated small surface-piercing cylinders. [MIT dispersion notes](https://web.mit.edu/fluids-modules/waves/www/material/chap-3.pdf) give a way to separate gravity and capillary contributions. Equal terms occur at wavelength `2π√(σ/ρg)`, about 17 mm for the assumed water. Test short ripples around individual splashes and fade them below pixel resolution. Keep the cylinder result separate from whole-hull wake angles.

### B16 · Slam and release

[Wen and colleagues](https://arxiv.org/abs/2201.00959) distinguish impact growth and declining force after transition in wedge entry. Compare equal starting velocities with prescribed constant and decelerating drops. Record wet width, peak time, total impulse and pitch kick. Emit the strongest sheet near rapid wetting. Continuous immersion after a landing must not repeatedly fire the event. The wedge assumptions omit several real hull effects.

### B17 · Immersion and ventilation

[Partial propeller immersion experiments](https://www.sciencedirect.com/science/article/pii/S2092678223000055) report load-dependent ventilation. Vary hub depth divided by radius at several advance ratios. Compare rising and falling immersion, torque and thrust recovery separately. Require the animation to follow observed unloading even when RPM rises. A disk fraction alone cannot establish ventilation onset.

### B18 · Propeller dynamometer

[ITTC open-water testing](https://www.ittc.info/media/11808/75-02-03-021.pdf) and [MIT propeller notes](https://web.mit.edu/13.012/www/handouts/propellers_reading.pdf) motivate independent thrust and torque curves. For positive motoring check open-water efficiency `J KT/(2π KQ)` where defined. At static pull useful advance power vanishes even with strong thrust. Save blade count, diameter, pitch, RPM units, shaft tare and water temperature with each run.

### B19 · Heel and stability

[Forced roll testing](https://onepetro.org/snamecpbs/proceedings-abstract/CPBS12/CPBS12/D021S002R001/540357) separates static heel from rotational response. At zero and forward speed measure the moment at held heel angles, then release. Fit restoring slope from held cases and damping from decay. Repeat with a lateral mass offset. A stable upright equilibrium does not guarantee recovery from inversion.

### B20 · Current, inertia and energy

[Fossen's formulation](https://www.fossen.biz/html/marineCraftModel.html) separates body motion and water-relative motion. Compare a tow through still water with a stationary tethered hull in equivalent uniform flow, matching air-relative conditions. Check equal hydrodynamic loads and account separately for tether and current work. Then let an unpowered hull drift with the flow. Relative drag must decay. Require evidence for transient added inertia before enabling it.

## Ten C++ animation investigations

These are candidate designs for a native presentation module. Godot owns the scene, materials, cameras, device and final draw. Native examples inform algorithms. Godot and community examples identify integration constraints. None of the third-party packages is a required dependency.

### C01 · Register a native animation service

The [godot-cpp bindings](https://github.com/godotengine/godot-cpp) and [registration example](https://github.com/godotengine/godot-cpp-template/blob/main/src/register_types.cpp) demonstrate registering at scene initialization. Prototype a C++ object per activity with explicit prepare, consume, present, reset and release operations. Keep simulation ABI and visual capability independent. Load twice, change vehicles and deliberately remove the visual binding. Verify that the fallback still drives and leaves no resource handles.

### C02 · Interpolate a moving hull and prop shaft

[Godot interpolation guidance](https://docs.godotengine.org/en/stable/tutorials/physics/interpolation/advanced_physics_interpolation.html) motivates an explicit presentation time. Interpolate two accepted poses in C++ with shortest-arc unit quaternion interpolation. Track accumulated shaft revolutions separately. At 18,000 rpm and 60 FPS exactly five turns elapse per frame, so modulo-angle interpolation alone can freeze the prop. Test 30, 60 and 120 FPS with shutter-integrated blur, no double interpolation and no phase bridge across reset.

### C03 · Generate curved wake ribbons

A [Godot sailing developer](https://www.reddit.com/r/godot/comments/1lnv7lc) describes two wake arms and a separate particle layer. Compare that technique with C++ resampling into fixed-index [ArrayMesh](https://docs.godotengine.org/en/stable/classes/class_arraymesh.html) strips. Update only active vertex regions. Derive a local tangent from adjacent samples, limit sharp joins and split on teleport. Test a figure eight and a sudden stop. Old points should stay in world space while the boat turns.

### C04 · Batch spray without a node per drop

[Godot MultiMesh guidance](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) describes linear buffers supplied from C++. Its documentation flags possible age, so verify layouts with the pinned engine. Fill preallocated transforms and custom attributes in one batch per spatial group. Compare one emitter with near/far partitioning at equal counts. Measure upload bytes, culling, overdraw and CPU submission. A single large bounding box may keep every drop visible.

### C05 · Separate the source of foam from its current state

[SPlisHSPlasH's C++ generator](https://github.com/InteractiveComputerGraphics/SPlisHSPlasH/blob/master/Tools/FoamGenerator/main.cpp) distinguishes trapped air, wave crests and vorticity from particle types. Inspect the [animation and parameter notes](https://github.com/InteractiveComputerGraphics/SPlisHSPlasH/blob/master/doc/FoamGenerator.md) saved as `video/foam.gif` and `engineering/foam.md`. Use wetting rate, local load and shaft power as inexpensive emission proxies. They cannot resolve vorticity. Toggle sources separately for a dry prop, a powered turn and an unpowered landing.

### C06 · Advance drops, bubbles and surface foam separately

[GridFluidSim3D C++](https://github.com/rlguy/GridFluidSim3D/blob/master/src/diffuseparticlesimulation.cpp) advances three particle populations separately. Its [Blender workflow](https://github.com/rlguy/GridFluidSim3D) offers a route to offline reference sequences. In real time integrate ballistic spray, intersect the moving surface, convert a bounded fraction to advected foam, and let submerged bubbles rise and expire. Compare time to splashdown and foam residence against slow footage. Enforce one conversion per crossing and a fixed total pool size.

### C07 · Local disturbance grid

A [C++ shallow-water example](https://github.com/iakremnev/shallow-water) uses staggered heights and velocities. Prototype a visual-only 128² patch at 4 cm spacing, yielding a 5.12 m window. Use a stable integration scheme, explicit boundary damping, integer-cell recentering and a flat-water conservation test. For a linear 2D wave stencil with equal spacing and effective depth 0.5 m, `Δt ≤ Δx/√(2gd)` gives about 12.8 ms. A single 60 Hz step exceeds that bound. Confirm stability for the actual scheme. Discard the patch if it creates seams or costs more than ribbons justify.

### C08 · Spectrum and distant water

Compare [C++ FFTOcean](https://github.com/deiss/fftocean), [Godot OceanFFT](https://github.com/tessarakkt/godot4-oceanfft) and the [ocean animation survey](https://arxiv.org/abs/1109.6494). An ocean spectrum can produce convincing distant waves yet tile across a small pond and drift from the two physical waves. Trial only slope detail with zero added hull displacement. Compare against simpler filtered normals under identical sunlight. Preserve calm water as a baseline.

### C09 · GPU optional path with a native baseline

[Godot compute documentation](https://docs.godotengine.org/en/stable/tutorials/shaders/compute_shaders.html) limits compute to RenderingDevice renderers. Keep C++ emission and geometry available on Compatibility. Benchmark optional compute advection on Forward+ and Mobile after checking the device. Compare startup compilation, dispatch, synchronization and full frame cost. Avoid GPU readback for surface queries. A device failure must leave ordinary lake rendering intact.

### C10 · One-shot splashes and replay

[Effekseer for Godot 4](https://github.com/effekseer/EffekseerForGodot4) illustrates an authored effect runtime. Compare it with an internal native event pool before adding any package. Key each burst by session epoch, accepted tick, feature and ordinal. Generate directions from a repeatable seed and evaluate age from presentation time. Replay a landing twice, seek backward, pause at the crest and disable the effect. Count one burst per accepted event per playback, zero emissions under rejection and zero resources while disabled.

## Evidence limits

The two videos cover different craft and camera positions. Neither supplies synchronized commands, GPS, shaft torque or lens calibration. Video time marks are approximate. Manufacturer photographs are useful for proportions and surface appearance. Reddit supplies hypotheses. Abstract-only studies identify mechanisms. The stored PDFs provide more detailed methods. Transfer no coefficients without checking dimensions, operating range and measurement quality. All C++ budgets and tests remain proposed.

## Implementation checks on 28 December 2026

Pinned Godot 4.8 beta 2, Linux x86_64, headless, local development hull. With the [scripted oval](../../../research/rc-speedboat/oval.gd), both runs completed all three laps without an invalidation.

| Club water | Finish tick | Elapsed simulation seconds from first crossing | Final charge fraction |
| --- | ---: | ---: | ---: |
| Calm | 12,796 | 51.424 | 0.97483 |
| Both components | 12,932 | 52.021 | 0.97436 |

The [dynamics test](../../../app/tests/test_boat_dynamics.gd) observed zero peak difference in body and continuous state across the native and reference 480-tick wave turn. The [activity test](../../../app/tests/test_boat_activity.gd) passed with and without the local native hull. It covers replay with different presentation sampling, neutral arming, retrieval, course timing, checkpoint rejection and rig observations. A headless Home smoke check selected the boat, loaded the Club world, switched to waves, entered a trial and returned to Home. Home, roster, aircraft selection, language catalogs, lake surface and four golden flights passed their checked scripts. The aircraft tests reported a pre-existing native package identity mismatch and used their reference route.

No rendered GPU capture, physical radio, tank test, packaging qualification or real-time performance measurement is included. The simulated elapsed times above are unsuitable as frame-time evidence.
