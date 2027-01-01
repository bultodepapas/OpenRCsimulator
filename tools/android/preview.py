#!/usr/bin/env python3
"""AND-01. Build test-only Android packages from one preflighted PC revision."""
from __future__ import annotations

import argparse
import configparser
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.android import native
from tools.ci import release_preflight, source_guards
from tools.companions import qualify

PACKAGE = "org.openrcsimulator.preview"
MIN_SDK = 30
TARGET_SDK = 36
BUILD_TOOLS = "36.1.0"
# Reserve space below 2 GiB for the engine, manifests and ZIP overhead.
COMPACT_ASSETS_AT = 1_900_000_000
BUNDLETOOL = "1.18.3"
BUNDLETOOL_SHA256 = "a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29"
STIK = "data/aircraft/jensen_ugly_stik_60.json"


def require(ok, message):
    if not ok:
        raise ValueError(message)


def identity(selection, code, date, expected_object):
    tag = selection["tag"]
    require(selection["tag_object"] == expected_object, "Android tag object differs from PC preflight")
    require(1 <= code <= 2_100_000_000, "invalid Android version code")
    return {
        "version_name": tag[1:] if tag else selection["project_version"],
        "version_code": code,
        "tag_object": expected_object,
        "build": {"format": "openrc-build v1", "commit": selection["source"],
                  "commit_date": date, "dirty": False, "describe": tag or selection["source"]},
    }


def preset(source, release):
    # Keep one resource list. New desktop aircraft data and notices follow automatically.
    config = configparser.ConfigParser(interpolation=None, strict=True)
    config.read_string(source)
    linux, = [config[s] for s in config if config[s].get("platform") == '"Linux"']
    require(linux["export_filter"] == '"all_resources"', "review changed desktop resource policy")
    includes = [s.strip() for s in json.loads(linux["include_filter"]).split(",")]
    includes = [s for s in includes if not s.startswith("native/")]
    excludes = json.loads(linux["exclude_filter"]) + ", native/*"
    return bundle_preset(release, PACKAGE, "OpenRC Preview", "openrc_android_preview",
                         ", ".join(includes), excludes, linux["script_export_mode"])


def bundle_preset(release, package, name, feature, includes, excludes, script_mode):
    args = "--audio-driver Dummy" if release.get("diagnostic_no_audio") else ""
    local_x86 = release.get("emulator_x86_64", False)
    return f'''[preset.0]

name="Android AAB"
platform="Android"
runnable=false
dedicated_server=false
advanced_options=true
custom_features="{feature}"
export_filter="all_resources"
include_filter={json.dumps(includes)}
exclude_filter={json.dumps(excludes)}
script_export_mode={script_mode}

[preset.0.options]

gradle_build/use_gradle_build=true
gradle_build/export_format=1
gradle_build/min_sdk="{MIN_SDK}"
gradle_build/target_sdk="{TARGET_SDK}"
gradle_build/compress_native_libraries=false
architectures/armeabi-v7a=false
architectures/arm64-v8a={str(not local_x86).lower()}
architectures/x86=false
architectures/x86_64={str(local_x86).lower()}
version/code={release["version_code"]}
version/name={json.dumps(release["version_name"])}
package/unique_name="{package}"
package/name="{name}"
package/signed=true
launcher_icons/main_192x192="res://android_launcher.svg"
permissions/internet=false
command_line/extra_args={json.dumps(args)}
'''


def inspect_package(path, release, stik):
    bundle = path.suffix == ".aab"
    assets = "assetPackInstallTime/assets/" if bundle else "assets/"
    with zipfile.ZipFile(path) as archive:
        names = set(archive.namelist())
        require(len(names) == len(archive.infolist()), "duplicate Android package entries")
        require(assets + "telemetry_release.json" not in names, "production telemetry in preview")
        for item in ("assets.sparsepck", "project.binary", "build_info.json", STIK, "data/aircraft_models/package_proofs.json",
                     "data/aircraft_customization_package.json"):
            require(assets + item in names and archive.getinfo(assets + item).file_size,
                    f"missing Android resource {item}")
        for script in ("input/touch_sticks.gd", "ui/touch_flight.gd", "ui/android_preview_observer.gd"):
            raw, compiled, remap = (assets + script + suffix for suffix in ("", "c", ".remap"))
            target = re.escape(("res://" + script + "c").encode())
            require((raw in names and archive.getinfo(raw).file_size) or
                    (compiled in names and archive.getinfo(compiled).file_size and remap in names
                     and re.search(rb'^\s*path\s*=\s*"' + target + rb'"\s*$', archive.read(remap), re.MULTILINE)),
                    f"missing Android preview script or remap for {script}")
        require(json.loads(archive.read(assets + "build_info.json")) == release["build"],
                "Android build identity differs from PC source")
        require(archive.read(assets + STIK) == stik, "reference aircraft differs from source")
        libraries = native.inventory(archive, bundle, "x86_64" if release.get("emulator_x86_64") else "arm64-v8a")
    with path.open("rb") as stream:
        return {"file": path.name, "bytes": path.stat().st_size, "libraries": libraries,
                "sha256": hashlib.file_digest(stream, "sha256").hexdigest()}


def verify_manifest(badging, release, *, device_sdk=None, package_name=PACKAGE):
    package = next((line for line in badging.splitlines() if line.startswith("package: ")), "")
    for key, expected in (("name", package_name), ("versionName", release["version_name"]),
                          ("versionCode", release["version_code"])):
        require(f" {key}='{expected}'" in package, f"APK {key} mismatch")
    # bundletool can raise the base split's minimum for a targeted device.
    # The universal APK must still cover the entire advertised API range.
    limit = MIN_SDK if device_sdk is None else device_sdk
    minimum = re.findall(r"^sdkVersion:'([0-9]+)'$", badging, re.M)
    target = re.findall(r"^targetSdkVersion:'([0-9]+)'$", badging, re.M)
    require(type(limit) is int and len(minimum) == 1 and MIN_SDK <= int(minimum[0]) <= limit
            and target == [str(TARGET_SDK)], "APK SDK mismatch")
    require("android.permission.INTERNET" not in badging, "unexpected Internet permission")


def check_local_binding(root):
    pins, _ = qualify.plan(root)
    path = root / source_guards.BINDING
    require(not path.is_symlink() and
            (path.read_bytes() if path.is_file() else None) == (qualify.encode(pins) if pins else None),
            "missing or stale companion binding, run tools/companions/qualify.py first")


def stage_project(root, project, release):
    # Keep the project beside app/ so ../assets and ../research proof sources still resolve.
    tracked = subprocess.check_output(["git", "ls-files", "-z", "--", "app/"], cwd=root)
    files = [Path(os.fsdecode(name)) for name in tracked.split(b"\0") if name]
    if (root / source_guards.BINDING).is_file():
        files.append(Path(source_guards.BINDING))
    for name in files:
        dest = project / name.relative_to("app")
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(root / name, dest)
    # Use the existing square logo. Android reports an export error without a launcher icon.
    shutil.copyfile(root / "site/favicon.svg", project / "android_launcher.svg")
    cfg = project / "export_presets.cfg"
    cfg.write_text(preset(cfg.read_text(encoding="utf-8"), release), encoding="utf-8")


def android_tools(env):
    java, sdk = Path(env["JAVA_HOME"]).resolve(), Path(env["ANDROID_HOME"]).resolve()
    tools = sdk / "build-tools" / BUILD_TOOLS
    for binary in (java / "bin/java", java / "bin/keytool", tools / "aapt", tools / "apksigner", tools / "zipalign",
                   sdk / f"platforms/android-{TARGET_SDK}/android.jar"):
        require(binary.is_file(), f"missing Android prerequisite {binary}")
    # The SDK's apksigner shell script resolves java on PATH, even with JAVA_HOME set.
    env["PATH"] = os.pathsep.join((str(java / "bin"), env.get("PATH", os.defpath)))
    return tools


def trial_key(work, env):
    # Never use or cache a production key. A new install is needed between independent trials.
    key = work / "trial.keystore"
    subprocess.run([Path(env["JAVA_HOME"]) / "bin/keytool", "-genkeypair", "-keystore", key, "-alias", "trial",
                    "-dname", "CN=OpenRC Test Only", "-keyalg", "RSA", "-validity", "365",
                    "-storepass", "android", "-keypass", "android"], check=True, env=env)
    env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(key), GODOT_ANDROID_KEYSTORE_RELEASE_USER="trial",
               GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="android")


def prepare_tools(work, env):
    tools = android_tools(env)
    java, sdk = Path(env["JAVA_HOME"]).resolve(), Path(env["ANDROID_HOME"]).resolve()
    env.update(XDG_CONFIG_HOME=str(work / "config"), XDG_DATA_HOME=str(work / "data"),
               XDG_CACHE_HOME=str(work / "cache"))
    editor = subprocess.check_output(["app/get-godot.sh"], cwd=ROOT, env=env, text=True).strip()
    archive = subprocess.check_output(["app/get-templates.sh", "--archive"], cwd=ROOT,
                                      env=env, text=True).strip()
    with zipfile.ZipFile(archive) as tpz:
        version = tpz.read("templates/version.txt").decode().strip()
        require(re.fullmatch(r"4\.\d+\.[\w.]+", version), "unknown Godot template version")
        dest = work / "data/godot/export_templates" / version
        dest.mkdir(parents=True)
        with tpz.open("templates/android_source.zip") as src, (dest / "android_source.zip").open("xb") as dst:
            shutil.copyfileobj(src, dst)
    settings = work / "config/godot" / f"editor_settings-{'.'.join(version.split('.')[:2])}.tres"
    settings.parent.mkdir(parents=True, exist_ok=True)
    settings.write_text('[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
                        f'export/android/java_sdk_path = {json.dumps(str(java))}\n'
                        f'export/android/android_sdk_path = {json.dumps(str(sdk))}\n', encoding="utf-8")
    trial_key(work, env)
    return editor, tools, version


def bundletool():
    name = f"bundletool-all-{BUNDLETOOL}.jar"
    cached = ROOT / ".tools" / name
    cached.parent.mkdir(exist_ok=True)
    if not cached.exists():
        url = f"https://github.com/google/bundletool/releases/download/{BUNDLETOOL}/{name}"
        with tempfile.TemporaryDirectory(dir=cached.parent) as temp:
            download = Path(temp) / name
            subprocess.run(["curl", "--fail", "--location", "--retry", "3", "-o", download, url], check=True)
            with download.open("rb") as stream:
                require(hashlib.file_digest(stream, "sha256").hexdigest() == BUNDLETOOL_SHA256,
                        "wrong bundletool download")
            try:
                os.link(download, cached)
            except FileExistsError:
                pass  # A parallel job populated the cache. Verify its bytes below.
    require(cached.is_file() and not cached.is_symlink(), "invalid bundletool cache path")
    with cached.open("rb") as stream:
        require(hashlib.file_digest(stream, "sha256").hexdigest() == BUNDLETOOL_SHA256, "wrong cached bundletool")
    return cached


def verify_bundle_config(output):
    # Play generates its own APKs. Check the bundle's instructions separately
    # from zipalign on the universal APK we generate here.
    settings = json.loads(output).get("optimizations", {}).get("uncompressNativeLibraries", {})
    require(settings.get("enabled") is True and settings.get("alignment") == "PAGE_ALIGNMENT_16K",
            "AAB must request uncompressed native libraries with 16 KB alignment")
    return settings["alignment"]


def asset_index(path):
    with zipfile.ZipFile(path) as archive:
        return {info.filename: (info.file_size, info.CRC) for info in archive.infolist()
                if info.filename.startswith("assetPackInstallTime/assets/")}


def sign_compact_bundle(work, env, aab, unsigned):
    # Android 16 refused our 2.54 GB universal APK during install. Change the
    # bundle's install-time asset policy so both APK paths use compression.
    java = Path(env["JAVA_HOME"]) / "bin"
    signed = work / "compact.aab"
    subprocess.run([java / "jarsigner", "-keystore", env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"],
                    "-storepass", "android", "-keypass", "android", "-signedjar", signed, unsigned, "trial"],
                   env=env, check=True)
    subprocess.run([java / "jarsigner", "-verify", signed], env=env, check=True)
    output = subprocess.check_output([java / "java", "-jar", bundletool(), "dump", "config",
                                      f"--bundle={signed}"], env=env, text=True)
    verify_bundle_config(output)
    require(json.loads(output).get("compression", {}).get("installTimeAssetModuleDefaultCompression") == "COMPRESSED",
            "bundletool did not enable install-time compression")
    require(asset_index(aab) == asset_index(signed), "install-time assets changed during compression")
    signed.replace(aab)


def compact_bundle(work, env, aab):
    assets = asset_index(aab)
    if sum(size for size, _ in assets.values()) < COMPACT_ASSETS_AT:
        return False
    with tempfile.TemporaryDirectory(dir=work) as stage:
        dest = Path(stage)
        unsigned = dest / "unsigned.aab"
        subprocess.run([Path(env["JAVA_HOME"]) / "bin/java", "-Xmx3g", "-cp", bundletool(),
                        Path(__file__).with_name("CompressAssets.java"), aab, unsigned], check=True, env=env)
        sign_compact_bundle(dest, env, aab, unsigned)
    return True


def build_apks(env, aab, dest, device_spec=None):
    command = [Path(env["JAVA_HOME"]) / "bin/java", "-Xmx4g", "-jar", bundletool()]
    alignment = verify_bundle_config(subprocess.check_output(
        [*command, "dump", "config", f"--bundle={aab}"], text=True, env=env))
    mode = f"--device-spec={device_spec}" if device_spec else "--mode=universal"
    subprocess.run([*command, "build-apks", mode, "--output-format=DIRECTORY",
                    f"--bundle={aab}", f"--output={dest}", "--ks=" + env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"],
                    "--ks-key-alias=trial", "--ks-pass=pass:android", "--key-pass=pass:android"], check=True, env=env)
    return alignment


def verify_apk(tools, env, apk):
    subprocess.run([tools / "apksigner", "verify", apk], check=True, env=env)
    subprocess.run([tools / "zipalign", "-c", "-P", "16", "4", apk], check=True, env=env)


def make_apk(work, env, aab, apk, tools, release):
    # Scratch is inside out. Rename on the same volume instead of creating and
    # unpacking another full-size .apks archive around the universal APK.
    dest = work / "universal"
    alignment = build_apks(env, aab, dest)
    (dest / "universal.apk").rename(apk)
    require(apk.stat().st_size < 2**31, "APK exceeds the tested Android installer size range")
    verify_apk(tools, env, apk)
    verify_manifest(subprocess.check_output([tools / "aapt", "dump", "badging", apk], text=True, env=env), release)
    return alignment


def seed_imports(root, project):
    """Reuse trusted local media after an editor import. Never copy editor state or follow links."""
    source = root / "app/.godot/imported"
    require(not source.is_symlink() and not source.parent.is_symlink() and source.is_dir(),
            "expected a local Godot import cache")
    dest = project / ".godot/imported"
    dest.mkdir(parents=True)
    for item in source.iterdir():
        require(not item.is_symlink() and item.is_file(), f"unexpected import cache entry {item.name}")
        shutil.copyfile(item, dest / item.name)


def build(out, release, *, reuse_imports=False):
    env = {key: value for key, value in os.environ.items()
           if not key.startswith(("OPENRC_TELEMETRY_", "OPENRC_CLUB_", "OPENRC_HOME_PREVIEW_",
                                  "OPENRC_HOME_NATIVE_TEXTURES", "GODOT_ANDROID_KEYSTORE_"))}
    info = release["build"]
    env.update(OPENRC_TELEMETRY_DISABLE="1", OPENRC_BUILD_COMMIT=info["commit"], OPENRC_BUILD_DATE=info["commit_date"],
               OPENRC_BUILD_DESCRIBE=info["describe"], OPENRC_BUILD_DIRTY="0")
    out.mkdir(parents=True, exist_ok=False)
    timings = {}
    with tempfile.TemporaryDirectory(dir=out) as scratch:
        editor, tools, version = prepare_tools(Path(scratch), env)

        def checked(label, *args):
            started = time.monotonic()
            subprocess.run([sys.executable, ROOT / "tools/godot/run_checked.py", "--out-dir", out / "checks",
                            "--timeout", "1800", "--label", label, "--", editor, "--headless", "--path", project,
                            "--audio-driver", "Dummy", *args], check=True, env=env, cwd=ROOT)
            timings[label] = round(time.monotonic() - started, 2)

        target = "x86_64-emulator" if release.get("emulator_x86_64") else "arm64-preview"
        name = f"openrc-{info['describe']}-android-{target}"
        if release.get("diagnostic_no_audio"):
            name += "-diagnostic-no-audio"
        aab, apk = out / (name + ".aab"), out / (name + ".apk")
        # Release imported assets and Gradle intermediates before generating the APK set.
        with tempfile.TemporaryDirectory(dir=ROOT, prefix=".android-") as app:
            project = Path(app)
            stage_project(ROOT, project, release)
            if reuse_imports:
                seed_imports(ROOT, project)
            checked("android-import", "--import")
            checked("android-bundle", "--install-android-build-template", "--export-release", "Android AAB", aab)
        stik = (ROOT / "app" / STIK).read_bytes()
        started = time.monotonic()
        compressed = compact_bundle(Path(scratch), env, aab)
        packages = [inspect_package(aab, release, stik)]
        alignment = make_apk(Path(scratch), env, aab, apk, tools, release)
        packages.append(inspect_package(apk, release, stik))
        require(packages[0]["libraries"] == packages[1]["libraries"], "APK native libraries differ from AAB")
        timings["derive-and-check-apk"] = round(time.monotonic() - started, 2)
    report = dict(release, packages=packages, seconds=timings, template=version,
                  application_id=PACKAGE, bundle_alignment=alignment, device_tested=False,
                  seeded_imports=reuse_imports, compressed_install_assets=compressed)
    (out / "preview.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path, help="new directory outside app/")
    parser.add_argument("--reuse-imports", action="store_true",
                        help="local trials only, seed the checked import from trusted app/.godot/imported files")
    parser.add_argument("--diagnostic-no-audio", action="store_true",
                        help="local crash isolation only, use Godot's Dummy audio driver")
    parser.add_argument("--emulator-x86-64", action="store_true",
                        help="local emulator only, export x86_64 instead of the ARM64 candidate")
    args = parser.parse_args()
    out = args.out.resolve()
    require(not out.is_relative_to(ROOT / "app") and not out.is_relative_to(ROOT / ".git"), "unsafe output path")
    ci = os.environ.get("GITHUB_ACTIONS") == "true"
    require(not (ci and args.reuse_imports), "CI requires a fresh import")
    require(not (ci and args.diagnostic_no_audio), "CI requires the regular audio driver")
    require(not (ci and args.emulator_x86_64), "CI requires ARM64")
    sha = os.environ["GITHUB_SHA"] if ci else subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    ref = os.environ["GITHUB_REF"] if ci else "refs/heads/local"
    selection = release_preflight.preflight(ROOT, os.environ["GITHUB_EVENT_NAME"] if ci else "workflow_dispatch", ref, sha)
    if not ci:
        check_local_binding(ROOT)
    date = subprocess.check_output(["git", "show", "-s", "--format=%cI", sha], cwd=ROOT, text=True).strip()
    release = identity(selection, int(os.environ["GITHUB_RUN_NUMBER"]) if ci else 1, date,
                       os.environ.get("OPENRC_EXPECTED_TAG_OBJECT") or None)
    if args.diagnostic_no_audio:
        release["diagnostic_no_audio"] = True
    if args.emulator_x86_64:
        release["emulator_x86_64"] = True
    build(out, release, reuse_imports=args.reuse_imports)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError, zipfile.BadZipFile) as exc:
        sys.exit(f"Android preview failed: {exc}")
