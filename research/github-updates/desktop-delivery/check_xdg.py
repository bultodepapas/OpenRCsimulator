"""Offline XDG menu experiment. All paths, executables, and data are temporary."""

from hashlib import sha256
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import time

BIN = "openrc-simulator.x86_64"
DESKTOP_ID = "io.github.bultodepapas.openrcsimulator.desktop"


def quoted_executable(exe):
    path = str(exe)
    if not exe.is_absolute() or any(c in path for c in "\n\r\0="):
        raise ValueError("Unsupported target in this experiment")
    escaped = "".join(("\\" + c) if c in '"\\$`' else c for c in path)
    escaped = escaped.replace("\\", "\\\\").replace("%", "%%")
    return '"' + escaped + '"'


def write_entry(entry, exe, via_env):
    prefix = "/usr/bin/env -- " if via_env else ""
    command = prefix + quoted_executable(exe)
    entry.write_text(
        "[Desktop Entry]\nType=Application\nName=OpenRC Simulator\n"
        "Categories=Game;Simulation;\nTerminal=false\n"
        f"Exec={command}\n", encoding="utf-8"
    )
    subprocess.run(["desktop-file-validate", entry], check=True)


def launch(app, marker, expected):
    marker.unlink(missing_ok=True)
    if not app.launch([], None):
        raise RuntimeError("GIO did not launch")
    for _ in range(300):
        if marker.is_file() and marker.read_text() == expected:
            return
        time.sleep(0.01)
    raise RuntimeError(f"Missing or incorrect marker for {expected}")


def new_version(root, slot):
    dest = root / slot
    dest.mkdir()
    exe = dest / BIN
    exe.write_text('#!/bin/sh\nprintf "%s" "' + slot + '" > "$OPENRC_PROBE"\n')
    exe.chmod(0o755)
    # Deliberately simplified. No production receipt or simulation is involved.
    (dest / "fixture.sha256").write_text(sha256(exe.read_bytes()).hexdigest())
    return dest


def select(root, dest):
    if sha256((dest / BIN).read_bytes()).hexdigest() != (dest / "fixture.sha256").read_text():
        raise ValueError("Changed fixture")
    swap = root / "switch"
    swap.symlink_to(dest.name)
    swap.replace(root / "current")


def exercise(label, via_env):
    with TemporaryDirectory(prefix=label + " ") as tmp:
        home = Path(tmp)
        xdg = home / "Player data"
        marker = home / "PROBE"
        os.environ.update(HOME=str(home), XDG_DATA_HOME=str(xdg), OPENRC_PROBE=str(marker))
        from gi.repository import Gio  # Use a fresh process for each XDG root.
        entry = xdg / "applications" / DESKTOP_ID
        entry.parent.mkdir(parents=True)
        root = home / ".local/opt/openrc-simulator"
        root.mkdir(parents=True)
        profile = xdg / "godot/app_userdata/OpenRC Simulator/settings.cfg"
        profile.parent.mkdir(parents=True)
        profile.write_bytes(b"unchanged calibration sentinel")
        portable = home / "Downloads/Portable/keep"
        portable.parent.mkdir(parents=True)
        portable.write_text("original")
        a, b = new_version(root, "a"), new_version(root, "b")
        select(root, a)
        write_entry(entry, root / "current" / BIN, via_env)
        try:
            app = Gio.DesktopAppInfo.new(DESKTOP_ID)
        except TypeError as exc:
            if "%" in label and not via_env and "NULL" in str(exc):
                print(f"OBSERVED {label!r} direct Exec passed validation, GIO returned NULL")
                return
            raise
        if app is None:
            raise RuntimeError("Desktop entry missing")
        if Path(app.get_filename()) != entry:
            raise RuntimeError("Refusing to launch an entry outside the temporary fixture")
        launch(app, marker, "a")
        select(root, b)
        launch(app, marker, "b")
        select(root, a)
        launch(app, marker, "a")
        (b / BIN).write_text("bad")
        try:
            select(root, b)
        except ValueError:
            pass
        else:
            raise RuntimeError("Changed version accepted")
        launch(app, marker, "a")
        entry.unlink()
        (root / "current").unlink()
        for dest in (a, b):
            (dest / BIN).unlink()
            (dest / "fixture.sha256").unlink()
            dest.rmdir()
        root.rmdir()
        if entry.exists() or portable.read_text() != "original" or profile.read_bytes() != b"unchanged calibration sentinel":
            raise RuntimeError("Removal damaged a sentinel")
        strategy = "env" if via_env else "direct"
        print(f"PASS {label!r} {strategy} | validate, A/B/A, reject changed B, launch A, remove and preserve")


if __name__ == "__main__":
    if len(sys.argv) == 3:
        exercise(sys.argv[1], sys.argv[2] == "env")
    else:
        for name in ["OpenRC – José", 'Name "It"$', "台灣飛行員", "100% complete"]:
            subprocess.run([sys.executable, __file__, name, "direct"], check=True)
        for name in ["100% complete", "Test%f"]:
            subprocess.run([sys.executable, __file__, name, "env"], check=True)
