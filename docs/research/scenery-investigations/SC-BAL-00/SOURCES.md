# Ambient balloon research sources

[Current specification](../../../plans/ambient-balloon.md) · [Test evidence](README.md) · [Independent review](REVIEW.md)

The original research informed the design and test cases. The current specification and audit disposition govern implementation wherever the earlier proposals differ.

## Initial sources

| Source | What to take into implementation |
| --- | --- |
| [FAA chapter 7](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation/Balloon_Flying_Handbook_FAA-H-8083-11B/bfh_chapter_7.pdf) and PolyU [heat](https://www.polyu.edu.hk/aae/AAEVirtualLab/modules/hot-air-balloon/burner.html), [vertical motion](https://www.polyu.edu.hk/aae/AAEVirtualLab/modules/hot-air-balloon/vertical.html) and [wind](https://www.polyu.edu.hk/aae/AAEVirtualLab/modules/hot-air-balloon/wind.html) | Separate burner timing, delayed altitude response, ambient flow and air-relative drag. Treat examples as educational references |
| [JSBSim FGGasCell.cpp](https://github.com/JSBSim-Team/jsbsim/blob/7a99f438711842fc86231ab6e3be37e184359b73/src/models/FGGasCell.cpp#L254-L362) | Keep gross displaced-air buoyancy separate from gas mass. This is a different gas-cell model using imperial units. Implement the open-mouth approximation directly in SI |
| [FlightGear BalloonSim.cpp](https://github.com/FlightGear/flightgear/blob/807e406dd3bceca816942490a999970e157dbcfa/src/FDM/SP/BalloonSim.cpp#L166-L210) | In the linked revision the air mass is a placeholder and additions of lift and friction are commented out. Do not port this function as a working reference |
| [VTK Bottle](https://examples.vtk.org/site/Cxx/Modelling/Bottle/) and [Spring](https://examples.vtk.org/site/Cxx/Modelling/Spring/) · [meshoptimizer](https://github.com/zeux/meshoptimizer#permissive-simplification) | Use rotational profiles and a short helical sweep for close burner coils. Preserve UV boundaries when simplifying fittings. No new runtime dependency is needed |
| [Flight Simulator burner effects](https://docs.flightsimulator.com/msfs2024/retail/content-configuration/models/modelbehaviors/usingbehaviours/vfx/visual-effects-templates/) | Couple an effect to heater state and a defined attachment point. Build original shader, sound and mesh assets |
| [Innerscene CC0 alternative](https://www.innerscene.com/tools/library/3d-parts/hot-air-balloon-627cc432) | The listing describes a 17.7 MB GLB with 16 gores and a 24.1 m overall height. Its proportions differ. Use only for comparison unless a separate asset review verifies the downloaded mesh, materials, scale, terms and hash. No part of that asset is included |

## Thirty decisions in the second investigation

The review used seven batches of six web searches, followed by inspection of source code, papers, design sheets and manuals. Three independent research agents worked on dynamics, art and native integration. The 42-query count excludes their additional searches, follow-up page opens and searches within pages. The 30 decisions below group overlapping evidence by the work it changes. The decisions are design proposals unless a lab result is identified.

### R01–R06 · Motion, heat and evidence

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R01 | [Lladó Gambín, UC thesis, pp. 49–53](https://escholarship.org/content/qt68j7s6j5/qt68j7s6j5.pdf#page=53) | Use transient cooling and heating rates as two independent challenges. The thermal model section reports the original and fitted responses. Retain an independent flight for validation |
| R02 | [Daidzic, vertical performance](https://journals.vilniustech.lt/index.php/Aviation/article/view/15330) · [coefficient discussion](https://journals.vilniustech.lt/index.php/Aviation/article/download/15330/10659/54951#page=8) | Ascent and descent can have different drag. The lab tries 0.90 on downward slip and 0.50 otherwise. These are trial coefficients from another configuration. Keep 0.50 as baseline |
| R03 | [Daidzic, transient horizontal motion](https://doi.org/10.3846/aviation.2022.16621) | Quadratic drag has a long tail. Check the analytic half-time and 90% approach against the integrator. Preserve residual velocity when the air changes |
| R04 | [KNMI, boundary-layer wind from balloon tracks](https://www.knmi.nl/kennis-en-datacentrum/publicatie/observing-boundary-layer-winds-from-hot-air-balloon-flights) | Compare displacement over quiet windows to integrated wind. At a layer crossing display both wind and velocity vectors in the debug overlay to reveal lag |
| R05 | [Ellenrieder, flight validation, abstract](https://journals.sagepub.com/doi/abs/10.1243/0954410991532846) | Flight data can discriminate between vertical models. Separate parameter fitting from a held-out check of height, climb speed, pulse response and settling |
| R06 | [NASA, target detection and contrast](https://ntrs.nasa.gov/citations/20250005652) | Use the role of contrast and clutter as motivation for pilot testing. Pair moving clips at identical aircraft size and ask which wing is low. Aviation detection thresholds do not define a game acceptance score |

### R07–R12 · Keeping life in the landscape

The high-altitude studies in this group provide guidance about wind geometry, reachable layers and evaluation. Their hardware, flight levels, power budgets and performance figures do not transfer to a small hot-air balloon over an RC field.

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R07 | [Seasonal and geographic viability of high-altitude balloon navigation](https://pmc.ncbi.nlm.nih.gov/articles/PMC11413015/) | Two opposing winds cannot correct arbitrary sideways drift. Introduce the vector test, track crosswind separately and run the ±0.10 m/s cases in the route section |
| R08 | [Born and Schwager, Riding the Uncertain Wind](https://www.rdborn.me/s/born-schwager-riding-uncertain-wind.pdf) | Include transit time to a layer and wind uncertainty. Compare the two trigger distances and require enough time to complete a handoff |
| R09 | [Bellemare et al., autonomous navigation, abstract](https://pubmed.ncbi.nlm.nih.gov/33268863/) | Separate time inside a region from the count of turns. Track visible time as a further independent outcome. A handful of candidate altitude profiles is enough for the first implementation |
| R10 | [Google Balloon Learning Environment](https://github.com/google/balloon-learning-environment) · [environment description](https://github.com/google/balloon-learning-environment/blob/master/docs/environment.rst) | Give the director a forecast and give the evaluator the realized wind. Replay the same weather and initial state against all policies. Test a forecast error without leaking future random events |
| R11 | [APMonitor, predictive balloon control and code](https://apmonitor.com/pdc/index.php/Main/HotAirBalloonPredictiveControl) | Try hold, climb and descend with explicit input limits. Only the burner controller acts on the motion. Keep the route layer free of position commands and heavy optimizers |
| R12 | [Random123, counter-based C++ examples](https://github.com/DEShawResearch/random123) | Index decisions by field, seed, generation, pass and purpose. Add an extra cosmetic choice in a test build and prove the lane and flight trace stay unchanged. An independent keyed draw avoids a new dependency |

### R13–R18 · Silhouette, basket and light

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R13 | [Cameron manual, basket §6.5](https://www.cameronballoons.co.uk/c/download/Hot-Air-Balloon-Flight-Manual-Amendment-18.pdf#page=74) · [crown detail](https://www.cameronballoons.co.uk/c/download/Hot-Air-Balloon-Flight-Manual-Amendment-18.pdf#page=21) | Route hoses inside padded uprights and include rawhide, step openings and underfloor suspension details. Show the crown vent seated in normal flight. Check a slow orbit from above and underneath |
| R14 | [Ultramagic flight manual, envelope components](https://ultramagic.com/openfiles/Manuals04/MV04ar30.pdf#page=76) | Keep the heat skirt and optional scoop distinct. Test whether a small, slip-driven movement is visible in the close LOD. Remove it if it intersects the burner or reads as a flag |
| R15 | [Kubíček BB22XR](https://kubicekballoons.com/en/leisure-balloon-envelope-bb22xr/) · [XR layout](https://kubicekballoons.com/runtime/cache/files/original/g/gds-bb22xr-20240422200247.pdf) | This alternative has the same 2,200 m³ volume and a markedly different 14.6 × 21.0 m profile. Treat it as a possible future shape requiring its own projected area, mesh, panel layout and clearances. Keep all six initial skins on the Z profile |
| R16 | [Albuquerque Dawn Patrol](https://www.balloonfiesta.com/experience-the-fiesta/dawn-patrol/) · [Balloon Glows](https://www.balloonfiesta.com/experience-the-fiesta/balloon-glows/) | Borrow the dawn wind cue and the contrast of a lit throat. A night glow is a ground event. Review a short airborne pulse against a dark horizon and preserve the normal burner schedule |
| R17 | [Filament, cloth shading](https://google.github.io/filament/main/filament.html) | Compare a small normalized backlight term with the existing cloth look. Use matched exposure and profile its cost on integrated graphics. Keep the shell opaque |
| R18 | [Poly Haven wicker study](https://polyhaven.com/a/wicker_basket_02) · [Cappadocian Balloons, example scene](https://github.com/matei-birleanu/Cappadocian-Balloons) | Study weave scale, rim variation, visual depth and shared basket design. Author an original flight basket and use OpenRC wind. Do not import a prop, texture or scripted circular route from the examples |

### R19–R24 · Small objects and transition quality

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R19 | [Mara and McGuire, clipped projected bounds](https://jcgt.org/published/0002/02/05/) | Use conservative projected bounds off axis and near the eye. Run a rapid zoom and fly through the near plane. Assert finite bounds and no skipped visible frame |
| R20 | [PBRT, image textures and footprint filtering](https://www.pbr-book.org/4ed/Textures_and_Materials/Image_Texture) | Precompute mip levels for wicker and seams. Inspect oblique views during yaw. When a strand becomes subpixel, preserve the average tone and remove the high-frequency normal response |
| R21 | [Castaño, coverage-aware mipmaps](https://the-witness.net/news/2010/09/computing-alpha-mipmaps/) | If a Mid rigging card is attempted, compare the alpha-tested area across mip levels. Prefer geometry up close and omit far wires if coverage compensation introduces sparkles |
| R22 | [Wyman and McGuire, hashed alpha testing](https://research.nvidia.com/publication/2017-02_hashed-alpha-testing) | Evaluate stable, scale-aware cutouts for distant transfer. Measure visible coverage at 0, 25, 50, 75 and 100% on a flat test patch, then inspect the two moving silhouettes |
| R23 | [NVIDIA, spatiotemporal blue noise](https://research.nvidia.com/publication/2021-12_scalar-spatiotemporal-blue-noise-masks) | Reserve temporal masks for an experiment on an already temporal backend. Test fast panning and a paused camera. Keep a stable non-temporal baseline and avoid a new texture requirement |
| R24 | [Godot 4.8, spatial shaders](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html) · [Forward+](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_clustered/scene_shader_forward_clustered.cpp#L254-L260) · [Mobile](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/forward_mobile/scene_shader_forward_mobile.cpp#L262-L269) · [GLES3](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/drivers/gles3/rasterizer_scene_gles3.cpp#L237-L258) | Inspect pass classification for ordinary alpha, cutouts and framebuffer reads on the actual backend. The intended opaque and transfer variants need draw evidence. A visually similar still can conceal a transparent draw or extra depth work |

### R25–R30 · Engine contracts and measurement

| ID | Research | Effect on the plan and how to check it |
| --- | --- | --- |
| R25 | [GeometryInstance3D fade modes](https://docs.godotengine.org/en/4.8/classes/class_geometryinstance3d.html) | Give C++ ownership of projected-size hysteresis and the handoff clock. Reproduce promotion and demotion with a camera zoom on each supported renderer |
| R26 | [Shading language, per-instance uniforms](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/shading_language.html#per-instance-uniforms) | Keep textures on the shared material and small scalar values in a reserved instance slot. Validate matching name, type and index across surfaces. Render two skins together with independent glow |
| R27 | [Reducing pipeline stutter](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html) | Precompile eligible variants on modern backends and exercise an in-view loading draw on Compatibility if supported. Record first-ever transfer and zoom, including cold-cache frame times |
| R28 | [Camera cull masks](https://docs.godotengine.org/en/4.8/classes/class_camera3d.html#class-camera3d-property-cull-mask) · [OpenRC lake mask](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/render/lake/lake_planar_reflection.gd#L89-L92) | Keep balloon meshes off the default layer. Reapply reflection exclusion when masks are inherited. Check GI and shadows independently. Verify zero lake draws with the option off |
| R29 | [RenderingServer](https://docs.godotengine.org/en/4.8/classes/class_renderingserver.html) · [RenderingDevice](https://docs.godotengine.org/en/4.8/classes/class_renderingdevice.html) | Enable per-viewport measurement, retain the issuing frame and normalize all counters to milliseconds. Separate rendering from C++ simulation time and profile both slots together |
| R30 | [AudioStreamPlayer3D](https://docs.godotengine.org/en/4.8/classes/class_audiostreamplayer3d.html) · [OpenRC propagation code](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/research/native-kernel/src/nk_kernel.cpp#L2737-L2745) | Check the route to the listener before adding a sound. Test a pulse near and far for duplicate delay and cancel stale events after a restore. Leave the feature silent if no reliable low-cost audio path exists |

**Reuse and licensing.** The supplied C++ and diagrams were written for this study. The listed examples provide algorithms, comparisons and visual references. No third-party mesh, shader, fabric map, photograph or learning framework is included. If production later imports an asset or code, record its revision, source, license and redistribution requirements in the asset manifest first.

### Search record

The queries below record the discovery process. The decision tables identify which evidence informed the design. Search wording includes exploratory terms that did not lead to a recommendation.

<details>
<summary>Round 1 · Thermodynamics, estimation and navigation</summary>

1. `hot air balloon performance dynamic model experimental drag heat transfer convection radiation measured flight ALEKSANDER`
2. `hot air balloon trajectory planning altitude control balloon station keeping wind layers navigation reinforcement learning nature Loon code`
3. `hot air balloon heating modeling identification real flights wind drag mass control University hotairballoon paper dynamic model`
4. `hot air balloon simulation python github open source envelope controls drag matlab numerical model control equations APMonitor`
5. `balloon navigation guidance research github balloon learning environment wind uncertainty ambient planning reproducible forecast errors`
6. `weather hot air balloon wind shear shape distortion safety wind shear FAA balloon envelope fabric pressure wind evidence handbook`

</details>

<details>
<summary>Round 2 · Construction, color and material references</summary>

7. `hot air balloon wicker basket burners technical diagram original manufacturer leather trim steps cameron balloons basket fuel cylinder padding site:cameronballoons.co.uk`
8. `hot air balloon rotation vents turning vents gores parachute crown envelope vent commercial balloon site:kubicekballoons.com`
9. `hot air balloon burners flame power whisper official site:ultramagic.com burner quiet animation`
10. `balloon fiesta official night glows events stationary on ground burners photos glo albuquerque balloon glow`
11. `thin fabric rendering real time cloth translucency filament physically based rendering cloth subsurface model fuzz Google filament material documentation`
12. `3d woven wicker basket procedural texture CC0 Poly Haven woven wicker ambientcg fabric ripstop nylon texture license`

</details>

<details>
<summary>Round 3 · Engine behavior and render backends</summary>

13. `site:docs.godotengine.org/en/stable shading language per instance uniform materials mobile compatibility support 4.6 4.7 4.8`
14. `site:docs.godotengine.org/en/stable visibility ranges fade transparency mobile compatibility shadow casting hysteresis`
15. `site:docs.godotengine.org/en/stable shading spatial shader ALPHA_HASH_SCALE ALPHA writes depth fog`
16. `site:docs.godotengine.org/en/stable physics interpolation manual interpolation jitter reset_physics_interpolation teleport Godot`
17. `site:docs.godotengine.org/en/stable pipeline compilations stutter monitors mesh preloading scene warmup rendering Godot engine`
18. `site:github.com/godotengine/godot 4.8 vertex instance shader parameter compatibility renderer gles3 geometry_instance 4.7 shader per instance`

</details>

<details>
<summary>Round 4 · Alpha, coverage, projection and texture filtering</summary>

19. `NVIDIA hashed alpha testing Eric Heitz Chris Wyman sample code GDC TAA dither screen door alpha coverage`
20. `spatiotemporal blue noise masks renderer dithering real time NVIDIA graphics GitHub license convergence TAA scene motion`
21. `project sphere bounding box perspective clipping 2D sample code projection Mara McGuire 2D polyhedral bounds meshoptimizer projected error`
22. `dynamically sized impostors tiny geometry projected simplification meshoptimizer attribute aware seams lod shadows github example C++`
23. `Physically Based Rendering mip maps aliasing EWA texture filtering implementation PBRT 4e texture filtering oblique surfaces`
24. `stochastic cutout preserving alpha coverage mip maps NVIDIA The Witness Ignacio Castaño mip generation alpha test edge foliage code`

</details>

<details>
<summary>Round 5 · Simulation references, lighting, audio and random streams</summary>

25. `X-Plane scenery hot air balloon ambient aircraft floating wind balloons scenery random balloons simulator official MSFS atmospheric effects balloon gondola techniques`
26. `site:docs.flightsimulator.com MSFS hot air balloon simulation model section envelope pressure thermodynamics FABRIC material system independent burners heat inertia wind knots`
27. `hot air balloon burner sound 3D distance delay audio perception arrival time speed of sound openal soft doppler source delay flight game FMOD propagation`
28. `balloon fiesta official website dawn patrol balloons glow before sunrise take off wind directional sport site:balloonfiesta.com`
29. `C++ game procedural random selection counter based generator Random123 Philippox Salmons deterministic pseudo random seed per object GitHub stable stream replay`
30. `simulation game camera readable air traffic flight simulator visibility screen aircraft occlusion evaluation NASA see avoid visual angle pilot conspicuity size contrast target detection research`

</details>

<details>
<summary>Round 6 · Cross-checks on dynamics, materials and visual detection</summary>

31. `Daidzic 2022 motion first seconds hot air balloons horizontal velocity half time 90.9 drag coefficient 16621 free flight wind`
32. `site:journals.vilniustech.lt Daidzic 15330 steady vertical hot air balloon drag 0.9 coefficient`
33. `site:github.com D E shaw random123 counter based c++ rand stable stream reproducibility Philox library`
34. `site:polyhaven.com wicker basket 02 asset CC0 wicker basket material`
35. `site:docs.godotengine.org/en/4.8 class GeometryInstance3D visibility range fade hysteresis Forward+ compatibility fade modes`
36. `site:ntrs.nasa.gov aircraft detection contrast visual clutter target pilot fields of view contrast perceptibility aircraft identification background visibility models`

</details>

<details>
<summary>Round 7 · Wind geometry, engine timing and open source examples</summary>

37. `station keeping balloons stratospheric convex hull wind vectors controllability station keeping achievable probability opposing layers convex polygon ground speeds balloon navigation`
38. `hot air balloon trajectory planning optimal control wind layers horizontal direction change varying wind altitude Das Mukherjee Cameron linear wind guidance energy`
39. `site:docs.godotengine.org/en/4.8 RenderingDevice get_captured_timestamp_gpu nanoseconds CPU frames Godot`
40. `site:github.com/google/balloon-learning-environment balloon_learning_environment env balloon balloongame wind_field goal distance reward 50km`
41. `site:docs.godotengine.org/en/4.8 AudioStreamPlayer3D max_distance attenuation Doppler mixer optimization HRTF sound propagation`
42. `site:github.com/godotengine/godot-proposals delay speed of sound audio game Godot listener sound delay distance propagation terrain`

</details>
