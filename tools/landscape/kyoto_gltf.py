"""Write Kyoto's mesh data and independently importable photographic textures."""

import json
import struct


def write_scene(path, document, geometry, photos):
    directory = path.parent / "photos"
    directory.mkdir(parents=True, exist_ok=True)
    images = []
    for index, jpeg in enumerate(photos):
        relative = f"photos/{path.stem}-{index:02d}.jpg"
        (path.parent / relative).write_bytes(jpeg)
        images.append({"uri": relative})
    document["images"] = images
    geometry.extend(bytes(-len(geometry) % 4))
    document["buffers"] = [{"byteLength": len(geometry)}]
    header = json.dumps(document, separators=(",", ":")).encode()
    header += b" " * (-len(header) % 4)
    candidate = path.with_suffix(".glb.tmp")
    with candidate.open("wb") as out:
        out.write(struct.pack("<4sIII4s", b"glTF", 2, 28 + len(header) + len(geometry), len(header), b"JSON"))
        out.write(header)
        out.write(struct.pack("<I4s", len(geometry), b"BIN\0"))
        out.write(geometry)
    candidate.replace(path)
