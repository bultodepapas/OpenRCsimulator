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
from tools.ci import release_preflight, source_guards
from tools.companions import qualify

PACKAGE = "org.openrcsimulator.preview"
MIN_SDK = 30
TARGET_SDK = 36
BUILD_TOOLS = "36.1.0"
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
    return f'''[preset.0]

name="Android AAB"
platform="Android"
runnable=false
dedicated_server=false
advanced_options=true
custom_features="openrc_android_preview"
export_filter="all_resources"
include_filter={json.dumps(", ".join(includes))}
exclude_filter={json.dumps(excludes)}
script_export_mode={linux["script_export_mode"]}

[preset.0.options]

gradle_build/use_gradle_build=true
gradle_build/export_format=1
gradle_build/min_sdk="{MIN_SDK}"
gradle_build/target_sdk="{TARGET_SDK}"
gradle_build/compress_native_libraries=false
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
version/code={release["version_code"]}
version/name={json.dumps(release["version_name"])}
package/unique_name="{PACKAGE}"
package/name="OpenRC Preview"
package/signed=true
permissions/internet=false
'''


def inspect_package(path, release, stik):
    bundle = path.suffix == ".aab"
    assets = "assetPackInstallTime/assets/" if bundle else "assets/"
    libs = "base/lib/" if bundle else "lib/"
    with zipfile.ZipFile(path) as archive:
        names = set(archive.namelist())
        require(len(names) == len(archive.infolist()), "duplicate Android package entries")
        require(libs + "arm64-v8a/libgodot_android.so" in names, "missing ARM64 engine")
        require(all(name.startswith(libs + "arm64-v8a/") for name in names
                    if name.startswith(libs) and name.endswith(".so")), "unexpected Android ABI")
        require(assets + "telemetry_release.json" not in names, "production telemetry in preview")
        for item in ("assets.sparsepck", "build_info.json", STIK, "data/aircraft_models/package_proofs.json",
                     "data/aircraft_customization_package.json"):
            require(assets + item in names and archive.getinfo(assets + item).file_size,
                    f"missing Android resource {item}")
        require(json.loads(archive.read(assets + "build_info.json")) == release["build"],
                "Android build identity differs from PC source")
        require(archive.read(assets + STIK) == stik, "reference aircraft differs from source")
    with path.open("rb") as stream:
        return {"file": path.name, "bytes": path.stat().st_size,
                "sha256": hashlib.file_digest(stream, "sha256").hexdigest()}


def verify_manifest(badging, release):
    package = next((line for line in badging.splitlines() if line.startswith("package: ")), "")
    for key, expected in (("name", PACKAGE), ("versionName", release["version_name"]),
                          ("versionCode", release["version_code"])):
        require(f" {key}='{expected}'" in package, f"APK {key} mismatch")
    require(f"sdkVersion:'{MIN_SDK}'" in badging and f"targetSdkVersion:'{TARGET_SDK}'" in badging,
            "APK SDK mismatch")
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
    cfg = project / "export_presets.cfg"
    cfg.write_text(preset(cfg.read_text(encoding="utf-8"), release), encoding="utf-8")


def prepare_tools(work, env):
    java, sdk = Path(env["JAVA_HOME"]).resolve(), Path(env["ANDROID_HOME"]).resolve()
    tools = sdk / "build-tools" / BUILD_TOOLS
    for binary in (java / "bin/java", java / "bin/keytool", tools / "aapt", tools / "apksigner", tools / "zipalign",
                   sdk / f"platforms/android-{TARGET_SDK}/android.jar"):
        require(binary.is_file(), f"missing Android prerequisite {binary}")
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
    # Never use or cache a production key. A new install is needed between independent trials.
    key = work / "trial.keystore"
    subprocess.run([java / "bin/keytool", "-genkeypair", "-keystore", key, "-alias", "trial",
                    "-dname", "CN=OpenRC Test Only", "-keyalg", "RSA", "-validity", "365",
                    "-storepass", "android", "-keypass", "android"], check=True)
    env.update(GODOT_ANDROID_KEYSTORE_RELEASE_PATH=str(key), GODOT_ANDROID_KEYSTORE_RELEASE_USER="trial",
               GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="android")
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


def make_apk(work, env, aab, apk, tools, release):
    # Build from the actual bundle, including its install-time asset pack. No second Godot export.
    apk_set = work / "preview.apks"
    java = Path(env["JAVA_HOME"]) / "bin/java"
    subprocess.run([java, "-Xmx4g", "-jar", bundletool(), "build-apks", "--mode=universal",
                    f"--bundle={aab}", f"--output={apk_set}", "--ks=" + env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"],
                    "--ks-key-alias=trial", "--ks-pass=pass:android", "--key-pass=pass:android"], check=True, env=env)
    with zipfile.ZipFile(apk_set) as archive, archive.open("universal.apk") as src, apk.open("xb") as dst:
        shutil.copyfileobj(src, dst)
    subprocess.run([tools / "apksigner", "verify", apk], check=True)
    subprocess.run([tools / "zipalign", "-c", "-P", "16", "4", apk], check=True)
    verify_manifest(subprocess.check_output([tools / "aapt", "dump", "badging", apk], text=True), release)


def build(out, release):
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

        name = f"openrc-{info['describe']}-android-arm64-preview"
        aab, apk = out / (name + ".aab"), out / (name + ".apk")
        # Release imported assets and Gradle intermediates before generating the APK set.
        with tempfile.TemporaryDirectory(dir=ROOT, prefix=".android-") as app:
            project = Path(app)
            stage_project(ROOT, project, release)
            checked("android-import", "--import")
            checked("android-bundle", "--install-android-build-template", "--export-release", "Android AAB", aab)
        stik = (ROOT / "app" / STIK).read_bytes()
        packages = [inspect_package(aab, release, stik)]
        started = time.monotonic()
        make_apk(Path(scratch), env, aab, apk, tools, release)
        packages.append(inspect_package(apk, release, stik))
        timings["derive-and-check-apk"] = round(time.monotonic() - started, 2)
    report = dict(release, packages=packages, seconds=timings, template=version,
                  application_id=PACKAGE, device_tested=False)
    (out / "preview.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", required=True, type=Path, help="new directory outside app/")
    args = parser.parse_args()
    out = args.out.resolve()
    require(not out.is_relative_to(ROOT / "app") and not out.is_relative_to(ROOT / ".git"), "unsafe output path")
    ci = os.environ.get("GITHUB_ACTIONS") == "true"
    sha = os.environ["GITHUB_SHA"] if ci else subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    ref = os.environ["GITHUB_REF"] if ci else "refs/heads/local"
    selection = release_preflight.preflight(ROOT, os.environ["GITHUB_EVENT_NAME"] if ci else "workflow_dispatch", ref, sha)
    if not ci:
        check_local_binding(ROOT)
    date = subprocess.check_output(["git", "show", "-s", "--format=%cI", sha], cwd=ROOT, text=True).strip()
    release = identity(selection, int(os.environ["GITHUB_RUN_NUMBER"]) if ci else 1, date,
                       os.environ.get("OPENRC_EXPECTED_TAG_OBJECT") or None)
    build(out, release)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError, zipfile.BadZipFile) as exc:
        sys.exit(f"Android preview failed: {exc}")
