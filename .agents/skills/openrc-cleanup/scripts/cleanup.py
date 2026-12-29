#!/usr/bin/env python3
"""Find and delete old OpenRC leftovers on Linux, macOS or Windows.

  space                             read-only: tool caches, trash and space that a deletion did not free
  inventory ROOT...                 read-only: age, size, Git state and use of each entry in ROOT
  links TARGET ROOT...              read-only: check active projects for links into or above TARGET
  hashes PATH...                    read-only: commits and file blobs that PATH holds, one per line
  missing --repo REPO < hashes      read-only: the lines that REPO has in no branch, tag or stash
  delete --root ROOT TARGET...      dry run; add --execute to delete

Python 3.9+, standard library only, one file, so it can run on a host without being installed:
  ssh HOST 'python3 -I - inventory ROOT' < cleanup.py
Procedure and rules: ../SKILL.md
"""
import argparse
import hashlib
import os
import re
import shutil
import stat
import struct
import subprocess
import sys
import time
from pathlib import Path

MIN_AGE_HOURS = 48.0  # Owner policy since 2026-12-23. It can be raised, never lowered.
WINDOWS = os.name == "nt"
GENERATED = {".godot", "__pycache__"}  # Rebuilt by the engine or Python; never unique work.
# Tools, player data, the main checkout, private references, saved work and stores that have their own
# cleanup tool.
PROTECTED = re.compile(
    r"^(app_userdata|references|ultrastick|(openrc-)?kept-.*|\.ssh|\.codex|\.claude|tools|openrc-m1-tools|nk-toolchain"
    r"|official(-engine)?|engine|testpool.*|testqueue.*|openrc-testpool|programdata|openrc simulator|openrcsimulator)$", re.I)
REVIEW = {".blend", ".patch", ".diff", ".bundle", ".mp4", ".mov", ".mkv", ".psd", ".kra", ".xcf",
          ".docx", ".xlsx", ".pptx", ".pdf", ".zip", ".7z", ".xz", ".gz"}


class Refused(Exception):
    pass


def long_path(path):
    """Windows needs the \\\\?\\ prefix for paths over 260 characters. That form accepts only backslashes,
    and with Git's forward slashes a file would look absent."""
    text = str(path)
    if WINDOWS and not text.startswith("\\\\"):
        return "\\\\?\\" + os.path.normpath(text)
    return text


def is_link(entry_stat):
    """True for a symlink or a Windows junction."""
    return stat.S_ISLNK(entry_stat.st_mode) or bool(getattr(entry_stat, "st_file_attributes", 0) & 0x400)


def run(command, timeout=120, **options):
    return subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True, timeout=timeout, **options)


def git(path, *arguments):
    """Read-only Git. --no-optional-locks stops `status` from rewriting .git/index and its date."""
    done = run(["git", "--no-optional-locks", "-c", "safe.directory=*", "-c", "core.fsmonitor=false",
                "-C", str(path), *arguments])
    if done.returncode:
        raise Refused(f"git {arguments[0]} failed: {done.stderr.decode('utf-8', 'replace').strip()[:160]}")
    return done.stdout.decode("utf-8", "surrogateescape")


# --- Scan ----------------------------------------------------------------------------------------

class Scan:
    """One walk of a tree. Never follows links. Any entry it cannot read is an error."""

    def __init__(self, path):
        self.newest = 0.0
        self.size = self.files = 0
        self.generated = 0  # Bytes in folders that a tool rebuilds, such as .godot.
        self.errors = []
        self.checkouts = []  # Folders with a .git file or directory, and bare repositories.
        self.review = {}
        root = os.lstat(long_path(path))
        self.device = root.st_dev
        if stat.S_ISDIR(root.st_mode) and not is_link(root):
            self._walk(str(path))
            if not self.files:
                self._date(root)
        else:
            self._file(str(path), root)

    def _date(self, entry_stat):
        # A copied or extracted file keeps its old mtime. ctime (creation time on Windows) shows when
        # it arrived here, so the later of both is the safe age. But ctime also moves when another tree
        # adds or removes a hard link to the file. Then the folder that holds it is dated instead.
        shared = not WINDOWS and stat.S_ISREG(entry_stat.st_mode) and entry_stat.st_nlink > 1
        self.newest = max(self.newest, entry_stat.st_mtime, 0 if shared else entry_stat.st_ctime)
        return shared

    def _file(self, name, entry_stat, inside_git=False, generated=False):
        size = entry_stat.st_blocks * 512 if hasattr(entry_stat, "st_blocks") else entry_stat.st_size
        self.files += 1
        self.size += size
        self.generated += size if generated else 0
        shared = False
        if not inside_git:
            shared = self._date(entry_stat)
            suffix = os.path.splitext(name)[1].lower()
            if suffix in REVIEW:
                self.review[suffix] = self.review.get(suffix, 0) + 1
        return shared

    def _walk(self, top):
        pending = [(top, False, os.path.basename(top) in GENERATED)]
        while pending:
            folder, in_git, generated = pending.pop()
            names, shared = set(), False
            try:
                with os.scandir(long_path(folder)) as entries:
                    for entry in entries:
                        path = os.path.join(folder, entry.name)
                        names.add(entry.name)
                        entry_stat = os.lstat(long_path(path))
                        if entry.name == ".git" and not in_git:
                            self.checkouts.append(folder)
                        if stat.S_ISDIR(entry_stat.st_mode) and not is_link(entry_stat):
                            if entry_stat.st_dev != self.device:
                                self.errors.append(f"other volume mounted at {path}")
                                continue
                            # Our own checks write to .git and __pycache__, so their dates say nothing.
                            pending.append((path, in_git or entry.name in (".git", "__pycache__"),
                                            generated or entry.name in GENERATED))
                        else:
                            shared |= self._file(path, entry_stat, in_git or entry.name == ".git", generated)
                if shared:
                    self._date(os.lstat(long_path(folder)))
            except OSError as error:
                self.errors.append(str(error))
            if not in_git and names >= {"HEAD", "objects", "refs"}:
                self.checkouts.append(folder)

    def age_hours(self):
        return (time.time() - self.newest) / 3600


def is_bare(folder):
    return not os.path.lexists(os.path.join(folder, ".git"))


def git_state(folder):
    """Return (uncommitted entries, commits that exist only here)."""
    dirty = 0 if is_bare(folder) else len(git(folder, "status", "--porcelain").splitlines())
    # Removing a linked worktree keeps the branches of its repository, so only a detached HEAD can be lost.
    scope = ["HEAD", "--not", "--branches", "--tags"] if os.path.isfile(os.path.join(folder, ".git")) \
        else ["--all", "--not"]
    return dirty, int(git(folder, "rev-list", "--count", *scope, "--remotes"))


def outside_worktrees(folder):
    """Existing worktrees outside `folder` that need the repository in it."""
    records = Path(folder, "worktrees") if is_bare(folder) else Path(folder, ".git", "worktrees")
    result = []
    for record in records.glob("*/gitdir"):
        checkout = Path(record.read_text(encoding="utf-8").strip()).parent
        if checkout.exists() and Path(os.path.realpath(folder)) not in Path(os.path.realpath(checkout)).parents:
            result.append(str(checkout))
    return result


# --- Use -----------------------------------------------------------------------------------------

def fold(text):
    text = str(text).replace("\\", "/")
    return text.lower() if WINDOWS or sys.platform == "darwin" else text


class Processes:
    """Paths and command lines in use. The command lines of this process and its parents are left out,
    because they name the targets; their working directories still count."""

    def __init__(self):
        self.rows = []  # (pid, kind, text)
        self.hidden = 0
        parents = {}
        if WINDOWS:
            self._windows(parents)
        elif sys.platform == "darwin":
            self._mac(parents)
        else:
            self._linux(parents)
        if not self.rows:
            raise Refused("could not list the running processes")
        own, pid = set(), os.getpid()
        while pid and pid not in own:
            own.add(pid)
            pid = parents.get(pid, 0)
        self.rows = [row for row in self.rows if not (row[1] == "command" and row[0] in own)]

    def _linux(self, parents):
        for name in filter(str.isdigit, os.listdir("/proc")):
            pid, base = int(name), "/proc/" + name
            try:
                with open(base + "/stat", encoding="utf-8", errors="replace") as handle:
                    parents[pid] = int(handle.read().rsplit(")", 1)[1].split()[1])
                with open(base + "/cmdline", "rb") as handle:
                    self.rows.append((pid, "command", handle.read().replace(b"\0", b" ").decode("utf-8", "replace")))
            except OSError:
                continue  # The process ended.
            try:
                for link in [base + "/cwd", base + "/exe", *(f"{base}/fd/{n}" for n in os.listdir(base + "/fd"))]:
                    try:
                        self.rows.append((pid, "path", os.readlink(link)))
                    except FileNotFoundError:
                        pass
            except PermissionError:
                self.hidden += 1
            except OSError:
                pass

    def _mac(self, parents):
        for line in run(["ps", "-axwwo", "pid=,ppid=,command="]).stdout.decode("utf-8", "replace").splitlines():
            pid, parent, command = (line.split(None, 2) + [""])[:3]
            parents[int(pid)] = int(parent)
            self.rows.append((int(pid), "command", command))
        pid = 0
        for line in run(["lsof", "-nP", "-w", "-Fpn"]).stdout.decode("utf-8", "replace").splitlines():
            if line.startswith("p"):
                pid = int(line[1:])
            elif line.startswith("n/"):
                self.rows.append((pid, "path", line[1:]))

    def _windows(self, parents):
        script = ("[Console]::OutputEncoding=[Text.Encoding]::UTF8;Get-CimInstance Win32_Process|ForEach-Object{"
                  "\"$($_.ProcessId)`t$($_.ParentProcessId)`t$($_.ExecutablePath)`t$($_.CommandLine -replace '\\s+',' ')\"}")
        done = run(["powershell", "-NoProfile", "-NonInteractive", "-Command", script])
        for line in done.stdout.decode("utf-8", "replace").splitlines():
            parts = line.rstrip("\r").split("\t", 3)
            if len(parts) != 4 or not parts[0].isdigit():
                continue
            pid = int(parts[0])
            parents[pid] = int(parts[1] or 0)
            self.rows.append((pid, "command", parts[3]))
            if parts[2]:
                self.rows.append((pid, "path", parts[2]))

    def using(self, target):
        """First process that works in, runs from, has open or names the target."""
        names = {fold(target), fold(os.path.realpath(target))}
        for pid, kind, text in self.rows:
            text = fold(text)
            for name in names:
                if kind == "path":
                    hit = text == name or text.startswith(name + "/")
                else:
                    hit = re.search(re.escape(name) + r"(?![\w.-])", text) is not None
                if hit:
                    return f"pid {pid} ({kind})"
        return ""


# --- Commands ------------------------------------------------------------------------------------

def gib(size):
    return f"{size / 2**30:.2f}"


def inventory(options):
    processes = Processes()
    print("state\tage_h\tGiB\tfiles\tpath\tdetails")
    for root in options.roots:
        root = Path(os.path.abspath(os.path.expanduser(root)))
        try:
            children = sorted(root.iterdir())
        except OSError as error:
            print(f"ERROR\t-\t-\t-\t{root}\t{error}")
            continue
        for path in children:
            if options.match and not re.search(options.match, path.name, re.I):
                continue
            details = []
            try:
                if is_link(os.lstat(long_path(path))):
                    print(f"LINK\t-\t-\t-\t{path}\t")
                    continue
                if PROTECTED.match(path.name):
                    print(f"PROTECTED\t-\t-\t-\t{path}\t")
                    continue
                scan = Scan(path)
            except OSError as error:
                print(f"ERROR\t-\t-\t-\t{path}\t{error}")
                continue
            state = "OLD" if scan.age_hours() >= options.min_age_hours else "RECENT"
            user = processes.using(path)
            if user:
                state = "IN-USE"
                details.append(user)
            for folder in scan.checkouts[:5]:
                name = os.path.relpath(folder, path)
                try:
                    dirty, unpushed = git_state(folder)
                    details.append(f"git[{name}] dirty={dirty} unpushed={unpushed} "
                                   f"worktrees={len(outside_worktrees(folder))}")
                except (Refused, OSError, subprocess.TimeoutExpired) as error:
                    details.append(f"git[{name}] UNKNOWN: {error}")
            if len(scan.checkouts) > 5:
                details.append(f"+{len(scan.checkouts) - 5} more checkouts")
            if scan.generated >= 2**27:
                details.append(f"rebuildable: {gib(scan.generated)} GiB in .godot")
            if scan.review:
                details.append("look: " + " ".join(f"{n}{suffix}" for suffix, n in sorted(scan.review.items())))
            if scan.errors:
                state = "ERROR"
                details.append(f"{len(scan.errors)} unreadable, first: {scan.errors[0]}")
            print(f"{state}\t{scan.age_hours():.1f}\t{gib(scan.size)}\t{scan.files}\t{path}\t{'; '.join(details)}",
                  flush=True)
    if processes.hidden:
        print(f"note: {processes.hidden} processes of other users hide their open files", file=sys.stderr)


def overlap(a, b):
    return a == b or a in b.parents or b in a.parents


def link_destination(path, target):
    """A link may pass through target and end elsewhere. Check each hop before resolving '..'."""
    destination = path.resolve(strict=True)
    if overlap(target, destination):
        return destination
    folder, pending, hops = path.parent, [path.name], 0
    while pending:
        name = pending.pop()
        if name == "..":
            folder = folder.parent
            continue
        child = folder / name
        if child == target:
            return child
        if not is_link(os.lstat(long_path(child))):
            folder = child
            continue
        hops += 1
        if hops > 40:
            raise Refused(f"too many links at {path}")
        link = Path(os.readlink(long_path(child)))
        if link.anchor:
            folder = Path(link.anchor).resolve(strict=True)
            link = link.relative_to(link.anchor)
        pending.extend(reversed(link.parts))
    return None


def linked_dependency(target, root):
    """Return the first dependency. A directory link can expose a whole project."""
    device = root.stat().st_dev
    pending = [root]
    while pending:
        folder = pending.pop()
        with os.scandir(long_path(folder)) as entries:
            for entry in entries:
                info = entry.stat(follow_symlinks=False)
                path = folder / entry.name
                if is_link(info):
                    destination = link_destination(path, target)
                    if destination:
                        return path, destination
                elif stat.S_ISDIR(info.st_mode):
                    # On Windows DirEntry.stat() reports st_dev as zero even on the same volume.
                    if WINDOWS:
                        info = os.lstat(long_path(path))
                        if is_link(info):
                            raise Refused(f"directory became a link at {path}")
                    if info.st_dev != device:
                        raise Refused(f"other volume mounted at {path}")
                    pending.append(path)
    return None


def links(options):
    try:
        target = Path(options.target).expanduser().resolve(strict=True)
    except (OSError, RuntimeError) as error:
        raise Refused(str(error)) from error
    blocked = False
    for name in options.roots:
        try:
            root = Path(name).expanduser().absolute()
            if root != root.resolve(strict=True):
                raise Refused("use the real path of the active project and check its aliases separately")
            if overlap(root, target):
                raise Refused("choose an active project separate from the cleanup target")
            hit = linked_dependency(target, root)
        except (OSError, Refused, RuntimeError) as error:
            print(f"INCOMPLETE\t{name}\t{error}")
            blocked = True
            continue
        if hit:
            print(f"LINKED\t{root}\t{hit[0]} -> {hit[1]}")
            blocked = True
        else:
            print(f"NO-MATCH\t{root}")
    return int(blocked)


def blob_ids(path):
    """Git blob ID of the file as it is, and with LF line endings (a Windows checkout has CRLF)."""
    with open(long_path(path), "rb") as handle:
        data = handle.read()
    result = []
    for content in (data, data.replace(b"\r\n", b"\n")):
        result.append(hashlib.sha1(b"blob %d\0" % len(content) + content).hexdigest())
    return result


def files_below(path, skip=()):
    if not os.path.isdir(long_path(path)):
        yield path
        return
    pending = [path]
    while pending:
        folder = pending.pop()
        with os.scandir(long_path(folder)) as entries:
            for entry in entries:
                child = os.path.join(folder, entry.name)
                entry_stat = os.lstat(long_path(child))
                if is_link(entry_stat):
                    print(f"note\t-\t-\tlink not followed: {child}")
                elif stat.S_ISDIR(entry_stat.st_mode):
                    if entry.name not in GENERATED and entry.name != ".git" and child not in skip:
                        pending.append(child)
                elif entry.name != ".git":
                    yield child


def changed_files(folder, checkouts):
    """Files of a checkout that its commit does not cover: changed, staged, untracked and ignored ones.
    Ignored files count, because evidence and notes often live in ignored folders."""
    def listed(*arguments):
        found = git(folder, *arguments, "-z").split("\0")
        return {os.path.normpath(os.path.join(folder, name)) for name in found if name}

    deleted = listed("ls-files", "--deleted") | listed("diff", "--cached", "--name-only", "--diff-filter=D")
    names = listed("ls-files", "--modified") | listed("ls-files", "--others")
    names |= listed("diff", "--cached", "--name-only")
    for name in sorted(names):
        if name in checkouts:
            continue  # A repository inside this one, which is listed on its own.
        if GENERATED & set(os.path.relpath(name, folder).split(os.sep)):
            continue
        if name not in deleted or os.path.lexists(long_path(name)):
            yield name


def hashes(options):
    total = 0
    for raw in options.paths:
        path = os.path.abspath(os.path.expanduser(raw))
        scan = Scan(path)
        if scan.errors:
            raise Refused(f"cannot read all of {path}: {scan.errors[0]}")
        checkouts, bare = scan.checkouts, [folder for folder in scan.checkouts if is_bare(folder)]
        for folder in checkouts:
            commits = set(git(folder, "for-each-ref", "--format=%(objectname) %(*objectname)").split())
            commits.update(git(folder, "rev-list", "--no-walk", "--ignore-missing", "HEAD").split())
            if folder not in bare:  # `git stash` needs a work tree. The newest stash is also a ref.
                commits.update(git(folder, "stash", "list", "--format=%H").split())
            for commit in sorted(commits):
                print(f"object\t{commit}\t-\t{folder}")
                total += 1
            # Commits left behind by a reset, a rebase or a deleted branch. Many are only old drafts.
            for commit in set(git(folder, "rev-list", "--reflog", "--not", "--all").split()) - commits:
                print(f"reflog\t{commit}\t-\t{folder}")
        names = [name for folder in checkouts if folder not in bare for name in changed_files(folder, checkouts)]
        if path not in checkouts:
            names.extend(files_below(path, checkouts))
        for name in names:
            if is_link(os.lstat(long_path(name))):  # Raises if Git listed a file that cannot be found.
                print(f"note\t-\t-\tlink not followed: {name}")
                continue
            as_is, with_lf = blob_ids(name)
            print(f"object\t{as_is}\t{with_lf}\t{name}")
            total += 1
    print(f"end\t{total}\t-\t-")  # `missing` needs it to notice a connection that broke halfway.


def missing(options):
    known = set()
    for line in git(options.repo, "rev-list", "--all", "--objects").splitlines():
        known.add(line[:40])
    known.update(git(options.repo, "for-each-ref", "--format=%(objectname)").split())
    total = absent = drafts = 0
    announced = None
    for raw in sys.stdin:
        fields = raw.rstrip("\r\n").split("\t", 3)
        if len(fields) != 4:
            sys.exit(f"unexpected input line, so nothing is proved: {raw[:120]!r}")
        if fields[0] == "end":
            announced = (announced or 0) + int(fields[1])
            continue
        if fields[0] == "reflog":
            if fields[1] not in known:
                drafts += 1
                print(f"REFLOG-ONLY\t{fields[1]}\t{fields[3]}")
            continue
        if fields[0] != "object":
            print(raw.rstrip())
            continue
        total += 1
        if fields[1] not in known and fields[2] not in known:
            absent += 1
            print(f"MISSING\t{fields[1]}\t{fields[3]}")
    print(f"{total} objects checked, {absent} missing, {drafts} commits only in a reflog", file=sys.stderr)
    if announced != total:
        sys.exit("incomplete input: the check on the host failed, so nothing is proved")
    return 1 if absent else 0


def check_target(raw, roots, options, processes):
    """Return (path, scan) or raise Refused with the reason."""
    if not os.path.isabs(raw):
        raise Refused("give an absolute path")
    path = os.path.normpath(raw)
    if not os.path.lexists(long_path(path)):
        raise Refused("does not exist")
    if is_link(os.lstat(long_path(path))):
        raise Refused("is a link")
    real = os.path.realpath(path)
    root = next((r for r in roots if Path(r) in Path(real).parents), None)
    if root is None:
        raise Refused("is not inside a --root")
    for part in Path(real).relative_to(root).parts:
        if PROTECTED.match(part):
            raise Refused(f"protected name: {part}")
    for name in [os.path.expanduser("~"), os.getcwd(), *options.protect]:
        keep = Path(os.path.realpath(os.path.expanduser(name)))
        if Path(real) in (keep, *keep.parents) or (name in options.protect and keep in Path(real).parents):
            raise Refused(f"protected path: {keep}")
    user = processes.using(path)
    if user:
        raise Refused(f"in use by {user}")
    scan = Scan(path)
    if scan.errors:
        raise Refused(f"cannot read all of it: {scan.errors[0]}")
    if scan.age_hours() < options.min_age_hours:
        raise Refused(f"newest file is {scan.age_hours():.1f} h old")
    for folder in scan.checkouts:
        others = outside_worktrees(folder)
        if others:
            raise Refused(f"{folder} is the repository of worktree {others[0]}")
        if not options.saved:
            dirty, unpushed = git_state(folder)
            if dirty or unpushed:
                raise Refused(f"{folder}: {dirty} uncommitted, {unpushed} unpushed commits (see --saved)")
    return path, scan


def unlock_and_retry(function, path, error):
    """Windows and Godot caches leave read-only files and folders behind."""
    if function not in (os.unlink, os.remove, os.rmdir):
        raise error[1] if isinstance(error, tuple) else error
    os.chmod(os.path.dirname(path), stat.S_IRWXU)
    if WINDOWS:  # On POSIX only the folder matters, and the file may be a hard link into a shared store.
        os.chmod(path, stat.S_IRWXU)
    function(path)


def linked_worktree(path):
    """The repository of a linked worktree, or None for other targets and orphaned worktrees."""
    if not os.path.isfile(os.path.join(path, ".git")):
        return None
    try:
        return git(path, "rev-parse", "--path-format=absolute", "--git-common-dir").strip()
    except Refused:
        return None


def remove(path, saved):
    repository = linked_worktree(path)
    if repository:
        # Git drops the record too. It refuses a locked worktree, and a changed one without --force.
        done = run(["git", "-c", "safe.directory=*", "--git-dir", repository, "worktree", "remove",
                    *(["--force"] if saved else []), path], timeout=1800)
        if done.returncode:
            raise Refused(done.stderr.decode("utf-8", "replace").strip()[:200])
    elif os.path.isdir(long_path(path)):
        handler = "onexc" if sys.version_info >= (3, 12) else "onerror"
        shutil.rmtree(long_path(path), **{handler: unlock_and_retry})
    else:
        os.remove(long_path(path))
    if os.path.lexists(long_path(path)):
        raise Refused("still exists after removal")


def delete(options):
    targets = list(options.targets)
    if options.list:
        targets += [t.strip() for t in Path(options.list).read_text(encoding="utf-8").splitlines() if t.strip()]
    if not targets:
        sys.exit("no targets")
    roots = [os.path.realpath(os.path.expanduser(root)) for root in options.root]
    for root in roots:
        if root == os.path.sep or not os.path.isdir(root):
            sys.exit(f"bad --root: {root}")
    free_before = shutil.disk_usage(roots[0]).free
    processes, listed_at = Processes(), time.time()
    counts = {"DELETED": 0, "WOULD-DELETE": 0, "REFUSED": 0, "FAILED": 0}
    size = 0
    for raw in targets:
        if time.time() - listed_at > 30:
            processes, listed_at = Processes(), time.time()
        result, detail = "REFUSED", ""
        try:
            path, scan = check_target(raw, roots, options, processes)
            detail = f"{gib(scan.size)} GiB, {scan.age_hours():.0f} h"
            if options.execute:
                result = "FAILED"
                remove(path, options.saved)
                result = "DELETED"
            else:
                result = "WOULD-DELETE"
            size += scan.size
        except (Refused, OSError, subprocess.TimeoutExpired) as error:
            detail = str(error)
        counts[result] += 1
        print(f"{result}\t{raw}\t{detail}", flush=True)
    print(" ".join(f"{name}={n}" for name, n in counts.items()) + f" listed={gib(size)} GiB")
    if options.execute:
        now = shutil.disk_usage(roots[0]).free
        print(f"free on {roots[0]}: {gib(free_before)} -> {gib(now)} GiB")
        if counts["DELETED"] and size > 2**28 and now - free_before < size / 2:
            print("much less was freed than listed: `space` shows open files, snapshots and shared data")
    return 1 if counts["REFUSED"] or counts["FAILED"] else 0


# (what, folders, official command that cleans it). Never delete inside these folders by hand.
CACHES = (
    ("uv", ("~/.cache/uv", "%LOCALAPPDATA%/uv/cache"), "uv cache prune"),
    ("pip", ("~/.cache/pip", "~/Library/Caches/pip", "%LOCALAPPDATA%/pip/cache"), "python -m pip cache purge"),
    ("npm", ("~/.npm/_cacache", "%LOCALAPPDATA%/npm-cache/_cacache"), "npm cache verify"),
    ("Homebrew", ("~/Library/Caches/Homebrew",), "brew cleanup --prune=2 --dry-run"),
    ("Playwright", ("~/.cache/ms-playwright", "~/Library/Caches/ms-playwright", "%LOCALAPPDATA%/ms-playwright"),
     "npx playwright uninstall (other projects may use these browsers)"),
    ("apt", ("/var/cache/apt/archives",), "apt-get clean"),
    ("journal", ("/var/log/journal",), "journalctl --vacuum-time=14d"),
    ("Godot editor", ("~/.cache/godot", "~/Library/Caches/Godot", "%TEMP%/Godot"), "rebuilt by the editor"),
)


def recycle_bin(drive):
    """Yield (size, original path, $R file) from the $I records that this user can read."""
    base = drive + "\\$Recycle.Bin"
    try:
        owners = [os.path.join(base, name) for name in os.listdir(base)]
    except OSError:
        return
    for owner in owners:
        try:
            names = [name for name in os.listdir(owner) if name.upper().startswith("$I")]
        except OSError:
            continue  # Another user's bin.
        for name in names:
            path = os.path.join(owner, name)
            try:
                with open(path, "rb") as handle:
                    yield (*recycle_record(handle.read()), os.path.join(owner, "$R" + name[2:]))
            except (OSError, struct.error, UnicodeDecodeError):
                yield 0, "unreadable record", path


def recycle_record(data):
    """(size, original path) of a $I file: version, size and date in 8 bytes each, then the path."""
    version, size = struct.unpack_from("<QQ", data)
    start = 28 if version == 2 else 24  # Version 2 (Windows 10 and later) stores the path length first.
    return size, data[start:].decode("utf-16-le").split("\0", 1)[0]


def space(_options):
    """Report what a folder inventory cannot see. It changes nothing and only names the commands."""
    home_disk = os.path.expanduser("~")
    print(f"free\t{gib(shutil.disk_usage(home_disk).free)} GiB\t{home_disk}")
    for name, folders, command in CACHES:
        for folder in folders:
            folder = os.path.expanduser(os.path.expandvars(folder))
            if "%" in folder or not os.path.isdir(folder):
                continue
            size = Scan(os.path.realpath(folder)).size
            if size >= 2**26:
                print(f"cache\t{gib(size)} GiB\t{folder}\t{name}: {command}")
    if WINDOWS:
        for drive in (f"{letter}:" for letter in "CDEFGHIJKLMNOPQRSTUVWXYZ" if os.path.exists(f"{letter}:\\")):
            print(f"free\t{gib(shutil.disk_usage(drive + chr(92)).free)} GiB\t{drive}")
            for size, original, stored in recycle_bin(drive):
                if re.search(r"openrc|godtest", original, re.I):
                    print(f"trash\t{gib(size)} GiB\t{original}\tstored as {stored}")
        return
    trash = os.path.expanduser("~/.Trash" if sys.platform == "darwin" else "~/.local/share/Trash/files")
    if os.path.isdir(trash):
        scan = Scan(trash)
        print(f"trash\t{gib(scan.size)} GiB\t{trash}\t" + (f"not readable: {scan.errors[0]}" if scan.errors else
                                                           "review each entry; do not empty it"))
    if sys.platform == "darwin":
        lines = run(["tmutil", "listlocalsnapshots", "/System/Volumes/Data"]).stdout.decode("utf-8", "replace")
        for line in lines.splitlines()[1:]:
            print(f"snapshot\t-\t{line}\tkeeps deleted files until macOS removes it, usually within 24 hours")
        return
    held, hidden = {}, 0
    for pid in filter(str.isdigit, os.listdir("/proc")):
        try:
            for number in os.listdir(f"/proc/{pid}/fd"):
                link = f"/proc/{pid}/fd/{number}"
                try:
                    name, entry_stat = os.readlink(link), os.stat(link)
                except OSError:
                    continue
                if entry_stat.st_nlink == 0 and stat.S_ISREG(entry_stat.st_mode) and \
                        not name.startswith(("/memfd:", "/dev/shm/", "/SYSV")):
                    held[entry_stat.st_dev, entry_stat.st_ino] = (entry_stat.st_blocks * 512, pid, name)
        except PermissionError:
            hidden += 1
        except OSError:
            pass
    for size, pid, name in sorted(held.values(), reverse=True)[:10]:
        if size >= 2**24:
            print(f"open\t{gib(size)} GiB\t{name}\tfreed when its owner ends pid {pid}")
    if hidden:
        print(f"note: {hidden} processes of other users hide their open files", file=sys.stderr)


def age(text):
    value = float(text)
    if not value >= MIN_AGE_HOURS:
        raise argparse.ArgumentTypeError(f"the owner's minimum is {MIN_AGE_HOURS:.0f} hours")
    return value


def main():
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8", errors="surrogateescape" if stream is not sys.stderr else "replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("space").set_defaults(call=space)
    sub = commands.add_parser("inventory")
    sub.add_argument("roots", nargs="+")
    sub.add_argument("--match", help="only names that match this regular expression")
    sub.add_argument("--min-age-hours", type=age, default=MIN_AGE_HOURS)
    sub.set_defaults(call=inventory)
    sub = commands.add_parser("links")
    sub.add_argument("target", help="file or folder being considered for cleanup")
    sub.add_argument("roots", nargs="+", help="separate active project folders to search for links")
    sub.set_defaults(call=links)
    sub = commands.add_parser("hashes")
    sub.add_argument("paths", nargs="+")
    sub.set_defaults(call=hashes)
    sub = commands.add_parser("missing")
    sub.add_argument("--repo", required=True)
    sub.set_defaults(call=missing)
    sub = commands.add_parser("delete")
    sub.add_argument("targets", nargs="*", help="absolute paths")
    sub.add_argument("--list", help="UTF-8 file with one absolute path per line")
    sub.add_argument("--root", action="append", required=True, help="targets must be inside one of these")
    sub.add_argument("--protect", action="append", default=[], help="path to keep; repeat as needed")
    sub.add_argument("--saved", action="store_true",
                     help="unique commits and edits in these targets were saved and verified elsewhere")
    sub.add_argument("--min-age-hours", type=age, default=MIN_AGE_HOURS)
    sub.add_argument("--execute", action="store_true")
    sub.set_defaults(call=delete)
    options = parser.parse_args()
    try:
        return options.call(options) or 0
    except (Refused, OSError) as error:
        sys.exit(f"error: {error}")


if __name__ == "__main__":
    sys.exit(main())
