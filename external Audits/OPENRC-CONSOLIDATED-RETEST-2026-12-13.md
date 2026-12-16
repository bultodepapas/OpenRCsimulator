# OpenRC Simulator · Consolidated audit and retest

[Follow-up on 16 December](OPENRC-RESOLUTION-2026-12-16.md) covers the disposition of all 146 numbered findings, two additional findings and the panel-size decision.

**Round 8 · Vehicle graphics and frame time · 13 December 2026** · [Latest retest at 53a607fa](https://github.com/bultodepapas/OpenRCsimulator/commit/53a607fad64c40b96eb9060af324f570dcf45ad4) · [Replay the experiments](#round-8-replay) · [Earlier findings](#round-7)

**Release blocker · R4-01 reopened on [53a607fa](https://github.com/bultodepapas/OpenRCsimulator/commit/53a607fad64c40b96eb9060af324f570dcf45ad4).** The normal Home → Fly route refused a saved Club roster of one. The same route with companions disabled opened a solo flight. A three-plane launch also failed. This supersedes the earlier fixed verdict for this revision. Restore qualified launch before merging any fleet optimization. The performance comparisons below used the last tested working revision [7ec67573](https://github.com/bultodepapas/OpenRCsimulator/commit/7ec67573700f201c971f0b2fedb40b09fc5df201).

**For smoother play, start with the shared attitude conversion.** It runs across vehicle types. Replacing 81 matrix terms with nine signed entries preserved all sampled outputs and reduced the moving blimp’s CPU pose time from 46.0 to 20.8 µs in one run and 27.7 to 12.4 µs in a repeat. Then eliminate invisible work on clean trucks and inactive shadow cues. Capture the GPU passes before deciding how much frame time either change saves.

**For faster entry into driving, ship the stock track mesh with the game.** The current 10 cm grid makes 82,071 road calls and exceeds the cache limit even with a key. The script fallback took 3.34 s to build the dirt surface. A matching file loaded in 1.79 ms from a warm filesystem. For a [custom Moonrunner paint](#home-and-custom-paints), reuse the verified base and recheck the chosen file at launch. The variable-track fallback is the strongest C++ candidate here. A single native batch generated the same mesh data in 14.79 ms before transfer. These are isolated startup times.

**For visual correctness, reset the steering pivot and separate airspeed from ground speed.** Fix those independently of performance work. Tracking all four blimp rotors also corrected the stale shadow input, but forced a redraw on every tested frame. Budget that cost before shipping the change.

### What changed since Round 7

**16 new findings bring the report to 146 entries**, including historical fixes. The first 15 use [7ec67573](https://github.com/bultodepapas/OpenRCsimulator/commit/7ec67573700f201c971f0b2fedb40b09fc5df201). Its app tree matched the Round 7 baseline `79b4c082`. Five more commits landed during testing. The following retest and R8-16 use [53a607fa](https://github.com/bultodepapas/OpenRCsimulator/commit/53a607fad64c40b96eb9060af324f570dcf45ad4). Source comparison showed the same vehicle graphics routines. The flight entry points changed, so companion measurements apply only after admission is restored. None of the proposed optimizations has been merged by this audit.

| Prior issue | Retest at 53a607fa |
| --- | --- |
| R4-01 · Club companion admission | **Regressed.** The [normal profile test](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/tests/test_companions_profiles.gd#L42-L54) passed the solver identity check, then refused the profile. The [manifest test](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/tests/test_companions_behavior_manifest.gd#L43-L56) reported two failures in seven checks. Both identified `app_root.gd` and `main.gd`. |
| R5-04 · Stock balloon | **Earlier fix stands by source comparison.** The balloon route and its numeric check did not change. The player’s dirigible is a different vehicle. |
| R5-01 through R5-03 · Persistence | **Open.** The [save path](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/app_state/preferences.gd#L477-L486) now adds paint favorites. The two-reader test still lost French on an aircraft save and reset text scale from 1.25 to 1.75 on a volume save. The short-write and update opt-out verdicts carry forward by code review. |
| R7-16 through R7-18 · Fireflies | **Open.** The [shader footprint](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/scenery/ambient/fireflies.gdshader#L33-L44) changed. The C++ event logic did not. The [integer stride](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/scenery/ambient/fireflies.gd#L161-L177) still sampled 5,999 of 5,999 synthetic instances. The Club retest stayed within budget at 57 batches and 673 reads in the largest. |
| R6-06/07 · Truck suspension and impact, R7-09 · Helicopter prompts | **Still open.** The new car findings distinguish load time, optional diagnostics and ordinary play. Keep the earlier work in its original scenarios. |

**Why launch failed.** [6d4063af](https://github.com/bultodepapas/OpenRCsimulator/commit/6d4063af96979b73d47bd72611612d8e45b1b384) changed both sources, including [the audio handoff](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/main.gd#L1429-L1437). [a4121589](https://github.com/bultodepapas/OpenRCsimulator/commit/a4121589bfe2d91a82a36bfd8dce1880be19bf76) changed Home again, including [paint selection](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/app_root.gd#L1457-L1463). The [approved hashes](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/data/ai/companions/behavior-manifest.json#L15-L18) still start with `3322e870` and `0984c508`. The current files start with SHA-256 `3f1afd85` and `1ed87c74` respectively. [Validation](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/ai/companions/profile_loader.gd#L685-L709) correctly rejected both.

Requalify the reviewed sources and [the profile’s manifest digest](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/ai/companions/profile_loader.gd#L315-L330) together. Gate integration on the unchanged solver check, a real Home → Fly with one and three companions and rejection after a deliberate source edit. Run that gate whenever a file named in the manifest changes, including UI-only changes. No manual bypass. For R8-13, do this after the final edit to the agent.

On the newer revision the Home skin favorites, livery picker and sky preference suites passed 12, 314 and 25 checks respectively. This separates a working paint-selection workflow from the launch failure when companions are enabled.

## Vehicle performance priorities

| Order | Target | Decision and exit test |
| --- | --- | --- |
| 1 | [Shared rendering and airships](#airship-and-shared-rendering) · R8-06, R8-05 | Simplify the axis conversion in script and defer shadow binding while Off. Compare exact matrices, first activation latency and the first projected frame. |
| 2 | [Cars](#cars-and-the-driving-circuit) · R8-02, R8-04, R8-07 | Remove empty truck overlays, dry particle math and zero-alpha blimp discs. Require a capture showing that the clean passes disappear and transitions stay correct. Keep R8-03 for users of Contacts. |
| 3 | R8-01, R8-16 · Track and Home loading | Prebuild the fixed mesh. Use the existing native geometry code for cache misses. Reject stale assets and revalidate the selected paint. Measure time to the first controllable frame with cold and warm files. |
| 4 | [Fixed-wing aircraft](#fixed-wing-aircraft) · R8-09 through R8-12, plus R8-08 | Correct steering and lighting first. Prepare gear tracks, reuse exact hook queries, then trial a native suspension buffer. Keep the existing fast path when the gear holds still. |
| 5 | [Companion aircraft](#companion-aircraft) · R8-13 through R8-15 | Skip repeated held solves, share immutable meshes and measure launch memory. Defer native crank work until one call can handle the fleet. Requalify affected sources. |

**How to read the numbers.** The three independent reviews covered both cars, four blimp skins and five fixed-wing models. The integration pass added three simultaneous Ugly Stik companions. Measurements used the Linux x86-64 Godot 4.8 beta 2 editor (`cafc17a19`) headless, reference simulation where required, and standalone C++17 builds. This host lacked the installed native simulation extension and GPU frame capture. Timings vary with load. Read each pair within its own scenario. Do not add them or convert them to FPS. No new engine fork or third-party runtime is required for the proposed first changes.

## Cars and the driving circuit

### R8-01 · Bake the driving circuit or build its complete mesh in C++

Opening either car on the default airfield [builds a fresh circuit](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_scene.gd#L517-L533). The [10 cm grid](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/airfield_track_view.gd#L147-L197) made **82,071 road calls** for 72,721 vertices and 142,920 triangles. Each call can construct [friction, feature and wall data](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/physics/ground_vehicle/airfield_course.gd#L267-L323) that the surface never uses. This cost recurs on scene construction. An ordinary [vehicle reset](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_scene.gd#L1285-L1308) leaves the track in place.

The call omits a cache key. Adding one still missed every time. The input arrays cost 4,623,880 bytes by the [cache accounting rule](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/airfield_track_view.gd#L119-L141), 429,576 above the [4 MiB limit](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/airfield_track_view.gd#L24-L34). In three rotations of the same grid, the medians were **3,344 ms** for the stock script fallback, **3,189 ms** with a key and **1.79 ms** to load a 3,460,988-byte prebuilt Godot resource. The file was warm in the OS cache and Godot resource reuse was disabled. All arrays matched. These timings isolate the dirt mesh. An independent run gave 2,976, 2,997 and 1.81 ms respectively.

For variable tracks, a standalone C++17 batch reused the existing [terrain](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/research/rc-monster-truck/native/src/airfield_geometry.hpp#L109-L164) and [track](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/research/rc-monster-truck/native/src/airfield_geometry.hpp#L182-L215) functions, skipped uncovered samples and produced four arrays. The median was **14.79 ms** over 21 runs. Headless Godot separately took **3.59 ms** to construct the mesh from packed arrays. Positions, normals, colors and indices matched byte for byte after mesh creation. The benchmark excludes extension dispatch, interop copies and GPU upload. The [render road](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_scene.gd#L252-L259) already drops scenery collisions and disables prepared geometry on Windows. Track wall queries remain. Check parity separately there before enabling the batch. The shipped [scalar native path](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/physics/ground_vehicle/airfield_course.gd#L194-L205) was unavailable here.

Ship the baked asset first for a matching field, surface table, track, lake, grid, palette and generator version. Use one batch on a miss only after proving the grid misses the expanded lake bank, as the stock grid does. Retain the exact road fallback elsewhere. Require zero grid callbacks on a baked hit, rejection on any identity change and the existing [height, normal and winding checks](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/tests/test_rcv_track_view.gd#L30-L46).

### R8-02 · Keep clean trucks out of the grime pass

[Effects bind overlays](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_effects.gd#L316-L339) even when [the shader returns zero alpha](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_grime_overlay.gdshader#L27-L41). [Cleaning](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_effects.gd#L270-L282) resets amounts and keeps those bindings. Across 96 runway snapshots per vehicle, both amounts stayed exactly zero. The Monster Car 2 had **70 visible meshes with 70 overlaid surfaces covering 204,228 base triangles**. The Bisonte MT8 had **5 meshes with 19 surfaces covering 35,740**. The counts returned after dirt exposure and reset. They describe eligible geometry before camera culling and LOD selection. Actual draw counts and GPU cost require a frame capture.

Keep the private materials ready. Attach them only on the first positive dirt or wet value, refresh vehicle space then, and remove only owned overlays when both values reach zero. Detaching removed all candidates. Reattaching the same instances restored dirt updates in a forced slip test. Alternating removal and reattachment cost 16.5 µs per transition on Monster Car 2 and 1.1 µs on MT8 in the dummy renderer. Change the [Monster Car 2](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/tests/test_rcv36_effects.gd#L65-L85) and [MT8](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/tests/test_rcv_ground_effects.gd#L200-L217) binding assertions alongside this change. Verify zero clean passes in a capture, immediate first wet and dusty frames, and unchanged paint, lights and body visibility.

### R8-03 · Cache the contact display’s circles by radius

The [Contacts toggle](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_scene.gd#L1081-L1083) enables a [line builder](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/contact_debug.gd#L15-L68) every [rendered frame](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_scene.gd#L843-L852), even while paused. The MT8 rebuilds 974 vertices and Monster Car 2 rebuilds 1,262. Caching 96 local offsets per radius and assigning one color per sphere cut median update time from **379 to 175 µs** on MT8 and **412 to 175 µs** on Monster Car 2. The hidden display already returns early and measured under 1 µs on both.

The probe drove each stock vehicle for 384 ticks and sampled every fourth tick, reaching 9.48 and 2.93 m/s respectively. Nine alternating pairs of 192 updates replayed those states with the road queries intact. All mesh arrays matched byte for byte on every sampled pose and an extra mixed wall and hull contact case. Keep this in script first. Recompute positions, contact colors, loads and normals on each moving frame. Require identical arrays across toggles and radius changes before considering a packed C++ line buffer.

### R8-04 · Skip the dry wheels’ water and mud calculations

On each unpaused dry frame the [wet-effects loop](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_wet_effects.gd#L135-L146) computes **64 empty trajectories** across four wheels. The [droplet code](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_wet_effects.gd#L294-L336) calculates age and lift before checking activity. In the same runway replay, skipping a wheel when both activities were at most 0.02 reduced median wet-effect updates from **37.3 to 21.7 µs** on MT8 and **35.5 to 22.9 µs** on Monster Car 2 over nine alternating pairs of 480 updates. This small fix needs no native call.

Keep the clock, audio cooldown, lens inputs and final visible counts. Hide that wheel’s old ripples on exit. The 0.035 active-wheel threshold is unsafe here. A 0.03 control had zero active wheels and three visible water droplets on both cars. Require matching diagnostics, visible droplet transforms and colors, and ring visibility through wet, dry, invalid and low-activity transitions, as the in-memory control did.

## Airship and shared rendering

### R8-05 · Projected shadows build the entire blimp with the aircraft cue off

Choose **Projected → Aircraft cue Off**. The [vehicle cue](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/vehicle_shadow_cue.gd#L61-L81) binds before reading the cue. [Binding](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/shadow.gd#L135-L172) defers the projector only after collecting the triangles. [Switching skins](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/airship/airship_scene.gd#L779-L790) repeats the work. The same cue serves the [car](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_scene.gd#L268-L272), [quad](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/multirotor/multirotor_scene.gd#L254-L258) and [helicopter](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/helicopter_main.gd#L169-L173).

`blimp_shadow.gd` ran a headless AirshipActivity with world and sound disabled. The first Off call held **223,249 triangles** for Tiburón Blanco and **211,718** for each other skin. In catalog order those single calls took 180, 265, 275 and 61 ms. Open Horizon reuses [Histórico’s mesh](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/airship/airship_catalog.gd#L12-L18). Treat those timings as observations on a shared host. Eight alternating pairs of fresh cues on each warmed model took **7.93–10.04 ms** per bind across skin medians, **3–4 µs** when Off entered the existing hide-and-return branch. Subsequent calls in 500-call blocks fell from 6.70–7.41 to 0.95–1.05 µs.

Gate here, preserving the generic binder’s local overrides. Require no first collection while Off or hidden. On activation, bind the latest skin before drawing and retire obsolete sources. The trial restored matching triangle counts and part poses. First Vertical framing differed by 0.108 mm in width, then matched exactly after hinge movement. Compare the first receiver and terrain samples on hardware. Delaying first use can move a hitch to activation. A cooked mesh lookup still [reads the input faces first](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/projected_shadow.gd#L72-L79).

### R8-06 · The shared attitude conversion spends 81 terms on nine signed entries

The [axis map](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/frames.gd#L4-L9) picks one signed component per row. [Four nested loops](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/frames.gd#L42-L58) still evaluate 81 terms and build temporary arrays for the [blimp](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/airship/airship_visual.gd#L134-L147), [companions](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/ai/companions/agent.gd#L200-L206) and [ground interpolation](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/ground/ground_scene.gd#L815-L822). Construct the three basis columns directly in script, keeping the existing double arithmetic and signed-zero handling.

`blimp_frames.gd` compared 4,096 quaternions and 4,092 Euler triples byte for byte. All matched. Twelve alternating batches gave **17.23 → 1.33 µs** per conversion. Ten alternating 512-call blocks on two built Tiburón visuals gave **42.01 → 17.44 µs** per held pose and **46.00 → 20.77 µs** with changing attitude, motors and fin. End-of-block root, ten bindings and disc colors agreed. These are isolated CPU medians.

`blimp_frames.cpp` matched all 36,864 float32 quaternion output components at 5.8 ns per item across 101 prepacked batches (median). No Variant transfer, node writes or extension dispatch was timed. Use the script fix first. Consider C++ inside an existing fleet batch only if end-to-end timings beat it. Retain the script fallback and require the same byte tests on target builds with contraction disabled.

### R8-07 · Four blimp propellers turn inside a frozen projected silhouette

The [initial attachment](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/airship/airship_scene.gd#L147-L151) and [skin replacement](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/airship/airship_scene.gd#L785-L787) omit the rotor pivots. [Collection](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/projected_shadow.gd#L184-L207) puts three meshes into their vector hinges and the lateral stern rotor into the static hull. All four skins contributed **36,280** such triangles.

`blimp_shadow.gd` held the airframe fixed under Vertical and applied 12 quarter turns at 12.5% shaft speed and 60 Hz. Projected vertex displacement reached **117.4 mm** against a [36.9 mm reuse tolerance](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/projected_shadow.gd#L431-L439). The mask requested **zero** redraws. Turning one vector hinge by 0.5 rad requested one. Passing the four pivots to the existing cue raised live parts from six to ten and requested **12 of 12** redraws. These are geometry and scheduling observations. Occlusion and blur can conceal differences.

Track slow blades on both entry paths and test fast spin separately before shipping. Unlike the [quad](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/multirotor/multirotor_visual.gd#L295-L304), the [blimp](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/airship/airship_visual.gd#L141-L147) retains the real blades at speed. Check native and projected silhouettes together and budget the extra redraws. Independently, start the four blur discs hidden and show them only for nonzero alpha. The pose probe found all 1,536 disc triangles scene-visible at zero alpha through ±0.25, with positive alpha at ±0.251. Verify both threshold crossings and reverse spin on hardware.

### R8-08 · Wind reverses the airspeed response of custom blimp lights at launch

The [light adapter](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/vehicles/airship/airship_scene.gd#L969-L979) sends velocity magnitude for both speed fields. An [airborne release](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/sim/airship/session.gd#L229-L235) drifts with the wind while a wheeled start stays still. The [reactive pattern](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/lighting/lighting_patterns.gd#L138-L153) expects true airspeed.

`blimp_lamps.gd` configured validated custom Classic RC zones with airspeed gain 1 and read the [shader gain](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/lighting/aircraft_lighting_rig_3d.gd#L287-L296) on eight visible lamps. At 3 m/s every airborne lamp received **1.075 instead of 1.000**. On wheels every lamp received **1.000 instead of 1.075**. At 1.5 m/s the error was 0.0375. Both calm starts agreed and Off hid all eight. This concerns reactive custom zones.

Keep speed separate. Transform the session wind into the drawn body frame and subtract it before taking the norm, following [the dynamics](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/physics/airship/airship_dynamics.gd#L75-L99). The corrected input matched accepted telemetry at all six starts. Require that agreement at tick boundaries and smooth interpolation between them. Avoid invoking [full force evaluation](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/sim/airship/session.gd#L536-L545) in the draw loop.

## Fixed-wing aircraft

### R8-09 · Reset the steering pivot when the wheels retract

The probe switched from a runway start with 45% yaw to an airborne start in the same session. [The retraction law](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/physics/retractable_gear.gd#L46-L64) sets steering travel to zero below full extension. [The observer](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/ground_gear.gd#L159-L174) then skips the steering setter, so an old turn survives the reset. With gear up and the new servo exactly neutral, the Vantage Jet still showed −9° at the pivot. Its nose wheel sat **5.49 mm** from the centered position. The Corsair and P-51D kept +11.25° of rotation with no measured center shift. The fixed-gear Twin Porter updated from +11.25° to +1.01° as its new servo required.

Resolve the steered contact from the original gear once. Write its current angle even when travel becomes zero, before compression and any dependent lamp updates. Replay both signs through retraction, checkpoint seek and reset. Require equal pivot and axle transforms for equal accepted states regardless of the previous turn, with unchanged downlocked steering and physics. These are scene measurements. They establish no visible clipping through a closed door.

### R8-10 · Reuse repeated terrain samples under the Corsair’s tailhook

[The render loop](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/main.gd#L4095-L4100) resolves a lowered hook every frame. [Two endpoint checks and 24 bisections](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/imported_model.gd#L455-L473) ran on every one of 120 default-runway poses from a second of taxi at 23% throttle and 45% yaw. Later steps often land on the same floating-point terrain coordinates. Reusing only exact coordinate matches within each solve reduced [terrain samples](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/main.gd#L2710-L2717) from **3,120 to 2,138**. Median time fell from 169 to 124 µs, p95 from 407 to 286 µs. Every returned fraction matched exactly.

Keep the full bisection. For a frozen pose, also reuse the result until placement, request, aircraft, mechanism or terrain and track revision changes. In 120 repeats of the last pose this needed 18 samples total. A 30 m lift needed one per moving frame either way. Bypass caching on changing or unknown terrain. Require identical hook transforms over taxi, slope transitions, folds, reset and field changes.

### R8-11 · Prepare the Corsair and Vantage Jet’s gear tracks before flight

[Each changing extension](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/ground_gear.gd#L125-L145) decodes [both adjacent samples](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/retractable_model.gd#L116-L130) and [rebuilds a reverse index](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/ground_gear.gd#L79-L102) to recover the few poses needed on a hold. The trial preconverted each track and saved those poses in the same interpolation pass. The Corsair needs two restored nodes, the jet zero.

| Airborne observer at 120 Hz | Moving frames per cycle | Stock median / p95, µs | Prepared median / p95, µs | Held median, µs |
|---|---:|---:|---:|---:|
| Corsair | 960 | 122 / 260 | 75 / 178 | 55 both |
| Vantage Jet | 600 | 104 / 280 | 70 / 192 | 90 both |

`fleet.gd` advances [the stock actuator](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/physics/retractable_gear.gd#L18-L28) twice per frame at 240 Hz on a fixed airborne state, alternating observer order over four timed cycles with contact geometry warm. Independent fresh rigs matched exactly across 2,040 moving and held poses with varying spin, plus replacement checks. Keep the hold path and setter order. Move the measured 4.78 and 1.75 ms preparation costs to binding, invalidate on any rebind and require exact equality under compression and steering before shipping. The prototype times script and scene work without a native terrain stage or GPU.

### R8-12 · Batch the Turbo Lumber’s spring vertices on suspension changes

The [suspension observer](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/timber_visual_motion.gd#L411-L447) runs after [the wheel observer](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/main.gd#L1319-L1322). When either leg moves enough, [the cable and both coils](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/timber_visual_motion.gd#L265-L325) rebuild three surfaces containing 192, 776 and 776 vertices. In `lumber.gd`, full throttle and 12% pitch above 8 m/s raised the aircraft 10 cm in 353 displayed poses. The probe sampled accepted endpoints every two physics ticks. The observer took 353 µs median on 80 changed frames and 113 µs on the other 273. Isolating the cable update over five replays gave 112 µs median and 266 µs p95 when changed, just 1 µs median when held.

`springs.cpp` evaluated the exported local offsets and rest weights in one C++17 pass per changed frame. All **139,520 positions** matched the resulting mesh buffers byte for byte. Across 300 replays, median batch time averaged per changed pose was 2.10 µs, p95 3.96 µs. This excludes scene access, buffer transfer and surface reconstruction. Keep the angle gate. Prototype persistent per-instance vertex buffers with one native call per change. Rebind on mesh replacement, reset to rest and preserve detached copies. Ship only if the complete observer’s changed-frame p95 falls on hardware with identical positions, bounds, materials and unchanged hold costs.

## Companion aircraft

### R8-13 · Let paused companions keep their last successful control pose

With [three stock companions](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/ai/companions/config.gd#L5-L10) over the Club field, the [manager](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/ai/companions/manager.gd#L255-L263) flags a [menu hold](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/sim/flight_session.gd#L1977-L2000) but still presents each aircraft. The [agent](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/ai/companions/agent.gd#L196-L216) stops propeller advance and reapplies the controls. The [adapter](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/airplane.gd#L418-L434) already avoids a second solve in one call. The [throttle setter](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/ugly_stik_controls.gd#L542-L549) still runs [all five mechanisms](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/ugly_stik_controls.gd#L99-L165) for each plane. This is separate from the hidden player wreck in R7-08.

`convoy.gd` launched [the regular flight scene](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/main.gd#L3570-L3589) with seed 101, labels on and sound off. After 480 ticks it compared the stock manager with a second manager driving the same views. Only a stopped, successful solve with equal root identity, surface angles and throttle could be reused. Across 31 alternating pairs of 20 calls, the three-plane median fell from **377.6 to 85.8 µs**. The p95 of block means fell from 486.1 to 121.1 µs. The [result array](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/ugly_stik_controls.gd#L156-L165) changed in 93 of 93 agent-blocks on stock and zero on the warmed trial. All 522 descendant transforms stayed identical. A camera moving 0 → 300 → 0 m from the first label still toggled it. Four more ticks produced identical released poses.

Keep the guard around control work only. Invalidate after a rebuild, in-place binding change, failed solve or transition back to live motion. Retest with engine audio, reset, replay and faults. **Release dependency** — the [behavior manifest](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/data/ai/companions/behavior-manifest.json#L4-L19) covers both agent and manager. Applying just this script change in a separate checkout triggered the expected [profile rejection](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/tests/test_companions_behavior_manifest.gd#L43-L56). Requalify any edited source and update its bound profile in the same change. Require an accepted normal launch and a rejected mutation.

### R8-14 · Batch the moving fleet’s 15 linkage solves only if the entire update wins

During 120 moving frames at four simulation ticks per frame, **zero of 360** aircraft updates repeated the previous complete [control input](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/sim/flight_session.gd#L5329-L5338) for that slot. Only 19 of 1,800 solved angles matched their previous value. A whole-pose cache had no useful hit in this trace.

The probe exported pivots, axes, previous angles and current direct-rod or cable targets from all five mechanisms after each presentation and checked them against the live endpoints. `cranks.cpp` replayed [both candidate intersections and angle selection](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/ugly_stik_controls.gd#L968-L1013). All 1,800 live cases and 10 synthetic controls spanning impossible closure, tangency, out-of-plane and wrap cases agreed on status. Maximum observed point and wrapped angle errors were zero on this build. The runner rejects errors above 1 µm or 10⁻⁵ rad.

The median per 15 solves was **50.5 µs** across 13 script passes and **1.56 µs** across 51 packed C++17 passes. Script timing includes argument access and result dictionaries. C++ writes a contiguous output buffer. Neither includes scene updates or a GDExtension boundary. The small gross difference puts this behind R8-06. If a fleet presentation batch already exists, add static mechanism records at bind time and one dynamic span per frame. Keep branch history local to each slot. Run the same replay on Windows and ARM64 and include packing, call, writeback, error reporting and node transforms in the decision. Avoid a separate native call per rod.

### R8-15 · Share immutable Ugly Stik geometry across the fleet

The [roster loop](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/ai/companions/manager.gd#L94-L104) [builds a fresh model](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/ai/companions/agent.gd#L90-L100) per slot. The [procedural builder](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/aircraft/ugly_stik_model.gd#L637-L653) constructs the fuselage, wings, controls and equipment. The [flight shell](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/render/airplane.gd#L230-L245) is restricted to the imported Extra 300 Electric.

In the same three-companion launch, 91 visible mesh paths referenced **259 distinct Mesh resources**. At 88 paths the serialized nonempty surface arrays matched across all three slots by SHA-256 and vertex count. Four paths already shared a resource. The other 84 had three distinct objects per path. The 84 distinct first-slot resources held **69,913 vertices**. This measures duplication in constructed resources. Equal arrays alone cannot establish material, LOD or mutation safety, graphics memory residency or draw count.

Start with a build-time mesh library for stable airframe parts keyed by visual revision, geometry inputs, surface layout and material slots. Keep transforms, materials that change, damage and per-plane state local. Exclude deformable parts until ownership is proven. Never hash full arrays during play. Measure launch time and resident memory with one and three companions. Require that changing a single livery, moving the controls or removing one plane leaves the others intact. Treat batching for fewer draws as a separate decision after a capture.

## Home and custom paints

### R8-16 · Avoid rescanning every Moonrunner paint when Fly already has a selection

At [53a607fa](https://github.com/bultodepapas/OpenRCsimulator/commit/53a607fad64c40b96eb9060af324f570dcf45ad4), [Fly](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/app_root.gd#L1804-L1821) calls [the paint resolver](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/app_root.gd#L1457-L1463) without Home’s [existing choices](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/ui/home.gd#L2148-L2160). It [reads the livery manifest](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/render/airplane.gd#L325-L349) and [inspects the installed paints](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/aircraft/custom_skin.gd#L141-L154) before the [in-session lookup](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/app_state/home_paints.gd#L16-L29) can return. A single custom file triggers [stock model verification](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/aircraft/custom_skin.gd#L273-L309). Each inspected archive also passes through [a temporary file](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/aircraft/custom_skin.gd#L328-L360).

`paint.gd` used the repository’s [archive fixture](https://github.com/bultodepapas/OpenRCsimulator/blob/53a607fad64c40b96eb9060af324f570dcf45ad4/app/tests/test_custom_skin.gd#L24-L46) to install accepted Moonrunner X99 paints with 256 × 256 textures. It measured only the resolver with a remembered selection, discarding the first pair and alternating order over 17 measured pairs. The first run took 0.36, 71.24 and 87.58 ms for zero, one and eight custom paints. A second run measured the two reusable pieces separately.

| Custom files | Installed bytes | Fresh selection lookup | Home list copy and lookup | Verify selected archive against an already verified base |
| --- | ---: | ---: | ---: | ---: |
| 0 | 0 | 0.45 ms | 3 µs | — |
| 1 | 197,778 | 93.68 ms | 23 µs | 2.37 ms |
| 8 | 1,582,223 | 93.99 ms | 43 µs | 2.59 ms |

**Do not ship a list-only cache.** After deleting the selected file, the copied list still returned its ID. Both fresh discovery and single-file validation caught the deletion. Eleven extra base checks alone cost 71.62 ms at the median. These separate timings exclude model construction and texture upload.

For an unchanged Home aircraft, carry the selected ID and a verified base keyed by the exact asset, kit and adapter version into launch. Check the selected custom archive again, preserving the builder’s validation and fallback. Refresh the inventory on import, removal, changed source or failed validation. Keep the current resolution path when a lesson or random flight picks a different plane. Test a deleted file, changed bytes under the same name, favorite removal and switching X8 families. Demand the same selected paint and fewer synchronous file operations. Profile this before moving archive inspection into C++.

## Round 8 validation

**All 36 selected repository scripts completed successfully** on the unmodified 7ec67573 app. The separate mutation run passed all eight expected-refusal checks. The test list and how to rerun it appear in the [replay section](#round-8-replay). These suites are regression controls. The additional probes exercise cases that those suites can pass while the defects remain.

| Repeat on 7ec67573 with packaged probes | Observed again |
| --- | --- |
| Track, both trucks | 82,071 samples. Median 3,140 ms stock, 3,194 ms keyed, 1.62 ms prebuilt. The C++ batch took 28.35 ms and the separate mesh build 3.64 ms. All four output streams matched. Both clean overlay counts and low-activity droplets reproduced. |
| Airship | Warm Off binding took 9.08–11.55 ms across the four skin medians, versus 4–6 µs gated. Rotor updates went from zero to 12 redraw requests in 12 steps. All 36,864 basis components still matched. |
| Fixed-wing | The hook made 2,138 unique terrain queries on the cached path. Prepared moving-frame medians were 76 and 70 µs. All 139,520 spring positions matched. The isolated native batch took 2.09 µs per changed pose. |
| Companions | With [explicit resume](https://github.com/bultodepapas/OpenRCsimulator/blob/7ec67573700f201c971f0b2fedb40b09fc5df201/app/sim/flight_session.gd#L2359-L2383), the held median moved from 408.4 to 88.8 µs. Both player and companion resumed. The same 1,810 crank cases passed. |

### Hardware acceptance

1. Build baseline and candidate from the same revision with the shipping native extension. Use the same vehicle, weather seed, camera path, resolution, renderer, quality and frame cap for each pair. Record backend identity. Repeat each pair in both orders on the RTX 3090 with Ryzen 9 5900X, the M1 Air and the Intel integrated GPU where supported.
2. For driving, test first entry separately from ten warm re-entries. Include MT8 and Monster Car 2 on the dry runway, dirt and water. Toggle Contacts independently. For flight, run the held fleet, a taxi with the hook down, a full retract cycle and the Lumber takeoff. Run all blimp skins with Off, Vertical and native shadows where available. Include the first frame after enabling a cue.
3. For each steady scenario, warm up for 15 seconds and capture 60 seconds in each of five paired runs. Record CPU frame time, GPU time and presented intervals at p50, p95 and p99, plus missed 16.67 and 8.33 ms intervals. Capture passes and memory separately to avoid the R6-01 profiling cost. Make cold load, first-use hitches and steady frames separate results.
4. Accept a performance change when the paired gain exceeds measured run-to-run variation, the worst-frame distribution remains stable and the relevant visual checks pass. Compare clean and dirty paint, silhouettes, lamps, steering, suspension and replay. If the isolated arithmetic wins but the complete path regresses, retain the simpler path. Keep visual corrections independently reviewable.

## Round 7

**Round 7 · Frame time, menus and native rendering · 13 December 2026** · [Tested main at 79b4c082](https://github.com/bultodepapas/OpenRCsimulator/commit/79b4c0820b36fe3e265a958ff529f91ee9814262) · [12 intervening commits](https://github.com/bultodepapas/OpenRCsimulator/compare/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6...79b4c0820b36fe3e265a958ff529f91ee9814262) · [Retest](#release-retest) · [Work order](#frame-time-priorities) · [Replay](#round-7-experiments) · [Round 6](#round-6) · [Round 5](#round-5) · [Rounds 1 to 4](#rounds-1-to-4)

**Cache the helicopter’s controller prompts first.** A visible HUD rebuilt the same eight prompts 1,050 times in 1,050 updates. The test cache eliminated every warmed rebuild while altitude kept changing. In two retests the median HUD call went from 724 to 58 µs and from 646 to 48 µs. For fixed-wing pilots, begin with the unused screen and shadow passes in R6-10 and R6-15, then the contact batch in R7-06.

**Reuse validated thumbnails in the Workshop.** Alternating two saved aircraft blocked the selection callback for median times of 211 and 392 ms in two retests. The compact layout also built complete aircraft behind a hidden panel. Both deserve a separate menu latency budget.

**Prepare static geometry and cloud textures before play.** Keep the C++ vehicle work from R6-06/07 for sustained driving and impact spikes. For aircraft, prototype a prebuilt triangle index for the Extra and prepare the quad’s blur meshes once. The new firefly kernel has a tested C++ optimization, but even at 48 sites the measured gain was in microseconds.

This pass adds **18 findings** to 112 earlier entries. The fixes below are proposals or experimental code. The two verified repairs below supersede their historical verdicts. All earlier sections retain their dated evidence. Only the audit changed.

## Release retest

| Previous finding | Verdict at 79b4c082 | What the new code and tests establish |
| --- | --- | --- |
| R4-01 · Fly refused a Club companion | **Fixed for the tested launch** | The [manifest](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/data/ai/companions/behavior-manifest.json#L4-L20) and [aircraft reference](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/data/ai/companions/aircraft/jensen-das-ugly-stik-60.json#L64-L68) agree again. Manifest 39/39, profiles 95/95, restore 36/36 and draft refresh 60/60. In `route.gd`, Home → Fly via Enter at 1080p started one companion with seed 101. Appending one comment to Main in a disposable copy still produced the expected refusal, 8/8 checks. Retain both checks after every change to the listed scripts. |
| R5-04 · Club balloon rejected | **Fixed for the stock corridor** | The [native floor](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/research/native-kernel/src/ambient_balloon.hpp#L26-L32) rose from 75 to 80 m as the [route limit](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/scenery/ambient/balloon_route.gd#L9-L20) went from 20 to 25 m. The same 6,214 proxies, identity `f6b5825b…`, now pass intact. The [25.1 m obstruction](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/tests/test_ambient_balloon.gd#L15-L21) still blocks the route. Native motion and six handoffs passed separately. The installed transfer extension was unavailable in the headless run. |
| R5-01 · Settings reports a short write as saved | **Open** | The [final write](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/app_state/display_preferences.gd#L580-L589) still returned success for 496 and 768 bytes of a 1,104-byte file. Both reopened at volume 1.0 with the two accessibility flags off. The 496-byte truncation produced no warning. The unlimited control reopened at 0.25 with both flags on. |
| R5-02 · Busy profile ignores update opt-out | **Open** | The [earlier local fixture](#round-5-reproduction) observed 0, 1, 0 requests across free, busy and released starts on unchanged file bytes. The busy launch also showed the update card. |
| R5-03 · A later save overwrites an unrelated edit | **Open** | Two readers saved language and aircraft separately. French reverted to Spanish. A volume save also reverted text scale from 1.25 to 1.75. Both later writes returned success. |

**Release decision.** Remove companion admission and the stock balloon route from the blocker list for this revision. Fix persistence first. Follow the [prior release order](#current-release-order) from step 2 onward, excluding R5-04. Other historical statuses are scoped to their recorded commits and were not all retested. Graphics prototypes do not close any production item.

## Frame time priorities

| Order | Owner and change | Acceptance on device |
| --- | --- | --- |
| 0 | Performance engineering · Apply R6-01 to the profiler. Capture a baseline with optional counters off. | Separate CPU frame time, GPU time and presentation intervals. Preserve renderer, resolution, camera, traffic and simulation inputs. |
| 1 | Flight presentation · R7-09, R7-06, R7-07 and R7-08. Keep R6-10/15 in the pilot-view pass. | Eliminate redundant prompts, repeated contact scans and post-impact work. Check held views, reset, camera cuts and live controls. |
| 2 | Workshop · R7-03 and R7-04 first. Then R7-01 and R7-02 on a GPU. | Time selection to first correct thumbnail and model reveal. Check actual root and preview draw passes with orbit, smoke and lights as positive controls. |
| 3 | Asset and native tools · R7-05, R7-10, R7-14. Run the R6 truck kernels in parallel with aircraft asset work. | No large stock tree construction on the main thread. Compare cold load, longest frame, first contact, resident bytes, package size and retained image quality. |
| 4 | Scenery and lighting · R7-13, R7-15, R7-11 and R7-12. | Confirm equal light grants and first visible state. Recover a waiting cloud tile without forcing an unrelated refresh. |
| 5 | Native fireflies · Correct timing in R7-17, rerun equivalence against the corrected baseline for R7-16, then address R7-18 for dense fields. | Match flash onset, replies, darkness and reduced-flash behavior in both native builds. Keep the stock site selection stable. |

[Workshop](#workshop-and-creator) · [Aircraft impacts](#aircraft-contact-and-wrecks) · [Other aircraft](#rotorcraft-and-airships) · [Field and weather](#field-lighting-and-clouds) · [Fireflies](#native-fireflies) · [Test conditions](#round-7-validation)

## Workshop and Creator

### R7-01 · Creator covers the whole airfield while its camera stays current

Open Workshop from Home, play smoke and choose Create aircraft. [Workshop hides its own panel](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop.gd#L2290-L2309) and [Creator fills the screen](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/aircraft_creator.gd#L809-L820). At 1920 × 1080 the opaque fill covered the entire viewport. The stock preview stopped processing and switched to disabled. Creator requested no new image over 60 idle frames. Yet the [Home camera](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/home_scene.gd#L175-L182) stayed current with root 3D enabled, 338 visible mesh nodes in the root viewport and 10 Home descendants eligible to process. These counts show scene state. A GPU capture must establish actual submissions and cost.

Temporarily setting only the root viewport’s `disable_3d` left [Creator’s independent world](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/aircraft_creator_preview.gd#L94-L107) enabled with its own current camera. One orbit added one request. In GDScript, save the prior root setting once full opacity is reached and restore it before a reveal, trial, cancellation or teardown. Keep the [translucent Workshop](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop.gd#L281-L287) live. Verify the root world pass disappears under Creator, then compare the first returned frame, model orbit and picking on device.

### R7-02 · Workshop requests continuous 3D updates with the lamps switched off

Fit Neon RGB without smoke, leave Auto lights on in daylight and press Play preview. [Power resolves to Off](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop_preview.gd#L680-L692), yet [Play](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop_preview.gd#L1383-L1405) and the [redraw handler](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop_preview.gd#L1126-L1128) select continuous rendering for the 1176 × 681 target. During 60 process frames in each of Auto daylight, explicit Off and Off after All, the camera and model rig stayed fixed. No bound lamp was visible and the rig recorded zero lamp uniform writes. All lights produced 660 writes across 60 frames. Idle and Pause each spent zero frames in continuous mode. The [physical fitting remains visible](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/world/aircraft_lights.gd#L728-L740) when dark.

Keep the playback clock and time label running in GDScript. Request a single image when entering the dark stationary state and on camera or layout changes. Resume continuous updates when lamps, effects, smoke or motion need them. Check Off → All at the same clock phase, night switching, plume tails and orbit. Count actual subviewport passes on hardware.

### R7-03 · Switching saved builds recompiles a trial even on a thumbnail cache hit

The probe alternated two saved Ugly Stick builds at 100% and 105% scale, seeding the real cache with separate 320 × 192 RGBA images under their validated keys. All 24 selections delivered a cached image. After four warmups, the [selection callback](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop.gd#L1301-L1303) took a median **214.9 ms** and p95 **359.1 ms** across 20 switches. Immediately repeating the same selection took 0.20 ms median. These shared-host wall times cover menu stalls. GPU capture and readback were excluded.

[The selection guard](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop.gd#L1359-L1377) covers only the current build. A [warm request](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop_thumbnail.gd#L45-L63) still [freezes the saved record](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop_thumbnail.gd#L124-L133), including [compilation and dependency checks](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/workshop/trial.gd#L151-L167). Separately timed medians were 19.8 ms for loading, 186.7 ms for a cached request, 186.7 ms for preparation alone and 6 µs for [lookup with a known key](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/workshop/thumbnail_cache.gd#L23-L30). The request includes preparation.

In GDScript, tie a bounded index of validated thumbnail keys to the pixel cache. Reuse only with unchanged record content, dependencies, compiler, appearance, camera and renderer. Fall back to full validation on any uncertainty. Require zero recompiles on unchanged A → B → A hits, rejection after tampering and no late image after cancellation. Always validate again for flight.

### R7-04 · Compact Workshop builds aircraft the pilot may never preview

At 960 × 720 the [compact layout hides the aircraft column](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop.gd#L668-L674). The viewport correctly stayed disabled. Yet [catalog selection](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop.gd#L1123-L1130) synchronously [builds the model, measures it and sets up presentation](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop_preview.gd#L169-L211). Opening the editor mounted 128 mesh nodes for Ugly Stick. Choosing Extra 300S mounted 47, then returning to Ugly Stick mounted 128 again. Revealing Preview reused the last root. This cost occurs on entry and model changes.

The probe isolated the hidden preview setter from catalog validation and recipe compilation. Across two runs of 12 alternating calls each, after two warmups per run, the change medians were 697 and 485 ms on the shared host. Repeating each current ID took 88 and 59 µs. Timing includes replacement and setup with the existing profile. It excludes deferred deletion.

Keep the latest ID, scale and profile in GDScript. Stage one build on demand and cancel superseded work. Preserve [lighting diagnostics](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/workshop.gd#L2970-L2989) by resolving geometry when a report needs it. Require no intermediate mounts during stock edits, one correct final model on reveal and responsive navigation through first display. Measure both selection and reveal latency to catch a shifted stall.

## Aircraft contact and wrecks

### R7-05 · Preparing the Extra’s scuff geometry can stall the loading screen

The [ordinary flight path](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L1424-L1475) configures the [wreck and scuffs synchronously](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/director.gd#L86-L100). Even after [filtering the Extra’s eligible parts](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/aircraft_detail.gd#L30-L42), [preparation](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L48-L60) fetches, scales and [builds a triangle acceleration structure](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L251-L258) for each unique eligible mesh, including hidden panels. This is a flight launch cost. [Restart retains those structures](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L139-L145).

`scuff.gd` timed five preparations per stock model after building its flight view. The last four force complete rebuilds to check repeatability. The single-panel times come from separate calls.

| Aircraft | Trees | Triangles | First call | Four rebuilds | Slowest isolated panel |
|---|---:|---:|---:|---:|---|
| Extra 300 EP | 14 | 593,951 | 911 ms | 384–525 ms | Film_Fuselaje, 163 ms |
| F4U Corsair | 24 | 272,647 | 671 ms | 214–251 ms | wing_center_fixed, 109 ms |
| Ugly Stick | 116 | 30,077 | 45 ms | 19–22 ms | wing_retainers, 5 ms |

The separate production run in `wreck.gd` counted the same 14 trees and 593,951 triangles on the Extra. Its [full director setup](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L1444-L1475) took 1,154 ms including wreck preparation. The [setup timestamps](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L682-L684) bracket that whole stage.

Prototype a prebuilt immutable triangle index for large stock skins, keyed by geometry and unit scale. A C++ reader makes sense if the engine cannot deserialize that index directly. Keep the [mesh-change fallback](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L162-L186) and keep scene access on the main thread. Yielding between meshes would still leave the 163 ms call intact. Require zero large stock builds on the launch and first-contact frames, identical nearest panels and projected marks, and successful invalidation on mesh edits. Verify the longest loading frame on hardware.

**Native worker check at 79b4c082.** I tested a smaller first step in `trees.gd`. Extract each panel’s faces on the main thread and let a worker scale the detached buffer and call the existing native `TriangleMesh.create_from_faces`. Over four rebuilds, all 2,688 segment results per run matched the synchronous trees, including 1,766 hits each time. The largest face input alone was 6,353,604 bytes. The [millimetre scale](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L20-L23) and [finite segment tests](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L328-L349) must stay consistent.

The diagnostic joins each worker to compare results. Serial time remained 370–520 ms. Extraction and submission alone consumed 14–32 ms per pass, with one call reaching 12.1 ms. A production job should reuse a bounded worker, poll completion during staged loading and discard expired aircraft or mesh revisions. Never block the first impact on a pending worker. Measure those submission spikes before deciding whether asynchronous preparation alone is enough.

### R7-06 · Four simultaneous hull contacts repeat the same aircraft scan

The [director](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/director.gd#L737-L767) skips paused frames, repeated ticks and water contacts when adding scuffs. Each new field contact reaches [add](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L65-L90), which [walks the aircraft and collects live transforms](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L216-L248) even when all triangle trees are warm. Marks themselves are [excluded](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/airframe_scuffs.gd#L273-L284).

`scuff.gd` uses stock [hull contacts](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/physics/hull_contact.gd#L610-L643) and the [terminal check](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/physics/hull_contact.gd#L493-L538). These are constructed pose pairs 1/240 s apart at 9 m/s horizontally, 0.75 m/s down and 2 mm maximum penetration. The fixture selects the largest nonterminal set from a fixed attitude sweep. It measures the scuff calls alone and establishes no frequency for these encounters in flight.

| Aircraft, roll / pitch | New contacts → marks | Live candidates per scan | Original median / p95 | One scan median / p95 |
|---|---:|---:|---:|---:|
| Ugly Stick, 0° / −17° | 4 → 2 | 78 | 6.48 / 10.85 ms | 2.77 / 3.71 ms |
| Extra 300 EP, 0° / 7° | 2 → 2 | 14 | 1.25 / 1.54 ms | 0.91 / 1.24 ms |
| F4U, 180° / 20° | 2 → 2 | 24 | 1.53 / 1.91 ms | 1.20 / 1.44 ms |

The in-memory GDScript variant takes one snapshot per contact batch. Across 41 timed pairs per model with alternating order, all mark parents, surface arrays and colours matched. Start with this change and discard the snapshot after the loop. Require zero scans for repeated ticks, paused or water-only contacts, one scan per eligible batch and identical results after a hinge moves. Consider native batched casts only if the remaining projection work still misses the target device’s frame budget.

### R7-07 · Engine smoke can freeze above a moving wreck

[Stock smoke](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L1330-L1349) is a sibling of the source aircraft. A [terminal collision pauses simulation](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/sim/flight_session.gd#L4796-L4815). The [pause return](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L4638-L4651) bypasses the [crash stop](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L4671-L4678) and [lifetime expiry](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/smoke/profile_smoke.gd#L493-L506). Meanwhile the [director hides the source](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/director.gd#L346-L355) and [advances the wreck](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/director.gd#L184-L203) until [manual restart](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/sim/flight_session.gd#L3303-L3312).

`wreck.gd` runs the production scene with the soundscape and accident reporting disabled for isolation, advances 240 ticks, places the lowest hull point 9 mm above ground with a 20 m/s descent and steps into an accepted crash. After 480 further presentation calls at 1/60 s, the wreck clock passed 8 s. The menu hold correctly froze smoke at tick 239. After impact the smoke request dropped to zero, but the pools stayed visible in the tree, flagged as emitting at that same tick. The [Vantage Jet](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/smoke/stock_profile.gd#L51-L69) retained its 720-slot, 3 s pool. The [Ugly Stick](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/smoke/stock_profile.gd#L13-L38) retained its 672-slot, 6 s show pool and 60-slot, 1.25 s exhaust. With the pump off, only the exhaust remained visible. The electric Extra had no pool. Restart cleared the pools. These counts measure configured capacity and node state. A GPU capture must establish surviving pixels and draw cost.

Use GDScript to retire flight smoke once on terminal handoff, or age existing puffs on the aftermath clock with births disabled. Require no flight pool visible after the last lifetime plus the 0.1 s guard, ordinary menu pause preserving the plume, crash fire continuing independently and restart leaving no stale puffs. Keep the simulation tick frozen.

### R7-08 · The hidden Ugly Stick keeps animating all five control linkages

After [the handoff to a separate wreck](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/director.gd#L346-L350), [every frame](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L1704-L1711) still drives the hidden aircraft. The [held pose condition](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L4081-L4088) explicitly excludes crashes, so the [existing control cache](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L3955-L3965) and [root cache](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L4063-L4078) cannot help. The [aircraft adapter](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/airplane.gd#L418-L433) reaches the [linkage solver](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/aircraft/ugly_stik_controls.gd#L99-L164).

In both Ugly Stick runs of `wreck.gd`, the solver replaced its result array on **480 of 480** post-impact calls, each covering five mechanisms. The copied wreck was visible and the original was hidden. With one frozen pose, the two presentation methods cost 75–137 µs per call across four run medians. Enabling their existing held path cost 6–9.4 µs. Each run used 41 batches of 32 calls. The checkpoint and all sampled source and wreck transforms matched after each run.

Extend the existing cache in GDScript after the director has captured the final pose. Keep [the one-time pose copy](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/crash/wreck.gd#L275-L282), camera and wreck updates intact. Pass when unchanged post-impact frames trigger zero new solves after priming, moving controls still respond immediately in flight and restart restores the correct pose. Native code would still do redundant work.

## Rotorcraft and airships

### R7-09 · Cache the helicopter HUD’s eight controller prompts

With a controller connected, the [visible flight HUD](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/helicopter_main.gd#L434-L452) rebuilds four lines of help every time it formats the instruments. The [prompt builder](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/helicopter_main.gd#L633-L648) resolves [defaults, overrides and auxiliary conflicts](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/input/controller_actions.gd#L167-L199) and formats eight translated labels. Hiding the HUD already works. Sixteen hidden presentations produced **zero** prompt builds.

In `heli.gd`, a synthetic gamepad used the stock Mode 2 profile. The median cost of updating the HUD with changing altitude fell from **487 to 43 µs** across seven alternating batches of 150 calls. The warmed cache eliminated all 1,050 rebuilds. Keyboard alone took 41 µs. A fresh process measured 816 versus 63 µs for the same gamepad comparison, with identical build counts. A separate check of the entire `_present(0)` call with the simulation paused and HUD visible took 789 versus 215 µs across seven batches of 60. These headless script measurements overlap. The [pause menu hides the HUD](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/app_root.gd#L4096-L4098).

Keep a GDScript cache of the help string alone. The probe compared a deep profile snapshot, device name and locale. Six comparisons against uncached HUD text passed after changes to bindings, glyphs, device, language, recorder text and a hidden edit followed by [reveal](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/helicopter_main.gd#L623-L628). Also invalidate on translation reload and reconnect. Verify the first visible frame after remapping while the instruments keep updating. C++ would still repeat the same resolution and translation work.

### R7-10 · Precompute the ION R5’s four blur discs before flight

The [quad activity](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/vehicles/multirotor/multirotor_scene.gd#L247-L255) builds all [four blur observers](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/vehicles/multirotor/multirotor_visual.gd#L82-L89) synchronously. Each [rasterizes its blade geometry](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/propeller_blur.gd#L125-L167) and [constructs a disc mesh](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/propeller_blur.gd#L461-L496). That covers 6,336 blade triangles and four 36 × 240 grids. This affects entry into flight. [Home](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/ui/home_vehicle_preview.gd#L47-L54) disables blur and a [pad restart](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/vehicles/multirotor/multirotor_scene.gd#L983-L1028) retains the visual.

In `quad.gd`, seven alternating warm builds gave these median times. The probe held the stock GLB in memory, prepared the reusable data before timing and included a GLB hash check in both reuse paths. It excludes cold file loading and decoding of a future packaged resource.

| Construction path | First median | Repeat median |
| --- | ---: | ---: |
| Current flight visual | 126.96 ms | 123.76 ms |
| Rebind four prepared profiles | 42.01 ms | 40.66 ms |
| Rebind profiles and reuse disc meshes | 11.08 ms | 10.51 ms |
| Blur disabled, electronics still powered | 0.50 ms | 0.45 ms |

Extend the [helicopter’s verified profile approach](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/rotor/heli_rotor_blur.gd#L52-L76) with prebuilt disc geometry and GDScript binding. This removes static work from launch without a native runtime kernel. All four measured radii differed and even the two positive-spin coverage arrays differed. Keep one record per rotor, fresh fade materials and independent damage state. Fall back to measurement on a source, import, algorithm or binding mismatch.

Seven states matched on visible mesh array bytes, transforms, shadow flags, selected active material properties and blur fractions, including mixed speeds, a held phase, breakage and restoration. Before shipping, compare cold packaged starts, verify stale-data fallback and inspect the transition on screen.

### R7-11 · Update the blimp’s moving lights once per lit frame

The [flight loop](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/vehicles/airship/airship_scene.gd#L812-L819) calls [pose](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/vehicles/airship/airship_visual.gd#L133-L147) and then [lighting](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/vehicles/airship/airship_visual.gd#L234-L249). Both follow the same moving parts. On the stock night kit, each [pass](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/world/aircraft_lights.gd#L833-L865) visits 14 children with follow bindings. The [existing visibility check](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/vehicles/airship/airship_visual.gd#L309-L313) already skips the dark kit.

With a moving dorsal rudder at 21:00 and −12° sun elevation, `blimp.gd` counted **4,200 versus 2,100 passes** in seven paired batches of 300 updates. Median combined pose and lighting cost fell from 80.8 to 58.8 µs. A repeat measured 74.8 versus 55.7 µs. Noon produced zero passes on both paths, with medians of 34.1 and 32.7 µs.

Use a GDScript option to defer following only when a configured flight lighting update immediately follows. Keep the later pass after mode selection and before rig effects, including the first frame at dusk. Preserve [standalone pose callers](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/tests/test_airship_presentation.gd#L353-L364). Visible kit transforms, child visibility and light state matched across 96 samples spanning four skins, scale changes and day–night transitions. Check preset rigs and reset separately. Removing a duplicate traversal takes priority over porting it to C++.

### R7-12 · Skip hidden HX-700 rotor LED updates

The [stock helicopter](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/helicopter_main.gd#L228-L234) attaches two LED rotors. The [lighting loop](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/rotor/heli_night_lights.gd#L94-L102) hides both in daylight Auto, Nav and Off, then still calculates two transforms and makes [four shader parameter calls per material](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/rotor/heli_night_rotor.gd#L63-L83) across four materials. These are 16 script calls per update. GPU work was unmeasured.

This is a small GDScript fix. After setting each rotor light’s visibility, continue the loop if it is hidden. The first visible update receives absolute shaft phase and current tilt, so it needs no catch-up. Leave the navigation lamps, beacon and body optics alone.

In `led.gd`, seven paired batches of 600 whole-kit calls gave daylight medians of **11.0 versus 5.0 µs**, Nav 11.3 versus 5.3 µs and visible All 10.2 µs on both paths. A repeat measured daylight at 20.1 versus 9.6 µs and All at 20.1 versus 20.0 µs. Eighty transition samples matched on the checked lamp states and visible rotor transforms and uniforms, including 40 lit samples. Verify the first lit frame at dusk and after switching modes, then check the [wreck’s surviving stationary lights](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/rotor/heli_crash_presentation.gd#L72-L81). The measured savings do not warrant a native extension.

## Field lighting and clouds

### R7-13 · Skip projection for field lights the selected tier cannot admit

[World](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/world/world.gd#L1049-L1055) passes the target to [runway markers](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/landscape_upgrade/airfield_lighting.gd#L198-L216). On a cell change or budget refresh the allocator [ranks every powered light](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/landscape_upgrade/airfield_lighting.gd#L289-L316). It [clips the ground patch and projects vertices](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/lighting/scene_light_occupancy.gd#L312-L357) before the [selector rejects ineligible groups](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/lighting/scene_light_selector.gd#L41-L52). All these fixtures and [Club additions](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/landscape_upgrade/club_fixtures.gd#L135-L141) require tier 2 or higher. This affects [managed lighting](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/lighting/scene_light_policy.gd#L41-L54). Legacy uses level zero.

`tiers.gd` moved a target through 32 four-metre cells and three edge or threshold positions with a fixed 1080p camera. A guard before ranking matched **140/140** complete selection records. Essential went from 280 to zero rank calls over 35 updates. Median route time across seven alternating trials went from 7.92 to 4.54 ms. At tier 2, calls fell from 280 to 210 and route time from 6.43 to 5.47 ms. Tiers 3 and 5 both retained 280 calls. Sixty more stationary updates in the same process frame triggered no rankings. Real flight has a [12-frame camera check](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/landscape_upgrade/airfield_lighting.gd#L254-L272) on the higher tiers.

Skip ranking when `group.minimum > ScenePolicy.level`. Keep group validation, pairing, peer occupancy, fallback and denial reporting. Exercise same-cell marker changes, damage, a second view, moving receivers and tier transitions. Defer a C++ clipper until measurements isolate a remaining cost in eligible lights.

### R7-14 · Three more C++ cloud tiles would cover all nine default presets

The [C++ cooker](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/tools/clouds/cook.cpp#L77-L136) already computes both half-float channels in one octave loop. The [runtime loader](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gd#L365-L409) only tries the cooked image for seed 1253 with classic body and sky caching requested. Other eligible seeds use [2048² viewport work](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gd#L454-L475), a [readback, validation, conversion and upload](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gd#L494-L544). Metal already spaces bake starts. This is a cold start or weather-change risk. Ready tiles are reused.

[Layer seeds](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/weather/sky_appearance.gd#L13-L21) depend on the base seed and layer index. The [sky filter](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/atmosphere.gd#L807-L826) and [shadow choice](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/atmosphere.gd#L305-L320) omit high ice decks. `clouds.gd` resolved every installed preset at default seed 1253.

| Preset | Eligible seeds |
| --- | --- |
| Classic | 1253 |
| Clear, Cirrus | None |
| Fair cumulus, Distant storm | 105982 |
| Broken, Overcast | 105982, 210711 |
| Prestorm | 105982, 210711, 315440 |
| Electrical storm | 105982, 315440 |

`cook.py` varied only [the seed constant](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/tools/clouds/cook.cpp#L13-L17) in temporary builds. All four generated tiles survived compressed resource save and reload byte for byte. Seed 1253 matched the shipped image data. All four passed the [16-point validator](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gd#L547-L565) and failed with the next seed. Three additional compressed resources cost **40,401,985 bytes (38.53 MiB)** before final packaging. Each resident RG16F tile is 16 MiB without mipmaps. Keep the existing four-slot limit.

With copies of the stock image converted to candidate readback formats before timing, the median CPU conversion alone to RGH took **3.90 ms from RGBH** or **3.43 ms from RGBAH** over seven calls. Already-RGH was below timer resolution. No GPU readback was timed and the real source format depends on the backend.

Parameterize the cooker and generate a seed-to-resource table with recipe stamps. Load on demand, check format, seed, dimensions, token and sample values, and retain the current fallback for corrupt resources and custom seeds. Measure cold Prestorm and Electrical storm on each target before accepting the package cost. Require zero bake viewports for validated preset hits. Compare readback, decompression, upload and worst frame separately using the [existing rendered probe](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/research/performance/cloud_shadow_readback_probe.gd#L17-L54) plus stage timers. If readbacks remain significant for custom seeds, test reusing the first three of the [shader’s five octaves](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gdshader#L13-L25) for green as the cooker does. Inspect compiled shader work before assuming duplicate evaluation.

### R7-15 · A waiting sky can stay on analytic noise after a ready tile loses its owner

[Unbinding](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gd#L332-L355) retires abandoned pending work. A ready tile stays warm. [Admission can reclaim it](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gd#L419-L428), yet the [retry guard](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gd#L430-L439) returns while the dictionary still has four entries. A waiting consumer can keep using [analytic relief samples](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_shadow_map.gdshaderinc#L54-L85) even when one retained tile is unreferenced. Each [eligible relief evaluation](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/render/cloud_relief.gdshaderinc#L7-L15) has three density samples.

`slots.gd` bound Prestorm at 1253 and Broken at 1254 on two live materials. The second material’s last seed, 210712, waited for capacity. Changing the first to Broken left 315440 unreferenced. After ten more first-material refreshes and diagnostics the waiter still said `capacity`. Reapplying the waiter admitted it immediately. With a pending donor it was admitted on the first change. The ready state uses synthetic validator samples. This proves a two-owner cache defect. Its frequency in normal single-sky flights is unknown.

After the complete batch rebind, give queued owners one bounded admission pass whenever an entry becomes reclaimable. Preserve shared references and token cancellation. Test ready, failed, pending, freed and still-shared donors, with no fifth tile, no churn of retained seeds and no need for the waiting material to refresh itself.

## Native fireflies

[Main installs the effect](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L1393-L1399) when the native class is available and the aircraft and options permit it. [Presentation](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/main.gd#L4154-L4160) passes simulation time to the [renderer](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/scenery/ambient/fireflies.gd#L225-L271). The calculations below target this new path. The headless editor lacked the extension. I compiled the actual C++ population separately and verified that the [engine patch has the identical header](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/tools/graphics/raytracing/check_firefly_header.py#L13-L44).

### R7-16 · Reject dark flashes before computing C++ flight paths

The [population loop](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/research/native-kernel/src/ambient_fireflies.hpp#L208-L225) computes each qualifying male’s [patrol position](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/research/native-kernel/src/ambient_fireflies.hpp#L135-L156) with trigonometry before [emit rejects a weak pulse](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/research/native-kernel/src/ambient_fireflies.hpp#L162-L169). It also checks the previous call for female replies. Under the [current constants](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/research/native-kernel/src/ambient_fireflies.hpp#L115-L133) that reply must finish by 0.15 + 2.0 + 0.2 + 0.25 = **2.60 s** from the nominal call. The next nominal period is at least 5.4 s.

`compare.py` generates a local C++ variant that omits the previous event and tests the existing 0.003 strength gate before movement. At seed 2063, count, activity and every output value agreed over **72,000 input frames** across 8 and 48 synthetic sites. Half exercised changing weather, eye position and reduced flashes. In nine alternating blocks of 6,000 dusk evaluations per variant, median time per call went from **1.35 to 0.62 µs** at eight sites and **11.00 to 4.65 µs** at 48. A repeat measured 2.54 to 1.19 and 11.12 to 4.94 µs respectively. These timings omit engine binding, light updates and rendering.

Keep the gate inside the existing native kernel. Guard the timing inequality in a test if the biological parameters change. Apply the timing correction below independently and regenerate the engine patch. Avoid adding another extension for this saving.

### R7-17 · A negative timing offset can cut off the start of a flash

The [event index](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/research/native-kernel/src/ambient_fireflies.hpp#L118-L132) uses nominal phase and period. Jitter can move onset up to 150 ms earlier, while the loop checks the current and previous nominal events. In that gap, the next event can already have a positive [pulse](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/research/native-kernel/src/ambient_fireflies.hpp#L94-L100).

`flash.cpp` used one edge site at (10, 0, 10), radius 2.5 m, seed 2063, solar elevation −6° and wind 0.6 m/s. At tick **32,896 + 0.25** the next event had begun at 137.025020 s. Its strength was **0.122675** and it passed the active-bout filter. Production emitted zero rows. A separate variant checking the next male event produced one row with that strength. It keeps female replies on the current event. The benchmark above excludes this behavior change.

Limit lookahead to the jitter window. Check the last frame before onset, the nominal boundary, skipped calls and duplicate replies. Validate fixed and interpolated times, the reduced-flashes setting and both native integrations. This is a continuity defect. Its screen visibility depends on exposure and distance.

### R7-18 · The habitat survey can nearly double its per-batch sample target

[Setup](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/scenery/ambient/fireflies.gd#L82-L103) runs a one-time survey. Its [3,000-instance target](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/scenery/ambient/fireflies.gd#L42-L47) uses [integer division for stride](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/scenery/ambient/fireflies.gd#L154-L171). At 5,999 instances the loop reads 5,999 transforms. At 6,000 it reads 3,000. At 6,001 it reads 3,001. `survey.gd` checked all three and the boundaries around 3,000.

**Low priority for stock Club.** The High fixture showed 57 sampled batches, 4,905 reads in total and at most 673 in one batch. No stock overrun reproduced. The headless renderer cannot establish the real habitat layout. Use the counts only.

For dense batches use `n = min(count, 3000)` and, when n is positive, sample index `floor(i × count / n)` for i from zero through n − 1. This preserves all small batches and caps reads. Compare the deterministic chosen sites, quota distribution and exclusions on a rendered field. Avoid a second scene traversal in C++.

## Round 7 validation

Three independent reviews covered Workshop and Creator, fixed-wing damage and effects, and rotorcraft and airships. I checked their evidence, the managed field lights, cloud cache and native fireflies. The three reviews began at `07cbecdc`. I replayed the probes at `79b4c082` after the code changed. The source links in this round point to that newer revision. The Workshop, damage and rotorcraft sections give the first revision’s timings. The native worker test and this table use the newer revision.

| Replayed cost at 79b4c082 | Baseline | Experimental path or control |
| --- | ---: | ---: |
| Warm saved-thumbnail switch, median of 20 | 392.48 ms | 0.32 ms repeating the current selection. A known-key lookup took 8 µs. Neither is a replacement implementation. |
| Compact hidden aircraft change, median of 12 | 768.26 ms | 81.5 µs repeating the current ID. Deferral still needs a reveal test. |
| Four Ugly Stick scuff contacts, median of 41 | 7.29 ms | 3.14 ms with one candidate snapshot. Two marks matched. |
| Extra 300 EP initial scuff preparation | 1,338 ms | Four forced rebuilds ranged from 431 to 622 ms. Full director setup in a separate process took 486 ms. |
| Helicopter gamepad HUD, median batch mean | 723.6 µs | 58.0 µs with the string cache, six text checks passed. |
| ION R5 warm visual build | 215.69 ms | 65.34 ms with profiles, 20.57 ms with profiles and discs. |
| Lit blimp pose plus lighting | 94.4 µs | 65.6 µs. Noon remained at zero follow passes. |

A separate end-to-end replay of the embedded kit on the same revision measured 210.64 ms for a thumbnail switch and 431.67 ms for the compact setter. The helicopter HUD went from 646 to 48 µs, four scuff contacts from 3.98 to 1.70 ms, and the ION R5 from 118.07 to 10.79 ms with both prepared resources.

The menu retest retained 338 visible Home mesh nodes under Creator and all 60 stationary Off redraw requests. Both post-impact Ugly Stick runs repeated 480 hidden linkage solves, with matching checkpoints and sampled transforms on the held path. All 80 rotor LED checks matched. Shared-host timings changed materially across runs. Use the paired work counts and output comparisons to decide what to prototype.

Linux x86-64, Godot `4.8.beta2.official.cafc17a19` editor, Dummy audio, separate profiles, reference flight physics, reused import cache and GCC 14.2. The initial run passed 34 relevant repository scripts. On the newer snapshot 12 further repository scripts passed across companions, weather, balloon admission, display, fireflies and RT lighting. The transfer script explicitly skipped its unavailable extension. Native balloon motion, transfer and firefly tests passed as separate executables. The three cloud cooker tests passed. The replay runner completed all 14 Godot probes and both C++ comparisons. No GPU, packaged engine or pixel captures were available.

**Hardware gate.** Repeat one change at a time on the RTX 3090 and 5900X, the M1 and the Intel integrated GPU using supported renderers. Record renderer, resolution, scale, cap, VSync, adapter, clock, camera and weather. Compare five paired 60-second flights after warm-up, and cold launches separately. Record CPU and GPU p50, p95 and p99 in ms, frames over 16.67 and 33.33 ms, actual viewport passes, memory and first correct image after a switch. Compare screenshots at transitions and simulation checkpoints. Keep changes that improve the targeted measure beyond run-to-run variation and preserve control behavior. Never sum overlapping method times or convert these tests into promised FPS.

## Round 6

**Round 6 · Graphics performance · 13 December 2026** · Reviewed [main at 07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/commit/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) · [Release priorities](#current-release-order) · [Round 5](#round-5) · [Rounds 1 to 4](#rounds-1-to-4)

**Start with the pilot view.** When the sun sits above the frame, the afterimage overlay can stay active across the entire display with zero visible contribution. At the same time, a moving windsock behind the pilot can keep requesting its own shadow texture. Test those two changes separately on the same Club flight. Both can preserve the view and help aircraft beyond a single model.

**The first native C++ work belongs in the ground vehicles.** One truck spends time sampling its suspension on every moving frame. Both tested trucks rebuild body geometry on an impact. On the MT8, a changed damage state took 14.57 ms in a controlled CPU test, almost the entire 16.67 ms budget for a 60 Hz frame. That figure measures one isolated method. The C++ experiments below establish output parity on the sampled inputs. The cost of integration and GPU work remains open.

This pass adds **18 performance findings** to 94 earlier review entries. They include costs, measurement limitations and policy choices. None is a measured hardware FPS gain. The earlier [companion launch blocker](#what-changed-in-the-six-new-commits) and [save integrity findings](#save-integrity) retain their release priority. Only this report changed.

[Measurement and pacing](#measurement-and-pacing) · [Native work and aircraft](#native-work-and-aircraft) · [Screen effects and ray tracing](#screen-effects-and-ray-tracing) · [Scenery and shadows](#scenery-and-shadows) · [Hardware validation](#hardware-validation) · [Runnable experiments](#graphics-replay-kit)

## Graphics work in priority order

The order reflects how often a player sees the cost, the evidence available and the risk of changing the image. A stage can contain several independent commits. Keep each switch independently measurable.

| Order | Work | Why here | Evidence required to keep it |
| --- | --- | --- | --- |
| 0 | Correct the measuring tools and establish a baseline. R6-01 | Counting viewports can itself change measured frame time. | Same set through attach, detach and re-entry. Record a run with all optional samplers off. |
| 1 | Suppress unused passes. Start with R6-10 and R6-15, then R6-11, R6-12, R6-09 and R6-02. | Small changes at the point of submission can avoid full-screen work, shadow masks and trail geometry. | Draw and fragment counts fall only on the invisible cases. Preserve first-visible-frame behavior and all edge controls. |
| 2 | Implement one batched C++ rig sampler, then the damage kernel. R6-06 and R6-07 | Strongest measured recurring CPU opportunity and largest measured isolated spike in this pass. | Match corrected poses, positions and normals. Measure the complete call including engine writes and impact-frame p99. |
| 3 | Index the lake and trim work outside visible bounds. R6-16, R6-18, R6-17 and R6-14 | Reduces geometry or shader work. Start with exact reconstruction of the water surface. | Verify the geometry digest, shoreline and low-angle sky. Compare actual GPU work after depth and culling. |
| 4 | Correct resolution decisions on slow and capped displays. R6-03 and R6-04 | The most overloaded cases can fail to enter a trial. A matching cap can prevent recovery. | A sustained slowdown triggers a reversible trial. Single stalls and focus changes remain excluded. |
| 5 | Resolve the conditional costs in Full RT, the Extra 300 and skyline generation. R6-13, R6-08 and R6-05 | These affect specific modes, occasional frames or the initial view. | Measure the intended mode directly. Preserve shadow ownership, material invalidation and the eye-dependent skyline. |

### How to read the evidence

The three independent reviews covered shader execution and ray tracing, geometry and scene visibility, and native vehicle presentation. I checked the frame controllers, the measurement path, the magnifier and the skyline. The [replay kit](#graphics-replay-kit) includes the experiments and three standalone C++ comparisons.

Linux x86-64, Godot `4.8.beta2.official.cafc17a19`, headless with Dummy audio, isolated profiles, GCC 14.2 and a shared CPU. The flight used the reference physics backend. The audit checkout reused the previous import cache. Counts refer to the named functions, controller requests or source arrays. A headless viewport can request a draw without rasterizing it. The RT fixture supplies engine responses. No physical GPU, packaged native build or screen capture was available. The reported medians are from individual runs and vary with host load. Do not add them together or convert them to FPS.

## Measurement and pacing

### R6-01 · The render profiler traverses the flight scene on every measured sample

The [debug render command](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/debug/debug_bridge.gd#L2500-L2522) requests a series of samples. [Each measured sample](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/debug/render_probe.gd#L120-L130) calls [a script traversal](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/debug/render_probe.gd#L83-L91) that materializes child lists down the whole tree. [The comparison tool](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/debug/render_probe.gd#L498-L511) calls the same sampler. This affects profiling sessions. Normal gameplay does not pay this traversal through this path.

At Club on High, the pilot fixture had 1,153 descendants, including 11 subsidiary viewports. Five alternating blocks per strategy used 40 warm-up calls and 200 timed calls each. Every block produced the same update-mode checksum. Timings include enumeration and reading the modes. Timing readbacks were excluded.

| Method | Range of block medians | Range of block p95s |
| --- | ---: | ---: |
| Current stack traversal | 292–300 µs | 343–397 µs |
| Built-in typed search | 186–192 µs | 238–280 µs |
| Snapshot of tracked viewports | 1 µs | 2 µs |

Seed the registry once, listen for both additions and removals, and keep it scoped to the sampled tree. The [calibration collector](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/auto_calibration.gd#L251-L270) already demonstrates part of this approach. The prototype matched membership after adding, removing, reattaching and freeing a viewport. Also test nested viewports, moving subtrees and destruction of the owner. Keep [lease release](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/debug/render_probe.gd#L48-L72) intact. This is a GDScript fix. The smaller enumeration budget improves confidence in comparisons.

### R6-02 · The magnifier requests continuous redraws during a menu hold

The inset [defaults to off](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/camera/camera_settings.gd#L26). The [menu hold](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/screen_stack.gd#L90-L99) pauses the [simulation](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/flight_session.gd#L1977-L1988). Main still [updates the pose](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1689-L1695) and [calls the inset](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L4095-L4099). Its [2× MSAA viewport](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/camera/magnifier.gd#L61-L73) requests [continuous updates](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/camera/magnifier.gd#L212-L216) whenever shown.

At 1920 × 1080 with the stock Ugly Stik in pilot view, a controlled menu hold at tick zero gave **120 → 0 → 120** continuous-update states in three 120-call blocks with the inset on, off and back on. The inset measured 238 × 238. The aircraft root and inset camera transforms never changed. Applying the profiler's [subviewport switch](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/debug/render_probe.gd#L368-L372) held initially and failed its ownership check after one call to Main. The [profiler correctly flags this override](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/debug/render_probe.gd#L524-L541). Such a run cannot price the inset.

Keep the last texture during a stable hold. Update once when the image changes, including zoom, pose, resize, a lighting preview or dynamic effects. Resume before presenting the first live frame. Preserve [RT ownership while the inset remains visible](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L4102-L4115). Test this with a dedicated inset switch and draw counters. This adds evidence to R1-31. The GPU cost remains unmeasured.

### R6-03 · The slowdown filters can discard every slow frame

The [Home budget](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/home_render_budget.gd#L112-L123) and [Compatibility flight controller](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/flight_compatibility_resolution.gd#L132-L154) both reject intervals above the greater of 100 ms and four target intervals. That protects the window against isolated stalls. Sustained overload can leave it empty.

| Controller and input | Last accepted constant interval | First rejected constant interval |
| --- | --- | --- |
| Home, 60 Hz, 271 calls, 100% scale | 100,000 µs triggered an 85% trial | 100,001 µs kept 100% with zero accepted intervals |
| Compatibility flight, 30 FPS, 140 consecutive draws, 75% scale | 133,333 µs triggered a 67% trial | 133,334 µs kept 75% with zero accepted intervals |

The test injected time through the real controllers. The [lightweight GPU policy](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/auto_graphics_policy.gd#L228-L239) can select this flight path. The completed-GPU-frame controller is separate. Blindly admitting long intervals could degrade the image during loading. Add a separate counter for consecutive, comparable long intervals in a focused, drawable session. Require forward progress and a stable view. Test one lower step and retain the [measured-gain rollback](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/flight_compatibility_resolution.gd#L157-L170). Include 150 ms steady frames, irregular compilation stalls, long pauses and CPU-only slowdowns.

### R6-04 · A cap equal to the target can strand a lower scale

**Policy choice.** A 30 FPS cap is [allowed](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L27-L34) with a target of 30. The Compatibility controller [accepts equality](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/flight_compatibility_resolution.gd#L99-L107), then [requires three fast windows](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/flight_compatibility_resolution.gd#L171-L179) below [80% of the target interval](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/flight_compatibility_resolution.gd#L11-L15) before trying a higher scale. That requires a p75 under 26.67 ms. A perfectly paced 30 FPS cap produces 33.33 ms.

After 180 draws at 40 ms, the flight tried 67%. It kept the trial after 150 capped draws at 33,333 µs. Another 2,400 draws at that interval produced zero fast windows. A separate uncapped control returned to 75% at 26 ms and remained at 67% at 27 ms. These synthetic timings show a limit of interval evidence. They cannot establish how much GPU capacity was actually available.

Keep the cap. Offer a rare one-step recovery trial only after a long stable period and roll back on a new miss. Reuse the existing cooldown. If quality must stay conservative, report that the cap prevents a headroom estimate. Test 30/30 and 60/60 with VSync both ways, plus a deliberately saturated control. Never override a newer viewport owner.

## Native work and aircraft

### R6-05 · A native skyline kernel needs a scheduling change to help the first view

[The default landscape](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/options.gd#L4-L9) [attaches solar glare](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/world/world.gd#L441-L447). The [pilot path](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/sun_glare.gd#L237-L254) allocates [600 samples per update](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/sun_glare.gd#L29-L32) to build the skyline. [The current worker](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/sun/skyline.gd#L61-L88) already avoids waiting on an unfinished batch during normal stepping. It uses a constant horizon until the bins are ready.

At the stock Club eye (0, 1.7, 0) on High, the [mesh jobs](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/sun/skyline.gd#L217-L242) contained 504,169 vertices and 157,716 sampled triangles across 81 jobs. The mesh portion alone requires at least **1,104 planning calls**, or 18.4 s at a steady 60 calls per second. Joining after each batch confirmed exactly 1,104 batches and produced the same bins. The normal caller does not block between steps. A faster worker alone cannot beat that cap. MultiMesh buffers were excluded from the arithmetic replay because the dummy renderer does not retain their contents reliably.

Replaying [the vertex and triangle math](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/sun/skyline.gd#L284-L355) synchronously in script in chunks of up to 256 samples took a median **334.0 ms** across five warmed full sweeps. A standalone C++ sweep of the same captured inputs took **16.3 ms** across ten warmed repetitions and matched all 720 output bins. Neither value is a per-frame cost. Both exclude scene capture, and the C++ replay also excludes scheduling and the script bridge.

First try a validated profile for immutable scenery at the exact pilot eye, using [the existing profile shortcut](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/sun/skyline.gd#L183-L194). Include geometry, transform, visibility and detail in the key. For changing geometry, feed packed arrays to a cancellable native worker. Bound main-thread planning time and publish a complete matching generation. Retain the current fallback for changed eyes. Check time until a valid skyline, frame p99 and teardown latency during a field switch. Never run the full sweep synchronously in a draw callback.

### R6-06 · Batch Monster Car 2 suspension sampling in C++

The [ground render loop](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L810-L826) draws the [optional nitro truck](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/vehicle_catalog.gd#L4-L14) every frame. [Binding already shares identical tracks](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/monster_car_2_model.gd#L440-L469). The remaining 59 samplers [decode and blend 12 floats per contributing corner](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/monster_car_2_model.gd#L472-L513) before [205 mesh assignments, 36 wheel writes and two engine writes](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/monster_car_2_model.gd#L399-L436).

Across 17 warmed batches of 96 synthetic moving poses on the shipped rig, median draw cost was **716 µs per pose**. Sampling alone took 495 µs and averaged 1,656 float decodes. Bypassing sampling while retaining the writes took 159 µs with stale poses. Skipping identical complete draws took 5.7 µs on a frozen input, including the first draw. Motion defeats that shortcut.

Bind validated bake offsets, axes and corrections once. Pass four clamped travels and mapped steering in one call, return 59 ordered transforms and retain scene writes in Godot. Standalone C++ took **2.81 µs** for the math and matched all 67,968 corrected float components bit for bit. Measure the integrated bridge separately. Cache only unchanged sampler inputs so wheels and crank keep spinning. Verify [wheel centers, steering and independent spin](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_rcv_nitro_visual.gd#L46-L129), travel saturation and clutch phase.

### R6-07 · Move body deformation and normal rebuilding off the impact frame’s script path

[Hull impacts](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/physics/ground_vehicle/vehicle_damage.gd#L149-L164) change the [damage state read during drawing](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L830-L835). The [signature check](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_damage_view.gd#L105-L134) already handles unchanged bodies cheaply. Alternating front damage between 0.10 and 0.15 exposed a **conditional hitch** in [vertex deformation and face normals](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_damage_view.gd#L162-L249). Medians cover 15 changed calls per imported body.

| Vehicle | Deformable vertices / triangles | Unchanged | Changed | Rebuild with deformation bypassed | Standalone C++ math |
|---|---:|---:|---:|---:|---:|
| Bisonte MT8 | 10,107 / 7,532 | 7.6 µs | 14.57 ms | 0.33 ms | 0.42 ms |
| Monster Car 2 | 4,349 / 5,524 | 6.7 µs | 6.75 ms | 0.12 ms | 0.19 ms |

Bind private rest arrays, indices and damage bases once. Submit five damage fractions per changed signature and return packed positions and normals for all affected surfaces. Keep mesh installation and bumper updates on the main thread. C++ reproduced all **72,280 position and normal pairs** across five states including mixed, maximum and zero damage. Native timings exclude transfer and mesh installation. Compare impact-frame tails on hardware, verify the 14 mm cap and [source, glass, material and repair invariants](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_rcv_damage.gd#L423-L507).

### R6-08 · Spread the Extra 300 Electric’s material checks across frames

The [Extra’s flight shell](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/airplane.gd#L230-L244) checks [every covered material](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/aircraft_flight_shell.gd#L578-L586) on entry and [every 120th eligible call while active](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/aircraft_flight_shell.gd#L463-L493). In 3,720 consecutive distant-view calls with Balanced detail, the 3,689 ordinary calls took a median **8 µs**. The 31 checks took **268 µs** each across 251 meshes and 261 surfaces. Near-to-far transitions separately cost 203 µs over 51 trials.

Keep full validation on activation. While active, check two or three meshes per call in a rolling 120-call sweep. In isolation the same comparisons took a median 2 µs per slice versus 148 µs for a full pass. Every mesh was visited once per sweep over 35 sweeps. Replacing materials at indices 0, 125 and 250 triggered each expected rejection. This redistributes work and changes detection order. Keep immediate visibility and exit signals, then test [repaint, hidden parts and re-entry](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_aircraft_flight_shell.gd#L206-L257) with inset zoom. A native boundary has little value here.

### R6-09 · Skip ribbon geometry once distance fade reaches zero

With [custom aircraft lighting](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L3828-L3843), the [closer main or inset view](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lighting/lighting_vfx.gd#L233-L278) controls trail births. At zero fade, existing samples still reach [segment orientation math before rejection](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lighting/lighting_vfx.gd#L1077-L1116). A High profile with two 480-tick trails and 45 segments per side took a median 217 µs per paired update at full fade, including 27 µs to [write both buffers](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lighting/lighting_vfx.gd#L1510-L1526) when measured separately. At zero fade the same history still cost **122 µs**.

A script guard around the segment loop reduced that last case to **16.6 µs** over 13 warmed batches of 120 calls. Keep expiry, head state and empty bounds publication intact. A 155-step fade-out, return and expiry replay matched samples, head state, transforms, colors, bounds and counts for both pools. Test camera cuts across 120 m with the inset active and verify grant recovery. Consider a single packed C++ pass over both live trails only if visible geometry still dominates on hardware.

## Screen effects and ray tracing

### R6-10 · The pilot’s afterimage can cover the screen while every patch lies outside it

[Glare defaults to full strength](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/options.gd#L4-L23). The [pilot view](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/camera/camera_rig.gd#L344-L351) accumulates exposure across a wider angle than the camera sees. [The display test](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/sun_glare.gd#L290-L314) checks patch strength and forward direction but ignores the projected footprint. [The full-screen shader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/sun/sun_afterimage.gdshader#L9-L37) checks eight slots, skips empty ones and takes one unconditional mipmapped screen sample per pixel.

With the [stock 45° sun and 50° vertical field of view](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/spec.gd#L35-L59), I aimed a level camera along the sun’s azimuth. All 60 headless updates after initialization kept the 1920 × 1080 rectangle visible. At one second the single patch had opacity 0.941, vertical coordinate −0.5723 and radius 0.02145 screen heights. The nearest edge was 26.68 radii away. Even the maximum weight underflows to zero in FP32. That leaves **2,073,600 potential screen samples per draw** with no visible result.

Keep exposure history in GDScript. Hide the layer when every active patch is more than four radii from the viewport, using the shader’s aspect correction and radius floor. At four radii the weight is bounded by `exp(−128)`. Pitching up 19° left the center outside but only 1.07 radii from the edge. Keep that case visible. Check zoom, overlapping patches and the screen copy shared with other effects.

### R6-11 · Off-screen lens ghosts can still fill a complete frame

[The controller](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/sun_glare.gd#L180-L195) enables a second pass for lens cameras whenever the wider veil can reach the view. [The vertex shader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/sun_glare.gdshader#L63-L90) bounds the five ghosts along a segment. [The fragment shader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/sun_glare.gdshader#L203-L228) fades every ghost to exactly zero once the light is 10% beyond any edge.

In a 1920 × 1080 lens test with a 60° vertical field of view, a source projected to screen coordinates (1.5, −0.5) still enabled both meshes. The segment bounds clamped to the entire viewport. Every disc weight is multiplied by zero. [The nine depth lookups](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/landscape_upgrade/sun_glare.gdshader#L138-L155) already skip this off-screen case.

Collapse the secondary quad in the vertex shader when the projection is invalid or the shared edge fade is zero. Keep the primary veil intact. Check each edge, camera changes and mirrored views. At (1.05, −0.05) the fade was still 0.104, so culling at the viewport edge would remove real light. Verify fragment counts and output on both renderers.

### R6-12 · Light rain can keep a fully discarded lens film active

[Interactive flight](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L345-L370) enables [rain by default](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/lens_settings.gd#L15-L31). In [Building Storm](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/rain_model.gd#L24-L33), the 1.6 mm/h rate stays below 2.5 even at [peak modulation](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/rain_model.gd#L82-L90). At 30 m/s forward camera speed the [wetness target](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/lens_stack.gd#L854-L869) is 0.25 × 0.4 = 0.10. [Visibility starts above 0.002](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/lens_stack.gd#L1017-L1024). The [bead input](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/lens_film.gdshader#L137-L190) is at most twice wetness and first contributes above 0.30.

With the light behind an FPV camera and all other film channels idle, Medium, High and Ultra each kept the film visible for **540 of 540 updates** after a one-second warm-up at 60 Hz. The source evaluates the first bead test for every fragment and reaches [discard](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/lens_film.gdshader#L217-L225) without sampling the blur. Low disabled wetness. A stationary control reached 0.25.

Use one GDScript eligibility check for the [uniform writes](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/lens_stack.gd#L885-L908) and visibility. Skip a wetness-only film below 0.15 when [the current glint](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lens/lens_stack.gd#L588-L602) is absent. Keep warm-up, independent drops, streaks, impact effects and the halo when turning toward the light. Compare a speed sweep through the cutoff. Drops can still require the screen copy.

### R6-13 · Full ray tracing keeps polling disabled projected shadows

This affects [Full with engine-owned casters](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/settings.gd#L106-L119) under Native shadows. [Engines without scene queries fall back to aircraft shadows](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/settings.gd#L137-L153). [Native disables field projectors](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/shadow_field_policy.gd#L55-L89). The [controller still polls their sources](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/controller.gd#L1656-L1701) on [active pre-draw callbacks](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/controller.gd#L835-L840). It includes [six windsock proxies in the Club test](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/controller.gd#L1802-L1811) that the [engine scene deliberately leaves unmarked](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/engine_scene.gd#L446-L457). [Patch 0011 clears the traced flag on removal](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/tools/graphics/raytracing/patches/0011-openrc-rt-engine-shadow-ownership.patch#L423-L432). These sources cannot finish confirmation, keeping the [240-frame burst](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/controller.gd#L267-L286) active.

I ran the stock Club field at High detail with the Ugly Stik, mocked engine availability and treated every marked instance as traced. In three fresh controller runs of 240 active callbacks each, Native → Auto → Native produced **2,400 → 544 → 2,400** [individual ownership queries](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/controller.gd#L1704-L1727). Native issued one aircraft and nine field queries per callback, including 582 calls for unmarked instances across the run. Auto settled after eight callbacks. Native settled on callback 240. Both issued two calls on callback 241. These counts exclude the separate health check. Actual render-thread wait time requires the patched engine.

Keep the aircraft check. When the [applied policy](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/controller.gd#L1499-L1517) disables projections, skip field polling and report field cues settled to [capture](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L4181-L4190). Reset confirmation on re-enable. This GDScript change would remove 2,160 field calls in the Native case. If remaining waits matter, batch the [single-instance C++ getter](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/tools/graphics/raytracing/patches/0011-openrc-rt-engine-shadow-ownership.patch#L507-L511) into one ordered query. Trace pre-draw time and verify cue handover, single failed responses and aircraft shadow continuity through switches.

### R6-14 · Cloud noise runs where horizon fade already guarantees zero opacity

[Building Storm](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/data/sky/weather_presets.json#L131-L141) supplied three nonzero clustered decks in all four scene-detail tests. Their [shape codes](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/weather/sky_appearance.gd#L41-L69) were 0, 0 and 4. The [layer loop](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/sky.gdshader#L216-L263) skips transparent material. It computes density before applying the horizon fade. For `0 < EYEDIR.y ≤ 0.03` all three decks have exactly zero alpha. In the [default shader source](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/cloud_shader_variants.gd#L9-L28), that is **18 value-noise evaluations per affected sky pixel** for density alone, from [five octaves and one cluster per deck](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/cloud_field.gdshaderinc#L39-L79). [Relief](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/sky.gdshader#L273-L282) already skips this band.

At 1920 × 1080 with [6° vertical zoom](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/spec.gd#L79-L81), 3° upward pitch and zero roll, 595,560 pixel-center rays fall in that band before scene occlusion. Terrain can hide much of it. This is a projection bound. Measure visible sky coverage, compiled instructions and GPU time on the same camera path.

In the shader, determine each shape’s fade before density and reuse the existing zero-alpha branch, including its rounding step. Keep the 0.005 threshold for low stratus. [Classic](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/sky.gdshader#L285-L313) needs separate 0.03 body and 0.02 cirrus tests. [Low](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/scene_detail.gd#L27-L35) already omits Classic cirrus. Compare horizon sweeps, light occlusion and cubemap output at each threshold.

## Scenery and shadows

### R6-15 · Stop refreshing a windsock shadow that no view can use

With [Low projected shadows](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/auto_graphics_policy.gd#L41-L43) and steady 8 m/s wind, the stock windsock requested **120 updates to its 512 × 512 mask in 120 ticks** at 1/60 s each. Looking north from the pilot station put every corner of the receiver behind the eye for all 120 ticks. Turning toward it gave the same count. Invoking `suppress_sources([sock])` directly, as the [ray tracing controller](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ray_tracing/controller.gd#L1730-L1741) does at handoff, still gave 120 with zero receiver layers. Shadows Off and a frozen clock each gave zero. These are [redraw requests](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/projected_shadow.gd#L595-L611). A GPU capture must establish how many ran.

[Suppression clears only the layers](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/field_projected_shadows.gd#L93-L112). [Flutter invalidates the mask](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/windsock_projected_shadow.gd#L48-L77) even then. Suspend requests while suppressed, retain the current pose and refresh once on handback. For camera culling, first test the projected footprint plus blur against every active view, including reflections. Require zero unused requests and an up-to-date shadow on the first visible frame after a fast pan, gust or handback.

### R6-16 · Index the water mesh without changing the waves

The [lake builder](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lake/lake_terrain.gd#L146-L188) repeats every triangle corner. A Club Field probe on Low built an indexed mesh by merging corners with identical positions, normals and both sets of UV coordinates. **57,024 vertex records became 9,813 plus 57,024 indices.** Serialized CPU arrays fell from 2,281,036 to 620,696 bytes. Bounds matched and expanding the indices reproduced the original SHA-256 across all 19,008 triangles in order.

Index once in the procedural builder, regenerate the [validated bake](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lake/lake_terrain.gd#L207-L244) and count indices in [triangle diagnostics](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lake/lake_terrain.gd#L93-L97). Preserve the [shore fade in UV2](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lake/water.gdshader#L126-L134). Compare vertex invocations and GPU time during the same shoreline pass. Expect unchanged surface count, wave phase and foam edges.

### R6-17 · Cut the lake basin to the bank before shading it

The [rectangular basin](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lake/lake_terrain.gd#L100-L130) covers 7,296.75 m². The [bank shader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lake/bank.gdshader#L22-L35) tests 20 polygon edges and [discards outside pixels](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lake/bank.gdshader#L108-L116). Intersecting its 25,944 triangles with the stock bank polygon found **7,438 wholly outside, 17,745 inside and 761 crossing**. The clipped footprint matched the polygon’s 5,099 m² within 0.001 m². This measures ground area, independent of screen coverage.

Bake the clipped basin, interpolate heights, normals and UVs at cuts, and keep the mask fallback for failed custom cuts. Simple ground also left photo grass enabled and turf strength at 1 on the [bank](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/lake/bank.gdshader#L54-L82). Apply the [adjoining ground’s detail gate](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ground.gdshader#L326-L329) to those two weights. Check for cracks and color seams during low passes in both settings, retain wet soil and depth cues, and verify [area and winding](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_lake_world.gd#L224-L233).

### R6-18 · Cull grass batches after the last blade fades

On Low with meadow off, Club Field built 38 near-grass clumps in three batches, totaling 12,441 source triangles. With `--scenery=off`, the [fallback](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/field.gd#L369-L384) built **4,516 clumps in four batches**, totaling 31,612 triangles. This comparison covers grass alone. The [shader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/near_grass.gdshader#L33-L51) collapses each clump at 30 m. The [batches](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/near_grass.gd#L251-L273) have no distance cutoff.

Set each batch’s visibility end to 30 m plus its farthest root’s distance from the bounds center and 0.1 m clearance. A distance-only model using those limits (50.53–51.08 m) preserved every nonzero clump across 7,623 sampled eye positions. At 60 m overhead, distance-eligible instances fell from 4,516 to zero before frustum testing. Verify the fade under wind and rapid camera reversals, then check actual submissions on integrated graphics.

## Hardware validation

**What repeated.** I reran the experiments together with clean profiles. The native comparisons again matched every tested output. The values below show how much timing varied across two runs. Each number is a median for the named scope. The script and native boundaries differ.

| Work unit | Initial run | Kit replay | What the number excludes |
| --- | ---: | ---: | --- |
| Monster Car 2 script sampling, moving pose | 495 µs | 388 µs | Mesh assignments and wheels |
| Equivalent corrected C++ transforms | 2.81 µs | 2.70 µs | Godot calls and uploads |
| MT8 changed damage, script update | 14.57 ms | 12.20 ms | Hardware drawing |
| MT8 C++ positions and normals | 0.42 ms | 0.26 ms | Transfer, mesh construction and upload |
| Extra 300 material check frame | 268 µs | 193 µs | Rendering the aircraft |
| Faded pair of trails, original → guarded | 122 → 16.6 µs | 147 → 11.1 µs | GPU drawing |

**Native boundary.** Start with an immutable render binding per model revision. Validate input lengths, finite values and asset identity on entry. Use a single packed call per active rig or changed body. Reuse private output storage, keep the current GDScript path available as the reference, and preserve the existing visuals on failure. An asynchronous result must carry its vehicle generation and input revision. Drop late work after a restart, repair or swap. Only the main thread publishes scene changes. These tests give no reason to alter the simulation tick or physics state.

**Run one A/B comparison per change.** Keep the build, driver, weather seed, flight inputs, view path, content, resolution and settings fixed. Use separate cold-start and warmed runs. Alternate baseline and candidate order across at least five pairs. Disable frame generation and adaptive scale when isolating rendering cost. Restore user settings in a second test. For the resolution tests specifically, exercise the real cap and VSync combinations.

| Machine | First route | Capture and decision |
| --- | --- | --- |
| Intel integrated graphics | Compatibility, 1080p output, lightweight settings, Club flight and low lake pass | Measure time outside the shadow view, shoreline turns and FPV rain. Check 33.33 ms misses and the image on re-entry. |
| Apple M1, 8 GB | Supported shipping renderer, same flight at matched internal size, then ordinary Retina settings | Capture GPU passes, memory pressure and frame tails after heat stabilizes. Record the actual backend and scale on each run. |
| RTX 3090 with Ryzen 9 5900X | 1080p CPU comparison, then 4K GPU comparison. Repeat Full RT only on a supported patched build. | Separate rig cost, impacts, render-thread waits and full-screen effects. Track 16.67 ms and 8.33 ms misses. Compare RT policy switches in both directions. |

Use [the existing frame sampler](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/frame_samples.gd#L77-L110) on a supported fixed-wing route. For example, append `--frametimes=/absolute/output/club.json --warmup=10 --t=60` to the project's user arguments and repeat to a new path with `--frame-diagnostics`. Capture visual references separately. [Wall intervals and engine deltas](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/frame_samples.gd#L598-L618) are distinct. Report p50, p95, p99, missed-budget share, real-time simulation progress, actual internal dimensions, frame IDs and the [observer's polling time](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L4290-L4306). For truck impacts, align samples by damage revision and compare the affected frame and its neighbors separately. A long run can hide rare hitches even at p99.

Use a GPU timeline and a frame capture on the target renderer to confirm pass presence, fragment and vertex counts, shared screen copies, and time in subsidiary views. The [root timer](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/frame_diagnostics.gd#L122-L135) cannot price every auxiliary view. Keep a change when the intended work actually disappears or its cost falls beyond repeated baseline variation, the target frame metric improves, and image and input checks pass. A change that only saves memory should be recorded as such. A lower draw-request count alone does not close the FPS question.

### Controls that passed

All 23 named repository suites exited successfully on this revision. They provide regression coverage for the work below. The custom probes tested additional boundaries. In particular, [isolated frame stalls](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_flight_compatibility_resolution.gd#L48-L59) must remain excluded and the existing [skyline controls](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_sun_skyline.gd#L1-L20) must still pass after any native conversion.

| Group | Scripts under `app/tests/`, with `test_` prefix and `.gd` suffix omitted |
| --- | --- |
| Measurement | `render_probe`, `frame_samples`, `frame_diagnostics`, `auto_calibration` |
| Frame pacing | `home_render_budget`, `home_idle_frame_cap`, `flight_compatibility_resolution`, `flight_resolution_policy`, `activity_dynamic_resolution` |
| Views and weather | `camera_magnifier`, `rt_magnifier_hold`, `sun_skyline`, `sun_optics`, `lens_effects`, `cloud_shader_variants` |
| Geometry and vehicles | `render_low_end_costs`, `lake_geometry_bake`, `lake_surface`, `lighting_vfx_lod`, `lighting_frame_rates`, `aircraft_flight_shell`, `rcv_damage`, `rcv_nitro_visual` |

**Earlier evidence.** R1-14 covered a rolling aircraft shadow. R6-15 isolates an independent field projector. R6-14 narrows the cloud question in R1-19. R6-02 and R6-13 add evidence on the inset and shadow handoff for R1-31. Their hardware costs remain open. The earlier history below retains its original revisions and verdicts. [Jump to the graphics replay kit](#graphics-replay-kit).

## Round 5

**Round 5 · 13 December 2026** · Tested [main at 07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/commit/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) · [Changes since the previous audit](https://github.com/bultodepapas/OpenRCsimulator/compare/cf96238a9d9afb250fcde4867e59e952ec1f3464...07cbecdc7e269ed7c1dcccd781448ae8af24b5a6)

**Hold the release.** The companion launch failure still reproduces. The highest-priority new finding is that Settings can confirm a save after writing less than half the file. On the next launch the volume returned to 100% and two accessibility choices disappeared without a warning.

This pass adds **19 verified findings**, including one regression isolated to the latest balloon route check. A separate importer limit needs a product decision. The [75 earlier entries](#disposition-of-the-earlier-findings) retain their original verdicts and evidence. A new finding means it was first documented in this pass. Only R5-04 has a demonstrated change from working to failing between these two revisions.

[Save integrity](#save-integrity) · [Club balloon](#club-balloon) · [History and repair estimates](#history-and-repair-estimates) · [Fields and imports](#fields-and-imports) · [Race rules and feedback](#race-rules-and-feedback) · [Executable probes](#round-5-reproduction) · [Earlier report](#rounds-1-to-4)

## Current release order

Use this order for the next build. It incorporates the earlier work that still blocks release. The priority labels below are engineering recommendations. No fixes have been committed with this report.

| Order | Owner and priority | What to change | Evidence to require before closing |
| --- | --- | --- | --- |
| 1 | Flight and AI · blocker | Resolve [R4-01](#why-companion-flights-fail-again) on the final Main script, including the mountain shower and balloon changes. | Pass the four positive suites, the negative mutation test and a real Home launch. Retain the existing refusal behavior for unknown code. |
| 2 | Persistence and Settings · P1 | Protect settings from incomplete writes and stale snapshots. Respect the update preference during profile contention. Fix expired Keep and the D-pad route in the same validation cycle. | R5-01–03 and R3-01–04, R3-12. Reopen actual files after a fault. No false success, unexpected update request or rollback of an unrelated edit. |
| 3 | Progress and economy · P1 | Preserve interrupted attempts correctly during deletion and finish pending archive writes before resetting. Repair the ordering of crash and flight records. | R5-05–08. Read the saved history in a second process. Check a second aircraft and both deletion scopes. The displayed best must never fall on impact. |
| 4 | Field and scenery · P1 for blocked starts and stale content | Qualify the two paved Mustang starts, invalidate stale panorama previews and restore a usable balloon route. | R5-09, R5-11 and R5-04. Exercise all 45 aircraft and calibration pairings, reopen the installed image revision and pass the real Club inventory check. |
| 5 | Conditions, rendering and training · P2 | Continue the previous camera, wind, daylight, ray-tracing and lesson work. Add the Green paradise surface check. | R3-05–10, R3-13–17, R1-21–23, R2-11 and R5-10. Verify UI, disk and actual flight state together. |
| 6 | Racing and content compatibility · P2 | Restore scoring state with the vehicle and derive every race label from the current attempt. Finish ZIP and filename compatibility. | R5-12–19. Use uninterrupted runs as controls. Compare saved awards, record keys, next-gate indications and installation digests. |

**Three patterns explain much of the rework.** Settings and accident reports acknowledge changes before confirming the final write. Aircraft history and jump scoring store related information in different places and restore only part of it. Import and race screens keep a derived result after the selected content changes. First fix the individual cases. Then reuse a verified file writer, a consistent history snapshot and explicit invalidation when the source revision or scoring key changes.

### What changed in the six new commits

The range changed 90 files, 47 under `app/`. I reran the paths below at `07cbecdc`. The earlier discussion of file hashes and menu counts applies to its own snapshot.

| Earlier finding | Observation at 07cbecdc | Current disposition |
| --- | --- | --- |
| R4-01 · Companion launch | The Club flight with one companion and seed 101 still failed at Fly. Two normal manifest checks failed. Of 16 source entries, only [Main](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1389-L1402) differs. The [required digest](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/data/ai/companions/behavior-manifest.json#L18) still starts with `41df5aa6`. The new actual digest is `b414a2a2b3160c1a5e4531f2087e83525e71f0d7c525075061a29d6132d2ca08`. | Still blocked. Requalify on the actual release tree. |
| R3-01, R3-03 · Controller navigation | The same 24-layout sweep reached 22 of 204 Tab positions. The [isolated focus changes](#two-small-settings-experiments) still reached 204 of 204. | Open in production. A reachable control can still be clipped. |
| R3-09–11 · Time and site | Explicit Legacy daylight still saved `night_dark`. The [quick cycle](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/world/conditions.gd#L65-L70) now takes ten presses including Northern winter noon. It still replaced the custom site. | The old nine-press recipe is obsolete. The daylight defect remains. |
| R3-12 · Expired Keep | The [current handler](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/settings_screen.gd#L1573-L1586) still goes from the pending-draw test to saving. The isolated deadline guard again allowed −1 ms, rejected 0 and +1 ms, and preserved volume 0.45 in the draft. | Still a proposed fix. |

The checked-in display preference suite passed 257 checks, advanced graphics passed 188, and world sky passed 39. The time-of-day UI and habitat suites passed. The additional economy run passed 183 assertions across 13 fixed-wing aircraft. The cases below exercise additional failure paths.

## Save integrity

### R5-01 · Keep can report success after a partial file write

**Player impact.** Open Sound and lower master volume from 35% to 25%. Select Keep. The screen said “Settings saved.” and cleared its dirty flag in every row below. On two runs the next launch loaded full volume and disabled reduced motion and opaque panels.

| Regular-file write limit in the save process | File after Keep | Master on reopen | Frame cap and text size | Recovery message |
| --- | ---: | ---: | --- | --- |
| Unlimited control | 1,103 bytes | 25% | 30 FPS, 175% | None needed |
| 495 bytes, ending before the accessibility section | 495 bytes | 100% | 30 FPS, 175% | None. The partial file parsed successfully. |
| 768 bytes, ending inside a section | 768 bytes | 100% | Uncapped, 100% | Parse failure. Only the truncated data survived in the recovery file. |

This was an isolated Linux short-write test. The old file existed before the limit was applied. [The writer](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L518-L537) assembles the new configuration and [saves directly to the live path](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L570-L585). [The store](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L189-L204) and [Keep](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/settings_screen.gd#L1573-L1596) trust the returned success, then [announce the save](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/settings_screen.gd#L1615-L1621). In a separate control, a 768-byte cap caused the ordinary flight preference writer to return error 16 and preserve all 1,814 original bytes.

**Fix.** Write a sibling candidate. Close it, reopen it and compare the complete serialized bytes against the intended content before publishing. Parsing alone misses the 495-byte case. Preserve the previous accepted file until replacement is verified. Reuse the [verified publication pattern](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences_file.gd#L162-L218) with display-specific validation. A failed Keep must leave the edit pending and the last working settings intact.

### R5-02 · A busy profile can override an automatic update opt-out

Save Spanish, the Extra 300 and automatic update checks off. Open Home while another writer holds the profile lock. [A failed lock attempt](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences.gd#L97-L106) returns defaults, including [automatic checks on](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences.gd#L41-L50). [Home startup](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_root.gd#L3575-L3582) treats that fallback as the current choice. With a fresh cache, the [checker](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/update_checker.gd#L56-L68) requested the release list.

| Startup against the same saved bytes | Loaded profile | Automatic requests | Update card |
| --- | --- | ---: | --- |
| Before the lock | Spanish, Extra 300 | 0 | Hidden |
| Lock held during startup | English, Ugly Stik, read-only | 1 | Visible |
| Fresh startup after release | Spanish, Extra 300 | 0 | Hidden |

The only endpoint was the repository's [loopback server](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/fake_releases.gd#L18-L44). The profile hash never changed. This is an update-check issue. The test did not observe a telemetry upload.

**Recovery matters too.** Releasing the lock after startup did not restore the loaded profile. A subsequent save still returned error 10. A separate process exited after acquiring the lock. Two later loads stayed read-only until the isolated fixture released its own abandoned lock. The [lock code](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences_file.gd#L87-L111) deliberately protects unknown owners. Preserve that protection.

**Fix.** Distinguish an unreadable profile from a first launch. Suppress automatic requests until a trusted preference has loaded. Retry transient contention, offer explicit recovery for an abandoned lock, and preserve the last saved file. Repeat all three startups with opt-out and opt-in profiles. Test manual Check now separately.

### R5-03 · A later save can silently undo an unrelated edit

Two readers loaded the same file before either saved. The first changed Spanish to French. A fresh read confirmed French. The other selected the Ugly Stik and saved successfully, returning the language to Spanish. Two display stores showed the same pattern. Saving 125% text succeeded, then changing volume to 65% from the older store silently restored 175% text.

The [general settings writer](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences.gd#L357-L387) serializes a full snapshot and [publishes it under a lock](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/preferences_file.gd#L150-L174). It does not compare the revision the reader originally loaded. [Display settings](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_state/display_preferences.gd#L518-L542) also accept the stale snapshot. These were deterministic interleaved store operations with a shared path. No simultaneous write or file corruption was needed.

**Fix.** Compare the last-read revision while holding the write lock. Merge disjoint changes into the latest accepted state or require a reload on conflict. Verify both save orders, conflicting edits to one field and protection of future-schema files.

## Club balloon

### R5-04 · The latest route check rejects the stock Club field

**Regressed at [07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/commit/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6).** The [stock test](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_ambient_balloon.gd#L12-L21) stops at “Stock Club corridor obstructed”. The headless process then reached the harness timeout at 160 seconds. The assertion is the failure. The timeout is a consequence of never reaching the script's exit.

[Flight startup](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1206-L1212) builds the obstacle inventory. [The new route check](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/scenery/ambient/balloon_route.gd#L9-L20) rejects any overlapping object taller than 20 m in a rectangle extending from 375 to 665 m north and ±506 m east. [Installation](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/scenery/ambient_sky.gd#L84-L96) clears the balloon flag when that returns false. An otherwise eligible balloon-only request then has no feature left to install.

| Control | Inventory | Result |
| --- | --- | --- |
| Previous revision `cf96238a` | Same 6,214 entries, identity `f6b5825b…` | Clear. The stock balloon test passed. |
| Current revision `07cbecdc` | Same identity | Blocked. Exactly 17 tree crowns failed the new predicate. Tallest 24.924 m. |
| Current inventory with only the previous predicate | All 6,214 entries | Clear. The old predicate also matches the parent of `07cbecdc`. |
| Current predicate with those 17 entries omitted in memory | Diagnostic copy only | Clear. |

The standalone [native motion test](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/research/native-kernel/ambient_balloon_test.cpp#L11-L32) compiled with GCC and passed. It checks transport and motion. The stock Club obstacle list is examined separately in Godot. This distinguishes a scene admission failure from an animation or GPU timing problem.

**Fix.** Reconcile the [native flight envelope](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/research/native-kernel/src/ambient_balloon.hpp#L129-L140) and its [height limits](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/research/native-kernel/src/ambient_balloon.hpp#L169-L176) with the actual trees. Route around an obstruction or reject only the affected paths after proving clearance along the entire swept volume. Keep the trees and conservative margins. Preserve the obstructed-edge fixture and add the real inventory to CI with an explicit failure exit. Confirm calm and permitted wind cases on a packaged native build.

## History and repair estimates

### R5-05 · A crash can lower a pilot’s personal best

Land, take off again without restarting and crash on the second flight. I fed the statistics service controlled samples at 240 Hz for a 60-second flight with a full stop followed by 70 seconds aloft. The [Statistics screen](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/statistics_screen.gd#L502-L519) went from **best 2 min** to **best 1 min** on impact. After reopening, lifetime airborne time was still 130 seconds, but the best run was only 70. A second full stop and an ordinary exit each preserved 130.

The [detector](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/detector.gd#L514-L521) emits the crash before it closes the flight. The [run calculation](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/reducer.gd#L252-L293) processed the crash at sequence 4, clearing the first 60 seconds before adding the second flight at sequence 5. Count the time up to impact before breaking the run. This case should reopen with a 130-second best, zero current seconds and one crash. A standalone ground crash should still break the run.

### R5-06 · Restart can label an unsaved repair estimate as archived

After an Ugly Stik crash, I saved the **USD 60.00** DIY estimate, blocked the temporary archive file with a directory, selected **Include shop labor** and immediately pressed **Restart flight**. The card offered “View archived accident report” for the **USD 78.75** revision. No save warning appeared. I restored write access, ran another update and closed the recorders. A fresh reader still loaded USD 60.00. With the path writable throughout, the same steps reopened USD 78.75.

[Archive](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/economy/incident.gd#L1688-L1695) ignores the final write result. [Restart](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L3467-L3472) displays the in-memory copy and [clears the failure state](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/economy/incident.gd#L225-L230). Return the save result, label a failed revision as unsaved and keep it available for retry. After a successful retry, the card and disk should agree on USD 78.75.

### R5-07 · Aircraft history deletion leaves interrupted lessons on disk

Start Landing Practice, restart before the simulator registers a flight and end the new attempt at Ready. In Statistics, select the Ugly Stik (listed as “Ugly Stick”) and confirm **Delete this aircraft’s history**. The preview listed one restart. The operation reported completion and the visible count fell to zero. After reopening, both interrupted attempts were still present in the saved session, including field, setup, configuration hash, weather, outcome and tick. Deleting all pilot history removed both.

[Early lesson results](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/service.gd#L246-L265) live in session metadata. [Aircraft deletion](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/store.gd#L224-L249) only processes the records list, and [deletion verification](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/store.gd#L616-L638) checks that same list. Include matching attempts in the preview and remove them from every session before publishing the surviving history. Verify after reopening that unrelated aircraft retain their attempts and that a new lesson can still be saved.

### R5-08 · Leaving without saving can block both history deletion options

I blocked the temporary snapshot file after a 1.25-second save. When End flight failed, I chose **Leave without saving** and restored write access. Back at Home, the statistics service reported zero active flights. Both deletion buttons were enabled, but the store refused both because it still considered the flight active. A separate service test advanced the flight to 1.65 seconds before the failure and confirmed the visible record reverted to 1.25 seconds. Retrying the original save or closing normally and reopening allowed deletion.

[Discard](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/service.gd#L599-L610) closes a copy in memory. The [management check](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/service.gd#L789-L791) accepts it, while the [store checks the older snapshot](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/statistics/store.gd#L214-L220). Before deletion, reconcile the saved checkpoint as interrupted without restoring the discarded interval. Both deletion scopes should work immediately once storage recovers, with the active-flight safeguard intact.

## Fields and imports

### R5-09 · The P-51D cannot start on either paved Phoenix runway

**Impact.** The importer offers a calibrated launch to the P-51D Mustang. Both paved calibrations leave the session unable to fly. The [aircraft check](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/home.gd#L2057-L2058) checks gear capability, [Home forces a runway start](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/app_root.gd#L1763-L1767), and [the field selects its contact table](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1174-L1180). At reset, the [idle pose solve](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/flight_session.gd#L5081-L5088) fails and [startup rejects the session](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/main.gd#L1368-L1377).

**Reproduce.** For each [calibration](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix/calibrations.json#L3-L20), create a fresh reference `FlightSession`, set up `p51d-mustang-120`, install its field and [specified surface table](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_library.gd#L113-L118), use default calm weather, set `START_RUNWAY` and call `reset()`. Airfield and Carrier returned `numerical_unresolved` with scaled residuals of 0.00044025 and 0.00033649. Both failures repeated at full fuel and at 75%, 50% and 25% fill. With full fuel, each succeeded when only the contact table changed to the default turf table. All three turf calibrations and Club also succeeded. Across nine selectable runway airplanes and five calibrations, these were the only two failures in 45 cases. This exercised the session directly, without proprietary photographs or a rendered launch.

**Fix and test.** Check whether the Mustang can physically hold idle on the paved profile. Until qualified, explain the affected pairing before launch and keep preview available. Preserve the solver tolerance. Expand the [single-airplane calibration test](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/tests/test_phoenix_flight_calibrations.gd#L21-L39) to reset every offered combination and assert a flyable session or an explicit restriction.

### R5-10 · Green paradise changes wheel resistance without a matching ground material

**Impact.** The wheel model treats a 100 × 12 m strip as maintained turf within long grass. The ground material does not mark that transition. [Green paradise builds only rough grass](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/green_paradise/landscape.gd#L18-L48). The [field data](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/green_paradise/field.json#L61-L88) still defines a runway, and [flight installs all the contact rectangles](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/flight_session.gd#L2074-L2102).

**Reproduce.** Build Green paradise through the landscape catalog and pass the same loaded field to `FlightSession.set_field()`. The sole mesh was `rough`. Its material left both surface counts unset, so the [shader defaults](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ground.gdshader#L68-L92) stayed at zero. Query [wheel contact](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/physics/ground_contact.gd#L398-L406) at 15 m north, 0 m east and then 22 m north, 0 m east. The rolling multiplier changed from 2.5 to 7.5 and the lateral friction multiplier from 0.8 to 0.7. The same switch occurred between 50.00 and 50.01 m east at 15 m north. The probe measured coefficients only.

**Fix and test.** If Green paradise should remain uninterrupted grass, retain its logical runway for placement and give the strip the surrounding grass contacts. If the strip is intentional, [configure the material from the same rectangles](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/render/ground.gd#L182-L200). Test both sides of all four edges and preserve the airborne start.

### R5-11 · Rescanning a panorama can install the previous images

**Reproduce.** Open Import scenery, choose a folder and preview a site. Replace its six JPEG panels in place, keeping the descriptor and filenames. Choose the same folder again, then press Install preview. With six red 64 × 64 panels replaced by green ones, the row stayed selected and the installed revision was still `b95325a2…`. A fresh read produced `8a1e64e0…`. Scanning a second folder left the first preview installable even with no selected row.

**Cause and impact.** The [scan result](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/landscape_import.gd#L278-L285) replaces the source rows. [Matching metadata selects the row](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/landscape_import.gd#L164-L190) without decoding the files again. [Install uses the old preview](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/ui/landscape_import.gd#L203-L204). A player updating a field can save the obsolete image set after explicitly refreshing it.

**Fix and test.** Invalidate source selections on a successful rescan and require a fresh preview before enabling Install. Preserve the previous selection on cancellation. Test an unchanged descriptor with changed panels, a different folder, cancellation, and a reload of the installed revision.

### R5-12 · A streamed ZIP64 lists the field but fails when opened

**Reproduce.** Write one working descriptor and its six JPEGs with Python `zipfile.ZipFile`, DEFLATE and `open(name, "w", force_zip64=True)` to a non-seekable output. Choose the ZIP, then select the listed site. OpenRC reported that the scenery descriptor could not be read. Python verified every checksum and extracted identical bytes. The same content worked with a seekable ZIP64 writer and with both ZIP32 writers.

**Cause and impact.** [Discovery lists the entry before reading it](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L92-L110). The [ZIP64 reader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_zip64.gd#L105-L113) reads at most 16 trailer bytes and compares both sizes as 32-bit integers. This writer uses a 24-byte signed data descriptor with two 64-bit sizes. A player must unpack or repackage a valid collection to preview it.

**Fix and test.** Retain each member's ZIP64 size format, read the matching descriptor width and preserve boundary, size and checksum validation. Cover signed and unsigned descriptors plus all four writer combinations above.

### R5-13 · Accented panel names fail after Unicode normalization changes

**Reproduce.** Reference `Café_0.jpg` through `Café_5.jpg` in a Windows-1252 descriptor. Store the files first with precomposed é, then with e followed by U+0301. Both the folder and the ZIP imported the first form as revision `08246e5446…`. Both reported missing or ambiguous panels for the second form. The image bytes and descriptor were identical. This was reproduced on Linux with both filename encodings.

**Cause and impact.** The [descriptor reader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L382-L395) produces a precomposed character. The [index and lookup](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L292-L315) normalize case and separators only. Copying a field between tools that store accents differently can make all six files appear missing.

**Fix and test.** Normalize both lookup keys to the same Unicode form, retain the exact original paths for reads and refuse ambiguous matches. Test loose files, ZIP members, mixed case and two distinct files that collapse to one key.

### Decision · Which panel size limit should the importer enforce?

A six-panel folder of uncompressed 4096 × 4096 RGB24 DDS files was discovered correctly. Each file was 50,331,776 bytes. [The decoder](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_images.gd#L22-L38) produced a 1024 × 1024 image directly, yet [preview preparation](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_library.gd#L37-L45) refused panel 1. A 2048 × 2048 set with the same format and names succeeded. The [preview limit](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_library.gd#L6-L9) is 64 MiB, but [the source reader](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L138-L147) caps every read at [32 MiB](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/landscapes/phoenix_source.gd#L8-L11). The smaller limit may be deliberate. Use one effective limit throughout the import path and show the player the affected filename, its size and the permitted size. Test loose and archived panels on both sides of that limit.

## Race rules and feedback

The MT8 jump and the three-lap race used real scenes with scripted inputs. The gate and medal boundary tests used controlled samples. The guidance check used dot counts, marker state and calculated origins. Visual assessment in a rendered scene remains open.

### R5-14 · A saved truck jump loses its score on restore

Drive the MT8 from **Circuit · Ramps**, release the throttle at takeoff and save in the air or just after touchdown. [Restore](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L1125-L1136) calls the [reset routine](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L1298-L1308), which clears both the takeoff time and the pending award. The [event history survives](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/ground_vehicle/session.gd#L978-L983), but the [landing observer](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L1339-L1350) needs those fields to finish scoring.

In a scripted run the wheels left at tick 330 and touched down at 442. An uninterrupted drive and a restore at tick 280 both earned **0.47 s** at tick 562. Restoring at 375 or 486 left the best at zero. All four runs were valid and reached byte-identical vehicle states.

Rebuild the current jump or the remaining [120-tick settling period](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/ground/ground_scene.gd#L601-L621) from the restored events. Repeat all four runs, then check that a bounce cancels the pending award and a completed award never fires twice.

### R5-15 · Switching crash rules shows the other category’s best

Finish **Practice oval 1** with graded crashes, restart on the pad and switch to strict crashes. The [record key includes the impact model](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/multirotor/session.gd#L733-L738). The [course refresh](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_scene.gd#L1673-L1696) skips the [record lookup](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_scene.gd#L1718-L1728) when the gate layout stays the same.

A scripted three-lap finish credited 18 gates in 65.221723 s. Strict mode had no saved entry, yet its pause menu showed **Best 1:05.22**. Switching to Tower sprint and back showed **No finish yet** for that same strict record key.

Refresh the record display whenever the active record key changes. Retest both directions with different best times in each category and with one category empty.

### R5-16 · A new course can announce a finish before the first start

After the oval finish, restarting and choosing **Tower sprint** left the ready menu showing **FIRST FINISH!** alongside **No finish yet**. The session was idle at tick zero. Starting a new countdown cleared the old title.

[Flight reset](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L1208-L1220) retains the last result. The [menu](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L868-L874) appends its title until a [subsequent start](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L1075-L1085) clears it. Clear the previous attempt on a successful pad reset and check the current attempt before displaying a deferred result. Verify that pausing immediately after a finish still shows the result and that restarting or changing courses clears it.

### R5-17 · A slow pass far outside a gate triggers a missed-gate warning

On approach to gate 1, crossing its extended plane well to one side can trigger **“Gate not counted: fly straight through it”**. A controlled 240 Hz crossing 15 m from the center of the 3 m opening returned [outside](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/race/gate_crossing.gd#L66-L72). At 0.5 m/s perpendicular to the plane, the [director](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/race/race_director.gd#L285-L295) changed that to unresolved, [incremented the counter](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/race/race_director.gd#L311-L319) and triggered the [notice](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_scene.gd#L1757-L1770). At 2 m/s the same miss stayed silent. Neither scored.

Preserve a definite outside classification on qualified paths before applying the low-speed check. Repeat both speeds at the offset and at the center. Only the slow center crossing should raise the notice, and only the fast center crossing should advance the gate.

### R5-18 · Race guidance repeats the launch route on flying laps

Cross gate 6 on the oval and turn toward gate 1. The [director](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/sim/race/race_director.gd#L326-L337) advances the lap, but the [scene](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_scene.gd#L1773-L1783) passes only the gate index to the route display. [Gate 1 always starts its dotted path at the pad](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/race_course_visual.gd#L687-L709). On laps two and three that origin is 15.14 m from the usual guidance point just beyond gate 6.

In the scripted run, gate 1 used the same nine dots on all three laps. Gate 2 correctly used a separate 29-dot leg. The [amber following-gate marker](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/race_course_visual.gd#L621-L633) also pointed to gate 1 on the final approach to gate 6, even though crossing it finished the race. Pass the lap count into guidance, use the pad only for launch and suppress the following marker at the final gate. Retest all three laps on both courses.

### R5-19 · The results card can show a medal target met without awarding it

For a close oval finish, the [card](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L439-L453) truncates [times to hundredths](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/multirotor_hud.gd#L917-L920), while [medals use the full time](https://github.com/bultodepapas/OpenRCsimulator/blob/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6/app/vehicles/multirotor/race_records.gd#L165-L182). Controlled results of 63.600 and 63.606 s both displayed **1:03.60**. The first earned bronze. The second displayed that same time as an unmet bronze target. At 63.611 s the display visibly changed to **1:03.61**. The silver target itself displayed **0:39.79** for a 39.800 s cutoff.

Format targets directly from integer tenths. Keep the precise award decision and show the additional precision or the time missed whenever displayed values tie. Test each medal at its cutoff and a few milliseconds either side.

## Round 5 reproduction

**Environment.** Linux x86-64, Godot `4.8.beta2.official.cafc17a19`, headless, Dummy audio, isolated profiles. Flight used the GDScript reference backend. The standalone C++ balloon check ran separately. The second checkout reused the earlier import cache. The route check runs on collision data before the balloon is drawn. Import probes used generated images. This pass makes no claims about packaged native gameplay, GPU costs, final artwork or other operating systems.

**Run the three probes below.** Use a disposable checkout at [07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/commit/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) and an absolute path to the Linux editor. Copy the four files from the expandable section into one empty directory outside the checkout. Run the following from the repository root, replacing the two example paths.

```bash
export GODOT=/absolute/path/to/godot
"$GODOT" --headless --audio-driver Dummy --path app --import
python3 /absolute/path/to/probes/reproduce.py
```

The Python runner gives the probes a temporary home, captures output through a pipe and sets `RLIMIT_FSIZE` only in the two constrained save processes. The 768-byte case deliberately produces a parse error in a disposable profile. The update probe uses the project's loopback fixture.

| Probe | Failing signature at this revision | Expected after repair |
| --- | --- | --- |
| R5-01 | Compare each `KEEP` with its next `REREAD`. The last two say saved and reopen at 1.0. | Both short writes fail visibly and retain the previous 0.35 and accessibility choices. The unlimited control saves 0.25. |
| R5-02 | The three `APP` lines show request counts 0, 1, 0 with unchanged profile bytes. | All three counts are zero under opt-out. |
| R5-04 | The stock inventory rejects 17 tree crowns. `Stock Club clear false` produces exit 1. | An eligible path is clear with the complete inventory. A deliberately obstructed route still fails its negative test. |

The first two probes print observations. The final exit code reflects the route check unless a probe fails to execute.

<details>
<summary>Show the four files for the Linux reproduction</summary>

`reproduce.py`

```python
import os
import re
import resource
import signal
import subprocess
import sys
import tempfile
from pathlib import Path

app = Path("app").resolve()
probes = Path(__file__).resolve().parent
engine = Path(os.environ["GODOT"]).resolve()
assert (app / "project.godot").is_file()
assert engine.is_file()
env = os.environ.copy()

def run(name, action="", limit=None):
    def cap():
        signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
        resource.setrlimit(resource.RLIMIT_FSIZE, (limit, limit))

    env["ACT"] = action
    result = subprocess.run(
        [engine, "--headless", "--audio-driver", "Dummy", "--path", app,
         "--script", probes / (name + ".gd")],
        env=env, cwd=app, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        preexec_fn=cap if limit else None, timeout=120
    )
    output = result.stdout.decode(errors="replace")
    print(name, action, limit, "exit", result.returncode, output, flush=True)
    if "SCRIPT ERROR" in output or result.returncode not in (0, 1):
        raise RuntimeError(name)
    if result.returncode and name != "route_check":
        raise RuntimeError(name)
    return output, result.returncode

with tempfile.TemporaryDirectory() as home:
    for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
        folder = Path(home) / key
        folder.mkdir()
        env[key] = str(folder)
    env["OPENRC_UPDATE_URL"] = ""
    seed, _ = run("liveprefs", "seed")
    boundary = int(re.search(r"BOUNDARY (\d+)", seed)[1])
    path = next(Path(home).rglob("pilot.cfg.display"))
    original = path.read_bytes()
    for size in (None, boundary, 768):
        path.write_bytes(original)
        run("liveprefs", "keep", size)
        run("liveprefs", "read")
    run("locked")
    _, status = run("route_check")
    sys.exit(status)
```

`liveprefs.gd`

```gdscript
extends SceneTree
const P=preload("res://app_state/preferences.gd")
const D=preload("res://app_state/display_preferences.gd")
const Driver=preload("res://tests/ui_driver.gd")
const Settings=preload("res://ui/settings_screen.gd")
const disp="user://pilot.cfg.display"
func _initialize(): go.call_deferred()
func go():
	var act=OS.get_environment("ACT")
	var d=D.new(disp)
	if act=="seed":
		var cfg=d.config.duplicate(true)
		cfg.master_volume=0.35
		cfg.max_fps=30
		cfg.ui_scale=1.75
		cfg.opaque_panels=true
		cfg.reduced_motion=true
		print("seed ",d.save(cfg))
		print("BOUNDARY ",FileAccess.get_file_as_string(disp).find("[accessibility]")," whole=",FileAccess.get_file_as_bytes(disp).size())
	elif act=="keep":
		var ui=Driver.new(self)
		TranslationServer.set_locale("en")
		root.size=Vector2i(1920,1080)
		var s=Settings.new(d,"en")
		root.add_child(s)
		await ui.settle()
		s._category_buttons[2].grab_focus()
		await ui.tap(KEY_ENTER)
		s._master_slider.value=0.25
		await ui.settle()
		print("BEFORE ",s._saved.master_volume," -> ",s._draft.master_volume)
		s._keep_button.grab_focus()
		await ui.tap(KEY_ENTER)
		await ui.settle()
		print("KEEP ",s._status.text," memory=",d.config.master_volume," saved=",s._saved.master_volume," dirty=",s._draft!=s._saved," bytes=",FileAccess.get_file_as_bytes(disp).size())
		s.queue_free()
		await process_frame
	elif act=="read":
		print("REREAD master=",d.config.master_volume," fps=",d.config.max_fps," text=",d.config.ui_scale," reduce=",d.config.reduced_motion," opaque=",d.config.opaque_panels," note=[",d.note,"] kept_bad=",FileAccess.file_exists(disp+".bad"))
	quit()
```

`locked.gd`

```gdscript
extends "res://tests/test_ui_update_notice.gd"
const PF = preload("res://app_state/preferences_file.gd")
func _run() -> void:
	ui = UiDriver.new(self)
	OS.set_environment("OPENRC_UPDATE_URL","")
	root.size=Vector2i(1920,1080)
	var server=FakeReleases.new()
	if not server.start(FileAccess.get_file_as_string(FIXTURE)):
		quit(3)
		return
	var prefs=Preferences.load_from(PREFS)
	prefs.language="es"
	prefs.check_updates=false
	prefs.aircraft="extra-300-electric"
	print("SAVE ",Preferences.save_to(PREFS,prefs,true))
	var digest=FileAccess.get_sha256(PREFS)
	for x in ["free","busy","released"]:
		if x=="busy":print("LOCK ",PF._acquire(PREFS))
		var app=_new_app()
		app.update_state_path=STATE+x
		app.update_running_version="0.1.0-rc6"
		app.update_check_url=server.url()
		var count=server.requests.size()
		root.add_child(app)
		await ui.settle()
		if app.update_checker!=null:await _wait_idle(app,server)
		for i in 8:
			server.poll()
			await process_frame
		print("APP ",x," locale=",app.preferences.language," plane=",app.preferences.aircraft," writable=",app.preferences.writable," updates=",app.preferences.check_updates," checker=",app.update_checker!=null," requests=",server.requests.size()-count," card=",app.home.update_notice!=null and app.home.update_notice.visible," samefile=",digest==FileAccess.get_sha256(PREFS))
		if x=="busy":
			PF._release(PREFS)
			print("AFTER_RELEASE save=",Preferences.save_to(PREFS,app.preferences)," checker=",app.update_checker!=null)
		await ui.close_app(app)
	server.stop()
	quit()
```

`route_check.gd`

```gdscript
extends SceneTree
const Catalog = preload("res://landscapes/catalog.gd")
const Fields = preload("res://data/field_loader.gd")
const Route = preload("res://scenery/ambient/balloon_route.gd")

func _initialize():
    var field = Fields.load_from(Fields.DEFAULT_PATH)
    var result = Catalog.collision_world("club_field", field.field, {})
    if not result.ok:
        quit(2)
        return
    var rejected := []
    var accepted := []
    var highest := 0.0
    var rejected_types := {}
    for item in result.world.proxies:
        if Route.clear({"identity": "test", "proxies": [item]}):
            accepted.append(item)
        else:
            rejected.append(item)
            highest = maxf(highest, -item.bounds_down_min)
            rejected_types[item.kind] = rejected_types.get(item.kind, 0) + 1
    print("Inventory ", result.world.identity, " total ", result.world.proxies.size())
    print("Rejected ", rejected_types, " tallest ", highest)
    print("Clear with rejected entries omitted ", Route.clear({"identity":"test", "proxies":accepted}))
    var clear = Route.clear(result.world)
    print("Stock Club clear ", clear)
    quit(0 if clear else 1)
```

</details>

## Rounds 1 to 4

The 75 entries below preserve the findings, controls and reproduction steps at `cf96238a`. The [current release order](#current-release-order) supersedes the earlier ordering. For the latest companion digest, time cycle and controller checks, see the [six-commit review](#what-changed-in-the-six-new-commits).

**13 December 2026** · Four audits reconciled against [main at cf96238a](https://github.com/bultodepapas/OpenRCsimulator/commit/cf96238a9d9afb250fcde4867e59e952ec1f3464) · Engineering release review

**Hold the release until companion flights start reliably.** On the Club field with one companion, Fly rejects the current scripts and qualification data. Restoring one previously qualified script in a test copy brought back the flight and all four companion suites. The Settings menu is the next priority. It can save a display trial after its deadline and can silently replace newer atmospheric conditions when the pilot asks for a saved wind.

**Keep the repairs that passed.** Radio recovery, FPV record persistence, Creator dimensions, the palette editor, trim rollback, battery warnings and update notices all survived direct tests. The landing lesson now starts and retries in both directions. Its feedback and neutral-stick guidance still need work.

[Previous release order](#previous-release-order) · [Companion evidence](#why-companion-flights-fail-again) · [Settings experiments](#two-small-settings-experiments) · [Test repairs](#two-practice-tests-need-new-navigation) · [Round 1](#round-1) · [Round 2](#round-2) · [Round 3](#round-3) · [Round 4](#round-4) · [Reproduction](#reproduction-and-limits)

## Disposition of the earlier findings

| Round | Fixed | Partial | Open | Regressed | Cleared | Unverified | Decision | Total |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 · Flight and performance | 15 | 4 | 3 | 0 | 1 | 7 | 3 | 33 |
| 2 · Controls and Creator | 9 | 1 | 0 | 0 | 1 | 0 | 0 | 11 |
| 3 · Settings and graphics | 1 | 1 | 14 | 0 | 1 | 0 | 1 | 18 |
| 4 · Workshop, FPV and Home | 12 | 0 | 0 | 1 | 0 | 0 | 0 | 13 |
| **Overall** | 37 | 6 | 17 | 1 | 3 | 7 | 4 | 75 |

The 75 entries include defects, tests, design choices and requests for measurements. **Fixed** means the original failure was addressed in the scope described. **Partial** identifies a specific remaining gap. **Open** means the defect or requested capability remains outstanding. **Regressed** means an intervening repair was subsequently lost. **Cleared** retires a prior interpretation or an unreproduced warning, with the reason recorded. **Unverified** requires different evidence. **Decision** requires a product or engineering choice. Each count refers to a checklist entry.

Two additional findings emerged during retesting. The Practice tests share an outdated assumption about menu order. A reused ray-tracing session can report the previous request after switching Off. Both are discussed below and excluded from the historical counts. The duplicate Round 2 retests are counted only in Round 1.

## Previous release order

| Order | Owner and work | Evidence required to close |
| --- | --- | --- |
| 1 · Release blocker | Flight and AI · R4-01. Qualify the final flight scripts and enforce source identity in CI. Include the changed balloon initialization in review. | Four normal suites pass. Home starts one companion. The retained three-pilot scenario still matches. A deliberately modified copy is refused with a useful reason. |
| 2 · Before the next player build | Settings and input · R3-12, then R3-01–04. Recheck the trial deadline at Keep. Remove the scroll container from the focus path and explicitly link the wrapped Graphics actions. Constrain the help area. | Correct saved mode at −1, 0 and +1 ms and after a stall. Match the 204 reference positions. Then prove that each enabled control can be seen, edited and exited at 720p and 200% in English and Spanish. |
| 3 · Protect the next flight | Conditions and camera · R3-05–10. Restore only the wind fields, carry explicit daylight intent, and capture live zoom before previews. | Compare Home, saved preferences and the actual next flight. Air data must survive a wind recall. Revert and Close must restore live camera state on both aircraft. |
| 4 · Before expanding ray tracing | Rendering · R3-13–17. Give the active session sole responsibility for its marker. Fail safely on storage errors, reset status on reuse and report aircraft-specific eligibility. | Test interrupted startup, write failure, Off → On, both renderer paths and the Extra alongside a control aircraft. Prove who casts the shadow on a real device. |
| 5 · Finish landing practice | Training · R1-21–23 and R2-11. Preserve the working retry. Distinguish short from long landings, show the correct side and give one correction supported by pre-contact samples. | Replay both directions and a held-stick restart. Ask pilots to describe the outcome and retry unaided. |
| 6 · Spend performance effort on measured waits | Simulation and platform · R1-10, R1-12, R1-14, R1-18 and R1-33. Move long checkpoint review off the interactive path. Measure off-camera shadow cost and native dispatch separately. | Compare the same recordings, clocks and camera path in packaged builds. Report p99 frame time, worst pause, active simulation pace, input age and peak memory. |

Repair the two Practice tests and isolate the Forward+ test fixtures with the next CI change. Keep their downstream assertions. Once steps 1–6 pass, prioritize local comparison and safe Workshop launch over public rooms or additional rendering options. The actionable changes use the existing Godot UI, Python checks and native test harness. There is no measured case here for a new engine or a wholesale C++ migration.

## Why companion flights fail again

**Reproduction.** Start with isolated preferences, the Club field and the stock Jensen Das Ugly Stik 60. Enable one companion with seed 101. From a fresh 1920 × 1080 Home, focus Fly and press Enter. The normal launch returns without a flight. Its diagnostic reads `behavior source 'res://main.gd': current source does not match the qualified manifest`. This finding concerns the companion route. Separate solo flight probes entered flight.

**Isolation.** In a disposable copy of the current tree I replaced only `app/main.gd` with its bytes at [6e524f8b](https://github.com/bultodepapas/OpenRCsimulator/commit/6e524f8be2bfb83c30a28c0641244b65553be70d). I kept the current loader, profile, manifest, tests, assets and preference values. The same input reached `FLIGHT companion_active=1`. The four standard suites below ran with normal admission in both copies.

| Probe | Current build | Single-file control |
| --- | --- | --- |
| [Behavior manifest](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_behavior_manifest.gd#L43-L60) | 2 of the first 7 checks failed | 39/39 passed |
| [Club and Stik profiles](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_profiles.gd) | Rejected after the solver identity check passed | 95/95 passed |
| [Session restore](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_restore.gd#L44-L49) | First check failed with the source reason | 36/36 passed |
| [Draft refresh](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_draft_refresh.gd) | Home failed to start on check 2 | 60/60 passed |

These four red suites trace to one rejection. Restoring the older script isolated the trigger. Shipping it would also remove the newer balloon behavior. The experiment says nothing about the flight dynamics of a newly qualified build.

### What changed between the repair and the regression

I recalculated all 16 source digests from each listed Git revision. The profile's manifest digest was correct at every checkpoint. The discrepancy is inside the list of source files to which that manifest refers.

| Checkpoint | Matching source entries | Reading of the diff |
| --- | ---: | --- |
| [964432aa](https://github.com/bultodepapas/OpenRCsimulator/commit/964432aa7093b2d23c1465de69060efd37f82121) → [476f4f8a](https://github.com/bultodepapas/OpenRCsimulator/commit/476f4f8ad3ba98135dc230ff5ac4afc9f470f912) | 16 → 15 | The original Round 4 failure involved Main. |
| [45229b16](https://github.com/bultodepapas/OpenRCsimulator/commit/45229b16919ac8bceb59060559f6601e7db79280) | 14 | This commit changed nine application files, including AppRoot. The two mismatches were Main and AppRoot. |
| [a478949b](https://github.com/bultodepapas/OpenRCsimulator/commit/a478949b251a6ae6e43def39959899ee4642b40c), [783cf960](https://github.com/bultodepapas/OpenRCsimulator/commit/783cf960486ffb0db7f50349c7a4586a5f5f97cc), [36725505](https://github.com/bultodepapas/OpenRCsimulator/commit/367255053b63f01549727ff5b5e1155c72fcc3f2), [6e524f8b](https://github.com/bultodepapas/OpenRCsimulator/commit/6e524f8be2bfb83c30a28c0641244b65553be70d), [94f26a96](https://github.com/bultodepapas/OpenRCsimulator/commit/94f26a966052469a0e39f87ad0b22e6adbed9963) | 16 each | The updated manifest and profile were aligned at all five sample points. |
| [acce36e6](https://github.com/bultodepapas/OpenRCsimulator/commit/acce36e6fbcc904d1f7e6a494f08537a71ce532f) | 15 | Interactive starts gained ambient scenery initialization. Main changed to `d80d6ada7…`. |
| [c7292033](https://github.com/bultodepapas/OpenRCsimulator/commit/c7292033b11ec29487ca1927c943055bec843db2) → [cf96238a](https://github.com/bultodepapas/OpenRCsimulator/commit/cf96238a9d9afb250fcde4867e59e952ec1f3464) | 15 | Main gained the [field-detail dependency](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L14) and [balloon condition](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L1391-L1392). The expected digest stayed unchanged. |

The [manifest](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/data/ai/companions/behavior-manifest.json#L18) requires `41df5aa645ec0628b2cfe2aa94ee6bf69f6168f2932e436b52b8d394504b173d`. [The loader](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ai/companions/profile_loader.gd#L694-L720) normalizes CRLF to LF and hashes each complete file. I measured `cd8689d3b4e9df557f122119b5b34205aa4c4c3f1bb7426e1e38bc3dc51192e5`. The [solver identity check](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/tools/companions/rebind.py#L649-L658) can return successfully while this separate condition fails.

**Repair and acceptance.** Review the two ambient changes on the intended release tree. Run the qualified companion scenario and compare the retained trajectories, commands and outcomes for that exact tree. If accepted, regenerate the manifest and its profile reference together. Preserve the refusal path. Require normal admission on every candidate merge that touches any listed source, plus a separate intentionally changed-source job. An eight-check run with `OPENRC_BEHAVIOR_EXPECT_REFUSAL=1` proves rejection only. Require all four normal suites, one active companion through Home and a three-companion restore and replay before closing R4-01.

### Quick identity check

Run from the repository root with Python 3.9 or newer. This read-only check follows the current digest convention. The game loader remains authoritative for path membership, schema and the other qualification inputs.

```python
import hashlib
import json
from pathlib import Path

app = Path("app")
base = app / "data/ai/companions"
manifest = base / "behavior-manifest.json"
profile = base / "aircraft/jensen-das-ugly-stik-60.json"

def digest(path):
    data = path.read_bytes().decode("utf-8").replace("\r\n", "\n")
    if not data or "\r" in data:
        raise ValueError(path)
    return hashlib.sha256(data.encode("utf-8")).hexdigest()

pins = json.loads(manifest.read_bytes())["sources"]
bad = []
for source, expected in pins.items():
    actual = digest(app / source.removeprefix("res://"))
    if actual != expected:
        bad.append((source, expected, actual))
pinned_manifest = json.loads(profile.read_bytes())["behavior_manifest"]["sha256"]
if digest(manifest) != pinned_manifest:
    bad.append(("profile", pinned_manifest, digest(manifest)))
print(len(pins), "sources checked", bad)
raise SystemExit(int(bool(bad)))
```

## Two small Settings experiments

These are controlled changes in test instances. Neither is in the audited game. They show where to start and what must remain under test.

### Controller reachability · R3-01 to R3-04

From each category tab, activate with A. Traverse each reachable control with all four D-pad directions, excluding horizontal edits on sliders. Record the control names on the active page. Compare with a separate Tab pass from that category. Repeat for six categories, two resolutions and two text sizes. The reference set was identical in all three runs. A position means one named control in one layout. The reference set includes disabled controls. On the full Home route, two Down presses took focus from Display to the scroll container and then to Keep, skipping all six pickers. Reaching a position does not prove that it is visible or editable.

| Isolated change | 1280 × 720 | 1920 × 1080 | Total |
| --- | ---: | ---: | ---: |
| Current Settings | 22/102 | 0/102 | 22/204 |
| Remove the scroll container as a focus target | 101/102 | 102/102 | 203/204 |
| Also connect Meadow and Details in both directions | 102/102 | 102/102 | 204/204 |

The only missing control in the second run was `ShadowGroupToggle` in Graphics at 720p and 200%. In the last run the fixture applied these properties after [the controls were built](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L432-L454).

```gdscript
_scroll.focus_mode = Control.FOCUS_NONE
_runway_meadow_picker.focus_neighbor_bottom = _runway_meadow_picker.get_path_to(_shadow_group_button)
_shadow_group_button.focus_neighbor_top = _shadow_group_button.get_path_to(_runway_meadow_picker)
```

Keep `follow_focus` enabled. Check a real pad, wheel scrolling, disabled rows, an open picker and focus when Details expands or collapses. The zero-height list and focus left above the viewport remain independent failures. This experiment addresses navigation only.

### Expired display preview · R3-12

[The frame callback](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L241-L247) handles expiry. [Keep](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1569-L1581) can run first after a stall. A test subclass checked the same monotonic clock immediately before saving. It reused the [existing rollback routine](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1638-L1659) and expired message. Insert the following after the pending-draw rejection and before any persistence branch.

```gdscript
if _trial_deadline_msec > 0 and _trial_now_msec() >= _trial_deadline_msec:
    _expire_display_trial()
    _set_status("expired")
    return
```

| Keep input | Current mode on disk | With the guard | Other edit with the guard |
| --- | --- | --- | --- |
| 1 ms before expiry | Borderless | Borderless | Master volume 0.45 saved |
| At expiry and 1 ms late | Borderless | Windowed | 1.00 on disk, 0.45 in draft |
| Input processed first after a 15.05 s stall | Borderless, 56 ms late | Windowed, 53 ms late | 1.00 on disk, 0.45 in draft |
| Frame expiry processed first, then Keep | Windowed | Windowed | Later Keep saved 0.45 |

Inject the three boundary times through `_trial_now_msec()`. Also test a real delay and a frame-first control. Exercise the same path under adapter review, pending draws, write errors and suspend/resume before accepting the production fix.

## Two Practice tests need new navigation

**Additional finding A · Test navigation.** The current [Practice page](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L730-L777) places Statistics and Landing practice before Natural Random. Both checked-in tests assume the old order. This caused two reproducible suite failures unrelated to the trim transaction.

| Stock test | Observed stock failure | Control with navigation changed only |
| --- | --- | --- |
| [Failure practice](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_failure_routes.gd#L119-L133) at 720p | Two Down presses stopped at LandingPractice. Enter opened the wrong screen. | Four reached Failures. The complete suite passed. |
| [Trim practice](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_trim_practice_routes.gd#L42-L56) at 1080p | Three Down presses stopped at NaturalRandom. The test exited before exercising trim. | Five reached TrimPractice. The complete suite passed. |

In the disposable copies a bounded search sent Down until the named target received focus. Neither run needed a fallback. The observed sequence was NavPractice → Statistics → LandingPractice → NaturalRandom → Failures → TrimPractice. Fix the fixtures with a bounded named-target walk that fails on a repeated node or the wrong page. Log the visited names. Keep a separate explicit order test if order is part of the UI specification. Direct `grab_focus()` on the target would skip the route under test.

## Round 1

**Flight, recovery and performance**

Reviewed the original findings at [cf96238a](https://github.com/bultodepapas/OpenRCsimulator/tree/cf96238a9d9afb250fcde4867e59e952ec1f3464). The [first repair commit](https://github.com/bultodepapas/OpenRCsimulator/commit/a294933d9fe4a9de5df1d029e6a21c83f270662f) changed session return, race persistence, lake contact, rendering and training together. The probes use the current departure guard, recorded replay origin, adapter keys and sampling deadline. Timing results describe headless work under shared load.

### Session and simulation

| Original finding | Verdict | Current evidence and fix quality | Remaining work |
| --- | --- | --- | --- |
| R1-01 · Staged Change aircraft focused Fly | Fixed | [Home completion](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L5534-L5559) retains the flown ID, then focuses it after construction. Both synchronous and staged returns opened Hangar with focus on Ugly Stik. | Repeat with a physical pad during a rendered return. |
| R1-02 · FPV retry lost the personal best | Fixed | [Separate book revisions](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/multirotor/multirotor_scene.gd#L1577-L1604) protect against double counting. Normal and repaired storage each reloaded one attempt, one bronze finish at 60.0 s and zero pending writes. | Check real storage exhaustion and OS shutdown. |
| R1-03 · Help inherited the last helicopter | Fixed | [Context and bindings](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L4103-L4144) now follow the active family. After a helicopter, both runs reported multirotor, ground and airship for FPV5, Bisonte and the blimp. | Verify physical transmitter remapping and localization in flight. |
| R1-04 · Imported runway accepted activities or showed the previous field | Fixed | [Dialog](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/landscape_import.gd#L363-L371) disables launch with an explanation. [Pause](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L5500-L5517) and [history](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L4707-L4715) use the installed scene. Bisonte displayed the restriction and emitted zero launch requests. | Verify a real imported landscape end to end. |
| R1-05 · Airplane and helicopter shared tutorial dismissal | Fixed | [Family and input keys](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L3524-L3563) support Show again. Reopening the airplane hint and dismissing the helicopter hint yielded separate keyboard values, false and true. | Test migration from legacy keyboard-only preferences. |
| R1-06 · Airship hit water up to three ticks early in replay | Fixed | [Validated origin](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/airship/session.gd#L600-L634) drives [wave time](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/airship/session.gd#L359-L369). From ticks 0, 60 and 120, live and replay all hit at 202. The verifier matched all 202, 142 and 82 rows respectively. | Retain a historical recording as a compatibility fixture. |
| R1-07 · Helicopter refused a clear pass | Fixed | [Hull, skid and rotor sweeps](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/helicopter_flight_session.gd#L471-L489) refine the initial proximity check. 450.2 mm clearance allowed tick 1. Immersion still prevented the first step. | A true strike still stops simulation as unsupported. Decide whether to model a terminal crash. |
| R1-08 · FPV5 crashed with 9 cm clearance | Fixed | [Frame and rotor sweep](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/physics/multirotor/controlled_plant.gd#L1117-L1126) separates a hit from unresolved geometry. 5, 9 and 10 cm gaps all cleared tick 1. A submerged control crashed at tick 1. | Keep fast shoreline, inverted and grazing passes in regression tests. |
| R1-09 · Mixed vehicle changes logged a null material | Cleared | The [mixed Help route](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_help.gd#L266-L290) produced no material errors over both headless sequences. No causal fix isolated. | Check visually on a real renderer. The earlier warning was intermittent. |

### Performance and graphics

| Original finding | Verdict | Current evidence and fix quality | Remaining work |
| --- | --- | --- | --- |
| R1-10 · FPS could mask slow simulation or stale input | Partial | [512-row timing capture](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/debug/input_timing.gd#L209-L257) pairs polls, accepted ticks and eligible draw callbacks, with missing coverage explicit. [240 Hz and 12 steps](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/project.godot#L54-L55) still imply 75% maximum pace at sustained 15 FPS. | Validate active pace and input age on hardware. Callbacks cannot establish physical display latency. |
| R1-11 · Optional telemetry rebuilt property lists | Fixed | [One session lookup and direct membership](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L3784-L3815) preserve the consent gate. Median full context cost was 13.46 µs per call across six batches of 200 in a consented trainer flight. A separate benchmark of the four legacy property checks took 2.30 ms per group. | Profile all families in a package, with consent on and off. |
| R1-12 · Ground checkpoints expanded the whole tape | Partial | [Detached, chunked encoding](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/ground_vehicle/session.gd#L803-L873) and a [save worker](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/ground/ground_scene.gd#L1166-L1193) remove the duplicate JSON array. At ten synthetic minutes, JSON shrank from 10.18 to 6.15 MB. At one hour the snapshot took 1 ms, review 1,349 ms and restore 2,021 ms. The synthetic tape restored at tick 864,000. | [Review still walks chunks](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/ground_vehicle/session.gd#L1615-L1654). Move long reviews off the UI thread. Measure peak memory and cancellation. |
| R1-13 · Extra 300 detail switched early at 4K | Fixed | [Projection](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/aircraft_flight_shell.gd#L517-L529) uses scaled output pixels and aspect. All six ratios were 1.000 at 1080p, 1440p and 4K at 100% and 75% scale. Native 4K correctly kept the detailed mesh. | Inspect live resolution changes, inset zoom and camera cuts. |
| R1-14 · Off-camera projected shadow kept updating | Open | The roll still requested 90 updates in 90 calls with zero receiver centers or corners in view. [Projector](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/projected_shadow.gd#L596-L610) counts requests only. | Measure cost before culling. Cover all views, filtering margin and re-entry. |
| R1-15 · Adapter upgrade left 11 stale defaults | Fixed | [Review and undo](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_state/display_preferences.gd#L255-L294) preserve manual edits. Without IDs, 11 differences remained. With UHD 630 and RTX 3090 IDs, review offered 19 changes, Keep matched every default and reload offered undo. | Legacy profiles lack a prior adapter identifier. Test across a real upgrade. |
| R1-16 · CPU pressure left High eligible | Decision | 600 samples at 4 ms GPU, 24 ms render CPU and 34 ms interval returned CPU-bound, offset 0 and High allowed. [Policy](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/auto_calibration.gd#L315-L335) blocks increases and reserves High rejection for GPU pressure. | Measure a reversible draw-cost reduction before changing this policy. |
| R1-17 · 24–27 FPS missed 300 GPU samples | Fixed | [Active window](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/auto_calibration.gd#L243-L249) extends from 20 to at most 40 s. 24, 25 and 27 FPS each reached 300 reads after 25.0, 24.0 and 22.2 s. All 124 calibration checks passed. | Confirm on a separate render thread with actual timings. |
| R1-18 · Native helicopter always refused lakes | Partial | C++ [hub](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/research/native-kernel/src/nk_helicopter_stage.hpp#L201-L227) and [skids](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/research/native-kernel/src/nk_helicopter_skids.hpp#L47-L54) now sample the installed lake. Standalone GCC 14.2 matched GDScript byte-for-byte in 18 dry/wet terrain and skid cases over a flat base. The editor reported zero native calls because the library was absent. | Require recorded native calls, reference parity and measured pad, hover and shore timings in release builds. |
| R1-19 · Cloud layers and imported grass might cost GPU time | Unverified | The [sky](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/sky.gdshader#L216-L244) and [imported grass](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/scenery/imported_near_grass.gd#L243-L277) remain profiling candidates. | Separate cold weather changes from steady scenes. Compare grass batching without losing runway markers. |

### Landing practice, recording and delivery

| Original finding | Verdict | Current evidence and fix quality | Remaining work |
| --- | --- | --- | --- |
| R1-20 · Trainer pitch response lacked validation | Unverified | Recomputed 0.36924 kg·m², 2.021× reference. The virtual 0.2477 kg still accounts for 37.24% of pitch inertia. [Virtual balance mass](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/data/aircraft/jensen_ugly_stik_60.json#L644-L669) is an authored estimate. | Match elevator, pitch-rate and fuel traces to a real reference before tuning. |
| R1-21 · No interactive landing start or immediate retry | Fixed | [Practice](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L738-L745) now opens a stock trainer lesson. Both [12 m/s, 6 m, 94 m approaches](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/scenarios/runway_approach.gd#L9-L11) paused at [Ready](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2121-L2125). The shared lesson test reproduced the same initial state, inputs and camera on retry. | Check a live radio, held controls and device loss through Ready. |
| R1-22 · Landing grade lacked runway evidence and debrief | Partial | [Accepted wheel support](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/scenarios/landing_attempt.gd#L37-L101) gates success. [Local metadata](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L4707-L4729) records direction, fuel, weather and rules. East stopped at tick 8,660 after touching down 6.2 m beyond the threshold. West identified a propeller strike at tick 2,877. Retry had focus in both. | West [feedback](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2128-L2140) read “-34.3 m past threshold”. Say “34.3 m short” and use left or right for lateral errors. |
| R1-23 · Human lesson usability | Unverified | [Automated lesson](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_landing_practice.gd#L46-L108) exercises scripted inputs. | Run the proposed five novice and five experienced pilot check. Target eight able to explain the result and retry unaided. |
| R1-24 · Pilot hid the T recording | Fixed | [Pilot status](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L3260-L3284) displays trace and flight-log state. The live Pilot label showed T and F10 together, then confirmed a 16-row trace. F10 saved 47 ticks. | Check readability at minimum viewport size. |
| R1-25 · Failed F10 close went unnoticed | Fixed | [Exit handling](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L5973-L6024) checks the close result, gives a path and offers Stay or Continue. Injected [footer failure](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_exit_transaction.gd#L274-L295) kept the file and Pause on Stay. Continue then opened Hangar. | Test real last-block short writes and sudden shutdown. Recovery is limited to complete packets. |
| R1-26 · Saved Workshop revision unavailable in My aircraft | Open | [Published trial admission](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/workshop/creator/published_trial.gd#L130-L133) still returns unavailable. | Validate geometry, trim, contact and field compatibility before launch. |
| R1-27 · No local two-attempt comparison | Open | [Results are stored](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/statistics/service.gd#L248-L263), while [Home history](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L1822-L1837) still limits per-vehicle summaries to airplanes. | Expose comparable local attempts with the same rules and conditions. |
| R1-28 · Reference ghost and public rooms | Decision | [Replay](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/airship/flight_log.gd#L303-L341) verifies recorded state. There is no landing ghost in the practice route. | Keep any reference pass visual-only. Defer public play until authority and disconnect rules are defined. |
| R1-29 · Update opens a page, package recovery unknown | Unverified | [Download](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L3979-L3983) still opens the release URL. [Manifest checks](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/tools/release/manifest.py#L315-L384) bind native binaries and archives. | Test a real upgrade, settings retention and rollback. |
| R1-30 · Renderer choice and advanced effects | Decision | [Aircraft shadows and Full](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/settings.gd#L32-L48) are now delivered options. Official defaults remain Off. [Engines with scene queries](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/settings.gd#L68-L77) request Full. [Frame generation](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/frame_generation.gd#L71-L79) still requires startup flags. | Preserve [renderer rollback](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_state/renderer_preference.gd#L95-L113). Record actual backend, scale, reconstruction and latency after restart. |
| R1-31 · Magnifier, foliage and emissive costs | Unverified | [Magnifier handoff](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L276-L287), [coverage cache](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/foliage_coverage.gd#L31-L44) and [emission updates](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/emissive_casters.gd#L75-L95) are present. Headless fixtures passed 91 settings, 76 light, 23 foliage and 42 emission checks. | Measure cold reads, cache hits, [engine light limits](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/light_selection.gd#L79-L87), shadow gaps and switched-off lamps on a capable build. |
| R1-32 · Companion batching speed | Unverified | [Research planner](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/research/ai-companions/planning_batch.gd#L47-L75) still restores pilots, copies traffic and waits for workers. Eleven [reporting tests](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/research/ai-companions/test_native_performance_report.py#L6-L33) passed on synthetic traces. | Compare inline, one and two workers with three companions. Verify command order and separate copy, wait and p99 costs. |
| R1-33 · Desktop release qualification | Unverified | [Tour](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/tools/godtest/catalog.py#L247-L260) generated nine cases for three aircraft over three repeats. All require native execution, none includes landing. [Separate routes](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/tools/godtest/catalog.py#L30-L47) include landing and all other families. | Test the distributed build across the matrix below. |

**Remaining release evidence.** Pair one cold run and five warm runs on Windows RTX 3090 at 1080p and 4K, M1 MacBook Air at panel resolution and 1080p, Intel Mac Compatibility at 720p and 1080p, and Linux x86-64 discrete and fallback. Include ten Home cycles, a 30-minute flight, blocked saves, radio recovery and relaunch. Track actual backend, memory, median, p95, p99, worst interval, stalls over 50 ms and the slowest supported one-second pace window. The suggested targets of 60 FPS on mainstream machines, 30 FPS on modest hardware and a 0.99–1.01 active pace ratio are proposals. Investigate repeated p99 regressions above 5%.

## Round 2

**Control recovery, Creator, sound and Home**

Compared with `9b799013`. Most of the repairs landed in [a86770e8](https://github.com/bultodepapas/OpenRCsimulator/commit/a86770e8518a24fd0880449db5715a8cdaac120b). The repeated findings from §12 appear under R1-01 to R1-03, R1-06 to R1-09 and R1-13. Those cover the Hangar, FPV save retry, vehicle Help, replay, both water contacts, the dummy renderer warning and aircraft detail. R1-22 covers touchdown grading and the wording of the debrief.

| ID and original condition | Verdict | Current evidence and quality of the change | Remaining work |
|---|---|---|---|
| R2-01 · §3 · A rejected helicopter profile let the keyboard and pad buttons control the flight | Fixed | [Profile rejection](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/helicopter_flight_session.gd#L974-L999) records loss when no valid radio exists. [Button routing](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2865-L2875) blocks flight commands. All 18 staged checks passed. Four presses left tick 0, trainer and motor unchanged. [Mode 2](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/input/rc_input.gd#L409-L414) armed only after centering and held pause. Resume restored 0.564 roll. | Verify with a physical transmitter. |
| R2-02 · §4 · P held a controller fault, but F5 allowed keyboard flight | Fixed | [Input loss opens Pause](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L575-L579). [Reset](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/sim/flight_session.gd#L1266-L1282) preserves the reason and checks readiness independently of menu holds. All seven checks passed. P and F5 held tick 47. Menu restart and F5 after forcibly closing Pause both held tick 0 with zero roll and preserved the fault. | Retain menu and direct reload checks. |
| R2-03 · §5 · Two recovery focus assertions failed | Cleared | [The fixture](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_controller_recovery_focus.gd#L52-L93) now separates before close, on show and after return with a keyboard or second pad. All 99 checks passed, including two extra immediate on-show assertions. Resume was focused and flight stayed frozen. | Include both immediate on-show assertions in the stock suite. |
| R2-04 · §6 · A 1.20 m span became 1.80 m after reopening and changing axes | Fixed | [Reorientation](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/workshop/creator/authoring.gd#L746-L778) reapplies known width. Reopening held 1.20 m across the same axis change. Explicit metres kept scale 1 and correctly changed width from 2.40 to 3.60 m. | Keep the existing [legacy scale check](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_creator_persistence_ui.gd#L306-L312). |
| R2-05 · §6 · Partial datum and invalid span edits disappeared on save, switch or recovery | Fixed | [Draft state](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/workshop/creator/authoring.gd#L1136-L1139) and [unsubmitted edits](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/aircraft_creator.gd#L3053-L3068) now survive. Save, Ctrl+S, switching and backup retained X = 0.5 and Y = 0.25. The second draft stayed intact. Reopened `1..3` blocked Test fly, with zero flight requests. | Keep cross-draft and backup round trips in regression coverage. |
| R2-06 · §7 · A 2% resize hid the Phoenix setup needed to fly again | Fixed | [Setup remains available](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/aircraft_creator_installation.gd#L85-L95) and [recalculates at the chosen scale](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/workshop/creator/authoring.gd#L315-L348). At 1.02 scale the model reopened and compiled at 1.53 m. Cancel and missing physics preserved the draft. [235 checks](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_creator_phoenix_readers.gd#L1163-L1191) passed, including manual edits, measured inventory and class changes. | Validate flight behavior on a measured conversion. |
| R2-07 · §8 · Home blocked on two history scans | Fixed | [A worker](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/statistics/service.gd#L722-L740) [validates once](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/statistics/reducer.gd#L92-L102). The service [rejects outdated results](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/statistics/service.gd#L613-L622). With 5,000 records, median refresh returned in 0.16 ms, a Down press moved focus in 6.37 ms and correct totals appeared after 502 ms. Duplicate sequences made both cards unavailable. | Measure first usable input in a packaged build. |
| R2-08 · §9 · The lake stayed audible through both pauses and held restart | Fixed | [Helicopter startup](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/helicopter_main.gd#L124-L128) suppresses the [second audio stream](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/field.gd#L334-L336) before playback. The [lake node](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/lake/water_effects.gd#L318-L334) stayed idle. Master reached the −200 dBFS capture floor on all three holds. Both resumes restored shore and rotor sound. | Check real output devices. |
| R2-09 · §10 · A disabled second ambience player generated a 1,058,400-byte WAV | Fixed | [Fixed-wing startup](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L915-L918) now [chooses ownership before construction](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/field.gd#L287-L293). The trainer built zero legacy players. Standalone scenery played both sounds. Forcing the old player into a test scene still delayed removal 329–442 ms across three cold seeds. | Time immediate Back on packaged builds. |
| R2-10 · §11 · Scene lights saved an inactive setting without explaining the override | Fixed | [Ordinary launches](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/lighting/scene_light_policy.gd#L33-L45) now honor explicit choices. [The selector](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1339-L1347) shows requested and active levels before Keep. Ordinary and managed launches saved and applied 1 → 5 → 1 with 0 → 5 → 0 active floodlights. Forced level 3 kept five active and disclosed the override. | Check rendered visibility and cost at dusk. |
| R2-11 · §13 · The trainer lesson called for neutral controls and coaching | Partial | [The lesson](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L2738-L2762) held tick 0 until explicit Resume. Initial and repeat approaches showed [“Controls ready”](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/pause_menu.gd#L647-L654) with +0.7 held. After Resume the [verified gamepad](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/input/rc_input.gd#L409-L414) produced 0.564 roll. Device loss correctly interrupted the attempt. [Feedback](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/scenarios/landing_attempt.gd#L120-L129) named the propeller strike without suggesting a corrective action. | For practice, require neutral input at Ready and Retry, then use pre-contact data to suggest one correction. |

Home timing used five trials per history size under concurrent load. With 0, 100, 1,000 and 5,000 records, median time from requesting totals to keyboard focus moving was 6.35, 6.38, 6.30 and 6.37 ms. The revised probe waits for publication after “Loading…”. For the isolated audio test, the old suppression helper was removed, so the fixture explicitly disabled and stopped a standalone player.

## Round 3

**Settings, camera, weather and graphics**

The Round 3 checklist starts at `964432aa`. The focus sweep compares the same named controls at 720p and 1080p, each with 100% and 200% text. The 204 positions include repeats and disabled controls.

| ID and original condition | Verdict | Current evidence and quality of the change | Remaining work |
| --- | --- | --- | --- |
| R3-01 · §2 · D-pad reached only 22 of 204 Tab positions | Open | [The scroll container](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L314-L320) still takes focus. The replay reached 22/204 again, including 0/102 at 1080p. Two Down presses from Display reached Keep. [The existing test](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_settings_ui.gd#L179-L185) begins inside the page. | Remove the extra focus stop and compare named targets in all 24 layouts. |
| R3-02 · §3 · Help hid RC circuit and Keep | Open | [Help](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L733-L737) still sits outside the list. At 720p and 200%, the list was 0 px high and the popup opened. Keep started at y=791 in English and y=911 in Spanish. Both passed at 100%. | Bound help height, provide keyboard and controller scrolling, and assert picker and footer visibility after focus settles. |
| R3-03 · §4 · Wrapped Graphics buttons skipped Details | Open | [Graphics actions](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L530-L548) lack an explicit route. Starting directly on Meadow at 720p and 200% text, Down reached Restore defaults, then Restart. | Connect Meadow to Details and provide an Up route back from the first usable row. |
| R3-04 · §4 · Opening Details hid the focused button | Open | [The reveal](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1239-L1249) scrolls without transferring focus. After Tab then A at 720p and 200%, focus stayed on Details at y=146–217 above the list at y=290–399. Down went to Restart. | Move focus to the first usable row only when the button owned focus. Test mouse activation and fast input. |
| R3-05 · §5 · Identical Gentle saves gave different views after Z | Open | [The zoom switch](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/camera/camera_settings.gd#L80-L94) compares only the saved enable flag. At 400 m, direct Gentle versus Off → Gentle gave 50.00° vs 32.37° on the [Ugly Stik](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/main.gd#L2647-L2652) and 18.54° vs 11.60° on the [X-Cell](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/helicopter_main.gd#L338-L342). | Treat a law change as explicit zoom intent and preserve Z for unrelated edits. |
| R3-06 · §5 · Revert and Close lost manual zoom | Open | [Preview](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2383-L2396) snapshots the window. [Revert](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1622-L1634) reapplies saved values. On both aircraft, Revert re-enabled auto zoom and reset chase from 0.840896 to 1.0. Close also lost both overrides. | Snapshot live camera overrides on entry and after Keep. Restore them on discard through the shared camera interface. |
| R3-07 · §6 · Custom wind replaced newer air | Open | [The shortcut](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L1652-L1660) copies the whole weather record. Step seven overwrote 34.25 °C and 2,450 m with 22 °C and 1,500 m on disk. Computed density rose 18.19%. | Merge wind alone, retain all five current air fields, validate and verify the saved result. |
| R3-08 · §6 · Custom vanished after flight | Open | [Home reconstruction](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L952-L975) omits the [availability flag](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L501-L508). The cache survived ending a flight, but cycling ended on Calm. The uninterrupted control reached Custom. | Derive availability from the cache whenever Home is built. |
| R3-09 · §7 · Conditions described daylight during quick night | Open | [The summary](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/time_of_day_controls.gd#L670-L681) reads only the detailed draft. The [legacy branch](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/time_of_day_controls.gd#L694-L700) said Legacy daylight while Home showed Night, no moon. | Show the effective quick override on entry, then show the draft when explicitly edited. |
| R3-10 · §7 · Selecting Legacy daylight launched night | Open | [Apply](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L5173-L5197) still compares dictionaries. After an explicit [Legacy selection](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/time_of_day_controls.gd#L412-L431), Home, disk and flight retained `night_dark`. Noon worked. | Carry an explicit selection through Apply. Preserve night on cancel and untouched Apply. |
| R3-11 · §7 · Quick time cycle lost the custom location | Decision | [Each quick choice](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L1626-L1641) resets detailed lighting. After nine presses, the test site in Duitama on 12 December became the synthetic reference field at noon UTC on 20 March. | Decide whether to restore Custom or explain that quick presets replace the site. |
| R3-12 · §8 · Late Keep saved an expired mode | Open | [Keep](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1569-L1581) checks pending draws only. Borderless saved at −1, 0 and +1 ms and 56 ms late after a 15.05 s stall. Processing expiry first saved Windowed. | Check monotonic time again before saving. At or beyond expiry, revert display keys and leave audio pending. |
| R3-13 · §9 · A blocked ray-tracing test looked ready | Open | [Reasons](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/capabilities.gd#L133-L140) put pending first. [Admission](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/admission.gd#L86-L93) requires it to stand alone. Both mode descriptions promised a blocked test. Off and Keep allowed retry. | Prioritize the Off and Keep recovery instruction when an interrupted session blocks the test. |
| R3-14 · §9 · Keeping Off removed a live marker | Open | [Settings](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1586-L1592) clears the shared file independently of the [owner](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L266-L273). Off then On left the simulated session claiming a missing marker. Normal retirement cleared its ownership flag. | Identify the owning session, clear only stale markers from Settings and handle failed deletion. |
| R3-15 · §9 · Failed marker write still allowed setup | Open | [Session startup](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L213-L225) stores a boolean and continues. A blocked directory returned error 12 and no marker. Configuration still reached the headless renderer guard. | Stop before configuration when a required write fails and report a recoverable storage error. |
| R3-16 · §10 · Graphics advertised active Extra 300 EP shadows | Partial | [Flight](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L145-L160) now distinguishes the engine scene from the script path. Aircraft shadows admitted 12/13 models and 9/10 selectable aircraft with batching on or off. The Extra also failed under Full fallback. Full with simulated scene queries admitted all 13. [Graphics](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L1320-L1336) still predicts generic fixed-wing eligibility. | Use the selected aircraft and actual path for eligibility. Reserve Active for confirmed ownership and verify shadow handoff on both engines. |
| R3-17 · §11 · Forward+ failure suggested Off created a controller | Cleared | Default passed 117/117 and forced Forward+ 114/116. Menu Off had one queued child, direct Off three. Controllers were null with empty admission. A one-frame wait before each case restored 116/116. [Direct](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_rt_admission.gd#L313-L319) and [menu](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_rt_admission.gd#L485-L489) assertions run before [deletion](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L220-L228). | Use fresh fixtures or wait one frame. Retain the controller, admission and child checks. |
| R3-18 · §11 · Intermittent Green Paradise launch and cancellation failures | Fixed | [Fly](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L2765-L2769) now ignores inactive Home callbacks. [The test](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_home_launch_summary.gd#L159-L187) challenges the covered screen and waits for readiness. Two fresh runs passed 113/113 each, including loading, cancellation and retry across three setups. | Keep cold-start repetitions and logs. The original intermittent failure still lacks a definitive trace. |

**Test scope for R3-17.** Two assertions in the old probe assumed only Aircraft shadows shipped and helicopters were ineligible. [Current tests](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_rt_admission.gd#L152-L172) include Full and all supported vehicle families. The counts above use those current expectations.

**Additional finding B · RT status on reuse.** Reusing one [session](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/render/ray_tracing/flight_session.gd#L111-L139) after a failed start and then requesting Off left zero children but retained the old Aircraft shadows request and renderer error. A fresh Off session had neither. [The test helper](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_rt_admission.gd#L402-L406) clears that record before every call. Clear it in the session at the start of each request and test reuse without the helper.

The layout probes use synthetic controller input and Godot layout coordinates. Ray-tracing tests used a simulated GPU. Every admitted fleet case then stopped at the headless renderer guard. Hardware checks remain for controller editing and help in English and Spanish, monitor changes and wake, and ray-traced shadow ownership on the Extra and a control aircraft. Run the controller sweep and saved-file assertions in CI with separate default and Forward+ checks.

## Round 4

**Workshop, flight instruments and Home**

The original queue ran from 00 through 12. R4-01 through R4-13 follow that order. The final two rows assess the tests themselves. The [initial repair](https://github.com/bultodepapas/OpenRCsimulator/commit/45229b16919ac8bceb59060559f6601e7db79280) changed nine application files. Later commits fixed edge cases in palette edits, refused resets, notice placement, and saved metadata. Reapplying the historical patches would lose some of that work.

| Original condition | Verdict | Current evidence and fix quality | Remaining work |
| --- | --- | --- | --- |
| R4-01 · Fly refused a qualified Club companion | Regressed | [Profile admission](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ai/companions/profile_loader.gd#L317-L330) rejected the current Main. Restoring only the previously qualified file let the same pilot fly with one companion. See the comparison above. | Requalify the final tree and require normal admission before merge. |
| R4-02 · Applying a recovered Step 4 altered another color | Fixed | The [palette edit](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/workshop_customization.gd#L492-L500) now writes one selected slot. [The follow-up](https://github.com/bultodepapas/OpenRCsimulator/commit/b8241f1b4dfdf59cc8831c061964f53ca15b895c) also protected the base color. A clean restore allowed Test fly. A pending one required Apply. Only Step 4 changed to `#894DA1FF` in the named build and frozen trial. | Keep the [clean and pending cases](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_workshop_recovery_ui.gd#L150-L191) and invalid-index rejection. |
| R4-03 · A canceled launch changed the next flight | Fixed | [Launch copies the registry](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L1970-L1974) and [accepts it on success](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2046-L2050). After 60% → 80% → Cancel → 60%, the original unit and +0.02 aileron trim survived. [Loading](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_flight_loading.gd#L670-L769) also passed late failure, quit and retry. | Repair the stale navigation test described below. Keep the check for live trim changes after handoff. |
| R4-04 · Hiding voltage hid three other readings | Fixed | [Each item](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/multirotor/multirotor_hud.gd#L1132-L1163) is independent. All 16 combinations matched. With voltage off, the readout retained 12.0 A, 375 mAh, 197 W and 333 mAh/km. LAND NOW remained visible. A packless model showed no battery data. | Check real goggles and native telemetry under load. |
| R4-05 · An empty pack could be mistaken for a crash | Fixed | [Warning priority](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/multirotor/osd_model.gd#L243-L252) placed depletion above arming refusals. At tick 468, depletion without impact displayed BATT EMPTY with arm held and released. A real crash still won the priority check. | Retain [combined warning cases](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_mr_osd.gd#L111-L124). |
| R4-06 · A fresh pad showed the previous flight | Fixed | [Successful restart](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/vehicles/multirotor/multirotor_scene.gd#L983-L1028) cleared the timer, statistics and home after armed and disarmed flights. Normal disarm kept results. [Refused replacement](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_mr_activity.gd#L667-L692) retained the active flight, statistics and home. | Repeat with a transmitter through disconnect and reconnect. |
| R4-07 · A late update covered a Home action | Fixed | [Placement](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L1595-L1606) follows the occupied panel. All 270 page states showed the notice with zero intersections with visible buttons or text fields. All 12 pointer checks reached the expected target. | Extend [the stock layout loop](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_update_notice.gd#L144-L176) to all five selectable scales. Retain [the detail-width test](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_update_notice.gd#L212-L260). |
| R4-08 · Removing the notice lost keyboard focus | Fixed | [Dismissal](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/home.gd#L2526-L2532) checks who owns focus. Withdraw, Later and Skip returned it to Fly. Removing the card while Settings had focus left it there. | Repeat with a real controller on a preview aircraft. |
| R4-09 · Home showed stale download metadata | Fixed | [Announcement](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_state/update_checker.gd#L214-L229) distinguishes replacement from a new release. For the same tag, cache, Settings and Home followed 1.50 GB → 250 MB → no package → 400 MB. [The integrated test](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_update_notice.gd#L412-L459) retained Later and Skip behavior. | Keep the package removal and replacement cases. Installation and rollback remain separate under R1-29. |
| R4-10 · Volume changes reapplied graphics | Fixed | [The early return](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_root.gd#L2508-L2531) requires an actual audio-only change. After warm-up, 600 slider assignments produced zero reconstruction calls and zero flag refreshes. A mixed 30 FPS preview reverted to the prior cap and saved volume 0.55. | Retain [explicit reapply checks](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_ui_settings_integration.gd#L94-L120). Profile on-device frame times before claiming an FPS gain. |
| R4-11 · Alternating Tips produced steady colors | Fixed | [The preset](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/workshop_customization.gd#L769-L773) offsets the two emitters by half a second. Four samples 0.5 s apart alternated gold and blue. Twin Ribbons stayed steady. The trial retained both phases. | Check motion, trail persistence and contrast on a rendered pass. |
| R4-12 · Restore kept waiting after refusal | Fixed | [The guard](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_restore.gd#L44-L49) exited 1 on the first failed check with the source reason. [Cleanup](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_restore.gd#L222-L230) completed. The admitted control passed 36 checks. | Keep both accepted and rejected routes in CI. |
| R4-13 · Manifest test read missing identity after rejection | Fixed | [Early exit](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/tests/test_companions_behavior_manifest.gd#L43-L60) reported two failed checks and exited 1. Explicit refusal mode passed eight checks on a modified copy. The accepted control passed 39. | Require separate expectations for positive and negative jobs. |

### Boundaries of the Home result

The notice sweep covered nine registered languages, 1280 × 720 and 1920 × 1080, all three pages, and [all five menu sizes](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/ui/settings_screen.gd#L72). It compared clipped control rectangles with the card. The pointer probes covered English and Spanish at 720p, 100% and 200%, with the release absent, present before navigation or arriving afterwards. Only those 12 cases used actual click events.

A separate French 720p probe at 145% exhausted the Godot message queue when a bare Home was instantiated and Hangar opened, both with and without a notice. The harness stopped each run at its log-size limit. [The saved-file validator](https://github.com/bultodepapas/OpenRCsimulator/blob/cf96238a9d9afb250fcde4867e59e952ec1f3464/app/app_state/display_preferences.gd#L666-L670) accepts 145%. The menu does not offer it. **The full AppRoot loaded the same saved locale and size and opened Hangar in both cases.** Treat this as an isolated fixture discrepancy. Preserve an AppRoot comparison if investigating it. There is no demonstrated player-facing freeze here.

## Reproduction and limits

| Source checklist | Git baseline | First-parent commits since baseline | Files changed under `app/` |
| --- | --- | ---: | ---: |
| Flight, recovery and performance | [1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/commit/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453) with follow-up [1b04096d](https://github.com/bultodepapas/OpenRCsimulator/commit/1b04096d85eab0e5fa057baad30941e56d68cea1) | 99 | 295 |
| Input, Creator and audio | [9b799013](https://github.com/bultodepapas/OpenRCsimulator/commit/9b799013e0f00c6990315db069e6df25b2936f14) | 90 | 266 |
| Visual settings and menus | [964432aa](https://github.com/bultodepapas/OpenRCsimulator/commit/964432aa7093b2d23c1465de69060efd37f82121) | 81 | 264 |
| Workshop, instruments and Home | [476f4f8a](https://github.com/bultodepapas/OpenRCsimulator/commit/476f4f8ad3ba98135dc230ff5ac4afc9f470f912) | 61 | 248 |

These are overlapping comparisons to the same snapshot. The first row counts from the original baseline. Earlier reports and their evidence packages supplied cases to investigate. Each verdict uses current source, observed behavior or an explicit limit. Source links are pinned to the audited Git revision. A commit title alone was never sufficient to close a finding.

**Environment.** Linux x86-64, Godot `4.8.beta2.official.cafc17a19`, headless, Dummy audio, isolated user data, simulated input, and GDScript reference physics for editor flights. The standalone C++ comparison in R1-18 is separate. All 7,170 tracked non-Markdown files under `app/` were checked against the Git tree. The checkout matched 7,137 byte for byte and 33 after newline normalization. Raw file identity tests used the checkout's configured line endings. Interrupted runs and incomplete asset imports were excluded from the verdicts.

### Run the standard checks

Use a disposable checkout at the audited commit. From its root set `GODOT` to the absolute path of the editor. These are selected repository suites. The loop isolates preferences for each test, runs each even if a previous one fails and returns a nonzero exit status if any test fails. Preserve each log, including failures. Run the identity check above separately.

```bash
set -eu
: "${GODOT:?Set GODOT to the absolute path of the Godot editor}"
scratch="$(mktemp -d)"
export HOME="$scratch/home" XDG_DATA_HOME="$scratch/data"
export XDG_CONFIG_HOME="$scratch/config" XDG_CACHE_HOME="$scratch/cache"
mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
unset OPENRC_BEHAVIOR_EXPECT_REFUSAL
printf 'Logs in %s\n' "$scratch"
"$GODOT" --headless --audio-driver Dummy --path app --import >"$scratch/import.log" 2>&1
rc=0
for name in companions_behavior_manifest companions_profiles companions_restore \
  companions_draft_refresh flight_loading out_of_trim trim_practice_routes \
  failure_routes controller_verifier_loss creator_phoenix_readers \
  workshop_recovery_ui workshop_smoke_controls mr_osd mr_activity \
  ui_update_notice update_check ui_settings_integration home_launch_summary \
  rt_admission rt_admission_forward
do
  export HOME="$scratch/$name/home" XDG_DATA_HOME="$scratch/$name/data"
  export XDG_CONFIG_HOME="$scratch/$name/config" XDG_CACHE_HOME="$scratch/$name/cache"
  mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
  set --
  script="$name"
  if [ "$name" = rt_admission_forward ]; then
    script=rt_admission
    set -- --rendering-method forward_plus
  fi
  if "$GODOT" --headless --audio-driver Dummy --path app "$@" \
    --script "res://tests/test_${script}.gd" >"$scratch/$name.log" 2>&1
  then
    printf 'PASS %s\n' "$name"
  else
    printf 'FAIL %s\n' "$name"
    rc=1
  fi
done
exit "$rc"
```

**Reading the results.** On the audited tree expect four companion failures from one invalid qualification, two Practice navigation failures and two failed assertions in the forced Forward+ suite. Treat any change in the failure reason as a new observation. The standard suites do not include the isolated controls, synthetic history, timing injections, or extended focus and notice sweeps described above. Run those as additional acceptance cases.

**What remains unproven.** GPU timings, actual ray-traced output, controller hardware, display wake and recovery, speaker output, packaged native dispatch and real installation rollback require target machines. The timings were collected on a shared host and describe the particular workload. They cannot establish an FPS gain or a hardware latency guarantee. This report changes documentation only.

## Graphics replay kit

These are small experiments for the audited commit. They intentionally call internal methods, inject clocks, use synthetic poses or simulate engine replies. The three C++ files are comparison programs. The runner compiles them against data generated locally and removes those temporary arrays on exit. It stores text logs beside the extracted scripts. Only use the generated data from this checkout. The experiments do not patch the game.

Use an imported, disposable checkout of [07cbecdc](https://github.com/bultodepapas/OpenRCsimulator/commit/07cbecdc7e269ed7c1dcccd781448ae8af24b5a6) with the Linux x86-64 **editor** build of Godot 4.8 beta 2, Python 3 and g++ with C++17. Assertions must remain enabled. Obtain this report separately from the audit branch. The application tree on that branch predates the audited revision. Run from the root of the checkout, using absolute paths for the editor and the downloaded Markdown file. The extraction step creates a new temporary directory and prints its location.

```bash
set -e
export GODOT=/absolute/path/to/godot
export REPORT=/absolute/path/to/OPENRC-CONSOLIDATED-RETEST-2026-12-13.md
"$GODOT" --headless --audio-driver Dummy --path app --import
PROBES=$(python3 - <<'PY'
import os, pathlib, re, tempfile
text = pathlib.Path(os.environ["REPORT"]).read_text(encoding="utf-8")
folder = pathlib.Path(tempfile.mkdtemp(prefix="openrc-graphics-"))
pattern = r"^#### File `([a-z0-9_]+\.(?:gd|cc|cpp|py))`\n\n\x60{3}[a-z]+\n(.*?)^\x60{3}$"
files = re.findall(pattern, text, flags=re.M | re.S)
assert len(files) == len({name for name, _ in files}) == 19
for name, source in files:
    (folder / name).write_text(source, encoding="utf-8")
print(folder)
PY
)
echo "$PROBES"
python3 "$PROBES/replay.py"
```

The runner checks for execution errors and C++ output mismatches. The remaining rows are observations. Compare these signatures against the relevant section above. All timings are in microseconds unless the log specifies milliseconds.

| Logs | What to inspect |
| --- | --- |
| `pacing`, `measure` | Zero accepted slow samples, the capped recovery sequence, 120/0/120 requests and the failed hold on the profiler switch. Each MEAS line gives strategy, checksum, p50 and p95. SKY lines give pass, time, chunks and empty bins. SCHEDULED deliberately joins each worker to count the minimum number of batches. |
| `skyline`, `nitro`, `dent` | Require zero differing bins, transform components, position vectors and normal vectors. Verify both vehicle names. |
| `nitro_full`, `damage` | Rig rows give full moving draw, bypass, frozen draw, moving sampler, cached frozen sampler and cached frozen draw. For each damage asset, compare changed, unchanged, mesh-only, vertex-only and normal-only costs. |
| `shell`, `shell_shard`, `vfx2` | Compare routine and periodic checks, full and sliced audits, then full trails, buffer writes, invisible trails and guarded invisible trails. Check the 155-step equality test. |
| `eye`, `probe`, `cloud` | Eye rows include pitch, visibility, patch, distance in radii and exponent. Ghost rows end in rectangle fraction and edge fade. Film rows start with active and empty counts. Check layer count and shape in the fourth component of each cloud motion vector. |
| `marks` | The kit runs Auto → Native → Auto. Expected query counts are 544 → 2,400 → 544. The independent reverse-order test is reported in R6-13. |
| `mask`, `grass`, `lake` | Check hidden vs visible mask requests, grass false negatives across the camera grid, indexed water bounds and digest, and the three basin counts. |

<details>
<summary>Runner and frame controllers</summary>

#### File `replay.py`

```python
from pathlib import Path
import os, re, subprocess, tempfile

here = Path(__file__).resolve().parent
app = Path("app").resolve()
engine = Path(os.environ["GODOT"]).resolve()
assert (app / "project.godot").is_file() and engine.is_file()
env = os.environ.copy()
def invoke(args, folder, name, limit=180):
    print("Running", name, flush=True)
    run = subprocess.run(args, cwd=folder, env=env, stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT, timeout=limit)
    log = run.stdout.decode(errors="replace")
    (here / (name + ".log")).write_text(log)
    if run.returncode or re.search(r"^(SCRIPT ERROR|ERROR:|FAIL )", log, re.M):
        raise RuntimeError("See " + str(here / (name + ".log")))
    return log

with tempfile.TemporaryDirectory() as work:
    base = Path(work)
    env = {k:v for k,v in env.items() if not k.startswith("OPENRC_")}
    env["DUMP"] = "yes"
    env["LOGDIR"] = work
    for name in ("pacing", "eye", "probe", "cloud", "marks", "mask", "grass", "lake",
                 "damage", "dent_export", "nitro_full", "shell", "shell_shard", "vfx2", "measure"):
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"):
            path = base / name / key
            path.mkdir(parents=True)
            env[key] = str(path)
        command = [engine, "--headless", "--audio-driver", "Dummy", "--path", app]
        if name == "marks":
            command += ["--rendering-method", "forward_plus"]
        command += ["--script", here / (name + ".gd")]
        if name == "measure":
            command += ["--", "--scene_detail=high"]
        if name in ("dent_export", "nitro_full"):
            command += ["--", work]
        invoke(command, app, name)
    for name, source, tail in (
        ("dent", "dent.cc", []),
        ("nitro", "nitro_full.cc", [app / "assets/vehicles/monster-car-2/visual_rig.bin"]),
        ("skyline", "skyline.cpp", [])):
        invoke(["g++", "-std=c++17", "-O3", "-ffp-contract=off",
                here / source, "-o", base / name], base, name + "-build")
        native = invoke([base / name, *tail], base, name)
        print(native, end="")
        if re.search(r"(mismatch(?:es)?[= ]|raw errors |unequal=)[1-9]", native):
            raise RuntimeError("Native parity failure in " + name)
print("Inspect the .log files for work counts and controlled comparisons.")
```

#### File `pacing.gd`

```gdscript
extends SceneTree
const Home = preload("res://render/home_render_budget.gd")
const Flight = preload("res://render/flight_compatibility_resolution.gd")
const Recon = preload("res://render/reconstruction.gd")
var now := 1_000_000
var draws := 0
var view: SubViewport
func _initialize(): go.call_deferred()
func go():
    for step in [100_000,100_001,110_000,125_000]:
        var h=Home.new()
        h.may_adjust=func(): return true
        h.window_active=func(): return true
        h.target_interval_ms=func():return 1000.0/60.0
        h.clock_usec=func():return now
        root.scaling_3d_scale=1.0
        root.add_child(h)
        h.set_process(false)
        for i in 271:
            now+=step
            h._process(step*0.000001)
        print("HOME ",step," scale=",root.scaling_3d_scale," warm=",h._measured_live," collected=",h._intervals.size()," reason=",root.get_meta(Home.META,{}).get("reason","none"))
        h.free()
    view=SubViewport.new()
    view.size=Vector2i(1920,1080)
    root.add_child(view)
    for step in [133_333,133_334,150_000]:
        var f=start(0)
        drive(f,140,step)
        state(f,"slow "+str(step))
        f.stop(view)
    for cap in [0,30]:
        for step in ([26_000,27_000,33_333] if cap==0 else [33_333]):
            var f=start(cap)
            drive(f,180,40_000)
            state(f,"initial trial")
            drive(f,150,32_000 if cap==0 else 33_333)
            state(f,"settled")
            drive(f,2400,step)
            state(f,"cap=%d step=%d"%[cap,step])
            f.stop(view)
    Engine.max_fps=0
    view.free()
    quit()
func start(cap):
    Engine.max_fps=cap
    view.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
    view.scaling_3d_scale=0.75
    view.set_meta(Recon.POLICY_META,{provider="native",scale=0.75})
    var f=Flight.new()
    f.clock_usec=func():return now
    f.draw_count=func():return draws
    return f
func drive(f,n,step):
    for i in n:
        now+=step
        draws+=1
        f.tick(view,1,true,{dynamic_resolution_fps=30,render_scale=75})
func state(f,tag):
    print("FLIGHT ",tag," scale=",view.scaling_3d_scale," fast=",f._fast_windows," collected=",f._intervals.size()," reason=",view.get_meta(Flight.STATUS_META,{}).get("reason","none"))
```

#### File `measure.gd`

```gdscript
extends SceneTree
const MainScene = preload("res://main.tscn")
const Probe = preload("res://debug/render_probe.gd")
const SkyLineProbe = preload("res://render/sun/skyline.gd")
const Detail = preload("res://render/scene_detail.gd")
var mv:Variant
var vp:Variant
var saved:Array[SubViewport] = []
var probe:Variant
func _initialize(): go.call_deferred()

func go():
    root.size=Vector2i(1920,1080)
    mv=MainScene.instantiate()
    mv.aircraft_id="jensen-das-ugly-stik-60"
    root.add_child(mv)
    mv.set_process(false)
    mv.session.input_enabled=false
    mv.session.set_physics_process(false)
    mv.session.sim.set_physics_process(false)
    mv.session.hold("menu")
    mv._rig.magnifier="on"
    for i in 10: mv._process(1.0/60)
    vp=mv._magnifier._viewport
    var c=mv._magnifier.camera
    print("RUN ",Detail.level()," view=",mv._rig.view," name=",mv._field_node.name," eye=",mv._camera.global_position," tick=",mv.session.sim.tick," children=",root.find_children("*","",true,false).size()," size=",vp.size)
    probe=Probe.new(root)
    for mode in ["on","off","on"]:
        mv._rig.magnifier=mode
        mv._process(1.0/60)
        var pose=c.global_transform
        var target=mv._airplane.root.global_transform
        var changed=0
        var demand=0
        var after=0
        var calls=[]
        for i in 120:
            var start=Time.get_ticks_usec()
            mv._process(1.0/60)
            calls.append(Time.get_ticks_usec()-start)
            if pose!=c.global_transform or target!=mv._airplane.root.global_transform:changed+=1
            if vp.render_target_update_mode==SubViewport.UPDATE_ALWAYS:demand+=1
            if mv._magnifier.shown:after+=1
        calls.sort()
        print("PAUSE mode=",mode," shown=",after," requests=",demand," changed=",changed," tick=",mv.session.sim.tick," paused=",mv.session.sim.paused," process-p50/p95=",calls[59]," ",calls[113])
    print("VIEWPORTS ",probe.viewport_rows().size())
    var ablate=probe.ablation_targets(mv,["@subviewports"],1).targets
    if ablate.size()>0:
        ablate[0].apply.call()
        print("ABLATION before ",ablate[0].held.call())
        mv._process(1.0/60)
        print("ABLATION after ",ablate[0].held.call())
        ablate[0].restore.call()
    saved=probe.subviewports()
    node_added.connect(added)
    node_removed.connect(removed)
    var h=SubViewport.new()
    root.add_child(h)
    print("NEW ",same())
    root.remove_child(h)
    print("REMOVED ",same())
    mv.add_child(h)
    print("READDED ",same())
    h.free()
    print("FREED ",same())
    for i in 5:
        var order=["walk","cache","find"]
        if i%2:order.reverse()
        for kind in order:
            measure(kind)
    node_added.disconnect(added)
    node_removed.disconnect(removed)
    if OS.get_environment("DUMP")=="yes":
        dump()
    mv.free()
    quit()

func added(n:Node):
    if n is SubViewport:saved.append(n)
func removed(n:Node):
    if n is SubViewport:saved.erase(n)
func same():
    var actual=probe.subviewports()
    if actual.size()!=saved.size():return false
    for x in actual:
        if not saved.has(x):return false
    return true
func measure(kind):
    var checksum=0
    var timings=[]
    for i in 240:
        var start=Time.get_ticks_usec()
        var result
        if kind=="walk":result=probe.subviewports()
        elif kind=="cache":result=saved.duplicate()
        else:result=root.find_children("*","SubViewport",true,false)
        for target in result:checksum+=int(target.render_target_update_mode)+1
        if i>=40:timings.append(Time.get_ticks_usec()-start)
    timings.sort()
    print("MEAS ",kind," ",checksum," ",timings[99]," ",timings[189])
func dump():
    var sky=SkyLineProbe.new(mv._field_node,mv._camera.global_position)
    var largest=0
    var nv=0
    var nt=0
    var nj=0
    var jobs=[]
    var times=[]
    while not sky._stack.is_empty():
        sky._job={}
        var n=sky._stack.pop_back()
        var t=Time.get_ticks_usec()
        sky._start(n)
        times.append(Time.get_ticks_usec()-t)
        var job=sky._job
        if job.get("kind","")!="vertices":continue
        largest=maxi(largest,job.count)
        nv+=job.count
        nt+=ceili(float(job.triangles)/job.triangle_stride)
        nj+=1
        jobs.append(job)
    times.sort()
    print("DUMP jobs=",nj," vertices=",nv," triangles=",nt," max=",largest," t95=",times[ceili(times.size()*0.95)-1]," tmax=",times[-1])
    var f=FileAccess.open(OS.get_environment("LOGDIR")+"/club.bin",FileAccess.WRITE)
    f.store_32(nj)
    f.store_float(sky.eye.x)
    f.store_float(sky.eye.y)
    f.store_float(sky.eye.z)
    for job in jobs:
        f.store_32(job.count)
        f.store_32(job.triangles)
        f.store_32(job.triangle_stride)
        f.store_buffer(job.vertices.to_byte_array())
        f.store_buffer(job.indices.to_byte_array())
    for pass_index in 6:
        sky.bins.fill(SkyLineProbe.EMPTY)
        var t=Time.get_ticks_usec()
        var chunks=0
        for job in jobs:
            for i in range(0,job.count,256):
                sky._run(job,i,mini(i+256,job.count))
                chunks+=1
            var tri={kind="triangles",source=job,indices=job.indices,stride=job.triangle_stride}
            for i in range(0,job.triangles,256*job.triangle_stride):
                sky._run(tri,i,mini(i+256*job.triangle_stride,job.triangles))
                chunks+=1
        print("SKY ",pass_index," ",Time.get_ticks_usec()-t," ",chunks," ",sky.bins.count(-1.57079637050629))
    f.store_buffer(sky.bins.to_byte_array())
    f.close()
    var scheduled=SkyLineProbe.new(mv._field_node,mv._camera.global_position)
    var steps=0
    while not scheduled.step(600):
        steps+=1
        scheduled.join()
    print("SCHEDULED batches=",steps," mesh-only equal=",scheduled.bins==sky.bins)
```

#### File `skyline.cpp`

```cpp
#include <algorithm>
#include <array>
#include <cassert>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <limits>
#include <vector>

using namespace std;
constexpr double pi=3.14159265358979323846, tau=2*pi;
constexpr int N=720;
using Bins=array<float,N>;
struct V { float x,y,z; };
struct Job { uint32_t nv,nt,step; vector<V> points; vector<uint32_t> indices; vector<float> az,el; };
static_assert(sizeof(V)==12);

void build(vector<Job>& jobs, V eye, Bins& bins) {
    bins.fill(float(-pi/2));
    for(auto& j:jobs){
        for(unsigned i=0;i<j.nv;i++){
            auto p=j.points[i];
            const float x=p.x-eye.x, y=p.y-eye.y, z=p.z-eye.z;
            const double d=sqrt(x*x+z*z);
            if(d<3 || !isfinite(x)||!isfinite(y)||!isfinite(z)){
                j.el[i]=numeric_limits<float>::quiet_NaN();
                continue;
            }
            double a=atan2(double(x),-double(z));
            if(a<0) a+=tau;
            j.az[i]=float(a);
            j.el[i]=float(atan2(double(y),d));
            auto& b=bins[int(floor(a/tau*N))%N];
            b=max(b,j.el[i]);
        }
        auto edge=[&](uint32_t i,uint32_t k){
            const double a=j.az[i];
            double s=j.az[k]-a;
            if(isnan(j.el[i])||isnan(j.el[k])) return;
            if(s>=pi) s-=tau;
            if(s< -pi) s+=tau;
            if(abs(s)>pi/6 || abs(s)<tau/N) return;
            double lo=a+min(s,0.), hi=lo+abs(s);
            for(int m=int(floor(lo/tau*N));m<=int(floor(hi/tau*N));++m){
                auto& b=bins[(m+N)%N];
                b=max(b,min(j.el[i],j.el[k]));
            }
        };
        for(uint32_t t=0;t<j.nt;t+=j.step){
            const auto* q=j.indices.data()+3*t;
            edge(q[0],q[1]);
            edge(q[1],q[2]);
            edge(q[2],q[0]);
        }
    }
}

int main(){
    ifstream f("club.bin",ios::binary);
    auto get=[&](auto& v){f.read(reinterpret_cast<char*>(&v),sizeof(v));assert(f);};
    uint32_t count;
    get(count);
    V eye;
    get(eye);
    vector<Job> jobs(count);
    for(auto& j:jobs){
        get(j.nv); get(j.nt); get(j.step);
        j.points.resize(j.nv);
        j.indices.resize(3*j.nt);
        j.az.resize(j.nv);
        j.el.resize(j.nv);
        for(auto& p:j.points) get(p);
        for(auto& i:j.indices){get(i); assert(i<j.nv);}
    }
    Bins ref,bins;
    get(ref);
    assert(f.peek()==EOF);
    vector<double> times;
    for(int r=0;r<=10;r++){
        auto before=chrono::steady_clock::now();
        build(jobs,eye,bins);
        double ms=chrono::duration<double,milli>(chrono::steady_clock::now()-before).count();
        if(r) times.push_back(ms);
        int unequal=0;
        double delta=0;
        for(int i=0;i<N;i++){
            if(ref[i]!=bins[i]) ++unequal;
            delta=max(delta,abs(double(ref[i])-bins[i]));
        }
        printf("run=%d ms=%.3f unequal=%d max_delta=%.9g\n",r,ms,unequal,delta);
        if(unequal) return 1;
    }
    sort(times.begin(),times.end());
    printf("median_ms=%.3f\n",(times[4]+times[5])/2);
}
```

</details>

<details>
<summary>Vehicle rendering and C++ comparisons</summary>

#### File `nitro_full.gd`

```gdscript
extends SceneTree
const Nitro = preload("res://vehicles/ground/monster_car_2_model.gd")
const N = 96
func tfbytes(t: Transform3D):
	return PackedVector3Array([t.basis.x,t.basis.y,t.basis.z,t.origin]).to_byte_array()
func _initialize():
	run.call_deferred()
func run():
	var v = Nitro.build()
	assert(v.ok)
	root.add_child(v.root)
	var samplers = v._draw_samplers
	var out = FileAccess.open(OS.get_cmdline_user_args()[0]+"/nitro_full.bin",FileAccess.WRITE)
	out.store_32(samplers.size())
	out.store_32(N)
	var axes = {}
	var corner_meshes = 0
	for grp in v._draw_wheel_groups:
		corner_meshes += grp.meshes.size()
	for s in samplers:
		var names = str(s.axis_names)
		axes[names] = axes.get(names,0)+1
		out.store_buffer(tfbytes(s.correction))
		out.store_32(s.offset)
		out.store_32(s.axis_names.size())
		for i in s.axis_names.size():
			out.store_32(v._draw_inputs.keys().find(s.axis_names[i]))
			out.store_double(s.low_values[i])
			out.store_double(s.steps[i])
			out.store_32(s.counts[i])
	print("unique ", samplers.size()," tracks ",v._draw_tracks.size()," wheel meshes ",corner_meshes," engine meshes ",v._draw_engine_nodes.size(), " ranges ", axes)
	var state = PackedFloat64Array()
	state.resize(33)
	state[6]=1.
	var moving = []
	var inputs = []
	var static_inputs = []
	var repeats = []
	for i in N:
		var tick = TAU*i/N
		for j in 4:
			state[13+j] = 0.034*sin(tick+j*0.83+0.295)
			state[25+j] = tick*6.3
		state[29]=.32*sin(tick+.1)
		moving.append(state.duplicate())
		assert(Nitro.draw(v,state,.087))
		inputs.append(v._draw_inputs.duplicate())
		for f in v._draw_inputs.values():
			out.store_double(f)
		for s in samplers:
			out.store_buffer(s.values.to_byte_array())
			out.store_buffer(tfbytes(s.pose))
		repeats.append(moving[0])
		static_inputs.append(inputs[0])
	out.close()
	var times = [[],[],[],[],[],[]]
	for j in 18:
		for k in 6:
			var mode = (j+k)%6
			var states = moving if mode!=2 and mode!=5 else repeats
			v._draw_samplers = [] if mode==1 else samplers
			var bytes = v._rig_bytes
			var t=Time.get_ticks_usec()
			if mode == 5:
				var last = null
				for current in states:
					if last == null or current != last:
						assert(Nitro.draw(v,current,.087))
						last = current
			elif mode <= 2:
				for current in states:
					assert(Nitro.draw(v,current,.087))
			elif mode == 3:
				for entry in inputs:
					for sampler in samplers:
						assert(Nitro._sample_compiled_track(sampler,bytes,entry))
			elif mode == 4:
				var last = {}
				for entry in static_inputs:
					if last != entry:
						for sampler in samplers:
							assert(Nitro._sample_compiled_track(sampler,bytes,entry))
						last = entry
			if j>0:
				times[mode].append(float(Time.get_ticks_usec()-t)/N)
	for arr in times:
		arr.sort()
		print("median us ", arr[8], ", range ", arr[0], "-", arr[-1])
	v.root.free()
	quit()
```

#### File `nitro_full.cc`

```cpp
#include <array>
#include <cassert>
#include <vector>
#include <iostream>
#include <fstream>
#include <algorithm>
#include <cmath>
#include <chrono>
#include <cstring>
using namespace std;
template <typename T> T read(ifstream& f) { T x; f.read((char*)&x, sizeof(T)); assert(f); return x; }
struct Axis { int idx; double lo,step; int count; };
using Mat=array<float,12>;
struct Track { Mat correction; int offset,n; Axis axis[2]; };

using Inputs=array<double,5>;
struct Frame { Inputs x; vector<Mat> ref; };
int decodes=0;
template<bool census,bool corrected>
void sample(vector<Mat>& out,const vector<Track>& tracks, const vector<float>& bake, const Inputs& x){
  for(unsigned i=0;i<tracks.size();i++){
    auto const& s = tracks[i]; int lo[2],hi[2]; double frac[2];
    for(int j=0;j<s.n;j++){
      auto a=s.axis[j];
      double pos=a.count>1?clamp((x[a.idx]-a.lo)/a.step,0.,double(a.count-1)):0.;
      lo[j]=int(pos); hi[j]=min(lo[j]+1,a.count-1); frac[j]=pos-lo[j];
    }
    auto& m=out[i];
    m.fill(0);
    for(int mask=0;mask<(1<<s.n);mask++){
      int idx=0; double w=1.;
      for(int j=0;j<s.n;j++){
        bool high=mask&(1<<j);
        w*=high?frac[j]:1.-frac[j];
        idx=idx*s.axis[j].count+(high?hi[j]:lo[j]);
      }
      if(w<=0.)continue;
      int pos=s.offset+idx*12;
      if constexpr(census){assert(pos>=0 && pos+12<=int(bake.size()));decodes+=12;}
      for(int k=0;k<12;k++)m[k]+=double(bake[pos+k])*w;
    }
    if constexpr(corrected){
      Mat tmp;
      auto& a=s.correction;
      for(int c=0;c<12;c+=3)for(int r=0;r<3;r++){
        tmp[c+r] = a[r]*m[c]+a[r+3]*m[c+1]+a[r+6]*m[c+2];
        if(c==9)tmp[c+r]+=a[c+r];
      }
      m=tmp;
    }
  }
}
int main(int argc,char**argv){
  if(argc!=2)return 2;
  ifstream f("nitro_full.bin",ios::binary), b(argv[1],ios::binary|ios::ate);
  if(!f || !b || b.tellg()<=0)return 2;
  vector<float> bake(b.tellg()/4); b.seekg(0); b.read((char*)bake.data(),bake.size()*4);assert(b);
  int n=read<int>(f), len=read<int>(f);
  vector<Track> tracks(n);
  for(auto& s:tracks){
    s.correction=read<Mat>(f); s.offset=read<int>(f)/4; s.n=read<int>(f); assert(s.n>=1&&s.n<=2);
    for(int i=0;i<s.n;i++){s.axis[i]={read<int>(f),read<double>(f),read<double>(f),read<int>(f)}; assert(s.axis[i].idx>=0&&s.axis[i].idx<5);}
  }
  vector<Frame> frames(len); vector<Mat> out(n);
  int rawerrors=0; int errors=0; double diff=0;
  for(auto& frame:frames){
    frame.x=read<Inputs>(f); frame.ref.resize(n);
    sample<true,false>(out,tracks,bake,frame.x); auto raw=out; sample<false,true>(out,tracks,bake,frame.x);
    for(int i=0;i<n;i++){
      auto original=read<Mat>(f); for(int k=0;k<12;k++) if(memcmp(&original[k],&raw[i][k],4)) rawerrors++; frame.ref[i]=read<Mat>(f);
      for(int j=0;j<12;j++){
        if(memcmp(&frame.ref[i][j],&out[i][j],4))errors++;
        diff=max(diff,abs(double(frame.ref[i][j])-out[i][j]));
      }
    }
  }
  cout<<"frames "<<len<<" tracks "<<n<<" components "<<n*len*12<<" raw errors "<<rawerrors<<" corrected mismatches "<<errors<<" max abs "<<diff<<" decodes "<<decodes<<" mean "<<double(decodes)/len<<endl;
  vector<double> times; double sum=0;
  for(int round=0;round<18;round++){
    auto start=chrono::steady_clock::now();
    for(int it=0;it<100;it++)for(auto const& frame:frames){
      sample<false,true>(out,tracks,bake,frame.x);
      asm volatile("" : : "r"(out.data()) : "memory");
      sum+=out[it%n][it%12];
    }
    if(round)times.push_back(chrono::duration<double,micro>(chrono::steady_clock::now()-start).count()/(len*100));
  }
  sort(times.begin(),times.end());
  cout<<"full us "<<times[8]<<" range "<<times[0]<<"-"<<times[16]<<" sum "<<sum<<endl;
}
```

#### File `damage.gd`

```gdscript
extends SceneTree
const Nitro = preload("res://vehicles/ground/monster_car_2_model.gd")
const MT8 = preload("res://vehicles/ground/mt8_model.gd")
const Damage = preload("res://vehicles/ground/ground_damage_view.gd")
func _initialize():
	run.call_deferred()
func run():
	for adapter in [MT8, Nitro]:
		var v = adapter.build()
		assert(v.ok)
		root.add_child(v.root)
		var d = Damage.new()
		assert(d.prepare(v))
		var meshes = []
		var total = 0
		var triangles = 0
		for i in d._base_arrays.size():
			var verts = d._base_arrays[i][Mesh.ARRAY_VERTEX].size()
			var indices = d._base_arrays[i][Mesh.ARRAY_INDEX]
			var count = indices.size() if indices != null else verts
			meshes.append([verts, count / 3, d._surface_deformable[i]])
			if d._surface_deformable[i]:
				total += verts
				triangles += count/3
		print(v.root.name, " meshes ", meshes, " total deformable ", total, " triangles ", triangles)
		var damaged = {"body_front_damage":.1}
		assert(d.update(damaged))
		var costs = []
		var same = []
		var mesh_only = []
		var deformation = []
		var normals = []
		for i in 15:
			damaged.body_front_damage = 0.15 if i % 2 == 0 else 0.1
			var t = Time.get_ticks_usec()
			assert(d.update(damaged))
			costs.append(Time.get_ticks_usec()-t)
			t = Time.get_ticks_usec()
			for j in 100:
				assert(d.update(damaged))
			same.append((Time.get_ticks_usec()-t)/100.)
			var flags = d._surface_deformable.duplicate()
			flags.fill(false)
			var input = PackedFloat64Array([damaged.body_front_damage,0,0,0,0])
			t = Time.get_ticks_usec()
			var staged = d._make_mesh(d._source_mesh, d._base_arrays, d._surface_primitives, d._surface_formats, d._surface_names, d._surface_materials, flags, input)
			mesh_only.append(Time.get_ticks_usec()-t)
			var cost_d = 0
			var cost_n = 0
			for j in d._base_arrays.size():
				if not d._surface_deformable[j]: continue
				var data = d._base_arrays[j]
				var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX].duplicate()
				t = Time.get_ticks_usec()
				for k in vertices.size():
					vertices[k] = d._dent_vertex(vertices[k],input)
				cost_d += Time.get_ticks_usec()-t
				var ids = data[Mesh.ARRAY_INDEX] if data[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				t = Time.get_ticks_usec()
				var ns = d._recalculate_normals(vertices,ids)
				cost_n += Time.get_ticks_usec()-t
			deformation.append(cost_d)
			normals.append(cost_n)
		for a in [costs, same, mesh_only, deformation, normals]:
			a.sort()
			print("median us ", a[7], ", range ", a[0], "-", a[-1])
		v.root.free()
	quit()
```

#### File `dent_export.gd`

```gdscript
extends SceneTree
const Nitro = preload("res://vehicles/ground/monster_car_2_model.gd")
const MT8 = preload("res://vehicles/ground/mt8_model.gd")
const Damage = preload("res://vehicles/ground/ground_damage_view.gd")
func _initialize():
	run.call_deferred()
func run():
	for adapter in [MT8, Nitro]:
		var v = adapter.build()
		assert(v.ok)
		root.add_child(v.root)
		var d = Damage.new()
		assert(d.prepare(v))
		var out = FileAccess.open(OS.get_cmdline_user_args()[0]+"/"+str(v.root.name)+"_all.bin",FileAccess.WRITE)
		var basis = d._damage_basis
		var inv = d._inverse_damage_basis
		out.store_buffer(PackedVector3Array([basis.x,basis.y,basis.z,inv.x,inv.y,inv.z,d._body_bounds.position,d._body_bounds.size]).to_byte_array())
		out.store_32(d._surface_deformable.count(true))
		for i in d._base_arrays.size():
			if not d._surface_deformable[i]: continue
			var vert = d._base_arrays[i][Mesh.ARRAY_VERTEX]
			var ids = d._base_arrays[i][Mesh.ARRAY_INDEX]
			if ids==null: ids=PackedInt32Array()
			out.store_32(vert.size())
			out.store_32(ids.size())
			out.store_buffer(vert.to_byte_array())
			if ids.size()>0: out.store_buffer(ids.to_byte_array())
			for channels in [[.1,0,0,0,0],[.15,0,0,0,0],[.8,.6,.95,.52,.9],[1,1,1,1,1],[0,0,0,0,0]]:
				var input=PackedFloat64Array(channels)
				var dest=vert.duplicate()
				for j in vert.size(): dest[j]=d._dent_vertex(vert[j],input)
				var ns=d._recalculate_normals(dest,ids)
				out.store_buffer(dest.to_byte_array())
				out.store_buffer(ns.to_byte_array())
		out.close()
		v.root.free()
	quit()
```

#### File `dent.cc`

```cpp
#include <algorithm>
#include <vector>
#include <chrono>
#include <cmath>
#include <array>
#include <cstring>
#include <cassert>
#include <fstream>
#include <iostream>
using namespace std;
struct V {float x,y,z;
 V operator+(V b)const{return {x+b.x,y+b.y,z+b.z};}
 V operator-(V b)const{return {x-b.x,y-b.y,z-b.z};}
 V operator*(float c)const{return {x*c,y*c,z*c};}
 float norm()const{return x*x+y*y+z*z;}
 V unit()const{auto m=sqrtf(norm());return norm()>1e-12?V{x/m,y/m,z/m}:*this;}
 V cross(V b)const{return {y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x};}
};
struct M {V x,y,z; V operator*(V v)const{return x*v.x+y*v.y+z*v.z;}};
struct Meta {M basis,inv; V lo,span;};
template<class T>T read(ifstream& f){T t;f.read((char*)&t,sizeof(T));assert(f);return t;}
template<class T>vector<T> data_in(ifstream& f,int n){vector<T> v(n); f.read((char*)v.data(),sizeof(T)*n);assert(f);return v;}
struct Surface {vector<V> orig,v,n; vector<int> indices; array<vector<V>,5> refs,ns;};
double fall(double d,double r){double t=clamp(1.-max(0.,d)/r,0.,1.);return t*t*(3.-2.*t);}
void front(vector<Surface>& surfaces,Meta m,array<double,5> damage){
 auto hi=m.lo+m.span;
 double xmid=.5*(double(m.lo.x)+hi.x);
 for(auto& s:surfaces){
  for(size_t i=0;i<s.orig.size();i++){
   V p=m.basis*s.orig[i];
   double zmid=.5*(double(m.lo.z)+hi.z);
   V offset{};
   double mid_x=fall(abs(p.x-xmid),m.span.x*.52);
   double mid_z=fall(abs(p.z-zmid),m.span.z*.72);
   if(damage[0]>0)offset=offset+V{0,-.0035f,.014f}*float(damage[0])*float(fall(double(p.z)-m.lo.z,m.span.z*.36)*mid_x);
   if(damage[1]>0)offset=offset+V{0,-.0035f,-.014f}*float(damage[1])*float(fall(double(hi.z)-p.z,m.span.z*.36)*mid_x);
   if(damage[2]>0)offset=offset+V{.014f,-.00252f,0}*float(damage[2])*float(fall(double(p.x)-m.lo.x,m.span.x*.24)*mid_z);
   if(damage[3]>0)offset=offset+V{-.014f,-.00252f,0}*float(damage[3])*float(fall(double(hi.x)-p.x,m.span.x*.24)*mid_z);
   if(damage[4]>0)offset=offset+V{0,.014f,0}*float(damage[4])*float(fall(double(p.y)-m.lo.y,m.span.y*.32));
   double length=sqrtf(offset.norm());
   if(length>.014)offset=offset*float(.014/length);
   s.v[i]=m.inv*(p+offset);
  }
  fill(s.n.begin(),s.n.end(),V{});
  auto accumulate=[&](int a,int b,int c){
   auto f=(s.v[b]-s.v[a]).cross(s.v[c]-s.v[a]);
   s.n[a]=s.n[a]+f; s.n[b]=s.n[b]+f; s.n[c]=s.n[c]+f;
  };
  if(s.indices.size()>=3){for(int i=0;i+2<s.indices.size();i+=3)accumulate(s.indices[i],s.indices[i+1],s.indices[i+2]);}
  else for(int i=0;i+2<s.v.size();i+=3)accumulate(i,i+1,i+2);
  for(auto& n:s.n)n=n.unit();
 }
}
int main(){
 for(auto id:{"BisonteMT8","MonsterCar2Visual"}){
  ifstream f(string(id)+"_all.bin",ios::binary); auto meta=read<Meta>(f);
  vector<Surface> surfaces(read<int>(f));
  for(auto& s:surfaces){
   int n=read<int>(f), m=read<int>(f);
   s.orig=data_in<V>(f,n); s.v.resize(n); s.n.resize(n); s.indices=data_in<int>(f,m);
   for(auto i:s.indices)assert(i>=0&&i<n);
   for(int j=0;j<5;j++){s.refs[j]=data_in<V>(f,n);s.ns[j]=data_in<V>(f,n);}
  }
  array<double,5> cases[5]={{.1,0,0,0,0},{.15,0,0,0,0},{.8,.6,.95,.52,.9},{1,1,1,1,1},{0,0,0,0,0}};
  double dp=0,dn=0;int pe=0,ne=0,count=0;
  for(int j=0;j<5;j++){
   front(surfaces,meta,cases[j]);
   for(auto& s:surfaces)for(int i=0;i<s.v.size();i++){
    auto p=s.v[i], q=s.refs[j][i], n=s.n[i], z=s.ns[j][i];
    count++; if(memcmp(&p,&q,12))pe++; if(memcmp(&n,&z,12))ne++;
    dp=max(dp,sqrt(double((p-q).norm())));dn=max(dn,sqrt(double((n-z).norm())));
   }
  }
  vector<double> times;
  for(int j=0;j<16;j++){
   auto start=chrono::steady_clock::now();
   for(int i=0;i<100;i++){
    front(surfaces,meta,cases[i%2]);
    asm volatile("" : : "r"(surfaces.data()) : "memory");
   }
   if(j)times.push_back(chrono::duration<double,micro>(chrono::steady_clock::now()-start).count()/100.);
  }
  sort(times.begin(),times.end());
  cout<<id<<" n="<<count<<" position mismatch="<<pe<<" normal mismatch="<<ne<<" dp="<<dp<<" dn="<<dn<<" median us "<<times[7]<<endl;
 }
}
```

</details>

<details>
<summary>Flight shell and light trails</summary>

#### File `shell.gd`

```gdscript
extends SceneTree
const Builder = preload("res://render/airplane.gd")
const Detail = preload("res://render/aircraft_detail.gd")
const Shell = preload("res://render/aircraft_flight_shell.gd")
var camera
func _initialize():
	run.call_deferred()
func view(shell, error):
	var low := 0.06
	var high := 4000.0
	for i in 60:
		camera.position = Vector3(0.0, 0.0, (low+high)*.5)
		if shell.view_error(camera, root) < error: low = camera.position.z
		else: high = camera.position.z
	return high
func run():
	root.size = Vector2i(1920,1080)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	Detail.apply(self, {"aircraft_detail":"balanced"})
	var model = Builder.build("extra-300-electric")
	var plane = model.root
	var shell = Shell.of(plane)
	root.add_child(plane)
	Builder.prepare_flight_view(model)
	print(shell.stats)
	var near = view(shell, Shell.BASE_ERROR_M * .5)
	var mid = view(shell, Shell.BASE_ERROR_M * 1.3)
	var far = view(shell, .05)
	print("z values ",near," / ",mid," / ",far)
	var kinds = [0,0,0,0]
	var nodes = {}
	for b in shell._batches:
		kinds[b.kind] += 1
		nodes[b.carrier] = true
	var surfaces = 0
	for entry in shell._covered_materials:
		surfaces += entry.size()
	print("batch kinds ",kinds,", distinct nodes ", nodes.size(),", actual materials ",surfaces)
	var groups = [[],[],[],[],[],[]]
	camera.position.z=far
	shell._process(.016)
	assert(shell.active and shell.flat)
	shell._frames_to_check = 120
	for i in 120*31:
		plane.position.x = .2*cos(i*.05)
		var next = 1 if shell._frames_to_check==1 else 0
		var t = Time.get_ticks_usec()
		shell._process(.016)
		groups[next].append(Time.get_ticks_usec()-t)
		assert(shell.active and shell.flat)
	for i in 51:
		var j = 2
		for z in [mid,far,near,far]:
			camera.position.z=z
			shell._frames_to_check = 120
			var t = Time.get_ticks_usec()
			shell._process(.016)
			groups[j].append(Time.get_ticks_usec()-t)
			assert(shell.active==(z!=near) and shell.flat==(z==far))
			j += 1
	for g in groups:
		g.sort()
		print("calls ",g.size(), " us median ",g[g.size()/2], " range ",g[0],"-",g[-1])
	plane.free()
	quit()
```

#### File `shell_shard.gd`

```gdscript
extends SceneTree
const Builder = preload("res://render/airplane.gd")
const Detail = preload("res://render/aircraft_detail.gd")
const Shell = preload("res://render/aircraft_flight_shell.gd")
var camera
func _initialize():
	run.call_deferred()
func view(shell, error):
	var low := 0.06
	var high := 4000.0
	for i in 60:
		camera.position = Vector3(0.0, 0.0, (low+high)*.5)
		if shell.view_error(camera, root) < error: low = camera.position.z
		else: high = camera.position.z
	return high
func run():
	root.size = Vector2i(1920,1080)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	Detail.apply(self, {"aircraft_detail":"balanced"})
	var model = Builder.build("extra-300-electric")
	var plane = model.root
	var shell = Shell.of(plane)
	root.add_child(plane)
	Builder.prepare_flight_view(model)
	print(shell.stats)
	var near = view(shell, Shell.BASE_ERROR_M * .5)
	var mid = view(shell, Shell.BASE_ERROR_M * 1.3)
	var far = view(shell, .05)
	print("z values ",near," / ",mid," / ",far)
	var kinds = [0,0,0,0]
	var nodes = {}
	for b in shell._batches:
		kinds[b.kind] += 1
		nodes[b.carrier] = true
	var surfaces = 0
	for entry in shell._covered_materials:
		surfaces += entry.size()
	print("batch kinds ",kinds,", distinct nodes ", nodes.size(),", actual materials ",surfaces)
	var groups = [[],[]]
	camera.position.z=far
	shell._process(.016)
	assert(shell.active and shell.flat)
	var covered: Array[MeshInstance3D] = shell._covered
	var materials: Array[Array] = shell._covered_materials
	var observed := {}
	for j in 35:
		for i in 120:
			var start = i*covered.size()/120
			var end = (i+1)*covered.size()/120
			var time=Time.get_ticks_usec()
			assert(partial(covered,materials,start,end))
			groups[0].append(Time.get_ticks_usec()-time)
			for idx in range(start,end):
				observed[idx] = observed.get(idx,0)+1
		var time=Time.get_ticks_usec()
		assert(shell._materials_current())
		groups[1].append(Time.get_ticks_usec()-time)
	assert(observed.size()==covered.size())
	for k in observed: assert(observed[k]==35)
	for g in groups:
		g.sort()
		print("calls ",g.size(), " us median ",g[g.size()/2], " range ",g[0],"-",g[-1])
	for k in [0,125,250]:
		var mi = covered[k]
		var orig=mi.get_surface_override_material(0)
		mi.set_surface_override_material(0,mi.get_active_material(0).duplicate())
		var rejected=0
		for i in 120:
			if not partial(covered,materials,i*covered.size()/120,(i+1)*covered.size()/120): rejected+=1
		assert(rejected==1)
		assert(not shell._materials_current())
		mi.set_surface_override_material(0,orig)
		assert(shell._materials_current())
	print("OK")
	plane.free()
	quit()
func partial(_covered:Array[MeshInstance3D],_covered_materials:Array[Array],start:int,end:int)->bool:
	for index in range(start,end):
		var mi := _covered[index]
		if not is_instance_valid(mi) or mi.mesh == null or mi.material_override != null \
				or mi.mesh.get_surface_count() != _covered_materials[index].size():
			return false
		for surface in _covered_materials[index].size():
			if mi.get_active_material(surface) != _covered_materials[index][surface]: return false
	return true
```

#### File `vfx2.gd`

```gdscript
extends SceneTree
const Rig := preload("res://render/lighting/aircraft_lighting_rig_3d.gd")
const Profile := preload("res://render/lighting/lighting_profile.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const AircraftLights := preload("res://render/world/aircraft_lights.gd")
const Clock := preload("res://render/shader_clock.gd")
class Trial extends "res://render/lighting/lighting_vfx.gd":
	func _update_trail(pool: Dictionary, seconds: float, exposure: float, distance_fade: float,
			head_position := Vector3.ZERO, head_active := false) -> void:
		var material: ShaderMaterial = pool.get("material")
		_set_exposure(material, pool, exposure)
		var samples: Array = pool.get("samples", [])
		var life := maxf(0.001, float(pool.get("lifetime_s", 0.6)))
		while not samples.is_empty():
			var first: Dictionary = samples[0]
			var first_time := float(first.get("time", seconds))
			if not is_finite(first_time) or seconds - first_time > life:
				samples.pop_front()
			else:
				break
		pool["samples"] = samples
		var camera_position := _camera_position()
		var transforms: Array[Transform3D] = []
		var colors: Array[Color] = []
		var live_bounds := AABB()
		var has_live_bounds := false
		var history_segments := maxi(0, samples.size() - 1)
		var head_segment := false
		if head_active and head_position.is_finite():
			pool["trail_head_position"] = head_position
			pool["trail_head_time"] = seconds
			pool["trail_head_valid"] = true
		var rendered_head: Variant = pool.get("trail_head_position", Vector3.ZERO)
		var rendered_head_time := float(pool.get("trail_head_time", -INF))
		var rendered_head_active: bool = bool(pool.get("trail_head_valid", false)) \
			and rendered_head is Vector3 and rendered_head.is_finite() and is_finite(rendered_head_time) \
			and seconds >= rendered_head_time and seconds - rendered_head_time <= life
		if not rendered_head_active:
			_clear_trail_head(pool)
		if rendered_head_active and not samples.is_empty():
			var last_sample: Dictionary = samples[-1]
			var last_position: Variant = last_sample.get("position", Vector3.ZERO)
			if last_position is Vector3 and last_position.is_finite() and rendered_head is Vector3:
				var head_length: float = last_position.distance_to(rendered_head)
				head_segment = is_finite(head_length) and head_length >= 0.001 and head_length <= 5.0
		var segment_count := history_segments + int(head_segment)
		var first_segment := maxi(0, segment_count - MAX_TRAIL_SEGMENTS)
		# FW-RGB-11 U12: invert the world root once per live trail, after the fade guard, instead of per segment.
		var has_world_root := is_instance_valid(_world_root)
		var inverse_ready := false
		var world_to_local := Transform3D.IDENTITY
		for segment_index in range(first_segment, segment_count if distance_fade > 0.0 else first_segment):
			var before: Dictionary
			var after: Dictionary
			var from_value: Variant
			var to_value: Variant
			var after_time: float
			if segment_index < history_segments:
				before = samples[segment_index]
				after = samples[segment_index + 1]
				from_value = before.get("position", Vector3.ZERO)
				to_value = after.get("position", Vector3.ZERO)
				after_time = float(after.get("time", seconds))
			else:
				before = samples[-1]
				from_value = before.get("position", Vector3.ZERO)
				to_value = rendered_head
				after_time = rendered_head_time
			if not (from_value is Vector3) or not from_value.is_finite() \
					or not (to_value is Vector3) or not to_value.is_finite() or not is_finite(after_time):
				continue
			var from: Vector3 = from_value
			var to: Vector3 = to_value
			var delta := to - from
			var length := delta.length()
			if not is_finite(length) or length < 0.001 or length > 5.0:
				continue
			var tangent := delta / length
			var midpoint := (from + to) * 0.5
			var side := (camera_position - midpoint).cross(tangent)
			if side.length_squared() < 1e-8:
				side = Vector3.UP.cross(tangent)
			if side.length_squared() < 1e-8:
				side = Vector3.RIGHT.cross(tangent)
			side = side.normalized()
			var normal := tangent.cross(side).normalized()
			var fade := clampf(1.0 - maxf(0.0, seconds - after_time) / life, 0.0, 1.0)
			fade *= float(pool.get("intensity", 0.5)) * _gain * distance_fade
			if fade <= 0.0:
				continue
			var basis := Basis(tangent * length, side * TRAIL_BASE_WIDTH_M, normal)
			var local_transform := Transform3D(basis, midpoint)
			if has_world_root:
				if not inverse_ready:
					world_to_local = _world_root.global_transform.affine_inverse()
					inverse_ready = true
				local_transform = world_to_local * local_transform
			if not local_transform.is_finite():
				continue
			var segment_bounds := local_transform * EFFECT_QUAD_LOCAL_AABB
			if not segment_bounds.is_finite():
				continue
			segment_bounds = segment_bounds.grow(TRAIL_MAX_WIDTH_BOUNDS_PAD_M)
			transforms.append(local_transform)
			live_bounds = segment_bounds if not has_live_bounds else live_bounds.merge(segment_bounds)
			has_live_bounds = true
			colors.append(Color(GOLD.r, GOLD.g, GOLD.b, fade))
		pool["visual_transforms"] = transforms
		pool["visual_colors"] = colors
		pool["visual_bounds"] = live_bounds if has_live_bounds else AABB()
		pool["live_visual_count"] = transforms.size()
		_write_pool_visuals(pool)
func _initialize():
	run.call_deferred()
func run():
	Policy.apply({"aircraft_lighting_quality":"high"})
	Clock.register()
	Clock.update(0.,Vector3.ZERO)
	var world := World3D.new()
	var view := SubViewport.new()
	view.size=Vector2i(1920,1080)
	view.world_3d=world
	root.add_child(view)
	var stage:= Node3D.new()
	view.add_child(stage)
	var camera:= Camera3D.new()
	camera.current = true
	stage.add_child(camera)
	var aircraft := _make_aircraft(stage,"ProbeAircraft")
	aircraft.position=Vector3(0,0,-1.65)
	var kit:= AircraftLights.attach(aircraft)
	for strip in Rig.STRIP_NAMES:
		if not kit.has_node(strip): _add_test_strip(kit,strip)
	var p:= Profile.preset("festival")
	for entry in p.effects:
		entry.kind="trail"
		entry.lifetime_ticks=480
	var rig=Rig.new()
	stage.add_child(rig)
	var cfg=rig.configure(aircraft,p)
	print("configuration ",cfg)
	assert(cfg.ok)
	await process_frame
	var vfx = rig._vfx
	var tm = {"distance_m":1.65,"effects_allowed":true,"exposure":1.0,"maneuver":.65}
	var t = 0.
	for i in 157:
		t=i/60.
		aircraft.position.x=.16*sin(8.*t)
		aircraft.position.y=.14*cos(8.*t)
		rig.advance(t,tm)
	for pool in vfx._effects:
		print("pool ",pool.kind," ",pool.samples.size()," samples ", pool.live_visual_count, " instances ",pool.instance.multimesh.instance_count," writes ",pool.gpu_instance_writes)
	print("lod ", vfx._lod_birth_density)
	var alt=Trial.new()
	alt._world_root=vfx._world_root
	alt._root=vfx._root
	alt._gain=vfx._gain
	var groups = [[],[],[],[]]
	var pools=vfx._effects
	for j in 14:
		for k in 4:
			var mode = (j+k)%4
			var src = alt if mode==3 else vfx
			var fade = 1. if mode<2 else 0.
			for pool in pools:
				src._update_trail(pool,t,1.,fade,pool.anchor.global_position,true)
			var time=Time.get_ticks_usec()
			for i in 120:
				for pool in pools:
					if mode==1:
						src._write_pool_visuals(pool)
					else:
						src._update_trail(pool,t,1.,fade,pool.anchor.global_position,true)
			if j>0: groups[mode].append(float(Time.get_ticks_usec()-time)/120.)
	for pool in pools:
		var control=pool.duplicate(true)
		var test=pool.duplicate(true)
		for i in 155:
			var fade=0.0 if i<35 or i>85 else 1.0
			var seconds=t+i*.016
			vfx._update_trail(control,seconds,1.,fade)
			alt._update_trail(test,seconds,1.,fade)
			for key in ["samples","trail_head_position","trail_head_time","trail_head_valid","visual_transforms","visual_colors","visual_bounds","live_visual_count"]:
				assert(test[key]==control[key])
	print("155 two-pool residual updates equal")
	for g in groups:
		g.sort()
		print("us median ",g[g.size()/2]," range ",g[0],"-",g[-1])
	rig.dispose()
	view.free()
	quit()
func _make_aircraft(parent: Node3D, node_name: String) -> Node3D:
	var aircraft := Node3D.new()
	aircraft.name = node_name
	parent.add_child(aircraft)
	var body := MeshInstance3D.new()
	body.name = "Body"
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.12, 0.9)
	body.mesh = box
	aircraft.add_child(body)
	return aircraft
func _add_test_strip(kit: Node3D, node_name: String) -> void:
	var material := ShaderMaterial.new()
	material.shader = load("res://render/world/led_strip.gdshader")
	material.set_shader_parameter("light_color", Color("#20B8FF"))
	material.set_shader_parameter("radiance", 0.25)
	material.set_shader_parameter("face_dir", Vector3.DOWN)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.02)
	quad.material = material
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	mesh.mesh = quad
	mesh.position = Vector3(-0.15 if node_name.ends_with("left") else 0.15, -0.08, 0.0)
	kit.add_child(mesh)
```

</details>

<details>
<summary>Glare, rain, clouds and ray tracing</summary>

#### File `eye.gd`

```gdscript
extends SceneTree
const Glare = preload("res://render/landscape_upgrade/sun_glare.gd")
const Atmos = preload("res://render/atmosphere.gd")
const Clock = preload("res://render/shader_clock.gd")
func _initialize() -> void:
	call_deferred("execute")
func execute() -> void:
	var port := SubViewport.new()
	port.size = Vector2i(1920,1080)
	root.add_child(port)
	var cam := Camera3D.new()
	cam.set_meta("openrc_optics","eye")
	port.add_child(cam)
	cam.make_current()
	Clock.register()
	var env := Atmos.environment()
	var mat = env.sky.sky_material
	var d:Vector3=mat.get_shader_parameter("disc_dir")
	print("Sun ",d," FOV orientation ",cam.keep_aspect)
	var glare = Glare.attach(port,env)
	for fov in [50.,6.]:
		cam.fov=fov
		for angle in [0., 16., 19., 20., 21., 22., 30.,45.]:
			var view := Vector3(d.x,sqrt(d.x*d.x+d.z*d.z)*tan(deg_to_rad(angle)),d.z).normalized()
			cam.look_at(view,Vector3.UP)
			glare.rest()
			var enabled=0
			for j in 61:
				Clock.update(j/60.)
				glare._process(0.)
				if glare._after_layer.visible:enabled+=1
			var p=glare._after_material.get_shader_parameter("patches")[0]
			var x = maxf(-p.y,0.)/p.z
			print([fov,angle,enabled,glare._after_layer.get_child(0).size,p,x, -0.5*pow(x,4),glare.visible])
	port.free()
	quit()
```

#### File `probe.gd`

```gdscript
extends SceneTree
const Glare = preload("res://render/landscape_upgrade/sun_glare.gd")
const Atmos = preload("res://render/atmosphere.gd")
const Lens = preload("res://render/lens/lens_stack.gd")
const Settings = preload("res://render/lens/lens_settings.gd")
func _initialize() -> void:
	call_deferred("execute")
func execute() -> void:
	var port := SubViewport.new()
	port.size = Vector2i(1920,1080)
	root.add_child(port)
	var cam := Camera3D.new()
	cam.fov = 60
	cam.set_meta("openrc_optics","lens")
	port.add_child(cam)
	cam.make_current()
	var env := Atmos.environment()
	var mat = env.sky.sky_material
	var glare = Glare.attach(port,env)
	for uv in [Vector2(1.5,1.5),Vector2(1.2,1.2),Vector2(1.05,1.05),Vector2(0.5,0.5),Vector2(0.9,0.9)]:
		var dir := cam.project_ray_normal(Vector2(uv.x,1-uv.y)*Vector2(port.size))
		mat.set_shader_parameter("disc_dir",dir)
		mat.set_shader_parameter("sun_dir",dir)
		glare._process(0.)
		var axis = Vector2(0.5,0.5)-uv
		var first = uv+axis*0.45
		var last = uv+axis*2.1
		var r = Vector2(9./16.,1.)*0.06+Vector2(2.,2.)/Vector2(port.size)
		var a = (first.min(last)-r).clamp(Vector2.ZERO,Vector2.ONE)
		var b = (first.max(last)+r).clamp(Vector2.ZERO,Vector2.ONE)
		var inside = uv.min(Vector2.ONE-uv)
		var edge = smoothstep(-.1,.15,minf(inside.x,inside.y))
		print([uv,dir,cam.unproject_position(dir*1000.)/Vector2(port.size),rad_to_deg(Vector3.FORWARD.angle_to(dir)),glare.visible,glare._secondary.is_visible_in_tree(),glare._secondary_material.get_shader_parameter("source_scale"),glare._secondary_material.get_shader_parameter("horizon_prior"),a,b,(b-a).x*(b-a).y,edge])
	var sun := DirectionalLight3D.new()
	port.add_child(sun)
	for tier in ["low","medium","high","ultra"]:
		for speed in [30.,0.]:
			var lens = Lens.new()
			port.add_child(lens)
			var config = Settings.resolve({"lens-effects":tier},true)
			print("configured ",tier,", ",speed,": ",lens.configure({"camera":cam,"sun":sun,"settings":config,"view_provider":func():return "fpv","sky_provider":func():return "prestorm"}))
			var full=0
			var empty=0
			var independent=0
			for i in 600:
				cam.position.z -= speed/60.
				lens.advance(1./60.,i/60.,false)
				if i>=60 and lens._film.is_visible_in_tree():
					full+=1
					var wet = lens._film_material.get_shader_parameter("wetness")
					var strength = lens._film_material.get_shader_parameter("sun_strength")
					if wet<.15 and strength==0. and lens._dust==0 and lens._oil==0 and lens._pulse==0 and not lens._blood_active:
						empty+=1
						if not lens._drops_node.visible and not lens._stamps_node.visible: independent+=1
			print([full,empty,independent,lens._wetness,lens._film.size,lens._camera_velocity])
			lens.free()
	port.free()
	quit()
```

#### File `cloud.gd`

```gdscript
extends SceneTree
const Atmos = preload("res://render/atmosphere.gd")
const Clock = preload("res://render/shader_clock.gd")
const Preset = preload("res://environment/sky_appearance_config.gd")
const SceneDetail = preload("res://render/scene_detail.gd")
func _initialize() -> void:
	call_deferred("execute")
func execute() -> void:
	Clock.register()
	for detail in ["low","medium","high","extreme"]:
		SceneDetail.set_preference(detail)
		for id in ["prestorm","classic","clear","overcast","electrical_storm"]:
			var applied = Atmos.configure_appearance(Preset.for_preset(id))
			var mat = Atmos.sky_material()
			print([detail,id,applied,mat.get_shader_parameter("cirrus_strength"),mat.get_shader_parameter("layered_appearance"),mat.get_shader_parameter("appearance_layer_count"),mat.get_shader_parameter("appearance_layer_motion")])
	quit()
```

#### File `marks.gd`

```gdscript
extends SceneTree
const FieldBuilder=preload("res://render/field.gd")
const FieldLoader=preload("res://data/field_loader.gd")
const Pilot=preload("res://render/pilot_camera.gd")
const Aircraft=preload("res://render/airplane.gd")
const ProjectionTags=preload("res://render/projected_shadow.gd")
const Shadow=preload("res://render/shadow_settings.gd")
const Spec=preload("res://spec.gd")
const Static=preload("res://render/ray_tracing/static_casters.gd")
const Scene=preload("res://render/ray_tracing/engine_scene.gd")
const Detail=preload("res://render/scene_detail.gd")
class Monitor extends "res://render/ray_tracing/controller.gd":
	var allow=true
	var excluded:RID
	var hits:Dictionary={}
	var yes={}
	var misses=0
	var statuses=0
	func _engine_has(method:StringName)->bool:
		return method in [EngineScene.IS_TRACED,EngineScene.MARK,EngineScene.ENABLE,EngineScene.OWNERSHIP]
	func _engine(method:StringName,arguments:Array=[])->Variant:
		if method==EngineScene.MARK:
			if arguments[1]: yes[arguments[0]]=true
			else: yes.erase(arguments[0])
		if method==EngineScene.IS_TRACED:
			var k:RID=arguments[0]
			hits[k]=int(hits.get(k,0))+1
			if not yes.has(k): misses+=1
			return yes.has(k)
		return null
	func _engine_status()->Dictionary:
		statuses+=1
		return {enabled=true,active=true,engine_scene=true,engine_scene_available=true,tlas_instances=20,multimesh_batches=1,multimesh_items_dropped=0,skipped_multimesh=0}
func _initialize() -> void:
	call_deferred("execute")
func execute()->void:
	Shadow.apply({"shadow_technique":"auto"})
	print("runtime ",Shadow.effective())
	Detail.set_preference("high")
	var field=FieldLoader.load_from().field
	var world=FieldBuilder.build(field,Spec.ATMOSPHERE.duplicate(true))
	var ac=Aircraft.build()
	ProjectionTags.tag_articulation(ac)
	var cam=Pilot.create(root,field.pilot)
	var sun=DirectionalLight3D.new()
	root.add_child(sun)
	Shadow.apply_sun(sun,true)
	root.add_child(world)
	root.add_child(ac.root)
	await process_frame
	await process_frame
	print("sun ",sun.shadow_enabled, " field ",world.name," aircraft ",ac.root.name)
	Static.coverage_api=true
	for answer in ["auto","native","auto"]:
		Shadow.apply({"shadow_technique":answer})
		world.get_meta("shadow_field_policy").apply_shadow_policy(true)
		var c=Monitor.new()
		root.add_child(c)
		c.world_root=world
		c._model=ac.root
		c._camera=cam
		c._sun=sun
		c.world_casters=true
		c.trace_whole_field=true
		c.caster_scene="engine"
		c.integrated=true
		c.allow=answer!="no"
		print("resolved ",c._resolve_caster_scene())
		c._prepare_static()
		print("sources ",c._source_states.size()," src nodes ",c._source_states.map(func(s):return [s.source.get_ref().name,s.nodes.size()]))
		if answer=="one_false" and not c._source_states.is_empty():
			c.excluded=c._source_states[0].nodes[0].get_ref().get_instance()
		c._engine_scene=Scene.new()
		c._engine_scene.engine=c._engine
		c.state=c.State.BINDING
		c._bound=true
		for t in 3:
			c._pre_draw()
		print("Before ",answer," state ",c.state," ",c._describe_ownership())
		print("exclusive ", c._exclusive_wanted(), " projected ",world.get_meta("shadow_field_policy").projected_cues_shown())
		for entry in c._source_states:
			print(entry.source.get_ref().name," unmarked ",entry.nodes.filter(func(n):return not c.yes.has(n.get_ref().get_instance())).map(func(n):return n.get_ref().name))
		var status0=c.statuses
		var deltas={}
		var q0=c._traced_queries
		for t in 240:
			var n=c._traced_queries
			c._pre_draw()
			var d=c._traced_queries-n
			deltas[d]=deltas.get(d,0)+1
		var q1=c._traced_queries
		print("unmarked checks ",c.misses)
		c._pre_draw()
		print("after ",answer," queries ",q1-q0," deltas ",deltas," next ",c._traced_queries-q1," status reads ",c.statuses-status0," state ",c.state," hidden ",c._describe_ownership().hidden_sources," actual ",c.hits.values().reduce(func(a,b):return a+b,0))
		c.retire()
		c.free()
	ac.root.free()
	world.free()
	sun.free()
	cam.free()
	await process_frame
	await process_frame
	quit()
```

</details>

<details>
<summary>Field shadows, grass and water</summary>

#### File `mask.gd`

```gdscript
extends SceneTree
const Loader := preload("res://data/field_loader.gd")
const Pref := preload("res://render/field_detail_preferences.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Masks := preload("res://render/field_projected_shadows.gd")
const Wind := preload("res://render/windsock.gd")
const Shadow := preload("res://render/shadow_settings.gd")
const Pilot := preload("res://render/pilot_camera.gd")
const Policy := preload("res://render/shadow_field_policy.gd")

func _initialize(): run.call_deferred()

func run():
	ShaderClock.register()
	var field: Dictionary = Loader.load_from().field
	var camera := Pilot.create(root,field.pilot)
	var scene := Node3D.new()
	var cues := []
	for cue in field.flight_cues:
		if cue.type=="windsock":
			cues.append(cue)
			scene.add_child(Wind.build(cue))
	field.flight_cues=cues
	var sock=scene.get_child(0)
	Shadow.apply({shadow_technique="projected",shadow_quality="low"})
	Masks.attach(scene,field,{})
	Policy.attach(scene,field)
	root.add_child(scene)
	var manager = scene.get_node("ProjectedFieldShadows")
	var mask = manager.projectors[0]
	var wind := [8.0,0.0,0.0]
	for tick in range(600):
		Wind.update(sock,tick/60.0,wind)
		mask._process(1.0/60.0)
	print("sock ",sock.position," receiver ",mask.receiver.global_position," mask ",mask.viewport.size, " triangles ",mask.triangle_count)
	var tick:=600
	for variant in ["forward","north","away","masked","off","restored","still"]:
		Shadow.apply({shadow_technique="off" if variant=="off" else "projected",shadow_quality="low"})
		manager.suppress_sources([sock] if variant=="masked" else [])
		if variant=="north":
			Pilot.look(camera,0.0,0.0)
		elif variant=="away":
			camera.look_at(camera.global_position*2.0-mask.receiver.global_position)
		else:
			camera.look_at(mask.receiver.global_position)
		if variant=="still": tick-=1
		var before: int = mask.redraw_count
		var in_front := 0
		var requests := 0
		for i in 120:
			Wind.update(sock,tick/60.0,wind)
			if variant!="still": tick+=1
			mask._process(1.0/60.0)
			var bounds: AABB = mask.receiver.global_transform*mask.receiver.mesh.get_aabb()
			for j in 8:
				if not camera.is_position_behind(bounds.get_endpoint(j)):
					in_front+=1
					break
		requests = mask.redraw_count-before
		print(variant, " source visible ",sock.is_visible_in_tree()," layers ",mask.receiver.layers," receiver visible ",mask.receiver.visible, " some front ",in_front," requests ",requests," size ",mask.viewport.size)
	scene.free()
	camera.free()
	quit()
```

#### File `grass.gd`

```gdscript
extends SceneTree
const Field := preload("res://render/field.gd")
const Loader := preload("res://data/field_loader.gd")
const Detail := preload("res://render/scene_detail.gd")
const Pref := preload("res://render/field_detail_preferences.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Near := preload("res://render/near_grass.gd")
const Meadow := preload("res://scenery/runway_meadow.gd")
const Shadow := preload("res://render/shadow_settings.gd")
const Frames := preload("res://render/frames.gd")
func _initialize():
	ShaderClock.register()
	var field: Dictionary = Loader.load_from().field
	Meadow.set_preference("off")
	Pref.apply(self, {tree_detail="simple",ground_detail="simple"})
	Detail.set_preference("low")
	Shadow.apply({shadow_technique="projected",shadow_quality="low",shadow_cloud="off"})
	OS.set_environment("OPENRC_SCENERY","off")
	var n := Field.build(field)
	var grass: Node3D = n.get_node("NearGrass")
	var points := Near.validated_rows(JSON.parse_string(FileAccess.get_file_as_string(Near.DATA_PATH)))
	var chunks := Near.clipped_chunks(field,points,Field._default_field_light_exclusions())
	var batches := []
	for i in 4:
		var node: MultiMeshInstance3D = grass.get_node("grass_%d"%i)
		var box := AABB()
		var roots := PackedVector3Array()
		var mesh := node.multimesh.mesh.get_aabb()
		var first := true
		for p in chunks[i]:
			var yaw: float = float(p[2])*TAU/65536.0
			var size: float = 0.75 + 0.5*float(p[3])/255.0
			var pose := Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size),Frames.ned_to_render([p[0],p[1],0.0]))
			roots.append(pose.origin)
			box=pose*mesh if first else box.merge(pose*mesh)
			first=false
		box=box.grow(0.05)
		var r := 0.0
		for pos in roots:
			r = maxf(r, pos.distance_to(box.get_center()))
		var end := r+30.1
		print("chunk ",i," limit ",node.visibility_range_end," roots ",roots.size(), " nodes ",node.multimesh.instance_count," center ",box.get_center()," safe limit ",end)
		batches.append({roots=roots,center=box.get_center(),end=end})
	var defeats := 0
	var cameras := 0
	var total_new := 0
	var total_original := 0
	for y in [1.7,12.0,24.0,29.9,32.0,60.0,100.0]:
		for x in range(-80,81,5):
			for z in range(-80,81,5):
				var eye := Vector3(x,y,z)
				cameras+=1
				var before := 0
				var after := 0
				var nonzero := 0
				for b in batches:
					var keep: bool = eye.distance_to(b.center) <= b.end
					before+=b.roots.size()
					if keep: after+=b.roots.size()
					for p in b.roots:
						if eye.distance_squared_to(p) < 900.0:
							nonzero+=1
							if not keep: defeats+=1
				if x==0 and z==0: print("overhead ", y, " before ",before," after ",after," positive ",nonzero)
				total_new+=after
				total_original+=before
	print("camera grid ",cameras," false negatives ",defeats," range-only ",total_original," -> ",total_new)
	n.free()
	quit()
```

#### File `lake.gd`

```gdscript
extends SceneTree
const Field := preload("res://render/field.gd")
const Loader := preload("res://data/field_loader.gd")
const Detail := preload("res://render/scene_detail.gd")
const Pref := preload("res://render/field_detail_preferences.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Terrain := preload("res://render/lake/lake_terrain.gd")
const Meadow := preload("res://scenery/runway_meadow.gd")
const Shadow := preload("res://render/shadow_settings.gd")
func _initialize():
	ShaderClock.register()
	var field: Dictionary = Loader.load_from().field
	Meadow.set_preference("off")
	Pref.apply(self, {tree_detail="simple",ground_detail="simple"})
	Detail.set_preference("low")
	Shadow.apply({shadow_technique="projected",shadow_quality="low",shadow_cloud="off"})
	var n := Field.build(field)
	var lake: Node3D = n.get_node("Lake")
	var mesh: ArrayMesh = lake.get_node("Water").mesh
	var arr := Terrain._water_arrays
	var idx := PackedInt32Array()
	var lu := {}
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var shores := PackedVector2Array()
	var channels := [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]
	for i in arr[Mesh.ARRAY_VERTEX].size():
		var key = [arr[Mesh.ARRAY_VERTEX][i], arr[Mesh.ARRAY_NORMAL][i], arr[Mesh.ARRAY_TEX_UV][i],arr[Mesh.ARRAY_TEX_UV2][i]]
		if not lu.has(key):
			lu[key] = vertices.size()
			vertices.append(key[0])
			normals.append(key[1])
			uvs.append(key[2])
			shores.append(key[3])
		idx.append(lu[key])
	var packed := []
	packed.resize(Mesh.ARRAY_MAX)
	packed[Mesh.ARRAY_VERTEX]=vertices
	packed[Mesh.ARRAY_NORMAL]=normals
	packed[Mesh.ARRAY_TEX_UV]=uvs
	packed[Mesh.ARRAY_TEX_UV2]=shores
	packed[Mesh.ARRAY_INDEX]=idx
	var meshb := ArrayMesh.new()
	meshb.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,packed)
	var expanded := []
	expanded.resize(Mesh.ARRAY_MAX)
	for channel in channels:
		var data = packed[channel].duplicate()
		data.resize(idx.size())
		for i in idx.size():
			data[i] = packed[channel][idx[i]]
		expanded[channel] = data
	print("WATER real surface ",mesh.surface_get_array_len(0)," sources ",mesh.surface_get_array_index_len(0)," vs ",meshb.surface_get_array_len(0)," indexed ",meshb.surface_get_array_index_len(0), " bounds ",mesh.get_aabb()==meshb.get_aabb(), " digest ",Terrain.geometry_digest(expanded)==Terrain.geometry_digest(arr)," bytes ",var_to_bytes(arr).size()," vs ",var_to_bytes(packed).size())
	var basin: MeshInstance3D = lake.get_node("Basin")
	var mat: ShaderMaterial = basin.material_override
	var points: PackedVector2Array = mat.get_shader_parameter("lake_bank_points")
	points.resize(mat.get_shader_parameter("lake_bank_count"))
	print("BANK simple ",Pref._ground_simple," enabled ",mat.get_shader_parameter("grass_photo_enabled")," strength ",mat.get_shader_parameter("turf_detail_strength")," edges ",points.size()," bounds ",basin.mesh.get_aabb())
	var indices: PackedInt32Array = Terrain._basin_arrays[Mesh.ARRAY_INDEX]
	var pos: PackedVector3Array = Terrain._basin_arrays[Mesh.ARRAY_VERTEX]
	var none := 0
	var interior := 0
	var clipped := 0
	var counted := 0
	var original_area := 0.0
	var area := 0.0
	for i in range(0,indices.size(),3):
		var triangle := PackedVector2Array()
		for j in 3:
			var p := pos[indices[i+j]]
			triangle.append(Vector2(p.x,p.z))
		var orig: float = poly_area(triangle)
		original_area += orig
		var polygons = Geometry2D.intersect_polygons(points,triangle)
		var inside := 0.0
		for poly in polygons:
			inside += poly_area(poly)
			counted += poly.size()-2
		area += inside
		if polygons.is_empty(): none+=1
		elif absf(inside-orig)<0.0000001: interior+=1
		else: clipped+=1
	print("BASIN all ",indices.size()/3," outside ",none," inside ",interior," edge ",clipped," clip tris ",counted," original area ", original_area," clip area ",area," reference ",poly_area(points))
	n.free()
	quit()

func poly_area(p:PackedVector2Array):
	var total := 0.0
	for i in range(1,p.size()-1):
		total+= (p[i]-p[0]).cross(p[i+1]-p[0])*0.5
	return absf(total)
```

</details>

## Round 7 experiments

Use a disposable, imported checkout of [79b4c082](https://github.com/bultodepapas/OpenRCsimulator/commit/79b4c0820b36fe3e265a958ff529f91ee9814262). Obtain the raw report separately from the audit branch, whose application code predates this test. Use the Linux editor with assertions enabled, Python 3 and a C++17 compiler. Run the commands below from the repository root. They unpack 18 files into a new temporary directory. The runner builds local C++ comparisons, generates cloud resources and gives every Godot process its own blank profile. It leaves the logs and generated files in that temporary directory. It does not change tracked source.

```bash
set -e
export GODOT=/absolute/path/to/godot
export REPORT=/absolute/path/to/OPENRC-CONSOLIDATED-RETEST-2026-12-13.md
"$GODOT" --headless --audio-driver Dummy --path app --import
PROBES=$(python3 - <<'PY'
import os, pathlib, re, tempfile
text = pathlib.Path(os.environ["REPORT"]).read_text(encoding="utf-8")
folder = pathlib.Path(tempfile.mkdtemp(prefix="openrc-retest7-"))
pattern = r"^#### Experiment `([a-z0-9_]+\.(?:gd|cpp|py))`\n\n\x60{3}[a-z]+\n(.*?)^\x60{3}$"
files = re.findall(pattern, text, flags=re.M | re.S)
assert len(files) == len({name for name, _ in files}) == 18
for name, source in files:
    (folder / name).write_text(source, encoding="utf-8")
print(folder)
PY
)
echo "$PROBES"
python3 "$PROBES/replay7.py"
```

A clean exit means the scripts ran and their explicit checks passed. Several probes deliberately reproduce the unfixed behavior. Inspect `MENU_FAILURES`, `COMPACT_FAILURES`, the prompt and light counts, `AFTER` versus `RESET`, the route records and the cloud waiter. The cloud tests use a synthetic two-owner cache and real generated images in separate processes. The native timing fix is a single-event check. The 72,000-frame comparison covers the behavior-preserving optimization alone.

For the companion negative control, append a comment to `app/main.gd` in a separate disposable checkout after a successful positive run. Set `OPENRC_BEHAVIOR_EXPECT_REFUSAL=1` only for [the manifest test](https://github.com/bultodepapas/OpenRCsimulator/blob/79b4c0820b36fe3e265a958ff529f91ee9814262/app/tests/test_companions_behavior_manifest.gd#L43-L56). For the Settings fault cases use the [Round 5 reproduction](#round-5-reproduction) on the retest revision and compare the records. The balloon test should now return success.

<details>
<summary>Runner and launch control</summary>

#### Experiment `replay7.py`

```python
from pathlib import Path
import os, re, subprocess as sp, sys, tempfile
root=Path.cwd()
d=Path(__file__).resolve().parent
editor=Path(os.environ['GODOT']).resolve()
assert editor.is_file() and (root/'app/project.godot').is_file()
for name in ['compare','cook']:
    sp.run([sys.executable,d/(name+'.py'),root],check=True)
for name in 'heli quad led blimp menu_probe compact_probe scuff wreck trees tiers slots clouds survey route'.split():
    with tempfile.TemporaryDirectory() as tmp:
        env={k:v for k,v in os.environ.items() if not k.startswith('OPENRC_')}
        for k in ('HOME','XDG_DATA_HOME','XDG_CONFIG_HOME','XDG_CACHE_HOME'):
            folder=Path(tmp)/k
            folder.mkdir()
            env[k]=str(folder)
        args=[editor,'--headless','--audio-driver','Dummy','--path',root/'app','--script',d/(name+'.gd')]
        if name=='clouds': args+=['--',d]
        run=sp.run(args,env=env,cwd=root/'app',stdout=sp.PIPE,stderr=sp.STDOUT,timeout=420)
        log=d/(name+'.log')
        log.write_bytes(run.stdout)
        print(name,run.returncode,log,flush=True)
        if run.returncode or re.search(rb'^(SCRIPT ERROR|ERROR:|FAIL(?:ED)?\b|mismatch )',run.stdout,re.M):
            raise SystemExit('Inspect '+str(log))
```

#### Experiment `route.gd`

```gdscript
extends SceneTree

const Preferences := preload("res://app_state/preferences.gd")
const CompanionConfig := preload("res://ai/companions/config.gd")
const CompanionsDialog := preload("res://ui/companions_dialog.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const UiInput := preload("res://ui/ui_input.gd")
const UiScale := preload("res://ui/ui_scale.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const PREFS := "user://audit6_companions_draft_refresh.cfg"

var checks := 0
var failures := 0
var ui: RefCounted

func _check(label: String, passed: bool, detail: String = "") -> void:
	checks += 1
	print(("ok   " if passed else "FAIL ") + label + (" " + detail if not detail.is_empty() else ""))
	if not passed:
		failures += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	TranslationServer.set_locale("en")
	InputMap.load_from_project_settings()
	UiInput.isolate_joypads()
	root.size = Vector2i(1920, 1080)
	ui = UiDriver.new(self)
	var initial: Dictionary = Preferences.load_from(PREFS)
	initial.first_flight_hint_seen = true
	initial.companion_config = CompanionConfig.defaults()
	initial.companion_config.enabled = true
	initial.companion_config.count = 1
	initial.companion_config.seed = 101
	var saved := Preferences.save_to(PREFS, initial)
	_check("isolated enabled roster preference saves", saved == OK, str(saved))
	if saved != OK:
		_finish()
		return
	var app: Variant = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	app.home.fly_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	var main: Node = app.flight
	_check("normal Home flight starts", main != null)
	if main == null:
		print("LAUNCH ",app.home._launch_note_reason)
		await ui.close_app(app)
		_finish()
		return
	print("FLIGHT companion_active=", main.companion_status().active)
	_check("One companion active", main.companion_status().active==1)
	await ui.close_app(app)
	_finish()

func _finish() -> void:
	TranslationServer.set_locale("en")
	print("companions draft refresh: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
```

</details>

<details>
<summary>Workshop and Creator</summary>

#### Experiment `menu_probe.gd`

```gdscript
extends SceneTree
# Run with a disposable HOME and XDG directories. Writes test variants only to user://.
const App = preload("res://app_root.gd")
const Store = preload("res://workshop/store.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")
const Compiler = preload("res://workshop/compiler.gd")
const Thumb = preload("res://ui/workshop_thumbnail.gd")
var host
var editor
var preview
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok, label):
	if not ok:
		printerr("FAILED ", label)
		failures += 1

func frames(n=4):
	for _i in n:
		await process_frame

func state(label):
	var h = host.home_scene
	var visible := 0
	var active := 0
	for node in h.find_children("*", "MeshInstance3D", true, false):
		if node.visible and node.is_visible_in_tree() and node.get_viewport() == root:
			visible += 1
	for node in h.find_children("*", "Node", true, false):
		if node.is_processing() and node.can_process():
			active += 1
	print("ROUTE ", label, " root_rect=",root.get_visible_rect()," root_3d=",not root.disable_3d," current_home=",root.get_camera_3d()==h.camera," home_visible_mesh_nodes=",visible," home_process_nodes=",active)
	if editor != null:
		print("STOCK visible=",preview.is_visible_in_tree()," target=",preview._viewport.size," process=",preview.is_processing()," mode=",preview._viewport.render_target_update_mode)
	if editor != null and editor.creator_active():
		var bg = editor._creator.find_child("CreatorBackground",true,false)
		var style = bg.get_theme_stylebox("panel")
		var alpha = style.bg_color.a*bg.self_modulate.a
		var n = bg
		while n is CanvasItem:
			alpha *= n.modulate.a
			n = n.get_parent()
		var surf = editor._creator.preview()
		print("CREATOR rect=",bg.get_global_rect()," alpha=",alpha," encloses=",bg.get_global_rect().encloses(root.get_visible_rect())," corners=",style.corner_radius_top_left," draw_center=",style.draw_center," local_3d=",not surf._viewport.disable_3d," isolated=",surf._viewport.own_world_3d, " local_camera=",surf._viewport.get_camera_3d()==surf._camera," requests=",surf.view_state().render_requests)

func run():
	root.size=Vector2i(1920,1080)
	host=App.new()
	host.user_args=PackedStringArray()
	host.preferences_path="user://probe.cfg"
	root.add_child(host)
	root.size=Vector2i(1920,1080)
	await frames(6)
	state("home")
	host.open_workshop()
	await frames(8)
	if not host.screens.is_top("workshop"):
		printerr("Workshop unavailable")
		quit(1)
		return
	editor=host.screens.top()
	preview=editor._preview
	editor.variants_root="user://test_variants_%d" % Time.get_ticks_usec()
	state("workshop")
	if not preview.is_visible_in_tree():
		editor._toggle_compact_view()
		await frames()
		state("workshop_revealed")
	await lamps()
	editor._page_nodes.smoke.apply_preset(2)
	await frames()
	preview.toggle_playback()
	await frames()
	state("smoke")
	editor.open_creator()
	await frames(10)
	state("creator_enter")
	check(not preview.is_processing() and preview._viewport.render_target_update_mode==SubViewport.UPDATE_DISABLED,"hidden workshop")
	var local = editor._creator.preview()
	var before = local.view_state().render_requests
	await frames(60)
	state("creator_idle_60")
	check(root.get_camera_3d()==host.home_scene.camera and not root.disable_3d,"root under Creator")
	check(local.view_state().render_requests == before, "creator idle")
	var prior = root.disable_3d
	root.disable_3d=true
	local.orbit_by(15.0,2.0)
	await frames()
	state("creator_root_3d_suppressed")
	check(local.view_state().render_requests==before+1 and not local._viewport.disable_3d and local._viewport.get_camera_3d()==local._camera,"orbit while root suppressed")
	root.disable_3d=prior
	editor.close_creator()
	await frames()
	state("return_to_workshop")
	await thumbnail()
	host.close_workshop()
	editor=null
	await frames()
	state("return_to_home")
	await host.shutdown_home_flight_preparation()
	host.free()
	await frames(3)
	print("MENU_FAILURES ",failures)
	quit(1 if failures else 0)

func choose(selector, index):
	selector.select(index)
	selector.item_selected.emit(index)

func lamps():
	editor._set_page("lighting")
	var panel=editor._page_nodes.lighting
	for i in panel._preset.item_count:
		if panel._preset.get_item_metadata(i)=="neon_rgb":
			choose(panel._preset,i)
	choose(panel._installation,2)
	await frames()
	check(preview._play_button.is_visible_in_tree() and not preview._play_button.disabled,"play accessible")
	check(preview._smoke==null and editor.get_presentation().lighting.installation=="fitted","lighting only")
	var power=preview._power_selector
	var rig=preview._lighting_rig
	var kit=rig.get_kit()
	var lights=[]
	for group in kit.get_meta("light_bindings",{}).values():
		lights.append_array(group)
	check(lights.size()>0,"bound lamps")
	var vp=preview._viewport
	print("LIGHTING profile=",editor.get_presentation().lighting.get("preset_id","")," smoke=",preview._smoke!=null," visible=",preview._play_button.is_visible_in_tree()," target=",vp.size)
	for condition in ["idle","auto_day","off","all","off_again","pause"]:
		if condition=="auto_day" or condition=="pause":
			preview._play_button.pressed.emit()
		if condition in ["off","all","off_again"]:
			choose(power,3 if condition=="all" else 1)
		await frames()
		var start=preview._playhead_tick
		var cam=preview._camera.transform
		var pose=preview._rig.transform
		var continuous:=0
		var moving:=0
		var glowing:=0
		var ticks:=0
		var writes:=0
		for i in 60:
			var before=preview._playhead_tick
			await process_frame
			if vp.render_target_update_mode==SubViewport.UPDATE_ALWAYS:
				continuous+=1
			if not pose.is_equal_approx(preview._rig.transform) or not cam.is_equal_approx(preview._camera.transform):
				moving+=1
			if lights.any(func(light): return light.is_visible_in_tree()):
				glowing+=1
			if preview._playhead_tick!=before:
				ticks+=1
				writes+=rig._last_frame_writes
		print("LAMPS ",condition," mode=",rig._mode," always=",continuous," frames_with_visible_lamps=",glowing," moved=",moving," tick_updates=",ticks," tick_delta=",preview._playhead_tick-start," uniform_writes=",writes)
		if condition in ["off","off_again"]:
			check(continuous==60 and glowing==0 and moving==0,"off, stationary")
		if condition=="all":
			check(continuous==60 and glowing==60,"on")

func stats(label,a):
	a.sort()
	print(label," n=",a.size()," median_us=",0.5*(a[(a.size()-1)/2]+a[a.size()/2])," p95_us=",a[ceili(a.size()*0.95)-1])

func thumbnail():
	var t=editor._thumbnail
	var id=Catalog.DEFAULT_ID
	var raw=FileAccess.get_file_as_bytes(Catalog.entry(id).data)
	var pixels=Image.create(320,192,false,Image.FORMAT_RGBA8)
	pixels.fill(Color.CORNFLOWER_BLUE)
	var variants=[]
	var keys=[]
	for i in 2:
		var recipe_data=Compiler.defaults()
		recipe_data.scale=1.0+0.05*i
		var saved=Store.save_variant("Thumb %d"%i,id,raw,recipe_data,"",editor.variants_root)
		check(saved.ok,"saved")
		if not saved.ok:
			return
		var identity=Thumb.identity_for_variant(saved.variant)
		var key=identity.identity.sha256
		check(t._cache.put_image(key,pixels).ok,"copied")
		variants.append(saved.variant)
		keys.append(key)
	editor._open_library()
	await frames()
	var selector=editor._variant_selector
	print("THUMB id=",id," choices=",selector.item_count-1, " keys_distinct=",keys[0]!=keys[1])
	var full=[]
	var same=[]
	var request=[]
	var lookup=[]
	var load_times=[]
	var prep=[]
	var emitted=[0]
	t.thumbnail_ready.connect(func(_id,_texture): emitted[0]+=1)
	for i in 24:
		var idx=i%2
		var j=1
		while j<selector.item_count and selector.get_item_metadata(j)!=variants[idx].id:
			j+=1
		if j>=selector.item_count:
			check(false,"variant selector")
			return
		selector.select(j)
		var start=Time.get_ticks_usec()
		editor._on_variant_selected(j)
		var after=Time.get_ticks_usec()
		editor._on_variant_selected(j)
		var end=Time.get_ticks_usec()
		check(editor._thumbnail_identity.sha256==keys[idx],"key")
		if i>=4:
			full.append(after-start)
			same.append(end-after)
		await process_frame
		check(editor._thumbnail_image.visible and editor._thumbnail_image.texture!=null,"delivery")
	print("THUMB published=",emitted[0]," cache=",t.cache_stats())
	for i in 24:
		var idx=i%2
		var start=Time.get_ticks_usec()
		var loaded=Store.load_variant(variants[idx].id,editor.variants_root)
		var a=Time.get_ticks_usec()
		var hit=t.request(loaded.variant)
		var b=Time.get_ticks_usec()
		var cached=t._cache.get_texture(keys[idx])
		var c=Time.get_ticks_usec()
		var prepared=Thumb._prepare_saved_variant(loaded.variant)
		var d=Time.get_ticks_usec()
		check(loaded.ok and hit.cache_hit and prepared.ok and cached!=null,"warm")
		if i>=4:
			load_times.append(a-start)
			request.append(b-a)
			lookup.append(c-b)
			prep.append(d-c)
		await process_frame
	stats("THUMB switch_callback",full)
	stats("THUMB same_callback",same)
	stats("THUMB store_load",load_times)
	stats("THUMB cached_request",request)
	stats("THUMB keyed_lookup",lookup)
	stats("THUMB prepare",prep)
	editor._close_library()
	for v in variants:
		Store.delete_variant(v.id,editor.variants_root)
```

#### Experiment `compact_probe.gd`

```gdscript
extends SceneTree
const Workshop = preload("res://ui/workshop.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")
var failures:=0

func _initialize():
	run.call_deferred()

func check(ok, label):
	if not ok:
		failures+=1
		printerr("FAILED ",label)

func settle():
	for i in 4:
		await process_frame

func run():
	root.size=Vector2i(960,720)
	var editor=Workshop.new()
	editor.variants_root="user://compact_%d" % Time.get_ticks_usec()
	editor.recovery_enabled=false
	root.add_child(editor)
	await settle()
	var p=editor._preview
	check(not p.is_visible_in_tree() and p._airplane_root!=null,"stock hidden geometry")
	print("COMPACT viewport=",root.size," visible=",p.is_visible_in_tree()," mode=",p._viewport.render_target_update_mode," meshes=",p._airplane_root.find_children("*","MeshInstance3D",true,false).size())
	for id in ["gp-extra-300s-60",Catalog.DEFAULT_ID]:
		editor.set_aircraft(id,true)
		await settle()
		check(not p.is_visible_in_tree() and p._base_aircraft_id()==id,"hidden selection")
		print("SELECTION id=",id," visible=",p.is_visible_in_tree()," mode=",p._viewport.render_target_update_mode," meshes=",p._airplane_root.find_children("*","MeshInstance3D",true,false).size()," lights=",p.get_lighting_capability_report().get("state",""))
	var changed=[]
	var repeated=[]
	# Isolate the preview setter from admission, document editing and recipe compilation.
	for i in 14:
		var id="gp-extra-300s-60" if i%2==0 else Catalog.DEFAULT_ID
		var a=Time.get_ticks_usec()
		p.set_aircraft(id)
		var b=Time.get_ticks_usec()
		p.set_aircraft(id)
		var c=Time.get_ticks_usec()
		if i>=2:
			changed.append(b-a)
			repeated.append(c-b)
		check(not p.is_visible_in_tree() and p._base_aircraft_id()==id,"changed hidden")
		await process_frame
	changed.sort()
	repeated.sort()
	print("HIDDEN setter n=",changed.size()," change_median_us=",(changed[5]+changed[6])*0.5," same_median_us=",(repeated[5]+repeated[6])*0.5)
	var old=p._airplane_root
	editor._toggle_compact_view()
	await settle()
	print("REVEAL visible=",p.is_visible_in_tree()," same_root=",p._airplane_root==old," target=",p._viewport.size," mode=",p._viewport.render_target_update_mode)
	check(p._airplane_root==old and p.is_visible_in_tree(),"reveal retained")
	editor.free()
	await settle()
	print("COMPACT_FAILURES ",failures)
	quit(1 if failures else 0)
```

</details>

<details>
<summary>Scuffs, native triangle trees and wrecks</summary>

#### Experiment `scuff.gd`

```gdscript
extends SceneTree
const Airplane = preload("res://render/airplane.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")
const Data = preload("res://physics/aircraft_data.gd")
const Hull = preload("res://physics/hull_contact.gd")
const Frames = preload("res://render/frames.gd")
const M = preload("res://physics/math3d.gd")
const RB = preload("res://physics/rigid_body.gd")
const Scuffs = preload("res://render/crash/airframe_scuffs.gd")

func _initialize():
	run.call_deferred()

func run():
	var alternate = GDScript.new()
	var code = FileAccess.get_file_as_string("res://render/crash/airframe_scuffs.gd")
	alternate.source_code = code.replace("var candidates := _candidate_entries(root, _bvh_by_mesh, self)","var candidates := batch").replace("var _serial := 0", "var _serial := 0\nvar batch: Array[Dictionary] = []")
	if alternate.reload() != OK:
		quit(1)
		return
	for id in ["jensen-das-ugly-stik-60","extra-300-electric","f4u-corsair-250"]:
		var model = Data.load_file(Catalog.entry(id).data).model
		var hull = model.crash_hull
		var prepared = Hull.prepare(hull,model.mass_kg,model.inertia)
		var plane = Airplane.build(id)
		var datum = Airplane.datum(id)
		var cg = Frames.cg_in_model_frame(model.cg_le, datum.x, datum.y)
		var best = []
		var angles = []
		var root_pose
		for roll in [180, 90, -90, 0]:
			for pitch in range(-45,46):
				var q = M.q_from_euler(0.0,deg_to_rad(pitch),deg_to_rad(roll))
				var deep = -INF
				for j in range(0,hull.size(),3):
					deep = maxf(deep, M.q_rotate(q,hull.slice(j,j+3))[2])
				var pos = M.v3(0,0,-deep+0.002)
				var v = M.v3(9,0,0.75)
				var state = RB.make_state(pos,M.q_rotate(M.q_conj(q), v),q,M.v3(0,0,0))
				var prev = state.duplicate()
				prev[RB.POS] -= v[0] / 240
				prev[RB.POS+2] -= v[2] / 240
				var contacts = Hull.contacts(prev,state,prepared)
				if contacts.size() > best.size() and Hull.terminal(prev,state,prepared).index < 0:
					best = contacts
					angles = [roll,pitch]
					root_pose = Frames.root_transform(Frames.quat_to_render(q),Frames.ned_to_render(Array(pos)),cg)
		plane.root.transform = root_pose
		root.add_child(plane.root)
		Airplane.prepare_flight_view(plane)
		var sc = Scuffs.new()
		var alt = alternate.new()
		var initial = []
		var batches = [[],[]]
		for k in 5:
			var start = Time.get_ticks_usec()
			sc.prepare(plane.root)
			initial.append(Time.get_ticks_usec()-start)
		var counts = []
		var names = {}
		for mi in plane.root.find_children("*","MeshInstance3D",true,false):
			if sc._bvh_by_mesh.has(mi.mesh):
				names[mi.mesh] = str(mi.name)
		var total = 0
		for mesh in sc._bvh_by_mesh:
			var tick = Time.get_ticks_usec()
			var bvh = Scuffs._build_bvh(mesh)
			var elapsed = Time.get_ticks_usec()-tick
			if bvh == null:
				quit(1)
				return
			var tris = mesh.get_faces().size()/3
			total += tris
			counts.append([elapsed,names[mesh],tris])
		counts.sort()
		print("PREP ",id," us=",initial," BVHs=",sc._bvh_by_mesh.size()," triangles=",total," slowest=",counts[-1])
		alt.prepare(plane.root)
		var expected = []
		var candidates = Scuffs._candidate_entries(plane.root,sc._bvh_by_mesh,sc)
		for i in 42:
			for b in [i%2,1-i%2]:
				var target = sc if b == 0 else alt
				var t = Time.get_ticks_usec()
				if b == 1:
					alt.batch = Scuffs._candidate_entries(plane.root,alt._bvh_by_mesh,alt)
				for c in best:
					assert(c.new)
					target.add(plane.root,Frames.ned_to_render(Array(c.point_ned)),Frames.ned_to_render(Array(c.velocity_ned)),0.25,"mown")
				var elapsed = Time.get_ticks_usec()-t
				if i:
					batches[b].append(elapsed)
				var record = []
				for mark in target.marks:
					record.append([mark.get_parent().get_path(),mark.mesh.surface_get_arrays(0),mark.material_override.albedo_color])
				if not i and b == 0:
					expected = record
				if record != expected:
					printerr("Parity failed ",id," ",i," ",b)
					quit(1)
					return
				target.clear()
		for b in batches:
			b.sort()
		print(id," ",angles, " contacts=",best.size()," meshes=",plane.root.find_children("*","MeshInstance3D",true,false).size()," candidates=",candidates.size()," marks=",expected.size()," baseline_us=",[batches[0][20],batches[0][38],batches[0][-1]]," batch_us=",[batches[1][20],batches[1][38],batches[1][-1]])
		plane.root.free()
	quit()
```

#### Experiment `trees.gd`

```gdscript
extends SceneTree
const AirplaneBuilder = preload("res://render/airplane.gd")
const Scuffs = preload("res://render/crash/airframe_scuffs.gd")

static func tree(tris: PackedVector3Array) -> TriangleMesh:
	var x := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * Scuffs.MM),Vector3.ZERO)
	var bvh := TriangleMesh.new()
	return bvh if bvh.create_from_faces(x * tris) else null

func _initialize():
	run.call_deferred()

func run():
	var plane := AirplaneBuilder.build("extra-300-electric")
	root.add_child(plane.root)
	AirplaneBuilder.prepare_flight_view(plane)
	var sc := Scuffs.new()
	sc.prepare(plane.root)
	var tasks := sc._bvh_by_mesh.keys()
	print("unique trees ",tasks.size())
	for trial in 4:
		var checks := 0
		var hits := 0
		var sizes := 0
		var costs := []
		var wall := []
		for mesh: Mesh in tasks:
			var worker := Thread.new()
			var t := Time.get_ticks_usec()
			var faces := mesh.get_faces()
			var launch := worker.start(tree.bind(faces))
			var submitted := Time.get_ticks_usec()
			if launch != OK:
				quit(1)
				return
			var test := worker.wait_to_finish() as TriangleMesh
			wall.append(Time.get_ticks_usec()-t)
			costs.append(submitted-t)
			sizes = maxi(sizes,faces.size()*12)
			var ref := sc._bvh_by_mesh[mesh] as TriangleMesh
			var box := mesh.get_aabb().grow(0.001)
			for axis in 3:
				for x in 8:
					for y in 8:
						var f := Vector3(0,(x+0.5)/8,(y+0.5)/8)
						if axis == 1: f = Vector3(f.z,f.x,f.y)
						if axis == 2: f = Vector3(f.y,f.z,f.x)
						var a := (box.position+box.size*f)*Scuffs.MM
						f[axis] = 1
						var b := (box.position+box.size*f)*Scuffs.MM
						var hit := ref.intersect_segment(a,b)
						checks += 1
						if not hit.is_empty(): hits += 1
						if test == null or test.intersect_segment(a,b) != hit:
							quit(1)
							return
		print("extract+launch us ",costs.reduce(func(a,b): return a+b)," max ",costs.max(),
			" serial us ",wall.reduce(func(a,b): return a+b)," largest input ",sizes," checks ",checks," hits ",hits)
	plane.root.free()
	quit()
```

#### Experiment `wreck.gd`

```gdscript
extends SceneTree
const Flight = preload("res://main.tscn")
const Math3 = preload("res://physics/math3d.gd")
const Body = preload("res://physics/rigid_body.gd")
func _initialize():
	run.call_deferred()

func run():
	var show = true
	for id in ["sebart-avanti-s-a200-p100rx", "jensen-das-ugly-stik-60", "jensen-das-ugly-stik-60", "extra-300-electric"]:
		var f = Flight.instantiate()
		f.aircraft_id = id
		f.user_args = PackedStringArray(["--aircraft=" + id, "--start=airborne","--soundscape=off","--accident-report=off"])
		f.external_controller_selection = true
		f.trace_sound_preparation = true
		f.crash_effects_enabled = true
		f.accident_reports_enabled = false
		root.add_child(f)
		print("SETUP ", id, " ", f.startup_error)
		if f.session == null or f._crash_director == null:
			quit(1)
			return
		var s = f.session
		var sim = s.sim
		var d = f._crash_director
		var stamps = f.sound_preparation_stamps
		var triangles = 0
		for mesh in d.scuffs._bvh_by_mesh:
			triangles += mesh.get_faces().size()/3
		print("DIRECTOR ", id, " configured_us=",stamps[&"lens_effects"]-stamps[&"crash_director"]," BVHs=",d.scuffs._bvh_by_mesh.size()," triangles=",triangles)
		s.input_enabled = false
		sim.set_paused(false)
		f._smoke_key_on = show
		for i in 60:
			for k in 4:
				sim.step()
			f._process(1.0 / 60)
		dump(f, "BEFORE")
		s.hold("menu")
		for i in 10:
			f._process(1.0 / 60)
		dump(f, "MENU")
		s.release("menu")
		sim.set_paused(false)
		var initial = sim.state.duplicate()
		var q = Body._att(initial)
		var hull = s.aircraft.model.crash_hull
		var down = -INF
		for j in range(0,hull.size(),3):
			down = maxf(down, Math3.q_rotate(q, hull.slice(j,j+3))[2])
		initial[Body.POS+2] = -down - 0.009
		var velocity = Math3.q_rotate(Math3.q_conj(q), Math3.v3(0,0,20))
		for j in 3:
			initial[Body.VEL+j] = velocity[j]
			initial[Body.RATE+j] = 0.0
		sim.state = initial.duplicate()
		sim.previous = initial.duplicate()
		sim.step()
		if s.crash.is_empty():
			s._physics_process(sim.dt())
		f._process(1.0 / 60)
		dump(f, "IMPACT")
		var controls = f._airplane.get("controls",{})
		var solves = 0
		var mechanisms = controls.get("mechanisms",{})
		for i in 480:
			var old = controls.get("failures",[])
			f._process(1.0 / 60)
			if not controls.is_empty() and not is_same(old, controls.failures):
				solves += 1
			d.wreck._process(1.0 / 60)
		dump(f, "AFTER")
		if id == "jensen-das-ugly-stik-60":
			show = false
			print("HIDDEN solves=",solves," mechanisms=",mechanisms.size()," twin=",d.wreck._twin.is_visible_in_tree())
			var c = s.surfaces()
			var pose = f._current_pose()
			var reference = sim.checkpoint()
			var transforms = snapshot(f._airplane.root)
			var copy = snapshot(d.wreck._twin)
			for held in [false,true,false,true]:
				var times = []
				f._present_controls(c,held)
				f._present_aircraft_root(pose,held)
				for batch in 41:
					var start = Time.get_ticks_usec()
					for n in 32:
						f._present_aircraft_root(pose,held)
						f._present_controls(c,held)
					times.append((Time.get_ticks_usec()-start)/32.0)
				times.sort()
				print("HIDDEN held=",held," median_us=",times[20]," p95_us=",times[38]," max_us=",times[-1]," checkpoint=",reference==sim.checkpoint()," source=",transforms == snapshot(f._airplane.root)," twin=",copy == snapshot(d.wreck._twin))
		s.reset()
		dump(f, "RESET")
		f.free()
		await process_frame
	quit()

func snapshot(model):
	var out = [model.transform]
	for n in model.find_children("*","Node3D",true,false):
		out.append(n.transform)
	return out

func dump(f, phase):
	var p = f._profile_smoke
	var d = f._crash_director
	var states = {}
	if p:
		for slot in p._emitters:
			var e = p._emitters[slot]
			states[slot] = [e.amount, e.lifetime, e.visible, e.is_visible_in_tree(), e.emitting, e.speed_scale, p._last_tick, p._presentation_time_s]
	print(phase," ", f.session.sim.tick, " ",f.session.sim.paused, " ", d.active," ",d._age, " ",f._airplane.root.visible," ", f._profile_smoke_request()," ", states)
```

</details>

<details>
<summary>Helicopter, quad and airship</summary>

#### Experiment `heli.gd`

```gdscript
extends SceneTree
const Flight = preload("res://helicopter_main.gd")
const Profile = preload("res://input/controller_profile.gd")

class Probe extends Flight:
	var cache_enabled := false
	var builds := 0
	var device := ""
	var snapshot := {}
	var locale := ""
	var cached := ""
	func controller_controls_text() -> String:
		var lang := TranslationServer.get_locale()
		if cache_enabled and device == session.radio.device_name and locale == lang and snapshot == session.radio.profile:
			return cached
		builds += 1
		if not cache_enabled:
			return super()
		cached = super()
		device = session.radio.device_name
		snapshot = session.radio.profile.duplicate(true)
		locale = lang
		return cached

func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()

func _run() -> void:
	var flight := Probe.new()
	flight.interactive_start = true
	flight.set_user_args(PackedStringArray(["--soundscape=off"]))
	root.add_child(flight)
	assert(flight.startup_error.is_empty() and flight.session != null)
	var session: Node = flight.session
	session.sim.set_paused(true)
	var body: PackedFloat64Array = session.sim.state.duplicate()
	flight._present(0.0)
	print("HUD visible at startup ", flight._hud_layer.visible)
	flight.set_overlays_visible(true)
	var raw := []
	for test in 7:
		var t := Time.get_ticks_usec()
		for i in 100:
			body[2] = -i * 0.075
			flight._update_hud(body, false)
		raw.append((Time.get_ticks_usec() - t) / 100.0)
	raw.sort()
	print("Keyboard median us ",raw[3])
	session.radio.connect_device(42, {"known":true, "name":"Synthetic gamepad"}, Profile.defaults())
	assert(session.radio.connected)
	flight._present(0.0)
	var reference := flight._hud.text
	flight.set_overlays_visible(false)
	var before := flight.builds
	for i in 16:
		flight._present(0.0)
	assert(before == flight.builds)
	print("Hidden prompt builds ", flight.builds - before)
	flight.set_overlays_visible(true)
	for full in [false,true]:
		var times := [[],[]]
		var builds := [0,0]
		var repeats := 60 if full else 150
		for trial in 8:
			for mode: int in ([0,1] if trial % 2 == 0 else [1,0]):
				flight.cache_enabled = mode == 1
				var n := flight.builds
				var t := Time.get_ticks_usec()
				if full:
					for i in repeats:
						flight._present(0.0)
				else:
					for i in repeats:
						body[2] = -i * 0.075
						flight._update_hud(body, false)
				var elapsed := (Time.get_ticks_usec() - t) / float(repeats)
				if trial:
					times[mode].append(elapsed)
					builds[mode] += flight.builds - n
				if full:
					assert(reference == flight._hud.text)
		for mode in 2:
			times[mode].sort()
			print("full=",full," cached=",mode," builds=",builds[mode]," us=",times[mode])
	flight.cache_enabled = true
	var checks := 0
	for key in ["actions","glyph","name","language","recorder","hold","unhold"]:
		match key:
			"actions": session.radio.profile.actions = {helicopter_arm = {type = "button", button = 25}}
			"glyph": session.radio.profile.presentation.glyph_family = "playstation"
			"name": session.radio.device_name = "Test radio"
			"language": TranslationServer.set_locale("es")
			"recorder": flight.recorder.note = "Test 123"
			"hold": flight.set_overlays_visible(false)
			"unhold":
				session.radio.profile.actions.helicopter_arm.button = 26
				flight.set_overlays_visible(true)
		if not flight._hud_layer.visible:
			continue
		flight.cache_enabled = true
		flight._update_hud(body, false)
		var text := flight._hud.text
		flight.cache_enabled = false
		flight._update_hud(body, false)
		assert(text == flight._hud.text)
		checks += 1
	print("HUD parity cases ",checks)
	flight.free()
	quit()
```

#### Experiment `quad.gd`

```gdscript
extends SceneTree
const V = preload("res://vehicles/multirotor/multirotor_visual.gd")
const Data = preload("res://physics/multirotor_data.gd")
const C = preload("res://vehicles/multirotor/multirotor_catalog.gd")
const B = preload("res://render/propeller_blur.gd")
const Model = preload("res://assets/multirotors/ion-r5/ion_r5.glb")
var cooked := []
var model_sha := ""
var data := {}

func _initialize() -> void:
	_run.call_deferred()

# Per-rotor, no retained scene nodes. Work here represents an offline cook.
func bake(v: V) -> void:
	model_sha = FileAccess.get_sha256(V.MODEL_PATH)
	for r in v.rotors:
		var m: Dictionary = r.blur.measured
		assert(m.surfaces.size() == 1)
		var s: Dictionary = m.surfaces[0]
		var d: ArrayMesh = r.blur._disc.mesh
		var profile := m.duplicate()
		profile.erase("surfaces")
		profile.erase("colors")
		var flags := []
		for mat in m.colors:
			assert(mat == null or mat == s.material)
			flags.append(mat != null)
		cooked.append({profile=profile, blade_name=s.node.name, surface=s.surface,
			origin=s.transform, reach=s.rmax, mat_name=s.material.resource_name, flags=flags, disc=d})
		print(r.pivot.name, " r=", m.radius, " hub=",m.hub_radius," coverage_hash=",hash(m.coverage),
			" triangles=",s.arrays[Mesh.ARRAY_INDEX].size()/3.0," disc_surfaces=",d.get_surface_count())

func bind(v: V, index: int, use_disc: bool) -> void:
	var c: Dictionary = cooked[index]
	var r: Dictionary = v.rotors[index]
	var blade: MeshInstance3D = r.pivot.get_node(NodePath(str(c.blade_name)))
	var material := blade.get_active_material(c.surface)
	assert(B.relative(r.pivot,blade) == c.origin and material.resource_name == c.mat_name)
	var b := B.new()
	b.name = "PropellerBlur"
	b.set_meta(&"shadow_excluded",true)
	b._propeller = r.pivot
	b.measured = c.profile.duplicate()
	b.measured.colors = []
	for flag in c.flags:
		b.measured.colors.append(material if flag else null)
	b.measured.surfaces = [{node=blade, surface=c.surface, material=material, transform=c.origin,
		arrays=blade.mesh.surface_get_arrays(c.surface),rmax=c.reach}]
	b._build_copies()
	if not use_disc:
		b._build_disc()
	else:
		var disc := MeshInstance3D.new()
		disc.name = "disc"
		disc.mesh = c.disc
		for ix in disc.mesh.get_surface_count():
			var mat := disc.mesh.surface_get_material(ix).duplicate() as StandardMaterial3D
			disc.set_surface_override_material(ix,mat)
			b._disc_materials.append(mat)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.visible = false
		b._disc = disc
		b.add_child(disc)
	v.root.add_child(b)
	r.blur = b

func build(mode: int) -> V:
	var v := V.new()
	var ok := v.build(data, V.MODEL_PATH, mode == 0)
	assert(ok and v.complete_rotors)
	if mode == 1 or mode == 2:
		var sha := FileAccess.get_sha256(V.MODEL_PATH)
		assert(sha == model_sha)
		for i in 4:
			bind(v,i,mode == 2)
	return v

func visible(v: V) -> Array:
	var rows := []
	for mi: MeshInstance3D in v.root.find_children("*","MeshInstance3D",true,false):
		if mi.is_visible_in_tree():
			for i in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(i) as BaseMaterial3D
				rows.append([mi.global_transform,mi.cast_shadow,var_to_bytes(mi.mesh.surface_get_arrays(i)),
					mat.albedo_color,mat.roughness,mat.metallic,mat.transparency])
	return rows

func _run() -> void:
	var doc := Data.load_file(C.DATA_PATH)
	data = Data.prepare(doc.data, doc.sha256).prepared
	var seed := build(0)
	bake(seed)
	seed.root.free()
	var samples := [[],[],[],[]]
	for trial in 8:
		for mode: int in ([0,1,2,3] if trial % 2 == 0 else [3,2,1,0]):
			var t := Time.get_ticks_usec()
			var v := build(mode)
			var dt := Time.get_ticks_usec() - t
			if trial:
				samples[mode].append(dt)
			v.root.free()
	for i in 4:
		samples[i].sort()
		print(["stock","profile","profile+disc","parked"][i], " us ",samples[i])
	var stock := build(0)
	var optimized := build(2)
	root.add_child(stock.root)
	root.add_child(optimized.root)
	var body := PackedFloat64Array([1,2,-3,0,0,0,1,0,0,0,0,0,0])
	var frames := [[0,0,0,0],[0,60,600,1800],[60,400,66,41],[400,400,400,400],[400,0,60,0],[75,75,75,75],[0,0,0,0]]
	for k in frames.size():
		body[0] += 0.75
		for v: V in [stock,optimized]:
			v.set_rotor_health(PackedFloat64Array([1,0,0.5,1] if k == 4 else [1,1,1,1]))
			v.pose(body,PackedFloat64Array(frames[k]),0.0 if k == 2 else 0.016)
		assert(visible(stock) == visible(optimized))
		for i in 4:
			assert(stock.blur_fraction(i) == optimized.blur_fraction(i))
	print("Visible geometry and active material parity frames ",frames.size())
	stock.root.free()
	optimized.root.free()
	quit()
```

#### Experiment `blimp.gd`

```gdscript
extends SceneTree
const Visual := preload("res://vehicles/airship/airship_visual.gd")
const Catalog := preload("res://vehicles/airship/airship_catalog.gd")
const DAY := {"local_seconds":43200.0,"sun_elevation_deg":40.0}
const NIGHT := {"local_seconds":75600.0,"sun_elevation_deg":-12.0}
const REST := [0,0,0,0,0,0,1,0,0,0,0,0,0]

class Probe extends Visual:
	var paired := false
	var passes := 0
	func _follow_lights() -> void:
		if paired:
			return
		if is_instance_valid(_night_kit) and _night_kit.visible and _night_kit.get_meta("dynamic", false):
			passes += 1
		super()
	func frame(body: PackedFloat64Array, controls: PackedFloat64Array, time: float, lighting: Dictionary, single: bool) -> void:
		paired = single
		pose(body,controls,0.016)
		paired = false
		update_lighting(0.016,time,lighting)

func _initialize() -> void:
	_run.call_deferred()

func setup(skin: String) -> Probe:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.DATA_PATH))
	var v := Probe.new()
	assert(v.build(raw.presentation,skin))
	root.add_child(v.root)
	var cfg := v.configure_lighting({})
	assert(cfg.ok, str(cfg))
	return v

func lamps(v: Probe) -> Array:
	var result := []
	if v._night_kit != null and v._night_kit.visible:
		for n: Node3D in v._night_kit.get_children():
			result.append([n.name,n.visible,n.transform,n.global_transform])
	return result

func _run() -> void:
	var body := PackedFloat64Array(REST)
	var controls := PackedFloat64Array([0.6,0.6,0.2,-0.3,0,0,0,0,0,0])
	var v := setup(Catalog.DEFAULT_SKIN)
	for lighting: Dictionary in [NIGHT,DAY]:
		var samples := [[],[]]
		var counts := [0,0]
		for trial in 8:
			for mode: int in ([0,1] if trial % 2 == 0 else [1,0]):
				v.frame(body,controls,0.0,lighting,mode == 1)
				v.passes = 0
				var t := Time.get_ticks_usec()
				for i in 300:
					controls[7] = 0.25 * sin(0.02 * i)
					v.frame(body,controls,0.016*i,lighting,mode == 1)
				var dt := (Time.get_ticks_usec()-t) / 300.0
				if trial:
					samples[mode].append(dt)
					counts[mode] += v.passes
		for mode in 2:
			samples[mode].sort()
			print("lighting=",lighting," mode=",mode," us=",samples[mode]," passes=",counts[mode])
	var follow := 0
	for node in v._night_kit.get_children():
		if node.has_meta("follow"):
			follow += 1
	print("children=",v._night_kit.get_child_count()," follow=",follow)
	v.root.free()
	var checks := 0
	for skin: String in Catalog.SKIN_IDS:
		var stock := setup(skin)
		var optimized := setup(skin)
		for i in 24:
			body[1] = 4.0 + 0.02 * i
			controls[7] = 0.3 * sin(0.2 * i)
			var lighting: Dictionary = NIGHT if i >= 4 and i < 21 else DAY
			for a: Probe in [stock,optimized]:
				a.model.scale = Vector3.ONE * (1.5 if i in range(11,17) else 1.0)
				a.frame(body,controls,i*0.016, lighting, a == optimized)
			assert(lamps(stock) == lamps(optimized) and stock.light_state() == optimized.light_state())
			checks += 1
		stock.root.free()
		optimized.root.free()
	print("Lamp parity cases=",checks)
	quit()
```

#### Experiment `led.gd`

```gdscript
extends SceneTree
const Model := preload("res://aircraft/hx700_model.gd")
const Kit := preload("res://render/rotor/heli_night_lights.gd")
const DAY := 45.0
const NIGHT := -10.0
const SPEED := {omega_rad_s=167.0,tail_omega_rad_s=778.0}

func _initialize() -> void:
	_run.call_deferred()

# The anonymous script is compiled in memory. Only update_visual() changes.
func candidate() -> GDScript:
	var needle := "  light.set_gain(factor)"
	var s := GDScript.new()
	assert(FileAccess.get_file_as_string("res://render/rotor/heli_night_lights.gd").count(needle) == 1)
	s.source_code = FileAccess.get_file_as_string("res://render/rotor/heli_night_lights.gd").replace(needle, "  if not light.visible: continue\n" + needle)
	assert(s.reload() == OK)
	return s

func build(script: Script) -> Node3D:
	var model := Model.build()
	root.add_child(model.root)
	var k: Node3D = script.new()
	k.name = "HelicopterNightKit"
	k.model = model
	Kit.Exposure.register()
	Kit.Clock.register()
	k._build()
	model.root.add_child(k)
	k.update_visual(DAY,1.0)
	assert(k._rotors.size() == 2)
	return k

func shown(k: Node3D) -> Array:
	var a := [k.active_mode, k.visible, k._beacon.visible, k._landing.visible, k._landing.light_energy]
	for o in k._optics:
		a.append([o.node.visible,o.material.get_shader_parameter("radiance"),o.material.get_shader_parameter("display_cap")])
	for r in k._rotors:
		var node: Node3D = r.node
		a.append(node.visible)
		if node.is_visible_in_tree():
			a.append(node.transform)
			for mat: ShaderMaterial in [node.top_material,node.bottom_material]:
				for param in ["omega_rad_s","phase_rad","effect_gain","shutter_s"]:
					a.append(mat.get_shader_parameter(param))
	return a

func _run() -> void:
	var kits := [build(Kit),build(candidate())]
	for cond in [["auto", DAY], ["nav", NIGHT], ["all", NIGHT], ["off", NIGHT]]:
		var samples := [[],[]]
		for trial in 8:
			for mode: int in ([0,1] if trial % 2 == 0 else [1,0]):
				var k: Node3D = kits[mode]
				k.set_mode(cond[0])
				var sun: float = cond[1]
				var t := Time.get_ticks_usec()
				for i in 600:
					k.update_visual(sun,1.0,SPEED,float(i)/60.0,float(i)/13.0,true,43200.0)
				var dt := (Time.get_ticks_usec() - t) / 600.0
				if trial:
					samples[mode].append(dt)
		for mode in 2:
			samples[mode].sort()
			print("condition=",cond," mode=",mode," us=",samples[mode])
		assert(shown(kits[0]) == shown(kits[1]))
	var frames := 0
	var active := 0
	for condition in [["off", NIGHT], ["auto", DAY], ["auto", 0.5], ["auto", -3.9], ["nav", NIGHT],
			["all", DAY], ["off", NIGHT], ["auto", NIGHT]]:
		for j in 10:
			frames += 1
			for k in kits:
				k.set_mode(condition[0])
				k.model.main_rotor_tilt.rotation.x = 0.02 * sin(0.11*frames)
				k.update_visual(condition[1],2.0,SPEED,1.2*frames,12.7*frames,j%2 == 0,43200.0)
			assert(shown(kits[0]) == shown(kits[1]))
			if kits[0]._rotors[0].node.is_visible_in_tree():
				active += 1
	print("parity cases=",frames," active=",active)
	for k in kits:
		k.model.root.free()
	quit()
```

</details>

<details>
<summary>Field lighting, cloud cooking and cache recovery</summary>

#### Experiment `tiers.gd`

```gdscript
extends SceneTree
const Policy := preload("res://render/lighting/scene_light_policy.gd")
const Field := preload("res://render/landscape_upgrade/airfield_lighting.gd")
const F := preload("res://render/world/field_lights.gd")
const Occupancy := preload("res://render/lighting/scene_light_occupancy.gd")
class Test extends Occupancy:
	var skip := false
	var ranks := 0
	func rank_light(group: Dictionary, target: Vector3, datum: float, views: Array[Camera3D]) -> void:
		if skip and group.minimum > Policy.level: return
		ranks += 1
		super(group,target,datum,views)

func _initialize():
	run.call_deferred()

func run():
	preload("res://render/shader_clock.gd").register()
	var data := preload("res://data/field_loader.gd").load_from().field as Dictionary
	var scenery := preload("res://scenery/scenery_loader.gd")
	var lights := F.load_from().lights as Dictionary
	var field := Field.build(data,lights,scenery.load_from(scenery.DEFAULT_PATH,data).scenery) as Field
	var view := SubViewport.new()
	view.size = Vector2i(1920,1080)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.look_at_from_position(Vector3(0,8,20),Vector3(0,0,-8),Vector3.UP)
	camera.current = true
	var flood := F.build(lights)
	view.add_child(flood)
	view.add_child(field)
	field.bind_environment(Environment.new(),flood,1000.0)
	field.set_activation("on")
	var t := Test.new()
	field._occupancy = t
	t.attach(field)
	var route := []
	for x in range(-64,64,4):
		route.append(Vector3(x,12,0))
	route.append_array([Vector3(-50,0.12,-8.6),Vector3(-51,0.12,-11),Vector3(-51,0.12,-14.6)])
	for level in [1,2,3,5]:
		Policy.level = level
		Policy.revision += 1
		field._capture_budget_details = true
		var receipts := []
		var same := 0
		for skip in [false,true]:
			t.skip = skip
			field.update_marker_target(Vector3(0,20,0))
			field._grants.clear()
			field._budget_revision = -1
			t.ranks = 0
			for i in route.size():
				field.update_marker_target(route[i])
				var r: Dictionary = field.get_meta("scene_light_budget")
				if not r.ok:
					quit(1)
					return
				if not skip: receipts.append(r)
				elif r == receipts[i]: same += 1
				else: print("mismatch ",i," ",receipts[i]," vs ",r)
			print("tier ",level," skip ",skip," calls ",t.ranks," grants ",field._grants.size()," tests ",same)
		field._capture_budget_details = false
		var results := [[],[]]
		for block in 8:
			for step in 2:
				var mode := (block+step)%2
				t.skip = mode == 1
				var start := Time.get_ticks_usec()
				for point: Vector3 in route: field.update_marker_target(point)
				var dur := Time.get_ticks_usec()-start
				if block: results[mode].append(dur)
		for times in results: times.sort()
		t.ranks = 0
		t.skip = false
		for i in 60: field.update_marker_target(route[-1])
		print("route us ",results," stationary calls ",t.ranks)
	view.free()
	quit()
```

#### Experiment `cook.py`

```python
import pathlib, subprocess as sp, sys, time, hashlib, os
d = pathlib.Path(__file__).resolve().parent
src = (pathlib.Path(sys.argv[1]) / 'tools/clouds/cook.cpp').read_text()
for seed in (1253,105982,210711,315440):
    sel = 'constexpr std::uint32_t kSeed = 1253;'
    assert src.count(sel) == 1
    (d/'cook.cpp').write_text(src.replace(sel,sel.replace('1253',str(seed))))
    sp.run([os.getenv('CXX','c++'),'-O3','-std=c++17','-ffp-contract=off','-fno-fast-math',d/'cook.cpp','-o',d/'cook'],check=True)
    path = d/f'{seed}.rgh'
    start = time.monotonic()
    sp.run([d/'cook',path],check=True)
    print(seed, round((time.monotonic()-start)*1000,1),hashlib.sha256(path.read_bytes()).hexdigest(),flush=True)
```

#### Experiment `clouds.gd`

```gdscript
extends SceneTree
const SkyCfg = preload("res://environment/sky_appearance_config.gd")
const A = preload("res://render/atmosphere.gd")
const C = preload("res://render/cloud_shadow_map.gd")
func _initialize():
	run.call_deferred()

func run():
	var ids := {}
	for name in SkyCfg.EXPECTED_PRESET_IDS:
		if not A.configure_appearance(SkyCfg.for_preset(name)):
			quit(1)
			return
		var seeds := A._sky_relief_seeds(A.Spec.ATMOSPHERE)
		print(name," ",seeds," caster ",A._shadow_layer_index() if A._appearance_enabled else -1)
		for seed in seeds: ids[seed] = true
	var path: String = OS.get_cmdline_user_args()[0]
	var total := 0
	for id in ids:
		var raw := FileAccess.get_file_as_bytes(path+"/%d.rgh" % id)
		var im := Image.create_from_data(C.SIZE,C.SIZE,false,Image.FORMAT_RGH,raw)
		im.set_meta("cloud_seed", id)
		im.set_meta("cloud_recipe", C.STOCK_RECIPE)
		var fn := path + "/%d.res" % id
		if ResourceSaver.save(im, fn, ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		var read := ResourceLoader.load(fn,"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
		var n := FileAccess.open(fn, FileAccess.READ).get_length()
		if read == null or read.get_data() != raw or not C._validate_image(read,id).is_empty() or C._validate_image(read,id+1).is_empty():
			quit(1)
			return
		if id == C.STOCK_SEED:
			print("stock identical ",(load(C.STOCK_TILE) as Image).get_data() == raw)
		else: total += n
		print("valid ",id," bytes ",n)
	print("extra ",total)
	var image := (load(C.STOCK_TILE) as Image).duplicate() as Image
	for fmt in [Image.FORMAT_RGH, Image.FORMAT_RGBH, Image.FORMAT_RGBAH]:
		var src := image.duplicate() as Image
		src.convert(fmt)
		var times := []
		for i in 8:
			var copy := src.duplicate() as Image
			var start := Time.get_ticks_usec()
			copy.convert(Image.FORMAT_RGH)
			var elapsed := Time.get_ticks_usec()-start
			if i: times.append(elapsed)
			if not C._validate_image(copy,C.STOCK_SEED).is_empty():
				quit(1)
				return
		times.sort()
		print(fmt," conversion us ",times)
	quit()
```

#### Experiment `slots.gd`

```gdscript
extends SceneTree
const C = preload("res://render/cloud_shadow_map.gd")
const A = preload("res://render/atmosphere.gd")
const S = preload("res://environment/sky_appearance_config.gd")
func _initialize():
	run.call_deferred()

func seeds(preset,seed) -> Array:
	var cfg = S.for_preset(preset)
	cfg.seed = seed
	if not A.configure_appearance(cfg): return []
	return A._sky_relief_seeds(A.Spec.ATMOSPHERE)

func run():
	for ready in [false,true]:
		OS.set_environment(C.ENVIRONMENT_KEY, "1")
		var a := ShaderMaterial.new()
		a.shader = preload("res://render/sky.gdshader")
		var b := ShaderMaterial.new()
		b.shader = a.shader
		var first := seeds("prestorm",1253)
		var next := seeds("broken",1254)
		C.apply_sky(a,first)
		if ready:
			for id in first:
				var image := Image.create_empty(C.SIZE,C.SIZE,false,Image.FORMAT_RGH)
				for i in C.SAMPLE_COUNT:
					var point := C._sample_point(i)
					image.set_pixel(point.x,point.y,C._reference_sample(id,point))
				C._complete_bake(self,id,image,"")
		C.apply_sky(b,next)
		var key = C._consumer_key(b,1)
		print("ready=",ready," ",first," ",next," before ",C._consumers[key].status)
		var fewer := seeds("broken",1253)
		C.apply_sky(a,fewer)
		for i in 10:
			C.apply_sky(a,fewer)
			C.diagnostics()
		print("after ",C._consumers[key].status," keys ",C._tiles.keys()," referenced ",C._seed_referenced(first[2]))
		C.apply_sky(b,next)
		print("self refresh ",C._consumers[key].status," keys ",C._tiles.keys())
		OS.set_environment(C.ENVIRONMENT_KEY,"0")
		C.diagnostics()
		await process_frame
		await process_frame
	quit()
```

</details>

<details>
<summary>Native firefly comparison and habitat survey</summary>

#### Experiment `compare.py`

```python
from pathlib import Path
import subprocess as sp,os,sys
d=Path(__file__).resolve().parent
src=Path(sys.argv[1]).resolve()/'research/native-kernel/src'
h=(src/'ambient_fireflies.hpp').read_text()
trial='namespace openrc::ambient_fireflies {\nclass Trial {'+h.split('class Population {',1)[1]
for a,b in [('shift = -1;','shift = 0;'),('if (shift == 0)','if (f.gain * pulse(u) > 0.003)')]:
    assert trial.count(a)==1
    trial=trial.replace(a,b)
(d/'trial.hpp').write_text(trial)
next_case=trial.replace("class Trial {","class Fixed {").replace("shift <= 0","shift <= 1").replace("if (perch && residents > 1)","if (!shift && perch && residents > 1)")
(d/'fixed.hpp').write_text(next_case)
sp.run([os.getenv('CXX','c++'),'-O3','-std=c++17','-ffp-contract=off','-fno-fast-math','-I',src,d/'flash.cpp','-o',d/'flash'],check=True)
sp.run([d/'flash'],check=True)
```

#### Experiment `flash.cpp`

```cpp
#include "ambient_fireflies.hpp"
#include "trial.hpp"
#include "fixed.hpp"
#include <chrono>
#include <cstdio>
#include <cassert>
using namespace openrc::ambient_fireflies;
using Clock = std::chrono::steady_clock;
volatile double sink = 0;
Input at(int i) {
    Input x;
    x.tick = i*4;
    x.fraction = (i%3)*0.25;
    x.eye = {0,1.7,0};
    x.sun_elevation_deg = -6;
    x.wind = {0.6,0,0};
    return x;
}
template<class T> double time_it(T& p) {
    double sum=0;
    auto t=Clock::now();
    for(int i=0;i<6000;i++) {
        auto f=p.evaluate(at(i));
        sum+=f.activity+f.count;
        for(int j=0;j<f.count*row;j++) sum+=f.rows[j];
    }
    sink=sum;
    return std::chrono::duration<double,std::micro>(Clock::now()-t).count()/6000;
}
int main() {
    for(int count: {8,48}) {
        std::vector<Site> sites;
        for(int i=0;i<count;i++) sites.push_back({{10.+8*i,0,10.},2.5,i%4});
        Population a;
        Trial b;
        assert(a.configure(2063,sites) && b.configure(2063,sites));
        int emitted=0;
        for(int i=0;i<36000;i++) {
            auto x=at(i);
            if (i>=18000) {
                x.reduced_flashes=i%97==0;
                x.sun_elevation_deg=(i%61)-36;
                x.wind.z=(i%11)*0.5;
                x.rain_mm_h=(i%9)*0.2;
                x.eye.x=(i%1200)-600;
            }
            auto y=a.evaluate(x), z=b.evaluate(x);
            assert(y.count==z.count && y.activity==z.activity && y.rows==z.rows);
            emitted+=y.count;
        }
        std::vector<double> s,r;
        for(int i=0;i<10;i++) {
            double u,v;
            if(i%2) {u=time_it(a); v=time_it(b);}
            else {v=time_it(b); u=time_it(a);}
            if(i) {s.push_back(u); r.push_back(v);}
        }
        std::sort(s.begin(),s.end()); std::sort(r.begin(),r.end());
        printf("sites %d rows %d median us %.3f -> %.3f\n",count,emitted,s[4],r[4]);
    }
    Population p; Fixed fixed;
    assert(fixed.configure(2063,{{{10.,0.,10.},2.5,edge}}));
    assert(p.configure(2063,{{{10.,0.,10.},2.5,edge}}));
    for(int i=0;i<18000;i++){
        auto x=at(i);
        double t=(x.tick+x.fraction)/hz;
        auto f=male_call(2063,0,t,1);
        double power=f.gain*pulse((t-f.onset)/f.width);
        if(power>0.1 && f.valid && in_bout(2063,0,f.onset,1.) && !p.evaluate(x).count) {
            auto z=fixed.evaluate(x);
            assert(z.count>0);
            bool seen=false;
            for (int j=0;j<z.count;j++) seen|=z.rows[j*row+3]==power;
            assert(seen);
            printf("corrected %d rows, power matched\n",z.count);
            printf("next event tick %lld + %.2f onset %.6f power %.6f rows 0\n",
                (long long)x.tick,x.fraction,f.onset,power);
            return 0;
        }
    }
    return 1;
}
```

#### Experiment `survey.gd`

```gdscript
extends SceneTree
const Bugs = preload("res://scenery/ambient/fireflies.gd")
const Field = preload("res://data/field_loader.gd")
const Lights = preload("res://render/world/field_lights.gd")
func _initialize():
	run.call_deferred()
func run():
	var code := FileAccess.get_file_as_string("res://scenery/ambient/fireflies.gd")
	code = code.replace("static func _collect(", "static var reads := []\nstatic func _collect(")
	code = code.replace("for i in range(0, count, stride):", "reads.append([count,range(0,count,stride).size()])\n\t\t\tfor i in range(0, count, stride):")
	var counter := GDScript.new()
	counter.source_code = code
	if counter.reload() != OK:
		quit(1)
		return
	root.size=Vector2i(1920,1080)
	var f = preload("res://main.tscn").instantiate()
	f.aircraft_id = "jensen-das-ugly-stik-60"
	root.add_child(f)
	f.set_process(false)
	f.session.set_physics_process(false)
	f.session.sim.set_physics_process(false)
	f.session.hold("menu")
	var data = Field.load_from().field
	var lights = Lights.load_from()
	var times := []
	for i in 8:
		var t := Time.get_ticks_usec()
		Bugs.survey(f._field_node,data,lights,48)
		if i: times.append(Time.get_ticks_usec()-t)
	times.sort()
	counter.survey(f._field_node,data,lights,48)
	var total := 0
	var excess := 0
	var maximum := 0
	var over := 0
	for row in counter.reads:
		total += row[1]
		maximum = maxi(maximum,row[1])
		if row[1]>3000:
			excess+=row[1]-3000
			over+=1
	print("Club ",preload("res://render/scene_detail.gd").level()," batches ",counter.reads.size()," reads ",total," over ",over," excess ",excess," max ",maximum," survey us ",times)
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.mesh = QuadMesh.new()
	root.add_child(batch)
	for size in [2999,3000,3001,5999,6000,6001]:
		batch.multimesh.instance_count = size
		counter._collect(batch,0,{})
		print("boundary ",counter.reads[-1])
	batch.free()
	f.free()
	quit()
```

</details>

## Round 8 replay

Use the Linux x86-64 editor build `4.8.beta2.official.cafc17a19` with assertions, a disposable imported checkout of [7ec67573](https://github.com/bultodepapas/OpenRCsimulator/commit/7ec67573700f201c971f0b2fedb40b09fc5df201), Python 3 and g++ with C++17 support. The audit branch retains an older application tree. Download the raw Markdown from this branch separately and run from the tested checkout root. Use the reference simulation for the closest comparison. The normal companion launch intentionally requires the qualified runtime.

The runner extracts no game assets and changes no tracked game files. It uses private temporary user profiles and leaves logs, generated input data and the four comparison executables in the printed directory. The grid probe builds against the existing repository header. For the baseline revision, optional arguments `cars`, `airship`, `fleet` and `companions` select individual groups. The timings are diagnostics. Success means the probes ran and their explicit checks passed. Several print the current faulty result.

For the negative control, use another disposable copy. Apply the `held_key` declaration and control-call replacement from `convoy.gd` to `app/ai/companions/agent.gd`. Leave the source hashes unchanged. Run only `test_companions_behavior_manifest.gd` with `OPENRC_BEHAVIOR_EXPECT_REFUSAL=1`. The expected rejection verifies that the source admission check still works.

```bash
set -e
export GODOT=/absolute/path/to/godot
export REPORT=/absolute/path/to/OPENRC-CONSOLIDATED-RETEST-2026-12-13.md
"$GODOT" --headless --audio-driver Dummy --path app --import
PROBES=$(python3 - <<'PY'
import os, pathlib, re, tempfile
text = pathlib.Path(os.environ["REPORT"]).read_text(encoding="utf-8")
folder = pathlib.Path(tempfile.mkdtemp(prefix="openrc-retest8-"))
pattern = r"^#### Trial `([a-z0-9_]+\.(?:gd|cpp|py))`\n\n\x60{3}[a-z]+\n(.*?)^\x60{3}$"
files = re.findall(pattern, text, flags=re.M | re.S)
assert len(files) == len({name for name, _ in files}) == 15
for name, source in files:
    (folder / name).write_text(source, encoding="utf-8")
print(folder)
PY
)
echo "$PROBES"
python3 "$PROBES/replay8.py"
```

<details>
<summary>Run the 36 stock regression scripts on a clean test profile</summary>

```bash
set -e
(
    P=$(mktemp -d)
    export HOME="$P" XDG_DATA_HOME="$P/data" XDG_CACHE_HOME="$P/cache" XDG_CONFIG_HOME="$P/config"
for suite in \
    aircraft_flight_shell aircraft_model_manifest airship_activity airship_assets \
    airship_presentation airship_workshop_flow companions_behavior_manifest companions_draft_refresh \
    companions_manager companions_presentation companions_profiles companions_render_interpolation \
    companions_restore companions_shell control_surface_observation control_surfaces \
    frames gear_visual_contacts ground_gear_pose_cache lighting_patterns \
    projected_shadow rcv36_effects rcv38_lights rcv_activity \
    rcv_airfield_track rcv_effects_activity rcv_ground_effects rcv_prepared_road \
    rcv_presentation rcv_render_audit rcv_road_batch rcv_track_view \
    rcv_wet_effects retractable_gear timber_ground vehicle_shadow_cue
do
    "$GODOT" --headless --audio-driver Dummy --path app --script "res://tests/test_$suite.gd"
done
)
```

</details>

For the later checkout, keep the extracted directory and switch to a separate imported [53a607fa](https://github.com/bultodepapas/OpenRCsimulator/commit/53a607fad64c40b96eb9060af324f570dcf45ad4) checkout. Run `python3 "$PROBES/replay8.py" paint` there. Run the manifest and profile tests there normally, without the refusal environment variable. For the exact UI reproduction, extract `route.gd` from the [Round 7 experiments](#round-7-experiments) in a different directory and launch it with a fresh temporary profile. Use a second fresh profile for the control, setting `initial.companion_config.enabled = false` and changing the expected active count to zero. Launch `convoy.gd` as in the runner for three. At this revision both enabled launches should report the two rejected sources before any timing. Run the Round 7 `survey.gd` and the [two-reader fixture](#round-5-reproduction) on that same revision to check the carryover results.

<details>
<summary>Run the probes</summary>

#### Trial `replay8.py`

```python
from pathlib import Path
import os, re, subprocess as sp, tempfile, sys
root=Path.cwd()
d=Path(__file__).resolve().parent
editor=Path(os.environ["GODOT"]).resolve()
assert editor.is_file() and (root/"app/project.godot").is_file()
def native(name,*args):
    cmd=[os.getenv("CXX","g++"),"-std=c++17","-O3","-ffp-contract=off","-fno-fast-math",
         "-I",root/"research/rc-monster-truck/native/src",d/(name+".cpp"),"-o",d/name]
    sp.run(cmd,check=True)
    r=sp.run([d/name,*args],check=True,stdout=sp.PIPE,stderr=sp.STDOUT,timeout=90)
    (d/(name+".native.log")).write_bytes(r.stdout)
    print(name,r.stdout.decode().strip(),flush=True)
def launch(tmp,name,marker,*params):
    env={k:v for k,v in os.environ.items() if not k.startswith("OPENRC_")}
    for k in ("HOME","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME","XDG_STATE_HOME"):
        p=Path(tmp)/k
        p.mkdir(exist_ok=True)
        env[k]=str(p)
    args=[editor,"--headless","--audio-driver","Dummy","--path",root/"app","--script",d/(name+".gd"),"--quit-after","3"]
    if params: args+=["--",*params]
    r=sp.run(args,env=env,cwd=root/"app",stdout=sp.PIPE,stderr=sp.STDOUT,timeout=300)
    log=d/(name+".log")
    log.write_bytes(r.stdout)
    if r.returncode or marker.encode() not in r.stdout or re.search(rb"^(SCRIPT ERROR|ERROR:|FAIL\b)",r.stdout,re.M):
        raise SystemExit("Inspect "+str(log))
    print("passed",name,log,flush=True)
def run(name,marker,*args):
    with tempfile.TemporaryDirectory() as tmp: launch(tmp,name,marker,*args)
selected=sys.argv[1:] or ["cars","airship","fleet","companions"]
assert set(selected)<={"cars","airship","fleet","companions","paint"}
if "paint" in selected:
    run("paint","PAINT stale list retains missing paint")
if "cars" in selected:
    with tempfile.TemporaryDirectory() as tmp:
        launch(tmp,"track","TRACK ok")
        grid,=Path(tmp).rglob("grid.in")
        native("grid",grid,grid.with_suffix(".out"))
        launch(tmp,"verify","GRID parity ok")
    run("cars","CARS ok")
if "airship" in selected:
    run("blimp_shadow","BLIMP SHADOW OK")
    run("blimp_lamps","BLIMP LAMPS OK")
    run("blimp_frames","FRAMES OK 4096",d)
    native("blimp_frames",d/"orientations.bin")
if "fleet" in selected:
    run("fleet","poses exact=840")
    run("lumber","native export frames",d/"moves.bin")
    native("springs",d/"moves.bin")
if "companions" in selected:
    run("convoy","CONVOY OK",d)
    native("cranks",d/"servo.bin")
```

</details>

<details>
<summary>Latest Home paint retest</summary>

#### Trial `paint.gd`

```gdscript
extends "res://tests/test_custom_skin.gd"
const Vehicle = "moonrunner-x99"
const Root = preload("res://app_root.gd")
const Paints = preload("res://app_state/home_paints.gd")
func _run():
	nonce = str(OS.get_process_id())
	CustomPaint._root = "user://bench-%s/" % nonce
	var app = Root.new()
	app.preferences = Preferences.DEFAULTS.duplicate(true)
	app._home_paints = Paints.new("", false)
	var rng = RandomNumberGenerator.new()
	rng.seed = 116
	var bytes = PackedByteArray()
	bytes.resize(256*256*3)
	for i in bytes.size():
		bytes[i] = rng.randi() & 255
	var png = Image.create_from_data(256,256,false,Image.FORMAT_RGB8,bytes).save_png_to_buffer()
	var total = 0
	var id = ""
	var choices = []
	var count = 0
	for n in [0,1,8]:
		while count<n:
			var m = _manifest(CustomPaint.MOONRUNNER_LEGACY_ASSET_SHA256)
			m.label = "Sample %s" % count
			var path = _zip(str(count),m,{"paint.png":png})
			var accepted = CustomPaint.import_file(path,Vehicle)
			assert(accepted.ok)
			total += FileAccess.get_file_as_bytes(path).size()
			id = accepted.id
			count += 1
		choices = Builder.livery_choices(Vehicle)
		assert(CustomPaint.choices(Vehicle).size()==n)
		app._home_paints.remember(Vehicle,id)
		var base = CustomPaint._base(Vehicle)
		assert(base.ok)
		var validation = []
		var times = [[],[]]
		for i in 18:
			if n>0:
				var stamp = Time.get_ticks_usec()
				var check = CustomPaint._load_id(Vehicle,id,base,false)
				if i>0: validation.append(Time.get_ticks_usec()-stamp)
				assert(check.ok)
			for t in [i%2,1-i%2]:
				var start = Time.get_ticks_usec()
				var got = app._home_paint_for(Vehicle) if t==0 else app._home_paint_for(Vehicle,choices.duplicate(true))
				var dt = Time.get_ticks_usec()-start
				assert(got==id)
				if i>0: times[t].append(dt)
		for samples in times: samples.sort()
		if n>0:
			validation.sort()
			print("PAINT selected with verified base ",validation[8])
		print("PAINT n=",n," bytes=",total," choices=",choices.size()," median us=",times[0][8]," ",times[1][8])
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(CustomPaint._path_for(Vehicle,id)))==OK)
	assert(app._home_paint_for(Vehicle,choices.duplicate(true))==id)
	assert(not CustomPaint._load_id(Vehicle,id,CustomPaint._base(Vehicle),false).ok)
	assert(app._home_paint_for(Vehicle)!=id)
	var costs = []
	for i in 11:
		var start = Time.get_ticks_usec()
		assert(CustomPaint._base(Vehicle).ok)
		costs.append(Time.get_ticks_usec()-start)
	costs.sort()
	print("PAINT base median us ",costs[5])
	print("PAINT stale list retains missing paint")
	app.free()
	quit()
```

</details>

<details>
<summary>Truck effects, track bake and C++ mesh parity</summary>

#### Trial `cars.gd`

```gdscript
extends SceneTree
const Catalog = preload("res://vehicles/ground/vehicle_catalog.gd")
const Session = preload("res://sim/ground_vehicle/session.gd")
const Field = preload("res://data/field_loader.gd")
const Lake = preload("res://render/lake/lake_world.gd")
const SimEnv = preload("res://sim/environment.gd")
const FX = preload("res://vehicles/ground/ground_effects.gd")
const Wet = preload("res://vehicles/ground/ground_wet_effects.gd")
const Contact = preload("res://vehicles/ground/contact_debug.gd")
func _initialize():
	check_cars.call_deferred()
func variant(src:String):
	var script = GDScript.new()
	script.source_code=src
	assert(script.reload()==OK)
	return script
func median_pair(job:Callable, n:int):
	var runs=[[],[]]
	for q in 10:
		for k in [q%2,1-q%2]:
			var start=Time.get_ticks_usec()
			for j in n: job.call(k,j)
			var us=(Time.get_ticks_usec()-start)/float(n)
			if q>0: runs[k].append(us)
	for a in runs: a.sort()
	return [runs[0][4],runs[1][4]]
func count_overlays(world):
	var triangles=0
	var surfaces=0
	var targets=0
	for m in world.find_children("*","MeshInstance3D",true,false):
		if not m.is_visible_in_tree() or not m.material_overlay: continue
		assert(m.material_overlay.get_shader_parameter("dirt_amount")==0.0)
		assert(m.material_overlay.get_shader_parameter("wet_amount")==0.0)
		targets+=1
		for j in m.mesh.get_surface_count():
			surfaces+=1
			var n=m.mesh.surface_get_array_index_len(j)
			triangles+=(n if n else m.mesh.surface_get_array_len(j))/3
	return [targets,surfaces,triangles]
func check_cars():
	var wet_source = FileAccess.get_file_as_string("res://vehicles/ground/ground_wet_effects.gd")
	var dry = variant(wet_source.replace("\tvar vehicle_basis := _vehicle_root.global_basis.orthonormalized()", """
	if water_activity <= 0.02 and mud_activity <= 0.02:
		_hide_wheel_pool(wheel_index)
		return
	var vehicle_basis := _vehicle_root.global_basis.orthonormalized()"""))
	var debug_source=FileAccess.get_file_as_string("res://vehicles/ground/contact_debug.gd")
	var fast = variant(debug_source.replace("\tfor axis in 3:", """
	if offsets.has(radius):
		var group: PackedVector3Array = offsets[radius]
		lines.surface_set_color(color)
		for point in group:
			lines.surface_add_vertex(center + point)
		return
	var group := PackedVector3Array()
	for axis in 3:""").replace("\t\t\t_line(center + p, center + q, color)", """
			group.append(p)
			group.append(q)
			_line(center + p, center + q, color)
	offsets[radius] = group
var offsets := {}"""))
	for id in Catalog.IDS:
		var world=Node3D.new()
		root.add_child(world)
		var adapter=load(Catalog.entry(id).model_path)
		var visual=adapter.build()
		assert(visual.ok)
		world.add_child(visual.root)
		var f=Field.load_from()
		var session=Session.new()
		world.add_child(session)
		assert(session.prepare_airfield(f,{},Lake.resolve(f.field).lake,id))
		var model=session.model_snapshot()
		var road=SimEnv.course_road(session.course_snapshot(),true)
		var fx=FX.new()
		assert(fx.prepare(visual,world))
		var wet=[Wet.new(),dry.new()]
		var dbg=[Contact.new(),fast.new()]
		for k in 2:
			assert(wet[k].prepare(visual,world))
			world.add_child(dbg[k])
		var controls={"throttle":0.0,"steering":0.0,"brake":0.0,"reverse":false,"source":"keyboard","armed":true}
		var frames=[]
		assert(session.tick_once(controls) and session.resume())
		controls.throttle=1.0
		for i in 384:
			assert(session.tick_once(controls))
			if i%4!=3: continue
			var state=session.state_snapshot()
			var telemetry=session.telemetry_snapshot()
			frames.append([state,telemetry])
			assert(adapter.draw(visual,state,model.cg_height_above_chassis_datum_m))
			fx.update_render(1.0/60.0,telemetry,controls,road,false,0.0)
			assert(fx._grime_amount==0.0 and fx._wet_amount==0.0)
			for k in 2:
				wet[k].update_render(1.0/60.0,telemetry,false)
				dbg[k].update_snapshot(state,model,telemetry,road)
			assert(wet[0].diagnostic_snapshot()==wet[1].diagnostic_snapshot())
			assert(wet[0]._water_instance_cursor==0 and wet[0]._mud_instance_cursor==0)
			assert(var_to_bytes(dbg[0].lines.surface_get_arrays(0))==var_to_bytes(dbg[1].lines.surface_get_arrays(0)))
		print(id," n=",frames.size()," end speed ",frames[-1][1].speed_m_per_s," clean visible mesh/surface/base triangle ",count_overlays(world)," debug vertices ",dbg[0].lines.surface_get_arrays(0)[0].size())
		var impact=frames[-1][1].duplicate(true)
		impact.wheel_wall_in_contact=PackedByteArray([1,0,1,0])
		impact.hull_in_contact=PackedByteArray([1,0,1,0,1,0,1,0,1])
		for k in 2: dbg[k].update_snapshot(frames[-1][0],model,impact,road)
		assert(var_to_bytes(dbg[0].lines.surface_get_arrays(0))==var_to_bytes(dbg[1].lines.surface_get_arrays(0)))
		var dry_job=func(k,i):
			wet[k].update_render(1.0/60.0,frames[i%96][1],false)
		var debug_job=func(k,i):
			dbg[k].update_snapshot(frames[i%96][0],model,frames[i%96][1],road)
		print(id," wet pair us ",median_pair(dry_job,480)," contact pair us ",median_pair(debug_job,192))
		for k in 2: dbg[k].visible=false
		print(id," hidden debug pair us ",median_pair(debug_job,1920))
		for k in 2: assert(dbg[k].lines.get_surface_count()==0)
		var pairs=[]
		for node in world.find_children("*","MeshInstance3D",true,false):
			if node.material_overlay: pairs.append([node,node.material_overlay])
		var toggle=func(k,i):
			for pair in pairs: pair[0].material_overlay = pair[1] if i%2 or k==0 else null
		print(id," overlay reassign vs toggle us ",median_pair(toggle,200))
		for pair in pairs: pair[0].material_overlay=null
		assert(count_overlays(world)==[0,0,0])
		for pair in pairs: pair[0].material_overlay=pair[1]
		var dirt = func(_n,_e): return {"surface_id":"rc_dirt","height_m":0.0}
		var dirty=frames[-1][1].duplicate(true)
		dirty.wheel_in_contact=PackedByteArray([1,1,1,1])
		dirty.wheel_slip_speed_m_per_s=PackedFloat64Array([1,1,1,1])
		fx.update_render(0.016,dirty,controls,dirt,false,0)
		assert(fx._grime_amount>0)
		for item in pairs: assert(item[1].get_shader_parameter("dirt_amount")>0.0)
		fx.reset()
		print(id," reset ",count_overlays(world))
		for i in 4:
			dirty.environment.wheel_submersion[i]=0.2
			dirty.environment.wheel_mud[i]=0.4
			dirty.environment.wheel_depth_m[i]=0.04
			dirty.environment.wheel_water_height_m[i]=fx._wheel_nodes[i].global_position.y
		var mist=dirty.duplicate(true)
		mist.environment.wheel_mud=PackedFloat64Array([0.03,0.03,0.03,0.03])
		mist.environment.wheel_submersion=PackedFloat64Array([0.03,0.03,0.03,0.03])
		mist.environment.wheel_depth_m=PackedFloat64Array([0,0,0,0])
		mist.wheel_slip_speed_m_per_s=PackedFloat64Array([2,2,2,2])
		for t in [dirty,dirty,frames[-1][1],{},dirty,mist,frames[-1][1]]:
			for k in 2: wet[k].update_render(1.0/60.0,t,false)
			assert(wet[0].diagnostic_snapshot()==wet[1].diagnostic_snapshot())
			for j in 8: assert(wet[0]._rings[j].visible==wet[1]._rings[j].visible)
			if t==dirty: assert(wet[0]._water_instance_cursor>0 and wet[0]._mud_instance_cursor>0)
			if t==mist:
				print(id," mist active versus droplets ",wet[0]._water_active_wheels," / ",wet[0]._water_instance_cursor)
				assert(wet[0]._water_active_wheels==0 and wet[0]._water_instance_cursor>0)
			for kind in ["_water_multimesh","_mud_multimesh"]:
				var a=wet[0].get(kind)
				var b=wet[1].get(kind)
				for j in a.visible_instance_count:
					assert(a.get_instance_transform(j)==b.get_instance_transform(j) and a.get_instance_color(j)==b.get_instance_color(j))
		world.free()
	print("CARS ok")
	quit()
```

#### Trial `track.gd`

```gdscript
extends SceneTree
const View = preload("res://vehicles/ground/airfield_track_view.gd")
const Course = preload("res://physics/ground_vehicle/airfield_course.gd")
const Field = preload("res://data/field_loader.gd")
const Lake = preload("res://render/lake/lake_world.gd")
const SimEnv = preload("res://sim/environment.gd")
const Palette = preload("res://scenery/palette.gd")
var calls := 0
var road: Callable
func counted(n:float,e:float)->Dictionary:
	calls += 1
	return road.call(n,e)
func _initialize():
	var f = Field.load_from()
	var lake = Lake.resolve(f.field)
	var course = Course.build(f,{},lake.lake).course
	var track = course.track
	road = SimEnv.course_road(course,OS.get_name()!="Windows")
	var b = View._bounds(track)
	assert(Course._outside_lake_bank(lake.lake,b.north_max_m,b.east_max_m))
	for i in range(0,lake.lake.bank_ne_m.size(),2): assert(lake.lake.bank_ne_m[i]>b.north_max_m + 1.0)
	var ns = View._coordinates(b.north_min_m,b.north_max_m,View.GRID_STEP_M)
	var es = View._coordinates(b.east_min_m,b.east_max_m,View.GRID_STEP_M)
	var cfg = FileAccess.open("user://grid.in", FileAccess.WRITE)
	for key in ["center_north_m","center_east_m","half_straight_m","radius_m","lane_width_m","shoulder_m","pad_height_m","bank_height_m","technical_width_m"]:
		cfg.store_double(track[key])
	for key in ["north_min_m","north_max_m","east_m","width_m"]:
		cfg.store_double(track.access[key])
	var features = track.ramps + track.rollers
	cfg.store_32(features.size())
	for r in features:
		for key in ["north_m","east_m","height_m","approach_m","deck_m","descent_m","width_m"]:
			cfg.store_double(r[key])
	for a in [course.surface_rects,ns,es]:
		cfg.store_32(a.size())
		cfg.store_buffer(PackedFloat64Array(a).to_byte_array())
	for key in ["worn_grass","dirt"]:
		var col = Palette.col(key)
		for x in [col.r,col.g,col.b]: cfg.store_float(x)
	cfg.close()
	print("TRACK ",f.field.id," shape ",ns.size(),"x",es.size()," lake ",lake.enabled," bounds ",b," wet ",course.wet_bounds)
	var counted_mesh = View._dirt_mesh(track,counted,View.GRID_STEP_M,"drive")
	var stock = counted_mesh.surface_get_arrays(0)
	print("TRACK calls ",calls," vertices ",stock[0].size()," triangles ",stock[Mesh.ARRAY_INDEX].size()/3," bytes ",40*stock[0].size()+4*stock[Mesh.ARRAY_INDEX].size()," retained ",View._surface_cache.has("drive"))
	const CACHE = "user://track.res"
	assert(ResourceSaver.save(counted_mesh,CACHE)==OK)
	assert(not View._surface_cache.has("drive"))
	print("TRACK uncompressed resource bytes ",FileAccess.open(CACHE,FileAccess.READ).get_length())
	var controls = [[],[],[]]
	for i in 3:
		for k in [[0,1,2],[2,0,1],[1,2,0]][i]:
			var start = Time.get_ticks_usec()
			var candidate = ResourceLoader.load(CACHE,"ArrayMesh",ResourceLoader.CACHE_MODE_IGNORE) if k==2 else View._dirt_mesh_for_key(track,road,View.GRID_STEP_M,"drive" if k else "")
			controls[k].append((Time.get_ticks_usec()-start)*0.001)
			assert(var_to_bytes(stock)==var_to_bytes(candidate.surface_get_arrays(0)))
	print("TRACK ms stock/keyed/cooked ",controls)
	var raw = FileAccess.open("user://grid.ref",FileAccess.WRITE)
	for i in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_INDEX]:
		raw.store_32(stock[i].size())
		raw.store_buffer(stock[i].to_byte_array())
	raw.close()
	print("TRACK ok")
	quit()
```

#### Trial `grid.cpp`

```cpp
#include "airfield_geometry.hpp"
#include <algorithm>
#include <cassert>
#include <chrono>
#include <cstdio>
#include <fstream>
#include <vector>
using namespace openrc::airfield_geometry;
using Clock = std::chrono::steady_clock;
using V3 = std::array<float,3>;
using V4 = std::array<float,4>;
template<class T> T read(std::istream& s) {
    T a; s.read((char*)&a,sizeof(T)); assert(s); return a;
}
template<class T> auto load(std::istream& s) {
    auto n=read<uint32_t>(s); assert(n<2000000);
    std::vector<T> v(n); s.read((char*)v.data(),sizeof(T)*n); assert(s); return v;
}
template<class T> void save(std::ostream& s,const std::vector<T>& v) {
    uint32_t n=v.size(); s.write((char*)&n,4); s.write((char*)v.data(),sizeof(T)*n); assert(s);
}
struct Mesh {
    std::vector<V3> p,n;
    std::vector<V4> col;
    std::vector<int> ix;
};
// Scope is the supplied stock course, for which the lake bank is entirely outside.
Mesh batch(const Track &t,const std::vector<double> &rects,const std::vector<double>& ns,
           const std::vector<double>& es,V3 grass,V3 dirt) {
    int w=int(es.size()),h=int(ns.size());
    std::vector<int> map(w*h,-1);
    Mesh m;
    m.p.reserve(w*h); m.n.reserve(w*h); m.col.reserve(w*h); m.ix.reserve(w*h*6);
    for(int i=0;i<h;i++) for(int j=0;j<w;j++) {
        double n=ns[i],e=es[j];
        if(n<t.center_north-t.radius-t.lane_width*0.5-t.shoulder && std::abs(e-t.access_east)>t.access_width*0.5+t.shoulder) continue;
        auto o=sample_track(t,n,e);
        double c=o.coverage;
        if(c<=.0001) continue;
        auto a=sample_terrain(n,e,rects.data(),rects.size(),std::sin,std::cos);
        double dn=a[1]+o.dn,de=a[2]+o.de,mag=std::sqrt(dn*dn+de*de+1);
        V3 normal{float(-de/mag),float(1/mag),float(dn/mag)};
        float len=std::sqrt(normal[0]*normal[0]+normal[1]*normal[1]+normal[2]*normal[2]);
        for(auto &x:normal) x/=len;
        float tcol=float(c*c*(3-2*c));
        V4 col{0,0,0,float(1-c)};
        for(int k=0;k<3;k++) col[k]=grass[k]+(dirt[k]-grass[k])*tcol;
        map[i*w+j]=int(m.p.size());
        m.p.push_back(V3{float(e),float(a[0]+o.height+.002),float(-n)});
        m.n.push_back(normal); m.col.push_back(col);
    }
    for(int i=0;i<h-1;i++) for(int j=0;j<w-1;j++) {
        int k=i*w+j,a=map[k],b=map[k+1],c=map[k+w],d=map[k+w+1];
        if(std::min({a,b,c,d})>=0) m.ix.insert(m.ix.end(),{a,c,b,b,c,d});
    }
    return m;
}
int main(int argc,char** argv) {
    assert(argc==3); std::ifstream s(argv[1],std::ios::binary);
    Track t; t.present=true;
    for(auto p:{&t.center_north,&t.center_east,&t.length,&t.radius,&t.lane_width,&t.shoulder,&t.pad_height,&t.bank_height,&t.technical_width,&t.access_north_min,&t.access_north_max,&t.access_east,&t.access_width}) *p=read<double>(s);
    t.feature_count=read<uint32_t>(s); assert(t.feature_count<=t.features.size());
    for(size_t i=0;i<t.feature_count;i++) {
        auto &f=t.features[i];
        for(auto p:{&f.north,&f.east,&f.height,&f.approach,&f.deck,&f.descent,&f.width}) *p=read<double>(s);
    }
    auto rects=load<double>(s),ns=load<double>(s),es=load<double>(s);
    assert(valid_surface_table(rects.data(),rects.size())&&ns.size()<1000&&es.size()<1000);
    auto grass=read<V3>(s),dirt=read<V3>(s);
    auto ref=batch(t,rects,ns,es,grass,dirt);
    std::vector<double> ms;
    for(int i=0;i<21;i++) {
        auto start=Clock::now();
        auto m=batch(t,rects,ns,es,grass,dirt);
        ms.push_back(std::chrono::duration<double,std::milli>(Clock::now()-start).count());
        assert(m.p==ref.p&&m.n==ref.n&&m.col==ref.col&&m.ix==ref.ix);
    }
    std::sort(ms.begin(),ms.end());
    std::printf("GRID C++ median %.4f ms (%.4f..%.4f)\n",ms[10],ms.front(),ms.back());
    std::ofstream out(argv[2],std::ios::binary);
    save(out,ref.p); save(out,ref.n); save(out,ref.col); save(out,ref.ix);
}
```

#### Trial `verify.gd`

```gdscript
extends SceneTree
func _initialize():
	var f = FileAccess.open("user://grid.out",FileAccess.READ)
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = f.get_buffer(12*f.get_32()).to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = f.get_buffer(12*f.get_32()).to_vector3_array()
	a[Mesh.ARRAY_COLOR] = f.get_buffer(16*f.get_32()).to_color_array()
	a[Mesh.ARRAY_INDEX] = f.get_buffer(4*f.get_32()).to_int32_array()
	var times = []
	var mesh
	for i in 22:
		var start = Time.get_ticks_usec()
		var m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		if i>0: times.append((Time.get_ticks_usec()-start)*0.001)
		mesh=m
	times.sort()
	print("GRID Godot mesh median ms ",times[10])
	var output = mesh.surface_get_arrays(0)
	var r = FileAccess.open("user://grid.ref", FileAccess.READ)
	for i in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_INDEX]:
		assert(r.get_32()==output[i].size())
		var got = output[i].to_byte_array()
		var expected = r.get_buffer(got.size())
		var diff = 0
		if got!=expected:
			for j in got.size():
				if got[j]!=expected[j]: diff+=1
		print("GRID lane ",i," byte differences ",diff)
		assert(diff==0)
	print("GRID parity ok")
	quit()
```

</details>

<details>
<summary>Shadow policy, lights and shared attitude math</summary>

#### Trial `blimp_shadow.gd`

```gdscript
extends SceneTree

const Flight = preload("res://vehicles/airship/airship_scene.gd")
const Settings = preload("res://render/shadow_settings.gd")
const Cue = preload("res://render/vehicle_shadow_cue.gd")
const Proj = preload("res://render/projected_shadow.gd")
const Shadow = preload("res://render/shadow.gd")
var gated = GDScript.new()
var passed := 0

func _initialize():
	run.call_deferred()

func stats(samples):
	samples.sort()
	return [samples.front(),(samples[3]+samples[4])/2.0,samples.back()]

func select(cue):
	Settings.apply({"shadow_technique":"projected","shadow_aircraft_cue":cue})

func study(scene):
	var v = scene.visual
	var times = [[],[]]
	var repeat = [[],[]]
	var cue = scene.get_node("VehicleShadowCue")
	var start := Time.get_ticks_usec()
	cue._process(0)
	var first := Time.get_ticks_usec()-start
	var meta = cue.carrier.get_meta("projected_shadow_geometry")
	assert(not cue.carrier.visible and meta.triangles==0 and meta.pending_triangles>0)
	print(scene.skin_id, " first off us ", first, " pending ",meta.pending_triangles)
	for round_i in 8:
		for j in 2:
			var group = j ^ (round_i%2)
			var host = Node3D.new()
			root.add_child(host)
			var trial = (Cue if group==0 else gated).attach(host,v.root,{})
			var t := Time.get_ticks_usec()
			trial._process(0)
			times[group].append(Time.get_ticks_usec()-t)
			assert(not trial.carrier.visible)
			assert(trial.carrier.has_meta("projected_shadow_geometry")== (group==0))
			t = Time.get_ticks_usec()
			for i in 500:
				trial._process(0)
			repeat[group].append((Time.get_ticks_usec()-t)/500.0)
			host.free()
	print("warm off bind us ",stats(times[0])," gated ",stats(times[1])," held us ",stats(repeat[0])," gated ",stats(repeat[1]))
	var alt = gated.attach(scene,v.root,scene._lighting,scene._ground_height_render)
	alt._process(0)
	v.root.hide()
	select("vertical")
	alt._process(0)
	assert(not alt.carrier.has_meta("projected_shadow_geometry"))
	v.root.show()
	cue._process(0)
	alt._process(0)
	var p = cue.carrier.get_node("ProjectedShadow")
	var other = alt.carrier.get_node("ProjectedShadow")
	print("first vertical frame width delta m ",absf(p._last_signature[2].size.x-other._last_signature[2].size.x))
	assert(p._drawn_parts==other._drawn_parts and absf(p._last_signature[2].size.x-other._last_signature[2].size.x)<0.0002)
	assert(other.receiver.visible and p.receiver.visible and other.triangle_count==meta.pending_triangles)
	var c = scene.session.continuous_snapshot()
	var s = scene.session.state_snapshot()
	var old = []
	var count := 0
	var parts = []
	for entry in Proj.mesh_entries(v.root):
		if str(entry.instance.name).begins_with("rotor_"):
			old.append(entry)
			count += Proj.casting_faces(entry.instance).size()/3
			parts.append(str(entry.part.name) if entry.part else "static")
	assert(old.size()==4)
	var redraw = p.redraw_count
	var pivots := []
	for key in v.ROTOR_KEYS:
		pivots.append(v._bindings[key].node)
	var tracked = Cue.attach(scene,v.root,scene._lighting,scene._ground_height_render,pivots)
	tracked._process(0)
	var live = tracked.carrier.get_node("ProjectedShadow")
	var before = live.redraw_count
	print("parts before/after ",p._parts.size(),"/",live._parts.size())
	assert(live._parts.size()==p._parts.size()+4 and live.triangle_count==p.triangle_count)
	for i in 4:
		c[i] = 0.125
	v.pose(s,c,1.0/60.0)
	cue._process(0)
	alt._process(0)
	assert(p._drawn_parts==other._drawn_parts and absf(p._last_signature[2].size.x-other._last_signature[2].size.x)<0.0002)
	tracked._process(0)
	assert(live.redraw_count==before+1 and p.redraw_count==redraw)
	for i in 11:
		v.pose(s,c,1.0/60.0)
		cue._process(0)
		tracked._process(0)
	print("redraws per 12 stock ",p.redraw_count-redraw," tracked ",live.redraw_count-before)
	v.pose(s,c,1.0/60.0)
	tracked.free()
	var worst := 0.0
	for e in old:
		var now = Shadow._relative(v.root,e.instance)
		var cur: PackedVector3Array = now * Proj.casting_faces(e.instance)
		var prev: PackedVector3Array = e.to_model * Proj.casting_faces(e.instance)
		var moved := 0.0
		for i in cur.size():
			var d: Vector3 = v.root.basis*(cur[i]-prev[i])
			moved = maxf(moved,Vector2(d.x,d.z).length())
		assert(moved>0.01)
		worst = maxf(worst,moved)
	print("rotor triangles ",count, " parts ",parts, " shift m ",worst, " redraws ",p.redraw_count-redraw, " tolerance ", p.reuse_tolerance(p._frame_blur,p._last_signature[2].size.x))
	c[4] += 0.5
	v.pose(s,c,0)
	cue._process(0)
	alt._process(0)
	print("hinge redraws ",p.redraw_count-redraw)
	assert(p.redraw_count>redraw and p._drawn_parts==other._drawn_parts and p._last_signature==other._last_signature)
	select("off")
	alt._process(0)
	assert(not alt.carrier.visible and not other.receiver.visible)
	alt.free()
	v.pose(s,scene.session.continuous_snapshot(),0)
	passed += 1

func run():
	var src = FileAccess.get_file_as_string("res://render/vehicle_shadow_cue.gd")
	var test := "var drawn := active()"
	assert(src.count(test)==1)
	gated.source_code=src.replace(test,test+' and ShadowSettings.aircraft_cue() != "off"')
	assert(gated.reload()==OK)
	select("off")
	var scene = Flight.new()
	scene.enable_audio = false
	scene.enable_world = false
	root.add_child(scene)
	assert(scene.startup_error.is_empty())
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	for id in scene.Catalog.SKIN_IDS:
		select("off")
		if id!=scene.skin_id:
			scene._swap_skin(id)
		assert(id == scene.skin_id)
		study(scene)
	scene.free()
	await process_frame
	assert(passed == 4)
	print("BLIMP SHADOW OK")
	quit()
```

#### Trial `blimp_lamps.gd`

```gdscript
extends SceneTree
const Flight = preload("res://vehicles/airship/airship_scene.gd")
const Lighting = preload("res://render/lighting/lighting_profile.gd")
const M = preload("res://physics/math3d.gd")
const Settings = preload("res://render/shadow_settings.gd")

func _initialize():
	run.call_deferred()

func run():
	var scene = Flight.new()
	scene.enable_audio = false
	scene.enable_world = false
	root.add_child(scene)
	assert(scene.startup_error.is_empty())
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	var prof = Lighting.preset("classic_rc")
	prof.selection = "custom"
	for z in prof.zones:
		z.reactive = {"source":"airspeed","gain":1.0}
	assert(Lighting.validate(prof).ok)
	var rig_result = scene.visual.configure_lighting(prof,{mode="all"})
	assert(rig_result.ok)
	var rig = scene.visual._light_rig
	for wind in [0,1,2]:
		for start in [0,1]:
			scene._option_selected("wind",wind)
			scene._option_selected("start",start)
			assert(scene.visual.set_light_mode("all"))
			var s = scene.session.state_snapshot()
			scene._update_lights(s,0)
			var report = scene.session.telemetry()
			var forwarded = rig._last_telemetry
			var before := {}
			for b in rig._materials:
				if b.kind=="steady" and b.node.is_visible_in_tree():
					before[b.zone_id] = b.material.get_shader_parameter("effect_gain")
			var wind_b = M.q_rotate(M.q_conj(s.slice(6,10)),report.wind_ned)
			var v = s.slice(3,6)
			for i in 3:
				v[i] -= wind_b[i]
			var corrected = forwarded.duplicate()
			corrected.airspeed = M.norm(v)
			assert(corrected.airspeed==report.air_speed_mps)
			rig.advance(scene.session.sim.time(),corrected)
			var changed := 0
			for b in rig._materials:
				if b.kind=="steady" and b.node.is_visible_in_tree():
					var gain = b.material.get_shader_parameter("effect_gain")
					assert(is_equal_approx(gain,1.0 + corrected.airspeed/40.0))
					if gain!=before[b.zone_id]:
						changed+=1
			print("wind ",wind," start ",start," sent ",forwarded.airspeed," relative ",corrected.airspeed," nav ",before.nav_left," changed ",changed,"/",before.size())
			scene.visual.set_light_mode("off")
			scene._update_lights(s,0)
			for b in rig._materials:
				if b.kind=="steady":
					assert(not b.node.is_visible_in_tree())
	scene.free()
	await process_frame
	print("BLIMP LAMPS OK")
	quit()
```

#### Trial `blimp_frames.gd`

```gdscript
extends SceneTree

const Frames = preload("res://render/frames.gd")
const Math = preload("res://physics/math3d.gd")
const Model = preload("res://vehicles/airship/airship_visual.gd")
var cases := []
var trial = GDScript.new()
var sink := Basis()

func _initialize():
	run.call_deferred()

func lanes(b:Basis):
	return PackedVector3Array([b.x,b.y,b.z]).to_byte_array()

func run():
	var folder := OS.get_cmdline_user_args()
	var output: FileAccess
	if folder.size():
		output = FileAccess.open(folder[0].path_join("orientations.bin"), FileAccess.WRITE)
	var code = FileAccess.get_file_as_string("res://render/frames.gd")
	var before := code.find("static func _ned_matrix_to_basis")
	var after := code.find("## Physics positions",before)
	assert(before>0 and after>before)
	trial.source_code = code.left(before)+"""static func _ned_matrix_to_basis(r: Array) -> Basis:
	return Basis(
		Vector3(r[1][1]+0.0,0.0-r[2][1],0.0-r[0][1]),
		Vector3(0.0-r[1][2],r[2][2]+0.0,r[0][2]+0.0),
		Vector3(0.0-r[1][0],r[2][0]+0.0,r[0][0]+0.0))

"""+code.substr(after)
	assert(trial.reload()==OK)
	var rng = RandomNumberGenerator.new()
	rng.seed = 70539
	for i in 4:
		var q = PackedFloat64Array([0.0,0.0,0.0,0.0])
		q[i] = 1.0
		cases.append(q)
	for i in 4092:
		var angles := [rng.randf_range(-PI,PI), rng.randf_range(-PI/2,PI/2),rng.randf_range(-PI,PI)]
		assert(lanes(Frames.attitude_to_render.callv(angles))==lanes(trial.attitude_to_render.callv(angles)))
		cases.append(Math.q_from_euler(angles[0],angles[1],angles[2]))
	for q in cases:
		var raw = lanes(Frames.quat_to_render(q))
		assert(raw==lanes(trial.quat_to_render(q)))
		if output:
			output.store_buffer(q.to_byte_array())
			output.store_buffer(raw)
	if output:
		output.close()
	var times = [[],[]]
	for k in 12:
		for j in 2:
			var idx = j^(k%2)
			var f = Frames if idx==0 else trial
			var t := Time.get_ticks_usec()
			for q in cases:
				sink=f.quat_to_render(q)
			times[idx].append(float(Time.get_ticks_usec()-t)/cases.size())
	for arr in times:
		arr.sort()
		print("conversion us min middle max ", [arr.front(),(arr[5]+arr[6])*0.5,arr.back()])
	assert(compare_pose()==true)
	print("FRAMES OK ",cases.size())
	quit()

func compare_pose() -> bool:
	var source := FileAccess.get_file_as_string("res://vehicles/airship/airship_visual.gd")
	var observer = GDScript.new()
	observer.source_code=source.replace('const Frames := preload("res://render/frames.gd")','var Frames: Script')
	assert(observer.reload()==OK)
	var fast = observer.new()
	fast.Frames=trial
	var stock = Model.new()
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/airships/rc-blimp-5m.json"))
	for view in [stock,fast]:
		assert(view.build(data.presentation,"tiburon-blanco"))
		root.add_child(view.root)
	var s = PackedFloat64Array([0,0,-6,0,0,0,1,0,0,0,0,0,0])
	var c = PackedFloat64Array([0,0,0,0,0,0,0,0,0,0,1])
	for moving in [false,true]:
		var elapsed = [[],[]]
		for k in 10:
			for j in 2:
				var group = j^(k%2)
				var view = stock if group==0 else fast
				var start := Time.get_ticks_usec()
				for i in 512:
					if moving:
						for lane in 4:
							s[6+lane]=cases[i][lane]
						c[0]=0.6
						c[3]=-0.26
						c[7]=i*0.0005
					view.pose(s,c,1.0/60.0 if moving else 0.0)
				elapsed[group].append(float(Time.get_ticks_usec()-start)/512)
			assert(stock.root.transform==fast.root.transform)
			for name in stock._bindings:
				assert(stock._bindings[name].node.transform == fast._bindings[name].node.transform)
			for i in 4:
				assert(stock._discs[i].material_override.albedo_color==fast._discs[i].material_override.albedo_color)
		for arr in elapsed:
			arr.sort()
		print("pose moving ", moving, " median us ",(elapsed[0][4]+elapsed[0][5])*0.5," trial ",(elapsed[1][4]+elapsed[1][5])*0.5)
	for n in [0.0,0.25,-0.25,0.251,-0.251]:
		var transparent := 0
		var triangles := 0
		for i in 4:
			c[i] = n
		stock.pose(s,c,1.0/60.0)
		for d in stock._discs:
			assert(d.is_visible_in_tree())
			triangles+=d.mesh.get_faces().size()/3
			if d.material_override.albedo_color.a==0.0:
				transparent+=1
		print("n ",n," zero alpha ",transparent, " triangles ",triangles)
	stock.root.free()
	fast.root.free()
	return true
```

#### Trial `blimp_frames.cpp`

```cpp
// Standalone C++17. The input is little-endian doubles and float32 columns.
#include <algorithm>
#include <array>
#include <chrono>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <vector>
using Q = std::array<double,4>;
using B = std::array<float,9>;
static B direct(const Q& q) {
    double w=q[0],x=q[1],y=q[2],z=q[3];
    return B{float(1-2*(x*x+z*z)+0.),float(0.-2*(y*z+w*x)),float(0.-2*(x*y-w*z)),
             float(0.-2*(y*z-w*x)),float(1-2*(x*x+y*y)+0.),float(2*(x*z+w*y)+0.),
             float(0.-2*(x*y+w*z)),float(2*(x*z-w*y)+0.),float(1-2*(y*y+z*z)+0.)};
}
int main(int argc,char** argv) {
    std::uint16_t endian=1;
    if(argc!=2 || !*reinterpret_cast<unsigned char*>(&endian) || sizeof(Q)!=32 || sizeof(B)!=36) return 2;
    std::ifstream input(argv[1],std::ios::binary);
    std::vector<Q> q(4096);
    std::vector<B> b(q.size());
    for(size_t k=0;k<q.size();++k) {
        B expected{};
        input.read(reinterpret_cast<char*>(&q[k]),32);
        input.read(reinterpret_cast<char*>(&expected),36);
        auto actual=direct(q[k]);
        if(!input || std::memcmp(expected.data(),actual.data(),36)) return 3;
    }
    if(input.peek()!=EOF) return 4;
    std::vector<double> times;
    volatile float sink=0;
    for(int t=0;t<101;++t) {
        auto start=std::chrono::steady_clock::now();
        std::transform(q.begin(),q.end(),b.begin(),direct);
        auto end=std::chrono::steady_clock::now();
        times.push_back(std::chrono::duration<double,std::nano>(end-start).count()/b.size());
        for(auto& basis:b) for(float x:basis) sink+=x;
    }
    std::sort(times.begin(),times.end());
    std::cout<<"bit matches "<<b.size()*9<<" native ns per orientation "<<times[50]<<" sink "<<sink<<"\n";
}
```

</details>

<details>
<summary>Gear, hook and Lumber suspension</summary>

#### Trial `fleet.gd`

```gdscript
extends SceneTree
const B = preload("res://render/airplane.gd")
const S = preload("res://sim/flight_session.gd")
const C = preload("res://app_state/aircraft_catalog.gd")
const F = preload("res://data/field_loader.gd")
const G = preload("res://render/ground_gear.gd")
const M = preload("res://aircraft/timber_visual_motion.gd")
const R = preload("res://render/frames.gd")
const RB = preload("res://physics/rigid_body.gd")

func _initialize():
	call_deferred("run")

func setup(id):
	var s = S.new()
	s.input_enabled = false
	s.setup(str(C.entry(id).data))
	root.add_child(s)
	assert(s.set_field(F.load_from().field))
	s.start_choice = S.START_RUNWAY
	s.reset()
	var plane = B.build(id)
	root.add_child(plane.root)
	B.prepare_flight_view(plane)
	var d = B.datum(id)
	var cg = R.cg_in_model_frame(s.aircraft.model.cg_le,d.x,d.y)
	var gear = G.attach(plane,s)
	var motion = M.attach(plane,s)
	return [s,plane,gear,motion,cg]

func place(q,s,cg):
	q.root.transform = R.root_transform(R.quat_to_render(s.slice(RB.ATT,RB.ATT+4)),R.ned_to_render([s[0],s[1],s[2]]),cg)
	q.root.scale = Vector3.ONE

var calls := 0
var samples := 0
var session: Node
var positions := {}
var cache_key := []
var answer := 0.0
var memo := false

func height_at(x: float,z: float) -> float:
	calls += 1
	var point := Vector2(x,z)
	if memo and positions.has(point):
		return positions[point]
	samples += 1
	var y: float = session.render_terrain_sample(-z,x)[0]
	if memo:
		positions[point] = y
	return y

# Local cache restricted to this stock hook and a fixed, track-free field.
func hook(p,pose,q,fast):
	p.root.transform = pose
	memo = fast
	if fast:
		var k = [p.root.get_instance_id(),pose,q]
		if k == cache_key:
			return answer
		cache_key = k
		positions.clear()
		answer = B.ground_limited_fraction(p,"tailhook",q,height_at)
		return answer
	return B.ground_limited_fraction(p,"tailhook",q,height_at)

func stats(a):
	a.sort()
	return "n=%d p50=%.2f p95=%.2f" % [a.size(),a[a.size()/2],a[ceili(.95*a.size())-1]]

func hook_case(p,poses,label,q=1.0):
	var trial = [[],[]]
	var reference = []
	for t in poses:
		var value = hook(p,t,q,false)
		reference.append(value)
		assert(value == hook(p,t,q,true))
	for epoch in 6:
		for mode in [epoch%2,1-epoch%2]:
			calls = 0
			samples = 0
			cache_key.clear()
			for i in poses.size():
				var start = Time.get_ticks_usec()
				var k = hook(p,poses[i],q,mode==1)
				var elapsed = Time.get_ticks_usec()-start
				assert(k == reference[i])
				if epoch > 0: trial[mode].append(elapsed)
			if epoch == 5: print("hook ",label," fast=",mode," range=",reference.min(),"/",reference.max()," calls=",calls," samples=",samples," ",stats(trial[mode]))

func operate(s,yaw,throttle):
	var dt = s.sim.dt()
	for j in 2:
		var commands = s._inputs()
		commands[2] = yaw
		commands[3] = throttle
		s.sim.inputs = commands
		s._physics_process(dt)
		s.sim.step()
		assert(s.sim.fault_reason.is_empty() and s.crash.is_empty())

func run():
	for id in [B.CORSAIR_ID,B.AVANTI_ID,B.P51_ID,"guaro3d-twin-porter"]:
		var items = setup(id)
		var s = items[0]
		var p = items[1]
		var g = items[2]
		assert(s.start_error.is_empty() and abs(s.sim.dt()-1.0/240.0)<1e-10)
		var paths = []
		var role = "nose" if p.gear.has("nose") else "tail"
		print("testing ",id)
		for i in (120 if id == B.CORSAIR_ID else 24):
			operate(s,0.45,0.23)
			place(p,s.sim.state,items[4])
			g._process(1.0/120.0)
			paths.append(p.root.transform)
		var steer = p.gear.steering.rotation.y
		var live_yaw = s.sim.aux[s.AUX_SERVO+2]
		print("runway yaw=",live_yaw," steer_deg=",rad_to_deg(steer)," delta=",paths[0].origin.distance_to(paths.back().origin))
		if id == B.CORSAIR_ID:
			session = s
			assert(s._rc_track.is_empty())
			var stopped = []
			stopped.resize(paths.size())
			stopped.fill(paths.back())
			hook_case(p,stopped,"parked")
			hook_case(p,paths,"taxi")
		s.start_choice = S.START_AIRBORNE
		s.reset()
		assert(s.start_error.is_empty())
		place(p,s.sim.state,items[4])
		g._process(1.0/120.0)
		var retained = p.gear.steering.rotation.y
		var center = p.root.to_local(p.gear[role].global_position)
		p.gear.steering.rotation.y = 0
		print("reset extension=",s.gear_state().extension," new yaw=",s.sim.aux[s.AUX_SERVO+2]," steering_deg=",rad_to_deg(retained)," offset_mm=",center.distance_to(p.root.to_local(p.gear[role].global_position))*1000)
		if id == B.CORSAIR_ID:
			var air = []
			for t in paths:
				t.origin.y += 30.0
				air.append(t)
			hook_case(p,air,"air")
		if id == B.AVANTI_ID or id == B.CORSAIR_ID:
			batch(p.aircraft_id,s,p.root.transform)
		p.root.free()
		s.free()
	quit()

const GearLaw = preload("res://physics/retractable_gear.gd")

func accelerated():
	var code := FileAccess.get_file_as_string("res://render/ground_gear.gd")
	var start := code.find("Retraction.apply(rig, extension)")
	var stop := code.find("_rewritten_after_posing(rig, extension)",start)
	assert(start > 0 and stop > start)
	var modified := GDScript.new()
	modified.source_code = code.left(start) + "_baked_pose(rig, extension)" + code.substr(stop + "_rewritten_after_posing(rig, extension)".length()) + """
var _tracks := []
var _count := 0
var _slots := []
var prepare_us := 0
var generations := 0
func _baked_pose(rig: Dictionary, extension: float) -> void:
	if not is_same(rig,_applied_rig):
		var start := Time.get_ticks_usec()
		generations += 1
		var samples: Array = rig.data.retraction.samples
		_tracks.clear()
		_slots.clear()
		_count = samples.size()
		var touched: Array = _airplane.gear.values()
		touched.append_array(rig.compression.values())
		for n in samples[0].nodes:
			var pos := PackedVector3Array()
			var rot: Array[Quaternion] = []
			for sample in samples:
				var row: Dictionary = sample.nodes[n]
				pos.append(Retraction._v3(row.translation))
				rot.append(Retraction._rotation(row.rotation_wxyz))
			var slot := -1
			var target: Node3D = rig.nodes[n]
			if target in touched:
				slot = _slots.size()
				_slots.append([target, Vector3.ZERO, Quaternion.IDENTITY])
			_tracks.append([target,pos,rot,slot])
		_applied_rig = rig
		prepare_us = Time.get_ticks_usec()-start
	_applied_extension = extension
	if not is_finite(extension) or extension < 0.0 or extension > 1.0:
		_posed_rewritten = []
		return
	var at := extension * (_count-1)
	var i := mini(floori(at),_count-2)
	var t := at-i
	for track: Array in _tracks:
		var pos: PackedVector3Array = track[1]
		var rot: Array[Quaternion] = track[2]
		var node: Node3D = track[0]
		var p := pos[i].lerp(pos[i+1],t)
		var r := rot[i].slerp(rot[i+1],t).normalized()
		node.position = p
		node.quaternion = r
		if track[3] != -1:
			_slots[track[3]][1] = p
			_slots[track[3]][2] = r
	for role: String in rig.get("sampled_compression", {}):
		rig.rest[role] = rig.compression[role].transform
	_posed_rewritten = _slots
"""
	assert(modified.reload() == OK)
	return modified

func pose_values(p):
	var out = []
	var rig = p.gear_retraction
	for node in rig.nodes.values()+p.gear.values()+rig.compression.values():
		out.append(node.transform)
	return out+rig.rest.values()

func batch(id,s,placement):
	var p = B.build(id)
	root.add_child(p.root)
	p.root.transform = placement
	var g = G.attach(p,s)
	var copy = B.build(p.aircraft_id)
	root.add_child(copy.root)
	copy.root.transform = p.root.transform
	var fast = accelerated().attach(copy,s)
	var ext := 0.0
	var frames = []
	var model = s.aircraft.model.landing_gear
	for target in [1.0,0.0]:
		while ext != target:
			for j in 2:
				ext = GearLaw.advance(ext,target,s.sim.dt(),model)
			frames.append(ext)
	var held = []
	held.resize(240)
	held.fill(0.0)
	var k = s.gear_aux_index()
	var dt = 1./120
	for i in frames.size()+held.size():
		s.sim.aux[k] = frames[i] if i < frames.size() else 0.0
		for observer in [g,fast]:
			for key in observer._angles:
				observer._angles[key] = fmod(i*0.13,TAU)
			observer._process(dt)
		if pose_values(p) != pose_values(copy):
			for ix in pose_values(p).size():
				if pose_values(p)[ix] != pose_values(copy)[ix]:
					print("FAIL ",i, " at ", ix, " ", pose_values(p)[ix], " differs ", pose_values(copy)[ix])
			quit(1)
			return
	print("poses exact=",frames.size()+held.size()," prepare_us=",fast.prepare_us," tracks=",fast._tracks.size()," samples=",fast._count," restored=",fast._slots.size())
	copy.gear_retraction = copy.gear_retraction.duplicate()
	fast._process(dt)
	assert(fast.generations == 2 and pose_values(p) == pose_values(copy))
	for path in [frames,held]:
		var trial = [[],[]]
		for epoch in 5:
			for x in path:
				s.sim.aux[k] = x
				s.current_landing_gear()
				for mode in [epoch%2,1-epoch%2]:
					var obs = g if mode == 0 else fast
					var begin = Time.get_ticks_usec()
					obs._process(dt)
					if epoch>0: trial[mode].append(Time.get_ticks_usec()-begin)
		print("observed us path=",path.size()," stock ",stats(trial[0])," baked ",stats(trial[1]))
	copy.root.free()
	p.root.free()
```

#### Trial `lumber.gd`

```gdscript
extends SceneTree
const B = preload("res://render/airplane.gd")
const S = preload("res://sim/flight_session.gd")
const C = preload("res://app_state/aircraft_catalog.gd")
const F = preload("res://data/field_loader.gd")
const G = preload("res://render/ground_gear.gd")
const M = preload("res://aircraft/timber_visual_motion.gd")
const R = preload("res://render/frames.gd")
const RB = preload("res://physics/rigid_body.gd")

func _initialize():
	call_deferred("run")

func setup(id):
	var s = S.new()
	s.input_enabled = false
	s.setup(str(C.entry(id).data))
	root.add_child(s)
	assert(s.set_field(F.load_from().field))
	s.start_choice = S.START_RUNWAY
	s.reset()
	var plane = B.build(id)
	root.add_child(plane.root)
	B.prepare_flight_view(plane)
	var d = B.datum(id)
	var cg = R.cg_in_model_frame(s.aircraft.model.cg_le,d.x,d.y)
	var gear = G.attach(plane,s)
	var motion = M.attach(plane,s)
	return [s,plane,gear,motion,cg]

func place(q,s,cg):
	q.root.transform = R.root_transform(R.quat_to_render(s.slice(RB.ATT,RB.ATT+4)),R.ned_to_render([s[0],s[1],s[2]]),cg)
	q.root.scale = Vector3.ONE

func stats(a):
	a.sort()
	if a.is_empty(): return "none"
	return "n=%d p50=%d p95=%d" % [a.size(),a[a.size()/2],a[ceili(.95*a.size())-1]]

func run():
	var data = setup(B.TIMBER_ID)
	var s = data[0]
	var p = data[1]
	var g = data[2]
	var m = data[3]
	var cg = data[4]
	var verts = []
	for surface in m._cable_surfaces: verts.append(surface.vertices.size())
	for spring in m._spring_followers:
		for surface in spring.surfaces: verts.append(surface.vertices.size())
	print("surfaces ",verts)
	var triggered = []
	var steady = []
	var stream = []
	var dt = s.sim.dt()
	var launch = s.sim.state[2]
	var endpoint = 0
	s.input_enabled = true
	s.read_raw = func() -> Dictionary:
		var state = s.sim.state
		var v = sqrt(state[3]**2 + state[4]**2 + state[5]**2)
		return {roll = 0.0, pitch = 0.12 if v >= 8 else 0.0, yaw = 0.0, throttle = 1.0}
	for i in 720:
		for j in 2:
			s._physics_process(dt)
			s.sim.step()
			s._physics_process(dt)
			if not s.sim.fault_reason.is_empty() or not s.crash.is_empty():
				print("flight terminated ",i)
				quit(1)
				return
		# Present accepted endpoints deterministically without changing physics or pausing dust.
		var previous = s.sim.previous
		s.sim.previous = s.sim.state.duplicate()
		place(p,s.sim.interpolated(1.0),cg)
		g._process(2*dt)
		var before = m._last_cable_angles
		var started = Time.get_ticks_usec()
		m._process(2*dt)
		var t = Time.get_ticks_usec()-started
		s.sim.previous = previous
		var changed = before != m._last_cable_angles
		stream.append([p.root.transform,m._last_cable_angles])
		if changed: triggered.append(t)
		else: steady.append(t)
		if launch - s.sim.state[2] > .10:
			endpoint = i+1
			break
	print("takeoff frames ",endpoint," moved ",stats(triggered)," steady ",stats(steady))
	print("final height gain ",launch-s.sim.state[2]," initial ",stream[0][1]," final ",stream.back()[1])
	var alone = [[],[]]
	for trial in 6:
		m._on_session_resetting()
		for f in stream:
			p.root.transform = f[0]
			var old = m._last_cable_angles
			var start = Time.get_ticks_usec()
			m._update_cable_followers(f[1],p.root)
			var elapsed = Time.get_ticks_usec()-start
			if trial > 0: alone[int(old != m._last_cable_angles)].append(elapsed)
	print("kernel unchanged ",stats(alone[0])," changed ",stats(alone[1]))
	if OS.get_cmdline_user_args().size(): export_moves(m,p,stream,OS.get_cmdline_user_args()[0])
	p.root.free()
	s.free()
	quit()

# Optional path after -- receives little-endian float32 buffers for the native replay.
func export_moves(m,p,stream,path):
	var file = FileAccess.open(path,FileAccess.WRITE)
	assert(file != null)
	var entries = m._cable_surfaces.duplicate()
	var meshes = [m._cable_runtime_mesh]
	for spring in m._spring_followers:
		entries.append_array(spring.surfaces)
		meshes.append(spring.mesh)
	assert(entries.size()==3)
	var total = 0
	for entry in entries: total += entry.vertices.size()
	file.store_32(total)
	for i in entries.size():
		var entry = entries[i]
		for j in entry.vertices.size():
			var pos = entry.vertices[j]
			for x in [pos.x,pos.y,pos.z]: file.store_float(x)
			var w = entry.weights[j]
			file.store_float(w.y if i == 0 else w)
			file.store_32(int(w.x) if i == 0 else i+1)
	m._on_session_resetting()
	var count = 0
	for frame in stream:
		p.root.transform = frame[0]
		var old = m._last_cable_angles
		m._update_cable_followers(frame[1],p.root)
		if old == m._last_cable_angles: continue
		var deltas = []
		for link in m._cable_links:
			for leg in m._legs:
				if leg.role != link.role: continue
				var rotated = leg.pivot_root+Basis(leg.axis_root,frame[1][leg.role])*(link.anchor_root-leg.pivot_root)
				deltas.append(rotated-link.anchor_root)
		var local = []
		for d in deltas:
			local.append(m._cables.global_basis.inverse()*p.root.global_basis*d)
		for spring in m._spring_followers:
			local.append(spring.node.global_basis.inverse()*p.root.global_basis*deltas[spring.link_index])
		file.store_buffer(PackedVector3Array(local).to_byte_array())
		for mesh in meshes:
			var positions = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			file.store_buffer(positions.to_byte_array())
		count += 1
	print("native export frames ",count)
	file.close()
```

#### Trial `springs.cpp`

```cpp
// C++17. Input from lumber.gd, little-endian IEEE single precision.
#include <algorithm>
#include <array>
#include <cassert>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <vector>
using Vec = std::array<float,3>;
using Anchors = std::array<Vec,4>;
struct Vertex { Vec rest; float weight; std::uint32_t index; };
static_assert(sizeof(Vertex)==20 && sizeof(Vec)==12);

void deform(const std::vector<Vertex>& vertices,const Anchors& shift,std::vector<Vec>& output) {
    for (size_t i=0;i<vertices.size();++i) {
        const auto& v=vertices[i];
        const auto& d=shift[v.index];
        for (int k=0;k<3;++k) output[i][k]=v.rest[k]+v.weight*d[k];
    }
}
int main(int argc,char** argv) {
    if(argc!=2) return 1;
    std::ifstream in(argv[1],std::ios::binary);
    uint32_t n=0;
    in.read(reinterpret_cast<char*>(&n),sizeof(n));
    if(!in || n!=1744) return 2;
    std::vector<Vertex> records(n);
    in.read(reinterpret_cast<char*>(records.data()),n*sizeof(Vertex));
    for(const auto& v:records) if(v.index>=4) return 3;
    std::vector<Anchors> angles;
    std::vector<Vec> expected(n),out(n);
    size_t mismatch=0;
    float worst=0;
    while(in.peek()!=EOF) {
        Anchors d;
        in.read(reinterpret_cast<char*>(&d),sizeof(d));
        in.read(reinterpret_cast<char*>(expected.data()),n*sizeof(Vec));
        if(!in) return 4;
        deform(records,d,out);
        angles.push_back(d);
        for (size_t i=0;i<n;++i) {
            mismatch+=bool(std::memcmp(&expected[i],&out[i],sizeof(Vec)));
            for (int k=0;k<3;k++) worst=std::max(worst,std::abs(out[i][k]-expected[i][k]));
        }
    }
    if(angles.empty()) return 5;
    using Clock=std::chrono::steady_clock;
    volatile float witness=0;
    std::vector<double> us;
    for(size_t j=0;j<301;++j) {
        auto t=Clock::now();
        for(auto& d:angles){
            deform(records,d,out);
            witness+=out[(j*23)%n][1];
        }
        if(j) us.push_back(std::chrono::duration<double,std::micro>(Clock::now()-t).count()/angles.size());
    }
    std::sort(us.begin(),us.end());
    std::printf("poses %zu vertices %zu mismatches %zu max_abs %.9g median_us %.3f p95_us %.3f witness %.5g\n",
                angles.size(),angles.size()*n,mismatch,worst,us[150],us[284],witness);
    return mismatch!=0;
}
```

</details>

<details>
<summary>Companion lifecycle, geometry and linkage math</summary>

#### Trial `convoy.gd`

```gdscript
extends SceneTree
const Flight = preload("res://main.tscn")
const Builder = preload("res://render/airplane.gd")
const Surfaces = preload("res://physics/control_surfaces.gd")
const K = preload("res://aircraft/ugly_stik_controls.gd")
const DT = 1.0/60
func _initialize():
	run.call_deferred()

func run():
	var f = Flight.instantiate()
	f.aircraft_id = "jensen-das-ugly-stik-60"
	f.interactive_start = true
	f.user_args = PackedStringArray(["--start=airborne","--soundscape=off","--accident-report=off"])
	f.companion_config.merge({"enabled":true,"seed":101,"count":3,"show_labels":true},true)
	root.add_child(f)
	var m = f.companions
	print("START ",f.startup_error)
	if m == null or m.agents.size() != 3:
		quit(1)
		return
	var p = f.session
	p.input_enabled = false
	p.sim.set_paused(false)
	print("FLEET ",m.agents.size()," ",m.agents[0].view.controls.mechanisms.keys()," ",p.holds)
	var first = m.agents[0]
	geometry(m.agents)
	var out = FileAccess.open(OS.get_cmdline_user_args()[0].path_join("servo.bin"),FileAccess.WRITE)
	var saved = {}
	var repeats = 0
	var kept = 0
	var poses = []
	for i in 120:
		var previous = []
		for a in m.agents:
			for mech in a.view.controls.mechanisms.values():
				previous.append(mech.last_servo_angle)
		for j in 4:
			p.sim.step()
		m._process(DT)
		var j = 0
		for a in m.agents:
			assert(a.session.sim.tick == 4*(i+1) and a.failure.is_empty())
			var pose = key(a)
			if saved.get(a) == pose:
				repeats += 1
			saved[a] = pose
			var c = a.view.controls
			assert(c.failures.is_empty())
			for t in c.mechanisms.values():
				var target = K._point_in_root(c.root,t.hinge,t.horn_local)
				var length
				if t.kind == "direct":
					length = t.rods[0].target_length_m
				else:
					length = t.cable_total_m - target.distance_to(t.cables[0].tube_point)
					target = t.cables[1].tube_point
				var args = [t.servo_pivot,t.servo_radius_m,target,length,t.plane_u,t.plane_v,t.plane_normal,previous[j]]
				var v = solve(args)
				if v.angle == previous[j]:
					kept += 1
				j += 1
				assert(v.ok and v.angle == t.last_servo_angle and v.point == t.endpoints_root.servo)
				poses.append(args)
				write(out,args,v)
	print("MOVING unchanged agent poses=",repeats,"/360 same servo angle=",kept,"/1800")
	var edge = [Vector3.ZERO,1.0,Vector3.RIGHT,1.0,Vector3.RIGHT,Vector3.UP,Vector3.BACK,0.0]
	for pt in [Vector3.ZERO,Vector3(3,0,0), Vector3(2,0,0),Vector3(0,0,2), Vector3(-1,0.03,0)]:
		for prev in [-3.14,3.14]:
			edge[2] = pt
			edge[7] = prev
			write(out,edge,solve(edge))
	out.close()
	var samples = []
	var sink = 0.0
	for run_id in 13:
		var stamp = Time.get_ticks_usec()
		for args in poses:
			sink += solve(args).angle
		samples.append(Time.get_ticks_usec()-stamp)
	samples.sort()
	print("SCRIPT usec/15 solves ", samples[6]/120.0," sum=",sink)
	p.hold("menu")
	var other = preload("res://ai/companions/manager.gd").new()
	other._player = p
	var trial = GDScript.new()
	var source = FileAccess.get_file_as_string("res://ai/companions/agent.gd")
	var needle = "\tBuilder.apply_controls(view, ControlSurfaces.hinge_rotations_from_surfaces(session.surface_angles_deg()), float(session.commands.throttle))"
	assert(source.count(needle)==1)
	trial.source_code = source.replace("var view:", "var held_key := []\nvar view:").replace(needle,"""
	var deflections: Dictionary = session.surface_angles_deg()
	var throttle := float(session.commands.throttle)
	var stamp := [view.root.get_instance_id(),deflections,throttle] if stopped else []
	if not stopped or stamp != held_key:
		Builder.apply_controls(view,ControlSurfaces.hinge_rotations_from_surfaces(deflections),throttle)
		held_key = stamp if view.controls.failures.is_empty() else []""")
	assert(trial.reload()==OK)
	for a in m.agents:
		var b = trial.new()
		for field in ["session","view","_cg_model","_traffic_label","_show_labels","_prop_angle","_label_distance_m"]:
			b.set(field,a.get(field))
		a.add_child(b)
		other.agents.append(b)
	other._process(DT)
	var before = transforms(m.agents)
	var full = [[],[]]
	var solves = [0,0]
	for i in 31:
		for idx in [i%2,1-i%2]:
			var active = [m,other][idx]
			var old = []
			for a in active.agents:
				old.append(a.view.controls.failures)
			var start = Time.get_ticks_usec()
			for j in 20:
				active._process(DT)
			full[idx].append((Time.get_ticks_usec()-start)/20.0)
			for a in active.agents:
				solves[idx] += int(not is_same(a.view.controls.failures,old.pop_front()))
			assert(before == transforms(m.agents))
	print("HOLD replacement batches ",solves,"/93 local transforms ",before.size())
	for a in full:
		a.sort()
		print("HOLD us median,p95 ",a[15]," ",a[29])
	var cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var label = first._traffic_label
	for offset in [0,300,0]:
		cam.global_position = label.global_position + Vector3.RIGHT*offset
		other._process(DT)
		assert(label.visible == (offset==0))
	p.release("menu")
	p.resume()
	assert(not p.sim.paused)
	print("RESUME paused ",p.sim.paused," companion ",first.session.sim.paused)
	for j in 4:
		p.sim.step()
	other._process(DT)
	var released = transforms(m.agents)
	m._process(DT)
	assert(first.session.sim.tick == 484 and key(first) != saved[first])
	assert(released == transforms(m.agents))
	other.free()
	cam.free()
	f.free()
	print("CONVOY OK")
	quit()

func key(a):
	return [a.session.surface_angles_deg(),float(a.session.commands.throttle)]

func transforms(fleet):
	var t = []
	for a in fleet:
		for n in a.view.root.find_children("*","Node3D",true,false):
			t.append(n.transform)
	return t

func solve(v):
	return K._solve_crank(v[0],v[1],v[2],v[3],v[4],v[5],v[6],v[7])

func write(file,args,v):
	for x in args + [float(v.ok),v.angle,v.point]:
		if x is Vector3:
			for j in 3:
				file.store_double(x[j])
		else:
			file.store_double(x)

func geometry(fleet):
	var by_path = {}
	var unique = {}
	for a in fleet:
		var r = a.view.root
		for n in r.find_children("*","MeshInstance3D",true,false):
			if n.mesh == null or not n.is_visible_in_tree():
				continue
			var path = str(r.get_path_to(n))
			var mesh = n.mesh
			if not unique.has(mesh):
				var ctx = HashingContext.new()
				ctx.start(HashingContext.HASH_SHA256)
				var count = 0
				for i in mesh.get_surface_count():
					var s = mesh.surface_get_arrays(i)
					if s.is_empty() or s[0] == null:
						continue
					ctx.update(var_to_bytes(s))
					count += s[0].size()
				unique[mesh] = [ctx.finish(),count]
			if not by_path.has(path):
				by_path[path] = []
			by_path[path].append(mesh)
	var same = 0
	var shared = 0
	var dup = {}
	for group in by_path.values():
		if group.size() != 3 or unique[group[0]][1] == 0:
			continue
		if unique[group[0]] != unique[group[1]] or unique[group[0]] != unique[group[2]]:
			continue
		same += 1
		if group[0] == group[1] and group[1] == group[2]:
			shared += 1
		elif group[0] != group[1] and group[1] != group[2] and group[0] != group[2]:
			dup[group[0]] = unique[group[0]][1]
	var vertices = 0
	for n in dup.values():
		vertices += n
	print("MESH paths=",by_path.size()," distinct=",unique.size()," matching paths=",same," shared=",shared," triplicate first meshes=",dup.size()," vertices=",vertices)
```

#### Trial `cranks.cpp`

```cpp
// Little-endian replay of the visual linkage equations. No engine bindings.
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <fstream>
#include <iostream>
#include <vector>
using Row = std::array<double,23>;
struct V {
    float x,y,z;
    V operator+(V b)const{return {x+b.x,y+b.y,z+b.z};}
    V operator-(V b)const{return {x-b.x,y-b.y,z-b.z};}
    V operator*(float a)const{return {x*a,y*a,z*a};}
    V operator/(float a)const{return {x/a,y/a,z/a};}
    float dot(V b)const{return x*b.x+y*b.y+z*b.z;}
    V cross(V b)const{return {y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x};}
    V unit()const{float m=std::sqrt(dot(*this)); return m?*this/m:V{};}
};
V vec(const Row &r,int i){return {float(r[i]),float(r[i+1]),float(r[i+2])};}
struct Answer{bool ok;double angle;V point;};
Answer solve(const Row &r){
    const auto p=vec(r,0), d=vec(r,4)-p, u=vec(r,8).unit(), v=vec(r,11).unit(), n=vec(r,14).unit();
    const double a=r[3], b=r[7], last=r[17], x=d.dot(u), y=d.dot(v), h=d.dot(n);
    constexpr double eps=1.e-10;
    const Answer fail{false,last,p};
    const double s=b*b-h*h, len=std::sqrt(x*x+y*y), rr=std::sqrt(std::max(0.,s));
    if(std::abs(h)>b+eps || s< -eps || len<=eps || len>a+rr+eps || len<std::abs(a-rr)-eps) return fail;
    const double along=(a*a-rr*rr+len*len)/(2*len), hs=a*a-along*along;
    if(hs< -eps) return fail;
    const auto t=(u*x+v*y)/len, side=n.cross(t).unit(), base=p+t*along;
    Answer out=fail;
    double best=100;
    for(double sign:{-1.,1.}){
        auto q=base+side*(sign*std::sqrt(std::max(0.,hs)));
        double angle=std::atan2(double((q-p).dot(v)),double((q-p).dot(u)));
        double distance=std::abs(std::remainder(angle-last,6.283185307179586));
        if(distance<best){out={true,angle,q}; best=distance;}
    }
    return out;
}
int main(int argc,char**argv){
    if(argc!=2) return 1;
    std::ifstream in(argv[1],std::ios::binary);
    std::vector<Row> rows;
    Row r;
    double da=0,dp=0;
    int fails=0;
    while(in.read(reinterpret_cast<char*>(&r),sizeof r)){
        auto q=solve(r);
        auto diff=q.point-vec(r,20);
        double e=std::abs(std::remainder(q.angle-r[19],6.283185307179586));
        double delta=std::sqrt(diff.dot(diff));
        if(double(q.ok)!=r[18] || !(delta<=1e-6 && e<=1e-5)) ++fails;
        da=std::max(da,e);
        dp=std::max(dp,delta);
        rows.push_back(r);
    }
    std::cout<<"rows "<<rows.size()<<" failures "<<fails<<" max rad "<<da<<" max m "<<dp<<'\n';
    if(rows.size()!=1810 || in.gcount()!=0 || fails) return 2;
    std::vector<double> times;
    std::vector<Answer> output(1800);
    double sum=0;
    for(int rep=0;rep<51;++rep){
        auto start=std::chrono::steady_clock::now();
        for(int i=0;i<1800;++i) output[i]=solve(rows[i]);
        auto stop=std::chrono::steady_clock::now();
        for(auto q:output) sum+=q.angle+q.point.x+q.point.y+q.point.z+q.ok;
        times.push_back(std::chrono::duration<double,std::micro>(stop-start).count()/120);
    }
    std::sort(times.begin(),times.end());
    std::cout<<"us/15 median "<<times[25]<<" sum "<<sum<<'\n';
}
```

</details>
