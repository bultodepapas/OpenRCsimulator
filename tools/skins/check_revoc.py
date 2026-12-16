"""Check every shipped Avanti REVOC texel independently of PNG compression."""
import hashlib
from pathlib import Path

from PIL import Image

from build_vehicle_paints import OUT, REVOC_SIZES, build_revoc


def verify(path: Path, generated: Image.Image) -> None:
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"missing regular texture: {path}")
    with Image.open(path, formats=["PNG"]) as stored:
        if stored.mode != "RGB" or stored.size != generated.size or stored.is_animated:
            raise ValueError(f"unexpected texture format or size: {path}")
        stored.verify()  # Check chunk CRCs before decoding with a fresh reader.
    with Image.open(path, formats=["PNG"]) as stored:
        pixels = stored.tobytes()
        if stored.info or generated.mode != "RGB" or pixels != generated.tobytes():
            raise ValueError(f"changed texture pixels or metadata: {path}")
        print(path.name, stored.size, "RGB sha256", hashlib.sha256(pixels).hexdigest(), flush=True)


def main():
    if set(REVOC_SIZES) != {"fuselage", "fin", "wing", "stab"}:
        raise ValueError("review changed REVOC atlas inventory")
    for atlas in REVOC_SIZES:
        verify(OUT / "avanti-s-a200" / f"revoc_custom_{atlas}.png", build_revoc(atlas))


if __name__ == "__main__":
    main()
