"""Bake HX-700 blade markings into the stock radial U / wrapped-profile V coordinates."""

import argparse
import hashlib
import io

import numpy as np
from PIL import Image

from build_vehicle_paints import OUT, hex_rgb, mix, smoothstep


def blade(scheme, tail):
    # U is linear in physical span for all four blades. V=0/1 meets at the
    # trailing edge and V=0.5 is the nose of the section on either face.
    width, height = (512, 192) if tail else (1536, 256)
    v, u = np.mgrid[:height, :width].astype(float)
    u = (u + 0.5) / width
    v = (v + 0.5) / height
    chord = np.abs(2 * v - 1)
    # A restrained two-over/two-under twill with a round crown on each tow.
    warp = u * (78 if tail else 246) + v * 24
    weft = u * (78 if tail else 246) - v * 24
    over = (np.floor(warp) - np.floor(weft)) % 4 < 2
    crown = np.sin(np.pi * np.where(over, warp % 1, weft % 1)) ** 2
    fiber = np.where(over, 0.62, 0.16) + 0.22 * crown
    carbon = mix(hex_rgb("20282c"), hex_rgb("444b50"), fiber)
    rough = 0.32 + 0.06 * (1 - crown)
    paint = np.zeros_like(u)

    def coat(mask, color, finish=0.27):
        nonlocal carbon, rough, paint
        carbon = mix(carbon, hex_rgb(color), mask)
        rough = rough * (1 - mask) + finish * mask
        paint = np.maximum(paint, mask)

    def beyond(x):
        return smoothstep(-0.75 / width, 0.75 / width, x)

    if scheme == "factory":
        # A swept cobalt tip cap cut diagonally by a coral track and ice tracer.
        station = u + (0.11 if tail else 0.075) * (1 - chord)
        coat(beyond(station - 0.76), "254c8b")
        coat(beyond(station - 0.846) - beyond(station - 0.859), "dcebf1")
        coat(beyond(station - 0.896), "fa6156")
        coat(beyond(station - 0.958), "e6f1f1")
        for start in (0.24, 0.262, 0.284):
            coat((beyond(station - start) - beyond(station - start - 0.009))
                 * smoothstep(0.44, 0.47, chord), "9cabb7")
    else:
        # An ivory inlay tapers from the root like a feather; copper collars
        # circle the dark petrol tip and remain legible on the shorter tail.
        sweep = chord - (0.14 + 0.67 * np.clip((u - 0.13) / 0.70, 0, 1) ** 1.5)
        coat((1 - smoothstep(-0.012, 0.012, sweep)) * beyond(u - 0.105), "14636a")
        edge = (1 - smoothstep(0.008, 0.023, np.abs(sweep))) * beyond(u - 0.135)
        coat(edge, "dfa16d")
        ivory_width = (0.28 if tail else 0.23) * np.clip(1 - (u - 0.16) / 0.67, 0, 1)
        coat((1 - smoothstep(ivory_width, ivory_width + 0.018, np.abs(sweep - 0.23)))
             * beyond(u - 0.18), "ece3c4")
        coat(beyond(u - 0.865), "154449")
        for start, stop in ((0.85, 0.862), (0.907, 0.924), (0.97, 0.985)):
            coat(beyond(u - start) - beyond(u - stop), "dba476", 0.34)

    # Optical texture and normal response come from the same tile. Print
    # and lacquer bury its relief, leaving the exposed fabric clearly legible.
    relief = (1 - paint) * (0.6 * crown + 0.4 * fiber)
    dy, dx = np.gradient(relief)
    normal = np.stack((-dx * 0.42, dy * 0.42, np.ones_like(dx)), axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    return {"albedo": carbon, "roughness": rough, "normal": normal * 0.5 + 0.5}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for scheme in ("factory", "nacar_abisal"):
        for tail in (False, True):
            kind = "tail" if tail else "main"
            for channel, pixels in blade(scheme, tail).items():
                name = f"{scheme}_{kind}_blade_{channel}.png"
                output = OUT / "hx-700" / name
                buf = io.BytesIO()
                Image.fromarray(np.uint8(np.clip(pixels * 255 + 0.5, 0, 255))).save(buf, "PNG")
                data = buf.getvalue()
                if args.check:
                    if not output.exists() or data != output.read_bytes():
                        raise SystemExit(f"stale output: {output}")
                else:
                    output.write_bytes(data)
                print(name, hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
