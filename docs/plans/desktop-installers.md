# Polished desktop installers for Windows, macOS and Linux

**DT-INS-00…64 · 16 December 2026, macOS proposal revised 20 December 2026 · engineering plan with a Mac prototype**

[Zero-cost and size study](../research/desktop-delivery-investigations/DT-INS-00/README.md) · [Desktop acceptance](../DESKTOP-DELIVERY-PLAN.md) · [Update notices and updater design](github-updates.md) · [Linux distribution](linux-support-distribution.md) · [Release tools](../../tools/release/README.md) · [Roadmap](../../ROADMAP.md)

This plan adds an installer beside each portable ZIP. A player downloads one file, accepts short terms, and gets the game in the place their system expects, with a menu entry and a clean way to remove it. The ZIPs stay as they are.

**Owner constraint, 16 December 2026: no paid subscription or certificate for now.** Every numbered step below is free. A one-time Steam fee is the single paid option under consideration; see [Steam as the main channel](#steam-as-the-main-channel). Paid trust is kept as one optional step per system so it can be added later without redesign.

It is written to be built in small steps. It takes its constraints from the [external review branch](https://github.com/bultodepapas/OpenRCsimulator/tree/plan/desktop-installers-updates-2026-12-12/docs/plans/desktop-installation) (`plan/desktop-installers-updates-2026-12-12`, tip `c5eb5e09e`) and deliberately leaves that branch's managed-update machinery out. [What this plan keeps and what it simplifies](#relation-to-the-review-branch) lists the differences.

## Outcome

| System | The player downloads | The player does | The player gets |
| --- | --- | --- | --- |
| Windows x86_64 | One `Setup.exe`, or the Microsoft Store | Double-click, accept terms, **Install**. Windows shows its unknown-publisher notice first; the Store route shows none | Per-user install without an administrator prompt, Start menu entry, optional desktop shortcut, **Launch** on the last page, entry in *Installed apps* with a working uninstall |
| macOS Universal | One Finder disk image after [Mac qualification](#phase-2--macos-disk-image), ZIP fallback | Drag one item to Applications, eject the image and follow the first-open guide if prompted | The installed game with its receipt and notices |
| Linux x86_64 | The existing ZIP | Start the game and choose **Install**, or run `sh install.sh` | A copy in the user's home, an applications-menu entry with icon, optional desktop icon, **Uninstall** in the launcher's right-click menu |
| All three | — | Accept the terms once, in the wizard or at first launch | The same short terms, the same privacy choices, no account |

Updating stays manual and simple in this plan: the existing in-game notice opens the right download, and installing the new version over the old one keeps every setting.

## Where we start

Checked against `main` at `d9b65c5e6` and the public v0.6.6 release.

- **Six files per release.** Three ZIPs, `release-manifest.json`, `linux-abi.json` and `SHA256SUMS`. [Publication](../../tools/release/publish.py) rejects any other asset, the [in-game check](../../app/app_state/update_check.gd) accepts only the exact ZIP names, and the [website script](../../site/downloads.js) matches ZIP links only.
- **Size is close to GitHub's limit.** Each release asset must stay under 2 GiB (2,147,483,648 bytes).

  | v0.6.6 ZIP | Bytes | Share of 2 GiB | Headroom |
  | --- | ---: | ---: | ---: |
  | Windows | 1,929,390,582 | 89.8% | 208 MiB |
  | Linux | 1,922,934,454 | 89.5% | 214 MiB |
  | macOS | 1,951,814,244 | 90.9% | 187 MiB |

  The Windows ZIP grew by 63 MB between v0.5.3 and v0.6.6, five days apart. GitHub has no plan or request process that raises the limit.
- **The package repeats itself.** Each ZIP holds 2.7 GB of game data. About 500 MB of every ZIP is the F4U Corsair stored 13 times, 266 MB is authoring-proof files and 156 MB is skin kits. Compression that looks far back brings the data to 1.1 GB where the ZIP reaches 1.89 GB. [Measurements](../research/desktop-delivery-investigations/DT-INS-00/README.md#what-is-in-the-package).
- **No application icon.** Neither [the project](../../app/project.godot) nor [the export presets](../../app/export_presets.cfg) set one, so the executable, the Mac app and any shortcut would show the engine's default icon.
- **No publisher trust, and none can be bought for now.** The Windows executable is unsigned. The Mac app is ad-hoc signed and not notarized. [First launch](../FIRST-LAUNCH.md) tells players how to get past the warnings. Free trust exists for Windows through the Microsoft Store. For Mac eligibility see OD8.
- **Mac sibling files.** The app needs `OpenRC Simulator.app.openrc-reference-receipt` and `legal/` beside it. [The receipt stays outside the bundle on purpose](../decisions/delivery.md#qualify-exported-artifacts-separately-from-their-source-tree), to avoid changing the app after signing.
- **Player data is already separate.** Settings, radio calibration, Workshop work and flights live in Godot's user directory, outside any install folder. Portable and installed copies share it.
- **Privacy today.** No account. [Telemetry asks each launch](telemetry/consent.md) and is off unless the player enables it. The update check is on by default and contacts GitHub once a day.
- **Earlier research still applies.** [Windows installer lifecycle](../research/desktop-delivery-investigations/DT-00-R1/01-windows-installer-lifecycle.md) and [Mac trust pipeline](../research/desktop-delivery-investigations/DT-00-R1/02-macos-trust-pipeline.md) hold the detailed platform rules this plan relies on.

## Rules for every installer

1. **One payload.** An installer wraps the files of the already verified ZIP for that release. It never rebuilds, patches or re-exports the game.
2. **Per user, no administrator.** Nothing is written to system folders, other users' areas or the system registry hive.
3. **Player data is never touched.** Install, upgrade, repair and uninstall leave the user directory alone, and the uninstaller says where it is.
4. **One owner per installed copy.** Only the installer that created a copy changes or removes it. No installer adopts a portable folder.
5. **Nothing extra.** No bundled software, start-at-login, background service, account, advertising or installer telemetry. An installer that carries the game makes no network request.
6. **The ZIP remains.** Existing links, names and checks keep working with every installer disabled.
7. **Honest about trust.** Where the system will warn, the download page says so and shows the exact steps and the checksum. No instruction tells a player to switch a protection off for the whole computer.

## Decisions for the owner

Decided on 16 December 2026: **no spending for now**. That rules out the Apple Developer Program, a code-signing certificate and Steam. The rows below are the remaining choices, each with a default so work can start.

| ID | Decision | Recommended default |
| --- | --- | --- |
| OD1 | **Publisher name** shown in the wizard, the terms and a Store listing | The owner's own name or the project name. A free Store account for an individual publishes under the person's verified name |
| OD2 | **Microsoft Store account** | Yes. Registration is free for individuals and needs an identity check. It is the only free route with no Windows warning |
| OD3 | **SignPath Foundation application** for free signing of the GitHub Setup | Apply once and do not wait for it. The mixed asset terms may fail its open-source rule |
| OD4 | **Mac first-opening route** | Prefer the guided DMG only where 2.6 passes. Keep the ZIP available and document any blocked configurations |
| OD5 | **Terms acceptance in the game** | Yes, once per terms version at first launch. The Mac drag-install and the Linux menu install have no wizard page |
| OD6 | **Desktop shortcut on Windows** | Offered as a checkbox, ticked by default |
| OD7 | **Legal review** of the terms and privacy notice | Ask for one review before the first stable installer, when someone suitable is available at no cost. This plan is engineering guidance, not legal advice |
| OD8 | **Mac publisher** | Check waiver eligibility for the actual distributing entity. Keep 2.7 deferred without approved access. Never borrow an account or certificate |
| OD9 | **Steam as the main channel**, one payment of USD 100 | Yes for Windows and Linux, after the two checks in [the Steam section](#steam-as-the-main-channel). It then replaces the Store steps and makes the Windows Setup optional |

## Steam as the main channel

Owner direction, 16 December 2026: a single Steam payment looks better than building several installers. The analysis supports that for Windows and Linux. It does not cover macOS, and it does not remove the size work.

| Need | Does Steam cover it? |
| --- | --- |
| Install, shortcut, uninstall | Yes, on Windows, Linux and Steam Deck, through the Steam client |
| Updates | Yes. Automatic, and only changed 1 MB chunks are downloaded |
| File size limit | Yes for Steam. Valve states no depot cap and suggests pack files of one or two GB, so the game data must leave the executable. The GitHub ZIPs keep their 2 GiB limit |
| Windows warning | Mostly. Files installed by Steam are not marked as downloaded, so SmartScreen has nothing to check. PCs with Smart App Control can still block an unsigned game; one player report shows this |
| macOS warning | **No.** Steamworks states that new macOS applications must be notarized by Apple, which needs the USD 99 per year programme. Whether review enforces it today was not verified |
| Children | Partly. A Steam account requires age 13. Younger players use a parent's account or the direct download |
| Cost | USD 100 once per game, not refundable. It is returned only after USD 1,000 of Steam revenue, so never for a free game. The README already names this fee as the first donation goal |

**What Steam adds to the work**

1. **Rights check first.** Valve requires that the publisher holds the rights to everything shipped and shown. Several aircraft grants are tied to particular GitHub releases, and one brand has no written reply on file. The [review branch's Steam plan](https://github.com/bultodepapas/OpenRCsimulator/blob/plan/desktop-installers-updates-2026-12-12/docs/plans/desktop-installation/steam.md) lists the items to audit. This is the real gate, more than the fee.
2. **Paperwork.** Identity check, tax interview and a bank account in the publisher's name, even for a free game. Support for a Colombian individual was not confirmed; check before paying.
3. **Calendar.** 21 days from payment before a first release, a public *Coming soon* page for at least 14 days, verification of 15 to 30 days and reviews of up to five business days each. Expect five to seven weeks from payment at the earliest.
4. **A Steam build.** Game data as a separate pack beside the executable, the update notice replaced by *Managed by Steam*, Steam Input set so a USB transmitter reaches the game untouched, the current Linux runtime selected, uploads from CI. The game does not need Steam's SDK, which keeps the open-source licences clear.
5. **Store page.** Capsule art, screenshots, trailer, the content survey, and an age rating for Germany, where unrated games are hidden.

**What it changes in this plan**

- **Still needed, and first:** step 0.7. The macOS ZIP reaches GitHub's limit in weeks and Steam cannot be live for five to seven. Smaller data also means smaller Steam downloads.
- **Still needed:** icons (0.2), terms and privacy text (0.3), and the marker that tells the game who manages its updates (0.4).
- **Replaced by Steam:** the Microsoft Store steps 1.8 and 1.9.
- **Becomes optional:** the Windows Setup. The ZIP stays as the direct download for players without Steam.
- **Unchanged:** Phase 2 for macOS, because Steam does not solve it, and the Linux menu install, which is small and serves players without Steam.

**Recommended order.** Start 0.7 now. Confirm Colombian onboarding and run the rights check, neither of which costs anything. Pay the fee as soon as both are clear, because the 21-day clock starts at payment. Release Windows and Linux on Steam first. Decide macOS on Steam later, together with OD8.

## Phase 0 · Shared foundations

Everything here is needed by at least two platforms. Phases 1, 2 and 3 can run in parallel once 0.1 to 0.4 are done.

| Step | Work | Done when |
| --- | --- | --- |
| **0.1 Baseline and size budget** · DT-INS-00 | The v0.6.6 inventory and compression figures are [recorded](../research/desktop-delivery-investigations/DT-INS-00/README.md). Add the 2 GiB guard to export: warn at 90%, fail at the limit, tested one byte either side. Print the ten largest content groups on every export with the [inventory script](../../research/desktop-installers/README.md) | The guard fails a synthetic oversized asset. Every release log shows what grew. The size trend and the DT-08 owner are named in the roadmap |
| **0.2 Identity and icons** · DT-INS-01 | Produce the icon set from the existing logo: `.ico` (16 to 256 px), `.icns`, PNGs for 48, 64, 128, 256 and 512 px, and a scalable SVG. Set the project and export icons. Fix the display name, publisher string, bundle and desktop ID (`io.github.bultodepapas.openrcsimulator`) and version fields in one reviewed place | The exported executable, the Mac app and a test shortcut show the OpenRC icon at small and large sizes. Export identity tests pass |
| **0.3 Terms and privacy text** · DT-INS-02 | Write one short terms document and one privacy notice in English and Spanish, following the [outline](#terms-privacy-and-young-players). Give the terms a version number. Add both to the `legal/` bundle through the [notice collector](../../tools/release/legal_notices.py) and to the website | Owner-approved text exists in both languages. It appears in all three ZIPs and on the site. OD7 is scheduled |
| **0.4 Install marker and first-launch terms** · DT-INS-03 | Define a small `install-info.json` an installer writes beside the game: kind, version, accepted terms version. The game reads it only to choose wording and to skip a terms screen already accepted in a wizard. It grants no right to change files. Add the one-time terms screen in front of the existing telemetry choice, with keyboard, mouse and controller support. Languages without reviewed terms show English | A portable copy asks once. An installed Windows copy does not ask again. A new terms version asks again. Declining closes the game with no data written. [Package admission](../../app/app_state/native_package.gd) ignores the marker |
| **0.5 Release contract** · DT-INS-04 | Keep the six files and manifest v2 unchanged. Add `installers.json` with one record per installer: kind, target, file name, bytes, SHA-256, SHA-256 of the source ZIP, signing evidence and CI run. Append the installer hashes to `SHA256SUMS`. Change [publication](../../tools/release/publish.py), the [job policy](../../tools/ci/policy.py), the [workflow](../../.github/workflows/ci.yml) and their tests together, driven by a per-release list of which installers are expected. Use names older clients ignore: `openrc-simulator-<tag>-windows-x86_64-setup.exe`, `openrc-simulator-<tag>-macos-universal.dmg` | A rehearsal release in a disposable repository publishes six files plus the expected installers and rejects a missing, extra or changed one. A v0.6.6 client still finds its ZIP in that release. Old releases still verify |
| **0.6 Free trust accounts** · DT-INS-05 | Register the free individual Microsoft Store developer account and confirm it is available from Colombia. Reserve the app name. Send the SignPath Foundation application with the licensing scope attached | The Store account is active or the blocker is recorded. SignPath has answered or the application is logged as pending |
| **0.7 Remove repeated content** · DT-INS-06 | Three changes, each with its owner and its own tests. **(a)** The 13 Corsair paint schemes share one mesh and differ only in materials: about −500 MB per ZIP. **(b)** Authoring proofs are stored once or as digests: −150 to −266 MB. **(c)** Skin kits are fetched on demand from the release, not packed into the game: −156 MB. Do (a) first; it is the largest and the macOS ZIP has 187 MiB left | Each change shows its before and after ZIP size and passes its owner's checks. Target: every ZIP under 1.3 GB |

## Phase 1 · Windows Setup

Tool: [Inno Setup](https://jrsoftware.org/isinfo.php), pinned by version and compiler hash (7.1.1 was current on 16 December 2026). It builds on Windows, so the Setup job extends the existing `windows-2025` package check in CI and uses the ZIP that job has just verified. NSIS and MSI cap an installer at 2 GiB with less room to manoeuvre, and MSIX adds a second packaging and update lifecycle.

| Step | Work | Done when |
| --- | --- | --- |
| **1.1 Payload spike** · DT-INS-10 | Build a throwaway Setup that carries the whole game, with solid LZMA2 and the largest dictionary the pinned Inno allows. The `zstd` proxy predicts 1.1 to 1.2 GB against the ZIP's 1.93 GB. Measure its size, compile time, memory needed to unpack, the delay between double-click and the first window on an ordinary PC with Defender on, and install time | **Ship the self-contained Setup** if it is under 1.9 GiB, unpacks on an 8 GB PC and opens within about 10 s. Otherwise use the [fallback](#if-the-windows-payload-does-not-fit) |
| **1.2 Script** · DT-INS-11 | One `.iss` under `tools/installer/windows/`. Permanent `AppId`. `PrivilegesRequired=lowest`, default folder `%LOCALAPPDATA%\Programs\OpenRC Simulator`, x64 only. Version and publisher fields filled from the tag. Files listed explicitly from the ZIP inventory with `ignoreversion`, because two builds can share a numeric file version | Setup compiles from a verified ZIP on CI with no manual step. The installed tree matches the ZIP inventory byte for byte |
| **1.3 Wizard** · DT-INS-12 | Pages: terms with **I accept**, folder (first install only), shortcuts, progress, finish with **Launch OpenRC Simulator**. Start menu entry always, desktop shortcut per OD6. Wizard language follows Windows; terms in English or Spanish. Game icon and one branded image. Writes `install-info.json` | A first install takes five clicks or fewer. It works from a folder with spaces and non-ASCII characters, as a standard user, with no elevation prompt |
| **1.4 Upgrade, repair, remove** · DT-INS-13 | A newer Setup installs over the old copy in the same folder. Running the same version again repairs it. An older Setup warns before replacing a newer copy. If the game is running, Setup asks the player to close it and never forces it. Files dropped between versions are removed by an explicit list, never by wildcard over the folder. Uninstall removes installed files, shortcuts and the registration, then tells the player their settings and flights were kept and where | The [lifecycle matrix](../research/desktop-delivery-investigations/DT-00-R1/01-windows-installer-lifecycle.md#recommendation-for-existing-dt-phases) passes: fresh, upgrade, same-version repair, downgrade warning, update while Home, pause or flight is open, cancel mid-copy, uninstall, reinstall. A foreign file placed in the folder survives uninstall |
| **1.5 Trust without a certificate** · DT-INS-14 | Setup ships unsigned. The download page shows the notice the player will see, *Windows protected your PC*, with **More info** then **Run anyway**, and the SHA-256. It also says that PCs with Smart App Control block unsigned programs and should use the Store version. Keep Inno's `SignTool` hook in the script, switched off, so a SignPath or other certificate can be added without changing the installer | A fresh browser download on Windows 11 behaves as the page describes. The result with Smart App Control on is recorded |
| **1.6 Installed-game checks** · DT-INS-15 | Run the existing Windows package matrix (stage, lifecycle, replay, helicopter, helicopter-radio, default route) from the installed location, plus a silent install and uninstall for automation | CI installs silently, runs the matrix, uninstalls and finds the user directory unchanged |
| **1.7 Real-desktop pass** · DT-INS-16 | On a clean Windows 11 standard account: download through a browser, install, fly with a USB transmitter, upgrade from the previous Setup, uninstall | Evidence saved under the DT-INS research home with package hashes |
| **1.8 Store package** · DT-INS-17 | Build an MSIX from the same verified files on the Windows runner with the free Windows SDK tools: game executable as a full-trust desktop app, the Store's package identity, the icon set from 0.2. Test it locally with a self-made test certificate. Write `install-info.json` with kind `store` so the game hides its own update check and says updates come from the Store. Check where the packaged game keeps settings; Windows gives packaged apps their own data area, so a Store copy and a ZIP copy may not share a profile | The package installs and removes cleanly on a test PC, flies with a USB transmitter, and passes the installed-game matrix. The settings location is documented |
| **1.9 Store listing** · DT-INS-18 | Complete the listing: description and screenshots in English and Spanish, the IARC age questionnaire, the privacy-policy link from 0.3, the licensing notes. Submit for certification. Microsoft signs and hosts the package, so this route has no SmartScreen notice, works with Smart App Control and is not bound by GitHub's 2 GiB | Certified and installable from the Store on a clean PC, or the rejection reason is recorded with the next action |

### If the Windows payload does not fit

Use the same script with the game files taken from the release ZIP at install time. Setup is then a few megabytes. It first looks for the exact ZIP beside itself, and otherwise downloads the pinned file from the release over HTTPS, checks its length and SHA-256 and extracts it with Inno's built-in archive support. Before downloading it shows the size and checks free space on the temporary and target drives. This is the review branch's design. It needs its own acceptance for interrupted downloads, proxies and antivirus reaction to a downloader, so it is a fallback and not the first choice.

## Phase 2 · macOS disk image

**Recommendation for MacBooks.** Improve the existing ZIP instructions first. Trial a read-only Universal DMG alongside the ZIP. A Finder drag suits a game with no system services. A package installer adds steps and cannot establish publisher identity. Keep the ZIP for existing clients and recovery. This proposal supersedes the earlier Terminal recommendation in the December study.

**Implementation scope.** The [candidate builder](../../tools/release/README.md#mac-disk-image-candidate), [ZIP guidance](../FIRST-LAUNCH.md#install-on-macos) and mounted-volume launch hint implement the prototype. The hint requires a visible install-volume path. App Translocation may hide that path. The [M1 trial](../research/desktop-delivery-investigations/DT-INS-22/README.md) covers the first image. Browser delivery, Finder approval and lifecycle qualification remain open. Public releases still use ZIPs.

### What Apple checks

- [Apple Support](https://support.apple.com/en-us/102445) distinguishes a normal first-open confirmation from a block because Apple cannot verify the developer. Even identified apps can show the confirmation. Count these outcomes separately.
- [Developer ID and membership](https://developer.apple.com/programs/whats-included) normally cost USD 99 per year or local equivalent. [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) requires appropriate signing. The current ad-hoc signature cannot qualify. Changing the container, adding a checksum or using a free developer account cannot guarantee opening without an exception.
- **OD8** — Apple can [waive the fee](https://developer.apple.com/help/account/membership/fee-waivers) for a qualifying nonprofit, accredited educational institution or government entity. Individuals and single-person businesses are excluded. Check the paid-app agreement and digital sales restrictions across the organization, actual distribution rights and annual renewal. Free software alone does not qualify. Assume no waiver until Apple approves the publisher.

### Build and qualification order

1. **DT-INS-21 · 2.2 — Establish the baseline.** Download the current official ZIP in Safari on a clean MacBook. Record tag, digest, OS build, hardware, browser, account privileges, quarantine status, prompts and time to Home. Repeat from a clean state for each candidate. A prior exception can hide a block.
2. **DT-INS-23 · 2.4 — Help before launch.** Put illustrated instructions beside the download and in [First launch](../FIRST-LAUNCH.md) before changing the package. Show the official source, version, size, SHA-256 and ad-hoc status. The digest checks the download against the release record. Preserve quarantine and system security settings. Omit the proposed Terminal installer.
3. **DT-INS-20 · 2.1 — Test a single folder drag.** Keep the app, sibling receipt and `legal/` together in one OpenRC Simulator folder. [The receipt generator](../../tools/release/macos_reference_receipt.py) binds the final signed app. Moving the receipt inside afterward changes the bundle. After copying and ejecting, verify executable permissions, signature, receipt discovery under possible App Translocation, reference backend identity and complete exact replay. If this fails, hold the DMG and resolve the layout with DT-MAC-02h before offering an app-only drag.
4. **DT-INS-22 · 2.3 — Prototype locally.** On an available Mac, verify the final ZIP from [export.sh](../../app/export.sh), extract with `ditto` and build a compressed read-only image with `hdiutil`. Use a volume icon, folder on the left, arrow and Applications alias on the right, with a clearly separate illustrated help file. Include a writable user Applications destination in the guide. Check Finder at Retina and standard scale, light and dark appearance. Verify the mounted payload against the ZIP, run `codesign --verify --deep --strict` on the app and record Gatekeeper assessment separately. Require less than 2 GiB and DT-INS-04 publication checks. Use hosted automation only within available free capacity.
5. **DT-INS-24 · 2.5 — Handle misplaced launches.** If startup succeeds from the image, offer Finder instructions before flight. Test that an installed copy gets no hint. A blocked app cannot display its own help.
6. **DT-INS-25 · 2.6 — Compare and decide.** On supported MacBook combinations of Apple Silicon and Intel with macOS 15 and 26, test standard and administrator accounts, online and offline first opens, Safari and a second browser. Record unavailable combinations as untested. Compare with the same ZIP baseline. Capture each dialog, any credential request, manual steps, failed attempts and time to Home. Verify a second launch, transmitter flight, replacement with the game closed, settings and calibration retention, rollback to the previous folder and removal.
7. **DT-INS-26 · 2.7 — Conditional trust path.** Only with approved membership at no cost to the project, follow the [Mac trust pipeline](../research/desktop-delivery-investigations/DT-00-R1/02-macos-trust-pipeline.md). Sign nested code and the app with Developer ID and hardened runtime, notarize and staple before generating the external receipt. Sign, notarize and staple the final image. Repeat the downloaded online and offline tests under DT-09c. Require Gatekeeper acceptance without a manual exception before making that claim.

### First-open guide to validate

Copy the whole folder to Applications, eject the image and open the installed app. For a developer verification block, only if you trust the official download and have checked it, try **System Settings → Privacy & Security → Open Anyway** after the failed launch. Confirm only for OpenRC. If the option is missing or policy blocks launch, stop and record the exact message. For a damaged app, malware warning or mismatched digest, stop and report the release. Never recommend an exception for those cases.

**Promotion rule.** Prefer the DMG only on tested configurations where a new player can reach Home unaided, with fewer manual file operations, no new security blocks and all package and lifecycle checks passing. Otherwise retain the ZIP and publish the observed limitations. Keep the [desktop acceptance gates](../DESKTOP-DELIVERY-PLAN.md) separate from this usability result.


## Phase 3 · Linux menu install

Linux has no single installer format. The lowest-risk improvement is to let the ZIP install itself for the current user, which covers every distribution without a second 1.9 GB download. Store-style distribution is evaluated afterwards.

| Step | Work | Done when |
| --- | --- | --- |
| **3.1 Install script** · DT-INS-30 | One POSIX `install.sh` shipped in the ZIP, run without root. It copies the listed game files to `~/.local/share/openrc-simulator/app/` (honouring `XDG_DATA_HOME`), sets the executable bit, and writes `install-info.json`. It installs through a temporary sibling folder and two renames, refuses while the installed game is running, and repairs a half-finished state when run again. It never follows a link out of its own folder and never deletes by wildcard | Works with `sh install.sh` on a freshly extracted ZIP whose files lost their executable bit, from a path with spaces and a `%`. Killing it at any point and running it again leaves a working copy |
| **3.2 Menu entry and icon** · DT-INS-31 | Write `io.github.bultodepapas.openrcsimulator.desktop` to the user's `applications/` folder with name and comment in English and Spanish, a quoted absolute `Exec`, `TryExec`, `Categories=Game;Simulation;`, the correct `StartupWMClass` and an **Uninstall** desktop action. Install hicolor icons. Refresh caches where the tools exist | `desktop-file-validate` passes. The game appears in the GNOME and KDE menus with its icon, groups correctly in the dock or task bar, and launches by desktop ID |
| **3.3 Desktop icon** · DT-INS-32 | Optional. Copy the entry to the user's desktop folder and mark it trusted where the desktop supports it. GNOME hides desktop icons by default, so failure here is a note and not an error | Works on KDE. On GNOME it is skipped or works with the desktop-icons extension |
| **3.4 Install from the game** · DT-INS-33 | When a portable Linux copy starts and no installed copy exists, offer once: **Add OpenRC Simulator to your applications menu?** with **Install** and **Not now**, and keep the action in Settings. The button runs the same script by fixed path with fixed arguments, then offers to restart from the installed copy | A player who never opens a terminal can extract, start, click **Install** and afterwards find the game in the menu |
| **3.5 Update and remove** · DT-INS-34 | Running a newer ZIP's installer replaces the installed copy; an older one asks first. `uninstall.sh` removes only what the installer recorded: the app folder, the menu entry, icons and desktop icon. It keeps the user directory and says where it is | Upgrade keeps settings and calibration. After uninstall no installed file remains and a foreign file in the folder is untouched |
| **3.6 Real-desktop pass** · DT-INS-35 | Ubuntu 24.04 GNOME (Wayland) and one KDE Plasma system, with a USB transmitter: install, launch from the menu, fly, upgrade, uninstall | Results recorded per desktop. Menu install is advertised only for the desktops that passed |
| **3.7 Flathub evaluation** · DT-INS-36 | A time-boxed study, not a build. Flathub gives a software-centre install, automatic updates and Steam Deck reach, but it requires building from source, has repository size limits, and needs `--device=input` with Flatpak 1.16 or newer for radios. Check whether the native libraries and 1.9 GB of assets can be built and licensed on their terms | A written go or no-go with the owner for that channel. AppImage and tar.gz remain with the [Linux distribution plan](linux-support-distribution.md) |

## Phase 4 · Website and the update path

| Step | Work | Done when |
| --- | --- | --- |
| **4.1 Download choices** · DT-INS-40 | Per system, show the installer first and **Portable ZIP** second, each with version, real size and publisher. Add `?install=windows` and `?install=macos` as a separate selector; every existing `?download=` link keeps starting the ZIP. Reject mixed or duplicate parameters without starting anything. Bump the script cache key | [Site tests](../../site/test_downloads.cjs) cover old and new page and script combinations, every locale page and a release without installers. Links work with scripts and analytics blocked |
| **4.2 Notice follows the install kind** · DT-INS-41 | Using `install-info.json`, the existing update notice names the right action: *Get the new Setup*, *Get the new disk image*, *Get the new ZIP and choose Install*, or the current release-page link for portable copies. It still only opens the browser | Each install kind shows its own wording and link in English and Spanish. A missing or damaged marker falls back to today's behaviour |
| **4.3 Player documentation** · DT-INS-42 | Rewrite the install part of [first launch](../FIRST-LAUNCH.md) and the README download section: install, update, remove, where settings live, how to verify a download. Show the first-opening steps for Windows and macOS with pictures, in English and Spanish | A new player, or their parent, can install on each system from the page alone |
| **4.4 Release notes template** · DT-INS-43 | Every release states which installers it has, their signing status and known limits | The template is part of the release procedure |

## Phase 5 · Rollout

| Step | Work | Done when |
| --- | --- | --- |
| **5.1 Preview** · DT-INS-50 | Publish installers on one prerelease, labelled **Preview**, beside unchanged ZIPs. Ask a few pilots per system to install, fly and remove | No data loss, no broken shortcut, no install that needs help. Defects are fixed and retested on the affected system only |
| **5.2 Stable, one system at a time** · DT-INS-51 | Promote an installer to the stable page when its phase's real-desktop pass and the preview are clean. Read the public file back and compare its hash before the site links to it | The site offers only installers that passed. The other systems keep the ZIP as their first choice |
| **5.3 Stop rule** · DT-INS-52 | On lost player data, a wrong publisher, an installer that damages an existing copy or a failed uninstall: remove the installer link, keep the ZIP, publish a fixed release. Never replace the bytes of a published file | A written procedure, rehearsed once in the disposable repository |

## Phase 6 · Later, each on its own evidence

| Step | Option | Why it waits |
| --- | --- | --- |
| DT-INS-60 | **winget** manifest for the Windows Setup | Free reach. Accepts an unsigned installer that installs silently. Needs the stable Setup first |
| DT-INS-61 | **itch.io** page with `butler` uploads | Free hosting with a raisable file limit, patch-sized updates and an optional launcher on all three systems. A second place to publish and verify |
| DT-INS-62 | **Content packs** loaded with Godot's resource packs | The next answer to the 2 GiB limit after 0.7. Needs a download screen and a rule for replay identity. FlightGear, Warzone 2100 and Speed Dreams split their data this way |
| DT-INS-63 | **SourceForge mirror** | Free large-file hosting used by FlightGear, Speed Dreams and Stunt Rally. Only if GitHub alone stops being enough |
| DT-INS-64 | **In-game download and managed restart** | Owned by the [update plan](github-updates.md) and the review branch. It must pass recovery tests before any installer changes an existing copy on its own |

## Terms, privacy and young players

The code is MIT-licensed, so nobody is legally required to accept anything to run it, and the terms must not take away rights the open licences give. The acceptance step is there to make four things clear before play.

**Terms outline, one screen, plain words**

1. What this is: a free RC simulator. The code is MIT; models, artwork, sounds and brand names keep their own terms, listed in the `legal/` folder. The [licensing scope](../../LICENSING.md) is the source.
2. What you may do with this download, and where the other permissions are written.
3. No warranty, and liability limited as far as the law allows. Statutory consumer rights are not affected.
4. It is a simulator. It is not flight training or certification, and real models must be flown under local rules.
5. Privacy in three lines: no account; the game checks GitHub for new versions unless you turn that off, and GitHub sees your IP address when it does; technical telemetry is sent only if you choose **Enable**.
6. Young players: if you are under 18, ask a parent or guardian to read this with you. No purchases, advertising or chat.
7. Publisher, contact, governing law, terms version and date.

**Posture for children.** Keep collecting nothing by default. Under that posture the United States children's rule, the European consent ages (13 to 16 by country) and Colombia's Ley 1581 are not triggered by installing or playing, and an age gate in the installer would add a data question without adding protection. Three points go to the OD7 review: whether the daily update check should stay on by default, whether the telemetry prompt's recommendation is suitable where a child may be the one answering, and the website's analytics.

**Age ratings.** No rating is required for a direct download in the markets checked, and the Store's free IARC questionnaire in step 1.9 gives the Windows listing its ratings. Germany, Brazil and Australia have recent rules for games that were not fully verified here; include them in the OD7 review. A plain description on the site (no violence, no online interaction, no purchases) costs nothing.

## Test hosts and evidence

Follow the [host rules](../tools/test-hosts.md) and the [verification scope](../tools/shared.md#verification-scope). Installer lifecycle tests need a real desktop session and a clean user account, so headless CI proves the build and the silent paths only. For every claim record the package and installer hashes, system version, account type, display, controller and the result, under a `DT-INS` folder in the [delivery research home](../research/desktop-delivery-investigations/). A passing build, a passing installed-game matrix and a player's real install are three separate claims.

## Relation to the review branch

| From the review branch | In this plan |
| --- | --- |
| Keep the ZIPs; add an optional installer per system; never adopt a portable folder | Kept as rules 4 and 6 |
| Inno Setup, per-user, permanent `AppId`, sign Setup and uninstaller first | Kept in Phase 1, unsigned while nothing is spent, with the Store as the free signed route |
| Publication and the website reject or mishandle new assets; avoid circular hashes | Kept in 0.5 and 4.1, with an additive `installers.json` in place of a new manifest version |
| 2 GiB limit, warn at 90% | Kept in 0.1, with today's higher numbers |
| Mac sibling receipt; execute bit; quarantine tests on both architectures; signed and notarized image | Kept in 2.1, 2.2 and 2.6, with single-app drag as the preferred end state. Notarization waits in 2.7 |
| Linux: user-owned copy, XDG entry, `%` in paths, remove only recorded files | Kept in Phase 3, with one fixed folder in place of versioned generations |
| Small Setup that needs the ZIP beside it as the first Windows pilot | Changed: a self-contained Setup first, the small Setup as the fallback |
| Authenticated feeds (TUF), in-game transfer, managed restart, generations, Repair entry, withdrawal handling | Left out. They belong to automatic updating, stay in the [update plan](github-updates.md), and are not needed for a player-started install |
| One installer must not leave two removal mechanisms | Met by having no second writer: only the installer changes an installed copy |
| Steam edition | Analysed in [Steam as the main channel](#steam-as-the-main-channel). The branch's Steam plan stays the detailed reference |

## Not in this plan

Automatic or background updates, delta patches, a launcher, system-wide installs, ARM64 Windows or Linux packages, AppImage, DEB or RPM packages, content packs and any change to the game's own files. Paid signing and the Mac App Store are out while the no-spending decision stands. Steam is the one paid step under consideration (OD9). The 2 GiB ceiling stays with DT-08; this plan measures it, removes the repetition in 0.7 and names the next options.

## Sources checked on 16 December 2026

Inno Setup [release notes](https://jrsoftware.org/files/is7-whatsnew.htm) and [licence terms](https://jrsoftware.org/isorder.php) · [SmartScreen reputation](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation) · [SignPath Foundation terms](https://signpath.org/terms.html) · [winget manifest](https://learn.microsoft.com/en-us/windows/package-manager/package/manifest) · Apple on [opening unidentified apps](https://support.apple.com/en-us/102445) and the [fee waiver](https://developer.apple.com/support/fee-waiver) · [Godot macOS export and rcodesign](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_macos.html) · [Flathub requirements](https://docs.flathub.org/docs/for-app-authors/requirements) · [desktop entry Exec rules](https://specifications.freedesktop.org/desktop-entry/latest/exec-variables.html) · [children's privacy rule](https://www.federalregister.gov/documents/2025/04/22/2025-05904/childrens-online-privacy-protection-rule)

**Not verified in this pass, to confirm in the named step:** Store availability from Colombia and certification of the mixed asset terms (0.6, 1.9), SignPath's view of assets (0.6), Inno's size with its largest dictionary on the real payload and the memory it needs (1.1), where a packaged Store copy keeps settings (1.8), whether **Open Anyway** is offered for this app on macOS 26 (2.2), whether a folder drag avoids path randomization (2.1), an ad-hoc image staying under 2 GiB (2.3), `StartupWMClass` for this export (3.2), and the rating rules named above (OD7). The [zero-cost study](../research/desktop-delivery-investigations/DT-INS-00/README.md#sources) lists the additional sources.
