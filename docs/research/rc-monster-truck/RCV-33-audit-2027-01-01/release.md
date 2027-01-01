# RCV-33 release audit · A bad day on a player's machine

Independent external release engineer · Astra 6.3 · 2027-01-01

Revision `1f6383d4c95ed85bf22a91534e756cc452f5ec6f`

**Hold promotion.** Keep vehicle dirt Off by default and restrict active tiers to experiments until a packaged build passes the checks below. Before distributing even the Off path, resolve the save upgrade policy and test shared shaders on the fallback renderer. Keep physical deformation in the laboratory. The [soil tray](../../../../research/rc-monster-truck/soil/README.md#rcv-336--closed-soil-tray) runs outside Drive. The [rut shader](../../../../app/vehicles/ground/tread_stamp.gdshader#L41-L49) changes the appearance of rigid ground.

I inspected source, tests, Git objects and local receipt and library bytes. I checked the arithmetic below independently. I ran no build, Godot session, package, GPU measurement or drive. High severity means potential loss of access to a save or an unqualified path affecting the whole session. Medium means a discrepancy predicted from code or a bounded risk to continuity. All verification rows are proposed.

## High · A cosmetic update can strand a native save

**Verified boundary.** Take a native Bisonte checkpoint from a hypothetical build of parent `dea0572e7df19d0290c5a33c532af9b14b58350e` and open it in a fresh native build of this revision. The only changes in the ground extension source directory are the transport header and its binding. Repeating [source_digest](../../../../research/rc-monster-truck/native/build.py#L92-L99) over the committed filenames and bytes gives these distinct SHA-256 values.

| Source tree | Digest |
| --- | --- |
| Parent | `6fea04d2fc03a2c3aad87df3efd413e55164a7b3eab60d5247f437dfa5ad9c7a` |
| Reviewed | `2be4397fb338f613d329d22659e0489cb976f9ff712022705fe03946cbc2be3d` |

[Native identity](../../../../research/rc-monster-truck/native/src/ground_vehicle_native.cpp#L1120-L1154) includes the receipt hashes. [Restore](../../../../app/sim/ground_vehicle/session.gd#L2030-L2054) requires [matching source, toolchain and binary](../../../../app/sim/ground_vehicle/session.gd#L2116-L2131). These identities fail that comparison even with dirt Off. Changing the graphics option within one installation leaves that identity alone. This comparison establishes no previous release or affected player count.

[Review](../../../../app/vehicles/ground/checkpoint_review.gd#L94-L99) safely refuses the mismatch. A later successful [Save](../../../../app/vehicles/ground/ground_scene.gd#L1541-L1561) replaces the slot and removes its temporary backup. Preserve the old file separately before replacing an incompatible slot, identify the required build to the player and document how to resume with that build. Keep the strict identity checks. Consider packaging future cosmetic code independently if preserving solver identity across visual updates is required.

**Local artifacts are a separate issue.** The ignored Windows and Linux libraries matched their local receipt hashes. That receipt reports solver v8 and source `e772f0acb4a8…`. The [current solver requires v9](../../../../app/physics/ground_vehicle/vehicle_dynamics.gd#L49) and [rejects the receipt](../../../../app/physics/ground_vehicle/vehicle_dynamics.gd#L383-L397). No macOS receipt was present here. These files cannot qualify a current native run.

Even with native driving, [method selection](../../../../app/physics/ground_vehicle/vehicle_dynamics.gd#L807-L819) allows [script transport](../../../../app/vehicles/ground/surface_transport.gd#L37-L45). The [960-step test](../../../../app/tests/test_rcv_surface_transport.gd#L11-L37) can compare two script observers. Its [native count is printed](../../../../app/tests/test_rcv_surface_transport.gd#L53-L57), and the [installed-native gate](../../../../tools/ci/check_rcv_native.py#L25-L30) omits this test. Require 960 successful native calls in a dedicated package check, plus a forced fallback that fails that requirement while still passing reference correctness.

## High · The first skid can request the highest tier

**Verified behavior.** Save High, restart on [Compatibility](../../../../app/project.godot#L71-L78), drive across wet grass, then skid on the bridge. [Tier selection](../../../../app/vehicles/ground/ground_scene.gd#L959-L976) uses the preference directly. The [loading draw](../../../../app/vehicles/ground/ground_scene.gd#L1014-L1027) primes [legacy effects](../../../../app/vehicles/ground/ground_effects.gd#L114-L124). The first qualifying [accepted stamp](../../../../app/vehicles/ground/surface_tracks.gd#L152-L154) still [creates its viewport, loads the painter and builds four batches](../../../../app/vehicles/ground/surface_tracks.gd#L231-L267). Each loaded tick can also [reconstruct geometry and query four road points](../../../../app/vehicles/ground/surface_interaction.gd#L159-L199). Low retains that work.

**Estimates.** A single RGBA8 color surface per active layer costs 2, 8 or 20 MiB combined at Low, Medium or High. High uses 2048² plus 1024² pixels. These are hypothetical color bytes, excluding copies and driver overhead. [Refresh](../../../../app/vehicles/ground/surface_tracks.gd#L285-L320) schedules a draw on dirty frames and periodically while aging. Erasure clears bindings and counts but retains the viewports. [Off](../../../../app/vehicles/ground/ground_scene.gd#L966-L969) frees the presenter. At the [12-step frame limit](../../../../app/project.godot#L59-L60), a drive can process 50 ms of accepted time and 48 extra wheel queries per frame. Sustained 15 frames/s permits at most 180 of 240 requested ticks/s.

**Unknowns and mitigation.** I found no capability check or lower-tier retry here. Actual stalls, memory and shader support remain unmeasured. Probe the real renderer with a disposable known stamp and verify both [ground](../../../../app/render/ground.gdshader#L588-L590) and [blade](../../../../app/render/near_grass.gdshader#L47-L54) output. Resolve to a verified lower tier or Off and report the reason without overwriting the preference. Prepare only enabled resources under the loading cover. Keep an independently tested baseline shader path if compilation fails. A uniform guard cannot rescue a shader that fails to compile.

## Medium · A slow frame can erase a landing

**Calculated counterexample.** In the [spray fixture](../../../../app/tests/test_rcv_wheel_spray.gd#L39-L58), emit one isolated Medium mud clod at serial zero with a 0.10 m wheel, 12 m/s rim speed and level ground. For a single release, feed a throw of 0.10 on one wheel for one render interval and zero thereafter. The [launch equations](../../../../app/vehicles/ground/ground_wet_effects.gd#L443-L462) give 0.009894 m above the floor and 3 m/s upward. The crossing occurs at 0.614901 s. With birth on a frame boundary, the first sample after impact is 0.616667 s at 60 Hz and 0.633333 s at 30 Hz. The [0.62 s cutoff](../../../../app/vehicles/ground/ground_wet_effects.gd#L15-L17) runs [before crossing detection](../../../../app/vehicles/ground/ground_wet_effects.gd#L484-L503). Only the first schedule emits the landing. Resolve an impact within the elapsed interval up to expiry before retirement and emit it once.

**Separate hitch case.** Feed twelve ticks between draws with shallow immersion only in the middle. [Drive](../../../../app/vehicles/ground/ground_scene.gd#L1145-L1164) forwards the last environment and peak throw. [Spray and sound](../../../../app/vehicles/ground/ground_wet_effects.gd#L145-L175) can miss the entire crossing while accepted transport rinses the wheel. Preserve bounded, timestamped entry and exit events and release poses. Count any discarded intervals. A 200 ms wall stall need not advance the simulation by 200 ms.

## Medium · Reset can leave the old vehicle in the dirt calculation

Apply [half gravity or high ballast](../../../../app/vehicles/ground/ground_dashboard.gd#L494-L506) with dirt already enabled. [Experiment preparation](../../../../app/physics/ground_vehicle/vehicle_data.gd#L375-L384) changes mass, center of gravity or gravity. [Scene reset](../../../../app/vehicles/ground/ground_scene.gd#L1660-L1688) refreshes its [independent model copy](../../../../app/sim/ground_vehicle/session.gd#L430-L431). The [presenter](../../../../app/vehicles/ground/surface_interaction.gd#L38-L46) keeps its original model and reference load through [reset](../../../../app/vehicles/ground/surface_interaction.gd#L135-L152). At half gravity with unchanged mass a nominal half-weight wheel feeds 0.5 instead of 1 into the [sweep multiplier](../../../../app/vehicles/ground/surface_transport.gd#L78-L82). Rebind model-dependent values on accepted model replacement. Compare against a fresh presenter using the same changed model. Keep ordinary recovery separate.

## Medium · History can vanish in blocks

At four stamps per tick on one layer, excluding splatter, [four 256-slot batches](../../../../app/vehicles/ground/surface_tracks.gd#L210-L225) fill in about 1.07 s. [Write 1025](../../../../app/vehicles/ground/surface_tracks.gd#L269-L283) reduces visible slots from 1024 to 769. The 30 s fade is an upper limit. Scrub in a tight circle so the oldest arc stays in view. The [wrap test](../../../../app/tests/test_rcv_surface_tracks.gd#L136-L145) checks capacity and expiry, leaving sudden losses unchecked. Inspect consecutive frames around wrap. Fade retiring blocks or reuse smaller batches if the arc pops.

[Live Off destroys history](../../../../app/vehicles/ground/ground_scene.gd#L966-L976). A subsequent preview reversal would recreate empty stores if Drive processed both changes. [Settings access](../../../../app/app_root.gd#L3170-L3178) requires Home or Pause. I did not establish a live garage route. Test that route before claiming player-visible loss. Defer destructive preview changes until Keep if a live presenter is reachable.

## What already helps

[Recovery interrupts strokes](../../../../app/vehicles/ground/ground_scene.gd#L1681-L1689), [Clean retains the field](../../../../app/vehicles/ground/surface_interaction.gd#L135-L152), and [successful restore](../../../../app/vehicles/ground/ground_scene.gd#L1486-L1498) clears cosmetics. [Exit](../../../../app/vehicles/ground/surface_tracks.gd#L195-L204) restores imported meshes. The [activity test](../../../../app/tests/test_rcv_effects_activity.gd#L94-L150) checks 360 ticks of state and damage equality and recovery deposits. It cleans and disables dirt before restoring. The [track test](../../../../app/tests/test_rcv_surface_tracks.gd#L116-L132) checks rendered pixels only with a display. These are useful assertions with clear coverage limits.

## Prioritized verification matrix

| Priority | Exercise | Evidence required to close |
| --- | --- | --- |
| P0 | Fresh Windows, Linux and macOS exports. Native, missing method and refused receipt. Save and restore dirty Bisonte on the same build, then try an incompatible build on a copy. | Record package and receipt hashes, actual chassis and transport counters, replay bytes and refusal reason. Verify old bytes survive refusal and remain recoverable after another save. |
| P0 | 1920×1080 integrated GPU on Compatibility, desktop Forward+ and Mobile on Apple Silicon. Force fallback with saved High. Compare parent, current Off and each tier. | Record actual device, renderer, internal pixels, first-use spikes, frame and tick distributions, GPU time, memory and simulation pace. Require correct pixels or reported downgrade. Repeat shared ground and grass checks in Stik after Drive. |
| P1 | Play one tape at 30, 60 and 144 Hz with zero-tick frames, twelve-tick bursts, pause and injected stalls. Repeat on Névé and a wheeled truck. | Compare accepted state, damage and checkpoint bytes at matching ticks. Count crossings, splash pulses and impacts. Include the isolated clod and a dry control. |
| P1 | Run 20 minutes with repeated skids, bridge crossings, experiments, tier changes, Clean, recovery, dirty restore, restart, Home and re-entry. | Verify a memory plateau, original grass materials, no orphan viewports or callbacks, no connecting stroke after recovery, clean restore and identical deposits to a fresh experiment. |
| P2 | Consider physical ruts separately after isolated calibration. | Require measured load response on recrossing, independent convergence and replay after restore before claiming deformable driving. |

Use the [qualification protocol](../../../plans/rc-surface-interaction/qualification.md#hardware-and-cost) for alternating pairs and budgets. At 60 Hz retain p95 ≤ 18 ms, p99 ≤ 25 ms and simulation/wall ratio 0.99–1.01. Collect visual captures separately from timing runs. No hardware result is inferred here.
