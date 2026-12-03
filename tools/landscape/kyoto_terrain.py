"""Bake the Kyoto aerial ground and the surrounding mountain basin. See docs/LANDSCAPES.md."""

import argparse
import hashlib
import io
import json
import math
import struct
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import shapely
import tifffile
from PIL import Image
from shapely.geometry import Polygon, box


ROOT = Path(__file__).resolve().parents[2]
FIELD = ROOT / "app/landscapes/kyoto_pontocho"
LAT, LON = 35.00515, 135.7722
# Local meridional and parallel radii at the PLATEAU origin, in metres per degree.
M_LAT = 110940.7
M_LON = 91282.7
RINGS = [(768, 18), (3072, 16), (12288, 14)]
GSI = "https://cyberjapandata.gsi.go.jp/xyz/seamlessphoto"
COP = "https://copernicus-dem-30m.s3.amazonaws.com"
SOURCE_SHA256 = "4fb856f837b0fae4b12e24bf2e4023c056777a173d505b636b8a5c3742ac73a1"


def pixels(north, east, zoom):
    latitude = np.radians(LAT + np.asarray(north) / M_LAT)
    longitude = LON + np.asarray(east) / M_LON
    scale = 256 * (1 << zoom)
    return (longitude + 180) / 360 * scale, (1 - np.arcsinh(np.tan(latitude)) / np.pi) * scale / 2


def sources():
    result = {}
    for radius, zoom in RINGS:
        left, top = pixels(radius, -radius, zoom)
        right, bottom = pixels(-radius, radius, zoom)
        for x in range(int(left // 256), int(right // 256) + 1):
            for y in range(int(top // 256), int(bottom // 256) + 1):
                name = f"{zoom}-{x}-{y}.jpg"
                result[name] = f"{GSI}/{zoom}/{x}/{y}.jpg"
    for lat in (34, 35):
        tile = f"Copernicus_DSM_COG_10_N{lat}_00_E135_00_DEM"
        result[f"{lat}.tif"] = f"{COP}/{tile}/{tile}.tif"
    return result


def download(cache):
    cache.mkdir(parents=True, exist_ok=True)
    def get(item):
        name, url = item
        path = cache / name
        if path.exists():
            return
        for attempt in range(4):
            try:
                with urllib.request.urlopen(url, timeout=70) as response:
                    data = response.read()
                path.write_bytes(data)
                return
            except OSError:
                if attempt == 3:
                    raise
                time.sleep(1 + attempt)
    with ThreadPoolExecutor(6) as workers:
        list(workers.map(get, sources().items()))


def mosaic(cache, radius, zoom):
    left, top = pixels(radius, -radius, zoom)
    right, bottom = pixels(-radius, radius, zoom)
    x0, y0, x1, y1 = (int(v // 256) for v in (left, top, right, bottom))
    image = Image.new("RGB", ((x1 - x0 + 1) * 256, (y1 - y0 + 1) * 256))
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            with Image.open(cache / f"{zoom}-{x}-{y}.jpg") as tile:
                image.paste(tile, ((x - x0) * 256, (y - y0) * 256))
    crop = (left - x0 * 256, top - y0 * 256, right - x0 * 256, bottom - y0 * 256)
    # Remove the photographic haze before the simulator applies its own atmosphere.
    image = image.resize((3072, 3072), Image.Resampling.LANCZOS, box=crop)
    image = image.point([round(min(255, max(0, (v - 18) * 1.11))) for v in range(256)] * 3)
    jpeg = io.BytesIO()
    image.save(jpeg, "JPEG", quality=86, subsampling=1)
    return jpeg.getvalue()


def place_street_trees(cache):
    # Use green crown patches in the aerial survey. The river kit supplies the close waterfront trees.
    radius, zoom = RINGS[0]
    image = np.asarray(Image.open(io.BytesIO(mosaic(cache, radius, zoom))), dtype=float)
    field_path = FIELD / "field.json"
    field = json.loads(field_path.read_text())
    pilot_north = field["pilot"]["north"]["value"]
    pilot_east = field["pilot"]["east"]["value"]
    trees = []
    candidates = []
    for x in range(-630, 630, 7):
        for z in range(-630, 630, 7):
            if math.hypot(x - pilot_east, z + pilot_north) < 255 or -135 < z < 50:
                continue
            u, v = int((z + radius) * 2), int((radius - x) * 2)
            patch = image[v - 6:v + 7:2, u - 6:u + 7:2]
            red, green, blue = patch.mean(axis=(0, 1))
            score = min(green - red, green - blue) + 0.12 * patch.std()
            if score > 9 and green < 160 and patch.std() > 9:
                candidates.append((score, x, z))
    for _, x, z in sorted(candidates, reverse=True):
        if all((x - tx) ** 2 + (z - tz) ** 2 >= 14 ** 2 for tx, tz in trees):
            trees.append((x, z))
        if len(trees) == 330:
            break
    field["objects"] = [dict(id="street_trees", type="treeline", collides=False, positions=dict(
        value=sorted([int(-z - pilot_north), int(x - pilot_east), 0] for x, z in trees), unit="m", kind="derived",
        source="Crown colour and spacing estimated from GSI aerial photography by kyoto_terrain.py."))]
    positions = field["objects"][0]["positions"]
    coordinates = positions["value"]
    positions["value"] = "TREE_COORDINATES"
    rows = ",\n".join("          " + json.dumps(point) for point in coordinates)
    body = json.dumps(field, indent=2).replace('"TREE_COORDINATES"', "[\n" + rows + "\n        ]")
    field_path.write_text(body + "\n", encoding="utf-8", newline="\n")


class Elevation:
    def __init__(self, cache):
        self.tiles = {i: tifffile.imread(cache / f"{i}.tif") for i in (34, 35)}
        self.base = float(self.sample(np.array([0]), np.array([0]))[0])

    def sample(self, x, z):
        lat = LAT + x / M_LAT
        lon = LON + z / M_LON
        height = np.zeros_like(lat, dtype=float)
        for south, data in self.tiles.items():
            mask = (lat >= south) & (lat < south + 1)
            w = data.shape[1]
            col = np.clip(np.rint((lon[mask] - 135) * w).astype(int), 0, w - 1)
            row = np.clip(np.rint((south + 1 - lat[mask]) * data.shape[0]).astype(int), 0, data.shape[0] - 1)
            height[mask] = data[row, col]
        return height

    def local_y(self, x, z):
        # The playable city is level with the flight model. Blend into the measured basin beyond it.
        blend = np.clip((np.hypot(x, z) - 1250) / 1100, 0, 1)
        return (self.sample(x, z) - self.base) * (blend * blend * (3 - 2 * blend)) - 0.025


class Terrain:
    def __init__(self):
        self.data = bytearray()
        self.gltf = dict(asset=dict(version="2.0"), scene=0, scenes=[dict(nodes=[])], nodes=[], meshes=[], materials=[],
                         images=[], textures=[], accessors=[], bufferViews=[])

    def view(self, data):
        self.data.extend(bytes(-len(self.data) % 4))
        views = self.gltf["bufferViews"]
        views.append(dict(buffer=0, byteOffset=len(self.data), byteLength=len(data)))
        self.data.extend(data)
        return len(views) - 1

    def accessor(self, data, kind):
        is_index = kind == "SCALAR"
        value = np.asarray(data, dtype="<u4" if is_index else "<f4")
        entry = dict(bufferView=self.view(value.tobytes()), count=len(value), type=kind,
                     componentType=5125 if is_index else 5126)
        if kind == "VEC3":
            entry.update(min=value.min(axis=0).tolist(), max=value.max(axis=0).tolist())
        self.gltf["accessors"].append(entry)
        return len(self.gltf["accessors"]) - 1

    def ring(self, name, radius, points, triangles, image, elevation, zoom):
        x, z = points.T
        y = elevation.local_y(x, z)
        vertices = np.column_stack((x, y, z))
        normals = np.column_stack((elevation.local_y(x - 5, z) - elevation.local_y(x + 5, z),
                                   np.full(len(x), 10), elevation.local_y(x, z - 5) - elevation.local_y(x, z + 5)))
        normals /= np.linalg.norm(normals, axis=1)[:, None]
        left, top = pixels(radius, -radius, zoom)
        right, bottom = pixels(-radius, radius, zoom)
        u, v = pixels(x, z, zoom)
        uv = np.column_stack(((u - left) / (right - left), (v - top) / (bottom - top)))
        index = len(self.gltf["meshes"])
        self.gltf["images"].append(dict(bufferView=self.view(image), mimeType="image/jpeg"))
        self.gltf["textures"].append(dict(source=index))
        self.gltf["materials"].append(dict(name=name, pbrMetallicRoughness=dict(
            baseColorTexture=dict(index=index), metallicFactor=0, roughnessFactor=1)))
        attr = dict(POSITION=self.accessor(vertices, "VEC3"), NORMAL=self.accessor(normals, "VEC3"),
                    TEXCOORD_0=self.accessor(uv, "VEC2"))
        self.gltf["meshes"].append(dict(primitives=[dict(attributes=attr, indices=self.accessor(triangles.ravel(), "SCALAR"), material=index)]))
        self.gltf["nodes"].append(dict(mesh=index, name=name))
        self.gltf["scenes"][0]["nodes"].append(index)

    def save(self, path):
        self.data.extend(bytes(-len(self.data) % 4))
        self.gltf["buffers"] = [dict(byteLength=len(self.data))]
        header = json.dumps(self.gltf, separators=(",", ":")).encode()
        header += b" " * (-len(header) % 4)
        with path.open("wb") as out:
            out.write(struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(self.data), len(header), b"JSON"))
            out.write(header)
            out.write(struct.pack("<I4s", len(self.data), b"BIN\0"))
            out.write(self.data)


def triangulate(radius, hole, step):
    # Clip grid cells that intersect the negative space. Shared ring borders use the same 96 m spacing.
    grid = np.arange(-radius, radius + step, step)
    x, z = np.meshgrid(grid, grid)
    points = list(zip(x.ravel(), z.ravel()))
    count = grid.size
    ids = np.arange(count * count).reshape(count, count)[:-1, :-1].ravel()
    outside = ~shapely.intersects(hole, shapely.box(x[:-1, :-1].ravel(), z[:-1, :-1].ravel(),
                                                   x[1:, 1:].ravel(), z[1:, 1:].ravel()))
    start = ids[outside]
    triangles = [np.column_stack((start, start + count, start + 1)),
                 np.column_stack((start + 1, start + count, start + count + 1))]
    edges = []
    for i in ids[~outside]:
        a, b = points[i]
        cut = box(a, b, a + step, b + step).difference(hole)
        if cut.area == 0:
            continue
        for tri in shapely.constrained_delaunay_triangles(cut).geoms:
            coords = list(shapely.orient_polygons(tri, exterior_cw=True).exterior.coords)[:3]
            edges.append([len(points), len(points) + 1, len(points) + 2])
            points.extend(coords)
    if edges:
        triangles.append(np.asarray(edges))
    return np.asarray(points), np.vstack(triangles)


def bake(cache, output):
    digest = hashlib.sha256()
    for name in sorted(sources()):
        digest.update(name.encode() + b"\0" + hashlib.sha256((cache / name).read_bytes()).digest())
    if digest.hexdigest() != SOURCE_SHA256:
        raise ValueError("GSI imagery or Copernicus elevation differs from the pinned source set")
    lake = json.loads((FIELD / "kyoto_river.json").read_text())
    origin = lake["origin"]
    hole = Polygon([(origin["east_m"] + e, -(origin["north_m"] + n)) for n, e in lake["bank_offsets_ne_m"]])
    elevation = Elevation(cache)
    terrain = Terrain()
    for (radius, zoom), name in zip(RINGS, ("PontochoStreets", "KyotoBasin", "HigashiyamaKitayama")):
        points, triangles = triangulate(radius, hole, 96)
        terrain.ring(name, radius, points, triangles, mosaic(cache, radius, zoom), elevation, zoom)
        hole = box(-radius, -radius, radius, radius)
    candidate = output.with_suffix(".glb.tmp")
    terrain.save(candidate)
    candidate.replace(output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cache", type=Path)
    parser.add_argument("--output", type=Path, default=FIELD / "basin.glb")
    parser.add_argument("--update-trees", action="store_true", help="refresh the aerial-survey tree positions in field.json")
    args = parser.parse_args()
    download(args.cache)
    bake(args.cache, args.output)
    if args.update_trees:
        place_street_trees(args.cache)
