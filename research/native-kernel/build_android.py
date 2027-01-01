#!/usr/bin/env python3
"""AND-02. Cross-build an isolated, unqualified Android ARM64 research library on Linux."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

import build as kernel

sys.path.insert(0, str(kernel.ROOT))
from tools.android import native

locked = kernel.locked
NAME = "openrc_native_kernel.android.arm64"
ENTRY = "openrc_native_kernel_library_init"


def descriptor(lock):
    return (f'[configuration]\nentry_symbol = "{ENTRY}"\ncompatibility_minimum = "{lock["godot"]["extension_api"]}"\n'
            f'reloadable = false\n\n[libraries]\nandroid.arm64 = "lib/lib{NAME}.so"\n').encode()


def toolchain(sdk: Path, policy: dict) -> Path:
    ndk = sdk.resolve() / "ndk" / policy["ndk_version"]
    properties = (ndk / "source.properties").read_text(encoding="utf-8")
    if re.findall(r"^Pkg\.Revision\s*=\s*(\S+)", properties, re.M) != [policy["ndk_version"]]:
        raise ValueError("Android NDK revision differs from toolchain-lock.json")
    binary = ndk / "toolchains/llvm/prebuilt/linux-x86_64/bin"
    for name in ("clang++", "ld.lld", "llvm-ar", "llvm-readelf", "llvm-nm"):
        if not (binary / name).is_file() or not os.access(binary / name, os.X_OK):
            raise ValueError(f"missing NDK tool {binary / name}")
    return binary


def verify_command(args, binary, policy, *, link=False):
    kernel.refuse_options("Android", args)
    if not args or Path(args[0]) != binary / "clang++":
        raise ValueError("expected pinned NDK clang++")
    expected = ["--target=aarch64-linux-android" + str(policy["min_sdk"]), "-march=armv8-a"]
    if [a for a in args if a.startswith(("--target", "-target", "-march", "-mcpu", "--sysroot",
                                        "-isysroot", "-mabi", "-Xclang", "-flto"))] != expected:
        raise ValueError("wrong Android target, minimum API or architecture")
    if link:
        if not {"-shared", "-Wl,-z,defs", "-Wl,-z,max-page-size=16384"} <= set(args):
            raise ValueError("expected 16 KB Android shared library link")
        return
    fp = [a for a in args if a.startswith(kernel.FLOATING_POINT_PREFIXES)]
    if fp != policy["floating_point_flags"] or "-fPIC" not in args or "-DANDROID_ENABLED" not in args:
        raise ValueError("wrong Android floating-point or platform flags")
    if [a for a in args if a in ("-fexceptions", "-fno-exceptions")][-1:] != ["-fexceptions"]:
        raise ValueError("kernel requires exceptions")


def verify_units(database, binary, policy, *, mutant=False):
    units = kernel.kernel_compile_commands(database)
    for args in units.values():
        definitions = [a for a in args if "NK_MUTATION" in a]
        if definitions != (["-DNK_MUTATION=1"] if mutant else []):
            raise ValueError("wrong Android negative control flags")
    rows = json.loads(database.read_text(encoding="utf-8"))
    if len(rows) <= len(units):
        raise ValueError("missing godot-cpp compilation commands")
    for row in rows:
        args = row.get("arguments") or kernel.split_command(row["command"])
        verify_command(args, binary, policy)
    return {"kernel": sorted(units), "total": len(rows)}


def inspect(library, binary):
    with library.open("rb") as stream:
        info = native.inspect_elf(stream, library.stat().st_size, library.name)
    symbols = subprocess.check_output([binary / "llvm-nm", "-D", library], text=True)
    if not re.search(r"\bT " + ENTRY + r"$", symbols, re.M) or not re.search(r"\bU pow(?:@\S+)?$", symbols, re.M):
        raise ValueError("missing GDExtension entry point or runtime pow import")
    dynamic = subprocess.check_output([binary / "llvm-readelf", "-d", library], text=True)
    deps = sorted(re.findall(r"\(NEEDED\).*?\[([^\]]+)\]", dynamic))
    if not {"libc.so", "libm.so", "libc++_shared.so"} <= set(deps) or set(deps) - {
            "libc.so", "libm.so", "libc++_shared.so", "libdl.so", "liblog.so", "libandroid.so"}:
        raise ValueError(f"unexpected Android dependencies: {deps}")
    return dict(info, dependencies=deps, entry=ENTRY)


def build(out, sdk, jobs, commands_only, *, mutant=False):
    lock = locked.load_lock()
    policy = lock["android"]
    binary = toolchain(sdk, policy)
    out = out.resolve()
    if not out.is_relative_to((kernel.ROOT / "tmp").resolve()):
        raise ValueError("use a new output directory under tmp/")
    out.mkdir(parents=True)
    before = kernel.source_digest()
    locked.TOOL_ROOT = out / "tools"
    scons = locked.ensure_scons(lock)
    cpp = locked.ensure_godot_cpp(lock)
    profile = lock["godot_cpp"]["build_profile"]
    path = out / "build_profile.json"
    path.write_text(json.dumps(profile["content"], sort_keys=True, separators=(",", ":")) + "\n", encoding="utf-8")
    if kernel.sha256_file(path) != profile["sha256"]:
        raise ValueError("unexpected godot-cpp build profile")
    script = locked.sconstruct_text(cpp, locked.SOURCES, out / "lib", path, lock["godot"]["extension_api"])
    anchor = "env.Append(CPPPATH=[source_dir])"
    if script.count(anchor) != 1 or script.count("openrc_slipstream") != 1:
        raise ValueError("shared SConstruct changed")
    flags = 'env.Append(CXXFLAGS=["-fexceptions"], LINKFLAGS=["-Wl,-z,defs", "-Wl,-z,max-page-size=16384"])'
    if mutant:
        flags += '\nenv.Append(CXXFLAGS=["-DNK_MUTATION=1"])'
    script = script.replace(anchor, flags + "\n" + anchor).replace("openrc_slipstream", NAME)
    (out / "SConstruct").write_text(script, encoding="utf-8")
    db = out / "compile_commands.json"
    cmd = [*scons, "-C", str(out), f"-j{jobs}", "platform=android", "arch=arm64", "target=template_release",
           "verbose=yes", f"ANDROID_HOME={sdk.resolve()}", f"ndk_version={policy['ndk_version']}",
           f"android_api_level={policy['min_sdk']}", "compiledb=yes", f"compiledb_file={db}"]
    env = {k: os.environ[k] for k in ("HOME", "PATH", "TMPDIR") if k in os.environ}
    subprocess.run([*cmd, "compiledb"], env=env, check=True)
    units = verify_units(db, binary, policy, mutant=mutant)
    if commands_only:
        print(f"Verified {units['total']} Android compile commands. No library built.")
        return
    log = out / "build.log"
    with log.open("w", encoding="utf-8") as stream:
        result = subprocess.run(cmd, env=env, stdout=stream, stderr=subprocess.STDOUT)
    if result.returncode:
        raise ValueError(f"Android build failed. See {log}")
    library = out / "lib" / f"lib{NAME}.so"
    link = kernel.link_command(log, library, out / "link-command.json")
    verify_command(link, binary, policy, link=True)
    if units != verify_units(db, binary, policy, mutant=mutant) or before != kernel.source_digest():
        raise ValueError("Android compilation inputs changed during the build")
    info = inspect(library, binary)
    shutil.copyfile(cpp / "LICENSE.md", out / "LICENSE.godot-cpp.md")
    (out / "openrc_native_kernel.gdextension").write_bytes(descriptor(lock))
    report = dict(format="openrc-android-kernel-research v1", qualified=False, abi=kernel.ABI_VERSION,
                  backend=kernel.BACKEND_VERSION, android=policy, godot=lock["godot"], units=units, mutant=mutant,
                  godot_cpp=lock["godot_cpp"]["commit"], scons=lock["scons"]["version"],
                  compiler=subprocess.check_output([binary / "clang++", "--version"], text=True).splitlines()[0],
                  sources_sha256=before, lock_sha256=kernel.sha256_file(locked.LOCK_PATH), library=info)
    (out / "research.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--sdk", type=Path, default=os.environ.get("ANDROID_HOME"))
    parser.add_argument("--jobs", type=int, default=2, choices=range(1, 5))
    parser.add_argument("--commands-only", action="store_true", help="verify the compilation database without compiling")
    parser.add_argument("--mutant", action="store_true", help="build the desktop oracle's deliberate negative control")
    args = parser.parse_args()
    if not args.sdk:
        parser.error("set ANDROID_HOME or pass --sdk")
    if locked.host_platform_name() != "linux" or locked.host_arch_name() != "x86_64":
        parser.error("use a Linux x86_64 build host")
    try:
        build(args.out, args.sdk, args.jobs, args.commands_only, mutant=args.mutant)
    except (ValueError, OSError, subprocess.CalledProcessError) as exc:
        parser.exit(1, f"{exc}\n")
