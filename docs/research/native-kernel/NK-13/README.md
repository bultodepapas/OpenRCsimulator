# NK-13 — no allocation on a steady tick

2026-12-03. Windows 11 x86_64 (MinGW-w64 GCC 15.2.0, pinned Godot 4.8-beta2) for the counter and the changes;
Linux on uranio (Ryzen 5 5500, Debian 13 `g++-13` 13.3.0) for the second qualification. Ten commits,
`9f65cfc9a` to `42852311e`, on `main` at `264bae17c`. Plan:
[NK-13](../../../plans/native-kernel-roadmap.md#nk-13--kernel-engineering-baseline). The static audit that sized this
batch, written from `main` at `45ed897d5`, is [audit.md](audit.md).

These are developer and host-agent runs: one run per figure unless stated, on the machines named. They are not Gate P
rows.

## Why

Every stage evaluation wrote a fresh result that was returned by value and moved into its caller, so each derivative,
rate and scratch vector was allocated again on every stage, four stages per tick and `4n` with `n` substeps. Hull,
liquid and wheel scratch lived in `static thread_local` vectors; the integration paths built their working vectors on
every tick. The plan lists a steady-tick allocation count of zero as a gate, and the kernel had no instrument to count it.

## The counter

A diagnostic build, `build_windows.py --define NK_ALLOC_PROBE`, counts heap allocations per timed bound method, on the
thread that reset the counter ([guide](../../../../research/native-kernel/README.md#steady-tick-allocation-counter-nk-13)):

- the library's C++ `operator new` (replaced in the single translation unit);
- godot-cpp's allocator (the swapped `mem_alloc2` and `mem_realloc2` pointers);
- the engine executable's `malloc`, `calloc`, `realloc` and `_aligned_malloc` (patched import slots, restored by
  `alloc_probe_reset(false)`).

Each row splits a method's own allocations from those of the calls it brackets outside itself. `integrate_tick`'s own
are split by phase (decode, stage, integrate, finish). The build is never installable and works on Windows only.
Without the define the hooks expand to nothing: the default library rebuilt from `9f65cfc9a` in the same tool root is
byte-identical to that of `0ffb1f09c` (`5450d954…`; SCons recompiled `nk_kernel.cpp`, found the object unchanged and
did not relink).

[`alloc_probe.gd`](../../../../research/native-kernel/alloc_probe.gd) loads only that build through `NativeStage`'s
class and ABI check and flies production sessions as `session_probe.gd` does: 2,400 warm-up and 960 measured ticks,
every tick native, counts constant per tick. Later it gained a pinned floor per aircraft and fails above it, and a
helicopter row.

## Before and after

`integrate_tick`'s own C++ `operator new` calls per steady tick, from the probe on the library of `0ffb1f09c`
(baseline) and after each step:

| Aircraft, regime | Baseline | Stage results kept by the caller (`110d17c9a`) | Family results in the scratch (`7f54a5ac6`) | Integration scratch (`839f55574`) | Ground effect, drag, hull, liquid (`996a3cd6a`) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Glow Stik 61FX, trim | 33 | 23 | 18 | 8 | 8 |
| Glow Stik 61FX, runway | 34 | 26 | 22 | 12 | 8 |
| Electric Stik 6S, finite pack, trim | 25 | 9 | 5 | 0 | 0 |
| Electric Stik 6S, finite pack, runway | 61 | 29 | 21 | 8 | 0 |
| Corsair (liquid), trim | 17 | 8 | 4 | 0 | 0 |
| Corsair (liquid), runway | 25 | 16 | 12 | 8 | 0 |
| Avanti (turbine), trim | 16 | 8 | 4 | 0 | 0 |
| Avanti (turbine), runway | 20 | 12 | 8 | 4 | 0 |
| Ugly Stik 60, trim | 4 | 0 | 0 | 0 | 0 |
| Ugly Stik 60, runway | 8 | 4 | 4 | 4 | 0 |

Every steady airborne stage evaluation allocates nothing after the second step. The eight left on the glow Stik are
`decode_glow_plan`'s, owned by the glow plan (NK-11a); the stage and integration paths contribute none. The baseline's
godot-cpp and engine counts, which the C++ changes did not touch, were:

| Aircraft | godot-cpp, trim / runway | Engine, trim / runway |
| --- | ---: | ---: |
| Glow Stik 61FX | 6 / 6 | 54 / 55 |
| Electric Stik 6S, finite pack | 0 / 0 | 24 / 24 |
| Corsair | 0 / 0 | 27 / 27 |
| Avanti | 0 / 0 | 27 / 27 |
| Ugly Stik 60 | 0 / 0 | 22 / 22 |

The changes, in the order they landed:

1. **Stage results.** `nk::stage_evaluate` writes into a result each call site keeps, reset in place with the vectors'
   storage kept. The wheel rates, `wheels_evaluate`'s loads (a `static thread_local` before) and the legacy gear loads
   move to a `StageScratch` owned by the kernel instance beside its prepared stage and released when a new stage is
   prepared.
2. **Family results.** The glow, liquid, electric and pack-ECM stage results write into storage the caller keeps in the
   same scratch.
3. **Integration vectors.** The RK4 substeps, event trial and advance, substep locator, finite-pack battery step and
   resource trial keep their working vectors in `TickRk4Scratch`, one set per function that owns them.
4. **Ground effect, retractable drag, hull and liquid.** `aero_loads` takes the caller's storage; `retractable_drag`
   returns a fixed six-load value; hull and liquid scratch is the caller's. No `thread_local` remains in the stage,
   aero, hull or liquid headers. These paths are not reached by the probe's flights; the oracle gates cover their
   values.
5. **Two per-tick allocations outside the scratch.** The endpoint compressions are read in place (one engine
   allocation on every tick of a wheeled aircraft), and the default `events` Array of a policy result is built only
   when the key is absent. The audit's suggested plain `Variant()` default would have faulted a policy result without
   events, so the reference's `get("events", [])` answer is kept.
6. **Two non-allocation items from the audit.** The posed ground's surfaces and lake are copied once per prepared
   stage instead of every tick of a retractable aircraft, and a shadowed `source` in the wash branch is renamed
   `wake_source`, so the kernel unit raises no `-Wshadow` warning in the stage, tick, aero, hull, liquid, glow-stage,
   pack, retractable or electric-stage headers.

No operation, order or value changes. Each buffer is cleared or assigned first as the vector it replaces started, and
no function nests inside another that uses the same set (checked for every caller).

## What remains allocated, and why

`alloc_probe.gd` pins, per aircraft, the most `integrate_tick` may allocate in its own code on a steady trim tick:

- **C++:** 0 everywhere except the glow plan decode (8, owned by NK-11a).
- **Engine:** the reference's required result (21 on the plain finish), the `block_aux` callback's required copies on
  the Corsair and Avanti, the step plan's prologue Dictionary, and the glow and finite-pack plan reads owned by NK-11a.
  The later [electric plan binding](../NK-11/README.md#nk-11a--the-electric-step-plan-bound-at-installation) drops the
  plan call's state copy; this record did not re-pin that floor.

On the diagnostic build of `9f175f7e8` (the kernel source of `c37608414`), 2,400 + 960 ticks, trim and runway, five
aircraft: every row passes, 270 compared and 270 identical. The final engine and godot-cpp counts per row were not
recorded in the commit messages.

## Timing

Uranio session d flew the library of `0ffb1f09c` (base, `7b308b50…`) against the head `ea6a73c02` (candidate,
`5adb2074…`), alternating base then candidate in odd rounds and candidate then base in even rounds, six rounds per
regime, pristine probe with the kernel timers. `integrate_tick` self time, µs per call, medians of six rounds and the
median of the per-round differences:

| Regime | Base | Candidate | Median difference | Rounds below zero |
| --- | ---: | ---: | ---: | ---: |
| Glow Stik, trim | 33.70 | 32.58 | −1.23 | 6 of 6 |
| Electric Stik 6S, pack, trim | 13.32 | 12.49 | −0.77 | 6 of 6 |
| Corsair, trim | 20.07 | 18.80 | −1.24 | 6 of 6 |
| Avanti, trim | 12.86 | 11.96 | −0.97 | 6 of 6 |
| Ugly Stik 60, trim | 8.83 | 8.14 | −0.71 | 6 of 6 |
| Corsair, runway | 24.48 | 22.54 | −1.93 | 6 of 6 |
| Glow Stik, runway | 35.86 | 34.19 | −1.73 | 6 of 6 |

Kernel self time per tick falls by 0.85–1.69 µs in the five rows with a resolved sign (6 of 6 rounds) and by 0.26–0.27
in the electric and Ugly Stik trim rows (3 of 6). The tick's p50 falls by 0.5–4.5 µs; the Gate P statistic does not
resolve (differences from −5.02 to +2.32 µs, with the Corsair trim and glow runway rows positive). The base and
candidate fingerprints are identical in all seven regimes.

**Limits of this comparison.**

- It compares **two binaries**. Code placement alone moves research stage time by 0.5–0.7 µs per tick
  ([NK-10](../NK-10/README.md#the-instruments-cost)), and the candidate also carries the memory right operand of
  [NK-14](../NK-14/README.md). A compile-time change has no switch, so there is no rule 4 proof on one binary. The
  later NK-14 separation found no resolved difference between the two operand forms, which points at the allocation
  work for most of the gain; this record does not separate them.
- Seven regimes, one host, one session, per-call figures from the kernel's own timers.
- The batch is exempt from admission rule 3.

## Mutation

`alloc_probe.gd` was run with the Ugly Stik's pinned engine limit lowered to 21 in a scratch edit; the run fails
(`verdict=fail`, exit 1). The default library is byte-identical with the hooks compiled out (above).

## Qualification

**Windows** (head `ea6a73c02`): 19 installer gates accepted, the mutant refused, 52 `test_native_*.gd` pass.

**Linux, uranio session d** (`g++` 13.3.0, candidate source `32b936e0…`, lock `f84581d9…`, library `5adb2074…`,
installed at `ea6a73c02`; effective flags equal to the lock): 19 gates accepted, `negative_control` fails as required
(112,466 of 140,771 identical), the library installed, 52 `test_native_*.gd` pass with four skip lines
(`endpoint_facts`, `pre_step` and `tick_driver` for the helicopter's missing fixed-wing session, and one
`tick_driver` case whose declared event does not fire from its start). The fingerprints of the seven timed regimes are
the same for the `0ffb1f09c` library and the candidate, one distinct fingerprint per regime.

## The helicopter

The helicopter does not use `integrate_tick`; its tick calls the bound `stage` four times. The probe flies
`xcell-60-research` (`HelicopterFlightSession`, airborne start, neutral sticks) on the native backend and reports those
methods' own allocations; a row is complete when every measured tick made four native stage calls. First reading, on
the diagnostic build of `9f175f7e8`, 960 ticks: `stage` makes 0 C++ and 64 engine allocations per tick (16 per call),
and `set_heli_tick_context` 97 engine allocations per tick. Both lie outside the headers this batch changed. No limit
is pinned for the helicopter.

## Not verified

- No Linux or macOS probe build: the counter is Windows only, and a Linux build also needs an `LD_PRELOAD` shim for the
  engine's `malloc`. Linux evidence is the qualification and the timing above, not an allocation count.
- Aircraft not flown under the probe (the P-51, Extra 300, helicopter beyond the first reading, and others), and the
  hull, lake and liquid-overflow paths, which the probe's flights do not reach. Event-only paths (locator roots,
  battery crossing, glow crossings) allocate more and are outside the steady-tick gate.
- The final engine and godot-cpp counts per row, the effect of the electric plan binding on the pinned floor, and the
  timing of the posed-ground copy (its kernel-timer evidence was in the developer's hand-back and is not retained).
- No CI job runs the probe; the plan's "done when" needs one.
- Warnings as errors, a reproducible library and the thread contract are open (see the audit).
