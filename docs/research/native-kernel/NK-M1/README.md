# NK-M1 — the Mac domain guard: held leaves and a native start compare

2026-12-04. M1 MacBook Air (`MacBookAir10,1`, fanless, Apple clang profile `apple-clang-2100.4.1.1-sdk-27.2`, Godot
4.8-beta2) for the Mac qualification and timing; Windows 11 x86_64 (MinGW-w64 GCC 15.2.0) for the installer gates and
the app tests. Plan: [NK-M1](../../../plans/native-kernel-roadmap.md#nk-m1--mac-guard-and-setup). Cost before the work:
[NK-10, M1 rows](../NK-10/README.md#m1-rows-3-december).

The figures are developer and host-agent runs. The M1 was on AC power with the owner logged in and one core held by a
system service (load 1.6–3.9); no thermal or performance warning was raised.

## Question

On the Mac automatic route the domain guard ran twice the work of any other host on every tick: `guard_matches`
re-encoded the session's `start` (16.5–19.6 µs, of which the GDScript validation walk `_start_bytes` is 14.0–17.2), and
the native world and field watch converted each of 1,078 packed leaves (77,288 bytes) from its held `Variant`
(18–19.5 µs). Together `_macos_domain_matches` cost 35.5–38.9 µs per tick. Can both be answered without changing what
the guard accepts or refuses?

## What landed

Both steps are switch-guarded, default on, and fall back to the previous path on a refusal, with the switch off or
with an older library.

| Step | Commit | Change | Switch and counters ([`native_stage.gd`](../../../../app/sim/native_stage.gd)) |
| --- | --- | --- | --- |
| NK-M1a | `146e591b0` | Each watch reads size and data of the engine's packed array inside the `Variant` it already holds, and compares them with the bytes copied at preparation. No per-leaf conversion. | `native_macos_held_leaves_enabled`; `native_macos_held_leaves_answers`, `_eligible` |
| NK-M1b | `35388ed4f` | `nk::MacosStartGuard` snapshots the start once under the bounds of `_start_bytes` and, per tick, compares the live dictionary entry by entry: key type and characters, value type and value, floats by their 64 bits, the state by its 104 bytes. No encoding, no allocation. | `native_macos_start_enabled`; `native_macos_start_answers`, `_eligible`, `_refusals` |

Why the answers are the reference's:

- **Held leaves.** The array read is the one the conversion copied from. Read-only parents all the way down, required
  at preparation, cannot replace an entry; every in-place write, resize, append or fill through any alias acts on that
  shared array; the bytes are compared again every tick.
- **Start compare.** An accepted start encodes to the same bytes, so the compare accepts only what the byte comparison
  accepts. It runs after every other check of `guard_matches` (owner, simulation, world, field, selection, trim), and a
  native match never overrides the stale-owner refusal.

Not adopted: comparing the data pointers of a held copy-on-write share instead of the bytes. It still costs one call
per leaf and is unsound if any code kept a write pointer taken before the share.

## Evidence

**Equivalence.**

- NK-M1a: [`test_macos_domain_guard.gd`](../../../../research/native-kernel/test_macos_domain_guard.gd) asks both paths
  on every check and adds 40 rows that write, resize, append to and fill byte, int32, int64, float32 and float64
  leaves of the world and field through an alias: 307 of 307 on the M1. A deliberate mutation (hold a duplicated copy)
  fails 55 checks.
- NK-M1b: [`test_native_macos_start_guard.gd`](../../../../app/tests/test_native_macos_start_guard.gd), a differential
  table against `_start_bytes(x) == bytes`: 11,059 cases with 0 disagreements on Windows and on the M1; on the M1 two
  screened stock flights of 600 ticks are byte-identical with the switch on and off. A deliberate mutation (floats
  compared by value) produces 24 disagreements, every signed-zero case.
- Mac qualification (`ci_macos.py`) on the tip holding both: 17 oracle gates, mutant refused, FPCR control, installed
  stage, lifecycle and replay, default route 76 of 76; library `19152a7e…`, source `e7cebecd…`. Windows: 19 installer
  gates, installed checks 7 of 7, every `test_native_*.gd`, the same source digest.

**Cost on the M1, one binary, warm loop.**

| Piece | Before, µs | After, µs |
| --- | ---: | ---: |
| Native world and field watch | 17.95–18.23 | 9.11–9.42 |
| `guard_matches` (start) | 16.5–19.6 | 2.18–2.24 (compare alone 1.07–1.39) |
| `_macos_domain_matches`, both steps | 35.5–38.9 | 13.1–13.6 |
| All guards of the tick | — | 22.6–24.0 |

**[Admission rule 4](../../../plans/native-kernel-roadmap.md#admission-rule)** (`switch_ab.py
--experimental-native-macos`, 16 blocks of 450 ticks, switch off as B; µs per tick saved, MAD, blocks with the sign):

| Flight | NK-M1a | NK-M1b |
| --- | --- | --- |
| Corsair, trim | 8.00, 1.00, 16/16 | 16.50, 0.75, 16/16 |
| Corsair, runway | 8.00, 0.00, 16/16 | 17.75, 1.25, 16/16 |
| Ugly Stik, trim | 8.00, 0.00, 16/16 | 18.00, 1.00, 16/16 |
| Ugly Stik, runway | 8.00, 1.00, 16/16 | 16.50, 1.00, 16/16 |

Null runs resolve 0–3 µs. Both switches served 100% of their eligible checks with no refusal, and the fingerprints
are exact.

## Limits

- One M1, single sessions, a fanless laptop under other load. No other Mac was measured.
- The Mac route remains a research opt-in for app tests (`-- --experimental-native-macos=true`); the public macOS
  build uses the reference backend, so no player sees this gain yet.
- The remaining 13 µs of the Mac guard and the flight-setup items of the plan are not addressed.
