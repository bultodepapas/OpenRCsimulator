# Telemetry verification and release gates

Use this matrix for package, network, hardware and operations qualification. The [current evidence register](../telemetry.md#implemented-work-and-evidence-limits) distinguishes the implemented checks from open acceptance. The [offline](../../research/telemetry/TELEM-00/verification.md) and [client/receiver receipts](../../research/telemetry/TELEM-02/README.md) identify the original runs.
The [follow-up evidence](../../research/telemetry/TELEM-00-R1/verification.md) records added generative/publication checks and their independent review.
Record the exact package, operator configuration and environment for each result; the [activation and release checklist](../telemetry.md#activation-and-release-checklist) owns remaining acceptance.

## Test layers

| Layer | Cases | Required proof |
| --- | --- | --- |
| Contract | Closed nested objects, bounds, enum values, exact string endings, UTF-8, duplicate keys, depth, NaN/Infinity, schema/notice versions | Run the shared fixtures against the Python reference, GDScript/client and actual ingress; retain evidence for each layer |
| Consent | Pending/declined/unknown; current grant; no re-prompt after saved denial; changed notice; save failure; corrupt/future files; unreviewed locale with a saved grant | No telemetry-specific probe, queue, request, DNS or SDK auto-init before admission; an unreviewed locale cannot silently reactivate the grant |
| Lifecycle | Disable while collecting/in flight/retrying; re-enable; old callback; old attempt within same generation; restart; day/four-hour rotation with queued or in-flight bytes | No resurrection; fresh active epoch, old sealed bytes expire at their original ten-minute deadline; atomically saved denial or honest persistence error |
| Measurement | Known frame tape; 10+50 ms; histogram bounds; 29,999,999/30,000,000 microsecond normal completion; early/context/size closure; 60,000,000 hard bound; observed zero versus unavailable; foreground >5-second stall and known resume; warmup/pause/context | Correct units, completion, weighting and coverage. Zero observed draws may qualify; missing/reset draw coverage cannot. Real >5-second freezes are censored, not called resume or complete freeze coverage |
| Hardware | Windows/Linux/macOS release APIs, Intel Core/Xeon/Arc distinction, unknown values, software renderer, Apple unified memory | Correct category or unknown; no raw string fallback |
| Activity | Accepted vs rejected starts, same aircraft reset, custom source, all vehicle routes, pause/replay/restore, unsupported classifier | Only new accepted observations; no local-history UUID/time/hash leakage |
| Transport | TLS failure, off-host/307 redirect, silent peer, partial response, 4 KiB response cap, 32 KiB request cap, 408/429/5xx, permanent 4xx | One bounded asynchronous unthreaded request; no shutdown blocking |
| Backpressure | Queue bytes/count/TTL, fixed request-anchored hourly budget and reset boundary, disable/re-enable without resetting budget, long Retry-After, five-retry limit, offline recovery | Drop/expire with bounded resources; report boundary-burst allowance and do not claim a rolling-hour cap; game remains usable |
| Ingress | Duplicate/ambiguous commit, conflicting body, concurrent batches, event-sequence overlap, invalid multi-event batch, DB full/unavailable | Durable all-or-nothing 202 with exact idempotency |
| Privacy operations | Log canaries, all retention surfaces, raw access denied to publisher, backup restore | Actual provider/configuration evidence, not serializer-only assertions |
| Reporting | Closed receipt day, mixed days/builds, 19/20 threshold, repeated windows, small-cell totals, partial/missing days, weighted FPS | No false unique-user/whole-population claim; conservative publication gate |
| GitHub | Permission/rate/schedule failures, timeout after create, duplicate concurrent runs, malicious Markdown, untrusted PR | One report identity, least privileges, no raw data/token exposure |
| Publication history | Changed title/body digest, author, status or audience; missing review receipt; incomplete/zero/multiple reconciliation matches | Frozen approved title/body and author; unknown outcome never becomes blind create; no formal anonymity claim |
| Accessibility | Every offered locale, reviewed notice, glyphs, focus, controller back/accept and held input, screen reader, scale and contrast, large fonts | Equal usable choices and persistent effective state; unreviewed locales remain off |

## Offline prototype reproduction

From the repository root, in a Python 3.12 virtual environment:

~~~bash
python3 -m venv .venv-telemetry
.venv-telemetry/bin/python -m pip install -r research/telemetry/requirements.txt
.venv-telemetry/bin/python research/telemetry/generate_contracts.py --check
.venv-telemetry/bin/python research/telemetry/generate_examples.py --check
.venv-telemetry/bin/python -m unittest discover -s research/telemetry -p 'test_*.py' -v
~~~

On Windows, use the corresponding Scripts/python.exe in the created environment. These commands do not read hardware, player data or credentials, and perform no telemetry/GitHub networking. Dependency installation is a separate package download.

The [isolated telemetry CI job](../../../.github/workflows/telemetry-contracts.yml) runs both generator checks and the focused unittest suite in a fresh Python 3.12 environment with pinned dependencies. Its hosted result must be observed on the integrated revision. The prototype does not implement persistent consent, HTTP sockets, secure random lifecycle rotation by time/day, threaded races, actual database transactions or weekly scheduling. IngressModel is in-memory; “202” in that model proves state-machine expectations only, not production durability. Unit tests cannot qualify a consent window or an exported game.

The follow-up adds Hypothesis 6.170.15 with bounded deterministic generated examples and a 120-example, up-to-50-step consent state machine. It checks independently stated observable invariants, without sockets or a player dataset. Public review receipts and discovery completeness are trusted inputs to the sequential publication model, not authenticated services. Deliberate faults are applied only to disposable copies to verify that the new tests can detect selected regressions. See the [starter](../../../research/telemetry/README.md) for the scope.

The [validation laboratory](validation-lab.md) specifies later Toxiproxy/mitmproxy/Schemathesis, error-canary, visibility, PresentMon/MangoHud/Perfetto and paired-hardware experiments. Those tools are research selections; their compatibility and experiment results remain pending. The [publication protocol](publication-protocol.md) owns the detailed provider-recovery and whole-history review cases.

<a id="focused-godot-integration-tests-to-add"></a>

## Godot integration coverage

Use the repository's [checked runner](../../tools/shared.md#one-godot-script) and shared-host admission when applicable. Read app/tests/AGENTS.md before adding runtime tests. Do not run the full physics/graphics suites for a docs-only prototype.

Use the [implemented fixtures](../telemetry.md#implementation-telem-0211) and the [original results](../../research/telemetry/TELEM-02/README.md) to find which of these cases need additional coverage.

- **Release and route admission.** Exported/dev/debug/direct/headless classification, local forced-off, current notice.
- **Consent storage.** Atomic write, disk full, protected/newer file, damaged primary, stale grant backup, deny persistence error.
- **Projection.** All published catalog IDs, custom data/paths, classifier unavailable, no historical store access.
- **Frame timing.** Monotonic intervals, histogram edges, completion just below/at 30 seconds, context/size boundaries and the 60-second bound; known zero vs unavailable draws; genuine >5-second freeze vs known resume; no physics/input mutation and bounded allocations.
- **Queue limits and identity.** Byte/count/age caps, unknown consent purge, generation and per-attempt token fences, midnight/four-hour active-token rotation with old sealed bytes expiring at their original TTL, and fixed budget carry-over on disable/re-enable.
- **Sender.** Injected local transport outcomes and silent-peer cancellation without worker join.
- **Player interface.** Equal actions, generic Continue/Escape/back/held input cannot grant, preview without pre-grant telemetry probes, saved state and offline/suspended copy; all offered locales either have a reviewed notice/layout or remain off.

Use local synthetic fixtures. Test collector ports and processes need explicit ownership and cleanup. No production endpoint or real telemetry is needed for these checks.

## Network acceptance matrix

Use an isolated test profile. For cases 1–2, exercise the ordinary shipped-route release build with off-state network observation and no production submission. For cases 3–10, use an exported non-shipped qualification build with an isolated local test origin and synthetic payload fixtures; do not redirect a production-origin build to a different host. Keep normal TLS verification, with a disposable test-only CA when needed. These checks do not authorize a production endpoint.

1. Ordinary shipped-route fresh launch with no decision for 60 seconds: zero telemetry DNS/TCP/TLS requests. Disable the independent update checker or identify its requests separately.
2. Ordinary shipped-route decline, fly, switch aircraft, exit and restart: zero telemetry; no implicit enabling after update.
3. Accept: first payload matches the current notice/schema; no pre-acceptance events/history.
4. Disable during a delayed request; re-enable: old response cannot queue or acknowledge new-generation data.
5. Sender retry timeout followed by a late response: per-attempt identity protects the new attempt.
6. Offline 15 minutes, then reconnect: expired memory data cannot be replayed.
7. 429 with Retry-After longer than TTL: drop at expiry; do not shorten server delay.
8. Redirect to another origin, bad TLS or invalid large response: no payload forwarded; bounded failure.
9. Close the game while the peer accepts and never responds: exit completes without telemetry wait/join.
10. Any installed SDK or native crash extension: disabled-state packet capture proves it cannot bypass the gate.

No-network assertions concern telemetry. Current-main local renderer detection, auto-graphics reports/calibration and gameplay statistics may still operate for their independent game features; do not disable them or mislabel those local operations as remote telemetry. Check that raw graphics reports, calibration keys/files and local logs never enter the automatic payload.

## Target-hardware performance campaign

Priority: **1920×1080 first**, then 1440p/4K, then 720p fallback, except Apple Silicon on Retina (2×) displays uses the native physical-panel target under the [Apple plan](../apple-silicon-performance.md). Record output, drawable and internal 3D pixels separately. Compare the same clean exported build, renderer, effective settings, aircraft/field, warmup, input tape and power/thermal conditions; control the independent graphics calibration state. Collect at least five alternating off/on runs after an initial cold-run record and report variation rather than a single favorable number.

Replay, capture, benchmarking and automation stay off in the ordinary shipped build. For this campaign use an explicitly invoked, non-shipped qualification build with the same production observer, projector, serialization and lifecycle, explicit tester admission, approved replay/input fixtures and a compiled isolated local test origin only. It must contain no production origin or real player data. Host timings and coarse hardware context are controlled QA observations, not synthetic measurements. Record source/build and behavior equivalence to the shipped adapter; prove the on case actually generates and serializes observations. Separately test the ordinary shipped route for off-state safety and consent/network behavior.

Required fleet: modest Windows integrated GPU, Windows discrete GPU, Linux integrated/discrete, Apple Silicon native path and Intel macOS if still supported. A software renderer or this container does not qualify those targets.

Include focus and occlusion as independent states where possible, preserve unknown coverage, and verify the metric definition and clock domain before comparing external profilers. A matched benchmark must retain build/context identity, all run outcomes and variation. Pooled voluntary telemetry is supporting evidence, not a substitute for the controlled off/on campaign.

Proposed budgets to verify:

| Resource | Acceptance target |
| --- | --- |
| Off state | No telemetry samples, queue, periodic work, network or SDK worker |
| Per-frame observer | Fixed counters, no per-frame dictionary/JSON/disk allocation; p95 added CPU <0.10 ms |
| Main-thread batch sealing | p95 <0.5 ms, measured at actual maximum accepted event size |
| Owned client memory | <2 MiB including 256 KiB queue and temporary buffers |
| Network | ≤256 KiB body bytes and ≤90 attempts per fixed 3,600-second window starting with the first counted request, including retries and across disable/re-enable; a rolling hour can cross two windows |
| Gameplay | No statistically credible >1% median frame-cadence degradation in paired runs; if baseline noise exceeds this, extend measurement/report inconclusive |
| Shutdown/disable | No wait for network; pending memory released immediately, stale callbacks harmless |

Budgets are unmeasured design gates. A small unit-test runtime is not evidence that Godot observers meet them. Physics results/checkpoints must remain equivalent because the adapter observes detached state and never changes a solver callback.

## Readiness checklist

v0.3.0 enabled telemetry before the package and volunteer gates closed. The [completion plan](../telemetry.md#completion-plan-telem-1626) tracks the remaining qualification for the deployed path. Record the exact package, endpoint, operator and notice, reviewed locale/layout and local consent evidence, packet and performance results, payload/log/backup retention, operational owner and spending cap, private publication permissions, and volunteer observations. Give failed or inconclusive gates their observed status.
