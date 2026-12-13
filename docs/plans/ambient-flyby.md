# A Blackbird crossing above the Club

**SC-FLYBY · Internal development plan · 12 December 2026**

[Original 6.65 s illustrated pass with sound](../../research/scenery/flyby/Blackbird.mp4) · [Download the interactive study](../../research/scenery/flyby/Flyby-Study.html) · [C++ checks and sources](../research/scenery-investigations/SC-FLYBY-00/README.md) · [Shared delivery order](../SCENERY-PLAN.md#delivery-order)

In the original storyboard, a long black nose appears near the top left. The dark shoulders separate into two nacelles, then the swept tips and twin fins slip past the opposite edge. The field holds quiet for just under a second. A low, compact double thump rolls off toward the hills. The RC model stays under the pilot’s control throughout.

The surprise is the moment between seeing and hearing it. Build an original SR-71-inspired research-aircraft silhouette. Use the real reference dimensions in a fictional low, fast pass chosen for screen legibility. Keep this out of player-facing menus, the handbook, achievements and notifications. Nothing points the camera at it. People can miss it. Keep the implementation named, reviewable and removable.

## Current development flight

Each fresh Blackbird study flight selects one of four straight courses with an independent compass heading. Level crossings can pass north or south of the pilot at 90–155 m above field datum. Climbs and descents cross the northern side at 2–4°, with a midpoint height of 128–136 m. Their endpoints stay between 82 and 182 m. The horizontal offset is 250–370 m. The aircraft flies at 410 m/s (1,476 km/h) and reaches the horizontal midpoint at 12 seconds of accepted flight time. The mesh follows the three-dimensional track and banks up to 21°. The complete 3.2-second segment and its 19 m hull must clear the stock obstacle survey and fit inside the flat 800 m field disk.

The console prints the seed. Use `--ambient-seed=N` to repeat the pass. Seeds below 1,073,741,824 keep the original level routes, including seed 1 at 380 m north and 115 m altitude. Relative to a pilot facing north, seed 30 goes left to right, seed 29 comes forward from behind the left shoulder, and seed 14 crosses diagonally toward the southwest. Seed 1073741869 climbs westward, 2147483769 descends eastward, and 3221225481 crosses eastward behind the pilot.

The Blackbird study accepts simulation ticks throughout the flight. Only the 3.2-second event window needs camera and listener sampling and a native presentation packet. The native worker reuses the pressure deadline for the same listener and sound speed. Clearing the last image lets an audible pressure tail finish.

Low scenery quality keeps the [original 752-triangle mesh](../../app/scenery/ambient/passes_art.gd). Balanced and High scenery quality use the [17,224-triangle Blackbird](../../app/data/scenery/blackbird/detailed.glb). Both span 16.94 m, measure 32.73 m nose to tail and use one opaque draw. The close model has separate tandem glazing, projecting intake cones, folded exhaust petals, corrugated wing panels and flush gear doors. Low retains the original S1b budget. The detailed tier has a 20,000-triangle cap for close views. Its S4 device timing and residency targets remain open. Compare the [Godot model views](../research/scenery-investigations/SC-FLYBY-00/blackbird-models.jpg). Regenerate the GLB with Blender 5.2.2 using `blender -b --factory-startup --python-exit-code 1 -P tools/scenery/blackbird/build.py` from the repository root.

The mesh and paint are original artwork. The proportions follow the [NASA three-view, page 4](https://www.nasa.gov/wp-content/uploads/2021/09/495839main_FS-030_SR-71.pdf#page=4). The surface details follow [Jim Ross's flight photograph](https://www.nasa.gov/image-article/sr-71-blackbird-13/) and the [USAF museum photographs](https://www.nationalmuseum.af.mil/Visit/Museum-Exhibits/Fact-Sheets/Display/Article/198054/lockheed-sr-71a/).

To see and hear it in a development checkout with the matching native stage installed, use the actual flight mixer and the fixed north-facing pilot view.

```sh
"$(app/get-godot.sh)" --path app --resolution 1920x1080 res://main.tscn -- \
  --aircraft=jensen-das-ugly-stik-60 --physics-backend=native --start=runway \
  --weather=calm --sky=clear --time_of_day=noon --ambient-study=blackbird \
  --view=pilot --look_az=0 --look_el=1.203 --look_alt=1.7
```

The stationary pilot hears one pressure cue after the aircraft passes, including a crossing entirely outside the camera view. The arrival time comes from the listener's perpendicular distance to that course and the local sound speed. For level routes at 288.15 K the delay is about 0.44–0.66 s. On sloping routes the listener’s closest point can occur on either side of the horizontal midpoint. The [flight check](../../app/tests/check_blackbird_flight.gd) verifies the native route, nose direction and mixer deadline with `--fixed-fps 30`. Its default is seed 1. After `--`, use `--ambient-seed=N` for another course, `--random-route` for a fresh seed, `--track-stik` for airborne tracking, or `--miss-crossing` for a completely offscreen pass. Automatic encounters still require the S2 and S5 gates. The storyboard, movie and numerical examples below retain the original S0 geometry.

## S0 · Choose the shot

Open the HTML locally and press **Play pass** at low volume. Inspect **Closest view**, **3× crop**, **¼ speed** and **Reverse**. The crop is a review aid. The normal shot stays at the original field of view. Use the movie on a phone. The preview is illustrated and has a dry, synthesized cue. Neither preview establishes appearance or loudness in the simulator.

| S0 field fixture | Proposed first pass |
| --- | --- |
| Place | Bundled [Club](../../app/landscapes/club_field/landscape.gd), [default layout](../../app/data/fields/default.json), stationary pilot at the origin, eye 1.70 m high. Clear daylight, calm atmosphere, normal time. |
| Route | East or west along the runway direction, 1,000 m north of the pilot, 985 m north of the runway center. Height 340 m above field datum. Closest slant 1,055.67 m, elevation 18.69°. |
| Scale | Length 32.73 m, span 16.94 m. Mach 1.60 at 288.15 K gives 544.47 m/s in the still-air study. |
| Framing | [pilot_north](../../app/scenery/postcards.gd) looks just above level. At 1920 × 1080 and vertical 50°, center at (960, 175), nose to tail 37.64 px. Wingtip projection alone is 6.55 px vertically. |
| Beat | Relative to closest approach, the nose enters at −1.563 s, the last nacelle clears at +1.570 s and the first pressure wave arrives at +2.422 s. The **0.852 s gap** follows from this lens, direction, speed and distance. Do not program a fixed gap. |

**S0a · Survey before enabling.** Confirm the full ±12 s path, approximately ±6.53 km east, against terrain, hills, clouds, field bounds, structures and normal RC activity. Distinguish elevation over datum from actual clearance. Require a conservative envelope over the complete route. Where data end, qualify a bounded horizon representation or reject the route. A short stretch of visible sky cannot certify the remaining path.

**S0b · Review the moving image.** Capture the reference, then track the actual stock Ugly Stik at takeoff, midflight and on final. Repeat at 720p, 1080p, 4K and native Retina sizes. A test pilot should recognize a long, twin-nacelle black aircraft at normal speed. In a blind paired check, record wing-low identification and time to reacquire the RC model. Hold on any reproducible impairment. If the silhouette reads as a speck, compare a surveyed 900 m north / 300 m high alternative before changing contrast. Preserve dimensions, speed and camera behavior.

## S1 · Make a single rigid silhouette

**S1a · Native geometry.** Author one original closed mesh in local metres with a tapered forebody, sharp widening chines, thin delta panels, paired long nacelles with dark mouths, tucked cockpit and two inward-canted fins. Preserve the slots between engine tails and the center body. Give the belly a faint cool graphite value and the upper edge a restrained sky reflection. Prioritize the outline over panel lines. No insignia, decals, afterburner glow, trail, shock cone, flash, camera shake, new lights or audio before arrival.

**S1b · Projection.** A single opaque depth-tested material and a single primary draw cover the pass. Start with a prebuilt mesh of at most 1,500 triangles, one vertex-color set and no new texture. Use the [frame conversion](../../app/render/frames.gd) once. With local time in seconds, the center in NED is `(1000, sign × speed × t, −340)`. Use a proper rotation on reversal. Keep real depth. The reference fits the [21 km far plane](../../app/spec.gd) without the airliner’s proxy. Sample the effective final eye and projection once after focus. Preserve camera zoom, lighting, cloud extinction, fog and real occlusion. Apply [N5](ambient-night-lighting.md#n5--prove-isolation-in-raster-and-ray-tracing) to the primary-only layer and both traced caster owners.

**S1c · Motion quality.** At 60 Hz expect 10.44 px of horizontal travel per frame at 1080p in the fixed view. At 30 Hz it is over half a body length. Use accepted local time plus presentation fraction and correct previous transforms. Reset motion history on a cut. Test conventional AA and temporal reconstruction against a high-sample reference. Reject tail ghosts, a disappearing nose or a thick black smear. Inspect the [tracking camera](../../app/render/pilot_camera.gd) at automatic 6° and manual 1°–120°, 4∶3 through 32∶9. Start and end exposure gently over local absolute seconds 10–12 for side-looking cameras. A visible spawn, tunnel-like near pass or unsafe RC overlap blocks that route.

**S1 exit.** In the fixed shot, require center and projected length within one internal pixel of the CPU reference before AA. Test both directions and a wing or ridge in front. A crop can help diagnose aliasing. It cannot pass the recognition review. Capture the first and last visible samples, an occlusion and a missed pass.

## S2 · Schedule a genuinely rare encounter

**S2a · Eligibility.** Start only on a surveyed, standard Club route in real-time live fixed-wing flight, daylight, clear sky, calm preset, stationary pilot view, with the pilot listener and camera domain qualified. Accrue no time for Home, Workshop, replay, capture, holds, manual simulation steps or unqualified weather. Require a stable airborne interval away from takeoff, final, a crash or recovery before reserving. Bind that check to accepted flight state. If the owner lacks a reliable phase signal, keep the autonomous path disabled. Forced studies can use an explicit test clock. Never require a working audio device for the visual.

**S2b · Independent clock.** Propose a uniform **4 to 8 eligible hours** between opportunities, averaging six. Use a separately tagged 64-bit profile key, version and ordinal. Select direction and gap placement on different channels. Initialize a new profile with a random remaining duration using the stationary renewal distribution. For bounds 4 and 8 hours, sample `L = sqrt(16 + 48U)` then `remaining = L × V`, with independent uniforms. Quantize once to positive 240 Hz ticks. After that, use ordinary uniform intervals. Short sessions can accumulate credit. A sighting may be much rarer than the underlying opportunity.

Reuse the profile owner’s ordered writer and failure rules from the [internal night review](ambient-night-lighting.md#n4--internal-art-review), with a separate record. Commit the next deadline before revealing anything. Never write to disk per tick. Fence out stale acknowledgements and corrupt records. Persist elapsed credit on normal saves. A restart, missed flight or camera cut must never replay a spent pass. An unacknowledged reservation stays hidden. Do not couple the random streams of other scenery.

**S2c · Fit an existing traffic gap.** Reuse the [traffic body grant](../SCENERY-PLAN.md#draw-allocation). The [passenger schedule](ambient-airliner.md#2-give-every-flight-its-own-timetable) already reserves its body plus all trailing ice. Its regular passenger aircraft remain silent. The new visitor has one body and zero ice. When the passenger timetable is enabled, examine the actual previous and following reservations in that timetable’s clock. Never infer freedom from a culled body.

For passenger centers `A` and `B`, choose an integral closest-approach second within the inclusive interval below. The 14 seconds on each side include 12 seconds of ownership and two seconds of guard.

```text
lo = max(A + 270 + 14, ceil(current_traffic_time + 14))
hi = B - 180 - 14
```

Use one seeded choice in the first usable remaining gap or the next complete gap. For the tightest full gap, the centers are 240 and 720 seconds, so 524–526 are available. When passenger traffic is absent, use one seeded lead of 14–44 seconds. Bind the result to an absolute accepted tick once. The eligibility clock and traffic timeline can have different origins. Do not add one to the other. Cancel on schedule or generation changes. Never postpone, restart or erase ordinary traffic to make room.

**S2d · Contention.** Reserve a single ID through `[−12,+12)`. Do not start during another short event. If N4 takes precedence during this pass, suppress the visitor, cancel its pending sound and consume the ID. Skip a new meteor during the reservation. Do not resurrect a missed tail. Field conditions and RC readability can veto a pass, but the pilot’s gaze never chooses the path. The shared cap stays `min(8, approved headroom)`. Unknown headroom prevents automatic admission.

## S3 · Let the pressure wave arrive

**S3a · Native calculation.** Use the existing [flight sound speed](../../app/audio/flight_audio.gd) sampled from the accepted atmosphere and the active viewport listener with the existing camera fallback. Require a fixed listener for this first implementation. Resolve closest approach against the listener, independently of the optical eye. If the listener is displaced along the track, its closest-approach time shifts. A changed listener, moving ear, nonuniform wind or invalid atmosphere invalidates this first acoustic model.

For a constant-speed straight line in still air, take `d` as perpendicular distance to the line, `v` as speed, `c` as sound speed and `k = sqrt((v/c)² − 1)`. The first wave is the minimum of emission time plus travel time. The [C++ fixture](../../research/scenery/flyby/FlybyLab.cpp) compares the formula to an independent numerical minimum.

```text
emission relative to listener passage = −d / (v × k)
arrival relative to listener passage  =  d × k / v
```

Require finite inputs and `v > c > 0`. For the bounded Club segment, clamp the tangent emission time to its endpoints and evaluate emission time plus travel time there. This gives the earliest arrival even when warm air puts the unrestricted tangent before entry. The reference tangent occurs at −1.552 s, before the closest point. Using `d/c` from the closest position, triggering at screen exit, or delaying an already delayed clip would each be wrong. The [existing aircraft solver](../../app/audio/soundscape_model.gd) assumes subsonic motion. Keep it unchanged.

**S3b · Arm the pilot listener.** Require 60 continuous accepted ticks with a fixed, live pilot listener on the surveyed, clear, calm route. Looking away still allows the pressure cue to arrive. Check the 59/60 tick boundary, a moved listener, a cut and a crossing entirely outside the view.

**S3c · Deliver once.** Round the analytic arrival up to an accepted tick. Here it is +582 relative to closest approach. Initialize the receipt at the actual arming tick, including negative ticks relative to closest approach. Use the first continuous, committed interval containing the deadline, `(previous, current]`. Compare generation and ID first. A duplicate tick does nothing. Advance once even when muted or denied. Drop late gaps over 12 ticks, discontinuous seeks, invalid restores and pending events after a camera or listener cut. A true pause freezes credit and the pending deadline. A paused manual step through the deadline consumes it silently. On pause during playback stop and retire the short cue. Never restart its attack. A rejected transition leaves the active generation intact. Invalidate on detach, reset, actual rewind and teardown.

**S3d · Give it weight.** Use one original pre-rendered mono clip, with two rounded pressure edges about 78 ms apart and a short low rolling decay. The two edges should fuse into one recognizably different sound from an RC crash, storm or nearby engine. No advance engine sound, subwoofer-only content or delayed echo player. The offline sketch is 1.5 s at 24 kHz, 36,000 signed 16-bit samples and a −15.39 dBFS sample peak. Its spacing and gain are art settings. Review at low volume first, then on laptop speakers and headphones with a running glow engine and a quiet glider.

**S3e · Respect the mixer.** In [main](../../app/main.gd) the normal flight soundscape excludes scripted and capture routes. Use [FlightAudio](../../app/audio/flight_audio.gd) after `update_sound` with the already available listener, sound speed, active session and `soundscape.gain`. Hand over a small tagged due result, never a second scene evaluation. Use one prebound, non-positional player on [`environment_bus()`](../../app/audio/soundscape.gd) for the field-wide pressure arrival. No second distance delay, engine Doppler or attachment to the now distant mesh. Apply the current gain once. Prebind before the event, initialize silent, stop on `buses_releasing` before bus deletion. Fail silent if missing or detached. Recheck a queued start on pause and suppress it synchronously. Respect Game volume, mute, legacy/off and device changes. Never fall back directly to Master or adjust its [limiter](../../app/default_bus_layout.tres).

## S4 · Keep the cost bounded

Keep automatic crossings off on Low. The [Primis UHD 630 comparison](../research/scenery-investigations/SC-FLYBY-00/primis-low.md) measured cold presenter residency and active CPU work above the proposed allowances. Revisit Low after a separate lightweight installation meets those budgets and a complete Club crossing clears the frame-time gate. On [Uranio with an RTX 3060 Ti](../research/scenery-investigations/SC-FLYBY-00/uranio-entry.md), Low/OpenGL reproduced a 643–652 ms first-appearance stall with a fresh profile. High/Vulkan stayed within 17.70 ms throughout all four enabled crossings.

| Owner | Proposed change | Acceptance |
| --- | --- | --- |
| Native scenery | One typed descriptor and one receipt in the [existing host](../SCENERY-PLAN.md#native-boundary). Compute gaps and acoustic deadline once. Use doubles relative to an integral origin. | No per-tick dictionaries, filesystem access, mesh generation, polling for an audio device or new threads. Reuse verified package registration. |
| Scene | Cache one mesh and material on field eligibility. Cull coarse bounds before projecting detailed geometry. Use stable per-view stamps. | Zero extra idle draws, one maximum when visible, no shadow, reflection, magnifier, GI or RT caster contribution. Zero local lighting requests. |
| Audio | Warm the small clip off the frame-critical path. Keep the player stopped until the deadline. One voice for at most 1.5 s. | No idle playback, per-frame PCM synthesis, allocation at onset or extra audio buses. One receipt survives normal culling. |
| QA | Compare control and candidate in the same binary, repeat full overlaps under [the shared protocol](../SCENERY-PLAN.md#qualification-tools). | Proposed incremental targets at 1080p are ≤0.02 ms CPU p95, ≤0.05 ms GPU p95 and ≤0.5 MiB combined new residency. Report the mixer separately. Unresolved measurements stay open. |

## S5 · Order of delivery and sign-off

1. **S0 → S1, visual prototype.** After SC-SKY-01, force one silent crossing in both directions. Review normal speed, slow movement and the actual tracking view. The existing RC aircraft must retain priority. Block on a silhouette that looks like an unidentifiable dot at the approved resolution.
2. **S2, reservation and recovery.** After SC-SKY-02, replay the tightest neighboring airliner gaps, a surviving ice-only interval, zero spare draws, a simultaneous short event and profile-save failures. Include a long run and multiple short sessions. Verify no automatic pass is duplicated or forced into view.
3. **S3, audio separately.** Extend [the live audio fixture](../../app/tests/test_field_audio_flight.gd) and [accepted-clock tests](../../app/tests/test_flight_audio_accepted.gd). Use a dedicated [gameplay probe](../../tools/audio/gameplay_probe.gd) tape that reaches the deadline before its first reset. Dummy verifies lifecycle only. Check one real onset, no early audio, one onset on an offscreen pass and no post-menu burst.
4. **S4, combined evidence.** Run actual 30/60/144 Hz sessions. Log expected tick, accepted dispatch tick, audio block, device latency and recorded onset. Require dispatch in the first eligible frame and explain any residual beyond one frame plus measured output latency and one mix block. Record dry voice, environment, pre-Master and post-limiter peaks with [audio tools](../../tools/audio/README.md). Reject clipping, extra limiter pumping, lost RC cues, a changed replay row or any physics change.
5. **S5, promotion and rollback.** Review Windows RTX 3090, Apple Silicon at native display resolution and a Linux integrated GPU separately. Run raster and available traced lanes. Keep automatic admission off until visual, timing, storage, clearance, mixing and pilot review pass together. A bad route withdraws its reservation and pending cue. Audio failure remains silent. Restore the original traffic timetable unchanged. Gusts, moving listeners, night passes and routes outside the surveyed envelope require separate evidence.
