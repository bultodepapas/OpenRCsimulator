"""MP-PUB-02b. Stage the Windows x86-64 Club client after the NK-4 build."""
import argparse
import json
import os
from pathlib import Path
import platform
import runpy
import shutil
import subprocess
import sys
import tempfile
import zipfile

import build_quiche as quic

ROOT = quic.ROOT
CODEC = ROOT / "shared/multiplayer"
TARGET = "x86_64-pc-windows-msvc"
LIBRARY = "openrc_quiche.dll"
DESCRIPTOR = """[configuration]
entry_symbol = "openrc_flight_codec_init"
compatibility_minimum = "4.7"
reloadable = false
[libraries]
windows.x86_64 = "codec.dll"
"""


def inputs():
    return quic.inputs() | {"windows_builder": quic.digest(Path(__file__))}


def build_quic(work, package, offline):
    # Keep the MinGW include overrides from NK-4 out of bindgen and MSVC.
    env = {name: value for name, value in os.environ.items()
           if name not in {"C_INCLUDE_PATH", "CPLUS_INCLUDE_PATH", "RUSTFLAGS", "RUSTC_WRAPPER",
                           "CMAKE_GENERATOR", "CMAKE_TOOLCHAIN_FILE", "CC", "CXX", "CFLAGS", "CXXFLAGS"}}
    target_dir = work / "target"
    home = Path(env.get("CARGO_HOME", Path.home() / ".cargo")).resolve()
    flags = ["-Ctarget-feature=+crt-static",
             *[f"--remap-path-prefix={path}=/openrc/{name}"
               for path, name in ((work, "work"), (home, "cargo"), (quic.CRATE, "adapter"))]]
    env.update(CARGO_TARGET_DIR=str(target_dir), CARGO_BUILD_JOBS="2", CARGO_INCREMENTAL="0",
               CARGO_HOME=str(home), CARGO_ENCODED_RUSTFLAGS="\x1f".join(flags), SOURCE_DATE_EPOCH="0")

    def run(*args):
        return subprocess.check_output(args, env=env, cwd=quic.CRATE, encoding="utf-8").strip()

    sources = inputs()
    rust, cargo, cmake = run("rustc", "-vV"), run("cargo", "-V"), run("cmake", "--version").splitlines()[0]
    if (f"commit-hash: {quic.RUST_REVISION}" not in rust or f"host: {TARGET}" not in rust
            or not cargo.startswith("cargo 1.100.1 (3acc79c0c ") or cmake != "cmake version 3.31.10"):
        raise ValueError("Expected native Rust/Cargo 1.100.1 MSVC x64 and CMake 3.31.10")
    if not offline:
        run("cargo", "fetch", "--locked", "--target", TARGET)
    graph = json.loads(run("cargo", "metadata", "--format-version=1", "--filter-platform", TARGET, "--frozen"))
    # An explicit target keeps CRT flags off host build scripts and proc macros.
    log = run("cargo", "rustc", "--target", TARGET, "--release", "--frozen",
              "--message-format=json-render-diagnostics")
    built = {event["package_id"] for event in map(json.loads, log.splitlines())
             if event["reason"] == "compiler-artifact"}
    quic.collect(package, graph, built, Path(run("rustc", "--print", "sysroot")))
    release = target_dir / TARGET / "release"
    (package / "lib").mkdir()
    shutil.copyfile(release / LIBRARY, package / "lib" / LIBRARY)
    if sources != inputs():
        raise ValueError("Windows Club inputs changed during the build")
    receipt = dict(target=TARGET, inputs=sources, tools=dict(rust=rust, cargo=cargo, cmake=cmake),
                   files=quic.inventory(package))
    (package / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return release / (LIBRARY + ".lib")


def stage(package, runtime, bindings):
    receipt = json.loads((package / "receipt.json").read_bytes())
    files = quic.inventory(package)
    sources = inputs()
    required = {"include/quiche.h": quic.HEADER_HASH, "Cargo.lock": sources["Cargo.lock"], "LICENSE": sources["LICENSE"]}
    regular = required.keys() | {"dependencies.json", "lib/" + LIBRARY}
    if (receipt["target"] != TARGET or receipt["inputs"] != sources or receipt["files"] != files
            or not required.items() <= files.items()
            or {name for name in files if not name.startswith("notices/")} != regular
            or "notices/rust/COPYRIGHT-library.html" not in files
            or "notices/boring-sys-5.7.2/deps/boringssl/LICENSE" not in files):
        raise ValueError("Invalid Windows Club package")
    # Setup has a fixed file inventory. Keep all third-party notices together.
    with zipfile.ZipFile(runtime / "quiche-notices.zip", "x", zipfile.ZIP_DEFLATED) as archive:
        for name in ["receipt.json", *files]:
            if name.startswith("notices/") or "/" not in name:
                archive.write(package / name, "quiche/" + name)
    shutil.copyfile(package / "lib" / LIBRARY, runtime / LIBRARY)
    if quic.digest(runtime / LIBRARY) != files["lib/" + LIBRARY]:
        raise ValueError("Windows Club DLL changed while staging")
    shutil.copyfile(bindings / "LICENSE.md", runtime / "LICENSE.godot-cpp.md")
    shutil.copyfile(ROOT / "LICENSE", runtime / "LICENSE")
    shutil.copyfile(Path(__file__).with_name("PLAY.md"), runtime / "PLAY.md")
    (runtime / "codec.gdextension").write_text(DESCRIPTOR, encoding="utf-8", newline="\n")


def credentials(work):
    # Use Git for Windows, avoiding both the WSL bash shim and MSYS conversion
    # of OpenSSL subjects like /CN=relay.openrc.test into Windows paths.
    git = Path(subprocess.check_output(["git", "--exec-path"], text=True).strip())
    root = next((p for p in git.parents if (p / "usr/bin/bash.exe").is_file()), None)
    if not root:
        raise ValueError("Windows loopback tests require Git for Windows with Bash and OpenSSL")
    env = os.environ.copy()
    env["MSYS2_ARG_CONV_EXCL"] = "*"
    env["PATH"] = os.pathsep.join((str(root / "mingw64/bin"), str(root / "usr/bin"), env["PATH"]))
    fixture = work / "fixture"
    fixture.mkdir()
    script = Path(__file__).with_name("trial_credentials.sh").resolve()
    subprocess.run([root / "usr/bin/bash.exe", "--noprofile", "--norc", script.as_posix()],
                   cwd=fixture, env=env, check=True, timeout=60)
    return fixture


def native_check(work, fixture, compiler, name, marker, *args):
    test = work / (name + ".exe")
    subprocess.run([*compiler, CODEC / (name + ".cpp"), *args, "-o", test], cwd=work, check=True)
    result = subprocess.check_output([test, fixture], cwd=work, text=True, timeout=60)
    print(result, end="")
    if marker not in result:
        raise ValueError(f"Missing {name} result")


def check_imports(runtime, dll_imports):
    # The build host and Python itself can supply compiler runtimes missing
    # on a player's PC. Inspect the imports before the DLL-load smoke.
    for name in (LIBRARY, "codec.dll"):
        imports = {dll.lower() for dll in dll_imports(runtime / name)}
        if not imports or (name == "codec.dll" and LIBRARY not in imports):
            raise ValueError(f"Unexpected Club imports for {name}")
        runtimes = ("libgcc", "libstdc++", "libwinpthread", "vcruntime", "msvcp1", "concrt")
        unwanted = sorted(dll for dll in imports if dll.startswith(runtimes))
        if unwanted:
            raise ValueError(f"{name} depends on compiler runtimes {unwanted}")


def build(output, bindings, offline):
    if platform.system() != "Windows" or platform.machine().lower() not in ("amd64", "x86_64"):
        raise ValueError("Build the Windows Club client on a native x86-64 Windows host")
    if output.exists():
        raise ValueError("Choose a new Windows Club directory")
    lock = json.loads((ROOT / "research/native-kernel/toolchain-lock.json").read_bytes())
    archive = bindings / "bin/libgodot-cpp.windows.template_release.x86_64.a"
    if (not archive.is_file() or subprocess.check_output(["git", "-C", bindings, "rev-parse", "HEAD"],
                                                         text=True).strip() != lock["godot_cpp"]["commit"]):
        raise ValueError("Expected the pinned NK-4 MinGW godot-cpp build")
    kernel = runpy.run_path(str(ROOT / "research/native-kernel/build_windows.py"))
    toolchain = dict(target=subprocess.check_output(["g++", "-dumpmachine"], text=True).strip(),
                     compiler_version=subprocess.check_output(["g++", "-dumpfullversion"], text=True).strip(),
                     mingw_runtime=kernel["_mingw_runtime_version"]())
    if toolchain != kernel["WINDOWS_TOOLCHAIN"]:
        raise ValueError(f"Use the same MinGW-w64 toolchain as NK-4, found {toolchain}")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        work = Path(temp)
        package, runtime = work / "package", work / "runtime"
        package.mkdir()
        runtime.mkdir()
        compiler = ["g++", "-std=c++17", "-O1", "-Wall", "-Wextra", "-static", "-static-libgcc",
                    "-static-libstdc++", "-D_WIN32_WINNT=0x0A00", "-DWIN32_LEAN_AND_MEAN", "-DNOMINMAX",
                    "-I", CODEC]
        libs = ["-lws2_32", "-liphlpapi", "-lbcrypt", "-ladvapi32"]
        fixture = credentials(work)
        native_check(work, fixture, compiler, "test_invitation", "MP-PUB invitations PASS.", *libs)
        imports = build_quic(work, package, offline)
        stage(package, runtime, bindings)
        shutil.copyfile(runtime / LIBRARY, work / LIBRARY)
        native_check(work, fixture, compiler, "test_windows", "MP-PUB Windows loopback PASS.",
                     "-I", package / "include", CODEC / "transport.cpp", imports, *libs)
        # Only the C ABI crosses from the NK-4 compiler into the Rust DLL.
        subprocess.run([*compiler, "-shared", "-DOPENRC_CLUB_TRIAL", "-DTHREADS_ENABLED", "-DGDEXTENSION",
                        "-DWINDOWS_ENABLED", "-I", package / "include", "-isystem", bindings / "include",
                        "-isystem", bindings / "gen/include", "-isystem", bindings / "gdextension",
                        ROOT / "app/networking/native/pose_codec.cpp", CODEC / "pose.cpp", CODEC / "lifecycle.cpp",
                        CODEC / "transport.cpp", archive, imports, *libs, "-o", runtime / "codec.dll"],
                       cwd=work, check=True)
        check_imports(runtime, kernel["dll_imports"])
        # Probe both exports in a short-lived process so Windows unlocks the files before staging.
        subprocess.run([sys.executable, "-I", "-c",
                        'import ctypes, pathlib; root = pathlib.Path.cwd(); '
                        'ctypes.CDLL(str(root/"openrc_quiche.dll")).openrc_quiche_config_new; '
                        'ctypes.CDLL(str(root/"codec.dll")).openrc_flight_codec_init'], cwd=runtime, check=True)
        runtime.rename(output)
        print("MP-PUB Windows Club", output, quic.digest(output / "codec.dll"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New experimental-club directory")
    parser.add_argument("--offline", action="store_true", help="Use the existing Cargo cache")
    kernel = Path(os.environ.get("OPENRC_NK_TOOL_ROOT", ROOT / "tmp/native-kernel-windows"))
    parser.add_argument("--bindings", type=Path, default=kernel / "godot-cpp")
    options = parser.parse_args()
    build(options.output.resolve(), options.bindings.resolve(), options.offline)
