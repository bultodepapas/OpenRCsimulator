#!/usr/bin/env python3
"""Fixtures for cleanup.py. Everything happens in a temporary directory: python3 test_cleanup.py"""
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
# ctime cannot be set, so the clock moves instead: files written now look 100 hours old.
LATER = ("import sys, time; now = time.time; time.time = lambda: now() + 360000; "
         f"sys.path.insert(0, {str(HERE)!r}); sys.dont_write_bytecode = True; import cleanup; sys.exit(cleanup.main())")


def tool(*arguments, clock=LATER, stdin=""):
    start = ["-c", clock] if clock else [str(HERE / "cleanup.py")]
    return subprocess.run([sys.executable, *start, *map(str, arguments)], input=stdin, encoding="utf-8",
                          capture_output=True, timeout=120)


def git(folder, *arguments):
    identity = ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "core.autocrlf=false"]
    return subprocess.run(["git", *identity, "-C", str(folder), *arguments], check=True, capture_output=True,
                          encoding="utf-8").stdout.strip()


class Cleanup(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.base = Path(os.path.realpath(temporary.name))
        self.root = self.base / "root"
        self.old = self.file("old/sub/a.txt").parents[1]

    def file(self, name, text="x\n"):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(text.encode())
        return path

    def repo(self, name="repo"):
        """A checkout with one pushed commit."""
        remote, folder = self.base / f"{name}.git", self.root / name
        subprocess.run(["git", "init", "-q", "--bare", str(remote)], check=True)
        subprocess.run(["git", "init", "-q", "-b", "main", str(folder)], check=True)
        self.commit(folder, "tracked.txt")
        git(folder, "remote", "add", "origin", str(remote))
        git(folder, "push", "-q", "-u", "origin", "main")
        return folder

    def commit(self, folder, name):
        (folder / name).write_bytes((name + "\n").encode())
        git(folder, "add", ".")
        git(folder, "commit", "-q", "-m", name)

    def delete(self, *targets, execute=True, **options):
        return tool("delete", "--root", self.root, *(["--execute"] if execute else []), *targets, **options)

    def refused(self, target, reason, *extra):
        done = self.delete(target, *extra)
        self.assertIn("REFUSED", done.stdout, done.stderr)
        self.assertIn(reason, done.stdout)
        self.assertEqual(done.returncode, 1)
        self.assertTrue(os.path.lexists(target))

    def test_dry_run_then_delete(self):
        done = self.delete(self.old, execute=False)
        self.assertIn("WOULD-DELETE=1", done.stdout, done.stderr)
        self.assertTrue(self.old.exists())
        done = self.delete(self.old)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertFalse(self.old.exists())

    def test_age(self):
        done = self.delete(self.old, clock=None)
        self.assertIn("newest file is", done.stdout, done.stderr)
        # An old mtime, as left by tar or rsync, does not make a new copy old.
        os.utime(self.old / "sub/a.txt", (1, 1))
        self.assertIn("newest file is", self.delete(self.old, clock=None).stdout)
        self.assertNotEqual(self.delete(self.old, "--min-age-hours", "24").returncode, 0)
        self.assertNotEqual(self.delete(self.old, "--min-age-hours", "nan").returncode, 0)
        recent = time.time() + 360000
        os.utime(self.old / "sub/a.txt", (recent, recent))
        self.refused(self.old, "newest file is")

    @unittest.skipIf(os.name == "nt", "Windows keeps the creation time")
    def test_hard_links(self):
        """Another tree that links the same file changes its ctime, but does not make this tree recent."""
        sys.path.insert(0, str(HERE))
        sys.dont_write_bytecode = True
        import cleanup
        source = self.old / "sub/a.txt"
        os.utime(source, (1, 1))
        time.sleep(1.1)
        before = source.stat().st_ctime
        copy = self.root / "copy"
        copy.mkdir()
        os.link(source, copy / "a.txt")
        self.assertGreater(source.stat().st_ctime, before)
        self.assertLessEqual(cleanup.Scan(self.old).newest, before)
        self.assertGreater(cleanup.Scan(copy).newest, before)  # The new tree itself is recent.

    def test_git_dates_do_not_count(self):
        folder = self.repo()
        recent = time.time() + 360000
        os.utime(folder / ".git/index", (recent, recent))
        self.assertIn("WOULD-DELETE=1", self.delete(folder, execute=False).stdout)

    def test_places(self):
        self.refused(self.root, "not inside a --root")
        self.refused(self.base, "not inside a --root")
        self.refused(self.old, "protected path", "--protect", self.old / "sub")
        self.refused(self.old / "sub", "protected path", "--protect", self.old)
        for name in ("references", "kept-20261222", "testpool", "OpenRC Simulator", "OpenRCsimulator"):
            self.refused(self.file(f"{name}/x/a.txt").parent, "protected name")
        self.assertIn("absolute", self.delete("old").stdout)
        self.assertIn("not exist", self.delete(self.root / "none").stdout)

    def test_incoming_links_same_volume(self):
        active = self.file("active/project/app/test.txt").parents[2]
        done = tool("links", self.old, active)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertIn("NO-MATCH", done.stdout)

    @unittest.skipIf(os.name == "nt", "needs the right to create symlinks")
    def test_incoming_links(self):
        cache = self.old / "sub"
        active = self.root / "active"
        active.mkdir()
        link = active / "imported"
        sibling = self.file("old-other/other.txt")
        (active / "unrelated").symlink_to(sibling)
        self.assertEqual(tool("links", cache, active).returncode, 0)
        for destination in (cache, cache / "a.txt", self.old):
            link.symlink_to(os.path.relpath(destination, active))
            done = tool("links", cache, active)
            self.assertEqual(done.returncode, 1, done.stderr)
            self.assertIn("LINKED", done.stdout)
            self.assertIn(str(link), done.stdout)
            self.assertTrue(link.exists())
            link.unlink()
        # The last file is elsewhere, but removing the alias still breaks the consumer.
        (cache / "alias").symlink_to(sibling)
        link.symlink_to(cache / "alias")
        self.assertIn("LINKED", tool("links", cache, active).stdout)
        link.unlink()
        bridge = self.root / "bridge"
        bridge.symlink_to(cache / "alias")
        link.symlink_to(bridge)
        self.assertIn("LINKED", tool("links", cache, active).stdout)

    @unittest.skipIf(os.name == "nt", "needs the right to create symlinks")
    def test_incoming_links_incomplete(self):
        active = self.root / "active"
        active.mkdir()
        (active / "cycle").symlink_to("cycle")
        clean = self.file("clean/a").parent
        done = tool("links", self.old, active, clean, self.root)
        self.assertEqual(done.returncode, 1)
        self.assertEqual(done.stdout.count("INCOMPLETE"), 2)
        self.assertIn(f"NO-MATCH\t{clean}", done.stdout)
        self.assertNotEqual(tool("links", self.root / "absent", clean).returncode, 0)

    @unittest.skipIf(os.name == "nt", "needs the right to create symlinks")
    def test_links(self):
        link = self.root / "link"
        link.symlink_to(self.old)
        self.refused(link, "is a link")
        outside = self.base / "outside.txt"
        outside.write_text("keep")
        (self.old / "out").symlink_to(self.base)
        self.assertEqual(self.delete(self.old).returncode, 0)
        self.assertTrue(outside.exists())

    @unittest.skipUnless(os.name == "nt", "junctions are a Windows feature")
    def test_junction(self):
        outside = self.base / "outside"
        outside.mkdir()
        (outside / "keep.txt").write_text("keep")
        for place in (self.root / "junction", self.old / "junction"):
            subprocess.run(["cmd", "/c", "mklink", "/J", str(place), str(outside)], check=True, capture_output=True)
        self.refused(self.root / "junction", "is a link")
        done = self.delete(self.old)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertTrue((outside / "keep.txt").exists())

    def test_in_use(self):
        code = "import sys, time; print(1, flush=True); time.sleep(100)"
        for options in ({"cwd": self.old / "sub"}, {"arg": str(self.old / "sub")}):
            if os.name == "nt" and "cwd" in options:
                continue  # Windows does not report the working directory of another process.
            process = subprocess.Popen([sys.executable, "-c", code, options.get("arg", "")],
                                       cwd=options.get("cwd"), stdout=subprocess.PIPE)
            try:
                process.stdout.readline()
                self.refused(self.old, "in use by")
            finally:
                process.kill()
                process.wait()
                process.stdout.close()
        self.assertEqual(self.delete(self.old).returncode, 0)

    def test_read_only_files(self):
        path = self.old / "sub/a.txt"
        path.chmod(0o444)
        path.parent.chmod(0o555)
        done = self.delete(self.old)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)

    def test_unique_git_work(self):
        folder = self.repo("nested/repo")
        self.assertIn("WOULD-DELETE=1", self.delete(folder.parent, execute=False).stdout)
        (folder / "new.txt").write_text("new")
        self.refused(folder.parent, "1 uncommitted, 0 unpushed")
        self.commit(folder, "second.txt")
        self.refused(folder.parent, "0 uncommitted, 1 unpushed")
        git(folder, "checkout", "-q", "--detach")
        self.commit(folder, "third.txt")
        self.refused(folder.parent, "0 uncommitted, 2 unpushed")
        self.assertEqual(self.delete("--saved", folder.parent).returncode, 0)
        bare = self.root / "bare"
        git(self.base, "clone", "-q", "--bare", str(self.repo("other")), str(bare))
        self.refused(bare, "unpushed")

    def test_worktrees(self):
        main, linked = self.repo("main"), self.root / "linked"
        git(main, "worktree", "add", "-q", "--detach", str(linked))
        self.refused(main, "is the repository of worktree")
        git(main, "worktree", "lock", str(linked))
        self.refused(linked, "locked")
        git(main, "worktree", "unlock", str(linked))
        self.commit(linked, "lost.txt")
        self.refused(linked, "1 unpushed")
        git(main, "branch", "keep", git(linked, "rev-parse", "HEAD"))
        done = self.delete(linked)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.assertNotIn("linked", git(main, "worktree", "list"))
        self.assertEqual(self.delete(main, "--saved").returncode, 0)

    def test_orphaned_worktree(self):
        orphan = self.file("orphan/.git", f"gitdir: {self.base}/gone/.git/worktrees/orphan\n").parent
        self.refused(orphan, "git status failed")
        self.assertEqual(self.delete(orphan, "--saved").returncode, 0)

    def test_hashes_and_missing(self):
        main = self.repo("main")
        copy = self.root / "copy"
        git(self.base, "clone", "-q", str(main), str(copy))
        (copy / ".git/info/exclude").write_bytes(b"notes/\n")
        self.file("copy/untracked.txt", "tracked.txt\r\n")  # Known content with Windows line endings.
        listing = tool("hashes", copy)
        self.assertEqual(listing.returncode, 0, listing.stderr)
        done = tool("missing", "--repo", main, stdin=listing.stdout)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
        self.file("copy/notes/ignored.txt", "unique note\n")
        self.commit(copy, "unpushed.txt")
        (copy / "tracked.txt").unlink()  # A deleted file must not stop the listing.
        done = tool("missing", "--repo", main, stdin=tool("hashes", copy).stdout)
        self.assertEqual(done.returncode, 1)
        self.assertIn("ignored.txt", done.stdout)
        self.assertIn(git(copy, "rev-parse", "HEAD"), done.stdout)
        for broken in ("", listing.stdout.rsplit("end\t", 1)[0]):
            done = tool("missing", "--repo", main, stdin=broken)
            self.assertIn("nothing is proved", done.stderr)
            self.assertEqual(done.returncode, 1)
        plain = tool("hashes", self.old)
        self.assertIn("a.txt", tool("missing", "--repo", main, stdin=plain.stdout).stdout)

    def test_hashes_nested_checkouts(self):
        main = self.repo("main")
        outer, bare = self.root / "box/outer", self.root / "box/bare"
        git(self.base, "clone", "-q", str(main), str(outer))
        git(self.base, "clone", "-q", str(main), str(outer / "tmp/inner"))
        git(self.base, "clone", "-q", "--bare", str(main), str(bare))
        self.file("box/outer/tmp/inner/new.txt", "inner note\n")
        self.file("box/outer/.godot/cache.bin", "generated\n")
        self.file("box/loose.txt", "loose note\n")
        listing = tool("hashes", self.root / "box")
        self.assertEqual(listing.returncode, 0, listing.stderr)
        lines = tool("missing", "--repo", main, stdin=listing.stdout).stdout.splitlines()
        names = sorted(Path(line.split("\t")[2]).name for line in lines)
        self.assertEqual(names, ["loose.txt", "new.txt"])
        self.assertNotIn("tracked.txt", listing.stdout)  # Covered by the commit, so it is not hashed again.

    def test_reflog_only_commits(self):
        main = self.repo("main")
        copy = self.root / "copy"
        git(self.base, "clone", "-q", str(main), str(copy))
        self.commit(copy, "draft.txt")
        draft = git(copy, "rev-parse", "HEAD")
        git(copy, "reset", "-q", "--hard", "HEAD~1")
        done = tool("missing", "--repo", main, stdin=tool("hashes", copy).stdout)
        self.assertIn(f"REFLOG-ONLY\t{draft}", done.stdout)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)

    @unittest.skipUnless(sys.platform.startswith("linux"), "reads /proc")
    def test_space_shows_deleted_open_files(self):
        path = self.file("held.bin", "x" * 2**25)
        with open(path, "rb"):
            path.unlink()
            done = tool("space")
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertIn("free\t", done.stdout)
        self.assertRegex(done.stdout, r"open\t0\.03 GiB\t.*held\.bin")

    def test_recycle_record(self):
        sys.path.insert(0, str(HERE))
        sys.dont_write_bytecode = True
        import cleanup
        name = "D:\\OpenRC\\scratch\\old"
        text = (name + "\0").encode("utf-16-le")
        new = (2).to_bytes(8, "little") + (77).to_bytes(8, "little") + bytes(8) + len(name).to_bytes(4, "little") + text
        old = (1).to_bytes(8, "little") + (77).to_bytes(8, "little") + bytes(8) + text.ljust(520, b"\0")
        self.assertEqual(cleanup.recycle_record(new), (77, name))
        self.assertEqual(cleanup.recycle_record(old), (77, name))

    def test_inventory_from_stdin(self):
        self.file("references/a.txt")
        self.file("model/m.blend")
        self.repo()
        script = (HERE / "cleanup.py").read_text(encoding="utf-8")
        done = subprocess.run([sys.executable, "-I", "-", "inventory", str(self.root)], input=script,
                              encoding="utf-8", capture_output=True, timeout=120)
        self.assertEqual(done.returncode, 0, done.stderr)
        rows = {Path(r.split("\t")[4]).name: r for r in done.stdout.splitlines()[1:]}
        self.assertTrue(rows["old"].startswith("RECENT"))
        self.assertTrue(rows["references"].startswith("PROTECTED"))
        self.assertIn("1.blend", rows["model"])
        self.assertIn("dirty=0 unpushed=0 worktrees=0", rows["repo"])
        self.assertIn("OLD\t", tool("inventory", self.root).stdout)


if __name__ == "__main__":
    unittest.main()
