"""Restore split Blender backups. Run with Python 3.8+ and the downloaded directory."""
import hashlib, json, sys, tempfile, os
from pathlib import Path

def restore(path):
    m = json.loads(path.read_text(encoding="utf-8"))
    name = m["original_name"]
    if not name.endswith(".blend") or path.name != name + ".manifest.json":
        raise ValueError("Unexpected original filename")
    dest = path.with_name(name)
    if dest.exists():
        print("Skipping existing file", dest)
        return
    total = hashlib.sha256()
    parts = m["parts"]
    if not parts:
        raise ValueError("No parts")
    with tempfile.TemporaryDirectory(dir=path.parent) as temp:
        out = Path(temp) / "verified"
        with out.open("xb") as target:
            for i, part in enumerate(parts, 1):
                expected = name + ".%03d" % i
                if part["name"] != expected:
                    raise ValueError("Unexpected part order")
                digest = hashlib.sha256()
                with path.with_name(expected).open("rb") as src:
                    for chunk in iter(lambda: src.read(1024*1024), b""):
                        digest.update(chunk)
                        total.update(chunk)
                        target.write(chunk)
                    if src.tell() != part["bytes"] or digest.hexdigest() != part["sha256"]:
                        raise ValueError("Corrupt part " + expected)
        if out.stat().st_size != m["original_bytes"] or total.hexdigest() != m["original_sha256"]:
            raise ValueError("Original checksum mismatch")
        try:
            os.link(out, dest)
        except FileExistsError:
            raise
        except OSError:
            import shutil
            with dest.open("xb") as target, out.open("rb") as src:
                shutil.copyfileobj(src, target)
    print("Verified and restored", dest)

if __name__ == "__main__":
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.cwd()
    paths = sorted(root.rglob("*.blend.manifest.json"))
    if not paths:
        sys.exit("No Blender manifests found")
    errors = 0
    for path in paths:
        try:
            restore(path)
        except Exception as exc:
            print(path, exc, file=sys.stderr)
            errors += 1
    sys.exit(int(bool(errors)))
