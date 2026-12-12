#!/usr/bin/env python3
"""Build and parity-check the ground evaluator for a native Apple Silicon source checkout."""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile


HERE = Path(__file__).resolve().parent


def load_builder(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ground = load_builder("ground_builder", HERE / "build.py")
mac = load_builder("apple_builder", ground.ROOT / "research/native-kernel/build_macos.py")
mac.locked.SOURCES = ground.locked.SOURCES
NAME = "openrc_ground_vehicle"
LIBRARY = f"lib{NAME}.dylib"
SUBDIR = "native/ground_vehicle/macos"


def canonical(value: object) -> str:
    return json.dumps(value, sort_keys=True, separators=(",", ":")) + "\n"


def install(library: Path, receipt: dict, license_path: Path) -> None:
    row = receipt["platforms"]["macos"]
    if ground.sha256_file(library) != row["binary_sha256"] or ground.source_digest() != row["source_sha256"]:
        raise ValueError("Binary or sources changed after parity")
    destination = ground.ROOT / "app" / SUBDIR
    if destination.resolve() != destination:
        raise ValueError(f"Source installation must use its own native directory: {destination}")
    destination.mkdir(parents=True, exist_ok=True)
    ground.atomic_install(destination / ".gdignore", contents="")
    ground.atomic_install(destination / LIBRARY, source=library)
    ground.atomic_install(destination / f"{NAME}.gdextension", contents=ground.extension_descriptor(
        f"res://{SUBDIR}/", macos=True))
    ground.atomic_install(destination / "LICENSE.godot-cpp.md", source=license_path)
    ground.atomic_install(destination / "build-receipt.json", contents=canonical(receipt))
    print(f"Installed verified development dylib under {destination}")


def build(args: argparse.Namespace, toolchain: dict, lock: dict, cache: Path) -> None:
    engine = mac.godot_identity(args.godot, lock)
    if engine["sha256"] != mac.engine_policy.OFFICIAL_ARM64_SHA256:
        raise ValueError("Use the verified official ARM64 Godot editor for qualification")
    source_hash = ground.source_digest()
    scons = ground.locked.ensure_scons(lock)
    godot_cpp = ground.locked.ensure_godot_cpp(lock)
    work = Path(tempfile.mkdtemp(prefix="macos-arm64-", dir=cache))
    print(f"Ground vehicle Mac build and parity evidence: {work}", flush=True)
    compiler = Path(toolchain["compiler"])
    sdk = Path(toolchain["sdk_path"])
    env = mac.clean_build_environment(compiler, sdk)
    profile = lock["godot_cpp"]["build_profile"]
    content = canonical(profile["content"])
    if hashlib.sha256(content.encode()).hexdigest() != profile["sha256"]:
        raise ValueError("Ground vehicle bindings profile differs from its pin")
    profile_path = work / "build_profile.json"
    profile_path.write_text(content, encoding="utf-8")
    script = mac.make_sconstruct(godot_cpp, work, profile_path, dict(lock, _sdk_path=str(sdk)),
                                 mac._common_flags(sdk), compiler, NAME)
    (work / "SConstruct").write_text(script, encoding="utf-8")
    compdb = work / "compile_commands.json"
    command = [*scons, "-C", str(work), f"-j{args.jobs}", "platform=macos", "arch=arm64",
               "target=template_release", "precision=single", "lto=none", "verbose=yes",
               "compiledb=yes", f"compiledb_file={compdb}"]
    log_path = work / "build.log"
    with log_path.open("w", encoding="utf-8") as log:
        subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, env=env, check=True)
    library = work / "lib" / LIBRARY
    mac.validate_compdb(compdb, compiler, sdk, env)
    mac.validate_link_command(log_path, library, sdk, compiler, env)
    if mac.architectures(library) != ["arm64"]:
        raise ValueError("Expected a single arm64 Mach-O slice")
    subprocess.run(["codesign", "--force", "--sign", "-", "--timestamp=none", str(library)], check=True, env=env)
    mac.inspect_signing(library, {"kind": "ad-hoc"}, env=env)

    toolchain_inputs = {
        "toolchain": toolchain, "flags": mac.STRICT_FLAGS, "bindings": lock["godot_cpp"]["commit"],
        "lock_sha256": ground.sha256_file(HERE / "toolchain-lock.json"),
        "builders_sha256": [ground.sha256_file(path) for path in (
            Path(__file__), HERE / "build.py", ground.SHARED_BUILDER, Path(mac.__file__))],
    }
    row = {
        "backend": "native", "backend_version": lock["backend_version"],
        "abi_version": lock["native_abi_version"], "solver_version": lock["solver_version"],
        "architecture": "arm64", "platform": "macos", "source_sha256": source_hash,
        "binary_sha256": ground.sha256_file(library), "toolchain": toolchain,
        "toolchain_sha256": hashlib.sha256(canonical(toolchain_inputs).encode()).hexdigest(),
        "engine_sha256": engine["sha256"],
    }
    receipt = {key: row[key] for key in ("backend", "backend_version", "abi_version", "solver_version")}
    receipt.update(format="openrc-ground-vehicle-native-receipt", development_host_only=True, platforms={"macos": row})
    (work / "build-receipt.macos.json").write_text(canonical(row), encoding="utf-8")
    (work / "build-receipt.json").write_text(canonical(receipt), encoding="utf-8")
    # The existing desktop harnesses write isolated projects and logs beneath TOOL_ROOT.
    ground.locked.TOOL_ROOT = work
    ground.run_smoke_test(library, args.godot, lock)
    ground.run_parity_test(library, args.godot, lock)
    if ground.source_digest() != source_hash or ground.sha256_file(args.godot) != engine["sha256"]:
        raise ValueError("Ground vehicle sources or Godot changed during qualification")
    if args.install_host_only:
        install(library, receipt, godot_cpp / "LICENSE.md")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True, help="official pinned ARM64 editor executable")
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--install-host-only", action="store_true", help="install after load smoke and parity pass")
    mac.add_toolchain_arguments(parser)
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be positive")
    toolchain = mac.host_toolchain(args.toolchain_profile)
    # SCons builds the bindings in the pinned dependency checkout. Serialize shared-cache writers.
    import fcntl
    cache = ground.locked.TOOL_ROOT
    cache.mkdir(parents=True, exist_ok=True)
    with (cache / ".macos-build.lock").open("a") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        build(args, toolchain, ground.locked.load_lock(), cache)


if __name__ == "__main__":
    main()
