# Android distribution research

**1 January 2027 · Proposal evidence.** Build a private APK for early device work and an Android App Bundle (AAB) for Google Play as soon as the same flight runs. Try the pinned engine’s existing install-time asset pack first. A successful APK alone leaves split installation, size and update behavior untested. The [current presets](../../app/export_presets.cfg) cover desktops. This review examined source, platform documentation and a small packaging fixture. The full simulator, store account and devices remain untested on Android.

## ARM64 packaging check

On 1 January 2027 the [SDK test](../../tools/android/README.md#check-packaging-without-a-full-export) passed on Linux x86-64 with Temurin 17, Android platform 36, Build Tools 36.1.0 and [bundletool 1.18.3](https://github.com/google/bundletool/releases/tag/1.18.3). The [official Godot 4.8-beta2 release](https://github.com/godotengine/godot-builds/releases/tag/4.8-beta2) supplied `godot-lib.4.8.beta2.template_release.aar`. Its SHA-256 matched the [release metadata](https://api.github.com/repos/godotengine/godot-builds/releases/tags/4.8-beta2) at `38727b581e80b58605d7c8d89ea78cf11edeace46c2d24f038bfe114cf5c9c12`.

| ARM64 library | Bytes | SHA-256 |
| --- | ---: | --- |
| `libgodot_android.so` | 64,818,536 | `120b97bb6474c5662c68dff313a9ca7dd9e3dedd0204cc9ead156a44283c3fd6` |
| `libc++_shared.so` | 1,374,336 | `c4c2fe5cbcb1fba0003a31fc7ab29a9bb12df6cc187ec45a806462540e83d93b` |

For each library, `readelf -Wl` and the [archive inspector](../../tools/android/native.py) found three load segments with 16,384-byte alignment. Each RELRO region ended at the boundary of its containing load segment. Both hashes matched across the AAB, universal APK and ARM64 split. The fixture explicitly requested [16 KB alignment](https://developer.android.com/guide/practices/page-sizes). APK signature and ZIP alignment checks passed for both delivery paths. The API 36 ARM64 profile received a separate install-time asset split with the expected test identity and aircraft fixture.

The universal APK declared minimum API 30. The base split generated for API 36 declared minimum 32. Repeating the split check with `sdkVersion` set to 30 in the device specification produced a base split with minimum 30. All three targeted API 36. The [manifest check](../../tools/android/preview.py) requires the advertised minimum on the universal APK. A targeted split may raise its minimum up to the selected device's API level.

The test used a minimal manifest and synthetic assets. It exercised packaging without the Godot Gradle export, flight kernel, Play processing, emulator or hardware. It gives no estimate of the simulator's download size or runtime performance.

## Measure the right package

At OpenRC revision `1f6383d4c95ed85bf22a91534e756cc452f5ec6f`, the tracked files under `app/assets/` total 1,648,435,149 bytes. Aircraft account for 548,630,270 bytes, landscape for 294,401,755, vehicle paints for 195,124,373 and skin kits for 169,810,300. Reproduce these source totals by summing the blob sizes in `git ls-tree -lr 1f6383d4c -- app/assets/` by directory. The [desktop filters](../../app/export_presets.cfg) include skin-kit ZIPs. Check those first if the mobile build omits Workshop. Imported resources, export plugins, compression and native libraries change the installed result.

OpenRC’s [desktop downloads](../../README.md) are about 1.5 GB per platform. That figure cannot predict the size of an Android asset pack. The pinned Godot exporter [requires Gradle for AAB](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/export/export_plugin.cpp#L2057-L2058) and [routes AAB resources](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/export/export_plugin.cpp#L554-L558) to [a single pack](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/java/app/build.gradle#L119) configured for [install-time delivery](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/java/app/assetPackInstallTime/build.gradle#L5-L9). Check the pack contents against the aircraft, field, localization, audio and license manifests.

[Play Console’s size limits](https://support.google.com/googleplay/android-developer/answer/9859372?hl=en) use **compressed download size**. The dedicated limits page distinguishes the 200 MB mobile-data warning from the limits below. Recheck these figures on submission.

| Component | Published limit | OpenRC check |
| --- | --- | --- |
| Base module | 500 MB | Inspect the engine, native libraries and Android resources. |
| Each asset pack | 1.5 GB | Check Godot’s single pack independently. |
| All modules and install-time packs combined | 4 GB | Include every required split for each supported device. |

Use [bundletool](https://developer.android.com/tools/bundletool) to generate APK sets, install the matching splits and estimate compressed downloads with `get-size total`. Compare with Play Console’s calculation on the same bundle. Record installed bytes and free space needed during upgrade separately. Test first launch in airplane mode after a completed Play install.

If the single pack is too large, trim unused resources first. Only then prototype additional packs. Keep required content available at launch. Put optional scenery or audio in a later download only if OpenRC can verify the version, find the files again each session, retry interrupted downloads and hide unavailable choices. [Play Asset Delivery](https://developer.android.com/guide/playcore/asset-delivery) permits assets without executable code. Keep native extensions in the app. Fast-follow and on-demand files can move, disappear or become invalid after updates. Their integration with OpenRC remains unproven.

## Decide identity before public distribution

- **Play.** New apps require an [AAB](https://developer.android.com/guide/app-bundle). Sign the upload with a protected upload key. [Play App Signing](https://developer.android.com/studio/publish/app-signing) signs the delivered APKs. If the project must independently sign compatible APKs for another store, supply the project’s app signing key when enrolling. Keep private keys outside the repository.
- **Direct download.** A [website APK](https://developer.android.com/distribute/marketing-tools/alternative-distribution) needs user opt-in for the installation source. Test a complete signed APK independently of Play. Give private builds a distinct application ID. To support switching public channels in place, test both directions with [matching IDs, compatible certificates](https://developer.android.com/google/play/app-updates) and [increasing version codes](https://developer.android.com/studio/publish/versioning).
- **Registration.** Check developer identity and package registration in Play Console, or Android Developer Console for exclusive off-Play distribution. [Verification protections](https://developer.android.com/developer-verification) began on 30 September 2026 for [participating stores](https://developer.android.com/developer-verification/guides) on certified Android 8+ devices in Brazil, Indonesia, Singapore and Thailand. Google plans broader coverage in 2027. Check each intended region and installer before promising availability.

## Qualify the candidate

1. **Inspect delivered binaries.** For phones and tablets, [Play requires target API 36 or higher](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en). [Godot’s pinned defaults](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/platform/android/java/app/config.gradle#L1-L20) target 36 with minimum 24. Choose the supported minimum from device tests. Verify [16 KB page support](https://developer.android.com/guide/practices/page-sizes) across every 64-bit library, APK alignment and execution on a 16 KB system.
2. **Test privately.** Start on the internal track. Before closed testing, inspect the merged manifest, bundled SDKs and observed network traffic. For an offline release, omit [telemetry configuration](../../app/telemetry/telemetry_release.gd) and disable automatic and manual [desktop update requests](../../app/app_state/update_checker.gd). Verify both with networking available.
3. **Prepare disclosures.** [Data safety](https://support.google.com/googleplay/android-developer/answer/10787469?hl=en) covers closed, open and production tracks even with zero collection. Exclusively internal tests are exempt from that form. Link the [privacy policy](https://support.google.com/googleplay/android-developer/answer/10144311?hl=en) in Play Console and provide it or its link in the app. Complete [audience, advertising and rating declarations](https://support.google.com/googleplay/android-developer/answer/9859455?hl=en).
4. **Check the account.** For [personal accounts created after 13 November 2023](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en), at least 12 testers must remain opted into a closed test continuously for the preceding 14 days before applying for production access. Retain feedback and fixes. Approval is a separate step.
5. **Rehearse recovery.** Use closed testing to limit first-launch exposure. [Percentage rollouts](https://support.google.com/googleplay/android-developer/answer/6346149?hl=en) apply only to updates. The [first release on a track cannot be halted](https://support.google.com/googleplay/android-developer/answer/16285429?hl=en). Halting later updates leaves affected installs in place. Rehearse shipping a corrected build with a higher version code that can still read existing profiles and recordings.
