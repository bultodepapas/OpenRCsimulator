"""Inventory tracked simulator code. A line hit is a review lead, never a runtime count."""
from collections import Counter, defaultdict
import hashlib
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[3]
NATIVE = ("research/native-kernel/src/", "research/rc-monster-truck/native/src/")
PATTERNS = {
    "frame hooks": r"^\s*func\s+_process\s*\(",
    "physics hooks": r"^\s*func\s+_physics_process\s*\(",
    "deep duplicate": r"\.duplicate\s*\(\s*true\b",
    "Variant serialization": r"\bvar_to_bytes\s*\(",
    "reflection": r"\.get_property_list\s*\(",
    "synchronous image/data access": r"\.(?:get_image|buffer_get_data|texture_get_data)\s*\(",
    "mesh array access": r"\.surface_get_arrays\s*\(",
    "blocking worker APIs": r"\.(?:wait_for_task_completion|wait_for_group_task_completion|wait_to_finish)\s*\(",
    "shader parameter writes": r"\.set_(?:instance_)?shader_parameter\s*\(",
}
EXT = {".gd", ".gdshader", ".gdshaderinc", ".h", ".hpp", ".cpp", ".c", ".cc", ".cxx", ".glsl"}


def main():
    files = subprocess.check_output(["git", "ls-files", "-z", "--", "app", *NATIVE], cwd=ROOT)
    totals = Counter()
    sizes = Counter()
    counts = defaultdict(Counter)
    digest = hashlib.sha256()
    for name in sorted(files.decode().split("\0")):
        path = ROOT / name
        if not name or path.suffix not in EXT:
            continue
        data = path.read_bytes()
        digest.update(name.encode() + b"\0" + hashlib.sha256(data).digest())
        lines = data.decode("utf-8-sig").splitlines()
        if name.startswith("app/tests/"):
            scope = "app tests"
        elif name.startswith("app/"):
            scope = "app scripts" if path.suffix == ".gd" else "app shader or other source"
        else:
            scope = "aircraft C++" if name.startswith(NATIVE[0]) else "ground C++"
        totals[scope] += 1
        sizes[scope] += len(lines)
        if scope == "app scripts":
            body = "\n".join(line.split("#", 1)[0] for line in lines)
            for metric, regex in PATTERNS.items():
                n = len(re.findall(regex, body, re.MULTILINE))
                if n:
                    counts[metric][name] = n
    print("Path and content SHA-256", digest.hexdigest())
    for scope in sorted(totals):
        print(scope, totals[scope], "files", sizes[scope], "lines")
    for metric in PATTERNS:
        group = counts[metric]
        print(metric, sum(group.values()), "hits in", len(group), "files", group.most_common(3))


if __name__ == "__main__":
    main()
