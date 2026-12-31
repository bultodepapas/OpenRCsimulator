"""Verify an externally staged Windows pilot against the managed attempt's pins."""

from pathlib import Path
import re
import struct

from tools.release.manifest import read_json, require
from tools.testqueue import snapshots
from tools.vr import pilot_kit, pilot_source, windows_export


PINS = "pilot-binaries.json"
DEVELOPMENT = "vr-development.json"
DEVELOPMENT_FORMAT = "openrc-vr-development-v1"


def _sha256(value):
    return isinstance(value, str) and re.fullmatch("[0-9a-f]{64}", value)


def _check_pe(path: Path, *, dll: bool) -> None:
    """Check AMD64, PE32+ and the executable/DLL characteristics on the pinned image."""
    with path.open("rb") as stream:
        dos = stream.read(64)
        require(len(dos) == 64 and dos.startswith(b"MZ"), f"Invalid DOS header in {path}")
        offset, = struct.unpack_from("<I", dos, 60)
        stream.seek(offset)
        header = stream.read(26)
        require(offset >= 64 and len(header) == 26, f"Missing PE header in {path}")
        magic, machine, count, optional, flags, fmt = struct.unpack("<4sHH12xHHH", header)
        expected = 0x2002 if dll else 0x0002
        require(magic == b"PE\0\0" and machine == 0x8664 and 0 < count <= 96
                and optional >= 2 and offset + 24 + optional + count * 40 <= path.stat().st_size
                and flags & 0x2002 == expected and fmt == 0x20B, f"Unexpected x64 PE image in {path}")


def verify(root: Path, kits: Path) -> tuple[Path, dict, dict]:
    """Return the exact executable, source receipt and pins. Keep the kit immutable through launch."""
    vr = root.absolute() / "tools/vr"
    development = (vr / DEVELOPMENT).exists()
    if development:
        require(not (vr / pilot_source.RECEIPT).exists(), "Ambiguous VR source receipts")
    receipt = DEVELOPMENT if development else pilot_source.RECEIPT
    for name in (receipt, PINS):
        snapshots._file_stat(vr / name)
    identity = read_json(vr / receipt)
    expected = read_json(vr / PINS)
    require(isinstance(expected, dict) and set(expected) == set(pilot_kit.BINARIES)
            and all(_sha256(value) for value in expected.values()), "Invalid pilot binary pins")
    if development:
        # A local debug experiment has no clean pilot identity. Bind the frozen
        # inventory to this exact export and keep it out of the pilot verdict.
        inventory = vr / "edition.json"
        require(isinstance(identity, dict) and _sha256(identity.get("snapshot_sha256"))
                and snapshots._read_hash(inventory, snapshots._file_stat(inventory)) == identity["snapshot_sha256"]
                and identity.get("format") == DEVELOPMENT_FORMAT
                and isinstance(identity.get("compare_replay", False), bool)
                and isinstance(identity.get("compare_msaa", False), bool)
                and isinstance(identity.get("time_spotter", False), bool)
                and (not identity.get("compare_msaa") or identity.get("compare_replay"))
                and (not identity.get("time_spotter") or
                     (identity.get("compare_replay") and not identity.get("compare_msaa")))
                and identity.get("sha256") == expected, "Invalid VR development receipt")
    else:
        require(isinstance(identity, dict) and identity.get("format") != DEVELOPMENT_FORMAT
                and _sha256(identity.get("inputs_sha256")), "Invalid pilot input digest")
        pilot_source.build_info(identity)

    folder = kits.absolute() / expected[pilot_kit.EXE]
    snapshots._check_no_links(folder)
    require({item.name for item in folder.iterdir()} == set(expected), "Unexpected pilot kit contents")
    for name, digest in expected.items():
        path = folder / name
        require(snapshots._read_hash(path, snapshots._file_stat(path)) == digest, f"Pilot hash mismatch for {name}")
    exe = folder / pilot_kit.EXE
    _check_pe(exe, dll=False)
    _check_pe(folder / "openrc_vr_exit.dll", dll=True)
    windows_export.validate(exe, None if development else identity)
    return exe, identity, expected
