"""Bake the clear HX-700 inspection shell and the two fluorescent rotor finishes."""
import argparse
import hashlib

import numpy as np
from PIL import Image

from build_vehicle_paints import (HX_GLB, OUT, bake_attributes, canopy_frame, dilate,
                                  encode, hex_rgb, mix, smoothstep)


def canopy():
    pos, normal, covered = bake_attributes(HX_GLB, "Pintura_Carenado", (1024, 512))
    s, h, _ = canopy_frame(pos)
    # Clear thermoformed shell. Its folded lower return catches a little more tint.
    lip = 1 - smoothstep(.04, .08, h)
    colour = mix(hex_rgb("bde8e0"), hex_rgb("67abae"), lip)
    alpha = .085 + .095 * lip
    # Two short screen-printed witness marks, swept forward on each flank.
    stripe = s - .105 - .20 * (h - .43)
    distance = np.maximum(np.minimum(abs(stripe) - .006, abs(stripe - .021) - .003),
                          abs(h - .43) - .061)
    ink = (1 - smoothstep(-.003, .003, distance)) * smoothstep(.35, .65, abs(normal[..., 2]))
    colour = mix(colour, hex_rgb("198781"), ink)
    pixels = np.dstack((colour, alpha + ink * (.94 - alpha)))
    pixels[~covered] = 0
    return dilate(pixels, covered)


def rotor(tail):
    # The radial U coordinate runs from bolt to tip on every blade. Folding V
    # around the leading edge keeps the trim continuous across both faces.
    width, height = (384, 128) if tail else (1024, 192)
    v, u = np.mgrid[:height, :width]
    chord = abs(2 * (v + .5) / height - 1)
    span = (u + .5) / width
    colour = mix(hex_rgb("8cff47"), hex_rgb("11ad5d"), chord ** 1.7)
    alpha = .34 + .17 * chord
    rough = .13 + .04 * chord

    def finish(mask, tint, opacity, roughness):
        nonlocal colour, alpha, rough
        colour = mix(colour, hex_rgb(tint), mask)
        alpha += (opacity - alpha) * mask
        rough += (roughness - rough) * mask

    def ramp(x):
        return smoothstep(-1 / width, 1 / width, x)

    # An opaque root ferrule, a bright edge pipe and a swept signal-colour cap.
    finish(ramp(.115 - span), "283a46", 1, .38)
    finish(ramp(span - .112) - ramp(span - .127), "bfcfcb", 1, .22)
    finish(ramp(.043 - chord) * ramp(span - .13), "c8ff71", .74, .19)
    station = span + .055 * (1 - chord)
    finish(ramp(station - .857) - ramp(station - .872), "ebf9cd", .96, .27)
    finish(ramp(station - .888), "29313b", 1, .36)
    finish(ramp(station - .909), "ffb31e" if tail else "ff4e80", 1, .27)
    return np.dstack((colour, alpha)), rough


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    maps = {"canopy": canopy()}
    for rotor_name in ("main", "tail"):
        colour, roughness = rotor(rotor_name == "tail")
        maps[rotor_name + "_blade"] = colour
        maps[rotor_name + "_roughness"] = roughness
    for suffix, samples in maps.items():
        path = OUT / "hx-700" / f"prisma_ionico_{suffix}.png"
        pixels = np.uint8(np.clip(samples * 255 + .5, 0, 255))
        data = encode(Image.fromarray(pixels), ".png")
        if args.check:
            if not path.exists() or data != path.read_bytes():
                raise SystemExit(f"Stale: {path}")
        else:
            path.write_bytes(data)
        print(path.name, hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
