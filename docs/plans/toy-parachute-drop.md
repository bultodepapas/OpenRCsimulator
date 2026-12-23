# Toy parachutes

**TPD.** Fit a small pod under an airplane, load one to four toy parachutists, and drop them with one key on a pass. Each toy leaves with the airplane's motion, opens, drifts in the field's real wind and stays where it lands, so the pilot can fly back and find it.

**Status, 23 December 2026: plan ready, nothing on `main`.** A playable version exists only on [`feature/toy-parachute-drop`](https://github.com/bultodepapas/OpenRCsimulator/tree/39847e4b1ca1240a1f2e5d65ff63f578c63692dd). It was built on 13 December and `main` has moved about 990 commits since. This page replaces the plan on that branch. [ROADMAP](../../ROADMAP.md) owns priority.

**Start with [TPD-10](#tpd-10--land-the-base-on-main).** It puts the branch's work on `main` with one structural change: the toys follow the flight instead of taking part in its physics step.

[What exists](#what-exists) · [What changes](#what-changes-from-the-old-plan) · [Design](#design) · [Phases](#phases) · [Budgets and checks](#budgets-and-checks) · [Risks](#gaps-and-risks) · [Decisions](#decisions-for-the-owner)

## What exists

| Part | On the branch | Reuse |
| --- | --- | --- |
| Descent law | GDScript, float64, 240 Hz, 1–4 toys | Keep as the reference. The contact search and pause rule change |
| Field queries | Wind, density, dry ground, lake | Rewrite. It refuses any RC circuit |
| Session | A subclass of `FlightSession` that joins the physics commit | Delete |
| Pod seats | Ugly Stick family, Extra 300S, Turbo Lumber, Corsair, P-51D, Vantage Jet | Keep the table and measure it again. Aircraft data changed since |
| Workshop | **Flight setup → Toy parachutes**: count, size, two colors, lights, preview, Test fly. Not saved | Keep |
| Controls | Key **I**, optional controller button | Keep |
| Drawing | Pod with sliding shutters, canopy, lines, figure, landed cloth, glowing lights | Keep and repair in TPD-12 |
| Tests | 11 test scripts | Keep. Rewrite the session and field ones |

The branch also holds the [audit](https://github.com/bultodepapas/OpenRCsimulator/blob/39847e4b1ca1240a1f2e5d65ff63f578c63692dd/docs/research/toy-parachute-2026-12-12.md), the [design studies](https://github.com/bultodepapas/OpenRCsimulator/blob/39847e4b1ca1240a1f2e5d65ff63f578c63692dd/docs/research/toy-parachute-studies-2026-12-12.md) and the [previous plan](https://github.com/bultodepapas/OpenRCsimulator/blob/39847e4b1ca1240a1f2e5d65ff63f578c63692dd/docs/plans/toy-parachute-drop.md). TPD-10a brings the first two over.

**Do not merge the branch directly.** A trial merge gives 14 conflicts. The text conflicts are small; the behavior is the problem:

- **It would not start on default settings.** The branch refuses a field with the RC circuit, and the circuit has been on by default at Club since 21 December.
- **It would be too slow with the circuit.** The branch forces the GDScript airplane physics. Over the circuit that costs [1.8–6.8 ms per tick](native-kernel-roadmap.md#nk-15--club-circuit-terrain), against about 0.2 ms native, and real time allows 4.2 ms.

## What changes from the old plan

| Old plan | Now | Why |
| --- | --- | --- |
| Toys join the airplane's commit and can reject its tick | Toys advance **after** the accepted tick and only read it | Toys never affect the airplane, so they need no veto. A toy fault must not end a flight |
| Derived session class | Stock `FlightSession` with a separate follower | Native admission checks for the exact session script. A subclass puts the whole flight on GDScript |
| Edit the kernel, session or environment for a participant interface | Leave them alone | Those files are part of the native library's identity. An edit drops flights to GDScript until every platform is rebuilt |
| New flight-log format with a command byte and hash per tick | Ordinary log events: load, presses, releases, periodic digests | Toy motion follows from the recorded flight, the weather and the releases |
| Prove first contact or report "unresolved" | Bounded sampling, 2 cm apart, then bisection | A toy that lands a centimetre or two late harms nothing |
| Sweep against moving lake waves | Contact at still water level; the drawn toy rides the waves | Waves are 6 cm at most, and the kernel has no native wave surface |
| Pausing cancels the rest of a batch | Pausing freezes the batch and resuming continues it | One rule and one recorded event fewer |
| Toy load stored inside the saved build, with a downgrade risk still open | A small separate file, keyed by aircraft or build | Saved builds do not change at all, so no version of the app can damage them |
| Lights and sparkles in 22 sub-steps | Glowing lights in TPD-12, one optional real light in TPD-17, no sparkles | The light budget it relied on was replaced by [local lights](local-lights.md) |

## Design

### Ownership

```text
FlightSession (unchanged) ── accepted tick ──► ToyDrop follower ──► law: C++ or GDScript reference
                                                     │
                                                     └──► poses ──► pod, toys, counter, sound
```

- **Follower.** `app/accessories/parachute/toy_drop.gd` connects to `stepped` and `before_step` on `session.sim` and to `session.resetting`, like [ambient_sky.gd](../../app/scenery/ambient_sky.gd). It never writes to the session. With no pod fitted it is not created.
- **Fault rule.** If the law returns an invalid result, the follower retires the toys, writes one diagnostic, shows "Toy drop unavailable" and stops. The flight continues.
- **Backend.** Chosen once when the pod is fitted and never switched in flight. It is separate from the airplane's backend and shown in the log and debug state. Both laws must give identical bits.
- **Mass.** The pod and toys do not change the airplane's mass, balance or drag, and Workshop says so. A carried-load model is a separate project.

**Files this work must not edit**

| Files | Why |
| --- | --- |
| `REFERENCE_SOURCES` in [build.py](../../research/native-kernel/build.py), including `simulation.gd`, `flight_session.gd`, `environment.gd`, `lake_surface.gd`, `scenery_collision.gd` and `aircraft_catalog.gd` | Part of the native library's identity |
| `SOURCE_PATHS_V3` in [presentation_sources.gd](../../app/render/presentation_sources.gd), including `workshop/presentation.gd`, `render/lighting/` files and `exposure.gd` | Their hashes are part of every saved build's identity. An edit makes customized builds stale |
| Anything in `app/physics/`, `app/sim/` or `app/failures/` | Hashed into replay identity. Keep the toy law in `app/accessories/parachute/` |

### One tick

Each accepted tick *k* is handled at two moments:

1. **`stepped(k)`:** advance every toy already outside from *k*−1 to *k*, then resolve contact, opening, folding or leaving the area.
2. **`before_step(k)`:** apply a waiting press. If a toy is due, check clearance and release it at the airplane's state for tick *k*. It first moves at `stepped(k+1)`.

Releases must wait for `before_step`. The session decides some crashes for tick *k* only after `stepped(k)`, at the start of the next step. By `before_step(k)` that decision is final, and the state and air samples are still those of tick *k*.

The turbulence samples for the interval *k*−1 to *k* arrive in the signal's `aux` array and remain valid until the next tick starts. Use that same interval. Later times silently freeze at its end.

**Restart and restore.** A reset emits `resetting`, then `stepped` at tick 0: treat that as a start, not a repeated tick. A restore emits `resetting` and no `stepped`. `resetting` also fires for weather and engine changes, while the weather cannot yet be read. So only mark the weather copy as old there, and rebuild it before the next toy moves.

| Stage | Ticks | Seconds |
| --- | ---: | ---: |
| Hatch opens, then first release | 48 | 0.20 |
| Between toys in a batch | 60 | 0.25 |
| Hatch closes | 48 | 0.20 |
| Packed after release | 36 | 0.15 |
| Canopy fills | 144 | 0.60 |
| Cloth folds after landing | 96 | 0.40 |

**Trace to automate:** four toys, batch request at tick 100, releases at 148, 208, 268 and 328, hatch closed at 376.

**Release point.** With airplane datum `p`, rotation `R`, body velocity `v`, body rate `ω` and outlet arm `r`: position `p + R·r`, velocity `R·(v + ω × r)`. No extra push.

**Clearance.** Release only with no crash, no hull contact, every wheel clear of the ground and the outlet above the surface. If the check fails, the toy stays loaded, the batch ends and the hatch closes.

### Descent

Gravity plus quadratic drag relative to the local air. Drag area grows smoothly from packed to open. Mass is 0.075 kg and open drag coefficient 1.2, both estimates.

| Size | Diameter | Settling speed at sea level |
| --- | ---: | ---: |
| Small | 0.35 m | 3.2 m/s |
| Medium | 0.55 m | 2.1 m/s |
| Large | 0.80 m | 1.4 m/s |

A thermal can lift a toy, which is intended. Rules the old law lacked:

- **Low ground and water.** Spatial weather returns no wind below 0.25 m under the field datum, but the Club lake sits 0.45 m under it and the Kyoto river 1.25 m. Sample the air at the toy's position, never lower than the datum.
- **Leaving the area.** Spatial weather ends at 200 m height and 10 km by default. A toy past the limit fades out and counts as lost. That is a normal ending, not a fault.

### Contact

- **Ground** comes from the composed field, including the circuit's mounds and ramps.
- **Water.** Inside the lake's coverage, the surface is the higher of the ground and the still water level.
- **Search.** Skip when the toy is above a safe local height bound. Otherwise split the tick's path into parts of at most 2 cm, up to 32, and refine the first hit by bisection. That covers 150 m/s. On the circuit's bridge ramps, about 47° at the steepest, a missed crest is under 2 cm deep. Check its side faces too.
- **After landing** the toy stays put and costs no physics, weather or ground queries.
- **Trees, roofs, vehicles and the circuit's bridge** are collision shapes, not ground. Toys pass through them until TPD-16.

### After a crash

A crash pauses the simulation, so toys in the air would hang there while the wreck still moves. Freeze the real toy state at the last accepted tick and let a **display copy** fall with the same law, on the aftermath clock that the [field people](../../app/main.gd) already use, with the last turbulence sample. Never record or save the copy. Discard it on restart. Menus still freeze it.

Detect the crash by reading `session.crash` each frame, because no tick signal announces it.

### Native class

`OpenRCNativeToyDrop` joins the existing kernel library. Its structure follows `OpenRCNativeAmbient`. Its parity checks follow NK-15.

| Call | Purpose |
| --- | --- |
| `configure(config)` | Copy weather, ground, lake, circuit, sizes and release mode. Return a clear error if any input is unsupported |
| `advance(tick, turbulence)` | One tick for all toys outside. Refuse a skipped or repeated tick. Return event flags |
| `press(tick)`, `release(tick, outlet, clear)` | Hatch sequence and releases, called from `before_step` |
| `poses()` | Previous and current poses for drawing |
| `snapshot()`, `restore(bytes)` | Exact state as bytes |

- The follower computes the outlet and clearance in GDScript only on ticks when a toy is due, so the airplane model stays out of the C++ class.
- Reuse the kernel's own headers for [weather](../../research/native-kernel/src/nk_weather_binding.hpp), [ground and lake](../../research/native-kernel/src/nk_terrain.hpp) and [circuit](../../research/native-kernel/src/nk_rc_track.hpp). The lake decoder is private to `nk_kernel.cpp`; move it to a header.
- Call it once per tick. Batch ticks only if measurement shows the call itself matters.
- An older library loads without this class. Check `ClassDB.class_exists` and use the reference.
- Keep the GDScript law complete. The generic macOS package uses reference physics.

## Phases

```text
TPD-10 base ─┬─► TPD-11 native ──► TPD-16 trees and buildings
             ├─► TPD-12 look ────► TPD-17 light and sound (optional)
             ├─► TPD-13 save and controls
             ├─► TPD-14 replay
             └─► TPD-15 fleet
TPD-10 to 15 ──► TPD-18 release
```

Phases 11–15 can run in parallel once TPD-10 lands. Numbers start at 10 so they cannot be confused with the branch's old TPD-01–08 and TPD-N steps.

### TPD-10 · Land the base on `main`

| Step | Work | Done when |
| --- | --- | --- |
| 10a Bring files | New branch from `main`. Copy the branch's own files: law, seats, load, drawing, Workshop panel, tests, research. Leave out its session, plan and lighting-budget files | Files import cleanly. The two research records are indexed |
| 10b Baseline | Record three flights without toys, circuit on: Ugly Stick, P-51D, Vantage Jet | Backend, physics checkpoint digest and tick cost are saved for comparison |
| 10c Follower | Add `toy_drop.gd`. Delete the derived session. Apply the two-moment tick, fault rule and new pause rule. Fix the saved-state byte layout both laws will share. Record the choice in [presentation decisions](../decisions/presentation.md) | The release trace passes on a stock session. No toy leaves on a tick that turns out to be a crash. A weather change and a restart keep toys available. A forced toy fault leaves the flight running |
| 10d Ground and air | Support the circuit, still water, the datum rule and the lost-toy ending | A toy lands on a mound, in the lake, on the bank and on grass. Both spatial and uniform weather pass |
| 10e Connect | Hook up `main.gd`, `app_root.gd`, the Workshop, Test fly, key I, the button and the translations by hand | A default Club flight with the circuit drops four toys while the airplane stays native |

**Phase gate.** The physics checkpoint is byte-identical with and without toys, through a full drop, on the three baseline flights. A flight without a pod creates no toy object.

Notes for 10e:

- `workshop_preview.gd` now rebuilds the model when skin quality changes, so reattach the pod there.
- `trial.gd` builds its record in `_freeze`. Add the load after that, outside the thumbnail path.
- Key **I** is free on airplanes and is flight mode on helicopters. Enable it by vehicle.
- `main.gd` and `app_root.gd` are pinned in the companions' [behavior manifest](../../app/data/ai/companions/behavior-manifest.json). Update their hashes there, then the manifest's own hash in the companion profile. [rebind.py](../../tools/companions/rebind.py) does not do this; it covers physics, session and failure files. On 23 December four pins, these two included, were already out of date on `main`; renew them first so a later refusal can be traced.
- Leave out the Practice row until [decision 1](#decisions-for-the-owner). Without it, `home.gd` needs no change.

### TPD-11 · Native law

| Step | Work | Done when |
| --- | --- | --- |
| 11a Pure header | `toy_drop.hpp` with the law, sequence and contact, no Godot types. Standalone test in the [scenery checks](../../research/scenery/verify.sh) | Address and undefined-behavior sanitizers pass. Analytic falls match the study |
| 11b Binding | The class above, the shared lake decoder and registration | Bad, missing or extra inputs are refused without a crash |
| 11c Parity | A `toy_drop` oracle in the installer's gate list, plus an app test | Bit-identical state and events over all weather types, circuit, lake, every release mode and restore. A deliberate mutant fails |
| 11d Adopt | Follower selects native, with the reference as fallback | Backend is visible. An older library falls back cleanly |
| 11e Cost | Measure native and reference on a real host | Meets the [budgets](#budgets-and-checks) |

Any C++ edit invalidates the library's evidence on every platform, and all existing gates must run again. Finish 11a–11c on one branch and land them together. If timing allows, share the Windows and macOS rebuild that [NK-15](native-kernel-roadmap.md#nk-15--club-circuit-terrain) still needs.

### TPD-12 · Look right in flight

| Step | Work | Done when |
| --- | --- | --- |
| 12a Light level | Use the current [exposure helpers](../LIGHTING.md#exposure-and-tone-curve) for lamps and glowing cloth. The branch's lamps are about 1.7× too bright on Forward+ and Mobile | Matches the aircraft's own lamps at day, dusk and night |
| 12b Draw cost | Merge the figure into one mesh and the closed pod into one. Far toys use one simple mesh. Build everything before the flight and switch visibility | Draw counts meet the budget. No hitch on the first release |
| 12c Ground shadow | Near canopies and figures cast shadows; lines never do | The pilot can judge height near the ground, within budget |
| 12d Camera and effects | Culling bounds cover the full canopy and lines. The pod shows in the [magnifier](camera-views.md) and released toys do not. Toys stay out of traced reflections and never turn ray tracing off | No popping at the screen edge. Ray-traced flights keep their mode |
| 12e Water and crash | Landed toys ride the drawn waves. The display copy keeps falling after a crash | Nothing hangs in the air or sinks under the surface. The saved toy state does not change during the aftermath |
| 12f Review | Capture ticks 100, 148, 184, 213, 256, 300, 328, touchdown and the next pass | Owner accepts day, dusk and night at 1080p on Forward+ and Mobile |

Interpolate poses between ticks for drawing, and reset interpolation on release, restore and restart. Never read shader `TIME`. Compatibility is the frozen legacy renderer: toys must work there, with no extra effort on appearance.

### TPD-13 · Save and controls

| Step | Work | Done when |
| --- | --- | --- |
| 13a Load file | `user://toy_loads.json`: versioned, written safely with a backup, one entry per aircraft or saved build with count, sizes, colors, release mode and lights | Saved builds and profiles do not change by a byte. A damaged or newer file is kept, and toys start empty |
| 13b Follow the build | Copying a build copies its load and deleting it removes the load. Workshop undo and draft recovery include it | One and four toys survive each path. An export says that the toy load is not included |
| 13c Older apps | Open the same user folder in the released v0.1.10, then return | Builds open, fly and save there as before, and the load is still present afterwards |
| 13d Flying it | Fly a stock airplane or saved build from the Hangar with its load. Resolve the seat again at launch | If the pod no longer fits, the airplane flies without it, the player sees why and the load is kept |
| 13e Controls | Do not store an unassigned toy button. Add a radio switch channel | Profiles that never use toys stay readable by v0.1.10. A switch that starts on does not release a toy |

**Why not inside the saved build.** The build store refuses unknown fields and an older app then falls back to the previous revision. The appearance profile does protect newer versions, but its code is one of the pinned files above, so adding a version would make existing customized builds stale.

13e matters. New radio profiles list every known action, even unassigned ones, and an older app rejects the whole controller file when it meets an action it does not know. An unknown radio channel is ignored, so the switch is the safer choice of the two. It must see a valid "off" before its first "on", and again after a pause or reconnect.

### TPD-14 · Replay and saved state

| Step | Work | Done when |
| --- | --- | --- |
| 14a Events | Write `toy_config` when recording starts, `toy_press` when a press is accepted, `toy_release` when a toy actually leaves, `toy_stop` when clearance ends a batch, and `toy_digest` every 240 ticks and at each release and landing | A drop recorded from mid-air starts with toys already outside |
| 14b Replay check | The [flight-log tool](../FLIGHT-LOGGING.md) indexes toy events by tick, loads the follower only when `toy_config` exists, applies the recorded releases and compares digests | A toy mismatch is reported apart from an airplane mismatch. Old logs give the same results as today |
| 14c Checkpoint | Wrap toy state around the physics checkpoint, like the water and accident data in `main.gd`. Load it after the session restore | Restoring mid-opening continues bit-identically |
| 14d Rewind | Debug rewind keeps no toy data. Return to a full pod | No old toys or sounds remain after a rewind |

- **Record actual releases, not only presses.** Replay steps the simulation without the session's crash checks, so it cannot repeat the clearance decision.
- **Digests are periodic because the log can close itself** on a fault, a reset or its size limit, before the follower could add a last event.
- **Write through the log's existing `_event`.** Adding a public method to `flight_log.gd` would change replay identity; do it when another edit there is already due.

Store state as encoded bytes. Decimal text does not return the same number in this engine ([learning](../LEARNINGS.md)). The config event carries the law revision, so a later law change is reported and not mistaken for a broken flight.

### TPD-15 · Fleet

| Step | Work | Done when |
| --- | --- | --- |
| 15a Measure again | Check every existing seat against current models, wheels, propellers and retracting gear | Each seat has a measured clearance, with gear up, down and moving |
| 15b New aircraft | Mega Stick, its five variants and Big Gasser | A seat, or a written reason why not |
| 15c Refusals | Extra 300 EP and Twin Porter lack ground clearance; MoonRunner X99 lands on its belly | The Workshop explains the refusal. Imported and Creator aircraft stay refused |
| 15d Scale | Minimum airframe scale per seat | Limits are tested on both sides |

Declare seats the way [AE-12b](aircraft-editor.md) plans for mounts: versioned and tied to the model's source. Do not guess a seat from a bounding box.

### TPD-16 · Trees, buildings and other fields

| Step | Work | Done when |
| --- | --- | --- |
| 16a Shapes | Copy the frozen collision shapes into the native class once and sweep a small sphere. The [camera check](../../app/render/camera/camera_collision.gd) is the model | Same first hit in both laws. Broken scenery is ignored. A toy released inside a shape has a defined result |
| 16b Behavior | Settle on roofs and other tops. Slide down walls and trunks. Catch in tree crowns | Reviewed on screen. Crown shapes are loose boxes, so shrink them before a toy may hang there |
| 16c Fields | Green paradise, Kyoto with its river, and Phoenix fields | A drop passes on each field, or the Workshop says it is unsupported there |
| 16d Companions | Drop with AI airplanes flying | Neither flight changes |

### TPD-17 · Light and sound (optional)

| Step | Work | Done when |
| --- | --- | --- |
| 17a One real light | The lowest visible lantern may light the ground. Add it to the [lamp table](../LIGHTING.md#add-or-change-a-lamp) with lower priority than any aircraft light | No aircraft light is lost. Zero cost when off |
| 17b Sound | A short fabric rustle near the pilot, and the hatch | Clear under engine sound. Silent on pause, restore and replay |

### TPD-18 · Release

| Step | Work | Done when |
| --- | --- | --- |
| 18a Long session | Repeated drop, restart, aircraft and field change, return to Home | No growing memory, stale toys or leftover connections |
| 18b Hosts | Linux, Windows and macOS packages on real graphics hardware ([hosts](../tools/test-hosts.md)) | Each package shows its actual backend and meets its budget |
| 18c People | Real radio, gamepad and keyboard. Nine languages, large text, screen reader | A pilot who has not seen it can drop a toy and find it |
| 18d Documents | [Workshop guide](../AIRCRAFT-WORKSHOP.md), controls, limits and release notes | Marked experimental until 16b and 18c pass |

The first public version needs phases 10–15 and 18. Phases 16 and 17 can follow.

## Budgets and checks

| Item | Limit |
| --- | --- |
| No pod fitted | No toy object, signal, query or draw |
| Four toys airborne, native | p95 ≤ 25 µs per tick, including the call from GDScript |
| Four toys airborne, reference | p95 ≤ 100 µs per tick. Never measured; if it fails, report it before changing the limit |
| All landed | No physics, weather or ground queries |
| Four toys and pod visible, 1080p | Frame p95 +0.15 ms at most, out of the [+0.5 ms allowed for all new visuals](global-performance-visual-quality.md) |
| Draw calls | Pod ≤ 4, near toy ≤ 4, far toy 1 |

| Check | What it proves |
| --- | --- |
| Airplane checkpoint with and without toys | Toys never affect the flight |
| Release trace, batch and single | Timing, count and order |
| Outlet with yaw, bank and roll rate, both signs | Inherited motion is right |
| Settling speed and equal drift for all sizes in uniform wind | Drag is right and wind is added once |
| Mound, ramp, slope, bank, lake, low pass before opening | Contact and early landing |
| Above 200 m, outside the area, calm, gusts, thermals, moving wind bands | Every weather path has a defined result |
| Restart, crash, crash restart, restore, weather change, field change | No old state survives, and toys stay available |
| Restore mid-opening and compare with an uninterrupted run | Saved state is complete |

Use the [checked runner](../tools/shared.md#one-godot-script) for each script. Benchmarks need a host to themselves and never run on the development VM.

**Evidence for this plan, 23 December 2026.** A throwaway C++ port of the branch's law, built on the kernel's weather and ground headers, reproduced the study's still-air errors (1.9, 3.0 and 4.4 mm after 30 s for small, medium and large) and added turbulence once. Four toys in heavy synthetic weather took about 9 µs per tick at the median on a busy VM. That excludes the call from GDScript, the contact search and drawing. The merge result, file ownership and interfaces above come from reading the code at `2ce499a83`, including an independent review that changed the save, crash and replay design. No Godot test was run, and the branch's tests were not run against current `main`.

## Gaps and risks

| Gap or risk | Plan | Step |
| --- | --- | --- |
| Editing a mirrored file silently slows every flight | Do not touch the list above. Check the reported backend in the phase gate | 10 |
| The library must be rebuilt on three platforms | One landing, shared with NK-15 if possible | 11 |
| Two laws drift apart | Bit-exact gate on every library build | 11c |
| Weather format gains fields | `configure` refuses unknown input and the follower uses the reference | 11b |
| Older app damages builds or the controller file | Builds unchanged; unassigned button not stored; tested in v0.1.10 | 13 |
| A shared build arrives without its toys | Accepted for the first version and stated in the export | 13b |
| Toys fall through trees and roofs in the first version | Stated in the guide and fixed in 16 | 16 |
| Collision shapes are looser than what is drawn | Shrink crowns and review on screen | 16b |
| Toy light takes an aircraft's light | Lowest priority, one light at most | 17a |
| Mass, drag and opening time are estimates | Labelled as such. A filmed drop of a real toy would settle them | open |

**Out of scope:** effect on the airplane's handling, other vehicle families, drops by AI pilots, cloth simulation, toys hitting each other or the airplane, scoring, imported aircraft, rescue parachutes.

## Decisions for the owner

Work can start with the recommended answers.

1. **A Practice entry?** The branch has one, but the [menu rules](menu-redesign.md#7-screen-flows-and-behavior) limit Practice to three kinds of training. *Recommended:* start in the Workshop only and revisit in TPD-18.
2. **Release before toys can land in trees?** *Recommended:* yes, marked experimental.
3. **Leave the toy load out of exported builds?** *Recommended:* yes. Including it means changing the build format, which can come later if players ask.
4. **Keep the toys weightless for the airplane?** *Recommended:* yes. Four toys weigh about 0.3 kg, and doing this properly touches trim, balance and every power system.

## Old step names

| On the branch | Here |
| --- | --- |
| TPD-01, 03a–d, 06a, 06b, 06d | 10 |
| TPD-02a, 02c, 02d | 10e, 13 |
| TPD-02b, 07a | 15 |
| TPD-03e | 10e, 13e |
| TPD-04 | 11 |
| TPD-05, TPD-N01–N04 | 12, 17a |
| TPD-06c, N06 | 14 |
| TPD-07b–d, 08, N07, N08 | 16d, 18 |
| TPD-N05 sparkles | Dropped |
