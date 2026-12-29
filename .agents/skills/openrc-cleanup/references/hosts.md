# Host notes for cleanup

Where leftovers collect on each kind of machine, and what went wrong there before. [Choose a host](../../../../docs/tools/test-hosts.md) owns the machine list, SSH aliases and access rules. Paths change, so confirm them with a listing.

## Every host

- **SSH can drop.** Exit code 255 can also mean that the connection broke while the command ran. Check the state on the host before you repeat a deletion.
- **Run long deletions in the background** with a log on the host.
- **Large scans are slow.** Split them by folder, three or four at a time, at low priority (`nice -n 19`, and `ionice -c 3` on Linux). Do not run `du` or `git grep` over everything.
- **Leave the folder first.** A shell or editor inside a target keeps it in use.
- **Plain `git status` rewrites `.git/index`.** Use `git --no-optional-locks` for your own checks.

## Windows (DEVIL)

**Look in:** `OpenRC\scratch` and `openrc-*` folders on each data drive, `%TEMP%`, `C:\Development` for extra checkouts, Downloads, and each drive's recycle bin.

**Keep:** the main checkout that runs the queue worker, `C:\ProgramData\OpenRC`, the queue and pool bulk roots, `OpenRC\tools`, `nk-toolchain` and the pinned engine in the ray-tracing lane. [Storage rules](../../../../docs/TOOLS.md#scratch-and-caches) say where new files belong.

- SSH opens `cmd`. Run the script with the installed Python:
  `ssh HOST "D:\OpenRC\tools\python312\tools\python.exe -I - inventory D:\OpenRC\scratch" < cleanup.py`
- PowerShell reading a multi-line script from standard input can do nothing and report no error. Use `-EncodedCommand` with UTF-16LE base64, up to about 8 KB, or send Python.
- Paths over 260 characters need the `\\?\` prefix. Junctions can lead outside the folder. The script handles both.
- If `links` reports WinError 448 at a junction, inspect its target with `os.readlink` and check the mounted drives. A missing drive can leave the main checkout's `app\.godot` unreachable. Preserve the junction. Check sibling trees separately and leave any possible dependency alone.
- If `testctl.py list --json` exceeds the protocol limit, open the worker's `queue.sqlite3` in SQLite URI mode `mode=ro`. Count jobs and attempts by state and check claims. Recheck between batches because the worker can start another benchmark. Use the [queue tools](../../../../tools/testqueue/README.md#operator-storage-and-reconciliation-tools) for all reclamation inside its stores.
- **Recycle bin:** `space` lists the OpenRC entries. Each `$I…` file holds the original path of the matching `$R…` item. Remove only pairs that came from OpenRC. Do not empty the bin.
- **Scheduled tasks** can outlive their run folder. Check `schtasks /Query /FO LIST /V` for `openrc` and read the action before `schtasks /Delete /TN NAME`.

## Linux development VM (Megatrón)

**Look in:** the repository's `tmp/` and `output/`, old agent scratchpads and `openrc-*` in `/tmp`, `/var/tmp/openrc-*`, `~/.cache/openrc*`, and extra checkouts in the home folder.

**Keep:** `references/`, `ULTRASTICK/`, `~/Videos/OpenRC`, trailer edit sources, and `app/.godot` while a session is open.

- The disk is slow, and this VM takes light work only.
- Run `git worktree list --porcelain` before scanning. Release trees can sit inside `tmp/` and an editor can pre-create a full checkout under `~/.local/share/kilo/worktree-pool/`. A detached HEAD can still belong to a session. Check the editor's reservations, ignored files, worktree locks and commit reachability. Preserve registered trees unless their retirement is authorized. Use Git through the cleanup tool on the exact worktree, never its parent.
- Inspect only scratchpads attributable to this project. Agent scratch directories such as `/tmp/claude-*/s/*/scratchpad` can mix generated frames, scripts and source documents. Compare downloads against retained copies before deleting duplicates. Keep session history, editor state and `~/OpenRC-evidence`.
- A headless Godot with parent PID 1 can still write a flight log. Check its command, `/proc/PID/cwd`, open files and log growth. Keep the session and its dependencies. A sibling export may be independently disposable.
- `/tmp` also holds the sockets and scratch of live sessions. Match names; do not clear it.
- Other projects keep containers and caches here. They are out of scope.

## Linux GPU hosts (Uranio, Primis, Megatrón's GPU guest)

**Look in:** the guest's OpenRC work folder, its `/root` and `/var/tmp`, and `/var/tmp/openrc-*` on the parent node.

**Keep:** engines, tools, virtual environments, the test pool, baselines that a current comparison uses, benchmark locks and thermal guards.

- Work inside the verified OpenRC guest. The parent node also runs other services, so touch only `openrc-*` files there.
- Pipe the script through the node: `ssh NODE 'pct exec CTID -- python3 -I - inventory /srv/openrc' < cleanup.py`. Verify the guest number first ([Linux SSH](../../../../docs/tools/linux-ssh.md)).
- Deleted files can still fill the node's thin pool. See [space that did not come back](commands.md#space-that-did-not-come-back).
- Snapshot copies often have their own `.git` without a remote. Check [what needs saving](commands.md#recovery-from-test-copies) before considering `--saved`.

### Uranio

Use the [configured route](../../../../docs/tools/test-hosts.md#dispatch-and-ssh). Confirm the node, CT number and GPU before touching scratch. The GPU tool may be available only on the node. Check the guest's device information separately.

```sh
ssh -T uranio-pve 'hostname; pct status 603; pct df 603; df -B1 /var/tmp; nvidia-smi --query-gpu=name,utilization.gpu --format=csv'
ssh -T uranio-pve 'pct exec 603 -- bash -s' <<'GUEST'
hostname
head -n 1 /proc/driver/nvidia/gpus/*/information
df -B1 / /srv/openrc /home/openrc /tmp /var/tmp
findmnt -T /tmp
lslocks -o PID,COMMAND,MODE,PATH
ps -C flock -o pid,etime,args
GUEST
```

- **Guest disk.** Inspect both `/srv/openrc` and `/home/openrc`. A single experiment can hold several source trees, each with its own imports, exports and GodTest snapshots. Run `inventory` on these roots without a name filter once the host allows scans. A root shell's `space` report covers root's home caches only.
- **Live dependencies.** Include waiting jobs on `/var/tmp/openrc-testqueue/pool.lock`. Look for [incoming links](commands.md#incoming-links) from their scratch directories before retiring a source tree. A ray-tracing run in `/tmp` has borrowed an older boat project's entire import cache. Recheck after other agents start new runs.
- **RAM.** When `/tmp` is tmpfs, deleting files there relieves memory pressure. It adds no free bytes to the root disk. If Godot vanished, compare the guest's available memory and cgroup memory events with time-stamped kernel OOM messages on the node. Match the container, time and PID before attributing a failure. A cumulative kill count cannot identify the run.
- **Parent disk.** Check only task-owned `/var/tmp/openrc-*` staging directories, including [release downloads](commands.md#release-downloads). Measure the parent filesystem separately. Leave locks, other guests and service storage alone.
- **Physical allocation.** Compare `pct df 603` with `lvs -o vg_name,lv_name,lv_size,data_percent,metadata_percent` for the guest volume and its thin pool. If freed blocks remain allocated, [trim on the node](commands.md#space-that-did-not-come-back) during an idle window. Check guest reservations, the node's benchmark lock, backups and migrations again immediately beforehand. Defer if busy. Verify guest status and both readings afterward. Trim can return blocks freed earlier, so report it separately.

## macOS (Ángela, and Ángel with permission)

**Look in:** `~/OpenRC-m1-work` and isolated test profiles in `~/Library/Application Support/Godot/app_userdata`.

**Keep:** the pinned engine, which can sit inside an old-looking campaign folder, `~/OpenRC-m1-tools`, `~/OpenRC-testpool` and the profile `OpenRC Simulator`. To clean test profiles, pass `app_userdata` as the root and choose the profiles by name; the script always refuses the player's.

- Both are personal computers. Stay inside the OpenRC folders.
- Engine paths change. Find the one that the pool and other sessions use before deleting a campaign ([workspace and tools](../../../../docs/tools/macos-m1.md#2-workspace-and-tools)).
- APFS clones make `du` count the same data many times. One cleanup listed 165 GB and freed 22 GB.
- `tar` over SSH is slow for many small files. Compress on the Mac first, in a few parts, with `COPYFILE_DISABLE=1 tar --no-xattrs -cJf`. Test each part with `xz -t` and list its contents after the copy.
- Use `/usr/bin/python3`. BSD `stat` and `find` options differ from Linux.
