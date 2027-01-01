"""Bundle the current Hangar with the verified Pilot game and optional simulator."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

from tools.release import legal_notices
from tools.vr import hangar_kit, pilot_kit
from tools.vr.windows_edition import EXE, LINUX_EXE


HERE = Path(__file__).resolve().parent / "portable"
BASE = {
    "windows": "OpenRC-Simulator-VR-xr01-windows-x86_64.zip",
    "linux": "OpenRC-Simulator-VR-xr01-linux-x86_64.zip",
}
SIMULATOR = "OpenRC-Simulator-VR-xr01-simulator-addon.zip"
PINS = {
    BASE["windows"]: "ad10ec93ed4832b63ec54f2c0e3e4bac1e600d37a37fb5a916da95f291b3429d",
    BASE["linux"]: "82d64b016c683c6e19c793fbbc65a3068b4a6736ccfa06232399186b540d4529",
    SIMULATOR: "6ec63932341045fd4eb3046a0591024ccf2a1fa58f3eeefe05e8b316d6fb755c",
}
START = {"windows": "Start OpenRC VR.cmd", "linux": "start-vr.sh"}
OUTPUT = {"windows": "OpenRC-VR-Hangar-04-Windows-x64.zip", "linux": "OpenRC-VR-Hangar-04-Linux-x86_64.zip"}
WINDOWS = """WINDOWS
Use Extract All, open the new folder and double-click Start OpenRC VR.cmd.
Run as a standard user. Choose a number.

1   Play with a headset connected to your PC.
2   Try the included headset simulator without a headset. Right-drag to
    look around. Shift-wheel leans, Home resets. This mode is muted.
3   Play on the desktop or calibrate a transmitter.
0   Exit the launcher."""
LINUX = """LINUX
Extract the ZIP. Open a terminal in this folder and run sh start-vr.sh.
Choose 1 for your PC headset or 2 to play on the desktop and set up
controls. The desktop option uses a normal monitor. Choose 0 to exit.

You can also run sh start-vr.sh headset or sh start-vr.sh desktop."""


def digest(path):
    with path.open("rb") as stream:
        return pilot_kit.digest(stream)


def check_input(path, name):
    if path.is_symlink() or not path.is_file() or digest(path) != PINS[name]:
        raise ValueError(f"Missing or changed download: {name}")


def program_path(name):
    # The release legal bundle always stays at the archive root.
    return name if name.startswith("legal/") else "OpenRC/" + name


def relocate(staged, names):
    # Info-ZIP copies compressed members and updates both sets of headers.
    # Avoid decompressing and re-encoding the embedded game just to move it.
    notes = subprocess.check_output(["zipnote", staged], text=True)
    for name in names:
        if program_path(name) == name:
            continue
        marker = f"@ {name}\n"
        if notes.count(marker) != 1:
            raise ValueError(f"Missing or ambiguous ZIP entry: {name}")
        notes = notes.replace(marker, marker + f"@={program_path(name)}\n")
    subprocess.run(["zipnote", "-w", staged], input=notes, text=True, check=True)


def additions(platform, inputs):
    windows = platform == "windows"
    launcher = START[platform]
    guide = (HERE / "Quick Start.txt").read_text(encoding="utf-8")
    guide = guide.replace("@LAUNCH@", WINDOWS if windows else LINUX).replace(
        "@PROFILE@", r"%APPDATA%\OpenRC Simulator VR" if windows else "~/.local/share/OpenRC Simulator VR")
    newline = "\r\n" if windows else "\n"
    extra = {
        launcher: (HERE / launcher).read_text(encoding="ascii").replace("\n", newline).encode("ascii"),
        "Quick Start.txt": guide.replace("\n", newline).encode("ascii"),
    }
    for member, data in hangar_kit.contents().items():
        if not member.endswith(".sh" if windows else ".cmd"):
            extra["OpenRC/" + member] = data
    if windows:
        path = inputs / SIMULATOR
        check_input(path, SIMULATOR)
        with ZipFile(path) as source:
            legal_notices.check_archive_paths(source.infolist())
            for member in source.namelist():
                if member.endswith(".sh"):
                    continue
                key = "OpenRC/" + member
                if key in extra:
                    raise ValueError(f"Conflicting add-on: {member}")
                extra[key] = source.read(member)
    return extra


def verify(archive, expected, platform):
    with ZipFile(archive) as package:
        legal_notices.verify_archive(package, required=True)
        if set(package.namelist()) != set(expected) or len(package.infolist()) != len(expected):
            raise ValueError("Unexpected portable ZIP inventory")
        for member, value in expected.items():
            with package.open(member) as stream:
                if pilot_kit.digest(stream) != value:
                    raise ValueError(f"Changed portable file: {member}")
        if platform == "linux":
            for name in (START[platform], "OpenRC/" + LINUX_EXE, "OpenRC/openrc-vr.sh", "OpenRC/openrc-vr-hangar.sh"):
                if not (package.getinfo(name).external_attr >> 16) & 0o100:
                    raise ValueError(f"Missing executable permission: {name}")


def assemble(staged, inputs, platform):
    """Modify only the disposable staging copy. Verify all bytes before publishing."""
    check_input(staged, BASE[platform])
    extra = additions(platform, inputs)
    with ZipFile(staged) as original:
        legal_notices.verify_archive(original, required=True)
        build = json.loads(original.read("BUILD.json"))
        if build["executable"] != (EXE if platform == "windows" else LINUX_EXE):
            raise ValueError("Wrong game platform")
        names = original.namelist()
        expected = {program_path(name): value for name, value in build["sha256"].items()}
        for name in names:
            if name == "BUILD.json" or name.startswith("legal/"):
                expected[program_path(name)] = hashlib.sha256(original.read(name)).hexdigest()
        if set(expected) != set(map(program_path, names)) or expected.keys() & extra.keys():
            raise ValueError("Unexpected file or collision in base archive")
    relocate(staged, names)
    with ZipFile(staged, "a") as package:
        for name, data in sorted(extra.items()):
            info = ZipInfo(name)
            info.create_system = 3
            info.external_attr = (0o100755 if name.endswith(".sh") else 0o100644) << 16
            package.writestr(info, data, compress_type=ZIP_DEFLATED)
            expected[name] = hashlib.sha256(data).hexdigest()
    verify(staged, expected, platform)


def build(inputs, target, platform):
    if target.exists() or target.is_symlink() or target.suffix != ".zip":
        raise ValueError("Choose a new ZIP path")
    with tempfile.TemporaryDirectory(dir=target.parent) as scratch:
        staged = Path(scratch) / "portable.zip"
        shutil.copyfile(inputs / BASE[platform], staged)
        assemble(staged, inputs, platform)
        target.hardlink_to(staged)
    return digest(target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=BASE)
    parser.add_argument("--inputs", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args()
    target = args.output_dir / OUTPUT[args.platform]
    print(build(args.inputs, target, args.platform), " " + target.name)
