"""Run the installed lab with a clean working directory and no loose shader files."""
from hashlib import sha256
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

from flight import require
from aftermath import STEP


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


def check_launch(producer, host, model, device, empty, env):
    # A late consumer must be able to install the full roster from a
    # single update, using only files inside the moved package.
    script = "C"+STEP+"H\n"*801+"V\n"*84
    endpoint = subprocess.run([producer,"--runway","--breakup","--incidents","--replay-view"],
                              input=script,capture_output=True,text=True,timeout=10,check=True,
                              cwd=empty,env=env).stdout.splitlines()
    require(endpoint[-1].startswith("STIKV4 1 1 1 802 801 s42 "), "missing late release")
    if device=="metal":
        env = dict(env,MTL_DEBUG_LAYER="1")

    def launch():
        return subprocess.run([host,model,"flight"],input=endpoint[0]+"\n"+endpoint[-1]+"\n",
                              cwd=empty,env=env,timeout=20,text=True,
                              stdout=subprocess.PIPE,stderr=subprocess.STDOUT)

    run = launch()
    validation = "Metal API Validation Enabled" if device=="metal" else "Khronos validation active with synchronization"
    require(run.returncode==0 and validation in run.stdout and "PASS 2 submissions" in run.stdout and
            "released=262142 visual_frame=42" in run.stdout, run.stdout)
    # This is a disposable install. Damage only an inventory byte.
    layout = model.with_suffix(".wreck")
    data = bytearray(layout.read_bytes())
    data[8+32+6*32+4] ^= 1
    layout.write_bytes(data)
    bad = launch()
    require(bad.returncode!=0 and "unreviewed Stik wreck" in bad.stdout, "invalid layout accepted or wrong diagnostic")


def main():
    cmake, build, config, device, builtin = sys.argv[1:]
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
        for file in (model,model.with_suffix(".wreck")):
            print(file.name, sha256(file.read_bytes()).hexdigest())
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
        if builtin=="1":
            check_launch(producer, host, model, device, empty, env)


if __name__ == "__main__":
    main()
