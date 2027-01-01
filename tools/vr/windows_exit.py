"""Build the same optional OpenXR exit bridge in the private Windows attempt."""

from hashlib import sha256
import os
from pathlib import Path
import shutil
import subprocess

HEADERS = {
    "openxr.h": "6583dbced9d84b46f493d8de4f8500723eb72b0a01a385172e1ad43e0fc4b319",
    "openxr_platform_defines.h": "59a5369c34013beeea505aa0465768acad558ac016bab3320780e2a653a07bfb",
}


def require(path: Path, digest: str) -> None:
    if sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f"Unexpected VR exit input at {path}")


def build(root: Path, tools: Path) -> Path:
    # Reuse DEVIL's Windows kernel toolchain read-only. No OpenXR runtime
    # library gets linked. The active instance supplies the dispatch function.
    toolchain = tools.parents[1] / "nk-toolchain"
    cpp = toolchain / "tool-root-final/godot-cpp"
    compiler = toolchain / "mingw/components-20.0/bin/g++.exe"
    archive = cpp / "bin/libgodot-cpp.windows.template_release.x86_64.a"
    require(archive, "8a97bcb04286fa0922e2dcb9c979cc238ca5ac7b788159f219c0e74af569e812")
    out = root / "app/native/vr_exit"
    out.mkdir(parents=True)
    return compile_bridge(root, cpp, compiler, tools / "exit", out)


def compile_bridge(root: Path, cpp: Path, compiler: Path, headers: Path, out: Path) -> Path:
    archive = cpp / "bin/libgodot-cpp.windows.template_release.x86_64.a"
    for name, digest in HEADERS.items():
        require(headers / "openxr" / name, digest)
    (out / ".gdignore").touch()
    target = out / "openrc_vr_exit.dll"
    subprocess.run([str(compiler), "-std=c++17", "-shared", "-static", "-O2", "-Wl,--exclude-libs,ALL",
                    "-I", str(cpp / "include"), "-I", str(cpp / "gen/include"), "-I", str(headers),
                    str(root / "tools/vr/session_exit.cpp"), str(archive), "-o", str(target)],
                   env=dict(os.environ, PATH=str(compiler.parent) + os.pathsep + os.environ["PATH"]),
                   check=True, timeout=120)
    shutil.copyfile(cpp / "LICENSE.md", out / "LICENSE.godot-cpp.md")
    (out / "vr_exit.gdextension").write_text(
        '[configuration]\nentry_symbol = "openrc_vr_exit_init"\ncompatibility_minimum = "4.8"\n'
        '\n[libraries]\nwindows.x86_64 = "res://native/vr_exit/openrc_vr_exit.dll"\n', encoding="ascii")
    return target
