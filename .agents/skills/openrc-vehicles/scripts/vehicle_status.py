#!/usr/bin/env python3
"""Report which registries know a vehicle. Read-only, standard library, a second or two.

  vehicle_status.py ID...       every check for these ids
  vehicle_status.py --all       only the problems, for every vehicle a player can choose
  vehicle_status.py --list      ids and families

States: ok, MISSING (a registry that should know the id does not), STALE (a stored hash no longer matches), skip
(absent, and a named list in the source says so) and optional (absent, and the vehicle works without it).
Exit 1 when anything is MISSING or STALE. It reads names and hashes. It does not judge physics, looks or prices, and
it does not replace the generators' own --check. Meaning of each row: ../references/registration.md
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
APP = ROOT / "app"
OK, MISSING, STALE, SKIP, OPTIONAL = "ok", "MISSING", "STALE", "skip", "optional"
_cache: dict = {}


def text(path: str) -> str:
    if path not in _cache:
        _cache[path] = (ROOT / path).read_text(encoding="utf-8")
    return _cache[path]


def data(path: str):
    return json.loads(text(path))


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def quoted(path: str, *ids: str) -> bool:
    """True when the file holds one of the ids as a whole quoted string."""
    return any(re.search(r"""["']%s["']""" % re.escape(i), text(path)) for i in ids)


def res(path: str) -> Path:
    return APP / path.removeprefix("res://")


def constants() -> dict:
    out = {}
    for prefix, path in (("Manta.", "app/data/boats/manta_720.gd"), ("Glider.", "app/vehicles/glider/glider_visual.gd"),
                         ("MultirotorCatalog.", "app/vehicles/multirotor/multirotor_catalog.gd"),
                         ("", "app/app_state/vehicle_roster.gd")):
        for name, value in re.findall(r'^const (\w+) := "((?:[^"\\]|\\.)*)"', text(path), re.M):
            out[prefix + name] = value
        for name, value in re.findall(r"^const (\w+) := (\w+\.\w+)$", text(path), re.M):
            out[prefix + name] = out.get(value, value)
    return out


def entries(path: str, name: str, names: dict) -> list[dict]:
    """The dictionaries of a `const NAME := [ {...}, ]` table, string fields only."""
    table = re.search(r"^const %s := \[\n(.*?)^\]" % name, text(path), re.M | re.S)
    if table is None:
        raise SystemExit(f"{path}: table {name} not found; update this script")
    rows = []
    for block in re.findall(r"^\t\{\n(.*?)^\t\},", table[1], re.M | re.S):
        row = {}
        for key, value in re.findall(r'(\w+) = ("(?:[^"\\]|\\.)*"|[\w.]+)', re.sub(r"^\s*#.*$", "", block, flags=re.M)):
            row[key] = value[1:-1] if value.startswith('"') else names.get(value, value)
        rows.append(row)
    return rows


def fleet() -> list[dict]:
    names = constants()
    out = []
    for row in entries("app/app_state/aircraft_catalog.gd", "ENTRIES", names):
        row["family"] = "helicopter" if row.get("vehicle") == "rotorcraft" else "airplane"
        out.append(row)
    return out + entries("app/app_state/vehicle_roster.gd", "ACTIVITIES", names)


def listed(path: str, name: str, vehicle_id: str) -> bool:
    """True when a named exclusion list in the source holds the id."""
    found = re.search(r"%s(?:: [\w\[\]]+)? :?= \[(.*?)\]" % name, text(path), re.S)
    return found is not None and f'"{vehicle_id}"' in found[1]


def translations(row: dict) -> tuple[str, str]:
    wanted = [row[k] for k in ("summary", "status_note", "variant_label") if row.get(k)]
    gaps = {}
    for po in sorted((APP / "i18n").glob("*.po")):
        rel = str(po.relative_to(ROOT))
        if rel + "#" not in _cache:
            pairs = re.findall(r'^msgid ((?:"(?:[^"\\]|\\.)*"\s*)+)^msgstr ((?:"(?:[^"\\]|\\.)*"\s*)+)', text(rel), re.M)
            join = lambda s: "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', s))
            _cache[rel + "#"] = {join(a) for a, b in pairs if join(b)}
        count = sum(s not in _cache[rel + "#"] for s in wanted)
        if count:
            gaps[po.stem] = count
    if not gaps:
        return OK, f"{len(wanted)} texts"
    return MISSING, f"{max(gaps.values())} of {len(wanted)} texts untranslated in {len(gaps)} languages"


def have(found: bool, detail: str = "", absent: str = MISSING) -> tuple[str, str]:
    return (OK, "") if found else (absent, detail)


def common(row: dict) -> dict:
    vid = row["id"]
    telemetry = [p for p in ("app/telemetry/telemetry_contract.gd", "research/telemetry/generate_contracts.py",
                             "tools/telemetry/dashboard.py") if not quoted(p, vid)]
    return {
        "telemetry id": have(not telemetry, ", ".join(telemetry)),
        "God Test": have(quoted("tools/godtest/catalog.py", vid), "tools/godtest/catalog.py"),
        "translations": translations(row),
    }


def paints(row: dict) -> tuple[str, str]:
    source = text("app/render/vehicle_paint.gd")
    known = data("app/data/vehicle_paints.json")["vehicles"]
    family = row["id"]
    if row.get("vehicle") == "rotorcraft":
        family = "hx-700"
    elif family not in known and family.rsplit("-", 1)[0] in {k.rsplit("-", 1)[0] for k in known} and f'"{family}"' in source:
        family = next(k for k in known if k.rsplit("-", 1)[0] == family.rsplit("-", 1)[0])
    elif row.get("variant_of") in known:
        family = row["variant_of"]
    return have(family in known, "no stock paints in app/data/vehicle_paints.json", OPTIONAL)


def fleet_reports(name: str) -> dict:
    """`name` is the data path as both reports write it: the stem, with `floatplanes/` in front for a floatplane."""
    ledger, mass = "research/fixed-wing-unification/fleet_profile.json", "research/fuel-systems/mass_balance_current.json"
    return {
        "fleet ledger": have(name in data(ledger)["aircraft"], ledger),
        "mass and balance report": have(any(r["file"] == f"{name}.json" for r in data(mass)["aircraft"]), mass),
    }


def airplane(row: dict) -> dict:
    vid = row["id"]
    family = row.get("visual_family", vid)
    source = res(row["data"])
    stem = source.stem
    body = json.loads(source.read_text(encoding="utf-8")) if source.is_file() else {}
    pack = res(row["battery_data"]) if "battery_data" in row else None
    out = {"aircraft data": have(source.is_file(), row["data"])}
    if pack:
        out["battery pack data"] = have(pack.is_file(), row["battery_data"])
    if body.get("landing_gear"):
        out["wheel profile"] = have(quoted("app/physics/wheel_profiles.gd", vid) or quoted("app/data/ground/wheel_profiles.json", vid),
                                    "app/physics/wheel_profiles.gd")
        if quoted("app/statistics/profiles.gd", vid):
            out["landing statistics"] = OK, ""
        else:
            known = listed("app/tests/test_flight_statistics_detector.gd", "UNREVIEWED_WHEEL_IDS", vid)
            out["landing statistics"] = (SKIP if known else MISSING), "app/statistics/profiles.gd: landings do not count"
    manifest = APP / f"data/aircraft_models/{family}.json"
    overlay = APP / f"data/aircraft_model_overlays/{family}.json"
    out["model manifest"] = have(manifest.is_file() or overlay.is_file(), f"app/data/aircraft_models/{family}.json")
    custom = [f["visual_family"] for f in data("app/data/aircraft_customization.json")["families"]]
    out["customization slots"] = have(family in custom or (APP / f"data/aircraft_customization_overlays/{family}.json").is_file(),
                                      "app/data/aircraft_customization.json")
    out["Workshop descriptor"] = have((APP / f"data/workshop/{vid}.json").is_file(), f"app/data/workshop/{vid}.json")

    nose = re.search(r'(?:"%s"|%s): \{sha = (\w+|"\w+")' % (re.escape(family), "BASIC_STIK" if family.startswith("jensen") else "$^"),
                     text("app/render/camera/fpv_stock_mounts.gd"))
    if nose is None:
        out["FPV mount"] = MISSING, "app/render/camera/fpv_stock_mounts.gd"
    elif manifest.is_file() and nose[1].startswith('"') and nose[1].strip('"') != sha(manifest):
        out["FPV mount"] = STALE, "manifest hash in fpv_stock_mounts.gd"
    else:
        out["FPV mount"] = OK, ""

    profile = data("app/data/economy/cost-profiles.json")["aircraft"].get(vid)
    if profile is None:
        out["repair costs"] = MISSING, "app/data/economy/cost-profiles.json"
    else:
        stale = [p.name for p in (source, pack) if p and p.is_file() and sha(p) not in profile["source_hashes"]]
        out["repair costs"] = (STALE, "built for other bytes of " + ", ".join(stale)) if stale else (OK, "")
    out |= fleet_reports(stem)
    out["native sources"] = have(f"app/data/aircraft/{stem}.json" in text("research/native-kernel/build.py"),
                                 "research/native-kernel/build.py: data edits do not invalidate the C++ receipt")
    kit = family in data("app/assets/skin-kit/models.json")["models"]
    out["player skin kit"] = (OK, "") if kit else (
        SKIP if listed("app/tests/test_skin_fleet.gd", "NO_KIT", family) else MISSING, "app/assets/skin-kit/models.json")
    parked = quoted("app/scenery/club_parked_models.gd", vid) or quoted("app/scenery/club_pits.gd", vid)
    out["Club pits"] = (SKIP, "NOT_PARKED") if listed("app/tests/test_club_pits.gd", "NOT_PARKED", vid) else (
        (OK, "") if parked or quoted("app/tests/test_club_pits.gd", vid) else (OPTIONAL, "no parked shell named for it"))
    out["toy fireworks"] = have(quoted("app/app_state/firework_choice.gd", vid), "app/app_state/firework_choice.gd", OPTIONAL)
    out["toy parachute seat"] = have(quoted("app/accessories/parachute/toy_parachute_mount.gd", vid) or vid.startswith("jensen"),
                                     "toy_parachute_mount.gd", OPTIONAL)
    out["stock paints"] = paints(row)
    out["Explore This Model"] = have((APP / f"data/exploration/{family}.json").is_file(), "app/data/exploration/", OPTIONAL)
    return out | common(row)


def activity(row: dict) -> dict:
    vid, family = row["id"], row["family"]
    preview = "app/ui/home_vehicle_preview.gd"
    out = {"Home model preload": have(family != "ground" or quoted(preview, vid), preview)}
    if family == "ground":
        out["vehicle data"] = have((APP / f"data/vehicles/ground/{vid.replace('-', '_')}.json").is_file(), "app/data/vehicles/ground/")
        out["data loader"] = have(quoted("app/physics/ground_vehicle/vehicle_data.gd", vid), "app/physics/ground_vehicle/vehicle_data.gd")
        out["ground catalog"] = have(quoted("app/vehicles/ground/vehicle_catalog.gd", vid), "app/vehicles/ground/vehicle_catalog.gd")
    elif family == "floatplane":
        stem = vid.replace("-", "_")
        out["aircraft data"] = have((APP / f"data/floatplanes/{stem}.json").is_file(), "app/data/floatplanes/")
        out |= fleet_reports(f"floatplanes/{stem}")
    out["stock paints"] = paints(row)
    costed = any(quoted(f"app/data/economy/{f}.json", vid) for f in ("specialty-aircraft", "vehicle-costs", "cost-profiles", "catalog"))
    out["repair costs"] = have(costed, "no accident report or price for this vehicle", OPTIONAL)
    return out | common(row)


def helicopter(row: dict) -> dict:
    vid = row["id"]
    return {
        "aircraft data": have(res(row["data"]).is_file(), row["data"]),
        "ground pad": have(quoted("app/data/fields/default.json", vid), "app/data/fields/default.json: ground start is refused"),
        "repair costs": have(quoted("app/economy/rotor_incident.gd", vid) or quoted("app/data/economy/xcell-research.json", vid),
                             "app/economy/rotor_incident.gd"),
        "stock paints": paints(row),
    } | common(row)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--list", action="store_true")
    args = parser.parse_args()
    rows = fleet()
    if args.list:
        print("\n".join(f"{r['family']:<11}{r['id']}" for r in rows))
        return 0
    selectable = [r for r in rows if r.get("player_selectable") != "false"]
    known = {r["id"]: r for r in rows}
    unknown = [i for i in args.ids if i not in known]
    if unknown or not (args.ids or args.all):
        parser.error(f"unknown id {', '.join(unknown)}; see --list" if unknown else "give an id, --all or --list")
    bad = 0
    for row in selectable if args.all else [known[i] for i in args.ids]:
        checks = {"airplane": airplane, "helicopter": helicopter}.get(row["family"], activity)(row)
        problems = {k: v for k, v in checks.items() if v[0] in (MISSING, STALE)}
        bad += len(problems)
        print(f"{row['id']} ({row['family']}): " + (f"{len(problems)} to fix" if problems else "registered"))
        for name, (state, detail) in (problems if args.all else checks).items():
            print(f"  {state:<9}{name}" + (f": {detail}" if detail else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
