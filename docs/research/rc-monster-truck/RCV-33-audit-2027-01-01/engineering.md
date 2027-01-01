# RCV-33 engineering audit

2027-01-01 · Astra 6.3 · Independent external senior game developer and C++ simulation engineer

Revision `1f6383d4c95ed85bf22a91534e756cc452f5ec6f`

**Verdict — Keep Drive experimental and opt-in.** The strongest part is the separation between accepted vehicle state and optional presentation. The weakest part is the handoff from physical contact to visible transfer. The same drive can produce different marks and spray depending on when the player enables dirt and how often the game draws. Live deformation remains a separate engineering milestone.

## What to preserve

- [Session acceptance](../../../../app/sim/ground_vehicle/session.gd#L537-L589) validates telemetry and damage before publishing detached snapshots. [GroundScene](../../../../app/vehicles/ground/ground_scene.gd#L959-L981) attaches the observer here and frees it at Off. Keep optional dirt out of force, checkpoint and replay decisions.
- [C++ advance](../../../../research/rc-monster-truck/native/src/surface_transport.hpp#L12-L74) uses double precision and a fixed 240 Hz interval. For each station, starting solids plus pickup equal ending tread, pocket and panel plus wiped, thrown and rinsed material, subject to rounding. Reverse deposits are a subset of the panel. Compression sheds excess pocket contents. Wash removes tread faster than exposed panel and sheltered deposits.
- [StampMap](../../../../app/vehicles/ground/surface_tracks.gd#L207-L225) bounds history and separates deck from ground. [HD grass](../../../../app/scenery/imported_grass.gdshader#L41-L49) shares [the impression field](../../../../app/render/wheel_impressions.gdshaderinc#L37-L54), reducing wind motion where tires compress blades.

## Findings in severity order

High issues affect repeatability or block physical qualification. Medium issues affect visible contact fidelity. Failure cases below are source deductions. Proposed checks have not been run.

### High 1 · Applying an experiment leaves the observer on the previous vehicle model

**Confirmed defect.** [Applying the experiment](../../../../app/vehicles/ground/ground_scene.gd#L1762-L1768) replaces the scene's [model snapshot during reset](../../../../app/vehicles/ground/ground_scene.gd#L1660-L1688). The observer retains its [original model and nominal load](../../../../app/vehicles/ground/surface_interaction.gd#L38-L46). Its [reset](../../../../app/vehicles/ground/surface_interaction.gd#L135-L164) only clears visual state. [Ballast and gravity](../../../../app/physics/ground_vehicle/vehicle_data.gd#L360-L406) change mass, hub offsets or weight. At half gravity with unchanged mass the same measured load produces half the intended load ratio before clamping. Off followed by On silently corrects that ratio.

Refresh the observer's model-dependent values on successful installation. Pass effective gravity into transport and spray, which independently assume Earth gravity. Compare applying half gravity and high ballast before and after enabling dirt. Require equal hub coordinates, load ratios and stores on identical accepted samples. Check Bisonte and Sendero.

### High 2 · A frame can amplify a clod burst or lose a water crossing

**Confirmed defect.** [accept](../../../../app/vehicles/ground/surface_interaction.gd#L203-L213) retains the largest throw per wheel. [The render loop](../../../../app/vehicles/ground/ground_scene.gd#L1145-L1160) pairs that peak with the latest spin and environment, then clears it. [Spray emission](../../../../app/vehicles/ground/ground_wet_effects.gd#L224-L236) uses [the whole frame interval](../../../../app/vehicles/ground/ground_wet_effects.gd#L433-L464). A single saturated pulse with an idle High pool gives four emission opportunities at 30 fps versus one at 120 fps. A wet tick followed by a dry tick can rinse the tire without producing a water fan. The launch velocity also discards lateral hub motion and replaces vertical velocity with lift.

Accumulate bounded, timestamped releases at accepted ticks with world hub velocity, signed rim motion, immersion and release position. Sample those events for display. Replay one pulse, brief immersion and a sideways skid at 30, 60 and 120 fps. Require equal integrated release and launch directions before visual budgeting. Compare impact positions on level ground.

### High 3 · Physical deformation has no live Drive transaction

**Confirmed scope gap.** [wheel_finish](../../../../app/render/wheel_impressions.gdshaderinc#L15-L31) changes color, roughness and normal. The [native tray](../../../../research/rc-monster-truck/soil/soil.hpp#L73-L128) can alter support and move solids, but advances one prescribed axis-aligned patch. [Re-entry](../../../../research/rc-monster-truck/soil/test_reentry.gd#L39-L64) cuts once in script, forces the reference backend and holds the resulting road fixed. It cannot demonstrate simultaneous wheel cuts, native suspension feedback or rollback.

Keep a separate deformable course. Combine overlapping patch requests against one initial cell supply, solve tire and soil compliance once, and commit cell changes with the chassis. Reject a tick after an overlapping cut and require byte-identical restoration. Re-enter a rut across its ridge at Off and High. Require equal support across tiers, a measurable change from flat ground and exact continuation from a mid-run checkpoint on each backend.

### Medium 1 · Enabling dirt at steering lock changes future print width

**Confirmed calculation, rendered width unverified.** [setup](../../../../app/vehicles/ground/surface_interaction.gd#L62-L69) caches the posed wheel box's chassis X extent. The [Sendero mesh](../../../../app/assets/vehicles/sendero-318/sendero_318.glb) front-left POSITION bounds span 48.0 mm across and 116.0 mm longitudinally. At [21° steer](../../../../app/vehicles/ground/sendero_318_model.gd#L142-L158), zero axle roll and zero wheel phase, the projected width is about 86.4 mm. The [58 mm radius](../../../../app/data/vehicles/ground/sendero_318.json#L132-L136) limits that to 81.2 mm, still 69% wider than neutral.

Use installation tread width or measure once in a neutral axle frame. Enable at neutral and lock, straighten, then compare cached widths and parallel prints. Repeat after a wheel quarter turn.

### Medium 2 · Surface pigment and turf response lose the contact history

**Confirmed mismatch.** [Transport](../../../../research/rc-monster-truck/native/src/surface_transport.hpp#L31-L42) debits wiped material. [Stamping](../../../../app/vehicles/ground/surface_interaction.gd#L205-L213) sends remaining tread stock as pigment. [Coalescing](../../../../app/vehicles/ground/surface_tracks.gd#L105-L151) can apply the endpoint's material to the entire sweep. Stationary churn always uses forward heading, even with reversed spin. [Turf recovery and tearing](../../../../app/vehicles/ground/tread_stamp.gdshader#L24-L54) therefore receive the same lay direction in both cases.

Accumulate wiped solids across skipped samples, normalize by swept area, and clip changes of substrate. Preserve signed slip before the [native norm](../../../../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp#L983-L987). Cross a narrow dirt strip in both directions. Check deposited totals against wipe, clip grass response at the boundary and require opposite lay for opposite stationary spin.

### Medium 3 · Adhesion and washing use generic receivers, with inconsistent belt coverage

**Confirmed approximation.** [Two fixed rays](../../../../research/rc-monster-truck/native/src/surface_transport.hpp#L43-L73) estimate shield and sill capture from radius, spin and compression. Wheel immersion controls all wash. A removed shell and an exposed chassis receive the same computed panel stock. [Névé binds each belt to its front station](../../../../app/vehicles/ground/surface_interaction.gd#L70-L77). [Drawing](../../../../app/vehicles/ground/surface_interaction.gd#L237-L261) averages tread and merges film across stations while [the shader](../../../../app/vehicles/ground/surface_coat.gdshader#L42-L45) reads front dust alone. Rear-only dust cannot tint the belt.

Use rig-specific capture regions and water exposure. Give each belt one moving tread history with separate stationary pockets. Apply rear-only dust, advance a full belt turn and check the same side changes while the opposite belt stays clean. Compare shell-on and shell-off interception and shallow versus deep rinsing.

## Evidence limits

I inspected source, test logic and Sendero GLB accessor bounds at the stated revision. I ran no builds, engine sessions, renders or hardware measurements. The [parity test](../../../../app/tests/test_rcv_surface_transport.gd#L20-L57) permits zero native calls and an absent external trace. For native qualification require 960 successful extension calls in that fixture, compare every channel with the forced reference and record the loaded build identity. Matching arithmetic alone cannot validate adhesion, soil strength or pilot acceptance.
