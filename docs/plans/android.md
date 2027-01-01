# OpenRC Simulator for Android

**AND-00…07 · Phones and tablets · 1 January 2027**

Build one offline flight in the existing Godot project. A pilot should be able to install OpenRC, take off with the Ugly Stik .60 at Club Field, fly a circuit with two thumbs, land, restart and return Home without a keyboard. An interruption must leave the aircraft paused until the pilot deliberately resumes. Use this flight to decide which devices can run the simulator before expanding the fleet.

Build one ARM64 Android App Bundle (AAB) and derive a test APK from it. Test the store's split installation separately to verify that it contains the right assets and native code. Google Play is the proposed first public channel. Keep a direct APK as a separate distribution decision. [Distribution research and current requirements](../research/android-delivery-2027-01-01.md)

**Implementation started in AND-01.** The [preview exporter](../../tools/android/README.md) and [CI workflow](../../.github/workflows/ci.yml) cover the first packaging step. A full export, the AND-00 baseline and a phone flight remain open. The [roadmap](../../ROADMAP.md) retains project priority.

## One release for Android and PC

**Owner requirement.** Develop Android alongside PC on the same branch. Every PC release, including previews and fixes, must produce an Android candidate from the same annotated tag and commit. Once Android passes AND-06, coordinate public availability for the same release window.

| When | Work shared by all targets | Android work |
| --- | --- | --- |
| A feature changes | Implement the behavior once in the owning runtime, data, UI or renderer. Run the common checks once. | Add the touch action, quality setting or platform binding in the same change. Document any device limitation and its test. |
| A release is tagged | Use one source preflight, engine pin, numeric project version, companion qualification and release notes. Keep the prerelease suffix. | Build in parallel with desktop from that exact source. Derive both Android formats from one import and one content selection. Verify the embedded identity against the tag. |
| A candidate fails | Fix the owner, keep the failed evidence and issue a new shared tag for changed source. | Rerun only the failed job for infrastructure problems. Reuse verified downloads. Never combine packages from different commits. |
| A release is ready | Publish one version and a platform support table. | Promote the tested bundle. Track the Play review separately and show pending availability honestly. |

During AND-01…05, keep the Android result visible in the same CI run. An experimental failure needs investigation but leaves the established desktop gates intact. At AND-06, require Android package and device evidence in the release decision, sign with persistent keys, reserve an increasing Play version code and start review before announcing the coordinated release. If review is delayed, hold the announcement or record an explicit release exception. Do not backfill Android from a later branch tip.

Keep the common aircraft catalog, flight laws, assets, translations and tests in one place. Derive Android resource filters from the existing export configuration. Keep SDK setup, lifecycle hooks and device-specific limits isolated. Track CI minutes, import time, cache hits and package size per release. Run inexpensive version and preset tests on routine changes, with full Android builds on each release tag and on demand.

## Delivery sequence

| Phase | Deliverable | Decision to advance | Estimated effort |
| --- | --- | --- | --- |
| [AND-00](#and-00-define-the-first-flight) | Reproducible flight and device list | Can the same workload be compared on desktop and Android? | 2–3 days |
| [AND-01](#and-01-install-and-fly) | Test APK and AAB | Can both installs fly offline on a real phone? | 1–2 weeks |
| [AND-02](#and-02-qualify-native-flight) | Android ARM64 aircraft kernel | Does the installed native solver match the Android reference? | 3–5 weeks |
| [AND-03](#and-03-fly-by-touch-and-recover-safely) | Touch flight, menus and interruption handling | Can a new pilot fly and recover without stuck controls? | 2–4 weeks |
| [AND-04](#and-04-measure-sustained-flight) | Graphics defaults and device results | Which phones sustain real time and keep the airplane readable? | 2–4 weeks |
| [AND-05](#and-05-qualify-the-delivered-package) | Signed candidate and controller results | Can testers install, update and fly the delivered package? | 1–3 weeks |
| [AND-06](#and-06-release-and-recover) | Closed beta and release decision | Are pilot, package, policy and recovery checks complete? | 1–2 weeks |
| [AND-07](#and-07-expand-one-capability-at-a-time) | More aircraft, fields and devices | Does each addition meet the same checks? | Estimate separately |

Allow roughly **10–21 engineer-weeks through the release decision** if one engineer familiar with OpenRC works sequentially and has devices available. This is a planning estimate. It excludes device procurement, account approval, mandatory testing periods and store review. Re-estimate after AND-01 and the first native comparison.

With two engineers, run AND-02 and AND-03 in parallel after AND-01. Start measuring package size and memory in AND-01. Wait for both native and touch flight before qualifying performance.

## AND-00 Define the first flight

- Freeze the revision, engine, [aircraft ID](../../app/app_state/aircraft_catalog.gd) `jensen-das-ugly-stik-60`, [field](../../app/landscapes/catalog.gd) `club_field`, stock runway start, calm daylight, default pilot camera and one paint. Record a desktop [command tape](../FLIGHT-LOGGING.md) for taxi, takeoff, turns, approach and touchdown. Add a separate crash and reset case. Record the accepted events, identity, timings and screenshots.
- Keep the [shared runtime](one-engine.md#decision), float64 state, fixed 240 Hz clock, aircraft data, collision world and replay rules. Input supplies pilot commands. Graphics, audio and HUD consume accepted state. No mobile changes to lift, stability, actuator response or contact geometry.
- Start with Android 11 (API 30) as a **trial minimum**, ARM64 only and landscape first. This keeps the first device matrix small. The engine can target older devices. Set the public minimum only after the [device trials](#device-matrix). The [minimum SDK and target SDK](https://developer.android.com/guide/topics/manifest/uses-sdk-element) serve different purposes.
- Keep Workshop imports, other vehicle families, multiplayer, desktop updates, VR, ray tracing and product telemetry out of the first release. Hide unavailable routes and handle old selections or direct launches explicitly. Preserve the existing desktop catalog.

**Exit evidence.** Save a baseline report, input and asset identities, named test devices and expected results. Review [distribution rights](../../LICENSING.md) for the selected models, field, audio, fonts and artwork against the [asset register](../../ASSET-LICENSES.md). Replace or omit unresolved content before distributing it.

## AND-01 Install and fly

**1. Reproduce the toolchain.** The [editor pin](../../app/get-godot.sh) is [Godot 4.8-beta2](https://godotengine.org/article/dev-snapshot-godot-4-8-beta-2/). Use the [template installer's](../../app/get-templates.sh) `--archive` option to verify the same download as desktop. Extract only `android_source.zip` for Gradle in an isolated build directory. Follow the [Godot Android export guide](https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_android.html) and the [exact template configuration](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/java/app/config.gradle#L1-L20).

| Input | Initial value to lock and verify |
| --- | --- |
| Java and Android tools | JDK 17, SDK platform 36, Build Tools 36.1.0, platform tools and CMake 3.22.1 |
| Gradle | Template wrapper and Android Gradle Plugin 8.13.2 |
| Native | NDK 29.0.14206865, Android ABI `arm64-v8a` |
| Manifest | Trial minimum 30, compile and target 36. Recheck [Play's target requirement](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en) before submission. |

**2. Export from one project.** Generate one Android preset from the [desktop filters](../../app/export_presets.cfg) in a disposable copy. Use [Gradle](https://docs.godotengine.org/en/4.8/tutorials/export/android_gradle_build.html) to export the AAB with a separate application ID and a test key. Derive the APK with [bundletool](https://developer.android.com/tools/bundletool). Preserve [build identity](../../app/addons/build_info/export_plugin.gd) in both. Keep credentials, generated Gradle projects, caches and symbols outside source control. Check the merged manifest, architecture, dependencies and imported files. Treat any engine upgrade as a [separate qualification](godot-4.8-upgrade.md).

**3. Boot the actual app.** Use Startup → Home → Fly with the existing GDScript reference explicitly selected for this diagnostic build. Use the command tape or a verified controller until touch is ready. Record the backend, renderer, driver and first accepted tick. Disable desktop window management, restart prompts, automatic and manual update checks, telemetry and remote debugging in distributable builds. Exercise loading cancellation, pause and return Home.

**4. Measure resources before cutting them.** Start with a complete private export if it fits. The [aircraft export plugin](../../app/addons/aircraft_contract/export_plugin.gd) checks other families, including the HX-700 source. The [field catalog](../../app/landscapes/catalog.gd) preloads multiple sites. A shorter Home menu alone cannot shrink this package. Trace imports, dynamic paths, raw JSON, scene dependencies, [preview resources](../../app/addons/home_preview_export/export_plugin.gd), shaders and notices. If necessary, generate a scoped manifest that drives both menu availability and export proofs. Retain full validation of everything shipped.

**Exit evidence.** On one ARM64 phone, clean-install the APK, then independently install device-specific splits from the AAB with [bundletool](https://developer.android.com/tools/bundletool). Run the same flight in airplane mode on each. Keep package sizes, startup times, peak memory, screenshots and [Logcat](https://developer.android.com/tools/logcat) diagnostics. Missing resources, script errors or a blank field block progress. The reference run establishes a comparison point only.

## AND-02 Qualify native flight

The first source blocker is [`nk_math.hpp`](../../research/native-kernel/src/nk_math.hpp). Its ARM64 branch requires Apple Clang. [NativeStage](../../app/sim/native_stage.gd), the [package reader](../../app/app_state/native_package.gd) and the [native export plugin](../../app/addons/native_kernel/export_plugin.gd) also need an Android path. Copying a desktop library into the APK cannot satisfy these checks.

1. Extend the [locked native build](../../research/native-kernel/toolchain-lock.json). Keep SCons, godot-cpp 10.0.0-stable and extension API 4.7. The [pinned binding script](https://github.com/godotengine/godot-cpp/blob/507ed9d840c01a3c5b2a39af8bb4000bfac30bf5/tools/android.py) defaults to NDK 28.1.13356709 and API 24. Pass the selected NDK and minimum explicitly. Verify compiler and linker flags for every unit. Preserve strict operation order and disable fast math and contraction.
2. Share proven ARM64 operations where possible. Measure Android's floating-point control state, signed zero, NaN propagation, literal parsing, interpolation and math functions against the **same Android engine**. Keep platform exceptions local. Reuse the [native oracle suite](../../research/native-kernel/README.md#exactness-rules-keep-them-when-extending-the-port), including malformed inputs and a deliberately faulty build that must fail.
3. Package the ABI 2 aircraft kernel as a [GDExtension](https://docs.godotengine.org/en/4.8/engine_details/engine_api/gdextension/gdextension_file.html) with an Android ARM64 descriptor and an architecture-tagged `lib*.so`. Follow the [Android exporter](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/export/export_plugin.cpp) and [loader](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/os_android.cpp). Preserve explicit verification before loading. Bind the receipt to the engine, solver, data, descriptor, ABI and final packaged library bytes. Test stripped binaries and split installs without assuming a writable executable directory.
4. Check [16 KB compatibility](https://developer.android.com/guide/practices/page-sizes) for **every** shipped library, including Godot and C++ dependencies. Inspect ELF load segments, bundle alignment settings and APK ZIP alignment for uncompressed libraries. Run on 4 KB and 16 KB systems, verify actual page size and exclude compatibility mode.
5. Run the [three-way comparison](one-engine-qualification.md#campaign-and-platform-checks) on identical inputs where eligible. Compare the GDScript reference, native stage with reference integration, and native whole tick. Cover powered ground, airborne flight, contact, reset, pause, checkpoint restore and rollback. Repeat a shared path on the electric Stik in a test build.
6. Add an Android package identity to the [recorder](../../app/sim/flight_log.gd) and [replay tool](../../tools/flight_log/flight_log.py). The current release path returns `unavailable-export` without a recognized package. Run exact [replay](../FLIGHT-LOGGING.md) on the matching installed build with live inputs disabled. Reject changed solver, library or flight data. Label cross-platform comparisons as candidate runs.

**Exit evidence.** Require byte-identical accepted state and events, actual native calls and `flight.physics_backend.kind == "native"` on the supported flight. Exercise missing, wrong-ABI and mismatched receipts. Keep the [reference fallback](../STACK.md#native-backend-policy) visible and selectable. A fallback cannot pass native qualification. If parity fails, retain the private reference prototype and isolate the earliest divergent tick before proceeding.

## AND-03 Fly by touch and recover safely

Start with two adjustable sticks and an unobstructed view of the aircraft. [PicaSim's pilot guide](https://www.rowlhouse.co.uk/PicaSim/information.html) documents an established RC touchscreen and external transmitter workflow. Test the following layout with OpenRC pilots.

| Control | Proposed behavior |
| --- | --- |
| Mode 2 default | Left thumb controls throttle and rudder. Right thumb controls elevator and ailerons. Pull back for nose up. |
| Mode 1 option | Swap the two vertical axes. Keep the horizontal axes in place. Show the new mapping before flight. |
| Release and re-touch | Center released spring axes. Hold throttle on an ordinary lift. Pick it up at its displayed position without a jump. Keep throttle cut available with both thumbs down. |
| Interruption | On cancellation, device loss or focus loss, hold the session, clear captured fingers and disarm input. Require fresh low throttle, centered controls and explicit Continue. Never apply elapsed background time. |
| Essential actions | Reach Pause, Continue, Restart, End flight, camera and rates with touch. Separate destructive actions from the stick area. |

- Reuse the [gimbal drawing](../../app/ui/controls/stick_gimbal_view.gd) and [controller setup](controls-setup-ux.md). Capture [finger indices and cancellation](https://docs.godotengine.org/en/4.8/classes/class_inputeventscreentouch.html) independently. Prevent synthetic mouse events, crossing thumbs or a third finger from stealing a stick. Sample normalized positions in the [flight session](../../app/sim/flight_session.gd) once per tick. The [keyboard path](../../app/input/commands.gd) integrates throttle **rate**. Touch supplies an absolute throttle **position**. Apply existing rates, expo and servo laws once.
- Scale menus and HUD separately from 3D resolution. Offer position, size and opacity adjustments. Translate [Godot's physical safe area](https://docs.godotengine.org/en/4.8/classes/class_displayserver.html#class-displayserver-method-get-display-safe-area) into viewport coordinates. Respect [system gesture insets](https://developer.android.com/develop/ui/views/layout/edge-to-edge) and aim for [48 dp touch targets](https://developer.android.com/guide/topics/ui/accessibility/views/apps-views) or larger. Check both landscape directions, cutouts, tablets, resized windows, text scaling and all shipped languages. Verify [Android 16 edge-to-edge behavior and game exceptions](https://developer.android.com/about/versions/16/behavior-changes-16) against the merged manifest.
- Route [Android Back and suspension](https://docs.godotengine.org/en/4.8/tutorials/inputs/handling_quit_requests.html) through [AppRoot](../../app/app_root.gd). Disable automatic quit on Back. Dismiss the top dialog, pause an active flight or offer exit from Home. Reuse [session holds and recovery](one-engine-qualification.md#controls-and-recovery). Handle [audio focus](https://developer.android.com/media/optimize/audio-focus) and prevent stuck engine sound. Use a [Godot Android plugin](https://docs.godotengine.org/en/4.8/tutorials/platform/android/android_plugin.html) only for missing platform hooks.
- Save settings and controller profiles when changed. Keep bounded [flight logs](../../app/sim/flight_log.gd) in [app-private storage](https://developer.android.com/training/data-storage/app-specific). Define [backup exclusions](https://developer.android.com/identity/data/autobackup) for logs, caches and device bindings. After process death, reopen Home and offer recovery of valid recording data. Never auto-resume an armed flight. Use the [system file picker](https://developer.android.com/training/data-storage/shared/documents-files) for future user-requested exports.

**Exit evidence.** Test both modes, crossed fingers, simultaneous cut, navigation gestures, a call, lock/unlock, app switching, process death and interruption during loading. Exercise frames with zero, one and multiple ticks. Require no stuck axes, throttle jumps, accidental restarts or duplicate recordings. Verify [controller recovery](../../app/tests/test_controller_pause_recovery.gd) on desktop as well.

## AND-04 Measure sustained flight

[Project settings](../../app/project.godot) request Compatibility for `mobile` and Mobile for `arm64`. Both [feature tags](https://docs.godotengine.org/en/4.8/tutorials/export/feature_tags.html) can apply on a phone. Make the Android choice explicit before startup. Preserve Apple Silicon and desktop behavior, including the [renderer restart tests](../../app/tests/test_high_graphics_restart.gd).

Compare [Mobile with Vulkan and Compatibility with OpenGL ES](https://docs.godotengine.org/en/4.8/tutorials/rendering/renderers.html) using identical content. Record the active renderer after fallback. Test reduced MSAA, shadow distance, grass, transparent smoke, reflections, scenery detail and 3D scale individually. Start with existing [quality controls](automatic-graphics.md). Protect the model silhouette, orientation cues, horizon, runway and contact shadows. Keep disabled effects idle and verify identical flight events with each preset.

### Device matrix

| Physical sample to obtain | Question |
| --- | --- |
| Older 4 GB ARM64 phone near API 30 | Can it load, fly and return Home repeatedly? Treat it as a boundary test. |
| Midrange 6–8 GB Adreno phone and a separate Mali-family phone | Do controls, shaders, pacing and thermal behavior hold on both driver families? |
| Recent high-refresh phone | Can it sustain a paced 60 Hz flight? Verify the actual refresh rate and power cost. |
| Android tablet or foldable | Do sticks remain reachable after resizing? Does the airplane stay visible at distance? |
| Android 16 and 17 coverage across the above | Exercise Back, insets, memory pressure, split updates and 16 KB pages. Add a system image for page-size testing if hardware is unavailable. |

Use emulators for functional coverage only. List the exact tested model, OS build, SoC, GPU, RAM, driver, power mode and page size. Start at **1920×1080**, then test higher native and wide aspects, then 1280×720. Record panel, drawable, internal 3D and UI dimensions separately. Do not claim a resolution the device did not render.

### Flight acceptance

Adapt the [existing performance tour](god-test.md) to collect Android results. Use three matched 20-minute runs per candidate configuration. Include cold launch and warm reload, taxi, circuits, a low pass, landing, crash, restart, pause and return Home. Compare the first and final five minutes under consistent brightness, ambient temperature and charging conditions. Separate loading, paused and active intervals.

| Measure | Proposed decision rule |
| --- | --- |
| Simulation | Unpaused simulation time divided by wall time stays within 0.99–1.01, including the final segment. Preserve 240 Hz and the 12-step catch-up limit. At 60 or 30 FPS, expect about four or eight ticks per frame respectively. |
| CPU | Report the [Gate P](../../ROADMAP.md#phase-h--state-contract-and-measured-headroom) comparison of ≤500 µs at p95 of 120-tick batch averages per regime, plus individual tick tails and observer costs. Record Android results separately from desktop qualification. |
| Presentation | Aim for the [60 Hz and loading targets](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c), including process-loop p95 ≤18 ms and p99 ≤25 ms. Trial a separately labeled 30 Hz profile only if p95 ≤35 ms, p99 ≤45 ms and pilots accept it. Investigate recurring intervals over 50 ms. |
| Input and visibility | Measure touch-to-visible response with high-speed video, report p50 and p95 and compare with a gamepad. Check bank direction, approach distance and touchdown from the pilot station. Reject a preset that obscures those cues or causes missed corrections. |
| Stability | Require no crashes, hangs, missing assets, memory kills or sustained memory growth over ten Home → Fly → Home cycles. Repeat recovery tests under low storage and memory pressure. |

Use [Perfetto](https://developer.android.com/topic/performance/tracing) to separate CPU, scheduling and presentation stalls. Track battery drain, [thermal headroom](https://developer.android.com/games/optimize/adpf/thermal) where supported and [Android 17 memory footprint](https://developer.android.com/games/optimize/memory-overview), including anonymous RSS and swap. Inspect [process exit reasons](https://developer.android.com/games/optimize/vitals/lmk). If a device slows down, reduce rendering cost and retest. Exclude devices that cannot sustain real time even at the lowest usable quality.

## AND-05 Qualify the delivered package

1. Choose a permanent application ID, signing custody and increasing version codes before uploading. Build from a clean revision. Archive symbols, checksums, dependency versions and manifest. Install through Play internal testing and compare every delivered split with the expected inventory. Verify offline first launch after installation, interrupted installation, low space, a signed upgrade and preserved settings.
2. Apply the [size and content checks](../research/android-delivery-2027-01-01.md#measure-the-right-package). Use Godot's install-time pack first. Cut unused content before implementing optional downloads. A missing required field or aircraft must be refused clearly. Keep the reference flight fully offline.
3. Test one Bluetooth gamepad and one USB transmitter in joystick mode through a compatible host adapter. Android uses a [different Godot controller backend](https://docs.godotengine.org/en/4.8/tutorials/inputs/controllers_gamepads_joysticks.html) from desktop SDL. Reuse [selection, calibration and low-throttle checks](controller-support.md). Verify axis ranges, polarity, hot-plug, reconnect, duplicate devices and explicit switching between touch and hardware. Publish only tested combinations. Keep touch independently usable.
4. Run focused input, renderer, aircraft, package and replay checks, then the full shared suite and desktop export checks on [eligible hosts](../tools/test-hosts.md). Audit preset assumptions in the [GPU](../../app/tests/test_gpu_capability.gd) and [ray-tracing](../../app/tests/test_rt_capabilities.gd) tests. Keep desktop requirements intact. Verify the signed Android release has no debugging service, bundled telemetry configuration, unnecessary permissions or unexpected network traffic.

**Exit evidence.** Retain the installed version, supported device and controller table, measured download and installed sizes, parity results, upgrade report and unresolved limitations. Repeat native selection and a complete flight from the store-delivered build.

## AND-06 Release and recover

Run a closed beta with experienced RC pilots and first-time touch users. Observe at least three of each completing setup, takeoff, recovery from an interruption, landing or reset, and return Home. Record assistance, missed inputs and visibility problems. Resolve repeatable blockers and repeat failed tasks. This usability sample is separate from [Play's account-specific testing requirements](../research/android-delivery-2027-01-01.md#qualify-the-candidate).

Before production, verify the target API and size limits again, complete privacy and store disclosures, check licenses and publish only qualified device claims. Prepare localized screenshots from real devices, control instructions, known limitations and a support route. Rehearse a corrected build with a higher version code that preserves user data.

**Release decision.** Keep the beta closed if physics, control recovery, offline installation, sustained performance or data integrity fails. The first Play release cannot use a [percentage rollout](https://support.google.com/googleplay/android-developer/answer/6346149?hl=en). Monitor crashes, unresponsive sessions, memory exits and pilot reports by device. For later updates, stage distribution, halt expansion on regression and ship the tested correction to affected installations.

## AND-07 Expand one capability at a time

Start with the electric Stik used in AND-02, then a different airframe and a second field. Measure the extra download, peak memory, physics work and touch actions for each. Add optional scenery packs only after testing cancellation, version mismatch, eviction and offline recovery. Qualify helicopter collective, quad arming, ground controls and boat controls separately with their family owners. Workshop import and standalone XR require their own file-access and device studies.

Each expansion repeats the original Ugly Stik flight as a control. A regression removes the added option from the next candidate while the shared cause is investigated.
