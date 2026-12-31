"""Build and exercise a Linux x86-64 VR pilot ZIP on an admitted Monado host."""

import argparse
from hashlib import sha512
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

from tools.godot.run_checked import run_checked
from tools.vr import check_monado, check_stereo, flight_match, pilot_kit, pilot_source, windows_export
from tools.vr.windows_edition import LINUX_EXE, LINUX_PRESET, staged


ROOT = Path(__file__).resolve().parents[2]
LIBRARY = "libopenrc_vr_exit.so"
# Godot 4.8-beta2, extracted from the verified archive used by app/get-templates.sh.
TEMPLATE = ("6e4ac0b0acc4d469b1fb6b27ba52d1b8a0fff32e64f996a00792b0ed8d2c7ddd"
            "af6d37d18e985e45dd109c48d24bd8cad2e94f926257bd80b7bd4016b45574ed")


def binaries(folder):
    result = {}
    for name in (LINUX_EXE, LIBRARY, "LICENSE.godot-cpp.md"):
        path = folder / name
        if path.is_symlink() or (name == LINUX_EXE and not os.access(path, os.X_OK)):
            raise ValueError(f"Invalid Linux kit file {name}")
        with path.open("rb") as stream:
            if name != "LICENSE.godot-cpp.md":
                header = stream.read(20)
                if header[:6] != b"\x7fELF\x02\x01" or header[18:20] != b"\x3e\x00":
                    raise ValueError(f"Expected Linux x86-64 ELF in {name}")
                stream.seek(0)
            result[name] = pilot_kit.digest(stream)
    return result


def build(editor, output, receipt):
    project = ROOT / "app"
    info = pilot_source.build_info(receipt)
    missing = pilot_source.check_inputs(ROOT, receipt, linux=True)
    data = Path(os.environ["XDG_DATA_HOME"])
    template = data / "godot/export_templates/4.8.beta2/linux_debug.x86_64"
    if sha512(template.read_bytes()).hexdigest() != TEMPLATE:
        raise ValueError("Unexpected Linux debug template")
    output.mkdir()
    subprocess.run(["bash", "tools/vr/build_exit.sh"], check=True)
    shutil.copyfile(project / "native/vr_exit/LICENSE.godot-cpp.md", output / "LICENSE.godot-cpp.md")

    def check(label, *args, required=None):
        command = [str(editor), "--headless", "--path", str(project), "--audio-driver", "Dummy", *args]
        result = run_checked(command, output / "checks", label=label, timeout=1200, required=required)
        if not result["ok"] or not result["complete"]:
            raise RuntimeError(f"Failed {label}. See {result['log']}")
        return Path(result["log"]).read_text(errors="replace")

    check("import", "--import")
    backend, digest = flight_match.baseline(check("paired", "--script", "res://tests/test_vr_flight.gd",
                                                   required=["VR flight:", ", 0 failed"]))
    pilot_source.check_inputs(ROOT, receipt, linux=True, imported=True, missing_uids=missing)
    os.environ.update(OPENRC_VR_PACKAGE_EXIT="1", OPENRC_BUILD_DIRTY="0", OPENRC_BUILD_DESCRIBE=info["describe"],
                      OPENRC_BUILD_COMMIT=info["commit"], OPENRC_BUILD_DATE=info["commit_date"])
    exe = output / LINUX_EXE
    with staged(project, linux=True):
        check("export", "--export-debug", LINUX_PRESET, str(exe))
    pilot_source.check_inputs(ROOT, receipt, linux=True, imported=True, missing_uids=missing)
    windows_export.validate(exe, receipt, linux=True)
    return backend, digest


def qualify(editor, output, wrapper, receipt, backend, digest):
    exe = output / LINUX_EXE
    expected = binaries(output)
    subprocess.run([sys.executable, "-m", "tools.vr.flight_match", "--godot", editor,
                    "--source", ROOT, "--pack", exe, "--replay-pack", "--replay-linux"], check=True)
    common = ["--wrapper", str(wrapper), "--backend", backend, "--expect-space", "stage"]
    flight = check_monado.main([*common, "--godot", str(editor), "--pack", str(exe), "--digest", digest])
    stereo = check_stereo.verify(flight, lean=True)
    cold = check_monado.main([*common, "--edition", "--package", str(exe)])
    log, = cold.glob("check/*/engine.log")
    snapshot, _ = check_stereo.diagnostics(log)
    if snapshot.get("build_commit") != receipt["source"]["commit"] or snapshot.get("platform") != "Linux":
        raise ValueError("Different cold launch identity")
    if binaries(output) != expected:
        raise ValueError("Linux binaries changed during the trial")
    print(json.dumps(dict(cold=str(cold), flight=str(flight), stereo=stereo, sha256=expected)), flush=True)
    return expected


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--identity", required=True, type=Path)
    parser.add_argument("--notices", required=True, type=Path)
    parser.add_argument("--wrapper", type=Path, default=Path("/usr/lib/x86_64-linux-gnu/libsocket_wrapper.so"))
    parser.add_argument("target", type=Path)
    args = parser.parse_args()
    target = args.target.resolve()
    if (platform.system(), platform.machine()) != ("Linux", "x86_64") or (ROOT / ".git").exists():
        parser.error("Use a private Linux x86-64 source copy without Git metadata")
    if target.exists() or target.suffix != ".zip" or ROOT / "app" in target.parents:
        parser.error("Choose a new ZIP outside app/")
    editor = args.godot.resolve(strict=True)
    identity, notices = args.identity.resolve(strict=True), args.notices.resolve(strict=True)
    wrapper = args.wrapper.resolve(strict=True)
    receipt = json.loads((identity / pilot_source.RECEIPT).read_bytes())
    os.chdir(ROOT)
    os.environ.update(OPENRC_TELEMETRY_DISABLE="1", OPENRC_GODOT=str(editor))
    output = target.with_suffix("")
    backend, digest = build(editor, output, receipt)
    expected = qualify(editor, output, wrapper, receipt, backend, digest)
    pilot_kit.write_archive(identity, notices, target, receipt, output, expected, backend, linux=True)
    with target.open("rb") as stream:
        print(pilot_kit.digest(stream), target.name)


if __name__ == "__main__":
    main()
