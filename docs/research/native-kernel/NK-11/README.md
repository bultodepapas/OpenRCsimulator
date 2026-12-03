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

Step 6 skips the session's own post-tick callback and defers its bookkeeping. Confirm it against "calling any
remaining callbacks in reference order" in the [decision record](../../../decisions/native-execution.md); NK-6u is
the precedent.

## Not determined by reading

- The split of each guard's time by category.
- Whether an assignment inside a class always calls its setter on Godot 4.8 (D3).
- Whether `is_same` accepts a Callable reassigned to an equal one, as `_sync_post_step` does mid-flight.
- The in-flight writers of `environment.surfaces`, the simulation's `mass`, `inertia` and `gravity`, and the vehicle's
  `identity` and `events`.
- Whether the glow stage decodes rotor inertia and axis for every glow profile.
- The cost of `_deflections` and whether porting it pays.
