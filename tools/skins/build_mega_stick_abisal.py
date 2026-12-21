"""Cook selector 07 from the immutable V142 delivery. See recipes.md for commands."""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "app/assets/vehicle-paints/mega-stick"
MANIFEST = ROOT / "assets/source-deliveries/ultra-stick-delivery/manifests/Ultra_Stick_Final_V142.blend.manifest.json"
# Pixel cells at full resolution. UV bounds in abisal.gdshader exclude 16 px
# of edge extrusion on every side to reduce bleed between adjacent charts.
CELLS = {
    "ala": (0, 0, 2048, 2048),
    "deriva": (2048, 0, 2048, 1024),
    "estab": (2048, 1024, 2048, 1024),
    "flanco": (0, 2048, 2176, 1024),
    "lomo": (2176, 2048, 1920, 1024),
}


def extract(master, folder):
    import bpy

    names = {f"V70 | {part} · {channel}": f"{part}-{kind}.png" for part in CELLS
             for kind, channel in (("paint", "pigmento original"), ("detail", "relieve / cian / azul / rugosidad"))}
    with bpy.data.libraries.load(master) as (library, selected):
        if not names.keys() <= set(library.images):
            raise ValueError("Incomplete V70 artwork")
        selected.images = list(names)
    for image in selected.images:
        (Path(folder) / names[image.name]).write_bytes(image.packed_file.data)


def atlas(folder, scale, technical):
    import numpy as np
    from PIL import Image

    border = 16 // scale
    result = Image.new("RGBA", (4096 // scale, 3072 // scale))
    for part, (x, y, width, height) in CELLS.items():
        size = (width // scale - 2 * border, height // scale - 2 * border)
        # Blender CHANNEL_PACKED holds four independent data channels. Ordinary
        # RGBA filtering would premultiply relief and emission by roughness.
        signals = Image.open(folder / (part + "-detail.png"))
        if signals.mode != "RGBA":
            raise ValueError("Expected four Abisal signals")
        if technical:
            tile = Image.merge("RGBA", [c.resize(size, Image.Resampling.LANCZOS) for c in signals.split()])
        else:
            tile = Image.open(folder / (part + "-paint.png")).convert("RGB").resize(size, Image.Resampling.LANCZOS)
            # The compact fallback carries the light intensity in alpha. This is
            # opaque film. The shader never uses this mask as surface coverage.
            cyan = np.asarray(signals.getchannel("G"), dtype=np.float32)
            blue = np.asarray(signals.getchannel("B"), dtype=np.float32)
            glow = np.rint(np.minimum(cyan + blue * (0.48 / 1.34), 255)).astype("uint8")
            tile.putalpha(Image.fromarray(glow).resize(size, Image.Resampling.LANCZOS))
        padded = np.pad(np.asarray(tile), ((border, border), (border, border), (0, 0)), mode="edge")
        result.paste(Image.fromarray(padded), (x // scale, y // scale))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("master", type=Path)
    parser.add_argument("--blender", required=True)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    with args.master.open("rb") as source:
        if hashlib.file_digest(source, "sha256").hexdigest() != json.loads(MANIFEST.read_text())["original_sha256"]:
            raise ValueError("Expected the verified Ultra_Stick_Final_V142.blend")
    with tempfile.TemporaryDirectory() as work:
        folder = Path(work)
        subprocess.run([args.blender, "--background", "--factory-startup", "--disable-autoexec",
                        "--threads", "1", "--python-exit-code", "1", "--python", str(Path(__file__).resolve()),
                        "--", str(args.master.resolve()), work], check=True)
        for name, scale in (("color", 2), ("high", 1), ("signals", 2)):
            target = DEST / f"abisal_{name}.png"
            output = folder / target.name
            atlas(folder, scale, name == "signals").save(output)
            if args.check:
                if output.read_bytes() != target.read_bytes():
                    raise SystemExit(f"Stale artwork: {target}")
            else:
                target.write_bytes(output.read_bytes())
            print(target.name, output.stat().st_size)


if __name__ == "__main__":
    if "bpy" in sys.modules and "--" in sys.argv:
        extract(*sys.argv[sys.argv.index("--") + 1:])
    else:
        main()
