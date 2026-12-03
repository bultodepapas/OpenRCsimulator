"""Check, mirror and measure repository-owned OpenRC skills; no external services."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys


def split_skill(text: str) -> tuple[str, str]:
    match = re.match(r"\A---\r?\n(.*?)\r?\n---(?:\r?\n|\Z)(.*)\Z", text, re.S)
    if not match:
        raise ValueError("missing YAML frontmatter")
    return match[1], match[2]


def scalar(frontmatter: str, key: str, *, strict: bool = False) -> str:
    """Read the one-line YAML strings used by this repository's skill metadata."""
    values = re.findall(r"^" + re.escape(key) + r":\s*([^\r\n]*)$", frontmatter, re.M)
    if len(values) != 1:
        raise ValueError(f"expected one {key} field")
    value = values[0].strip()
    if strict and key == "description" and not value.startswith('"'):
        raise ValueError("description must be a JSON-quoted YAML string")
    if value.startswith('"'):
        value = json.loads(value)
    elif value.startswith("'") and value.endswith("'"):
        value = value[1:-1].replace("''", "'")
    elif not value or value[0] in "|>[{&*!":
        raise ValueError(f"{key} must be a nonempty one-line string")
    if not isinstance(value, str) or not value:
        raise ValueError(f"{key} must be a nonempty string")
    return value


def validate_skill(path: Path) -> dict:
    text = path.read_text(encoding="utf-8")
    front, body = split_skill(text)
    # A small, fully checked YAML subset needs no third-party parser in CI.
    # Metrics can also read the legacy/vendored one-line metadata, but validation
    # deliberately requires our two-field format with a JSON-quoted description.
    for line in front.splitlines():
        if not re.fullmatch(r"(?:name|description): .+", line):
            raise ValueError(f"{path}: project frontmatter permits only name and description lines")
    name, description = scalar(front, "name", strict=True), scalar(front, "description", strict=True)
    if name != path.parent.name or not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name) or len(name) > 64:
        raise ValueError(f"{path}: invalid name or directory mismatch")
    if len(description) > 1024:
        raise ValueError(f"{path}: description exceeds Agent Skills limit")
    if re.search(r"\bTODO\b|\[TODO", text):
        raise ValueError(f"{path}: unfinished template")
    if len(body.splitlines()) > 500:
        raise ValueError(f"{path}: move task-specific detail to references")
    return {"name": name, "description_characters": len(description),
            "name_description_characters": len(name) + len(description),
            "frontmatter_characters": len(front), "body_characters": len(body),
            "body_words": len(body.split()), "body_lines": len(body.splitlines())}


def files(directory: Path) -> dict[str, bytes]:
    if directory.is_symlink():
        raise ValueError(f"refusing symlink: {directory}")
    result = {}
    for path in sorted(directory.rglob("*")):
        if path.is_symlink():
            raise ValueError(f"refusing symlink: {path}")
        if path.is_file():
            result[path.relative_to(directory).as_posix()] = path.read_bytes()
    return result


def mirror_plan(root: Path) -> tuple[list[tuple[Path, bytes]], list[dict]]:
    source, target = root / ".agents/skills", root / ".claude/skills"
    for path in (source.parent, source, target.parent, target):
        if path.is_symlink():
            raise ValueError(f"refusing symlink: {path}")
    catalog = json.loads((root / "tools/skills/catalog.json").read_text(encoding="utf-8"))
    names = catalog.get("skills")
    if (catalog.get("format") != "openrc-skill-catalog-v1" or not isinstance(names, list)
            or not names or any(not isinstance(name, str) or not re.fullmatch(r"openrc-[a-z0-9]+(?:-[a-z0-9]+)*", name) for name in names)
            or len(names) != len(set(names))):
        raise ValueError("invalid explicit project skill catalog")
    names = set(names)
    actual = {path.parent.name for path in source.glob("openrc-*/SKILL.md")}
    if actual != names:
        raise ValueError(f"canonical skills differ from explicit catalog: {sorted(actual ^ names)}")
    owners = [source / name / "SKILL.md" for name in sorted(names)]
    extras = {path.name for path in target.glob("openrc-*")} - names
    if extras:
        raise ValueError(f"mirror-only skills need explicit retirement: {sorted(extras)}")
    changes, rows = [], []
    for entry in owners:
        rows.append(validate_skill(entry))
        original, mirror = files(entry.parent), files(target / entry.parent.name)
        stale = set(mirror) - set(original)
        if stale:
            raise ValueError(f"{entry.parent.name}: mirror-only files require explicit review: {sorted(stale)}")
        for relative, data in original.items():
            if mirror.get(relative) != data:
                changes.append((target / entry.parent.name / relative, data))
        ui = original.get("agents/openai.yaml", b"").decode("utf-8")
        if ui and f"${entry.parent.name}" not in ui:
            raise ValueError(f"{entry.parent.name}: UI default prompt must name the skill")
    return changes, rows


def check_vendor(root: Path) -> int:
    manifest = json.loads((root / "tools/blender/skills-manifest.json").read_text(encoding="utf-8"))
    if manifest.get("format") != "openrc-vendored-skills-v1":
        raise ValueError("unknown Blender manifest format")
    pack = files(root / "tools/blender/skills")
    actual = {name: hashlib.sha256(data).hexdigest() for name, data in pack.items()}
    if actual != manifest["files"]:
        raise ValueError("Blender pack bytes/file set differ from pinned manifest")
    if sum(name.endswith("/SKILL.md") for name in pack) != manifest["skills"]:
        raise ValueError("Blender skill count differs from manifest")
    for client in (".agents", ".claude"):
        repeated = [name for name in pack if (root / client / "skills" / name).exists()]
        if repeated:
            raise ValueError(f"vendored Blender files reintroduced to {client} discovery: {repeated[:3]}")
    return len(pack)


def catalog_metrics(root: Path, ref: str | None = None) -> dict:
    def git(*args: str) -> str:
        return subprocess.check_output(["git", "-C", str(root), *args], text=True)

    if ref:
        revision = git("rev-parse", "--verify", f"{ref}^{{commit}}").strip()
        paths = git("ls-tree", "-r", "--name-only", revision).splitlines()
        texts = {path: git("show", f"{revision}:{path}") for path in paths
                 if re.fullmatch(r"\.(?:agents|claude)/skills/[^/]+/SKILL\.md", path)}
    else:
        revision = "working-tree"
        texts = {path.relative_to(root).as_posix(): path.read_text(encoding="utf-8")
                 for client in (".agents", ".claude")
                 for path in (root / client / "skills").glob("*/SKILL.md")}
    result = {"revision": revision, "units": "Unicode characters and whitespace words; not runtime tokens", "catalogs": {}}
    for client in (".agents", ".claude"):
        rows = []
        for path, text in sorted(texts.items()):
            if not path.startswith(client + "/"):
                continue
            front, body = split_skill(text)
            name, desc = scalar(front, "name"), scalar(front, "description")
            rows.append({"name": name, "description_characters": len(desc),
                         "name_description_characters": len(name) + len(desc),
                         "frontmatter_characters": len(front), "body_words": len(body.split())})
        result["catalogs"][client] = {"skills": len(rows),
            **{key: sum(row[key] for row in rows) for key in (
                "description_characters", "name_description_characters", "frontmatter_characters", "body_words")},
            "entries": rows}
    return result


def check_links(root: Path, revision: str) -> int:
    """Reuse CI's Markdown/anchor parser against exact Git objects, including sparse paths."""
    sys.path.insert(0, str(root / "tools/ci"))
    import check_docs

    objects = check_docs.GitObjects(root)
    paths = subprocess.check_output(["git", "-C", str(root), "ls-tree", "-r", "--name-only", revision], text=True).splitlines()
    checked, errors = 0, []
    for path in paths:
        if not re.match(r"\.(?:agents|claude)/skills/openrc-[^/]+/", path) or not path.endswith(".md"):
            continue
        for destination, line in check_docs.links(objects.text(revision, path)):
            checked += 1
            error = check_docs.check_target(objects, revision, path, destination)
            if error:
                errors.append(f"{path}:{line}: {error}")
    if errors:
        raise ValueError("\n".join(errors))
    return checked


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("check", "sync", "metrics"))
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument("--ref", help="Git revision for metrics, or additional committed-link checks")
    args = parser.parse_args()
    root = args.root.resolve()
    if args.command == "metrics":
        print(json.dumps(catalog_metrics(root, args.ref), indent=2))
        return 0
    if args.ref and args.command != "check":
        parser.error("--ref applies only to check or metrics")
    changes, rows = mirror_plan(root)
    if args.command == "sync":
        for path, data in changes:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        print(f"Mirrored {len(changes)} file(s) across {len(rows)} OpenRC skills; unrelated skills untouched.")
    elif changes:
        raise ValueError("mirrors differ; review then run sync:\n" + "\n".join(str(p.relative_to(root)) for p, _ in changes))
    else:
        print(f"Validated {len(rows)} OpenRC skill entries and exact client mirrors.")
        print(f"Verified {check_vendor(root)} pinned Blender files outside default discovery.")
    if args.ref:
        # Resolve the ref once so a concurrently moving branch cannot mix revisions.
        revision = subprocess.check_output(["git", "-C", str(root), "rev-parse", "--verify", f"{args.ref}^{{tree}}"], text=True).strip()
        print(f"Checked {check_links(root, revision)} skill links against Git tree {revision}.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Skill check refused: {error}", file=sys.stderr)
        raise SystemExit(1)
