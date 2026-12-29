"""Run the F2 editor as a standard user under the existing Windows job and log pipes."""
import ctypes as c
from ctypes import wintypes as w
from pathlib import Path
import subprocess
import sys


class Startup(c.Structure):
    _fields_ = [("size", w.DWORD), ("reserved", w.LPWSTR), ("desktop", w.LPWSTR), ("title", w.LPWSTR),
                ("position_size_and_attributes", w.DWORD * 7), ("flags", w.DWORD), ("show", w.WORD),
                ("reserved_size", w.WORD), ("reserved_data", w.LPVOID),
                ("stdin", w.HANDLE), ("stdout", w.HANDLE), ("stderr", w.HANDLE)]


class Process(c.Structure):
    _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]


class Label(c.Structure):
    _fields_ = [("sid", w.LPVOID), ("attributes", w.DWORD)]


def check(success):
    if not success:
        raise c.WinError(c.get_last_error())


def main(args):
    if not args or not Path(args[0]).is_absolute() or Path(args[0]).name != "godot.windows.editor.x86_64.exe":
        raise ValueError("expected the paired F2 editor")
    return run_standard_user(args)


def run_standard_user(args):
    """Launch an already validated command while retaining the Windows job and pipes."""
    import _winapi as win

    api = c.WinDLL("advapi32", use_last_error=True)
    level, token = w.HANDLE(), w.HANDLE()
    # SAFER_SCOPEID_USER, SAFER_LEVELID_NORMALUSER, SAFER_LEVEL_OPEN
    check(api.SaferCreateLevel(2, 0x20000, 1, c.byref(level), None))
    try:
        check(api.SaferComputeTokenFromLevel(level, None, c.byref(token), 0, None))
    finally:
        api.SaferCloseLevel(level)
    try:
        # SAFER strips administrator rights, but a scheduled worker may retain high integrity.
        medium = w.LPVOID()
        check(api.ConvertStringSidToSidW("S-1-16-8192", c.byref(medium)))
        try:
            label = Label(medium, 0x20)  # SE_GROUP_INTEGRITY
            # TokenIntegrityLevel on our private restricted token only.
            check(api.SetTokenInformation(token, 25, c.byref(label), c.sizeof(label) + api.GetLengthSid(medium)))
        finally:
            c.windll.kernel32.LocalFree(medium)
        startup = Startup(size=c.sizeof(Startup), flags=subprocess.STARTF_USESTDHANDLES,
                          stdin=win.GetStdHandle(-10), stdout=win.GetStdHandle(-11), stderr=win.GetStdHandle(-12))
        proc = Process()
        cmd = c.create_unicode_buffer(subprocess.list2cmdline(args))
        check(api.CreateProcessAsUserW(token, args[0], cmd, None, None, True,
                                       subprocess.CREATE_NO_WINDOW, None, None, c.byref(startup), c.byref(proc)))
    finally:
        win.CloseHandle(token.value)
    win.CloseHandle(proc.thread)
    try:
        win.WaitForSingleObject(proc.process, win.INFINITE)
        return win.GetExitCodeProcess(proc.process)
    finally:
        win.CloseHandle(proc.process)


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
