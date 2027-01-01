# Test queue and test pool

This tool runs OpenRC work on shared machines without letting two sessions collide. It has two layers:

- The **local authority** (`testctl.py serve`) admits, supervises and cleans up every managed simulator, suite, capture and check on one Windows desktop.
- The **test pool** (`testctl.py pool`, and the `sim_test_*` MCP tools) freezes a source tree and sends independent checked GDScript tests to that authority or to agents on remote Linux and macOS hosts over SSH.

[Choose a host and take turns](../../docs/tools/test-hosts.md) covers which machine to use and which need permission. The [fleet plan](../../docs/plans/test-fleet.md) holds open work, invariants and delivered step IDs. Past failures and their evidence are in the [resilience audit](../../docs/research/testqueue/2026-11-15-resilience/README.md).

**Rules that always apply**

- Submit through this tool or an adapter that uses it. Never start Godot directly on an enrolled host, and never remove enrollment, lock or receipt files to get past a refusal.
- Control and stop only sessions whose handle you own. External Godot processes block admission; they are never killed or adopted.
- A timeout or a disconnected client does not cancel work. Observe the original ID before you launch again, and never resubmit uncertain work under a new ID.

## Quick start

With MCP, on the coordinator (use a fresh `request_id` or omit it):

```text
sim_fleet: {}
sim_test_run: {"jobs":[{"script":"res://tests/test_math3d.gd","platform":"linux","host":"primis"}]}
```

If the reply says the test is still running, repeat `sim_test_run` with the same jobs and the returned `request_id`, or call `sim_test_status`.

Without MCP:

```powershell
python tools/testqueue/testctl.py pool hosts
python tools/testqueue/testctl.py pool run --platform windows --script res://tests/test_math3d.gd --require "0 failed"
```

| Task | Go to |
| --- | --- |
| Run checked tests from an agent | [MCP checked batches](#mcp-checked-batches) |
| Run checked tests from a shell, or pin hosts in a file | [CLI checked batches](#cli-checked-batches) |
| Render a check on a real Linux GPU | [Rendered checks](#rendered-checks-on-a-gpu-host) |
| Launch or stop a managed simulator session | [Jobs and session ownership](#jobs-and-session-ownership) |
| Know whether work runs alone | [Parallel and exclusive admission](#parallel-and-exclusive-admission) |
| Read a result or find its files | [Results and collection](#results-and-collection) |
| Recover lost, blocked or `UNKNOWN` work | [Recovery](#recovery) |
| Free disk space | [Storage](#storage) |
| Run the coordinator, or deploy an agent | [Operate the pool](#operate-the-pool) |

## Automatic multi-host checked tests

The pool takes independent functional scripts only. It refuses performance scripts (by name, see [admission](#parallel-and-exclusive-admission)), and composite suites, captures and benchmarks keep their own entry points. A pass counts only for the host and OS that ran it.

The coordinator reads `%PROGRAMDATA%\OpenRC\testpool\config.json` (`C:\ProgramData\...` on DEVIL). Override it with `pool --config PATH` or `OPENRC_TESTPOOL_CONFIG`. SSH aliases and keys belong to the user's SSH configuration.

A pool snapshot contains `app/`, `tools/`, `research/performance/`, installed `app/native/` files and the aircraft authoring files that the app references. A script that reads other repository paths needs a full checkout or suite.

### MCP checked batches

The repository's `.mcp.json` registers the `openrc-sim` server. Reconnect the client after the server changes, so that it discovers new tools.

| Tool | Arguments | What it does |
| --- | --- | --- |
| `sim_test_run` | `jobs`, optional `wait_s` (default 60, 0–300), `request_id`, `source` | Launches and waits. Without `request_id` each call is a new attempt. |
| `sim_test_launch` | `request_id`, `jobs`, optional `source` | Returns a durable ticket at once. |
| `sim_test_status` | `request_id`, optional `detail`: `summary` (default) or `full` | Reads cached state. It never launches, probes or rehashes. |
| `sim_test_recover` | `request_id` | Restarts a stopped supervisor with the same snapshot, job IDs and hosts. It never reruns a failed test. |
| `sim_test_list` | optional `limit` (default 20, at most 100) | Lists recent requests, newest first. |
| `sim_fleet` | optional `refresh` | Hosts, busy causes, capacity, active jobs and every Godot process on the coordinator. Cached for 15 s. |

`request_id` is 1–80 letters, digits, `_` or `-`. `source` selects another checkout; the default is the server's own.

A call takes 1–64 `jobs`. Each job accepts:

| Field | Meaning |
| --- | --- |
| `script` | Required. `res://tests/...gd` or `res://tools/...gd`. |
| `platform` | `windows`, `linux`, `darwin`, a list such as `["linux","darwin"]`, or `any` for a check reviewed as portable. |
| `host` | A configured host ID. Pin it when `platform` alone could select a restricted machine. |
| `require` | Literal completion markers. Read the script's real final text before you choose them. |
| `timeout` | Seconds for the check, 1–21,600, default 90. The project import has a [separate budget](#remote-import-cache). |
| `rendering_driver` | `vulkan` or `opengl3`; see [rendered checks](#rendered-checks-on-a-gpu-host). |

When a headless job omits `platform`, `require` or `timeout`, the reviewed [routing registry](routing.json) fills them. A script without an entry uses the caller's OS. An entry lists only operating systems where the pool recorded a pass. `python tools/testqueue/routing.py --check` validates the file; `--suggest [--pool-root PATH]` prints candidates from pool receipts for review.

To split work, send one batch with a pinned host per job:

```text
sim_test_launch: {"request_id":"checks-01","jobs":[
  {"script":"res://tests/test_math3d.gd","platform":"darwin","host":"angela"},
  {"script":"res://tests/test_controller_sections.gd","platform":"linux","host":"primis"}
]}
sim_test_status: {"request_id":"checks-01"}
```

1. Keep the source stable until status reports `source_frozen: true`. Freezing retries up to four times if another writer changes a file. After that the checkout may change or disappear.
2. Read `summary` first: counts, `attention` (each failed, rejected or blocked test with its report, log or error), `next_action`, and while incomplete `suggested_poll_seconds`, `pending_test_seconds_serial` and `unmeasured_pending_tests`. The seconds are medians of past runs added serially, not a deadline. In `detail: full`, `jobs` holds the authoritative rows.
3. Require `result: PASSED`. A failed test is not retried; fix it and use a new `request_id`.
4. Use `sim_test_recover` only when the supervisor has stopped, or when `next_action` says so. If freezing was interrupted before a snapshot existed, nothing ran; use a new `request_id`.

Repeating a launch with the same ID and inputs is idempotent. The same ID with other inputs is refused.

**Why a test waits.** The compact status gives a typed reason with each host's refusal, the first and last observation and `next_probe_at`:

| Code | Meaning |
| --- | --- |
| `NO_HOST_FOR_PLATFORM` | No configured host has that OS. The test cannot start. |
| `NO_ONLINE_HOST_FOR_PLATFORM` | Every matching host is offline. |
| `HOST_BUSY` | A job, reservation or receipt holds the host. |
| `EXTERNAL_SIMULATOR` | An unmanaged Godot process runs there. Wait for its owner to finish. |
| `DISK` | Free space is unknown or too small. |
| `CIRCUIT_OPEN` | This source recently failed twice on that host for infrastructure reasons. |
| `QUARANTINED` | The host has an `UNKNOWN` job. See [recovery](#recovery). |
| `TRANSFER_DEFERRED` | The upload or `run` call failed before a job existed. The same ID retries on the same host. |
| `NO_ELIGIBLE_HOST` | Another refusal; read the listed reasons. |

`MISSING_RECEIPT` marks an interrupted dispatch whose receipt is lost. Preserve the batch and ID and restore the receipt; it is not permission to run the test again.

**Supervisor.** A detached process drives the batch and survives the client. It stops with `NEEDS_OPERATOR`, a `detail` and an `action` when every remaining test has been blocked without change for 15 minutes, or nothing has changed for six hours. Stopping observation cancels nothing. Blocked receipts are observed again at most every five minutes.

**Server lanes.** `sim_test_status` and protocol calls answer while other tools run. The other test tools have their own lane. Simulator tools, including `sim_stop`, run in order, so a stop can wait behind an earlier call. A busy error means the call was not accepted. After input ends, accepted calls finish, but replies have only 0.5 s to drain, so recover durable work by its batch ID or session handle. Use a new JSON-RPC ID for every call; it is separate from `request_id`.

### CLI checked batches

```powershell
python tools/testqueue/testctl.py pool run --platform linux --script res://tests/test_math3d.gd --script res://tests/test_camera_math.gd --require "0 failed"
python tools/testqueue/testctl.py pool snapshot --source PATH
python tools/testqueue/pool_batch.py --config C:/ProgramData/OpenRC/testpool/config.json --manifest batch.json --state batch-state.json --timeout 3600
```

`pool run` freezes one snapshot, prints the batch manifest and state paths, and waits up to `--wait-timeout` seconds (default 3600). It also accepts `--source` and `--timeout`. It cannot pin a host. Its default is `--platform any`, which may select a restricted machine; set the platform or use a manifest.

A manifest has exactly two keys, `snapshot` and `jobs`. Jobs take the same fields as above, but the registry is not consulted: `platform` defaults to `any`, `require` to none and `timeout` to 90.

```json
{"snapshot": "SNAPSHOT_PATH", "jobs": [
  {"script": "res://tests/test_math3d.gd", "platform": "linux", "host": "primis", "require": ["0 failed"], "timeout": 90}
]}
```

Run the same `pool_batch.py` command again to resume the saved IDs. Its own `--timeout` (default 600) bounds observation, not the tests.

| Command (`testctl.py pool ...`) | Use |
| --- | --- |
| `hosts` | Probe every host now. |
| `submit --snapshot PATH --script S [--platform] [--host] [--require] [--timeout]` | One job without a batch. |
| `status JOB`, `wait JOB [--timeout 600]` | Observe one job. |
| `collect JOB [--out DIR]` | Copy and verify its evidence. |
| `recover JOB`, `reconcile JOB [--operator-confirm]`, `remote-reconcile --host H JOB` | See [recovery](#recovery). |
| `gc --host H [--execute]` | See [storage](#operator-storage-and-reconciliation-tools). |
| `deploy --host H [--execute]` | See [agent deployment](#deploy-a-remote-agent). |

Exit status: `run`, `wait` and `pool_batch.py` return 0 only for a pass and 1 otherwise. `submit` returns 3 when no host was eligible and nothing was submitted. Refused commands return 2.

**Placement.** A host is skipped when it is offline, busy or bound to another coordinator, has the wrong OS or engine hash, or lacks disk or memory. Among eligible hosts the pool estimates load, recorded duration, import setup and transfer time. Each remote host runs one job at a time, and pool jobs take the exclusive slot on Windows. Longer expected tests go first. A batch in which every job has a host, or every job names a single OS, works up to four host or OS groups at once; other batches use one group. Refusals back off from 0.25 s to 30 s.

Two consecutive infrastructure failures of one source on a host open a circuit for 600 s, after which one trial may run. Failures caused by the host's own state, such as an external simulator, disk or quarantine, do not count. Pinned jobs ignore the circuit.

`history.json` keeps the newest nine successful durations per host and script. It only ranks hosts and orders work. Older pool code cannot read this format; move the file aside if you roll back.

### Rendered checks on a GPU host

Add `rendering_driver` to a job in any of the MCP calls or a batch manifest:

```text
sim_test_run: {"jobs":[{"script":"res://tests/test_flag_render.gd","platform":"linux","rendering_driver":"vulkan","require":["0 failed"]}]}
```

- The job goes only to a remote host that advertises `graphics`: its `<root>/graphics.json` is valid, the render node is readable and writable, and `weston` is installed. The Windows authority never takes this work. Today that host is `primis`; its [guide](../../docs/tools/primis-testlab.md) covers setup and host-specific failures.
- The import stays headless. The check runs at 1920×1080 in a private headless `weston`, with `--display-driver wayland` and Dummy audio.
- It passes only if the engine's `Using Device` line names the declared adapter. A software renderer, another adapter, a missing line or a compositor failure gives `INFRA_FAILED`. Read `gpu` in the status, `check-gpu.json` and `check-compositor.log`.
- This is a functional check. It does not qualify performance or display behavior.

### Place ordinary checked-runner calls automatically

`tools/godot/run_checked.py` uses the pool when `OPENRC_TESTPOOL_CONFIG` is set in the shell. `OPENRC_TESTPOOL_PLATFORM` overrides the caller's OS. It cannot pin a host.

```powershell
$env:OPENRC_TESTPOOL_CONFIG = 'C:/ProgramData/OpenRC/testpool/config.json'
$env:OPENRC_TESTPOOL_PLATFORM = 'windows'
```

Only headless script calls with the registered engine are routed. They accept `--path <checkout>/app`, `--script` and `--audio-driver Dummy`; any other engine option, or application arguments after `--`, is refused with an error, so unset the variable for those calls. Resource measurements, recognized timing scripts, rendered runs and other engines follow their usual path. Output directory, markers, log limit and warning settings are preserved.

## Local authority on Windows

### Start and stop the authority

Use Python 3.11 or newer in the intended user's logged-in session, with the engine that the checkout pins:

```powershell
python tools/testqueue/testctl.py serve --engine .tools/Godot_v4.8-beta2_win64_console.exe
```

On DEVIL the [watchdog](#watchdog) starts it. Execution is supported only on Windows; on another OS jobs stay queued as `UNSUPPORTED_ADAPTER`.

- State lives in `%PROGRAMDATA%\OpenRC\testqueue`, outside every checkout. To move it, set the same `OPENRC_TESTQUEUE_ROOT` on a local volume for the worker **and every client**. Never put the SQLite database on a network filesystem.
- One worker per machine: a machine-wide lock refuses a second one, even with a different root.
- `serve` enrolls the root. From then on `debugctl`, the MCP simulator tools, GOD TEST, `app/test.sh`, `app/capture.sh`, `app/run-landscape.sh`, `tools/ci/check-local.sh` and the checked runner all submit to it, and refuse to launch while it is down. Machines without enrollment keep their normal behavior.
- To stop or update the worker: run `testctl.py drain on`, let owned sessions close, confirm that `hosts` shows no claims, then stop the process. Interrupting a busy worker leaves claims to reconcile. After a restart, run `drain off`: drain state is saved.

This is cooperation between trusted tools under one account. It does not stop someone from launching the engine directly, and it does not isolate secrets.

### Jobs and session ownership

```powershell
python tools/testqueue/testctl.py hosts --json
python tools/testqueue/testctl.py list --json
python tools/debug/debugctl.py launch --mute
$env:OPENRC_TESTQUEUE_HANDLE = '<job>:<opaque secret>'   # from the launch reply
python tools/debug/debugctl.py look
python tools/debug/debugctl.py stop
```

Every session command, including reads and stop, needs the handle. A bridge port is not ownership. `list` shows the newest 100 jobs and never returns secrets.

- `debugctl launch` waits up to ten minutes for readiness. If the job is still queued it returns `ready: false` with the handle. The request stays queued.
- MCP `sim_launch` returns after acceptance and the server keeps the handle. Poll `sim_session_status` until `ready: true`. `sim_stop` cancels queued or running work, even if the submit reply was lost. A fresh client does not inherit the last session.
- If an MCP launch reply was lost, repeat the same `sim_launch`. Different inputs are refused until the first request is resolved or stopped. For the CLI, use the printed receipt as described below.

Submit a preset directly from a frozen snapshot. The output directory must be new, outside the checkout, and its parent must exist:

```powershell
python tools/testqueue/testctl.py snapshot --out D:/OpenRC/queue-inputs/check-001 --imports
python tools/testqueue/testctl.py submit --preset checked --owner physics-agent --snapshot D:/OpenRC/queue-inputs/check-001 --options '{"script":"res://tests/test_simulation.gd","require":["0 failed"],"timeout":90}'
python tools/testqueue/testctl.py status <job> --json
python tools/testqueue/testctl.py wait <job> --timeout 600
python tools/testqueue/testctl.py result <job> --json
python tools/testqueue/testctl.py cancel '<job>:<opaque secret>'
```

`snapshot` and `submit` also take `--source` (they must name the same checkout). `submit` takes `--request-id` and `--request-secret` to repeat an exact request. `wait` and `result` return 0 only for `PASSED`; errors return 2. `wait` returns at once for `UNKNOWN`. A wait that times out after an observation returns that observation marked `wait_observation: STALE`.

Submission writes a private receipt before the request is sent and prints its path. Keep it:

| Command | After a lost reply |
| --- | --- |
| `testctl.py resubmit RECEIPT` | Finds the accepted job, or submits the identical request. |
| `testctl.py recover RECEIPT` | Finds the accepted job's handle only. |
| `testctl.py cancel-submission RECEIPT` | Cancels the request, even if the first submit is still in flight. |

### Presets

Options are JSON and never a shell command. [presets.py](presets.py) validates them.

| Preset | Accepts |
| --- | --- |
| `checked` | `script`, `require`, `headless` (default true), `workload`, and `settings` (`max_log_bytes`, `warnings_as_errors`, `label`) |
| `debug-session` | `argv` limited to `--headless`, `--mute`, `--verbose`, `--script-profile`, `--import`, `--resolution WxH`, `--render-thread safe\|separate`, then application arguments after `--` |
| `debug-smoke` | `argv` with integer `--seed`, `--steps`, `--cycles` |
| `godtest` | An execution command; no `--manifest`, `--godot`, `--out` or `--snapshot` |
| `suite` | No arguments; the `OPENRC_TEST_PART` and unit-shard environment selects a part |
| `ci` | `quick`, `full` or `release` |
| `capture` | `--group` with one of `core`, `ui`, `quality`, `terrain-atmosphere`, `ground`, `vegetation`, `scenario` |
| `landscape` | `--resolution`, `--rendering-driver`, `--audio-driver Dummy`, `--headless`, `--verbose`, then application arguments after `--` |
| `aircraft-screenshot` | `aircraft`, one catalog ID |

`timeout` is 1–21,600 s, by default 1,800 s for `debug-session` and 3,600 s for the rest. Queued requests do not expire.

`suite`, `ci` and `capture` need a full-repository snapshot. Use their normal scripts, which create it. Presets that need Git history clone it from the submitted checkout, so keep that checkout until the job starts. Set `OPENRC_TESTQUEUE_OWNER` to name the submitter in those scripts.

`python tools/testqueue/entry.py suite` with `OPENRC_TEST_PART` also runs fixed Windows partitions that take no other settings. The [native kernel partitions](../../research/native-kernel/ledger/README.md#managed-windows-campaign) (`nk4-qualify`, `fwu61` and its regimes) and [ground vehicle qualification](../../research/rc-monster-truck/native/README.md#windows-development-with-mingw) (`rcv-qualify`) require the attempt directory to be off `C:`. The suite also supports [`publication-rebind`](../godot/README.md#shaft-and-weather-publication-evidence).

The [RT wing launcher](../../research/performance/raytracing/realism/README.md#windows-wing-and-coverage-run) submits the exclusive `rt-wing` partition or its `rt-vehicles` subset with a frozen research editor. [`rt-club`, `rt-club-timing` and `rt-club-shadows`](../../research/performance/raytracing/realism/README.md#windows-club-and-fin-run) use the regular patch series and the registered official editor. [`rt-club-light`](../../research/performance/raytracing/realism/README.md#moving-ambient-and-wing-comparison) uses the regular editor for both fill settings. `rt-club-ambient` times the flat Off, High and half-strength runs without screenshots. `rt-club-light-cost` runs both sets on an idle host with one import and separate tapes. [`rt-club-bank`](../../research/performance/raytracing/realism/README.md#green-low-sun-bank) compares six Green Paradise flights and a held replay on the regular editor. Each requires an owned rendered attempt on a bulk drive and accepts no extra suite settings or command arguments. The integration client allows up to ten minutes for the authority to verify full repository snapshots for suite, CI and capture submissions. Execution timeouts are separate. Recover the original ticket if the connection is lost.

Use the [Windows experimental package launcher](../graphics/raytracing/README.md#windows-experimental-package) for `rt-package`. This exclusive suite partition takes no command arguments or additional suite settings. It restores Git history, checks the submitted source and engine pair, exports with the custom editor and verifies a fresh copy. The launcher can also stage the [pinned validation archive](../graphics/raytracing/README.md#check-the-paired-editor-and-portable-copy) for F2 and two direct package captures. The registered engine stays unchanged.

The [Windows VR simulator](../vr/README.md#managed-windows-simulator) uses exclusive suite partitions. Use `vr-source` for the 1,200-tick flight and replay, [`vr-cold`](../vr/README.md#check-an-existing-windows-pilot-build) for an existing export, or `vr-simulator` for the full sequence including a new export. All three accept no arguments or extra settings and keep the OpenXR runtime local to the checked processes. Only the full sequence qualifies for pilot packaging.

For a studio still of one aircraft:

```powershell
python tools/testqueue/testctl.py submit --preset aircraft-screenshot --owner aircraft-agent --snapshot D:/OpenRC/queue-inputs/check-001 --options '{"aircraft":"jensen-das-ugly-stik-60","timeout":300}'
```

It passes only when the 1920×1080 PNG and its manifest match the aircraft, commit and capture tool. The snapshot's studio tools must match the running worker; update the worker while idle before you use a newer adapter. The image shows model presentation, not flight or frame rate.

## Parallel and exclusive admission

Every submission and status includes `scheduling`: mode, workload, reason and resource claims. Callers cannot set their own claims.

| Request | Mode |
| --- | --- |
| `godtest`, `suite`, `ci`, `capture`, `landscape` | Exclusive |
| `debug-session`, `debug-smoke`, including headless | Exclusive |
| `checked` with the default `workload: auto`, or rendered | Exclusive |
| `workload: performance`, or a script name containing bench, perf, performance, profile, timing, latency, soak, stress or memory as a word | Exclusive, even if declared functional |
| `checked`, `headless: true`, `workload: functional` | Parallel |
| `aircraft-screenshot` | Parallel |

- An exclusive job waits for **all** managed claims to drain. It then blocks other dispatch through preparation, execution, teardown and evidence collection.
- Jobs start in submission order when feasible. An eligible exclusive job stops younger work from refilling the slots ahead of it.
- One `UNKNOWN` attempt stops new execution on the whole host.
- Rendered work needs an active, unlocked desktop. Losing the desktop fails the attempt and starts its cleanup. The `suite` and `ci` presets count as rendered.
- Declare `functional` only for a reviewed script with no timing or shared-device dependency. Never use it to raise throughput.

`reserve --owner NAME` holds a free desktop for a person and returns a handle; `release HANDLE` ends it. Reservations do not expire, and they also block headless exclusive work. `drain on` stops new dispatch while running jobs finish; `drain off` resumes it.

Each slot type defaults to one. After you measure GPU, memory and disk headroom, raise it with `serve --headless-slots N` (1–8) or `--capture-slots N` (1–4). The authority remembers explicit values in `capacity.json`; pass the flag again to change them.

Exclusivity covers the admitted attempt only. Snapshot creation and verification, unrelated applications and tools launched outside the queue can still disturb timing. Prepare snapshots first and keep the host quiet. Research launchers that call `require_exclusive`, such as `session_baseline.py` and `run_visibility_capture.py`, refuse to run alone on an enrolled host and have no queue adapter. GOD TEST `resume` is refused there too. Report the missing adapter instead of bypassing the queue.

## Results and collection

| Outcome | Meaning |
| --- | --- |
| `PASSED` | Exit success, a complete runner verdict and every required artifact |
| `TEST_FAILED` | The check ran completely and failed |
| `INFRA_FAILED` | The check did not run or its evidence is incomplete, even if the process exited zero |
| `TIMED_OUT`, `CANCELED` | The attempt was stopped |

Read `evidence` (`COMPLETE` or `INCOMPLETE`) and `cleanup` (`CONFIRMED` or `UNCONFIRMED`) as well. `reason_code` separates `IMPORT_TIMEOUT` from `CHECK_TIMEOUT`.

Batches collect evidence automatically. `pool collect JOB_ID` does it for one job and publishes an immutable directory, `results/JOB_ID/collection-<binding>/`. Use the `report`, `log`, `pool_status` or `pool_report` paths it returns; do not guess them. Collection checks declared sizes and hashes, the report, command, markers, log counts and cleanup before it publishes. A repeat revalidates the existing directory. It never starts another test.

- Limits: 128 MiB of declared artifacts, 4,096 files and 4 MiB per JSON file. Links and unsafe paths are refused. Local collection copies `checks/`, `imports/`, `worker.log` and `verdict.json`.
- `diagnostic_only: true` means that evidence was kept from an incomplete attempt. It cannot satisfy a batch.
- Three interrupted collections of one job block further attempts. Inspect the retained `.pending` directories, or collect elsewhere with `--out DIR`.
- MCP status shows cached metadata (`CACHED_METADATA`). Resuming a batch or running `pool collect` rechecks the files.

`stage_seconds.placement` includes preflight, archive preparation and transfer; `transfer` is already inside it.

## Recovery

Start with `sim_test_status` or `pool status JOB_ID`, and follow `next_action`. Preserve the receipt and evidence.

| Situation | Action |
| --- | --- |
| Lost reply or stopped supervisor | `sim_test_recover`, or repeat the same `pool_batch.py` command |
| `TRANSFER_DEFERRED`, `WAITING` | None. The same ID retries. |
| `SUBMISSION_UNCONFIRMED`, `UNKNOWN` on a pool job | `pool recover JOB`. It asks the original host first and replays only the identical request there. |
| A receipt that never reached execution still reserves a host | `pool reconcile JOB` |
| Remote host `QUARANTINED` | `pool remote-reconcile --host H JOB` |
| Local host `QUARANTINED` | `testctl.py reconcile HANDLE`; see [below](#local-quarantine) |
| `REJECTED` | Fix the cause and submit a new request |
| `recovery_required: true` | `sim_test_recover`; old records need to be observed again |

Batch state is version 2. Older supervisors refuse it; do not downgrade the file. The authority database upgrades from schema 1 to 2 in place; drain before upgrading and keep the root.

<a id="destination-binding-and-settlement-tq-07-a1a2"></a>
### Destination binding and settlement

Each receipt binds its host ID, whether it is local, and for a remote host the root, SSH alias and store identity. You can edit other hosts or settings in `config.json` while jobs run. A change to the receipt's own `root`, `ssh` or `local` value is refused, naming the field; restore it to recover the job. An SSH alias may change only if the same store identity is proved again. `state_root` cannot change under a running pool. Loaded configurations are kept in `<pool root>/config-history/`.

A receipt that reserves a host is released only with proof:

- **Interrupted preparation** becomes `TRANSFER_DEFERRED` and retries. Receipts from old coordinators wait one hour first.
- **Refused by the Windows authority**, or unconfirmed there for ten minutes: the authority records a durable tombstone, and the row ends `REJECTED` with `LOCAL_SUBMIT_REFUSED`.
- **Never confirmed by a remote host** for ten minutes: if the host does not know the ID, its agent writes a tombstone (`fence`) so that the job can never start later. A transport error, another store or an agent without `fence` settles nothing.
- **Accepted, but forgotten by a remote host**: settled as `HOST_REBOOTED_FORGOTTEN` only when the machine identity, boot token, uptime and clock all prove a later reboot and the ID is fenced. The evidence is lost; run the test again.

`pool reconcile JOB` applies the same proofs on request. If a remote host has no record and cannot fence the request, it needs `--operator-confirm`, after a person has checked that no dispatch is in flight. It never releases an accepted or observed request.

### Remote quarantine

A remote job whose supervisor disappears after its process was released becomes `UNKNOWN` and quarantines the host. If the agent can prove that the stage never launched, it settles as `INFRA_FAILED` with `SUPERVISOR_LOST`. After a reboot the watchdog settles it as `HOST_REBOOTED`.

`pool remote-reconcile` releases it after a reboot, or on the same boot only when the host lock is free and no process remains in the recorded process group. It refuses otherwise.

### Local quarantine

When `serve` starts, it settles attempts that already carry proof (`reason_code: WORKER_RESTART`): the machine rebooted, or the launch record was never written. Every other `UNKNOWN` stays, and `hosts` reports `condition: QUARANTINED` with `quarantined_attempts`.

1. `testctl.py reconcile HANDLE` requires a reboot since the recorded boot. On the same boot it accepts only an attempt interrupted during preparation, on a drained worker, with nothing but the copied source and manifest in its directory.
2. Otherwise reboot the host normally and reconcile again.
3. If the owner explicitly accepts the remaining uncertainty for this attempt, drain, wait until nothing executes, then run `testctl.py abandon HANDLE --reason "owner request"`. The recorded launch process must have ended, its Job Object must be absent and no journal may be pending; an access error refuses the release. The result stays `INFRA_FAILED`, `cleanup: UNCONFIRMED`. Ask each time. Then run `drain off`.

### Read authority health

`hosts` reports `condition`, scheduler state, claims, `queued`, reservation, occupancy, free storage, `pending_quarantines`, `pending_journals` and `journal_errors`.

- `DEGRADED` with pending journals means that storage is failing or slow. Running processes keep their deadline and are not killed for it; writes are retried. Let the journal recover first.
- `claims: null` means unknown, not empty. `READY` does not mean free: read claims, queue and reservation too.
- `WORKER_BUSY` means that the lock was busy for 25 s and nothing changed. Observe again.

## Storage

The pool and the snapshots keep a 512 MiB reserve and refuse work that does not fit. They never delete unrelated data to make room.

<a id="send-only-missing-files-tq-07-e4a"></a>
### Send only missing files

A remote host that advertises `content-store` keeps files under `<root>/store/`, named by SHA-256. The coordinator sends only the missing ones and a manifest. The job copies its private tree from the store and verifies every file. Other hosts receive an archive.

The store is pruned after every job and by `pool gc`: above 4 GiB, down to 3 GiB, least recently used first. Files that an unfinished job names, or that were used within the last hour, stay. `<root>/cache-bounds.json` and `facts.store_gb` in `sim_fleet` show its size. `STORE_MISSING` means that a file was pruned before the job existed; the same ID sends it again.

### Remote import cache

The first import on a host is cold and slow. The import has its own budget, separate from the job's `timeout`: 900 s on a remote host and 600 s on Windows.

Each remote host keeps the last complete import per engine in `<root>/import-cache/<engine sha256>/` and copies it into the next job. Godot still checks every asset and reimports what changed. A cache fault never fails a job; `import_cache` in the status reports it. A cache unused for 14 days is removed, except the most recently used one and those of unfinished jobs. To reclaim it by hand, remove `<root>/import-cache` on an idle host.

Remote jobs also drop each `app/native/**/*.gdextension` that has no library for that OS and architecture, and list them under `native_adaptation`. The app then uses its GDScript reference, so such a run is not native evidence.

### Storage after a remote checked job

A batch reclaims each remote job as soon as its evidence is collected and verified (`storage_reclaim` in the row). A refusal leaves the job for the next sweep.

`storage_cleanup` in a job's status is separate from process `cleanup`. It is normally `SKIPPED`, because inputs are hard links or store copies. If the host had to copy the archive, it can be `PENDING`, `RECLAIMED` or `ABSENT_AFTER_INTENT`. To retry one `PENDING` job, run this on that POSIX host with the values from its status:

```sh
printf '{"request_id":"%s","payload_sha256":"%s"}\n' "$TQ_REQUEST_ID" "$TQ_PAYLOAD_SHA256" | \
  python3 "$TQ_REMOTE_AGENT" reclaim-input --root "$TQ_REMOTE_ROOT"
```

A wrong digest returns `CONFLICT` and a busy host `BUSY`. It touches no other job.

### Operator storage and reconciliation tools

All of these are dry runs without `--execute`. They never remove `UNKNOWN` or unconfirmed work, receipts, verdicts, logs, reports or collected results.

```powershell
python tools/testqueue/retention.py --details            # what could go, and why the rest is held
python tools/testqueue/local_gc.py                       # source copies of passed local attempts
python tools/testqueue/testctl.py pool gc --host primis  # reclaimable jobs on one remote host
python tools/testqueue/fleet_report.py --days 7          # read-only pool statistics; --json FILE
```

- **`retention.py`** removes the `source` copy of finished `checked` and `debug-session` attempts, and snapshots and archives that no unfinished work names. It waits `--min-age-hours` (default 24, at least 1). An unfinished request that has not changed for `--stale-request-hours` (default 72, at least 24, 0 disables) no longer holds its snapshot. An unreadable pool receipt holds every pool input. `--execute` writes a journal under `<pool root>/retention/` and checks every reference again before removal. `--no-pool`, `--queue-root` and `--pool-config` narrow the scope. Do not delete snapshot or attempt directories by hand.
- **`pool gc`** first collects and verifies each finished job on the coordinator. A complete pass then loses its source and archive copies. A failure loses only bytes that the host can prove are reproducible; everything the run wrote stays as `retained_residue`. Attempts reconciled by an operator keep their source. It then prunes incoming archives older than an hour and both caches. A refused job is not asked again for 24 h, or ten minutes if the host was only busy.
- Placement runs `pool gc` by itself for a remote host refused with `INSUFFICIENT_DISK`, normally at most every 20 minutes, with a journal in `retention/auto-gc-<host>.json`.
- The authority removes its own source copy at once after a complete passed check, a canceled check or a finished session. A failed check keeps it for diagnosis until retention.

For a read-only size inventory of a directory, use [`storage_audit.py`](../godot/README.md#process-ram-io-and-storage-pt1h-r4).

<a id="bulk-storage-off-c-tq-07-d4"></a>
### Bulk storage off C:

State, receipts, logs and collected evidence stay on `C:`. Put the large, reproducible part on another local volume:

| Bulk | Setting | Takes effect |
| --- | --- | --- |
| Attempt workspaces and local snapshots | `<authority root>/bulk-root.json`: `{"path": "F:/OpenRC/testqueue-bulk"}` | Clients at once; the authority on restart |
| Pool snapshots and archives | `"bulk_root": "F:/OpenRC/testpool-bulk"` in the pool configuration | When each pool process starts |

- Existing work stays where it was and is still found. Retention scans both places.
- If the path is a network share or its volume is absent, bulk falls back to `C:` and testing continues. Check free space there.
- Shell presets (`suite`, `capture`, `landscape`, `ci`) from trees older than this feature keep their workspace on `C:`.
- An attempt's logs live on the bulk volume until they are collected. If that volume is missing after a restart, its attempts stay quarantined until an operator reconciles them.

## Operate the pool

The coordinator's `config.json` names `state_root`, `engine_version`, optional `bulk_root`, and `hosts`. Each remote host has `id`, `ssh`, `root`, `python`, `agent`, `engine`, `engine_sha256` and optional `transfer_bytes_per_second`; the Windows authority has `id` and `local: true`. Use one pool root per physical host for every client. Keep configuration and runtime copies out of Git.

### Watchdog

`watchdog.py` runs on DEVIL from the `\OpenRC\TestWatchdog` logon task with `--loop --interval 60 --serve-engine <pinned console engine>`. Each pass:

- resumes recent MCP requests that lost their supervisor (changed within `--max-age-hours`, default 6; at most six resumes per request in a day), and reports older ones as stale without resuming them;
- wakes a `NEEDS_OPERATOR` request only when a recorded placement refusal is now satisfied;
- starts the authority if it does not answer and its lock is free;
- settles reserving receipts with the [proofs above](#destination-binding-and-settlement-tq-07-a1a2), and observes receipts that no batch has read for an hour;
- asks quarantined hosts every ten minutes to settle jobs that a reboot ended, and refreshes host reachability;
- runs retention hourly, or every 15 minutes below 25 GB free, with a **2 h** age floor. A failed attempt's `source` copy can therefore go two hours after it finished; its logs and reports stay.

It never submits, cancels or force-releases work. The last pass is in `<pool root>/watchdog.json`. Restart the task after updating its code:

```powershell
python tools/testqueue/watchdog.py --dry-run
Stop-ScheduledTask -TaskPath \OpenRC\ -TaskName TestWatchdog; Start-ScheduledTask -TaskPath \OpenRC\ -TaskName TestWatchdog
Unregister-ScheduledTask -TaskPath \OpenRC\ -TaskName TestWatchdog   # remove
```

### Host reachability

Two failed probes at least 5 s apart make a remote host `OFFLINE`; one good probe brings it back. An offline host is checked after 15 s, 30 s and then every 60 s. Between checks, placement and `sim_fleet` answer from `<pool root>/fleet-health.json`. `pool hosts` and `sim_fleet` with `refresh: true` always probe. Changes are logged in `fleet-events.jsonl`.

SSH calls use `BatchMode`, strict host-key checking and an 8 s connect timeout, so an unknown host key or a missing key shows up as offline.

### Deploy a remote agent

```powershell
python tools/testqueue/testctl.py pool deploy --host linux            # dry run: compare digests
python tools/testqueue/testctl.py pool deploy --host linux --execute  # install, verify, or roll back
```

`deploy` installs `remote_agent.py`, `processes.py` and `common.py` together, and only the bytes on `origin/main` (or `main` if that ref is missing). It needs an idle host, keeps `<file>.prev-<timestamp>`, and restores the previous files if the host does not report the expected digest. `sim_fleet` shows `runtime: current`, `behind` or `unknown` and a `facts` summary for each host.

### One coordinator per host

`deploy --execute` also binds the host's store to this pool's ID. A bound host refuses `run`, `fence` and `gc` from any other coordinator with `FOREIGN_COORDINATOR`, before anything runs. Use the shared pool through the MCP; a private configuration cannot run jobs on a bound host. To move a host, remove `<root>/coordinator.json` there only after the old coordinator has no open work on it.

## Verification

Set `TEMP`, `TMP` and `TMPDIR` to a local volume with free space. On an **enrolled** workstation also point `OPENRC_TESTQUEUE_ROOT` at a fresh, empty private directory; otherwise the fixtures use the real authority and fail.

```powershell
python -m unittest tools.testqueue.test_pool_mcp tools.debug.test_mcp_server   # MCP batches
python -m unittest discover -s tools/testqueue -p 'test_*.py'                  # queue and pool
python -m unittest discover -s tools/debug -p 'test_*.py'                      # debug bridge
python -m unittest -v tools.testqueue.test_native                              # opt-in, real desktop
```

The last command needs `OPENRC_TESTQUEUE_NATIVE_ENGINE` (the pinned console executable), a fresh `OPENRC_TESTQUEUE_ROOT`, an unlocked desktop and no other Godot process. It runs two real 1920×1080 sessions and stops only its own. The `Windows test queue regressions` workflow runs the fixtures on a hosted runner, not that campaign.

## Limits and traps

- A snapshot copies and verifies each file and checks for changes, but it is not an atomic view of several files. Coordinate with other writers, or pass `source` for a clean worktree.
- Containment covers child processes. Work started through an external broker or service is outside it. On POSIX hosts it is a cooperative process group.
- Background helpers start without a console window. Do not use `DETACHED_PROCESS` for a supervisor: its children then open visible windows. Simulator windows stay visible.
- Per-host disk checks are estimates, not reservations; two copies can still compete for the same space.
- Queue results prove what the script checked. They do not qualify physics, GPU, performance or radio behavior.
