"""Build the private MP-PUB-02 Club field test pack in an isolated copy."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
PACKAGE = ROOT / "research/native-kernel/package.py"


def stage_linux(executable, destination, template):
    """Copy a locally built field and only the sidecars needed by its native loader."""
    package = runpy.run_path(str(PACKAGE))
    kernel = Path("native/kernel")
    descriptor = "openrc_native_kernel.gdextension"
    library = "libopenrc_native_kernel.so"
    receipt = "package-receipt.json"
    with tempfile.TemporaryDirectory(dir=destination.parent) as pending:
        root = Path(pending)
        (root / kernel).mkdir(parents=True)
        for name in (descriptor, library, receipt, "LICENSE.godot-cpp.md"):
            source = executable.parent / kernel / name
            if not source.is_file() or source.resolve() != source:
                raise ValueError(f"Missing or redirected native sidecar: {name}")
            shutil.copyfile(source, root / kernel / name)
        if not executable.is_file() or executable.resolve() != executable:
            raise ValueError("Missing or redirected field executable")
        shutil.copyfile(executable, root / "godot")
        artifact = json.loads((root / kernel / receipt).read_bytes())
        sha = package["sha"]
        if (artifact.get("format") != package["ARTIFACT_FORMAT"]
                or artifact.get("template_sha256") != sha(template)
                or artifact.get("native_binary_sha256") != sha(root / kernel / library)
                or (root / kernel / descriptor).read_bytes() != package["DESCRIPTOR"].encode()
                or artifact.get("executable_sha256") != sha(root / "godot")):
            raise ValueError("Linux field differs from its native package receipt or pinned template")
        (root / "godot").chmod(0o700)
        root.rename(destination)


def export_linux(destination, runner, env):
    templates = Path(subprocess.check_output([ROOT / "app/get-templates.sh"], text=True).strip())
    # Only this embedded export has a replay identity. A loose PCK beside
    # a stock Linux template would identify the template instead of the game.
    with tempfile.TemporaryDirectory(dir=destination) as pending:
        executable = Path(pending) / "field.x86_64"
        subprocess.run([*runner, "--export-release", "Linux", executable], env=env, check=True)
        subprocess.run([sys.executable, PACKAGE, "finalize",
                        "--executable", executable, "--template", templates / "linux_release.x86_64"],
                       env=env, check=True)
        output = destination / "linux"
        Path(pending).rename(output)
        return output / executable.name


def build(destination):
    if not (sys.platform == "darwin" or sys.platform.startswith("linux")):
        raise SystemExit("Use a native macOS or Linux build host.")
    engine = os.environ.get("OPENRC_GODOT") or subprocess.check_output(
        [ROOT / "app/get-godot.sh"], text=True).strip()
    lock = json.loads((ROOT / "research/native-kernel/toolchain-lock.json").read_bytes())
    if subprocess.check_output([engine, "--version"], text=True).strip() != lock["godot"]["version"]:
        raise SystemExit("Wrong engine for Club trial")
    preset = "macOS" if sys.platform == "darwin" else "Linux"
    if preset == "Linux" and not (ROOT / "app/native/kernel/package.json").is_file():
        raise SystemExit("Prepare the verified Linux native package before building the field pack.")
    copy = ["--copy-mode", "clone"] if preset == "macOS" else []
    subprocess.run([sys.executable, ROOT / "tools/graphics/prepare_research.py",
                    "--dest", destination, *copy], check=True)
    app = destination / "app"
    # The native export plugin embeds the reference session probe on both
    # platforms and verifies its identity at the end of the export.
    probe = Path("research/performance/session_probe.gd")
    (destination / probe.parent).mkdir(parents=True)
    shutil.copyfile(ROOT / probe, destination / probe)
    project = app / "project.godot"
    settings = project.read_text()
    main = 'run/main_scene="res://ui/startup.tscn"'
    if settings.count(main) != 1:
        raise ValueError("Unknown startup scene")
    project.write_text(settings.replace(main, 'run/main_scene="res://field_trial.tscn"'))
    export_field(destination, preset, engine)


def export_field(destination, preset, engine):
    app = destination / "app"
    for ext in ("gd", "tscn"):
        source = ROOT / "research/multiplayer-public-beta" / f"field_trial.{ext}"
        shutil.copyfile(source, app / source.name)
    # Reuse the source trial's exact row comparator in this private export.
    shutil.copyfile(app / "tests/test_mp_flight_independence.gd", app / "field_replay.gd")
    # No version or telemetry claims for a local experimental pack.
    env = {key: value for key, value in os.environ.items()
           if not key.startswith(("OPENRC_BUILD_", "OPENRC_TELEMETRY_", "OPENRC_EXPERIMENTAL_NATIVE_MACOS_PACKAGE"))}
    env.update(OPENRC_BUILD_DESCRIBE="club-trial-dirty", OPENRC_BUILD_DIRTY="1", OPENRC_TELEMETRY_DISABLE="1")
    runner = [sys.executable, ROOT / "tools/godot/run_checked.py", "--timeout", "1800",
              "--max-log-bytes", "33554432", "--label", "mp-field", "--",
              engine, "--headless", "--audio-driver", "Dummy", "--path", app]
    subprocess.run([*runner, "--import"], env=env, check=True)
    if preset == "Linux":
        pack = export_linux(destination, runner, env)
    else:
        pack = destination / "field.pck"
        pending = destination / "field.pending.pck"
        subprocess.run([*runner, "--export-pack", preset, pending], env=env, check=True)
        pending.rename(pack)
    with pack.open("rb") as f:
        print("MP-PUB", pack, pack.stat().st_size, hashlib.file_digest(f, "sha256").hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, help="New private directory outside app/ and assets/")
    parser.add_argument("--stage-linux", type=Path, metavar="EXECUTABLE", help="Stage an existing Linux build")
    args = parser.parse_args()
    if args.stage_linux:
        templates = Path(subprocess.check_output([ROOT / "app/get-templates.sh"], text=True).strip())
        stage_linux(args.stage_linux.absolute(), args.destination.absolute(), templates / "linux_release.x86_64")
    else:
        build(args.destination.absolute())
