"""Project the Escualo Negro airbrush master onto both flanks of the HX-700."""
import argparse
import hashlib
from pathlib import Path

import numpy as np
from PIL import Image

from build_vehicle_paints import (CANOPY_SIZE, HX_GLB, OUT, _bilinear, bake_attributes,
                                  canopy_frame, dilate, encode, height_to_normal, hex_rgb,
                                  mix, smoothstep)


MASTER = Path(__file__).parent / "sources/escualo-negro/profile.png"


def finish(points, normals, profile):
    s, h, z = canopy_frame(points)
    # Follow the moulded shoulder and chin so the lower jaw survives the nose
    # taper. The landmarks are in fractions of the actual shell length/height.
    stations = [0, .10, .30, .50, .65, .75, .85, .95, 1]
    crown = np.interp(s, stations, [.60, .82, 1, .92, .81, .72, .59, .44, .34])
    chin = np.interp(s, stations, [.0, .0, .0, .0, .02, .04, .12, .23, .31])
    level = (h - chin) / np.maximum(crown - chin, .06)
    u = np.interp(s, [.06, .26, .47, .66, .83, 1], [0, .19, .39, .64, .86, 1])
    v = 1.04 - 1.11 * level
    # The tapered flank compresses the orbit vertically and tips it forward.
    # Inverse-warp only the eye socket to keep its black globe round in profile.
    orbit = np.hypot((u - .617) / .105, (v - .268) / .19)
    socket = 1 - smoothstep(.47, 1.08, orbit)
    v = v + socket * (.44 * (u - .617) - .44 * (v - .268))
    rgb = _bilinear(profile, u, v)
    # A side projection collapses to a line on the crown and belly. Crossfade
    # into transverse skin grain there, keeping a continuous sheen at the seam.
    across = np.clip(z / .168 + .5, 0, 1)
    dorsal = (1 - smoothstep(.08, .21, v)) * smoothstep(.35, .78, normals[:, 1])
    ventral = smoothstep(.85, .96, v) * smoothstep(.30, .75, -normals[:, 1])
    rgb = mix(rgb, _bilinear(profile, .23 + .22 * s, .02 + .20 * across), dorsal)
    rgb = mix(rgb, _bilinear(profile, .18 + .13 * s, .86 + .13 * across), ventral)
    rgb = rgb ** .87
    catchlight = np.exp(-(((u - .622) / .0034)**2 + ((v - .249) / .005)**2))
    rgb = mix(rgb, hex_rgb("cfdfdf"), .8 * catchlight)
    luminance = rgb @ [.2126, .7152, .0722]
    # Local varnish: wet sclera-free eye, tooth enamel and dark recessed gums.
    eye_radius = np.hypot((u - .617) / .031, (v - .268) / .047)
    eye = 1 - smoothstep(.8, 1.14, eye_radius)
    mouth = smoothstep(.36, .48, u) * smoothstep(.41, .52, v) * (1 - smoothstep(.77, .88, v))
    enamel = mouth * smoothstep(.45, .78, luminance)
    rough = .33 + .12 * luminance - .12 * mouth - .20 * eye - .08 * enamel
    relief = .00012 * luminance + .00011 * enamel + .00022 * eye
    metal = np.zeros_like(rough)

    # Machined rear collar and a narrow, tapering dorsal spine. Both terminate
    # behind the eyes and leave the face, teeth and belly in dielectric paint.
    collar_edge = .118 - .055 * level + .020 * np.sin(np.pi * level)
    collar = s - collar_edge
    spine = abs(z) - .013 * np.clip(1 - (s - .12) / .67, 0, 1)
    spine = np.where((normals[:, 1] > .32) & (s < .78), spine / .45, 1.0)
    seam = np.minimum(collar, spine)
    chrome = 1 - smoothstep(-.001, .001, seam)
    bronze = 1 - smoothstep(.004, .007, seam)
    brush = .5 + .5 * np.sin(2 * np.pi * (s * 273 + h * 32))
    rgb = mix(rgb, hex_rgb("ae8055"), bronze)
    rgb = mix(rgb, mix(hex_rgb("acb8c1"), hex_rgb("dbe3e4"), .38 + .16 * brush), chrome)
    metal = bronze * .52 + chrome * .14
    rough += bronze * (.24 - rough)
    rough += chrome * (.15 + .055 * brush - rough)
    relief += .00025 * bronze

    # Recessed bronze hex-drive screws follow the polished rear band.
    for x, y in ((.065, .30), (.073, .60)):
        dx, dy = (s - x) * 2.54, h - y
        r = np.hypot(dx, dy)
        ring = 1 - smoothstep(.016, .020, r)
        socket = 1 - smoothstep(.006, .008, np.maximum(abs(dy), .866 * abs(dx) + .5 * abs(dy)))
        rgb = mix(rgb, hex_rgb("ae865b"), ring)
        rgb = mix(rgb, hex_rgb("394047"), socket)
        metal += ring * (.54 - metal)
        relief += ring * .00022 - socket * .00036
    return np.column_stack((rgb, rough, metal, relief))


def maps():
    pos, normals, covered = bake_attributes(HX_GLB, "Pintura_Carenado", CANOPY_SIZE)
    profile = np.asarray(Image.open(MASTER).convert("RGB"), dtype=np.float32) / 255
    layers = np.zeros((*covered.shape, 6), dtype=np.float32)
    # Shade only occupied texels, in strips to bound memory on visual workstations.
    for start in range(0, covered.shape[0], 64):
        rows = slice(start, start + 64)
        mask = covered[rows]
        layers[rows][mask] = finish(pos[rows][mask], normals[rows][mask], profile)
    normal = height_to_normal(layers[..., 5], pos, covered)
    layers = dilate(layers[..., :5], covered)
    # The Low preset uses the whole map mean, including the unused atlas area.
    layers[..., 3][layers[..., 3] == 0] = .34
    return {"albedo": layers[..., :3], "roughness": layers[..., 3],
            "metallic": layers[..., 4], "normal": normal}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for channel, pixels in maps().items():
        path = OUT / "hx-700" / f"escualo_negro_canopy_{channel}.png"
        image = Image.fromarray(np.uint8(np.clip(pixels * 255 + .5, 0, 255)))
        data = encode(image, ".png")
        if args.check:
            if not path.exists() or path.read_bytes() != data:
                raise SystemExit(f"Stale: {path.name}")
        else:
            path.write_bytes(data)
        print(path.name, hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
