"""Linux-only experiment with disposable trees. No production update code.

Abrupt child exits model process interruption. No reboot, storage fault, concurrent
writer, real account data, installed application or production signature is used.
"""
from __future__ import annotations

import ctypes
import hashlib
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

CUTS = ("prepared", "before-switch", "after-switch", "before-ack", "after-ack")
INTERRUPTED = 73
RENAME_EXCHANGE = 2


def require(ok: bool, reason: str) -> None:
    if not ok:
        raise RuntimeError(reason)


def flush_directory(folder: Path) -> None:
    fd = os.open(folder, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def put(path: Path, data: bytes) -> None:
    with path.open("xb") as out:
        out.write(data)
        out.flush()
        os.fsync(out.fileno())


def contents(version: str) -> dict[str, bytes]:
    # The map is the entire fixture. It does not emulate Godot's admission checks.
    files = {name: f"{name}@{version}".encode() for name in ("game", "kernel", "legal")}
    files["receipt"] = hashlib.sha256(b"".join(files.values())).digest()
    return files


def identify(folder: Path) -> str:
    observed = {p.name: p.read_bytes() for p in folder.iterdir()}
    for version in ("A", "B"):
        if observed == contents(version):
            return version
    raise RuntimeError("Observed partial, changed or mixed generation")


def initialize(root: Path, method: str) -> None:
    for version in ("A", "B"):
        name = version if method == "pointer" else {"A": "current", "B": "candidate"}[version]
        folder = root / name
        folder.mkdir()
        for member, data in contents(version).items():
            put(folder / member, data)
        flush_directory(folder)
        require(identify(folder) == version, "Invalid fixture")
    if method == "pointer":
        (root / "current").symlink_to("A")
    put(root / "player-data", b"settings retained")
    flush_directory(root)


def exchange(root: Path) -> None:
    rename = ctypes.CDLL(None, use_errno=True).renameat2
    rename.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint)
    rename.restype = ctypes.c_int
    fd = os.open(root, os.O_RDONLY | os.O_DIRECTORY)
    try:
        if rename(fd, b"current", fd, b"candidate", RENAME_EXCHANGE):
            err = ctypes.get_errno()
            raise OSError(err, os.strerror(err))
    finally:
        os.close(fd)


def switch(root: Path, method: str, version: str) -> None:
    if method == "pointer":
        require(identify(root / version) == version, "Invalid target")
        temporary = root / ("select-" + version)
        temporary.symlink_to(version)
        temporary.replace(root / "current")
    else:
        require(identify(root / "candidate") == version, "Wrong exchange direction")
        exchange(root)


def update(root: Path, method: str, cut: str) -> None:
    def stop(at: str) -> None:
        if cut == at:
            os._exit(INTERRUPTED)

    put(root / "prepared", b"A to B")
    flush_directory(root)
    stop("prepared")
    require(identify(root / "current") == "A", "Wrong active build")
    stop("before-switch")
    switch(root, method, "B")
    stop("after-switch")
    flush_directory(root)
    require(identify(root / "current") == "B", "Wrong candidate")
    stop("before-ack")
    # Synthetic success marker only. Real acceptance requires a live, bound Home acknowledgement.
    put(root / "ack", b"fixture B")
    flush_directory(root)
    stop("after-ack")
    raise RuntimeError("No interruption triggered")


def run_child(root: Path, method: str, cut: str) -> None:
    pid = os.fork()
    if pid == 0:
        try:
            if method == "two-renames":
                (root / "current").rename(root / "previous")
                os._exit(INTERRUPTED)
            update(root, method, cut)
        except BaseException:
            import traceback
            traceback.print_exc()
            os._exit(1)
    _, status = os.waitpid(pid, 0)
    require(os.waitstatus_to_exitcode(status) == INTERRUPTED, "Setup failed or missing cut")


def probe(method: str, cut: str) -> None:
    with TemporaryDirectory(prefix="OpenRC cutover – ") as tmp:
        root = Path(tmp)
        initialize(root, method)
        run_child(root, method, cut)
        if method == "two-renames":
            require(not (root / "current").exists(), "Expected a missing launch target")
            require(identify(root / "previous") == "A" and identify(root / "candidate") == "B",
                    "Control generations changed")
            print("CONTROL two renames interrupted between moves | current missing, A and B intact")
            return
        observed = identify(root / "current")
        expected = "A" if cut in ("prepared", "before-switch") else "B"
        require(observed == expected, "Unexpected visible version")
        # The child has exited. Simulate independent recovery, including a repeated call.
        require((root / "prepared").read_bytes() == b"A to B", "Unknown transaction")
        acknowledged = (root / "ack").exists() and (root / "ack").read_bytes() == b"fixture B"
        desired = "B" if acknowledged else "A"
        require(desired == ("B" if cut == "after-ack" else "A"), "Wrong acknowledgement")
        for _ in range(2):
            if identify(root / "current") != desired:
                switch(root, method, desired)
                flush_directory(root)
            require(identify(root / "current") == desired, "Recovery failed")
            slots = ("A", "B") if method == "pointer" else ("current", "candidate")
            require({identify(root / name) for name in slots} == {"A", "B"}, "Lost generation")
            require((root / "player-data").read_bytes() == b"settings retained", "Changed profile")
        print(f"PASS {method} {cut} | current {observed}, recovered twice to {desired}")


if __name__ == "__main__":
    if not sys.platform.startswith("linux"):
        raise SystemExit("Requires Linux, libc renameat2 and exchange-capable local storage")
    if os.environ.get("TMPDIR"):
        from tempfile import gettempdir
        require(Path(gettempdir()).samefile(os.environ["TMPDIR"]), "Temporary volume fallback")
    probe("two-renames", "between")
    for strategy in ("pointer", "exchange"):
        for point in CUTS:
            probe(strategy, point)
