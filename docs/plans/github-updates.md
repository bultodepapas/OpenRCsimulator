# GitHub-only game updates

**Scope:** current release discovery and the remaining **DT-UPD-00…12** download/install work under [desktop delivery](../DESKTOP-DELIVERY-PLAN.md) (DT-08/08a/09/12/13). [The roadmap](../../ROADMAP.md) owns project priority.

**Implemented:** DT-UPD-04a notices, channel selection and manual checks. **Proposed:** authenticated download, installation and recovery. GitHub remains the distributor for direct downloads. That route needs no storefront, player account, paid backend, permanent launcher or mandatory update. The proposed [Steam edition](desktop-installation/steam.md) delegates delivery to Steam and bypasses this GitHub checker and installer.

## Current discovery and notice

[Policy/cache](../../app/app_state/update_check.gd), [request lifecycle](../../app/app_state/update_checker.gd), [Home card](../../app/ui/update_notice.gd) and [application integration](../../app/app_root.gd) define delivered behavior:

- Exported builds request one page of **30 releases**. Development runs need an explicit update source. Exact Windows/Linux x86_64 and macOS universal ZIP names are selected; ambiguous duplicate names are rejected. GitHub size/digest fields are observations, not downloaded-byte verification or publisher authentication.
- An unset subscription follows the running build: prereleases use preview, other builds use stable. Settings can explicitly select either channel. Only newer eligible versions are offered; switching channels does not install a downgrade.
- Automatic checks default on, with a one-day cache. Settings **Check now** has a **30 s cooldown** and works with automatic checking off. One checker serves the session; there is no daily timer for a session left open longer than a day.
- Home does not take focus. **Download opens the release page in the browser**; Later dismisses the card for this session, including rebuilt Home, and Skip persists by tag. Settings distinguishes Not checked, Current, Available, No package and Failed; a valid cached offer can survive a later request failure. Unsupported architectures can report No package, not a separate implemented Unsupported state.
- Cache format 2 binds results to build/channel. Older builds can discard the saved channel and return to following their build. Check now from paused flight can perform its small request. Development Settings reports Unavailable when no source is configured.

The request is deliberately unthreaded, with bounded JSON and a processed-frame timeout, to preserve responsive startup and quit. Reassess transport separately before downloading large packages.

**Reproduced discovery risk.** The [locked settings probe](../research/desktop-delivery-investigations/DT-UPD-01/notice-handoff.md#locked-preference-reproduction) received one automatic loopback request on a saved opt-out. The [fallback](../../app/app_state/preferences.gd#L96-L102) returns defaults. Repeat with an opted-out exported profile and a due cache. Until a preference is resolved, the proposed policy suppresses automatic update traffic. This is a separate fix from download support.

## Installation handoff

The [combined installation and update plan](desktop-installation/plan.md) defines the player choices, installation ownership and delivery order. The [notice and installer contract](desktop-installation/notice-and-handoff.md) defines player actions, ownership precedence and tests H01–H16. The [second review](../research/desktop-delivery-investigations/DT-UPD-01/notice-handoff.md) reproduces gaps in the delivered notice. The [December study](../research/desktop-delivery-investigations/DT-UPD-01/updates.md) reconciles the previous research branch, maps the quit path and compares recovery strategies. Its [Linux process interruption experiment](../research/desktop-delivery-investigations/DT-UPD-01/updates.md#linux-interruption-experiment) leaves native acceptance open. The [independent review](../research/desktop-delivery-investigations/DT-UPD-01/adversarial-review.md) adds counterexamples and required tests to that study.

- Keep discovery hints separate from installation authority. The [source override](../../app/app_root.gd#L3673-L3683), API digest and browser URL must never direct a privileged or unattended write. Re-resolve an offer through the qualified trust client and require an explicit download choice.
- Treat a portable copy as player-owned. Use assisted download until the player chooses a managed location with independent repair. Delegate external package formats to their own update manager.
- For managed direct installs, share transfer, package verification and health rules. Require separate replacement and recovery proof per OS, filesystem, privilege level and layout. Keep the first update-capable release manually installable.

## Recommendation

Keep complete ZIPs on GitHub Releases and authenticated descriptors/trust metadata on existing GitHub Pages. Prefer maintained **TUF**, conditional on native integration, durable trust-state and maintenance proof; the custom envelope remains a comparison. A bundled, short-lived helper applies updates after graceful game exit. DT-UPD-01 chooses its implementation.

Complete-package replacement is the correctness baseline. Compare HDiffPatch and Butler/Wharf only against real artifacts: archive deltas must recreate the exact ZIP; file deltas need an authenticated complete-tree inventory and full-install equivalence. Retain full-package fallback and avoid a new patch algorithm.

Every managed replacement requires per-platform recovery proof, including an installer rerun. An interruption between two directory moves can leave the ordinary launch path missing and make in-game repair unreachable. Qualify independently reachable recovery and an OS-specific commit strategy, or change packaging to immutable generations. Until then, pursue **assisted verified download**, clearly identified as manual installation.

## Authoritative supporting documents

[DT-UPD-00](../research/desktop-delivery-investigations/DT-UPD-00/README.md) is a **dated audit of `2a3cf04`**, not today's discovery implementation. Its [options](../research/desktop-delivery-investigations/DT-UPD-00/options.md), [protocol](../research/desktop-delivery-investigations/DT-UPD-00/design.md), [acceptance matrix](../research/desktop-delivery-investigations/DT-UPD-00/validation.md) and [primary sources](../research/desktop-delivery-investigations/DT-UPD-00/sources.md) retain alternatives and failure cases.

The [27-repository follow-up](../research/desktop-delivery-investigations/DT-UPD-00/game-update-survey.md), [115-file pinned ledger](../research/desktop-delivery-investigations/DT-UPD-00/survey-evidence.json), [four reuse spikes](../research/desktop-delivery-investigations/DT-UPD-00/reuse-spikes.md) and [player-help draft](../research/desktop-delivery-investigations/DT-UPD-00/player-help-draft.md) support the proposed design. Its **82 product acceptance cases were unrun**; the [30 offline envelope checks](../../research/github-updates/README.md) are comparison evidence, not TUF or product qualification.

## Player experience

The proposed downloader needs a manually installed bootstrap build; older clients cannot gain it from a new release asset alone.

| Stage | Required behavior for the proposed downloader |
| --- | --- |
| Offer and download | Home and Settings share one expandable offer. Label the current browser action **View release on GitHub**. Add verified transfers only after trust qualification. Quote size and space first. Support pause, cancel and retry. Suspend heavy work before Fly. |
| Channel preferences | Retain the build-following default, explicit Stable/Preview choices, manual check after opt-out and cooldown. Checking or changing channels never grants transfer consent. |
| Ready to apply | Offer Restart and update or Later on qualified managed installations. Defer install on exit. Require a one-use quit authorization. Any discard, cancellation or save failure invalidates it even after a successful retry. Never force restart or replace during flight. |
| Freshness | Refresh trust before apply. After exit guards, compare with the latest durable trust state under a shared lock immediately before activation. A newer incomplete view blocks the operation. Offline/expired metadata leaves the candidate ready for later and the installed game playable; still-valid metadata cannot promise instant withdrawal. |
| Recovery or fallback | Keep the previous complete install until health/retention checks pass. Unwritable or unqualified installations get verified download, folder access and instructions without automatic elevation. |
| Larger fallback | If a delta fails, disclose the full-package transfer size and obtain the player's consent. Explain failure and recovery without reporting success. |

Use existing localization, keyboard/gamepad/mouse navigation and the [display policy](../../AGENTS.md#display-resolution-priorities). Updater rollout requires no telemetry service. Network failure must leave play available with a canonical GitHub link and no account prompt.

## Required product properties

- **Coherent release:** executable, PCK, native libraries, manifests and Mac sibling receipts agree. Verify authenticated metadata, signed length/SHA-256, constrained extraction and the complete stage before execution.
- **Player-data preservation:** preserve the entire user-data directory and external files, including calibration, settings, Creator/Workshop content, skins, recordings and recovery. Test old readers and writers against newer data and concurrent installs; binary rollback must not restore an old whole profile over newer activity.
- **Durable transaction:** use real filesystem identity, an owner-checked lock and durable journal; PID/path strings alone are insufficient. Retain a complete previous generation and separately reachable recovery through interruption/reboot.
- **Bounded cost and independence:** measure CPU, memory, disk, retry and delta costs. Keep offline launch independent of the feed and complete packages available for bootstrap, repair, skipped releases, offline transfer and unsupported bases. Any permanent startup stub conflicts with the proposed direct-launch constraint and requires an explicit decision.

## Owned paths and integration boundaries

| Owner | Boundary |
| --- | --- |
| UI / DT | Existing notice, Settings and localization; preserve cache, opt-out, channel and offline behavior when extending discovery. |
| App lifecycle | [Root](../../app/app_root.gd), [startup](../../app/ui/startup.gd) and [renderer recovery](../../app/app_state/renderer_guard.gd) own exit guards, launch routing and intentional restarts. |
| DT helper | `tools/updater/` is proposed, not an existing implementation. Coordinate [Linux](linux-support-distribution.md) and [Apple](apple-silicon-performance.md) qualification. |
| Release / WEB | [Release tools](../../tools/release/README.md) own the six-file set: three ZIPs, `release-manifest.json`, `linux-abi.json`, `SHA256SUMS`. Change schemas/consumers together before adding assets. A proposed `updates/` namespace needs serialized [site publication](../../site/README.md#preview-and-maintain) preserving the whole site and root history. |
| NK / FL / data owners | [Package admission](../../app/app_state/native_package.gd) and [replay identity](../FLIGHT-LOGGING.md) must cover layout/PCK changes. Each data owner retains migration authority; no generic updater conversion. |

## Implementation sequence and acceptance

Only 00 and 04a below have delivered scope. IDs track ownership. Follow the [cross-track execution order](desktop-installation/plan.md#delivery-sequence). The DT-UPD-08 profile and health gate precedes every replacement in 05–07. Complete the full-download rollout before considering 09/10.

| ID | Work and required proof |
| --- | --- |
| **DT-UPD-00** | Research complete within the dated scope above; no native updater acceptance. |
| **DT-UPD-01** | Compare a minimal helper, pinned Velopack no-stub, Mac Sparkle and optional per-user Windows installer. Freeze legacy ownership, licenses/dependencies and recovery topology. A real export must launch directly, update with receipts intact and recover after interruption. |
| **DT-UPD-02** | Choose native/publisher libraries and the descriptor format; qualify maintained TUF against the envelope comparison: native/reference interoperability, verified EOF, durable latest-root/high-water storage, corrupt-cache rejection, role rotation, offline key backup and renewal/recovery. |
| **DT-UPD-03** | After trust selection, verify exact public assets and publish immutable/versioned metadata before channel timestamp promotion. Prove reversed tag completion, interrupted promotion and site retries preserve Latest, channel order, metadata and root history. |
| **DT-UPD-04a** | Discovery/notice implemented. The [original result](https://github.com/bultodepapas/OpenRCsimulator/blob/5a1891d771a49037d3d3dae4923daf50611e294b/docs/plans/github-updates.md#implementation-sequence-and-acceptance) records 96 policy checks, 46 notice checks and seven consumer tests. The [notice rerun](../research/desktop-delivery-investigations/DT-UPD-01/notice-handoff.md) confirms the existing suites and identifies new defects. Corrections, dropdown, native and 1080p acceptance remain open. |
| **DT-UPD-04** | Build bounded streaming/resume, cancellation, rate-limit/offline handling and localized accessible download UI on the qualified trust/publication contract. |
| **DT-UPD-05** | Windows adapter with one owner for Setup, repair, helper and removal. Test replaced shortcuts, locked DLLs, local rights, interrupted uninstall and reboot. |
| **DT-UPD-06** | Linux adapter with physical paths pinned for the full process lifetime, executable modes, native sidecars, local filesystem and launch-path fault/reboot matrix. |
| **DT-UPD-07** | Native Mac adapter: universal app plus receipts, quarantine/translocation, permissions, restart and failure matrix. |
| **DT-UPD-08** | Require admission before profile access, qualified restart succession and fresh proof of responsive Home with package and data service health. Interrupt recovery itself. This blocks activation in 05–07. |
| **DT-UPD-09** | After full-package rollout, benchmark HDiffPatch/Butler-Wharf with librsync baseline and conditional chunk comparison. Cover adjacent, skipped, code, asset, native, engine and same-source repeat exports. Record actual bases, transfer, CPU, time, RAM, disk and exact identity. |
| **DT-UPD-10** | Only after the full-package path and measurements pass, adopt a winning optional delta: exact base, bounded patcher, no long chains, full fallback and unchanged package/replay identity. |
| **DT-UPD-11** | Rehearse downloaded bootstrap and end-to-end native update, rollback, withdrawal, stale channel, lost key and paused rollout. |
| **DT-UPD-12** | Admit qualified OS/filesystem/layout combinations with opt-in testers before stable rollout; publish exact acceptance and recovery limits. |

## Rollout, operation and stop conditions

Treat public visibility, Latest, website links and signed channel metadata as separate publication steps. Promote the last three only after public assets pass downloaded-byte verification. Publish immutable targets/versioned metadata before `timestamp.json`; retain root history and test concurrent retries. Withdrawal is authenticated policy, not rewritten archives. Metadata ordering and game-version downgrade policy are separate.

[Trust-role lifetimes](../research/desktop-delivery-investigations/DT-UPD-00/reuse-spikes.md#spike-a--standard-trust-on-static-github-hosting) remain hypotheses. Online timestamp renewal cannot renew expired offline-signed targets. Lapsed trust disables installation, not play. Document bootstrap recovery across key rotation.

Stop promotion on signature, target-byte, receipt, data-compatibility or recovery failure. Preserve the failed candidate and previous working build; an older release is not permission to undo player-data changes.

## Revisit conditions

Prefer a maintained framework when DT-UPD-01 proves the constraints with lower maintenance. Record concrete native/persistence/maintenance blockers before replacing the preferred TUF approach. Consider AppImageUpdate only after Linux adopts AppImage, and PCK/content partitioning only with composite build/replay identity and measured benefit.
