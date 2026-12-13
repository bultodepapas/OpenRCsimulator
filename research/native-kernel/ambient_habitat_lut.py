"""Rebake the uncompressed SC-RAINBOW linear texture from the accepted native optics study."""
import argparse
import base64
from pathlib import Path
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "app/scenery/ambient/habitat_spectrum.tres"
LAB = ROOT / "research/scenery/rainbow/RainbowLab.cpp"


def bake():
    with tempfile.TemporaryDirectory() as temp:
        wrapper = Path(temp, "read.cpp")
        reference, marker, _ = LAB.read_text().partition("int main(int argc,char** argv)")
        if not marker:
            raise RuntimeError("SC-RAINBOW offline entry point changed")
        wrapper.write_text(reference +
                           "int main(){auto row=bake(32768);"
                           "for(auto c:row)std::cout<<std::setprecision(17)"
                           "<<c.x<<' '<<c.y<<' '<<c.z<<'\\n';}\n")
        exe = Path(temp, "lab")
        subprocess.run(["c++", "-std=c++17", "-O2", wrapper, "-o", exe], check=True)
        rows = [tuple(map(float, line.split())) for line in
                subprocess.check_output([exe], text=True).splitlines()]
    assert len(rows) == 2048
    binary = bytearray()
    while rows:
        for channels in rows:
            binary.extend(struct.pack("<4e", *channels, 0))
        rows = [tuple((a+b)/2 for a, b in zip(left, right))
                for left, right in zip(rows[::2], rows[1::2])]
    assert len(binary) == 32760
    data = base64.b64encode(binary).decode()
    return f'''[gd_resource type="ImageTexture" load_steps=2 format=3]

[sub_resource type="Image" id="Spectrum"]
data = {{
"data": PackedByteArray("{data}"),
"format": "RGBAHalf",
"height": 1,
"mipmaps": true,
"width": 2048
}}

[resource]
image = SubResource("Spectrum")
'''


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    resource = bake()
    if args.check:
        if DEST.read_text() != resource:
            raise SystemExit("SC-RAINBOW spectral lookup differs from native reference")
    else:
        DEST.write_text(resource)
