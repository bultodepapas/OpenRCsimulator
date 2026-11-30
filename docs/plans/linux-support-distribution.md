# Linux support and distribution plan

Linux ships as an x86_64 ZIP. The published v0.3.3 release includes an unsigned Linux ZIP, Windows and macOS ZIPs, `linux-abi.json`, `release-manifest.json` and `SHA256SUMS`. On 29 November 2026, main CI at `259165077` exported all three platforms. Ubuntu 24.04.5 passed headless stage, lifecycle, replay, helicopter and helicopter-radio checks against the Linux executable, player CLI exact replay, reference/fallback selection, native trimmed flight and final archive checks. Windows separately passed its downloaded-package checks. This main run produced CI artifacts. Native Linux desktop, real controller, distro floor and ARM64 qualification remain open. [Published v0.3.3](https://github.com/bultodepapas/OpenRCsimulator/releases/tag/v0.3.3) · [CI run and package jobs](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46246716129)

## Ownership and scope

DT owns Linux packaging, manifests and installation evidence. [NK/SF](../STACK.md#native-backend-policy) own native admission and numerics, GDU the engine pin, VQ graphics, UI/D6 display and controllers, AUD audio, AE Workshop and WEB downloads. The [roadmap](../../ROADMAP.md) sets project priority. Use [desktop acceptance](../DESKTOP-DELIVERY-PLAN.md) for DT-13, [release commands](../TOOLS.md#release-sequence) and the [tool index](../tools/README.md) for contributors, and [first launch](../FIRST-LAUNCH.md) for players. The [DT-LNX-00 audit](../research/desktop-delivery-investigations/DT-LNX-00/README.md) retains alternatives and primary sources.

## Delivery strategy and support policy

Propose AppImage first with a permission-preserving tar.gz fallback. Retain existing ZIP links. Qualify each channel individually.

| Channel | Installation and update owner | Gate before offering it |
| --- | --- | --- |
| AppImage | Unprivileged executable, optional per-user integration. Verified manual replacement. | Test mounted execution, extraction without FUSE and removal of recorded integration files. Evaluate AppImageUpdate separately. |
| tar.gz / transitional ZIP | Extract and replace the complete directory manually. Keep the previous version for rollback. | Verify executable modes, sidecars and launch from a read-only installation. |
| Flatpak | Software-center install and signed-remote updates. | Runtime, portal, radio, permissions and lifecycle gates. A standalone bundle lacks a remote and dependency closure. Flathub admission is separate. |
| DEB / RPM | APT / DNF installs local packages and resolves dependencies. Managed updates require the corresponding configured, signed repository. | Test the entire lifecycle on each named series, including SELinux enforcing for Fedora. |
| Arch | Use the qualified portable or Flatpak channel and its updater. | Fully updated, dated official x86_64 snapshot. A future AUR recipe is community-owned. Exclude converted DEB/RPMs and qualify Arch Linux ARM separately. |

### Proposed qualification matrix

Freeze OS/image, kernel, session, architecture, GPU/driver, renderer and package hashes for each candidate.

| Candidate | Coverage to earn |
| --- | --- |
| Ubuntu | 24.04 and 26.04 LTS GNOME Wayland/XWayland, native Xorg where available. 22.04 LTS is an older-floor candidate. Interim releases are best effort. |
| Debian | 13 with GNOME and Xorg. Try 12 as an older floor after checking LTS package/driver coverage. |
| Fedora | Current and previous supported Workstation series at release time, plus KDE and SELinux enforcing. Qualify immutable editions separately through Flatpak. |
| Arch | Dated x86_64 snapshot, KDE Wayland and Xorg where available. Maintain a weekly rolling canary. |
| Linux ARM64 | Named Ubuntu/Debian host and GPU, then Fedora when available. Qualify the board/laptop, firmware and graphics stack individually. |

**Built** requires export and static/package checks. **Native smoke tested** requires running the downloaded or installed artifact on its named OS/architecture. **Qualified** adds native display, GPU, real controller, lifecycle and sustained 1080p proof for that profile. **Experimental / best effort** names outstanding gates in the package metadata and on the site. Reassess on distro/engine/runtime changes, review advisories and runtime EOL monthly, and promptly triage critical exploitable issues and publish mitigations. Before raising a floor, publish the last compatible version, hashes and advance notice.

## Build, dependency and architecture contract

### Pinning and build roots

The [editor getter](../../app/get-godot.sh) pins `4.8.beta2.official.cafc17a19` and verifies unpacked executables. The [template getter](../../app/get-templates.sh) verifies installed release members. [Export presets](../../app/export_presets.cfg) select x86_64 Linux/Windows and universal macOS. GDU/DT must accept the beta risk on the production target or qualify an engine upgrade.

Use a clean isolated checkout, immutable source/tag, verified caches, pinned compiler/godot-cpp, tools and build-image digests. Reject input drift. Build natively for the claimed ISA. Preserve float64, contraction mode and reference tolerances. Exclude `-march=native`, unqualified AVX-only output and fast-math. Players need no editor, compiler, Python, Node or .NET.

### ABI and runtime dependencies

The [final-ZIP scanner](../../tools/release/README.md#static-linux-inspection) inspects every ELF without execution. It records interpreter, architecture, `DT_NEEDED`, RPATH/RUNPATH, required GLIBC/GLIBCXX/CXXABI versions, stack permissions and GNU properties. Confirm full instruction requirements, `dlopen` libraries, host libm behavior, GPU/audio drivers and session services by native execution. The historical `GLIBC_2.28` observation predates the sidecars. The November CI kernel receipt lists `fmod@GLIBC_2.38`. Qualify the oldest maintained build root and exact package before declaring a distro floor. [Export job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46246716129/job/141303870640)

Distinguish build-only tools, private payload, host libraries/services and the pinned Flatpak runtime/graphics extensions. Preserve the host loader, libc and vendor GPU stack for portable and native packages. Flatpak supplies runtime libc. Bundle only licensed private dependencies with scoped lookup paths. Avoid a global `LD_LIBRARY_PATH`. Generate DEB/RPM dependencies and add verified dynamic requirements.

### One qualified payload per build environment and architecture

Complete permitted ELF transforms before issuing receipts and qualifying the payload. NK-3 receipts bind executable, embedded manifest, library and tool/template identities. Admission checks the descriptor and solver. Keep NK sidecars under `native/kernel/` and the ground library beside the executable. Wrap identical bytes for project AppImage/tar/DEB/RPM, control stripping, debug extraction and RPATH rewriting, and retain matching symbols. Check installed/extracted bytes after any container signing. A source-built Flatpak has its own engine, modules, receipts, numerical proof and system qualification. Control Flatpak Builder post-processing. [Native package contract](../../research/native-kernel/README.md#linux-release-packages) · [Ground extension](../../research/rc-monster-truck/native/README.md)

DT-LNX-10 proposes a native ARM64 executable with Compatibility and `gdscript_reference` first. Extend the getters, preset, export/manifest handling and fallback checks. Explicitly test the existing `arm64` Mobile renderer override. Exclude incompatible x86 sidecars and verify each included vehicle. A later native port needs both build pipelines, architecture admission, receipt validation, legacy and wrong-architecture tests, parity and replay. Retain reference fallback, catalog access and the other platforms’ gates when decoupling Linux/Windows ground receipts. Before an experimental preview, run the exact desktop payload, verify reference identity and replay on native ARM CI. QEMU/Proxmox is supplemental. Players run natively. Label both targets hardware-unverified until native 1080p checks pass, DGX Spark first and then a named Snapdragon X laptop/GPU. [DT-LNX-10 target study](../research/desktop-delivery-investigations/DT-LNX-10/README.md) · [Renderer configuration](../../app/project.godot)

## Graphics, desktop and device behavior

### Renderer and drivers

Linux x86_64 Standard uses Compatibility/OpenGL. Automatic can select High/Forward+ on eligible discrete desktop GPUs. Retain OpenGL recovery. Qualify Linux High visually and under load, including repeated world creation/destruction with unsuppressed shutdown diagnostics. The beta1 ReflectionProbe leak was measured on Windows/NVIDIA. The matching beta2 capture emitted no such warning. The 1080p Intel UHD 630 Linux source tours used real GPUs with a virtual Weston output. [Graphics modes](../../tools/graphics/README.md) · [Automatic policy](../../app/render/auto_graphics_policy.gd) · [Intel source measurements](../research/god-test/2026-11-22-linux-uhd630-comparison.md)

Cover Intel/AMD Mesa, NVIDIA proprietary driver/kernel/Flatpak extension matching, hybrid GPU/power/monitor routing and named ARM stacks. Qualify Nouveau/NVK separately. Record actual GPU, driver, method, session, pixels/scale, build/channel, backend and log location. Software rendering provides functional evidence. Use distribution/vendor driver procedures with Secure Boot and normal SELinux/AppArmor policies.

### Wayland, X11 and recovery

Test native Wayland, XWayland and native Xorg separately. Record Godot’s actual display server. Beta2 includes the historical X11-to-Wayland crash fix. Launch the packaged app with X11 unavailable, then force `--display-driver wayland` and select High followed by Standard in Settings. The manual restart reconstructs arguments and can lose the display driver. Verify this source-identified risk, the pinned CLI syntax, both restarts and windowed Compatibility recovery without restart loops or lost settings. [Engine qualification](godot-4.8-upgrade.md) · [Manual restart arguments](../../app/render/high_graphics_profile.gd) · [Settings restart](../../app/app_root.gd)

Exercise fullscreen/windowed Keep/Revert, focus/alt-tab, resize, minimized load, monitor removal, fractional/mixed DPI, clipboard, dialogs, suspend/resume and quit. Maintain safe arming/pause without automatic flight resumption. Check PulseAudio/PipeWire, missing/switched devices, Bluetooth reconnect and tested ALSA fallback. Start with SDR 60 Hz. HDR, VRR and multi-monitor claims need dedicated runs.

### Radios, sandbox and files

Use a real gamepad and USB-HID RC radio from a clean unprivileged account. Check discovery, axes/buttons, mapping, calibration/polarity, arming, unplug/reconnect identity, duplicate devices, focus and suspend. Scope any udev rule to verified VID/PID and session access, and test removal. [Controller acceptance](controller-support.md)

Verify minimal Flatpak permissions with both GTK and KDE portals. `--device=input` needs Flatpak 1.15.6 or later. Define older-host support explicitly. Document X11 isolation and PulseAudio socket input exposure. Use scoped device access, approved portals for chosen files and external URLs, and network only for declared features. An offline build can delegate updates to its remote. Exercise native picker selection in a sandbox, filters, cancel/Escape/focus, overwrite, UTF-8, persisted grants and missing portals for skins (`.orskin`, image/archive) and Workshop JSON. A sandbox can select the native picker even when `use_native_dialog` is false. Exclude host/home and unrestricted session-bus access. [Sandbox research and sources](../research/desktop-delivery-investigations/DT-LNX-00/README.md#flatpak-and-flathub-are-separate-decisions)

## Packaging, metadata and installation lifecycle

### Shared identity and files

Retain `io.github.bultodepapas.openrcsimulator` subject to store verification, `openrc-simulator` for the command/package and “OpenRC Simulator” for display. Proposed recipes belong in `packaging/linux/`. Generate and lint desktop/AppStream metadata with hicolor icons, translations, categories and links. Match Wayland/X11 window identities. Test arbitrary working directories, spaces and UTF-8. Quote `Exec`, set `Terminal=false`, preserve arguments/exit status and validate CLI file inputs before registering associations.

| Format | Proposed private layout |
| --- | --- |
| Portable | Versioned directory with executable, launcher, relative sidecars/receipts, notices and manifest. |
| AppImage | Read-only AppDir with `AppRun`, metadata/icon and `usr/lib/openrc-simulator/`. |
| DEB / RPM | `/usr/bin/openrc-simulator`, standard desktop/icon/metainfo locations, private `/usr/lib/openrc-simulator/` for DEB and `%{_libdir}/openrc-simulator/` for RPM. Use package-owned docs/licenses. |
| Flatpak | `/app/bin/openrc-simulator`, private `/app/lib/openrc-simulator/` and app-ID metadata/icons. |

Ship readable offline notices for the engine, godot-cpp, libraries, fonts, artwork and audio. Record redistribution rights, sources and shipped components in an SPDX or CycloneDX SBOM. Verify the package allowlist. Retain the six receipt-bound Linux NK-3 scripts in the [native export plugin](../../app/addons/native_kernel/export_plugin.gd). Exclude unrelated tests, tools, source assets, credentials and the release debug listener.

### Format-specific requirements

- **AppImage.** Pin tool and runtime independently. Test the runtime’s actual FUSE requirements, mount, extraction without FUSE, `noexec` recovery, lost executable bit, read-only media and long paths. Offer tested tar recovery and removable per-user integration. Preserve system FUSE3.
- **Flatpak.** Pin a maintained Freedesktop SDK/runtime and matching graphics extensions. Plan runtime upgrades before EOL. Pilot a project-hosted signed remote if maintained. Flathub requires independent eligibility/authorship review and an offline build from pinned public inputs including engine/templates and native modules.
- **DEB.** Use debhelper/dpkg, shlibdeps, lintian and clean APT lifecycle tests. Prefer standard triggers. Maintainer scripts must be noninteractive, idempotent and interruption-safe. Distribution archive admission is separate.
- **RPM.** Use rpmbuild/Mock, generated dependencies, rpmlint, package signing and SELinux-enforcing checks. Qualifying named Fedora releases leaves RHEL, openSUSE and Fedora archive submission outside that claim.

### Versioning, data, updates and removal

Use one SemVer plus package revision. Verify prerelease-before-final ordering (Debian `1.2.3~rc.1-1`, RPM tilde version plus release). Manifest architectures are `x86_64`/`arm64`, DEB `amd64`/`arm64`, RPM/Flatpak `x86_64`/`aarch64`. Proposed direct packages use `openrc-simulator-vX.Y.Z-pR-linux-{x86_64,aarch64}.{tar.gz,AppImage,flatpak}`, DEB `openrc-simulator_<version>_<arch>.deb` and RPM `openrc-simulator-<version>-<release>.<arch>.rpm`. Preserve published ZIP names. Repository revisions may advance independently. Changed GitHub bytes require a new application tag/release under the existing version/notes contract.

Preserve `user://`, normally `~/.local/share/godot/app_userdata/OpenRC Simulator/` on Linux with the applicable XDG settings. Measure the resolved Flatpak path under `~/.var/app/<app-id>/data/`. Protect display/settings, controller and backup profiles, legacy calibration, statistics, Workshop variants/recovery, skins and flights/traces. Test upgrade, failed/interrupted write, full disk, read-only data, concurrent processes, future schemas and downgrade. Explicit migration requires backup, schema validation, transaction, rollback and idempotent retry. Define stable/preview isolation and scoped import before allowing side-by-side writes.

Portable removal deletes the version and its own recorded integration files. Flatpak uninstall retains data by default. Explicit `--delete-data` is destructive. APT/DNF own removal of their packages. Test two users, preserve personal files on remove/purge, and offer backup before explicit data reset. Shared remotes, keys or directories require an ownership check.

For future clean-install tests, use `sudo apt install ./<file>.deb` and `sudo apt remove openrc-simulator`, or `sudo dnf install ./<file>.rpm` and `sudo dnf remove openrc-simulator`. For a configured Flatpak remote, exercise `flatpak install <remote> <app-id>`, `flatpak update <app-id>` and `flatpak uninstall <app-id>`.

A read-only, manifest-covered descriptor should identify delivery channel, package revision, architecture and payload independently of shared executable bytes. Validate it conservatively. Never let it change native admission or supply commands/URLs. Portable notices can offer verified manual replacement. Flatpak/APT/DNF defer to their manager. Current notices scan one page of 30 releases for exact ZIP names and open the release page. Exercise wrong/missing architecture, offline, rate limits and withdrawn releases before adding formats. [Update contract](github-updates.md)

## Download system

Use the existing [eleven-locale site](../../site/README.md) and [generator](../../site/build_locales.py). Generate format choices from verified published artifacts. Let the player choose x86_64 or ARM64 explicitly and identify the host with `uname -m`. Show channel/version/revision, format, size, OS/renderer scope, install/update/removal, verification, notes and limitations. Keep simulator/vehicle maturity distinct from release channel. Link only to existing versioned assets or authenticated managed endpoints. Preserve no-JavaScript downloads, prior versions and rollback. Test keyboard/mobile, locale parity, wrong-architecture recovery and stale caches. Deploy the validated pages and manifest together after digest checks. Avoid mandatory accounts, new download tracking and privileged bootstrap scripts.

### Release manifest contract

Current exports write `openrc-release-manifest-v2` and `openrc-linux-abi-v1`. Generic verification accepts historical v1 release manifests. Publication requires v2. The six-file contract identifies source and transfers, validates Linux executable/kernel/ground hashes and lists incomplete gates. New formats or architectures require schema and consumer changes. [Export and transfer contract](../../tools/release/README.md#export-and-transfer-contract) · [Historical 02c/03a fixtures](../research/desktop-delivery-investigations/DT-LNX-02/manifest-abi.md)

Complete source archive and clean-tree identity, build image/SDK digests, imports/generated assets, tool/engine/native inputs, ISA/ABI floors and per-artifact package versions, sizes, SHA-256, URL, dependencies, payload identity, symbols, notices, SBOM and qualification evidence. `SHA256SUMS` currently covers three ZIPs and two JSON files. For expanded releases checksum the final packages, manifest and SBOM. Exclude the checksum list, its detached signature and external attestation envelopes from that list. Sign the list and attest final subject digests. Readers verify signer, repository and workflow identity.

## CI/CD and release promotion

1. Keep untrusted PRs unprivileged, with no release keys, trusted-cache writes or access to persistent hardware with secrets. Pin actions, tools and build images, verify input caches, use isolated clean checkouts and preserve existing source/native checks. The [exporter](../../app/export.sh) locks its checkout and creates a fresh output directory per run.
2. Qualify each architecture/backend before wrapping, then install/extract final signed artifacts on fresh named systems with isolated XDG data and no checkout mounted. Require shipped trace/qualification results, complete terminal markers and black-box GUI checks. The [debug bridge](../../app/debug/debug_bridge.gd) requires an opt-in debug build.
3. The [current publisher](../../tools/release/publish.py) binds same-run assets, commit, remote tag and tagged notes, refuses conflicting retries, and downloads and verifies public bytes. For expanded channels, protect tags/environments/keys, stage a complete draft, verify it and enable immutable publication where supported. Keep signing separate from PR jobs. Test two isolated builds with normalized order/ownership/timestamps and `SOURCE_DATE_EPOCH`, investigating differences with diffoscope before claiming reproducibility.
4. Sign APT Release/InRelease using a scoped keyring and `Signed-By`, set validity, stage immutable packages and Acquire-By-Hash indexes with old indexes retained, then publish InRelease last. Sign RPM packages and repository metadata with `gpgcheck` and `repo_gpgcheck`. Authenticate Flatpak remote bootstrap. Test wrong/expired keys, rotation, interrupted sync and previous-version recovery. Switch each channel’s index independently, reconcile mirror/Pages lag, and quarantine failures. Issue a new version/revision for fixes. [Release sequence](../TOOLS.md#release-sequence)

## Compatibility and performance acceptance

Every offered distro/format/architecture requires structural and lifecycle proof. Exercise representative desktop/GPU/session combinations interactively. Test clean install, Home → Fly → Home, required field resources, upgrade from the previous supported release, interruption, protected downgrade, uninstall/reinstall and offline use. Reject wrong architecture, invalid signature/checksum and tampered receipts. Test missing dependencies/portals, normal security policies and absence of a release bridge instance or unexpected listener.

Run the native/reference oracle, trajectories, fleet and discrete-event checks across claimed libc/CPU baselines. Verify complete exact replay on its recorded backend, inspect `complete` and `solver_changed`, and exercise missing/corrupt/mismatched-native fallback. Cross-architecture agreement needs its own measurement. Retain the 240 Hz clock, existing goldens and 500 µs/tick Gate P. [Numerical and replay scope](../FLIGHT-LOGGING.md) · [Native backend policy](../../research/native-kernel/README.md#normal-flight-backend-selection)

At **1920×1080 first**, use paired idle-host runs with 10 s warmup and at least 60 s active per scene/aircraft/profile. Distinguish cold/warm caches. Proposed gates are Home ≤5 s cold / ≤3 s warm, Fly ≤2 s, process-loop p95 ≤18 ms / p99 ≤25 ms at 60 Hz, unpaused sim/wall 0.99–1.01. Record CPU/GPU timing, memory/VRAM, pixels/scaling, power, backend, startup and frame distributions. Measure physical presentation/input latency separately. Exercise a 30-minute active flight and 50 Home/flight cycles for retained resources, shutdown, storage and cache growth. Test above 1080p next (1440p/4K), then 720p fallback. [Workloads and budgets](global-performance-visual-quality.md#gates-to-freeze-in-vq-01c) · [Desktop lifecycle](../DESKTOP-DELIVERY-PLAN.md#home-flight-and-release-gates)

<a id="prioritized-implementation-roadmap"></a>

## Linux qualification register

Retain dated methods, hashes, skips/failures/manual checks and raw-evidence retrieval under `docs/research/desktop-delivery-investigations/DT-LNX-<step>/`. [Priority and dependencies](../../ROADMAP.md#performance-and-desktop-delivery)

| Step | Dependency and owner | Evidence required |
| --- | --- | --- |
| DT-LNX-00 | DT | [Audit and source ledger](../research/desktop-delivery-investigations/DT-LNX-00/README.md) complete. |
| DT-LNX-01 | 00 · DT/GDU/VQ | Freeze claims, hosts, engine risk and evidence retention. |
| DT-LNX-02 | 01 · DT/export/CI | Fresh output/locking (DT-LNX-02a), installed-template hashes (DT-LNX-02b), input manifest and verified handoff (DT-LNX-02c) implemented. Complete source/build-image/SBOM and signed provenance. [02a/b evidence](../research/desktop-delivery-investigations/DT-LNX-02/README.md) |
| DT-LNX-03 | 01–02 · DT/NK/SF | Final-ZIP ELF inventory and receipt binding implemented (DT-LNX-03a). Qualify oldest passing build root, runtime, ISA and libm. |
| DT-LNX-04 | 02 · DT/UI/AE | Validate metadata, launcher, offline licenses, data migration/preservation and read-only install. |
| DT-LNX-05 | 02–04 · DT | Extend current package checks to fresh per-format install/extraction, tamper/fallback and desktop checks. |
| DT-LNX-06 | 03–05 · DT | Prove identical payloads, mount/extraction and clean removal. Keep transitional ZIP. |
| DT-LNX-07 | 03–05 · DT/UI/D6/AE | Qualify Flatpak runtime, GTK/KDE portals, real radio, signed-remote update/rollback. Flathub review remains external. |
| DT-LNX-08 | 03–05 · DT | Prove DEB/RPM dependencies, protected payload and package lifecycle on each series. |
| DT-LNX-09 | 07/08 as applicable · DT/security | Establish repository ownership, signed promotion, rotation and rollback. |
| DT-LNX-10 | 01–05 · NK/SF/GDU/DT | Gate native ARM reference preview, native evaluator ports and named 1080p hardware separately. |
| DT-LNX-11 | 02 and actual 06–10 artifacts · WEB/UI/DT | Qualify localized downloads and channel-aware notices. |
| DT-LNX-12 | Candidate from each offered channel · DT/VQ/D6/AUD/UI | Record native display, controller, lifecycle, sustained performance and limits. |
| DT-LNX-13 | Required channel gates · DT/WEB | Rehearse exact promoted downloads and rollback. Record the DT-13 owner accept/defer decision for each claim. |
