#!/usr/bin/env python3
"""VQ-RT C.1. Export or check a private portable Windows candidate, outside the release pipeline."""
from __future__ import annotations

import argparse
import configparser
from hashlib import sha256
import importlib.util
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT))
from tools.release import legal_notices, manifest as release
from tools.release.manifest import file_info, read_json, require
from tools.telemetry.release_gate import pack_entries
from tools.testqueue import common as queue

PIN = "cafc17a192acf67903910a68aeb3c076c0907a4b"
FEATURE = "openrc_rt_experimental"
PRODUCT = "OpenRC Simulator RT Experimental"
PRESET = "Windows RT Experimental"
EXE = PRODUCT + ".exe"
RECEIPT = "rt-manifest.json"
PLAYER_GUIDE = "Read me first.txt"
OPTIONS = ("platform=windows arch=x86_64 d3d12=no angle=no accesskit=no winrt=no "
           "debug_symbols=no vulkan=yes module_openrc_fireflies_enabled=no").split()
KERNEL = "native/kernel"
KERNEL_DLL = "openrc_native_kernel.dll"
GROUND_DLL = "openrc_ground_vehicle.dll"
# git show <PIN>:<name>. A managed attempt keeps these files without the Godot checkout.
NOTICES = {
    "LICENSE.txt": "b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80",
    "COPYRIGHT.txt": "d5aeff0741d5cb7a566befd8867667549c8bb46399a0e93091273b632bbefd96",
}
NATIVE_PACK = b"native/kernel/package-windows.json"
GROUND_PACK = b"native/ground_vehicle/build-receipt.json"
POLICY = b"data/gpu/ray_tracing_policy.json"
BUILD = b"build_info.json"


def load_builder(path):
    spec = importlib.util.spec_from_file_location("rt_" + path.stem, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def hash_range(stream, offset, size):
    stream.seek(offset)
    digest = sha256()
    while size:
        block = stream.read(min(size, 1024 * 1024))
        require(block, "truncated input")
        digest.update(block)
        size -= len(block)
    return digest.hexdigest()


def code_hash(path):
    """Godot edits PE headers/resources and appends the PCK. The template code stays intact."""
    with path.open("rb") as stream:
        require(stream.read(2) == b"MZ", f"not a Windows executable: {path}")
        stream.seek(60)
        stream.seek(struct.unpack("<I", stream.read(4))[0])
        magic, machine, count, optional, flags, fmt = struct.unpack("<4sHH12xHHH", stream.read(26))
        require(magic == b"PE\0\0" and machine == 0x8664 and 0 < count <= 96 and optional >= 2
                and flags & 0x2002 == 2 and fmt == 0x20B, "expected x86_64 PE executable")
        stream.seek(optional - 2, 1)
        sections = [struct.unpack("<8s8xII16x", stream.read(40)) for _ in range(count)]
        [(size, offset)] = [(size, offset) for name, size, offset in sections if name.rstrip(b"\0") == b".text"]
        require(size > 0, "empty executable code")
        return hash_range(stream, offset, size)


def checked_pair(path):
    pair = read_json(path)
    patches = [{"name": p.name, "sha256": file_info(p)["sha256"]}
               for p in sorted((HERE / "patches").glob("*.patch"))]
    lock = (HERE / "patches.sha256").read_text(encoding="ascii").splitlines()
    require(patches and [r["sha256"] + "  " + r["name"] for r in patches] == lock,
            "regular patch list or bytes changed")
    expected = dict(schema=1, variant="windows-rt", godot_commit=PIN, scons_args=OPTIONS, patches=patches)
    for target in ("editor", "template_release"):
        relative = f"godot/bin/godot.windows.{target}.x86_64.exe"
        exe = path.parent / relative
        code_hash(exe)
        expected[target] = dict(path=relative, sha256=file_info(exe)["sha256"])
    require(pair == expected and pair["editor"]["sha256"] != pair["template_release"]["sha256"],
            "engine receipt, patch order, options or executable mismatch")
    return pair


def binding(path, pair):
    return dict(variant=FEATURE, godot_commit=PIN, runtime_version="4.8-beta (custom_build)",
                pair_sha256=file_info(path)["sha256"], editor_sha256=pair["editor"]["sha256"],
                template_sha256=pair["template_release"]["sha256"])


def engine_notice(pair, name):
    godot = pair.parent / "godot"
    data = (release.git(godot, "show", PIN + ":" + name) if (godot / ".git").exists()
            else (godot / name).read_bytes())
    require(sha256(data).hexdigest() == NOTICES[name], f"{name} differs from pinned Godot")
    return data


def configure(app, template):
    # Called only on the temporary copy. Preserve the real Windows resource filters.
    presets = app / "export_presets.cfg"
    config = configparser.ConfigParser(interpolation=None, delimiters=("=",))
    config.optionxform = str
    config.read_string(presets.read_text(encoding="utf-8"))
    [section] = [s for s in config.sections() if config[s].get("name") == '"Windows"']
    base, options = dict(config[section]), dict(config[section + ".options"])
    require(base["platform"] == '"Windows Desktop"' and base["custom_features"] == '""'
            and options["binary_format/embed_pck"] == "true"
            and options["binary_format/architecture"] == '"x86_64"'
            and options.get("custom_template/release", '""') == '""', "unexpected Windows preset")
    base.update(name=json.dumps(PRESET), custom_features=json.dumps(FEATURE), export_path='""')
    options.update({"custom_template/release": json.dumps(template.as_posix(), ensure_ascii=False),
                    "application/product_name": json.dumps(PRODUCT),
                    "application/file_description": json.dumps(PRODUCT), "debug/export_console_wrapper": "0"})
    config.clear()
    config.read_dict({"preset.0": base, "preset.0.options": options})
    with presets.open("w", encoding="utf-8", newline="\n") as stream:
        config.write(stream, space_around_delimiters=False)
    project = app / "project.godot"
    lines = project.read_text(encoding="utf-8").splitlines()
    original = 'config/name="OpenRC Simulator"'
    require(lines.count(original) == 1 and "openrc/ray_tracing/scene_queries=true" in lines,
            "unexpected application identity or RT startup setting")
    lines[lines.index(original)] = "config/name=" + json.dumps(PRODUCT)
    project.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def ground_identity(receipt, dll_hash):
    ground = load_builder(ROOT / "research/rc-monster-truck/native/build.py")
    row = receipt["platforms"]["windows"]
    ground.validate_platform_receipt("windows", row, ground.locked.load_lock(), ground.source_digest())
    require(receipt["format"] == "openrc-ground-vehicle-native-receipt" and not receipt.get("development_host_only")
            and type(receipt["abi_version"]) is int and row["binary_sha256"] == dll_hash
            and all(receipt[k] == row[k] for k in ("backend", "backend_version", "abi_version", "solver_version")),
            "invalid ground vehicle receipt or library")


def check_kernel_license(folder):
    # NK-4 CI uploads the DLL and its receipts separately from the dependency license.
    pin = read_json(ROOT / "research/native-kernel/toolchain-lock.json")["godot_cpp"]["commit"]
    records = read_json(ROOT / "research/native-slipstream/sources.json")["sources"]
    hashes = [r["license_file_sha256"] for r in records
              if r["component"] == "godot-cpp bindings" and r["revision"] == pin]
    path = folder / KERNEL / "LICENSE.godot-cpp.md"
    require(path.is_file() and hashes == [sha256(path.read_bytes().replace(b"\r\n", b"\n")).hexdigest()],
            f"missing or mismatched godot-cpp license at {path} for {pin}")


def stage_project(work, template, nk, tool_root, engine):
    check_kernel_license(ROOT / "app")
    release.desktop_template_inputs(ROOT, ROOT)
    for raw in release.git(ROOT, "ls-files", "-z", "--", "app", "assets/aircraft",
                           "research/performance/session_probe.gd").split(b"\0"):
        if raw:
            path = Path(os.fsdecode(raw))
            (work / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / path, work / path)
    app = work / "app"
    configure(app, template)
    native = app / KERNEL
    native.mkdir(parents=True)
    (native / ".gdignore").touch()
    # The NK-4 verifier still reads the qualified installation. Redirect only its manifest output.
    nk.WINDOWS_MANIFEST = native / "package-windows.json"
    nk.prepare_windows(tool_root)
    manifest = read_json(nk.WINDOWS_MANIFEST)
    manifest["rt_engine"] = engine
    nk.WINDOWS_MANIFEST.write_text(release.json_text(manifest), encoding="utf-8", newline="\n")
    shutil.copyfile(ROOT / "app" / KERNEL / KERNEL_DLL, native / KERNEL_DLL)
    ground = app / "native/ground_vehicle"
    ground.mkdir(parents=True)
    for name in (GROUND_DLL, "openrc_ground_vehicle.gdextension", "LICENSE.godot-cpp.md", "build-receipt.json"):
        shutil.copyfile(ROOT / "app/native/ground_vehicle" / name, ground / name)
    ground_identity(read_json(ground / "build-receipt.json"), file_info(ground / GROUND_DLL)["sha256"])
    return app


def build_env():
    return {"OPENRC_BUILD_DESCRIBE": release.git(ROOT, "describe", "--tags", "--always").decode().strip(),
            "OPENRC_BUILD_COMMIT": release.git(ROOT, "rev-parse", "HEAD").decode().strip(),
            "OPENRC_BUILD_DATE": release.git(ROOT, "show", "-s", "--format=%cI", "HEAD").decode().strip(),
            "OPENRC_BUILD_DIRTY": "0"}


def inspect_pack(exe, engine, source, files, artifact):
    nk = load_builder(ROOT / "research/native-kernel/package.py")
    descriptor = exe.parent / KERNEL / "openrc_native_kernel.gdextension"
    require(descriptor.read_bytes() == nk.WINDOWS_PACKAGE_DESCRIPTOR.encode(), "wrong native descriptor")
    diagnostics = {name: sha256(path.read_bytes()).hexdigest() for name, path in nk.QUALIFICATION.items()}
    qualified = {f"{KERNEL}/qualification/{name}".encode(): digest for name, digest in diagnostics.items()}
    size = files[EXE]["bytes"]
    with exe.open("rb") as stream:
        start, entries = pack_entries(stream, size, {
            BUILD: 4096, NATIVE_PACK: 4 << 20, GROUND_PACK: 1 << 20, POLICY: 1 << 20,
            **dict.fromkeys(qualified, 1 << 20),
            b"telemetry_release.json": 4096, b"club_files.json": 4096})
        require(start > 0 and set(entries) == {BUILD, NATIVE_PACK, GROUND_PACK, POLICY, *qualified},
                "expected embedded experimental pack without telemetry or Club service")
        require(all(sha256(entries[name]).hexdigest() == digest for name, digest in qualified.items()),
                "changed native qualification script")
        pack = {"bytes": size - start, "sha256": hash_range(stream, start, size - start)}

    def entry(name):
        return json.loads(entries[name], object_pairs_hook=release.unique_object)

    require(entry(BUILD) == dict(format="openrc-build v1", describe=source["version"], commit=source["commit"],
                                dirty=False, commit_date=source["commit_date"], variant=FEATURE),
            "wrong experimental build identity")
    require(entries[POLICY] == (ROOT / "app" / POLICY.decode()).read_bytes(), "RT admission policy mismatch")
    native = entry(NATIVE_PACK)
    receipt = native["native_receipt"]
    row = receipt["platforms"]["windows"]
    builder = nk.builder
    require(native["format"] == nk.MANIFEST_FORMAT and native["platform"] == "windows"
            and native["architecture"] == "x86_64" and native["rt_engine"] == engine
            and native.get("solver_sha256") == nk.solver_identity()
            and native.get("qualification_sources") == diagnostics
            and receipt.get("format") == builder.RECEIPT_FORMAT and set(receipt["platforms"]) == {"windows"}
            and all(r.get("backend") == "native" and r.get("backend_version") == builder.BACKEND_VERSION
                    and r.get("abi_version") == builder.ABI_VERSION for r in (row, receipt))
            and row.get("platform") == "windows" and row.get("architecture") == "x86_64"
            and row.get("mirrored_sources") == builder.mirrored_sources()
            and row.get("source_sha256") == builder.source_digest()
            and row.get("lock_sha256") == nk.sha(nk.HERE / "toolchain-lock.json")
            and release.HEX.fullmatch(row.get("engine_sha256", ""))
            and native["engine_version"] == row["engine_version"] == "4.8-beta2 (official)"
            and row["binary_sha256"] == files[KERNEL + "/" + KERNEL_DLL]["sha256"], "mixed native kernel")
    require(artifact == dict(format="openrc-native-kernel-package-artifact v1", platform="windows",
                             executable_sha256=files[EXE]["sha256"], editor_sha256=row["engine_sha256"],
                             template_sha256=engine["template_sha256"], native_binary_sha256=row["binary_sha256"],
                             manifest_sha256=sha256(entries[NATIVE_PACK]).hexdigest()), "mixed artifact receipt")
    ground_identity(entry(GROUND_PACK), files[GROUND_DLL]["sha256"])
    return pack


def inventory(folder):
    expected = {EXE, PLAYER_GUIDE, GROUND_DLL, KERNEL + "/" + KERNEL_DLL, KERNEL + "/package-receipt.json",
                KERNEL + "/LICENSE.godot-cpp.md", KERNEL + "/openrc_native_kernel.gdextension"}
    expected.update("legal/" + name for name in legal_notices.FILENAMES)
    expected.update("engine-notices/" + name for name in NOTICES)
    paths = {}
    for path in folder.rglob("*"):
        require(not path.is_symlink() and path.resolve() == path.absolute(), f"redirected package member: {path}")
        if not path.is_dir() and path != folder / RECEIPT:
            paths[path.relative_to(folder).as_posix()] = path
    require(set(paths) == expected, f"unexpected or missing package files: {sorted(set(paths) ^ expected)}")
    return {name: file_info(path) for name, path in paths.items()}


def inspect_candidate(folder, path, source):
    pair = checked_pair(path)
    engine = binding(path, pair)
    template = path.parent / pair["template_release"]["path"]
    files = inventory(folder)
    check_kernel_license(folder)
    require((folder / PLAYER_GUIDE).read_bytes() == (HERE / "windows-player.txt").read_bytes(),
            "incorrect player instructions")
    require(code_hash(folder / EXE) == code_hash(template), "executable code differs from paired template")
    artifact = read_json(folder / KERNEL / "package-receipt.json")
    pack = inspect_pack(folder / EXE, engine, source, files, artifact)
    require(legal_notices.staged_files(folder / "legal") == legal_notices.build_bundle(ROOT, source),
            "source notices changed")
    for name in NOTICES:
        require((folder / "engine-notices" / name).read_bytes() == engine_notice(path, name),
                "engine notices changed")
    return dict(schema=1, variant=FEATURE, status="internal-candidate", source=source, engine_pair=pair,
                rt_engine=engine, pack=pack, files=files)


def verify(folder, path):
    receipt = read_json(folder / RECEIPT)
    source = release.source_identity(ROOT, build_env())
    require(receipt == inspect_candidate(folder, path, source), "package differs from RT manifest")


def export_environment(build):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("OPENRC_", "GITHUB_"))}
    if queue.enabled():
        # The checked child validates the live admission. Without this it would submit a second job.
        for key in ("OPENRC_TESTQUEUE_CONTEXT", "OPENRC_TESTQUEUE_ROOT", "OPENRC_TESTQUEUE_ATTEMPT_DIR"):
            env[key] = os.environ[key]
    env.update(build, OPENRC_TELEMETRY_DISABLE="1")
    return env


def export(output, path, tool_root):
    require(os.name == "nt" and all(p.resolve().drive.upper() in {"F:", "U:", "D:"} for p in (output, path, tool_root, ROOT)),
            "use an isolated Windows checkout, tools, engine pair and output on F:, U: or D:")
    if queue.enabled():
        from tools.graphics.raytracing.windows_export import require_attempt
        require_attempt(output.parent, output, path, tool_root)
    require(not any(output.is_relative_to(root) for root in (ROOT, path.parent, tool_root)), "use a separate output")
    build = build_env()
    source = release.source_identity(ROOT, build)
    pair = checked_pair(path)
    editor, template = (path.parent / pair[target]["path"] for target in ("editor", "template_release"))
    nk = load_builder(ROOT / "research/native-kernel/package.py")
    output.mkdir(parents=True, exist_ok=False)
    with tempfile.TemporaryDirectory(dir=output) as temporary:
        work = Path(temporary)
        app = stage_project(work, template, nk, tool_root, binding(path, pair))
        pending = work / "pending"
        pending.mkdir()
        exe = pending / EXE
        env = export_environment(build)
        for name in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
            (work / name).mkdir()
            env[name] = str(work / name)
        for args in (["--import"], ["--export-release", PRESET, str(exe)]):
            subprocess.run([sys.executable, "-B", str(ROOT / "tools/godot/run_checked.py"), "--timeout", "1200",
                            "--out-dir", str(output / "checks"), "--", str(editor), "--headless",
                            "--audio-driver", "Dummy", "--path", str(app), *args], check=True, env=env, cwd=work)
        nk.finalize_windows(exe, template, tool_root)
        shutil.copyfile(HERE / "windows-player.txt", pending / PLAYER_GUIDE)
        legal_notices.stage(ROOT, pending / "legal", source)
        (pending / "engine-notices").mkdir()
        for name in NOTICES:
            (pending / "engine-notices" / name).write_bytes(engine_notice(path, name))
        require(release.source_identity(ROOT, build) == source, "source changed during export")
        receipt = inspect_candidate(pending, path, source)
        release.write_new(pending / RECEIPT, release.json_text(receipt))
        pending.rename(output / "portable")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    create = sub.add_parser("export")
    create.add_argument("--output", type=Path, required=True)
    create.add_argument("--tool-root", type=Path, required=True)
    check = sub.add_parser("verify")
    check.add_argument("--package", type=Path, required=True)
    for cmd in (create, check):
        cmd.add_argument("--pair", type=Path, required=True)
    args = parser.parse_args()
    try:
        path = args.pair.resolve(strict=True)
        if args.action == "export":
            export(args.output.resolve(), path, args.tool_root.resolve(strict=True))
            print("Private Windows RT candidate:", args.output / "portable")
        else:
            verify(args.package.resolve(strict=True), path)
            print("Windows RT candidate matches source and engine pair. Runtime qualification is separate.")
    except (OSError, ValueError, KeyError, TypeError, struct.error, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
