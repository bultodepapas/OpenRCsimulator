# Android ARM64 preview

Use the [CI workflow](../../.github/workflows/ci.yml) to build test packages from the same source as PC. A push of an annotated `v*` release tag selects the Android job after the shared preflight. For a trial, select **CI → Run workflow**, choose the revision and enable **Build Android ARM64 test packages and run a virtual phone without publishing**. Ordinary pushes to main and pull requests skip the Android export.

The job checks the selected commit, tag object and companion qualification. [The exporter](preview.py) derives one preset from the desktop resource filters, imports a disposable copy of the tracked project and exports one Gradle bundle. [Google bundletool](https://github.com/google/bundletool/releases/tag/1.18.3) writes the universal APK directly to a scratch directory on the output volume. This avoids a second Godot export and an intermediate APK set archive.

Large install-time packs need special handling. At 1.9 billion uncompressed asset bytes the exporter uses the pinned [bundletool API](CompressAssets.java) to set [install-time asset compression](https://github.com/google/bundletool/blob/1.18.3/src/main/proto/config.proto#L35-L65). It signs the resulting bundle with the current trial key, compares asset paths, sizes and CRCs, and checks 16 KB native alignment again. This threshold leaves room for the engine and ZIP overhead. The exporter rejects universal APKs at or above 2 GiB because [the first installation](../../docs/research/android-virtual-2027-01-01.md#implementation-trial) failed on API 36. Record the compressed trial separately from the original.

## Collect the result

Download `android-preview-apk-<commit>-<attempt>` for the direct install or `android-preview-aab-<commit>-<attempt>` for splits within three days. Each artifact contains its selected package and the same export report. Treat both as visible to readers of the workflow.

| File | What to check |
| --- | --- |
| `*.apk` | The installable ARM64 preview. The exporter checks the APK signature, ZIP alignment, app ID, version, SDK levels and absence of Internet permission. |
| `*.aab` | The bundle used to build that APK. The [split test](#run-a-virtual-device) uses [bundletool](https://developer.android.com/tools/bundletool) with the live device profile. |
| `preview.json` | Match the source commit and tag to the PC candidate. Compare package hashes, sizes, native libraries and stage durations. The report appears only after both package inspections pass. |

Both archives must contain the ARM64 engine, Godot resource index, project settings, touch scripts, the preview observer, build identity, aircraft proofs and unchanged Ugly Stik data. Product telemetry configuration is rejected. A successful export still needs the [offline phone flight](../../docs/plans/android.md#and-01-install-and-fly) and [native physics checks](../../docs/plans/android.md#and-02-qualify-native-flight).

The [library checks](native.py) require little-endian ARM64 shared objects in the base module. Each library must have the same name and SHA-256 in both packages. The report records its byte count, number of load segments and minimum alignment in bytes. For [16 KB page support](https://developer.android.com/guide/practices/page-sizes), the exporter checks ELF load and RELRO boundaries, the bundle's `PAGE_ALIGNMENT_16K` instruction and uncompressed APK libraries with `zipalign -c -P 16 4`. The export report always says `device_tested=false`. Record device results separately.

The preview uses `org.openrcsimulator.preview` and a fresh test key per build. Use a clean test device or profile. Separate attempts cannot update each other in place. Keys stay out of artifacts and caches. The version name preserves the PC prerelease suffix. CI uses the workflow run number for the preview code. Local trials use code 1. Production signing and version allocation belong to [coordinated delivery](../../docs/plans/android.md#one-release-for-android-and-pc). The job has no publication step and desktop publication remains independent during qualification.

## Run a virtual device

**Current scope is virtual only.** Choose `android_trial` for one clean 1920×1080 flight. Choose `android_extended` for all six cases. Annotated release tags also select all six. Each job downloads one artifact by ID from its own build and keeps the evidence for three days. Only `splits` downloads the AAB. The other five cases use the APK. At most two hosted jobs run concurrently. Android failures leave the separate desktop gates unchanged.

| Case | AVD | Installation and checks |
| --- | --- | --- |
| `phone` | API 36, 1920×1080 | Universal APK. Verify Home, Fly, first accepted tick, runway, throttle pickup and hold, at least 30 cm of taxi, cut, Back, pause, resume at idle and return Home. |
| `minimum` | API 30, 1920×1080 | Same APK and basic journey at the trial minimum. |
| `page16k` | API 36, 16 KB pages | Require 16384 bytes and [disable both compatibility switches](https://developer.android.com/guide/practices/page-sizes#16kb-compat-mode) before installing. |
| `wide` | API 36, 2400×1080 | Two flights with both transmitter modes, three fingers, backgrounding during loading and a powered taxi, explicit resume at idle, then process death and reopening. |
| `splits` | API 36, 1920×1080 | Same extended checks after installing device-specific splits from the same AAB. |
| `cycles` | API 36, 1920×1080 | Ten successive journeys in one process before the restart check. |

The [installer](install_preview.py) checks both export receipts and verifies the selected payload’s hash, embedded build identity and native library inventory. The other payload can stay on the build host. For splits it reads the AVD profile, signs a new split set with a disposable key and uses `adb install-multiple`. It checks signatures, alignment, manifest, installed ABI and the SHA-256 of each installed file. These are clean installs. Neither path tests upgrades or Play delivery.

The [runner](virtual.py) requires a booted emulator with ARM64 support. It disables networking and verifies offline status before installation and again at the end. The [preview-only observer](../../app/ui/android_preview_observer.gd) reports real control positions and selected state transitions. It reads the game without a debug server or command channel. ADB and [UIAutomator2](https://github.com/openatx/uiautomator2) inject Android input. The accepted tick, commit, aircraft, field, solver and driver must match. The report retains Godot warnings with their same-thread source and backtrace lines. Unrecognized Godot error records, script errors and crashes fail the run.

Review the PNGs for the correct airplane, landscape and controls. The automatic check requires the requested dimensions and rejects sparse highlights on a flat center. Runway, taxi and cut captures must also show contrast in at least three of four tiles across two of three rows in the central region, away from stick and button overlays. These checks cannot identify the scene.

Godot can report a menu before Android displays it. For stable menus and the runway, the runner waits up to 30 seconds for two new frames on the game's SurfaceView. If the image provides no presentation history, the report lists affected captures under `unmeasured_presentation`. Check those images manually. A stalled measured surface fails the run.

### On a prepared Linux host

Follow [host admission](../../docs/tools/test-hosts.md) and [prepare the SDK](#reproduce-on-linux). Use a trusted checkout with KVM access and a free emulator port 5554. Keep the client dependencies in a virtual environment. Install only the selected SDK images. The extra images use `android-30;google_apis` or `android-36;google_apis_ps16k` in place of `android-36;google_apis`.

```sh
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
sdkmanager --install emulator platform-tools 'system-images;android-36;google_apis;x86_64'
python3 -m venv tmp/virtual-venv
. tmp/virtual-venv/bin/activate
python3 -m pip install --only-binary=:all: Pillow==12.3.0 uiautomator2==3.17.0
tools/android/run_virtual.sh "$out" "$(git rev-parse HEAD)" "tmp/virtual-$(date +%s)" phone
```

Use the preview directory from the [local export](#reproduce-on-linux) as `$out`. For downloaded artifacts use the matching trusted full commit instead of an unrelated checkout. [The launcher](run_virtual.sh) creates a fresh AVD in a temporary directory, requires hardware acceleration and checks the AVD name before changing settings. It stops its own emulator and removes its disposable profile on exit. Change the last argument to select a case.

### Repeat on Uranio

Only after [checking the host](../../docs/tools/test-hosts.md#uranio-android-admission), run `tools/android/uranio.sh COMMIT PREVIEW_DIRECTORY phone` from the development VM. Pass the full tested Git SHA and a single directory name under `/home/openrc/src/tmp` in CT 616. The guest needs the same runner in `src`, a trusted preview and its SDK and client paths in `/home/openrc/lab-env`. The launcher starts the stopped guest, runs the check as `openrc`, prints the evidence location and JSON report and shuts down the guest. It never installs software on Proxmox or opens ADB to the LAN.

To collect the screenshots, logs and report before shutdown, append `--archive` and redirect stdout to a new file. The launcher also returns available evidence on a failed run and preserves the failure status. Treat the logs as local diagnostics.

```sh
archive="tmp/android-phone-$(date +%s).tar"
tools/android/uranio.sh "$commit" "$preview_directory" phone --archive > "$archive"
tar -xOf "$archive" flight/summary.json
```

For local runs check `emulator.log`, then `flight/summary.json`, `flight/logcat.log` and the PNGs. CI puts the flight files at the root of its evidence folder. Require exit zero, `ok=true` and the requested number of completed journeys. A missing report, crash, ANR, Godot error, timeout or failed image check leaves the run unverified. Keep the original failure and use a new output directory on retry. For coverage limits and the follow-up manual cases see [the Android plan](../../docs/plans/android.md#virtual-device-tests).

### Diagnose ARM translation

The [original crash near Home](../../docs/research/android-virtual-2027-01-01.md#scenery-audio-at-the-home-transition) also reproduced without translation. The local `x86` case selects a separate **x86_64** APK, with the same game and the regular audio driver. It runs on the same Google APIs AVD. Use this to exercise controls without loading ARM64 code through the native bridge. Continue to test the [regular ARM64 APK](../../docs/research/android-virtual-2027-01-01.md#verified-arm64-journey) under `phone`. Keep the two results separate.

After the same [Linux setup and companion qualification](#reproduce-on-linux), use a new directory outside the project for every export. On the prepared guest select the case with `tools/android/uranio.sh COMMIT DIRECTORY x86`.

```sh
out="$PWD/tmp/android-x86-$(date +%s)"
python3 -B tools/android/preview.py --emulator-x86-64 --reuse-imports --out "$out"
tools/android/run_virtual.sh "$out" "$(git rev-parse HEAD)" "tmp/x86-$(date +%s)" x86
```

Check the `emulator_x86_64` export flag, ELF machine, package path, Android's selected ABI and the installed hash. The launcher requires an x86_64 image for this case. The default installer, split installation and CI reject this alternate package. A successful x86_64 run leaves ARM64 acceptance open.

The [installed kernel probe](../../research/native-kernel/README.md#installed-android-component-probe) uses the same Android export and emulator tools with its own application ID. Its `kernel`, `kernel-splits` and `kernel-mutant` cases take a probe receipt digest. Preview cases continue to take a PC source commit.

## Exercise the phone preview

1. Start in airplane mode with no hardware radio selected. On Home, choose the Ugly Stik at Club Field and a runway start. The preview targets ordinary fixed-wing flights. Other routes, lessons and vehicle families still need separate work.
2. Choose **Settings → Interface → Stick mode**. Mode 2 puts throttle on the left. Mode 1 puts it on the right. Rudder stays on the left and roll stays on the right. Pull back for nose up. The mode persists independently of the HUD radio image. Back on Home, check **Touch** and the selected mode. Selecting a flight radio should display the radio name instead.
3. Tap **Fly**. In [Logcat](https://developer.android.com/tools/logcat), look for `ANDROID_FLIGHT`. Match the commit to `preview.json`, the aircraft to `jensen-das-ugly-stik-60` and the field to `club_field`. Record the first accepted tick, renderer, driver and actual backend. The current test route requests `gdscript_reference`.
4. In the Pilot overlay preset, check that flight data, warnings and wind clear the top buttons and the two sticks. The touch layout hides the keyboard guide and the extra radio image. Selecting a physical radio restores the saved overlay choices.
5. Drag from the low throttle handle and lift. Throttle should hold. Touching elsewhere must leave its position unchanged until the finger reaches the handle. Cross the two fingers, then press **Throttle cut** with a third finger. Verify that roll and pitch still respond. Lift the throttle thumb and pick it up at idle to restore power.
6. Try Camera, rates, Pause, Restart and End flight. Use Android Back to cancel loading, dismiss Settings, pause a flight or request confirmation on Home. Verify that a second Back at Pause keeps the aircraft paused. Switch apps during a powered taxi and try a screen lock separately. Check for a single pause menu. The first flight sample after an explicit Resume must show an advancing tick, idle throttle, no held cut and no captured fingers.
7. Without touching the sticks, try the Ugly Stik airborne start and the Moonrunner X99 hand launch. Check for 50% and 100% throttle respectively on Fly and Restart. Continue from Pause must return at idle. Repeat for the other stick mode and the AAB split install.

The [input test](../../app/tests/test_android_touch.gd) and [app test](../../app/tests/test_android_preview.gd) use synthetic events with the [checked runner](../../docs/tools/shared.md#one-godot-script). They cannot establish device gesture handling, real display insets, thermal behavior or pilot acceptance.

## Reproduce on Linux

Choose an [eligible build host](../../docs/tools/test-hosts.md) with space for the project copy, imports, Gradle intermediates and both packages. Start from a clean checkout with Git history, Python 3.11+, Bash, curl, unzip and the [pinned Godot prerequisites](../../docs/TOOLS.md#developer-setup). Include [the square launcher mark](../../site/favicon.svg) in sparse build checkouts. Set `JAVA_HOME` to JDK 17 and `ANDROID_HOME` to an Android SDK with the [matching platform, Build Tools, NDK and CMake](../../docs/plans/android.md#and-01-install-and-fly). Install both Build Tools 35.0.0 for the template’s dataLib and 36.1.0 for the app. Allow downloads for the verified editor, templates, bundletool and Gradle dependencies. Follow [companion qualification](../companions/README.md#automatic-qualification) if a binding is required.

Run from the repository root. Local trials use the current commit and numeric project version. Use tag CI to test the full release identity.

```sh
export OPENRC_TELEMETRY_DISABLE=1
out="tmp/android-preview-$(date +%s)"
python3 -B tools/android/preview.py --out "$out"
```

For repeated local trials after a trusted import with the same pinned editor, add `--reuse-imports` to copy the local media cache into the disposable project. The checked import still runs. CI always starts fresh. Inspect the checked Godot logs in `$out/checks` after a failure. Retry in a new directory. Do not distribute partial output. For a clean ARM64 test device, verify the report first, then use `adb install "$out"/*.apk` and record the actual backend and renderer.

To isolate an Android audio crash in a local trial, add `--diagnostic-no-audio` to the exporter and use a new output directory. This changes the Godot driver to Dummy while retaining the Compatibility renderer. The emulator's `-noaudio` option by itself still allows Android to create AudioTrack threads. Check the `-diagnostic-no-audio` filename, `diagnostic_no_audio` in the export and installation reports and the runtime `ANDROID_AUDIO Dummy` marker. CI rejects this diagnostic. A successful diagnostic only covers that configuration. Preserve the paired failure and retest the regular export before clearing a crash.

For quick checks without the SDK, run the package fixtures and workflow linter.

```sh
python3 -B -m unittest discover -s tools/ci -p 'test_android*.py'
python3 -B -m unittest tools.godot.test_get_templates
shellcheck tools/android/run_virtual.sh tools/android/uranio.sh
actionlint .github/workflows/ci.yml
```

### Check packaging without a full export

After changing Android tooling, exercise the real SDK on a small fixture. Set `JAVA_HOME` and `ANDROID_HOME` as above. Use JDK 17 with `keytool` and `jarsigner`, platform 36 and Build Tools 36.1.0. With a full JDK the fixture also forces the large-pack compression path. A runtime without `jarsigner` omits that step. Download the [matching Godot release AAR](https://github.com/godotengine/godot-builds/releases/tag/4.8-beta2) and check its [published digest](../../docs/research/android-delivery-2027-01-01.md#arm64-packaging-check). Point the test at the verified file.

```sh
export OPENRC_TELEMETRY_DISABLE=1
export OPENRC_ANDROID_TEST_AAR="$PWD/tmp/godot-lib.4.8.beta2.template_release.aar"
python3 -B -m unittest tools.ci.test_android.AndroidPreviewTests.test_sdk_packaging
```

The [SDK test](../ci/test_android.py) builds a temporary bundle with the AAR's ARM64 libraries and synthetic game resources. It checks the signed universal APK and the splits generated for an ARM64 device profile, including asset delivery. It performs no install and produces no distributable application. Leave `OPENRC_ANDROID_TEST_AAR` unset for the fast offline checks.
