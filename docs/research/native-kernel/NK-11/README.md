# NK-11 — design inventory: who decides each crossing of the steady tick

2026-12-03. Read from source at `fe7c5c8ef`; nothing here is implemented or measured. Prices come from the
[NK-10 rows](../NK-10/README.md#first-rows). Plan: [NK-11](../../../plans/native-kernel-roadmap.md#nk-11--one-tick-one-context).
This is the per-field list the plan requires before NK-11a starts. Lines marked *inferred* were not confirmed in
source.

Sources: [`flight_session.gd`](../../../../app/sim/flight_session.gd), [`native_stage.gd`](../../../../app/sim/native_stage.gd),
[`simulation.gd`](../../../../app/sim/simulation.gd), [`nk_kernel.cpp`](../../../../research/native-kernel/src/nk_kernel.cpp),
[`nk_configuration_guard.hpp`](../../../../research/native-kernel/src/nk_configuration_guard.hpp) and
[`nk_weather_guard.hpp`](../../../../research/native-kernel/src/nk_weather_guard.hpp).

## `rotor_momentum` (2.7–3.5 µs)

`FlightSession.rotor_momentum` returns `Dynamics.rotor_momentum(aircraft.model, aux[AUX_RPM])`. It reads the frozen,
guarded aircraft model and the aux, and returns a fresh array: it is pure. `integrate_tick` checks the result for
finiteness and size and then discards it; the derivative uses the joint stage's own rotor momentum.

The kernel may answer natively when all hold, following [NK-6u](../NK-6u/README.md):

- the model's callback is the installed session's own `rotor_momentum`, and that session's script is exactly the
  base class, checked at installation (Callable equality alone accepts a derived override);
- the layout's rpm slot is `AUX_RPM`;
- the family's stage decodes the propeller or the prescribed turbine. A liquid turbine decodes neither: refuse it;
- the native value is computed from the same aux rpm in the reference's operation order, so a non-finite value
  faults the tick exactly as the callback's would.

## Step plans (glow 13.4 µs, electric 8.3 µs)

**`native_electric_step_plan`** returns four integers.

| Index | Meaning | Decided by | Bind at installation |
| --- | --- | --- | --- |
| 0 | Dynamic battery | Configuration | Yes |
| 1 | Contact pieces from `Ground.substeps` on the body and the posed gear | State and configuration | Compute in the kernel from the bound NK-6u substep plan; the kernel already reads the RC track |
| 2 | Rotor index | Configuration | Yes |
| 3 | Pack supervision | Configuration | Yes; the `_supervise_pack` callback stays |

Its hook and base-class check can be read at installation.

**`native_glow_step_plan`** returns a dictionary.

| Field | Decided by | Bind at installation |
| --- | --- | --- |
| `events[i]` id, type, surface unit, sense, priority, presence of `enabled` | Configuration (installation and feed line) | Yes |
| `events[i]` `surface` and `enabled` Callables | Configuration; the kernel validates them and evaluates stock surfaces itself | Yes |
| `events[i]` `transition` | A fresh closure over the tick's ledger | No: fetch when the first event fires (*inferred* safe: the builder only allocates) |
| `transitions` ledger | Per tick; empty on the steady path | Needed only when `finish` runs |
| `unusable_fuel_kg` | Configuration | Yes |
| `steady` terms 0–4 | Configuration, plus an evaluator meta that no guard covers | Yes, if the binding checks the meta's identity |
| `steady` terms 5–8 | Constants | Yes |
| Whether `steady` is present | Per tick: two hooks, engine running, failures, RC track, pending weather reset, endpoint tick | Cross as flag bits |

**Context setters.** Their packed arguments are copied; nothing is retained.

| Argument | Decided by | Note |
| --- | --- | --- |
| `aux`, preview body and values, `time_now` | Tick and state | Equal to `integrate_tick`'s own `aux`, `state`, `continuous` and `t` (*inferred*): take them from that call |
| `inputs`, `throttle`, power enabled, engine running, injected cut | Tick | Cross every tick as scalars |
| `deflections` (5) | Aux plus configuration (offset, throws, flap angle) | Per tick unless `_deflections` is ported |
| `capture` | Configuration base, plus power state and rotor rpm | Base binds; the rest per tick |

## Post-tick contact filter (16.6–35.4 µs airborne)

The kernel calls `post_tick` or `post_tick_joint`; `_resolve_mass_contact_step` or `_resolve_collision_step` calls
`_clear_contact_step`, which builds mode bits and reach values in GDScript and calls `stage_contact_clear`. The
kernel proof takes 0.44 µs; the 22 µs is the GDScript around it.

**Fixed for the installation:** the family bits and store index, the lake bit and threshold, the frozen lake's
validity, the hull reach, the crash hull (watched bitwise by the guard), the lake bank bounds and its hook,
`soft_hull_contacts`, and which post-tick callback is installed.

**Per tick, in the context:**

- one enable bit: every hook, the base-class check, `aircraft.ok` and an empty RC track;
- the collision world's bits and identity. The identity is fixed after tick 0, but an equal copy can replace the
  dictionary;
- the probe's extra reach, which depends on the posed retractable gear: compute it from the next aux in the
  pre-step, or refuse retractable-gear ticks;
- a tag that ties the context to this tick, replacing `_native_endpoint_tick == sim.tick + 1`.

**Back from the kernel:** a marker `0`, `1` (clear) or `2` (clear by the quiet hull terminal) with the tick.

**Bookkeeping on a clear tick,** which the session applies from the marker: the two answer counters;
`_clear_pending_contacts()`; `_pending_contact_tick = next_tick`; `_clear_pending_scenery_damage()`;
`_resolving_contact = false`; `_terminal_before_values` emptied; without a lake, `_pending_lake_event =
_last_lake_event`.

**Who can see it.** `_on_sim_stepped`, the first `stepped` observer, publishes and clears the pending fields.
`_on_sim_faulted` clears them. No production reader outside `flight_session.gd` was found. Applying the bookkeeping
at the top of `_on_sim_stepped` is therefore unobservable except for the two diagnostic counters on a fault after
the post-tick stage.

**Tests today.** `test_native_tick_driver.gd` compares a per-tick snapshot that omits the bookkeeping fields, and
its spy and fault cases replace the callbacks with lambdas, so after NK-11b they exercise only the refusal path.
`test_native_clear_contact.gd` compares every bookkeeping field over 3,000 random contact steps. Needed: a case on
the session's own callbacks that counts zero `rotor_momentum` and post-tick calls and the native answers, and the
tick-driver snapshot extended with the bookkeeping fields after `_on_sim_stepped`.

## Guards (13.6–17.8 µs in the kernel)

`configuration_matches` makes two kernel calls. Each repeats an opening check of object, script and owner identity
and array sizes.

- **Configuration guard.** 34 root watches, each one engine property read: identity and size for a container,
  primed bits for a scalar, `memcmp` for a packed array, `is_same` for a Callable. Nested watches remain for packed
  leaves under read-only parents, ±0 floats and Callables. The aircraft, the hull contact and the lake are frozen
  and proven by identity ([NK-6p](../NK-6p/README.md)). `VehicleModel.identity` and `events` are not frozen and keep
  a deep snapshot comparison.
- **Weather guard.** 17 field properties, plus 18 with spatial weather. Every root container is deep-compared every
  tick; nothing in the live weather is frozen and its plan has no frozen shortcut.

Designs that refuse exactly the same changes:

| Design | Change | Saves (*inferred*) | Needs |
| --- | --- | --- | --- |
| D1 | One kernel call runs both guards behind one opening check | 1–2 µs | One mutation table run through both entry points with equal answers |
| D2 | Freeze `VehicleModel.identity`, `events` and the live weather containers; give the weather plan the frozen-root rule | A few µs: every deep snapshot | Owner decision (the freeze decision names only the aircraft, hull and lake); a write that fails at the write, a packed alias write refused next tick, an equal writable replacement refused, byte-identical flights with the freeze on and off |
| D3 | Setters on every guarded property bump one counter; an unmoved counter skips root reads, a moved one runs today's plan | 5–10 µs | D2 first; owner decision (setters in the kernel-contract scripts); proof that every assignment, including `set()` by name and writes inside the class, reaches the setter |

Run `configuration_guard_profile`, and add a weather equivalent, on the measuring host before choosing between D2
and D3.

## Landing order

Each step sits behind its own hook and touches a mirrored source, so each needs a fresh receipt and the installer
gates.

1. `rotor_momentum` answered natively.
2. D1, the combined guard call.
3. The electric plan bound at installation.
4. The glow plan bound at installation, transitions fetched on demand.
5. Context fields taken from `integrate_tick`'s own arguments, with the tick tag.
6. The clear proof inside `integrate_tick`, with the marker.
7. D2, then D3, each after its owner decision.

Step 6 skips the session's own post-tick callback and defers its bookkeeping. The owner recorded that reading of
"calling any remaining callbacks in reference order" on 3 December
([decision record](../../../decisions/native-execution.md#native-acceleration-keeps-the-reference-as-its-specification));
NK-6u is the precedent.

## Landed steps

### NK-11d — each contact reach proof sized to the reject it stands in for

**Cause.** On the runway the clear contact step (NK-6v) was refused by its scenery reach proof, not by the hull
terminal or the lake: the frangible threshold stake lamps lie 3.97 m from the parked Corsair's centre of gravity,
inside the NK-5d box of three reach radii (3 × 1.652 m = 4.96 m). Every such tick re-ran the reference contact step.
Measured on the library before this step, 2,400 parked ticks after warm-up, or 1,800 taxi or takeoff-roll ticks:

| Aircraft | Parked: answers / scenery refusals | Taxi | Takeoff roll |
| --- | ---: | ---: | ---: |
| Corsair | 0 / 2,400 | 1,587 / 213 | 1,185 / 615 |
| P-51 | 0 / 2,400 | 1,621 / 179 | 1,282 / 518 |
| Ugly Stik | 2,400 / 0 | 1,455 / 214 | 1,800 / 0 |
| Glow Stik | all / 0 | 1,383 / 80 | all / 0 |
| Avanti | all / 0 | all / 0 | all / 0 |

No tick was refused by the lake proof or the hull terminal.

**Change** ([`nk_contact_reach.hpp`](../../../../research/native-kernel/src/nk_contact_reach.hpp), which holds the
proof). Each bit now uses the box of the GDScript reject it replaces, widened only by rounding slack:

- Scenery: the centre-of-gravity path widened by the hull radius plus a bound on
  `SceneryCollision._rotational_chord_padding`. `SceneryCollision.contacts` returns nothing when no proxy meets
  that envelope. Gear and propeller reach no longer widen this box: the scenery sweep probes the hull only.
- Lake: the largest hull, gear or propeller reach times 1 + 1.6 × 10⁻⁴, which contains `LakeCollision`'s height
  reject (rotational pad 1 − cos 1° = 1.523 × 10⁻⁴) and its bank reject.

The chord bound assumes the platform's `acos` is within 10⁻⁹ relative and `cos` within 10⁻¹² absolute; no platform
test checks this yet. A nonfinite attitude refuses. `FlightSession.native_tight_reach_enabled` (default on) selects
the box on one binary; off restores the NK-5d box. Both boxes are sound, so the switch needs no configuration guard.
The kernel counts every proof asked and given per bit (`native_contact_reach_stats`,
`native_tight_reach_answers`, `native_tight_reach_calls`).

**Evidence** (Windows workstation, receipt source `138957cc…`, library `7363f170…`):

- 19 installer gates accepted and the mutant refused; installed checks 7 of 7; all 47 `test_native_*.gd` pass.
- [`test_native_contact_reach.gd`](../../../../app/tests/test_native_contact_reach.gd): 210,000 tick pairs with the
  centre of gravity 0.5–3.5 radii from proxies, the bank and the water, rotated by up to a half turn. No tight proof
  lacked the GDScript reject or met a sweep hit. The tight proof answered every pair the GDScript rejects answer;
  the NK-5d box answered 51–58% of the scenery pairs. A library with both boxes shrunk by 5% gave 3,165
  counterexamples.
- [`test_native_clear_contact.gd`](../../../../app/tests/test_native_clear_contact.gd): parked, taxi and takeoff-roll
  flights of five aircraft, 720 ticks each, are byte-identical per tick with the switch on, off and on the reference
  backend, checkpoints included. Clear steps answered, on against off: Corsair 720/720/720 against 0/177/398, P-51
  720/720/720 against 0/264/441; the other three answer 720 either way.
- Rule 4, switch off against on, 16 blocks per arm, one fingerprint across the three flights:

| Regime | Tick, on / off, µs | Median block delta, µs per tick | Verdict |
| --- | ---: | ---: | --- |
| Corsair, runway | 180 / 251 | +71.25 (MAD 1.0) | Pass, 16 of 16 blocks |
| P-51, runway | 182 / 250 | +68.0 (MAD 1.0) | Pass, 16 of 16 |

- Rule 5: with the switch on the proofs answered 14,400 of 14,400 asked on both runs.
- Stage time is unchanged: `trajectory.gd` gives 26.6–26.8 µs (runway) and 11.4–11.6 µs (trim) against 26.6–26.8 and
  11.5–11.6 on the base library, three alternating rounds.

**Not verified:** Linux and macOS; airborne regimes (not targeted); the taxi ticks that remain refused next to a
proxy (24 Corsair, 19 P-51 and 43 Ugly Stik of 1,800 in the diagnostic's prediction).

### Batch of 3 December: guard call, pre-tick answers, rotor momentum, tick context, clear marker

Six commits landed together as `0ffb1f09c`, each with its own switch. The integrated Windows library (source
`f5e9200e…`, library `579969ea…`) passed the 19 installer gates with the mutant refused, the installed checks and
all 52 `test_native_*.gd`, with the four known skip lines. Each step was also qualified alone on its own branch.
Rule 4 figures below are `switch_ab.py` medians on the Windows workstation, switch off minus on, 16 blocks per arm,
one fingerprint across the three flights; its null resolution there is 1.0–4.5 µs per tick. On uranio (Linux,
locked `g++` 13.3.0, source `f5e9200e…`, library `7b308b50…`) the same commit passed the 19 gates, the installed
checks and the 52 tests, and flies the fingerprints of `45ed897d5` in ten regimes. On megatron (Linux, the low-end host)
`39d29a03f` passed the 19 gates, 14 installed checks and 52 tests; its switches' rule 4 figures are in the
[NK-10 rows](../NK-10/README.md#megatron-rows-3-december). On the M1 (macOS, research opt-in) every switch measured
passes rule 4 except the guard call, which fails alone as on the other hosts, and fingerprints are identical on and off
in every run ([M1 rows](../NK-10/README.md#m1-rows-3-december)); the Mac test scripts cannot exercise native there. CI
is not verified.

| Step | Switch | Rule 4, µs per tick | Verdict |
| --- | --- | --- | --- |
| D1, both guards in one call | `NativeStage.native_guard_call_enabled` | 1.0–1.5 in four regimes | Fails alone; kernel timers give 0.5–0.8 |
| NK-11e, pre-tick answers once | `native_pretick_share_enabled` | 4.0–7.5 in seven regimes | Pass |
| NK-11b, native `rotor_momentum` | `native_rotor_momentum_enabled` | 3.0–4.0 in four regimes | Pass |
| Step 5, tick context in one call | `native_flight_tick_enabled` | Corsair 11.0 trim, 10.0 runway; Avanti 5.0; others 0–2 | Pass on the liquid family only |
| Step 6, clear proof in `integrate_tick` | `native_clear_marker_enabled`, **on** | 7.5–16.25 trim on five aircraft; Corsair runway 15.0 | Pass; shipped off, on by default since the owner decision of 3 December |

Rule 5: every switch served 100% of its eligible calls, except step 6 on the Corsair in trim, 97.5%: those 245 of
14,400 ticks are within scenery reach, where the clear contact step does not answer either.

**The sum, on uranio.** `switch_ab.py` moving the five switches together, all on against all off, 16 blocks, two
runs per regime, every run passing rule 4 with 16 of 16 blocks:

| Aircraft | Trim, µs per tick | Runway, µs per tick |
| --- | ---: | ---: |
| Corsair | 33–34 | 33–34 |
| Glow Stik | 25–26 | 22 |
| Avanti (rotor momentum not bound) | 23 | 23 |
| Electric Stik, finite pack | 21–22 | 17–18 |
| Ugly Stik | 20 | 18–19 |

With all five on the Corsair's tick is 126 µs in trim and 136 µs on the runway there. As the batch shipped, with the
clear marker off, the gain was smaller by that switch's 8–13 µs: an untimed probe of the two libraries gives 17–19 µs on
the Corsair, 9–12 on the glow Stik and 6–9 on the others, a weaker comparison of two binaries. Singly on uranio:
the guard call 1.0 (passes on the Ugly Stik, fails on the Corsair by the sign count), pre-tick answers 5.0–7.0,
`rotor_momentum` 2.5–3.0, the tick context 10.0 on the Corsair, 5.0 on the Avanti and 2.0 on the glow Stik, the
clear marker 8.0–13.25. Eleven null runs gave a median of 0 and resolve about 1 µs.

**D1 — one guard call.** `guards_match(session)` returns exactly
`weather_guard_matches(session) && configuration_guard_matches(session)`. When both guards were prepared for the same
session, simulation, model and environment instances and scripts and the same aux size, the weather guard's opening
check proves the configuration guard's, which then runs only its remaining layout sizes and its watches. No guarded
property has a getter, so reading one once instead of twice changes no answer. A table of 1,230 rows, 631 refused,
gives equal answers through both entry points with the switch on and off (7,424 checks); a mutant that skipped the
layout sizes passed all 19 gates and failed 36 table checks. Six flights of 1,200 ticks are byte-identical.

**Where the guard time goes.** `configuration_guard_profile` and the new `weather_guard_profile` split a tight loop;
a flight costs 1.6–2 times as much (cache effects).

| Guard, per pass | Whole, µs | Largest parts |
| --- | ---: | --- |
| Configuration: Corsair / glow Stik / Ugly Stik | 7.3 / 6.5 / 5.3 | 64 / 55 / 35 bitwise watches on packed leaves under frozen roots, 4.2 / 3.6 / 2.3, half of it the parent lookup; 14 Callable roots 1.0; other roots 0.9; deep compares of `identity` and `events` 0.1 |
| Weather, no spatial weather | 2.3 | opening 0.8; 17 roots 1.0; deep compares 0.3 |
| Weather, spatial thermal | 10.2 | deep compares 3.8; 47 nested watches 2.75; 35 roots 1.9 |

So D2 (freezing `identity`, `events` and the weather containers) saves about 0.5 µs without spatial weather and
about 6.5 µs with it. D3 (a write counter) adds at most 2.7–3.5 µs and cannot cover in-place container or packed
writes: on 4.8-beta2 a setter runs for assignments, `set` and `set_indexed`, and not for `d["k"] =`, `p[i] =`,
`append`, `merge` or a write through an alias. `is_same` accepts a Callable rebuilt from the same object and method.
Neither design removes the packed-leaf watches. Holding each frozen packed leaf by reference is sound under the
NK-6p freeze without a new decision and is in work.

**NK-11e — pre-tick answers once.** `FlightSession._session_after_input` returns without asking `_flight_ready()`
and `_state_valid(sim.state)` again when the guard neither crashed nor struck the propeller. With a lake it asks the
NK-6k propeller proof before `_prop_disc_clear`'s whole-lake validation. `finite_fuel_is_active()` is a kept fact of
the frozen aircraft. Five aircraft in six contact cases are byte-identical per tick in four sessions (native and
reference, on and off); the kernel shows one `state_valid` crossing fewer per tick; mutations that reuse a stale
readiness or fuel answer fail. Rejected after measurement: sharing the observer's hull-guard answer (a bitwise
endpoint key costs 1.86 µs against 1.30 µs for the native call) and caching the class check.

**NK-11b — `rotor_momentum`.** `integrate_tick` answers the installed session's own `rotor_momentum` from its prepared
stage in `Dynamics.rotor_momentum`'s operation order and faults a nonfinite value with the callback's reason. It
binds when the session script is the base class, the rpm slot is `AUX_RPM`, and the stage holds the same inertia,
sense and axis bits; the liquid turbine and the helicopter refuse. Takeoff and glide of four aircraft are
byte-identical with no callback call when bound; the overflow fault is identical; a mutation that never faults is
detected. The glow stage decodes rotor inertia and the axis for every profile it prepares.

**Step 5 — the tick context in one call.** `FlightSession._kernel_pre_step` calls
`set_flight_tick(tag, aux, inputs, deflections, body, continuous, time_now, throttle, flags)` instead of
`NativeStage.tick_context` and the family setters; the kernel applies the same setters and decides the preview
capture. A tag, `sim.tick + 1`, ties the context to its tick; `integrate_tick` refuses a context of another tick or
time, and a refused call falls back to the setters. The inventory's inference above was only partly usable: the aux,
body and continuous still cross, because the reference loop reads the context whenever `integrate_tick` refuses or
is not reached. Flag bits: 0 engine running, 1 power cut, 2 step 6's session conditions, 3 a collision world with
proxies, 4 that world valid. A later step takes bit 5 upward and must refuse when the tag does not match.
`_deflections` costs 0.9–2.4 µs cached and 5.5–7.3 µs on a tick where the servos move; it is not ported.

**Step 6 — the clear proof in `integrate_tick`, on by default.** When the post-tick callback is the session's own,
`integrate_tick` proves the contact step clear, skips the callback and writes a tick-tagged marker. The session
applies the callback's clear-path bookkeeping at the top of `_on_sim_stepped`, or of `_on_sim_faulted`. Every other
tick calls the callback in reference order. The binding holds both gear poses; a gear in transit refuses. Five
aircraft are byte-identical with every bookkeeping field in trim, runway, landing, nose-over, lake and gear cycles,
and a fault after the post-tick stage leaves the reference's fields. The
[decision record](../../../decisions/native-execution.md) lets C++ integrate the whole tick "calling any remaining
callbacks in reference order" and keeps the transaction in `Simulation`, which this respects. It does not say that a
skipped callback's side effects may move from before the commit to the start of publication; NK-6u skipped a
callback without side effects. The owner recorded that reading on 3 December, and the switch is now on by default;
off calls the callback on every tick.

**NK-11f — guard coverage.** `_prop_disc` and `_lake_bank_bounds` were not guard roots, so an in-place write to the
propeller disc flew on natively with the installation's disc in the propeller-strike proof, the probe reach and the
clear plan. Both are now guarded session roots (`264bae17c`): a deep compare of the small disc and a bitwise watch
on the bounds, about 0.4 µs per tick in flight by estimate. Six airborne flights written in place (element, resize,
key, replacement, append) refuse the next tick, and the guard table has 1,332 rows. Both production writers prepare
the stage again after assigning, so a legitimate replacement never meets a stale guard. The integrated Windows
library passed the 19 gates, the installed checks and the 52 tests. A mutant that watched the bank bounds twice
instead of the disc passed the 19 gates and failed 44 checks of the guard table. The collision world's proxy bounds,
which the reach
proof binds, cannot be watched by content (6,139 proxies; one deep compare takes 18.9 ms); NK-11h freezes it.

### NK-11h — the session's collision world frozen on acceptance

**Gap.** `NativeStage` copied the proxy bounds into the kernel at installation and afterwards compared only the world
dictionary's identity, the proxies array's identity and its size. A bound written in place would have left the
scenery reach proof (`_scenery_hit`, the clear contact step, the clear marker) answering for stale bounds. The test's
negative control shows it: a proxy moved in place onto the flight path is met by the reference sweep and missed by a
kernel holding the installation's bounds.

**Writers and aliases, by reading.** The world is built by `CollisionWorld.build` (cached as bytes, decoded per call)
or `with_city_obstacles`; callers pass it to `set_collision_world`, which already kept `world.duplicate(true)`. A deep
duplicate detaches packed arrays too, so a caller's alias (`main.gd` keeps `_camera_obstacles`; the companion agent
passes `collision_world()`) cannot reach the session's copy. Inside the session `_collision_world` is only read
(`_scenery_hit`, `_clear_contact_step`, `_has_collision_query`, event validation, damage validation, checkpoint and
log identities); `collision_world()` returns a copy; scenery damage keeps its own `_scenery_damage`. It is replaced by
`set_collision_world`, the macOS automatic context (`NativeStage.install`, the start transaction's rollback, both its
own deep-frozen world) and one test that assigns the field directly. No production writer edits it in place.

**Change.** `set_collision_world` makes the world, its proxies array, every proxy and the bins read-only
(`FlightSession._freeze_collision_world`, test hook `FlightSession.freeze_collision_world`). `_prepare_reach_world`
gives the kernel the bounds only when the world, its proxies array and every proxy are read-only; otherwise the
kernel holds none and every scenery proof refuses (counters `reach_world_preparations`, `reach_world_unfrozen`).
Packed leaves stay writable through an alias: 1,078 bin index lists and 1,697 proxy string lists. No proof reads them,
and the reference sweep uses the bins only to choose candidates, each tested against the frozen bounds; an
out-of-range index written into a bin would make the reference sweep raise a script error, a malformed world.

**Cost at flight setup** (stock world, median of 21, under the shared lock while other jobs ran, so indicative only):
freezing the containers 1.2 ms, the preparation's check of the 6,139 proxies 0.55 ms, against 45 ms for the deep copy
`set_collision_world` already made. A generic deep walk freezing all 160,299 values took 58 ms (14–79 ms across runs);
the containers are all that `CollisionWorld` builds besides scalars, strings and packed arrays.

**Evidence** (Windows workstation, on `381331ef9`, receipt source `7007fa17…`, library `e6d0f13c…`):

- 19 installer gates accepted and the mutant refused; installed checks 7 of 7; all 54 `test_native_*.gd` pass with
  the four known skip lines.
- [`test_native_frozen_world.gd`](../../../../app/tests/test_native_frozen_world.gd), 88 checks, Ugly Stik and
  Corsair. The accepted world is read-only to its bins and a caller's alias cannot reach it; the installation prepares
  it and the kernel proves scenery clear. Routes after installation, each flown against a twin that runs every
  reference sweep: a bin written through an alias keeps the proofs and the flights identical; an equal writable copy
  gets no scenery proof; a frozen replacement through `set_collision_world` is prepared again. A proxy moved 20 m
  ahead of the aircraft, in place with the freeze off and by a replacement with it on, is hit tick for tick as the
  reference sweeps hit it. Unedited 480-tick flights are byte-identical with the freeze on and off (480 scenery proofs
  against none).
- Negative control (the deliberate mutation "skip the freeze but keep trusting identity", test-only): a kernel given
  the writable world's bounds misses the moved proxy and the twins diverge at ticks 241 (Ugly Stik) and 223 (Corsair);
  only the reference meets it.
- [`test_native_guard_call.gd`](../../../../app/tests/test_native_guard_call.gd): four world rows (frozen, a bin alias
  write, an equal writable copy, a replacement), 1,381 rows, 12,476 checks, none failed. The world is not a guard
  root, so the verdict stays true on every one; the scenery proof is given exactly while the world is frozen.
- 39 tests that install a collision world on the reference path (scenery, crash, accident, lake, landscape, RC track,
  airship, multirotor and helicopter sessions, golden flights) pass. Five companion tests fail for a reason outside
  this change: their behaviour manifest does not match `app_root.gd`, `main.gd` and `collision_world.gd`, which this
  change does not touch.

**Not verified:** CI; no timing (soundness only). Linux and macOS qualified the final candidate that contains it
([below](#the-rounds-final-candidate-on-linux-4-december)).

### NK-11a — the electric step plan bound at installation

**Cause.** The native tick integrator called `FlightSession.native_electric_step_plan` on every `_electric_step` tick,
8.3 µs per tick in the [NK-10 row](../NK-10/README.md#first-rows). Three of its four entries are fixed by the guarded
configuration; only the contact count depends on the state.

**Change.** `NativeStage` binds the entries only the guarded configuration decides
(`FlightSession.native_electric_plan_binding`: battery dynamic, combined rotor index, pack supervision) through the new
kernel method `prepare_electric_plan`. The kernel counts the contact pieces itself with `nk::substep_gear_count`, the
NK-6u substep plan's gear on the tick's body and aux. `_supervise_pack` and `_project_electric_stop` stay callbacks.

- *At installation:* `native_electric_plan_enabled`, the session script exactly `res://sim/flight_session.gd`, the step
  policy `Callable(session, "_electric_step")`, aircraft ok, a fixed-wing stage.
- *Every tick:* the policy's object is the bound session and its method `_electric_step`;
  `native_electric_step_enabled` is true; for a dynamic battery the session's NK-6u substep plan is bound and, with a
  gear dictionary, `_rc_track` is empty. Anything else calls the plan as before (`electric_plan_calls`).
- The bound entries come from the aircraft model, a frozen guarded root: replacing the battery mid-flight is refused
  by the configuration guard before the kernel runs (tested).
- Switch `FlightSession.native_electric_plan_enabled` (rebinds through `NativeStage.rebind_tick_answers`); counters
  `native_electric_plan_answers` and `native_electric_plan_eligible`. No ABI change (a new method behind `has_method`,
  three new `tick_stats` keys). No allocation is added on the steady tick; the answered tick drops the plan call's
  state copy.

**Record correction.** Stock gear substeps derive from the gear's stiffness (`aircraft_data.gd`), so the finite-pack
Stik 6S (2) and the Extra 300 (4) count several contact pieces on the runway. The comment in
`test_native_substeps.gd` is corrected; [NK-6u](../NK-6u/README.md) still says no stock gear declares more than one
substep.

**Evidence** (Windows 11, MinGW-w64 GCC 15.2.0, Godot 4.8-beta2; `f1080084a`, which is `264bae17c` plus its record;
binary `480fccc0…`, source `36f3a45e…`):

- Build and mutant build exit 0; 19 installer gates accepted and `negative_control` fails as required; installed
  checks 7 of 7; all 53 `test_native_*.gd` exit 0 with the previous skip lines.
- `test_native_electric_plan`: 68 checks, 0 failed. Stik 6S pack and Extra 300 pack are byte-identical every tick with
  the switch on and off (takeoff, a synthetic three-substep gear, airborne battery exhaustion, landing with the switch
  off for 300 ticks). Native plans equal kernel ticks with 0 plan calls: Stik takeoff 1,440 of 1,440 (728 multi-piece
  ticks), Extra 1,140 of 1,140 (605). With the RC-track overlay 60 of 60 ticks call the plan; a step hook cleared is
  refused 20 of 20; a replaced battery is refused by the guard ("native prepared configuration changed") with 0 kernel
  ticks.
- Two deliberate mutations on disposable builds, both detected: the contact count forced to 1 (16 of 68 checks fail)
  and the `_rc_track` check dropped (2 of 68 fail, the overlay's call counts; the overlay does not change the count on
  the sampled runway ticks, so byte identity alone does not see it). The qualified install was restored and verified
  by hash.
- Rule 4 and 5, Stik 6S pack, 16 blocks of 450 ticks, fingerprints exact, served 100%:

| Regime | Median block delta, µs per tick | Verdict |
| --- | ---: | --- |
| Trim | +5.5 (MAD 1.5) | Pass, 14 of 16 blocks |
| Runway | +5.5 (MAD 1.5) | Pass, 14 of 16 (blocks 0–13 at +3 to +10; blocks 14–15 were disturbed when a Blender render outside the host lock started at 18:56, both arms about 290–300 µs) |

A repeat under that load was void (11 of 16 blocks, most at about 300 µs in both arms).

**Not verified:** CI. The runway row repeated on Linux at 6.0 µs per tick ([below](#the-rounds-final-candidate-on-linux-4-december)); the glow plan
followed in its own step.

### Guard leaf references — packed leaves of read-only parents compared through held references

**Cause.** The configuration guard's largest cost is the bitwise watch on each packed leaf under the
[NK-6p](../NK-6p/README.md) frozen roots (35–64 per aircraft), and about half of each is the parent dictionary lookup
(see the table in the batch record above).

**Change.** When the plan is built, a watch on a packed entry of a read-only parent keeps the entry's own value
(`Watch::held`, [`nk_configuration_guard.hpp`](../../../../research/native-kernel/src/nk_configuration_guard.hpp)). Per
tick `watches_match(..., leaf_refs)` compares that value's current bytes against the expected bytes without the lookup.
Every other watch, and every leaf whose parent is writable or which is not a packed array, keeps the old path.

- *Proof.* A read-only parent cannot replace or erase the entry (NK-6p). Every in-place change of a packed array
  (element write, resize, append, fill, through any alias or a variable taken before the freeze) acts on the one shared
  array the held Variant refers to (probe on 4.8-beta2). The bytes are re-read from the held Variant on every tick.
- The timed method `guards_match_leaf_refs(session)` (a new row) answers as `guards_match` with the held leaves. The
  profile reports `plan_leaf_refs` and `watches_leaf_refs_ns`.
- Switch `NativeStage.native_guard_leaf_refs_enabled` (default on); counters `native_guard_leaf_refs_answers` and
  `native_guard_leaf_refs_eligible`. It applies inside the combined call; off, or with an older library, `guards_match`
  runs.

**Evidence** (Windows, `f1080084a` rebased onto `ea6a73c02` without conflict; binary `5b50f218…`, source `0cad399a…`):

- 19 installer gates accepted and `negative_control` fails as required; installed checks 7 of 7; all 52
  `test_native_*.gd` pass with the previous skip lines.
- `test_native_guard_call`: 1,377 rows (718 refused), 12,430 checks, 0 failed. On every row the kernel's leaf-reference
  call equals its combined call, and `NativeStage` answers alike with the switch on and off. New rows resize, append
  to and fill the frozen aircraft, hull contact and lake packed leaves through an alias.
- Deliberate mutation (hold a copy instead of the reference; disposable build, all 19 gates still accepted): the table
  fails 156 checks, on the frozen aircraft, hull and lake alias, resize, append and fill rows.
- Profile on the shared lock (indicative): the tight-loop watch loop is 1.0–6.5 µs shorter with 64, 55 and 35 held
  leaves (Corsair, glow Stik, Ugly Stik).
- Rule 4 on this workstation **did not resolve**. The run held the exclusive lock but a Blender process outside it
  disturbed the host (MAD 5–6.5 µs against 0–1.5 µs on an idle host). Median block delta, switch off minus on: Corsair
  trim 5.50 µs per tick (MAD 6.50, same sign 15 of 16, kernel self time 5.44 µs lower); Ugly Stik trim 2.75 (MAD 5.00,
  11 of 16, kernel self 2.17 µs lower). Rule 4 fails on dispersion; rule 5 served 100%; fingerprints exact.

**Rule 4 on Linux** ([below](#the-rounds-final-candidate-on-linux-4-december)): 4.0 µs per tick on the Corsair and 2.0 on the Ugly Stik in trim, MAD 0,
16 of 16 blocks. **Not verified:** CI.

### The clear marker on by default

`FlightSession.native_clear_marker_enabled` has defaulted to true since the owner's decision of 3 December (the
decision and its condition are in the [decision record](../../../decisions/native-execution.md); the step 6 paragraph
above describes the mechanism). No kernel, proof or marker change. Two tests that assert the callback path itself turn
the marker off on the sessions concerned, assertions unchanged: `test_native_method_stats` (the post-tick callback's
kernel re-entry) and `test_native_frozen_configuration` (the kept lake validity is filled by the callback's contact
step).

**Evidence** (Windows, receipt source `32b936e0…`, library `49c578d5…`):

- 19 installer gates accepted and the mutant refused (140,771 compared); installed checks 7 of 7 after the
  method-stats fix (the first run failed on it, 3 checks).
- 52 `test_native_*.gd`: 51 passed on the first run with the known four skip lines (`endpoint_facts` 1, `pre_step` 1,
  `tick_driver` 2); `frozen_configuration` failed 2 checks before the fix above.
- The marker parity test, copied to leave the shipped default untouched and run against the switch off: five aircraft
  in trim, runway, landing, nose-over, lake and gear, 0 mismatched ticks, 285 checks pass.
- 64 other tests that read the contact counters or spy the callbacks, and the session partition list: 57 pass; 7 fail
  for reasons independent of the switch (the companion behaviour-source manifest is stale for `app_root.gd`, `main.gd`
  and `collision_world.gd`; the twin porter local region; a fixed-gear legacy oracle argument; `test_prop_strike`'s
  twin porter strike at tick 257 on the GDScript reference backend, identical with the switch off).
- `test_verification.py`: the 11 pre-existing Windows failures, none added.

### NK-11i — the weather containers frozen and proved by identity

**Writers, by reading.** Each provider's `_apply_config` assigns its containers: `WindField._config` (a deep copy of
the validated configuration) and `_atmosphere` (a fresh dictionary from `Atmosphere`), `WindSpatialField._config`,
`WindThermalField._config`. It runs from `_init` (defaults) and the static `build`, before the provider is installed;
tests call it on fresh counting providers. No member aliases into these containers and no accessor returns one
(`configuration()`, `atmosphere()` and `identity()` return copies). The helicopter's publication rollback replaces a
provider value only when it differs from its guard copy. No other writer in `app/` outside tests.

**Change.** `NativeStage.prepare` freezes the four containers (`NativeWeather.freeze_providers`, test hook
`NativeWeather.freeze_weather_containers`) right after the NK-6p freeze, once the kernel accepted the stage, for both
families. `nk_weather_guard.hpp` builds two plans at preparation: with the frozen rule (a root read-only all the way
down needs no snapshot; an entry of a read-only container no watch unless it is a packed array) and without it
(the plan before NK-11i). `NativeStage.native_weather_frozen_enabled` selects one (kernel
`set_weather_frozen_roots`); switching swaps plans and reads no live state. Counters (`weather_frozen_stats`): guard
passes that proved a frozen root by identity (`native_weather_frozen_answers`) and passes with a frozen root
available whatever the switch (`native_weather_frozen_eligible`); the profile reports `plan_frozen_roots`.
`VehicleModel.identity` and `events` stay unfrozen: their containers come from the propulsion runtime's prepared
dictionary, whose other holders were not traced, for 0.1 µs.

**Evidence** (Windows workstation, on `42a2d31c3`, receipt source `32468261…`, library `c96e3235…`):

- 19 installer gates accepted and the mutant refused; installed checks 7 of 7; all 55 `test_native_*.gd` pass with
  the known skip lines; the research weather test (1,598 checks) passes.
- [`test_native_frozen_weather.gd`](../../../../app/tests/test_native_frozen_weather.gd), 147 checks: glow Stik,
  Corsair and Ugly Stik in gusty, calm and spatial-thermal weather fly 1,200 ticks byte-identical in three sessions
  (frozen with the rule on, frozen with the rule off, freeze off). Frozen, every container is read-only all the way
  down and the plan proves 2 roots (4 with spatial weather) by identity on 1,200 of 1,200 passes; none with the rule
  or the freeze off. A helicopter in gusty weather, frozen and not, flies identically through a reset whose
  publication rollback keeps the frozen containers.
- [`test_native_guard_call.gd`](../../../../app/tests/test_native_guard_call.gd): frozen tables freeze the weather
  too and replace each frozen root by an equal writable copy (refused); writable tables keep the in-place rows; every
  row answers alike with the rule on and off. 1,388 rows, 13,927 checks, none failed. `test_native_guard_leaves`
  turns the weather freeze off for its in-place edits (185 checks).
- Deliberate mutation (disposable build: the plan trusts identity for every root container): it passed the 19
  gates and failed 8 table checks (in-place writes to a writable field, spatial and thermal `_config` accepted),
  2 guard-leaves checks and 18 frozen-weather checks.
- `weather_guard_profile` per pass, rule on against off on one binary, under the shared lock while other jobs ran
  (ratios only): spatial-thermal weather 3.3–3.6 against 10.5 µs (deep compares 3.9–4.0 µs to 0, plan watches 82
  to 35); calm and gusty 1.9–2.0 against 2.3–2.7 µs.

**Rule 4 on Linux** ([below](#the-rounds-final-candidate-on-linux-4-december)): 2.0 µs per tick in calm weather on two aircraft. **Not verified:**
rule 4 in spatial weather (`session_probe.gd` and `switch_ab.py` have no weather option); CI.

### NK-11a — the glow step plan bound at installation

**Cause.** The native tick integrator called `FlightSession.native_glow_step_plan` on every `GlowFlight.step` tick,
13.4 µs per tick in the [NK-10 row](../NK-10/README.md#first-rows), and decoded the returned plan each time.

**Change** (`42a2d31c3`). `NativeStage` binds what only the guarded configuration and the prepared evaluator decide
(`FlightSession.native_glow_plan_binding`, kernel `prepare_glow_plan`): the recording events' definitions, the
unusable reserve, the `GlowFlight` script, a copy of the installation identity, and the prepared evaluator with its
finish terms. The steady finish's per-tick conditions reach the kernel as `set_flight_tick` flag bits
(`FlightSession._native_glow_bits`); where the tick tag does not match, the kernel reads the same conditions from the
session. The plan is fetched only on a tick where an event fires, for its transitions and ledger; a plan whose events
differ from the bound ones hands the whole tick to the reference. Switch `FlightSession.native_glow_plan_enabled`;
counters `NativeStage.native_glow_plan_answers` and `_eligible`; test hook `native_glow_steady_flags_enabled`.

**Evidence.** Windows, on `381331ef9`, library `0fe2df79…`: 19 installer gates, installed checks 7 of 7, 54 native
tests; [`test_native_glow_plan.gd`](../../../../app/tests/test_native_glow_plan.gd) 299 checks. A deliberate mutation
(the steady flags ignore the per-tick bit) fails 16 of them. Rule 4 on Linux: [below](#the-rounds-final-candidate-on-linux-4-december), 21.0–23.0 µs
per tick. The flags against the kernel's own reads show no difference at that host's resolution.

### NK-11g — the glow finish answered with the engine off

**Cause.** A runway start leaves the glow engine off; the steady finish answer (NK-6n) excluded those ticks, so
`GlowFlight.finish` ran in GDScript on every one: 94.2 µs of callbacks on the glow Stik's runway row, the largest
bucket of any [NK-10 row](../NK-10/README.md#linux-host-rows-3-december).

**Change** (`87daf46ef`). With the engine off, `finish` cuts the start store (`Life.cut`: running false, stop reason
"cut", fuel transport 0) after reading `was_running`. When the start store is already stopped by a cut, that cut
changes only its fuel transport, which `_accepted_validated` reads nowhere but its state check, and no stop is
published: every field `finish` writes equals the steady answer. `nk::glow_steady_finish` therefore answers an
engine-off tick whose start store has running 0 and reason "cut", and refuses every other. Each rest still runs one
GDScript `finish`, the tick that turns `not_started` or another stop reason into "cut", as do ticks that locate an
event. Switch `FlightSession.native_glow_engine_off_enabled`; counters `NativeStage.native_glow_engine_off_answers`
and `_eligible`; an older library is never offered engine-off terms.

**Evidence.** Windows, on `42a2d31c3`, library `c274b26d…`: 19 installer gates, installed checks 7 of 7, 57 native
tests. [`test_native_glow_engine_off.gd`](../../../../app/tests/test_native_glow_engine_off.gd), 142 checks on four
glow aircraft: a direct comparison of the kernel's answer with `finish` over random and boundary stores (974
answered, none mismatched, none answered that was not stopped by a cut), and session pairs with the switch on and
off, byte-identical every tick, parked, dead-stick and after a fuel stop, on the flag route, the kernel-read route
and the unbound-plan route. The 61FX answers 1,439 of 1,440 parked ticks. A deliberate mutation (the cut check
dropped) fails 28 checks. An independent read of `finish`, `Life.cut` and `_accepted_validated` against the kernel
found no defect. Rule 4 on Linux: [below](#the-rounds-final-candidate-on-linux-4-december), 58.0–59.0 µs per tick on the runway.

**Not covered:** an event transition while the engine is off, and a checkpoint restore in the middle of an
engine-off run. Reference behaviour noted, not changed: with the engine off, `finish` raises a script error instead
of failing cleanly when the start store fails its state check, because `Life.cut`'s failure has no `state`; accepted
stores never carry such a value and the kernel refuses that store either way.

### The round's final candidate on Linux, 4 December

uranio (Ryzen 5 5500, guest with the locked `g++` 13.3.0), commit `87daf46ef`, source `27a6bf33…`, library
`b780d8c2…`, one guard session with no other load in the guest. The same commit qualified on Windows (library
`b7a38228…`, 58 native tests) and on the M1 (`ci_macos.py`, library `7934cd90…`; the five app tests new in this
round skip on macOS, so its coverage of them is the oracle gates and the installed checks).

**Qualification.** 19 installer gates accepted and the mutant refused; installed checks pass; all 58
`test_native_*.gd` pass with the known skip lines (endpoint facts 1, pre-step 1, tick driver 2, the Mac start guard's
flights 1). The candidate flies the fingerprints of `ea6a73c02` in ten regimes (Corsair, Ugly Stik, glow Stik 61FX,
finite-pack electric Stik and Avanti, trim and runway), 14,400 ticks each.

**Rule 4 and rule 5**, `switch_ab.py`, 16 blocks of 450 ticks, switch off as B, µs per tick saved (MAD); four null
runs gave a median of 0 and resolve about 1 µs. Fingerprints are exact in every row.

| Switch | Flight | Saved, µs per tick | Blocks | Served |
| --- | --- | --- | --- | --- |
| Glow plan | 61FX trim, two runs | 21.0 (0), 21.0 (1) | 16/16 | 100% |
| Glow plan | 61FX runway, two runs | 23.0 (0), 22.0 (0) | 16/16 | 100% |
| Engine-off finish (NK-11g) | 61FX runway, two runs | 59.0 (0), 58.0 (1) | 16/16 | 100% |
| Engine-off finish | 61FX trim | 0.0 (0) | none | no eligible tick: the engine runs |
| Electric plan | finite-pack Stik runway | 6.0 (0) | 16/16 | 100% |
| Guard leaf references | Corsair trim / Ugly Stik trim | 4.0 (0) / 2.0 (0) | 16/16 | 100% |
| Weather freeze (NK-11i), calm | Corsair trim / 61FX trim | 2.0 (0) / 2.0 (0) | 15/16, 16/16 | 100% |
| Glow steady flags against reads | 61FX trim, two runs | 0.0 (0) | none | not resolved |

The weather freeze saves more than the tight-loop profile predicted for calm weather (about 0.5 µs); one run each.
Spatial weather could not be timed: the harness has no weather option.

**The sum.** Ten switches moved together, all on against all off: the five of the
[3 December batch](#batch-of-3-december-guard-call-pre-tick-answers-rotor-momentum-tick-context-clear-marker) plus
the glow plan, the electric plan, guard leaf references, the weather freeze and the engine-off finish. Two runs per
cell, each 16 of 16 blocks, µs per tick saved; in brackets the tick with all on and all off.

| Aircraft | Trim | Runway |
| --- | --- | --- |
| Corsair | 39.25, 40.5 (120 / 160) | 39, 38 (129 / 168) |
| Glow Stik 61FX | 50.5, 52.5 (119 / 170) | 101.25, 102.5 (125 / 227) |
| Avanti (rotor momentum not bound) | 28, 30 (112 / 141) | 29, 28.25 (117 / 146) |
| Electric Stik, finite pack | 31, 32 (118 / 149) | 28, 27 (134 / 162) |
| Ugly Stik | 23, 22.75 (93 / 117) | 22, 22 (104 / 127) |

Each cell equals the five-switch figure of 3 December plus the single-switch rows above. The clear marker serves
97.47% on the Corsair in trim (scenery reach), as before. The tick at its shipped defaults is in the
[NK-10 final rows](../NK-10/README.md#final-rows-4-december).

## Not determined by reading

- The split of each guard's time by category.
- Whether an assignment inside a class always calls its setter on Godot 4.8 (D3).
- Whether `is_same` accepts a Callable reassigned to an equal one, as `_sync_post_step` does mid-flight.
- The in-flight writers of `environment.surfaces`, the simulation's `mass`, `inertia` and `gravity`, and the vehicle's
  `identity` and `events`.
- Whether the glow stage decodes rotor inertia and axis for every glow profile.
- The cost of `_deflections` and whether porting it pays.
