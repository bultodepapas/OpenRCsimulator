"""Freeze a clean X-PERC-9.3a game identity for one desktop simulator attempt."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from tools.vr.windows_edition import FEATURE


RECEIPT = "pilot-source.json"
BRIDGE = ("tools/vr/session_exit.cpp", "tools/vr/windows_exit.py")
LINUX_BRIDGE = ("tools/vr/session_exit.cpp", "tools/vr/build_exit.sh")
GENERATED = {"app/native/vr_exit/.gdignore", "app/native/vr_exit/openrc_vr_exit.dll",
             "app/native/vr_exit/LICENSE.godot-cpp.md", "app/native/vr_exit/vr_exit.gdextension"}
LINUX_GENERATED = GENERATED - {"app/native/vr_exit/openrc_vr_exit.dll"} | {"app/native/vr_exit/libopenrc_vr_exit.so"}


def inputs_digest(files):
    # Windows discards Git's executable bit. Bind the paths, blob IDs and sizes.
    data = json.dumps(files, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(data).hexdigest()


def tracked(root, commit, *paths):
    tree = subprocess.check_output(["git", "-C", str(root), "ls-tree", "-rlz", commit, "--", *paths])
    for line in tree.decode().split("\0")[:-1]:
        fields, name = line.split("\t", 1)
        mode, kind, blob, size = fields.split()
        if (kind != "blob" or mode not in {"100644", "100755"} or "\\" in name or ":" in name
                or name.startswith("/") or ".." in name.split("/")):
            raise ValueError(f"Unexpected pilot source file {name}")
        yield name, mode, blob, int(size)


def committed_inputs(root, commit, *, linux=False):
    bridge = LINUX_BRIDGE if linux else BRIDGE
    files = {name: [blob, size] for name, _, blob, size in tracked(root, commit, "app", *bridge)}
    if not {"app/project.godot", *bridge} <= files.keys():
        raise ValueError("Missing pilot project or bridge")
    return inputs_digest(files)


def stage(root, receipt, target, *, linux=False):
    """Materialize exact Git blobs without applying checkout filters or eol=crlf."""
    commit = build_info(receipt)["commit"]
    target.mkdir(parents=True, exist_ok=False)
    with subprocess.Popen(["git", "-C", str(root), "cat-file", "--batch"],
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE) as git:
        for name, mode, blob, size in tracked(root, commit, "app", "assets/aircraft", "tools"):
            git.stdin.write((blob + "\n").encode("ascii"))
            git.stdin.flush()
            if git.stdout.readline() != f"{blob} blob {size}\n".encode("ascii"):
                raise ValueError(f"Missing source blob for {name}")
            dest = target / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            data = git.stdout.read(size)
            if len(data) != size or git.stdout.read(1) != b"\n":
                raise ValueError(f"Incomplete source blob for {name}")
            with dest.open("xb") as output:
                output.write(data)
            if mode == "100755":
                dest.chmod(0o755)
    if git.returncode:
        raise ValueError("Git could not stage the pilot inputs")
    check_inputs(target, receipt, linux=linux)


def freeze(root, output, *, linux=False):
    from tools.release import legal_notices, manifest

    def git(*args):
        return manifest.git(root, *args).decode().strip()

    env = dict(OPENRC_BUILD_COMMIT=git("rev-parse", "HEAD"), OPENRC_BUILD_DATE=git("show", "-s", "--format=%cI", "HEAD"),
               OPENRC_BUILD_DESCRIBE=git("describe", "--tags", "--always"), OPENRC_BUILD_DIRTY="0")
    source = manifest.source_identity(root, env)
    receipt = {"source": source, "inputs_sha256": committed_inputs(root, source["commit"], linux=linux)}
    output.mkdir(parents=True, exist_ok=False)
    legal_notices.stage(root, output / "legal", source)
    if manifest.source_identity(root, env) != source:
        raise ValueError("Source changed while collecting notices")
    (output / RECEIPT).write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")


def build_info(receipt):
    source = receipt["source"]
    if (source["dirty"] is not False or source["worktree_sha256"] != hashlib.sha256(b"").hexdigest()
            or not re.fullmatch("[a-f0-9]{40}", source["commit"])
            or not source["commit_date"] or not source["version"] or source["version"].endswith("-dirty")):
        raise ValueError("A pilot build needs a clean source receipt")
    return dict(format="openrc-build v1", describe=source["version"], commit=source["commit"],
                commit_date=source["commit_date"], dirty=False, variant=FEATURE)


def check_inputs(root: Path, receipt: dict, *, imported=False, missing_uids=(), linux=False):
    """Check the actual attempt, which has no Git history. Ignore only outputs of this run."""
    build_info(receipt)
    files = {}
    generated = LINUX_GENERATED if linux else GENERATED
    paths = [root / name for name in (LINUX_BRIDGE if linux else BRIDGE)]
    paths.extend((root / "app").rglob("*"))
    for path in paths:
        name = path.relative_to(root).as_posix()
        if path.is_symlink():
            raise ValueError(f"Unexpected link {name}")
        if path.is_dir() or (imported and (name.startswith("app/.godot/") or name in generated)):
            continue
        # Like tools/graphics/native/product.py, allow the editor to assign a
        # UID only to a source that had no sidecar before this exact import.
        if imported and name in missing_uids:
            if not re.fullmatch(r"uid://[a-z0-9]+", path.read_text(encoding="utf-8").strip()):
                raise ValueError(f"Invalid generated UID {name}")
            continue
        size = path.stat().st_size
        blob = hashlib.sha1(f"blob {size}\0".encode(), usedforsecurity=False)
        with path.open("rb") as stream:
            for block in iter(lambda: stream.read(1024 * 1024), b""):
                blob.update(block)
        files[name] = [blob.hexdigest(), size]
    if inputs_digest(files) != receipt["inputs_sha256"]:
        raise ValueError(f"Pilot project or bridge differs from the clean source ({len(files)} files)")
    return {name + ".uid" for name in files
            if name.endswith((".gd", ".gdshader", ".gdshaderinc", ".gdextension")) and name + ".uid" not in files}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--linux", action="store_true", help="Bind the Linux bridge builder instead of Windows")
    parser.add_argument("--stage", type=Path, help="Also write exact project, aircraft and tooling blobs to a new directory")
    parser.add_argument("output", type=Path, help="New directory outside the source checkout")
    args = parser.parse_args()
    checkout = Path(__file__).resolve().parents[2]
    freeze(checkout, args.output.resolve(), linux=args.linux)
    if args.stage:
        stage(checkout, json.loads((args.output / RECEIPT).read_bytes()), args.stage.resolve(), linux=args.linux)
