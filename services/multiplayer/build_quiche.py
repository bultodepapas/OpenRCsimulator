"""Build and stage the MP-PUB-00b QUIC dependency on a native build host."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import tempfile
import tomllib

ROOT = Path(__file__).resolve().parents[2]
CRATE = ROOT / "shared/multiplayer/quiche"
TARGETS = {("Darwin", "arm64"): "aarch64-apple-darwin",
           ("Linux", "x86_64"): "x86_64-unknown-linux-gnu"}
HEADER_HASH = "f79a68f6f557875b7a501dcf22554b2fdedd2c630c8cbec282575e7a3114a09f"
RUST_REVISION = "20ddd01716a87c0fcf06ae4752d85a4abc15bcdf"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def inputs():
    hashes = {name: digest(CRATE / name) for name in
              ("Cargo.toml", "Cargo.lock", "rust-toolchain.toml", "src/lib.rs")}
    hashes["builder"] = digest(Path(__file__))
    hashes["LICENSE"] = digest(ROOT / "LICENSE")
    return hashes


def inventory(root):
    files = {}
    for p in sorted(root.rglob("*")):
        if p.is_symlink() or not (p.is_dir() or p.is_file()):
            raise ValueError("Unexpected link or special file in QUIC package")
        if p.is_file() and p != root / "receipt.json":
            files[p.relative_to(root).as_posix()] = digest(p)
    return files


def stage(package, output, target):
    # Only stage a trusted local build. This receipt detects stale or damaged
    # inputs, and is never an authority for remotely supplied binaries.
    files = inventory(package)
    receipt = json.loads((package / "receipt.json").read_bytes())
    library = "libopenrc_quiche.dylib" if "apple" in target else "libopenrc_quiche.so"
    sources = inputs()
    required = {"include/quiche.h": HEADER_HASH, "Cargo.lock": sources["Cargo.lock"], "LICENSE": sources["LICENSE"]}
    if (receipt["target"] != target or receipt["inputs"] != sources or files != receipt["files"]
            or not required.items() <= files.items() or f"lib/{library}" not in files
            or "dependencies.json" not in files or "notices/rust/COPYRIGHT-library.html" not in files
            or "notices/boring-sys-5.7.2/deps/boringssl/LICENSE" not in files):
        raise ValueError("Wrong target, stale sources or incomplete QUIC package")
    for name in ("include/quiche.h", "lib/" + library):
        dest = output / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(package / name, dest)
        if digest(dest) != receipt["files"][name]:
            raise ValueError("QUIC package changed while staging")


def collect(package, graph, built, sysroot):
    """Retain the target's transitive notices, including build dependencies."""
    locked = tomllib.loads((CRATE / "Cargo.lock").read_text())["package"]
    pins = {(p["name"], p["version"]): p.get("checksum") for p in locked}
    if built - {p["id"] for p in graph["packages"]}:
        raise ValueError("Unaccounted Cargo artifact")
    records = []
    for p in graph["packages"]:
        name, version = p["name"], p["version"]
        checksum = pins[name, version]
        root = Path(p["manifest_path"]).parent
        if name == "openrc-quiche":
            if root != CRATE:
                raise ValueError("Unexpected adapter source")
            continue
        if not checksum or not p["license"] or p["source"] != "registry+https://github.com/rust-lang/crates.io-index":
            raise ValueError(f"Unpinned package or missing license declaration for {name}")
        archive = root.parents[2] / "cache" / root.parent.name / f"{name}-{version}.crate"
        if digest(archive) != checksum:
            raise ValueError(f"Wrong source archive for {name}")
        files = sorted(f.relative_to(root) for f in root.rglob("*") if f.is_file() and
                       f.name.upper().startswith(("LICENSE", "LICENCE", "COPYING", "COPYRIGHT", "NOTICE", "PATENTS")))
        if not files or (name == "boring-sys" and Path("deps/boringssl/LICENSE") not in files):
            raise ValueError(f"Missing third-party notice for {name}")
        for filename in files:
            dest = package / "notices" / f"{name}-{version}" / filename
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root / filename, dest)
        records.append({"name": name, "version": version, "license": p["license"],
                        "checksum": checksum, "compiled": p["id"] in built,
                        "notices": [f.as_posix() for f in files]})
        if name == "quiche":
            header = root / "include/quiche.h"
            if digest(header) != HEADER_HASH:
                raise ValueError("Incompatible quiche.h")
            (package / "include").mkdir()
            shutil.copyfile(header, package / "include/quiche.h")
    if not (package / "include/quiche.h").is_file():
        raise ValueError("Missing quiche.h")
    rust = sysroot / "share/doc/rust"
    shutil.copytree(rust / "licenses", package / "notices/rust/licenses")
    shutil.copyfile(rust / "COPYRIGHT-library.html", package / "notices/rust/COPYRIGHT-library.html")
    shutil.copyfile(ROOT / "LICENSE", package / "LICENSE")
    shutil.copyfile(CRATE / "Cargo.lock", package / "Cargo.lock")
    (package / "dependencies.json").write_text(json.dumps(records, indent=2, sort_keys=True) + "\n")


def mac_libclang(clang):
    # Xcode and Command Line Tools have different developer roots. Both put
    # libclang in the toolchain's usr/lib alongside usr/bin/clang.
    directory = Path(clang).parent.parent / "lib"
    if not (directory / "libclang.dylib").is_file():
        raise ValueError(f"Missing libclang.dylib for {clang} in {directory}")
    return str(directory)


def build(output, target, offline):
    sources = inputs()
    if output.exists():
        raise ValueError("Choose a new package directory")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        work = Path(temp)
        package = work / "package"
        (package / "lib").mkdir(parents=True)
        env = {k: os.environ[k] for k in ("HOME", "PATH", "CARGO_HOME", "RUSTUP_HOME", "TMPDIR", "LIBCLANG_PATH")
               if k in os.environ}
        home = Path(env.get("CARGO_HOME", Path.home() / ".cargo")).resolve()
        env.update(CARGO_TARGET_DIR=str(work / "target"), CARGO_BUILD_JOBS="2", CARGO_INCREMENTAL="0",
                   CARGO_HOME=str(home), LC_ALL="C", SOURCE_DATE_EPOCH="0")
        def run(*args):
            return subprocess.check_output(args, env=env, cwd=CRATE, text=True).strip()

        rust = run("rustc", "-vV")
        cargo = run("cargo", "-V")
        cmake = run("cmake", "--version").splitlines()[0]
        if (f"commit-hash: {RUST_REVISION}" not in rust or f"host: {target}" not in rust
                or not cargo.startswith("cargo 1.100.1 (3acc79c0c ") or cmake != "cmake version 3.31.10"):
            raise ValueError("Expected native Rust/Cargo 1.100.1 and CMake 3.31.10")
        mac = "apple" in target
        tools = dict(rust=rust, cargo=cargo, cmake=cmake)
        remap = [(work, "work"), (home, "cargo"), (CRATE, "adapter")]
        flags = " ".join(f"-ffile-prefix-map={p}=/openrc/{n}" for p, n in remap)
        env.update(CFLAGS=flags, CXXFLAGS=flags,
                   CARGO_ENCODED_RUSTFLAGS="\x1f".join(f"--remap-path-prefix={p}=/openrc/{n}" for p, n in remap))
        if mac:
            if "DEVELOPER_DIR" in os.environ:
                env["DEVELOPER_DIR"] = os.environ["DEVELOPER_DIR"]
            sdk = run("xcrun", "--show-sdk-path")
            env.update(SDKROOT=sdk, MACOSX_DEPLOYMENT_TARGET="13.0", BINDGEN_EXTRA_CLANG_ARGS="-isysroot " + sdk,
                       LIBCLANG_PATH=mac_libclang(run("xcrun", "--sdk", "macosx", "--find", "clang")),
                       CXXFLAGS=flags + " -isystem " + sdk + "/usr/include/c++/v1")
            tools["sdk"] = run("xcrun", "--show-sdk-version")
        else:
            tools["clang"] = run("clang", "--version").splitlines()[0]
            tools["patchelf"] = run("patchelf", "--version")
            if tools["patchelf"] != "patchelf 0.18.0":
                raise ValueError("Expected patchelf 0.18.0")
        tools["cc"] = run("cc", "--version").splitlines()[0]
        tools["cxx"] = run("c++", "--version").splitlines()[0]
        if not offline:
            run("cargo", "fetch", "--locked", "--target", target)
        graph = json.loads(run("cargo", "metadata", "--format-version=1", "--filter-platform", target, "--frozen"))
        # Apply these only to our cdylib. On macOS omit temporary object paths
        # from the linker's debug map before it computes the image UUID.
        log = run("cargo", "rustc", "--release", "--frozen", "--message-format=json-render-diagnostics",
                  *(["--", "-Clink-arg=-Wl,-S"] if mac else []))
        built = {event["package_id"] for event in map(json.loads, log.splitlines())
                 if event["reason"] == "compiler-artifact"}
        collect(package, graph, built, Path(run("rustc", "--print", "sysroot")))
        lib = "libopenrc_quiche" + (".dylib" if mac else ".so")
        dest = package / "lib" / lib
        shutil.copyfile(work / "target/release" / lib, dest)
        if mac:
            run("strip", "-x", dest)
            run("install_name_tool", "-id", "@loader_path/cloudflare-quiche/0.30.2/lib/" + lib, dest)
            run("codesign", "--force", "--sign", "-", dest)
            run("codesign", "--verify", "--strict", dest)
        else:
            run("strip", "--strip-unneeded", dest)
            # quiche's ffi build script supplies its own SONAME after rustc's
            # link arguments. Give the extended ABI a private loader identity.
            if run("patchelf", "--print-soname", dest) != "libquiche.so.0":
                raise ValueError("Unexpected upstream quiche SONAME")
            run("patchelf", "--set-soname", lib, dest)
            names = [line for line in run("readelf", "-d", dest).splitlines() if "(SONAME)" in line]
            if len(names) != 1 or not names[0].endswith("[" + lib + "]"):
                raise ValueError("Unexpected adapter SONAME")
        if sources != inputs():
            raise ValueError("QUIC build inputs changed")
        receipt = dict(target=target, inputs=sources, tools=tools, files=inventory(package))
        (package / "receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
        package.rename(output)
        print(f"MP-PUB {target} {dest.name} {receipt['files']['lib/' + dest.name]} {output}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--offline", action="store_true", help="Use an existing populated Cargo cache")
    mode.add_argument("--stage", type=Path, help="Verify and stage an existing local build for test_echo.sh")
    args = parser.parse_args()
    arch = TARGETS.get((platform.system(), platform.machine()))
    if not arch:
        parser.error("Expected macOS arm64 or Linux x86-64")
    if args.stage:
        stage(args.package.resolve(), args.stage, arch)
    else:
        build(args.package.resolve(), arch, args.offline)
