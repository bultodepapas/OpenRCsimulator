# MP-PUB-00–02c · Club flight and transport trials

**27 December 2026.** [Up to four invited pilots](#four-pilot-rehearsal) can fly Ugly Stiks on Club field through a QUIC relay. The [standalone preview](#standalone-preview-and-release-review) opens directly in the lobby. The next [desktop packages](#windows-and-apple-silicon-release-integration) offer **Multiplayer (Experimental)** on Home. Ordinary startup stays offline for multiplayer. No public service was provisioned.

## Implementation status

**Keep M2 open.** The [two-pilot trial](../../services/multiplayer/README.md#fly-two-local-processes) supports joining, flying, pausing, restarting and leaving independently. A disconnect holds the local airplane. The pilot can explicitly continue offline or end the flight and join again with a fresh identity. There is no automatic session restoration.

| Plan step | Evidence | What remains |
| --- | --- | --- |
| 00 · Feasibility | [Accepted flight tape](#flight-receipt), [standalone transport and trust](#private-trust-and-release-template) and [Linux teardown](#linux-adapter-and-worker-teardown) | Verify intended release targets and select an approved external test route under 00c. |
| 01 · Offline replay | [Local control comparisons](#independent-offline-controls), [compact codec](#wire-receipt) and [rendered formations](#rendered-club-checks) | Repeat on target hardware. A picture of 31 replicas establishes neither frame time nor network capacity. |
| 02a/b · Two live pilots | [Linux–Mac exported flights over a private VPN](#exported-flights-on-two-machines), [50 source returns to Home](#online-from-home), [recovery](#cancelling-admission-and-recovering-a-recording) and [Linux–Mac source flight through a tunnel](#two-machine-runway-flight) | Run sustained direct LAN and approved outside-network trials. Check physical controllers, focus and recovery on the target builds. |
| 02c · Impaired flight | [Repeated flights](#repeated-flights-in-one-room) exposed a late start in a dive. [Admission probes](#admission-receipt-loss) reduced the delay in an isolated loss test. Three further dives passed. | The earlier motion misses keep Q5 open. Repeat over sustained impairment and independent routes for the [motion gates](#remaining-gates). |

The [delivery order](../plans/multiplayer/README.md#delivery-order) puts Quick Fly, additional live aircraft choices and larger rooms after M2. The results below cover successive builds. See the [latest loss and clock checks](#recovering-a-resume-request) before interpreting earlier results.

## Fly the pass

From an imported source checkout on an [available display host](../tools/test-hosts.md), run

```sh
"$(app/get-godot.sh)" --path app --resolution 1920x1080 \
  --script "$PWD/research/multiplayer-public-beta/club_pass.gd"
```

The [demo](../../research/multiplayer-public-beta/club_pass.gd) uses a calm airborne Club start with the RC circuit off. Leave `OPENRC_RC_TRACK` unset. Watch the second airplane roll, reverse and fly east for four seconds. Its last pose goes stale and vanishes. Restart the flight to repeat. The visual is offset for separation. It has no solver, audio, collision, damage or camera.

Use `-- --check` for automatic exit. On a display host, `-- --capture --copies=7` saves a frame under `tmp/` and exits. On an exclusive benchmark host use `-- --frames --copies=0`, then 1, 7, 15 and 31 with the same display, viewport and settings. These runs disable local input, use the existing Main frame recorder with a one-second warm-up and a three-second sample, and write separate `tmp/mp-pass-*.json` reports. Check the renderer, actual pixels, backend, draw progression and tick progression. The peak frustum count only tests model origins. It cannot prove visibility or qualify [Q7](../plans/multiplayer/qualification.md#qualification-cards).

## Reproduce the checks

Run focused scripts separately with the [checked runner](../tools/shared.md#one-godot-script). For example, from the repository root in Bash

```sh
check_club_flight() {
  python3 tools/godot/run_checked.py --timeout 120 -- "$(app/get-godot.sh)" \
    --headless --path app --audio-driver Dummy --script "$@"
}
check_club_flight res://tests/test_mp_readiness.gd
check_club_flight res://tests/test_mp_observer.gd
check_club_flight res://tests/test_mp_replica.gd
check_club_flight res://tests/test_mp_flight_independence.gd
check_club_flight res://tests/test_mp_flight_independence.gd -- --crowd
check_club_flight res://tests/test_mp_flight_independence.gd -- --club-pass
check_club_flight "$PWD/research/multiplayer-public-beta/club_pass.gd" -- --check
```

The flight test prints a unique directory under `tmp/`. Compare the long run's `*-replica.txt` with [club-pass.txt](../../research/multiplayer-public-beta/club-pass.txt) using `cmp`. The fixture is generated from the reference solver with scripted inputs. Each line holds the tick, three NED metres, four body-to-NED quaternion components in wxyz order, propeller RPM and four accepted angles in degrees (right aileron, left aileron, elevator, rudder). It carries no player data, paths or session identifiers. Use the source test to regenerate it after an intentional change.

```sh
mkdir -p tmp
g++ -std=c++17 -O2 -DNDEBUG -Wall -Wextra -Wpedantic -Wconversion -Wsign-conversion -Werror \
  shared/multiplayer/{pose,test_pose}.cpp -o tmp/test-mp-pose
tmp/test-mp-pose research/multiplayer-public-beta/club-pass.txt
g++ -std=c++17 -O2 -DNDEBUG -Wall -Wextra -Wpedantic -Wconversion -Wsign-conversion -Werror \
  shared/multiplayer/{pose,lifecycle,test_lifecycle}.cpp -o tmp/test-mp-lifecycle
tmp/test-mp-lifecycle
python3 -B research/multiplayer-public-beta/check_lifecycle.py tmp/test-mp-lifecycle
```

Follow the [QUIC runner instructions](../../services/multiplayer/README.md) for the isolated echo and optional Godot extension. The extension uses the exact downstream bytes recovered by the viewer after the external loopback process finishes.

## Flight receipt

Linux x86-64, headless Godot `4.8.beta2.official.cafc17a19`, working tree based on `84a345127da0b51dd72293d4cf6227318a7c586b` with concurrent changes. This is a source check. The [staged Main test](../../app/tests/test_mp_observer.gd) observed the following installed identities on the stock Stik with calm weather, stock paint, no companions and no RC circuit.

| Input | SHA-256 or installed identity |
| --- | --- |
| Club field file, landscape `club_field`, runway `default` | `de142b1a71e0ad3f7cae79f25521fa392cfcf9eea5720126468e7692571cf47d` |
| Normalized lake | `bcc3774dc2ef339bac49aaec42b6a47b6b6d1104470d9fff35db242f6ab61efa` |
| Collision world | `f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664` |
| Stik input | `6fe43754d02732cba69e1de33cd013ec36e36ba2a86818d2a429c97244fc62f5` |
| Stik visual manifest | `7c43527a3e8b763723b2cce6c307a60c25f09d0867218b4cef5516fec31b8420` |
| Native binary, openrc-native-kernel-stage-v2, ABI 2 | `d0c8af8b533770d397b2cc0890db68ab6e2210f56cb942b710c24e1bef7ff2a1` |
| Four-second scalar fixture | `b0e4a9fc53e77837c2545c59cd6558234b9cdc09292f563ff62bcc9ad192ef91` |

The [observer](../../app/networking/flight_observer.gd) bound after the session's own accepted-step handler. The 80 checks covered held tick zero, release without resume, explicit resume, coalescing delayed ticks, a menu hold, refused runway start and committed reset. A pause and resume between two reads retained both observations. Exceeding 16 pending transitions required readmission. In two prescribed hull strikes, the normal guard paused after the step and strict hull handling paused inside it. Reading after dispatch gave one crashed observation in both cases. Restore, changed weather, publication fault and removal of the collision world stopped publication. Fifty detach/attach cycles preserved listener counts. Local epochs only identify replay segments.

The [AFC loader](../../app/ai/companions/profile_loader.gd) pins 16 files including all of Main and AppRoot. The original observer trial made no changes to those files or the solver fingerprint inputs. The behavior manifest file SHA-256 was `c40557891ae536a690b3e101e14937b2314b61b546493622244fce0e7c62798f`.

**Existing admission failure.** The behavior manifest and companion profile checks failed in the working tree and again on the starting revision's isolated scripts and data, with shared imported assets. The behavior hashes for Main and AppRoot differed, and the solver pin began with `449c7cce` while current source began with `5322521a`. The [Home check](#online-from-home) below covers the subsequent qualification work.

## Motion

The [independence check](../../app/tests/test_mp_flight_independence.gd) ran both aircraft on the reference and native backends. It verified native stage calls and context use on every native tick. For each pair it recorded 241 physical rows with capture off, sampling only and replica playback with drops. Every file passed exact replay and its accepted rows hashed identically across all three modes. There were 224 checks and zero failures. The [replica test](../../app/tests/test_mp_replica.gd) passed 74 checks covering model placement, stock appearance, signed controls, propeller rotation, discontinuities and stale handling.

The headless `--crowd` variant passed 1,064 checks with seven replicas. Six views each left and rejoined once during the same flight. A fresh view rejected movement before its baseline and ignored the previous epoch after it. Physical row digests again matched solo on both aircraft and both backends. This covers visual churn only. It does not test live seat or connection recovery.

An independent M1 source installation passed the 112 reference-backend checks on both aircraft. Local physical rows matched across the three modes on each host. The Linux and Mac full-precision digests differed. For the 21 samples per airplane written by each reference run, the largest position differences were 3.6 × 10⁻¹⁵ m on the Stik and 2.3 × 10⁻¹¹ m on the Extra. Feeding both hosts’ tapes through the Linux encoder produced identical bytes per aircraft. This used upstream packets with room, subject and epoch 1, group and sequence starting at 1, and timestamps starting at 0 in 50 ms increments. The 1,344-byte streams hashed to `4dbf3f0af8ce50a7962bd911dd40b104a445289b265e24edf9987b676b3d1ac0` (Stik) and `911c11148c61ae1e8888d1a713efad3a248377688d83c7d48e1dc18b7b481f98` (Extra). This comparison covers the network representation only.

At 20 Hz the fixture skipped the sample at tick 60 and every 120 ticks thereafter. The test compared the displayed datum and rotation at 60 Hz against the accepted state 250 ms earlier. Times were scripted. Both backends gave the same results on this host.

| Aircraft | Position p95 | Shortest arc alone p95 | [Bounded correction](../decisions/presentation.md#replay-fixed-wing-traffic-offline) p95 | Physical row SHA-256 |
| --- | ---: | ---: | ---: | --- |
| Ugly Stik | 0.00118 m | 0.66° | 0.15° | `4a5d9ba2fd18b63cf0a7e30afa4458868b6dde680e9221a131a73022e3c02f5c` |
| Extra 300 electric | 0.00453 m | 2.66° | 0.59° | `c79c1158ada8f453333e3c2f2cb9d9f96ae811767afcfdd05d75191609f53b8e` |

The longer reference Stik run passed 110 checks. Each of the three 961-row recordings replayed exactly with row digest `40546a07979b5a11ab486ec5b37829dcfe5bab0aec4c5dc39eafc327da92a6fd`. Its 81 exported samples matched the fixture byte for byte.

## Rendered Club checks

On Ángela (M1 MacBook Air) Godot 4.8 beta 2 reported Metal 4.0, Forward Mobile, Apple M1 (Apple7). The requested 2560×1600 window produced 2560×1600 PNGs. This isolated source installation ran the GDScript reference backend. The field shader warned that transmittance requires Forward+. The first cold run consumed the tape during startup and captured a blank frame. The demo now waits for three actual draws before starting the pass.

The repeat captured one distinct remote Stik, then formations of 7, 15 and 31 in the Club sky. At each size all 81 samples played, the peak frustum count matched the requested number and all replicas expired. The windows were offscreen. Focus loss paused the first three local flights at tick 11. The 31-copy flight reached tick 1,088. These pictures check appearance and spacing. They cannot compare frame times. Concurrent work on the host precluded an exclusive performance run. The frame-test mode now refuses a paused or unfocused local flight.

## Wire receipt

The [shared C++ codec](../../shared/multiplayer/pose.hpp) passed 1,649 checks with the four-second tape in both optimized and AddressSanitizer/UndefinedBehaviorSanitizer builds. Maximum errors were 0.000782 m, 0.00282°, 0.120 RPM and 0.239° of surface deflection, rounded up. The 20 km per-axis bound, 100 ms future and 1 s past live timestamp limits, 250 ms catch-up allowance and fixture motion limits are trial guards. They still need aircraft and network qualification.

The same optimized tests also passed on native Apple Silicon with Apple Clang 21.0.0 and the macOS 27.0 SDK. The source and fixture hashes matched the Linux inputs. The 1,649 checks reported the same maximum errors at the printed precision.

The [standalone test](../../services/multiplayer/echo.cpp) negotiated 1,160 writable DATAGRAM bytes on both ends on Linux x86-64 and macOS arm64. Losing encrypted output recovered the eight stream bytes and skipped the missing pose. The next 64-byte pose and a 976-byte batch arrived. Blocked traffic, invalid certificate cases, missing DATAGRAM support and clean close passed. Each host ran its own loopback pair. The [Mac room transport](../../services/multiplayer/README.md#what-a-pass-means) has a separate pacing rule.

Both platforms also tested a change of root and server key for the same name. With a fresh TLS configuration per connection, the replacement failed before the update. Both servers succeeded during overlap. Removing the former root rejected the original chain. The replacement then passed the stream, loss and batch exchange. This uses local files. Shipping a trust update, rotating live invitations and checking the exported package remain separate work.

The [lifecycle trial](../plans/multiplayer/protocol.md#fixed-wing-lifecycle-trial) passed 467 checks in both Linux builds and on Apple Silicon. It exercises partial frames and timeouts, duplicate and conflicting requests, unknown seats, reliable transitions, stale callbacks, removal and rollover. The pilot mailbox holds one latest movement and suppresses motion while a transition is outstanding. A crash during a pending resume replaces an unsent hold and uses the newly assigned epoch. The relay limits cumulative catch-up within each epoch to avoid stranding a viewer after a missed packet.

On Linux the QUIC viewer received a held pose, a resume, 80 two-hop movements, a hold, another resume, a synthetic crash, reset and removal. The test verified retransmission of the dropped hold acknowledgment. A third connection recovered the same held pose with its original time. The headless Godot trial decoded the saved control and motion frames. The active segment drove one replica alongside 1,212 accepted native ticks. The isolated extension was 797,736 bytes plus 119,918,216 bytes of unstripped quiche. One diagnostic load and instantiation took 1,943 µs. These sizes and a single observation do not establish release cost.

On Apple Silicon the [standalone bindings build](../../services/multiplayer/build_bindings.py) produced the pinned template-release archive without installing a physics kernel. The signed temporary arm64 extension was 564,880 bytes plus 3,729,904 bytes of quiche. One diagnostic load and instantiation took 117,075 µs. The extension decoded the 81 samples and lifecycle sequence offline. The local airplane advanced 1,215 ticks on the GDScript reference backend. The checked import needed a longer timeout, and the first isolated launch refused a missing aircraft binding file. Restoring the original authoring inputs produced a clean check. That test was offline. The [later live trial](#two-machine-runway-flight) used the Linux relay.

The [Python wire check](../../research/multiplayer-public-beta/check_wire.py) uses the sizing model’s struct definitions and independently checks the native decoder’s output numbers and decisions. GCC on Linux x86-64 and Apple Clang 21 on arm64 each agreed on 694 datagrams, including 172 rejections. Both passed the 80 received motions and seven control messages against the uncompressed Club tape. The corpus includes every one-bit change to the golden datagram, every truncation, all 32 animation masks and a 20-record group. This checks v1 syntax and the recorded control sequence. The Python reader does not implement live admission or a second state machine.

The expanded check uses the [earlier LAN vectors](../../research/multiplayer/packet-vectors.json). Both decoders rejected all 26 incompatible packets, including the three valid under the earlier contract. For those three the test separately submits the scalar inputs to the native encoder and compares all bytes with independent Python packing. It shifts the origin to the oldest capture, replaces the reserved zero sequence with one, combines the two room words and converts surface centidegrees to signed half-degrees. This covers identity, a 90° yaw and an old held pose. Both platforms agreed on all 723 datagrams, including 198 rejections. No legacy reader is installed in the client.

## Two live flights on Linux

Run the [two-process check](../../services/multiplayer/README.md#fly-two-local-processes) with `--room`. This opt-in build creates a single Linux [room](../../services/multiplayer/room.hpp) on a random loopback port. Each checked Godot process owns an independent staged Club flight and a [native worker](../../app/networking/native/club_client.hpp). The original airborne-only compatibility digest was `14aa4e426c706e36f46d6ddc48ef6382112ffcb663d275aaa245a546ae2235dc`. A mismatched installation fails before the local held pose can be proposed. The scene refuses the wrong track, weather, livery, aircraft or start. The temporary credentials are specific to the trial.

The first attempt correctly joined both clients but produced zero motion. Staged Main disables scene processing until the owner activates it. The [trial launch](../../app/networking/club_flight.gd) now restores processing under the loading hold before joining. The test requires actual motion, opposite aileron directions, and a matching relay confirmation for each final hold.

One Linux x86-64 run with the native backend on both sides produced these receipts. The second pilot saw a held start 20.33 seconds old. Each local log was closed before the deliberate reset test, then replayed offline on the same backend after worker shutdown. Tick counts vary with the wall-clock run. These headless checks do not establish a frame or simulation throughput guarantee.

| Pilot | Recorded ticks | Peer movement updates including resume | Accepted physical row SHA-256 |
| --- | ---: | ---: | --- |
| 1 | 705 | 52 | `f861c05a0baf807c32cb8a6f35aac77b3fe5c6cf7b6dbe2d4b169c9155baef00` |
| 2 | 701 | 56 | `c61f1413a26bfa0ebddd6cb2c582e3b4861607a32539cb0d5c53828e92e9a88f` |

Pilot 1 resumed and restarted during flight. Pilot 2 observed the new held epoch at tick zero while its own Stik stayed held at tick 701. Pilot 2 left. Pilot 1 received removal, closed the client, stayed paused, then advanced 25 ticks offline after an explicit local resume in the harness. No remote packet commands a reset or resume.

The [frame and clock checks](../../shared/multiplayer/test_club.cpp) passed 574 assertions. The [transport check](../../services/multiplayer/test_loopback.cpp) covered 64 KiB stream backpressure, independent clients, blocked handshakes, invalid trust and removal. The [worker lifecycle check](../../services/multiplayer/test_workers.cpp) first verified that an incomplete Stik baseline retired only the offending connection. It then passed 50 fresh two-seat rooms with 100 client workers. Each room admitted both held aircraft, removed the departing peer and closed both slots. The process returned to its original descriptor count after each cycle and one thread at the end. This checks native teardown separately from the observer's 50 attachment cycles. It does not exercise 50 shell launches. The two-window keyboard mode still needs a visible test.

## Private subnet and recovery trials

The Linux [host and invitation launcher](../../services/multiplayer/README.md#invite-up-to-four-pilots-on-one-lan) supports a dedicated private IPv4 relay with two separately pinned pilot certificates. The operator path started on the second loopback address, produced distinct invitations containing only the intended files and cleaned up on Ctrl+C. Synthetic subnet checks and actual loopback handshakes covered missing or unauthorized certificates, duplicate invitations, stale packets and slot reuse. A loading cancellation and successive held, active and crashed snapshots used fresh subject numbers while the first pilot stayed connected. Saturating one viewer’s receipt queue during the other pilot’s pause left the pause confirmation ahead of the removal. The worker check again released 100 workers in 50 rooms.

The [staged launch](../../app/networking/club_flight.gd) reserves before loading. Only later checkpoints can extend its lease. The worker and observer share one monotonic clock. The [pilot gate](../../app/networking/pilot_readiness.gd) passed 63 checks with synthetic devices and focus events. The [recovery run](../../research/multiplayer-public-beta/recovery_trial.gd) cancelled from the real loading screen, left an admitted flight at tick 25 and reached tick 49 offline. A separate run killed the relay during live flight. The client paused at tick 38 and resumed locally to tick 62. A silent UDP socket received the QUIC Initial. The blocked client remained held at tick zero and advanced to 25 after explicit local resume. All three paths rejected an unfocused resume. An injected recording failure exercised Stay, a failed retry, a successful retry and explicit discard before restart. This tests decision handling without filling a disk.

With the original air start and mutual TLS, two checked native processes replayed 706 and 702 ticks exactly. The second received a held pose 21.16 seconds old. The revised compatibility digest `f688082cf449e93afa9273342cd3274978baa16c0d70b4d6ff4e18824a537050` allows either stock start. After the timing changes below, the regular airborne pair replayed 721 and 720 ticks exactly. An initial runway run advanced both Stiks for 1,321 ticks with independent roll commands. Both viewers received a departure. Height gain at hold was 11.85 and 11.71 m. Local playback matched every physical row. Pilot 2 remained held during pilot 1’s reset.

| Runway pilot | Peer motion updates | Accepted physical row SHA-256 |
| --- | ---: | --- |
| 1 | 109 | `6942d68b921da4859daf61002f5a3c1f54ccb5dbe751bc3ff65e4acfe6dd1094` |
| 2 | 112 | `2e0457c207118cccbcc37ca6dc3271b8b19c9499673bd0fc72818d52852a19b0` |

## Club lobby and return

The [opt-in launcher](../../app/networking/club_launcher.gd) and the [scripted pilots](../../research/multiplayer-public-beta/room_trial.gd) share one [flight owner](../../app/networking/club_flight.gd). Test input and replay checks stay in the research scripts. After this split, the two native runway flights replayed 1,321 and 1,322 ticks exactly. Each client received the other pilot’s takeoff. Both gained over 11 m in height. The separate recovery run again passed cancellation, voluntary leave, relay loss, blocked UDP and recording recovery.

On Linux x86_64 the [invitation checks](../../shared/multiplayer/test_invitation.cpp) passed 197 assertions, including malformed addresses, symlinks, pipes, oversized inputs, replacement isolation and cleanup. The [launcher check](../../research/multiplayer-public-beta/lobby_check.gd) rejected a missing invitation and cancelled loading before two successful admissions on 127.0.0.2. It exercised air and runway starts, pause, restart, explicit resume, offline continuation and End flight. Simulated window focus loss and return left the airplane held until a new P keypress. Both returns to the same lobby had 77 scene nodes, zero orphan nodes and one device-change subscription. The previous worker wrapper, observer, replica, Main and input owner were released. The local track preference was restored and no credential snapshot remained.

The headless form measured 1,000×760 at 1920×1080 and 1,000×680 at 1280×720. The panel and Join button stayed inside both viewports with the error message present. This check supplies window focus, dispatches keys and activates buttons directly. It does not evaluate rendered appearance, the native directory picker, real radio input or the 50-launch path.

Separate offscreen lobby captures on Apple M1 with Metal 4.0, Forward Mobile, matched both panel sizes at the requested pixel resolutions. At 1080p the prefilled invitation enabled Join. At 720p the empty path, error message, disclosure and disabled Join were all visible. The form height was 422 pixels in the 438-pixel scroll area at 720p. These captures exercised the lobby alone.

## Impaired flight

The [two-hop fixture](../../services/multiplayer/impairment.py) runs entirely on loopback. It forwards encrypted QUIC packets, including admission and control traffic, between two Godot processes and the dedicated relay. Independent directional streams use seeds 20261227–20261230 for pilot 1 up/down then pilot 2 up/down. Each draws 2% loss and uniform 30–70 ms delay for delivered packets. The seed fixes draws per packet ordinal. Real arrival timing, retransmissions and the number of packets vary between runs.

[Truth capture](../../research/multiplayer-public-beta/impaired_trial.gd) uses the shared host’s monotonic clock at each accepted step and each remote presentation. It compares the displayed model datum and orientation to the last accepted tick at presentation time minus the configured delay. Only the first active segment with a matching truth timestamp is scored. Pauses and reset epochs are separate. Latest age refers to the newest capture received. Display age uses the interpolation target or the actual held sample time. A missed right bracket means the newest capture still predates the target. The renderer can also hold if a later sample is present but the gap is unsafe. These are headless transform checks. They do not measure display scanout.

The first complete three-second pass replayed 707 and 703 ticks exactly but missed motion thresholds. Viewer 1 and viewer 2 respectively saw 1.44 and 2.06 m p95 position error. The 100 ms gap cutoff held through ordinary jitter after a dropped sample. Opening the recorder after resume also delayed the first active tick. The runner now opens the log under the admission hold. The observer keeps its sampling phase across small polling delays and coalesces longer stalls. The [interpolation guard](../decisions/presentation.md#replay-fixed-wing-traffic-offline) now checks both capture and tick gaps.

The updated frame and clock checks passed 630 assertions, including the loading lease and 160 ms probe boundary. The observer and replica passed 84 and 86 checks respectively. Repeating the 224 local independence checks still gave exact replay on the Stik and Extra. With a 250 ms buffer, position errors improved to 0.094 and 0.190 m p95. Missing right brackets still exceeded 1% for both viewers (2.43% and 1.92%). The measured loss and jitter run below uses 280 ms for the impaired replica. The regular trial and recorded pass retain 250 ms. Neither setting changes the player’s aircraft or camera.

The second test pilot now waits 1.1 seconds after receiving the first pilot’s baseline before applying local input. A shorter stagger sometimes aligned the first pilot’s delayed path with the second pilot’s local path, triggering overlap suppression. The test still requires more than one metre of visible movement and correct opposite aileron signs.

| Viewer | Scored frames | Position p95 | Attitude p95 | Display / newest age p95 | Max observed clock error | Missing right / held | Stale time | Max unwrapped roll error |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 407 | 0.115 m | 0.165° | 280 / 209.3 ms | 1.8 ms | 0.25% | 0% | 0.27° |
| 2 | 406 | 0.145 m | 0.264° | 280 / 198.6 ms | 0.5 ms | 0.99% | 0% | 0.53° |

The four links forwarded 240, 248, 201 and 194 UDP packets and dropped 2, 5, 9 and 4. Observed per-link p95 delay ranged from 67.28 to 68.77 ms. The two native flights replayed 720 and 721 ticks exactly. The viewer thresholds held in this three-second sample, narrowly for the second viewer. This is a diagnostic, with different live packet timing and start separation between runs. It cannot isolate the effect of delay alone or qualify Q5. Unwrapped roll is appropriate for this shallow maneuver. It needs separate handling near vertical pitch.

A further three-second run through the shared flight owner replayed 720 ticks exactly on each pilot. Position error p95 was 0.057 and 0.141 m. Attitude error p95 was 0.088° and 0.210°. The 410 and 405 scored frames had no missing right brackets. The previous run still illustrates the variation at the same settings.

One more repeat exposed a problem with the fixed relay timer. Both local logs still replayed exactly. The two viewers saw only 36 and 44 motion updates. Position error p95 rose to 1.875 and 0.813 m, display age to 409.7 and 336.7 ms and missed brackets to 1.22% and 1.72%. The renderer held on 14.18% and 7.11% of frames. Most holds had a later capture available. The old relay consumed a send slot even with no new sample. With jitter, two arrivals could then fall in the next slot and only one survived.

The [relay](../../services/multiplayer/room.hpp) now spaces batches per recipient from the last send attempt. At this stage any outstanding lifecycle receipt left the slot available. The [simultaneous resume check](#simultaneous-resume) narrowed that rule. It still sends at most one batch every 50 ms, with no backlog. The [worker test](../../services/multiplayer/test_workers.cpp) checks delayed arrivals, independent rates, pending acknowledgments, long stalls and seat removal. The next short run replayed 720 ticks per pilot. Viewers saw 50 and 57 updates, with maximum gaps of 151 and 103 ms between distinct newest captures in scored frames. Position error p95 was 0.130 and 0.101 m. Neither viewer held or missed a bracket. Packet timing changes between runs, so this comparison cannot attribute all the variation to the timer.

## Two complete circuits

The [circuit check](../../research/multiplayer-public-beta/circuit_trial.gd) uses the impaired links and two 28-second stock runway flights. The test pilots ramp into different left banks and climb toward 30 and 40 m using the normal stick reader. The [path check](../../services/multiplayer/impairment.py) skips the first seven seconds of the climb for counting turns. It measures angular travel about the center of the sending airplane’s track, first for accepted positions and then for visible, fresh remote model positions. It requires a turn of at least 360° in each, with bounded radius, clearance above launch height and no gap over half a second. Six [focused cases](../../services/multiplayer/test_impairment.py) include missing, reversed, displaced and hidden motion. Motion errors still include takeoff.

On Linux x86-64 both native flights replayed exactly. The second pilot waited for the first to restart and move again before resuming and resetting. The first received that reset, continued through the other pilot’s departure at tick 242, reached 303 online, left the room and explicitly resumed to 328 offline. The four paths forwarded 1,232, 1,228, 1,219 and 1,250 encrypted packets and dropped 24, 23, 38 and 32 respectively.

| Viewer | Peer turns accepted / displayed | Scored frames | Position / attitude p95 | Display / newest age p95 | Max clock error | Right bracket missing / held / stale |
| --- | --- | ---: | --- | --- | --- | --- |
| 1 | 1.087 / 1.078 | 4,033 | 0.177 m / 0.185° | 280 / 209.3 ms | 3.3 ms | 0.20% / 0.92% / 0.15% |
| 2 | 1.360 / 1.348 | 4,031 | 0.247 m / 0.243° | 280 / 199.3 ms | 6.2 ms | 0.15% / 0.15% / 0.00% |

Pilot 1 replayed 6,719 ticks with physical row digest `399437ebe38f4e5f838c322ddaae8411de66151dfcb8242bbc33ecfd4e69aabe`. Pilot 2 replayed 6,718 with `24be5095170004a2fa6b9bab43e4afbe37b618bcaaa4a34d3fb9eeb00c41fbec`. Both runs used the same machine. Visibility here means a scene node marked visible, with no stale flag. Human sight lines and GPU performance remain unknown.

After the relay timing change both local logs replayed exactly again (6,720 and 6,719 ticks). The viewers received 526 and 537 motion updates, compared with 441 and 500 in the table’s run. They displayed 1.079 and 1.347 turns. Position error p95 was 0.161 and 0.170 m, attitude error p95 was 0.149° and 0.218°, and newest age p95 was 186.0 and 190.4 ms. Maximum clock errors were 4.4 and 6.4 ms. Neither viewer missed a bracket, held or went stale during scoring. The first pilot continued 60 ticks after seeing the second depart and a further 25 ticks after explicit offline resume.

After the [resume and interpolation changes](#simultaneous-resume), both Linux native flights completed 6,720 ticks. The viewers showed 1.088 and 1.360 turns, matching the peer paths to three decimals. Across 4,055 scored frames per viewer the p95 position and attitude errors were 0.123 m / 0.119° and 0.120 m / 0.154°. Neither viewer missed a right bracket, held or went stale during scoring. The longest capture gap was 152 ms. Pilot 1 was active for the second restart and continued through the departure before resuming offline. Both exact replays and solo comparisons matched all 6,721 rows per pilot.

## One-second outage

In a separate [runway check](../../services/multiplayer/README.md#fly-two-local-processes), pilot 2 requested a one-second blackout at local tick 240. The forwarder discarded the next second of traffic in both directions on that pilot’s path, including QUIC control packets. The other path kept the usual jitter and loss. The blackout dropped 22 outgoing and 20 incoming packets. Both local flights took off and replayed all 1,320 ticks exactly. Neither pilot had to rejoin.

Both stale poses stayed fixed and became hidden. Viewer 1 showed fresh movement again 1,282 ms after the cutoff began, viewer 2 after 1,233 ms. The longest gaps between distinct latest captures were 1,049 and 1,050 ms. Including the deliberate interruption, stale time was 15.55% and 15.67%, and position error p95 was 1.934 and 7.569 m. These figures include the hidden frames. The outage tests recovery separately from the continuous Q5 target. The check uses scene visibility flags, without judging the look of a fade.

The [traffic line](../../app/ui/multiplayer/club_overlay.gd) now shows the interruption without replacing local warnings. A repeat confirmed both caption changes and preserved the pilot hint. The two logs replayed 1,321 and 1,320 ticks exactly. The two-cycle lobby check still returned 77 nodes, zero orphans and one device-change subscription.

## Authenticated desktop trials

The room requires mutual authentication for both loopback addresses and on LAN. The M1 test machine refused a bind on 127.0.0.2, so the Mac checks use 127.0.0.1. Only the low-level tests keep an anonymous loopback client. The [invitation tests](../../shared/multiplayer/test_invitation.cpp) passed 209 checks on Linux x86-64 and macOS arm64. Each platform refused a valid server chain paired with the wrong relay leaf. The [native worker check](../../services/multiplayer/test_workers.cpp) used separate credentials for both pilots in 50 rooms per host, returning to the original descriptor count and one thread. The Mac reads process counts through libproc.

The first Mac transport check timed out before the harness could identify the phase. After adding phase labels it passed five times in succession. The cause of the first failure remains unknown. A further run with the added relay pin check transferred the 65,536-byte stream in 87,911 µs, consistent with the minimum 54 ms for at least 55 packets. This checks the trial pacing bound only. The source import was active during the native checks.

The Linux single-use loopback pair replayed 721 ticks per pilot with mutual TLS. The new [invitation flight](../../services/multiplayer/README.md#automated-flight-on-separate-pilot-machines) on Linux loopback replayed 1,321 runway ticks per pilot. Both clients confirmed the other’s takeoff. The cancellation, trace recovery, leave, relay loss and blocked-UDP checks still passed. A two-cycle lobby run confirmed consecutive server admissions and releases.

## Two-machine runway flight

The first join refused the Mac’s local collision identity `eb13d02bf9debf2fe3ddc9ca8897ea31df79ffca2ffb8031a89b4e38da2f8715`. The Linux tree included concurrent scenery changes. The Mac used the starting revision and the multiplayer source overlay. Comparing all 6,214 generated proxies found the same identifiers, positions, sizes and contact properties. Only 82 sines, 78 cosines and nine derived bounds differed. The largest differences were 1.11 × 10⁻¹⁶ in trig results and 1.14 × 10⁻¹³ m in bounds. Both hosts now produce the same [room geometry](../plans/multiplayer/protocol.md#private-club-room) digest `df0a30ee219d881ed0e5284a5cddf6a7f143a528ef690215d0169a6b27e8e463`. The Club digest is `abd7dc09e6af4ad62ea773956606b61047f670e1525fd335583988f14dbbb877`. Local collision identities remained unchanged. The [observer checks](../../app/tests/test_mp_observer.gd) cover the differing values and reject changed geometry and contact identity.

Two headless source installations ran the [invited runway check](../../services/multiplayer/README.md#automated-flight-on-separate-pilot-machines). The Linux relay and both clients bound only to localhost. A private SSH test connection carried the second client’s encrypted QUIC packets between the two machines, 291 in one direction and 283 in the other. This checks interoperability. The extra reliable connection changes loss and timing, so it cannot qualify direct UDP, LAN or internet routes.

| Pilot and backend | Climb | Local ticks | Peer ticks | Motion updates received | Exact local row SHA-256 |
| --- | ---: | ---: | ---: | ---: | --- |
| Linux x86-64 native | 11.91 m | 1,322 | 1,320 | 109 | `878d1334c9b5060fa920e39842cba0f28253b944867ca07d2b73c9d8d62b28e4` |
| Apple M1 reference | 11.65 m | 1,320 | 1,322 | 113 | `6b2880f7d8125c90853fe0b4a72f6b85c9e1b342ffa8acc2b9a4a3b66f877637` |

The Mac received the Linux pilot’s held start about 14.88 seconds after capture. Both clients observed a departure and the expected bank. The Mac stayed held through the Linux restart and left. Linux resumed offline to tick 25. Both recordings replayed exactly on their respective backends and the relay released both seats.

## Independent offline controls

After the online connection closes, the [test pilot](../../research/multiplayer-public-beta/room_trial.gd) now starts a separate stock Stik and runs the same stick program through the full local input path. It loads the aircraft and contacts afresh. The [row comparison](../../app/tests/test_mp_flight_independence.gd) includes raw controls, conditioned commands and every field of the logged sample. The existing checkpoint and accepted-input replay runs alongside it.

The first pair diverged on tick one. The independent session used full rates while Main starts with sport rates. Matching the offline test setup to Main resolved both differences without any change to flight behavior. Both Linux air starts matched all 721 rows. Repeating the two-machine runway flight matched all 1,323 Linux and 1,321 Mac rows to each pilot’s own offline run. Both physical digests repeated exactly. The observer passed 91 checks per host. The Stik and Extra offline regression passed 224 checks on the Linux native and reference backends.

The Apple M1 also ran both 28-second impaired circuits on loopback with the reference backend. All 6,722 and 6,720 rows matched their fresh offline runs and replay. The four directional links dropped 25, 25, 38 and 32 packets, with p95 observed delay between 68.84 and 69.29 ms. Pilot 1 saw the other reset and leave, continued from tick 192 to 252 and resumed offline to tick 277.

| Viewer | Peer turns accepted / displayed | Scored frames | Position / attitude p95 | Display / newest age p95 | Max clock error | Right bracket missing / held / stale |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| 1 | 1.088 / 1.078 | 4,032 | 0.286 m / 0.258° | 280 / 197.7 ms | 6.8 ms | 0.12% / 0.74% / 0% |
| 2 | 1.360 / 1.349 | 4,032 | 0.160 m / 0.200° | 280 / 191.4 ms | 3.8 ms | 0% / 0% / 0% |

## Fifty returns to the Club lobby

The [launcher check](../../research/multiplayer-public-beta/lobby_check.gd) ran headless on Apple M1 with the reference backend, the pinned source editor and local QUIC. The first isolated checkout lacked the tracked Python wire model. Restoring that file let the independent codec check and the launcher run. After cancellation and an invalid invitation, 25 air and 25 runway starts alternated in a single process. The relay confirmed 50 consecutive admissions and releases. Every return matched the first at 77 scene nodes, zero orphans and one device subscription. Weak references to the retired owner, scene, worker wrapper, observer, replica and input owner cleared. The launcher restored the track preference. The native worker check measured threads and descriptors separately.

Join to held took 3,364.91 ms on the first launch and 1,898.42 ms at p95 over all 50. Subtracting only the observed span of Main’s scene load gave 260.13 ms at p95. These are headless loopback measurements. Controller input, exported clients, remote admission time and the Home flow still require their own checks.

## Late joins during uninterrupted flight

In the [two-visit check](../../research/multiplayer-public-beta/room_runner.gd), the first pilot flew at stock trim throughout the second pilot’s cancellation, two joins, restarts and exits. The launcher had to find an active pilot on both visits. The first pilot required a fresh subject, movement from each visitor and release of each old replica. After the last departure the first pilot flew at least 60 more ticks before recording stopped. Every row matched the separate offline flight and replay.

| Host | Visiting subjects | Snapshot ages | Departures at local tick | Matched rows |
| --- | --- | --- | --- | ---: |
| Linux x86-64 native | 3, 4 | 10, 52 ms | 5,085 and 6,145 | 6,206 |
| Apple M1 reference | 2, 3 | 29, 21 ms | 3,099 and 3,806 | 3,868 |

Both hosts also passed cancellation, recording recovery, voluntary leave, stopped relay and silent UDP checks. Losing the relay paused the Stik at tick 39 on both hosts. An explicit offline resume reached tick 64. Blocked UDP left the Stik held at tick zero until local resume. The Mac’s reference installation lacked the optional native ambient sky class. Incidental sky motion can differ between installations.

The first Linux run left its local recording in the application directory. Godot gave the nested test class an empty script path. The [trial](../../research/multiplayer-public-beta/room_trial.gd) now takes its output directory from the launcher. The runner requires a nonempty recording in the pilot’s private directory before cleaning it up. A repeat saw visitors 3 and 4 depart at ticks 5,141 and 6,206. All 6,268 rows matched and the application directory stayed clean.

## Controller recovery while connected

The [readiness checks](../../app/tests/test_mp_readiness.gd) passed 117 assertions on Linux with simulated controllers. They cover a mode 2 pad, absolute triggers, raw throttle evidence, device handle reuse, held and repeated buttons, focus loss, a replacement device and explicit keyboard fallback. Only the selected controller can issue flight actions. Raw buttons and axis switches require a release event after selection and focus changes. Tests include reversed throttle cut and threshold hysteresis. The two trial entry points use the simulator’s existing menu isolation to keep sticks and buttons out of keyboard menus.

In the [recovery check](../../research/multiplayer-public-beta/recovery_trial.gd) the native Stik stayed connected to the loopback relay while the simulated radio disconnected. The relay confirmed the hold at tick 25. The pilot selected a second handle through the pause menu. High throttle blocked resume. Fresh low throttle followed by the mapped pause button advanced the flight to tick 49. The earlier run held at tick 24 and reached 49. The controller registry, profile and window focus used test inputs. Physical devices still require testing.

On the final Linux run with raw switch release checks, the radio hold was at tick 24 and the explicit resume reached 49. Voluntary leave, relay failure and silent UDP each allowed explicit offline continuation. Two visits through the isolated lobby left the continuous pilot’s 6,266 rows identical to solo. The launcher returned to 77 nodes, zero orphans and one device subscription.

## Independent reliable frame checks

On Linux x86-64 the [Python frame reader](../../research/multiplayer-public-beta/check_lifecycle.py) and the [native test](../../shared/multiplayer/test_lifecycle.cpp) agreed on all 9,907 inputs. They rejected 4,560. The native check compares acceptance in one call with feeding a byte at a time. The independent comparison covers direction, framing, status, action, identities, request and revision numbers, epoch changes, sequence, capture time and tick. The inputs include each transaction kind, all three snapshot states, truncation at every byte, bit changes, unsupported values and epoch exhaustion. The separate native lifecycle test still passed 467 checks. A second comparison bound each native lifecycle to three successive seats, first upstream and then downstream. The second seat reused the connection slot with a new subject. The third reused the subject number in a new room. Python supplied syntactically valid controls and poses, including old-generation callbacks, traffic from prior admissions and a new snapshot after removal. The native receiver matched all 198 expected decisions and retained states. A separate [pose check](../../shared/multiplayer/test_pose.cpp) delivered two decoded groups in reverse order at the same arrival time. The older group repeated one pilot’s pose and carried a fresh update for another. Only the repeated pose was discarded. These are seat-level tests. The fixture supplies each binding independently of the QUIC handshake and the room’s roster transaction.

## Inverted rolls under loss

The [roll check](../../research/multiplayer-public-beta/room_runner.gd) starts both native Stiks in the air and commands full opposite aileron after one second. A 420-tick input yielded only 0.888 turns on the first track scored. Both local recordings replayed exactly, but the maneuver failed. With 570 ticks at full stick and a 3.65-second flight, both models completed the roll. The four directional links dropped 2, 5, 9 and 6 packets. All 878 and 877 local rows matched the independent offline flights and replay.

The [grader](../../services/multiplayer/impairment.py) now accumulates the twist around the nose between each pair of orientations. This avoids the Euler roll discontinuity at vertical pitch. It requires an inverted remote model during each full turn, checks the direction, and rejects a half-turn discrepancy or a gap between fresh visible frames that could conceal a half-turn at 12 rad/s. The peak angular speeds below come from the accepted body rates. They describe this maneuver only. The [18 motion tests](../../services/multiplayer/test_impairment.py) include a missing revolution with matching endpoints, a hidden inversion, sparse observations, quaternion sign changes and vertical pitch.

| Viewer | Peer turns accepted / displayed | Peak speed | Frames | Position / attitude p95 | Peak accumulated roll error |
| --- | --- | ---: | ---: | --- | ---: |
| 1 | 1.269 / 1.249 | 4.210 rad/s | 504 | 0.169 m / 1.363° | 2.37° |
| 2 | 1.260 / 1.239 | 4.205 rad/s | 505 | 0.120 m / 0.964° | 2.63° |

The p95 displayed age was 280 ms for both viewers. Neither missed a right bracket, held or went stale in the scored frames. Both processes used the same monotonic clock. The maximum difference between presentation time relative to the relay origin and the client’s estimate was 2,486 and 2,804 µs. This includes the time from polling to measurement.

**Q5 remains open.** Regrading these captures with the worst accepted pose at each frame within that viewer’s measured timing difference on either side of the target gave p95 errors of 0.328 m / 2.571° and 0.195 m / 1.562°. The first viewer exceeded 2° under that sensitivity test. This window tests the effect of timing error on the measured result. It cannot bound uncertainty on another network. Scene visibility also cannot establish whether a pilot could follow the roll.

## Clock filter and arrival times

The [clock test](../../shared/multiplayer/test_club.cpp) replayed the same 128 paths with each [estimator](../plans/multiplayer/protocol.md#private-club-room). Each path has 64 one-second probes, a true 3,000 ms offset and independent integer leg delays from 30 to 70 ms. The 4,096 readings after the first 32 probes per path had absolute error p95 / maximum of 7 / 11 ms with the shortest of five round trips and 2 / 4.5 ms with the new filter. These scripted traces isolate the filter at a fixed cadence. They do not model retransmission or oscillator drift.

An early version combined bounds even for a near-local path and shifted an existing clock case by 0.5 ms. The trial now preserves a single exchange for nearby paths. All 7,020 frame and clock checks passed on Linux, including staggered queues, outlier rejection, slew, timeout and clock jump. A fixed 30 ms outbound and 50 ms return path produced a 10 ms bias even with zero spread between recent offset estimates. A low spread cannot certify a clock.

Repeating the inverted rolls on Linux with the new filter, initial probe cadence and nearest-millisecond capture stamps gave the following results. The [timing report](../../services/multiplayer/impairment.py) matches each accepted motion packet to the sender’s exact local tick. The receiving worker records the instant after validation and before queueing for the game. The final measurement ends after updating the model transform. All times use the same host steady clock.

| Viewer | Arrival samples | Maximum stamp / poll error | Offset estimate range | p95 capture to worker / worker to poll / poll to model |
| --- | ---: | --- | ---: | --- |
| 1 | 64 | 1.277 / 1.055 ms | 31 ms | 151.535 / 7.030 / 0.262 ms |
| 2 | 63 | 1.654 / 0.647 ms | 37 ms | 147.546 / 6.394 / 0.267 ms |

The remote models showed 1.258 and 1.231 turns. Both flights replayed exactly and matched 876 and 877 rows independently offline. Viewer 1’s position and attitude errors at p95 were 0.224 m and 1.689°, rising to 0.226 m and 1.744° in the ±1,473 µs presentation timing check. Viewer 2 measured 0.244 m and 1.935°, rising to 0.245 m and 1.936° at ±1,035 µs. Neither viewer missed a bracket, held or went stale during scoring. The second result is close to the 2° limit. The new probe traffic changes packet timing and loss placement. This short run cannot establish a repeatable Q5 pass.

## Dive and impact

In the [dive trial](../../research/multiplayer-public-beta/room_runner.gd), both native Stiks started in the air under full power. After one second each used pitch feedback to aim down at 40° or 60°. Pilot 1 struck the ground on tick 845, pilot 2 on tick 762. Each received the other’s crash before restarting. The first reset left the second pilot crashed until its own restart.

Two checks caught different problems. The [replica test](../../app/tests/test_mp_replica.gd) exposed a jump when a final update arrived before its presentation time. It now tests both final holds and crashes on both airplanes. The [replay check](../../app/tests/test_mp_flight_independence.gd) first diverged on the very last tick of both dives. Each propeller strike stopped the engine between ticks. Restoring recorded interventions as in the flight log CLI fixed exact replay. An independent recorder also detected the same changes from solo stick input. All 846 and 763 serialized rows matched, including the final ticks. The solver and log format were unchanged.

| Viewer | Frames | Approach speed / sink | Position / attitude p95 | Frozen position / attitude error |
| --- | ---: | ---: | ---: | ---: |
| 1 | 459 | 34.11 / 27.35 m/s | 0.161 m / 0.153° | 0.550 mm / 0.00234° |
| 2 | 510 | 34.62 / 19.37 m/s | 0.201 m / 0.182° | 0.690 mm / 0.00137° |

The [grader](../../services/multiplayer/impairment.py) measures approach speed from accepted positions over the last 24 ticks. Each frozen model stayed visible for at least 500 ms. Both viewers had full brackets and a p95 display age of 280 ms on the repeat. In the earlier run with the replay failure, viewer 2 saw a 248 ms capture gap, 2.94% missing brackets, 350.7 ms p95 age and 1.048 m p95 position error. That run missed Q5. These short samples do not resolve the long-gap risk.

## Taxi and final hold

The [taxi trial](../../research/multiplayer-public-beta/room_runner.gd) used different speed targets from the same runway start. Pilot 1 traveled 19.805 m, of which pilot 2 saw 17.843 m after separation. Pilot 2 traveled 12.924 m, with 12.897 m visible to pilot 1. The maximum speeds over 24 ticks were 5.115 and 3.186 m/s. At least two wheels had positive compression on every accepted tick for both aircraft. The solo comparison and exact replay passed for all 1,320 and 1,321 rows.

The [measurements](../../research/multiplayer-public-beta/impaired_trial.gd) now include the buffered motion between receipt of a reliable hold and its presentation. Both viewers had 796 scored frames. Their position errors at p95 were 0.015 and 0.028 m, attitude errors 0.025° and 0.027°, and right-bracket misses 0.25% and 0.50%. Neither went stale. Frozen position error was below 0.8 mm for both. The runway check uses model height and wheel contacts. Visual alignment on a display still needs inspection.

The [roll trial](#inverted-rolls-under-loss) repeated with full coverage through the final hold. The accepted and displayed turns were 1.269 / 1.269 for viewer 1 and 1.260 / 1.259 for viewer 2. Over 528 and 527 frames the p95 attitude errors were 1.404° and 0.918°. The timing sensitivity check gave 1.404° and 1.914°. Both frozen positions were within 0.5 mm of the final accepted tick.

## Slow landing

Both [test pilots](../../research/multiplayer-public-beta/room_runner.gd) took off from the standard threshold and used the [existing flare controller](../../app/sim/landing_maneuver.gd) to land on the same strip. The original departure check rejected the first completed landing because it expected the airplane to finish in the air. The landing check now requires a climb, over three seconds of continuous flight, a slow touchdown and contact on rollout. The departure check retains its final altitude requirement.

| Viewer | Peer touchdown tick | East | Speed / sink over final 24 ticks | Peak display height error around touchdown |
| --- | ---: | ---: | ---: | ---: |
| 1 | 1,824 | 29.195 m | 12.029 / 0.621 m/s | 4.4 mm |
| 2 | 1,936 | 37.835 m | 12.177 / 0.588 m/s | 2.7 mm |

Both models remained visible from one second before to half a second after first contact. The height check compares centers of gravity. It does not measure rendered tire clearance. Each viewer had 1,275 scored frames. Position and attitude errors at p95 were 0.090 m / 0.117° and 0.048 m / 0.060°. The right bracket was missing for 0% and 0.08% of frames. Every row matched both exact replay and an independent stick flight, with 2,113 and 2,114 rows respectively.

## Close crossing

Both pilots banked away from the same airborne start, reversed and leveled on different headings. The [crossing check](../../services/multiplayer/impairment.py) measures the closest approach over the union of the two accepted tick timelines, then compares each local airplane against the delayed model at presentation time. The first grader excluded only two seconds of shared launch. That selected a point during initial separation for one viewer. It now requires at least 9 m between the airplanes before looking for a pass. Both viewers must keep the peer in sight and fresh for 750 ms on each side of the closest displayed approach.

| Run | Actual spacing | Actual angle | Viewer 1 spacing / time shift | Viewer 2 spacing / time shift |
| --- | ---: | ---: | ---: | ---: |
| First trace regraded | 3.717 m | 59.3° | 6.717 m / +143 ms | 4.876 m / +145 ms |
| Live repeat | 3.588 m | 59.8° | 5.291 m / +131 ms | 6.211 m / +152 ms |

The delayed models can show very different separation even when their accuracy against delayed truth is good. The live repeat gave p95 position errors of 0.075 and 0.126 m. All 1,441 and 1,429 rows matched the solo flights and exact replay. Viewer 2 missed Q5 with 2.88% missing brackets and 1.39% stale time. Its first received movement was tick 73, captured 303 ms after the active baseline and received around 449 ms after the first accepted tick. The longest gap between that sender’s local ticks was below 8 ms. The trace did not record which relay exchanges were delayed or lost.

## Simultaneous resume

The [initial sequence trace](../../services/multiplayer/README.md#fly-two-local-processes) reproduced the delay in another crossing. The relay accepted pilot 1’s resume at +58.9 ms and received movement 3 at +160.5 ms. It received viewer 2’s acknowledgment for pilot 1 at +269.9 ms. Viewer 2’s own resume arrived in the same poll. The relay held pilot 1’s movements until +404.1 ms when it queued movement 7. Viewer 2 received it at +454.9 ms. The resulting 2.78% bracket misses and 1.39% stale time failed Q5.

The [pacing test](../../services/multiplayer/test_workers.cpp) failed with this ordering. It now passes after separating the viewer’s local transitions from peer motion eligibility. It still checks the initial admission, a pending peer event on either side of the viewer’s receipt and the 50 ms minimum interval. The change leaves the sender’s assigned epoch, acknowledgment order and five-second deadline intact.

With the revised relay, the same event ordering recurred. Viewer 2 acknowledged pilot 1 at +286.399 ms and its own resume arrived 32 µs later. The relay queued pilot 1’s latest movement at +286.443 ms, 44 µs after the acknowledgment. Neither viewer went stale. Pilot 1 and pilot 2 matched all 1,442 and 1,440 rows respectively.

Viewer 2 still missed Q5. Two gaps of 200 ms and 48 ticks, ending on ticks 48 and 1,405, left it holding on 48 frames despite having a later pose. The viewer had 1.04% missing brackets, position p95 of 0.757 m and display age p95 of 328.9 ms. The paired positions were about 3 m and 3.6 m apart and the rotations about 1.1° and 0.54°. In an offline calculation on those 48 frames, interpolating from the held model to the next unquantized accepted pose at the recorded presentation time reduced peak position error from 3.481 to 0.090 m. The estimated overall p95 was 0.121 m. This calculation cannot recover missing packets. It uses the recorded timestamps and omits quantization at the right endpoint.

The [replica](../../app/render/multiplayer/replica.gd) now supports this case with [narrow limits](../decisions/presentation.md#replay-fixed-wing-traffic-offline). The new interpolation case failed for the Stik and Extra before the change. All 134 checks passed after it, including independent guards for travel, angle, ticks and capture time.

The next live crossing showed 3.566 m between the accepted airplanes at 59.4°. The pilots saw 5.453 and 6.045 m. Pilot 1 and pilot 2 matched all 1,441 and 1,428 rows respectively. Neither viewer missed a bracket, held or went stale during scoring. Worst p95 position and attitude errors were 0.149 m and 0.507°. The maximum capture gap was 153 ms, so this repeat did not exercise the 200 ms exception. The relay delivered the first movement to both viewers within 223 ms of the respective local resume requests. The [46 diagnostic tests](../../services/multiplayer/test_impairment.py) include a shared launch closer than the crossing, hidden crossings, floating models, incomplete landings, missing rotations, early impacts and first movement timing.

## Private trust and release template

The [source build](../../services/multiplayer/README.md#build-with-private-trust) used Ángela, a native Apple M1, Apple Clang 21.0.0, SDK 27.0, Rust and Cargo 1.100.1 and CMake 3.31.10. The [lock](../../shared/multiplayer/quiche/Cargo.lock) selects quiche 0.30.2 with boring and boring-sys 5.7.2. The target graph listed 46 external crates, 45 with compiler artifacts. The build retained their declared licenses, license files, the included BoringSSL license and the Rust library notices.

The first two clean builds differed in the Mach-O UUID and signature. Omitting the debug map at link time kept the UUID while removing that difference. Two fresh target directories under separate output paths now compare byte for byte, including the ad hoc signatures and receipts. They shared the same source checkout, SDK and populated Cargo cache. This checks repeatability on one host. The [staging tests](../../services/multiplayer/test_build_quiche.py) include changed library bytes, a substituted link, stale source, wrong target, missing BoringSSL notice and wrong C header.

| File | SHA-256 |
| --- | --- |
| Cargo.lock | `b3e8dc421208f47c7cd6c7004728f9e14ca4fa0911663d9f35ab3292fe655b26` |
| libopenrc_quiche.dylib | `a3b5c83ff5a887993436b3b02a5d79db750e1f365d014cef0c2ea5c41c4d3835` |
| dependencies.json | `cc624956e29e15b142093e6f3ebf854d61c095f5e8e94ebbb6210386f0518088` |
| receipt.json | `9b96910ec3cfbce5de51230b3d919686430e24bf9f8673981e8b9a2aa302a9d8` |

Only the upstream control accepted the ambient issuer when the explicit CA was unrelated. The source build passed root overlap and retirement, the blocked UDP test, all 80 two-hop poses, 723 datagrams, 9,907 reliable frames and 50 fresh rooms with 100 workers. It released the threads and descriptors. The Linux x86-64 binary-package regression also passed the 50 rooms. Both Linux simulator processes matched 721 rows each to independent offline input and exact replay. After adding the pack option, the Linux source runway check matched all 1,322 and 1,321 rows and received 109 and 113 movement updates respectively.

The [release template probe](../../services/multiplayer/test_template.sh) used the pinned Godot 4.8 beta 2 release template and an exported minimal PCK. It started offline without the optional extension. The relocated GDExtension was 667,680 bytes and the QUIC library was 2,477,920 bytes. An authenticated client installed a held start. Separate processes refused an unrelated CA, expired certificate, client-only leaf and wrong DNS name with matching pins. The correct CA was also supplied in the process environment throughout.

First load and client construction took 288,680 µs. The four subsequent processes took 1,554, 1,549, 1,547 and 1,604 µs. This is one headless diagnostic. The first load exceeded 100 ms before any join action. The final builder repeat took 293,887 µs on first load and 1,565 to 1,690 µs on subsequent launches. Measure separately before approving a visible shell integration or claiming a Q7 pass.

## Club field in a release template

On Ángela the [private pack builder](../../services/multiplayer/build_field.py) used a copy of the starting revision with the multiplayer files added. The graphics preparation tool isolated the settings and disabled multi-bounce occlusion. The original app file manifest before the research project changes was `d0b7650924473a41b755a481c4395d8919fa02a02d03ca11db9c7f0d78d1597e`. The first export reported a missing reference session probe. The builder now copies that sibling source for the native export plugin and publishes the pack only after a checked export succeeds.

The repeat used the same imports and a restored probe. The [field test](../../research/multiplayer-public-beta/field_trial.gd) ran on the pinned macOS arm64 template with a 2,236,044,365-byte PCK, SHA-256 `2213e650af4d33e4dcc161a3c5917410630315262da8f49f83bac6da82b63590`. Both pilots reported the reference backend and compatibility digest `abd7dc09e6af4ad62ea773956606b61047f670e1525fd335583988f14dbbb877`. The second pilot received a held start 8,785 ms old. With staggered air starts the visible peer mesh moved at least 31.37 m for pilot 1 and 35.38 m for pilot 2. Both flights advanced at least 720 ticks before pause and restart. Both pilots left held, explicitly resumed offline to tick 60, ended and returned to the lobby. The relay released both seats.

A separate run started each release-template pilot independently with `--pilot-check` and a different private invitation directory. The second pilot received a held start 15,185 ms old. Peer travel was 31.46 and 35.43 m, and offline continuation reached ticks 59 and 60. Both pilots returned to the lobby and the relay released both subjects.

A repeat with the final builder used the identical QUIC library. The second pilot joined an 8,848 ms hold. Both processes completed the test again. These are headless scene and transport observations with simulated focus and keyboard events. They do not verify rendered pixels, a human pilot, an installed application bundle, package replay identity or a physical LAN.

## Linux adapter and worker teardown

Uranio’s Linux x86-64 test guest built the same [adapter](../../services/multiplayer/README.md#build-with-private-trust) with Debian 13, GCC 14.2.0, Clang and libclang 19.1.7, patchelf 0.18.0 and the same Rust, Cargo and CMake versions. A standalone libclang installation lacked the standard header search path. The complete Clang tools resolved it. The upstream build script set the ELF name to `libquiche.so.0` even with a separate linker argument. The [builder](../../services/multiplayer/build_quiche.py) now verifies the upstream name, assigns `libopenrc_quiche.so` and checks the dynamic section again. The corrected diagnostic binary and clean builder output matched. Both used the same host and Cargo cache. The Linux and Mac dependency inventories matched byte for byte.

| Output | Bytes | SHA-256 |
| --- | ---: | --- |
| libopenrc_quiche.so | 3,319,201 | `1190fd28578d13c5849d817c829ca278191c59bea32a85c1ccef04b5c176de6b` |
| Linux receipt | 12,005 | `11c18eb8547a2d5b0b8ae2a7efc52e783c2840f9cdd734c06b2803d4143e80d6` |

The Linux release template ran the same six minimal checks with a 712,776-byte extension. First load took 3,367 µs. The other four loads took 2,419 to 5,974 µs. The guest was shared and these timings do not qualify a frame budget.

The [worker test](../../services/multiplayer/test_workers.cpp) initially reported an unjoined worker. A diagnostic repeat counted two threads immediately after warm-up and one at the end. In 20 of 50 rooms Linux listed two tasks just after join and one two milliseconds later. The test had saved that transient count as its expected final count. It now requires exactly the main thread after replacement, rejection and every normal admission cycle, allowing up to 100 one-millisecond waits for the task list to settle. The source build on Uranio and the binary package builds on Linux and M1 passed the revised check. Each ran 50 rooms with 100 workers, mutual authentication and fresh seats.

The same verified Linux source package then ran the two-pilot runway test on the development VM with the native physics backend and a 925,008-byte client extension. The second pilot received a 19,919 ms old hold. The first saw 109 updates and the second saw 113. Both pilots matched independent solo input and exact replay, with 1,323 and 1,321 accepted rows respectively. Their physical digests matched the earlier [two-machine runway flight](#two-machine-runway-flight).

## Linux field export

The existing local package manifest referred to an older library. I recovered the installed library’s 22 verification reports and mutant binary from the previous staged build. In a private copy of revision `84a345127da0b51dd72293d4cf6227318a7c586b` with the multiplayer files, the [package verifier](../../research/native-kernel/package.py) accepted those inputs. The regenerated manifest SHA-256 was `32405a1d9f921e24d631bacca67ff3dd993cffed2fc1fe9e1c6e5c112405e3de`. The shared checkout kept its original manifest.

The [field builder](../../services/multiplayer/build_field.py) uses the Linux preset’s embedded pack to bind replay to the final executable. Its [staging tests](../../services/multiplayer/test_build_field.py) check relocation, an allowlist of native files, mismatched binary, template, descriptor and receipt bytes, and missing or redirected files.

The first checked import caught an untyped tick in the test scene. After declaring its type, the import and export passed in the same isolated project. The Uranio guest ran the [two-pilot field check](../../services/multiplayer/README.md#run-the-club-field-pack) with the pinned Linux x86-64 release template. The 2,312,847,547-byte executable had SHA-256 `933b6e844273260ae21263c98959936d3b7b90efb423c9a219cc8e596c18e3d6`. Both pilots reported the native stage and the same stock Club digest. Pilot 2 received the first pilot’s held pose 16,627 ms after capture.

| Pilot | Peer model travel | Offline ticks after leaving | Exact replay rows including tick zero | Row SHA-256 |
| --- | ---: | ---: | ---: | --- |
| 1 | 31.49 m | 60 | 721 | `a32c871bfa9ab78ba1acfb7fe2181564a1c0d1e6e50b2726c3e796e1ec5a9ea9` |
| 2 | 35.46 m | 59 | 722 | `19ef1b030d8ddad585863ac76fee863a5b6babb2650b35cda224276e581f47fa` |

Both pilots paused, restarted on hold, left the room, resumed explicitly offline and returned to the lobby. The relay released both subjects. After disconnect, the [replay check](../../app/tests/test_mp_flight_independence.gd) compared every recorded row from the first pass. Each log’s solver identity matched the running executable. The test observed the existing Stik pitch inertia warning. The flight used simulated keyboard focus, a headless display and loopback UDP. It gives no evidence about visible frames, controller hardware or a physical LAN.

The same executable and kernel passed a second loopback smoke check after transfer to the Linux development VM. Pilot 1 replayed 722 rows and pilot 2 replayed 721. The row hashes matched the corresponding log lengths in the table. The later join saw a 23,486 ms hold. Both pilots resumed offline to tick 60, returned to the lobby and released their seats.

## Departures during admission and slow frames

The [Linux worker tests](../../services/multiplayer/test_workers.cpp) reproduced three failures with the private QUIC build. The first disconnected the joining pilot when the other member departed before the relay processed INSTALLED. The [roster replacement](../plans/multiplayer/protocol.md#private-club-room) now allows the held join to finish at revision 4, preserving the assigned subject and original deadline. A departure after snapshot dispatch instead delivered the snapshot and removal in order. In both cases the remaining pilot successfully resumed.

The second test stopped polling the viewer while the relay delivered a resume, 40 motions at 50 ms intervals and a pause. The old queue ended the connection with a presentation backlog. The [client](../../app/networking/native/club_client.hpp) now delivered the resume, the latest 32 movements and the final pause at tick 480 in one batch. The next poll returned no duplicate. A separate mixed batch preserved all 32 reliable events, kept the newest 32 motions and refused a 33rd reliable event.

The third test delivered a pose without RPM and then a complete pose with the same sequence. The first version displayed the incomplete sample. The revised client accepted only the replacement with 1,500 RPM. A reliable hold missing the rudder then closed the connection before presentation.

The [transport command](../../services/multiplayer/README.md#build-with-private-trust) also passed 50 successive visitor admissions to one occupied room. The first worker stayed active in epoch 2 through synthetic tick 4,212. Subjects 2 through 51 each received an active snapshot and newer motion, resumed and departed. The surviving viewer received each held start, resume and removal once. Descriptor and worker counts returned to the occupied-room baseline after every visit. The separate 50 fresh rooms still released 100 workers. These were Linux loopback protocol checks with generated observations.

The updated relay and 925,360-byte client extension also ran with the same [Linux field export](#linux-field-export). The second pilot received a 24,860 ms hold. The two peer models traveled 31.62 and 35.80 m. Each native flight replayed 721 rows exactly with the 721-row digest above. Both pilots continued offline and returned to the lobby, and both seats were released.

## Displayed motion between frames

The [motion grader](../../services/multiplayer/impairment.py) used to check the elapsed simulation ticks at the intended delay between fresh, visible frames. A test model that kept drawing tick 10 until tick 74 could pass that check and still finish two turns in the expected orientation. The grader now also reconstructs the fractional tick actually shown from the active baseline, received movement, final state and each displayed capture time. A final state that replaces a timestamp only changes playback from its receipt onward.

The provisional 12 rad/s ceiling allows half a turn in 62.83 ticks at 240 Hz. The diagnostic counts jumps of that size even if both endpoints look alike. It checks both the reported body rate and the shortest arc between consecutive accepted orientations. This does not establish a safe maximum rate for the Stik. Two early [crossings](#simultaneous-resume) each had one ambiguous advance on viewer 2, of 74.22 and 74.42 ticks. Those earlier recordings lacked an explicit active baseline. This retrospective estimate used their first displayed tick-zero stamp. Neither gap proves an actual missed roll.

Two new Linux headless loopback runs recorded the active baseline explicitly. Each used the native Stik, 280 ms presentation delay and two impaired links. Both tracks matched fresh offline controls and exact replay, with 1,754 rows across the rolls and 2,863 across the crossings.

| Maneuver and viewer | Body / arc peak in rad/s | Largest displayed step in ticks | p95 position / attitude | Source age p95 | Missing right bracket on viewer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Roll 1 | 4.2105 / 4.2091 | 1.97 | 0.086 m / 0.658° | 282.0 ms | 0% |
| Roll 2 | 4.2045 / 4.2039 | 2.03 | 0.244 m / 1.843° | 279.3 ms | 0.19% |
| Crossing 1 | 2.5856 / 2.5846 | 3.18 | 0.144 m / 0.529° | 279.9 ms | 0% |
| Crossing 2 | 2.5367 / 2.5362 | 2.14 | 0.056 m / 0.195° | 282.3 ms | 0% |

All four tracks had zero ambiguous advances and zero stale time. The displayed turns matched 1.269 and 1.260 accepted turns to three decimals. The true minimum separation of 3.556 m appeared as 5.847 and 5.647 m, 160.2 and 138.3 ms later. The [saved measurements](../../services/multiplayer/README.md#fly-two-local-processes) reproduced all 16 original grading lines of each run. The additional source age column comes from regrading.

## Unequal links and late packets

The [two-hop fixture](../../services/multiplayer/impairment.py) now counts late originals and duplicate deliveries separately. All runs below retained 2% seeded random loss and independent jitter on every direction. They are short, separate fault checks.

With opposite 20 ms biases on each pilot’s outgoing and incoming paths, the estimated room clock gave both viewers 280 ms p95 display age. Measuring from the source on the shared host gave **240.9 and 320.0 ms**. For this calculation the grader uses the renderer’s interpolation weight between the accepted times of the two endpoints, with the resume request for tick zero. This avoids deriving wall time from simulation tick counts. It also checks the latest received tick against the intended delay on the shared clock.

Both viewers exceeded 0.5 m p95 position error, reaching 0.654 and 0.569 m. Maximum presentation clock errors were 18.9 and 21.0 ms. Viewer 1 reported 1.61% missing right brackets on the estimated clock, while both had zero misses on the shared clock. All 1,443 local rows matched independent offline flight and exact replay. These measurements demonstrate the [clock filter’s limitation](../plans/multiplayer/protocol.md#private-club-room) under sustained asymmetry.

With deliberate duplication and reordering, the links delivered 211 duplicates and 258 out-of-order originals. Both flights completed and all 1,442 rows matched. The position errors at p95 were 0.074 and 0.068 m. Viewer 2 still exceeded the 1% missing bracket threshold at 1.38% on both clocks.

The first 200 ms interruption at runway tick 240 coincided with the 1.5 m overlap rule. Viewer 2 had yet to see its peer at the start of the interruption and lost sight again 316 ms later. The [burst check](../../research/multiplayer-public-beta/impaired_trial.gd) now waits until tick 600. It retains the continuous visibility requirement. The one-second outage still starts at tick 240.

On repeat the forwarder discarded seven outgoing and five incoming packets on pilot 2’s link. Both models stayed visible. The first displayed samples captured after the cut appeared 528.9 and 501.7 ms after its onset. All 2,642 rows matched independent solo control and exact replay. Including the interruption, viewer 1 showed one ambiguous 73.61-tick jump and 310.9 ms source age at p95. The recovery check passed. Declared interruptions remain separate from continuous Q5 scoring.

The [test module](../../services/multiplayer/test_impairment.py) passed 59 checks. Offline regrading reproduced the live motion reports for the two rolls and crossings, the asymmetric pair, the duplicates and the later burst. Strict regrading accepted the roll and crossing, rejected both missed thresholds and excluded the burst.

## Movement during resume

In the [duplicate-packet run](#unequal-links-and-late-packets) all six misses for viewer 2 occurred in the first 37 ms of delayed flight. The first poll showing the active baseline was at +122.9 ms relative to the sender’s resume request. The relay received movement at +170.5, +204.9 and +264.5 ms but waited for APPLIED at +276.4 ms. The first movement reached the viewer at +327.7 ms.

The [worker check](../../services/multiplayer/test_workers.cpp) holds back the return path of the viewer’s reliable stream after resume. The old relay blocked the first motion. The [revised relay](../plans/multiplayer/protocol.md#private-club-room) delivered tick 12 while the receipt was still outstanding. The viewer discarded a premature packet with 999 RPM before the baseline and accepted the correct 1,500 RPM at the same sequence afterwards. Reading APPLIED retired the receipt without repeating the movement. The Linux loopback check also passed 50 fresh rooms and released all 100 workers.

In the first live repeat, viewer 1 installed the baseline at +201.3 ms and accepted movement at +230.2 ms. The relay received APPLIED at +244.3 ms. Viewer 2’s baseline itself arrived late at +352.5 ms. Movement arrived at +396.7 ms and APPLIED reached the relay at +397.9 ms. This run still missed the target. Its first recorded frame was 67.9 ms after the scoring window opened on viewer 2, and even the remaining frames missed 1.65% of right brackets.

The [impaired recorder](../../research/multiplayer-public-beta/impaired_trial.gd) now includes the initial held frames. While a delayed resume is outstanding the same physical tick zero stays on screen. Count frames due for active movement as missing their right bracket and measure source age from the sender’s resume. Exclude the timestamp jump from the original hold when measuring intervals between active packets. Strict regrading also flags a recording that starts after the scoring window opened.

In a further duplicate-packet run both viewers scored 434 frames with no missing brackets. Viewer 1 installed the baseline at +96.9 ms, accepted movement at +165.0 ms and its acknowledgment reached the relay at +255.9 ms. Both duplicate-packet repeats matched the same 1,442 offline and replay rows. A separate roll check had zero misses over 527 frames per viewer. The largest p95 position and attitude errors were 0.177 m and 1.385°. Both viewers saw the complete turns, and all 1,755 recorded rows matched. Packet timing varies between runs. Only the controlled worker check isolates the cost of waiting for the receipt.

Those recordings also exposed a stall during admission in the [scripted flight](../../research/multiplayer-public-beta/room_trial.gd). The second viewer took 130.651 ms and 117.806 ms from its first presentation poll to model update. The test now opens the recorder after flight staging, before publishing READY. This keeps checkpoint creation outside the first frame that processes admission. The next duplicate-packet run measured 0.437 ms on that viewer. These are individual headless samples on the development VM.

The four links delivered 216 duplicate packets and 272 reordered originals in that last check. Each viewer scored 434 frames with zero missing brackets and zero stale time. Both native flights matched independent offline controls and exact replay over 1,443 rows. The [motion tests](../../services/multiplayer/test_impairment.py) passed 65 checks, including a late resume that keeps all 100 expected frames in the denominator and an incomplete recording that fails strict grading.

## Online from Home

The [source runner](../../research/multiplayer-public-beta/home_runner.gd) provides the optional launcher factory. A normal AppRoot has no Online button. A missing client leaves Home usable. The [offline check](../../app/tests/test_mp_home.gd) passed 12 checks without a client or relay.

The first Home join refused the randomized Club inventory. Selecting the original inventory for the duration of the flight restored the Linux collision identity `f6b5825b…`. A second join still refused. The same proxies gave different room geometry digests after loading Home. Mixing Godot string and interned name keys made their order dependent on process state. The [revised geometry check](../../app/networking/club_flight.gd) converts keys to strings before sorting. The observer test now also requires equivalent keys to agree and changed contact data to fail.

The Linux geometry digest is `d437feba14289ee8210fc7611f83e2f084d999771155ebc4c127533bd72fc62c`. The revised Club manifest is `30adaf155c45f43d365dab20e9fcf61ecca4f0be8eac28a168818af3def4a12e`. Rebuild the relay and clients together. The [earlier Mac result](#two-machine-runway-flight) used version 2. The [exported flights](#exported-flights-on-two-machines) subsequently confirmed version 3 on both platforms.

The current 6,214 Linux proxies serialized to exactly the previous Linux JSON capture. Comparing that capture to the Mac capture again found 169 different numeric fields. Parsing the JSON directly changed the digest on both sides because the text loses Godot type information. Applying only the 169 differing values to a detached copy of the typed Linux proxies reproduced the current digest. This comparison used the recorded values on Linux. The later Mac export generated its own inventory at launch.

On Uranio CT603 the [two-pilot check](../../services/multiplayer/README.md#fly-two-local-processes) used the new manifest and a loopback relay. Each native Stik saw its peer. Pilot 1 received 59 movements and pilot 2 received 64. All 720 and 724 local rows respectively matched independent offline flight and exact replay. The observer, input readiness and replica tests passed 92, 117 and 134 checks. The separate two-airplane flight independence test passed 224 checks with the reference and native backends.

The [Home check](../../research/multiplayer-public-beta/home_check.gd) used the pinned Linux headless editor with a native Stik. After Back and a cancelled load, 50 visits alternated airborne and runway starts. Each paused after explicit flight, restarted held and ended at Home. Every other visit left the room and resumed locally before ending. The private relay reported 50 ordered admission and release pairs, with subjects 2 through 51. At every Home return the scene tree had 2,221 nodes, zero orphans and one joy connection subscription. The temporary settings file stayed byte-identical. A fresh ordinary Fly launched with its saved companion active.

Sampling the pilot process every 100 ms for the **last 20 admissions** found 17 threads and three sockets at each admission, returning to 16 and two after each release. A separate [worker test](../../services/multiplayer/test_workers.cpp) exercised 100 workers over 50 rooms. A fresh build through `test_echo.sh --source tmp/club-quic --home-check` also completed two visits. These were functional checks under shared load. No frame timing, visible layout or physical radio claim follows.

The [companion renewal](ai-companions/AFC-02-R6/README.md#2026-12-27-multiplayer-shell-renewal) covers both earlier source drift and the opt-in shell hook. The checked launch conditions, Home setup and selection, preparation, presentation, Club pits, property and race venue scripts passed.

### Cancelling admission and recovering a recording

The expanded [recovery run](../../services/multiplayer/test_recovery.py) on Linux exercised Cancel during the handshake, while loading with a reserved seat and immediately after the worker confirmed admission. The last cancellation occurred before the game released its online hold at tick zero. The relay confirmed the matching release. The invitation uses a numeric address so this path has no DNS lookup to cancel.

Separate silent UDP sockets received the first packet for the handshake cancellation and timeout checks. On timeout the pilot stayed at tick zero until explicit local resume and reached tick 25. The live relay shutdown held at tick 38 and the pilot continued locally to tick 63. The simulated radio case held at 24 until the replacement controls were ready and reached 49. These are scripted inputs.

The [Home test](../../research/multiplayer-public-beta/home_check.gd) redirected the manual recorder into a temporary directory. On the first visit, a regular file blocked automatic directory creation. A failed retry, window close during the restart prompt and Stay preserved the paused recording. A callback from the old dialog could not discard it. Redirecting Retry to a writable path published a CSV identical to all 49 recorded rows. Cancelling application exit on the next recording kept the pilot in the room. Explicit discard then allowed End flight to return Home. These additional checks ran on a two-visit repeat with the synchronized clock.

A further two-visit run with the default probe clock passed the same save checks. Both returns had 2,221 nodes, zero orphans and one joy connection subscription. Workshop opened from Home and blocked a simultaneous Online request. Closing Workshop preserved the offline selections. The first ordinary flight restored the companion and still offered the keyboard hint. These checks cover the launch flow headlessly. They do not establish hint visibility on a physical display.

## Synchronized clock trial

For MP-PUB-02c the [clock comparison](../../services/multiplayer/README.md#testing-asymmetric-routes) used two native Stiks and a quiche 0.30.2 relay on Uranio CT603, Linux x86-64, headless Godot 4.8.beta2.official.cafc17a19. The working tree was based on `84a345127da0`. Both rows per mode below came from the same three-second flight with a 280 ms diagnostic delay. The interactive Club flight uses 250 ms. The client extension SHA-256 was `409ec98106c41dc3b6f20992c2b0de9e2faf5e5464b722ca9146a3826ca0a206` and the relay SHA-256 was `76b5e6c8f96e99d1f454fa0f3da8cca3d8297a747b88a933a3b2540a5d03f2d0`.

| Clock | Viewer | Source age p95 | Position / attitude p95 | Timing radius | Worst position / attitude p95 in radius |
| --- | --- | --- | --- | --- | --- |
| Probes | 1 | 241.3 ms | 0.662 m / 1.198° | 39,726 µs | 1.279 m / 2.360° |
| Probes | 2 | 319.8 ms | 0.585 m / 1.052° | 40,237 µs | 1.208 m / 2.275° |
| UTC | 1 | 280.7 ms | 0.120 m / 0.140° | 6,392 µs | 0.214 m / 0.294° |
| UTC | 2 | 280.7 ms | 0.113 m / 0.115° | 6,244 µs | 0.214 m / 0.274° |

Each run used [opposite path delays](#unequal-links-and-late-packets) with seeds 20261227 through 20261230. Both dropped 2, 7, 10 and 6 packets across the four links. The ordinary run forwarded 1,151 packets, the synchronized run 1,174. All 1,442 and 1,443 accepted local rows respectively matched fresh solo flights and exact replay. Both ordinary viewers missed Q5. Both synchronized viewers passed the short check, narrowly for viewer 2 with four bracket misses in 401 frames (0.998%). An earlier pair gave the same verdicts. A separate symmetric control with ordinary probes passed at 0.089 and 0.122 m position error p95.

The [grader](../../services/multiplayer/impairment.py) now includes the sender's timestamp discrepancy as well as the viewer's presentation error. With that stricter rule the [prior roll recording](#displayed-motion-between-frames) changes verdict. Its worst p95 attitudes reach 2.130° and 2.067°. The crossing and duplicate-packet recordings still pass. A new UTC roll on symmetric impaired paths gave 1.375° and 1.627° with zero ambiguous advances, rising to **2.931° and 3.051°** over the assumed timing intervals. All 1,757 rows matched solo controls and exact replay. This roll fails strict grading.

The [worker checks](../../services/multiplayer/test_workers.cpp) rejected incompatible clock settings in both directions. Each mode released 100 workers in 50 rooms and exercised 50 successive admissions through tick 4,212 of one active epoch. The two synchronized pilots and relay shared a single system clock. The checks cannot verify the assumed 1 ms accuracy of independent clocks. No public path or sustained motion result follows.

## Live playback and matched rolls

The [live replica](../../app/render/multiplayer/replica.gd) now selects the buffer on receipt of the active baseline. This replaces the test-only 280 ms override. The Linux loopback invitation check measured ages of 4.9–8.2 ms at that point and selected 250 ms. Both pilots received the other airplane and all 1,442 rows matched independent offline flights and exact replay. The impaired dive and crossing measured 79.7–118.4 ms and selected 280 ms. A stalled first poll can also select 280 ms. Neither choice delays local controls.

The [roll runner](../../research/multiplayer-public-beta/room_runner.gd) keeps decoded poses and their poll frame until the first stop. After flight, it presents the same poses at the same times on another Stik without the half-step correction. Both measurements use the same recorded accepted ticks, nominal delay, frame times, packet losses and timing radius. The reference sees no future packets. Only the live model determines the verdict. The [motion grader](../../services/multiplayer/impairment.py) still counts a late bracket at the nominal deadline, even when the model can interpolate at the adjusted time.

Uranio CT603 ran the two native Stiks headlessly on the pinned Linux editor. Each direction had the standard 30–70 ms delay and 2% loss. These are p95 attitude errors in degrees over 528 frames per viewer. Each pair shows the unshifted replay followed by live playback.

| Clock | Viewer | Error | Worst within timing radius | Source age p95 | Missing right brackets |
| --- | --- | --- | --- | --- | --- |
| Probes | 1 | 1.008 → 0.618 | 1.008 → 0.618 | 281.9 ms | 0% |
| Probes | 2 | 1.140 → 0.648 | 1.140 → 0.648 | 283.1 ms | 0% |
| UTC | 1 | 1.064 → 0.617 | 2.648 → 2.163 | 352.7 ms | 2.08% |
| UTC | 2 | 0.974 → 0.504 | 2.572 → 2.092 | 282.5 ms | 0% |

The ordinary run passed strict grading. The UTC run failed. Its first viewer installed the active baseline at +137 ms. The owner first saw confirmation at +290 ms. The relay received the first movement at +319 ms and queued it immediately. The viewer received it at +363 ms. That sample spanned 61 ticks and 255 ms from the baseline, beyond the interpolation guard. The model waited and then jumped ahead. Position error p95 reached 1.063 m in both versions. The timing records do not identify why the confirmation took so long. Both flights showed the full turns. All 1,753 and 1,754 local rows respectively matched independent flights and replay.

Two other short runs also missed thresholds. An earlier ordinary roll had a 200 ms gap, 1.33% missing brackets for viewer 1 and 2.071° worst p95 attitude for viewer 2. On asymmetric links with UTC, the second viewer received the first movement at +335 ms and missed 1.61% of brackets. [Regrading](../../services/multiplayer/README.md#fly-two-local-processes) located all 11 misses in the matched UTC roll and all seven in the asymmetric run before the first movement arrived. All seven misses on the earlier ordinary roll occurred after movement had started. These failures keep Q5 open.

The crossing and dive passed strict grading with ordinary probes. The crossing had 3.737 m minimum simultaneous separation, appearing as 4.917 and 6.690 m to the two pilots. The two dives reached 34.11 and 34.62 m/s before impact. The models froze within 0.7 mm of the terminal positions. All 2,882 crossing and 1,609 dive rows matched independent control runs and replay. The Stik and Extra passed 172 replica checks and 224 local flight independence checks, including reference and native replay.

## Linux export with Club manifest 3

On Uranio CT603 the [field builder](../../services/multiplayer/README.md#run-the-club-field-pack) imported a fresh private source copy and produced an embedded Linux x86-64 executable with the live playback changes and `openrc-club/3`. The [native package verifier](../../research/native-kernel/package.py) accepted all 22 reports, the mutant control and the same native manifest as the [earlier export](#linux-field-export). The private source copy had no Git commit label. All 2,868 compared scripts, scenes, shaders, project settings and extension descriptors present in that copy matched the working checkout. The copy omitted the standalone Home test and three unrelated local extension descriptors for ground vehicles, paint motion and shadow rendering.

| Artifact | SHA-256 |
| --- | --- |
| Research preparation file inventory | `eeb7923c78d7f46d21c31405f87c54bdbb8b5b1e6e266c19cf35de7ab38e24b8` |
| Linux executable, 2,312,905,832 bytes | `2255e9933d66eaf46932af217cdefaeae80f0667c91f6abd9c1011d316434da1` |
| Club manifest | `30adaf155c45f43d365dab20e9fcf61ecca4f0be8eac28a168818af3def4a12e` |
| Physical rows for each trimmed pass | `a32c871bfa9ab78ba1acfb7fe2181564a1c0d1e6e50b2726c3e796e1ec5a9ea9` |

The first runner invocation lacked the historical packet vectors in the isolated checkout and stopped before launch. Restoring the fixture allowed the wire comparisons and [two-process export test](../../research/multiplayer-public-beta/field_trial.gd) to run. Both pilots used the native kernel with a 912,960-byte client extension and quiche 0.30.2. Pilot 2 received a 16,313 ms old held snapshot. Both used the same controls with staggered starts. Peer travel was 31.47 and 35.47 m. Both restarted held, continued offline to ticks 59 and 60 respectively and returned to the lobby. Each packaged replay matched 721 rows including tick zero. The relay released both subjects. This was headless loopback with simulated focus, without signing, distribution or performance qualification.

## Loss of the owner receipt

**MP-PUB-02c.** In the earlier synchronized roll one resume reached the relay at 66 ms and the peer installed it at 137 ms. The owner first observed the ordered confirmation at 290 ms. The viewer got movement at 363 ms. That trace isolated the slow return path without identifying a particular lost packet.

The [owner copy](../plans/multiplayer/protocol.md#private-club-room) lets the owner send under the relay's assigned epoch while QUIC recovers the stream. The [native test](../../services/multiplayer/test_workers.cpp) withheld the ordered owner event for 290 ms. The relay accepted movement through tick 48, sequence 5. The owner kept its held confirmation and sent no APPLIED until ordered delivery. A queued hold then closed the epoch at tick 60, sequence 6. The first test fixture reused tick 48 with a later capture time, which correctly failed the terminal check. The corrected fixture advances the tick. Both probe modes passed the worker checks, 50 fresh rooms and 50 successive admissions apiece.

On Linux CT603, [receipt loss](../../services/multiplayer/README.md#fly-two-local-processes) used two checked headless Godot processes, opposite rolls and 50 ms per leg. Dropping one encrypted packet per owner initially left both ordered receipts on time. The fixture now cuts each owner's downlink for 8 ms from acceptance. This dropped two packets in each direction from relay to owner, with no other losses. A separate relay build omitted only the call to `copy_resumes()`. The flights used the same scripted inputs and impairment, with independent frame schedules. All times below are milliseconds since local resume.

| Probe run | Viewer | Relay accepted | Owner poll | First movement at relay | First movement at viewer | Missing start frames |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Copy disabled | 1 | 52.9 | 242.1 | 289.5 | 341.6 | 8/529 |
| Copy disabled | 2 | 53.1 | 235.1 | 286.2 | 337.9 | 7/527 |
| Copy enabled | 1 | 52.6 | 221.5 | 165.3 | 217.4 | 0/528 |
| Copy enabled | 2 | 53.0 | 220.8 | 165.5 | 217.0 | 0/528 |

The negative control failed the required early movement check. Grading its saved tracks separately showed both missed the 1% bracket limit. With copies, both viewers passed strict review, displayed the full 1.269 and 1.260 turns, and replayed the 877 local rows exactly.

A second receipt loss run used the synchronized clock. Both viewers received motion by 220 ms with zero missing brackets. The uncertainty check still raised p95 attitude errors to 2.068° and 2.356°, above 2°. Regrading the same frames found that the largest passing radii were 5,147 and 3,859 µs respectively. Viewer 2 needed 1,949 µs less uncertainty. Even eliminating the entire 1,000 µs allowance for cross-sampling would leave this run outside the limit. A separate duplicate and reordering flight with the default clock passed strict review with no initial misses and one later miss across both viewers.

Two instances of the [Linux field export](#linux-export-with-club-manifest-3) also passed on loopback with the rebuilt 921,312-byte client extension. Pilot 1 replayed 722 rows and pilot 2 replayed 721. Both continued offline and returned to the lobby.

This covers a delayed owner receipt only. Under the ordinary randomized impairment with synchronized clocks, another roll took 195 ms just to reach the relay. Viewer 1 received the first movement at 359 ms, missed 10/528 frames at departure and exceeded the position and attitude limits under uncertainty. The relay cannot supply an epoch before it receives the proposal. No change to the delay target, interpolation limits or solver was made for this test.

## Shared UTC origin

**MP-PUB-02c · 27 December 2026.** The [relay](../../services/multiplayer/room.hpp) now gives both pilots the same UTC origin while it stays within 200 µs of the raw reading. Each [worker](../../app/networking/native/club_client.hpp) measures drift between probes and records whether that origin ever changed after synchronization. When both pilots used the same unchanged origin, subtracting their times cancels the relay term. Both client clock errors, mapping errors, timestamp rounding and viewer processing delay still count. See the [protocol](../plans/multiplayer/protocol.md#private-club-room) and [grading assumptions](../../services/multiplayer/README.md#testing-asymmetric-routes).

The final Linux CT603 source runs used two headless Godot processes, native Stiks, quiche 0.30.2 and a 280 ms presentation delay. All eight local recordings matched independent controls and exact replay. Strict regrading of the saved motion gave the results below. Each column reports the worse of the two viewers independently. Age uses the source clock. Position and attitude include timing uncertainty.

| Profile | Clock | Age p95 | Missing brackets | Position p95 | Attitude p95 | Short check |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| Fast roll, 30–70 ms per leg and 2% loss | Default probes | 284.3 ms | 0/528 | 0.315 m | 2.268° | Fail |
| Same roll profile | UTC | 353.8 ms | 12/528 | 1.125 m | 1.776° | Fail |
| Roll with owner receipt loss | UTC | 282.5 ms | 0/528 | 0.217 m | 1.581° | Pass |
| Asymmetric links | UTC | 282.6 ms | 0/434 | 0.119 m | 0.149° | Pass |

**The default clock missed the attitude limit.** Viewer 1 showed the complete roll with no missing brackets. Its nominal p95 error was 0.781°. Accounting for the observed ±3,083 µs timing window raised it to 2.268°, over the 2° limit. Those frames could tolerate at most ±2,306 µs. The sender timestamp contributed 2,685 µs of the window and viewer timing contributed 398 µs. Even eliminating viewer delay would leave too much uncertainty. Investigate the sender’s offset estimate first.

**The UTC roll missed the start.** The relay accepted pilot 2’s request 225 ms after local resume. Viewer 1 installed the baseline at 266 ms and received its first movement at 374 ms. All 12 missing brackets occurred before that movement. The [owner receipt copy](#loss-of-the-owner-receipt) can only help after acceptance. Next, isolate delay on the pilot-to-relay leg and record proposal enqueue, relay receipt and acceptance separately. This trace does not identify which packet was lost.

**The shared clock result is conditional.** Both pilots used the same system clock on this host. The UTC calculation assumes each machine stays within 1 ms of UTC. In the receipt-loss run, the two workers measured maximum mapping errors of 1 and 7 µs. With the shared origin, viewer 2’s uncertainty radius was 2,906 µs and its worst p95 attitude error was 1.287°. Applying the wider allowance to those identical frames gave 5,856 µs and 2.665°. This comparison isolates the effect of the timing calculation. It does not establish smoother rendering. The [earlier UTC recording](#loss-of-the-owner-receipt) lacks shared-origin evidence and still fails strict regrading.

To reproduce, use the [source package](../../services/multiplayer/README.md#build-with-private-trust) and [two-process runner](../../services/multiplayer/README.md#fly-two-local-processes). Run `--roll --save-motion` with both `OPENRC_CLUB_CLOCK=probes` and `OPENRC_CLUB_CLOCK=utc`. With UTC, repeat using `--receipt-loss` and `--asymmetric` in place of `--roll`. Regrade each saved file with `--strict`. Finishing the flight and replaying the local logs can succeed even when motion fails.

## Recovering a resume request

**MP-PUB-02c · 27 December 2026.** On Linux CT603, two headless Godot 4.8 beta 2 pilots flew native Ugly Stiks through quiche 0.30.2. The [request-loss profile](../../services/multiplayer/README.md#fly-two-local-processes) cuts each pilot’s uplink for 8 ms from its first local resume, with fixed 50 ms legs and a 280 ms viewer delay. Both pilots roll in opposite directions. All times below are milliseconds after the sender resumed. Each run has its own frame schedule.

| Run | Viewer | Worker queued | Relay accepted | Stream matched | Viewer got movement | Missing start |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Earlier stream only | 1 | — | 180.8 | — | 335.9 | 7/528 |
| Earlier stream only | 2 | — | 283.1 | — | 438.8 | 22/528 |
| Duplicate request with counters | 1 | 2.1 | 64.2 | 169.0 | 219.5 | 0/528 |
| Duplicate request with counters | 2 | 0.8 | 63.0 | 166.3 | 217.8 | 0/528 |
| Duplicate request, repeat | 1 | 1.9 | 65.0 | 168.5 | 220.5 | 0/523 |
| Duplicate request, repeat | 2 | 1.5 | 64.1 | 168.1 | 220.5 | 0/523 |

Both duplicate-request runs passed strict regrading. The slower viewer in the repeat had a source age p95 of 282.9 ms. Across the repeat, the worse p95 position and attitude including timing uncertainty were 0.203 m and 1.518°. The earlier control used the original probe schedule. The [relay match](../plans/multiplayer/protocol.md#private-club-room) establishes that the duplicate enabled each early acceptance. The before and after frame counts alone cannot isolate that effect.

**Why repeat the application request?** A discarded prototype sent the protected QUIC packet inside a second datagram. In one repeat it recovered only one pilot’s request early. More importantly, in a separate instrumented flight the bridge dropped one 116-byte packet per sender and quiche reported zero lost packets. Both congestion windows stayed at 12,000 bytes. With that mechanism disabled, the same cut dropped one 116-byte packet per sender, each recorded one loss and one retransmission, and both windows fell to 8,400 bytes. Reinjecting packets hid real loss from the sender.

With the [current worker](../../app/networking/native/club_client.hpp) repeating the 76-byte RESUME instead, the bridge dropped two packets on pilot 1’s uplink and one on pilot 2’s. The clients recorded two and one losses respectively, one retransmission each and 8,400-byte windows. Counters sampled on enqueue and 700 ms later showed 23 and 42 more packets sent and 1,531 and 1,717 additional acknowledged bytes, respectively. These were temporary diagnostic builds. Traffic totals include probes, acknowledgments and movement. They establish no bandwidth or congestion guarantee on an outside route.

**Clock cost.** The [scheduled probe test](../../shared/multiplayer/test_club.cpp) used the same 128 seeds with the clock from `5be55f1fe` and the new schedule. It permits one outstanding exchange, with independent uniform 30–70 ms legs. Each 90-second path contributes one reading per second from seconds 15 through 89. Across 9,600 readings, absolute offset error fell from 2.0 to 0.5 ms at p95 and from 4.5 to 1.5 ms at worst. Probe count grew from 15,232 to 42,368. The new filter expires samples after 32 seconds and keeps the 1 ms/s slew limit. The extra samples cannot resolve a persistent difference between outward and return delay.

**Relay queue safety.** A full 16-receipt queue exposed a second problem. Committing a new epoch before the owner’s acceptance could be queued meant that removing the rejected owner referenced an epoch the other pilot had never seen. The [relay](../../services/multiplayer/room.hpp) now stages a change until it can queue the receipt. A disposable copy skips a full queue. The [worker tests](../../services/multiplayer/test_workers.cpp) filled that queue with peer receipts. They verified that an ordered failure removed only the owner at its old epoch and that a skipped copy allowed ordered acceptance once a receipt drained. They also covered wrong identities, a partial frame, a conflicting stream proposal and premature APPLIED.

After the queue change, forced request loss with ordinary probes and forced receipt loss with synchronized clocks both passed strict review with zero missing brackets. The worst source age p95 was 283.2 ms across both runs. The worst position and attitude p95 including uncertainty were 0.235 m and 1.789°. The synchronized clients shared one host. These runs preceded the viewer probes below.

**Motion failures before viewer probes.** In a randomized `--roll` flight at 30–70 ms and 2% loss per leg, the relay accepted the request for viewer 2 at 66.0 ms and queued movement at 185.0 ms. The viewer installed the active baseline at 343.5 ms and received its first usable movement at 348.9 ms. It missed 9/528 start frames. Source age p95 reached 352.6 ms. The trace isolates a late baseline at the viewer without identifying a lost packet. In `--duplicates`, viewer 1 missed four frames at departure and twelve later, or 3.69% of 434. Viewer 2 missed two later frames. Both flights matched the offline controls and exact local replay for both pilots. Both failed strict motion review. These flights motivated the separate viewer check below.

## Viewer baseline loss

The [baseline-loss diagnostic](../../services/multiplayer/README.md#fly-two-local-processes) repeats the roll with 50 ms legs. On each acceptance it drops 8 ms of traffic from the relay to the other pilot. The owner’s return path stays open. Before adding [viewer probes](../plans/multiplayer/protocol.md#private-club-room), the bridge dropped two packets to viewer 1 and one to viewer 2. Viewer 1 installed the active baseline at 315.1 ms and accepted movement at 363.0 ms. It missed 11/523 start frames. Source age p95 was 354.3 ms and position error p95 reached 1.063 m under timing uncertainty. Viewer 2 installed at 235.1 ms and received movement at 258.4 ms with zero misses in 522 frames. Both pilots replayed all 878 rows exactly.

With viewer probes, the bridge dropped one packet on each downlink and none on the uplinks. The viewers installed at 218.3 and 219.0 ms and received movement at 257.6 and 259.3 ms, respectively. Both had zero misses in 525 frames. The worse p95 values were 282.9 ms for source age, 0.129 m for position and 0.876° for attitude including timing uncertainty. Both replays matched 878 rows and strict review passed. The two flights used the same 8 ms interruption but lost different numbers of packets. This comparison establishes a passing short run under that profile. It cannot predict a recovery time on a different path.

The next randomized roll passed strict review. Viewer 1 saw 1.269 turns and viewer 2 saw 1.260, matching both accepted rotations. Neither missed a bracket across 522 and 523 frames respectively. Across both viewers the highest p95 values were 283.2 ms source age, 0.241 m position and 1.878° attitude including uncertainty. Both recorded 878 rows. Changing the traffic changes which packets experience delay or loss in the seeded bridge, so a repeat cannot establish that viewer probes caused this result.

In the duplicate and reordering repeat, the bridge delivered 302 extra copies and recorded 421 reordered originals across four links. The viewers missed zero brackets in 433 and 434 frames. Worst p95 age, position and attitude were 283.0 ms, 0.110 m and 0.396° respectively. Strict review passed. The earlier late gaps remain relevant because the extra QUIC probes end within 40 ms of the resume and cannot repair later loss.

**Regression checks.** The default-probe [transport check](../../services/multiplayer/README.md#build-with-private-trust) passed 7,922 frame and clock checks, 209 invitation checks, the loopback and peer-isolation cases, 50 rooms with 100 client workers, and 50 successive admissions through tick 4,212. This includes the queue, duplicate and viewer probe tests. The synchronized worker run passed before the viewer probe change. The [Python checks](../../services/multiplayer/test_impairment.py) and both packaging test modules passed 86 tests.

The [Linux field export](#linux-export-with-club-manifest-3) passed another two-process loopback flight with the rebuilt relay and 921,504-byte extension. Peer travel was 31.35 and 35.34 m. Both pilots restarted held, continued offline through tick 59 and returned to the lobby. Packaged replay matched 721 and 722 rows respectively. This check used the same isolated game executable and native kernel as the earlier field test.

## Repeated flights in one room

**MP-PUB-02c.** On Uranio CT603, two headless Godot 4.8 beta 2 source clients flew native Ugly Stiks on Linux using the isolated game and kernel based on `5be55f1fe`. Each row used a fresh quiche 0.30.2 room with [three passes](../../services/multiplayer/README.md#fly-two-local-processes), 30–70 ms simulated delay and 2% random loss on each leg. The clients kept the same workers and clock estimates through two held restarts. The relay saw active epochs 2, 4 and 6. The full circuit command also ran the transport and worker checks.

Each line shows the worst value across both viewers and all three passes, after strict regrading of the saved series. Age uses the worse clock and sample reading. Misses count missing right brackets. Position and attitude include timing uncertainty. The radius is the largest uncertainty used. Active time excludes the pauses between flights.

| Maneuver | Span (s) | Active seconds, pilots 1 / 2 | Age p95 (ms) | Misses | Position p95 (m) | Attitude p95 (°) | Radius (ms) | Motion verdict |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Taxi | 22.40 | 16.45 / 16.51 | 283.3 | 0.50% | 0.035 | 0.033 | 2.287 | Pass |
| Slow landing | 31.90 | 26.42 / 26.42 | 285.0 | 0 | 0.155 | 0.194 | 3.601 | Pass |
| Close crossing | 20.94 | 17.85 / 18.01 | 283.8 | 0 | 0.147 | 0.437 | 2.275 | Pass |
| Inverted roll | 16.70 | 10.89 / 10.95 | 283.3 | 0 | 0.184 | 1.401 | 2.707 | Pass |
| Dive and crash | 17.99 | 10.46 / 9.54 | 365.7 | 1.78% | 1.250 | 0.452 | 3.858 | **Fail** |
| Runway circuit | 90.00 | 83.88 / 84.01 | 283.6 | 0.28% | 0.213 | 0.239 | 4.248 | Pass |

All 36 recordings matched independently flown controls and physical rows and replayed exactly. Each offline pilot had to reset between passes because tick zero retains the previous raw input. During a dive, the impact guard can stop the aircraft on the next input poll without accepting another tick. The offline comparison requires a paused crash at the same tick. The pilots crashed at ticks 845 and 762 on all three passes. Both viewers saw the complete rotations on every inverted roll.

Viewer 2 missed nine of 507 brackets on the first dive, all before its first movement. It showed stale motion for 1.18% of active time. The other five series had zero stale time. The relay received movement 2 at +179.3 ms but first queued movement 5 at +317.3 ms, just after receiving the viewer’s acknowledgment of the resume. The viewer installed the resume at +97.9 ms and received movement at +350.4 ms. This trace lacks the initial admission receipt time. The two later dives passed. Viewer 1 on roll 3 had the largest attitude error p95 across the six series. No series reached the hour required by Q5.

## Admission receipt loss

The [admission-loss test](../../services/multiplayer/README.md#fly-two-local-processes) isolated one possible cause of the late dive start. The pilots flew opposite rolls with 50 ms legs. The bridge dropped two packets on pilot 2’s uplink during the 8 ms window beginning 50 ms after its admission. No other path lost packets. The relay must receive APPLIED for that pilot’s initial held state before sending movement. Installing a peer’s later resume cannot clear that gate.

The client now asks QUIC for up to three acknowledgments after sending APPLIED for a READY state. It uses the [same timing](../plans/multiplayer/protocol.md#private-club-room) as the relay’s viewer probes. Both rows show viewer 2, in milliseconds relative to pilot 1’s resume.

| Client | Admission sent | Admission receipt at relay | First movement at relay | First queued | First received | Missed brackets |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Before | −52.2 | 260.3 | 157.3 | 260.3 | 312.0 | 4 / 528 |
| With probes | −57.8 | 160.3 | 155.9 | 160.3 | 212.2 | 0 / 528 |

The first forwarded sequence changed from 4 to 2. The earlier run missed the 280 ms playback deadline but stayed below the 1% bracket limit. Both runs passed strict regrading and replayed exactly. With probes, viewer 1 also missed zero brackets. Across both viewers the largest p95 values were 282.8 ms for source age, 0.083 m for position and 0.646° for attitude including timing uncertainty. The fixed interruption demonstrates a possible delay and recovery mechanism. It cannot identify the packets lost during the randomized dive.

The rebuilt client repeated three dives under randomized impairment. Viewer 2’s admission receipt reached the relay at +38.5 ms and movement 2 reached the viewer at +241.2 ms. Both viewers had zero misses and zero stale time on every pass. The highest p95 values were 283.0 ms age, 0.227 m position and 0.328° attitude with a maximum uncertainty radius of 2.090 ms. The six replay digests matched the corresponding earlier dives, including the failed motion pass. That isolates the failure to the remote view. The interruption and the randomized repeat used different packet schedules.

**Regression checks.** The default probe build and the synchronized UTC [transport check](../../services/multiplayer/README.md#build-with-private-trust) each passed 7,926 frame and clock checks, 209 invitation checks, the loopback and isolation cases, and 50 rooms with 100 client workers. The UTC run also passed 50 successive admissions with the other pilot active through tick 4,212. All 89 Python tests for impairment and packaging passed.

The [Linux field export](#linux-export-with-club-manifest-3) passed a two-process headless loopback repeat using the rebuilt relay and 921,504-byte client extension. The first staging attempt ran outside the export checkout and stopped during template discovery. Running from the original export checkout verified the templates and loaded the same executable. Pilots 1 and 2 saw 31.45 and 35.54 m of peer travel, restarted held, continued offline to tick 59 and returned to the lobby. Packaged replay matched 721 and 722 rows. The relay released both subjects.

## Standalone preview and release review

**MP-PUB-02b/c · 27 December 2026.** The smallest playable candidate is a [separate Club build](../../services/multiplayer/README.md#prepare-a-standalone-club-preview). It contains a two-pilot lobby, Club field, the stock Ugly Stik and an optional Linux relay. The [player guide](../../services/multiplayer/PLAY.md) covers hosting and joining. Launching the ordinary simulator still uses the normal offline startup scene. The [desktop integration](#windows-and-apple-silicon-release-integration) uses the same lobby and relay.

| Target | Current scope | Before publishing |
| --- | --- | --- |
| Linux x86-64 | Host and join. The private export uses the native kernel. The host needs OpenSSL 3. | Build on the selected release revision, check runtime library compatibility, verify native receipts and package inventory, and test the launcher on a fresh machine. |
| Apple Silicon | Join from Home with a client beside the signed app. Intel Macs fly offline. | Run the ZIP check on the release revision and test a downloaded copy in Finder. |
| Windows x86-64 | Join through the native Windows client. A private template flew with Linux. | Qualify the MSVC Rust build, portable ZIP and installed copy with the packaged native kernel. |
| Ordinary release | All three exports pin the optional client files inside the pack. Only Linux hosts. | Run all release checks on the selected revision, review dependency notices and repeat the cross-machine session using the final ZIP. |

**Machine check.** The Linux development VM, Uranio’s Linux GPU guest and Ángela were reachable. DEVIL had no `F:` drive or pool coordinator configuration. The subsequent Windows trial used a local queue reservation and an owner-approved temporary directory on `D:`. Primis’s hypervisor answered and its test container was stopped. The owner’s Mac was left alone. Direct UDP checks from the development VM to the ordinary private addresses on Uranio and Ángela received no replies. A UDP echo over the existing private VPN to Ángela returned in about 23 ms. No router, firewall or public service was changed.

**Regression checks.** On Uranio, 7,926 frame and clock checks, 228 invitation checks, the transport suite, 50 rooms with 100 workers and 50 successive admissions through tick 4,212 passed. The [launcher tests](../../services/multiplayer/test_launcher.py) exercise explicit arguments, stale environment variables, failed credential generation, failed binding and host termination. All 94 launcher, packaging and impairment tests passed together, including the Linux archive and Home launcher.

### Exported flights on two machines

The Linux development VM hosted one private room and ran a native x86-64 client. Ángela ran an arm64 client with the GDScript reference solver. The [exported flight check](../../research/multiplayer-public-beta/field_trial.gd) drove both Godot 4.8 beta 2 release templates headlessly with simulated keyboard focus. Each client used its own invitation. QUIC ran over the existing point-to-point VPN. SSH started the remote process and transferred the guest invitation. It carried no game packets.

Each pilot joined the lobby, waited at tick zero for the other pilot, resumed with P, flew three seconds, paused, restarted held, left, resumed offline and returned to the lobby. The second pilot launched 650 ms later. Travel measures the other model's displacement while its mesh was visible in the scene tree. The separate rendered run below checks actual pixels.

| First pilot | Second pilot | Held snapshot age on join | Travel seen on Linux | Travel seen on Mac | Linux exact replay |
| --- | --- | ---: | ---: | ---: | ---: |
| Linux | Mac | 22.946 s | 31.12 m | 35.83 m | 721 rows |
| Mac | Linux | 28.385 s | 35.29 m | 31.15 m | 721 rows |
| Mac, rebuilt HUD | Linux, rebuilt HUD | 25.078 s | 35.46 m | 30.87 m | 721 rows |

The held ages include deliberate delays between starts. They cannot measure admission latency. The relay admitted six distinct subjects and released all six. Both clients generated the [version 3 Club manifest](#linux-export-with-club-manifest-3) despite different local world identities. All three Linux replays produced physical digest `a32c871bfa9ab78ba1acfb7fe2181564a1c0d1e6e50b2726c3e796e1ec5a9ea9`. The Mac pack has no packaged replay assertion. Stopping the host removed the private room directory. The transferred invitation copies were removed separately.

These private builds reused the earlier Linux field export and a Mac checkout based on `5be55f1fe` with the multiplayer changes. They do not represent a clean build of one release revision. The first two flights used the [earlier Linux executable](#linux-export-with-club-manifest-3) and Mac PCK `964a9fce12e1fa8c1f6e9abbd2ec9f4269a7a96e11f02c0916b25109dcbbe2a8`. The final pair used the following SHA-256 identities. Both staged directories passed the inventory check for 97 dependency files and contained no invitations or recordings before play.

| Artifact | SHA-256 |
| --- | --- |
| Linux executable | `78da4eda7094ea430a1c9b9a0430fdc8c8525c6501a5fa6789041fb373d4b15f` |
| Linux client extension | `0df21e13fa1d27a819f7f91dd07d88971a6ac5522b90e3dfdbd92687cc2a5872` |
| Linux relay | `8a01efd284087272c06c94f0a99e3461ec5d2d4e7c90ab35d11f3876072114b4` |
| Apple Silicon PCK | `b8b6b620549f575345f7f6e14554bbaab7b4929c6d2dfc0cb489f5e9db48c02c` |
| Apple Silicon client extension | `5f0992def009abea004a6df8e6df27689b3c1dd093d05094aa6dbbfaadd5a713` |

**Rendered source check.** On Uranio's RTX 3060 Ti the first hardware [room capture](../../services/multiplayer/README.md#fly-two-local-processes) showed two airplanes and a clipped banner over the instruments. A centered container now owns the banner. The repeat at 1920×1080 on Vulkan Forward+ through Xwayland showed both aircraft and the full banner clear of the instruments. The rendered pilot received 59 movements and its headless partner received 63. Both native recordings replayed exactly and matched independent offline controls for all 721 rows each. The [readiness test](../../app/tests/test_mp_readiness.gd) passed 119 checks including online and offline layout after resizing. This was a local two-process run. It cannot establish frame budgets or human control quality.

### Experimental Linux release integration

**MP-PUB-02b · 27 December 2026.** Include [two invited pilots](../../services/multiplayer/PLAY.md) as **Multiplayer (Experimental)** in the next Linux x86-64 ZIP. The [exporter](../../app/export.sh) stages the relay, client, instructions and notices under `experimental-club/`. The [package check](../../services/multiplayer/check_release.py) compares the archived files against the build and refuses extra files, including room credentials. The release job uses the existing Linux native kernel and the pinned QUIC source build. Invitations supply credentials and an endpoint only. The client loads executable code from the installation.

On Uranio, a private export using the ordinary startup scene and pinned release template returned to Home with the client installed and also passed with the optional directory absent. The first installed run exited zero but failed the checked runner because deferred keyboard focus targeted a detached Home. Guarding focus in [Home](../../app/ui/home.gd) fixed the immediate lobby transition. Both checks passed on executable `4e6b892cb35370137d2be7af87c16b8d3126bd64b274c486c24cef9ef09ec385`. The [offline Home test](../../app/tests/test_mp_home.gd) passed 20 checks in the current checkout.

The optional directory contained 107 files, 6,515,076 bytes before compression and 2,082,231 bytes in a separate level-nine test ZIP. The previous v0.7.2 Linux archive had 774,348,475 bytes of headroom under the 2 GiB limit. The ABI reader initially rejected GNU readelf's bare zero alignment for the Rust library. The updated reader accepts that spelling and keeps the permission checks. All three binaries passed the inventory and all 19 ELF tests passed. The CI selection suite passed 41 tests.

The private Home export reused the earlier research project with the updated multiplayer files. The three cross-machine flights above used the separate lobby builds. Neither exercise substitutes for the full desktop release workflow or acceptance on the tagged build. Public matchmaking remains outside this experiment.

**Before promoting the experiment.** Complete the sustained network and motion checks, rendered performance comparisons and a two-person playtest with physical controls. Both Stiks currently share the same appearance. Check that pilots can identify their own model throughout a crossing and landing.

### Windows and Apple Silicon release integration

**MP-PUB-02b · 27 December 2026.** The [desktop packages](../../services/multiplayer/README.md#experimental-desktop-packages) use the normal executable and a removable `experimental-club/` directory. Each pack contains the hashes of its extension descriptor, native client and QUIC library. Offline Home passed 40 checks across the three file layouts, including missing and changed files. Uranio’s Linux release template passed both offline and installed checks again after pinning.

On Ángela, the Apple Silicon release template with the ordinary startup PCK and the client beside the app opened the lobby and returned to Home. Both library signatures verified. The transferred client passed the Mac inventory, architecture and dependency receipt checks. Rebuilding with the Windows portability changes passed the lobby check again, 228 invitation assertions and the worker test with 50 rooms and 100 workers. This test did not include a full signed bundle, Finder installation or quarantine handling.

On DEVIL the [invitation checks](../../shared/multiplayer/test_invitation.cpp) passed 219 assertions. MinGW's filesystem helpers could not create test links on this machine. The test now uses Win32 for those operations and avoids cyclic directory links. The [native loopback](../../shared/multiplayer/test_windows.cpp) passed mutual TLS, control stream, movement datagram, close and wrong-pin checks. Both DLLs loaded and passed the import audit.

A private Windows x86-64 release template joined the Linux host through the paired VPN. Windows used the GDScript reference solver and Linux used the native kernel. The initial held snapshot was 25.161 seconds old after staggered launches. Both clients matched Club manifest 3 and completed at least 720 ticks. Windows saw the Linux Stik move 35.83 m and Linux saw the Windows Stik move 31.16 m. Both paused, restarted held, left, resumed offline to tick 60 and returned to the lobby. Linux replayed 721 rows exactly. The relay released both seats.

The Windows checks used a smaller test pack assembled from the private field export and matching local assets. The Home fixture added the ordinary exported scripts and Windows library hashes. The checked runner caught a missing scenery texture despite a success marker. After restoring the texture, Home → lobby → Home passed cleanly. DEVIL used MinGW 15.2 and Rust 1.100.1 GNU. The GNU dependency inventory lacked a notice for a GNU-only import crate. That build is for local testing only. The MSVC target dependency inventory collected 105 files. The official MSVC Rust DLL build, Windows installer and tagged release checks still need CI. All flights in this section were short, automated and headless.

**Desktop regression run.** The final local run passed 106 multiplayer tooling tests, 41 CI policy tests, 168 release tests, 11 Windows installer tests and 50 export identity tests. The [controller readiness fixture](../../app/tests/test_mp_readiness.gd) passed 119 checks. These counts cover automated checks only. No complete tag workflow or physical transmitter test was run.

## Four-pilot rehearsal

**MP-PUB-03 · 27 December 2026.** The [four-pilot check](../../services/multiplayer/README.md#fly-four-local-processes) passed with four Linux native flights on Uranio CT603. An initial test with 450 ms between starts left one observer waiting. The checked run uses 900 ms separation and a deadline with per-subject diagnostics. The [native checks](../../services/multiplayer/test_workers.cpp) exercise all 12 directions, independent backlogs, simultaneous admission, removal during installation and a returning pilot with a new identity.

A second run used two computers on a private VPN. The Linux development VM hosted the room and flew one native client. An M1 MacBook Air ran three GDScript reference flights. All four clients joined through the lobby, observed three distinct numbered aircraft move more than five metres and hold, then resumed locally after leaving. Subject 4 left first. Each remaining client kept its other two peers. Both this setup and Linux loopback passed a second flight with the same invitation. Subject 4 returned as subject 5, flew 360 ticks and paused. Each remaining pilot kept the same two surviving replicas and observed the replacement fly, hold and leave. The relay recorded five releases.

The final Linux run checked all five admissions and releases. When several pilots close in the same poll, the relay skips notification to already closed sockets. This eliminated a spurious queue warning on simultaneous exits. A separate test filled two viewers’ receipt queues. The other viewer received the hold followed by both removals. The transport checks passed 50 fresh rooms and 50 successive admissions while one pilot kept flying through tick 4,200.

The paired Linux regression also passed with 720 and 722 accepted ticks and exact replay on both clients. The four-seat [Windows transport fixture](../../shared/multiplayer/test_windows.cpp) passed against the Linux QUIC library. The Windows release build runs this fixture against its DLL. The local regression run passed 107 multiplayer tooling tests, 41 CI policy tests, 168 release tests, 11 installer tests, 174 replica checks, 119 readiness checks and 40 offline Home checks.

These were automated headless flights with simulated keyboard focus. The earlier Windows and rendered checks cover two pilots. Windows participation in a four-pilot room, four separate computers, sustained flight, physical controls and the final release archives remain unverified. Keep the feature experimental.

## Remaining gates

- **00b/00c** still need independent builds, target desktop and server package verification, review of release notices, distribution of rotated trust, two independent routes and an approved host. No external flight endpoint was tested.
- **01/Q1/Q3** need longer real flights with repeated reconnects, live coverage of the second airplane when admitted and the new control and rejoin checks on other platforms. The old LAN sequence and context rules differ from the public trial.
- **01/Q5/Q7** have [three-pass checks](#repeated-flights-in-one-room) for each requested maneuver. Late starts, longer gaps and unequal links have missed motion targets. Model rotation limits, longer impaired sessions, independent clocks, pilot review and matched performance comparisons remain open. No seat count has qualified.
- **02b/Q2/Q4** need direct LAN sessions between exported clients, the final packaged builds, real controllers and rendered Home flows. The 50 Home cycles cover the Linux source trial. The [expanded cancellation and save tests](#cancelling-admission-and-recovering-a-recording) ran separately. Repeat those on the target exports, including controls and focus during failed writes. There is no public endpoint or Quick Fly menu.
- **02c/Q4/Q5** require a 30-minute direct LAN run with two exported clients on distinct machines, then 60 minutes per candidate cap across at least two outside networks after route approval. Run the target motion impairment for 60 minutes per cap and score the worst pilot and maneuver. The [qualification cards](../plans/multiplayer/qualification.md#qualification-cards) give the join and motion thresholds.
