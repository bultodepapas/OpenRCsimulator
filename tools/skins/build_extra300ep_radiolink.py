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
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageStat

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_vehicle_paints import _node_matrix, read_glb  # noqa: E402  (glTF parsing only)

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "app"
GLB = APP / "assets/aircraft/extra-300-electric/extra-300-electric.glb"
SOURCES = ROOT / "tools/skins/sources/radiolink-extra-300-ep"
LOGO = SOURCES / "radiolink_logo.webp"
DARK_LOGO = SOURCES / "radiolink-logo600.jpg"  # white wordmark and red arc on black
FONT = APP / "assets/fonts/NotoSansCJKjp-Regular.otf"
OUT = APP / "assets/vehicle-paints/extra-300-electric"
REGISTRY = APP / "data/vehicle_paints.json"
PINNED = {
    GLB: "037fb66280142a9b8effe70ba99b28d58f8c50393a27deb632c3a5592021baa0",
    LOGO: "b6c11823396545adbe3717620858e204144350ae82265d11ef285c60c422c43d",
    DARK_LOGO: "94767feb27ac607aba7dbfea43e3e9649fc4ce1229968a783853c8f9a0af85b0",
    FONT: "68a3fc98800b2a27b371f2fb79991daf3633bd89309d4ffaa6946fd587f375b5",
}
# Stock covering materials and their delivered atlas sizes (width, height).
ATLASES = {
    "wing": ("Film_Ala", (4096, 2048)),
    "fuselage": ("Film_Fuselaje", (4096, 2048)),
    "stab": ("Film_Estabilizador", (2048, 2048)),
    "fin": ("Film_Deriva_Timon", (2048, 1024)),
}
# VQ-02-SK3a: each trial changes exactly one map, outside the checkout.
TRIALS = {
    "fin": ("fin", (4096, 2048), "radiolink_fin_albedo_high.png"),
    "satin": ("fuselage", (1024, 512), "radiolink_fuselage_roughness.png"),
}
SATIN = 0.36
GLOSS_SAMPLE = 0.12 / SATIN  # Film_Fuselaje's GLB roughness, encoded as 85/255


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


def load_dark_logo() -> np.ndarray:
    """The square white-on-black logo with only its empty black margin trimmed (the mark spans x 12-598,
    y 253-346 of 600 x 600). Pixel values are unchanged; stamp_keyed lets the black field merge with charcoal."""
    with Image.open(DARK_LOGO) as source:
        return np.asarray(source.convert("RGB").crop((8, 249, 600, 351)), dtype=np.float64) / 255.0


def stamp_keyed(colour, art, u, v):
    """Composite a black-background RGB logo over `colour`: each pixel's brightest channel is its coverage, so
    white and red stay as drawn while the black field and its antialiased edges become the underlying paint."""
    hit = (u >= 0) & (u <= 1) & (v >= 0) & (v <= 1)
    if hit.any():
        rgb = bilinear(art, u[hit], v[hit])
        colour[hit] = rgb + (1 - rgb.max(axis=1, keepdims=True)) * colour[hit]
    return colour


def lettering(text: str, colour: np.ndarray, outline: np.ndarray, scale: int = 1) -> np.ndarray:
    """Premultiplied RGBA lettering with a thin outline, cropped to its ink, from the bundled OFL Noto font."""
    font = ImageFont.truetype(str(FONT), 200)
    probe = ImageDraw.Draw(Image.new("L", (8, 8)))
    left, top, right, bottom = probe.textbbox((0, 0), text, font=font, stroke_width=17)
    # Keep the original aspect and scene-space placement, even when the font hinting changes.
    size = ((right - left + 8) * scale, (bottom - top + 8) * scale)
    if scale != 1:
        font = font.font_variant(size=200 * scale)
    masks = []
    for stroke in (17, 7):
        mask = Image.new("L", size)
        ImageDraw.Draw(mask).text(((4 - left) * scale, (4 - top) * scale), text, fill=255, font=font,
                                  stroke_width=stroke * scale, stroke_fill=255)
        masks.append(np.asarray(mask, dtype=np.float64)[..., None] / 255.0)
    rim, ink = masks
    rgb = outline * (rim - ink) + colour * ink
    return np.concatenate([rgb, rim], axis=2)


def side_decal(colour, p, art, z_nose, z_tail, y_bottom):
    """Artwork on a side face, aspect preserved, reading left to right from both sides (+X sees the nose on its
    right). The face side comes from the sign of X, which is reliable on the fuselage flanks."""
    width = z_tail - z_nose
    height = width * art.shape[0] / art.shape[1]
    u = np.where(p[:, 0] >= 0.0, (z_tail - p[:, 2]) / width, (p[:, 2] - z_nose) / width)
    v = (y_bottom + height - p[:, 1]) / height
    return stamp(colour, art, u, v)


# ---------------------------------------------------------------------------------------------------------------
# Design (scene metres): "Signal Sweep"
# ---------------------------------------------------------------------------------------------------------------
# The wings and stabiliser carry the fuselage's graphic logic: one bold red diagonal band per surface, edged like
# the fuselage wedge, from the tip-cap leading edge back to the root trailing edge, with one thin parallel band
# behind it. The large Radiolink logo sits on the clean field ahead of the band on both faces. No radial geometry.
# Bands are lines in plan view through (|x|, z) points; offsets are perpendicular, positive aft.
WING_BAND = ((0.425, 0.024), (0.050, 0.250))  # 31 degrees from the span axis
STAB_BAND = ((0.165, 0.540), (0.015, 0.631))  # parallel to the wing band
WING_BAND_HALF, WING_THIN_OFFSET, WING_THIN_HALF = 0.019, 0.042, 0.0055
STAB_BAND_HALF, STAB_THIN_OFFSET, STAB_THIN_HALF = 0.010, 0.024, 0.0035
TIP_X = 0.445
# Wing logos: inner |x|, outer |x|, leading-edge-side z. Outboard of the fuselage, ahead of the band, and on the
# underside ahead of the aileron servo hatch (|x| 0.21-0.25, z >= 0.057). Every face has its own UV island.
WING_LOGO = (0.075, 0.300, 0.016)
WING_LOWER_LOGO = (0.080, 0.290, 0.0155)
# Hero flank wordmark, nose z, tail z, bottom y: 0.177 m (27 % of the 0.65 m fuselage), mid-height on the flat
# flank between the wing root and the right flank's pushrod exit (z 0.452-0.474). The stock fuselage UVs shear
# along the body, most where the turtle deck begins (z 0.24-0.27) and around the exits; Godot's simplified mesh
# LODs bend lettering there. The registry's node_lod_bias (Film_Fuselaje 32) keeps it straight in 1080p renders
# at Home framing; at 16 and 24 the right flank's "k" (shear band) and "R" (pushrod exit) still bent.
FLANK_LOGO = (0.272, 0.449, 0.0165)
# The wedge: one bold red band from the cowl joint, under the cockpit sill and above the wordmark, that rises into
# the fin stripe on the same curve. Knots are (z, y) on the flanks; a white separator sits above it against the
# charcoal deck and a charcoal edge below it against the white field.
WEDGE_TOP = ((-0.061, 0.05, 0.115, 0.245, 0.30, 0.47), (0.044, 0.052, 0.0565, 0.0560, 0.065, 0.068))
WEDGE_BOTTOM = ((-0.061, 0.10, 0.22, 0.28, 0.47), (0.006, 0.031, 0.046, 0.0525, 0.055))
SEPARATOR = 0.0028  # white line between red and charcoal
KEYLINE = 0.0024  # charcoal edge between red and white
# "T16D" in red on the white rudder above the stabiliser, clear of the hinge line at z = 0.592.
T16D = (0.601, 0.668, 0.072)


def pchip(x, xs, ys):
    """Monotone cubic interpolation through knots (Fritsch-Carlson), held flat outside them."""
    xs = np.asarray(xs, dtype=np.float64)
    ys = np.asarray(ys, dtype=np.float64)
    h = np.diff(xs)
    delta = np.diff(ys) / h
    slope = np.zeros_like(ys)
    for i in range(1, len(xs) - 1):
        if delta[i - 1] * delta[i] > 0:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            slope[i] = (w1 + w2) / (w1 / delta[i - 1] + w2 / delta[i])
    slope[0], slope[-1] = delta[0], delta[-1]
    x = np.clip(x, xs[0], xs[-1])
    i = np.clip(np.searchsorted(xs, x) - 1, 0, len(xs) - 2)
    t = (x - xs[i]) / h[i]
    return ((2 * t ** 3 - 3 * t ** 2 + 1) * ys[i] + (t ** 3 - 2 * t ** 2 + t) * h[i] * slope[i]
            + (-2 * t ** 3 + 3 * t ** 2) * ys[i + 1] + (t ** 3 - t ** 2) * h[i] * slope[i + 1])


def smooth_max(a, b, k):
    t = np.clip(0.5 + 0.5 * (a - b) / k, 0.0, 1.0)
    return b + (a - b) * t + k * t * (1 - t)


def fin_curve(z):
    return 0.95 * (z - 0.49) + 1.6 * (z - 0.49) ** 2


def stripe(y, z):
    """Lower and upper edge of the red wedge at (z): the flank wedge joined to the fin stripe."""
    lower = smooth_max(pchip(z, *WEDGE_BOTTOM), 0.030 + fin_curve(z), 0.006)
    upper = smooth_max(pchip(z, *WEDGE_TOP), 0.072 + fin_curve(z), 0.008)
    return lower, upper


def banded(colour, y, lower, upper):
    """White below, charcoal edge, red wedge, white separator, charcoal above."""
    colour = mix(colour, CHARCOAL, step(y - (lower - KEYLINE)))
    colour = mix(colour, RED, step(y - lower))
    colour = mix(colour, WHITE, step(y - upper))
    return mix(colour, CHARCOAL, step(y - upper - SEPARATOR))


def belly_line(z):
    # Follows the lower corner of the flat flank, below the wordmark, and rises to the tail.
    return pchip(z, (-0.07, 0.10, 0.26, 0.38, 0.46, 0.52, 0.60), (-0.016, -0.013, -0.009, -0.0035, -0.002, 0.0, 0.008))


def fuselage(p, logo):
    _, y, z = p.T
    lower, upper = stripe(y, z)
    belly = step(belly_line(z) - y)
    colour = banded(WHITE[None].repeat(len(y), 0), y, lower, upper)
    colour = mix(colour, CHARCOAL, belly)
    # A white ring at the cowl joint wherever charcoal would meet the red cowl.
    charcoal = np.maximum(belly, step(y - upper - SEPARATOR))
    colour = mix(colour, WHITE, charcoal * (1 - step(z + 0.0582)))
    return side_decal(colour, p, logo, *FLANK_LOGO)


def fuselage_roughness(p):
    """Satin only on the red sweep. Share the colour artwork's curves and antialiased edges."""
    _, y, z = p.T
    lower, upper = stripe(y, z)
    wedge = step(y - lower) * (1.0 - step(y - upper))
    return (GLOSS_SAMPLE + (1.0 - GLOSS_SAMPLE) * wedge)[:, None]


def tip_cap(span, z, tip_x, bulge):
    """Signed distance-like coordinate of a curved wing-tip cap: > 0 outboard of a boundary that bows inboard."""
    return span - (tip_x - bulge * ((z - 0.06) / 0.12) ** 2)


def band_offset(span, z, line):
    """Perpendicular plan-view distance from a band's centre line, positive aft."""
    (x0, z0), (x1, z1) = line
    tx, tz = x1 - x0, z1 - z0
    return ((span - x0) * tz - (z - z0) * tx) / np.hypot(tx, tz)


def bands(colour, d, half, thin_offset, thin_half, edge_colour):
    """The bold band and its thin aft companion, both red with edges in `edge_colour`."""
    for centre, width in ((0.0, half), (thin_offset, thin_half)):
        distance = np.abs(d - centre)
        colour = mix(colour, edge_colour, 1 - step(distance - width - KEYLINE))
        colour = mix(colour, RED, 1 - step(distance - width))
    return colour


def wing(p, upper, logo, dark_logo):
    x, _, z = p.T
    span = np.abs(x)
    cap = tip_cap(span, z, TIP_X, 0.040)
    colour = np.where(upper[:, None], WHITE, CHARCOAL)
    edge = np.where(upper[:, None], CHARCOAL, WHITE)
    d = band_offset(span, z, WING_BAND)
    for face in (upper, ~upper):
        if face.any():
            colour[face] = bands(colour[face], d[face], WING_BAND_HALF, WING_THIN_OFFSET, WING_THIN_HALF, edge[face][0])
    colour = mix(colour, edge, step(cap + 0.009))
    colour = mix(colour, RED, step(cap + 0.005))
    # The logo reads left to right with the leading edge up: seen from above +X runs left to right, seen from
    # below -X does. So the text runs outboard on the upper right and lower left faces and inboard on the others.
    lower = ~upper
    for face, art, (inner, outer, front), place in ((upper, logo, WING_LOGO, stamp), (lower, dark_logo, WING_LOWER_LOGO, stamp_keyed)):
        if not face.any():
            continue
        width = outer - inner
        height = width * art.shape[0] / art.shape[1]
        outboard = (x[face] >= 0) == (face is upper)
        u = np.where(outboard, span[face] - inner, outer - span[face]) / width
        colour[face] = place(colour[face], art, u, (z[face] - front) / height)
    return colour


def stab(p, upper):
    x, _, z = p.T
    span = np.abs(x)
    cap = span - (0.170 - 0.020 * ((z - 0.58) / 0.06) ** 2)
    colour = np.where(upper[:, None], WHITE, CHARCOAL)
    edge = np.where(upper[:, None], CHARCOAL, WHITE)
    d = band_offset(span, z, STAB_BAND)
    for face in (upper, ~upper):
        if face.any():
            colour[face] = bands(colour[face], d[face], STAB_BAND_HALF, STAB_THIN_OFFSET, STAB_THIN_HALF, edge[face][0])
    colour = mix(colour, edge, step(cap + 0.007))
    colour = mix(colour, RED, step(cap + 0.004))
    return colour


def fin(p, plus_x, label):
    _, y, z = p.T
    colour = banded(WHITE[None].repeat(len(y), 0), y, 0.030 + fin_curve(z), 0.072 + fin_curve(z))
    colour = mix(colour, CHARCOAL, step(y - 0.180 - 0.25 * (z - 0.55)))
    z_nose, z_tail, y_bottom = T16D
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


def rasterize(data, size, first_row, rows):
    """Per texel: interpolated scene position, the owning part and the covered mask. UVs wrap like
    the sampler. Where faces share texels, the one that faces its atlas axis best (largest |normal| along the
    dominant axis of its part) owns them, so hidden edge faces cannot overwrite visible skin."""
    width, height = size
    pos, nrm, uv, part = data
    px = uv * np.array([width, height])
    px -= np.floor(uv.mean(axis=1, keepdims=True)) * np.array([width, height])
    lo = np.floor(px.min(axis=1)).astype(np.int64)
    hi = np.ceil(px.max(axis=1)).astype(np.int64)
    extent = hi - lo + 1
    usable = (extent[:, 0] <= width) & (extent[:, 1] <= height)
    # Both the triangle box and the requested strip can cross the UV seam.
    usable &= ((lo[:, 1] - first_row) % height < rows) | ((first_row - lo[:, 1]) % height < extent[:, 1])
    face = nrm.mean(axis=1)
    importance = np.abs(face).max(axis=1)
    hits_index, hits_texel, hits_weight = [], [], []
    buckets = np.stack([np.ceil(np.log2(extent[:, 0])), np.ceil(np.log2(extent[:, 1]))], axis=1).astype(int)
    for key in sorted({tuple(b) for b in buckets[usable]}):
        members = np.flatnonzero(usable & (buckets[:, 0] == key[0]) & (buckets[:, 1] == key[1]))
        bw, bh = 2 ** key[0], 2 ** key[1]
        chunk = max(1, (1 << 18) // (bw * min(bh, rows)))
        gx = np.arange(bw)[None, :] + 0.5
        gy = np.arange(min(bh, rows))[:, None] + 0.5
        for start in range(0, len(members), chunk):
            t = members[start:start + chunk]
            xs = lo[t, 0, None, None] + gx[None]
            ys = lo[t, 1, None, None] + gy[None]
            if bh > rows:
                ys = first_row + gy[None]
                ys = lo[t, 1, None, None] + (ys - lo[t, 1, None, None]) % height
            (ax, ay), (bx, by), (cx, cy) = (px[t, k].T[..., None, None] for k in range(3))
            det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            det = np.where(np.abs(det) < 1e-14, np.nan, det)
            w0 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / det
            w1 = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / det
            w2 = 1.0 - w0 - w1
            inside = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4) & (xs < hi[t, 0, None, None] + 1) \
                & (ys < hi[t, 1, None, None] + 1)
            local_y = (np.floor(ys).astype(np.int64) - first_row) % height
            k, r, c = np.nonzero(inside & (local_y < rows))
            texel = local_y[k, r, 0] * width + (lo[t[k], 0] + c) % width
            hits_index.append(t[k])
            hits_texel.append(texel)
            hits_weight.append(np.stack([w0[k, r, c], w1[k, r, c], w2[k, r, c]], axis=1))
    if not hits_index:
        return np.zeros((rows, width, 3)), np.full((rows, width), -1), np.zeros((rows, width), bool)
    index = np.concatenate(hits_index)
    texel = np.concatenate(hits_texel)
    weight = np.concatenate(hits_weight)
    best = np.full(width * rows, -1.0)
    np.maximum.at(best, texel, importance[index])
    keep = importance[index] >= best[texel]
    index, texel, weight = index[keep], texel[keep], weight[keep]
    # Deterministic winner among equals: the last triangle in file order.
    _, last = np.unique(texel[::-1], return_index=True)
    chosen = len(texel) - 1 - last
    index, texel, weight = index[chosen], texel[chosen], weight[chosen]
    position = np.zeros((width * rows, 3))
    owner = np.full(width * rows, -1, dtype=np.int64)
    position[texel] = np.einsum("nk,nkc->nc", weight, pos[index])
    owner[texel] = part[index]
    covered = owner >= 0
    return position.reshape(rows, width, 3), owner.reshape(rows, width), covered.reshape(rows, width)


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


def bake(atlas: str, logo: np.ndarray | None = None, dark_logo: np.ndarray | None = None,
         label: np.ndarray | None = None, *, size=None, satin=False, strip_rows=96) -> Image.Image:
    material, stock_size = ATLASES[atlas]
    size = size or stock_size
    width, height = size
    data = triangles(material)
    result = Image.new("L" if satin else "RGB", size)
    # Twelve bleed passes plus one gradient neighbour on each side make
    # cropped strips identical to the full bake, including across the seam.
    pad = 13 if height > strip_rows + 26 else 0
    for y in range(0, height, strip_rows if pad else height):
        count = min(strip_rows, height - y) if pad else height
        band = _bake_strip(data, size, y - pad, count + 2 * pad, atlas, logo, dark_logo, label, satin)
        result.paste(band.crop((0, pad, width, pad + count)), (0, y))
    return result


def _bake_strip(data, size, first_row, height, atlas, logo, dark_logo, label, satin):
    width, full_height = size
    position, owner, covered = rasterize(data, size, first_row, height)
    dx, dy = gradients(position, owner, covered)
    rows = ((np.arange(height) + first_row) % full_height)[:, None].repeat(width, 1)
    cols = np.arange(width)[None, :].repeat(height, 0)
    channels = 1 if satin else 3
    colour = np.zeros((height, width, channels))
    for start in range(0, height, 256):
        block = slice(start, start + 256)
        hit = covered[block]
        p, gx, gy = position[block][hit], dx[block][hit], dy[block][hit]
        # The wing and stabiliser atlases keep the upper faces in their top half; the fin keeps +X on the right.
        upper = rows[block][hit] < full_height // 2
        plus_x = cols[block][hit] >= width // 2
        total = np.zeros((len(p), channels))
        for ox, oy in ((-0.25, -0.25), (0.25, -0.25), (-0.25, 0.25), (0.25, 0.25)):
            sample = p + gx * ox + gy * oy
            if satin:
                total += fuselage_roughness(sample)
            elif atlas == "fuselage":
                total += fuselage(sample, logo)
            elif atlas == "wing":
                total += wing(sample, upper, logo, dark_logo)
            elif atlas == "stab":
                total += stab(sample, upper)
            else:
                total += fin(sample, plus_x, label)
        colour[block][hit] = total / 4.0
    colour = dilate(colour, covered, 12)
    colour[~covered & (colour.sum(axis=2) == 0)] = GLOSS_SAMPLE if satin else WHITE
    if satin:
        colour = colour[..., 0]
    return Image.fromarray(np.clip(colour * 255.0 + 0.5, 0, 255).astype(np.uint8))


def encode(image: Image.Image) -> bytes:
    buffer = io.BytesIO()
    image.save(buffer, "PNG", optimize=True)
    return buffer.getvalue()


def write_trial(trial: str, output: Path) -> None:
    """Prepare one disposable project's texture and complete VehiclePaint registry in fresh scratch."""
    if output.is_symlink() or output.resolve().is_relative_to(ROOT):
        raise ValueError("Trials require a new directory outside the checkout")
    output = output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    atlas, size, filename = TRIALS[trial]
    registry = json.loads(REGISTRY.read_bytes())
    family = registry["vehicles"]["extra-300-electric"]
    skin, = (item for item in family["skins"] if item["id"] == "radiolink")
    binding = skin["materials"][ATLASES[atlas][0]]
    resource = "res://" + (OUT / filename).relative_to(APP).as_posix()
    if trial == "fin":
        image = bake(atlas, label=lettering("T16D", RED, WHITE, scale=2), size=size)
        binding["high_albedo_texture"] = resource
    else:
        image = bake(atlas, size=size, satin=True)
        binding.update(roughness_texture=resource, roughness=SATIN)
        # Low multiplies the normalized mean of all quantized texels, including padding, by roughness.
        registry["detail_map_means"][resource] = ImageStat.Stat(image).mean[0] / 255.0
    data = encode(image)
    candidate = (json.dumps(registry, ensure_ascii=False, indent="\t") + "\n").encode()
    receipt = {
        "trial": trial, "filename": filename, "width": image.width, "height": image.height,
        "sha256": hashlib.sha256(data).hexdigest(),
        "registry_sha256": hashlib.sha256(candidate).hexdigest(),
        "stock_sha256": {path.name: hashlib.sha256(path.read_bytes()).hexdigest()
                         for path in (OUT / f"radiolink_{name}.png" for name in ATLASES)},
    }
    (output / filename).write_bytes(data)
    (output / REGISTRY.name).write_bytes(candidate)
    (output / "trial.json").write_bytes((json.dumps(receipt, indent=2) + "\n").encode())
    print(f"{output / filename}: trial ({len(data)} bytes)")


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="verify the committed textures byte for byte")
    parser.add_argument("--only", choices=sorted(ATLASES), action="append", help="limit to these atlases")
    parser.add_argument("--trial", choices=sorted(TRIALS), help="generate one experimental binding in scratch")
    parser.add_argument("--trial-dir", type=Path, help="new external directory for this trial")
    args = parser.parse_args(argv)
    if args.trial or args.trial_dir:
        if not args.trial or not args.trial_dir or args.only or args.check:
            parser.error("Use --trial and --trial-dir together, without --only or --check")
    for path, expected in PINNED.items():
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise SystemExit(f"Unexpected source bytes: {path.relative_to(ROOT)}")
    if args.trial:
        try:
            write_trial(args.trial, args.trial_dir)
        except (FileExistsError, ValueError) as error:
            parser.error(str(error))
        return 0
    logo = load_logo()
    dark_logo = load_dark_logo()
    label = lettering("T16D", RED, WHITE)
    stale = []
    for atlas in args.only or ATLASES:
        target = OUT / f"radiolink_{atlas}.png"
        data = encode(bake(atlas, logo, dark_logo, label))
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
