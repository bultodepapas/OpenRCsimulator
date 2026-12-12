"""Bake the HX-700 factory and Nácar Abisal shell, glazing and tail liveries."""
import argparse
import hashlib

import numpy as np
from PIL import Image

from build_vehicle_paints import (CANOPY_SIZE, HX_GLB, OUT, bake_attributes, build_boom,
                                  canopy_frame, dilate, encode, hex_rgb, lettering, mix, smoothstep)


def edge(distance):
    """Coverage of a signed-distance shape, in normalized shell coordinates."""
    return 1.0 - smoothstep(-0.002, 0.002, distance)


def factory(s, h, z, normal):
    # The ivory lightning flash tapers under the visor and reappears on the nose.
    seam = h - np.interp(s, [0, .22, .40, .59, 1], [.76, .64, .31, .40, .13])
    paint = mix(hex_rgb("132543"), hex_rgb("2459ad"), smoothstep(.05, .86, h))
    paint = mix(paint, hex_rgb("e6f3f1"), edge(abs(seam) - (.026 + .108 * (1 - s))))
    paint = mix(paint, hex_rgb("fc654c"), edge(abs(seam + .105) - .040))
    for x in (.16, .20, .24):
        slash = np.maximum(abs(s - x + h * .055) - .010, abs(h - .42) - .065)
        paint = mix(paint, hex_rgb("88d9e9"), edge(slash))
    paint = mix(paint, hex_rgb("edf5ef"), lettering(s, h, z, normal, "HX-700", .245, .447, .755, .865))
    return paint, "abc9d1"


def nacar(s, h, z, normal):
    # Overlapping scallops form an asymmetric fan in profile. The long copper
    # inlays terminate on the pearl shoulder instead of crossing the glass.
    paint = mix(hex_rgb("104044"), hex_rgb("2c7274"), smoothstep(.05, .87, h))
    rim = h - (.22 + .63 * np.square(1 - s) + .08 * np.sin(s * np.pi))
    paint = mix(paint, hex_rgb("e3dbbd"), edge(-rim))
    paint = mix(paint, hex_rgb("be8257"), edge(abs(rim) - .012))
    for i in range(5):
        arc = np.hypot((s + .22) * 1.85, h - 1.06) - (.69 + i * .116)
        paint = mix(paint, hex_rgb("76b2a2"), edge(abs(arc) - .015) * edge(rim + .018))
        paint = mix(paint, hex_rgb("d7a278"), edge(abs(arc - .025) - .005) * edge(rim + .018))
    paint = mix(paint, hex_rgb("173c41"), lettering(s, h, z, normal, "NACAR", .12, .39, .65, .78))
    return paint, "d59a70"


def shell_maps(scheme, pos, normal, covered):
    s, h, z = canopy_frame(pos)
    pearl = scheme == "nacar_abisal"
    paint, trim = (nacar if pearl else factory)(s, h, z, normal)
    # Satin diagonal twill exposed below the lower painted fairing.
    sill = h - (.08 + .19 * (1 - s)**2)
    weave = np.sin(2 * np.pi * (s * 74 + h * 29)) * np.cos(2 * np.pi * (s * 36 - h * 14))
    carbon = mix(hex_rgb("20292c"), hex_rgb("40494b"), .5 + .5 * weave)
    paint = mix(paint, carbon, edge(sill))
    paint = mix(paint, hex_rgb(trim), edge(abs(sill) - .006))

    # Two glazing panels sweep up onto the crown, leaving a painted centre bow.
    lower = .41 + .25 * np.square((s - .71) * 2.7) - (.06 if pearl else 0)
    aft = (.31 if pearl else .38) + .36 * (1 - h)
    aperture = np.maximum.reduce((lower - h, aft - s, s - .965, (.008 - abs(z)) * 3))
    paint = mix(paint, hex_rgb(trim), edge(aperture - .018))
    paint = mix(paint, hex_rgb("18272c"), edge(aperture - .010))
    glass = edge(aperture)
    tint = mix(hex_rgb("29434b" if pearl else "273b54"), hex_rgb("769993" if pearl else "739aaf"),
               smoothstep(.48, .98, h))
    paint = mix(paint, tint, glass)
    # Four flush fasteners and a recessed slot at each shell retention point.
    for x, y in ((.15, .58), (.34, .30), (.61, .29), (.83, .25)):
        dx, dy = (s - x) * 2.54, h - y
        r = np.hypot(dx, dy)
        paint = mix(paint, hex_rgb("233138"), edge(r - .019))
        paint = mix(paint, hex_rgb("b2b9b3"), edge(r - .013))
        paint = mix(paint, hex_rgb("455356"), edge(np.maximum(abs(dx - dy) - .002, r - .009)))

    opacity = 1 - glass * (.48 if pearl else .36)
    rough = (.34 if pearl else .29) + edge(sill) * .15 - glass * .18
    channels = np.dstack((paint, opacity, rough))
    channels[~covered] = 0
    channels = dilate(channels, covered)
    channels[..., 4][~covered] = .34 if pearl else .29
    pixels = np.uint8(np.clip(channels * 255 + .5, 0, 255))
    return Image.fromarray(pixels[..., :4]), Image.fromarray(pixels[..., 4])


PALETTES = {
    "original": dict(base="#243f70", stripe="#fc654c", letters="#f3f5e8", keyline="#96d9e5"),
    "nacar_abisal": dict(base="#184447", stripe="#e3dbbd", letters="#254e50", keyline="#d59a70"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    attributes = bake_attributes(HX_GLB, "Pintura_Carenado", CANOPY_SIZE)
    for scheme, palette in PALETTES.items():
        shell, roughness = shell_maps(scheme, *attributes)
        for name, image in (("canopy", shell), ("roughness", roughness), ("boom", build_boom(palette))):
            path = OUT / "hx-700" / f"{scheme}_{name}.png"
            data = encode(image, ".png")
            if args.check:
                if not path.exists() or path.read_bytes() != data:
                    raise SystemExit(f"Stale: {path}")
            else:
                path.write_bytes(data)
            print(path.name, hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
