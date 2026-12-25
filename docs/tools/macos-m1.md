# Shared M1 Macs

How to reach the two test Macs, prepare an isolated workspace, run native checks and bring the evidence back. The [Apple plan](../plans/apple-silicon-performance.md) owns targets and acceptance, and the [M1 evidence](../research/desktop-delivery-investigations/DT-MAC-02/README.md) owns measurements.

For an independent headless test, use the [test pool](../../tools/testqueue/README.md#automatic-multi-host-checked-tests) with `"platform":"darwin","host":"angela"`. It transfers the source, runs the test and collects the result. The steps below are for rendered sessions, native builds and performance work.

## Select the Mac first

Both are MacBookAir10,1 machines with an M1, 8 GiB and no fan.

| Mac | SSH alias | Account | Rule |
| --- | --- | --- | --- |
| **Ángela** (`ANGELA_AIR`) | `openrc-m1-angela` | `gius` | First choice for builds, tests, visible runs and benchmarks |
| **Ángel** | `openrc-m1-angel` (also `openrc-m1`) | `g` | The owner's workstation. [Ask first](test-hosts.md#using-ángel) |

Compare a baseline and its candidate on the same physical Mac.

## 1. Connect

The aliases are configured on the Linux development VM and the Windows workstation:

```sh
ssh -T openrc-m1-angela 'id -un; hostname; uname -sm; sw_vers -productVersion; pmset -g batt; df -h /System/Volumes/Data'
```

Expect `Darwin arm64`. Check that nobody else is using the Mac before you start.

The aliases use a dedicated key, strict host-key checking and no agent forwarding. Keep the existing keys, and keep them out of Git, reports and source snapshots. For a new client, ask the owner to authorize its own key, and compare the host fingerprint with this command run on the Mac:

```sh
ssh-keygen -l -E sha256 -f /etc/ssh/ssh_host_ed25519_key.pub
```

If a host key changes, stop and verify the Mac with the owner.

## 2. Workspace and tools

Create a new directory for each task under `~/OpenRC-m1-work/<task-id>/`. Tool paths change as old campaigns are cleaned up, so find what is there before downloading anything:

```sh
ls -d ~/OpenRC-m1-tools/venv-*/bin/python
find ~/OpenRC-m1-work -maxdepth 7 -path '*Godot.app/Contents/MacOS/Godot'
```

- **Engine:** the version must match the [getter's pin](../../app/get-godot.sh). Check it with `--version` and `codesign --verify --deep --strict` on the app bundle.
- **Python:** use a native ARM64 Python 3.11 or newer. The system Python 3.9 is too old for some tools. Reuse the environment in `~/OpenRC-m1-tools`, which includes psutil.
- **Compiler:** the Apple command line tools are under `/Library/Developer/CommandLineTools/`.

## 3. Send the source

Check the space first. The source snapshot takes several gigabytes, and the research copy, imports and captures need more:

```sh
M1=openrc-m1-angela
M1_COMMIT="$(git rev-parse --verify HEAD)"
git ls-tree -r -l "$M1_COMMIT" | awk '{b += $4} END {printf "Tracked payload: %.2f GiB\n", b/1073741824}'
ssh -T "$M1" 'df -h /System/Volumes/Data'
```

Then send a committed snapshot. This excludes uncommitted and ignored files:

```sh
M1_TASK="m1-$(date -u +%Y%m%dT%H%M%SZ)"
M1_WORK="OpenRC-m1-work/$M1_TASK"
(
set -euo pipefail
test ! -s "$(git rev-parse --git-path info/attributes)"   # local attributes would change the exported bytes
mkdir -p "tmp/$M1_TASK"
printf '%s\n' "$M1_COMMIT" > "tmp/$M1_TASK/source-head.txt"
: > "tmp/$M1_TASK/empty-attributes"
ssh -T "$M1" "mkdir -p OpenRC-m1-work && mkdir '$M1_WORK'"
GIT_ATTR_NOSYSTEM=1 git -c core.attributesFile="$PWD/tmp/$M1_TASK/empty-attributes" \
  -c core.autocrlf=false -c core.eol=lf -c tar.umask=0022 \
  archive --format=tar "$M1_COMMIT" | ssh -T "$M1" "tar -xf - -C '$M1_WORK'"
scp "tmp/$M1_TASK/source-head.txt" "$M1:$M1_WORK/"
)
```

- **From Windows,** write the archive with `git archive --output=…` and copy it with `scp`. PowerShell pipes corrupt binary data.
- **For uncommitted work,** send the reviewed diff separately and keep its file hashes, so that the result names the exact bytes tested.
- **When space is short,** `cp -cR` makes an APFS clone of an older workspace. Compare every file with an export made with the same Git settings. Raw blob hashes are not enough, because the aircraft data uses CRLF line endings.
- **A snapshot is not a checkout.** `app/test.sh` and the [companion re-bind](../../tools/companions/README.md) need a real clone. In that clone, turn off Git's automatic cleanup (`gc.auto 0` and `maintenance.auto false`, both with `--local`).

## 4. Import and test

In a shell on the Mac:

```sh
cd ~/OpenRC-m1-work/<task-id>
M1_PY=<python from section 2>
export OPENRC_GODOT=<engine from section 2>
M1_APP="$PWD/tmp/research/app"
(
set -eu
"$M1_PY" research/aircraft-editor/build_descriptors.py --check
"$M1_PY" tools/godot/macos_preflight.py --godot "$OPENRC_GODOT"
"$M1_PY" tools/graphics/prepare_research.py --dest tmp/research
"$M1_PY" tools/godot/run_checked.py --out-dir tmp/checks --label m1-import --timeout 600 -- \
  "$OPENRC_GODOT" --headless --path "$M1_APP" --audio-driver Dummy --import
"$M1_PY" tools/godot/run_checked.py --out-dir tmp/checks --label m1-frame-tests --timeout 90 -- \
  "$OPENRC_GODOT" --headless --path "$M1_APP" --audio-driver Dummy --script res://tests/test_frame_samples.gd
)
```

Read each `report.json`: Godot can print script errors and still exit zero.

If there is no usable engine, run `git init -q .` in the snapshot and then `bash app/get-godot.sh`. The getter needs a Git root for its cache. `source-head.txt` still identifies the source.

The [research copy](../../tools/graphics/README.md#isolated-mac-renderer-trials-dt-mac) gives the project its own name. On macOS this is what keeps the test away from the player's settings and radio calibration, because `--profile` does not redirect `~/Library`. Its `assets/` folder links to the snapshot, so leave the snapshot unchanged during a comparison.

## 5. Inspect the visible app

The Mac must be logged in, awake and unlocked. Use the [debug bridge](../../tools/debug/README.md#quick-start) on the Mac itself:

```sh
"$M1_PY" tools/debug/debugctl.py launch --app "$M1_APP" --resolution 2560x1600
export OPENRC_DEBUG_BRIDGE='<port printed by launch>'
"$M1_PY" tools/debug/debugctl.py look
"$M1_PY" tools/debug/debugctl.py stop
```

Each SSH call is a new shell, so pass the port every time.

**Checks and pictures without disturbing the screen.** A rendered test can run in a window outside the desktop. macOS holds back each frame of a window that nobody sees, so turn vertical sync off, or a check of 6 seconds takes 5 minutes:

```sh
"$OPENRC_GODOT" --path app --disable-vsync --position 6000,6000 --resolution 320x180 \
  --rendering-method mobile --rendering-driver metal --script res://tests/<name>.gd
```

This suits pixel checks, captures and GPU timers that compare two versions. It does not replace a visible flight.

## 6. Performance, evidence and cleanup

| Need | Tool |
| --- | --- |
| Hardware, engine and display identity | [Mac preflight](../../tools/godot/README.md#native-apple-silicon-setup-and-preflight-dt-mac-02a) |
| CPU and memory during a run | [Resource sampler](../../tools/godot/README.md#process-ram-io-and-storage-pt1h-r4) |
| Temperature, power and memory pressure | [Host companion](../../tools/godot/README.md#optional-macos-host-state-companion-dt-mac-02e) |
| Repeatable flight | [Sustained fixture](../../research/performance/README.md#repeatable-active-flight-dt-mac-03) and [long captures](../../research/performance/README.md#long-continuous-captures-dt-mac-02b) |
| Renderer comparison | [Graphics ladder](../../research/performance/graphics_ladder/README.md) |
| Native physics kernel | [Native evaluator guide](../../research/native-kernel/README.md) |
| Signed package | [Release tools](../../tools/release/README.md) |

- **Keep the game visible and focused.** Switching Spaces, minimizing or locking the screen invalidates the run. Repeat it instead of relaxing the check.
- **Run on AC power** and record temperature. Without a fan, the Mac can slow down within a two-minute flight. `caffeinate -dis <command>` keeps it awake for one command.
- **Keep imports, transfers and profilers outside the measured interval.**
- **Compare the wall time per frame.** Metal's timers for each viewport overlap on this GPU, so their sum is not the frame time.
- **Record the display.** The target is the built-in 2560×1600 panel at native pixels. A mirrored external monitor changes the output size, so record the requested, reported and internal sizes separately.

Bring back the complete output with its receipts, and check the hashes after the copy:

```sh
scp -Cr "$M1:$M1_WORK/tmp/checks" "$M1:$M1_WORK/tmp/macos-preflight" \
  "$M1:$M1_WORK/tmp/research/research-preparation.json" "tmp/$M1_TASK/"
```

Then stop only the processes you started and delete only your own task directory. Leave other campaigns, the owner's checkout and profile, and the SSH keys in place.

## Connection and launch failures

| Symptom | Next check |
| --- | --- |
| Timeout | Check `tailscale status`, then try once more. Ask the owner to wake the Mac if it stays offline |
| Connection refused | On the Mac: System Settings → General → Sharing → Remote Login |
| Permission denied | Inspect the alias with `ssh -G`, then check the key's permissions (0600) and the Mac's `authorized_keys` |
| SSH works but no window opens | Confirm that the desktop is logged in and unlocked |
| The capture pauses or draws nothing | Restore focus and visibility, then start a new capture |
| Import or copy fails | Read the checked log and `df -h`. Keep the partial result until you know the cause |
