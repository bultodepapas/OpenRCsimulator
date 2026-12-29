# World presentation and accepted observations

Scope: consequential choices and trade-offs for world presentation and accepted observations. [Decision index](../DECISIONS.md) · [Current roadmap](../../ROADMAP.md). Dated evidence retains its original scope; the linked guides own current operation.

## Keep RC toy tracking under pilot control

**2026-12-27.** In the [flight trials](../research/toy-fireworks-2026-12-27.md) the impact often left the pilot's view. This is expected at an RC field. Keep the normal camera on the aircraft and make [tracking](../FIRST-LAUNCH.md#toy-fireworks) an explicit, temporary camera command. Keep aircraft input live. The display reads the drawn rack, accepted time and launch wind. It can observe nearby aircraft for a local pop. It never changes the aircraft, sends a hit or awards points.

## Replay fixed-wing traffic offline

**MP-PUB-01b (2026-12-27).** Start with the public flight design and a detached visual in a source-only trial. Keep the shell, solver and normal startup independent of the trial. Use the stock model and accepted control deflections. Never advance a second flight to predict another pilot's motion.

In the [dropped-sample comparison](../research/multiplayer-2026-12-27.md#motion), shortest-arc interpolation alone flattened a roll reversal on the Extra. For a 75–100 ms gap, try a time-aware spherical cubic only when both adjacent intervals are 25–75 ms, all three arcs are below 90° and the samples share an active epoch. Limit the correction to 5° from the shortest arc. Hold through wider gaps and ambiguous half turns. This experiment preserves the 20 Hz rate and 250 ms delay. Revisit it with the full maneuver and clock-error tests before enabling it outside the local trial.

**MP-PUB-02c (2026-12-27).** In the [two-hop trial](../research/multiplayer-2026-12-27.md#impaired-flight), jitter regularly separated successive arrivals by more than 100 ms of capture time. Permit linear position and shortest-arc rotation through 190 ms only when the simulated gap is at most 48 ticks and the observed arc for a gap over 100 ms is below 90°. For a [four-interval gap](../research/multiplayer-2026-12-27.md#simultaneous-resume) above 190 ms through 200 ms, also require at most 4 m of travel between endpoints and at most 2° of rotation. The 48-tick guard applies everywhere. At the provisional Club limit of 12 rad/s, 48 ticks cover 2.4 radians. This guard cannot establish a real aircraft’s maximum rate. Keep the real maneuver qualification open.

**MP-PUB-02c (2026-12-27).** On a reliable hold or crash, immediately reject further motion in that epoch. Use the accepted final pose as the endpoint of the buffered approach. Freeze there when delayed playback reaches the stop time. Displaying it on receipt can skip the last part of a [high-speed approach](../research/multiplayer-2026-12-27.md#dive-and-impact). A restart or resume always discards the old history.

**MP-PUB-02c (2026-12-27).** Size the live buffer once per active epoch. A baseline that has already spent more than half a 20 Hz sample interval in transit or local processing uses the longer of the two [tested delays](../research/multiplayer-2026-12-27.md#impaired-flight). This avoids moving the playhead when conditions fluctuate. One sample can misclassify a path. An old held snapshot has no bearing on the decision.

The local model keeps each accepted state until the next tick. Linear interpolation between captured endpoints otherwise leads this stepwise motion during a steady roll. Center live playback by half a 240 Hz tick, then taper the shift to zero at a known stop. Keep recorded passes on their existing time base. The [matched comparison](../research/multiplayer-2026-12-27.md#live-playback-and-matched-rolls) includes the extra age and retains the original right-bracket deadline. It cannot recover movement withheld during a delayed resume.

## Scene detail and birds

**SC-FLYBY S2 / S4.** Use one detailed Blackbird on all scenery tiers. The [Primis comparison](../research/scenery-investigations/SC-FLYBY-00/primis-mesh.md) found no repeatable first-frame penalty and 0.374 MiB of additional graphics buffers. Revisit the mesh if a supported device shows repeatable stalls or memory pressure from it. The [Club encounter](../plans/ambient-flyby.md#s2--schedule-a-genuinely-rare-encounter) uses one independent lottery per eligible launch to keep it rare and avoid loading the model on losing flights.

**VQ-06b-R1 / SC-BIRD D2 / SC-09-R2.** Interactive scene detail uses Automatic, with explicit saved selection taking precedence, superseding the former unconditional High preference. The [current GPU policy](../plans/automatic-graphics.md) supersedes the original name-only heuristic. Technical routes without preferences retain High, and CLI/environment overrides take priority. Presentation settings do not qualify hardware or change field-tree collision geometry. Birds have a separate saved live control. Explicit scenery files retain the original material-merging policy for parked engines. [Scene-detail record](../research/visual-quality-implementation/VQ-06b-scene-detail/README.md#vq-06b-r1-automatic-level) · [Bird setting](../plans/birds-sky-life.md) · [Parked-engine decision](../research/scenery-implementation/SC-09-R1/README.md#revision-sc-09-r2-parked-engine-detail-follows-scene-detail)

**L11a-R3, runway meadow.** A saved On/Off setting, default On, lets players remove meadow drawing without raising already-exceeded view-class totals. Density follows scene quality. Off hides an existing layer live and clears its layout cache; it does not free that layer's mesh resources. On reveals an already-built layer live, but a field built while Off needs the next field build to create it. Revisit the allocation when the owner supplies class headroom or a matching reduction. [Setting application](../../app/app_root.gd) · [Build/cache ownership](../../app/scenery/runway_meadow.gd) · [Meadow research and measurements](../research/grass-meadow-techniques-2026-11-03.md) · [Current grass task](../plans/grass-quality.md)

**SC-09-R4.** The stock Club loads separate Low and Medium exterior meshes so constrained GPUs can omit expensive geometry and materials. High can reuse the existing textured aircraft snapshots for factory paint. The same saved detail preference governs the pit crew, tables and equipment. Changing detail preserves the visit’s obstacle inventory. [Club pit assets and controls](../plans/parked-club-aircraft.md)

## Share landscape identity and reuse static scenery

**L-PX-01/02 (2026-11-20).** A Phoenix photo preview has a local identity based on its descriptor, six ordered source faces and conversion version. Installation publishes the resulting directory after its face files and manifest are complete. The browser reads previews independently from the flight catalog. A landscape enters the latter when its pilot and spawn poses, ground and obstacle semantics have evidence in OpenRC's field coordinates. [Import guide](../LANDSCAPES.md#import-phoenix-scenery) · [Compatibility plan](../plans/phoenix-scenery-import.md)

**L21…24 / SC-02a / SC-09.** Explicit catalog registration selects matching visual and collision adapters between sessions; it does not add landscape branches to the kernel. Normal interactive scenery is enabled, while reference captures select their intended state explicitly. Parked aircraft reuse material-preserving static bakes rather than spawning flight sessions. Drawn-cost budgets count actual instances, LODs, submissions and textures instead of one source-triangle total. [Landscape contract](../LANDSCAPES.md), [scenery guide](../SCENERY-PLAN.md), [LU-34](../research/landscape-upgrade/LU-34/README.md).

**SC-24-R1 (2026-11-09).** A selected landscape uses the same physical obstacle inventory across scene-detail presets and GPU recommendations. Automatic and scene-tier changes preserve collidable silhouettes; Low may substitute simpler batched people and tractors. The later [explicit Tree detail Off decision](graphics-policy.md#start-graphics-from-the-active-gpu-and-keep-manual-choices) permits hiding tree silhouettes while retaining their contacts. RC circuit Automatic now selects the physical circuit on every machine for supported Club flights. Explicit Off preserves the original layout. [Circuit, contact and backend implications](ground-contact.md#the-rc-circuit-is-terrain-under-aircraft-never-decoration). [Current scenery contract](../SCENERY-PLAN.md).

**SC-09-R7 (2026-12-13).** Keep a single tier-specific print with the reduced airframe wherever vertex sampling loses lettering or insignia. Retain separate procedural metal and clear glazing on the factory Mustang in Medium and High. The [parked aircraft audit](../research/scenery-implementation/SC-09-R7/README.md) shows where a single merged finish lost panel detail. Revisit the print sizes if hardware measurements show pressure on texture memory.

**SC-09-R6 (2026-12-13).** Preserve the printed Stik and the HX-700 silhouette at every level. Batch the Stik’s opaque fittings by encoding finish values per vertex. This reduces the factory glow Stik from 47 surfaces to 12 in Medium and 15 in High. Bake Low crew colours into the existing cells. Keep contact generation independent of all three render tiers. [Build procedure](../../tools/scenery/parked/README.md) · [Checks and captures](../research/scenery-implementation/SC-09-R4/README.md)

**SC-09-R5 (2026-12-13).** Reduce the displayed Stik by posed component before batching the Medium and High meshes. A triangle budget alone allowed the optimizer to discard its thin tail surfaces. Keep a lower-detail candidate only while the tailplane and fin retain projected area. The parked HX-700 uses the stock exterior with both rotors aligned to the installed contacts. The field loads each display tier independently. [Cook and hardware evidence](../research/scenery-implementation/SC-09-R4/README.md)

## One read-only camera rig, with a ground-pilot reference

**X-PERC-9 (2026-12-29).** In the [experimental OpenXR flight](../plans/virtual-reality.md), the runway defines the initial bearing and the headset owns subsequent motion and both projections. The desktop rig would aim at the aircraft and zoom while the pilot turns. Keep the pilot station fixed, retain the same 240 Hz flight and route focus or tracking failures through the existing session holds. Evaluate recognition aids and additional views only after a pilot tests scale and aircraft visibility in a headset.

Keep rendering and session teardown with Godot. Load the [optional desktop bridge](../../tools/vr/session_exit.cpp) only when attaching the VR pilot. It checks [VIEW location flags](../research/virtual-reality/2026-12-29-tracking.md) because the engine can report high confidence for rotation alone. It releases its own VIEW space before [requesting STOPPING](../research/virtual-reality/2026-12-29-recovery.md#session-exit). Revisit both calls when upgrading Godot. The bridge stays independent of the physics kernel.

**CAM.** Cameras share the presented aircraft pose and query the existing collision world for clearance; they do not alter simulation or require a duplicate obstacle scene. Ground-pilot view remains the reference. Default auto-zoom and FAR use one size target relative to 1080p, so higher-resolution displays preserve screen-relative readability. Optional aids and magnification retain their own pilot/performance gates. [Camera principles](../plans/camera-views.md#3-principles), [clearance](../research/camera-views/CAM-09/README.md), [reference-height correction](../research/camera-views/CAM-23-27/README.md).

**CAM-06 / CAM-22.** Offer [Constant size ×1.5](../plans/camera-views.md#51-pilot-v1) as a saved pilot option. Increase the span target before applying the existing lens limits so close passes keep the selected wide view. A narrower lens also removes ground references. Keep FAR at the original 30 px per 1080 px readability threshold across zoom laws. Revisit the default only after blinded orientation checks and a live circuit.

## Solar glare and Day calibration

**SUN-01–05 / SUN-D2.** Pilot views retain the live solar veil. The lingering afterimage is now opt-in because overlapping marks obscured the aircraft and grew during auto zoom. Store exposures in a fixed display projection and limit their combined opacity. Lens views retain their own optics. This revises the afterimage portion of the [original decision](https://github.com/bultodepapas/OpenRCsimulator/blob/4c6ef91d5280b07709b84ab714d98a681f6a5574/docs/DECISIONS.md#L7). The [sun plan](../plans/sun.md) owns the control, display limits and SUN-08 flight and cost checks. [Research and alternatives](../research/sun/SUN-00/README.md).

## Effects consume accepted observations and per-instance state

**FW / TOD / SM / FW-RGB.** Sky appearance and time, installed lights, smoke and show effects use explicit presentation state and accepted physical observations. They do not advance physics RNG, inject weather forces or silently alter other instances during preview. Authored anchors/outlets separate installation from emitter profiles, and saved appearance upgrades are explicit. This preserves reference flight and prevents preview work from mutating live global state. [Field-world guide](../FIELD-WORLD-PLAN.md), [smoke contract](../SMOKE.md), [lighting implementation](../research/night-flight-lighting/implementation.md).

**FW-RGB rendering choice.** Extend the existing NightKit with shader emitters, a few scene-budgeted spill lights and bounded world-space show buffers. Emission alone does not illuminate surroundings, while one real light per diode exhausts overlap budgets. Internal foam/film illumination needs an author-approved structural mask; an opaque painted texture does not establish internal structure. Revisit more expensive treatment after matched artwork and target-hardware evidence. [Current lighting contract](../AIRCRAFT-LIGHTING.md) · [Qualification and deferred work](../plans/night-flight-lighting.md)

## Skin texture budgets

**VQ-02-SK4.** Select player PNGs by [mip area](../plans/vehicle-skin-quality.md#player-controls-and-quality-contract) at build time. This preserves narrow labels at Medium and bounds the top level of large square atlases. Retain the original archive for validation and High. Revisit the limits with matched in-motion lettering and memory measurements.

Keep roughness and metal masks separate by default. The [BC1 and BC7 comparison](../../tools/skins/README.md#packed-roughness-and-metal-trial-vq-02-sk4) halved mask bytes on Linux Compatibility with Godot 4.8 beta 2 and llvmpipe. Peak 8-bit error rose from 15 to 34 on HX-700 roughness and from 13 to 79 on Silver Ace metal. Require a better edge result and measured GPU benefit before adoption.

## Stock glass and rotor colors

**VQ-02-SK3b.** Choose the [transparency mode](../../tools/skins/README.md#stock-glazing-and-opacity)
per surface. Tint and opacity are independent of the mode. The pinned importer
uses an alpha depth prepass for Avanti's blended canopy. Keeping that mode
preserves its projected shadow. The truck's smoked windows stay opaque.
Use Godot's standard material and direct lighting for these finishes until
[matched views](../plans/vehicle-skin-quality.md#sunlight-reflections-and-transparency)
demonstrate a need for a custom shader.

Solid HX-700 rotor discs carry paint in the material and coverage in vertex
alpha, matching fixed-wing propellers. Two-tone discs keep their existing
vertex colors and white material so their signal tips retain the same appearance.

## Physical LEDs use native meshes and surface queries

**FW-RGB-17 (2026-11-30).** Replace fixed-wing lamp billboards and shader-only tape with physical domes/backing while retaining a distant halo and one animated material binding per semantic zone. Godot's C++ renderer owns mesh/material/light resources; native `TriangleMesh` BVH queries refine visible skin contact in millimeter units. Scene mutation stays on main, and Home fitting consumes detached value geometry. The project's native kernel has no lighting backend; expanding its minimal bindings would add platform qualification work without a demonstrated benefit. Revisit a custom C++ pure-data fitter only after profiling identifies a material bottleneck and a reference/parity test can bound the change.

The scene-budgeted spill lights follow actual strips. High can use native positional shadows on Forward+ and Mobile. Compatibility retains its shadowless pass because adding the separate shadow pass increased the exposed receiver signal by 66% on the tested GPU. See the [matched receiver measurements](../research/night-flight-lighting/physical-led-qualification-2026-12-03.md). A light per diode would multiply overlap and submission costs. Airframe transmission remains authored by material: a covering mask can identify film bays, whereas a painted opaque mesh does not establish ribs, thickness or foam optics. The first physical pass retains existing OFF/NAV installation visibility. [Current behavior](../AIRCRAFT-LIGHTING.md#physical-bulbs-tape-and-attachment-fw-rgb-17) · [Plan and acceptance](../plans/night-flight-lighting.md#physical-aircraft-leds-and-automatic-installation-fw-rgb-17) · [Godot TriangleMesh](https://docs.godotengine.org/en/stable/classes/class_trianglemesh.html) · [Pinned BVH implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/math/triangle_mesh.cpp)

## Flight overlays read accepted state

**HUD-00 D1–D6 (2026-10-13).** HUD supersedes MENU UI-27 as the owner of pilot-overlay presentation. The owner selected Pilot as the default preset, Auto units from UI language (English imperial, otherwise metric) and Mode 2 for the transmitter depiction. The record gives no separate rationale for the two default selections; stick artwork does not determine actual radio mapping. Stall cues use a margin inside the aircraft's solved onset angles, and missing envelope data suppresses the cue rather than inventing a fixed stall speed. AGL uses terrain under the aircraft; datum altitude remains a distinct indication. [Current contracts and triggers](../plans/flight-overlays.md) · [Initial decisions](../research/flight-overlays/HUD-01-10/README.md)

**HUD integration.** F2 cycles presets because H already controls smoke. Overlay state reads accepted observations; changes must leave the appropriate family flight/replay record unchanged. Synchronous trace equality proves only that tested route, while rendering, listening, owner readability and target-hardware cost require separate observations. [Integration evidence](../research/flight-overlays/HUD-01-10/README.md#hud-030611-merge-integration-2026-10-13) · [Remaining HUD-12 acceptance](../plans/flight-overlays.md#2-steps)

## Toy parachutes follow the flight

**TPD-10 (2026-12-23).** Toy parachutes advance after each accepted airplane tick and only read it. The first version took part in the airplane's physics step through a session subclass, which put the whole flight on the GDScript backend and could reject an airplane tick. Following the flight keeps the native backend, leaves the airplane byte-identical, and lets a toy fault retire the toys while the flight continues. The cost is that toys react one tick later than a joint step would. Realism is the one exception: it adds a single force at the pod, never airplane mass. Contact uses the still water level and toy-only copies of the scenery shapes, because the shared ones decide airplane crashes. Revisit if a load must swing or pull hard enough to need a joint solution. [Design](../plans/toy-parachute-drop.md#design).

## Audio follows the installed source, with explicit fallbacks

**AUD D1/D2 → AUD-15.** Accepted physical RPM, source state and contact observations drive sound; propulsion owns run-down. An audio-only continuation after physical RPM reaches zero would create contradictory engine states. Use licensed recordings where their source fit and redistribution rights are identified, superseding the initial generated-only choice; retain phase-aware procedural glow where an adequate recording is missing. Source fit, listening and target-driver latency remain separate gates. [Audio guide](../AUDIO-PLAN.md) · [Source choices and limits](../research/audio/AUD-15/sources.md).

**AUD D3, generated-source bandwidth.** Raising every aircraft layer to 44.1 kHz was unnecessary: the initial dullness came from limiting shifted bandwidth to the source Nyquist instead of the output margin. Generated central-pitch layers may stay at 22.05 kHz; use 44.1 kHz where a layer needs content above 10 kHz *before* shifting. This does not prescribe resampling licensed recordings, whose decoded native rates are preserved. Load only the selected engine bank; the original 8 MiB per-flight decoded-source target belongs to that engine-bank design, not a measured budget for today's complete field/mechanism mix. Revisit rate/bank sizing when measured memory or source bandwidth requires it. [AUD-10a measurements](../research/audio/AUD-06/README.md#turbine-voice-aud-10a).

**AUD D4, interim turbine balance.** The original authored bench target at 30 m was turbine full power +4 dB and turbine idle −6 dB relative to the .61 glow at full power, K-weighted. The delivered comparison was normalized to 100 m. Neither is a measured P100-RX sound-pressure target, and neither automatically qualifies a later replacement bank. Revisit with matched installation recordings and stated geometry/weighting. [Original comparison](../research/audio/AUD-06/README.md#turbine-voice-aud-10a) · [Remaining source qualification](../plans/audio-realism.md#remaining-work-and-acceptance).

**AUD D5/D6, listener behavior.** The −12 dB voice / +12 dB aircraft-bus trim moved Godot's near-field clamp closer without changing distant balance. The trim remains, but installed banks and glow now use their own bounded distance law; only unprofiled legacy voices retain the original Godot-distance choice. Reassess per-view distance rules when a camera needs them. Propagation delay stays on by default so source position and Doppler follow emission time; `--audio-delay=off` permits comparison. Reported player disorientation is the trigger to reconsider that default. [Clamp measurement](../../research/audio/review-2026-10-13/README.md#near-field-clamp-measurement-godot-472) · [Propagation evidence](../research/audio/AUD-11/README.md).

**GP-19-N05 (2026-11-07).** Retain deferred endpoint sampling with conservative touchdown eligibility: a clock-continuity receipt cannot establish the wheel's unobserved liftoff time. This accepts bounded missed threshold-near cues while avoiding fabricated airborne age and keeping observation outside integration. A qualified immutable per-tick contact receipt is the condition for revisiting exact transition timing. The [current audio contract](../AUDIO-PLAN.md) owns the uncertainty bound; [correction evidence](../research/audio/AUD-15/validation.md#accepted-contact-corrections-gp-19-n0405-2026-11-07) distinguishes classification from listening and performance qualification.

## Keep landscape fabric in the presentation layer

**L15c.** Use a bounded two-dimensional modal flag surface with finite-length
segments and mast guards, sharing accepted wind observations with the windsocks.
The proposed XPBD prototype failed the reversal/contact comparison and is not
shipped. Country artwork and quality controls belong to presentation and must not
alter simulation state or weather RNG. Reconsider a particle solver only when it
demonstrates better native motion within the measured budgets. The
[implementation record](../research/landscape-flag-windsocks-2026-11-10.md#implementation-record)
owns software evidence and open hardware/visual qualification; procedural motion
is not physical cloth calibration.
