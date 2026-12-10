# GOD TEST audit remediation and delivery plan

Owner: performance tooling, with the debug bridge, UI/settings, audio, graphics and
desktop-delivery owners. Proposed 7 December 2026. The
[10 December follow-up](../research/god-test/2026-12-10-developer-diagnostics.md)
implements selected GOD-AUD-01 checks and [offline diagnostics](god-test-diagnostics.md).
End-to-end admission, recovery and hardware qualification remain open.

The [GOD TEST implementation plan](god-test.md) remains the authority for GOD-01–13
and scenic/crash acceptance. This specification follows the GOD-12-R3 audit;
runtime corrections and qualification remain with the applicable GOD-12-R2a–g,
GOD-13-R2, GOD-02/03/05/09 and owning debug/UI/audio work. The
local IDs **GOD-AUD-01–08** below identify reviewable work packages, not completed
milestones or a new project track. The [roadmap](../../ROADMAP.md) owns cross-project
priority; the order here is the dependency order within this work.

## Evidence and objective

The [6 December audit](../research/god-test/2026-12-06-code-audit.md) records
GDT-01–15. The [7 December deeper audit](../research/god-test/2026-12-07-deep-code-audit.md)
adds GDT-16–29. Both inspect source
`1c7bcdd9189acf895a98c269478e1ab80282eddd`. Machine-readable findings live with their
dated evidence: [initial backlog](../research/god-test/2026-12-06-evidence/backlog.json)
and [deeper findings](../research/god-test/2026-12-07-evidence/findings.json).

The immediate objective is trustworthy automated work: a successful result must
cover the requested cases, a stop must stop subsequent work, a launched process
must retain an owner, and an agent action must report the state actually reached.
Then add the [functional expansion](god-test-expansion.md) and its
[64-case catalog](god-test-scenario-catalog.json), using existing product and tool
capabilities through a consistent contract.

The portable baseline contains 343 passing existing tests and seven retained
research reproducers. Their defect expectations document the current source; they
are not passing acceptance tests for a repair. See the
[verification receipt](../research/god-test/2026-12-07-evidence/verification.json).
Source-only settings/UI findings still require executable fixtures and appropriate
runtime checks.

## Delivery rules

- Keep each patch small enough to review independently. Convert the relevant
  counterexample into a focused regression in its owning suite; retain a valid
  control and an expected-failure control.
- Use one shared validator for a shared contract. Preserve diagnostic detail while
  making standalone, suite, comparison, recovery and tour admission consistent.
- Keep requested, effective, persisted and independently reloaded state distinct.
  A signal, saved draft or changed screen stack is not proof of completed behavior.
- Preserve current benchmark isolation, silent Master default and source identity.
  Functional relaunch/reuse needs a separately admitted owned profile, including
  verified macOS isolation; a `--profile` path alone is insufficient there.
- Preserve fixed 240 Hz float64 simulation and the existing vehicle-family gates.
  Render, audio and automation convenience must not alter physics or silently
  substitute reference/native backends or a different aircraft.
- Keep portable correctness, live rendered behavior, native audio, target-hardware
  performance and physical-device acceptance as separate evidence levels.
- Introduce no executable command examples for unimplemented options. The
  [tool README](../../tools/godtest/README.md) owns current commands; proposed
  profiles and scenarios are design inputs until implemented and documented.

## Work packages

| Package | Purpose | Findings / existing owner | Dependency |
|---|---|---|---|
| GOD-AUD-01 | Consistent result and evidence admission | GDT-01/02/03/06/09/10/18/20; GOD-05/09, GOD-12-R2f/g | First; individual validators can land separately. |
| GOD-AUD-02 | Process ownership, cancellation and frozen inputs | GDT-04/05/07/08/16/17/19; GOD-03, GOD-13-R2 | Start alongside 01; share its validators for recovery. |
| GOD-AUD-03 | Honest UI actions and continuous log observation | GDT-21/22/23; debug bridge and client owners | Independent fixes; required before agent-driven functional packs. |
| GOD-AUD-04 | Settings persistence and owned renderer restart | GDT-24/25/26/29; UI, graphics and delivery owners | 02/03 for end-to-end restart scenarios. |
| GOD-AUD-05 | Versioned functional profiles and typed scenario steps | Expansion catalog; GOD-02/07/08 | 01–03 admission and lifecycle foundations. |
| GOD-AUD-06 | Audio/display observation and offline analysis | GDT-27/28; audio/graphics owners | Local checker fixes independent; integration needs 05. |
| GOD-AUD-07 | Clear planning, CLI overrides and useful diagnostics | GDT-11/12/13/14/15; GOD-02/05/07/09 | Preserve 01's shared meaning and 05's resolved configuration. |
| GOD-AUD-08 | Target-runtime qualification and completion gates | All affected repairs; GOD-12-R2e, GOD-13 | Selected fixes ready; each claim needs its own evidence. |

### GOD-AUD-01 — Result admission

Start with the ordinary-suite roster check (GDT-18), then fixed-wing identity
(GDT-20). They have narrow counterexamples and already-stricter related consumers.
Extract a common contract instead of copying another reducer's assumptions.

Validate every planned slot against its actual attempt: count, order, scenario and
resolved manifest, source/build identity, unique artifact path and completion.
Legitimate repeated scenarios retain distinct planned occurrence/attempt IDs.
Missing evidence may remain inspectable as partial data, but cannot become a
complete successful suite because an index says `complete=true`.

Follow with phase-state validation, cycle coverage and clock reconciliation
(GDT-02/03/06/09). Validate each phase instance and terminal record; aggregate
counts must not substitute for a missing cycle. Reject contradictory required
identities without demanding flight-only receipts during startup-only scenarios.
Comparison must require compatible nonempty provenance fields (GDT-01).

Make report regeneration transactional (GDT-10): validate input, produce temporary
outputs, then publish a consistent set or an explicit invalid-result receipt. An
older successful report must never be presented as the result of a failed current
regeneration. Define how consumers identify generation and input hashes.

**Acceptance:** The same valid fixture has compatible conclusions through each
applicable consumer. Missing, duplicated, reordered, truncated, contradictory and
malformed evidence fails with stable issue codes and the affected field/phase.
Useful partial evidence survives. Repeated regeneration is deterministic, and a
failed regeneration cannot leave an apparently current successful output.

### GOD-AUD-02 — Owned execution and recovery

Fix cancellation propagation (GDT-17) and receipt-publication ownership (GDT-16)
as separate first patches. Keep a cleanup guard from successful spawn until a
durable ownership handoff. Preserve interruption through launcher, runner and suite
after cleanup; no later case starts after cancellation. Retain original failure
and cleanup failure separately. Do not infer engine death from a wrapper exit.

Validate the snapshot receipt's own structure and digests before comparing its
files (GDT-19). Then close runtime directory-membership omissions (GDT-08). These
checks address inconsistent or incomplete inputs; editable hashes are not an
authentication boundary against coherent malicious rewriting.

Finish ordinary resume, partial-suite reporting and finalizer fault handling
(GDT-04/05/07). Resume requires matching identities and retained ownership. Preserve
the ordered attempt ledger, including failed or cancelled attempts, and derive
remaining work from the admitted plan. An uncertain process/session is an explicit
state to reconcile before relaunch, not an assumed clean slate.

**Acceptance:** Inject failure or interruption at every post-spawn publication
boundary. Test a real supported-platform process tree separately from Python
mocks. Require no subsequent case after cancellation, exit 130 for the CLI's
cancellation contract, truthful cleanup status, explicit partial reports and a
refusal before launch for invalid snapshot receipts. Cover failure of evidence
writing itself without allowing it to erase the original execution outcome.

### GOD-AUD-03 — Agent action and observation contracts

Repair bounded log observation first (GDT-23): keep one continuous script interval,
page to a fixed end cursor, and treat missing/evicted required records as incomplete.
Limits on rendered diagnostics must not silently limit error detection. Keep error
attribution to individual steps separate from the script-level failure verdict.

An `open` command must inspect the requested target's postcondition (GDT-21).
If only Pause opened before a Home-only target was refused, return that actual
state and a precise refusal. A screen transition must not masquerade as success
for a different screen. Await readiness with a bounded deadline where needed.

Player-equivalent `choose`, range and other control operations must respect
control/item availability before modifying state or emitting signals (GDT-22).
Discovery should expose available actions, per-item reasons and current screen
context. If low-level forcing is retained, give it an explicit separate contract.

**Acceptance:** Test clean and error-bearing log intervals around page boundaries,
between actions and through ring eviction. Verify unsupported screen requests,
partial side effects, disabled controls/items and enabled controls. Require zero
selection signals and no draft/preview mutation after a refused action. Validate
reserved transport keys and invalid zero/negative budgets in the adapter without
claiming those secondary observations were live product failures.

### GOD-AUD-04 — Settings and restart integrity

Preserve a reviewed set of continuing engine options and Home-safe user flags
when changing renderer (GDT-24). Replace conflicting renderer flags correctly;
continue excluding technical direct-flight routes. Treat a renderer switch as a
parent/child lifecycle with a retained handle, new readiness and effective
driver/profile readbacks. Reusing the parent's PID or settings is insufficient.

On supported exported persistent routes, distinguish a failed save/readback from
intentional session-only operation (GDT-25). Keep a retryable error or obtain an
explicit session-only choice before leaving the current process. Retain editor,
private-profile and unsupported-platform semantics.

Separate effective GPU recommendations from pending persistence (GDT-26). A retry
on the same object must either publish successfully or report failure; equality
with in-memory state cannot establish disk success. Reconcile language/update
error indicators after a successful shared-file save (GDT-29), without clearing
unrelated telemetry or other independent-store errors.

**Acceptance:** Use disposable stores and controlled service stubs for failure,
same-object retry and cross-writer UI recovery. Independently reload persisted
data. Then verify owned restart, a separate later launch and cleanup on applicable
platforms. Decide shared-profile writer and manual window-geometry rollback
semantics before extending concurrent reuse; the audit's observations do not
choose those product contracts automatically.

### GOD-AUD-05 — Functional campaign framework

Implement the profile composition, typed steps and evidence model specified in
the [expansion plan](god-test-expansion.md). Start with a small smoke path: open
Settings, change one reversible value, observe its live effect, Revert, then change,
Keep, reopen and independently relaunch using the same verified owned profile.
Do not make all 64 scenarios a prerequisite for the first useful release.

Provide curated goal/target/budget presets and a resolved preview with rejected
combinations and reasons. Preserve explicit zero/false/off, reject unknown fields,
and record the origin of each effective override. Steps need stable IDs, typed
preconditions, bounded waits, postconditions and required evidence. Cleanup and
state restoration are part of each scenario result.

The proposed catalog contains Settings (9), Display (12), Audio (15), UI (5),
Environment (5), Camera (4), Lifecycle (6) and Workflow (8) cases. Add a small
representative slice, then expand only after its evidence adapter is reliable.
Physical weather uses Home and a new flight; paused lighting/sky is a different
route. Camera discovery and execution require family-specific capability checks.

**Acceptance:** A developer and an AI agent can resolve and execute the same
supported plan, receive the same structured verdict and reproduce a failure with
retained inputs. Unsupported required capability is visible and blocks the
declared coverage; optional exclusions have reasons. Rerun creates a new attempt
and never overwrites evidence used by a prior verdict.

### GOD-AUD-06 — Audio and display evidence

First repair native-driver/peak admission (GDT-27) and remove implicit engine
discovery from `--analyze-only` (GDT-28). Validate a retained catalog and its claimed
coverage offline; make live catalog refresh explicit. Derive or reconcile the
declared peak from waveform data with documented tap and quantization semantics.
An offline flag must work without an engine and issue no engine subprocess call.

Reuse the current audio tools through a shared receipt adapter. Record stimulus,
audio driver/device, bus/tap, timing, gain/mute state and capture integrity.
Logical audio events, an upstream bus WAV, final Master output and physical
listening are different evidence. Add a calibrated final-output observer before
claiming whole-game mute or limiter correctness.

Display scenarios record requested and actual window, drawable and internal 3D
dimensions. Default to the project's 1080p priority, with native Retina output as
the Apple Silicon exception. Verify Keep/Revert and timeout behavior on actual
supported window managers; configured values cannot qualify physical output.

**Acceptance:** Valid controls pass; Dummy/unverified native evidence, nonfinite
metrics and inconsistent WAV summaries cannot earn native-capture qualification.
Analysis-only fixtures use zero engine calls. UI/audio/display cases declare their
observation level, and missing physical evidence remains explicitly unqualified.

### GOD-AUD-07 — Planning and diagnostics

Resolve phase ordering explicitly (GDT-11): either execute accepted order or
reject unsupported ordering before launch. Correct contact aggregation semantics
(GDT-12) with unsupported-wheel controls. Keep metric definitions and denominators
visible so dashboards do not hide missing support.

Validate renderer/driver combinations after all overrides (GDT-13), create matrix
labels from the final resolved configuration (GDT-14), and reject or unambiguously
resolve conflicting positional/manifest targets (GDT-15). The preview, artifact
identity and actual request must describe the same workload.

Add labor-saving workflows on this foundation: saved presets, capability-aware
matrices with a budget cap, required coverage summaries, a one-command reproducer,
targeted reruns, before/after comparison and useful failure excerpts linked to
full evidence. Avoid unrestricted Cartesian products. Prioritize a stable CLI/JSON
contract before a larger interactive dashboard.

**Acceptance:** Table-driven controls cover option precedence, invalid combinations,
phase order, explicit zero/false and conflicting targets. Resolved plans are
deterministic; labels match launched settings. Contact/coverage diagnostics retain
their intended semantics across all relevant vehicle families.

### GOD-AUD-08 — Qualification and completion

Each repair gets the smallest meaningful regression and its affected-consumer
checks. Run required repository CI on the stable candidate; document outstanding
gates. Python fixtures close Python contracts only. GDScript integration fixtures,
rendered UI checks, real process teardown, exported persistence and target devices
must be selected according to what changed, not replaced by a generic pass count.

For automation, qualify cancellation, start failure, timeout, restart and cleanup
on supported platforms. For product settings, qualify the relevant source/export
and persistence routes. For performance, retain matched input/observer/build/device
identities and the owning plan's measurement gates. New functional scenarios do not
complete the unimplemented scenic/crash tour or relax its acceptance criteria.

**Completion record per finding:** implementation commit, regression and controls,
affected consumers, dated evidence, tested platforms, remaining limits and the
owner's disposition. Close a finding only to the evidence level actually obtained;
keep target-platform qualification pending where it is still required.

## First reviewable changes

The recommended initial sequence is deliberately bounded:

1. Preserve cancellation through readiness and prove no later campaign case starts
   (GDT-17).
2. Guard post-spawn receipt publication and test every ownership-handoff failure
   (GDT-16).
3. Apply planned-roster validation to ordinary suites with valid, missing and
   duplicate controls (GDT-18).
4. Verify snapshot receipt digests before reuse (GDT-19).
5. Observe a complete bounded log interval in crawl and script execution (GDT-23).
6. Share fixed-wing identity checks, then land UI postconditions/availability
   before implementing the first functional Settings transaction.

These changes should be reviewed and verified independently. After they land,
select the next package by the user's workflow and unresolved admission risks,
using the dated findings as evidence and this document as the implementation plan.
