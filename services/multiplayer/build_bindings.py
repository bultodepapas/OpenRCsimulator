"""Build only the pinned godot-cpp archive for the optional source trial."""
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("locked", ROOT / "research/native-slipstream/build.py")
locked = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(locked)
locked.LOCK_PATH = ROOT / "research/native-kernel/toolchain-lock.json"
locked.TOOL_ROOT = ROOT / "tmp/mp-bindings"


def main():
    platform = locked.host_platform_name()
    arch = locked.host_arch_name()
    if (platform, arch) not in (("linux", "x86_64"), ("macos", "arm64")):
        raise SystemExit("The Club source trial requires Linux x86-64 or macOS arm64.")
    lock = locked.load_lock()
    scons = locked.ensure_scons(lock)
    cpp = locked.ensure_godot_cpp(lock)
    profile = lock["godot_cpp"]["build_profile"]
    content = json.dumps(profile["content"], sort_keys=True, separators=(",", ":")) + "\n"
    if hashlib.sha256(content.encode()).hexdigest() != profile["sha256"]:
        raise SystemExit("Invalid binding profile")
    path = locked.TOOL_ROOT / "profile.json"
    path.write_text(content, encoding="utf-8")
    options = [f"platform={platform}", f"arch={arch}", "target=template_release", "precision=single",
               "lto=none", f"build_profile={path}", f"api_version={lock['godot']['extension_api']}"]
    if platform == "macos":
        sdk = subprocess.check_output(["xcrun", "--show-sdk-path"], text=True).strip()
        # Apple command line tools need the explicit SDK libc++ headers.
        # Install the flags before the binding build chooses its objects.
        wrapper = locked.TOOL_ROOT / "SConstruct"
        wrapper.write_text(
            'env = Environment(tools=["default"], PLATFORM="")\n'
            f'env.Append(CCFLAGS=["-isysroot", {sdk!r}, "-isystem", "{sdk}/usr/include/c++/v1"])\n'
            'SConscript("godot-cpp/SConstruct", exports={"env": env})\n', encoding="utf-8")
        options.extend(["-f", str(wrapper)])
    subprocess.run([*scons, "-C", str(locked.TOOL_ROOT if platform == "macos" else cpp), "-j2", *options], check=True)
    archive = cpp / "bin" / f"libgodot-cpp.{platform}.template_release.{arch}.a"
    if not archive.is_file():
        raise SystemExit("Missing binding archive")
    print(archive, hashlib.sha256(archive.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
