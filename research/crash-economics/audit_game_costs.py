"""CR-40. Export the active cost model and audit scoped service allowances offline.

The legacy review queue describes different coverage. No quote selection, repricing
or damage prediction occurs here. Run from a normal Git checkout with its EOL rules.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
from collections import Counter, defaultdict
from pathlib import Path
from urllib.parse import urlsplit

import build_profiles
import build_runtime


def load_inputs():
    root = build_profiles.ROOT
    live = build_profiles.build()
    if build_profiles.render(live) != (root / build_profiles.OUTPUT).read_bytes():
        raise ValueError("Packaged profiles differ from the reviewed source. Run build_runtime.py --check.")
    catalog, raw = build_runtime._read_json(root / build_runtime.OUTPUT_PATH)
    if hashlib.sha256(raw).hexdigest() != live["generated_from"]["legacy_catalog_sha256"]:
        raise ValueError("Packaged catalog does not match the profile digest.")
    return live, {row["id"]: row for row in catalog["offers"]}


def service_prices(profile):
    """Use per-target overrides. Real strike events bypass generic prop zone rules."""
    targets = defaultdict(set)
    services = defaultdict(list)
    for zone in profile["zones"]:
        if zone["source"] == "propeller":
            continue
        for key in zone["component_ids"]:
            rule = zone["component_responses"].get(key, zone["response"])
            targets[key].add(zone["source"])
            if rule.get("middle_action") == "repair":
                services[key].append((zone["probe_id"], rule["service_minor_by_component"][key]))
    if profile["propeller_component_id"]:
        targets[profile["propeller_component_id"]].add("strike")
    for rule in profile["propeller_followups"]:
        key = rule["component_id"]
        targets[key].add("followup")
        if rule["middle_action"] == "repair":
            services[key].append(("strike_followup", rule["service_minor"]))
    return targets, services


def tables(live, offers):
    parts, packages, flags = [], [], []
    for route, profile in sorted(live["aircraft"].items()):
        labor = profile["labor_policy"]
        targets, services = service_prices(profile)
        rows = {r["id"]: r for r in profile["components"]}
        for key, row in sorted(rows.items()):
            qty, price = row["quantity"], row["unit_minor"]
            subtotal = qty * price
            offer = offers[row["offer_id"]] if row["offer_id"] else {}
            if offer and (offer["currency"] != "USD" or offer["amount_minor"] != price):
                raise ValueError(f"Unreconciled direct offer for {route}/{key}")
            charges = sorted({amount for _, amount in services[key]})
            parts.append(dict(aircraft_id=route, component_id=key, installed_qty=qty,
                              unit_usd_cents=price, installed_usd_cents=subtotal,
                              low_unit_cents=row["low_unit_minor"], high_unit_cents=row["high_unit_minor"],
                              price_basis=row["price_basis"], offer_id=row["offer_id"],
                              observed_on=offer.get("observed_on"), offer_url=offer.get("source_url"),
                              direct_paths="|".join(sorted(targets[key])) or "none",
                              service_group_cents="|".join(map(str, charges)),
                              shop_minutes=labor["minutes_by_component"].get(key),
                              shop_cents_per_hour=labor["paid_rate_minor_per_hour"],
                              shared_setup_minutes=labor["shared_setup_minutes"],
                              physical_parents="|".join(sorted(row["physical_inventory_ids"]))))
            for source, amount in sorted(services[key]):
                if amount > subtotal:
                    flags.append(dict(aircraft_id=route, component_id=key, source=source,
                                      group_service_cents=amount, installed_qty=qty,
                                      full_group_parts_cents=subtotal, difference_cents=amount - subtotal))
        for pack in sorted(profile["packages"], key=lambda p: p["id"]):
            contents = sorted(pack["component_quantities"].items())
            individual = sum(rows[k]["unit_minor"] * n for k, n in contents)
            cost = pack["cost_cents"]
            packages.append(dict(aircraft_id=route, package_id=pack["id"], package_usd_cents=cost,
                                 same_contents_usd_cents=individual, game_available=pack["available"],
                                 game_compatible=pack["compatible"],
                                 contents="|".join(f"{k}*{n}" for k, n in contents)))
    return {"component-costs.csv": parts, "packages.csv": packages, "service-review.csv": flags}


def validate_market(path, live):
    """Reject broken joins. Market rows are review leads only, never automatic inputs."""
    seen = set()
    with path.open(encoding="utf8", newline="") as stream:
        for i, row in enumerate(csv.DictReader(stream), 2):
            if None in row or not all(row.get(k) for k in (
                    "aircraft_id", "scope_id", "sku", "package", "status", "reason",
                    "url", "currency", "use", "reviewed_on")) or row.get("package_minor") is None:
                raise ValueError(f"Missing package context at line {i}")
            if row["aircraft_id"] not in live["aircraft"]:
                raise ValueError(f"Unknown aircraft at line {i}")
            profile = live["aircraft"][row["aircraft_id"]]
            valid = {v["id"] for v in profile["components"] + profile["packages"]}
            if row["scope_id"] not in valid:
                raise ValueError(f"Unknown cost scope at line {i}")
            url = urlsplit(row["url"])
            identity = (row["aircraft_id"], row["scope_id"], row["sku"], row["url"])
            if identity in seen or url.scheme != "https" or not url.hostname:
                raise ValueError(f"Duplicate or invalid reference at line {i}")
            seen.add(identity)
            build_runtime._date(row["reviewed_on"], "reviewed_on")
            if row["currency"] not in ("USD", "EUR") or row["use"] not in (
                    "product", "proxy", "partial", "alternative", "exclude", "unpriced"):
                raise ValueError(f"Unsupported market row at line {i}")
            amount = row["package_minor"]
            if row["use"] == "unpriced":
                if amount != "":
                    raise ValueError("Unknown prices must stay blank.")
            elif not amount.isascii() or not amount.isdecimal() or int(amount) <= 0:
                raise ValueError(f"Expected positive integer minor units at line {i}")
    if not seen:
        raise ValueError("Empty market review")
    return len(seen)


def render(rows):
    if not rows:
        return ""
    stream = io.StringIO(newline="")
    writer = csv.DictWriter(stream, fieldnames=rows[0], lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
    return stream.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--out", type=Path, help="create a new directory for current tables")
    mode.add_argument("--check", type=Path, help="verify a saved snapshot against this checkout")
    parser.add_argument("--market", type=Path, help="validate a separate review CSV")
    args = parser.parse_args()
    live, offers = load_inputs()
    data = tables(live, offers)
    parts = data["component-costs.csv"]
    summary = {"routes": len(live["aircraft"]), "parts": len(parts),
               "price_basis": dict(Counter(row["price_basis"] for row in parts)),
               "without_direct_path": sum(row["direct_paths"] == "none" for row in parts),
               "offer_links": sum(bool(row["offer_id"]) for row in parts),
               "packages": len(data["packages.csv"]), "service_reviews": len(data["service-review.csv"])}
    if args.market:
        summary["market_references"] = validate_market(args.market, live)
    if args.out:
        args.out.mkdir(parents=True, exist_ok=False)
    for name, rows in data.items():
        body = render(rows)
        if args.out:
            (args.out / name).write_bytes(body.encode("utf8"))
        if args.check and (args.check / name).read_text(encoding="utf8") != body:
            raise SystemExit(f"Snapshot differs: {name}. Preserve dated evidence and review the change.")
    print(json.dumps(summary, sort_keys=True))


if __name__ == "__main__":
    main()
