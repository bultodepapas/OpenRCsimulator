# NVIDIA audit reproduction tools

These tools accompany the [6 December 2026 audit](../../docs/research/nvidia-audit-2026-12-06/README.md) of source `1c7bcdd9189acf895a98c269478e1ab80282eddd`. They reproduce policy/packaging counterexamples and run existing bounded policy checks. They do not repair production code, build a NVIDIA engine, export a product, load Streamline or measure a GPU.

The probes that write files require a **new output directory outside `app/`**. The round-two runner additionally requires it outside the **whole repository**. They refuse an existing directory and restrict fixture mutations to that new tree. The Godot harnesses are **Linux-only**, using disposable XDG data/config/cache directories. They copy unchanged production dependencies and use the repository's checked runner. They do not qualify Windows/macOS profile isolation.

## 1. Offline packaging/cache witnesses

From the repository root, choose a fresh path:

```bash
python research/nvidia-audit-2026-12-06/run_packaging_probes.py \
  --out /tmp/openrc-nvidia-packaging-audit-NEW_RUN
```

This invokes the actual `build.fetch()`, `product.snapshot_project()` and `product.external_proof_files()` functions. It uses a local synthetic ZIP with dummy, nonexecutable DLL bytes, changes/deletes only its own extracted members, and compares production overlay manifest paths with the collector result. No network, engine or native build is used. A zero exit code means the expected extraction and omission counterexamples were observed. The receipt separately records the absent/J/K transformation outcomes and ignored kernel paths. Review the actual observations, not just the exit code; after a repair, the counterexample script is expected to need revision rather than serve as a permanent regression test.

## 2. Pinned-engine policy counterexamples

Obtain the **repository-pinned official Linux Godot 4.8-beta2** through `app/get-godot.sh`, which verifies the pinned download. Do not substitute a globally installed binary or interpret any supplied executable as automatically pinned. The observed audit executable reported `4.8.beta2.official.cafc17a19`; retained receipts bind its SHA-256 and the logs identify its version. The round-one harnesses record the supplied executable hash but do not themselves enforce a particular hash. Section 5's round-two runner does enforce the audited Linux hash.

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

## 5. Round-two policy observations and cache-gate controls

```bash
python3 -B research/nvidia-audit-2026-12-06/run_round2_probes.py \
  --godot "$godot_audit" \
  --out /tmp/openrc-nvidia-round2-policy-NEW_RUN
```

This runner enforces the audited Linux x86_64 Godot 4.8-beta2 SHA-256, disables Python bytecode writes and requires a new output outside the whole repository. It refuses configured testpool routing or an enabled testqueue, including enrollment discovered by `tools.testqueue.common.enabled()`. It does not change or bypass admission configuration. Its private project/profile contract has only been exercised locally on an unenrolled Linux environment; remote/enrolled execution needs a separately qualified fixture.

The seven observations are a pure calibration-helper missing-auxiliary input and sufficient-CPU control, a model/runtime summary distinction, a synthetic held-session cache-gate case and active/tree-pause/loading controls. The normal collector appends CPU alongside accepted GPU samples, so the helper's empty-array input is not a live collector reproduction. Manual/CLI model/runtime differences can be legitimate. The normal Pause source chain is established separately; the fake held session does not execute the actual menu or cache I/O.

The same fixture runs the unchanged `test_pipeline_cache_gate.gd` and requires its nine-check success marker. Final retained result: **7/7 observations plus 9/9 existing checks; zero engine errors/warnings**. [Round-two evidence](../../docs/research/nvidia-audit-2026-12-06/round-2/evidence/README.md) retains the matching final receipt and discloses the first fixture parse error. No SDK or GPU is exercised.

## Streamline 2.14.16 source experiment

The [10 December follow-up](../../docs/research/nvidia-audit-2026-12-06/reflex-2-dlss-5-2026-12-10.md#offline-experiment) includes a CPU-only [marker and Vulkan wrapper probe](probe_streamline_21416.py). It reads five digest-checked source excerpts, compiles them with synthetic dispatch and hooks in a temporary directory, runs both macro variants and removes its temporary files. It writes only to stdout and temporary storage. It needs Python 3.11+ and a trusted C++17 compiler named `c++` on PATH. Tested with CPython 3.12.16 and GCC 14.2 on Linux x86-64.

Supply local source roots for [Streamline 625db07d](https://github.com/NVIDIA-RTX/Streamline/tree/625db07d4bca5abc67d781c42af7e7fb0761f1b6) and [NVIDIA Godot 135dff38](https://github.com/NVIDIA-RTX/godot/tree/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76). Only `include/sl_pcl.h`, `source/platforms/sl.chi/vknvll2.cpp` and `source/core/sl.interposer/vulkan/wrapper.cpp` from Streamline and `thirdparty/vulkan/include/vulkan/vulkan_core.h` from Godot are needed. Preserve their relative paths. Set `STREAMLINE_SRC` and `NVIDIA_GODOT_SRC` to those two roots.

```sh
python3 research/nvidia-audit-2026-12-06/probe_streamline_21416.py "$STREAMLINE_SRC" "$NVIDIA_GODOT_SRC"
```

Exit zero means both builds reproduced the documented results, including the masked synthetic error. Changed excerpts abort before compilation. The probe checks selected normalized lines only. It cannot verify source provenance, real hook installation, driver behavior or timing.

## Compare Neural Rendering sequences

Use [compare_nr_sequence.py](compare_nr_sequence.py) for the [RTX 3090 study](../../docs/research/nvidia-audit-2026-12-06/rtx-3090-neural-rendering.md). From the repository root, use Python 3.10+ with NumPy and Pillow. The [Linux visual environment](../../app/tests/requirements-visual.txt) already includes both. The script reads local images and writes JSON to standard output.

```sh
python -B -m unittest discover -s research/nvidia-audit-2026-12-06 -p test_compare_nr_sequence.py -v
python -B research/nvidia-audit-2026-12-06/compare_nr_sequence.py off on --repeat second --masks protected
```

Replace the folder names with separate capture paths. Supply a single aligned clip per folder, for example `frame0001.png` through `frame0120.png`. Use at least two frames, consecutive indices, identical filenames and dimensions, opaque 8-bit RGB(A) SDR and the same export settings. Gamma, sRGB, chromaticity and ICC tags must match. Verify the frame identity, crop and transfer function yourself. A compositor delay can shift every pair even when filenames agree.

- `off` contains source images and `on` contains processed images. Optional `--repeat` takes an independent processed run of those same inputs. Optional `--masks` takes matching grayscale 8-bit PNGs with at least one protected pixel per frame. Use 255 for protected and 0 elsewhere. Masks measure changes after processing. They do not control the filter.
- Each row includes file SHA-256s and absolute RGB differences in 8-bit code values. Inspect `protected` and `repeat_difference` where supplied. Check `unchanged_frames` for possible missing output and `repeat_candidates` for identical outputs across changed inputs.
- `largest_edit_change` locates the largest frame-to-frame change of the signed edit (processed minus source), averaged over absolute channel differences. Zero change throughout returns null. Inspect that transition at normal speed. Camera motion, bad alignment and edits to moving objects can all produce peaks. The statistic has no motion compensation and cannot establish flicker, latency or image quality.

## Evidence identity and follow-up

Receipts include source commit, file hashes, fixture/runner hashes where relevant, original checked commands, output paths and diagnostics. Archived outputs preserve the original path strings; they are provenance, not paths expected to exist on another machine. Always choose new output directories and retain raw logs. A different source tree, engine or fixture is a new run.

After implementation, add focused permanent tests in the owning subsystem for the repaired contract and run the required target-platform qualification. These scripts deliberately witness the original defects; an expected mismatch after a repair is useful evidence to interpret, not a reason to reintroduce the defect.
