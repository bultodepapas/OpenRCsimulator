"""Build a private debug package with the pinned engine inside vr-simulator."""

from hashlib import sha256, sha512
import json
from pathlib import Path
from unittest.mock import patch

from tools.godot.run_checked import run_checked
from tools.telemetry.release_gate import pack_entries
from tools.vr import pilot_source, windows_edition


# Extracted from the SHA-512 verified 4.8-beta2 archive in app/get-templates.sh.
TEMPLATES = {
    "windows_debug_x86_64.exe": "362373c9387ee3155bdc56846387defb226cb80d227585aa9f127fa8c21d7c07"
                               "c8c4ecdd9a3d137500aee45782395157500c2eed85663fd86dac04b20ff25f95",
    "windows_debug_x86_64_console.exe": "07e6e4aa6332dc02ef9beea217b809b47e388fbbdbee3f69785a9d1c9b94c88d"
                                       "e4d08ae9c96117e58586aa5b3b5e6d2a8babeedee3a76c3821d9d777ac57e40a",
}


def validate(exe: Path, pilot=None, *, linux=False) -> None:
    library = exe.with_name("libopenrc_vr_exit.so" if linux else "openrc_vr_exit.dll")
    digest = sha256(library.read_bytes()).hexdigest().encode()
    descriptor = b"native/vr_exit/vr_exit.gdextension"
    pin = b"native/vr_exit/" + library.name.encode() + b".sha256"
    notice = b"native/vr_exit/LICENSE.godot-cpp.md"
    build = b"build_info.json"
    with exe.open("rb") as stream:
        offset, entries = pack_entries(stream, exe.stat().st_size, {
            descriptor: 4096, pin: 64, build: 4096, b"telemetry_release.json": 4096,
            b"tests/probe_vr_runtime.gd": 0, b"tests/probe_vr_runtime.gd.remap": 4096, notice: 65536,
        })
    license_text = entries.pop(notice, None)
    if not license_text or license_text != exe.with_name("LICENSE.godot-cpp.md").read_bytes():
        raise ValueError("Missing or different VR bridge license")
    info = json.loads(entries.get(build, b"{}"))
    platform = "Linux" if linux else "Windows"
    expected = windows_edition.LINUX_EXE if linux else windows_edition.EXE
    if exe.name != expected or info.get("variant") != windows_edition.FEATURE:
        raise ValueError(f"Expected the separate {platform} VR edition")
    if pilot is not None and info != pilot_source.build_info(pilot):
        raise ValueError("Exported build does not match the frozen pilot identity")
    if (not offset or set(entries) != {descriptor, pin, build} or entries[pin] != digest
            or b'res://' + library.name.encode() not in entries[descriptor]
            or info.get("dirty") is not (pilot is None)):
        raise ValueError(f"Unexpected {platform} debug package or exit helper")


def export(root: Path, templates: Path, out: Path, env: dict, pilot=None, missing_uids=()) -> Path:
    target = Path(env["APPDATA"]) / "Godot/export_templates/4.8.beta2"
    target.mkdir(parents=True)
    for name, expected in TEMPLATES.items():
        data = (templates / name).read_bytes()
        if sha512(data).hexdigest() != expected:
            raise ValueError(f"Unexpected export template {name}")
        (target / name).write_bytes(data)
    exe = out / "windows" / windows_edition.EXE
    exe.parent.mkdir()
    variables = dict(env, OPENRC_VR_PACKAGE_EXIT="1", OPENRC_BUILD_DIRTY="1",
                     OPENRC_BUILD_DESCRIBE="vr-simulator-dirty", OPENRC_BUILD_COMMIT="", OPENRC_BUILD_DATE="")
    if pilot is not None:
        pilot_source.check_inputs(root, pilot, imported=True, missing_uids=missing_uids)
        info = pilot_source.build_info(pilot)
        variables.update(OPENRC_BUILD_DIRTY="0", OPENRC_BUILD_DESCRIBE=info["describe"],
                         OPENRC_BUILD_COMMIT=info["commit"], OPENRC_BUILD_DATE=info["commit_date"])
    with (exe.parent / "LICENSE.godot-cpp.md").open("xb") as file:
        file.write((root / "app/native/vr_exit/LICENSE.godot-cpp.md").read_bytes())
    with windows_edition.staged(root / "app"), patch.dict("os.environ", variables, clear=True):
        result = run_checked([env["OPENRC_GODOT"], "--headless", "--path", str(root / "app"),
                              "--audio-driver", "Dummy", "--export-debug", windows_edition.PRESET, str(exe)],
                             out / "checks", label="export", timeout=900)
    if not result["ok"] or not result["complete"]:
        raise RuntimeError(f"Debug export failed. See {result['log']}")
    validate(exe, pilot)
    return exe
