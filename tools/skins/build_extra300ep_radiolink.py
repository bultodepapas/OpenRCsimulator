"""Extra 300 EP "Radiolink T16D": a sponsor livery baked through the stock covering UVs.

The design is evaluated in the aircraft's scene space (glTF axes: +X right wing, +Y up, -Z nose, every node
transform applied) and rasterised through the four delivered covering atlases (Film_Ala, Film_Fuselaje,
Film_Estabilizador and Film_Deriva_Timon) at their stock dimensions. Every face of this model has its own UV
island, so each flank, wing face and fin side carries independently readable artwork. The Radiolink logo is the
unchanged official raster in sources/radiolink-extra-300-ep/ (scaled and projected only; provenance there).

    .tools/visual-venv/bin/python tools/skins/build_extra300ep_radiolink.py
    .tools/visual-venv/bin/python tools/skins/build_extra300ep_radiolink.py --check

`--check` verifies the pinned inputs and compares the four PNGs byte for byte (visual venv: Pillow 12.3.0,
NumPy 2.5.3). The runtime binding is the `radiolink` skin of `extra-300-electric` in
app/data/vehicle_paints.json; geometry, UVs, node names and physics are unchanged.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_vehicle_paints import _node_matrix, read_glb  # noqa: E402  (glTF parsing only)

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "app"
GLB = APP / "assets/aircraft/extra-300-electric/extra-300-electric.glb"
SOURCES = ROOT / "tools/skins/sources/radiolink-extra-300-ep"
LOGO = SOURCES / "radiolink_logo.webp"
FONT = APP / "assets/fonts/NotoSansCJKjp-Regular.otf"
OUT = APP / "assets/vehicle-paints/extra-300-electric"
PINNED = {
    GLB: "037fb66280142a9b8effe70ba99b28d58f8c50393a27deb632c3a5592021baa0",
    LOGO: "b6c11823396545adbe3717620858e204144350ae82265d11ef285c60c422c43d",
    FONT: "68a3fc98800b2a27b371f2fb79991daf3633bd89309d4ffaa6946fd587f375b5",
}
# Stock covering materials and their delivered atlas sizes (width, height).
ATLASES = {
    "wing": ("Film_Ala", (4096, 2048)),
    "fuselage": ("Film_Fuselaje", (4096, 2048)),
    "stab": ("Film_Estabilizador", (2048, 2048)),
    "fin": ("Film_Deriva_Timon", (2048, 1024)),
}


def hex_rgb(value: str) -> np.ndarray:
    value = value.lstrip("#")
    return np.array([int(value[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


# Radiolink red and wordmark charcoal, sampled from the opaque pixels of the official logo; a warm film white.
RED = hex_rgb("#e62227")
CHARCOAL = hex_rgb("#322d2d")
WHITE = hex_rgb("#f4f3ef")
EDGE = 0.00012  # metres: about half a texel of soft edge before the 4x supersampling


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def step(d):
    """0 below zero, 1 above, with an antialiased transition of about one texel."""
    return smoothstep(-EDGE, EDGE, d)


def mix(a, b, t):
    t = np.asarray(t, dtype=np.float64)[..., None]
    return a * (1.0 - t) + b * t


def bilinear(art, u, v):
    """Sample H x W x C artwork at normalised u, v (v = 0 is the top row) with bilinear filtering; edges clamp."""
    rows, cols = art.shape[:2]
    fx = np.clip(u * cols - 0.5, 0.0, cols - 1.0)
    fy = np.clip(v * rows - 0.5, 0.0, rows - 1.0)
    x0 = np.floor(fx).astype(int)
    y0 = np.floor(fy).astype(int)
    x1 = np.minimum(x0 + 1, cols - 1)
    y1 = np.minimum(y0 + 1, rows - 1)
    tx = (fx - x0)[:, None]
    ty = (fy - y0)[:, None]
    top = art[y0, x0] * (1 - tx) + art[y0, x1] * tx
    bottom = art[y1, x0] * (1 - tx) + art[y1, x1] * tx
    return top * (1 - ty) + bottom * ty


def stamp(colour, art, u, v):
    """Composite premultiplied RGBA artwork over `colour` where 0 <= u, v <= 1."""
    hit = (u >= 0) & (u <= 1) & (v >= 0) & (v <= 1)
    if hit.any():
        rgba = bilinear(art, u[hit], v[hit])
        colour[hit] = colour[hit] * (1 - rgba[:, 3:]) + rgba[:, :3]
    return colour


# ---------------------------------------------------------------------------------------------------------------
# Artwork
# ---------------------------------------------------------------------------------------------------------------
def load_logo() -> np.ndarray:
    with Image.open(LOGO) as source:
        logo = np.asarray(source.convert("RGBA"), dtype=np.float64) / 255.0
    logo[..., :3] *= logo[..., 3:]
    return logo


def lettering(text: str, colour: np.ndarray) -> np.ndarray:
    """Premultiplied RGBA lettering cropped to its ink, from the bundled OFL Noto font."""
    font = ImageFont.truetype(str(FONT), 200)
    probe = ImageDraw.Draw(Image.new("L", (8, 8)))
    left, top, right, bottom = probe.textbbox((0, 0), text, font=font, stroke_width=9)
    mask = Image.new("L", (right - left + 8, bottom - top + 8))
    ImageDraw.Draw(mask).text((4 - left, 4 - top), text, fill=255, font=font, stroke_width=9, stroke_fill=255)
    alpha = np.asarray(mask, dtype=np.float64)[..., None] / 255.0
    return np.concatenate([colour * alpha, alpha], axis=2)


def side_decal(colour, p, art, z_nose, z_tail, y_bottom):
    """Artwork on a side face, aspect preserved, reading left to right from both sides (+X sees the nose on its
    right). The face side comes from the sign of X, which is reliable on the fuselage flanks."""
    width = z_tail - z_nose
    height = width * art.shape[0] / art.shape[1]
    u = np.where(p[:, 0] >= 0.0, (z_tail - p[:, 2]) / width, (p[:, 2] - z_nose) / width)
    v = (y_bottom + height - p[:, 1]) / height
    return stamp(colour, art, u, v)


# ---------------------------------------------------------------------------------------------------------------
# Design (scene metres)
# ---------------------------------------------------------------------------------------------------------------
# The flank arc: a circle through the cowl joint whose crest sits above the rear-flank logo, echoing the arc
# over the Radiolink wordmark. It narrows to a point at the fin root.
ARC_CREST_Z, ARC_CREST_Y, ARC_START = 0.40, 0.068, (-0.062, 0.032)
ARC_RADIUS = ((ARC_START[0] - ARC_CREST_Z) ** 2 + (ARC_CREST_Y - ARC_START[1]) ** 2) / (2 * (ARC_CREST_Y - ARC_START[1]))
ARC_WIDTH_NOSE, ARC_END_Z = 0.020, 0.600
# Nose z, tail z, bottom y: ahead of the right flank's pushrod exit (z 0.452-0.474) and aft of z 0.27. Between
# the wing root and z 0.27 the stock UVs shear strongly where the turtle deck begins; Godot's simplified mesh LODs
# interpolate those UVs differently from the full mesh, so fine artwork there wobbles. Keep it out of that band;
# the registry's node_lod_bias (Film_Fuselaje 16) keeps finer LODs so the rest of the flank art stays true.
SHEAR_END_Z = 0.27
FLANK_LOGO = (0.272, 0.447, 0.0165)
# Upper logo: inner |x|, outer |x|, leading-edge-side z. The underside logo sits on a plate outboard of the
# aileron servo hatch (|x| 0.21-0.25, z 0.057-0.102) and inboard of the tip cap.
WING_LOGO = (0.085, 0.405, 0.034)
WING_LOWER_LOGO = (0.272, 0.420, 0.038)
WING_PLATE = (0.262, 0.430, 0.029, 0.0735, 0.008)  # inner/outer |x|, front/back z, corner radius
TIP_X = 0.445


def arc_top(z):
    return ARC_CREST_Y - (ARC_RADIUS - np.sqrt(np.maximum(ARC_RADIUS ** 2 - (z - ARC_CREST_Z) ** 2, 0.0)))


def arc_width(z):
    t = np.clip((z - ARC_START[0]) / (ARC_END_Z - ARC_START[0]), 0.0, 1.0)
    return ARC_WIDTH_NOSE * (1.0 - t) ** 1.25


def belly_line(z):
    # Rises from beneath the wing root to the tail, staying clear of the rear-flank logo.
    return np.interp(z, [-0.07, 0.10, 0.30, 0.45, 0.60], [-0.016, -0.013, -0.003, 0.006, 0.013])


def fuselage(p, logo):
    _, y, z = p.T
    top = arc_top(z)
    colour = mix(WHITE[None].repeat(len(y), 0), CHARCOAL, step(belly_line(z) - y))
    # A fine red pinstripe 2.5 mm above the charcoal belly, aft of the sheared UV band.
    pin = y - belly_line(z) - 0.0025
    colour = mix(colour, RED, step(pin) * (1 - step(pin - 0.0018)) * smoothstep(SHEAR_END_Z, SHEAR_END_Z + 0.02, z) * (1 - smoothstep(0.55, 0.59, z)))
    colour = mix(colour, RED, step(y - (top - arc_width(z))))
    colour = mix(colour, CHARCOAL, step(y - top))
    return side_decal(colour, p, logo, *FLANK_LOGO)


def tip_cap(span, z, tip_x, bulge):
    """Signed distance-like coordinate of a curved wing-tip cap: > 0 outboard of a boundary that bows inboard."""
    return span - (tip_x - bulge * ((z - 0.06) / 0.12) ** 2)


def wing(p, upper, logo):
    x, _, z = p.T
    span = np.abs(x)
    cap = tip_cap(span, z, TIP_X, 0.040)
    colour = np.where(upper[:, None], WHITE, CHARCOAL)
    keyline = np.where(upper[:, None], CHARCOAL, WHITE)
    colour = mix(colour, keyline, step(cap + 0.009))
    colour = mix(colour, RED, step(cap + 0.005))
    # Underside: a white sponsor plate with a red border inside the charcoal.
    x0, x1, z0, z1, radius = WING_PLATE
    dx = np.maximum(np.maximum(x0 + radius - span, span - x1 + radius), 0.0)
    dz = np.maximum(np.maximum(z0 + radius - z, z - z1 + radius), 0.0)
    outside = np.hypot(dx, dz) - radius
    lower = ~upper
    colour[lower] = mix(colour[lower], RED, 1 - step(outside[lower]))
    colour[lower] = mix(colour[lower], WHITE, 1 - step(outside[lower] + 0.003))
    # The logo reads left to right with the leading edge up: seen from above +X runs left to right, seen from
    # below -X does. So the text runs outboard on the upper right and lower left faces and inboard on the others.
    for face, (inner, outer, front) in ((upper, WING_LOGO), (lower, WING_LOWER_LOGO)):
        width = outer - inner
        height = width * logo.shape[0] / logo.shape[1]
        outboard = (x[face] >= 0) == (face is upper)
        u = np.where(outboard, span[face] - inner, outer - span[face]) / width
        colour[face] = stamp(colour[face], logo, u, (z[face] - front) / height)
    return colour


def stab(p, upper):
    x, _, z = p.T
    span = np.abs(x)
    cap = span - (0.170 - 0.020 * ((z - 0.58) / 0.06) ** 2)
    colour = np.where(upper[:, None], WHITE, CHARCOAL)
    keyline = np.where(upper[:, None], CHARCOAL, WHITE)
    colour = mix(colour, keyline, step(cap + 0.007))
    colour = mix(colour, RED, step(cap + 0.004))
    return colour


def fin(p, plus_x, label):
    _, y, z = p.T
    colour = WHITE[None].repeat(len(y), 0)
    # A red arc sweeping up and aft from the fin root, under a charcoal cap that continues the spine.
    sweep = y - (0.060 + 0.95 * (z - 0.49) + 1.6 * (z - 0.49) ** 2)
    colour = mix(colour, RED, step(sweep + 0.030))
    colour = mix(colour, CHARCOAL, step(sweep - 0.012))
    colour = mix(colour, CHARCOAL, step(y - 0.180 - 0.25 * (z - 0.55)))
    # "T16D" on the rudder above the stabiliser (y 0.064), clear of the hinge line at z = 0.592.
    z_nose, z_tail, y_bottom = 0.603, 0.669, 0.080
    width = z_tail - z_nose
    height = width * label.shape[0] / label.shape[1]
    u = np.where(plus_x, (z_tail - z) / width, (z - z_nose) / width)
    v = (y_bottom + height - y) / height
    return stamp(colour, label, u, v)


# ---------------------------------------------------------------------------------------------------------------
# UV-space bake
# ---------------------------------------------------------------------------------------------------------------
def triangles(material: str):
    """Scene-space positions, normals and UVs (T x 3 x C) of every primitive using `material`."""
    doc, accessor = read_glb(GLB)
    names = [m["name"] for m in doc["materials"]]
    pos, nrm, uv, part = [], [], [], []

    def walk(index: int, parent: np.ndarray) -> None:
        node = doc["nodes"][index]
        world = parent @ _node_matrix(node)
        if "mesh" in node:
            normal_matrix = np.linalg.inv(world[:3, :3]).T
            for prim in doc["meshes"][node["mesh"]]["primitives"]:
                attrs = prim["attributes"]
                if "material" not in prim or names[prim["material"]] != material:
                    continue
                tris = accessor(prim["indices"]).reshape(-1).astype(np.int64)
                p = accessor(attrs["POSITION"]).astype(np.float64) @ world[:3, :3].T + world[:3, 3]
                n = accessor(attrs["NORMAL"]).astype(np.float64) @ normal_matrix.T
                n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
                pos.append(p[tris].reshape(-1, 3, 3))
                nrm.append(n[tris].reshape(-1, 3, 3))
                uv.append(accessor(attrs["TEXCOORD_0"]).astype(np.float64)[tris].reshape(-1, 3, 2))
                part.append(np.full(len(tris) // 3, len(part)))
        for child in node.get("children", []):
            walk(child, world)

    for root_index in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        walk(root_index, np.eye(4))
    return np.concatenate(pos), np.concatenate(nrm), np.concatenate(uv), np.concatenate(part)


def rasterize(material: str, size):
    """Per texel: interpolated scene position and normal, the owning part and the covered mask. UVs wrap like
    the sampler. Where faces share texels, the one that faces its atlas axis best (largest |normal| along the
    dominant axis of its part) owns them, so hidden edge faces cannot overwrite visible skin."""
    width, height = size
    pos, nrm, uv, part = triangles(material)
    px = uv * np.array([width, height])
    px -= np.floor(uv.mean(axis=1, keepdims=True)) * np.array([width, height])
    lo = np.floor(px.min(axis=1)).astype(np.int64)
    hi = np.ceil(px.max(axis=1)).astype(np.int64)
    extent = hi - lo + 1
    usable = (extent[:, 0] <= width) & (extent[:, 1] <= height)
    face = nrm.mean(axis=1)
    importance = np.abs(face).max(axis=1)
    hits_index, hits_texel, hits_weight = [], [], []
    buckets = np.stack([np.ceil(np.log2(extent[:, 0])), np.ceil(np.log2(extent[:, 1]))], axis=1).astype(int)
    for key in sorted({tuple(b) for b in buckets[usable]}):
        members = np.flatnonzero(usable & (buckets[:, 0] == key[0]) & (buckets[:, 1] == key[1]))
        bw, bh = 2 ** key[0], 2 ** key[1]
        chunk = max(1, (1 << 21) // (bw * bh))
        gx, gy = np.meshgrid(np.arange(bw) + 0.5, np.arange(bh) + 0.5)
        for start in range(0, len(members), chunk):
            t = members[start:start + chunk]
            xs = lo[t, 0, None, None] + gx[None]
            ys = lo[t, 1, None, None] + gy[None]
            (ax, ay), (bx, by), (cx, cy) = (px[t, k].T[..., None, None] for k in range(3))
            det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            det = np.where(np.abs(det) < 1e-14, np.nan, det)
            w0 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / det
            w1 = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / det
            w2 = 1.0 - w0 - w1
            inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4) & (xs < hi[t, 0, None, None] + 1) \
                & (ys < hi[t, 1, None, None] + 1)
            k, r, c = np.nonzero(inside)
            texel = (np.floor(ys[k, r, c]).astype(np.int64) % height) * width + np.floor(xs[k, r, c]).astype(np.int64) % width
            hits_index.append(t[k])
            hits_texel.append(texel)
            hits_weight.append(np.stack([w0[k, r, c], w1[k, r, c], w2[k, r, c]], axis=1))
    index = np.concatenate(hits_index)
    texel = np.concatenate(hits_texel)
    weight = np.concatenate(hits_weight)
    best = np.full(width * height, -1.0)
    np.maximum.at(best, texel, importance[index])
    keep = importance[index] >= best[texel]
    index, texel, weight = index[keep], texel[keep], weight[keep]
    # Deterministic winner among equals: the last triangle in file order.
    _, last = np.unique(texel[::-1], return_index=True)
    chosen = len(texel) - 1 - last
    index, texel, weight = index[chosen], texel[chosen], weight[chosen]
    position = np.zeros((width * height, 3))
    normal = np.zeros((width * height, 3))
    owner = np.full(width * height, -1, dtype=np.int64)
    position[texel] = np.einsum("nk,nkc->nc", weight, pos[index])
    n = np.einsum("nk,nkc->nc", weight, nrm[index])
    normal[texel] = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    owner[texel] = part[index]
    covered = owner >= 0
    return (position.reshape(height, width, 3), normal.reshape(height, width, 3),
            owner.reshape(height, width), covered.reshape(height, width))


def gradients(position, owner, covered, limit=0.002):
    """Scene-space change per texel along x and y, from neighbours on the same part (forward, else backward)."""
    out = []
    for axis in (1, 0):
        forward = np.roll(position, -1, axis) - position
        backward = position - np.roll(position, 1, axis)
        same_f = covered & np.roll(covered, -1, axis) & (np.roll(owner, -1, axis) == owner)
        same_b = covered & np.roll(covered, 1, axis) & (np.roll(owner, 1, axis) == owner)
        same_f &= np.linalg.norm(forward, axis=2) < limit
        same_b &= np.linalg.norm(backward, axis=2) < limit
        out.append(np.where(same_f[..., None], forward, np.where(same_b[..., None], backward, 0.0)))
    return out


def dilate(image: np.ndarray, covered: np.ndarray, passes: int) -> np.ndarray:
    """Bleed island colours outward (wrapping like the sampler) so mipmaps never sample the background."""
    image = image.copy()
    covered = covered.copy()
    for _ in range(passes):
        total = np.zeros_like(image)
        count = np.zeros(covered.shape)
        for axis, shift in ((0, 1), (0, -1), (1, 1), (1, -1)):
            total += np.roll(image * covered[..., None], shift, axis)
            count += np.roll(covered, shift, axis)
        grow = (~covered) & (count > 0)
        image[grow] = total[grow] / count[grow][:, None]
        covered |= grow
    return image


def bake(atlas: str, logo: np.ndarray, label: np.ndarray) -> Image.Image:
    material, size = ATLASES[atlas]
    width, height = size
    position, _normal, owner, covered = rasterize(material, size)
    dx, dy = gradients(position, owner, covered)
    rows = np.arange(height)[:, None].repeat(width, 1)
    cols = np.arange(width)[None, :].repeat(height, 0)
    colour = np.zeros((height, width, 3))
    for start in range(0, height, 256):
        block = slice(start, start + 256)
        hit = covered[block]
        p, gx, gy = position[block][hit], dx[block][hit], dy[block][hit]
        # The wing and stabiliser atlases keep the upper faces in their top half; the fin keeps +X on the right.
        upper = rows[block][hit] < height // 2
        plus_x = cols[block][hit] >= width // 2
        total = np.zeros((len(p), 3))
        for ox, oy in ((-0.25, -0.25), (0.25, -0.25), (-0.25, 0.25), (0.25, 0.25)):
            sample = p + gx * ox + gy * oy
            if atlas == "fuselage":
                total += fuselage(sample, logo)
            elif atlas == "wing":
                total += wing(sample, upper, logo)
            elif atlas == "stab":
                total += stab(sample, upper)
            else:
                total += fin(sample, plus_x, label)
        colour[block][hit] = total / 4.0
    colour = dilate(colour, covered, 12)
    colour[~covered & (colour.sum(axis=2) == 0)] = WHITE
    return Image.fromarray(np.clip(colour * 255.0 + 0.5, 0, 255).astype(np.uint8))


def encode(image: Image.Image) -> bytes:
    buffer = io.BytesIO()
    image.save(buffer, "PNG", optimize=True)
    return buffer.getvalue()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify the committed textures byte for byte")
    parser.add_argument("--only", choices=sorted(ATLASES), action="append", help="limit to these atlases")
    args = parser.parse_args()
    for path, expected in PINNED.items():
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise SystemExit(f"Unexpected source bytes: {path.relative_to(ROOT)}")
    logo = load_logo()
    label = lettering("T16D", CHARCOAL)
    stale = []
    for atlas in args.only or ATLASES:
        target = OUT / f"radiolink_{atlas}.png"
        data = encode(bake(atlas, logo, label))
        if args.check:
            if not target.exists() or target.read_bytes() != data:
                stale.append(target.relative_to(ROOT).as_posix())
            print(f"{target.name}: {'stale' if stale and stale[-1].endswith(target.name) else 'verified'}")
        else:
            OUT.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            print(f"{target.name}: built ({len(data)} bytes)")
    if stale:
        print("Stale Radiolink textures: " + ", ".join(stale), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
