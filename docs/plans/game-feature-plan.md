# OpenRC game feature comparison

This is a comparison list of 345 rendering, camera, animation and sound techniques found in other games, checked against the OpenRC source on 2026-12-22. It answers three questions: which techniques the game already has, which ones are worth trying next, and which ones wait or stay out.

It is a proposal. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) sets project priority, the [track owner](../TRACKS.md) supplies step IDs, and the [graphics moonshot](graphics-moonshot.md) sets the visual direction. Numbers such as #163 are the original list positions; they are labels, not step IDs. "In the game" means the code exists. It does not mean that pilots, target devices or packages have accepted it.

**Start with one flight.** Can a pilot tell which way the Ugly Stik banks at 100 m, then see when the wheels touch the Club runway? A visible error in attitude, contact or control response takes priority over a richer still image.

## What to do next

Ranked by how often a pilot sees the result. Follow the linked owner for details, and finish the baseline before the first comparison.

| Rank | Candidate | Next step and stop condition |
| ---: | --- | --- |
| 0 | **Baseline** · #335, #336 · VQ-01c/d | Record the Club circuit, the cap and one Home → Fly → Home cycle with the [baseline protocol](global-performance-visual-quality.md#baseline-protocol). Keep cold launch, steady flight and the slowest landing frame separate. If the control misses its budget, isolate the largest repeatable stall first. |
| 1 | **Lost bank or marking cues** · #332, #153, #163 | Score the [blind zoom clips](../../tools/graphics/README.md#pilot-zoom-comparison) and a live reverse bank against trees, cloud and sky. Trace a lost stripe to its mip chain (#163), sparkle to fine normals (#98, #78) and smearing to temporal history (#248). |
| 2 | **Wheel contact** · #49, #55, #45 | Follow the gap between each wheel and its shadow through touchdown, for the projected and native paths separately. Sweep one bias term at a time. Owner: [shadow sequence](shadows.md#delivery-order), VQ-04b. |
| 3 | **Cloud shade on the wing** · #54, #176, #182 · M5-W-AUD-05 / FW-81 | The [opt-in Stik film](../../app/render/weather/stik_cloud_film.gd) (`OPENRC_STIK_CLOUD_FILM=1`) covers Classic Red wings and ailerons. Collect blind [bank responses](../../tools/shadows/README.md#bank-direction-at-50-100-and-200-m) and sustained live cost before widening it. The repaired [Follow wind drift](../../app/environment/sky_appearance_config.gd) still needs a live circuit against Still and explicit wind aloft, through pause, reversal and restore. |
| 4 | **Daylight choice** · #21, #11, #14 | The low-sun sky and directional fill are now the [standard light](../LIGHTING.md#natural-light). For the rest of the day, compare Photographic daylight Off → On, then On → On + bounce, in separate High launches. Only the second pair isolates the screen-space bounce. Keep the cheaper mode on a tie. |
| 5 | **Runway, verge and path as one surface** · #211, #124, #106, #108, #333 · L9b/e, L11a | Use the two low-cost [surface trials](ground-surface-realism.md#build-the-first-comparison). Reject visible seams, or stripes that read as course edges. |
| 6 | **Dynamic resolution** · #251 | Finish the [open flight comparisons](dynamic-resolution.md#remaining-work-and-acceptance) against the best readable fixed scale. |
| 7 | **Strip reflections** · #68, #69 · VQ-07e | With daylight On, compare the [opt-in strip probe](../../app/render/field_reflection.gd) (`OPENRC_FIELD_REFLECTIONS=on`) with sky alone at Club and Green Paradise. Measure the refresh hitch. Try #70 (box projection) or #66 (screen-space reflections) only after a recorded probe miss. |
| 8 | **Foliage light and edges** · #203, #204, #116, #205, #206 · L8a | Beech leaves already have a small [backlight term](../../app/scenery/imported_vegetation.gd). Check it from the front and rear before copying it to a second species. Alpha-to-coverage and a dithered detail switch do not exist; try one only for a recorded cutout or popping defect. |
| 9 | **Night lamps** · #28, #23, #223 | Compare a real lamp with exposed and blocked panels on two installations and fix leaks at the emitter or receiver. Glow exists only around [Monster Car 2 lamps](../../app/vehicles/ground/monster_car_2_lights.gd). Do not widen it unless red and green signals stay separate. |
| 10 | **Input feel** · #301, #300 | Film the transmitter and the display together, also after focus loss and reconnect. Rumble is not implemented: the [controller profile](../../app/input/controller_profile.gd) stores `rumble_enabled` and `rumble_intensity`, but nothing vibrates. If wanted, map one accepted touchdown and stop on pause, disconnect and exit. |
| 11 | **Submission and overdraw** · #337, #342, #145, #139, #149, #146, #202, #157 | Use the [1080p performance plan](graphics-performance-1080p.md). Pick the largest measured cost and change one representation. |
| 12 | **FPV lens** · #233 | Fit one measured distortion model to a grid, then check field of view, crop and overlay alignment. |
| 13 | **Shelter sound** · #309 | If entering a shelter sounds wrong, fade one short reflection zone across its edge. There is no reverb in the game today. |

**First repair candidate.** #182 is fixed in code. Before closing it, run the [appearance](../../app/tests/test_sky_appearance_config.gd), [transport](../../app/tests/test_cloud_transport.gd) and [checkpoint](../../app/tests/test_sky_checkpoint.gd) checks, compare Fair-Weather Cumulus in Follow wind with 2.5 m/s from the east and with Still, and inspect the [projected shade](../../app/tests/check_sunbreak_projection.gd) in flight. Old checkpoints keep their stationary decks under the [transport contract](sky-clouds-weather.md#cloud-transport-and-restore).

### Smaller trials, when their subject is already open

| Subject | Candidates |
| --- | --- |
| Ground and markings | Vary cover by slope and moisture at one boundary (#208). Compare world projection with repaired UVs on one stretched bank (#105). Compare one course marking as a decal or fitted mesh (#127, #129). |
| Field layout | Weather one shelter panel (#131). Separate visual dressing from obstacle records (#321), share one shelter scene (#322), check track curvature and shoulders before building meshes (#324, #325). Reuse approved pit parts (#154, #155, #327). Use mowing direction and light sequences to support the approach (#329, #331). |
| Aircraft materials | Remove or fade a fine normal that sparkles (#98), then normal-aware roughness (#78). Tune one roughness region from photos (#99). Bevel or reweight one cowling edge (#150, #151). Bake occlusion into static hub recesses (#62) and limit impossible reflections there (#63). Compare one tinted canopy (#118). Share one trim strip (#123). |
| Light and air | Attenuate sky light under one bright roof (#16). Compare one low mist layer with the existing haze (#169). Check neutral cards before any white balance (#239). Match one approved grade (#218). |
| Workshop | Balance key, fill and rim on one neutral model (#30). Compare a licensed calibrated panorama with the neutral studio gradient (#20). |
| Anti-aliasing | Screen-space AA and TAA are forced off by [reconstruction](../../app/render/reconstruction.gd). Try FXAA (#246) or TAA (#240) only if MSAA is too expensive on a named device. |
| Memory | On a measured residency spike, load one distant high mip later (#164). |
| Interface and capture | Confirm a saved setup with one small cue (#299). Announce a camera change only if pilots lose orientation (#304). Record a repeatable capture path (#236). |
| Smoke | Test one small flipbook atlas if repeated sprites are visible (#280). |
| People | After SC-HUM-09, blend a small gaze offset over the base pose with hands fixed on the transmitter (#265). |
| Ray tracing | Compare research diffuse bounce (#83), one offline path-traced reference (#88), one sampling distribution (#92) and one fixed noise pattern (#93) under [VQ-RTL](ray-traced-realism.md). |

## Already in the game

Improve these through their owners. The last column names what still needs a check in motion.

| Area | Present in code | Still worth checking |
| --- | --- | --- |
| Measurement and first use | MSAA (#245), pipeline and shader warmup under the loading cover (#339, #340) in [flight_draw_warmup.gd](../../app/render/flight_draw_warmup.gd) and [pipeline_cache_gate.gd](../../app/render/pipeline_cache_gate.gd) | 4× against 2× on struts and leaves; cold and warm caches through the first close pass |
| Sun, sky and tone | Sun, directional light and sky dome (#22, #177), Rayleigh and Mie [daylight column](../../app/render/weather/daylight_column.gd) (#165–167), sky and image-based light (#15, #19), screen-space bounce on High (#1, #2), haze (#168, #183), time of day (#42), HDR and tone mapping (#213, #214). ACES is used by day and AgX at low sun and night (#215, #217), chosen in [sky_state.gd](../../app/render/world/sky_state.gd). [Eye adaptation](../../app/render/world/exposure.gd) (#220). | One solar direction in every view, light leaks at the shelter (#39), the ACES to AgX change at dusk, adaptation after pause |
| Ground and plants | Layered and blended [ground materials](../../app/render/ground.gdshader) (#212, #107, #137), anti-tiling (#125), distance-faded detail (#121), touchdown wear (#130), seeded scattering and cover (#207, #209), grass instancing (#200), rooted wind motion (#197, #198), two-sided leaves (#117), rotor and propeller wash on Ultra (#201) | Repeated landmarks in a slow climb, sparkle when panning, full wind cycle against the windsock |
| Geometry | Scene tiers and mesh levels of detail (#138), smoothing data (#152), instancing (#144), frustum and distance culling (#156, #159), vegetation cards (#148), seeded generation (#320), set dressing and composition (#326, #328, #330, #334) | Popping at flight speed, crowns and rotors at screen edges, props that distract from the approach |
| Shadows | Shadow maps with two or four cascades and blended splits on High (#43–45), filtered edges (#47), solar PCSS on High (#48), screen-space contact shadows behind `OPENRC_CONTACT_SHADOWS=on` (#50), High SSAO (#56, #57). See [shadow_settings.gd](../../app/render/shadow_settings.gd). | First strut dropout, double contact patches, loss of contact shadows off-screen |
| Weather | Presets and storms (#180), wind (#182), cloud shade on the ground (#54), rain curtain and lens rain streaks (#181). A volumetric light-shaft trial exists behind `OPENRC_RT_SHAFTS=on` on High (#171, #173, #174). | Dry exits and paused rain; shafts need a credible occluder before promotion |
| Aircraft surfaces | PBR maps and colour (#94–97), highlights, Fresnel and gloss (#75–77), the lake microfacet model (#120), clear coat on several liveries (#110), atlases (#122) | Atlas bleed, metal masks, a duplicate sun highlight on coated liveries |
| Lake | Reflections with an update-once probe (#194), [planar option](../../app/render/lake/lake_planar_reflection.gd) behind `OPENRC_LAKE_REFLECTIONS=planar` on High (#71), depth colour (#193), refraction (#189), shore waves, foam and ripples (#190, #191, #196) | First view against settled view, refraction dragging foreground objects |
| Night | Stars and moonlight (#178, #179), navigation and landing lights (#27, #29), Workshop reflectors (#32), engine light clustering (#34) | Blink phase after pause, contribution when a lamp is switched off |
| Camera and lens | Smoothing and capped look-ahead (#294, #295), field of view and zoom law (#237), quad impact shake (#238, #293), easing (#302), settling (#305), sun flare and veil (#224), rain, grime and crack lens effects (#291) | Equal chase settling at 30, 60 and 144 FPS; longest lost sighting across the sun |
| Reconstruction | Motion vectors, jitter and history reset (#248–250), one temporal upscaler at a time (#241), FSR2 and package FSR3 (#243), DLSS in the NVIDIA package (#242), FSR sharpness (#234), a developer-only MetalFX interpolation route (#252) | Provider execution, motion trails and recovery. See [FSR](amd-fsr-completion.md) and [MetalFX](apple-metalfx.md). |
| Motion and effects | Native physics (#286, #287), linkages, hinges and suspension driven by accepted poses (#264, #267), gear flex (#272), flag and windsock motion (#275), particles and GPU smoke (#277, #278, #283), soft smoke edges from Medium up (#281), truck dirt and wet sheen (#132, #195), impacts, breakaway parts, fracture detail and debris (#284, #285, #289, #290) | One effect per accepted event, no emitters left after reset, smoke overdraw |
| Sound | Positioned sources (#306), Doppler and delay (#316), procedural engines (#312), mix and limiter (#314), field ambience (#317), canopy screening (#308) | Real output driver, source position when views change, limiter recovery |
| People | Poses and [gaze targets](../../app/scenery/population.gd) (#261) | Correct gaze target after an arrival, departure or crash |
| Ray tracing | [Hardware tracing](../../app/render/ray_tracing/settings.gd) with ray queries and acceleration structures (#79–82), vehicle shadows (#53, #85), field reflections (#72, #84), ambient occlusion (#60) and spatial denoising (#89) on admitted builds. Off by default on the official engine. | Follow the [execution plan](ray-tracing-execution.md#start-here) |

## Waiting for a reason

Do not start these until the condition is met.

| Condition | Candidates |
| --- | --- |
| A captured GPU or CPU cost that cheaper changes cannot remove | Async compute (#338), variable rate shading (#341), bindless (#344), memory and scene streaming (#343, #160, #318, #319), Hi-Z culling (#158), GPU-driven or indirect draws (#142, #143), meshlets (#141), virtual textures (#161, #162), octahedral impostors (#147) |
| Tiling, depth or edge errors that survive the ranked ground trial | Stochastic texturing (#126), height blending and measured relief (#109, #100, #101), renderer decals (#128), curvature masks (#133), stones outside the runway (#210), branch pivots (#199) |
| Site photos, a survey or a real material reference | Moss and age (#136), terrain reshaping with matching contact data (#323), brushed-metal anisotropy (#111), fabric sheen (#112), translucent foam (#114), flow maps for a surveyed inlet (#192) |
| A shadow or occlusion error left after VQ-04b | Virtual shadow maps (#46), distance-field shadows and AO (#51, #61), micro-shadowing (#64), horizon occlusion (#65), GTAO (#59) |
| A visible depth gap after one bounded mist layer | Exponential fog (#170), froxel volumes (#172), volumetric clouds with a fly-through need (#175) |
| A surface-moisture model with drying time | Wet ground and puddles (#134), snow in a winter field (#135) |
| Failed simpler reflection or canopy trials | Hi-Z or stochastic SSR (#67, #74), hybrid SSR + RT (#73), RT translucency (#86), energy compensation (#119) |
| Measured lamps or a calibrated camera | Physical light units and lamp colour (#40, #41), EV100 (#221), beam masks and IES profiles (#26, #25), area lights (#24), physical camera (#235), another tone curve (#216), grade lookup table (#219) |
| More overlapping lamps than bounded selection can show | Many-light sampling (#36), ReSTIR (#37) |
| A confirmed subject-separation or capture need | Workshop rim light (#31), depth of field and bokeh (#226, #227), object motion blur (#229), FPV vignette (#231) |
| A gap after the existing providers | SMAA (#247), XeSS (#244) |
| Prescribed motion that visibly fails against a reference | Cloth (#268), soft bodies (#288), offline fluid comparison (#282), hot-exhaust shimmer (#184), shallow-water caustics (#187) |
| Blind listening shows a gap | HRTF (#307), convolution reverb (#310), ambisonics (#311) |
| SC-HUM approval and a visible close character | Retargeting, skeletons and rigs (#276, #253, #254), arm and foot IK (#255, #257), blending (#259, #260), motion warping (#263), hair, face, eyes and skin (#269, #271, #273, #274), footsteps from a real walker (#315) |
| A static, enclosed test bay | Baked GI, lightmaps, probes and volumes (#3–6), bent normals (#17), spherical harmonics (#18), probe grids, caches, surfels and voxels (#7–10), a second bounce (#13) |
| Indirect-light noise left after spatial filtering | Temporal denoiser (#90), NRD-style denoiser (#91) |

## Out of scope

Reopen one of these only with a new, named need.

| Reason | Techniques |
| --- | --- |
| The engine or existing geometry already covers it | Render graph (#345), tessellation (#103), micro-displacement (#104), Nanite-style geometry (#140), tiled lighting (#35), Niagara-style graph (#279) |
| It would separate the picture from accepted physics | Terrain displacement (#102), Gerstner waves (#186), FFT ocean (#185), hit stop (#292), coyote time (#296), input buffering (#297), animation cancelling (#298), squash and stretch (#303), root motion (#262) |
| It would hide or restyle the aircraft in pilot view | Local exposure (#222), motion blur (#228), chromatic aberration (#230), film grain (#232), anamorphic flare (#225) |
| No visible subject needs it | Capsule shadows (#52), HBAO+ (#58), thin-film colour (#113), screen-space scattering (#115), underwater fog (#188), light portals (#33), RT caustics (#87), full-body IK (#256), motion matching (#258), ragdolls (#266), strand hair (#270), adaptive music (#313) |
| It duplicates a full lighting architecture | MegaLights-style lighting (#38), Lumen-style hybrid GI (#12) |

## Decision after each change

Select checks by the behaviour that changed and the claim you want to make. Start with the smallest reproduction and record a verdict for every trial.

- **Match inputs.** Use the [pinned engine](../../app/get-godot.sh), the normal pilot camera and the same aircraft, commands, ticks, field of view, field, weather and exposure. Use the [qualified native backend](../STACK.md#native-backend-policy) where supported and record what actually ran. Capture images separately from timing. For a visual change, verify matching committed state.
- **Judge in motion.** Use [blinded comparisons](graphics-moonshot.md#how-a-candidate-wins) at 20, 50, 100 and 200 m with day, dusk and relevant night controls. Record orientation errors, response time, longest loss and touchdown judgement before asking about appearance. Reject a repeatable new cue loss. A closer camera cannot qualify a pilot view.
- **Measure the whole workload.** Follow [VQ-01c](global-performance-visual-quality.md#baseline-protocol): at least three alternating pairs, 10 s warmup and 60 s measured per arm, process-loop p95 ≤18 ms, p99 ≤25 ms and unpaused sim/wall 0.99–1.01. The first **combined** allowance for added visuals is +0.5 ms at frame p95.
- **Keep a fallback.** Start at 1920×1080, native scale, 4× MSAA, Automatic shadows and ray tracing off on High. Check Mobile on Apple Silicon at native Retina output. Keep Compatibility as a recovery path. Preserve manual choices, and a disabled feature must allocate nothing.
- **Verify lifecycle.** Check camera cuts, pause, resume, reset, field change, Workshop return and teardown. Rendering stays downstream of accepted 240 Hz state and follows the [clock rules](../../app/render/AGENTS.md).
- **Transfer.** Repeat a winner at Green Paradise and on a second affected family. Keep it only if the benefit survives; otherwise restore the control and record why.
- **Record one verdict.** Keep the owner ID, baseline, one changed variable, result, cost, evidence link and fallback together. Keep software checks, pilot verdict, physical validation and device qualification separate.
