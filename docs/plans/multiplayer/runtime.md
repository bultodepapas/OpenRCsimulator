# Multiplayer integration with fixed-wing flight

[Beta plan](README.md) · Source review of `main` at `1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453`. The existing flight session keeps control of the local airplane. Multiplayer reads its accepted pose and draws the other aircraft. The [roadmap](../../../ROADMAP.md) owns priorities.

## Attach after flight admission

1. Use a dedicated, transient online launch context. A nonempty `request` in `start_flight` currently selects Natural Random (1718–1729). Avoid reusing that argument or the imported-landscape route. In [AppRoot.start_flight](../../../app/app_root.gd) lines 1932–2066, suppress the ordinary Club companion preference for this launch and keep room overrides out of saved preferences. Bind the observer after the local candidate survives cancellation and startup checks. Require the fixed-wing route and a staged launch. Respect the Home activity guard (1731–1732). Announce a flying aircraft only when both room and flight are ready.
2. Check the installed context. [Club field](../../../app/landscapes/club_field/landscape.gd) has landscape ID `club_field`, runway field ID `default` and an optional RC track. Match the approved field revision and options. The landscape name alone cannot establish the same geometry.
3. Give the binding a session identity and generation. Invalidate pending work on cancellation, committed exit or quit. A tentative Workshop detach can be reversed (`_detach_tentatively`, `_commit_detached`). Suspend publication while detached. After rollback, recheck membership before publishing. Preserve the existing trace-save decision before ending a flight.

[Main](../../../app/main.gd) applies the loading hold before reset only on the staged path (1266–1286). Acquire a distinct online admission hold before releasing `loading`. Defer both controller-launch paths (AppRoot 2047 and 2066) while waiting. Once admitted, release only the online hold through the local launch owner. Recheck foreground focus, neutral input, radio arming and other holds before the existing launch path (2095–2104). After any loss require explicit local resume. A late callback cannot authorize flight.

## Read one committed pose

[Simulation.step](../../../app/sim/simulation.gd) lines 481–495 and 714–748 route eligible [native ticks](../../../research/native-kernel/src/nk_kernel.cpp) (`OpenRCNativeKernel::integrate_tick`) and reference results through `_commit_step`. [FlightSession](../../../app/sim/flight_session.gd) connects its own `stepped` handler first and finishes accepted contact, crash and damage bookkeeping there (1741–1752, 2632–2673). Subscribe after setup on this fixed-wing route only. If the proposed [ONE-4d session publisher](../one-engine-observations.md) lands first, consume its accepted result instead. Never subscribe to both. Leave the physics ABI, solver callbacks, checkpoints and replay format unchanged.

The held session may already have emitted tick zero. Seed the first baseline from the checked current committed state on attach, even if no later tick arrives. Mark each accepted tick with its monotonic observation time and binding generation in the callback. At the next send deadline on the main thread, verify the binding, tick and fault state, then copy only the required scalars. Preserve the observation timestamp through coalescing. A send deadline is never a capture timestamp. Pass detached values through a bounded queue to a separate native transport worker. Coalesce missed deadlines. The [240 Hz clock](../../../app/project.godot) normally advances 12 ticks per 20 Hz sample, but a stalled frame can break that ratio. Keep networking, blocking waits and scene construction outside the tick. Leave the multiplayer observer and transport inactive offline.

| Transition | Required behavior |
| --- | --- |
| Reset | `FlightSession.last_transition()` distinguishes start, restore, weather and shaft selection (1138–1166). Wait for start publication and readiness before changing aircraft generation. A refused restart preserves the old flight. A fault during reset publication blocks the new spawn. |
| Restore or changed configuration | Restore pauses without a tick sample. Stop publishing and require readmission. Weather and shaft notifications alone cannot authorize a respawn. |
| Hold, crash or fault | Process lifecycle changes independently of pose cadence. A crash can pause inside the accepted tick. Coalesce until dispatch completes. Publish one terminal result with fault or crash taking precedence over a generic hold and any pending motion. Freeze or retire the remote visual and clear stale motion on resume or respawn. Network code never calls `session.resume()`. |

## Align the aircraft

[Body layout](../../../app/physics/rigid_body.gd) uses metres north, east and down for `POS`, body forward, right and down in m/s for `VEL`, and a body-to-world quaternion in `(w, x, y, z)` order for `ATT`. Encode position and attitude from the detached copy. For animated controls use `FlightSession.surface_angles_deg()` (5316–5321), which reads accepted servo outputs. Omit pilot commands and body velocity. The relay can estimate world motion for priority from successive positions with positive time separation in one generation. Discard that history on a discontinuity. For finite fuel, the [fixed datum O](../../../app/physics/fixed_datum_body.gd) stays at the authored CG even as the live CG moves.

Follow the [per-tier display delays](protocol.md#motion-and-time). Interpolate positions and take the shortest quaternion arc within one aircraft generation. At 2 Hz a healthy aircraft has 500 ms gaps. Keep distant aircraft as silhouettes and allow that interval before declaring loss. Refresh immediately on promotion and test a rapid approach across both tier boundaries.

At the render boundary follow [Main](../../../app/main.gd) `_update_cg_model` and `_present_aircraft_root`. Use [Frames](../../../app/render/frames.gd) to map to `(east, -down, -north)` and subtract the rotated stock model offset once. Never send the camera pose, interpolated player transform or crash estimate.

## Draw a crowd

- Resolve compact IDs through a shipped allowlist of approved stock airplanes and paints. The [catalog](../../../app/app_state/aircraft_catalog.gd) includes hidden configurations and previews. [Airplane.livery_choices](../../../app/render/airplane.gd) also enumerates [local skins](../../../app/aircraft/custom_skin.gd). Keep custom files, [Workshop trials](../../../app/workshop/trial.gd), Creator revisions and paths out of the protocol. Reject unsupported local selections before joining. Use a preloaded silhouette if an admitted remote visual fails to load.
- [Companion rendering](../../../app/ai/companions/agent.gd) lines 196–216 illustrates placement. Each agent also creates and steps a full flight. Give remote views only a pose buffer and visual handle. Exclude collision, AI, damage, audio, smoke, lights, pilot statistics and recorders.
- Pool simple silhouettes, cap detailed views and labels, and use hysteresis when promoting nearby aircraft. Prepare models during loading. `Airplane.build` loads and validates assets. Its flight shell currently binds only to `extra-300-electric` (230–244). Share immutable assets, isolate mutable materials and apply scene changes on the main thread.

## Verify before enabling

- Follow [the lighting independence test](../../../app/tests/test_lighting_flight_independence.gd) with networking off, idle and under loss and crowd churn. Compare every accepted physical row for identical inputs and complete exact replay on each matching engine and backend. Record `stage_backend_status().identity` to distinguish native execution from fallback.
- Extend [reset transaction](../../../app/tests/test_flight_reset_transaction.gd) and [frame conversion](../../../app/tests/test_frames.gd) coverage for failed launches, late packets after respawn, opposite quaternion signs, a 90° heading and two fuel loads. Exercise the Ugly Stik and a second installation.
- Keep networking outside [solver fingerprint inputs](../../../app/sim/flight_log.gd) (487–501). [Companion qualification](../../../app/ai/companions/profile_loader.gd) hashes all of `app_root.gd` and `main.gd`. Review and renew affected pins and run `test_companions_behavior_manifest.gd` and `test_companions_profiles.gd` after shell changes.
- Compare solo and crowded runway passes on [real GPUs](../../tools/graphics.md). Record frame p95/p99, tick progression versus wall time, queue drops, draw calls, memory and join spikes. Include the magnifier and a simultaneous reconnect burst. Only rendered measurements qualify a visible aircraft count.
