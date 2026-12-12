# OpenRC Simulator | Optional desktop installation

**Engineering decision brief · 12 December 2026 · Proposed for DT-09 and DT-12**

Reviewed [main at e6e15d3](https://github.com/bultodepapas/OpenRCsimulator/tree/e6e15d3726db167c92e6148bd1af7262a11efedd) and the [v0.5.3 public release](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/v0.5.3), built from [b1f094e](https://github.com/bultodepapas/OpenRCsimulator/tree/b1f094e3f178b3c0cea25d086ace691f3a0e11cb). This dated study records the first installation proposal. Follow the [combined plan](../../../plans/desktop-installation/plan.md) for sequencing and the [update investigation](updates.md) for replacement and recovery. The [adversarial review](adversarial-review.md) narrows the pilot and records the evidence for these revisions. No public release or player installation was changed.

## Decision

Keep **Portable ZIP** for every supported desktop. Add **Install** wherever the platform has passed its own tests. Both choices should deliver the same tested game files for a given platform and version. Launch the simulator directly, without an account, background service, recurring installer prompt or mandatory update.

| Platform | Recommended first release | What the player gets | What still downloads |
| --- | --- | --- | --- |
| Windows x86_64 | Small signed `Setup.exe` built with Inno Setup | Per-user installation, Start menu entry, optional desktop shortcut, repair and standard uninstall | Exact local ZIP required for the pilot. A bounded online download is a later option |
| Linux x86_64 | Optional **Install for me** action supplied with the ZIP | A permanent copy in the user's home, applications menu entry, icon and removal action | Nothing extra after the ZIP. Later, a small `.flatpakref` can start a software-center install |
| macOS Universal | Signed and notarized DMG alongside ZIP | Drag a single OpenRC folder into Applications. Open the app and optionally pin it to the Dock | A full disk image. A small signed downloader is a separate option if a tiny first download is essential |

**Start on Windows.** Reusing the same ZIP provides offline installation for players who already have it and avoids publishing a second game-sized Windows file. Prototype Linux integration in parallel. Start Apple signing work early because the existing checks target an ad-hoc development signature.

A small first download only reduces the size of the setup program. Installation improves discoverability, makes repairs easier and prevents a user from losing shortcuts when they clear Downloads. It adds signing, testing and support work. Players on unreliable connections can still keep and reuse the ZIP. Expect no change in flight performance from installation alone.

## What ships today

The [release metadata](https://api.github.com/repos/bultodepapas/OpenRCsimulator/releases/tags/v0.5.3) lists three game archives and `linux-abi.json`, `release-manifest.json` and `SHA256SUMS`. The figures below are compressed sizes from GitHub. Installed sizes must be measured during packaging.

| ZIP | Exact bytes | Decimal GB | Share of 2 GiB | Distance to boundary |
| --- | ---: | ---: | ---: | ---: |
| Windows | 1,866,526,627 | 1.867 | 86.92% | 267.94 MiB |
| Linux | 1,860,048,269 | 1.860 | 86.62% | 274.12 MiB |
| macOS | 1,888,925,643 | 1.889 | 87.96% | 246.58 MiB |

[GitHub limits each release asset to less than 2 GiB](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases#storage-and-bandwidth-quotas). This limit applies to each ZIP, DMG and bundled installer separately. Publishing a small downloader does not make an oversized ZIP eligible. Add a warning at 90% as a project choice, fail at 2,147,483,648 bytes, and measure each proposed package before making it public. Investigate duplicate resources and optional scenery packs before the limit becomes urgent. A future split must also preserve a complete offline route and work with the ZIP-based update checks.

The [exporter](../../../../app/export.sh#L172-L205) prepares native packages on Linux and [assembles all three archives](../../../../app/export.sh#L447-L470). The [presets](../../../../app/export_presets.cfg#L18-L72) embed game data in the Windows and Linux executables. The Windows/Linux package includes libraries and receipts alongside the executable. The public Mac bundle runs the reference evaluator. The [first-launch instructions](../../../../docs/FIRST-LAUNCH.md#L13-L26) describe its signing and receipt requirements. Universal CPU support and the separate experimental native physics build are distinct claims.

## The player experience

1. **Choose.** Present two choices on the website, with architecture, version and actual transfer size. Label Windows setup, for example, **Setup for Windows · requires the matching 1.87 GB ZIP** using v0.5.3 as an illustration. Only advertise a single-click online option once that path passes. Show **Portable ZIP · extract and run** next to it. Linux can offer **Download ZIP · run or install** while both choices start from one file.
2. **Confirm.** Show destination, space needed on the destination and temporary volumes, data preservation, publisher and whether local bytes can be reused. Enable a normal menu entry by default on Windows and Linux. Leave desktop shortcuts and launch after installation optional. Preserve prior choices during repair.
3. **Install.** Offer progress, cancel and retry. Verify the complete candidate before switching shortcuts. If the game is open, ask the player to quit normally so Workshop changes and flight recordings can finish. Never force a process exit.
4. **Play.** Start the game directly. Keep the existing [GitHub update notice](../../../../docs/plans/github-updates.md) and browser download for now. Treat unattended updates as a later project. An offline launch must remain possible.
5. **Remove or repair.** Show what will be removed. Retain every profile and user-created file. On Mac, inspect the folder for player additions before manually moving the owned copy to Trash. On Linux, provide a visible removal action plus a documented command for a damaged installation.

### Portable and installed copies can coexist

[Godot's default user data directory](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html) uses the [project name](../../../../app/project.godot#L5-L10). With today's configuration, two ordinary copies run by the same OS user normally share a profile.

| System | Typical player data location |
| --- | --- |
| Windows | `%APPDATA%\Godot\app_userdata\OpenRC Simulator` |
| Linux | `$XDG_DATA_HOME/godot/app_userdata/OpenRC Simulator` with `~/.local/share` as the usual data root |
| macOS | `~/Library/Application Support/Godot/app_userdata/OpenRC Simulator` |

Preserve all of `user://`, custom content and external logs, including radio calibration, controller mappings, settings, Workshop work, replays and statistics. Never claim or remove a portable folder. Prevent two versions writing the same profile concurrently. Check schema compatibility before allowing an older build to write after a newer one. If a migration is needed, require owner-controlled isolation before any engine access and test recovery without restoring stale content. Defer incompatible upgrades when an older writer cannot be excluded. Restoring executable files alone cannot undo a profile migration. A separately isolated travel profile can be designed later.

## Windows | A small online and offline Setup

Use a pinned [Inno Setup](https://jrsoftware.org/inno-setup/downloads) x64 toolchain. Version 7.1.1 was listed at review time. Record the compiler digest in CI. Set a **proposed goal under 10 MiB** for the signed setup program. Measure it before advertising a size.

- Keep a [stable AppId and install mode](https://jrsoftware.org/inno-setup/documentation/topic_sameappnotes.htm) across upgrades. Use [`PrivilegesRequired=lowest`](https://jrsoftware.org/inno-setup/documentation/topic_setup_privilegesrequired.htm), a per-user default under `%LOCALAPPDATA%\Programs\OpenRC Simulator` and a writable custom drive option. Avoid system folders, registry changes for other users, drivers, and speculative runtime downloads.
- Embed the exact approved tag, file name, HTTPS URL, compressed length and SHA-256 in the signed Setup. First check for a matching ZIP beside Setup or selected by the player. Show any mismatch and link to the canonical release for an explicit manual download. Never use a different local archive silently. The [v0.5.0 numbering correction](../../../../docs/releases/v0.5.0.md#L5-L7) is a concrete reason to avoid choosing the largest tag.
- [Inno's file rules](https://jrsoftware.org/inno-setup/documentation/topic_filessection.htm) provide `Hash`, `external`, `ignoreversion`, `extractarchive`, `recursesubdirs` and `createallsubdirs`. An experimental online branch could add `download` and `DestName`. Use [`ArchiveExtraction=full`](https://jrsoftware.org/inno-setup/documentation/topic_setup_archiveextraction.htm) for ZIP. With extraction, `ExternalSize` is the **uncompressed** total. Budget for a temporary ZIP separately. Inno 7.1.1 [downloads before PrepareToInstall](https://github.com/jrsoftware/issrc/blob/is-7_1_1/Projects/Src/Setup.WizardForm.pas#L1905-L1920) and [checks the hash after transfer](https://github.com/jrsoftware/issrc/blob/is-7_1_1/Projects/Src/Setup.DownloadFileFunc.pas#L459-L481). Check consent, local reuse, ownership and both volumes earlier. Require zero requests on local reuse. Keep online disabled until a bounded transport stops excess bytes before writing and rejects a short body even without Content-Length. Test large files, cancellation, skipped items, proxies, locked destinations and network failures.
- Stage into a new private version directory. Verify every expected file before activating it. A skipped item must block completion. Use a permanent [Start menu shortcut and optional desktop shortcut](https://jrsoftware.org/inno-setup/documentation/topic_iconssection.htm) pointing at the verified executable. Allow rerun to repair only after the [managed recovery gate](../../../plans/desktop-installation/plan.md#delivery-sequence). A fresh-only pilot refuses existing ownership. Avoid treating an equal numeric PE version as proof of equal contents.
- From Setup A onward, give a single owner control over generation files and links. Suppress competing uninstall log entries with `uninsneveruninstall` where supported or create these items through the owner. Audit the resulting log, including implicit `.pif` removal. Recheck file identity and content on repair and uninstall. Refuse changed entries even at recorded paths. Keep Repair available until cleanup succeeds or the user explicitly resolves leftovers.
- Preserve the embedded data, native kernel DLL, GDExtension descriptor, ground vehicle DLL, receipts and `legal/` tree. [The manifest](../../../../tools/release/manifest.py#L347-L377) and [runtime](../../../../app/app_state/native_package.gd#L45-L60) check specific identities. The Windows kernel check alone cannot validate the complete inventory. The first pilot can sign Setup and uninstaller only, with that scope disclosed. Before separately signing game code, resolve the [embedded pack boundary](notice-handoff.md#installer-and-publication-boundaries). Sign DLLs before capturing their build identities and finalize executable signatures before the package receipt. Re-run native checks on those bytes. Never patch the packaged EXE after those checks.
- Sign and timestamp Setup and its [uninstaller](https://jrsoftware.org/inno-setup/documentation/topic_setup_signeduninstaller.htm). Independently check game signatures where claimed using [SignTool](https://learn.microsoft.com/en-us/windows/win32/seccrypto/signtool). A signed wrapper authenticates the pinned download when verified, but it does not put a publisher signature on each game file. [SmartScreen may still warn](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation).

**Signing budget.** For an applicant based in Colombia, [Microsoft's Public Trust service](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart) currently limits individual validation to the US and Canada. Check a certificate provider that accepts the actual applicant. [SignPath Foundation](https://signpath.org/terms) is worth screening against [OpenRC's mixed code and asset terms](../../../../LICENSING.md). Eligibility is unresolved. Inno's [commercial licensing page](https://jrsoftware.org/inno-setup/purchase) requests commercial support and explains the criteria.

## Linux | Let the current ZIP install itself on request

Include a small opt-in helper inside the archive. Offer it through **Settings → Install for me** when running a portable copy, or provide it as a separate executable in the extracted folder. Run heavy work outside flight. A packaged helper can run after a graceful exit. Choose a single entry point for the first test and keep the game's normal launch unchanged.

1. Build an allowlist of game files, directories, modes and hashes at export, excluding the inventory itself. Copy only these files to a fresh version under `~/.local/opt/openrc-simulator/`. Use a private staging area on the same filesystem. Preserve the executable bit, relative native paths, receipts and notices. A manifest and verifier shipped together inside an unsigned ZIP can detect inconsistencies, but they cannot independently authenticate its publisher.
2. Verify the installed copy. For the pilot use a stable `current` symlink to an immutable version and prove the engine reopens resources through the resolved physical path. Require a lifetime lease for every live process and its restarts. Keep exchange out of this pilot. Never place the shortcut in Downloads or point to a temporary mount. Register `io.github.bultodepapas.openrcsimulator.desktop` under the user's [XDG data directory](https://specifications.freedesktop.org/basedir/latest/) in `applications/`, with a matching [hicolor icon](https://specifications.freedesktop.org/icon-theme/latest/). Use an absolute [properly escaped Exec value](https://specifications.freedesktop.org/desktop-entry/latest/exec-variables.html). No sudo, shell command strings or forced desktop pinning.
3. Validate with `desktop-file-validate` and launch by desktop ID through GIO. The isolated test found a literal percent edge case. If direct lookup fails, test `/usr/bin/env --` followed by the escaped absolute executable as a separate argument, with no shell. Verify that path on the target distribution and test KDE as well. If a shortcut cannot be made reliable, keep the portable launch available and explain the issue.
4. Store a record of owned files and integration paths outside the game profile. Remove only those files and matching shortcuts. Refuse redirected paths, protect foreign files and never recurse over an arbitrary user directory. Re-run the [ELF ABI inventory](../../../../tools/release/elf_audit.py#L484-L526) on any new compiled helper.

The [Linux distribution plan](../../../../docs/plans/linux-support-distribution.md) also proposes AppImage. It can improve single-file portability. A full AppImage duplicates the payload and needs [FUSE and extraction tests](https://docs.appimage.org/user-guide/troubleshooting/fuse.html). Verify startup cost, native admission and [renderer restarts](../../../../app/app_root.gd#L2299-L2315) after the original mount goes away. Keep these as experiments.

For a genuinely small Linux download link later, trial a [`.flatpakref`](https://docs.flatpak.org/en/latest/repositories.html) backed by a signed remote. A compatible software center installs the game and any missing runtime. This introduces another distribution channel, a sandbox and potentially a separate profile. Test graphics, file portals, skins, saved data, USB controller detection and reconnect. [Flatpak's input permission](https://docs.flatpak.org/en/latest/sandbox-permissions.html#device-access) requires version 1.15.6 or newer. Avoid broad device access by default. Let the package manager own updates for that channel.

## macOS | One folder to drag

Show **OpenRC Simulator** and an **Applications** link in the [disk image](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution). The player drags the whole folder, ejects the image and opens the app from Applications. Offer `~/Applications` for a per-user destination. Inside the folder keep all three items together.

- `OpenRC Simulator.app`
- `OpenRC Simulator.app.openrc-reference-receipt`
- `legal/`

The [reference verifier](../../../../app/app_state/native_package.gd#L129-L192) looks beside the app. Copying only the app can leave the game launchable while breaking flight-log identity and exact replay. Keep the existing [ZIP root layout](../../../../tools/release/macos_reference_receipt.py#L676-L699). Add the outer folder only in the DMG. When upgrading, quit, retain the previous complete folder elsewhere, copy the new folder intact, verify and then retire the previous copy. Do not merge folders.

**Release sequence**

1. Keep [the current ad-hoc check](../../../../app/tests/check_macos_export.py#L55-L60) for development and add a distinct Developer ID check for the Universal release. The existing [experimental ARM64 signing audit](../../../../tools/release/macos_reference_receipt.py#L605-L629) does not establish trust for both architectures.
2. On a protected macOS runner verify nested code and both expected slices. Sign from the inside out with Developer ID Application, [hardened runtime and secure timestamp](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Submit a temporary ZIP of the signed app through `notarytool`, require acceptance, inspect the log, staple and validate the app.
3. Return the signed candidate to the build environment with the original captured inputs, or design a versioned cross-runner handoff. Bind pre-sign and post-sign hashes, unchanged game data and expected code changes. [Current validation reopens captured host paths](../../../../tools/release/macos_reference_receipt.py#L235-L258). Sending that JSON alone to a new runner is insufficient.
4. Generate the external receipt from the final app, build the public ZIP, and package those same files into the DMG. Sign, notarize and staple the image. Verify the final ZIP after real extraction, including signature, metadata and receipt. Check for unexpected `__MACOSX` entries and lost stapling information. Verify the installed execute bit separately. A missing sibling at startup requires a full quit, restoration of the matching folder and fresh launch. Test downloaded, quarantined copies with a fresh account online and offline on Intel and Apple Silicon.
5. Budget the [Apple Developer Program's standard USD 99 annual membership](https://developer.apple.com/programs/whats-included/). Reserve a signed PKG for fixed destinations or managed machines. If a tiny online installer is required, a small Universal installer app could fetch the pinned ZIP, validate its contents and copy the complete folder. [Apple requires separate notarization](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow) of that installer and downloaded code. It adds a second application to build and support.

## Delivery pipeline and priorities

These are packaging research stages. Follow the [joint delivery sequence](../../../plans/desktop-installation/plan.md#delivery-sequence) for implementation, including recovery before installer upgrades and the separate alert and feed gates.

| Phase | Implementation | Exit condition |
| --- | --- | --- |
| 0 · Protect the existing route | Keep current ZIP names, root layouts, exact tag, digest checks and the six-file public contract. Keep synthetic trials on the runner and export only redacted summaries. Use separately authorized restricted storage if a pilot must leave that runner. | The portable pipeline and existing deep links still work with every prototype disabled. |
| 1 · Install pilots | Build the Windows setup from the validated ZIP, the Linux menu helper and a Mac folder layout. Use local test copies first. Identify a signing provider while evaluating the Windows and Mac pilots. | Install as a standard user, launch via the OS, run a controlled flight, replay where supported and remove without touching personal data. |
| 2 · Establish trust and recovery | Qualify the signing order, app and archive integrity, damaged downloads, same-version repair, next-version upgrade and interrupted activation. | Verify the final bytes from the intended delivery path. A failed operation leaves a reachable prior copy or an independent repair path. |
| 3 · Publish one qualified platform at a time | Introduce explicit delivery records, adapt website and release validators, then rehearse publication and an identical retry. | Only tested delivery types appear. All old ZIP links and archive checks continue to work. |
| 4 · Evaluate later features | Compare Flatpak, AppImage, a Mac downloader and optional content packs with measured support costs. Use [the update plan](../../../../docs/plans/github-updates.md) for automatic recovery. | Each optional channel has a demonstrated benefit, an owner and separate rollback tests. |

### Required changes for phase 3

- **Keep exact inventories.** [Manifest verification](../../../../tools/release/manifest.py#L430-L468) and [publication](../../../../tools/release/publish.py#L65-L101) reject unexpected files. A proposed manifest v3 should keep three mandatory ZIPs and add explicit distribution records with kind, target, filename, bytes, SHA-256, source ZIP digest, signing evidence and test run. Derive the allowed set from a reviewed release policy. Refuse missing required items, duplicate targets, unknown names and extra files. Keep historical verification for earlier versions.
- **Avoid circular hashes.** Finalize and verify ZIPs first. Generate Setup with a pinned ZIP identity and an independent expected file inventory. Build and sign each extra package. Then generate the final manifest and `SHA256SUMS`. Never embed the digest of a manifest that will contain the digest of that same Setup. Record source identity and staging provenance independently.
- **Verify the whole handoff.** Change the [required job policy](../../../../tools/ci/policy.py#L170-L181), workflow and their tests together. Update [CI artifact selection and promotion](../../../../.github/workflows/ci.yml#L1275-L1290), [asset enumeration and retry](../../../../tools/release/publish.py#L123-L147), verification after download and the related tests in one change. Keep platform-specific validation for the ZIPs. A generic ZIP validator must never process a DMG or Setup. Avoid publishing a partial set on a failed build. Roll out an optional format by choosing the release policy before packaging.
- **Keep old links predictable.** The [download script](../../../../site/downloads.js#L5-L58) selects by OS with a ZIP-only pattern. Key offers, tracking and history by platform, format and version. Keep `download=windows` portable. The older script ignored the trial `download=windows-setup` token. For the [handoff contract](../../../plans/desktop-installation/notice-and-handoff.md#one-offer-in-three-places), use `install=windows` alone to keep every `download` link portable. The [second probe](notice-handoff.md#installer-and-publication-boundaries) shows why the two selectors must never be mixed. Never issue `download=windows&kind=setup`. On the new site reject duplicate or conflicting parameters and unavailable versions without starting any transfer. Rebuild shared URLs from the canonical localized page, validated token and release with only deliberate handoff attribution. Bump the [script cache key](../../../../site/README.md#L69) and run all old/new HTML and script combinations. Keep the exact repository, tag and filename checks. Verify localized pages, mobile handoff, keyboard focus, back navigation and blocked analytics. Existing [in-game discovery](../../../../app/app_state/update_check.gd#L365-L388) should keep recognizing canonical ZIPs.

### What to test before advertising each option

| Test | Required evidence |
| --- | --- |
| Clean install and offline reuse | Standard user, no unnecessary elevation, custom drive, spaces and Unicode, moved or deleted Downloads, exact local ZIP, offline launch and visible error on corrupt local data |
| Incomplete operation | Disconnect, cancel, full temporary volume, full destination, locked file, denied permission, skipped file, mismatched archive and forced interruption before and after activation. No false success or broken previous shortcut |
| Game integrity | Exact file list and hashes, native Windows/Linux selection, Mac sibling receipt, collected notices and logged flight replay. Repeat [the Windows qualification matrix](../../../../.github/workflows/ci.yml#L1342-L1367) for stage, lifecycle, replay, helicopter, helicopter-radio and the default route from the installed location |
| Player data | Portable → installed → portable, same-version repair, older → newer → older, two launches, changed preferences, calibrated transmitter, Workshop content and unrelated files. Compare data before and after uninstall |
| Real desktops | Windows through browser and Start menu, Linux GNOME and KDE with a USB RC transmitter, Mac through Finder after ejection on M1 and Intel. Exercise graphics restart, sound, device reconnect and clean shutdown |
| Size and ongoing cost | Record setup bytes, transfer bytes, installed bytes, temporary peak by volume, install time, first Home and first Fly time, repair time and failure counts. Preserve a working offline game |

### Why keep packaging platform-specific?

[Qt Installer Framework](https://doc.qt.io/qtinstallerframework/ifw-overview.html) offers a consistent online and offline wizard with component maintenance. It becomes more attractive if OpenRC splits scenery and aircraft into installable components. Today it introduces a maintenance tool and repository structure. [CPack](https://cmake.org/cmake/help/latest/manual/cpack-generators.7.html) could orchestrate native packaging if the build moves to CMake. [MSIX App Installer](https://learn.microsoft.com/en-us/windows/msix/app-installer/app-installer-file-overview) offers managed Windows updates but needs another package and update lifecycle. None removes the need to qualify the existing receipts, player profiles and platform trust.

## Reproducible findings

The [experiment directory](../../../../research/github-updates/desktop-delivery/README.md) contains offline probes, their output, the v0.5.3 metadata subset and reproduction commands. Tests ran on Debian 13 with the selected source files from the reviewed commit.

| Check | Result |
| --- | --- |
| Six existing release test modules and website dispatcher suite | 99 Python tests and 15 Node tests passed |
| Publisher metadata | Accepted the six existing asset names. Adding a single Setup, DMG or AppImage separately produced `release asset count differs` each time |
| Windows synthetic ZIP | Original passed. Changed executable with the old receipt and a missing kernel DLL were each rejected |
| Mac synthetic bundle | App alone failed the receipt check. A new offline check with a matching sibling returned the original identity. This did not exercise the running process pin or execute permissions |
| Simulated website | Both links present and `kind=setup` still triggered the ZIP. With Setup alone there was no automatic navigation |
| Linux menu experiment | GIO 2.84.4 launched A, B and A again through one validated menu entry. It rejected direct lookup of a path containing `%` in this environment. Both tested `env` cases succeeded. Fixture logic refused changed B and removal left the two test sentinels intact |

**Limits.** The probes use simulated packages and a Linux stand-in executable. The full release archives were not downloaded or rehashed in this study. No native Windows installer, Mac disk image or Linux game installer was built, signed, notarized or run. Browser reputation, Finder quarantine, graphical desktop discovery, real RC input, crash-safe upgrades and installed game performance remain open acceptance work under [desktop delivery](../../../../docs/DESKTOP-DELIVERY-PLAN.md).
