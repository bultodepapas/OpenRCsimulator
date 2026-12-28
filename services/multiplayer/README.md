# MP-PUB-00b/02/03 · QUIC flight trials

For a built copy, start with [Play Club with friends](PLAY.md). Choose **Multiplayer (Experimental)** on Home in the [desktop releases](#experimental-desktop-packages). The [standalone preview](#prepare-a-standalone-club-preview) opens the Club lobby directly.

Run [the transport check](test_echo.sh) from the repository root. It needs Bash, Python 3.11+, curl, tar, realpath and a C++17 compiler. On Linux x86_64 use GNU coreutils, g++ and the OpenSSL 3 CLI. On Apple Silicon use the Apple command line tools, shasum and the system LibreSSL CLI. The first form downloads a [Homebrew binary package](https://formulae.brew.sh/formula/cloudflare-quiche) of about 117 MiB on Linux or 50 MiB on macOS. For an offline run, pass a local copy of the corresponding archive.

```sh
services/multiplayer/test_echo.sh
services/multiplayer/test_echo.sh /path/to/quiche.tar.gz
services/multiplayer/test_echo.sh --client /path/to/quiche.tar.gz
```

These binary package routes verify the archive SHA-256 before extraction. The standalone `--transport` route also runs the room, invitation, clock, socket and worker checks without Godot. Each run creates a private temporary directory under `tmp/` and removes its generated keys, certificates, test packets and executables on exit. Nothing is installed into the system or Godot.

The optional `--client` step on Linux x86_64 and macOS arm64 needs the imported app, pinned editor and a template-release godot-cpp archive. If a matching [native build](../../research/native-kernel/README.md) is already present under `tmp/native-kernel/godot-cpp/`, reuse it. Otherwise run the [bindings build](build_bindings.py) once on a [build host](../../docs/tools/test-hosts.md).

```sh
python3 services/multiplayer/build_bindings.py
```

This uses Git and Python with venv support to fetch the [locked](../../research/native-kernel/toolchain-lock.json) SCons and godot-cpp into `tmp/mp-bindings/`. It builds only the bindings. The test prefers that archive, checks the binding revision and builds a temporary [GDExtension](../../app/networking/native/pose_codec.cpp). The checked runner starts [the client trial](../../research/multiplayer-public-beta/client_trial.gd). The extension links quiche and the same pose codec as the executable. It opens no sockets. For a [Mac research copy](../../docs/tools/macos-m1.md), set `OPENRC_GODOT` to the pinned executable and `OPENRC_MP_APP` to the imported copy’s absolute app directory for all Godot trials. Keep the repository’s research directory accessible beside the app.

## Build with private trust

For MP-PUB-00b use the [source adapter](../../shared/multiplayer/quiche/src/lib.rs) on a native [build host](../../docs/tools/test-hosts.md). It uses the same quiche version, C API and transport. Only configuration creation changes. The source build starts with an empty certificate store. Each endpoint loads the explicit room CA and retains the existing peer checks. The echo sets a known issuer through `SSL_CERT_FILE` for the control connection. Stock quiche must accept it and the adapter must reject it when configured with an unrelated CA. Normal source launches leave the process certificate environment alone.

Use Python 3.11+, Rust and Cargo 1.100.1 with rustfmt for the generated bindings, CMake 3.31.10, Perl, Make, libclang, and the platform compilers above. The [toolchain file](../../shared/multiplayer/quiche/rust-toolchain.toml) selects Rust with rustup. Use the Apple command line tools on macOS, or install Clang, matching libclang development files including the Clang resource headers, binutils and patchelf 0.18.0 on Linux. The upstream build script supplies its own ELF library name. The builder checks it, assigns the extended ABI its own name and verifies it with `readelf`. A standalone libclang shared object can lack the include path needed for `stddef.h`. Run these commands in an isolated Python environment with a trusted Cargo cache.

```sh
python3 -m pip install --only-binary=:all: --require-hashes -r services/multiplayer/requirements-quiche.txt
python3 -B services/multiplayer/test_build_quiche.py
python3 services/multiplayer/build_quiche.py tmp/club-quic
services/multiplayer/test_echo.sh --source tmp/club-quic --transport
```

The [builder](build_quiche.py) requires a new output directory. It fetches the [locked archives](../../shared/multiplayer/quiche/Cargo.lock), builds offline, checks source archive hashes and the C header, and collects the Cargo and Rust notices. Use `--offline` after the first fetch. Compare complete packages from separate output directories with `diff -qr`. The build receipt identifies the target, source inputs, tools and all output files. Staging checks these against local source and package bytes. A matching receipt cannot authenticate an outside download. Keep the full package for notice review. Never accept libraries from a pilot or invitation.

Supply `--source PACKAGE` before a trial mode and omit its trailing archive argument. With the pinned editor, templates and bindings, try the [release template check](test_template.sh) without importing the simulator.

```sh
python3 services/multiplayer/build_bindings.py
services/multiplayer/test_echo.sh --source tmp/club-quic --template
```

This exports a [minimal test scene](../../research/multiplayer-public-beta/template_trial.gd) to a PCK. The verified platform release template first runs without the extension. It then loads a relocated client, connects to a real localhost relay and waits for the held start acknowledgment. Fresh launches must refuse a wrong CA, expired certificate, wrong purpose and wrong name even with the correct leaf pin. The temporary executable and PCK stay together because the pinned release template disables command-line pack overrides. Full simulator export, signing, notice review, update delivery and other desktop targets remain separate gates.

## Run the Club field pack

Use a [build host](../../docs/tools/test-hosts.md) with space for a new app copy, imports and two copies of the export. Keep the checkout fixed. On Linux, first prepare the [verified native package](../../research/native-kernel/README.md) with matching sources, library, diagnostics and editor. The [pack builder](build_field.py) makes an [isolated research project](../../tools/graphics/prepare_research.py) with a separate settings name. It replaces only that copy’s starting scene with the [Club launcher](../../research/multiplayer-public-beta/field_trial.gd), then imports and exports with the desktop preset. Use the source package, editor, bindings and templates from the previous section.

On Linux x86-64, run the following in a private checkout with the installed kernel and its verification reports. The preparation step writes the local kernel manifest. Keep the resulting `linux/` directory intact.

```sh
python3 research/native-kernel/package.py prepare
python3 services/multiplayer/build_field.py tmp/club-field
services/multiplayer/test_echo.sh --source tmp/club-quic --pack tmp/club-field/linux/field.x86_64 --room
```

On Apple Silicon, use the reference backend with the standalone release template.

```sh
python3 services/multiplayer/build_field.py tmp/club-field
services/multiplayer/test_echo.sh --source tmp/club-quic --pack tmp/club-field/field.pck --room
```

Use only locally built, trusted exports. Both forms contain executable game code. The test runs two release-template processes on loopback and supplies a different invitation to each. It drives the real lobby, checks a held start, staggers keyboard resumes, checks visible model movement, restarts, leaves, continues offline and returns to the lobby. The monitor is headless and simulates keyboard focus. The visible launcher keeps the normal focus and device checks.

- For two windows on a display host, use `--fly` in place of `--room`. Join the first pilot before the second window opens. Losing focus pauses the local model.
- For separate machines, start the [private relay](#invite-up-to-four-pilots-on-one-lan) and use `--online` or `--join /private/pilot1` on each host with its own invitation. Use the lobby to choose the start and controls. For an automated pair, substitute `--pilot-check /private/pilot1 1` and `--pilot-check /private/pilot2 2` in admission order. Leave off the source editor’s extra start flags.
- The runner removes the temporary runtime on exit. The isolated source copy and field pack remain at the destination. The Linux test checks the executable, pinned template, descriptor and library before launch. The native loader checks the embedded manifest. Each pilot records the first pass, leaves the field and checks every row in a native replay tied to the executable hash. These checks establish local consistency. They cannot authenticate a downloaded binary.
- The Mac PCK lacks a verified bundle identity. Use the [source check](#fly-two-local-processes) for Mac replays and independent offline stick comparisons on either platform.

## Experimental desktop packages

The [desktop exporter](../../app/export.sh) builds the locked QUIC adapter and runs the protocol and native worker checks. It stages the optional files beside the existing Linux executable. After installing the [build prerequisites](#build-with-private-trust), a developer with the matching native kernel and godot-cpp checkout can stage the same files in a fresh directory.

```sh
services/multiplayer/test_echo.sh --source tmp/club-quic --release-linux /path/to/linux/experimental-club
```

The [Home integration](../../app/networking/club_package.gd) reads only file presence on startup. A missing descriptor, extension or QUIC library hides the action. Choosing the action verifies the descriptor and both libraries against the hashes in the game pack before loading the native client. Only **Join field** connects. The installed game keeps its temporary invitation copy in the player's data directory. Closing the game and removing the optional folder disables the experiment.

The Linux release checks start the real headless executable with an isolated profile before and after staging. They require a usable offline Home without loading the extension at startup, then open the installed lobby and return to Home. The host launcher and player instructions are under `experimental-club/`. The experiment supports private invitations only. The Windows ZIP and installer and the universal Mac ZIP include the client. Mac multiplayer requires Apple Silicon. Only Linux hosts rooms.

Build the clients on the same clean commit as the exporter. On Windows x86-64, after the pinned NK-4 MinGW build, use [build_windows.py](build_windows.py) with Rust 1.100.1 MSVC x64, Visual Studio C++ tools, libclang, NASM, Perl, the pinned CMake wheel and Git for Windows. On Apple Silicon use [build_bindings.py](build_bindings.py), the [source QUIC build](#build-with-private-trust) and `test_echo.sh --source tmp/club-quic --release-macos tmp/club-macos/experimental-club` after creating the parent directory. The [Windows job](../../.github/workflows/ci.yml) and [Mac job](../../.github/workflows/native-macos.yml) show the exact steps, including [sealing the file list](desktop_package.py). Transfer those outputs to `tmp/club-windows/experimental-club` and `tmp/club-macos/experimental-club` on the Linux export host. The exporter checks both inventories before embedding hashes. Tag publication requires both Windows and Mac package checks.

## Prepare a standalone Club preview

Run one command after [building the field](#run-the-club-field-pack) on the matching host.

```sh
# Linux x86-64
services/multiplayer/test_echo.sh --source tmp/club-quic --pack tmp/club-field/linux/field.x86_64 --bundle
# macOS arm64
services/multiplayer/test_echo.sh --source tmp/club-quic --pack tmp/club-field/field.pck --bundle
```

The builder prints a fresh `tmp/club-build.XXXXXXXX/Club` directory. Keep it writable. The client makes private credential snapshots there during play. The package contains the staged field, native client, source-built QUIC library, notices, [player instructions](PLAY.md) and [launcher](openrc-club). Linux also includes the relay and invitation issuer. The builder keeps its test credentials outside that directory. Never distribute a playtested directory containing local recordings or credentials. Always stage a fresh build.

The launcher requires Bash. Only the Linux host needs the OpenSSL 3 command-line tools. It prints four individual invitation paths, keeps room credentials in a temporary private directory under the host’s home and removes it when hosting ends normally or on Ctrl+C. A forced machine shutdown can leave the directory behind. Transferred copies are the receiving pilot’s responsibility. Verify the release of each occupied seat in the relay log before stopping a diagnostic run.

For an automated check, use the [separate pilot procedure](#automated-flight-on-separate-pilot-machines) with the exported field. In a retained build the equivalent command is below. Start pilot 1 first and wait for the host’s admission message before starting pilot 2. Set `OPENRC_CLUB_VPN_PEER` to the agreed relay address on both clients only for the [paired VPN option](PLAY.md#optional-private-vpn). Keep the checked runner in the source checkout. This test simulates keyboard focus.

```sh
pilot=1
export OPENRC_MP_INVITATION=/private/path/to/pilot1
python3 tools/godot/run_checked.py --timeout 360 --label "club-export-$pilot" \
  --require-text "MP-PUB field pilot=$pilot " --require-text "MP-PUB field return ok=true pilot=$pilot" \
  -- "$CLUB/godot" --headless --audio-driver Dummy -- "--pilot=$pilot" --check
```

On Linux require `MP-PUB packaged replay pilot=` for that pilot as well. The Apple Silicon client uses the reference backend and a separate PCK. Its template hash cannot establish replay identity. The [release checks](../../docs/research/multiplayer-2026-12-27.md#remaining-gates) still apply. The preview is independent of signed release automation.

## Fly four local processes

On a Linux test host with room for four checked Godot processes, use the same project and build prerequisites as the paired check below.

```sh
services/multiplayer/test_echo.sh --source tmp/club-quic --four
```

The [four-pilot test](run_four.sh) launches a loopback relay and four isolated pilots. Each [flight](../../research/multiplayer-public-beta/four_runner.gd) checks three numbered replicas moving more than five metres each, three holds, independent departure and local offline resume. Pilot 4 joins again with the same invitation. The original three clients must retain their other two aircraft and see pilot 5 fly and hold. Require four distinct `MP-PUB four pilots PASS` results. The [worker checks](test_workers.cpp) also cover a replacement pilot, grouped motion and departures during admission.

## Fly two local processes

On Linux x86_64 and macOS arm64, use the same prerequisites as `--client`. The following checks build the [four-seat relay](room.hpp) and a separate temporary extension with the [native worker](../../app/networking/native/club_client.hpp). Leave `OPENRC_RC_TRACK` unset. Use a host that allows two simultaneous checked Godot processes. The launcher uses [checked runs](../../docs/tools/shared.md#one-godot-script) and loopback only. Allow both processes to finish. The optional archive argument works here too.

```sh
services/multiplayer/test_echo.sh --room /path/to/quiche.tar.gz
```

To inspect the flight and HUD on a display host, set `OPENRC_MP_CAPTURE=1` for the source `--room` command. Pilot 1 requests 1920×1080 and saves a PNG under `tmp/` once the other airplane moves in the camera frustum. Pilot 2 stays headless. Linux requests Forward+ and Vulkan. Check the actual device, renderer and dimensions on the `MP-PUB room capture` line. The Linux GPU trial used Xwayland. Inspect both airplanes and the flight instruments in the image. The frustum check alone cannot establish visibility.

The build first exercises the codec, mutual TLS, certificate pins, peer isolation and 50 native admission and teardown cycles. Every room uses a distinct client certificate for each pilot, including on localhost. The [runner](run_room.sh) then opens one ephemeral port on 127.0.0.1. It waits until the first [staged Club flight](../../app/networking/club_flight.gd) is admitted before launching the second. The pilot receives the other Stik with the original held timestamp. The automatic test uses opposite roll inputs, verifies the direction of the received ailerons and measures displacement of the remote model. Each airborne test flight holds after three seconds and requires confirmation from the relay and a final peer hold. Pilot 1 resumes and restarts while pilot 2 stays held. After pilot 2 leaves, pilot 1 explicitly resumes offline. Both clients close their workers and replay the recorded physical rows on the same backend. Logs, keys and binaries inside the private build directory are temporary. The checked runner retains each engine log and report.

The [scripted flight](../../research/multiplayer-public-beta/room_trial.gd) also starts a fresh offline Stik after disconnect. It runs the same local stick program through keyboard conditioning and the stock sport rates, starting at tick zero without the recorded checkpoint. The [comparison](../../app/tests/test_mp_flight_independence.gd) requires every serialized sample, including raw sticks and accepted inputs, to match the online log byte for byte. Look for `MP-PUB identical offline sticks and rows` on each pilot.

For a keyboard trial on an [available display host](../../docs/tools/test-hosts.md), replace `--room` with `--fly`. This opens two 960×540 windows side by side for up to 15 minutes. Wait for both flights to load. Press **P** to fly the focused Stik, **Escape** to pause and **R** to restart held. Switching focus pauses the previous pilot. Press **F8** to leave the room. Your flight pauses. Press **P** to continue offline. The other pilot can keep flying. This setup lets one tester alternate between pilots. It cannot qualify simultaneous human flight. Close both windows when finished.

To test the [LAN transaction](../../docs/plans/multiplayer/protocol.md#private-club-room) on one machine, use `--lan-check`. This exercises the invitation reader and reusable seats at 127.0.0.2 on Linux and 127.0.0.1 on macOS. The runner keeps two separate pilot directories.

The [recovery check](test_recovery.py) cancels a pending handshake, a reserved launch during loading and an admitted baseline while the start is still held. It checks that the relay releases the admitted seat. Separate runs leave a running session, stop a live relay and wait for a silent UDP endpoint to time out. The radio case disconnects a simulated transmitter in flight and waits for the relay to confirm the exact paused tick. Selecting a replacement and pressing Resume at high throttle must leave that tick unchanged.

```sh
services/multiplayer/test_echo.sh --lan-check /path/to/quiche.tar.gz
services/multiplayer/test_echo.sh --lan-check --runway /path/to/quiche.tar.gz
services/multiplayer/test_echo.sh --recovery /path/to/quiche.tar.gz
services/multiplayer/test_echo.sh --online-check /path/to/quiche.tar.gz
services/multiplayer/test_echo.sh --churn /path/to/quiche.tar.gz
```

The [lobby check](../../research/multiplayer-public-beta/lobby_check.gd) uses the same launcher as the interactive trial. It checks layout bounds, rejects a bad invitation, cancels loading, then exercises two joins with pause, restart, resume, offline flight and return to the lobby. It supplies keyboard focus on a headless host. On a dedicated test host, use `--online-cycles` for 50 joins alternating between air and runway starts. Both versions check fresh pilot identities, retired objects, node and input subscription counts, the local track setting and credential cleanup. The relay separately confirms each admission and release in order. The report times Join to the held flight and also gives an estimate excluding the observed interval of scene loading. Some network work overlaps staging. Home and the exported game still require separate qualification.

Use `--churn` to [keep a Stik flying](../../research/multiplayer-public-beta/room_runner.gd) while the second process runs the two-cycle lobby check. Each visit must find the first pilot already active, publish motion and retire its remote model. The continuing pilot checks for a fresh subject on rejoin and compares the uninterrupted flight with solo controls after both visitors have left.

For a short [impaired run](impairment.py), use `--impaired` in place of `--lan-check`. Two UDP forwarders on loopback delay the encrypted traffic from the first handshake. Each directional path gets its own random stream, 2% packet loss and a uniform 30–70 ms delay. The [measurement script](../../research/multiplayer-public-beta/impaired_trial.gd) records accepted poses and the actual remote model transform on the same machine. The report compares the latter with the last accepted tick at presentation time minus the selected delay. The viewer uses 250 ms for active baselines at most 25 ms old and 280 ms otherwise. A missed Q5 threshold is printed separately from completion of the two flights. This diagnostic cannot certify a network or capacity.

Add `--save-motion` after the maneuver and any runway option to keep the measurements for [offline review](../../docs/research/multiplayer-2026-12-27.md#displayed-motion-between-frames). Use the path printed by `MP-PUB saved motion`. The private JSON file in the repository’s ignored `tmp/` contains both scripted tracks, model observations and timing records. It omits invitations, keys and flight logs. Regrading reruns motion checks only. Keep the original output for link statistics and exact replay receipts.

```sh
services/multiplayer/test_echo.sh --source tmp/club-quic --roll --save-motion
python3 -B services/multiplayer/impairment.py regrade tmp/mp-motion-EXAMPLE.json --strict
```

**Repeat a maneuver without reconnecting.** Add `--passes COUNT` before `--save-motion` for 2–1,200 passes of `--impaired`, `--circuit`, `--taxi`, `--landing`, `--crossing`, `--roll`, `--dive`, `--asymmetric` or `--duplicates`. Use the series directory printed at the end to check all passes together.

```sh
services/multiplayer/test_echo.sh --source tmp/club-quic --circuit --passes 3 --save-motion
python3 -B services/multiplayer/impairment.py regrade tmp/mp-series-EXAMPLE --strict
```

Both processes stay in one room with the same relay, clocks, loss sequence and client workers. Before the next start, each pilot saves the delayed terminal pose, restarts to a held tick zero and waits for both clients to be ready. Local markers coordinate this shared-host test. Only the first pass has the relay’s detailed START trace. Every pass has independent timing, motion and maneuver checks. After disconnect, the same offline pilot flies and resets through the whole sequence. Each recording must replay exactly and match the independently flown rows.

The summary reports elapsed span, each pilot’s active seconds and the passes that missed a motion threshold. Each `MP-PUB worst` line identifies the maneuver, pass and viewer for one measurement. Check both active times before counting an endurance run. Pauses and resets contribute to the span. `--strict` fails if either viewer misses the limits on any pass. A hard failure such as a hidden inversion can stop grading early. The runner saves the whole series before grading when requested. See [repeated flight measurements](../../docs/research/multiplayer-2026-12-27.md#repeated-flights-in-one-room).

Check free space before a long run. Both pilots keep their online recordings until disconnect. A pair of 28-second circuits used about 25 MB including motion data. Allow extra space for the build, offline comparisons and any saved series. The runner removes each temporary pair of recordings after verifying it.

Read `MP-PUB resume` to diagnose a gap on departure. All times are microseconds from the sending pilot’s local resume request. `enqueued_us` marks the owner worker queueing the ordered request. `request_us` marks the relay parsing it. `accepted_us` is the relay decision, `owner_poll_us` the first game poll that saw confirmation and `viewer_installed_us` the viewer worker’s installation of the active baseline. The acknowledgment can reach the relay later at `viewer_applied_us`. Earlier captures omit some of these times. The three `sequence@time` values give the first movement accepted upstream, queued downstream and received by the viewer. A difference can reflect coalescing, loss or movement arriving before installation. The opt-in relay trace covers sequences 1–10 of the initial active epoch only. A missing traced movement prints `none`.

Compare `MP-PUB source clock` with `MP-PUB delayed truth`. The first uses accepted tick times on the common host clock and the interpolation weight between the displayed samples. The second reports age and bracket misses from the viewer’s estimated room time. The position and attitude errors always use independent truth at the intended delay. A miss on either clock counts. These source measurements require a shared host clock.

On the source clock, `missing_start` counts frames where movement is due but the viewer still has only tick zero. Check the resume exchange for these. `missing_later` counts missing right brackets after movement arrived. Both counts contribute to the same limit. For a rounded result of 1.00%, divide their sum by `frames` to check which side of the limit the run reached.

The optional `--strict` flag makes regrading exit unsuccessfully if either viewer misses a motion threshold, timing uncertainty could change the pose verdict, the capture missed the start of delayed flight, or the run includes a deliberate interruption. Omit it when checking recovery from a burst or outage. A successful short check leaves the full Q5 qualification open.

If `MP-PUB departure` appears, check `awaiting_resume_frames` for frames still showing the held start when the other airplane should already be moving. These count as missing right brackets. A positive `missing_start_us` means the recording itself started late. See the [resume checks](../../docs/research/multiplayer-2026-12-27.md#movement-during-resume).

Use `--taxi` for a low-speed runway check. The pilots aim for 4.5 and 2.5 m/s with throttle alone. Each airplane must travel at least 6 m, maintain at least two wheels in contact for 99% of ticks and stay below 7 m/s over each 0.1 s interval. After separating from the shared start, each viewer must see at least 3 m of movement. All impaired flights check that delayed playback reaches the final held or crashed pose before a restart.

Use `--landing` for a short hop and slow landing on the Club strip. After liftoff the [Stik test pilot](../../app/sim/landing_maneuver.gd) supplies flare and rollout commands through the normal stick reader. The check requires at least three seconds airborne, a 9–13 m/s touchdown with positive sink no greater than 1 m/s and sustained wheel contact at the end. It checks visibility and height against delayed truth from one second before touchdown through half a second after.

Use `--crossing` for two mirrored turns. Each pilot steers from local state alone. The check measures the pass twice, first between simultaneous accepted positions and then between the local airplane and the delayed model. Both tracks must show a 45–135° crossing at 2–10 m separation with at least 1.5 m of vertical clearance between centers. These are diagnostic thresholds. The models cannot collide.

For an inverted pass, use `--roll`. Both pilots start airborne, apply full aileron in opposite directions for 570 ticks and release. The [motion check](impairment.py) integrates rotation around the airplane’s nose between successive orientations. Each viewer must see a complete turn in the correct direction, including the inverted portion. The check rejects a half-turn discrepancy, an ambiguous gap in visible motion or an accepted angular speed above the trial limit of 12 rad/s.

Four roll tests isolate delays around admission and resume. Each uses a fixed 50 ms per leg. The request and receipt checks require movement by the playback deadline. The baseline diagnostic records the viewer’s installation time even on a late start. Check the per-link losses and regrade the saved file with `--strict`.

- `--request-loss --save-motion` drops each pilot’s outbound traffic for 8 ms from local resume. The [request check](../../docs/research/multiplayer-2026-12-27.md#recovering-a-resume-request) requires `recovered=True` and `matched_us` for both pilots. The relay accepted the authenticated duplicate first, then matched the ordered request at the reported time.
- `--receipt-loss --save-motion` drops each owner's downlink for 8 ms after the relay accepts the initial resume. Check `copy_queued_us` for the [relay’s optional acceptance copy](../../docs/research/multiplayer-2026-12-27.md#loss-of-the-owner-receipt). Movement must reach the relay before the owner's first game poll with ordered confirmation. The native worker test separately withholds the ordered event for 290 ms and checks that a queued hold waits for it.
- `--baseline-loss --save-motion` interrupts only the other pilot’s downlink for 8 ms after acceptance. Compare `queued`, `viewer_installed_us` and `received` to see whether movement overtook the baseline. A late install can make the viewer discard useful motion.
- `--admission-loss --save-motion` cuts the second pilot’s uplink for 8 ms beginning one leg after admission. Compare `viewer_admitted_us` with `viewer_ready_us` for viewer 2. These mark the relay sending its admission and receiving confirmation of the viewer’s own initial held state. A negative time precedes the other pilot’s resume. Compare the receipt with `incoming` and `queued` to see whether the relay had to wait before forwarding the first movement.

Read `MP-PUB remote playback` for the age of each active baseline and the selected delay. The test uses the same selection as the interactive pilot. The `--roll` runner replays the decoded poses once more after flight, at their original poll frames and the same delay. Compare `MP-PUB unshifted` with `MP-PUB delayed truth` and `MP-PUB timing sensitivity` to isolate the [half-step adjustment](../../docs/research/multiplayer-2026-12-27.md#live-playback-and-matched-rolls). The unshifted replay has no effect on the pass criteria.

Use `--dive` for a high-speed impact. Both pilots fly under power into the ground at different angles. The [impact check](impairment.py) requires a descent of 25 m, a final approach of at least 25 m/s with 10 m/s sink and a visible, stationary remote model for at least half a second after impact. It rejects an early jump to the final pose. Each crashed pilot must restart held. Exact replay includes engine cut on propeller strike. The independent stick flight must produce the same intervention on its own.

The [timing sensitivity report](../../docs/research/multiplayer-2026-12-27.md#synchronized-clock-trial) adds the maximum sender timestamp error to the maximum viewer timing discrepancy. It repeats the pose comparison against every accepted tick that could be current in that interval and reports the p95 of the worst errors per frame. Regrading earlier captures also applies this check. When uncertainty changes a passing result to a failure, `max_passing_radius_us` gives the largest symmetric time window radius for which the same frames meet both pose limits. `required_reduction_us` is the difference from the tested radius. This diagnosis leaves the verdict and the clock assumptions unchanged.

For a longer check on the same links, fly [two automatic circuits](../../research/multiplayer-public-beta/circuit_trial.gd).

```sh
services/multiplayer/test_echo.sh --circuit /path/to/quiche.tar.gz
```

Both pilots take off from the runway and fly left turns at different heights. Each accepted path and the other player’s visible model must complete a full turn around the same center. The pilots restart separately. Pilot 1 must continue through pilot 2’s departure before leaving and resuming offline. The [path tests](test_impairment.py) also exercise hidden, incomplete and misplaced circuits. The [measurements](../../docs/research/multiplayer-2026-12-27.md#two-complete-circuits) use scene transforms and cannot establish human visibility.

Use `--outage` in place of `--circuit` to drop pilot 2’s incoming and outgoing traffic for one second during the runway start. The forwarder applies the blackout on top of the jitter and loss profile. Both viewers must freeze a stale airplane, hide it and see fresh movement within two seconds of blackout onset. The full motion report includes the outage. Score this interruption separately from Q5’s continuous network profile.

Three other checks exercise separate network conditions. Each retains the four seeded loss streams through admission and flight.

- `--burst` drops traffic both ways on pilot 2 for 200 ms after 600 runway ticks. Both models must stay visible and move again within one second of the cut.
- `--duplicates` delays every ninth surviving packet by another 90 ms. Every fifth surviving packet gets a second copy 75 ms later unless it already received that extra delay. Each link must deliver duplicate packets and out-of-order originals. The two counters are separate.
- `--asymmetric` gives pilot 1 an upstream delay of 50–90 ms and a downstream delay of 10–50 ms. Pilot 2 gets the opposite delays. Mean round-trip delay stays at 100 ms. Check both clocks for bias.

### Testing asymmetric routes

Use the ordinary probe clock by default. To compare the two modes on a single Linux host, run each command separately.

```sh
OPENRC_CLUB_CLOCK=probes services/multiplayer/test_echo.sh --source tmp/club-quic --asymmetric --save-motion
OPENRC_CLUB_CLOCK=utc services/multiplayer/test_echo.sh --source tmp/club-quic --asymmetric --save-motion
```

The second run uses the same system clock for the relay and both pilots. The optional `utc` mode requires independent verification that **each machine stays within 1 ms of UTC** throughout a multi-machine trial. The game neither synchronizes the system clock nor contacts any time service. Low probe jitter cannot establish accuracy. Set the same mode on the relay and both clients before launch. A mismatch ends the connection. Only the relay sends its clock origin modulo one minute. Pilots send elapsed times.

Read `max_probe_radius_us` as the largest possible offset error against recent probe bounds at a fixed offset. It includes constant path bias. `max_slew_us` shows the largest correction still pending. The grader requires shared-host monotonic timestamps even when using UTC.

Read `MP-PUB reference` for [shared clock evidence](../../docs/research/multiplayer-2026-12-27.md#shared-utc-origin). With `common=True`, both workers used one unchanged relay origin. That term cancels when comparing the two pilots' times. The grader still allows 1 ms per client plus 25 µs for its clock read. Older traces, a change on either connection or unequal origins retain 2.5 ms per client and relay pair. Each end adds the larger of its pending correction and measured mapping error. Add 500 µs for rounding the sender timestamp and the maximum viewer poll-to-model time. A larger observed error on either side always wins. A pass in this mode depends on the external clock assumption.

## Open Online from Home

Start the [private relay](#invite-up-to-four-pilots-on-one-lan) on a trusted LAN. On each source installation with the [built transport](#build-with-private-trust), run

```sh
services/multiplayer/test_echo.sh --source tmp/club-quic --home
```

On Home, select an airplane and choose **Multiplayer (Experimental)**. The trial uses the stock Ugly Stik on Club field regardless of your offline airplane and field. Browse to your private invitation folder, choose keyboard or a configured controller, choose a start, then select **Join field**. Release the controls and press **P** to fly. All pilots and the relay need the same [Club manifest](../../docs/plans/multiplayer/protocol.md#private-club-room).

**Back to Home** exits the lobby. Cancelling loading returns to the lobby. **Esc → End flight** returns to Home. An invitation supplied on the command line remains available for this process. **Leave room and fly offline** lets you continue the current flight locally after an explicit resume. The offline roster and field settings remain available for the next ordinary **Fly**. The source runner has a two-hour limit. The installed Linux game runs directly.

Run `--home-check` in place of `--home` for a private loopback check with two visits, or `--home-cycles` for 50. The [Home check](../../research/multiplayer-public-beta/home_check.gd) uses temporary preferences. On the first visit it directs trace saves to a regular file in place of a directory. Expect three failed saves, a successful CSV retry and the message `MP-PUB Home save recovery passed`. It then checks the Workshop return and the first ordinary flight with a saved companion. The [relay check](test_recovery.py) verifies consecutive admissions and releases.

## Invite up to four pilots on one LAN

Use an isolated, trusted network with a Linux x86_64 relay. Pilots can use Linux x86-64, Windows x86-64 or Apple Silicon on the same private IPv4 subnet. Windows pilots use the [packaged client](PLAY.md). The following commands use the source trial. Exported pilots can use the [field pack](#run-the-club-field-pack) with the same relay. Start the dedicated relay on its own interface address. The relay needs the compiler and QUIC prerequisites only. Each pilot needs the `--client` setup, a matching source tree and an available display host.

```sh
services/multiplayer/test_echo.sh --host 192.168.1.25 /path/to/quiche.tar.gz
```

The host prints four **private** invitation directories after binding an ephemeral UDP port. Only give each pilot their own directory over a trusted, confidential channel. Keep the parent directory and its signing and relay keys on the host. Each invitation includes a private key, short-lived client certificate, CA, relay certificate pin and endpoint. The [transport](../../shared/multiplayer/transport.cpp) validates both peers, rejects an already connected pilot and restricts addresses to the local subnet. Never expose this relay through a router or public interface.

Open the [Club lobby](../../app/ui/multiplayer/club_lobby.gd) on each pilot machine. Leave `OPENRC_RC_TRACK` unset. Choose **Browse** and select the folder, choose the start and controls, then press **Join field**. The build can download the pinned dependency unless given the archive. The client waits for Join before contacting the relay. The optional `--join` form prefills the same screen.

```sh
services/multiplayer/test_echo.sh --online /path/to/quiche.tar.gz
services/multiplayer/test_echo.sh --join /private/pilot1 /path/to/quiche.tar.gz
services/multiplayer/test_echo.sh --join /private/pilot2 --runway --device=0 /path/to/quiche.tar.gz
```

The [invitation reader](../../shared/multiplayer/invitation.hpp) requires a local folder without symbolic links. Linux uses procfs to reopen pinned files. macOS checks the opened file’s identity before and after reading. Use a direct path under the home directory on Mac, avoiding system aliases such as `/tmp`. Windows requires local paths on a fixed drive without junctions. The temporary copy needs a drive with persistent access controls. A non-ASCII profile path requires a UTF-8 system code page or a usable short ASCII alias. Keep the five files intact. It reads the endpoint and copies only the four credential files to a private directory for this connection. It never loads code from the selected folder.

- The defaults are keyboard and airborne. Use `--runway` or `--device=0` to preselect a runway start or a configured controller ID. Configure devices in Controls before joining. The selected device can fly with its axes and use assigned buttons or axis switches for pause, restart, throttle cut, trim, rates, camera and overlay controls. Keep a keyboard available for menus. After selection or focus changes, move raw radio switches to OFF before using them. Cycle any assigned restart or throttle cut switch back to OFF before resuming.
- Cancel during loading with **Esc**. Once admitted, release the flight keys or center the sticks and lower absolute throttle. Press **P** to fly. Use **W/S** for keyboard throttle, the arrows for pitch and roll and **A/D** for yaw. Other aircraft are visual only. Exact overlaps are hidden.
- Press **Esc** for the pause menu or **R** to restart held. Press **T** to start or stop a local trace. A failed save during restart, End flight or window close offers Stay, Retry or Discard.
- Losing the controller pauses flight. Press **Esc**, choose a configured controller or **Keyboard**, then press **Use selected controls**. Check the sticks and throttle. A raw radio needs a fresh low-throttle reading. Release restart and throttle cut, then press **P** or the assigned pause button to resume. The trial leaves saved profiles unchanged.
- A short interruption marks the affected pilot **delayed** while that model freezes and disappears. Fresh traffic restores the airplane. A disconnect, loss of focus or **F8** pauses your own airplane. **F8** leaves the room. Press **P** to continue locally after leaving. To rejoin, choose **End flight** in the pause menu, then **Join field** again. Each admission gets a new identity.
- The launcher opens a 1920×1080 window with a two-hour runner timeout. End the flight and save recordings before the timeout. Exit the pilot windows and press **Ctrl+C** on the host. Remove transferred copies afterwards. Credentials last one day and only apply to that run.

### Automated flight on separate pilot machines

For a headless check, start a fresh relay as above. Supply pilot 1’s invitation on the first machine. Wait for the host to print **First pilot admitted** before starting pilot 2. The second launch must reach the field within three minutes. Match the start option and use each platform’s own quiche package.

```sh
# Pilot 1
services/multiplayer/test_echo.sh --pilot-check /private/pilot1 1 --runway /path/to/quiche.tar.gz

# Pilot 2
services/multiplayer/test_echo.sh --pilot-check /private/pilot2 2 --runway /path/to/quiche.tar.gz
```

Each machine runs its own checked game with scripted local controls. The number selects the script’s role. It cannot claim another pilot’s credentials. Both pilots must see the other take off and bank. The first then restarts, the second leaves, and the first continues offline. Require both `MP-PUB two pilots ok=true` markers and compare each local tick count with the other machine’s peer count. Both recordings must replay exactly on the original backend. This check does not compare wall clocks between machines or qualify a human pilot session.

## What a pass means

With `--transport`, the [worker tests](test_workers.cpp) run two different 50-cycle checks. One creates a fresh authenticated room for each pair. The other keeps pilot 1 publishing in the same room while 50 visitors successively occupy pilot 2’s slot. Each visitor must get a fresh subject, the correct active snapshot and a newer pose. The survivor must see exactly one held start, resume and removal for each visitor. The test checks threads and descriptors after each departure. It also exercises a departure during roster installation, a stalled presentation window and missing animation channels. The generated poses check the protocol. Use the separate [flight checks](#fly-two-local-processes) for real simulation and replay.

[The executable](echo.cpp) opens pairs of connected UDP sockets on ephemeral IPv4 loopback ports in one process. It checks a fresh QUIC v1 handshake, `openrc-flight/1`, path validation and the negotiated DATAGRAM limit on both ends. The expected certificate name is `relay.openrc.test`. The address is always `127.0.0.1`. No DNS lookup or early data is used.

- The client writes an eight-byte test frame on stream 0 and a 64-byte synthetic pose from the [shared codec](../../shared/multiplayer/pose.hpp). The fixture discards encrypted output before UDP send, then submits a newer pose. The server must receive the newer pose and echo it. The stream bytes must recover and echo exactly. The dropped datagram must stay lost. The server also sends one 976-byte group of 20 records.
- Each endpoint configures four receive slots and one send slot for DATAGRAMs. The test checks queue drainage and retransmit counts. A separate handshake without server DATAGRAM support must be detected before sending any application payload.
- A pilot and a viewer use independent connections. The fixture supplies the seats, motion bounds and sample times. Both send a held start on stream 0. The relay accepts a resume and forwards 80 updates from the [Club pass](../../research/multiplayer-public-beta/club-pass.txt). Both hops check the identities, and the viewer checks the values against the original capture.
- An [independent Python decoder](../../research/multiplayer-public-beta/check_wire.py) compares numbers and rejection decisions with the C++ codec on valid and mutated datagrams. It also compares the actual downstream movement and control sequence with the Club tape.
- The [control frame check](../../research/multiplayer-public-beta/check_lifecycle.py) compares Python with the complete and byte-at-a-time C++ readers. It exercises both stream directions, all six actions, receipts, removal, invalid lengths, altered fields and epoch exhaustion.
- The [reliable lifecycle](../../docs/plans/multiplayer/protocol.md#fixed-wing-lifecycle-trial) check reads in seven-byte chunks, retries a resume and verifies retransmission of a dropped hold acknowledgment. A third connection receives the original frozen pose nine scripted seconds later. A delayed datagram cannot move the held or resumed model. Synthetic crash, reset and removal close the trial. With `--client`, Godot decodes the exact downstream control and movement frames, checks the transitions and feeds the active segment to the replica.
- A private test CA signs short-lived leaf certificates. A wrong CA, wrong host name, expired leaf and client-only certificate must each produce a client TLS failure. A timeout fails those checks. A separate blocked-UDP simulation drops every outgoing packet and requires a handshake timeout. Successful connections must close with a peer-observed application code of zero.
- The echo also issues a second root and replacement server key for the same name. Fresh connections must reject the replacement before the trust update, accept both chains during overlap and reject the retired root afterwards. The new chain must carry poses after cutover. This test does not change or renew a LAN invitation.

This exercise covers part of the [transport trial](../../docs/plans/multiplayer/protocol.md#deployment-and-trust). The standalone echo omits room admission. The two-process trial adds that exchange with separate relay and client processes. The original Homebrew fixture redirects default certificate paths for its own process. Use the [source build](#build-with-private-trust) to check per-connection trust isolation.

Linux waits until the send deadline. On macOS the [pinned C API](https://github.com/cloudflare/quiche/blob/39247d722b59b470723cc4dad51ed2bad9f63d46/quiche/src/ffi.rs#L2228-L2233) returns zero in `quiche_send_info.at`. The standalone echo checks that behavior in its single-exchange loop. The Mac room transport spaces UDP packets by at least 1 ms per connection and sends at most one per poll, including acknowledgments. Congestion control remains active. The [transport test](test_loopback.cpp) checks a lower bound on the time to send 64 KiB. The four-pilot trial retains this limit. Each viewer receives up to three aircraft per motion datagram. Sustained load still needs testing.

## Dependency receipt

The runner pins both packages by digest. It pairs the [quiche 0.30.2 C header](https://github.com/cloudflare/quiche/blob/39247d722b59b470723cc4dad51ed2bad9f63d46/quiche/include/quiche.h) with each package's shared library. The archives contain the [Cloudflare BSD-2-Clause notice](https://github.com/cloudflare/quiche/blob/39247d722b59b470723cc4dad51ed2bad9f63d46/COPYING). No third-party binary is redistributed here. The Mac runner relocates its temporary library to a loader-relative path and signs that copy ad hoc.

| Input | SHA-256 |
| --- | --- |
| Linux x86_64 archive | `11b96591504d07d1153edadec931e8b6e8beee088bf67a1ef089f379e7454885` |
| macOS arm64 Sequoia archive | `ccfae4d7f48d4f9acf562d6120ce125b76857ab473bd4cf60218048e9aaf33fa` |
| Original `libquiche.0.30.2.dylib` | `8ea32f0b2a14bd10d9afd57ddb1e1c15691fee43b697f03ad298c5189230013f` |
| `quiche.h` | `f79a68f6f557875b7a501dcf22554b2fdedd2c630c8cbec282575e7a3114a09f` |
| `libquiche.so.0.30.2` | `423bd80ca1cbc203c2ce9bda45a0263df10e5c4924568b2d8994a08a03786b8b` |
| `COPYING` | `2ef4b5abfce387a83933bda738e72467a79d15c1c17679143ec55011dae66b84` |

The Linux shared object identifies Homebrew rustc 1.100.1 (`20ddd0171`), GCC 13.3.0 and BoringSSL bindings `boring` and `boring-sys` 5.7.2 in its compiler metadata and embedded paths. The local reference tools were g++ 13.3.0 and OpenSSL 3.0.13 on Linux, Apple Clang 21.0.0 and LibreSSL 3.3.6 on macOS. The CLI generates fixture certificates only. See the [source package results](../../docs/research/multiplayer-2026-12-27.md#private-trust-and-release-template) for the separate source build and notice inventory.
