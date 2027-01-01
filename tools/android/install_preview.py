"""AND-01. Install the selected preview format into a clean, runner-owned emulator."""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

from tools.android import native, preview
from tools.android.preview import PACKAGE, require
from tools.ci.release_preflight import COMMIT


def _sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def _check_build(path, member, build):
    with zipfile.ZipFile(path) as archive:
        require(archive.namelist().count(member) == 1 and json.loads(archive.read(member)) == build,
                f"wrong build identity in {path.name}")


def _check_libraries(path, expected, abi="arm64-v8a"):
    with zipfile.ZipFile(path) as archive:
        require(native.inventory(archive, path.suffix == ".aab", abi) == expected,
                f"{abi} library inventory mismatch in {path.name}")


def _artifact(root, commit, mode, abi="arm64-v8a"):
    report = root / "preview.json"
    require(report.is_file() and not report.is_symlink(), "missing preview report")
    release = json.loads(report.read_text(encoding="utf-8"))
    build = release["build"]
    require(abi in ("arm64-v8a", "x86_64") and release.get("emulator_x86_64", False) is (abi == "x86_64"),
            "wrong target ABI for this job")
    require(abi != "x86_64" or (mode == "apk" and os.getenv("GITHUB_ACTIONS") != "true"),
            "x86_64 is only for a local emulator APK")
    diagnostic = release.get("diagnostic_no_audio", False)
    require(type(diagnostic) is bool and not (diagnostic and os.getenv("GITHUB_ACTIONS") == "true"),
            "invalid or CI-ineligible audio diagnostic")
    require(COMMIT.fullmatch(commit) and build["commit"] == commit
            and build["dirty"] is False and build["format"] == "openrc-build v1", "wrong preview commit")
    require(release["application_id"] == PACKAGE and type(release["version_code"]) is int
            and 1 <= release["version_code"] <= 2_100_000_000
            and isinstance(release["version_name"], str) and release["version_name"],
            "wrong preview package or version")
    # Both jobs receive the same export report. Validate the pair of receipts,
    # but download and read only the payload needed by this install mode.
    receipts = {}
    require(isinstance(release["packages"], list) and len(release["packages"]) == 2, "expected both APK and AAB")
    expected = release["packages"][0]["libraries"]
    for item in release["packages"]:
        path = Path(item["file"])
        require(path.name == item["file"], "expected a regular preview artifact in the input directory")
        require(path.suffix in (".apk", ".aab") and path.suffix not in receipts, "unexpected preview package")
        require(type(item["bytes"]) is int and item["bytes"] > 0 and re.fullmatch("[0-9a-f]{64}", item["sha256"]),
                "invalid preview artifact size or SHA-256")
        require(item["libraries"] == expected, "APK and AAB library reports differ")
        receipts[path.suffix] = item
    selected = receipts[".aab" if mode == "splits" else ".apk"]
    path = root / selected["file"]
    require(path.is_file() and not path.is_symlink(), f"missing regular preview artifact {path.name}")
    require(path.stat().st_size == selected["bytes"] and _sha256(path) == selected["sha256"],
            f"size or SHA-256 mismatch in {path.name}")
    assets = "assetPackInstallTime/assets/" if mode == "splits" else "assets/"
    _check_build(path, assets + "build_info.json", build)
    _check_libraries(path, expected, abi)
    return release, path, selected["sha256"]


def _run(cmd, env, timeout=60):
    result = subprocess.run(cmd, env=env, text=True, capture_output=True, timeout=timeout)
    if result.returncode:
        detail = (result.stdout + result.stderr).strip()[-1500:]
        raise ValueError(f"{Path(cmd[0]).name} failed ({result.returncode}): {detail}")
    return result.stdout


def device_splits(aab, serial, adb, work, env):
    spec = work / "device.json"
    _run([Path(env["JAVA_HOME"]) / "bin/java", "-jar", preview.bundletool(), "get-device-spec",
          f"--device-id={serial}", f"--adb={adb}", f"--output={spec}"], env, timeout=120)
    device = json.loads(spec.read_text(encoding="utf-8"))
    require(isinstance(device.get("supportedAbis"), list) and "arm64-v8a" in device["supportedAbis"],
            "device spec does not support ARM64")
    require(type(device.get("sdkVersion")) is int and device["sdkVersion"] >= preview.MIN_SDK,
            "unsupported device SDK")
    dest = work / "device"
    preview.trial_key(work, env)
    preview.build_apks(env, aab, dest, spec)
    base = dest / "splits/base-master.apk"
    abi = dest / "splits/base-arm64_v8a.apk"
    assets = dest / "asset-slices/assetPackInstallTime-master.apk"
    require(all(path.is_file() for path in (base, abi, assets)), "missing base, ARM64 or install-time split")
    return [base, *sorted(path for path in dest.rglob("*.apk") if path != base)], device, abi, assets


def _splits(aab, release, serial, adb, work, env):
    apks, device, abi, assets = device_splits(aab, serial, adb, work, env)
    _check_build(assets, "assets/build_info.json", release["build"])
    _check_libraries(abi, release["packages"][0]["libraries"])
    return apks, device


def _verify_apks(apks, tools, env, release, *, device_sdk=None, package=PACKAGE):
    badging = _run([tools / "aapt", "dump", "badging", apks[0]], env)
    preview.verify_manifest(badging, release, device_sdk=device_sdk, package_name=package)
    signers = set()
    for path in apks:
        output = _run([tools / "apksigner", "verify", "--print-certs", path], env, timeout=180)
        certs = re.findall(r"^Signer #\d+ certificate SHA-256 digest: ([\da-fA-F]{64})$", output, re.M)
        require(len(certs) == 1, f"expected one signer in {path.name}")
        signers.add(certs[0].lower())
        _run([tools / "zipalign", "-c", "-P", "16", "4", path], env, timeout=180)
    require(len(signers) == 1, "APK signer mismatch")
    return signers.pop()


def _installed(adb, release, expected, abi="arm64-v8a", *, package=PACKAGE):
    details = adb("shell", "dumpsys", "package", package)
    for field, value in (("versionName", release["version_name"]), ("versionCode", release["version_code"]),
                         ("primaryCpuAbi", abi)):
        actual = re.findall(rf"^\s*{field}=(\S+)", details, re.M)
        require(actual and set(actual) == {str(value)}, f"installed {field} mismatch")

    # Android renames splits. Compare the installed bytes to the exact APKs
    # whose signatures we verified, without copying large assets back over ADB.
    lines = adb("shell", "pm", "path", package).splitlines()
    paths = [line.removeprefix("package:") for line in lines]
    require(len(paths) == len(expected) and len(set(paths)) == len(paths)
            and all(re.fullmatch(r"/data/app/[a-zA-Z0-9_~+=./-]+\.apk", path) for path in paths),
            "invalid installed package inventory")
    sums = adb("shell", "sha256sum", *paths, timeout=300).splitlines()
    require(len(sums) == len(paths), "incomplete installed APK hashes")
    installed = {}
    for path, line in zip(paths, sums):
        digest, _, name = line.partition(" ")
        require(name.strip() == path and digest in expected and digest not in installed,
                "installed APK hash mismatch")
        installed[digest] = {"file": expected[digest], "installed_as": Path(path).name, "sha256": digest}
    return list(installed.values())


def install(artifact: Path, commit: str, serial: str, mode: str, out: Path, *, abi="arm64-v8a") -> dict:
    """The caller owns a fresh AVD, its readiness checks and teardown on every outcome."""
    require(re.fullmatch(r"emulator-[0-9]{4}", serial), "expected emulator serial")
    require(mode in ("apk", "splits"), "unknown preview install mode")
    try:
        release, package, digest = _artifact(artifact.resolve(), commit, mode, abi)
    except (KeyError, TypeError, zipfile.BadZipFile) as exc:
        raise ValueError(f"invalid preview artifact: {exc}") from exc
    env = {key: value for key, value in os.environ.items() if not key.startswith("GODOT_ANDROID_KEYSTORE_")}
    tools = preview.android_tools(env)
    binary = Path(env["ANDROID_HOME"]).resolve() / "platform-tools/adb"

    def adb(*args, timeout=60):
        return _run([binary, "-s", serial, *args], env, timeout)

    packages = adb("shell", "pm", "list", "packages", "-u").splitlines()
    require("package:android" in packages, "package manager unavailable")
    require(f"package:{PACKAGE}" not in packages, "preview already present, use a clean AVD")
    result = {"mode": mode, "package": PACKAGE, "commit": commit, "abi": abi,
              "diagnostic_no_audio": release.get("diagnostic_no_audio", False),
              "version_code": release["version_code"], "version_name": release["version_name"],
              "artifacts": {package.name: digest}}
    with tempfile.TemporaryDirectory(dir=out) as scratch:
        if mode == "splits":
            apks, result["device_spec"] = _splits(package, release, serial, binary,
                                                  Path(scratch), env.copy())
            expected = {_sha256(path): path.name for path in apks}
            require(len(expected) == len(apks), "duplicate APK in split set")
            action = "install-multiple"
        else:
            apks = [package]
            expected = {digest: package.name}
            action = "install"
        device_sdk = result.get("device_spec", {}).get("sdkVersion")
        result["signer_sha256"] = _verify_apks(apks, tools, env, release, device_sdk=device_sdk)
        # -R refuses replacement even if the package appeared during preparation.
        output = adb(action, "-R", *apks, timeout=600)
        require("Success" in output.splitlines(), f"installation not confirmed: {output[-500:]}")
    result["installed"] = _installed(adb, release, expected, abi)
    return result
