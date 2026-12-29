---
name: openrc-cleanup
description: Find and safely delete old OpenRC leftovers on our Windows, Linux and macOS machines. Free disk space, clean scratch folders, caches, worktrees, test copies and recycle bins, and save unique work first.
---

# Clean our machines

Delete an OpenRC leftover only when it has been idle for **48 hours**, nothing uses it, and everything unique in it is saved somewhere else. Apply an owner's age exception only within the scope they authorize. Never assume a standing waiver. The CLI enforces a 48-hour floor. Keep its checks intact and report any blocked targets separately.

A request to clean one machine covers old, reproducible OpenRC material on that machine. It does not cover other projects, personal files, another machine or another session's work. [Ángel needs permission first](../../../docs/tools/test-hosts.md#using-ángel).

[`cleanup.py`](scripts/cleanup.py) does the checks. It needs Python 3.9 and runs on a host without being installed, because it can be piped over SSH. Read the [host notes](references/hosts.md) before the first command on a machine. For caches, logs, Git, or space that did not come back, use the [command guide](references/commands.md).

## Procedure

### 1. Look, without changing anything

1. Check that nobody is working there: `sim_fleet`, running Godot, Blender and build processes, and other agents' sessions. Do not scan a disk during a benchmark. If another session uses the host, agree on which folders are theirs and on a time window. Stop when the window ends.
2. Record available bytes on each affected filesystem. If the disk is nearly full, start with a small batch of verified exports or caches to make room for recovery copies. Keep the inventory outside the targets.

```sh
S=.agents/skills/openrc-cleanup/scripts/cleanup.py
python3 $S space
python3 "$S" inventory tmp
python3 "$S" inventory /tmp /var/tmp --match 'openrc|godtest'
ssh HOST 'python3 -I - inventory /path/to/scratch' < $S
```

`space` reports free space, tool caches, trash, snapshots and deleted files that are still open. `inventory` reports each entry as `OLD`, `RECENT`, `IN-USE`, `PROTECTED`, `LINK` or `ERROR`, with its size, Git state and files worth a look. `OLD` means old, not safe to delete. Entries in its `PROTECTED` list are not scanned.

### 2. Classify

| Usually reproducible | Keep, or ask the owner |
| --- | --- |
| Source snapshots, exports and import caches (`app/.godot`) | Unpushed commits, uncommitted edits, stashes |
| Isolated test profiles and old run output | The player's profile, `app_userdata/OpenRC Simulator` |
| Transfer archives and bundles whose commits are in the repository | `.blend` files, original art, recordings, finished videos and their edit sources |
| Clean, pushed worktrees and clones | Evidence and measurements, above all when a tracked document cites them |
| Packages that are still on GitHub Releases | `references/`, `ULTRASTICK/`, `kept-*` folders, personal documents |
| Compiler and package caches | Toolchains, pinned engines, the main checkout, anything from another project |

Open what you do not recognize. A folder name does not prove what is inside. Search the documentation for citations with limited paths, for example `git grep -n 'tmp/NAME' -- docs research tools`.

**Check who else depends on the folder.** A live experiment can borrow another project's assets and `.godot/imported` even between runs. Check [incoming links](references/commands.md#incoming-links) from active and queued projects, including those on a different mount. Protect the shared source and clean only independent siblings.

**Use the owning tool.** For standalone GodTest snapshots follow [GodTest cleanup](../openrc-godtest/SKILL.md#retire-a-standalone-snapshot). The queue and pool have [their own tools and age rules](../../../tools/testqueue/README.md#operator-storage-and-reconciliation-tools). Never delete their snapshots, attempts or jobs by hand. For release downloads, [verify the published copies](references/commands.md#release-downloads) first.

### 3. Prove what is unique

List what a folder holds on the host, and compare it with the repository here:

```sh
git fetch --all
ssh HOST 'python3 -I - hashes /path/to/folder' < $S > held.txt
python3 $S missing --repo . < held.txt
```

`missing` prints commits and files that no branch, tag or stash contains. It rejects a listing that was cut off. It ignores Windows line endings, `.godot` and `__pycache__`. Generated `.import` and `.uid` files can appear and are noise. `REFLOG-ONLY` lines are commits left behind by a reset or a deleted branch. Most are old drafts, so they do not fail the check. Read their subjects before you delete the repository.

### 4. Save the unique work, or ask

- **Commits:** `git bundle create work.bundle --branches --tags --not --remotes`. Add a branch for a detached `HEAD` and each stash first. Restore the bundle in a temporary clone and check that the commits are there.
- **Edits:** `git diff HEAD --binary > work.patch`, plus untracked and ignored work. For an incomplete checkout or a failed diff use [recovery from test copies](references/commands.md#recovery-from-test-copies).
- **Reports, scripts and sources:** copy them, then compare the count and the checksums on both sides.

Put the copies in a dated `openrc-kept-YYYYMMDD` folder on a disk with room, with a short note of where each came from. Never put private files in the public repository. Ask the owner before deleting anything they made or finished, even when a copy exists.

### 5. Delete

Write the reviewed absolute paths to a list, one per line. Read the dry run, then add `--execute`:

```sh
python3 $S delete --root /path/to/scratch --list targets.txt
python3 $S delete --root /path/to/scratch --list targets.txt --execute
```

- Recheck active jobs and incoming links immediately before execution. The delete command checks the target itself and samples processes periodically. It cannot discover queued work or search other projects for links. It refuses what fails and continues with the rest.
- `--saved` states that step 4 is done for **every** target in that command. Use a separate list for those targets.
- `--protect PATH` keeps a path that another session named.
- A refusal is information. Find the reason. Do not repeat the deletion with `rm -rf`, `rd` or `robocopy /MIR`.
- For a remote host, copy the list there, or pass the paths as arguments.

### 6. Check and report

1. Compare the free space. If much less came back than was listed, [find out why](references/commands.md#space-that-did-not-come-back). Confirm that the queue worker, pinned engine and other sessions still work.
2. Remove scheduled tasks that only served deleted runs, after reading what they start. Run `git worktree prune --dry-run` before the real prune.
3. Report the change in available bytes per filesystem, recovery location, exclusions and checks performed. Separate RAM, free disk space and physical blocks returned to a storage pool. Never sum overlapping measures or count a skipped target.

## What the script cannot see

- **Age** is the newest file date, or the date it arrived on this disk if that is later. `.git` and `__pycache__` do not count, because looking at a checkout changes them. A hard-linked file is dated by its content and its folder, because another tree that links it changes its other date.
- **Use** covers command lines on every system. Windows does not show the working directory or open files. Without root, Linux and macOS hide other users' files.
- **Value:** it reports `.blend`, video, document and archive files under `look:`, but it does not refuse them. That decision is yours.
- **Space:** hard links and APFS clones share data, so the listed size can be much more than what is freed. Trust the free space.

After changing the script, run `python3 .agents/skills/openrc-cleanup/scripts/test_cleanup.py`. It uses only a temporary folder.
