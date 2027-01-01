# Testing the OpenRC Android preview on virtual devices

**1 January 2027 · AND-01 through AND-03 · Feasibility study**

Use the regular ARM64 APK on a Google APIs Android 16 virtual device (AVD) with KVM on Uranio. The [verified ARM64 journey](#verified-arm64-journey) loaded Godot, rendered Club Field and exercised touch controls through the image's ARM translator. Keep the package hash fixed across hosts. The [implementation plan](../plans/android.md#virtual-device-tests) describes the acceptance criteria and remaining coverage.

## What we verified

### Host and package

Read-only checks on Uranio found Proxmox VE 9.3.1, an AMD Ryzen 5 5500 with 12 logical CPUs, AMD-V and a host `/dev/kvm`. The node reported 46 GiB RAM, about 31 GiB available and about 345 GiB available on its local thin pool. These are observations at one instant, with no capacity reserved.

The [current OpenRC guest](../tools/test-hosts.md#dispatch-and-ssh) was running. CT 603 is an unprivileged container with a 12 GiB limit and an RTX 3060 Ti. It had an active pool lock, about 11 GiB free on its root filesystem, no `/dev/kvm` and no `emulator`, `sdkmanager` or `adb` on the inspected path. The host's nested AMD virtualization setting was enabled. That setting does not grant the container KVM access. A bounded SSH check to Ángela timed out. Its ARM64 AVD capability remains unverified.

Recheck with the configured SSH route, host identity, `pveversion`, `lscpu`, `free -h`, `pvesm status` and `pct config 603`. Verify guest identity, GPU, device files, `df -h`, tool paths and queue state inside the guest. This first survey made no infrastructure changes. See the later [implementation trial](#implementation-trial) for the dedicated guest.

The [exporter](../../tools/android/preview.py) selects only `arm64-v8a`, min SDK 30 and target SDK 36. Its universal APK contains the ABIs from that bundle. The word “universal” does not add x86_64. The [preview workflow](../../.github/workflows/ci.yml) publishes an APK, AAB and `preview.json` for a selected trial or release tag. Its report explicitly starts with `device_tested=false`.

### Android image inspection

I read the [Google SDK image index](https://dl.google.com/android/repository/sys-img/google_apis/sys-img2-3.xml) and the `build.prop` entries in the listed ZIPs using HTTP byte ranges. I checked each extracted entry against the ZIP directory's size and CRC. The observations below identify metadata only. They do not verify the entire download, a running system or a working Godot installation.

| Google APIs SDK image under `system-images` | Archive | Declared ABIs and bridge | Test value |
| --- | --- | --- | --- |
| `android-36;google_apis;x86_64` | `x86_64-36_r07.zip` | `x86_64,arm64-v8a` and `libndk_translation.so` | First choice on AMD or Intel |
| `android-36;google_apis_ps16k;x86_64` | `x86_64-ps16k-36_r07.zip` | Same ABI list and bridge | Extra 16 KB compatibility check |
| `android-30;google_apis;x86_64` | `x86_64-30_r16.zip` | Includes `arm64-v8a`. Verify the bridge at boot | Trial minimum |
| `android-36;google_apis;arm64-v8a` | `arm64-v8a-36_r07.zip` | `arm64-v8a` and bridge `0` | Independent check on an ARM64 host |
| `android-36;google_apis_ps16k;arm64-v8a` | `arm64-v8a-ps16k-36_r07.zip` | `arm64-v8a` and bridge `0` | Check 16 KB without x86 translation |

For reproduction, resolve the package in the index, fetch the named archive from the same directory and inspect `<abi>/build.prop`. Compare `ro.system.product.cpu.abilist` or `ro.product.cpu.abilist`, `ro.dalvik.vm.native.bridge` and `ro.system.build.fingerprint`. The standard API 36 x86_64 entry had build ID `BE2A.250530.026.F3/13894323` and `build.prop` SHA-256 `c562e0f7e962179c291ec6996443d5f22fe08f11603689440910ba6e92db6995`. Recheck the installed revision, since the package ID can resolve to newer bytes.

### OpenRC checks and tool inspection

I ran the [package fixtures and workflow linter](../../tools/android/README.md#reproduce-on-linux) and the [checked runner](../tools/shared.md#one-godot-script) on Megatrón. The source was a shared working tree based on `ef6ae8fef` with pending Android edits, including the interrupted loading test. Godot was `4.8.beta2.official.cafc17a19` on headless Linux x86_64 with dummy audio and telemetry disabled.

| Check | Observation | What remains open |
| --- | --- | --- |
| `tools.ci.test_android` and `tools.godot.test_get_templates` | 26 Python tests passed, including the pending native library inventory checks. `actionlint .github/workflows/ci.yml` passed | One optional SDK packaging test skipped because `OPENRC_ANDROID_TEST_AAR` was unset. Full export and installation remain open. |
| [Touch](../../app/tests/test_android_touch.gd) | 24 assertions passed in about 2 s | Android delivery of simultaneous gestures |
| [Preview route](../../app/tests/test_android_preview.gd) | 22 assertions passed in about 31 s. Both runner reports had `ok=true` | Rendering, Android lifecycle and an installed release |

The editor emitted `ANDROID_FLIGHT` at tick 1 with the correct Stik, field and `gdscript_reference`. It also reported `gl_compatibility` and `opengl3` despite headless execution, and the commit was empty. These are useful negative examples for the installed-package check. The log also contained the aircraft data warning about Jyy relative to the scaled UltraStick25e. No APK, AAB, emulator session, phone or frame rate was tested here.

For gesture support I inspected the [published Python wheel](https://pypi.org/project/uiautomator2/3.17.0/#files) without installing or running it. Its SHA-256 matched PyPI (`80a067d217808ff61d0de4d215bb6a198cc89a13bfca38993e0801d1c6c9f81b`). The Python client exposes `perform_actions` and the bundled `u2.apk` contains `performActions` and pointer down, move and up symbols. The first run must still prove simultaneous contact and staggered release.

## Implementation trial

On 1 January 2027 I created [CT 616](../tools/test-hosts.md#uranio-android-admission) on Uranio with four CPUs, 8 GiB of RAM, 512 MiB of swap, a 64 GiB thin volume and KVM. It uses software graphics, has no GPU allocation and does not start on boot. The local thin pool was already overprovisioned by virtual size. Check free physical space before each build. The source was an isolated test checkout based on `ef6ae8fef`, with the Android changes and four previously missing UID sidecars generated by the pinned editor. The test commit exists only in this scratch checkout. No candidate was published.

The checked base import took 818.00 s. The required companion comparison reproduced all nine recorded pairs, 25,929 rows, and passed the lifecycle, integration and refusal checks. A partial clone can cause `git archive` to fetch unrelated objects for this comparison. Supplying the accepted solver objects from a full local Git repository avoided a second multi-gigabyte historical download.

The first export exposed two prerequisites. The engine needs a launcher image and the Gradle template's dataLib needs Build Tools 35.0.0 alongside 36.1.0. I used the existing [site icon](../../site/favicon.svg) and installed the second SDK package. The checked retry completed with two editor shutdown warnings, a scan thread abort and one leaked ObjectDB instance. These are separate from the installed application's diagnostics.

| Local trial `75c56b81753311f1d429e942cf3f1250f990f6e4` | Observation |
| --- | --- |
| Import with copied media cache | 20.74 s in the successful export, 21.64 s in the preceding attempt. These exclude staging the source and copying the cache. |
| Gradle export | 150.74 s, with some dependencies already cached |
| APK derivation and verification | 22.48 s |
| AAB | 1,509,222,970 bytes, SHA-256 `31ba53a54e0b850492d92cadd3981d8d26ce7765e4356b289a35e86d9f6f208b` |
| Universal APK | 2,538,879,960 bytes, SHA-256 `8189edd9411415d4e007968ca9c63c5d5ab1dbf1abcd6382dd15318d1f5e7837` |

Android Emulator 37.3.10.0 confirmed KVM version 12. A fresh Pixel 2 profile using Google APIs API 36 revision 7 reached the ready check in 38 s. It reported build `BE2A.250530.026.F3/13894323`, 4,096-byte pages and `libndk_translation.so`. The guest was offline with no default network. A deliberate missing-package check failed before installation. The launcher checks the exact AVD name after normalizing the emulator console's CRLF line endings.

The 2,538,879,960-byte APK passed the host checks. Android 16 refused it with `INSTALL_PARSE_FAILED_NO_CERTIFICATES` and a reported integer overflow during installation. The imported resources alone occupied 2,035.5 MiB. Reusing [bundletool's install-time asset setting](https://github.com/google/bundletool/blob/1.18.3/src/main/proto/config.proto#L35-L65) reduced the APK by 38.9%. I used [the Java source helper](../../tools/android/CompressAssets.java), re-signed the resulting AAB with a fresh trial key and ran the exporter's verification and derivation functions on it. All 5,711 install-time payload paths, byte counts and CRCs matched and the ARM64 libraries had identical SHA-256s. The signed package was derived from the previous export without a new Godot import or changes to the game. The build ID still identifies the original game snapshot.

| Repacked file | Bytes | SHA-256 |
| --- | ---: | --- |
| AAB | 1,509,365,287 | `ac4438c5ffc593d27aaedc7a8b879a6d3313ab306006f30b7765d5fa8b39514c` |
| APK | 1,550,695,384 | `97ceb993ae991d3a5ffcbcf25c62056e2e763962134ad84dcc975682794f5529` |

The direct APK installed as ARM64, and the installed hash matched. Godot reported OpenGL ES 3.1 with Compatibility, ANGLE and SwiftShader. The first 1920×1080 attempt reached aircraft preparation but exceeded the 150 s Home deadline. Captures showed progress through scenery, distant ridges and aircraft preparation. The next run allowed up to 600 s for cold Home and 480 s for flight loading, with independent checks for process death, errors and ANRs.

The retry recorded an ADB process check timeout at about 407 s including installation. CT 616 had reached its 8 GiB limit, used almost all 512 MiB of swap and showed more than 40% full memory stall time over ten seconds. Android still reported about 1.6 GiB available inside its 4 GiB AVD when the check recovered. A reported ANR belonged to Google services. OpenRC was still on aircraft preparation. I raised only the outer container to 11 GiB and kept the Android profile and APK unchanged.

The next run started with the 11 GiB container limit. Its anonymous memory alone reached 10,748,112,896 bytes during graphics preparation. I raised the limit to 14 GiB while the same reservation remained active. This change prevents a timing comparison between fixed memory configurations. A sample of the Android process at 20:39:52 UTC reported 910,501 KiB PSS. Separate the emulator process and file cache on Linux from the in-app memory report. Check the runner capacity before scheduling CI, especially on smaller hosted workers.

The game reported an unrecognized GPU. The Android wrapper hid the SwiftShader name when [adapter normalization](../../app/render/gpu_capability.gd) removed driver details. I added the actual device string and a different emulator GPU to [the graphics tests](../../app/tests/test_gpu_capability.gd). Lookup and the first-run settings failed before the fix. All 261 checks passed afterwards. A fresh profile now selects the established software renderer defaults with 75% 3D render scale, leaving UI output at 1920×1080. The first exported APK predates this change.

At 20:41:32 UTC, about 213 seconds after launching the preview, the normal APK crashed in the `AudioTrack` thread with `SIGSEGV` and `SEGV_ACCERR`. Logcat recorded ARM64 frames in `libgodot_android.so` and `libnative_bridge_vdso.so`. The memory controller recorded no OOM kill. The failure capture shows the aircraft on its workbench, the field and the fading intro. The run failed before the observer reported an interactive Home. The trace alone cannot assign the defect to the engine, the app or the translator.

Godot's [OpenSL driver](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/audio_driver_opensl.cpp#L41-L82) mixes audio in the Android callback. Disabling host audio did not prevent that callback. I added a local diagnostic through [the exporter’s command line option](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/export/export_plugin.cpp#L3001-L3010) and a preview-only driver marker. This preserves the GUI while selecting Dummy audio. CI refuses the diagnostic at both export and installation.

The local diagnostic snapshot `f5ee941dc1922f51072fffcf5b95d8310a0acb4a` includes the graphics lookup fix and the audio diagnostic. It uses the same game sources as the first trial otherwise. This tests a recovery path. It cannot isolate one causal change or clear the regular crash. I confirmed the APK's `assets/_cl_` includes `--audio-driver Dummy`. This time the complete exporter ran with `--reuse-imports --diagnostic-no-audio`, including automatic compaction. The checked import took 18.59 s, Gradle export 111.12 s and package derivation and verification 178.63 s. The same two editor shutdown warnings occurred. The AAB was 1,509,365,312 bytes. The signed APK was 1,550,695,384 bytes with SHA-256 `4a50e50be719d5d6a633fe35cbf2446fbedd7dfe76486ad4042b98cb2607d0e4`.

The second build reported `ANDROID_AUDIO Dummy` and a 75% 3D scale with the software GPU identified. At 20:57:17.675 UTC the observer reported Home with Fly at (208, 975). Android was still showing the workbench without buttons. At 20:57:17.734 the process received `SIGSEGV` in GLThread 42. The ARM64 backtrace included `memcpy`, several engine offsets also seen on the earlier trace and the native bridge. No flight tick was received. The Dummy driver did not prevent the crash. The runner now allows a presentation interval after menu transitions and rechecks the process, Logcat and window before accepting a capture.

A second SSH availability check for Ángela timed out. With no ARM64 virtual host available locally, I added an explicit [local x86_64 case](../../tools/android/README.md#diagnose-arm-translation). This uses the pinned Android export template with the original audio driver and the graphics lookup fix. The ABI change is restricted to a separate diagnostic build. It cannot supply ARM64 evidence.

### Scenery audio at the Home transition

The x86_64 build `6a50272b2689e5f5972926fa262cc853865d9edb` ran on API 36 with the regular Android audio driver. Both libraries matched the pinned release AAR. The 1,553,492,946-byte APK installed with SHA-256 `f4f24afcec8d16759167c7a3f840ec6be262297e3e05b07dbd79745731572cb4`. At 21:09:19.903 UTC it reported Home. At 21:09:27.310 it crashed in AudioTrack. Reproducing the crash without ARM translation narrowed the investigation to the shared mixer and its inputs.

The x86_64 crash report contained a sample index of 529,200 in RAX. The fault address in RSI was 1,058,400 bytes past the value of R13. Both numbers match the end of the [scenery ambience](../../app/scenery/ambience.gd) at 22,050 mono samples per second for 24 seconds, two bytes per sample. The pinned Godot [WAV mixer](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/audio/audio_stream_wav.cpp#L246-L252) uses the loop endpoint as its limit. The [mix count](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/audio/audio_stream_wav.cpp#L339-L350) includes that last position. Reading it can reach one frame beyond unguarded PCM. The backtrace lacks private engine symbols, so this mapping of the registers is an inference.

The new [boundary assertion](../../app/tests/test_scenery_ambience.gd) failed on the original stream. The producer now uses the existing [soundscape loop guard](../../app/audio/soundscape.gd), preserving all samples and the nominal loop length and copying the first 64 frames beyond it. The ambience checks and 47 recorded audio checks passed. Host sound output was disabled throughout.

### Verified ARM64 journey

The isolated snapshot `93e63074c2d7ff399201f26d4b5cdb6905ce9252` includes both the GPU lookup and the ambience guard. It predates concurrent changes in the shared checkout. The cached import, Gradle export and APK derivation with verification took 18.61, 111.41 and 179.87 seconds respectively. The installed 1,550,695,384-byte APK matched SHA-256 `41effb72d7a64fed9656ede71e61c2b4c01b950709b3d17fd0576f1e100d6511`. The guest reported the regular Android audio driver, OpenGL ES 3.1 Compatibility, SwiftShader and the GDScript reference solver.

On a fresh 4 KiB API 36 AVD, boot took 36 s and the journey took 544.96 s including installation and verification. The game was offline at both checks. Times below start after boot.

| Elapsed | Observed in the installed preview |
| ---: | --- |
| 40.1 s | The installed package passed identity checks. |
| 237.6 s | Home reported the Fly control. A tap started loading. |
| 410.3 s | The Ugly Stik .60 at Club Field reported simulation tick 1. |
| 423.2–463.2 s | The throttle rose from idle to 99.84%, held after release, moved the aircraft 0.35 m and returned to zero on cut. |
| 470.3–491.8 s | Android Back paused the flight. Resume returned to idle with no active touches. Back paused again. |
| 530.7 s | End flight returned to Home. The process survived the final screenshot and offline check. |

The Android process used 1,194,069 KiB PSS at Home, 1,180,496 KiB on the runway and 1,086,708 KiB on return. The host also pays for the emulator, software renderer and file cache. A shader cache warning triggered recompilation. These timings describe test throughput only. The screenshots show keyboard hints and overlays competing with touch controls. Takeoff, a circuit, the native flight backend and performance on target hardware remain unverified.

The first Home capture showed the workbench before the buttons appeared. The [runner](../../tools/android/virtual.py) now waits for two newer app frames using SurfaceFlinger when presentation history is available. The following command repeats the installed-package test while the prepared export remains in CT 616. Follow [Uranio admission](../tools/test-hosts.md#uranio-android-admission) first.

```sh
tools/android/uranio.sh 93e63074c2d7ff399201f26d4b5cdb6905ce9252 preview8 phone
```

The second clean AVD booted in 38 s. The same installed hash passed the offline journey again in 566.17 s. All five screenshots passed, with presentation history available for all four transitions. The first one now shows the full Home menu. The throttle held at 98.90% through 0.346 m of taxi, cut returned it to zero and Resume advanced from tick 264 to 276 at idle. Home returned at 543.75 s. The 14 GiB container recorded no OOM kills in the samples.

The first two in-guest reports each recorded one completed journey and `ok=true`. The second outer launcher exited 2 after a live edit and returned no JSON. A separate capture preserved the report and screenshots. In a local reproduction a subprocess reading stdin could consume the trailing report commands from the streamed Bash script. The launcher now replaces itself with SSH and gives the Android client empty stdin. [Regression tests](../../tools/ci/test_android_virtual_ci.py) exercise both JSON and failure archives. I also replayed the second result through the corrected launcher with simulated SSH and Proxmox and compared the returned files byte for byte. Treat a nonzero outer status as a failed automation job even when the Android evidence survived.

A third clean AVD verified the corrected launcher with `phone --archive`. It returned exit status 0 and a 6,973,440-byte tar stream over SSH with the report, all five PNGs, emulator and app logs and three memory samples. The same installed hash passed, with throttle at 100% through 0.369 m of taxi, successful cut, pause and idle resume and Home at 763.90 s. Proxmox reported the guest stopped after the test.

| Run | AVD boot | Installation and journey | Total excluding queue and wrapper | Result |
| --- | ---: | ---: | ---: | --- |
| First | 36 s | 544.96 s | 9 min 41 s | Passed. Menu capture preceded its buttons. |
| Second | 38 s | 566.17 s | 10 min 4 s | Android passed. Outer script failed. |
| Third | 38 s | 798.69 s | 13 min 57 s | Passed including archive transfer and shutdown. |

The third command took 22 min 44 s wall time. About 8 min 34 s elapsed before the AVD launcher started, including the queue, admission checks and container boot. The remaining overhead includes archiving, transfer and shutdown. Use the small editor checks during iteration and reserve the full journey for package and runtime changes.

The other five CI cases, hosted runner, simultaneous gestures and repeated background interruptions remain untested on a running emulator. The SDK fixtures generated and checked split packages separately.

### Installed kernel probe

On 1 January 2027, Uranio ran the [AND-02 component probe](../../research/native-kernel/README.md#installed-android-component-probe) in a separate offline app. The source was the working tree based on `ef6ae8feff02b9aab7483dfe0d16862bbb1c6f9c` with local edits. Each run used a fresh Android 16 Google APIs x86_64 image, ARM64 translation through `libndk_translation.so`, 4,096-byte pages and the official Godot 4.8-beta2 release template at `cafc17a192acf67903910a68aeb3c076c0907a4b`. Godot reported ARM64, a fresh native class registration, ABI 2 and FPCR 0 both before and after the checks.

The first project used Godot's 60 Hz default. Both aircraft loaders correctly refused the resulting landing gear limits. The probe now reads the application's 240 Hz setting and checks it at runtime. A later trial truncated a single printed report at 1,023 bytes. The runner rejected it. The completed trials used ordered chunks and verified the whole result digest.

| Input or output | SHA-256 |
| --- | --- |
| Kernel source set | `3053ebbd7c64403b443f61e5f13bec461579dd28d8bdb3568533fe9b3d378501` |
| Candidate library before stripping | `3b6fa7a33204a30423517ccc197c7b2e78af83822911e5057ae6170012bf8a9b` |
| Candidate library after NDK stripping and in both packages | `88a7026851e146729c1b049e8045863be8575b815926a6bd36240eb60ae498d9` |
| Candidate AAB | `9c319701733182c66c6521f91e85428e106b48dc9ace16f6474aa6b2d6c6ea71` |
| Installed candidate APK | `98d9c56f8ddecc6d631f20a94f1b8373007637eeae269554da8cb8756cf1a160` |
| Installed control APK | `6bec9993880045291d5fc779aa1712efc6e1976d53f8eb120125396977dbb932` |

The candidate APK matched the on-device GDScript reference in 40,766 comparisons. These covered 38,878 scalar arithmetic cases, 248 literal spellings, 26 scalar and packed transport cases, 78 surface validation cases and 1,536 air and load comparisons. The aircraft checks used 256 independent states each for the Ugly Stik and Extra 300 Electric. They did not advance a trajectory.

With identical reference inputs and seed, the desktop `NK_MUTATION` control produced five differences in the Stik's global loads and three in its combined loads. The first difference appeared in global sample 34, indexed from zero. The control kept `passed=false`.

The editor reported an aborted scan and one ObjectDB instance at export shutdown. The test key was self-signed. Jarsigner verified the AAB using JarFile and warned that JarInputStream could not see the manifest at the start of the archive. These private packages provide no evidence of store acceptance. Native flight, accepted ticks, replay, 16 KB runtime behavior and physical-device performance remain open.

## Research findings

Each row addresses a different decision. The recommendations are proposals for OpenRC. Reports from other games or earlier engines describe risks to test here.

### Where to run Android

| # | Question and evidence | Application to OpenRC |
| --- | --- | --- |
| 1 | [Which guest ISA gets acceleration?](https://developer.android.com/studio/run/emulator-acceleration) | Match x86_64 to Uranio. Use ARM64 system images on an ARM64 host. Avoid a second full VM around the emulator. |
| 2 | [Can an x86 image load ARM libraries?](https://android-developers.googleblog.com/2020/03/run-arm-apps-on-android-emulator.html?hl=en) | Some Google images translate application code. Verify the ABI list and run the unchanged package before budgeting for another export. |
| 3 | [Can Proxmox expose a single device?](https://pve.proxmox.com/pve-docs/pct.conf.5.html) | The `dev[n]` option supports a path, ownership and mode. Scope KVM access to the proposed worker's group. The installed `pct help set --verbose` agrees. |
| 4 | [Has Google run the emulator in a container?](https://github.com/google/android-emulator-container-scripts) | Google's Linux examples pass KVM through. LXC on this host still needs a pilot. Keep the emulator independent of the parent OS installation. |
| 5 | [Is there a ready CI alternative?](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) | GitHub documents Android hardware acceleration on hosted Linux. Check free space first and separate export from emulation. |
| 6 | [Is a stock Android-x86 ISO sufficient?](https://www.android-x86.org/releases/releasenote-9-0-r2.html) | The 9.0-r2 image uses Android 9, below our API 30 minimum. |
| 7 | [Would Waydroid remove the ABI problem?](https://docs.waydro.id/usage/install-and-run-android-applications) | Its install guide warns about ARM-only apps on x86_64. Prefer an SDK image with declared translation. |
| 8 | [When is Cuttlefish worth trying?](https://source.android.com/docs/devices/cuttlefish/gpu) | It offers GfxStream and software rendering. Revisit for custom Android platform work after checking application ABI coverage. |
| 9 | [Is a smaller automated test device suitable?](https://developer.android.com/studio/test/managed-devices) | ATDs disable hardware rendering. Use a full AVD for the rendered scene and screenshot checks. |
| 10 | [Where can we isolate translation faults?](https://firebase.google.com/docs/test-lab/android/avds) | Test Lab offers Arm virtual devices with accelerated graphics. Keep this optional, subject to artifact sharing and quota. |

### Existing implementations and startup

| # | Question and evidence | Application to OpenRC |
| --- | --- | --- |
| 11 | [How does FreeOrion run a Godot game in CI?](https://github.com/freeorion/freeorion/blob/master/.github/workflows/_build-android.yml) | Reuse its separate emulator job pattern. Its Godot 3.6.3 and x86_64 build leave our 4.8 ARM64 case open. |
| 12 | [What does FreeOrion check after launch?](https://github.com/freeorion/freeorion/blob/master/.github/android-apk-launch.sh) | Resolve the launcher, capture a frame and look for game progress in logs. Replace long fixed sleeps with bounded state checks. |
| 13 | [How does Godot test Android upstream?](https://github.com/godotengine/godot/blob/master/.github/workflows/android_builds.yml) | Its instrumented tests use Firebase. Keep engine test results separate from player journeys in the installed game. |
| 14 | [How does another Godot game handle incomplete results?](https://github.com/spillity/seven-islands/blob/main/ci/check_results.py) | Seven Islands rejects missing reports and separates hardware thresholds. Adopt those two checks for virtual runs. |
| 15 | [Who already starts and stops an AVD in Actions?](https://github.com/ReactiveCircus/android-emulator-runner) | Reuse the action's boot timeout and test command. Override the old `swiftshader_indirect` example with a supported graphics mode. |
| 16 | [Which readiness signal does the action use?](https://github.com/ReactiveCircus/android-emulator-runner/blob/main/src/emulator-manager.ts) | It waits for `sys.boot_completed`. Add checks for the package manager, usable display and game state. |
| 17 | [How do we reproduce the SDK selection?](https://developer.android.com/tools/sdkmanager) | Keep the package list and record resolved tool and image revisions. Limit the emulator host to runtime dependencies. |
| 18 | [How do we isolate device state?](https://developer.android.com/tools/avdmanager) | Assign a separate AVD name and data path to each attempt with `create avd`. |
| 19 | [Can a server render without a desktop?](https://developer.android.com/studio/run/emulator-commandline) | Use `-no-window` and `-accel on`. Keep Godot rendering inside the guest. |
| 20 | [When is Quick Boot reliable?](https://developer.android.com/studio/run/emulator-snapshots) | Emulator, image or AVD changes invalidate saved state. Software graphics can make snapshots unreliable. Start cold. |

### What to install and observe

| # | Question and evidence | Application to OpenRC |
| --- | --- | --- |
| 21 | [How does the pinned Godot template deliver assets?](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/java/app/assetPackInstallTime/build.gradle) | The pack is required at install time. Prove first flight offline from both package forms. |
| 22 | [What can go wrong with the bundle?](https://github.com/godotengine/godot/issues/106582) | A past Godot export omitted assets. Keep an inventory of the installed splits and require the actual field to load. |
| 23 | [How do we derive the targeted installation?](https://developer.android.com/tools/bundletool) | Get the AVD spec, build its APK set from the same AAB, then use `install-apks` with an explicit device ID. |
| 24 | [Does local delivery prove store behavior?](https://developer.android.com/guide/playcore/asset-delivery/test) | Local testing exercises install-time content. Keep store installation, identity and updates as separate evidence. |
| 25 | [Which certificate signed each APK?](https://developer.android.com/tools/apksigner) | Use `verify --print-certs` for the universal APK and all delivered splits. Record the signer per installation. |
| 26 | [Is an APK correctly aligned?](https://developer.android.com/tools/zipalign) | Repeat `zipalign -c -P 16 -v 4` on delivered APKs that contain uncompressed libraries. |
| 27 | [Will the native libraries work with larger pages?](https://developer.android.com/guide/practices/page-sizes) | Inspect ELF segments too. Require `getconf PAGE_SIZE` to return `16384` and check compatibility mode before claiming coverage. |
| 28 | [Does an x86 16 KB image run an ARM kernel?](https://android-developers.googleblog.com/2024/08/adding-16-kb-page-size-to-android.html) | Its app-facing alignment can be simulated on a 4 KB kernel. Label that result explicitly. |
| 29 | [Which display did the test actually see?](https://developer.android.com/tools/adb) | Address the assigned serial for every command. Use `exec-out screencap -p` for screenshots from the AVD. |
| 30 | [Where should the first tick appear?](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/os_android.cpp#L94-L101) | Godot's Android logger uses the `godot` tag. Check that the release template emits the marker during the current launch. |
| 31 | [Could an old run pass the next one?](https://developer.android.com/tools/logcat) | Start a fresh time-bounded capture before launch. Correlate package, process and time. Keep system crash and ANR messages as well. |
| 32 | [Can a healthy process show a black field?](https://github.com/godotengine/godot/issues/74828) | A [fixed GLES3 defect](https://github.com/godotengine/godot/pull/74945) produced black frames. Test the visible runway and aircraft independently of logs. |
| 33 | [How should a software renderer failure be handled?](https://github.com/godotengine/godot/issues/109550) | A SwiftShader shader-link report warrants a second graphics backend on the same APK. Preserve both outcomes. |

### Input, recovery and reliability

| # | Question and evidence | Application to OpenRC |
| --- | --- | --- |
| 34 | [Will Godot expose UI nodes?](https://docs.godotengine.org/en/4.8/classes/class_accessibilityserver.html) | Android has an accessibility backend. Inspect the exported Home and Pause trees before depending on labels or bounds. |
| 35 | [How do we synchronize navigation?](https://developer.android.com/training/testing/other-components/ui-automator) | Wait for the intended element or window with a deadline. An idle accessibility tree alone says little about the 3D scene. |
| 36 | [Can Python drive simultaneous fingers?](https://pypi.org/project/uiautomator2/3.17.0/) | Try OpenATX `d.touch.perform_actions` with its matching helper. Keep it in the test environment and leave the APK intact. |
| 37 | [How do we schedule the third finger?](https://www.w3.org/TR/webdriver/#actions) | Use one touch source per finger with aligned action sequences and pauses. Their timing is independent of the 240 Hz simulation. |
| 38 | [Which contact should survive a lift?](https://developer.android.com/reference/android/view/MotionEvent) | Track pointer IDs through crossing and staggered lifts. The remaining pointer's array index can change. |
| 39 | [What does Godot receive?](https://docs.godotengine.org/en/4.8/classes/class_inputeventscreentouch.html) | Check touch indices and cancellation through the player's touch route. Synthetic mouse clicks cannot cover stick ownership. |
| 40 | [How can we verify the driver?](https://github.com/appium/appium-uiautomator2-driver/blob/master/docs/troubleshooting/index.md) | Use Android Pointer location to confirm three overlapping contacts in a separate diagnostic run. Remove overlays for visual comparisons. |
| 41 | [Which driver can reuse the gesture design?](https://github.com/appium/java-client/blob/master/docs/guides/gestures.md) | Appium sends multiple touch sequences in one `perform` operation. Use it if the smaller Python client fails contact validation. |
| 42 | [How can we find custom-drawn controls?](https://github.com/AirtestProject/Airtest) | Airtest offers template matching without game hooks. Use small stable UI regions only if accessibility is insufficient. |
| 43 | [Why avoid fixed coordinates?](https://link.springer.com/article/10.1007/s40869-019-00087-z) | The MAuto study discusses coordinate fragility across layouts and image matching on moving scenes. Anchor actions on stable controls. |
| 44 | [Should we add a game-specific intent?](https://firebase.google.com/docs/test-lab/android/game-loop) | Game Loop needs in-app scenario support and Firebase discourages virtual runs. Keep the normal launch path for now. |
| 45 | [When can Android kill a suspended game?](https://docs.godotengine.org/en/4.8/tutorials/inputs/handling_quit_requests.html) | Test suspension with the process intact separately from process death and a fresh launch. |
| 46 | [Does a Back key test the edge gesture?](https://developer.android.com/guide/navigation/custom-back/predictive-back-gesture) | Exercise both navigation modes. Include a cancelled edge swipe near each stick. |
| 47 | [Can we reproduce a notch?](https://developer.android.com/develop/ui/views/layout/display-cutout) | Simulate a cutout using Android developer options and repeat the controls in both landscape directions. |
| 48 | [How do we reproduce intermittent failures?](https://2024.issta.org/details/issta-2024-papers/120/Reproducing-Timing-Dependent-GUI-Flaky-Tests-in-Android-Apps-via-a-Single-Event-Delay) | The ISSTA study varied specific event delays. Move the interruption across loading boundaries and retain the order and time of each event. |
| 49 | [How do we investigate a hang?](https://perfetto.dev/docs/getting-started/system-tracing) | Capture a bounded system trace on reproduction. Collect [process memory](https://developer.android.com/tools/dumpsys) at Home, flight and return. |
| 50 | [Can a virtual result qualify speed?](https://developer.android.com/topic/performance/benchmarking/macrobenchmark-overview) | Measure the test pipeline's latency and reliability. Keep phone FPS, thermals, battery and control latency open. |
