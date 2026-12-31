# Toy parachutes

**TPD.** Fit a small pod under an airplane, load one to twelve toy parachutists, and drop them with one key on a pass. Each toy leaves with the airplane's motion, opens and drifts in the field's real wind. It may land on the grass, float on the lake, sit on a roof or hang in a tree, and it stays there so the pilot can fly back and find it.

**Status, 23 December 2026: built on `main`. The current version is checked on Linux and Windows. On macOS its tests pass with the GDScript physics; the native library was only checked for an earlier version. It stays experimental until a pilot approves it.** [How to use it, and where the code is](../TOY-PARACHUTES.md). [ROADMAP](../../ROADMAP.md) owns priority. The [first version](https://github.com/bultodepapas/OpenRCsimulator/tree/39847e4b1ca1240a1f2e5d65ff63f578c63692dd) on `feature/toy-parachute-drop` is history: never merge it.

| Phase | State | Still open |
| --- | --- | --- |
| 10 Base | Done | |
| 11 Native law | Done. Revision 3, with up to twelve toys and six sizes, passes every library gate on Linux and Windows. macOS passed with revision 2 | Check the macOS library. A machine that still has a library from before revision 3 flies on the slower GDScript physics until it is rebuilt |
| 12 Models | Done. Two full builds give the same game files | |
| 13 Drawing | Done. Day, sunset and night looked at on an RTX 3090, day also on an M1 before the night lights changed | Owner's approval of the look |
| 14 Home and saving | Done. v0.1.10 opens, edits and saves the same files without harming them | |
| 15 Logs and replay | Done | |
| 16 Fleet | Done: 17 airplanes have a pod, 3 refuse with a reason | |
| 17 Trees, roofs, water | Done on all fields. AI companions fly bit-identically with toys around | Review in a real flight |
| 18 Realism | Done: off changes nothing; on, the airplane stays native and matches a heavier one within 0.13% | The owner's feel |
| 19 Light and sound | Night lights done and looked at on an RTX 3090 with High, Mobile and Compatibility, and with the beacons in a real flight on an RTX 3060 Ti and an M1 | Owner's approval of the lights. Nobody has listened to the sound |
| 20 Release | Long session passes on three systems, guide written | Packages, people with a radio and a gamepad, release notes |

**Physics and size, measured on 23 December 2026** on a Ryzen 5900X with twelve toys:

| Item | Result | Limit |
| --- | --- | --- |
| Native law, p95 per tick | 1 µs in steady wind, 2 µs in gusts, 6 µs among trees, plus 1 µs for Realism. The timer counts whole microseconds | 25 µs |
| GDScript reference, p95 per tick | **120 µs in steady wind, 190 µs in gusts, 630 µs among trees.** With four toys: 48, 114 and 338 µs | 100 µs |
| Draw calls | Near toy 2, far toy 1. One more while its beacon flashes | 2 and 1 |
| Textures | 0.74 MB | About 2 MB |

**Frame rate in a real flight**, 23 December 2026: commit `d2200cceb`, the club field at 1920×1080, 2× MSAA, no frame cap, twelve toys at night with their beacons. One run switched between no toys, the drawing code before that day's optimization, and the current code every 16 frames. Each cell gives the median FPS in that order.

| Computer and renderer | Falling, toy 9 m away | Landed, toy 9 m away | Landed, from the pilot's place |
| --- | --- | --- | --- |
| RTX 3090, Ryzen 5900X · Forward+ | 500 / 437 / 464 | 543 / 447 / 515 | 493 / 484 / 490 |
| RTX 3090 · Mobile | 610 / 471 / 509 | 643 / 488 / 602 | 695 / 550 / 652 |
| RTX 3090 · Compatibility | 375 / 331 / 345 | 375 / 325 / 358 | 444 / 376 / 421 |
| RTX 3060 Ti, Ryzen 5500 · Forward+ | 221 / 192 / 213 | 291 / 275 / 276 | 302 / 301 / 301 |
| RTX 3060 Ti · Mobile | 232 / 208 / 210 | 429 / 372 / 419 | 447 / 403 / 440 |
| RTX 3060 Ti · Compatibility | 320 / 279 / 299 | 321 / 289 / 319 | 357 / 326 / 343 |
| M1 MacBook Air · Mobile, the default there | 66 / 67 / 67 | 69 / 69 / 69 | 65 / 65 / 65 |
| M1 · Forward+ | 25 / 26 / 25 | 27 / 26 / 25 | 28 / 28 / 28 |
| M1 · Compatibility | 35 / 35 / 35 | 36 / 36 / 36 | 37 / 36 / 36 |

- **Cost of twelve toys now:** at most 0.44 ms per frame at night on the two PCs, nearly all of it CPU time. By day it is 0.05 ms or less in Forward+, the only renderer timed by day on the PCs. On the M1 with Mobile it is too small to measure by day or night.
- **Ground lamps in Forward+:** the four Automatic lamps add 0.09 ms of GPU time on the RTX 3090, 0.19 ms on the RTX 3060 Ti and **about 3 ms on the M1** (95% interval 1.4–4.0) next to the landed toys. A Mac has them only if the player chooses Forward+.
- **Beacons:** 0.06 ms per frame at most on the RTX 3090, not measurable on the RTX 3060 Ti. Two M1 runs disagreed, so the cost there is not settled.
- **Script time per frame at night,** before → now: falling 227–295 → 148–178 µs, landed 247–332 → 63–104 µs, over the three computers.
- **Limits of this test:** the M1 flew on the GDScript physics because it has no native library for this version. Its frames vary by about 1 ms, so smaller differences are not settled. The M1 copy also held unfinished lighting files from other work, and the Windows copy lacked some of the field's people. Every compared state used the same scene. Integrated Intel graphics were not measured because those test computers were not free.

All ten toy test runs pass on Linux, Windows (1,458 checks each) and macOS (1,311; the native checks are skipped there). The Windows library was built again from this commit and passes every gate.

The reference misses its limit everywhere with twelve toys. It runs only when the native library is missing, as in generic macOS exports, so the limit stays and this is a known gap.

**All 1,386 unit tests ran on Windows** before the change to twelve toys. After it, only the toy, language, companion-manifest and native-flight tests ran again. The full run found one fault from this work: opening **Controls** from Home failed. It is fixed. The failures below also happen without the toys, on a copy of `ec54fe672`, and belong to other work:

| Test | Where it fails | Why |
| --- | --- | --- |
| `test_ui_sky` | Everywhere | Home's weather button is 54 px high and the test asks for 60 |
| `test_shaft_publication`, `test_weather_publication` | Everywhere | Their fixture is tied to an older `flight_session.gd` |
| `test_spatial_wind_start`, `test_thermal_glide_card`, `test_runway_meadow` | Windows only | Not investigated |

Two more were not run on that copy, but the files they check did not change here: `test_horizon` fails only on Windows, and `test_fixed_gear_brake_input` looks for text that `aircraft_data.gd` no longer has.

[What exists](#what-exists) · [What changes](#what-changes-from-the-old-plan) · [Design](#design) · [Phases](#phases) · [Budgets and checks](#budgets-and-checks) · [Risks](#gaps-and-risks) · [Decisions](#decisions)

## What exists

| Part | On the branch | Reuse |
| --- | --- | --- |
| Descent law | GDScript, float64, 240 Hz, 1–4 toys then, 1–12 now | Keep as the reference. The contact search and pause rule change |
| Field queries | Wind, density, dry ground, lake | Rewrite. It refuses any RC circuit |
| Session | A subclass of `FlightSession` that joins the physics commit | Delete |
| Pod seats | Ugly Stick family, Extra 300S, Turbo Lumber, Corsair, P-51D, Vantage Jet | Keep the table and measure it again. Aircraft data changed since |
| Workshop | **Flight setup → Toy parachutes**: count, size, two colors, lights, preview, Test fly. Not saved | Keep |
| Controls | Key **I**, optional controller button | Keep |
| Drawing | Pod with sliding shutters, canopy, lines, figure, landed cloth, glowing lights | Keep and repair in TPD-13 |
| Tests | 11 test scripts | Keep. Rewrite the session and field ones |

The branch also holds the [audit](https://github.com/bultodepapas/OpenRCsimulator/blob/39847e4b1ca1240a1f2e5d65ff63f578c63692dd/docs/research/toy-parachute-2026-12-12.md), the [design studies](https://github.com/bultodepapas/OpenRCsimulator/blob/39847e4b1ca1240a1f2e5d65ff63f578c63692dd/docs/research/toy-parachute-studies-2026-12-12.md) and the [previous plan](https://github.com/bultodepapas/OpenRCsimulator/blob/39847e4b1ca1240a1f2e5d65ff63f578c63692dd/docs/plans/toy-parachute-drop.md). TPD-10a brings the first two over.

**Do not merge the branch directly.** A trial merge gives 14 conflicts. The text conflicts are small; the behavior is the problem:

- **It would not start on default settings.** The branch refuses a field with the RC circuit, and the circuit has been on by default at Club since 21 December.
- **It would be too slow with the circuit.** The branch forces the GDScript airplane physics. Over the circuit that costs [1.8–6.8 ms per tick](native-kernel-roadmap.md#nk-15--club-circuit-terrain), against about 0.2 ms native, and real time allows 4.2 ms.

## What changes from the old plan

| Old plan | Now | Why |
| --- | --- | --- |
| Toys join the airplane's commit and can reject its tick | Toys advance **after** the accepted tick and only read it | Toys need no veto over the airplane's step, and a toy fault must not end a flight |
| Derived session class | Stock `FlightSession` with a separate follower | Native admission checks for the exact session script. A subclass puts the whole flight on GDScript |
| Edit the kernel, session or environment for a participant interface | Leave them alone | Those files are part of the native library's identity. An edit drops flights to GDScript until every platform is rebuilt |
| New flight-log format with a command byte and hash per tick | Ordinary log events: load, presses, releases, periodic digests | Toy motion follows from the recorded flight, the weather and the releases |
| Prove first contact or report "unresolved" | Bounded sampling, 2 cm apart, then bisection | A toy that lands a centimetre or two late harms nothing |
| Sweep against moving lake waves | Contact at still water level; the drawn toy rides the waves | Waves are 6 cm at most, and the kernel has no native wave surface |
| Pausing cancels the rest of a batch | Pausing freezes the batch and resuming continues it | One rule and one recorded event fewer |
| Toy load stored inside the saved build, with a downgrade risk still open | A small separate file, keyed by aircraft or build | Saved builds do not change at all, so no version of the app can damage them |
| Lights and sparkles in 22 sub-steps | Glowing lights in TPD-13, one optional real light in TPD-19, no sparkles | The light budget it relied on was replaced by [local lights](local-lights.md) |
| Fitted only from the Workshop and a Practice entry | An **Add parachutes** card on Home | Owner decision. One press is enough to fly with toys |
| Trees and roofs ignored | Simple landings on them, in the first version | Owner decision |
| No effect on the airplane | Optional **Realism**: a little weight and drag | Owner decision |
| Shapes built in GDScript | Models made in Blender from a script | Better cloth, fewer draw calls |

## Design

### Ownership

```text
FlightSession (unchanged) ── accepted tick ──► ToyDrop follower ──► law: C++ or GDScript reference
                                                     │
                                                     └──► poses ──► pod, toys, counter, sound
```

- **Follower.** `app/accessories/parachute/toy_drop.gd` connects to `stepped` and `before_step` on `session.sim` and to `session.resetting`, like [ambient_sky.gd](../../app/scenery/ambient_sky.gd). With Realism off it never writes to the session. With no pod fitted it is not created.
- **Fault rule.** If the law returns an invalid result, the follower retires the toys, writes one diagnostic, shows "Toy drop unavailable" and stops. Any Realism force goes to zero. The flight continues.
- **Backend.** Chosen once when the pod is fitted and never switched in flight. It is separate from the airplane's backend and shown in the log and debug state. Both laws must give identical bits.
- **Mass.** With Realism off, the pod and toys do not change the airplane at all. [Realism](#realism-option) adds one small force and nothing else.

**Files this work must not edit**

| Files, except in TPD-18 | Why |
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

Gravity plus quadratic drag relative to the local air. Drag area grows smoothly from packed to open. Mass is 0.050 kg per toy and open drag coefficient 1.2, both estimates. The branch used 0.075 kg; the lighter toy falls more gently and keeps the Realism effect small.

| Size | Diameter | Settling speed at sea level |
| --- | ---: | ---: |
| Small | 0.35 m | 2.6 m/s |
| Medium | 0.55 m | 1.7 m/s |
| Large | 0.80 m | 1.2 m/s |

A thermal can lift a toy, which is intended. Rules the old law lacked:

- **Low ground and water.** Spatial weather returns no wind below 0.25 m under the field datum, but the Club lake sits 0.45 m under it and the Kyoto river 1.25 m. Sample the air at the toy's position, never lower than the datum.
- **Leaving the area.** Spatial weather ends at 200 m height and 10 km by default. A toy past the limit fades out and counts as lost. That is a normal ending, not a fault.

### Contact

- **Ground** comes from the composed field, including the circuit's mounds and ramps.
- **Water.** Inside the lake's coverage, the surface is the higher of the ground and the still water level.
- **Search.** Skip when the toy is above a safe local height bound. Otherwise split the tick's path into parts of at most 2 cm, up to 32, and refine the first hit by bisection. That covers 150 m/s. On the circuit's bridge ramps, about 47° at the steepest, a missed crest is under 2 cm deep. Check its side faces too.
- **After landing** the toy costs no physics, weather or ground queries.
- **Trees, roofs, vehicles and the circuit's bridge** are collision shapes, not ground. TPD-17 adds them.

### Where toys end up

One rule per surface, no physics engine. Everything random comes from the toy's slot and release tick, so a replay gives the same result.

| Lands on | What happens | Drawn as | Cost after landing |
| --- | --- | --- | --- |
| Grass, dirt, runway | Stops. The cloth folds downwind | Cloth beside the sitting figure | None |
| Tree crown | An open canopy sinks 0.3–0.8 m into the leaves and hangs. About one in four slips out after 3–10 s and falls to the ground | Cloth draped on the branches, figure swinging gently below | One timer |
| Roof, shelter, vehicle | Rests where it lands. On a steep roof it slides to the eave and drops | Cloth draped over the slope or edge | None |
| Lake or river | Small splash, then floats and drifts slowly downwind until it reaches the bank | Cloth spread flat and wet, figure bobbing on the drawn waves | None. The path is worked out once, at landing |
| Wall, trunk, fence, pole | Loses its sideways speed and slides down | Cloth collapses against it | None |

- An unopened toy falls straight through leaves.
- The [collision world](../../app/scenery/collision_world.gd) supplies the shapes. Its tree crowns are boxes larger than the leaves, so use an egg shape inside each box. The shelter roof already follows its slope. The clubhouse roof is one plain box, so the toys need its real sloping faces. Keep those in the toy's own data: the shared shapes also decide airplane crashes and are pinned by the AI companions.
- The counter tells the story in a few words: "Toy 2 is stuck in a tree." At the end of the drop it sums up, for example "2 on the grass, 1 in a tree, 1 in the lake."

### Realism option

Off by default. When on, the airplane carries the weight and drag of the pod and of every toy still aboard, and it gets lighter with each release.

| | Value | Effect |
| --- | --- | --- |
| Empty pod | 0.060 kg | 2% of the Ugly Stick's weight |
| Each toy | 0.050 kg, the same as in its descent | Three toys and pod: 7% on the Ugly Stick, 10% on Turbo Lumber, 1% on the P-51D |
| Pod drag area | 0.0017 m² × pod scale squared | About 6–12% more zero-lift drag, depending on the airplane |
| Open hatch | 0.0010 m² more, same scaling | A brief extra drag during the drop |

All are estimates for a smooth pod about 11 × 7 cm across. The pilot should notice a slightly longer takeoff, a slightly higher stall speed and a little less top speed. Refuse Realism, with a reason, if the load is above 15% of the airplane's weight.

**How it works.** One force at the pod, added where retracting-gear drag already enters the airplane's loads. The toy law computes it in `before_step`, after any release, from the last accepted state: weight, minus the load's own acceleration, plus drag in the local air. The airplane's mass, balance and state layout do not change, so the same method fits glow, gasoline, electric and turbine airplanes. Limit the acceleration term to 10 g for hard landings.

Changing the airplane's real mass in flight was rejected. Only airplanes with liquid fuel support it, and electric ones would need a second mass system for a 200 g load.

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
| `carried_load(state, previous)` | The Realism force and its position. Zero when off or empty |
| `poses()` | Previous and current poses for drawing |
| `snapshot()`, `restore(bytes)` | Exact state as bytes |

- The follower computes the outlet and clearance in GDScript only on ticks when a toy is due, so the airplane model stays out of the C++ class.
- Reuse the kernel's own headers for [weather](../../research/native-kernel/src/nk_weather_binding.hpp), [ground and lake](../../research/native-kernel/src/nk_terrain.hpp) and [circuit](../../research/native-kernel/src/nk_rc_track.hpp). The lake decoder is private to `nk_kernel.cpp`; move it to a header.
- Call it once per tick. Batch ticks only if measurement shows the call itself matters.
- An older library loads without this class. Check `ClassDB.class_exists` and use the reference.
- Keep the GDScript law complete. The generic macOS package uses reference physics.

## Phases

```text
TPD-10 base ─┬─► TPD-11 native law ─┬─► TPD-17 trees, roofs, water
             │                      └─► TPD-18 Realism
             ├─► TPD-12 Blender models ──► TPD-13 look in flight ──► TPD-19 light and sound (optional)
             ├─► TPD-14 Home card, saving, controls
             ├─► TPD-15 replay
             └─► TPD-16 fleet
TPD-10 to 18 ──► TPD-20 release
```

Phases 11, 12, 14, 15 and 16 can run in parallel once TPD-10 lands. TPD-17 also needs the draped and floating shapes from TPD-12, and TPD-18 needs the replay from TPD-15. Numbers start at 10 so they cannot be confused with the branch's old TPD-01–08 and TPD-N steps.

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
- Leave out the branch's Practice row. The Home card in TPD-14 replaces it, and the [menu rules](menu-redesign.md#7-screen-flows-and-behavior) keep Practice for training.

### TPD-11 · Native law

| Step | Work | Done when |
| --- | --- | --- |
| 11a Pure header | `toy_drop.hpp` with the law, sequence and contact, no Godot types. Standalone test in the [scenery checks](../../research/scenery/verify.sh) | Address and undefined-behavior sanitizers pass. Analytic falls match the study |
| 11b Binding | The class above, the shared lake decoder and registration | Bad, missing or extra inputs are refused without a crash |
| 11c Parity | A `toy_drop` oracle in the installer's gate list, plus an app test | Bit-identical state and events over all weather types, circuit, lake, every release mode and restore. A deliberate mutant fails |
| 11d Adopt | Follower selects native, with the reference as fallback | Backend is visible. An older library falls back cleanly |
| 11e Cost | Measure native and reference on a real host | Meets the [budgets](#budgets-and-checks) |

Any C++ edit invalidates the library's evidence on every platform, and all existing gates must run again. Plan **two library landings**: 11a–11c together, then 17a and 18a–18b together. If timing allows, share the Windows and macOS rebuild that [NK-15](native-kernel-roadmap.md#nk-15--club-circuit-terrain) still needs.

### TPD-12 · Models in Blender

Work on the Windows PC (DEVIL, `ssh openrc-devil`), which has Blender 5.3.0 and the RTX 3090. Run Blender in the background from a script, because the [Blender MCP setup](../../tools/blender/README.md) covers the Linux VM only. Follow the [Blender rules](../../.agents/skills/openrc-blender/SKILL.md).

| Model | Shapes | Near triangles, at most |
| --- | --- | ---: |
| Pod | Rounded body, two sliding shutters, small mounting saddle. Scales from 1.0 to 1.4 | 1,500 |
| Packed roll | One bundle with the canopy's two colors | 150 |
| Canopy and lines | Packed, stretched, filling, open, folded on grass, draped on a branch, draped over an edge, flat on water | 900 |
| Figure | Hanging, sitting, floating. A friendly helmeted toy of our own design | 700 |
| Far version | Canopy and figure in one mesh | 80 |

| Step | Work | Done when |
| --- | --- | --- |
| 12a Script | `tools/toy_parachute/build_toys.py` builds every model and exports it. Keep the `.blend` masters and a manifest with sources, hashes and Blender version | A second run on the same PC gives the same meshes. No shipped file is edited by hand |
| 12b Pod and figure | Model, then bake one shared texture. Check the pod under the Ugly Stick, Corsair and P-51D | The owner likes the look. Rolls and shutters fit the branch's measured openings |
| 12c Canopy | Run a cloth simulation once in Blender for opening, landing, draping and floating. Save the vertex positions of about 32 key shapes in a small texture | The game plays the cloth in the vertex shader. No cloth physics runs in the game |
| 12d In the game | Shader blends the two nearest key shapes, from the fill fraction the flight law reports. Two player colors, one material | Canopy and lines are one draw call. All sizes share one mesh |
| 12e Replace | Compare with the branch's shapes, then delete those | Owner accepts. Texture and mesh memory is recorded |

- Lines belong to the same mesh as the cloth, so they never separate from it.
- The saved shapes are for drawing only. The flight law never reads them.
- Keep bulk files off `C:`. `F:`, the usual place, was not available over SSH on 23 December; check the [storage rules](../TOOLS.md#scratch-and-caches) before starting.
- Search for a free pod or figure model first, as the Blender rules ask. Record the licence of anything used.

### TPD-13 · Look right in flight

| Step | Work | Done when |
| --- | --- | --- |
| 13a Light level | Use the current [exposure helpers](../LIGHTING.md#exposure-and-tone-curve) for lamps and glowing cloth. The branch's lamps are about 1.7× too bright on Forward+ and Mobile | Matches the aircraft's own lamps at day, dusk and night |
| 13b Draw cost | Use the TPD-12 meshes and the far version by size on screen. Build everything before the flight and switch visibility | Draw counts meet the budget. No hitch on the first release |
| 13c Ground shadow | Near canopies and figures cast shadows; lines never do | The pilot can judge height near the ground, within budget |
| 13d Camera and effects | Culling bounds cover the full canopy and lines. The pod shows in the [magnifier](camera-views.md) and released toys do not. Toys stay out of traced reflections and never turn ray tracing off | No popping at the screen edge. Ray-traced flights keep their mode |
| 13e Crash | The display copy keeps falling after a crash | Nothing hangs in the air. The saved toy state does not change during the aftermath |
| 13f Review | Capture ticks 100, 148, 184, 213, 256, 300, 328, touchdown and the next pass | Owner accepts day, dusk and night at 1080p on Forward+ and Mobile |

Interpolate poses between ticks for drawing, and reset interpolation on release, restore and restart. Never read shader `TIME`. Compatibility is the frozen legacy renderer: toys must work there, with no extra effort on appearance.

### TPD-14 · Home card, saving and controls

**The card.** On the Flight page, in the right column under **Field & weather**, same width and style:

```text
┌ FIELD & WEATHER ───────────┐      ┌ FIELD & WEATHER ─────────  ▸ ┐
│ Landscape, wind, time …    │      ├ PARACHUTES ──────── Remove ──┤
└────────────────────────────┘      │  ◓  ◓  ◓      Toys  − 3 +    │
┌────────────────────────────┐  ─►  │ Size            Medium    ◂▸ │
│  ◓  Add parachutes       + │      │ Colors          Sunset    ◂▸ │
└────────────────────────────┘      │ Drop            One by one◂▸ │
                                    │ Lights          Auto      ◂▸ │
                                    │ Realism         Off       ◂▸ │
                                    │ Press I to drop · Workshop ▸ │
                                    └──────────────────────────────┘
```

- **One press adds them.** The defaults are three medium toys in bright colors, one per key press, automatic lights, Realism off. The pod appears under the airplane on Home and the options open in place. FLY needs no further step.
- **Next visit** the card shows a one-line summary, such as "3 parachutes · Realism on", and opens on press.
- **Opening the options folds Field & weather to its heading.** That keeps the airplane clear and stays within the menu's 25% limit. The airplane framing already leaves this column free.
- **Attractive but light.** The canopy icons show the real colors and open with a short animation when added. Skip it with reduced motion.
- **Realism** explains itself: "+210 g and a little drag. Lighter after each drop."
- Per-toy sizes and colors stay in **Workshop → Flight setup**, which edits the same load.
- **No room or no fit.** On small windows, with large text or while the update notice uses the corner, the card becomes a row on the Flight page that opens a dialog. An airplane without a seat shows the row disabled, with the reason. Other vehicles do not show it.

| Step | Work | Done when |
| --- | --- | --- |
| 14a Home card | Build it in its own `app/ui/home_parachutes.gd` with the existing theme and row widgets. Attach the pod to the shown model from outside the preview cache | Fits 1920×1080 and 1280×720 without scrolling, in nine languages. Works by mouse, keyboard and gamepad. No added cost when no pod is fitted |
| 14b Load file | `user://toy_loads.json`: versioned, written safely with a backup, one entry per aircraft or saved build with count, sizes, colors, release mode, lights and Realism | Saved builds and profiles do not change by a byte. A damaged or newer file is kept, and toys start empty |
| 14c Follow the build | Copying a build copies its load and deleting it removes the load. Workshop undo and draft recovery include it | One and four toys survive each path. An export says that the toy load is not included |
| 14d Older apps | Open the same user folder in the released v0.1.10, then return | Builds open, fly and save there as before, and the load is still present afterwards |
| 14e Flying it | Fly a stock airplane or saved build from the Hangar with its load. Resolve the seat again at launch | If the pod no longer fits, the airplane flies without it, the player sees why and the load is kept |
| 14f Controls | Do not store an unassigned toy button. Add a radio switch channel | Profiles that never use toys stay readable by v0.1.10. A switch that starts on does not release a toy |

**Why not inside the saved build.** The load is a choice for a flight, like fuel or weather, not part of the airplane. The build store refuses unknown fields and an older app then falls back to the previous revision. The appearance profile does protect newer versions, but its code is one of the pinned files above, so adding a version would make existing customized builds stale.

14f matters. New radio profiles list every known action, even unassigned ones, and an older app rejects the whole controller file when it meets an action it does not know. An unknown radio channel is ignored, so the switch is the safer choice of the two. It must see a valid "off" before its first "on", and again after a pause or reconnect.

### TPD-15 · Replay and saved state

| Step | Work | Done when |
| --- | --- | --- |
| 15a Events | Write `toy_config` when recording starts, `toy_press` when a press is accepted, `toy_release` when a toy actually leaves, `toy_stop` when clearance ends a batch, and `toy_digest` every 240 ticks and at each release and landing | A drop recorded from mid-air starts with toys already outside |
| 15b Replay check | The [flight-log tool](../FLIGHT-LOGGING.md) indexes toy events by tick, loads the follower only when `toy_config` exists, applies the recorded releases and compares digests | A toy mismatch is reported apart from an airplane mismatch. Old logs give the same results as today |
| 15c Checkpoint | Wrap toy state around the physics checkpoint, like the water and accident data in `main.gd`. Load it after the session restore | Restoring mid-opening continues bit-identically |
| 15d Rewind | Debug rewind keeps no toy data. Return to a full pod | No old toys or sounds remain after a rewind |

- **Record actual releases, not only presses.** Replay steps the simulation without the session's crash checks, so it cannot repeat the clearance decision.
- **Digests are periodic because the log can close itself** on a fault, a reset or its size limit, before the follower could add a last event.
- **With Realism on, the toys do affect the airplane.** Replay must then run the toy law to match the flight, and must refuse the log clearly if it cannot. Save the load's last acceleration in the toy state.
- **Write through the log's existing `_event`.** Adding a public method to `flight_log.gd` would change replay identity; do it together with the TPD-18 edits.

Store state as encoded bytes. Decimal text does not return the same number in this engine ([learning](../LEARNINGS.md)). The config event carries the law revision, so a later law change is reported and not mistaken for a broken flight.

### TPD-16 · Fleet

| Step | Work | Done when |
| --- | --- | --- |
| 16a Measure again | Check every existing seat against current models, wheels, propellers and retracting gear | Each seat has a measured clearance, with gear up, down and moving |
| 16b New aircraft | Mega Stick, its five variants, Big Gasser, Impulso XL and A-10 | A seat, or a written reason why not |
| 16c Refusals | Extra 300 EP and Twin Porter lack ground clearance; MoonRunner X99 lands on its belly | Home and the Workshop explain the refusal. Imported and Creator aircraft stay refused |
| 16d Scale | Minimum airframe scale per seat | Limits are tested on both sides |

Declare seats the way [AE-12b](aircraft-editor.md) plans for mounts: versioned and tied to the model's source. Do not guess a seat from a bounding box.

### TPD-17 · Trees, roofs and water

| Step | Work | Done when |
| --- | --- | --- |
| 17a Shapes | Copy the frozen collision shapes into the native class once, before the flight. Sweep a small sphere through the few shapes near each toy. The [camera check](../../app/render/camera/camera_collision.gd) is the model | Same first hit in both laws. Broken scenery is ignored. A toy released inside a shape has a defined result |
| 17b Landings | Apply the [surface table](#where-toys-end-up): hang, slip out, rest, slide, float, drift | Same seed, same result, in both laws and in replay |
| 17c Real roofs | Toy-only sloping faces for the clubhouse. Check the shelter, shed and vehicles. Leave the shared crash shapes alone | No toy floats above a roof or sinks into it |
| 17d Drawing | Use the draped, floating and folded shapes from TPD-12. Gentle swing in the tree and bobbing on the water, from the flight clock | Reviewed near and far, day and dusk. Leaves do not cut through most of the cloth |
| 17e Counter | Short messages and the final summary | Clear in nine languages. No message repeats after restore |
| 17f Fields | Green paradise, Kyoto with its river, and Phoenix fields | A drop passes on each field, or the Home card says it is unsupported there |
| 17g Companions | Drop with AI airplanes flying | With Realism off, neither flight changes. With it on, only the player's does |

### TPD-18 · Realism

This is the only phase that edits the airplane's physics code. It landed together with TPD-11, in one library build.

| Step | Work | Done when |
| --- | --- | --- |
| 18a Law | Compute the carried force in C++ and in the reference | Bit-identical. In a level pull and a bump it matches the same airplane built heavier, within 2% |
| 18b Entry point | One named force input in `flight_session.gd`, `native_stage.gd` and the kernel, next to gear drag. Handle it like a pilot input, so the tick guard, checkpoint and replay all know it. An empty input adds nothing | Every existing gate and golden flight is byte-identical with Realism off. The airplane stays native with it on |
| 18c Start | Include the load in the starting trim, on the runway and in the air | No drop or jolt in the first second |
| 18d Every power type | Glow, gasoline, electric and turbine | The force acts about the right point in each. Drag slows the airplane and weight lengthens the takeoff by the expected amount |
| 18e Rebuild | Kernel on three platforms, companion qualification, replay identity | All gates pass. Players' older logs are reported as recorded by an earlier version |
| 18f Feel | Matched flights: no toys, toys, toys with Realism | The owner can feel it and still finds it slight |

### TPD-19 · Light and sound (optional)

| Step | Work | Done when |
| --- | --- | --- |
| 19a Real light | Lanterns within 6 m of the ground light it, one lamp per toy up to a number set by **Scene lights**. Values are in the [lamp table](../LIGHTING.md#add-or-change-a-lamp). Forward+ only, where they take no place from an aircraft light | No aircraft light is lost. Zero cost when off |
| 19c Glow | The canopy glows in its own colors, small lights ring the hem, and the open pod is lit inside. Landed toys stay lit | Visible at night from the pilot's place without burning out |
| 19d Beacon | A blinking light on each toy, with a color and a blink pattern. It runs on the flight's clock, so a pause stops it. At most two flashes a second, and a slow pulse with reduced flashes | Visible from the pilot's place. No extra draw between flashes |
| 19b Sound | A short fabric rustle near the pilot, and the hatch | Clear under engine sound. Silent on pause, restore and replay |

### TPD-20 · Release

| Step | Work | Done when |
| --- | --- | --- |
| 20a Long session | Repeated drop, restart, aircraft and field change, return to Home | No growing memory, stale toys or leftover connections |
| 20b Hosts | Linux, Windows and macOS packages on real graphics hardware ([hosts](../tools/test-hosts.md)) | Each package shows its actual backend and meets its budget |
| 20c People | Real radio, gamepad and keyboard. Nine languages, large text, screen reader | A pilot who has not seen it can drop a toy and find it |
| 20d Documents | [Workshop guide](../AIRCRAFT-WORKSHOP.md), controls, limits and release notes | Marked experimental until 17d, 18f and 20c pass |

The first public version needs phases 10–18 and 20. TPD-19 can follow. If TPD-18 is late, release without the Realism row rather than with a switch that does nothing.

## Budgets and checks

| Item | Limit |
| --- | --- |
| No pod fitted | No toy object, signal, query or draw |
| Twelve toys airborne, native | p95 ≤ 25 µs per tick, including the call from GDScript, nearby trees and roofs, and Realism |
| Four toys airborne, reference | p95 ≤ 100 µs per tick. It fails among trees: see the status above |
| All landed, hanging or floating | No physics, weather or ground queries. Hanging toys keep only their timer |
| Four toys and pod visible, 1080p | Frame p95 +0.15 ms at most, out of the [+0.5 ms allowed for all new visuals](global-performance-visual-quality.md) |
| Draw calls | Pod ≤ 4, near toy ≤ 2, far toy 1. One more during a beacon's flash |
| Models | One shared texture for cloth shapes and one for color, about 2 MB in total |

| Check | What it proves |
| --- | --- |
| Airplane checkpoint with and without toys, Realism off | Toys do not affect the flight |
| Realism against the same airplane built heavier | Weight, drag and lighter after each release are right |
| Release trace, batch and single | Timing, count and order |
| Outlet with yaw, bank and roll rate, both signs | Inherited motion is right |
| Settling speed and equal drift for all sizes in uniform wind | Drag is right and wind is added once |
| Mound, ramp, slope, bank, lake, tree, roof, wall, low pass before opening | Contact, landing rules and early landing |
| Above 200 m, outside the area, calm, gusts, thermals, moving wind bands | Every weather path has a defined result |
| Restart, crash, crash restart, restore, weather change, field change | No old state survives, and toys stay available |
| Restore mid-opening and compare with an uninterrupted run | Saved state is complete |

Use the [checked runner](../tools/shared.md#one-godot-script) for each script. Benchmarks need a host to themselves and never run on the development VM.

**Evidence for this plan, 23 December 2026.** A throwaway C++ port of the branch's law, built on the kernel's weather and ground headers, reproduced the study's still-air errors (1.9, 3.0 and 4.4 mm after 30 s for small, medium and large) and added turbulence once. Those runs used the branch's 0.075 kg toy. Four toys in heavy synthetic weather took about 9 µs per tick at the median on a busy VM. That excludes the call from GDScript, the contact search and drawing. The merge result, file ownership and interfaces above come from reading the code at `2ce499a83`, including an independent review that changed the save, crash and replay design. A one-dimensional test of the Realism method, with a load of 13% of the airplane's weight, stayed within 6 mm of the exact combined mass over 18 m, including a 3 g pull, and within 1 mm on a wheel bump. Rotation, wind and the real airplane were not tested. Blender 5.3.0 was confirmed on the Windows PC; nothing was modelled. No Godot test was run, and the branch's tests were not run against current `main`.

## Gaps and risks

| Gap or risk | Plan | Step |
| --- | --- | --- |
| Editing a mirrored file silently slows every flight | Do not touch the list above. Check the reported backend in the phase gate | 10 |
| The library must be rebuilt on three platforms | One landing, shared with NK-15 if possible | 11 |
| Two laws drift apart | Bit-exact gate on every library build | 11c |
| Weather format gains fields | `configure` refuses unknown input and the follower uses the reference | 11b |
| Older app damages builds or the controller file | Builds unchanged; unassigned button not stored; tested in v0.1.10 | 14 |
| A shared build arrives without its toys | Accepted: the load is a flight choice. The export says so | 14c |
| Realism edits core physics files | One landing, byte-identical when off, full gates and companion check | 18 |
| Weight held for one tick lags the airplane | Small at these loads. Refuse above 15%, limit to 10 g | 18 |
| Home gets crowded | Folds Field & weather, one row on small windows | 14a |
| Cloth shapes differ between Blender versions | One pinned version, recorded in the manifest | 12a |
| Collision shapes are looser than what is drawn | Egg-shaped crowns, real roof faces, review on screen | 17 |
| Toy light takes an aircraft's light | Lowest priority, one light at most | 19a |
| Mass, drag and opening time are estimates | Labelled as such. A filmed drop of a real toy would settle them | open |

**Out of scope:** changing the airplane's balance and inertia tensor, other vehicle families, drops by AI pilots, cloth or rope physics in the game, toys hitting each other or the airplane, scoring, imported aircraft, rescue parachutes.

## Decisions

Settled by the owner on 23 December 2026. Nothing is waiting for an answer.

| Question | Decision |
| --- | --- |
| Where do players find it? | An **Add parachutes** card on the right of Home. One press adds defaults and opens the options |
| Trees, water and roofs? | Yes, in the first version, with simple rules and no complex simulation |
| Do toys travel with exported builds? | No. Left to engineering: the load is a flight choice, and leaving it out keeps the build format and older apps safe |
| Do toys affect the airplane? | Only with **Realism** on: a little weight and drag |
| How many, and how big? | Up to twelve toys in six sizes, 25 cm to 1.5 m, on the owner's request for more. The pod keeps four visible places, each showing the next toy |
| Lights at night? | Yes, clearly visible and on by default, on the owner's request. A colorful blinking beacon with options as well |
| How are the models made? | In Blender on the Windows PC, from a script |

## Old step names

| On the branch | Here |
| --- | --- |
| TPD-01, 03a–d, 06a, 06b, 06d | 10 |
| TPD-02a, 02c, 02d | 10e, 14 |
| TPD-02b, 07a | 16 |
| TPD-03e | 10e, 14f |
| TPD-04 | 11 |
| TPD-05, TPD-N01–N04 | 12, 13, 19a |
| TPD-06c, N06 | 15 |
| TPD-07b–d, 08, N07, N08 | 17g, 20 |
| TPD-N05 sparkles | Dropped |
