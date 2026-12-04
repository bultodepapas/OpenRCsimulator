# NK-13 engineering-baseline audit

*Read from `main` at `45ed897d5` on 2026-12-03; the helper scripts and logs it names are not kept. The [allocation batch](README.md) has since closed section 1's stage, family-result and integration allocations (A1 to A3), the four `thread_local` vectors (table B), the default `events` Array and the `stage_guard_collapsed` repack (table C), the posed-ground copy, the `-Wshadow` finding at `nk_stage.hpp:395`, and the counter build (A5, A6, Windows only). Still open: the glow plan decode (NK-11a), the other warning sites, the CI jobs, the thread contract, the reproducible library, the file split and a Linux or macOS probe.*

Static audit of the open NK-13 items on `main` at 45ed897d5 (`D:\OpenRC\nk-read`, read only). No repository edit, no library
build, no Godot run. One syntax-only compile and one `-S -o /dev/null` compile of `nk_kernel.cpp` ran under the shared host
lock (no object written). Line numbers below are in `research/native-kernel/src/` unless a path is given.

Change classes used in every patch plan:

- **source only**: kernel sources or `app/`; rides the next kernel binary like any source change.
- **builder/lock**: `toolchain-lock.json`, `build.py`, `build_windows.py`, `build_macos.py` or the shared builder. Changes
  `lock_sha256`/`builder_sha256` and invalidates every platform's receipt and in-flight qualification.
- **diagnostic build only**: `--define` builds (`build_windows.py --define`), `devtools.py` modes, CI jobs and harnesses
  that never install. `devtools.py` is not in any receipt or harness hash (`build.py:1183-1185`, `build_windows.py:87`).

The builder/lock changes are collected in [one batch](#builderlock-batch-land-once) at the end.

Files here: `warnings_census.sh`, `warnings_census_extra.sh` (compiles), `warnings-raw.log` (plan flags, syntax-only),
`warnings-o3.log` (plan flags, full -O3 middle end), `warnings-sign.log` (+`-Wsign-conversion`), `binding_census.py` and
`bindings.tsv` (bound methods by domain).

---

## 1. Allocations on the steady tick

### What a steady tick calls

Per-tick kernel methods (union of the seven NK-10 rows): `integrate_tick`, `pre_step`, `set_tick_context`,
`set_power_context` / `set_glow_context` / `set_preview_context`, `configuration_guard_matches`, `weather_guard_matches`,
`state_valid` (×3), `scenery_state_valid`, `arrays_finite`, `inertia_cached`, `contact_reach`, `stage_contact_clear`,
`stage_guard_collapsed`, `stage_hull_guard`, `stage_prop_strike_clear`, `stage_liquid_store_valid`,
`stage_liquid_terminal_quiet`, `stage_glow_mass_check`. Helicopters do not use `integrate_tick` (`nk_kernel.cpp:3587`
refuses `heli_stage_ready_`); GDScript integrates and calls `stage` four times per tick.

Stage evaluations per tick: 4 with one piece (joint stage + k2..k4, `nk_tick.hpp:128-151`), `4n` with `n` substeps
(`nk_tick.hpp:155-174`), plus one more on a steady glow tick (`glow_firing_at`, `nk_kernel.cpp:4067`).

### A. C++ heap allocations (counted by `operator new`)

Per **stage evaluation** (`nk::stage_evaluate`, `nk_stage.hpp:256`). Every site below allocates on every call because the
result is returned by value and move-assigned into `tick_stage_result_`/`current` (`nk_kernel.cpp:3233`), so no buffer
is ever reused.

| Site | When | Count per stage |
| --- | --- | ---: |
| `rates` local, `rates.assign(speed_count)` (`nk_stage.hpp:354`, `nk_wheels.hpp:180`) | every wheeled aircraft, airborne too (assign precedes the reach check) | 1 |
| `out.derivative` built by `push_back`/`insert` (`nk_stage.hpp:442-443` electric, `452`/`470` prescribed, `472`) | electric, prescribed | 2 |
| `out.derivative.resize(expected)` (`nk_stage.hpp:407`) | continuous wash pieces | 1 |
| `GlowStageResult::derivative.reserve` (`nk_glow_stage.hpp:322-324`) then copy `out.derivative = result.derivative` (`nk_stage.hpp:370`) | glow | 2 |
| `LiquidStageResult::derivative.reserve` (`nk_liquid_stage.hpp:151-156`) then copy (`nk_stage.hpp:421`) | liquid | 2 |
| `preview_wheel_rates = rates` (`nk_stage.hpp:435`, `467`) | liquid gas / prescribed coupled, captured joint stage only | 1 per tick |
| `ElectricStagePoint::rates` (`nk_electric_stage.hpp:47` OCV assign; `nk_pack_ecm.hpp:316` pack, moved at `:50`) | dynamic battery | 1 |
| `retractable_drag` returns `std::vector` of 6 (`nk_retractable.hpp:74`, used `nk_stage.hpp:190`) | retractable gear not fully up | 1 |
| `ge` in `aero_loads` (`nk_aero.hpp:959-960`, assign at `:173`) and `spatial_aero_loads` (`nk_wake_spatial_aero.hpp:137-138`) | inside ground-effect reach (rolling, low pass) | 1 |
| `legacy` (`nk_stage.hpp:202`, `nk_legacy_ground.hpp:209`) | legacy gear touching | 1 |
| `active` (`nk_hull.hpp:322`) | live-mass hull (liquid, glow) within reach | 1 |

Resulting **steady airborne** counts, one piece (static estimate; the probe below must confirm):

| Regime | Stage (×4) | Integration path | Total per tick |
| --- | ---: | --- | ---: |
| Unpowered prop, wheels | 4 | 0 (`tick_rk4_step_at` uses `tick_rk4_`) | **4** |
| Electric, fixed source | 12 | `tick_event_advance`: `probe.state`, `evaluation` (`nk_tick.hpp:220`, `238`, `307`) = 2 | **≈14** |
| Electric, finite pack | 20 | `tick_battery_advance`: `state` `:616`, `trial.state`, `evaluated` `:438`, `probe.state`, `evaluation` ≈ 5 | **≈25** |
| Liquid | 12–16 (+1 preview) | 0 | **≈13–17** |
| Glow | 12 + 3 (`glow_firing_at`) | `decode_glow_plan` ≈ 8 (vectors `:3349-3350` grow 1→2→4 twice; `"main_tank_unusable"`, `"fuel_tank_unusable"` exceed the 15-byte SSO, built and copied) + `resource_advance` ≈ 11 (`nk_tick.hpp:1015-1016`, `1019`, `1024-1025`, `844-845`, `881`, `1041`) | **≈34** |
| Prescribed | 12 (+1 preview) | 0 | **≈13** |

**Rolling** adds per stage: `ge` 1, retractable drag 1 (while extended), and the integration path adds `current`/`k1`
(`nk_tick.hpp:157-158`) or the event locator's `current`/`located`/`probe`/`evaluation` (`nk_tick.hpp:374-375`).
Everything is multiplied by `4n` stages with `n` substeps. Event paths (locator roots, battery crossing, glow
crossings) allocate more (`nk_tick.hpp:336`, `464`, `479`, `661`, `709-713`, `925-934`, `1042`, `1063-1114`); they are
event-only and not required by the steady-tick gate.

Zero-allocation sites already in place: `tick_combined_`/`tick_first_`/`tick_next_`/`tick_rk4_` members
(`nk_kernel.cpp:1139-1141`), `pre_scratch_`/`pre_out_` reserved at preparation (`nk_kernel.cpp:1996-1999`),
`tick_.ground_anchors`/`wheel_speeds` (`nk_stage.hpp:88-91`), guards (comparisons only), `contact_reach_` (`find`
only, `nk_contact_reach.hpp:210`), `substep_count`. `pre_step` itself allocates nothing after the first tick except
`scratch.ge`, which grows once.

### B. `static thread_local` and function-local statics

Only four `thread_local` sites exist; the plan's "aero" has none (only an empty `static const` vector).

| Site | Type | Size behaviour | Accessed |
| --- | --- | --- | --- |
| `nk_stage.hpp:222` `wheel_loads` | `vector<R>` | `clear()` each call, `assign(6)` on contact: grows once to 6 | every stage of a wheeled aircraft |
| `nk_hull.hpp:153` `points_ned` | `vector<array<R,3>>` | `clear()`, `push_back` per hull point when a lake is present: grows once to the point count | soft hull within reach |
| `nk_hull.hpp:154` `samples` | `vector<LakeCover>` | as above | as above |
| `nk_liquid_stage.hpp:79` `overflow` | `vector<R>` | `resize(resource_count)` only above 16 resources: grows once | declared before its `if`, so touched on every liquid stage |

None allocates in steady state. On MinGW each access costs two `__emutls_get_address` calls (guard and object),
because GCC there uses emulated TLS (probe: `static thread_local std::vector` compiles to `call __emutls_get_address`
twice). The first access on a new thread mallocs the TLS block. Being thread-local they are shared by every kernel
instance on the main thread; no re-entry between `wheels_evaluate` and its reads is possible (no callback inside
`stage_evaluate`), so this sharing is safe today.

Immutable function-local statics (`static const` StringNames throughout `nk_kernel.cpp`, `kNoLake` `nk_stage.hpp:139`,
`kNoGround` `nk_aero.hpp:663`, `kNoTurbulence` `nk_helicopter_binding.hpp:394`, `engine` `nk_kernel.cpp:2033`) cost one
acquire load per call and allocate nothing after initialization.

### C. Godot allocations inside `integrate_tick`

Engine facts used (Godot 4 core, not verifiable from this tree): `Array()`/`Dictionary()` allocate their private
block on construction; boxing a packed array into a `Variant` allocates a `PackedArrayRef`; Dictionary insertion
allocates hash storage; packed-array `resize`/`duplicate`/`append_array` allocate a buffer. Variant copies of
`Array`, `Dictionary`, `Callable`, `String`, `StringName` and packed arrays only add references.

**Required by the reference's own return value** (`nk_kernel.cpp:3956-3962`): `out` Dictionary and its entries; buffers
from `tick_slice` for `state` (`:3920`) and `continuous` (`:3942`); `pack(loads)` (`:3961`); `tick_events` Array
(`:3866`); one boxing per packed entry. With a post-tick filter: `filtered.duplicate()` (`:3940`), `state.duplicate()`,
`continuous.duplicate()`, the joint slice and the argument Array (`:3926-3932`); with `block_aux`,
`accepted_aux.duplicate()` (`:3949`). These mirror `simulation.gd:633-654` and `:691-694` and the NK-11 aliasing rule.
`pre_step`'s returned array (`nk_kernel.cpp:2038-2041`) is likewise required.

**Avoidable** (all per steady tick):

| Site | What | Owner |
| --- | --- | --- |
| `nk_kernel.cpp:3611` | `get_bound_arguments()` builds an Array | NK-11a binds it at installation |
| `nk_kernel.cpp:3617`, `3295-3352` | glow plan Dictionary from GDScript, then `strip_edges` Strings, `String("falling")` temporaries, three `utf8()` CharStrings per event (godot-cpp allocator) | NK-11a |
| `nk_kernel.cpp:3627-3630` | electric `planned_state = state.duplicate(); append_array(...)`, boxed for the plan callback | NK-11a |
| `nk_kernel.cpp:3657` | `aux` boxed for `rotor_momentum` | NK-11b |
| `nk_kernel.cpp:3762-3765` | steady glow finish builds `{state, events: Array()}` only to unpack it at `:3871` | NK-13 (write `tick_next_` from `glow_finish_out_` directly) |
| `nk_kernel.cpp:3371` | `result.get(k_events, Array())` constructs a default Array on every call | NK-13 (`Variant()` default) |
| `nk_kernel.cpp:3928` | `accepted_body.duplicate()`: `accepted_body` is a fresh slice the kernel never reads again before `:3940` replaces it | NK-13 (pass the slice itself; same aliasing guarantee) |
| `nk_kernel.cpp:3825` | `pack(tick_next_)` for pack supervision | stays a callback (NK-11b) |
| `nk_kernel.cpp:2233` via `2108` | `stage_guard_collapsed` packs `compressions_scratch_` into a new array to read it back | NK-13 (read the scratch directly) |

Per-tick work that allocates nothing but costs time (source only, low priority): `set_tick_context` copies the whole
`GroundContext` (surface table, lake shoreline/bank/profile) into `tick_.posed_ground` on every tick of a retractable
aircraft (`nk_kernel.cpp:3059-3060`); `retractable_pose` copies the gear again (`nk_retractable.hpp:51-53`,
`nk_pre_step.hpp:267`). The helicopter stage builds four `StringName`s from C strings on every call
(`nk_helicopter_binding.hpp:398-401`; 16 global-table lookups per tick); `stage_dictionary` already uses statics
(`nk_kernel.cpp:3162-3184`).

### D. Patch plan (allocations)

All **source only** unless marked. Order keeps each step independently verifiable by the existing oracles (≥10,000
stage states, trajectory v2) plus the probe of step A6.

1. **A1 Stage scratch.** Add `nk::StageScratch` beside `stage_` (not inside the const `StageModel`, which
   `prepare_stage` moves in at `nk_kernel.cpp:3021`): `rates`, `wheel_loads`, `ge`, hull `points_ned`/`samples`/`active`,
   liquid `overflow`, family `derivative` buffers, preview rates. Reserve at `prepare_stage` from the layout
   (`value_count`, `wheel_count`, `stations + 2`, hull point count, resource count). Change
   `StageResult stage_evaluate(...)` to `bool stage_evaluate(..., StageResult &out, StageScratch &)` with
   `out.derivative.clear()` at entry; make `current` (`nk_kernel.cpp:3653`) a member. Remove the three
   `thread_local`s and pass the scratch down (`hull_loads`, `liquid_trial_properties`, `stage_ground`).
2. **A2 Family results.** `GlowStageResult`, `LiquidStageResult`, `ElectricStagePoint`, `PackEcmPoint`,
   `OcvBatteryPoint`: write into caller-supplied buffers or return a fixed-capacity array (continuous size is bounded:
   glow 19 + wheels, ≤ 64). `retractable_drag` returns `std::array<R,6>` plus a state (empty / NaN / loads).
   Keep every push/insert order; this changes storage, not arithmetic.
3. **A3 Integration scratch.** Extend `TickRk4Scratch` (or a sibling) with the `current`, `k1`, `probe`, `evaluation`,
   `state`, `trial`, `start_values`/`end_values`/`start_enabled`, event-pointer and `ResourceTrial` buffers used by
   `tick_rk4_substeps`, `tick_event_advance`, `tick_locate_substeps`, `tick_battery_*` and `resource_advance`
   (`nk_tick.hpp` lines in section A). `ResourceEvent::id/type/unit` become an enum plus `const char *` into a static
   table (the three admitted ids are fixed, `nk_kernel.cpp:3342-3345`); decode into member vectors cleared per tick.
4. **A4 Godot temporaries.** The four NK-13 rows of table C, plus static `StringName` keys in `heli_stage`.
5. **A5 Probe hooks (source only, compiled out).** `NK_ALLOC_PROBE_*` macros in `outside_begin`/`outside_end`
   (`nk_method_timing.hpp`) and around `integrate_tick`, expanding to nothing unless `NK_ALLOC_PROBE` is defined. With a
   reproducible build (section 4) the production DLL hash must not change; that proves the hooks are inert.
6. **A6 Counter build (diagnostic build only)** — see below.
7. **A7 CI (diagnostic build only).** A job builds `build_windows.py --define NK_ALLOC_PROBE=1` (existing, never
   installable) and runs the probe harness; a Linux variant through a new `devtools.py --mode allocprobe`.

NK-11a/b remove the plan and callback allocations; A1–A4 do not depend on them and do not touch callback order.

### E. The diagnostic allocation counter

Two counters, both opened only on the thread that entered `integrate_tick` (or any `NK_TIMED` method), with a depth
counter so re-entry (`post_tick` → `stage_contact_clear`) counts as kernel code and bracketed outside calls count
separately:

1. **C++ `operator new` in the extension** (the plan's must-be-zero number). Under `#ifdef NK_ALLOC_PROBE`, define the
   replaceable `operator new`/`new[]`/nothrow/aligned variants in `nk_kernel.cpp` (the unit must stay single: the
   SConstruct globs `*.cpp`, and `kernel_compile_commands` expects exactly the kernel units, `build.py:292-317`).
   - **MinGW**: the DLL links `-static-libstdc++` (`link-command.json`); a definition in the object wins over
     `libstdc++.a`'s `new_op.o`, and every `std::` container in the DLL then calls it. `-Wl,--wrap=malloc` does not
     work: the DLL imports `malloc` from `msvcrt.dll` (`__imp_malloc`), which `--wrap` does not redirect.
   - **Linux GCC**: same replacement; with `-fvisibility=hidden` it binds the kernel's own calls. `RTLD_DEEPBIND` is
     irrelevant here because the definition is inside the DLL.
2. **Godot allocator.**
   - godot-cpp side (`memnew` → `operator new(size_t, DefaultAllocator)` → `Memory::alloc_static` →
     `godot::gdextension_interface::mem_alloc2`, `godot-cpp/src/core/memory.cpp:37-41`, `:105-107`): swap the
     writable function pointers `mem_alloc2`/`mem_realloc2`/`mem_free2` (`gen/src/gdextension_interface_loader.cpp:274`)
     for counting trampolines in the diagnostic initializer. This counts `CharString`, godot-cpp templates and
     `memnew`, but not engine containers. (`-Wl,--wrap=_ZN5godot6Memory12alloc_staticEyb`, `...Emb` on Linux, is an
     equivalent link-time alternative.)
   - Engine side (`Array`, `Dictionary`, `Variant` boxing, packed buffers): allocated inside the engine executable.
     **Windows**: the pinned `Godot_v4.8-beta2_win64.exe` is MinGW-built and imports `malloc`, `calloc`, `realloc`,
     `free`, `_aligned_malloc` from `msvcrt.dll` (its import table). The diagnostic initializer patches those IAT
     slots of `GetModuleHandleW(nullptr)` with counting trampolines. **Linux**: an `LD_PRELOAD` shim forwarding to
     `__libc_malloc` etc. counts engine mallocs; the kernel finds its `nk_alloc_probe_*` entry points with
     `dlsym(RTLD_DEFAULT, ...)`.
   - Counting state must not use `thread_local` on MinGW (emutls mallocs on first touch, which would recurse into the
     hook): use a global `std::atomic<uint32_t>` owner thread id (`GetCurrentThreadId()` / `gettid`) and atomic counts.
3. **Report and test.** A diagnostic-only `alloc_probe_stats()` (or two extra columns in `method_stats`) returns per
   method: `new_self`, `new_outside`, `engine_self`, `engine_outside`. Harness `research/native-kernel/alloc_probe.gd`
   (or a `trajectory.gd` option): trim case, 2,400 warm-up ticks, 960 measured, for an unpowered, a fixed-source
   electric, a finite-pack electric, a liquid, a glow and a prescribed aircraft. Assertions: `new_self == 0` on every
   measured tick of `integrate_tick` and of each per-tick method; `engine_self` equals the documented contract floor
   for that family (pin the number from the first run; a change fails). Rolling cases report only until A1–A3 land,
   then assert too. **Negative control**: `-DNK_ALLOC_PROBE_CONTROL` adds one `std::vector<int>(1)` in
   `integrate_tick`; the harness must fail with that method named.

---

## 2. Thread contract

### Every off-main path that reaches a kernel object

Searched `app/audio`, `app/sim`, `app/render`, `app/statistics` (and all of `app/`) for `Thread`, `WorkerThreadPool`,
`AudioStreamPlayback` subclasses and `_mix`. Kernel instances are created in `audio/flight_audio.gd:428`,
`audio/glow_audio_state.gd:95` (a **static** instance), `audio/glow_voice.gd:454`, `audio/ground_audio_model.gd:303`,
`render/projected_shadow.gd:607`, `render/crash/wreck.gd:244`, `statistics/detector.gd:632`,
`statistics/fixed_wing_adapter.gd:43` and `sim/native_stage.gd`. Worker threads exist in `audio/glow_audio_pump.gd`,
`sim/launch_trim_job.gd` (pure `CruiseTrim`, no kernel), `sim/trace_chunk_store.gd`, `statistics/writer.gd` (file
commit), `debug/debug_bridge.gd:1215` (image save), `ui/aircraft_creator.gd:614`, `render/sun/skyline.gd`,
`render/auto_calibration.gd`, `scenery/ambience_player.gd`. None but the glow pump touches a kernel object.

| Thread | Instance | Members read/written | Main-thread mutators of the same members | Synchronization today |
| --- | --- | --- | --- | --- |
| Glow pump worker (`glow_audio_pump.gd:162-205`) | Its own: the worker builds `GlowVoice` (`:164`), which instantiates the kernel on first use on that thread (`glow_voice.gd:451-460`) | `voice_bound_` (`c`, `harmonics_2t/4t`, `ready`), `voice_keys_` (`nk_kernel.cpp:1048-1049`), written by `glow_voice_bind` (`:2137-2150`), read by `glow_voice_render` (`:2156-2171`); `glow_voice_block` reads only arguments (`:2114-2133`) | None: no main-thread code holds this instance | "Owner holds its own instance". Snapshot hand-over by `_mutex` + `duplicate(true)` (`glow_audio_pump.gd:171-177`); playback under `AudioServer.lock()` |
| Fallback (no worker, `glow_audio_pump.gd:84-87`) | A separate `GlowVoice` and kernel on the calling thread | same | n/a | single thread |

Process-wide C++ state reachable from both threads: none mutable. No namespace-scope or function-local mutable
statics exist (searched). Immutable function-local statics use thread-safe initialization (GCC default
`-fthreadsafe-statics`). The four `thread_local`s are per thread. The voice path uses no static at all; its keys live
in the per-instance `RenderKeys`.

**No data race is demonstrable from current source.** The plan's premise, "`glow_voice_render` runs on the audio
worker against the object the main thread mutates", does not match `main`: the worker owns a private instance.
`nk_method_timing.hpp:29-32` states the actual convention. The risk is that nothing enforces it, and three planned
items would break it:

- **NK-9c** asks to expose the worker voice's `native_render_answers` (`glow_voice.gd:45`, written at `:199` on the
  worker) through `GlowAudioPump.stats()`. Reading it from the main thread without `_mutex` is a race on a GDScript
  member. Copy it into `_stats` inside `_set_render_status` (`glow_audio_pump.gd:241-255`), which already holds the mutex.
- **NK-10 item 3** (collect the audio owners' kernel rows) or timing the voice methods would make `method_timer_`
  shared: the worker would write `rows`/`frames_`/`depth_` while the main thread runs `method_stats`/`reset_method_stats`.
  `depth_` indexes `frames_`; concurrent increments can corrupt the stack and attribution.
- **NK-12's frame snapshot** includes "the glow voice's detached telemetry". If it is implemented by calling the
  worker's instance, any rebind interleaves badly: worker iterates `b.harmonics_2t`
  (`nk_glow_voice_render.hpp:328`) → main calls `glow_voice_bind` → `ready = false`, `harmonics_2t.assign(...)`
  reallocates → worker reads freed memory. `ready` is a plain `bool`, so even the flag has no ordering.

A latent hazard for any future off-main call into the tick side: several `const` methods mutate state
(`mutable continuous_scratch_` `nk_kernel.cpp:1097`; `TickContext::ground_anchors`/`wheel_speeds` `nk_stage.hpp:90-91`,
written in `stage_ground` through a `const` context; `ContactReach::counts_` incremented in const queries
`nk_contact_reach.hpp:100`, `169`). `const` is not a thread-safety statement in this class.

### Contract

1. **Domains.** Each instance has two domains. *Voice*: `voice_bound_`, `voice_keys_` and the methods
   `glow_voice_bind`, `glow_voice_block`, `glow_voice_render`. *Tick*: every other member and method, including
   `method_timer_`, all counters, all `mutable` scratch and the four thread-locals once they become members.
2. **Owners.** Each domain of an instance has one owner thread: the first thread that calls into it. It never changes.
   A voice method touches only voice state and its arguments; no tick method touches voice state.
3. **Hand-over.** Values cross threads only as detached copies made under the owner's lock (as the pump does today).
   The kernel never retains a returned container (already the NK-11 rule).
4. **Timing.** Voice methods are never timed; timer rows are read only on the tick owner.

### Patch plan (thread contract)

1. **T1 (source only)** Move the voice state into `struct nk::voice::Renderer { Bound bound; std::unique_ptr<RenderKeys>
   keys; std::thread::id owner; }` held as `voice_`. `glow_voice_bind` sets `owner` on first bind; `bind`/`render`/
   `block` from any other thread return their refusal (`false`/`[]`), which `glow_voice.gd` already turns into the
   GDScript reference render (`:196-201`). Cost: one `std::this_thread::get_id()` per audio block. Optional
   structural variant: a separate `OpenRCGlowVoiceRenderer` RefCounted class with only these three methods, instantiated
   by `glow_voice.gd`. That adds a registered class and an app change; it makes sharing impossible instead of refused.
2. **T2 (diagnostic build only)** `-DNK_THREAD_CHECKS`: an `NK_OWNED(domain, method)` binding wrapper (same shape as
   `NK_TIMED`, `nk_kernel.cpp:1221`) that records the domain owner and reports a violation with `push_error` and a
   counter. Without the define it expands to `&OpenRCNativeKernel::method`, so production bindings are unchanged.
   Negative control: a test calls `glow_voice_render` on the main thread on an instance the worker bound, and must see
   the violation.
3. **T3 (source only, app)** Expose `native_render_answers` through `_set_render_status` under `_mutex` (NK-9c).
4. **T4 (diagnostic build only) ThreadSanitizer on Linux.** Requirements: a Godot built with `use_tsan=yes` (Godot drops
   `RTLD_DEEPBIND` in sanitizer builds; the pinned official editor uses it, which the sanitizer runtime refuses, the
   same blocker `devtools.py` documents for ASan); godot-cpp and the kernel with `-fsanitize=thread`
   (a `devtools.py --mode tsan`); a session that runs a native glow flight with `GlowAudioPump` started and native render
   on, under the Dummy audio driver; engine-internal reports suppressed, kernel frames failing the run. The plain
   UBSan job does not cover races.

Size: T1 1 step, T2 1–2 steps, T3 0.5 step; T4 3+ steps (needs a TSan engine build).

---

## 3. Warnings census

Compiler `g++ 15.2.0` (MinGW, `D:/OpenRC/nk-toolchain/mingw/components-20.0`), the real compile line of
`tool-root-final/build/windows-x86_64-template_release/compile_commands.json` with `-I` for godot-cpp replaced by
`-isystem`, plus `-Wall -Wextra -Wshadow -Wconversion`. Source: `nk-read` (45ed897d5). Wrapped in
`hostlock.py run --mode shared --label audit:warnings`. Scripts: `warnings_census.sh`, `warnings_census_extra.sh`.

| Pass | Warnings | Sites |
| --- | ---: | ---: |
| Plan flags, `-fsyntax-only` | 20 | 9 |
| Plan flags, full `-O3` middle end (`-S -o /dev/null`) | 28 (the 20 + 8 `-Warray-bounds`) | 11 |
| Plan flags + `-Wsign-conversion` (syntax-only, informational) | 460 (440 sign) | 289 sign sites |

`-Wall`/`-Wextra` raise nothing else: no unused variables or parameters, no `-Wsign-compare`. `-fsyntax-only` never
reaches flow-sensitive warnings, so the real compile must be the gate.

Per flag and header (plan flags):

| Flag | Header:line | Count | Verdict |
| --- | --- | ---: | --- |
| `-Wshadow` | `nk_stage.hpp:395` `R source[3]` hides `ElectricStagePoint source` (`:377`) | 1 | latent: hot stage code, two meanings of `source`; rename `wake_source` |
| `-Wshadow` | `nk_kernel.cpp:3802` `const int rotor` hides `const Variant rotor` (`:3657`) | 1 | latent; rename `rotor_index` |
| `-Wshadow` | `nk_configuration_guard.hpp:247` loop `key` hides the pair key (`:239`, used again at `:276`) | 1 | latent; rename `entry_key` |
| `-Wshadow` | `nk_glow_finish.hpp:56` lambda parameter `out` | 1 | noise (non-capturing lambda) |
| `-Wconversion` | `nk_kernel.cpp:1740`, `1747` `int64_t turbulence_index` → `int` | 2 | **real, low impact**: a malformed index ≥ 2^31 wraps into range before the bounds check (component APIs `spatial_flow_component`/`spatial_wake_component`); refuse out-of-range first |
| `-Wconversion` | `nk_configuration_guard.hpp:510` `int64_t` iterations → `double` (8 template instantiations) | 8 | noise (diagnostic `configuration_guard_profile`) |
| `-Wfloat-conversion` | `nk_soundscape_core.hpp:339`, `341` `double` → `real_t` in `Vector3` restore | 6 | noise at a render/audio boundary; explicit cast |
| `-Warray-bounds` (O3 only) | `nk_wake.hpp:274` `std::sort` over `cuts[5]`; `nk_wake.hpp:464` over `splits[8]` | 4 + 4 | false positive: `count` ≤ 5 and ≤ 8 by construction (`:265-273`, `wake_insert_circle_roots` `:375-386`) |

`-Wsign-conversion` (not in the plan's list; off in GCC C++ unless named) is entirely `int` indices into
`std::vector`/`std::array` `operator[]`: `nk_aero.hpp` 64, `nk_kernel.cpp` 40, `nk_stage.hpp` 36, `nk_hull.hpp` 30,
`nk_helicopter_skids.hpp` 26, `nk_pack_ecm.hpp` 25, `nk_helicopter_binding.hpp` 22, others ≤ 19. Noise, but **clang's
`-Wconversion` includes `-Wsign-conversion` (and `-Wshorten-64-to-32`)**, so the same flags on `build_macos.py` will
report at least these 440 plus whatever clang adds. GCC 13.3 (Linux) was not run.

### Patch plan (warnings)

1. **W1 (source only, 1 step)** Fix the nine plan-flag sites as listed (renames; range check before the `int64_t → int`
   narrowing; explicit casts). For the two sort sites use a local
   `#pragma GCC diagnostic push / ignored "-Warray-bounds"`: it changes no code. Replacing `std::sort` would risk the
   order of `+0.0`/`-0.0` ties and with it result bits; a `__builtin_unreachable` bound would change codegen.
2. **W2 (diagnostic build only, 1 step)** A CI job `native-kernel-warnings` reruns `warnings_census*.sh`'s two
   compiles from the build's own compilation database with `-Werror`, on Windows (MinGW 15.2) and Linux (GCC 13.3).
   This meets "CI fails on a new warning" without changing the lock or the builder; it needs only the generated
   godot-cpp headers of a built tool root.
3. **W3 (source only, 2–3 steps, before macOS joins)** Either add `-Wno-sign-conversion -Wno-shorten-64-to-32` for clang
   so the gate means the same on both compilers, or cast the 289 index sites (mechanical, no codegen change).
4. **W4 (builder/lock, optional)** Pin the warning flags in the real compile instead of W2: per-object
   `CXXFLAGS` for kernel objects only (the appended `CXXFLAGS` also reach godot-cpp objects today; the compile database
   shows `godot.cpp` with `--param=inline-unit-growth=1000` and `-fno-builtin-sin`), plus `-isystem` for the godot-cpp
   include directories (GCC then ignores the matching `-I`). Only worth it if the lead wants the receipt to prove the
   flags; W2 gives the same CI failure.

Effort to zero: 1 step on GCC; 3–4 steps including clang.

---

## 4. Reproducible library and file split

### 4a. Where nondeterminism enters

Evidence from the six tool roots under `D:/OpenRC/nk-toolchain/` (`objdump -p`, `strings`):

1. **PE timestamps (explains the same-root rebuild `6c2170…` vs `173491…`).** Every DLL carries its build time twice:
   COFF header `Time/Date` (e.g. `Thu Dec 03 13:54:02 2026` in `tool-root-final`) and the export directory
   `Time/Date stamp` (`6b11baca`). The PE `CheckSum` (`002b4dc0`) covers both. Binutils `ld` inserts them by default.
   The two cited binaries are no longer on disk, so the byte diff is a prediction: `cmp -l` should show only these
   12 bytes. Fix: `-Wl,--no-insert-timestamp`.
2. **Absolute paths from `__FILE__`.** The stripped DLL holds 24 strings naming 16 distinct tool-root paths, all from godot-cpp error macros:
   inlined headers (`.../godot-cpp\include/godot_cpp/templates/local_vector.hpp`, `list.hpp`, `hash_map.hpp`,
   `cowdata.hpp`, `class_db.hpp`, `memory.hpp`, `vector3.hpp`, generated `packed_float64_array.hpp`) and godot-cpp
   sources (`src\godot.cpp`, `src\core\class_db.cpp`, `src\classes\wrapped.cpp`, ...). The kernel sources use no
   `__FILE__`/`__LINE__`/`ERR_*` macro today, so no `<repo>` path appears; any future macro use would add one. Path
   length shifts `.rdata` and therefore every RIP-relative displacement in `.text`.
3. **Debug info**: none in the release DLL (`-s` at link, "debugging information removed"). The `devtools.py`
   `debug_symbols=yes` builds embed absolute DWARF paths; only reproducibility of diagnostics would need
   `-fdebug-prefix-map`.
4. **Not sources here**: no `__DATE__`/`__TIME__` in the kernel or godot-cpp; archive member order of
   `libgodot-cpp...a` is identical across three roots (`ar t` digest `1a5e595d…`; archive bytes differ only by the
   embedded paths); the link line names one object and one archive in fixed order, so `-j` does not reorder it; no LTO,
   so `-frandom-seed` does not matter. Pin it only if a residual diff appears.
5. **Receipts (not the binary)** keep build paths: `library`, `descriptor` (absolute, `build_windows.py:327`) and
   `compile_database_sha256` (`:337`, a digest of a database full of absolute paths). Equal binaries from two directories
   will still have different receipts; compare `binary_sha256`.

Flags and placement:

- `-ffile-prefix-map=<tool-root>=/nk/tool-root -ffile-prefix-map=<repo>=/nk/repo` (GCC ≥ 8; implies
  `-fmacro-prefix-map` and `-fdebug-prefix-map`). Appended through the same `env.Append(CXXFLAGS=...)` the builders
  already use (`build_windows.py:276-282`, `build.py:1347-1356`), they also reach godot-cpp's objects (shown by the
  compile database), and SCons recompiles godot-cpp once per tool root. On a DOS-path host GCC compares prefixes with
  `filename_ncmp` (case-insensitive, `/` = `\`); verify against the mixed-separator spellings above. Optionally map the
  toolchain prefix too; no toolchain path is in the DLL today.
- `-Wl,--no-insert-timestamp` on Windows (`LINKFLAGS` beside `-static-libgcc -static-libstdc++`, `build_windows.py:282`).
- The path values are per machine, so the lock pins the form (`"<tool-root>=/nk/tool-root"`), the builder substitutes
  it, and `effective_flags` records it portably (`portable_command` already rewrites real paths, `build.py:354-368`).
  `-ffile-prefix-map` is not caught by any refused or floating-point prefix (`build.py:156-179`).
- macOS (owner item): clang supports the same prefix map; Mach-O has no header timestamp, but archives need
  `ZERO_AR_DATE=1`.

**Verification.** Build one commit in two tool roots of different path length (and from two checkouts), plus a second
build in the same root after a clean: equal `binary_sha256`; `strings -n 6 <dll> | grep -i '[a-z]:[\\/]'` empty;
`objdump -p` shows `Time/Date` 0 in both places. Linux: equal SHA-256 and equal `.note.gnu.build-id`. A CI step builds
twice in different directories and compares. Once this holds, a source change that is compiled out (A5, T2) can be shown
to leave the production binary unchanged.

### 4b. Splitting `nk_kernel.cpp` without an ABI change

`binding_census.py` → `bindings.tsv`: **184 bound methods** (63 `NK_TIMED`), `_bind_methods` 266 lines, class body 3,097
lines, decoders in the anonymous namespace about 950 lines (`nk_kernel.cpp:72-1022`).

| Domain | Methods | State it needs (members, `nk_kernel.cpp:1025-1150`, `4585-4589`) |
| --- | ---: | --- |
| Tick (integrate, pre-step, contexts, `stage`, validity) | 22 | `stage_`, `stage_ready_`, `tick_`, `continuous_scratch_`, `tick_*` scratch, `pre_*`, `substep_*`, counters, `method_timer_`, rejection diagnostics |
| Contact proofs and hull/prop/gear guards | 24 | `contact_reach_`, prop disc, hull guard, `live_hull_`, `compressions_scratch_`, terminal stores, `stage_`, `tick_` |
| Configuration / weather / Mac guards | 9 | `configuration_guard_`, `weather_guard_`, `macos_domain_guard_` |
| Published endpoint | 6 | `stage_`, `tick_`, `facts_aux_`, `facts_scratch_`, `wing_wake_ge_` |
| Glow (components, finish, vibration, audio keys) | 12 | `glow_`, `stage_`, `glow_finish_out_`, `glow_audio_keys_` |
| Voice | 3 | `voice_bound_`, `voice_keys_` only |
| Audio cores, rows, sound laws | 44 | `sound_core_`, `ground_core_`, `mechanical_core_`, `row_keys_`, `audio_frames_`, `stage_` (wheel rows) |
| Render (shadow, wreck) | 3 | `shadow_parts_` |
| Statistics | 8 | `stats_speed_`, `stats_sample_` |
| Weather components | 5 | `weather_`, `aero_`, `prop_`, `wake_` |
| Research components, probes, oracle helpers | 42 | `ground_`, `aero_`, `prop_`, `electric_`, `wake_`, `glow_`, `helicopter_`, `liquid_`, `gear_`, `live_hull_` |
| Diagnostics (identity, stats, timing) | 6 | counters, `method_timer_` |

**Yes, it can stay one translation unit**, so the lock, `kernel_compile_commands` and the inlining pin do not change:

- Put each domain's member-function bodies in a fragment included **inside the class body** at the position the code
  has now, so the functions stay implicitly `inline` and in-class. Moving them out of class would make them non-inline
  (other GCC inlining limits) and move them from COMDAT `.text$<name>` sections into `.text`, changing placement.
- **Name the fragments `.hpp`** (for example `nk_kernel_tick.hpp`) or extend the source identity: `source_digest`
  hashes only `*.cpp` and `*.hpp` (`build.py:452-456`; `devtools.py:80` likewise), so `.inc` files would escape the
  receipt's `source_sha256`. Extending the glob is a builder change.
- Split `_bind_methods` into per-domain static helpers called from it. Registration order changes but names and hashes
  do not; nothing in the tree was found to depend on `get_method_list()` order (not exhaustively proven).
- The decoders move to `nk_kernel_decode.hpp`, included where they are now.

Patch plan: **S1 (source only)** slice the file into fragments in the current order. With a reproducible build the DLL
must be byte-identical (no `__FILE__`/`__LINE__` in kernel code, so only line markers change). **S2 (source only)**
regroup by domain. On Windows the linker sorts `.text$*` by name, so placement should be unchanged; on Linux the
emission order can move functions (the README's 0.5–0.7 µs placement effect). No numerical change, so no rule-4 run;
just never compare stage time across the two binaries.

---

## Builder/lock batch (land once)

| # | Change | Files |
| --- | --- | --- |
| L1 | Path prefix map (`-ffile-prefix-map` for tool root and repo, optional toolchain), substituted per machine, recorded portably | `toolchain-lock.json` (new field, e.g. `reproducibility.path_map`), `build.py`, `build_windows.py`, `build_macos.py` |
| L2 | `-Wl,--no-insert-timestamp` on the Windows link | `toolchain-lock.json`, `build_windows.py` |
| L3 | New `EFFECTIVE_FLAG_KEYS` entries (`path_map`, `pe_timestamp`) so a receipt without them cannot install; tests in `test_verification.py` | `build.py:150-152`, `effective_flags`, lock `effective_flags.<platform>` |
| L4 (optional) | Pin warning flags for kernel objects only, godot-cpp as `-isystem` (W4) | builders, lock |
| L5 (only if `.inc` fragments are wanted) | `source_digest` and `devtools.py` globs include `*.inc` | `build.py:454`, `devtools.py:80` |

Everything else in this audit is source only or diagnostic build only. Not in the batch: `devtools.py` modes
(`allocprobe`, `tsan`), `build_windows.py --define NK_ALLOC_PROBE=1` (existing switch), CI jobs.

## Performance effects

Only section 1 can change speed. Estimates assume 40–100 ns per small malloc/free pair (msvcrt heap); they are not
measurements, and each change still needs admission rule 4 on one binary (NK-13 is exempt from rule 3).

| Change | Regime | Allocations removed per tick | Estimate |
| --- | --- | ---: | --- |
| A1–A3 | unpowered airborne | 4 | 0.2–0.4 µs |
| A1–A3 | liquid / prescribed airborne | ≈13–17 | 0.5–1.7 µs |
| A1–A3 | finite-pack electric airborne | ≈25 | 1.0–2.5 µs |
| A1–A4 | glow airborne (plus ≈25–30 Godot allocations in the plan decode, which NK-11a also removes) | ≈34 | 1.5–3.5 µs, more with the decode |
| A1–A3 | rolling with `n` substeps | grows with `4n` | scales with `n`; not estimated |
| static `StringName`s in `heli_stage` | helicopter | 0 (16 table lookups) | ≈1–2 µs, unmeasured |

Sections 2–4 do not change results or speed; the file split and the prefix map may move code placement on Linux, which
NK-10 already treats as noise to be judged by rule 4, not by stage time across two libraries.

## Not determined by reading

- Engine-side allocation counts per Godot operation in 4.8 (Dictionary hash layout, `PackedArrayRef` boxing); table C
  lists sites, not exact counts. The probe settles them.
- Cost per allocation on the host; any µs figure below is an estimate.
- GCC 13.3 (Linux) and clang (macOS) warning sets; only MinGW 15.2 was compiled.
- Whether the official Linux editor's `malloc` is interposable with `LD_PRELOAD` (dynamic glibc assumed) and whether
  its sanitizer builds drop `RTLD_DEEPBIND` as recalled.
- The byte diff of `6c2170…`/`173491…` (files not found); the attribution rests on the timestamps in all six roots.
- Whether SCons `Glob` keeps archive member order on Linux file systems (identical on NTFS).
- Whether anything depends on ClassDB method registration order.
