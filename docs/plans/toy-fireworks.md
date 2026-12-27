# Toy rockets and bombs | Improvement plan

**Keep the pilot in control.** Losing sight of a small rocket is normal at an RC field. The pilot can turn the aircraft, choose a different view or deliberately follow the latest airborne toy. Leave the normal camera, flight controls and HUD alone on release. Keep confetti local and harmless.

[Controls](../FIRST-LAUNCH.md#toy-fireworks) · [Decision](../decisions/presentation.md#keep-rc-toy-tracking-under-pilot-control) · [Flight trials](../research/toy-fireworks-2026-12-27.md) · [God Test](../../tools/godtest/README.md#corsair-fireworks)

## Implemented in the first pass

| Area | Change | Regression check |
| --- | --- | --- |
| Pilot choice | **6** follows the latest airborne toy through a short pullback at impact. The [temporary view](../../app/render/camera/firework_view.gd) reuses the flight camera, with independent zoom, obstruction checks and restoration. No automatic cut, edge marker or aim assistance. | [Camera routes](../../app/tests/test_firework_camera.gd) |
| Departure | Use the drawn rack transform and its interpolated rigid-body velocity, including rotation about the carrier centre. Keep the height and wing locks on accepted state. Transport the rail orientation along the path, preserving roll through banks and inversion. | [Motion and fit](../../app/tests/test_toy_firework_motion.gd) |
| Motion | A short rocket motor phase followed by coasting, gravity and linear drag in the air sampled at launch. Bombs coast immediately. A [native helper](../../research/native-kernel/src/nk_firework_binding.cpp) and [reference](../../app/render/toy_firework_motion.gd) evaluate the same display law. | Native versus reference at every 240 Hz tick, wind reversal, vertical reversal and catch-up |
| Contact | The [presenter](../../app/render/toy_fireworks.gd) screens the full body envelope, then sweeps overlapping axial spheres near scenery and moving aircraft. It compares the first solid with terrain or waves, checks the flight limit and places confetti at the detected contact. | [Field and aircraft equipment](../../app/tests/test_toy_fireworks.gd) |
| Moving models | [Relative sweeps](../../app/render/toy_aircraft_contacts.gd) cover stock Stik companions and supported visible playback models. The carrier, stale replicas, invalid intervals and epoch changes are excluded. The observation never triggers aircraft damage, scoring or a network message. | [Crossings and near misses](../../app/tests/test_toy_aircraft_contacts.gd) |
| Effects | [Exhaust](../../app/render/toy_exhaust.gdshader) follows the analytic path, stretches along projected motion and stops after a short burn. The [night reflection](../../app/render/toy_enamel.gdshader) uses the existing opaque surface. Density and reduced flashes change only presentation. Audio follows the moving body and pops at contact. | Matched pilot and follow views, shared buffers, pause, quality changes and shutdown |
| Evidence | The [observer](../../research/performance/godtest/fireworks.gd) reserves photo slots and drains pending jobs in parallel within a byte limit. It records one terminal event per release, launch and impact views, motion backend and a flight sample. The [reducer](../../tools/godtest/firework_evidence.py) checks the versioned trajectory and preserves older receipts. | [Readback and teardown](../../research/performance/godtest/test_club_capture.gd) and [offline checks](../../tools/godtest/test_fireworks.py) |

### Motion and contact limits

The toy is a presentation object. Its position at any age is a closed-form sample from the launch state, including a delayed acceleration term for motor cutoff. There is no second simulation, numerical integration loop or vehicle checkpoint to restore. The accepted simulation clock drives motion, smoke, foil, audio pause and camera timing. A release uses the installed C++ helper when available. Older libraries use the reference, and tests can select the reference explicitly. Check the recorded toy backend separately from the aircraft backend.

The **drag_v1** values are visual estimates. Both toys leave the rack at 1.5 m/s along its local down axis. Rockets receive 4 m/s forward initially and another 15 m/s over 0.40 s before drag. Drag rates are 0.14/s for rockets and 0.10/s for bombs. A bomb's short burning fuse provides no thrust. Wind is fixed at release, so an abrupt change in a later wind sample cannot shift the whole trail.

In the common clear-air case, one chord spans at most 50 ms and ends at motor cutoff if needed. The broad bound includes curvature. Near possible contacts the presenter uses chords of at most 1/120 s, a maximum 80 mm surface sampling distance and ten bisections. The body fit approximates the painted shell and omits individual fins. The moving contact check uses coarse visual volumes. A gap over 200 ms discards motion history. It cannot certify a touch across a discontinuity. Club flight has no player-to-player hit protocol.

## Follow-up validation

1. Compare a complete flight against the same control recording with the rack removed. Check replay identity, physical radio and gamepad operation, both wing states and cockpit recovery on each platform. Keep mass, recoil and asymmetric loading outside the display. Changing them would require aircraft data and flight qualification.
2. Profile close views separately from a full field. Separate the powered interval, residual smoke, coast, impact and cleanup. Verify that a slower machine benefits from the shorter trail. Measure the cost of the native motion helper independently before proposing more native work.
3. Listen to a single release and a mixed salvo on speakers and headphones. The grouped gain and positional voices need a peak and masking check with the engine running. Muted trials establish routing and lifetime only.
4. Ask pilots to try an approach with and without the temporary camera. Check whether the zoom and 0.45 s burst hold are comfortable and whether they can resume control confidently. Keep the fixed-eye and reduced-flash routes in the comparison.

### Performance experiments

Run one comparison at a time, alternating order on a free physical machine. Begin with no rack, rack idle, one rocket, four rockets and all six toys. Repeat at Off, Reduced, Standard and High with identical camera input, lighting and launch ticks. Keep the first run separate, then collect at least five warm pairs. Split the windows into pre-shot, launch, airborne, impact and recovery. Keep frame counts and raw tails.

Record CPU time in input, simulation, contact, submission and audio. Record valid GPU time, draw calls, primitives, transparent coverage and live nodes. Report p50, p95, p99, worst frame and missed 16.67 ms deadlines at 60 Hz. Check empty-rack idle and retained resources after 100 restarts. Begin at 1920×1080 on Uranio and a lower-end GPU. Use native panel pixels on Apple Silicon and record the actual viewport, scaling, renderer, thermal state and backend. Repeat the same baseline and candidate on each device.

Proposed initial budgets at 1080p in the pilot view are **0.25 ms p95 added CPU and 0.5 ms p95 added GPU** for the Standard six-toy case relative to an idle fitted rack, with no persistent node or voice growth. Refine them after a full-field baseline. Reject runs with background GPU work, capture overlap or stale timers. Keep the simpler path when a difference is smaller than repeat-to-repeat variation.

## Optional future practice modes

1. **Confetti rings.** Start with three large ground rings on an empty practice field. Award accuracy bands and a streak for consecutive rings. Give a short landing summary with the miss distance. Compare single shots against an optional staggered display with an explicit remaining count.
2. **Ribbon pass.** Fly a scripted, consenting practice target across the field. Register a harmless ribbon tag or a near miss. Match toy and target motion over the same accepted interval, use a swept broad phase and test the target's own coarse body and wing volumes. Reuse [traffic indexing](../../app/ai/companions/traffic_index.gd) where its contract fits. Resolve the earliest environment or target event once. Ignore the carrier, parked planes as scoring targets, ordinary companions and other players.
3. **Night show.** Tie a brief confetti palette to the chosen skin and group simultaneous hits into one pattern. Use a steady colour-and-shape alternative for reduced flashes. Keep free flight unchanged. Measure replay requests, repeat attempts and whether pilots understood the result.

Start offline. Require target-centre hits, one-metre misses, a crossing between frames, two overlapping targets, terrain occlusion and restart during a pass. Compare the score and event order across render rates. Multiplayer would need a separate opt-in protocol, authoritative results, version negotiation and abuse controls before any player-to-player event.

## Release check

Run the [focused equipment checks](../../app/tests/test_toy_fireworks.gd) and [God Test matrix](../../tools/godtest/README.md#corsair-fireworks) on the Stik and Corsair, then the helicopter and blimp. Check keyboard, gamepad and a physical radio, folding wings, launch locks, depleted racks, pause, crash, refit and paint changes. Add a full suite and backend comparison for shared simulation work. Keep future practice modes independent of normal flight, saved loads and paint preferences.
