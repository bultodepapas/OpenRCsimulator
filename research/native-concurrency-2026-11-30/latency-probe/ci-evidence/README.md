# Statistics latency evidence

The [source/latency report](../../../../docs/research/native-opportunities-2026-11-30/latency.md) interprets these measurements. The [single plan](../../../../docs/plans/native-concurrency.md) owns the next action; X16–X18 and the standard matrix define promotion. Measurements use one hosted Linux component project, not a displayed menu, native flight or cross-platform product.

## Immutable original and independent audit

| Item | Identity / outcome |
| --- | --- |
| Main source | `6461011b7dee6e0f3fa19c01600baea4a7f312db` |
| Experiment | `77cddcbd807daab082f1b5b4bc74b81377e28ba9`, branch `experiment/latency-deadlines-2026-11-30` |
| Measurement attempt | [46490875662 attempt 1](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46490875662/attempts/1), job142102802837 |
| Checked runs | 36 fresh component processes plus one import, all passed |
| Original workflow | **Failure in reporting only:** the frozen reducer expected two fields; the engine emitted four observed active-cache fields. Keep the red result visible. |
| Raw artifact | [attempt-01.zip](attempt-01.zip), artifact15412477161, 147,510 bytes, 168 members, SHA-256 `0872b162c195d623bd73068c2040e7f606a4967128d928237b46c26f4e5f5ef9` |
| Audit source | `b01857c520f3b39159a7f4df25502be1ec7dc02b`, branch `experiment/latency-audit-2026-11-30` |
| Hosted independent audit | [46492241785 attempt 1](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46492241785/attempts/1), job142107605613, **success** |
| Audit artifact | [audit-attempt-01.zip](audit-attempt-01.zip), artifact15412636813, 8,322 bytes, SHA-256 `8e293d340580c0e0ad23c417f7df794b05d5818e6e1a7d8c9deb154159101565` |
| Independent model before results | [independent_verify.py](../independent_verify.py), SHA-256 `8d48a24bafd05d944ffa07e4f7d8041e30bdd7c0a42e53dc766e89cbd9de4937`; [predeclared expected outputs](../independent-expectations.json) |

The audit collects no new engine samples. [analyze_receipts.py](../analyze_receipts.py) retains the original checks and explicitly checks all four active-control fields. The frozen [reduce.py](../reduce.py) remains available and reproduces its reporting error. The raw ZIP and receipt values are unchanged. [Full provenance](provenance.json) · [original workflow log](measurement-job.log) · [audit receipt](archive-audit.json).

## Results and scope

[summary.json](summary.json) contains every paired component result and A/A spread. [independent.json](independent.json) matches all 36 ledgers, complete decorated overviews, typed pages and both Home projections to a separately implemented model of the fixture. Raw measurements and checked logs are inside the original archive.

On the 10,000-flight fixture, Home's two-scope cached median changes from 156.0495 ms to 0.023 ms, while cold population changes from 1,943.240 to 1,679.436 ms. Collapsed overview changes from 1,075.796 to 855.465 ms, but immediate first page changes from 1,144.6315 to 1,631.609 ms. The candidate revalidates the full store on each page. Reject that pagination implementation and keep the cold/negative cases beside the warm Home result.

Three blocks per size support descriptive medians/ranges. They do not support product p95/p99, first drawn/interactive frame or a worker scaling claim. Process RSS/CPU include the common original oracle, generation and controls. The 17,634,072-byte raw 10k ledger is not a measured persisted frame; the real store separately caps its framed snapshot. Synthetic metadata weights exercise read/copy/validation, not 100,000 real detector transitions.

## Reproduce the accepted audit

From the repository root, choose a fresh output path:

```sh
python3 research/native-concurrency-2026-11-30/latency-probe/audit_archive.py \
  --archive research/native-concurrency-2026-11-30/latency-probe/ci-evidence/attempt-01.zip \
  --out tmp/statistics-audit-review
python3 research/native-concurrency-2026-11-30/latency-probe/verification/challenge_receipts.py \
  --root tmp/statistics-audit-review/raw/campaign \
  --archive research/native-concurrency-2026-11-30/latency-probe/ci-evidence/attempt-01.zip
```

The first command checks exact ZIP identity/CRC/roster, checked commands/logs/result binding, timing arithmetic and independent typed expected values. The second uses temporary copies only; [all nine expected adverse outcomes](../verification/adverse-controls.json) are retained. Four shared-output forgeries pass a relational cross-arm analysis and fail the independent model; timing-binding, missing control, absent-page, order and missing-receipt attacks are also rejected by the applicable checker. Both layers are required.

The [measurement workflow](../workflows/statistics-latency.yml) and [audit workflow](../workflows/statistics-latency-audit.yml) are retained as research inputs. Their executable copies live on the respective experiment branches. They are not enabled on this documentation/evidence branch.
