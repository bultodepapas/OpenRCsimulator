"""Build offline Home test cases and replay settled root reuse. No runtime timings."""
import argparse
import hashlib
import json
from pathlib import Path
import re

APP = Path(__file__).resolve().parents[2] / "app"
SUITES = ("stock", "paint", "variants", "pair", "four", "forward", "reverse", "turn", "jump")


def extract(text, pattern):
    matches = re.findall(pattern, text, flags=re.MULTILINE)
    if len(matches) != 1:
        raise ValueError(f"Expected one match for {pattern}, found {len(matches)}")
    return matches[0]


def catalog(app=APP, *, variant_family=None):
    """Narrow reader for the checked-in stock catalog. Reject unsupported shapes."""
    def read(path):
        return (app / path).read_text(encoding="utf-8")

    def entries(path, key):
        block = extract(read(path), rf"^const {key} := \[\n([\s\S]*?)^\]")
        # Explore tabs contain nested dictionaries unrelated to vehicle or paint identity.
        block = re.sub(r'^\t\texploration = \[\n(?:\t\t\t\{label = "[^"\n]+", path = "[^"\n]+"\},\n)+\t\t\],$',
                       "", block, flags=re.MULTILINE)
        rows = re.findall(r"^\t\{\n([\s\S]*?)^\t\},", block, re.MULTILINE)
        if not rows or len(rows) != block.count("{") or len(rows) != block.count("}"):
            raise ValueError(f"Review changed catalog structure in {path}")
        return rows

    paints = json.loads(read("data/vehicle_paints.json"))["vehicles"]
    stock = {}

    def add(vehicle, skins):
        if vehicle in stock or not skins or len(set(skins)) != len(skins):
            raise ValueError(f"Ambiguous stock entry for {vehicle}")
        if any(not isinstance(s, str) or (i and not s) for i, s in enumerate(skins)):
            raise ValueError(f"Invalid skin for {vehicle}")
        stock[vehicle] = skins

    def painted(family):
        return [s["id"] for s in paints.get(family, {}).get("skins", [])]

    for row in entries("app_state/aircraft_catalog.gd", "ENTRIES"):
        if re.search(r"^\s*player_selectable\s*=\s*false,", row, re.MULTILINE):
            continue
        vehicle = extract(row, r'^\s*id = "([\w-]+)",')
        # Shape variants belong to their own gallery, never the carousel.
        base = extract(row, r'^\s*variant_of = "([\w-]+)",') if "variant_of" in row else None
        if variant_family is None:
            if base:
                continue
        elif (base or vehicle) != variant_family:
            continue
        family = extract(row, r'^\s*visual_family = "([\w-]+)",')
        liveries = []
        if family != "hx-700":
            paths = [app / "data" / d / f"{family}.json"
                     for d in ("aircraft_model_overlays", "aircraft_models")]
            found = [path for path in paths if path.is_file()]
            if len(found) != 1:
                raise ValueError(f"Check manifest ownership for {family}")
            model = json.loads(found[0].read_text(encoding="utf-8"))
            for entry in model.get("liveries", []):
                if not isinstance(entry, dict) or not isinstance(entry.get("id"), str) or not isinstance(entry.get("label"), str):
                    raise ValueError(f"Review malformed livery card for {family}")
                liveries.append(entry["id"])
        # Airplane.resolve_livery_choice collapses the first livery to the empty ID.
        add(vehicle, [""] + liveries[1:] + painted(family))

    if variant_family is not None:
        if len(stock) < 2 or next(iter(stock)) != variant_family:
            raise ValueError(f"Review variant family {variant_family}")
        return stock

    for row in entries("app_state/vehicle_roster.gd", "ACTIVITIES"):
        vehicle, kind = extract(row, r'^\s*id = "([\w-]+)", family = (\w+),')
        if kind == "AIRSHIP":
            data = read("vehicles/airship/airship_catalog.gd")
            skins = json.loads(extract(data, r"^const SKIN_IDS := (\[.*\])$"))
            if not skins or skins[0] != extract(data, r'^const DEFAULT_SKIN := "([^"]+)"$'):
                raise ValueError("Review airship default skin")
        elif kind in ("GROUND", "MULTIROTOR"):
            skins = [""] + painted(vehicle)
        else:
            raise ValueError(f"Unknown vehicle family {kind}")
        add(vehicle, skins)
    return stock


def schedule(stock, suite):
    """First case is setup. Arrow actions match VehicleRoster.step with wrap."""
    ids = list(stock)
    n = len(ids)
    if n < 4 or suite not in SUITES:
        raise ValueError("Check roster size and suite")
    if suite == "variants":
        base = "mega-stick"
        family = catalog(variant_family=base)
        if stock.get(base) != family[base] or set(stock).intersection(family) != {base}:
            raise ValueError("Variant family does not match carousel")
        sequence = [base] + (list(family)[1:] + [base]) * 2
        keys = [(vehicle, family[vehicle][0]) for vehicle in sequence]
    elif suite == "stock":
        keys = [(v, s) for v in ids for s in stock[v]]
    elif suite == "paint":
        # A procedural airplane, a separate livery GLB, and a shared truck scene.
        keys = []
        for vehicle, alternate in (("jensen-das-ugly-stik-60", "silver_ace"),
                                   ("f4u-corsair-250", "three_tone"),
                                   ("mt8-bisonte", "azul_glaciar")):
            skins = stock.get(vehicle, [])
            if not skins or skins[0] != "" or alternate not in skins:
                raise ValueError(f"Review the paint comparison for {vehicle}")
            keys.extend((vehicle, skin) for skin in ("", alternate, "", alternate))
    else:
        if suite in ("forward", "reverse", "turn"):
            direction = -1 if suite == "reverse" else 1
            steps = [direction] * n + [(-1 if suite == "turn" else direction)] * n
            indices = [0]
            for step in steps:
                indices.append((indices[-1] + step) % n)
        elif suite == "jump":
            indices = [0]
            for i in range(2 * n):
                # Frozen seed, one list selection per step, no consecutive duplicates.
                digest = hashlib.sha256(f"home-05/{i}".encode()).digest()
                indices.append((indices[-1] + 1 + int.from_bytes(digest, "big") % (n - 1)) % n)
        else:
            width = 2 if suite == "pair" else 4
            indices = [0] + (list(range(1, width)) + [0]) * 2
        keys = [(ids[i], stock[ids[i]][0]) for i in indices]

    rows = []
    for i, (vehicle, skin) in enumerate(keys):
        action = "setup"
        if i:
            if suite == "variants":
                action = "variant"
            elif suite in ("forward", "reverse", "turn"):
                action = "next" if steps[i - 1] == 1 else "previous"
            else:
                action = "paint" if keys[i - 1][0] == vehicle else "row"
        rows.append(dict(seq=i, action=action, vehicle=vehicle, skin=skin))
    return rows


def favorites(stock):
    """Factory choices for the paint-rotation control on vehicles with paint choices."""
    return {v: skins[0] for v, skins in stock.items() if len(skins) > 1}


def replay(rows, capacity, stock):
    """Count settled root hits and ideal one-step arrow guesses on the same trace."""
    if capacity < 1 or not rows or rows[0]["action"] != "setup":
        raise ValueError("Missing setup or invalid capacity")
    recent = []
    hits = guesses = correct = 0
    ids = list(stock)
    predicted = None
    for row in rows:
        key = (row["vehicle"], row["skin"])
        hit = key in recent
        if hit:
            hits += 1
            recent.remove(key)
        if predicted is not None:
            guesses += 1
            if predicted == key and not hit:
                correct += 1
        predicted = None
        if row["action"] in ("next", "previous"):
            delta = 1 if row["action"] == "next" else -1
            vehicle = ids[(ids.index(key[0]) + delta) % len(ids)]
            predicted = (vehicle, stock[vehicle][0])
        recent = (recent + [key])[-capacity:]
    return dict(switches=len(rows) - 1, root_hits=hits, root_misses=len(rows) - 1 - hits,
                arrow_guesses=guesses, correct_on_miss=correct)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--suite", choices=SUITES, help="Print one schedule as JSON lines")
    mode.add_argument("--favorites", action="store_true",
                      help="Print the factory paint_favorites mapping for private test profiles")
    args = parser.parse_args()
    stock = catalog()
    if args.favorites:
        print(json.dumps(favorites(stock), indent=2))
        return
    if args.suite:
        for row in schedule(stock, args.suite):
            print(json.dumps(row))
        return
    capacity = int(extract((APP / "ui/home_preview_capacity.gd").read_text(encoding="utf-8"),
                           r"^const BASE := (\d+)\b"))
    print(json.dumps(dict(root_capacity=capacity, vehicles=len(stock),
                          looks=sum(map(len, stock.values())), suites={
                              s: replay(schedule(stock, s), capacity, stock) for s in SUITES
                          }), indent=2))


if __name__ == "__main__":
    main()
