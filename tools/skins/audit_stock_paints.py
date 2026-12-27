#!/usr/bin/env python3
"""VQ-02. Join authored component rules to Godot's stock dependency inventory."""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from research.performance.texture_inventory import inspect_source_image, parse_import_text

APP = ROOT / "app"
REGISTRY = APP / "data/vehicle_paints.json"
TIERS = ("low", "medium", "high")
MAPS = {"albedo_texture", "high_albedo_texture", "metallic_texture", "normal_texture",
        "roughness_texture", "emission_texture", "packed_rm_texture", "detail_texture"}
FINISH = set("""albedo metallic roughness clearcoat clearcoat_roughness normal_scale specular
    triplanar_scale shader_part spatial_shader emission transparency opacity glazed_albedo
    blur_albedo blur_tip_albedo blur_tip_start render_priority door_interior vertex_paint cull
    vertex_color_use_as_albedo""".split())


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key {key!r}")
        result[key] = value
    return result


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(256 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def resource(uri):
    if not isinstance(uri, str) or not uri.startswith("res://"):
        raise ValueError(f"expected stock resource path, got {uri!r}")
    path = (APP / uri[6:]).resolve()
    if not path.is_relative_to(APP) or not path.is_file():
        raise ValueError(f"missing or external stock resource {uri}")
    result = {"source_bytes": path.stat().st_size, "sha256": sha256(path)}
    if path.suffix in {".png", ".jpg", ".jpeg"}:
        image = inspect_source_image(path)
        if image["status"] != "parsed":
            raise ValueError(f"{uri} has an unreadable header")
        result["image"] = image
    if "image" in result or path.suffix == ".glb":
        sidecar = Path(str(path) + ".import")
        sections = parse_import_text(sidecar.read_text(encoding="utf-8"))
        if sections.get("deps", {}).get("source_file") != uri:
            raise ValueError(f"{uri} import points to another source")
        params = sections["params"]
        result["import"] = {"sha256": sha256(sidecar), "importer": sections["remap"]["importer"],
                            "compression": params.get("compress/mode"), "mipmaps": params.get("mipmaps/generate"),
                            "normal_mode": params.get("compress/normal_map"), "size_limit": params.get("process/size_limit")}
    return result


def check_maps(finish, assets):
    """Check the files declared by this rule, without guessing inherited material values."""
    for field in MAPS & finish.keys():
        uri = finish[field]
        if uri is None:
            continue
        asset = assets[uri]
        params = asset.get("import", {})
        if "image" not in asset or params.get("compression") != 2 or params.get("mipmaps") is not True:
            raise ValueError(f"{uri} needs a GPU-compressed image with mipmaps")
        if params.get("normal_mode") != int(field == "normal_texture"):
            raise ValueError(f"{uri} has the wrong normal map import mode for {field}")
    high = finish.get("high_albedo_texture")
    if high is not None:
        compact = finish.get("albedo_texture")
        if not compact:
            raise ValueError(f"{high} needs a compact albedo_texture")
        a, b = assets[compact]["image"], assets[high]["image"]
        if b["width"] <= a["width"] or b["width"] * a["height"] != a["width"] * b["height"] \
                or b["channel_layout"] != a["channel_layout"]:
            raise ValueError(f"{high} must increase resolution while preserving aspect ratio and channels of {compact}")


def check_node_layer(finish, parent, where):
    if "node_layer" in finish and "nodes" not in parent.get("layers", {}).get(finish["node_layer"], {}):
        raise ValueError(f"{where} unknown node layer")


def rules(registry):
    """Keep authored layers separate. Godot alone merges them for a built model."""
    if registry["format"] != "openrc-vehicle-paints-v1" or registry["version"] != 1:
        raise ValueError("unsupported paint registry")
    vehicles = registry["vehicles"]
    for family, entry in vehicles.items():
        parent = entry.get("same_as", family)
        if parent not in vehicles or "same_as" in vehicles[parent]:
            raise ValueError(f"{family} has invalid same_as {parent}")
        layers = entry.get("layers", {})
        groups = [("base", entry.get("base", {}), entry.get("base_nodes", {})),
                  ("factory", {}, entry.get("default_nodes", {}))]
        for name, layer in layers.items():
            groups.append(("layer/" + name, layer.get("materials", {}), layer.get("nodes", {})))
        for name, finish in entry.get("liveries", {}).items():
            check_node_layer(finish, vehicles[parent], f"{family}/liveries/{name}")
            groups.append(("livery/" + name, finish.get("materials", {}), finish.get("nodes", {})))
        seen = set()
        for skin in entry["skins"]:
            name = skin["id"]
            if not name or name in seen or not skin["label"].strip():
                raise ValueError(f"{family} invalid skin {name!r}")
            seen.add(name)
            check_node_layer(skin, vehicles[parent], f"{family}/{name}")
            groups.append(("skin/" + name, skin.get("materials", {}), skin.get("nodes", {})))
        for group, materials, nodes in groups:
            for node, bindings in [(None, materials), *nodes.items()]:
                for material, binding in bindings.items():
                    where = f"{family}/{group}/{node}/{material}"
                    if "vertex_color_use_as_albedo" in binding and (
                            type(binding["vertex_color_use_as_albedo"]) is not bool or "vertex_paint" in binding):
                        raise ValueError(f"{where} invalid or conflicting vertex colour mode")
                    if binding.get("detail_texture") is not None and not (
                            binding.get("spatial_shader") and binding.get("albedo_texture")):
                        raise ValueError(f"{where} detail_texture requires a mapped spatial_shader")
                    unknown = binding.keys() - MAPS - FINISH
                    if unknown:
                        raise ValueError(f"{where} unknown fields {sorted(unknown)}")
                    for key in {"albedo", "emission", "blur_albedo", "blur_tip_albedo"} & binding.keys():
                        if not re.fullmatch(r"#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?", str(binding[key])):
                            raise ValueError(f"{where} invalid {key} color")
                    for key in {"roughness", "metallic", "specular", "clearcoat", "clearcoat_roughness",
                                "opacity", "blur_tip_start"} & binding.keys():
                        if type(binding[key]) not in (int, float) or not 0 <= binding[key] <= 1:
                            raise ValueError(f"{where} invalid {key} factor")
                    if "transparency" in binding and binding["transparency"] not in ("opaque", "blend", "depth_prepass"):
                        raise ValueError(f"{where} unknown transparency mode")
                    if "cull" in binding and binding["cull"] not in ("back", "disabled"):
                        raise ValueError(f"{where} unknown cull mode")
                    rough = binding.get("roughness_texture")
                    if rough is not None:
                        mean = registry["detail_map_means"].get(rough)
                        if type(mean) not in (int, float) or not 0 <= mean <= 1:
                            raise ValueError(f"{where} missing or invalid Low mean for {rough}")
                    yield {"family": family, "group": group, "node": node, "material": material, "finish": binding}


def audit(inventory=None):
    raw = REGISTRY.read_bytes()
    registry = json.loads(raw, object_pairs_hook=unique_keys)
    bindings = list(rules(registry))
    paths = {value for row in bindings for key, value in row["finish"].items()
             if key in MAPS | {"spatial_shader"} and value is not None}
    for entry in registry["vehicles"].values():
        for skin in entry["skins"]:
            paths.update(skin[key] for key in ("covering", "display_engine", "body_scene") if key in skin)
    result = {"format": "openrc-stock-paint-audit-v1", "rules": bindings,
              "registry_sha256": hashlib.sha256(raw).hexdigest(), "low_roughness_means": registry["detail_map_means"],
              "families": {family: {"base_family": entry.get("same_as", family),
                                    "skins": [{k: v for k, v in skin.items() if k not in ("materials", "nodes")}
                                              for skin in entry["skins"]]}
                           for family, entry in registry["vehicles"].items()}}
    if inventory is not None:
        if inventory["format"] != "openrc-stock-skin-inventory-v1" or inventory["registry_sha256"] != result["registry_sha256"]:
            raise ValueError("inventory and registry do not match, run test_skin_inventory.gd again")
        result["home"] = inventory
        for row in inventory["appearances"]:
            for tier in TIERS:
                paths.update(row["tiers"][tier])
    assets = result["resources"] = {uri: resource(uri) for uri in sorted(paths)}
    for row in bindings:
        check_maps(row["finish"], assets)
    if inventory is not None:
        for row in inventory["appearances"]:
            row["direct_source_bytes"] = {
                tier: sum(assets[uri]["source_bytes"] for uri in set(row["tiers"][tier])) for tier in TIERS}
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", type=Path, help="Godot test_skin_inventory.gd report")
    parser.add_argument("--out", type=Path, help="new audit JSON path")
    args = parser.parse_args()
    report = audit(json.loads(args.inventory.read_bytes(), object_pairs_hook=unique_keys) if args.inventory else None)
    if args.out:
        with args.out.open("x", encoding="utf-8") as out:
            json.dump(report, out, ensure_ascii=False, sort_keys=True, indent=2)
            out.write("\n")
    images = sum("image" in asset for asset in report["resources"].values())
    print(f"Stock source inventory covers {len(report['families'])} families, {len(report['rules'])} rules, "
          f"{len(report['resources'])} resources and {images} images")


if __name__ == "__main__":
    main()
