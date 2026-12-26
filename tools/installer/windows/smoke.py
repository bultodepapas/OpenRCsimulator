"""Exercise the actual unsigned Setup on a disposable Windows Actions runner."""
import argparse
import os
from pathlib import Path
import subprocess
import time
import winreg

import payload
from tools.release import manifest
from tools.release.manifest import require

UNINSTALL = r"Software\Microsoft\Windows\CurrentVersion\Uninstall\OpenRC.Simulator.Windows.x64_is1"
KERNEL = manifest.WINDOWS_KERNEL
MARKER = b"OpenRC installer smoke sentinel"


def registered():
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, UNINSTALL) as key:
            return Path(winreg.QueryValueEx(key, "InstallLocation")[0])
    except FileNotFoundError:
        return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("install", "remove"))
    parser.add_argument("archive", type=Path)
    parser.add_argument("installer", type=Path)
    parser.add_argument("work", type=Path)
    args = parser.parse_args()
    require(os.environ.get("OPENRC_RUNNER") == "github-hosted", "requires an isolated hosted runner")
    work = args.work.resolve()
    root = work / "Instalación de prueba" / "OpenRC Simulator"
    game = root / "game"
    profile = Path(os.environ["APPDATA"]) / "Godot/app_userdata/OpenRC Simulator/installer-test.txt"
    shortcut = Path(os.environ["APPDATA"]) / "Microsoft/Windows/Start Menu/Programs/OpenRC Simulator.lnk"
    setup, = args.installer.glob("*-setup.exe")
    digest = work / "setup.sha256"

    def run(executable, label, *options, reject=False):
        log = work / f"{label}.log"
        result = subprocess.run([executable.resolve(), "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART",
                                 f"/LOG={log}", *options], timeout=900)
        text = log.read_text(encoding="utf-8-sig", errors="replace")
        require("Exception message:" not in text, f"{label} raised a script error")
        if reject:
            require(result.returncode != 0 and "PrepareToInstall failed" in text, f"{label} should refuse")
        else:
            require(result.returncode == 0, f"{label} failed with {result.returncode}")

    def check():
        require(registered() == root and shortcut.is_file(), "missing registration or Start menu link")
        require(not (root / "incoming").exists() and not (root / "previous").exists(), "unfinished replacement")
        require(profile.read_bytes() == MARKER, "profile changed")
        payload.verify(args.archive, game)

    if args.action == "install":
        require(not registered() and not shortcut.exists() and not root.exists(), "needs clean install state")
        work.mkdir(parents=True)
        digest.write_text(manifest.file_info(setup)["sha256"], encoding="ascii")
        profile.parent.mkdir(parents=True, exist_ok=True)
        with profile.open("xb") as stream:
            stream.write(MARKER)
        foreign = work / "portable"
        foreign.mkdir()
        sentinel = foreign / manifest.WINDOWS_EXECUTABLE
        sentinel.write_bytes(MARKER)
        run(setup, "reject-foreign", f"/DIR={foreign}", reject=True)
        require(sentinel.read_bytes() == MARKER and not registered(), "portable copy touched")
        run(setup, "install", f"/DIR={root}", "/LANG=spanish")
        check()
        (game / KERNEL).unlink()
        (game / "pilot.txt").write_bytes(MARKER)
        run(setup, "repair", "/LANG=english")
        check()
        require((root / "previous-saved-1/pilot.txt").read_bytes() == MARKER, "foreign file lost on repair")
        (work / "executable.txt").write_text(str(game / manifest.WINDOWS_EXECUTABLE), encoding="utf-8")
    else:
        check()
        (game / "pilot.txt").write_bytes(MARKER)
        uninstaller, = root.glob("unins*.exe")
        run(uninstaller, "remove")
        for _ in range(60):
            if not uninstaller.exists():
                break
            time.sleep(0.5)
        require(not registered() and not shortcut.exists() and not uninstaller.exists(), "uninstall incomplete")
        require(not any((game / name).exists() for name in payload.FILES), "game left installed")
        require((game / "pilot.txt").read_bytes() == profile.read_bytes() == MARKER, "player data lost")
        require(digest.read_text(encoding="ascii") == manifest.file_info(setup)["sha256"], "Setup changed")


if __name__ == "__main__":
    main()
