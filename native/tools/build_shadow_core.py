"""Install the optional flight shadow fitter against the existing pinned godot-cpp build."""
import argparse
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bindings", type=Path)
    parser.add_argument("--cxx", default=os.environ.get("CXX", "c++"))
    args = parser.parse_args()
    system = {"Linux": "linux", "Darwin": "macos", "Windows": "windows"}[platform.system()]
    arch = {"AMD64": "x86_64", "aarch64": "arm64"}.get(platform.machine(), platform.machine())
    tool_root = {"linux": "native-kernel", "windows": "native-kernel-windows",
                 "macos": "native-kernel-macos/work/candidate/dependencies"}[system]
    bindings = (args.bindings or ROOT / "tmp" / tool_root / "godot-cpp").resolve()
    archive = bindings / "bin" / f"libgodot-cpp.{system}.template_release.{arch}.a"
    if not archive.is_file():
        parser.error(f"Missing {archive}. Build the pinned native kernel first.")
    suffix = {"linux": "so", "macos": "dylib", "windows": "dll"}[system]
    name = f"openrc_shadow_core.{system}.{arch}.{suffix}"
    flags = ["-dynamiclib", "-DUNIX_ENABLED", "-DMACOS_ENABLED"] if system == "macos" else [
        "-shared", "-static-libstdc++", "-static-libgcc",
        *(["-DUNIX_ENABLED", "-DLINUX_ENABLED"] if system == "linux" else ["-DWINDOWS_ENABLED", "-static"])]
    if system == "macos":
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
        flags.extend(["-isysroot", sdk, "-isystem", f"{sdk}/usr/include/c++/v1"])
    core = ROOT / "native/render/shadows/core"
    output = ROOT / "app/native/shadow_core"
    output.mkdir(parents=True, exist_ok=True)
    (output / ".gdignore").touch()
    with tempfile.TemporaryDirectory(dir=output) as temp:
        binary = Path(temp) / name
        subprocess.run([args.cxx, "-std=c++20", "-O2", "-fPIC", "-fvisibility=hidden", "-fexceptions",
                        "-fno-fast-math", "-ffp-contract=off", "-DTHREADS_ENABLED", "-DNDEBUG",
                        "-DGDEXTENSION", *flags, f"-I{bindings}/include", f"-I{bindings}/gen/include",
                        f"-I{core}", f"-I{ROOT}/native/presentation/include",
                        ROOT / "native/apps/shadow_core/extension.cpp", core / "cascades.cpp",
                        archive, "-o", binary], check=True)
        shutil.copyfile(bindings / "LICENSE.md", output / "godot-cpp-LICENSE.md")
        binary.replace(output / name)
        descriptor = Path(temp) / "shadow_core.gdextension"
        descriptor.write_text('[configuration]\nentry_symbol = "openrc_shadow_core_init"\n'
                              'compatibility_minimum = "4.7"\n\n[libraries]\n'
                              f'{system}.{arch} = "res://native/shadow_core/{name}"\n', encoding="utf-8")
        descriptor.replace(output / descriptor.name)
    print(output / name)


if __name__ == "__main__":
    main()
