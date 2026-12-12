# Optional installation and updates for OpenRC Simulator

**DT-09a–d · DT-UPD-01–12 · 12 December 2026 · engineering proposal**

[Current implementation and step register](../github-updates.md) · [Notice, dropdown and installer contract](notice-and-handoff.md) · [Reproduced gaps](../../research/desktop-delivery-investigations/DT-UPD-01/notice-handoff.md) · [Desktop acceptance](../../DESKTOP-DELIVERY-PLAN.md) · [Roadmap](../../../ROADMAP.md#performance-and-desktop-delivery)

**Review outcome · 12 December 2026.** Proceed with offline packaging experiments. Hold online Setup, public installer links and managed replacement until their individual checks pass. Existing ZIPs and browser notices stay available. The [independent review and test matrix](../../research/desktop-delivery-investigations/DT-UPD-01/adversarial-review.md) explains what failed, what remains unproven and which experiment can change each decision.

**Next distribution phase.** The [Steam release plan](steam.md) covers the publisher, rights, SteamPipe, platform builds, store review, testing and operation. Start its rights audit and packaging experiment after the baseline. Steam manages its own installations. The portable ZIPs and direct installers remain available independently.

## Decision to test

**Fix the alert first.** A player should be able to see what changed, whether this copy can update, what the next click will do and how to get back to flying. Keep the three portable ZIPs, offline play and direct launch. Give existing builds a manual path to their first update-capable release. Today's **Download** opens GitHub. No automated transfer, installer, replacement or recovery has passed product acceptance here.

Ship improvements independently. A browser-only notice needs no installer. A fresh installer can pin one complete release without a live update feed. A verified download can help a portable player without owning their folder. **Any operation that supersedes an existing managed copy, including running Setup a second time, must first pass the recovery gate.**

## What players see

| Copy and owner | First install candidate | Update from the running copy | Failure or removal |
| --- | --- | --- | --- |
| Portable ZIP on all three systems, unknown or read-only path | Extract into a new folder. Keep the entire previous copy. | View release on GitHub. Once qualified, download the matching verified archive, reveal it and explain side-by-side extraction. Installation is a separate opt-in. | Preserve every original file. Use the old copy only if profile-compatible. Never adopt, prune or elevate in place. |
| Windows x86_64, direct managed | Small, signed per-version Inno Setup. First pilot requires the exact local ZIP with zero network requests. Show how to obtain it separately. Per-user destination, Start menu, optional desktop shortcut and launch. | A qualified new Setup or the in-game helper stages the same complete ZIP behind the same managed shortcuts. Use one inventory, lock, transaction and Repair entry. | Independent Repair can restore the last good generation. Uninstall removes owned files and matching links only. |
| Linux x86_64, direct managed | Optional **Install for me** from the extracted ZIP. Validate a user-owned destination, create a complete immutable generation and register an XDG menu entry and icon. | The local installer and in-game helper use the same verified generation selector. Pin physical paths and keep the selector fixed while a generation runs. | Independent Repair can reselect an intact generation. Offer visible removal. Preserve the portable tree. |
| macOS Universal | Qualify a signed, notarized DMG. Drag **one complete folder** containing the app, sibling receipt and legal directory to a fresh location. | Manual side-by-side by default. A moved app or loose bundle has no automatic rights. Require explicit enrollment and a separately proven whole-folder adapter. | Keep a compatible folder or reinstall the complete folder. Qualify Apple Silicon and Intel separately. |
| Steam edition, proposed | Choose Install and Play in the Steam Library. Launch the game directly. | **Managed by Steam** in Settings. Suppress GitHub update checks and installer offers. | Use Steam file verification and the release owner's tested recovery process. |
| External package manager | Use that manager's instructions. | Show **Managed by …** and the manager's update action where supported. Suppress competing GitHub install offers. | Manager owns repair, rollback and removal. |

Show the running copy, target, channel, architecture, publisher evidence, release notes, actual network bytes and peak space per volume. Count the partial archive, staging, extra copies and recovery reserve once. Recheck before extraction and activation. A tiny bootstrapper must disclose the game download. Never spend a second full transfer without renewed consent.

### Update interaction

1. Home shows a quiet **Update available ▾** control only when the player can use it. Settings → Interface → Updates remains the permanent path after Later or Skip. Both render one offer. If an existing preference file cannot be resolved, suppress automatic requests. Keep an explicit one-time check available.
2. Expanding shows the change summary and the **one primary action supported here**. Browser, local archive, verified transfer, managed restart and external manager are distinct actions. A missing package offers information only.
3. A transfer starts on explicit consent. Grant heavy work only at idle Home. Revoke on every activity request or lost controller. A verified file is ready for manual use. Only an enrolled, qualified copy can offer **Restart and update**. **Later** leaves the active game alone. Ordinary Quit never starts an install in the first release. A cancellation, discard or failed save vetoes the attempt even when a retry succeeds. Require fresh consent.
4. Confirm the actual running build, package, interactive Home and profile service health. If any check fails, explain recovery and show a usable Repair route. Never resume a flight as a side effect.

The [interaction contract](notice-and-handoff.md) owns state changes, UX copy, source boundaries and acceptance cases H01–H16. The [step register](../github-updates.md#implementation-sequence-and-acceptance) owns implementation status. The sequence below orders dependencies across both tracks.

### Which builds can change files?

These limits apply to offers initiated by the running game. A separate signed offline installer must independently verify its pinned release and enforce the same ownership and recovery rules.

| Condition | Allowed action | Stop condition |
| --- | --- | --- |
| Existing build or unresolved trust | Browser link and normal play | No update helper writes |
| Authenticated artifact, portable or unqualified install | Save a verified file separately and reveal it | No automatic edits to the installation, shortcuts or player data |
| Enrolled install with independently reachable Repair | Only the tested adapter may consume a one-use authorization after the matching quit | Any failed gate leaves the candidate inactive or enters explicit recovery |
| Managed by another distributor | Direct the player to that manager | No second update writer |

A package check proves which files are present. A launch check proves which version actually ran. A data check proves whether it can safely keep running or go back. Require all three independently.

## Delivery sequence

Start with 0. Then 1, 2, 3S and 3B.1 can proceed in parallel. Ship the corrected browser notice first. Gate individual capabilities independently. Full DT-09 and DT-UPD-01 acceptance stays open through upgrade and repair.

| Capability | Required sequence after 0 |
| --- | --- |
| Steam release | 0 → [S0–S7](steam.md#order-of-work). Reuse inventory, notice ownership and profile tests. No dependency on the direct installer or updater. |
| Correct browser alert | 1 → 6. Keep the existing ZIP-only route. |
| Fresh installer | 2 + 3S → 3A → 6. No live update feed required. |
| Verified manual download | 3S → finish 3B. Then 1 + 3B → 4 → 6. No installer required. |
| User-started installer upgrade or repair | 2 → 5A. Then 3A + 5A → 6 for that exact installer and layout. |
| In-game managed restart | 4 + 5A + explicitly enrolled, qualified installation → 5B → 6. |

Each phase uses only the specified part of a combined test case. Record which assertions ran. Use the [independent review gates](../../research/desktop-delivery-investigations/DT-UPD-01/adversarial-review.md#evidence-required-to-change-the-verdict) as additional acceptance conditions. An optional format may be omitted before freezing the release inventory. Never drop an asset from a frozen set to make a failed release pass.

| Phase and lead | Ordered subphases | Milestone and evidence required to advance |
| --- | --- | --- |
| **0 · Reproduce** · QA + DT, DT-UPD-01/04a | **0.1** Pin build, release metadata, locales, existing six files and old clients. **0.2** Run the [baseline](../../research/desktop-delivery-investigations/DT-UPD-01/notice-handoff.md). Convert defects to failing regression cases. **0.3** Assign copy ownership and a rollback owner per OS. | Save before-state events, ZIP identities and supported matrix. Identify browser-only, portable, external and managed test accounts. Ship no new rights. |
| **1 · Correct discovery and notices** · UI + app, DT-UPD-04a follow-up | **1.1** Resolve opt-out before checking. Fix cache scope, failed responses, withdrawal, same-tag refresh and failed Skip writes. **1.2** Use one Settings/Home state projection. Rename browser action. **1.3** Add the expandable control, safe focus, localized states and manual bootstrap help. | H01–H07 and H16 browser scope. No false Current, stale CTA, navigation trap or interruption. Native UI evidence before release. Can ship with existing ZIPs alone. |
| **2 · Fresh install only** · DT + package owners, DT-09a–d / DT-UPD-01 | **2.1** Specify inventory, ownership, profile preflight, locks, removal and independently reachable Repair. **2.2** Prototype Windows local reuse first, Linux registration and Mac signing preparation in parallel. **2.3** Use access-controlled artifacts on clean accounts. Keep restricted packages out of publicly readable CI outputs and logs. Interrupt staging, registration and uninstall. Refuse an occupied destination or superseding a shortcut. | H08–H09 and H10 refusal fixtures only. Prove cleanup or independent recovery after every partial install. Demonstrate install → direct launch → radio flight → replay where supported → remove. Keep foreign files, shared profiles and any prior installation intact. No upgrade switch. |
| **3S · Shared publication** · Release + WEB, DT-08 / DT-UPD-03 | **3S.1** Separate staged verification from published release validation. **3S.2** Prove publishing without advancing latest, public readback and serialized promotion. **3S.3** Rehearse interleaved tag and Pages jobs. | H15 publication subset. Preserve the existing exact six files. Block latest, site and feed promotion if readback fails or the predecessor changed. |
| **3A · Qualify one installer** · Release + WEB, DT-08/09 | **3A.1** Freeze final payloads and signature boundaries. **3A.2** Implement exact distribution records and all CI consumers. **3A.3** Rehearse mixed website versions, staged promotion and identical retry. | H07–H09, H10 refusal fixtures and H15 publication subset. Whole-set release verification and final public-byte readback on a rehearsal channel. May offer clean installs alone after 6, with an explicit refusal and manual path for existing owners. |
| **3B · Authenticate game offers** · Release + native, DT-UPD-02/03 | **3B.1** Compare maintained TUF clients on disposable repositories. **3B.2** Pin bootstrap, persistence, rotation and one-target verification. **3B.3** Publish verified asset descriptors, preserve Pages history and promote freshness last. | H15 trust subset. Two implementations agree on good and bad fixtures. Prove offline-key recovery, expiry, withdrawal, channel isolation and out-of-order retry. Reuse the existing ZIP-only publisher with the promotion safeguards below if 3A is deferred. |
| **4 · Assisted download** · UI + native, DT-UPD-04 | **4.1** Quote exact target, network and storage costs. **4.2** Stream through a short-lived native helper. Pause, cancel, resume and revalidate. **4.3** Reveal the verified package with layout-specific steps. | H11–H12. Measure paired Home, first Fly and active flight cost. Verify offline fallback, wrong archive refusal and no active-file mutations. No managed activation needed. |
| **5A · Survive replacement** · DT + data owners, DT-UPD-08 with 05/06/07 | **5A.1** Implement independent Repair, transaction journal, pre-engine profile admission and candidate health **before** switching. **5A.2** Rehearse Linux interruption first, then native Windows, Linux and Mac separately. **5A.3** Run old Setup → newer helper → old Setup → repair → remove. | H09–H10 and H14 via installer. Interrupt every boundary including recovery itself and reboot. Require a usable compatible generation or independent Repair. This gates even user-started replacement via a pinned offline installer. |
| **5B · Connect the in-game action** · app + DT, DT-UPD-04–08 | **5B.1** Bind the explicit restart to one guarded Quit. **5B.2** Revalidate after exit. Hand off to the same qualified adapter as 5A. **5B.3** Confirm actual Home health or recover. | H11–H14 via in-game flow and H16. Cancelled saves, stale callbacks, expired trust and ordinary crashes never apply. Windows first public managed pilot, other targets advance independently. |
| **6 · Admit one capability** · QA + release owner, DT-UPD-11/12, DT-12/13 | **6.1** Test the exact candidate and previous supported clients on a private rehearsal channel. **6.2** Run opt-in preview, broken candidate, withdrawal, rollback, failed renewal and recovery drills as applicable. **6.3** Decide per target. | Publish a signed-off receipt with scope, hashes and limits. Promote only tested bytes. Recheck the public download before advertising or authorizing it. Repeat on any changed artifact. |
| **7 · Optimize only with evidence** · native + release, DT-UPD-09/10 | **7.1** Compare adjacent, skipped, code, native, engine, asset and same-source exports. **7.2** Compare full ZIP with exact-byte reconstruction and authenticated tree equivalence. **7.3** Pilot only a measured winner through 6. | Record time, CPU, peak RAM/disk, bytes and replay identity. Require an exact base, bounded work and renewed consent for full fallback. Drop deltas if savings fail to justify upkeep. |

## First reviewable changes

- [ ] **PR 1 · Discovery regressions.** Move the relevant [diagnostic cases](../../../research/github-updates/desktop-delivery/notice_baseline.gd) into policy and UI tests with corrected expectations. Fix the response reducer and cache migration. Retain build-following channel, opt-out and manual cooldown.
- [ ] **PR 2 · Browser-only dropdown.** Exercise interaction from Fly without seeded focus. Shared Settings detail, release-page action, dismissals and error states. Include translations, native screen captures and the matching player help. No helper or package changes.
- [ ] **PR 3 · Package and route fixtures.** Freeze full inventories from approved staging inputs before archiving. Compare archive, extracted and installed inventories. Add mode checks, per-upload boundary checks, mixed-version site tests and an empty-destination installer harness. Run privately beside the unchanged six files.
- [ ] **PR 4 · Independent proof.** Split read-only trust verification and destructive recovery simulations into separate reviews. Use disposable keys, folders and user data. Keep both paths unavailable to players until their respective gates pass.

### First changes after review

| Priority | Smallest useful change | Evidence required before continuing |
| --- | --- | --- |
| 1 · App and WEB | Test locked opt-out preferences and mixed cached website versions independently of installer work. | Zero unsolicited update requests with uncertain preferences. No wrong-format redirect or unrelated shared parameters. |
| 2 · Release and DT | Freeze the full package inventory. Rehearse draft, failed upload, public readback and two stable tags finishing in reverse order in a disposable repository. | Missing components stop the build. No stale promotion, leaked pilot or unrecorded partial publication. |
| 3 · Platform owners | Prove offline Setup ownership, Linux physical paths and Mac executable permissions on real installs. | Each approved route independently launches, repairs and uninstalls without damage to coexisting copies. |
| 4 · Lifecycle and data owners | Exercise exit vetoes and interrupt recovery while another entry or installation is active. | No stale authorization, mixed running version, lost profile changes or false healthy result. |

Use the [review cases and evidence rules](../../research/desktop-delivery-investigations/DT-UPD-01/adversarial-review.md#evidence-required-to-change-the-verdict) alongside the existing acceptance register. These are changes to the design. No new installer or updater has shipped.

## Release stops

The [installation study](../../research/desktop-delivery-investigations/DT-UPD-01/installation.md) and [recovery study](../../research/desktop-delivery-investigations/DT-UPD-01/updates.md) explain packaging choices. Apply the following publication order to phases 3S, 3A, 3B and their release gates in 6.

1. **Freeze** each ZIP, native receipt, modes, licenses and complete installed inventory. Warn at 90% of 2 GiB and refuse each upload at or above 2 GiB. Test the boundary at −1, exact and +1 byte. Keep input inventory and discovery-size parsing separate.
2. **Build** any Setup against the frozen ZIP digest. The 3A offline route checks the publisher-signed Setup, pinned length and digest plus a bound installed-file inventory. It cannot depend on the later manifest that hashes Setup. A bundled unsigned Linux inventory alone proves consistency. Require separate publisher authentication for verified delivery. On Mac cover the sibling files as well as the app. Finalize signatures, then hash final delivery artifacts. Generate the manifest and checksums last. Preserve historical verification. A proposed v3 declares every allowed kind, OS, architecture, tag, filename, length, SHA-256, source digest, signing evidence and run. Reject missing, duplicate or extra items. Keep prototypes out of production.
3. **Verify** the declared set in CI. Update [job selection](../../../tools/ci/policy.py), [workflow and required dependencies](../../../.github/workflows/ci.yml), [export expectations](../../../app/tests/test_export_identity.py), [release validation](../../../tools/release/manifest.py), [publication and retry](../../../tools/release/publish.py) together. Verify each kind with its own inspector. The 3B update client checks one authenticated descriptor, bound manifest, selected artifact and complete installed inventory without downloading other platforms.
4. **Promote** under cross-tag serialization for stable/latest and for all Pages writers. Recheck the expected predecessor and tag. Verify staged bytes before visibility. Publish without automatically advancing latest. Read back public bytes and stable IDs before advertising, updating latest or advancing signed channels. A public release can already reach legacy discovery. Rehearse that interval, partial visibility and withdrawal. Stop on mismatches. Publish immutable targets and versioned metadata before the final channel timestamp. Preserve root history and unrelated site content.
5. **Stop** the affected route on any wrong action, unexpected identity, profile loss, launch gap without Repair, invalid publisher, regression or unverified recovery. Halt promotion, withdraw authorization, disable affected links, preserve the last good copy and record recovery instructions. Keep qualified manual paths available. A fresh cache cannot guarantee immediate withdrawal offline.

## Explicit deferrals

Keep online Windows Setup disabled until the [bounded transport gate](../../research/desktop-delivery-investigations/DT-UPD-01/adversarial-review.md#discovery-and-package-admission) proves pre-transfer consent and storage checks, zero network requests on reuse and rejection of short or oversized bodies before exceeding the approved byte count. This is separate from phase 4.

Direct distribution excludes silent downloads, forced updates, updates on ordinary exit, launch at login, permanent launcher, privileged service, account, updater telemetry dependency, self-written cryptography or replacement of a manager-owned package. Defer **Install when I exit** until a separate design proves no surprise relaunch, persistent recovery and health on a later intentional launch. Use the [Steam plan](steam.md) for that channel. Defer other stores, AppImage, Flatpak distribution, content packs and binary patches to separate evidence and ownership decisions. Keep the existing channel default. No broad support claim from a single system.
