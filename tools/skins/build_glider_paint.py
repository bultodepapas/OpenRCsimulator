"""Bake Classic Red and the shared film relief onto the original Soaring Trainer UVs."""
import argparse
import json

import numpy as np
from PIL import Image

from build_vehicle_paints import APP, bake_scene, dilate, encode, read_glb

MODEL = APP / "assets/aircraft/glider-trainer/trainer.glb"
DEST = APP / "assets/vehicle-paints/glider-trainer"
REGISTRY = APP / "data/vehicle_paints.json"
SIZE = 2048
# OpenRC's Classic Red palette, app/aircraft/ugly_stik_appearance.gd.
RED, SILVER, BLACK = (176, 14, 40), (184, 183, 179), (17, 18, 22)
WHITE = (246, 241, 222)


def cross(rgb, u, v):
    """Flared arms with a narrow ivory keyline, in local half-widths."""
    a, b = np.maximum(abs(u), abs(v)), np.minimum(abs(u), abs(v))
    edge = np.maximum(a - 1, b - (.15 + .39*a*a))
    rgb[edge < .055] = WHITE
    rgb[edge <= 0] = BLACK


def paint(part, points, normals):
    x, y, z = points.T
    s = abs(x)
    rgb = np.full(points.shape, RED, dtype=np.float32)
    height = np.zeros(len(s), dtype=np.float32)
    if part == "wing":
        # Rest-space bands run continuously over the control gap.
        chord = .245 - .110*s/.9
        t = (z - .075*s/.9)/chord
        upper = normals[:, 1] >= 0
        field = abs(s-.636)
        rgb[field < .137] = BLACK
        rgb[field < .131] = SILVER
        rgb[(field < .128) & ~upper] = BLACK
        rgb[(field < .075) & ~upper] = WHITE
        rgb[(s > .807) & (s < .826)] = BLACK
        rgb[(s > .829) & (s < .837)] = WHITE
        rgb[(t < .055) & (s < .499)] = BLACK
        rgb[(t >= .055) & (t < .075) & (s < .499)] = WHITE
        rgb[(s < .078) & (s > .064)] = BLACK
        # Keep the cross square in plan despite the tapered wing.
        cross(rgb, (s-.636)/.060, np.where(upper, (z-.137)/.060, 4))
        # Translucent-looking rib shadows and a raised film lap, entirely opaque.
        rib = np.cos(2*np.pi*s/.066)
        height = (.16*rib + .47*np.exp(12*(rib-1))) * np.clip((t-.12)*12, 0, 1)
        height += .42*np.exp(-((t-.27)/.014)**2)
        rgb *= (1-.04*(rib+1)*.5)[:, None]
        # Underwing hardware lies on the inboard side of the recognition band.
        fittings = (abs(s-.47) < .018) & (y < .021) & (z > .108)
        rgb[fittings] = (70, 72, 78)
    elif part == "fin":
        rgb[:] = SILVER
        rgb[(y < .046) | (y > .176)] = BLACK
        rgb[(y < .040) | (y > .182)] = RED
        cross(rgb, (z-.756)/.049, (y-.109)/.049)
    elif part == "tail":
        rgb[(s > .174) & (s < .240)] = BLACK
        rgb[(s > .181) & (s < .233)] = SILVER
        rgb[(s < .174) & (normals[:, 1] < 0)] = BLACK
        height = .20*np.cos(2*np.pi*s/.053)
    elif part == "core":
        stripe = y - .038*z + .029
        rgb[stripe < .004] = BLACK
        rgb[(stripe > -.002) & (stripe < .0015)] = WHITE
        rgb[z < -.229] = BLACK
        rgb[z < -.235] = RED
        rgb[(s < .006) & (z > 0) & (z < .235) & (y > .014)] = BLACK
        rgb[(y > .024) & (s < .005) & ((abs(z-.035) < .005) | (abs(z-.155) < .005))] = SILVER
    return rgb, height


GROUPS = {
    "wing": [prefix + side for prefix in ("Inner_", "Outer_", "Tip_", "aileron_")
             for side in ("left", "right")],
    "tail": ["Stabilizer", "Elevator_left", "Elevator_right"],
    "fin": ["Fin", "Rudder"],
    "core": ["Pod_and_boom", "Wing_saddle", "Belly_runner"],
}


def check_model():
    doc, _ = read_glb(MODEL)
    nodes = {node["name"] for node in doc["nodes"] if "mesh" in node}
    assert nodes == {name for group in GROUPS.values() for name in group} | {"Cockpit"}


def bake():
    check_model()
    rgb = np.full((SIZE, SIZE, 3), RED, dtype=np.float32)
    relief = np.zeros((SIZE, SIZE, 1), dtype=np.float32)
    covered = np.zeros((SIZE, SIZE), dtype=bool)
    for part, names in GROUPS.items():
        pos, normal, materials, mask = bake_scene(MODEL, ["Satin"], (SIZE, SIZE), mesh_nodes=names)
        assert mask.any(), part
        rgb[mask], relief[mask, 0] = paint(part, pos[mask], normal[mask])
        covered |= mask
        del pos, normal, materials
    colour = Image.fromarray(dilate(rgb, covered, 7).astype(np.uint8))
    # Compact relief for both finishes. Bleed before differencing so atlas
    # boundaries never become embossed seams. Frequency is in UV texels.
    film = dilate(relief, covered, 6)[:, :, 0]
    film = np.asarray(Image.fromarray(film).resize((1024, 1024), Image.Resampling.BOX))
    v, u = np.indices(film.shape, dtype=np.float32)
    grain = .018*np.sin(.63*u + .41*v)*np.sin(.53*v - .37*u)
    dy, dx = np.gradient(film + grain)
    tangent = np.stack((-dx, dy, np.ones_like(dx)), axis=-1)
    tangent /= np.linalg.norm(tangent, axis=2, keepdims=True)
    bump = Image.fromarray(np.rint(127.5*(1+tangent)).astype(np.uint8))
    gloss = Image.fromarray(np.clip(79 + 42*film + 175*grain, 42, 145).astype(np.uint8))
    return {
        "classic_red_high.png": colour,
        "classic_red.png": colour.resize((1024, 1024), Image.Resampling.LANCZOS),
        "film_normal.png": bump,
        "film_roughness.png": gloss,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    maps = bake()
    if not args.check:
        DEST.mkdir(parents=True, exist_ok=True)
    for name, image in maps.items():
        path = DEST / name
        data = encode(image, ".png")
        if args.check:
            if data != path.read_bytes():
                raise SystemExit(f"Stale texture: {name}")
        else:
            path.write_bytes(data)
    key = "res://assets/vehicle-paints/glider-trainer/film_roughness.png"
    mean = float(np.asarray(maps["film_roughness.png"]).mean()/255)
    text = REGISTRY.read_text(encoding="utf-8")
    old = json.loads(text)["detail_map_means"][key]
    if old != mean:
        if args.check:
            raise SystemExit("Stale film roughness mean")
        # Preserve unrelated paint recipes and their formatting.
        entry = f'"{key}": {old}'
        if text.count(entry) != 1:
            raise SystemExit("Expected a single glider film mean in the paint registry")
        REGISTRY.write_text(text.replace(entry, f'"{key}": {mean}'), encoding="utf-8")
    print("Glider textures", len(maps), "film mean", mean)


if __name__ == "__main__":
    main()
