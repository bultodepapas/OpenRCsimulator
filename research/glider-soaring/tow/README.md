# SG-07/08/15 · Coupled aerotow experiment

This [M2a fixture](../../../docs/plans/glider-soaring/06-interface-contracts.md#first-pair-experiment)
isolates two rigid bodies connected by a unilateral spring and damper. The masses,
inertias, hooks and line coefficients are synthetic. Both actors run with zero
gravity and no external forces. There is no aircraft, wind, contact, tug guidance,
line break or playable launch here.

## Run from the repository root

Follow the [host rules](../../../docs/tools/test-hosts.md) for a focused check.
The C++ executable accepts an optional path for a temporary numerical comparison tape.

```sh
set -eu
work="$(mktemp -d)"
c++ -std=c++17 -ffp-contract=off -fno-fast-math -Wall -Wextra -O0 \
  research/glider-soaring/tow/test_pair.cpp -o "$work/test_pair"
"$work/test_pair" "$work/pair.csv"
c++ -std=c++17 -ffp-contract=off -fno-fast-math -Wall -Wextra -O0 \
  research/glider-soaring/tow/test_replay.cpp -o "$work/test_replay"
"$work/test_replay"
OPENRC_TELEMETRY_DISABLE=1 python3 tools/godot/run_checked.py --timeout 90 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/glider-soaring/tow/test_reference.gd" -- "$work/pair.csv"
```

## State and sampling

The layout `sg-tow-tg-13x2-v1` places the tug at offset 0 in the primary state
and the glider at offset 13 in the continuous tail. Each body has the following fields.

| Offset within body | Values | Units and frame |
|---|---|---|
| 0–2 | N, E, D | world metres |
| 3–5 | u, v, w | body m/s at CG |
| 6–9 | qw, qx, qy, qz | body to world, scalar first |
| 10–12 | p, q, r | body rad/s |

Both evaluators use [hook kinematics and the clipped force law](../../../docs/plans/glider-soaring/02-physics-and-tow.md)
on the same joint RK4 trial. Each uses a local unit quaternion for hook rotation
and its inverse. The rigid-body derivative sees the unmodified trial. The native
test uses the shared RK4 and rigid-body headers. The reference installs one
framed sampled model on `Simulation`. The primary projection belongs to RK4 and
the secondary projection runs at the accepted endpoint before either state
can feed another step. Invalid quaternions fail before hook normalization.

The fixed source has one action, glider release. Input holds generation and
sequence. Zero sequence means no request. Other IDs are positive exact integers
through 2⁵³−1. Modes store generation, last sequence and effective release tick
(−1 while attached). The last sequence repeats the same result and older positive
IDs are refused. The first release acts at the left boundary before k1. Its
departing elastic energy in joules goes into aux without a velocity impulse.
A later command cannot reattach the line. Only a fresh reset can do that.

The native harness keeps opaque checkpoints within the same object lifetime
and generation. A refusal holds the pair until reset or restore. An observer
receives a copy after commit and writer failure holds the new state. The reference
also checks rejected secondary derivatives, damaged checkpoints and deterministic
retries. The caller re-feeds each pending command from its external tape after
restore. Full game-session publication, durable logs and ownership changes remain open.

## WP-06 offline replay

[`tape.hpp`](tape.hpp) stores up to 64 intervals in memory. The producer token
restricts replay to the same running binary. Version 1 fixes the centered
fixture, two actor IDs, zero external loads, controller, clock, native solver
and layout. A fresh session starts from the whole boundary after the original
owner goes away. The CSV above is a separate parity diagnostic.

The synthetic machine owns the tug interlock and refreshes its release permit
every fourth tick. The pilot owns the glider hook and must supply a neutral input
to complete pickup. Both commands are sampled at the left edge of each interval.
An external release ID is acted on only once. The last attempt and result are
stored separately from the last physical opening. Holding a denied ID cannot
open the hook after pickup. Only a fresh ID can retry the action.

Row ending at tick `n+1` covers `n → n+1`. A release is effective at `n`
before k1. Otherwise a change between slack and positive endpoint tension
is reported at `n+1`. These events are mutually exclusive under this fixture
law. The reader recomputes the event and rejects a different type or order.

* Decision replay repeats pickup, phase, held commands and arbitration from the
  input samples and compares controller state, results, events and both bodies.
* Solver replay bypasses the controller and applies both recorded hook commands
  together with the timed request. It compares both physical frames, release
  state, attempt ledger and events. It makes no controller-continuation claim.

The tests inject a rejected k3, a writer failure after physical commit,
an exhausted tape, a missing row, stale requests, wrong identities, bad
checkpoints and reordered events. Rejection or writer failure leaves an
incomplete prefix. The tests restore the appropriate boundary into a new
recorder. There is no disk format, portable build identity or live role
transfer in this experiment.

## Numerical evidence and limits

The [scenario checks](../../../docs/plans/glider-soaring/07-acceptance-scenarios.md)
run separate resets at 240 Hz and at 2×, 4× and 8× that rate in C++ only.
For these fixtures, with `B = sum(1/m + |r|² / min(J))`, the harness refuses
`dt sqrt(k B) > 0.125` or `dt c B > 0.125`. This conservative screen still needs
convergence checks for each new physical setup.

* SC-05 compares extension, rate, tension, speeds, momentum and energy through
  0.1 s. Extension error must fall by a factor of 14–18 per doubling and beat
  the once-per-tick force exchange control. Counts refer to RK stages only.
* SC-06 checks coincident hooks, clipping, attachment, release and the energy
  ledger. The separating fixture engages at 1 ms. A finite jump in damping
  makes peak and energy errors sensitive to the crossing phase. The first
  positive endpoint brackets engagement to one step. Errors can increase on
  individual refinements, including 240 to 480 Hz. The test bounds the observed
  error with a first-order envelope. No event root or break time is inferred.
* SC-07 uses rotating offset hooks, checks world linear and angular momentum
  and compares kinetic plus elastic energy against a separate Simpson integral
  of damping loss. SC-08/09 exercise both actors at sample, stages and endpoint,
  release replay and postcommit failure in the native harness.
* The 240 Hz tape contains 48 ticks each for the centered oscillator, centered
  release and rotating release. Each row records fixture, tick, command,
  12 body wrench components, 26 derivatives at the left edge, 26 accepted
  state values and three release fields. The GDScript check uses an absolute
  plus relative tolerance of `1e-11 * (1 + abs(expected))`.

These checks exercise a standalone C++ pair and a GDScript reference.
Installed native pair dispatch, real-time cost, a compatible powered tug,
flight envelopes, actual line data and collision clearance remain open.
