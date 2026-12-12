"""Counterexamples for the December DT-UPD-01 review, pinned to 3c42d69.

Uses only synthetic fixtures. No installation, network, game or real profile.
Run on Linux with the same prerequisites as check_cutover.py. An observation
can change if a validator becomes stricter. Reassess the report in that case.
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory, gettempdir
from unittest import mock
import zipfile

import check_cutover as cut

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/release"))
from test_manifest import WindowsPayloadTests
import test_publish as pub
import macos_reference_receipt as mac
from test_macos_reference_receipt import ReceiptTests


def package_scope() -> None:
    """Distinguish an NK-4 unit-test success from complete payload coverage."""
    case = WindowsPayloadTests("test_matching_archive_passes")
    try:
        case.setUp()
        archive = case.archive()
        with zipfile.ZipFile(case.root / archive["filename"]) as source:
            members = set(source.namelist())
        cut.require("openrc_ground_vehicle.dll" not in members, "Ground vehicle fixture changed")
        cut.require(not any(n.startswith("legal/") for n in members), "Notice fixture changed")
        case.validate(archive)
        print("CONTROL Windows kernel fixture passes without ground DLL or legal directory")
        with zipfile.ZipFile(case.root / archive["filename"], "a") as target:
            target.writestr("openrc_ground_vehicle.dll", b"dummy ground library")
            target.writestr("additional.txt", b"extra")
        case.validate(archive)
        print("CONTROL Windows kernel fixture also passes with a dummy ground DLL and extra member")
    finally:
        case.doCleanups()


def mac_scope() -> None:
    """Check consistency of synthetic bundle contents independently of mode."""
    case = ReceiptTests("test_complete_bundle_binds_executable_pack_sidecar_signature_and_source")
    try:
        case.setUp()
        case.exe.chmod(0o755)
        initial = mac.verify(case.exe, "arm64"), mac.verify_for_launch(case.exe)
        case.exe.chmod(0o644)
        cut.require(case.exe.stat().st_mode & 0o111 == 0, "Mode change failed")
        cut.require((mac.verify(case.exe, "arm64"), mac.verify_for_launch(case.exe)) == initial,
                    "Installed bundle verification now detects missing execute bit")
        print("CONTROL Mac synthetic bundle verification unchanged after removing execute permission")
    finally:
        case.doCleanups()


def publication_order() -> None:
    """Use the repository's local Git and fake gh harness with a stable tag."""
    class Stable(pub.PublishTests):
        def make_transfer(self):
            super().make_transfer()
            path = self.directory / pub.manifest.MANIFEST
            data = json.loads(path.read_bytes())
            data["source"]["channel"] = "stable"
            path.write_text(pub.manifest.json_text(data), encoding="utf-8")
            entries = data["artifacts"] + data["reports"] + [
                {"filename": path.name, **pub.manifest.file_info(path)}]
            (self.directory / pub.manifest.CHECKSUMS).write_text(
                "".join(f'{e["sha256"]}  {e["filename"]}\n' for e in entries), encoding="ascii")

    with mock.patch.object(pub, "TAG", "v1.2.3"):
        case = Stable()
        try:
            case.setUp()
            cut.require(isinstance(pub.publish.run, mock.Mock), "Expected mock command runner")
            case.release["prerelease"] = False
            case.return_no_release = True
            case.change_download = True
            with case.assertRaisesRegex(ValueError, "download verification failed"):
                case.invoke()
            steps = [c for c in case.commands if c[:2] == ["gh", "release"]]
            cut.require([c[2] for c in steps] == ["create", "download"] and "--latest" in steps[0],
                        "Stable publication sequence changed")
            print("CONTROL mocked stable create requests Latest before downloaded bytes fail verification")
        finally:
            case.doCleanups()


def interrupted_recovery() -> None:
    """Stop pointer recovery exactly between symlink creation and replacement."""
    with TemporaryDirectory(prefix="OpenRC retry ") as tmp:
        root = Path(tmp)
        cut.initialize(root, "pointer")
        cut.run_child(root, "pointer", "after-switch")
        pid = os.fork()
        if pid == 0:
            def stop_before_replace(path, target):
                if path == root / "select-A" and target == root / "current":
                    os._exit(cut.INTERRUPTED)
                os._exit(2)
            try:
                with mock.patch.object(Path, "replace", stop_before_replace):
                    cut.switch(root, "pointer", "A")
            finally:
                os._exit(1)

        _, status = os.waitpid(pid, 0)
        cut.require(os.waitstatus_to_exitcode(status) == cut.INTERRUPTED, "Missed recovery boundary")
        cut.require(cut.identify(root / "current") == "B", "Interrupted operation already switched")
        try:
            cut.switch(root, "pointer", "A")
        except FileExistsError as error:
            cut.require(Path(error.filename2) == root / "select-A", "Unexpected retry failure")
        else:
            raise AssertionError("Original fixture now handles a stale selection link")
        print("CONTROL pointer recovery interrupted before replace, retry stops at existing select-A")

    # End of the negative control. Repeat with independent, exclusive names
    # and observation before action in a separate, otherwise identical tree.
    with TemporaryDirectory(prefix="OpenRC retry positive ") as tmp:
        root = Path(tmp)
        cut.initialize(root, "pointer")
        cut.run_child(root, "pointer", "after-switch")
        current = root / "current"
        sentinel = root / "select-A"
        cut.put(sentinel, b"unowned")
        for attempt in range(4):
            if cut.identify(current) == "A":
                continue
            cut.require(cut.identify(current) == "B", "Unexpected target")
            link = root / f"recovery-{attempt}"
            link.symlink_to("A")
            if attempt == 0:
                continue  # model an abandoned link before replacement
            link.replace(current)
            cut.flush_directory(root)
        cut.require(cut.identify(current) == "A" and sentinel.read_bytes() == b"unowned"
                    and (root / "recovery-0").is_symlink(), "Retry damaged unrelated entry")
        print("MODEL separate retry names and state inspection recover A with a foreign file intact")


def executable_path(method: str) -> None:
    """A disposable copy of Linux sleep stands in for the running executable."""
    with TemporaryDirectory(prefix="OpenRC path ") as tmp:
        root = Path(tmp).resolve()
        current = root / "current"
        versions = ("A", "B") if method == "pointer" else ("current", "candidate")
        for folder, label in zip(versions, ("A", "B")):
            tree = root / folder
            tree.mkdir()
            shutil.copyfile("/usr/bin/sleep", tree / "game")
            (tree / "game").chmod(0o700)
            cut.put(tree / "receipt", label.encode())
        if method == "pointer":
            current.symlink_to("A")
        with subprocess.Popen([current / "game", "15"]) as process:
            try:
                proc = Path(f"/proc/{process.pid}/exe")
                cached = proc.readlink()
                cut.require(cached == root / versions[0] / "game", "Unexpected initial path")
                if method == "pointer":
                    (root / "select").symlink_to("B")
                    (root / "select").replace(current)
                else:
                    cut.exchange(root)
                fresh = proc.readlink()
                reopened = (cached.parent / "receipt").read_text()
                expected = "A" if method == "pointer" else "B"
                cut.require(reopened == expected and (fresh.parent / "receipt").read_text() == "A"
                            and (current / "receipt").read_text() == "B", "Unexpected Linux path behavior")
                print(f"CONTROL {method} cached executable directory reads {reopened}, fresh proc path reads A")
            finally:
                process.terminate()
                process.wait(timeout=5)


def live_handle(root: Path, method: str) -> None:
    """An open file and a later pathname lookup need not see the same tree."""
    current = root / "current"
    held = os.open(current, os.O_DIRECTORY | os.O_RDONLY)
    try:
        with (current / "game").open("rb") as first:
            cut.switch(root, method, "B")
            cut.require(first.read() == cut.contents("A")["game"], "Old handle changed")
            cut.require((current / "kernel").read_bytes() == cut.contents("B")["kernel"],
                        "New lookup did not see B")
            with os.fdopen(os.open("kernel", os.O_RDONLY, dir_fd=held), "rb") as pinned:
                cut.require(pinned.read() == cut.contents("A")["kernel"], "Pinned lookup changed")
    finally:
        os.close(held)
    cut.require(cut.identify(current) == "B", "Incomplete B")
    print(f"CONTROL {method} open game handle A, current lookup B, held directory lookup A")


def stale_ack(root: Path, method: str) -> None:
    """Supply a previous marker before a new activation has acknowledged Home."""
    marker = root / "ack"
    cut.put(marker, b"fixture B")
    prior = marker.stat()
    cut.run_child(root, method, "before-ack")
    cut.require(cut.identify(root / "current") == "B", "Candidate never selected")
    cut.require(os.path.samestat(prior, marker.stat()), "Child replaced the marker")
    # Repeat only the earlier fixture's marker predicate, without its cut-point oracle.
    observed = marker.exists() and marker.read_bytes() == b"fixture B"
    cut.require(observed, "Marker predicate changed")
    print(f"CONTROL {method} old fixture marker matches before the new child writes an acknowledgement")


def profile_boundary(root: Path, method: str) -> None:
    """Force a simulated early write between selection and independent recovery."""
    cut.run_child(root, method, "after-switch")
    cut.require(cut.identify(root / "current") == "B", "Expected ordinary path to select B")
    cut.require(not (root / "ack").exists(), "Unexpected success marker")
    profile = root / "player-data"
    before = profile.read_bytes()
    # This is a deliberate synthetic write, not an observation of Godot behavior.
    profile.write_bytes(b"newer player activity")
    cut.switch(root, method, "A")
    cut.require(cut.identify(root / "current") == "A", "Rollback did not return A")
    cut.require(profile.read_bytes() != before, "Unexpected profile reversal")
    print(f"CONTROL {method} rollback to A retains simulated pre-health profile change")


if __name__ == "__main__":
    if not sys.platform.startswith("linux"):
        raise SystemExit("Linux fixture only")
    if os.environ.get("TMPDIR"):
        cut.require(Path(gettempdir()).samefile(os.environ["TMPDIR"]), "Unexpected temporary volume")
    package_scope()
    mac_scope()
    publication_order()
    interrupted_recovery()
    for strategy in ("pointer", "exchange"):
        executable_path(strategy)
        for experiment in (live_handle, stale_ack, profile_boundary):
            with TemporaryDirectory(prefix="OpenRC admission ") as directory:
                root = Path(directory)
                cut.initialize(root, strategy)
                experiment(root, strategy)
