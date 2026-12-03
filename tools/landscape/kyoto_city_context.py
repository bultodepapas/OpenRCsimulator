"""Bake the Kyoto wards and near-bank photographs from FY2025 PLATEAU tiles.

Run with the dependencies of convert_pontocho.py. The first argument is an
external download cache and the second is the Kyoto landscape directory.
All inputs must match the pinned source set before any output is replaced.
"""

import argparse
import hashlib
import io
import json
import math
import struct
import urllib.request
from pathlib import Path

import DracoPy
import numpy as np
from PIL import Image, ImageDraw
from shapely.geometry import MultiPoint, Polygon, box
from shapely.strtree import STRtree

from convert_pontocho import District, field_frame


ASSET_HOST = "https://assets.cms.plateau.reearth.io/assets"
TILESETS = {
    "26103": ("96/d17b9d-5527-4610-90c8-9e9c44d500c3", "sakyo", [195, 197, 199, 200, 201, 202]),
    "26104": ("04/eaac56-936e-49e2-a91b-0db31a6ed192", "nakagyo", [6, 7, 8, 9, 37, 38, 39, 40]),
    "26105": ("25/dd4c50-5342-4a0b-ac51-05ffb138b8b5", "higashiyama", [5, 6, 7, 8, 14, 15, 20, 21, 22, 23, 25, 27, 28, 32]),
    "26106": ("f0/2ed501-5480-4ccb-8293-9469a3856f9a", "shimogyo", [0, 1, 2, 3, 10, 11]),
}
SOURCE_SHA256 = "a0b86a7593c8be7764afc3726c18a1defc7e6553a7f326defa652d0ace511d33"
# Higashiyama's LOD3 collection contains individually labelled LOD2.0 models
# along Kawabata with higher-resolution photographic atlas allocations.
FRONTAGE_URL = (ASSET_HOST + "/dd/3e0851-94fb-4fed-8e44-289d0e3fb41f/"
                "26100_kyoto-shi_city_2025_citygml_1_op_bldg_3dtiles_26105_higashiyama-ku_lod3/data")
FRONTAGE_TILES = {
    72: "560ceed84f479f866fe036c51dbb4dca962f1bbd2fa10f1e6e0bd3a111b40b9d",
    80: "f55a8778879f837ac6a5c3c842dc99b83071f7f45844a6ab9b3cf1467e37bce3",
}
CROP_RADIUS = 850  # metres along either local axis
# Three four-metre structures in the last 63 metres of the fictional west approach.
WEST_APPROACH_CLEARANCE = {
    "bldg_95eb174b-6646-41e5-b01f-740dacdeeb32",
    "bldg_9f2beeb9-73bc-4e17-a4fa-f6ffec935bc8",
    "bldg_bb31d872-0025-4c5f-b25b-8a555a431209",
}


def acquire(cache):
    cache.mkdir(parents=True, exist_ok=True)
    paths = []
    for ward, (asset, name, numbers) in TILESETS.items():
        dataset = f"26100_kyoto-shi_city_2025_citygml_1_op_bldg_3dtiles_{ward}_{name}-ku_lod2"
        for number in numbers:
            tile = f"data{number}.b3dm"
            path = cache / f"{ward}-{tile}"
            if not path.exists():
                url = f"{ASSET_HOST}/{asset}/{dataset}/data/{tile}"
                with urllib.request.urlopen(url, timeout=60) as response:
                    path.write_bytes(response.read())
            paths.append(path)
    digest = hashlib.sha256()
    for path in sorted(paths):
        digest.update(path.name.encode("ascii") + b"\0" + hashlib.sha256(path.read_bytes()).digest())
    if digest.hexdigest() != SOURCE_SHA256:
        raise ValueError("Kyoto PLATEAU source tile checksums differ")
    frontage_paths = []
    for number, expected in FRONTAGE_TILES.items():
        path = cache / f"26105-lod3-data{number}.b3dm"
        if not path.exists():
            with urllib.request.urlopen(f"{FRONTAGE_URL}/data{number}.b3dm", timeout=60) as response:
                path.write_bytes(response.read())
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise ValueError(f"Kyoto frontage tile checksum differs: {path}")
        frontage_paths.append(path)
    return sorted(paths), frontage_paths


def footprint(record):
    x, z = record["east"], -record["north"]
    a = math.radians(record["heading"])
    u = np.array([math.cos(a), math.sin(a)]) * record["width"] / 2
    v = np.array([-math.sin(a), math.cos(a)]) * record["length"] / 2
    return Polygon(np.array([x, z]) + np.array([-u-v, u-v, u+v, -u+v]))


def neutral_finish(kind):
    """Small seamless materials for PLATEAU faces that have no photography."""
    colors = {"plaster": (167, 154, 133), "timber": (108, 84, 66),
              "concrete": (166, 165, 159), "tile": (77, 80, 81)}
    image = Image.new("RGB", (128, 96), colors[kind])
    draw = ImageDraw.Draw(image)
    if kind == "tile":
        for y in range(0, 96, 12):
            draw.line((0, y, 127, y), fill=(51, 53, 52), width=2)
            draw.line((0, y+2, 127, y+2), fill=(97, 99, 99))
            for x in range(-8, 128, 16):
                offset = 8 * ((y // 12) % 2)
                draw.line((x+offset, y+2, x+offset, y+9), fill=(65, 67, 67), width=2)
    else:
        if kind == "timber":
            for x in range(0, 128, 8):
                draw.line((x, 0, x, 95), fill=(78, 61, 49))
        draw.rectangle((0, 0, 127, 4), fill=(79, 77, 73))
        draw.rectangle((0, 5, 127, 8), fill=(125, 121, 109))
        for x in (11, 69):
            draw.rectangle((x, 21, x+47, 65), fill=(69, 64, 59))
            draw.rectangle((x+3, 24, x+23, 61), fill=(87, 99, 103))
            draw.rectangle((x+25, 24, x+43, 61), fill=(114, 119, 115))
            draw.line((x+3, 28, x+43, 28), fill=(143, 147, 145), width=2)
            draw.rectangle((x-2, 65, x+49, 68), fill=(109, 104, 96))
            if kind == "timber":
                for bar in range(x+2, x+47, 5):
                    draw.line((bar, 45, bar, 65), fill=(75, 58, 47), width=2)
        if kind == "concrete":
            draw.rectangle((0, 68, 127, 78), fill=(144, 141, 134))
            draw.line((0, 79, 127, 79), fill=(101, 100, 95), width=2)
    return image


def connected_uv_faces(faces, uv):
    """Group triangles that share a photographic UV corner, including duplicated GLB vertices."""
    keys = np.round(uv[faces] * 65535).astype(np.int64)
    keys = keys[:, :, 0] * 65536 + keys[:, :, 1]
    neighbors = {}
    for face, corners in enumerate(keys):
        for key in corners:
            neighbors.setdefault(key, []).append(face)
    remaining = set(range(len(faces)))
    while remaining:
        group = [remaining.pop()]
        for index in group:
            for key in keys[index]:
                for other in neighbors.pop(key, []):
                    if other in remaining:
                        remaining.remove(other)
                        group.append(other)
        yield faces[group].ravel()


def street_photographs(image, uv, faces, batch_ids):
    """Pack the original, full-resolution UV islands of the buildings visible across Kawabata."""
    dimensions = np.array(image.size)
    charts = []
    for batch in np.unique(batch_ids[faces[:, 0]]):
        group = faces[batch_ids[faces[:, 0]] == batch]
        for indices in connected_uv_faces(group, uv):
            pixels = uv[indices] * dimensions
            low = np.maximum(0, np.floor(pixels.min(axis=0)).astype(int)-4)
            high = np.minimum(dimensions, np.ceil(pixels.max(axis=0)).astype(int)+5)
            w, h = high-low
            charts.append((int(w), int(h), low, high, indices))
    charts.sort(key=lambda c: (-c[1], -c[0]))
    area = sum(w*h for w, h, *_ in charts)
    width = 2**math.ceil(math.log2(max(max(c[0] for c in charts), math.sqrt(area*1.1))))
    offsets, x, y, row_height = [], 0, 0, 0
    for w, h, *_ in charts:
        if x+w > width:
            x, y, row_height = 0, y+row_height, 0
        offsets.append((x, y))
        x += w
        row_height = max(row_height, h)
    height = 2**math.ceil(math.log2(max(1, y+row_height)))
    atlas = Image.new("RGB", (width, height))
    corners, mapped = [], []
    for (_, _, low, high, indices), offset in zip(charts, offsets):
        atlas.paste(image.crop((*low, *high)), offset)
        mapped.append((uv[indices]*dimensions-low+offset) / [width, height])
        corners.append(indices)
    return atlas, np.concatenate(corners), np.concatenate(mapped)


class City(District):
    def __init__(self, existing):
        super().__init__()
        self.original = [footprint(row) for row in existing]
        self.core_index = STRtree(self.original)
        self.ids = {row["id"] for row in existing}
        self.frontage = set()
        self.detailed = set()
        self.doc["asset"]["copyright"] = "Kyoto City / Project PLATEAU FY2025, CC BY 4.0. OpenRC conversion."
        self.doc["samplers"].append({"wrapS": 10497, "wrapT": 10497})
        self.finishes = {kind: self.material(neutral_finish(kind), kind, repeat=True)
                         for kind in ("plaster", "timber", "concrete", "tile")}
        self.photo_faces = self.face_count = 0

    def material(self, image, name, repeat=False):
        jpg = io.BytesIO()
        image.convert("RGB").save(jpg, "JPEG", quality=86, optimize=True)
        index = len(self.doc["textures"])
        self.doc["images"].append(dict(mimeType="image/jpeg", bufferView=self.view(jpg.getvalue())))
        self.doc["textures"].append(dict(source=index, sampler=int(repeat)))
        props = dict(baseColorTexture=dict(index=index), metallicFactor=0, roughnessFactor=0.95)
        self.doc["materials"].append(dict(name=name, pbrMetallicRoughness=props))
        return len(self.doc["materials"])-1

    def primitive(self, positions, normals, uv, material):
        # Draco's feature batch and material boundaries leave many duplicate corners.
        values = np.concatenate((positions, normals, uv), axis=1).astype("<f4")
        vertices, remap = np.unique(values, axis=0, return_inverse=True)
        attributes = {"POSITION": self.accessor(vertices[:, :3], bounds=True),
                      "NORMAL": self.accessor(vertices[:, 3:6]),
                      "TEXCOORD_0": self.accessor(vertices[:, 6:])}
        self.face_count += len(positions) // 3
        return dict(attributes=attributes, indices=self.accessor(remap.ravel(), indices=True), material=material)

    def retain(self, building_id, geometry):
        projection = geometry[:, [0, 2]]
        x, z = (np.min(projection, axis=0) + np.max(projection, axis=0)) * 0.5
        if max(abs(x), abs(z)) > CROP_RADIUS or building_id in self.ids or building_id in WEST_APPROACH_CLEARANCE:
            return False
        hull = MultiPoint(projection).convex_hull
        if hull.area < 1 or np.ptp(geometry[:, 1]) < 0.7:
            return False
        for i in self.core_index.query(hull):
            older = self.original[i]
            if hull.intersection(older).area > 0.18 * min(hull.area, older.area):
                return False
        if hull.intersects(box(-84, -22, 60, -4)):
            raise ValueError(f"Source building {building_id} intersects the runway")
        corners = np.asarray(hull.minimum_rotated_rectangle.exterior.coords)[:4]
        x, z = corners.mean(axis=0)
        dx, dz = corners[1] - corners[0]
        if -150 < x < 180 and 0 < z < 55:
            self.frontage.add(building_id)
        self.buildings.append(dict(id=building_id, east=round(x, 3), north=round(-z, 3),
                                   width=round(math.hypot(dx, dz), 3),
                                   length=round(float(np.linalg.norm(corners[2] - corners[1])), 3),
                                   height=round(float(np.ptp(geometry[:, 1])), 3),
                                   heading=round(math.degrees(math.atan2(dz, dx)), 5)))
        self.ids.add(building_id)
        return True

    def tile(self, path, frontage_only=False):
        data = path.read_bytes()
        fj, fb, bj, bb = struct.unpack_from("<4I", data, 12)
        batch = 28 + fj + fb
        ids = json.loads(data[batch:batch+bj])["gml_id"]
        start = batch + bj + bb
        length = struct.unpack_from("<I", data, start+12)[0]
        g = json.loads(data[start+20:start+20+length])
        binary = memoryview(data)[start+28+length:]

        def view(index):
            v = g["bufferViews"][index]
            offset = v.get("byteOffset", 0)
            return binary[offset:offset+v["byteLength"]].tobytes()

        origin, rotation = field_frame()
        offset = (np.asarray(g["extensions"]["CESIUM_RTC"]["center"]) - origin) @ rotation

        def rotate(v):
            return (v[:, [0, 2, 1]] * [1, -1, 1]) @ rotation

        groups = [[] for _ in ids]
        parts = []
        for source in g["meshes"][0]["primitives"]:
            ext = source["extensions"]["KHR_draco_mesh_compression"]
            mesh = DracoPy.decode(view(ext["bufferView"]))
            attributes = {k: mesh.get_attribute_by_unique_id(v)["data"] for k, v in ext["attributes"].items()}
            pos = rotate(attributes["POSITION"]) + offset
            normals = rotate(attributes["NORMAL"])
            batch_ids = attributes["_BATCHID"].ravel()
            order = np.argsort(batch_ids)
            for indices in np.split(order, np.flatnonzero(np.diff(batch_ids[order]))+1):
                groups[batch_ids[indices[0]]].append(pos[indices])
            parts.append((pos, normals, batch_ids, mesh.faces.copy(), attributes.get("TEXCOORD_0"), source["material"]))
        keep = np.zeros(len(ids), dtype=bool)
        floors, heights = np.zeros(len(ids)), np.zeros(len(ids))
        timber = np.zeros(len(ids), dtype=bool)
        for index, sections in enumerate(groups):
            if not sections:
                continue
            geometry = np.concatenate(sections)
            if frontage_only:
                keep[index] = ids[index] in self.frontage
                if keep[index]:
                    if ids[index] in self.detailed:
                        raise ValueError(f"Duplicate near-bank building {ids[index]}")
                    self.detailed.add(ids[index])
            else:
                keep[index] = self.retain(ids[index], geometry) and ids[index] not in self.frontage
            floors[index] = geometry[:, 1].min()
            heights[index] = np.ptp(geometry[:, 1])
            timber[index] = int(hashlib.sha256(ids[index].encode()).hexdigest()[:2], 16) % 3 == 0

        if not keep.any():
            return
        retained = np.concatenate([pos[keep[batch_ids]][:, [0, 2]] for pos, _, batch_ids, *_ in parts])
        center = (retained.min(axis=0) + retained.max(axis=0)) * 0.5
        node_offset = np.array([center[0], 0.0, center[1]])
        primitives = []
        for pos, normals, batch_ids, faces, uv, mat_index in parts:
            # A few source tiles include the bottom of the solid. It is below the ground at every bank.
            active = keep[batch_ids[faces[:, 0]]] & (normals[faces, 1].mean(axis=1) > -0.78)
            selected = faces[active]
            if not len(selected):
                continue
            pos[:, 1] -= floors[batch_ids]
            if uv is not None:
                texture = g["materials"][mat_index]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
                idx = g["textures"][texture]["extensions"]["EXT_texture_webp"]["source"]
                with Image.open(io.BytesIO(view(g["images"][idx]["bufferView"]))) as image:
                    if frontage_only:
                        atlas, a, mapped = street_photographs(image, uv, selected, batch_ids)
                        material = self.material(atlas, path.stem+"-Kawabata")
                        primitives.append(self.primitive(pos[a] - node_offset, normals[a], mapped, material))
                        self.photo_faces += len(selected)
                        continue
                    distance = np.max(abs(pos[selected[:, 0]][:, [0, 2]]), axis=1).min()
                    resolution = 2048 if distance < 320 else (1024 if distance < 620 else 512)
                    image.thumbnail((resolution, resolution), Image.Resampling.LANCZOS)
                    material = self.material(image, path.stem)
                a = selected.ravel()
                primitives.append(self.primitive(pos[a] - node_offset, normals[a], uv[a], material))
                self.photo_faces += len(selected)
                continue
            roof = normals[selected, 1].mean(axis=1) > 0.45
            ids_for_face = batch_ids[selected[:, 0]]
            tall = heights[ids_for_face] > 14
            wood = timber[ids_for_face] & ~tall
            for kind, mask in [("tile", roof), ("timber", ~roof & wood),
                               ("plaster", ~roof & ~tall & ~wood), ("concrete", ~roof & tall)]:
                a = selected[mask].ravel()
                if not len(a):
                    continue
                pp, nn = pos[a], normals[a]
                if kind == "tile":
                    mapped = pp[:, [0, 2]] / 4.0
                else:
                    u = (pp[:, 0]*nn[:, 2] - pp[:, 2]*nn[:, 0]) / 4.8
                    mapped = np.column_stack([u, -pp[:, 1]/3.2])
                primitives.append(self.primitive(pp - node_offset, nn, mapped, self.finishes[kind]))
        if primitives:
            idx = len(self.doc["nodes"])
            self.doc["scenes"][0]["nodes"].append(idx)
            self.doc["nodes"].append(dict(name=path.stem, mesh=idx, translation=node_offset.tolist()))
            self.doc["meshes"].append(dict(primitives=primitives))

    def save(self, dest):
        self.binary.extend(b"\0" * (-len(self.binary) % 4))
        self.doc["buffers"] = [dict(byteLength=len(self.binary))]
        header = json.dumps(self.doc, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        with (dest / "city_context.glb").open("wb") as out:
            out.write(struct.pack("<4sIII4s", b"glTF", 2, 28+len(header)+len(self.binary), len(header), b"JSON"))
            out.write(header)
            out.write(struct.pack("<I4s", len(self.binary), b"BIN\0"))
            out.write(self.binary)
        boxes = sorted(self.buildings, key=lambda b: b["id"])
        (dest / "city_context.json").write_text("[\n" + ",\n".join(json.dumps(b, separators=(",", ":"))
            for b in boxes) + "\n]\n", encoding="utf-8", newline="\n")
        print(f"{len(boxes)} buildings, {self.face_count} triangles, {self.photo_faces} photographic triangles")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cache", type=Path)
    parser.add_argument("landscape", type=Path)
    args = parser.parse_args()
    source_tiles, frontage_tiles = acquire(args.cache)
    city = City(json.loads((args.landscape / "buildings.json").read_bytes()))
    for source_tile in source_tiles:
        city.tile(source_tile)
    for source_tile in frontage_tiles:
        city.tile(source_tile, frontage_only=True)
    if city.detailed != city.frontage:
        raise ValueError("Incomplete near-bank replacement from the Higashiyama collection")
    city.save(args.landscape)
