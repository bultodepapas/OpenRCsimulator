"""Startup focus for the queue's private Windows simulator, never for a pilot launch."""

import ctypes
from ctypes import wintypes
from pathlib import Path
import re
import secrets
import sys

from tools.debug import debugctl


WINDOW_HOLD = "Return to the OpenRC window"


def bridge_env(profile: Path, port: int) -> dict:
    return dict(OPENRC_DEBUG_BRIDGE=str(port), OPENRC_DEBUG_TOKEN=secrets.token_hex(32),
                OPENRC_DEBUG_LOG=str(profile / "bridge.jsonl"), OPENRC_DEBUG_OUT=str(profile))


def listener_pattern(port: int) -> str:
    return rf"debug bridge: listening on 127\.0\.0\.1:{port} \(pid (\d+)\)"


def owner(call, listener, profile: Path) -> int:
    ping = call("ping")
    if ping["pid"] != int(listener[1]) or Path(ping["out_dir"]) != profile:
        raise RuntimeError("Unexpected debug bridge owner")
    return ping["pid"]


def _desktop():
    user = ctypes.WinDLL("user32")
    user.GetForegroundWindow.restype = wintypes.HWND
    user.GetWindowThreadProcessId.argtypes = (wintypes.HWND, ctypes.POINTER(wintypes.DWORD))
    user.GetClassNameW.argtypes = (wintypes.HWND, wintypes.LPWSTR, ctypes.c_int)
    user.IsWindowVisible.argtypes = user.IsIconic.argtypes = user.SetForegroundWindow.argtypes = (wintypes.HWND,)
    return user


def _owned(user, window, pid, expected_class):
    process = wintypes.DWORD()
    if (not window or not user.GetWindowThreadProcessId(window, ctypes.byref(process))
            or process.value != pid):
        return False
    name = ctypes.create_unicode_buffer(64)
    return bool(user.GetClassNameW(window, name, len(name))) and name.value == expected_class


def request_focus(pid: int, call) -> str:
    # v1.7.1 activates its preview on a separate thread. Never queue activation
    # through the bridge: the window in front can change during a game frame.
    if sys.platform != "win32":
        return "no Windows desktop"
    user = _desktop()
    preview = user.GetForegroundWindow()
    if not _owned(user, preview, pid, "OpenXR Simulator"):
        return "no owned preview in front"
    # DisplayServer.WINDOW_HANDLE = 1, MAIN_WINDOW_ID = 0 in the pinned editor.
    game, held = call("eval", expr="[DisplayServer.window_get_native_handle(1, 0), "
                      "not app._vr_pilot._ready_reported and app.flight.session.sim.paused "
                      "and app.flight.session.sim.tick == 0]")
    if held is not True:
        return "startup hold ended"
    if (type(game) is not int or not _owned(user, game, pid, "Engine")
            or not user.IsWindowVisible(game) or user.IsIconic(game)):
        return "game window unavailable"
    if not _owned(user, preview, pid, "OpenXR Simulator") or user.GetForegroundWindow() != preview:
        return "foreground changed"
    if not user.SetForegroundWindow(game):
        return "Windows declined the preview handoff"
    return "requested game focus from owned simulator preview"


def source_focus(text: str, profile: Path, port: int) -> str:
    # Never offer the token to a listener absent from our own game log.
    listener = re.search(listener_pattern(port), text)
    if not listener:
        return "no game listener in startup log"

    def call(command, **args):
        return debugctl.result_of(command, args, timeout=15, to_port=port)

    return request_focus(owner(call, listener, profile), call)
