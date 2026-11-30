"""Bind the qualified input and run the frozen startup fixture around its public field call."""
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
BASE = HERE.parent / "startup-probe"
ROOT = HERE.parents[2]
WORKFLOW = ROOT / ".github/workflows/native-field-attribution.yml"
FIXTURE = "c7f553d230a6870220c7592e009f07e40feb0be1"
FROZEN = {
    "startup_probe.gd": "1daeb63742650be6e3c55d4310d94e407eeef66c29c8c1b4c68e981babf192f4",
    "prepare_probe.py": "f199eb7a5ddd43894ed4bf30559f21098031353bde12f0efe22437f7c959ece9",
    "reduce.py": "e93326f5c7430bb633166719314361255fb6315e5d84b8c83c959b9a9eaaf4cc",
}
ORDER = [("plain", "debug", "profile"), ("debug", "profile", "plain"), ("profile", "plain", "debug")]
LOG_LIMIT = 24 * 1024 * 1024
EXPERIMENT_FILES = (WORKFLOW, HERE / "README.md", HERE / "field_probe.gd", HERE / "prepare_probe.py", HERE / "reduce.py")
FIELD_INPUTS = ("app/data/ground/surface_friction.json", "app/physics/ground_surfaces.gd", "app/physics/ground_support.gd",
                "app/sim/environment.gd", "app/sim/native/native_configuration.gd")
prior = runpy.run_path(str(BASE / "prepare_probe.py"))
check, digest, read, write = (prior[key] for key in ("check", "digest", "read", "write"))


def check_fixture():
    for name, expected in FROZEN.items():
        check(digest(BASE / name) == expected, "wrong frozen research fixture: " + name)


def driver_source():
    check_fixture()
    original = (BASE / "startup_probe.gd").read_text(encoding="utf-8")
    hook = 'if not _session.set_field(_field):\n\t\treturn _reject("set_field refused")'
    replacement = (
        'var field_details: Dictionary = observe_field(_session, _field, entry, _block, _output,\n'
        '\t\tOS.get_environment("OPENRC_FIELD_ARM"))\n'
        '\t_row.field_measurement = field_details\n'
        '\tif not field_details.get("ok", false):\n'
        '\t\treturn _reject("field observation failed: " + str(field_details.get("error", "unknown")))'
    )
    observer = (HERE / "field_probe.gd").read_text(encoding="utf-8")
    header = "extends RefCounted\n"
    check(original.count(hook) == 1 and observer.count(header) == 1, "ambiguous field observation seam")
    # Embed the standalone observer into the research CLI, whose original --script is outside res://.
    return original.replace(hook, replacement) + "\n" + observer.split(header, 1)[1]


def stage(out, archive):
    check_fixture()
    prior["stage"](out, archive)
    driver = out / "field_driver.gd"
    driver.write_bytes(driver_source().encode("utf-8"))
    manifest = read(out / "manifest.json")
    manifest["field_probe"] = {
        "fixture_commit": FIXTURE, "fixture_sha256": FROZEN, "process_order": ORDER,
        "driver_sha256": digest(driver),
        "workflow_and_harness_sha256": {p.relative_to(ROOT).as_posix(): digest(p) for p in EXPERIMENT_FILES},
    }
    for path in FIELD_INPUTS:
        manifest["input_sha256"][path] = digest(ROOT / path)
    write(out / "manifest.json", manifest)


def verify(out):
    check_fixture()
    prior["verify"](out)
    driver = out / "field_driver.gd"
    manifest = read(out / "manifest.json")["field_probe"]
    check(driver.read_bytes() == driver_source().encode("utf-8") and digest(driver) == manifest["driver_sha256"],
          "generated research driver changed")
    check(manifest["workflow_and_harness_sha256"] == {p.relative_to(ROOT).as_posix(): digest(p) for p in EXPERIMENT_FILES},
          "field harness changed after staging")


def run(out):
    verify(out)
    runs = out / "runs"
    runs.mkdir()
    profiles = Path(os.environ["RUNNER_TEMP"]) / ("field-profiles-" + os.environ["GITHUB_RUN_ID"]
                                                  + "-" + os.environ["GITHUB_RUN_ATTEMPT"])
    profiles.mkdir()
    try:
        for block, arms in enumerate(ORDER, 1):
            for arm in arms:
                label = f"block-{block}-{arm}"
                home = profiles / label
                (home / "roaming").mkdir(parents=True)
                (home / "local").mkdir()
                env = {**os.environ, "APPDATA": str(home / "roaming"), "LOCALAPPDATA": str(home / "local"),
                       "OPENRC_FIELD_ARM": arm}
                flags = [] if arm == "plain" else ["-d", "--ignore-error-breaks"]
                subprocess.run([
                    sys.executable, str(ROOT / "tools/godot/run_checked.py"), "--timeout", "150",
                    "--out-dir", str(out / "checks"), "--label", label, "--max-log-bytes", str(LOG_LIMIT),
                    "--require-text", "NATIVE_STARTUP_ATTRIBUTION_COMPLETE", "--", str(prior["EDITOR"]),
                    "--headless", "--path", str(ROOT / "app"), "--audio-driver", "Dummy", *flags,
                    "--script", str(out / "field_driver.gd"), "--", "--arm=timed", "--block=" + str(block),
                    "--output=" + (runs / (label + ".json")).as_posix(),
                ], check=True, cwd=ROOT, env=env)
                check((runs / (label + ".json")).is_file(), "missing raw report: " + label)
    finally:
        shutil.rmtree(profiles)
    prior["check_source"]()


if __name__ == "__main__":
    action, folder, *other = sys.argv[1:]
    out = Path(folder).resolve()
    if action == "stage" and len(other) == 1:
        stage(out, Path(other[0]))
    elif action in ("verify", "run") and not other:
        (verify if action == "verify" else run)(out)
    else:
        raise SystemExit("usage: prepare_probe.py stage OUT ZIP | verify OUT | run OUT")
