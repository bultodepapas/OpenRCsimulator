#!/usr/bin/env python3
"""Record qualified Windows Setup bytes and assemble a fresh public release directory."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import zipfile

if __package__:
    from . import manifest
else:
    import manifest

RECORD = "setup.json"
CONFIG = "tools/installer/windows"


def selected_compiler(root, commit):
    """Use the tagged source, never the set of jobs that happened to succeed."""
    manifest.require(re.fullmatch(r"[0-9a-f]{40}|[0-9a-f]{64}", commit), "invalid source commit")
    selection = manifest.git(root, "show", f"{commit}:{CONFIG}/enabled.txt").strip()
    manifest.require(selection in (b"yes", b"no"), "invalid Windows Setup selection")
    if selection == b"no":
        return None
    pin = json.loads(manifest.git(root, "show", f"{commit}:{CONFIG}/compiler.json"),
                     object_pairs_hook=manifest.unique_object)
    manifest.keys(pin, ("version", "sha256"), "compiler lock")
    return {"name": "Inno Setup", **pin}


def check_selection(data, compiler, record_sha256):
    expected = manifest.SETUP_FORMAT if compiler else manifest.FORMAT
    manifest.require(data["format"] == expected, f"publication requires the current release manifest format {expected}")
    if compiler:
        row = data["installers"][0]
        manifest.require(row["compiler"] == compiler, "Setup compiler differs from the tagged lock")
        digest = hashlib.sha256(manifest.json_text(row).encode("utf-8")).hexdigest()
        manifest.require(digest == record_sha256, "Setup record differs from the qualifying Windows job")
    else:
        manifest.require(not record_sha256, "unexpected Setup producer for ZIP-only release")


def record(root, directory, installer, env):
    """Run after the installed-game checks. The private record becomes the v3 installer row."""
    data = manifest.read_json(directory / manifest.MANIFEST)
    manifest.validate_metadata(data)
    manifest.require(data["format"] == manifest.FORMAT, "Setup requires a v2 export")
    commit, ref = env["GITHUB_SHA"], env["GITHUB_REF"]
    tag = ref.removeprefix("refs/tags/")
    manifest.require(ref.startswith("refs/tags/") and manifest.TAG.fullmatch(tag), "Setup requires a tag")
    compiler = selected_compiler(root, commit)
    manifest.require(compiler is not None, "Setup is disabled in the tagged source")
    windows = data["artifacts"][1]
    filename = manifest.setup_name(tag)
    manifest.require({path.name for path in installer.iterdir()} == {filename}, "unexpected Setup output inventory")
    manifest.require(manifest.file_info(directory / windows["filename"]) ==
                     {key: windows[key] for key in ("bytes", "sha256")}, "Windows ZIP changed during qualification")
    row = {"filename": filename, "platform": "windows", "architecture": "x86_64", "format": "exe",
           "signing": "unsigned", "compiler": compiler, "source_zip_sha256": windows["sha256"],
           "producer": {"repository": env["GITHUB_REPOSITORY"], "commit": commit, "tag": tag,
                        "run_id": env["GITHUB_RUN_ID"], "attempt": env["GITHUB_RUN_ATTEMPT"]},
           **manifest.file_info(installer / filename)}
    manifest.validate_metadata(dict(data, format=manifest.SETUP_FORMAT, installers=[row]))
    manifest.write_new(installer / RECORD, manifest.json_text(row))
    return manifest.file_info(installer / RECORD)["sha256"]


def stage(root, directory, installer, output, *, commit, tag, run_id, repository, attempt, record_sha256):
    """Both downloads and staging are on one runner volume. Link immutable files to avoid another full copy."""
    expected = dict(expected_commit=commit, expected_tag=tag, expected_run_id=run_id,
                    expected_repository=repository)
    data = manifest.verify(directory, expected_format=manifest.FORMAT, **expected)
    compiler = selected_compiler(root, commit)
    if compiler:
        name = manifest.setup_name(tag)
        manifest.require({p.name for p in installer.iterdir()} == {name, RECORD}, "unexpected Setup transfer inventory")
        row = manifest.read_json(installer / RECORD)
        data.update(format=manifest.SETUP_FORMAT, installers=[row])
        manifest.validate_metadata(data)
        manifest.require(row["producer"]["attempt"] == attempt, "unexpected Setup producer attempt")
        manifest.require(manifest.file_info(installer / RECORD)["sha256"] == record_sha256,
                         "transferred Setup record digest mismatch")
        manifest.require(manifest.file_info(installer / name) == {key: row[key] for key in ("bytes", "sha256")},
                         "transferred Setup digest/size mismatch")
    else:
        manifest.require(not attempt and not installer.exists(), "unexpected Setup transfer for ZIP-only release")
    check_selection(data, compiler, record_sha256)
    output.mkdir()
    if compiler:
        for row in data["artifacts"] + data["reports"]:
            (output / row["filename"]).hardlink_to(directory / row["filename"])
        (output / name).hardlink_to(installer / name)
        manifest.write_metadata(output, data)
    else:
        for path in directory.iterdir():
            (output / path.name).hardlink_to(path)
    manifest.verify(output, expected_format=data["format"], **expected)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    producer = commands.add_parser("record")
    release = commands.add_parser("stage")
    for command in (producer, release):
        command.add_argument("--directory", type=Path, required=True)
        command.add_argument("--installer", type=Path, required=True)
    release.add_argument("--output", type=Path, required=True)
    for field in ("commit", "tag", "run-id", "repository", "attempt", "record-sha256"):
        release.add_argument("--expected-" + field, required=True)
    args = parser.parse_args()
    try:
        if args.command == "record":
            digest = record(Path.cwd(), args.directory, args.installer, os.environ)
            with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as stream:
                stream.write(f"attempt={os.environ['GITHUB_RUN_ATTEMPT']}\nrecord_sha256={digest}\n")
        else:
            stage(Path.cwd(), args.directory, args.installer, args.output, commit=args.expected_commit,
                  tag=args.expected_tag, run_id=args.expected_run_id, repository=args.expected_repository,
                  attempt=args.expected_attempt, record_sha256=args.expected_record_sha256)
    except (OSError, ValueError, KeyError, TypeError, zipfile.BadZipFile, subprocess.SubprocessError) as error:
        parser.exit(1, f"Windows release {args.command} failed: {error}\n")


if __name__ == "__main__":
    main()
