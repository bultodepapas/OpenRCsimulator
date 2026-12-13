#!/usr/bin/env python3
"""SC-FIREFLY-RT: the lane's firefly module (patch 0020) carries a copy of the native kernel's population model.

Exit 0 when the copy inside patches/0020-openrc-fireflies-module.patch equals
research/native-kernel/src/ambient_fireflies.hpp byte for byte; otherwise print the first difference and exit 1.
Regenerate the patch (copy the header into modules/openrc_fireflies/) after any change to the model.
"""
from __future__ import annotations

import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PATCH = HERE / "patches" / "0020-openrc-fireflies-module.patch"
SOURCE = ROOT / "research" / "native-kernel" / "src" / "ambient_fireflies.hpp"
TARGET = "+++ b/modules/openrc_fireflies/ambient_fireflies.hpp"


def embedded(patch: str) -> str:
    lines = patch.splitlines()
    start = lines.index(TARGET) + 2  # skip the hunk header
    out = []
    for line in lines[start:]:
        if line.startswith("diff --git "):
            break
        if line.startswith("\\ No newline"):
            continue
        out.append(line[1:])
    return "\n".join(out) + "\n"


def main() -> int:
    copy = embedded(PATCH.read_text(encoding="utf-8"))
    source = SOURCE.read_text(encoding="utf-8")
    if copy == source:
        print("firefly header: patch 0020 matches the native kernel source")
        return 0
    for number, (a, b) in enumerate(zip(copy.splitlines(), source.splitlines()), start=1):
        if a != b:
            print(f"firefly header differs at line {number}:\n patch: {a}\n source: {b}")
            break
    else:
        print("firefly header differs in length")
    return 1


if __name__ == "__main__":
    sys.exit(main())
