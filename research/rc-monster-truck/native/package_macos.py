#!/usr/bin/env python3
"""Prepare and verify the car evaluator in the standard universal macOS release."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import struct
import zipfile

import build_macos as builder


ground = builder.ground
pck = builder.load_builder("release_pack_resources", ground.ROOT / "tools/telemetry/release_gate.py")
LIBRARY = "Contents/Frameworks/" + builder.LIBRARY
DESCRIPTOR = "Contents/Resources/openrc_ground_vehicle_macos.gdextension"
LICENSE = "LICENSE.godot-cpp.md"
DESCRIPTOR_BYTES = ground.extension_descriptor("../Frameworks/", macos=True).encode()
ARM64 = 0x0100000c


def digest(data):
    return hashlib.sha256(data).hexdigest()


def qualified_payload(artifacts):
    lock = ground.locked.load_lock()
    row = json.loads((artifacts / "build-receipt.macos.json").read_bytes())
    source = (artifacts / "lib" / builder.LIBRARY).read_bytes()
    tc = builder.mac._validated_toolchain(row["toolchain"])
    inputs = {
        "toolchain": tc, "flags": builder.mac.STRICT_FLAGS, "bindings": lock["godot_cpp"]["commit"],
        "lock_sha256": ground.sha256_file(ground.HERE / "toolchain-lock.json"),
        "builders_sha256": [ground.sha256_file(Path(p)) for p in (
            builder.__file__, ground.__file__, ground.SHARED_BUILDER, builder.mac.__file__)],
    }
    expected = {
        "platform": "macos", "architecture": "arm64", "backend": "native",
        "abi_version": lock["native_abi_version"], "backend_version": lock["backend_version"],
        "solver_version": lock["solver_version"], "source_sha256": ground.source_digest(),
        "binary_sha256": digest(source), "toolchain_sha256": digest(builder.canonical(inputs).encode()),
        "engine_sha256": builder.mac.engine_policy.OFFICIAL_ARM64_SHA256,
    }
    if type(row.get("abi_version")) is not int or any(row.get(k) != v for k, v in expected.items()):
        raise ValueError("Mac artifact differs from current ground sources, binary or locked toolchain")
    log = (artifacts / "parity-macos-latest.log").read_text()
    header, output = log.split("\n\n", 1)
    required_header = {k: row[k] for k in ("platform", "source_sha256", "toolchain_sha256", "binary_sha256")}
    required_header.update(godot_version=lock["godot"]["version"], extension_target="template_release",
                           engine_debug_build=True)
    if (json.loads(header) != required_header or ground._godot_error_lines(output)
            or not re.fullmatch(r"OPENRC_NATIVE_PARITY_OK checks=[1-9][0-9]*", output.strip().splitlines()[-1])
            or not re.search(r"^OPENRC_NATIVE_GEOMETRY_CORE points=[1-9]\d* checks=[1-9]\d* failures=0$", output, re.M)):
        raise ValueError("Missing or mismatched successful Mac ground parity evidence")
    license_bytes = (artifacts / LICENSE).read_bytes()
    sources = json.loads((ground.SHARED_BUILDER.parent / "sources.json").read_bytes())["sources"]
    if not any(s.get("component") == "godot-cpp bindings" and s.get("revision") == lock["godot_cpp"]["commit"]
               and s.get("license_file_sha256") == digest(license_bytes.replace(b"\r\n", b"\n")) for s in sources):
        raise ValueError("Wrong godot-cpp licence")

    # Godot repacks thin Mach-O files in universal templates. Supply the finished single-slice
    # container so the export preserves its bytes, including the original signed ARM64 slice.
    magic, cpu, subtype, filetype = struct.unpack_from("<IIII", source)
    if (magic, cpu, filetype) != (0xfeedfacf, ARM64, 6):
        raise ValueError("Expected the qualified thin ARM64 Mach-O dylib")
    align = 14
    offset = 1 << align
    fat_header = struct.pack(">7I", 0xcafebabe, 1, cpu, subtype, offset, len(source), align)
    library = fat_header.ljust(offset, b"\0") + source
    package_row = dict(row, binary_sha256=digest(library), qualified_binary_sha256=digest(source))
    receipt = {k: row[k] for k in ("backend", "backend_version", "abi_version", "solver_version")}
    receipt.update(format="openrc-ground-vehicle-native-receipt", development_host_only=False,
                   package_scope="macos-arm64-release", platforms={"macos": package_row})
    return library, builder.canonical(receipt).encode(), license_bytes


def prepare(artifacts, template, out):
    library, receipt, license_bytes = qualified_payload(artifacts)
    # The release uses the stock macos.zip verified by app/get-templates.sh.
    getter = (ground.ROOT / "app/get-templates.sh").read_text()
    names = re.search(r"^NEEDED=\(([^)]+)\)", getter, re.M).group(1).split()
    pins = re.search(r"^MEMBER_SHA512=\(([^)]+)\)", getter, re.M).group(1).split()
    out.mkdir(parents=True, exist_ok=False)
    dest = out / "macos.zip"
    shutil.copyfile(template, dest)
    with dest.open("rb") as stream:
        if hashlib.file_digest(stream, "sha512").hexdigest() != pins[names.index("macos.zip")]:
            raise ValueError("Expected the official pinned macos.zip export template")
    with zipfile.ZipFile(dest, "a", compression=zipfile.ZIP_DEFLATED) as archive:
        for name, data in ((LIBRARY, library), (DESCRIPTOR, DESCRIPTOR_BYTES)):
            archive.writestr("macos_template.app/" + name, data)
    (out / LICENSE).write_bytes(license_bytes)
    (out / "build-receipt.json").write_bytes(receipt)
    print(f"OPENRC_GROUND_MACOS_EXPORT={out.resolve()}")


def verify(artifacts, path):
    library, receipt, license_bytes = qualified_payload(artifacts)
    with zipfile.ZipFile(path) as archive:
        for name, expected in ((LIBRARY, library), (DESCRIPTOR, DESCRIPTOR_BYTES)):
            entries = [info for info in archive.infolist() if info.filename.endswith(".app/" + name)]
            if len(entries) != 1 or archive.read(entries[0]) != expected:
                raise ValueError(f"Export did not preserve qualified {name}")
        packs = [info for info in archive.infolist() if "/Contents/Resources/" in info.filename
                 and info.filename.endswith(".pck")]
        if len(packs) != 1:
            raise ValueError("Expected one macOS Resources pack")
        prefix = b"native/ground_vehicle/macos/"
        expected_files = {prefix + b"build-receipt.json": receipt, prefix + LICENSE.encode(): license_bytes}
        limits = {name: len(content) for name, content in expected_files.items()}
        with archive.open(packs[0]) as member:
            if pck.packed_resource_bytes(member, packs[0].file_size, limits) != expected_files:
                raise ValueError("Packaged Mac receipt or license differs from the qualified inputs")
    print(f"Verified signed ARM64 ground evaluator, descriptor, receipt and license in {path}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    stage = commands.add_parser("prepare")
    stage.add_argument("--template", required=True, type=Path)
    stage.add_argument("--out", type=Path, required=True)
    check = commands.add_parser("verify")
    check.add_argument("--zip", type=Path, required=True)
    for command in (stage, check):
        command.add_argument("--artifacts", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "prepare":
        prepare(args.artifacts, args.template, args.out)
    else:
        verify(args.artifacts, args.zip)


if __name__ == "__main__":
    main()
