# Optional installation and updates for OpenRC Simulator

**DT-09a–d · DT-UPD-01–12 · proposal for engineering review**

[Release priorities](../../../ROADMAP.md#performance-and-desktop-delivery) · [Desktop acceptance](../../DESKTOP-DELIVERY-PLAN.md) · [Update requirements and delivered scope](../github-updates.md) · [Installation research](../../research/desktop-delivery-investigations/DT-UPD-01/installation.md) · [Update research](../../research/desktop-delivery-investigations/DT-UPD-01/updates.md) · [Reproduce the checks](../../../research/github-updates/desktop-delivery/README.md)

## Decision to test

Keep the three portable ZIPs. Offer a managed installation for players who want shortcuts, repair and easy upgrades. A managed installation records ownership and the exact files it installed. A portable folder stays player-owned even when the game can write there. Both use the same tested game payload on each platform. No mandatory launcher, new account or background service. Preserve offline play.

Today the simulator discovers releases, supports stable and preview choices, and opens the release page. Existing players need one manual move to an update-capable build. All new packaging, authenticated transfer and automated replacement described here are proposed. The [GitHub update guide](../github-updates.md#implementation-sequence-and-acceptance) owns step status and the [desktop register](../../DESKTOP-DELIVERY-PLAN.md#accepted-step-register) owns acceptance.

## What players see

| Route | First install | Later update | If recovery is needed |
| --- | --- | --- | --- |
| Portable ZIP, all three systems | Extract to a new folder and play. Keep the old copy. | Initially the browser. Later offer a verified download, reveal it and explain how to extract alongside the old copy. | Open the previous intact copy if profile-compatible. Never delete, prune or replace an unknown portable tree. |
| Windows x86_64 | Small signed, version-specific Inno Setup. Reuse the matching local ZIP or offer the exact same download. Use a per-user location, Start menu, optional desktop shortcut and optional launch. | Re-run the new Setup first. Later stage a new generation behind the same managed shortcuts. | Rerun a trusted Setup or use independent Repair. Keep old files until all managed links and launch health are verified. |
| Linux x86_64 | The ZIP includes an optional **Install for me** action. Copy to a user-owned location and register an XDG applications entry and icon. | Run the new local helper first. Later select a verified complete directory through a stable path. | From an independent recovery entry, validate and reselect the last working directory. Keep the portable download intact. |
| macOS Universal | A signed and notarized DMG presents **one folder** to drag into Applications. Keep the app, its sibling reference receipt and `legal/` together. | Replace the entire folder manually first. Consider managed replacement only after explicit enrollment, permission and filesystem checks. | Restore an intact compatible folder or reinstall from a trusted disk image. A loose app stays on manual updates. |
| Future managed formats | Flatpak, distribution packages or a store install through their own channel. | Delegate to that manager and suppress a competing write path. | Use its repair or reinstall path. Independently qualify profile location, permissions and radio input. |

Show the actual game download beside the size of the installer. Report peak free-space needs on each volume, including the partial ZIP, new directory, any temporary copies and a recovery margin. A retained old build already occupies disk. Recheck available space before extraction and activation. Never silently pay for a second full transfer after a failed patch.

### Update interaction

1. **Notice** stays in Home and Settings. Preserve opt-out, cooldown, channel, Later and Skip. Automatic checks grant no download permission. No foreground dialog during flight.
2. **Download** requires a current trusted offer for the chosen channel, platform and installation type. Show the target, release notes, exact transfer, local storage cost and publisher. Offer cancel, resume and retry. Suspend heavy work when Fly starts, including verification, extraction and patching.
3. **Ready** offers **Restart and update**, **Install when I exit**, or **Later**. A portable build gets **Show verified download** and safe manual steps. At first, every OS uses this assisted route. Offer no unattended install on an unqualified layout.
4. **Exit** uses the normal quit path. A cancelled draft or failed save cancels the pending apply. An ordinary crash, renderer restart, second quit or stale request never grants consent. Disarm the transaction on cancellation, channel change or withdrawal.
5. **Return** to a responsive Home, without resuming a flight. Identify the installed version and any recovery action. A broken network, expired trust or failed candidate leaves the working build available.

## Delivery sequence

| Milestone | Owners and work | Exit evidence |
| --- | --- | --- |
| A · Baseline and packaging, DT-09 / DT-UPD-01 | DT and WEB keep the three ZIPs, freeze canonical layouts and create private CI experiments. Start Windows with local reuse, Linux integration and Apple signing preparation in parallel. | Install, launch, repair and remove as an ordinary user. Verify byte identity, licenses, controllers, recording/replay and portable coexistence on each named host. |
| B · Trust without installation, DT-UPD-02/03 | Release and DT compare maintained TUF clients with identical disposable signed repositories. Rehearse publishing bounded descriptors and authorizing the exact GitHub assets. | Two implementations agree on the fixtures. Rotation, expiry, stale state, withdrawal, failed publication and offline signing recovery pass. No production keys in tests. |
| C · Assisted downloads, DT-UPD-04 | UI and DT add bounded streaming to a short-lived native helper outside the frame loop. The game owns the user interaction. Keep manual installation on every platform. | Resume and cancellation, free-space failures, bad package, long-offline client, localized controls and no measurable flight regression against a paired baseline. |
| D · Managed replacement, DT-UPD-05/06/07/08 | Implement one adapter at a time. Start with a disposable Linux experiment, prioritize Windows for player rollout, and qualify Apple Silicon and Intel separately. Share the journal rules and health protocol. | Every interruption has a reachable launch or repair path after reboot. Test old and new versions against the same player data. Only admit the OS, filesystem, rights and package combination that passed. |
| E · Reduced transfers, DT-UPD-09/10 | Benchmark adjacent and skipped releases, a native change, an asset change and a same-source rebuild. Compare ZIP, reconstructed ZIP and complete-tree alternatives. | Publish actual transfer, time, memory, disk and byte-equivalence results. Keep a full-download fallback. Skip patch delivery if savings do not justify the cost. |
| F · Pilot and release, DT-UPD-11/12, DT-12/13 | Rehearse an opt-in preview, withdrawal and repair. Record the final hashes and a release decision per target. | The promoted files match downloads. Rehearse a broken candidate and a failed metadata renewal. The owner accepts or defers each combination separately. |

## First reviewable changes

- [ ] **Package contracts.** Add an upload-size boundary test and produce the complete installed-file inventory from each final export. Preserve executable modes, native receipts and legal notices. Set a proposed warning at 90% of 2 GiB. Refuse any single upload at or above 2 GiB.
- [ ] **Website.** Keep existing deep links portable and distinguish explicit setup links. Test two links on one platform, unavailable types, mobile handoff, localization and blocked analytics. Keep release controls server-independent.
- [ ] **Separate CI artifacts.** Stage pilots outside the strict six-file release directory. A later schema must declare the exact optional assets per release, verify final bytes before promotion and support identical retries. Build Setup from the frozen ZIP hash before generating the manifest that hashes Setup.
- [ ] **Trust client trial.** Use small descriptors and a read-only verifier with no install permission. Validate that the legacy update URL override, cached digest and release-page response cannot authorize a download.
- [ ] **Recovery trial.** Re-run the [offline experiments](../../../research/github-updates/desktop-delivery/README.md), then repeat with a real exported game on physical targets including a Windows standard account, a Linux desktop and native M1 and Intel Macs. Record both the normal route and separately reachable Repair.

## Release stops

Test oldest supported Setup → current helper → repair → uninstall with one shared ownership record and file lock. Isolate incompatible profile migrations before candidate launch. Keep the prior working version and stop promotion on any unexpected publisher, bytes, platform, receipt, identity, profile compatibility or health result. Keep the existing manual download route while a target is deferred. Never roll the user's entire profile back with the application. A failed rollback, unowned folder, unknown lock holder or unavailable recovery path requires explicit repair. See the [test register](../../research/desktop-delivery-investigations/DT-UPD-00/validation.md#acceptance-rule) and [implementation evidence](../../research/desktop-delivery-investigations/DT-UPD-01/updates.md).
