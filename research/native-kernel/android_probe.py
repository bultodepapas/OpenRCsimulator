#!/usr/bin/env python3
"""AND-02. Compare one research library to Godot in a disposable offline Android installation."""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile

import build_android as android
from build import ROOT, HERE, ABI_VERSION, BACKEND_VERSION, locked, sha256_file, source_digest
from tools.android import install_preview, native, preview, virtual
from tools.android.preview import require

PACKAGE = "org.openrcsimulator.kernelprobe"
RELEASE = dict(version_name="1.0", version_code=1, diagnostic_no_audio=True)
LIB = f"lib{android.NAME}.so"
EXTENSION = "openrc_native_kernel.gdextension"
PLANES = ("jensen_ugly_stik_60", "extra_300_electric")
FORMAT = "openrc-android-kernel-probe v1"


def inputs(build, env):
    lock = locked.load_lock()
    report = json.loads((build / "research.json").read_text())
    require(report["format"] == "openrc-android-kernel-research v1" and report["qualified"] is False
            and type(report.get("mutant")) is bool
            and report["abi"] == ABI_VERSION and report["backend"] == BACKEND_VERSION
            and report["android"] == lock["android"] and report["godot"] == lock["godot"]
            and report["godot_cpp"] == lock["godot_cpp"]["commit"] and report["scons"] == lock["scons"]["version"]
            and report["sources_sha256"] == source_digest()
            and report["lock_sha256"] == sha256_file(locked.LOCK_PATH), "wrong Android research build")
    require((build / EXTENSION).read_bytes() == android.descriptor(lock), "wrong Android descriptor")
    binary = android.toolchain(Path(env["ANDROID_HOME"]), lock["android"])
    require(report["library"] == android.inspect(build / "lib" / LIB, binary), "research library changed")
    return report


def stage(project, build, token):
    # Only the physics dependencies of the two component fixtures, no game startup or autoloads.
    tick, = re.findall(r"^common/physics_ticks_per_second=(\d+)$", (ROOT / "app/project.godot").read_text(), re.M)
    require(tick == "240", "unexpected simulation frequency")
    project.mkdir()
    (project / "project.godot").write_text(f'''config_version=5
[application]
config/name="OpenRC Kernel Probe"
config/probe_token="{token}"
run/main_scene="res://probe.tscn"
config/features=PackedStringArray("4.8", "GL Compatibility")
[editor_plugins]
enabled=PackedStringArray("res://addons/probe/plugin.cfg")
[physics]
common/physics_ticks_per_second={tick}
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
textures/vram_compression/import_etc2_astc=true
''')
    (project / "probe.tscn").write_text('''[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://probe.gd" id="1"]
[node name="Probe" type="Node"]
script = ExtResource("1")
''')
    plugin = project / "addons/probe"
    plugin.mkdir(parents=True)
    (plugin / "plugin.cfg").write_text('[plugin]\nname="Kernel Probe"\nscript="export.gd"\n')
    shutil.copyfile(HERE / "android/export.gd", plugin / "export.gd")
    folder = project / "native"
    folder.mkdir()
    (folder / ".gdignore").touch()
    shutil.copyfile(build / "lib" / LIB, folder / LIB)
    shutil.copyfile(build / EXTENSION, folder / "descriptor")
    shutil.copyfile(build / "LICENSE.godot-cpp.md", project / "LICENSE.godot-cpp.md")
    shutil.copyfile(ROOT / "site/favicon.svg", project / "android_launcher.svg")
    (project / "export_presets.cfg").write_text(preview.bundle_preset(
        RELEASE, PACKAGE, "OpenRC Kernel Probe", "openrc_kernel_probe", "*.json, LICENSE.godot-cpp.md",
        "addons/*, native/*", 2))
    shutil.copyfile(HERE / "android/probe.gd", project / "probe.gd")
    pending = ["probe.gd", *(f"data/aircraft/{name}.json" for name in PLANES)]
    hashes = {}
    while pending:
        name = pending.pop()
        if name in hashes:
            continue
        path = project / name
        if name != "probe.gd":
            require(name.startswith(("physics/", "data/")) and ".." not in Path(name).parts,
                    f"unexpected probe dependency {name}")
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / "app" / name, path)
        hashes[name] = sha256_file(path)
        if name.endswith(".gd"):
            pending.extend(re.findall(r'"res://((?:physics/[^"]+\.gd|data/[^"%]+\.json))"', path.read_text()))
    return hashes


def check_assets(archive, assets, refs):
    require(len(set(archive.namelist())) == len(archive.infolist()), "duplicate package entry")
    require(archive.read(assets + EXTENSION) == android.descriptor(locked.load_lock()), "descriptor differs")
    for name, digest in refs.items():
        if name.endswith(".json"):
            with archive.open(assets + name) as stream:
                require(hashlib.file_digest(stream, "sha256").hexdigest() == digest, f"changed {name}")


def inventory(path, stripped, refs):
    bundle = path.suffix == ".aab"
    assets = "assetPackInstallTime/assets/" if bundle else "assets/"
    with zipfile.ZipFile(path) as archive:
        check_assets(archive, assets, refs)
        libraries = native.inventory(archive, bundle)
        require("libc++_shared.so" in libraries and LIB in libraries, "missing C++ runtime or kernel")
        require(all(stripped[k] == v for k, v in libraries[LIB].items()), "packaged kernel differs")
    return libraries


def export(build, out):
    env = {k: v for k, v in os.environ.items() if not k.startswith(("OPENRC_", "GODOT_ANDROID_KEYSTORE_"))}
    env["OPENRC_TELEMETRY_DISABLE"] = "1"
    research = inputs(build, env)
    token = secrets.token_hex(16)
    apk, aab = out / "probe.apk", out / "probe.aab"
    with tempfile.TemporaryDirectory(dir=out) as temp:
        work = Path(temp)
        editor, tools, version = preview.prepare_tools(work, env)
        project = work / "project"
        refs = stage(project, build, token)
        for label, args in (("import", ["--import"]),
                            ("bundle", ["--install-android-build-template", "--export-release", "Android AAB", aab])):
            subprocess.run([sys.executable, ROOT / "tools/godot/run_checked.py", "--out-dir", out / "checks",
                            "--timeout", "600", "--label", "kernel-" + label, "--", editor, "--headless",
                            "--path", project, "--audio-driver", "Dummy", *args], check=True, env=env, cwd=ROOT)
        # Independently reproduce Gradle's strip step before trusting the final package.
        binary = android.toolchain(Path(env["ANDROID_HOME"]), research["android"])
        stripped_path = work / LIB
        subprocess.run([binary / "llvm-strip", "--strip-unneeded", "-o", stripped_path, build / "lib" / LIB],
                       check=True)
        stripped = android.inspect(stripped_path, binary)
        libraries = inventory(aab, stripped, refs)
        preview.build_apks(env, aab, work / "apks")
        (work / "apks/universal.apk").rename(apk)
        preview.verify_apk(tools, env, apk)
        preview.verify_manifest(subprocess.check_output([tools / "aapt", "dump", "badging", apk], text=True, env=env),
                                RELEASE, package_name=PACKAGE)
        require(inventory(apk, stripped, refs) == libraries, "APK libraries differ from AAB")
    receipt = dict(format=FORMAT, qualified=False, token=token, template=version, research=research, references=refs,
                   libraries=libraries, stripped=stripped, descriptor=sha256_file(build / EXTENSION),
                   apk=sha256_file(apk), aab=sha256_file(aab))
    path = out / "probe.json"
    path.write_text(json.dumps(receipt, indent=2) + "\n")
    print(sha256_file(path), path)


def validate(event, receipt, *, mutant=False):
    require(receipt["research"].get("mutant") is mutant, "wrong control variant")
    version = locked.load_lock()["godot"]["version"]
    release, revision = version.split(".official.")
    display = release.replace(".beta", "-beta").replace(".rc", "-rc") + " (official)"
    identity = event["identity"]
    require(event["token"] == receipt["token"] and event["descriptor"] == receipt["descriptor"]
            and event["os"] == "Android" and event["arch"] == "arm64"
            and receipt["research"]["godot"]["version"] == version and event["engine"] == display
            and re.fullmatch("[0-9a-f]{40}", event["revision"]) and event["revision"].startswith(revision)
            and event["tick_hz"] == 240, "wrong engine or probe")
    require(event["preloaded"] is False and identity.get("backend") == "native"
            and identity["backend_version"] == BACKEND_VERSION and identity["abi"] == ABI_VERSION
            and identity["abi_version"] == ABI_VERSION, "wrong native backend")
    require(event["before"].get("available") is True and type(event["before"]["fpcr"]) is int
            and event["before"] == event["after"], "FPCR unavailable or changed")
    expected = {name: receipt["references"][f"data/aircraft/{name}.json"] for name in PLANES}
    require(event["aircraft"] == expected, "aircraft did not match the build")
    counts = dict(scalar=13, packed=13, literals=248, surface=78)
    counts.update({f"math_{fn}": 27**2 + 2048 for fn in range(14)})
    counts.update({f"{plane}_{group}": 256 for group in ("air", "global", "loads") for plane in PLANES})
    require(event["seed"] == 20261027 and event["counts"] == counts, "incomplete oracle coverage")
    if mutant:
        mismatches = event["mismatches"]
        allowed = {f"{plane}_{group}" for plane in PLANES for group in ("global", "loads")}
        require(mismatches and set(mismatches) <= allowed and event["examples"]
                and all(type(n) is int and 0 < n <= counts[k] for k, n in mismatches.items()),
                "expected the negative control to fail on aerodynamic loads only")
        return
    require(event["mismatches"] == {} and event["examples"] == [], f'byte differences: {event["mismatches"]}')


def prepare(device, adb, name):
    require(re.fullmatch(r"openrc_\w+", name) and adb("emu", "avd", "name").splitlines()[0] == name,
            "expected the disposable AVD")
    require("package:" + PACKAGE not in device.shell("pm", "list", "packages", "-u").splitlines(),
            "probe already installed")
    device.prepare_device()


def read_event(device, log):
    # Parse the whole process log, including errors after the result marker.
    device.warning_threads.clear()
    device.report.pop("warnings", None)
    encoded = ""
    digest = None
    for line in log.splitlines():
        message = device.godot_message(line, PACKAGE)
        if not message or not message.startswith("OPENRC_ANDROID_KERNEL_"):
            continue
        require(digest is None, "ambiguous probe result")
        marker, _, value = message.partition(" ")
        if marker == "OPENRC_ANDROID_KERNEL_END":
            digest = value
        else:
            offset, _, part = value.partition(" ")
            require(marker == "OPENRC_ANDROID_KERNEL_PART" and offset == str(len(encoded))
                    and 0 < len(part) <= 800, "out-of-order probe result")
            encoded += part
    if digest is None:
        return None
    payload = base64.b64decode(encoded, validate=True)
    require(hashlib.sha256(payload).hexdigest() == digest, "incomplete probe result")
    return json.loads(payload)


def run(args, report):
    kind = "aab" if args.splits else "apk"
    path, package = args.artifact / "probe.json", args.artifact / ("probe." + kind)
    require(re.fullmatch(r"emulator-[0-9]{4}", args.serial), "expected emulator serial")
    require(sha256_file(path) == args.receipt, "unexpected receipt")
    receipt = json.loads(path.read_text())
    require(receipt["format"] == FORMAT and receipt["qualified"] is False and sha256_file(package) == receipt[kind],
            "unexpected Android probe")
    require(receipt["research"].get("mutant") is args.mutant, "wrong control variant")
    report.update(receipt_sha256=args.receipt, artifact=kind, artifact_sha256=receipt[kind], mutant=args.mutant)
    env = {k: v for k, v in os.environ.items() if not k.startswith("GODOT_ANDROID_KEYSTORE_")}
    tools = preview.android_tools(env)
    require(inventory(package, receipt["stripped"], receipt["references"]) == receipt["libraries"],
            "wrong installed inputs")
    device = virtual.Journey(args, report)

    def adb(*cmd, timeout=60):
        return install_preview._run([*device.adb, *cmd], env, timeout)

    prepare(device, adb, args.avd)
    with tempfile.TemporaryDirectory(dir=args.out) as temp:
        apks, expected, sdk = [package], {receipt[kind]: package.name}, None
        if args.splits:
            apks, spec, abi, assets = install_preview.device_splits(
                package, args.serial, device.adb[0], Path(temp), env)
            sdk = spec["sdkVersion"]
            install_preview._check_libraries(abi, receipt["libraries"])
            with zipfile.ZipFile(assets) as archive:
                check_assets(archive, "assets/", receipt["references"])
            expected = {sha256_file(p): p.name for p in apks}
            require(len(expected) == len(apks), "duplicate split")
        report["signer_sha256"] = install_preview._verify_apks(
            apks, tools, env, RELEASE, device_sdk=sdk, package=PACKAGE)
        action = "install-multiple" if args.splits else "install"
        require("Success" in adb(action, "-R", *apks, timeout=180).splitlines(), "probe install failed")
    report["installed"] = install_preview._installed(adb, RELEASE, expected, package=PACKAGE)
    component = device.shell("cmd", "package", "resolve-activity", "--brief", "-a", "android.intent.action.MAIN",
                             "-c", "android.intent.category.LAUNCHER", PACKAGE).splitlines()[-1]
    require(re.fullmatch(re.escape(PACKAGE) + r"/[A-Za-z0-9_.$]+", component), "cannot resolve probe activity")
    result = device.shell("am", "start", "-W", "-n", component, timeout=60)
    require("Status: ok" in result, "probe did not start")
    pid = device.shell("pidof", "-s", PACKAGE)
    require(pid.isdigit(), "probe has no process")
    device.pid = pid
    deadline = time.monotonic() + 150
    while time.monotonic() < deadline:
        log = adb("logcat", "--pid=" + pid, "-v", "threadtime", "-d", "-s", "godot:I", "AndroidRuntime:E", "libc:F")
        (args.out / "logcat.log").write_text(log)
        require(device.shell("pidof", "-s", PACKAGE, optional=True) == pid, "probe process exited")
        event = read_event(device, log)
        if event is not None:
            report["event"] = event
            device.check_offline()
            validate(event, receipt, mutant=args.mutant)
            report["verdict"] = "mutation_detected" if args.mutant else "match"
            report["passed"] = not args.mutant
            return
        time.sleep(1)
    raise ValueError("timed out waiting for probe result")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="command", required=True)
    build = actions.add_parser("build")
    build.add_argument("--build", type=Path, required=True)
    test = actions.add_parser("run")
    test.add_argument("--receipt", required=True)
    test.add_argument("--artifact", type=Path, required=True)
    test.add_argument("--serial", required=True)
    test.add_argument("--avd", required=True)
    mode = test.add_mutually_exclusive_group()
    mode.add_argument("--mutant", action="store_true")
    mode.add_argument("--splits", action="store_true")
    test.set_defaults(width=1920, api=36, page_size=4096, abi="arm64-v8a")
    for action in (build, test):
        action.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out = args.out.resolve()
    require(not args.out.is_relative_to(ROOT / "app"), "keep evidence outside app/")
    args.out.mkdir(parents=True)
    if args.command == "build":
        export(args.build.resolve(), args.out)
    else:
        report = dict(format="openrc-android-kernel-result v1", qualified=False, passed=False)
        try:
            run(args, report)
        finally:
            (args.out / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
        print("Installed Android components", report["verdict"], args.out)


if __name__ == "__main__":
    main()
