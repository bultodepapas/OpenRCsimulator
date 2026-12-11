# GOD TEST robustness and insight plan

Owner: performance tooling. Prefix: **GOD-14**. Date: 2026-12-10.
Status: GOD-14a–g delivered on `main` 2026-12-11 (`5af59ee55` … GOD-14g); each
step landed as its own verified commit. Remaining items are listed under
[Open after GOD-14d](#open-after-god-14d) and the deferred branch pieces.

This plan repairs the GOD TEST so that it is robust, useful for AI agents and
portable before new features are added. It consolidates the external audits on
`codex/godtest-audit-and-plans-2026-12-07` (findings GDT-01…29, the hardening,
diagnostics and expansion plans) with a fresh lead review of `main` at
`9a3762b08`. The [implementation plan](god-test.md) keeps the original
GOD-01…13 ledger; the tool [README](../../tools/godtest/README.md) owns
implemented commands.

## Observed state (2026-12-10, dev VM, headless)

- 271 Python checks and six checked GDScript fixtures pass on `main`.
- `godtest run smoke --headless` completes in 2 min 50 s: 90 s copy 4.3 GB of
  source and imports, 18 s to the bridge, 65 s of scenario.
- `report --brief` prints one line for a passed case. `report.json` already holds
  per-phase frame percentiles, hitches, pace, counters and the slowest frames,
  but none of it is shown.
- Since the audit base (`1c7bcdd91`) only a fixture changed under the GOD TEST,
  so the audit findings still apply.

## Defects accepted for repair

Ranked by impact on an unattended run. Sources: lead review (L), Python audit
(D), GDScript audit (P), external audit (GDT).

| ID | Defect | Where |
| --- | --- | --- |
| R1 | A benchmark pilot outcome (`observe().failed`) seals the whole run as an execution failure; the phase-level branch in `_fly_phase` is unreachable (P1-1) | `godtest_driver.gd` `_healthy_flight` |
| R2 | An accident fails the `home` phase after a successful return and aborts later cycles (P1-3) | `_end_home` |
| R3 | `_run` keeps acting after `_fail` sealed the run: presses Fly, writes closed files, overwrites `progress.json` (P1-2) | `_run`, `_event`, `_begin` |
| R4 | The crash reason from the first `stop` is overwritten by the `--force` retry; resume then refuses the run (D1) | `runner.py` shutdown |
| R5 | Ctrl-C during bridge readiness becomes a case failure and the next case starts (D4, GDT-17) | `debugctl.py`, `runner.py` |
| R6 | SIGTERM/SIGHUP leave the engine running and no `execution.json` (D5) | `godtest.py` |
| R7 | Launcher refusals are lost because only stdout is captured (D7) | `runner._call` |
| R8 | Any engine `ERROR:` line aborts the flight; a benign error loses every later phase (D9) | `runner._LiveLog` |
| R9 | Exceptions in the `finally` block skip `execution.json`; unexpected exceptions exit 1 like a failed test (D6) | `runner.run`, `godtest.main` |
| R10 | A silent driver refusal or main-thread hang waits for the full deadline (D12, P2-11) | `runner.run`, driver early returns |
| R11 | Every `run` copies 4.3 GB; a dirty VM fills its disk after two runs (D3, L) | `runner.freeze_inputs` |
| R12 | `report --brief` shows no root cause, timing, hitches, memory or paths; plain `report` floods the context (D agent usability) | `godtest.py` |
| R13 | Non-tour `resume` can select `xvfb-run` as the engine (D8) | `resume_suite` |
| R14 | Events and trajectory are flushed only at phase boundaries; a hard crash loses the tail (P2-4, P2-5) | driver heartbeat |
| R15 | A software renderer makes a completed run `ineligible` and exit 1 instead of `performance: not_qualified` (D2) | `analysis.py` |
| R16 | Ordinary suites accept missing or duplicated planned cases (GDT-18); standalone fixed-wing reports accept contradictory aircraft identity (GDT-20) | `godtest.py`, `analysis.py` |

## Steps

| ID | Work | Proof |
| --- | --- | --- |
| GOD-14a | Driver outcome semantics: pilot outcomes end the phase only; accidents keep the Home return and later cycles; sealed-run guards after every `await`; heartbeat flushes; `runtime.json` published last; refusal `runtime.json` on every early return; reason codes from `_healthy_flight`; failure snapshot (state, tick, holds, top screen) on the first failure; engine errors recorded with their phase through a `Logger` | Done 2026-12-11: `test_outcome_semantics.gd` plus the six existing fixtures pass and are wired into `app/test.sh`; headless `smoke` run completed with valid data |
| GOD-14b | Orchestrator lifecycle: first stop result retained; cancellation identity (130) through launcher, runner and suite; SIGTERM/SIGHUP handlers; stderr captured; record-and-continue on engine errors with `--fail-fast` opt-in; `execution.json` always written; exit 2 for tool faults; resume engine from `engine_files`; heartbeat hang detection | Done 2026-12-11: 284 Python checks (13 new in `test_lifecycle.py` and `test_live_progress.py`), 80 debugctl checks; headless `startup` run completed |
| GOD-14c | Agent-facing report: one-screen `report --brief` with result, root cause, vehicle/backend/renderer, phase table, flight numbers, top hitches, loading, memory delta, engine errors, failure snapshot and deduplicated issues; `summary.json` per run; `godtest runs`; `report --latest`; `--json`; `report` rewrites retained artifacts only with `--rebuild`; one verdict definition | Done 2026-12-11: `brief.py` with `test_brief.py` (7 checks), 289 Python checks; brief printed for the retained smoke and startup runs |
| GOD-14d | Snapshot cache: verified reuse of a frozen snapshot keyed by source identity, live-import fingerprint and engine bytes under `<output root>/snapshots/`; stat-first verification with hash fallback and added-file detection at start and end; identity hash cache with Git's racy rule; leases, staged publish and make-room pruning that never removes a leased or fresh entry; single hash per copied file; `--fresh-snapshot`; `godtest clean`; Windows `C:` refusal | Done 2026-12-11: `test_snapshot_cache.py` (16 checks), 306 Python checks; Good Enemy review F1–F8 repaired (publish order, staging lease, leased entries kept, make-room guards, imports in key, added files, pruned-entry message, rename retry); headless `startup` on the dev VM: freeze run 56 s wall, reused run 23 s wall (app 16 s, stat check of 9742 files 0.9 s, identity 6856 cache hits), run directory 3 MB instead of 4.3 GB |
| GOD-14e | Reducer admission: software renderer qualifies performance only (`performance_issues`, `PERF` line); identity evidence must be present (GDT-01); stream phase chronology and unknown phases (GDT-02); phase duration versus event bounds (GDT-03); malformed phase records never crash `report` (GDT-10); `frame_phases` marks unverified streams (GDT-09); roster verdict for every non-tour suite (GDT-18); fixed-wing loaded-aircraft identity gate (GDT-20); receipt digests before reuse (GDT-19, in 14d) | Done 2026-12-11: `test_admission_evidence.py` (8 checks) plus fixture repairs, 314 Python checks; real headless `startup` still `data=valid` under the stricter rules |
| GOD-14f | Adopt audited branch work that survives review (diagnosis command, drop detector, audit records and reproducers) in reduced form | Done 2026-12-11: `godtest diagnose` (`diagnose.py`, `frame_drops.py`, `diagnosis_html.py`; course evidence dropped), `test_diagnose.py` (14 checks), 328 Python checks; real headless `startup` diagnosed (one `loading.over_target` lead, exit 0); audit records adopted with dangling plan links retextured; course pilots stay deferred |
| GOD-14h | Tour of `main` at `d75432669` on Primis and Uranio against the 10 December baseline; `tour_compact.py` summarize/compare | Done 2026-12-11: [record](../research/god-test/2026-12-11-head-vs-baseline.md); summarize reproduces the committed Uranio baseline JSON |
| GOD-14i | Lessons from the tours: display loss is an infrastructure fault (`CAUSE [infrastructure]`, suite stops, exit 2); `RESULT NOT_QUALIFIED` and suite `verdict`; shared `MONITOR (all cases)` line; automatic `tour-compact.json`; standalone-container recipe, detached launch and polling in the tour guide and skill | Done 2026-12-11: Good Enemy review repaired (process-gone gate, `XIO` signature, last-case stop, rebuild never overwrites, verdict needs a not-qualified case, `STOPPED` line); 349 Python checks; real headless `startup` PASS. Open: a resumed tour does not stop on display loss |
| GOD-14g | Documentation: README commands and exit codes, skill text, ledger entries | Done 2026-12-11: plan status, ledger row in `god-test.md`, local link check on the God Test documents, `git diff --check` |

Order: 14a → 14b → 14c → 14d → 14e → 14f → 14g. Each step parses, passes the
focused checks and one real headless scenario before the next starts.

## Branch adoption

The branch merges cleanly into `main` (no conflict markers; 334 Python checks
pass on a throwaway merge). It fixes only GDT-01/02/03/09/10; the other 24
findings and the November 22 `M01`–`M06` probes still apply on `main`.

| Piece | Decision | Reason |
| --- | --- | --- |
| Audit records, evidence JSON and `research/god-test/` reproducers | Adopted (GOD-14f) | Primary evidence; low cost; exclude raw `checked/*.log` files |
| Evidence fixes GDT-01/02/03/09/10 in `analysis.py` and `frame_phases.py` | Re-implement in a smaller diff with their tests (GOD-14e) | The branch commit also carries loading, GPU, CPU and course hunks |
| `diagnose.py`, `diagnosis_html.py`, `frame_drops.py` | Adopted (GOD-14f) without course evidence; skill, README and tool index wired | Read-only, additive, tested on synthetic fixtures only |
| Physical courses (GOD-PC pilots, observer, 20 presets) | Later, in slices; slow car and drone first as experimental | No end-to-end `godtest run` evidence; 2.8k lines of GDScript; 240 Hz observer cost |
| Diagnostics phases 2–4, 64-scenario catalog, expansion plan | Not adopted as plans | Speculative; step IDs `AUD-`, `UI-`, `CAM-` collide with live tracks |

Unfixed findings with the highest real-run impact are repaired here as R4–R10
and R13–R16; GDT-21/22/24/25/26/29 belong to the debug bridge and settings
owners and remain unscheduled; their numbers refer to the
[deep code audit](../research/god-test/2026-12-07-deep-code-audit.md).

## Observed state after GOD-14f (2026-12-11, dev VM, headless)

- 328 Python checks pass (`tools/godtest`), 80 in `tools/debug`.
- `godtest run startup --headless` prepares from the verified snapshot cache in
  about 1 s of stat checks (9.7k files) and finishes in about 24 s wall; a changed
  checkout freezes again in about 60 s. Run directories stay around 3 MB.
- R1–R16 are repaired by GOD-14a–e; `godtest diagnose` reads any retained run.

## Open after GOD-14d

- Managed hosts: the test-queue adapter pins `ROOT` to the attempt's source and
  passes `--out` inside it, so the snapshot cache lands under that source tree and
  dies with the attempt. Persisting it across attempts needs the worker's bulk root
  (`OPENRC_GODTEST_OUTPUT_ROOT`), a test-queue change.
- macOS keeps its hash-verified per-run launch copy (`mac-source`); the cache saves
  only the freeze there.
- A retained run whose cache entry was pruned reports it plainly; `tour_report`
  could degrade to "digests recorded, source no longer retained" instead of failing.

## Out of scope

Target-hardware qualification, physical realism and release packaging keep
their own gates in the [implementation plan](god-test.md). Hardware monitoring
on unsupported GPUs remains a tour qualification issue, reported plainly.
