# X02 return-on-effort screen: incident ledger

Status: completed component screen; retain the production copy behavior for the next allocation. This is evidence for the [single prioritized plan](../../plans/native-concurrency.md), not a separate implementation roadmap.

## Question and decision boundary

Can a two-line change to action copying remove enough production-ledger work to deserve an actual contact-flight experiment? A second diagnostic asks how much of this fixture's consumer interval is displaced when validation, canonical batch-size formatting and full-precision event digests have already been computed. Neither question requires a new thread pool or native serializer.

The source review found that `incident.gd` copies every resolved component action, while its sole local mutation occurs in the `scope_clear` branch. The isolated candidate moves that copy immediately before the mutation. The root checked the exact source hash and two replacement sites; the independent reviewer traced downstream readers and found no alias counterexample at the inspected source. This is a reason to test the change, not a proof for all possible future code.

## Source and execution

| Item | Identity / scope |
| --- | --- |
| Main inspected | `259165077f0dce8a392601b1240e541b93119d9d` |
| Preceding plan | `06729ae688ae79c3bd4dfe5efff587ab1194f545` |
| Isolated experiment | [`experiment/concurrency-roi-2026-11-29`](https://github.com/bultodepapas/OpenRCsimulator/tree/experiment/concurrency-roi-2026-11-29), first commit [`4b2223c`](https://github.com/bultodepapas/OpenRCsimulator/commit/4b2223c44d890e0e18e16fdce3d07d3f03c9b75c) directly above main |
| App / assets trees | `6734d99931ac576dad7f115d4ba026cbcdd17f2c` / `7cf388f18270d9d18f589b165ed1d07fc1c43c5c` |
| Production Incident SHA-256 | `ac2ca88f7df523df115c56cd6ae50ee0c3a13c39a9a2cf9c3f7a8a7c32796de1` |
| Required editor | `4.8.beta2.official.cafc17a19`; executable SHA-256 is retained in the run receipt |
| Jobs | [Initial run 46299108834](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46299108834) and [corrected run 46300417783](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46300417783); each one Ubuntu 24.04 job, 35-minute limit, read-only repository token |
| Code changed | Five research/workflow additions; no changes to production `app/` or `assets/`. Generated candidate remains disposable under ignored `tmp/`. |
| Execution boundary | Production GDScript Incident component in a headless pinned editor. No simulation solver, renderer, worker policy, native library or actual flight is timed. |

The workflow triggers only for its named experiment branch and its workflow/probe paths. It performs a full pinned import, the existing production incident regression, the focused screen and strict reduction, and preserves diagnostics on failure. The root reviewed the workflow and exact commit diff before moving the branch. The other ordinary workflows do not match this branch/path combination. Reproduction commands and exact harness are in the [experiment README](https://github.com/bultodepapas/OpenRCsimulator/blob/e01fbf7623004029f9d78d79817583d66b8c67ab/research/native-concurrency-2026-11-29/roi-probe/README.md).

## Method and falsification

The deterministic Corsair corpus contains zero, one and three mapped nose probes. Each cell contains 48 ticks: one new contact per active probe, 46 persistent samples and one end. The common restored starting checkpoint is healthy. The first nonterminal repair-band depth creates a damage revision before mild persistent samples; the final damaged checkpoint is constructed and validated after the timed loop. Public release runs every fourth tick. Each arm owns a fresh deep copy of its tape and restores from the same checked fixture checkpoint, including frozen incident identity. Copying fixtures, checkpoint construction, report materialization/deferred valuation and complete-output checking occur outside the timer. The measured component is observation plus scheduled releases; a complete workload must still pay the later frame-boundary work.

| Arm | Boundary and meaning |
| --- | --- |
| Current / repeat | Identical original `_observe_now` calls; private A/A variation. |
| Precomputed texts | Same private consumer with previously validated exact byte-size and digest inputs. It displaces validation as well as formatting/hashing. This is an optimistic diagnostic, not a shipping alternative or a mathematical improvement bound. |
| Fully charged | One enclosing timer covers preparation plus immediate consumption. Separate preparation timings are descriptive; quantiles are never added to invent this total. |
| Public current / copy on mutation | Both call public `observe`; this is the actual small candidate comparison. |

The clock is elapsed wall time over the complete 48-tick loop, status collection and scheduled releases. There are two warmup blocks excluded from estimates but retained in raw rows, followed by twelve measured blocks per cell. A balanced six-arm crossover reduces order bias. All blocks are from one process on one hosted VM; they are dependent observations, not twelve independent replications. Logical CPU/affinity metadata is not dedicated-core or cgroup-entitlement measurement.

Every arm must match every original status plus the final valid nonempty checkpoint and final exact report bytes; the zero-hull quiet report may legitimately be empty. Four controls require: three-wheel gear holding and actual commitment ticks 1/4/8/12/13; malformed-event refusal; a deliberately corrupted digest producing a conflicting duplicate; and a real Avanti contact producing one repair plus two `scope_clear` outcomes. Original/candidate outputs must remain exact in that mutation branch. No synthetic damage profile substitutes for these stock mappings.

Before publication the independent reviewer caught an all-clear fixture that could have compared invalid empty checkpoints. The fixture now begins with a legitimate nonterminal repair and rejects empty checkpoints. That was a static design correction, not a failed measured trial. Local AST/source checks and reducer mutations additionally rejected missing blocks, a nonfinite duration, a false exactness flag and a missing timing arm; they did not execute a Godot benchmark.

The preregistered three-hull screening signal requires median within-block elapsed saving above both 5% and the nearest-rank p90 of absolute private A/A percentage variation, with at least nine of twelve blocks faster. A corresponding positive signal on the public zero-hull control invalidates follow-up. This allocation rule is distinct from the parent's complete-workload promotion gate.

## Observed attempts

1. **Run 46299108834, commit `4b2223c`:** full import passed (576.218 s, eight existing material warnings, no errors); the existing incident regression passed 59 checks. The new script then failed parsing two control predicates whose dynamic comparisons had no inferable type. It produced no raw timing JSON and is not a negative candidate result. Its complete original ZIP and selected readable logs are retained.
2. **Run 46300417783, commit [`e01fbf7`](https://github.com/bultodepapas/OpenRCsimulator/commit/e01fbf7623004029f9d78d79817583d66b8c67ab):** exactly two declarations now specify `bool`. Source review and the GitHub comparison verified two added/two removed lines in the probe only. Fixtures, arm ordering, thresholds, production source and workflow are unchanged. The job passed: full import (372.625 s, the same eight material warnings and no errors), all 59 production checks, the focused exact controls, reduction and clean `app/`/`assets/` status. The probe process took 5.585 s including setup and checks; that is not its timed consumer total.

## Observed results

All values below are **median within-block paired savings** in elapsed microseconds per tick and percentage of that same block's baseline. Positive values mean faster; negative values mean slower. They are not differences of separately reported arm medians.

| Hull probes per tick | Copy saving, µs/tick | Copy saving | Faster blocks | Private A/A absolute p90 | Screen |
| ---: | ---: | ---: | ---: | ---: | --- |
| 0 | -0.094 | -3.103% | 0/12 | 7.692% | Does not advance |
| 1 | +0.312 | +0.525% | 8/12 | 3.353% | Does not advance |
| 3 | +2.385 | +1.517% | 9/12 | 3.993% | Does not advance |

The three-hull absolute public-arm medians were 158.479 µs/tick for current and 157.260 µs/tick for the candidate. The paired median saving is 2.385 µs/tick, not the difference of those two medians. The primary screen required more than 5%; its 1.517% observation is also smaller than the 3.993% A/A p90. The zero-hull control does not show a positive candidate signal.

| Hull probes per tick | Precomputed saving, µs/tick | Precomputed saving | Fully charged saving, µs/tick | Fully charged saving |
| ---: | ---: | ---: | ---: | ---: |
| 0 | +0.615 | +27.188% | -0.500 | -22.222% |
| 1 | +34.531 | +60.491% | -1.292 | -2.281% |
| 3 | +98.385 | +62.563% | -0.198 | -0.129% |

All four controls passed, and every retained block/arm matched its full status stream and final checkpoint/report. Each cell retained 2 warmup and 12 measured blocks across 6 arms: 252 total arm blocks, including 216 used in estimates. These are repeated executions of three constructed tapes, not independent flight cases. The exact stock profiles, event/byte counts, mapped components, complete block order and every sample survive in the raw file.

The successful runner exposed four logical processors with affinity IDs 0–3 and reported an AMD EPYC 9V45 CPU model. That CPU name does not make the experiment a 96-core test. Physical topology, effective cgroup CPU entitlement, dedicated capacity, power and thermal state were not measured. There are no frame, GPU, memory or scaling claims from this screen.

## Interpretation and next action

**Do not advance copy-on-mutation as the first implementation.** It preserves the tested outputs, but the observed 1.517% three-hull signal fails the allocation threshold. A small true benefit may exist; this single hosted screen does not establish its size on a target machine. Retain current production behavior and spend the next effort on the first physical bottleneck measurement in the plan.

**Keep the text-cost finding as attribution only.** The precomputed arm removes about 62.563% of the measured three-hull consumer interval, but it excludes the work required to produce that data. When the same work is charged inside the enclosing loop, the paired result is −0.129% with 6/12 blocks faster. This gives no usable benefit for merely moving preparation earlier. The diagnostic combines validation, batch formatting and digest work; it does not identify which of those dominates. If real contact remains important, separate those spans and test a genuinely reusable representation or narrower exact control before paying for a native port. Do not silently skip validation, change digest bytes, reduce hull cadence or introduce empty-event early returns.

The historical Windows 300 µs touching-ledger median is not a baseline for these Linux synthetic samples. Natural contact incidence, event shape, actual solver cost, rendered cadence, audio and display latency are unmeasured here. `main.gd` skips ledger construction in normal scripted/capture/trace routes, and the session probe's observer flag only enables clocks. A subsequent native flight claim must explicitly prove ledger attachment, persistent hull counts, actual native-integrated ticks, equal crash/restart policy and the full required observation schedule.

Mac, Windows and physical Linux release performance remain untested for this candidate. A negative screen closes the current small candidate for the next allocation on this fixture; it does not prove that all action-copy changes or all ledger work are unimportant on every target. Another measured dominant subspan can earn its own exact control. A positive optimistic precomputed result alone does not fund a native port.

## Retained evidence and independent review

- [Readable raw samples](../../../research/native-concurrency-2026-11-29/roi-ci-evidence/attempt-02/raw.json), [summary](../../../research/native-concurrency-2026-11-29/roi-ci-evidence/attempt-02/summary.json), [source receipt](../../../research/native-concurrency-2026-11-29/roi-ci-evidence/attempt-02/source.json), [candidate diff](../../../research/native-concurrency-2026-11-29/roi-ci-evidence/attempt-02/candidate.diff) and checked-runner reports/logs in the same directory.
- Complete original artifacts: [first failed attempt ZIP](../../../research/native-concurrency-2026-11-29/roi-ci-evidence/attempt-01.zip), SHA-256 `cd20a124ae0a5b5e70183d533aea9a24326708ddf11d28d9d51c3e47406f5b34`, 47,631 bytes; [successful attempt ZIP](../../../research/native-concurrency-2026-11-29/roi-ci-evidence/attempt-02.zip), SHA-256 `2e3d61c866228c5fb81aac658e9d316f1e6fe5c638083b0cf8b4fc90990e5a69`, 51,540 bytes. Both match GitHub's downloaded artifact digests. Import logs and generated candidate source remain inside the complete ZIPs.
- Raw successful JSON SHA-256: `4294b12cb14c12366a17209605945ff75d87c45a8dbf808b099748094330fdc3`. The lead reproduced the published reduction byte-for-byte in a separate temporary directory, reconstructed the generated candidate hash and compared all five harness/workflow files with the immutable successful commit.
- The independent reviewer recomputed every cell's paired values and decisions directly from the raw printed block durations, then checked archive contents, exact source identities and control coverage. Its final disposition is recorded in [verification.md](verification.md#return-on-effort-revision-and-bounded-ci-review) and the [structured audit receipt](../../../research/native-concurrency-2026-11-29/roi-ci-evidence/independent-review.json).

For numerical reproduction, extract the successful ZIP and run the reducer from commit `e01fbf7623004029f9d78d79817583d66b8c67ab` against that folder. To execute a fresh timing experiment, use that commit's README and required host admission. Preserve a new receipt and run identity; do not overwrite these samples.

