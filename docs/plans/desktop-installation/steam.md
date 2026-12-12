# Steam release plan for OpenRC Simulator

**Proposed next distribution phase · DT-08 / DT-09 / DT-12 / DT-13 · 12 December 2026**

[Desktop delivery sequence](plan.md#delivery-sequence) · [Notice and handoff](notice-and-handoff.md) · [Desktop acceptance](../../DESKTOP-DELIVERY-PLAN.md) · [Valve review checklist](https://partner.steamgames.com/doc/store/review_process)

**Recommendation.** Keep portable ZIPs and optional direct installers. Add one free Steam game with platform-specific files. Start with a private Windows x86_64 install. Prepare native Linux and Mac in parallel and advertise each only when its actual Steam download passes. Use Steam's client to install, update, verify and remove this edition. A Steam launch should open the simulator directly.

**Start now with two inexpensive decisions.** Identify a redistributable training aircraft and field, including their promotional rights. In parallel measure the real exported executables and qualify a separate game-data pack. Neither task needs an AppID. The [README](../../../README.md#L242-L244) records a Steam ambition and funding goal. This plan assumes no payment, registration, approved content, price decision or release date. The owner decides those separately.

## Order of work

S0–S7 are local milestones in this proposal. They leave existing track IDs and shipped behavior unchanged. Start S0 after the desktop baseline. S1, S2 and storefront preparation can overlap once the scope is known. Steam needs the inventory, ownership and profile checks from the direct plan. It can ship independently of Inno Setup, the GitHub trust feed, the replacement helper and custom delta patches.

| Phase | Owner and ordered work | Evidence to advance |
| --- | --- | --- |
| S0 · Scope | Product + rights. **0.1** Choose publisher and free or paid terms. **0.2** Audit assets and media. **0.3** Freeze the smallest complete, playable candidate and exclusions. | Every included item has an evidence record. Excluded files are absent from the shipped content. |
| S1 · Partner | Owner. **1.1** Confirm signer, bank and tax readiness. **1.2** Complete Steam Direct and activate the app credit. **1.3** Assign named access and recovery contacts. | Partner verified, AppID recorded, fee date and account restrictions known. |
| S2 · Export | Engine + release. **2.1** Measure and split data. **2.2** Bind distribution, package and replay identity. **2.3** Isolate local data and disable competing update actions. | Offline inspection, changed-file rejection, launch, replay and coexistence checks pass. |
| S3 · Delivery | Release + platform owners. **3.1** Configure depots, packages and launch options. **3.2** Preview file mappings. **3.3** Upload privately, install on clean machines and test A → B → recovery. | Exact installed file lists and native evidence per target. No public promotion. |
| S4 · Store | Product + art. **4.1** Capture cleared gameplay. **4.2** Complete store fields, survey, support and pricing. **4.3** Submit Store Presence first. Publish Coming Soon manually once approved and ready. | Public timestamp recorded. Every advertised claim maps to a working build. |
| S5 · Pilot | QA. **5.1** Test with a second entitled account. **5.2** Optionally open a limited Steam Playtest. **5.3** Fix or drop unsupported claims and freeze the exact candidate. | Acceptance matrix below completed. No unresolved launch, data, input or licensing blocker. |
| S6 · Release | Owner + QA. **6.1** Put the tested build on the unreleased app's Default branch. **6.2** Test through Play and submit the build checklist. **6.3** Confirm all clocks, approvals and fallback before manual launch. | Store and build approved. Public customer installation verified and support staffed. |
| S7 · Operate | Release owner. **7.1** Rehearse on a restricted branch. **7.2** Promote the tested BuildID. **7.3** Check public delivery, publish notes and handle incidents. | Per-release record, safe recovery decision and measured patch costs. |

## S0 · What can we ship?

A free base game matches the current download model. Select **This is a free product** at creation if approved. Confirm the free store package. If charging, reopen asset grants, support commitments, regional pricing and price approval first. A paid Early Access version beside an equivalent free ZIP raises a pricing conflict under Valve's [Early Access rules](https://partner.steamgames.com/doc/store/earlyaccess). Resolve that with Valve before choosing that route. For an experimental build, prefer a private test or Playtest until the full product is ready. See [free products](https://partner.steamgames.com/doc/store/freetoplay).

The [code license](../../../LICENSING.md) and [earlier Steam rights study](../../research/licensing-foundations-2026-11-30.md#L211-L217) leave asset decisions to the actual grants. Extend the [permission record](../../ASSET-PERMISSION.md#L24-L29) for each file and derivative. Record owner, evidence reference, hash, territory, term, tester access, Valve distribution, updates, [continued downloads after withdrawal](../../ASSET-PERMISSION.md#L44-L46), free and paid use, screenshots, video, source delivery and obligations. Use allowed, denied or unknown per use. Hold the affected item until resolved, replaced or removed. Keep underlying private agreements outside the public tree.

| First audit | Action before packaging or capture |
| --- | --- |
| [Turbo Lumber, MoonRunner and Guaro3d Twin Porter](../../../ASSET-LICENSES.md#L11-L21) | Confirm Steam and future-version rights. The register ties grants to particular public releases, including the work shipped as v0.5.3. A source-archive grant has a different scope. |
| F4U, Vantage/Avanti, HX-700 and Extra 300 EP | Reconcile creator, depiction, delivery and derivative rights with the [aircraft guide](../../AIRCRAFT-LICENSING.md). Use a cleared substitute if proof is missing. |
| [OpenRacer-derived frame](../../../app/assets/multirotors/openrc-fpv5/NOTICE.md), scenery, trees, sound, fonts and kits | Check editable source, notices, attribution, applicable share-alike terms and actual delivery. Valve's [open-source guidance](https://partner.steamgames.com/doc/sdk/uploading/distributing_opensource) addresses SDK and code licensing. Review the frame asset separately. |
| [Radio and sponsor marks](../../../site/BRANDS.md#L59-L67), faceplate photos and blimp artwork | Audit each placement and the intended promotional use. Jumper's record says no written reply was on file. Choose unbranded alternatives where needed. Review [Valve's advertising rules](https://partner.steamgames.com/doc/marketing/advertising) for contextual branding. Exclude advertising rewards and gates. |

The [presets](../../../app/export_presets.cfg#L7-L10) export resources broadly and add kit files. Inspect the final PCK, nested archives, generated artwork, default selections and legal notices. Removing a menu item can leave its data in a depot. Test old preferences pointing to an excluded aircraft and preserve user-created work. The owner must review the actual Steam Distribution Agreement before commitment. This is a clearance workflow, with no legal approval implied.

## S1 · Account, costs and calendar

- **Publisher in Colombia.** Use the entity with authority to grant distribution rights. Valve supports an individual signing under their full legal name or a company with matching records. Complete digital agreements, identity verification, bank information and the tax interview, including for a free release. Check that the matching bank account can receive USD via SWIFT. Confirm charges with the bank. The interview and applicable local advice determine tax treatment. See [partner FAQ](https://partner.steamgames.com/doc/gettingstarted/faq) and [payments](https://partner.steamgames.com/doc/finance/payments_salesreporting/faq).
- **Steam Direct.** Budget **US$100 per game**, plus applicable tax. One base AppID can serve all three OS depots. The payer activates the credit. Steam Wallet funds are excluded. The fee is nonrefundable and recoupable after US$1,000 of Steam Adjusted Gross Revenue. Budget the full fee for a free release without purchases. See [Valve's fee terms](https://partner.steamgames.com/doc/gettingstarted/appfee).
- **Other costs.** Standard [Apple Developer Program](https://developer.apple.com/programs/enroll/) membership is US$99 per year or local equivalent if needed. With a new standard membership, the two published fees total **US$199 in year one** before taxes or regional differences. Quote rights, signing, trailer production, localization, hardware QA and support separately.
- **Access.** Separate the authorized signer, limited build uploader and release owner. Enable Steam Guard, verify recovery and test the phone or mobile confirmation path. Keep SDK tools, credentials, tax forms, bank details and sessions out of Git and public logs. The release owner needs both **Publish app changes to Steam** and **Manage pricing and discounts** to publish Coming Soon and launch. Allow for Valve's three-day restriction after account security changes when setting builds live on a released title.

[Steam Direct](https://partner.steamgames.com/steamdirect) estimates 15–30 days for initial paperwork. [Onboarding](https://partner.steamgames.com/doc/gettingstarted/onboarding) currently lists **21 days from fee payment** for the first few titles. [Coming Soon](https://partner.steamgames.com/doc/store/coming_soon) must be publicly visible for **at least 14 days**. Track these clocks independently. The earliest release is the latest of the applicable fee deadline, public page deadline, partner clearance, both approvals, package readiness and product acceptance. Use the live dashboard if its restrictions differ.

Allow at least seven business days for each review and correction round as a planning buffer. Record the intended date privately, keep the public wording flexible and reassess before the [two-week date-change cutoff](https://partner.steamgames.com/doc/store/release_dates). Avoid committing to a calendar date while rights, signing or input support remain unresolved.

## S2 · A Steam build that cooperates with the portable game

Reviewed [delivery branch 1fa10bf](https://github.com/bultodepapas/OpenRCsimulator/tree/1fa10bf8bcd1fe54e12cac873bfe8b213c915757) and [main a0a1570](https://github.com/bultodepapas/OpenRCsimulator/tree/a0a1570df3654716be0153ca3ecf131cb04469f8). The branch and main have diverged. Recheck the merged candidate. Keep the existing three ZIPs, six-file publication contract and direct updater tests working. Keep the Steam workflow separate from the [tagged GitHub export](../../../.github/workflows/ci.yml#L1227-L1243). Reuse source, content, build tools and qualification wherever possible. A Steam-specific export gets its own hashes and evidence.

### Game data and replay identity

Valve [advises against concentrating a game around 2 GB or larger into one executable](https://partner.steamgames.com/doc/store/review_process). The [v0.5.3 measurements](../../research/desktop-delivery-investigations/DT-UPD-01/installation.md#what-ships-today) are compressed ZIP sizes near 1.86–1.89 GB. Actual executable and installed sizes are still unknown. This guidance is separate from GitHub's asset ceiling.

1. **Measure before changing.** Record executable, PCK, native dependencies, total installed bytes and free-space peak for all three systems. Windows and Linux currently [embed the PCK](../../../app/export_presets.cfg#L20-L42). Prototype a Steam-only separate PCK alongside each executable. Prefer that layout for large builds. Keep the Mac pack in the app. Test the actual engine's pack discovery from a different working directory. Deliver all required content through Steam.
2. **Prove the loaded pack.** The [pinned Godot loader](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/config/project_settings.cpp#L723-L773) tries embedded data first. It also considers bundle resources on Mac, two possible sibling names and working-directory fallbacks. Test stale embedded A alongside intended B, both sibling names, a missing sibling with a working-directory fallback, a direct-edition pack and a leftover settings override. Instrument the actual opened pack and match it to the approved edition before profile access or update routing. A check inside an already loaded script is too late. If the pinned template cannot enforce the selected layout, defer the split and qualify an early engine-level check before shipping.
3. **Make one complete identity.** Update the [export probes](../../../app/export.sh#L393-L425), [packaging code](../../../research/native-kernel/package.py), [manifest checks](../../../tools/release/manifest.py#L334-L377), [native admission](../../../app/app_state/native_package.gd#L39-L60) and [flight-log reader](../../FLIGHT-LOGGING.md#L27-L48) together. Introduce a versioned receipt covering executable, exact PCK and scripts, native libraries, content and immutable distribution record. Define filenames, lengths, modes and hashes. Bind the full inventory externally after signing. Keep legacy embedded identities readable. Reject missing, extra, mixed and mutated files. A B pack beside an A executable must never qualify as exact A replay.
4. **Keep verification costs visible.** Verify the full staged and Steam-installed tree during qualification. Measure cold-start and first-flight costs of run-time verification. Preserve receipt checks at their actual use boundaries. Keep large file reads out of the flight loop. Freeze the final bytes before uploading and retain a protected exact-replay test copy subject to rights.

**Offline finding.** On the reviewed branch, the [configured release inspector](../../../tools/telemetry/release_gate.py#L76-L100) selected the Windows or Linux executable even with a neighboring PCK. The [Windows kernel fixture](../../../tools/release/test_manifest.py#L198-L239) accepted two distinct additional PCK bodies under the same receipt. These tests isolate two functions. The ordinary embedded build and the full release pipeline were outside this experiment. A proposed split needs an explicit layout verifier even with product telemetry off.

<details>
<summary>Reproduce both cases from the repository root with Python 3</summary>

~~~sh
python3 -B - <<'PY'
from io import BytesIO
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
from zipfile import ZipFile
from tools.telemetry import release_gate as gate
from tools.release.test_manifest import WindowsPayloadTests

def fixture(label):
    name = b"build_info.json"
    data = ('{"sample":' + str(label) + '}').encode()
    table = (struct.pack("<II", 1, len(name)) + name
             + struct.pack("<QQ16sI", 0, len(data), b"", 0))
    pack = (struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 6, 0, 2, 40, 40 + len(data))
            + data + table)
    assert gate.resources(BytesIO(pack), len(pack))[name]["sample"] == label
    return pack

with TemporaryDirectory() as tmp:
    for exe in ("OpenRC Simulator.exe", "openrc-simulator.x86_64"):
        sidecar = str(Path(exe).with_suffix(".pck"))
        path = Path(tmp) / "sample.zip"
        with ZipFile(path, "w") as z:
            z.writestr(exe, b"stand-in" * 8)
            z.writestr(sidecar, fixture(1))
        try:
            gate.package(path, "v0.5.3", "a" * 40)
        except ValueError as err:
            assert str(err) == "missing embedded Godot pack", str(err)
            print(exe, "selected instead of sidecar")
        else:
            raise AssertionError("Recheck package selection")

test = WindowsPayloadTests("test_matching_archive_passes")
try:
    test.setUp()
    for label in (1, 2):
        item = test.archive()
        with ZipFile(test.root / item["filename"], "a") as z:
            z.writestr("OpenRC Simulator.pck", fixture(label))
        test.validate(item)
        print("Kernel receipt accepted pack", label)
finally:
    test.doCleanups()
PY
~~~

The synthetic directory follows the [existing parser fixture](../../../tools/telemetry/test_release_gate.py#L15-L41). The baseline prints two executable selections and two accepted synthetic bodies. The future Steam verifier must read the intended external pack and reject a changed one. These stand-ins contain no real game data.

</details>

### Who owns the update notice?

Use a dedicated Steam export configuration with an explicit distribution feature and a matching packed field written by the [build-info plugin](../../../app/addons/build_info/export_plugin.gd#L15-L28). Extend the [reader](../../../app/app_state/build_info.gd#L7-L26) and test unknown and conflicting values. Treat the feature as routing information only. Verify ownership separately for each direct installation. Never infer it from a folder name, an environment variable, presence of Steam or a new launch argument. [User arguments can start a technical flight](https://github.com/bultodepapas/OpenRCsimulator/blob/a0a1570df3654716be0153ca3ecf131cb04469f8/app/app_root.gd#L698-L705).

| Running edition | Home and Settings | Who acts |
| --- | --- | --- |
| Steam, including offline and private beta | No GitHub alert. Show **Managed by Steam**, running version and instructions to use Library → Downloads or Properties → Installed Files. Never claim the latest version without proof. | Steam handles [updates](https://partner.steamgames.com/doc/store/updates), branch changes, verification and removal. Suppress direct installation, checking, download, repair and update-triggered restart actions. Preserve graphics recovery. |
| Direct portable or managed | Keep the [direct notice and action rules](notice-and-handoff.md#state-and-action-contract), even if added as a non-Steam shortcut. | The player or the qualified direct adapter owns only its own copy. |
| Missing or inconsistent new identity | Explain the installation cannot be identified. Offer instructions. | No automatic checks, update writes or fallback to the other channel. |

Guard [startup](https://github.com/bultodepapas/OpenRCsimulator/blob/a0a1570df3654716be0153ca3ecf131cb04469f8/app/app_root.gd#L3431-L3449), [manual checks, cached status and browser actions](https://github.com/bultodepapas/OpenRCsimulator/blob/a0a1570df3654716be0153ca3ecf131cb04469f8/app/app_root.gd#L3728-L3839) and [return from flight](https://github.com/bultodepapas/OpenRCsimulator/blob/a0a1570df3654716be0153ca3ecf131cb04469f8/app/app_root.gd#L992-L1004). Test a primed GitHub offer, stale callback, forced source override, Skip, renderer restart and both copies open. Require zero GitHub update requests, GitHub cache writes, direct patch work or installer actions from the Steam edition. The GitHub copy must retain its own channel and opt-out. Reject direct Setup, Repair and upgrade destinations inside the Steam install tree. Test an attempt to install over a Steam library, including through a filesystem alias. Require a fresh, separate location.

### Local data, privacy and optional services

- Prototype a separate [Godot user directory](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html) at export time before [renderer configuration](../../../app/project.godot#L5-L18) loads. Give Playtest its own directory. Check the selected directory from first engine access through graphics restarts, including execution directly from disk. Offer a later explicit copy of validated settings and calibration with both games closed. Leave originals intact. Never copy locks, deletion fences in isolation, updater state or consent. Avoid silent resets of transmitter calibration.
- A per-OS-user folder can be shared by multiple Steam accounts. Document this local limitation and test account changes. Keep [Steam Cloud](https://partner.steamgames.com/doc/features/cloud) off until per-user paths, conflict resolution and rollback are proven. Never wildcard-sync logs, replays, machine graphics, calibration, secrets or caches. Require compatible profile readers and writers on Default ↔ beta transitions.
- For the pilot omit all three [product telemetry inputs](../../../app/addons/build_info/export_plugin.gd#L31-L47) in a separate job. Check the actual PCK and network trace for absence. Preserve local flight instrumentation and recordings. Resolve the [receiver mismatch](../telemetry/field-audit-2026-12-12.md#L3) and review consent, retention and privacy before enabling collection. Steam statistics cannot provide per-flight diagnostic consent.

## S3 · SteamPipe delivery

Use [Steamworks SDK ContentBuilder](https://partner.steamgames.com/doc/sdk/uploading) for upload. [Runtime API integration is optional](https://partner.steamgames.com/doc/sdk/api). Start without a permanent launcher, Steam DRM wrapping, a new runtime plugin or a companion account. No installer, DMG, public ZIP, debug files or development `steam_appid.txt` belongs in a depot.

One base AppID, three proposed [OS-filtered depots](https://partner.steamgames.com/doc/store/application/depots), all languages initially. Use real assigned IDs. Limit the live set to tested platforms. Keep game files, legal notices and all sidecars in each relevant depot. Separate a shared content depot only if byte identity, mount order, rollback and patch savings are proven.

| Target and launch option | Qualification |
| --- | --- |
| Windows x86_64 · `OpenRC Simulator.exe` | Release configuration, PCK, kernel, ground-vehicle DLL, GDExtension and receipts. Check imported libraries on a clean standard account. Select only necessary Common Redistributables. Test a secondary library drive, spaces, Unicode, antivirus locks, verify and reinstall. |
| Linux x86_64 · `openrc-simulator.x86_64` | Start with Valve's recommended [Steam Linux Runtime 4.0](https://github.com/ValveSoftware/steam-runtime#steam-runtime). Build native components in its SDK and [select the matching runtime](https://partner.steamgames.com/doc/store/application/platforms/linux) for the branch. Qualify the pinned Godot template, full ELF inventory, executable modes, case, graphics and USB input inside Steam. Rebuild and requalify incompatible components. Track Windows under Proton separately. |
| macOS Universal · `OpenRC Simulator.app` | Valve [requires 64-bit and Apple notarization](https://partner.steamgames.com/doc/store/application/platforms). Keep [ad-hoc development checks](../../../app/tests/check_macos_export.py#L55-L60) and add a separate Developer ID path. Sign nested code first, assess overlay entitlements, [notarize](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution), staple and verify. Regenerate the external receipt from the final app. Ship the sibling `OpenRC Simulator.app.openrc-reference-receipt` and `legal/`. Test the bundle, permissions, reference evaluator and replay on Intel and Apple Silicon after Steam installation. |

1. Configure install directory, supported OS, launch option per OS and dependency choices. Publish the test configuration. Require exact equality of the Developer Comp and Store depot ID sets. Attach every configured depot to at least one appropriate package. Keep test-only depots in dedicated test packages, check each grant and remove unused definitions. A branch password alone grants no product license.
2. Generate reviewed app and depot VDF mappings from clean staging directories. Run `Preview=1` with output and cache outside the payload. Compare its file list with the approved inventory and fail on unexpected files or path collisions. Use an isolated authorized uploader. Keep `SetLive` empty, disable preview for the actual upload and review the result.
3. Record BuildID and each depot manifest ID *after* upload in a release ledger. Keep IDs as strings. Avoid changing a delivered file to embed the newly assigned BuildID. Set a password-restricted [test branch](https://partner.steamgames.com/doc/store/application/branches), install through Library, verify hashes and modes, and repeat on a clean entitled account.

## S4 · Store and review materials

Use Valve's [current templates and dimensions](https://partner.steamgames.com/doc/store/assets) and [artwork rules](https://partner.steamgames.com/doc/store/assets/rules). Prepare clean title art from the [official master](../../../app/assets/branding/README.md) without its BETA badge. Remove other status badges and third-party marks unless permitted for that exact use. Keep GitHub and donation URLs, QR codes and promotional messages out of [store descriptions and graphics](https://partner.steamgames.com/doc/store/page/description). Use the dedicated website and support fields.

| Deliverable | Working checklist |
| --- | --- |
| Store capsules | Header 920 × 430, small 462 × 174, main 1232 × 706, vertical 748 × 896. Check readability at thumbnail size. |
| Library and icons | Capsule 600 × 900, hero PNG 3840 × 1240, transparent logo PNG 1280 wide and/or 720 high, header 920 × 430, shortcut 256 × 256 ICO/PNG, app icon 184 × 184 JPG. |
| Gameplay media | At least five genuine 16:9 gameplay screenshots at 1920 × 1080 or higher, tagged correctly. Suggested shots from cleared builds include runway takeoff, circuit, approach, ground driving and a drone gate. Process and make visible at least one gameplay-tagged trailer before launch. Show actual controls and landing, then other supported vehicles. Verify music and footage rights. |
| Text and features | English fallback, Spanish first localization, short and long descriptions, publisher, developer, relevant tags, support contact, planned release date and tested per-OS minimum specs including CPU, GPU, system version, RAM and disk. Complete the controller wizard and language matrix for interface, subtitles and audio separately. Disclose applicable external accounts, EULA and DRM. Explain alpha limitations, avoid physical-training claims and keep review prompts out of the game. |

Complete the [Content Survey](https://partner.steamgames.com/doc/gettingstarted/contentsurvey) before submission. Check age ratings, mature content and AI provenance for the actual build and store assets. Inventory AI-assisted shipped art, audio, localization and other player-facing content. Distinguish pre-generated work from live generation, which needs safeguards. The [tractor record](../../../app/assets/scenery/farm_tractor/LICENSE.txt#L8-L14) distinguishes AI-assisted scripts from directly generated geometry. Record that distinction and resolve any uncertain classification with Valve. Check the [German rating requirement](https://partner.steamgames.com/doc/gettingstarted/contentsurvey/germany) and territory availability.

## S5 · Pilot acceptance

First test the actual base app using authorized accounts. For a larger trial, [Steam Playtest](https://partner.steamgames.com/doc/features/playtest) offers a separate child AppID with its own configuration, files and simplified review. Public signups appear on the main page. Limit access, collect explicit feedback and close access when finished. Repeat final tests against the base app. A Playtest pass cannot certify different depots.

| Test | Pass condition |
| --- | --- |
| Clean install, update, repair and removal | Steam Play enters responsive Home without elevation, another installer or required external downloads. Verification restores a missing or altered owned file. Steam removal leaves portable copies and user data intact. Test Offline Mode after a successful online install. |
| RC radio and Steam Input | Exercise [saved profile selection](../../../app/input/controller_service.gd#L114-L151) with a USB transmitter, keyboard and physical plus [emulated pad](https://partner.steamgames.com/doc/features/steam_controller/steam_input_gamepad_emulation_bestpractices), with Steam Input on and off. Vary plug order. Check every axis, switches, disconnect, overlay focus, replug and sleep. No double input, unintended throttle, profile overwrite or unexpected role switch. |
| Simulator and data | Fly, land, change vehicles, edit and save a Workshop item, record and replay a flight. Test failed save, normal quit, graphics restart, both editions, account change and a beta downgrade. Preserve settings, statistics deletions, radio profiles, skins and recordings. |
| Update and rollback | Test A → B, skipped versions, interrupted downloads, low space, stale loose files, changed PCK, locked files, new schema and a failed B. Recovery never edits a live profile behind the player's back. Verify each OS after a multi-depot promotion. |
| Performance and patching | Compare same-source rebuild, code-only, one livery, scenery and engine change. Record network bytes, total disk writes, peak temporary space, time to Play, CPU and peak RAM. SteamPipe reuses chunks but may reconstruct whole packs. Keep order stable. Compare Home, first Fly, frame pacing, 50 cycles and 30-minute soak against the [desktop gates](../../DESKTOP-DELIVERY-PLAN.md#home-flight-and-release-gates). |
| Optional Steam Deck | Test native Linux and Proton separately on device. Check 1280 × 800, playable 30 FPS at defaults, controller-only navigation and text entry, prompts, suspend/resume and readable glyphs at least 9 px high, aiming for 12. Leave [compatibility status](https://partner.steamgames.com/doc/steamhardware/compat) to Valve. |

## S6 and S7 · Launch and maintain

1. Follow the two [release checklists](https://partner.steamgames.com/doc/store/releasing). Submit Store Presence before the game build. For build review, select the near-final full product on **Default** manually. Confirm store platforms, package contents, published settings, complete dependencies and price state. Launch from the green Play button for at least five minutes on the final candidate within the last seven days. Repeat per listed OS as project policy. Give reviewers a short keyboard or gamepad route to Home, takeoff and landing without specialist equipment, or disclose required hardware.
2. Recheck the release owner’s two publishing permissions and access to mobile confirmation. Confirm all S1 deadlines, both approvals and the rollback rehearsal. The release owner uses **Release App → Publish Now → Release Now**. Reinstall on a regular customer account. Check each platform, downloads, support links and release notes.
3. For subsequent releases, test privately, compare the proposed BuildID with the last approved version, check all OS depots and promote that exact build manually. A GitHub tag never promotes Steam automatically. Steam and GitHub may release on different dates. Publish the actual version per channel. Never advertise an available Steam update based on the GitHub tag.
4. **Incident.** Stop promotion on a missing dependency, incorrect depot, profile loss, controller regression or crash loop. Compare the actual live BuildID with the ledger. Reassign the previous known-good build only after confirming retained files, permissions, depot availability and backward-compatible data. Otherwise ship a forward repair. Communicate the affected version and recovery instructions. Recheck a fresh installation and an upgraded one.

**Release record for every promotion.** Keep source SHA, version, distribution, rights revision, toolchain, OS and architecture, signer, file inventory digest, AppID, package grants, BuildID, depot manifest IDs, branch, previous build, profile compatibility, evidence links, operator, time and accept/defer decision. Keep credentials and private evidence out of public records.

**Later decisions.** Consider achievements and per-account Cloud only after the base product is stable. The current in-game Workshop is local. [Steam Workshop](https://partner.steamgames.com/doc/features/workshop/implementation) needs separate publishing rights, moderation, validation of imported files, dependency management and removal policy. Reuse the [prior UGC study](../../research/moonshot/product-platform-2026-10-28.md#L66). Defer multiplayer, DLC, paid Early Access and support badges until a specific owner demonstrates each feature.

**Scope of evidence.** Public documentation and repository sources were reviewed on 12 December 2026. The synthetic package experiment ran on Linux. No partner dashboard, private agreement, live Steam upload, signed export, installed size, patch saving, hardware test or Valve approval was verified. Recheck the current partner checklist before spending or publishing.
