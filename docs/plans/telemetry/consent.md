# Consent, transparency and player control

This guide covers the launch choice, Settings controls, notice text and consent acceptance. The [data contract](data-contract.md) owns schema and notice compatibility; the [qualification plan](../telemetry.md#completion-plan-telem-1626) owns remaining rollout gates.

## Product decision

An eligible launch asks once per notice. A decline silences future notices too. Enable applies to this process. On later launches, use Settings → Interface to share again. Either choice keeps the simulator fully usable. Only **Enable telemetry and continue** or turning on **Share technical telemetry** in Settings grants consent. Before admission there are no telemetry-specific probes, observations, queued bytes, DNS lookups or requests.

The choice appears over Home after the intro fades and held skip inputs are released. Both buttons arm after 600 ms with nothing pressed. Initial focus is on the text. Enter there leaves the choice unanswered. Escape or the selected controller’s Back declines. Quitting the application without answering grants nothing and can leave the choice unset. [Startup handoff](../../../app/ui/startup.gd) · [AppRoot](../../../app/app_root.gd)

## Current client copy

TELEM-29 uses notice `2026-12-27-hw` for [hardware and graphics detail](data-contract.md#hardware-detail-in-schema-4), pilot milestones, language categories and a receiver-side country estimate. A previous Enable requires a fresh decision. A saved decline still applies. The [notice screen](../../../app/ui/telemetry_screen.gd) supplies the English text. `%s` in the launch disclosure is the configured operator.

**Help improve OpenRC Simulator**

**We recommend sharing technical telemetry for this launch.**

> If you enable telemetry, we send the simulator language and a broad system language category to help prioritize translations. At session start, the receiver may estimate your country from your IP address using a local database. It does not save your IP, contact a location service or collect your city or precise location.
>
> If you choose Enable, we will send performance summaries such as FPS and frame-time ranges, computer type, CPU series, core and thread ranges, GPU type, series and selected model names, RAM and video memory ranges or memory type, OS family, version group and architecture, graphics renderer and API, common window sizes, window mode, display and 3D resolution ranges, refresh rate range, scaling, detail, shadows and anti-aliasing, VSync/frame-rate cap, whether graphics settings are customized, and the built-in aircraft and activities you use. We also send the broad input method, activity duration and outcome, whether the flight physics ran on the fast native engine or the slower fallback, supported takeoff/landing and model-aircraft crash counts, and fixed categories of software errors. Model-aircraft crash counts are not application crash dumps. We use these reports to find slow configurations and improve the simulator.
>
> For your first runway start with a built-in fixed-wing aircraft, we report when the model is ready and whether you chose it on Home. We report the elapsed time from enabling telemetry to takeoff in broad ranges. We report whether that flight reaches 30 seconds and 2 minutes in the air, whether you land (including a touch-and-go) and whether you take off again with the same model. For the first model crash, we report the phase (on the ground, early in flight or later) and whether you reset or return Home.
>
> We do not send your name, email, account, device serial number, custom aircraft names, saved flight history, control inputs, files, screenshots or raw logs. A temporary random session code groups reports. It is not saved on this device and a new code is created at launch; the receiving service retains it for at most 48 hours after receipt. Our receiving service processes your IP to receive the connection, but the analytics database does not store it. Hardware and session data can still be distinctive, so we do not promise complete anonymity.
>
> Reports go to the receiving service operated by %s. Only reviewed summaries may be published on GitHub. You can inspect the data and turn telemetry off at any time in Settings → Interface. The simulator works the same with telemetry off.

**Continue without telemetry** and **Enable telemetry and continue** stay fixed side by side at equal width. The title, recommendation, text and links **See exactly what we send** and **Privacy notice** scroll.

**Privacy notice** adds the following text and fills the final line with the operator, contact and receiving origin.

> Pending data stays only in memory, for at most ten minutes. The session code changes at least every four hours and at the UTC day boundary. Raw reports, temporary codes and duplicate-check keys expire within 48 hours of receipt. Summary tables without codes expire within 180 days. Reviewed public summaries on GitHub can remain indefinitely. Any temporary IP-based abuse protection is kept only in memory, for at most 15 minutes. Telemetry is separate from update checks, which you can turn off on the same Settings page.
>
> Operator: %s · Contact: %s · Receiving service: %s

The Spanish title is **Ayúdanos a mejorar OpenRC Simulator**. The recommendation is **Recomendamos compartir telemetría técnica durante esta ejecución.** The choices are **Continuar sin telemetría** and **Activar la telemetría y continuar**. **Ver exactamente lo que enviamos** and **Aviso de privacidad** are also available in **Ajustes → Interfaz**. [Full Spanish copy](../../../app/i18n/es.po)

## Languages

The client offers telemetry in English and Spanish only. Review the revised TELEM-27 and TELEM-28 text in both languages before shipping. Seven translated languages (`de`, `fr`, `it`, `pt_BR`, `ru`, `ja`, `zh_Hans`) keep telemetry off. The English source for their Settings message is “Telemetry is off: it is not offered in this language yet. Switch to English or Spanish to choose.” A fluent reviewer must check a new translation, both choices and the exported layout at 1920×1080 and large text. Add one locale to `REVIEWED_NOTICE_LOCALES` per reviewed change with layout/input evidence and a fail-closed check. [Admission policy](../../../app/telemetry/telemetry_policy.gd)

## Settings → Interface

**Share technical telemetry**, below Updates, takes effect immediately. Settings reports the state and, when on, the accepted batch count for this process. Unavailable builds, unreviewed languages and service suspension disable the switch. Home shows “Telemetry is on · Settings → Interface” or “Telemetry is off · Settings → Interface” only for `on` or `off` and yields to other messages. [Settings controls and status](../../../app/ui/settings_screen.gd)

**See exactly what we send** shows unexpired sealed batches byte for byte, then numbered unsealed events with a placeholder batch ID. Pilot milestones appear as observed. Windows and activity slices appear when they close. Error counters enter at sealing, one bounded event per category that fits. The preview is empty before admission and refreshes on send, discard or expiry. Off clears pending data. A separate clear-pending action and sanitized copy/export remain deferred. [Client preview](../../../app/telemetry/telemetry_service.gd)

The client saves `disabled` after a decline or `seen` after Enable in `user://telemetry_consent.cfg`, without a restorable backup. It treats older `ask` and `enabled` values as `seen`. If revocation fails to remove or replace the file, the process immediately drops its observations, and the surviving file cannot authorize another launch of this client. Earlier shipped binaries retain their original behavior. Settings shows the save error. [Consent store](../../../app/telemetry/telemetry_consent_store.gd) · [Service and restart checks](../../../app/tests/test_telemetry_service.gd)

The participation rule changed relative to earlier packages. Returning players must opt in through Settings to contribute again. Record the exact build when comparing consenting observations across releases.

> Could not save the telemetry choice (error %d). It applies to this session; check it again after restarting.

## State machine (as implemented)

Policy checks the release and route, process suspension, language and current choice. Only a deliberate action in this launch grants collection. Unknown facts fail closed. The [build and launch rules](architecture.md#implemented-modules) specify eligible clean, tagged Home exports, allowed launcher/renderer arguments, technical exclusions and the debug-only loopback qualification route.

| Condition or action | Effective state and result |
| --- | --- |
| Ineligible build or route, including local force-off | `unavailable`. No telemetry service, consent-file read, probe or request. |
| An unexpired active request returns 401, 403 or 410 | `off / suspended`. Purge pending data. Keep the saved choice. Enable is refused until restart. |
| Unreviewed language | `off / locale`. Purge pending data and retain the choice. Returning to a reviewed language resumes a current grant with a fresh session. |
| Missing choice or changed notice after Enable | `ask`. Ask once over ready Home. |
| Previously enabled for the same notice | `off / seen`. No automatic prompt. |
| Unreadable, foreign or newer consent file | `off / unreadable`. No automatic prompt. Enable in Settings can replace the file. |
| Explicit Enable or re-enable in the current process | `on`. Start a fresh generation and memory-only session. Collect only new observations. |
| Decline or switch off | `off / declined`. Advance the generation, silently cancel the request, purge queued bytes, windows, activity and session code, clear coalesced event counters, then save. Late callbacks cannot restore data. A saved decline survives notice updates without another prompt. |

The hourly transport budget and accepted-batch count survive switching off and on within the process; they do not restore observations.

## Meaning of privacy promises

Temporary session codes link raw observations, and hardware combinations can be distinctive. Telemetry has no persistent player, account, installation or device identifier. Declining sends nothing. Turning off sends no final or deletion ping and cannot recall delivered bytes. The operator cannot look reports up by player. Explain automatic expiry and give the operator contact. **Check for updates automatically** is independent. Flight logs, statistics and diagnostics remain local features.

A batch’s notice version is the client’s assertion. The dated ICO guidance informs the design. Before activation, the operator must review actual distribution, recipients, choices concerning children, regional requirements and whether local consent evidence suffices. Review material changes to scope or recipients. Keep stable identifiers out of consent evidence and never use IP geolocation to weaken the choice. [Privacy research and ICO consent rationale](../../research/telemetry/TELEM-00/privacy.md#p10)

The simulator sends just the two language categories in the `session_started` audience fields. The preview shows these outgoing fields. The receiving service can use a local country database at session start to estimate the country from the connection IP. This estimate is absent from the outgoing payload. The client never requests device location. The receiver makes no third-party location request and records no city or coordinates. A VPN or proxy can affect the estimate.

The network host sees the connection IP. The [receiver](../../../services/telemetry/openrc_telemetry/ingress.py) omits IP and user agent from telemetry records and logs fixed categories without request bodies. The [abuse limiter](../../../services/telemetry/openrc_telemetry/limits.py) holds a keyed hash (HMAC) of the address in memory. The receiver checks the 15-minute rotation deadline during requests and on an independent timer while idle. Deployment evidence must cover timer operation, upstream connection logs, backups, restores and other readable copies. Name deployed hosting/proxy practices in the notice and change an incompatible provider before enablement. [Retention contract](data-contract.md#retention-and-aggregation-lifetimes) · [Operator drill](delivery.md#retention-and-logging-feasibility)

## Manual diagnostics and crash reporting

TELEM-25 is pending. A local export must show the exact approved build/context fields and user-selected aggregate diagnostics. Exclude `session_id`, `batch_id`, `seq`, raw batches/events, paths, custom names and logs. The player decides whether to attach and submit. Never embed the report in a URL or auto-submit. Show this warning before opening GitHub. [Manual report design](delivery.md#manual-github-path)

> This report is optional. A GitHub issue identifies your GitHub account. In a public repository, the issue and attachments may be readable by anyone. Review and remove anything you do not want to share.

Crash SDKs and memory dumps require their own design and notice.

## Accessibility and acceptance

The [1920×1080 app checks](../../../app/tests/test_telemetry_app.gd) cover arming, focus, Escape, Settings and preview content. The [responsive checks](../../../app/tests/test_ui_modal_responsive.gd) exercise consent and notice at 100% and 200% in nine languages, including 960×540. [Catalog and glyph checks](../../../app/tests/test_ui_language.gd) · [Historical Windows export review](../../research/telemetry/TELEM-02/README.md#exported-release-build)

The released Linux v0.5.3 package displayed the English and Spanish choices in a 1280×720 Home window. The English notice stayed unanswered. Declining in Spanish saved the choice and a new process opened Home with telemetry off. The [dated package receipt](../../research/telemetry/TELEM-AUDIT-2026-12-12/linux-v0.5.3-consent.json) records elapsed observation times, network calls and the software renderer.

Qualify Windows, Linux and macOS packages from one tag. Review both English and Spanish choices, notice and preview with large text, keyboard, controller, supported radio and screen reader. Check 1920×1080 first, higher resolutions next, then 1280×720. Use native display pixels on Apple Silicon Retina. Exercise fresh, declined, enabled, revoked, restarted, stale-notice and unreviewed-language states. Test off-state traffic on the ordinary shipped route and enabled/fault cases with the isolated qualification build. [Network acceptance matrix](verification.md#network-acceptance-matrix)
