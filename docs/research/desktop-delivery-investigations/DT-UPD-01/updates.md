# DT-UPD-01 | How an installed OpenRC build can update safely

**12 December 2026 · research and fixture evidence only**

[Work plan](../../../plans/desktop-installation/plan.md) · [Update contracts](../../../plans/github-updates.md) · [Installation study](installation.md) · [Offline experiments](../../../../research/github-updates/desktop-delivery/README.md)

## What was recovered

The [branch register](../../../../BRANCH-REVIEW.md#L88) identifies the old [research/github-updates-20261117 tip](https://github.com/bultodepapas/OpenRCsimulator/commit/048e85ede5b660db3a3a905c90db082b9a418e0b). Its branch name was absent from the 77 heads listed before this work. Against [reviewed main e6e15d3](https://github.com/bultodepapas/OpenRCsimulator/tree/e6e15d3726db167c92e6148bd1af7262a11efedd), the [historical comparison](https://github.com/bultodepapas/OpenRCsimulator/compare/e6e15d3726db167c92e6148bd1af7262a11efedd...048e85ede5b660db3a3a905c90db082b9a418e0b) reports two commits ahead, 874 behind and 19 touched paths. Git divergence alone would overstate the missing work.

All ten [investigation files](../DT-UPD-00/README.md) and all five [protocol model files](../../../../research/github-updates/README.md) have matching blob IDs on the two snapshots. The other four files are the desktop delivery plan, updater guide, documentation map and research index. [a7de9b3](https://github.com/bultodepapas/OpenRCsimulator/commit/a7de9b35676d891bc2034cc344b910d9e1ef9c61) brought in this material and [f2760ee](https://github.com/bultodepapas/OpenRCsimulator/commit/f2760ee7913c8ecc8d7cd0c05a7c8de8be5063cd) revised the guide. Preserve current documentation. Use the [27-project study](../DT-UPD-00/game-update-survey.md), [trust and delta experiments](../DT-UPD-00/reuse-spikes.md) and [T01–T82 register](../DT-UPD-00/validation.md#acceptance-rule) as prior work. No merge from the historical branch is needed.

## Current integration points

| Path on the reviewed commit | Observation | Engineering implication |
| --- | --- | --- |
| [Discovery policy](../../../../app/app_state/update_check.gd#L130-L156) and [package matching](../../../../app/app_state/update_check.gd#L363-L388) | Selects the highest eligible release from one page and checks exact ZIP naming. A newer eligible release may lack this platform. | Preserve **No package**. Pin a target by channel, platform, architecture, metadata version and digest. Do not fall through to an older build or the largest numeric tag. |
| [Source override](../../../../app/app_root.gd#L3673-L3683) and [present action](../../../../app/app_root.gd#L3781-L3787) | An HTTP(S) source override is possible. Download invokes the browser. | Keep development URLs, cache, browser links, API size and API digest out of installation authority. A production verifier needs a fixed bootstrap root, its own origin policy and a verified descriptor. |
| [Checker](../../../../app/app_state/update_checker.gd#L134-L188) and [notice](../../../../app/ui/update_notice.gd) | Small request tied to the session and Home. | Preserve discovery as a hint. Use streaming I/O in a separate process for transfers. Keep update traffic out of the simulation tick and frame callbacks. |
| [Quit](../../../../app/app_root.gd#L5280-L5310), [exit transaction](../../../../app/app_root.gd#L5367-L5396) and [statistics and cancellation](../../../../app/app_root.gd#L5663-L5705) | Workshop guards, flight traces, statistics and shutdown run through several asynchronous paths. | Arm a specific apply request only after saves and consent succeed. Require the corresponding normal process exit. Never infer consent from process disappearance. |
| [Renderer switch](../../../../app/app_root.gd#L2299-L2315) and [recovery](../../../../app/app_state/renderer_guard.gd#L120-L134) | Intentional restarts can occur before normal use. | Carry one bounded update transaction across a recognized restart. A renderer switch alone cannot mark the update healthy or authorize a fresh apply. |
| [Publication](../../../../tools/release/publish.py#L123-L147) and [Pages publisher](../../../../site/publish.py#L39-L65) | The release verifies an exact file set. The site clones the current branch and replaces `assets/`. | Keep game ZIPs in Releases. Use a separate, proposed top-level `updates/` namespace on Pages. Serialize both writers, retry from the latest head and preserve root history. No production feed was created. |

## Candidate architecture and alternatives

Use one logical update service with a short-lived native helper. Keep UI and save guards in OpenRC. Share metadata validation, target choice, bounded transfer, package admission, transaction state and recovery policy. Isolate process identities, filesystem activation, shortcuts and signature checks in three OS adapters. The default game launch remains a direct launch. An on-demand Repair entry and its trusted helper must remain independently reachable outside any directory being replaced.

The first shared feature is **verified download with manual installation**. This is useful for portable, read-only and newly supported targets and provides a fallback after a managed adapter fails. Only promote one managed combination after its full installation and recovery rehearsal. A small, signed, per-version Setup can pin an exact archive offline before a changing update feed exists. Old offline setup programs cannot guarantee immediate withdrawals.

| Candidate | Why test it | Evidence needed before adoption |
| --- | --- | --- |
| Minimal native helper with C++ OS integration | Fits the native project and direct launch. Keep trust implementation in a maintained library. | Qualify process ownership, journal persistence, manageable dependencies, code signing and safe helper self-replacement. Require a newer bootstrap if a helper cannot validate the next protocol. |
| [Velopack C/C++](https://docs.velopack.io/getting-started/cpp) | Maintained updater and packaging alternative across desktop platforms. | Its entry hook is intended to run very early and may exit or restart. Demonstrate this with the pinned Godot executable, direct launch without a permanent stub, complete receipts and pre-Home recovery. A normal GDExtension callback cannot be assumed early enough. |
| [Sparkle](https://github.com/sparkle-project/Sparkle/blob/2.10.1/Autoupdate/SUPlainInstaller.m#L235-L326) on Mac | Mature app replacement and platform integration. | Bundle replacement alone omits OpenRC's sibling receipt. [Package updates](https://sparkle-project.org/documentation/package-updates/) can carry the folder but require authorization and sacrifice delta updates and key-rotation fallback. Test this trade against full-folder replacement. |
| Native package manager | Low maintenance where an install channel already has a signed update owner. | Keep exactly one owner. Flatpak, store, system packages and unknown portable layouts must never be silently enrolled in direct filesystem replacement. |

### Authenticate a small offer before fetching a large game

1. Ship a reviewed trust root with the first capable build. Compare [python-tuf](https://theupdateframework.readthedocs.io/en/latest/api/tuf.ngclient.updater.html) as reference against [tough 0.24.1](https://docs.rs/tough/latest/tough/struct.RepositoryLoader.html) and [sigstore-tuf 0.18.0](https://docs.rs/sigstore-tuf/latest/sigstore_tuf/client/struct.Updater.html) in a disposable repository. These are investigation candidates. Pin source, dependencies, toolchain and binaries before a decision. Keep the Rust option isolated in a helper if it wins. No new game runtime dependency has been selected.
2. Exercise [TUF](https://theupdateframework.github.io/specification/latest/) root rotation, snapshot consistency, target authorization, timestamp renewal and minimum accepted versions. Store trusted state separately from player data and application generations. Use a lock shared by installations using that store. Require explicit recovery for a damaged previously established trust state. The default temporary store in `tough` and ignored invalid cached root chains in `sigstore-tuf` require product-level tests across restarts. Check the [conformance suite](https://theupdateframework.github.io/tuf-conformance/) against the actual chosen version.
3. Use TUF targets for small channel descriptors. Trial a 64 KiB per-descriptor cap. `sigstore-tuf` buffers a target in memory, so avoid passing a gigabyte ZIP through that method. Consume the authenticated target to verified completion before parsing. Require a closed schema, distinct subscription and artifact channels, repository, immutable release ID, tag, source SHA, platform, architecture, layout, minimum helper and OS, file count and expanded limits, exact approved ZIP and release-manifest URLs, lengths and SHA-256 values. Bind any patch to its exact base and result.
4. Keep root and targets signing separate from online freshness automation. Compare [TUF on CI](https://github.com/theupdateframework/tuf-on-ci) with a minimal maintained publisher. Rehearse key backup, missed renewal, lost key, retained historical roots, corrupt cache and a client absent across rotations. Publish downloaded-byte-verified assets first, versioned metadata and descriptors next, channel timestamp last. Recheck from a fresh client through Pages caches. [GitHub Pages limits](https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits) reinforce keeping bulk payloads on Releases.
5. Refresh authorization before apply and check it again following exit guards. A channel change, expiry or signed withdrawal invalidates the pending operation. If freshness cannot be established, defer installation and allow play. Publish corrective metadata with increasing versions. A safe recovery to the previously accepted local generation does not lower trust metadata versions.

### Transfer and package admission

Use a bounded read buffer, write to a private partial file keyed by target digest and length, and rehash existing bytes on resume. Request an identity representation. A transport such as [libcurl](https://curl.se/libcurl/c/CURLOPT_RESUME_FROM_LARGE.html) supplies a resume offset. The client must validate [HTTP range semantics](https://www.rfc-editor.org/rfc/rfc9110.html#section-14.2). Handle [GitHub redirects](https://docs.github.com/en/rest/releases/assets#get-a-release-asset) with bounded HTTPS redirects, a reviewed host policy and fresh canonical requests after expiry. Do not log expiring redirect credentials or forward authorization to other origins.

| Response | Required behavior |
| --- | --- |
| 206 | Append only for the requested offset, correct total and consistent range and body length. Abort on gaps, excess bytes or truncation. |
| 200 after requesting a range | Restart into an empty file, never append a second copy. Respect the player's transfer budget. |
| 416 | If local length equals target length, rehash the entire file. Otherwise restart with bounded retry. |
| Failure, throttling or sleep | Retain only a known valid partial state. Respect retry limits and server delays, allow cancel and manual fallback. |

Verify exact signed length and digest of the complete ZIP and bound manifest. Check their mutual identity and extract into fresh, private storage. Bound streamed totals, entry count and paths. Reject ambiguous names, parent traversal, device entries, unexpected links and redirection. Verify the entire deployed inventory, permissions, native package receipts and platform signatures. Reject skipped files. Activation is a separate action after successful verification.

### Commit and recover

One product owner must maintain the installation inventory across Setup, helper upgrades, repair and removal. Serialize all four operations with the same install lock. Inno's original uninstall log cannot be presumed to cover later helper generations. Rehearse Setup A → helper B → repair → uninstall with a user-created file beside the game. Require removal of owned generations and links, retention of the foreign file and preservation of player data.

Use the [existing transaction model](../DT-UPD-00/design.md#5-apply-durable-recovery-and-platform-layout). Store a durable journal containing the install identity, previous and candidate identities, selected channel, target digest, state, activation method and recovery entry. Protect both installation and profile access. Confirm process handles and creation identities independently of the supplied PID or path. Re-read disk state after interruption. Recovery must be safe to repeat.

| Target | Prototype and verification |
| --- | --- |
| Windows | [MoveFileExW](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-movefileexw) cannot replace an existing destination directory. Keep immutable version directories, update each managed shortcut separately and retain the old directory. Test pinned, manually copied and stale links, locked DLLs, restart, Repair and uninstaller ownership. [Inno's order](https://jrsoftware.org/inno-setup/documentation/topic_installorder.htm) processes deletion before file installation and runs `[Run]` after rollback coverage ends. Do not delete the only working copy or rely on a post-install launch to undo failure. |
| Linux | Prefer versioned sibling directories and replacement of a temporary symlink at `current` where native paths resolve correctly. Compare [RENAME_EXCHANGE](https://man7.org/linux/man-pages/man2/rename.2.html) on supported local mounts. Flush files and [parent directories](https://man7.org/linux/man-pages/man2/fsync.2.html). Exercise XDG launch, renderer restart, controller access, noexec, removable and read-only environments. Unsupported layouts stay assisted. |
| macOS | On a writable managed volume that reports support, test [RENAME_SWAP](https://keith.github.io/xcode-man-pages/rename.2.html) on the whole outer folder and a sibling stage. Preserve quarantine and verify signatures, receipt and replay. Relaunch by exact application URL with [running-app substitution disabled](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/allowsrunningapplicationsubstitution) to avoid accepting an already-running portable copy. Recheck Dock aliases and Finder behavior after swap. |

Keep staging private and prevent publication of executable entry points before verification. Before the first candidate launch, check data compatibility. Use a disposable copy or a reversible, owner-approved migration when newer code could irreversibly change a profile before health is known. An older portable binary may ignore new locks. Prevent conflicting writes, including any uncoordinated writer, or defer the upgrade. A backup cannot authorize overwriting newer user activity.

A matching process must report the expected build, receipt, installation identity and fresh transaction challenge after a rendered Home accepts input. Include a bounded, intentional graphics restart. A launch error or missing acknowledgement keeps the previous copy available. Never force termination during save, automatically retry a crash loop or overwrite newer player data. If the previous reader or writer is incompatible, present explicit repair or a separately qualified read-only route. Settings, radio calibration, Workshop data, statistics, recordings, external assets and trace recovery belong to their existing owners.

## Linux interruption experiment

[Source](../../../../research/github-updates/desktop-delivery/check_cutover.py) · [One expected transcript](../../../../research/github-updates/desktop-delivery/cutover.txt) · [Commands](../../../../research/github-updates/desktop-delivery/README.md#linux-interruption-experiment)

On Debian 13, Linux 6.18.64, glibc 2.41 and Python 3.12.16, a forked child exited abruptly at five boundaries. A parent independently inspected the visible tree and simulated recovery twice. The test used four tiny synthetic files per generation, a separate profile sentinel, a prepared marker and a synthetic health marker. Ten complete repetitions on ext4 and ten on tmpfs all matched the recorded transcript.

| Interruption | Normal path after interruption | After two recovery calls |
| --- | --- | --- |
| Control, after moving the old folder away and before moving the new one in | **Missing**, even with both generations intact | No automatic recovery attempted in this control |
| Before either tested switch, after preparation or immediately before activation | A | A |
| Immediately after the switch or just before acknowledgement | B | A |
| After writing and flushing the synthetic acknowledgement | B | B |

Both the pointer and exchange strategies preserved complete generations and the profile sentinel in all 200 tested switch cases. The two-move control exposed the gap in all 20 repetitions. The 30 pre-existing offline envelope tests also passed with `cryptography==50.0.0`. These results support a native experiment. They do not qualify power-loss durability, real game launch, a real health handshake, any other OS, live downloads or TUF. None of the 82 product cases is closed by these fixtures.

## Reducing the next download

Start with full archives. Benchmark [HDiffPatch](https://github.com/sisong/HDiffPatch), [Butler/Wharf](https://github.com/itchio/wharf), [librsync](https://github.com/librsync/librsync) and [hsynz](https://github.com/sisong/hsynz). The last option can test a per-target sync index against skipped versions without prebuilding every pair. Check range support and request counts on the real release host before choosing it. A patch may save bandwidth but cannot bypass the full-package size ceiling.

Use v0.5.0 → v0.5.3 and v0.3.3 → v0.5.3 for adjacent published and skipped-version examples. Add same-source repeats and isolated code, scenery, engine and native-library changes. Test the common case where the original ZIP was deleted. Never fetch a previous full game just to qualify for a patch.

Record OS, filesystem, source and target hashes, basis availability, actual transferred bytes including indexes, request count, retry traffic, elapsed time, CPU, peak memory, disk peak and verification time. Compare to a full download on the same host. Rebuild the exact ZIP or prove equality against an authenticated complete file inventory. Reject patch chains, mutated bases and omitted files. Obtain permission before a larger retry. No delta size or speedup is claimed here.

## Next acceptance evidence

Use [T01–T26](../DT-UPD-00/validation.md#trust-feed-and-selection) for trust, transfer and extraction, [T27–T51](../DT-UPD-00/validation.md#commit-recovery-and-restart) for exit, activation and profile compatibility, [T52–T62](../DT-UPD-00/validation.md#release-operations-and-efficiency) for release operations and [T63–T82](../DT-UPD-00/validation.md#survey-derived-qualification-cases) for later review cases. Record exact candidate, environment, expected and observed results, evidence location, blocking defect and decision. Repeat device and downloaded-package checks for every claimed target.
