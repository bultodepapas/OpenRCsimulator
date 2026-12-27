# Toy rockets and bombs | Improvement plan

**Proposed work.** Start with the feedback pilots actually see, then fix the release pose. Keep the familiar flight controls and harmless confetti. Introduce a different flight model and aerial games as opt-in experiments.

[Flight trials and measurements](../research/toy-fireworks-2026-12-27.md) · [Current controls](../FIRST-LAUNCH.md#toy-fireworks) · [Repeatable flights](../../tools/godtest/README.md#corsair-fireworks)

## What should feel different

A pilot launches from a banked Ugly Stik. The rocket leaves the correct rail with the same roll as the wing. The pilot sees a short flame, hears the launch and keeps the airplane in sight. A single quiet cue tells them where the confetti landed, even outside the camera view. After landing they can watch the shot again, try another paint or beat a personal best.

Keep the existing **M** and **X** actions, one release per press, independent left/right order, the height and wing locks, and saved paint per aircraft. No scoring, forces, aircraft damage or network messages in normal free flight. Show effects, reduced flashes and camera choices must never change outcomes.

## Delivery order

| Priority | Deliverable | First place to change | Evidence required to proceed |
| --- | --- | --- | --- |
| P0 | Reliable shot records and photos | [Fireworks observer](../../research/performance/godtest/fireworks.gd) and [image writer](../../research/performance/godtest/club_capture.gd) | Single, pair and full salvo produce complete, correctly timed records with a slow encoder |
| P0 | Visible result from the pilot station | [Flight presentation](../../app/main.gd) and the shared display event | Pilots can tell ground, water and obstacle apart while maintaining control |
| P0 | Smooth rail departure and predictable contact | [Display motion](../../app/render/toy_fireworks.gd) and [mount geometry](../../app/app_state/firework_choice.gd) | Bank, inversion, near-vertical and moving-camera tests pass at every presentation rate |
| P1 | Scalable trails, bursts and sound | [Exhaust](../../app/render/toy_exhaust.gdshader), [confetti](../../app/render/toy_confetti.gdshader) and [audio](../AUDIO-PLAN.md) | Matched hardware runs and pilot-view captures confirm cost and readability |
| P1 | Optional wind-aware toy motion | [Native execution policy](../STACK.md#native-backend-policy) and a selectable reference | Deterministic flight and event comparisons, including rollback and older recordings |
| P2 | Accuracy games and a crossing-aircraft challenge | Practice, [AI companions](ai-flight-companions.md) and saved results | Offline target and miss controls, no damage, no change to normal traffic |

## First patch | Make a shot observable

1. Give each release a flight generation, monotonically increasing ID, tick, type, rack slot and finish. Record the initial transform and velocity. Record exactly one terminal outcome with time, position and optional scenery ID. Distinguish contact, expiry, restart and crash. Keep object and audio cleanup as separate observations.
2. Record the player's camera and whether the body, impact origin and projected burst bounds were in view **before** any capture camera takes over. Record occlusion separately. An origin outside the view alone cannot prove every ribbon was invisible.
3. Reserve each required photo when it becomes due. Separate the render readback from JPEG encoding with a bounded queue using the existing writer's byte limit. Allow only one camera override per draw. Restore the original camera on errors and cancellation. If a deadline is missed, record the requested slot, timestamps and blocking operation. Keep a failed photo visibly failed even when all toys landed.
4. Add writer-delay and teardown tests. Delay the first encode beyond the next shot window, request a mixed salvo, cancel during readback, then repeat at 1080p. Check image hash, real draw order, slot, timing and restored camera. Collect performance samples in separate runs with every capture disabled.

**Ready when** the shot ledger closes exactly once per ID across pause, quality changes, crash and reset. The photo check must reject missing evidence. Report scene completion, photo completion and clean process exit separately.

## Second patch | Let the pilot see the result

- Keep the camera on the airplane. If a burst falls outside the view, show one compact, fading edge marker with direction and a surface icon. Collapse overlapping salvo results into a count. Hide stale markers on reset, crash and Home. Respect the HUD toggle. Give the cue an accessible shape and text, including with flashes reduced and sound muted.
- Offer an optional **Last shot** view after a flight. Reconstruct a few seconds from the event and pose history. Reuse the God Test close-up framing. Skip the second viewport entirely while disabled. Never interrupt a live approach with an automatic camera cut.
- Run a blind comparison with six pilots, half starting with feedback off. Alternate daylight and night, fixed pilot and chase views, single release and salvo. Ask for contact type, direction and remaining count. Record lost-aircraft incidents, success and preference. Aim for at least 80% correct contact identification with no increase in loss of control. This small trial guides design and needs broader validation.

## Third patch | Fix release continuity before changing range

**Launch frame.** The airplane currently combines the rendered mount with the committed centre velocity. Sample a single accepted pose, orientation, angular velocity and local rail transform at the release tick. Interpolate the presentation consistently and check the visible gap to the last mounted pose. Include the rail's rotational velocity in the experimental model. Keep authored seats and scale with each aircraft.

**Roll.** Preserve the rail orientation on release. Rotate the previous frame by the shortest rotation between successive travel directions, retaining roll about the tangent. Keep the prior orientation at negligible speed. Use a deterministic fallback for opposite directions. Test both banks, inversion, a vertical apex and a falling bomb. Measure extra roll about the travel axis separately from legitimate pitch change. Target less than 2° of unintended first-frame twist and no 180° flip.

**Contact.** Compare the existing sphere against a short swept capsule fitted to the artwork, including the nose and tail. Keep broad-phase rejection and the current terrain, wave and obstacle checks. Find the earliest contact within the step, compare it with the end-of-life limit, and place the burst at the surface point. Add tests for wing tips, very thin posts, lake edges, an uphill bank, two surfaces in one step and a nearby miss. Aim for at most 5 mm signed surface error on flat ground. Verify both the point and the last visible mesh.

**Compatibility.** First ship orientation independently of collision and range changes. Version any changed contact law. Keep the current [evidence reducer](../../tools/godtest/firework_evidence.py) for old receipts. Teach the new reducer to validate the chosen body shape and contact time from independent samples. Do not weaken the existing trajectory tolerances to make a new model pass.

## Effects and performance

**Run the trail experiment first.** On the M1, switching from Standard to High raised the close-up GPU median more during flight than during the burst, with identical draw counts within each phase. Keep the four bodies and their flight paths fixed. Compare the current trails, smoke alone, flame alone and a version that reduces overlapping coverage. Record both a close view and the normal pilot view. This separates particle density from screen coverage before committing to shader or C++ changes.

| Symptom or risk | Experiment | Decision rule |
| --- | --- | --- |
| Standard smoke separates into visible puffs | Distribute the same puff budget by path distance. Compare a short tapered ribbon near the nozzle with the existing quads. Use history for wind displacement so old puffs do not all jump with the latest gust. | Choose the cheapest treatment that stays continuous in side views without obscuring the model. Check projected spacing and covered pixels. |
| A dark skin disappears against the night sky | Try a short, exposure-limited warm reflection on the tail and a restrained rim on the body. Keep the glow local to the material. | Compare black and bright paints at afternoon, sunset, moonlight and dark night. Reject blown highlights, flashing or extra real-time shadow lights. |
| Multiple trails overlap | Fade by projected area. Keep a stable subset of particles as density changes, with hysteresis at thresholds. Share the existing immutable buffers. | Reduce transparent pixel cost on the slower GPU. Preserve one draw per active trail or burst unless a measured batching win justifies a change. |
| First-use allocations or pipeline stalls | Trace mount, release, first trail, first pop and retirement separately. Record shader compilation, frame time and allocation counts. Prewarm only selected resources when a rack is fitted if the trace warrants it. | Keep the simpler allocation path when no repeatable spike exists. No warm-up or per-frame work for an unequipped aircraft. |
| Salvo sounds collapse into one transient | Keep positional launch and pop cues. Test a short motor tail, surface-specific pops and a single optional confirmation for a grouped salvo. Check the current 60 ms gain grouping with headphones and speakers. | Capture the mixed bus, check peaks and masking against the motor. Keep radio prompts intelligible. No claim about perceived balance from muted runs. |

Run one comparison at a time, alternating order on a free physical machine. Begin with no rack, rack idle, one rocket, four rockets and all six toys. Repeat at Off, Reduced, Standard and High with identical camera input, lighting and launch ticks. Keep the first run separate, then collect at least five warm pairs. Split the windows into pre-shot, launch, airborne, impact and recovery. Keep frame counts and raw tails.

Record CPU time in input, simulation, contact, submission and audio. Record valid GPU time, draw calls, primitives, transparent coverage and live nodes. Report p50, p95, p99, worst frame and missed 16.67 ms deadlines at 60 Hz. Check empty-rack idle and retained resources after 100 restarts. Begin at 1920×1080 on Uranio and a lower-end GPU. Use native panel pixels on Apple Silicon and record the actual viewport, scaling, renderer, thermal state and backend. Repeat the same baseline and candidate on each device.

Proposed initial budgets at 1080p in the pilot view are **0.25 ms p95 added CPU and 0.5 ms p95 added GPU** for the Standard six-toy case relative to an idle fitted rack, with no persistent node or voice growth. Refine them after a full-field baseline. Reject runs with background GPU work, capture overlap or stale timers. Keep the simpler path when a difference is smaller than repeat-to-repeat variation.

## Optional motion model | A short powered phase and a coast

Keep the current arc as the default comparison. Prototype one versioned, cosmetic RC toy model shared by airplanes, helicopters and blimps. First compare a visibly short powered interval followed by coasting against the current instantaneous boost. Then add relative-air drag and drift using the accepted wind sample. Time the flame and audio to the same motor state. Bombs coast from release and can use a distinct, lighter trail. Treat all uncalibrated values as estimates.

- Follow the [native toy-drop example](../../research/native-kernel/src/toy_drop.hpp). Keep a small float64 reference and a portable C++ implementation with fixed storage for six slots, one batch call and no Godot objects in the stepping code. Share the [existing kernel ownership rules](one-engine.md#decision). The airplane remains the installed vehicle. The toy presentation never writes aircraft state.
- Consume accepted 240 Hz ticks exactly once, including catch-up frames. Interpolate the output for drawing. Keep initial conditions, contact decisions, ring history and event IDs consistent through pause, rollback and replay. Use the same sampled paths for body and shader. Replace the hard-coded shader parabola only for the new law.
- Compare native and reference at every tick, run the [numerical checks](../tools/physics.md#numerical-change-checks), halve the integration step offline and check calm symmetry, reversed wind, no propulsion and coasting. Repeat with 20–240 Hz presentation and a deliberate stall. Verify identical aircraft replay hashes with toys enabled and disabled. Preserve the [flight log contract](../FLIGHT-LOGGING.md) and version new event data separately.
- Keep mass, asymmetric loading and recoil outside this pass. Any handling change needs its own aircraft data, pilot assessment and an explicit simulation decision.

## Playable experiments

1. **Confetti rings.** Start with three large ground rings on an empty practice field. Award accuracy bands and a streak for consecutive rings. Give a short landing summary with the miss distance. Compare single shots against an optional staggered display with an explicit remaining count.
2. **Ribbon pass.** Fly a scripted, consenting practice target across the field. Register a harmless ribbon tag or a near miss. Match toy and target motion over the same accepted interval, use a swept broad phase and test the target's own coarse body and wing volumes. Reuse [traffic indexing](../../app/ai/companions/traffic_index.gd) where its contract fits. Resolve the earliest environment or target event once. Ignore the carrier, parked planes as scoring targets, ordinary companions and other players.
3. **Night show.** Tie a brief confetti palette to the chosen skin and group simultaneous hits into one pattern. Use a steady colour-and-shape alternative for reduced flashes. Keep free flight unchanged. Measure replay requests, repeat attempts and whether pilots understood the result.

Start offline. Require target-centre hits, one-metre misses, a crossing between frames, two overlapping targets, terrain occlusion and restart during a pass. Compare the score and event order across render rates. Multiplayer would need a separate opt-in protocol, authoritative results, version negotiation and abuse controls before any player-to-player event.

## Release check

Run the [focused equipment checks](../../app/tests/test_toy_fireworks.gd) and [God Test matrix](../../tools/godtest/README.md#corsair-fireworks) on the Stik and Corsair, then the helicopter and blimp. Check keyboard, gamepad and a physical radio, folding wings, launch locks, depleted racks, pause, crash, refit and paint changes. Add a full suite and backend comparison for shared simulation work. Ship feedback, orientation, experimental motion and practice modes independently so each can be reverted without invalidating older profiles or recordings.
