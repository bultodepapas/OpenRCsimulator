"""Build only the XR session helper with the native job's existing pinned toolchain."""

import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from tools.vr import pilot_kit, windows_exit

ROOT = Path(__file__).resolve().parents[2]
SDK = "https://raw.githubusercontent.com/KhronosGroup/OpenXR-SDK/release-1.1.53/"


def fetch(remote, destination, expected):
    subprocess.run(["curl", "--fail", "--silent", "--show-error", "--retry", "3", "--max-time", "30",
                    SDK + remote, "-o", str(destination)], check=True)
    windows_exit.require(destination, expected)


def build(out, *, windows=os.name == "nt"):
    out.mkdir(parents=True)
    with tempfile.TemporaryDirectory() as scratch:
        headers = Path(scratch)
        (headers / "openxr").mkdir()
        for name, digest in windows_exit.HEADERS.items():
            fetch("include/openxr/" + name, headers / "openxr" / name, digest)
        fetch("LICENSE", out / "LICENSE.OpenXR-SDK", pilot_kit.NOTICES["LICENSE.OpenXR-SDK"])
        if windows:
            cpp = Path(os.environ["OPENRC_NK_TOOL_ROOT"]) / "godot-cpp"
            return windows_exit.compile_bridge(ROOT, cpp, Path(shutil.which("g++")), headers, out)
        subprocess.run(["bash", "tools/vr/build_exit.sh"], cwd=ROOT, check=True,
                       env=dict(os.environ, OPENXR_INCLUDE_DIR=str(headers), OPENRC_VR_EXIT_OUTPUT=str(out)))
        return out / "libopenrc_vr_exit.so"


if __name__ == "__main__":
    library = build(Path("tmp/vr-bridge").resolve())
    digest = hashlib.sha256(library.read_bytes()).hexdigest()
    print(library.name, digest)
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="ascii") as output:
            print("digest=" + digest, file=output)
