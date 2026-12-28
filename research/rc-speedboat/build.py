"""Build the optional Sprint hull with an already built OpenRC godot-cpp checkout."""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bindings", type=Path, default=ROOT/".tools/native-ground-vehicle/godot-cpp")
    args = parser.parse_args()
    target, suffix = {"Linux": ("linux", "so"), "Darwin": ("macos", "dylib"),
                      "Windows": ("windows", "dll")}[platform.system()]
    arch = {"amd64": "x86_64", "aarch64": "arm64"}.get(platform.machine().lower(), platform.machine().lower())
    base = args.bindings.resolve()
    libs = list((base/"bin").glob(f"*godot-cpp.{target}.template_release.{arch}.*"))
    if target == "macos" and not libs:
        libs = list((base/"bin").glob("*godot-cpp.macos.template_release.universal.a"))
    if len(libs) != 1:
        parser.error(f"expected one matching godot-cpp archive in {base/'bin'}")
    dest = ROOT/"app/native/boat"
    dest.mkdir(parents=True, exist_ok=True)
    library = dest/f"openrc_boat.{arch}.{suffix}"
    staged = library.with_name("stage-" + library.name)
    includes = [base/d for d in ["include", "gen/include", "gdextension"]]
    if target == "windows":
        command = ["cl", "/std:c++17", "/fp:strict", "/EHsc", "/MD", "/O2", "/LD",
                   *[f"/I{d}" for d in includes], str(HERE/"boat.cpp"), str(libs[0]), f"/Fe:{staged}"]
    else:
        command = ["c++", "-std=c++17", "-O2", "-ffp-contract=off", "-fPIC", "-fvisibility=hidden",
                   "-shared", *[f"-I{d}" for d in includes], str(HERE/"boat.cpp"), str(libs[0]), "-o", str(staged)]
    subprocess.run(command, check=True, cwd=dest)
    staged.replace(library)
    shutil.copyfile(base/"LICENSE.md", dest/"LICENSE.godot-cpp.md")
    (dest/"boat.gdextension").write_text(
        '[configuration]\nentry_symbol = "openrc_boat_init"\ncompatibility_minimum = "4.7"\n\n'
        f'[libraries]\n{target}.{arch} = "res://native/boat/{library.name}"\n')
    paths = [HERE/"boat.cpp", HERE/"build.py", ROOT/"app/physics/boat/model.gd", ROOT/"app/physics/boat/impact.gd",
             ROOT/"app/data/boats/sport_460.gd", dest/"boat.gdextension", library]
    receipt = {p.relative_to(ROOT).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}
    (dest/"source.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(library)


if __name__ == "__main__":
    main()
