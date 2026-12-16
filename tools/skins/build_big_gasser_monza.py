"""Build Scuderia OpenRC's Monza 27 sheet with app/tests/visual-env.sh.

The SF-25 white shoulder and the F1-75 Monza yellow strakes informed the paint.
https://www.oasport.it/2025/02/f1-svelata-la-nuova-ferrari-foto-e-dettagli-della-sf-25-la-macchina-di-leclerc-e-hamilton-per-il-mondiale/
https://www.auto-motor-und-sport.de/formel-1/ferrari-f1-lackierung-gelb-monza-2022/

Lightning flash and nose keylines from the SF-23 and SF-24 Monza photos:
https://es.motorsport.com/f1/news/ferrari-decoracion-especial-coche-italia-monza-2023/10513246/
https://it.motorsport.com/f1/news/f1-ferrari-non-ce-solo-il-nuovo-fondo-la-rossa-cerca-la-velocita/10649151/
New decals and their licences are in sources/monza/SOURCE.txt.

Original winged horse, typography and bars. Number from our Fauxrari sheet.
The owner confirmed reuse of existing OpenRC logos for this livery. Keep
the marks in their original colours and proportions. Trim transparent borders
on sponsor tabs and retain the OpenAI wordmark's supplied clear space.
See site/BRANDS.md, app/assets/vehicle-paints/avanti-s-a200/sponsors/SOURCE.txt
and tools/skins/sources/open-horizon/README.md for sources and rights.
See README.md for project credits. Inclusion does not imply endorsement.
Barlow Condensed: tools/trailer/assets/fonts/OFL.txt and provenance.json.
"""
import argparse
import hashlib
import io
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
PAINT = ROOT / "app/assets/vehicle-paints/big-gasser-123"
FONT = ROOT / "tools/trailer/assets/fonts/BarlowCondensed-SemiBold.ttf"
REVOC = ROOT / "site/assets/brands/revoc/revoc-custom-logo.png"
JUMPER = ROOT / "site/assets/brands/jumper/jumper-rc-logo.png"
RADIOLINK = ROOT / "site/assets/brands/radiolink/radiolink_logo.webp"
SAVOX = ROOT / "site/assets/brands/savox/TeamSavox-Logo-LightBG.png"
HITEC = ROOT / "site/assets/brands/hitec/hitec-radio-logo-footer.png"
FLYWING = ROOT / "site/assets/brands/flywing/flywing-logo.png"
SONIC = ROOT / "site/assets/brands/sonicmodell/sonicmodell-logo.png"
RADIOMASTER = ROOT / "site/assets/brands/radiomaster/radiomaster-logo-white.png"
JETI = ROOT / "app/assets/vehicle-paints/avanti-s-a200/sponsors/jeti_model_logo.png"
OPENAI = ROOT / "tools/skins/sources/open-horizon/OpenAI-black-wordmark.png"
MARKS = ROOT / "tools/skins/sources/monza"
OUTPUT = PAINT / "monza.png"
WHITE, INK, RED = "#fffefa", "#111218", "#da0616"
YELLOW, GREEN = "#ffda07", "#00864b"
S = 2

# Each strip sits wholly within one aileron. No personal names or correspondence.
DIRECTORY = (
    ("Leomotion Drives", "GM Propellers", "Hee Wing", "aero-naut", "HQProp"),
    ("Old School Model Works", "HiTEC Europe", "Meshspot", "JETI model", "guaro3d"),
    ("PowerBox Systems", "ProModeler", "Hiwonder", "Master Airscrew", "VolantexRC"),
    ("MULTIPLEX", "MKS Servo-Tech", "HIGHEST", "ROBOTIS", "DYNAMIXEL"),
    ("Bavarian Demon", "PAU Models", "GooSky", "Aer-O-Tec", "KAVAN"),
    ("Sarik Hobbies", "PLANEPRINT", "CML Distribution", "Schübeler", "RadioMaster"),
    ("RC3DPrint", "Craycle Hobby", "HiMASTERS", "3D Molier", "SkyWing Europe"),
    ("AircraftStudioDesign", "Build & Fly", "LSPlanes", "HQP Studios", "Collab.Market"),
)


def artwork():
    # Also verify the SVG masters behind the two rasterised wordmarks.
    sources = (MARKS / "SOURCE.txt").read_text(encoding="utf-8").splitlines()
    for record in sources[sources.index("File  SHA-256  source")+1:]:
        name, digest, _ = record.split("  ", 2)
        if hashlib.sha256((MARKS / name).read_bytes()).hexdigest() != digest:
            raise ValueError(f"Unexpected source bytes in {name}")
    for path, digest in (
        (FONT, "7b619d14bc2327509a9ef32b0890f709626f7ecc9ff61191c2a4314c5499d2d9"),
        (REVOC, "c6e2cce11dc402a8b60a2e4e22172067ceb2c2fb2b0fd4a72df7376699d099eb"),
        (JUMPER, "2a0acfe066285815e5d1a6fc722f886b61c7eec16a318e15494f89ad87a3f095"),
        (RADIOLINK, "b6c11823396545adbe3717620858e204144350ae82265d11ef285c60c422c43d"),
        (SAVOX, "c269e04ebb833c7b9c5e7ba77bbfc444660e29e656566014e7cdf1a9218381c3"),
        (HITEC, "8f1af5fd394508d1f67c01490d9d567b737b8f3a0cf13048b699ff55d82715e3"),
        (FLYWING, "78de1191b3b4bafa72a117cdaa3098f728599d2fede22cd7a029c7eae2573a08"),
        (SONIC, "5512f435115b4b83af11c8732bbb030feb07582145805da235be943257d9632a"),
        (RADIOMASTER, "5e00dc55395c85dbdb08978196227b0a41d97825262c8a87d23f9d73f6c8d313"),
        (JETI, "4f99224439ba7c6829c40c440c3ceae32974bb57bdfcce043efcd0d55e76f007"),
        (OPENAI, "fdcf43c956d70530517f8bc519b527adb6253dbf45ba7cfeb831fc9ed732f879"),
        (PAINT / "fauxrari.png", "82a718b15d72e115714712b62a7c37dc47c1741a8d50f6826bde6be13fcdd1f7"),
    ):
        if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Unexpected source bytes in {path}")
    atlas = Image.new("RGBA", (2048*S, 2048*S))
    draw = ImageDraw.Draw(atlas)

    def poly(points, ink):
        draw.polygon([(round(x*S), round(y*S)) for x, y in points], fill=ink)

    def rect(x, y, w, h, ink):
        draw.rectangle((x*S, y*S, (x+w)*S-1, (y+h)*S-1), fill=ink)

    def text(word, x, y, w, h, ink, weight=2, lean=0):
        font = ImageFont.truetype(str(FONT), 210)
        box = font.getbbox(word, stroke_width=weight)
        mask = Image.new("L", (box[2]-box[0], box[3]-box[1]))
        ImageDraw.Draw(mask).text((-box[0], -box[1]), word, font=font, fill=255, stroke_width=weight)
        mask = mask.crop(mask.getbbox()).resize(((w-lean)*S, h*S), Image.Resampling.LANCZOS)
        if lean:
            mask = mask.transform((w*S, h*S), Image.Transform.AFFINE,
                                  (1, lean/h, -lean*S, 0, 1, 0), Image.Resampling.BICUBIC)
        atlas.paste(ink, (x*S, y*S, (x+w)*S, (y+h)*S), mask)

    def logo_tab(path, x, y, w, h, plate=True, margin=12):
        if plate:
            poly([(x+18, y), (x+w, y), (x+w-18, y+h), (x, y+h)], WHITE)
        with Image.open(path) as original:
            mark = original.convert("RGBA")
        if path != OPENAI:
            mark = mark.crop(mark.getbbox())
        scale = min((w-2*margin)*S/mark.width, (h-2*margin)*S/mark.height)
        mark = mark.resize((round(mark.width*scale), round(mark.height*scale)), Image.Resampling.LANCZOS)
        atlas.alpha_composite(mark, (x*S+(w*S-mark.width)//2, y*S+(h*S-mark.height)//2))

    # White shoulder. The leading and trailing keylines continue around the body.
    with Image.open(REVOC) as logo:
        logo.thumbnail((862*S, 183*S), Image.Resampling.LANCZOS)
        atlas.alpha_composite(logo, ((1024*S-logo.width)//2, 48*S))
    text("shop.revoc.eu", 349, 244, 326, 45, INK, weight=1)
    text("S C U D E R I A", 1304, 16, 471, 40, WHITE)
    poly([(1060, 47), (1280, 38), (1277, 48)], YELLOW)
    poly([(1803, 38), (2016, 47), (1800, 48)], YELLOW)
    text("OpenRC", 1049, 71, 975, 169, WHITE, weight=4, lean=42)

    # A winged stallion in a cut-corner shield with its own RC monogram.
    for inset, ink in ((0, WHITE), (8, INK), (17, YELLOW)):
        poly([(37+inset, 336+inset), (379-inset, 336+inset), (368-inset, 577),
              (319-inset, 666), (208, 753-inset), (97+inset, 666), (48+inset, 577)], ink)
    for i, ink in enumerate((GREEN, WHITE, RED)):
        rect(61+i*98, 358, 98, 25, ink)
    rect(61, 383, 294, 6, INK)
    poly([(144, 403), (155, 419), (183, 416), (225, 446), (198, 439),
          (234, 460), (207, 456), (227, 478), (203, 473), (228, 504),
          (264, 517), (278, 541), (276, 564), (252, 586), (231, 604),
          (213, 597), (222, 574), (190, 556), (154, 535), (151, 509),
          (171, 454), (155, 450), (122, 473), (103, 463), (110, 447),
          (142, 420)], INK)
    poly([(142, 435), (155, 430), (149, 437)], YELLOW)
    poly([(178, 482), (133, 473), (95, 498), (95, 540), (109, 538),
          (111, 508), (134, 495), (157, 526)], INK)
    poly([(183, 524), (131, 511), (112, 555), (126, 564), (145, 534), (181, 548)], INK)
    poly([(265, 555), (297, 598), (287, 623), (308, 648), (286, 648),
          (269, 625), (274, 605), (241, 580)], INK)
    poly([(251, 570), (201, 590), (189, 623), (158, 634), (145, 653),
          (201, 641), (218, 607), (259, 589)], INK)
    poly([(257, 529), (293, 520), (322, 537), (336, 524), (334, 552),
          (305, 558), (286, 539), (270, 544)], INK)
    for i in range(3):
        poly([(195+i*7, 484+i*13), (346-i*25, 397+i*30),
              (322-i*24, 433+i*25), (204+i*8, 493+i*13)], INK)
    text("RC", 174, 661, 68, 38, INK, lean=6)
    with Image.open(PAINT / "fauxrari.png") as base:
        number = base.crop((416, 320, 928, 704)).resize((512*S, 384*S), Image.Resampling.LANCZOS)
        atlas.paste(number, (416*S, 320*S))

    # Keep radio hardware credits on the flanks and technical names on the tail.
    logo_tab(JUMPER, 998, 328, 404, 144)
    logo_tab(RADIOLINK, 1490, 344, 540, 112)
    logo_tab(SAVOX, 945, 502, 510, 116)
    logo_tab(HITEC, 1544, 487, 432, 146, plate=False, margin=4)
    text("M O N Z A", 64, 804, 642, 94, YELLOW, lean=22)
    for i, ink in enumerate((GREEN, WHITE, RED)):
        rect(781+i*41, 798, 41, 82, ink)
    text("OPENRC  /  27", 926, 807, 459, 67, WHITE, lean=16)
    rect(1428, 777, 600, 126, WHITE)
    logo_tab(OPENAI, 1428, 777, 281, 126, plate=False, margin=0)
    text("DEVELOPMENT", 1722, 803, 278, 33, INK, weight=0)
    text("SUPPORT", 1722, 850, 172, 33, INK, weight=0)
    # Compact inboard wing stickers and an engine credit on the belly.
    logo_tab(MARKS / "gemfan.png", 939, 649, 440, 110, margin=14)
    logo_tab(MARKS / "kst.png", 1404, 649, 251, 110, margin=15)
    logo_tab(MARKS / "feetech.png", 1682, 649, 354, 110, margin=14)
    logo_tab(MARKS / "kontronik.png", 12, 935, 459, 78, margin=12)
    text("BUILT WITH", 540, 951, 254, 44, WHITE, weight=1)
    logo_tab(MARKS / "godot.png", 820, 930, 253, 88, plate=False, margin=4)
    # Scrutineering label, battery isolation triangle and registration.
    poly([(1129, 1010), (1176, 931), (1223, 1010)], WHITE)
    poly([(1138, 1005), (1176, 940), (1214, 1005)], "#1261b0")
    poly([(1176, 951), (1160, 979), (1176, 979), (1168, 1000), (1193, 970),
          (1177, 970), (1189, 951)], YELLOW)
    text("MASTER", 1234, 956, 188, 43, WHITE)
    text("BG 123   /   CORSA", 1498, 951, 517, 47, WHITE, lean=10)
    # Behind the canopy, each logo has its own field on the white spine.
    logo_tab(MARKS / "powerbox.png", 1090, 259, 178, 58, plate=False, margin=1)
    logo_tab(MARKS / "hqprop.png", 1336, 259, 120, 58, plate=False, margin=1)
    badges = {
        "JETI model": JETI, "RadioMaster": RADIOMASTER,
        "Leomotion Drives": MARKS / "leomotion.png",
        "KAVAN": MARKS / "kavan.png",
    }
    # Four panels of two rows each, with dividers, indexed port and starboard.
    for i, names in enumerate(DIRECTORY):
        y = 1024+i*104
        rect(8, y+4, 2032, 96, INK)
        rect(21, y+21, 10, 62, YELLOW if i % 2 == 0 else RED)
        # Leave the middle clear for the pushrods on both ailerons.
        for left, right, group in ((40, 917, names[:2]), (1131, 2020, names[2:])):
            lengths = [max(8, len(word)+2) for word in group]
            x = left
            for j, (word, length) in enumerate(zip(group, lengths)):
                w = round((right-left)*length/sum(lengths))
                if j:
                    rect(x, y+29, 3, 47, "#666970")
                if word == "Leomotion Drives":
                    logo_tab(badges[word], x+12, y+20, w-24, 64, margin=13)
                elif word in badges:
                    logo_tab(badges[word], x+12, y+12, w-24, 80, plate=False, margin=2)
                else:
                    text(word, x+15, y+25, w-30, 54, WHITE, weight=1, lean=7)
                x += w
    logo_tab(SONIC, 25, 1870, 614, 164, margin=20)
    logo_tab(FLYWING, 686, 1870, 632, 164, margin=14)
    logo_tab(MARKS / "aloft.png", 1538, 1864, 312, 176, plate=False, margin=4)
    # Checker flags frame the oval on the moving elevator.
    for start in (1372, 1872):
        for i in range(4):
            for j in range(2):
                rect(start+36*i, 1916+j*36, 36, 36, INK if (i+j) % 2 else WHITE)
    return atlas.resize((2048, 2048), Image.Resampling.LANCZOS)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = io.BytesIO()
    artwork().save(data, format="PNG")
    payload = data.getvalue()
    if args.check:
        if OUTPUT.read_bytes() != payload:
            raise SystemExit("Stale Big Gasser Monza markings")
    else:
        OUTPUT.write_bytes(payload)
    print(OUTPUT.name, hashlib.sha256(payload).hexdigest())
