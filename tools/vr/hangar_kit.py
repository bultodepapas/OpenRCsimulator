"""Package the X-PERC-9.5b menu add-on. No executable or runtime is redistributed."""

import argparse
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED


HERE = Path(__file__).resolve().parent
APP = HERE.parents[1] / "app"
FILES = ("vr_hangar.gd", "vr_hangar.tscn", "vr_hangar_actions.tres")
FLAGS = "--xr-mode on --rendering-method mobile --rendering-driver vulkan"


def loose_files(windows: bool) -> str:
    return " ".join(("app_state\\" if windows else "app_state/") + name for name in FILES)


def launcher(simulated: bool, *, embedded=False) -> bytes:
    """Keep the pilot launchers' non-elevation, profile and runtime checks."""
    path = HERE / ("windows_demo.cmd" if simulated else "pilot/VR Setup.cmd")
    text = path.read_text(encoding="utf-8")

    def replace(old, new):
        nonlocal text
        if text.count(old) != 1:
            raise ValueError(f"Review the updated launcher {path.name} at {old}")
        text = text.replace(old, new)

    if simulated:
        replace('set "OPENRC_SCENERY=off"', 'set "OPENRC_SCENERY="')
        replace('wheel to lean', 'Shift-wheel to lean')
        replace('"%GAME%" --audio-driver Dummy', f'"%GAME%" {FLAGS} --audio-driver Dummy')
        replace("echo Press Enter to fly and Esc to pause.", "echo Select a model and landscape, then press Fly.")
    else:
        replace('if not exist "%~dp0Experimental VR.cmd" exit /b 1\n', '')
        replace('if /i "%~1"=="headset" if not exist "%BRIDGE%"', 'if not exist "%BRIDGE%"')
        start = text.index('if /i "%~1"=="headset" goto headset')
        text = text[:start] + text[text.index(":headset\n", start):]
        replace('"%GAME%" --log-file', f'"%GAME%" {FLAGS} --log-file')
        replace('pilot-%RUN%.log', 'hangar-%RUN%.log')
    replace("setlocal EnableExtensions DisableDelayedExpansion", r"""setlocal EnableExtensions DisableDelayedExpansion
for %%F in (override.cfg @LOOSE@) do (
    if not exist "%~dp0%%F" goto missing
)
set "OPENRC_VR_HANGAR=1"
echo Highly experimental. Headset behavior is unverified.
echo F12 switches view. Ctrl+End recalls the screen.""")
    replace("@LOOSE@", "" if embedded else loose_files(True))
    return text.replace("\n", "\r\n").encode("ascii")


def contents() -> dict[str, bytes]:
    entries = {"app_state/" + name: (APP / "app_state" / name).read_bytes() for name in FILES}
    for name in ("override.cfg", "openrc-vr-hangar.sh", "README-Hangar.txt"):
        entries[name] = (HERE / "hangar" / name).read_bytes()
    # The pinned engine leaks interaction profile RIDs at shutdown.
    # Only opt-in tests replace the default Pilot action map.
    entries["controllers/override.cfg"] = entries["override.cfg"] + (
        b'\n[xr]\nopenxr/default_action_map="res://app_state/vr_hangar_actions.tres"\n')
    entries["VR Hangar.cmd"] = launcher(False)
    entries["Simulated Hangar.cmd"] = launcher(True)
    return entries


def build(target: Path) -> str:
    if target.suffix != ".zip":
        raise ValueError("Choose a new .zip file")
    entries = contents()
    with ZipFile(target, "x") as archive:
        for name, data in sorted(entries.items()):
            info = ZipInfo(name)
            info.create_system = 3
            info.external_attr = (0o100755 if name.endswith(".sh") else 0o100644) << 16
            archive.writestr(info, data, compress_type=ZIP_DEFLATED)
    with ZipFile(target) as archive:
        if any(archive.read(name) != data for name, data in entries.items()):
            raise ValueError("Damaged Hangar add-on")
    return sha256(target.read_bytes()).hexdigest()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", type=Path)
    output = parser.parse_args().target
    print(build(output), " " + output.name)
