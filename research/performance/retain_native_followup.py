"""Retain and restore exact native artifact members without duplicate PNG bytes.

pack INPUT.json NEW_DIRECTORY reads an array of artifact receipts. Each needs
key, archive (a local ZIP path), zip_sha256 and external_sha256_verified, plus
the desired public provenance fields. restore DIRECTORY KEY NEW.zip rebuilds
one archive for review_native_followup.py. ZIP packaging differs; member bytes
and their recorded SHA-256 values must remain identical to the original.
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import re
import tarfile
from zipfile import ZIP_DEFLATED, ZipFile


def digest(data):
    return hashlib.sha256(data).hexdigest()


def safe_name(name):
    path = PurePosixPath(name)
    if not name or path.is_absolute() or ".." in path.parts or "\\" in name:
        raise ValueError("Unsafe member name: " + name)
    return name


def pack(index, output):
    receipts = json.loads(index.read_text())
    keys = [row["key"] for row in receipts]
    if len(keys) != len(set(keys)) or any(not re.fullmatch(r"[a-z0-9_-]+", k) for k in keys):
        raise ValueError("Unique portable archive keys required")
    if not receipts or output.exists():
        raise ValueError("Nonempty receipts and a fresh output directory required")
    output.mkdir(parents=True)
    (output / "images").mkdir()
    manifest = {"format": "OpenRC native follow-up retained members v1",
                "scope": "Exact original ZIP member bytes, including failed attempts. Rebuilt ZIP container bytes differ.",
                "artifacts": []}
    with (output / "records.tar.gz").open("xb") as file:
        with gzip.GzipFile(fileobj=file, mode="wb", filename="", mtime=0) as gz:
            with tarfile.open(fileobj=gz, mode="w|") as tar:
                for receipt in receipts:
                    archive = Path(receipt["archive"])
                    raw = archive.read_bytes()
                    if receipt["external_sha256_verified"] is not True or digest(raw) != receipt["zip_sha256"]:
                        raise ValueError("Original external archive digest differs: " + str(archive))
                    retained = {k: v for k, v in receipt.items() if k != "archive"}
                    retained["original_archive_name"] = archive.name
                    retained["zip_bytes"] = len(raw)
                    retained["members"] = {}
                    with ZipFile(io.BytesIO(raw)) as zipped:
                        names = zipped.namelist()
                        if len(set(names)) != len(names):
                            raise ValueError("Duplicate ZIP member")
                        for name in names:
                            safe_name(name)
                            if name.endswith("/"):
                                raise ValueError("Unexpected directory-only ZIP member")
                            data = zipped.read(name)
                            sha = digest(data)
                            if name.endswith(".png"):
                                location = "images/" + sha + ".png"
                                path = output / location
                                if path.exists():
                                    if path.read_bytes() != data:
                                        raise ValueError("PNG hash collision")
                                else:
                                    path.write_bytes(data)
                                storage = "file"
                            else:
                                location = receipt["key"] + "/" + name
                                item = tarfile.TarInfo(location)
                                item.size = len(data)
                                item.mode = 0o644
                                item.mtime = 0
                                tar.addfile(item, io.BytesIO(data))
                                storage = "records.tar.gz"
                            retained["members"][name] = {"sha256": sha, "bytes": len(data),
                                                          "storage": storage, "path": location}
                    manifest["artifacts"].append(retained)
    manifest["records_tar_gz_sha256"] = digest((output / "records.tar.gz").read_bytes())
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps({"artifacts": len(receipts), "unique_pngs": len(list((output / "images").glob("*.png"))),
                      "directory": str(output)}))


def restore(directory, key, output):
    if output.exists():
        raise ValueError("Fresh output ZIP required")
    manifest = json.loads((directory / "manifest.json").read_text())
    archive, = [row for row in manifest["artifacts"] if row["key"] == key]
    raw = (directory / "records.tar.gz").read_bytes()
    if digest(raw) != manifest["records_tar_gz_sha256"]:
        raise ValueError("Retained raw records digest differs")
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as tar:
        with ZipFile(output, mode="x", compression=ZIP_DEFLATED, compresslevel=6) as zipped:
            for name, member in archive["members"].items():
                safe_name(name)
                location = safe_name(member["path"])
                if member["storage"] == "file":
                    data = (directory / location).read_bytes()
                elif member["storage"] == "records.tar.gz":
                    source = tar.extractfile(location)
                    if source is None:
                        raise ValueError("Missing retained member: " + location)
                    data = source.read()
                else:
                    raise ValueError("Unknown member store")
                if len(data) != member["bytes"] or digest(data) != member["sha256"]:
                    raise ValueError("Original member digest differs: " + name)
                zipped.writestr(name, data)
    print(json.dumps({"artifact": key, "members": len(archive["members"]),
                      "output": str(output), "member_bytes_verified": True,
                      "original_container_sha256": archive["zip_sha256"],
                      "restored_container_sha256": digest(output.read_bytes())}))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    collect = sub.add_parser("pack")
    collect.add_argument("index", type=Path)
    collect.add_argument("output", type=Path)
    recover = sub.add_parser("restore")
    recover.add_argument("directory", type=Path)
    recover.add_argument("key")
    recover.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.command == "pack":
        pack(args.index, args.output)
    else:
        restore(args.directory, args.key, args.output)
