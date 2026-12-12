"""Send one X11 Tab press and record its wall-clock send time for the Godot observer."""

import ctypes
import sys
import time
from pathlib import Path


def send_tab(timestamp_file: Path, delay_ms: int) -> None:
    x11 = ctypes.CDLL("libX11.so.6")
    xtest = ctypes.CDLL("libXtst.so.6")
    display_type = ctypes.c_void_p
    x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x11.XOpenDisplay.restype = display_type
    x11.XCloseDisplay.argtypes = [display_type]
    x11.XKeysymToKeycode.argtypes = [display_type, ctypes.c_ulong]
    x11.XKeysymToKeycode.restype = ctypes.c_ubyte
    x11.XSync.argtypes = [display_type, ctypes.c_int]
    xtest.XTestFakeKeyEvent.argtypes = [
        display_type, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong
    ]

    display = x11.XOpenDisplay(None)
    if not display:
        raise RuntimeError("Cannot open the measurement display")
    try:
        tab = x11.XKeysymToKeycode(display, 0xFF09)
        if not tab:
            raise RuntimeError("Tab is absent from the active X11 keymap")
        time.sleep(delay_ms / 1000)
        sent = time.time_ns()
        if not xtest.XTestFakeKeyEvent(display, tab, 1, 0):
            raise RuntimeError("XTest rejected the Tab press")
        x11.XSync(display, 0)
        time.sleep(0.027)
        if not xtest.XTestFakeKeyEvent(display, tab, 0, 0):
            raise RuntimeError("XTest rejected the Tab release")
        x11.XSync(display, 0)
        timestamp_file.write_text(str(sent / 1e9), encoding="ascii")
    finally:
        x11.XCloseDisplay(display)


if __name__ == "__main__":
    send_tab(Path(sys.argv[1]), int(sys.argv[2]))
