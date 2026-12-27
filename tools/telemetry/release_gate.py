"""Check the deployed receiver and the two build resources inside a configured release package."""
import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import shutil
import struct
import tempfile
from urllib.parse import urlsplit
from urllib.request import build_opener, HTTPRedirectHandler
import zipfile


class KeepOrigin(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def receiver(tag, schema, endpoint):
    parts = urlsplit(endpoint)
    if (parts.scheme != "https" or not parts.hostname or parts.username or parts.password
            or parts.path != "/v1/batches" or parts.query or parts.fragment):
        raise ValueError("expected canonical HTTPS batch endpoint")
    if not re.fullmatch(r"v[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(?:-(?:alpha|beta|rc)\.?[0-9]{1,3})?", tag):
        raise ValueError("invalid release tag")
    canonical = json.dumps(json.loads(schema.read_bytes()), sort_keys=True, separators=(",", ":"),
                           ensure_ascii=False, allow_nan=False).encode()
    with build_opener(KeepOrigin()).open(f"https://{parts.netloc}/v1/compatibility/{tag}", timeout=15) as reply:
        data = reply.read(4097)
    if len(data) > 4096:
        raise ValueError("oversized compatibility response")
    result = json.loads(data)
    if (result.get("release_id") != tag or result.get("compatible") is not True or type(result.get("format")) is not int
            or result["format"] != 1 or result.get("schema_sha256") != sha256(canonical).hexdigest()):
        raise ValueError("receiver has not qualified this release and exact batch schema")
    return result["schema_sha256"]


def resources(stream, size):
    _, entries = pack_entries(stream, size, {b"build_info.json": 4096, b"telemetry_release.json": 4096})
    return {name: json.loads(data) for name, data in entries.items()}


def pack_entries(stream, size, limits):
    """Read selected raw entries and return the pack offset for artifact verification."""
    stream.seek(0)
    start = 0
    if stream.read(4) != b"GDPC":
        stream.seek(-12, 2)
        length, magic = struct.unpack("<Q4s", stream.read(12))
        start = size - length - 12
        if magic != b"GDPC" or not 0 <= start <= size - 40:
            raise ValueError("missing embedded Godot pack")
    stream.seek(start)
    magic, version, major, _, _, flags, base, directory = struct.unpack("<4sIIIIIQQ", stream.read(40))
    if magic != b"GDPC" or version not in (3, 4) or major != 4 or flags & ~2 or directory > size - start - 4:
        raise ValueError("unsupported package format")
    stream.seek(start + directory)
    count, = struct.unpack("<I", stream.read(4))
    if not 0 < count <= 200000:
        raise ValueError("invalid pack directory")
    found = {}
    for _ in range(count):
        length, = struct.unpack("<I", stream.read(4))
        if not 0 < length <= 16384:
            raise ValueError("invalid pack entry name")
        name = stream.read(length).rstrip(b"\0").removeprefix(b"res://")
        offset, length, _, flags = struct.unpack("<QQ16sI", stream.read(36))
        if name in limits:
            if name in found or flags or length > limits[name] or start + base + offset + length > size:
                raise ValueError("invalid or duplicate packaged release resource")
            found[name] = start + base + offset, length
    output = {}
    for name, (offset, length) in found.items():
        stream.seek(offset)
        output[name] = stream.read(length)
        if len(output[name]) != length:
            raise ValueError("truncated pack entry")
    return start, output


def packaged_resources(path):
    # Each distributed format has one primary embedded executable or app Resources pack.
    with zipfile.ZipFile(path) as archive:
        packs = [i for i in archive.infolist() if
                 i.filename in ("openrc-simulator.x86_64", "OpenRC Simulator.exe")
                 or ("/Contents/Resources/" in i.filename and i.filename.endswith(".pck"))]
        if len(packs) != 1:
            raise ValueError("expected one primary executable or app pack")
        entry = packs[0]
        # Random reads in a deflated ZIP member would decompress several GiB on each backward seek.
        with archive.open(entry) as member, tempfile.TemporaryFile() as stream:
            shutil.copyfileobj(member, stream, length=1024 * 1024)
            return resources(stream, entry.file_size)


def verify_disabled(path):
    data = packaged_resources(path)
    if data.get(b"build_info.json", {}).get("format") != "openrc-build v1":
        raise ValueError("missing packaged build identity")
    if b"telemetry_release.json" in data:
        raise ValueError("unexpected telemetry configuration in internal package")


def package(path, tag, commit, *, expected=None):
    data = packaged_resources(path)
    info = data.get(b"build_info.json", {})
    config = data.get(b"telemetry_release.json", {})
    if (info.get("format") != "openrc-build v1" or info.get("describe") != tag or info.get("commit") != commit
            or info.get("dirty") is not False):
        raise ValueError("packaged build identity does not match release")
    if config.get("format") != "openrc-telemetry-release v1" or not all(
            isinstance(config.get(k), str) and config[k].strip() for k in ("endpoint", "operator", "contact")):
        raise ValueError("missing telemetry configuration")
    if expected and any(config.get(k) != v for k, v in expected.items()):
        raise ValueError("packaged telemetry settings differ from configured release values")
    return sha256(json.dumps(config, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subs = parser.add_subparsers(dest="command", required=True)
    check = subs.add_parser("receiver")
    check.add_argument("tag")
    check.add_argument("--schema", type=Path, default=Path("research/telemetry/contracts/batch.schema.json"))
    check = subs.add_parser("package")
    check.add_argument("tag")
    check.add_argument("commit")
    check.add_argument("zips", nargs="+", type=Path)
    check = subs.add_parser("disabled")
    check.add_argument("zips", nargs="+", type=Path)
    args = parser.parse_args()
    if args.command == "receiver":
        print("Qualified receiver contract", args.tag, receiver(args.tag, args.schema, os.environ["OPENRC_TELEMETRY_ENDPOINT"]))
    elif args.command == "disabled":
        for path in args.zips:
            verify_disabled(path)
            print(path.name, "telemetry unavailable")
    else:
        expected = {k: os.environ["OPENRC_TELEMETRY_" + k.upper()] for k in ("endpoint", "operator", "contact")}
        for path in args.zips:
            print(path.name, package(path, args.tag, args.commit, expected=expected))


if __name__ == "__main__":
    main()
