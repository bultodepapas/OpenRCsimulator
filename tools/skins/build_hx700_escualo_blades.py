"""Bake Escualo Negro's composite blades and polished metal inlays on the HX-700 radial UVs."""
import argparse
import hashlib

import numpy as np
from PIL import Image

from build_vehicle_paints import OUT, encode, hex_rgb, mix, smoothstep


def blade(tail):
    width, height = (512, 192) if tail else (1536, 256)
    v, span = np.mgrid[:height, :width].astype(np.float64)
    span = (span + .5) / width
    v = (v + .5) / height
    chord = abs(2 * v - 1)  # fold the polish around the leading edge
    # Black 2x2 twill in resin. V is periodic at the trailing edge; the shorter
    # tail blade contains fewer tows to keep their apparent physical pitch.
    pitch_u, pitch_v = (30, 12) if tail else (152, 28)
    warp = span * pitch_u + v * pitch_v
    weft = span * pitch_u - v * pitch_v
    over = (np.floor(warp) - np.floor(weft)) % 4 < 2
    transverse = np.where(over, warp, weft) % 1
    crown = np.sin(np.pi * transverse) ** 0.8
    tow = crown * np.where(over, .84, .38)
    color = mix(hex_rgb("1a2025"), hex_rgb("51575b"), tow)
    rough = .38 - .10 * tow
    metal = np.zeros_like(span)
    relief = crown * .16
    grain = np.sin(2 * np.pi * (span * 15 + v * 58)) * .5 + .5

    def coat(mask, pigment, roughness, metallic, level):
        nonlocal color, rough, metal, relief
        color = mix(color, hex_rgb(pigment), mask)
        rough += mask * (roughness - rough)
        metal += mask * (metallic - metal)
        relief += mask * (level - relief)

    def fill(distance):
        return 1 - smoothstep(-.85 / width, .85 / width, distance)

    # Silver cutting edge grows into three swept-back triangular inlays.
    # Their form echoes the enamel crowns without printing another mouth.
    edge_width = .13 + .05 * span
    for i, station in enumerate((.49, .635, .765)):
        length = .115 - .013 * i
        reach = .62 - .10 * i
        x = (span - station + chord * .065) / length
        profile = np.clip(np.minimum(x / .72, (1 - x) / .28), 0, 1)
        edge_width += reach * profile ** 1.22
    foil = chord - edge_width
    coat(fill(foil - .024), "b38350", .27 + .04 * grain, .58, .08)
    coat(fill(foil - .009), "27333c", .34, .28, .05)
    coat(fill(foil), "c4cfd4", .15 + .045 * grain, .64, .11)
    coat(fill(foil + .025) * (1 - fill(foil + .043)), "e2e9e9", .14, .63, .13)

    # Ferrule and bronze witness ring at the root. The tail gets a wider cap
    # to retain the bone-coloured tip silhouette on its smaller rotor disc.
    station = span + .039 * (1 - chord)
    coat(fill(station - .116), "647078", .31 + .045 * grain, .52, .08)
    coat(fill(abs(station - .121) - .008), "bb8c58", .24, .60, .12)
    cap_start = .86 if tail else .895
    coat(fill(cap_start - station), "b58852", .25, .58, .09)
    coat(fill(cap_start + .019 - station), "283138", .29, .25, .09)
    coat(fill(cap_start + .028 - station), "e5e0ce", .28, .12, .13)
    coat(fill(.983 - span), "c2cfd7", .19, .62, .13)

    dy, dx = np.gradient(relief)
    normals = np.stack((-dx, dy, np.ones_like(dx)), axis=-1)
    normals /= np.linalg.norm(normals, axis=-1, keepdims=True)
    return {"albedo": color, "roughness": rough, "metallic": metal, "normal": normals * .5 + .5}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for kind in ("main", "tail"):
        for channel, samples in blade(kind == "tail").items():
            output = OUT / "hx-700" / f"escualo_negro_{kind}_blade_{channel}.png"
            pixels = np.uint8(np.clip(samples * 255 + .5, 0, 255))
            data = encode(Image.fromarray(pixels), ".png")
            if args.check:
                if not output.exists() or output.read_bytes() != data:
                    raise SystemExit(f"Stale: {output.name}")
            else:
                output.write_bytes(data)
            print(output.name, hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
