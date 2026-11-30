# Reproduce the native concurrency diagnostics

Evidence home: [investigation and limits](../../docs/research/native-concurrency-2026-11-29/README.md). The [single plan](../../docs/plans/native-concurrency.md) owns implementation priorities. These are research executables, not production runtime changes.

The retained datasets were measured on the replacement Linux x86_64 executor on 29 November 2026. The original executor reset before its raw files could be preserved. No original samples were pooled with the replacement runs. The native source/compiler/header/executable hashes matched the first run; its surviving tail summary nevertheless differs materially. Hardware topology, sustainable CPU quota, GPU and macOS/Windows execution remain unverified.

## Bounded CI experiments

The newest [nested field diagnostic](../../docs/research/native-concurrency-2026-11-29/field-attribution.md) reuses the qualified Windows [startup fixture](../../docs/research/native-concurrency-2026-11-29/startup-revalidation.md) and profiles one unchanged public call. Its [evidence directory](field-ci-evidence/) retains the exact source/dependencies, original result archive, raw reports, strict reduction and independent audit. It measures hosted source-editor work, not an implemented optimization or physical frame performance.

The incident-ledger screen is documented in [roi-ci.md](../../docs/research/native-concurrency-2026-11-29/roi-ci.md). Its workflow and harness live on the isolated experiment branch at the immutable commits recorded there. Retained raw outputs, source hashes, exact candidate diff, checked-runner logs/reports and reduction are archived under [roi-ci-evidence](roi-ci-evidence/). Use the recorded harness version to reproduce the reduction; do not relabel the older C++ diagnostics below as the new component experiment.

The existing main CI smoke review is a separately labelled archive-derived observation. It provides selected native stage coverage, not a ledger workload or a measured native-integrated-tick counter. No research branch workflow runs automatically for this evidence publication.

## Contents and exact scope

| Files | What they establish |
| --- | --- |
| `native-probe/probe.cpp`, `raw.json`, `summary.json`, `summarize.py`, `provenance.json` | 45 configurations × 200 shuffled blocks after eight warmups; exact status and six float64 result words for 1,513,000 repeated item evaluations from 512 synthetic inputs. The function comes directly from the pinned native headers. Persistent custom std::thread pools measure dispatch/work/join, not Godot's executor. |
| `native-probe/mutation.cpp`, `negative-control.json` | A diagnostic worker flips one bit of one result field; the comparison aborts with SIGABRT and produces no successful data receipt. This is an intentionally invalid research executable. |
| `ipc-probe/ipc_probe.cpp`, `raw.json`, `summary.json`, `summarize.py`, `provenance.json` | Five fork+exec helper lifetimes, four payload lengths and 200 timed exchanges per length; 4,000 measured byte-for-byte comparisons plus 500 warmups. Separate readiness and shutdown times. |
| `validate_evidence.py`, `evidence/verifier-checks.json` | Independent raw roster/count/quantile/participation/order/hash checks and six corrupt-data controls. This validates the retained evidence's internal consistency, not physical timing truth or production correctness. |
| `evidence/transcript-observations.json` | Explicitly weaker record of source-fixture checks and failed full-app attempts whose original logs were lost. It is not an original run receipt. |
| `evidence/inventory.json` | Publication artifact sizes and SHA-256 values, excluding itself. |

Do not interpret the original `summarize.py` files as integrity gates. The verifier found that they accept some impossible metadata. They are retained unchanged to preserve measured provenance; use the separate strict validator for these archived datasets.

## Validate the archived results

From this repository at the research branch/commit, with Python 3:

```sh
python3 research/native-concurrency-2026-11-29/validate_evidence.py
```

The validator reads the repository's own `research/native-kernel/src/nk_helicopter_inflow.hpp` and `nk_math.hpp`, checks their SHA-256 and Git blob identity against runtime pin `d57e8b44cd7a8179788e84397de333a93c9ceab6`, checks the archived diagnostic files and rederives every reported statistic. It does not launch the benchmarks. Later changes to those headers should fail this archived-source check; inspect the recorded revision rather than changing the expected digest.

## Run a fresh native scheduling screen

Use Linux x86_64 with a C++17 compiler and Python 3. The original diagnostic used GCC 14.2, strict floating point and no Godot library. This differs from the Linux package's qualified GCC 13.3 toolchain. The source uses SSE MXCSR and Linux getrusage, so it is not a portable macOS/Windows test harness.

Run alone under the host's applicable admission/exclusivity rules. The commands write a fresh temporary experiment and preserve the archived arrays:

```sh
repo_root="$(git rev-parse --show-toplevel)"
run_dir="$(mktemp -d /tmp/openrc-concurrency-native.XXXXXX)"
cp "$repo_root/research/native-concurrency-2026-11-29/native-probe/summarize.py" "$run_dir/summarize.py"

g++ -std=c++17 -O2 -fno-fast-math -ffp-contract=off -pthread -Wall -Wextra \
  -I "$repo_root/research/native-kernel/src" \
  "$repo_root/research/native-concurrency-2026-11-29/native-probe/probe.cpp" \
  -o "$run_dir/probe"

timeout 85s "$run_dir/probe" > "$run_dir/raw.json"
python3 "$run_dir/summarize.py"
```

The source verifies worker MXCSR controls, per-item status/word identity and a boundary canary. Pools of 1/2/4/8 workers are all prestarted; only the selected pool wakes. The main caller does no numerical work in a pool arm. Inputs and outputs are preallocated and reused. The 64-byte cursor alignment is a fixture detail, not a cross-CPU cache-line recommendation.

Retain compiler version, command, OS, eligible TIDs/CPUs and source/output hashes for the new run. Its times are expected to vary with the host and are not checked against the archived timing hash. Recompute new-run summaries; never overwrite a failed run or shorten it to create a passing performance claim.

To repeat the bit-corruption control, compile `mutation.cpp` with the same flags into a distinct binary. Disable core dumps for that diagnostic process if desired. A successful JSON receipt is a failure of the control; the archived run returned signal 6. Do not execute this mutant as a production component.

## Run a fresh pipe diagnostic

```sh
repo_root="$(git rev-parse --show-toplevel)"
ipc_run_dir="$(mktemp -d /tmp/openrc-concurrency-ipc.XXXXXX)"

g++ -std=c++17 -O2 -Wall -Wextra -Werror -pedantic \
  "$repo_root/research/native-concurrency-2026-11-29/ipc-probe/ipc_probe.cpp" \
  -o "$ipc_run_dir/ipc_probe"

"$ipc_run_dir/ipc_probe" > "$ipc_run_dir/raw.json"
python3 "$repo_root/research/native-concurrency-2026-11-29/ipc-probe/summarize.py" \
  "$ipc_run_dir/raw.json"
```

The parent verifies a ready byte, complete response length and bytes, handles partial/EINTR transfers, closes unused descriptors and reaps children. The local fixture uses host-endian framing and no application protocol. RTT includes its length/payload transport and scheduling, but excludes payload generation/comparison, simulation serialization/compute, engine startup and a live renderer. See [protocol details](ipc-probe/README.md).

## Reproduce the isolated writer checks

The earlier seven-source fixture used exact copies of these files from the runtime pin:

- `app/tests/test_trace_chunk_store.gd` and `app/sim/trace_chunk_store.gd`.
- `app/tests/test_flight_statistics_writer.gd` and `app/statistics/{aircraft_identity,schema,store,writer}.gd`.

Create a unique minimal project outside `app/`, preserving those relative paths and byte hashes; use a simple Compatibility project with no artwork/autoloads. Import it with the pinned Godot through `tools/godot/run_checked.py`, then run the unchanged scripts through the same checked runner. Require the exact completion markers `trace chunk store: 82 checks, 0 failures` and `Flight statistics writer: 18 checks, 0 failed`, plus zero engine errors and exit zero. The original wrong `0 failed` marker rejected the trace run before a corrected, successful checked invocation; this is recorded in the transcript ledger.

These fixture checks cover bounded queue order/backpressure, storage faults/retry/recovery and lifecycle cases. They deliberately omit the full app, artwork, rendering, native package and pilot flight. For complete-workload execution use the existing [performance harness](../performance/README.md), [tour](../../tools/godtest/PERFORMANCE_TOUR.md) and [standard matrix](../../docs/research/native-concurrency-2026-11-29/benchmark-matrix.md).

## Interpretation rules

An observed component crossover is not an application speedup. A worker sweep is not a controlled physical-core sweep. Same-binary output equality is not a full numerical oracle. A warmed echo helper's small median is not an IPC worst-case bound. The retained eight-worker maximum and first/second-half variation are part of the result. Current full-application, GPU, thermal, audio, package, target-platform and physical-display measurements remain open.

## Current-main revalidation and Windows startup

The [evidence record](../../docs/research/native-concurrency-2026-11-29/startup-revalidation.md) distinguishes historical physical observations, reanalysis of old exact-main CI and the new source-editor startup diagnostic. Existing native/IPC/X02 inputs remain unchanged.

Verify the retained old CI extracts without running a benchmark:

```sh
python3 research/native-concurrency-2026-11-29/main-revalidation/reduce.py
```

The selected original setup JSON and checked scenery/collision logs are listed with archive/member hashes in [provenance.json](main-revalidation/provenance.json). The script validates the pairs, counters and log hashes before reproducing [reduction.json](main-revalidation/reduction.json).

The Windows diagnostic lives on the isolated experiment branch. Its frozen harness, exact execution receipts and full result archive are linked from the [startup evidence record](../../docs/research/native-concurrency-2026-11-29/startup-revalidation.md#execution-and-result). The original qualified input ZIP is also preserved for byte-level audit after upstream artifact expiry. The original workflow still requires a live upstream download; any later execution must declare its input-acquisition route and retain the unchanged installer checks, or requalify through the normal pinned build/oracle pipeline. Never replace admission checks with copied declarations.
