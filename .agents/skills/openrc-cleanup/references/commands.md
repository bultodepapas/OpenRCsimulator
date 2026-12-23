# Commands for caches, logs and missing space

Use this page when the space is not in OpenRC folders, or when a deletion freed less than expected. It was checked against the linked documentation and our machines on 2026-12-23. Start with the read-only report, which names the command for what it finds:

```sh
python3 .agents/skills/openrc-cleanup/scripts/cleanup.py space
```

The caches and logs below serve every project on the machine. Cleaning one costs downloads or build time and is not covered by a request to clean OpenRC folders. Say what you will run first, and use the tool's own command. Never delete inside its folder by hand.

## Space that did not come back

| Cause | Look | Act |
| --- | --- | --- |
| **Linux:** a process still has the deleted file open | `sudo lsof +L1`, or `space` | The space returns when that process closes the file. [Restart its service](https://access.redhat.com/solutions/2316) only if it is yours to restart. |
| **Proxmox:** the guest deleted files, but the node's thin pool still counts them | On the node, compare `pct df CTID` with `Data%` in `lvs` | [`pct fstrim CTID`](https://pve.proxmox.com/pve-docs/pct.1.html) on the node. It locks the container, so run it outside backups and benchmarks. Snapshots keep their blocks. An unprivileged guest cannot trim itself. |
| **macOS:** a local snapshot keeps the files | `tmutil listlocalsnapshots /System/Volumes/Data` | Wait. Time Machine normally removes its own [within 24 hours](https://eclecticlight.co/2026/08/24/arent-snapshots-purgeable/). Snapshots are backups, so ask before `tmutil thinlocalsnapshots`. |
| **macOS or hard links:** another copy shares the data | Free space before and after | Nothing to do. Judge by free space, not by `du`. |
| **Any:** the files went to the trash | `space` | Remove only the reviewed OpenRC entries. |

## Tool caches and logs

| Tool | Look | Clean |
| --- | --- | --- |
| [uv](https://docs.astral.sh/uv/concepts/cache/) | `uv cache dir` | `uv cache prune` removes unused entries. Changing the cache by hand is never safe. |
| [pip](https://pip.pypa.io/en/stable/cli/pip_cache/) | `python -m pip cache info` | `python -m pip cache purge` |
| [npm](https://docs.npmjs.com/cli/v11/commands/npm-cache) | `du -sh ~/.npm/_cacache` | `npm cache verify` removes unneeded data. `clean --force` is rarely needed. |
| [Cargo](https://doc.rust-lang.org/cargo/reference/config.html#cache) | `du -sh ~/.cargo` | Recent versions clean their own global cache. |
| [Homebrew](https://docs.brew.sh/Manpage) | `brew cleanup --dry-run` | `brew cleanup` |
| [Playwright](https://playwright.dev/docs/browsers) | `du -sh` on its browser folder | `npx playwright uninstall`, only if no other project uses the browsers |
| [Docker](https://docs.docker.com/reference/cli/docker/system/prune/) | `docker system df` | Other projects own the containers here, so ask. Never add `--volumes`: volumes hold data. |
| apt | `du -sh /var/cache/apt/archives` | `apt-get clean`. Read the list from `apt-get autoremove --dry-run` before removing packages. |
| [systemd journal](https://manpages.debian.org/trixie/systemd/journalctl.1.en.html) | `journalctl --disk-usage` | `journalctl --vacuum-time=14d`. It removes archived files only. |
| Godot | `du -sh app/.godot` | The [`.godot` folder](https://docs.godotengine.org/en/stable/tutorials/best_practices/version_control_systems.html) is rebuilt on import. Close every session of that checkout first. Keep `.import` and `.uid` files. |

## Git

- **Preview first:** `git worktree prune --dry-run --verbose` lists stale records. If a worktree only moved, [`git worktree repair PATH`](https://git-scm.com/docs/git-worktree) reconnects it, so do not prune it.
- **Look for lost commits:** `hashes` also lists commits that only a reflog holds, and `missing` prints them as `REFLOG-ONLY`. Most are old drafts. Read the subject of each with `git show --stat COMMIT`, and give the ones worth keeping a branch.
- **Compact with `git gc`.** Never use [`--prune=now`](https://git-scm.com/docs/git-gc) or expire the reflog. That removes the last copy of lost work, and it can corrupt a repository that another agent is writing to.
- **Never run `git clean -x` or `-X` in the main checkout.** Private folders such as `references/` and `ULTRASTICK/` are ignored by Git, so it would delete them.

## Windows

- **Never empty a folder with `robocopy EMPTY TARGET /MIR`,** although many guides recommend it. In our test on DEVIL it followed a junction and deleted a file **outside** the target. `rd /s /q` and the script did not. It also took about three times longer for 8,000 small files. By default, robocopy [includes junctions](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/robocopy).
- **Never use [`Clear-RecycleBin`](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/clear-recyclebin) or Disk Cleanup profiles.** They remove the owner's files as well. `space` lists the OpenRC entries and where each is stored.
- **Never delete in `C:\Windows\WinSxS`.** Windows [cleans it on a schedule](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/clean-up-the-winsxs-folder). If the owner wants more, use `Dism.exe /Online /Cleanup-Image /AnalyzeComponentStore`, then `/StartComponentCleanup`. Do not add `/ResetBase`: installed updates can no longer be removed after it.

## Temporary folders empty themselves

The system can remove old files in `/tmp` and `/var/tmp`, so never keep saved work there. Check the ages with `systemd-tmpfiles --cat-config | grep -E ' /(var/)?tmp '`. On the Primis guest they are 10 and 30 days. The development VM also clears `/tmp` when it restarts.
