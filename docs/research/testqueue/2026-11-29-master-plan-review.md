# Critical review of the MCP DevOps master plan

Date: **29 November 2026**. Owner: **TQ / PT1h-R11**, TQ-08-M0…M6.
Reviewed candidate: `ae770a42837b807bad6b6acff605483ee0cbd142` on
`audit/mcp-observability-master-2026-11-29`, following the
[initial audit](2026-11-29-devops-audit.md). The
[master](../../plans/mcp-devops-master.md) owns the revised sequence and gates;
this file records criticism, evidence, decisions and verification limits.

## Initial criticism, before revising the plan

The plan was too broad and its proof was uneven. It combined ownership repairs,
observability, fleet automation, throughput and hardware qualification into one
sequence. A small implementation and a long fixture list could therefore look
more complete than the actual release. The console had no visual or operator
acceptance, the deployed fleet was not inspected, and some gates were too vague
to fail decisively. A seven-day observation window did not say how much evidence
was enough, and a bounded log file did not say how much history survived.

The first challenge was to look for counterexamples rather than defend those
choices. The highest-value counterexample came from the branch's own CI: local
test success did not survive the normal logging configuration on hosted runners.
That is a correction to our earlier validation, not evidence that the CI should
be weakened. The implementation remains a candidate until the affected checks
and capability-specific gates pass.

## Method and provenance

Work was separated into successive review rounds:

1. A read-only plan adversary examined contradictions, dependencies, measurements
   and closeout criteria. An independent observability researcher compared the
   source with primary MCP, OpenTelemetry, Python, SRE and OWASP guidance.
2. A CI falsification reviewer inspected the actual hosted failures, reproduced
   the asynchronous cleanup mechanism and was then assigned bounded fixture
   repairs. The lead retained the production byte-write fix and documentation.
3. After revision, a fresh adversarial reviewer checks the integrated plan for
   remaining contradictions and evidence overclaims. Its disposition is recorded
   in the verification section below when complete.

Source findings below were checked against current repository files. A source
mechanism is not a measured production impact. External standards establish
semantics and useful methods; they do not certify this implementation. No real
fleet jobs, simulator sessions, host deployments or performance campaigns were
started for this review. The requested Code NMI/code-graph capability was not
available; source inspection used repository search and direct reads. No graph
analysis is claimed.

## Findings and changes to the plan

| ID / confidence | Criticism and counterexample | Evidence and disposition |
| --- | --- | --- |
| C01 / reproduced and hosted | Local verification changed the logging environment. Temporary directories could disappear while the asynchronous writer still owned or was about to create files. The default configuration was not adequately covered. | Hosted Linux and Windows failures below; deterministic gated-writer reproduction. Fix fixture lifetime with bounded drain after producers stop, preserve logging and assertions, and require default-configuration CI in M1/R0. |
| C02 / hosted and documented API behavior | Raw `os.write` bytes were opened in Windows text mode. LF expansion changed persisted bytes and defeated the exact-byte recovery assertion. | [Writer](../../../tools/testqueue/observability.py), existing partial-record regression and Python's `O_BINARY` documentation. Add `O_BINARY` when available; retain the assertion. Native Windows CI must verify it. |
| C03 / source-proven conflict | The master permitted indefinite quarantine, while inherited TQ-07 targets required zero old ownerless reservations and H4 closed after seven days of targets. A genuine uncertain 20-minute claim could not satisfy both. | Amend the **owning** [TQ-07 targets and H3/H4](../../plans/test-fleet-autopilot.md#3-targets), plus A3 and exit gates A/R1: 15 minutes is diagnosis/escalation, recurring uncertainty is investigation, and no time/incident target releases ownership. The fresh review caught the inherited gates missed in the first revision. |
| C04 / source-proven conflict | A new ledger was called conditional, but TQ-07-H3 required the report to use it and the earlier design/Phase C/dependency graph still required it. | H3 accepts independently reconciled receipts/observations. Clarify §4.1, Phase C, §7 and R3.5 together: C1 and C3 are separately conditional, while atomic reservation and fencing proofs remain mandatory for capacity changes regardless of storage. |
| C05 / source-proven measurement defect | [Historical fleet reporting](../../../tools/testqueue/fleet_report.py) calls a transfer under 60 seconds reuse. A 50-second cold upload is misclassified; optimizing speed changes its cohort. | Require typed transfer kind, verified source-cache identity and bytes. Track import/engine-cache state separately. Historical records without those fields remain UNKNOWN. R4 must qualify reporting before it can accept a speedup. The report implementation is not changed by this documentation revision. |
| C06 / source-proven scope limitation | [Console p95](../../../tools/testqueue/console_server.py) includes only retained completed MCP handler events. It excludes queue time from handler duration and omits unfinished/rotated calls; methods and outcomes are mixed. | Label the diagnostic cohort, sample count and retained window in R3. Define fleet latency from accepted original requests and verified outcomes, with open/censored work in the report. No end-to-end latency improvement is claimed. |
| C07 / source-proven coverage limitation | [MCP events](../../../tools/debug/mcp_server.py) start inside `_invoke`, after admission. Finish is emitted before response publication; subprocess context is not a complete propagated trace. A log cannot prove the client received a reply. | Add an observation/claim matrix to M2. Keep custom correlation separate from standard trace conformance and from durable request identity. Explicitly list unobserved lifecycle boundaries rather than imply a complete network/causal trace. |
| C08 / source-proven limit; workload impact unmeasured | A 16 MiB spool has no guaranteed time horizon; the viewer reads a smaller tail. A long call's start can rotate out. Last-event loss or process death may leave no loss marker. Global writer loss counters may span multiple log directories. | Default completeness is unknown, show known gaps when evidence exists, and measure retained history for a named workload. R1 tests separate directories, final-event loss, rotation and restart. A readable file is not writer liveness. |
| C09 / source-proven synchronous work; cost unmeasured | A daemon writer does not make instrumentation free: producers still redact, hash, serialize and lock. Some calls occur inside authority critical sections. MCP argument summarization/response parsing also runs with logging disabled, so on/off misses that cost. | R2 adds an equivalent uninstrumented control and external timing, reporting total and marginal enabled cost separately. Measure p95, p99/max and critical sections; any ownership/deadline disturbance fails independently. No unconditional “never blocks” or performance qualification. |
| C10 / source-proven trust limitation | Host/Origin checks and loopback binding do not authenticate a co-resident user/process. Pattern redaction is not guaranteed removal of paths, internal destinations or arbitrary secrets. | State the trusted-local-account/process boundary, classify fields and qualify ACL behavior per platform. Test no-Origin clients. Require explicit isolation/authentication only where the deployment needs it; no unnecessary hosted service or collector migration. |
| C11 / source-proven mechanism; runtime incidence unknown | Fleet age uses `max(0, now - observed)`, so a future timestamp can look freshly observed. Cross-process wall-clock sorting can also appear more authoritative than it is. | R3 must cover forward/backward skew and label uncertainty before trusting freshness. Keep local sequence/explicit links distinct from cross-host causal order. The source finding is open, not silently described as fixed. |
| C12 / judgment supported by missing evidence | Broad M1 prerequisites and later native qualification obscured when a first canary was allowed. A visually attractive console had no demonstrated operator benefit. | Separate exact-candidate CI, private candidate, one drained-host canary, limited use and expansion. Add waiting/lost-reply/incomplete-evidence walkthroughs against CLI/status; keep the console read-only. Missing visual/native proof remains BLOCKED or unverified. |
| C13 / source-proven proposed-rule conflict | TQ-07 §4.5/C2 treated a missing receipt after 60 seconds as proof that nothing dispatched. A delayed dispatcher could resume after expiry, or a crash could interrupt lease/receipt publication. | Expiry triggers reconciliation only. Release/re-place requires durable nonlaunch or teardown proof and stopped/fenced launch-capable actors. Add crash and delayed-dispatcher fixtures; align transfer and session expiry clauses. This corrects a planned rule, not a claim that current production uses that lease policy. |
| C14 / logical counterexample | Reporting unresolved requests alongside a completed-only p90 still lets 100 fast results hide 900 open requests; fast infrastructure termination can also look like fast checked work. | Define all eligible accepted requests as the cohort, preserve valid assertion failures as checked outcomes, and gate on lower/upper timely-result bounds using known successes, known misses and unknown follow-up. Insufficient proof is INCONCLUSIVE. R4 must reject both misleading examples. |

### Counterarguments retained

The critique does not justify replacing a small local observer with an entire
telemetry platform. JSONL and a small read-only viewer remain a reasonable first
implementation for this scope, subject to the new cost and truthfulness gates.
OpenTelemetry field semantics can guide compatibility without immediately adding
an SDK, collector or backend. Python queue/listener facilities deserve comparison
before bespoke expansion, but ordinary rotating handlers do not solve shared
multi-process serialization automatically.

Nor should the observer become a second scheduler or proof store. Requiring an
unlosable final loss marker from a best-effort logger is impossible under the same
process/storage failure that loses the event. The honest response is bounded
diagnostics and explicit uncertainty, with durable authority receipts kept
separately. Deleting logs to satisfy a watermark, expiring quarantine to satisfy
an SLO, or hiding failures with retries would defeat the original task.

## CI counterevidence and repair

Hosted checks tested synthetic merge
`1dc124d191e7c025932d9df9afec279b1c03bef5`, combining the published head above
with base `9b6f436d6d725513e27f94d2494082436d16ed0a`. The original audit baseline
was `65d2c409aaffd7dc1b17aab996c6f931f43d8f89`; there were no
`tools/testqueue` changes between that baseline and this CI base. This comparison
does not establish the state of every other subsystem.

| Hosted evidence | Result and implication |
| --- | --- |
| [Windows run 46231472827, job 141248027093](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46231472827/job/141248027093) | Queue discovery: 691 tests, 2 failures, 33 errors, 37 skipped. Setup and dependency installation passed. Cleanup errors included locked `.mcp-events.lock` and nonempty directories; failures concerned exact newline bytes and a bounded-reader fixture. Later debug/runner steps were skipped, not passed. |
| [Linux run 46231472833, job 141248027232](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46231472833/job/141248027232) | Queue discovery: 691 tests, 3 cleanup errors, 14 skipped; the preceding 139 CI-orchestration tests passed. Errors were in content-store and transfer fixtures. Later steps skipped by failure provide no success evidence. |
| Earlier local runs in the [initial audit](2026-11-29-devops-audit.md#branch-verification-and-limits) | 918 cases, 902 passed, 16 skipped, with a long-lived explicit `OPENRC_MCP_LOG_DIR`. Those are real scoped results, but that override masked the default-destination fixture-lifetime problem. They must not be presented as CI parity. |

The cleanup reproduction holds an accepted writer before append, removes the
temporary root, then releases the writer: it can recreate the removed root or
race removal. The repair makes the fixture own the writer lifetime: stop/join its
producers, drain accepted writes within a bounded timeout, verify no unfinished or
pending work, and only then delete temporary files. A historical drop/error may
make `flush()` report false even when drained, so cleanup checks pending work
rather than disguising historical loss as a new test failure. A deterministic
regression covers that distinction. No sleep, `ignore_cleanup_errors`, logging
disable or relaxed assertion is used as a substitute.

Windows receives binary descriptor mode so encoded JSONL bytes are appended
unchanged. The console fixture also canonicalizes its temporary root to match the
production reader's canonical root. A Linux symlink-alias reproduction showed the
same lexical-alias mismatch; Windows 8.3 path aliasing is a likely explanation for
the hosted fixture failure, pending native confirmation. Production traversal and
bounded-read assertions remain in place.

The audit of test fixtures also found a test calling the real `Pool.remote`
wrapper with no configured destination, which could write into ambient logs. It
now uses its own temporary configuration and bounded cleanup. This is test
isolation, not a change to the user's deployment configuration.

## Research: what the primary sources changed

Sources were consulted on 29 November 2026. The deductions are ours; they are not
claims that the source recommends this exact OpenRC architecture or thresholds.

| Primary source | Relevant principle | Consequence for this plan |
| --- | --- | --- |
| [MCP transport specification, 2025-11-25](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports) | Stdio stdout carries protocol messages; stderr is a separate diagnostic channel and may be ignored. Streamable HTTP has its own transport requirements. | Preserve stdout purity and file diagnostics. The standalone console is not an MCP HTTP endpoint; its origin checks are not a claim of MCP HTTP compliance. |
| [OpenTelemetry log data model](https://opentelemetry.io/docs/specs/otel/logs/data-model/) and [W3C Trace Context](https://www.w3.org/TR/trace-context/) | Event time and observation time differ; trace correlation has defined identifiers/context. | Document custom IDs as custom, preserve known causal links and distinguish source/observation time. Do not claim standards compliance or remote trace coverage from matching field names. |
| [OpenTelemetry performance and blocking](https://opentelemetry.io/docs/specs/otel/performance/) | Bounded memory, loss and blocking are tradeoffs; explicit flush/shutdown differs from routine application calls. | Qualify foreground producer cost and bounded shutdown separately. Preserve best-effort loss semantics instead of promising both unbounded durability and zero cost. |
| [Python 3.12 logging cookbook](https://docs.python.org/3.12/howto/logging-cookbook.html) | Standard logging does not automatically serialize several processes writing one file; queue/listener or other serialization is needed. | Keep shared-writer serialization while evaluating reusable primitives. Do not mechanically replace the spool with an unlocked rotating file handler. |
| [Python 3.12 `os.open`](https://docs.python.org/3.12/library/os.html) and [Microsoft file translation modes](https://learn.microsoft.com/en-us/cpp/c-runtime-library/file-translation-constants?view=msvc-170) | Windows binary mode is explicit; text mode translates line endings. | The hosted byte failure has an API-level explanation. Add `O_BINARY` and verify exact bytes on Windows. |
| [Google SRE: implementing SLOs](https://sre.google/workbook/implementing-slos/) | Define the user-visible indicator independently from its implementation and make the denominator explicit. | Define accepted-request outcomes and phase boundaries before report queries. A console's retained handler p95 is not an end-to-end fleet SLI. |
| [Google SRE: alerting on SLOs](https://sre.google/workbook/alerting-on-slos/) | Low traffic changes the usefulness of ratio/alert interpretations. | Keep raw counts, sample thresholds and INCONCLUSIVE outcomes. Seven quiet days do not establish reliability; synthetic evidence stays separate. |
| [Google SRE: canarying releases](https://sre.google/workbook/canarying-releases/) | A limited candidate needs a comparable control and metrics covering its actual population/time window. | Stage one drained-host capability and preserve cohort identities. Before/after numbers from different hosts, caches or periods are not a controlled speedup. |
| [OWASP logging guidance](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html) | Sensitive fields, access, storage faults and resource exhaustion need deliberate handling and verification. | Use a field policy and failure experiments; blacklist redaction alone is not a confidentiality guarantee. |
| [Python 3.12 HTTP server documentation](https://docs.python.org/3.12/library/http.server.html) | The standard server has basic security facilities and is not recommended as a production web server. | Keep the declared local trusted-user scope. Any network or untrusted multi-user deployment is a new design/qualification task, not an accidental extension. |

## Revised research order

The master is authoritative for R0–R6. The ordering deliberately permits a useful
observer release without completing all hardware or fleet automation work:

1. **R0, disprove the repair:** exact default-configuration suites and native
   Windows bytes/cleanup; reject any workaround that hides the original failure.
2. **R1–R3, disprove observer trust:** independent log directories, final-event
   loss, measured foreground cost, clock skew, incomplete history, local trust
   boundary and real operator walkthroughs. These are release gates, not an
   assertion that the current candidate already satisfies them.
3. **R4, validate the measuring instrument:** typed caches, denominators,
   eligibility clocks and censored work. Then R5 can compare a bounded native
   candidate safely. Measurements cannot use their own duration to define success.
4. **R6, observe the qualified scope:** real usage with minimum windows and
   predeclared sample/deadline rules. Missing traffic or hosts leave an explicit
   incomplete outcome. Only then consider additional capacity/ledger/hardware
   work supported by the measurements.

The proposed 1,000-call cost experiment, 2 ms/5% overhead budget, 30/100-sample
cohort floors and 21-day campaign limit are engineering starting points
for this plan. They were not measured in this review and are not prescribed by
the cited sources. Freeze or justify a calibration change before acceptance;
never adjust the rule after seeing a failure simply to obtain a pass.

## Verification of this revision

The final independent reviewer found five material defects in the first revision:
inherited age-based release gates, absence-of-receipt lease expiry, mandatory-ledger
dependencies, an incomplete logging-cost control and completed-only latency
acceptance. All five were accepted, corrected at their owning clauses and checked
again by that reviewer. The disposition closes those plan-text findings only;
it does not close runtime or operational gates.

Local verification after the final lifecycle edits used Python **3.12.14**,
`PYTHONDONTWRITEBYTECODE=1`, `TMPDIR=/tmp`, `OPENRC_MCP_LOGGING=1` and both
`OPENRC_MCP_LOG_DIR` and `OPENRC_TESTPOOL_CONFIG` unset. Thus normal per-config
log destinations were exercised; logging was not redirected to mask cleanup.

| Check on the final source candidate | Cases | Passed | Skipped | Result |
| --- | ---: | ---: | ---: | --- |
| Full queue discovery | 693 | 679 | 14 | OK, 74.025 s |
| Debug/MCP discovery | 191 | 190 | 1 | OK, 6.520 s |
| Focused private-writer and MCP fixtures | 30 | 30 | 0 | OK, 3.661 s; these overlap the full queue suite |

The two new lifecycle regressions deterministically cover an accepted blocked
write during temporary-directory cleanup and cleanup following an injected
fixture assertion failure. Producer gates are released and threads stopped before
bounded drains; original byte and behavioral assertions remain. Earlier 692-case
runs and a three-case final concurrency check were intermediate evidence and are
not added to the final suite count.

The existing document-link parser checked **447 relative links and applicable
anchors** in the changed documents before final publication; `git diff --check`
passed. No JavaScript changed in this revision. The branch's earlier checked-runner
and resource-runner results remain historical evidence, not new runs here.

Hosted Linux/Windows checks must be read on the newly published candidate; the
original failed jobs above are retained as counterevidence. A later CI result is
recorded in the pull request with its run/commit identity. Until that result is
available, Windows binary writes, canonical temporary paths and native cleanup
remain pending hosted confirmation. No visual or live-fleet gate is closed.

## Remaining limits

This revision corrects the plan and the observed CI defects. It does not claim a
complete MCP packet trace, W3C/OTel conformance, guaranteed retention time,
cross-user console isolation, qualified clock-skew handling, measured overhead,
better fleet latency, or a successful real-host rollout. C05–C11 include open
reporting/observer work; their presence in a table is not implementation.
The requested graphical console exists on the branch, but browser visual and
operator acceptance are still required. Main is not merged or deployed by this
review.
