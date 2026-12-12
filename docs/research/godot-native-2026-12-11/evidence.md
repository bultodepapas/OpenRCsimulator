# What would invalidate a performance result?

> The [12 December adversarial controls](review.md#protect-the-decision) expose additional false approvals in this first screen. Its CSV alone cannot authorize an optimization.

[Decisions](README.md) · [Measurement method](measurements.md) · [Admission rule](../../plans/native-kernel-roadmap.md#admission-rule)

## Challenge the existing switch test

The [challenge](../../../research/performance/godot-native-2026-12-11/switch_challenge.py) uses the repository’s [synthetic fixture](../../../research/native-kernel/ledger/test_switch_ab.py) and calls the [actual reducer](../../../research/native-kernel/ledger/switch_ab.py#L262-L309). It does not invoke a real flight. [All 14 results](switch.csv) are retained, including the unfavorable cases.

**Four controls behaved as expected.** Equal times did not trigger Rule 4. A faster A gave +15 µs and a slower A gave −25 µs, both detected. A valid process pair series was detected too. The [statistical test](../../../research/native-kernel/ledger/switch_ab.py#L149-L171) deliberately uses absolute magnitude plus sign consistency. For candidate A, require a separate positive median B minus A. Record the intended candidate before looking at the result.

| Evidence removed or changed | What still passed | Check before promoting a result |
| --- | --- | --- |
| Missing B control, two A controls, changed probe on B | Rule 4 in 3/3 | Require both distinct controls, correct labels and matching probe and solver identity |
| Only 1 of 10 ticks, duplicate window, overlap, wrong switch value | Rule 4 in 4/4 | Verify exact window shape, chronological coverage, unique IDs, actual values and complete contiguous samples |
| Fingerprint drift in the last process, an extra unmatched process | Rule 4 in 2/2 | Compare every process, enforce complete pairs and honor the consistency field |
| 11 answers for 10 eligible calls | Rule 5 in 1/1 | Use named answer and refusal counters. Require integer, nonnegative, mutually exclusive counts with exact conservation under a documented denominator |

These ten cases exercise evidence gaps, some sharing the same mechanism. They establish no defect in previously recorded flights. [Optional controls](../../../research/native-kernel/ledger/switch_ab.py#L430-L432) can be omitted for exploratory work. The [identity computation](../../../research/native-kernel/ledger/switch_ab.py#L245-L260) and [fraction calculation](../../../research/native-kernel/ledger/switch_ab.py#L192-L212) answer narrower questions than promotion requires.

```bash
LAB=research/performance/godot-native-2026-12-11
python3 -B "$LAB/switch_challenge.py"
python3 -B "$LAB/switch_challenge.py" --fail-on-gap
```

Default exit 0 means all controls worked. The second command deliberately exits 1 on this revision. Keep that failure visible until the admission path rejects incomplete evidence. A broken control exits 2.

### A proposed screen for switch evidence

Apply the [proposed screen](../../../research/performance/godot-native-2026-12-11/switch_screen.py) to the same fixtures from the repository root.

```bash
LAB=research/performance/godot-native-2026-12-11
python3 -B "$LAB/switch_challenge.py"
python3 -B "$LAB/switch_screen.py"
```

The reducer alone passed the targeted check in all 10 malformed examples. The [screen results](switch-screen.csv) reject all 10. The existing [switch test suite](../../../research/native-kernel/ledger/test_switch_ab.py) also passed all 15 tests. It preserved the four controls. With A as candidate, median B minus A was +15 µs for a faster A, −25 µs for a slower A, zero for no detected difference and +10 µs for the faster A in paired processes. These are synthetic inputs. A quiet result does not demonstrate equivalence. A negative effect can satisfy Rule 4.

The screen validates the [probe's window layout](../../../research/native-kernel/ledger/switch_ab.gd#L105-L178) and [runner's arm order](../../../research/native-kernel/ledger/switch_ab.py#L427-L439) before reducing. It checks each flight, switch value, sample span, fingerprint and counter bound. It then calls the unchanged reducer, checks identity, reconciles tick and counter totals, tests arm A coverage and interprets the sign. A zero exit means the four controls and ten rejections matched expectations.

This demonstration covers the timer-off fixtures with one explicitly named eligible counter and one answer counter. It assumes at most one answer per eligible call. It asks for both identity controls when evaluating an in-process gain. The canonical CLI allows exploratory runs without those controls. Fixture hashes are placeholders, and this demonstration cannot establish independent process execution, real counter semantics, measurement stability or a simulator speedup. The screen is an audit proposal and does not change NK admission rules.

## Design the next A/B run

1. Fix one primary regime and one primary outcome before running. Record fallback behavior, view, GPU and CPU clocks, thermal state, cap, VSync, input tape, binary, source, aircraft and probe identities. Collect an A/A null run using the same switch and logging. Preserve missing and failed samples with reasons.
2. Interleave at least 12 paired blocks with both orders on one binary. Balance order and repeat whole sessions with independent starts. Preserve the canonical schedule. In an additional sensitivity run randomize the order of repetitions across independent starts with a recorded seed. [Google Benchmark’s interleaving guide](https://github.com/google/benchmark/blob/main/docs/user_guide.md) addresses changing system state. Its [variance guide](https://github.com/google/benchmark/blob/main/docs/reducing_variance.md) motivates recording CPU frequency behavior. Avoid mixing runs with different power policies.
3. Save the raw windows. Compute dᵢ = median(Bᵢ) − median(Aᵢ), D = median(dᵢ), MAD = median(|dᵢ − D|). The current reducer scales agreement to max(10, ceil(10n/12)). Demand both orders, D > 0 for A, D ≥ 3 MAD and the required sign count. Report the two orders separately. Repeat or defer if the direction reverses with order or null runs show comparable effects. This is an engineering rule. Adjacent blocks share state and cannot be treated as independent trials for a significance claim.
4. Check candidate reach separately from the time result. Require at least one eligible call in each promoted regime, named refusal reasons and ≥99% service. Check that answered + refused = eligible for this partition. Report total opportunity count too, so narrowing eligibility cannot hide missed workload.
5. Confirm complete flights in the intended export. Keep duration distributions, event-conditioned stalls, loading, peak memory, feedback latency and energy/thermal state distinct. Measure raw frame intervals as well as tick clocks. Keep Gate P's p95 of 120-tick means separate from the p95 of individual ticks.

## Replaying the saved timing records

The earlier CSV drivers accepted empty `checked_runs` because Python's `all([])` is true. They also trusted saved means. An in-memory challenge cleared the checks and changed the cached mean to −710 µs. Both old drivers still emitted all 12 rows. The altered values were test inputs only.

The revised [audit reader](../../../research/performance/godot-native-2026-12-11/audit_records.py) checks the exact arm names, runner reports, argument lists, start order and engine log hashes. It validates flight counts, timer and ledger states, the finite electric pack, probe hashes and per-tick accounting. Each tick must equal input time plus simulation time, as recorded by [session_probe.gd](../../../research/performance/session_probe.gd#L225-L248). It reconstructs the comparison fields with [verify_identical.py](../../../research/native-kernel/ledger/verify_identical.py#L85-L107) and the full saved row with [reduce.py](../../../research/native-kernel/ledger/reduce.py). Stock callback overhead uses the separate ledger-off and kernel-off controls. Instrumented probes and solvers may differ from pristine ones.

| Series | Raw captures | Identical pairs | Rows reproduced | Mutations rejected |
| --- | ---: | ---: | ---: | ---: |
| Initial, `f30afb01` | 28 | 14 | 7 native + 5 callback | 38/38 |
| Repeat, `54cab7a4` | 28 | 14 | 7 native + 5 callback | 38/38 |

Each replay matched its own saved CSV byte for byte. The initial CSVs remain the timing evidence. Repeat timings include concurrent tests. The [negative controls](../../../research/performance/godot-native-2026-12-11/challenge_records.py) separately test missing checks and stale means on all 12 rows, then 14 further errors, including a failed runner, mismatched machine, solver or fingerprint, wrong timer arm, invalid stage count, broken time partition, incomplete sample array and disabled dynamic pack. A test passes only when the intended mutation is reached and the expected validation fails.

With `LAB` and `OUT` from the measurement commands, use the complete driver output directories including `checks/`. The following commands read saved evidence without running Godot or modifying the captures.

```bash
set -o pipefail
python3 -B "$LAB/native.py" "$OUT/native" --summarize-only | cmp - "$OUT/native.csv"
python3 -B "$LAB/aux.py" "$OUT/aux" --summarize-only | cmp - "$OUT/aux.csv"
python3 -B "$LAB/challenge_records.py" "$OUT/native" "$OUT/aux"
```

The CSVs alone cannot reproduce this check. Keep raw JSON, verdicts, rows and runner reports with their engine logs when archiving a run. The replay detects internal inconsistencies. It cannot authenticate a coordinated rewrite of every artifact or extend the fingerprint to events and state outside the probe.
