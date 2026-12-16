# GOD TEST close passes, vehicle maneuvers and shadow checks

**GOD-15 · In progress · 16 December 2026**

Performance tooling owns the scenarios, observations and reports. The [runtime owners](../TRACKS.md) keep their controls, physics, camera mounts and renderers. [Roadmap](../../ROADMAP.md) · [Benchmark contract](god-test.md) · [Commands available today](../../tools/godtest/README.md)

## What the first run should show

The stock Ugly Stik rolls east along Club Field, lifts off, banks right and comes back over the club. A wide shot establishes the pavilion and trees before the aircraft crosses from left to right. A closer shot holds long enough to see the moving control surfaces and landing gear. The aircraft levels out nearby and the run returns Home. A user can tell **where it flew, what was visible and what the pilot had to do** from one short report.

Make this the recommended rendered introduction once it passes review. The [tool guide](../../tools/godtest/README.md#commands) lists implemented options. Remaining names and targets below are proposals. Keep the existing `quick`, `ugly-club-short`, `graphics-standard`, `performance-tour` and versioned rosters reproducible. The [long scenic tour](god-test.md#4a-planned-scenic-and-crash-tour) still requires the distant farmhouse, laps, menus and incident. A short pass earns only the gates it actually crosses.

### Initial implementation

The optional Stik route starts the turn at 110 m east of the pavilion and uses one continuous intercept. A fixed elevated look keeps the aircraft and roof in the frame. Draw samples and image hashes support review. Pixel-level visibility, swept obstacle margins, repeatability and pilot acceptance remain open. The Bisonte profiles use the south tabletop and the eastern bend. The blimp makes one local turn and returns toward the station. The offline shadow reader reuses fixed-tape pair admission. Live viewer capture, buffered data and in-game shadow comparisons remain with their owners.

### Why the aircraft can disappear into the distance

Source inspection at `a10ef84bb` identifies several ways to finish a scenario without seeing detail. A specific reported flight would need its own trace.

- In the [catalog](../../tools/godtest/catalog.py), `smoke`, `porter-pass` and `mustang-pass` start airborne and stabilize. [The pilot](../../research/performance/godtest/pilot.gd) holds the entry heading in `recover`. The short club route already turns toward a flag, but `right_circuit` centers its orbit relative to the aircraft at entry and counts heading rotation. Neither guarantees a return past the pilot.
- The [runway circuit](../../research/performance/godtest/runway_circuit.gd) measures clockwise progress around the runway. Its nominal radius starts at 120 m and grows with speed. The standard route also deliberately visits a farmhouse about 673 m from the pilot.
- The [driver](../../app/debug/godtest_driver.gd) disables auto-zoom and selects one initial view. Using the [projection formula](../../app/render/pilot_camera.gd), a [1.524 m span](../../app/data/aircraft/jensen_ugly_stik_60.json) face-on at 120 m and [50° vertical FOV](../../app/spec.gd) covers about **15 pixels** at 1080p. At 40 m it covers about 44. These are geometric estimates. Getting closer and framing the detail are both necessary.
- The [activity pilot](../../research/performance/godtest/activity_pilot.gd) commands zero steering, brakes after sustained motion and keeps the blimp on its initial heading. The [existing activity results](../research/god-test/2026-12-11-broad-baseline.md) give useful controls for straight travel and hover.

## First delivery · GOD-15a–c

### GOD-15a · Observe the current pilots first

Run `smoke`, `ugly-club-short` and `runway-menus` on the same stock installation. Measure time to first readable view, maximum horizontal range from the pilot, longest continuous time outside the local area, closest slant range, height above terrain (AGL), and visible seconds per minute. Separate startup, active simulation, pause and shutdown. Publish the route on a north-up plot with the pilot, runway, club, camera changes and first missed gate. Keep the same observer for the new route.

Add a versioned profile beside the existing pilots. Resolve [field](../../app/data/fields/default.json) and [scenery](../../app/data/scenery/default.json) IDs, accepted start, vehicle, backend, supported controls, limits, seed and required views before motion. Freeze the resolved values and hashes. Reject missing geometry or an infeasible route with the specific constraint. Keep guidance independent of camera position and frame rate.

### GOD-15b · Fly a bounded return

Use the existing 60 Hz fixed-wing pilot and normal keyboard path over the 240 Hz simulation. Start in calm daylight, clear sky, one continuous pass. Use the accepted departure course to build local forward and right axes. Resolve the following gates again for each field revision.

| Leg | Pilot action | Independent completion evidence |
| --- | --- | --- |
| Departure | Ramp throttle, hold runway heading, rotate and climb | Initial wheel support, sustained separation, positive climb, speed and obstacle clearance |
| Right turn | Lead the turn after clearance. Aim for a tangent to the return leg | Positive unwrapped course change and rightward displacement in the departure frame. Reject a left turn ending on the same heading |
| Club return | For today's eastbound start, turn south then west. Cross the pavilion footprint with clearance, then exit past its west side | Ordered entry, overhead and exit crossings from accepted segments. Record closest approach to the roof, trees and pilot. A nearby pass alone misses the overhead gate |
| Recovery | Level the wings, stabilize speed and end locally | Sustained stable flight within bounds, no contact, clean release of controls and Home return |

The runway center and pavilion are only 37 m apart north to south. A semicircle joining their centerlines would demand an 18.5 m radius. At an illustrative 15 m/s and 25° bank, a level coordinated turn needs about 49 m (`v² / (g tan bank)`). **Allow a wider right turn and a shallow correcting leg** to intercept the westbound line. Use measured airspeed, wind, roll response and control margin to predict the exit. Check the swept airframe against terrain and [installed obstacle proxies](../../app/scenery/collision_world.gd). Keep visual landmarks and contact geometry distinct. Never force a tight circle by slowing below the admitted speed.

Keep the turn and interception inside one continuous controller. Advance legs on accepted ticks, since the driver polls completion once per rendered frame. Set independent wall deadlines.

Start calibration with 30–60 m AGL on return, a 150 m turn-back trigger, a 220 m outer limit from the pilot and a 60 s simulation budget to cross the club. Trigger earlier if predicted rollout would exceed the limit. Allow one bounded re-intercept inside the envelope. Record the first miss even if recovered. On a hard breach, loss of control or deadline, end the attempt, release inputs and preserve evidence. No warp, physics edits or hidden retries. Freeze final limits per installation before confirmation on held-out conditions. Try the electric Stik next. Give Avanti and Corsair their own energy and space checks. Retain airborne-only admission until each ground start qualifies.

### GOD-15c · Prove what the viewer saw

Use the following sequence. Preflight the shot geometry. From an eye at 1.7 m, the aircraft directly above the pavilion 22 m away at 30–60 m AGL would be roughly 52–69° above the horizon on level ground. The fixed [landscape view](../../app/render/pilot_camera.gd) spans 50° vertically. Give the landmarks and overhead crossing separate windows in the same flight.

1. **Context.** Show the pavilion and `shade-trees` as the aircraft approaches. Score each landmark. Tilt up before the crossing and let the camera settle.
2. **Direction.** At the pilot station facing south, west is screen right. Lock the [rig's landscape look](../../app/render/camera/camera_rig.gd) for a labeled diagnostic shot. Require the aircraft to move from the left third through center into the right third in the same continuous view. Record camera basis, clipping, visible fractions and dwell. The tracking pilot view centers its target. Score its direction against a fixed reference separately from actual screen motion.
3. **Aircraft detail.** Clear the fixed look override before switching. It takes precedence over the selected view. Try the [fly-by view](../../app/render/camera/flyby_view.gd) on the westbound exit. Its nominal framing targets 12% of image height, so try 1.5× zoom first and verify the effective result. Start with a visible silhouette long axis of at least 15% of drawable height (162 px at 1080p), at least 80% unoccluded and no edge clipping for 2 continuous active seconds. Retain a side or three-quarter view. Review hinge motion, gear and livery at actual output size. A bounding box alone cannot prove readable detail.
4. **Recovery.** Return to pilot view with the product zoom law selected explicitly. Record reacquisition time, longest disappearance and FOV changes. Verify the actual pose after each transition and restore view overrides on every exit. Keep an unzoomed control. A close camera cannot excuse a range breach.

Join each drawn sample to the contributing simulation ticks, interpolated pose, view, projection, drawable and internal pixels. Require distinct draws and bounded gaps. Pauses, repeated images and cuts cannot accumulate dwell. Use projection for screening, then verify occlusion and detail with synchronized masks or reviewed rendered sequences. Calibrate landmark pixel floors, sample gaps and dwell before promotion. Missing evidence stays unverified. Headless checks can establish the trajectory only. Keep captures separate from timed runs under the [observer rules](god-test.md#10-comparisons-and-observer-cost).

## Dynamic activities · GOD-15d

Share the gate order, timestamps, deadlines and report format. Keep each controller in its [activity](../../research/performance/godtest/activity_pilot.gd) or [rotor](../../research/performance/godtest/rotor_pilot.gd) adapter. Extend the catalog, driver and [activity reducer](../../tools/godtest/activity_evidence.py) together. Preserve the existing straight runs. Use generous corridors and score cross-track error as a measurement. Missing a mandatory maneuver, leaving the outer area or losing control still matters.

| Proposed case in delivery order | What to drive or fly | What would distinguish success from apparent motion |
| --- | --- | --- |
| Bisonte corner, then Nitro | Adapt the [bank driving fixture](../../app/tests/test_rcv_airfield_track.gd) to the [installed track](../../app/data/ground_vehicle/airfield_track.json). Admit its north start (`track_rollers`) explicitly to isolate the bend before combining it with the south ramp. Look ahead, ease throttle before turn-in, accelerate out and brake | Cross entry, apex region and exit in order with steering and signed ground-track change. Report slip, wheel loads where available, lane excursion, braking distance and sustained stop ≤0.30 m/s. Reject spinning in place |
| Controlled jump | Align with the tabletop, accelerate, release on separation, settle, handle the step-up and enter the bend if stable | Require all tires and hull clear, air time, pitch, landing location, impact speed, bounce count and upright support. Start Bisonte calibration from the same fixture’s 4.55 m/s target at `track_start`. Tune Nitro independently |
| Full throttle ramp | Separate stress case. From an aligned approach command 100% through the ramp lip, release in flight, then attempt recovery, curve and stop | Log requested and applied throttle, duration, launch speed, overshoot, damage and missed downstream gates. The fixture warns that full throttle overshoots the short tabletop. Keep the outcome even on rollover. Never count a crash as a successful corner |
| 5 m blimp | Calm airborne release, approach the pavilion, climb gently, make a broad turn, pass broadside, counter-steer and slow near the starting area | Use leg-relative progress instead of initial-heading displacement. Check clearance including the envelope, signed turn, side drift, yaw overshoot, return distance and settled speed. Add crosswind only after weather support and calm calibration |
| ION R5, then X-Cell | Keep the pad takeoff and hover as prerequisites. Translate out, turn around an offset gate, return and hold. Add a figure eight and landing after individual qualification | Measure translation, altitude loss in turn, braking overshoot, return drift, time to settle and support on landing. Keep arming, governor and recovery rules per vehicle |

Use accepted tick events for short contacts. The driver's roughly 100 ms wall-clock trajectory sampling can miss an entire 80 ms hop. Reduce contiguous intervals and extrema online, retain a bounded sample ring around transitions and verify counts offline. A gap across liftoff or touchdown invalidates that claim.

## Views and player actions · GOD-15e

Extend one workload with a view sequence keyed to physical gates and minimum dwell. Keep a fixed-view override for comparisons. Validate combinations in Python and again against the prepared activity. Drive normal selection actions, then record requested, selected and actually drawn view, mount, zoom, FOV, first stable draw and restoration after pause. A refused required view fails preflight or coverage. An optional view gets an explicit skip reason.

| Family | Current GOD TEST selection | Extend and verify against the product |
| --- | --- | --- |
| Plane | Pilot, chase, flyby, orbit, closeup | [Mounted FPV](../../app/render/camera/fpv_stock_mounts.gd) on eligible models. Use chase on the bank, flyby on return, orbit or closeup for inspection and FPV on a second run |
| Helicopter | Pilot | Exercise the [stock FPV fixture](../../app/tests/test_helicopter_fpv.gd) and the views actually offered by the rig |
| Drone | FPV, pilot | Add [chase](../../app/vehicles/multirotor/multirotor_camera.gd), switch FPV → pilot → FPV and confirm recovery |
| Cars | Chase, pilot, orbit | Add [track overview and bumper FPV](../../app/vehicles/ground/ground_camera.gd) when available. [The menu](../../app/vehicles/ground/ground_scene.gd) can show orbit while FPV is selected. Verify the lens after Continue |
| Airship | Chase, pilot, orbit | Resolve [hull FPV and rig choices](../../app/vehicles/airship/airship_scene.gd) on the installed visual |

Score FPV on valid orientation, horizon response, near clipping, visible route markers, look limits and recentering. Exclude it from external silhouette statistics. Add a capability inventory for zoom/reset, HUD, pause/Continue, controls, settings Keep/Revert, lighting, weather reload, recording, restart and Home. For each supported action require before/after state, visible response when applicable and input ownership on return. Give interruptions their own cases. A reset ends the continuous attempt. Track uncovered actions by family in the report.

## Shadow evaluation · GOD-15f

Keep evidence from the simulator and the standalone viewer separate. [God Test shadow pairs](../../tools/godtest/README.md#compare-in-game-shadows) already control the six simulator settings and record phase-end installations. The [first moving screen](../research/god-test/2026-12-16-shadowcore.md) leaves visible coverage and adaptive trajectory equivalence open.

Extend the report to distinguish exploratory transitions from same-host qualification. Test matched, different and missing host or boot identities. Require the [ShadowCore comparison evidence](shadows.md#compare-the-right-things) before reporting an advantage.

| Source | First useful experiment | Required evidence |
| --- | --- | --- |
| [In-game ShadowCore](shadows.md#qualification-protocol) | Compare with Automatic and Godot Native separately at low sun on Stik departure and the Bisonte ramp. Use Off and Projected as diagnostic controls | Record effective technique, fallback, renderer, light, range, filter, cloud state and active layers. Prove contact, separation, self-shadow and distance fade on matched drawn views |
| [Standalone C++ viewer](native-shadows/README.md) | Import validated Stik hard/Off pairs and procedural shelter hard/2×2 PCF pairs using the [existing tools](../../tools/shadows/README.md#native-pair-admission). Later schedule the owning collectors with separate run IDs | Require producer, build, tape, backend, camera and pair identity. Keep shelter, apron, offscreen and displayed flight distinct. The viewer currently flies one Stik over a flat runway. Club scenery and other vehicles depend on the native work packages |

Bookmark wheel contact, first separation, bank reversal, closest pass and recontact where present. For each supported receiver show a synchronized crop, reference mask, missing and excess pixels, signed contact gap and longest dropout. A hard/Off image difference only localizes the effect. Use independent references for correctness. Add moving split crossings in both directions, an off-camera caster, paused sun edits and [direct-light isolation](native-shadows/lighting.md#one-direct-light-evaluation) as capabilities land. Hold exposure and sky fixed when isolating a blocker.

Apply the [viewer pair rules](native-shadows/qualification.md#pair-admission) to standalone results. Match lab presentation indices, poses and cameras, or live events and intervals. Reject substitutions and divergent comparisons. Separate capture from timing, use A/A noise and alternating order, and report paired frame tails, GPU cost when available and simulation pace. Never infer viewer coverage from the Godot Native setting or a native physics backend. Integration of the standalone presenter belongs to [package 5](native-shadows/work-packages.md#product-integration-measurement-and-rollout).

## Agent workflow and defaults · GOD-15g

Proposed interface after catalog, driver and report support land. Publish runnable commands only in the [tool guide](../../tools/godtest/README.md) and update the [agent skill](../../.agents/skills/openrc-godtest/SKILL.md) together.

| User intent | Proposed selection | Default cost boundary |
| --- | --- | --- |
| See a flight | `godtest run stik-club --captures` | One calm, seeded, daytime runway flight. Pilot departure, club view, fixed crossing, flyby detail, pilot recovery. Brief report and key images |
| Check several families | `godtest showcase` | Stik, Bisonte jump and bend, blimp return, drone FPV translation, helicopter return. Expand only qualified profiles. Print omissions |
| Isolate a problem | `--phase`, `--camera`, `--seed`, plus proposed `--views`, `--evidence` and `--budget-s` | Include physical prerequisites. Reject conflicting view choices and insufficient budgets before launch. Full throttle, adverse weather and repeated laps require explicit selection |
| Investigate shadows | `godtest shadows` with explicit source and retained pair directory | Read-only first. Refuse unsupported comparisons. New collection requires an explicit workload |

Extend `list`, `--dry-run`, `progress.json`, `summary.json`, `report --brief` and `diagnose` in place. Version new fields and preserve [GOD-14 semantics](god-test-robustness.md). Report execution, data integrity, maneuver, visual and performance outcomes separately. Old reports have unknown coverage for new gates. Keep the existing exit codes and make required missing coverage visible in the suite verdict.

For example, a synthetic result with a good overflight and a short detail shot should let an agent choose the camera investigation immediately.

```text
stik-club    route=pass    visual=fail    performance=not_qualified
first_miss   detail.visible_s    observed=0.8    required=2.0    tick=8640
evidence     view=flyby    reason=edge_clipping    frame=detail-003
```

Offer three evidence levels. Keep only counters and gate records for timing, a bounded sequence around required gates for visual review, and extra traces on explicit diagnosis. Start the review preset with six summary images and one short sequence per required visual gate. Estimate the byte ceiling before admission. If evidence is incomplete, retain the reason and skip the affected claim. Reduce reports offline from retained data before spending another flight.

### Twelve additional improvements

| Priority | Improvement | Observable result |
| --- | --- | --- |
| First | 1. Explain eligibility | A machine-readable list distinguishes installed, selectable, calibrated and verified combinations, with the first blocking reason |
| First | 2. Predict course fit | Dry-run shows turn radius, projected furthest point, available stopping room and estimated wall/storage cost before copying or launching |
| First | 3. Locate the first divergence | Brief and JSON name the first missed gate, expected and observed values, units, tick, evidence path and a reproducible command using a fresh output directory |
| First | 4. Measure pilot effort | Compare time at control limits, correction reversals and energy loss against the straight control. Flag an apparently successful pass rescued by excessive correction |
| Next | 5. Produce a contact sheet | Link a few event thumbnails to the route plot and full-resolution originals. Include the worst visibility interval alongside the best view |
| Next | 6. Separate framing from distance | Pair the same route with fixed zoom and product zoom. Show whether the vehicle went far away, was hidden, was clipped or was too small |
| Next | 7. Check camera independence | Compare accepted inputs and state hashes at matching ticks across view changes. Report the first difference, including input focus changes |
| Next | 8. Retain a short incident window | Flush bounded pre/post-event telemetry on the first miss, damage transition or hitch. Report truncation and remaining storage |
| Next | 9. Select the smallest useful rerun | Recommend only affected cases and prerequisites from the saved manifest. Keep original failures and mark reduced coverage |
| Later | 10. Check left/right asymmetry | Pair mirrored steering or turn requests in matched open terrain. Report unequal radii, stopping paths and wind bias without assuming a symmetric model |
| Later | 11. Find the failure boundary | Sweep a bounded set of entry speeds or winds offline. Keep the nearest passing and failing inputs and separate calibration from confirmation seeds |
| Later | 12. Detect lost coverage | Diff capability and gate inventories by revision. Flag removed views, newly skipped cases and unexercised actions even when every remaining case passes |

## Rollout and acceptance · GOD-15h

1. **First reviewable slice.** Deliver 15a, then 15b and 15c on the Stik. Include items 1–4 for this case. Show old and new traces, a real rightward crossing and a detail sequence. Require three consecutive complete runs on a frozen profile plus a held-out case. Keep all attempts. Review the frames at target size and publish the recommendation with its limits. Track pilot acceptance separately.
2. **Expand independently.** Bring in 15d one activity at a time. Share the view scheduler from 15c with 15e. Start the read-only 15f import independently. Add 15g options only with validated end-to-end cases. Measure cold/warm wall time, snapshot reuse, bytes, observer time and useful gates per minute. Reuse the verified snapshot, isolate profiles, cap capture counts and avoid per-tick file writes. Disable optional observers entirely in timing controls. Publish deltas against 15a with equal observer settings.
3. **Try to fool each check.** Cover wrong-way turns, straight escapes, camera pans over stationary models, invisible landmarks, teleports, stale frames, false airborne flags, a clipped FPV mount, damage before the ramp, duplicate phase records, missing native pair arms and fallback renderers. Exercise cancellation and Home cleanup. Use [existing fixtures](../../tools/godtest/README.md#verification), disposable evidence copies and checked scripts. Compare original manifests and old report reductions before rollout.
4. **Qualify each claim.** Run the [required checks](../tools/shared.md#verification-scope) and admitted rendered sessions at 1920×1080 first, native output on Apple Silicon Retina. Record actual backend, device, output, drawable and internal resolution. Check [replay](../FLIGHT-LOGGING.md) where supported. Preserve the ordinary tours as controls. Software coverage, measured realism, pilot approval and target-device performance each require their own evidence. Roll back the recommendation by selecting the previous profile without rewriting retained results.
