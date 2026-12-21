"""Cook mapped Mega Stick film from verified Blender deliveries. See recipes.md."""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "app/assets/vehicle-paints/mega-stick"
MANIFESTS = ROOT / "assets/source-deliveries/ultra-stick-delivery/manifests"
# Selector, embedded image revision and airframe revision are independent.
SOURCES = {
    7: ("abisal", "V70", "Ultra_Stick_Final_V142.blend"),
    8: ("abisal_organico", "V71", "Ultra_Stick_Lite_V249_Ala_Alta.blend"),
    9: ("lazos_de_palacio", "V72", "Ultra_Stick_Lite_V249_Ala_Alta.blend"),
    10: ("vuelo_rosa", "V73", "Ultra_Stick_Lite_V249_Ala_Alta.blend"),
    11: ("armadura_carmesi", "V74", "Ultra_Stick_Lite_V249_Ala_Alta.blend"),
    12: ("ojo_del_tiempo", "V75", "Ultra_Stick_Lite_V249_Ala_Alta.blend"),
}
SATIN_PIGMENTS = {"V72": "pigmento palacio", "V73": "pigmento Vuelo Rosa"}
# Pixel cells at full resolution. UV bounds in charts.gdshaderinc exclude 16 px
# of edge extrusion on every side to reduce bleed between adjacent charts.
CELLS = {
    "ala": (0, 0, 2048, 2048),
    "deriva": (2048, 0, 2048, 1024),
    "estab": (2048, 1024, 2048, 1024),
    "flanco": (0, 2048, 2176, 1024),
    "lomo": (2176, 2048, 1920, 1024),
}


def extract(master, folder, revision):
    import bpy

    if revision in SATIN_PIGMENTS:
        channels = SATIN_PIGMENTS[revision], "relieve y satén · sin emisión"
    elif revision == "V74":
        channels = "pigmento Armadura Carmesí", "relieve, señal fría y rugosidad"
    elif revision == "V75":
        channels = "pigmento Ojo del Tiempo", "relieve, esmeralda, ámbar y rugosidad"
    else:
        channels = "pigmento original", "relieve / cian / azul / rugosidad"
    names = {f"{revision} | {part} · {channel}": f"{part}-{kind}.png" for part in CELLS
             for kind, channel in zip(("paint", "detail"), channels)}
    with bpy.data.libraries.load(master) as (library, selected):
        if not names.keys() <= set(library.images):
            raise ValueError(f"Incomplete {revision} artwork")
        selected.images = list(names)
    for image in selected.images:
        (Path(folder) / names[image.name]).write_bytes(image.packed_file.data)


def atlas(folder, scale, technical, selector):
    import numpy as np
    from PIL import Image

    border = 16 // scale
    # Satin finishes have no glow. Keep authored roughness in pigment alpha on every
    # tier and ship only a single linear height channel for Medium and High.
    satin = SOURCES[selector][1] in SATIN_PIGMENTS
    height_only = technical and satin
    result = Image.new("L" if height_only else "RGBA", (4096 // scale, 3072 // scale))
    for part, (x, y, width, height) in CELLS.items():
        size = (width // scale - 2 * border, height // scale - 2 * border)
        # Blender CHANNEL_PACKED holds four independent data channels. Ordinary
        # RGBA filtering would premultiply relief and emission by roughness.
        signals = Image.open(folder / (part + "-detail.png"))
        if signals.mode != "RGBA":
            raise ValueError("Expected four packed source channels")
        if selector == 11 and signals.getchannel("B").getbbox():
            raise ValueError(f"Unexpected second emission mask in V74 chart {part}")
        if height_only:
            if any(signals.getchannel(c).getbbox() for c in "GB"):
                raise ValueError(f"Unexpected emission in selector {selector}, chart {part}")
            tile = signals.getchannel("R").resize(size, Image.Resampling.LANCZOS)
        elif technical:
            tile = Image.merge("RGBA", [c.resize(size, Image.Resampling.LANCZOS) for c in signals.split()])
        else:
            tile = Image.open(folder / (part + "-paint.png")).convert("RGB").resize(size, Image.Resampling.LANCZOS)
            if satin:
                tile.putalpha(signals.getchannel("A").resize(size, Image.Resampling.LANCZOS))
            elif selector == 11:
                # V74 windows are geometric. Alpha is the ice-blue signal, even on Low.
                tile.putalpha(signals.getchannel("G").resize(size, Image.Resampling.LANCZOS))
            else:
                # The compact fallback carries the light intensity in alpha. This is
                # opaque film. The shader never uses this mask as surface coverage.
                cyan, blue = signals.getchannel("G"), signals.getchannel("B")
                if selector in (8, 12):
                    # Resize before choosing the dominant hue. Opposing masks
                    # would otherwise cancel in fine patches. Reserve one code
                    # on either side of neutral for compression noise.
                    # V75 reuses V71's socket names for emerald and amber.
                    primary, secondary = (1.34, 0.48) if selector == 8 else (1.05, 0.38)
                    g = np.asarray(cyan.resize(size, Image.Resampling.LANCZOS), dtype=np.float32) * (primary / 255)
                    b = np.asarray(blue.resize(size, Image.Resampling.LANCZOS), dtype=np.float32) * (secondary / 255)
                    light = g + b
                    glow = np.where(light == 0, 72, np.where(g >= b,
                                    73 + light * (182 / primary), 71 - light * (71 / secondary)))
                    tile.putalpha(Image.fromarray(np.rint(glow).clip(0, 255).astype("uint8")))
                else:
                    light = np.asarray(cyan, dtype=np.float32) + np.asarray(blue, dtype=np.float32) * (0.48 / 1.34)
                    glow = np.rint(np.minimum(light, 255)).astype("uint8")
                    tile.putalpha(Image.fromarray(glow).resize(size, Image.Resampling.LANCZOS))
        padding = ((border, border), (border, border))
        padded = np.pad(np.asarray(tile), padding if height_only else (*padding, (0, 0)), mode="edge")
        result.paste(Image.fromarray(padded), (x // scale, y // scale))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("master", type=Path)
    parser.add_argument("--blender", required=True)
    parser.add_argument("--selector", type=int, choices=SOURCES, default=7)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    skin, revision, filename = SOURCES[args.selector]
    manifest = json.loads((MANIFESTS / (filename + ".manifest.json")).read_text())
    with args.master.open("rb") as source:
        if hashlib.file_digest(source, "sha256").hexdigest() != manifest["original_sha256"]:
            raise ValueError(f"Expected the verified {filename}")
    with tempfile.TemporaryDirectory() as work:
        folder = Path(work)
        subprocess.run([args.blender, "--background", "--factory-startup", "--disable-autoexec",
                        "--threads", "1", "--python-exit-code", "1", "--python", str(Path(__file__).resolve()),
                        "--", str(args.master.resolve()), work, revision], check=True)
        for name, scale in (("color", 2), ("high", 1), ("signals", 2)):
            target = DEST / f"{skin}_{name}.png"
            output = folder / target.name
            atlas(folder, scale, name == "signals", args.selector).save(output)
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
