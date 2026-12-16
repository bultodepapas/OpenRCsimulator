# ONE-4d stock Stik airborne binding

This experiment owns one fixed-step session in a separate process. It exercises the session dependency of [native shadows 1a.1](../../../docs/plans/native-shadows/implementation.md#admission-of-a-live-producer). There is no renderer dependency or change to the simulator. Never run it as a parallel solver for a running flight.

## Build and compare

From the repository root on Linux x86-64, use GCC 13 and the OpenSSL 3 development package. The first command group builds the session from the checked-in installation and the existing native kernel headers. No engine, extension, model loader or graphics SDK is needed to build or run it.

```sh
work=$(mktemp -d)
src=research/one-engine/stik
g++ -std=c++20 -O2 -ffp-contract=off -fno-fast-math -pthread -Wall -Wextra \
  -Iresearch/native-kernel/src -Inative/presentation/include \
  native/presentation/handoff.cpp native/presentation/sha256.cpp "$src/stream.cpp" -lcrypto -o "$work/stream"
printf '1 step 0 0 0 0.3\n2 pause\n3 step 0 0 0 0.4\n' | "$work/stream"
```

For requalification use the [pinned engine and checked runner](../../../docs/tools/shared.md#one-godot-script) with the [native backend](../../native-kernel/README.md#normal-flight-backend-selection). Follow pool and host admission where configured. The following is the local route.

```sh
for task in prepare reference; do
  python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
    --headless --path app --audio-driver Dummy --script "$PWD/$src/$task.gd" \
    -- "$work/$task.bin" || exit 1
done
python3 "$src/verify.py" "$work/stream" "$work/reference.bin" "$work/prepare.bin"
python3 -B "$src/verify_live.py" "$work/stream" "$work/reference.bin"
```

[Preparation](prepare.gd) calls the validated aircraft loader, wheel profile, level trim, attitude, wake and inertia owners without starting a flight. It pins the source and wheel profile hashes and order. Compare the regenerated file byte for byte against [stock.inc](stock.inc). Review a changed installation and the numerical comparison before updating it. The [separate oracle](reference.gd) uses the external flight driver, verifies a whole native tick answer for every accepted step, and writes raw pilot packets and expected results. Only pilot commands and session operations reach the candidate. [Verification](verify.py) runs it in an empty working directory with an empty environment.

## Transaction and scope

[Airborne](airborne.hpp) binds the kernel's pre-step, joint evaluation, rigid-body derivative and RK4 to a scratch candidate. The stock Jensen Ugly Stik 60 has fixed tricycle gear. The default launch is at 45 m heading north with calm air, sea-level density and the engine running. The [Club launch](#calm-club-launch) starts at rest. The controller adds trim, saturates the three axes and uses absolute throttle. Control surface angles come from accepted servo positions. Loads are from the first stage and body position is the accepted endpoint. A refusal emits no pose. The last endpoint survives invalid input, pause, a missing save and an unsupported approach. An integration fault latches until reset or restore.

[The line interface](stream.cpp) emits initialization at ID zero. Send contiguous decimal request IDs starting at one, a space and one of the following operations.

| Request | Effect |
| --- | --- |
| `step roll pitch yaw throttle` | Advance 1/240 s with external pilot commands before trim. Axes range from −1 to 1 and throttle from 0 to 1. |
| `pause`, `resume`, `save` | Hold, release or retain a local checkpoint. No pose publication. |
| `restore` | Restore that checkpoint on a new paused branch in the current run. |
| `reset` | Start another run and keep the compatible save. |
| `redraw [wide\|high\|wide-high]` | Request one [paused view](#paused-view-requests) of the current intact or retained wreck endpoint. The physical operation and tick stay fixed. |

Each receipt carries request ID, acceptance, run, branch and operation for this one installation. A valid next ID with an operation consumes the request even on refusal. Duplicates and gaps leave the sequence unchanged. Refusals include a reason. Publications append `pose`, tick and 57 binary64 values in round-trip decimal form. Their order is trimmed inputs (4), previous and current rigid bodies (13 each), auxiliary state (14), wheel rates (3), loads (6), then right aileron, left aileron, elevator and rudder in degrees.

On 13 December 2026, Linux x86-64, GCC 13 and Godot 4.8.beta2.cafc17a19 matched every bit of those 57 values at launch, over 960 steps with trim, varying controls and saturation, at reset and paused restore, and for 480 repeated steps. The same checks passed with AddressSanitizer and UndefinedBehaviorSanitizer. A separate descent with pitch −0.29 and throttle 0.3 retained tick 754 when stage 755 entered the excluded altitude range.

## Keyboard input

Place `--keyboard` after the optional flight profile and before the output mode. Replace `step` with `ID keys MASK`. The decimal byte is the complete pressed set. Increasing bits select Left, Right, Up, Down, A, D, S and W. Send zero on release. Each opposing pair cancels. The command advances one tick under `--view` and holds the raw set at 240 Hz under `--live-view`. A new ID replaces the set. Other session operations keep their existing syntax.

The stock sport profile uses the [virtual sticks](../../../app/input/commands.gd) and [manual rates](../../../app/sim/flight_session.gd) before the installed trims and physical servo response. The [installation](prepare.gd) pins the rates and expo. Throttle starts at the selected launch trim and holds when released. Pause stops sampling as a menu hold would. Resume waits for a fresh key set. Restoring a checkpoint hands control back with centred sticks and the recorded throttle. Reset recentres them and restores launch throttle. A refused command cannot advance a virtual stick.

The [independent session](reference.gd) injects physical key codes into Godot and uses the ordinary keyboard sampler with the native backend. Run the [comparison](verify_keyboard.py) with the executable from the build above.

```bash
for direction in east west; do
  python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
    --headless --path app --audio-driver Dummy --script "$PWD/$src/reference.gd" \
    -- "$work/keyboard-$direction.bin" "keyboard-$direction" || exit 1
done
python3 -B "$src/verify_keyboard.py" "$work/stream" "$work"
```

On 14 December 2026 Linux matched all 57 binary64 values on each Club heading for 720 steps plus 700 after handing back a checkpoint saved with a partially deflected stick. The clocked check compares packed poses against the same accepted key intervals in single-step playback. Scripted keys do not establish human input latency or radio support.

The [keyboard flight window](../../../native/README.md#keyboard-flight-window) uses `--keyboard --pilot-view`. Every command starts with the dispatch time in local monotonic nanoseconds (POSIX `CLOCK_MONOTONIC` or the [Windows performance counter](../../../native/presentation/include/session_clock.hpp)), then a space and the ordinary command. A line of the form `STAMP_NS poll` refreshes the connection without changing the input ID or advancing the operation sequence. While controlling flight the window sends a pulse after 100 ms without another command. The owner checks liveness before each active tick. It exits on a stale channel after 750 ms or on a zero, decreasing, future or expired timestamp. A full command pipe terminates the session. Neither the terminal nor the comparison protocols require pulses.

## Ordered incident history

For a runway profile put `--incidents` after optional `--keyboard` and the optional transfer mode ([`--impact`](#first-impact-packet), [`--breakup`](#classified-impact-packet), [`--crossing`](#displayed-impact-packet) or [`--articulated`](#articulated-impact-packet)). Put it before `--view`, `--live-view`, `--timed-view` or keyboard `--pilot-view`. Redirect stderr to a fresh file or drain it concurrently. The pilot trace also enables endpoint timing. For example, hold a dive through the first strike and hull stop, then reset.

```bash
{ for i in {1..419}; do echo "$i step 0 -0.29 0 0.2"; done; echo '420 reset'; } | \
  "$work/stream" --final-east --incidents --view > "$work/poses" 2> "$work/history"
```

The [local recorder](incidents.hpp) consumes the [handoff](../../../native/README.md#bounded-publication) synchronously before pose replacement. It acknowledges each removal after copying it to preallocated memory. The clock does no history I/O. A strike is a separate accepted operation at the same tick. A refusal advances neither operation nor cursor. Reset or restore starts a new epoch at cursor zero and records the installed ownership, including restored damage, without replaying any strike.

Read these space-separated lines from stderr after shutdown alongside the ordinary diagnostics.

```text
STIKBUILD1 executable_sha256 nk-stage-rk4 standalone-cpp profile installation controls weather_v3_or_dash
STIKE1 profile installation count
STIKE1_ROW input epoch run branch operation tick kind cursor ordinal removed remaining strike_tick guard point
[STIKF1 operation cursor transferred_part fragments]
STIKE1_END epoch run branch operation tick cursor remaining
STIKSTATE1 operation tick guard point strike_tick pending_strike binary64_hex
STIKC1 profile installation axes|keys|axes-impact|keys-impact|axes-breakup|keys-breakup|axes-crossing|keys-crossing|axes-articulated|keys-articulated count
[STIKB1 ordinal]
STIKC1_ROW ordinal input source result epoch run branch operation tick cursor remaining command_hex
STIKC1_END count epoch operation cursor
```

The masks use bit value 1 for the airframe including the replacement hub and stubs, and 2 for intact blades. Checkpoint rows remove zero. At a terminal stop the source loses its remaining parts together, blades first if present. Both rows show the final source mask. The default discards them. With any transfer mode, each terminal `STIKE1_ROW` is followed by `STIKF1` with the same operation, cursor and removed part, plus the complete wreck mask. Restoring a stopped checkpoint installs that mask with cursor and transferred part zero. The suffix in both `STIKC1` and `STIKJ2` selects the terminal packet on replay. The incident bits never count individual wreck groups. Guards are `active`, `hull_contact` and `gear_limit`.

Require one `STIKSTATE1` for each commit in operation order. This is the complete accepted [State](airborne.hpp), including a pending strike before the same-tick intervention. Guard is the integer Step value, pending is 0 or 1. The final field holds 56 binary64 words in hexadecimal, most significant digit first, 16 digits each. Read previous body (13), body (13), auxiliary state (14), controls (4), wheel speeds (3), travel (3) and loads (6). Do not serialize struct padding. The lab keeps up to 8,192 states in memory only when recording.

Read the two histories separately. `STIKE1` holds up to 256 checkpoints and removals. `STIKC1` holds up to 65,536 ordered results on Club and 8,192 on other launches, including initialization. A clocked Club recording stops before a slot with fewer than four free decisions. Its one-based ordinal distinguishes duplicate or invalid IDs. The sources are `initialize`, `command`, `held` (automatic reuse), `strike` and `visual`. A strike may precede the result of the same input at the same tick. `commit` changes the accepted operation. `accepted` covers save, pause and resume. `redraw` references an existing endpoint. Other results give the refusal reason. Each row carries the key, event cursor and mask **after** that decision.

Decode the final field as the hex bytes of the command including its ID, excluding the pilot timestamp and LF or CRLF terminator. A dash means no bytes. The input limit is 256 bytes. Require a successful exit, both declared counts, contiguous ordinals and both footers. Overflow invalidates the recording. A consumer that stops reading stderr can delay shutdown. No session recording is written on the clock.

The [capacity and stall checks](../../../native/tests/shadows/incidents.py) fill the pose pipe across a strike, hull stop and reset on POSIX. The [connected test](../../../native/tests/shadows/incident_session.py) instead relays selected live frames, skipping every damaged pose before the terminal notice. Neither promises durable history or external acknowledgements.

### Replay a clocked trace

Before the trial save an independent SHA-256 of the producer, build inputs, runtime library identities and selected installation. Keep the executable and libraries unchanged throughout recording and replay.

For audits and journals the [producer](producer.hpp) hashes its executable once before the clock starts. It requires a readable image up to 256 MiB. Linux opens `/proc/self/exe`, Windows uses the main module path and macOS checks the open file against the mapped main image. The header identifies the standalone C++ stage evaluator and RK4 step, profile, installation, controls, terminal policy and Club weather digest (`-` outside Club finals). It excludes linked library versions, compiler flags and renderer identity. These records detect mismatches. They cannot authenticate a recording.

Run the [verifier](../../../native/tests/shadows/replay_trace.py) only after a successful producer exit. Keep stdout on a pipe under the live protocol. This Linux example uses the producer from [the CPU build](../../../native/README.md#cpu-test-coverage).

```bash
set -eo pipefail
program="$work/cpu/stik_stream"
digest=$(sha256sum "$program" | cut -d' ' -f1)
printf '1 resume\n2 keys 2\n3 save\n4 pause\n5 redraw\n6 restore\n7 reset\n' |
  "$program" --soft --keyboard --incidents --timed-view 2>"$work/source.log" |
  cat >"$work/received.wire"
python3 -B native/tests/shadows/replay_trace.py "$program" "$digest" "$work/source.log" "$work/received.wire"
```

The verifier requires one leading `STIKBUILD1` in the history. The captured executable digest, independent digest and replay file must agree before launch. A byte-identical copy may move. The verifier sends the original commands and one `H` per repeated sampling attempt and one `V` per active release slot to `--incidents --replay-view`. The owner regenerates the strikes and terminal guard. It never receives a prerecorded pose. Compare both histories and every committed state bit for bit, including dropped poses. Check every received record against the regenerated stream, including launch and the final drained endpoint. A held attempt without an armed command fails. An optional `STIKB1` immediately before a redraw decision records a pending output write at that ordinal. Replay supplies that transport condition with the original request. The owner checks the pause, guard and command again. It rejects a pending-write marker on any other request. The POSIX stall test requests a redraw before the reset pose can leave the pipe. Removing the marker must break replay.

The [negative cases](../../../native/tests/shadows/replay_test.py) change a single load bit without changing the visible pose, remove a snapshot and substitute histories, pose bytes and the producer identity. A match covers the standalone accepted state. It cannot verify unseen display bytes, qualify simulator flight logs or recover an interrupted trace without its footers.

### Recover an interrupted recording

For runway profiles use `--journal NEW_FILE --timed-view` or `--keyboard --journal NEW_FILE --pilot-view`. The [window launcher](../../../native/README.md#keyboard-flight-window) accepts `--journal=ABSOLUTE_PATH` after its pilot option. Without `-trace` the launcher passes `--journal-only NEW_FILE --pilot-view` to the keyboard producer. It checks completeness at exit and omits timing and normal stderr output. Only prefix verification is available from that file. The [writer](recording.hpp) exclusively creates the file and synchronizes a `STIKJ2` header with the same fields as `STIKBUILD1` before publishing the initial pose. It reads immutable decisions on a separate thread, synchronizes each batch and then appends `STIKJ2_SYNC` with the last included ordinal. The simulation never waits for storage while stepping. A strike and the attempt that caused it share a publication boundary. Keep stdout on a pipe and stderr on a separate file. Recording limits are the same as [incident history](#ordered-incident-history).

With the program and digest from the preceding example, use a fresh directory for each run.

```bash
run=$(mktemp -d)
printf '%s\n' "$digest" >"$run/producer.sha256"
printf '1 save\n2 step 0 -0.29 0 0.2\n3 pause\n4 restore\n' |
  "$program" --final-east --journal "$run/flight" --timed-view 2>"$run/source.log" |
  cat >"$run/received.wire"
python3 -B native/tests/shadows/recover_journal.py "$program" "$(cat "$run/producer.sha256")" "$run/flight"
```

Use the [legacy tools at `631e8e779`](https://github.com/bultodepapas/OpenRCsimulator/tree/631e8e779f46d7ebe25daf7f21953411b2f2e236/native/tests/shadows) with the original producer and independently recorded digest for old `STIKJ1` journals or reports without `STIKBUILD1`. The current verifier rejects them. Never add a capture identity after the fact.

After a process interruption the [reader](../../../native/tests/shadows/recover_journal.py) replays through the last complete synchronization marker. It checks the original order of commands, accepted states and incident rows. It reports the ignored byte count after the marker. Earlier missing or conflicting decisions fail recovery. No marker means no verified prefix. Retain the original file unchanged.

The [interrupted moving restore](../../../native/tests/shadows/recording_test.py) uses the [live driver](../../../native/tests/shadows/moving_session.py) without a viewer. After missing the impact, the selected stream resumes at a paused wreck, advances, resets and restores. Read the restored redraw and wait for its seal. Kill the producer with input still open. Run `ctest --test-dir "$build" -V -R '^stik_recording$' --no-tests=error` with the built-in producer.

For this check only, pass `observed_through_seal` to `recover` to require ordered, byte-identical records from launch through the final sealed publication. Intermediate poses can be absent. A torn seal, stale pose, missing endpoint or corrupted roster must fail that comparison. If a crash leaves the last sealed pose undelivered, omit this argument to verify the journal alone. The recording cannot prove receipt.

A prefix cannot certify a complete session, missing display observations, the unsealed tail or persistence after an OS crash or power loss. An orderly run still needs a successful process exit, both history footers and the [full replay check](#replay-a-clocked-trace). The [connected test](../../../native/tests/shadows/incident_session.py) requires the complete synchronized recording to regenerate the same shutdown report. The file carries no proof of authenticity. Preserve the original profile, input mode and build identity independently.

## Clocked terminal input

The default stream runs one step per command. On Linux use `"$work/stream" --live | cut -d' ' -f1-7` for [clocked input](live.hpp). Type `1 step 0 0 0 0.3` to start. The last accepted pilot command remains active at 240 Hz. Its ID repeats with each new operation. Type `2 pause` to stop and `3 resume` followed by `4 step -0.1 0 0 0.3` to resume with a different command. A pause, restore, reset or unsupported altitude disarms the held packet. Send EOF to exit.

The session samples at most one complete line of up to 256 bytes per slot on absolute monotonic deadlines. It ignores partial lines until the newline arrives. A refused command never supplies the next pose. While running, a valid previous pilot command continues independently. On POSIX, standard output must be a dedicated pipe with at least 1600 atomic bytes. A full pipe drops whole telemetry records, including command responses. Readers must detect gaps. No incident or reliable control channel uses this path.

Use `--view` or `--live-view` to supply the [standalone diagnostic viewer](../../../native/README.md#airborne-stik-stream). The airborne profile emits accepted STIKA1 poses. Runway profiles use the records below. The presentation owner advances instantaneous opaque propeller phase at the prescribed 240 Hz endpoint cadence before any telemetry drop. Launch and reset start at zero phase. Only [articulated restore](#articulated-impact-packet) retains the saved phases. A display tick never advances the physics. `--view` uses one step per command. `--live-view` uses the monotonic clock, requires a dedicated pipe with 512 atomic bytes on POSIX and retries the latest pending pose during holds. Ordinary live diagnostics report the last four refusals after the clock stops and flag truncation. Use [ordered history](#ordered-incident-history) for complete command outcomes.

**Command history check for [1a.1](../../../docs/plans/native-shadows/implementation.md#sealed-events-and-droppable-snapshots).** Compare the same numbered requests with and without the clock. Use the Linux build above. Keep stdout on a pipe in live mode.

```bash
set -eo pipefail
for mode in --view --live-view; do
  printf '1 save\n2 pause\n3 resume\n4 bad\n5 bad\n6 bad\n7 bad\n8 bad\n9 bad\n' |
    "$work/stream" --soft --incidents "$mode" 2>"$work/$mode.log" | cat >/dev/null
  grep -qx 'STIKE1_END 1 1 1 1 0 0 3' "$work/$mode.log"
  grep -qx 'STIKC1_END 10 1 1 0' "$work/$mode.log"
  grep '^STIKC1_ROW' "$work/$mode.log"
done
```

Expect one initialization, three accepted controls and six invalid commands in both modes. The original live comparison at `e7c562aec` lost five of the nine command outcomes despite a valid incident footer. No request in this check advances the accepted operation.

### Paused view requests

A paused `redraw` sends an STIKR1 reference to the last accepted pose, except after a [visual release update](#classified-impact-packet). It carries its own request ID and the unchanged run, branch, operation and tick. A pending unsent pose takes precedence over a redraw. A running flight, fault, withdrawn impact or unsent record makes the request unavailable. The [runway check](verify_runway.py) compared the resumed state, instantaneous blades and wheel phases after two redraws at tick 4,707 with uninterrupted flight.

Use `redraw wide`, `redraw high` or `redraw wide-high` for a [single view change](../../../native/README.md#paused-camera-and-sun). For an intact pose or impact at frame zero, `STIKR2 input run branch operation tick edit` carries `w`, `h` or `b` respectively. At positive wreck age the producer instead appends `:w`, `:h` or `:b` to the action of a complete STIKV packet. For example, `r42:b` requests both changes at restored frame 42. Its action is at most six characters, shorter than `restore`. The contact tag still covers the underlying physical endpoint. Replay checks the exact view request and publication bytes separately.

The edit belongs to this request only. Plain `redraw`, resume and restore use the viewer defaults. An undelivered edit cannot affect a later frame. A successful command can still be superseded before display. Match viewer receipts to the input ID to establish delivery.

Windows byte pipes may accept only a prefix. The writer retains one unfinished record and completes it before a strike, a replacement pose or a reset. A zero-byte write can still drop an untouched telemetry record. Exercise the short-write transitions on either platform with a C++20 compiler.

```sh
g++ -std=c++20 -Wall -Wextra -Inative/presentation/include "$src/verify_pipe.cpp" -o "$work/verify_pipe"
"$work/verify_pipe"
```

The [pseudo-terminal check](verify_live.py) matched 240 consecutive states from one held command including a partial input, then changed roll after a paused refusal and reset the session. With a 4096-byte pipe and a reader stalled for 0.2 seconds, one run skipped 44 telemetry records and resumed at the current tick. The regular and sanitizer builds passed. These are scripted terminal tests. Physical controller input, display feedback, sustained scheduling performance, full checkpoint and log compatibility and vehicle validation remain open.

The default binding declines every RK stage and endpoint at or below the installation's ground-effect reach.

### Accepted endpoint clock

Use `--timed-view` instead of `--live-view` for the short [window timing check](../../../native/README.md#flight-timing). Supply a dedicated output pipe and redirect stderr to a fresh regular file. The viewer receives the same atomic records. The producer reserves two time records per decision before launch and writes them to stderr only after the live loop exits. Exhaustion or a clock error invalidates the trace and returns failure at shutdown. Ordinary modes allocate no timing buffer.

Each `input_ns` or `endpoint_ns` record carries request, run, branch, operation, tick, earliest and latest local monotonic nanoseconds in the [keyboard clock domain](#keyboard-input). Input records identify the pre-command state just after reading the next valid request ID and verb. A refusal can have an input record. Only published changes get endpoint records, even if the pipe later drops a pose. For a step, sample immediately before invoking the owner and again at receipt construction after presentation phases advance. Other records use one timestamp. A held redraw retains the source endpoint. Timing traces supplement the separate refusal and flight records. They cannot reproduce the pilot or simulation on their own.

A strike callback can publish an instant inside the next step's interval. The callback keeps the previous tick and takes its own operation. A `visual_ns` row adds the wreck frame after the tick. Its two identical times record publication preparation, including paused redraw and restore, before any pose replacement. The [pilot timeline](../../../native/README.md#pilot-timeline) matches those rows to regenerated visual frames separately from solver commits. The same 8,192-record limit applies across all three kinds.

## Flat runway

Put `--runway` (north), `--runway-east` or `--runway-west` first, before any mode flag. The chosen heading remains fixed for launch and reset. This opts into calm air, a flat plane at zero, the stock three springs, the existing wheel and ground-effect laws and the legacy terminal hull. There are no scenery proxies, surface overrides, water or track. The profile uses the scripted FlightSession guard with manual restart. It does not qualify the player's soft contacts, propeller strikes, damage, terrain, weather or aftermath.

The current physical endpoint commits before the next pilot request checks the hull and then the gear. At that boundary hull contact takes priority over excess spring travel. The next step is refused with `hull_contact` or `gear_limit`. Reset or restore a safe checkpoint to continue. By default a terminal endpoint or its restored checkpoint sends an STIKH1 hold instead of an intact pose. The status carries the common identity, guard, zero-based point index in the installed hull or gear, CG speed and tick sink rate in m/s. These values matched both reference crashes. A separate Linux live test stalled a 4,096-byte pipe for 3.6 seconds through the impact, received the hold while the clock was still running and recovered by reset. The latest complete status can supersede an earlier unread one. This channel cannot replay incidents.

STIKG1 adds three signed wheel phases and three nonnegative spring displacements to STIKA1, left, right and nose in each group. Phase uses the two endpoint speeds of each accepted tick, the installed radii and the signed trapezoid from [GroundGear](../../../app/render/ground_gear.gd). Restore resets phase and retains compression.

### First impact packet

Add `--impact` after the runway profile and optional `--keyboard`, before recording flags and the view mode. For example use `--final-east --impact --journal NEW_FILE --timed-view`. Only terminal output changes. This mode keeps the [first wreck pose](../../../native/README.md#first-impact-transfer) available for redraw after an explicit pause. Further steps are still refused. An active restore or reset permits flight again.

```text
STIKX1|STIKX2|STIKX3 input run branch operation tick step|restore guard point fragments cursor @payload [strike_tick]
```

Use X1 for rigid, X2 for soft and X3 for Club. X2 and X3 require a strike tick, zero for intact. The [codec](../../../native/presentation/include/stik_impact.hpp) uses padded Base64 over big-endian binary64 words. Read the 23 STIKG1 scalars, the two north winds for Club only, then body velocity (3 m/s components), body rates (3 rad/s components) and down displacement divided by the tick duration (m/s). The longest line uses 507 bytes including LF. A missed strike still leaves only the hub and stubs on the airframe. Restore resets wheel and propeller phases and installs the checkpoint census without repeating a detach.

The [interruption check](../../../native/tests/shadows/recording_test.py) kills the clocked producer after synchronizing a broken and an intact impact in separate runs. It verifies the last accepted operation and the following refused step. A torn transfer recovers only the preceding seal. Changing a sealed fragment mask fails recovery.

### Classified impact packet

Use `--breakup` in the same position as `--impact`. The [contact report](contact.hpp) reads the accepted pair without changing the solver. The stopping point determines the component. The first unambiguous hull crossing supplies the horizontal location. Otherwise use the current hull point, or the CG for a gear limit. Grade the current point velocity including rotation, with CG speed for gear. Both use the installed arm for effective mass. Only terminal soft hull rules impose a C2 minimum.

```text
STIKD4|STIKD5|STIKD6 input run branch operation tick step|restore code strike_hex @payload
```

D4–D6 extend X1–X3 respectively. Append four binary64 values in order, contact north and east (m), aircraft mass (kg) and normal energy (J) before surface transfer. Use lowercase hexadecimal for the strike tick, zero for intact. The reader rejects the earlier D1–D3 and V1–V3 records.

The [maximum-width restores](../../../native/tests/shadows/breakup.py) use 510 bytes with 34 words and 509 bytes for Club with 36 words, including LF. Both ends enforce the [Club weather horizon](final.inc) of 20,736,000 ticks. This limits the tick to eight decimal digits and a prior strike to seven hexadecimal digits. The decimal [code](../../../native/presentation/include/stik_impact.hpp) packs these fields, numbered from the least significant bit.

| Bits | Meaning |
| --- | --- |
| 0–4 | Hull index 0–25 or gear index plus 26 |
| 5–6 | Transfer cursor 0–2 |
| 7–9 | Severity 0–4 |
| 10–14 | First crossing index plus one, zero for fallback |
| 15–16 | Rough 0, runway 1, mown 2 |
| 17–18 | No soft hull rule 0, energy 1, depth 2 |

For every classified terminal contact, including C0–C2, clocked views advance [wreck motion](../../../native/README.md#motion-after-impact) for eight seconds of active time. The release window ends at 350 ms. The flight guard stays latched. Each 240 Hz interval ends before sampling the next command. Every second interval publishes a 120 Hz visual frame. Recording emits `visual wait` and `visual present` decisions for these two slots. They neither commit a state nor move the incident cursor. Replay consumes one `V` per slot. Synchronous `--view` has no automatic clock.

```text
STIKV4|STIKV5|STIKV6 input run branch operation tick sN|rN code strike_hex @payload
```

Use the D packet's profile, code and complete payload. The action combines the original step (`s`) or restore (`r`) with visual frame N, decimal 1–960. A consumer can miss the original transfer. For the same physical key require an identical endpoint and increasing frame, or the same frame with a newer redraw ID. The first update uses the impact request ID. After resume, use the resume ID. A paused redraw at positive age repeats the full V packet under the redraw ID.

The standalone save retains the frame and any half-frame in the presentation owner. Restore installs that age on a new paused branch with cursor zero. At frame zero it sends D, otherwise V. Reset cancels the active clock and keeps the saved checkpoint. The physical state format is unchanged.

#### Displayed impact packet

Use `--crossing` in place of `--breakup` to match [Main’s crash pose](../../../app/main.gd). The [producer](contact.hpp) publishes the estimated first hull crossing when available. Its fraction lies in (0, 1] between the previous and detected state. This is independent of the rendering clock. Gear limits and unresolved crossings use the detected pose and fraction one. The crossing point, trigger point and current velocity can belong to different samples. The class, weather observations and physical history stay at detection.

```text
STIKD7|STIKD8|STIKD9 input run branch operation tick step|restore code strike_hex @payload tag
STIKV7|STIKV8|STIKV9 input run branch operation tick sN|rN code strike_hex @payload tag
```

The three profiles retain the D4–D6 order. Each packet carries both poses so even the first late V record can reconstruct the impact. The prepared twin does not read the four flying servo angles, throttle, steering or three wheel angles. This format omits those values. It cannot reconstruct continuous live articulation.

| Binary64 offsets, zero-based | Values |
| --- | --- |
| 0–6, 7–13 | Detected then displayed pose, each NED position in metres and body quaternion wxyz |
| 14–18 | Display fraction, diagnostic propeller phase in radians, model CG xyz |
| 19–21 | Detected gear travel in metres, left, right and nose |
| 22–23, Club only | North winds at the aircraft and mast |
| Last 11 | Detected body velocity, rates and down displacement per second, then contact north, east, mass and normal energy |

The [tag](../../../native/presentation/include/stik_impact.hpp) is the first eight lowercase SHA-256 hex digits over the following ASCII fields joined with single spaces, without LF. Use the profile digit, run, branch, operation, tick, `s` or `r`, code, decimal strike tick and Base64 without `@`. This catches accidental substitution. The producer owns the hull calculation. The tag neither authenticates the sender nor verifies the geometry. The longest encodings fit in 507 bytes for D7/D8 and 510 for D9 including LF.

#### Articulated impact packet

Use `--articulated` for a first crossing with frozen moving parts. Rigid, soft and Club profiles use `STIKDA`, `STIKDB` and `STIKDC` respectively. Later frames use `STIKVA`, `STIKVB` and `STIKVC`. Preserve the [displayed packet](#displayed-impact-packet) fields and limits with these changes.

1. Start the payload with 12 big-endian binary32 render values. Use the four actual surface angles in degrees (right, left, elevator, rudder), throttle, steering in radians, three wheel angles in radians and three gear displacements in metres. Both triples use left, right, nose order. Freeze the propeller at the previous flying phase when the stopping step commits. Integrate wheel speeds through the accepted contact tick. Control deflections and gear travel use the detected state.
2. Append binary64 words 0–15 and 22 onward from the displayed packet. The 48-byte prefix replaces six words. The model CG comes from the mandatory initialization. The tag uses the profile letter and prefixes the last field with the Base64 of those three initial binary64 CG words, without a separator. The 512-byte limit still includes LF. Render values never feed the solver.
3. Save the four rotational phases with the checkpoint. A flying restore uses `STIKG2`, `STIKS2` or `STIKW2` with the matching version 1 layout. Only `restore` accepts version 2. A terminal restore retains the frozen articulation even when the first delivered packet is a late V frame.

The [reader and replay tests](../../../native/tests/shadows/articulated.py) cover missed poses, a save one tick before impact, same-tick blade loss, paused restore during motion and a substituted CG. See [ground placement limits](../../../docs/plans/native-shadows/stik.md#first-contact-pose) before interpreting the rendered height.

#### Compare launch and motion

For a [passive comparison](compare_impact.gd), use a fresh absolute `work` directory and a [Vulkan build](../../../native/README.md#device-test-coverage) there with the producer enabled. Run on a 1080p display or under Xvfb. Retain launch, impact and the first 42 visual updates. For just the initial transfer omit the `V` loop.

```bash
profile=runway pitch=-0.29 ticks=801 mode=--crossing
awk -v pitch="$pitch" -v ticks="$ticks" 'BEGIN {
  print "C1 step 0", pitch, "0 0.2"
  for(i=0;i<ticks;i++) print "H"
  for(i=0;i<84;i++) print "V"
}' | "$work/vk/stik_stream" "--$profile" "$mode" --incidents --replay-view >"$work/wire" 2>"$work/states"
awk 'NR==1 || /^STIK[DV]/' "$work/wire" >"$work/samples"
"$work/vk/render/device/vk/shadow_lab" native/assets/stik.asset flight-launch <"$work/samples" >"$work/draw"
"$work/vk/tests/shadows/shadow_flight_input" native/assets/stik.asset --measure <"$work/samples" >"$work/boxes"
python3 tools/godot/run_checked.py --timeout 90 --out-dir "$work/compare" -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/one-engine/stik/compare_impact.gd" -- "$work/states" "$work/wire" "$work/draw" "$work/boxes"
```

Repeat with `profile=soft pitch=-0.29 ticks=801` and `profile=final-east pitch=-0.8 ticks=281`. Use `mode=--breakup` for the detected control. With `--crossing`, verify both poses and the fraction against the stock snapshot within 10⁻¹⁰, then deflect the live propeller, elevator, steering and left wheel after preparation. Compare their prepared world orientations after any immediate reparenting. The pinned app advances only the release clock, including a one-second hold before frame three. It requires the same operation, class, crossing, surface, soft rule, coordinates within 10⁻¹⁰ m and [group masks at every sample](../../../native/README.md#classified-wreck-transfer). Compare the visible triangle count and tight bounds per owner within 2 µm. Translate both poses to the horizontal CG origin to retain local precision. This check complements the [isolated triangle comparison](../../../native/README.md#wreck-groups).

For the [launch control](../../../native/README.md#launch-state), the observer supplies the stock inventory, mass and CG and uses the default scatter fraction and seed. Require the same aircraft mass and compare normal energy within 10⁻⁹ J. Each `--measure` owner row starts with the group index, triangle count, low and high visible corners. It then reports mass, model-space centre of mass, world linear and angular velocity and the low and high model-space collision corners. The last field is the allocated share in joules. The core row adds one further field for the cumulative energy spent before rebound. Compare shares within 10⁻⁶ J and expenditure within 10⁻³ J to allow for binary32 velocities. Compare mass within 2 × 10⁻⁶ kg, centres and collision corners within 2 µm, and velocity vectors within 2 × 10⁻⁵ m/s or rad/s. Check all visible bodies after each release and hold.

For the moving comparison, reuse the same 43 impact samples. The following commands collect direct submission receipts and moving body measurements. Keep the separate checked image tests.

```bash
"$work/vk/render/device/vk/shadow_lab" native/assets/stik.asset flight --present <"$work/samples" >"$work/moving"
"$work/vk/tests/shadows/shadow_flight_input" native/assets/stik.asset --contacts <"$work/samples" >"$work/poses"
python3 tools/godot/run_checked.py --timeout 90 --out-dir "$work/motion" -- \
  "$(app/get-godot.sh)" --headless --fixed-fps 240 --path app --audio-driver Dummy \
  --script "$PWD/research/one-engine/stik/compare_impact.gd" -- "$work/states" "$work/wire" "$work/moving" "$work/poses" motion
```

After the energy share, `--probe` adds the model origin in the impact frame (x, y, z), orientation (w, x, y, z), two flags for any debris and ground contact so far. Core expenditure follows. Use `--contacts` for the moving comparison. It inserts two partner masks before any core expenditure, leaving `--probe` unchanged. Each mask covers one completed 240 Hz tick, oldest first. Bits 0–17 identify groups and bit 18 the plane. Count overlaps in any native solver pass or swept substep, including support at a visible offset. Overlap does not imply a nonzero impulse. Launch and newly released groups have two zero masks. A late sample reports only its last two ticks.

The observer starts at a physics boundary and reads Godot's reported contacts after each tick. Reserve four per possible partner plus one slot. Reject saturation, invalid partners, asymmetric native pairs or cumulative flags inconsistent with the tick history. Compare the initial poses and velocities, release masks, masses, centres, collision boxes and shares at the static tolerances. For a free first interval check core velocity within 2 × 10⁻⁵ m/s.

Each motion row reports both partner lists and differences in body origin, rotation and world linear and angular velocity. Count a mismatch once per active body per tick regardless of the number of differing partners. The two engines can report the same encounter on different ticks. `OBSERVED motion` confirms that the [comparison](../../../docs/plans/native-shadows/stik.md#motion-control-for-1a2) ran. It does not certify matching trajectories or displayed shadows.

All profiles use constant installation mass, a flat wreck receiver and the default Club surface rectangles. D6 retains the Club wheel microrelief for the gear limit. The observer recomputes wheel compression to 10⁻¹⁰ m. Terrain slopes, scenery arbitration and live fuel changes remain outside this diagnostic.

### Atomic runway records

Clocked runway records occupy at most 512 bytes including the newline. POSIX writes each atomically. The [Windows writer](live.hpp) completes any partial record before starting the next. STIKG1 and STIKS1 retain the seven leading fields. In `--live-view`, the next token starts with `@` and contains exactly 23 consecutive IEEE 754 binary64 words in the usual scalar order. Each word has 16 hexadecimal digits, most significant first. STIKS1 retains a separate decimal strike tick. With five 20-digit identifiers, `restore`, the packed token, a 20-digit strike tick and newline the row uses 511 bytes. The longer `initialize` action has fixed one-digit identifiers. For retained wrecks follow the redraw rules above. Use `--view` for the original decimal pose output.

The [reader test](../../../native/tests/shadows/runway_pipe.py) compares every packed word to the decimal reference, requires equal raster results for launch, step, reset and restore, and rejects malformed lengths, digits and nonfinite values before drawing. On 13 December 2026 a clocked soft approach on the M1 with a 512-byte atomic write limit reached tick 110, paused, redrew and reset with 18 ordered callbacks in a 2560×1600 window.

Run the [eleven independent comparisons](verify_runway.py) after the build above.

```sh
for route in glide east west hard dive soft-glide soft-east soft-west soft-hard soft-dive soft-flare; do
  python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
    --headless --path app --audio-driver Dummy --script "$PWD/$src/reference.gd" \
    -- "$work/$route.bin" "$route" || exit 1
done
python3 -B "$src/verify_runway.py" "$work/stream" "$work"
```

On 13 December 2026 the same Linux reference matched all 57 values at all 8,602 accepted steps. The glide rolled out on three wheels through tick 5,400. The hard landing exceeded nose gear travel at 2,417 and the dive hit the hull at 785. Both stopped before the next tick. All three passed with ASan and UBSan, including the independent compression check, phase comparison, reset and paused restore.

The reciprocal extension added 5,400 steps each east and west. At launch, unconditional quaternion normalization had shifted the four components by one binary64 step. [Preparation](prepare.gd) now follows the squared-norm tolerance in [Simulation.prepare_reset](../../../app/sim/simulation.gd). All 19,402 steps matched with GCC 13 in both regular and sanitizer builds. The roll command uses the attitude relative to the launch heading. The aircraft is free to drift. These are calm approaches over a flat plane, without a Club runway alignment or pilot qualification.

## Soft contact and propeller strikes

The clocked viewer reserves a second pending record for the blade replacement. Under backpressure this full pose goes out before the latest step or terminal hold in its branch. Reset and restore cancel an unsent replacement from the previous branch. This is a bounded ordering guarantee, with no journal or delivery acknowledgement. After generating the runway references, use the Linux [stalled reader](verify_live.py) to keep a 4096-byte pipe full through the strike at tick 2411 and the terminal hold at 2417.

```sh
python3 -B "$src/verify_live.py" "$work/stream" "$work/reference.bin" --soft-hard "$work/soft-hard.bin"
```

Select `--soft`, `--soft-east` or `--soft-west` before the mode flag. These profiles reuse the stock constant-mass hull preparation and [native contact loads](../../native-kernel/src/nk_hull.hpp). The [endpoint predicates](soft.hpp) implement the flat subset of [HullContact](../../../app/physics/hull_contact.gd). A point already sliding skips the new impact energy test. Depth above 80 mm still stops flight. Check hull, gear and then the turning disc, in that order. No water, terrain, changing mass, wreck simulation or persistent incident log is included.

A valid continuing request commits a pending strike before attempting integration. This stops the engine and advances the operation once at the same tick. Raw telemetry reports `strike` with the unchanged 57 values. RPM falls to zero on the next successful step. That step has the same input ID and its own operation. STIKS1 adds the original strike tick to STIKG1, with zero for intact. The `strike` publication preserves the current propeller and wheel phases. STIKH2 extends the terminal notice by the same field. The [viewer](../../../native/README.md#runway-view) can recover current ownership across a gap. A gap can still lose the individual event.

On 13 December 2026 the Linux reference above matched all 57 values over 24,802 soft steps and 19,402 legacy steps in both release and sanitizer runs. Three glides struck at 4,708. The hard landing struck at 2,411 before gear failure at 2,417. The dive hit hull point 23 at 785 using zero-based indexing. The flare used pitch +0.14 for input slots 4,580 through 4,819 and rolled out through 5,400 on three wheels with the engine running. In a disposable build, forcing integration failure immediately after the strike at 4,708 preserved it through save, reset, restore and another failure without a second strike.

For isolated contacts, [generate](contacts.gd) states and compare the point index, disc predicate, RPM boundary and all six hull loads. The 360 cases include 280 with loads, 108 terminal and 156 disc penetrations. They passed the regular and sanitizer builds.

```sh
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy --script "$PWD/$src/contacts.gd" -- "$work/contacts.bin"
g++ -std=c++20 -O2 -ffp-contract=off -fno-fast-math -pthread -Wall -Wextra \
  -Iresearch/native-kernel/src "$src/verify_soft.cpp" -o "$work/verify_soft"
"$work/verify_soft" "$work/contacts.bin"
```

## Calm Club launch

`--club` starts the stock Ugly Stik at the solved runway threshold with the engine idling, zero wind and three loaded wheels. [Preparation](prepare_ground.gd) uses the installed surfaces, Home trim and ground equilibrium. The shared C++ owner computes travel before the first publication. Reset returns to that same endpoint. The [viewer](../../../native/README.md#club-from-the-ground) uses flat turf. The solver retains the field contact tables.

Use the same checked route as [the baseline](#build-and-compare) with the native kernel installed. Keep the files outside the checkout. The script accepts `departure` for a short check with `verify_club.py --departure` or `circuit` for the full comparison.

```sh
for task in prepare_ground reference_club; do
  set -- "$work/ground.inc"
  if [ "$task" = reference_club ]; then set -- "$work/club.bin" circuit; fi
  python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
    --headless --path app --audio-driver Dummy --script "$PWD/$src/$task.gd" -- "$@" || exit 1
done
cmp "$work/ground.inc" "$src/ground.inc" || exit 1
python3 -B "$src/verify_club.py" "$work/stream" "$work/club.bin" --frames "$work/club.frames"
```

[The reference](reference_club.gd) runs an unpaced full-rate pilot using the GOD TEST guidance. It extends downwind before joining final and reduces descent power to fit the rollout. Each supported endpoint checks the three gear positions against the runway rectangle. The pilot's separate touchdown observation runs every four ticks.

[Verification](verify_club.py) feeds only the four commands to the standalone owner. Require all 57 accepted values, wheel travel and presentation phases, then restore tick 1920 and repeat the remaining steps exactly. For a different architecture use `--compare-motion` to require identical contact transitions, CG error below 1 mm, quaternion chord below 0.0001 and travel error below 0.1 mm. Local restore still requires exact values. Generate the frames on each host.

`STIKL1` carries the soft layout with calm Club coordinates. `STIKL2` restores articulation. The launch fixes the receiver through the shared soft incident formats, including `STIKDB` and `STIKVB`. Mixing launch profiles is invalid. The [crosswind finals](#club-crosswind-finals) retain their own weather and time bounds.

On Linux a [clocked](live.hpp) Club view holds the latest motion sample while the dedicated pose pipe still has unread bytes. A pause promotes the pending sample before the next redraw. Initial states, strikes, impact, explicit redraws, resets, restores and partial writes bypass this extra check. History remains complete even when the viewer skips motion. Other platforms and failed occupancy queries retain the existing nonblocking path. The guard cannot measure time in the viewer or display queue.

## Club crosswind finals

Select `--final-east` or `--final-west` before the mode flag. These soft-contact profiles use the [traveling band](../../../app/data/scenarios/traveling_crosswind_final_v1.json) and the [Club approach](../../../app/scenarios/runway_approach.gd) at 12 m/s airspeed and 6 m above the datum. The [authoring step](prepare_final.gd) takes both air-relative starts from the installed runway, adds reset wind once and settles the initial wake. It preserves the [validated weather snapshot](../../../app/sim/native/weather_adapter.gd), including the zero-amplitude modes and the two ground tables for tires and airframe. The executable uses the prepared [installation](final.inc) and the native pre-step and spatial RK stages. The pilot tape contains commands only.

From the [same build](#build-and-compare), run the following checks on Linux. Supply a fresh scratch directory for generated files. The optional viewer uses the validation environment and display described in the [lab instructions](../../../native/README.md).

```sh
for task in prepare_final final-east final-west; do
  case "$task" in
    prepare_final) script=prepare_final; set -- "$work/final.inc" ;;
    *) script=reference; set -- "$work/$task.bin" "$task" ;;
  esac
  python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
    --headless --path app --audio-driver Dummy --script "$PWD/$src/$script.gd" -- "$@" || exit 1
done
g++ -std=c++20 -O2 -ffp-contract=off -fno-fast-math -pthread -Wall -Wextra \
  -Iresearch/native-kernel/src -Inative/presentation/include "$src/verify_weather.cpp" -o "$work/verify_weather"
"$work/verify_weather"
python3 -B "$src/verify_final.py" "$work/stream" "$work"
python3 -B "$src/verify_final.py" "$work/stream" "$work" --viewer "$work/vk/render/device/vk/shadow_lab"
```

The [weather check](verify_weather.cpp) subtracts the matched background at five moving sites at 0 and 10 s, distinguishes a stationary site, refuses an invalid depth and checks the last valid tick against the packet limit. The [flight comparison](verify_final.py) feeds the commands from a separate [native session](reference.gd) to the candidate. Compare all 57 values per tick, then the transmitted position, attitude, actuator angles, throttle, steering, datum, blade and wheel phases and spring displacements. Save at tick 1920, cross the band, reset, restore, refuse a paused step, then repeat the remaining commands. A trial omitting the Club tables first diverged on both headings at tick 1055 as ground effect began. Using the field microrelief in the kernel restored exact agreement.

On 13 December 2026, Linux x86-64 GCC 13 release and ASan/UBSan matched 6,600 steps and 2,760 restored steps. First positive travel by left, right and nose wheel was 2160, 2163, 2209 east and 2166, 2163, 2211 west. The [joint-stage oracle](../../native-kernel/weather_stage_oracle.gd) also matched 1,999 comparisons against the reference with 128 states, 64 ticks and spatial scenarios enabled. The independent [contact refinement](../../../app/tests/test_traveling_band_flight.gd) passed with `--backend=native --contact-refinement` at 240, 480 and 960 Hz. Each direction passed 13 checked 5° views on software Vulkan at 1080p and Metal M1 at 1080p and 2560×1600. M1 used `--commands-only` with the Linux command tape. This verifies wheel order and rendering there. Exact state comparison remains specific to Linux.

The producer sends [local samples](../../../native/README.md#club-weather-receipts) only in the view modes. The fixed site comes from the Club windsock cue at N = −6 m, E = −12 m and nominal pole height 3.6 m. Preserve the actual render-coordinate rounding at the pole head. The independent script obtains the position through the installed [windsock](../../../app/render/windsock.gd) and [field sampling path](../../../app/render/field.gd), then samples both sites in GDScript at each accepted time. Regenerate both reference binaries when changing the observation layout.

The diagnostic receiver is still planar. These samples cannot qualify visible wheel clearance over the rendered Club mesh. The field tables cover contact and ground effect only. Scenery collisions, weather-driven visuals, radio control and pilot acceptance remain open.
