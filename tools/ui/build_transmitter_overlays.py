"""Build fixed-wing HUD shell, removable stick cap and picker thumbnail for each radio.

Install tools/ui/requirements.txt. The legacy DS-24 II and T16D crops are made by
their original builders. Source-image records live alongside the photos in assets/ui.
All touch-up coordinates refer to the imported shell at twice its HUD drawing size.
"""

from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps


ROOT = Path(__file__).resolve().parents[2]
INPUT = ROOT / "assets/ui"
OUTPUT = ROOT / "app/assets/ui"
Box = tuple[int, int, int, int]
Point = tuple[int, int]


@dataclass(frozen=True)
class Face:
    name: str
    source: Path
    size: Point
    cap: Box
    right_tip: Box  # a vertical strip through its shaft, inside the right well
    left_pivot: Point
    right_pivot: Point
    well_radius: int
    glass: tuple[Point, ...]
    lamp_boxes: tuple[Box, ...] = ()
    crop: Box | None = None
    handle_holes: tuple[Point, ...] = ()  # original-photo pixels inside closed handles


FACES = (
    Face("jeti_ds24_ii", OUTPUT / "jeti_ds24_ii_orange.png", (360, 444),
         (285, 250, 300, 266), (267, 235, 304, 275), (79, 255), (282, 255), 39,
         ((116, 42), (255, 43), (248, 177), (116, 176)), ((155, 317, 209, 372),)),
    Face("radiolink_t16d", OUTPUT / "radiolink_t16d.png", (360, 425),
         (271, 206, 287, 222), (263, 192, 294, 241), (80, 215), (278, 215), 47,
         ((123, 309), (236, 309), (236, 389), (122, 389)),
         ((150, 158, 164, 173), (196, 158, 210, 173))),
    Face("radiomaster_pocket", INPUT / "radiomaster-pocket/front-original.jpg", (360, 352),
         (268, 178, 286, 196), (265, 168, 287, 203), (85, 189), (275, 189), 28,
         ((140, 137), (219, 137), (219, 183), (140, 183)),
         ((143, 222, 216, 260),), (170, 179, 830, 823)),
    Face("jeti_dc16_ii", INPUT / "jeti-dc16-ii/front-original.jpg", (360, 298),
         (288, 167, 302, 182), (278, 151, 307, 193), (70, 170), (288, 170), 28,
         ((134, 104), (221, 103), (222, 170), (133, 170)), ((191, 222, 215, 251),),
         (24, 40, 1000, 846), ((505, 152),)),
    Face("radiomaster_tx16s_mkii", INPUT / "radiomaster-tx16s-mkii/front-original.jpg",
         (360, 444), (253, 240, 266, 253), (250, 235, 270, 258),
         (101, 247), (260, 247), 28, ((104, 320), (257, 320), (257, 405), (104, 405)),
         crop=(185, 20, 822, 980)),
    Face("radiolink_t12d", INPUT / "radiolink-t12d/front-original.jpg", (360, 426),
         (272, 211, 286, 227), (265, 198, 294, 238), (84, 218), (278, 218), 47,
         ((124, 308), (239, 308), (237, 394), (128, 394)),
         ((150, 162, 164, 176), (196, 162, 210, 176)),
         (61, 18, 721, 800), ((302, 181), (513, 190))),
)


def cutout(face: Face) -> Image.Image:
    """Flood only connected studio background, protecting bright parts of the case."""
    with Image.open(face.source) as original:
        if face.crop is None:
            shell = original.convert("RGBA")
            if face.name == "jeti_ds24_ii":
                # Trim the studio floor against the orange rim while retaining both black feet.
                trim_floor(shell, 370, "orange")
            return shell
        photo = original.convert("RGB")
    red, green, blue = photo.split()
    near_white = ImageChops.darker(ImageChops.darker(red, green), blue)
    mask = near_white.point(lambda value: 255 if value >= 238 else 0)
    for point in ((0, 0), *face.handle_holes):
        ImageDraw.floodfill(mask, point, 128)
    alpha = mask.point(lambda value: 0 if value == 128 else 255)
    if face.name == "jeti_dc16_ii":
        # The red tray rests directly on a studio floor. Follow the lower rim to remove its shadow.
        ImageDraw.Draw(alpha).polygon(
            [(0, 810), (66, 807), (76, 822), (89, 826), (936, 839),
             (956, 831), (969, 810), (1016, 810), (1016, 899), (0, 899)], fill=0)
    photo.putalpha(alpha)
    fitted = ImageOps.contain(photo.crop(face.crop), face.size, Image.Resampling.LANCZOS)
    shell = Image.new("RGBA", face.size)
    shell.alpha_composite(fitted, ((shell.width - fitted.width) // 2,
                                  (shell.height - fitted.height) // 2))
    if face.name == "radiomaster_tx16s_mkii":
        trim_floor(shell, 390, "black")
    return shell


def trim_floor(shell: Image.Image, start: int, rim: str) -> None:
    pixels = shell.load()
    for x in range(shell.width):
        edge = start
        for y in range(start, shell.height):
            red, green, blue, alpha = pixels[x, y]
            colored_rim = red > green * 1.3 and red > blue * 1.8
            foot = max(red, green, blue) < 84
            if alpha > 140 and (foot or (rim == "orange" and colored_rim)):
                edge = y
        for y in range(edge + 1, shell.height):
            pixels[x, y] = (0, 0, 0, 0)


def ellipse_mask(size: Point, feather: float = 0.6) -> Image.Image:
    mask = Image.new("L", size)
    ImageDraw.Draw(mask).ellipse((1, 1, size[0] - 2, size[1] - 2), fill=255)
    return mask.filter(ImageFilter.GaussianBlur(feather))


def remove_sticks(shell: Image.Image, face: Face) -> None:
    # Continue the actual photographed horizontal gimbal mechanism behind the right stick.
    x1, y1, x2, y2 = face.right_tip
    edges = Image.new("RGBA", (2, y2 - y1))
    edges.paste(shell.crop((x1 - 1, y1, x1, y2)), (0, 0))
    edges.paste(shell.crop((x2, y1, x2 + 1, y2)), (1, 0))
    patch = edges.resize((x2 - x1, y2 - y1), Image.Resampling.BILINEAR)
    shell.paste(patch, (x1, y1), ellipse_mask(patch.size, 1))
    # The left throttle is photographed deflected on several bodies. Transfer only the
    # inner neutral well. The hardware-specific rim, bolt heads and shell remain in place.
    rx, ry = face.right_pivot
    lx, ly = face.left_pivot
    radius = face.well_radius
    well = shell.crop((rx - radius, ry - radius, rx + radius, ry + radius))
    shell.paste(well, (lx - radius, ly - radius), ellipse_mask(well.size, 0.7))


def build(face: Face) -> None:
    shell = cutout(face)
    thumbnail = ImageOps.contain(shell, (48, 48), Image.Resampling.LANCZOS)
    thumb = Image.new("RGBA", (48, 48))
    thumb.alpha_composite(thumbnail, ((48 - thumbnail.width) // 2, (48 - thumbnail.height) // 2))
    thumb.save(OUTPUT / f"{face.name}_thumb.png", optimize=True)

    cap = shell.crop(face.cap)
    cap.putalpha(ellipse_mask(cap.size, 0.35))
    cap = cap.resize((24, 24), Image.Resampling.LANCZOS)
    if face.name.startswith("jeti_"):
        # These black caps sit in black wells. Retain a lit rim at HUD scale.
        highlight = Image.new("RGBA", cap.size)
        ImageDraw.Draw(highlight).arc((2, 2, 21, 21), 140, 310, fill=(204, 206, 202, 210), width=3)
        cap = Image.alpha_composite(cap, highlight)
    cap.save(OUTPUT / f"{face.name}_cap.png", optimize=True)

    remove_sticks(shell, face)
    ImageDraw.Draw(shell).polygon(face.glass, fill=(38, 42, 47, 255))
    for box in face.lamp_boxes:
        patch = shell.crop(box)
        red, green, blue, _ = patch.split()
        # Neutralize just the colored light and its highlight, leaving engraved
        # text, switch outlines and reflectance in the surrounding case intact.
        red_glow = ImageChops.subtract(red, ImageChops.lighter(green, blue))
        green_glow = ImageChops.subtract(green, ImageChops.lighter(red, blue))
        glow = ImageChops.lighter(red_glow, green_glow).point(lambda value: min(255, value * 5))
        glow = glow.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(0.5))
        glow = ImageChops.multiply(glow, ellipse_mask(patch.size))
        lamp = ImageOps.grayscale(patch).point(lambda value: 15 + value // 5)
        shell.paste(lamp.convert("RGBA"), box[:2], glow)
    suffix = "_shell" if face.crop is None else ""
    shell.save(OUTPUT / f"{face.name}{suffix}.png", optimize=True)


if __name__ == "__main__":
    for model in FACES:
        build(model)
