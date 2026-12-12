# DT-UPD-01 and 04a | Second review of notices and installer handoff

**12 December 2026 · Linux x86_64 · source review, current game scripts and offline fixtures**

[Plan and release gates](../../../plans/desktop-installation/plan.md) · [Acceptance cases H01–H16](../../../plans/desktop-installation/notice-and-handoff.md#acceptance-cases) · [Reproduction commands](../../../../research/github-updates/desktop-delivery/README.md#notice-and-handoff-review)

Reviewed the [parallel installation review](adversarial-review.md) at [f0641e94](https://github.com/bultodepapas/OpenRCsimulator/commit/f0641e948650bd9c65b4e7da101ad0ae5d4b7e09) and the initial plan at [3c42d699](https://github.com/bultodepapas/OpenRCsimulator/commit/3c42d699145f96e882e65809dbeb896449ad66ca). The checked game and runner match [e6e15d37](https://github.com/bultodepapas/OpenRCsimulator/commit/e6e15d3726db167c92e6148bd1af7262a11efedd). The tests below exercise the existing game and research fixtures. The proposed interface and installer have no native acceptance yet.

## What ran

| Check | Result | Interpretation |
| --- | --- | --- |
| [Policy and local HTTP](../../../../app/tests/test_update_check.gd) | 96 checks passed | Pinned Godot 4.8.beta2.official.cafc17a19, headless, isolated data. |
| [UI and integration](../../../../app/tests/test_ui_update_notice.gd) | 46 checks passed | Same engine. No checked-runner errors. Three native-kernel warnings, GDScript reference fallback and aircraft inertia diagnostics. No native performance or visual claim. |
| [Notice diagnostic](../../../../research/github-updates/desktop-delivery/notice_baseline.gd) | Parse passed and eight expected observations reproduced | Direct completion injection, real checker and application callbacks, button signal, substituted browser and an actual Home startup against loopback. No live GitHub call. |
| [Manifest](../../../../tools/release/test_manifest.py), [publication](../../../../tools/release/test_publish.py), [Mac receipt](../../../../tools/release/test_macos_reference_receipt.py), [telemetry release gate](../../../../tools/telemetry/test_release_gate.py) | 68 tests passed together | Python 3.12.16, fixture archives and mocked publication. |
| [Site suite](../../../../site/test_downloads.cjs) and [mixed links](../../../../research/github-updates/desktop-delivery/check_links.cjs) | 15 tests passed and six dispatch outcomes reproduced | Node 24.24.0. Existing JavaScript with an in-memory DOM. |
| [Protocol comparison](../../../../research/github-updates/README.md) | 30 tests passed | Research envelope only, cryptography 50.0.0. No TUF implementation or production keys. |
| [Delivery fixtures](../../../../research/github-updates/desktop-delivery/check_delivery.py), [interruption](../../../../research/github-updates/desktop-delivery/check_cutover.py), [XDG](../../../../research/github-updates/desktop-delivery/check_xdg.py) | Nine delivery assertions, one matching [cutover transcript](../../../../research/github-updates/desktop-delivery/cutover.txt), five XDG passes and the known literal-percent exception | Linux disposable trees. Two moves left the ordinary path missing in the control. Both alternatives recovered at five injected process boundaries each. Direct GIO lookup for `100% complete` returned NULL despite validation. |

## Notice findings

The [diagnostic](../../../../research/github-updates/desktop-delivery/notice_baseline.gd) uses synthetic running version 0.5.3, A = 0.5.4, B = 0.5.5 and a 12,345-byte Linux ZIP hint. It records **current outcomes**, including defects. Reverse defective expectations in product regressions. The Home model here is `AppRoot._update_info`. No screenshot is inferred from its contents.

| Stimulus | Observed outcome and source | Required change |
| --- | --- | --- |
| A has no ZIP | [Settings policy](../../../../app/app_state/update_check.gd#L166-L211) says `no_package`. The [button](../../../../app/ui/update_notice.gd#L32-L91) is enabled and asks to open the release page. | H01. State the actual browser action and why a package is unavailable. |
| A gains the exact ZIP | Status becomes available with the new size. The Home model still has an empty package and zero size. [Announcement deduplication](../../../../app/app_state/update_checker.gd#L212-L222) compares only tags. | H01. Recompute details on every result. Deduplicate attention only. |
| Reuse A's cache with Windows platform and a different source | Second checker reports available with the Linux ZIP. [Cache scope](../../../../app/app_state/update_check.gd#L237-L254) checks build and channel. This is an injected shared-cache case. | H03. Scope by source, build, channel and platform. Keep transient request IDs separate. |
| Defer A, then offer B, then return only A | Status returns to A. Home model retains B. The [Later handler](../../../../app/app_root.gd#L3755-L3779) ignores A before clearing B. | H02. Replace or clear previous state before applying dismissal. |
| Duplicate ZIP name | [Package policy](../../../../app/app_state/update_check.gd#L363-L393) correctly drops the ambiguous platform. | H01. Keep this refusal in every view and installer adapter. |
| A followed by HTTP 403 | Available and `last_status = http 403` coexist. [Settings](../../../../app/ui/settings_screen.gd#L1983-L2014) prioritizes the version text. | H03. Preserve history and disclose the failed refresh together. |
| Switch to preview with no matching ETag, inject 304 | [Completion](../../../../app/app_state/update_checker.gd#L164-L190) records success and reports Current. This tests an invalid response, with no claim GitHub sent one. | H03. Require an actual conditional request and matching valid cache. |

### Locked preference reproduction

The eighth case tests the [independent opt-out finding](adversarial-review.md#discovery-and-package-admission). In a disposable profile, save `check_updates=false` and confirm it reads back. Hold the real [preferences lock](../../../../app/app_state/preferences_file.gd#L87-L111), start the interactive app scene with a missing cache, override discovery to a loopback server and make no manual request. The [fallback](../../../../app/app_state/preferences.gd#L96-L104) gave the running app a read-only view with checks enabled. The server received **one automatic request**. After unlock the saved preference still read false. This establishes a local development reproduction. A released build with a second process must still be tested. Require zero automatic requests under contention before closing H03.

## Installer and publication boundaries

- **Independent controls.** Replayed the newly added [review controls](../../../../research/github-updates/desktop-delivery/check_review.py) and website review mode. Output matched the [review transcript](../../../../research/github-updates/desktop-delivery/review-observations.txt). Retained those checks when adding the separate installer-selector cases.
- **Legacy website.** [Current script](../../../../site/downloads.js#L5-L58) treats `download=windows&kind=setup` as portable when both links exist. It navigated to the ZIP. Using `install=windows` alone produced no automatic navigation with both links or just a ZIP. Adding `download` back reproduced the wrong route. Old scripts still need direct, distinct manual anchors. The new selector is a proposal.
- **Windows packaging.** The [release inspector](../../../../tools/telemetry/release_gate.py#L41-L54) expects an embedded pack trailer at EOF. The [synthetic probe](../../../../research/github-updates/desktop-delivery/check_pck_tail.py) read the control and rejected the same bytes plus a suffix with `missing embedded Godot pack`. This tests trailer sensitivity only. Test real signed outputs against [configured release CI](../../../../.github/workflows/ci.yml#L1240-L1251), runtime launch, receipts and replay before claiming game code signing.
- **Promotion.** [Publisher](../../../../tools/release/publish.py#L123-L151) selects latest on stable creation before public readback. [Metadata checks](../../../../tools/release/publish.py#L69-L82) require a published release. [Workflow serialization](../../../../.github/workflows/ci.yml#L1408-L1414) is per ref. Add staged verification and cross-tag ordering as a shared prerequisite. Never silently weaken exact-asset checks.
- **Owner and data.** [Install research](installation.md#portable-and-installed-copies-can-coexist) identifies shared player data. An independent Repair entry and a compatible profile strategy are required for a manual managed replacement too. A pinned offline Setup cannot consume a final signed-channel manifest that has yet to be generated.

## Source review and adversarial corrections

These are source observations and design decisions. They were not exercised on real desktop installations.

| Challenge | Evidence | Decision |
| --- | --- | --- |
| Can a controller reach the alert? | [Existing test](../../../../app/tests/test_ui_update_notice.gd#L80-L105) seeds focus. [Home](../../../../app/ui/home.gd#L2448-L2461) hides on withdrawal and explicitly chooses Fly or Next after dismissal. | H04–H06. Test real entry, [launch fallback](../../../../app/ui/home.gd#L2243-L2247), panel collision, language changes, consent and [suspended trial](../../../../app/app_root.gd#L4076-L4083). |
| Can Skip survive an unwritable profile? | [Hide](../../../../app/app_state/update_checker.gd#L128-L130) does not propagate save errors. [Preference update](../../../../app/app_root.gd#L3700-L3710) sets channel before automatic mode. | Report session-only suppression on failure. Apply combined preference changes as one operation. |
| Is a clean quit enough? | [Quit](../../../../app/app_root.gd#L5280-L5335), [deferred editor guards](../../../../app/app_root.gd#L5415-L5442) and [statistics](../../../../app/app_root.gd#L5663-L5705) can diverge. [Creator](../../../../app/ui/workshop.gd#L2785-L2795) closes on confirmed discard before subsequent decisions. | H13. Bind one request to one accepted generation. Defer install-on-exit and test cancellation after Creator discard. |
| Can a command-line token carry health? | [User arguments](../../../../app/app_root.gd#L686-L690) can select flight. [Fallback](../../../../app/app_state/renderer_guard.gd#L120-L132) builds fresh arguments. [Preference restart](../../../../app/app_state/renderer_preference.gd#L232-L237) carries user arguments. [Presentation reads](../../../../app/ui/startup.gd#L105-L115) precede Home. | H14. Protect profile access early and use a single-use handoff with bounded renderer succession. |
| Does fresh Setup need the whole automatic updater? | [ZIP pinning](installation.md#windows--a-small-online-and-offline-setup) can bind a single known package. Installed ownership and profile protection remain separate. | Allow fresh-only qualification with refusal fixtures. Require full old/new interoperability before replacement. Keep feed trust separate from signed offline admission. |

**Unrun here.** No real release upload or public readback, downloaded full game archive, OS signing, reboot, managed installer, native UI, radio, display scaling, accessibility or performance qualification. H01–H16 and the prior [T cases](../DT-UPD-00/validation.md#acceptance-rule) remain acceptance work.
