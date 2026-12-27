"""Verify the experimental Club payload in the final Linux ZIP against the local build."""
import hashlib
import json
from pathlib import Path
import stat
import sys
import zipfile


def verify(archive, package, runtime):
    prefix = "experimental-club/"
    executable = {"club", "openrc-club", "serve_lan.sh", "trial_credentials.sh"}
    names = executable | {"codec.so", "codec.gdextension", "PLAY.md", "LICENSE", "LICENSE.godot-cpp.md"}
    expected = {name: runtime / name for name in names}
    expected["quiche/receipt.json"] = package / "receipt.json"
    receipt = json.loads((package / "receipt.json").read_bytes())
    for name in receipt["files"]:
        if name != "include/quiche.h":
            directory = "cloudflare-quiche/0.30.2/" if name.startswith("lib/") else "quiche/"
            expected[directory + name] = package / name
    with zipfile.ZipFile(archive) as bundle:
        for entry in bundle.infolist():
            if entry.is_dir() or not entry.filename.startswith(prefix):
                continue
            name = entry.filename.removeprefix(prefix)
            path = expected.pop(name, None)
            mode = entry.external_attr >> 16
            if path is None or not stat.S_ISREG(mode) or (name in executable and not mode & stat.S_IXUSR):
                raise ValueError(f"Unexpected Club member or permissions: {name}")
            with bundle.open(entry) as member, path.open("rb") as source:
                if hashlib.file_digest(member, "sha256").digest() != hashlib.file_digest(source, "sha256").digest():
                    raise ValueError(f"Changed Club member: {name}")
    if expected:
        raise ValueError(f"Missing Club members: {sorted(expected)}")


if __name__ == "__main__":
    verify(*map(Path, sys.argv[1:]))
