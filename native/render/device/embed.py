"""Embed the validated SPIR-V modules or the Metal source in the standalone host."""
from hashlib import sha256
from pathlib import Path
import struct
import sys


def spirv(paths):
    yield "#include <cstdint>\n#include <span>\n#include <string_view>"
    yield "static std::span<const std::uint32_t> module(std::string_view name) {"
    for path in paths:
        data = path.read_bytes()
        if not path.stem.isidentifier() or not 20 <= len(data) <= 2**20 or len(data) % 4:
            raise ValueError(f"invalid SPIR-V input {path}")
        words = struct.unpack(f"<{len(data)//4}I", data)
        if words[0] != 0x07230203:
            raise ValueError(f"invalid SPIR-V magic {path}")
        yield f'    if (name == "{path.stem}") {{'
        yield "        static constexpr std::uint32_t code[] = {"
        for i in range(0, len(words), 8):
            yield "            " + "".join(f"0x{v:08x}," for v in words[i:i+8])
        yield "        };\n        return code;\n    }"
    yield "    return {};\n}"


def main():
    output, *sources = map(Path, sys.argv[1:])
    if sources and sources[0].suffix == ".metal" and [p.name for p in sources[1:]] == ["horizon.inc", "club.inc", "zoom.inc"]:
        text = sources[0].read_text(encoding="utf-8")
        for source in sources[1:]:
            marker = f'#include "../{source.name}"'
            if text.count(marker) != 1:
                raise ValueError(f"expected shared source {source.name}")
            text = text.replace(marker, source.read_text(encoding="utf-8"))
        if not text or ')openrc"' in text or '\0' in text:
            raise ValueError("invalid Metal source")
        header = f'static constexpr char metalSource[] = R"openrc({text})openrc";'
    elif sources and all(path.suffix == ".spv" for path in sources):
        header = "\n".join(spirv(sources))
    else:
        raise ValueError("expected Metal source or SPIR-V modules")
    # Hash the canonical payload before appending its own identity.
    payload = (header + "\n").encode("utf-8")
    identity = f'static constexpr char shaderBundleSha256[] = "{sha256(payload).hexdigest()}";\n'
    output.write_bytes(payload + identity.encode("ascii"))


if __name__ == "__main__":
    main()
