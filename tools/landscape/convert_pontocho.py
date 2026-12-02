"""Convert the pinned Kyoto 2023 PLATEAU building tiles into OpenRC's local field.

Usage and package versions are in docs/LANDSCAPES.md. Input is the extracted
Nakagyo LOD3 data/1 directory. Only the selected building layer is consumed.
"""

import argparse
import hashlib
import io
import json
import math
import struct
from collections import defaultdict
from pathlib import Path

import DracoPy
import numpy as np
from PIL import Image
from shapely.geometry import MultiPoint


def field_frame():
    # East on the OpenRC strip follows geographic north. The pilot faces west
    # towards the long facades. ECEF subtraction precedes float32 conversion.
    lon, lat = np.radians([135.7722, 35.00515])
    sin_lat, cos_lat = np.sin(lat), np.cos(lat)
    up = np.array([cos_lat * np.cos(lon), cos_lat * np.sin(lon), sin_lat])
    east = np.array([-np.sin(lon), np.cos(lon), 0])
    e2 = 6.6943799901413165e-3
    radius = 6378137.0 / math.sqrt(1 - e2 * sin_lat ** 2)
    origin = radius * up * [1, 1, 1 - e2]
    return origin, np.array([np.cross(up, east), up, east]).T


class District:
    def __init__(self):
        self.binary = bytearray()
        self.doc = dict(asset={"version": "2.0", "copyright": "Kyoto City / Project PLATEAU, CC BY 4.0"},
                        scene=0, scenes=[{"nodes": []}], nodes=[], meshes=[], materials=[],
                        images=[], textures=[], samplers=[{"wrapS": 33071, "wrapT": 33071}],
                        accessors=[], bufferViews=[])
        self.buildings = []

    def view(self, data):
        self.binary.extend(b"\0" * (-len(self.binary) % 4))
        views = self.doc["bufferViews"]
        views.append(dict(buffer=0, byteOffset=len(self.binary), byteLength=len(data)))
        self.binary.extend(data)
        return len(views) - 1

    def accessor(self, values, indices=False, bounds=False):
        values = np.asarray(values, dtype="<u4" if indices else "<f4")
        entry = dict(bufferView=self.view(values.tobytes()), count=len(values),
                     componentType=5125 if indices else 5126,
                     type="SCALAR" if indices else f"VEC{values.shape[1]}")
        if bounds:
            entry.update(min=values.min(axis=0).tolist(), max=values.max(axis=0).tolist())
        self.doc["accessors"].append(entry)
        return len(self.doc["accessors"]) - 1

    def add_image(self, blob):
        with Image.open(io.BytesIO(blob)) as image:
            limit = 2048 if max(image.size) == 8192 else 1024
            image.thumbnail((limit, limit), Image.Resampling.LANCZOS)
            jpg = io.BytesIO()
            image.convert("RGB").save(jpg, "JPEG", quality=88, optimize=True)
        images = self.doc["images"]
        self.doc["textures"].append(dict(source=len(images), sampler=0))
        images.append(dict(mimeType="image/jpeg", bufferView=self.view(jpg.getvalue())))

    def add_tile(self, path):
        data = path.read_bytes()
        feature_json, feature_bin, batch_json, batch_bin = struct.unpack_from("<4I", data, 12)
        batch = 28 + feature_json + feature_bin
        ids = json.loads(data[batch:batch + batch_json])["gml_id"]
        start = batch + batch_json + batch_bin
        size = struct.unpack_from("<I", data, start + 12)[0]
        gltf = json.loads(data[start + 20:start + 20 + size])
        binary = memoryview(data)[start + 28 + size:]

        def view(index):
            v = gltf["bufferViews"][index]
            offset = v.get("byteOffset", 0)
            return binary[offset:offset + v["byteLength"]].tobytes()

        texture_offset = len(self.doc["textures"])
        for texture in gltf["textures"]:
            image = gltf["images"][texture["extensions"]["EXT_texture_webp"]["source"]]
            self.add_image(view(image["bufferView"]))
        material_offset = len(self.doc["materials"])
        for original in gltf["materials"]:
            props = original["pbrMetallicRoughness"].copy()
            props.update(metallicFactor=0, roughnessFactor=0.95)
            if "baseColorTexture" in props:
                props["baseColorTexture"] = dict(index=texture_offset + props["baseColorTexture"]["index"])
            self.doc["materials"].append(dict(pbrMetallicRoughness=props, doubleSided=original.get("doubleSided", False)))

        origin, rotation = field_frame()
        offset = np.array(gltf["extensions"]["CESIUM_RTC"]["center"]) - origin
        # glTF Y-up -> tile Z-up -> field X/Y/Z.
        def rotate(vectors):
            return (vectors[:, [0, 2, 1]] * [1, -1, 1]) @ rotation

        parts = []
        points = defaultdict(list)
        for source in gltf["meshes"][0]["primitives"]:
            ext = source["extensions"]["KHR_draco_mesh_compression"]
            mesh = DracoPy.decode(view(ext["bufferView"]))
            attributes = {key: mesh.get_attribute_by_unique_id(value)["data"]
                          for key, value in ext["attributes"].items()}
            positions = rotate(attributes["POSITION"]) + offset @ rotation
            batch_ids = attributes["_BATCHID"].ravel()
            for building in np.unique(batch_ids):
                points[building].append(positions[batch_ids == building])
            attrs = {"NORMAL": self.accessor(rotate(attributes["NORMAL"]))}
            for key in ("COLOR_0", "TEXCOORD_0"):
                if key in attributes:
                    attrs[key] = self.accessor(attributes[key])
            primitive = dict(attributes=attrs, indices=self.accessor(mesh.faces.ravel(), indices=True),
                             material=material_offset + source["material"])
            parts.append((primitive, positions, batch_ids))

        floors = np.zeros(len(ids))
        for building, sections in points.items():
            geometry = np.concatenate(sections)
            floors[building] = geometry[:, 1].min()
            corners = np.array(MultiPoint(geometry[:, [0, 2]]).minimum_rotated_rectangle.exterior.coords[:4])
            east, south = corners.mean(axis=0)
            dx, dz = corners[1] - corners[0]
            # One conservative oriented masonry envelope per source building.
            self.buildings.append(dict(id=ids[building], north=round(-south, 3), east=round(east, 3),
                                       width=round(math.hypot(dx, dz), 3),
                                       length=round(float(np.linalg.norm(corners[2] - corners[1])), 3),
                                       height=round(float(np.ptp(geometry[:, 1])), 3),
                                       heading=round(math.degrees(math.atan2(dz, dx)), 5)))
        for primitive, positions, batch_ids in parts:
            positions[:, 1] -= floors[batch_ids]
            primitive["attributes"]["POSITION"] = self.accessor(positions, bounds=True)
        index = len(self.doc["nodes"])
        self.doc["scenes"][0]["nodes"].append(index)
        self.doc["nodes"].append(dict(name=path.stem, mesh=index))
        self.doc["meshes"].append(dict(primitives=[part[0] for part in parts]))

    def write(self, dest):
        boxes = sorted(self.buildings, key=lambda b: b["id"])
        if len({b["id"] for b in boxes}) != len(boxes):
            raise ValueError("Duplicate building in selected tiles")
        self.binary.extend(b"\0" * (-len(self.binary) % 4))
        self.doc["buffers"] = [dict(byteLength=len(self.binary))]
        header = json.dumps(self.doc, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        with (dest / "pontocho.glb").open("wb") as f:
            f.write(struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(self.binary),
                                len(header), b"JSON"))
            f.write(header)
            f.write(struct.pack("<I4s", len(self.binary), b"BIN\0"))
            f.write(self.binary)
        (dest / "buildings.json").write_text("[\n" + ",\n".join("  " + json.dumps(box) for box in boxes) +
                                             "\n]\n", encoding="utf-8", newline="\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    district = District()
    for name, sha in json.loads(Path(__file__).with_name("pontocho_tiles.json").read_text()).items():
        tile = args.source / name
        if hashlib.sha256(tile.read_bytes()).hexdigest() != sha:
            raise ValueError(f"Source hash mismatch: {tile}")
        district.add_tile(tile)
    args.output.mkdir(parents=True, exist_ok=True)
    district.write(args.output)
