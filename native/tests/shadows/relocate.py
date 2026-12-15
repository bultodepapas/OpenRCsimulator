"""Run the installed lab with a clean working directory and no loose shader files."""
from hashlib import sha256
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

from flight import require


def dependencies(binary):
    if sys.platform == "darwin":
        lines = subprocess.check_output(["otool", "-L", binary], text=True).splitlines()[1:]
        names = [line.strip().split(" (")[0] for line in lines]
        require(names and all(name.startswith(("/usr/lib/", "/System/Library/Frameworks/")) for name in names),
                f"unexpected dependency: {names}")
    else:
        lines = subprocess.check_output(["ldd", binary], text=True).splitlines()
        names = [line.strip().split()[0] for line in lines]
        require(names and not any("not found" in line for line in lines), "unresolved dependency")
    require(not any("godot" in name.lower() or "openrc" in name.lower() for name in names),
            f"engine dependency: {names}")
    print(binary.name, sha256(binary.read_bytes()).hexdigest(), *names)


def main():
    cmake, build, config, device = sys.argv[1:]
    with TemporaryDirectory() as scratch:
        root = Path(scratch)
        prefix = root / "stage"
        package = root / "moved lab"
        subprocess.run([cmake, "--install", build, "--config", config, "--component", "lab",
                        "--prefix", prefix], check=True)
        prefix.rename(package)
        host = package / "bin/shadow_lab"
        producer = package / "bin/stik_stream"
        model = package / "share/openrc/stik.asset"
        files = set()
        for path in package.rglob("*"):
            require(not path.is_symlink(), f"unexpected link {path}")
            if not path.is_dir():
                files.add(path)
        require(files == {host, producer, model, model.with_suffix(".wreck")}, f"unexpected installed files {files}")
        for binary in (host, producer):
            dependencies(binary)
        print(model.name, sha256(model.read_bytes()).hexdigest())
        empty = root / "empty"
        empty.mkdir()
        home = root / "home"
        home.mkdir()
        env = os.environ.copy()
        if "XAUTHORITY" not in env and sys.platform == "linux":
            env["XAUTHORITY"] = str(Path.home() / ".Xauthority")
        env.update(HOME=str(home), XDG_CACHE_HOME=str(home / ".cache"),
                   XDG_CONFIG_HOME=str(home / ".config"), XDG_DATA_HOME=str(home / ".local/share"))
        subprocess.run([sys.executable, "-B", Path(__file__).with_name("flight.py").resolve(),
                        producer, host, model, device], cwd=empty, env=env, check=True, timeout=75)


if __name__ == "__main__":
    main()
