"""Check F4U paint payload sharing and optionally price isolated import options."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess

from import_probe import ROOT, capture


def digest(data):
    return hashlib.sha256(data).hexdigest()


def glb(data):
    magic, version, size, n, kind = struct.unpack_from("<4sIII4s", data)
    m, tag = struct.unpack_from("<I4s", data, 20 + n)
    if (magic, version, size, kind, tag, 28 + n + m) != (b"glTF", 2, len(data), b"JSON", b"BIN\0", len(data)):
        raise ValueError("Unexpected GLB container")
    layout = json.loads(data[20:20+n])
    binary = memoryview(data)[28+n:]

    def view(index):
        v = layout["bufferViews"][index]
        offset = v.get("byteOffset", 0)
        length = v["byteLength"]
        if v["buffer"] or "byteStride" in v or not 0 <= offset < offset + length <= len(binary):
            raise ValueError("Not a contiguous view")
        return binary[offset:offset+length]

    slots = {}
    used = set()
    for mesh in layout["meshes"]:
        for i, primitive in enumerate(mesh["primitives"]):
            for role, index in dict(primitive["attributes"], indices=primitive["indices"]).items():
                acc = layout["accessors"][index]
                chunk = view(acc["bufferView"])
                width = {5123: 2, 5126: 4}[acc["componentType"]] * {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[acc["type"]]
                key = mesh["name"], i, role
                if key in slots or "sparse" in acc or acc.get("byteOffset", 0) or len(chunk) != width * acc["count"]:
                    raise ValueError("Unexpected accessor layout")
                slots[key] = (acc["componentType"], acc["type"], acc.get("normalized", False),
                              len(chunk), digest(chunk))
                used.add(index)
    if used != set(range(len(layout["accessors"]))):
        raise ValueError("Unaccounted accessor")
    images = [view(row["bufferView"]) for row in layout["images"]]
    return slots, [(len(chunk), digest(chunk)) for chunk in images]


def inventory():
    model = ROOT / "app/data/aircraft_models/f4u-corsair-250.json"
    rows = json.loads(model.read_text())["liveries"]
    base, files, result, all_slots, images = None, {}, [], [], []
    for info in rows:
        name = info["id"]
        path = ROOT / "app" / info["path"].removeprefix("res://")
        sidecar = path.with_suffix(".glb.import")
        data = path.read_bytes()
        if digest(data) != info["sha256"] or digest(sidecar.read_bytes()) != info["import_sha256"]:
            raise ValueError(f"Source mismatch for {name}")
        files[name] = path, sidecar
        slots, pictures = glb(data)
        if name == "midnight":
            base = slots
        if base is None:
            raise ValueError("Expected Midnight first")
        match = {k:v for k,v in slots.items() if base.get(k) == v}
        result.append(dict(paint=name, glb_bytes=len(data), slots=len(slots), exact_base_slots=len(match),
                           exact_base_bytes=sum(v[-2] for v in match.values()), images=len(pictures)))
        all_slots.extend(slots.values())
        images.extend(pictures)
    return files, dict(paints=result, accessor_bytes=sum(x[-2] for x in all_slots),
                       distinct_accessor_bytes=sum(x[-2] for x in set(all_slots)),
                       image_bytes=sum(x[0] for x in images), distinct_image_bytes=sum(x[0] for x in set(images)))


def imports(path, sidecar, out):
    if out.is_relative_to(ROOT):
        raise ValueError("Use a fresh directory outside the checkout")
    out.mkdir(parents=True, exist_ok=False)
    engine = subprocess.check_output(["app/get-godot.sh"], cwd=ROOT, text=True).strip()
    samples = []
    for i, (lod, shadow) in enumerate([(1,1), (0,1), (0,0), (1,0), (1,1)]):
        target = out / str(i)
        project = target / "app"
        file = project / path.relative_to(ROOT / "app")
        file.parent.mkdir(parents=True)
        (project / "project.godot").write_text("config_version=5\n")
        shutil.copy2(path, file)
        config = sidecar.read_text()
        for option, enabled in (("generate_lods", lod), ("create_shadow_meshes", shadow)):
            key = f"meshes/{option}=true"
            if config.count(key) != 1:
                raise ValueError(key)
            if not enabled:
                config = config.replace(key, f"meshes/{option}=false")
        copied = file.with_suffix(".glb.import")
        copied.write_text(config)
        report = capture(target, engine, f"paint-{i}")
        print(report, flush=True)
        if report["exit"] or report["errors"] or report["scene_starts"] != 1:
            raise ValueError("Incomplete import")
        if any(f"meshes/{opt}={str(bool(flag)).lower()}" not in copied.read_text()
               for opt, flag in (("generate_lods", lod), ("create_shadow_meshes", shadow))):
            raise ValueError("Importer changed the treatment")
        scene, = (project / ".godot/imported").glob("*.scn")
        samples.append(dict(lod=lod, shadow=shadow, elapsed_s=report["elapsed_s"], scn_bytes=scene.stat().st_size))
    return samples


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--imports", type=Path, help="run isolated Midnight imports in this new directory")
    parser.add_argument("--empty", type=Path, help="time startup and import of an empty project separately")
    args = parser.parse_args()
    if args.empty:
        out = args.empty.resolve()
        if out.is_relative_to(ROOT) or out.exists():
            raise ValueError("Use a new directory outside the checkout")
        (out / "app").mkdir(parents=True)
        (out / "app/project.godot").write_text("config_version=5\n")
        engine = subprocess.check_output(["app/get-godot.sh"], cwd=ROOT, text=True).strip()
        report = capture(out, engine, "empty")
        if report["errors"] or report["exit"] or report["scene_starts"]:
            raise ValueError("Invalid startup control")
        print(json.dumps(report, indent=2))
        return
    files, result = inventory()
    if args.imports:
        out = args.imports.resolve()
        result["midnight"] = imports(*files["midnight"], out)
        (out / "paint.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
