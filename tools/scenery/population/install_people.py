"""Installs people baked by bake_people.py into app/ and refreshes their records (SC-HUM-14).

Reads <person>_medium.gltf (and <person>_high.gltf for pilots) plus <person>_low.json, packages the meshes, writes
each atlas's import settings by its material role (VRAM-compressed with mipmaps, normal map or not) and removes people
and atlases that population.gd no longer names. A partial set is fine as long as everything named is shipped. Then it
refreshes the people entries of RUNTIME_MANIFEST.json and the spec hashes in HUMAN_SOURCES.json.
Afterwards import once, bake the Low people with low_people.gd, run --refresh-manifest and test_outfits.py
(tools/scenery/population/README.md). --refresh-manifest refreshes only the existing people file hashes; it refuses
missing or unexpected runtime files and does not install or remove assets.
    python3 tools/scenery/population/install_people.py BAKED_DIR
    python3 tools/scenery/population/install_people.py --refresh-manifest
"""
import hashlib
import json
import re
import shutil
import struct
import sys
import tempfile
from pathlib import Path

if __package__:
    from .package_population import package
else:
    from package_population import package

ROOT = Path(__file__).resolve().parents[3]
PEOPLE = ROOT / "app/assets/scenery/population/people"
RUNTIME_ROOT = ROOT / "app/assets/scenery/population"
RUNTIME_MANIFEST = ROOT / "assets/scenery/population/RUNTIME_MANIFEST.json"
HUMAN_SOURCES = ROOT / "assets/scenery/population/HUMAN_SOURCES.json"
OUTFITS = ROOT / "tools/scenery/population/outfits"
POPULATION_GD = ROOT / "app/scenery/population.gd"
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/scenery/population/people/textures/{name}"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit={limit}
detect_3d/compress_to=0
"""


def population_outfits():
    """Pose -> outfit ids from OUTFITS and ZONE_OUTFITS in population.gd."""
    text = POPULATION_GD.read_text(encoding="utf-8")
    used = {}
    for block in ("OUTFITS", "ZONE_OUTFITS"):
        body = re.search(r"const %s := \{(.*?)\n\}" % block, text, re.S).group(1)
        for pose, names in re.findall(r'"(standing|sitting|pilot|working)":\s*\[([^\]]*)\]', body):
            used.setdefault(pose, set()).update(re.findall(r'"([a-z_]+)"', names))
    return used


def shipped_names():
    """{runtime GLB name: baked source stem} of every person the field can draw."""
    names = {}
    for pose, outfits in population_outfits().items():
        for outfit in outfits:
            if pose == "pilot":
                names.update({"%s_%s.glb" % (outfit, tier): "%s_%s" % (outfit, tier) for tier in ("high", "medium")})
            else:
                names["%s_%s.glb" % (outfit, pose)] = "%s_%s_medium" % (outfit, pose)
    return names


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class ManifestRefreshError(ValueError):
    """The installed people files do not match the manifest's expected inventory."""


def _is_people_path(path):
    return isinstance(path, str) and path.replace("\\", "/").startswith("people/")


def _people_file_records():
    people_root = RUNTIME_ROOT / "people"
    records = []
    for path in sorted(people_root.rglob("*")):
        if path.is_file():
            records.append({
                "path": path.relative_to(RUNTIME_ROOT).as_posix(),
                "bytes": path.stat().st_size,
                "sha256": sha256(path),
            })
    return records


def _refresh_people_file_inventory(manifest, *, require_existing_paths=False):
    files = manifest.get("files")
    if not isinstance(files, list):
        raise ManifestRefreshError("RUNTIME_MANIFEST.json must contain a files array")

    for record in files:
        if not isinstance(record, dict) or not isinstance(record.get("path"), str):
            raise ManifestRefreshError("RUNTIME_MANIFEST.json contains a file entry without a path")

    records = _people_file_records()
    records_by_path = {record["path"]: record for record in records}
    if require_existing_paths:
        expected_paths = [
            record["path"].replace("\\", "/")
            for record in files
            if _is_people_path(record["path"])
        ]
        if not expected_paths:
            raise ManifestRefreshError("RUNTIME_MANIFEST.json has no expected people file paths")
        if len(expected_paths) != len(set(expected_paths)):
            raise ManifestRefreshError("RUNTIME_MANIFEST.json contains duplicate people file paths")

        expected = set(expected_paths)
        actual = set(records_by_path)
        missing = sorted(expected - actual)
        unexpected = sorted(actual - expected)
        if missing or unexpected:
            details = []
            if missing:
                details.append("missing: " + ", ".join(missing))
            if unexpected:
                details.append("unexpected: " + ", ".join(unexpected))
            raise ManifestRefreshError(
                "refusing to refresh people hashes because the runtime inventory changed (" + "; ".join(details) + ")"
            )

        refreshed = []
        for record in files:
            path = record["path"].replace("\\", "/")
            refreshed.append(records_by_path[path] if path in expected else record)
        manifest["files"] = refreshed
        return manifest

    nonpeople = [record for record in files if not _is_people_path(record["path"])]
    manifest["files"] = sorted(nonpeople + records, key=lambda record: record["path"])
    return manifest


def _write_runtime_manifest(manifest):
    payload = json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
    with RUNTIME_MANIFEST.open("w", encoding="utf-8", newline="\n") as stream:
        stream.write(payload)


def refresh_manifest_only():
    """Refresh people hashes without installing, deleting, or regenerating runtime assets."""
    manifest = json.loads(RUNTIME_MANIFEST.read_text(encoding="utf-8"))
    _refresh_people_file_inventory(manifest, require_existing_paths=True)
    _write_runtime_manifest(manifest)


def atlas_roles(glb):
    """{texture file name: 'diffuse' | 'normal'} from a GLB's material."""
    data = glb.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    document = json.loads(data[20:20 + length])
    uris = [document["images"][texture["source"]]["uri"] for texture in document["textures"]]
    roles = {}
    for material in document["materials"]:
        if "normalTexture" in material:
            roles[Path(uris[material["normalTexture"]["index"]]).name] = "normal"
        base = material.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if base:
            roles[Path(uris[base["index"]]).name] = "diffuse"
    return roles


def main(argv=None):
    args = sys.argv[1:] if argv is None else list(argv)
    if args == ["--refresh-manifest"]:
        try:
            refresh_manifest_only()
        except ManifestRefreshError as error:
            raise SystemExit(str(error))
        return 0
    if len(args) != 1 or not Path(args[0]).is_dir():
        raise SystemExit("usage: install_people.py BAKED_DIR | --refresh-manifest")
    baked, names = Path(args[0]), shipped_names()
    fresh = {name: baked / (stem + ".gltf") for name, stem in names.items() if (baked / (stem + ".gltf")).is_file()}
    absent = sorted(name for name in names if name not in fresh and not (PEOPLE / name).is_file())
    if not fresh or absent:
        raise SystemExit("nothing baked in %s" % baked if not fresh else "neither baked nor shipped: " + ", ".join(absent))
    manifest = json.loads(RUNTIME_MANIFEST.read_text(encoding="utf-8"))
    textures = PEOPLE / "textures"
    with tempfile.TemporaryDirectory() as scratch:
        for name, source in sorted(fresh.items()):
            packaged = Path(scratch) / name
            package(source, packaged)
            shutil.copyfile(packaged, PEOPLE / name)
            for texture, role in atlas_roles(packaged).items():
                normal = role == "normal"
                if not (textures / texture).exists():
                    shutil.copyfile(packaged.parent / "textures" / texture, textures / texture)
                    (textures / (texture + ".import")).write_text(
                        IMPORT.format(name=texture, normal=int(normal), limit=1024 if normal else 2048), encoding="utf-8", newline="\n")
            entry = json.loads(packaged.with_suffix(".source.json").read_text(encoding="utf-8"))
            entry["output"] = "people/" + entry["output"]
            for image in entry["images"]:
                image["path"] = "people/" + image["path"]
            entry["step"] = "SC-HUM-14 baked person"
            manifest["assets"]["people/" + name] = entry
    roles = {}
    for glb in sorted(PEOPLE.glob("*.glb")):
        if glb.name in names:
            roles.update(atlas_roles(glb))
        else:
            glb.unlink()
            glb.with_name(glb.name + ".import").unlink(missing_ok=True)
            manifest["assets"].pop("people/" + glb.name, None)
            print("removed", glb.name)
    for stale in sorted(textures.glob("*.png")):
        if stale.name not in roles:
            stale.unlink()
            (textures / (stale.name + ".import")).unlink(missing_ok=True)
            print("removed atlas", stale.name)
    _refresh_people_file_inventory(manifest)
    _write_runtime_manifest(manifest)

    sources = json.loads(HUMAN_SOURCES.read_text(encoding="utf-8"))
    outfits = sources["sc_hum_07_outfits"]
    outfits["outfit_specs_sha256"] = {f.name: sha256(f) for f in sorted(OUTFITS.glob("*.json"))}
    outfits["runtime_textures"] = sorted(roles, key=lambda name: (roles[name], name))
    HUMAN_SOURCES.write_text(json.dumps(sources, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    print("installed %d meshes, %d atlases" % (len(fresh), len(roles)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
