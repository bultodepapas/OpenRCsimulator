# Reproduce the 30 November opportunity investigation

Latest continuation: [Statistics latency protocol and receipts](latency-probe/README.md), based on main6461011. The earlier scenery, material and source-refresh evidence below remains unchanged in scope.

This directory preserves the exact experiment sources, original Actions artifact, selected readable receipts and independent evidence checkers. The [findings](../../docs/research/native-opportunities-2026-11-30/README.md) feed the [single prioritized plan](../../docs/plans/native-concurrency.md). Nothing here is a production runtime replacement.

## Immutable identities

| Item | Value |
| --- | --- |
| Repository / measured source | `bultodepapas/OpenRCsimulator` / `d2203ae6201db9bfaed8649d77181bb6d54869f0` |
| Experiment branch / commit | `experiment/native-opportunities-2026-11-30` / `07dd54ff30661c23be2143609eeb2b51409053ee` |
| Pinned engine | `4.8.beta2.official.cafc17a19`, `cafc17a192acf67903910a68aeb3c076c0907a4b` |
| Run / job / attempt | `46465818450` / `142014070183` / first attempt |
| Artifact ID | `15400543371` |
| Artifact name | `native-opportunities-linux-07dd54ff30661c23be2143609eeb2b51409053ee-1` |
| Original ZIP size | 2,360,837 bytes |
| Original ZIP SHA-256 | `1b2ebd1543f4c430e98bdc3b3351501a0ca5be6678349b856ae29fdc1b7a3857` |
| Members | 101 unique safe relative paths; every extracted byte independently matched |
| Nested scenery source ZIP SHA-256 | `e7659afa34cdaec07d4cedca48f10dae18f9e97b55788644dff79a71048131c3` |
| Official Linux executable SHA-256 | `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564` |
| Official Linux executable SHA-512 | `428dca05774fb1b163d13a362bb00d0eb82a447634bf717d24fca9944d9f10e75a8bca30222b648ec87da7125339895d8c6985de0a8767b4df5a44d00de35dc9` |

The [original workflow](https://github.com/bultodepapas/OpenRCsimulator/blob/07dd54ff30661c23be2143609eeb2b51409053ee/.github/workflows/native-opportunities.yml) runs three minimal component projects on a GitHub Ubuntu 24.04 x86-64 runner. Its ordinary pinned getter/checker and source identity checks stay intact. The workflow is retained on the experiment branch; publishing this evidence does not install another workflow on the research branch. Hosted logical-CPU eligibility is not dedicated physical-core entitlement. There is no flight/GPU/audio/full-package qualification.

## Contents and dispositions

| Directory | Content / decision |
| --- | --- |
| `scenery-probe/` | Frozen preregistered protocol, fixture reconstruction, exact source-order bounds, runner and original reducer. Stock component passed; shuffled identical trees regressed; reject general adoption. |
| `tree-offset-fixture/` | Valid custom field/scenery, 54-source reconstruction and actual original validator/collision-proxy observations. Confirms the relative/world-coordinate mismatch. |
| `blender-evidence/` | Exact first JSON chunks of three source GLBs, HTTP/header and source ZIP receipts, deterministic metadata census; no full binary-chunk download/hash claim. |
| `blender-evidence/glass-probe/` | Two exact authored glass records plus opaque and BLEND controls; minimal four-surface fixture and emitted-resource inspection. Confirms opaque properties on the two runtime-imported glass resources. |
| `ci-evidence/attempt-01.zip` | Original complete Actions archive; its nested scenery source ZIP includes original unmodified application dependencies and the generated harness. All raw times, typed oracles, checked logs/reports and environment are preserved. |
| `ci-evidence/*.json`, `job.log`, observation log | Exact selected archive members plus original GitHub artifact/job/log responses for review. The ZIP remains the complete evidence, not just the summary. |
| `independent-review/` | Independent semantic/raw timing/artifact controls, eight disposable corruption challenges and retained receipts. No candidate/reducer import is used by the independent decoder. |

## Offline evidence verification

These operations do not rerun an engine or consume CI. Use standard Python 3 and a checkout containing the exact measured source files. The controls checker accepts a clean d220 checkout or a correctly reconstructed fixture with all 54 original paths. It checks their bytes against the retained manifest; it does not rely on the checkout's label alone.

From the research checkout, extract only after checking the recorded size, digest and safe member paths:

```sh
python3 - <<'PY'
from pathlib import Path
import hashlib
import zipfile

base = Path('research/native-concurrency-2026-11-30')
archive = base / 'ci-evidence/attempt-01.zip'
assert archive.stat().st_size == 2360837
assert hashlib.sha256(archive.read_bytes()).hexdigest() == '1b2ebd1543f4c430e98bdc3b3351501a0ca5be6678349b856ae29fdc1b7a3857'
out = Path('tmp/native-opportunities-evidence')
assert not out.exists(), 'Choose a fresh evidence output path'
with zipfile.ZipFile(archive) as bundle:
    names = bundle.namelist()
    assert len(names) == len(set(names)) == 101
    assert all(not Path(n).is_absolute() and '..' not in Path(n).parts for n in names)
    assert bundle.testzip() is None
    bundle.extractall(out)
print(out)
PY

python3 research/native-concurrency-2026-11-30/independent-review/verify_scenery_independently.py \
  tmp/native-opportunities-evidence/scenery \
  --report tmp/scenery-independent-reproduced.json

python3 research/native-concurrency-2026-11-30/independent-review/challenge_scenery_evidence.py \
  tmp/native-opportunities-evidence/scenery \
  --report tmp/scenery-challenges-reproduced.json

python3 research/native-concurrency-2026-11-30/independent-review/verify_opportunity_controls.py \
  tmp/native-opportunities-evidence \
  research/native-concurrency-2026-11-30/ci-evidence/attempt-01.zip \
  research/native-concurrency-2026-11-30 \
  /absolute/path/to/exact-d220-checkout \
  tmp/opportunity-controls-reproduced.json
```

The challenge script makes disposable copies; it does not mutate the original archive/extraction. It invokes the retained frozen reducer and the independent checker on eight altered copies, requiring both checkers to accept the original and the independent checker to reject all eight corruptions; it records the frozen reducer's per-mutation outcomes. Those recorded outcomes matched the report. The frozen reducer accepts four corruptions that the independent verifier catches. **A green frozen summary alone is insufficient.** All eight are rejected independently, and the original is accepted. Logs with absolute output paths and diagnostic report destinations need not make newly generated JSON byte-identical to the retained report; verified inputs, raw numeric reductions and semantic outcomes must agree.

The controls checker verifies every ZIP member against extraction, four checked material/field command logs, source/fixture identities and the actual four field/four material observations. Together with the scenery verifier, the independent checks cover all 15 checked command logs. The scenery verifier reconstructs the typed Godot output independently, checks its own expected source semantics, input/randomization/predicate identities, all 2,160 timed rows, process order and their logs. Read the scripts for their explicitly fixed corpus scope; they do not authenticate arbitrary future results or prove universal correctness.

## Recheck metadata without an engine

```sh
python3 research/native-concurrency-2026-11-30/blender-evidence/census.py --check
python3 research/native-concurrency-2026-11-30/blender-evidence/glass-probe/make_fixture.py --check
```

The census resolves its inputs beside the script. Its optional `--verify-remote` repeats the recorded source HTTP prefixes; this requires access and does not fetch the binary GLB chunks. The glass generator checks the exact source-bound miniature material fixture. The retained JSON first chunks total 833,140 bytes. Use the [source review](../../docs/research/native-opportunities-2026-11-30/asset-source-review.md) for counts, provenance and limitations.

## Rerunning the engine experiment deliberately

A timing rerun is unnecessary to verify this existing artifact. If a new hypothesis warrants one, use an isolated checkout at the experiment commit, the original workflow/protocol and official pinned engine. `scenery-probe/README.md`, `tree-offset-fixture/README.md` and `blender-evidence/glass-probe/README.md` document their minimal inputs and commands. The offset preparer needs `--repo` pointing to an exact measured checkout and writes a fresh fixture; it does not alter the production app. Use the original checked runner, never an editor found incidentally on PATH.

The source-order bounds protocol fixes process order, all four cells, full construction cost and the shuffled adverse control. A different grid/fallback, changed coordinate contract or different source is a **new** experiment with new receipts; old hashes/results must not be relabelled. Compare full typed public results, not only baseline/candidate agreement on equally corrupted output. Do not drop slow shuffled results, move index construction outside the primary interval or count repeated calls as independent hardware samples.

The local Godot 4.7 development smoke is excluded from pinned measurements and the glass/collision conclusions. The first local offset attempt lacked a catalog dependency; it was fixed before the first, successful pinned CI attempt. No full Blender/MPFB authoring experiment was executed. All platform promotion remains subject to the [standard matrix](../../docs/research/native-concurrency-2026-11-29/benchmark-matrix.md).


## Final main refresh (no new engine run)

The [966793df review](../../docs/research/native-opportunities-2026-11-30/main-refresh.md) records current source/qualification and the now-integrated EP. `current-main/` retains its exact derived-GLB JSON chunk, range/hash receipt and independent offline counter. Run `python3 research/native-concurrency-2026-11-30/current-main/check_extra_current.py` from the checkout. This checks metadata, not BIN pixels, native LOD buffers or new physical frame timings. The original d220 CI ZIP and frozen sources above remain unchanged.


For the independent historical-cohort check, the two new original hosted ZIPs are retained in `current-main/`; the two older ZIPs are already in the exact main checkout's PT1-CI evidence directory. This command launches no engine:

```sh
python3 research/native-concurrency-2026-11-30/current-main/verify_publication_archives.py \
  /absolute/path/to/966793df-checkout \
  research/native-concurrency-2026-11-30/current-main \
  --variant-reader research/native-concurrency-2026-11-30/independent-review/verify_scenery_independently.py \
  --report tmp/publication-independent.json
```

It reproduces the captured mismatch and validates the precise receipt scopes. It does not access the owner's local Windows archive or qualify a new current-head flight.
