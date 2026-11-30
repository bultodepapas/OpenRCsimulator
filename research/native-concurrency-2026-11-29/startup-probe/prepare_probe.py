"""Bind the qualified Windows inputs and run independent, source-editor numeric startup trials."""
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE = "259165077f0dce8a392601b1240e541b93119d9d"
RUN = 46246716129
ARTIFACT = 15304254530
ZIP_SHA = "7930b3f26aed62f9807ddf4509723c6542df0b3414322fe28e6b00df197a773b"
EDITOR_SHA = "9d735a72c1a06bf42379829257b0bf966a6cf0ea507c6d8efa051bcfc8faccf2"
DLL_SHA = "e5ddb4416bf299990b243bfc607777fe9f60cdae7ced3d2ecca53e2669d04b33"
EDITOR = ROOT / ".tools/Godot_v4.8-beta2_win64.exe"
DLL = "openrc_native_kernel.dll"
TOOL_ROOT = ROOT / "tmp/native-kernel-windows"
KERNEL = ROOT / "app/native/kernel"
ORDER = [("timed", "plain", "admit"), ("plain", "admit", "timed"), ("admit", "timed", "plain")]
TREES = {
    "app": "6734d99931ac576dad7f115d4ba026cbcdd17f2c",
    "assets": "7cf388f18270d9d18f589b165ed1d07fc1c43c5c",
    "research/native-kernel": "251e63837462450aedbd3eb83acc6d8fe829b548",
    "research/native-slipstream": "bf221f4a57290982cfa7a29fb60457302238df89",
    "tools/godot": "1cb937465ead8414246e10e55bff939e85101037",
}
DATA = [
    "app/data/aircraft/jensen_ugly_stik_60.json", "app/data/fields/default.json",
    "app/data/fields/lake.json", "app/scenery/collision_setup.gd", "app/scenery/collision_world.gd",
    "app/main.gd", "app/sim/flight_session.gd", "app/sim/native_stage.gd",
    "app/app_root.gd", "app/landscapes/catalog.gd", "app/scenery/rc_track_option.gd",
]


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def write(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args], text=True).strip()


def check_source():
    for path, expected in TREES.items():
        check(git("rev-parse", "HEAD:" + path) == expected, "source tree differs: " + path)
    check(not git("status", "--porcelain", "--untracked-files=all", "--", *TREES), "dirty runtime input")
    check(git("rev-parse", "HEAD") == os.environ["GITHUB_SHA"], "wrong experiment checkout")


def stage(out, archive):
    check_source()
    meta = read(out / "upstream-artifact.json")
    check(meta["id"] == ARTIFACT and meta["name"] == "nk4-native-windows-build"
          and meta["workflow_run"]["id"] == RUN and meta["workflow_run"]["head_sha"] == SOURCE
          and not meta["expired"] and meta["digest"] == "sha256:" + ZIP_SHA, "upstream artifact identity")
    check(digest(archive) == ZIP_SHA, "downloaded upstream ZIP digest")
    TOOL_ROOT.mkdir(parents=True, exist_ok=False)
    rows = {}
    with zipfile.ZipFile(archive) as z:
        for name in z.namelist():
            value = z.read(name)
            rows[name] = hashlib.sha256(value).hexdigest()
            if name == "app/native/kernel/" + DLL:
                target = TOOL_ROOT / "lib" / DLL
            elif name == "app/native/kernel/build-receipt-windows.json":
                target = out / "upstream-install-receipt.json"
            elif name.startswith("tmp/native-kernel-windows/"):
                target = ROOT / name
                check(target.resolve().is_relative_to(TOOL_ROOT), "escaped extraction root")
            else:
                raise ValueError("unexpected artifact member " + name)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(value)
    check(digest(TOOL_ROOT / "lib" / DLL) == DLL_SHA, "actual artifact DLL")
    row = read(out / "upstream-install-receipt.json")["platforms"]["windows"]
    check(row["repository_head"] == SOURCE and row["binary_sha256"] == DLL_SHA
          and row["engine_sha256"] == EDITOR_SHA and len(row["verification"]) == 19,
          "installed artifact provenance")
    workflow = ROOT / ".github/workflows/native-startup-attribution.yml"
    files = [*sorted(HERE.glob("*.py")), HERE / "startup_probe.gd", HERE / "README.md", workflow]
    write(out / "manifest.json", {
        "experiment_commit": git("rev-parse", "HEAD"), "experiment_tree": git("rev-parse", "HEAD^{tree}"),
        "source_commit": SOURCE, "source_trees": TREES, "upstream_run": RUN, "upstream_artifact_id": ARTIFACT,
        "zip_sha256": ZIP_SHA, "archive_members_sha256": rows, "native_receipt": row,
        "workflow_and_harness_sha256": {p.relative_to(ROOT).as_posix(): digest(p) for p in files},
        "input_sha256": {p: digest(ROOT / p) for p in DATA}, "process_order": ORDER,
        "host": {"platform": platform.platform(), "machine": platform.machine(), "cpu_count": os.cpu_count(),
                 "processor": os.environ.get("PROCESSOR_IDENTIFIER"), "runner_image": os.environ.get("ImageOS"),
                 "runner_image_version": os.environ.get("ImageVersion")},
        "run_id": os.environ["GITHUB_RUN_ID"], "run_attempt": os.environ["GITHUB_RUN_ATTEMPT"],
    })


def verify(out):
    check_source()
    check(digest(EDITOR) == EDITOR_SHA, "wrong direct Windows editor")
    check(digest(KERNEL / DLL) == DLL_SHA, "wrong installed native DLL")
    check(read(out / "upstream-install-receipt.json") == read(KERNEL / "build-receipt-windows.json"),
          "official reinstall did not reproduce the qualified receipt")
    native = read(out / "manifest.json")["native_receipt"]
    check(native["engine_wrapper_sha256"] == digest(EDITOR.with_name("Godot_v4.8-beta2_win64_console.exe")),
          "wrong console launcher")
    write(out / "verified-install.json", {
        "editor_sha256": digest(EDITOR), "wrapper_sha256": native["engine_wrapper_sha256"],
        "dll_sha256": digest(KERNEL / DLL), "receipt_sha256": digest(KERNEL / "build-receipt-windows.json"),
        "extension_sha256": digest(KERNEL / "openrc_native_kernel_windows.gdextension"),
        "editor_version": subprocess.check_output([str(EDITOR), "--version"], text=True).strip(),
    })


def run(out):
    verify(out)
    runs = out / "runs"
    runs.mkdir()
    profile_root = Path(os.environ["RUNNER_TEMP"]) / ("startup-profiles-" + os.environ["GITHUB_RUN_ID"]
                                                    + "-" + os.environ["GITHUB_RUN_ATTEMPT"])
    profile_root.mkdir()
    try:
        for block, arms in enumerate(ORDER, start=1):
            for arm in arms:
                label = f"block-{block}-{arm}"
                home = profile_root / label
                (home / "roaming").mkdir(parents=True)
                (home / "local").mkdir()
                env = {**os.environ, "APPDATA": str(home / "roaming"), "LOCALAPPDATA": str(home / "local")}
                subprocess.run([
                    sys.executable, str(ROOT / "tools/godot/run_checked.py"), "--timeout", "120",
                    "--out-dir", str(out / "checks"), "--label", label,
                    "--require-text", "NATIVE_STARTUP_ATTRIBUTION_COMPLETE", "--", str(EDITOR),
                    "--headless", "--path", str(ROOT / "app"), "--audio-driver", "Dummy",
                    "--script", str(HERE / "startup_probe.gd"), "--", "--arm=" + arm,
                    "--block=" + str(block), "--output=" + (runs / (label + ".json")).as_posix(),
                ], check=True, cwd=ROOT, env=env)
                check((runs / (label + ".json")).is_file(), "missing raw report")
    finally:
        shutil.rmtree(profile_root)
    check_source()


if __name__ == "__main__":
    action, out_arg, *other = sys.argv[1:]
    directory = Path(out_arg).resolve()
    if action == "stage" and len(other) == 1:
        stage(directory, Path(other[0]))
    elif action == "verify" and not other:
        verify(directory)
    elif action == "run" and not other:
        run(directory)
    else:
        raise SystemExit("usage: prepare_probe.py stage OUT ARCHIVE | verify OUT | run OUT")
