"""BL-09: OPEN HORIZON, a model-projected, render-only blimp covering.

Use the pinned visual venv. --check compares the generated PNG byte for byte.
The original Histórico GLB, cylindrical UVs and articulation remain unchanged.
"""
from __future__ import annotations

import argparse
import hashlib
import io
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from build_vehicle_paints import ROOT, bake_scene, dilate

GLB = ROOT / "app/assets/airships/rc-blimp-5m/historico.glb"
ENVELOPE = "historico_historico_v1_envolvente_de_algodon_aluminizado"
FONT = ROOT / "app/assets/fonts/NotoSansCJKjp-Regular.otf"
OUT = ROOT / "app/assets/vehicle-paints/rc-blimp-5m"
SOURCES = ROOT / "tools/skins/sources/open-horizon"
LOGOS = {
    "wordmark": ("OpenAI-black-wordmark.png", "fdcf43c956d70530517f8bc519b527adb6253dbf45ba7cfeb831fc9ed732f879"),
    "blossom": ("OpenAI-black-monoblossom.png", "47aafab7d76a62cf6f693f5526ce8ad8ed896428bdd394eccdb267e727850a67"),
}
SIZE = (4096, 2048)
IVORY = np.array([242, 240, 231], dtype=float)
INK = np.array([32, 37, 40], dtype=float)


def mix(a, b, amount):
    return a * (1.0 - amount[..., None]) + b * amount[..., None]


def ramp(lo, hi, value):
    t = np.clip((value - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def label(text, height=240):
    font = ImageFont.truetype(str(FONT), height)
    box = font.getbbox(text)
    image = Image.new("L", (box[2] - box[0] + 8, box[3] - box[1] + 8))
    ImageDraw.Draw(image).text((4 - box[0], 4 - box[1]), text, font=font, fill=255,
                             stroke_width=1)
    return np.asarray(image, dtype=float) / 255.0


def official_logo(name):
    filename, digest = LOGOS[name]
    path = SOURCES / filename
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError("Official OpenAI source changed: " + filename)
    # Strip transparent padding only. The complete black artwork is unchanged,
    # with its original visible aspect. The layout supplies generous clear space.
    alpha = Image.open(path).convert("RGBA").getchannel("A")
    return np.asarray(alpha.crop(alpha.getbbox()), dtype=float) / 255.0


def sample(image, x, y, inside):
    xi = np.clip(x * (image.shape[1] - 1), 0, image.shape[1] - 1)
    yi = np.clip(y * (image.shape[0] - 1), 0, image.shape[0] - 1)
    x0, y0 = xi.astype(int), yi.astype(int)
    x1, y1 = np.minimum(x0 + 1, image.shape[1] - 1), np.minimum(y0 + 1, image.shape[0] - 1)
    dx, dy = xi - x0, yi - y0
    return ((1 - dx) * (1 - dy) * image[y0, x0] + dx * (1 - dy) * image[y0, x1]
            + (1 - dx) * dy * image[y1, x0] + dx * dy * image[y1, x1]) * inside


def project(image, pos, z_center, y_center, width):
    """Orthographic flank projection: correct physical aspect and upright on both sides.

    Using actual mesh positions compensates the cylindrical UV's unequal texel
    densities and changing radius. Each flank has distinct texels. No lettering
    crosses the dorsal seam, belly, fins, hinges or propeller pods.
    """
    height = width * image.shape[0] / image.shape[1]
    x = (pos[..., 2] - z_center) / width
    x = np.where(pos[..., 0] < 0, x, -x) + 0.5
    y = (y_center - pos[..., 1]) / height + 0.5
    inside = (x >= 0) & (x < 1) & (y >= 0) & (y < 1) & (np.abs(pos[..., 0]) > 0.20)
    return sample(image, x, y, inside)


def crown(image, pos):
    width = 0.48
    height = width * image.shape[0] / image.shape[1]
    x = pos[..., 0] / width + 0.5
    y = (pos[..., 2] + 1.12) / height + 0.5
    inside = (x >= 0) & (x < 1) & (y >= 0) & (y < 1) & (pos[..., 1] > 0.25)
    return sample(image, x, y, inside)


def design(pos, labels):
    s = (pos[..., 2] + 2.5602228) / 5.0
    h = pos[..., 1]
    # Swept graphite stern; an ivory forebody leaves a quiet field for lettering.
    division = 0.505 + 0.022 * np.sin(h * 4.2)
    tail = ramp(division - 0.002, division + 0.002, s)
    colour = mix(np.broadcast_to(IVORY, pos.shape), INK, tail)
    # A warm-to-cool horizon carries the human/technical contrast below the name.
    sweep = -0.225 + 0.055 * np.sin(s * 6.0) + 0.035 * s
    palette = np.array([[237, 170, 131], [229, 176, 174], [162, 169, 222], [105, 185, 188]])
    phase = np.clip(s * 3, 0, 2.99999)
    i = phase.astype(int)
    spectral = mix(palette[i], palette[i + 1], phase - i)
    broad = (1 - ramp(0.045, 0.14, np.abs(h - sweep))) * ramp(0.07, 0.16, s) * (1 - ramp(0.88, 0.97, s))
    colour = mix(colour, spectral, broad * 0.85)
    # Fine trajectories emerge from an ordered dot field and fan into open curves.
    for lane in range(7):
        curve = sweep + (lane - 3) * (0.015 + 0.016 * ramp(0.25, 0.85, s))
        line = 1 - ramp(0.0010, 0.0028, np.abs(h - curve))
        fade = ramp(0.12, 0.23, s) * (1 - ramp(0.86, 0.95, s))
        colour = mix(colour, IVORY, line * fade * 0.72)
    station = np.round(s * 95) / 95
    level = np.round(h / 0.035) * 0.035
    dot = (1 - ramp(0.0015, 0.0040, np.hypot((s - station) * 5, h - level)))
    dot *= (1 - ramp(0.31, 0.49, s)) * ramp(0.10, 0.19, s) * (1 - ramp(-0.13, -0.095, h))
    colour = mix(colour, INK, dot * 0.33)
    # Owner-confirmed sponsor acknowledgment. Keep the wordmark separate from
    # the Blossom on the crown; neither is recoloured, stretched or textured.
    colour = mix(colour, np.zeros(3), project(labels["wordmark"], pos, -0.96, 0.14, 1.43))
    colour = mix(colour, IVORY, project(labels["openrc"], pos, 0.90, 0.12, 1.43))
    colour = mix(colour, INK, project(labels["thanks"], pos, -0.96, 0.385, 0.65))
    colour = mix(colour, INK, project(labels["tagline"], pos, -0.96, -0.125, 1.43))
    colour = mix(colour, IVORY, project(labels["edition"], pos, 0.90, -0.10, 1.16))
    colour = mix(colour, np.zeros(3), crown(labels["blossom"], pos))
    return colour


def build():
    if hashlib.sha256(GLB.read_bytes()).hexdigest() != "525d17e8af1f311b49a065446b439fcc1bc1f475ae21f84cd453afa10f6de4e0":
        raise ValueError("Histórico source GLB changed; re-audit geometry and UVs")
    if hashlib.sha256(FONT.read_bytes()).hexdigest() != "68a3fc98800b2a27b371f2fb79991daf3633bd89309d4ffaa6946fd587f375b5":
        raise ValueError("Bundled Noto authoring font changed")
    pos, _normal, _material, covered = bake_scene(GLB, [ENVELOPE], SIZE)
    labels = {"wordmark": official_logo("wordmark"), "blossom": official_logo("blossom"),
              "openrc": label("OpenRC"), "thanks": label("WITH THANKS TO"),
              "tagline": label("INTELLIGENCE IN FLIGHT"), "edition": label("OPEN HORIZON / 2026")}
    colour = np.empty(pos.shape, dtype=float)
    for first in range(0, SIZE[1], 64):
        colour[first:first + 64] = design(pos[first:first + 64], labels)
    colour = dilate(colour, covered)
    return Image.fromarray(np.clip(colour + 0.5, 0, 255).astype(np.uint8))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--output-dir", type=Path, default=OUT)
    args = parser.parse_args()
    image = build()
    buffer = io.BytesIO()
    image.save(buffer, format="PNG", optimize=True)
    data = buffer.getvalue()
    path = args.output_dir / "open_horizon_envelope.png"
    if args.check:
        if not path.is_file() or path.read_bytes() != data:
            raise SystemExit("Stale OPEN HORIZON atlas: " + str(path))
    else:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
    print("OPEN HORIZON: atlas verified" if args.check else "OPEN HORIZON: atlas built")
    print(f"{path}: {len(data):,} bytes; SHA-256 {hashlib.sha256(data).hexdigest()}")


if __name__ == "__main__":
    main()
