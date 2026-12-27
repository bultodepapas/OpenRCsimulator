# SG-07–10/15 · AI aerotow and coupled physics

## Airborne flight cards

[Fly the trial](../../../docs/plans/glider-soaring/README.md#fly-the-experimental-ai-tow) or use the [checked runner](../../../docs/tools/shared.md#one-godot-script) with the absolute path to a script below. For example, from the repository root on a suitable test host, run

```sh
OPENRC_TELEMETRY_DISABLE=1 python3 tools/godot/run_checked.py --timeout 360 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/glider-soaring/tow/test_mission.gd" -- --native --breeze --release=20 --seconds=36
```

Omit `--native` for reference aircraft stages. With that flag each test refuses flight-stage fallback. The app normally uses the [reference line](../../../app/vehicles/glider/tow_line.gd). For the separate [native line](#optional-flight-line-extension) test, pass `--native --extension="$work/openrc_tow_line.gdextension"` to the mission or recording script. Load only a trusted local build.

- [Detached evaluation](test_detached.gd) compares the first RK load with the independent solo session over eight steps per aircraft.
- [Mission](test_mission.gd) exercises both pairs, opening at all four guidance phases, a rejected third stage, restore before and after opening, stale and repeated commands, slack, automatic limits and a low-altitude stop. Run `--seconds=42 --release=20`, `--breeze --seconds=45 --release=30` and `--breeze --seconds=18 --release=2` for nominal, missed and early commands. The flight checks include climb, heading, opening tick, absence of residual tension and bounded orbit radius after 12 seconds of recovery.
- [Recording](test_record.gd) checks exact accepted frames, block boundaries, tampering, gaps, truncation and generation changes. [TowRecord](../../../app/vehicles/glider/tow_record.gd) stores shaped pilot commands and results in a checksummed ORTW0001 file. The verifier needs the same model, weather, solver and reset generation. It steps a fresh pair from zero and compares every frame. The app does not import these files as solo ORFL flights. The separate C++ fixture below has its own replay format.

### What advances

[One sampled model](../../../app/vehicles/glider/tow_pair.gd) gives the 240 Hz kernel the tug body, the glider body in the continuous tail, and both additional continuous states. The [private aircraft evaluators](../../../app/vehicles/glider/tow_actor.gd) supply solo stage loads and sampled actuators. Only the pair steps. Both use the same spatial weather parameters and time. The breezy profile is from 135° at 1.5 m/s at 10 m with height variation. Initial air-relative trim is rotated into the climb before adding local wind. The controller holds commands for four ticks, with immediate resampling at release. It steers the tug only.

| Estimated trial parameter | Trainer and Turbo Lumber | Minuet and electric Stik 6S |
| --- | --- | --- |
| Entry TAS | 13 m/s | 15 m/s |
| Line length, stiffness, damping | 20 m, 32 N/m, 4 N s/m | 25 m, 70 N/m, 10 N s/m |
| Tug arm in FRD metres from CG | (−0.07, 0, −0.10) | (−0.07, 0, −0.10) |
| Glider arm in FRD metres from CG | (0.38, 0, 0) | (0.52, 0, 0.12) |
| Trial tension cutoff | 18 N | 55 N |
| Swept CG separation stop | 3 m | 4 m |

The spring acts at the rotating hooks in every common RK stage. Its force is zero while slack and never pushes. A release opens before the first stage, records discarded elastic energy and applies no impulse. The cable disappears. Pilot command takes priority over timeout and trial limits on the same tick. The other limits are hook distance below 65% of line length, CG height difference above 55% of line length and either CG below 18 m. The tug chooses the side with greater clearance from a five-second projection of the glider, with a northward preference. It steers around that ground point using ground velocity and regulates speed using TAS.

**Scope.** This is a software trial with an approximate initial trim and trial limits. The tugs use the existing fixed-voltage supplies. The Minuet keeps its battery state, stopped shaft and visually folded blades. There is no measured hitch, airframe clearance proof, inter-aircraft wake, loose rope after release, line break model, automatic landing, audio, radio binding or collision response. The swept segment guard and 3 m floor terminate the exercise. They cannot certify continuous clearance. Physical calibration, real-time performance and pilot acceptance are open. See the [mission gates](../../../docs/plans/glider-soaring/10-ai-aerotow.md#7-work-order-and-exit-tests).

### Development results on 27 December 2026

Linux Godot 4.8 beta 2, C++ flight stages and development C++ line. Both neutral-stick pairs started at 40 m. In calm air, the Trainer and Minuet reached 70.23 and 74.76 m at manual release at 20 s. Peak tension was 2.51 and 11.68 N respectively. With the southeast wind and a missed prompt they reached 77.62 and 83.01 m at the 24 s automatic release, with peaks of 2.68 and 16.26 N. Both also completed the early 2 s release card. The largest observed absolute radius error after the settling interval was below 1 m across these six runs. These are regression observations for the simulated aircraft. Both carry existing pitch inertia plausibility warnings.

## Isolated zero-gravity fixture

This [M2a fixture](../../../docs/plans/glider-soaring/06-interface-contracts.md#first-pair-experiment)
isolates two rigid bodies connected by a unilateral spring and damper. The masses,
inertias, hooks and line coefficients are synthetic. Both actors run with zero
gravity and no external forces. There is no aircraft, wind, contact, tug guidance,
line break or playable launch here.

## Run from the repository root

Follow the [host rules](../../../docs/tools/test-hosts.md) for a focused check.
The pair executable accepts an optional path for a temporary numerical comparison tape.

```sh
set -eu
work="$(mktemp -d)"
c++ -std=c++17 -ffp-contract=off -fno-fast-math -Wall -Wextra -O0 \
  research/glider-soaring/tow/test_pair.cpp -o "$work/test_pair"
"$work/test_pair" "$work/pair.csv"
c++ -std=c++17 -ffp-contract=off -fno-fast-math -Wall -Wextra -O0 \
  research/glider-soaring/tow/test_replay.cpp -o "$work/test_replay"
"$work/test_replay"
c++ -std=c++17 -ffp-contract=off -fno-fast-math -Wall -Wextra -O0 \
  research/glider-soaring/tow/test_flight_line.cpp -o "$work/test_flight_line"
"$work/test_flight_line"
OPENRC_TELEMETRY_DISABLE=1 python3 tools/godot/run_checked.py --timeout 90 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/glider-soaring/tow/test_reference.gd" -- "$work/pair.csv"
```

## Optional flight-line extension

The fixture and [research binding](flight_line_binding.cpp) share the [instantaneous line evaluator](flight_line.hpp).
It accepts two 13-value trial bodies, their CG-relative FRD hook arms in metres, unloaded
length in metres, stiffness in N/m, damping in N s/m and attachment state. It returns
NED endpoints, both FRD wrenches, separation and rate, tension and stored energy.
An empty result rejects the stage. Neither integration nor release policy lives in this binding.

For Linux x86-64, reuse the built godot-cpp archive from the [native kernel](../../native-kernel/README.md)
with its [locked toolchain](../../native-kernel/toolchain-lock.json). Keep the extension in the
temporary directory above. This separate development build has no packaged runtime admission.

```sh
research/glider-soaring/tow/build_flight_line.sh \
  "${OPENRC_NK_TOOL_ROOT:-$PWD/tmp/native-kernel}/godot-cpp" "$work"
OPENRC_TELEMETRY_DISABLE=1 python3 tools/godot/run_checked.py --timeout 90 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/glider-soaring/tow/test_flight_line.gd" -- "$work/openrc_tow_line.gdextension"
```

The [flight-line check](test_flight_line.gd) requires the requested `OpenRCTowLine` class
and compares every returned field with the [GDScript reference](../../../app/vehicles/glider/tow_line.gd).
Omit the final descriptor argument to run only the reference cases. Selecting a native
aircraft stage does not imply that the separate line binding is loaded.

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
