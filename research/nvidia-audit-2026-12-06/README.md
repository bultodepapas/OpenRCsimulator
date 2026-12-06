# NVIDIA audit reproduction tools

These tools accompany the [6 December 2026 audit](../../docs/research/nvidia-audit-2026-12-06/README.md) of source `1c7bcdd9189acf895a98c269478e1ab80282eddd`. They reproduce policy/packaging counterexamples and run existing bounded policy checks. They do not repair production code, build a NVIDIA engine, export a product, load Streamline or measure a GPU.

Every tool requires a **new output directory outside `app/`**. It refuses an existing directory and restricts fixture mutations to that new tree. The Godot harnesses are **Linux-only**, using disposable XDG data/config/cache directories. They copy unchanged production dependencies and use the repository's checked runner. They do not qualify Windows/macOS profile isolation.

## 1. Offline packaging/cache witnesses

From the repository root, choose a fresh path:

```bash
python research/nvidia-audit-2026-12-06/run_packaging_probes.py \
  --out /tmp/openrc-nvidia-packaging-audit-NEW_RUN
```

This invokes the actual `build.fetch()`, `product.snapshot_project()` and `product.external_proof_files()` functions. It uses a local synthetic ZIP with dummy, nonexecutable DLL bytes, changes/deletes only its own extracted members, and compares production overlay manifest paths with the collector result. No network, engine or native build is used. A zero exit code means the expected extraction and omission counterexamples were observed. The receipt separately records the absent/J/K transformation outcomes and ignored kernel paths. Review the actual observations, not just the exit code; after a repair, the counterexample script is expected to need revision rather than serve as a permanent regression test.

## 2. Pinned-engine policy counterexamples

Obtain the **repository-pinned official Linux Godot 4.8-beta2** through `app/get-godot.sh`, which verifies the pinned download. Do not substitute a globally installed binary or interpret any supplied executable as automatically pinned. The observed audit executable reported `4.8.beta2.official.cafc17a19`; retained receipts bind its SHA-256 and the logs identify its version. Each harness records the supplied executable hash but does not itself enforce a particular hash.

```bash
godot_audit="$(app/get-godot.sh)"
python research/nvidia-audit-2026-12-06/run_policy_probes.py \
  --godot "$godot_audit" \
  --out /tmp/openrc-nvidia-policy-audit-NEW_RUN
```

`policy_probe.gd` loads unchanged application policies in a minimal Forward+ project and supplies explicit synthetic facts; headless execution does not render Forward+. The four counterexamples are:

1. A saved Standard state with no renderer override yields no write/restart despite a Forward+ base/session.
2. Standard restart arguments choose Forward+ under that base.
3. An illustrative two-flavor release selects the ordinary Windows artifact and omits the NVIDIA artifact.
4. Equal-size Native and DLSS workload dictionaries collide in calibration comparison/attempt identity.

The Windows/template/GPU facts and `v9.9.9` asset names are fixtures. The calibration provider field is intentionally injected: production `current_workload()` does not return it. An observed counterexample does not establish a rendered startup, real update, calibration measurement or actual DLSS result. Success requires the checked runner to find all four observations with no engine errors.

## 3. Existing stock policy checks

```bash
python research/nvidia-audit-2026-12-06/run_stock_policy_tests.py \
  --godot "$godot_audit" \
  --out /tmp/openrc-nvidia-stock-policy-audit-NEW_RUN
```

The scripts `test_renderer_preference.gd`, `test_nvidia_reflex.gd` and `test_reconstruction.gd` and their loaded code are unchanged. The isolated fixture copies production `project.godot`, removing only its autoload and internationalization sections to avoid loading unrelated full-application resources. Renderer and override settings remain the actual production settings. It copies `app_root.gd` only for an existing source-text assertion; that file is not executed. This is not a full application boot or a test of the omitted sections.

The corrected retained run produced 92 + 36 + 133 checks, all passing with no engine errors/warnings. The [evidence index](../../docs/research/nvidia-audit-2026-12-06/evidence/README.md) also discloses the invalid first fixture attempt; it is not counted as a product failure or passing run.

## 4. Existing focused Python suite

```bash
python -m unittest \
  tools.graphics.native.test_build \
  tools.graphics.native.test_product \
  tools.graphics.native.test_prepare_candidate \
  tools.graphics.native.test_fsr_history_reset \
  tools.graphics.test_launch \
  tools.release.test_manifest -v
```

The retained run contains 87 tests: 85 passed and two explicitly skipped. Some tests compile/run bounded native helper stubs; that does not load the NVIDIA SDK. The optional real archive and opt-in real-engine cases remain unexecuted in this suite's receipt. Do not claim a skipped case passed because a separate policy harness used Godot.

## Evidence identity and follow-up

Receipts include source commit, file hashes, fixture/runner hashes where relevant, original checked commands, output paths and diagnostics. Archived outputs preserve the original path strings; they are provenance, not paths expected to exist on another machine. Always choose new output directories and retain raw logs. A different source tree, engine or fixture is a new run.

After implementation, add focused permanent tests in the owning subsystem for the repaired contract and run the required target-platform qualification. These scripts deliberately witness the original defects; an expected mismatch after a repair is useful evidence to interpret, not a reason to reintroduce the defect.
