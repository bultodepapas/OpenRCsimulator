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
checks and the 52 tests, and flies the fingerprints of `45ed897d5` in ten regimes. macOS and CI are not verified.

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
library passed the 19 gates, the installed checks and the 52 tests; a deliberate mutation of this change is still
to be run. The collision world's proxy bounds, which the reach
proof binds, cannot be watched by content (6,139 proxies; one deep compare takes 18.9 ms). Freezing the session's
private `_collision_world` needs an owner decision.

## Not determined by reading

- The split of each guard's time by category.
- Whether an assignment inside a class always calls its setter on Godot 4.8 (D3).
- Whether `is_same` accepts a Callable reassigned to an equal one, as `_sync_post_step` does mid-flight.
- The in-flight writers of `environment.surfaces`, the simulation's `mass`, `inertia` and `gravity`, and the vehicle's
  `identity` and `events`.
- Whether the glow stage decodes rotor inertia and axis for every glow profile.
- The cost of `_deflections` and whether porting it pays.
