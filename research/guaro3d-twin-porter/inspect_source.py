#!/usr/bin/env python3
"""Inspect an OBJ without modifying it or inferring units or flight properties.

Example: python inspect_source.py --source "PC-6 Twin Porter 1 48.obj" --out report.json
The default pins the supplied source. Use --fixture only for synthetic test files.
"""

import argparse
import hashlib
import json
import math
from pathlib import Path
import shlex


SOURCE_SHA256 = "d4834593e89a067e459ec12b512456618d99a2aa576e61f5214853ed564b5135"


def _library_candidates(directory, name):
    yield directory / name
    if "\\" in name:
        yield directory / name.replace("\\", "/")


def _library_exists(directory, name):
    return any(path.is_file() for path in _library_candidates(directory, name))


def _libraries(value, directory):
    """Allow the source's unquoted spaced filename and conventional MTL lists."""
    lexer = shlex.shlex(value, posix=True)
    lexer.whitespace_split = True
    lexer.escape = ""
    tokens = list(lexer)
    if len(tokens) <= 1:
        return tokens
    if _library_exists(directory, value):
        return [value]
    names, pending = [], []
    for token in tokens:
        pending.append(token)
        if token.lower().endswith(".mtl"):
            names.append(" ".join(pending))
            pending = []
    return names if names and not pending else tokens


def _check_face(token, counts, line_number):
    fields = token.split("/")
    if (len(fields) > 3 or not fields[0] or
            (len(fields) == 2 and not fields[1]) or
            (len(fields) == 3 and not fields[2])):
        raise ValueError(f"line {line_number}: invalid face element {token!r}")
    for index, key in enumerate(("vertices", "uvs", "normals")[:len(fields)]):
        if index == 1 and len(fields) == 3 and not fields[index]:
            continue
        text = fields[index]
        digits = text[1:] if text[:1] in ("+", "-") else text
        if not digits.isascii() or not digits.isdecimal():
            raise ValueError(f"line {line_number}: invalid {key} index {fields[index]!r}")
        try:
            value = int(fields[index])
        except ValueError as exc:
            raise ValueError(f"line {line_number}: invalid {key} index {fields[index]!r}") from exc
        if value == 0 or not -counts[key] <= value <= counts[key]:
            raise ValueError(f"line {line_number}: {key} index {value} out of range")


def inspect_source(path, expected_sha256=SOURCE_SHA256):
    """Return a compact OBJ census; None explicitly disables the source hash pin."""
    source = Path(path)
    digest = hashlib.sha256()
    size = 0
    counts = {key: 0 for key in ("vertices", "normals", "uvs", "faces", "triangles")}
    lower, upper = [math.inf] * 3, [-math.inf] * 3
    groups = {}
    current_groups = ("default",)
    material = None
    libraries = []

    with source.open("rb") as stream:
        for line_number, raw in enumerate(stream, 1):
            digest.update(raw)
            size += len(raw)
            line = raw.decode("utf-8").split("#", 1)[0].strip()
            if not line:
                continue
            parts = line.split()
            kind = parts[0]
            if kind == "v":
                if len(parts) < 4:
                    raise ValueError(f"line {line_number}: vertex needs three coordinates")
                try:
                    values = [float(value) for value in parts[1:]]
                except ValueError as exc:
                    raise ValueError(f"line {line_number}: invalid vertex coordinate") from exc
                if not all(math.isfinite(value) for value in values):
                    raise ValueError(f"line {line_number}: nonfinite vertex coordinate")
                counts["vertices"] += 1
                for axis, value in enumerate(values[:3]):
                    lower[axis] = min(lower[axis], value)
                    upper[axis] = max(upper[axis], value)
            elif kind == "vn":
                counts["normals"] += 1
            elif kind == "vt":
                counts["uvs"] += 1
            elif kind == "g":
                current_groups = tuple(dict.fromkeys(parts[1:])) or ("default",)
                for name in current_groups:
                    groups.setdefault(name, {"faces": 0, "triangles": 0,
                                             "unassigned_faces": 0, "material_faces": {}})
            elif kind == "usemtl":
                if len(parts) < 2:
                    raise ValueError(f"line {line_number}: empty material name")
                material = line.split(maxsplit=1)[1]
            elif kind == "mtllib":
                if len(parts) < 2:
                    raise ValueError(f"line {line_number}: empty material library")
                for name in _libraries(line.split(maxsplit=1)[1], source.parent):
                    if name not in libraries:
                        libraries.append(name)
            elif kind == "f":
                if len(parts) < 4:
                    raise ValueError(f"line {line_number}: face needs at least three vertices")
                for token in parts[1:]:
                    _check_face(token, counts, line_number)
                triangles = len(parts) - 3
                counts["faces"] += 1
                counts["triangles"] += triangles
                for name in current_groups:
                    group = groups.setdefault(name, {"faces": 0, "triangles": 0,
                                                     "unassigned_faces": 0, "material_faces": {}})
                    group["faces"] += 1
                    group["triangles"] += triangles
                    if material is None:
                        group["unassigned_faces"] += 1
                    else:
                        material_faces = group["material_faces"]
                        material_faces[material] = material_faces.get(material, 0) + 1

    actual_sha256 = digest.hexdigest()
    if expected_sha256 is not None and actual_sha256 != expected_sha256.lower():
        raise ValueError(f"source SHA-256 mismatch: {actual_sha256}")
    counts["groups"] = len(groups)
    return {
        "source": {"filename": source.name, "bytes": size, "sha256": actual_sha256},
        "coordinate_units": "unknown",
        "bounds": {"min": lower, "max": upper} if counts["vertices"] else None,
        "counts": counts,
        "groups": [{"name": name, **data} for name, data in groups.items()],
        "material_libraries": [{"name": name, "present": _library_exists(source.parent, name)}
                               for name in libraries],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True, help="new JSON report; never overwritten")
    parser.add_argument("--fixture", action="store_true", help="disable the source pin for a synthetic fixture")
    args = parser.parse_args()
    try:
        if args.out.exists():
            raise FileExistsError(f"output already exists: {args.out}")
        report = inspect_source(args.source, expected_sha256=None if args.fixture else SOURCE_SHA256)
        with args.out.open("x", encoding="utf-8", newline="\n") as output:
            json.dump(report, output, indent=2, allow_nan=False)
            output.write("\n")
    except (OSError, UnicodeError, ValueError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
