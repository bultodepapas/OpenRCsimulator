# Android ARM64 preview

Use the [CI workflow](../../.github/workflows/ci.yml) to build test packages from the same source as PC. A push of an annotated `v*` release tag selects the Android job after the shared preflight. For a trial, select **CI → Run workflow**, choose the revision and enable **Build Android ARM64 test packages without publishing**. Ordinary pushes to main and pull requests skip the Android export.

The job checks the selected commit, tag object and companion qualification. [The exporter](preview.py) derives one preset from the desktop resource filters, imports a disposable copy of the tracked project and exports one Gradle bundle. [Google bundletool](https://github.com/google/bundletool/releases/tag/1.18.3) builds the universal APK from that AAB. This keeps both formats on the same content and avoids a second Godot export.

## Collect the result

Download the matching `android-preview-<commit>-<attempt>` artifact within three days. Treat it as visible to readers of the workflow. It contains three files.

| File | What to check |
| --- | --- |
| `*.apk` | The installable ARM64 preview. The exporter checks the APK signature, ZIP alignment, app ID, version, SDK levels and absence of Internet permission. |
| `*.aab` | The bundle used to build that APK. Test the device-specific splits separately with [bundletool](https://developer.android.com/tools/bundletool). |
| `preview.json` | Match the source commit and tag to the PC candidate. Compare package hashes, sizes and stage durations. The report appears only after both package inspections pass. |

Both archives must contain the ARM64 engine, Godot resource index, build identity, aircraft proofs and unchanged Ugly Stik data. Product telemetry configuration is rejected. A successful export still needs the [offline phone flight](../../docs/plans/android.md#and-01-install-and-fly) and [native physics checks](../../docs/plans/android.md#and-02-qualify-native-flight).

The preview uses `org.openrcsimulator.preview` and a fresh test key per build. Use a clean test device or profile. Separate attempts cannot update each other in place. Keys stay out of artifacts and caches. The version name preserves the PC prerelease suffix. CI uses the workflow run number for the preview code. Local trials use code 1. Production signing and version allocation belong to [coordinated delivery](../../docs/plans/android.md#one-release-for-android-and-pc). The job has no publication step and desktop publication remains independent during qualification.

## Reproduce on Linux

Choose an [eligible build host](../../docs/tools/test-hosts.md) with space for the project copy, imports, Gradle intermediates and both packages. Start from a clean checkout with Git history, Python 3.11+, Bash, curl, unzip and the [pinned Godot prerequisites](../../docs/TOOLS.md#developer-setup). Set `JAVA_HOME` to JDK 17 and `ANDROID_HOME` to an Android SDK with the [matching platform, Build Tools, NDK and CMake](../../docs/plans/android.md#and-01-install-and-fly). Allow downloads for the verified editor, templates, bundletool and Gradle dependencies. Follow [companion qualification](../companions/README.md#automatic-qualification) if a binding is required.

Run from the repository root. Local trials use the current commit and numeric project version. Use tag CI to test the full release identity.

```sh
export OPENRC_TELEMETRY_DISABLE=1
out="tmp/android-preview-$(date +%s)"
python3 -B tools/android/preview.py --out "$out"
```

Inspect the checked Godot logs in `$out/checks` after a failure. Retry in a new directory. Do not distribute partial output. For a clean ARM64 test device, verify the report first, then use `adb install "$out"/*.apk` and record the actual backend and renderer.

For quick checks without the SDK, run the package fixtures and workflow linter.

```sh
python3 -B -m unittest tools.ci.test_android tools.godot.test_get_templates
actionlint .github/workflows/ci.yml
```
