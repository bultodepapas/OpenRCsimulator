"""Pack a simulator-tested Windows debug export for a private X-PERC-9.3a trial."""

import argparse
from hashlib import sha256
import json
import re
from pathlib import Path
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile

from tools.release import legal_notices
from tools.testqueue import common
from tools.vr import pilot_source, pilot_trial, windows_export
from tools.vr.windows_edition import EXE, PRODUCT


HERE = Path(__file__).resolve().parent
BINARIES = (EXE, "openrc_vr_exit.dll", "LICENSE.godot-cpp.md")
# Same Godot notices as the RT packager, verified against stock cafc17a19,
# plus the headers from Khronos OpenXR-SDK release-1.1.53.
NOTICES = {
    "LICENSE.txt": "b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80",
    "COPYRIGHT.txt": "d5aeff0741d5cb7a566befd8867667549c8bb46399a0e93091273b632bbefd96",
    "LICENSE.OpenXR-SDK": "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30",
}
LABEL = "Highly experimental. Headset behavior is unverified."


def digest(stream):
    result = sha256()
    for block in iter(lambda: stream.read(1024 * 1024), b""):
        result.update(block)
    return result.hexdigest()


def approved_files(job, pilot):
    """Use the authority's immutable hashes, never package a directory recursively."""
    if job["state"] != "FINISHED" or not job["attempts"]:
        raise ValueError("Wait for the Windows simulator job to finish")
    data = job["attempts"][-1]["data"]
    if (data["outcome"], data["evidence"], data["cleanup"], data["runner_exit_code"]) != (
            "PASSED", "COMPLETE", "CONFIRMED", 0):
        raise ValueError("The queue did not confirm a complete, successful attempt")
    root = Path(data["output"])
    verdict = (root / "verdict.json").read_bytes()
    artifacts = data["artifacts"]
    if sha256(verdict).hexdigest() != artifacts["verdict.json"]:
        raise ValueError("The simulator verdict changed")
    result = json.loads(verdict)
    checks = result["evidence"]
    if (result["ok"] is not True or result["complete"] is not True or checks["failed"]
            or checks["partition"] != "vr-simulator" or checks.get("pilot") != pilot
            or checks["replay"]["rows"] != 1201 or checks["export"]["backend"] != checks["backend"]
            or not 0 < checks["export"]["xr_focus_hold_tick"] < checks["export"]["paused_tick"]):
        raise ValueError("Expected the matching pilot export, replay and focus exercise")
    replay = checks["replay"]
    exported = checks.get("export_replay")
    hashes = (replay.get("source_sha256"), replay.get("solver_sha256"))
    if (not isinstance(exported, dict) or replay.get("backend") != checks["backend"]
            or not all(isinstance(h, str) and re.fullmatch(r"[0-9a-f]{64}", h) for h in hashes)
            or any(exported.get(k) != replay[k] for k in ("backend", "rows", "source_sha256", "solver_sha256"))):
        raise ValueError("Missing or inconsistent executable replay")
    source = checks.get("stereo", {})
    cold = checks["export"].get("stereo", {})
    if (not source.get("vr") or not cold.get("arrival") or not cold.get("pilot")
            or cold.get("both_eyes_changed") is not True):
        raise ValueError("Missing source or export stereo checks")
    folder = root / "vr-simulator/windows"
    windows_export.validate(folder / EXE, pilot)
    expected = {name: artifacts[f"vr-simulator/windows/{name}"] for name in BINARIES}
    return folder, expected, checks["backend"]


def windows_text(path):
    return path.read_text(encoding="ascii").replace("\n", "\r\n").encode("ascii")


def extras(dependencies, *, linux=False):
    files = {"pilot_trial.py": (HERE / "pilot_trial.py").read_bytes(),
             "PILOT-CARD.md": pilot_trial.blank_card().encode("utf-8")}
    for name, expected in NOTICES.items():
        data = (dependencies / name).read_bytes()
        if sha256(data).hexdigest() != expected:
            raise ValueError(f"Unexpected dependency notice {name}")
        files["engine-notices/" + name] = data
    if linux:
        for name in ("openrc-vr.sh", "README-Linux.txt"):
            files[name] = (HERE / "pilot" / name).read_bytes()
    else:
        for name in ("VR Setup.cmd", "Experimental VR.cmd", "README.txt"):
            files[name] = windows_text(HERE / "pilot" / name)
    return files


def simulator_addon(target: Path):
    """Keep simulator files out of the physical trial and never ship activation tools."""
    from tools.vr import windows_simulator

    with tempfile.TemporaryDirectory(dir=target.parent) as scratch:
        folder = Path(scratch) / windows_simulator.ARCHIVE.stem
        windows_simulator.unpack(folder)
        pending = Path(scratch) / "simulator.zip"
        with ZipFile(pending, "x", ZIP_DEFLATED) as archive:
            for name in ("openxr_simulator.dll", "openxr_simulator.json", "LICENSE"):
                archive.write(folder / name, f"{folder.name}/{name}")
            archive.writestr("Simulated VR.cmd", windows_text(HERE / "windows_demo.cmd"))
            archive.writestr("SIMULATOR.txt", windows_text(HERE / "pilot/SIMULATOR.txt"))
        with ZipFile(pending) as archive:
            if archive.testzip():
                raise ValueError("Damaged simulator add-on")
        target.hardlink_to(pending)


def package(job, identity: Path, dependencies: Path, target: Path):
    pilot = json.loads((identity / pilot_source.RECEIPT).read_text(encoding="utf-8"))
    folder, expected, backend = approved_files(job, pilot)
    return write_archive(identity, dependencies, target, pilot, folder, expected, backend)


def write_archive(identity, dependencies, target, pilot, folder, binaries, backend, *, linux=False):
    from tools.vr.windows_edition import LINUX_EXE

    notices = legal_notices.staged_files(identity / "legal")
    legal = legal_notices.validate_bundle(notices)
    source = pilot["source"]
    if (legal["source_commit"] != source["commit"]
            or legal["source_worktree_sha256"] != source["worktree_sha256"]):
        raise ValueError("Wrong source for pilot notices")
    files = extras(dependencies, linux=linux)
    expected = binaries.copy()
    expected.update({name: sha256(data).hexdigest() for name, data in files.items()})
    build = dict(format="openrc-vr-pilot-v2", warning=LABEL,
                 platform="Linux x86_64 debug" if linux else "Windows x86_64 debug",
                 product=PRODUCT, executable=LINUX_EXE if linux else EXE,
                 user_data=("$XDG_DATA_HOME/" if linux else "%APPDATA%\\") + PRODUCT,
                 game=pilot_source.build_info(pilot), game_inputs_sha256=pilot["inputs_sha256"],
                 simulator_backend=backend, sha256=expected)
    info = (json.dumps(build, indent=2, sort_keys=True) + "\n").encode("utf-8")
    # Validate the compressed bytes against the queue before making the ZIP available.
    with tempfile.TemporaryDirectory(dir=target.parent) as scratch:
        pending = Path(scratch) / "pilot.zip"
        with ZipFile(pending, "x", ZIP_DEFLATED, compresslevel=1) as archive:
            for name in binaries:
                archive.write(folder / name, name)
            for name, content in files.items():
                if name == "openrc-vr.sh":
                    archive.write(HERE / "pilot" / name, name)
                else:
                    archive.writestr(name, content)
            archive.writestr("BUILD.json", info)
            legal_notices.append_to_zip(archive, identity / "legal")
        with ZipFile(pending) as archive:
            legal_notices.verify_archive(archive, expected=notices, required=True)
            if archive.read("BUILD.json") != info:
                raise ValueError("Corrupt build identity")
            for name, value in expected.items():
                with archive.open(name) as stream:
                    if digest(stream) != value:
                        raise ValueError(f"Changed pilot file: {name}")
        # A hard link publishes only a complete archive and never replaces an older trial.
        target.hardlink_to(pending)
    return build


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("job", help="Finished vr-simulator ticket on the local Windows worker")
    parser.add_argument("identity", type=Path, help="Trusted output of tools.vr.pilot_source")
    parser.add_argument("dependencies", type=Path, help="Pinned engine and SDK notices")
    parser.add_argument("target", type=Path, help="New private ZIP on the worker's bulk drive")
    parser.add_argument("--simulator", type=Path, help="Write a separate headset-free add-on ZIP")
    args = parser.parse_args()
    targets = [args.target] + ([args.simulator] if args.simulator else [])
    if len(set(targets)) != len(targets) or any(p.suffix.lower() != ".zip" or p.exists() for p in targets):
        parser.error("Choose separate new ZIP files")
    status = common.rpc("status", job=args.job)
    print(json.dumps(package(status, args.identity, args.dependencies, args.target), indent=2))
    if args.simulator:
        simulator_addon(args.simulator)
    for path in targets:
        with path.open("rb") as stream:
            print(digest(stream), path.name)
