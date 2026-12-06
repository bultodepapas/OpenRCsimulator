# Audit evidence and limits

This directory preserves actual software observations for the [NVIDIA audit](../README.md). Source baseline: `1c7bcdd9189acf895a98c269478e1ab80282eddd`. No NVIDIA GPU, Windows export or SDK execution was available in this audit environment. All execution occurred on Linux x86_64; the policy runs used official Godot `4.8.beta2.official.cafc17a19`, obtained through the repository's pinned/checksummed getter.

The executed engine SHA-256 is `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`. It identifies the **stock Linux executable**, not the custom NVIDIA editor or a Windows template. Original commands, timestamps, paths and checked-run output are preserved. [original-path-map.json](original-path-map.json) maps transient run paths to their archived copies; the old paths need not exist for a reader. [source-inventory.json](source-inventory.json) fingerprints 89 baseline files cited or exercised, checked against their Git blobs. It is an input inventory, not a claim that every source path was executed. [verification-summary.json](verification-summary.json) provides the result counts in machine-readable form.

## Results retained

| Evidence | Observation | Interpretation |
| --- | --- | --- |
| [offline-tests.log](offline-tests.log) | 87 tests, 85 passed, 2 skipped, no failures/errors | Six existing Python unit modules; some bounded native helper stubs, no Streamline/GPU execution |
| [stock-policy-baselines/receipt.json](stock-policy-baselines/receipt.json) | Renderer 92/92, Reflex 36/36, reconstruction 133/133; no engine errors/warnings | Three unchanged test scripts in the disclosed corrected fixture; no full application boot |
| [policy-probes/receipt.json](policy-probes/receipt.json) | Four expected counterexamples; no engine errors/warnings | Synthetic Windows/template/release/workload facts evaluated by unchanged policy code on stock headless Linux |
| [packaging-probes/receipt.json](packaging-probes/receipt.json) | Modified/deleted extracted members retained; absent/J/K all accepted; ignored kernel paths; seven omitted overlay proofs | Real production functions with synthetic local archive/project input and actual overlay manifests; no package export |
| [invalid-first-stock-fixture/receipt.json](invalid-first-stock-fixture/receipt.json) | All three checked invocations failed with 22 engine errors each; renderer script also had one failed assertion | Invalid first harness, not a product failure; retained for transparency and excluded from pass counts |

All checked-run logs and `report.json` files are retained in the corresponding subdirectories. The invalid first renderer fixture's log is stored losslessly as `engine.log.base64`: its original assertion output contains a trailing space, which is preserved by encoding rather than changed to satisfy Git whitespace checks. Decode that file with `base64 --decode` before comparing its SHA-256 to the original checked report. All other logs are plain text. Receipts reference their original output paths. Run the [durable harnesses](../../../../research/nvidia-audit-2026-12-06/README.md) into a new output tree to reproduce against the same source and pinned engine. A counterexample harness returning success means it observed the original problem, not that production is correct.

## Existing Python suite

The exact command was:

```bash
python -m unittest \
  tools.graphics.native.test_build \
  tools.graphics.native.test_product \
  tools.graphics.native.test_prepare_candidate \
  tools.graphics.native.test_fsr_history_reset \
  tools.graphics.test_launch \
  tools.release.test_manifest -v
```

The two explicitly skipped cases were:

- `test_fsr2_dispatch_and_ordered_patch_against_pinned_archive`: the expected pinned engine archive was not present in that test's cache.
- `test_research_identity_in_real_headless_engine`: its explicit `OPENRC_RESEARCH_TEST_GODOT` opt-in was not set.

The later separate use of the pinned engine does not turn that skipped test into a pass. Unit fixtures can pass while omitting current end-to-end product requirements; the native-kernel, overlay, distribution and negative-runtime cases in this audit demonstrate where acceptance needs expansion.

## Corrected stock-policy fixture

The first attempt recursively copied source dependencies and inadvertently overwrote its minimal project with production `project.godot`. It then tried to load translations and autoloads that were not included in that isolated fixture. It also lacked `app_root.gd`, which the renderer test reads as source text. Those are harness setup errors. The underlying Reflex and reconstruction scripts printed zero failed assertions, but their checked runs still failed on engine errors; no passing run is claimed from that attempt.

The durable corrected harness preserves production renderer/override configuration while removing only the unrelated autoload and internationalization sections. It copies `app_root.gd` for the unchanged text assertion without executing that application root. All three checked runs then passed, totaling 261 checks with zero engine errors/warnings. Both source and transformed project hashes, runner hash and executable hash are recorded. It does not test the removed configuration sections or full application startup.

## Counterexample boundaries

**Renderer:** two pure-policy observations prove that a Forward+ base can yield no Standard restart/write and Forward+ Standard restart arguments. Actual exported Windows startup/relaunch remains a follow-up test.

**Update:** the illustrated `v9.9.9` asset names are invented test fixtures. The updater selects standard Windows metadata and does not represent the NVIDIA flavor. The UI opens a release page; no download/install or published release was exercised.

**Calibration:** provider labels were injected into equal-size/MSAA dictionaries. Production `current_workload()` has no such field. The collision proves an identity omission, not real GPU timings or a miscalibration observed on hardware.

**Cache:** the ZIP and dummy DLL are synthetic and local; no executable code from them ran. The real extraction function retained a changed source and missing member while its ZIP hash remained valid. No actual engine build from altered inputs was attempted; patch-touched engine sources have separate protections.

**Packaging:** ignored paths and missing proof paths are collector/consumer evidence, independent of sparse-checkout availability. The current packager's transformation accepted absent/J/K, while the actual application still correctly pins K. Native-kernel export/finalization and split-PCK identity findings rely on source contracts, not a completed Windows export or accepted mismatching replay.

## Independent review and corrections

Four delegated workstreams reviewed official SDK requirements, exact upstream rendering/patch integration, product/release boundaries and adversarial evidence quality. The integrated review required these corrections or qualifications:

- Preserve the working CLI Compatibility recovery and distinguish immediate Settings restart from cold relaunch.
- Describe missing native export inputs, exact custom-engine qualification and post-export sidecar staging as separate boundaries.
- Add the split-PCK runtime/replay identity gap while retaining the existing backend checks, external product hashes and byte-by-byte replay comparison as counterevidence.
- Describe the updater as release-page discovery/handoff, never automatic installation.
- Treat K as currently correct and the missing guard as future-edit/working-tree protection.
- Credit patch-touched source verification, while limiting the cache witness to actual mutated fixture members.
- Reject the invalid first stock fixture as evidence of a production defect.
- Restrict durable policy harnesses to Linux because only XDG isolation is implemented and observed.
- State that matching SDK headers/runtime is the build's intent; extracted-tree and required-membership validation are still open.

No review statement promotes historical October GPU evidence or the December stock-renderer timing study into qualification of this source. Further target-device evidence is defined in the [qualification plan](../qualification-plan.md).
