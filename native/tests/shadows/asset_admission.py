"""Check the opaque asset inventory, optional source pins and fail-closed native reader."""
import argparse
from hashlib import sha256
import itertools
import json
from pathlib import Path
import struct
import subprocess
import tempfile


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def orientation(blob, offset, tracks):
    # The determinant is trilinear in the columns. A positive determinant
    # for every endpoint-column combination bounds every interpolated pose.
    previous = None
    for i in range(tracks+1):
        matrix = [struct.unpack_from("<3f", blob, offset+48*i+12*j) for j in range(3)]
        choices = zip(previous, matrix) if previous else ((column,) for column in matrix)
        for (a,b,c), (d,e,f), (g,h,k) in itertools.product(*choices):
            require(a*(e*k-f*h)+b*(f*g-d*k)+c*(d*h-e*g) > 0.5, "unreviewed Stik winding")
        previous = matrix if i else None  # The rest frame is independent of the first sample.


# Independent cross-check of the installed names consumed by the native
# contact and tail probes. These are asset slots, before blade compaction.
def bindings(parts):
    main = ["leg0_x", "leg0_y", "leg0_z", "leg1_x", "leg1_y", "leg1_z"]
    nose = ["leg0_x", "leg0_y", "leg0_z", "leg0_bow"]
    wheel = "nose_steering_pivot/wheel_nose_pivot/nosewheel"
    strut = "nose_steering_pivot/nose_strut_slider/nose_gear_strut"
    for slot, path, surface in (
        (45, "elevator_hinge/elevator", 0),
        (53, "rudder_hinge/rudder", 0), (54, "rudder_hinge/rudder", 1),
        (79, "wheel_left_pivot/gear_left", 0), (83, "wheel_right_pivot/gear_right", 0),
        (88, "main_gear_structure", 1), (89, wheel, 0), (91, wheel, 2),
        (95, strut, 0), (96, strut, 1),
    ):
        row = parts[slot]
        require((row["path"], row["surface"], row["cull"]) == (path, surface, 0),
                "changed contact or tail binding")
    for row in parts:
        expected = {4: main, 5: nose}.get(row["role"], [])
        require(row["channels"] == expected, "changed flex channel order")


def check_mutations(parts):
    for slot, edit, reason in (
        (79, {"path": parts[83]["path"]}, "changed contact or tail binding"),
        (53, {"cull": 2}, "changed contact or tail binding"),
        (88, {"channels": parts[88]["channels"][::-1]}, "changed flex channel order"),
        (95, {"channels": ["leg0_x"]*4}, "changed flex channel order"),
    ):
        copy = parts.copy()
        copy[slot] = {**copy[slot], **edit}
        try:
            bindings(copy)
        except ValueError as error:
            require(str(error) == reason, "wrong manifest rejection")
        else:
            raise ValueError("accepted changed Stik binding")


def inspect(blob, manifest):
    require(sha256(blob).hexdigest() == manifest["sha256"], "stale asset manifest")
    require(manifest["wheels"]["contact_order"] == ["main_left", "main_right", "nose"], "wheel order")
    parts, knots = struct.unpack_from("<II", blob, 8)
    offset = 16 + 4 * 10 + 12 * 13
    inventory = iter(manifest["parts"])
    seen = set()
    for _ in range(parts):
        role, hinge, linkage, count = struct.unpack_from("<4I", blob, offset)
        orientation(blob, offset+16, knots if linkage else 0)
        offset += 16 + 48 + (knots * 48 if linkage else 0)
        for index in range(count):
            cull, vertices, indices, channels = struct.unpack_from("<4I", blob, offset)
            row = next(inventory)
            require((row["path"], index) not in seen, "duplicate surface")
            seen.add((row["path"], index))
            require((row["role"], row["hinge"], row["linkage"], row["surface"], row["cull"],
                     row["vertices"], row["indices"], len(row["channels"])) ==
                    (role, hinge, linkage, index, cull, vertices, indices, channels), "stale surface")
            offset += 16 + 12 * vertices * (1 + channels) + 4 * indices
    require(len(seen) == 137 and offset == len(blob) and next(inventory, None) is None, "surface census")
    require([row["path"] for row in manifest["parts"] if row["hinge"] == 6] == ["propeller/propeller_blades"]
            and [row["path"] for row in manifest["parts"] if row["hinge"] == 7] == ["propeller/propeller_stubs"]*2,
            "wrong breakable surfaces")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reader", type=Path)
    parser.add_argument("asset", type=Path)
    parser.add_argument("--sources", type=Path)
    args = parser.parse_args()
    blob = args.asset.read_bytes()
    manifest = json.loads(args.asset.with_suffix(".json").read_text(encoding="utf-8"))
    inspect(blob, manifest)
    bindings(manifest["parts"])
    check_mutations(manifest["parts"])
    if args.sources:
        for path, digest in manifest["sources"].items():
            require(sha256((args.sources / path).read_bytes()).hexdigest() == digest,
                    f"changed authoring input {path}")
    with tempfile.TemporaryDirectory() as root:
        copy = Path(root) / "stik.asset"
        for payload, reason in [(blob[:-1], "invalid Stik asset size"),
                                (b"X" + blob[1:], "unreviewed Stik asset"),
                                (blob[:-1] + bytes([blob[-1] ^ 1]), "unreviewed Stik asset")]:
            copy.write_bytes(payload)
            result = subprocess.run([args.reader, copy], capture_output=True, text=True, timeout=20)
            require(result.returncode == 1 and result.stderr.strip() == reason, "wrong asset rejection")
    print("PASS asset inventory, truncated, wrong format and altered index")


if __name__ == "__main__":
    main()
